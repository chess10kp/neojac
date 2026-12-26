//! Values Rune edits through `&mut App`: text box drafts and widget states.
//!
//! Rune keeps them in the app while it has control. While Jac code runs, `lend` moves them into
//! a thread-local store, so a handler reads and writes them without borrowing the app again.

use std::any::Any;
use std::cell::RefCell;
use std::rc::{Rc, Weak};

use super::*;

/// Values owned through handles. A handle is its allocation, never a reused index: a value goes
/// once the program drops every copy of its handle.
pub(crate) struct Slots<T> {
    entries: Vec<(Weak<()>, T)>,
}

impl<T> Default for Slots<T> {
    fn default() -> Self {
        Slots { entries: Vec::new() }
    }
}

impl<T> Slots<T> {
    /// Frees the values whose handles are all dropped.
    pub(crate) fn sweep(&mut self) {
        self.entries.retain(|(id, _)| id.strong_count() > 0);
    }

    #[cfg(test)]
    pub(crate) fn len(&self) -> usize {
        self.entries.len()
    }

    pub(crate) fn insert(&mut self, value: T) -> Rc<()> {
        self.sweep();
        let id = Rc::new(());
        self.entries.push((Rc::downgrade(&id), value));
        id
    }

    pub(crate) fn get(&self, id: &Rc<()>) -> Option<&T> {
        self.entries.iter().find(|(at, _)| at.as_ptr() == Rc::as_ptr(id)).map(|(_, value)| value)
    }

    pub(crate) fn get_mut(&mut self, id: &Rc<()>) -> Option<&mut T> {
        self.entries.iter_mut().find(|(at, _)| at.as_ptr() == Rc::as_ptr(id)).map(|(_, value)| value)
    }
}

/// Everything Jac owns a handle to.
#[derive(Default)]
pub(crate) struct Store {
    pub(crate) drafts: Slots<rune::TextEdit>,
    pub(crate) states: Slots<Box<dyn Any>>,
}

impl Store {
    fn take_from(&mut self, from: &mut Store) {
        self.drafts.entries.append(&mut from.drafts.entries);
        self.states.entries.append(&mut from.states.entries);
    }
}

thread_local! {
    static STORE: RefCell<Store> = RefCell::new(Store::default());
}

/// Runs Jac code with the app's values in the store.
pub(crate) fn lend<R>(store: &mut Store, call: impl FnOnce() -> R) -> R {
    STORE.with(|lent| lent.borrow_mut().take_from(store));
    let answer = call();
    STORE.with(|lent| store.take_from(&mut lent.borrow_mut()));
    answer
}

/// Gives the app the values made before the window opened.
pub(crate) fn adopt(app: &mut App) {
    STORE.with(|lent| app.store.take_from(&mut lent.borrow_mut()));
}

/// The store while Jac code runs.
pub(crate) fn with_store<R>(call: impl FnOnce(&mut Store) -> R) -> R {
    STORE.with(|lent| call(&mut lent.borrow_mut()))
}

/// A widget's state, made by Jac and edited by Rune.
#[derive(Clone)]
pub struct StateId(Rc<()>);

/// Makes a state Jac holds through the handle.
pub(crate) fn new_state<T: 'static>(value: T) -> StateId {
    with_store(|store| StateId(store.states.insert(Box::new(value))))
}

/// Reads or changes a state from Jac code.
pub(crate) fn with_state<T: 'static, R>(id: &StateId, call: impl FnOnce(&mut T) -> R) -> Option<R> {
    with_store(|store| store.states.get_mut(&id.0).and_then(|value| value.downcast_mut::<T>()).map(call))
}

/// The state a view pass draws.
pub(crate) fn state<'a, T: 'static>(app: &'a App, id: &StateId) -> &'a T {
    app.store.states.get(&id.0).and_then(|value| value.downcast_ref::<T>()).expect("state held by the scene")
}

/// The state a Rune handler changes.
pub(crate) fn state_mut<'a, T: 'static>(app: &'a mut App, id: &StateId) -> &'a mut T {
    app.store.states.get_mut(&id.0).and_then(|value| value.downcast_mut::<T>()).expect("state held by the scene")
}

/// Lends Rune the state it edits, as a widget's lens.
pub(crate) fn lens<T: 'static>(id: &StateId) -> impl for<'a> Fn(&'a mut App) -> &'a mut T + 'static {
    let id = id.clone();
    move |app| state_mut(app, &id)
}

/// Typed handle for generated Rune edit lenses. The mutable borrow never crosses into Jac.
pub struct EditSlot<T>(StateId, std::marker::PhantomData<T>);

impl<T> Clone for EditSlot<T> {
    fn clone(&self) -> Self {
        Self(self.0.clone(), std::marker::PhantomData)
    }
}

impl<T: 'static> EditSlot<T> {
    pub fn new(value: T) -> Self {
        Self(new_state(value), std::marker::PhantomData)
    }

    pub fn replace(&self, value: T) -> Option<T> {
        with_state(&self.0, |current| std::mem::replace(current, value))
    }

    pub(crate) fn edit<'a>(&self, app: &'a mut App) -> &'a mut T {
        state_mut(app, &self.0)
    }
}

impl<T: Clone + 'static> EditSlot<T> {
    pub fn snapshot(&self) -> Option<T> {
        with_state(&self.0, |value: &mut T| value.clone())
    }
}
