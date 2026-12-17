"""The root runs once. Text and visibility subscribe independently."""
import from tui { Box, Text, Signal, bind, run }

def app -> None {
    count = Signal[int](0);
    details = Signal[bool](False);

    def Counter -> Markup {
        return <Box>
            <Text>Count: {count.live}</Text>
            <Text visible={lambda { details.value }}>
                Double: {bind(lambda { count.value * 2 })}</Text>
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
        } elif key == "d" {
            details.value = not details.value;
        }
    }

    run(Counter, on_key);
}

with entry {
    app();
}
