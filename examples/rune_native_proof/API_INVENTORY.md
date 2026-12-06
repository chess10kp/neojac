# Initial API inventory (#90 proof)

Scope: only what `native/src/lib.rs`, the Jac fixtures and `inputs.json` actually
touch. This is **not** a comprehensive Rune or rune-kit API survey. Pins: neojac
`0.6.1`, Rune `41cfc07`.

## Exercised

| Interface | Where | Notes |
| --- | --- | --- |
| `rune::El` builders: `col`, `el`, `text`, `w_full`, `h_full`, `gap`, `key`, `label`, `size`, `center`, `child` | `tree.jac`, `all_gates.jac` | Through facade functions in `lib.rs` |
| `El`'s own methods called directly | `direct_tree.jac` | No facade; typed `rune::El` import |
| `rune_kit::Kit::neutral`, `Switch::new/label/build` constructed from Jac | `direct_tree.jac`, `all_gates.jac` | `lib.rs` re-exports `Kit` and `Switch`; `switch_center=(160, 120)` asserted by `verify.py`; smoke check only |
| Typed `rune::El` return from a plain `pub fn` | `direct_058/` | Binding check only |
| `rune::Runtime` / `AppSpec` / `Env` / `Cx` / `Tx` (headless run, measure, press) | `lib.rs` `TreeApp`, `App`, `measure`, `press` | Driven from Rust; Jac sees `measure`/`press` results. Center coordinate is a basic layout smoke check |
| Rust `view(State::default(), Cx)` vs a Jac-built tree: `accessibility_json()` + `a11y_json()` byte-for-byte, `Color::hex()` of theme bg/text/accent | `all_gates.jac`, `lib.rs` `themed_*`, `tok_*`, `theme_*` | Only this fixture's tree. `Color`/`Theme` re-exported; typed `Color` from `tok_accent`/`theme_bg`/`theme_text` passed to `El.fill`/`El.color`; `Color.hex()` called from Jac. `verify.py` asserts `themed_tree_parity_passed`. Colors are not in the JSON, so `snap_tree.jac`'s PNG is compared byte for byte with the Rust view's under `--snapshot` |
| Pointer press into a retained handler | `retained.jac`, `ownership.jac` | `first=42 second=43` |
| Retained callback ownership (register, replace, close, late rejection, reentrant self-close rejection) | `ownership.jac`, `all_gates.jac`, `retained_*` in `lib.rs` | `registrations=8 releases=8 late_rejected=8`; reentrant close returns `-2`; live roots/registrations/in-flight are 1 inside the callback and zero after close |
| `wait flow` around Rune's event loop with a worker | `foreign_wait.jac`, `window.jac` | Worker progress is shown |
| Nested foreign waits; exception and closed-handle paths inside a wait | `nested_wait.jac`, `pump_click`/`wait_*` in `lib.rs` | Depth two; worker progresses in both waits; enters equal leaves; test-only counters |
| Real window, X click, `Tx::quit`, `rune::orderly_exit()` | `window.jac`, `verify_window.py` | One 420x400 window |
| Release single executable | `main.jac` | System libraries only |

## Callback APIs are a facade adapter

Jac closures reach Rune only through `on_press`, `retained_open/click/replace/close`
and the `extern "C"` callback in `check`. These are this fixture's adapter in
`lib.rs`, not Rune's own callback interface exposed to Jac. They do not show that
arbitrary Rune event handlers, signatures or lifetimes bind from Jac.

## Switch: Rust reference vs Jac

- **Exercised from Rust:** `rune_kit::Switch::new(state.on)` is built inside the Rust
  reference app and renders in the same tree the Jac executable measures.
- **Exercised from Jac:** `Kit.neutral(True)` and `Switch.new(True).label(...).build(kit)`
  are called from Jac (`direct_tree.jac`, `all_gates.jac`) after `lib.rs` re-exports
  `rune_kit::{Kit, Switch}`. The output `switch_center=(160, 120)` is asserted by
  `verify.py`. It is a smoke check of the layout center, not a widget test.
- **Typed colors, this fixture only:** see the themed row above. Direct `Theme` field access
  (`theme.bg`) does not bind in 0.6.1 (E1030), so `theme_bg`/`theme_text` getters are used.
- **Untested:** `Cx` constructed or read by Jac (no public constructor; Rust-side only),
  arbitrary colors and theme editing, full rendering, and the other rune-kit widgets.

## Editor adapter binding signatures (Milestone B; not exercised)

