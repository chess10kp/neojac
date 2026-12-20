impl Hoop.build(mesh: Mesh, ordinal: int, bands: list[f32]) {
    trim = Material(0.12, 0.12, 0.12, 0.23, 0.35);
    start = len(mesh.points) // 4;
    for k in range(48) {
        a = k * math.pi / 24;
        u = math.cos(a);
        v = math.sin(a);
        stripe = f32(1 if k % 12 < 2 else 0);
        for j in range(8) {
            b = j * math.pi / 4;
            r = self.radius + 0.095 * (1 + math.cos(b));
            mesh.vertex(
                self.x + r * u,
                self.y + r * v,
                self.z + 0.095 * math.sin(b),
                math.cos(b) * u,
                math.cos(b) * v,
                math.sin(b),
                trim,
            );
            bands.extend([f32(ordinal), f32(a), stripe]);
            n = start + 8 * k;
            m = start + 8 * ((k + 1) % 48);
            after = (j + 1) % 8;
            mesh.triangle(n + j, m + j, m + after);
            mesh.triangle(n + j, m + after, n + after);
        }
    }
}

impl Hoop.item -> dict[str, any] {
    return {
        "id": self.name,
        "name": self.name,
        "kind": "Checkpoint",
        "region": "Air course",
        "position": [self.x, self.y, self.z],
        "materials": [],
        "triangles": 768,
        "behavior": "Signal bands marks the next gate. Fly north through the pulsing "
            "cyan hoop. W/S controls forward thrust, A/D lateral thrust and Q/E "
            "altitude.",
        "file": "impl/beacon.trial.impl.jac",
    };
}

impl Trial.move(input_frame: int) {
    side = input_frame % 3 - 1;
    lift = (input_frame // 3) % 3 - 1;
    thrust = input_frame // 9 - 1;
    b = self.ship;
    b.advance(1.0 / self.clock.hz, side * 23.0, lift * 14.0, thrust * 33.0, 3.0);
    b.plane(1.0, 0.0, 0.0, -6.0, 0.15, 0.1);
    b.plane(-1.0, 0.0, 0.0, -15.0, 0.15, 0.1);
    b.plane(0.0, 0.0, 1.0, -34.0, 0.15, 0.1);
    b.plane(0.0, 0.0, -1.0, -60.0, 0.15, 0.1);
    b.plane(0.0, -1.0, 0.0, -22.0, 0.15, 0.1);
    b.plane(0.0, 1.0, 0.0, max(0.24, coast_height(b.x, b.z)), 0.12, 0.2);
    if len(self.hits) < len(self.course) {
        gate = self.course[len(self.hits)];
        if b.passes(gate.x, gate.y, gate.z, 0.0, 0.0, 1.0, gate.radius) {
            self.hits.append(self.tape.tick);
        }
    }
}

impl Trial.auto_input -> int {
    gate = self.course[len(self.hits)];
    b = self.ship;
    dx = gate.x - b.x - b.vx / 3;
    dy = gate.y - b.y - b.vy / 3;
    return 22
        + int(dx > 0.06)
        - int(dx < -0.06)
        + 3 * (int(dy > 0.04) - int(dy < -0.04));
}

impl Trial.can_advance -> bool {
    return len(self.hits) < len(self.course) and self.tape.tick < self.tape.capacity;
}

impl Trial.advance(input_frame: int) {
    if not self.can_advance() {
        self.mode = "Paused";
        return;
    }
    if self.mode == "Replay"
        or (self.mode == "Paused" and self.tape.tick < len(self.tape.frames))
    {
        if self.tape.tick == len(self.tape.frames) {
            self.mode = "Paused";
            return;
        }
        self.move(self.tape.next());
        if self.tape.tick == len(self.tape.frames) {
            self.mode = "Paused";
        }
    } else {
        move = self.auto_input() if self.mode == "Pilot" else input_frame;
        self.tape.record(move);
        self.move(move);
    }
    if not self.can_advance() {
        self.mode = "Paused";
    }
}

impl Trial.seek(tick: int) {
    self.mode = "Paused";
    self.clock.reset();
    target = max(0, min(tick, len(self.tape.frames)));
    self.tape.seek(0);
    self.ship = Body(0.0, 6.0, -30.0, 1.0, 0.32);
    self.hits = [];
    while self.tape.tick < target {
        self.move(self.tape.next());
    }
}

impl Trial.begin(mode: str) {
    if mode == "Pilot" or (mode == "Live" and not self.can_advance()) {
        self.tape.clear();
        self.seek(0);
    } elif mode == "Replay" and self.tape.tick == len(self.tape.frames) {
        self.seek(0);
    }
    self.mode = mode;
}

impl Trial.objective -> str {
    if len(self.hits) == len(self.course) {
        return f"Finished in {round(self.hits[-1] / self.clock.hz, 2)} s";
    }
    return f"{len(self.hits) + 1}/{len(self.course)} · "
        f"{self.course[len(self.hits)].name}";
}

impl Trial.path -> list[dict[str, any]] {
    out: list[dict[str, any]] = [];
    for (k, gate) in enumerate(self.course) {
        out.append({
            "name": gate.name,
            "id": gate.name,
            "tick": self.hits[k] if k < len(self.hits) else -1,
            "current": k == len(self.hits),
        });
    }
    return out;
}
