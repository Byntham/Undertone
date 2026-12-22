use serde::Deserialize;
use serde_json::{Value, json};
use undertone_core::dictation::Failure;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Dialect {
    AgentClient,
    CodexAppServer,
}

impl Dialect {
    pub(super) fn envelope(self, mut body: Value) -> Value {
        if self == Self::AgentClient
            && let Some(fields) = body.as_object_mut()
        {
            fields.insert("jsonrpc".to_owned(), json!("2.0"));
        }
        body
    }

    pub(super) fn conversation(self, params: &Value) -> Option<&str> {
        let key = match self {
            Self::AgentClient => "sessionId",
            Self::CodexAppServer => "threadId",
        };
        params.get(key).and_then(Value::as_str)
    }
}

#[derive(Clone, Debug, Deserialize, PartialEq, Eq)]
pub(crate) struct RpcError {
    pub(crate) code: i64,
    pub(crate) message: String,
}

#[derive(Debug)]
pub(crate) enum Signal {
    Reply(Result<Value, RpcError>),
    Notification { method: String, params: Value },
    Refused,
    Cancelled,
    Closed,
}

#[derive(Debug, Deserialize)]
pub(super) struct Incoming {
    pub(super) id: Option<Value>,
    pub(super) method: Option<String>,
    #[serde(default)]
    pub(super) params: Value,
    #[serde(default)]
    pub(super) result: Value,
    pub(super) error: Option<RpcError>,
}

impl From<RpcError> for Failure {
    fn from(error: RpcError) -> Self {
        let message = error.message.to_lowercase();
        if error.code == -32000 || message.contains("auth") || message.contains("sign in") {
            Self::SignedOut
        } else {
            Self::Refused
        }
    }
}
