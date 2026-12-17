#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Clang inside NeoJac reads the matching header. No npm client is required.
test "$(uname -sm)" = "Linux x86_64" || { echo 'This sample targets Linux x86-64 with glibc.' >&2; exit 1; }
compiler=${NEOJAC:-neojac}
version=0.9.18
digest=740ffa184c85fe5504bbabdc0ced2008e7c6de66d529cede03e6edf053d30a79a48c198981b9d525f8ef1b239f46f72b847b668f8876bd430bf36edc98fd2d60
if ! (sha256sum -c --status ot/checksums.txt 2>/dev/null); then
    temp=$(mktemp -d)
    trap 'rm -rf "$temp"' EXIT
    curl -fsSL --retry 2 "https://registry.npmjs.org/@opentui/core-linux-x64/-/core-linux-x64-$version.tgz" -o "$temp/core.tgz"
    printf '%s  %s\n' "$digest" "$temp/core.tgz" | sha512sum -c -
    tar -xzf "$temp/core.tgz" -C "$temp" package/opentui.h package/libopentui.so
    cp "$temp/package/opentui.h" "$temp/package/libopentui.so" ot/
fi
sha256sum -c ot/checksums.txt
"$compiler" build main.jac -o counter
"$compiler" build demo.jac -o demo
