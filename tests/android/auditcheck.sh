#!/bin/sh
# The Android audit's check in the emulator (tests/android/auditcheck.nim, 0.99.34): each phase
# answered with adb as a person would -- a WebView's field tapped and typed into, Back, Android's
# font size made larger, a cutout put on and the phone turned, a mouse's click in a text field, a finer screen, a swipe from a slider, Back at the first page --,
# then its results.txt fetched into DIR. What it changed on the device put back. Fails when a check
# failed, the app stopped, or no results came.
#
#   sh tests/android/auditcheck.sh [APK] [DIR]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
set -u
apk=${1:-build/auditcheck.apk}
dir=${2:-live/audit}
pkg=org.retro.auditcheck
mkdir -p "$dir"
a() { adb "$@" < /dev/null; }
a install -r "$apk"
a shell am force-stop $pkg
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
a shell "run-as $pkg sh -c 'rm -f files/results.txt files/phase.txt files/ack-* files/nocutout files/webready files/swipe.txt files/across.txt files/homeready files/leftapp files/dialogshut'" > /dev/null 2>&1
a shell settings put system font_scale 1.0 > /dev/null 2>&1
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null |
      tr -d '\r' | tail -1)
a logcat -c > /dev/null 2>&1
# (0.99.36: Android 11's emulator by OpenGL ES, as the device check -- its host's Vulkan ended the
# whole emulator here: "bad color buffer handle", then nothing for 20 minutes)
emu=$(a shell getprop ro.boot.qemu 2>/dev/null | tr -d '\r')
[ "$emu" = 1 ] || emu=$(a shell getprop ro.kernel.qemu 2>/dev/null | tr -d '\r')
sdk=$(a shell getprop ro.build.version.sdk 2>/dev/null | tr -d '\r')
if [ "$emu" = 1 ] && [ "${sdk:-99}" -le 30 ]; then
  echo "auditcheck: Android $sdk's emulator: by OpenGL ES, not Vulkan"
  a shell am start -W -n "$act" --es RETRO_GPU_API gl > /dev/null 2>&1
else
  a shell am start -W -n "$act" > /dev/null 2>&1
