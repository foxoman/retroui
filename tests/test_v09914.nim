## 0.99.14, from Dial 2.4's speed log on a Maleoon tablet: calls into the system off the frame
## (`offFrame`), the frame report by each frame's own work and the screen's own rate, where the
## memory is (`memoryFacts`), dots under a small blur sending the GPU nothing (`discs` apart are
## their shader's, a shape fading keeps its mask, a blur's textures kept for the next). The GPU's
## part off screen (EGL, or the backend RETRO_TEST_GPU_API names); skipped where there is none.

import std/[os, strutils, monotimes, times, locks]
import retroui/uirelays/[eglload, screen]
import retroui
import retroui/[offframe, frameprof, memwatch]
import harness

putEnv("RETRO_GPU", "1")

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- calls into the system off the frame ------------------------------------------------------------

var said: seq[int]
var saidLock: Lock
initLock(saidLock)
proc ask(i: int) =
  offFrame(proc () {.gcsafe.} =
    sleep(25)                                  # (a call into Android: 10-46 ms on Dial's tablet)
    {.cast(gcsafe).}:
      withLock saidLock: said.add i)
let t0 = getMonoTime()
for i in 1 .. 3: ask(i)
let asked = (getMonoTime() - t0).inMilliseconds
check asked < 40, "three calls of 25 ms handed over in " & $asked & " ms: the frame not held"
check offFramePending() >= 1, "...still running after (" & $offFramePending() & ")"
check offFrameWait(2000) and offFramePending() == 0, "...and all ran"
withLock saidLock:
  check said == @[1, 2, 3], "in the order asked (" & $said & ")"
offFrame(proc () {.gcsafe.} = raise newException(ValueError, "a call that failed"))
offFrame(proc () {.gcsafe.} =
  {.cast(gcsafe).}:
    withLock saidLock: said.add 4)
check offFrameWait(2000), "a call that raised..."
withLock saidLock:
  check said[^1] == 4, "...the next one still runs"

# ---- the frame report: own work, late by the screen's refresh ---------------------------------------

var heldUp = false             # (a sleep that took much longer than it was told: the machine was busy)
proc fakeFrame(workMs, screenMs: int; hz: int) =
  let began = getMonoTime()
  profFrameBegin()
  if workMs > 0: sleep(workMs)
  # (the wait as it was: a busy machine sleeps longer than it was told, and that is not the frame's work)
  let t = getMonoTime()
  if screenMs > 0: sleep(screenMs)
  profScreen(float((getMonoTime() - t).inMicroseconds) / 1000, hz)
  profFrameEnd()
  if (getMonoTime() - began).inMilliseconds > workMs + screenMs + 2: heldUp = true
for tries in 1 .. 40:
  heldUp = false
  startFrameReport()
  fakeFrame(0, 11, 120)          # (0.3 ms of work, 11 waiting for the screen: Dial's "present 11.4")
  fakeFrame(0, 11, 120)
  fakeFrame(12, 0, 120)          # (more work than a refresh of 8.3 ms)
  fakeFrame(20, 0, 120)          # (more than two)
  stopFrameReport()
  if not heldUp: break
let c = frameReport()[0].counts[fdRest]
# (0.99.35: the first frame -- the page shown -- counted apart: three steady frames)
check c.frames == 3 and c.over16 == 1 and c.late == 2 and c.lateTwice == 1 and c.refreshHz == 120 and
      frameReport()[0].shows == 1,
      "late by its own work at 120 Hz: two of three, one past two refreshes; a frame that waited for " &
      "the screen is not; the first one the page's show, apart (" & $c & ")"
check c.maxMs >= 11 and c.maxWorkMs >= 19 and c.workMs < c.totalMs, "...its time and its own work apart"
let slow = frameReport()[0].slowest
check slow[0].workMs >= 19 and slow[^1].workMs < 3 and slow[^1].screenMs >= 10,
      "the slowest by their own work first"
let txt = frameReportText()
check "own work" in txt and "120 Hz: 8.3 ms a refresh" in txt and "late 2, past two refreshes 1" in txt,
      "as text: own work beside each, late by the refresh\n" & txt

# ---- where the memory is ------------------------------------------------------------------------------

