#!/bin/sh
# What each example app costs, measured the same way: its program's size
# (built as its packages are: release, stripped, LTO, size-optimized for the
# small ones), the time to its first frame on screen and its processor at
# rest (the kit's smoke run, RETRO_SMOKE), its memory at rest (resident, 3 s
# after it settled, untouched) and the most it took while the smoke run
# clicked, typed and scrolled through it -- drawn by the processor and by the
# GPU (0.99.21: each app run on both, RETRO_GPU=cpu and RETRO_GPU=1), and on
# the GPU what it was given a frame (draw calls, pixels sent). Each app in a
# home of its own, on the screen in $DISPLAY. The table goes to
# build/appbench/table.md (for docs/benchmarks.md) and a line each to
# build/appbench/results.txt.
#
#   sh tools/appbench.sh                         every example
#   sh tools/appbench.sh podcast filemanager     these
#   APPBENCH_PATHS=cpu sh tools/appbench.sh      the processor only
#
# Linux only (/proc); without a screen: xvfb-run -a sh tools/appbench.sh
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
cd "$(dirname "$0")/.."
all=""
for f in examples/*.nim; do all="$all $(basename "$f" .nim)"; done
for d in examples/*/; do n=$(basename "$d"); [ -f "$d$n.nim" ] && all="$all $n"; done
apps=${*:-$all}
paths=${APPBENCH_PATHS:-cpu gpu}
secs=${RETRO_SMOKE_SECS:-16}
out=build/appbench
mkdir -p "$out"
: > "$out/results.txt"
big=" photo mail "                  # (built for speed: the others for size)
for app in $apps; do
  echo "== $app"
  src="examples/$app.nim"
  [ -f "$src" ] || src="examples/$app/$app.nim"
  opt="--opt:size"
  case "$big" in *" $app "*) opt="" ;; esac
  # (APPBENCH_PREBUILT=1: the programs are in build/appbench already --
  # built by another user than the one that runs them)
  if [ -z "${APPBENCH_PREBUILT:-}" ] && ! nim c -d:release -d:strip -d:lto $opt --hints:off \
       -o:"$out/$app" "$src" > "$out/$app-build.txt" 2>&1; then
    echo "$app: did not build" | tee -a "$out/results.txt"
    continue
  fi
  [ -x "$out/$app" ] || { echo "$app: not built" | tee -a "$out/results.txt"; continue; }
  size=$(wc -c < "$out/$app")
  for path in $paths; do
  gpu=cpu
  [ "$path" = gpu ] && gpu=1
  home=$(mktemp -d)
  root=$(pwd)
  rm -f "$out/$app-$path-smoke.txt"
  ( cd "$home" && exec env HOME="$home" XDG_CONFIG_HOME="$home/.config" \
      XDG_DATA_HOME="$home/.local/share" XDG_CACHE_HOME="$home/.cache" RETRO_GPU=$gpu \
      RETRO_SMOKE=$secs RETRO_SMOKE_OUT="$root/$out/$app-$path-smoke.txt" \
      "$root/$out/$app" > "$root/$out/$app-$path-log.txt" 2>&1 ) &
  pid=$!
  rest=0
  peak=0
  t=0
  # (every half second: the resident memory; at rest is the reading 6 s in --
  # the smoke run settles 4 s, then 3 s untouched)
  while kill -0 $pid 2>/dev/null && [ $t -lt $((secs * 2 + 60)) ]; do
    rss=$(awk '/^VmRSS/ {print $2}' /proc/$pid/status 2>/dev/null || echo 0)
    hwm=$(awk '/^VmHWM/ {print $2}' /proc/$pid/status 2>/dev/null || echo 0)
    [ -n "$hwm" ] && [ "$hwm" -gt "$peak" ] 2>/dev/null && peak=$hwm
    [ $t -eq 12 ] && rest=${rss:-0}
    sleep 0.5
    t=$((t + 1))
  done
  kill -9 $pid 2>/dev/null
  wait $pid 2>/dev/null
  line=$(cat "$out/$app-$path-smoke.txt" 2>/dev/null | tail -1)
  first=$(echo "$line" | sed -n 's/.*first frame \([0-9]*\) ms.*/\1/p')
  idle=$(echo "$line" | sed -n 's/.* \([0-9]*\) ms of processor.*/\1/p')
  draws=$(echo "$line" | sed -n 's/.*GPU a frame: \([0-9.]*\) draw calls.*/\1/p')
  sent=$(echo "$line" | sed -n 's/.*vertices, \([0-9]*\) pixels sent.*/\1/p')
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$app" "$path" "$size" "${first:-?}" "$rest" "$peak" \
    "${idle:-?}" "${draws:--}" "${sent:--}" | tee -a "$out/results.txt"
  rm -rf "$home"
  done
done
# the table: an app a row, the processor's numbers and the GPU's side by side
{
  echo "| App | Program (stripped) | First frame (CPU / GPU) | Memory at rest (CPU / GPU) | Most memory in use (CPU / GPU) | Processor at rest, 3 s (CPU / GPU) | GPU a frame: draw calls | GPU a frame: pixels sent |"
  echo "|---|---|---|---|---|---|---|---|"
  awk -F'\t' 'NF == 9 {
    if (!($1 in size)) { order[++n] = $1; size[$1] = $3 }
    first[$1, $2] = $4 " ms"; rest[$1, $2] = sprintf("%.1f MB", $5 / 1024)
    peak[$1, $2] = sprintf("%.1f MB", $6 / 1024); idle[$1, $2] = $7 " ms"
    if ($2 == "gpu") { draws[$1] = $8; sent[$1] = $9 }
  }
  function both(a, k) { return ((k, "cpu") in a ? a[k, "cpu"] : "-") " / " ((k, "gpu") in a ? a[k, "gpu"] : "-") }
  END {
    for (i = 1; i <= n; i++) {
      k = order[i]
      printf "| %s | %.1f MB | %s | %s | %s | %s | %s | %s |\n", k, size[k] / 1048576, both(first, k),
        both(rest, k), both(peak, k), both(idle, k), (k in draws ? draws[k] : "-"), (k in sent ? sent[k] : "-")
    }
  }' "$out/results.txt"
} > "$out/table.md"
cat "$out/table.md"
