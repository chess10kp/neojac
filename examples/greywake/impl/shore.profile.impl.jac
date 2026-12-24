impl Harbor.reset {
    self.epoch += 1;
    self.samples = [];
}

impl Harbor.measure {
    epoch = self.epoch;
    self.pending = True;
    single = self.frames == 1;
    self.frames = 0;
    timing: any = self.renderer.resolveTimestampsAsync(self.api.TimestampQuery.RENDER);
    timing.then(
        lambda (elapsed: float) {
            self.pending = False;
            if epoch == self.epoch and single and elapsed > 0 {
                self.samples.append(elapsed);
                if len(self.samples) > 240 {
                    self.samples.pop(0);
                }
            }
        },
        lambda (error: any) {
            self.pending = False;
            console.error(error);
        },
    );
}

impl Harbor.render {
    self.renderer.info.reset();
    self.renderer.render(self.scene, self.camera);
    if self.renderer.backend.trackTimestamp {
        self.frames += 1;
        if not self.pending {
            self.measure();
        }
    }
}

impl Harbor.profile -> any {
    if not self.renderer.backend.trackTimestamp {
        return None;
    }
    values = sorted(self.samples);
    return {
        "samples": len(values),
        "p95": values[int(Math.ceil(len(values) * 0.95)) - 1] if values else 0,
    };
}
