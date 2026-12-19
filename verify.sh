#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
rev=3237c1496bb7566637d2bacf51c67d8c984d4e56
sdk=${RATTLE_SDK:-"$PWD/rattle-sdk"}
upstream=${RATTLE_UPSTREAM:-"$PWD/.upstream"}
if [[ ! -d "$upstream" ]]; then
    [[ -x "$sdk/bin/rattle" ]] || { echo "Extract the SDK first." >&2; exit 1; }
    git init -q "$upstream"
    git -C "$upstream" fetch --quiet --depth=1 https://github.com/anthropics/rattle.git "$rev"
    git -C "$upstream" checkout --quiet --detach FETCH_HEAD
fi
[[ $(git -C "$upstream" rev-parse HEAD) == "$rev" ]] || { echo "Expected Rattle $rev" >&2; exit 1; }
root="$upstream/rattle"
if [[ ! -x "$root/build/rattle" ]]; then
    install -D -m755 "$sdk/bin/rattle" "$root/build/rattle"
fi
pkg=$(mktemp -d "$root/examples/pg_bounds_demo_XXXXXXXX")
trap 'rm -rf "$pkg"' EXIT
cp -r examples/pg_bounds/{BUILD.bazel,demo.sh,src,proofs} "$pkg/"
bash "$pkg/demo.sh"
