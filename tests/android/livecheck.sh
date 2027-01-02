#!/bin/sh
# Live video's check in the emulator or on a device (tests/android/livecheck.nim, 0.99.63): the app started, put away and
# brought back when it asks, its results.txt fetched into DIR. Fails when a check failed, or no results came.
#
#   sh tests/android/livecheck.sh [APK] [DIR]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -u
apk=${1:-build/livecheck.apk}
dir=${2:-live/live}
pkg=org.retro.livecheck
mkdir -p "$dir"
a() { adb "$@" < /dev/null; }
a install -r "$apk" || exit 1
a shell am force-stop $pkg
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
a shell "run-as $pkg sh -c 'rm -f files/results.txt files/phase.txt files/ack-*'" > /dev/null 2>&1
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)
a logcat -c > /dev/null 2>&1
sdk=$(a shell getprop ro.build.version.sdk 2>/dev/null | tr -d '\r')
emu=$(a shell getprop ro.boot.qemu 2>/dev/null | tr -d '\r')
[ "$emu" = 1 ] || emu=$(a shell getprop ro.kernel.qemu 2>/dev/null | tr -d '\r')
# (Android 11's emulator by OpenGL ES, as the device check)
# (LIVE_API=gl or vulkan: frames drawn by the GPU, so the pictures go into its texture; an emulator's are the processor's
# unless it is asked for)
if [ -n "${LIVE_API:-}" ]; then set -- --es RETRO_GPU 1 --es RETRO_GPU_API "$LIVE_API" --es RETRO_VULKAN_VIDEO 1
elif [ "$emu" = 1 ] && [ "${sdk:-99}" -le 30 ]; then set -- --es RETRO_GPU_API gl
else set --; fi
a shell am start -W -n "$act" "$@" > /dev/null 2>&1
for i in $(seq 1 240); do
  a shell run-as $pkg ls files/results.txt > /dev/null 2>&1 && break
  if [ "$(a shell run-as $pkg cat files/phase.txt 2>/dev/null | tr -d '\r')" = away ]; then
    a shell input keyevent KEYCODE_HOME > /dev/null 2>&1
    sleep 3
    a shell am start -n "$act" > /dev/null 2>&1
    sleep 2
    a shell run-as $pkg touch files/ack-away > /dev/null 2>&1
    sleep 3
  fi
  sleep 1
done
a shell run-as $pkg cat files/results.txt 2>/dev/null | tr -d '\r' > "$dir/results.txt"
a logcat -d > "$dir/log.txt" 2>/dev/null
cat "$dir/results.txt"
[ -s "$dir/results.txt" ] && ! grep -q "^FAIL" "$dir/results.txt"
