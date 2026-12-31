## 0.99.24: less memory, less sent to the GPU, quicker on the processor. FreeSans not unpacked at
## every start for its line's height (a table of the built-in faces' numbers, held to the fonts
## here), a face unpacked ahead let go of when not wanted; a turned or resized picture's row four
## pixels at a time (the very values of the loop it stands for); a shape that changes every frame
## drawn by rows of four on the GPU -- only its edges' coverage sent --, the same pixels as its
## whole mask; the OpenGL programs and Vulkan's incremental present behind switches.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math, random]
import retroui
import retroui/[typeset, ttf, unpacking, simdkit, gpubackend, vulkan, switches]
import retroui/uirelays/screen
import harness

proc rand32(r: var Rand): uint32 =
  ## (a random 32-bit pixel, of two 16-bit halves: `int(high(uint32))` does not fit a 32-bit
  ## program's int -- 0.99.33, the nightly 32-bit run's)
  (uint32(r.rand(0xFFFF)) shl 16) or uint32(r.rand(0xFFFF))

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- the built-in faces' lines, without unpacking them ----------------------------------------------

block:
  var held = false
  for (id, bytes) in fontsHeld():
    if id == fSans: held = true
  check not held, "FreeSans not unpacked at the start: its line's height from the table"
  var same = true
  var said = ""
  for id in fSans .. fMonoBoldItalic:
    let f = face(id)
    let m = builtinLines[id]
    if f.unitsPerEm != int(m.upem) or f.ascent != int(m.ascent) or f.descent != int(m.descent) or
       f.lineGap != int(m.gap):
      same = false
      said.add $id & " "
  check same, "...the table holds the fonts' own numbers (head, hhea), every face " & said

block:
  let t = unpackSoon("not packed")
  forgetUnpacked(t)
  check unpacked(t) == "", "a face unpacked ahead and let go of: nothing kept, nothing handed out"

# ---- a turned or resized picture's row, four at a time: the loop's own values ------------------------

proc mixPx(a, b, t: uint32): uint32 =
  let u = 256'u32 - t
  let rb = ((a and 0xFF00FF'u32) * u + (b and 0xFF00FF'u32) * t) shr 8
  let ag = (((a shr 8) and 0xFF00FF'u32) * u + ((b shr 8) and 0xFF00FF'u32) * t) shr 8
  (rb and 0xFF00FF'u32) or ((ag and 0xFF00FF'u32) shl 8)

