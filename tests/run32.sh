#!/bin/sh
# The headless tests as 32-bit programs: `int` has 32 bits there, as in
# WebAssembly (`retrokit web`), so a number that only fits in 64 bits
# (a checksum, a color, a size of a big file) shows up as a RangeDefect.
# Needs gcc-multilib and the 32-bit X11 libraries (Debian, Ubuntu:
# dpkg --add-architecture i386; apt install gcc-multilib libx11-6:i386
# libxext6:i386 libxrandr2:i386 libxcursor1:i386 libxi6:i386; libegl1:i386 libgles2:i386 libgl1-mesa-dri:i386 for
# the GPU's drawing, whose tests skip themselves without).
#
#   sh tests/run32.sh [test_name ...]       (all of `nimble test`'s else)
#   RETRO_SHARD=2/3 sh tests/run32.sh        (0.99.38) every third test from the second: a part
#                                            of them (tests/runall.sh's)
#   RETRO32_UBSAN=1 sh tests/run32.sh ...    (and under UBSan: a shift of 32
#                                            on a 32-bit `uint` is undefined
#                                            in C, and WebAssembly's optimizer
#                                            makes anything of it)
#
# Exit code: the number of tests that failed.

set -u
cd "$(dirname "$0")/.."
OUT=${RETRO32_OUT:-$(mktemp -d)}
mkdir -p "$OUT"
JOBS=${RETRO32_JOBS:-4}
# (0.99.58: Mesa's processor-drawn GL, 32-bit, leaves the soft edge of a rounded corner out with vectors of 256 bits -- the
# same program is right with 128, and as a 64-bit one with either. It is Mesa's: the tests ask for 128)
export LP_NATIVE_VECTOR_WIDTH=${LP_NATIVE_VECTOR_WIDTH:-128}
# (0.99.59: a folder of its own for the shaders Mesa keeps: one filled by many runs, some with other vectors, gave a shader back
# whose texture calls did not fit, and 32-bit Vulkan ended in it -- the kit's programs and an empty folder are right)
export MESA_SHADER_CACHE_DIR=${MESA_SHADER_CACHE_DIR:-$OUT/mesa}
mkdir -p "$MESA_SHADER_CACHE_DIR"
if [ $# -gt 0 ]; then
  tests="$*"
else
  tests=$(tr '\n' ' ' < retroui.nimble | sed -n 's/.*task test,[^[]*\[\([^]]*\)\].*/\1/p' | tr -d '",')
fi
if [ -n "${RETRO_SHARD:-}" ]; then
  # (0.99.38: every test as a 32-bit program under UBSan took more than its four hours on CI's
  # runner, cancelled each night -- split in parts)
  tests=$(printf '%s\n' $tests | awk -v s="${RETRO_SHARD%/*}" -v n="${RETRO_SHARD#*/}" '(NR - 1) % n == s - 1' | tr '\n' ' ')
fi
SAN_C=""
SAN_L=""
if [ "${RETRO32_UBSAN:-0}" = 1 ]; then
  SAN_C="-fsanitize=undefined -fno-sanitize-recover=undefined -fno-sanitize=alignment"
  SAN_L="-fsanitize=undefined"
fi
one() {
  t=$1
  src=$t
  flags=""
  # (0.99.18: a test's own flags, as tests/runall.sh gives them)
  case $t in
    test_fontsoption-ui) src=test_fontsoption; flags="-d:retroFonts=ui" ;;
    test_noalloc|test_restall) flags="-d:nimAllocStats -d:nimOrcStats" ;;
    test_inks) flags="-d:retroInkCheck" ;;
  esac
  # (SSE for the floats, not the x87's 80 bits: as WebAssembly computes them)
  if nim c -r --hints:off --warnings:off $flags --cpu:i386 --passC:"-m32 -msse2 -mfpmath=sse $SAN_C" \
       --passL:"-m32 $SAN_L" \
       --nimcache:"$OUT/c_$t" -o:"$OUT/$t" "tests/$src.nim" > "$OUT/$t.log" 2>&1; then
    echo "ok   $t"
  else
    echo "FAIL $t ($OUT/$t.log)"
    # (how it failed: the sanitizer's "runtime error", a Defect, the last of its output -- the
    # log is not kept by the CI)
    grep -m5 "Error\|Defect\|FAIL\|runtime error\|SUMMARY" "$OUT/$t.log" | sed 's/^/       /'
    grep -v "^\s*$" "$OUT/$t.log" | tail -15 | sed 's/^/     | /'
  fi
  rm -rf "$OUT/c_$t" "$OUT/$t"
}
# (0.99.35: one run, as the pool below asks for it)
if [ "${RETRO32_ONE:-}" != "" ]; then one "$RETRO32_ONE"; exit 0; fi
export OUT SAN_C SAN_L
# (0.99.35: a pool of $JOBS -- each test started as one ends; in fours, each four waited for its
# slowest, and CI's 32-bit run passed its two hours)
printf '%s\n' $tests | xargs -P "$JOBS" -I{} env RETRO32_ONE={} sh "$0" | tee "$OUT/summary"
# (one that failed among the others run again alone: "flaky" when it passes then, as
# tests/runall.sh does)
for t in $(sed -n 's/^FAIL \([^ ]*\).*/\1/p' "$OUT/summary"); do
  if RETRO32_ONE=$t sh "$0" | grep -q "^ok"; then
    echo "flaky $t (failed among the others, passed alone)"
    sed -i "s/^FAIL $t .*/flaky $t/" "$OUT/summary"
  # (0.99.58: Mesa's llvmpipe makes wrong code of some shaders for 32 bits -- a picture's rounded corners left square,
  # right as a 64-bit program --: one that draws right with its other driver, plain C, is not the kit's failure)
  elif RETRO32_ONE=$t GALLIUM_DRIVER=softpipe sh "$0" | grep -q "^ok"; then
    echo "driver $t (failed with Mesa's llvmpipe, passed with its softpipe)"
    sed -i "s/^FAIL $t .*/driver $t/" "$OUT/summary"
  else
    echo "FAIL $t, alone too"
  fi
done
failed=$(grep -c "^FAIL" "$OUT/summary")
echo "32-bit: $failed failed"
exit "$failed"
