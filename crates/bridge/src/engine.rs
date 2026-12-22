use std::collections::HashMap;
use std::path::Path;
use std::sync::mpsc::{Receiver, Sender, channel};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread;
use std::time::Duration;

use undertone_core::dictation::{
    Dictation, Effect, Event, Failure, Moment, Route, TakeId, Verdict,
};
use undertone_core::model::ProviderKind;
use undertone_providers::{Cancel, Tools, note};
use undertone_storage::{Claim, Dictated, History, Outcome, Settings, SettingsFile};

use crate::clock::{Clock, after, unix_milliseconds};
use crate::providers::Providers;
use crate::transcription::{
    conclude, report, setup, slow_after, transcribe, transcribed, untranscribed,
};
use crate::{Input, ProviderStatus, Recorded, Shell, StorageError};

const WORTH_KEEPING_MILLISECONDS: u64 = 500;
const SLOW: Moment = Moment {
    milliseconds: 4_000,
};
const BETWEEN_CLEANUPS: Duration = Duration::from_secs(6 * 60 * 60);
const SETTLED: Duration = Duration::from_millis(150);

struct Shared {
    _claim: Claim,
    shell: Arc<dyn Shell>,
    providers: Providers,
    history: History,
    settings_file: SettingsFile,
    settings: Mutex<Settings>,
    cancels: Mutex<HashMap<(TakeId, Route), Cancel>>,
    events: Sender<Event>,
}

#[derive(uniffi::Object)]
pub struct Engine {
    shared: Arc<Shared>,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

#[uniffi::export]
impl Engine {
    #[uniffi::constructor]
    pub fn new(
        folder: String,
        tools: Option<String>,
        shell: Arc<dyn Shell>,
    ) -> Result<Arc<Self>, StorageError> {
        let folder = Path::new(&folder);
        let claim = Claim::on(folder)?;
        let settings_file = SettingsFile::inside(folder)?;
        let settings = settings_file.load()?;
        let history = History::inside(folder)?;
        history.recover_interrupted()?;
        let next_take = history.next_take()?;
        let (events, inbox) = channel();
        let shared = Arc::new(Shared {
            _claim: claim,
            shell,
            providers: Providers::inside(
                folder,
                tools.map_or(Tools::Installed, |inside| Tools::Inside(inside.into())),
            ),
            history,
            settings_file,
            settings: Mutex::new(settings),
            cancels: Mutex::default(),
            events,
        });
        let worker = Arc::clone(&shared);
        thread::spawn(move || worker.run(Dictation::starting_at(next_take), &inbox));
        shared.forget_old_dictations();
        shared.warm_up();
        Ok(Arc::new(Self { shared }))
    }

    pub fn send(&self, input: Input) {
        self.shared.post(match input {
            Input::HoldPressed => Event::HoldPressed,
            Input::HoldReleased => Event::HoldReleased,
            Input::HoldCombined => Event::HoldCombined,
            Input::TogglePressed => Event::TogglePressed,
            Input::EscapePressed => Event::EscapePressed,
            Input::ReturnPressed => Event::ReturnPressed,
            Input::StopClicked => Event::StopClicked,
            Input::CancelClicked => Event::CancelClicked,
            Input::RetryClicked => Event::RetryClicked,
            Input::NoticeExpired => Event::NoticeExpired,
        });
    }

    pub fn recorder_finished(&self, recorded: Recorded) {
        let take = TakeId(recorded.take);
        if recorded.heard_speech || recorded.length_milliseconds >= WORTH_KEEPING_MILLISECONDS {
            report(self.shared.history.save(&Dictated {
                take: recorded.take,
                recorded_at_milliseconds: unix_milliseconds(),
                length_milliseconds: recorded.length_milliseconds,
                outcome: if recorded.heard_speech {
                    Outcome::Unfinished
                } else {
                    Outcome::NothingHeard
                },
                text: None,
                model: None,
                app: None,
            }));
            self.shared.shell.history_changed();
        } else {
            report(self.shared.history.remove(take));
        }
        self.shared.post(Event::RecorderFinished {
            take,
            heard_speech: recorded.heard_speech,
        });
    }

