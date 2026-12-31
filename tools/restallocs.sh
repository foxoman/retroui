#!/bin/sh
# Examples at rest allocate nothing (0.99.16): each example named is built with
# -d:nimAllocStats, started in a home of its own, left to settle, then drawn 120
# times with nothing changed (RETRO_SCRIPT's "frames:120"); it fails when those
# frames made one allocation. Needs a screen: on Linux without one,
#
#   xvfb-run -a -s "-screen 0 1280x800x24" sh tools/restallocs.sh hello notepad
#
# (0.99.51, `--undef:retroLean`: an app built lean by its own config.nims with the script
# driver in it here)
# (no names: the ones CI looks at -- 0.99.52: twenty-nine with Dhakira; 0.99.37: Dial's Stopwatch and World pages too). The builds go to a folder of their own,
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
# (0.99.39: with a session bus, as CI's runners and a desktop have: a media player
# read over D-Bus can write its times anew each frame there, and nowhere without one)
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -z "${RESTALLOCS_BUS:-}" ] && command -v dbus-run-session > /dev/null; then
  RESTALLOCS_BUS=1 exec dbus-run-session -- sh "$0" "$@"
fi
# (0.99.31: mail@Cancel, higdesk@OK -- their first start's wizard and tip closed: a fresh home opens
# them, as for a user; CI said "a dialog is open" of both since 0.99.23)
names="${*:-hello notepad sevenguis bmi skinned invoice ledger charts androidapis mail@Cancel native podcast communicator tasks grow music site retrodns gallery higdesk@OK higphone starcatch dial dial@Stopwatch dial@World reel dhakira retroboard photo~20 filemanager taskman}"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
failed=0
# (0.99.60: always ten in the morning by the app's clock, whatever the hour is here: Dial's alarm rang in the check when
# GitHub ran it between half past six and seven)
if [ -z "${RESTALLOCS_TZ:-}" ]; then
  off=$(( $(date -u +%s) % 86400 / 60 - 600 ))
  sign=""; [ $off -lt 0 ] && { sign=-; off=$(( -off )); }
  RESTALLOCS_TZ="RST$sign$(( off / 60 )):$(printf %02d $(( off % 60 )))"
fi
TZ=$RESTALLOCS_TZ; export TZ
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
  if [ ! -x "$out/$e" ] && ! nim c --hints:off -d:release -d:nimAllocStats --undef:retroLean --nimcache:"$out/nc_$e" \
       -o:"$out/$e" "$src" > "$out/$e.build" 2>&1; then
    echo "FAIL $e: did not build"; tail -5 "$out/$e.build"; failed=1; continue
  fi
  mkdir -p "$out/home_$e"
  open=""
  [ -n "$page" ] && open="click:$page; wait:1; "
  # (RETRO_SYSTEM_DARK: the system's look not asked every 5 seconds -- on Linux a program started
  # -- while it rests. 0.99.19: in its home -- what an app writes where it runs goes there)
  said=$(cd "$out/home_$e" && HOME="$out/home_$e" RETRO_SYSTEM_DARK=0 \
         RETRO_SCRIPT="wait:$settle; ${open}frames:120; frames:120; nodialog; quit" timeout 150 "$out/$e" 2>&1)
  # (0.99.31: two windows of 120 frames, one after the other, the frames at rest of each alone --
  # one that changed the screen not counted, `frameChangedScreen`. What allocates at rest steadily
  # does in both; a one-off -- a lazy first use, a minute turned over: Dial's one allocation, at
  # an hour no settle foresees -- falls in one at most. The fewer of the two is the count.)
  counts=$(echo "$said" | grep "RETRO_SCRIPT: frames:120 made" | sed -n 's/.* made \([0-9]*\) allocations.*/\1/p')
  n=$(echo "$counts" | sort -n | head -1)
  [ "$(echo "$counts" | grep -c .)" -ge 2 ] || n=""
  # (0.99.23: and no dialog or sheet open at rest -- Ramsa TV's New Block dialog opened at its
  # start)
  open_dialog=$(echo "$said" | grep "(nodialog) failed" | sed -n 's/.*failed: //p')
  if [ -n "$open_dialog" ]; then
    echo "FAIL $arg: at rest, $open_dialog"; failed=1
  elif [ -z "$n" ]; then
    echo "FAIL $arg: no count (did it start? $(echo "$said" | grep RETRO_SCRIPT | head -3))"; failed=1
  elif [ "$n" -gt 0 ]; then
    echo "FAIL $arg: 120 frames at rest made $n allocations (each window: $(echo $counts))"; failed=1
  else
    echo "ok   $arg: 120 frames at rest, no allocation"
  fi
done
exit $failed
