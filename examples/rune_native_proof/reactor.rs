// Standalone Linux adapter. This file can also be appended to a staged host.
#[cfg(target_os = "linux")]
pub mod reactor {
    use std::collections::HashSet;
    use std::io::{self, Read, Write};
    use std::net::Shutdown;
    use std::os::fd::{AsRawFd, FromRawFd, OwnedFd, RawFd};
    use std::os::unix::net::UnixStream;
    use std::sync::atomic::{AtomicU64, Ordering};
    use std::sync::{Arc, mpsc};
    use std::thread::{self, JoinHandle};

    /// One selector registration. Keep the original open through replace().
    /// Only the UI selector consumes readiness and reads or writes these fds.
    #[derive(Clone, Copy, Debug)]
    pub struct Interest {
        pub fd: RawFd,
        pub read: bool,
        pub write: bool,
    }

    // Linux poll(2) and fcntl(2) ABI. No third-party crates or borrowed fd
    // construction from potentially stale integers.
    #[repr(C)]
    struct PollFd {
        fd: RawFd,
        events: i16,
        revents: i16,
    }
    const IN: i16 = 1;
    const OUT: i16 = 4;
    const F_GETFD: i32 = 1;
    const F_DUPFD_CLOEXEC: i32 = 1030;

    unsafe extern "C" {
        fn poll(fds: *mut PollFd, count: std::ffi::c_ulong, timeout: i32) -> i32;
        fn fcntl(fd: RawFd, cmd: i32, ...) -> i32;
    }

    struct Snapshot {
        generation: u64,
        owners: Vec<OwnedFd>,
        fds: Vec<PollFd>,
    }

