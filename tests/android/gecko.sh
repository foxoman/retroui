#!/bin/sh
# GeckoView's pages in the emulator (tests/android/geckocheck.nim, 0.99.52): its page served from here
# (adb reverse), what the check asks for -- a press, words, a swipe, a key -- done with adb, its
# results.txt fetched into DIR. Fails when a check failed or no results came.
#
#   sh tests/android/gecko.sh [APK] [DIR]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apk=${1:-build/geckocheck.apk}
dir=${2:-live/gecko}
pkg=org.retro.geckocheck
here=$(dirname "$0")
mkdir -p "$dir"
a() { timeout "${LIMIT:-120}" ${ADB:-adb} "$@" < /dev/null; }
(cd "$here/geckosite" && exec python3 -m http.server 8099 --bind 127.0.0.1) > "$dir/server.txt" 2>&1 &
server=$!
trap 'kill $server 2>/dev/null' EXIT
a shell am force-stop $pkg > /dev/null 2>&1            # (one still running takes the time the install needs)
[ "$apk" = - ] || LIMIT=900 a install -r -g "$apk" | tail -1       # (-: the one there)
a reverse tcp:8099 tcp:8099 > /dev/null
a shell am force-stop $pkg
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
a shell run-as $pkg rm -f files/results.txt files/phase.txt files/again.txt > /dev/null 2>&1
a logcat -c
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null |
      tr -d '\r' | tail -1)
a shell am start -n "$act" > /dev/null 2>&1
done_=0
for i in $(seq 1 "${TURNS:-700}"); do
  set -- $(a shell run-as $pkg cat files/phase.txt 2>/dev/null | tr -d '\r')
  if [ $# -ge 2 ] && [ "$1" -gt $done_ ]; then
    done_=$1
    echo "$*" >> "$dir/asked.txt"
    case "$2" in
      tap) a shell input tap "$3" "$4" ;;
      text) a shell input text "$3" ;;
      key) a shell input keyevent "$3" ;;
      swipe) a shell input swipe 500 600 500 300 900 ;;
      swipeback) a shell input swipe 500 350 500 550 900 ;;
    esac
  fi
  a shell run-as $pkg cat files/results.txt 2>/dev/null | tr -d '\r' > "$dir/results.txt"
  grep -q "^DONE" "$dir/results.txt" && break
  if ! a shell pidof $pkg > /dev/null 2>&1 && [ "$i" -gt 20 ]; then
    echo "FAIL the app is gone" >> "$dir/results.txt"
    break
  fi
  sleep 1
done
a exec-out screencap -p > "$dir/screen.png" 2>/dev/null
a logcat -d > "$dir/logcat.txt" 2>/dev/null
# (its processes: the crash helper is not among them)
a shell ps -A -o NAME 2>/dev/null | tr -d '\r' | grep "$pkg" | sed 's/_disable_art_image_.*//' | sort | uniq -c | sed 's/^ */INFO a process: /' >> "$dir/results.txt"
if grep -q "INFO a process: .*crashhelper" "$dir/results.txt"; then echo "FAIL the crash helper runs" >> "$dir/results.txt"
else echo "PASS no crash helper beside it" >> "$dir/results.txt"; fi
# once more, the engine begun before the window (as after a run whose first page came at once)
a shell am force-stop $pkg
a shell run-as $pkg "sed -i 's/name=.soon. value=.false./name=\"soon\" value=\"true\"/' shared_prefs/retro-gecko.xml"
a shell run-as $pkg touch files/again.txt
a shell run-as $pkg rm -f files/results.txt files/phase.txt > /dev/null 2>&1
a logcat -c
a shell am start -n "$act" > /dev/null 2>&1
for i in $(seq 1 "${TURNS:-700}"); do
  a shell run-as $pkg cat files/results.txt 2>/dev/null | tr -d '\r' > "$dir/again.txt"
  grep -q "^DONE" "$dir/again.txt" && break
  sleep 1
done
a shell run-as $pkg rm -f files/again.txt > /dev/null 2>&1
if grep -q "^DONE" "$dir/again.txt" && a logcat -d 2>/dev/null | grep -q "the engine begun with the app's process"; then
  grep "^PASS" "$dir/again.txt" >> "$dir/results.txt"
else echo "FAIL the engine begun with the app's process: no page came, or it was not" >> "$dir/results.txt"; fi
a logcat -d > "$dir/logcat-again.txt" 2>/dev/null
a shell am force-stop $pkg
cat "$dir/results.txt"
grep -q "^DONE" "$dir/results.txt" && ! grep -q "^FAIL" "$dir/results.txt"
