impl stone_hash(x: int, y: int, mask: int) -> int {
    seed = ((x & mask) * 1597334677 + (y & mask) * 3812015801) & 0xffffffff;
    seed = ((seed ^ (seed >> 16)) * 73244475) & 0xffffffff;
    return (seed ^ (seed >> 16)) & 255;
}

impl stone_tile(level: int, x: int, y: int) -> bytes {
    n = ROCK_GRID.interior;
    width = n + 2;
    count = width * width;
    tones = [0] * count;
    levels = ROCK_GRID.levels();
    for scale in range(level, levels) {
        step = 1 << (scale - level);
        mask = ((ROCK_GRID.tiles * n) >> scale) - 1;
        strength = levels - scale;
        for row in range(width) {
            v = y * n + row - 1;
            j = v // step;
            fy = v & (step - 1);
            for col in range(width) {
                u = x * n + col - 1;
                i = u // step;
                fx = u & (step - 1);
                a = stone_hash(i, j, mask) * (step - fx)
                    + stone_hash(i + 1, j, mask) * fx;
                b = stone_hash(i, j + 1, mask) * (step - fx)
                    + stone_hash(i + 1, j + 1, mask) * fx;
                value = ((a * (step - fy) + b * fy) >> (2 * (scale - level))) - 128;
                tones[row * width + col] += value * strength;
            }
        }
    }
    pixels = [u8(255)] * (count * 4);
    for i in range(count) {
        shade = min(255, max(32, 165 + (tones[i] >> 4)));
        pixels[4 * i] = u8(shade);
        pixels[4 * i + 1] = u8(shade);
        pixels[4 * i + 2] = u8(shade);
    }
    return bytes(pixels);
}

impl Flight.focus_rock(settle: bool) {
    rock = self.rocks;
    if rock is not None {
        rock.update(
            self.camera.x / ROCK_SPAN + 0.5, self.camera.z / ROCK_SPAN + 0.5, settle
        );
    }
}
