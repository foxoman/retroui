#!/bin/sh
# The libraries retroapk's own Android files link (tests/android/libscheck.nim, 0.99.58), each called once in the emulator:
#
#   sh tests/android/libscheck.sh [APK]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apk=${1:-build/libscheck.apk}
pkg=org.retro.libscheck
a() { timeout "${LIMIT:-120}" "${ADB:-adb}" "$@" < /dev/null; }
a install -r -g "$apk" | tail -1
a logcat -c > /dev/null 2>&1
a shell am start -W -n "$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)" > /dev/null 2>&1
said=
for k in $(seq 1 "${WAIT:-30}"); do
  said=$(a logcat -d 2>/dev/null | tr -d '\r' | sed -n 's/.*\(LIBS [PF].*\)/\1/p' | head -1)
  [ -n "$said" ] && break
  sleep 1
done
a uninstall $pkg > /dev/null 2>&1
echo "${said:-LIBS FAIL the app said nothing}"
[ "$said" = "LIBS PASS" ]
