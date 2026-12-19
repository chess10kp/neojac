impl cell_at(v: float) -> int {
    return int(Math.floor(v / SPAN + 0.5));
}

impl cell_id(x: int, z: int) -> str {
    return f"{x}/{z}";
}

impl height(x: float, z: float) -> float {
    r = Math.hypot(x, z);
    if r <= 42 {
        return -5.0;
    }
    outer = Math.min(1, (r - 42) / 13);
    shore = 5.0
        + 7.5 * Math.sin(0.089 * x + 0.031 * z)
        + 6.5 * Math.cos(0.079 * z - 0.043 * x)
        + 3.2 * Math.sin(x * 0.254 + z * 0.159)
        + 1.9 * Math.cos(x * 0.38 - z * 0.25)
        + 0.65 * Math.sin(z * 0.64 + x * 0.79);
    inlet = Math.min(1, Math.abs(x + 0.29 * Math.abs(z) + 6 * Math.sin(z * 0.08)) / 24);
    return -5.0 + outer * (shore * inlet + 4.0);
}

impl ground(cx: int, cz: int, steps: int) -> any {
    points: any = new(window.Float32Array, (steps + 1) * (steps + 1));
    ox = (cx - 0.5) * SPAN;
    oz = (cz - 0.5) * SPAN;
    stride = steps // 8;
    for i in range(steps + 1) {
        for j in range(steps + 1) {
            x = ox + i * SPAN / steps;
            z = oz + j * SPAN / steps;
            if (i == 0 or i == steps) and j % stride {
                fraction = (j % stride) / stride;
                low = z - fraction * SPAN / 8;
                value = (1 - fraction) * height(x, low)
                    + fraction * height(x, low + SPAN / 8);
            } elif (j == 0 or j == steps) and i % stride {
                fraction = (i % stride) / stride;
                low = x - fraction * SPAN / 8;
                value = (1 - fraction) * height(low, z)
                    + fraction * height(low + SPAN / 8, z);
            } else {
                value = height(x, z);
            }
            points[i * (steps + 1) + j] = value;
        }
    }
    return points;
}
