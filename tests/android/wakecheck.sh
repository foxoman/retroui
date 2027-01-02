#!/bin/sh
# An app closed and woken at a time, and its work held with no window (tests/android/wakecheck.nim, 0.99.63): alarms on time
# allowed as a user would, the app opened -- it sets its alarm --, put away and its process ended, then waited for. What the
# system says of its service and its wake lock is kept too. Fails when a check failed, or it was not woken.
#
#   sh tests/android/wakecheck.sh [APK] [DIR]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -u
apk=${1:-build/wakecheck.apk}
dir=${2:-live/wake}
pkg=org.retro.wakecheck
mkdir -p "$dir"
a() { adb "$@" < /dev/null; }
a uninstall $pkg > /dev/null 2>&1
a install "$apk" || exit 1
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
a shell appops set $pkg SCHEDULE_EXACT_ALARM allow > /dev/null 2>&1
a shell pm grant $pkg android.permission.POST_NOTIFICATIONS > /dev/null 2>&1
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)
a logcat -c > /dev/null 2>&1
a shell am start -W -n "$act" > /dev/null 2>&1
phase() { a shell run-as $pkg cat files/phase.txt 2>/dev/null | tr -d '\r'; }
for i in $(seq 1 60); do [ "$(phase)" = set ] && break; sleep 1; done
sleep 3
a shell input keyevent KEYCODE_HOME > /dev/null 2>&1
sleep 2
# (as Android ends an app in the background: its alarms stay -- a force stop would take them)
a shell am kill $pkg > /dev/null 2>&1
echo "ended: pid '$(a shell pidof $pkg | tr -d '\r')'"
for i in $(seq 1 180); do
  if [ "$(phase)" = held ] && [ ! -s "$dir/service.txt" ]; then
    a shell dumpsys activity services $pkg > "$dir/service.txt" 2>/dev/null
    a shell dumpsys power 2>/dev/null | grep "$pkg" >> "$dir/service.txt"
  fi
  a shell run-as $pkg cat files/results.txt 2>/dev/null | grep -q "^DONE" && break
  sleep 1
done
a shell run-as $pkg cat files/results.txt 2>/dev/null | tr -d '\r' > "$dir/results.txt"
a logcat -d > "$dir/log.txt" 2>/dev/null
cat "$dir/results.txt"
grep -h "isForeground\|:work" "$dir/service.txt" 2>/dev/null | head -4
grep -q "^DONE" "$dir/results.txt" && ! grep -q "^FAIL" "$dir/results.txt"
