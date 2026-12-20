"""Fly the Greywake headland, a coastal landscape illuminated by a low sun."""
import from engine.deferred {
    Mesh,
    Material,
    PointLight,
    Fog,
    Camera,
    Temporal,
    Sun,
    deferred,
    rigid,
    Skin,
    skin,
    Detail,
    SurfaceMap,
}
import from engine.studio { Inspector, mesh_item, joint_state }
import from engine.assets { MeshStream, cook, partition, import_gltf }
import from engine.world { Hierarchy, Landscape, Clipmap }
import from engine.render { FrameGraph, FramePlan, WebGraph, VirtualTexture }
import from accel { kernel, tensor }
import from engine.shader { shader, Port, saturate, PageGrid }
import from engine.play { Clock, Tape, ActionMap }
import from engine.animation { Track, Transform, Clip, Skeleton }
import from engine.navigation { NavMesh, Point }
import from engine.physics { Body }
import from engine.dynamics { World, Shape, Motion }
import from jaclang.comptime { embed }
import from engine.audio { Mixer, Sound }
import from engine.network { Channel, Listener, connect, Prediction, Snapshots }
import struct;
import argparse;
import math;
import time;
import sys;
import os;

comptime BELL: bytes = embed("sound/harbor.wav"),
         LIGHTHOUSE: bytes = embed("models/lighthouse.glb");

def coast_height(x: float, z: float) -> float;
def grid_coordinate(index: int, core: int, step: float, growth: float) -> float;
def stone_hash(x: int, y: int, mask: int) -> int;
def stone_tile(level: int, x: int, y: int) -> bytes;
def terrain(mesh: Mesh);
def ocean(mesh: Mesh);
glob DEPTH_CULLING: bool = os.environ.get("GREYWAKE_OCCLUSION", "") == "1",
     STILL_SAMPLES: int = 4,
     ROCK_GRID: PageGrid = PageGrid(128, 64, 101),
     ROCK_SPAN: float = 256.0,
     SEA_CELLS: int = 448,
     PARTS: list[str] = ["Ocean", "Headland", "Lighthouse", "Sailboat", "Buoy"],
     TREE_RANGE: float = 48.0,
     TREE_LEAD: float = 3.0,
     CANOPY_PIXELS: float = 14.0;

obj Tree {
    has x: float,
        y: float,
        z: float,
        height: float,
        leaf: Material;
}

obj Grove {
    has name: str,
        trees: list[Tree] = [];
    def center -> tuple[float, float, float];
    def radius -> float;
    def model(far: bool) -> Mesh;
    def frame -> Camera;
}

obj Stand {
    has name: str,
        groves: list[Grove] = [];
    def model -> Mesh;
    def error -> float;
}

def stands(groves: dict[str, Grove]) -> dict[str, Stand];
def forest -> dict[str, Grove];
def bake(path: str);
def model(name: str) -> Mesh;
def wave(
    x: f32,
    z: f32,
    t: f32,
    sx: f32,
    sz: f32,
    h: f32,
    dx: f32,
    dz: f32,
    kx: f32,
    kz: f32,
    amplitude: f32,
    initial: f32,
) -> f32;
def spectrum(x: f32, z: f32, t: f32, sx: f32, sz: f32, h: f32, dx: f32, dz: f32) -> f32;
def waterline(x: f32, z: f32, phase: f32) -> f32;
def launch -> Mesh;
def marker -> Mesh;

obj Mooring {
    has scene: World = World(capacity=1),
        body: int = 0,
        states: list[Motion] = [];
    def sample(position: float, hz: int) -> Motion;
}

def sail(
    mesh: Mesh,
    weights: list[list[tuple[int, float]]],
    width: float,
    height: float,
    main: bool,
);

def trim_clip -> Clip;

