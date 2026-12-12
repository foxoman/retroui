## Retro Nim UI: pictures as the GPU keeps them compressed -- ETC2 (opaque, 4 bits a pixel) and
## ETC2 with EAC alpha (8 bits a pixel), what every OpenGL ES 3 phone and Vulkan's Android devices
## read as they are: a picture a quarter or an eighth of its pixels' memory on the GPU, sent
## without being unpacked (0.99.22).
##
## ```nim
## import retroui/etc2
## let pic = etc2Of(loadPicture("poster.png"))        # (encoded once: a tool's work, or the build's)
## writeFile("poster.ktx", ktxBytes(pic))            # (the standard KTX file: tools read it)
## let back = readKtx(readFile("poster.ktx"))        # (bfEtc2 or bfEtc2Alpha: drawn as any)
## ```
##
## `loadPicture` reads a .ktx file of these too. Drawn on the GPU it goes as it is (OpenGL ES 3,
## OpenGL 4.3, Vulkan where the device has ETC2); drawn by the processor, or on a GPU without
## it, it is unpacked first (`etc2Pixels`). The encoder makes ETC1's two kinds of block (each
## half its own color, or two near ones) -- the decoder reads every ETC2 block (T, H and planar
## too) and EAC's alpha.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import gfx, etc2dec
export etc2Bytes

const
  Modifiers: array[8, array[2, int]] = [[2, 8], [5, 17], [9, 29], [13, 42], [18, 60], [24, 80],
                                        [33, 106], [47, 183]]
  EacTables: array[16, array[8, int]] = [
    [-3, -6, -9, -15, 2, 5, 8, 14], [-3, -7, -10, -13, 2, 6, 9, 12],
    [-2, -5, -8, -13, 1, 4, 7, 12], [-2, -4, -6, -13, 1, 3, 5, 12],
    [-3, -6, -8, -12, 2, 5, 7, 11], [-3, -7, -9, -11, 2, 6, 8, 10],
    [-4, -7, -8, -11, 3, 6, 7, 10], [-3, -5, -8, -11, 2, 4, 7, 10],
    [-2, -6, -8, -10, 1, 5, 7, 9], [-2, -5, -8, -10, 1, 4, 7, 9],
    [-2, -4, -8, -10, 1, 3, 7, 9], [-2, -5, -7, -10, 1, 4, 6, 9],
    [-3, -4, -7, -10, 2, 3, 6, 9], [-1, -2, -3, -10, 0, 1, 2, 9],
    [-4, -6, -8, -9, 3, 5, 7, 8], [-3, -5, -7, -9, 2, 4, 6, 8]]
  GlEtc2Rgb* = 0x9274'u32          ## GL_COMPRESSED_RGB8_ETC2 (a KTX file's internal format)
  GlEtc2Rgba* = 0x9278'u32         ## GL_COMPRESSED_RGBA8_ETC2_EAC

template clamp255(v: int): int = (if v < 0: 0 elif v > 255: 255 else: v)

proc etc2Pixels*(b: Bitmap): seq[uint32] =
  ## The pixels of a bfEtc2 or bfEtc2Alpha picture, 0xAARRGGBB row by row.
  if b.format in {bfEtc2, bfEtc2Alpha}: etc2Decode(b.w, b.h, b.packed, b.format == bfEtc2Alpha, result)

# ---- writing ---------------------------------------------------------------------------------------

type Rgb = array[3, int]

proc halfError(p: openArray[Rgb]; base: Rgb; table: int; best: var uint32): int =
  ## (the error of a half -- its 8 pixels -- in `base` with `table`; each pixel's modifier in
  ## `best`, two bits each, in the half's order)
  best = 0
  let m = Modifiers[table]
  let mods = [m[0], m[1], -m[0], -m[1]]
  for i, q in p:
    var e = high(int)
    var pick = 0
    for k in 0 .. 3:
      var s = 0
      for c in 0 .. 2:
        let d = clamp255(base[c] + mods[k]) - q[c]
        s += d * d
      if s < e:
        e = s
        pick = k
    result += e
    best = best or (uint32(pick) shl (2 * i))

proc bestHalf(p: openArray[Rgb]; base: Rgb): tuple[err, table: int; picks: uint32] =
  result.err = high(int)
  for t in 0 .. 7:
    var picks: uint32
    let e = halfError(p, base, t, picks)
    if e < result.err: result = (e, t, picks)

