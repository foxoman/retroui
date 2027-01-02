#!/bin/sh
# What the systems workflow runs in Android's emulator: the live check
# (tests/live/android.sh), the 3D view on Android's GPU against the CPU
# (tests/gpu3d/gpu3dcheck.nim, its results in live/gpu3d; "no GPU here"
# is not a failure), the device check (tests/android/devicecheck.sh, its
# results in live/device), the stream check (tests/android/streamcheck.sh, 0.99.7: a film with
# AC-3 sound through retro_exoplayer and FFmpeg's decoders, its results in live/stream), the Java
# check (tests/android/javacheck.sh, 0.99.16: the cache folder, a sound off the frame, the polls'
# garbage in Java, notifyAt with the app closed; its results in live/java), the audit check
# (tests/android/auditcheck.sh, 0.99.34: a WebView's keys and its telling the app, Back over a
# dialog, the font size, a cutout sideways, a mouse's pointer; its results in live/audit), an app closed and woken
# by its alarm (tests/android/wakecheck.sh, 0.99.63; live/wake), a file picked (tests/android/pickcheck.sh, 0.99.63; live/pick),
# the GPU lost and back (tests/android/gpucheck.sh, 0.99.63; live/gpuback), live video (tests/android/livecheck.sh, 0.99.63;
# live/live), GeckoView's pages
# (tests/android/gecko.sh, 0.99.52: typed in, its lists and dates, a window, downloads; live/gecko), then
# every app opened and driven (tests/android/apps.sh). Ends with 1 when one of them failed.
#
# (0.99.19) Each check has 20 minutes at most: one that hung (the device check, since 0.99.16 --
# its app stopped when uiautomator let go of accessibility) took the job's 90 with it, and none
# after it ran.
#
# (0.99.31) After each, the emulator asked if it still answers: one that froze -- its own video
# decoder, the device check's resize -- is said once and the rest left, the job ended in its time
# (before, each check after it waited its 20 minutes and the job was cancelled at 90).
#
# (0.99.38) One that stopped answering is asked again once adb's link is made anew (three minutes
# at most), and its check run once more: Android 36's emulator went "offline" to adb in the
# middle of the device check, every check of it passed so far -- adb's link, not the emulator.
set -u
bounded() {
  timeout -k 10 1200 "$@"; r=$?
  [ $r -eq 124 ] && echo "FAIL $2: still running after 20 minutes, stopped"
  if ! alive; then
    revive || { echo "FAIL the emulator stopped answering during $2: the checks after it not run"; exit 1; }
    echo "INFO the emulator answers again (adb's link made anew): $2 run once more"
    timeout -k 10 1200 "$@"; r=$?
    [ $r -eq 124 ] && echo "FAIL $2: still running after 20 minutes, stopped"
    alive || { echo "FAIL the emulator stopped answering during $2 again: the checks after it not run"; exit 1; }
  fi
  return $r
}
alive() { timeout 60 adb shell true < /dev/null > /dev/null 2>&1; }
revive() {
  adb reconnect offline > /dev/null 2>&1
  timeout 180 adb wait-for-device > /dev/null 2>&1 && alive && return 0
  adb kill-server > /dev/null 2>&1
  adb start-server > /dev/null 2>&1
  timeout 180 adb wait-for-device > /dev/null 2>&1 && alive
}
bounded sh tests/live/android.sh; live=$?
gpu=0
if [ -f build/gpu3dcheck.apk ]; then
  bounded sh tests/live/android.sh build/gpu3dcheck.apk org.retro.gpu3dcheck live/gpu3d; gpu=$?
fi
dev=0
if [ -f build/devicecheck.apk ]; then
  bounded sh tests/android/devicecheck.sh build/devicecheck.apk live/device; dev=$?
fi
stream=0
if [ -f build/streamcheck.apk ]; then
  bounded sh tests/android/streamcheck.sh build/streamcheck.apk live/stream; stream=$?
fi
java=0
if [ -f build/javacheck.apk ]; then
  bounded sh tests/android/javacheck.sh build/javacheck.apk live/java; java=$?
fi
audit=0
if [ -f build/auditcheck.apk ]; then
  bounded sh tests/android/auditcheck.sh build/auditcheck.apk live/audit; audit=$?
fi
launcher=0
if [ -f build/launchercheck.apk ]; then
  bounded sh tests/android/launchercheck.sh build/launchercheck.apk live/launcher build/javacheck.apk; launcher=$?
fi
tiny=0
if [ -f build/hellotiny.apk ]; then
  bounded sh tests/android/tiny.sh live/tiny org.retro.hellotiny build/hellotiny.apk \
    org.retro.hellotinygpu build/hellotinygpu.apk org.retro.tinythreads build/tinythreads.apk \
    org.retro.hellopgo build/hellopgo.apk; tiny=$?
fi
wake=0
if [ -f build/wakecheck.apk ]; then
  bounded sh tests/android/wakecheck.sh build/wakecheck.apk live/wake; wake=$?
fi
pick=0
if [ -f build/pickcheck.apk ]; then
  bounded sh tests/android/pickcheck.sh build/pickcheck.apk live/pick; pick=$?
fi
back=0
if [ -f build/gpucheck.apk ]; then
  bounded sh tests/android/gpucheck.sh build/gpucheck.apk live/gpuback; back=$?
fi
video=0
if [ -f build/livecheck.apk ]; then
  LIVE_API=gl bounded sh tests/android/livecheck.sh build/livecheck.apk live/live; video=$?
fi
gecko=0
if [ -f build/geckocheck.apk ]; then
  bounded sh tests/android/gecko.sh build/geckocheck.apk live/gecko; gecko=$?
fi
sh tests/android/apps.sh build/apps/list.txt; apps=$?
alive || echo "FAIL the emulator stopped answering during the apps"
[ $live -eq 0 ] && [ $gpu -eq 0 ] && [ $dev -eq 0 ] && [ $stream -eq 0 ] && [ $java -eq 0 ] &&
  [ $audit -eq 0 ] && [ $launcher -eq 0 ] && [ $tiny -eq 0 ] && [ $gecko -eq 0 ] &&
  [ $wake -eq 0 ] && [ $pick -eq 0 ] && [ $back -eq 0 ] && [ $video -eq 0 ] && [ $apps -eq 0 ]
