use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use serde_json::{Value, json};
use undertone_core::dictation::Failure;

use super::ledger::Ledger;
use super::protocol::{ConfigChanged, ConfigOption, SessionOpened};
use crate::Setup;
use crate::rpc::{Connection, Exchange};

const CLOSING_PATIENCE: Duration = Duration::from_secs(5);
const MODEL: &str = "model";
const REASONING: &str = "thought_level";

#[derive(Debug)]
pub(super) struct Session {
    connection: Arc<Connection>,
    id: String,
    setup: Setup,
}

#[derive(Debug)]
pub(super) struct OfferedModel {
    pub(super) id: String,
    pub(super) name: String,
    pub(super) reasoning_levels: Vec<String>,
}

fn values(options: &[ConfigOption], id: &str) -> Vec<String> {
    options
        .iter()
        .filter(|option| option.id == id)
        .flat_map(|option| &option.options)
        .map(|choice| choice.value.clone())
        .collect()
}

fn create(
    connection: &Connection,
    exchange: &Exchange,
    folder: &Path,
    ledger: &Ledger,
    instructions: &str,
) -> Result<SessionOpened, Failure> {
    let opened: SessionOpened = exchange.call(
        connection,
        "session/new",
        &json!({
            "cwd": folder,
            "mcpServers": [],
            "_meta": { "antigravity": { "systemPrompt": { "append": instructions } } },
        }),
    )?;
    ledger
        .record(&opened.session_id)
        .map_err(|_| Failure::ProviderOutdated)?;
    Ok(opened)
}

fn configure(
    connection: &Connection,
    exchange: &Exchange,
    session: &str,
    option: &str,
    value: &str,
) -> Result<ConfigChanged, Failure> {
    exchange.call(
        connection,
        "session/set_config_option",
        &json!({ "sessionId": session, "configId": option, "value": value }),
    )
}

impl Session {
    pub(super) fn open(
        connection: Arc<Connection>,
        exchange: &Exchange,
        folder: &Path,
        ledger: &Ledger,
        setup: &Setup,
    ) -> Result<Self, Failure> {
        let id = create(&connection, exchange, folder, ledger, &setup.instructions)?.session_id;
        let changed = configure(&connection, exchange, &id, MODEL, &setup.model)?;
        if values(&changed.config_options, REASONING).contains(&setup.reasoning) {
            configure(&connection, exchange, &id, REASONING, &setup.reasoning)?;
        }
        Ok(Self {
            connection,
            id,
            setup: setup.clone(),
        })
    }

    pub(super) fn offered_models(
        connection: &Arc<Connection>,
        exchange: &Exchange,
        folder: &Path,
        ledger: &Ledger,
    ) -> Result<Vec<OfferedModel>, Failure> {
        let opened = create(connection, exchange, folder, ledger, "")?;
        let session = opened.session_id;
        let models = opened
            .config_options
            .iter()
            .filter(|option| option.id == MODEL)
            .flat_map(|option| &option.options)
            .map(|model| {
                let changed = configure(connection, exchange, &session, MODEL, &model.value)?;
                Ok(OfferedModel {
                    id: model.value.clone(),
                    name: model.name.clone(),
                    reasoning_levels: values(&changed.config_options, REASONING),
                })
            })
            .collect();
        delete(connection, session, ledger);
        models
    }

    pub(super) fn serves(&self, setup: &Setup) -> bool {
        self.connection.is_open() && self.setup == *setup
    }

    pub(super) fn listen(&self, exchange: &Exchange) {
        self.connection.subscribe(&self.id, exchange.listener());
    }

    pub(super) fn prompt(&self, exchange: &Exchange, audio: &str) {
        self.connection.request(
            "session/prompt",
            &json!({
                "sessionId": self.id,
                "prompt": [
                    { "type": "text", "text": self.setup.instructions },
                    { "type": "audio", "mimeType": "audio/wav", "data": audio },
                ],
            }),
            exchange.listener(),
        );
    }

    pub(super) fn cancel(&self) {
        let params: Value = json!({ "sessionId": self.id });
        self.connection.notify("session/cancel", &params);
    }

    pub(super) fn delete(self, ledger: &Ledger) {
        self.connection.unsubscribe(&self.id);
        delete(&self.connection, self.id, ledger);
    }
}

fn delete(connection: &Connection, session: String, ledger: &Ledger) {
    Exchange::lasting(CLOSING_PATIENCE)
        .call::<Value>(
            connection,
            "session/close",
            &json!({ "sessionId": session }),
        )
        .ok();
    ledger.erase(&[session]);
}