fi
phase() { a shell run-as $pkg cat files/phase.txt 2>/dev/null | tr -d '\r'; }
ack() { a shell run-as $pkg touch "files/ack-$1" > /dev/null 2>&1; }
xy() { a shell run-as $pkg cat "files/$1.txt" 2>/dev/null | tr -d '\r'; }
finished() { a shell run-as $pkg ls files/results.txt > /dev/null 2>&1; }
done_=""
turned=0
for i in $(seq 1 240); do
  finished && break
  p=$(phase)
  case " $done_ " in *" $p "*) sleep 1; continue ;; esac
  case "$p" in
    webview)
      # (0.99.37: the page said loaded -- files/webready --, then the field tapped and typed into once
      # the keyboard is up: Android 11's and 15's emulators took the letters before the field had the
      # keys, "the letters typed did not reach the page")
      for w in $(seq 1 ${AUDIT_WAIT:-30}); do a shell run-as $pkg ls files/webready > /dev/null 2>&1 && break; sleep 1; done
      sleep ${AUDIT_REST:-0}
      set -- $(xy webview)
      if [ $# -eq 2 ]; then
        # (0.99.38: tapped again until the keyboard is up, three times at most -- Android 15's
        # emulator took the first tap before the page's field was there -- and said which)
        shown=no
        for t in 1 2 3; do
          a shell input tap "$1" "$2"
          for w in 1 2 3 4 5 6; do
            if a shell dumpsys input_method 2>/dev/null | grep -q "mInputShown=true"; then shown=yes; break; fi
            sleep 1
          done
          [ $shown = yes ] && break
        done
        echo "INFO the WebView's field tapped $t time(s), the keyboard up: $shown"
        if [ $shown = no ]; then
          # (0.99.39: where the keys went -- Android 15's emulator, three releases running, "the
          # letters typed did not reach the page" with the keyboard never up: for the next look)
          a shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp|mFocusedWindow" | head -3 |
            sed 's/^ */INFO focus: /'
          a shell dumpsys input_method 2>/dev/null | grep -E "mServedView|mCurFocusedWindow|mInputShown|mImeWindowVis|mCurTokenDisplayId" |
            head -6 | sed 's/^ */INFO input method: /'
        fi
        sleep 1
        a shell input text abc
        sleep 1
      fi
      ack webview ;;
    back)
      sleep 1
      # (0.99.35: the keyboard the page's field brought up closed first -- Back closes it, as a
      # person's first Back would, and never reached the app: "the dialog is still open")
      if a shell dumpsys input_method 2>/dev/null | grep -q "mInputShown=true"; then
        a shell input keyevent KEYCODE_BACK
        # (0.99.56: five seconds for the app to say that it was the one -- one was too few for Android 16's emulator
        # on a busy runner, and the second Back ended the app all the same)
        for w in 1 2 3 4 5; do
          sleep 1
          a shell run-as $pkg ls files/dialogshut > /dev/null 2>&1 && break
        done
      fi
      # (0.99.55: unless that one reached the app -- the page's field gone, its keyboard on its way out and
      # still said to be there: Android 16's emulator, and the second Back ended the app, no results)
      if a shell run-as $pkg ls files/dialogshut > /dev/null 2>&1; then
        echo "INFO the first Back closed the dialog, the keyboard already leaving"
      else a shell input keyevent KEYCODE_BACK; fi
      ack back ;;
    text)
      a shell settings put system font_scale 1.3
      sleep 3
      ack text ;;
    sideways)
      a shell cmd overlay enable com.android.internal.display.cutout.emulation.corner > /dev/null 2>&1 ||
        a shell run-as $pkg touch files/nocutout > /dev/null 2>&1
      a shell settings put system accelerometer_rotation 0
      a shell settings put system user_rotation 1
      turned=1
      sleep 4
      ack sideways ;;
    mouse)
      a shell settings put system user_rotation 0
      sleep 3
      set -- $(xy mouse)
      [ $# -eq 2 ] && a shell input mouse tap "$1" "$2"
      sleep 1
      ack mouse ;;
    full)
      # (the hole gone, and the status bar as high as without one, before it is measured)
      a shell cmd overlay disable com.android.internal.display.cutout.emulation.corner > /dev/null 2>&1
      sleep $((4 + ${AUDIT_REST:-0}))
      ack full
      for w in 1 2 3 4 5 6 7 8; do
        a exec-out screencap -p > "$dir/full.png" 2>/dev/null
        [ "$(phase)" = full ] || break
      done ;;
    finer)
      d=$(a shell wm density | tr -d '\r' | sed -n 's/.*: *\([0-9]*\)$/\1/p' | tail -1)
      a shell wm density $((${d:-160} * 3 / 2))
      sleep 4
      ack finer ;;
    swipe)
      a shell wm density reset
      sleep 5                                 # (then the slider's place is said)
      for w in $(seq 1 20); do [ -n "$(xy swipe)" ] && break; sleep 1; done
      set -- $(xy swipe)
      [ $# -eq 2 ] && a shell input swipe "$1" "$2" "$1" $(($2 - $2 * 2 / 3)) 500
      sleep 1
      ack swipe ;;
    across)
      set -- $(xy across)
      [ $# -eq 2 ] && a shell input swipe "$1" "$2" $(($1 + $1 / 2)) "$2" 500
      sleep 1
      ack across ;;
    home)
      # (0.99.54: Back at the first page is Android's -- the app behind the home screen, its process the same)
      for w in $(seq 1 20); do a shell run-as $pkg ls files/homeready > /dev/null 2>&1 && break; sleep 1; done
      sleep 1
      was=$(a shell pidof $pkg | tr -d '\r')
      a shell input keyevent KEYCODE_BACK
      sleep 3
      top=$(a shell dumpsys activity activities 2>/dev/null | grep -m1 -E "topResumedActivity|mResumedActivity|ResumedActivity" | tr -d '\r')
      now=$(a shell pidof $pkg | tr -d '\r')
      echo "INFO in front after Back: $top; the app's process $was, then $now"
      if [ -n "$now" ] && [ "$was" = "$now" ]; then
        # (in the background, as an app opened from the home screen is left)
        case "$top" in *"$pkg"*) ;; *) a shell run-as $pkg touch files/leftapp ;; esac
        a shell am start -n "$act" > /dev/null 2>&1
        sleep 2
      fi
      ack home ;;
    *) sleep 1; continue ;;
  esac
  done_="$done_ $p"
done
a shell settings put system font_scale 1.0 > /dev/null 2>&1
a shell wm density reset > /dev/null 2>&1
if [ $turned -eq 1 ]; then
  a shell settings put system user_rotation 0 > /dev/null 2>&1
  a shell cmd overlay disable com.android.internal.display.cutout.emulation.corner > /dev/null 2>&1
fi
a exec-out screencap -p > "$dir/end.png" 2>/dev/null
a exec-out run-as $pkg cat files/results.txt > "$dir/results.txt" 2>/dev/null
a logcat -d 2>/dev/null | grep -E "FATAL EXCEPTION|AndroidRuntime|$pkg|retro *:|uirelays" | tail -80 > "$dir/logcat.txt"
a shell am force-stop $pkg
# (0.99.53: "no such file" is what Android 11's `cat` answers on the same line: that was taken for a pass)
if ! grep -q '^PASS' "$dir/results.txt"; then
  echo "FAIL no results from the audit check (phase $(phase))"
  # (0.99.56: what the app and Android said last, in the job's log too)
  tail -40 "$dir/logcat.txt"
  exit 1
fi
cat "$dir/results.txt"
! grep -q '^FAIL' "$dir/results.txt"
