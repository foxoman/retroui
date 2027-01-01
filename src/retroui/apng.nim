## Animated PNG (APNG): its frames read -- each put on the picture as it says, over what was
## there or in place of it, the area cleared or put back after it -- and frames written as one,
## the first its picture for a program that shows only that.
##
## ```nim
## if isApng(data):
##   for f in decodeApng(data): echo f.delayMs   # each frame as it is shown, the whole picture
## writeFile("a.png", encodeApng(w, h, frames, loop = 0))
## ```
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import gfx, imaging, codec

type ApngFrame* = tuple[bmp: Bitmap; delayMs: int]
  ## A frame as it is shown: the whole picture, and for how long (milliseconds).

proc be32(s: string; i: int): int =
  (ord(s[i]) shl 24) or (ord(s[i + 1]) shl 16) or (ord(s[i + 2]) shl 8) or ord(s[i + 3])

proc be16(s: string; i: int): int = (ord(s[i]) shl 8) or ord(s[i + 1])

proc put32(s: var string; v: int) =
  s.add char((v shr 24) and 255)
  s.add char((v shr 16) and 255)
  s.add char((v shr 8) and 255)
  s.add char(v and 255)

proc put16(s: var string; v: int) =
  s.add char((v shr 8) and 255)
  s.add char(v and 255)

proc chunk(tag, data: string): string =
  result.put32(data.len)
  result.add tag
  result.add data
  let body = tag & data
  let c = crc32(body.toOpenArrayByte(0, body.high))
  # (its bytes: an int of 32 bits -- a web page, a 32-bit phone -- does not hold a CRC)
  result.add char((c shr 24) and 255)
  result.add char((c shr 16) and 255)
  result.add char((c shr 8) and 255)
  result.add char(c and 255)

iterator chunks(data: string): tuple[tag, body: string] =
  ## (each chunk after the signature: its tag and what it holds)
  var i = 8
  while i + 8 <= data.len:
    let n = be32(data, i)
    if n < 0 or i + 12 + n > data.len: break
    yield (data[i + 4 ..< i + 8], data[i + 8 ..< i + 8 + n])
    i += 12 + n

const Signature = "\x89PNG\r\n\x1a\n"

proc isApng*(data: string): bool =
  ## The bytes are an animated PNG (an acTL chunk before its picture).
  if data.len < 8 or data[0 .. 7] != Signature: return false
  for (tag, _) in chunks(data):
    if tag == "acTL": return true
    if tag == "IDAT": return false
  false

proc apngLoop*(data: string): int =
  ## How many times it plays (0: for ever); -1 not an animated PNG.
  if not isApng(data): return -1
  for (tag, body) in chunks(data):
    if tag == "acTL" and body.len >= 8: return be32(body, 4)
  -1

type
  Fr = object
    w, h, x, y, delay, dispose, blend: int
    parts: seq[tuple[at, len: int]]              # (where its data is in the file)
  ApngReader* = object
    ## (0.99.62) An animated PNG read a picture at a time: `openApng`, then `nextApng` for each. A still one has one.
    data: string
    ihdr: string
    extra: seq[tuple[tag, body: string]]         # (PLTE, tRNS, gAMA...: each frame's PNG has them)
    frames: seq[Fr]
    at, shown: int
    still: bool
    before: seq[uint32]
    w*, h*: int                 ## its size
    canvas*: seq[uint32]        ## the picture read last, whole (0xAARRGGBB)
    delayMs*: int               ## how long it shows, as the file says it