    pub fn recorder_ready(&self, take: u64) {
        self.shared
            .post(Event::RecorderReady { take: TakeId(take) });
    }

    pub fn recorder_discarded(&self, take: u64) {
        report(self.shared.history.remove(TakeId(take)));
    }

    pub fn recorder_failed(&self, take: u64) {
        let take = TakeId(take);
        report(self.shared.history.remove(take));
        self.shared.post(Event::RecorderFailed { take });
    }

    pub fn pasted_into(&self, take: u64, app: String) {
        report(
            self.shared
                .history
                .update(TakeId(take), |dictated| dictated.app = Some(app)),
        );
        self.shared.shell.history_changed();
    }

    pub fn settings(&self) -> Settings {
        lock(&self.shared.settings).clone()
    }

    pub fn save_settings(&self, settings: Settings) -> Result<(), StorageError> {
        self.shared.settings_file.save(&settings)?;
        *lock(&self.shared.settings) = settings;
        self.shared.warm_up();
        Ok(())
    }

    pub fn provider_status(&self, provider: ProviderKind) -> ProviderStatus {
        match self.shared.providers.get(provider).models() {
            Ok(models) => ProviderStatus::Ready { models },
            Err(failure) => ProviderStatus::Unavailable { failure },
        }
    }

    pub fn history(&self) -> Result<Vec<Dictated>, StorageError> {
        Ok(self.shared.history.newest_first()?)
    }

    pub fn recording_path(&self, take: u64) -> String {
        self.shared
            .history
            .recording(TakeId(take))
            .to_string_lossy()
            .into_owned()
    }

    pub fn delete_dictation(&self, take: u64) -> Result<(), StorageError> {
        self.shared.history.remove(TakeId(take))?;
        self.shared.shell.history_changed();
        Ok(())
    }

    pub fn transcribe_again(&self, take: u64) -> Option<Failure> {
        let take = TakeId(take);
        let is_busy = lock(&self.shared.cancels)
            .keys()
            .any(|(busy, _)| *busy == take);
        if is_busy {
            return Some(Failure::Busy);
        }
        let settings = self.settings();
        let result = transcribe(
            &self.shared.providers,
            &self.shared.history,
            &settings,
            &settings.primary,
            take,
            &Cancel::default(),
        );
        let failure = match result {
            Ok(text) if text.is_empty() => {
                conclude(
                    &self.shared.history,
                    take,
                    untranscribed(Outcome::NothingHeard),
                );
                None
            }
            Ok(text) => {
                let model = Some(settings.primary.model);
                conclude(&self.shared.history, take, transcribed(text, model));
                None
            }
            Err(failure) => Some(failure),
        };
        self.shared.shell.history_changed();
        failure
    }
}

impl Shared {
    fn post(&self, event: Event) {
        if self.events.send(event).is_err() {
            note(format_args!("the dictation worker has stopped"));
        }
    }

    fn run(self: &Arc<Self>, mut dictation: Dictation, inbox: &Receiver<Event>) {
        let clock = Clock::start();
        for event in inbox {
            for effect in dictation.handle(event, clock.now()) {
                self.carry_out(effect);
            }
        }
    }

    fn carry_out(self: &Arc<Self>, effect: Effect) {
        match effect {
            Effect::StartRecorder { take } => {
                let path = self.history.recording(take);
                self.shell
                    .start_recorder(take.0, path.to_string_lossy().into_owned());
                self.warm_up();
            }
            Effect::AwaitSettledHold { take } => {
                let shared = Arc::clone(self);
                after(SETTLED, move || shared.post(Event::HoldSettled { take }));
            }
            Effect::FinishRecorder { take } => self.shell.finish_recorder(take.0),
            Effect::DiscardRecorder { take } => {
                self.shell.discard_recorder(take.0);
            }
            Effect::Transcribe { take, route } => self.transcribe(take, route),
            Effect::CancelTranscription { take } => {
                for route in [Route::Primary, Route::Fallback] {
                    if let Some(cancel) = lock(&self.cancels).remove(&(take, route)) {
                        cancel.cancel();
                    }
                }
            }
            Effect::Paste { take, text } => self.shell.paste(take.0, text),
            Effect::Conclude { take, verdict } => self.conclude(take, verdict),
            Effect::Show(screen) => self.shell.show(screen),
            Effect::Play(cue) => self.shell.play(cue),
        }
    }

