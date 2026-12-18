## 0.99.28: ultra low latency. The switches (`setLowLatency` and its parts); the present mode a
## window's frames go with (`pickPresentMode`: FIFO_LATEST_READY, IMMEDIATE, MAILBOX, FIFO); OpenGL's
## swap interval with tearing; each frame's work counted for the late start's lead, its wait on the
## screen left out; each frame's newest input to the screen; what the low-latency parts say off
## Android; front-buffer ink none off Android.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/[switches, vulkan]
import retroui/uirelays/eglload
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- the switches ---------------------------------------------------------------------------------

setLowLatency(true)
setLateStart(false)
setUnbufferedTouch(false)
setPerfHints(false)
setTearing(true)
setFrontBufferInk(true)
check getEnv("RETRO_LOW_LATENCY") == "1" and getEnv("RETRO_LATE_START") == "0" and
      getEnv("RETRO_UNBUFFERED_TOUCH") == "0" and getEnv("RETRO_PERF_HINTS") == "0" and
      getEnv("RETRO_TEARING") == "1" and getEnv("RETRO_FRONT_BUFFER") == "1", "the switches set"
check swapEvery() == 0, "OpenGL's swap interval with tearing: 0, frames shown at once"
setLowLatency(false)
setLateStart(true)
setUnbufferedTouch(true)
setPerfHints(true)
setTearing(false)
setFrontBufferInk(false)
check getEnv("RETRO_LOW_LATENCY") == "" and getEnv("RETRO_LATE_START") == "1" and
      getEnv("RETRO_UNBUFFERED_TOUCH") == "" and getEnv("RETRO_PERF_HINTS") == "" and
      getEnv("RETRO_TEARING") == "" and getEnv("RETRO_FRONT_BUFFER") == "", "... and back"
check swapEvery() == 1, "OpenGL's swap interval without: 1, in step with the refresh"
setLateStart(false)
delEnv("RETRO_LATE_START")

# ---- the present mode ------------------------------------------------------------------------------

const Immediate = 0'i32
const Mailbox = 1'i32
const Fifo = 2'i32
let all = [Immediate, Mailbox, Fifo, PresentLatestReady]
check pickPresentMode(all, false, false, false) == Fifo, "FIFO by default"
check pickPresentMode(all, false, false, true) == PresentLatestReady, "low latency: FIFO_LATEST_READY"
check pickPresentMode([Fifo, Mailbox], false, false, true) == Fifo, "  ... FIFO where the surface has not it"
check pickPresentMode(all, true, false, true) == Immediate, "tearing: IMMEDIATE, over low latency"
check pickPresentMode([Fifo, Mailbox], true, false, false) == Mailbox, "  ... MAILBOX where IMMEDIATE is not"
check pickPresentMode([Fifo], true, true, true) == Fifo, "  ... FIFO where neither is"
check pickPresentMode(all, false, true, true) == Mailbox, "MAILBOX asked for: MAILBOX"

# ---- each frame's work, its newest input ------------------------------------------------------------

putEnv("RETRO_TOUCH", "1")
fakeDriver()
startApp("v0.99.28", W, H)
var n = 0
view = proc () =
  label "The pointer at " & $ui.mx & ", " & $ui.my        # (each move a frame shown)
  for i in 0 ..< 40:
    label "Row " & $i
  inc n
run(3)
check frameCostUs(90) == 0 and lateLeadNs() == 4_000_000, "no frame moved yet: the lead its margin alone, 4 ms"
lagStatsReset()
for k in 0 ..< 20:
  move(100 + k, 100 + k)
  move(101 + k, 102 + k)
  run(1)
check frameCostUs(50) > 0 and frameCostUs(90) >= frameCostUs(50), "frames that moved: their work counted (" &
      $frameCostUs(50) & " us the median, " & $frameCostUs(90) & " the 90th percentile)"
check lateLeadNs() == int64(frameCostUs(90) + 4000) * 1000, "the late start's lead: their work and the margin"
let first = inputToScreenStats()
let newest = newestInputStats()
# (0.99.35: within 10 us -- a Mac's runner read 1.036 and 1.035 ms: the two measured at two reads of
# the clock, a microsecond apart)
check newest.n > 0 and newest.n == first.n and newest.median <= first.median + 0.01,
      "each frame's newest input to the screen, no later than its first (" & $newest.median & " ms, " &
      $first.median & ")"
lagStatsReset()
check newestInputStats().n == 0, "lagStatsReset: the newest too"

# ---- what the low-latency parts say off Android -----------------------------------------------------

let ll = lowLatencyFacts()
check not ll.unbuffered and not ll.perfHints and ll.nice == 99 and ll.held == 0 and ll.missed == 0,
      "off Android: touch as it comes from the system, no hints, the thread's priority untouched, none begun late"
check not frontBufferInk(true), "front-buffer ink: none off Android"
check not lateStartOn, "the late start off by default"

echo "v0.99.28: ", passed, " checks passed"
