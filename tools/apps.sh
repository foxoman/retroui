#!/bin/sh
# (0.99.54) My apps, built with this kit: a change that breaks one is seen before the app is updated.
#
#   sh tools/apps.sh              all of them, cloned into build/apps from GitHub
#   sh tools/apps.sh jamra        one
#
# Each is compiled for a computer and checked for Android, its own tests are run, and it is started for three
# seconds in a window (Xvfb where there is no screen). What fails is named at the end. A new app: a line in `apps`:
# its repository, its main file, what else nim is given, its tests.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
root=$(cd "$(dirname "$0")/.." && pwd)
work=$root/build/apps
kit="--path:$root/src --path:$root/packages/retro_geckoview/src --path:$root/packages/retro_exoplayer/src --path:$root/packages/retro_shizuku/src"
mkdir -p "$work"
bad=""
apps="Jamra|src/jamra.nim||tests/tcore.nim tests/taccount.nim
nowplaying|nowplaying.nim||tests/test_player.nim
ramsa|ramsatv.nim|--threads:on|tests/test_parsers.nim
qaws|src/qaws.nim||tests/test_model.nim tests/test_lists.nim tests/test_answers.nim tests/test_moves.nim"

run() { if command -v xvfb-run > /dev/null && [ -z "$DISPLAY" ]; then xvfb-run -a "$@"; else "$@"; fi; }
say() { echo "apps: $1: $2"; case $2 in FAIL*) bad="$bad $1"; tail -n 12 "$work/log" ;; esac; }

echo "$apps" | while IFS='|' read -r name main flags tests; do
  [ -z "$1" ] || [ "$1" = "$name" ] || [ "$1" = "$(echo "$name" | tr A-Z a-z)" ] || continue
  dir=$work/$name
  if [ ! -d "$dir" ]; then
    sh "$root/tools/retry.sh" git clone -q --depth 1 "https://github.com/foxoman/$name.git" "$dir" ||
      { say "$name" "not there: skipped"; continue; }
  fi
  cd "$dir" || exit 1
  nim c --hints:off --warnings:off $kit $flags --nimcache:"$work/nc-$name" -o:"$work/$name.run" "$main" > "$work/log" 2>&1 &&
    say "$name" "built" || say "$name" "FAIL its build"
  nim check --hints:off --warnings:off $kit $flags --os:android --cpu:arm64 -d:androidNDK -d:noSignalHandler "$main" > "$work/log" 2>&1
  if grep -q "Error:" "$work/log"; then say "$name" "FAIL for Android"; else say "$name" "checked for Android"; fi
  for t in $tests; do
    run nim c -r --hints:off --warnings:off $kit $flags --nimcache:"$work/nc-$name-t" -o:"$work/$name.test" "$t" > "$work/log" 2>&1 &&
      say "$name" "$t passed" || say "$name" "FAIL $t"
  done
  if [ -x "$work/$name.run" ]; then
    # (0.99.55: one that has something turning on its page -- Now Playing's record -- draws at rest: it started)
    if RETRO_SMOKE=3 run timeout 60 "$work/$name.run" > "$work/log" 2>&1; then say "$name" "started"
    elif grep -q "^smoke: .*first frame.* 0 events; BUSY while untouched" "$work/log"; then
      say "$name" "started; it draws while nobody touches it"
    else say "$name" "FAIL its start"; fi
  fi
done > "$work/said"
cat "$work/said"
! grep -q ": FAIL" "$work/said"