    impl Snapshot {
        fn new(generation: u64, interests: &[Interest]) -> io::Result<Self> {
            let mut seen = HashSet::new();
            for item in interests {
                if !(item.read || item.write) || !seen.insert(item.fd) {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidInput,
                        "empty or duplicate interest",
                    ));
                }
                // Validate *all* input numbers before duplication can populate
                // a vacant descriptor number appearing later in the snapshot.
                // SAFETY: F_GETFD takes no third argument, even on invalid fds.
                if unsafe { fcntl(item.fd, F_GETFD) } < 0 {
                    return Err(io::Error::last_os_error());
                }
            }
            let mut owners = Vec::with_capacity(interests.len());
            let mut fds = Vec::with_capacity(1 + interests.len());
            fds.push(PollFd {
                fd: -1,
                events: IN,
                revents: 0,
            });
            for item in interests {
                // SAFETY: F_DUPFD_CLOEXEC takes a signed integer lower bound.
                let copy = unsafe { fcntl(item.fd, F_DUPFD_CLOEXEC, 0_i32) };
                if copy < 0 {
                    return Err(io::Error::last_os_error());
                }
                // SAFETY: a successful duplication returns a fresh owned fd.
                owners.push(unsafe { OwnedFd::from_raw_fd(copy) });
                let events = (if item.read { IN } else { 0 }) | (if item.write { OUT } else { 0 });
                fds.push(PollFd {
                    fd: copy,
                    events,
                    revents: 0,
                });
            }
            Ok(Self {
                generation,
                owners,
                fds,
            })
        }

        fn wait(&mut self, control: RawFd) -> io::Result<bool> {
            self.fds[0].fd = control;
            loop {
                // SAFETY: fds is a writable contiguous array of Linux pollfd,
                // and its owned duplicates live until this call returns.
                let count = unsafe { poll(self.fds.as_mut_ptr(), self.fds.len() as _, -1) };
                if count > 0 {
                    // Control wins when cancellation and readiness coincide.
                    // POLLHUP, POLLERR and POLLNVAL also require a selector turn.
                    return Ok(self.fds[0].revents != 0);
                }
                let err = io::Error::last_os_error();
                if err.kind() != io::ErrorKind::Interrupted {
                    return Err(err);
                }
            }
        }
    }

    struct Update {
        snapshot: Snapshot,
        accepted: mpsc::Sender<()>,
    }

    fn worker(
        mut control: UnixStream,
        changes: mpsc::Receiver<Update>,
        ready: Arc<AtomicU64>,
        wake: impl Fn(),
    ) -> io::Result<()> {
        let mut current = Snapshot::new(0, &[])?;
        loop {
            match current.wait(control.as_raw_fd()) {
                Ok(true) => {
                    let mut byte = [0];
                    match control.read_exact(&mut byte) {
                        Ok(()) => (),
                        Err(e) if e.kind() == io::ErrorKind::UnexpectedEof => return Ok(()),
                        Err(e) => return Err(e),
                    }
                    let Ok(update) = changes.recv() else {
                        return Ok(());
                    };
                    current = update.snapshot;
                    ready.store(0, Ordering::Release);
                    if update.accepted.send(()).is_err() {
                        return Ok(());
                    }
                }
                Ok(false) => {
                    // Disarm before waking. A level-triggered fd can remain
                    // readable forever without another wake or another poll.
                    current.fds.truncate(1);
                    current.owners.clear();
                    ready.store(current.generation, Ordering::Release);
                    wake();
                }
                Err(error) => {
                    // Give the UI a final chance to poll and see that the next
                    // replacement fails. shutdown() reports the actual error.
                    ready.store(current.generation, Ordering::Release);
                    wake();
                    return Err(error);
                }
            }
        }
    }

    /// One UI owner, one sleeping worker. The wake callback must be a
    /// nonblocking thread-safe wake primitive, never Jac or application code.
    /// No worker references to a window, selector or UI root are needed.
    pub struct ReadinessReactor {
        generation: u64,
        ready: Arc<AtomicU64>,
        changes: mpsc::Sender<Update>,
        control: Option<UnixStream>,
        worker: Option<JoinHandle<io::Result<()>>>,
    }

    impl ReadinessReactor {
        pub fn new(wake: impl Fn() + Send + 'static) -> io::Result<Self> {
            let (control, receiver) = UnixStream::pair()?;
            let (changes, incoming) = mpsc::channel();
            let ready = Arc::new(AtomicU64::new(0));
            let notifications = ready.clone();
            let worker = thread::Builder::new()
                .name("rune-readiness".into())
                .spawn(move || worker(receiver, incoming, notifications, wake))?;
            Ok(Self {
                generation: 0,
                ready,
                changes,
                control: Some(control),
                worker: Some(worker),
            })
        }

        /// Install one complete snapshot, with a strictly increasing nonzero
        /// generation. An empty snapshot retires all interests. The worker
        /// acknowledges after releasing old fds and finishing any old wake.
        /// Invalid input leaves the previous generation armed.
        pub fn replace(&mut self, generation: u64, interests: &[Interest]) -> io::Result<()> {
            let stopped = || io::Error::new(io::ErrorKind::BrokenPipe, "readiness worker stopped");
            if self.worker.is_none() {
                return Err(stopped());
            }
            if generation <= self.generation {
                return Err(io::Error::new(
                    io::ErrorKind::InvalidInput,
                    "stale generation",
                ));
            }
            let snapshot = Snapshot::new(generation, interests)?;
            let (accepted, ack) = mpsc::channel();
            self.changes
                .send(Update { snapshot, accepted })
                .map_err(|_| stopped())?;
            if let Err(error) = self.control.as_mut().ok_or_else(stopped)?.write_all(&[1]) {
                let _ = self.shutdown();
                return Err(error);
            }
            ack.recv().map_err(|_| stopped())?;
            self.generation = generation;
            Ok(())
        }

        /// Claim a pending generation at most once. Already queued window
        /// wakes from retired generations are harmless.
        pub fn take_ready(&self) -> Option<u64> {
            let value = self.ready.swap(0, Ordering::AcqRel);
            (value != 0 && value == self.generation).then_some(value)
        }

        /// Join before retiring the UI wake handle. Safe to repeat.
        pub fn shutdown(&mut self) -> io::Result<()> {
            let Some(worker) = self.worker.take() else {
                return Ok(());
            };
            let signal = self
                .control
                .take()
                .map_or(Ok(()), |control| control.shutdown(Shutdown::Write));
            let result = worker.join();
            self.ready.store(0, Ordering::Release);
            result.map_err(|_| io::Error::other("readiness worker panicked"))??;
            signal
        }
    }

    impl Drop for ReadinessReactor {
        fn drop(&mut self) {
            let _ = self.shutdown();
        }
    }

    #[cfg(test)]
    mod reactor_tests {
        use super::{Interest, ReadinessReactor};
        use std::io::{self, Read, Write};
        use std::net::{TcpListener, TcpStream};
        use std::os::fd::AsRawFd;
        use std::os::unix::net::UnixStream;
        use std::sync::mpsc::{self, Receiver, RecvTimeoutError};
        use std::thread::{self, ThreadId};
        use std::time::Duration;

        const LIMIT: Duration = Duration::from_secs(3);

        fn read(fd: &impl AsRawFd) -> Interest {
            Interest {
                fd: fd.as_raw_fd(),
                read: true,
                write: false,
            }
        }

        fn start() -> (ReadinessReactor, Receiver<ThreadId>) {
            let (sender, receiver) = mpsc::channel();
            let reactor =
                ReadinessReactor::new(move || sender.send(thread::current().id()).unwrap())
                    .unwrap();
            (reactor, receiver)
        }

        fn quiet(events: &Receiver<ThreadId>) {
            assert_eq!(
                events.recv_timeout(Duration::from_millis(70)),
                Err(RecvTimeoutError::Timeout)
            );
        }

        #[test]
        fn idle_then_one_shot_until_rearmed_without_reading_data() {
            let (mut reactor, events) = start();
            let (mut reader, mut writer) = UnixStream::pair().unwrap();
            reader.set_read_timeout(Some(LIMIT)).unwrap();
            reactor.replace(1, &[read(&reader)]).unwrap();
            quiet(&events);
            writer.write_all(b"abc").unwrap();
            let worker = events.recv_timeout(LIMIT).unwrap();
            assert_ne!(worker, thread::current().id());
            assert_eq!(reactor.take_ready(), Some(1));
            assert_eq!(reactor.take_ready(), None);
            quiet(&events);
            reactor.replace(2, &[read(&reader)]).unwrap();
            assert_eq!(events.recv_timeout(LIMIT).unwrap(), worker);
            assert_eq!(reactor.take_ready(), Some(2));
            let mut bytes = [0; 3];
            reader.read_exact(&mut bytes).unwrap();
            assert_eq!(&bytes, b"abc");
            reactor.shutdown().unwrap();
        }

        #[test]
        fn tcp_write_then_read_and_hangup() {
            let listener = TcpListener::bind(("127.0.0.1", 0)).unwrap();
            let mut client = TcpStream::connect(listener.local_addr().unwrap()).unwrap();
            let (mut server, _) = listener.accept().unwrap();
            client.set_read_timeout(Some(LIMIT)).unwrap();
            let (mut reactor, events) = start();
            reactor
                .replace(
                    1,
                    &[Interest {
                        fd: client.as_raw_fd(),
                        read: false,
                        write: true,
                    }],
                )
                .unwrap();
            events.recv_timeout(LIMIT).unwrap();
            assert_eq!(reactor.take_ready(), Some(1));
            reactor.replace(2, &[read(&client)]).unwrap();
            server.write_all(b"ok").unwrap();
            events.recv_timeout(LIMIT).unwrap();
            assert_eq!(reactor.take_ready(), Some(2));
            let mut data = [0; 2];
            client.read_exact(&mut data).unwrap();
            assert_eq!(&data, b"ok");
            reactor.replace(3, &[read(&client)]).unwrap();
            drop(server);
            events.recv_timeout(LIMIT).unwrap();
            assert_eq!(reactor.take_ready(), Some(3));
            assert_eq!(client.read(&mut data).unwrap(), 0);
        }

        #[test]
        fn invalid_replacements_preserve_armed_snapshot() {
            let (mut reactor, events) = start();
            let (reader, mut writer) = UnixStream::pair().unwrap();
            let interest = read(&reader);
            reactor.replace(9, &[interest]).unwrap();
            for stale in [0, 8, 9] {
                assert_eq!(
                    reactor.replace(stale, &[]).unwrap_err().kind(),
                    io::ErrorKind::InvalidInput
                );
            }
            assert!(reactor.replace(10, &[interest, interest]).is_err());
            assert!(
                reactor
                    .replace(
                        10,
                        &[Interest {
                            read: false,
                            ..interest
                        }]
                    )
                    .is_err()
            );
            assert!(
                reactor
                    .replace(10, &[Interest { fd: -1, ..interest }])
                    .is_err()
            );
            writer.write_all(b"x").unwrap();
            events.recv_timeout(LIMIT).unwrap();
            assert_eq!(reactor.take_ready(), Some(9));
        }

        #[test]
        fn replacing_ready_and_idle_generations_retires_old_notifications() {
            let (mut reactor, events) = start();
            let (first, mut a) = UnixStream::pair().unwrap();
            let (second, mut b) = UnixStream::pair().unwrap();
            reactor.replace(1, &[read(&first), read(&second)]).unwrap();
            b.write_all(b"b").unwrap();
            events.recv_timeout(LIMIT).unwrap();
            reactor.replace(2, &[read(&first)]).unwrap();
            assert_eq!(reactor.take_ready(), None);
            reactor.replace(3, &[]).unwrap();
            a.write_all(b"a").unwrap();
            quiet(&events);
            assert_eq!(reactor.take_ready(), None);
        }

        #[test]
        fn duplicates_are_owned_until_retirement() {
            let (mut reactor, events) = start();
            let (reader, mut peer) = UnixStream::pair().unwrap();
            reactor.replace(1, &[read(&reader)]).unwrap();
            drop(reader);
            peer.set_nonblocking(true).unwrap();
            let mut data = [0];
            assert_eq!(
                peer.read(&mut data).unwrap_err().kind(),
                io::ErrorKind::WouldBlock
            );
            reactor.replace(2, &[]).unwrap();
            assert_eq!(peer.read(&mut data).unwrap(), 0);
            quiet(&events);
        }

        #[test]
        fn cancel_during_readiness_repeatedly() {
            let (mut reactor, events) = start();
            for i in 0..256 {
                let (reader, mut writer) = UnixStream::pair().unwrap();
                reactor.replace(i * 2 + 1, &[read(&reader)]).unwrap();
                writer.write_all(b"z").unwrap();
                reactor.replace(i * 2 + 2, &[]).unwrap();
                assert!(events.try_iter().count() <= 1);
                assert_eq!(reactor.take_ready(), None);
            }
            quiet(&events);
        }

        #[test]
        fn shutdown_and_drop_join_worker_and_release_callback() {
            for explicit in [false, true] {
                let (mut reactor, events) = start();
                let (reader, _writer) = UnixStream::pair().unwrap();
                reactor.replace(1, &[read(&reader)]).unwrap();
                if explicit {
                    reactor.shutdown().unwrap();
                    assert!(reactor.control.is_none() && reactor.worker.is_none());
                    reactor.shutdown().unwrap();
                    assert_eq!(reactor.take_ready(), None);
                    assert_eq!(
                        reactor.replace(2, &[]).unwrap_err().kind(),
                        io::ErrorKind::BrokenPipe
                    );
                }
                drop(reactor);
                assert_eq!(events.try_recv(), Err(mpsc::TryRecvError::Disconnected));
            }
        }
    }
}
