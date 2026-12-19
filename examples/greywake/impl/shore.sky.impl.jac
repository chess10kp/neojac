impl Harbor.sky {
    t: any = self.api;
    dome: any = new(
        t.Mesh,
        new(t.SphereGeometry, 420, 48, 32),
        new(
            t.ShaderMaterial,
            {
                "side": t.BackSide,
                "depthWrite": False,
                "vertexShader": """varying vec3 ray;
void main() {
    ray = position;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.);
}""",
                "fragmentShader": """varying vec3 ray;
void main() {
    vec3 v = normalize(ray);
    float h = clamp(v.y, 0., 1.);
    float d = length(v - normalize(vec3(-.235, .117, -1.)));
    vec3 sky = mix(vec3(1.,.755,.52), vec3(.27,.49,.66), smoothstep(.0,.32,h));
    sky = mix(sky, vec3(.048,.14,.28),smoothstep(.22,.81,h));
    sky += vec3(.31,.23,.11) * exp(-4.5*d);
    sky = mix(sky, vec3(1.,.98,.83), 1.-smoothstep(.038,.039,d));
    gl_FragColor = vec4(sky,1.);
}""",
            },
        ),
    );
    self.dome = dome;
    self.scene.add(dome);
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
    self.water = new(
        t.Mesh,
        new(t.PlaneGeometry, 420, 420, 168, 168),
        new(
            t.ShaderMaterial,
            {"uniforms": {"seconds": {"value": 0.0}}, "vertexShader": """varying vec3 p;
uniform float seconds;
void main() {
    vec3 q = position;
    vec3 world = (modelMatrix * vec4(q, 1.)).xyz;
    q.z += sin(-world.z * 2. + seconds * 1.6 + world.x * .62) * .06
        + .052 * cos(world.x * 1.34 + seconds);
    p = (modelMatrix * vec4(q, 1.)).xyz;
    gl_Position = projectionMatrix * viewMatrix * vec4(p,1.);
}""", "fragmentShader": """varying vec3 p;
uniform float seconds;
void main() {
    vec3 eye = normalize(cameraPosition-p);
    float s = seconds;
    float a = p.z * 4.5 + 1.5 * sin(p.x*1.1 + s) + s * 2.;
    float b = sin(p.x * 2.4 + p.z * 7.3 - s) * .33 + sin(p.z * 15. + .71*p.x + s) * .16;
    float c = sin(a + b*2.)*.4 + b;
    vec3 n = normalize(vec3(.045*sin(p.x+3.*b),1.,c*.18));
    vec3 refl = reflect(-eye,n);
    float glint = dot(refl,normalize(vec3(-.235,.117,-1.)));
    vec3 col = mix(vec3(.036,.18,.24),vec3(.37,.58,.65),clamp(.48+c-eye.y,0.,1.));
    col += vec3(.9,.52,.21) * pow(max(0.,glint),65.);
    col += vec3(1.,.88,.65) * smoothstep(.996,.999,glint);
    col = mix(col, vec3(.94,.74,.55), smoothstep(36.,115.,distance(cameraPosition,p)));
    gl_FragColor = vec4(col,1.);
}"""},
        ),
    );
    self.water.rotation.x = -Math.PI / 2;
    sea.add(self.water);
}
