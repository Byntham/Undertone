mod compare;
mod wav;

use std::env;
use std::path::PathBuf;
use std::process::ExitCode;

const USAGE: &str = "\
usage: undertone models
       undertone compare <recording.wav>...

compare transcribes each recording with every audio model at its lowest reasoning level.";

fn main() -> ExitCode {
    let mut arguments = env::args().skip(1);
    let command = arguments.next();
    let recordings: Vec<PathBuf> = arguments.map(PathBuf::from).collect();
    match (command.as_deref(), recordings.is_empty()) {
        (Some("models"), true) => compare::print_models(),
        (Some("compare"), false) => compare::print_transcripts(&recordings),
        _ => {
            println!("{USAGE}");
            return ExitCode::FAILURE;
        }
    }
    ExitCode::SUCCESS
}
