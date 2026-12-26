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
    factory: Callable[[], RuneKitDateField], style: Style | None = None, id: str = ""
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_date_field(
                scene,
                lambda -> RuneKitDateField { return factory(); },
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
    factory: Callable[[], RuneKitDatePicker], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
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
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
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
    factory: Callable[[], ErasedCombobox], style: Style | None = None, id: str = ""
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_erased_combobox(
                scene,
                lambda -> ErasedCombobox { return factory(); },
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
    configure: Callable[[Listbox], Listbox] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Listbox.new(id);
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
    configure: Callable[[MarkdownSlots], MarkdownSlots] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = MarkdownSlots.new(id);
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
    configure: Callable[[RuneKitMenu], RuneKitMenu] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitMenu.new(id);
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
    configure: Callable[[RuneKitRadioGroup], RuneKitRadioGroup] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitRadioGroup.new(id);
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
    configure: Callable[[Segmented], Segmented] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Segmented.new(id);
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
    configure: Callable[[RuneKitSelect], RuneKitSelect] | None = None,
    style: Style | None = None,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return kit_layer_rune_kit_select(
                scene,
                lambda -> RuneKitSelect {
                    builder = RuneKitSelect.new(id);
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
    configure: Callable[[RuneKitTabStrip], RuneKitTabStrip] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitTabStrip.new(id);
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
    configure: Callable[[RuneKitHeadlessTable], RuneKitHeadlessTable] | None = None,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = RuneKitHeadlessTable.new(id);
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
    id: str, configure: Callable[[Tabs], Tabs] | None = None, style: Style | None = None
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            builder = Tabs.new(id);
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
    factory: Callable[[], RuneKitTimeField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(); },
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
