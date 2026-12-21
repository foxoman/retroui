#!/bin/sh
# A launcher's calls in the emulator (tests/android/launchercheck.nim, 0.99.40): each phase answered
# with adb -- an app installed, the check made the home app and Home pressed, the notification
# panel looked for, a notification posted, a work profile made --, then its results.txt fetched
# into DIR. What it changed put back. Fails when a check failed or no results came.
#
#   sh tests/android/launchercheck.sh [APK] [DIR] [ANOTHER.APK]
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
set -u
apk=${1:-build/launchercheck.apk}
dir=${2:-live/launcher}
other=${3:-build/javacheck.apk}
pkg=org.retro.launchercheck
mkdir -p "$dir"
a() { timeout 120 adb "$@" < /dev/null; }
a install -r -g "$apk"
a shell am force-stop $pkg
a shell input keyevent KEYCODE_WAKEUP > /dev/null 2>&1
a shell wm dismiss-keyguard > /dev/null 2>&1
a shell "run-as $pkg sh -c 'rm -f files/results.txt files/phase.txt files/ack-* files/nowork'" > /dev/null 2>&1
act=$(a shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg 2>/dev/null |
      tr -d '\r' | tail -1)
was=$(a shell cmd package resolve-activity --brief -c android.intent.category.HOME 2>/dev/null | tr -d '\r' | tail -1)
# (its data folder: an APK's dataDir is its files folder)
d=files
a shell am start -W -n "$act" > /dev/null 2>&1
sleep 3
phase() { a shell run-as $pkg cat "$d/phase.txt" 2>/dev/null | tr -d '\r'; }
ack() { a shell run-as $pkg touch "$d/ack-$1" > /dev/null 2>&1; }
user=""
done_=""
for i in $(seq 1 120); do
  p=$(phase)
  case " $done_ " in *" $p "*) sleep 1; continue ;; esac
  case "$p" in
    install)
      [ -f "$other" ] && a install -r "$other" > /dev/null 2>&1
      ack install ;;
    home)
      # (the check the home app, then Home with it in front)
      # (0.99.41: the home role too -- Android 10 and later give it so -- and said who has it, and
      # what is in front after Home: Android 15's and 16's emulators, "homePressed" failed)
      # (0.99.42: the action with the category -- "No activity found" without it --, the role's
      # holders, and the setup said done: a phone's Home key is not answered before it is)
      a shell cmd package set-home-activity "$act" > /dev/null 2>&1
      a shell cmd role add-role-holder --user 0 android.app.role.HOME $pkg > /dev/null 2>&1
      a shell settings put secure user_setup_complete 1 > /dev/null 2>&1
      a shell settings put global device_provisioned 1 > /dev/null 2>&1
      echo "INFO home: $(a shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME 2>/dev/null | tr -d '\r' | tail -1)" >> "$dir/script.txt"
      echo "INFO the home role: $(a shell cmd role get-role-holders --user 0 android.app.role.HOME 2>/dev/null | tr -d '\r')" >> "$dir/script.txt"
      a shell am start -W -n "$act" > /dev/null 2>&1
      sleep 2
      ack home
      sleep 1
      a shell input keyevent KEYCODE_HOME
      sleep 2
      a shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tr -d '\r' |
        sed 's/^ */INFO after Home: /' >> "$dir/script.txt" ;;
    homeintent)
      # (Home's own intent -- MAIN, HOME, a new task -- to the app in front: what the kit answers)
      ack homeintent
      sleep 1
      a shell am start -a android.intent.action.MAIN -c android.intent.category.HOME \
        -f 0x10000000 -n "$act" > /dev/null 2>&1 ;;
    shade)
      sleep 2
      focus=$(a shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tr -d '\r')
      case "$focus" in
        *NotificationShade*|*StatusBar*|*notification*) echo "PASS openNotifications: the panel came down ($focus)" ;;
        *) echo "FAIL openNotifications: the panel did not come down ($focus)" ;;
      esac >> "$dir/script.txt"
      a shell cmd statusbar collapse > /dev/null 2>&1
      ack shade ;;
    notified)
      # (0.99.41: in single quotes -- the device's shell read "$Watch" as a variable, and the
      # listener named was org.retro.RetroSessions, none: "notifiedPackages" failed everywhere)
      a shell cmd notification allow_listener "'$pkg/org.retro.RetroSessions\$Watch'" > /dev/null 2>&1
      sleep 2
      a shell cmd notification post -t "Launchercheck" launchercheck "a dot" > /dev/null 2>&1
      ack notified ;;
    work)
      user=$(a shell pm create-user --profileOf 0 --managed Work 2>/dev/null | tr -d '\r' | sed -n 's/.*id \([0-9]*\).*/\1/p')
      if [ -n "$user" ]; then
        a shell pm install-existing --user "$user" com.android.settings > /dev/null 2>&1
        a shell am start-user "$user" > /dev/null 2>&1
      else
        a shell run-as $pkg touch "$d/nowork" > /dev/null 2>&1
      fi
      ack work ;;
    done) break ;;
    *) sleep 1; continue ;;
  esac
  done_="$done_ $p"
  sleep 1
done
for i in $(seq 1 60); do
  [ "$(phase)" = done ] && break
  sleep 1
done
a shell run-as $pkg cat "$d/results.txt" > "$dir/results.txt" 2>/dev/null
[ -f "$dir/script.txt" ] && cat "$dir/script.txt" >> "$dir/results.txt"
# (put back: the home app it was, no work profile, the notification gone)
[ -n "$was" ] && a shell cmd package set-home-activity "$was" > /dev/null 2>&1
[ -n "$was" ] && a shell cmd role add-role-holder --user 0 android.app.role.HOME "${was%%/*}" > /dev/null 2>&1
[ -n "$user" ] && a shell pm remove-user "$user" > /dev/null 2>&1
a shell cmd notification cancel launchercheck > /dev/null 2>&1
a shell am force-stop $pkg
cat "$dir/results.txt"
[ "$(cat "$dir/results.txt" | wc -l)" -gt 0 ] || { echo "FAIL the launcher check gave no results"; exit 1; }
grep -q "packagesChanged\|homePressed" "$dir/results.txt" || { echo "FAIL the launcher check did not finish"; exit 1; }
! grep -q "^FAIL" "$dir/results.txt"
