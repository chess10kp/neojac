impl failure(link: GameView, error: any) {
    link.fail(str(error));
    document.getElementById(
        "root"
    ).textContent = f"Perihelion could not continue. {error}";
    console.error(error);
}

impl start {
    link = GameView(
        window, new(URL, document.referrer).origin if document.referrer else ""
    );
    root_el: any = document.getElementById("root");
    root_el.textContent = "Preparing 1,000,003 particles…";
    canvas: any = document.createElement("canvas");
    gpu = WebGPU(window, canvas);
    try {
        file = await starlight();
        response: any = await fetch(file.url());
        if not response.ok {
            raise RuntimeError(f"Scene download failed ({response.status})");
        }
        data: any = await response.arrayBuffer();
        await gpu.open(data);
        root_el.replaceChildren(canvas);
        sky = Observatory(gpu, Camera(), link);
        sky.launch();
    } except Exception as error {
        failure(link, error);
    }
}

impl Observatory.launch {
    details = notes();
    for task in self.gpu.plan.passes {
        item: any = task.inspection;
        item.file = "impl/disk.shaders.impl.jac";
        item.behavior = details[item.name];
        self.items.append(item);
    }
    self.link.listen(
        describe=lambda -> any { return self.snapshot(); },
        command=lambda (msg: any) { self.command(msg); },
    );
    for name in [
        "keydown",
        "keyup",
        "pointerdown",
        "pointermove",
        "pointerup",
        "pointercancel",
        "wheel",
        "blur",
    ] {
        window.addEventListener(name, lambda (e: any) { self.event(e); });
    }
    if window.parent is window {
        help: any = document.createElement("aside");
        help.textContent = "Drag to orbit    ·    Scroll to zoom    ·    Space to "
            "pause    ·    R to reset";
        document.getElementById("root").append(help);
    }
    window.requestAnimationFrame(lambda (now: float) { self.frame(now); });
}

impl Observatory.event(e: any) {
    if e.type == "blur" {
        self.dragging = False;
        self.keys.clear();
    } elif e.type == "keydown" or e.type == "keyup" {
        codes = {
            "KeyW": 87,
            "KeyS": 83,
            "KeyD": 68,
            "KeyA": 65,
            "KeyE": 69,
            "KeyQ": 81,
            "ArrowUp": 265,
            "ArrowDown": 264,
            "KeyR": 82,
        };
        if e.code == "Space" {
            e.preventDefault();
            if e.type == "keydown" and not e.repeat {
                self.camera.playing = not self.camera.playing;
                self.dirty = True;
            }
            return;
        }
        if e.code not in codes {
            return;
        }
        e.preventDefault();
        key = codes[e.code];
        if e.type == "keydown" {
            self.keys.add(key);
        } else {
            self.keys.discard(key);
        }
    } elif e.type == "wheel" {
        self.camera.zoom *= Math.exp(-0.001 * e.deltaY);
    } else {
        if e.type == "pointerdown" {
            self.gpu.canvas.setPointerCapture(e.pointerId);
            self.dragging = True;
        } elif e.type != "pointermove" {
            self.dragging = False;
        } elif not self.dragging {
            return;
        }
        self.x = e.clientX / window.innerWidth;
        self.y = e.clientY / window.innerHeight;
    }
    self.dirty = True;
}

impl Observatory.frame(now: float) {
    try {
        if self.gpu.error {
            raise RuntimeError(self.gpu.error);
        }
        elapsed = now - self.last if self.last else 0.0;
        self.last = now;
        dt = Math.min(elapsed / 1000, 0.1);
        eye = self.camera;
        if self.dirty or eye.playing or eye.step or self.keys {
            eye.update(self.keys, self.dragging, self.x, self.y, dt);
            self.gpu.frame(eye.parameters(dt));
            if elapsed and eye.playing {
                self.times.append(elapsed);
                if len(self.times) > 240 {
                    self.times.pop(0);
                }
            }
            self.dirty = False;
        }
        window.requestAnimationFrame(lambda (stamp: float) { self.frame(stamp); });
    } except Exception as error {
        self.gpu.close();
        failure(self.link, error);
    }
}

impl Observatory.command(msg: any) {
    value: any = getattr(msg, "value", None);
    if msg.op == "capture" {
        self.gpu.frame(self.camera.parameters(0.0));
        self.shot = self.gpu.canvas.toDataURL("image/png");
        return;
    }
    if msg.op == "pose" and value {
        value = {k: value[k] for k in ["mode", "pitch", "yaw", "roll", "zoom"]};
    }
    self.camera.command(msg.op, value);
    self.dirty = True;
}

impl Observatory.snapshot -> any {
    state = self.camera.snapshot(self.items);
    state["commands"].append("capture");
    state["capture"] = self.shot;
    self.shot = "";
    stats = self.gpu.stats();
    times = sorted(self.times);
    stats["samples"] = len(times);
    stats["p95"] = times[(len(times) * 95 - 1) // 100] if times else 0.0;
    stats["history"] = self.times;
    state["stats"] = stats;
    return state;
}
