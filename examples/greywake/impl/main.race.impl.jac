impl Helm.races {
    self.panel = <div id="regatta">
        <button
            id="open-race"
            onClick={lambda {
                document.getElementById("race-join").hidden = False;
                document.getElementById("open-race").hidden = True;
            }}
        >Multiplayer</button>
        <div id="race-join" hidden>
            <button
                id="race-create"
                onClick={lambda { self.board(True) }}
            >Host race</button>
            <input
                id="race-code"
                maxlength="8"
                aria-label="Race code"
                placeholder="Room code"
            />
            <button id="race-enter" onClick={lambda { self.board(False) }}>Join</button>
            <button
                id="race-cancel"
                onClick={lambda {
                    document.getElementById("race-join").hidden = True;
                    document.getElementById("open-race").hidden = False;
                    self.show_race("");
                }}
            >Cancel</button>
        </div>
        <div id="race-active" hidden>
            <b id="race-name" />
            <input
                id="race-address"
                aria-label="Game address for another player"
                readonly
                value={location.origin + location.pathname}
                onClick={lambda (e: any) { e.currentTarget.select(); }}
            />
            <button
                id="race-start"
                onClick={lambda {
                    room = self.fleet;
                    if room is not None {
                        room.operation = "start";
                    }
                }}
            >Start race</button>
            <button
                id="race-leave"
                onClick={lambda {
                    room = self.fleet;
                    if room is not None {
                        room.operation = "leave";
                    }
                }}
            >Leave</button>
        </div>
        <div id="race-info" role="status" hidden />
    </div>;
    document.getElementById("root").append(self.panel);
}

impl Helm.show_race(message: str) {
    info: any = document.getElementById("race-info");
    info.hidden = not message;
    info.textContent = message;
}

impl Helm.board(create: bool) {
    if self.boarding or self.fleet {
        return;
    }
    entry_box: any = document.getElementById("race-code");
    code: str = "" if create else entry_box.value.strip().upper();
    if not create and not code {
        self.show_race("Enter the host’s room code.");
        return;
    }
    self.boarding = True;
    try {
        self.show_race("Connecting…");
        seat: Seat = await board_race(code);
        if seat.error {
            self.show_race(seat.error);
            return;
        }
        self.play("Paused");
        room = Fleet(seat=seat);
        self.fleet = room;
        document.getElementById("open-race").hidden = True;
        document.getElementById("race-join").hidden = True;
        document.getElementById("race-active").hidden = False;
        document.getElementById(
            "race-name"
        ).textContent = f"{seat.code} · P{seat.index + 1}";
        document.getElementById("race-start").hidden = seat.index != 0;
        document.getElementById("race-start").disabled = True;
        setTimeout(lambda { self.exchange(room) }, 0);
    } except Exception {
        self.show_race("Could not connect to the race server.");
    } finally {
        self.boarding = False;
    }
}

impl Helm.exchange(room: Fleet) {
    if self.fleet is not room {
        return;
    }
    action = room.operation;
    room.operation = "poll";
    start = window.performance.now();
    try {
        packet: Packet = await race_inputs(
            room.seat.code, room.seat.ticket, room.tick, self.controller(), action
        );
        if self.fleet is not room {
            return;
        }
        room.latency = int(Math.round(window.performance.now() - start));
        if packet.phase == "Closed" {
            self.retire(room, packet.error);
            return;
        }
        self.receive(room, packet);
    } except Exception as err {
        console.error(err);
        self.retire(room, "The race connection was lost.");
        return;
    }
    if self.fleet is room {
        setTimeout(
            lambda { self.exchange(room) }, 250 if room.phase == "Lobby" else 50
        );
    }
}

impl Helm.receive(room: Fleet, packet: Packet) {
    room.phase = packet.phase;
    active: any = document.getElementById("race-start");
    document.getElementById("race-address").hidden = room.phase != "Lobby";
    active.hidden = room.seat.index != 0 or room.phase != "Lobby";
    if room.phase == "Lobby" {
        active.disabled = packet.tick < 2;
        self.show_race(
            packet.error or f"{packet.tick} / 4 players · Share the code above"
        );
        return;
    }
    if room.phase == "Countdown" {
        self.show_race(
            f"Starting in {Math.ceil(-packet.tick / 60)} · {self.prompt} to steer"
        );
        return;
    }
    if not room.streams {
        self.clear_rivals();
        self.world.trip.seek(0, self.past);
        self.world.trip.fork();
        self.past = [];
        self.world.ticks = 0;
        self.world.view = "Player";
        self.world.isolated = False;
        self.world.layers();
        for i in range(len(packet.streams)) {
            room.streams.append([]);
            if i != room.seat.index {
                self.rivals.append(self.rival(i));
            }
        }
        self.mode = "Racing";
        self.samples = [];
        self.world.reset();
    }
    room.lanes = packet.lanes;
    for (i, moves) in enumerate(packet.streams) {
        for move in moves {
            room.streams[i].append(move);
        }
    }
    room.tick = packet.tick;
    self.left = Math.max(self.left, room.tick - room.current - 2);
    if self.world.trip.won {
        self.show_race(
            f"Finished · {Math.round(self.world.trip.tick * 100 / 60) / 100} s · Leave "
            f"to review",
        );
    } elif room.phase == "Finished" {
        self.show_race("Time limit reached · Leave to review");
    } else {
        self.show_race(f"{len(room.lanes)} racing · {room.latency} ms · WASD");
    }
}

