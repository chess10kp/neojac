impl Voyage.sync {
    pos: any = self.basin.hull.translation();
    v: any = self.basin.hull.linvel();
    self.x = pos.x;
    self.z = pos.z;
    self.yaw = self.basin.heading();
    self.speed = Math.hypot(v.x, v.z);
}

impl Voyage.record {
    self.saves.append(
        Checkpoint(
            tick=self.tick,
            data=self.basin.space.takeSnapshot(),
            tiles=self.basin.tiles.copy(),
            hits=self.hits[:],
            contacts=self.basin.contacts[:],
        ),
    );
}

impl Voyage.fork {
    self.saves = [save for save in self.saves if save.tick <= self.tick];
}

impl Voyage.seek(tick: int, past: list[int]) {
    goal = max(0, min(tick, len(past)));
    index = min(len(self.saves) - 1, goal // 300);
    saved = self.saves[index];
    self.basin.restore(saved.data, saved.tiles);
    self.hits = saved.hits[:];
    self.basin.contacts = saved.contacts[:];
    self.lit = len(self.hits);
    self.won = self.lit == len(self.route);
    self.tick = saved.tick;
    self.sync();
    for i in range(saved.tick, goal) {
        self.input(past[i]);
    }
}

impl Voyage.input(packed: int) {
    motor = int(Math.round(packed / 3));
    self.step(packed - 3 * motor, motor);
}

impl Voyage.step(steer: int, motor: int) {
    if self.won {
        return;
    }
    self.tick += 1;
    self.basin.sail(steer, motor, self.tick);
    self.sync();
    point = self.route[self.lit];
    if Math.hypot(self.x - point.x, self.z - point.z) < 2.1 {
        self.hits.append(self.tick);
        self.lit += 1;
        self.won = self.lit == len(self.route);
    }
    if self.tick % 300 == 0 and self.tick == len(self.saves) * 300 {
        self.record();
    }
}

impl Voyage.target -> str {
    return "Docked" if self.won else self.route[self.lit].name;
}
