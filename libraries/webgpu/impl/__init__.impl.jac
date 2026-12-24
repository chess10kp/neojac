impl ViewHistory.reset {
    self.sample = 0;
    self.previous.clear();
}

impl ViewHistory.advance(values: dict[str, float]) {
    pose: dict[str, float] = {
        key: values[key]
        for key in ["eye_x", "eye_y", "eye_z", "fx", "fy"]
    };
    pose["yaw"] = self.browser.Math.atan2(values["sy"], values["cy"]);
    pose["pitch"] = self.browser.Math.atan2(values["sp"], values["cp"]);
    old = self.previous or pose;
    for (name, value) in old.items() {
        values["old_" + name] = value;
    }
    point: any = self.pattern[self.sample % self.pattern.length];
    values["jitter_x"] = point[0];
    values["jitter_y"] = point[1];
    values["retention"] = self.pattern[min(self.sample, self.pattern.length - 1)][2];
    self.previous = pose;
    self.sample += 1;
}

impl WebGPU.open(data: any) {
    if self.plan is not None {
        raise RuntimeError("Create a new player for each frame plan");
    }
    try {
        await self.prepare(data);
    } except Exception as error {
        self.close();
        raise error;
    } finally {
        self.chunks = [];
    }
}

impl WebGPU.seek_tiles(tick: int) {
    for page in self.pages {
        if page.start <= tick < page.stop {
            continue;
        }
        lo = 0;
        hi = page.keys.length;
        while lo + 1 < hi {
            index = (lo + hi) // 2;
            if page.keys[index][0] <= tick {
                lo = index;
            } else {
                hi = index;
            }
        }
        self.tile(
            page.slot,
            page.x,
            page.y,
            page.width,
            page.height,
            page.keys[lo][1],
            page.level,
            page.plane,
        );
        page.start = page.keys[lo][0];
        page.stop = page.keys[hi][0] if hi < page.keys.length else self.length;
    }
}

impl WebGPU.sample(position: float) -> tuple[dict[str, float], set[str]] {
    if not self.browser["Number"].isFinite(position)
        or not 0.0 <= position <= self.length - 1
    {
        raise ValueError(f"Keyframe {position} is outside the sequence");
    }
    clip: any = self.plan.sequence;
    tick = int(position + 0.5);
    self.seek_tiles(tick);
    offset = tick * self.stride;
    weight = abs(position - tick);
    next_row = self.stride if position > tick else -self.stride;
    values: dict[str, float] = {};
    for (k, channel) in enumerate(clip.channels) {
        v: float = self.samples[offset];
        if weight and clip.linear[k] {
            v += (self.samples[offset + next_row] - v) * weight;
        }
        values[channel] = v;
        offset += 1;
    }
    for span in clip.spans {
        data: any = self.samples.subarray(offset, offset + span.count);
        if weight and span.linear {
            for j in range(span.count) {
                self.blended[j] = data[j]
                    + (self.samples[offset + next_row + j] - data[j]) * weight;
            }
            data = self.blended.subarray(0, span.count);
        }
        self.patch(span.slot, span.first, data);
        offset += span.count;
    }
    return (values, {str(label) for label in clip.hidden[tick]});
}

impl WebGPU.requirements -> dict[str, int] {
    dimension = 1;
    layers = 1;
    storage = 0;
    groups = 0;
    for texture in self.plan.textures {
        dimension = max(dimension, max(texture.width, texture.height));
        layers = max(layers, texture.planes);
    }
    for target in self.plan.targets {
        dimension = max(dimension, max(target.width, target.height));
        layers = max(layers, target.layers);
    }
    for stream in self.plan.buffers {
        storage = max(storage, self.plan.sizes[stream.data]);
    }
    for task in self.plan.passes {
        groups = max(groups, task.groups);
        if getattr(task, "bounds", None) is not None {
            storage = max(storage, self.plan.sizes[task.bounds]);
            storage = max(storage, self.plan.sizes[task.draws]);
            storage = max(storage, self.plan.sizes[self.plan.indices]);
        }
    }
    required: dict[str, int] = {
        "maxTextureDimension2D": dimension,
        "maxTextureArrayLayers": layers,
        "maxStorageBufferBindingSize": storage,
        "maxBufferSize": max(storage, self.plan.sizes[self.plan.indices]),
        "maxComputeWorkgroupsPerDimension": groups,
    };
    for (key, size) in required.items() {
        limit: int = getattr(self.adapter.limits, key);
        if size > limit {
            self.unsupported = True;
            raise RuntimeError(
                f"WebGPU scene requires {key} of {size}. The browser adapter supports "
                f"{limit}. Reduce the scene requirements or choose another adapter.",
            );
        }
    }
    return required;
}

