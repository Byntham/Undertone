use std::thread::sleep;
use std::time::Duration;

pub(crate) fn wait(milliseconds: u64) {
    sleep(Duration::from_millis(milliseconds));
}
