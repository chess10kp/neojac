impl cloud(n: int) -> list[f32] {
    out = [f32(0.0)] * (4 * n);
    seed = 19471;
    for i in range(n) {
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        a = seed / 4294967296.0;
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        b = seed / 4294967296.0;
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        c = seed / 4294967296.0;
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        d = seed / 4294967296.0;
        t = (i % 48) / 48.0;
        r = 0.315 + (2.04 * t * t + 0.032 * b + 0.012 * d) * (0.99 + a * 0.026);
        angle = a * 6.283185307 + r * 2.8;
        if i % 7 == 0 {
            r = 0.303 + b * 2.11;
        }
        if i % 3 == 0 {
            angle = (i % 5) * 1.256637 - 3.6 * r + c * c * 0.92;
        }
        depth = (c - 0.5) * (0.004 + d * d * 0.082);
        if i % 23 == 0 {
            depth *= 7.0;
        }
        if i % 53 == 0 {
            depth = (c - 0.5) * 2.6;
        }
        out[4 * i] = f32(math.cos(angle) * r);
        out[4 * i + 1] = f32(math.sin(angle) * r);
        out[4 * i + 2] = f32(depth);
        out[4 * i + 3] = f32(b * b + (1.2 if i % 53 == 0 else 0.0));
    }
    return out;
}

impl build(gpu: FrameGraph) {
    gpu.upload(0, 4, cloud(COUNT));
    gpu.upload(1, 2, [f32(x) for x in [-1, -1, 3, -1, -1, 3]]);
    dust = Port("dust", "storage");
    clip = Port("pos", "position");
    gpu.compute(
        "Orbit",
        COUNT,
        shader(
            "compute", kernel(orbit).code("portable"), [dust, Port("dt", "uniform", 1)]
        ),
    );
    backdrop = shader(
        "vertex",
        kernel(quad).code("portable"),
        [Port("triangle", "storage", 1), clip, Port("uv", "output")],
    );
    sky = shader(
        "fragment",
        kernel(corona).code("portable"),
        [
            Port("uv", "input"),
            Port("color", "color"),
            Port("pitch_y", "uniform", 5),
            Port("zoom", "uniform", 6),
            Port("roll_x", "uniform", 7),
            Port("roll_y", "uniform", 8),
            Port("phase", "uniform", 9),
        ],
    );
    gpu.draw("Photon ring", 3, backdrop, sky, "triangles");
    particles = shader(
        "vertex",
        kernel(project).code("portable"),
        [
            dust,
            clip,
            Port("tint", "output"),
            Port("yaw_x", "uniform", 2),
            Port("yaw_y", "uniform", 3),
            Port("pitch_x", "uniform", 4),
            Port("pitch_y", "uniform", 5),
            Port("zoom", "uniform", 6),
            Port("roll_x", "uniform", 7),
            Port("roll_y", "uniform", 8),
        ],
    );
    glow = shader(
        "fragment",
        kernel(light).code("portable"),
        [Port("tint", "input"), Port("color", "color")],
    );
    gpu.draw("Accretion disk", COUNT, particles, glow, blend="add");
}

impl Camera.update(gpu: FrameGraph, elapsed: float) {
    if gpu.key(32) and not self.space {
        self.playing = not self.playing;
    }
    self.space = gpu.key(32);
    (x, y) = gpu.cursor();
    if gpu.button(0) and self.dragging {
        self.yaw += (x - self.last_x) * 4;
        self.pitch += (self.last_y - y) * 2;
    }
    self.dragging = gpu.button(0);
    self.last_x = x;
    self.last_y = y;
    self.pitch += elapsed * (int(gpu.key(87)) - int(gpu.key(83)));
    self.yaw += elapsed * (int(gpu.key(68)) - int(gpu.key(65)));
    self.roll += elapsed * (int(gpu.key(69)) - int(gpu.key(81)));
    self.zoom += elapsed * (int(gpu.key(265)) - int(gpu.key(264)));
    self.pitch = min(1.55, max(0.025, self.pitch));
    self.zoom = min(2.6, max(0.44, self.zoom));
    if gpu.key(82) {
        self.command("home", None);
    }
}

