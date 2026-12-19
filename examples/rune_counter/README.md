# Headless Rune counter

[main.jac](main.jac) builds a button and a Rune Kit switch through the
[local Rune library](../../libraries/rune_api). The native `press` helper
lays out the tree in a 320 by 240 viewport, finds the button by key, and sends
two pointer down and up pairs to its center. Both calls reach the same Jac
closure. The application checks that the closure ran twice.

Follow the [Linux setup](../rune_native_proof/PACKAGE_VALIDATION.md), set
`RUNE_SOURCE` to the local Rune checkout and run from the repository root.

```sh
python3 examples/rune_native_proof/verify_package.py \
  --rune-source "$RUNE_SOURCE" --binary-out /tmp/rune-counter
/tmp/rune-counter
```

The verifier stages the package and consumer, builds the `counter` app from
[archwire.jac](archwire.jac) and checks the output. Expect one line showing
the button center and `first=1 second=2`. For an interactive Rune window,
see the separate [component example](../rune_native_proof/README.md).
