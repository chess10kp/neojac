"""The gallery's panels page."""

import from rune_api.native {
    StateId,
    oklch,
    dock_shape,
    dock_toggle_maximize,
    graph_edge,
    graph_edge_count,
    graph_node,
    graph_port,
    graph_selected,
    nav_depth,
    nav_push,
    pane_is_open,
    timeline_clip,
    timeline_clip_start,
    timeline_playhead,
    timeline_seek,
    timeline_track,
    zoom_by,
}
import from rune_api.ui { View, Style, Column, Row, Text, Button, TextBox, use }
import from rune_api.panels {
    Accordion,
    BarChart,
    Canvas,
    Card,
    CircleMark,
    Collapsible,
    DescriptionList,
    Dock,
    DockPane,
    DockPreview,
    Fact,
    KitList,
    LineChart,
    LogView,
    LineNumberGutter,
    ListEntry,
    ListRow,
    MasterDetail,
    NavPage,
    NavigationStack,
    NodeGraph,
    Page,
    PathMark,
    RectMark,
    ScrollArea,
    ScrollOverflow,
    Section,
    SortItem,
    SortableList,
    SplitPane,
    SplitView,
    SwipeButton,
    SwipeRow,
    TextMark,
    Timeline,
    Toolbar,
    WindowTitlebar,
    ZoomCanvas,
    log_line_count,
    log_push,
    use_chart,
    use_dock,
    use_graph,
    use_log,
    use_nav,
    use_pane,
    use_sortable,
    use_swipes,
    use_timeline,
    use_zoom,
}

glob sections: list[str] = [
         "cards",
         "charts",
         "shell",
         "splits",
         "motion",
         "graph",
         "code",
     ],
     bar = Style(gap=8.0),
     half = Style(width=470.0, gap=8.0),
     code = "def main {\n    print(1);\n}";

def panels_page -> View;

def cards_section -> View;

def charts_section -> View;

def shell_section -> View;

def splits_section -> View;

def motion_section -> View;

def graph_section -> View;

def code_section -> View;

def build_graph(net: StateId);

def build_timeline(timeline: StateId);
