## 0.99.25: the fastest for 2027, measured. Vulkan's frames drawn turned where the window's images
## are (Android's pre-rotation): drawn so off the screen a quarter, a half and three quarters
## turned, read back turned again -- the same pixels as drawn upright, the driver's buffer too;
## an input's time to the screen from the system's time of it; what the device check says of the
## screen's buffers and the shapes drawn as strips; the switch.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math, monotimes]
import retroui
import retroui/[gpubackend, vulkan, switches]
import retroui/uirelays/[screen, input]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- the switch ---------------------------------------------------------------------------------------

block:
  setVulkanPreRotation(false)
  check getEnv("RETRO_VULKAN_PREROTATE") == "0", "setVulkanPreRotation(false): $RETRO_VULKAN_PREROTATE=0"
  setVulkanPreRotation(true)
  check getEnv("RETRO_VULKAN_PREROTATE") == "", "...true: the default again"

# ---- drawn turned, the same pixels --------------------------------------------------------------------

if not vulkanReady():
  echo "  (no Vulkan here: turned frames not checked -- ", vulkanError(), ")"
else:
  var buffer = newSeq[uint32](W * H)
  fakeDriver()
  vulkanBackendOffscreen(0, 0)
  windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] = ("", nil, nil)
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = false,
    gpuPixelsSize: proc (): tuple[w, h: int] = (W, H),
    gpuPixels: proc (rects: openArray[Rect]; read: GpuPixelReader): bool =
      discard read(cast[ptr UncheckedArray[uint32]](addr buffer[0]), W, W, H, rects)
      true)
  let pic = newBitmap(40, 30)
  for y in 0 ..< 30:
    for x in 0 ..< 40:
      pic.px[y * 40 + x] = 0xFF000000'u32 or uint32(x * 6) shl 16 or uint32(y * 8) shl 8 or 0x40
  changed(pic)
  view = proc () =
    # (nothing alike on its two sides, nor up and down: a turn not turned back shows)
    fill(rect(0, 0, W, H), color(250, 250, 248))
    fill(rect(10, 10, 200, 30), color(200, 40, 40))
    roundRect(rect(260, 40, 160, 90), 14, color(40, 120, 200))
    text(20, 60, "Turned, and back again", color(20, 20, 20))
    drawBitmap(rect(480, 300, 120, 90), pic)
    var pts: seq[(float, float)]
    for k in 0 ..< 40:
      let t = float(k) / 40 * 2 * PI
      pts.add (150 + (60 + 12 * sin(3 * t)) * cos(t), 330 + (50 + 9 * cos(5 * t)) * sin(t))
    polygon(pts, color(60, 160, 80, 200))
    pushClip(rect(300, 200, 100, 60))
    fill(rect(280, 180, 160, 120), color(120, 60, 160))
    popClip()
  startApp("turned", W, H)
  setGpuApis([gaVulkan])
  gpuPathCover = false        # (0.99.36: the shape's mask each time -- covered by the GPU the first time, its
                              # mask the next, a level apart at its edge)
  var shots: array[4, seq[uint32]]
  var buffers: array[4, seq[uint32]]
  for turn in 0 .. 3:
    putEnv("RETRO_VULKAN_TURN", $turn)
    setGpuMode(gmCpu)                 # (started again: the frame's own image made as it says)
    setGpuMode(gmGpu)
    invalidate()
    run(3)
    shots[turn] = gpuSnapshot()
    buffers[turn] = buffer
  delEnv("RETRO_VULKAN_TURN")
  gpuPathCover = true
  check drawnWithGpu() and gpuApi() == gaVulkan, "Vulkan draws (" & gpuDescription() & ")"
  for turn in 1 .. 3:
    var differ = 0
    for i in 0 ..< min(shots[0].len, shots[turn].len):
      if shots[0][i] != shots[turn][i]: inc differ
    var bufDiffer = 0
    for i in 0 ..< W * H:
      if buffers[0][i] != buffers[turn][i]: inc bufDiffer
    check shots[0].len == W * H and shots[turn].len == W * H and differ == 0 and bufDiffer == 0,
          "drawn turned " & ["", "a quarter", "a half", "three quarters"][turn] &
          " and read back: the pixels drawn upright (" & $differ & " differ; the driver's buffer " &
          $bufDiffer & ")"

  # ---- what the device check says -----------------------------------------------------------------
  var ages = 0
  for a in gpuScreenAges: ages += a
  check ages > 0, "the frames counted by their screen buffer's age (" & $gpuScreenAges & ")"
  check gpuStripsDrawn > 0, "the shapes drawn as strips counted (" & $gpuStripsDrawn & ")"
  check vulkanTurn() == 0, "off the screen: no window's images turned (`vulkanTurn`)"
  # (Now Playing's floating window: a small part drawn again every frame, a long while -- the kept
  # frame not made and let go of in turn)
  var beat = 0
  view = proc () =
    fill(rect(0, 0, W, H), color(240, 240, 240))
    fill(rect(20, 20, 60, 20), color(uint8(beat mod 200), 80, 160))
  let made0 = gpuKeptMade
  for i in 0 ..< 1300:
    inc beat
    invalidate()
    run(1)
  check gpuKeptMade - made0 <= 1,
        "1,300 frames of a small change: the kept frame made " & $(gpuKeptMade - made0) & " times (at most once)"
  setGpuMode(gmCpu)

# ---- an input's time to the screen, from the system's time of it ----------------------------------------

block:
  fakeDriver()
  var moved = 0
  view = proc () =
    fill(rect(0, 0, W, H), color(240, 240, 240))
    if ui.mouseMoved: inc moved
    text(10, 10, "moves " & $moved, color(0, 0, 0))
  startApp("input", W, H)
  run(2)
  let before = inputToScreenStats()
  # (a move the system says happened 30 ms ago -- waiting in its queue)
  let now = getMonoTime().ticks div 1_000_000
  feedEvent(Event(kind: MouseMoveEvent, x: 50, y: 60, time: now - 30))
  run(2)
  let st = inputToScreenStats()
  check st.n == before.n + 1 and st.fromSystem == before.fromSystem + 1,
        "an input timed from the system's time of it (" & $st.fromSystem & " of " & $st.n & ")"
  check st.most >= 30 and st.most < 1000,
        "...its time to the screen from then: its wait in the queue too (" & $st.most & " ms)"
  feedEvent(Event(kind: MouseMoveEvent, x: 70, y: 60))
  run(2)
  let st2 = inputToScreenStats()
  check st2.n == st.n + 1 and st2.fromSystem == st.fromSystem,
        "one with no time of the system's: from when the kit took it"

echo "test_v09925: ", passed, " checks passed"
