use std::collections::VecDeque;

use super::protocol::{
    Cue, Effect, Event, Failure, Moment, Route, Screen, TakeId, Trigger, Verdict,
};

const TAP_MILLISECONDS: u64 = 300;
const SHORTCUT_MILLISECONDS: u64 = 1_000;
const CONFIRM_DISCARD_MILLISECONDS: u64 = 30_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Mode {
    Held,
    Latched,
    ConfirmingDiscard,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum StartCue {
    Waiting { settled: bool, hears: bool },
    Played,
}

#[derive(Clone, Copy, Debug)]
struct Recording {
    take: TakeId,
    started: Moment,
    trigger: Trigger,
    mode: Mode,
    start_cue: StartCue,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Attempt {
    Unused,
    Running,
    Failed(Failure),
}

#[derive(Clone, Debug)]
enum Stage {
    Finishing,
    Transcribing { primary: Attempt, backup: Attempt },
    Ready(String),
}

impl Stage {
    const STARTED: Self = Self::Transcribing {
        primary: Attempt::Running,
        backup: Attempt::Unused,
    };
}

#[derive(Clone, Debug)]
struct Pending {
    take: TakeId,
    stage: Stage,
}

#[derive(Clone, Copy, Debug)]
enum Notice {
    NothingHeard,
    MicrophoneUnavailable,
    TranscriptionFailed { take: TakeId, failure: Failure },
}

#[derive(Debug, Default)]
struct Reaction {
    actions: Vec<Effect>,
    cues: Vec<Cue>,
}

#[derive(Debug)]
pub struct Dictation {
    recording: Option<Recording>,
    pending: VecDeque<Pending>,
    notice: Option<Notice>,
    next_take: TakeId,
}

impl Dictation {
    pub fn starting_at(next_take: TakeId) -> Self {
        Self {
            recording: None,
            pending: VecDeque::new(),
            notice: None,
            next_take,
        }
    }

    pub fn screen(&self) -> Screen {
        if let Some(recording) = self.recording {
            return match recording.mode {
                Mode::Held => Screen::Holding,
                Mode::Latched => Screen::Listening {
                    trigger: recording.trigger,
                },
                Mode::ConfirmingDiscard => Screen::ConfirmingDiscard,
            };
        }
        if !self.pending.is_empty() {
            let backup = self.pending.iter().any(|pending| {
                matches!(
                    pending.stage,
                    Stage::Transcribing {
                        backup: Attempt::Running,
                        ..
                    }
                )
            });
            return Screen::Processing { backup };
        }
        match self.notice {
            None => Screen::Hidden,
            Some(Notice::NothingHeard) => Screen::NothingHeard,
            Some(Notice::MicrophoneUnavailable) => Screen::Failed {
                failure: Failure::MicrophoneUnavailable,
                can_retry: false,
            },
            Some(Notice::TranscriptionFailed { failure, .. }) => Screen::Failed {
                failure,
                can_retry: true,
            },
        }
    }

    pub fn handle(&mut self, event: Event, now: Moment) -> Vec<Effect> {
        let before = self.screen();
        let mut reaction = Reaction::default();
        self.apply(event, now, &mut reaction);
        let after = self.screen();
        let mut effects = reaction.actions;
        if before != after {
            effects.push(Effect::Show(after));
        }
        effects.extend(reaction.cues.into_iter().map(Effect::Play));
        effects
    }

    fn apply(&mut self, event: Event, now: Moment, reaction: &mut Reaction) {
        match event {
            Event::HoldPressed => match self.recording.map(|recording| recording.mode) {
                None => self.start(Trigger::Hold, now, reaction),
                Some(Mode::Held) => {}
                Some(Mode::Latched | Mode::ConfirmingDiscard) => self.finish(reaction),
            },
            Event::HoldSettled { take } => self.settle_hold(take, reaction),
            Event::HoldReleased => self.release_hold(now, reaction),
            Event::HoldCombined => self.abandon_shortcut(now, reaction),
            Event::TogglePressed => match self.recording {
                None => self.start(Trigger::Toggle, now, reaction),
                Some(_) => self.finish(reaction),
            },
            Event::StopClicked => self.finish(reaction),
            Event::EscapePressed | Event::CancelClicked => self.cancel(now, reaction),
            Event::ReturnPressed => {
                if self.screen() == Screen::ConfirmingDiscard {
                    self.discard(reaction);
                }
            }
            Event::RetryClicked => self.retry(reaction),
            Event::NoticeExpired => self.notice = None,
            Event::RecorderReady { take } => {
                self.advance_start_cue(take, reaction, |_, hears| *hears = true);
            }
            Event::RecorderFailed { take } => self.lose_microphone(take, reaction),
            Event::RecorderFinished { take, heard_speech } => {
                self.receive_recording(take, heard_speech, reaction);
            }
            Event::Transcribed { take, route, text } => {
                self.receive_text(take, route, &text, reaction);
            }
            Event::PrimarySlow { take } => self.start_backup(take, reaction),
            Event::TranscriptionFailed {
                take,
                route,
                failure,
            } => self.receive_failure(take, route, failure, reaction),
        }
    }

    fn start(&mut self, trigger: Trigger, now: Moment, reaction: &mut Reaction) {
        let take = self.next_take;
        self.next_take = TakeId(take.0 + 1);
        self.notice = None;
        reaction.actions.push(Effect::StartRecorder { take });
        let mode = match trigger {
            Trigger::Hold => {
                reaction.actions.push(Effect::AwaitSettledHold { take });
                Mode::Held
            }
            Trigger::Toggle => Mode::Latched,
        };
        self.recording = Some(Recording {
            take,
            started: now,
            trigger,
            mode,
            start_cue: StartCue::Waiting {
                settled: trigger == Trigger::Toggle,
                hears: false,
            },
        });
    }

    fn advance_start_cue(
        &mut self,
        take: TakeId,
        reaction: &mut Reaction,
        progress: impl FnOnce(&mut bool, &mut bool),
    ) {
        if let Some(recording) = &mut self.recording
            && recording.take == take
            && let StartCue::Waiting { settled, hears } = &mut recording.start_cue
        {
            progress(settled, hears);
            if *settled && *hears {
                recording.start_cue = StartCue::Played;
                reaction.cues.push(Cue::Start);
            }
        }
    }

    fn settle_hold(&mut self, take: TakeId, reaction: &mut Reaction) {
        self.advance_start_cue(take, reaction, |settled, _| *settled = true);
    }

    fn release_hold(&mut self, now: Moment, reaction: &mut Reaction) {
        let Some(recording) = &mut self.recording else {
            return;
        };
        if recording.mode != Mode::Held {
            return;
        }
        if now.since(recording.started) >= TAP_MILLISECONDS {
            self.finish(reaction);
            return;
        }
        recording.mode = Mode::Latched;
        let take = recording.take;
        self.settle_hold(take, reaction);
    }

    fn abandon_shortcut(&mut self, now: Moment, reaction: &mut Reaction) {
        let is_shortcut = self.recording.is_some_and(|recording| {
            recording.mode == Mode::Held && now.since(recording.started) < SHORTCUT_MILLISECONDS
        });
        if is_shortcut {
            self.discard(reaction);
        }
    }

    fn finish(&mut self, reaction: &mut Reaction) {
        let Some(Recording { take, .. }) = self.recording.take() else {
            return;
        };
        self.pending.push_back(Pending {
            take,
            stage: Stage::Finishing,
        });
        reaction.actions.push(Effect::FinishRecorder { take });
        reaction.cues.push(Cue::Stop);
    }

    fn discard(&mut self, reaction: &mut Reaction) {
        if let Some(Recording { take, .. }) = self.recording.take() {
            reaction.actions.push(Effect::DiscardRecorder { take });
        }
    }

    fn cancel(&mut self, now: Moment, reaction: &mut Reaction) {
        let Some(recording) = &mut self.recording else {
            self.notice = None;
            self.pending.retain(|pending| {
                let is_ready = matches!(pending.stage, Stage::Ready(_));
                if !is_ready {
                    let take = pending.take;
                    reaction.actions.push(Effect::CancelTranscription { take });
                    reaction.actions.push(Effect::Conclude {
                        take,
                        verdict: Verdict::Cancelled,
                    });
                }
                is_ready
            });
            self.paste_ready(reaction);
            return;
        };
        if recording.mode == Mode::ConfirmingDiscard {
            recording.mode = Mode::Latched;
        } else if now.since(recording.started) >= CONFIRM_DISCARD_MILLISECONDS {
            recording.mode = Mode::ConfirmingDiscard;
        } else {
            self.discard(reaction);
        }
    }

    fn retry(&mut self, reaction: &mut Reaction) {
        let Some(Notice::TranscriptionFailed { take, .. }) = self.notice else {
            return;
        };
        self.notice = None;
        self.pending.push_back(Pending {
            take,
            stage: Stage::STARTED,
        });
        reaction.actions.push(Effect::Transcribe {
            take,
            route: Route::Primary,
        });
    }

    fn lose_microphone(&mut self, take: TakeId, reaction: &mut Reaction) {
        if self
            .recording
            .is_some_and(|recording| recording.take == take)
        {
            self.recording = None;
        } else if !self.remove(take) {
            return;
        }
        self.notice = Some(Notice::MicrophoneUnavailable);
        reaction.cues.push(Cue::Failure);
        self.paste_ready(reaction);
    }

    fn receive_recording(&mut self, take: TakeId, heard_speech: bool, reaction: &mut Reaction) {
        let Some(pending) = self.find(take) else {
            return;
        };
        if heard_speech {
            pending.stage = Stage::STARTED;
            reaction.actions.push(Effect::Transcribe {
                take,
                route: Route::Primary,
            });
        } else {
            self.hear_nothing(take, reaction);
        }
    }

    fn receive_text(&mut self, take: TakeId, route: Route, text: &str, reaction: &mut Reaction) {
        let Some(pending) = self.find(take) else {
            return;
        };
        let Stage::Transcribing { primary, backup } = pending.stage else {
            return;
        };
        if primary == Attempt::Running && backup == Attempt::Running {
            reaction.actions.push(Effect::CancelTranscription { take });
        }
        let text = text.trim().to_owned();
        let verdict = if text.is_empty() {
            self.hear_nothing(take, reaction);
            Verdict::NothingHeard
        } else {
            pending.stage = Stage::Ready(text.clone());
            self.paste_ready(reaction);
            Verdict::Transcribed { route, text }
        };
        reaction.actions.push(Effect::Conclude { take, verdict });
    }

    fn start_backup(&mut self, take: TakeId, reaction: &mut Reaction) {
        if let Some(Pending {
            stage: Stage::Transcribing { backup, .. },
            ..
        }) = self.find(take)
            && *backup == Attempt::Unused
        {
            *backup = Attempt::Running;
            reaction.actions.push(Effect::Transcribe {
                take,
                route: Route::Fallback,
            });
        }
    }

    fn receive_failure(
        &mut self,
        take: TakeId,
        route: Route,
        failure: Failure,
        reaction: &mut Reaction,
    ) {
        let Some(Pending {
            stage: Stage::Transcribing { primary, backup },
            ..
        }) = self.find(take)
        else {
            return;
        };
        match route {
            Route::Primary => *primary = Attempt::Failed(failure),
            Route::Fallback => *backup = Attempt::Failed(failure),
        }
        match (*primary, *backup) {
            (Attempt::Failed(cause), Attempt::Failed(_)) => {
                self.remove(take);
                reaction.actions.push(Effect::Conclude {
                    take,
                    verdict: Verdict::Failed,
                });
                self.notice = Some(Notice::TranscriptionFailed {
                    take,
                    failure: cause,
                });
                reaction.cues.push(Cue::Failure);
                self.paste_ready(reaction);
            }
            (Attempt::Failed(_), Attempt::Unused) => self.start_backup(take, reaction),
            (Attempt::Running | Attempt::Unused, _) | (_, Attempt::Running) => {}
        }
    }

    fn hear_nothing(&mut self, take: TakeId, reaction: &mut Reaction) {
        self.remove(take);
        self.notice = Some(Notice::NothingHeard);
        reaction.cues.push(Cue::Nothing);
        self.paste_ready(reaction);
    }

    fn paste_ready(&mut self, reaction: &mut Reaction) {
        let ready = self
            .pending
            .iter()
            .take_while(|pending| matches!(pending.stage, Stage::Ready(_)))
            .count();
        for Pending { take, stage } in self.pending.drain(..ready) {
            if let Stage::Ready(text) = stage {
                reaction.actions.push(Effect::Paste { take, text });
            }
        }
        if ready > 0 {
            reaction.cues.push(Cue::Finish);
        }
    }

    fn find(&mut self, take: TakeId) -> Option<&mut Pending> {
        self.pending.iter_mut().find(|pending| pending.take == take)
    }

    fn remove(&mut self, take: TakeId) -> bool {
        let count = self.pending.len();
        self.pending.retain(|pending| pending.take != take);
        self.pending.len() != count
    }
}
