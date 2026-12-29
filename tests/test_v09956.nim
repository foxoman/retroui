## 0.99.56, from Daftar: a limit an app sets on the GPU's atlases (`gpuAtlasMost`), what is bigger than its atlas drawn
## from a texture of its own -- a picture and a line of the system's text were not drawn at all --, a window that
## empties one all the time let a step past the limit, and a picture made on the GPU (`pictureOnGpu`) right after a
## long rest with its words in it. With OpenGL, or the backend RETRO_TEST_GPU_API names.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/[frameprof, gpubackend]
import retroui/uirelays/[eglload, screen]
import harness

const
  FW = 1400                    # (a window wider than the least an atlas can be)
  FH = 1100

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer; iconLen: int) =
  l = ScreenLayout(width: FW, height: FH, scaleX: 1, scaleY: 1, uiScale: 100)
windowRelays.getWindowLayout = proc (): ScreenLayout =
  ScreenLayout(width: FW, height: FH, scaleX: 1, scaleY: 1, uiScale: 100)
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool = true

# (a system's own text, as a driver hands it out: a line as wide as it is asked -- 14 pixels a character)
systemLays = true
fontRelays.measureText = proc (f: Font; text: string): TextExtent = TextExtent(w: text.len * 14, h: 16)
fontRelays.renderText = proc (f: Font; text: string; fg: Color; px: var seq[uint32]): TextExtent =
  result = TextExtent(w: text.len * 14, h: 16)
  px.setLen(result.w * result.h)
  for y in 0 ..< result.h:
    for x in 0 ..< result.w:
      px[y * result.w + x] = if (x div 3 + y div 4) mod 3 == 0: 0'u32 else: 0xFFFFFFFF'u32

setGpuMode(gmCpu)
view = proc () = discard
startApp("atlases", FW, FH)
run(1)
putEnv("RETRO_GPU", "1")           # (a software GPU will do)

var egl: Egl
var generation = 0
if not directGpu:
  if not egl.openOffscreen(FW, FH):
    echo "0.99.56: no OpenGL here, its part left out"
    quit 0
  eglload.current = egl
  gpuRelays = GpuRelays(startGpu: proc (): bool = true, stopGpu: proc () = discard, swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name), gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = generation, gpuReady: proc (): bool = true)

proc atlasBytes(): int64 =
  for m in drawingMemory():
    if m.what == "GPU atlases": result += m.bytes

proc counted(name: string; frames: int; each: proc ()): seq[float] =
  ## (counter `name` in each of `frames` frames run)
  for i in 0 ..< frames:
    startTrace()
    let seen = (if lastFrames().len > 0: lastFrames()[^1].number else: 0)
    each()
    invalidate()
    run(1)
    var n = 0.0
    for f in lastFrames():
      if f.number <= seen: continue
      for c in f.counters:
        if c.name == name: n += c.value
    stopTrace()
    result.add n

# ---- a page full of ink ------------------------------------------------------------------------------------------

var
  shapes = 40
  shift = 0
  lines = true
proc page() =
  ## (shapes about 180 pixels a side, each its own; words between them)
  fill(rect(0, 0, FW, FH), color(250, 246, 236))
  for i in 0 ..< shapes:
    let x = float((i * 97) mod (FW - 190) + shift)
    let y = float((i * 61) mod (FH - 190))
    polygon([(x, y), (x + 180, y + 9 + float(i) * 1.3), (x + 171 - float(i) * 1.1, y + 180), (x + 6, y + 150)],
            color(uint8(40 + (i * 53) mod 180), uint8(90 + (i * 31) mod 120), uint8(60 + (i * 17) mod 160), 150))
    if lines and i mod 4 == 0:
      text(int(x) + 20, int(y) + 60, "Daftar " & $i & " notes", color(30, 60, 140), style(size = 1.0 + float(i mod 9) / 5))

proc draw(limit: (int, int); body: proc ()): seq[uint32] =
  gpuAtlasMost = limit
  view = body
  invalidate()
  run(3)
  gpuSnapshot()

proc apart(a, b: seq[uint32]; by = 0): int =
  ## (pixels more than `by` of 255 apart in a color)
  doAssert a.len == b.len and a.len == FW * FH, $a.len & " " & $b.len
  for i in 0 ..< a.len:
    for s in [0, 8, 16]:
      if abs(int((a[i] shr s) and 255) - int((b[i] shr s) and 255)) > by:
        inc result
        break