The plan defers the editor adapter to Milestone B but asks for its binding
signatures now. They are the public signatures at Rune `41cfc07`
(`crates/rune/src/el/{input,text}.rs`, `crates/rune-kit/src/controls/text_input/`,
`crates/rune-edit/src/`). **None is bound or called from Jac in this fixture**, and
the access closures cannot be bound as written: they return a borrow of the
application's state (`for<'a> Fn(&'a mut S) -> &'a mut TextEdit`), which Jac cannot
hold. #89's contract is a Rust-owned editor store addressed by a stable ID, with
typed edit operations and owned change notifications on the Jac side.

| Group | Signature | Status |
| --- | --- | --- |
| Field element | `text_input(edit: &TextEdit, style: TextStyle) -> El` (`rune::el::input`) | untested; takes a borrowed editor |
| State access (borrow-returning) | `El::on_edit<S: 'static>(self, f: impl for<'a> Fn(&'a mut S) -> &'a mut TextEdit + 'static) -> Self`; `TextInput::on_edit`, `TextField::on_edit` and the text-area variant have the same shape | **unbindable as written**: needs the ID-addressed store |
| Access helper | `edit_access<S, F: for<'a> Fn(&'a mut S) -> &'a mut TextEdit>(f: F) -> F` | Rust-only type helper |
| Submit / change | `El::on_submit<S: 'static>(self, f: impl Fn(&mut S, &mut Tx) + 'static) -> Self`; `TextInput::on_submit` and `TextField::on_submit` identical; `TextInput::on_change<S: 'static>(self, f: impl Fn(&mut S, &mut Tx) + 'static) -> Self` | needs a retained handler taking `&mut S, &mut Tx`; `Tx` is a borrow that must not escape |
| Controls | `TextInput::new(edit: &TextEdit) -> TextInput`, `TextInput::secure(self) -> Self`, `TextInput::build(self, k: &Kit) -> El`; `TextField::new(label: impl Into<String>, edit: &TextEdit) -> TextField`, `TextField::build(self, k: &Kit) -> El` | untested; builder `impl Into<String>` arguments bind on 0.6.1 |
| Model | `TextEdit::new(text: impl Into<String>) -> TextEdit` (`Clone + Default + PartialEq`; `pub text: String`), `replace_text(&mut self, impl Into<String>)`, `insert(&mut self, &str)`, `clear`, `selected(&self) -> &str`, `range(&self) -> (usize, usize)`, `set_caret(&mut self, byte: usize)`, `set_selection(&mut self, anchor: usize, focus: usize)`, `is_secure`, `set_single_line(&mut self, bool)` | untested; byte offsets on char boundaries; fields do not bind on 0.6.1 (E1030), so a store would expose methods |
| Input events | `TextEdit::key(&mut self, ev: &KeyEvent, layout: Option<&Layout<Ink>>) -> EditOutcome`, `key_in(&mut self, &KeyEvent, Option<TextFlow<'_>>) -> EditOutcome`, `ime(&mut self, ev: &Ime) -> EditOutcome`, `paste(&mut self, &str) -> EditOutcome`, `paste_html(&mut self, &str, &str) -> EditOutcome` | untested; event types are `KeyEvent`, `Key`, `Modifier`, `KeySide`, `MediaKey`, `KeyPlatform`, `Ime`, `Clause` (`rune-edit`) |
| Composition | `preedit(&self) -> Option<(&str, Option<(usize, usize)>)>`, `is_composing`, `preedit_clauses -> Vec<Clause>`, `cancel_composition`, `finish_composition -> bool` | untested; preedit is not part of `text` until committed |
| Rich text / HTML | `TextEdit::rich`, `from_html(&str)`, `to_html(&self) -> String`, `marks`, `blocks`, `insert_pill`, `replace_with_pill` | untested; outside the first proof |
| Window turn boundary | `App::turn_scope(self, enter: fn(&mut S), leave: fn(&mut S)) -> Self` (`crates/rune/src/app.rs`) | the plan's proposed per-turn hook; not wired in this fixture |

The rows come from the `pub` items of `rune-edit/src/{lib,input,ime,keys}.rs` and the
`on_*`/`new`/`build` methods of the text controls. This is a signature inventory,
not a classification of every symbol (history, pills and rich-text marks are larger).

## Untested

- `Cx` in Jac; arbitrary `Color`/theme construction and editing beyond `tok_theme(True)`/`tok_accent(0, True)`; direct `Theme` field access; full rendering; other rune-kit widgets.
- Foreign-thread drops (rejected rather than queued), queued work at close, and abnormal runtime teardown; tests cover normal close, replacement, contained callback exception, rejected self-close, nested waits, and a wait on a closed handle.
- Rune's `App::turn_scope` enter/leave hook: the wait depth counts the fixture's own foreign calls, not Rune's window turns.
- Component runtime: frames, keys, state, effects (planned after #90).

## Unsupported / known limitations

- Handles are per UI thread; dispatch or close from another thread is rejected, not marshalled.
- A plain Rust call keeps the program lock; only `wait flow` releases it (neojac #91 contract).
- On 0.6.1 the module `[patch.crates-io]` table is ignored, so the build needs the isolated
  `CARGO_HOME` workaround. [#174](https://github.com/jaseci-labs/neojac/issues/174) is closed
  (PR #178, post-0.6.1) but unverified here.
- The development build needs its `libneojac-rust-*.so` companion; the release build does not.
