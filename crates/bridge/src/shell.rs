use undertone_core::dictation::{Cue, Screen};

#[uniffi::export(with_foreign)]
pub trait Shell: Send + Sync {
    fn start_recorder(&self, take: u64, path: String);
    fn finish_recorder(&self, take: u64);
    fn discard_recorder(&self, take: u64);
    fn paste(&self, take: u64, text: String);
    fn show(&self, screen: Screen);
    fn play(&self, cue: Cue);
    fn history_changed(&self);
}
