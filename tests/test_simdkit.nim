## Tests of the kit's own several-pixels-at-a-time loops (retroui/simdkit): each gives the very
## pixels of the plain loop it stands for, with AVX2 and without, every length and offset.

import std/random
import retroui/simdkit

# (0.99.31: no multiply and add fused into one -- FMA -- in this test's build: on ARM clang fuses
# them by default, one rounding not two, and the kit's plain path and this test's own sums, the
# same arithmetic in other shapes, came apart in the last bit (macOS's CI). The paths are checked
# to agree exactly; an app may fuse -- its sums as close)
when defined(gcc) or defined(clang): {.passC: "-ffp-contract=off".}

var r = initRand(7)

proc blendRef(q, c, a: uint32): uint32 =
  # (gfx.nim's blend, as it is: each of the four bytes c a + q (255 - a), rounded like v div 255,
  # c's alpha taken as whole -- since 0.87 the frame's alpha is kept, for a clear window)
  let c = c or 0xFF000000'u32
  for sh in [0, 8, 16, 24]:
    let v = ((c shr sh) and 255) * a + ((q shr sh) and 255) * (255 - a) + 128
    result = result or ((((v + (v shr 8)) shr 8) and 255) shl sh)

proc px(): uint32 = (uint32(r.rand(0xFFFF)) shl 16) or uint32(r.rand(0xFFFF))

