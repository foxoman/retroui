#!/bin/sh
# (0.99.54) An Android app's touches and pens on any Linux computer with clang: android_glue.c itself, built with
# the Android headers retroapk carries, given made-up events (check.c).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$here/../..
if ! command -v clang > /dev/null || [ "$(uname)" != Linux ]; then
  echo "no clang on a Linux computer: skipped"
  exit 0
fi
work=${TMPDIR:-/tmp}/retro-android-touch
mkdir -p "$work"
tar xzf "$root/tools/android/sysroot.tar.gz" -C "$work" --wildcards '*include/android/*' '*include/jni.h'
# (the rest of Android -- its loopers, windows, Java -- is named there and never called: left open)
clang -w -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=undefined -std=gnu11 -D_GNU_SOURCE \
  '-D__INTRODUCED_IN(x)=' '-D__INTRODUCED_IN_32(x)=' '-D__INTRODUCED_IN_64(x)=' \
  '-D__REMOVED_IN(...)=' '-D__DEPRECATED_IN(...)=' -idirafter "$work/usr/include" -I "$root/src/retroui/uirelays/drivers" \
  -fno-pie -no-pie "$here/check.c" -o "$work/check" -lm -ldl -lpthread -Wl,--unresolved-symbols=ignore-all
ASAN_OPTIONS=detect_leaks=0 "$work/check"
