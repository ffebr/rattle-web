#!/usr/bin/env bash
# Merge the matching artifacts of a complete upstream bootstrap into release archives.
set -euo pipefail
cd "$(dirname "$0")/.."
upstream=$(realpath "${1:?Pass the path to the upstream checkout}")
dest=$(realpath -m "${2:?Pass an output directory}")
rev=3237c1496bb7566637d2bacf51c67d8c984d4e56
[[ $(git -C "$upstream" rev-parse HEAD) == "$rev" ]]
build="$upstream/rattle/build"
cmp "$build/stage4/rattle" "$build/stage5/rattle"
cmp "$build/stage5/rattle" "$build/rattle"
test -s "$build/notices/README.md" || { echo 'Run rattle/bootstrap/notices.sh first.' >&2; exit 1; }
mkdir -p "$dest"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
archive() {
    local root=$1 name=$2
    cp -r "$build/notices" "$work/$root/notices"
    cp "$upstream"/{LICENSE,NOTICE} "$work/$root/"
    echo "https://github.com/anthropics/rattle/tree/$rev" > "$work/$root/UPSTREAM"
    (cd "$work/$root"; find . -type f ! -name SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS)
    tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$work" -cf - "$root" |
        gzip -n -3 > "$dest/$name.tar.gz"
}
sdk="$work/rattle-sdk"
mkdir -p "$sdk"/{bin,lib}
install -m755 "$build/rattle" "$build/cargo/release/antt" "$sdk/bin/"
cp "$build"/stage5/{core,os,access,heap,global,alloc,std}.{object,interface,codegen-interface,bodies} "$sdk/lib/"
archive rattle-sdk rattle-sdk-linux-x86_64
RATTLE_SDK="$sdk" bash build.sh
web="$work/rattle-web-linux-x86_64"
mkdir -p "$web"
cp examples/native_web/{out/web,schema.sql,smoke.sh,test.py} "$web/"
cp README.md "$web/"
archive rattle-web-linux-x86_64 rattle-web-linux-x86_64
stages="$work/rattle-stages"
mkdir -p "$stages"/stage{0..5}
install -m755 "$sdk/bin/antt" "$stages/stage0/"
install -m755 "$build/stage1/bootstrap" "$stages/stage1/"
for i in 2 3 4; do
    install -m755 "$build/stage$i/rattle" "$stages/stage$i/"
done
# Stage 4 and stage 5 match. A tar hard link avoids shipping the same bytes twice.
ln "$stages/stage4/rattle" "$stages/stage5/rattle"
archive rattle-stages rattle-stages-linux-x86_64
(cd "$dest"; sha256sum rattle-{sdk,stages,web}-linux-x86_64.tar.gz > SHA256SUMS)
