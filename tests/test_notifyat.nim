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

import retroui, retroui/[notifyat, offframe]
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
proc keptText(): string =
  for k, f in walkDir(home, relative = false):
    for k2, f2 in walkDir(f):
      if f2.endsWith("notify-at.txt"): return readFile(f2)
check offFrameWait(), "(0.99.14) written off the frame: done"
let kept = keptText()
check "later\t" in kept and "Later still" in kept and "daily\t" in kept, "kept in the app's folder for its next run"

# (a Monday at 06:30 on the clock, to its Wednesday: two days on, at 06:30)
let monday = dateTime(2026, mDec, 7, 6, 30, 0, zone = local())
let wed = fromUnix(nextDay(monday.toTime.toUnix, 1 shl ord(dWed))).local
check wed.weekday == dWed and wed.monthday == 9 and wed.hour == 6 and wed.minute == 30,
      "the next of its days, at its hour (" & $wed & ")"

cancelNotifyAt("later")
cancelNotifyAt("daily")
check notifyAtTags().len == 0, "taken away"

# (0.99.14) many set and taken in one frame: the file written once, at the frame's end -- each
# wrote it before (Dial: 8 taken, 3 set at a save, 30-50 ms)
run(1)
check offFrameWait() and "later" notin keptText(), "the ones taken away gone from the file"
for i in 0 ..< 8: notifyAt(now + (i + 1).hours, "Alarm " & $i, "", tag = "alarm-" & $i)
for i in 0 ..< 3: cancelNotifyAt("alarm-" & $i)
discard offFrameWait()
check "alarm-" notin keptText(), "not written in the middle of the frame"
run(1)
check offFrameWait(), "written at its end, off the frame"
let after = keptText()
check "alarm-3\t" in after and "alarm-7\t" in after and "alarm-0\t" notin after and
      notifyAtTags().len == 5, "all of the frame's changes in it (" & $notifyAtTags() & ")"
for i in 3 ..< 8: cancelNotifyAt("alarm-" & $i)
run(1)
discard offFrameWait()

# (0.99.15) a tag not set: free -- nothing written, nothing asked of the system
proc keptPath(): string =
  for k, f in walkDir(home, relative = false):
    for k2, f2 in walkDir(f):
      if f2.endsWith("notify-at.txt"): return f2
let before = getLastModificationTime(keptPath())
for i in 0 ..< 8: cancelNotifyAt("never-set-" & $i)
check offFramePending() == 0, "cancelling eight tags never set asks nothing of the system"
run(1)
discard offFrameWait()
check getLastModificationTime(keptPath()) == before, "...and writes nothing"
removeDir(home)
echo "notifyat: ", passed, " ok"
