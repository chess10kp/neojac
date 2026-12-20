impl Flyer.encode -> bytes {
    b = self.body;
    gates = self.hits + [0] * (4 - len(self.hits));
    return PILOT.pack(
        self.tick,
        b.x,
        b.y,
        b.z,
        b.vx,
        b.vy,
        b.vz,
        gates[0],
        gates[1],
        gates[2],
        gates[3],
    );
}

impl Flyer.decode(data: bytes, offset: int) -> Flyer {
    row = PILOT.unpack_from(data, offset);
    tick = int(row[0]);
    values = [float(row[i]) for i in range(1, 7)];
    if tick > 36000 or not all([math.isfinite(v) and abs(v) < 1000.0 for v in values]) {
        raise ValueError("invalid pilot state");
    }
    hits: list[int] = [];
    for i in range(4) {
        hit = int(row[7 + i]);
        if hit {
            if i != len(hits) or hit > tick or (hits and hit <= hits[-1]) {
                raise ValueError("invalid race split");
            }
            hits.append(hit);
        }
    }
    return Flyer(
        tick,
        Body(
            values[0], values[1], values[2], 1.0, 0.32, values[3], values[4], values[5]
        ),
        hits,
    );
}

impl Lane.input(packet: bytes, now: float) {
    if not INPUT.size <= len(packet) <= INPUT.size + 60 {
        raise ConnectionError("invalid control message");
    }
    row = INPUT.unpack_from(packet);
    start = int(row[2]);
    moves = packet[INPUT.size:];
    tick = self.trial.tape.tick;
    if row[0] != b"GWC1"
        or int(row[1]) < 0
        or start + len(moves) > tick + 60
        or any([int(m) > 26 for m in moves])
    {
        raise ConnectionError("invalid control timeline");
    }
    self.stamp = int(row[1]);
    self.heard = now;
    for (i, m) in enumerate(moves) {
        if start + i >= tick {
            self.pending[start + i] = int(m);
        }
    }
}

impl Lane.step(now: float) {
    if now - self.heard > 0.5 {
        self.pending.clear();
        self.held = 13;
    }
    if self.trial.can_advance() {
        tick = self.trial.tape.tick;
        if tick in self.pending {
            self.held = self.pending.pop(tick);
        }
        self.trial.advance(self.held);
    }
}

impl Lane.publish(number: int, tick: int, other: Lane) {
    a = self.trial;
    b = other.trial;
    message = REPLY.pack(b"GWS1", number, tick, self.stamp)
        + Flyer(a.tape.tick, a.ship, a.hits).encode()
        + Flyer(b.tape.tick, b.ship, b.hits).encode()
        + bytes(a.tape.frames[self.sent:]);
    self.wire.send(message);
    self.sent = a.tape.tick;
}

impl race_end(a: list[int], b: list[int]) -> int {
    finishes = [splits[-1] for splits in [a, b] if len(splits) == 4];
    if len(finishes) == 2 {
        return max(finishes);
    }
    return min(36000, finishes[0] + 1800) if finishes else 36000;
}

impl host(address: str, port: int) {
    listener = Listener(port, address, 2);
    try {
        print(f"Listening on {address} {listener.port}", flush=True);
        serve_race(listener);
    } finally {
        listener.close();
    }
}

