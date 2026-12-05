## The screen's refresh waited for on X11 (0.99.1: the Present extension, `waitVblank`): each wait
## ends at the next refresh -- some 16.7 ms apart on a 60 Hz screen, Xvfb's too. Needs an X server
## ($DISPLAY, e.g. `Xvfb :95 &`) with Present; skipped without them.

import std/[os, monotimes, times, strutils]
import retroui
import retroui/uirelays/screen

if getEnv("DISPLAY").len == 0:
  echo "test_x11present: skipped (no DISPLAY)"
  quit 0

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
var sum = 0.0
for w in waits[2 .. ^1]: sum += w
let avg = sum / float(waits.len - 2)
doAssert answered == 12, "every wait answered by the server: " & $answered
doAssert avg > 8 and avg < 40, "a refresh's time apart (" & $avg & " ms)"
echo "test_x11present: ok (", formatFloat(avg, ffDecimal, 1), " ms a refresh)"
