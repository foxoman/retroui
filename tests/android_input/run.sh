#!/bin/sh
# (0.99.50) The Java of an Android app's keyboards -- and of a foldable's fold, 0.99.56 -- run on a made-up Android (fake/) on any computer with a
# JDK: RetroInput.java, what a keyboard sees of a box's text; RetroIme.java, an app that is a keyboard.
set -e
here=$(cd "$(dirname "$0")" && pwd)
if ! command -v javac >/dev/null || ! command -v java >/dev/null; then
  echo "no JDK: skipped"
  exit 0
fi
work=${TMPDIR:-/tmp}/retro-android-input
rm -rf "$work/src"
mkdir -p "$work/src" "$work/out"
# (RetroIme's natives are the program's library: written down by Natives.java here)
sed -E 's/^  static native void ([A-Za-z]+)\((.*)\);.*/  static void \1(\2) { Natives.say("\1", ARGS(\2)); }/' \
    "$here/../../tools/android/RetroIme.java" |
  awk '{ while (match($0, /ARGS\([^)]*\)/)) { a = substr($0, RSTART + 5, RLENGTH - 6); n = split(a, p, /, */); r = "";
         for (i = 1; i <= n; i++) { split(p[i], w, " "); r = r (i > 1 ? ", " : "") w[2] }
         $0 = substr($0, 1, RSTART - 1) r substr($0, RSTART + RLENGTH) } gsub(/", \);/, "\");"); print }' > "$work/src/RetroIme.java"
sed -i.bak 's/", )/")/' "$work/src/RetroIme.java"
javac -encoding UTF-8 -nowarn -d "$work/out" $(find "$here/fake" -name '*.java') "$here/Check.java" "$here/CheckIme.java" "$here/CheckFold.java" "$here/CheckNative.java" \
  "$here/../../tools/android/RetroInput.java" "$here/../../tools/android/RetroFold.java" "$here/../../tools/android/RetroNative.java" "$work/src/RetroIme.java"
java -cp "$work/out" org.retro.Check
java -cp "$work/out" org.retro.CheckIme
java -cp "$work/out" org.retro.CheckFold          # (0.99.56: a foldable)
java -cp "$work/out" org.retro.CheckNative        # (0.99.56: a method found once)
# (0.99.51) RetroDevice.java names much of Android: built against the SDK's android.jar where there is one
# ($ANDROID_JAR, or the newest of $ANDROID_HOME), run with the made-up Intent before the jar's
jar=${ANDROID_JAR:-$(ls "${ANDROID_HOME:-/usr/lib/android-sdk}"/platforms/*/android.jar 2>/dev/null | sort -V | tail -1)}
if [ -n "$jar" ] && [ -f "$jar" ]; then
  tools=$here/../../tools/android
  rm -rf "$work/sdk"
  mkdir -p "$work/sdk/stubs" "$work/sdk/link"
  javac -source 8 -target 8 -nowarn -bootclasspath "$jar" -d "$work/sdk/stubs" $(find "$tools/stubs" -name '*.java') 2>/dev/null
  javac -source 8 -target 8 -nowarn -bootclasspath "$jar" -classpath "$work/sdk/stubs" -d "$work/sdk" "$tools"/*.java 2>/dev/null
  javac -nowarn -classpath "$work/out:$work/sdk" -d "$work/sdk/link" "$here/CheckLink.java"
  java -cp "$work/sdk/link:$work/out:$work/sdk:$work/sdk/stubs:$jar" org.retro.CheckLink
  # (0.99.61: what a screen reader is told was typed)
  mkdir -p "$work/sdk/access"
  javac -encoding UTF-8 -nowarn -classpath "$work/sdk:$work/sdk/stubs:$jar" -d "$work/sdk/access" "$here/CheckAccess.java"
  java -cp "$work/sdk/access:$work/sdk:$work/sdk/stubs:$jar" org.retro.CheckAccess
else echo "no android.jar: a link's check skipped"; fi
