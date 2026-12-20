impl stop(link: GameView, error: any) {
    link.fail(str(error));
    document.getElementById(
        "root"
    ).textContent = f"Beacon Sound could not play. {error}";
    console.error(error);
}

impl start {
    link = GameView(
        window, new(URL, document.referrer).origin if document.referrer else ""
    );
    stage: any = document.getElementById("root");
    canvas: any = document.createElement("canvas");
    gpu = WebGPU(window, canvas);
    try {
        stage.textContent = "Preparing the Beacon Sound tour…";
        file = await crossing();
        response: any = await fetch(file.url());
        if not response.ok {
            raise RuntimeError(f"Scene download failed ({response.status})");
        }
        data: any = await response.arrayBuffer();
        stage.textContent = "Preparing WebGPU pipelines…";
        await gpu.open(data);
        show = Screening(gpu, link, ViewHistory(window, gpu.plan.metadata.pattern));
        stage.replaceChildren(canvas);
        show.launch();
    } except Exception as error {
        gpu.close();
        stop(link, error);
    }
}

impl Screening.launch {
    meta: any = self.player.plan.metadata;
    for task in self.player.plan.passes {
        item: any = task.inspection;
        item.behavior = meta.notes[task.name];
        item.file = meta.sources[task.name];
        self.items.append(item);
    }
    for asset in meta.assets {
        self.items.append(asset);
    }
    self.link.listen(
        describe=lambda -> any { return self.snapshot(); },
        command=lambda (msg: any) { self.command(msg); },
    );
    window.addEventListener("keydown", lambda (e: any) { self.key(e); });
    if window.parent is window {
        self.controls();
    }
    window.requestAnimationFrame(lambda (now: float) { self.frame(now); });
}

impl Screening.controls {
    panel: any = document.createElement("div");
    panel.id = "transport";
    button: any = document.createElement("button");
    button.onclick = lambda {
        self.play("Live" if self.mode == "Paused" else "Paused");
    };
    title: any = document.createElement("strong");
    title.textContent = "Beacon Sound";
    slider: any = document.createElement("input");
    slider.type = "range";
    slider.min = "0";
    slider.max = str(self.player.length - 1);
    slider.setAttribute("aria-label", "Tour frame");
    slider.oninput = lambda { self.seek(int(slider.value)); };
    panel.append(button, title, slider, document.createElement("span"));
    document.getElementById("root").append(panel);
    self.panel = panel;
}

impl Screening.key(event: any) {
    if event.target.tagName in ["INPUT", "BUTTON"] {
        return;
    }
    if event.code == "Space" {
        if not event.repeat {
            self.play("Live" if self.mode == "Paused" else "Paused");
        }
    } elif event.code in ["ArrowLeft", "ArrowRight"] {
        self.seek(self.tick + (1 if event.code == "ArrowRight" else -1));
    } elif event.code == "Home" {
        self.seek(0);
    } else {
        return;
    }
    event.preventDefault();
}

impl Screening.play(mode: str) {
    if mode in ["Paused", "Live", "Sequence", "Replay"] {
        if mode == "Replay"
            or (mode != "Paused" and self.tick == self.player.length - 1)
        {
            self.tick = 0;
            self.completions = [];
            self.history = [];
            self.player.reset_timings();
        }
        self.mode = mode;
        self.clock = SequenceClock(self.tick);
        self.temporal.reset();
        self.submitted = 0.0;
    }
}

impl Screening.seek(tick: int) {
    self.play("Paused");
    self.tick = min(self.player.length - 1, max(0, tick));
}

impl Screening.capture(tick: int) -> str {
    (values, hidden) = self.player.sample(tick);
    self.temporal.reset();
    for j in range(self.player.plan.metadata.still_samples) {
        self.temporal.advance(values);
        self.player.frame(values, hidden, reset_history=j == 0);
    }
    self.position = float(tick);
    self.temporal.reset();
    return self.player.canvas.toDataURL("image/png");
}

impl Screening.draw(position: float, measure: bool = False) {
    start: float = window.performance.now();
    series = self.completions;
    (values, hidden) = self.player.sample(position);
    if not measure or position <= self.position {
        self.temporal.reset();
    }
    for (sine, cosine) in [("sy", "cy"), ("sp", "cp"), ("sa", "ca")] {
        length = window.Math.hypot(values[sine], values[cosine]);
        values[sine] /= length;
        values[cosine] /= length;
    }
    self.temporal.advance(values);
    self.player.frame(values, hidden, reset_history=self.temporal.sample == 1);
    self.position = position;
    self.pending += 1;
    def complete {
        self.pending -= 1;
        if measure and series is self.completions {
            series.append(window.performance.now() - start);
            if len(series) > 240 {
                series.pop(0);
            }
        }
    }
    self.player.device.queue.onSubmittedWorkDone().then(complete);
}

