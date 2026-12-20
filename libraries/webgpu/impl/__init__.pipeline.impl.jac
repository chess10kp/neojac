impl WebGPU.compile {
    start: float = self.browser.performance.now();
    modules: list[any] = [];
    checks: list[any] = [];
    for program in self.plan.programs {
        module: any = self.device.createShaderModule(program);
        modules.append(module);
        checks.append(module.getCompilationInfo());
    }
    reports: any = await self.browser["Promise"].allSettled(checks);
    for (n, diagnostics) in enumerate(reports) {
        label: str = self.plan.programs[n].label;
        if diagnostics.status == "rejected" {
            raise RuntimeError(f"{label} {diagnostics.reason}");
        }
        for issue in diagnostics.value.messages {
            if issue.type == "error" {
                raise ValueError(
                    f"{label} {issue.lineNum}:{issue.linePos} {issue.message}"
                );
            }
        }
    }
    requests: list[any] = [];
    cache: dict[str, int] = {};
    slots: list[int] = [];
    resources: list[dict[int, any]] = [];
    for (k, task) in enumerate(self.plan.passes) {
        entries: dict[int, any] = {};
        layout = self.layout(task, k, modules, entries);
        resources.append(entries);
        key: str = self.browser.JSON.stringify([
            [stage.program for stage in task.stages],
            layout.get("primitive"),
            layout.get("depthStencil"),
            layout["fragment"]["targets"] if not task.groups else None,
        ]);
        if key not in cache {
            cache[key] = len(requests);
            requests.append(
                self.device.createComputePipelineAsync(layout)
                    if task.groups
                    else self.device.createRenderPipelineAsync(layout),
            );
        }
        slots.append(cache[key]);
    }
    if self.indirect {
        requests.append(self.visibility_shader());
    }
    results: any = await self.browser["Promise"].allSettled(requests);
    if self.indirect {
        last: any = results[len(requests) - 1];
        if last.status == "rejected" {
            raise ValueError(f"WebGPU index compaction failed. {last.reason}");
        }
        self.compactor = last.value;
        self.plan_visibility();
    }
    for (index, slot) in enumerate(slots) {
        result: any = results[slot];
        if result.status == "rejected" {
            raise ValueError(f"{self.plan.passes[index].name} {result.reason}");
        }
        self.bind(result.value, resources[index]);
        task: any = self.plan.passes[index];
        if task.indices and task.indirect >= 0 {
            self.record(index, task);
        }
    }
    self.preparation = {
        "ms": self.browser.performance.now() - start,
        "modules": len(modules) + (1 if self.indirect else 0),
        "pipelines": len(requests),
        "passes": len(slots),
    };
}

