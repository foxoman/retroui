## 0.99.37: Rune's ideas and Ramsa TV's answers -- a check mark drawn from FreeSans, tabs to their
## stops, a colour that never goes past where it is sent, text that fades in as it streams, knobs
## turned and kept, the app's last picture shown at its next start, how much of a slow frame its
## thread ran, the judder of a page that moves, `gpuDescription` kept; a pass on the GPU not
## waited for while its pipeline is made, and what is left made while nothing moves.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, osproc, monotimes, times]
import retroui
import retroui/[typeset, ttf, knobs, lastframe, frameprof, motion, view3d]
from retroui/gfx import noteScrolled, drawingMemory, dropFrameHooks, gpuDescription, gpuWarmStep, gpuPassesArrived, gpuSnapshot
import retroui/gpubackend
import retroui/uirelays/[screen, eglload]
from retroui/uirelays/input import Event, EventKind
when defined(linux) and not defined(wasm): import retroui/vulkan
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- the second run of the last frame's check: what it shows before its own first frame -----------

if paramCount() >= 1 and paramStr(1) == "--second":
  fakeDriver()
  showLastFrameAtStart()
  startApp("v0.99.37-lastframe", W, H)
  var first = 0xFFFFFFFF'u32
  view = proc () =
    if first == 0xFFFFFFFF'u32: first = px(W div 2, H div 2)      # (before its own first frame is drawn)
    fill(rect(0, 0, W, H), color(0, 160, 0))
  run(2)
  quit(if first == 0xC81E1E'u32 and lastFrameShownMs() >= 0: 0 else: 1)

fakeDriver()
startApp("v0.99.37", W, H)

# ---- a check mark, a cross, an arrow from FreeSans: no FreeSerif unpacked for them --------------------

check face(fSans).glyphOf(0x2713) != 0 and face(fSans).glyphOf(0x2717) != 0 and face(fSans).glyphOf(0x2192) != 0,
      "FreeSans has the check mark, the cross and the arrows FreeSerif had alone"

# ---- tabs to their stops ------------------------------------------------------------------------------

block:
  let sp = widthEm(" ")
  let b = widthEm("b")
  check abs(widthEm("a\tb") - (4 * sp + b)) < 0.01 and abs(widthEm("abcdefghij\tb") - (20 * sp + b)) < 0.01,
        "a tab moves to the next stop, every four spaces from the line's start (" &
        formatFloat(widthEm("a\tb") / sp, ffDecimal, 2) & ", " & formatFloat(widthEm("abcdefghij\tb") / sp, ffDecimal, 2) &
        " spaces)"

# ---- a colour on a bouncing spring: never past where it is sent ---------------------------------------

block:
  var target = color(0, 0, 0)
  var most = 0
  view = proc () =
    let c = animateAt(idOf("fade"), target, springBouncy)
    most = max(most, int(c.r))
  run(2)
  target = color(200, 40, 40)
  run(60)
  check most <= 200, "a colour sent on a bouncing spring settles without going past it (" & $most & " of 200)"

# ---- text that streams in: the newest piece fades in -------------------------------------------------

block:
  var t = "Hello"
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    streamingText(t, key = "answer", w = 400, color = color(0, 0, 0), back = color(255, 255, 255))
  run(2)
  t = "Hello there, friend"
  run(1)
  proc ink(x0, x1: int): int =
    for y in 0 ..< 40:
      for x in x0 ..< x1:
        let p = px(x, y)
        result += 255 - int(p and 255)
  let early = ink(60, 200)
  let wanted = ui.wakeAt > 0
  for i in 0 ..< 30: run(1)
  let late = ink(60, 200)
  check wanted and late > 0 and early < late * 3 div 4,
        "a text grown: what came fades in (" & $early & " of the ink it ends with, " & $late & ")"
  check ui.wakeAt == 0 or ui.wakeAt - ui.now > 100, "...and asks for no frames once it is in"

# ---- knobs: a value until turned; turned and kept, read at the next run -----------------------------

block:
  setKnobs()                          # (a release build's test: knobs on here)
  createDir(knobFile().parentDir)
  writeFile(knobFile(), "corner = 20\n")
  var got = 0.0
  view = proc () = got = knob("corner", 14.0, 0, 40)
  run(1)
  check got == 20 and "corner = 20.00" in knobsText(), "a knob turned in a run before: its value kept (" &
        $got & ")"
  view = proc () = got = knob("corner", 12.0, 0, 40)
  run(1)
  check got == 12, "...the code's value changed since: the code's"

# ---- how much of a slow frame its thread ran ---------------------------------------------------------

if threadCpuNs() < 0:
  echo "  (a thread's own time is not told here -- Windows: the slow frame's check skipped)"
else:
  check threadCpuNs() > 0, "the thread's own processor time is told here"
  startFrameReport()
  var slow = 2
  view = proc () =
    label "waiting"
    if slow > 0:
      dec slow
      sleep(40)                       # (the thread not running: it waits)
  run(3)
  let t = frameReportText()
  stopFrameReport()
  check " not: the system ran something else, or the thread waited" in t,
        "a slow frame says how much of its work its thread did not run"

# ---- the judder of a page that moves -------------------------------------------------------------------

block:
  var off = 0
  view = proc () =
    fill(rect(0, 0, W, H), color(250, 250, 250))
    noteScrolled(rect(0, 0, 300, 300), off, 0, false)
  for i in 0 ..< 40:                  # (the screen's pace learnt: a frame each 16 ms)
    invalidate()
    run(1)
  let n0 = judderStats().n
  for i in 0 ..< 20:
    off += 10
    if i == 10: harness.ticks += 17          # (one frame a refresh late: 10 px in two refreshes, ~5 px off)
    invalidate()
    run(1)
  let st = judderStats()
  check st.n > n0 and st.most >= 4, "a page that moves: each move against the screen's pace, the late one " &
        "off by " & formatFloat(st.most, ffDecimal, 1) & " px"

# ---- gpuDescription kept, not made each time --------------------------------------------------------

block:
  let a = cast[uint](unsafeAddr gpuDescription()[0])
  let b = cast[uint](unsafeAddr gpuDescription()[0])
  check a == b, "gpuDescription's text kept between calls (no text made each frame)"

# ---- (CPUI's) the frame's memory given back while the window is hidden --------------------------------

var dropsSeen = 0
dropFrameHooks.add proc () {.nimcall.} = inc dropsSeen
block:
  view = proc () =
    fill(rect(0, 0, W, H), color(20, 40, 200))
    fill(rect(10, 10, 30, 30), color(250, 250, 0))
  run(3)
  let shown = pixels
  check drawingMemory()[0].bytes > 0, "the frame's pixels kept while the window is seen"
  queue.add Event(kind: WindowHiddenEvent)
  run(2)
  check drawingMemory()[0].bytes > 0, "hidden a moment: kept (a window passed over)"
  harness.ticks += 1100
  run(2)
  check drawingMemory()[0].bytes == 0 and dropsSeen == 1,
        "hidden a second: the frame's pixels given back (`dropFrameHooks` run first, once)"
  pixels[0] = 0
  queue.add Event(kind: WindowShownEvent)
  run(2)
  check drawingMemory()[0].bytes > 0 and pixels == shown, "shown again: drawn whole, the same picture"

# ---- (CPUI's) a text joined each frame without a new string -------------------------------------------

block:
  var n = 0
  var ms = 1.0
  view = proc () =
    inc n
    ms += 0.37
    text(4, 4, joinText("Frame ", n, " -- ", decimal(ms, 1), " ms, ", n mod 3 == 0), color(0, 0, 0))
  run(40)                                 # (every digit's glyph drawn once: kept from then on)
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  let before = getAllocStats()
  run(30)
  let made = $(getAllocStats() - before)
  let at = made.find("allocCount: ") + 12
  var e = at
  while e < made.len and made[e] in Digits: inc e
  check joinText("Speed ", decimal(42.46, 1), " km/h ", 7'u8, ' ', decimal(-0.04, 1)) == "Speed 42.5 km/h 7 0.0" and
        made[at ..< e] == "0",
        "a text joined from a number and a decimal each frame: no allocation in 30 frames (" & made[at ..< e] & ")"

# ---- a 3D view drawn lighter while it turns (FerroUI's Fast-IPR) --------------------------------------

block:
  var scene = Scene3()
  for k in 0 ..< 6:
    var m = sphere(0.6, color(40 + k * 30, 90, 200 - k * 20), segments = 160, rings = 120)
    m.pos = vec3(float32(k mod 3) * 1.4 - 1.4, float32(k div 3) * 1.4 - 0.7, 0)
    scene.add m
  var cam = camera3(distance = 6)
  var vr: Rect
  view = proc () =
    discard view3d(scene, cam, height = H - 40, key = "light", controls = false)
    vr = ui.lastRect
  invalidate()
  run(2)
  let t0 = getMonoTime()
  discard render3d(scene, cam, (W - 4) * pxScale, (H - 44) * pxScale)
  let fullMs = (getMonoTime() - t0).inMilliseconds
  if fullMs < 14:
    echo "  (the light 3D view's check skipped: its whole picture takes ", fullMs, " ms here)"
  else:
    let n0 = renders()
    let (cx, cy) = (vr.x + vr.w div 2, vr.y + vr.h div 2)
    down(cx, cy)
    run()
    var evenSame, oddSame = 0         # (a picture stretched twice: pixels two by two alike)
    for i in 1 .. 4:
      move(cx + i * 20, cy)
      run()
      if i == 4:
        let bg = pixels[(vr.y + 12) * W + vr.x + 12]
        for y in countup(vr.y + 10, vr.y + vr.h - 10, 7):
          for x in countup(vr.x + 10, vr.x + vr.w - 12, 2):
            if pixels[y * W + x + 1] == bg: continue           # (on the spheres only)
            if pixels[y * W + x] == pixels[y * W + x + 1]: inc evenSame
            if pixels[y * W + x + 1] == pixels[y * W + x + 2]: inc oddSame
    up(cx + 80, cy)
    run()
    harness.ticks += 200                  # (its whole picture asked for once it stopped)
    run(2)
    let whole = view3dPicture("light")
    let fresh = render3d(scene, cam, whole.w, whole.h)
    var off = 0
    for i in 0 ..< min(whole.px.len, fresh.px.len):
      if (whole.px[i] and 0xFFFFFF) != (fresh.px[i] and 0xFFFFFF): inc off
    check evenSame * 8 > oddSame * 9 and off == 0, "a 3D view the CPU takes " & $fullMs & " ms to draw: " &
          "turned at half its size (" & $evenSame & " pairs alike, " & $oddSame & " across them), whole again once " &
          "it stops (" & $off & " pixels off)"

# ---- (Dolphin's, Cruise's) a pass not waited for, the rest made while nothing moves ------------------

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
if not gpuHere: echo "  (the GPU's part skipped: no OpenGL here)"
else:
  removeDir(gpuCacheFolder)          # (no pipeline cache: a pass is made apart only then, on Vulkan)
  setGpuMode(gmGpu)
  cheapGlassAuto = false
  view = proc () =
    fill(rect(0, 0, W, H), color(250, 250, 250))
    for i in 0 ..< 12: text(20, 20 + i * 18, "Rows under the glass, row " & $i, color(20, 40, 90))
    backdropBlur(rect(40, 40, 300, 160), 8)
  invalidate()
  run(2)
  if drawnWithGpu():
    # (the frosted glass's passes asked for at once: on Vulkan, their pipelines made on a thread --
    # this frame drew the glass the other way, from the frame read back --; then a frame by itself
    # once they came, the glass by the GPU's shaders, the same pixels)
    let first = gpuSnapshot()
    var came = false
    let t0 = getMonoTime()
    while (getMonoTime() - t0).inMilliseconds < 5_000:
      discard gpuWarmStep()
      if gpuPassesArrived() or not gpuPassesComing:
        came = true
        break
      sleep(5)
    invalidate()
    run(2)
    let later = gpuSnapshot()
    var off = 0
    for i in 0 ..< min(first.len, later.len):
      var d = 0
      for sh in [0'u32, 8, 16]: d = max(d, abs(int((first[i] shr sh) and 255) - int((later[i] shr sh) and 255)))
      if d > 3: inc off
    let onVulkan = getEnv("RETRO_TEST_GPU_API") == "vulkan"
    let apart = when compiles(vulkanPassPipesApart()): vulkanPassPipesApart() else: 0
    check came and first.len == later.len and off <= 40 and (not onVulkan or apart > 0),
          "the GPU: a frosted glass's passes not waited for (" & (if onVulkan: $apart & " pipelines made " &
          "on Vulkan's thread" elif getEnv("RETRO_TEST_GPU_API") == "": "OpenGL: by its driver's threads where " &
          "it has them" else: getEnv("RETRO_TEST_GPU_API") & ": waited for") & "), the glass the " &
          "same before and after (" & $off & " pixels off)"
    # (a lens with dispersion: its rim bends red least and blue most -- the GPU's pixels the CPU's)
    gpuPassesWait = true
    proc shot(gpu: bool; disp: float): seq[uint32] =
      setGpuMode(if gpu: gmGpu else: gmCpu)
      view = proc () =
        fill(rect(0, 0, W, H), color(250, 250, 250))
        for i in 0 ..< 16: fill(rect(0, 24 + i * 14, W, 6), color(20, 40, 90))
        backdropBlur(rect(60, 40, 280, 180), 3, corner = 24, lens = 28, dispersion = disp)
      invalidate()
      run(2)
      result = if gpu: gpuSnapshot() else: pixels
    let c1 = shot(false, 1.0)
    let c0 = shot(false, 0.0)
    let g1 = shot(true, 1.0)             # (the GPU started again: the whole frame drawn)
    var offL, fringed = 0
    for i in 0 ..< min(g1.len, c1.len):
      var d = 0
      for sh in [0'u32, 8, 16]: d = max(d, abs(int((g1[i] shr sh) and 255) - int((c1[i] shr sh) and 255)))
      if d > 3: inc offL
    for i in 0 ..< min(c0.len, c1.len):
      let dr = abs(int((c1[i] shr 16) and 255) - int((c0[i] shr 16) and 255))
      let dg = abs(int((c1[i] shr 8) and 255) - int((c0[i] shr 8) and 255))
      let db = abs(int(c1[i] and 255) - int(c0[i] and 255))
      if abs(dr - db) > 8 or abs(dr - dg) > 8: inc fringed
    check g1.len == c1.len and offL <= 40 and fringed > 50, "a lens's dispersion: red, green and blue bent apart " &
          "at its rim (" & $fringed & " pixels fringed), the GPU's pixels the CPU's (" & $offL & " off)"
    gpuPassesWait = false
    setGpuMode(gmGpu)
    # (what is left of what a frame may ask for, made while nothing moves, one a step)
    var steps = 0
    while steps < 200 and gpuWarmStep(): inc steps
    # (Direct3D 11: its shaders made at its start, its blends' states nothing to make -- none ahead)
    check (steps > 0 or getEnv("RETRO_TEST_GPU_API") == "d3d11") and not gpuWarmStep(), "...what a frame may ask for made while nothing moves, " & $steps &
          " steps, then nothing left"
  setGpuMode(gmCpu)
  cheapGlassAuto = true

# ---- the last frame shown at the next start ----------------------------------------------------------

block:
  # (this run: a red window kept as its last picture; the next run shows it before its own frame)
  ui.title = "v0.99.37-lastframe"
  appIdent = "v0.99.37-lastframe"
  view = proc () = fill(rect(0, 0, W, H), color(200, 30, 30))
  invalidate()
  run(2)
  keepLastFrame()
  check fileExists(lastFramePath()), "the window's last picture kept"
  let code = execCmd(quoteShell(getAppFilename()) & " --second")
  check code == 0, "...and shown at the next start before the app's own first frame"
  forgetLastFrame()
  check not fileExists(lastFramePath()), "...let go of"

echo "v09937: ", passed, " checks passed"
