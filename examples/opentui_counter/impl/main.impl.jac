impl Counter -> JsxElement {
    has count: int = 0;

    _keyboard = useKeyboard(
        lambda (key: any) {
            if key.name == "k" {
                count += 1;
            } elif key.name == "j" {
                count -= 1;
            } elif key.name == "r" {
                count = 0;
            }
        },
    );

    return <box border={True} flexDirection="column">
        <text fg="#5eead4">Count: {count}</text>
        <text>k +1   j -1   r reset   Ctrl+C quit</text>
    </box>;
}
