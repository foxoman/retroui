#!/bin/sh
# The sizes of a first app held to their budgets (0.99.47): Hello built `retrokit small`, `small
# --lean`, `tiny --looks:classic` and `tiny --gpu`, each a little under the number beside it. A module that hooks
# itself into every program (a table filled as it loads, a proc added to a hook at its top level) is
# found here the day it comes, not a megabyte later.
#
#   sh tools/sizecheck.sh            (Linux; clang and lld for the tiny one)
#
# Over its budget: `retrokit small examples/hello.nim --why` says which module grew. A budget is
# raised by hand, with why in the CHANGELOG.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -eu
cd "$(dirname "$0")/.."
out=build/sizes
mkdir -p "$out"
nim c -d:release --hints:off --warnings:off -o:"$out/retrokit" src/retrokit.nim
bad=0
one() {
  name=$1; most=$2; shift 2
  "$out/retrokit" "$@" -o:"$out/$name" > "$out/$name.log" 2>&1 || { tail -5 "$out/$name.log"; exit 1; }
  size=$(wc -c < "$out/$name")
  if [ "$size" -gt "$most" ]; then
    echo "sizecheck: $name is $size bytes, over its budget of $most"
    bad=1
  else
    echo "sizecheck: $name $size bytes (at most $most)"
  fi
  [ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "- $name: $size bytes (at most $most)" >> "$GITHUB_STEP_SUMMARY"
}
one hello-small 4700000 small examples/hello.nim
one hello-lean 2500000 small examples/hello.nim --lean
if command -v clang > /dev/null && command -v ld.lld > /dev/null; then
  one hello-tiny 1032000 tiny examples/hello.nim --looks:classic
  # (0.99.63: two kilobytes more for the GPU's: a window that goes to one drawer, the screen's own rate)
  one hello-tiny-gpu 1486000 tiny examples/hello.nim --looks:classic --gpu
else
  echo "sizecheck: no clang and lld: the tiny one not built"
fi
exit $bad
