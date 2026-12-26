impl KitAccordion(
    configure: Callable[[Accordion], Accordion] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Accordion.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessAlertDialog(
    id: str, configure: Callable[[AlertDialog], AlertDialog] | None = None
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_alert_dialog(
                scene,
                lambda -> AlertDialog {
                    builder = AlertDialog.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
            );
        },
    );
}

impl KitBadge(
    label: str,
    configure: Callable[[Badge], Badge] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Badge.new(label);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitBarChart(
    id: str,
    configure: Callable[[BarChart], BarChart] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = BarChart.new(id);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
    );
}

impl KitHeadlessButton(
    factory: Callable[[], RuneKitButton], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitButton(
    label: str,
    configure: Callable[[Button], Button] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Button.new(label);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitCallout(
    configure: Callable[[Callout], Callout] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Callout.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitCard(
    configure: Callable[[Card], Card] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Card.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessCheckbox(
    factory: Callable[[], RuneKitCheckbox], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitCheckbox(
    checked: bool,
    configure: Callable[[Checkbox], Checkbox] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Checkbox.new(checked);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitCodeEditor(
    factory: Callable[[], CodeEditor], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitCollapsible(
    title: str,
    open: bool,
    configure: Callable[[Collapsible], Collapsible] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Collapsible.new(title, open);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitColorPicker(
    factory: Callable[[], ColorPicker], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitCopyButton(
    value: str,
    configure: Callable[[CopyButton], CopyButton] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = CopyButton.new(value);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessDateField(
    factory: Callable[[], RuneKitDateField],
    render_picker_button: Callable[[&PickerButtonState], View] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_date_field(
                scene,
                lambda -> RuneKitDateField {
                    builder = factory();
                    given_draw_render_picker_button = render_picker_button;
                    if given_draw_render_picker_button is not None {
                        draw_render_picker_button: Callable[[
                            &PickerButtonState,
                        ], View] = given_draw_render_picker_button;
                        builder = builder.render_picker_button(
                            lambda (a0: PickerButtonState) -> El {
                                return draw_render_picker_button(&a0).el(render);
                            },
                        );
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, id, render.kit);
                },
            );
        },
    );
}

impl KitDateField(
    factory: Callable[[], DateField], style: Style | None = None, id: str = ""
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_date_field(
                scene,
                lambda -> DateField { return factory(); },
                lambda (element: El) -> El {
                    return styled(element, style, id, render.kit);
                },
            );
        },
    );
}

impl KitHeadlessDatePicker(
    factory: Callable[[], RuneKitDatePicker],
    render_month_container: Callable[[&CalendarMonth, usize], View] | None = None,
    render_grid_container: Callable[[usize], View] | None = None,
    render_weekdays_row: Callable[[usize], View] | None = None,
    render_week_row: Callable[[usize], View] | None = None,
    render_nav: Callable[[&CalendarNavState], View] | None = None,
    render_heading: Callable[[&CalendarMonth], View] | None = None,
    render_weekday: Callable[[&CalendarWeekdayState], View] | None = None,
    render_day: Callable[[&CalendarDayState], View] | None = None,
    render_empty_cell: Callable[[], View] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = factory();
            given_draw_render_month_container = render_month_container;
            if given_draw_render_month_container is not None {
                draw_render_month_container: Callable[[
                    &CalendarMonth,
                    usize,
                ], View] = given_draw_render_month_container;
                builder = builder.render_month_container(
                    lambda (a0: CalendarMonth, a1: usize) -> El {
                        return draw_render_month_container(&a0, a1).el(render);
                    },
                );
            }
            given_draw_render_grid_container = render_grid_container;
            if given_draw_render_grid_container is not None {
                draw_render_grid_container: Callable[[
                    usize,
                ], View] = given_draw_render_grid_container;
                builder = builder.render_grid_container(
                    lambda (a0: usize) -> El {
                        return draw_render_grid_container(a0).el(render);
                    },
                );
            }
            given_draw_render_weekdays_row = render_weekdays_row;
            if given_draw_render_weekdays_row is not None {
                draw_render_weekdays_row: Callable[[
                    usize,
                ], View] = given_draw_render_weekdays_row;
                builder = builder.render_weekdays_row(
                    lambda (a0: usize) -> El {
                        return draw_render_weekdays_row(a0).el(render);
                    },
                );
            }
            given_draw_render_week_row = render_week_row;
            if given_draw_render_week_row is not None {
                draw_render_week_row: Callable[[
                    usize,
                ], View] = given_draw_render_week_row;
                builder = builder.render_week_row(
                    lambda (a0: usize) -> El {
                        return draw_render_week_row(a0).el(render);
                    },
                );
            }
            given_draw_render_nav = render_nav;
            if given_draw_render_nav is not None {
                draw_render_nav: Callable[[
                    &CalendarNavState,
                ], View] = given_draw_render_nav;
                builder = builder.render_nav(
                    lambda (a0: CalendarNavState) -> El {
                        return draw_render_nav(&a0).el(render);
                    },
                );
            }
            given_draw_render_heading = render_heading;
            if given_draw_render_heading is not None {
                draw_render_heading: Callable[[
                    &CalendarMonth,
                ], View] = given_draw_render_heading;
                builder = builder.render_heading(
                    lambda (a0: CalendarMonth) -> El {
                        return draw_render_heading(&a0).el(render);
                    },
                );
            }
            given_draw_render_weekday = render_weekday;
            if given_draw_render_weekday is not None {
                draw_render_weekday: Callable[[
                    &CalendarWeekdayState,
                ], View] = given_draw_render_weekday;
                builder = builder.render_weekday(
                    lambda (a0: CalendarWeekdayState) -> El {
                        return draw_render_weekday(&a0).el(render);
                    },
                );
            }
            given_draw_render_day = render_day;
            if given_draw_render_day is not None {
                draw_render_day: Callable[[
                    &CalendarDayState,
                ], View] = given_draw_render_day;
                builder = builder.render_day(
                    lambda (a0: CalendarDayState) -> El {
                        return draw_render_day(&a0).el(render);
                    },
                );
            }
            given_draw_render_empty_cell = render_empty_cell;
            if given_draw_render_empty_cell is not None {
                draw_render_empty_cell: Callable[[], View] = given_draw_render_empty_cell;
                builder = builder.render_empty_cell(
                    lambda -> El { return draw_render_empty_cell().el(render); }
                );
            }
            return builder.build();
        },
        style=style,
        id=id,
    );
}

impl KitDatePicker(
    factory: Callable[[], DatePicker], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessDateTimeField(
    factory: Callable[[], RuneKitDateTimeField],
    render_picker_button: Callable[[&PickerButtonState], View] | None = None,
    render_time_separator: Callable[[TimeSeparator], View] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = factory();
            given_draw_render_picker_button = render_picker_button;
            if given_draw_render_picker_button is not None {
                draw_render_picker_button: Callable[[
                    &PickerButtonState,
                ], View] = given_draw_render_picker_button;
                builder = builder.render_picker_button(
                    lambda (a0: PickerButtonState) -> El {
                        return draw_render_picker_button(&a0).el(render);
                    },
                );
            }
            given_draw_render_time_separator = render_time_separator;
            if given_draw_render_time_separator is not None {
                draw_render_time_separator: Callable[[
                    TimeSeparator,
                ], View] = given_draw_render_time_separator;
                builder = builder.render_time_separator(
                    lambda (a0: TimeSeparator) -> El {
                        return draw_render_time_separator(a0).el(render);
                    },
                );
            }
            return builder.build();
        },
        style=style,
        id=id,
    );
}

impl KitDateTimeField(
    factory: Callable[[], DateTimeField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitDescriptionList(
    configure: Callable[[DescriptionList], DescriptionList] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = DescriptionList.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessDialog(
    id: str, configure: Callable[[RuneKitDialog], RuneKitDialog] | None = None
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_dialog(
                scene,
                lambda -> RuneKitDialog {
                    builder = RuneKitDialog.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
            );
        },
    );
}

impl KitDialog(
    id: str, title: str, configure: Callable[[Dialog], Dialog] | None = None
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_dialog(
                scene,
                lambda -> Dialog {
                    builder = Dialog.new(id, title);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
            );
        },
    );
}

impl KitHeadlessDisclosure(
    id: str,
    open: bool,
    configure: Callable[[Disclosure], Disclosure] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Disclosure.new(id, open);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitDivider(
    factory: Callable[[], Divider], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitDockDropPreview(
    factory: Callable[[], DockDropPreview], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitDrawer(factory: Callable[[], Drawer]) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_drawer(scene, lambda -> Drawer { return factory(); });
        },
    );
}

impl KitHeadlessErasedCombobox(
    factory: Callable[[], ErasedCombobox],
    render_option: Callable[[&ComboboxOptionState], View] | None = None,
    render_chip: Callable[[&ComboboxChipState], View] | None = None,
    render_chip_with: Callable[[&ComboboxChipState, &ComboboxChipRemove], View]
        | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_erased_combobox(
                scene,
                lambda -> ErasedCombobox {
                    builder = factory();
                    given_draw_render_option = render_option;
                    if given_draw_render_option is not None {
                        draw_render_option: Callable[[
                            &ComboboxOptionState,
                        ], View] = given_draw_render_option;
                        builder = builder.render_option(
                            lambda (a0: ComboboxOptionState) -> El {
                                return draw_render_option(&a0).el(render);
                            },
                        );
                    }
                    given_draw_render_chip = render_chip;
                    if given_draw_render_chip is not None {
                        draw_render_chip: Callable[[
                            &ComboboxChipState,
                        ], View] = given_draw_render_chip;
                        builder = builder.render_chip(
                            lambda (a0: ComboboxChipState) -> El {
                                return draw_render_chip(&a0).el(render);
                            },
                        );
                    }
                    given_draw_render_chip_with = render_chip_with;
                    if given_draw_render_chip_with is not None {
                        draw_render_chip_with: Callable[[
                            &ComboboxChipState,
                            &ComboboxChipRemove,
                        ], View] = given_draw_render_chip_with;
                        builder = builder.render_chip_with(
                            lambda (
                                a0: ComboboxChipState, a1: ComboboxChipRemove
                            ) -> El {
                                return draw_render_chip_with(&a0, &a1).el(render);
                            },
                        );
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, id, render.kit);
                },
            );
        },
    );
}

impl KitHeadlessErasedShortcutRecorder(
    factory: Callable[[], ErasedShortcutRecorder],
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitField(
    configure: Callable[[Field], Field] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Field.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessFieldGroup(
    factory: Callable[[], FieldGroup], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitFindBar(
    factory: Callable[[], FindBar], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessHeadlessDiff(
    id: str,
    snapshot: Callable[[], RuneKitDiffState],
    configure: Callable[[HeadlessDiff], HeadlessDiff] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = HeadlessDiff.new(id);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(snapshot());
        },
        style=style,
    );
}

impl KitHeadlessHoverCard(
    id: str,
    configure: Callable[[RuneKitHoverCard], RuneKitHoverCard] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_hover_card(
                scene,
                lambda -> RuneKitHoverCard {
                    builder = RuneKitHoverCard.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitHoverCard(
    id: str,
    configure: Callable[[HoverCard], HoverCard] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_hover_card(
                scene,
                lambda -> HoverCard {
                    builder = HoverCard.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitIconButton(
    factory: Callable[[], IconButton], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitKeybind(
    factory: Callable[[], RuneKitKeybind], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitLineChart(
    id: str,
    configure: Callable[[LineChart], LineChart] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = LineChart.new(id);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
    );
}

impl KitLink(
    label: str,
    configure: Callable[[RuneKitLink], RuneKitLink] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitLink.new(label);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitListView(
    configure: Callable[[List], List] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = List.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitListRow(
    title: str,
    configure: Callable[[ListRow], ListRow] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = ListRow.new(title);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessListbox(
    id: str,
    render_item: Callable[[&ListboxItemState], View] | None = None,
    configure: Callable[[Listbox], Listbox] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Listbox.new(id);
            given_draw_render_item = render_item;
            if given_draw_render_item is not None {
                draw_render_item: Callable[[
                    &ListboxItemState,
                ], View] = given_draw_render_item;
                builder = builder.render_item(
                    lambda (a0: ListboxItemState) -> El {
                        return draw_render_item(&a0).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitLoader(
    configure: Callable[[Loader], Loader] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Loader.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitMarkdown(
    src: str,
    configure: Callable[[Markdown], Markdown] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Markdown.new(src);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessMarkdownSlots(
    id: str,
    doc: Callable[[], MarkdownDocument],
    code_slot: Callable[[&CodeBlockCtx], View] | None = None,
    diagram_slot: Callable[[&DiagramBlockCtx], View] | None = None,
    math_slot: Callable[[&MathBlockCtx], View] | None = None,
    image_slot: Callable[[&InlineImageCtx], View] | None = None,
    task_box_slot: Callable[[MarkdownTaskState, bool], View] | None = None,
    configure: Callable[[MarkdownSlots], MarkdownSlots] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = MarkdownSlots.new(id);
            given_draw_code_slot = code_slot;
            if given_draw_code_slot is not None {
                draw_code_slot: Callable[[&CodeBlockCtx], View] = given_draw_code_slot;
                builder = builder.code_slot(
                    lambda (a0: &CodeBlockCtx) -> El {
                        return draw_code_slot(a0).el(render);
                    },
                );
            }
            given_draw_diagram_slot = diagram_slot;
            if given_draw_diagram_slot is not None {
                draw_diagram_slot: Callable[[
                    &DiagramBlockCtx,
                ], View] = given_draw_diagram_slot;
                builder = builder.diagram_slot(
                    lambda (a0: &DiagramBlockCtx) -> El {
                        return draw_diagram_slot(a0).el(render);
                    },
                );
            }
            given_draw_math_slot = math_slot;
            if given_draw_math_slot is not None {
                draw_math_slot: Callable[[&MathBlockCtx], View] = given_draw_math_slot;
                builder = builder.math_slot(
                    lambda (a0: &MathBlockCtx) -> El {
                        return draw_math_slot(a0).el(render);
                    },
                );
            }
            given_draw_image_slot = image_slot;
            if given_draw_image_slot is not None {
                draw_image_slot: Callable[[
                    &InlineImageCtx,
                ], View] = given_draw_image_slot;
                builder = builder.image_slot(
                    lambda (a0: &InlineImageCtx) -> El {
                        return draw_image_slot(a0).el(render);
                    },
                );
            }
            given_draw_task_box_slot = task_box_slot;
            if given_draw_task_box_slot is not None {
                draw_task_box_slot: Callable[[
                    MarkdownTaskState,
                    bool,
                ], View] = given_draw_task_box_slot;
                builder = builder.task_box_slot(
                    lambda (a0: MarkdownTaskState, a1: bool) -> El {
                        return draw_task_box_slot(a0, a1).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(doc());
        },
        style=style,
    );
}

impl KitMasterDetail(
    factory: Callable[[], MasterDetail], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessMenu(
    id: str,
    render_item: Callable[[&ListboxItemState], View] | None = None,
    configure: Callable[[RuneKitMenu], RuneKitMenu] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitMenu.new(id);
            given_draw_render_item = render_item;
            if given_draw_render_item is not None {
                draw_render_item: Callable[[
                    &ListboxItemState,
                ], View] = given_draw_render_item;
                builder = builder.render_item(
                    lambda (a0: ListboxItemState) -> El {
                        return draw_render_item(&a0).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitMenu(
    id: str, configure: Callable[[Menu], Menu] | None = None, style: Style | None = None
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_menu(
                scene,
                lambda -> Menu {
                    builder = Menu.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitMenubar(
    id: str,
    configure: Callable[[Menubar], Menubar] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_menubar(
                scene,
                lambda -> Menubar {
                    builder = Menubar.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitHeadlessNumberField(
    factory: Callable[[], RuneKitNumberField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitNumberField(
    factory: Callable[[], NumberField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitNumberPad(
    configure: Callable[[NumberPad], NumberPad] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = NumberPad.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitPage(
    factory: Callable[[], Page], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessPopover(
    id: str,
    configure: Callable[[RuneKitPopover], RuneKitPopover] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_popover(
                scene,
                lambda -> RuneKitPopover {
                    builder = RuneKitPopover.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitPopover(
    id: str,
    configure: Callable[[Popover], Popover] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_popover(
                scene,
                lambda -> Popover {
                    builder = Popover.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitProgress(
    factory: Callable[[], Progress], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitProgressCircle(
    value: float,
    configure: Callable[[ProgressCircle], ProgressCircle] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = ProgressCircle.new(f32(value));
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessRadioGroup(
    id: str,
    render_item: Callable[[&RadioItemState], View] | None = None,
    configure: Callable[[RuneKitRadioGroup], RuneKitRadioGroup] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitRadioGroup.new(id);
            given_draw_render_item = render_item;
            if given_draw_render_item is not None {
                draw_render_item: Callable[[
                    &RadioItemState,
                ], View] = given_draw_render_item;
                builder = builder.render_item(
                    lambda (a0: RadioItemState) -> El {
                        return draw_render_item(&a0).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitRadioGroup(
    configure: Callable[[RadioGroup], RadioGroup] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RadioGroup.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessRadioItem(
    id: str,
    label: str,
    configure: Callable[[RuneKitRadioItem], RuneKitRadioItem] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitRadioItem.new(id, label);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitRadioItem(
    label: str,
    checked: bool,
    configure: Callable[[RadioItem], RadioItem] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RadioItem.new(label, checked);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessRangeSlider(
    id: str,
    low: float,
    high: float,
    configure: Callable[[RuneKitRangeSlider], RuneKitRangeSlider] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitRangeSlider.new(id, f32(low), f32(high));
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitRangeSlider(
    id: str,
    low: float,
    high: float,
    configure: Callable[[RangeSlider], RangeSlider] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RangeSlider.new(id, f32(low), f32(high));
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
    );
}

impl KitRollingText(
    id: str,
    text: str,
    configure: Callable[[RollingText], RollingText] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RollingText.new(id, text);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
    );
}

impl KitScrollOverflow(
    factory: Callable[[], ScrollOverflow], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessSegmented(
    id: str,
    render_item: Callable[[&SegmentedItemState], View] | None = None,
    configure: Callable[[Segmented], Segmented] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Segmented.new(id);
            given_draw_render_item = render_item;
            if given_draw_render_item is not None {
                draw_render_item: Callable[[
                    &SegmentedItemState,
                ], View] = given_draw_render_item;
                builder = builder.render_item(
                    lambda (a0: SegmentedItemState) -> El {
                        return draw_render_item(&a0).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitSegmentedControl(
    factory: Callable[[], SegmentedControl], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessSelect(
    id: str,
    render_option: Callable[[&SelectOptionState], View] | None = None,
    configure: Callable[[RuneKitSelect], RuneKitSelect] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_select(
                scene,
                lambda -> RuneKitSelect {
                    builder = RuneKitSelect.new(id);
                    given_draw_render_option = render_option;
                    if given_draw_render_option is not None {
                        draw_render_option: Callable[[
                            &SelectOptionState,
                        ], View] = given_draw_render_option;
                        builder = builder.render_option(
                            lambda (a0: SelectOptionState) -> El {
                                return draw_render_option(&a0).el(render);
                            },
                        );
                    }
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitSelect(
    factory: Callable[[], Select], style: Style | None = None, id: str = ""
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_select(
                scene,
                lambda -> Select { return factory(); },
                lambda (element: El) -> El {
                    return styled(element, style, id, render.kit);
                },
            );
        },
    );
}

impl KitSidebarView(
    configure: Callable[[Sidebar], Sidebar] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Sidebar.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitSidebarHeader(
    title: str,
    configure: Callable[[SidebarHeader], SidebarHeader] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = SidebarHeader.new(title);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitSidebarRow(
    label: str,
    configure: Callable[[SidebarRow], SidebarRow] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = SidebarRow.new(label);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitSidebarSectionView(
    title: str,
    configure: Callable[[SidebarSection], SidebarSection] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = SidebarSection.new(title);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitSkeleton(
    configure: Callable[[Skeleton], Skeleton] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Skeleton.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessSlider(
    id: str,
    value: float,
    configure: Callable[[RuneKitSlider], RuneKitSlider] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitSlider.new(id, f32(value));
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitSlider(
    id: str,
    value: float,
    configure: Callable[[Slider], Slider] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Slider.new(id, f32(value));
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
    );
}

impl KitSpinner(
    configure: Callable[[Spinner], Spinner] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Spinner.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitSplitPane(
    factory: Callable[[], SplitPane], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitSplitView(
    factory: Callable[[], SplitView], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessSwitch(
    factory: Callable[[], RuneKitSwitch], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitSwitch(
    checked: bool,
    configure: Callable[[Switch], Switch] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Switch.new(checked);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessTabStrip(
    id: str,
    render_tab: Callable[[&TabStripItemState], View] | None = None,
    render_tab_with_meta: Callable[[&TabStripItemState, &TabStripItemMeta], View]
        | None = None,
    render_close: Callable[[&TabStripItemState], View] | None = None,
    render_close_with_meta: Callable[[&TabStripItemState, &TabStripItemMeta], View]
        | None = None,
    configure: Callable[[RuneKitTabStrip], RuneKitTabStrip] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitTabStrip.new(id);
            given_draw_render_tab = render_tab;
            if given_draw_render_tab is not None {
                draw_render_tab: Callable[[
                    &TabStripItemState,
                ], View] = given_draw_render_tab;
                builder = builder.render_tab(
                    lambda (a0: TabStripItemState) -> El {
                        return draw_render_tab(&a0).el(render);
                    },
                );
            }
            given_draw_render_tab_with_meta = render_tab_with_meta;
            if given_draw_render_tab_with_meta is not None {
                draw_render_tab_with_meta: Callable[[
                    &TabStripItemState,
                    &TabStripItemMeta,
                ], View] = given_draw_render_tab_with_meta;
                builder = builder.render_tab_with_meta(
                    lambda (a0: TabStripItemState, a1: TabStripItemMeta) -> El {
                        return draw_render_tab_with_meta(&a0, &a1).el(render);
                    },
                );
            }
            given_draw_render_close = render_close;
            if given_draw_render_close is not None {
                draw_render_close: Callable[[
                    &TabStripItemState,
                ], View] = given_draw_render_close;
                builder = builder.render_close(
                    lambda (a0: TabStripItemState) -> El {
                        return draw_render_close(&a0).el(render);
                    },
                );
            }
            given_draw_render_close_with_meta = render_close_with_meta;
            if given_draw_render_close_with_meta is not None {
                draw_render_close_with_meta: Callable[[
                    &TabStripItemState,
                    &TabStripItemMeta,
                ], View] = given_draw_render_close_with_meta;
                builder = builder.render_close_with_meta(
                    lambda (a0: TabStripItemState, a1: TabStripItemMeta) -> El {
                        return draw_render_close_with_meta(&a0, &a1).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitHeadlessTable(
    id: str,
    snapshot: Callable[[], RuneKitTableState],
    render_header: Callable[[&TableHeaderRenderState], View] | None = None,
    configure: Callable[[RuneKitHeadlessTable], RuneKitHeadlessTable] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitHeadlessTable.new(id);
            given_draw_render_header = render_header;
            if given_draw_render_header is not None {
                draw_render_header: Callable[[
                    &TableHeaderRenderState,
                ], View] = given_draw_render_header;
                builder = builder.render_header(
                    lambda (a0: TableHeaderRenderState) -> El {
                        return draw_render_header(&a0).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(snapshot());
        },
        style=style,
    );
}

impl KitHeadlessTabs(
    id: str,
    render_tab: Callable[[&TabState], View] | None = None,
    configure: Callable[[Tabs], Tabs] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Tabs.new(id);
            given_draw_render_tab = render_tab;
            if given_draw_render_tab is not None {
                draw_render_tab: Callable[[&TabState], View] = given_draw_render_tab;
                builder = builder.render_tab(
                    lambda (a0: TabState) -> El {
                        return draw_render_tab(&a0).el(render);
                    },
                );
            }
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitTextArea(
    factory: Callable[[], TextArea], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessTextField(
    factory: Callable[[], RuneKitTextField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitTextField(
    factory: Callable[[], TextField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitTextInput(
    factory: Callable[[], TextInput], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessTimeField(
    factory: Callable[[], RuneKitTimeField],
    render_separator: Callable[[TimeSeparator], View] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = factory();
            given_draw_render_separator = render_separator;
            if given_draw_render_separator is not None {
                draw_render_separator: Callable[[
                    TimeSeparator,
                ], View] = given_draw_render_separator;
                builder = builder.render_separator(
                    lambda (a0: TimeSeparator) -> El {
                        return draw_render_separator(a0).el(render);
                    },
                );
            }
            return builder.build();
        },
        style=style,
        id=id,
    );
}

impl KitTimeField(
    factory: Callable[[], TimeField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessToast(
    id: str,
    configure: Callable[[RuneKitToast], RuneKitToast] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitToast.new(id);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
    );
}

impl KitToast(
    id: str,
    title: str,
    configure: Callable[[Toast], Toast] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Toast.new(id, title);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
    );
}

impl KitHeadlessToastRegion(
    configure: Callable[[RuneKitToastRegion], RuneKitToastRegion] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitToastRegion.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build();
        },
        style=style,
        id=id,
    );
}

impl KitToastRegion(
    configure: Callable[[ToastRegion], ToastRegion] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = ToastRegion.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessToggle(
    factory: Callable[[], Toggle], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
        style=style,
        id=id,
    );
}

impl KitToolbar(
    configure: Callable[[Toolbar], Toolbar] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Toolbar.new();
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl KitHeadlessTooltip(
    id: str,
    configure: Callable[[RuneKitTooltip], RuneKitTooltip] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_tooltip(
                scene,
                lambda -> RuneKitTooltip {
                    builder = RuneKitTooltip.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitTooltip(
    id: str,
    configure: Callable[[Tooltip], Tooltip] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_tooltip(
                scene,
                lambda -> Tooltip {
                    builder = Tooltip.new(id);
                    apply = configure;
                    if apply is not None {
                        builder = apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitHeadlessTree(
    id: str,
    snapshot: Callable[[], TreeState],
    configure: Callable[[RuneKitTree], RuneKitTree] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitTree.new(id);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(snapshot());
        },
        style=style,
    );
}

impl KitTreeItem(
    label: str,
    r: Callable[[], TreeRow],
    style_value: Callable[[], TreeStyle],
    configure: Callable[[TreeItem], TreeItem] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = TreeItem.new(label);
            apply = configure;
            if apply is not None {
                builder = apply(builder);
            }
            return builder.build(render.kit, r(), style_value());
        },
        style=style,
        id=id,
    );
}

impl KitWindowTitlebar(
    factory: Callable[[], WindowTitlebar], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}

impl KitHeadlessCombobox(
    state: StateId,
    options: Callable[[], ComboData],
    id: str,
    selected: list[str] = [],
    on_choose: Callable[[str], int] | None = None,
    on_remove: Callable[[str], int] | None = None,
    on_search_change: Callable[[str], int] | None = None,
    render_option: Callable[[&ComboboxOptionState], View] | None = None,
    render_chip: Callable[[&ComboboxChipState], View] | None = None,
    render_chip_with: Callable[[&ComboboxChipState, &ComboboxChipRemove], View]
        | None = None,
    configure: Callable[[ErasedCombobox], ErasedCombobox] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            data = options();
            for picked in selected {
                data.select(picked);
            }
            choose_handler = lambda (value: str) -> int { return 0; };
            given_choose_handler = on_choose;
            if given_choose_handler is not None {
                choose_handler = given_choose_handler;
            }
            remove_handler = choose_handler;
            given_remove_handler = on_remove;
            if given_remove_handler is not None {
                remove_handler = given_remove_handler;
            }
            search_change_handler = lambda (value: str) -> int { return 0; };
            given_search_change_handler = on_search_change;
            if given_search_change_handler is not None {
                search_change_handler = given_search_change_handler;
            }
            return kit_layer_headless_combobox(
                scene,
                state,
                id,
                data,
                choose_handler,
                remove_handler,
                search_change_handler,
                lambda (builder: ErasedCombobox) -> ErasedCombobox {
                    given_draw_render_option = render_option;
                    if given_draw_render_option is not None {
                        draw_render_option: Callable[[
                            &ComboboxOptionState,
                        ], View] = given_draw_render_option;
                        builder = builder.render_option(
                            lambda (a0: ComboboxOptionState) -> El {
                                return draw_render_option(&a0).el(render);
                            },
                        );
                    }
                    given_draw_render_chip = render_chip;
                    if given_draw_render_chip is not None {
                        draw_render_chip: Callable[[
                            &ComboboxChipState,
                        ], View] = given_draw_render_chip;
                        builder = builder.render_chip(
                            lambda (a0: ComboboxChipState) -> El {
                                return draw_render_chip(&a0).el(render);
                            },
                        );
                    }
                    given_draw_render_chip_with = render_chip_with;
                    if given_draw_render_chip_with is not None {
                        draw_render_chip_with: Callable[[
                            &ComboboxChipState,
                            &ComboboxChipRemove,
                        ], View] = given_draw_render_chip_with;
                        builder = builder.render_chip_with(
                            lambda (
                                a0: ComboboxChipState, a1: ComboboxChipRemove
                            ) -> El {
                                return draw_render_chip_with(&a0, &a1).el(render);
                            },
                        );
                    }
                    apply = configure;
                    if apply is not None {
                        return apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitHeadlessErasedNodeGraph(
    state: StateId,
    width: float,
    height: float,
    id: str = "node-graph",
    node_view: Callable[[&GraphNode, &NodeRenderCtx], View] | None = None,
    edge_label_view: Callable[[&GraphEdge, &EdgeLabelCtx], View] | None = None,
    port_view: Callable[[&PortSpec, &PortRenderCtx], View] | None = None,
    configure: Callable[[ErasedNodeGraph], ErasedNodeGraph] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_headless_erased_node_graph(
                scene,
                state,
                id,
                f32(width),
                f32(height),
                lambda (builder: ErasedNodeGraph) -> ErasedNodeGraph {
                    given_draw_node_view = node_view;
                    if given_draw_node_view is not None {
                        draw_node_view: Callable[[
                            &GraphNode,
                            &NodeRenderCtx,
                        ], View] = given_draw_node_view;
                        builder = builder.node_view(
                            lambda (a0: &GraphNode, a1: NodeRenderCtx) -> El {
                                return draw_node_view(a0, &a1).el(render);
                            },
                        );
                    }
                    given_draw_edge_label_view = edge_label_view;
                    if given_draw_edge_label_view is not None {
                        draw_edge_label_view: Callable[[
                            &GraphEdge,
                            &EdgeLabelCtx,
                        ], View] = given_draw_edge_label_view;
                        builder = builder.edge_label_view(
                            lambda (a0: &GraphEdge, a1: EdgeLabelCtx) -> El {
                                return draw_edge_label_view(a0, &a1).el(render);
                            },
                        );
                    }
                    given_draw_port_view = port_view;
                    if given_draw_port_view is not None {
                        draw_port_view: Callable[[
                            &PortSpec,
                            &PortRenderCtx,
                        ], View] = given_draw_port_view;
                        builder = builder.port_view(
                            lambda (a0: &PortSpec, a1: PortRenderCtx) -> El {
                                return draw_port_view(a0, &a1).el(render);
                            },
                        );
                    }
                    apply = configure;
                    if apply is not None {
                        return apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitHeadlessNodeGraph(
    state: StateId,
    width: float,
    height: float,
    id: str = "node-graph",
    on_change: Callable[[str], int] | None = None,
    node_view: Callable[[&GraphNode, &NodeRenderCtx], View] | None = None,
    edge_label_view: Callable[[&GraphEdge, &EdgeLabelCtx], View] | None = None,
    port_view: Callable[[&PortSpec, &PortRenderCtx], View] | None = None,
    configure: Callable[[ErasedNodeGraph], ErasedNodeGraph] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            change_handler = lambda (value: str) -> int { return 0; };
            given_change_handler = on_change;
            if given_change_handler is not None {
                change_handler = given_change_handler;
            }
            return kit_layer_headless_node_graph(
                scene,
                state,
                id,
                f32(width),
                f32(height),
                change_handler,
                lambda (builder: ErasedNodeGraph) -> ErasedNodeGraph {
                    given_draw_node_view = node_view;
                    if given_draw_node_view is not None {
                        draw_node_view: Callable[[
                            &GraphNode,
                            &NodeRenderCtx,
                        ], View] = given_draw_node_view;
                        builder = builder.node_view(
                            lambda (a0: &GraphNode, a1: NodeRenderCtx) -> El {
                                return draw_node_view(a0, &a1).el(render);
                            },
                        );
                    }
                    given_draw_edge_label_view = edge_label_view;
                    if given_draw_edge_label_view is not None {
                        draw_edge_label_view: Callable[[
                            &GraphEdge,
                            &EdgeLabelCtx,
                        ], View] = given_draw_edge_label_view;
                        builder = builder.edge_label_view(
                            lambda (a0: &GraphEdge, a1: EdgeLabelCtx) -> El {
                                return draw_edge_label_view(a0, &a1).el(render);
                            },
                        );
                    }
                    given_draw_port_view = port_view;
                    if given_draw_port_view is not None {
                        draw_port_view: Callable[[
                            &PortSpec,
                            &PortRenderCtx,
                        ], View] = given_draw_port_view;
                        builder = builder.port_view(
                            lambda (a0: &PortSpec, a1: PortRenderCtx) -> El {
                                return draw_port_view(a0, &a1).el(render);
                            },
                        );
                    }
                    apply = configure;
                    if apply is not None {
                        return apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}

impl KitHeadlessShortcutRecorder(
    state: StateId,
    content: Callable[[], View],
    label: str,
    id: str,
    allow_unmodified: bool = False,
    disabled: bool = False,
    on_begin: Callable[[], int] | None = None,
    on_cancel: Callable[[], int] | None = None,
    on_change: Callable[[str], int] | None = None,
    configure: Callable[[ErasedShortcutRecorder], ErasedShortcutRecorder] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            begin_handler = lambda -> int { return 0; };
            given_begin_handler = on_begin;
            if given_begin_handler is not None {
                begin_handler = given_begin_handler;
            }
            cancel_handler = lambda -> int { return 0; };
            given_cancel_handler = on_cancel;
            if given_cancel_handler is not None {
                cancel_handler = given_cancel_handler;
            }
            change_handler = lambda (value: str) -> int { return 0; };
            given_change_handler = on_change;
            if given_change_handler is not None {
                change_handler = given_change_handler;
            }
            return kit_layer_headless_shortcut_recorder(
                scene,
                state,
                id,
                lambda -> El { return content().el(render); },
                label,
                allow_unmodified,
                disabled,
                begin_handler,
                cancel_handler,
                change_handler,
                lambda (builder: ErasedShortcutRecorder) -> ErasedShortcutRecorder {
                    apply = configure;
                    if apply is not None {
                        return apply(builder);
                    }
                    return builder;
                },
                lambda (element: El) -> El {
                    return styled(element, style, "", render.kit);
                },
            );
        },
    );
}
