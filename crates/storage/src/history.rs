use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::UNIX_EPOCH;
use std::{fs, io};

use serde::{Deserialize, Serialize};
use undertone_core::dictation::TakeId;

use crate::{file, wav};

const SHORTEST_WORTH_RECOVERING_MILLISECONDS: u64 = 500;
const KEPT_MILLISECONDS: u64 = 7 * 24 * 60 * 60 * 1_000;

#[derive(Clone, Copy, Debug, Default, Deserialize, PartialEq, Eq, Serialize)]
pub enum Outcome {
    #[default]
    Unfinished,
    Transcribed,
    NothingHeard,
    Cancelled,
    Failed,
}

#[derive(Clone, Debug, Deserialize, PartialEq, Eq, Serialize)]
pub struct Dictated {
    pub take: u64,
    pub recorded_at_milliseconds: u64,
    pub length_milliseconds: u64,
    #[serde(default)]
    pub outcome: Outcome,
    pub text: Option<String>,
    pub model: Option<String>,
    pub app: Option<String>,
}

#[derive(Clone, Debug)]
pub struct History {
    folder: PathBuf,
    writing: Arc<Mutex<()>>,
}

impl History {
    pub fn inside(folder: &Path) -> io::Result<Self> {
        let folder = folder.join("history");
        fs::create_dir_all(&folder)?;
        Ok(Self {
            folder,
            writing: Arc::default(),
        })
    }

    pub fn recording(&self, take: TakeId) -> PathBuf {
        self.folder.join(format!("{}.wav", take.0))
    }

    fn details(&self, take: TakeId) -> PathBuf {
        self.folder.join(format!("{}.json", take.0))
    }

    fn write(&self) -> MutexGuard<'_, ()> {
        self.writing.lock().unwrap_or_else(PoisonError::into_inner)
    }

    pub fn save(&self, dictated: &Dictated) -> io::Result<()> {
        let _writing = self.write();
        file::save(&self.details(TakeId(dictated.take)), dictated)
    }

    pub fn update(&self, take: TakeId, change: impl FnOnce(&mut Dictated)) -> io::Result<()> {
        let _writing = self.write();
        let path = self.details(take);
        if let Some(mut dictated) = file::load(&path)? {
            change(&mut dictated);
            file::save(&path, &dictated)?;
        }
        Ok(())
    }

    pub fn find(&self, take: TakeId) -> io::Result<Option<Dictated>> {
        file::load(&self.details(take))
    }

    pub fn remove(&self, take: TakeId) -> io::Result<()> {
        let _writing = self.write();
        for path in [
            self.recording(take),
            self.rewritten(take),
            self.details(take),
        ] {
            match fs::remove_file(path) {
                Err(error) if error.kind() != io::ErrorKind::NotFound => return Err(error),
                Ok(()) | Err(_) => {}
            }
        }
        Ok(())
    }

    pub fn newest_first(&self) -> io::Result<Vec<Dictated>> {
        let mut all = Vec::new();
        for take in self.takes()? {
            if let Ok(Some(dictated)) = self.find(take) {
                all.push(dictated);
            }
        }
        all.sort_by_key(|dictated| std::cmp::Reverse(dictated.take));
        Ok(all)
    }

    pub fn next_take(&self) -> io::Result<TakeId> {
        let last = self.takes()?.into_iter().map(|take| take.0).max();
        Ok(TakeId(last.unwrap_or_default() + 1))
    }

    pub fn recover_interrupted(&self) -> io::Result<()> {
        for entry in fs::read_dir(&self.folder)? {
            let path = entry?.path();
            if path.extension().is_some_and(|kind| kind == "unfinished") {
                fs::remove_file(path)?;
            }
        }
        for take in self.takes()? {
            self.adopt_rewritten(take).ok();
            let is_known = matches!(self.find(take), Ok(Some(_)));
            if !is_known && self.recording(take).is_file() {
                self.recover(take).ok();
            }
        }
        Ok(())
    }

    fn adopt_rewritten(&self, take: TakeId) -> io::Result<()> {
        let (rewritten, original) = (self.rewritten(take), self.recording(take));
        if fs::metadata(&rewritten)?.len() > fs::metadata(&original).map_or(0, |found| found.len())
        {
            fs::rename(rewritten, original)
        } else {
            fs::remove_file(rewritten)
        }
    }

    fn rewritten(&self, take: TakeId) -> PathBuf {
        self.folder.join(format!("rewritten-{}.wav", take.0))
    }

    fn recover(&self, take: TakeId) -> io::Result<()> {
        let audio = self.recording(take);
        let recorded_at = fs::metadata(&audio)?.modified()?.duration_since(UNIX_EPOCH);
        let Some(recovered) = wav::recover(&audio)? else {
            return Ok(());
        };
        if recovered.milliseconds < SHORTEST_WORTH_RECOVERING_MILLISECONDS {
            return self.remove(take);
        }
        self.save(&Dictated {
            take: take.0,
            recorded_at_milliseconds: recorded_at
                .ok()
                .and_then(|age| u64::try_from(age.as_millis()).ok())
                .unwrap_or_default(),
            length_milliseconds: recovered.milliseconds,
            outcome: Outcome::Unfinished,
            text: None,
            model: None,
            app: None,
        })
    }

    pub fn forget_old(&self, now_milliseconds: u64) -> io::Result<()> {
        for dictated in self.newest_first()? {
            let age = now_milliseconds.saturating_sub(dictated.recorded_at_milliseconds);
            if age > KEPT_MILLISECONDS {
                self.remove(TakeId(dictated.take))?;
            }
        }
        Ok(())
    }

    fn takes(&self) -> io::Result<Vec<TakeId>> {
        let mut takes = Vec::new();
        for entry in fs::read_dir(&self.folder)? {
            let path = entry?.path();
            let number = path.file_stem().and_then(|stem| stem.to_str());
            takes.extend(number.and_then(|number| number.parse().ok()).map(TakeId));
        }
        takes.sort_unstable();
        takes.dedup();
        Ok(takes)
    }
}
