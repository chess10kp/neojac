"""Cook the orbit simulation for browsers from the shared disk."""
import from engine.render { WebGraph }

import from webgpu.serving { WebScene }

glob stars: WebScene = WebScene(cook);
def cook -> bytes;
def:pub starlight -> File;
