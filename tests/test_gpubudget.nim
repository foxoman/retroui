## The GPU's room a frame (0.99.7): new pictures past `gpuUploadBudget` wait for the next frames --
## a placeholder meanwhile -- and the frames after draw them, the same pixels as all sent at once;
## a scrolled view's rows moved through one texture kept, not one made at each move. 0.99.9: a
## shape larger than the budget, resized every frame -- new every frame --, is drawn in every
## frame but the first (Dial's pill turning into a dial showed only its shadow). Off screen
## (EGL, or the backend RETRO_TEST_GPU_API names); skipped where there is no OpenGL.

import std/[os, math]
import retroui/uirelays/[eglload, screen]
import retroui
import retroui/[feed, frameprof]
import harness

putEnv("RETRO_GPU", "1")                 # (llvmpipe counts: it is what there is here)
var egl: Egl
if not directGpu and not egl.openOffscreen(W, H):
  echo "gpu budget tests skipped: no OpenGL here"
  quit 0
eglload.current = egl
gpuRelays = GpuRelays(
  startGpu: proc (): bool = true,
  stopGpu: proc () = discard,
  swapGpu: proc (): bool = true,
  gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
  gpuIsEs: proc (): bool = true,
  gpuGeneration: proc (): int = 0,
  gpuReady: proc (): bool = true,
  gpuBufferAge: proc (): int = 1,
  swapGpuDamage: proc (rects: openArray[Rect]): bool = true)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
var pics: seq[Bitmap]
for k in 0 ..< 12:
  let b = newBitmap(150, 100)
  for i in 0 ..< b.px.len: b.px[i] = 0xFF000000'u32 or ((uint32(i + k * 977) * 2654435761'u32) shr 8)
  changed(b)
  pics.add b
var news: Feed
var page = 0
var grow = 0
var plain = false
view = proc () =
  if page == 2:
    # (two discs resized: masks new every frame; the first always goes, the second is past the
    # budget -- Dial's pill turning into a dial)
    grow = ui.frameNo mod 40                   # (new sizes every frame drawn, as an animation's)
    # (shapes the GPU makes a mask for: `discs` -- a `disc` alone is its shader's, 0.99.9)
    if plain:
      disc(130, 200, 100 + float(grow), color(200, 0, 0))
      disc(380, 200, 90 + float(grow), color(0, 160, 0))
    else:
      discs([(130.0, 200.0)], 100 + float(grow), color(200, 0, 0))
      discs([(380.0, 200.0)], 90 + float(grow), color(0, 160, 0))
  elif page == 0:
    for k in 0 ..< 12:
      drawBitmap(rect(10 + (k mod 4) * 155, 10 + (k div 4) * 105, 150, 100), pics[k])
  else:
    for i in feed(200, news):
      let r = place(available(), 40)
      roundRect(r, 8, color(240, 240, 250))
      drawLabel(r.x + 12, r.y + 10, "Row " & $i, color(20, 20, 20))

proc fresh() =
  ## (the GPU started again: nothing of the pictures on it)
  setGpuMode(gmCpu)
  run(1)
  setGpuMode(gmGpu)

startApp("gpu budget", W, H)
setGpuMode(gmGpu)
run(3)
doAssert drawnWithGpu(), "the GPU draws"

gpuUploadBudget = 0
fresh()
run(1)
let whole = gpuSnapshot()
gpuUploadBudget = 3 * 150 * 100              # (three pictures a frame)
fresh()
startFrameReport()
let t0 = ticks
discard beginFrame()
view()
endFrame()
let first = gpuSnapshot()
check first != whole, "past the budget: the first frame holds pictures back (placeholders)"
var frames = 1
while gpuSnapshot() != whole and frames < 10:
  discard beginFrame()
  view()
  endFrame()
  inc frames
check gpuSnapshot() == whole, "the frames after draw them: the same pixels as all sent at once (" & $frames &
      " frames)"
check frames >= 3, "...over several frames, three pictures a frame (" & $frames & ")"
var held = 0.0
for f in lastFrames():
  for c in f.counters:
    if c.name == "GPU uploads held for the next frame": held += c.value
check held >= 9, "the pictures held counted (" & $held & ")"
ticks = t0 + 1000

# (a scrolled view's rows: one texture kept for their moves)
page = 1
gpuUploadBudget = 384 * 1024
invalidate()
run(3)
startFrameReport()
for d in [8, 8, 16, -8, 24, -16, 8, 32, 8, -24]:
  scrollBy(news, d)
  run(1)
var made, moved = 0.0
for f in lastFrames():
  for c in f.counters:
    if c.name == "GPU move texture made": made += c.value
    if c.name == "GPU views moved": moved += c.value
check moved >= 5 and made <= 1, "ten moves, one texture made for them (" & $made & " made, " & $moved & " moved)"
stopFrameReport()

# (a shape past the budget, resized every frame: drawn from the second frame on)
page = 2
gpuUploadBudget = 2000
proc drawnFrames(): int =
  for f in 0 ..< 8:
    run(1)
    let s = gpuSnapshot()
    var red, green = 0
    for p in s:
      if (p and 0xFFFFFF'u32) == 0x00A000'u32: inc green
      if (p and 0xFFFFFF'u32) == 0xC80000'u32: inc red
    let (r1, r2) = (100.0 + float(grow), 90.0 + float(grow))
    if float(red) >= 0.95 * PI * r1 * r1 and float(green) >= 0.95 * PI * r2 * r2: inc result
fresh()
let drawnIn = drawnFrames()
stopFrameReport()
check drawnIn >= 7, "two shapes past the budget, resized every frame: both drawn in " & $drawnIn &
      " of 8 frames"
# (0.99.9: discs drawn by their shader -- no mask to send: none held back, with no budget at all)
plain = true
gpuUploadBudget = 1
fresh()
let plainIn = drawnFrames()
check plainIn == 8, "discs resized every frame with no budget: drawn in " & $plainIn & " of 8 frames"
plain = false
gpuUploadBudget = 384 * 1024
echo "test_gpubudget: ", passed, " checks passed"
