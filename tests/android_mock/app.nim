## The app the fake Android (mock_android.c) drives. Build with run.sh.

{.compile: "mock_android.c".}

import std/os
import retroui
import retroui/uirelays/drivers/android_driver

# The fake Android's relays, in place of the desktop driver's.
initAndroidDriver()
echo "the app starts"     # (twice in one process: started again in a new activity)

# (0.99.51: the screen's rate from the gaps between its vsyncs: one cut short, as the rate changes, is not it.
# In a proc: this module runs twice in one process)
proc rateOf(gaps: ptr int64; n: cint): cint {.importc: "uirelays_rate_of", cdecl.}
proc rates() =
  proc of1(ms: varargs[float]): int =
    var g: seq[int64]
    for m in ms: g.add int64(m * 1e6)
    int(rateOf(addr g[0], cint(g.len)))
  doAssert of1(8.33, 8.34, 8.32, 8.33, 7.46, 8.33, 8.35, 16.7) == 120
  doAssert of1(16.6, 16.7, 16.65, 12.1, 16.7, 16.68, 16.7, 16.7) == 60
  doAssert of1(8.33, 16.67, 8.3, 16.7, 8.34, 16.6, 8.33, 16.7) == 120      # (every other frame missed one)
  doAssert of1(11.1, 11.12, 11.1, 11.09, 11.1, 11.1, 22.2, 11.1) == 90
  doAssert of1(6.94, 6.95, 6.93, 6.94, 6.94, 6.95, 6.94, 6.94) == 144
rates()
echo "the rates are the screen's"
let viewNow = getEnv("MOCK_VIEW") == "1"

var takesBack {.importc: "mockTakesBack", nodecl, volatile.}: cint
{.emit: "extern volatile int mockTakesBack;".}

var
  backs = 0
  clicks = 0
  name = "abc"
  wasPaused = false
  shown = ""
  composed = false
  keyed = false

app "mock", 300, 200:
  if takesBack != 0 and ui.key == KeyEsc and not ui.keyUsed:
    ui.keyUsed = true
    inc backs
    echo "gone back ", backs
  if viewNow: underView("page", rect(200, 150, 50, 30))
  if button("Press me"):
    inc clicks
    echo "clicked ", clicks
  edit name
  if name.len == 0 and clicks > 0: echo "typed hi"
  if name == "سلام":
    echo "arabic ok"
    name = "done"
  if ui.composing == "كت" and not composed:
    echo "composing ok"
    composed = true
  if name == "don" and not keyed:
    echo "key ok"
    keyed = true
  if name != shown:
    echo "the text: ", name
    echo "the length: ", name.len
    shown = name
  label "Arabic: مرحبا"
  if ui.paused and not wasPaused: echo "paused"
  wasPaused = ui.paused
