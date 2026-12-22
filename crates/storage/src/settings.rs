use std::path::{Path, PathBuf};
use std::{fs, io};

use serde::{Deserialize, Serialize};
use undertone_core::model::{ModelChoice, ProviderKind};
use undertone_core::vocabulary::Entry;

use crate::file;

#[derive(Clone, Debug, Deserialize, PartialEq, Eq, Serialize)]
#[serde(default)]
pub struct Settings {
    pub primary: ModelChoice,
    pub fallback: Option<ModelChoice>,
    pub vocabulary: Vec<Entry>,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            primary: ModelChoice {
                provider: ProviderKind::Antigravity,
                model: "gemini-helium".to_owned(),
                reasoning: "low".to_owned(),
            },
            fallback: Some(ModelChoice {
                provider: ProviderKind::Codex,
                model: "gpt-6.3-astra".to_owned(),
                reasoning: "low".to_owned(),
            }),
            vocabulary: Vec::new(),
        }
    }
}

#[derive(Debug)]
pub struct SettingsFile {
    path: PathBuf,
}

impl SettingsFile {
    pub fn inside(folder: &Path) -> io::Result<Self> {
        fs::create_dir_all(folder)?;
        Ok(Self {
            path: folder.join("settings.json"),
        })
    }

    pub fn load(&self) -> io::Result<Settings> {
        match file::load(&self.path) {
            Ok(settings) => Ok(settings.unwrap_or_default()),
            Err(error)
                if matches!(
                    error.kind(),
                    io::ErrorKind::InvalidData | io::ErrorKind::UnexpectedEof
                ) =>
            {
                fs::rename(&self.path, self.path.with_extension("unreadable.json"))?;
                Ok(Settings::default())
            }
            Err(error) => Err(error),
        }
    }

    pub fn save(&self, settings: &Settings) -> io::Result<()> {
        file::save(&self.path, settings)
    }
}
