impl start {
    link = GameView(
        window, new(URL, document.referrer).origin if document.referrer else ""
    );
    try {
        t: any = await js_import(
            new(
                URL, "static/web.files/three/three.webgpu.min.js", document.baseURI
            ).href,
            None,
        );
        r: any = await js_import(
            new(URL, "static/web.files/physics/rapier.mjs", document.baseURI).href, None
        );
        await r.`init();
        basin = Basin(engine=r);
        basin.open();
        trip = Voyage(basin=basin);
        trip.record();
        controls = ActionMap(
            {
                "KeyW": "ahead",
                "ArrowUp": "ahead",
                "KeyS": "astern",
                "ArrowDown": "astern",
                "KeyA": "left",
                "ArrowLeft": "left",
                "KeyD": "right",
                "ArrowRight": "right",
                "KeyR": "reset",
                "KeyF": "frame",
                "Space": "pause",
            },
            buttons=[
                (6, "astern"),
                (7, "ahead"),
                (8, "reset"),
                (9, "pause"),
                (12, "ahead"),
                (13, "astern"),
                (14, "left"),
                (15, "right"),
            ],
            sticks=[(0, "left", "right"), (1, "ahead", "astern")],
        );
        helm = Helm(world=Harbor(trip=trip, api=t), link=link, controls=controls);
        await helm.world.open(lambda (message: str) { link.fail(message); });
        helm.setup();
    } except Exception as e {
        box: any = document.createElement("div");
        box.id = "failure";
        box.textContent = f"Greywake could not start. Use a WebGPU browser with "
            f"hardware acceleration and WebAssembly over HTTPS or localhost.\n"
            f"{e}";
        link.fail(box.textContent);
        document.getElementById("root").append(box);
        console.error(e);
    }
}

impl Helm.setup {
    self.races();
    self.wheel = <div id="helm" aria-label="Boat controls">
        <div id="steering">
            <button data-drive="left" aria-label="Steer left">←</button>
            <button data-drive="right" aria-label="Steer right">→</button>
        </div>
        <div id="throttle">
            <button data-drive="ahead" aria-label="Forward">↑</button>
            <button data-drive="astern" aria-label="Reverse">↓</button>
        </div>
        <div id="helm-tools">
            <button
                aria-label="Rewind"
                onClick={lambda { self.action("reset"); }}
            >↺</button>
            <button
                id="helm-play"
                onClick={lambda { self.action("pause"); }}
            >Play</button>
        </div>
    </div>;
    document.getElementById("root").append(self.wheel);
    if window.matchMedia("(pointer: coarse)").matches {
        self.input_mode("Arrows");
    }
    self.bell = document.createElement("audio");
    self.bell.src = new(
        URL, "static/web.files/sound/harbor.wav", document.baseURI
    ).href;
    self.link.listen(
        describe=lambda -> any { return self.snapshot(); },
        command=lambda (msg: any) { self.handle(msg); },
    );
    self.hud = document.createElement("div");
    self.hud.id = "course";
    document.getElementById("root").append(self.hud);
    for name in [
        "wheel",
        "pointerdown",
        "pointermove",
        "pointerup",
        "pointercancel",
        "lostpointercapture",
        "keydown",
        "keyup",
        "blur",
    ] {
        window.addEventListener(name, lambda (e: any) { self.event(e); });
    }
    window.addEventListener("resize", lambda { self.resize(); });
    self.resize();
    window.requestAnimationFrame(lambda (now: float) { self.frame(now); });
}

impl Helm.resize {
    if window.innerWidth > 0 and window.innerHeight > 0 {
        self.world.camera.aspect = window.innerWidth / window.innerHeight;
        self.world.camera.updateProjectionMatrix();
        self.world.renderer.setSize(window.innerWidth, window.innerHeight, False);
        self.dirty = True;
    }
}

impl Helm.input_mode(label: str) {
    self.prompt = label;
    document.getElementById("root").classList.toggle("handheld", label == "Arrows");
    self.dirty = True;
}

impl Helm.action(name: str) {
    if name == "frame" {
        self.world.frame_item();
    } elif not self.fleet {
        if name == "pause" {
            self.play("Live" if self.mode == "Paused" else "Paused");
        } elif name == "reset" {
            self.seek(0);
        } elif self.world.view != "Fly" and self.mode != "Live" {
            self.play("Live");
        }
    }
    self.dirty = True;
    self.link.publish();
}

impl Helm.event(e: any) {
    w = self.world;
    if e.type == "blur" {
        self.controls.clear();
        self.drag = None;
        return;
    }
    if e.type in ["keydown", "keyup"] {
        name = self.controls.key(e);
        if name {
            self.input_mode("WASD");
            self.action(name);
        }
        return;
    }
    if e.type == "pointerdown" and e.pointerType == "touch" {
        self.input_mode("Arrows");
    }
    if e.target is not window and self.panel.contains(e.target) {
        return;
    }
    if e.target is not window and self.wheel.contains(e.target) {
        if e.type != "wheel" and e.target.hasAttribute("data-drive") {
            if e.type == "pointerdown" {
                e.preventDefault();
                e.target.setPointerCapture(e.pointerId);
            }
            press = self.controls.pointer(e, e.target.dataset.drive);
            if press {
                self.action(press);
            }
        }
        return;
    }
    if e.type == "wheel" {
        w.view = "Orbit";
        w.radius = Math.min(156, Math.max(2, w.radius * Math.exp(e.deltaY * 0.0013)));
    } elif e.type == "pointerdown" and not self.drag {
        e.target.setPointerCapture(e.pointerId);
        self.drag = {
            "id": e.pointerId,
            "x": e.clientX,
            "y": e.clientY,
            "a": w.azimuth,
            "p": w.pitch,
            "moved": False,
        };
    } elif not self.drag or e.pointerId != self.drag["id"] {
        return;
    } elif e.type == "pointermove" {
        dx = e.clientX - self.drag["x"];
        dy = e.clientY - self.drag["y"];
        if Math.hypot(dx, dy) > 3 {
            self.drag["moved"] = True;
            if w.view != "Fly" {
                w.view = "Orbit";
            }
            w.azimuth = self.drag["a"] - dx * 0.007;
            w.pitch = Math.max(-0.04, Math.min(1.52, self.drag["p"] + dy * 0.006));
        }
    } elif e.type in ["pointerup", "pointercancel", "lostpointercapture"] {
        if not self.drag["moved"] and e.type == "pointerup" {
            w.select_at(
                2 * e.clientX / window.innerWidth - 1,
                1 - 2 * e.clientY / window.innerHeight,
            );
        }
        self.drag = None;
    } else {
        return;
    }
    self.dirty = True;
    if e.type != "pointermove" {
        self.link.publish();
    }
}

impl Helm.play(mode: str) {
    if mode != "Live" {
        self.controls.clear();
    }
    if mode != "Paused" and self.mode == "Paused" {
        self.samples = [];
        self.world.reset();
    }
    self.mode = mode;
    self.left = 0;
    if mode == "Sequence" {
        self.world.view = "Dolly";
    }
    if mode in ["Live", "Pilot"] {
        self.clear_rivals();
        if self.world.trip.won or mode == "Pilot" {
            self.world.trip.seek(0, self.past);
            self.world.ticks = 0;
        }
        self.world.trip.fork();
        self.past = self.past[:self.world.trip.tick];
        self.world.view = "Player";
        self.world.isolated = False;
        self.world.layers();
    }
    self.dirty = True;
}

impl Helm.pilot -> int {
    p = self.world.trip;
    point = p.route[p.lit];
    diff = Math.atan2(point.x - p.x, p.z - point.z) - p.yaw;
    turn = Math.atan2(Math.sin(diff), Math.cos(diff));
    return (1 if turn > 0.03 else (-1 if turn < -0.03 else 0))
        + (3 if Math.abs(turn) < 0.45 else 0);
}

impl Helm.chime {
    self.bell.currentTime = 0;
    self.bell.play().catch(
        lambda (error: any) {
            if error.name not in ["NotAllowedError", "AbortError"] {
                console.warn(error);
            }
        },
    );
}

impl Helm.controller -> int {
    steer = self.controls.axis("left", "right");
    motor = self.controls.axis("astern", "ahead");
    return steer + 3 * motor;
}

impl Helm.step {
    room = self.fleet;
    if room is not None {
        self.sail_together(room);
        return;
    }
    p = self.world.trip;
    if self.mode == "Sequence" {
        self.world.ticks = (self.world.ticks + 1) % 960;
        if self.world.ticks == 480 {
            self.chime();
        }
        return;
    }
    if self.mode == "Replay" {
        if p.tick >= len(self.past) {
            self.play("Paused");
            return;
        }
        packed = self.past[p.tick];
        for rival in self.rivals {
            if p.tick < len(rival.past) {
                rival.trip.input(rival.past[p.tick]);
                self.place(rival);
            }
        }
    } else {
        if p.tick >= 36000 {
            self.play("Paused");
            return;
        }
        packed = self.pilot() if self.mode == "Pilot" else self.controller();
        self.past.append(packed);
    }
    passed = p.lit;
    p.input(packed);
    if passed < p.lit {
        self.chime();
    }
    self.world.ticks = p.tick;
    if p.won {
        self.play("Paused");
    }
}

impl Helm.seek(tick: int) {
    self.play("Paused");
    self.world.trip.seek(tick, self.past);
    for rival in self.rivals {
        rival.trip.seek(tick, rival.past);
        self.place(rival);
    }
    self.world.ticks = self.world.trip.tick;
}

impl Helm.pad {
    if not self.gamepads or not document.hasFocus() {
        return;
    }
    api: any = window.navigator;
    if not getattr(api, "getGamepads", None) {
        self.gamepads = False;
        return;
    }
    pads: any = None;
    try {
        pads = api.getGamepads();
    } except Exception as error {
        if getattr(error, "name", "") != "SecurityError" {
            raise error;
        }
        self.gamepads = False;
        return;
    }
    if not self.controls.sampled and not any(pads) {
        return;
    }
    actions = self.controls.poll(pads);
    if actions {
        self.input_mode("Left stick");
        if "reset" in actions {
            self.action("reset");
        } elif "pause" in actions {
            self.action("pause");
        } else {
            self.action(actions[0]);
        }
    }
}

impl Helm.frame(now: float) {
    if self.world.lost {
        return;
    }
    self.pad();
    elapsed = now - self.last if self.last > 0 else 0.0;
    self.last = now;
    if not self.fleet and self.world.view == "Fly" and self.controls.active {
        speed = Math.min(elapsed, 75) * 0.016;
        ahead = self.controls.axis("astern", "ahead");
        side = self.controls.axis("left", "right");
        direction: any = self.world.camera.getWorldDirection(
            new(self.world.api.Vector3)
        );
        self.world.aim.addScaledVector(direction, speed * ahead);
        direction.cross(self.world.camera.up).normalize();
        self.world.aim.addScaledVector(direction, speed * side);
        self.dirty = True;
    }
    if self.mode != "Paused" {
        self.samples.append(elapsed);
        if len(self.samples) > 240 {
            self.samples.pop(0);
        }
        self.left += Math.min(250, elapsed) * 0.06;
        while self.left >= 1 and self.mode != "Paused" {
            self.left -= 1;
            self.step();
        }
        self.dirty = True;
    }
    if self.dirty {
        self.world.draw();
        p = self.world.trip;
        document.getElementById("helm-tools").hidden = self.fleet is not None;
        document.getElementById("helm-play").textContent = "Play"
            if self.mode == "Paused"
            else "Pause";
        self.hud.textContent = f"Docked  ·  {Math.round(p.tick * 100 / 60) / 100} s  "
            f"·  {self.prompt} to sail again"
            if p.won
            else (
                f"{p.target()}  ·  {Math.round(p.speed * 3.6)} km/h  ·  {self.prompt} "
                f"to steer"
                    if self.world.view == "Player"
                    else (
                        "Drag to orbit  ·  Arrows to sail"
                            if self.prompt == "Arrows"
                            else f"Drag to orbit   ·   Scroll to zoom   ·   "
                                f"{self.prompt} to sail"
                    )
            );
        self.hud.hidden = self.link.host != "" and self.world.view != "Player";
        self.dirty = False;
    }
    window.requestAnimationFrame(lambda (stamp: float) { self.frame(stamp); });
}
