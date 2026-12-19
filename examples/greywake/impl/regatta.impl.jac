impl Race.stale(now: float) -> bool {
    return not self.sailors
        or self.sailors[0].ticket == ""
        or now - self.sailors[0].heard > HEARTBEAT
        or (self.started > 0 and now - self.started > TICKS / 60 + HEARTBEAT);
}

impl Race.board(now: float) -> Seat {
    if self.started > 0 {
        return Seat(error="Race already started.");
    }
    player = Player(ticket=secrets.token_urlsafe(24), heard=now);
    for (index, old) in enumerate(self.sailors) {
        if old.ticket == "" or now - old.heard > HEARTBEAT {
            self.sailors[index] = player;
            return Seat(code=self.code, ticket=player.ticket, index=index);
        }
    }
    if len(self.sailors) >= SEATS {
        return Seat(error="Race is full.");
    }
    index = len(self.sailors);
    self.sailors.append(player);
    return Seat(code=self.code, ticket=player.ticket, index=index);
}

impl Race.advance(now: float) -> int {
    tick = min(TICKS, int((now - self.started) * 60));
    for player in self.sailors {
        held = min(tick, int((player.heard + CUTOFF - self.started) * 60));
        while len(player.inputs) < held {
            player.inputs.append(player.move);
        }
        while len(player.inputs) < tick {
            player.inputs.append(0);
        }
    }
    return tick;
}

impl Race.poll(ticket: str, offset: int, move: int, action: str, now: float) -> Packet {
    if not ticket
        or abs(move) > 4
        or offset < 0
        or action not in ["start", "poll", "leave"]
    {
        return Packet(phase="Closed", error="Invalid race request.");
    }
    for (i, player) in enumerate(self.sailors) {
        if player.ticket != ticket or now - player.heard > HEARTBEAT {
            continue;
        }
        if action == "start" and i == 0 and self.started == 0 {
            if len([p for p in self.sailors if p.ticket and now - p.heard <= HEARTBEAT])
                < 2
            {
                return Packet(phase="Lobby", error="Wait for another player.");
            }
            self.started = now + 3;
        }
        tick = self.advance(now) if self.started > 0 else 0;
        if offset > max(0, tick) {
            return Packet(
                phase="Closed", error="Input offset is past the current tick."
            );
        }
        if action == "leave" {
            player.ticket = "";
            player.move = 0;
            return Packet(phase="Closed");
        }
        player.heard = now;
        player.move = move;
        if self.started == 0 {
            return Packet(
                phase="Lobby",
                tick=len([
                    p
                    for p in self.sailors
                    if p.ticket and now - p.heard <= HEARTBEAT
                ]),
            );
        }
        if tick < 0 {
            return Packet(phase="Countdown", tick=tick);
        }
        end = min(offset + 600, tick);
        return Packet(
            phase="Finished" if end >= TICKS else "Racing",
            tick=end,
            streams=[p.inputs[offset:end] for p in self.sailors],
            lanes=[
                i
                for (i, other) in enumerate(self.sailors)
                if other.ticket and now - other.heard <= HEARTBEAT
            ],
        );
    }
    return Packet(phase="Closed", error="Your place expired.");
}

impl board_race(code: str) -> Seat {
    with GUARD {
        now = time.monotonic();
        for expired in [k for (k, race) in ROOMS.items() if race.stale(now)] {
            del ROOMS[expired];
        }
        if code {
            if code not in ROOMS {
                return Seat(error="No open race with that code.");
            }
            return ROOMS[code].board(now);
        }
        if len(ROOMS) >= ROOM_LIMIT {
            return Seat(error="All rooms are busy.");
        }
        name = secrets.token_hex(4).upper();
        while name in ROOMS {
            name = secrets.token_hex(4).upper();
        }
        race = Race(code=name);
        ROOMS[name] = race;
        return race.board(now);
    }
}

impl race_inputs(
    code: str, ticket: str, offset: int, move: int, action: str
) -> Packet {
    with GUARD {
        now = time.monotonic();
        if code not in ROOMS or ROOMS[code].stale(now) {
            return Packet(phase="Closed", error="The host has left the race.");
        }
        return ROOMS[code].poll(ticket, offset, move, action, now);
    }
}
