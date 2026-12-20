test "A camera bookmark restores its flight position and lens" {
    flight = Flight();
    flight.command("camera", "Channel");
    flight.camera.x = 6.4;
    flight.camera.y = 3.5;
    flight.camera.fov = 0.8;
    saved = flight.pose();
    flight.command("home", None);
    flight.command("pose", saved);
    assert flight.pose() == saved;
}

def take_request(flight: Flight) -> dict[str, any] {
    return {
        "inputs": flight.race.tape.frames,
        "camera": flight.pose(),
        "tick": flight.race.tape.tick,
        "time": flight.moment(),
        "size": [1280, 720],
        "layer": "Lit",
        "isolated": False,
    };
}

test "Take comparison rejects an incomplete view" {
    flight = Flight();
    flight.command("time", 420);
    request = take_request(flight);
    request["camera"].pop("pitch");
    flight.command("compare", request);
    assert flight.comparison is None;
}

test "Take comparison rejects an invalid field of view" {
    flight = Flight();
    request = take_request(flight);
    request["camera"]["zoom"] = 0.25;
    flight.command("compare", request);
    assert flight.comparison is None;
}

test "Take comparison rejects a mismatched sequence time" {
    flight = Flight();
    flight.cue(420.25, False);
    request = take_request(flight);
    request["time"] = 421;
    flight.command("compare", request);
    assert flight.comparison is None;
}

test "Take comparison preserves the fractional sample" {
    flight = Flight();
    flight.cue(420.25, False);
    request = take_request(flight);
    flight.command("compare", request);
    assert flight.comparison["camera"]["sequence"] == 420.25;
}

test "Take comparison accepts a paused flight outside the sequence" {
    flight = Flight();
    flight.command("step", None);
    request = take_request(flight);
    flight.command("compare", request);
    assert flight.comparison is not None;
}

test "Take comparison rejects a different shading layer" {
    flight = Flight();
    request = take_request(flight);
    request["layer"] = "Normals";
    flight.command("compare", request);
    assert flight.comparison is None;
}

test "The cockpit packs remapped controls into the same recording" {
    flight = Flight();
    flight.mode = "Cockpit";
    flight.controls.sample({87, 65, 69});
    assert flight.thrust() == 24;
    flight.controls.keys[90] = "forward";
    flight.controls.sample({90, 65, 69});
    assert flight.thrust() == 24;
    flight.mode = "Free";
    assert flight.thrust() == 13;
}

test "The channel pilot clears every hoop in order" {
    race = Trial();
    race.begin("Pilot");
    for i in range(900) {
        race.advance(13);
        if race.mode == "Paused" {
            break;
        }
    }
    assert len(race.hits) == 4, str(race.hits);
    assert race.mode == "Paused";
}

test "Replay reconstructs checkpoint times and the final flight position" {
    race = Trial();
    race.begin("Pilot");
    for i in range(300) {
        race.advance(13);
    }
    before = (race.ship.x, race.ship.y, race.ship.z, race.hits);
    race.seek(47);
    race.begin("Replay");
    for i in range(253) {
        race.advance(13);
    }
    assert race.mode == "Paused";
    assert (race.ship.x, race.ship.y, race.ship.z, race.hits) == before;
}

test "Loading a take rejects invalid flight controls without losing the run" {
    flight = Flight();
    flight.race.advance(13);
    flight.command("recording", [27]);
    assert flight.race.tape.frames == [13] and flight.race.tape.tick == 1;
}

test "The harbor bell sounds from the hoop behind the pilot after crossing" {
    flight = Flight();
    flight.bell = flight.audio.wave(BELL);
    flight.mode = "Cockpit";
    flight.race.begin("Pilot");
    for i in range(180) {
        flight.race.advance(13);
        if flight.race.hits {
            break;
        }
    }
    flight.follow();
    flight.chime(0);
    samples = flight.audio.render(4096);
    assert max(samples) > f32(0.001);
}

