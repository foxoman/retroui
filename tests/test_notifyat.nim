## A notification at a time (0.99.9, retroui/notifyat), as it is kept where the system has no
## alarm of its own for it (all but Android): one whose time came posted and gone, one set again
## at its tag taking the other's place, one that repeats set for its next day, kept in the app's
## folder for its next run, taken away.

import std/[os, times, strutils]
let home = getTempDir() / "retro-notifyat"
removeDir(home)
createDir(home)
putEnv("XDG_DATA_HOME", home)
putEnv("APPDATA", home)
putEnv("HOME", home)

import retroui, retroui/notifyat
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
view = proc () = discard
setTestMode(true)                 # (0.99.11: the system's own schedule left alone -- the app posts them)
startApp("notifyat", W, H)
run(2)

let now = getTime()
notifyAt(now - 1.seconds, "Tea", "It has steeped.", tag = "tea")
notifyAt(now + 1.hours, "Later", "...", tag = "later")
notifyAt(now + 2.hours, "Later still", "...", tag = "later")
check notifyAtTags() == @["tea", "later"], "set: one at each tag (" & $notifyAtTags() & ")"
run(2)
check notifyAtTags() == @["later"], "its time came: posted, gone"
notifyAt(now - 1.seconds, "Stretch", "", tag = "daily", repeatDays = {dMon .. dSun})
run(2)
check "daily" in notifyAtTags(), "one that repeats: set again for its next day"
var kept = ""
for k, f in walkDir(home, relative = false):
  for k2, f2 in walkDir(f):
    if f2.endsWith("notify-at.txt"): kept = readFile(f2)
check "later\t" in kept and "Later still" in kept and "daily\t" in kept, "kept in the app's folder for its next run"

# (a Monday at 06:30 on the clock, to its Wednesday: two days on, at 06:30)
let monday = dateTime(2026, mDec, 7, 6, 30, 0, zone = local())
let wed = fromUnix(nextDay(monday.toTime.toUnix, 1 shl ord(dWed))).local
check wed.weekday == dWed and wed.monthday == 9 and wed.hour == 6 and wed.minute == 30,
      "the next of its days, at its hour (" & $wed & ")"

cancelNotifyAt("later")
cancelNotifyAt("daily")
check notifyAtTags().len == 0, "taken away"
removeDir(home)
echo "notifyat: ", passed, " ok"
