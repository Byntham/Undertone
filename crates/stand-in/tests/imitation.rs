use std::os::unix::fs::symlink;
use std::path::Path;
use std::time::Duration;
use std::{fs, io};

use undertone_core::dictation::Failure;
use undertone_providers::{Antigravity, Cancel, Codex, Job, Provider, Setup, Tools};

fn transcribe(name: &str, script: &str) -> io::Result<Result<String, Failure>> {
    let folder = tempfile::tempdir()?;
    let inside = |path: &str| folder.path().join(path);
    symlink(env!("CARGO_BIN_EXE_stand-in"), inside(name))?;
    fs::write(inside(name).with_extension("json"), script)?;
    fs::write(inside("recording.wav"), "audio")?;
    let tools = Tools::Inside(folder.path().to_owned());
    let provider = provider(name, &inside("workspace"), tools);
    let offered = provider.models().map(|models| models.into_iter().next());
    let Ok(Some(model)) = offered else {
        return Err(io::Error::other("it offered no model that hears audio"));
    };
    let job = Job {
        audio: inside("recording.wav"),
        length: Duration::from_secs(1),
        setup: Setup {
            model: model.id,
            reasoning: "low".to_owned(),
            instructions: "Transcribe.".to_owned(),
        },
    };
    Ok(provider.transcribe(&job, &Cancel::default()))
}

fn provider(name: &str, workspace: &Path, tools: Tools) -> Box<dyn Provider> {
    match name {
        "agy" => Box::new(Antigravity::new(workspace.to_owned(), tools)),
        _ => Box::new(Codex::new(workspace.to_owned(), tools)),
    }
}

#[test]
fn undertone_cannot_tell_the_stand_in_from_the_real_programs() {
    for name in ["agy", "codex"] {
        assert_eq!(
            transcribe(name, r#"{ "text": "Hello there." }"#).unwrap(),
            Ok("Hello there.".to_owned())
        );
        assert_eq!(
            transcribe(name, r#"{ "behaviour": "quota-reached" }"#).unwrap(),
            Err(Failure::QuotaReached)
        );
        assert_eq!(
            transcribe(name, r#"{ "behaviour": "quit" }"#).unwrap(),
            Err(Failure::Unreachable)
        );
    }
}
