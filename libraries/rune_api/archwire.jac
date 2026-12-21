graph layers {
    __init__
        | native
        | desktop_driver
        | desktop_asyncio
        | desktop_scheduler
        | event_handlers
        | surface
        | ui;

    """JSX markup read into a tree and built into Rune elements."""
    layer markup { markup_tree | markup; }
}

graph import {
    edge Native: native --> markup;
    native ++> desktop_driver {
        El,
        ComponentScene,
        stage_component_window,
        update_window_revision,
        run_staged_window,
        run_async_window,
    }
    desktop_asyncio ++> desktop_driver { desktop_asyncio, asyncio_turn }
    desktop_scheduler ++> desktop_driver { desktop_scheduler, desktop_turn }
    native ++> desktop_asyncio { watch_descriptor, request_turn, ready_generation }
    native ++> desktop_scheduler { DescriptorSnapshot, request_turn, ready_generation }
    native ++> event_handlers {
        EventScope,
        KeySnapshot,
        PasteSnapshot,
        PointerSnapshot,
        WheelSnapshot,
        MagnifySnapshot,
        RotateSnapshot,
        FileDropSnapshot,
        El,
    }
    native ++> markup { El, tok_accent, col, el, text, on_press }
    markup_tree ++> markup { Node, parse_markup }
    native ++> surface {
        Badge,
        Button,
        Color,
        El,
        KitHandle,
        PaletteSeed,
        Slider,
        oklch,
        slider_on_change_tx,
    }
    native ++> ui {
        El,
        ComponentScene,
        EditorId,
        KitHandle,
        box_text,
        scene_text_box,
        text_box,
        scene_list,
        rune_col,
        on_press,
    }
    surface ++> ui { kit_button }
    desktop_driver ++> ui { run_scene_component }
    native ++> __init__ { El, col, el, text, on_press }
}
