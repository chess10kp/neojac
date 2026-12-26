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

impl KitDatePicker(
    factory: Callable[[], DatePicker], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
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

impl KitFindBar(
    factory: Callable[[], FindBar], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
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

impl KitMasterDetail(
    factory: Callable[[], MasterDetail], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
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

impl KitSegmentedControl(
    factory: Callable[[], SegmentedControl], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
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

impl KitTextArea(
    factory: Callable[[], TextArea], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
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

impl KitTimeField(
    factory: Callable[[], TimeField], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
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

impl KitWindowTitlebar(
    factory: Callable[[], WindowTitlebar], style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return factory().build(render.kit); },
        style=style,
        id=id,
    );
}
