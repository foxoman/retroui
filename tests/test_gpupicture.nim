## A picture of the window made by the GPU (0.99.52, from Daftar: `pictureOnGpu`): what is drawn into it
## the same, to the pixel, as drawn on the screen -- text, shapes, a photo, a rounded one, a gradient --,
## its colours the right way round, its rows the right way up, drawn with `drawBitmap` and over a mesh;
## drawn again in its place; let go of. RETRO_TEST_GPU_API=vulkan: Vulkan's, off the screen; else
## OpenGL ES 3 where EGL is.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math]
import retroui
import retroui/gpubackend
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let pic = newBitmap(64, 48)
for y in 0 ..< 48:
  for x in 0 ..< 64: pic.px[y * 64 + x] = 0xFF000000'u32 or uint32(x * 4) shl 16 or uint32(y * 5) shl 8 or 0x10
changed(pic)

var hue = 0
proc scene() =
  fill(rect(0, 0, W, H), color(250, 246, 236))
  gradientFill(rect(20, 20, 200, 60), color(220, 40, 20), color(20, 60, 200))
  text(30, 100, "Daftar 123", color(uint8(30 + hue), 60, 140))
  roundRect(rect(240, 30, 120, 90), 18, color(200, 90, 40))
  polygon([(400.0, 40.0), (560.0, 90.0), (430.0, 170.0)], color(40, 130, 80, 160))
  drawBitmap(rect(40, 200, 64, 48), pic)
  drawBitmap(rect(140, 200, 160, 120), pic, 16)
  thickLine(330, 220, 600, 440, 5, color(180, 20, 60))

var shown = 0
var kept: Bitmap
view = proc () =
  case shown
  of 0: scene()
  of 1:
    fill(rect(0, 0, W, H), color(0, 0, 0))
    if kept != nil: drawBitmap(rect(0, 0, W, H), kept)
  else:
    fill(rect(0, 0, W, H), color(0, 0, 0))
    let (w, h) = (float(W), float(H))
    if kept != nil:
      drawBitmapMesh(kept, 2, 1, [(0.0, 0.0), (w / 2, 0.0), (w, 0.0), (0.0, h), (w / 2, h), (w, h)],
                     [(0.0, 0.0), (w / 2, 0.0), (w, 0.0), (0.0, h), (w / 2, h), (w, h)])

fakeDriver()
startApp("GPU picture", W, H)
run()
check pictureOnGpu(scene) == nil, "nil while the processor draws"

putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu:
  if not egl.openOffscreen(W, H):
    echo "test_gpupicture ok (no OpenGL here: ", passed, " checks)"
    quit 0
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
setGpuMode(gmGpu)
invalidate()
run()
run()
check drawnWithGpu(), "the GPU draws: " & gpuDescription()
let live = gpuSnapshot()
check live.len == W * H, "read back"

# (OpenGL dithers what it draws on the screen, not into a texture; Vulkan both, the dots the other way round where the
# frame is drawn upright or turned)
let near = if gpuApi() == gaVulkan and getEnv("RETRO_VULKAN_UPRIGHT") != "1" and getEnv("RETRO_VULKAN_TURN") in ["", "0"]: 0 else: 6
proc far(a, b: seq[uint32]): tuple[most, n: int] =
  for i in 0 ..< min(a.len, b.len):
    var d = 0
    for s in [0, 8, 16]: d = max(d, abs(int((a[i] shr s) and 255) - int((b[i] shr s) and 255)))
    result.most = max(result.most, d)
    if d > near: inc result.n

# (0.99.53: by way of a texture aside too, as Metal, Direct3D, WebGPU and OpenGL ES 2 make it)
for aside in [false, true]:
  gpuPictureAside = aside
  hue = 0
  echo (if aside: "a texture aside:" else: "straight:")
  kept = pictureOnGpu(scene)
  check kept != nil and kept.w == W and kept.h == H and kept.px.len == 0, "made, held by the GPU alone"
  check gpuHolds(kept), "the GPU holds it"
  for way in 1 .. 2:
    shown = way
    invalidate()
    run()
    let f = far(live, gpuSnapshot())
    check f.n == 0, (if way == 1: "drawn as a bitmap" else: "drawn over a mesh") & ": the live frame's pixels (" & $f.n &
          " apart, " & $f.most & " at most)"
  hue = 180
  let first = kept
  kept = pictureOnGpu(scene, kept)
  check kept == first and gpuHolds(kept), "drawn again in its place"
  invalidate()
  run()
  check far(live, gpuSnapshot()).n > 40, "the words' new colour in it"
  shown = 0
  invalidate()
  run()
  let again = gpuSnapshot()
  shown = 2
  invalidate()
  run()
  check far(again, gpuSnapshot()).n == 0, "... and only that"
  gpuLetGo(kept)
  check not gpuHolds(kept), "let go of"
  invalidate()
  run()
  check (gpuSnapshot()[W * H div 2] and 0xFFFFFF) == 0, "drawn no more"
echo "test_gpupicture ok (", passed, " checks)"
