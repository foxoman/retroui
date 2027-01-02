## (0.99.62) Pictures of more kinds: fax in a TIFF (CCITT's Group 3 and 4), JPEG in one, BigTIFF, a BMP packed by runs or with
## OS/2's header, icons, a WebP with the camera's orientation; and animations read a picture at a time, each the same as
## all at once. The files here are of patterns made for this test.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, os, random, times]
import retroui/[gfx, imaging, imageformats, bigpicture, webp, gifanim, apng, animated, faxcodec]
import faxfiles

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const (W, H) = (61, 37)
proc black(x, y: int): bool = ((x * x + y * y * 3) div 97 + x div 5) mod 3 == 0
proc color(x, y: int): uint32 =
  0xFF000000'u32 or uint32((x * 4) and 255) shl 16 or uint32((y * 6) and 255) shl 8 or uint32(((x + y) * 2) and 255)
proc far(a, b: uint32): int =
  for sh in [0, 8, 16, 24]: result = max(result, abs(int((a shr sh) and 255) - int((b shr sh) and 255)))

proc isPage(b: Bitmap): bool =
  if b == nil or b.w != W or b.h != H: return false
  for y in 0 ..< H:
    for x in 0 ..< W:
      if b.px[y * W + x] != (if black(x, y): 0xFF000000'u32 else: 0xFFFFFFFF'u32): return false
  true
proc isColors(b: Bitmap; most = 0): bool =
  if b == nil or b.w != W or b.h != H: return false
  for y in 0 ..< H:
    for x in 0 ..< W:
      if far(b.px[y * W + x], color(x, y)) > most: return false
  true

let dir = getTempDir() / "retro-morekinds"
createDir(dir)
template every(name, data: string; good: untyped) =
  ## (decoded whole, from its bytes, from a file, and a band at a time)
  block:
    writeFile(dir / name, data)
    var it {.inject.} = decodeTiff(data)
    check good, name & ": read"
    it = pictureFromBytes(data)
    check good, "... from its bytes"
    it = loadPicture(dir / name)
    check good, "... from a file"
    it = readScaled(dir / name, 9999, 9999)
    check good, "... and a band at a time"

