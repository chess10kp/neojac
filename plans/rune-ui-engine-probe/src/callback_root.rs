//! Root-owned contexts. A token never owns or invokes a Jac context.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::{self, Receiver, Sender};

use crate::callback_token::{CallbackToken, Registration};

static NEXT_ROOT: AtomicU64 = AtomicU64::new(1);

pub(crate) struct CallbackRoot<T> {
    id: u64,
    generation: u64,
    contexts: HashMap<Registration, T>,
    send: Sender<Registration>,
    receive: Receiver<Registration>,
}

impl<T> CallbackRoot<T> {
    pub fn new() -> Self {
        let id = NEXT_ROOT
            .fetch_update(Ordering::Relaxed, Ordering::Relaxed, |id| id.checked_add(1))
            .expect("callback root ID exhausted");
        let (send, receive) = mpsc::channel();
        Self { id, generation: 0, contexts: HashMap::new(), send, receive }
    }

    pub fn register(&mut self, handler: u64, context: T) -> CallbackToken {
        self.generation = self.generation.checked_add(1).expect("callback ID exhausted");
        let id = Registration { root: self.id, handler, generation: self.generation };
        self.contexts.insert(id, context);
        CallbackToken::new(id, self.send.clone())
    }

    pub fn lookup(&self, token: &CallbackToken) -> Option<&T> {
        self.contexts.get(&token.registration()?)
    }

    /// Called at the owning thread's turn boundary, outside Rune's callbacks.
    pub fn drain(&mut self) -> usize {
        let before = self.contexts.len();
        for id in self.receive.try_iter() {
            self.contexts.remove(&id);
        }
        before - self.contexts.len()
    }

    pub fn is_empty(&self) -> bool {
        self.contexts.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    struct Context<'a>(&'a Cell<u32>);

    impl Drop for Context<'_> {
        fn drop(&mut self) {
            self.0.set(self.0.get() + 1);
        }
    }

    #[test]
    fn replacement_survives_a_release_from_an_older_generation() {
        let old = Cell::new(0);
        let new = Cell::new(0);
        let mut root = CallbackRoot::new();
        let first = root.register(4, Context(&old));
        let retained = first.clone();
        let second = root.register(4, Context(&new));
        first.retire();
        drop(first);
        root.drain();
        assert!(root.lookup(&retained).is_none());
        assert_eq!(old.get(), 0);
        drop(retained);
        root.drain();
        assert_eq!(old.get(), 1);
        assert!(root.lookup(&second).is_some());
        drop(second);
        root.drain();
        assert_eq!(new.get(), 1);
    }

    #[test]
    fn a_token_cannot_resolve_in_another_root_even_after_remount() {
        let mut original = CallbackRoot::new();
        let stale = original.register(1, "original");
        let mut other = CallbackRoot::new();
        let current = other.register(1, "current");
        assert_eq!(other.lookup(&stale), None);
        drop(original);
        let mut remounted = CallbackRoot::new();
        let fresh = remounted.register(1, "fresh");
        assert_eq!(remounted.lookup(&stale), None);
        assert_eq!(remounted.lookup(&fresh), Some(&"fresh"));
        assert_eq!(other.lookup(&current), Some(&"current"));
    }
}
