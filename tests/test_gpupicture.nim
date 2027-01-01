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
from retroui/gfx {.all.} import fxSpare, fxSpareFree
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

# ---- a part of the window, and smaller (0.99.61, from Daftar) -----------------------------------------------------
hue = 0
shown = 0
invalidate()
run()
let whole = gpuSnapshot()
proc shot(b: Bitmap): seq[uint32] =
  ## (its pixels: drawn a pixel for a pixel at the window's corner)
  let was = view
  view = proc () =
    fill(rect(0, 0, W, H), color(0, 0, 0))
    drawBitmap(rect(0, 0, b.w, b.h), b)
  invalidate()
  run()
  let f = gpuSnapshot()
  view = was
  for y in 0 ..< b.h:
    for x in 0 ..< b.w: result.add f[y * W + x]
proc mean(at: Rect; w, h: int): seq[uint32] =
  ## (the live frame's part `at` made `w` x `h`: each pixel the mean of what it stands for)
  for y in 0 ..< h:
    for x in 0 ..< w:
      let (x0, x1) = (at.x.float + x.float * at.w.float / w.float, at.x.float + (x + 1).float * at.w.float / w.float)
      let (y0, y1) = (at.y.float + y.float * at.h.float / h.float, at.y.float + (y + 1).float * at.h.float / h.float)
      var c: array[3, float]
      var all = 0.0
      for py in int(y0) ..< min(H, int(ceil(y1 - 1e-6))):
        for px in int(x0) ..< min(W, int(ceil(x1 - 1e-6))):
          let part = (min(x1, px.float + 1) - max(x0, px.float)) * (min(y1, py.float + 1) - max(y0, py.float))
          for k in 0 .. 2: c[k] += part * float((whole[py * W + px] shr (k * 8)) and 255)
          all += part
      var v = 0'u32
      for k in 0 .. 2: v = v or uint32(clamp(int(c[k] / all + 0.5), 0, 255)) shl (k * 8)
      result.add v
proc parted(a, b: seq[uint32]; most: int): int =
  for i in 0 ..< a.len:
    for s in [0, 8, 16]:
      if abs(int((a[i] shr s) and 255) - int((b[i] shr s) and 255)) > most:
        inc result
        break
