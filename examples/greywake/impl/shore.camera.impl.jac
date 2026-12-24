impl Harbor.home {
    self.aim.set(3, 3, -8);
    self.radius = 38;
    self.pitch = 0.12;
    self.azimuth = -0.12;
    self.view = "Orbit";
}

impl Harbor.pose -> any {
    return {
        "mode": self.view,
        "center": self.aim.toArray(),
        "distance": self.radius,
        "pitch": self.pitch,
        "azimuth": self.azimuth,
    };
}

impl Harbor.valid_pose(p: any) -> bool {
    if not p {
        return False;
    }
    center: any = getattr(p, "center", None);
    return getattr(p, "mode", None) in ["Orbit", "Player", "Map", "Fly", "Dolly"]
        and Array.isArray(center)
        and center.length == 3
        and all([window.Number.isFinite(v) for v in center])
        and all([
            window.Number.isFinite(getattr(p, key, None))
            for key in ["distance", "pitch", "azimuth"]
        ]);
}

impl Harbor.restore(p: any) {
    if self.valid_pose(p) {
        self.aim.fromArray(p["center"]);
        self.radius = Math.max(2, Math.min(180, p["distance"]));
        self.pitch = p["pitch"];
        self.azimuth = p["azimuth"];
        self.view = p["mode"];
    }
}

impl Harbor.bounds -> any {
    item: any = self.items.get(self.chosen);
    item.updateWorldMatrix(True, True);
    bounds: any = new(self.api.Box3);
    for part in item.children {
        if part is not self.beam {
            bounds.expandByObject(part);
        }
    }
    return bounds;
}

impl Harbor.frame_item {
    bounds: any = self.bounds();
    bounds.getCenter(self.aim);
    self.radius = Math.max(
        3.5, Math.min(80, bounds.getSize(new(self.api.Vector3)).length() * 1.55)
    );
    self.pitch = 0.24;
    self.view = "Orbit";
}

impl Harbor.select_at(x: float, y: float) {
    ray: any = new(self.api.Raycaster);
    ray.setFromCamera({"x": x, "y": y}, self.camera);
    for hit in ray.intersectObjects(Array.from(self.items.values()), True) {
        obj_hit: any = hit.object;
        if not obj_hit.visible or obj_hit is self.beam.children[0] {
            continue;
        }
        while obj_hit and not getattr(obj_hit.userData, "id", None) {
            obj_hit = obj_hit.parent;
        }
        if obj_hit and obj_hit.visible {
            self.chosen = obj_hit.userData.id;
            self.layers();
            return;
        }
    }
}

impl Harbor.layers {
    for cell in self.cells.values() {
        cell.mesh.material = self.surface(cell.steps);
    }
    for item in Array.from(self.items.values()) {
        item.visible = not self.isolated or item.userData.id == self.chosen;
        for part in item.children {
            if getattr(part, "material", None) {
                part.material.wireframe = self.layer == "Wireframe"
                    or (self.layer == "Streaming" and item is self.region);
            }
        }
    }
}

impl Harbor.physics {
    b = self.trip.basin;
    self.sail.position.copy(b.hull.translation());
    self.sail.quaternion.copy(b.hull.rotation());
    self.crate.position.copy(b.freight.translation());
    self.crate.quaternion.copy(b.freight.rotation());
    self.collisions.visible = self.layer == "Physics" and not self.isolated;
    if self.collisions.visible {
        lines: any = b.space.debugRender();
        geom: any = self.collisions.geometry;
        positions: any = geom.getAttribute("position");
        if not positions or positions.array.length != lines.vertices.length {
            geom.dispose();
            geom.setAttribute(
                "position", new(self.api.BufferAttribute, lines.vertices, 3)
            );
        } else {
            positions.array.set(lines.vertices);
            positions.needsUpdate = True;
        }
    }
}

