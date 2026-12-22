use std::path::Path;

use undertone_core::dictation::Failure;
use undertone_core::model::ProviderKind;
use undertone_providers::{Antigravity, Cancel, Codex, Job, Provider, Setup, Tools};

pub(crate) struct Providers {
    antigravity: Antigravity,
    codex: Codex,
}

impl Providers {
    pub(crate) fn inside(folder: &Path, tools: Tools) -> Self {
        Self {
            antigravity: Antigravity::new(folder.join("antigravity"), tools.clone()),
            codex: Codex::new(folder.join("codex"), tools),
        }
    }

    pub(crate) fn prepare(&self, kind: ProviderKind, setup: &Setup) -> Result<(), Failure> {
        self.replacing_if_stuck(kind, |provider| provider.prepare(setup))
    }

    pub(crate) fn transcribe(
        &self,
        kind: ProviderKind,
        job: &Job,
        cancel: &Cancel,
    ) -> Result<String, Failure> {
        self.replacing_if_stuck(kind, |provider| provider.transcribe(job, cancel))
    }

    fn replacing_if_stuck<T>(
        &self,
        kind: ProviderKind,
        work: impl FnOnce(&dyn Provider) -> Result<T, Failure>,
    ) -> Result<T, Failure> {
        let provider = self.get(kind);
        let result = work(provider);
        if matches!(result, Err(Failure::TimedOut)) {
            provider.restart();
        }
        result
    }

    pub(crate) fn get(&self, kind: ProviderKind) -> &dyn Provider {
        match kind {
            ProviderKind::Antigravity => &self.antigravity,
            ProviderKind::Codex => &self.codex,
        }
    }
}
