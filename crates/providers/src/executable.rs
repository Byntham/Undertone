use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::{env, fs};

const SHARED: &[&str] = &["/opt/homebrew/bin", "/usr/local/bin"];
const PERSONAL: &[&str] = &[".local/bin", ".volta/bin", ".bun/bin", ".npm-global/bin"];

fn folders() -> Vec<PathBuf> {
    let home = env::home_dir().unwrap_or_default();
    let path = env::var_os("PATH").unwrap_or_default();
    let personal = PERSONAL.iter().map(|folder| home.join(folder));
    personal
        .chain(env::split_paths(&path))
        .chain(SHARED.iter().map(PathBuf::from))
        .chain(node_versions(&home))
        .collect()
}

fn node_versions(home: &Path) -> Vec<PathBuf> {
    let mut versions: Vec<PathBuf> = fs::read_dir(home.join(".nvm/versions/node"))
        .into_iter()
        .flatten()
        .flatten()
        .map(|version| version.path().join("bin"))
        .collect();
    versions.sort_by_key(|folder| std::cmp::Reverse(folder.clone()));
    versions
}

#[derive(Clone, Debug)]
pub enum Tools {
    Installed,
    Inside(PathBuf),
}

impl Tools {
    pub(crate) fn find(&self, name: &str) -> Option<PathBuf> {
        let folders = match self {
            Self::Installed => folders(),
            Self::Inside(folder) => vec![folder.clone()],
        };
        folders
            .into_iter()
            .map(|folder| folder.join(name))
            .find(|candidate| candidate.is_file())
    }
}

pub(crate) fn search_path() -> OsString {
    env::join_paths(folders()).unwrap_or_default()
}
