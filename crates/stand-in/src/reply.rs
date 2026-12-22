use std::io::{Write, stdout};

use serde_json::Value;

pub(crate) fn send(message: &Value) {
    let mut line = message.to_string();
    line.push('\n');
    let mut out = stdout().lock();
    out.write_all(line.as_bytes())
        .and_then(|()| out.flush())
        .ok();
}
