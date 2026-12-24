"""Serve a fixed WebGPU scene from a dedicated native space that keeps files for the server lifetime."""
import from threading { Lock }

obj:pub WebScene {
    has cook: Callable[[], bytes],
        _lock: Lock = Lock(),
        _file: File | None = None;
    def serve -> File;
}
