use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::Value;
use undertone_core::dictation::Failure;

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct ThreadStarted {
    #[serde(default)]
    pub(super) isolated_dynamic_tools: bool,
    pub(super) thread: ThreadRecord,
}

#[derive(Debug, Deserialize)]
pub(super) struct ThreadRecord {
    pub(super) id: String,
}

#[derive(Debug, Deserialize)]
pub(super) struct ModelList {
    data: Vec<ListedModel>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct ListedModel {
    pub(super) model: String,
    pub(super) display_name: String,
    #[serde(default)]
    input_modalities: Vec<String>,
    supported_reasoning_efforts: Vec<ReasoningEffort>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct ReasoningEffort {
    reasoning_effort: String,
}

impl ModelList {
    pub(super) fn audio_models(&self) -> impl Iterator<Item = &ListedModel> {
        self.data
            .iter()
            .filter(|model| model.input_modalities.iter().any(|kind| kind == "audio"))
    }
}

impl ListedModel {
    pub(super) fn reasoning_levels(&self) -> Vec<String> {
        self.supported_reasoning_efforts
            .iter()
            .map(|level| level.reasoning_effort.clone())
            .collect()
    }
}

#[derive(Debug, PartialEq, Eq)]
pub(super) enum Progress {
    Part(String),
    Message(String),
    Finished,
    Failed(Failure),
    ToolUse,
    Other,
}

impl Progress {
    pub(super) fn parse(method: &str, params: Value) -> Self {
        match method {
            "item/started" | "item/completed" => {
                read(params).map_or(Self::Other, |done: ItemCompleted| {
                    match done.item.kind.as_str() {
                        "agentMessage" if done.item.phase.as_deref() == Some("commentary") => {
                            Self::Other
                        }
                        "agentMessage" if method == "item/started" => Self::Other,
                        "agentMessage" if done.item.phase.as_deref() == Some("partial_answer") => {
                            Self::Part(done.item.text)
                        }
                        "agentMessage" => Self::Message(done.item.text),
                        "userMessage" | "reasoning" => Self::Other,
                        _ => Self::ToolUse,
                    }
                })
            }
            "turn/completed" => {
                read(params).map_or(Self::Failed(Failure::Refused), |done: TurnCompleted| {
                    if done.turn.status == "completed" {
                        Self::Finished
                    } else {
                        Self::Failed(failure(done.turn.error.as_ref()))
                    }
                })
            }
            "error" => read(params)
                .map(|report: ErrorReport| failure(Some(&report.error)))
                .filter(|failure| *failure != Failure::Refused)
                .map_or(Self::Other, Self::Failed),
            _ => Self::Other,
        }
    }
}

fn read<T: DeserializeOwned>(params: Value) -> Option<T> {
    serde_json::from_value(params).ok()
}

fn failure(error: Option<&TurnError>) -> Failure {
    let info = error
        .and_then(|error| error.codex_error_info.as_ref())
        .and_then(Value::as_str);
    match info {
        Some("serverOverloaded") => Failure::Busy,
        Some("usageLimitExceeded") => Failure::QuotaReached,
        Some("unauthorized") => Failure::SignedOut,
        _ => Failure::Refused,
    }
}

#[derive(Deserialize)]
struct ItemCompleted {
    item: Item,
}

#[derive(Deserialize)]
struct Item {
    #[serde(rename = "type")]
    kind: String,
    #[serde(default)]
    text: String,
    phase: Option<String>,
}

#[derive(Deserialize)]
struct TurnCompleted {
    turn: Turn,
}

#[derive(Deserialize)]
struct Turn {
    status: String,
    error: Option<TurnError>,
}

#[derive(Deserialize)]
struct ErrorReport {
    error: TurnError,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct TurnError {
    codex_error_info: Option<Value>,
}

#[cfg(test)]
mod tests {
    use serde_json::json;
    use undertone_core::dictation::Failure;

    use super::Progress;

    #[test]
    fn only_messages_become_text() {
        let message = json!({ "item": { "type": "agentMessage", "text": "Hi." } });
        let command = json!({ "item": { "type": "commandExecution" } });
        let echo = json!({ "item": { "type": "userMessage" } });
        assert_eq!(
            Progress::parse("item/completed", message),
            Progress::Message("Hi.".to_owned())
        );
        assert_eq!(
            Progress::parse("item/completed", command.clone()),
            Progress::ToolUse
        );
        assert_eq!(Progress::parse("item/started", command), Progress::ToolUse);
        assert_eq!(Progress::parse("item/completed", echo), Progress::Other);
    }

    #[test]
    fn a_partial_answer_is_kept_for_the_rest_to_join() {
        let part = json!({ "item": { "type": "agentMessage", "text": "One. ", "phase": "partial_answer" } });
        assert_eq!(
            Progress::parse("item/completed", part),
            Progress::Part("One. ".to_owned())
        );
    }

    #[test]
    fn thinking_aloud_and_unreadable_endings_are_not_transcripts() {
        let aside =
            json!({ "item": { "type": "agentMessage", "text": "Hm.", "phase": "commentary" } });
        assert_eq!(Progress::parse("item/completed", aside), Progress::Other);
        assert_eq!(
            Progress::parse("turn/completed", json!({ "surprise": 1 })),
            Progress::Failed(Failure::Refused)
        );
    }

    #[test]
    fn an_overloaded_model_fails_at_once_so_the_backup_can_start() {
        let report =
            json!({ "error": { "codexErrorInfo": "serverOverloaded" }, "willRetry": true });
        assert_eq!(
            Progress::parse("error", report),
            Progress::Failed(Failure::Busy)
        );
    }
}
