"""Direct Rune element builders with concrete native inputs."""
from model_cases import ROOT, coverage as matrix_coverage

MATRIX = ROOT / "el_matrix.jac"
FACTORIES = {"text": "El", "el": "El", "col": "El"}
FLUENT = {
    "El": set("key align align_y dir cursor pin font advance_in placeholder_font overline "
              "span_box link uncopied motion token_motion transition growth pixels "
              "pixels_fit pill blur_motion frame_motion scale_motion hover_group_shared live_opacity "
              "live_scale live_offset live_fill live_text_color live_rect corners".split()),
    "SelectionStyle": {"new", "ink"},
    "LineFill": {"new", "bg", "left_bar"},
    "InlineIcon": {"image", "size", "gap", "radius"},
    "InlineImage": {"new"},
    "PillStyle": {"new", "bg", "fg", "ring"},
}


def coverage(directory):
    return matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
