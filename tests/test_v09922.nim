## 0.99.22: less memory, fewer copies, faster. Pictures kept as ETC2 blocks (`retroui/etc2`, KTX
## files) -- decoded the GPU's way, drawn by the GPU as they are; a font's styles read when first
## used; the file system's times and room on a local disk answered at once; a Lottie's and a 2D
## canvas's strokes made with nothing allocated, a gradient's shape and a clipped group drawn by the
## GPU beside the rest (test_canvasgpu); a video's pictures copied a word at a time, and taken as
## dma-bufs where the decoder can (`setDmabufVideo`); a system monitor's numbers written in place.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, math, times, hashes, dynlib]
import retroui/uirelays/[eglload, screen]
import retroui
import retroui/[etc2, etc2dec, imaging, ttf, typeset, background, sysmon, lottie, gfx,
                mediagst, videotexture, glapi]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let here = currentSourcePath().parentDir
let tmp = getTempDir() / "retro-v09922"
createDir(tmp)

# (the version said alike everywhere: test_v09920 -- 0.99.23: not this release's alone, which failed
# the next's)

# ---- ETC2: made, read, kept ------------------------------------------------------------------------

proc picture(w, h: int; alpha = false): Bitmap =
  ## (an icon-like picture: soft shapes, edges, a gradient)
  result = newBitmap(w, h)
  for y in 0 ..< h:
    for x in 0 ..< w:
      let d = hypot(float(x - w div 2), float(y - h div 2)) / float(w div 2)
      let r = uint32(clamp(255 * (1 - d), 0, 255))
      let g = uint32(x * 255 div max(1, w - 1))
      let b = uint32(if (x div 8 + y div 8) mod 2 == 0: 200 else: 40)
      let a = if alpha: uint32(clamp(300 * (1 - d), 0, 255)) else: 255'u32
      result.px[y * w + x] = (a shl 24) or (r shl 16) or (g shl 8) or b
  result.opaque = not alpha
  changed(result)

proc psnr(a, b: Bitmap; alpha = false): float =
  var se = 0.0
  var n = 0
  for i in 0 ..< a.px.len:
    for sh in (if alpha: @[0, 8, 16, 24] else: @[0, 8, 16]):
      let d = float(int((a.px[i] shr sh) and 255) - int((b.px[i] shr sh) and 255))
      se += d * d
      inc n
  if se == 0: return 99.0
  10 * log10(255.0 * 255.0 / (se / float(n)))

block:
  check etc2Bytes(64, 64, false) == 64 * 64 div 2 and etc2Bytes(64, 64, true) == 64 * 64 and
        etc2Bytes(5, 7, false) == 2 * 2 * 8, "ETC2's size: half a byte a pixel, a byte with alpha, in whole blocks"
  let p = picture(128, 96)
  let e = etc2Of(p)
  check e.format == bfEtc2 and e.packed.len == 128 * 96 div 2 and e.px.len == 0,
        "an opaque picture made ETC2: its blocks alone, an eighth of its pixels' memory"
  let back = toFormat(e, bfArgb32)
  let db = psnr(p, back)
  check back.w == 128 and back.h == 96 and db > 30, "...read back as pixels: " & formatFloat(db, ffDecimal, 1) & " dB"
  let pa = picture(64, 64, alpha = true)
  let ea = etc2Of(pa)
  let dba = psnr(pa, toFormat(ea, bfArgb32), alpha = true)
  check ea.format == bfEtc2Alpha and ea.packed.len == 64 * 64 and dba > 28,
        "a see-through one with EAC alpha: a byte a pixel, " & formatFloat(dba, ffDecimal, 1) & " dB"
  let k = ktxBytes(e)
  check isKtx(k) and not isKtx("\x89PNG\r\n\x1a\n"), "a KTX file made of it, known by its start"
  let r = readKtx(k)
  check r != nil and r.format == bfEtc2 and r.w == 128 and r.h == 96 and r.packed == e.packed,
        "...read again: the same blocks"
  writeFile(tmp / "icon.ktx", k)
  let lp = loadPicture(tmp / "icon.ktx")
  check lp != nil and lp.w == 128 and lp.h == 96, "loadPicture reads a .ktx"
  let fb = pictureFromBytes(k)
  check fb != nil and fb.w == 128, "...and pictureFromBytes its bytes"
  # (the decoder against blocks of every mode -- individual, differential, T, H, planar -- made at
  # random: each pixel its block's, read again the same)
  var blocks = newSeq[byte](8 * 64)
  var s = 12345'u32
  for i in 0 ..< blocks.len:
    s = s * 1664525'u32 + 1013904223'u32
    blocks[i] = byte(s shr 24)
  var px: seq[uint32]
  etc2Decode(32, 32, blocks, false, px)
  var one: array[16, uint32]
  var same = true
  for bi in 0 ..< 64:
    var blk = 0'u64
    for j in 0 ..< 8: blk = (blk shl 8) or uint64(blocks[bi * 8 + j])
    colorBlock(blk, one)
    let bx = (bi mod 8) * 4
    let by = (bi div 8) * 4
    for j in 0 ..< 16:
      if px[(by + j div 4) * 32 + bx + j mod 4] != one[j]: same = false
  check same and px.len == 32 * 32, "64 blocks at random decoded whole, each the same as alone"

