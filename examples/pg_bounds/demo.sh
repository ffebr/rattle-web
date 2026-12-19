#!/usr/bin/env bash
# Run from a full Linux checkout, after building the Rattle compiler.
set -euo pipefail
cd "$(dirname "$0")/../.."
pkg=examples/$(basename "$(dirname "$0")")
bazel build "//$pkg:pg_bounds"
tmp=$(mktemp -d examples/pg_bounds_bad_XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
cp -r "$pkg"/{BUILD.bazel,src,proofs} "$tmp/"
sed -i 's/if size < 4 {/if size <= 4 {/' "$tmp/src/lib.rt"
echo 'Trying size <= 4 in a temporary copy...'
if bazel build "//$tmp:pg_bounds" >"$tmp/log" 2>&1; then
    echo 'Unexpectedly accepted a broken implementation' >&2
    exit 1
fi
cat "$tmp/log"
grep -q 'goal .*clause-complete' "$tmp/log"
echo 'The changed guard fails the completeness proof.'
