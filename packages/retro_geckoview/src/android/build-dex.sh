#!/bin/sh
# Makes classes.dex in this folder: RetroGecko.java built against GeckoView (from its Maven), made
# dex by d8 -- GeckoView itself is not in it: the app's APK takes it with
#   --maven-repo:https://maven.mozilla.org/maven2 --maven:org.mozilla.geckoview:geckoview:VERSION
# Run it once, and after a change to the Java or for a newer GeckoView (GECKOVIEW=VERSION; the
# newest release when not given).
#
# Needs java and javac (11 or newer), curl, unzip, an android.jar (ANDROID_JAR, or the newest
# platform of the Android SDK in ANDROID_HOME) and d8 (D8, or the SDK's build-tools).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -e
here=$(cd "$(dirname "$0")" && pwd)
maven=https://maven.mozilla.org/maven2/org/mozilla/geckoview/geckoview
if [ -z "$GECKOVIEW" ]; then
  GECKOVIEW=$(curl -sfL "$maven/maven-metadata.xml" | sed -n 's:.*<release>\(.*\)</release>.*:\1:p')
fi
[ -n "$GECKOVIEW" ] || { echo "cannot read GeckoView's newest release: set GECKOVIEW"; exit 1; }
jar=${ANDROID_JAR:-$(ls "${ANDROID_HOME:-$HOME/Android/Sdk}"/platforms/*/android.jar | sort -V | tail -1)}
[ -f "$jar" ] || { echo "no android.jar: set ANDROID_JAR"; exit 1; }
d8=${D8:-$(ls "${ANDROID_HOME:-$HOME/Android/Sdk}"/build-tools/*/d8 2>/dev/null | sort -V | tail -1)}
[ -x "$d8" ] || { echo "no d8: set D8"; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/stub/org/retro" "$work/stubc" "$work/classes" "$work/out"
curl -sfL -o "$work/geckoview.aar" "$maven/$GECKOVIEW/geckoview-$GECKOVIEW.aar" ||
  { echo "cannot get GeckoView $GECKOVIEW"; exit 1; }
unzip -q -o "$work/geckoview.aar" classes.jar -d "$work"
# (androidx.annotation's: GeckoView's @NonNull and @Nullable, read only)
curl -sfL -o "$work/annotation.jar" \
  "https://dl.google.com/android/maven2/androidx/annotation/annotation/1.5.0/annotation-1.5.0.jar"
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
javac -nowarn -source 8 -target 8 -Xlint:-options \
  -cp "$jar:$work/classes.jar:$work/stubc:$work/annotation.jar" -d "$work/classes" "$here"/RetroGecko.java
"$d8" --release --min-api 26 --lib "$jar" --classpath "$work/classes.jar" --classpath "$work/stubc" \
  --output "$work/out" $(find "$work/classes" -name '*.class')
cp "$work/out/classes.dex" "$here/classes.dex"
echo "wrote $here/classes.dex ($(($(wc -c < "$here/classes.dex") / 1024)) KB, against GeckoView $GECKOVIEW)"
