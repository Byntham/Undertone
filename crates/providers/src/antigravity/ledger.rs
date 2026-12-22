use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::{env, fs, io};

use crate::{Tools, executable};

#[derive(Clone, Debug)]
pub(super) struct Ledger {
    folder: PathBuf,
    tools: Tools,
}

impl Ledger {
    pub(super) fn new(folder: PathBuf, tools: Tools) -> Self {
        Self { folder, tools }
    }

    pub(super) fn record(&self, session: &str) -> io::Result<()> {
        if !is_session_id(session) {
            return Err(io::Error::other("unexpected session id"));
        }
        fs::create_dir_all(&self.folder)?;
        fs::write(self.folder.join(session), "")
    }

    pub(super) fn erase(&self, sessions: &[String]) {
        let (Some(program), Some(home)) = (self.tools.find("agy"), env::home_dir()) else {
            return;
        };
        if sessions.is_empty() {
            return;
        }
        Command::new(program)
            .args(["conversations", "clean", "--yes"])
            .args(sessions)
            .env("PATH", executable::search_path())
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .ok();
        let store = home.join(".gemini/antigravity-cli");
        for session in sessions.iter().filter(|session| is_session_id(session)) {
            let logs = store.join("brain").join(session);
            fs::remove_dir_all(&logs).ok();
            let conversation = store.join("conversations").join(format!("{session}.db"));
            if !logs.exists() && !conversation.exists() {
                fs::remove_file(self.folder.join(session)).ok();
            }
        }
    }

    pub(super) fn recorded(&self) -> Vec<String> {
        fs::read_dir(&self.folder)
            .into_iter()
            .flatten()
            .flatten()
            .filter_map(|entry| entry.file_name().into_string().ok())
            .filter(|name| is_session_id(name))
            .collect()
    }
}

pub(super) fn empty_folder(workspace: &Path) -> io::Result<PathBuf> {
    let folder = workspace.join("empty");
    fs::create_dir_all(&folder)?;
    Ok(folder)
}

fn is_session_id(name: &str) -> bool {
    let groups: Vec<usize> = name.split('-').map(str::len).collect();
    groups == [8, 4, 4, 4, 12]
        && name
            .chars()
            .all(|character| character == '-' || character.is_ascii_hexdigit())
}

#[cfg(test)]
mod tests {
    use super::is_session_id;

    #[test]
    fn only_session_ids_can_name_a_folder_to_erase() {
        assert!(is_session_id("eaf5f8f9-dd5d-49a6-96e8-58dc25e7cb39"));
        assert!(!is_session_id(""));
        assert!(!is_session_id(".."));
        assert!(!is_session_id("../../../-dd5d-49a6-96e8-58dc25e7cb39"));
    }
}
