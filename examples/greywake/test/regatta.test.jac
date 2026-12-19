test "Only the host can start a regatta" {
    contest = Race(code="test");
    host = contest.board(10.0);
    peer = contest.board(10.0);
    asked = contest.poll(peer.ticket, 0, 3, "start", 11.0);
    assert asked.phase == "Lobby";
    assert contest.poll(host.ticket, 0, 0, "start", 11.0).phase == "Countdown";
}

test "A regatta commits identical inputs for both players" {
    contest = Race(code="test");
    host = contest.board(10.0);
    peer = contest.board(10.0);
    contest.poll(host.ticket, 0, 3, "start", 10.0);
    contest.poll(host.ticket, 0, 3, "poll", 13.0);
    contest.poll(peer.ticket, 0, -1, "poll", 13.0);
    first = contest.poll(host.ticket, 0, 2, "poll", 13.25);
    second = contest.poll(peer.ticket, 0, 0, "poll", 13.25);
    assert first.tick == 15
        and first.streams == second.streams
        and first.streams == [[3] * 15, [-1] * 15];
}

test "A dropped controller goes neutral after half a second" {
    contest = Race(code="test");
    host = contest.board(10.0);
    peer = contest.board(10.0);
    contest.poll(host.ticket, 0, 0, "start", 10.0);
    contest.poll(peer.ticket, 0, 4, "poll", 13.0);
    late = contest.poll(host.ticket, 29, 0, "poll", 13.75);
    assert late.streams[1] == [4] + [0] * 15;
}

test "A race does not accept late joins after its start signal" {
    contest = Race(code="test");
    host = contest.board(10.0);
    contest.board(10.0);
    contest.poll(host.ticket, 0, 0, "start", 10.0);
    assert contest.board(11.0).error != "";
}

test "A departed lane keeps its input history but leaves the live fleet" {
    contest = Race(code="test");
    host = contest.board(10.0);
    peer = contest.board(10.0);
    contest.poll(host.ticket, 0, 0, "start", 10.0);
    contest.poll(peer.ticket, 0, 3, "poll", 13.0);
    contest.poll(peer.ticket, 0, 0, "leave", 13.25);
    live = contest.poll(host.ticket, 0, 0, "poll", 13.5);
    assert live.lanes == [0] and live.streams[1] == [3] * 15 + [0] * 15;
}

test "A slow player can page through race history without missing a tick" {
    contest = Race(code="test");
    host = contest.board(10.0);
    contest.board(10.0);
    contest.poll(host.ticket, 0, 0, "start", 10.0);
    first = contest.poll(host.ticket, 0, 0, "poll", 24.0);
    last = contest.poll(host.ticket, first.tick, 0, "poll", 24.0);
    assert first.tick == 600 and last.tick == 660 and len(last.streams[0]) == 60;
}
