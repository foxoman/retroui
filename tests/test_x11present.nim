## The screen's refresh waited for on X11 (0.99.1: the Present extension, `waitVblank`): each wait
## ends at the next refresh -- some 16.7 ms apart on a 60 Hz screen, Xvfb's too. Needs an X server
## ($DISPLAY, e.g. `Xvfb :95 &`) with Present; skipped without them.

import std/[os, monotimes, times, strutils, algorithm]
import retroui
import retroui/uirelays/screen

if getEnv("DISPLAY").len == 0:
  echo "test_x11present: skipped (no DISPLAY)"
  quit 0

# (a data folder of its own: a run that failed left its report, and the next one stood at "stopped the
# last time it ran", waiting for a press, until the runner's half hour was over -- 0.99.50)
putEnv("XDG_DATA_HOME", getTempDir() / "retro-x11present")

var frames = 0
var waits: seq[float]
var answered = 0
app "Present test", 160, 100:
  inc frames
  fill(canvas(dp(40), dp(30)), color(40, 120, 200))
  if frames == 3:
    doAssert windowRelays.waitVblank != nil, "the X11 driver waits for the refresh"
    var last = getMonoTime()
    for i in 0 ..< 12:
      if windowRelays.waitVblank(): inc answered
      let now = getMonoTime()
      waits.add float((now - last).inMicroseconds) / 1000
      last = now
    quitApp()
  wakeIn(20)

if answered == 0:
  echo "test_x11present: skipped (no Present here)"
  quit 0
doAssert answered == 12, "every wait answered by the server: " & $answered
# (the middle one: a busy machine's one long wait is not the screen's)
let mid = sorted(waits[2 .. ^1])[5]
doAssert mid > 8 and mid < 40, "a refresh's time apart (" & $mid & " ms: " & $waits & ")"
echo "test_x11present: ok (", formatFloat(mid, ffDecimal, 1), " ms a refresh)"
