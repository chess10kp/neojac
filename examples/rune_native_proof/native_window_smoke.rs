fn main() {
    use std::cell::Cell;
    use std::io::{Read, Write};
    use std::os::fd::AsRawFd;
    use std::os::unix::net::UnixStream;
    use std::rc::Rc;
    use std::time::{Duration, Instant};
    let (source, mut sender) = UnixStream::pair().unwrap();
    source.set_nonblocking(true).unwrap();
    let receiver = RefCell::new(source);
    let (send, recv) = std::sync::mpsc::channel::<()>();
    let worker = std::thread::spawn(move || {
        recv.recv_timeout(Duration::from_secs(8)).unwrap();
        std::thread::sleep(Duration::from_millis(250));
        sender.write_all(b"R").unwrap();
        std::thread::sleep(Duration::from_millis(100));
    });
    let turns = Cell::new(0);
    let commit = Rc::new(Cell::new(0i64));
    let observed = commit.clone();
    let clock = Cell::new(None::<Instant>);
    let armed = Cell::new(false);
    let ack = move |token| {
        observed.set(token);
        token
    };
    let on_commit = ack.clone();
    let seen = commit.clone();
    let poll = move || {
        turns.set(turns.get() + 1);
        if seen.get() == 3 {
            println!("commits=3 polls={}", turns.get());
            return -1;
        }
        if seen.get() == 1 {
            let due = clock
                .get()
                .unwrap_or_else(|| Instant::now() + Duration::from_millis(80));
            clock.set(Some(due));
            if due > Instant::now() {
                assert!(request_turn(
                    due.saturating_duration_since(Instant::now()).as_micros() as i64
                ));
                return 0;
            }
            assert!(watch_descriptor(
                1,
                receiver.borrow().as_raw_fd() as i64,
                true,
                false
            ));
            armed.set(true);
            send.send(()).unwrap();
        } else {
            if ready_generation() != 1 {
                return 0;
            }
            assert!(armed.get());
            assert!(watch_descriptor(2, -1, false, false));
            let mut data = [0u8; 1];
            receiver.borrow_mut().read_exact(&mut data).unwrap();
            assert_eq!(&data, b"R");
        }
        let next = seen.get() + 1;
        update_window_revision(text(next.to_string()), next, on_commit.clone());
        next
    };
    assert!(stage_component_window(text("1"), 1, ack, poll));
    run_async_window();
    worker.join().unwrap();
    assert_eq!(commit.get(), 3);
}