obj Patrol {
    has waypoints: list[Point] = [],
        lengths: list[float] = [],
        total: float = 0.0,
        extent: float = 0.0,
        faces: int = 0,
        sails: Skin | None = None,
        rig: Skeleton = Skeleton([
            ("Hull", -1, Transform()),
            ("Main", 0, Transform(0.0, 0.74, 0.0)),
            ("Jib", 0, Transform(0.0, 0.74, 0.0)),
        ]),
        trim: Clip = trim_clip();
    def local_pose(seconds: float) -> list[Transform];
    def palette(seconds: float) -> list[f32];
    def chart;
    def position(along: float) -> Point;
    def pose(seconds: float) -> Transform;
}

def signal(
    i: int,
    points: tensor[f32, _, 4],
    colors: tensor[f32, _, 4],
    bands: tensor[f32, _, 3],
    phase: f32,
    cleared: f32,
);
def swell(
    i: int,
    points: tensor[f32, _, 4],
    normals: tensor[f32, _, 4],
    colors: tensor[f32, _, 4],
    bed: tensor[f32, _, 3],
    phase: f32,
);

obj Hoop {
    has name: str,
        x: float,
        y: float,
        z: float,
        radius: float = 2.1;
    def build(mesh: Mesh, ordinal: int, bands: list[f32]);
    def item -> dict[str, any];
}

obj Trial {
    has course: list[Hoop] = [
            Hoop("Jetty", 3.0, 4.3, -9.0),
            Hoop("Lantern", -2.0, 6.5, 10.0),
            Hoop("Narrows", 5.0, 4.0, 29.0),
            Hoop("North pass", 1.0, 7.2, 49.0),
        ],
        clock: Clock = Clock(),
        tape: Tape = Tape(capacity=36000),
        ship: Body = Body(0.0, 6.0, -30.0, 1.0, 0.32),
        hits: list[int] = [],
        mode: str = "Live";
    def move(input_frame: int);
    def auto_input -> int;
    def can_advance -> bool;
    def advance(input_frame: int);
    def seek(tick: int);
    def begin(mode: str);
    def objective -> str;
    def result(theirs: list[int]) -> str;
    def path -> list[dict[str, any]];
}

obj Tour {
    has path: Track = Track(
            [0.0, 150.0, 300.0, 420.0, 555.0, 720.0],
            [
                [-2.2, 1.5, -28.0, 0.04, 0.10, 1.02],
                [-4.1, 2.7, -15.0, -0.12, 0.19, 1.04],
                [-3.8, 8.2, -8.1, -0.56, 0.28, 1.06],
                [-5.2, 13.9, -4.3, -0.76, 0.01, 0.89],
                [0.5, 18.0, -7.0, -0.57, -0.24, 0.97],
                [9.4, 24.0, -21.0, -0.23, -0.44, 1.05],
            ],
        ),
        elapsed_ns: int = 0,
        saved_mode: str = "",
        saved_camera: Camera = Camera(0.0, 0.0, 0.0),
        origin: float = -1.0;
    def end -> int;
    def position(hz: int) -> float;
    def view(at: float) -> Camera;
    def sample(at: float) -> Camera;
    def advance(ns: int, hz: int) -> Camera;
    def tracks -> list[dict[str, any]];
}

glob INPUT: struct.Struct = struct.Struct("!4sqI"),
     REPLY: struct.Struct = struct.Struct("!4sBiq"),
     PILOT: struct.Struct = struct.Struct("!I6d4I");

obj Flyer {
    has tick: int,
        body: Body,
        hits: list[int];
    def encode -> bytes;
    static def decode(data: bytes, offset: int) -> Flyer;
}

obj Lane {
    has wire: Channel,
        trial: Trial = Trial(),
        heard: float = 0.0,
        stamp: int = 0,
        sent: int = 0,
        held: int = 13,
        pending: dict[int, int] = {};
    def input(packet: bytes, now: float);
    def step(now: float);
    def publish(number: int, tick: int, other: Lane);
}

