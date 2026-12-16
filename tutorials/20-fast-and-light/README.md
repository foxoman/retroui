# Lesson 20: Fast and light

**Level:** advanced · **Time:** 30 minutes · **You learn:** to measure an app before changing it, a frame at rest that allocates nothing, and the lowest lag under a finger

An app made with the kit is quick without anything set. This lesson is for the day it is not: a list that stutters on an old phone, a drawing that lags the pen. You will measure first, fix what the numbers show, and turn on the switches for the lowest lag -- each with what it costs. [The guide's page](../../docs/guide/speed-memory-and-latency.md) has every switch and number; this lesson walks through them on one small app.

## Step 1: measure

```nim
import std/strutils
import retroui, retroui/frameprof

startFrameReport()                   # the slowest frames kept, with their parts

var sel = 0
var shown = ""

app "Orders", 420, 360:
  var rows: seq[string]              # made again each frame: we will see what it costs
  for i in 1 .. 500:
    rows.add "Order " & $i & " -- " & $(i * 3) & " OMR"
  discard listbox(rows, sel, rows = 8)
  if button("&Measure"):
    let s = inputToScreenStats()
    shown = "first frame " & $firstFrameMs() & " ms; input to the screen " &
            formatFloat(s.median, ffDecimal, 1) & " ms (" & $s.n & " inputs)"
    echo frameReportText()           # the slowest frames, part by part, in the terminal
  label shown
```

Run it, scroll the list, press Measure. `startFrameReport()` keeps the slowest frames with their parts -- your code, laying out, drawing, the GPU, the wait for the screen --, and `frameReportText()` prints them. `firstFrameMs()` is the time from the start to the first frame; `inputToScreenStats()` from an input to the frame that showed it.

Now count what a frame at rest costs. Build it with Nim's allocation counter and let it draw 120 frames with nothing changing:

```sh
nim c -d:release -d:nimAllocStats step1.nim
RETRO_SCRIPT="wait:2; frames:120; quit" ./step1
```

It says `frames:120 made 178619 allocations` -- about 1,500 a frame, with nothing moving. They are the 500 rows' strings, made again in every frame.

## Step 2: a frame that only reads

```nim
import std/strutils
import retroui, retroui/frameprof

startFrameReport()

var rows: seq[string]                # made once: a frame only reads them
for i in 1 .. 500:
  rows.add "Order " & $i & " -- " & $(i * 3) & " OMR"
var sel = 0
var shown = ""

app "Orders", 420, 360:
  discard listbox(rows, sel, rows = 8)
  if button("&Measure"):             # a string made on a press, not in every frame
    let s = inputToScreenStats()
    shown = "first frame " & $firstFrameMs() & " ms; input to the screen " &
            formatFloat(s.median, ffDecimal, 1) & " ms (" & $s.n & " inputs)"
    echo frameReportText()
  label shown
```

The rows are made once, before `app`; a frame only reads them. The text Measure shows is made on the press, not in every frame. The same count now says `frames:120 made 0 allocations`. The kit's own examples are held to this (`tools/restallocs.sh`), and so can yours be: at rest, nothing.

What else keeps a frame cheap: work that takes time on a worker (`job`, `fetch`); a long list in a `feed`, which lays out only the rows in sight; a part that seldom changes in a `memo`; a template rather than a proc made inside the frame (a proc that captures the frame's variables is an allocation each frame).

## Step 3: the lowest lag

```nim
import std/strutils
import retroui, retroui/switches

setLowLatency(true)                  # one frame queued at most; a finger's frames begun late
setLateStart(true)                   # (Android: on with setLowLatency; here to say so)

var ink: seq[(float, float)]
var shown = ""

app "Ink", 420, 360:
  let r = canvas(400, 260)
  let id = idOf(ink, "ink")
  let hit = interact(id, r)
  if hit.down:                       # pressed and dragged: the finger's way, drawn
    ink.add (float(ui.mx), float(ui.my))
  for i in 1 ..< ink.len:
    thickLine(ink[i - 1][0], ink[i - 1][1], ink[i][0], ink[i][1], 3, ui.theme.text)
  row([0, 0, -1]):
    if button("&Clear"):
      ink.setLen(0)
      lagStatsReset()                # counted again from now: try it one way, then the other
    if button("&Measure"):
      let s = inputToScreenStats()
      let g = inputToGlassStats()
      shown = "to the screen " & formatFloat(s.median, ffDecimal, 1) & " ms" &
              (if g.n > 0: ", to the glass " & formatFloat(g.median, ffDecimal, 1) & " ms" else: "")
    label shown
```

`setLowLatency(true)`, before the app starts, keeps one frame queued for the screen at most -- on every system its own way: Vulkan's newest-ready mode, Direct3D's waitable swapchain of one, two Metal drawables, a desynchronized canvas on a web page -- and on Android begins a finger's frames just before the refresh, so they take in its newest place. The cost: a frame that runs past a refresh is shown a refresh late, a stutter. So measure it: draw a minute with the switch, Clear (`lagStatsReset()` counts again), draw a minute without it, compare.

`inputToGlassStats()` is the time to the glass itself, where the system says when each frame was on the screen: Android, Wayland, Windows with Direct3D, macOS and iOS with Metal. Where it does not say, it has nothing, and `inputToScreenStats()` is the best there is.

For a drawing page on Android, `setFrontBufferInk(true)` before the start and `frontBufferInk(true)` while the page is up draw the ink straight on the screen's buffer -- the least lag there is, with tearing while it draws.

## What you learned

- Measure before changing anything: the frame report, the allocation count, the lag numbers.
- A frame at rest should allocate nothing: make strings and lists once, not in the frame.
- Each latency switch has a cost; try one at a time, and measure both ways.

That is the last lesson. [The guide](../../docs/controls.md) has every control; [the examples](../../examples/README.md) are whole apps to read.
