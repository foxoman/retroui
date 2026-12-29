#!/bin/sh
# A phone that folds, folded (0.99.56): an emulator of one (its profile pixel_fold, or an AVD with a hinge) opened, half
# opened and shut with adb, and what tests/android/foldcheck.nim was told each time. DIR gets a screenshot of each.
# Fails when the kit was told something else, or nothing.
#
#   sh tests/android/foldcheck.sh [APK] [DIR]
#   FOLD_AT=442,0,442,1104 FOLD_REST=12 sh tests/android/foldcheck.sh      (an emulator with no KVM: its fold, and time)
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apk=${1:-build/foldcheck.apk}
dir=${2:-live/fold}
pkg=org.retro.foldcheck
mkdir -p "$dir"
failed=0
a() { adb "$@" < /dev/null; }
say() { echo "$1"; echo "$1" >> "$dir/results.txt"; case "$1" in FAIL*) failed=1 ;; esac; }
: > "$dir/results.txt"
a install -r "$apk"
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
echo "INFO the phone's states: $(a shell cmd device_state print-states 2>/dev/null | tr -d '\r' | tr '\n' ' ')"
# (a hinge of the emulator's is turned as a hand would; a phone's states are asked for by their names)
state() {                                                  # NAME DEGREES: the phone so
  a emu sensor set hinge-angle0 "$2" > /dev/null 2>&1
  n=$(a shell cmd device_state print-states 2>/dev/null | tr -d '\r' | sed -n "s/.*identifier=\([0-9]*\), name='\($1\)'.*/\1/p" | head -1)
  [ -n "$n" ] && a shell cmd device_state state "$n" > /dev/null 2>&1
  # (the emulator says where its fold is, and how it is held, by itself, through adb; one too slow gives that up)
  how=flat; [ "$2" = 90 ] && how=half-opened
  [ -n "${FOLD_AT:-}" ] && a shell settings put global display_features "fold-[$FOLD_AT]-$how" > /dev/null 2>&1
  sleep ${FOLD_REST:-4}
}
told() { a shell "run-as $pkg find . -name fold.txt -exec cat {} +" 2>/dev/null | tr -d '\r' | tail -1; }
# WHAT N VALUE: the Nth word of what the app was told is VALUE, within ten tries
want() {
  for w in 1 2 3 4 5 6 7 8 9 10; do
    is=$(told | cut -f"$2")
    case "|$3|" in *"|$is|"*) say "PASS $1: $is"; return ;; esac
    sleep ${FOLD_REST:-1}
  done
  say "FAIL $1: $is, not $3 (told: $(told | tr '\t' ' '))"
}
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)
a logcat -c > /dev/null 2>&1
state "OPENED\|OPEN" 180
a shell am start -W -n "$act" --es RETRO_GPU cpu > /dev/null 2>&1          # (how it is drawn is not looked at here)
sleep ${FOLD_REST:-2}
want "a phone that folds" 9 true
want "open: the fold a line across the window" 2 fpFlat
want "... that parts nothing" 7 false
open=$(told | cut -f10)
a exec-out screencap -p > "$dir/open.png" 2>/dev/null
state "HALF_OPENED\|HALF_OPEN\|HALF_FOLDED" 90
want "half open: as a book, or a laptop" 2 "fpBook|fpTabletop"
want "... the window in two" 7 true
a exec-out screencap -p > "$dir/half.png" 2>/dev/null
echo "INFO its hinge: $(told | cut -f8) degrees"
state "CLOSED" 0
want "shut: no fold in the window" 2 fpNone
want "... still a phone that folds" 9 true
shut=$(told | cut -f10)
if [ "${shut:-0}" -gt 0 ] && [ "${shut:-0}" -ne "${open:-0}" ]; then say "PASS the window is the outer screen's: $open wide, then $shut"
else say "INFO the window as wide shut as open: $shut"; fi
a exec-out screencap -p > "$dir/shut.png" 2>/dev/null
state "OPENED\|OPEN" 180
want "open again" 2 fpFlat
a shell cmd device_state state reset > /dev/null 2>&1
a logcat -d 2>/dev/null | grep -E "FATAL EXCEPTION|AndroidRuntime|foldcheck" | tail -40 > "$dir/logcat.txt"
[ $failed -eq 0 ] || cat "$dir/logcat.txt"
a shell am force-stop $pkg
exit $failed
