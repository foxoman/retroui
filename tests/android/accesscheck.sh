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
# (an emulator just started says "System UI isn't responding" over the app: it read well, and no letter reached it)
a shell settings put global hide_error_dialogs 1 > /dev/null 2>&1
calm
a shell am start -W -n "$act" > /dev/null 2>&1
for k in $(seq 1 30); do
  a shell dumpsys window windows 2>/dev/null | grep mCurrentFocus | grep -q $pkg && break
  calm
  sleep 1
done
sleep "${START:-5}"
reader_on "$dir" "${SECONDS_:-420}"
check "$(heard '^READING')" "a reader reads"
check "$(heard '^STATE Sound = Off')" "a button's value, changed: said as what it holds"
check "$(heard '^STATE Sound = On')" "... and back"
check "$(heard '^STATE .* = [0-9]+')" "a slider's too"
# (0.99.62: what TalkBack says of it is the event's own text, when it has one: the value, not the name)
check "$(heard '^STATE Sound = On .*says \[On\]')" "... and said, not its name again"
press_named Greyed
check "$(heard '^PRESSED Greyed: false')" "a greyed button: not pressed, and said so"
press_named Other
check "$(heard '^PRESSED Other: true')" "another button pressed after it"
check "$(heard 'WINDOW app.*Pressed 1 ')" "... and it does what it does"
check "$(heard '^CLICKED Other')" "... its click heard"
press_named Ticked
check "$(heard '^CLICKED Ticked, checked')" "a tick: \"checked\""
press_named Ticked
check "$(heard '^CLICKED Ticked, not checked')" "... and \"not checked\""
press_named Sound
check "$(heard 'WINDOW app.*Pressed 2 ')" "a control of the app's own pressed by its name"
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
if grep -q '^FAIL' "$dir/results.txt"; then      # (the files are not always at hand: in the log)
  a shell dumpsys window windows 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" | head -2 | sed 's/^ */INFO /'
  a shell dumpsys input_method 2>/dev/null | grep -E "mCurMethodId|mInputShown|mServedView|mFullscreenMode" | head -6 | sed 's/^ */INFO /'
  tail -25 "$reader_txt" | cut -c1-200 | sed 's/^/INFO heard: /'
  a logcat -d 2>/dev/null | grep -iE "FATAL|AndroidRuntime|InputDispatcher.*(drop|not)|$pkg.*(died|crash|ANR)" | tail -8 | cut -c1-220 | sed 's/^/INFO /'
fi
reader_off
a shell am force-stop $pkg > /dev/null 2>&1
! grep -q '^FAIL' "$dir/results.txt"
