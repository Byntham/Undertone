use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Eq, Hash, Serialize)]
pub enum ProviderKind {
    Antigravity,
    Codex,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Model {
    pub provider: ProviderKind,
    pub id: String,
    pub name: String,
    pub reasoning_levels: Vec<String>,
}

#[derive(Clone, Debug, Deserialize, PartialEq, Eq, Serialize)]
pub struct ModelChoice {
    pub provider: ProviderKind,
    pub model: String,
    pub reasoning: String,
}