# ---- a font's styles read when first used ------------------------------------------------------------

block:
  let serif = readFile(here / "data" / "fonts" / "FreeSerif-KernOnly.ttf")
  let fb = fontBytes(serif)
  check fontReadable(fb) and fontFamily(fb).len > 0, "a font file readable, its family read from its names alone (" &
        fontFamily(fb) & ")"
  check not fontReadable(fontBytes("not a font at all, not even close")), "...a file that is not one, not"
  var refused = false
  try: setUserFont(serif, bold = "garbage, not a font")
  except FontError: refused = true
  check refused, "a bold that is not a font: refused when it is given, as before"
  setUserFont(serif, bold = serif, italic = serif)
  check textWidth("Bold words", style(bold = true)) > 0, "its styles read when first drawn"

# ---- a system monitor's numbers written in place --------------------------------------------------

block:
  var s = "Used: "
  s.addBytesText(1536 * 1024)
  check s == "Used: " & bytesText(1536 * 1024), "a size written after a text, as bytesText says it (" & s & ")"
  var t = ""
  t.addRateText(2.5 * 1024 * 1024)
  check t == rateText(2.5 * 1024 * 1024) and t.len > 0, "...and a rate (" & t & ")"

# ---- a video's pictures: dma-bufs named, GStreamer's own pictures as before -----------------------

