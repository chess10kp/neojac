impl Helm.handle(msg: any) {
    w = self.world;
    op: str = msg.op;
    arg: any = getattr(msg, "value", None);
    if self.fleet
        and op in ["play", "step", "seek", "time", "recording", "crew", "compare"]
    {
        return;
    }
    if op == "select" and w.items.has(arg) {
        w.chosen = arg;
        w.layers();
    } elif op == "camera" and arg in ["Orbit", "Player", "Map", "Fly", "Dolly"] {
        w.view = arg;
    } elif op == "home" {
        w.home();
    } elif op == "frame" {
        w.frame_item();
    } elif op == "isolate" {
        w.isolated = not w.isolated;
        for rival in self.rivals {
            rival.model.visible = not w.isolated;
        }
        w.layers();
    } elif op == "layer"
        and arg in ["Lit", "Bounds", "Wireframe", "Physics", "Streaming"]
    {
        w.layer = arg;
        w.layers();
    } elif op == "pose" {
        w.restore(arg);
    } elif op == "compare" {
        self.compare(arg);
        return;
    } elif op == "capture" {
        w.draw();
        self.shot = w.renderer.domElement.toDataURL("image/jpeg", 0.88);
        return;
    } elif op == "play" and arg in ["Live", "Pilot", "Paused", "Sequence", "Replay"] {
        if arg == "Replay" and w.trip.tick >= len(self.past) {
            self.seek(0);
        }
        self.play(arg);
    } elif op == "recording" and self.valid_log(arg) {
        self.clear_rivals();
        self.seek(0);
        w.trip.fork();
        self.past = arg;
    } elif op == "crew" and arg and self.valid_crew(arg) {
        self.clear_rivals();
        self.load_crew(arg);
        self.seek(0);
    } elif op == "seek" and isinstance(arg, int) {
        self.seek(arg);
    } elif op == "time" and isinstance(arg, int) {
        self.play("Paused");
        w.ticks = max(0, min(960, arg));
    } elif op == "step" {
        if w.trip.tick < len(self.past) {
            self.seek(w.trip.tick + 1);
        } elif not w.trip.won {
            self.play("Live");
            self.step();
            self.play("Paused");
        }
    }
    self.dirty = True;
}

impl Helm.snapshot -> any {
    w = self.world;
    p = w.trip;
    self.hud.hidden = self.link.host != "" and w.view != "Player";
    if self.dirty {
        w.draw();
    }
    r: any = w.renderer.info;
    shot = self.shot;
    self.shot = "";
    matched: any = self.matched;
    self.matched = None;
    times = sorted(self.samples);
    return {
        "name": "Greywake",
        "world": "North Reach",
        "selection": w.chosen,
        "items": w.describe(),
        "mode": self.mode,
        "camera": w.pose(),
        "layer": w.layer,
        "isolated": w.isolated,
        "target": p.target(),
        "tick": p.tick,
        "recorded": len(self.past),
        "fps": 60,
        "time": w.ticks,
        "length": 960,
        "events": p.hits,
        "path": [
            {
                "name": gate.name,
                "id": f"mark{i}",
                "tick": p.hits[i] if i < p.lit else -1,
                "current": i == p.lit,
            }
            for (i, gate) in enumerate(p.route)
        ],
        "tracks": [
            {"name": "Beacon sweep", "id": "light", "start": 0, "end": 960},
            {"name": "Dolly in", "id": "light", "start": 0, "end": 480},
            {"name": "Arc to dock", "id": "mark3", "start": 480, "end": 960},
            {"name": "Harbor bell", "id": "mark3", "start": 480, "end": 570},
            {"name": "Wingbeat", "id": "gull", "start": 0, "end": 960},
            {"name": "Wind waves", "id": "sea", "start": 0, "end": 960},
        ],
        "cameras": ["Orbit", "Map", "Player", "Fly", "Dolly"],
        "layers": ["Lit", "Bounds", "Wireframe", "Physics", "Streaming"],
        "commands": [
            "camera",
            "home",
            "frame",
            "layer",
            "isolate",
            "pose",
            "select",
            "capture",
        ]
            + (
                []
                    if self.fleet
                    else [
                        "play",
                        "seek",
                        "step",
                        "time",
                        "recording",
                        "crew",
                        "compare",
                    ]
            ),
        "scenario": "Harbor approach",
        "rules": "impl/voyage.impl.jac",
        "capture": shot,
        "matched": matched,
        "inputs": self.past if shot != "" else [],
        "crew": [
            {"index": rival.lane, "tick": rival.trip.tick, "inputs": rival.past}
            for rival in self.rivals
            if rival.model.visible or w.isolated
        ]
            if shot
            else [],
        "network": self.network(),
        "physics": p.basin.inspect(),
        "streaming": w.streaming(),
        "checkpoints": len(p.saves),
        "stats": {
            "gpu": w.profile(),
            "renderer": w.graphics,
            "triangles": r.render.triangles,
            "draws": r.render.drawCalls,
            "geometry": r.memory.geometries,
            "samples": len(times),
            "history": self.samples,
            "resolution": [w.renderer.domElement.width, w.renderer.domElement.height],
            "p95": times[int(Math.ceil(len(times) * 0.95)) - 1]
                if len(times) > 0
                else 0,
        },
    };
}