proc alphaPx(): uint32 =
  let a = case r.rand(3)
          of 0: 0'u32
          of 1: 255'u32
          else: uint32(r.rand(255))
  (a shl 24) or (px() and 0xFFFFFF'u32)

let lengths = [0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, 33, 64, 100, 257]

for avx in [0'i32, 1]:
  kitForceAvx2(avx)

  block fills:
    for n in lengths:
      for off in 0 .. 3:
        var a = newSeq[uint32](n + 8)
        for i in 0 ..< a.len: a[i] = px()
        var want = a
        let c = px()
        for i in 0 ..< n: want[off + i] = c
        if n > 0: fill32(addr a[off], n, c)
        doAssert a == want, "fill " & $n

  block glyphCoverage:
    var lut: array[256, uint8]
    for i in 0 .. 255: lut[i] = uint8(min(255, i + i div 3))
    for useLut in [false, true]:
      for n in lengths:
        var fp = newSeq[uint32](n + 1)
        var m = newSeq[uint8](n + 1)
        for i in 0 ..< fp.len:
          fp[i] = px()
          m[i] = case r.rand(3)
                 of 0: 0'u8
                 of 1: 255'u8
                 else: uint8(r.rand(255))
        # (runs of nothing and of everything, as a glyph has)
        if n >= 8:
          for i in 0 ..< 4: m[i] = 0
          for i in 4 ..< 8: m[i] = 255
        let col = px()
        var want = fp
        for i in 0 ..< n:
          var a = uint32(m[i])
          if a == 0: continue
          if useLut: a = lut[a]
          want[i] = if a >= 255: col or 0xFF000000'u32 else: blendRef(want[i], col, a)
        if n > 0:
          blendMaskRow(addr fp[0], addr m[0], n, col, if useLut: addr lut[0] else: nil)
        doAssert fp == want, "coverage " & $n & " lut " & $useLut
    # every coverage, through no table and through one that makes some of them nothing and
    # others full early -- under pixels and colors of every kind (the kernel in 16-bit lanes)
    var lut2: array[256, uint8]
    for i in 0 .. 255: lut2[i] = uint8(if i < 6: 0 elif i > 200: 255 else: (i - 6) * 255 div 195)
    for useLut in 0 .. 2:
      for trial in 0 ..< 200:
        var fp = newSeq[uint32](256)
        var m = newSeq[uint8](256)
        for i in 0 ..< 256:
          fp[i] = px()
          m[i] = uint8((i + trial * 37) mod 256)
        let col = if trial mod 7 == 0: 0xFFFFFFFF'u32 elif trial mod 7 == 1: 0'u32 else: px()
        let t = case useLut
                of 1: addr lut[0]
                of 2: addr lut2[0]
                else: nil
        var want = fp
        for i in 0 ..< 256:
          var a = uint32(m[i])
          if a == 0: continue
          if t != nil: a = cast[ptr UncheckedArray[uint8]](t)[a]
          want[i] = if a >= 255: col or 0xFF000000'u32 else: blendRef(want[i], col, a)
        blendMaskRow(addr fp[0], addr m[0], 256, col, t)
        doAssert fp == want, "every coverage, table " & $useLut & " trial " & $trial

  block constCoverage:
    # (one coverage for a whole span -- a see-through card: the values of the mask's kernel)
    for n in lengths:
      for a in [0'u32, 1, 7, 100, 128, 150, 254, 255]:
        var fp = newSeq[uint32](n + 1)
        for i in 0 ..< fp.len: fp[i] = px()
        let col = px() and 0xFFFFFF'u32
        var want = fp
        var m = newSeq[uint8](n + 1)
        for i in 0 ..< n: m[i] = uint8(a)
        if n > 0: blendMaskRow(addr want[0], addr m[0], n, col, nil)
        if n > 0: blendConstRow(addr fp[0], n, col, a)
        doAssert fp == want, "one coverage " & $a & " over " & $n

  block pictureOver:
    for n in lengths:
      var fp = newSeq[uint32](n + 1)
      var sp = newSeq[uint32](n + 1)
      for i in 0 ..< fp.len:
        fp[i] = px()
        sp[i] = alphaPx()
      if n >= 12:
        for i in 0 ..< 4: sp[i] = sp[i] or 0xFF000000'u32
        for i in 4 ..< 8: sp[i] = sp[i] and 0xFFFFFF'u32
      var want = fp
      for i in 0 ..< n:
        let p = sp[i]
        let a = p shr 24
        if a == 255: want[i] = p
        elif a != 0: want[i] = blendRef(want[i], p, a)
      if n > 0: overRow(addr fp[0], addr sp[0], n)
      doAssert fp == want, "over " & $n

  block canvasPixels:
    # (0.98: Canvas 2D's premultiplied pixels made straight, and a color over them)
    proc pmPx(): uint32 =
      let a = case r.rand(3)
              of 0: 0'u32
              of 1: 255'u32
              else: uint32(r.rand(255))
      let c = px()
      (a shl 24) or ((((c shr 16) and 255) * a div 255) shl 16) or
        ((((c shr 8) and 255) * a div 255) shl 8) or ((c and 255) * a div 255)
    proc unpremulRef(c: uint32): uint32 =
      let a = c shr 24
      if a == 255 or a == 0: return (if a == 0: 0'u32 else: c)
      let rr = min(255'u32, ((c shr 16) and 255) * 255 div a)
      let gg = min(255'u32, ((c shr 8) and 255) * 255 div a)
      let bb = min(255'u32, (c and 255) * 255 div a)
      (a shl 24) or (rr shl 16) or (gg shl 8) or bb
    for n in lengths:
      var src = newSeq[uint32](n + 1)
      for i in 0 ..< src.len: src[i] = pmPx()
      if n >= 12:
        for i in 0 ..< 4: src[i] = 0xFF000000'u32 or (src[i] and 0xFFFFFF)
        for i in 4 ..< 8: src[i] = 0
      var dst = newSeq[uint32](n + 1)
      var want = dst
      for i in 0 ..< n: want[i] = unpremulRef(src[i])
      if n > 0: unpremulRow(addr dst[0], addr src[0], n)
      doAssert dst == want, "unpremul " & $n
      for trial in 0 ..< 4:
        let sc = pmPx()
        var d = newSeq[uint32](n + 1)
        for i in 0 ..< d.len: d[i] = pmPx()
        var w = d
        let k = 255'u32 - (sc shr 24)
        for i in 0 ..< n:
          if k == 0: w[i] = sc
          else:
            let c = w[i]
            let rb = (c and 0x00FF00FF'u32) * k + 0x00800080'u32
            let ag = ((c shr 8) and 0x00FF00FF'u32) * k + 0x00800080'u32
            w[i] = sc + ((((rb + ((rb shr 8) and 0x00FF00FF'u32)) shr 8) and 0x00FF00FF'u32) or
                         ((ag + ((ag shr 8) and 0x00FF00FF'u32)) and 0xFF00FF00'u32))
        if n > 0: overConstPm(addr d[0], n, sc)
        doAssert d == w, "over a premultiplied color " & $n

  block widened:
    for k in 1 .. 4:
      for n in lengths:
        var src = newSeq[uint32](n + 1)
        for i in 0 ..< src.len: src[i] = px()
        var dst = newSeq[uint32](n * k + 1)
        var want = dst
        for i in 0 ..< n:
          for j in 0 ..< k: want[i * k + j] = src[i] or 0xFF000000'u32
        if n > 0: widenRow(addr dst[0], addr src[0], n, cint(k))
        doAssert dst == want, "widen " & $n & " x" & $k

  block zoomedRow:
    for n in lengths:
      let w = 50
      var src = newSeq[uint32](w)
      for i in 0 ..< w: src[i] = if r.rand(9) == 0: alphaPx() else: px() or 0xFF000000'u32
      var xs = newSeq[int32](n + 1)
      for i in 0 ..< xs.len: xs[i] = if r.rand(30) == 0: -1'i32 else: int32(r.rand(w - 1))
      var dst = newSeq[uint32](n + 1)
      var want = dst
      var stop = 0
      while stop < n and xs[stop] >= 0 and src[xs[stop]] >= 0xFF000000'u32:
        want[stop] = src[xs[stop]]
        inc stop
      let got = if n > 0: gatherOpaque(addr dst[0], addr src[0], addr xs[0], n) else: 0
      doAssert got == stop, "gather " & $n & ": " & $got & " not " & $stop
      doAssert dst == want, "gather " & $n

  block alphaExtents:
    # (where a layer has something, a row at a time: the first and the last pixel with alpha)
    for n in lengths:
      var row = newSeq[uint32](n + 1)
      for i in 0 ..< n:
        row[i] = if r.rand(3) == 0: (px() and 0x00FFFFFF'u32) or (uint32(r.rand(1 .. 255)) shl 24)
                 else: px() and 0x00FFFFFF'u32
      if n > 0 and r.rand(4) == 0:
        for i in 0 ..< n: row[i] = row[i] and 0x00FFFFFF'u32      # (nothing in it)
      var first = n
      for i in 0 ..< n:
        if (row[i] shr 24) != 0: (first = i; break)
      var last = -1
      for i in countdown(n - 1, 0):
        if (row[i] shr 24) != 0: (last = i; break)
      let f = if n > 0: firstAlpha(addr row[0], n) else: 0
      let l = if n > 0: lastAlpha(addr row[0], n) else: -1
      doAssert f == first and l == last, "alpha extents " & $n & ": " & $f & ", " & $l & " not " & $first & ", " & $last

  block jpegIdct:
    # (the 64-bit loop of jpeg.nim, here as it is)
    proc idctRef(blk: array[64, int32]; o: var array[64, uint8]) =
      template one(s0, s1, s2, s3, s4, s5, s6, s7: int64; t0, t1, t2, t3, x0, x1, x2, x3: untyped) =
        var t0, t1, t2, t3, x0, x1, x2, x3: int64
        block:
          var p2 = s2
          var p3 = s6
          var p1 = (p2 + p3) * 2217
          t2 = p1 + p3 * -7567
          t3 = p1 + p2 * 3135
          p2 = s0
          p3 = s4
          t0 = (p2 + p3) * 4096
          t1 = (p2 - p3) * 4096
          x0 = t0 + t3; x3 = t0 - t3; x1 = t1 + t2; x2 = t1 - t2
          t0 = s7; t1 = s5; t2 = s3; t3 = s1
          p3 = t0 + t2
          var p4 = t1 + t3
          p1 = t0 + t3
          p2 = t1 + t2
          let p5 = (p3 + p4) * 4816
          t0 = t0 * 1223; t1 = t1 * 8410; t2 = t2 * 12586; t3 = t3 * 6149
          p1 = p5 + p1 * -3685
          p2 = p5 + p2 * -10497
          p3 = p3 * -8034
          p4 = p4 * -1597
          t3 += p1 + p4; t2 += p2 + p3; t1 += p2 + p4; t0 += p1 + p3
      var v: array[64, int64]
      for i in 0 .. 7:
        one(int64(blk[i]), int64(blk[8 + i]), int64(blk[16 + i]), int64(blk[24 + i]),
            int64(blk[32 + i]), int64(blk[40 + i]), int64(blk[48 + i]), int64(blk[56 + i]),
            t0, t1, t2, t3, x0, x1, x2, x3)
        x0 += 512; x1 += 512; x2 += 512; x3 += 512
        v[i] = (x0 + t3) shr 10; v[56 + i] = (x0 - t3) shr 10
        v[8 + i] = (x1 + t2) shr 10; v[48 + i] = (x1 - t2) shr 10
        v[16 + i] = (x2 + t1) shr 10; v[40 + i] = (x2 - t1) shr 10
        v[24 + i] = (x3 + t0) shr 10; v[32 + i] = (x3 - t0) shr 10
      template cl(e: int64): uint8 = (let q = e; if q < 0: 0'u8 elif q > 255: 255'u8 else: uint8(q))
      for r in 0 .. 7:
        let k = r * 8
        one(v[k], v[k + 1], v[k + 2], v[k + 3], v[k + 4], v[k + 5], v[k + 6], v[k + 7],
            t0, t1, t2, t3, x0, x1, x2, x3)
        const bias = 65536 + (128 shl 17)
        x0 += bias; x1 += bias; x2 += bias; x3 += bias
        o[k] = cl((x0 + t3) shr 17); o[k + 7] = cl((x0 - t3) shr 17)
        o[k + 1] = cl((x1 + t2) shr 17); o[k + 6] = cl((x1 - t2) shr 17)
        o[k + 2] = cl((x2 + t1) shr 17); o[k + 5] = cl((x2 - t1) shr 17)
        o[k + 3] = cl((x3 + t0) shr 17); o[k + 4] = cl((x3 - t0) shr 17)
    var done, left = 0
    for t in 0 ..< 3000:
      var blk: array[64, int32]
      let big = [8, 300, 2000, 30000, 1_000_000][t mod 5]
      let dense = t mod 7
      for k in 0 ..< 64:
        if k == 0 or r.rand(6) < dense: blk[k] = int32(r.rand(2 * big) - big)
      if t mod 11 == 0:
        for k in 1 ..< 64: blk[k] = 0       # (only the average)
      var want: array[64, uint8]
      idctRef(blk, want)
      var got: array[80, uint8]          # (8 rows 10 apart)
      for k in 0 ..< got.len: got[k] = 77
      if idctBlock(addr blk[0], addr got[0], 10) != 0:
        inc done
        for y in 0 .. 7:
          for x in 0 .. 7: doAssert got[y * 10 + x] == want[y * 8 + x], "idct " & $t
          for x in 8 .. 9:
            if y < 7: doAssert got[y * 10 + x] == 77, "idct wrote past its row"
      else:
        inc left
        for k in 0 ..< got.len: doAssert got[k] == 77, "idct left a block but wrote"
    # (x86 without AVX2: only the blocks of an average done here, the rest left to the loop)
    doAssert done > 200 and left > 0

  block jpegColors:
    for n in lengths:
      var y, cb, cr = newSeq[uint8](n + 1)
      for i in 0 .. n:
        y[i] = uint8(r.rand(255)); cb[i] = uint8(r.rand(255)); cr[i] = uint8(r.rand(255))
      var o = newSeq[uint32](n + 1)
      var want = o
      for i in 0 ..< n:
        let yy = int(y[i]) shl 16 + 32768
        let b0 = int(cb[i]) - 128
        let r0 = int(cr[i]) - 128
        let cr8 = clamp((yy + 91881 * r0) shr 16, 0, 255)
        let cg8 = clamp((yy - 22554 * b0 - 46802 * r0) shr 16, 0, 255)
        let cb8 = clamp((yy + 116130 * b0) shr 16, 0, 255)
        want[i] = 0xFF000000'u32 or (uint32(cr8) shl 16) or (uint32(cg8) shl 8) or uint32(cb8)
      if n > 0: yccRow(addr o[0], addr y[0], addr cb[0], addr cr[0], n)
      doAssert o == want, "ycc " & $n

  block jpegUpsample:
    for vs in 1 .. 2:
      for vw in [2, 3, 5, 8, 9, 16, 17, 40, 101]:
        for w in [2 * vw - 1, 2 * vw]:
          var nr, fr = newSeq[uint8](vw)
          for i in 0 ..< vw:
            nr[i] = uint8(r.rand(255)); fr[i] = uint8(r.rand(255))
          template t(i: int): int = (if vs == 2: 3 * int(nr[i]) + int(fr[i]) else: 4 * int(nr[i]))
          var want = newSeq[uint8](w + 1)
          var t1 = t(0)
          want[0] = uint8((t1 + 2) shr 2)
          for i in 1 ..< vw:
            let t0 = t1
            t1 = t(i)
            if 2 * i - 1 < w: want[2 * i - 1] = uint8((3 * t0 + t1 + 8) shr 4)
            if 2 * i < w: want[2 * i] = uint8((3 * t1 + t0 + 8) shr 4)
          if 2 * vw - 1 < w: want[2 * vw - 1] = uint8((t1 + 2) shr 2)
          var got = newSeq[uint8](w + 1)
          fancyRow(addr got[0], addr nr[0], addr fr[0], vw, w, cint(vs))
          doAssert got == want, "upsample " & $vw & " " & $w & " " & $vs

  block pngFilters:
    proc paeth(a, b, c: int): int =
      let pa = abs(b - c)
      let pb = abs(a - c)
      let pc = abs(a + b - 2 * c)
      if pa <= pb and pa <= pc: a elif pb <= pc: b else: c
    for ch in 1 .. 4:
      for n0 in lengths:
        let n = n0 * ch
        if n == 0: continue
        var cp, up = newSeq[uint8](n)
        for i in 0 ..< n:
          cp[i] = uint8(r.rand(255)); up[i] = uint8(if r.rand(2) == 0: int(cp[i]) else: r.rand(255))
        var sums: array[5, int64]
        pngFilterSums(addr cp[0], addr up[0], n, cint(ch), addr sums[0])
        for kind in 0 .. 4:
          var want = newSeq[uint8](n)
          var sum = 0'i64
          for i in 0 ..< n:
            let x = int(cp[i])
            let a = if i >= ch: int(cp[i - ch]) else: 0
            let b = int(up[i])
            let c = if i >= ch: int(up[i - ch]) else: 0
            let f = case kind
                    of 0: x
                    of 1: x - a
                    of 2: x - b
                    of 3: x - (a + b) div 2
                    else: x - paeth(a, b, c)
            want[i] = uint8(f and 255)
            sum += (if want[i] < 128: int64(want[i]) else: 256 - int64(want[i]))
          doAssert sums[kind] == sum, "png sum " & $kind & " " & $n
          var got = newSeq[uint8](n)
          pngFilterRow(addr got[0], addr cp[0], addr up[0], n, cint(ch), cint(kind))
          doAssert got == want, "png filter " & $kind & " " & $n

  block adler:
    for n in [1, 5, 15, 16, 17, 100, 5551, 5552, 5553, 20000, 100_003]:
      var d = newSeq[uint8](n)
      for i in 0 ..< n: d[i] = uint8(if i mod 3 == 0: 255 else: r.rand(255))
      var s1 = 1'u32
      var s2 = 0'u32
      for x in d:
        s1 = (s1 + x) mod 65521
        s2 = (s2 + s1) mod 65521
      doAssert adlerUpdate(1, addr d[0], n) == ((s2 shl 16) or s1), "adler " & $n

  block cameraAndVideo:
    for pairs in [1, 3, 4, 5, 8, 33]:
      var s = newSeq[uint8](pairs * 4)
      for i in 0 ..< s.len: s[i] = uint8(r.rand(255))
      var want = newSeq[uint32](pairs * 2)
      template clip(v: int): uint32 = uint32(max(0, min(255, v)))
      for k in 0 ..< pairs:
        let i = k * 4
        let y0 = (int(s[i]) - 16) * 298
        let u = int(s[i + 1]) - 128
        let y1 = (int(s[i + 2]) - 16) * 298
        let v = int(s[i + 3]) - 128
        let rr = 409 * v + 128
        let g = -100 * u - 208 * v + 128
        let b = 516 * u + 128
        want[2 * k] = 0xFF000000'u32 or clip((y0 + rr) shr 8) shl 16 or clip((y0 + g) shr 8) shl 8 or
                      clip((y0 + b) shr 8)
        want[2 * k + 1] = 0xFF000000'u32 or clip((y1 + rr) shr 8) shl 16 or clip((y1 + g) shr 8) shl 8 or
                          clip((y1 + b) shr 8)
      var got = newSeq[uint32](pairs * 2)
      yuyvRow(addr got[0], addr s[0], pairs)
      doAssert got == want, "yuyv " & $pairs
    for n in lengths:
      if n == 0: continue
      var p = newSeq[uint32](n)
      for i in 0 ..< n: p[i] = px()
      var want = newSeq[uint8](n)
      for (cr, cg, cb) in [(18492'i32, 36101'i32, 7011'i32), (11966'i32, 40254'i32, 4064'i32)]:
        for i in 0 ..< n:
          let v = ((int(cr) * int((p[i] shr 16) and 255) + int(cg) * int((p[i] shr 8) and 255) +
                    int(cb) * int(p[i] and 255) + 32768) shr 16) + 16
          want[i] = uint8(clamp(v, 16, 235))
        var got = newSeq[uint8](n)
        lumaRow(addr got[0], addr p[0], n, cr, cg, cb)
        doAssert got == want, "luma " & $n

kitForceAvx2(-1)
# ---- a row between two rows of a smaller picture (0.97: glass's blur made big again) ----------------

proc mixRef(a, b, t: uint32): uint32 =
  let u = 256'u32 - t
  let rb = ((a and 0xFF00FF'u32) * u + (b and 0xFF00FF'u32) * t) shr 8
  let ag = (((a shr 8) and 0xFF00FF'u32) * u + ((b shr 8) and 0xFF00FF'u32) * t) shr 8
  (rb and 0xFF00FF'u32) or ((ag and 0xFF00FF'u32) shl 8)

for n in lengths:
  var r0, r1: seq[uint32]
  for i in 0 ..< 40:
    r0.add px()
    r1.add px()
  var xs3: seq[int32]
  for i in 0 ..< max(1, n):
    let a = int32(r.rand(38))
    xs3.add a
    xs3.add a + 1
    xs3.add int32(r.rand(256))
  let ty = uint32(r.rand(256))
  var o = newSeq[uint32](max(1, n))
  if n > 0: bilerpRow(addr o[0], addr r0[0], addr r1[0], addr xs3[0], n, ty)
  for i in 0 ..< n:
    let x0 = int(xs3[3 * i])
    let x1 = int(xs3[3 * i + 1])
    let tx = uint32(xs3[3 * i + 2])
    doAssert o[i] == mixRef(mixRef(r0[x0], r0[x1], tx), mixRef(r1[x0], r1[x1], tx), ty),
             "bilerpRow " & $n & " at " & $i
block vp8Filters:
  # (webp.nim's loop filters as they are, place by place, against the kernel's eight at a time:
  # smooth planes, so the filters are taken, and rough ones, so they are not)
  proc sclip1(v: int): int = (if v < -128: -128 elif v > 127: 127 else: v)
  proc sclip2(v: int): int = (if v < -16: -16 elif v > 15: 15 else: v)
  proc clip8(v: int): uint8 = uint8(if v < 0: 0 elif v > 255: 255 else: v)
  proc refFilter(p: var seq[uint8]; i, s, along, n, thresh, ithresh, hevT, mode: int) =
    let t2 = 2 * thresh + 1
    for k in 0 ..< n:
      let j = i + k * along
      template at(o: int): int = int(p[j + o * s])
      let (p3, p2, p1, p0, q0, q1, q2, q3) = (at(-4), at(-3), at(-2), at(-1), at(0), at(1), at(2), at(3))
      if 4 * abs(p0 - q0) + abs(p1 - q1) > t2: continue
      var hev = true
      if mode != 0:
        if not (abs(p3 - p2) <= ithresh and abs(p2 - p1) <= ithresh and abs(p1 - p0) <= ithresh and
                abs(q3 - q2) <= ithresh and abs(q2 - q1) <= ithresh and abs(q1 - q0) <= ithresh): continue
        hev = abs(p1 - p0) > hevT or abs(q1 - q0) > hevT
      if hev:
        let a = 3 * (q0 - p0) + sclip1(p1 - q1)
        p[j - s] = clip8(p0 + sclip2((a + 3) shr 3))
        p[j] = clip8(q0 - sclip2((a + 4) shr 3))
      elif mode == 1:
        let a = 3 * (q0 - p0)
        let a1 = sclip2((a + 4) shr 3)
        let a2 = sclip2((a + 3) shr 3)
        let a3 = (a1 + 1) shr 1
        p[j - 2 * s] = clip8(p1 + a3); p[j - s] = clip8(p0 + a2)
        p[j] = clip8(q0 - a1); p[j + s] = clip8(q1 - a3)
      else:
        let a = sclip1(3 * (q0 - p0) + sclip1(p1 - q1))
        let a1 = (27 * a + 63) shr 7
        let a2 = (18 * a + 63) shr 7
        let a3 = (9 * a + 63) shr 7
        p[j - 3 * s] = clip8(p2 + a3); p[j - 2 * s] = clip8(p1 + a2); p[j - s] = clip8(p0 + a1)
        p[j] = clip8(q0 - a1); p[j + s] = clip8(q1 - a2); p[j + 2 * s] = clip8(q2 - a3)
  const W = 40
  for round in 0 ..< 3000:
    var plane = newSeq[uint8](W * W)
    let base = r.rand(255)
    let spread = [2, 6, 20, 255][r.rand(3)]
    for v in plane.mitems: v = uint8(clamp(base + r.rand(spread) - spread div 2, 0, 255))
    let n = if r.rand(1) == 0: 8 else: 16
    let across = r.rand(1) == 0              # (an edge between columns, else between rows)
    let (s, along) = if across: (1, W) else: (W, 1)
    let i = 8 * W + 8
    let mode = r.rand(2)
    let (th, it, ht) = (r.rand(70), r.rand(70), r.rand(3))
    var want = plane
    refFilter(want, i, s, along, n, th, it, ht, mode)
    vp8Filter(addr plane[0], i, s, along, n, th, it, ht, mode)
    doAssert plane == want, "vp8Filter mode " & $mode & ", " & $n & " places, round " & $round
block yuvRows:
  # (webp.nim's yuvToArgb, pixel by pixel, against the kernel's eight or four at a time)
  proc clipRgb(v: int): uint32 = uint32(if (v and not 16383) == 0: v shr 6 elif v < 0: 0 else: 255)
  proc yuvRef(y, u, v: int): uint32 =
    let yy = (y * 19077) shr 8
    0xFF000000'u32 or (clipRgb(yy + ((v * 26149) shr 8) - 14234) shl 16) or
      (clipRgb(yy - ((u * 6419) shr 8) - ((v * 13320) shr 8) + 8708) shl 8) or
      clipRgb(yy + ((u * 33050) shr 8) - 17685)
  for n in 0 .. 40:
    var y, u, v = newSeq[uint8](n + 1)
    for i in 0 ..< n:
      y[i] = uint8(r.rand(255)); u[i] = uint8(r.rand(255)); v[i] = uint8(r.rand(255))
    var o = newSeq[uint32](n + 1)
    yuvRow(addr o[0], addr y[0], addr u[0], addr v[0], n)
    for i in 0 ..< n:
      doAssert o[i] == yuvRef(int(y[i]), int(u[i]), int(v[i])), "yuvRow " & $n & " at " & $i
block uncrossRows:
  # (webp.nim's uncross, pixel by pixel, against the kernel's four at a time)
  proc uncrossRef(argb, m: uint32): uint32 =
    let g2r = int(cast[int8](m and 255))
    let g2b = int(cast[int8]((m shr 8) and 255))
    let r2b = int(cast[int8]((m shr 16) and 255))
    let g = int(cast[int8]((argb shr 8) and 255))
    var rr = int((argb shr 16) and 255)
    var b = int(argb and 255)
    rr = (rr + ((g2r * g) shr 5)) and 255
    b = (b + ((g2b * g) shr 5)) and 255
    b = (b + ((r2b * int(cast[int8](rr))) shr 5)) and 255
    (argb and 0xFF00FF00'u32) or (uint32(rr) shl 16) or uint32(b)
  for n in 0 .. 40:
    for round in 0 ..< 20:
      let m = px()
      var a = newSeq[uint32](n + 1)
      for v in a.mitems: v = px()
      var b = a
      uncrossRow(addr b[0], n, m)
      for i in 0 ..< n:
        doAssert b[i] == uncrossRef(a[i], m), "uncrossRow " & $n & " at " & $i
      doAssert b[n] == a[n]
block losslessPredictions:
  # (webp.nim's byte-weighing predictions as they are, against the kernels: random pixels)
  proc clip255(v: int): uint32 = uint32(if v < 0: 0 elif v > 255: 255 else: v)
  for round in 0 ..< 200_000:
    let (a, b, c) = (px(), px(), px())
    var s = 0
    var full, half: uint32
    let ave = (((a xor b) and 0xFEFEFEFE'u32) shr 1) + (a and b)
    for sh in [24, 16, 8, 0]:
      let x = int((a shr sh) and 255)
      let y = int((b shr sh) and 255)
      let z = int((c shr sh) and 255)
      s += abs(y - z) - abs(x - z)
      full = full or (clip255(x + y - z) shl sh)
      let m = int((ave shr sh) and 255)
      half = half or (clip255(m + (m - z) div 2) shl sh)
    doAssert selectPredPx(a, b, c) == (if s <= 0: a else: b), "selectPredPx"
    doAssert clampFullPx(a, b, c) == full, "clampFullPx"
    doAssert clampHalfPx(a, b, c) == half, "clampHalfPx"
# ---- (0.99.1) a video's chroma, outlines' coverage, the mixer, the 3D view's triangles ---------------

import std/math
for n in lengths:
  # (the chroma of 2 x 2 blocks: media.nim's loop)
  var r0, r1: seq[uint32]
  for i in 0 ..< 2 * n + 2:
    r0.add px()
    r1.add px()
  let (cur, cug, cub, cvr, cvg, cvb) = (-9502'i32, -19432'i32, 28788'i32, 28788'i32, -24105'i32, -4683'i32)
  var wu, wv: seq[uint8]
  for x in 0 ..< n:
    var sr, sg, sb = 0'i32
    for q in [r0[2 * x], r0[2 * x + 1], r1[2 * x], r1[2 * x + 1]]:
      sr += int32((q shr 16) and 255)
      sg += int32((q shr 8) and 255)
      sb += int32(q and 255)
    wu.add uint8(clamp((cur * sr + cug * sg + cub * sb + 131072) shr 18 + 128, 16, 240))
    wv.add uint8(clamp((cvr * sr + cvg * sg + cvb * sb + 131072) shr 18 + 128, 16, 240))
  var gu = newSeq[uint8](n + 1)
  var gv = newSeq[uint8](n + 1)
  chromaRow(addr gu[0], addr gv[0], addr r0[0], addr r1[0], n, cur, cug, cub, cvr, cvg, cvb)
  doAssert gu[0 ..< n] == wu and gv[0 ..< n] == wv, "chroma " & $n
  # (coverage: retroui/raster's loop)
  var a = newSeq[float32](n + 1)
  for v in a.mitems: v = float32(r.rand(2.0) - 1.0) * (if r.rand(3) == 0: 3.0 else: 0.3)
  var want = newSeq[uint8](n)
  var acc = 0'f32
  for i in 0 ..< n:
    acc += a[i]
    want[i] = uint8(min(1'f32, abs(acc)) * 255 + 0.5)
  var got = newSeq[uint8](n + 1)
  coverageRow(addr got[0], addr a[0], n)
  doAssert got[0 ..< n] == want, "coverage " & $n
  # (the mixer: mediaaudio's sums and its output)
  for mono in [0'i32, 1]:
    let frames = n
    var src = newSeq[int16](frames * 2 + 2)
    for v in src.mitems: v = int16(r.rand(65535) - 32768)
    var sums = newSeq[float32](frames * 2 + 2)
    for v in sums.mitems: v = float32(r.rand(1.0) - 0.5)
    var wantS = sums
    let g = 0.7'f32 / 32768'f32
    for f in 0 ..< frames:
      if mono == 1:
        let x = (float32(src[f]) * (1 - 0'f32) + float32(src[f + 1]) * 0'f32) * g
        wantS[f * 2] += x
        wantS[f * 2 + 1] += x
      else:
        wantS[f * 2] += (float32(src[f * 2]) * (1 - 0'f32) + float32(src[f * 2 + 2]) * 0'f32) * g
        wantS[f * 2 + 1] += (float32(src[f * 2 + 1]) * (1 - 0'f32) + float32(src[f * 2 + 3]) * 0'f32) * g
    mixAdd(addr sums[0], addr src[0], frames, g, mono)
    doAssert sums == wantS, "mixer sums " & $n & " " & $mono
  var loud = newSeq[float32](n + 1)
  for v in loud.mitems: v = float32(r.rand(2.4) - 1.2)
  var wantO = newSeq[int16](n)
  for i in 0 ..< n:
    var x = loud[i]
    if x > 0.75'f32: x = 0.75'f32 + 0.25'f32 * tanh((x - 0.75'f32) * 4)
    elif x < -0.75'f32: x = -0.75'f32 - 0.25'f32 * tanh((-x - 0.75'f32) * 4)
    wantO[i] = int16(clamp(x * 32767, -32768, 32767))
  var gotO = newSeq[int16](n + 1)
  mixOut(addr gotO[0], addr loud[0], n)
  doAssert gotO[0 ..< n] == wantO, "mixer out " & $n
  # (a triangle's row: view3d's loop)
  for smooth in [0'i32, 1]:
    var t: array[13, float32]
    t[0] = float32(r.rand(4.0) - 2); t[1] = float32(r.rand(40.0) - 2); t[2] = float32(r.rand(40.0) - 20)
    t[3] = 0.37; t[4] = -0.21; t[5] = 0.9; t[6] = 0.013
    t[7] = 0.2; t[8] = 0.5; t[9] = 0.31; t[10] = 0.9; t[11] = 1.3; t[12] = 0.1
    var zb = newSeq[float32](n + 1)
    for v in zb.mitems: v = float32(r.rand(0.5))
    var pxs = newSeq[uint32](n + 1)
    var wz = zb
    var wp = pxs
    let col = (r: 200'u8, g: 120'u8, b: 40'u8)
    for x in 0 ..< n:
      let fx = float32(x)
      let w0 = t[0] + fx * t[3]
      let w1 = t[1] + fx * t[4]
      let w2 = t[2] + fx * t[5]
      if w0 >= 0 and w1 >= 0 and w2 >= 0:
        let l0 = w0 * t[6]
        let l1 = w1 * t[6]
        let l2 = 1'f32 - l0 - l1
        let iz = l0 * t[7] + l1 * t[8] + l2 * t[9]
        if iz > wz[x]:
          wz[x] = iz
          if smooth == 1:
            let k = clamp(l0 * t[10] + l1 * t[11] + l2 * t[12], 0, 1.2)
            wp[x] = 0xFF000000'u32 or (uint32(min(255, int(col.r.float32 * k))) shl 16) or
                    (uint32(min(255, int(col.g.float32 * k))) shl 8) or uint32(min(255, int(col.b.float32 * k)))
          else: wp[x] = 0xFF123456'u32
    triRow(addr pxs[0], addr zb[0], n, addr t[0], 0xFF123456'u32, smooth, 0xC87828'u32)
    doAssert pxs == wp and zb == wz, "triangle row " & $n & " " & $smooth
echo "simdkit ok (AVX2 here: ", kitHasAvx2(), ")"
