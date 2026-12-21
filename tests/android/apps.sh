#!/bin/sh
# Every app's APK on a running emulator or phone (adb), as people use them:
# installed and opened without its permissions (nothing allowed yet), then
# with them all; turned both ways, put away and brought back; driven by its
# controls' names (RETRO_DRIVE given with its start, build/tour through adb
# forward: every tab, every menu, the keyboard alone); a link shared with
# it, for an app in the share sheet (running, then stopped); then the monkey --
# random taps, swipes and keys, the same ones each time (a fixed seed) --
# for a while. A crash anywhere, the Java side's or the native code's, fails
# it. The screens and the logs go to live/apps/.
#
#   sh tests/android/apps.sh build/apps/list.txt
#
# list.txt: one "PACKAGE FILE.apk" a line (the APKs built by the workflow).
set -u
list=${1:-build/apps/list.txt}
out=live/apps
mkdir -p "$out"
failed=0
# (a log big enough for an app's whole run: the emulator's own is a few
# hundred kilobytes, gone in a minute)
adb logcat -G 16M < /dev/null > /dev/null 2>&1
# (every adb here reads from /dev/null: adb shell reads its input, and would
# eat the rest of the list -- only the first app was tried)
alive() { [ -n "$(adb shell pidof "$1" < /dev/null 2>/dev/null | tr -d '\r')" ]; }
# (0.99.40: adb's logcat waits for a device that is gone -- the emulator ended under Retro Atelier
# and the job waited 90 minutes, cancelled: each read of the log has a time limit)
logcat() { timeout 60 adb logcat "$@" < /dev/null 2>/dev/null; }
# (0.99.40: Android 11's emulator by OpenGL ES, as the device check and the audit: its host's
# Vulkan ended the whole emulator now and then)
gl=""
emu=$(adb shell getprop ro.boot.qemu < /dev/null 2>/dev/null | tr -d '\r')
[ "$emu" = 1 ] || emu=$(adb shell getprop ro.kernel.qemu < /dev/null 2>/dev/null | tr -d '\r')
sdk=$(adb shell getprop ro.build.version.sdk < /dev/null 2>/dev/null | tr -d '\r')
if [ "$emu" = 1 ] && [ "${sdk:-99}" -le 30 ]; then
  gl="--es RETRO_GPU_API gl"
  echo "apps: Android $sdk's emulator: by OpenGL ES, not Vulkan"
