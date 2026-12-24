impl Camera.update(keys: set[int], drag: bool, x: float, y: float, elapsed: float) {
    if (32 in keys) and not self.space {
        self.playing = not self.playing;
    }
    self.space = (32 in keys);
    if drag and self.dragging {
        self.yaw += (x - self.last_x) * 4;
        self.pitch += (self.last_y - y) * 2;
    }
    self.dragging = drag;
    self.last_x = x;
    self.last_y = y;
    self.pitch += elapsed * (int((87 in keys)) - int((83 in keys)));
    self.yaw += elapsed * (int((68 in keys)) - int((65 in keys)));
    self.roll += elapsed * (int((69 in keys)) - int((81 in keys)));
    self.zoom += elapsed * (int((265 in keys)) - int((264 in keys)));
    self.pitch = min(1.55, max(0.025, self.pitch));
    self.zoom = min(2.6, max(0.44, self.zoom));
    if (82 in keys) {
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

impl notes -> dict[str, str] {
    return {
        "Orbit": "Integrates 1,000,003 particle orbits in place. Drag to orbit the "
            "camera. Use ↑ and ↓ to zoom.",
        "Photon ring": "A full-screen triangle shades the corona and lensed light.",
        "Accretion disk": "Projects the same particle buffer and adds the light from "
            "each grain.",
    };
}

impl Camera.snapshot(items: list[any]) -> dict[str, any] {
    return {
        "name": "Perihelion",
        "world": "Perihelion",
        "items": items,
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
        "rules": "impl/camera.impl.jac",
        "selection": self.selected,
    };
}
