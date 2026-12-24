impl Harbor.open(failure: any) {
    t: any = self.api;
    gpu: any = getattr(window.navigator, "gpu", None);
    if not gpu {
        raise RuntimeError("WebGPU is unavailable in this window.");
    }
    adapter: any = await gpu.requestAdapter();
    if not adapter {
        raise RuntimeError("The browser found no usable WebGPU adapter.");
    }
    timed: bool = adapter.features.has("timestamp-query");
    device: any = await adapter.requestDevice({
        "requiredFeatures": ["timestamp-query"] if timed else [],
    });
    self.graphics = renderer_info(adapter, device);
    options: any = {
        "antialias": True,
        "alpha": False,
        "device": device,
        "trackTimestamp": timed,
    };
    self.renderer = new(t.Renderer, new(t.WebGPUBackend, options), options);
    self.renderer.library = new(t.StandardNodeLibrary);
    self.renderer.onDeviceLost = lambda (event: any) {
        self.lost = True;
        box: any = document.createElement("div");
        box.id = "failure";
        box.textContent = f"WebGPU device lost. Restart Greywake to reconnect.\n"
            f"{event.message}";
        failure(box.textContent);
        document.getElementById("root").replaceChildren(box);
    };
    await self.renderer.`init();
    self.renderer.info.autoReset = False;
    self.renderer.setPixelRatio(Math.min(1.75, window.devicePixelRatio));
    self.renderer.outputColorSpace = t.SRGBColorSpace;
    self.scene = new(t.Scene);
    self.scene.background = new(t.Color, "#fbd7a8");
    self.scene.fog = new(t.FogExp2, "#f5cda0", 0.011);
    self.camera = new(t.PerspectiveCamera, 44, 1, 0.12, 700);
    self.items = new(Map);
    self.aim = new(t.Vector3);
    self.home();
    self.scene.add(new(t.HemisphereLight, "#ffeedd", "#8d9edc", 1.7));
    sun: any = new(t.DirectionalLight, "#ffd197", 3.3);
    sun.position.set(-50, 30, -35);
    self.scene.add(sun);
    self.sky();
    self.hills();
    self.tower();
    self.ocean();
    self.route();
    self.boat();
    self.flight();
    self.collisions = new(
        t.LineSegments,
        new(t.BufferGeometry),
        new(
            t.LineBasicMaterial,
            {
                "color": "#9dffdc",
                "depthTest": False,
                "transparent": True,
                "opacity": 0.86,
            },
        ),
    );
    self.collisions.frustumCulled = False;
    self.collisions.renderOrder = 10;
    self.scene.add(self.collisions);
    self.outline = new(t.Box3Helper, new(t.Box3), 0xffaa55);
    self.scene.add(self.outline);
    document.getElementById("root").append(self.renderer.domElement);
}

impl Harbor.group(
    id: str,
    title: str,
    category: str,
    region: str,
    x: float,
    y: float,
    z: float,
    behavior: str,
) -> any {
    item: any = new(self.api.Group);
    item.position.set(x, y, z);
    item.name = title;
    item.userData = {
        "id": id,
        "kind": category,
        "region": region,
        "behavior": behavior,
    };
    self.scene.add(item);
    self.items.set(id, item);
    return item;
}

impl Harbor.solid(
    parent: any, geometry: any, color: str, x: float, y: float, z: float
) -> any {
    t: any = self.api;
    mat: any = new(
        t.MeshStandardMaterial, {"color": color, "flatShading": True, "roughness": 0.84}
    );
    part: any = new(t.Mesh, geometry, mat);
    part.position.set(x, y, z);
    parent.add(part);
    return part;
}

impl Harbor.tower {
    t: any = self.api;
    island: any = self.group(
        "cape",
        "North head",
        "Terrain",
        "Headland",
        14,
        0,
        -13,
        "The rock shelf stops the launch.",
    );
    for i in range(15) {
        a = i * 2.4;
        r = 2.8 if i > 0 else 0.0;
        rock: any = self.solid(
            island,
            new(t.DodecahedronGeometry, 1.8, 0),
            "#424451" if i % 2 else "#363e50",
            Math.cos(a) * r,
            0,
            Math.sin(a) * r,
        );
        rock.scale.set(1.12, 1.1 + 0.28 * Math.sin(i), 1);
    }
    house: any = self.group(
        "light",
        "Beacon",
        "Lighthouse",
        "Headland",
        14,
        1.5,
        -13,
        "The rotating lens marks the harbor entrance.",
    );
    for i in range(4) {
        self.solid(
            house,
            new(t.CylinderGeometry, 1.24 - i * 0.12, 1.36 - i * 0.12, 1.8, 16),
            "#f4dab4" if i % 2 == 0 else "#b4372c",
            0,
            0.9 + 1.8 * i,
            0,
        );
    }
    self.solid(
        house, new(t.CylinderGeometry, 1.42, 1.18, 0.35, 16), "#253341", 0, 7.3, 0
    );
    self.lens = self.solid(
        house, new(t.CylinderGeometry, 0.85, 0.85, 1.5, 12), "#ffd082", 0, 8.2, 0
    );
    self.lens.material.emissive.set("#ffc36a");
    for i in range(8) {
        self.solid(
            house,
            new(t.BoxGeometry, 0.075, 1.55, 0.075),
            "#252643",
            0.88 * Math.sin(i * Math.PI / 4),
            8.2,
            0.88 * Math.cos(i * Math.PI / 4),
        );
    }
    self.solid(house, new(t.ConeGeometry, 1.38, 1.0, 12), "#293949", 0, 9.42, 0);
    self.solid(
        house, new(t.CylinderGeometry, 0.025, 0.04, 1.1, 6), "#151f30", 0, 10.29, 0
    );
    self.beam = new(t.Group);
    self.beam.position.y = 8.2;
    house.add(self.beam);
    cone: any = new(
        t.Mesh,
        new(t.ConeGeometry, 2.65, 36, 32, 1, True),
        new(
            t.MeshBasicMaterial,
            {
                "color": "#ffde92",
                "transparent": True,
                "depthWrite": False,
                "opacity": 0.045,
                "blending": t.AdditiveBlending,
            },
        ),
    );
    cone.rotation.z = -Math.PI / 2;
    cone.position.x = -18;
    self.beam.add(cone);
    cabin: any = self.group(
        "cabin",
        "Keeper’s lodge",
        "Building",
        "Headland",
        16.4,
        2,
        -12,
        "A landmark on the east side of the dock.",
    );
    self.solid(cabin, new(t.BoxGeometry, 2.4, 1.8, 2.5), "#e19760", 0, 0.55, 0);
    roof: any = self.solid(
        cabin, new(t.ConeGeometry, 2.15, 1.45, 4), "#572d35", 0, 2.08, 0
    );
    roof.rotation.y = Math.PI / 4;
    for i in [-1, 1] {
        pane: any = self.solid(
            cabin, new(t.BoxGeometry, 0.42, 0.63, 0.04), "#ffd98d", i * 0.62, 0.57, 1.26
        );
        pane.material.emissive.set("#ffc54e");
    }
}

impl Harbor.hills {
    t: any = self.api;
    self.region = self.group(
        "rim",
        "Outer islands",
        "Landscape",
        "Horizon",
        0,
        0,
        0,
        "The archipelago streams around the camera at three levels of detail.",
    );
    self.ground_finish = new(
        t.MeshStandardMaterial,
        {"color": "#273f52", "flatShading": True, "roughness": 0.92},
    );
    for tint in ["#97cdaa", "#849fbb", "#686b84"] {
        self.levels.append(
            new(
                t.MeshStandardMaterial,
                {"color": tint, "flatShading": True, "wireframe": True},
            ),
        );
    }
    for sign in [-1, 1] {
        bank: any = self.group(
            "west" if sign < 0 else "east",
            "West pines" if sign < 0 else "East pines",
            "Forest",
            "Horizon",
            sign * 39,
            0,
            0,
            "Coastal pines outside the navigation boundary.",
        );
        geo: any = new(t.ConeGeometry, 1, 1, 7);
        forest: any = new(
            t.InstancedMesh,
            geo,
            new(t.MeshStandardMaterial, {"color": "#14373a", "flatShading": True}),
            360,
        );
        bank.add(forest);
        dummy: any = new(t.Object3D);
        for i in range(12) {
            h = 3.4 + 1.5 * Math.sin(i * 2.48);
            stone: any = self.solid(
                bank, new(t.DodecahedronGeometry, 1, 0), "#374855", 0, 0, i * 6 - 34
            );
            stone.scale.set(7, h, 8);
            for k in range(30) {
                n = i * 30 + k;
                height = 2.8 + 1.9 * Math.sin(431 * n);
                dummy.position.set(
                    Math.cos(n * 13.1) * 4.2,
                    h * 0.63 + height * 0.45,
                    i * 6 - 34 + Math.sin(n * 43.1) * 3,
                );
                dummy.scale.set(0.7, height, 0.7);
                dummy.updateMatrix();
                forest.setMatrixAt(n, dummy.matrix);
            }
        }
    }
}

impl Harbor.route {
    t: any = self.api;
    for i in range(len(self.trip.route)) {
        point = self.trip.route[i];
        dock = i == len(self.trip.route) - 1;
        buoy: any = self.group(
            f"mark{i}",
            point.name,
            "Dock" if dock else "Buoy",
            "Channel",
            point.x,
            0,
            point.z,
            "Enter the marked circle in order to advance.",
        );
        if dock {
            for k in range(12) {
                self.solid(
                    buoy,
                    new(t.BoxGeometry, 0.25, 0.16, 1.8),
                    "#874527",
                    k * 0.27,
                    0.32,
                    -1.6,
                );
            }
        } else {
            self.solid(
                buoy,
                new(t.CylinderGeometry, 0.13, 0.28, 0.95, 10),
                "#ce4228",
                0,
                0.45,
                0,
            );
        }
        lamp: any = self.solid(
            buoy, new(t.SphereGeometry, 0.17, 10, 7), "#ffb947", 0, 1.03, 0
        );
        lamp.material.emissive.set("#ff9334");
        ring: any = new(
            t.Mesh,
            new(t.RingGeometry, 1.97, 2.1, 64),
            new(t.MeshBasicMaterial, {"color": "#ffb953", "side": t.DoubleSide}),
        );
        ring.rotation.x = Math.PI / 2;
        ring.position.y = 0.19;
        buoy.add(ring);
    }
}

impl Harbor.boat {
    t: any = self.api;
    self.crate = self.group(
        "freight",
        "Drifting cargo",
        "Rigid body",
        "Channel",
        0,
        0,
        9,
        "The floating crate drifts under wave and contact forces. Sail into it to test "
        "collisions.",
    );
    self.solid(self.crate, new(t.BoxGeometry, 1.08, 1.08, 1.08), "#a85426", 0, 0, 0);
    for side in [-0.36, 0.36] {
        self.solid(
            self.crate, new(t.BoxGeometry, 1.1, 1.1, 0.09), "#302f38", 0, 0, side
        );
        self.solid(
            self.crate, new(t.BoxGeometry, 0.09, 1.11, 1.11), "#322d2f", side, 0, 0
        );
    }
    self.sail = self.group(
        "launch",
        "Pilot launch",
        "Player",
        "Channel",
        0,
        0,
        21,
        "Throttle and steering move the launch. Reach the buoys in order, then dock.",
    );
    hull: any = self.solid(
        self.sail, new(t.CylinderGeometry, 0.7, 0.44, 0.42, 7), "#b93820", 0, 0.17, 0
    );
    hull.scale.z = 1.95;
    self.solid(
        self.sail, new(t.BoxGeometry, 0.92, 0.5, 1.05), "#fff2d8", 0, 0.57, 0.17
    );
    self.solid(
        self.sail, new(t.BoxGeometry, 0.84, 0.26, 0.98), "#243f53", 0, 0.91, 0.17
    );
    self.solid(
        self.sail, new(t.BoxGeometry, 1.02, 0.11, 1.24), "#fff3ca", 0, 1.1, 0.17
    );
    self.solid(
        self.sail,
        new(t.CylinderGeometry, 0.018, 0.035, 0.67, 8),
        "#223247",
        0,
        1.47,
        0.21,
    );
}
