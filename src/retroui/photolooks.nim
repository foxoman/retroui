## Looks for photos, as the photographers' plug-ins of the 2000s and 2010s gave them, made here for
## every system the kit runs on (0.90):
##
## - control points (`controlPoints`): a point put on the photo changes the brightness, the
##   contrast, the saturation and the warmth of the colors like the one under it, near it -- no
##   mask to paint;
## - the looks (`Looks`, `lookFn`): Detail Extractor, Tonal Contrast, Pro Contrast, Glamour Glow,
##   Darken or Lighten Center, a graduated filter, a polarizer, the Orton glow, day for night;
##   several kept together as a recipe (`Recipe`, `recipeFn`, `recipeText`, `parseRecipe`);
## - black and white (`blackAndWhiteStudio`): a lens filter's color, the structure, grain by tone,
##   sepia, selenium or split toning, burned edges;
## - film (`halation`, `lightLeak`, `filmDust`, `filmBorder`);
## - luminosity masks (`luminosityMaskOf`): Lights, Darks and Midtones 1 to 5, and the eleven
##   zones, to select or to mask with.
##
## Each is a `FilterFn` (`retroui/photofx`): `d.applyFilter(margin, f)` runs it on the current layer
## in the selection, `previewFilter` shows it in a dialog.
##
## .. code-block:: nim
##   d.beginStep("Detail Extractor")
##   d.applyFilter(0, lookFn(lkDetailExtractor, @[60.0, 25.0]))
##   d.endStep()
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, strutils]
import gfx, photo, photofx, photomore, parallel

template pixPtr(s: seq[uint32]): ptr UncheckedArray[uint32] =
  cast[ptr UncheckedArray[uint32]](if s.len > 0: unsafeAddr s[0] else: nil)
template fPtr(s: seq[float32]): ptr UncheckedArray[float32] =
  cast[ptr UncheckedArray[float32]](if s.len > 0: unsafeAddr s[0] else: nil)

proc c255(x: float): int {.inline.} = clamp(int(x * 255 + 0.5), 0, 255)
proc smooth01(a, b, x: float): float {.inline.} =
  ## (0 at `a`, 1 at `b`, smooth between: `b` may be below `a`)
  let d = b - a
  let t = if abs(d) < 1e-9: (if (x - a) * (if d < 0: -1.0 else: 1.0) >= 0: 1.0 else: 0.0)
          else: clamp((x - a) / d, 0.0, 1.0)
  t * t * (3 - 2 * t)

proc hash01*(x, y, seed: int): float {.inline.} =
  ## A number 0..1 the same for the same `x`, `y` and `seed` (grain, dust, the render filters).
  var h = uint32(x) * 374761393'u32 + uint32(y) * 668265263'u32 + uint32(seed) * 2246822519'u32
  h = (h xor (h shr 13)) * 1274126177'u32
  h = h xor (h shr 16)
  float(h and 0xFFFFFF) / float(0xFFFFFF)

proc areaIn*(area, inner: Rect): Rect =
  ## Where `area` (a part of the layer: the selection's rectangle) is in the picture a filter is
  ## given (`filterOrigin`), so that a filter that places something in it -- a light, a frame, a
  ## center -- places it the same in a dialog's preview of a piece of it; `inner` when `area` is
  ## empty.
  if area.w <= 0 or area.h <= 0: inner
  else: rect(area.x - filterOrigin.x, area.y - filterOrigin.y, area.w, area.h)

# ---- control points ------------------------------------------------------------------------------

type
  ControlPoint* = object
    ## A point put on the photo: it changes the colors like the one under it, near it.
    x*, y*: float            ## where, 0..1 across and down the part worked on
    size*: float             ## how far it reaches, 0..1 of the part's longer side
    brightness*, contrast*, saturation*, warmth*: float   ## -100..100
    color*: uint32           ## the color it works on (0: the one under it, read as it runs)

proc pointColor*(src: Img; inner: Rect; p: ControlPoint): uint32 =
  ## The color under point `p` of the part `inner` (the 5 x 5 pixels round it, averaged).
  let cx = inner.x + int(p.x * float(inner.w - 1))
  let cy = inner.y + int(p.y * float(inner.h - 1))
  var r, g, b, n = 0
  for dy in -2 .. 2:
    for dx in -2 .. 2:
      let q = src.at(cx + dx, cy + dy)
      r += rOf(q); g += gOf(q); b += bOf(q)
      inc n
  argb(255, r div n, g div n, b div n)

