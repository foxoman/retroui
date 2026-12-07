#!/bin/sh
# Vulkan on the Wayland driver and the screen driver (0.99.7): tests/wayland/vkcheck.nim run on
# weston (headless, its GL renderer) and on the screen driver drawing into a file, with Vulkan
# asked for -- it must say Vulkan drew it --; the screen driver's file the CPU's pixels.
# Needs weston and Vulkan (lavapipe will do).
set -eu
out=${1:-build/vkcheck}
mkdir -p "$out"
nim c -d:release --hints:off --warnings:off --path:src -o:"$out/vkcheck" tests/wayland/vkcheck.nim
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp/vkcheck-run}
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
weston --backend=headless --renderer=gl --socket=vkcheck --idle-time=0 > "$out/weston.log" 2>&1 &
wpid=$!
sleep 2
said=$(WAYLAND_DISPLAY=vkcheck RETRO_DRIVER=wayland RETRO_GPU=1 RETRO_GPU_API=vulkan timeout 60 "$out/vkcheck" 2>&1 | tail -n 1)
kill $wpid 2>/dev/null || true
echo "wayland: $said"
echo "$said" | grep -q "(Vulkan" || { echo "vkcheck: Vulkan did not draw on Wayland"; exit 1; }
for api in vulkan cpu; do
  truncate -s 0 "$out/screen-$api.raw"
  truncate -s $((640 * 480 * 4)) "$out/screen-$api.raw"
  g=1; [ $api = cpu ] && g=cpu
  said=$(RETRO_DRIVER=fb RETRO_FB_FILE="$out/screen-$api.raw:640x480" RETRO_FB_GRAB=0 RETRO_GPU=$g \
         RETRO_GPU_API=vulkan timeout 60 "$out/vkcheck" 2>&1 | tail -n 1)
  echo "screen driver ($api): $said"
done
cmp -s "$out/screen-vulkan.raw" "$out/screen-cpu.raw" || { echo "vkcheck: the screen driver's Vulkan frame is not the CPU's"; exit 1; }
echo "vkcheck: ok"
