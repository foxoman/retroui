#!/bin/sh
# A keyboard app in the emulator (tests/android/keyscheck.nim, 0.99.58, from Naqra): installed, turned on and chosen;
# its page's field opened, its keys found by their colors on the screen and pressed, what was written read back from
# the field and by the keyboard; the screen turned and typed on again; a screen reader's finger over the keys, each said,
# the one it is lifted from typed (tests/android/reader); last the phone locked with a password of those
# keys, started again and unlocked by typing it. Each step's screen and results.txt go to DIR. Fails when a check
# failed.
#
#   sh tests/android/keyscheck.sh [APK] [DIR]       (build/colorcount: tests/android/colorcount.nim)
#   STEPS="type turn read lock" ...                 those alone (read, and lock on Android 16: build/reader.dex,
#                                                   tests/android/reader/build.sh)
#
# Needs `adb root` (an emulator's image, not the Play Store's) to read the keyboard's notes while the phone is locked;
# without it the lock's outcome alone is looked at.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apk=${1:-build/keyscheck.apk}
dir=${2:-live/keys}
pkg=org.retro.keyscheck
ime=$pkg/org.retro.RetroIme
steps=${STEPS:-type turn read lock}
mkdir -p "$dir"
: > "$dir/results.txt"
a() { timeout "${LIMIT:-120}" "${ADB:-adb}" "$@" < /dev/null; }
say() { echo "$1" | tee -a "$dir/results.txt"; }
check() { if [ "$1" = yes ]; then say "PASS $2"; else say "FAIL $2${3:+ ($3)}"; fi; }

# (the folder both runs of the app read, before the phone is unlocked too)
notes=/data/user_de/0/$pkg/files/ime
root=no
a root > /dev/null 2>&1
sleep 2
a wait-for-device
[ "$(a shell id -u 2>/dev/null | tr -d '\r')" = 0 ] && root=yes
note() {
  if [ $root = yes ]; then a shell cat "$notes/$1" 2>/dev/null | tr -d '\r'
  else a shell run-as $pkg cat "$notes/$1" 2>/dev/null | tr -d '\r'; fi
}

shot() { a exec-out screencap -p > "$dir/$1.png" 2>/dev/null; }
# (where a key is: its color's middle; nothing when it is not seen)
where() {
  case $2 in a) c=E6283C ;; b) c=28A046 ;; Delete) c=F09614 ;; Enter) c=3C50DC ;; esac
  set -- $(build/colorcount "$dir/$1.png" $c 12 at 2>/dev/null) x
  [ "$1" != x ] && [ "$1" -ge 2000 ] && echo "$2 $3"
}
# ("System UI isn't responding", a slow emulator's over everything: its Wait pressed)
calm() {
  a shell dumpsys window windows 2>/dev/null | grep "mCurrentFocus" | grep -q "Not Responding" || return 0
  a shell uiautomator dump /data/local/tmp/window.xml > /dev/null 2>&1
  at=$(a shell cat /data/local/tmp/window.xml 2>/dev/null | tr '>' '\n' | grep 'aerr_wait' |
       sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]".*/\1 \2 \3 \4/p' | head -1)
  set -- $at
  [ $# -eq 4 ] && { say "INFO the emulator is slow: its Wait pressed"; a shell input tap $((($1 + $3) / 2)) $((($2 + $4) / 2)); }
}
# (the four keys on the screen, looked for until they are and stand still -- a screen that turns moves them last: NAME of
# the picture)
seen() {
  was=
  for k in $(seq 1 "${WAIT:-40}"); do
    shot "$1"
    at="$(where "$1" a)/$(where "$1" b)/$(where "$1" Delete)/$(where "$1" Enter)"
    case /$at/ in
      *//*) [ $((k % 4)) = 3 ] && calm >&2 ;;
      *) [ "$at" = "$was" ] && { echo yes; return; } ;;
    esac
    was=$at
    sleep "${STILL:-2}"
  done
  echo no
}
# (the keys not seen: what Android says of it, in the log -- the pictures are not always at hand)
why() {
  a shell dumpsys window windows 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" | head -2 | sed 's/^ */INFO /'
  a shell dumpsys input_method 2>/dev/null | grep -E "mCurMethodId|mInputShown|mShowRequested|mServedView|mCurClient=|mInputStarted|mIsInputViewShown|mWindowVisible" |
    head -12 | sed 's/^ */INFO /'
  a logcat -d 2>/dev/null | grep -iE "FATAL|AndroidRuntime|InputMethodManager.*(ignor|not)|$pkg.*(died|crash|ANR)" | tail -12 | cut -c1-220 | sed 's/^/INFO /'
}
press() {     # (a picture, keys)
  p=$1; shift
  for k in "$@"; do
    at=$(where "$p" "$k")
    [ -n "$at" ] && a shell input tap $at
    sleep "${REST:-1}"
  done
}
# (what a note says once it says it, or after a while what it says instead)
until_() {
  for k in $(seq 1 "${WAIT:-40}"); do
    now=$(note "$1")
    case $now in *"$2"*) echo yes; return ;; esac
    sleep 1
  done
  echo no
}
. "$(dirname "$0")/reader/reader.sh"
open_() {
  act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null | tr -d '\r' | tail -1)
  a shell am start -W -n "$act" > /dev/null 2>&1
}

say "INFO Android $(a shell getprop ro.build.version.release | tr -d '\r'), API $(a shell getprop ro.build.version.sdk | tr -d '\r')"
a shell am force-stop $pkg > /dev/null 2>&1
[ "$apk" = - ] || a install -r -g "$apk" | tail -1       # (-: the one there)
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
a shell settings put system accelerometer_rotation 0
a shell settings put system user_rotation 0
a shell settings put secure show_ime_with_hard_keyboard 1       # (an emulator has one)
a shell ime enable $ime > /dev/null 2>&1
a shell ime set $ime > /dev/null 2>&1
a logcat -c > /dev/null 2>&1
[ "${LOCKED:-0}" = 1 ] || { calm; open_; }

