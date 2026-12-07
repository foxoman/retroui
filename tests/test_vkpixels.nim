## Vulkan on a driver whose screen takes pixels from memory (0.99.7) -- the Wayland driver (its
## protocol the kit's own: no window Vulkan's window code knows), the screen driver --: drawn off
## the screen, what changed read into the driver's buffer at each frame (`gpuPixels`), the same
## pixels as the CPU's. A driver of this test's own stands for them; skipped without Vulkan that
## draws (lavapipe here). CI runs it under Vulkan's validation layer.

import retroui
import retroui/[vulkan, feed]
import retroui/uirelays/screen
import harness

if not vulkanReady():
  echo "test_vkpixels: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var buffer = newSeq[uint32](W * H)       # (the driver's buffer)
var shown = 0
var readParts = 0

fakeDriver()
vulkanBackendOffscreen(0, 0)   # (the driver's buffer, not the image of its own RETRO_TEST_GPU_API=vulkan
                             # gives the harness's tests -- as CI runs this one: 0.99.8)
windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] = ("", nil, nil)
gpuRelays = GpuRelays(
  startGpu: proc (): bool = false,       # (no OpenGL here: Vulkan alone)
  gpuPixelsSize: proc (): tuple[w, h: int] = (W, H),
  gpuPixels: proc (rects: openArray[Rect]; read: GpuPixelReader): bool =
    readParts += read(cast[ptr UncheckedArray[uint32]](addr buffer[0]), W, W, H, rects).len
    inc shown
    true)

var news: Feed
var n = 0
view = proc () =
  label "Vulkan, read into the driver's buffer " & $n
  roundRect(rect(20, 60, 200, 80), 14, color(40, 120, 220))
  for i in feed(100, news):
    let r = place(available(), 30)
    drawLabel(r.x + 8, r.y + 6, "Row " & $i, color(20, 20, 20))

startApp("vk pixels", W, H)
setGpuApis([gaVulkan])
setGpuMode(gmGpu)
run(3)
check drawnWithGpu() and gpuApi() == gaVulkan, "Vulkan draws, with no window it knows (" & gpuDescription() & ")"
check shown > 0 and readParts > 0, "its frames read into the driver's buffer (" & $shown & " shown)"

proc same(): bool =
  let gpu = gpuSnapshot()
  if gpu.len != W * H: return false
  for i in 0 ..< W * H:
    if (buffer[i] and 0xFFFFFF'u32) != gpu[i]: return false
  true

check same(), "the driver's buffer holds the frame Vulkan drew"
let before = readParts
inc n
run(2)
check same() and readParts > before, "a change: what changed read again, the buffer as the frame"
scrollBy(news, 24)
run(2)
check same(), "scrolled: the same"

# (the CPU's frame: the same pixels)
let gpuFrame = gpuSnapshot()
setGpuMode(gmCpu)
invalidate()
run(2)
var differ = 0
for y in 0 ..< H:
  for x in 0 ..< W:
    if px(x, y) != gpuFrame[y * W + x]: inc differ
check differ <= W * H div 200, "the CPU draws the same frame (" & $differ & " pixels apart)"
echo "test_vkpixels: ", passed, " checks passed"
