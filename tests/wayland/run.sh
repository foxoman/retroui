#!/bin/sh
# The Wayland driver on a real compositor: sway with no screen and no
# devices (wlroots' headless backend, the pixman renderer), the check app
# full screen, its own virtual mouse and keyboard (vinput). Once at 100%,
# once at 150% (fractional scaling), on the CPU and with the GPU renderer
# (RETRO_WL_RUNS="cpu:1 gpu:1.5" picks). Needs sway, grim and wl-clipboard:
#
#   apt install sway grim wl-clipboard         (Debian, Ubuntu)
#   sh tests/wayland/run.sh
#
# Exit code: 0 when every check passed.

set -u
cd "$(dirname "$0")/../.."
OUT=${RETRO_WL_OUT:-$(mktemp -d)}
mkdir -p "$OUT"
export XDG_RUNTIME_DIR="$OUT/run"
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"

nim c -d:release -d:wayland --hints:off --warnings:off --path:src -o:"$OUT/wlcheck" tests/wayland/wlcheck.nim || exit 1
nim c -d:release --hints:off --warnings:off --path:src -o:"$OUT/vinput" tests/wayland/vinput.nim || exit 1

failed=0
# (0.99.3: each scale on the CPU, then with the GPU renderer -- OpenGL ES with no window, the
# parts that changed read into the window's buffer; Mesa's llvmpipe here)
for run in ${RETRO_WL_RUNS:-cpu:1 cpu:1.5 gpu:1 gpu:1.5}; do
  mode=${run%%:*}
  scale=${run#*:}
  cat > "$OUT/sway.conf" <<EOF
output HEADLESS-1 resolution 1200x780 scale $scale
default_border none
for_window [app_id="wlcheck"] fullscreen enable
EOF
  rm -f "$XDG_RUNTIME_DIR"/wayland-* "$XDG_RUNTIME_DIR"/sway-ipc.*
  WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
    sway -c "$OUT/sway.conf" > "$OUT/sway-$scale.log" 2>&1 &
  sway=$!
  for i in $(seq 1 40); do
    ls "$XDG_RUNTIME_DIR"/wayland-? > /dev/null 2>&1 && break
    sleep 0.25
  done
  export WAYLAND_DISPLAY=$(basename "$(ls "$XDG_RUNTIME_DIR"/wayland-? | head -1)")
  # (0.99.35: sway ready -- its output made, not only its socket: on CI the first run, sway still
  # starting, told the app "invalid object 0" and never configured its window)
  for i in $(seq 1 40); do
    sock=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock 2> /dev/null | head -1)
    [ -n "$sock" ] && SWAYSOCK=$sock swaymsg -t get_outputs 2> /dev/null | grep -q HEADLESS-1 && break
    sleep 0.25
  done
  echo "== $scale x, $mode"
  gpu=cpu; [ "$mode" = gpu ] && gpu=1
  # (0.99.9: the driver's events kept, and shown when a run fails -- CI's lost click, not seen here)
  RETRO_WAYLAND_DEBUG=2 RETRO_GPU=$gpu WLCHECK_GPU=$mode VINPUT="$OUT/vinput" WLCHECK_SAVE="$OUT" \
    timeout 60 "$OUT/wlcheck" 2> "$OUT/events-$scale-$mode.log"
  code=$?
  if [ $code -ne 0 ]; then
    failed=$((failed + 1))
    echo "-- its events (the driver's) and what it said:"
    grep -v "MouseMoveEvent" "$OUT/events-$scale-$mode.log" | head -60
  fi
  kill $sway 2> /dev/null
  wait $sway 2> /dev/null
done
[ $failed -eq 0 ] && echo "wayland: ok" || echo "wayland: $failed run(s) failed"
exit $failed
