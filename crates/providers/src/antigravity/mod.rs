mod ledger;
mod protocol;
mod session;

use std::path::PathBuf;
use std::process::Command;
use std::sync::{Arc, Mutex, Once, PoisonError};
use std::time::Duration;
use std::{fs, thread};

use base64::Engine;
use base64::prelude::BASE64_STANDARD;
use serde_json::json;
use undertone_core::dictation::Failure;
use undertone_core::model::{Model, ProviderKind};

use self::ledger::{Ledger, empty_folder};
use self::protocol::{Initialized, PromptFinished, Update};
use self::session::Session;
use crate::rpc::{Connection, Dialect, Exchange, Signal};
use crate::{Cancel, Job, Provider, Setup, Tools, executable};

const SETUP_PATIENCE: Duration = Duration::from_secs(8);
const HEARS_AUDIO: &[&str] = &[
    "gemini-helium",
    "gemini-4-hydrogen",
    "gemini-4-neon",
    "gemini-4-carbon",
];

#[derive(Debug)]
pub struct Antigravity {
    workspace: PathBuf,
    tools: Tools,
    ledger: Ledger,
    swept: Once,
    connection: Mutex<Option<Arc<Connection>>>,
    ready: Mutex<Option<Session>>,
}

impl Antigravity {
    pub fn new(workspace: PathBuf, tools: Tools) -> Self {
        Self {
            ledger: Ledger::new(workspace.join("sessions"), tools.clone()),
            swept: Once::new(),
            workspace,
            tools,
            connection: Mutex::default(),
            ready: Mutex::default(),
        }
    }

    fn connect(&self) -> Result<Arc<Connection>, Failure> {
        let mut current = self
            .connection
            .lock()
            .unwrap_or_else(PoisonError::into_inner);
        if let Some(connection) = current.as_ref().filter(|connection| connection.is_open()) {
            return Ok(Arc::clone(connection));
        }
        let program = self.tools.find("agy").ok_or(Failure::ProviderMissing)?;
        let folder = empty_folder(&self.workspace).map_err(|_| Failure::Unreachable)?;
        self.swept.call_once(|| {
            let (ledger, abandoned) = (self.ledger.clone(), self.ledger.recorded());
            thread::spawn(move || ledger.erase(&abandoned));
        });
        let connection = Connection::open(
            Dialect::AgentClient,
            Command::new(program)
                .args(["acp", "--include-default-customizations=false"])
                .env("PATH", executable::search_path())
                .current_dir(folder),
        )?;
        let initialized: Initialized = Exchange::lasting(SETUP_PATIENCE).call(
            &connection,
            "initialize",
            &json!({
                "protocolVersion": 1,
                "clientCapabilities": {},
                "clientInfo": { "name": "undertone", "version": env!("CARGO_PKG_VERSION") },
            }),
        )?;
        if !initialized.hears_audio() {
            return Err(Failure::ProviderOutdated);
        }
        let connection = Arc::new(connection);
        *current = Some(Arc::clone(&connection));
        Ok(connection)
    }

    fn take_ready(&self, setup: &Setup) -> Option<Session> {
        self.ready
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .take_if(|session| session.serves(setup))
    }

    fn open_session(&self, setup: &Setup) -> Result<Session, Failure> {
        let exchange = Exchange::lasting(SETUP_PATIENCE);
        let folder = empty_folder(&self.workspace).map_err(|_| Failure::Unreachable)?;
        Session::open(self.connect()?, &exchange, &folder, &self.ledger, setup)
    }
}

impl Provider for Antigravity {
    fn models(&self) -> Result<Vec<Model>, Failure> {
        let exchange = Exchange::lasting(SETUP_PATIENCE);
        let connection = self.connect()?;
        let folder = empty_folder(&self.workspace).map_err(|_| Failure::Unreachable)?;
        let offered = Session::offered_models(&connection, &exchange, &folder, &self.ledger)?;
        Ok(HEARS_AUDIO
            .iter()
            .filter_map(|id| offered.iter().find(|model| model.id == *id))
            .map(|model| Model {
                provider: ProviderKind::Antigravity,
                id: model.id.clone(),
                name: model.name.clone(),
                reasoning_levels: model.reasoning_levels.clone(),
            })
            .collect())
    }

    fn prepare(&self, setup: &Setup) -> Result<(), Failure> {
        let session = match self.take_ready(setup) {
            Some(session) => session,
            None => self.open_session(setup)?,
        };
        *self.ready.lock().unwrap_or_else(PoisonError::into_inner) = Some(session);
        Ok(())
    }

    fn restart(&self) {
        self.ready
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .take();
        self.connection
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .take();
    }

    fn transcribe(&self, job: &Job, cancel: &Cancel) -> Result<String, Failure> {
        let audio = fs::read(&job.audio).map_err(|_| Failure::RecordingLost)?;
        let audio = BASE64_STANDARD.encode(audio);
        let session = match self.take_ready(&job.setup) {
            Some(session) => session,
            None => self.open_session(&job.setup)?,
        };
        let exchange = Exchange::lasting(job.patience());
        session.listen(&exchange);
        cancel.notify(exchange.listener());
        if let Err(cancelled) = cancel.check() {
            let ledger = self.ledger.clone();
            thread::spawn(move || session.delete(&ledger));
            return Err(cancelled);
        }
        session.prompt(&exchange, &audio);
        let text = collect(&exchange);
        if text.is_err() {
            session.cancel();
        }
        let ledger = self.ledger.clone();
        thread::spawn(move || session.delete(&ledger));
        text
    }
}

fn collect(exchange: &Exchange) -> Result<String, Failure> {
    let mut text = String::new();
    loop {
        match exchange.next()? {
            Signal::Notification { params, .. } => match Update::parse(params) {
                Update::Text(chunk) => text.push_str(&chunk),
                Update::ToolUse => return Err(Failure::Refused),
                Update::Other => {}
            },
            Signal::Reply(reply) => {
                let finished: PromptFinished =
                    serde_json::from_value(reply?).map_err(|_| Failure::ProviderOutdated)?;
                if !finished.completed() {
                    return Err(Failure::Refused);
                }
                return notice(&text).map_or(Ok(text), Err);
            }
            Signal::Refused => return Err(Failure::Refused),
            Signal::Cancelled => return Err(Failure::Cancelled),
            Signal::Closed => return Err(Failure::Unreachable),
        }
    }
}

fn notice(reply: &str) -> Option<Failure> {
    let notice = reply.trim().strip_prefix('\u{26a0}')?;
    Some(if notice.to_lowercase().contains("quota") {
        Failure::QuotaReached
    } else {
        Failure::Refused
    })
}

#[cfg(test)]
mod tests {
    use undertone_core::dictation::Failure;

    use super::notice;

    #[test]
    fn service_notices_are_not_transcripts() {
        let quota = "\n\u{26a0} Individual quota reached. Resets in 3h14m48s.\n";
        assert_eq!(notice(quota), Some(Failure::QuotaReached));
        assert_eq!(notice("\u{26a0} Something broke."), Some(Failure::Refused));
        assert_eq!(notice("We have reached our quota for the month."), None);
    }
}
