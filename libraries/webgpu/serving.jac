"""Serve a fixed WebGPU scene from a dedicated native space.

The space keeps its files for the lifetime of the server.
"""
import from threading { Lock }

obj:pub WebScene {
    has cook: Callable[[], bytes],
        _lock: Lock = Lock(),
        _file: File | None = None;
    def serve -> File;
}
