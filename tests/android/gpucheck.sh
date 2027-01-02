#!/bin/sh
# The GPU lost and back (tests/android/gpucheck.nim, 0.99.63): the app opened with the graphics card asked for, put away when it says
# so, opened again. Fails when a check failed or the app ended.
#
#   sh tests/android/gpucheck.sh [APK] [DIR]        (GPU_API=vulkan: by Vulkan; gl, OpenGL, the default)
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -u
apk=${1:-build/gpucheck.apk}
dir=${2:-live/gpuback}
pkg=org.retro.gpucheck
mkdir -p "$dir"
a() { adb "$@" < /dev/null; }
a uninstall $pkg > /dev/null 2>&1
a install "$apk" || exit 1
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)
a logcat -c > /dev/null 2>&1
phase() { a shell run-as $pkg cat files/phase.txt 2>/dev/null | tr -d '\r'; }
a shell am start -W -n "$act" --es RETRO_GPU 1 --es RETRO_GPU_API "${GPU_API:-gl}" > /dev/null 2>&1
for i in $(seq 1 90); do case "$(phase)" in away|done) break ;; esac; sleep 1; done
if [ "$(phase)" = away ]; then
  sleep 1
  pid=$(a shell pidof $pkg | tr -d '\r')
  a shell input keyevent KEYCODE_HOME > /dev/null 2>&1
  sleep 8
  now=$(a shell pidof $pkg | tr -d '\r')
  if [ -n "$pid" ] && [ "$pid" = "$now" ]; then put="PASS the GPU lost with no window there: the app goes on"
  else put="FAIL the app ended in the background ($pid, $now)"; fi
  a shell am start -n "$act" > /dev/null 2>&1
  for i in $(seq 1 60); do [ "$(phase)" = done ] && break; sleep 1; done
fi
{ a shell run-as $pkg cat files/results.txt 2>/dev/null | tr -d '\r'; echo "${put:-}"; } > "$dir/results.txt"
a exec-out screencap -p > "$dir/last.png" 2>/dev/null
a logcat -d > "$dir/log.txt" 2>/dev/null
cat "$dir/results.txt"
grep -q "^DONE" "$dir/results.txt" && ! grep -q "^FAIL" "$dir/results.txt"
