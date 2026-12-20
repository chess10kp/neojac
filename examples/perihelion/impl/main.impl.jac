impl run {
    view = Inspector(
        1280,
        720,
        "Perihelion   •   Drag to orbit    ↑ ↓ Zoom    Space Pause    R Reset",
    );
    gpu = view.gpu;
    try {
        build(gpu);
        camera = Camera();
        details = notes();
        items: list[any] = [
            gpu.pipeline(task, "impl/disk.shaders.impl.jac", details[task.name])
            for task in gpu.passes
        ];
        def state -> dict[str, any] {
            return camera.snapshot(items);
        }
        def command(op: str, value: any) {
            camera.command(op, value);
        }
        last = time.perf_counter();
        while gpu.poll() and not gpu.key(256) {
            now = time.perf_counter();
            if not view.poll(now - last, state, command) {
                break;
            }
            dt = min(now - last, 0.1);
            last = now;
            (x, y) = gpu.cursor();
            keys = {
                key
                for key in [32, 87, 83, 68, 65, 69, 81, 265, 264, 82]
                if gpu.key(key)
            };
            camera.update(keys, gpu.button(0), x, y, dt);
            gpu.frame(camera.parameters(dt));
        }
        gpu.finish();
    } finally {
        view.close();
        gpu.close();
    }
}