impl WebGPU.layout(
    task: any, index: int, modules: list[any], entries: dict[int, any]
) -> dict[str, any] {
    compute = task.groups > 0;
    layout: dict[str, any] = {"label": task.name, "layout": "auto"};
    uniforms: any = None;
    params: any = None;
    if compute or task.uniforms.length {
        uniforms = self.allocate_buffer({
            "size": 128,
            "usage": self.browser.GPUBufferUsage.UNIFORM
                | self.browser.GPUBufferUsage.COPY_DST,
        });
        params = self.browser.Reflect.construct(self.browser["Float32Array"], [32]);
        count: any = self.browser.Reflect.construct(
            self.browser["Uint32Array"], [params.buffer]
        );
        count[0] = task.count;
        entries[self.plan.parameters] = {"buffer": uniforms};
    }
    self.uniform.append(uniforms);
    self.params.append(params);
    for stage in task.stages {
        if not self.browser["Number"].isSafeInteger(stage.program)
            or stage.program < 0
            or stage.program >= len(modules)
        {
            raise ValueError(f"{task.name} references an unknown shader");
        }
        layout[stage.kind] = {"module": modules[stage.program], "entryPoint": "main"};
        for b in stage.bindings {
            n: int = b.slot;
            if n in entries {
                continue;
            }
            if b.role in ["storage", "instance"] and (b.reads or b.writes) {
                entries[n] = {"buffer": self.resources[n]};
            } elif b.role == "bounds" {
                if task.bounds not in self.bounds {
                    self.bounds[task.bounds] = self.buffer(
                        task.bounds, self.browser.GPUBufferUsage.STORAGE
                    );
                }
                entries[n] = {"buffer": self.bounds[task.bounds]};
            } elif b.role == "visibility" {
                self.indirect[index] = self.buffer(
                    task.draws,
                    self.browser.GPUBufferUsage.STORAGE
                        | self.browser.GPUBufferUsage.COPY_SRC,
                );
                entries[n] = {"buffer": self.indirect[index]};
            } elif b.role == "texture" {
                for slot in range(n, n + (2 if b.pages else 1)) {
                    entries[slot] = self.views[slot];
                    entries[slot + self.plan.samplerOffset] = self.filters[slot];
                }
            }
        }
    }
    if not compute {
        targets: list[any] = [];
        for target in self.plan.targets {
            if target.name != task.target {
                continue;
            }
            for fmt in target.formats {
                color: dict[str, any] = {"format": TARGETS[fmt]};
                if task.blend != "opaque" {
                    if task.blend == "add-rgb" {
                        color["writeMask"] = 7;
                    }
                    color["blend"] = {
                        "color": {
                            "srcFactor": "one"
                                if task.blend == "add-rgb"
                                else "src-alpha",
                            "dstFactor": "one"
                                if task.blend in ["add", "add-rgb"]
                                else "one-minus-src-alpha",
                        },
                        "alpha": {
                            "srcFactor": "one",
                            "dstFactor": "one-minus-src-alpha",
                        },
                    };
                }
                targets.append(color);
            }
            if target.depth {
                layout["depthStencil"] = {
                    "format": "depth32float",
                    "depthWriteEnabled": task.depth == "write",
                    "depthCompare": "always" if task.depth == "off" else "less-equal",
                };
            }
        }
        layout["fragment"]["targets"] = targets;
        layout["primitive"] = {
            "topology": "triangle-list"
                if task.topology == "triangles"
                else "point-list",
        };
        if task.topology == "triangles" {
            self.triangles += (task.indices or task.count) // 3 * task.instances;
        }
    }
    return layout;
}

impl WebGPU.bind(pipeline: any, entries: dict[int, any]) {
    device: any = self.device;
    self.pipelines.append(pipeline);
    pair: list[any] = [];
    for parity in range(2) {
        if parity and not any([slot in self.flipped for slot in entries]) {
            pair.append(pair[0]);
            break;
        }
        pair.append(
            device.createBindGroup({
                "layout": pipeline.getBindGroupLayout(0),
                "entries": [
                    {
                        "binding": slot,
                        "resource": self.flipped.get(slot, resource)
                            if parity
                            else resource,
                    }
                    for (slot, resource) in entries.items()
                ],
            })
                if entries
                else None,
        );
    }
    self.groups.append(pair);
}

impl WebGPU.record(index: int, task: any) {
    spec: dict[str, any] = {"label": task.name};
    for target in self.plan.targets {
        if target.name == task.target {
            spec["colorFormats"] = [TARGETS[fmt] for fmt in target.formats];
            if target.depth {
                spec["depthStencilFormat"] = "depth32float";
            }
            break;
        }
    }
    output = self.compact[task.indirect];
    pair: list[list[tuple[str, int, any]]] = [];
    for (parity, group) in enumerate(self.groups[index]) {
        if parity and group is self.groups[index][0] {
            pair.append(pair[0]);
            break;
        }
        batches: list[tuple[str, int, any]] = [];
        for (label, start, end) in output.runs {
            bundle: any = self.device.createRenderBundleEncoder(spec);
            bundle.setPipeline(self.pipelines[index]);
            if group {
                bundle.setBindGroup(0, group);
            }
            bundle.setIndexBuffer(output.scratch.indices, "uint32");
            for j in range(start, end) {
                bundle.drawIndexedIndirect(output.scratch.draws, 20 * j);
            }
            batches.append((label, end - start, bundle.finish()));
        }
        pair.append(batches);
    }
    self.bundles[index] = pair;
}

