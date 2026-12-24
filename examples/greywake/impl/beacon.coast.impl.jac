impl coast_height(x: float, z: float) -> float {
    dx = x + 12.0;
    dz = z - 3.0;
    ridge = 5.0 - math.sqrt(0.23 * dx * dx + 0.28 * dz * dz);
    bank = 0.46 * (-x - 14.0) - 0.006 * z * z;
    far = 0.24 * (z - 46.0) + 5.0 * math.cos(x * 0.12 + 1.0) - 5.0;
    cape = 0.44 * (x - 25.0) - 0.009 * (z - 23.0) * (z - 23.0);
    rock = max(max(ridge, bank), max(far, cape));
    height = min(4.15, ridge)
        if ridge > 3.6
        else rock
            + 0.68 * math.sin(1.7 * x + 0.3 * z)
            + 0.52 * math.sin(1.18 * z - 0.72 * x)
            + 0.21 * math.cos(3.4 * x + z)
            + 0.91 * math.sin(0.54 * x - 0.22 * z);
    outer = max(0.0, abs(x) - 54.0, abs(z - 23.0) - 54.0);
    if outer <= 0.0 {
        return height;
    }
    height = max(-8.0, height - 0.031 * outer * outer);
    if z > 65.0 {
        for row in range(3) {
            center = 100.0 + row * 60.0 + 6.0 * math.cos(x * 0.14);
            summit = (10.0 + row * 7.0)
                * (
                    1.0
                    + 0.45 * math.sin(0.058 * x + row)
                    + 0.3 * math.cos(0.135 * x - 0.65 * row)
                    + 0.15 * math.sin(0.6 * x + 4.0 * row)
                );
            ridge = summit - abs(z - center) * 0.8 - 0.5 * max(0.0, abs(x) - 190.0);
            height = max(height, ridge);
        }
    }
    return height;
}

impl grid_coordinate(index: int, core: int, step: float, growth: float) -> float {
    extra = max(0, abs(index) - core);
    curve = growth * extra * extra * extra;
    return index * step + (curve if index > 0 else -curve);
}

impl terrain(mesh: Mesh) {
    moss = Material(0.138, 0.205, 0.074);
    gravel = Material(0.34, 0.195, 0.105);
    granite = Material(0.13, 0.102, 0.093);
    cliff = Material(0.058, 0.055, 0.064);
    size = 344;
    for j in range(size + 1) {
        z = 23.0 + grid_coordinate(j - size // 2, 108, 0.5, 0.001);
        for i in range(size + 1) {
            x = grid_coordinate(i - size // 2, 108, 0.5, 0.001);
            y = coast_height(x, z);
            nx = coast_height(x - 0.25, z) - coast_height(x + 0.25, z);
            nz = coast_height(x, z - 0.25) - coast_height(x, z + 0.25);
            mat = cliff
                if y < 0.62
                else (
                    granite
                        if nx * nx + nz * nz > 0.8
                        else (moss if y > 1.7 else gravel)
                );
            if z > 82.0 {
                mat = Material(0.11, 0.145, 0.183);
            }
            n = mesh.vertex(x, y, z, nx, 0.5, nz, mat);
            if i
                and j
                and max([
                    mesh.points[k * 4 + 1]
                    for k in [n - size - 2, n - size - 1, n - 1, n]
                ])
                    >= f32(-0.5)
            {
                mesh.triangle(n - size - 2, n - 1, n);
                mesh.triangle(n - size - 2, n, n - size - 1);
            }
        }
    }
}

impl ocean(mesh: Mesh) {
    water = Material(0.012, 0.138, 0.169, 0.205, 0.12);
    size = SEA_CELLS;
    axis: list[float] = [];
    for i in range(-size // 2, size // 2 + 1) {
        extra = max(0, abs(i) - 192);
        distance = 0.3125 * (min(192, abs(i)) + 4.0 * (1.25 ** extra - 1.0));
        axis.append(distance if i >= 0 else -distance);
    }
    for j in range(size + 1) {
        z = 23.0 + axis[j];
        for i in range(size + 1) {
            x = axis[i];
            n = mesh.vertex(x, 0.0, z, 0.0, 1.0, 0.0, water);
            if i and j {
                mesh.triangle(n - size - 2, n - 1, n);
                mesh.triangle(n - size - 2, n, n - size - 1);
            }
        }
    }
}

impl wave(
    x: f32,
    z: f32,
    t: f32,
    sx: f32,
    sz: f32,
    h: f32,
    dx: f32,
    dz: f32,
    kx: f32,
    kz: f32,
    amplitude: f32,
    initial: f32,
) -> f32 {
    k = math.sqrt(kx * kx + kz * kz);
    frequency = math.sqrt(f32(9.81) * k);
    angle = kx * x + kz * z - frequency * t + initial;
    sampling = max(sx, sz) * k;
    weight = saturate((f32(3.141593) - sampling) * f32(0.8));
    return amplitude
        * weight
        * (h * math.sin(angle) + (kx * dx + kz * dz) * math.cos(angle));
}

impl spectrum(
    x: f32, z: f32, t: f32, sx: f32, sz: f32, h: f32, dx: f32, dz: f32
) -> f32 {
    return wave(x, z, t, sx, sz, h, dx, dz, f32(0.24), f32(0.55), f32(0.034), f32(1.51))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(-0.19), f32(0.83), f32(0.032), f32(0.14))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(0.51), f32(0.74), f32(0.027), f32(3.8))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(0.04), f32(1.16), f32(0.022), f32(5.3))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(-1.02), f32(1.18), f32(0.021), f32(2.55))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(0.56), f32(1.98), f32(0.018), f32(0.73))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(1.77), f32(1.28), f32(0.016), f32(4.36))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(-1.42), f32(2.36), f32(0.015), f32(2.11))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(1.19), f32(3.28), f32(0.014), f32(5.94))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(-3.62), f32(1.58), f32(0.012), f32(3.17))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(2.84), f32(4.39), f32(0.011), f32(1.05))
        + wave(x, z, t, sx, sz, h, dx, dz, f32(-1.51), f32(5.8), f32(0.01), f32(5.69));
}

