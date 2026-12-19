"""Exercise El with native styling, motion and inline content values."""

import from desktop {
    El,
    col,
    el_children,
    el_children_in_order,
    el_bottom,
    el_anchor_position,
    el,
    LineFill,
    InlineIcon,
    InlineImage,
    PillStyle,
    SelectionStyle,
    text,
    tok_accent,
    layout_finite,
    el_center,
    el_direction,
    el_cursor,
    el_duration,
    el_inset,
    el_order,
    el_ink,
    el_range,
    el_run,
    el_font,
    el_case,
    el_box,
    el_highlight,
    el_link,
    el_slot,
    el_rich,
    el_live,
    el_spring,
    el_transition,
    el_growth,
    el_loop,
    el_cycle,
    el_sequence,
    el_filter,
    el_pixels,
    el_fit,
    el_surface,
    el_shape,
    el_gradient_stops,
    el_live_number,
    el_live_color,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

def finite(tree: El) -> bool {
    return layout_finite(tree.key("switch"));
}

with entry {
    check(
        finite(
            text("one").align(el_center()).align_y(el_center()).dir(el_direction()).cursor(
                el_cursor()
            ).hover_delays(el_duration(), el_duration()),
        ),
        "alignment",
    );
    check(
        finite(text("one").pin(el_inset(), el_inset(), el_inset(), el_inset()).sorted(el_order())),
        "pin",
    );
    check(finite(text("one").font(el_font()).advance_in(el_run(), 0).text_case(el_case())), "font");
    check(finite(text("one").placeholder_font(el_font()).rich_style(el_rich())), "edit styles");
    check(finite(text("one").outside_list_disc(el_font())), "disc");
    check(finite(text("one").overline(0, 3, el_ink()).strike(0, 3, el_ink())), "decorations");
    check(
        finite(
            text("one").line_fill(
                LineFill.new(0, 3).bg(tok_accent(1, True)).left_bar(
                    2.0, tok_accent(2, True)
                ).radius(2.0),
            ),
        ),
        "line fill",
    );
    check(
        finite(text("one").span_box(el_range(), el_box()).text_highlight(el_highlight())), "span"
    );
    check(finite(text("one").link(el_link()).link_cursor(el_cursor())), "link");
    check(finite(text("one").uncopied(el_range()).isolate(el_range(), el_direction())), "range");
    check(
        finite(
            text("one").selection_style(
                SelectionStyle.new(tok_accent(1, True)).ink(tok_accent(2, True)).inactive(
                    tok_accent(0, True), el_ink()
                ),
            ),
        ),
        "selection",
    );
    check(finite(text("one").selection_style(SelectionStyle.chromium())), "alternate selection");
    check(finite(text("one").live_text(el_live())), "live text");
    check(text("one").link_url().is_none(), "no URL");
    check(text("one").hover_within_curves().is_none(), "no hover curve");
    check(el_anchor_position(text("one").above("anchor", 4.0), True), "above");
    check(
        el_anchor_position(text("one").anchored("anchor", el_bottom(), el_center(), 4.0), False),
        "anchored",
    );
    check(
        el_anchor_position(
            text("one").anchored_fit("anchor", el_bottom(), el_center(), 4.0), False
        ),
        "anchored fit",
    );
    check(finite(text("one").copy_prefix("Label: ")), "copy prefix");
    check(
        el_children_in_order(
            col().children(
                el_children(el().key("first").size(40.0, 20.0), el().key("second").size(30.0, 15.0))
            ),
        ),
        "owned children preserve size and order",
    );
    print("Rune value styles passed");
    check(
        finite(
            text("one").motion(el_spring()).token_motion(el_spring()).lead(el_spring(), el_spring())
        ),
        "springs",
    );
    check(
        finite(text("one").transition(el_transition()).child_exit(el_transition())), "transition"
    );
    check(finite(text("one").growth(el_growth()).fold_glide(el_spring())), "growth");
    check(finite(text("one").sequence(el_sequence())), "sequence");
    check(finite(text("one").cycle(el_cycle())), "cycle");
    check(finite(text("one").looping(el_loop())), "loop");
    check(finite(el().blur_motion(el_spring()).offset_motion(el_spring())), "offset and blur");
    check(finite(el().frame_motion(el_spring()).opacity_motion(el_spring())), "frame and opacity");
    check(finite(el().scale_motion(el_spring()).rotate_motion(el_spring())), "scale and rotation");
    check(finite(el().transition_motion(el_spring(), el_spring())), "transition motion");
    check(finite(el().matched_motion(el_spring())), "matched motion");
    check(finite(el().hover_motion(el_spring(), el_spring())), "hover motion");
    check(finite(el().hover_motion_within(el_spring(), el_spring())), "within hover motion");
    check(finite(el().press_motion(el_spring(), el_spring())), "press motion");
    check(finite(el().group_motion(el_spring(), el_spring())), "group motion");
    check(finite(el().hover_group_shared("row").group_focus_within("row")), "shared group");
    check(finite(el().live_opacity(el_live_number()).live_blur(el_live_number())), "live opacity");
    check(
        finite(el().live_scale(el_live_number()).live_rotation(el_live_number())), "live transform"
    );
    check(finite(el().live_fill(el_live_color()).live_border(el_live_color())), "live fill");
    check(
        finite(text("one").live_text_color(el_live_color()).live_shadow(el_live_color())),
        "live ink",
    );
    check(finite(el().live_gradient(el_live_color(), el_live_color())), "live gradient");
    check(finite(el().live_range_value(el_live_number())), "live range");
    print("Rune motion layouts passed");
    check(finite(text("one").pixels(el_pixels()).image_filter(el_filter())), "pixels");
    check(
        finite(
            text("one").pixels_fit(el_pixels(), el_fit()).surface_anchor(el_center(), el_center())
        ),
        "fit",
    );
    check(finite(text("one").native_surface(el_surface(), el_fit())), "surface");
    check(finite(text("one").shape(el_shape())), "shape");
    check(finite(text("one").inline(0, el_slot(), text("x"))), "inline");
    check(
        finite(
            text("one").inline_icon(
                0,
                InlineIcon.image(el_pixels()).size(12.0).gap(2.0).radius(1.0).color(
                    tok_accent(0, True)
                ),
            ),
        ),
        "icon",
    );
    check(
        finite(
            text("one").inline_image(
                el_range(), InlineImage.new(el_pixels(), 12.0, 8.0, 2.0).bleed(1.0)
            ),
        ),
        "image",
    );
    check(
        finite(
            text("one").pill(
                el_range(),
                PillStyle.new().bg(tok_accent(0, True)).fg(tok_accent(1, True)).ring(
                    tok_accent(2, True), 1.0
                ).radius(4.0),
            ).pill_colors(tok_accent(0, True), el_ink()),
        ),
        "pill",
    );
    check(
        finite(text("one").pill_with_image(el_range(), PillStyle.new(), el_pixels())), "image pill"
    );
    check(finite(el().linear_gradient(45.0, el_gradient_stops())), "linear gradient");
    print("Rune inline layouts passed");
}
