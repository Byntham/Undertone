use serde_json::{Value, json};

use crate::reply::send;
use crate::script::{Behaviour, Script};

const QUOTA_NOTICE: &str = "\u{26a0} Individual quota reached. Resets in 1h.";

pub(crate) fn answer(method: &str, session: &str) -> Value {
    match method {
        "initialize" => json!({
            "agentCapabilities": { "promptCapabilities": { "audio": true } },
        }),
        "session/new" => json!({ "sessionId": session, "configOptions": options() }),
        "session/set_config_option" => json!({ "configOptions": options() }),
        _ => json!({}),
    }
}

pub(crate) fn transcribe(id: &Value, params: &Value, script: &Script) {
    let text = if script.behaviour == Behaviour::QuotaReached {
        QUOTA_NOTICE
    } else {
        &script.text
    };
    send(&json!({
        "jsonrpc": "2.0",
        "method": "session/update",
        "params": {
            "sessionId": params.get("sessionId"),
            "update": {
                "sessionUpdate": "agent_message_chunk",
                "content": { "type": "text", "text": text },
            },
        },
    }));
    send(&json!({ "jsonrpc": "2.0", "id": id, "result": { "stopReason": "end_turn" } }));
}

fn options() -> Value {
    json!([
        {
            "id": "model",
            "options": [{ "value": "gemini-helium", "name": "Gemini Helium" }],
        },
        {
            "id": "thought_level",
            "options": [{ "value": "low", "name": "Low" }],
        },
    ])
}
