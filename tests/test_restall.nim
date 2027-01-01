## What the kit does each frame without being asked, set going and left to rest (0.99.60): notifications planned ahead,
## a service on the bus listened to, an icon in the tray, what plays now, a work done, values that follow each other, a
## service, the device held, a chart, a picture, one copy at a time, memory and power watched. Nothing of it allocates
## while nothing happens -- each hook counted by itself, so the one that does is named. (From GitHub's own run at half past
## six in the morning: an alarm had rung in Dial, and every notification it had planned was copied each frame.)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times]
import retroui
import retroui/[notifyat, tray, mediasession, jobs, signals, service, device, charts, media, picture, sysmon, anyapi,
                memwatch, powerwatch, extras, timezones, speedlog, motion, floating, notify, downloads]
import retroui/core {.all.}
import harness

when not defined(nimAllocStats):
  {.error: "build with -d:nimAllocStats".}

template made(work: untyped): int =
  ## (what `work` allocated)
  let before = getAllocStats()
  work
  let since = getAllocStats() - before
  parseInt(($since).split(':')[1].split(',')[0].strip)

let home = getTempDir() / "retro-restall-" & $getCurrentProcessId()
createDir(home)
putEnv("HOME", home)
putEnv("XDG_CONFIG_HOME", home)
putEnv("XDG_DATA_HOME", home)
putEnv("XDG_CACHE_HOME", home)
fakeDriver()
startApp("Rest", W, H)

# each set going, as an app would
let at = getTime() + initDuration(hours = 5)
for (tag, days) in [("first", {dMon}), ("second", {dTue .. dFri}), ("third", {low(WeekDay) .. high(WeekDay)})]:
  notifyAt(at, "Planned: " & tag, "The words of " & tag, "tag-" & tag, days)
let count = signal(1)
let double = computed(proc (): int = count.value * 2)
var seen = 0
discard effect(proc () = seen = double.value)
let work = job(proc (): int = 42)
setNowPlaying(NowPlaying(title: "A song " & $1, artist: "Someone", playing: false))
discard startService("Rest", "Nothing to do")
discard singleInstance("retro-restall-test")
discard startMotion()
discard busListen("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus.NameOwnerChanged",
                  proc (a: JsonNode) = discard)
let photo = newBitmap(64, 64, 0xFF336699'u32)
let shotAt = home / "a.png"
savePng(photo, shotAt)
var line = "some words"
let sales = [series("One", @[1.0, 3.0, 2.0])]
view = proc () =
  label "At rest"
  edit(line)
  chart("Sales", chLine, ["a", "b", "c"], sales, height = 90)
  picture(shotAt, w = 40, h = 40)
  discard trayIcon(shotAt, "Rest", ["Open", "Quit"])
  if work.done and work.value == 42: label "Done"
for i in 0 ..< 60:
  run(1)
  sleep 4
count.value = 3
run(4)
doAssert seen == 6

# the frame whole, then -- where it allocates -- each hook by itself
proc frames(n: int): int =
  # (a tenth of a second between them: what looks at the clock has its turn)
  for i in 0 ..< n:
    harness.ticks += 97
    result += made(run(1))
discard frames(40)
var whole = 0
for _ in 1 .. 4:                            # (a one-off -- a minute turned over, a busy machine's second -- is not in each)
  whole = frames(40)
  if whole == 0: break
if whole > 0:
  echo "test_restall: ", whole, " allocations in 40 frames at rest"
  for (what, hooks) in [("as a frame begins", beginFrameHooks), ("as it ends", endFrameHooks)]:
    for k, h in hooks:
      var n = 0
      for i in 0 ..< 40:
        harness.ticks += 97
        run(1)
        n += made(h())
      if n > 0: echo "  hook ", k, " ", what, " (", frameHookName(h), "): ", n
  quit 1
endNowPlaying()
stopService()
for tag in ["first", "second", "third"]: cancelNotifyAt("tag-" & tag)
removeDir(home)
echo "test_restall: ", beginFrameHooks.len + endFrameHooks.len, " hooks at rest, nothing allocated"
