graph layers {
    native_ui | native_collections;
}

graph import {
    native_ui ++> native_collections { NativeRoot, Frame, Cell, hook_cell, ensure_ui }
}