impl WebGPU.unpack(data: any) -> any {
    reader: any = self.browser.Reflect.construct(self.browser["DataView"], [data]);
    if reader.byteLength < 12 or reader.getUint32(0) != 0x4e4a5742 {
        raise ValueError("Expected an NJWB frame plan");
    }
    length: int = reader.getUint32(4, True);
    total: int = reader.getUint32(8, True);
    if not length or length > total or length % 4 or total % 4 {
        raise ValueError("Invalid frame plan length");
    }
    if not self.browser["Number"].isSafeInteger(self.max_plan_bytes)
        or total > self.max_plan_bytes
    {
        raise ValueError(
            f"Frame plan needs {total} decoded bytes, limit is {self.max_plan_bytes}"
        );
    }
    if not getattr(self.browser, "DecompressionStream", None) {
        self.unsupported = True;
        raise RuntimeError("Update your browser to read compressed WebGPU scenes.");
    }
    source: any = self.browser.Reflect.construct(
        self.browser["Response"],
        [self.browser.Reflect.construct(self.browser["Uint8Array"], [data, 12])],
    );
    inflater: any = self.browser.Reflect.construct(
        self.browser["DecompressionStream"], ["deflate"]
    );
    stream: any = source.body.pipeThrough(inflater).getReader();
    raw: any = self.browser.Reflect.construct(self.browser["Uint8Array"], [total]);
    cursor = 0;
    try {
        while True {
            block: any = await stream.read();
            if block.done {
                break;
            }
            if block.value.byteLength > total - cursor {
                await stream.cancel();
                raise ValueError("Frame plan exceeds its decoded length");
            }
            raw.set(block.value, cursor);
            cursor += block.value.byteLength;
        }
    } finally {
        stream.releaseLock();
    }
    if cursor != total {
        raise ValueError("Truncated frame plan");
    }
    decoder: any = self.browser.Reflect.construct(
        self.browser["TextDecoder"], ["utf-8", {"fatal": True}]
    );
    self.plan = self.browser.JSON.parse(decoder.decode(raw.subarray(0, length)));
    return raw.subarray(length);
}

impl WebGPU.prepare(data: any) {
    api: any = getattr(self.browser.navigator, "gpu", None);
    if not api {
        self.unsupported = True;
        raise RuntimeError(
            "WebGPU requires a supported browser on HTTPS or localhost."
        );
    }
    self.adapter = await api.requestAdapter();
    if not self.adapter {
        self.unsupported = True;
        raise RuntimeError(
            "No WebGPU adapter. Enable hardware acceleration and restart the browser."
        );
    }
    payload: any = await self.unpack(data);
    offset = 0;
    for size in self.plan.sizes {
        if not self.browser["Number"].isSafeInteger(size)
            or size < 0
            or size % 4
            or offset + size > payload.byteLength
        {
            raise ValueError("Invalid frame payload length");
        }
        self.chunks.append(payload.subarray(offset, offset + size));
        offset += size;
    }
    if offset != payload.byteLength {
        raise ValueError("Unexpected bytes after the frame plan");
    }
    clip: any = self.plan.sequence;
    self.length = clip.hidden.length;
    self.stride = clip.channels.length;
    if clip.linear.length != self.stride {
        raise ValueError("Keyframe interpolation does not match the channels");
    }
    scratch = 0;
    for span in clip.spans {
        if not self.browser["Number"].isSafeInteger(span.count) or span.count <= 0 {
            raise ValueError("Invalid keyframe storage length");
        }
        self.stride += span.count;
        if span.linear {
            scratch = max(scratch, span.count);
        }
    }
    data_chunk: any = self.chunks[clip.data];
    if data_chunk.byteLength != self.length * self.stride * 4 {
        raise ValueError("Keyframes do not match the sequence dimensions");
    }
    self.samples = self.browser.Reflect.construct(
        self.browser["Float32Array"], [data_chunk.slice().buffer]
    );
    self.blended = self.browser.Reflect.construct(
        self.browser["Float32Array"], [scratch]
    );
    timed: bool = self.adapter.features.has("timestamp-query");
    self.device = await self.adapter.requestDevice({
        "requiredLimits": self.requirements(),
        "requiredFeatures": ["timestamp-query"] if timed else [],
    });
    self.device.lost.then(
        lambda (event: any) {
            if event.reason != "destroyed" {
                self.error = f"WebGPU device lost. Reopen the game. {event.message}";
            }
        },
    );
    self.device.addEventListener(
        "uncapturederror", lambda (event: any) { self.error = event.error.message; }
    );
    self.context = self.canvas.getContext("webgpu");
    error: any = None;
    self.device.pushErrorScope("validation");
    try {
        self.context.configure({
            "device": self.device,
            "format": "rgba8unorm",
            "usage": self.browser.GPUTextureUsage.RENDER_ATTACHMENT
                | self.browser.GPUTextureUsage.COPY_SRC,
        });
        for stream in self.plan.buffers {
            self.resources[stream.slot] = self.buffer(
                stream.data,
                self.browser.GPUBufferUsage.STORAGE
                    | self.browser.GPUBufferUsage.COPY_SRC,
            );
        }
        if self.plan.sizes[self.plan.indices] {
            usage: int = self.browser.GPUBufferUsage.INDEX;
            if any([task.indirect >= 0 for task in self.plan.passes]) {
                usage = usage | self.browser.GPUBufferUsage.STORAGE;
            }
            self.index = self.buffer(self.plan.indices, usage);
        }
        self.images();
        depths: dict[str, any] = {};
        for spec in self.plan.targets {
            self.target(spec, depths);
        }
        await self.compile();
        if timed {
            count = 2 * (self.plan.passes.length + len(self.consumers));
            for start in range(0, count, QUERY_LIMIT) {
                self.timestamps.append(
                    self.device.createQuerySet({
                        "type": "timestamp",
                        "count": min(count - start, QUERY_LIMIT),
                    }),
                );
            }
            self.resolve = self.allocate_buffer({
                "size": count * 8,
                "usage": self.browser.GPUBufferUsage.QUERY_RESOLVE
                    | self.browser.GPUBufferUsage.COPY_SRC,
            });
            self.reader = self.allocate_buffer({
                "size": count * 8,
                "usage": self.browser.GPUBufferUsage.MAP_READ
                    | self.browser.GPUBufferUsage.COPY_DST,
            });
        }
    } finally {
        error = await self.device.popErrorScope();
    }
    if error {
        raise ValueError(error.message);
    }
}
