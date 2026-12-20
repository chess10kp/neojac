impl WebGPU.allocate_buffer(options: any) -> any {
    resource: any = self.device.createBuffer(options);
    self.buffer_bytes += resource.size;
    return resource;
}

impl WebGPU.allocate_texture(options: any) -> any {
    image: any = self.device.createTexture(options);
    stride = {
        "rgba8unorm": 4,
        "rgba8unorm-srgb": 4,
        "rgba16float": 8,
        "r16float": 2,
        "depth32float": 4,
    }[image.format];
    for level in range(image.mipLevelCount) {
        width = max(1, image.width >> level);
        height = max(1, image.height >> level);
        self.texture_bytes += width
            * height
            * image.depthOrArrayLayers
            * stride
            * image.sampleCount;
    }
    return image;
}

impl WebGPU.buffer(chunk: int, usage: int) -> any {
    bytes_in: any = self.chunks[chunk];
    buf: any = self.allocate_buffer({
        "size": bytes_in.byteLength,
        "usage": usage | self.browser.GPUBufferUsage.COPY_DST,
    });
    self.device.queue.writeBuffer(buf, 0, bytes_in);
    return buf;
}

impl WebGPU.patch(index: int, first: int, data: any) {
    if not self.device
        or not self.plan
        or not self.browser["Number"].isSafeInteger(index)
        or index not in self.resources
    {
        raise ValueError("expected an allocated storage binding");
    }
    for stream in self.plan.buffers {
        if stream.slot == index {
            dest: any = self.resources[index];
            stride = 4 * stream.width;
            if not self.browser["Number"].isSafeInteger(first) or first < 0 {
                raise ValueError(f"expected a nonnegative storage row, found {first}");
            }
            if not self.browser["Float32Array"].prototype.isPrototypeOf(data)
                or not data.length
            {
                raise ValueError(
                    f"expected a nonempty Float32Array for binding {index}, found "
                    f"{self.browser["Object"].prototype.toString.call(data)}",
                );
            }
            if data.byteLength % stride
                or first * stride + data.byteLength > dest.size
            {
                raise ValueError(
                    f"cannot write {data.byteLength} bytes at row {first} of a "
                    f"{dest.size} byte allocation with stride {stride}",
                );
            }
            self.device.queue.writeBuffer(dest, first * stride, data);
            for (k, task) in enumerate(self.plan.passes) {
                if task.reusable and index in task.reads {
                    self.retained.pop(k, None);
                }
            }
            return;
        }
    }
    raise ValueError("missing storage metadata");
}

impl WebGPU.target(spec: any, depths: dict[str, any]) {
    display = spec.first < 0;
    colors: list[any] = [];
    alternate: list[any] = [];
    extent = [spec.width, spec.height];
    if display {
        self.canvas.width = spec.width;
        self.canvas.height = spec.height;
    }
    for (k, fmt) in enumerate(spec.formats) {
        color: any = {"clearValue": spec.clear, "loadOp": "clear", "storeOp": "store"};
        if not display {
            options: any = {
                "size": extent,
                "format": TARGETS[fmt],
                "usage": self.browser.GPUTextureUsage.RENDER_ATTACHMENT
                    | self.browser.GPUTextureUsage.TEXTURE_BINDING,
            };
            slot = spec.first + k;
            if not spec.layer {
                if spec.layers {
                    options["size"] = [spec.width, spec.height, spec.layers];
                    self.layered[slot] = self.allocate_texture(options);
                    self.views[slot] = self.layered[slot].createView({
                        "dimension": "2d-array",
                    });
                } else {
                    self.views[slot] = self.allocate_texture(options).createView();
                }
                filtering = "linear" if spec.linear else "nearest";
                self.filters[slot] = self.device.createSampler({
                    "magFilter": filtering,
                    "minFilter": filtering,
                });
            }
            color["view"] = self.layered[slot].createView({
                "dimension": "2d",
                "baseArrayLayer": spec.layer,
                "arrayLayerCount": 1,
            })
                if spec.layers
                else self.views[slot];
            if spec.previous >= 0 {
                other = spec.previous + k;
                self.views[other] = self.allocate_texture(options).createView();
                self.filters[other] = self.filters[slot];
                self.flipped[other] = self.views[slot];
                self.flipped[slot] = self.views[other];
                alternate.append({
                    "view": self.views[other],
                    "clearValue": spec.clear,
                    "loadOp": "clear",
                    "storeOp": "store",
                });
            }
        }
        colors.append(color);
    }
    desc: dict[str, any] = {"colorAttachments": colors};
    if spec.depth {
        key = f"{spec.width}x{spec.height}";
        if key not in depths {
            depths[key] = self.allocate_texture({
                "size": extent,
                "format": "depth32float",
                "usage": self.browser.GPUTextureUsage.RENDER_ATTACHMENT,
            }).createView();
        }
        desc["depthStencilAttachment"] = {
            "view": depths[key],
            "depthLoadOp": "clear",
            "depthClearValue": 1.0,
            "depthStoreOp": "discard",
        };
    }
    self.targets[spec.name] = desc;
    if alternate {
        other_desc = desc.copy();
        other_desc["colorAttachments"] = alternate;
        self.alternates[spec.name] = other_desc;
    }
}