proc controlPoints*(points: seq[ControlPoint]; area = Rect()): FilterFn =
  ## The control points' changes: each pixel changed by the points whose color it is like
  ## (lightness and hue), the nearer the more -- where two points reach, by both in their measure.
  ## The points are placed in `area` (of the layer, `areaIn`; empty: the part worked on).
  if points.len == 0:
    return proc (src: Img; inner: Rect): Img = src
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let a = areaIn(area, inner)
    var pts = points
    var cols: seq[(float, float, float)]
    for p in pts.mitems:
      let c = if p.color != 0: p.color else: pointColor(src, a, p)
      cols.add (rOf(c) / 255, gOf(c) / 255, bOf(c) / 255)
    let side = float(max(a.w, a.h))
    let sp = pixPtr(src.px)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for xx in 0 ..< inner.w:
        let x = inner.x + xx
        let i = y * w + x
        let p = sp[i]
        var r = rOf(p) / 255
        var g = gOf(p) / 255
        var b = bOf(p) / 255
        var wsum, br, ct, st, wm = 0.0
        for k in 0 ..< pts.len:
          let q = pts[k]
          let dx = (float(x - a.x) - q.x * float(a.w - 1)) / max(1.0, q.size * side)
          let dy = (float(y - a.y) - q.y * float(a.h - 1)) / max(1.0, q.size * side)
          let d2 = dx * dx + dy * dy
          if d2 > 4: continue
          let (cr, cg, cb) = cols[k]
          let cd = (r - cr) * (r - cr) * 0.30 + (g - cg) * (g - cg) * 0.59 + (b - cb) * (b - cb) * 0.11
          let wk = exp(-d2 * 1.6) * exp(-cd / 0.018)
          wsum += wk
          br += wk * q.brightness
          ct += wk * q.contrast
          st += wk * q.saturation
          wm += wk * q.warmth
        if wsum < 1e-4: continue
        let n = max(1.0, wsum)     # (two points over one pixel: by both, not twice)
        br /= n * 100; ct /= n * 100; st /= n * 100; wm /= n * 100
        let l0 = r * 0.299 + g * 0.587 + b * 0.114
        r += br * 0.5; g += br * 0.5; b += br * 0.5
        let k = 1 + ct
        r = (r - l0) + (l0 - 0.5) * k + 0.5
        g = (g - l0) + (l0 - 0.5) * k + 0.5
        b = (b - l0) + (l0 - 0.5) * k + 0.5
        let l1 = r * 0.299 + g * 0.587 + b * 0.114
        let s = 1 + st
        r = l1 + (r - l1) * s; g = l1 + (g - l1) * s; b = l1 + (b - l1) * s
        r += wm * 0.12; b -= wm * 0.12; g += wm * 0.02
        op[i] = (p and 0xFF000000'u32) or (uint32(c255(r)) shl 16) or (uint32(c255(g)) shl 8) or
                uint32(c255(b))
    o

# ---- the looks ------------------------------------------------------------------------------------

type
  Look* = enum
    ## The looks (`lookFn`): each a few numbers, as `lookParams` lists them.
    lkDetailExtractor = "Detail Extractor", lkTonalContrast = "Tonal Contrast",
    lkProContrast = "Pro Contrast", lkGlamourGlow = "Glamour Glow", lkDarkenCenter = "Darken Center",
    lkLightenCenter = "Lighten Center", lkGraduated = "Graduated Filter", lkPolarizer = "Polarizer",
    lkOrton = "Orton Glow", lkDayForNight = "Day for Night"

  LookParam* = tuple[label: string; lo, hi, val: float; choices: seq[string]]
    ## A look's setting: a number `lo` .. `hi`, or one of `choices`.

const GraduatedColors* = ["Neutral", "Blue Sky", "Sunset Orange", "Tobacco", "Mint"]
  ## (a graduated filter's colors)

proc lookParams*(k: Look): seq[LookParam] =
  ## A look's settings, their ranges and where they start.
  proc n(l: string; a, b, v: float): LookParam = (l, a, b, v, newSeq[string]())
  case k
  of lkDetailExtractor: @[n("Amount:", 0, 100, 50), n("Size:", 1, 100, 25)]
  of lkTonalContrast: @[n("Highlights:", -100, 100, 30), n("Midtones:", -100, 100, 40),
                        n("Shadows:", -100, 100, 30), n("Saturation:", -100, 100, 0)]
  of lkProContrast: @[n("Remove Cast:", 0, 100, 30), n("Contrast:", -100, 100, 20),
                      n("Dynamic Contrast:", 0, 100, 40)]
  of lkGlamourGlow: @[n("Glow:", 0, 100, 40), n("Saturation:", -100, 100, 10), n("Warmth:", -100, 100, 15)]
  of lkDarkenCenter, lkLightenCenter:
    @[n("Amount:", 0, 100, 40), n("Size:", 5, 100, 50), n("Across:", 0, 100, 50), n("Down:", 0, 100, 50)]
  of lkGraduated: @[("Color:", 0.0, float(GraduatedColors.high), 0.0, @GraduatedColors),
                    n("Strength:", 0, 100, 50), n("Position:", 0, 100, 50), n("Softness:", 1, 100, 50),
                    n("Angle:", -180, 180, 0)]
  of lkPolarizer: @[n("Strength:", 0, 100, 60), n("Rotation:", 0, 180, 90)]
  of lkOrton: @[n("Blur:", 1, 100, 20), n("Glow:", 0, 100, 60), n("Mix:", 0, 100, 50)]
  of lkDayForNight: @[n("Amount:", 0, 100, 80), n("Brightness:", -100, 100, -20)]

proc lookValues*(k: Look; v: seq[float] = @[]): seq[float] =
  ## A look's settings: `v`, and those missing as they start (`lookParams`).
  result = v
  let ps = lookParams(k)
  for i in result.len ..< ps.len: result.add ps[i].val

proc localDetail(src: Img; radius: float): (Plane, Plane) =
  ## (the lightness and its blur at `radius`: their difference is the detail of that size)
  let L = lumaPlane(src)
  (L, gaussPlane(L, radius))

proc scaleLight(p: uint32; l0, l1: float): uint32 {.inline.} =
  ## (`p` made lighter or darker from `l0` to `l1`, its color kept)
  let r = rOf(p) / 255
  let g = gOf(p) / 255
  let b = bOf(p) / 255
  var nr, ng, nb: float
  if l0 > 0.004:
    let k = l1 / l0
    nr = r * k; ng = g * k; nb = b * k
    # (past white: what is over spread to the others, so it goes white, not off its hue)
    let over = max(nr, max(ng, nb)) - 1
    if over > 0:
      nr = min(1.0, nr + over * 0.5); ng = min(1.0, ng + over * 0.5); nb = min(1.0, nb + over * 0.5)
  else:
    nr = r + l1 - l0; ng = g + l1 - l0; nb = b + l1 - l0
  (p and 0xFF000000'u32) or (uint32(c255(nr)) shl 16) or (uint32(c255(ng)) shl 8) or uint32(c255(nb))

proc satWarm(p: uint32; sat, warm: float): uint32 {.inline.} =
  var r = rOf(p) / 255
  var g = gOf(p) / 255
  var b = bOf(p) / 255
  let l = r * 0.299 + g * 0.587 + b * 0.114
  let s = 1 + sat
  r = l + (r - l) * s; g = l + (g - l) * s; b = l + (b - l) * s
  r += warm * 0.10; g += warm * 0.02; b -= warm * 0.10
  (p and 0xFF000000'u32) or (uint32(c255(r)) shl 16) or (uint32(c255(g)) shl 8) or uint32(c255(b))

proc lookFn*(k: Look; values: seq[float]; area = Rect()): FilterFn =
  ## The look `k` with its settings (`lookParams`; missing ones as they start); what is placed --
  ## a center, a graduated filter -- placed in `area` (of the layer, `areaIn`; empty: the part
  ## worked on).
  let v = lookValues(k, values)
  case k
  of lkDetailExtractor:
    # (the detail of about `size` pixels made stronger, the shadows and the light brought nearer:
    # a scene's every part shows its texture)
    let amount = v[0] / 100
    let size = v[1]
    result = proc (src: Img; inner: Rect): Img =
      let src {.cursor.} = src
      var o = src
      let (L, B) = localDetail(src, size)
      let lp = fPtr(L.v)
      let bp = fPtr(B.v)
      let sp = pixPtr(src.px)
      let op = pixPtr(o.px)
      parallelFor(src.px.len, proc (lo, hi: int) =
        for i in lo ..< hi:
          let l = lp[i].float
          let m = bp[i].float
          var t = l + (l - m) * amount * 3.0
          t = t + (0.5 - m) * amount * 0.45          # (the large parts' light brought together)
          op[i] = scaleLight(sp[i], l, clamp(t, 0.0, 1.0)), grain = 4096)
      o
  of lkTonalContrast:
    let (hi, mid, sh, sat) = (v[0] / 100, v[1] / 100, v[2] / 100, v[3] / 100)
    result = proc (src: Img; inner: Rect): Img =
      let src {.cursor.} = src
      var o = src
      let L = lumaPlane(src)
      let B1 = gaussPlane(L, 3)
      let B2 = gaussPlane(L, 12)
      let lp = fPtr(L.v)
      let b1 = fPtr(B1.v)
      let b2 = fPtr(B2.v)
      let sp = pixPtr(src.px)
      let op = pixPtr(o.px)
      parallelFor(src.px.len, proc (lo, hi2: int) =
        for i in lo ..< hi2:
          let l = lp[i].float
          let wh = smooth01(0.45, 0.85, l)
          let ws = 1 - smooth01(0.15, 0.55, l)
          let wm = max(0.0, 1 - wh - ws)
          let amt = hi * wh + mid * wm + sh * ws
          let det = (l - b1[i].float) * 0.6 + (l - b2[i].float) * 0.8
          let t = clamp(l + det * amt * 2.2, 0.0, 1.0)
          op[i] = satWarm(scaleLight(sp[i], l, t), sat, 0), grain = 4096)
      o
  of lkProContrast:
    let (cast0, con, dyn) = (v[0] / 100, v[1] / 100, v[2] / 100)
    result = proc (src: Img; inner: Rect): Img =
      let src {.cursor.} = src
      var o = src
      # (the cast: the average color pulled toward gray by `cast0`)
      var sr, sg, sb = 0.0
      var n = 0
      var i = 0
      let step = max(1, src.px.len div 40000)
      while i < src.px.len:
        let p = src.px[i]
        sr += rOf(p).float; sg += gOf(p).float; sb += bOf(p).float
        inc n
        i += step
      let avg = (sr + sg + sb) / float(3 * max(1, n))
      let kr = if sr > 0: 1 + (avg * float(n) / sr - 1) * cast0 else: 1.0
      let kg = if sg > 0: 1 + (avg * float(n) / sg - 1) * cast0 else: 1.0
      let kb = if sb > 0: 1 + (avg * float(n) / sb - 1) * cast0 else: 1.0
      let L = lumaPlane(src)
      let B = gaussPlane(L, 16)
      let lp = fPtr(L.v)
      let bp = fPtr(B.v)
      let sp = pixPtr(src.px)
      let op = pixPtr(o.px)
      parallelFor(src.px.len, proc (lo, hi: int) =
        for i in lo ..< hi:
          let p = sp[i]
          let q = (p and 0xFF000000'u32) or (uint32(clamp(int(rOf(p).float * kr), 0, 255)) shl 16) or
                  (uint32(clamp(int(gOf(p).float * kg), 0, 255)) shl 8) or uint32(clamp(int(bOf(p).float * kb), 0, 255))
          let l = lp[i].float
          var t = l + (l - bp[i].float) * dyn * 1.8
          t = 0.5 + (t - 0.5) * (1 + con)
          op[i] = scaleLight(q, max(0.002, lumaOf(q) / 255), clamp(t, 0.0, 1.0)), grain = 4096)
      o
  of lkGlamourGlow:
    let (glow, sat, warm) = (v[0] / 100, v[1] / 100, v[2] / 100)
    result = proc (src: Img; inner: Rect): Img =
      let src {.cursor.} = src
      let b = gaussianBlurImg(src, 10.0 + glow * 20)
      var o = src
      let sp = pixPtr(src.px)
      let bp = pixPtr(b.px)
      let op = pixPtr(o.px)
      parallelFor(src.px.len, proc (lo, hi: int) =
        for i in lo ..< hi:
          let p = sp[i]
          let q = bp[i]
          # (screen: the blur's light over the sharp picture, by `glow`)
          let r = 1 - (1 - rOf(p) / 255) * (1 - rOf(q) / 255 * glow * 0.8)
          let g = 1 - (1 - gOf(p) / 255) * (1 - gOf(q) / 255 * glow * 0.8)
          let bb = 1 - (1 - bOf(p) / 255) * (1 - bOf(q) / 255 * glow * 0.8)
          let m = (p and 0xFF000000'u32) or (uint32(c255(r)) shl 16) or (uint32(c255(g)) shl 8) or uint32(c255(bb))
          op[i] = satWarm(m, sat, warm), grain = 4096)
      o
  of lkDarkenCenter, lkLightenCenter:
    let dark = k == lkDarkenCenter
    let (amount, size, cxp, cyp) = (v[0] / 100, v[1] / 100, v[2] / 100, v[3] / 100)
    result = proc (src: Img; inner: Rect): Img =
      var o = src
      let ar = areaIn(area, inner)
      let cx = float(ar.x) + cxp * float(ar.w)
      let cy = float(ar.y) + cyp * float(ar.h)
      let rad = max(1.0, size * float(max(ar.w, ar.h)) * 0.75)
      let sp = pixPtr(src.px)
      let op = pixPtr(o.px)
      let w = src.w
      parallelRows(inner.h, yy):
        let y = inner.y + yy
        for x in inner.x ..< inner.x + inner.w:
          let d = sqrt((float(x) - cx) ^ 2 + (float(y) - cy) ^ 2) / rad
          let t = smooth01(0.0, 1.6, d)            # (0 at the center, 1 at the edge)
          let k = if dark: 1 - amount * 0.65 * (1 - t) else: 1 - amount * 0.6 * t
          let i = y * w + x
          let p = sp[i]
          let l = lumaOf(p) / 255
          op[i] = scaleLight(p, max(0.002, l), clamp(l * k, 0.0, 1.0))
      o
  of lkGraduated:
    let col = int(v[0])
    let (strength, pos, soft, angle) = (v[1] / 100, v[2] / 100, max(0.01, v[3] / 100), v[4])
    let tint = [(0.0, 0.0, 0.0), (-0.10, 0.0, 0.18), (0.22, 0.06, -0.14), (0.16, 0.06, -0.12),
                (-0.08, 0.14, 0.04)][clamp(col, 0, 4)]
    result = proc (src: Img; inner: Rect): Img =
      var o = src
      let a = degToRad(angle)
      let (ux, uy) = (sin(a), -cos(a))        # (the way "up", turned by `angle`)
      let ar = areaIn(area, inner)
      let cx = float(ar.x) + float(ar.w) / 2
      let cy = float(ar.y) + float(ar.h) / 2
      let half = float(max(ar.w, ar.h)) / 2
      let sp = pixPtr(src.px)
      let op = pixPtr(o.px)
      let w = src.w
      parallelRows(inner.h, yy):
        let y = inner.y + yy
        for x in inner.x ..< inner.x + inner.w:
          # (how far up it is: 1 at the top, 0 at `pos`, softened over `soft`)
          let u = ((float(x) - cx) * ux + (float(y) - cy) * uy) / half      # -1 .. 1
          let t = smooth01(1 - 2 * pos - soft, 1 - 2 * pos + soft, u)
          if t <= 0: continue
          let i = y * w + x
          let p = sp[i]
          let k = strength * t
          var r = rOf(p) / 255
          var g = gOf(p) / 255
          var b = bOf(p) / 255
          r = r * (1 - k * 0.45) + tint[0] * k; g = g * (1 - k * 0.45) + tint[1] * k
          b = b * (1 - k * 0.45) + tint[2] * k
          op[i] = (p and 0xFF000000'u32) or (uint32(c255(r)) shl 16) or (uint32(c255(g)) shl 8) or uint32(c255(b))
      o
  of lkPolarizer:
    let (strength, rot) = (v[0] / 100, v[1])
    let k = strength * pow(sin(degToRad(rot)), 2)     # (as a polarizer turned: the most at 90 degrees)
    result = mapFn(proc (p: uint32): uint32 =
      let (h, s, b) = toHsb(p)
      # (the sky's blues and the water's cyans darker and deeper; the leaves' glare taken off)
      let skyish = max(0.0, 1 - abs(h - 210) / 45) * s
      let leafy = max(0.0, 1 - abs(h - 100) / 50) * s
      let nb = b * (1 - k * (0.45 * skyish + 0.10 * leafy))
      let ns = min(1.0, s * (1 + k * (0.5 * skyish + 0.25 * leafy + 0.1)))
      fromHsb(h, ns, nb, int(p shr 24)))
  of lkOrton:
    let (blur, glow, mixAmt) = (v[0], v[1] / 100, v[2] / 100)
    result = proc (src: Img; inner: Rect): Img =
      let src {.cursor.} = src
      # (Michael Orton's slides: an overexposed sharp one and an overexposed soft one, sandwiched --
      # their product, mixed with the picture)
      var bright = src
      let bp0 = pixPtr(bright.px)
      let gain = 1 + glow * 0.9
      for i in 0 ..< bright.px.len:
        let p = bright.px[i]
        bp0[i] = argb(int(p shr 24), int(rOf(p).float * gain), int(gOf(p).float * gain), int(bOf(p).float * gain))
      let soft = gaussianBlurImg(bright, blur)
      var o = src
      let sp = pixPtr(src.px)
      let bp = pixPtr(bright.px)
      let fp = pixPtr(soft.px)
      let op = pixPtr(o.px)
      parallelFor(src.px.len, proc (lo, hi: int) =
        for i in lo ..< hi:
          let p = sp[i]
          let a = bp[i]
          let b = fp[i]
          let r = (rOf(a) * rOf(b)) div 255
          let g = (gOf(a) * gOf(b)) div 255
          let bb = (bOf(a) * bOf(b)) div 255
          op[i] = mix(p, (p and 0xFF000000'u32) or (uint32(r) shl 16) or (uint32(g) shl 8) or uint32(bb), mixAmt),
        grain = 4096)
      o
  of lkDayForNight:
    let (amount, bright) = (v[0] / 100, v[1] / 100)
    result = mapFn(proc (p: uint32): uint32 =
      let r = rOf(p) / 255
      let g = gOf(p) / 255
      let b = bOf(p) / 255
      let l = r * 0.299 + g * 0.587 + b * 0.114
      # (the light down two stops, the colors gone toward a moonlit blue, the shadows kept)
      let d = pow(l, 1.4) * (0.45 + bright * 0.3)
      let nr = r * (1 - amount) + (d * 0.55) * amount
      let ng = g * (1 - amount) + (d * 0.78) * amount
      let nb = b * (1 - amount) + (d * 1.15 + 0.03) * amount
      (p and 0xFF000000'u32) or (uint32(c255(nr)) shl 16) or (uint32(c255(ng)) shl 8) or uint32(c255(nb)))

proc lookMargin*(k: Look; values: seq[float]): int =
  ## How far round the part worked on a look reads (`applyFilter`'s margin).
  let v = lookValues(k, values)
  case k
  of lkDetailExtractor: int(v[1] * 3) + 4
  of lkTonalContrast: 40
  of lkProContrast: 52
  of lkGlamourGlow: 100
  of lkOrton: int(v[0] * 3) + 4
  else: 0

# ---- recipes: looks kept together ------------------------------------------------------------------

type
  RecipeStep* = tuple[look: Look; values: seq[float]]
  Recipe* = object
    ## Looks put on one after another, kept under a name.
    name*: string
    steps*: seq[RecipeStep]

proc recipeFn*(r: Recipe; area = Rect()): FilterFn =
  ## The recipe's looks, one after another (`area` as `lookFn`'s).
  var fns: seq[FilterFn]
  for s in r.steps: fns.add lookFn(s.look, s.values, area)
  result = proc (src: Img; inner: Rect): Img =
    result = src
    for f in fns: result = f(result, inner)

proc recipeMargin*(r: Recipe): int =
  ## How far round the part worked on the recipe reads.
  for s in r.steps: result = max(result, lookMargin(s.look, s.values))

proc recipeText*(r: Recipe): string =
  ## The recipe as a line of text (kept in a file, a line a recipe): "Name|Look:v,v|Look:v".
  result = r.name.replace("|", "/")
  for s in r.steps:
    result.add "|" & $s.look & ":"
    for i, x in s.values:
      if i > 0: result.add ","
      result.add formatFloat(x, ffDecimal, 1)

proc parseRecipe*(line: string): Recipe =
  ## A recipe from `recipeText`'s line (a look it doesn't know: left out).
  let parts = line.strip.split('|')
  if parts.len == 0: return
  result.name = parts[0]
  for p in parts[1 .. ^1]:
    let kv = p.split(':', 1)
    var found = false
    var k: Look
    for l in Look:
      if $l == kv[0]:
        k = l
        found = true
    if not found: continue
    var vals: seq[float]
    if kv.len > 1:
      for t in kv[1].split(','):
        try: vals.add parseFloat(t.strip) except ValueError: discard
    result.steps.add (k, vals)

proc builtInRecipes*(): seq[Recipe] =
  ## The recipes that come with it.
  @[Recipe(name: "Crisp Landscape", steps: @[(lkPolarizer, @[60.0, 90]), (lkDetailExtractor, @[40.0, 20]),
                                             (lkGraduated, @[1.0, 45, 55, 40, 0])]),
    Recipe(name: "Soft Portrait", steps: @[(lkGlamourGlow, @[35.0, 5, 20]), (lkLightenCenter, @[30.0, 55, 50, 45])]),
    Recipe(name: "Dramatic Street", steps: @[(lkTonalContrast, @[50.0, 60, 40, -30]), (lkDarkenCenter, @[45.0, 50, 50, 50])]),
    Recipe(name: "Dreamy Forest", steps: @[(lkOrton, @[25.0, 60, 55]), (lkGraduated, @[4.0, 30, 50, 60, 0])]),
    Recipe(name: "Moonlight", steps: @[(lkDayForNight, @[85.0, -25]), (lkDarkenCenter, @[35.0, 60, 50, 50])])]

# ---- black and white ------------------------------------------------------------------------------

type
  BwFilter* = enum
    ## The lens filter's color a black-and-white photo is taken through.
    bwNone = "None", bwRed = "Red", bwOrange = "Orange", bwYellow = "Yellow", bwGreen = "Green",
    bwBlue = "Blue"
  BwToning* = enum
    ## How the gray is toned.
    btNone = "None", btSepia = "Sepia", btSelenium = "Selenium", btCool = "Cool", btSplit = "Split"

proc blackAndWhiteStudio*(filter: BwFilter; brightness, contrast, structure, grain: float;
                          toning: BwToning; toneAmount, burnEdges: float; seed = 7; area = Rect()): FilterFn =
  ## A black-and-white photo as the darkroom made one: the colors' weights as a lens filter of
  ## `filter`'s color makes them (a red one darkens a blue sky), `brightness` and `contrast`
  ## (-100..100), `structure` (0..100: the detail made stronger), `grain` (0..100: in the
  ## midtones most, as film's), toned by `toning` (`toneAmount` 0..100), its edges burned
  ## (`burnEdges` 0..100: the edges of `area`, as `areaIn`).
  let wts = case filter
    of bwNone: (0.299, 0.587, 0.114)
    of bwRed: (0.80, 0.20, 0.0)
    of bwOrange: (0.60, 0.35, 0.05)
    of bwYellow: (0.45, 0.50, 0.05)
    of bwGreen: (0.20, 0.70, 0.10)
    of bwBlue: (0.10, 0.25, 0.65)
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    var G = Plane(w: src.w, h: src.h, v: newSeqUninit[float32](src.px.len))
    let gp = fPtr(G.v)
    let sp = pixPtr(src.px)
    parallelFor(src.px.len, proc (lo, hi: int) =
      for i in lo ..< hi:
        let p = sp[i]
        gp[i] = float32(clamp((rOf(p).float * wts[0] + gOf(p).float * wts[1] + bOf(p).float * wts[2]) / 255,
                              0.0, 1.0)), grain = 4096)
    let B = if structure > 0: gaussPlane(G, 6) else: G
    let bp = fPtr(B.v)
    let op = pixPtr(o.px)
    let w = src.w
    let ar = areaIn(area, inner)
    let cx = float(ar.x) + float(ar.w) / 2
    let cy = float(ar.y) + float(ar.h) / 2
    let half = sqrt(float(ar.w * ar.w + ar.h * ar.h)) / 2
    let (br, ct, st, gr, ta, be) = (brightness / 100, contrast / 100, structure / 100, grain / 100,
                                    toneAmount / 100, burnEdges / 100)
    parallelRows(src.h, y):
      for x in 0 ..< w:
        let i = y * w + x
        var g = gp[i].float
        if st > 0: g += (g - bp[i].float) * st * 2.5
        g += br * 0.4
        g = 0.5 + (g - 0.5) * (1 + ct)
        if be > 0:
          let d = sqrt((float(x) - cx) ^ 2 + (float(y) - cy) ^ 2) / max(1.0, half)
          g *= 1 - be * 0.7 * smooth01(0.45, 1.05, d)
        if gr > 0:
          let n = hash01(x, y, seed) + hash01(x + 1, y, seed) - 1     # (-1..1, a bit grouped)
          g += n * gr * 0.18 * (1 - abs(g - 0.5) * 1.4)
        g = clamp(g, 0.0, 1.0)
        var r, gg, b: float
        case toning
        of btNone: (r, gg, b) = (g, g, g)
        of btSepia: (r, gg, b) = (g * 1.07 + 0.02, g * 0.95, g * 0.78)
        of btSelenium: (r, gg, b) = (g * 0.98 + 0.01 * (1 - g), g * 0.94, g * 0.98 + 0.03 * (1 - g))
        of btCool: (r, gg, b) = (g * 0.90, g * 0.97, g * 1.08 + 0.02)
        of btSplit:
          # (the shadows cool, the light warm)
          let t = smooth01(0.2, 0.8, g)
          (r, gg, b) = (g + (t - 0.5) * 0.10, g, g - (t - 0.5) * 0.12)
        if toning != btNone:
          r = g + (r - g) * ta; gg = g + (gg - g) * ta; b = g + (b - g) * ta
        op[i] = (sp[i] and 0xFF000000'u32) or (uint32(c255(r)) shl 16) or (uint32(c255(gg)) shl 8) or uint32(c255(b))
    o

# ---- film ------------------------------------------------------------------------------------------

proc halation*(threshold, radius, strength: float): FilterFn =
  ## Film's halation: the light past `threshold` (0..255) spread `radius` pixels round it, red and
  ## orange as it comes back off the film's base, by `strength` (0..100).
  result = proc (src: Img; inner: Rect): Img =
    var hl = newImg(src.w, src.h)
    let t = threshold / 255
    for i in 0 ..< src.px.len:
      let p = src.px[i]
      let l = lumaOf(p) / 255
      let k = smooth01(t, min(1.0, t + 0.15), l)
      if k > 0: hl.px[i] = argb(255, int(255 * k), int(90 * k), int(30 * k))
      else: hl.px[i] = 0xFF000000'u32
    let b = gaussianBlurImg(hl, radius)
    var o = src
    let s = strength / 100
    for i in 0 ..< src.px.len:
      let p = src.px[i]
      let q = b.px[i]
      o.px[i] = (p and 0xFF000000'u32) or
                (uint32(min(255, rOf(p) + int(rOf(q).float * s))) shl 16) or
                (uint32(min(255, gOf(p) + int(gOf(q).float * s))) shl 8) or
                uint32(min(255, bOf(p) + int(bOf(q).float * s)))
    o

const LeakPlaces* = ["Left", "Right", "Top", "Bottom Corner"]
  ## (where a light leak comes in)
const LeakColors* = ["Warm", "Red", "Magenta", "Gold"]

proc lightLeak*(place, color: int; amount: float; seed = 3; area = Rect()): FilterFn =
  ## Light that leaked into the camera: soft streaks of `color` (`LeakColors`) from `place`
  ## (`LeakPlaces`) of `area` (as `areaIn`), screened over the picture by `amount` (0..100);
  ## `seed` another leak.
  let c = [(1.0, 0.55, 0.20), (1.0, 0.25, 0.15), (0.95, 0.25, 0.55), (1.0, 0.80, 0.30)][clamp(color, 0, 3)]
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let a = amount / 100
    let ar = areaIn(area, inner)
    let iw = float(ar.w)
    let ih = float(ar.h)
    # (three soft blobs placed by the seed, along the side the light came from)
    var blobs: seq[(float, float, float)]
    for k in 0 ..< 3:
      let u = hash01(k, 1, seed)
      let v = hash01(k, 2, seed)
      let rr = (0.25 + 0.35 * hash01(k, 3, seed)) * max(iw, ih)
      let (bx, by) = case clamp(place, 0, 3)
        of 0: (-0.05 * iw, v * ih)
        of 1: (1.05 * iw, v * ih)
        of 2: (u * iw, -0.05 * ih)
        else: (iw * (0.9 + 0.1 * u), ih * (0.9 + 0.1 * v))
      blobs.add (bx, by, rr)
    let sp = pixPtr(src.px)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      for xx in 0 ..< inner.w:
        var e = 0.0
        for (bx, by, rr) in blobs:
          let d = sqrt((float(inner.x + xx - ar.x) - bx) ^ 2 + (float(inner.y + yy - ar.y) - by) ^ 2) / rr
          e += exp(-d * d * 2.2)
        e = min(1.0, e) * a
        if e < 0.002: continue
        let i = (inner.y + yy) * w + inner.x + xx
        let p = sp[i]
        let r = 1 - (1 - rOf(p) / 255) * (1 - c[0] * e)
        let g = 1 - (1 - gOf(p) / 255) * (1 - c[1] * e)
        let b = 1 - (1 - bOf(p) / 255) * (1 - c[2] * e)
        op[i] = (p and 0xFF000000'u32) or (uint32(c255(r)) shl 16) or (uint32(c255(g)) shl 8) or uint32(c255(b))
    o

proc filmDust*(amount, size: float; seed = 11): FilterFn =
  ## Dust and hairs on old film: light and dark specks and a few hairs, `amount` (0..100) of them,
  ## about `size` pixels (1..10); `seed` other ones.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let n = int(amount / 100 * float(inner.w * inner.h) / 4000) + 1
    proc put(x, y: int; light: bool; k: float) =
      if x < inner.x or y < inner.y or x >= inner.x + inner.w or y >= inner.y + inner.h: return
      let i = y * o.w + x
      let p = o.px[i]
      o.px[i] = mix(p, (p and 0xFF000000'u32) or (if light: 0xF4F0E8'u32 else: 0x141210'u32), k)
    for k in 0 ..< n:
      let cx = inner.x + int(hash01(k, 7, seed) * float(inner.w))
      let cy = inner.y + int(hash01(k, 8, seed) * float(inner.h))
      let light = hash01(k, 9, seed) > 0.55
      let r = max(1.0, size * (0.3 + hash01(k, 10, seed)))
      if hash01(k, 11, seed) < 0.08:
        # (a hair: a curve a few dozen pixels long)
        var x = cx.float
        var y = cy.float
        var ang = hash01(k, 12, seed) * 2 * PI
        for s in 0 ..< int(20 + 60 * hash01(k, 13, seed)):
          put(int(x), int(y), light, 0.8)
          ang += (hash01(k, 100 + s, seed) - 0.5) * 0.35
          x += cos(ang)
          y += sin(ang)
      else:
        let ri = int(ceil(r))
        for dy in -ri .. ri:
          for dx in -ri .. ri:
            let d = sqrt(float(dx * dx + dy * dy)) / r
            if d <= 1: put(cx + dx, cy + dy, light, 0.85 * (1 - d * d))
    o

const FilmBorders* = ["Black Frame", "Sprocket Holes", "Instant Print", "Rough Edges"]

proc filmBorder*(kind: int; width: float; seed = 5; area = Rect()): FilterFn =
  ## A film's edge drawn round the part worked on: a black frame with rounded corners, a 35 mm
  ## strip's sprocket holes, an instant print's white border (wider at its foot), or rough black
  ## edges (`FilmBorders`) of `area` (as `areaIn`); `width` (1..20) % of the shorter side.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let side = float(min(ar.w, ar.h))
    let bw = max(1.0, width / 100 * side)
    let w = src.w
    for yy in 0 ..< inner.h:
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx - ar.x)
        let y = float(inner.y + yy - ar.y)
        let dl = x
        let dr = float(ar.w - 1) - x
        let dt = y
        let db = float(ar.h - 1) - y
        var cover = 0.0           # (0: the picture, 1: the border)
        var col = 0xFF000000'u32
        case clamp(kind, 0, 3)
        of 0:
          let m = min(min(dl, dr), min(dt, db))
          # (rounded corners inside the frame)
          let rr = bw * 0.8
          let ix = if dl < bw + rr: bw + rr - dl elif dr < bw + rr: bw + rr - dr else: 0.0
          let iy = if dt < bw + rr: bw + rr - dt elif db < bw + rr: bw + rr - db else: 0.0
          cover = if m < bw: 1.0 elif ix > 0 and iy > 0 and sqrt(ix * ix + iy * iy) > rr: 1.0 else: 0.0
        of 1:
          let band = bw * 1.6
          if dt < band or db < band:
            cover = 1.0
            # (the holes: rounded rectangles along the band)
            let pitch = bw * 1.9
            let hx = (x mod pitch) - pitch / 2
            let hy = (if dt < band: dt else: db) - band / 2
            if abs(hx) < pitch * 0.28 and abs(hy) < band * 0.28: col = 0xFFE8E4DA'u32
        of 2:
          col = 0xFFF6F4EE'u32
          if dl < bw or dr < bw or dt < bw or db < bw * 3.2: cover = 1.0
        else:
          let jag = (hash01(int(x / 3), int(y / 3), seed) - 0.5) * bw * 0.9
          if min(min(dl, dr), min(dt, db)) < bw + jag: cover = 1.0
        if cover > 0:
          let i = (inner.y + yy) * w + inner.x + xx
          o.px[i] = col
    o

# ---- luminosity masks ------------------------------------------------------------------------------

type
  LumMask* = enum
    ## Masks made of the picture's own lightness (`luminosityMaskOf`).
    lmLights = "Lights", lmDarks = "Darks", lmMidtones = "Midtones", lmZone = "Zone"

proc luminosityMaskOf*(L: Plane; kind: LumMask; level: int): seq[uint8] =
  ## A mask of the lightness `L` (`lumaPlane`): Lights `level` (1..5) the light parts, each
  ## level narrower (the lightness to the `level`th power); Darks the dark ones; Midtones what
  ## neither the Lights nor the Darks of that level hold (the two left out, one by the other),
  ## full at middle gray; Zone `level` (0..10) a band of
  ## lightness round `level` tenths, as the zone system's.
  result = newSeq[uint8](L.v.len)
  let n = clamp(level, 1, 5).float
  let lp = fPtr(L.v)
  let op = cast[ptr UncheckedArray[uint8]](if result.len > 0: addr result[0] else: nil)
  let z = clamp(level, 0, 10).float / 10
  parallelFor(L.v.len, proc (lo, hi: int) =
    for i in lo ..< hi:
      let l = clamp(lp[i].float, 0.0, 1.0)
      let v = case kind
        of lmLights: pow(l, n)
        of lmDarks: pow(1 - l, n)
        of lmMidtones: (1 - pow(l, n)) * (1 - pow(1 - l, n)) / pow(1 - pow(0.5, n), 2)
        of lmZone: max(0.0, 1 - abs(l - z) * 10 / 1.5)
      op[i] = uint8(clamp(int(v * 255 + 0.5), 0, 255)), grain = 4096)
