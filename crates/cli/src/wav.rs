use std::path::Path;
use std::time::Duration;
use std::{fs, io};

const HEADER_BYTES: u64 = 44;
const BYTES_PER_SECOND: u64 = 32_000;

pub(crate) fn length(path: &Path) -> io::Result<Duration> {
    let audio_bytes = fs::metadata(path)?.len().saturating_sub(HEADER_BYTES);
    Ok(Duration::from_millis(
        audio_bytes * 1_000 / BYTES_PER_SECOND,
    ))
}