proc atlases(name: string) =
  echo name
  setGpuMode(gmGpu)
  (gpuStrips, gpuPathCover) = (false, false)        # (a shape's coverage in the atlas, as ink's is)
  gpuAtlasMost = (4096, 2048)
  view = page
  (shapes, shift, lines) = (40, 0, true)
  invalidate()
  run(2)
  check drawnWithGpu(), "the GPU draws: " & gpuDescription()
  trimDrawingAtRest(true)
  check atlasBytes() == 2 * 1024 * 1024, "at the start, 1024 and 512: 2 MB"

  # a page that does not fit
  let whole = draw((4096, 2048), page)
  check atlasBytes() > 4 * 1024 * 1024, "a page of ink: the atlas grown, " & $(atlasBytes() div 1024) & " KB"
  let small = draw((1024, 512), page)
  check atlasBytes() == 2 * 1024 * 1024, "a limit lowered while the app runs: the atlas smaller after the next frame"
  check apart(whole, small) == 0, "... and the page the same, pixel for pixel"
  trimDrawingAtRest(true)
  shift = 1
  let grown = counted("GPU atlas grown", 2, proc () = shift += 2)
  trimDrawingAtRest(true)
  let wiped = counted("GPU atlas wiped", 2, proc () = shift += 2)
  check grown == @[0.0, 0.0] and wiped[0] > 0, "at its limit it is emptied (" & $wiped & "), not grown"

  # what a limit is
  discard draw((3000, 1500), page)
  shapes = 300
  discard draw((3000, 1500), page)
  check atlasBytes() <= 2048 * 2048 + 1024 * 1024 * 4, "3000 and 1500: 2048 and 1024, the powers of two under them"
  discard draw((10, 0), page)
  check atlasBytes() == 2 * 1024 * 1024, "10 and 0: what an atlas starts with"
  shapes = 40

  # a window that needs more than its limit, all the time
  trimDrawingAtRest(true)
  gpuAtlasMost = (1024, 512)
  (shapes, lines) = (110, false)
  shift = 0
  let let1 = counted("GPU atlas let past its limit", 6, proc () = inc shift)
  var steps = 0.0
  for v in let1: steps += v
  check steps == 1 and let1[0] == 0, "emptied more than three times in two frames running: a step past its limit (" & $let1 & ")"
  let after = counted("GPU atlas wiped", 4, proc () = inc shift)
  check after == @[0.0, 0.0, 0.0, 0.0], "... and emptied no more"
  check atlasBytes() == 2048 * 2048 + 1024 * 1024, "... one step, no further"
  trimDrawingAtRest(true)
  let again = counted("GPU atlas wiped", 1, proc () = inc shift)
  check atlasBytes() == 2 * 1024 * 1024 and again[0] > 3, "a long rest: back at the app's limit"
  # (pictures made between frames empty it as they please: not the window's frames)
  trimDrawingAtRest(true)
  shapes = 12
  view = page
  invalidate()
  run(1)
  let made = counted("GPU atlas let past its limit", 5, proc () =
    shapes = 110
    discard pictureOnGpu(page)
    shapes = 12
    inc shift)
  check made == @[0.0, 0.0, 0.0, 0.0, 0.0], "pages made with pictureOnGpu do not count"
  (shapes, lines, shift) = (40, true, 0)

  # bigger than its atlas may be
  var wide: Icon
  (wide.w, wide.h) = (900, 30)
  wide.px.setLen(wide.w * wide.h)
  for y in 0 ..< wide.h:
    for x in 0 ..< wide.w: wide.px[y * wide.w + x] = 0xFF000000'u32 or uint32((x * 7 + y * 131) and 0xFFFFFF)
  var said = "\xE1\xA0\xA0"                          # (a letter the kit's fonts lack: the system's line)
  for i in 0 ..< 27: said.add "\xE1\xA0\xA0"
  proc big() =
    fill(rect(0, 0, FW, FH), color(255, 255, 255))
    text(20, 10, "Before", color(200, 0, 0))
    image(20, 40, wide)
    polygon([(10.0, 120.0), (1390.0, 100.0), (1300.0, 700.0), (30.0, 640.0)], color(40, 130, 80, 160))
    text(20, 760, said, color(0, 0, 160))
    text(20, 900, "After", color(200, 0, 0))
  let whole2 = draw((4096, 2048), big)
  let small2 = draw((1024, 512), big)
  check whole2[50 * FW + 700] == (wide.px[10 * 900 + 680] and 0xFFFFFF'u32), "a picture 900 wide"
  var ink = 0
  for y in 750 .. 790:
    for x in 1050 .. 1190:
      if small2[y * FW + x] != 0xFFFFFF'u32: inc ink
  check ink > 200, "a line of the system's text 1,176 wide, drawn to its end (" & $ink & ")"
  check apart(whole2, small2) == 0, "a picture, a shape and a line bigger than the atlas may be: all there, from textures of their own"

  # a picture made right after a long rest
  proc scene() =
    fill(rect(0, 0, FW, FH), color(250, 246, 236))
    text(30, 100, "Daftar 123 and more words", color(30, 60, 140))
    polygon([(400.0, 40.0), (560.0, 90.0), (430.0, 170.0)], color(40, 130, 80, 160))
    text(30, 300, "x" & said, color(0, 0, 0))
  let live = draw((4096, 2048), scene)
  for how in 0 .. 2:
    shapes = 90
    discard draw((4096, 2048), page)
    shapes = 40
    check atlasBytes() > 4 * 1024 * 1024, "the atlases grown"
    case how
    of 0: trimDrawingAtRest(true)
    of 1: dropDrawingCaches()
    else: trimDrawingAtRest(false)
    let pic = pictureOnGpu(scene)
    check pic != nil, "a picture made on the GPU, no frame drawn since"
    view = proc () = drawBitmap(rect(0, 0, FW, FH), pic)
    invalidate()
    run(2)
    let shown = gpuSnapshot()
    check apart(shown, live, 2) == 0, "... its words in it, after " & ["a long rest", "the memory was asked for", "a short one"][how]
  gpuAtlasMost = (4096, 2048)

atlases("---- " & (if directGpu: getEnv("RETRO_TEST_GPU_API") else: "OpenGL"))

# the GPU lost: everything made again, within the same limits
gpuAtlasMost = (1024, 512)
if directGpu:
  setGpuMode(gmCpu)
  run(1)
else: inc generation
atlases("---- once more, the GPU lost since")

echo "0.99.56: ", passed, " checks passed"