test "Rewinding the flight clears ringing checkpoints and reflections" {
    flight = Flight();
    flight.bell = flight.audio.wave(BELL);
    flight.race.begin("Pilot");
    for i in range(150) {
        flight.race.advance(13);
    }
    flight.follow();
    flight.chime(0);
    flight.audio.render(1200);
    flight.command("seek", 0);
    assert flight.audio.render(4096) == [f32(0)] * 8192;
}

test "The checkpoint signal follows the next gate when rewinding" {
    points = tensor[f32, _, 4](shape=(3, 4));
    colors = tensor[f32, _, 4](shape=(3, 4));
    bands = tensor[f32, _, 3](shape=(3, 3));
    for i in range(3) {
        bands[i, 0] = f32(i);
        bands[i, 1] = f32(0);
        bands[i, 2] = f32(0);
    }
    kernel(signal).run(3, points, colors, bands, f32(0), f32(1));
    assert colors[0, 1] > colors[0, 2] and colors[0, 1] > colors[0, 0];
    assert colors[1, 2] > colors[1, 0] and points[1, 3] > points[2, 3];
    assert colors[2, 0] > colors[2, 2];
    kernel(signal).run(3, points, colors, bands, f32(0), f32(0));
    assert colors[0, 2] > colors[0, 0] and colors[1, 0] > colors[1, 2];
}

test "Scrubbing the dolly preserves the flight playhead and input history" {
    flight = Flight();
    flight.command("play", "Pilot");
    for i in range(150) {
        flight.race.advance(13);
    }
    recorded = list(flight.race.tape.frames);
    flight.command("time", 420);
    assert flight.mode == "Dolly" and flight.moment() == 420;
    assert flight.race.tape.tick == 150 and flight.race.tape.frames == recorded;
    assert flight.race.mode == "Paused";
}

test "A dolly samples between ticks without changing the flight clock" {
    flight = Flight();
    flight.command("time", 120);
    flight.command("play", "Sequence");
    flight.camera = flight.tour.advance(6000000, 60);
    expected = flight.tour.path.sample(120.36);
    assert abs(flight.camera.x - expected[0]) < 0.00000001;
    assert flight.moment() == 120 and flight.race.clock.alpha() == 0.0;
    assert abs(float(flight.pose()["sequence"]) - 120.36) < 0.00000001;
}

test "A dolly resumes at its fractional pose and clamps to its last key after a stall" {
    flight = Flight();
    flight.cue(690.0, True);
    flight.camera = flight.tour.advance(8000000, 60);
    flight.command("play", "Paused");
    paused = flight.pose();
    flight.command("play", "Sequence");
    assert flight.pose() == paused;
    flight.camera = flight.tour.advance(750000000, 60);
    assert flight.position() == 720.0;
}

test "Returning from the sequence restores the flight camera" {
    flight = Flight();
    flight.command("play", "Pilot");
    flight.command("time", 420);
    flight.command("play", "Live");
    assert flight.mode == "Cockpit";
}

test "Returning from the sequence retains a fractional flight tick" {
    flight = Flight();
    flight.command("play", "Pilot");
    flight.race.clock.advance(8000000);
    flight.command("time", 420);
    flight.command("play", "Live");
    assert flight.race.clock.advance(9000000) == 1;
}

test "Step is unavailable at the finish until the flight rewinds" {
    flight = Flight();
    flight.command("play", "Pilot");
    for i in range(500) {
        flight.race.advance(13);
    }
    assert "step" not in flight.commands();
    flight.command("seek", flight.race.hits[0]);
    assert "step" in flight.commands();
}

test "Step cannot advance a full input tape" {
    flight = Flight();
    flight.race.tape.capacity = 1;
    flight.command("step", None);
    assert "step" not in flight.commands();
}

test "The cutter trims both sails independently without moving the hull or mast" {
    patrol = Patrol();
    rig = patrol.rig;
    pose = rig.sample(patrol.trim, 1.8);
    current = rig.world(pose);
    assert pose[0].matrix() == rig.rest[0].matrix();
    assert current[1].y == 0.74 and current[2].y == 0.74;
    assert current[1].matrix()[2] < -0.4 and current[2].matrix()[2] > 0.2;
}

