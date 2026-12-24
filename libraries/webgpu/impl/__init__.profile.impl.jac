impl WebGPU.batch_counts(view: str) -> list[int] {
    if not self.submitted {
        raise ValueError("no completed frame");
    }
    for (k, task) in enumerate(self.plan.passes) {
        if task.name != view or k not in self.indirect {
            continue;
        }
        source: any = self.indirect[k];
        usage: any = self.browser.GPUBufferUsage;
        buffer: any = self.device.createBuffer({
            "size": source.size,
            "usage": usage.COPY_DST | usage.MAP_READ,
        });
        try {
            encoder: any = self.device.createCommandEncoder();
            encoder.copyBufferToBuffer(source, 0, buffer, 0, source.size);
            self.device.queue.submit([encoder.finish()]);
            await buffer.mapAsync(self.browser.GPUMapMode.READ);
            words: any = self.browser.Reflect.construct(
                self.browser["Uint32Array"], [buffer.getMappedRange()]
            );
            return [
                int(words[i]) * int(words[i + 1])
                for i in range(0, words.length, 5)
            ];
        } finally {
            buffer.destroy();
        }
    }
    raise ValueError(f"expected a visibility pass, found {view}");
}

impl WebGPU.reset_timings {
    self.durations = [];
    self.timings = [];
}

impl WebGPU.stamp(labels: list[str], name: str) -> dict[str, any] {
    start = len(labels) * 2;
    pos = start % QUERY_LIMIT;
    labels.append(name);
    return {
        "querySet": self.timestamps[start // QUERY_LIMIT],
        "beginningOfPassWriteIndex": pos,
        "endOfPassWriteIndex": pos + 1,
    };
}

impl WebGPU.measure(labels: list[str]) {
    series = self.durations;
    self.busy = True;
    mapped: any = self.reader.mapAsync(self.browser.GPUMapMode.READ);
    mapped.then(
        lambda {
            try {
                if series is not self.durations {
                    return;
                }
                data: any = self.browser.Reflect.construct(
                    self.browser["Uint32Array"], [self.reader.getMappedRange()]
                );
                total = 0.0;
                times: list[any] = [];
                for (i, name) in enumerate(labels) {
                    n = 4 * i;
                    ms = (
                        (data[n + 3] - data[n + 1]) * 4294967296.0
                        + data[n + 2]
                        - data[n]
                    )
                        / 1000000;
                    if ms < 0 {
                        return;
                    }
                    total += ms;
                    times.append({"name": name, "ms": ms});
                }
                self.timings = times;
                self.durations.append(total);
                if len(self.durations) > 240 {
                    self.durations.pop(0);
                }
            } finally {
                self.reader.unmap();
                self.busy = False;
            }
        },
        lambda (err: any) {
            self.error = str(err);
            self.busy = False;
        },
    );
}

impl renderer_info(adapter: any, device: any) -> dict[str, any] {
    info: any = adapter.info;
    limits: dict[str, list[int]] = {};
    for name in [
        "maxTextureDimension2D",
        "maxTextureArrayLayers",
        "maxStorageBufferBindingSize",
        "maxBufferSize",
        "maxComputeWorkgroupsPerDimension",
    ] {
        limits[name] = [getattr(device.limits, name), getattr(adapter.limits, name)];
    }
    return {
        "api": "WebGPU",
        "adapter": info.description
            or " ".join([info.vendor, info.architecture]).strip()
            or "Browser adapter",
        "fallback": getattr(info, "isFallbackAdapter", None),
        "limits": limits,
    };
}

impl WebGPU.stats -> dict[str, any] {
    renderer = renderer_info(self.adapter, self.device);
    renderer["memory"] = {"buffers": self.buffer_bytes, "textures": self.texture_bytes};
    renderer["passes"] = self.timings;
    renderer["reused"] = sorted(self.reused);
    renderer["preparation"] = self.preparation;
    times = sorted(self.durations);
    return {
        "triangles": self.triangles,
        "geometry": len(self.resources),
        "draws": self.draws,
        "resolution": [self.canvas.width, self.canvas.height],
        "gpu": {
            "samples": len(times),
            "p95": times[(len(times) * 95 - 1) // 100] if times else 0.0,
        }
            if self.timestamps
            else None,
        "renderer": renderer,
    };
}
