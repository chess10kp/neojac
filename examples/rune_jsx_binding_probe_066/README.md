# Native JSX binding probe — neojac 0.6.6

From the proof checkout, run `python3 examples/rune_jsx_binding_probe_066/verify.py`.
It uses the `neojac` on `PATH`, generates independent projects in a temporary
directory, and cleans them up. It only checks Jac and emits a small browser JS
module; no Rune, Cargo build, npm install, browser, or compiler source is needed.
An exit status of zero means the expected controls and rejections reproduced.

## Observed on Linux x86_64, build `65c0e3b8ad9b`

| Case | Result |
| --- | --- |
| Unbound native JSX returning `Markup` | Check succeeds |
| Unbound native JSX returning `JsxElement` | E2018: unknown type `JsxElement` |
| Browser JSX returning `JsxElement` | Emits JS importing `react/jsx-runtime` |
| Native with the plan's `[spaces.ui.ui]` selection and `rune` descriptor | Same E2018 |
| Native with that selection, returning `Markup` | Check succeeds |
| Same descriptor and selection, changing both space and declared host to `browser` | E5158 at `form = "native"`: only `calls`, `dom` or `text` |

The installed public docs (`neojac docs apps/ui-bindings` and `neojac docs Markup`)
say that native spaces have no UI plugin and that native JSX produces HTML
`Markup`. The browser variant exercises manifest validation independently of
native space handling. A passing `Markup` check with the proposed selection is
not evidence that the binding loaded. The adapter named in the descriptor is
intentionally a placeholder: neither failure reaches adapter resolution.

**Conclusion:** 0.6.6 cannot express the planned native JSX binding. Keep gate 4
open; this probe does not exercise Rune rendering or component lifecycle.

Reverified on 2026-12-12 with neojac 0.6.7 (`722123bd7adc`): all six controls and rejections reproduce. The runner reports the installed version rather than requiring 0.6.6.
