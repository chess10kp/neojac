"""Render snapshots survive a frame. View and input permissions expire."""
import from desktop { ContextPort, Environment, ViewScope, InputScope, el, col, Switch, tok_accent }

def require(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

with entry {
    port = ContextPort.new();
    scopes: list[ViewScope] = [];
    snapshots: list[Environment] = [];
    inputs: list[InputScope] = [];
    errors: list[str] = [];
    press = lambda -> int {
        try {
            tx = port.input();
            if len(inputs) > 0 {
                require(not inputs[0].focus("late"), "previous input scope");
            }
            require(not port.view().active(), "view leaked into input");
            require(tx.focus("target") and tx.title("Updated"), "transaction rejected");
            inputs.append(tx);
            return 1;
        } except Exception as error {
            errors.append(str(error));
            return 0;
        }
    };
    render = lambda -> int {
        try {
            scope = port.view();
            require(scope.active(), "no active render");
            require(not port.input().title("not an event"), "input during render");
            if len(scopes) > 0 {
                require(not scopes[0].active(), "reused scope");
            }
            snapshot = scope.snapshot();
            if snapshot.is_none() {
                return 0;
            }
            env = snapshot.unwrap();
            require(env.scale() > 0.0, "scale");
            snapshots.append(env);
            scopes.append(scope);
            require(scope.foreground(tok_accent(1, env.dark())), "foreground");
            button = port.pressable(el().size(100.0, 40.0).key("add"), press);
            target = el().size(100.0, 40.0).focusable(True).key("target");
            toggle = Switch.new(env.dark()).build(env.kit());
            panel = col().child(button).child(target).child(toggle);
            require(scope.publish(panel) and not scope.publish(el()), "duplicate tree");
            return 1;
        } except Exception as error {
            errors.append(str(error));
            return 0;
        }
    };
    host = port.host(render);
    try {
        require(host.configure(True, False, False), "initial render " + str(errors));
        require(host.configure(False, True, True), "environment change " + str(errors));
        latest = snapshots[-1];
        require(snapshots[0].dark() and not latest.dark(), "theme");
        require(latest.increased_contrast() and latest.reduced_motion(), "accessibility");
        require(
            host.click("add") == 1 and str(host.focused()) == "target",
            "focus command " + str(errors),
        );
        require(host.click("add") == 1 and len(inputs) == 2, "repeat input " + str(errors));
        require(not inputs[0].focus("late"), "escaped input");
        require(not scopes[0].publish(el()), "escaped view");
        require(len(errors) == 0, "callback error");
    } finally {
        host.close();
    }
    require(host.close() and not host.configure(True, False, False), "closed host");
    print("environment and scope checks passed");
}