impl waterline(x: f32, z: f32, phase: f32) -> f32 {
    return spectrum(x, z, phase, f32(0.3125), f32(0.3125), f32(1), f32(0), f32(0));
}

impl swell(
    i: int,
    points: tensor[f32, _, 4],
    normals: tensor[f32, _, 4],
    colors: tensor[f32, _, 4],
    bed: tensor[f32, _, 3],
    phase: f32,
) {
    x = points[i, 0];
    z = points[i, 2];
    sx = bed[i, 0];
    sz = bed[i, 1];
    h = spectrum(x, z, phase, sx, sz, f32(1), f32(0), f32(0));
    dx = spectrum(x, z, phase, sx, sz, f32(0), f32(1), f32(0));
    dz = spectrum(x, z, phase, sx, sz, f32(0), f32(0), f32(1));
    points[i, 1] = h;
    normals[i, 0] = -dx;
    normals[i, 1] = f32(1);
    normals[i, 2] = -dz;
    depth = h - bed[i, 2];
    shelf = saturate(f32(1) - depth * f32(0.52));
    runup = saturate(f32(1) - depth * f32(2.4));
    crest = saturate((h - f32(0.107)) * f32(19));
    froth = saturate(runup * (f32(0.58) + dz * f32(2)) + crest * crest);
    unresolved = saturate((max(sx, sz) - f32(0.3125)) * f32(0.5));
    normals[i, 3] = f32(0.187) + froth * f32(0.45) + unresolved * f32(0.12);
    colors[i, 0] = f32(0.005) + shelf * f32(0.029) + froth * f32(0.52);
    colors[i, 1] = f32(0.074) + h * f32(0.26) + shelf * f32(0.155) + froth * f32(0.56);
    colors[i, 2] = f32(0.114) + h * f32(0.17) + shelf * f32(0.11) + froth * f32(0.51);
}

impl signal(
    i: int,
    points: tensor[f32, _, 4],
    colors: tensor[f32, _, 4],
    bands: tensor[f32, _, 3],
    phase: f32,
    cleared: f32,
) {
    delta = bands[i, 0] - cleared;
    active = saturate(f32(1) - abs(delta));
    past = saturate(-delta);
    stripe = bands[i, 2];
    wave = f32(0.5) + f32(0.5) * math.cos(f32(2) * bands[i, 1] - f32(3.8) * phase);
    pulse = active * wave * wave * wave;
    future = f32(1) - active - past;
    colors[i, 0] = f32(0.018)
        + future * f32(0.93)
        + stripe * f32(0.44)
        + pulse * f32(0.27);
    colors[i, 1] = f32(0.26)
        + active * f32(0.49)
        + stripe * f32(0.43)
        + past * f32(0.47);
    colors[i, 2] = f32(0.01)
        + active * f32(0.98)
        + stripe * f32(0.31)
        + past * f32(0.18);
    points[i, 3] = f32(0.32)
        + stripe * f32(0.68)
        + active * f32(1.6)
        + pulse * f32(4.6);
}