block:
  check fourccOf("NV12") == 0x3231564E'u32 and fourccOf("NV12:0x0100000000000002") == 0x3231564E'u32 and
        fourccOf("BGRx") == 0x34325258'u32 and fourccOf("P010_10LE") == 0x30313050'u32 and
        fourccOf("ABGR64_LE") == 0, "a dma-buf's DRM format from GStreamer's names (an unknown one: none)"
  check modifierOf("NV12:0x0100000000000002") == (true, 0x0100000000000002'u64) and
        modifierOf("NV12") == (false, 0'u64), "...its layout after the format, when it is given"
  var f = DmaFrame(w: 1920, h: 1080, fourcc: fourccOf("NV12"), planes: 2, hasModifier: true,
                   modifier: 0x0100000000000002'u64)
  f.fd = [cint(7), 7, 0, 0]
  f.offset = [0, 1920 * 1088, 0, 0]
  f.pitch = [1920, 1920, 0, 0]
  when defined(linux):
    var at: array[64, int32]
    let n = dmaAttrs(f, at)
    check n == 6 + 2 * 10 + 4 + 1 and at[0] == 0x3057 and at[1] == 1920 and at[5] == 0x3231564E and
          at[6] == 0x3272 and at[7] == 7 and at[12] == 0x3443 and at[13] == 2 and at[14] == 0x3444 and
          at[15] == 0x01000000 and at[16] == 0x3275 and at[18] == 0x3276 and at[19] == 1920 * 1088 and
          at[26] == 0x327B and at[27] == 0x3280 and at[n - 1] == 0x3038,
          "a 1080p NV12 picture's planes as EGL's numbers: fds, offsets, pitches, its layout, BT.709"
  if gstAvailable():
    let p = gstOpen(here / "data" / "media" / "clip.avi", video = true, audioSink = "fakesink", dmabuf = true)
    check p != nil, "a video opened asking for dma-bufs (" & (if gstDmabufReady(): "GStreamer can hand them" else: "GStreamer here cannot") & ")"
    p.showFirstPicture()
    var guard = 0
    while p.frame == nil and p.dma.stamp == 0 and guard < 300:
      discard p.poll()
      sleep(10)
      inc guard
    check p.frame != nil and p.dma.stamp == 0 and p.frame.opaque and (p.frame.px[p.frame.px.len div 2] shr 24) == 255,
          "...a decoder that cannot: its pictures as before, whole, opaque"
    p.close()
  else:
    echo "  (no GStreamer here: its pictures not checked)"

# ---- a Lottie's frames on the CPU: nothing allocated -------------------------------------------------

const Doc = """
{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"layers":[
 {"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
  "ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"o":{"a":0,"k":100},
        "r":{"a":1,"k":[{"t":0,"s":[0],"o":{"x":0,"y":0},"i":{"x":1,"y":1}},{"t":60,"s":[360]}]}},
  "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[44,44]},"r":{"a":0,"k":6}},
            {"ty":"st","c":{"a":0,"k":[0.1,0.7,0.4,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":4},"lc":2,"lj":2},
            {"ty":"fl","c":{"a":0,"k":[0.2,0.5,0.9,1]},"o":{"a":0,"k":80}}]},
 {"ty":4,"ind":2,"ip":0,"op":60,"st":0,"sr":1,
  "ks":{"p":{"a":0,"k":[50,12]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
  "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[80,10]},"r":{"a":0,"k":5}},
            {"ty":"gf","o":{"a":0,"k":100},"r":1,"t":1,"s":{"a":0,"k":[-40,0]},"e":{"a":0,"k":[40,0]},
             "g":{"p":2,"k":{"a":0,"k":[0,1,0.8,0,1,0.3,0,0.9]}}}]}]}
"""

fakeDriver()
startApp("v0.99.22", W, H)
block:
  let anim = loadLottie(Doc)
  var still = 0.0
  view = proc () =
    discard lottie(anim, 120, 120, playing = false, still = still)
  for i in 0 ..< 70:                     # (each of its 60 frames once: its lists grown)
    still = float(i mod 60)
    run(1)
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  let before = getAllocStats()
  for i in 0 ..< 30:
    still = float(i * 2 mod 60)
    run(1)
  let made = $(getAllocStats() - before)
  check made.startsWith("(allocCount: 0,"), "a Lottie's 30 frames of strokes, fills and a gradient, on the CPU: " & made
  view = proc () = discard               # (its animation is the block's: gone after it)

# ---- the file system answered at once on a local disk ------------------------------------------------

block:
  let f = tmp / "seen.txt"
  writeFile(f, "x")
  setLastModificationTime(f, fromUnix(1_600_000_000))
  var a = later(akModTime, f, waitMs = 1000)
  var guard = 0
  while not a.known and guard < 100:
    sleep(10)
    discard finished()
    a = later(akModTime, f, waitMs = 1000)
    inc guard
  check a.known, "a file's time, asked later: known"
  setLastModificationTime(f, fromUnix(1_700_000_000))
  ticks += 1000                          # (its answer a second old)
  run(1)
  let b = laterValue(akModTime, f, freshMs = 500)
  when defined(linux):
    check b != nil and b[] != a.value, "...changed on a local disk: answered at once, not on a thread (" &
          $a.value & " then " & (if b != nil: $b[] else: "nil") & ")"
  else:
    check b != nil, "...asked again (Linux answers a local disk's at once)"

# ---- a dma-buf's way through OpenGL ES: an EGL image drawn as the kit's own ------------------------

putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu and not egl.openOffscreen(W, H):
  echo "gpu parts skipped: no OpenGL here"
else:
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
  # (an ETC2 picture drawn by the GPU as its blocks: the CPU's pixels of it)
  let pic = picture(64, 64)
  let e = etc2Of(pic)
  var drawGpu = false
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    drawBitmap(rect(10, 10, 64, 64), e)
  setGpuMode(gmCpu)
  invalidate()
  run(2)
  let cpu = pixels
  setGpuMode(gmGpu)
  invalidate()
  run(2)
  if drawnWithGpu():
    let g = gpuSnapshot()
    var worst = 0
    for y in 10 ..< 74:
      for x in 10 ..< 74:
        for sh in [0, 8, 16]:
          worst = max(worst, abs(int((cpu[y * W + x] shr sh) and 255) - int((g[y * W + x] shr sh) and 255)))
    check worst <= 2, "an ETC2 picture drawn by the GPU" & (if gpuReadsEtc2(): " as its blocks" else: " (decoded: no ETC2 here)") &
          ": the CPU's pixels (" & $worst & " most apart)"
    # (an EGL image of a texture, drawn through the external texture as a dma-buf's is)
    when defined(linux):
      let gl = gpuGl()
      let eglLib = loadLib("libEGL.so.1")
      let gpa = cast[proc (name: cstring): pointer {.cdecl.}](eglLib.symAddr("eglGetProcAddress"))
      let curDisplay = cast[proc (): pointer {.cdecl.}](eglLib.symAddr("eglGetCurrentDisplay"))
      let curContext = cast[proc (): pointer {.cdecl.}](eglLib.symAddr("eglGetCurrentContext"))
      let createImage = cast[proc (d, ctx: pointer; target: uint32; buf: pointer; attrs: ptr int32): pointer {.cdecl.}](
        gpa("eglCreateImageKHR"))
      var tex: GLuint
      gl.genTextures(1, addr tex)
      gl.bindTexture(GL_TEXTURE_2D, tex)
      var rgba = newSeq[uint8](16 * 8 * 4)
      for y in 0 ..< 8:
        for x in 0 ..< 16:
          let i = (y * 16 + x) * 4
          rgba[i] = (if y < 4: 255'u8 else: 0)       # (red on top, blue under it: R, G, B, A)
          rgba[i + 2] = (if y < 4: 0'u8 else: 255)
          rgba[i + 3] = 255
      gl.texImage2D(GL_TEXTURE_2D, 0, GLint(GL_RGBA), 16, 8, 0, GL_RGBA, GL_UNSIGNED_BYTE, addr rgba[0])
      gl.texParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
      gl.bindTexture(GL_TEXTURE_2D, 0)
      var none = [0x3038'i32]
      let img = if createImage != nil: createImage(curDisplay(), curContext(), 0x30B1, cast[pointer](tex),
                                                   addr none[0]) else: nil
      if img != nil and imageCopyCheck(img, 16, 8):
        view = proc () =
          fill(rect(0, 0, W, H), color(255, 255, 255))
          drawGpuImage(uint64(hash("videotexture:dmacheck")) or 1'u64 shl 63, rect(0, 0, 16, 8), 1)
        invalidate()
        run(2)
        let s = gpuSnapshot()
        let top = s[1 * W + 8] and 0xFFFFFF'u32
        let foot = s[6 * W + 8] and 0xFFFFFF'u32
        check top == 0xFF0000'u32 and foot == 0x0000FF'u32,
              "an EGL image through the external texture, as a dma-buf's: rows from the top, colors as they are (" &
              toHex(top, 6) & " over " & toHex(foot, 6) & ")"
      else:
        echo "  (no EGL images of textures, or no external textures, here: not checked)"
  else:
    echo "gpu parts skipped: the GPU did not start"
  setGpuMode(gmCpu)

removeDir(tmp)
echo "test_v09922: ", passed, " checks passed"
