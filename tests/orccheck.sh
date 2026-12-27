#!/bin/sh
# Nothing made on one thread and let go of on another while it is still on the first one's list (0.99.52, Qaws').
# ORC keeps a list of what may be in a cycle for each thread, and writes in each such `ref` its place on it: let
# go of on another thread, that place is somebody else's there -- a crash now and then, mostly as the program
# ends. A copy of Nim's library that looks at the place first says so each time, with where it was; the tests
# are run on it. The mend: `handOver()` (retroui/busy), the last thing the thread does before it gives.
#
#   sh tests/orccheck.sh                    every test
#   sh tests/orccheck.sh test_photo ...     these
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -e
cd "$(dirname "$0")/.."
lib=$(nim --verbosity:0 --eval:'import std/os; echo getCurrentCompilerExe().parentDir.parentDir / "lib"' 2>/dev/null | tail -1)
[ -f "$lib/system/orc.nim" ] || lib=$(dirname "$(dirname "$(readlink -f "$(command -v nim)")")")/lib
to=${RETRO_ORC_LIB:-build/orclib}
if [ ! -f "$to/checked" ]; then
  mkdir -p "$to"
  cp -r "$lib/." "$to/"
  python3 - "$to/system/orc.nim" <<'P'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
i = s.index("proc unregisterCycle(s: Cell) =")
j = s.index("roots.d[idx] = ", i)
k = s.rindex("\n", 0, j) + 1
s = s[:k] + '''  if idx >= roots.len or idx < 0 or roots.d[idx][0] != s:
    cfprintf(cstderr, "[ORC: of another thread's list] place %ld of %ld\\n", idx, roots.len)
    writeStackTrace()
    rawQuit 99
''' + s[k:]
open(p, "w", encoding="utf-8").write(s)
P
  touch "$to/checked"
fi
# (the compiler's own folder, which the designer uses, is beside the library that was copied)
RETRO_TEST_FLAGS="--lib:$(cd "$to" && pwd) --path:$(dirname "$lib") ${RETRO_TEST_FLAGS:-}" RETRO_TEST_OUT=${RETRO_TEST_OUT:-build/orc} sh tests/runall.sh "$@"