test "The cutter navigates a closed circuit with room for the hull" {
    patrol = Patrol();
    patrol.chart();
    assert patrol.position(0.0) == patrol.position(patrol.total);
    for i in range(int(patrol.total * 4)) {
        (x, z) = patrol.position(i * 0.25);
        for j in range(12) {
            angle = math.pi * j / 6.0;
            assert coast_height(x + 1.7 * math.cos(angle), z + 1.7 * math.sin(angle))
                < -0.3;
        }
    }
}

test "The dolly clears the moving cutter throughout the waterline shot" {
    patrol = Patrol();
    patrol.chart();
    tour = Tour();
    for tick in range(tour.end() + 1) {
        camera = tour.sample(tick);
        boat = patrol.pose(tick / 60);
        if camera.y < boat.y + 4.5 {
            distance = math.hypot(camera.x - boat.x, camera.z - boat.z);
            assert distance > 2.5, f"tick {tick} passed within {distance} m";
        }
    }
}

test "A checkpoint describes its signal pass without presenting a shader name as a "
    "color" {
    item = Trial().course[0].item();
    assert item["materials"] == [] and "Signal bands" in item["behavior"];
}

test "The flight options reject a missing capture prefix before opening a device" {
    try {
        options(["--capture"]);
        assert False;
    } except SystemExit as e {
        assert e.code == 2;
    }
}

test "The flight options accept a mesh pack after the sequence range" {
    flags = options(["--sequence", "film", "0", "720", "60", "--assets", "coast.zip"]);
    assert flags.sequence == "film"
        and flags.assets == "coast.zip"
        and flags.stride == 60;
}

test "The flight options reject simultaneous capture and cooking" {
    try {
        options(["--cook", "coast.zip", "--capture", "film"]);
        assert False;
    } except SystemExit as e {
        assert e.code == 2;
    }
}

test "Every grove can be framed inside the free camera limits" {
    for (name, cell) in forest().items() {
        c = cell.frame();
        assert -96.0 <= c.x <= 96.0
            and -60.0 <= c.z <= 115.0
            and coast_height(c.x, c.z) + 1.25 <= c.y <= 56.0, name;
    }
}

test "A distant grove uses less than half the triangles of its close view" {
    for (name, cell) in forest().items() {
        assert 2 * len(cell.model(True).indices) < len(cell.model(False).indices), name;
    }
}

test "A broken race connection shuts down the server without a traceback" {
    listener = Listener();
    client = connect("127.0.0.1", listener.port);
    try {
        client.sock.sendall((65537).to_bytes(4, "big"));
        serve_race(listener);
        assert not client.poll() and client.closed;
    } finally {
        client.close();
        listener.close();
    }
}

test "The rival is absent before the other player joins" {
    duel = Duel(Prediction(Tape(100)), False);
    assert not duel.visible(Camera(0.0, 5.0, -20.0), duel.pose(), 1.0);
}

test "The rival cannot obscure the view from inside its wings" {
    duel = Duel(Prediction(Tape(100)), False, phase="Racing");
    camera = Camera(0.0, 6.0, -30.0);
    assert not duel.visible(camera, duel.pose(), 0.8);
    camera.z -= 2.0;
    assert duel.visible(camera, duel.pose(), 0.8);
}

test "Leaving a race restores the last confirmed flight for solo replay" {
    flight = Flight();
    race = flight.race;
    duel = Duel(Prediction(race.tape), False);
    flight.duel = duel;
    assert "leave" in flight.commands() and "play" not in flight.commands();
    race.advance(22);
    race.advance(22);
    duel.prediction.commit(0, [13]);
    flight.command("leave", None);
    assert flight.duel is None
        and race.mode == "Paused"
        and "play" in flight.commands();
    assert race.tape.frames == [13] and race.tape.tick == 1 and race.ship.z == -30.0;
    flight.command("play", "Replay");
    assert race.tape.tick == 0 and race.mode == "Replay";
}

