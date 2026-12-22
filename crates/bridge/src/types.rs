use undertone_core::dictation::{Cue, Failure, Screen, Trigger};
use undertone_core::model::{Model, ModelChoice, ProviderKind};
use undertone_core::vocabulary::Entry;
use undertone_storage::{Dictated, Outcome, Settings};

#[uniffi::remote(Enum)]
pub enum ProviderKind {
    Antigravity,
    Codex,
}

#[uniffi::remote(Record)]
pub struct Model {
    pub provider: ProviderKind,
    pub id: String,
    pub name: String,
    pub reasoning_levels: Vec<String>,
}

#[uniffi::remote(Record)]
pub struct ModelChoice {
    pub provider: ProviderKind,
    pub model: String,
    pub reasoning: String,
}

#[uniffi::remote(Enum)]
pub enum Entry {
    Word(String),
    Replacement { from: String, to: String },
}

#[uniffi::remote(Record)]
pub struct Settings {
    pub primary: ModelChoice,
    pub fallback: Option<ModelChoice>,
    pub vocabulary: Vec<Entry>,
}

#[uniffi::remote(Enum)]
pub enum Outcome {
    Unfinished,
    Transcribed,
    NothingHeard,
    Cancelled,
    Failed,
}

#[uniffi::remote(Record)]
pub struct Dictated {
    pub take: u64,
    pub recorded_at_milliseconds: u64,
    pub length_milliseconds: u64,
    pub outcome: Outcome,
    pub text: Option<String>,
    pub model: Option<String>,
    pub app: Option<String>,
}

#[uniffi::remote(Enum)]
pub enum Failure {
    Busy,
    Cancelled,
    MicrophoneUnavailable,
    ProviderMissing,
    ProviderOutdated,
    QuotaReached,
    RecordingLost,
    Refused,
    SignedOut,
    TimedOut,
    Unclear,
    Unreachable,
}

#[uniffi::remote(Enum)]
pub enum Cue {
    Start,
    Stop,
    Finish,
    Nothing,
    Failure,
}

#[uniffi::remote(Enum)]
pub enum Trigger {
    Hold,
    Toggle,
}

#[uniffi::remote(Enum)]
pub enum Screen {
    Hidden,
    Holding,
    Listening { trigger: Trigger },
    ConfirmingDiscard,
    Processing { backup: bool },
    NothingHeard,
    Failed { failure: Failure, can_retry: bool },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum Input {
    HoldPressed,
    HoldReleased,
    HoldCombined,
    TogglePressed,
    EscapePressed,
    ReturnPressed,
    StopClicked,
    CancelClicked,
    RetryClicked,
    NoticeExpired,
}

#[derive(Clone, Debug, uniffi::Record)]
pub struct Recorded {
    pub take: u64,
    pub length_milliseconds: u64,
    pub heard_speech: bool,
}

#[derive(Clone, Debug, uniffi::Enum)]
pub enum ProviderStatus {
    Ready { models: Vec<Model> },
    Unavailable { failure: Failure },
}

#[derive(Debug, uniffi::Error)]
pub enum StorageError {
    AlreadyRunning,
    Unavailable { reason: String },
}

impl std::fmt::Display for StorageError {
    fn fmt(&self, out: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::AlreadyRunning => out.write_str("Undertone is already running."),
            Self::Unavailable { reason } => out.write_str(reason),
        }
    }
}

impl std::error::Error for StorageError {}

impl From<std::io::Error> for StorageError {
    fn from(error: std::io::Error) -> Self {
        if error.kind() == std::io::ErrorKind::ResourceBusy {
            return Self::AlreadyRunning;
        }
        Self::Unavailable {
            reason: error.to_string(),
        }
    }
}
