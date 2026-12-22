use std::collections::HashMap;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::process::CommandExt;
use std::process::{Child, ChildStdin, ChildStdout, Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread;

use serde_json::{Value, json};
use undertone_core::dictation::Failure;

use super::message::{Dialect, Incoming, Signal};

const METHOD_NOT_FOUND: i64 = -32601;

#[derive(Debug)]
struct Routes {
    dialect: Dialect,
    outbox: Sender<String>,
    replies: Mutex<HashMap<u64, Sender<Signal>>>,
    conversations: Mutex<HashMap<String, Sender<Signal>>>,
    closed: AtomicBool,
}

#[derive(Debug)]
pub(crate) struct Connection {
    routes: Arc<Routes>,
    child: Mutex<Child>,
    next_id: AtomicU64,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Connection {
    pub(crate) fn open(dialect: Dialect, command: &mut Command) -> Result<Self, Failure> {
        let mut child = command
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .process_group(0)
            .spawn()
            .map_err(|_| Failure::ProviderMissing)?;
        let (Some(input), Some(output)) = (child.stdin.take(), child.stdout.take()) else {
            return Err(Failure::Unreachable);
        };
        let (outbox, letters) = channel();
        let routes = Arc::new(Routes {
            dialect,
            outbox,
            replies: Mutex::default(),
            conversations: Mutex::default(),
            closed: AtomicBool::new(false),
        });
        let reader = Arc::clone(&routes);
        thread::spawn(move || reader.read(output));
        thread::spawn(move || write(input, &letters));
        Ok(Self {
            routes,
            child: Mutex::new(child),
            next_id: AtomicU64::new(1),
        })
    }

    pub(crate) fn is_open(&self) -> bool {
        !self.routes.closed.load(Ordering::Acquire)
    }

    pub(crate) fn request(&self, method: &str, params: &Value, listener: Sender<Signal>) {
        let id = self.next_id.fetch_add(1, Ordering::Relaxed);
        lock(&self.routes.replies).insert(id, listener);
        self.routes
            .send(json!({ "id": id, "method": method, "params": params }));
        if !self.is_open() {
            self.routes.close();
        }
    }

    pub(crate) fn request_without_waiting(&self, method: &str, params: &Value) {
        let (unheard, _) = channel();
        self.request(method, params, unheard);
    }

    pub(crate) fn notify(&self, method: &str, params: &Value) {
        self.routes
            .send(json!({ "method": method, "params": params }));
    }

    pub(crate) fn subscribe(&self, conversation: &str, listener: Sender<Signal>) {
        lock(&self.routes.conversations).insert(conversation.to_owned(), listener);
    }

    pub(crate) fn unsubscribe(&self, conversation: &str) {
        lock(&self.routes.conversations).remove(conversation);
    }
}

impl Drop for Connection {
    fn drop(&mut self) {
        let mut child = lock(&self.child);
        let group = format!("-{}", child.id());
        Command::new("/bin/kill")
            .args(["-KILL", "--", &group])
            .stderr(Stdio::null())
            .status()
            .ok();
        child.kill().ok();
        child.wait().ok();
    }
}

impl Routes {
    fn send(&self, body: Value) {
        let mut line = self.dialect.envelope(body).to_string();
        line.push('\n');
        if self.outbox.send(line).is_err() {
            self.close();
        }
    }

    fn read(&self, output: ChildStdout) {
        for line in BufReader::new(output).lines() {
            let Ok(line) = line else { break };
            if let Ok(message) = serde_json::from_str::<Incoming>(&line) {
                self.route(message);
            }
        }
        self.close();
    }

    fn route(&self, message: Incoming) {
        let Some(method) = message.method else {
            let id = message.id.as_ref().and_then(Value::as_u64);
            if let Some(listener) = id.and_then(|id| lock(&self.replies).remove(&id)) {
                let reply = message.error.map_or(Ok(message.result), Err);
                listener.send(Signal::Reply(reply)).ok();
            }
            return;
        };
        let listener = self
            .dialect
            .conversation(&message.params)
            .and_then(|conversation| lock(&self.conversations).get(conversation).cloned());
        let signal = if let Some(id) = message.id {
            self.send(json!({
                "id": id,
                "error": { "code": METHOD_NOT_FOUND, "message": "Undertone only accepts text." },
            }));
            Signal::Refused
        } else {
            Signal::Notification {
                method,
                params: message.params,
            }
        };
        if let Some(listener) = listener {
            listener.send(signal).ok();
        }
    }

    fn close(&self) {
        self.closed.store(true, Ordering::Release);
        let waiting: Vec<_> = lock(&self.replies)
            .drain()
            .map(|(_, sender)| sender)
            .collect();
        let subscribed: Vec<_> = lock(&self.conversations)
            .drain()
            .map(|(_, sender)| sender)
            .collect();
        for listener in waiting.into_iter().chain(subscribed) {
            listener.send(Signal::Closed).ok();
        }
    }
}

fn write(mut input: ChildStdin, letters: &Receiver<String>) {
    for letter in letters {
        let written = input
            .write_all(letter.as_bytes())
            .and_then(|()| input.flush());
        if written.is_err() {
            return;
        }
    }
}
