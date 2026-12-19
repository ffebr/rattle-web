#!/usr/bin/env bash
# The upstream helper asks Cargo to resolve each exact crate separately.
# Some locked versions were later yanked. Prefer their already downloaded sources.
set -euo pipefail
cd "${1:?Pass the path to the upstream checkout}/rattle"
if [[ -f build/notices/README.md ]]; then exit 0; fi
if [[ -e build/notices ]]; then echo "Check the existing build/notices first" >&2; exit 1; fi
helper=$(mktemp build/notices-XXXXXXXX.sh)
trap 'rm -f "$helper"' EXIT
sed '/^  manifest=$(cargo metadata/i\
  local cached=( "${CARGO_HOME:-$HOME/.cargo}"/registry/src/index.crates.io-*/"$1-$2"/Cargo.toml )\
  if [[ -f ${cached[0]} ]]; then manifest=${cached[0]}; else
/^  license=$(sed/i\
  fi
' bootstrap/notices.sh > "$helper"
bash "$helper"
