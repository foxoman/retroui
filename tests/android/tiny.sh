#!/bin/sh
# The tiny APKs on a running emulator or phone (0.99.48; `retroapk --tiny`, and with --gpu): installed,
# opened, their words on the screen, turned both ways, put away and brought back -- still there, no
# crash. (A tiny program has no driver of its controls: `apps.sh`'s tour is not for it.) 0.99.49: one
# whose words come only once its threads and its job are done (tools/tinythreads.nim), and one built
# from a run of the app (`--pgo`).
#
#   sh tests/android/tiny.sh OUT PACKAGE FILE.apk [PACKAGE FILE.apk ...]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
out=$1
shift
mkdir -p "$out"
failed=0
alive() { [ -n "$(adb shell pidof "$1" < /dev/null 2>/dev/null | tr -d '\r')" ]; }
while [ $# -ge 2 ]; do
  pkg=$1
  apk=$2
  shift 2
  name=$(basename "$apk" .apk)
  echo "== $name ($(wc -c < "$apk") bytes)"
  adb uninstall "$pkg" < /dev/null > /dev/null 2>&1
  adb install -r "$apk" < /dev/null > /dev/null || { echo "FAIL $name: it did not install"; failed=$((failed + 1)); continue; }
  adb logcat -b crash -c < /dev/null > /dev/null 2>&1
  bad=""
  act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$pkg" \
        < /dev/null 2>/dev/null | tr -d '\r' | tail -1)
  adb shell am start -W -n "$act" < /dev/null > /dev/null 2>&1
  for i in 1 2 3 4 5 6; do sleep 3; alive "$pkg" && break; done
  sleep 3
  adb exec-out screencap -p < /dev/null > "$out/$name-1.png" 2>/dev/null
  alive "$pkg" || bad="it closed when opened"
  if [ -z "$bad" ] && [ -x build/colorcount ]; then
    # (its words, dark on the light window: some thousand pixels of a phone's screen)
    dark=$(build/colorcount "$out/$name-1.png" 000000 60)
    echo "  $dark dark pixels"
    [ "$dark" -gt 400 ] || bad="its words are not on the screen"
  fi
  adb shell settings put system accelerometer_rotation 0 < /dev/null
  for r in 1 0; do
    adb shell settings put system user_rotation $r < /dev/null
    sleep 2
  done
  [ -z "$bad" ] && ! alive "$pkg" && bad="it closed when the screen was turned"
  adb shell input keyevent KEYCODE_HOME < /dev/null
  sleep 2
  adb shell am start -n "$act" < /dev/null > /dev/null 2>&1
  sleep 3
  adb exec-out screencap -p < /dev/null > "$out/$name-2.png" 2>/dev/null
  [ -z "$bad" ] && ! alive "$pkg" && bad="it closed when put away and brought back"
  if [ -n "$bad" ]; then
    echo "FAIL $name: $bad"
    timeout 60 adb logcat -d -b crash < /dev/null 2>/dev/null | tail -40
    failed=$((failed + 1))
  else
    echo "ok   $name"
  fi
  adb uninstall "$pkg" < /dev/null > /dev/null 2>&1
done
echo "tiny APKs: $failed failed"
exit $failed
