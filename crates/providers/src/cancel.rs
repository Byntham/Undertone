use std::sync::mpsc::Sender;
use std::sync::{Arc, Mutex, PoisonError};

use undertone_core::dictation::Failure;

use crate::rpc::Signal;

#[derive(Debug, Default)]
struct State {
    cancelled: bool,
    listener: Option<Sender<Signal>>,
}

#[derive(Clone, Debug, Default)]
pub struct Cancel {
    state: Arc<Mutex<State>>,
}

impl Cancel {
    pub fn cancel(&self) {
        let mut state = self.state.lock().unwrap_or_else(PoisonError::into_inner);
        state.cancelled = true;
        if let Some(listener) = state.listener.take() {
            listener.send(Signal::Cancelled).ok();
        }
    }

    pub fn is_same(&self, other: &Self) -> bool {
        Arc::ptr_eq(&self.state, &other.state)
    }

    pub(crate) fn check(&self) -> Result<(), Failure> {
        let state = self.state.lock().unwrap_or_else(PoisonError::into_inner);
        if state.cancelled {
            Err(Failure::Cancelled)
        } else {
            Ok(())
        }
    }

    pub(crate) fn notify(&self, listener: Sender<Signal>) {
        let mut state = self.state.lock().unwrap_or_else(PoisonError::into_inner);
        if state.cancelled {
            listener.send(Signal::Cancelled).ok();
        } else {
            state.listener = Some(listener);
        }
    }
}
