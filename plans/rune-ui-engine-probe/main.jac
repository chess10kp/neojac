import dl;
import sys;

obj Handler {
    has call: Callable[[], int];
    has teardown: Teardown;
}

obj Teardown {
    has releases: int = 0;
    has catches: int = 0;
    has calls: int = 0;
}

obj Counter {
    has value: int = 41;
}

def dispatch(context: ptr) -> int {
    handler = held[Handler](context);
    handler.teardown.calls += 1;
    try {
        return handler.call();
    } except Exception {
        handler.teardown.catches += 1;
        return -2;
    }
}

def release_handler(context: ptr) -> None {
    teardown = held[Handler](context).teardown;
    release(context);
    teardown.releases += 1;
}

def failing_handler -> int {
    raise RuntimeError("Expected callback failure");
}

def bump(captured: Counter) -> int {
    captured.value += 1;
    return captured.value;
}

def expect(actual: int, expected: int, check: str) -> None {
    if actual != expected {
        raise RuntimeError(f"{check}: got {actual}, expected {expected}");
    }
}

def live_probe(path: str) -> None {
    library = dl.open(path);
    try {
        run_window = Callable[[ptr, ptr, Callable[[ptr], int], Callable[[ptr], None]], int](library.symbol("rune_window_run_owned"));
        first = Counter();
        second = Counter(value=42);
        first_stats = Teardown();
        second_stats = Teardown();
        initial = hold(Handler(call=lambda -> int { return bump(first); }, teardown=first_stats));
        replacement = hold(Handler(call=lambda -> int {
            expect(first_stats.releases, 1, "old handler released before second click");
            expect(second_stats.releases, 0, "replacement still held during second click");
            return bump(second);
        }, teardown=second_stats));
        expect(run_window(initial, replacement, dispatch, release_handler), 0, "window status");
        expect(first.value, 42, "first capture");
        expect(second.value, 43, "replacement capture");
        expect(first_stats.calls, 1, "first handler calls");
        expect(second_stats.calls, 1, "replacement calls");
        expect(first_stats.catches + second_stats.catches, 0, "callback exceptions");
        expect(first_stats.releases, 1, "first handler releases");
        expect(second_stats.releases, 1, "replacement releases after shutdown");
        print("Live Rune verified both held Jac closures and exactly-once releases");
    } finally {
        library.close();
    }
}

def headless_probe(path: str) -> None {
    library = dl.open(path);
    try {
        register = Callable[[ptr, Callable[[ptr], int], Callable[[ptr], None]], int](library.symbol("rune_session_register"));
        click = Callable[[int], int](library.symbol("rune_session_click"));
        step = Callable[[int], int](library.symbol("rune_session_step"));
        result = Callable[[int], int](library.symbol("rune_session_result"));
        close_session = Callable[[int], int](library.symbol("rune_session_close"));

        captured = Counter();
        teardown = Teardown();
        context = hold(Handler(call=lambda -> int { return bump(captured); }, teardown=teardown));
        session = register(context, dispatch, release_handler);
        if session <= 0 {
            raise RuntimeError(f"Registration failed: {session}");
        }
        try {
            expect(teardown.calls, 0, "calls at registration return");
            expect(teardown.releases, 0, "releases at registration return");
            expect(captured.value, 41, "initial captured value");
            print("Rune registration returned before Jac dispatch");
            expect(step(session), 0, "initial frame");
            expect(teardown.calls, 0, "calls after initial frame");
            for expected in [42, 43] {
                expect(click(session), 0, "queue click");
                expect(captured.value, expected - 1, "captured value before step");
                expect(step(session), 0, "dispatch click");
                expect(result(session), expected, "callback payload");
                expect(captured.value, expected, "captured value after step");
            }
            print("Rune mutated captured Jac state: 41 -> 42 -> 43");
            expect(teardown.releases, 0, "context is still retained");
            expect(click(session), 0, "queue click before close");
        } finally {
            expect(close_session(session), 0, "close with queued click");
        }
        expect(step(session), -1, "closed step");
        expect(click(session), -1, "closed click");
        expect(close_session(session), -1, "duplicate close");
        expect(teardown.calls, 2, "closed session did not dispatch queued click");
        expect(captured.value, 43, "closed session did not mutate capture");
        expect(teardown.releases, 1, "closed session releases");
        print("Rune discarded queued work and released Jac context once");

        failure_teardown = Teardown();
        failure_context = hold(Handler(call=failing_handler, teardown=failure_teardown));
        failed = register(failure_context, dispatch, release_handler);
        if failed <= 0 {
            raise RuntimeError(f"Failure handler registration failed: {failed}");
        }
        try {
            expect(step(session), -1, "stale handle after remount");
            expect(click(failed), 0, "queue failing callback");
            expect(step(failed), 0, "Jac exception did not unwind Rust");
            expect(result(failed), -2, "Jac failure payload");
            expect(failure_teardown.catches, 1, "Jac catches");
            expect(failure_teardown.releases, 0, "failed context is still retained");
        } finally {
            expect(close_session(failed), 0, "close failed session");
        }
        expect(failure_teardown.calls, 1, "failed callback calls");
        expect(failure_teardown.releases, 1, "failed context releases");
        print("Failed Jac callback was contained and released once");
    } finally {
        library.close();
    }
}

with entry {
    if len(sys.argv) == 2 {
        headless_probe(sys.argv[1]);
    } elif len(sys.argv) == 3 and sys.argv[2] == "--live" {
        live_probe(sys.argv[1]);
    } else {
        raise ValueError("Pass the path of librune_actual_probe.so [--live]");
    }
}
