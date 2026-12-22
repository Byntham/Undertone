use std::path::PathBuf;
use std::time::Duration;

use undertone_core::dictation::Failure;
use undertone_core::model::Model;

use crate::Cancel;

const BASE_PATIENCE: Duration = Duration::from_secs(15);

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Setup {
    pub model: String,
    pub reasoning: String,
    pub instructions: String,
}

#[derive(Clone, Debug)]
pub struct Job {
    pub audio: PathBuf,
    pub length: Duration,
    pub setup: Setup,
}

impl Job {
    pub(crate) fn patience(&self) -> Duration {
        BASE_PATIENCE + self.length / 4
    }
}

pub trait Provider: Send + Sync {
    fn models(&self) -> Result<Vec<Model>, Failure>;
    fn prepare(&self, setup: &Setup) -> Result<(), Failure>;
    fn restart(&self);
    fn transcribe(&self, job: &Job, cancel: &Cancel) -> Result<String, Failure>;
}
