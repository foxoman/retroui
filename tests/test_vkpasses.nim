## Every number of a Vulkan pass given, whatever it draws into (0.99.59, from Qaws' issue 1): several panes of glass in
## a frame drawn upright, as a window's image is drawn straight -- the passes into textures come after passes into the
## frame, whose height is not theirs --, against the same frame drawn the other way round.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/[gpubackend, vulkan]
import retroui/uirelays/screen
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

if not vulkanReady():
  echo "test_vkpasses ok (no Vulkan here: ", vulkanError(), ")"
  quit 0
gpuPassesWait = true          # (0.99.60: GitHub's machine has no pipelines kept: the glass was drawn the cheaper way till they came)
fakeDriver()
vulkanBackendOffscreen(0, 0)
windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] = ("", nil, nil)
gpuRelays = GpuRelays(
  startGpu: proc (): bool = false,
  gpuPixelsSize: proc (): tuple[w, h: int] = (W, H),
  gpuPixels: proc (rects: openArray[Rect]; read: GpuPixelReader): bool = true)
var
  step = 0
  over = 0
view = proc () =
  # (rows of colors, none like another: one read from the other end shows)
  for y in 0 ..< H div 8:
    fill(rect(0, y * 8, W, 8), color(uint8(y * 4), uint8(255 - y * 4), uint8((y * 37) mod 256)))
  text(20, 30 + step, "Under the glass", color(255, 255, 255), style(size = 2))
  for k in 0 ..< 3:
    backdropBlur(rect(30 + k * 190, 20 + k * 130, 170, 110), 10, color(255, 255, 255, 40), corner = 18, lens = 8)
  if over > 0: beginMask(rect(300, 40, 200, 90), 20)
  fill(rect(300, 40, 200, 90), color(20, 60, 160))
  if over > 0: endMask()
startApp("passes", W, H)
setGpuApis([gaVulkan])
var shots: array[2, seq[seq[uint32]]]
for way in 0 .. 1:
  putEnv("RETRO_VULKAN_UPRIGHT", $way)
  setGpuMode(gmCpu)                   # (started again: the frame's own image made as it says)
  setGpuMode(gmGpu)
  for s in 0 .. 3:
    step = s * 6
    over = s mod 2
    invalidate()
    run()
    shots[way].add gpuSnapshot()
delEnv("RETRO_VULKAN_UPRIGHT")
check drawnWithGpu() and gpuApi() == gaVulkan, "Vulkan draws (" & gpuDescription() & ")"
for s in 0 .. 3:
  var n = 0
  for i in 0 ..< W * H:
    if shots[0][s][i] != shots[1][s][i]: inc n
  check shots[0][s].len == W * H and n == 0, "frame " & $s & ", three panes of glass: the same upright (" & $n & " pixels differ)"
echo "test_vkpasses: ok (", passed, " checks)"
