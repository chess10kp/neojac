impl cloud(n: int) -> list[f32] {
    out = [f32(0.0)] * (4 * n);
    seed = 19471;
    for i in range(n) {
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        a = seed / 4294967296.0;
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        b = seed / 4294967296.0;
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        c = seed / 4294967296.0;
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        d = seed / 4294967296.0;
        t = (i % 48) / 48.0;
        r = 0.315 + (2.04 * t * t + 0.032 * b + 0.012 * d) * (0.99 + a * 0.026);
        angle = a * 6.283185307 + r * 2.8;
        if i % 7 == 0 {
            r = 0.303 + b * 2.11;
        }
        if i % 3 == 0 {
            angle = (i % 5) * 1.256637 - 3.6 * r + c * c * 0.92;
        }
        depth = (c - 0.5) * (0.004 + d * d * 0.082);
        if i % 23 == 0 {
            depth *= 7.0;
        }
        if i % 53 == 0 {
            depth = (c - 0.5) * 2.6;
        }
        out[4 * i] = f32(math.cos(angle) * r);
        out[4 * i + 1] = f32(math.sin(angle) * r);
        out[4 * i + 2] = f32(depth);
        out[4 * i + 3] = f32(b * b + (1.2 if i % 53 == 0 else 0.0));
    }
    return out;
}

impl build(gpu: FramePlan) {
    gpu.upload(0, 4, cloud(COUNT));
    gpu.upload(1, 2, [f32(x) for x in [-1, -1, 3, -1, -1, 3]]);
    dust = Port("dust", "storage");
    clip = Port("pos", "position");
    gpu.compute(
        "Orbit",
        COUNT,
        shader(
            "compute", kernel(orbit).code("portable"), [dust, Port("dt", "uniform", 1)]
        ),
    );
    backdrop = shader(
        "vertex",
        kernel(quad).code("portable"),
        [Port("triangle", "storage", 1), clip, Port("uv", "output")],
    );
    sky = shader(
        "fragment",
        kernel(corona).code("portable"),
        [
            Port("uv", "input"),
            Port("color", "color"),
            Port("pitch_y", "uniform", 5),
            Port("zoom", "uniform", 6),
            Port("roll_x", "uniform", 7),
            Port("roll_y", "uniform", 8),
            Port("phase", "uniform", 9),
        ],
    );
    gpu.draw("Photon ring", 3, backdrop, sky, "triangles");
    particles = shader(
        "vertex",
        kernel(project).code("portable"),
        [
            dust,
            clip,
            Port("tint", "output"),
            Port("yaw_x", "uniform", 2),
            Port("yaw_y", "uniform", 3),
            Port("pitch_x", "uniform", 4),
            Port("pitch_y", "uniform", 5),
            Port("zoom", "uniform", 6),
            Port("roll_x", "uniform", 7),
            Port("roll_y", "uniform", 8),
        ],
    );
    glow = shader(
        "fragment",
        kernel(light).code("portable"),
        [Port("tint", "input"), Port("color", "color")],
    );
    gpu.draw("Accretion disk", COUNT, particles, glow, blend="add");
}
