#!/bin/sh
# The Java check (tests/android/javacheck.nim, 0.99.16) on a running emulator or phone (adb): the
# app started, its results.txt fetched into live/java once it says "done", then its process killed
# -- its alarm kept, as when the user swipes it away -- and its notifyAt looked for once its time
# has passed. Fails when a check failed, the app stopped, no results came or no notification did.
#
#   sh tests/android/javacheck.sh [APK] [DIR]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apk=${1:-build/javacheck.apk}
dir=${2:-live/java}
pkg=org.retro.javacheck
mkdir -p "$dir"
# (0.99.19: its permissions granted as it is installed -- Android 13 and later show no
# notification without POST_NOTIFICATIONS, and none is there to answer its question: the alarm
# came, its notification never showed)
adb install -r -g "$apk" < /dev/null
adb shell am force-stop $pkg < /dev/null
adb shell input keyevent KEYCODE_WAKEUP < /dev/null > /dev/null 2>&1
adb shell wm dismiss-keyguard < /dev/null > /dev/null 2>&1
adb shell run-as $pkg rm -f files/results.txt < /dev/null > /dev/null 2>&1
act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg \
      < /dev/null 2>/dev/null | tr -d '\r' | tail -1)
adb logcat -c < /dev/null > /dev/null 2>&1
adb shell am start -W -n "$act" < /dev/null > /dev/null 2>&1
done=0
for i in $(seq 1 300); do
  adb shell run-as $pkg cat files/results.txt < /dev/null > "$dir/results.txt" 2>/dev/null
  if grep -q "INFO done" "$dir/results.txt" 2>/dev/null; then done=1; break; fi
  sleep 2
done
adb logcat -d < /dev/null > "$dir/logcat.txt" 2>/dev/null
# (closed: sent home, then its process killed -- not force-stopped, which takes its alarms away)
adb shell input keyevent KEYCODE_HOME < /dev/null > /dev/null 2>&1
sleep 3
adb shell am kill $pkg < /dev/null
sleep 2
left=$(adb shell pidof $pkg < /dev/null | tr -d '\r')
[ -z "$left" ] && echo "INFO the app's process killed" >> "$dir/results.txt" ||
  echo "INFO the app's process still there ($left)" >> "$dir/results.txt"
seen=0
if [ $done -eq 1 ]; then
  for i in $(seq 1 60); do
    if adb shell dumpsys notification --noredact < /dev/null 2>/dev/null | grep -q "Javacheck alarm"; then
      seen=1; break
    fi
    sleep 3
  done
fi
if [ $seen -eq 1 ]; then
  echo "PASS notifyAt with the app closed: its notification came" >> "$dir/results.txt"
else
  echo "FAIL notifyAt with the app closed: no notification" >> "$dir/results.txt"
  adb shell dumpsys alarm < /dev/null 2>/dev/null | grep -i -A3 javacheck | head -20 >> "$dir/results.txt"
fi
cat "$dir/results.txt"
[ $done -eq 1 ] || { echo "FAIL the Java check did not finish"; exit 1; }
! grep -q "^FAIL" "$dir/results.txt"
