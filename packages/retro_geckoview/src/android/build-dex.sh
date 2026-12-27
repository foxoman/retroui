#!/bin/sh
# Makes classes.dex in this folder: its .java built against GeckoView (from its Maven), made dex by
# d8 -- GeckoView itself is not in it: the app's APK takes it with
#   --maven-repo:https://maven.mozilla.org/maven2 --maven:org.mozilla.geckoview:geckoview:VERSION
# Run it once, and after a change to the Java or for a newer GeckoView (GECKOVIEW=VERSION; the
# newest release when not given).
#
# GECKOVIEW_AAR=FILE: that one, nothing fetched of GeckoView. Needs java and javac (11 or newer), curl,
# unzip, an android.jar (ANDROID_JAR, or the newest
# platform of the Android SDK in ANDROID_HOME) and d8 (D8, or the SDK's build-tools).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -e
here=$(cd "$(dirname "$0")" && pwd)
maven=https://maven.mozilla.org/maven2/org/mozilla/geckoview/geckoview
if [ -z "$GECKOVIEW" ] && [ -z "$GECKOVIEW_AAR" ]; then
  GECKOVIEW=$(curl -sfL --retry 6 "$maven/maven-metadata.xml" | sed -n 's:.*<release>\(.*\)</release>.*:\1:p')
fi
[ -n "$GECKOVIEW$GECKOVIEW_AAR" ] || { echo "cannot read GeckoView's newest release: set GECKOVIEW"; exit 1; }
jar=${ANDROID_JAR:-$(ls "${ANDROID_HOME:-$HOME/Android/Sdk}"/platforms/*/android.jar | sort -V | tail -1)}
[ -f "$jar" ] || { echo "no android.jar: set ANDROID_JAR"; exit 1; }
d8=${D8:-$(ls "${ANDROID_HOME:-$HOME/Android/Sdk}"/build-tools/*/d8 2>/dev/null | sort -V | tail -1)}
[ -x "$d8" ] || { echo "no d8: set D8"; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/stub/org/retro" "$work/stubc" "$work/classes" "$work/out"
if [ -n "$GECKOVIEW_AAR" ]; then cp "$GECKOVIEW_AAR" "$work/geckoview.aar"
else curl -sfL --retry 6 -o "$work/geckoview.aar" "$maven/$GECKOVIEW/geckoview-$GECKOVIEW.aar" ||
  { echo "cannot get GeckoView $GECKOVIEW"; exit 1; }
fi
unzip -q -o "$work/geckoview.aar" classes.jar -d "$work"
# (what GeckoView's classes name of androidx: read only)
google=https://dl.google.com/android/maven2/androidx
curl -sfL --retry 6 -o "$work/annotation.jar" "$google/annotation/annotation/1.5.0/annotation-1.5.0.jar"
curl -sfL --retry 6 -o "$work/core.aar" "$google/core/core/1.15.0/core-1.15.0.aar"
mkdir -p "$work/core"
unzip -q -o "$work/core.aar" classes.jar -d "$work/core"
# the kit's RetroGlue, compiled against only (every retro APK has it)
cat > "$work/stub/org/retro/RetroGlue.java" <<'JAVA'
package org.retro;
public final class RetroGlue {
  public static void post(String channel, String event, String data) {}
  public static void view(android.app.Activity a, String key, android.view.View v) {}
  public static void forget(android.app.Activity a, String key) {}
}
JAVA
javac -nowarn --release 8 -cp "$jar" -d "$work/stubc" "$work"/stub/org/retro/*.java 2>/dev/null ||
  javac -nowarn -source 8 -target 8 -bootclasspath "$jar" -d "$work/stubc" "$work"/stub/org/retro/*.java
javac -nowarn -source 8 -target 8 -Xlint:-options -encoding UTF-8 \
  -cp "$jar:$work/classes.jar:$work/stubc:$work/annotation.jar:$work/core/classes.jar" -d "$work/classes" "$here"/*.java
"$d8" --release --min-api 26 --lib "$jar" --classpath "$work/classes.jar" --classpath "$work/stubc" \
  --output "$work/out" $(find "$work/classes" -name '*.class')
cp "$work/out/classes.dex" "$here/classes.dex"
echo "wrote $here/classes.dex ($(($(wc -c < "$here/classes.dex") / 1024)) KB, against GeckoView ${GECKOVIEW:-of $GECKOVIEW_AAR})"
