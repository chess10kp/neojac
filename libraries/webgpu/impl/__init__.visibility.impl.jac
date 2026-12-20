impl WebGPU.visibility_shader -> any {
    module: any = self.device.createShaderModule({
        "label": "Compact visible indices",
        "code": """
struct Draw {
    count: u32,
    instances: u32,
    first: u32,
    base: i32,
    instance: u32,
}
@group(0) @binding(0) var<storage, read> ranges: array<vec2u>;
@group(0) @binding(1) var<storage, read> candidates: array<Draw>;
@group(0) @binding(2) var<storage, read> source: array<u32>;
@group(0) @binding(3) var<storage, read_write> indices: array<u32>;
@group(0) @binding(4) var<storage, read_write> draws: array<Draw>;
var<workgroup> offsets: array<u32, 32>;

@compute @workgroup_size(256)
fn pack(@builtin(workgroup_id) group: vec3u,
        @builtin(num_workgroups) grid: vec3u,
        @builtin(local_invocation_index) lane: u32) {
    let block = group.y * grid.x + group.x;
    if (block >= arrayLength(&ranges)) { return; }
    let bounds = ranges[block];
    let size = bounds.y - bounds.x;
    if (lane < size) {
        let draw = candidates[bounds.x + lane];
        offsets[lane] = select(0u, draw.count, draw.instances != 0u);
    }
    workgroupBarrier();
    let first = candidates[bounds.x].first - candidates[0].first;
    if (lane == 0u) {
        var cursor = first;
        for (var j = 0u; j < size; j++) {
            let count = offsets[j];
            offsets[j] = cursor;
            cursor += count;
        }
        draws[block] = Draw(cursor - first, 1u, first, 0, 0u);
    }
    workgroupBarrier();
    let row = lane / 8u;
    if (row < size) {
        let draw = candidates[bounds.x + row];
        if (draw.instances != 0u) {
            let dst = offsets[row];
            for (var i = lane % 8u; i < draw.count; i += 8u) {
                indices[dst + i] = source[draw.first + i];
            }
        }
    }
}
""",
    });
    return self.device.createComputePipelineAsync({
        "layout": "auto",
        "label": "Compact visible indices",
        "compute": {"module": module, "entryPoint": "pack"},
    });
}

impl WebGPU.plan_visibility {
    views: dict[int, list[str]] = {};
    first: dict[int, any] = {};
    for task in self.plan.passes {
        view: int = task.indirect;
        if view < 0 {
            continue;
        }
        if view not in views {
            views[view] = [];
            first[view] = task;
        }
        if task.target not in views[view] {
            views[view].append(task.target);
            if task.target not in self.consumers {
                self.consumers[task.target] = [];
            }
            self.consumers[task.target].append(view);
        }
    }
    slots: list[Scratch] = [];
    for (view, targets) in views.items() {
        slot = 0;
        while slot < len(slots)
            and any([name in slots[slot].targets for name in targets])
        {
            slot += 1;
        }
        if slot == len(slots) {
            slots.append(Scratch());
        }
        scratch = slots[slot];
        scratch.targets.update(targets);
        self.compact[view] = self.prepare_visibility(first[view], scratch);
    }
    usage: any = self.browser.GPUBufferUsage;
    for bank in slots {
        bank.indices = self.allocate_buffer({
            "size": 4 * bank.elements,
            "usage": usage.STORAGE | usage.INDEX,
        });
        bank.draws = self.allocate_buffer({
            "size": 20 * bank.commands,
            "usage": usage.STORAGE | usage.INDIRECT,
        });
    }
    for (index, output) in self.compact.items() {
        buffers: list[any] = [
            output.table,
            self.indirect[index],
            self.index,
            output.scratch.indices,
            output.scratch.draws,
        ];
        output.group = self.device.createBindGroup({
            "layout": self.compactor.getBindGroupLayout(0),
            "entries": [
                {"binding": k, "resource": {"buffer": buf}}
                for (k, buf) in enumerate(buffers)
            ],
        });
    }
}

impl WebGPU.prepare_visibility(task: any, scratch: Scratch) -> Compacted {
    spans: list[tuple[str, int, int]] = [];
    first = 0;
    for section in task.sections {
        if first < section.first {
            spans.append(("", first, section.first));
        }
        spans.append((section.name, section.first, section.end));
        first = section.end;
    }
    stop: int = self.plan.passes[task.indirect].count;
    if first < stop {
        spans.append(("", first, stop));
    }
    blocks: list[int] = [];
    runs: list[tuple[str, int, int]] = [];
    for (label, start, end) in spans {
        base = len(blocks) // 2;
        for at in range(start, end, 32) {
            blocks.extend([at, min(at + 32, end)]);
        }
        runs.append((label, base, len(blocks) // 2));
    }
    count = len(blocks) // 2;
    if count < 1 or task.indices * 4 > self.index.size {
        raise ValueError("Invalid indexed visibility range");
    }
    scratch.elements = max(scratch.elements, task.indices);
    scratch.commands = max(scratch.commands, count);
    usage: any = self.browser.GPUBufferUsage;
    table: any = self.allocate_buffer({
        "size": 8 * count,
        "usage": usage.STORAGE | usage.COPY_DST,
    });
    self.device.queue.writeBuffer(
        table, 0, self.browser.Reflect.construct(self.browser["Uint32Array"], [blocks])
    );
    x = min(count, self.device.limits.maxComputeWorkgroupsPerDimension);
    return Compacted(scratch, runs, table, x, (count + x - 1) // x);
}

impl WebGPU.pack_visible(encoder: any, target: str, timed: bool, labels: list[str]) {
    work: any = None;
    for view in self.consumers[target] {
        output = self.compact[view];
        if output.scratch.owner == view {
            continue;
        }
        if work is None {
            name = f"Pack · {target}";
            desc: dict[str, any] = {"label": name};
            if timed {
                desc["timestampWrites"] = self.stamp(labels, name);
            }
            work = encoder.beginComputePass(desc);
            work.setPipeline(self.compactor);
        }
        work.setBindGroup(0, output.group);
        work.dispatchWorkgroups(output.x, output.y);
        output.scratch.owner = view;
    }
    if work is not None {
        work.end();
    }
}
