#!/usr/bin/env bash
# Run a single build at a time in a memory-limited Linux user service.
set -euo pipefail
if (( $# == 0 )); then
    echo "Usage: $0 COMMAND [ARGS...]" >&2
    exit 2
fi
: "${XDG_RUNTIME_DIR:?requires a systemd user session}"
variables=()
for name in PATH XDG_CACHE_HOME NEOJAC_STORE_DIR CARGO_HOME CARGO_NET_OFFLINE \
    CARGO_BUILD_JOBS CARGO_PROFILE_DEV_DEBUG CARGO_PROFILE_DEV_INCREMENTAL \
    RUNE_PROBE_XKB_LIB_DIR LD_LIBRARY_PATH RUSTFLAGS; do
    if [[ -v "$name" ]]; then
        variables+=("--setenv=$name")
    fi
done
# Pin to one of the CPUs the caller is allowed to use.
cpu=$(awk '/^Cpus_allowed_list:/{split($2, cpus, /[-,]/); print cpus[1]}' /proc/self/status)
exec flock "$XDG_RUNTIME_DIR/rune-build.lock" \
    systemd-run --user --unit=rune-native-build --collect --pipe --wait --same-dir \
    -p MemoryMax="${RUNE_BUILD_MEMORY:-4608M}" "${variables[@]}" taskset -c "$cpu" "$@"