test "A lost server cannot add predicted inputs to the flight recording" {
    flight = Flight();
    race = flight.race;
    flight.duel = Duel(Prediction(race.tape), False, phase="Disconnected");
    race.advance(22);
    flight.command("leave", None);
    assert race.tape.tick == 0 and race.tape.frames == [];
}

test "A silent pilot loses queued thrust as well as the held control" {
    listener = Listener();
    client = connect("127.0.0.1", listener.port);
    try {
        lane = Lane(client);
        lane.input(INPUT.pack(b"GWC1", 1, 0) + bytes([22, 22, 22]), 0.0);
        lane.step(0.1);
        lane.step(0.51);
        lane.input(INPUT.pack(b"GWC1", 2, 2), 0.52);
        lane.step(0.53);
        assert lane.trial.tape.frames == [22, 13, 13];
    } finally {
        client.close();
        listener.close();
    }
}

test "Race results give a trailing pilot thirty seconds after the first finish" {
    assert race_end([], [1, 2, 3, 451]) == 2251;
    assert race_end([1, 2, 3, 452], [1, 2, 3, 451]) == 452;
    assert race_end([1, 2, 3, 35900], []) == 36000;
}

test "Race results discard any predicted finish beyond the time limit" {
    race = Trial();
    race.tape.frames = [13] * 2260;
    duel = Duel(Prediction(race.tape, confirmed=2250), False);
    packet = REPLY.pack(b"GWS1", 1, 2251, 0)
        + Flyer(2251, race.ship, []).encode()
        + Flyer(451, race.ship, [135, 239, 342, 451]).encode()
        + bytes([13]);
    duel.apply(race, packet, 1);
    assert duel.phase == "Finished" and race.tape.tick == 2251;
    assert len(race.tape.frames) == 2251 and duel.target(race) == "Time up · 0/4 gates";
}

test "Race results identify ties from confirmed splits" {
    race = Trial(hits=[135, 239, 342, 451]);
    duel = Duel(Prediction(race.tape), False, phase="Finished");
    duel.rival.hits = [136, 240, 343, 451];
    assert duel.target(race) == "Tie · 7.52 s";
}

test "Race results report cleared gates on timeout instead of the next target" {
    race = Trial(hits=[135]);
    assert race.result([135, 239, 342, 451]) == "Time up · 1/4 gates";
}

test "The outer coast descends below the sea before the terrain mesh ends" {
    headland = model("Headland");
    extent = max([
        abs(float(headland.points[i]))
        for i in range(0, len(headland.points), 4)
    ]);
    for i in range(0, len(headland.points), 4) {
        if abs(float(headland.points[i])) == extent {
            assert headland.points[i + 1] < f32(-1);
        }
    }
}

test "The outer coast has water to the far plane from every inspection position" {
    sea = model("Ocean");
    extent = Camera(0.0, 0.0, 0.0).far;
    assert float(sea.points[0]) <= -extent - 96.0;
    assert float(sea.points[2]) <= -extent - 60.0;
    assert float(sea.points[-4]) >= extent + 96.0;
    assert float(sea.points[-2]) >= extent + 115.0;
}

test "Framing a grove keeps all its vertices inside the viewport" {
    for (name, cell) in forest().items() {
        c = cell.frame();
        point = cell.model(False).points;
        for i in range(0, len(point), 4) {
            x = float(point[i]) - c.x;
            y = float(point[i + 1]) - c.y;
            z = float(point[i + 2]) - c.z;
            ahead = x * math.sin(c.yaw) + z * math.cos(c.yaw);
            depth = ahead * math.cos(c.pitch) + y * math.sin(c.pitch);
            half = depth * math.tan(0.5 * c.fov);
            assert abs(x * math.cos(c.yaw) - z * math.sin(c.yaw))
                < half * 16.0 / 9.0, name;
            assert abs(ahead * math.sin(c.pitch) - y * math.cos(c.pitch)) < half, name;
        }
    }
}

test "Framing a grove leaves the approach available as a camera preset" {
    flight = Flight();
    flight.groves = forest();
    start = flight.pose();
    flight.command("select", list(flight.groves.keys())[0]);
    flight.command("frame", None);
    assert flight.pose()["mode"] == "Free";
    flight.command("camera", "Approach");
    assert flight.pose() == start;
}

