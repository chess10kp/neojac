//! UI-thread callback ownership primitive. No Jac runtime entry occurs in Drop.

use std::cell::Cell;
use std::rc::Rc;
use std::sync::mpsc::Sender;

#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
pub(crate) struct Registration {
    pub root: u64,
    pub handler: u64,
    pub generation: u64,
}

#[derive(Clone)]
pub(crate) struct CallbackToken(Rc<Owner>);

struct Owner {
    registration: Registration,
    retired: Cell<bool>,
    release: Sender<Registration>,
}

impl CallbackToken {
    pub fn new(registration: Registration, release: Sender<Registration>) -> Self {
        Self(Rc::new(Owner { registration, retired: Cell::new(false), release }))
    }

    pub fn registration(&self) -> Option<Registration> {
        (!self.0.retired.get()).then_some(self.0.registration)
    }

    pub fn retire(&self) {
        self.0.retired.set(true);
    }
}

impl Drop for Owner {
    fn drop(&mut self) {
        // The root drains this queue on its UI thread. After root teardown,
        // registrations have already been cleared and the receiver is gone.
        let _ = self.release.send(self.registration);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc;

    #[test]
    fn retirement_disables_all_clones_and_only_last_drop_releases() {
        let registration = Registration { root: 1, handler: 2, generation: 3 };
        let (sender, receiver) = mpsc::channel();
        let token = CallbackToken::new(registration, sender);
        let clone = token.clone();

        assert_eq!(clone.registration(), Some(registration));
        token.retire();
        assert_eq!(clone.registration(), None);
        drop(token);
        assert_eq!(receiver.try_recv(), Err(mpsc::TryRecvError::Empty));
        drop(clone);
        assert_eq!(receiver.try_recv(), Ok(registration));
        assert_eq!(receiver.try_recv(), Err(mpsc::TryRecvError::Disconnected));
    }
}
