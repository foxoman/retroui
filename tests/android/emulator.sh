#!/bin/sh
# What the systems workflow runs in Android's emulator: the live check
# (tests/live/android.sh), the 3D view on Android's GPU against the CPU
# (tests/gpu3d/gpu3dcheck.nim, its results in live/gpu3d; "no GPU here"
# is not a failure), the device check (tests/android/devicecheck.sh, its
# results in live/device), the stream check (tests/android/streamcheck.sh, 0.99.7: a film with
# AC-3 sound through retro_exoplayer and FFmpeg's decoders, its results in live/stream), the Java
# check (tests/android/javacheck.sh, 0.99.16: the cache folder, a sound off the frame, the polls'
# garbage in Java, notifyAt with the app closed; its results in live/java), then every app opened
# and driven (tests/android/apps.sh). Ends with 1 when one of them failed.
set -u
sh tests/live/android.sh; live=$?
gpu=0
if [ -f build/gpu3dcheck.apk ]; then
  sh tests/live/android.sh build/gpu3dcheck.apk org.retro.gpu3dcheck live/gpu3d; gpu=$?
fi
dev=0
if [ -f build/devicecheck.apk ]; then
  sh tests/android/devicecheck.sh build/devicecheck.apk live/device; dev=$?
fi
stream=0
if [ -f build/streamcheck.apk ]; then
  sh tests/android/streamcheck.sh build/streamcheck.apk live/stream; stream=$?
fi
java=0
if [ -f build/javacheck.apk ]; then
  sh tests/android/javacheck.sh build/javacheck.apk live/java; java=$?
fi
sh tests/android/apps.sh build/apps/list.txt; apps=$?
[ $live -eq 0 ] && [ $gpu -eq 0 ] && [ $dev -eq 0 ] && [ $stream -eq 0 ] && [ $java -eq 0 ] &&
  [ $apps -eq 0 ]
