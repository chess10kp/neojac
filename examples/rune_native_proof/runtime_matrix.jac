"""Invoke Rune's generic runtime directly from Jac on a headless counter."""

import from desktop {
    Pick,
    RendererKind,
    ScrollBars,
    TouchPhase,
    WindowBackdrop,
    direct_runtime,
    runtime_inspection_target,
    runtime_optional_string,
    runtime_motion_matches,
    runtime_emoji_matches,
    runtime_click_action,
    runtime_no_a11y_data,
    runtime_tree_has_label,
    runtime_display_json,
    runtime_elements_show_target,
    runtime_motion_buffer,
    runtime_material_matches,
    runtime_selection_haptic,
    runtime_empty_haptics,
    runtime_revealed_path,
    runtime_empty_path_requests,
    runtime_answer_file,
    runtime_answer_files,
    runtime_dialog_ok,
    runtime_no_popup,
    runtime_presses,
    runtime_key,
    runtime_middle,
    runtime_window_settings,
    runtime_insets,
    runtime_insets_match,
    runtime_smoothing,
    runtime_smoothing_matches,
    runtime_viewport,
    runtime_viewport_matches,
    runtime_accent,
    runtime_empty_requests,
    runtime_gesture_target,
    runtime_wheel_event,
    runtime_magnify_event,
    runtime_rotate_event,
    runtime_files,
    runtime_point,
    runtime_cursor_matches,
    runtime_contrast,
    runtime_clipboard_content,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

with entry {
    engine = direct_runtime();
    engine.set_system_dark(True);
    engine.set_maximized(True);
    engine.set_full_screen(True);
    engine.set_full_keyboard_access(True);
    engine.set_tab_visits_controls(True);
    engine.set_system_increased_contrast(True);
    engine.set_system_reduced_motion(True);
    engine.set_system_scroller_overlay(True);
    engine.set_system_scroller_jumps(True);
    engine.set_system_scroll_bars(ScrollBars.Always);
    check(engine.system_scroll_bars() == ScrollBars.Always, "scroll bars");
    check(not engine.overlay_scroll_bars(), "always visible");
    engine.set_system_scroller_overlay(True);
    engine.set_srgb_blend(True);
    engine.set_modifier_keys(True);
    engine.set_media_keys(True);
    engine.set_wheel_glide(True);
    engine.set_live_visible(True);
    engine.window_focus(True);
    engine.set_titlebar_inset(10.0);
    engine.set_native_titlebar_band(10.0);
    engine.set_reveal_fps(10.0);
    engine.set_max_native_materials(4);
    engine.set_window_backdrop_supported(WindowBackdrop.Blur, True);
    engine.set_window_backdrop(WindowBackdrop.Blur);
    engine.set_renderer_kind(RendererKind.Cpu);
    engine.set_font_families("Sans", "Mono");
    engine.check_live_only(True);
    engine.set_paint_keep_strict(True);
    engine.invalidate_memos_by_prefix("counter");
    engine.invalidate();
    engine.frame(0.0);
    engine.settle_all();
    check(engine.max_native_materials() == 4, "material cap");
    check(engine.window_scale() == 1.5, "scale");
    check(engine.zoom() == 1.0, "zoom");
    check(engine.input_scale() == 1.5, "input scale");
    check(engine.reveal_fps() == 10.0, "reveal cap");
    check(engine.system_reduced_motion(), "reduced motion");
    check(engine.system_scroller_overlay(), "scroller overlay");
    check(engine.system_scroller_jumps(), "scroller jumps");
    check(engine.srgb_blend(), "blend");
    check(engine.modifier_keys(), "modifiers");
    check(engine.media_keys(), "media keys");
    print("Rune runtime settings passed");
    check(engine.find("box").is_some(), "key");
    check(engine.find("missing").is_none(), "absent key");
    check(engine.presented_pose("box").is_some(), "pose");
    check(engine.contains("box", 80.0, 60.0), "inside");
    check(not engine.contains("box", -1.0, -1.0), "outside");
    check(
        engine.contains_with("box", 80.0, 60.0, Pick.new().transparent(True)), "transparent pick"
    );
    check(engine.element_at(80.0, 60.0).is_some(), "pick");
    check(
        engine.element_at_with(80.0, 60.0, Pick.new().interactive(True)).is_some(),
        "interactive pick",
    );
    check(engine.element_at_in("missing", 80.0, 60.0).is_none(), "absent scope");
    check(
        engine.element_at_in_with("box", 80.0, 60.0, Pick.new().drop_targets(True)).is_none(),
        "no drop target",
    );
    check(not engine.element_is_secure("box"), "public");
    check(engine.text_offset_at("missing", 0.0, 0.0).is_none(), "no offset");
    check(engine.text_line("missing", 0).is_none(), "no line");
    check(engine.presented_focus_key().is_none(), "no focus key");
    check(engine.scroll_at_bottom("missing").is_none(), "no scroll");
    check(engine.content_height() >= 0.0, "height");
    check(len(str(engine.a11y_json())) > 0, "accessibility");
    check(engine.surface_stats().is_none(), "headless");
    check(not engine.has_focus(), "focus");
    check(not engine.has_secure_focus(), "secure focus");
    check(not engine.pressing(), "idle");
    check(not engine.pointer_locked(), "pointer lock");
    check(not engine.touching(), "touch idle");
    check(not engine.dragging_files(), "file drag");
    check(not engine.file_dialog_multiple(), "multiple files");
    check(engine.file_dialog().is_none(), "file dialog");
    check(engine.popup_menu().is_none(), "menu");
    check(engine.selection().is_none(), "selection");
    check(engine.text_selection().is_none(), "text selection");
    check(engine.selected_text().is_none(), "selected text");
    check(engine.drop_hovered().is_none(), "hover");
    check(engine.drop_rejected_hovered().is_none(), "rejected hover");
    check(engine.take_titlebar_action().is_none(), "titlebar idle");
    check(engine.take_resize_action().is_none(), "resize idle");
    check(engine.paint_keep_mismatches() == 0, "paint consistency");
    check(engine.live_only_events() == 0, "no live edges");
    engine.tracing();
    engine.live_pending();
    engine.wake_deadline();
    print("Rune runtime queries passed");
    engine.pointer_move(80.0, 60.0);
    check(engine.pointer().is_some(), "pointer entered");
    engine.pointer_down(80.0, 60.0);
    engine.pointer_up(80.0, 60.0);
    engine.frame(0.016);
    check(runtime_presses(engine) == 1, "press dispatched");
    check(not engine.has_pending_input(), "queue drained");
    engine.secondary_down(80.0, 60.0);
    engine.secondary_up(80.0, 60.0);
    engine.button_down(80.0, 60.0, runtime_middle());
    engine.button_up(80.0, 60.0, runtime_middle());
    engine.smart_magnify(80.0, 60.0);
    engine.pointer_motion(0.0, 0.0);
    engine.cancel_pointer();
    engine.wheel_began();
    engine.wheel(80.0, 60.0, 1.0);
    engine.wheel_xy(80.0, 60.0, 0.0, 1.0);
    engine.wheel_ended();
    engine.fling(80.0, 60.0, 1.0);
    engine.fling_xy(80.0, 60.0, 0.0, 1.0);
    engine.pointer_leave();
    engine.touch(1, TouchPhase.Started, 80.0, 60.0, 1.0);
    engine.touch(1, TouchPhase.Cancelled, 80.0, 60.0, 1.1);
    engine.key(runtime_key());
    engine.repeat_key(runtime_key());
    engine.key_up(runtime_key());
    engine.finish_composition();
    engine.drag_files_leave();
    engine.frame(0.016);
    check(not engine.touching(), "touch cancelled");
    check(runtime_presses(engine) == 1, "no extra press");
    target = runtime_gesture_target();
    target.set_window_manager_state(runtime_window_settings());
    target.set_chrome_insets(runtime_insets());
    target.set_system_accent(runtime_accent());
    target.set_system_contrast(runtime_contrast());
    target.set_font_smoothing(runtime_smoothing());
    target.set_viewport(runtime_viewport(), 2.0);
    target.frame(0.0);
    check(
        target.find("configured").is_some(), "view observes chrome, decoration, accent and contrast"
    );
    check(runtime_insets_match(target.chrome_insets()), "chrome insets");
    check(runtime_smoothing_matches(target.font_smoothing()), "font smoothing");
    check(runtime_viewport_matches(target.window_viewport()), "resized viewport");
    check(target.input_scale() == 2.0, "resized scale");
    check(runtime_empty_requests(target.take_url_requests()), "no URL requests");
    check(runtime_empty_requests(target.take_url_scheme_requests()), "no scheme requests");
    target.pointer_move(80.0, 60.0);
    check(runtime_cursor_matches(target.cursor()), "pointer cursor");
    target.wheel_event(runtime_wheel_event());
    target.magnify_event(runtime_magnify_event());
    target.rotate_event(runtime_rotate_event());
    target.frame(0.016);
    check(runtime_presses(target) == 111, "wheel, zoom and rotation dispatched");
    target.drag_files(runtime_files(), runtime_point());
    target.frame(0.032);
    check(target.dragging_files(), "file drag active");
    check(target.drop_hovered().is_some(), "target accepts drag");
    check(not target.drag_files_to(runtime_point()), "unchanged drag target");
    target.drop_files(runtime_files(), runtime_point());
    target.frame(0.048);
    check(runtime_presses(target) == 1111, "drop delivered once");
    check(not target.dragging_files(), "drag leaves after drop");
    target.paste("plain input");
    target.paste_content(runtime_clipboard_content());
    target.frame(0.064);
    check(runtime_presses(target) == 31111, "plain and rich paste routed");
    inspection = runtime_inspection_target();
    inspection.set_emoji_family(runtime_optional_string("  Jac Emoji  "));
    check(runtime_emoji_matches(inspection.emoji_family()), "emoji family normalized");
    inspection.set_emoji_family(runtime_optional_string(""));
    check(inspection.emoji_family().is_none(), "emoji family reset");
    inspection.frame(0.0);
    check(inspection.find("preferred-languages").is_some(), "languages observed by view");
    check(runtime_tree_has_label(inspection.accessibility_tree()), "accessibility node label");
    check(
        "Inspection action" in str(runtime_display_json(inspection.accessibility_json())),
        "accessibility JSON label",
    );
    check(runtime_elements_show_target(inspection.elements()), "element bounds and label");
    motion_nodes = runtime_motion_buffer();
    inspection.motion_elements(motion_nodes);
    check(runtime_motion_matches(motion_nodes), "motion element geometry");
    check(runtime_material_matches(inspection), "headless material geometry");
    check(runtime_no_popup(inspection.resolve_popup(runtime_optional_string(""))), "no popup open");
    check(
        not inspection.accessibility_action(
            "missing", runtime_click_action(), runtime_no_a11y_data()
        ),
        "unknown accessibility target",
    );
    check(
        inspection.accessibility_action(
            "inspection", runtime_click_action(), runtime_no_a11y_data()
        ),
        "accessibility click accepted",
    );
    inspection.set_live_visible(False);
    inspection.hidden_wake();
    check(runtime_presses(inspection) == 1, "accessibility click delivered during hidden wake");
    inspection.set_live_visible(True);
    check(runtime_selection_haptic(inspection.take_haptics()), "selection haptic requested");
    check(runtime_empty_haptics(inspection.take_haptics()), "haptic request drained");
    check(runtime_revealed_path(inspection.take_path_requests()), "reveal requested");
    check(runtime_empty_path_requests(inspection.take_path_requests()), "path request drained");
    check(inspection.file_dialog().is_some(), "single file dialog pending");
    check(
        runtime_dialog_ok(inspection.resolve_file_dialog(runtime_answer_file())),
        "single file chosen",
    );
    inspection.frame(0.032);
    check(runtime_presses(inspection) == 10, "single result delivered");
    check(
        inspection.accessibility_action(
            "inspection", runtime_click_action(), runtime_no_a11y_data()
        ),
        "second accessibility click accepted",
    );
    inspection.frame(0.048);
    check(inspection.file_dialog_multiple(), "multiple file dialog pending");
    check(
        runtime_dialog_ok(inspection.resolve_file_dialog_files(runtime_answer_files())),
        "multiple files chosen",
    );
    inspection.frame(0.064);
    check(runtime_presses(inspection) == 100, "multiple results delivered");
    check(inspection.file_dialog().is_none(), "no dialog left open");
    print("Rune runtime input passed");
}
