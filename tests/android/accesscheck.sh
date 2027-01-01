#!/bin/sh
# What a screen reader is told of controls that change (tests/android/accesscheck.nim, 0.99.61, from Naqra), heard in the
# emulator by tests/android/reader: "On" and "Off" as the button's value, the slider's own, no control but the text
# box said to be written in, each letter typed and taken back, the caret's place. results.txt and reader.txt go to DIR.
#
#   sh tests/android/accesscheck.sh [APK] [DIR]        (build/reader.dex: tests/android/reader/build.sh)
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apk=${1:-build/accesscheck.apk}
dir=${2:-live/access}
pkg=org.retro.accesscheck
mkdir -p "$dir"
: > "$dir/results.txt"
a() { timeout "${LIMIT:-120}" "${ADB:-adb}" "$@" < /dev/null; }
say() { echo "$1" | tee -a "$dir/results.txt"; }
check() { if [ "$1" = yes ]; then say "PASS $2"; else say "FAIL $2${3:+ ($3)}"; fi; }
. "$(dirname "$0")/reader/reader.sh"

[ -f build/reader.dex ] || { say "FAIL no build/reader.dex: tests/android/reader/build.sh makes it"; exit 1; }
say "INFO Android $(a shell getprop ro.build.version.release | tr -d '\r'), API $(a shell getprop ro.build.version.sdk | tr -d '\r')"
a shell am force-stop $pkg > /dev/null 2>&1
[ "$apk" = - ] || a install -r -g "$apk" | tail -1
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)
a shell am start -W -n "$act" > /dev/null 2>&1
sleep "${START:-5}"
reader_on "$dir" "${SECONDS_:-240}"
check "$(heard '^READING')" "a reader reads"
check "$(heard '^STATE Sound = Off')" "a button's value, changed: said as what it holds"
check "$(heard '^STATE Sound = On')" "... and back"
check "$(heard '^STATE .* = [0-9]+')" "a slider's too"
a shell input text a > /dev/null 2>&1
check "$(heard '^TYPED \+\[a\] -\[\] at 0 ')" "a letter typed: that letter"
a shell input text b > /dev/null 2>&1
check "$(heard '^TYPED \+\[b\] -\[\] at 1 ')" "... the next one, at its place"
check "$(heard '^CARET 2 2 of 2')" "... and the caret behind it"
a shell input keyevent KEYCODE_DEL > /dev/null 2>&1
check "$(heard '^TYPED \+\[\] -\[b\] at 1 ')" "one taken back: which"
a shell input keyevent KEYCODE_DPAD_LEFT > /dev/null 2>&1
check "$(heard '^CARET 0 0 of 1')" "the caret moved: where to"
other=$(grep '^TYPED' "$reader_txt" | grep -v 'EditText$' | head -1)
check "$([ -z "$other" ] && echo yes)" "nothing but the text box is said to be written in" "$other"
reader_off
a shell am force-stop $pkg > /dev/null 2>&1
! grep -q '^FAIL' "$dir/results.txt"
