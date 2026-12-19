#!/usr/bin/env bash
# Build the development executable with Rattle's own bootstrap tools.
# Like bootstrap.sh, this does not verify contracts or produce a verdict.
set -euo pipefail
cd "$(dirname "$0")/../.."
source bootstrap/steps.sh
pkg=examples/native_web
out=$pkg/out
compiler=${RATTLE:-build/rattle}
stage=${STAGE:-build/stage5}
[[ -x $compiler ]] || { echo "Missing $compiler. Run ./bootstrap.sh in rattle/ first." >&2; exit 1; }
mkdir -p "$out"
work=$(mktemp -d "$out/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
# Reuse only the matching standard-library artifacts, never the compiler's main.
for crate in $(crates library/std); do
    for ext in object interface codegen-interface; do
        file="$(name "$crate").$ext"
        [[ -s $stage/$file ]] || { echo "Missing $stage/$file" >&2; exit 1; }
        ln -s "$PWD/$stage/$file" "$work/$file"
    done
done
source_step "$compiler" "$work" "$pkg" object
link "$compiler" "$work" native_web
install -m 755 "$work/native_web" "$out/web"
echo "Built $out/web with $compiler"
