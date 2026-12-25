#!/bin/sh
# (0.99.50) The Java of an Android app's keyboards run on a made-up Android (fake/) on any computer with a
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
javac -encoding UTF-8 -nowarn -d "$work/out" $(find "$here/fake" -name '*.java') "$here/Check.java" "$here/CheckIme.java" \
  "$here/../../tools/android/RetroInput.java" "$work/src/RetroIme.java"
java -cp "$work/out" org.retro.Check
java -cp "$work/out" org.retro.CheckIme
