#!/bin/sh
# The stream check (tests/android/streamcheck.nim, 0.99.7) on a running emulator or phone (adb):
# a film with AC-3 sound made with ffmpeg (FFmpeg's own test picture and a tone, 8 s) put in the
# app's data folder, the app started, its results.txt fetched into live/stream. Fails when a check
# failed, the app stopped, or no results came.
#
#   sh tests/android/streamcheck.sh [APK] [DIR]
set -u
apk=${1:-build/streamcheck.apk}
dir=${2:-live/stream}
pkg=org.retro.streamcheck
mkdir -p "$dir"
film="$dir/ac3.mkv"
ffmpeg -loglevel error -y -f lavfi -i testsrc=size=320x240:rate=25 -f lavfi -i sine=frequency=440 \
  -t 8 -c:v mpeg4 -q:v 5 -c:a ac3 -ac 2 "$film" < /dev/null || { echo "FAIL no ffmpeg to make the film"; exit 1; }
adb install -r "$apk" < /dev/null
adb shell am force-stop $pkg < /dev/null
adb shell input keyevent KEYCODE_WAKEUP < /dev/null > /dev/null 2>&1
adb shell wm dismiss-keyguard < /dev/null > /dev/null 2>&1
# (0.99.19: quoted twice -- adb joins its words; with the single quotes alone the device ran
# `sh -c mkdir` and wrote the film nowhere: "A1: ac3.mkv is in its data folder" failed)
adb shell "run-as $pkg sh -c 'mkdir -p files; rm -f files/results.txt'" < /dev/null > /dev/null 2>&1
adb shell "run-as $pkg sh -c 'cat > files/ac3.mkv'" < "$film"
act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg \
      < /dev/null 2>/dev/null | tr -d '\r' | tail -1)
adb logcat -c < /dev/null > /dev/null 2>&1
adb shell am start -W -n "$act" < /dev/null > /dev/null 2>&1
got=0
for i in $(seq 1 90); do
  if adb shell run-as $pkg ls files/results.txt < /dev/null > /dev/null 2>&1; then got=1; break; fi
  sleep 1
done
adb exec-out run-as $pkg cat files/results.txt < /dev/null > "$dir/results.txt" 2>/dev/null
adb logcat -d < /dev/null > "$dir/logcat.txt" 2>/dev/null
cat "$dir/results.txt"
[ $got -eq 1 ] || { echo "FAIL no results (the app stopped?)"; exit 1; }
! grep -q "^FAIL" "$dir/results.txt"
