impl start {
    try {
        t: any = await js_import(
            new(
                URL, "static/web.files/three/three.module.min.js", document.baseURI
            ).href,
            None,
        );
        r: any = await js_import(
            new(URL, "static/web.files/physics/rapier.mjs", document.baseURI).href, None
        );
        await r["init"]();
        basin = Basin(engine=r);
        basin.open();
        trip = Voyage(basin=basin);
        trip.record();
        helm = Helm(world=Harbor(trip=trip, api=t));
        helm.setup();
    } except Exception as e {
        box: any = document.createElement("div");
        box.id = "failure";
        box.textContent = f"Greywake could not start. This game requires WebGL 2 and "
            f"WebAssembly.\n"
            f"{e}";
        document.getElementById("root").append(box);
        console.error(e);
    }
}

impl Helm.setup {
    self.world.open();
    self.keys = new(Set);
    self.races();
    self.bell = document.createElement("audio");
    self.bell.src = new(
        URL, "static/web.files/sound/harbor.wav", document.baseURI
    ).href;
    self.link = GameView(
        browser=window,
        origin=new(URL, document.referrer).origin if document.referrer else "",
        describe=lambda -> any { return self.snapshot(); },
        command=lambda (msg: any) { self.handle(msg); },
    );
    self.link.listen();
    self.hud = document.createElement("div");
    self.hud.id = "course";
    document.getElementById("root").append(self.hud);
    for name in [
        "wheel",
        "pointerdown",
        "pointermove",
        "pointerup",
        "pointercancel",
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

impl Helm.event(e: any) {
    w = self.world;
    if e.type == "blur" {
        self.keys.clear();
        self.drag = None;
        return;
    }
    if e.target is not window
        and self.panel.contains(e.target)
        and (e.type not in ["keydown", "keyup"] or e.target.tagName == "INPUT")
    {
        return;
    }
    if e.type in ["keydown", "keyup"] {
        if e.type == "keyup" {
            self.keys.delete(e.code);
            return;
        }
        if e.repeat {
            return;
        }
        if self.fleet and e.code in ["Space", "KeyR"] {
            return;
        }
        if e.code == "Space" {
            self.play("Live" if self.mode == "Paused" else "Paused");
        } elif e.code == "KeyR" {
            self.seek(0);
        } elif e.code == "KeyF" {
            w.frame_item();
        } elif e.code in [
            "KeyW",
            "KeyS",
            "KeyA",
            "KeyD",
            "ArrowLeft",
            "ArrowRight",
            "ArrowUp",
            "ArrowDown",
        ]
        {
            if self.fleet or w.view == "Fly" {
                self.keys.add(e.code);
                return;
            }
            if self.mode != "Live" {
                self.play("Live");
            }
            self.keys.add(e.code);
        }
    } elif e.type == "wheel" {
        w.view = "Orbit";
        w.radius = Math.min(156, Math.max(2, w.radius * Math.exp(e.deltaY * 0.0013)));
    } elif e.type == "pointerdown" {
        e.target.setPointerCapture(e.pointerId);
        self.drag = {
            "x": e.clientX,
            "y": e.clientY,
            "a": w.azimuth,
            "p": w.pitch,
            "moved": False,
        };
    } elif self.drag and e.type == "pointermove" {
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
    } elif self.drag and e.type in ["pointerup", "pointercancel"] {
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
    if mode != "Live" or self.mode != "Live" {
        self.keys.clear();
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
    steer = int(self.keys.has("KeyD") or self.keys.has("ArrowRight"))
        - int(self.keys.has("KeyA") or self.keys.has("ArrowLeft"));
    motor = int(self.keys.has("KeyW") or self.keys.has("ArrowUp"))
        - int(self.keys.has("KeyS") or self.keys.has("ArrowDown"));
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

impl Helm.frame(now: float) {
    elapsed = now - self.last if self.last > 0 else 0.0;
    self.last = now;
    if not self.fleet and self.world.view == "Fly" and self.keys.size > 0 {
        speed = Math.min(elapsed, 75) * 0.016;
        ahead = int(self.keys.has("KeyW")) - int(self.keys.has("KeyS"));
        side = int(self.keys.has("KeyD")) - int(self.keys.has("KeyA"));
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
        self.hud.textContent = f"Docked  ·  {Math.round(p.tick * 100 / 60) / 100} s  "
            f"·  Space to sail again"
            if p.won
            else (
                f"{p.target()}  ·  {Math.round(p.speed * 3.6)} km/h  ·  WASD to steer"
                    if self.world.view == "Player"
                    else "Drag to orbit   ·   Scroll to zoom   ·   WASD to sail"
            );
        self.hud.hidden = self.link.host != "" and self.world.view != "Player";
        self.dirty = False;
    }
    window.requestAnimationFrame(lambda (stamp: float) { self.frame(stamp); });
}
