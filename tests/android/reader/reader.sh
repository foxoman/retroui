# The small screen reader (Reader.java) for a check's script, which has `a` for adb (0.99.58):
#
#   . tests/android/reader/reader.sh
#   reader_on DIR SECONDS [keys]    it reads, what it hears in DIR/reader.txt; fails without build/reader.dex (keys: there is
#                             a keyboard to be told of)
#   finger X Y 1|0            the screen's own finger, down or moved, then lifted: what a reader explores with
#   heard '^SAY a '           yes once it is in reader.txt (WAIT seconds)
#   press_named NAME          the reader presses it, as a double tap does (PRESSED NAME: true in reader.txt)
#   calm                      the dialog of a slow emulator taken off the app (uses the script's `say`)
#   reader_off
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
reader_menu=com.android.systemui.accessibility.accessibilitymenu
reader_on() {
  [ -f build/reader.dex ] || return 1
  reader_txt=$1/reader.txt
  a push build/reader.dex /data/local/tmp/reader.dex > /dev/null 2>&1
  # (one left by a run that was stopped: Android has room for one, and it goes by 9 alone)
  a shell "pkill -9 -x app_process" > /dev/null 2>&1
  # (Android 14 and later let a finger explore only while a service of an app is bound; they carry one, a menu)
  a shell pm list packages 2>/dev/null | grep -q "$reader_menu" && {
    a shell settings put secure enabled_accessibility_services $reader_menu/.AccessibilityMenuService
    a shell settings put secure accessibility_enabled 1; }
  timeout $(($2 + 90)) "${ADB:-adb}" shell "CLASSPATH=/data/local/tmp/reader.dex app_process / org.retro.check.Reader $2 ${3:-}" \
    < /dev/null 2>&1 | sed -u 's/\r$//' > "$reader_txt" &      # (-u: each line as it is heard)
}
reader_off() {
  a shell pkill -9 -x app_process > /dev/null 2>&1          # (it does not hear a plain one)
  a shell settings delete secure enabled_accessibility_services > /dev/null 2>&1
  a shell settings put secure accessibility_enabled 0
}
heard() {
  for k in $(seq 1 "${WAIT:-40}"); do
    grep -qE "$1" "$reader_txt" && { echo yes; return; }
    sleep 1
  done
  echo no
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
press_named() {        # a control by its name, pressed by the reader (0.99.62)
  a shell "echo '$1' > /data/local/tmp/reader-press" > /dev/null 2>&1
  heard "^PRESSED $1:" > /dev/null
}
finger() { a emu event mouse "$1" "$2" 0 "$3" > /dev/null 2>&1; sleep "${STEP:-0.35}"; }
