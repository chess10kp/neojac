impl trim_clip -> Clip {
    def trim(angles: list[float]) -> Track {
        return Track(
            [0.0, 1.8, 4.3, 6.0, 8.0],
            [Transform.euler(0.0, 0.0, 0.0, angle).rotation for angle in angles],
            "rotation",
        );
    }
    return Clip(
        8.0,
        rotations={
            "Main": trim([-0.23, -0.45, -0.16, -0.32, -0.23]),
            "Jib": trim([0.16, 0.26, 0.12, 0.3, 0.16]),
        },
    );
}

impl Patrol.local_pose(seconds: float) -> list[Transform] {
    local = self.rig.sample(self.trim, seconds);
    strength = 0.76 + 0.24 * math.sin(seconds * 0.8);
    return self.rig.blend(self.rig.rest, local, strength);
}

impl Patrol.palette(seconds: float) -> list[f32] {
    return self.rig.palette(self.local_pose(seconds), self.pose(seconds));
}

impl Patrol.chart {
    if self.waypoints {
        return;
    }
    points: list[Point] = [];
    chart: list[int] = [];
    water: list[bool] = [];
    for j in range(101) {
        for i in range(77) {
            water.append(coast_height(-19.0 + i * 0.5, -23.0 + j * 0.5) < -0.55);
        }
    }
    for j in range(45) {
        for i in range(33) {
            n = len(points);
            points.append((float(i - 16), float(j - 20)));
            if i < 32 and j < 44 {
                clear = True;
                for row in range(2 * j + 2, 2 * j + 13) {
                    at = row * 77 + 2 * i + 2;
                    if not all(water[at:at + 11]) {
                        clear = False;
                        break;
                    }
                }
                if clear {
                    chart.extend([n, n + 1, n + 34, n, n + 34, n + 33]);
                }
            }
        }
    }
    sea = NavMesh(points, chart);
    self.faces = len(sea.faces);
    start = (-5.0, -15.0);
    path = [start];
    for end in [(8.0, -15.0), (9.0, 17.0), (-6.0, 19.0), start] {
        leg = sea.route(path[-1], end);
        if not leg {
            raise ValueError(f"no water route from {path[-1]} to {end}");
        }
        path.extend(leg[1:]);
    }
    self.waypoints = path;
    self.extent = max([math.hypot(x, z, 0.232) for (x, z) in path]);
    self.lengths = [0.0];
    for i in range(1, len(path)) {
        a = path[i - 1];
        b = path[i];
        self.total += math.hypot(b[0] - a[0], b[1] - a[1]);
        self.lengths.append(self.total);
    }
}

impl Patrol.position(along: float) -> Point {
    d = along % self.total;
    for i in range(1, len(self.lengths)) {
        if d < self.lengths[i] {
            a = self.waypoints[i - 1];
            b = self.waypoints[i];
            t = (d - self.lengths[i - 1]) / (self.lengths[i] - self.lengths[i - 1]);
            return (a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1]));
        }
    }
    return self.waypoints[0];
}

impl Patrol.pose(seconds: float) -> Transform {
    d = seconds * 1.75 + 1.0;
    (x, z) = self.position(d);
    a = self.position(d - 1.0);
    b = self.position(d + 1.0);
    yaw = math.atan2(b[0] - a[0], b[1] - a[1]);
    u = math.sin(yaw);
    v = math.cos(yaw);
    def water(side: float, forward: float) -> float {
        return float(
            waterline(
                f32(x + v * side + u * forward),
                f32(z - u * side + v * forward),
                f32(seconds),
            ),
        );
    }
    bow = water(0.0, 1.25);
    stern = water(0.0, -1.25);
    port = water(-0.45, 0.0);
    starboard = water(0.45, 0.0);
    y = (bow + stern + port + starboard) * 0.25;
    return Transform.euler(
        x, y, z, yaw, math.atan2(stern - bow, 2.5), math.atan2(starboard - port, 0.9)
    );
}

impl sail(
    mesh: Mesh,
    weights: list[list[tuple[int, float]]],
    width: float,
    height: float,
    main: bool,
) {
    canvas = Material(1.0, 0.81, 0.51, 0.75, 0.0, 0.26);
    flame = Material(0.96, 0.11, 0.027, 0.7, 0.0, 0.28);
    gold = Material(0.99, 0.48, 0.075, 0.72, 0.0, 0.3);
    for stripe in range(9) {
        paint = flame
            if main and stripe in [1, 2, 6, 7]
            else (gold if stripe == 3 else canvas);
        for k in range(11) {
            for level in range(2) {
                t = (stripe + level) / 9.0;
                s = k / 10.0;
                z = (1.0 - t) * s * width;
                x = 0.32 * (1.0 - t) * math.sin(s * math.pi);
                y = 0.74 + height * t + abs(z) * 0.08;
                n = mesh.vertex(
                    x,
                    y,
                    z,
                    -1.0,
                    -x / height,
                    0.32 * math.pi * math.cos(s * math.pi) / width,
                    paint,
                );
                pull = s * (1.0 - t);
                weights.append([(0, 1.0 - pull), (1 if main else 2, pull)]);
                if k and level {
                    mesh.triangle(n - 3, n - 2, n);
                    mesh.triangle(n - 3, n, n - 1);
                }
            }
        }
    }
}

impl launch -> Mesh {
    hull = Mesh();
    bottom = Material(0.025, 0.042, 0.068, 0.26, 0.1);
    trim = Material(0.98, 0.18, 0.02, 0.26);
    deck = Material(0.5, 0.24, 0.08, 0.54);
    spar = Material(0.18, 0.084, 0.04, 0.33);
    brass = Material(0.9, 0.46, 0.09, 0.24, 0.63);
    for k in range(49) {
        a = math.pi * k / 24;
        s = math.sin(a);
        c = math.cos(a);
        w = 0.56 * c * (1.0 - 0.36 * s);
        z = 1.7 * s;
        rail = 0.35 + 0.115 * s * s;
        n = hull.vertex(0.55 * w, -0.39, 0.64 * z, c, -0.42, 0.4 * s, bottom);
        hull.vertex(w, rail - 0.08, z, c, -0.22, 0.4 * s, bottom);
        hull.vertex(w, rail - 0.08, z, c, 0.0, 0.4 * s, trim);
        hull.vertex(w, rail, z, c, 0.0, 0.4 * s, trim);
        hull.vertex(w, rail, z, 0.0, 1.0, 0.0, deck);
        if k {
            for m in [n, n + 2] {
                hull.triangle(m - 5, m - 4, m);
                hull.triangle(m, m - 4, m + 1);
            }
            if k > 1 {
                hull.triangle(4, n - 1, n + 4);
            }
        }
    }
    hull.frustum(0.0, 0.32, 0.0, 0.046, 0.025, 3.7, spar, 8);
    hull.frustum(0.0, 3.99, 0.0, 0.062, 0.044, 0.09, brass, 8);
    weights = [[(0, 1.0)] for i in range(len(hull.points) // 4)];
    sail(hull, weights, -1.54, 3.12, True);
    sail(hull, weights, 1.37, 2.56, False);
    hull.bind(weights);
    return hull;
}