test "A free camera detaches from a moving subject at its current pose" {
    flight = Flight();
    flight.command("camera", "Cockpit");
    eye = flight.pose();
    eye["mode"] = "Free";
    flight.command("camera", "Free");
    flight.race.ship.x += 1.0;
    flight.follow();
    assert flight.pose() == eye;
}

test "Moving the camera frees its preset in the selector" {
    flight = Flight();
    flight.command("camera", "Channel");
    flight.camera.x += 0.5;
    assert flight.pose()["mode"] == "Free";
}

test "A combined canopy uses fewer triangles than its distant groves" {
    for group in stands(forest()).values() {
        assert len(group.model().indices)
            < sum([len(cell.model(True).indices) for cell in group.groves]);
    }
}

test "Framing a combined canopy exposes its individual groves" {
    flight = Flight();
    flight.groves = forest();
    flight.woodland = stands(flight.groves);
    for (name, cell) in flight.groves.items() {
        flight.canopy.leaf(name, cell.center(), cell.radius());
    }
    for (name, group) in flight.woodland.items() {
        flight.canopy.combine(
            name, [cell.name for cell in group.groves], group.error()
        );
    }
    for name in flight.woodland.keys() {
        flight.command("select", name);
        flight.command("frame", None);
        assert name in flight.omitted(720);
    }
}

test "The ocean removes waves beyond the local sampling limit" {
    points = tensor[f32, _, 4](shape=(2, 4));
    normals = tensor[f32, _, 4](shape=(2, 4));
    colors = tensor[f32, _, 4](shape=(2, 4));
    bed = tensor[f32, _, 3](shape=(2, 3));
    for i in range(2) {
        points[i, 0] = f32(-2.0);
        points[i, 2] = f32(6.0);
        bed[i, 0] = f32(0.3125) if i == 0 else f32(20);
        bed[i, 1] = f32(0.3125);
        bed[i, 2] = f32(-4);
    }
    kernel(swell).run(2, points, normals, colors, bed, f32(1));
    assert abs(points[0, 1] - waterline(f32(-2), f32(6), f32(1))) < f32(0.00001);
    assert points[1, 1] == f32(0)
        and normals[1, 0] == f32(0)
        and normals[1, 2] == f32(0);
}

test "The stone texture repeats across the final tile without a filtering seam" {
    size = ROCK_GRID.interior;
    stride = 4 * (size + 2);
    for level in range(ROCK_GRID.levels()) {
        first = stone_tile(level, 0, 0);
        last = stone_tile(level, (ROCK_GRID.tiles >> level) - 1, 0);
        for i in range(size + 2) {
            at = i * stride;
            assert first[at:at + 8] == last[at + stride - 8:at + stride];
        }
    }
}

test "The moored buoy stays afloat through the tour" {
    mooring = Mooring();
    mooring.sample(720, 60);
    for (tick, state) in enumerate(mooring.states) {
        p = state.pose;
        height = float(waterline(f32(p.x), f32(p.z), f32(tick / 60)));
        assert abs(p.y - height) < 0.32
            and p.matrix()[5] > 0.8, f"{tick} {p.y} {height}";
    }
}

test "A moored buoy interpolates between fixed simulation states" {
    mooring = Mooring();
    a = mooring.sample(80, 60);
    middle = mooring.sample(80.5, 60);
    b = mooring.sample(81, 60);
    assert abs(middle.pose.y - (a.pose.y + b.pose.y) * 0.5) < 0.00000001;
    assert len(mooring.states) == 82 and a.pose.y != b.pose.y;
}

test "Scrubbing the moored buoy restores exact body state" {
    mooring = Mooring();
    first = mooring.sample(80, 60).inspect();
    last = mooring.sample(240, 60).inspect();
    assert first != last;
    assert mooring.sample(80, 60).inspect() == first;
    assert mooring.sample(240, 60).inspect() == last;
}