impl Camera.command(op: str, value: any) {
    if op == "select" and value in ["Orbit", "Photon ring", "Accretion disk"] {
        self.selected = str(value);
    } elif op == "play" and value in ["Paused", "Live"] {
        self.playing = value == "Live";
    } elif op == "step" {
        self.playing = False;
        self.step = True;
    } elif op == "frame" {
        self.zoom = 2.5 if self.selected == "Photon ring" else 0.68;
    } elif op == "camera" and value in ["Orbit", "Polar", "Edge on"] {
        self.mode = str(value);
        self.pitch = 1.55
            if self.mode == "Polar"
            else (0.025 if self.mode == "Edge on" else 0.235);
        self.roll = 0.0;
        self.zoom = 0.5 if self.mode == "Polar" else 1.0;
    } elif op == "pose"
        and isinstance(value, dict)
        and value.get("mode") in ["Orbit", "Polar", "Edge on"]
        and all([
            isinstance(value.get(k), float) or isinstance(value.get(k), int)
            for k in ["yaw", "pitch", "roll", "zoom"]
        ])
    {
        self.mode = str(value["mode"]);
        self.yaw = float(value["yaw"]);
        self.pitch = float(value["pitch"]);
        self.roll = float(value["roll"]);
        self.zoom = float(value["zoom"]);
    } elif op == "home" {
        self.mode = "Orbit";
        self.pitch = 0.235;
        self.zoom = 1.0;
        self.yaw = 0.0;
        self.roll = -0.18;
    }
}

impl Camera.parameters(dt: float) -> dict[str, float] {
    step = dt if self.playing else (1 / 60 if self.step else 0.0);
    self.step = False;
    if step > 0 {
        self.tick += 1;
    }
    self.phase += step;
    return {
        "dt": step,
        "yaw_x": math.cos(self.yaw),
        "yaw_y": math.sin(self.yaw),
        "pitch_x": math.cos(self.pitch),
        "pitch_y": math.sin(self.pitch),
        "zoom": self.zoom,
        "roll_x": math.cos(self.roll),
        "roll_y": math.sin(self.roll),
        "phase": self.phase * 0.17,
    };
}

impl run {
    view = Inspector(
        1280,
        720,
        "Perihelion   •   Drag to orbit    ↑ ↓ Zoom    Space Pause    R Reset",
    );
    gpu = view.gpu;
    try {
        build(gpu);
        camera = Camera();
        def state -> dict[str, any] {
            return camera.snapshot(view);
        }
        def command(op: str, value: any) {
            camera.command(op, value);
        }
        last = time.perf_counter();
        while gpu.poll() and not gpu.key(256) {
            now = time.perf_counter();
            if not view.poll(now - last, state, command) {
                break;
            }
            dt = min(now - last, 0.1);
            last = now;
            camera.update(gpu, dt);
            gpu.frame(camera.parameters(dt));
        }
        gpu.finish();
    } finally {
        view.close();
        gpu.close();
    }
}

impl Camera.snapshot(view: Inspector) -> dict[str, any] {
    notes = {
        "Orbit": "Integrates 1,000,003 particle orbits in place. Drag to orbit the "
            "camera. Use ↑ and ↓ to zoom.",
        "Photon ring": "A full-screen triangle shades the corona and lensed light.",
        "Accretion disk": "Projects the same particle buffer and adds the light from "
            "each grain.",
    };
    return {
        "name": "Perihelion",
        "world": "Perihelion",
        "items": [
            view.pipeline(task, "impl/main.shaders.impl.jac", notes[task.name])
            for task in view.gpu.passes
        ],
        "commands": ["select", "play", "step", "home", "frame", "camera", "pose"],
        "camera": {
            "mode": self.mode,
            "yaw": self.yaw,
            "pitch": self.pitch,
            "roll": self.roll,
            "zoom": self.zoom,
        },
        "cameras": ["Orbit", "Polar", "Edge on"],
        "layer": "Radiance",
        "layers": ["Radiance"],
        "tracks": [],
        "events": [],
        "tick": self.tick,
        "recorded": self.tick,
        "time": int(self.phase * 60),
        "length": max(1, self.tick),
        "mode": "Live" if self.playing else "Paused",
        "fps": 60,
        "target": "Accretion disk",
        "rules": "impl/main.impl.jac",
        "selection": self.selected,
    };
}
