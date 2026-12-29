#!/bin/sh
# The device check (tests/android/devicecheck.nim, 0.99.3) on a running emulator or phone (adb):
# started with the GPU asked for, answered as it goes -- its pages under and over the drawing
# looked at (a screenshot, each color counted: build/colorcount), the window resized while a
# video plays under the drawing, the window read by uiautomator (a screen reader's way) while
# views come and go -- then its results.txt fetched into live/device with the screenshots.
# Fails when a check failed, the app stopped, or no results came.
#
#   sh tests/android/devicecheck.sh [APK] [DIR]
#   sh tests/android/devicecheck.sh APK DIR ab     (0.99.27, a device of one's own: the list dragged
#       with 0.99.26's switches each way -- paced or not, the lead timed or 0.97's -- and 0.99.28's --
#       unbuffered touch, the late start, both --, by OpenGL ES and by Vulkan; then the app started
#       six times, Vulkan's early device off and on in turn, each first frame's time. The lines in
#       DIR/results.txt)
set -u
# (0.99.35: each adb call a minute at most -- the emulator stopped answering in this check, 0.99.32
# to 0.99.34, and the script waited on it the whole 20 minutes, saying nothing. 0.99.36: adb by its
# path -- `timeout` runs a program, and `command` is the shell's: "failed to execute process",
# every call)
adbPath=$(command -v adb)
adb() { timeout -k 5 60 "$adbPath" "$@"; }
apk=${1:-build/devicecheck.apk}
dir=${2:-live/device}
mode=${3:-}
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
phase() { adb shell run-as $pkg cat files/phase.txt < /dev/null 2>/dev/null | tr -d '\r'; }
ack() { adb shell run-as $pkg touch "files/ack-$1" < /dev/null > /dev/null 2>&1; }
finished() { adb shell run-as $pkg ls files/results.txt < /dev/null > /dev/null 2>&1; }
running() { [ -n "$(adb shell pidof $pkg < /dev/null 2>/dev/null | tr -d '\r')" ]; }
shot() { adb exec-out screencap -p > "$dir/$1.png" 2>/dev/null < /dev/null; }
if [ "$mode" = ab ]; then
  fresh() {
    adb shell am force-stop $pkg < /dev/null
    adb shell "run-as $pkg sh -c 'rm -f files/results.txt files/phase.txt files/ack-*'" < /dev/null > /dev/null 2>&1
    adb shell am start -W -n "$act" --es RETRO_GPU 1 "$@" < /dev/null > /dev/null 2>&1
  }
  results() { adb exec-out run-as $pkg cat files/results.txt < /dev/null 2>/dev/null; }
  size=$(adb shell wm size < /dev/null | tr -d '\r' | tail -1 | sed 's/.*: *//')
  w=${size%x*}; h=${size#*x}
  : > "$dir/results.txt"
  for api in gl vulkan; do
    fresh --es RETRO_GPU_API $api --es RETRO_DEVICECHECK_ONLY ab
    for i in $(seq 1 240); do
      finished && break
      p=$(phase)
      case "$p" in
        ab-*)
          [ -n "$(adb shell run-as $pkg ls "files/ack-$p" < /dev/null 2>/dev/null | tr -d '\r')" ] && { sleep 1; continue; }
          for k in 1 2 3 4 5 6; do      # (a finger up the list and down again, 400 ms each way)
            adb shell input swipe $((w / 2)) $((h * 3 / 4)) $((w / 2)) $((h / 4)) 400 < /dev/null
            adb shell input swipe $((w / 2)) $((h / 4)) $((w / 2)) $((h * 3 / 4)) 400 < /dev/null
          done
          sleep 1
          ack "$p" ;;
        *) sleep 1 ;;
      esac
    done
    results | grep -E "^(FAIL|INFO ab)" | sed "s/^\(INFO\|FAIL\) /\1 $api: /" >> "$dir/results.txt"
  done
  for k in 1 2 3; do
    for early in 0 1; do
      fresh --es RETRO_GPU_API vulkan --es RETRO_GPU_EARLY $early --es RETRO_DEVICECHECK_ONLY first
      for i in $(seq 1 30); do finished && break; sleep 1; done
      results | grep "^INFO first frame" >> "$dir/results.txt"
    done
  done
  adb shell am force-stop $pkg < /dev/null
  cat "$dir/results.txt"
  ! grep -q '^FAIL' "$dir/results.txt"
  exit
fi
# (0.99.31: in the emulator no video under the drawing as the window is resized -- its decoder,
# on the host, froze the emulator then, two runs in three: adb never answered again)
emu=$(adb shell getprop ro.boot.qemu < /dev/null 2>/dev/null | tr -d '\r')
[ "$emu" = 1 ] || emu=$(adb shell getprop ro.kernel.qemu < /dev/null 2>/dev/null | tr -d '\r')
sdk=$(adb shell getprop ro.build.version.sdk < /dev/null 2>/dev/null | tr -d '\r')
# (0.99.35: Android 11's emulator by OpenGL ES -- its host's Vulkan stopped the whole emulator a
# few seconds into this check, 0.99.32 to 0.99.34, "adb: could not connect"; the newer ones'
# Vulkan runs it)
oldemu=0
more=""; [ -n "${ONLY:-}" ] && more="--es RETRO_DEVICECHECK_ONLY $ONLY"      # (0.99.57: ONLY=reader: that phase alone)
[ "$emu" = 1 ] && [ "${sdk:-99}" -le 30 ] && oldemu=1
if [ $oldemu -eq 1 ]; then
  echo "devicecheck: Android $sdk's emulator: by OpenGL ES, not Vulkan"
  adb shell am start -W -n "$act" --es RETRO_GPU 1 --es RETRO_GPU_API gl --es RETRO_DEVICECHECK_VIDEO 0 \
    $more < /dev/null > /dev/null 2>&1
