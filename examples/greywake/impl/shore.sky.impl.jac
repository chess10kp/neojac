impl Harbor.sky {
    t: any = self.api;
    sky: any = t.wgslFn("""fn horizon(ray: vec3f) -> vec3f {
    let v = normalize(ray);
    let h = clamp(v.y, 0., 1.);
    let d = length(v - normalize(vec3f(-.235, .117, -1.)));
    var sky = mix(vec3f(1.,.755,.52), vec3f(.27,.49,.66), smoothstep(0.,.32,h));
    sky = mix(sky, vec3f(.048,.14,.28),smoothstep(.22,.81,h));
    sky += vec3f(.31,.23,.11) * exp(-4.5*d);
    return mix(sky, vec3f(1.,.98,.83), 1.-smoothstep(.038,.039,d));
}""");
    finish: any = new(
        t.MeshBasicNodeMaterial, {"side": t.BackSide, "depthWrite": False, "fog": False}
    );
    finish.colorNode = t.sRGBTransferEOTF(sky(t.positionGeometry));
    self.dome = new(t.Mesh, new(t.SphereGeometry, 420, 48, 32), finish);
    self.scene.add(self.dome);
}

impl Harbor.ocean {
    t: any = self.api;
    sea: any = self.group(
        "sea",
        "Inlet",
        "Water",
        "Channel",
        0,
        0,
        0,
        "Wind waves and the setting sun reflect across the inlet.",
    );
    waves: any = t.wgslFn("""fn swell(q: vec3f, s: f32) -> vec3f {
    let h = sin(q.y * 2. + s * 1.6 + q.x * .62) * .06 + .052 * cos(q.x * 1.34 + s);
    return q + vec3f(0., 0., h);
}""");
    reflection: any = t.wgslFn("""fn inlet(p: vec3f, camera: vec3f, s: f32) -> vec3f {
    let eye = normalize(camera-p);
    let a = p.z * 4.5 + 1.5 * sin(p.x*1.1 + s) + s * 2.;
    let b = sin(p.x * 2.4 + p.z * 7.3 - s) * .33 + sin(p.z * 15. + .71*p.x + s) * .16;
    let c = sin(a + b*2.)*.4 + b;
    let n = normalize(vec3f(.045*sin(p.x+3.*b),1.,c*.18));
    let refl = reflect(-eye,n);
    let glint = dot(refl,normalize(vec3f(-.235,.117,-1.)));
    var col = mix(vec3f(.036,.18,.24),vec3f(.37,.58,.65),clamp(.48+c-eye.y,0.,1.));
    col += vec3f(.9,.52,.21) * pow(max(0.,glint),65.);
    col += vec3f(1.,.88,.65) * smoothstep(.996,.999,glint);
    return mix(col, vec3f(.94,.74,.55), smoothstep(36.,115.,distance(camera,p)));
}""");
    self.seconds = t.uniform(0.0);
    finish: any = new(t.MeshBasicNodeMaterial, {"fog": False});
    finish.positionNode = waves(t.positionGeometry, self.seconds);
    finish.colorNode = t.sRGBTransferEOTF(
        reflection(t.positionWorld, t.cameraPosition, self.seconds)
    );
    self.water = new(t.Mesh, new(t.PlaneGeometry, 420, 420, 168, 168), finish);
    self.water.rotation.x = -Math.PI / 2;
    sea.add(self.water);
}
