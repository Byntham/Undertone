#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct TakeId(pub u64);

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct Moment {
    pub milliseconds: u64,
}

impl Moment {
    pub(super) fn since(self, earlier: Self) -> u64 {
        self.milliseconds.saturating_sub(earlier.milliseconds)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Route {
    Primary,
    Fallback,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Trigger {
    Hold,
    Toggle,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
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

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Event {
    HoldPressed,
    HoldSettled {
        take: TakeId,
    },
    HoldReleased,
    HoldCombined,
    TogglePressed,
    EscapePressed,
    ReturnPressed,
    StopClicked,
    CancelClicked,
    RetryClicked,
    NoticeExpired,
    RecorderReady {
        take: TakeId,
    },
    RecorderFailed {
        take: TakeId,
    },
    RecorderFinished {
        take: TakeId,
        heard_speech: bool,
    },
    Transcribed {
        take: TakeId,
        route: Route,
        text: String,
    },
    PrimarySlow {
        take: TakeId,
    },
    TranscriptionFailed {
        take: TakeId,
        route: Route,
        failure: Failure,
    },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Cue {
    Start,
    Stop,
    Finish,
    Nothing,
    Failure,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Screen {
    Hidden,
    Holding,
    Listening { trigger: Trigger },
    ConfirmingDiscard,
    Processing { backup: bool },
    NothingHeard,
    Failed { failure: Failure, can_retry: bool },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Verdict {
    Transcribed { route: Route, text: String },
    NothingHeard,
    Cancelled,
    Failed,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Effect {
    StartRecorder { take: TakeId },
    AwaitSettledHold { take: TakeId },
    FinishRecorder { take: TakeId },
    DiscardRecorder { take: TakeId },
    Transcribe { take: TakeId, route: Route },
    CancelTranscription { take: TakeId },
    Paste { take: TakeId, text: String },
    Conclude { take: TakeId, verdict: Verdict },
    Show(Screen),
    Play(Cue),
}