impl WebGPU.frame(
    values: dict[str, float],
    hidden: set[str] | None = None,
    reset_history: bool = False,
) {
    if self.error {
        raise RuntimeError(self.error);
    }
    encoder: any = self.device.createCommandEncoder();
    if reset_history {
        for name in self.alternates {
            previous = self.targets[name] if self.parity else self.alternates[name];
            clear: any = encoder.beginRenderPass({
                "colorAttachments": [
                    {"view": item["view"], "loadOp": "clear", "storeOp": "store"}
                    for item in previous["colorAttachments"]
                ],
            });
            clear.end();
        }
    }
    render: any = None;
    current = "";
    self.draws = 0;
    timed = bool(self.timestamps) and not self.busy;
    labels: list[str] = [];
    recorded: dict[int, list[bool]] = {};
    self.reused.clear();
    for (k, task) in enumerate(self.plan.passes) {
        params: any = self.params[k];
        changed = False;
        for port in task.uniforms {
            before: any = params[port.slot];
            params[port.slot] = values[port.name];
            if not self.browser["Object"].is(before, params[port.slot]) {
                changed = True;
            }
        }
        if task.reusable {
            if changed {
                self.retained.pop(k, None);
            }
            mask = [
                hidden is not None and section.name in hidden
                for section in task.sections
            ];
            if k in self.retained
                and mask == self.retained[k]
                and (task.groups or self.plan.passes[task.indirect].name in self.reused)
            {
                self.reused.add(task.name);
                continue;
            }
            recorded[k] = mask;
        }
        if task.groups or task.uniforms.length {
            self.device.queue.writeBuffer(self.uniform[k], 0, params);
        }
        if task.groups {
            if render {
                render.end();
                render = None;
                current = "";
            }
            compute: dict[str, any] = {"label": task.name};
            if timed {
                compute["timestampWrites"] = self.stamp(labels, task.name);
            }
            work: any = encoder.beginComputePass(compute);
            work.setPipeline(self.pipelines[k]);
            work.setBindGroup(0, self.groups[k][self.parity]);
            work.dispatchWorkgroups(task.groups);
            if k in self.compact and self.compact[k].scratch.owner == k {
                self.compact[k].scratch.owner = -1;
            }
            work.end();
        } else {
            if current != task.target {
                if render {
                    render.end();
                }
                current = task.target;
                if current in self.consumers {
                    self.pack_visible(encoder, current, timed, labels);
                }
                desc: dict[str, any] = (
                    self.alternates[current]
                        if self.parity and current in self.alternates
                        else self.targets[current]
                ).copy();
                if timed {
                    desc["timestampWrites"] = self.stamp(labels, current);
                }
                if current == "display" {
                    desc["colorAttachments"][0]["view"] = self.context.getCurrentTexture().createView();
                }
                render = encoder.beginRenderPass(desc);
            }
            if k in self.bundles {
                active: list[any] = [];
                for (label, count, bundle) in self.bundles[k][self.parity] {
                    if label and hidden and label in hidden {
                        continue;
                    }
                    active.append(bundle);
                    self.draws += count;
                }
                if active {
                    render.executeBundles(active);
                }
                continue;
            }
            render.setPipeline(self.pipelines[k]);
            if self.groups[k][self.parity] {
                render.setBindGroup(0, self.groups[k][self.parity]);
            }
            if task.indices {
                render.setIndexBuffer(self.index, "uint32");
                render.drawIndexed(task.indices, task.instances, task.first);
            } else {
                render.draw(task.count, task.instances);
            }
            self.draws += 1;
        }
    }
    render.end();
    if timed {
        count = 2 * len(labels);
        for start in range(0, count, QUERY_LIMIT) {
            encoder.resolveQuerySet(
                self.timestamps[start // QUERY_LIMIT],
                0,
                min(count - start, QUERY_LIMIT),
                self.resolve,
                8 * start,
            );
        }
        encoder.copyBufferToBuffer(self.resolve, 0, self.reader, 0, 16 * len(labels));
    }
    self.device.queue.submit([encoder.finish()]);
    self.submitted = True;
    self.retained.update(recorded);
    self.parity = 1 - self.parity;
    if timed {
        self.measure(labels);
    }
}
