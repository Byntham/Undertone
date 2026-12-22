use serde_json::{Value, json};

use crate::reply::send;
use crate::script::{Behaviour, Script};

pub(crate) fn answer(method: &str, thread: &str) -> Value {
    match method {
        "thread/start" => json!({ "isolatedDynamicTools": true, "thread": { "id": thread } }),
        "model/list" => json!({
            "data": [{
                "model": "gpt-6.3-astra",
                "displayName": "GPT 6.3 Astra",
                "inputModalities": ["text", "audio"],
                "supportedReasoningEfforts": [{ "reasoningEffort": "low" }],
            }],
        }),
        _ => json!({}),
    }
}

pub(crate) fn transcribe(id: &Value, params: &Value, script: &Script) {
    let thread = params.get("threadId");
    send(&json!({ "id": id, "result": { "turn": { "id": "turn" } } }));
    if script.behaviour == Behaviour::QuotaReached {
        let error = json!({ "message": "", "codexErrorInfo": "usageLimitExceeded" });
        send(&json!({
            "method": "turn/completed",
            "params": { "threadId": thread, "turn": { "status": "failed", "error": error } },
        }));
        return;
    }
    send(&json!({
        "method": "item/completed",
        "params": { "threadId": thread, "item": { "type": "agentMessage", "text": script.text } },
    }));
    send(&json!({
        "method": "turn/completed",
        "params": { "threadId": thread, "turn": { "status": "completed" } },
    }));
}