impl Helm.sail_together(room: Fleet) {
    if room.current >= room.tick {
        self.left = 0;
        return;
    }
    p = self.world.trip;
    if not p.won {
        packed = room.streams[room.seat.index][room.current];
        self.past.append(packed);
        prior = p.lit;
        p.input(packed);
        if p.lit != prior {
            self.chime();
        }
        self.world.ticks = p.tick;
    }
    for rival in self.rivals {
        rival.model.visible = rival.lane in room.lanes and not self.world.isolated;
        if rival.lane in room.lanes and not rival.trip.won {
            motion = room.streams[rival.lane][room.current];
            rival.past.append(motion);
            rival.trip.input(motion);
            self.place(rival);
        }
    }
    room.current += 1;
}

impl Helm.rival(lane: int) -> Rival {
    basin = Basin(engine=self.world.trip.basin.engine);
    basin.open();
    model: any = self.world.sail.clone(True);
    for part in model.children {
        part.material = part.material.clone();
        part.material.color.set(["#75c8ff", "#75f5cb", "#ffc064", "#e694ff"][lane]);
        part.material.transparent = True;
        part.material.depthWrite = False;
        part.material.opacity = 0.6;
    }
    self.world.scene.add(model);
    trip = Voyage(basin=basin);
    trip.record();
    return Rival(lane=lane, trip=trip, model=model);
}

impl Helm.place(rival: Rival) {
    rival.model.position.copy(rival.trip.basin.hull.translation());
    rival.model.quaternion.copy(rival.trip.basin.hull.rotation());
}

impl Helm.dispose(rival: Rival) {
    self.world.scene.remove(rival.model);
    for part in rival.model.children {
        part.material.dispose();
    }
    rival.trip.basin.close();
}

impl Helm.retire(room: Fleet, message: str) {
    self.play("Paused");
    if room.streams {
        for rival in self.rivals {
            if rival.lane not in room.lanes {
                self.dispose(rival);
            }
        }
        self.rivals = [r for r in self.rivals if r.lane in room.lanes];
    }
    self.fleet = None;
    document.getElementById("race-active").hidden = True;
    document.getElementById("open-race").hidden = False;
    self.show_race(message);
}

impl Helm.network -> any {
    room = self.fleet;
    if room is None {
        return None;
    }
    return {
        "phase": room.phase,
        "lane": room.seat.index + 1,
        "tick": room.tick,
        "shown": room.current,
        "latency": room.latency,
        "peers": [
            {
                "lane": rival.lane + 1,
                "x": rival.trip.x,
                "z": rival.trip.z,
                "target": rival.trip.target(),
                "tick": rival.trip.tick,
            }
            for rival in self.rivals
            if rival.lane in room.lanes
        ],
    };
}

impl Helm.clear_rivals {
    for rival in self.rivals {
        self.dispose(rival);
    }
    self.rivals = [];
}

impl Helm.valid_log(moves: any) -> bool {
    return Array.isArray(moves)
        and len(moves) <= 36000
        and all([
            isinstance(v, int) and v == Math.floor(v) and abs(v) <= 4
            for v in moves
        ]);
}

impl Helm.valid_crew(crew: any) -> bool {
    if not Array.isArray(crew) or len(crew) > 3 {
        return False;
    }
    for lane in crew {
        if not lane
            or not isinstance(getattr(lane, "index", None), int)
            or lane.index != Math.floor(lane.index)
            or lane.index < 0
            or lane.index > 3
            or not self.valid_log(getattr(lane, "inputs", None))
            or not isinstance(getattr(lane, "tick", None), int)
            or lane.tick < 0
            or lane.tick > len(lane.inputs)
            or lane.tick != Math.floor(lane.tick)
        {
            return False;
        }
    }
    return True;
}

impl Helm.load_crew(crew: any) {
    for lane in crew {
        rival = self.rival(lane.index);
        rival.past = lane.inputs;
        self.rivals.append(rival);
    }
}
