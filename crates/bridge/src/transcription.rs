use std::io;
use std::time::Duration;

use undertone_core::dictation::{Failure, TakeId};
use undertone_core::model::ModelChoice;
use undertone_core::prompt::{self, Heard};
use undertone_core::vocabulary::Vocabulary;
use undertone_providers::{Cancel, Job, Setup, note};
use undertone_storage::{Dictated, History, Outcome, Settings};

use crate::providers::Providers;

pub(crate) fn setup(choice: &ModelChoice, settings: &Settings) -> Setup {
    Setup {
        model: choice.model.clone(),
        reasoning: choice.reasoning.clone(),
        instructions: prompt::instructions(&Vocabulary::new(settings.vocabulary.clone())),
    }
}

pub(crate) fn transcribe(
    providers: &Providers,
    history: &History,
    settings: &Settings,
    choice: &ModelChoice,
    take: TakeId,
    cancel: &Cancel,
) -> Result<String, Failure> {
    let dictated = history
        .find(take)
        .ok()
        .flatten()
        .ok_or(Failure::RecordingLost)?;
    let job = Job {
        audio: history.recording(take),
        length: Duration::from_millis(dictated.length_milliseconds),
        setup: setup(choice, settings),
    };
    let reply = providers.transcribe(choice.provider, &job, cancel)?;
    let spoken = match prompt::read_reply(&reply, job.length) {
        Heard::Speech(text) => text,
        Heard::Nothing => return Ok(String::new()),
        Heard::Unclear => return Err(Failure::Unclear),
    };
    Ok(Vocabulary::new(settings.vocabulary.clone()).apply(&spoken))
}

pub(crate) fn conclude(history: &History, take: TakeId, change: impl FnOnce(&mut Dictated)) {
    report(history.update(take, change));
}

pub(crate) fn transcribed(text: String, model: Option<String>) -> impl FnOnce(&mut Dictated) {
    move |dictated| {
        dictated.outcome = Outcome::Transcribed;
        dictated.text = Some(text);
        dictated.model = model;
    }
}

pub(crate) fn untranscribed(outcome: Outcome) -> impl FnOnce(&mut Dictated) {
    move |dictated| {
        if dictated.text.is_none() {
            dictated.outcome = outcome;
        }
    }
}

pub(crate) fn slow_after(length: Duration) -> Duration {
    Duration::from_secs(4) + length / 10
}

pub(crate) fn report(result: io::Result<()>) {
    if let Err(error) = result {
        note(format_args!("history could not be saved: {error}"));
    }
}
