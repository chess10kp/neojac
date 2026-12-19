"""Audit typed calls on Rune Kit's layered controls."""
from model_cases import ROOT, coverage as matrix_coverage

MATRIX = ROOT / "overlays_matrix.jac"
# Layer vectors are passed to free helpers. They have no counted methods.
FACTORIES = {"text": "El", "kit_layers": "Vec<El>", "kit_select": "Select", "kit_picker": "PopupList"}
FLUENT = {
    "Menu": set("new label trigger item separator separator_keyed padding separator_spacing "
                "inner_border group_label open standard placement gutter min_width at".split()),
    "MenuItem": set("new key a11y_label lead shortcut badge description danger checked "
                    "submenu_placement submenu_min_width state disabled".split()),
    "Popover": set("new trigger padding title label description child open placement gutter".split()),
    "HoverCard": set("new trigger child open placement gutter min_width max_width width label".split()),
    "Dialog": set("new open description child width fit click_outside close_label close_disabled".split()),
    "Tooltip": set("new trigger text label child appearance open placement".split()),
    "TooltipStyle": set("from_kit font ink".split()),
    "Select": set("width fill menu_width placeholder label open step_closed invalid appearance "
                  "placement state disabled".split()),
    "RuneKitPopupItem": set("new label_with description leading trailing disabled".split()),
    "PopupList": set("anchor anchored placement side align offset gutter open width max_height "
                     "padding row_radius animate_filtering active empty_message label".split()),
}


def coverage(directory):
    return matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
