use std::fs::{self, File, TryLockError};
use std::io;
use std::path::Path;

#[derive(Debug)]
pub struct Claim {
    _held: File,
}

impl Claim {
    pub fn on(folder: &Path) -> io::Result<Self> {
        fs::create_dir_all(folder)?;
        let file = File::create(folder.join("in-use.lock"))?;
        match file.try_lock() {
            Ok(()) => Ok(Self { _held: file }),
            Err(TryLockError::WouldBlock) => Err(io::Error::new(
                io::ErrorKind::ResourceBusy,
                "Undertone is already running.",
            )),
            Err(TryLockError::Error(error)) => Err(error),
        }
    }
}
