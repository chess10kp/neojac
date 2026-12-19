// Append after reactor.rs and async_window.rs on Linux. A snapshot belongs to
// the calling UI thread. Keep each descriptor open and unchanged while adding
// interests and installing the snapshot. The reactor duplicates the complete
// set during install, then releases the prior set before acknowledging.
pub struct DescriptorSnapshot {
    entries: RefCell<Option<Vec<reactor::Interest>>>,
    ui_thread: std::marker::PhantomData<std::rc::Rc<()>>,
}

impl DescriptorSnapshot {
    pub fn new() -> Self {
        Self {
            entries: RefCell::new(Some(Vec::new())),
            ui_thread: std::marker::PhantomData,
        }
    }

    /// Reject duplicate descriptors and empty masks. An invalid addition
    /// invalidates the batch so a caller cannot publish a partial snapshot.
    pub fn add(&self, number: i64, read: bool, write: bool) -> bool {
        let mut batch = self.entries.borrow_mut();
        let Some(entries) = batch.as_mut() else {
            return false;
        };
        if let Ok(fd) = i32::try_from(number) {
            if fd >= 0 && (read || write) && !entries.iter().any(|entry| entry.fd == fd) {
                entries.push(reactor::Interest { fd, read, write });
                return true;
            }
        }
        *batch = None;
        false
    }

    /// Consume the batch exactly once. Use a fresh empty batch to unload all
    /// descriptors. Each accepted generation signals at most once.
    pub fn install(&self, generation: i64) -> bool {
        let Some(entries) = self.entries.take() else {
            return false;
        };
        if generation <= 0 {
            return false;
        }
        ASYNC_REACTOR.with(|slot| {
            slot.borrow_mut()
                .as_mut()
                .is_some_and(|worker| worker.replace(generation as u64, &entries).is_ok())
        })
    }
}

#[cfg(test)]
mod multiple_interests_tests {
    use super::*;
    use std::io::{Read, Write};
    use std::os::fd::AsRawFd;
    use std::os::unix::net::UnixStream;
    use std::sync::mpsc::{self, Receiver, RecvTimeoutError};
    use std::time::Duration;

    fn with_reactor(test: impl FnOnce(Receiver<()>)) {
        struct Cleanup;
        impl Drop for Cleanup {
            fn drop(&mut self) {
                let mut worker = ASYNC_REACTOR.with(|slot| slot.take()).unwrap();
                worker.shutdown().unwrap();
            }
        }
        let (sender, wakes) = mpsc::channel();
        let worker = reactor::ReadinessReactor::new(move || {
            let _ = sender.send(());
        })
        .unwrap();
        assert!(
            ASYNC_REACTOR
                .with(|slot| slot.replace(Some(worker)))
                .is_none()
        );
        let _cleanup = Cleanup;
        test(wakes);
    }

    fn fd(socket: &UnixStream) -> i64 {
        i64::from(socket.as_raw_fd())
    }

    fn expect_wake(wakes: &Receiver<()>, generation: i64) {
        wakes.recv_timeout(Duration::from_secs(3)).unwrap();
        assert_eq!(ready_generation(), generation);
        assert_eq!(ready_generation(), 0);
    }

    fn expect_idle(wakes: &Receiver<()>) {
        assert_eq!(
            wakes.recv_timeout(Duration::from_millis(45)),
            Err(RecvTimeoutError::Timeout)
        );
        assert_eq!(ready_generation(), 0);
    }

    #[test]
    fn both_readers_wake_and_retired_reader_stays_disarmed() {
        for first in [0, 1] {
            with_reactor(|wakes| {
                let mut pairs = [UnixStream::pair().unwrap(), UnixStream::pair().unwrap()];
                let initial = DescriptorSnapshot::new();
                for (socket, _) in &pairs {
                    socket.set_nonblocking(true).unwrap();
                    assert!(initial.add(fd(socket), true, false));
                }
                assert!(initial.install(1));
                assert!(!initial.install(2) && !initial.add(fd(&pairs[0].0), true, false));
                pairs[first].1.write_all(b"A").unwrap();
                expect_wake(&wakes, 1);
                expect_idle(&wakes);
                let mut data = [0];
                pairs[first].0.read_exact(&mut data).unwrap();
                assert_eq!(data, *b"A");
                let second = 1 - first;
                let next = DescriptorSnapshot::new();
                assert!(next.add(fd(&pairs[second].0), true, false));
                assert!(next.install(2));
                pairs[first].1.write_all(b"!").unwrap();
                expect_idle(&wakes);
                pairs[second].1.write_all(b"B").unwrap();
                expect_wake(&wakes, 2);
                pairs[second].0.read_exact(&mut data).unwrap();
                assert_eq!(data, *b"B");
                assert!(DescriptorSnapshot::new().install(3));
                pairs[second].1.write_all(b"!").unwrap();
                expect_idle(&wakes);
            });
        }
    }

    #[test]
    fn invalid_batches_leave_earlier_single_interest_armed() {
        let (reader, mut writer) = UnixStream::pair().unwrap();
        let number = fd(&reader);
        let orphan = DescriptorSnapshot::new();
        assert!(orphan.add(number, true, false));
        assert!(!orphan.install(1));
        with_reactor(|wakes| {
            assert!(!orphan.install(1));
            assert!(watch_descriptor(1, number, true, false));
            for (bad, read) in [
                (number, true),
                (-1, true),
                (i64::MAX, true),
                (number + 1, false),
            ] {
                let batch = DescriptorSnapshot::new();
                assert!(batch.add(number, true, false));
                assert!(!batch.add(bad, read, false));
                assert!(!batch.install(2));
            }
            let closed = DescriptorSnapshot::new();
            assert!(closed.add(i64::from(i32::MAX), true, false));
            assert!(!closed.install(2));
            for stale in [-1, 0, 1] {
                assert!(!DescriptorSnapshot::new().install(stale));
            }
            writer.write_all(b"X").unwrap();
            expect_wake(&wakes, 1);
            assert!(DescriptorSnapshot::new().install(2));
        });
    }

    #[test]
    fn independent_write_interest_and_single_descriptor_share_generations() {
        with_reactor(|wakes| {
            let (left, _sender) = UnixStream::pair().unwrap();
            let (right, _receiver) = UnixStream::pair().unwrap();
            let batch = DescriptorSnapshot::new();
            assert!(batch.add(fd(&left), true, false));
            assert!(batch.add(fd(&right), false, true));
            assert!(batch.install(3));
            expect_wake(&wakes, 3);
            assert!(!watch_descriptor(3, -1, false, false));
            assert!(watch_descriptor(4, -1, false, false));
            expect_idle(&wakes);
        });
    }
}
