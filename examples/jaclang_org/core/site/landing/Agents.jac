"""The tech demo's agents section: a first prompt for an agent, and the commands that
load Jac's skills and MCP server."""

glob _PROMPT_LINES: list[str] = [
    "Build me a <your app idea> in Jac. The `jac` binary is",
    "installed and self documenting with `jac guide`.",
];

def:pub Agents -> JsxElement;