obj Duel {
    has prediction: Prediction,
        pilot: bool,
        wire: Channel | None = None,
        lane: int = 0,
        tick: int = -181,
        phase: str = "Lobby",
        latency: int = 0,
        heard: int = 0,
        last_send: int = 0,
        clock: Clock = Clock(),
        samples: Snapshots = Snapshots(),
        rival: Flyer = Flyer(0, Body(0.0, 6.0, -30.0, 1.0, 0.32), []);
    def apply(race: Trial, packet: bytes, now: int);
    def update(race: Trial, controls: int, ns: int);
    def visible(camera: Camera, pose: Transform, radius: float) -> bool;
    def pose -> Transform;
    def target(race: Trial) -> str;
    def info -> dict[str, any];
    def close;
}

def race_end(a: list[int], b: list[int]) -> int;
def host(address: str, port: int);
def serve_race(listener: Listener);
def glider -> Mesh;

def valid_camera(value: any) -> bool;

def preset(name: str) -> Camera;

obj Flight {
    has camera: Camera = preset("Approach"),
        history: Temporal = Temporal(),
        sun: Sun = Sun(
            azimuth=0.42,
            elevation=0.195,
            power=8.0,
            green=0.67,
            blue=0.365,
            haze=0.0035,
            aerosol_depth=0.018,
            radius=82.0,
        ),
        assets: list[dict[str, any]] = [],
        groves: dict[str, Grove] = {},
        woodland: dict[str, Stand] = {},
        canopy: Hierarchy = Hierarchy(),
        trees: Landscape | None = None,
        rocks: Clipmap | None = None,
        duel: Duel | None = None,
        rival_radius: float = 0.0,
        selected: str = "Lighting",
        mode: str = "Approach",
        dragging: bool = False,
        last_x: float = 0.0,
        last_y: float = 0.0,
        race: Trial = Trial(),
        tour: Tour = Tour(),
        patrol: Patrol = Patrol(),
        buoy: Mooring = Mooring(),
        controls: ActionMap = ActionMap(
            keys={
                257: "launch",
                32: "pause",
                82: "home",
                76: "leave",
                65: "left",
                68: "right",
                81: "descend",
                69: "climb",
                87: "forward",
                83: "reverse",
                340: "boost",
                262: "pan right",
                263: "pan left",
                265: "tilt up",
                264: "tilt down",
            },
            buttons={
                0: "launch",
                4: "descend",
                5: "climb",
                8: "home",
                9: "pause",
                10: "boost",
                12: "forward",
                13: "reverse",
                14: "left",
                15: "right",
            },
            sticks={
                0: ("left", "right"),
                1: ("forward", "reverse"),
                2: ("pan left", "pan right"),
                3: ("tilt up", "tilt down"),
            },
        ),
        last_title: str = "",
        take: bool = False,
        audio: Mixer = Mixer(voices=4),
        bell: int = -1,
        comparison: any = None;
    def landscape(gpu: FramePlan, assets: str);
    def focus_rock(settle: bool);
    def valid(frames: any) -> bool;
    def load(frames: any, tick: int);
    def commands -> list[str];
    def command(op: str, value: any);
    def cue(at: float, play: bool);
    def position -> float;
    def leave_tour;
    def moment -> int;
    def pose -> dict[str, any];
    def follow;
    def chime(previous: int);
    def omitted(height: int) -> set[str];
    def animate(gpu: FramePlan) -> dict[str, float];
    def directions -> dict[str, str];
    def source(name: str) -> str;
    def draw(gpu: FrameGraph, present: bool = True);
    def state(view: Inspector) -> dict[str, any];
    def thrust -> int;
    def update(gpu: FrameGraph, ns: int);
}

obj Options {
    has assets: str = "",
        mute: bool = False,
        address: str = "",
        port: int = 0,
        server: bool = False,
        pilot: bool = False,
        cook_path: str = "",
        capture: str = "",
        sequence: str = "",
        first: int = 0,
        last_tick: int = 0,
        stride: int = 1;
}

def options(args: list[str]) -> Options;
def export_frames(flags: Options);

def run;
def record_tour -> bytes;
