mod protocol;

use std::path::PathBuf;
use std::process::Command;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;
use std::{fs, thread};

use serde_json::{Value, json};
use undertone_core::dictation::Failure;
use undertone_core::model::{Model, ProviderKind};

use self::protocol::{ModelList, Progress, ThreadStarted};
use crate::rpc::{Connection, Dialect, Exchange, Signal};
use crate::{Cancel, Job, Provider, Setup, executable};

const SETUP_PATIENCE: Duration = Duration::from_secs(8);

#[derive(Debug)]
struct Thread {
    connection: Arc<Connection>,
    id: String,
    setup: Setup,
}

#[derive(Debug)]
pub struct Codex {
    workspace: PathBuf,
    connection: Mutex<Option<Arc<Connection>>>,
    ready: Mutex<Option<Thread>>,
}

impl Codex {
    pub fn new(workspace: PathBuf) -> Self {
        Self {
            workspace,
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
        let program = executable::find("codex").ok_or(Failure::ProviderMissing)?;
        fs::create_dir_all(&self.workspace).map_err(|_| Failure::Unreachable)?;
        let connection = Connection::open(
            Dialect::CodexAppServer,
            Command::new(program)
                .arg("app-server")
                .env("PATH", executable::search_path())
                .current_dir(&self.workspace),
        )?;
        let _: Value = Exchange::lasting(SETUP_PATIENCE).call(
            &connection,
            "initialize",
            &json!({
                "clientInfo": { "name": "undertone", "version": env!("CARGO_PKG_VERSION") },
                "capabilities": { "experimentalApi": true },
            }),
        )?;
        connection.notify("initialized", &json!({}));
        let connection = Arc::new(connection);
        *current = Some(Arc::clone(&connection));
        Ok(connection)
    }

    fn take_ready(&self, setup: &Setup) -> Option<Thread> {
        self.ready
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .take_if(|thread| thread.connection.is_open() && thread.setup == *setup)
    }

    fn open_thread(&self, setup: &Setup) -> Result<Thread, Failure> {
        let connection = self.connect()?;
        let started: ThreadStarted = Exchange::lasting(SETUP_PATIENCE).call(
            &connection,
            "thread/start",
            &json!({
                "model": setup.model,
                "baseInstructions": setup.instructions,
                "developerInstructions": "Every message is audio to transcribe.",
                "approvalPolicy": "never",
                "sandbox": "read-only",
                "ephemeral": true,
                "isolatedDynamicTools": true,
                "environments": [],
            }),
        )?;
        if !started.isolated_dynamic_tools {
            return Err(Failure::ProviderOutdated);
        }
        Ok(Thread {
            connection,
            id: started.thread.id,
            setup: setup.clone(),
        })
    }
}

impl Provider for Codex {
    fn models(&self) -> Result<Vec<Model>, Failure> {
        let list: ModelList = Exchange::lasting(SETUP_PATIENCE).call(
            self.connect()?.as_ref(),
            "model/list",
            &json!({}),
        )?;
        Ok(list
            .audio_models()
            .map(|model| Model {
                provider: ProviderKind::Codex,
                id: model.model.clone(),
                name: model.display_name.clone(),
                reasoning_levels: model.reasoning_levels(),
            })
            .collect())
    }

    fn prepare(&self, setup: &Setup) -> Result<(), Failure> {
        let thread = match self.take_ready(setup) {
            Some(thread) => thread,
            None => self.open_thread(setup)?,
        };
        *self.ready.lock().unwrap_or_else(PoisonError::into_inner) = Some(thread);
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
        if !job.audio.is_file() {
            return Err(Failure::RecordingLost);
        }
        let thread = match self.take_ready(&job.setup) {
            Some(thread) => thread,
            None => self.open_thread(&job.setup)?,
        };
        let exchange = Exchange::lasting(job.patience());
        thread.connection.subscribe(&thread.id, exchange.listener());
        cancel.notify(exchange.listener());
        if let Err(cancelled) = cancel.check() {
            thread.connection.unsubscribe(&thread.id);
            thread::spawn(move || close(&thread));
            return Err(cancelled);
        }
        thread.connection.request(
            "turn/start",
            &json!({
                "threadId": thread.id,
                "effort": job.setup.reasoning,
                "input": [{ "type": "localAudio", "path": job.audio }],
            }),
            exchange.listener(),
        );
        let mut turn = None;
        let text = collect(&exchange, &mut turn);
        if let (Err(_), Some(turn)) = (&text, turn) {
            thread.connection.request_without_waiting(
                "turn/interrupt",
                &json!({ "threadId": thread.id, "turnId": turn }),
            );
        }
        thread.connection.unsubscribe(&thread.id);
        thread::spawn(move || close(&thread));
        text
    }
}

fn close(thread: &Thread) {
    let exchange = Exchange::lasting(SETUP_PATIENCE);
    exchange
        .call::<Value>(
            &thread.connection,
            "thread/unsubscribe",
            &json!({ "threadId": thread.id }),
        )
        .ok();
}

fn whole_answer(parts: String, last: Option<String>) -> Option<String> {
    match last {
        Some(last) if last.starts_with(parts.trim_end()) => Some(last),
        Some(last) => Some(parts + &last),
        None => (!parts.is_empty()).then_some(parts),
    }
}

fn started_turn(reply: &Value) -> Option<String> {
    reply
        .pointer("/turn/id")
        .and_then(Value::as_str)
        .map(str::to_owned)
}

fn collect(exchange: &Exchange, turn: &mut Option<String>) -> Result<String, Failure> {
    let mut parts = String::new();
    let mut text = None;
    loop {
        match exchange.next()? {
            Signal::Notification { method, params } => match Progress::parse(&method, params) {
                Progress::Part(part) => parts.push_str(&part),
                Progress::Message(message) => text = Some(message),
                Progress::Finished => return whole_answer(parts, text).ok_or(Failure::Refused),
                Progress::Failed(failure) => return Err(failure),
                Progress::ToolUse => return Err(Failure::Refused),
                Progress::Other => {}
            },
            Signal::Reply(reply) => *turn = started_turn(&reply?),
            Signal::Refused => return Err(Failure::Refused),
            Signal::Cancelled => return Err(Failure::Cancelled),
            Signal::Closed => return Err(Failure::Unreachable),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::whole_answer;

    #[test]
    fn answers_sent_in_parts_are_joined_once() {
        let answer = |parts: &str, last: Option<&str>| {
            whole_answer(parts.to_owned(), last.map(str::to_owned))
        };
        assert_eq!(answer("", Some("All.")).as_deref(), Some("All."));
        assert_eq!(answer("One. ", Some("Two.")).as_deref(), Some("One. Two."));
        assert_eq!(
            answer("One. ", Some("One. Two.")).as_deref(),
            Some("One. Two.")
        );
        assert_eq!(answer("One.", None).as_deref(), Some("One."));
        assert_eq!(answer("", None), None);
    }
}