for s in $steps; do
  case $s in
    type)
      check "$(until_ page.txt state=isChosen)" "the keyboard is turned on and chosen" "$(note page.txt)"
      up=$(seen type)
      check "$up" "a field opened: the keys are seen"
      [ "$up" = yes ] || why
      press type a b a
      check "$(until_ page.txt 'field=aba ')" "a, b, a typed: they are in the field" "$(note page.txt)"
      check "$(until_ keys.txt 'before=aba ')" "... and the keyboard reads them back" "$(note keys.txt)"
      press type Delete
      check "$(until_ page.txt 'field=ab ')" "Delete takes one back" "$(note page.txt)" ;;
    turn)
      a shell settings put system user_rotation 1
      sleep 3
      check "$(seen turned)" "the screen turned: the keys are seen"
      was=$(note page.txt | sed -n 's/^field=\([^ ]*\) .*/\1/p')
      press turned b
      check "$(until_ page.txt "field=${was}b ")" "... and type" "$(note page.txt)"
      a shell settings put system user_rotation 0
      sleep 3
      check "$(seen back)" "... turned back: seen again" ;;
    read)
      # (the keys up first: a keyboard that comes as a reader starts is missing in Android 8's list of windows, its own too)
      up=$(seen read)
      reader_on "$dir" "${READ:-120}" keys || { say "SKIP a screen reader: no build/reader.dex"; continue; }
      check "$(WAIT=90 heard '^WINDOW keyboard.*a \(key\).*b \(key\).*Delete \(key\)')" \
        "a screen reader is told of the keys, as keys" "$(grep '^WINDOW keyboard' "$dir/reader.txt" | tail -1)"
      check "$up$([ "$(seen read)" = yes ] || echo " then no")" "... and they are seen"
      was=$(note page.txt | sed -n 's/^field=\([^ ]*\) .*/\1/p')
      set -- $(where read a) $(where read b)
      if [ $# -eq 4 ]; then
        finger "$1" "$2" 1; finger $(($1 + 15)) "$2" 1; finger $(($1 + 40)) "$2" 1
        finger "$3" "$4" 1; finger $(($3 + 10)) "$4" 1; sleep 1; finger $(($3 + 10)) "$4" 0
      fi
      check "$(until_ page.txt "field=${was}b ")" "a finger over a, then lifted from b: b alone is typed" "$(note page.txt)"
      check "$(WAIT=5 heard '^SAY a ' | grep -q yes && WAIT=5 heard '^SAY b ')" "... each said as the finger comes over it" "$(grep '^SAY' "$dir/reader.txt" | tr '\n' ' ')"
      reader_off ;;
    lock)
      # (LOCKED=1: it is at its lock screen, the password set, from a run before)
      # (0.99.59: Android 8's data is encrypted whole, and a password would be asked for before the system starts, the
      # data folder empty until then: no keyboard but the system's own there, and no lock screen after it)
      a shell settings put global require_password_to_decrypt 0 > /dev/null 2>&1
      [ "${LOCKED:-0}" = 1 ] || { a shell locksettings set-password abab > /dev/null 2>&1; LIMIT=20 a reboot; sleep 15; }
      up=no
      for k in $(seq 1 "${BOOT:-60}"); do
        [ "$(LIMIT=10 a shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && { up=yes; break; }
        sleep 5
      done
      check $up "the phone started again, locked with a password"
      a root > /dev/null 2>&1
      sleep 8
      a wait-for-device
      a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
      sleep 2
      a shell wm dismiss-keyguard > /dev/null 2>&1
      [ "$(WAIT=10 seen locked)" = yes ] || { a shell input keyevent KEYCODE_MENU > /dev/null 2>&1; a shell input swipe 600 700 600 100 300; }
      if [ "$(WAIT=$((${WAIT:-40} / 2)) seen locked)" = yes ]; then
        say "PASS its lock screen: the keys are seen"
        press locked a b a b
      else
        # (Android 16 keeps the picture of a password being typed to itself, all black: the reader says where the keys are)
        reader_on "$dir" 60 keys
        check "$(WAIT=90 heard '^KEY Delete ')" "its lock screen: the keys are there" "$(note keys.txt)"
        for k in a b; do eval "at_$k=\$(sed -n 's/^KEY $k //p' '$dir/reader.txt' | tail -1)"; done
        reader_off
        for at in "$at_a" "$at_b" "$at_a" "$at_b"; do a shell input tap $at; sleep "${REST:-1}"; done
      fi
      say "INFO the keyboard and the password: $(note keys.txt)"
      a shell input keyevent KEYCODE_ENTER > /dev/null 2>&1
      sleep 4
      un=no
      for k in $(seq 1 15); do
        a shell dumpsys window policy 2>/dev/null | tr -d '\r' > "$dir/policy.txt"
        # (one that says nothing of a lock is no answer)
        grep -qE "mShowingLockscreen=true|showing=true|mIsShowing=true" "$dir/policy.txt" ||
          { grep -qiE "keyguard" "$dir/policy.txt" && { un=yes; break; }; }
        sleep 1
      done
      check $un "the password typed on it: the phone is unlocked"
      a shell locksettings clear --old abab > /dev/null 2>&1
      open_
      check "$(until_ keys.txt unlocked=true)" "... and the keyboard knows it" "$(note keys.txt)" ;;
  esac
done
shot end
a logcat -d > "$dir/logcat.txt" 2>/dev/null
! grep -q "^FAIL" "$dir/results.txt"