impl WebGPU.minifier(fmt: str) -> any {
    module: any = self.device.createShaderModule({
        "label": "Linear light mip generation",
        "code": """
struct Quad {
    @builtin(position) clip: vec4f,
    @location(0) uv: vec2f,
}
@vertex fn screen(@builtin(vertex_index) i: u32) -> Quad {
    let uv = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return Quad(vec4f(uv * vec2f(2,-2) + vec2f(-1,1),0,1), uv);
}
@group(0) @binding(0) var source: texture_2d<f32>;
@group(0) @binding(1) var bilinear: sampler;
@fragment fn sampleLevel(p: Quad) -> @location(0) vec4f {
    return textureSampleLevel(source, bilinear, p.uv, 0);
}
""",
    });
    return self.device.createRenderPipeline({
        "layout": "auto",
        "vertex": {"module": module, "entryPoint": "screen"},
        "fragment": {
            "module": module,
            "entryPoint": "sampleLevel",
            "targets": [{"format": fmt}],
        },
    });
}

impl WebGPU.downsample(image: any, sampler: any, pipeline: any) {
    encoder: any = self.device.createCommandEncoder();
    for layer in range(image.depthOrArrayLayers) {
        view: any = {
            "dimension": "2d",
            "baseArrayLayer": layer,
            "arrayLayerCount": 1,
            "baseMipLevel": 0,
            "mipLevelCount": 1,
        };
        source: any = image.createView(view);
        for k in range(1, image.mipLevelCount) {
            view["baseMipLevel"] = k;
            target: any = image.createView(view);
            draw: any = encoder.beginRenderPass({
                "colorAttachments": [
                    {"view": target, "loadOp": "clear", "storeOp": "store"},
                ],
            });
            draw.setPipeline(pipeline);
            draw.setBindGroup(
                0,
                self.device.createBindGroup({
                    "layout": pipeline.getBindGroupLayout(0),
                    "entries": [
                        {"binding": 0, "resource": source},
                        {"binding": 1, "resource": sampler},
                    ],
                }),
            );
            draw.draw(3);
            draw.end();
            source = target;
        }
    }
    self.device.queue.submit([encoder.finish()]);
}

impl WebGPU.images {
    pipelines: dict[str, any] = {};
    for tex in self.plan.textures {
        n: int = tex.slot;
        pixels: any = self.chunks[tex.pixels];
        fmt = "rgba8unorm-srgb" if tex.srgb else "rgba8unorm";
        usage: int = self.browser.GPUTextureUsage.TEXTURE_BINDING
            | self.browser.GPUTextureUsage.COPY_DST;
        if pixels.byteLength and tex.levels > 1 {
            usage |= self.browser.GPUTextureUsage.RENDER_ATTACHMENT;
        }
        image: any = self.allocate_texture({
            "size": [tex.width, tex.height, max(1, tex.planes)],
            "mipLevelCount": tex.levels,
            "format": fmt,
            "usage": usage,
        });
        if not pixels.byteLength {
            self.atlases[n] = image;
        }
        self.views[n] = image.createView({
            "dimension": "2d-array" if tex.planes else "2d",
        });
        mode = "nearest" if tex.nearest else "linear";
        self.filters[n] = self.device.createSampler({
            "addressModeU": "repeat",
            "addressModeV": "repeat",
            "minFilter": mode,
            "magFilter": mode,
            "mipmapFilter": mode,
        });
        if pixels.byteLength {
            self.device.queue.writeTexture(
                {"texture": image},
                pixels,
                {"bytesPerRow": tex.width * 4, "rowsPerImage": tex.height},
                [tex.width, tex.height, max(1, tex.planes)],
            );
            if tex.levels > 1 {
                if fmt not in pipelines {
                    pipelines[fmt] = self.minifier(fmt);
                }
                self.downsample(image, self.filters[n], pipelines[fmt]);
            }
        }
    }
    for page in self.plan.sequence.pages {
        previous = -1;
        if not page.keys.length or page.keys[0][0] != 0 {
            raise ValueError("Expected the first texture key at tick zero");
        }
        for key in page.keys {
            if not self.browser["Number"].isSafeInteger(key[0])
                or not previous < key[0] < self.length
            {
                raise ValueError(
                    "Expected increasing texture keys inside the sequence"
                );
            }
            previous = key[0];
            pixels: any = self.chunks[key[1]];
            if pixels.byteLength != 4 * page.width * page.height {
                raise ValueError("Texture key dimensions differ from the page");
            }
            key[1] = pixels.slice();
        }
        page.start = -1;
        page.stop = -1;
        self.pages.append(page);
    }
    self.seek_tiles(0);
    self.plan.sequence.pages = [];
    for tile in self.plan.tiles {
        self.tile(
            tile.slot,
            tile.x,
            tile.y,
            tile.width,
            tile.height,
            self.chunks[tile.pixels],
            tile.level,
            tile.plane,
        );
    }
}

impl WebGPU.tile(
    index: int,
    x: int,
    y: int,
    width: int,
    height: int,
    rgba: any,
    level: int = 0,
    plane: int = 0,
) {
    image: any = self.atlases.get(index);
    if not image
        or not 0 <= level < image.mipLevelCount
        or not 0 <= plane < image.depthOrArrayLayers
    {
        raise ValueError("Expected a writable atlas level");
    }
    if x < 0
        or y < 0
        or width < 1
        or height < 1
        or x + width > (image.width >> level)
        or y + height > (image.height >> level)
        or rgba.byteLength != width * height * 4
    {
        raise ValueError("Expected a complete RGBA8 tile inside the atlas");
    }
    self.device.queue.writeTexture(
        {"texture": image, "mipLevel": level, "origin": [x, y, plane]},
        rgba,
        {"bytesPerRow": width * 4},
        [width, height],
    );
}

impl WebGPU.close {
    self.submitted = False;
    self.samples = None;
    self.pages = [];
    if self.context {
        self.context.unconfigure();
    }
    if self.device {
        self.device.destroy();
    }
}
