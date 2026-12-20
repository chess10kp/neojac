impl orbit(i: int, dust: tensor[f32, _, 4], dt: f32) {
    x = dust[i, 0];
    z = dust[i, 1];
    speed = dt * (f32(0.085) + math.exp(-(x * x + z * z) * f32(2.2)));
    a = math.cos(speed);
    b = math.sin(speed);
    dust[i, 0] = a * x - b * z;
    dust[i, 1] = a * z + b * x;
}

impl radiance(x: f32, rate: f32) -> f32 {
    return math.exp(-x * x * rate);
}

impl project(
    i: int,
    dust: tensor[f32, _, 4],
    pos: tensor[f32, _, 4],
    tint: tensor[f32, _, 4],
    yaw_x: f32,
    yaw_y: f32,
    pitch_x: f32,
    pitch_y: f32,
    zoom: f32,
    roll_x: f32,
    roll_y: f32,
) {
    x = dust[i, 0] * yaw_x - dust[i, 1] * yaw_y;
    z = dust[i, 1] * yaw_x + dust[i, 0] * yaw_y;
    h = dust[i, 2];
    seed = dust[i, 3];
    y = z * pitch_y + h * pitch_x;
    r2 = x * x + z * z;
    eclipse = math.exp(-r2 * f32(2.6));
    distance2 = x * x + y * y;
    front = max(f32(0.0), min(f32(1.0), f32(0.5) - z * f32(6.0)));
    visible = max(
        front, min(f32(1.0), max(f32(0.0), (distance2 - f32(0.079)) * f32(1200.0)))
    );
    scale = zoom * (f32(1.0) - z * f32(0.065));
    pos[i, 0] = (x * roll_x - y * roll_y) * f32(0.5625) * scale;
    pos[i, 1] = (y * roll_x + x * roll_y) * scale;
    pos[i, 2] = f32(0.0);
    pos[i, 3] = f32(1.0);
    blue = min(f32(1.0), max(f32(0.0), f32(0.05) + seed * f32(0.34) - x * f32(0.65)));
    hot = eclipse * f32(0.85);
    tint[i, 0] = f32(1.0) - blue * f32(0.89) + hot;
    tint[i, 1] = f32(0.21) + blue * f32(0.39) + hot;
    tint[i, 2] = f32(0.035) + blue * f32(0.94) + hot;
    tint[i, 3] = visible * (f32(0.022) + seed * seed * f32(0.15) + hot * f32(0.13));
}

impl light(i: int, tint: tensor[f32, _, 4], color: tensor[f32, _, 4]) {
    color[i, 0] = tint[i, 0];
    color[i, 1] = tint[i, 1];
    color[i, 2] = tint[i, 2];
    color[i, 3] = tint[i, 3];
}

impl quad(
    i: int, triangle: tensor[f32, _, 2], pos: tensor[f32, _, 4], uv: tensor[f32, _, 2]
) {
    pos[i, 0] = triangle[i, 0];
    pos[i, 1] = triangle[i, 1];
    pos[i, 2] = f32(0.0);
    pos[i, 3] = f32(1.0);
    uv[i, 0] = triangle[i, 0] * f32(1.7777778);
    uv[i, 1] = triangle[i, 1];
}

impl corona(
    i: int,
    uv: tensor[f32, _, 2],
    color: tensor[f32, _, 4],
    pitch_y: f32,
    zoom: f32,
    roll_x: f32,
    roll_y: f32,
    phase: f32,
) {
    x = uv[i, 0] * roll_x + uv[i, 1] * roll_y;
    y = uv[i, 1] * roll_x - uv[i, 0] * roll_y;
    radius = math.sqrt(x * x + y * y);
    limb = radius - f32(0.281) * zoom;
    outside = min(f32(1.0), max(f32(0.0), limb * f32(750.0)));
    rim = radiance(limb, f32(240000.0));
    ring = radiance(limb, f32(3800.0));
    bloom = radiance(limb, f32(78.0));
    gas = math.sin(x * f32(4.2) + phase + math.sin(y * f32(5.6))) * f32(0.009);
    haze = math.exp(-(x * x + y * y) * f32(0.5));
    sun = radiance(y, f32(7.0)) * radiance(x, f32(0.6));
    flare = radiance(y, f32(850.0)) * radiance(x, f32(0.32));
    arc = radiance(limb - f32(0.056), f32(160.0)) * (f32(0.4) + pitch_y);
    energy = rim
        + outside
            * (
                ring * f32(0.81)
                + bloom * f32(0.44)
                + arc * f32(0.47)
                + sun * f32(0.19)
                + flare * f32(0.13)
            );
    gold = min(f32(1.0), max(f32(0.0), f32(0.68) + x * f32(1.31)));
    color[i, 0] = energy * (f32(0.13) + gold * f32(0.94))
        + outside * (f32(0.012) + haze * f32(0.018) + gas);
    color[i, 1] = energy * (f32(0.61) - gold * f32(0.17))
        + outside * (f32(0.017) + haze * f32(0.034) + gas);
    color[i, 2] = energy * (f32(1.0) - gold * f32(0.88))
        + outside * (f32(0.047) + haze * f32(0.083) + gas);
    color[i, 3] = f32(1.0);
}
