#!/bin/sh
# Examples at rest allocate nothing (0.99.16): each example named is built with
# -d:nimAllocStats, started in a home of its own, left to settle, then drawn 120
# times with nothing changed (RETRO_SCRIPT's "frames:120"); it fails when those
# frames made one allocation. Needs a screen: on Linux without one,
#
#   xvfb-run -a -s "-screen 0 1280x800x24" sh tools/restallocs.sh hello notepad
#
# (no names: the ones CI looks at -- 0.99.22: twenty-eight). The builds go to a folder of their own,
# deleted after. The system's look is not asked meanwhile (RETRO_SYSTEM_DARK=0: on Linux a
# program started every 5 seconds). (0.99.17) NAME@CONTROL: the example's page that clicking
# CONTROL opens, at rest -- "podcast@Queue", "grow@See_my_plan" (a space written "_") --; each
# example built once. The frames are counted as the user has them: the tree for screen readers
# made only with one on. (0.99.21) NAME~SECONDS: left to settle that long first, not 2 -- an app
# whose start goes on for a while (Retro Atelier looks through the system's fonts: "photo~20").
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
cd "$(dirname "$0")/.."
names="${*:-hello notepad sevenguis bmi skinned invoice ledger charts androidapis mail native podcast communicator tasks grow music site retrodns gallery higdesk higphone starcatch nowplaying dial retroboard photo~20 filemanager taskman}"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
failed=0
list=$(printf '%s\n' $names | sed 's/_/ /g')     # (one a line; "_" a space in a control's name)
IFS='
'
for arg in $list; do
  settle=2
  case "$arg" in *~*) settle=${arg##*~}; arg=${arg%~*} ;; esac
  e=${arg%%@*}
  page=""
  case "$arg" in *@*) page=${arg#*@} ;; esac
  # (0.99.19: an app in a folder of its own, examples/NAME/NAME.nim, named NAME)
  src="examples/$e.nim"
  [ -f "$src" ] || src="examples/$e/$e.nim"
  if [ ! -x "$out/$e" ] && ! nim c --hints:off -d:release -d:nimAllocStats --nimcache:"$out/nc_$e" \
       -o:"$out/$e" "$src" > "$out/$e.build" 2>&1; then
    echo "FAIL $e: did not build"; tail -5 "$out/$e.build"; failed=1; continue
  fi
  mkdir -p "$out/home_$e"
  open=""
  [ -n "$page" ] && open="click:$page; wait:1; "
  # (RETRO_SYSTEM_DARK: the system's look not asked every 5 seconds -- on Linux a program started
  # -- while it rests. 0.99.19: in its home -- what an app writes where it runs goes there)
  said=$(cd "$out/home_$e" && HOME="$out/home_$e" RETRO_SYSTEM_DARK=0 \
         RETRO_SCRIPT="wait:$settle; ${open}frames:120; nodialog; quit" timeout 120 "$out/$e" 2>&1)
  n=$(echo "$said" | grep "RETRO_SCRIPT: frames:120 made" | sed -n 's/.* made \([0-9]*\) allocations.*/\1/p')
  # (0.99.23: and no dialog or sheet open at rest -- Ramsa TV's New Block dialog opened at its
  # start)
  open_dialog=$(echo "$said" | grep "(nodialog) failed" | sed -n 's/.*failed: //p')
  if [ -n "$open_dialog" ]; then
    echo "FAIL $arg: at rest, $open_dialog"; failed=1
  elif [ -z "$n" ]; then
    echo "FAIL $arg: no count (did it start? $(echo "$said" | grep RETRO_SCRIPT | head -3))"; failed=1
  elif [ "$n" -gt 0 ]; then
    echo "FAIL $arg: 120 frames at rest made $n allocations"; failed=1
  else
    echo "ok   $arg: 120 frames at rest, no allocation"
  fi
done
exit $failed
