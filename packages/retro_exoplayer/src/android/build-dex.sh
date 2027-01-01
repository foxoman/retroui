#!/bin/sh
# Makes classes.dex in this folder: ExoGlue.java with Media3's ExoPlayer (its HLS and DASH too)
# and the FFmpeg extension's Java (ffmpeg/: Media3's own, used where the app brings
# libffmpegJNI.so), shrunk by R8 to what it uses -- what `retroapk` puts in the APK of an app
# that imports retro_exoplayer. Run it after a change to the Java or for a newer Media3
# (MEDIA3=1.11.1), and keep the dex it makes beside it (the package's users build no Java).
#
# THIN=1 (0.3) makes ../android-shared/classes.dex instead: ExoGlue and the FFmpeg extension
# alone, Media3 and Guava left out -- for an app that brings Media3 itself (retroapk --maven), one
# copy of it in the APK (the package's Nim takes that folder with -d:exoplayerShared; README).
#
# Needs java and javac (11 or newer), curl, unzip and an android.jar (ANDROID_JAR, or the newest
# platform of the Android SDK in ANDROID_HOME). Media3 and R8 come from Google's Maven, Guava
# from Maven Central -- GUAVA_JAR, a guava jar of your own (with failureaccess in it or beside it
# as FAILUREACCESS_JAR), for a computer that cannot reach it.
set -e
here=$(cd "$(dirname "$0")" && pwd)
MEDIA3=${MEDIA3:-1.11.1}
R8=${R8:-9.5.34}
GUAVA=${GUAVA:-33.3.1-android}
google=https://dl.google.com/android/maven2
central=https://repo1.maven.org/maven2
jar=${ANDROID_JAR:-$(ls "${ANDROID_HOME:-$HOME/Android/Sdk}"/platforms/*/android.jar | sort -V | tail -1)}
[ -f "$jar" ] || { echo "no android.jar: set ANDROID_JAR"; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/jars" "$work/rules" "$work/stub/org/retro" "$work/stubc" "$work/classes" "$work/out"

# Media3's parts ExoPlayer needs (their AARs' classes and their R8 rules), and AndroidX's
# ExifInterface they use
aar() {  # group artifact version
  path=$(echo "$1" | tr . /)/$2/$3/$2-$3.aar
  curl -sfL --retry 6 -o "$work/$2.aar" "$google/$path" || { echo "cannot get $2 $3"; exit 1; }
  unzip -q -o "$work/$2.aar" classes.jar -d "$work/$2" && mv "$work/$2/classes.jar" "$work/jars/$2.jar"
  unzip -q -o "$work/$2.aar" proguard.txt -d "$work/$2" 2>/dev/null &&
    mv "$work/$2/proguard.txt" "$work/rules/$2.pro" || true
}
for a in common container datasource decoder extractor database exoplayer exoplayer-hls exoplayer-dash; do
  aar androidx.media3 "media3-$a" "$MEDIA3"
done
aar androidx.exifinterface exifinterface 1.3.6
# (androidx.annotation's, compiled against only: the FFmpeg extension's @Nullable)
curl -sfL --retry 6 -o "$work/annotation.jar" "$google/androidx/annotation/annotation/1.5.0/annotation-1.5.0.jar" ||
  { echo "cannot get androidx.annotation"; exit 1; }
if [ -n "$GUAVA_JAR" ]; then
  cp "$GUAVA_JAR" "$work/jars/guava.jar"
  [ -n "$FAILUREACCESS_JAR" ] && cp "$FAILUREACCESS_JAR" "$work/jars/failureaccess.jar"
else
  curl -sfL --retry 6 -o "$work/jars/guava.jar" "$central/com/google/guava/guava/$GUAVA/guava-$GUAVA.jar"
  curl -sfL --retry 6 -o "$work/jars/failureaccess.jar" "$central/com/google/guava/failureaccess/1.0.2/failureaccess-1.0.2.jar"
fi
if [ -n "$R8_JAR" ]; then cp "$R8_JAR" "$work/r8.jar"
else curl -sfL --retry 6 -o "$work/r8.jar" "$google/com/android/tools/r8/$R8/r8-$R8.jar"; fi

# the kit's RetroGlue, RetroMedia and RetroPlayback, compiled against only (every retro APK has them)
cat > "$work/stub/org/retro/RetroGlue.java" <<'JAVA'
package org.retro;
public final class RetroGlue {
  public static void post(String channel, String event, String data) {}
  public static void view(android.app.Activity a, String key, android.view.View v) {}
  public static void forget(android.app.Activity a, String key) {}
}
JAVA
cat > "$work/stub/org/retro/RetroMedia.java" <<'JAVA'
package org.retro;
public class RetroMedia {
  public static android.view.Surface surface(String key) { return null; }
  public static void onSurface(String key, Runnable r) {}
  public static void surfaceSize(String key, int w, int h) {}
}
JAVA
cat > "$work/stub/org/retro/RetroPlayback.java" <<'JAVA'
package org.retro;
public class RetroPlayback {
  public static void hold(android.app.Activity a, String who, boolean on) {}
}
JAVA
javac -nowarn --release 8 -cp "$jar" -d "$work/stubc" "$work"/stub/org/retro/*.java 2>/dev/null ||
  javac -nowarn -source 8 -target 8 -bootclasspath "$jar" -d "$work/stubc" "$work"/stub/org/retro/*.java
(cd "$work/stubc" && jar cf "$work/retroglue.jar" .)
cp=$(ls "$work"/jars/*.jar | tr '\n' ':')
# (android.jar on the class path, not as the boot one: the JDK's own java.lang.invoke for the
# FFmpeg extension's lambdas, which R8 turns into classes)
javac -nowarn -source 8 -target 8 -Xlint:-options -cp "$jar:$cp$work/retroglue.jar:$work/annotation.jar" \
  -d "$work/classes" "$here"/*.java $(find "$here/ffmpeg" -name '*.java')
(cd "$work/classes" && jar cf "$work/exoglue.jar" .)

# R8: only what ExoGlue reaches, its classes moved under org.retro.exoplayer.lib (another
# package's copy of Guava or Media3 in the same APK cannot clash with this one's)
cat > "$work/rules/exoglue.pro" <<'PRO'
-keep class org.retro.exoplayer.ExoGlue { public static java.lang.String call(android.app.Activity, java.lang.String, java.lang.String[]); }
# (the FFmpeg extension: found by its name by Media3's renderers, its native methods by the JNI)
-keep class androidx.media3.decoder.ffmpeg.** { *; }
# (libffmpegJNI.so registers the decoder's native methods by their signatures, which name this
# class: renamed -- -repackageclasses below --, JNI_OnLoad fails, the library does not load and a
# film in AC-3, E-AC-3 or DTS is silent)
-keep class androidx.media3.decoder.SimpleDecoderOutputBuffer { *; }
-keep class androidx.media3.decoder.DecoderOutputBuffer { *; }
-keep class androidx.media3.decoder.DecoderInputBuffer { *; }
-keepclasseswithmembernames class * { native <methods>; }
-repackageclasses org.retro.exoplayer.lib
-allowaccessmodification
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**
-dontwarn org.jspecify.**
-dontwarn com.google.errorprone.**
-dontwarn com.google.j2objc.**
-dontwarn kotlin.**
-dontwarn androidx.annotation.**
-dontwarn java.lang.reflect.AnnotatedType
-dontwarn sun.misc.**
PRO
pg=""
for r in "$work"/rules/*.pro; do pg="$pg --pg-conf $r"; done
if [ "${THIN:-0}" = 1 ]; then
  # (Media3 and Guava as the app's: read, not put in -- their names kept, the app's copy used)
  libs=""
  for j in "$work"/jars/*.jar; do libs="$libs --lib $j"; done
  java -cp "$work/r8.jar" com.android.tools.r8.R8 --release --min-api 24 --map-diagnostics info none --lib "$jar" \
    --lib "$work/retroglue.jar" --lib "$work/annotation.jar" $libs $pg --output "$work/out" "$work/exoglue.jar"
  dest="$here/../android-shared"
  mkdir -p "$dest"
  cp "$here/manifest.txt" "$dest/manifest.txt"
else
  java -cp "$work/r8.jar" com.android.tools.r8.R8 --release --min-api 24 --map-diagnostics info none --lib "$jar" \
    --lib "$work/retroglue.jar" --lib "$work/annotation.jar" $pg --output "$work/out" "$work/exoglue.jar" "$work"/jars/*.jar
  dest="$here"
fi
[ -f "$work/out/classes2.dex" ] && { echo "more than one dex: retroapk takes one per package"; exit 1; }
mkdir -p "$dest"
cp "$work/out/classes.dex" "$dest/classes.dex"
echo "wrote $dest/classes.dex ($(($(wc -c < "$dest/classes.dex") / 1024)) KB, Media3 $MEDIA3)"