impl Screening.frame(now: float) {
    try {
        if self.player.error {
            raise RuntimeError(self.player.error);
        }
        hz: int = self.player.plan.metadata.fps;
        playing = self.mode != "Paused";
        if self.pending < 2 {
            position = min(float(self.player.length - 1), self.clock.position(now, hz))
                if playing
                else float(self.tick);
            if position != self.position {
                self.draw(position, measure=playing);
                self.tick = int(position + 0.5);
                if self.submitted and playing {
                    self.history.append(now - self.submitted);
                    if len(self.history) > 240 {
                        self.history.pop(0);
                    }
                }
                self.submitted = now;
            }
            if playing and position >= self.player.length - 1 {
                self.play("Paused");
            }
        }
        if self.panel {
            self.panel.children[0].textContent = (
                "Replay" if self.tick == self.player.length - 1 else "Play"
            )
                if self.mode == "Paused"
                else "Pause";
            self.panel.children[2].value = str(self.tick);
            self.panel.children[3].textContent = f"{round(self.tick / hz, 1)} / "
                f"{(self.player.length - 1) // hz} s";
        }
        window.requestAnimationFrame(lambda (stamp: float) { self.frame(stamp); });
    } except Exception as error {
        self.player.close();
        stop(self.link, error);
    }
}

impl Screening.command(msg: any) {
    value: any = getattr(msg, "value", None);
    if msg.op == "select" and any([it.id == value for it in self.items]) {
        self.selection = str(value);
    } elif msg.op == "play" {
        self.play(str(value));
    } elif msg.op in ["time", "seek"] {
        self.seek(int(value));
    } elif msg.op == "home" {
        self.seek(0);
    } elif msg.op == "pose"
        and value
        and window.Number.isSafeInteger(getattr(value, "tick", None))
    {
        self.seek(int(value.tick));
    } elif msg.op == "capture" {
        self.still = self.capture(self.tick);
    } elif msg.op == "compare" and value {
        canvas: any = self.player.canvas;
        camera: any = getattr(value, "camera", None);
        size: any = getattr(value, "size", None);
        if window.Number.isSafeInteger(getattr(value, "tick", None))
            and 0 <= value.tick < self.player.length
            and getattr(value, "time", None) == value.tick
            and camera
            and getattr(camera, "mode", None) == "Dolly"
            and getattr(camera, "tick", None) == value.tick
            and getattr(value, "layer", None) == "Lit"
            and not getattr(value, "isolated", False)
            and window.Array.isArray(size)
            and size.length == 2
            and size[0] == canvas.width
            and size[1] == canvas.height
        {
            self.matched = {
                "capture": self.capture(int(value.tick)),
                "triangles": self.player.triangles,
                "target": "Beacon Sound",
            };
            if self.tick != value.tick {
                self.draw(float(self.tick));
            }
        }
    }
}

impl Screening.snapshot -> any {
    meta: any = self.player.plan.metadata;
    for item in self.items {
        if item.id in ["Mooring", "Buoy"] {
            item.motion = meta.mooring[max(0, int(self.position + 0.5))];
        }
    }
    stats = self.player.stats();
    times = sorted(self.history);
    finished = sorted(self.completions);
    stats["completion"] = {
        "samples": len(finished),
        "p95": finished[(len(finished) * 95 - 1) // 100] if finished else 0.0,
    };
    stats["history"] = self.history;
    stats["samples"] = len(times);
    stats["p95"] = times[(len(times) * 95 - 1) // 100] if times else 0.0;
    result: dict[str, any] = {
        "name": "Greywake",
        "world": "Beacon Sound tour",
        "items": self.items,
        "commands": [
            "select",
            "play",
            "compare",
            "time",
            "seek",
            "pose",
            "home",
            "capture",
        ],
        "selection": self.selection,
        "mode": self.mode,
        "layers": ["Lit"],
        "layer": "Lit",
        "cameras": ["Dolly"],
        "camera": {"mode": "Dolly", "tick": self.tick},
        "tracks": meta.tracks,
        "tick": self.tick,
        "recorded": self.player.length - 1,
        "time": self.tick,
        "length": self.player.length - 1,
        "fps": meta.fps,
        "events": [],
        "stats": stats,
        "capture": self.still,
        "matched": self.matched,
        "rules": "impl/beacon.tour.impl.jac",
        "target": "Beacon Sound",
    };
    self.still = "";
    self.matched = None;
    return result;
}
