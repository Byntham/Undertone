use std::path::{Path, PathBuf};
use std::time::Instant;
use std::{env, thread};

use undertone_core::model::Model;
use undertone_core::prompt;
use undertone_core::vocabulary::Vocabulary;
use undertone_providers::{Antigravity, Cancel, Codex, Job, Provider, Setup, Tools};

use crate::wav;

fn providers() -> Vec<(&'static str, Box<dyn Provider>)> {
    let workspace = env::temp_dir().join("undertone-cli");
    vec![
        (
            "Antigravity",
            Box::new(Antigravity::new(
                workspace.join("antigravity"),
                Tools::Installed,
            )),
        ),
        (
            "Codex",
            Box::new(Codex::new(workspace.join("codex"), Tools::Installed)),
        ),
    ]
}

pub(crate) fn print_models() {
    for (name, provider) in providers() {
        match provider.models() {
            Ok(models) => {
                for model in models {
                    println!("{name}\t{}\t{}", model.id, model.reasoning_levels.join(","));
                }
            }
            Err(failure) => println!("{name}\t{failure:?}"),
        }
    }
}

pub(crate) fn print_transcripts(recordings: &[PathBuf]) {
    let providers = providers();
    thread::scope(|scope| {
        for (name, provider) in &providers {
            scope.spawn(move || match provider.models() {
                Ok(models) => thread::scope(|scope| {
                    for model in &models {
                        scope.spawn(move || {
                            for recording in recordings {
                                println!("{}", transcribe(provider.as_ref(), model, recording));
                            }
                        });
                    }
                }),
                Err(failure) => println!("{name}: {failure:?}"),
            });
        }
    });
}

fn transcribe(provider: &dyn Provider, model: &Model, recording: &Path) -> String {
    let Ok(length) = wav::length(recording) else {
        return format!("{}: cannot be read", recording.display());
    };
    let setup = Setup {
        model: model.id.clone(),
        reasoning: model.reasoning_levels.first().cloned().unwrap_or_default(),
        instructions: prompt::instructions(&Vocabulary::default()),
    };
    let Ok(audio) = recording.canonicalize() else {
        return format!("{}: cannot be read", recording.display());
    };
    let job = Job {
        audio,
        length,
        setup,
    };
    let prepared = provider.prepare(&job.setup);
    let started = Instant::now();
    let text = prepared.and_then(|()| provider.transcribe(&job, &Cancel::default()));
    format!(
        "{} | {} | {:.1}s of audio in {:.1}s | {}",
        recording.display(),
        model.name,
        length.as_secs_f32(),
        started.elapsed().as_secs_f32(),
        text.map_or_else(
            |failure| format!("{failure:?}"),
            |reply| format!("{:?}", prompt::read_reply(&reply, length))
        ),
    )
}
