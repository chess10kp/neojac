impl Basin.open {
    r: any = self.engine;
    self.space = new(r.World, {"x": 0, "y": -9.81, "z": 0});
    self.space.timestep = 1 / 60;
    self.queue = new(r.EventQueue, True);
    self.shapes = new(Map);
    c: any = r["ColliderDesc"];
    self.hull = self.body("launch", 0, 0, 21, c.cuboid(0.61, 0.24, 1.19), True);
    self.freight = self.body("freight", 0, 0, 9, c.cuboid(0.54, 0.54, 0.54), True);
    self.body("cape", 14, 0, -13, c.cylinder(2, 4.4), False);
    for direction in [-1, 1] {
        self.body(
            "west" if direction < 0 else "east",
            direction * 33,
            0,
            0,
            c.cuboid(1, 3, 32),
            False,
        );
    }
    self.terrain();
}

impl Basin.body(
    id: str, x: float, y: float, z: float, shape: any, mobile: bool
) -> any {
    r: any = self.engine;
    desc: any = r["RigidBodyDesc"].dynamic() if mobile else r["RigidBodyDesc"].fixed();
    desc.setTranslation(x, y, z);
    if mobile {
        desc.setCcdEnabled(True).setCanSleep(False).setAngularDamping(1.8);
        if id == "launch" {
            shape.setActiveEvents(r.ActiveEvents.COLLISION_EVENTS);
        } else {
            desc.setLinearDamping(0.8);
        }
    }
    body: any = self.space.createRigidBody(desc);
    collider: any = self.space.createCollider(
        shape.setDensity(450).setRestitution(0.12).setFriction(0.35), body
    );
    self.shapes.set(collider.handle, id);
    return body;
}

impl Basin.close {
    self.queue.free();
    self.space.free();
}

impl Basin.restore(data: any, tiles: dict[str, float]) {
    self.tiles = tiles.copy();
    self.zone = "";
    next_space: any = self.engine["World"].restoreSnapshot(data);
    hull: any = next_space.getRigidBody(self.hull.handle);
    freight: any = next_space.getRigidBody(self.freight.handle);
    self.space.free();
    self.space = next_space;
    self.hull = hull;
    self.freight = freight;
    self.queue.clear();
}

impl Basin.lift(
    body: any, half_width: float, half_length: float, seconds: float
) -> float {
    p: any = body.translation();
    q: any = body.rotation();
    v: any = body.linvel();
    omega: any = body.angvel();
    mass = body.mass();
    wet = 0.0;
    body.resetForces(True);
    body.resetTorques(True);
    for i in [-1, 1] {
        for j in [-1, 1] {
            a = half_width * i;
            b = half_length * j;
            dx = a * (1 - 2 * (q.y * q.y + q.z * q.z))
                + 2 * b * (q.x * q.z + q.w * q.y);
            dy = 2 * (a * (q.x * q.y + q.w * q.z) + b * (q.y * q.z - q.w * q.x));
            dz = 2 * a * (q.x * q.z - q.w * q.y)
                + b * (1 - 2 * (q.x * q.x + q.y * q.y));
            x = p.x + dx;
            z = p.z + dz;
            water = 0.06 * Math.sin(-2 * z + seconds * 1.6 + x * 0.62)
                + 0.052 * Math.cos(x * 1.34 + seconds);
            immersion = water - p.y - dy;
            wet += Math.max(0, Math.min(1, (immersion + 0.24) / 0.14)) / 4;
            rate = v.y + omega.z * dx - omega.x * dz;
            buoyancy = Math.max(0, Math.min(25, 9.81 + 39 * immersion - 6 * rate))
                if immersion > -0.25
                else 0;
            body.addForceAtPoint(
                {"x": 0, "y": mass * buoyancy / 4, "z": 0},
                {"x": x, "y": p.y + dy, "z": z},
                True,
            );
        }
    }
    return wet;
}

impl Basin.heading -> float {
    q: any = self.hull.rotation();
    return -Math.atan2(2 * (q.w * q.y + q.x * q.z), 1 - 2 * (q.y * q.y + q.x * q.x));
}

impl Basin.sail(turn: int, power: int, tick: int) {
    self.terrain();
    immersed = self.lift(self.hull, 0.58, 1.1, tick / 60);
    self.lift(self.freight, 0.48, 0.48, tick / 60);
    angle = self.heading();
    v: any = self.hull.linvel();
    rate: any = self.hull.angvel();
    m = self.hull.mass();
    self.hull.addForce(
        {
            "x": (Math.sin(angle) * power * 6 * immersed - v.x) * 5 * m,
            "y": 0,
            "z": (-Math.cos(angle) * power * 6 * immersed - v.z) * 5 * m,
        },
        True,
    );
    self.hull.addTorque(
        {"x": 0, "y": (-2.15 * turn * immersed - rate.y) * 9 * m, "z": 0}, True
    );
    self.space.step(self.queue);
    self.queue.drainCollisionEvents(
        lambda (a: float, b: float, began: bool) {
            self.hit(a, b, began, tick, Math.hypot(v.x, v.z));
        },
    );
}

impl Basin.hit(a: float, b: float, started: bool, tick: int, speed: float) {
    if started {
        handle = b if self.shapes.get(a) == "launch" else a;
        other: str = self.shapes.get(handle) if self.shapes.has(handle) else "rim";
        self.contacts.append(Contact(tick=tick, other=other, speed=speed));
    }
}

impl Basin.inspect -> any {
    return {
        "bodies": self.space.bodies.len(),
        "colliders": self.space.colliders.len(),
        "tiles": len(self.tiles),
        "contacts": [
            {"tick": contact.tick, "id": contact.other, "speed": contact.speed}
            for contact in self.contacts
        ],
    };
}

impl Basin.terrain {
    hull: any = self.hull.translation();
    cargo: any = self.freight.translation();
    cx = cell_at(hull.x);
    cz = cell_at(hull.z);
    fx = cell_at(cargo.x);
    fz = cell_at(cargo.z);
    zone = cell_id(cx, cz) + ":" + cell_id(fx, fz);
    if zone == self.zone {
        return;
    }
    self.zone = zone;
    next_map: dict[str, float] = {};
    for pos in [[cx, cz], [fx, fz]] {
        for x in range(pos[0] - 1, pos[0] + 2) {
            for z in range(pos[1] - 1, pos[1] + 2) {
                key = cell_id(x, z);
                if key in next_map {
                    continue;
                }
                if key in self.tiles {
                    next_map[key] = self.tiles[key];
                } else {
                    data: any = ground(x, z, FINE);
                    shape: any = self.engine["ColliderDesc"].heightfield(
                        FINE, FINE, data, {"x": SPAN, "y": 1, "z": SPAN}
                    );
                    shape.setTranslation(x * SPAN, 0, z * SPAN);
                    tile: any = self.space.createCollider(shape);
                    next_map[key] = tile.handle;
                }
            }
        }
    }
    for (id, handle) in self.tiles.items() {
        if id not in next_map {
            self.space.removeCollider(self.space.getCollider(handle), False);
        }
    }
    self.tiles = next_map;
}