proc encodeColor(px: array[16, Rgb]): uint64 =
  ## (a block's colors as ETC1's kinds of ETC2 block: each half its own color (4 bits), or two
  ## near ones (5 bits and a step); the halves side by side or one over the other -- the least
  ## error)
  var bestErr = high(int)
  for flip in 0 .. 1:
    var halves: array[2, array[8, Rgb]]
    var where: array[2, array[8, int]]     # (each half's pixels: x * 4 + y)
    var n = [0, 0]
    for y in 0 .. 3:
      for x in 0 .. 3:
        let h = if flip == 1: ord(y >= 2) else: ord(x >= 2)
        halves[h][n[h]] = px[y * 4 + x]
        where[h][n[h]] = x * 4 + y
        inc n[h]
    var avg: array[2, array[3, float]]
    for h in 0 .. 1:
      for q in halves[h]:
        for c in 0 .. 2: avg[h][c] += q[c].float / 8
    # (two near colors: 5 bits each, the second a step of -4 .. 3 from the first)
    var c5: array[2, array[3, int]]
    var near = true
    for h in 0 .. 1:
      for c in 0 .. 2: c5[h][c] = clamp(int(avg[h][c] * 31 / 255 + 0.5), 0, 31)
    for c in 0 .. 2:
      if c5[1][c] - c5[0][c] < -4 or c5[1][c] - c5[0][c] > 3: near = false
    for diff in [true, false]:
      if diff and not near: continue
      var bases: array[2, Rgb]
      var q: array[2, array[3, int]]
      for h in 0 .. 1:
        for c in 0 .. 2:
          if diff:
            q[h][c] = c5[h][c]
            bases[h][c] = (q[h][c] shl 3) or (q[h][c] shr 2)
          else:
            q[h][c] = clamp(int(avg[h][c] * 15 / 255 + 0.5), 0, 15)
            bases[h][c] = (q[h][c] shl 4) or q[h][c]
      let a = bestHalf(halves[0], bases[0])
      let b = bestHalf(halves[1], bases[1])
      if a.err + b.err >= bestErr: continue
      bestErr = a.err + b.err
      var blk = 0'u64
      if diff:
        for c in 0 .. 2:
          let sh = [59, 51, 43][c]
          blk = blk or (uint64(q[0][c]) shl sh) or (uint64((q[1][c] - q[0][c]) and 7) shl (sh - 3))
      else:
        for c in 0 .. 2:
          let sh = [60, 52, 44][c]
          blk = blk or (uint64(q[0][c]) shl sh) or (uint64(q[1][c]) shl (sh - 4))
      blk = blk or (uint64(a.table) shl 37) or (uint64(b.table) shl 34) or
            (uint64(ord(diff)) shl 33) or (uint64(flip) shl 32)
      for h, r in [a, b]:
        for i in 0 ..< 8:
          let pick = (r.picks shr (2 * i)) and 3
          let k = where[h][i]
          # (the modifier's two bits: its sign the high one, its size the low)
          blk = blk or (uint64(pick shr 1) shl (16 + k)) or (uint64(pick and 1) shl k)
      result = blk

proc encodeAlpha(a: array[16, int]): uint64 =
  ## (a block's alpha as EAC: the base, the table and the multiplier with the least error)
  var lo = 255
  var hi = 0
  for v in a:
    lo = min(lo, v)
    hi = max(hi, v)
  if lo == hi: return uint64(lo) shl 56    # (one value: multiplier 0, table 0)
  var bestErr = high(int)
  for t in 0 .. 15:
    let tab = EacTables[t]
    let span = tab[7] - tab[3]
    let mulGuess = max(1, (hi - lo + span - 1) div span)
    for mul in max(1, mulGuess - 1) .. min(15, mulGuess + 1):
      for baseStep in -2 .. 2:
        let base = clamp((lo + hi) div 2 + baseStep * mul, 0, 255)
        var err = 0
        var idx: uint64
        for k in 0 ..< 16:
          let v = a[(k mod 4) * 4 + k div 4]
          var e = high(int)
          var pick = 0
          for i in 0 .. 7:
            let d = clamp255(base + tab[i] * mul) - v
            if d * d < e:
              e = d * d
              pick = i
          err += e
          idx = idx or (uint64(pick) shl (45 - 3 * k))
        if err < bestErr:
          bestErr = err
          result = (uint64(base) shl 56) or (uint64(mul) shl 52) or (uint64(t) shl 48) or idx

