use std::path::Path;
use std::{fs, io};

const BYTES_PER_MILLISECOND: usize = 32;

pub(crate) struct Recovered {
    pub(crate) milliseconds: u64,
}

pub(crate) fn recover(path: &Path) -> io::Result<Option<Recovered>> {
    let mut bytes = fs::read(path)?;
    let Some(start) = audio_start(&bytes) else {
        return Ok(None);
    };
    let audio = bytes.len() - start;
    let (Ok(audio_size), Ok(file_size)) = (u32::try_from(audio), u32::try_from(bytes.len() - 8))
    else {
        return Ok(None);
    };
    if let Some(field) = bytes.get_mut(start - 4..start) {
        field.copy_from_slice(&audio_size.to_le_bytes());
    }
    if let Some(field) = bytes.get_mut(4..8) {
        field.copy_from_slice(&file_size.to_le_bytes());
    }
    let repaired = path.with_extension("unfinished");
    fs::write(&repaired, &bytes)?;
    fs::rename(repaired, path)?;
    let milliseconds = u64::try_from(audio / BYTES_PER_MILLISECOND).unwrap_or_default();
    Ok(Some(Recovered { milliseconds }))
}

fn audio_start(bytes: &[u8]) -> Option<usize> {
    if bytes.get(..4)? != b"RIFF" || bytes.get(8..12)? != b"WAVE" {
        return None;
    }
    let mut position = 12;
    loop {
        let name = bytes.get(position..position + 4)?;
        let size = bytes.get(position + 4..position + 8)?;
        position += 8;
        if name == b"data" {
            return Some(position);
        }
        let size = u32::from_le_bytes(size.try_into().ok()?);
        position += usize::try_from(size).ok()?.next_multiple_of(2);
    }
}
