#!/usr/bin/env bash
# Exercise the same .rt sources while bootstrapping the compiler.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed -e '1d' -e 's/^use std::os::linux;$/mod linux;/' src/main.rt > "$tmp/main.rs"
cp compat/linux.rs "$tmp/"
for f in src/*.rt; do
    [[ $f == src/main.rt ]] || ln -s "$PWD/$f" "$tmp/$(basename "$f" .rt).rs"
done
rustc --edition 2024 --test "$tmp/main.rs" -o out/tests
out/tests
rustc --edition 2024 -O "$tmp/main.rs" -o out/web-rustc