proc etc2Of*(b: Bitmap; alpha = -1): Bitmap =
  ## `b` encoded: bfEtc2Alpha when it has see-through pixels (or `alpha` 1), else bfEtc2 (or
  ## `alpha` 0) -- a few milliseconds a hundred thousand pixels: a tool's work, or a picture's
  ## once, kept. A bfEtc2 picture's see-through pixels come out black.
  if b == nil or b.w <= 0 or b.h <= 0: return nil
  let src = if b.format == bfArgb32: b else: toFormat(b, bfArgb32)
  var see = alpha == 1
  if alpha < 0 and not src.opaque:
    for p in src.px:
      if (p shr 24) != 255:
        see = true
        break
  let f = if see: bfEtc2Alpha else: bfEtc2
  result = Bitmap(w: b.w, h: b.h, format: f, opaque: not see)
  result.packed = newSeq[byte](etc2Bytes(b.w, b.h, f == bfEtc2Alpha))
  let bw = (b.w + 3) div 4
  let bb = if see: 16 else: 8
  var rgb: array[16, Rgb]
  var al: array[16, int]
  for by in 0 ..< (b.h + 3) div 4:
    for bx in 0 ..< bw:
      for y in 0 .. 3:
        for x in 0 .. 3:
          # (a block past the picture's edge: its last row and column again)
          let p = src.px[min(by * 4 + y, b.h - 1) * b.w + min(bx * 4 + x, b.w - 1)]
          rgb[y * 4 + x] = [int((p shr 16) and 255), int((p shr 8) and 255), int(p and 255)]
          al[y * 4 + x] = int(p shr 24)
      var at = (by * bw + bx) * bb
      if see:
        let a = encodeAlpha(al)
        for i in 0 ..< 8: result.packed[at + i] = byte((a shr (56 - 8 * i)) and 255)
        at += 8
      let c = encodeColor(rgb)
      for i in 0 ..< 8: result.packed[at + i] = byte((c shr (56 - 8 * i)) and 255)
  changed(result)

# ---- KTX files -------------------------------------------------------------------------------------

const KtxId = [0xAB'u8, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]

proc isKtx*(data: openArray[char]): bool =
  ## Whether `data` starts as a KTX 1 file.
  if data.len < 64: return false
  for i in 0 ..< 12:
    if uint8(data[i]) != KtxId[i]: return false
  true

proc ktxBytes*(b: Bitmap): string =
  ## A bfEtc2 or bfEtc2Alpha picture as a KTX 1 file (one level, one face): what GPU tools read.
  if b.format notin {bfEtc2, bfEtc2Alpha}: return ""
  let bb = if b.format == bfEtc2Alpha: 16 else: 8
  let size = etc2Bytes(b.w, b.h, bb == 16)
  result = newString(64 + 4 + size)
  for i in 0 ..< 12: result[i] = char(KtxId[i])
  template u32At(at: int; v: uint32) =
    for k in 0 .. 3: result[at + k] = char((v shr (8 * k)) and 255)
  u32At(12, 0x04030201'u32)                # (little-endian)
  u32At(16, 0)                              # glType: compressed
  u32At(20, 1)                              # glTypeSize
  u32At(24, 0)                              # glFormat: compressed
  u32At(28, if bb == 16: GlEtc2Rgba else: GlEtc2Rgb)
  u32At(32, if bb == 16: 0x1908'u32 else: 0x1907'u32)   # (GL_RGBA, GL_RGB)
  u32At(36, uint32(b.w))
  u32At(40, uint32(b.h))
  u32At(44, 0)                              # depth
  u32At(48, 0)                              # array elements
  u32At(52, 1)                              # faces
  u32At(56, 1)                              # mip levels
  u32At(60, 0)                              # key and value bytes
  u32At(64, uint32(size))
  if size > 0: copyMem(addr result[68], unsafeAddr b.packed[0], size)

proc readKtx*(data: openArray[char]): Bitmap =
  ## A KTX 1 file of ETC2 or ETC2 with EAC alpha (its first level) as a bfEtc2 or bfEtc2Alpha
  ## picture; nil when it is not one.
  if not isKtx(data): return nil
  # (0.99.23: its numbers as int64 -- a size over 2 GB was out of an int's range where it is 32
  # bits (WebAssembly, an old phone): a RangeDefect, found by the fuzzer's 32-bit pass)
  template u32(at: int): int64 =
    int64(uint32(uint8(data[at])) or (uint32(uint8(data[at + 1])) shl 8) or
          (uint32(uint8(data[at + 2])) shl 16) or (uint32(uint8(data[at + 3])) shl 24))
  if u32(12) != 0x04030201: return nil     # (written big-endian: not read)
  let f = case uint32(u32(28))
          of GlEtc2Rgb: bfEtc2
          of GlEtc2Rgba: bfEtc2Alpha
          else: return nil
  if u32(36) <= 0 or u32(40) <= 0 or u32(36) > 65536 or u32(40) > 65536: return nil
  let w = int(u32(36))
  let h = int(u32(40))
  let at = 64 + u32(60)
  if at + 4 > data.len: return nil
  let size = u32(int(at))
  let need = int64((w + 3) div 4) * int64((h + 3) div 4) * (if f == bfEtc2Alpha: 16 else: 8)
  if size < need or at + 4 + size > data.len: return nil
  result = Bitmap(w: w, h: h, format: f, opaque: f == bfEtc2)
  result.packed = newSeq[byte](etc2Bytes(w, h, f == bfEtc2Alpha))
  copyMem(addr result.packed[0], unsafeAddr data[int(at) + 4], result.packed.len)
  changed(result)