impl forest -> dict[str, Grove] {
    cells: dict[str, Grove] = {};
    needles = Material(0.019, 0.092, 0.062);
    pine = Material(0.046, 0.151, 0.07);
    seed = 651;
    for k in range(1450) {
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        x = (seed / 4294967296.0 - 0.5) * 103.0;
        seed = (seed * 1664525 + 1013904223) & 0xffffffff;
        z = seed / 4294967296.0 * 91.0 - 16.0;
        y = coast_height(x, z);
        if y < 1.6 or (abs(x + 12) < 5.0 and abs(z - 3) < 5.0) {
            continue;
        }
        h = 1.8 + 3.1 * ((seed % 967) / 967.0);
        leaf = pine if k % 3 else needles;
        name = f"Pines-{int((x + 54.0) / 12.0)}-{int((z + 16.0) / 12.0)}";
        if name not in cells {
            cells[name] = Grove(name);
        }
        cells[name].trees.append(Tree(x, y, z, h, leaf));
    }
    return cells;
}

impl Grove.center -> tuple[float, float, float] {
    n = len(self.trees);
    return (
        sum([t.x for t in self.trees]) / n,
        sum([t.y + t.height * 0.5 for t in self.trees]) / n,
        sum([t.z for t in self.trees]) / n,
    );
}

impl Grove.radius -> float {
    (x, y, z) = self.center();
    radius = 0.0;
    for tree in self.trees {
        side = math.hypot(tree.x - x, tree.z - z) + 0.23 * tree.height;
        height = max(abs(tree.y - 0.55 - y), abs(tree.y + 1.13 * tree.height - y));
        radius = max(radius, math.hypot(side, height));
    }
    return radius;
}

impl Grove.frame -> Camera {
    (x, y, z) = self.center();
    radius = self.radius();
    yaw = math.atan2(-x, 20.0 - z);
    fov = 0.92;
    distance = max(10.0, 1.08 * radius / math.sin(fov * 0.5));
    ahead = distance * math.cos(0.64);
    cx = x - ahead * math.sin(yaw);
    cz = z - ahead * math.cos(yaw);
    cy = max(y + distance * math.sin(0.64), coast_height(cx, cz) + 4.0);
    return Camera(cx, cy, cz, yaw=yaw, pitch=math.atan2(y - cy, ahead), fov=fov);
}

impl Grove.model(far: bool) -> Mesh {
    mesh = Mesh();
    granite = Material(0.13, 0.102, 0.093);
    for tree in self.trees {
        (x, y, z, h, leaf) = (tree.x, tree.y, tree.z, tree.height, tree.leaf);
        if far {
            mesh.frustum(x, y - 0.55, z, 0.11, 0.08, h * 0.6, granite, 3, False);
            mesh.frustum(x, y + h * 0.14, z, h * 0.23, 0.0, h * 0.99, leaf, 5, False);
            continue;
        }
        mesh.frustum(x, y - 0.55, z, 0.11, 0.07, h * 0.66, granite, 5);
        for level in range(3) {
            mesh.frustum(
                x,
                y + h * (0.14 + 0.2 * level),
                z,
                h * (0.23 - 0.036 * level),
                0.0,
                h * 0.59,
                leaf,
                6,
            );
        }
    }
    partition(mesh);
    return mesh;
}

impl stands(groves: dict[str, Grove]) -> dict[str, Stand] {
    result: dict[str, Stand] = {};
    for cell in groves.values() {
        (x, _, z) = cell.center();
        name = f"Canopy-{math.floor(x / 28.0) + 2}-{math.floor(z / 28.0) + 1}";
        if name not in result {
            result[name] = Stand(name);
        }
        result[name].groves.append(cell);
    }
    return {k: v for (k, v) in result.items() if len(v.groves) > 1};
}

impl Stand.model -> Mesh {
    mesh = Mesh();
    for cell in self.groves {
        for t in cell.trees {
            mesh.frustum(
                t.x,
                t.y + t.height * 0.14,
                t.z,
                t.height * 0.23,
                0.0,
                t.height * 0.99,
                t.leaf,
                4,
            );
        }
    }
    partition(mesh);
    return mesh;
}