fakeDriver()
var dotsT = 0
var faded = false
var under = 0
view = proc () =
  fill(rect(0, 0, W, H), color(20, 20, 30))
  label "Memory"
  # (Dial's dot cell: 6 x 10 dots, some lit, under a small blur)
  var pts: seq[(float, float)]
  for j in 0 ..< 10:
    for i in 0 ..< 6:
      if (i + j + dotsT) mod 3 != 0: pts.add (100.0 + float(i) * 12, 100.0 + float(j) * 12)
  discs(pts, 4.5, color(250, 200, 40))
  # (a shape fading: its mask kept, its alpha given as drawn)
  let a = if faded: uint8(40 + 20 * (dotsT mod 8)) else: 255'u8
  polygon([(300.0, 100.0), (420.0, 120.0), (380.0, 220.0), (290.0, 190.0)], color(80, 200, 120, a))
  fill(rect(110, 130, 30, 30), color(uint8(under * 40 mod 256), 90, 200))
  backdropBlur(rect(94, 94, 72, 120), 8, tint = color(255, 255, 255, 40), corner = 8)
startApp("v0.99.14", W, H)
setGpuMode(gmCpu)
run(2)
let facts = memoryFacts()
var keys: seq[string]
for (k, v) in facts: keys.add k
check keys.len > 0 and keys[0] == "resident" and "the kit's fonts" in keys and
      "the kit's frame's pixels (CPU)" in keys,
      "memoryFacts: all of it, then the kit's fonts and frame (" & $facts & ")"
when defined(linux):
  check "  the program's own code" in keys and "  libraries" in keys,
        "...and the parts the system's map gives (" & $keys & ")"

# ---- discs apart drawn as `disc` draws them; overlapping ones filled once ----------------------------

proc grab(): seq[uint32] =
  run(1)
  result = pixels
var apart = true
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  if apart: discs([(100.0, 100.0), (130.0, 100.0), (160.0, 100.0)], 10, color(20, 40, 200, 128))
  else:
    for x in [100.0, 130.0, 160.0]: disc(x, 100, 10, color(20, 40, 200, 128))
invalidate()
let many = grab()
apart = false
invalidate()
let each = grab()
check many == each, "discs apart: the same pixels as each drawn by `disc` (its shader's on the GPU)"
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  discs([(100.0, 100.0), (110.0, 100.0)], 10, color(20, 40, 200, 128))
invalidate()
let ov = grab()
check ov[100 * W + 105] == ov[100 * W + 95] and ov[100 * W + 105] == ov[100 * W + 115],
      "overlapping discs: one shape, filled once where they overlap"

# ---- the GPU: dots under a small blur send nothing, a blur's textures kept -----------------------------

var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
if gpuHere and not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
if not gpuHere:
  echo "  (the GPU's part skipped: no OpenGL here)"
else:
  view = proc () =
    fill(rect(0, 0, W, H), color(20, 20, 30))
    var pts: seq[(float, float)]
    for j in 0 ..< 10:
      for i in 0 ..< 6:
        if (i + j + dotsT) mod 3 != 0: pts.add (100.0 + float(i) * 12, 100.0 + float(j) * 12)
    discs(pts, 4.5, color(250, 200, 40))
    let a = if faded: uint8(40 + 20 * (dotsT mod 8)) else: 255'u8
    polygon([(300.0, 100.0), (420.0, 120.0), (380.0, 220.0), (290.0, 190.0)], color(80, 200, 120, a))
    backdropBlur(rect(94, 94, 72, 120), 8, tint = color(255, 255, 255, 40), corner = 8)
  setGpuMode(gmGpu)
  run(3)
  check drawnWithGpu(), "the GPU draws"
  proc counted(name: string; frames: int; step: proc ()): float =
    startTrace()
    for i in 0 ..< frames:
      step()
      invalidate()
      run(1)
    for f in lastFrames():
      for c in f.counters:
        if c.name == name: result += c.value
    stopTrace()
  faded = true
  # (0.99.24: a shape's first frame by strips, its whole mask the next, kept -- both before the
  # profiler, whose frames `counted` sums from the first it kept)
  for i in 0 ..< 2:
    inc dotsT
    invalidate()
    run(1)
  discard counted("GPU atlas uploads", 2, proc () = inc dotsT)      # (the first fade: its mask once)
  let uploads = counted("GPU atlas uploads", 8, proc () = inc dotsT)
  check uploads == 0, "a dot cell changing and a shape fading under a small blur, 8 frames: " &
        $uploads & " atlas uploads (Dial: one a frame)"
  let made = counted("GPU blur textures made", 12, proc () = inc dotsT)
  check made <= 8, "the blur under them made again each frame, its textures kept for the next: " &
        $made & " made in 12 frames (three a frame before)"
  discard memoryFacts()
  var gpuParts = 0
  for (k, v) in memoryFacts():
    if k.startsWith("the kit's GPU"): inc gpuParts
  check gpuParts >= 2, "memoryFacts: the GPU's atlases, blurs, frame kept, vertices"
  setGpuMode(gmCpu)

echo "v0.99.14: ", passed, " checks passed"
