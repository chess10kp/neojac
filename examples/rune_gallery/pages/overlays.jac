"""The gallery's overlays page."""

import from rune_api.ui {
    View,
    Text,
    Style,
    Column,
    Row,
    Button,
    TextBox,
    use,
    text_of,
}
import from rune_api.overlays {
    MenuEntry,
    MenuItem,
    MenuSeparator,
    MenuHeading,
    MenubarMenu,
    Choice,
    Toast,
    Menu,
    ContextMenu,
    Menubar,
    Popover,
    Tooltip,
    HoverCard,
    Dialog,
    AlertDialog,
    Select,
    PopupList,
    ToastRegion,
    Drawer,
    Sheet,
}

def overlays_page -> View;
