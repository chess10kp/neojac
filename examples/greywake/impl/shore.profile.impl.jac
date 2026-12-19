impl Harbor.reset {
    gl: any = self.renderer.getContext();
    for query in self.pending {
        gl.deleteQuery(query);
    }
    self.pending = [];
    self.samples = [];
}

impl Harbor.flush {
    if not self.timer or not self.pending {
        return;
    }
    gl: any = self.renderer.getContext();
    if gl.getParameter(self.timer.GPU_DISJOINT_EXT) {
        self.reset();
        return;
    }
    while self.pending
        and gl.getQueryParameter(self.pending[0], gl.QUERY_RESULT_AVAILABLE)
    {
        query: any = self.pending.pop(0);
        elapsed: float = gl.getQueryParameter(query, gl.QUERY_RESULT) / 1000000;
        gl.deleteQuery(query);
        if elapsed > 0 {
            self.samples.append(elapsed);
            if len(self.samples) > 240 {
                self.samples.pop(0);
            }
        }
    }
}

impl Harbor.render {
    self.flush();
    if not self.timer or len(self.pending) >= 8 {
        self.renderer.render(self.scene, self.camera);
        return;
    }
    gl: any = self.renderer.getContext();
    query: any = gl.createQuery();
    if not query {
        self.renderer.render(self.scene, self.camera);
        return;
    }
    gl.beginQuery(self.timer.TIME_ELAPSED_EXT, query);
    try {
        self.renderer.render(self.scene, self.camera);
    } finally {
        gl.endQuery(self.timer.TIME_ELAPSED_EXT);
        self.pending.append(query);
    }
}

impl Harbor.profile -> any {
    self.flush();
    if not self.timer {
        return None;
    }
    values = sorted(self.samples);
    return {
        "samples": len(values),
        "p95": values[int(Math.ceil(len(values) * 0.95)) - 1] if values else 0,
    };
}
