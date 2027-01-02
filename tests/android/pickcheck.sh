#!/bin/sh
# A file picked in the phone's own picker (tests/android/pickcheck.nim, 0.99.63): a small text is put in Download, the app is
# opened, the file is found in the picker's window by its name and tapped. Fails when a check failed or no file came.
#
#   sh tests/android/pickcheck.sh [APK] [DIR]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -u
apk=${1:-build/pickcheck.apk}
dir=${2:-live/pick}
pkg=org.retro.pickcheck
mkdir -p "$dir"
a() { adb "$@" < /dev/null; }
a uninstall $pkg > /dev/null 2>&1
a install "$apk" || exit 1
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
echo "the sea at Sohar" > "$dir/sohar-note.txt"
a push "$dir/sohar-note.txt" /sdcard/Download/sohar-note.txt > /dev/null 2>&1
a shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/sohar-note.txt > /dev/null 2>&1
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)
a logcat -c > /dev/null 2>&1
a shell am start -W -n "$act" > /dev/null 2>&1
dump() { a shell uiautomator dump /sdcard/pick.xml > /dev/null 2>&1; a shell cat /sdcard/pick.xml 2>/dev/null | tr -d '\r' | tr '>' '\n'; }
bounds() { sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]".*/\1 \2 \3 \4/p'; }
# (the middle of what has this text or this name on the screen; nothing when it is not there)
find_it() {
  dump | grep "\(text\|content-desc\)=\"$1" | head -1 | bounds | { read -r l t r b && echo "$(((l + r) / 2)) $(((t + b) / 2))"; }
}
results() { a shell run-as $pkg cat files/results.txt 2>/dev/null | tr -d '\r'; }
came() { results | grep -q "^DONE"; }
for i in $(seq 1 60); do
  came && break
  at=$(find_it "sohar-note")
  if [ -n "$at" ]; then
    a shell input tap $at; echo "tapped the file at $at"; sleep 5
    came && break
    # (Android 11's `input tap` names no finger, and the picker's list leaves such a touch alone: a touch of the emulator's
    # own screen, where it is one)
    case "$(a get-serialno)" in emulator-*) set -- $at
      a emu event mouse "$1" "$2" 0 1 > /dev/null; sleep 0.2; a emu event mouse "$1" "$2" 0 0 > /dev/null; echo "touched the screen there" ;;
    esac
    break
  fi
  # (Recent is what it opens with; a file pushed there is not in it on every version: Download, by the menu)
  at=$(find_it "Download"); [ -z "$at" ] && at=$(find_it "Show roots")
  [ -n "$at" ] && a shell input tap $at
  sleep 2
done
for i in $(seq 1 15); do came && break; sleep 1; done
results > "$dir/results.txt"
a exec-out screencap -p > "$dir/last.png" 2>/dev/null
a logcat -d > "$dir/log.txt" 2>/dev/null
cat "$dir/results.txt"
grep -q "^DONE" "$dir/results.txt" && ! grep -q "^FAIL" "$dir/results.txt"