impl Helm.compare(take: any) {
    w = self.world;
    if not take
        or not w.items.has(getattr(take, "selection", None))
        or not w.valid_pose(getattr(take, "camera", None))
        or getattr(take, "layer", None) not in [
            "Lit",
            "Bounds",
            "Wireframe",
            "Physics",
            "Streaming",
        ]
        or not isinstance(getattr(take, "isolated", None), bool)
        or not self.valid_log(getattr(take, "inputs", None))
        or not self.valid_crew(getattr(take, "crew", None) or [])
        or not window.Number.isSafeInteger(getattr(take, "tick", None))
        or take.tick < 0
        or take.tick > len(take.inputs)
        or not window.Number.isSafeInteger(getattr(take, "time", None))
        or not Array.isArray(getattr(take, "size", None))
        or len(take.size) != 2
        or not all([
            (isinstance(v, int) and v == Math.floor(v)) and v > 0 and v <= 8192
            for v in take.size
        ])
        or take.size[0] * take.size[1] > 16777216
    {
        return;
    }
    trip = w.trip;
    camera: any = w.pose();
    aspect: float = w.camera.aspect;
    viewport: any = w.renderer.getSize(new(w.api.Vector2));
    ratio: float = w.renderer.getPixelRatio();
    chosen = w.chosen;
    ticks = w.ticks;
    layer = w.layer;
    alone = w.isolated;
    preview = Basin(engine=trip.basin.engine);
    preview.open();
    saved_inputs = self.past;
    saved_samples = self.samples;
    saved_mode = self.mode;
    previous = self.rivals;
    for rival in previous {
        rival.model.visible = False;
    }
    self.rivals = [];
    try {
        crew: any = getattr(take, "crew", None) or [];
        self.load_crew(crew);
        for (i, rival) in enumerate(self.rivals) {
            rival.trip.seek(crew[i].tick, rival.past);
            rival.model.visible = not take.isolated;
            self.place(rival);
        }
        w.trip = Voyage(basin=preview, route=trip.route);
        for packed in take.inputs[:take.tick] {
            w.trip.input(packed);
        }
        w.restore(take.camera);
        w.chosen = take.selection;
        w.ticks = take.time;
        w.layer = take.layer;
        w.isolated = take.isolated;
        w.layers();
        w.camera.aspect = take.size[0] / take.size[1];
        w.camera.updateProjectionMatrix();
        w.renderer.setDrawingBufferSize(take.size[0], take.size[1], 1);
        w.draw();
        self.past = take.inputs;
        self.samples = [];
        self.mode = "Paused";
        self.shot = w.renderer.domElement.toDataURL("image/jpeg", 0.88);
        candidate: any = self.snapshot();
        self.matched = {
            "proposal": candidate,
            "capture": candidate["capture"],
            "triangles": w.renderer.info.render.triangles,
            "draws": w.renderer.info.render.drawCalls,
            "target": w.trip.target(),
            "tick": w.trip.tick,
        };
    } finally {
        self.past = saved_inputs;
        self.samples = saved_samples;
        self.mode = saved_mode;
        self.clear_rivals();
        self.rivals = previous;
        for rival in previous {
            rival.model.visible = not alone;
        }
        w.trip = trip;
        preview.close();
        w.restore(camera);
        w.camera.aspect = aspect;
        w.camera.updateProjectionMatrix();
        w.renderer.setDrawingBufferSize(viewport.x, viewport.y, ratio);
        w.chosen = chosen;
        w.ticks = ticks;
        w.layer = layer;
        w.isolated = alone;
        w.layers();
        w.draw();
    }
}
