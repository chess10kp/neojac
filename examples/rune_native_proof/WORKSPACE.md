# Rune Kit workspace controls

The [Jac example](workspace_matrix.jac) covers a tabbed title bar, command
controls, virtual data views and zoomable content. It checks the width of
two tabs sharing a strip, idle drag state, empty layers for closed controls,
and the change from fitted to manual zoom and back.

The [Rust helpers](workspace_adapter.rs) supply state accessors, an icon,
fixed arrays and other typed inputs. The pinned compiler reported E5138 in
a minimal binding of the lifetime parameters on `TabItem` and `TabStrip`.
The example supplies owned tab identities, titles, avatars and editing
content from Jac, then calls `work_strip` to complete the builder in Rust.
The method audit excludes both of these lifetime-bearing families. A table, tree and
diff viewer may request rows during layout. Each of those views and the
table header run a frame using the same concrete state passed to its
builder. A successful frame must expose a finite position for the keyed
view. The remaining layouts use the common headless fixture. The verifier
groups 10 ordinary layouts and four typed frames under `layouts`. It
reports 17 other assertions under `state_assertions`. The position checks
cover the view root and do not compare rendered row contents.

The [method audit](workspace_cases.py) counts public methods called by
Jac. It excludes helper calls, including the fixed-size array arguments
needed to build a canvas or image stage. Zoom changes use isolated Rune
transactions. The fixture never sends events to an operating system window.

## Running the checks

Use the [Linux environment](README.md) with the pinned Rune source and
public Rustdoc JSON. Run these commands in this directory.

```sh
WORK=$(mktemp -d)
python3 -m unittest test_workspace_cases
./bounded_build.sh python3 verify_workspace.py \
    --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" \
    --binary-out "$WORK/workspace" > "$WORK/workspace-evidence.json"
```