    fn conclude(&self, take: TakeId, verdict: Verdict) {
        match verdict {
            Verdict::Transcribed { route, text } => {
                let settings = lock(&self.settings).clone();
                let model = match route {
                    Route::Primary => Some(settings.primary.model),
                    Route::Fallback => settings.fallback.map(|choice| choice.model),
                };
                conclude(&self.history, take, transcribed(text, model));
            }
            Verdict::NothingHeard => {
                conclude(&self.history, take, untranscribed(Outcome::NothingHeard));
            }
            Verdict::Cancelled => {
                conclude(&self.history, take, untranscribed(Outcome::Cancelled));
            }
            Verdict::Failed => conclude(&self.history, take, untranscribed(Outcome::Failed)),
        }
        self.shell.history_changed();
    }

    fn forget_old_dictations(self: &Arc<Self>) {
        report(self.history.forget_old(unix_milliseconds()));
        self.shell.history_changed();
        let shared = Arc::clone(self);
        after(BETWEEN_CLEANUPS, move || shared.forget_old_dictations());
    }

    fn warm_up(self: &Arc<Self>) {
        let settings = lock(&self.settings).clone();
        for choice in std::iter::once(&settings.primary).chain(&settings.fallback) {
            let (shared, provider) = (Arc::clone(self), choice.provider);
            let setup = setup(choice, &settings);
            thread::spawn(move || {
                if let Err(failure) = shared.providers.prepare(provider, &setup) {
                    note(format_args!("{provider:?} is not ready: {failure:?}"));
                }
            });
        }
    }

    fn transcribe(self: &Arc<Self>, take: TakeId, route: Route) {
        let cancel = Cancel::default();
        lock(&self.cancels).insert((take, route), cancel.clone());
        if route == Route::Primary {
            self.watch_for_slowness(take, &cancel);
        }
        let shared = Arc::clone(self);
        let clock = Clock::start();
        thread::spawn(move || {
            let settings = lock(&shared.settings).clone();
            let choice = match route {
                Route::Primary => Some(&settings.primary),
                Route::Fallback => settings.fallback.as_ref(),
            };
            let result = choice.map_or(Err(Failure::Unreachable), |choice| {
                transcribe(
                    &shared.providers,
                    &shared.history,
                    &settings,
                    choice,
                    take,
                    &cancel,
                )
            });
            if let (Some(choice), Err(Failure::Cancelled)) = (choice, &result)
                && clock.now() >= SLOW
            {
                shared.providers.get(choice.provider).restart();
                shared.warm_up();
            }
            shared.finish_attempt(take, route, &cancel);
            shared.post(match result {
                Ok(text) => Event::Transcribed { take, route, text },
                Err(failure) => {
                    if failure != Failure::Cancelled {
                        note(format_args!("{route:?} model failed: {failure:?}"));
                    }
                    Event::TranscriptionFailed {
                        take,
                        route,
                        failure,
                    }
                }
            });
        });
    }

    fn is_running(&self, take: TakeId, route: Route, attempt: &Cancel) -> bool {
        lock(&self.cancels)
            .get(&(take, route))
            .is_some_and(|running| running.is_same(attempt))
    }

    fn finish_attempt(&self, take: TakeId, route: Route, attempt: &Cancel) {
        if self.is_running(take, route, attempt) {
            lock(&self.cancels).remove(&(take, route));
        }
    }

    fn watch_for_slowness(self: &Arc<Self>, take: TakeId, attempt: &Cancel) {
        if lock(&self.settings).fallback.is_none() {
            return;
        }
        let length = self.history.find(take).ok().flatten();
        let length = length.map_or(0, |dictated| dictated.length_milliseconds);
        let (shared, attempt) = (Arc::clone(self), attempt.clone());
        after(slow_after(Duration::from_millis(length)), move || {
            if shared.is_running(take, Route::Primary, &attempt) {
                shared.post(Event::PrimarySlow { take });
            }
        });
    }
}