fi
crashed() {
  # (the app's own crash lines in the log: Java's, or a native signal)
  grep -A2 "FATAL EXCEPTION" "$2" | grep -q "Process: $1" ||
    grep -q "Fatal signal.*($1)\|>>> $1 <<<" "$2"
}
addr2line=$(ls "${ANDROID_NDK_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}/ndk}"/*/toolchains/llvm/prebuilt/*/bin/llvm-addr2line \
            "${ANDROID_NDK_HOME:-/nonexistent}"/toolchains/llvm/prebuilt/*/bin/llvm-addr2line 2>/dev/null | tail -1)
named() {
  # named APK LOG: the native crash's frames in the app's library, named
  # (the emulator's APKs are built --debuggable: not stripped)
  [ -n "$addr2line" ] || return 0
  lib=$(mktemp -d)
  unzip -q -o "$1" 'lib/*/libmain.so' -d "$lib" 2>/dev/null || { rm -rf "$lib"; return 0; }
  so=$(ls "$lib"/lib/*/libmain.so 2>/dev/null | head -1)
  grep -E "#[0-9]+ pc [0-9a-f]+ .*libmain.so" "$2" | grep -v Monkey | head -24 |
    while read -r line; do
      pc=$(echo "$line" | sed -n 's/.* pc \([0-9a-f]*\) .*/\1/p')
      fn=$("$addr2line" -f -C -e "$so" "0x$pc" 2>/dev/null | head -1)
      echo "  $(echo "$line" | sed -n 's/.*\(#[0-9]*\) pc.*/\1/p') 0x$pc $fn"
    done
  rm -rf "$lib"
}
start() {
  # (by its launcher activity, waited for -- not the monkey, whose one event
  # stops the emulator's own system UI now and then; then up to 30 s for a
  # big app's library to load on an emulator without a GPU)
  adb shell am force-stop "$1" < /dev/null
  act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$1" \
        < /dev/null 2>/dev/null | tr -d '\r' | tail -1)
  case $act in
    */*) adb shell am start -W -n "$act" $gl < /dev/null > /dev/null 2>&1 ;;
    *) adb shell monkey -p "$1" -c android.intent.category.LAUNCHER 1 < /dev/null > /dev/null 2>&1 ;;
  esac
  for i in 1 2 3 4 5 6; do
    sleep 5
    alive "$1" && break
  done
  sleep 3
}
why() {
  # (what the system knows of how the app's process ended, said at once:
  # the log rotates on an emulator in a minute or two)
  echo "--- $1: $2"
  adb shell dumpsys activity exit-info "$1" < /dev/null 2>/dev/null | tr -d '\r' |
    grep -E "ApplicationExitInfo|reason=|status=|importance=|description=|timestamp=" | head -24
  logcat -d -b crash | tail -60
  logcat -d -b events |
    grep -E "am_proc_died|am_crash|am_kill|wm_finish_activity|wm_destroy_activity|wm_relaunch|am_proc_start" |
    grep "$1" | tail -20
  logcat -d | grep -E " uirelays *:|$1|AndroidRuntime|DEBUG *:|libc *:" |
    grep -v "monkey\|InputDispatcher\|ImeTracker\|InputMethod" | tail -40
  echo "---"
}
online() {
  # (the emulator drops off adb now and then -- "device offline" -- for a
  # moment: it is waited for, up to a minute, before the next app)
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    [ "$(adb get-state < /dev/null 2>/dev/null | tr -d '\r')" = device ] && return 0
    adb reconnect offline < /dev/null > /dev/null 2>&1
    sleep 5
  done
  return 1
}
back() {
  # (brought back from the background as its icon does: not stopped first)
  act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$1" \
        < /dev/null 2>/dev/null | tr -d '\r' | tail -1)
  adb shell am start -n "$act" $gl < /dev/null > /dev/null 2>&1
  sleep 4
}
appNo=0
while read -r pkg apk; do
  [ -z "$pkg" ] && continue
  appNo=$((appNo + 1))
  name=$(basename "$apk" .apk)
  echo "== $name ($pkg)"
  if ! online; then
    echo "FAIL the emulator stopped answering: $name and the apps after it not run"
    failed=$((failed + 1)); break
  fi
  adb uninstall "$pkg" < /dev/null >/dev/null 2>&1
  if ! adb install -r "$apk" < /dev/null >/dev/null; then
    # (once more, the emulator back first)
    online
    if ! adb install -r "$apk" < /dev/null >/dev/null; then
      echo "FAIL $name: it did not install ($(adb get-state < /dev/null 2>&1 | tr -d '\r'))"
      failed=$((failed + 1)); continue
    fi
  fi
  logcat -c
  logcat -b crash -c
  bad=""
  # 1. opened with nothing allowed yet
  start "$pkg"
  adb exec-out screencap -p < /dev/null > "$out/$name-1-first.png" 2>/dev/null
  alive "$pkg" || { bad="it closed when opened without its permissions"; why "$pkg" "$bad"; }
  # 2. every permission it asks for allowed (and all files' access)
  for p in $(adb shell dumpsys package "$pkg" < /dev/null | tr -d '\r' |
             sed -n '/requested permissions:/,/install permissions:/p' |
             grep -o 'android.permission.[A-Z_]*'); do
    adb shell pm grant "$pkg" "$p" < /dev/null >/dev/null 2>&1
  done
  adb shell appops set --uid "$pkg" MANAGE_EXTERNAL_STORAGE allow < /dev/null >/dev/null 2>&1
  start "$pkg"
  adb exec-out screencap -p < /dev/null > "$out/$name-2-allowed.png" 2>/dev/null
  [ -z "$bad" ] && ! alive "$pkg" && { bad="it closed when opened with its permissions"; why "$pkg" "$bad"; }
  # 3. turned both ways (a phone held upright turns an app that wants
  # landscape as it starts), then put away and brought back
  adb shell settings put system accelerometer_rotation 0 < /dev/null
  for r in 1 0 3 0; do
    adb shell settings put system user_rotation $r < /dev/null
    sleep 2
  done
  adb exec-out screencap -p < /dev/null > "$out/$name-3-turned.png" 2>/dev/null
  [ -z "$bad" ] && ! alive "$pkg" && { bad="it closed when the screen was turned"; why "$pkg" "$bad"; }
  adb shell input keyevent KEYCODE_HOME < /dev/null
  sleep 3
  back "$pkg"
  adb exec-out screencap -p < /dev/null > "$out/$name-4-back.png" 2>/dev/null
  [ -z "$bad" ] && ! alive "$pkg" && { bad="it closed when put away and brought back"; why "$pkg" "$bad"; }
  # 4b. driven by its controls' names (RETRO_DRIVE, given with the start;
  # the port reached through adb): every tab, every menu, the keyboard alone;
  # as a finger finds it (too small, only under a mouse, the long press's
  # menus) and the on-screen keyboard (it comes for a box tapped, the box
  # above it, it goes with the focus)
  if [ -z "$bad" ] && [ -x build/tour ]; then
    # (a port of its own: an app before it that lives on -- frozen in the background by Android,
    # holding its port -- would take the connection and never answer)
    port=$((7000 + appNo))
    adb shell am force-stop "$pkg" < /dev/null
    act=$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$pkg" \
          < /dev/null 2>/dev/null | tr -d '\r' | tail -1)
    adb shell am start -W -n "$act" $gl --es RETRO_DRIVE $port < /dev/null > /dev/null 2>&1
    adb forward tcp:$port tcp:$port < /dev/null > /dev/null 2>&1
    sleep 5
    build/tour --port $port --name "$name" --touch --keyboard < /dev/null > "$out/$name-tour.txt" 2>&1
    tour=$?
    cat "$out/$name-tour.txt"
    adb forward --remove tcp:$port < /dev/null > /dev/null 2>&1
    [ $tour -ne 0 ] && bad="its driven tour failed (see above)"
    [ -z "$bad" ] && ! alive "$pkg" && { bad="it closed while driven"; why "$pkg" "$bad"; }
  fi
  # 4b'. (0.99.42) Retro Navigator: an address typed as a person types it -- the Location box
  # tapped, the system's keys, Enter -- and the page's title in the window (a tablet kept the
  # welcome page: the address had gone after "about:welcome")
  if [ -z "$bad" ] && [ "$pkg" = org.retro.navigator ] && [ -x build/address ]; then
    port=$((7100 + appNo))
    adb shell am force-stop "$pkg" < /dev/null
    adb shell am start -W -n "$act" $gl --es RETRO_DRIVE $port < /dev/null > /dev/null 2>&1
    adb forward tcp:$port tcp:$port < /dev/null > /dev/null 2>&1
    sleep 5
    build/address --port $port < /dev/null > "$out/$name-address.txt" 2>&1
    address=$?
    cat "$out/$name-address.txt"
    adb exec-out screencap -p < /dev/null > "$out/$name-4b-address.png" 2>/dev/null
    adb forward --remove tcp:$port < /dev/null > /dev/null 2>&1
    [ $address -ne 0 ] && bad="an address typed did not open its page (see above)"
  fi
  # 4c. something shared with it from another app (an app in the share
  # sheet: retroapk --share-target): a link sent while it runs, then with
  # it stopped (it starts with the link)
  # (only an app that takes text: one that takes pictures only is left out)
  if [ -z "$bad" ] && adb shell cmd package query-activities --brief -a android.intent.action.SEND \
       -t text/plain < /dev/null 2>/dev/null | tr -d '\r' | grep -q "^$pkg/"; then
    link="https://podcasts.files.bbci.co.uk/p02nq0gn.rss"
    adb shell am start -W -a android.intent.action.SEND -t text/plain \
      --es android.intent.extra.TEXT "$link" $gl "$pkg" < /dev/null > /dev/null 2>&1
    sleep 4
    adb exec-out screencap -p < /dev/null > "$out/$name-4c-shared.png" 2>/dev/null
    alive "$pkg" || { bad="it closed when a link was shared with it"; why "$pkg" "$bad"; }
    if [ -z "$bad" ]; then
      adb shell am force-stop "$pkg" < /dev/null
      adb shell am start -W -a android.intent.action.SEND -t text/plain \
        --es android.intent.extra.TEXT "$link" $gl "$pkg" < /dev/null > /dev/null 2>&1
      for i in 1 2 3 4 5 6; do sleep 5; alive "$pkg" && break; done
      sleep 3
      adb exec-out screencap -p < /dev/null > "$out/$name-4d-shared-cold.png" 2>/dev/null
      alive "$pkg" || { bad="it did not start with a link shared with it"; why "$pkg" "$bad"; }
    fi
  fi
  # 5. the monkey: 600 events, the same each time
  adb shell monkey -p "$pkg" -s 4242 --throttle 120 --pct-syskeys 0 --pct-appswitch 0 \
    --pct-anyevent 0 -v 600 < /dev/null > "$out/$name-monkey.txt" 2>&1
  adb exec-out screencap -p < /dev/null > "$out/$name-5-monkey.png" 2>/dev/null
  # (the app's own: the emulator's system UI stops now and then by itself)
  if [ -z "$bad" ] && grep -q "// CRASH: $pkg\|// NATIVE CRASH: $pkg\|// NOT RESPONDING: $pkg" "$out/$name-monkey.txt"; then
    bad="it stopped under the monkey ($(grep -m1 "// CRASH: $pkg\|// NATIVE CRASH: $pkg\|// NOT RESPONDING: $pkg" "$out/$name-monkey.txt"))"
  fi
  logcat -d > "$out/$name-logcat.txt"
  [ -z "$bad" ] && crashed "$pkg" "$out/$name-logcat.txt" && bad="a crash in its log"
  # (what the app wrote down itself: the kit's fault log)
  adb shell run-as "$pkg" cat files/faults.log < /dev/null > "$out/$name-faults.txt" 2>/dev/null
  if [ -n "$bad" ]; then
    echo "FAIL $name: $bad"
    # (the app's own crash, else what the system said of its process)
    if crashed "$pkg" "$out/$name-logcat.txt"; then
      grep -E -A 25 "FATAL EXCEPTION|Fatal signal|backtrace:" "$out/$name-logcat.txt" |
        grep -v "com.android.systemui" | head -60
      echo "the frames in the app's library, named:"
      named "$apk" "$out/$name-logcat.txt"
      # (what led there: the app's own lines, its activity's starts)
      echo "the app's own lines and its activity's starts:"
      grep -E " uirelays *:|START u0.*$pkg|Displayed $pkg|Relaunch|$pkg.*(died|has died)" \
        "$out/$name-logcat.txt" | grep -v "monkey" | tail -30
    else
      grep -E "$pkg|ActivityManager|libc|DEBUG|linker|dlopen|UnsatisfiedLink|RetroActivity" \
        "$out/$name-logcat.txt" | grep -v "monkey" | tail -60
    fi
    [ -s "$out/$name-faults.txt" ] && head -40 "$out/$name-faults.txt"
    failed=$((failed + 1))
  else
    echo "ok   $name"
  fi
  adb shell am force-stop "$pkg" < /dev/null > /dev/null 2>&1
  adb uninstall "$pkg" < /dev/null >/dev/null 2>&1
  # (what the app may have opened over itself and left -- the system's file picker its File >
  # Open showed, a share sheet -- closed, and back home: else the next app starts behind it,
  # paused, drawing no frame, and its driver never answers)
  for other in com.android.documentsui com.google.android.documentsui com.android.intentresolver; do
    adb shell am force-stop "$other" < /dev/null > /dev/null 2>&1
  done
  adb shell input keyevent KEYCODE_HOME < /dev/null > /dev/null 2>&1
done < "$list"
echo "apps on Android: $failed failed"
exit $failed
