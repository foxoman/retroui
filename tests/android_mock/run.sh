#!/bin/sh
# Runs the Android driver on a fake Android on a Linux computer. Android's
# headers come from the sysroot retroapk carries (tools/android), or from
# an NDK: NDK_INCLUDE=.../sysroot/usr/include
set -e
here=$(cd "$(dirname "$0")" && pwd)
work=${TMPDIR:-/tmp}/retro-android-mock
mkdir -p "$work/include"
if [ -n "$NDK_INCLUDE" ]; then
  inc=$NDK_INCLUDE
else
  mkdir -p "$work/sysroot"
  tar xzf "$here/../../tools/android/sysroot.tar.gz" -C "$work/sysroot" usr/include
  inc=$work/sysroot/usr/include
fi
cp -r "$inc/android" "$work/include/"
cp "$inc/jni.h" "$work/include/"
cat > "$work/include/mockdefs.h" <<'EOF'
#define __INTRODUCED_IN(x)
#define __INTRODUCED_IN_32(x)
#define __INTRODUCED_IN_64(x)
#define __DEPRECATED_IN(x, ...)
#define __REMOVED_IN(x, ...)
#define __ANDROID_API__ 34
#define __ANDROID_API_FUTURE__ 10000
#define __ANDROID_MIN_SDK_VERSION__ 24
#define __BIONIC_AVAILABILITY_GUARD(x) 1
#define __attribute_pure__
EOF
# (the driver links libandroid and liblog: empty ones here, the fake
# Android has their functions)
mkdir -p "$work/stubs"
ar rc "$work/stubs/libandroid.a"
ar rc "$work/stubs/liblog.a"
build() {    # the program, its nimcache's name, its own flags
  nim c --hints:off --cc:clang --noMain -d:retroAndroidMock --passL:"-L$work/stubs" \
    --path:"$here/../../src" --nimcache:"$work/$2" \
    --passC:"-D_GNU_SOURCE -include $work/include/mockdefs.h -I$work/include" \
    $3 -o:"$work/$1" "$here/$1.nim"
}
build app cache ""
# (the fake Android's process ends as Android's does, with _exit(0) in the
# last activity's end: passed only when it said so)
rm -rf "$work/cache-home"
export XDG_CACHE_HOME="$work/cache-home"
RETRO_GPU=0 "$work/app" 2>&1 | tee "$work/out.txt"
grep -q "android mock tests passed" "$work/out.txt"
grep -q "the rates are the screen's" "$work/out.txt"
grep -q "the assets are read" "$work/out.txt"
# (0.99.51) a view laid under the picture: remembered, and the next run's window see-through from its first image
if find "$XDG_CACHE_HOME" -name views-under | grep -q .; then echo "FAIL: no view was laid, and one is remembered"; exit 1; fi
MOCK_VIEW=1 RETRO_GPU=0 "$work/app" > "$work/view.txt" 2>&1
grep -q "android mock tests passed" "$work/view.txt"
left=$(find "$XDG_CACHE_HOME" -name views-under -exec cat {} +)
[ "$left" = 5 ] || { echo "FAIL: the view is not remembered for five runs ($left)"; exit 1; }
MOCK_SEE_THROUGH=1 RETRO_GPU=0 "$work/app" > "$work/seen.txt" 2>&1 || { grep FAIL "$work/seen.txt"; exit 1; }
grep "see-through from its first image" "$work/seen.txt"
left=$(find "$XDG_CACHE_HOME" -name views-under -exec cat {} +)
case $left in 3 | 4) echo "ok  : a run without one: one fewer to go" ;; *) echo "FAIL: $left runs to go"; exit 1 ;; esac
# (0.99.50) an app that is a keyboard: the service in place of the activity
build ime cache-ime "-d:retroIme"
RETRO_GPU=0 "$work/ime" 2>&1 | tee "$work/ime.txt"
grep -q "android mock tests passed" "$work/ime.txt"
