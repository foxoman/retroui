## Retro Nim UI: ETC2 and EAC blocks read -- what `retroui/etc2` writes and any KTX file holds --,
## for the processor's drawing and a GPU without them (0.99.22). The kit's own: `retroui/etc2` is
## what an app uses.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

const
  Modifiers: array[8, array[2, int]] = [[2, 8], [5, 17], [9, 29], [13, 42], [18, 60], [24, 80],
                                        [33, 106], [47, 183]]
    ## (ETC1's tables: a pixel the half's color and one of these, up or down)
  Distances = [3, 6, 11, 16, 23, 32, 41, 64]
    ## (the T and H blocks' distances between their paint colors)
  EacTables: array[16, array[8, int]] = [
    [-3, -6, -9, -15, 2, 5, 8, 14], [-3, -7, -10, -13, 2, 6, 9, 12],
    [-2, -5, -8, -13, 1, 4, 7, 12], [-2, -4, -6, -13, 1, 3, 5, 12],
    [-3, -6, -8, -12, 2, 5, 7, 11], [-3, -7, -9, -11, 2, 6, 8, 10],
    [-4, -7, -8, -11, 3, 6, 7, 10], [-3, -5, -8, -11, 2, 4, 7, 10],
    [-2, -6, -8, -10, 1, 5, 7, 9], [-2, -5, -8, -10, 1, 4, 7, 9],
    [-2, -4, -8, -10, 1, 3, 7, 9], [-2, -5, -7, -10, 1, 4, 6, 9],
    [-3, -4, -7, -10, 2, 3, 6, 9], [-1, -2, -3, -10, 0, 1, 2, 9],
    [-4, -6, -8, -9, 3, 5, 7, 8], [-3, -5, -7, -9, 2, 4, 6, 8]]
    ## (EAC's tables: a pixel's alpha the block's base and one of these, times its multiplier)

proc etc2Bytes*(w, h: int; alpha: bool): int =
  ## The bytes a `w` x `h` picture takes as ETC2 (8 a 4 x 4 block) or ETC2 with EAC alpha (16):
  ## a picture not of whole blocks has its last blocks partly outside it.
  ((w + 3) div 4) * ((h + 3) div 4) * (if alpha: 16 else: 8)

# ---- reading ---------------------------------------------------------------------------------------

template clamp255(v: int): int = (if v < 0: 0 elif v > 255: 255 else: v)

proc be64(p: openArray[byte]; at: int): uint64 {.inline.} =
  for i in 0 ..< 8: result = (result shl 8) or uint64(p[at + i])

