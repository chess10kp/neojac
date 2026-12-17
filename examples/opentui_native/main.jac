"""A native terminal app. No manual render calls or OpenTUI handles."""
import from tui { Box, Text, Signal, run, quit }

def app -> None {
    count = Signal[int](0);
    details = Signal[bool](False);

    def Counter -> Markup {
        return <Box>
            <Text>Count: {count.value}</Text>
            {<Text>Double: {count.value * 2}</Text> if details.value else None}
            <Text>k +1   j -1   r reset   d detail   q quit</Text>
        </Box>;
    }

    def on_key(key: str) -> None {
        if key == "k" {
            count.value += 1;
        } elif key == "j" {
            count.value -= 1;
        } elif key == "r" {
            count.value = 0;
        } elif key == "q" {
            quit();
        } elif key == "d" {
            details.value = not details.value;
        }
    }

    run(Counter, on_key);
}

with entry {
    app();
}
