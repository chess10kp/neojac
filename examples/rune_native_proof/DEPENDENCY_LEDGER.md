# Dependency and owner ledger (#90)

This ledger separates pinned, reproducible inputs from external work still needed
for a defensible #90 completion. Repository ownership is known where possible;
individual assignees were not verified, so none are inferred.

| Dependency / gate | Repository or input | Current evidence | Owner / next action |
| --- | --- | --- | --- |
| Jac compiler and runtime | `jaseci-labs/neojac`; pinned binary `0.6.1` / build `1cf52dd988a8` | Version and digest are in `inputs.json`. Installed executable is `/data/home/.local/bin/neojac`. Fixture passes on this build. Compiler source checkout or per-change source owner is not recorded in this fixture. | neojac maintainers; identify paired source/build owner before claiming compiler-level guarantees. |
| Compiler module patch propagation (#174) | neojac issue #174; PR #178 (`69b631c`, merge `0b767821`) | Fix is merged on `main` after 0.6.1, but not tested against this fixture. | neojac maintainers; test a released compiler containing PR #178, then remove the isolated `CARGO_HOME` workaround only if it passes. |
| Typed binding regressions (#145, #146) | neojac | Resolved for the exercised fixture on 0.6.1; typed `El`, `Color`, `Theme` wrappers, and `Kit`/`Switch` are checked here. Direct `Theme` field reads remain unsupported in this compiler. | Recheck when changing compiler pins; broader re-export and generated-shim regressions belong in neojac tests. |
| Rune and rune-kit | `anomalyco/rune`, revision `41cfc073ca5845f1d689a41535d796f37a8f7eba` | Locked in `native/Cargo.toml` and `Cargo.lock`; eight workspace patches are documented in `inputs.json`. | Fixture maintainers; keep revision/features/patch set frozen for this proof. |
| XKB | libxkbcommon 1.7.0, static, compiler-built library | Source hash and build details are in `inputs.json`; current VM library path is an environment input, not committed evidence. | Fixture maintainer; keep the reproducible preparation command and verify library availability in CI. |
| Window/display and graphics adapter | VM `DISPLAY=:1`, Xvnc monitor `VNC-0`, 1280x800 | The interactive window test records the screenshot, a real click and Rune's own adapter report: `llvmpipe (LLVM 19.1.7, 256 bits)` over wgpu/Vulkan, device type Cpu, on X11. `vulkaninfo`, `glxinfo`, `lspci` and `/dev/dri` are unavailable, so no physical GPU or driver is exercised here. | VM/environment owner; repeat on a machine with a GPU if hardware-driver evidence is wanted. Software rendering is recorded explicitly. |
| Proof CI | Current checkout has `.github/workflows/release-check.yml` and `status.yml`; no dedicated Rune proof workflow was found. PR #176 Proof CI was skipped. | Local headless and interactive evidence exists, but is not currently enforced by a CI job. | neojac maintainers; add or enable a reproducible Linux proof job with the pinned compiler, XKB input, and retained artifacts. No GitHub changes were made in this work. |

## Local reproduction inputs

Use `README.md` and `verify.py` for the headless/release command, and
`verify_window.py` for the interactive X-window test. `STATUS.md` is the current
gate matrix; `API_INVENTORY.md` bounds the exercised API surface. The current
worktree records verification of only the checks explicitly shown there; an
ignored artifact is not a substitute for the command and log that produced it.
