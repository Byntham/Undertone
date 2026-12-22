mod agy;
mod clock;
mod codex;
mod reply;
mod script;

use std::io::stdin;
use std::path::{Path, PathBuf};
use std::process::{ExitCode, exit, id};
use std::{env, thread};

use serde_json::{Value, json};

use crate::reply::send;
use crate::script::{Behaviour, Script};

struct Imitation {
    serving: &'static str,
    prompt: &'static str,
    answer: fn(&str, &str) -> Value,
    transcribe: fn(&Value, &Value, &Script),
}

const AGY: Imitation = Imitation {
    serving: "acp",
    prompt: "session/prompt",
    answer: agy::answer,
    transcribe: agy::transcribe,
};

const CODEX: Imitation = Imitation {
    serving: "app-server",
    prompt: "turn/start",
    answer: codex::answer,
    transcribe: codex::transcribe,
};

fn main() -> ExitCode {
    let arguments: Vec<String> = env::args().collect();
    let program = arguments.first().map(PathBuf::from).unwrap_or_default();
    let imitation = match program.file_name().and_then(|name| name.to_str()) {
        Some("agy") => AGY,
        Some("codex") => CODEX,
        _ => {
            println!("Copy this program under the name agy or codex.");
            return ExitCode::FAILURE;
        }
    };
    if arguments.get(1).map(String::as_str) == Some(imitation.serving) {
        serve(&imitation, &program);
    }
    ExitCode::SUCCESS
}

fn serve(imitation: &Imitation, program: &Path) {
    let requests = stdin()
        .lines()
        .map_while(Result::ok)
        .filter_map(|line| serde_json::from_str::<Value>(&line).ok());
    for (count, request) in requests.enumerate() {
        let (Some(id), Some(method)) = (
            request.get("id").cloned(),
            request.get("method").and_then(Value::as_str),
        ) else {
            continue;
        };
        if method != imitation.prompt {
            let result = (imitation.answer)(method, &conversation(count));
            send(&json!({ "jsonrpc": "2.0", "id": id, "result": result }));
            continue;
        }
        let Ok(script) = Script::beside(program) else {
            println!("The script beside {} does not parse.", program.display());
            exit(1);
        };
        Script::note_asked(program);
        let params = request.get("params").cloned().unwrap_or_default();
        let transcribe = imitation.transcribe;
        thread::spawn(move || {
            clock::wait(script.after_milliseconds);
            match script.behaviour {
                Behaviour::Answer | Behaviour::QuotaReached => transcribe(&id, &params, &script),
                Behaviour::Stall => {}
                Behaviour::Quit => exit(1),
            }
        });
    }
}

fn conversation(count: usize) -> String {
    format!("{:08x}-0000-4000-8000-{count:012x}", id())
}
