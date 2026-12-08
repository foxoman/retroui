#!/bin/sh
# Makes classes.dex in this folder from RetroWallpaper.java -- what `retroapk` puts in the APK of an
# app that imports retroui/wallpaper (its users build no Java). Run it after a change to the Java.
# Needs javac, an android.jar of API 26 or newer (ANDROID_JAR, or the newest platform of the
# Android SDK in ANDROID_HOME) and d8, or dx (Debian: dalvik-exchange).
set -e
here=$(cd "$(dirname "$0")" && pwd)
jar=${ANDROID_JAR:-$(ls "${ANDROID_HOME:-$HOME/Android/Sdk}"/platforms/*/android.jar | sort -V | tail -1)}
[ -f "$jar" ] || { echo "no android.jar: set ANDROID_JAR"; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
javac -source 8 -target 8 -nowarn -bootclasspath "$jar" -d "$work" "$here/RetroWallpaper.java"
if command -v d8 > /dev/null; then
  d8 --release --min-api 24 --lib "$jar" --output "$work" $(find "$work" -name '*.class')
else
  dx=$(command -v dx || command -v dalvik-exchange)
  "$dx" --dex --min-sdk-version=24 --output="$work/classes.dex" "$work"
fi
cp "$work/classes.dex" "$here/classes.dex"
echo "classes.dex made"
