#!/usr/bin/env bash
# Standalone development build with the release SDK.
set -euo pipefail
cd "$(dirname "$0")"
sdk=${RATTLE_SDK:-"$PWD/rattle-sdk"}
if [[ ! -x "$sdk/bin/rattle" ]]; then
    echo 'Extract rattle-sdk-linux-x86_64.tar.gz here or set RATTLE_SDK.' >&2
    exit 1
fi
sdk=$(realpath "$sdk")
cd examples/native_web
mkdir -p out
tmp=$(mktemp -d out/tmp.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
flags=(--library-crates core,os,access,heap,global,alloc,std --crate-name native_web)
interfaces=()
for dep in core std; do
    interfaces+=(--interface "$sdk/lib/$dep.interface" --codegen-interface "$sdk/lib/$dep.codegen-interface")
done
"$sdk/bin/rattle" object "${flags[@]}" --output "$tmp/native_web.object" \
    "${interfaces[@]}" --baseline src/main.rt
"$sdk/bin/rattle" link "${flags[@]}" --output "$tmp/web" --unproved \
    "$sdk"/lib/{access,alloc,core,global,heap}.object "$tmp/native_web.object" "$sdk"/lib/{os,std}.object
chmod +x "$tmp/web"
mv "$tmp/web" out/web
echo 'Built examples/native_web/out/web'
