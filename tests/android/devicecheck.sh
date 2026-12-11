#!/bin/sh
# The device check (tests/android/devicecheck.nim, 0.99.3) on a running emulator or phone (adb):
# started with the GPU asked for, answered as it goes -- its pages under and over the drawing
# looked at (a screenshot, each color counted: build/colorcount), the window resized while a
# video plays under the drawing, the window read by uiautomator (a screen reader's way) while
# views come and go -- then its results.txt fetched into live/device with the screenshots.
# Fails when a check failed, the app stopped, or no results came.
#
#   sh tests/android/devicecheck.sh [APK] [DIR]
set -u
apk=${1:-build/devicecheck.apk}
dir=${2:-live/device}
pkg=org.retro.devicecheck
mkdir -p "$dir"
# (every adb reads from /dev/null: adb shell would eat the script's input. 0.99.19: a command for
# run-as's shell is quoted twice -- adb joins its words, and the single quotes alone were this
# shell's: the device ran `sh -c rm`, nothing removed, and the Vulkan run below read the first
# run's results)
adb install -r "$apk" < /dev/null
adb shell am force-stop $pkg < /dev/null
adb shell input keyevent KEYCODE_WAKEUP < /dev/null > /dev/null 2>&1
adb shell wm dismiss-keyguard < /dev/null > /dev/null 2>&1
adb shell "run-as $pkg sh -c 'rm -f files/results.txt files/phase.txt files/ack-*'" < /dev/null > /dev/null 2>&1
act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg \
      < /dev/null 2>/dev/null | tr -d '\r' | tail -1)
adb logcat -c < /dev/null > /dev/null 2>&1
adb shell am start -W -n "$act" --es RETRO_GPU 1 < /dev/null > /dev/null 2>&1
phase() { adb shell run-as $pkg cat files/phase.txt < /dev/null 2>/dev/null | tr -d '\r'; }
ack() { adb shell run-as $pkg touch "files/ack-$1" < /dev/null > /dev/null 2>&1; }
finished() { adb shell run-as $pkg ls files/results.txt < /dev/null > /dev/null 2>&1; }
running() { [ -n "$(adb shell pidof $pkg < /dev/null 2>/dev/null | tr -d '\r')" ]; }
shot() { adb exec-out screencap -p > "$dir/$1.png" 2>/dev/null < /dev/null; }
extra=""
looked=0; resized=0; asked=0; gone=0
for i in $(seq 1 400); do
  finished && break
  if ! running; then
    gone=$((gone + 1))
    if [ $gone -ge 3 ]; then
      extra="$extra
FAIL the app stopped (phase $(phase))"
      break
    fi
  else gone=0; fi
  case "$(phase)" in
    under-ready)
      if [ $looked -eq 0 ]; then
        sleep 1
        shot under
        adb exec-out run-as $pkg cat files/expect.txt < /dev/null > "$dir/expect.txt" 2>/dev/null
        while read -r color least; do
          [ -n "$color" ] || continue
          got=$(build/colorcount "$dir/under.png" "$color")
          if [ "$got" -ge "$least" ]; then extra="$extra
PASS B5/E2: #$color on the screen ($got pixels, $least at least)"
          else extra="$extra
FAIL B5/E2: #$color on the screen ($got pixels, $least at least)"; fi
        done < "$dir/expect.txt"
        looked=1
        ack under
      fi ;;
    video)
      if [ $resized -eq 0 ]; then
        sleep 3
        shot video
        adb shell wm size 1000x700 < /dev/null > /dev/null 2>&1; sleep 3
        adb shell wm size 700x1000 < /dev/null > /dev/null 2>&1; sleep 3
        adb shell wm size reset < /dev/null > /dev/null 2>&1; sleep 3
        shot resized
        resized=1
        ack video
      fi ;;
    access)
      if [ $asked -eq 0 ]; then
        for k in 1 2 3 4 5 6; do
          adb shell uiautomator dump /data/local/tmp/devicecheck.xml < /dev/null > /dev/null 2>&1
        done
        asked=1
        ack access
      fi ;;
  esac
  sleep 1
done
shot end
for f in results.txt; do
  adb exec-out run-as $pkg cat "files/$f" < /dev/null > "$dir/$f" 2>/dev/null
done
# (the posters again, drawn by Vulkan: C6)
if [ -s "$dir/results.txt" ]; then
  adb shell am force-stop $pkg < /dev/null
  adb shell "run-as $pkg sh -c 'rm -f files/results.txt files/phase.txt files/ack-*'" < /dev/null > /dev/null 2>&1
  adb shell am start -W -n "$act" --es RETRO_GPU 1 --es RETRO_GPU_API vulkan --es DEVICECHECK_ONLY posters \
    < /dev/null > /dev/null 2>&1
  for i in $(seq 1 90); do finished && break; sleep 1; done
  shot vulkan
  if finished; then
    adb exec-out run-as $pkg cat files/results.txt < /dev/null 2>/dev/null | sed 's/^\(PASS\|FAIL\|SKIP\|INFO\) /\1 vulkan: /' \
      | grep -v "DONE" >> "$dir/results.txt"
  else
    extra="$extra
FAIL vulkan: no results from the posters drawn by Vulkan"
  fi
fi
adb logcat -d < /dev/null 2>/dev/null | grep -E "FATAL EXCEPTION|AndroidRuntime|$pkg|retro *:|uirelays" \
  | tail -80 > "$dir/logcat.txt"
if grep -q "FATAL EXCEPTION" "$dir/logcat.txt"; then extra="$extra
FAIL the system says the app stopped (logcat.txt)"; fi
[ -s "$dir/results.txt" ] || { echo "no results from the device check"; printf '%s\n' "$extra"; exit 1; }
printf '%s\n' "$extra" | sed '/^$/d' >> "$dir/results.txt"
cat "$dir/results.txt"
! grep -q '^FAIL' "$dir/results.txt"
