## Animated GIF pictures: `loadGif` decodes every frame (composited the
## way browsers show them: disposal, transparency, interlacing) into
## Bitmaps with their delays. Used by `retroui/media` (the `animation`
## widget); safe with broken or hostile files: sizes are capped, a damaged
## frame ends the animation where it breaks, nothing reads out of bounds.
##
## ```nim
## let data = readFile("spinner.gif")
## if isGif(data):
##   let frames = loadGif(data)
##   echo frames.len, " frames, the first shown ", frames[0].delayMs, " ms"
## ```
## A picture at a time, for a long one: `openGif` and `nextGif` (0.99.62; `retroui/animated` does it for
## WebP and APNG too).

import gfx

type
  GifFrame* = tuple[image: Bitmap; delayMs: int]
    ## One frame of an animation: the whole picture, and how long it shows.

const
  MaxGifSide* = 4096          ## wider or taller GIFs are refused
  MaxGifFrames* = 2000        ## frames after these are left out
  MaxGifPixels* = 32_000_000  ## pixels of all frames together (memory cap)

type Reader = object
  data: ptr UncheckedArray[uint8]
  len, pos: int

proc u8(r: var Reader): int =
  if r.pos >= r.len: raise newException(ValueError, "GIF: cut short")
  result = int(r.data[r.pos])
  inc r.pos

proc u16(r: var Reader): int =
  let lo = r.u8
  lo or (r.u8 shl 8)

proc skipBlocks(r: var Reader) =
  ## Data sub-blocks up to their 0 terminator.
  while true:
    let n = r.u8
    if n == 0: return
    if r.pos + n > r.len: raise newException(ValueError, "GIF: cut short")
    r.pos += n

proc readTable(r: var Reader; n: int): seq[uint32] =
  if r.pos + 3 * n > r.len: raise newException(ValueError, "GIF: cut short")
  result = newSeq[uint32](n)
  for i in 0 ..< n:
    let p = r.pos + 3 * i
    result[i] = 0xFF000000'u32 or (uint32(r.data[p]) shl 16) or
                (uint32(r.data[p + 1]) shl 8) or uint32(r.data[p + 2])
  r.pos += 3 * n

