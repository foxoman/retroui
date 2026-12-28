#!/bin/sh
# What GitHub's CI checks, run here before a release (or before you push):
# the warnings on every system, the tests, a short fuzz,
# the Android driver on a fake Android, the tests as WebAssembly under Node
# (when clang, wasm-ld and node are here), the tools built, the live check
# and the pixel compare compiled (they run on the systems workflow), the
# workflows' YAML read, Retro Atelier's Windows .exe (with zig 0.15 and with MinGW, when here).
#
#   sh tools/cicheck.sh          (from the repository's root)
#   sh tools/cicheck.sh quick    (no fuzz, no WebAssembly, the warnings of the
#                                 modules and tools only)
#
# Ends with the number of steps that failed; the output of each is in
# build/cicheck/.
set -u
out=build/cicheck
mkdir -p "$out"
quick=${1:-}
failed=0
step() {
  # step NAME COMMAND...
  name=$1; shift
  printf '%-44s' "$name"
  start=$(date +%s)
  if "$@" > "$out/$name.log" 2>&1; then
    echo "ok   ($(( $(date +%s) - start )) s)"
  else
    echo "FAIL ($out/$name.log)"
    tail -15 "$out/$name.log" | sed 's/^/    /'
    failed=$((failed + 1))
  fi
}
step writecheck python3 tools/writecheck.py
step scalecheck python3 tools/scalecheck.py
step pragmacheck python3 tools/pragmacheck.py
step docscheck python3 tools/docscheck.py
step controlscheck python3 tools/controlscheck.py
if [ "$quick" = quick ]; then
  step warnings sh tools/warncheck.sh quick
else
  step warnings sh tools/warncheck.sh
fi
step workflows python3 -c "
import yaml, glob
for f in sorted(glob.glob('.github/workflows/*.yml')): yaml.safe_load(open(f))"
step tests nimble test -y
if [ "$quick" != quick ]; then
  step fuzz sh -c 'nim c -r -d:release --hints:off tests/fuzz/fuzz.nim tests/fuzz/seeds 2000 &&
    nim c -r -d:release --hints:off tests/fuzz/fuzzui.nim 200 &&
    for f in fuzz_store fuzz_models fuzz_maps; do nim c -r -d:release --hints:off tests/fuzz/$f.nim 500 || exit 1; done'
fi
# (0.99.50: the guide's examples read and seen in every look, as CI has them: 0.99.49 went out with a grayed
# word it took for a pale one and placeholders too pale to see; and the newest tests as 32-bit programs,
# where a phone's or a page's `int` is 32 bits -- gcc -m32 wanted, else left out)
if [ "$quick" != quick ]; then
  step guide-words sh -c 'nim c -d:release -d:retroInkCheck --hints:off --warnings:off -o:build/shotinks tools/shots.nim &&
    SHOTS_INKS=build/inks.tsv RETRO_SYSTEM_DARK=0 build/shotinks'
  step guide-looks sh -c 'nim c -d:release --hints:off --warnings:off -o:build/shots tools/shots.nim &&
    SHOTS_AUDIT=build/looks-audit.tsv build/shots'
  if echo 'int main(void) { return 0; }' > "$out/m32.c" && gcc -m32 "$out/m32.c" -o "$out/m32" 2>/dev/null; then
    step thirty-two-bit sh -c 'RETRO32_UBSAN=1 sh tests/run32.sh $(ls -t tests/test_*.nim | head -12 | xargs -n1 basename | sed "s/\.nim$//")'
  fi
fi
# (0.99.51: Vulkan on the CPU, the kept pictures and all, as CI has it)
if [ "$quick" != quick ] && ls /usr/share/vulkan/icd.d/lvp_icd*.json >/dev/null 2>&1 && command -v xvfb-run >/dev/null; then
  step vulkan sh tests/vulkan.sh
fi
step android-mock sh tests/android_mock/run.sh
step android-input sh tests/android_input/run.sh
step android-touch sh tests/android_touch/run.sh
if [ "$quick" != quick ] && command -v node >/dev/null && command -v clang >/dev/null; then
  step wasm-node sh tests/web/node.sh
fi
step tools sh -c 'nim c -d:release --hints:off -o:build/cicheck/retroapk src/retroapk.nim &&
  nim c -d:release --hints:off -o:build/cicheck/retrokit src/retrokit.nim &&
  nim c -d:release --hints:off -o:build/cicheck/retroios src/retroios.nim'
# (what the systems workflow builds in subfolders: the kit found from there)
step subfolders sh -c 'nim c --noNimblePath --hints:off --compileOnly tests/live/livecheck.nim &&
  nim c --noNimblePath --hints:off --compileOnly tools/live/compare.nim &&
  nim c --noNimblePath --hints:off --compileOnly tests/access/accesscheck.nim'
# (Retro Atelier for Windows, as CI and the release build it: zig 0.15's clang, ThinLTO; MinGW's
# GCC too when it is here)
if [ "$quick" != quick ] && python3 -c "import ziglang" 2>/dev/null; then
  step atelier-windows sh -c 'RETRO_WINCC=zig RETRO_APP=photo nimble exe -y'
fi
if [ "$quick" != quick ] && command -v x86_64-w64-mingw32-gcc >/dev/null; then
  step atelier-windows-gcc sh -c 'RETRO_WINCC=gcc RETRO_APP=photo nimble exe -y'
fi
echo "cicheck: $failed failed"
exit $failed