impl Stand.error -> float {
    tallest = max([max([t.height for t in cell.trees]) for cell in self.groves]);
    return math.hypot(0.55 + 0.14 * tallest, 0.23 * tallest);
}

impl bake(path: str) {
    meshes = {name: model(name) for name in PARTS};
    groves = forest();
    for (name, cell) in groves.items() {
        meshes[name] = cell.model(False);
        meshes[name + "-far"] = cell.model(True);
    }
    for (name, group) in stands(groves).items() {
        meshes[name] = group.model();
    }
    cook(path, meshes);
}

impl model(name: str) -> Mesh {
    mesh = Mesh();
    if name == "Ocean" {
        ocean(mesh);
    } elif name == "Headland" {
        terrain(mesh);
    } elif name == "Lighthouse" {
        mesh = import_gltf(LIGHTHOUSE);
    } elif name == "Sailboat" {
        mesh = launch();
    } elif name == "Buoy" {
        mesh = marker();
    } else {
        raise KeyError(name);
    }
    partition(mesh, max_error=1.5 if name == "Headland" else 0.0);
    return mesh;
}

impl Flight.landscape(gpu: FramePlan, assets: str) {
    self.groves = forest();
    self.woodland = stands(self.groves);
    details: list[Detail] = [];
    pack = MeshStream(assets, 16777216) if assets else None;
    def part(name: str) -> Mesh {
        source = "impl/beacon.boat.impl.jac"
            if name == "Sailboat"
            else "impl/beacon.mooring.impl.jac"
                if name == "Buoy"
                else "impl/beacon.coast.impl.jac";
        origin = "glTF · lighthouse.glb" if name == "Lighthouse" else "Generated";
        bank = pack;
        if bank is not None {
            mesh = bank.load(name);
            length = bank.compressed[name];
            self.assets.append(
                mesh_item(
                    name,
                    mesh,
                    source,
                    "Cooked glTF" if name == "Lighthouse" else "Cooked",
                    length,
                ),
            );
            return mesh;
        }
        mesh = model(name);
        self.assets.append(mesh_item(name, mesh, source, origin));
        return mesh;
    }
    try {
        mesh = part("Ocean");
        rows = len(mesh.points) // 4;
        mesh.extend(part("Headland"));
        land_end = len(mesh.points) // 4;
        mesh.extend(part("Lighthouse"));
        cutter = part("Sailboat");
        buoy = part("Buoy");
        trees = Landscape(pack, TREE_RANGE, TREE_LEAD, "Forest")
            if pack is not None
            else None;
        self.trees = trees;
        for (name, cell) in self.groves.items() {
            center = cell.center();
            section = "Forest/" + name;
            self.canopy.leaf(section, center, cell.radius());
            source = "impl/beacon.coast.impl.jac";
            if pack is not None and trees is not None {
                far = pack.load(name + "-far");
                packed = pack.compressed[name] + pack.compressed[name + "-far"];
                (rows_high, indices_high) = pack.shapes[name];
                details.append(trees.proxy(mesh, name, center, far));
                info = mesh_item(
                    name,
                    far,
                    source,
                    "Cooked",
                    packed,
                    streamed=(rows_high, indices_high, pack.batches[name], TREE_RANGE),
                );
            } else {
                near = cell.model(False);
                far = cell.model(True);
                indices_high = len(near.indices);
                for span in mesh.levels(center, [(0.0, near), (TREE_RANGE, far)]) {
                    span.group = section;
                    details.append(span);
                }
                info = mesh_item(
                    name, near, source, "Generated", alternatives=[(TREE_RANGE, far)]
                );
            }
            info["kind"] = "Grove";
            info["region"] = "Forest";
            info["position"] = [center[0], center[1], center[2]];
            info["behavior"] = f"{len(cell.trees)} pines. Both views select "
                f"{indices_high // 3} triangles up close and {len(far.indices) // 3} "
                f"at {TREE_RANGE} m and beyond.";
            self.assets.append(info);
        }
        for (name, group) in self.woodland.items() {
            self.canopy.combine(
                name, ["Forest/" + cell.name for cell in group.groves], group.error()
            );
            first_index = len(mesh.indices);
            proxy = pack.load(name) if pack is not None else group.model();
            mesh.extend(proxy);
            details.append(mesh.section(first_index, name));
            card = mesh_item(
                name,
                proxy,
                "impl/beacon.coast.impl.jac",
                "Cooked" if pack is not None else "Generated",
                pack.compressed[name] if pack is not None else 0,
            );
            card["kind"] = "Canopy";
            card["region"] = "Forest";
            card["behavior"] = f"Combines {len(group.groves)} groves within a "
                f"{int(CANOPY_PIXELS)} pixel error budget. Frame to inspect the "
                f"individual trees.";
            self.assets.append(card);
        }
        if trees is not None {
            details.extend(trees.reserve(mesh));
        }
    } except Exception {
        if pack is not None {
            pack.close();
        }
        raise;
    }
    first = len(mesh.points) // 4;
    bands: list[f32] = [];
    for (ordinal, gate) in enumerate(self.race.course) {
        gate.build(mesh, ordinal, bands);
    }
    hoops = len(bands) // 3;
    self.patrol.chart();
    boat = skin(
        "Windward", mesh, cutter, bands, self.patrol.palette(0.0), self.patrol.extent
    );
    self.patrol.sails = boat;
    mooring = rigid("Mooring", mesh, buoy, bands, 24.0);
    if self.duel is not None {
        rival = glider();
        self.rival_radius = max([
            math.sqrt(sum([float(v) ** 2 for v in rival.points[i:i + 3]]))
            for i in range(0, len(rival.points), 4)
        ]);
        start = len(mesh.indices);
        opponent = rigid("Rival", mesh, rival, bands, 68.0);
        details.append(mesh.section(start, "Rival"));
    }
    bed_start = len(bands) // 3;
    stride = SEA_CELLS + 1;
    if rows != stride * stride {
        raise ValueError("Ocean grid dimensions differ from the cooked coast");
    }
    spacing = [
        max([
            abs(mesh.points[4 * i] - mesh.points[4 * j])
            for j in [max(0, i - 1), min(i + 1, SEA_CELLS)]
        ])
        for i in range(stride)
    ];
    for i in range(rows) {
        x = float(mesh.points[4 * i]);
        z = float(mesh.points[4 * i + 2]);
        bands.extend([
            spacing[i % stride],
            spacing[i // stride],
            f32(coast_height(x, z)),
        ]);
    }
    start_uv = len(bands) // 3;
    bands.extend([f32(0)] * (3 * rows));
    for i in range(rows, land_end) {
        bands.extend([
            mesh.points[i * 4] / f32(ROCK_SPAN) + f32(0.5),
            mesh.points[i * 4 + 2] / f32(ROCK_SPAN) + f32(0.5),
            f32(1),
        ]);
    }
    bands.extend([f32(0)] * (3 * (len(mesh.points) // 4 - land_end)));
    rock = VirtualTexture(
        gpu, 10, ROCK_GRID, stone_tile(ROCK_GRID.levels() - 1, 0, 0), False
    );
    self.rocks = Clipmap(rock, stone_tile, 2);
    lights = shader(
        "compute",
        kernel(signal).code("portable"),
        [
            Port("points", "storage", 0, first=first),
            Port("colors", "storage", 2, first=first),
            Port("bands", "storage", 3),
            Port("phase", "uniform", 1),
            Port("cleared", "uniform", 2),
        ],
    );
    waves = shader(
        "compute",
        kernel(swell).code("portable"),
        [
            Port("points", "storage", 0),
            Port("normals", "storage", 1),
            Port("colors", "storage", 2),
            Port("bed", "storage", 3, first=bed_start),
            Port("phase", "uniform", 1),
        ],
    );
    modifiers = [
        ("Swell", rows, waves, 0.232),
        ("Signal bands", hoops, lights, 0.0),
        boat.modifier,
        mooring,
    ];
    if self.duel is not None {
        modifiers.append(opponent);
    }
    deferred(
        gpu,
        mesh,
        details=details,
        modifiers=modifiers,
        texture=SurfaceMap(start_uv, ROCK_GRID),
        attributes=bands,
        reflective_size=256,
        shadow_page=1024,
        contact_length=0.6,
        reflection_length=90.0,
        fog=Fog(
            distance=105.0,
            density=0.0038,
            scale_height=5.5,
            albedo=0.82,
            anisotropy=0.48,
        ),
        occlusion=DEPTH_CULLING,
        lights=[
            PointLight(-12.0, 14.73, -3.0, 6.0, 14.0, 6.72, 1.568, radius=1.1),
            PointLight(
                -9.15, 6.15, -3.46, 3.8, 2.5, 1.3, 0.425, radius=0.35, shadow_size=256
            ),
        ],
    );
}
