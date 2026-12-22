use serde::Deserialize;
use serde_json::Value;

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Initialized {
    agent_capabilities: AgentCapabilities,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct AgentCapabilities {
    prompt_capabilities: PromptCapabilities,
}

#[derive(Debug, Deserialize)]
struct PromptCapabilities {
    #[serde(default)]
    audio: bool,
}

impl Initialized {
    pub(super) fn hears_audio(&self) -> bool {
        self.agent_capabilities.prompt_capabilities.audio
    }
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct SessionOpened {
    pub(super) session_id: String,
    pub(super) config_options: Vec<ConfigOption>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct ConfigChanged {
    pub(super) config_options: Vec<ConfigOption>,
}

#[derive(Clone, Debug, Deserialize)]
pub(super) struct ConfigOption {
    pub(super) id: String,
    #[serde(default)]
    pub(super) options: Vec<Choice>,
}

#[derive(Clone, Debug, Deserialize)]
pub(super) struct Choice {
    pub(super) value: String,
    pub(super) name: String,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct PromptFinished {
    stop_reason: String,
}

impl PromptFinished {
    pub(super) fn completed(&self) -> bool {
        self.stop_reason == "end_turn"
    }
}

#[derive(Debug, PartialEq, Eq)]
pub(super) enum Update {
    Text(String),
    ToolUse,
    Other,
}

impl Update {
    pub(super) fn parse(params: Value) -> Self {
        #[derive(Deserialize)]
        struct Params {
            update: Kind,
        }
        #[derive(Deserialize)]
        #[serde(tag = "sessionUpdate", rename_all = "snake_case")]
        enum Kind {
            AgentMessageChunk {
                content: Content,
            },
            ToolCall,
            ToolCallUpdate,
            #[serde(other)]
            Other,
        }
        #[derive(Deserialize)]
        struct Content {
            #[serde(default)]
            text: String,
        }
        match serde_json::from_value(params) {
            Ok(Params {
                update: Kind::AgentMessageChunk { content },
            }) => Self::Text(content.text),
            Ok(Params {
                update: Kind::ToolCall | Kind::ToolCallUpdate,
            }) => Self::ToolUse,
            Ok(Params {
                update: Kind::Other,
            })
            | Err(_) => Self::Other,
        }
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::Update;

    #[test]
    fn thoughts_are_not_text_and_tools_are_noticed() {
        let update = |kind: &str| {
            let content = json!({ "type": "text", "text": "Hi." });
            Update::parse(json!({ "update": { "sessionUpdate": kind, "content": content } }))
        };
        assert_eq!(
            update("agent_message_chunk"),
            Update::Text("Hi.".to_owned())
        );
        assert_eq!(update("agent_thought_chunk"), Update::Other);
        assert_eq!(update("usage_update"), Update::Other);
        assert_eq!(
            Update::parse(json!({ "update": { "sessionUpdate": "tool_call" } })),
            Update::ToolUse
        );
    }
}
