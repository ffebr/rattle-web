#!/usr/bin/env bash
# Check the application with the AnTT reference front end after bootstrap has
# named std. This is a diagnostic only, not a proof or a replacement for linking.
set -euo pipefail
cd "$(dirname "$0")/../../.."
repo=$PWD
old=$repo/build/stage1/bootstrap.work
here=$repo/reference/stage0
export ANTT=$repo/build/cargo/release/antt
export imports=$here/imports
export ANTT_CACHE_DIR=$repo/build/webparse/cache
[[ -s $old/src/StepCrate_std_lemmas.antt ]] || {
    echo 'Wait until bootstrap.sh has processed names: std_lemmas.' >&2
    exit 1
}
mkdir -p build/webparse
work=$(mktemp -d "$repo/build/webparse/web.XXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"
mkdir src input_src
cp "$old/antt-project.json" .
source "$repo/bootstrap/modules.sh"
crates=()
for c in core os access global alloc heap std; do
    cp "$old/src/Crate_$c.antt" src/
    echo "pub mod Crate_$c" >> src/Lib.antt
    crates+=("Crate_$c")
done
# This minimal compiler does not implement cfg(test). Both test modules
# are at the ends of their files. The regular compiler uses src/ directly.
for file in "$repo"/examples/native_web/src/*.rt; do
    sed '/^#\[cfg(test)\]/,$d' "$file" > "input_src/$(basename "$file")"
done
manifest=$work/input
echo "native_web $work/input_src/main.rt core std" > "$manifest"
# Load the same parser and batch writer that bootstrap uses.
source <(sed -n '/^with_strings()/,/^# Names,/{ /^# Names,/!p; }' "$here/stage0.sh")
# The first compiler crate after std has exactly these dependencies.
sed 's/std_lemmas/native_web/g' "$old/src/StepCrate_std_lemmas.antt" >src/StepCrate_native_web.antt
echo "pub mod StepCrate_native_web" >> src/Lib.antt
"$ANTT" nf --whole --step-limit 400000000000 --memory-limit 10GiB \
    src/StepCrate_native_web.antt value >Crate_native_web
grep -q '^record {failures = \[\]' Crate_native_web || { head -c 500 Crate_native_web; exit 1; }
step Crate_native_web Named </dev/null
every='(λ _. no_item)'
for c in "${crates[@]}" Crate_native_web; do every="(then_named $every $c)"; done
echo "items_of $every Crate_native_web" | define Seen_web Items "${crates[@]}" Crate_native_web
mapfile -t bounds < <(grep -o 'count = [0-9]*' Crate_native_web | cut -d' ' -f3)
[[ ${#bounds[@]} == 2 && ${bounds[1]} -gt ${bounds[0]} ]]
echo "translate_batch Seen_web ${bounds[0]} ${bounds[1]}" | evaluate MirWeb Translated Seen_web
grep -q '^record {failures = \[\]; skipped = \[\]; definitions = RattleReference' MirWeb ||
    { head -c 500 MirWeb; exit 1; }
echo "Reference MIR for native_web, IDs [${bounds[0]}, ${bounds[1]}), no failures or skipped definitions."

[[ ${1:-} == --binary ]] || exit 0
# Reuse the standard library only, whose IDs precede the application.
output=$repo/examples/native_web/out/web-antt
mkdir -p "$(dirname "$output")"
# Stage 0 recognizes only the syscall names needed by the compiler.
# Extend the name table in a private copy. The kernel ABI and backend stay unchanged.
mkdir -p reference/stage0
cp -rL "$repo/reference/src" reference/
cp -rL "$repo/reference/stage0/src" reference/stage0/
for dir in reference reference/stage0; do
    sed "s|: \"\\([.m]\\)|: \"$repo/$dir/\\1|g" "$repo/$dir/antt-project.json" > "$dir/antt-project.json"
done
sed -i "s|\"RattleReference\": \"[^\"]*\"|\"RattleReference\": \"$work/reference\"|g; s|\"RattleStage0\": \"[^\"]*\"|\"RattleStage0\": \"$work/reference/stage0\"|g" antt-project.json reference/stage0/antt-project.json
sed -i 's/"statx", "report" \]/"statx", "report", "listen", "bind", "connect", "socket", "accept4_no_address", "sendto", "clock_gettime", "setsockopt_reuseaddr", "poll" ]/' reference/src/Encoding/Lang.antt
cp src/Seen_web.antt src/Every.antt
echo "pub mod Every" >> src/Lib.antt
echo "main_id Every" | evaluate Main ℕ Every
[[ $(cat Main) != 0 ]] || { echo "main must return ExitCode"; exit 1; }
echo "Entry point $(cat Main)"
echo "built_in_traits Every" | step BuiltIn 'List (List ℕ × ℕ)' Every
echo "definers Every" | step Definers 'List (ℕ × ℕ)' Every
cuts=(0)
while read -r n; do
    cuts+=("$n")
    if [[ $n == "${bounds[0]}" ]]; then break; fi
done < <(grep -oE '[0-9]+' "$old/Ends")
[[ ${cuts[-1]} == "${bounds[0]}" ]]
echo "Loading $((${#cuts[@]} - 1)) standard library MIR batches"
cp "$old/src/Seen_std.antt" src/
echo "pub mod Seen_std" >> src/Lib.antt
# Re-translate only the three std::os::linux modules referencing these calls.
for n in 25076 25178 25240; do
    expr=$(sed -n 's/^value = //p' "$old/src/StepMir$n.antt")
    echo "$expr" | step "Mir$n" Translated Seen_std
done
for n in "${cuts[@]:0:${#cuts[@]}-1}"; do
    [[ ! -s src/Mir$n.antt ]] || continue
    if ! test -s "$old/src/Mir$n.antt"; then
        echo "Missing $old/src/Mir$n.antt, wait for the MIR pass." >&2; exit 1
    fi
    ln -s "$old/src/Mir$n.antt" "src/Mir$n.antt"
    echo "pub mod Mir$n" >> src/Lib.antt
done
cp MirWeb "Mir${bounds[0]}"
step "Mir${bounds[0]}" Translated < /dev/null
cuts+=("${bounds[1]}")
limits="(record { max_type_depth = DEFAULT_TYPE_DEPTH })"
source <(sed -n '/^search() {/,/^}/p' "$here/stage0.sh")
echo "program_of $limits BuiltIn Definers $(cat Main) (λ id. $(search 0 $(("${#cuts[@]}" - 1))))" |
  define Whole Source BuiltIn Definers $(printf 'Mir%s ' "${cuts[@]:0:${#cuts[@]}-1}")
export JOBS=2
"$repo/bootstrap/assemble.sh" made
[[ ! -s stubs ]] || { cat stubs >&2; exit 1; }
install -m 755 made "$output"
echo "Built $output"