for (aside, part) in [(false, 1024), (true, 1024), (false, 130), (true, 130)]:
  gpuPictureAside = aside
  gpuPicturePart = part
  echo (if aside: "a texture aside" else: "straight"), ", parts of ", part, " pixels:"
  let area = rect(130, 30, 250, 260)
  let some = pictureOnGpu(scene, area = area)
  check some != nil and some.w == area.w * pxScale and some.h == area.h * pxScale, "a part of the window: as big as it"
  let there = shot(some)
  var off = 0
  for y in 0 ..< some.h:
    for x in 0 ..< some.w:
      let (a, b) = (there[y * some.w + x], whole[(area.y + y) * W + area.x + x])
      var d = 0
      for s in [0, 8, 16]: d = max(d, abs(int((a shr s) and 255) - int((b shr s) and 255)))
      if d > max(near, 1): inc off
  check off == 0, "... its pixels the window's there (" & $off & " apart)"
  gpuLetGo(some)
  for scale in [0.5, 0.75, 0.3, 0.25]:
    let before = gpuPictureBytes().all
    let small = pictureOnGpu(scene, scale = scale)
    check small != nil and small.w == int(round(W.float * scale)) and small.h == int(round(H.float * scale)), "at " & $scale & ": its size"
    let took = gpuPictureBytes().all - before
    if scale == 0.5: check took * 4 == W * H * 4, "... a quarter of the memory (" & $(took div 1024) & " KB)"
    let n = parted(shot(small), mean(rect(0, 0, W, H), small.w, small.h), (if scale in [0.5, 0.25]: max(3, near + 1) else: 60))
    check n * 1000 <= small.w * small.h, "... each pixel the mean of what it stands for (" & $n & " of " & $(small.w * small.h) & " further)"
    gpuLetGo(small)
  if part == 130:
    # (0.99.62, from Daftar: the whole window in parts too, no texture of its size made and kept beside it)
    fxSpareFree()
    let small = pictureOnGpu(proc () =
      fill(rect(0, 0, W, H), color(250, 246, 236))
      text(30, 100, "Daftar 123", color(30, 60, 140)), scale = 0.5)
    var most = 0
    for sp in fxSpare: most = max(most, sp.w * sp.h)
    check small != nil and most in 1 ..< W * H div 2, "the whole window in parts: none of its size left behind (" & $most & " pixels)"
    gpuLetGo(small)
  # (0.99.62: read back: the same pixels, and made smaller on the way)
  let kept = pictureOnGpu(scene)
  let back = pixelsBack(kept)
  check back != nil and back.w == kept.w and back.h == kept.h and parted(back.px, whole, 1) == 0, "its pixels read back"
  let less = pixelsBack(kept, w = W div 2)
  check less.w == W div 2 and less.h == H div 2 and
        parted(less.px, mean(rect(0, 0, W, H), less.w, less.h), max(3, near + 1)) * 1000 <= less.w * less.h, "... at half the size"
  gpuLetGo(kept)
  check pixelsBack(kept) == nil, "... none of one let go of"
  let both = pictureOnGpu(scene, area = area, scale = 0.5)
  check both.w == area.w div 2 and both.h == area.h div 2 and
        parted(shot(both), mean(area, both.w, both.h), max(3, near + 1)) * 1000 <= both.w * both.h, "a part, at half its size"
  gpuLetGo(both)
  # (a rounded clip and a blur read what is round them)
  proc cut() =
    scene()
    masked(rect(60, 60, 300, 200), 24): fill(rect(40, 40, 400, 300), color(90, 30, 140))
  view = cut
  invalidate()
  run()
  let live2 = gpuSnapshot()
  let clipped = pictureOnGpu(cut, area = area)
  let got = shot(clipped)
  off = 0
  for y in 0 ..< clipped.h:
    for x in 0 ..< clipped.w:
      for s in [0, 8, 16]:
        if abs(int((got[y * clipped.w + x] shr s) and 255) - int((live2[(area.y + y) * W + area.x + x] shr s) and 255)) > max(near, 1):
          inc off
          break
  check off == 0, "a rounded clip in it (" & $off & " apart)"
  gpuLetGo(clipped)
  view = proc () = scene()
gpuPictureAside = false
gpuPicturePart = 1024

# ---- kept without being drawn -------------------------------------------------------------------------------------
block:
  let ahead = pictureOnGpu(scene, scale = 0.5)
  let other = pictureOnGpu(scene, scale = 0.5)
  gpuKeep(ahead)
  check gpuKept(ahead) and not gpuKept(other), "one kept, one not"
  for _ in 0 ..< 200:
    invalidate()
    run()
  check gpuHolds(ahead) and not gpuHolds(other), "200 frames undrawn: the kept one is there, the other given back"
  check gpuPictureBytes().kept == ahead.w * ahead.h * 4, "... and counted"
  gpuTextureBudget = ahead.w * ahead.h * 4 * 5 div 2
  let a = pictureOnGpu(scene, scale = 0.5)
  let b = pictureOnGpu(scene, scale = 0.5)
  gpuKeep(a)
  for _ in 0 ..< 40:
    invalidate()
    run()
  check gpuHolds(ahead) and gpuHolds(a) and not gpuHolds(b), "over the budget: the others go first"
  let c = pictureOnGpu(scene, scale = 0.5)
  gpuKeep(c)
  for _ in 0 ..< 40:
    invalidate()
    run()
  check not gpuHolds(ahead) and gpuHolds(a) and gpuHolds(c), "... the kept alone over it: the oldest of them"
  dropDrawingCaches(keptToo = false)
  check gpuHolds(a) and gpuHolds(c), "memory short, all else let go of: they stay"
  dropDrawingCaches()
  check not gpuHolds(a) and not gpuHolds(c) and not gpuKept(a), "... still short: they go, and it says so"
  let d = pictureOnGpu(scene)
  gpuKeep(d)
  gpuKeep(d, false)
  for _ in 0 ..< 200:
    invalidate()
    run()
  check not gpuHolds(d), "kept no more: given back as any"
echo "test_gpupicture ok (", passed, " checks)"
