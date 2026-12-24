graph layers {
    native | desktop_driver | ui | events | widgets | overlays | panels | inputs | shell | media;
}

graph import {
    native ++> desktop_driver {
        ComponentScene,
        stage_component_window,
        update_window_revision,
        run_staged_window,
    }
    native ++> ui {
        El,
        ComponentScene,
        EditorId,
        Button as RuneButton,
        Sidebar as KitSidebar,
        SidebarHeader,
        SidebarRow,
        SidebarSection as KitSidebarSection,
        Kit,
        Color,
        TextStyle,
        ScrollSpec,
        col,
        row,
        text,
        on_press,
        sidebar_row_on_select,
        sidebar_section_on_toggle,
        text_box,
        box_text,
        box_set,
        scene_text_box,
        scene_code,
        scene_list,
        window_setup,
    }
    desktop_driver ++> ui { run_scene_component }
}