every "fax-runs.tif", faxRuns, isPage(it)
every "fax-g3.tif", faxG3, isPage(it)
every "fax-g3-two.tif", faxG3Two, isPage(it)
every "fax-g4.tif", faxG4, isPage(it)
every "fax-g4-mirrored.tif", faxG4Mirrored, isPage(it)
every "big-fax.tif", bigFax, isPage(it)
every "big-lzw.tif", bigLzw, isColors(it)
every "jpeg-rgb.tif", jpegRgb, isColors(it, 40)
every "jpeg-ycc.tif", jpegYcc, isColors(it, 40)
check faxDecode([], 8, 2, fkGroup4) == @[0'u8, 0], "a fax of nothing: a white page"
check faxDecode([0x80'u8], 8, 1, fkGroup4) == @[0'u8] and faxDecode([0xFF'u8], 0, 5, fkGroup3).len == 0, "... a line as the white over it"
block:
  # (0.99.63, a fuzzer's: a page whose end is zeros was looked through from each of its bits anew: 24 seconds)
  let t0 = cpuTime()
  let page = faxDecode(@[0xA3'u8, 0x5C, 0x0B] & newSeq[byte](60_000), 1700, 60, fkGroup3)
  check page.len == 213 * 60 and cpuTime() - t0 < 2, "a fax that ends in zeros: refused at once"

# ---- BMP packed by runs, OS/2's ---------------------------------------------------------------------------
proc le(v, n: int): string =
  for k in 0 ..< n: result.add char((v shr (8 * k)) and 255)
proc bmpFile(w, h, bits, comp: int; palette: openArray[uint32]; body: string): string =
  var pal = ""
  for c in palette: pal.add le(int(c and 0xFFFFFF), 4)
  let offset = 54 + pal.len
  "BM" & le(offset + body.len, 4) & le(0, 4) & le(offset, 4) & le(40, 4) & le(w, 4) & le(h, 4) & le(1, 2) & le(bits, 2) &
    le(comp, 4) & le(body.len, 4) & le(0, 8) & le(palette.len, 4) & le(0, 4) & pal & body
block:
  let pal = [0xFF0000'u32, 0x00FF00, 0x0000FF, 0xFFFF00]
  # (rows from the foot: two runs; three as they are with a byte to even; a skip; the end)
  let b = decodeBmp(bmpFile(4, 3, 8, 1, pal, "\x03\x01\x01\x02\0\0" & "\0\x03\0\x01\x02\0\x01\x03\0\0" & "\0\x02\x02\0\x02\0\0\x01"))
  check b.px == @[0'u32, 0, 0xFFFF0000'u32, 0xFFFF0000'u32,
                  0xFFFF0000'u32, 0xFF00FF00'u32, 0xFF0000FF'u32, 0xFFFFFF00'u32,
                  0xFF00FF00'u32, 0xFF00FF00'u32, 0xFF00FF00'u32, 0xFF0000FF'u32], "8 bits by runs, what is skipped clear"
  let c = decodeBmp(bmpFile(5, 2, 4, 2, pal, "\x05\x12\0\0" & "\0\x05\x01\x23\0\0\0\x01"))
  check c.px == @[0xFFFF0000'u32, 0xFF00FF00'u32, 0xFF0000FF'u32, 0xFFFFFF00'u32, 0xFFFF0000'u32,
                  0xFF00FF00'u32, 0xFF0000FF'u32, 0xFF00FF00'u32, 0xFF0000FF'u32, 0xFF00FF00'u32], "4 bits by runs"
  check decodeBmp(bmpFile(4, 3, 8, 1, pal, "\xFF")).px[0] == 0, "one cut short: what there is of it"
  let os2 = "BM" & le(0, 8) & le(14 + 12 + 6, 4) & le(12, 4) & le(3, 2) & le(2, 2) & le(1, 2) & le(1, 2) & "\0\0\xFF\xFF\0\0" &
    "\xA0\0\0\0" & "\x40\0\0\0"
  let o = decodeBmp(os2)
  check o.px == @[0xFFFF0000'u32, 0xFF0000FF'u32, 0xFFFF0000'u32, 0xFF0000FF'u32, 0xFFFF0000'u32, 0xFF0000FF'u32], "OS/2's header, its colors of three bytes"
  writeFile(dir / "os2.bmp", os2)
  check loadPicture(dir / "os2.bmp").px == o.px and pictureSize(dir / "os2.bmp") == (3, 2), "... from a file"
  let runs = bmpFile(4, 3, 8, 1, pal, "\x04\x01\0\0\x04\x02\0\0\x04\x03\0\x01")
  writeFile(dir / "runs.bmp", runs)
  check loadPicture(dir / "runs.bmp").px == decodeBmp(runs).px and pictureFromBytes(runs).px[0] == 0xFFFFFF00'u32, "... runs too"

# ---- icons ------------------------------------------------------------------------------------------------
for (what, data) in [("as a BMP", icoBmp), ("as a PNG", icoPng)]:
  let b = pictureFromBytes(data)
  doAssert b != nil and b.w == 16 and b.h == 16
  for y in 0 .. 15:
    for x in 0 .. 15:
      let p = b.px[y * 16 + x]
      if x + y < 8: doAssert (p shr 24) == 0
      else: doAssert p == (0xFF000080'u32 or uint32(x * 16) shl 16 or uint32(y * 16) shl 8), $(x, y) & " " & toHex(p)
  check true, "an icon, its picture " & what
block:
  # (two sizes in one: the one asked for)
  let two = "\0\0\x01\0\x02\0" & icoBmp[6 .. 17] & le(38, 4) & "\x08\x08\0\0\x01\0\x01\0" & le(40 + 8 + 32 + 32, 4) & le(38 + icoBmp.len - 22, 4) &
    icoBmp[22 .. ^1] & le(40, 4) & le(8, 4) & le(16, 4) & le(1, 2) & le(1, 2) & le(0, 24) & le(0xFF0000, 4) & le(0x00FF00, 4) &
    repeat("\xF0\0\0\0", 8) & repeat("\x0F\0\0\0", 8)
  check icoPictures(two).len == 2, "an icon of two sizes"
  let small = decodeIco(two, 8, 8)
  check small.w == 8 and small.px[0] == 0xFF00FF00'u32 and small.px[7] == 0, "... the small one for a small place, its mask clear"
  check decodeIco(two, 12, 12).w == 16 and decodeIco(two).w == 16, "... the next one up, the largest"
  check icoPictures("\0\0\x01\0\xFF\xFF").len == 0, "no icon at all: none"

# ---- a WebP the camera held on its side -------------------------------------------------------------------
block:
  let b = decodeWebp(webpTurned)
  check b.w == H and b.h == W and webpInfo(webpTurned).w == H, "a WebP with the camera's orientation: upright, and its size so"
  var same = true
  for y in 0 ..< W:
    for x in 0 ..< H:
      if b.px[y * H + x] != color(y, H - 1 - x): same = false
  check same, "... each pixel in its place"

# ---- animations a picture at a time -----------------------------------------------------------------------
var r = initRand(7)
var frames: seq[tuple[px: seq[uint32]; delayMs: int]]
for k in 0 ..< 9:
  var px = (if k > 0 and r.rand(2) > 0: frames[^1].px else: newSeq[uint32](W * H))
  for _ in 0 ..< 3:
    let (x0, y0) = (r.rand(W - 1), r.rand(H - 1))
    let c = 0xFF000000'u32 or uint32(r.rand(0xFFFFFF))
    for y in y0 ..< min(H, y0 + 12):
      for x in x0 ..< min(W, x0 + 12): px[y * W + x] = c
  frames.add (px, [0, 10, 50, 120][k mod 4])
var bmps: seq[tuple[bmp: Bitmap; delayMs: int]]
for f in frames:
  let b = newBitmap(W, H)
  b.px = f.px
  bmps.add (b, f.delayMs)
proc playsAs(data: string; all: seq[tuple[bmp: Bitmap; delayMs: int]]; what: string) =
  let a = openAnimated(data)
  doAssert a != nil and a.w == W and a.h == H and a.frames == all.len and a.index == -1, what
  for round in 0 .. 1:
    for k, f in all:
      doAssert a.next(), what & " " & $k
      doAssert a.index == k and a.picture.px == f.bmp.px and a.fileDelayMs == f.delayMs, what & " " & $(round, k)
      doAssert a.delayMs == (if f.delayMs <= 10: 100 else: f.delayMs)
  check a.round == 1, what & " one at a time: each as all at once, and round again"
block:
  let gif = encodeGifFrames(W, H, frames, loop = 0)
  playsAs(gif, gifFrames(gif), "a GIF's pictures")
  let webpFile = encodeWebpFrames(bmps, lossless = true)
  playsAs(webpFile, decodeWebpFrames(webpFile), "a WebP's pictures")
  let png = encodeApng(W, H, frames)
  playsAs(png, decodeApng(png), "an animated PNG's pictures")
  let twice = openAnimated(encodeGifFrames(W, H, frames, loop = 1))
  var n = 0
  while twice.next(): inc n
  let last = twice.picture.px
  check n == 2 * frames.len and not twice.next() and twice.picture.px == last, "one that plays twice: then its last picture stays"
  twice.rewind()
  check twice.next() and twice.index == 0, "... and from the start when asked"
  check openAnimated(faxG4) == nil and openAnimated("") == nil and openAnimated(webpTurned) == nil, "no animation: nil"
  let one = openAnimated(webpTurned, stills = true)
  check one.next() and one.picture.w == H and not one.next(), "a still one when it is wanted"
  var cut = gif[0 ..< gif.len * 2 div 3]
  let c = openAnimated(cut)
  var k = 0
  if c != nil:
    while k < 100 and c.next() and c.round == 0: inc k
  check k < frames.len + 1, "one cut short: as far as it goes"

# ---- damaged ones: an error or a picture, never more ------------------------------------------------------
block:
  var tries = 0
  for data in [faxRuns, faxG3, faxG3Two, faxG4, bigFax, bigLzw, jpegYcc, icoBmp, icoPng, webpTurned,
               bmpFile(4, 3, 8, 1, [1'u32, 2, 3], "\x03\x01\x01\x02\0\0\0\x03\0\x01\x02\0\0\x02\x02\0\x02\0\0\x01")]:
    for _ in 1 .. 150:
      var d = data
      for _ in 0 .. r.rand(4): d[r.rand(d.high)] = char(r.rand(255))
      if r.rand(3) == 0: d.setLen(r.rand(d.len))
      discard pictureFromBytes(d)
      inc tries
  check tries == 11 * 150, $tries & " damaged files"

removeDir(dir)
echo "test_morekinds: ", passed, " ok"