elif [ "$emu" = 1 ]; then
  adb shell am start -W -n "$act" --es RETRO_GPU 1 --es RETRO_DEVICECHECK_VIDEO 0 $more < /dev/null > /dev/null 2>&1
else
  adb shell am start -W -n "$act" --es RETRO_GPU 1 $more < /dev/null > /dev/null 2>&1
fi
extra=""
looked=0; resized=0; asked=0; readers=0; gone=0; was=""; start=$(date +%s)
for i in $(seq 1 400); do
  finished && break
  # (0.99.35: each phase said as it comes, the seconds since the start -- the log then shows where
  # an emulator stopped)
  now=$(phase)
  [ "$now" != "$was" ] && { echo "devicecheck: ${now:-starting} ($(( $(date +%s) - start )) s)"; was=$now; }
  if ! running; then
    gone=$((gone + 1))
    if [ $gone -ge 3 ]; then
      extra="$extra
FAIL the app stopped (phase $(phase))"
      break
    fi
  else gone=0; fi
  case "$now" in
    under-ready)
      if [ $looked -eq 0 ]; then
        sleep 1
        shot under
        adb exec-out run-as $pkg cat files/expect.txt < /dev/null > "$dir/expect.txt" 2>/dev/null
        while read -r color least; do
          [ -n "$color" ] || continue
          got=$(build/colorcount "$dir/under.png" "$color")
          if [ "$got" -ge "$least" ]; then extra="$extra
PASS B5/E2/B6: #$color on the screen ($got pixels, $least at least)"
          else extra="$extra
FAIL B5/E2/B6: #$color on the screen ($got pixels, $least at least)"; fi
        done < "$dir/expect.txt"
        looked=1
        ack under
      fi ;;
    video)
      if [ $resized -eq 0 ]; then
        sleep 3
        shot video
        # (0.99.35: not in the emulator -- resizing its window, a page under the drawing or a video,
        # stopped the emulator itself on CI, 0.99.32 to 0.99.34: its host's side of the GPU)
        if [ "$emu" != 1 ]; then
          adb shell wm size 1000x700 < /dev/null > /dev/null 2>&1; sleep 3
          adb shell wm size 700x1000 < /dev/null > /dev/null 2>&1; sleep 3
          adb shell wm size reset < /dev/null > /dev/null 2>&1; sleep 3
        fi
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
    reader)
      if [ $readers -eq 0 ]; then
        # (a page makes its tree when it is first asked for one: a few readings until it is there)
        readers=1
        out="" in=""
        for k in 1 2 3 4 5 6 7 8; do
          sleep 1
          adb shell uiautomator dump /data/local/tmp/devicecheck.xml < /dev/null > /dev/null 2>&1
          seen=$(adb shell cat /data/local/tmp/devicecheck.xml < /dev/null 2>/dev/null)
          # (an emulator with no KVM takes more than the five seconds Android waits: told to wait)
          at=$(echo "$seen" | sed -n 's/.*text="Wait"[^>]*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]".*/\1 \2 \3 \4/p' |
               awk '{ print int(($1 + $3) / 2), int(($2 + $4) / 2) }')
          [ -n "$at" ] && adb shell input tap $at < /dev/null
          case "$seen" in *"Outside the page"*) out=' ' ;; esac
          case "$seen" in *"Inside the page"*) in=' ' ;; esac
          [ -n "$out" ] && [ -n "$in" ] && break
        done
        if [ -n "$out" ] && [ -n "$in" ]; then extra="$extra
PASS a screen reader is told of the app's controls and of what is in a view of its own beside them"
        else extra="$extra
FAIL a screen reader: the app's control ${out:-not }told of, the page's ${in:-not }told of"; fi
        ack reader
      fi ;;
  esac
  sleep 1
done
shot end
for f in results.txt; do
  adb exec-out run-as $pkg cat "files/$f" < /dev/null > "$dir/$f" 2>/dev/null
done
# (the posters again, drawn by Vulkan: C6 -- not in Android 11's emulator, above)
if [ -s "$dir/results.txt" ] && [ $oldemu -eq 1 ]; then
  extra="$extra
SKIP vulkan: Android $sdk's emulator (its host's Vulkan stopped the emulator)"
elif [ -s "$dir/results.txt" ]; then
  adb shell am force-stop $pkg < /dev/null
  adb shell "run-as $pkg sh -c 'rm -f files/results.txt files/phase.txt files/ack-*'" < /dev/null > /dev/null 2>&1
  adb shell am start -W -n "$act" --es RETRO_GPU 1 --es RETRO_GPU_API vulkan --es RETRO_DEVICECHECK_ONLY posters \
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
grep -q "^PASS" "$dir/results.txt" || { echo "no results from the device check"; printf '%s\n' "$extra"; exit 1; }
printf '%s\n' "$extra" | sed '/^$/d' >> "$dir/results.txt"
cat "$dir/results.txt"
! grep -q '^FAIL' "$dir/results.txt"
