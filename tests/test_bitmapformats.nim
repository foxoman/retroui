## Pictures in less memory (0.99): `bfRgb565` (two bytes a pixel) and `bfAlpha8` (one), drawn by
## the CPU and the GPU as an ARGB picture is, `decodeJpeg(format =)` packing as it decodes,
## `drawBitmapCover`.

import std/[os, times, strutils]
import retroui
import retroui/jpeg
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc near(a, b: uint32; d = 8): bool =
  for k in 0 .. 2:
    if abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)) > d: return false
  true

# ---- the formats themselves --------------------------------------------------------------------

for c in [0xFF000000'u32, 0xFFFFFFFF'u32, 0xFFFF0000'u32, 0xFF00FF00'u32, 0xFF0000FF'u32, 0xFF808080'u32,
          0xFF123456'u32]:
  doAssert near(argbOf565(rgb565Of(c)), c, 4), $c
check argbOf565(rgb565Of(0xFFFFFFFF'u32)) == 0xFFFFFFFF'u32 and argbOf565(0) == 0xFF000000'u32,
      "565: white and black exact, the rest within its rounding"
let src = newBitmap(40, 30)
for y in 0 ..< 30:
  for x in 0 ..< 40:
    src.px[y * 40 + x] = 0xFF000000'u32 or uint32(x * 6) shl 16 or uint32(y * 8) shl 8 or 0x40
src.changed()
let p565 = toFormat(src, bfRgb565)
check p565.format == bfRgb565 and p565.opaque and p565.px.len == 0 and p565.packed.len == 40 * 30 * 2 and
      bitmapBytes(p565) * 2 == bitmapBytes(src), "565: half the memory, nothing in px"
check near(p565.pixelOf(17, 11), src.px[11 * 40 + 17], 4), "565: a pixel read back"
let back = toFormat(p565, bfArgb32)
check back.px.len == 1200 and near(back.px[5], src.px[5], 4), "back to ARGB for the kit's other tools"
let shade = newBitmap(10, 10)
for i in 0 ..< 100: shade.px[i] = uint32(i * 2) shl 24 or 0xFFFFFF'u32
let a8 = toFormat(shade, bfAlpha8, ink = 0x204080)
check a8.packed.len == 100 and a8.packed[50] == 100 and a8.pixelOf(0, 5) == (100'u32 shl 24 or 0x204080'u32),
      "A8: the alpha kept, the ink its color, a quarter of the memory"
check toFormat(p565, bfRgb565) == p565, "the same format: the same picture"
block:
  # (0.99.7: each pixel read straight from its format -- `pixelOf` with a division for each one took
  # 43 ms for an 800 x 460 backdrop on a tablet): the same pixels as read one by one, see-through
  # ones over black too
  let wide = newBitmap(800, 460)
  for i in 0 ..< wide.px.len: wide.px[i] = uint32((i * 2654435761) and 0xFFFFFFFF)
  wide.changed()
  let t0 = cpuTime()
  let w565 = toFormat(wide, bfRgb565)
  let ms = (cpuTime() - t0) * 1000
  var same = true
  for y in countup(0, 459, 7):
    for x in countup(0, 799, 3):
      var p = wide.pixelOf(x, y)
      let a = p shr 24
      if a < 255:
        p = (((p shr 16 and 255) * a div 255) shl 16) or (((p shr 8 and 255) * a div 255) shl 8) or
            ((p and 255) * a div 255)
      if w565.pixelOf(x, y) != argbOf565(rgb565Of(p)): same = false
  check same, "800 x 460 to 565: each pixel as read one by one (" & formatFloat(ms, ffDecimal, 1) & " ms here)"
  let inkOther = toFormat(a8, bfAlpha8, ink = 0xFF0000)
  check inkOther.packed == a8.packed and inkOther.pixelOf(0, 5) == (100'u32 shl 24 or 0xFF0000'u32),
        "A8 with another ink: the same alpha"
  check toFormat(a8, bfArgb32).px[50] == (100'u32 shl 24 or 0x204080'u32), "A8 to ARGB: the ink at its alpha"

let big = newBitmap(400, 300)
for i in 0 ..< big.px.len: big.px[i] = 0xFF2060A0'u32
big.changed()
let big565 = toFormat(big, bfRgb565)

# ---- drawn by the CPU -----------------------------------------------------------------------------

fakeDriver()
startApp("Formats", W, H)
var which = 0
view = proc () =
  fill(rect(0, 0, W, H), Color(r: 255, g: 255, b: 255, a: 255))
  case which
  of 0: drawBitmap(rect(10, 10, 80, 60), src)
  of 1: drawBitmap(rect(10, 10, 80, 60), p565)
  of 2: drawBitmap(rect(10, 10, 100, 100), a8)
  of 3: drawBitmapCover(rect(200, 100, 60, 60), src)
  of 4:
    # (0.99.1: a packed picture drawn small -- its small copy --, turned, round)
    drawBitmap(rect(10, 10, 20, 15), big565)
    drawBitmapTurned(p565, 150, 60, 80, 60, 0.4)
    drawBitmapRound(p565, 300, 60, 30)
  else: discard
run(2)
let argbShot = pixels
which = 1
invalidate()
run(2)
var worst = 0
for y in 10 ..< 70:
  for x in 10 ..< 90:
    let a = argbShot[y * W + x]
    let b = pixels[y * W + x]
    for k in 0 .. 2: worst = max(worst, abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)))
check worst <= 4, "565 drawn twice its size: the ARGB picture's pixels within its rounding (" & $worst & ")"
which = 2
invalidate()
run(2)
# (row 5 of the mask, alpha 100: ink 0x204080 over white)
let want = (((0x20 * 100 + 255 * 155) div 255) shl 16) or (((0x40 * 100 + 255 * 155) div 255) shl 8) or
           ((0x80 * 100 + 255 * 155) div 255)
check near(px(12, 10 + 5 * 10 + 3), uint32(want), 2) and px(12, 12) == 0xFFFFFF,
      "A8: its ink mixed in by its alpha, nothing where it is clear"
which = 3
invalidate()
run(2)
check px(199, 130) == 0xFFFFFF and px(260, 130) == 0xFFFFFF and px(230, 99) == 0xFFFFFF and
      px(230, 160) == 0xFFFFFF and px(230, 130) != 0xFFFFFF,
      "drawBitmapCover: the square filled, nothing past it"
# (a 40 x 30 picture in a square: as tall as the square, its middle third across in it)
check near(px(230, 130), src.px[15 * 40 + 20], 12), "drawBitmapCover: its middle in the middle"

which = 4
invalidate()
run(3)
check near(px(15, 15), 0x2060A0'u32, 4) and px(150, 60) != 0xFFFFFF and px(300, 60) != 0xFFFFFF and
      px(300, 60 - 34) == 0xFFFFFF, "packed: drawn small (its small copy), turned and round"

# ---- decodeJpeg packing as it decodes ------------------------------------------------------------

let jpg = readFile(currentSourcePath().parentDir / "data" / "quad.jpg")
let full = decodeJpeg(jpg)
let small = decodeJpeg(jpg, format = bfRgb565)
check small.format == bfRgb565 and small.w == full.w and small.h == full.h and
      near(small.pixelOf(full.w div 3, full.h div 3), full.px[(full.h div 3) * full.w + full.w div 3], 4),
      "decodeJpeg(format = bfRgb565): the same picture in half the memory"
let half = decodeJpeg(jpg, scale = 2, format = bfRgb565)
check half.w == (full.w + 1) div 2, "with a scale too"
let mask = decodeJpeg(jpg, format = bfAlpha8)
let c0 = full.px[(full.h div 2) * full.w + full.w div 4]
let g = ((c0 shr 16 and 255) * 77 + (c0 shr 8 and 255) * 150 + (c0 and 255) * 29 + 128) shr 8
check mask.format == bfAlpha8 and abs(int(mask.packed[(full.h div 2) * full.w + full.w div 4]) - int(g)) <= 1,
      "decodeJpeg(format = bfAlpha8): its brightness"
let turned = decodeJpeg(readFile(currentSourcePath().parentDir / "data" / "quad-rotated.jpg"), format = bfRgb565)
let turnedFull = decodeJpeg(readFile(currentSourcePath().parentDir / "data" / "quad-rotated.jpg"))
check turned.w == turnedFull.w and near(turned.pixelOf(3, 3), turnedFull.px[3 * turnedFull.w + 3], 4),
      "a turned JPEG: turned, then packed"

# ---- drawn by the GPU: the CPU's pixels --------------------------------------------------------------

putEnv("RETRO_GPU", "1")
var egl: Egl
if egl.openOffscreen(W, H):
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
  for w in [1, 2]:
    which = w
    setGpuMode(gmCpu)
    invalidate()
    run(2)
    let cpu = pixels
    setGpuMode(gmGpu)
    invalidate()
    run(2)
    if drawnWithGpu():
      let gp = gpuSnapshot()
      var off = 0
      for y in 10 ..< 110:
        for x in 10 ..< 110:
          if not near(gp[y * W + x], cpu[y * W + x] and 0xFFFFFF'u32, 3): inc off
      check off == 0, (if w == 1: "565" else: "A8") & " on the GPU: the CPU's pixels (" & $off & " off)"
  setGpuMode(gmCpu)
else:
  echo "  (no OpenGL here: the GPU's frame not checked)"
echo "bitmapformats: ", passed, " checks passed"
