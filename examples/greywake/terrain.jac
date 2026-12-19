"""The same sampled coastline for streamed landscape meshes and rigid contacts."""

glob SPAN: int = 32,
     FINE: int = 32;

obj Cell {
    has x: int,
        z: int,
        steps: int,
        mesh: any;
}

def cell_id(x: int, z: int) -> str;
def cell_at(v: float) -> int;
def height(x: float, z: float) -> float;
def ground(cx: int, cz: int, steps: int) -> any;