proc lzw(r: var Reader; minCode: int; outBuf: var seq[uint8]; need: int): int =
  ## Decodes the image data into `outBuf` (color indices); returns how
  ## many came (less than `need` when the data is damaged or short).
  if minCode < 2 or minCode > 8:
    r.skipBlocks()
    return 0
  var prefix: array[4096, int16]
  var suffix, first: array[4096, uint8]
  var lens: array[4096, uint16]          # (how long each code's string is: 0.98)
  var stack: array[4097, uint8]
  let need = min(need, outBuf.len)
  let clear = 1 shl minCode
  let eoi = clear + 1
  for i in 0 ..< clear:
    prefix[i] = -1
    suffix[i] = uint8(i)
    first[i] = uint8(i)
    lens[i] = 1
  var codeSize = minCode + 1
  var next = eoi + 1
  var prev = -1
  var bits = 0'u32
  var nbits = 0
  var done = false
  var n = 0
  while true:
    let blockLen = r.u8
    if blockLen == 0: break
    if r.pos + blockLen > r.len: raise newException(ValueError, "GIF: cut short")
    let blockEnd = r.pos + blockLen
    # (not past the end code: the bits would only pile up, shifted further
    # than an int holds)
    while r.pos < blockEnd and not done:
      bits = bits or (uint32(r.data[r.pos]) shl nbits)
      inc r.pos
      nbits += 8
      while nbits >= codeSize and not done:
        let code = int(bits and ((1'u32 shl codeSize) - 1))
        bits = bits shr codeSize
        nbits -= codeSize
        if code == clear:
          codeSize = minCode + 1
          next = eoi + 1
          prev = -1
          continue
        if code == eoi:
          done = true
          break
        var c: int
        if prev < 0:
          if code >= clear:
            done = true                      # (a damaged stream: stop)
            break
          c = code
        elif code < next:
          c = code
          if next < 4096:
            prefix[next] = int16(prev)
            suffix[next] = first[code]
            first[next] = first[prev]
            lens[next] = lens[prev] + 1
            inc next
        elif code == next and next < 4096:
          prefix[next] = int16(prev)
          suffix[next] = first[prev]
          first[next] = first[prev]
          lens[next] = lens[prev] + 1
          inc next
          c = code
        else:
          done = true
          break
        let L = int(lens[c])
        if L > 0 and n + L <= need:
          # (the string of `c` written where it goes, last character first: no stack, 0.98)
          var k = c
          var o = n + L - 1
          while o > n:
            outBuf[o] = suffix[k]
            k = int(prefix[k])
            dec o
          outBuf[n] = suffix[k]
          n += L
        else:
          # the string of `c`, last character first (the end of the picture: only what fits)
          var sp = 0
          var k = c
          while k >= 0 and sp < stack.len:
            stack[sp] = suffix[k]
            inc sp
            k = if k < clear: -1 else: int(prefix[k])
          while sp > 0 and n < need:
            dec sp
            outBuf[n] = stack[sp]
            inc n
        if next >= (1 shl codeSize) and codeSize < 12: inc codeSize
        prev = code
    if done:
      r.pos = blockEnd
      r.skipBlocks()
      break
  n

proc isGif*(data: string): bool =
  ## `data` starts like a GIF file.
  data.len >= 6 and data[0 .. 5] in ["GIF87a", "GIF89a"]

type GifReader* = object
  ## (0.99.62) A GIF read a picture at a time: `openGif`, then `nextGif` for each.
  data: string
  pos, first, seen: int
  w*, h*: int                 ## its size
  table: seq[uint32]
  canvas*: seq[uint32]        ## the picture read last, whole (0xAARRGGBB)
  saved: seq[uint32]          # (the one before it, when the file asks for it back)
  over: array[4, int]         # (the last one's place, and what becomes of it before the next: `after`)
  after: int
  delayMs*: int               ## how long it shows: a delay of 10 ms or less is 100, as browsers show it
  given*: int                 ## ... as the file says it, ms
  indices: seq[uint8]
  ended: bool

proc openGif*(data: sink string): GifReader =
  ## Raises `ValueError` when `data` is not a GIF.
  if not isGif(data): raise newException(ValueError, "not a GIF")
  result = GifReader(data: data, pos: 6)
  var r = Reader(data: cast[ptr UncheckedArray[uint8]](unsafeAddr result.data[0]), len: result.data.len, pos: 6)
  result.w = r.u16
  result.h = r.u16
  if result.w <= 0 or result.h <= 0 or result.w > MaxGifSide or result.h > MaxGifSide:
    raise newException(ValueError, "GIF: bad size")
  let packed = r.u8
  discard r.u8                             # background color index
  discard r.u8                             # aspect ratio
  if (packed and 0x80) != 0: result.table = r.readTable(1 shl ((packed and 7) + 1))
  result.pos = r.pos
  result.first = r.pos

proc rewindGif*(g: var GifReader) =
  ## Back to before its first picture.
  g.pos = g.first
  g.seen = 0
  g.after = 0
  g.ended = false
  for p in g.canvas.mitems: p = 0

proc nextGif*(g: var GifReader): bool =
  ## Its next picture into `canvas`; false when there is none left -- or one is damaged: what it has of it is the last.
  ## Raises `ValueError` when not even the first can be read.
  if g.ended or g.seen >= MaxGifFrames: return false
  let w = g.w
  let h = g.h
  if g.canvas.len == 0: g.canvas = newSeq[uint32](w * h)
  # what is left of the one before, for this one
  let (ox, oy, ow, oh) = (g.over[0], g.over[1], g.over[2], g.over[3])
  case g.after
  of 2:
    for y in max(0, oy) ..< min(h, oy + oh):
      for x in max(0, ox) ..< min(w, ox + ow): g.canvas[y * w + x] = 0
  of 3:
    if g.saved.len == g.canvas.len: swap(g.canvas, g.saved)
  else: discard
  g.after = 0
  var r = Reader(data: cast[ptr UncheckedArray[uint8]](unsafeAddr g.data[0]), len: g.data.len, pos: g.pos)
  g.delayMs = 100
  g.given = 0
  var transparent = -1
  var disposal = 0
  try:
    while r.pos < r.len:
      case r.u8
      of 0x21:                             # an extension
        let label = r.u8
        if label == 0xF9:                  # graphic control
          let n = r.u8
          if n >= 4 and r.pos + n <= r.len:
            let p = int(r.data[r.pos])
            disposal = (p shr 2) and 7
            let d = int(r.data[r.pos + 1]) or (int(r.data[r.pos + 2]) shl 8)
            g.given = d * 10
            g.delayMs = if d <= 1: 100 else: d * 10
            transparent = if (p and 1) != 0: int(r.data[r.pos + 3]) else: -1
            r.pos += n
          elif r.pos + n <= r.len: r.pos += n
          else: raise newException(ValueError, "GIF: cut short")
          r.skipBlocks()
        else: r.skipBlocks()
      of 0x2C:                             # an image
        let fx = r.u16
        let fy = r.u16
        let fw = r.u16
        let fh = r.u16
        let ip = r.u8
        var own: seq[uint32]
        let mine = (ip and 0x80) != 0
        if mine: own = r.readTable(1 shl ((ip and 7) + 1))
        template table: untyped = (if mine: own else: g.table)
        let colors = table.len
        let minCode = r.u8
        if fw <= 0 or fh <= 0 or fw > MaxGifSide or fh > MaxGifSide:
          r.skipBlocks()
          continue
        let need = fw * fh
        if g.indices.len < need: g.indices.setLen(need)
        let got = lzw(r, minCode, g.indices, need)
        if disposal == 3: g.saved = g.canvas
        # the rows, in interlaced order when the frame says so
        var rowOf = newSeq[int](fh)
        if (ip and 0x40) != 0:
          var k = 0
          for (start, step) in [(0, 8), (4, 8), (2, 4), (1, 2)]:
            var y = start
            while y < fh:
              rowOf[k] = y
              inc k
              y += step
        else:
          for y in 0 ..< fh: rowOf[y] = y
        let ng = min(got, need)
        var i = 0
        for k in 0 ..< fh:                 # (row by row: no division a pixel, 0.98)
          if i >= ng: break
          let y = fy + rowOf[k]
          let e = min(ng, i + fw)
          if y < h:
            let base = y * w + fx
            for j in i ..< e:
              let ci = int(g.indices[j])
              if ci == transparent or ci >= colors or fx + j - i >= w: continue
              g.canvas[base + j - i] = (if mine: own[ci] else: g.table[ci])
          i += fw
        g.pos = r.pos
        g.over = [fx, fy, fw, fh]
        g.after = disposal
        inc g.seen
        if got < need: g.ended = true      # damaged: ends here
        return true
      of 0x3B: break                       # the end
      else: break                          # not a block: end here
  except ValueError:
    g.ended = true
    if g.seen == 0: raise
    return false
  g.ended = true
  if g.seen == 0: raise newException(ValueError, "GIF: no picture in it")
  false

proc loadGif*(data: string): seq[GifFrame] =
  ## Every frame of the GIF in `data`, each a whole picture (0xAARRGGBB,
  ## transparent where nothing was drawn yet), with its delay in
  ## milliseconds (very short delays become 100 ms, as browsers do). A
  ## still GIF gives one frame. Raises `ValueError` when `data` is not a
  ## GIF or no frame could be read; a frame damaged later on ends the list.
  ## All of them are in memory then: a long one is played by `retroui/animated`, one at a time.
  var g = openGif(data)
  var total = 0
  while total + g.w * g.h <= MaxGifPixels and g.nextGif():
    let b = newBitmap(0, 0)                # (the canvas's copy its pixels: none zeroed first)
    b.w = g.w
    b.h = g.h
    b.px = g.canvas
    b.changed()
    result.add (b, g.delayMs)
    total += g.w * g.h
  if result.len == 0: raise newException(ValueError, "GIF: no picture in it")
