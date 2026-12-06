# HISTORICAL — restored research fixture

This directory is the research probe from commit 9e8bdc7 ("feat(ui): add bounded native Rune integration proof"), restored byte-for-byte as historical evidence. It was removed from the tree later; it is restored here per plans/rune-integration-proof.md.

- Files are unmodified from 9e8bdc7 (Cargo.toml, README.md, build.rs, compat.c, main.jac, src/lib.rs, src/main.rs). The original README.md is unchanged and describes the old research flow (a Jac caller loading a probe shared library through a C ABI).
- It is not the acceptance artifact. The new proof lives in examples/rune_native_proof/ (see its STATUS.md and VALIDATION.md); results there are new, and nothing here was re-run or re-validated by this restoration.
- No results JSON existed in that commit's probe directory, so none is restored.
- Cargo.lock was not in this directory at 9e8bdc7.
