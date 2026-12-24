impl Harbor.flight {
    t: any = self.api;
    bird: any = self.group(
        "gull",
        "Herring gull",
        "Skeletal mesh",
        "Channel",
        0,
        0,
        0,
        "A four-joint wing cycle alternates with a glide over the channel.",
    );
    self.gull = bird;
    body: any = self.solid(
        bird, new(t.SphereGeometry, 0.14, 12, 8), "#f5efe4", 0, 0, 0
    );
    body.scale.set(0.74, 0.77, 2.45);
    self.solid(bird, new(t.SphereGeometry, 0.092, 10, 8), "#fff7e9", 0, 0.082, -0.285);
    bill: any = self.solid(
        bird, new(t.ConeGeometry, 0.032, 0.135, 8), "#ffb943", 0, 0.069, -0.417
    );
    bill.rotation.x = -Math.PI / 2;
    tail: any = self.solid(
        bird, new(t.ConeGeometry, 0.14, 0.29, 6), "#ebeced", 0, 0, 0.33
    );
    tail.rotation.x = -Math.PI / 2;
    tail.scale.z = 0.14;
    vertices: list[float] = [];
    joints: list[int] = [];
    weights: list[float] = [];
    indices: list[int] = [];
    bones: list[any] = [];
    tracks: list[any] = [];
    for side in [-1, 1] {
        self.solid(
            bird,
            new(t.SphereGeometry, 0.016, 6, 4),
            "#162032",
            0.084 * side,
            0.098,
            -0.306,
        );
        base = len(bones);
        arm: any = new(t.Bone);
        wrist: any = new(t.Bone);
        arm.name = "Left" if side < 0 else "Right";
        wrist.name = arm.name + "Tip";
        wrist.position.x = side * 0.42;
        arm.add(wrist);
        bones.append(arm);
        bones.append(wrist);
        for (k, x) in enumerate([0.03, 0.28, 0.42, 0.56, 0.93]) {
            weight = [0.0, 0.0, 0.45, 1.0, 1.0][k];
            for rib in [-1, 1] {
                z = [0.0, 0.03, -0.04, -0.02, 0.23][k]
                    + rib * [0.14, 0.12, 0.124, 0.1, 0.003][k];
                vertices.extend([x * side, 0.06 - 0.33 * abs(x - 0.42), z]);
                joints.extend([base, base + 1, 0, 0]);
                weights.extend([1 - weight, weight, 0.0, 0.0]);
            }
            if k {
                i = len(vertices) // 3 - 4;
                indices.extend([i, i + 1, i + 2, i + 2, i + 1, i + 3]);
            }
        }
        for bone in [arm, wrist] {
            angles = [0.22, 0.64, 0.05, -0.46, 0.22, 0.64, 0.05, -0.46, 0.22, 0.22]
                if bone is arm
                else [
                    -0.32, -0.61, -0.07, 0.18, -0.32, -0.61, -0.07, 0.18, -0.32, -0.32,
                ];
            tracks.append(
                new(
                    t.NumberKeyframeTrack,
                    bone.name + ".rotation[z]",
                    [0, 0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.05, 1.2, 2],
                    [a * side for a in angles],
                ),
            );
        }
    }
    geo: any = new(t.BufferGeometry);
    geo.setIndex(indices);
    geo.setAttribute("position", new(t.Float32BufferAttribute, vertices, 3));
    geo.setAttribute("skinIndex", new(t.Uint16BufferAttribute, joints, 4));
    geo.setAttribute("skinWeight", new(t.Float32BufferAttribute, weights, 4));
    geo.computeVertexNormals();
    wings: any = new(
        t.SkinnedMesh,
        geo,
        new(
            t.MeshStandardMaterial,
            {"color": "#ccdae6", "side": t.DoubleSide, "flatShading": True},
        ),
    );
    bird.add(wings);
    wings.add(bones[0], bones[2]);
    wings.bind(new(t.Skeleton, bones));
    self.wings = wings;
    self.motion = new(t.AnimationMixer, wings);
    self.wingbeat = self.motion.clipAction(new(t.AnimationClip, "Wingbeat", 2, tracks));
    self.wingbeat.play();
}

impl Harbor.glide(seconds: float) {
    a = seconds * Math.PI / 8;
    self.gull.position.set(
        4 + 8 * Math.cos(a), 6 + 0.55 * Math.sin(2 * a), -4 + 8 * Math.sin(a)
    );
    self.gull.rotation.y = Math.PI - a;
    self.gull.rotation.z = -0.19;
    self.motion.setTime(seconds);
    self.gull.updateWorldMatrix(True, True);
    self.wings.computeBoundingBox();
    self.wings.computeBoundingSphere();
}
