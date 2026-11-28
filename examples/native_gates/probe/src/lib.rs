//! The four capabilities issue #90 was gated on, in miniature.

pub use dep::{Color, palette};

/// A closure Rust keeps: the program gives a Jac lambda, and this holds and
/// calls it whenever it is fired.
pub struct Hook {
    f: Box<dyn Fn(i64) -> i64>,
}

impl Hook {
    pub fn new(f: impl Fn(i64) -> i64 + 'static) -> Hook {
        Hook { f: Box::new(f) }
    }

    /// The retained callback runs here, long after `new` returned.
    pub fn fire(&self, x: i64) -> i64 {
        (self.f)(x)
    }
}

/// A generic taken from the argument, of a function.
pub fn loudly(s: impl AsRef<str>) -> String {
    s.as_ref().to_uppercase()
}

/// A value whose method waits in Rust; another thread opens it.
pub struct Gate {
    open: std::sync::Mutex<bool>,
    cv: std::sync::Condvar,
}

impl Gate {
    pub fn new() -> Gate {
        Gate { open: std::sync::Mutex::new(false), cv: std::sync::Condvar::new() }
    }

    pub fn open(&self) {
        *self.open.lock().unwrap() = true;
        self.cv.notify_all();
    }

    /// Waits without the program's lock; the other thread opens it meanwhile.
    pub fn pass(&self, ms: u64) -> bool {
        let guard = self.open.lock().unwrap();
        let (guard, timeout) = self
            .cv
            .wait_timeout_while(guard, std::time::Duration::from_millis(ms), |open| !*open)
            .unwrap();
        *guard && !timeout.timed_out()
    }
}

/// Sleeps in Rust (no program lock from a task's call), for the wait check.
pub fn nap(ms: u64) -> u64 {
    std::thread::sleep(std::time::Duration::from_millis(ms));
    ms
}
