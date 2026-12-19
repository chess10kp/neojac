"""C ABI binding and deterministic input for the shared lifecycle component."""

import sys;
import from headless { hl_close, hl_press, hl_pump, hl_submit }
import from lifecycle { Binding, Mount, acknowledge, finish, require, start }
import from lifecycle_component_generated { PressDesc, describe_lifecycle }

glob queued_buttons: list[PressDesc] = [],
     active_buttons: list[PressDesc] = [],
     active_token: int = -1,
     drops: int = 0;

def binding -> Binding {
    return Binding(submit=submit, releases=releases);
}

def releases -> int {
    return drops;
}

def discarded(token: int) -> None {
    require(token == -99, "unexpected discarded revision");
    queued_buttons = [];
    drops += 1;
}

def installed(token: int) -> int {
    result = acknowledge(token);
    active_buttons = queued_buttons;
    queued_buttons = [];
    active_token = token;
    return result;
}

def press(token: int, slot: int) -> int {
    require(token == active_token, "wrong headless dispatch revision");
    index = slot if slot != 2 else len(active_buttons) - 1;
    button = active_buttons[index];
    handler = button.handler;
    return handler();
}

def submit(rows: list[Mount], revision: int, token: int) -> None {
    desc = describe_lifecycle(binding(), rows, revision, token);
    count = len(desc.rows);
    desc.rows.append(desc.control);
    hl_submit(token, count, press, installed, discarded);
    queued_buttons = desc.rows;
}

def click(slot: int, expected: int) -> None {
    require(hl_press(slot) == expected, "wrong headless dispatch result");
}

def install(revision: int) -> None {
    require(hl_pump() == revision, "wrong headless install result");
}

with entry {
    closed = len(sys.argv) > 1 and sys.argv[1] == "--close-mounted";
    start(binding());
    click(0, -1);
    install(0);
    click(0, 1);
    click(1, 1);
    click(1, 2);
    click(2, 0);
    install(1);
    click(0, 3);
    click(1, 2);
    click(2, 1);
    install(2);
    click(1, -1);
    click(0, 4);
    click(2, 2);
    install(3);
    click(0, 1);
    click(1, 5);
    if not closed {
        click(2, 3);
        install(4);
        click(0, -1);
        click(1, -1);
        click(2, 4);
        click(2, 4);
    }
    hl_close();
    active_buttons = [];
    click(2, -1);
    install(-1);
    finish(binding(), closed);
}
