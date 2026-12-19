# Dependency and owner ledger (#90)

This ledger separates pinned, reproducible inputs from external work still needed
for a defensible #90 completion. Repository ownership is known where possible;
individual assignees were not verified, so none are inferred.

| Dependency / gate | Repository or input | Current evidence | Owner / next action |
| --- | --- | --- | --- |
| Jac compiler and runtime | `jaseci-labs/neojac`; pinned binary `0.6.1` / build `1cf52dd988a8` | Version and digest are in `inputs.json`. Installed executable is `/data/home/.local/bin/neojac`. Fixture passes on this build. Compiler source checkout or per-change source owner is not recorded in this fixture. | neojac maintainers; identify paired source/build owner before claiming compiler-level guarantees. |
| Compiler module patch propagation (#174) | neojac issue #174; PR #178 (`69b631c`, merge `0b767821`) | Fix is merged on `main` after 0.6.1, but not tested against this fixture. | neojac maintainers; test a released compiler containing PR #178, then remove the isolated `CARGO_HOME` workaround only if it passes. |
| Typed binding regressions (#145, #146) | neojac | Resolved for the exercised fixture on 0.6.1; typed `El`, `Color`, `Theme` wrappers, and `Kit`/`Switch` are checked here. Direct `Theme` field reads remain unsupported in this compiler. | Recheck when changing compiler pins; broader re-export and generated-shim regressions belong in neojac tests. |
| Rune and rune-kit | `anomalyco/rune`, revision `41cfc073ca5845f1d689a41535d796f37a8f7eba` | Locked in `desktop/Cargo.toml` and `Cargo.lock`; eight workspace patches are documented in `inputs.json`. | Fixture maintainers; keep revision/features/patch set frozen for this proof. |
| XKB | libxkbcommon 1.7.0, static, compiler-built library | Source hash and build details are in `inputs.json`; current VM library path is an environment input, not committed evidence. | Fixture maintainer; keep the reproducible preparation command and verify library availability in CI. |
| Window/display and graphics adapter | VM `DISPLAY=:1`, Xvnc monitor `VNC-0`, 1280x800 | The interactive window test records the screenshot, a real click and Rune's own adapter report: `llvmpipe (LLVM 19.1.7, 256 bits)` over wgpu/Vulkan, device type Cpu, on X11. `vulkaninfo`, `glxinfo`, `lspci` and `/dev/dri` are unavailable, so no physical GPU or driver is exercised here. | VM/environment owner; repeat on a machine with a GPU if hardware-driver evidence is wanted. Software rendering is recorded explicitly. |
| Proof CI | Current checkout has `.github/workflows/release-check.yml` and `status.yml`; no dedicated Rune proof workflow was found. PR #176 Proof CI was skipped. | Local headless and interactive evidence exists, but is not currently enforced by a CI job. | neojac maintainers; add or enable a reproducible Linux proof job with the pinned compiler, XKB input, and retained artifacts. No GitHub changes were made in this work. |

## Compiler issues from the neojac 0.6.7 parity pass

The [Rune epic issue index](https://github.com/jaseci-labs/neojac/issues/89#issuecomment-7666229660)
links the standalone reproducers and Rune integration cases. The
[direct-call report](API_GAPS.md) tracks verified calls on the pinned Linux
profile. Unverified calls include both confirmed compiler failures and calls
that still need a native release check.

| Signature or behavior | Upstream report |
| --- | --- |
| Opaque Rust options, instantiated aliases and lifetime-bearing receivers | [#255](https://github.com/jaseci-labs/neojac/issues/255), [#265](https://github.com/jaseci-labs/neojac/issues/265), [#268](https://github.com/jaseci-labs/neojac/issues/268) |
| Generic constructors and methods with their own type parameters | [#256](https://github.com/jaseci-labs/neojac/issues/256), [#271](https://github.com/jaseci-labs/neojac/issues/271) |
| Fixed arrays, mutable receiver returns and Rust function pointers | [#257](https://github.com/jaseci-labs/neojac/issues/257), [#258](https://github.com/jaseci-labs/neojac/issues/258), [#259](https://github.com/jaseci-labs/neojac/issues/259) |
| Opaque callback payloads and callback exception handling | [#260](https://github.com/jaseci-labs/neojac/issues/260), [#196](https://github.com/jaseci-labs/neojac/issues/196), [#197](https://github.com/jaseci-labs/neojac/issues/197) |
| Generic collections, enum vectors and iterator associated-item inference | [#261](https://github.com/jaseci-labs/neojac/issues/261), [#262](https://github.com/jaseci-labs/neojac/issues/262), [#267](https://github.com/jaseci-labs/neojac/issues/267) |
| Consuming deref methods, opaque `u128` and public fields | [#263](https://github.com/jaseci-labs/neojac/issues/263), [#266](https://github.com/jaseci-labs/neojac/issues/266), [#269](https://github.com/jaseci-labs/neojac/issues/269) |
| Debug Rust `wait flow`, native static artifact paths and typed native JSX | [#264](https://github.com/jaseci-labs/neojac/issues/264), [#270](https://github.com/jaseci-labs/neojac/issues/270), [#245](https://github.com/jaseci-labs/neojac/issues/245) |
| A Rust module and re-exported function share one path | [#272](https://github.com/jaseci-labs/neojac/issues/272) |

## Local reproduction inputs

Use `README.md` and `verify.py` for the headless/release command, and
`verify_window.py` for the interactive X-window test. `STATUS.md` is the current
gate matrix; `API_INVENTORY.md` bounds the exercised API surface. The current
worktree records verification of only the checks explicitly shown there; an
ignored artifact is not a substitute for the command and log that produced it.
