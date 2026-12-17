"""A to-do list: inputs, buttons, keyed rows, live parts, a timer and lifecycle hooks."""
import os;
import from tui { Box, Row, Text, Input, Button, Live, Signal, run, quit, stats }

obj Todo {
    has num: int,
        title: str;
}

def app -> None {
    todos = Signal[list[Todo]]([]);
    draft = Signal[str]("");
    seconds = Signal[int](0);
    help = Signal[bool](False);
    serial = Signal[int](0);
    renders: dict[str, int] = {"page": 0, "list": 0, "clock": 0};
    events: list[str] = [];

    def add(title: str) -> None {
        if title.strip() {
            serial.value += 1;
            todos.value = todos.value + [Todo(num=serial.value, title=title.strip())];
            draft.value = "";
        }
    }

    def clear -> None {
        todos.value = [];
    }

    def mounted -> None {
        events.append("mount");
    }

    def removed -> None {
        events.append("cleanup");
    }

    def Clock -> Markup {
        renders["clock"] += 1;
        return <Text color="gray">Up {seconds.value}s</Text>;
    }

    def Todos -> Markup {
        renders["list"] += 1;
        return <Box border={False}>
            <Text>{len(todos.value)} items</Text>
            {[<Text id={f"todo-{t.num}"}>{t.num}. {t.title}</Text> for t in todos.value]}
        </Box>;
    }

    def Help -> Markup {
        return <Text
            color="yellow"
        >tab: move  ctrl+r: reverse  ctrl+x: drop first  ctrl+o: help  ctrl+c: quit</Text>;
    }

    def Page -> Markup {
        renders["page"] += 1;
        return <Box padding={1} color="cyan">
            <Live view={Clock} />
            <Row>
                <Text>New:</Text>
                <Input model={draft} placeholder="type, then enter" width={30} on_submit={add} />
                <Button label="clear" on_press={clear} />
            </Row>
            <Live view={Todos} />
            {<Live view={Help} on_mount={mounted} on_cleanup={removed} /> if help.value else None}
        </Box>;
    }

    def on_key(key: str) -> None {
        if key == "ctrl+r" {
            todos.value = [todos.value[len(todos.value) - 1 - i] for i in range(len(todos.value))];
        } elif key == "ctrl+x" {
            todos.value = todos.value[1:];
        } elif key == "ctrl+o" {
            help.value = not help.value;
        } elif key == "esc" {
            quit();
        }
    }

    def on_tick -> None {
        seconds.value += 1;
    }

    period = float(os.getenv("DEMO_TICK", "1"));
    run(Page, on_key, tick=period, on_tick=on_tick);
    if os.getenv("DEMO_STATS", "") {
        done = stats();
        line = f"page={renders['page']} list={renders['list']} clock={renders['clock']} "
            + f"created={done.created} destroyed={done.destroyed} "
            + f"events={','.join(events)}\n";
        os.write(2, line.encode("utf-8"));
    }
}

with entry {
    app();
}
