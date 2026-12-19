impl Harbor.surface(steps: int) -> any {
    if self.layer == "Streaming" {
        return self.levels[0 if steps == 32 else (1 if steps == 16 else 2)];
    }
    self.ground_finish.wireframe = self.layer == "Wireframe";
    return self.ground_finish;
}

impl Harbor.tile(x: int, z: int, steps: int) -> Cell {
    t: any = self.api;
    grid: any = new(t.PlaneGeometry, SPAN, SPAN, steps, steps);
    grid.rotateX(-Math.PI / 2);
    samples: any = ground(x, z, steps);
    for i in range(steps + 1) {
        for j in range(steps + 1) {
            grid.attributes.position.setY(
                j * (steps + 1) + i, samples[i * (steps + 1) + j]
            );
        }
    }
    grid.computeVertexNormals();
    mesh: any = new(t.Mesh, grid, self.surface(steps));
    mesh.position.set(x * SPAN, 0, z * SPAN);
    self.region.add(mesh);
    self.loaded += 1;
    return Cell(x=x, z=z, steps=steps, mesh=mesh);
}

impl Harbor.stream {
    p: any = self.camera.position;
    self.dome.position.copy(p);
    x = cell_at(p.x);
    z = cell_at(p.z);
    center = cell_id(x, z);
    if self.center == center {
        return;
    }
    self.center = center;
    self.water.position.set(x * SPAN, 0, z * SPAN);
    next_cells: dict[str, Cell] = {};
    for i in range(x - 4, x + 5) {
        for j in range(z - 4, z + 5) {
            band = max(abs(i - x), abs(j - z));
            steps = 32 if band <= 1 else (16 if band <= 2 else 8);
            id = cell_id(i, j);
            if id in self.cells and self.cells[id].steps == steps {
                next_cells[id] = self.cells[id];
            } else {
                next_cells[id] = self.tile(i, j, steps);
            }
        }
    }
    for (key, cell) in self.cells.items() {
        if key not in next_cells or next_cells[key] is not cell {
            self.region.remove(cell.mesh);
            cell.mesh.geometry.dispose();
            self.discarded += 1;
        }
    }
    self.cells = next_cells;
}

impl Harbor.streaming -> any {
    return {
        "cell": self.center,
        "span": SPAN,
        "resident": len(self.cells),
        "entered": self.loaded,
        "evicted": self.discarded,
        "levels": [
            {"steps": n, "count": len([c for c in self.cells.values() if c.steps == n])}
            for n in [32, 16, 8]
        ],
    };
}