proc openApng*(data: sink string; maxFrames = 2000): ApngReader =
  ## Raises `ImageError` when it is no PNG, or a damaged one.
  if data.len < 8 or data[0 .. 7] != Signature: raise newException(ImageError, "not a PNG file")
  result = ApngReader(data: data)
  result.still = not isApng(result.data)
  var cur = -1
  var seenIdat = false
  var i = 8
  while i + 8 <= result.data.len:
    let n = be32(result.data, i)
    if n < 0 or n > result.data.len - 12 - i: break
    let a = i + 8
    template u32(k: int): int = be32(result.data, a + k)
    case result.data[i + 4 ..< i + 8]
    of "IHDR": result.ihdr = result.data[a ..< a + n]
    of "fcTL":
      if n < 26: raise newException(ImageError, "damaged APNG")
      let num = be16(result.data, a + 20)
      let den = be16(result.data, a + 22)
      result.frames.add Fr(w: u32(4), h: u32(8), x: u32(12), y: u32(16),
                           delay: (if num == 0: 0 else: num * 1000 div (if den == 0: 100 else: den)),
                           dispose: ord(result.data[a + 24]), blend: ord(result.data[a + 25]))
      cur = result.frames.high
      if result.frames.len > maxFrames: raise newException(ImageError, "too many frames")
    of "IDAT":
      seenIdat = true
      if cur == 0: result.frames[0].parts.add (a, n)   # (its picture is the first frame when a fcTL came first)
    of "fdAT":
      if cur >= 0 and n >= 4: result.frames[cur].parts.add (a + 4, n - 4)
    of "IEND", "acTL": discard
    else:
      if not seenIdat: result.extra.add (result.data[i + 4 ..< i + 8], result.data[a ..< a + n])
    i += 12 + n
  if result.ihdr.len < 13: raise newException(ImageError, "damaged APNG")
  result.w = be32(result.ihdr, 0)
  result.h = be32(result.ihdr, 4)
  if result.w <= 0 or result.h <= 0 or result.w > 16384 or result.h > 16384: raise newException(ImageError, "too big")

proc pictures*(r: ApngReader): int = (if r.still: 1 else: max(1, r.frames.len))
  ## How many pictures it says it has.

proc rewindApng*(r: var ApngReader) =
  ## Back to before its first picture.
  r.at = 0
  r.shown = 0
  for p in r.canvas.mitems: p = 0

proc nextApng*(r: var ApngReader): bool =
  ## Its next picture into `canvas`; false when there is none left. Raises `ImageError` on a damaged one.
  let W = r.w
  let H = r.h
  if r.still:
    if r.at > 0: return false
    r.at = 1
    r.canvas = move decodePng(r.data).px
    return true
  if r.canvas.len == 0: r.canvas = newSeq[uint32](W * H)
  # what becomes of the one before, for this one
  if r.at > 0:
    let f = r.frames[r.at - 1]
    if f.parts.len > 0 and f.w > 0 and f.h > 0 and f.x >= 0 and f.y >= 0 and f.x <= W - f.w and f.y <= H - f.h:
      case f.dispose
      of 1:
        for yy in 0 ..< f.h:
          for xx in 0 ..< f.w: r.canvas[(f.y + yy) * W + f.x + xx] = 0
      of 2:
        for yy in 0 ..< f.h:
          for xx in 0 ..< f.w: r.canvas[(f.y + yy) * W + f.x + xx] = r.before[yy * f.w + xx]
      else: discard
  while r.at < r.frames.len:
    inc r.at
    template fr: untyped = r.frames[r.at - 1]
    if fr.parts.len == 0 or fr.w <= 0 or fr.h <= 0 or fr.x < 0 or fr.y < 0 or fr.x > W - fr.w or fr.y > H - fr.h:
      # (subtracted, not added: a damaged file's numbers added passed 32 bits' largest)
      fr.parts.setLen(0)
      continue
    # (the frame as a PNG of its own: its size in the header, the same palette and the rest)
    var hd = r.ihdr
    var sz = ""
    sz.put32(fr.w)
    sz.put32(fr.h)
    hd[0 .. 7] = sz
    var png = Signature & chunk("IHDR", hd)
    for (t, b) in r.extra: png.add chunk(t, b)
    var body = ""
    for (a, n) in fr.parts: body.add r.data[a ..< a + n]
    png.add chunk("IDAT", body)
    png.add chunk("IEND", "")
    let b = decodePng(png)
    if fr.dispose == 2:
      # (its own place alone kept: what it goes back to)
      r.before.setLen(fr.w * fr.h)
      for yy in 0 ..< fr.h:
        for xx in 0 ..< fr.w: r.before[yy * fr.w + xx] = r.canvas[(fr.y + yy) * W + fr.x + xx]
    for yy in 0 ..< fr.h:
      for xx in 0 ..< fr.w:
        let s = b.px[yy * fr.w + xx]
        let i = (fr.y + yy) * W + fr.x + xx
        if fr.blend == 0: r.canvas[i] = s
        else:
          # (over what is there)
          let sa = int(s shr 24)
          if sa == 255: r.canvas[i] = s
          elif sa > 0:
            let d = r.canvas[i]
            let da = int(d shr 24)
            let oa = sa + da * (255 - sa) div 255
            template ch(sh: int): uint32 =
              uint32((int((s shr sh) and 255) * sa + int((d shr sh) and 255) * da * (255 - sa) div 255) div
                     max(1, oa)) shl sh
            r.canvas[i] = (uint32(oa) shl 24) or ch(16) or ch(8) or ch(0)
    r.delayMs = fr.delay
    inc r.shown
    return true
  if r.shown == 0:
    # (none of its frames can be shown: its picture, as one that is not animated)
    r.canvas = move decodePng(r.data).px
    r.delayMs = 0
    r.shown = 1
    return true
  false

