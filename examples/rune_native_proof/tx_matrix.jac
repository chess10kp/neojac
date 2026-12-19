"""Inspect a captured Rune view and queue requests on an isolated transaction."""
import from desktop {
    RendererKind,
    ScrollBars,
    Titlebar,
    HelpLook,
    ClipboardContent,
    ColorScheme,
    WindowBackdrop,
    ResizeEdge,
    LiveRegion,
    tx_view,
    tx_empty,
    tx_side,
    tx_delay,
    tx_font,
    tx_limit,
    tx_cursor,
    tx_spring,
    tx_pulse,
    tx_key,
    tx_range,
    tx_no_file,
    tx_font_mode,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

with entry {
    view = tx_view();
    view.env();
    view.view_pass_id();
    check(view.system_dark(), "dark");
    check(view.system_reduced_motion(), "reduced motion preference");
    check(view.system_increased_contrast(), "contrast preference");
    check(view.scroll_bars() == ScrollBars.Always, "scroll bars");
    check(not view.overlay_scroll_bars(), "scrollbar visibility");
    check(view.renderer_kind() == RendererKind.Cpu, "renderer");
    check(not view.is_full_screen(), "headless");
    check(not view.is_maximized(), "maximized");
    check(not view.pointer_locked(), "pointer lock");
    check(view.titlebar_inset() == 0.0, "titlebar inset");
    view.system_contrast();
    view.hover_none();
    view.touch_controls();
    view.locale();
    view.chrome_insets();
    view.decoration_mode();
    view.tiled_edges();
    view.window_actions();
    view.window_backdrop();
    view.window_backdrop_supported(WindowBackdrop.Blur);
    view.reduced_motion(False);
    check(not view.is_reduced_motion(), "local motion override");
    check(view.system_reduced_motion(), "system setting unchanged");
    view.reduced_motion(True);
    check(view.is_reduced_motion(), "local motion restored");
    view.time_scale(0.5);
    view.zoom(1.2);
    view.caption_color(view.accent());
    view.foreground(view.focus_color());
    view.focus_ring(1.0, 2.0, view.accent());
    view.press_cursor(tx_cursor());
    view.force_focus_rings();
    view.web_focus();
    view.titlebar_height(24.0);
    view.set_titlebar(Titlebar.new(28.0));
    look = HelpLook.system(True).sit_on_line(tx_font()).row_gap(2.0).keycaps(
        view.accent(), view.focus_color(), tx_font(), True
    ).keycap_shape(18.0, 3.0, 2.0, 1.0, 4.0).fill(view.accent()).ink(view.focus_color()).ring(
        1.0, view.accent()
    ).radius(2.0).padding(3.0, 4.0).font(tx_font()).max_width(tx_limit()).gap(1.0).margin(
        6.0
    ).delay(0.2).skip_delay(0.1).on_focus(True).fade(0.2, 0.1, 0.95).side(tx_side()).arrow(4.0);
    view.help_look(look);
    print("Rune view context passed");

    txn = tx_empty();
    check(txn.scale() == 1.0, "default scale");
    check(txn.clock() == 0.0, "default clock");
    check(txn.window_visible(), "visible by default");
    check(not txn.assistive_technology(), "no assistive input");
    check(not txn.tracing(), "no tracing");
    check(not txn.input_waiting(), "no input");
    check(txn.input_time().is_none(), "no input time");
    check(not txn.key_repeat(), "no key repeat");
    check(txn.physical_key().is_none(), "no physical key");
    check(txn.key_base().is_none(), "no character");
    check(txn.focused().is_none(), "no focus");
    check(not txn.focus_within("search"), "no focus within");
    check(not txn.focus_visible(), "focus ring");
    check(not txn.by_keys(), "keyboard");
    check(not txn.pressing(), "not pressing");
    check(not txn.touch_tap(), "no touch");
    check(txn.press_point().is_none(), "no press");
    check(txn.drop_point().is_none(), "no drop");
    check(not txn.drag_repeat(), "no drag");
    check(txn.text_selection().is_none(), "no selection");
    check(txn.activation_token().is_none(), "no token");
    txn.button();
    txn.key_direction();
    txn.mods();
    txn.drag_repeat_after(tx_delay());
    txn.cancel_pointer();
    txn.request_poll();
    txn.wake_at(0.5);
    txn.wake_after(tx_delay());
    txn.haptic(tx_pulse());
    txn.send_key(tx_key());
    txn.focus("search", True);
    txn.focus_when_shown("search", True);
    txn.return_focus("button", False);
    check(txn.focused().is_none(), "focus request deferred");
    txn.blur();
    txn.select_text("search", tx_range());
    txn.select_all_text("search");
    txn.clear_text_selection();
    txn.announce("Saved", LiveRegion.Polite);
    txn.invalidate_memos_by_prefix("rows");
    print("Rune transaction input passed");

    clip = ClipboardContent.new("example").with_html("<b>example</b>").with_rtf("example");
    check(clip.text() == "example", "plain text");
    check(clip.html().is_some(), "html");
    check(clip.rtf().is_some(), "rtf");
    check(clip.image().is_none(), "no image");
    check(not clip.is_empty(), "not empty");
    check(clip.is_rich(), "rich");
    check(not clip.has_own_pills(), "no pills");
    txn.copy("example");
    idle = tx_empty();
    txn.resolve_popup_menu(idle.activation_token());
    txn.resolve_field_menu(idle.activation_token());
    txn.open_playground_at("Workspace", idle.activation_token());
    txn.set_emoji_family(idle.activation_token());
    txn.copy_rich(clip);
    txn.clear_secret_clipboard();
    txn.request_paste();
    txn.set_title("Workspace");
    txn.set_color_scheme(ColorScheme.Light);
    txn.set_window_backdrop(WindowBackdrop.Blur);
    txn.set_srgb_blend(True);
    txn.set_document_edited(True);
    txn.set_represented_file(tx_no_file());
    txn.set_font_smoothing(tx_font_mode());
    txn.set_font_families("Sans", "Mono");
    txn.center_window();
    txn.drag_resize_window(ResizeEdge.North);
    txn.toggle_maximized();
    txn.toggle_full_screen();
    txn.set_full_screen(False);
    txn.minimize();
    txn.live_only();
    txn.instant();
    txn.animated();
    txn.motion(tx_spring());
    txn.color_motion(tx_spring());
    txn.follow_edge();
    txn.settle();
    txn.unclipped_flights();
    txn.commit_while_hidden();
    txn.fly_text("from", "to");
    txn.launch("from", "to");
    txn.grow_visible_tail("rows");
    txn.grow_visible_tail_with_ink("rows");
    txn.grow_visible_tail_from("rows", "row", "panel");
    txn.keep_on_screen("row");
    txn.scroll_into_view("row");
    txn.scroll_into_view_in("rows", "row");
    txn.scroll_center("row");
    txn.scroll_center_in("rows", "row");
    txn.scroll_center_in_instant("rows", "row");
    txn.scroll_key_to("row", 20.0);
    txn.scroll_key_center_at("row", 40.0);
    txn.scroll_page("rows", 1);
    txn.scroll_to("rows", 0.0, 10.0);
    txn.scroll_to_instant("rows", 0.0, 20.0);
    txn.scroll_to_with("rows", 0.0, 30.0, tx_spring());
    txn.scroll_to_x("rows", 3.0);
    txn.scroll_to_y("rows", 4.0);
    txn.scroll_to_bottom("rows");
    txn.scroll_to_bottom_instant("rows");
    txn.stop_scroll("rows");
    txn.open_playground();
    txn.playground_trigger("r");
    txn.replay_playground();
    txn.keep_playground();
    txn.toggle_playground();
    txn.close_playground();
    txn.close_window();
    txn.relaunch();
    txn.quit();
    print("Rune transaction requests passed");
}
