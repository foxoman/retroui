#!/bin/sh
# The checks' small screen reader (Reader.java) as build/reader.dex. Needs javac, an android.jar (ANDROID_JAR, or the newest
# platform of the Android SDK in ANDROID_HOME) and d8 (D8, or the SDK's build-tools).
#
#   sh tests/android/reader/build.sh [OUT.dex]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -e
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-build/reader.dex}
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}
jar=${ANDROID_JAR:-$(ls "$sdk"/platforms/*/android.jar | sort -V | tail -1)}
d8=${D8:-$(ls "$sdk"/build-tools/*/d8 | sort -V | tail -1)}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
javac -source 8 -target 8 -nowarn -Xlint:-options -cp "$jar" -d "$work" "$here/Reader.java"
"$d8" --min-api 24 --lib "$jar" --output "$work" $(find "$work" -name '*.class')
mkdir -p "$(dirname "$out")"
cp "$work/classes.dex" "$out"
echo "wrote $out"
