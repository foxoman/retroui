#!/bin/sh
# Drawn by the Vulkan backend under its validation layer: the kept pictures, scrolled views, glass on a
# see-through frame, textures written twice, a window read back -- on lavapipe, Vulkan on the CPU. A Vulkan
# call the spec does not allow fails a test as anything else does: Mali and Adreno are less forgiving than
# lavapipe. GitHub's CI and tools/cicheck.sh both run this (0.99.51: it was a step of the CI alone, one
# 0.99.50's runs never got to, and a kept picture was a version old).
#
#   sh tests/vulkan.sh           (from the repository's root; lavapipe and the validation layer installed:
#                                 mesa-vulkan-drivers, vulkan-validationlayers, xvfb)
#   sh tests/vulkan.sh TEST...   (those alone, all three ways)
#
# Each test is built once; what each said is in build/vulkan/. All are run, whatever fails; exits with how
# many did.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
out=build/vulkan
mkdir -p "$out"
VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation; export VK_INSTANCE_LAYERS
SCENES_ONLY=gpu; export SCENES_ONLY       # (0.99.60: tests/test_scenes.nim, Vulkan's frames alone: the processor's are its own run's)
failed=0

make() {     # make TEST: built, once
  [ -x "$out/$1" ] || nim c --hints:off --warnings:off -o:"$out/$1" "tests/$1.nim" > "$out/$1.build.log" 2>&1 || {
    echo "FAIL  $1: does not build"; tail -n 15 "$out/$1.build.log"; return 1; }
}
try() {      # try WAY TEST [NAME=VALUE...]: run, its end told
  way=$1; t=$2; shift 2
  log="$out/$t-$way.log"
  make "$t" || { failed=$((failed + 1)); return; }
  if ! env RETRO_TEST_GPU_API=vulkan "$@" "$out/$t" > "$log" 2>&1; then
    echo "FAIL  $t ($way)"; tail -n 15 "$log"; failed=$((failed + 1))
  elif grep -q "Validation Error" "$log"; then
    echo "FAIL  $t ($way): Vulkan's validation layer said no"; grep -m 3 -A 3 "Validation Error" "$log"; failed=$((failed + 1))
  else echo "ok    $t ($way)"; fi
}
window() {   # window WAY TEST [NAME=VALUE...]: ... in a window on X11, and it said it was drawn there
  way=$1; t=$2; shift 2
  make "$t" || { failed=$((failed + 1)); return; }
  log="$out/$t-$way.log"
  env "$@" xvfb-run -a -s "-screen 0 1280x800x24" "$out/$t" > "$log" 2>&1
  if ! grep -q "$t: ok" "$log"; then echo "FAIL  $t ($way)"; tail -n 15 "$log"; failed=$((failed + 1))
  elif grep -q "Validation Error" "$log"; then
    echo "FAIL  $t ($way): Vulkan's validation layer said no"; grep -m 3 -A 3 "Validation Error" "$log"; failed=$((failed + 1))
  else echo "ok    $t ($way)"; fi
}

rm -f "$out"/test_*
if [ $# -gt 0 ]; then
  straight=$*; upright=$*; turned=$*
else
  straight="test_vkupload test_vkpixels test_golden test_gpuscroll test_gpubudget test_fade test_v09910 test_v09911
    test_v09912 test_v09914 test_v09915 test_dialfixes test_v09916 test_under test_canvasgpu test_gpubackends test_mesh
    test_effects test_gpupicture test_vkpasses test_scenes"
  # (0.99.12: the frame drawn upright, as a window's image is drawn straight -- the passes told so --: the
  # same pixels)
  upright="test_golden test_gpuscroll test_under test_cheapglass test_v09912 test_v09914 test_v09915 test_v09916
    test_effects test_gpupicture test_scenes"
  # (0.99.25: drawn turned -- Android's pre-rotation -- a quarter, a half, three quarters: the same pixels
  # read back)
  turned="test_golden test_gpuscroll test_under test_cheapglass test_v09912 test_v09916 test_vkpixels test_effects
    test_gpupicture test_scenes"
fi
for t in $straight; do try straight "$t"; done
for t in $upright; do try upright "$t" RETRO_VULKAN_UPRIGHT=1; done
for turn in 1 2 3; do
  for t in $turned; do try "turned-$turn" "$t" RETRO_VULKAN_TURN=$turn; done
done
if [ $# -eq 0 ]; then
  # (a window: the frame on X11's swapchain -- drawn straight into it, 0.99.12, and through the frame's own
  # image --, read back from the window itself)
  window direct test_vkwindow RETRO_VULKAN_DIRECT=1
  window copied test_vkwindow RETRO_VULKAN_DIRECT=0
  # (0.99.29: the device lost -- a GPU reset -- and made again, the processor drawing meanwhile)
  window lost test_vklost
fi
echo "vulkan: $failed failed"
exit "$failed"
