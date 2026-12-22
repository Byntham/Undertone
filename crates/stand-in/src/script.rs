use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::Path;

use serde::Deserialize;

const UNSCRIPTED: &str = "The stand-in answered.";

#[derive(Clone, Copy, Debug, Default, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "kebab-case")]
pub(crate) enum Behaviour {
    #[default]
    Answer,
    QuotaReached,
    Stall,
    Quit,
}

#[derive(Debug, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub(crate) struct Script {
    pub(crate) behaviour: Behaviour,
    pub(crate) text: String,
    pub(crate) after_milliseconds: u64,
}

impl Default for Script {
    fn default() -> Self {
        Self {
            behaviour: Behaviour::Answer,
            text: UNSCRIPTED.to_owned(),
            after_milliseconds: 0,
        }
    }
}

impl Script {
    pub(crate) fn beside(program: &Path) -> Result<Self, serde_json::Error> {
        fs::read(program.with_extension("json")).map_or_else(
            |_| Ok(Self::default()),
            |bytes| serde_json::from_slice(&bytes),
        )
    }

    pub(crate) fn note_asked(program: &Path) {
        OpenOptions::new()
            .create(true)
            .append(true)
            .open(program.with_extension("asked"))
            .and_then(|mut asked| writeln!(asked, "asked"))
            .ok();
    }
}