proc blend(q, c, a: uint32): uint32 =
  let na = 255'u32 - a
  var rb = (c and 0xFF00FF'u32) * a + (q and 0xFF00FF'u32) * na + 0x800080'u32
  rb = ((rb + ((rb shr 8) and 0xFF00FF'u32)) shr 8) and 0xFF00FF'u32
  var ag = (((c shr 8) and 0xFF'u32) or 0xFF0000'u32) * a + ((q shr 8) and 0xFF00FF'u32) * na + 0x800080'u32
  ag = ((ag + ((ag shr 8) and 0xFF00FF'u32)) shr 8) and 0xFF00FF'u32
  rb or (ag shl 8)

proc mixed(q00, q10, q01, q11, tx, ty: uint32; opaque: bool): uint32 =
  ## (0.99.60: the color between four pixels: each by its part of 256 and its alpha, where they are not equally clear)
  let (a00, a10, a01, a11) = (q00 shr 24, q10 shr 24, q01 shr 24, q11 shr 24)
  if opaque or (a00 == a10 and a00 == a01 and a00 == a11):
    return mixPx(mixPx(q00, q10, tx), mixPx(q01, q11, tx), ty)
  let k = (tx * ty + 128) div 256
  let w = [(256 - tx - ty + k) * a00, (tx - k) * a10, (ty - k) * a01, k * a11]
  let sum = w[0] + w[1] + w[2] + w[3]
  if sum == 0: return 0
  for sh in [16, 8, 0]:
    var c = sum div 2
    for i, q in [q00, q10, q01, q11]: c += ((q shr sh) and 255) * w[i]
    result = (result shl 8) or (c div sum)

proc onePx(d: var uint32; q00, q10, q01, q11, tx, ty: uint32; opaque: bool; al: uint32) =
  var a: uint32
  if opaque: a = 255
  else:
    if ((q00 or q10 or q01 or q11) shr 24) == 0: return
    let a0 = (q00 shr 24) * (256 - tx) + (q10 shr 24) * tx
    let a1 = (q01 shr 24) * (256 - tx) + (q11 shr 24) * tx
    a = (a0 * (256 - ty) + a1 * ty) shr 16
  let col = mixed(q00, q10, q01, q11, tx, ty, opaque)
  if al < 255: a = a * al div 255
  if a > 0: d = if a >= 255: col or 0xFF000000'u32 else: blend(d, col, a)

block:
  var rng = initRand(2024)
  var pic = newSeq[uint32](40 * 30)
  for p in pic.mitems: p = rng.rand32()
  var differ = 0
  for trial in 0 ..< 400:
    let n = 1 + rng.rand(37)
    let (sx, sy, sw, sh) = (int32(rng.rand(5)), int32(rng.rand(4)), int32(20 + rng.rand(14)), int32(12 + rng.rand(13)))
    let uq = int32(rng.rand(sw * 65536)) - 30000
    let vq = int32(rng.rand(sh * 65536)) - 30000
    let duq = int32(rng.rand(120000)) - 60000
    let dvq = int32(rng.rand(120000)) - 60000
    let opaque = trial mod 3 == 0
    let al = [255'u32, 200, 77, 1][trial mod 4]
    var got = newSeq[uint32](n)
    for p in got.mitems: p = rng.rand32()
    var want = got
    turnedRow(addr got[0], n, addr pic[0], 40, sx, sy, sw, sh, uq, vq, duq, dvq, int32(ord(opaque)), al)
    for i in 0 ..< n:
      let u = uq + int32(i) * duq
      let v = vq + int32(i) * dvq
      let iu = clamp(ashr(u, 16), 0, sw - 1)
      let jv = clamp(ashr(v, 16), 0, sh - 1)
      let iu1 = clamp(ashr(u, 16) + 1, 0, sw - 1)
      let jv1 = clamp(ashr(v, 16) + 1, 0, sh - 1)
      let r0 = (sy + jv) * 40 + sx
      let r1 = (sy + jv1) * 40 + sx
      onePx(want[i], pic[r0 + iu], pic[r0 + iu1], pic[r1 + iu], pic[r1 + iu1],
            uint32(ashr(u, 8) and 255), uint32(ashr(v, 8) and 255), opaque, al)
    for i in 0 ..< n:
      if got[i] != want[i]: inc differ
  check differ == 0, "a turned picture's row, four at a time: the loop's very values (" & $differ & " differ)"

type TCol = object
  ex: float32
  i0, i1: int32
  tx: uint32

block:
  var rng = initRand(99)
  var pic = newSeq[uint32](32 * 8)
  for p in pic.mitems: p = rng.rand32()
  var differ = 0
  for trial in 0 ..< 300:
    let n = 1 + rng.rand(29)
    var cols = newSeq[TCol](n)
    for c in cols.mitems:
      c.i0 = int32(rng.rand(30))
      c.i1 = c.i0 + int32(rng.rand(1))
      c.tx = uint32(rng.rand(256))
      c.ex = 5
    let ty = uint32(rng.rand(256))
    let opaque = trial mod 4 == 0
    let al = [255'u32, 128, 3][trial mod 3]
    let r0 = rng.rand(6)
    var got = newSeq[uint32](n)
    for p in got.mitems: p = rng.rand32()
    var want = got
    uprightRow(addr got[0], n, addr pic[r0 * 32], addr pic[(r0 + 1) * 32], addr cols[0], ty, int32(ord(opaque)), al)
    for i in 0 ..< n:
      let c = cols[i]
      onePx(want[i], pic[r0 * 32 + c.i0], pic[r0 * 32 + c.i1], pic[(r0 + 1) * 32 + c.i0],
            pic[(r0 + 1) * 32 + c.i1], c.tx, ty, opaque, al)
    for i in 0 ..< n:
      if got[i] != want[i]: inc differ
  check differ == 0, "a resized picture's row, four at a time: the loop's very values (" & $differ & " differ)"

# ---- the switches ------------------------------------------------------------------------------------

block:
  setGpuStrips(false)
  check getEnv("RETRO_GPU_STRIPS") == "0", "setGpuStrips(false): $RETRO_GPU_STRIPS=0"
  setGpuStrips(true)
  setGlPrograms(false)
  check getEnv("RETRO_GL_PROGRAMS") == "0", "setGlPrograms(false): $RETRO_GL_PROGRAMS=0"
  setGlPrograms(true)
  setVulkanIncremental(false)
  check getEnv("RETRO_VULKAN_INCREMENTAL") == "0", "setVulkanIncremental(false): $RETRO_VULKAN_INCREMENTAL=0"
  setVulkanIncremental(true)

# ---- a shape that changes every frame: its edges alone sent, the same pixels ---------------------------

if not vulkanReady():
  echo "  (no Vulkan here: strips not checked -- ", vulkanError(), ")"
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
  var shown = true
  view = proc () =
    fill(rect(0, 0, W, H), color(250, 250, 248))
    if not shown: return
    for i in 0 ..< 6:
      let cx = 70.0 + float(i mod 3) * 180
      let cy = 90.0 + float(i div 3) * 170
      var pts: seq[(float, float)]
      for k in 0 ..< 48:
        let t = float(k) / 48 * 2 * PI
        let r = 55 + 14 * sin(3 * t + float(i)) + 7 * cos(5 * t - float(i))
        pts.add (cx + r * cos(t), cy + r * sin(t))
      polygon(pts, color(uint8(40 + i * 30), 120, 200, uint8(if i mod 2 == 0: 255 else: 150)))
  startApp("strips", W, H)
  gpuPathCover = false        # (0.99.36: by strips, not covered by the GPU)
  setGpuApis([gaVulkan])
  setGpuMode(gmGpu)
  invalidate()
  run(2)
  check drawnWithGpu() and gpuApi() == gaVulkan, "Vulkan draws (" & gpuDescription() & ")"
  let strips = gpuSnapshot()
  shown = false
  invalidate()
  run(2)
  # (drawn again: each one seen before, its whole mask now -- as before 0.99.24)
  gpuStrips = false
  shown = true
  invalidate()
  run(2)
  let whole = gpuSnapshot()
  var differ = 0
  for i in 0 ..< min(strips.len, whole.len):
    if strips[i] != whole[i]: inc differ
  check strips.len == W * H and whole.len == W * H and differ == 0,
        "shapes not drawn before by strips -- their edges alone sent --: the pixels of their whole masks (" &
        $differ & " differ)"
  gpuStrips = true
  gpuPathCover = true
  setGpuMode(gmCpu)

echo "test_v09924: ", passed, " checks passed"
