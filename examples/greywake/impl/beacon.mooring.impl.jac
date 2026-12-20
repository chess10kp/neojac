impl Mooring.sample(position: float, hz: int) -> Motion {
    tick = int(position);
    fraction = position - tick;
    last = tick + int(fraction > 0.0);
    if not self.states {
        start = Transform(0.7, 0.04, -20.0);
        self.body = self.scene.add(Shape.cylinder(0.6, 0.32), start, mass=340.0);
        self.scene.distance(
            self.body,
            (start.x, -0.28, start.z),
            (start.x, -3.2, start.z),
            3.05,
            frequency=1.8,
        );
        self.states.append(self.scene.state(self.body));
    }
    dt = 1.0 / hz;
    while len(self.states) <= last {
        pose = self.states[-1].pose;
        x = f32(pose.x);
        z = f32(pose.z);
        t = f32((len(self.states) - 1) * dt);
        spacing = f32(0.3125);
        h = float(waterline(x, z, t));
        dx = float(spectrum(x, z, t, spacing, spacing, f32(0), f32(1), f32(0)));
        dz = float(spectrum(x, z, t, spacing, spacing, f32(0), f32(0), f32(1)));
        vertical = (float(waterline(x, z, t + f32(dt))) - h) / dt;
        self.scene.buoyancy(
            self.body,
            (pose.x, h, pose.z),
            (-dx, 1.0, -dz),
            dt,
            ratio=2.18,
            linear=1.8,
            angular=1.2,
            fluid_velocity=(0.0, vertical, 0.0),
        );
        self.scene.tick(dt);
        self.states.append(self.scene.state(self.body));
    }
    return self.states[tick].blend(self.states[last], fraction);
}

impl marker -> Mesh {
    mesh = Mesh();
    paint = Material(0.83, 0.046, 0.014, roughness=0.28, metal=0.24);
    ivory = Material(0.94, 0.89, 0.71, roughness=0.4);
    steel = Material(0.085, 0.105, 0.13, roughness=0.31, metal=0.86);
    lens = Material(1.0, 0.083, 0.018, roughness=0.18, emission=12.0);
    mesh.frustum(0.0, -0.32, 0.0, 0.29, 0.6, 0.26, steel);
    mesh.frustum(0.0, -0.06, 0.0, 0.6, 0.6, 0.25, paint);
    mesh.frustum(0.0, 0.19, 0.0, 0.61, 0.61, 0.055, steel);
    mesh.frustum(0.0, 0.245, 0.0, 0.59, 0.46, 0.075, paint);
    mesh.frustum(0.0, 0.32, 0.0, 0.35, 0.28, 0.19, paint);
    mesh.frustum(0.0, 0.51, 0.0, 0.28, 0.21, 0.19, ivory);
    mesh.frustum(0.0, 0.7, 0.0, 0.21, 0.19, 0.08, paint);
    for k in range(4) {
        angle = k * math.pi / 2.0 + 0.785;
        mesh.frustum(
            0.128 * math.sin(angle),
            0.78,
            0.128 * math.cos(angle),
            0.024,
            0.018,
            0.51,
            paint,
            sides=8,
        );
    }
    mesh.frustum(0.0, 1.29, 0.0, 0.208, 0.208, 0.062, paint);
    mesh.frustum(0.0, 1.352, 0.0, 0.145, 0.145, 0.05, steel);
    mesh.frustum(0.0, 1.402, 0.0, 0.117, 0.104, 0.17, lens);
    mesh.frustum(0.0, 1.572, 0.0, 0.14, 0.052, 0.06, steel);
    return mesh;
}
