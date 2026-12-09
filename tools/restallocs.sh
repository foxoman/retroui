#!/bin/sh
# Examples at rest allocate nothing (0.99.16): each example named is built with
# -d:nimAllocStats, started in a home of its own, left to settle, then drawn 120
# times with nothing changed (RETRO_SCRIPT's "frames:120"); it fails when those
# frames made one allocation. Needs a screen: on Linux without one,
#
#   xvfb-run -a -s "-screen 0 1280x800x24" sh tools/restallocs.sh hello notepad
#
# (no names: the five CI looks at). The builds go to a folder of their own,
# deleted after. The system's look is not asked meanwhile (RETRO_SYSTEM_DARK=0: on Linux a
# program started every 5 seconds).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
cd "$(dirname "$0")/.."
names="${*:-hello notepad sevenguis bmi skinned}"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
failed=0
for e in $names; do
  if ! nim c --hints:off -d:release -d:nimAllocStats --nimcache:"$out/nc_$e" \
       -o:"$out/$e" "examples/$e.nim" > "$out/$e.build" 2>&1; then
    echo "FAIL $e: did not build"; tail -5 "$out/$e.build"; failed=1; continue
  fi
  mkdir -p "$out/home_$e"
  # (RETRO_SYSTEM_DARK: the system's look not asked every 5 seconds -- on Linux a program started
  # -- while it rests)
  said=$(HOME="$out/home_$e" RETRO_SYSTEM_DARK=0 RETRO_SCRIPT="wait:2; frames:120; quit" \
         timeout 120 "$out/$e" 2>&1 | grep "RETRO_SCRIPT: frames:120 made")
  n=$(echo "$said" | sed -n 's/.* made \([0-9]*\) allocations.*/\1/p')
  if [ -z "$n" ]; then
    echo "FAIL $e: no count (did it start? $said)"; failed=1
  elif [ "$n" -gt 0 ]; then
    echo "FAIL $e: 120 frames at rest made $n allocations"; failed=1
  else
    echo "ok   $e: 120 frames at rest, no allocation"
  fi
done
exit $failed
