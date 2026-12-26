## The default app icon (a Windows 3.1 window in pixel art) as PNG files,
## for the APK and iOS build tools, and the PNG writer. Use `png` to write
## any ARGB pixels as a PNG file without the rest of `retroui/imaging`.
##
## ```nim
## writeFile("icon-192.png", iconPng(192))
## writeFile("dot.png", png(1, 1, [0xFFFF0000'u32]))   # one red pixel
## ```

import std/math
import codec
export codec

proc be32(b: var Bytes; v: SomeInteger) =
  let x = uint32(v)
  for i in countdown(3, 0): b.add byte((x shr (8 * i)) and 0xFF)

proc chunk(b: var Bytes; kind: string; data: Bytes) =
  var t = kind.toBytes
  t.add data
  b.be32(data.len)
  b.add t
  b.be32(crc32(t))

proc png*(w, h: int; argb: openArray[uint32]): Bytes =
  ## A PNG of `w` x `h` pixels given as 0xAARRGGBB.
  var raw: Bytes
  for y in 0 ..< h:
    raw.add 0                                   # filter: none
    for x in 0 ..< w:
      let p = argb[y * w + x]
      raw.add byte((p shr 16) and 0xFF); raw.add byte((p shr 8) and 0xFF)
      raw.add byte(p and 0xFF); raw.add byte(p shr 24)
  var z: Bytes = @[0x78'u8, 0x9C]               # zlib header
  z.add deflate(raw)
  var s1 = 1'u32
  var s2 = 0'u32
  for x in raw:
    s1 = (s1 + x) mod 65521
    s2 = (s2 + s1) mod 65521
  z.be32((s2 shl 16) or s1)
  result = @[0x89'u8, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
  var ihdr: Bytes
  ihdr.be32(w)
  ihdr.be32(h)
  ihdr.add [8'u8, 6, 0, 0, 0]                   # 8 bits, RGBA
  result.chunk("IHDR", ihdr)
  result.chunk("IDAT", z)
  result.chunk("IEND", @[])

proc iconPixels*(): array[48 * 48, uint32] =
  ## The icon at its own size, 48 x 48: a 3.1 window on the desktop teal.
  ## (Drawn by tools/genicons.py.)
  const art = [
    "................................................",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".ttttkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkktttt.",
    ".ttttknnnnnnnnnnnnnnnnnnnnnnnkssssskssssssktttt.",
    ".ttttknkkkkknnnnnnnnnnnnnnnnnkssssskssssssktttt.",
    ".ttttknkwwwknnnnwwwwwwwwwwwwnksskkkkssksssktttt.",
    ".ttttknkwssknnnnwwwwwwwwwwwwnkssskskskkkssktttt.",
    ".ttttknkkkkknnnnnnnnnnnnnnnnnkssssskssssssktttt.",
    ".ttttknnnnnnnnnnnnnnnnnnnnnnnkssssskssssssktttt.",
    ".ttttkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwkkkkwwkkkkkwwkkkkwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwkkkkkkkkkkkwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwkwwwwwwwwwkwwwnnnnnnnnnnnnnnnnwwwktttt.",
    ".ttttkwwwkwkwwwwwkwkwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwkwwkwwwkwwkwwwgggggggggggwwwwwwwwktttt.",
    ".ttttkwwwkwwwkwkwwwkwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwkwwwwkwwwwkwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwkwwwkwkwwwkwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwkwwkwwwkwwkwwwkkkkkkkkkkkkkkkkwwwktttt.",
    ".ttttkwwwkwkwwwwwkwkwwwkwwwwwwwwwwwwwgkwwwktttt.",
    ".ttttkwwwkwwwwwwwwwkwwwkwssssssssssssgkwwwktttt.",
    ".ttttkwwwkkkkkkkkkkkwwwkwsskkkkkkkkssgkwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwkwssssssssssssgkwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwkggggggggggggggkwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwkkkkkkkkkkkkkkkkwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwktttt.",
    ".ttttkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkktttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    ".tttttttttttttttttttttttttttttttttttttttttttttt.",
    "................................................",
  ]
  for y in 0 ..< 48:
    for x in 0 ..< 48:
      result[y * 48 + x] = case art[y][x]
        of 'k': 0xFF000000'u32
        of 'w': 0xFFFFFFFF'u32
        of 's': 0xFFC0C0C0'u32
        of 'g': 0xFF808080'u32
        of 'n': 0xFF000080'u32
        of 't': 0xFF008080'u32
        of 'y': 0xFFFFFF00'u32
        of 'r': 0xFFFF0000'u32
        of 'G': 0xFF008000'u32
        of 'l': 0xFF00FF00'u32
        of 'b': 0xFF0000FF'u32
        of 'c': 0xFF00FFFF'u32
        of 'm': 0xFF800000'u32
        of 'o': 0xFF808000'u32
        of 'p': 0xFFFF00FF'u32
        of 'P': 0xFF800080'u32
        else: 0'u32

proc iconPng*(size: int; opaque = false): Bytes =
  ## The icon as a `size` x `size` PNG (nearest-neighbor, so it stays crisp).
  ## `opaque` fills the corners (iOS icons may not be transparent).
  let art = iconPixels()
  var px = newSeq[uint32](size * size)
  for y in 0 ..< size:
    for x in 0 ..< size:
      var c = art[(y * 48 div size) * 48 + x * 48 div size]
      if opaque and (c shr 24) == 0: c = 0xFF008080'u32
      px[y * size + x] = c
  png(size, size, px)

# ---- a status bar's icon (0.99.51, Qaws': Android draws a notification's small icon as one flat shape, and an
# app's launcher icon is a square) ----

proc pngAlpha*(data: openArray[byte]): tuple[w, h: int; alpha: seq[byte]] =
  ## How much of each pixel of a PNG shows (8 bits a channel, not interlaced: what icons are saved as); ValueError
  ## when it is another kind or damaged.
  template be(i: int): int =
    int(data[i]) shl 24 or int(data[i + 1]) shl 16 or int(data[i + 2]) shl 8 or int(data[i + 3])
  if data.len < 33 or data[1] != byte('P') or data[2] != byte('N'): raise newException(ValueError, "not a PNG file")
  let (w, h, kind) = (be(16), be(20), int(data[25]))
  if data[24] != 8 or data[28] != 0 or w notin 1 .. 4096 or h notin 1 .. 4096:
    raise newException(ValueError, "not a PNG of 8 bits a channel, or interlaced")
  let channels = case kind
    of 0, 3: 1
    of 2: 3
    of 4: 2
    of 6: 4
    else: raise newException(ValueError, "damaged")
  var packed, clear: Bytes
  var p = 8
  while p + 12 <= data.len:
    let n = be(p)
    if n < 0 or n > data.len - p - 12: raise newException(ValueError, "damaged")
    let name = char(data[p + 4]) & char(data[p + 5]) & char(data[p + 6]) & char(data[p + 7])
    if name == "IDAT": packed.add data[p + 8 ..< p + 8 + n]
    elif name == "tRNS" and kind == 3: clear.add data[p + 8 ..< p + 8 + n]
    p += 12 + n
  let row = w * channels
  var px = zlibDecompress(packed, h * (row + 1))
  if px.len < h * (row + 1): raise newException(ValueError, "damaged")
  result = (w, h, newSeq[byte](w * h))
  for y in 0 ..< h:
    let at = y * (row + 1) + 1
    for x in 0 ..< row:
      let a = if x >= channels: int(px[at + x - channels]) else: 0
      let b = if y > 0: int(px[at + x - row - 1]) else: 0
      let c = if x >= channels and y > 0: int(px[at + x - row - 1 - channels]) else: 0
      let add = case px[at - 1]
        of 1: a
        of 2: b
        of 3: (a + b) div 2
        of 4:
          let (pa, pb, pc) = (abs(b - c), abs(a - c), abs(a + b - 2 * c))
          if pa <= pb and pa <= pc: a elif pb <= pc: b else: c
        else: 0
      px[at + x] = byte((int(px[at + x]) + add) and 255)
    for x in 0 ..< w:
      result.alpha[y * w + x] = case kind
        of 6: px[at + x * 4 + 3]
        of 4: px[at + x * 2 + 1]
        of 3: (if int(px[at + x]) < clear.len: clear[int(px[at + x])] else: 255'u8)
        else: 255'u8

proc statusIconPng*(data: openArray[byte]; size = 96): Bytes =
  ## A PNG's shape in white on nothing, `size` pixels a side, what shows of it as large as fits less a twelfth --
  ## what Android's status bar wants (24 dp). Empty when the picture has no clear part round what it shows: its
  ## shape would be a square.
  let (w, h, a) = pngAlpha(data)
  var x0, y0 = high(int)
  var x1, y1 = -1
  var shown = 0
  for y in 0 ..< h:
    for x in 0 ..< w:
      if a[y * w + x] > 16:
        x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        inc shown
  if x1 < 0 or shown > w * h * 92 div 100: return @[]
  let side = float(max(x1 - x0, y1 - y0) + 1)
  let k = side / (float(size) * 11 / 12)           # (the picture's pixels a pixel of the icon)
  let (cx, cy) = (float(x0 + x1 + 1) / 2, float(y0 + y1 + 1) / 2)
  var px = newSeq[uint32](size * size)
  for y in 0 ..< size:
    for x in 0 ..< size:
      # (the middle of all it covers there, 4 x 4 places of it at least)
      let n = max(4, int(k) + 1)
      var sum = 0
      for j in 0 ..< n:
        for i in 0 ..< n:
          let sx = int(floor(cx + (float(x) + (float(i) + 0.5) / float(n) - float(size) / 2) * k))
          let sy = int(floor(cy + (float(y) + (float(j) + 0.5) / float(n) - float(size) / 2) * k))
          if sx >= 0 and sy >= 0 and sx < w and sy < h: sum += int(a[sy * w + sx])
      px[y * size + x] = uint32(sum div (n * n)) shl 24 or 0xFFFFFF'u32
  png(size, size, px)
