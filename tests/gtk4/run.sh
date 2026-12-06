#!/bin/sh
# The GTK 4 driver on Xvfb, on the CPU and with the GPU renderer (0.99.3): the same scene's
# picture on the screen from each, the same (gtkcheck.nim). Needs GTK 4's development files,
# Xvfb, ImageMagick and Mesa's EGL:
#
#   apt install libgtk-4-dev xvfb imagemagick libegl1 libgles2 libegl-mesa0
#   sh tests/gtk4/run.sh
#
# Exit code: 0 when every check passed.

set -u
cd "$(dirname "$0")/../.."
OUT=${RETRO_GTK_OUT:-$(mktemp -d)}
mkdir -p "$OUT"
nim c -d:release -d:gtk4 --hints:off --warnings:off --path:src -o:"$OUT/gtkcheck" tests/gtk4/gtkcheck.nim || exit 1
failed=0
GDK_BACKEND=x11 RETRO_GPU=cpu GTKCHECK_SHOT="$OUT/cpu.png" \
  xvfb-run -a -s "-screen 0 640x400x24" "$OUT/gtkcheck" || failed=$((failed + 1))
GDK_BACKEND=x11 RETRO_GPU=1 GTKCHECK_SHOT="$OUT/gpu.png" GTKCHECK_LIKE="$OUT/cpu.png" \
  xvfb-run -a -s "-screen 0 640x400x24" "$OUT/gtkcheck" || failed=$((failed + 1))
echo "gtk4: $failed failed (pictures in $OUT)"
exit $failed