proc colorBlock*(blk: uint64; px: var array[16, uint32]) =
  ## An ETC2 block's colors (its 8 bytes big-endian), opaque, as 0xFFRRGGBB: `px[y * 4 + x]`.
  template bits(hi, lo: int): int = int((blk shr lo) and ((1'u64 shl (hi - lo + 1)) - 1))
  template ext4(v: int): int = (v shl 4) or v
  template ext5(v: int): int = (v shl 3) or (v shr 2)
  template ext6(v: int): int = (v shl 2) or (v shr 4)
  template ext7(v: int): int = (v shl 1) or (v shr 6)
  template argb(r, g, b: int): uint32 =
    0xFF000000'u32 or (uint32(clamp255(r)) shl 16) or (uint32(clamp255(g)) shl 8) or uint32(clamp255(b))
  template index(x, y: int): int =
    let k = x * 4 + y                    # (the pixels column by column)
    (bits(16 + k, 16 + k) shl 1) or bits(k, k)
  let diff = bits(33, 33) == 1
  let flip = bits(32, 32) == 1
  var c1, c2: array[3, int]
  if not diff:
    c1 = [ext4(bits(63, 60)), ext4(bits(55, 52)), ext4(bits(47, 44))]
    c2 = [ext4(bits(59, 56)), ext4(bits(51, 48)), ext4(bits(43, 40))]
  else:
    let r = bits(63, 59)
    let g = bits(55, 51)
    let b = bits(47, 43)
    template signed3(v: int): int = (if v >= 4: v - 8 else: v)
    let r2 = r + signed3(bits(58, 56))
    let g2 = g + signed3(bits(50, 48))
    let b2 = b + signed3(bits(42, 40))
    if r2 < 0 or r2 > 31:
      # T: a color, and three around another
      let ca = [ext4((bits(60, 59) shl 2) or bits(57, 56)), ext4(bits(55, 52)), ext4(bits(51, 48))]
      let cb = [ext4(bits(47, 44)), ext4(bits(43, 40)), ext4(bits(39, 36))]
      let d = Distances[(bits(35, 34) shl 1) or bits(32, 32)]
      let paint = [argb(ca[0], ca[1], ca[2]), argb(cb[0] + d, cb[1] + d, cb[2] + d),
                   argb(cb[0], cb[1], cb[2]), argb(cb[0] - d, cb[1] - d, cb[2] - d)]
      for y in 0 .. 3:
        for x in 0 .. 3: px[y * 4 + x] = paint[index(x, y)]
      return
    if g2 < 0 or g2 > 31:
      # H: two colors, each a pair around it
      let r1 = bits(62, 59)
      let g1 = (bits(58, 56) shl 1) or bits(52, 52)
      let b1 = (bits(51, 51) shl 3) or bits(49, 47)
      let r2h = bits(46, 43)
      let g2h = bits(42, 39)
      let b2h = bits(38, 35)
      let order = if ((r1 shl 8) or (g1 shl 4) or b1) >= ((r2h shl 8) or (g2h shl 4) or b2h): 1 else: 0
      let d = Distances[(bits(34, 34) shl 2) or (bits(32, 32) shl 1) or order]
      let ca = [ext4(r1), ext4(g1), ext4(b1)]
      let cb = [ext4(r2h), ext4(g2h), ext4(b2h)]
      let paint = [argb(ca[0] + d, ca[1] + d, ca[2] + d), argb(ca[0] - d, ca[1] - d, ca[2] - d),
                   argb(cb[0] + d, cb[1] + d, cb[2] + d), argb(cb[0] - d, cb[1] - d, cb[2] - d)]
      for y in 0 .. 3:
        for x in 0 .. 3: px[y * 4 + x] = paint[index(x, y)]
      return
    if b2 < 0 or b2 > 31:
      # planar: three colors, the block a smooth slope between them
      let ro = ext6(bits(62, 57))
      let go = ext7((bits(56, 56) shl 6) or bits(54, 49))
      let bo = ext6((bits(48, 48) shl 5) or (bits(44, 43) shl 3) or bits(41, 39))
      let rh = ext6((bits(38, 34) shl 1) or bits(32, 32))
      let gh = ext7(bits(31, 25))
      let bh = ext6(bits(24, 19))
      let rv = ext6(bits(18, 13))
      let gv = ext7(bits(12, 6))
      let bv = ext6(bits(5, 0))
      for y in 0 .. 3:
        for x in 0 .. 3:
          px[y * 4 + x] = argb((x * (rh - ro) + y * (rv - ro) + 4 * ro + 2) shr 2,
                               (x * (gh - go) + y * (gv - go) + 4 * go + 2) shr 2,
                               (x * (bh - bo) + y * (bv - bo) + 4 * bo + 2) shr 2)
      return
    c1 = [ext5(r), ext5(g), ext5(b)]
    c2 = [ext5(r2), ext5(g2), ext5(b2)]
  let t1 = bits(39, 37)
  let t2 = bits(36, 34)
  for y in 0 .. 3:
    for x in 0 .. 3:
      let second = if flip: y >= 2 else: x >= 2
      let c = if second: c2 else: c1
      let m = Modifiers[if second: t2 else: t1]
      let d = case index(x, y)
              of 0: m[0]
              of 1: m[1]
              of 2: -m[0]
              else: -m[1]
      px[y * 4 + x] = argb(c[0] + d, c[1] + d, c[2] + d)

proc alphaBlock*(blk: uint64; px: var array[16, uint32]) =
  ## An EAC block's alpha into `px`'s top byte.
  let base = int(blk shr 56)
  let mul = int((blk shr 52) and 15)
  let tab = EacTables[int((blk shr 48) and 15)]
  for k in 0 ..< 16:                       # (column by column: x = k div 4, y = k mod 4)
    let idx = int((blk shr (45 - 3 * k)) and 7)
    let a = clamp255(base + tab[idx] * mul)
    let p = (k mod 4) * 4 + k div 4
    px[p] = (px[p] and 0x00FFFFFF'u32) or (uint32(a) shl 24)

proc etc2Decode*(w, h: int; blocks: openArray[byte]; alpha: bool; into: var seq[uint32]) =
  ## A `w` x `h` picture's ETC2 blocks (with EAC alpha: `alpha`) as 0xAARRGGBB, row by row, into
  ## `into`: what the processor draws, and a GPU without ETC2 is sent.
  let bb = if alpha: 16 else: 8
  into.setLen(0)
  if w <= 0 or h <= 0 or blocks.len < etc2Bytes(w, h, alpha): return
  into.setLen(w * h)
  let bw = (w + 3) div 4
  var px: array[16, uint32]
  for by in 0 ..< (h + 3) div 4:
    for bx in 0 ..< bw:
      let at = (by * bw + bx) * bb
      if alpha:
        colorBlock(be64(blocks, at + 8), px)
        alphaBlock(be64(blocks, at), px)
      else: colorBlock(be64(blocks, at), px)
      for y in 0 .. 3:
        let py = by * 4 + y
        if py >= h: break
        for x in 0 .. 3:
          let pxx = bx * 4 + x
          if pxx < w: into[py * w + pxx] = px[y * 4 + x]

