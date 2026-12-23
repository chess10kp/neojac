import from native_runtime.native_ui {
    native_root,
    begin_view,
    submit_view,
    commit_view,
}
import from native_runtime.native_collections { read_list, read_map }

test "a hook's text box, list and map are made once and kept across renders" {
    ui = native_root();
    token = begin_view(ui);
    me = Hooks(live=ui, frame=component(ui, "box", "a"));
    me.text_box("needle", "first");
    names = me.list_state("names", "", ["a"]);
    counts = me.map_state("counts", 0, {"a": 1});
    submit_view(ui, token);
    commit_view(ui, token);
    names.append("b");
    counts.put("b", 2);
    token = begin_view(ui);
    me = Hooks(live=ui, frame=component(ui, "box", "a"));
    assert text_of(me.text_box("needle", "second")) == "first";
    assert read_list(me.list_state("names", "", [])) == ["a", "b"];
    assert read_map(me.map_state("counts", 0, {})) == {"a": 1, "b": 2};
    submit_view(ui, token);
    commit_view(ui, token);
}