impl serve_race(listener: Listener) {
    lanes: list[Lane] = [];
    try {
        tick = -181;
        finish = 36000;
        start = 0;
        publish = 0;
        while True {
            now = time.monotonic_ns();
            seconds = now / 1000000000;
            if len(lanes) < 2 {
                peer = listener.accept();
                if peer is not None {
                    lanes.append(Lane(peer, heard=seconds));
                    publish = now;
                }
            }
            for lane in lanes {
                for packet in lane.wire.poll() {
                    lane.input(packet, seconds);
                }
                if lane.wire.closed or seconds - lane.heard > 10.0 {
                    print("A player left the race.");
                    return;
                }
            }
            if len(lanes) == 2 and not start and lanes[0].stamp and lanes[1].stamp {
                start = now + 3000000000;
                publish = now;
            }
            if start {
                expected = min(36000, (now - start) * 60 // 1000000000);
                while tick < expected and tick < finish {
                    tick += 1;
                    if tick > 0 {
                        for lane in lanes {
                            lane.step(seconds);
                        }
                        finish = race_end(lanes[0].trial.hits, lanes[1].trial.hits);
                    }
                }
            }
            finished = tick == finish;
            if now >= publish or finished {
                for (i, lane) in enumerate(lanes) {
                    lane.publish(
                        i + 1, tick, lanes[1 - i] if len(lanes) == 2 else lane
                    );
                }
                publish = now + 50000000;
            }
            if finished {
                for (i, lane) in enumerate(lanes) {
                    print(
                        f"P{i + 1} {lane.trial.result(lanes[1 - i].trial.hits)} "
                        f"{lane.trial.hits}",
                        flush=True,
                    );
                }
                deadline = time.monotonic() + 2.0;
                while any([not lane.wire.closed for lane in lanes])
                    and time.monotonic() < deadline
                {
                    for lane in lanes {
                        lane.wire.poll();
                    }
                    time.sleep(0.001);
                }
                return;
            }
            time.sleep(0.002);
        }
    } except (ConnectionError, TimeoutError) as e {
        print(f"Race connection ended. {e}", file=sys.stderr);
    } finally {
        for lane in lanes {
            lane.wire.close();
        }
    }
}

impl Duel.apply(race: Trial, packet: bytes, now: int) {
    offset = REPLY.size + 2 * PILOT.size;
    if len(packet) < offset {
        raise ValueError("incomplete race snapshot");
    }
    row = REPLY.unpack_from(packet);
    lane = int(row[1]);
    tick = int(row[2]);
    echo = int(row[3]);
    if row[0] != b"GWS1"
        or lane not in [1, 2]
        or self.lane not in [0, lane]
        or not self.tick <= tick <= 36000
        or not 0 <= echo <= now
    {
        raise ValueError("invalid race clock");
    }
    local_state = Flyer.decode(packet, REPLY.size);
    rival = Flyer.decode(packet, REPLY.size + PILOT.size);
    moves = [int(v) for v in packet[offset:]];
    if local_state.tick != self.prediction.confirmed + len(moves)
        or max(local_state.tick, rival.tick) > max(0, tick)
        or any([m > 26 for m in moves])
    {
        raise ValueError("invalid race confirmation");
    }
    self.prediction.commit(self.prediction.confirmed, moves);
    self.lane = lane;
    self.heard = now;
    self.tick = tick;
    if echo {
        self.latency = (now - echo) // 1000000;
    }
    self.rival = rival;
    b = rival.body;
    if tick >= 0 and (not self.samples.ticks or tick > self.samples.ticks[-1]) {
        self.samples.push(tick, [b.x, b.y, b.z, b.vx, b.vy]);
    }
    race.ship = local_state.body;
    race.hits = local_state.hits;
    race.tape.seek(local_state.tick);
    done = tick >= race_end(local_state.hits, rival.hits);
    if done or len(local_state.hits) == len(race.course) {
        race.tape.frames = race.tape.frames[:local_state.tick];
    }
    if done {
        self.phase = "Finished";
    } elif tick == -181 {
        self.phase = "Lobby";
    } elif tick < 0 {
        self.phase = "Countdown";
    } else {
        self.phase = "Racing";
    }
    while race.tape.tick < len(race.tape.frames) and race.can_advance() {
        race.move(race.tape.next());
    }
}

impl Duel.update(race: Trial, controls: int, ns: int) {
    wire = self.wire;
    if wire is None {
        return;
    }
    now = time.monotonic_ns();
    try {
        for packet in wire.poll() {
            self.apply(race, packet, now);
        }
        if self.phase == "Finished" {
            race.mode = self.phase;
            self.close();
            return;
        }
        if wire.closed or now - self.heard > 10000000000 {
            raise ConnectionError("lost race server");
        }
        if self.tick >= 0 {
            steps = self.clock.advance(ns);
            lead = min(30, 6 + self.latency * 60 // 1000);
            goal = min(
                self.tick + lead + 6, max(self.tick + lead, race.tape.tick + steps)
            );
            while race.can_advance() and race.tape.tick < goal {
                race.mode = "Live";
                race.advance(race.auto_input() if self.pilot else controls);
            }
        }
        if now - self.last_send >= 15000000 {
            first = self.prediction.confirmed;
            planned = race.tape.frames[first:];
            if -12 <= self.tick < 0 {
                planned = [race.auto_input() if self.pilot else controls];
            }
            wire.send(INPUT.pack(b"GWC1", now, first) + bytes(planned));
            self.last_send = now;
        }
    } except (OSError, ValueError) as e {
        print(str(e), file=sys.stderr);
        self.phase = "Disconnected";
        self.close();
    }
    race.mode = self.phase;
}

impl Duel.visible(camera: Camera, pose: Transform, radius: float) -> bool {
    if self.phase in ["Lobby", "Disconnected"] {
        return False;
    }
    distance = (camera.x - pose.x) ** 2
        + (camera.y - pose.y) ** 2
        + (camera.z - pose.z) ** 2;
    return distance > (radius + camera.near) ** 2;
}

impl Duel.pose -> Transform {
    if not self.samples.ticks {
        b = self.rival.body;
        return Transform.euler(b.x, b.y, b.z, 0.0);
    }
    elapsed = (time.monotonic_ns() - self.heard) * 60 / 1000000000;
    target = float(self.tick)
        if self.phase == "Finished"
        else self.tick - 4.0 + elapsed;
    pose = self.samples.sample(target);
    return Transform.euler(
        pose[0], pose[1], pose[2], 0.0, -pose[4] * 0.04, -pose[3] * 0.08
    );
}

impl Trial.result(theirs: list[int]) -> str {
    mine = self.hits;
    if len(mine) < 4 {
        return f"Time up · {len(mine)}/4 gates";
    }
    verdict = "Won";
    if len(theirs) == 4 {
        if mine[-1] == theirs[-1] {
            verdict = "Tie";
        } elif mine[-1] > theirs[-1] {
            verdict = "Second";
        }
    }
    return f"{verdict} · {round(mine[-1] / self.clock.hz, 2)} s";
}

impl Duel.target(race: Trial) -> str {
    if self.phase == "Lobby" {
        return "Waiting for a second pilot" if self.lane else "Connecting";
    }
    if self.phase == "Countdown" {
        return f"Start in {(-self.tick + 59) // 60}";
    }
    mine = race.hits;
    theirs = self.rival.hits;
    if self.phase == "Finished" {
        return race.result(theirs);
    }
    if self.phase == "Racing"
        and len(mine) == 4
        and mine[-1] > self.prediction.confirmed
    {
        return "Confirming finish";
    }
    if self.phase == "Racing" and (len(mine) == 4 or len(theirs) == 4) {
        seconds = (race_end(mine, theirs) - self.tick + 59) // 60;
        return f"{race.objective()} · {seconds} s left";
    }
    return race.objective();
}

impl Duel.info -> dict[str, any] {
    b = self.rival.body;
    return {
        "phase": self.phase,
        "lane": self.lane,
        "tick": max(0, self.tick),
        "latency": self.latency,
        "shown": self.prediction.tape.tick,
        "peers": []
            if self.phase in ["Lobby", "Disconnected"]
            else [
                {
                    "lane": 3 - self.lane,
                    "tick": self.rival.tick,
                    "target": f"{len(self.rival.hits)}/4 gates",
                    "x": b.x,
                    "z": b.z,
                },
            ],
    };
}

impl Duel.close {
    if self.wire is not None {
        self.wire.close();
        self.wire = None;
    }
}

impl glider -> Mesh {
    mesh = Mesh();
    gold = Material(1.0, 0.36, 0.025, 0.25, 0.5, 0.4);
    hull = Material(0.045, 0.089, 0.14, 0.22, 0.75);
    tip = Material(0.0, 0.8, 1.0, 0.3, 0.1, 4.0);
    mesh.frustum(0.0, -0.12, 0.0, 0.12, 0.22, 0.14, hull, 10);
    mesh.frustum(0.0, 0.02, 0.0, 0.22, 0.075, 0.14, gold, 10);
    for sign in [-1.0, 1.0] {
        x = sign * 0.68;
        n = mesh.vertex(0.0, 0.0, 0.34, 0.0, 1.0, 0.0, gold);
        mesh.vertex(x, 0.14, -0.28, 0.0, 1.0, 0.0, gold);
        mesh.vertex(0.0, 0.0, -0.14, 0.0, 1.0, 0.0, hull);
        mesh.triangle(n, n + 1, n + 2);
        mesh.frustum(x, 0.1, -0.28, 0.045, 0.045, 0.08, tip, 6);
    }
    return mesh;
}