proc decodeApng*(data: string; maxFrames = 2000): seq[ApngFrame] =
  ## The frames of an animated PNG as they are shown, each the whole picture. A PNG that is
  ## not animated: its one picture. Raises `ImageError` on a damaged one. All of them are in memory then: a long one is
  ## played by `retroui/animated`, one at a time.
  var r = openApng(data, maxFrames)
  while r.nextApng():
    let shown = newBitmap(0, 0)
    shown.w = r.w
    shown.h = r.h
    shown.px = r.canvas
    shown.changed()
    result.add (shown, r.delayMs)

proc encodeApng*(w, h: int; frames: openArray[tuple[px: seq[uint32]; delayMs: int]]; loop = 0): string =
  ## Frames (each `w` x `h`, shown so many milliseconds) as an animated PNG playing `loop` times
  ## (0: for ever); each frame whole, the first the picture a program that shows only one shows.
  result = Signature
  var seq0 = 0
  # (every frame stored the same way as the header says: with transparency when any has some)
  var alpha = 0
  for f in frames:
    for p in f.px:
      if (p shr 24) != 255:
        alpha = 1
        break
    if alpha == 1: break
  for k, f in frames:
    let b = newBitmap(w, h)
    b.px = f.px
    let png = encodePng(b, alpha = alpha, gray = 0)
    var idat = ""
    var hdr = ""
    for (tag, body) in chunks(png):
      if tag == "IHDR": hdr = body
      elif tag == "IDAT": idat.add body
    if k == 0:
      result.add chunk("IHDR", hdr)
      var ac = ""
      ac.put32(frames.len)
      ac.put32(max(0, loop))
      result.add chunk("acTL", ac)
    var fc = ""
    fc.put32(seq0)
    inc seq0
    fc.put32(w)
    fc.put32(h)
    fc.put32(0)
    fc.put32(0)
    fc.put16(clamp(f.delayMs, 0, 65535))
    fc.put16(1000)
    fc.add '\0'       # (left as it is)
    fc.add '\0'       # (in place of what was there)
    result.add chunk("fcTL", fc)
    if k == 0: result.add chunk("IDAT", idat)
    else:
      var fd = ""
      fd.put32(seq0)
      inc seq0
      fd.add idat
      result.add chunk("fdAT", fd)
  result.add chunk("IEND", "")