impl Harbor.draw {
    p = self.trip;
    seconds = self.ticks / 60;
    self.physics();
    self.glide(seconds);
    self.beam.rotation.y = seconds * Math.PI / 8;
    self.seconds.value = seconds;
    for i in range(len(p.route)) {
        buoy: any = self.items.get(f"mark{i}");
        ring: any = buoy.children[buoy.children.length - 1];
        ring.visible = i <= p.lit;
        ring.material.color.set("#60e6b4" if i < p.lit else "#ffbd45");
    }
    if self.view == "Player" {
        self.camera.position.set(
            p.x - 6 * Math.sin(p.yaw), 3.4, p.z + 6 * Math.cos(p.yaw)
        );
        self.camera.lookAt(p.x + 4 * Math.sin(p.yaw), 0.55, p.z - 4 * Math.cos(p.yaw));
    } elif self.view == "Dolly" {
        t = (self.ticks % 960) / 960;
        a = Math.PI * 2 * t;
        r = 25 + 13 * Math.cos(a);
        self.camera.position.set(
            14 - r * Math.sin(a), 8 + 3 * Math.sin(a), -13 + r * Math.cos(a)
        );
        self.camera.lookAt(14, 5, -13);
    } elif self.view == "Map" {
        self.camera.position.set(0, 87, 0.001);
        self.camera.lookAt(0, 0, 0);
    } else {
        r = self.radius * Math.cos(self.pitch);
        self.camera.position.set(
            self.aim.x + r * Math.sin(self.azimuth),
            self.aim.y + self.radius * Math.sin(self.pitch),
            self.aim.z + r * Math.cos(self.azimuth),
        );
        self.camera.lookAt(self.aim);
    }
    self.stream();
    self.outline.visible = self.layer == "Bounds";
    if self.outline.visible {
        self.outline.box.copy(self.bounds());
    }
    self.render();
}

impl Harbor.describe -> list[any] {
    result: list[any] = [];
    for item in Array.from(self.items.values()) {
        count = 0;
        mats: list[str] = [];
        finishes: list[any] = [];
        known: any = new(Set);
        storage = 0;
        pieces: list[any] = [];
        item.traverse(lambda (mesh: any) { pieces.append(mesh); });
        for part in pieces {
            if getattr(part, "geometry", None) {
                geo: any = part.geometry;
                if not known.has(geo) {
                    known.add(geo);
                    if geo.index {
                        storage += geo.index.array.byteLength;
                    }
                    for attr in Object.values(geo.attributes) {
                        storage += attr.array.byteLength;
                    }
                }
                count += int(
                    (geo.index.count if geo.index else geo.attributes.position.count)
                        / 3,
                )
                    * (getattr(part, "count", 1) or 1);
                color: any = getattr(part.material, "color", None);
                label: str = "#" + color.getHexString()
                    if color
                    else part.material.type;
                if label not in mats {
                    mats.append(label);
                    finishes.append({
                        "type": part.material.type,
                        "roughness": getattr(part.material, "roughness", None),
                        "metalness": getattr(part.material, "metalness", None),
                    });
                }
            }
        }
        meta: any = item.userData;
        result.append({
            "id": meta.id,
            "name": item.name,
            "kind": meta.kind,
            "region": meta.region,
            "behavior": meta.behavior,
            "position": item.position.toArray(),
            "triangles": count,
            "materials": mats,
            "buffers": storage,
            "finishes": finishes,
            "rig": {
                "clip": self.wingbeat.getClip().name,
                "time": self.wingbeat.time,
                "duration": self.wingbeat.getClip().duration,
                "joints": [
                    {
                        "name": bone.name,
                        "parent": self.wings.skeleton.bones.indexOf(bone.parent),
                        "position": bone.position.toArray(),
                        "rotation": bone.quaternion.toArray(),
                    }
                    for bone in self.wings.skeleton.bones
                ],
            }
                if item is self.gull
                else None,
            "file": "impl/shore.flight.impl.jac"
                if item is self.gull
                else "impl/shore.stream.impl.jac"
                    if item is self.region
                    else "impl/shore.sky.impl.jac"
                        if meta.id == "sea"
                        else "impl/shore.impl.jac",
        });
    }
    return result;
}
