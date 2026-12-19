"""Count direct calls on concrete prelaunch window and application types."""
from model_cases import ROOT, coverage as matrix_coverage

MATRIX = ROOT / "app_matrix.jac"
FACTORIES = {
    "settings_menu_item": "RuneMenuItem",
    "settings_app": "RuneApp",
    "settings_window": "WindowSpec",
    "settings_overlay": "ConfiguredOverlay",
    "settings_handle": "AppHandle",
    "settings_attach": "OverlayHandle",
}
BASE = set("srgb_blend max_native_materials reveal_fps modifier_keys media_keys "
           "fit_content_height window_backdrop frame_latency".split())
WINDOW = BASE | set("configured_options chrome titlebar ambient_fps float_on_open maximized "
                    "full_screen macos_window windows_window exclude_from_capture color_scheme "
                    "tab_visits_controls release_gpu_when_closed gpu_loss_policy cpu_first resize_sync".split())
FLUENT = {
    "RuneApp": WINDOW | set(
        "window_options open_inactive windowless keep_running accessory standard_menus new "
        "full_viewport web_document gpu_backend gpu_memory_policy trim_heap_at_rest menu_item "
        "allow_unmodified_shortcuts on_display_close playground font_smoothing args canvas_id "
        "prewarm_effects emoji_family".split()
    ),
    "RuneMenuItem": set("id menu after key_equivalent keys_first enabled checked alternate dock".split()),
    "WindowSpec": WINDOW | {"state", "options", "inactive"},
    "ConfiguredOverlay": BASE | set(
        "animate_reveal release_gpu_when_hidden release_gpu_after macos_level macos_color_space "
        "renderer font_smoothing sizing min_size max_size".split()
    ),
}


def coverage(directory):
    return matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
