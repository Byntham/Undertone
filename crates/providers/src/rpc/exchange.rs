use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
use std::time::Duration;

use serde::de::DeserializeOwned;
use serde_json::Value;
use undertone_core::dictation::Failure;

use super::connection::Connection;
use super::message::Signal;
use crate::clock::Deadline;
use crate::note;

#[derive(Debug)]
pub(crate) struct Exchange {
    sender: Sender<Signal>,
    receiver: Receiver<Signal>,
    deadline: Deadline,
}

impl Exchange {
    pub(crate) fn lasting(patience: Duration) -> Self {
        let (sender, receiver) = channel();
        Self {
            sender,
            receiver,
            deadline: Deadline::after(patience),
        }
    }

    pub(crate) fn listener(&self) -> Sender<Signal> {
        self.sender.clone()
    }

    pub(crate) fn next(&self) -> Result<Signal, Failure> {
        match self.receiver.recv_timeout(self.deadline.remaining()) {
            Ok(Signal::Closed) | Err(RecvTimeoutError::Disconnected) => Err(Failure::Unreachable),
            Ok(signal) => Ok(signal),
            Err(RecvTimeoutError::Timeout) => Err(Failure::TimedOut),
        }
    }

    pub(crate) fn call<T: DeserializeOwned>(
        &self,
        connection: &Connection,
        method: &str,
        params: &Value,
    ) -> Result<T, Failure> {
        connection.request(method, params, self.listener());
        loop {
            match self.next()? {
                Signal::Reply(Ok(reply)) => {
                    return serde_json::from_value(reply).map_err(|_| {
                        note(format_args!("{method} answered in an unknown shape"));
                        Failure::ProviderOutdated
                    });
                }
                Signal::Reply(Err(error)) => {
                    let code = error.code;
                    let failure = Failure::from(error);
                    note(format_args!("{method} failed: {code} {failure:?}"));
                    return Err(failure);
                }
                Signal::Cancelled => return Err(Failure::Cancelled),
                Signal::Notification { .. } | Signal::Refused | Signal::Closed => {}
            }
        }
    }
}
