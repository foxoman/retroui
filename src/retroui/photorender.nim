## Render, distort and effect filters of the kind photographers and designers added to their photo
## program as plug-ins, made here for every system the kit runs on (0.90):
##
## - light and lens (`anamorphicFlare`, `lightRays`, `bokeh`, `lensDirt`, `chromaticAberration`);
## - projections (`littlePlanet` -- and its rabbit hole --, `fisheyeToFlat`, `panoramaToCube`,
##   `droste`) and `waterReflection`;
## - pictures made from nothing (`planet`, `starfield`, `fractal`, `pageCurl`, `noiseTexture`) and
##   `seamlessTile`;
## - pixels made something else (`pixelSort`, `lowPoly`, `comicInk`, `anaglyph`, `asciiArt`);
## - effects on a layer's shape -- type, a logo, a shape (`chromeEffect`, `glassEffect`,
##   `fireEffect`, `icicles`, `fur`, `waterDrops`, `motionTrail`, `melt`, `shatter`, `burntEdges`,
##   `crumple`): on a Smart Object they stay changeable, as its smart filters.
##
## Each is a `FilterFn` (`retroui/photofx`). What a filter places -- a light, a center, a horizon --
## it places in `area` (the selection's rectangle in the layer, as `areaIn`), the same in a preview
## of a piece of it; a projection reads all of the area (its margin `renderMargin`).
##
## .. code-block:: nim
##   d.beginStep("Little Planet")
##   d.applyFilter(renderMargin, littlePlanet(0, 100, area = d.workRect))
##   d.endStep()
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, algorithm]
import gfx, photo, photofx, photomore, photolooks, parallel

template pixPtr(s: seq[uint32]): ptr UncheckedArray[uint32] =
  cast[ptr UncheckedArray[uint32]](if s.len > 0: unsafeAddr s[0] else: nil)

const renderMargin* = 1 shl 20
  ## The margin of a filter that reads all of its area (a projection): the whole layer is given.

proc c255(x: float): int {.inline.} = clamp(int(x * 255 + 0.5), 0, 255)
proc rgbF(r, g, b: float; a = 255): uint32 {.inline.} =
  (uint32(clamp(a, 0, 255)) shl 24) or (uint32(c255(r)) shl 16) or (uint32(c255(g)) shl 8) or uint32(c255(b))
proc smooth01(a, b, x: float): float {.inline.} =
  ## (0 at `a`, 1 at `b`, smooth between: `b` may be below `a`)
  let d = b - a
  let t = if abs(d) < 1e-9: (if (x - a) * (if d < 0: -1.0 else: 1.0) >= 0: 1.0 else: 0.0)
          else: clamp((x - a) / d, 0.0, 1.0)
  t * t * (3 - 2 * t)
proc screen(p: uint32; r, g, b: float): uint32 {.inline.} =
  rgbF(1 - (1 - rOf(p) / 255) * (1 - clamp(r, 0.0, 1.0)), 1 - (1 - gOf(p) / 255) * (1 - clamp(g, 0.0, 1.0)),
       1 - (1 - bOf(p) / 255) * (1 - clamp(b, 0.0, 1.0)), int(p shr 24))
proc alphaOf(p: uint32): int {.inline.} = int(p shr 24)

proc sampleIn(src: Img; a: Rect; x, y: float): uint32 {.inline.} =
  ## (bilinear, inside `a`: its edges repeated)
  sample(src, clamp(x, a.x.float, float(a.x + a.w - 1)), clamp(y, a.y.float, float(a.y + a.h - 1)))

# ---- noise -------------------------------------------------------------------------------------------

proc grad(h: uint32; x, y: float): float {.inline.} =
  case h and 7
  of 0: x + y
  of 1: -x + y
  of 2: x - y
  of 3: -x - y
  of 4: x
  of 5: -x
  of 6: y
  else: -y

proc hashI(x, y, seed: int): uint32 {.inline.} =
  var h = uint32(x) * 374761393'u32 + uint32(y) * 668265263'u32 + uint32(seed) * 2246822519'u32
  h = (h xor (h shr 13)) * 1274126177'u32
  h xor (h shr 16)

proc perlin*(x, y: float; seed = 0): float =
  ## Perlin's gradient noise at (`x`, `y`): -1..1 (about), smooth, a feature a unit wide.
  let x0 = int(floor(x))
  let y0 = int(floor(y))
  let fx = x - x0.float
  let fy = y - y0.float
  let u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
  let v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
  let a = grad(hashI(x0, y0, seed), fx, fy)
  let b = grad(hashI(x0 + 1, y0, seed), fx - 1, fy)
  let c = grad(hashI(x0, y0 + 1, seed), fx, fy - 1)
  let d = grad(hashI(x0 + 1, y0 + 1, seed), fx - 1, fy - 1)
  (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 0.7

proc fbm*(x, y: float; octaves = 5; seed = 0): float =
  ## Perlin noise of `octaves` sizes, each half the last: -1..1 (about).
  var amp = 0.5
  var f = 1.0
  for o in 0 ..< octaves:
    result += perlin(x * f, y * f, seed + o * 17) * amp
    f *= 2
    amp *= 0.5

proc worley*(x, y: float; seed = 0): tuple[f1, f2: float] =
  ## Worley's cell noise at (`x`, `y`): the distances to the nearest and the next nearest of points
  ## scattered one in each unit square.
  let xi = int(floor(x))
  let yi = int(floor(y))
  result = (9.0, 9.0)
  for dy in -1 .. 1:
    for dx in -1 .. 1:
      let h = hashI(xi + dx, yi + dy, seed)
      let px = float(xi + dx) + float(h and 0xFFFF) / 65535
      let py = float(yi + dy) + float(h shr 16) / 65535
      let d = sqrt((px - x) ^ 2 + (py - y) ^ 2)
      if d < result.f1: result = (d, result.f1)
      elif d < result.f2: result.f2 = d

# ---- light and lens -------------------------------------------------------------------------------------

const FlareColors* = ["Blue", "Warm", "White"]
  ## (an anamorphic flare's colors)

proc anamorphicFlare*(cx, cy, brightness, length: float; color: int; area = Rect()): FilterFn =
  ## A wide lens's flare: a long thin streak across the picture through a light at (`cx`, `cy`)
  ## (0..1 of `area`), its glow and a few oval ghosts; `brightness` (0..200), `length` (0..100 % of
  ## the width), in `color` (`FlareColors`).
  let col = [(0.35, 0.6, 1.0), (1.0, 0.65, 0.3), (1.0, 1.0, 1.0)][clamp(color, 0, 2)]
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let px = float(ar.x) + cx * float(ar.w)
    let py = float(ar.y) + cy * float(ar.h)
    let b = brightness / 100
    let lx = max(1.0, length / 100 * float(ar.w))
    let ly = max(1.0, float(ar.h) * 0.006)
    let mx = float(ar.x) + float(ar.w) / 2
    let my = float(ar.y) + float(ar.h) / 2
    let size = float(max(ar.w, ar.h))
    let sp = pixPtr(src.px)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx)
        let dx = (x - px) / lx
        let dy = (y - py) / ly
        var e = exp(-dy * dy) * exp(-abs(dx) * 3) * 0.9            # (the streak)
        e += exp(-abs(dy) * 0.25) * exp(-abs(dx) * 6) * 0.25         # (its soft spread)
        let r = sqrt((x - px) ^ 2 + (y - py) ^ 2) / size
        let glow = 0.04 / (r + 0.04)
        var gr, gg, gb = 0.0
        for k, t in [0.5, 1.3, 1.8]:
          # (oval ghosts along the line through the middle, wider than high)
          let gx = px + (mx - px) * t * 2
          let gy = py + (my - py) * t * 2
          let d = sqrt(((x - gx) / (size * 0.06)) ^ 2 + ((y - gy) / (size * 0.025)) ^ 2)
          let gk = smooth01(1.0, 0.7, d) * 0.12
          gr += gk * col[0]; gg += gk * col[1]; gb += gk * col[2]
        let i = (inner.y + yy) * w + inner.x + xx
        let k = b * (e + glow * 0.6)
        op[i] = screen(sp[i], k * col[0] + b * glow * 0.4 + b * gr, k * col[1] + b * glow * 0.4 + b * gg,
                       k * col[2] + b * glow * 0.4 + b * gb)
    o

proc lightRays*(cx, cy, length, strength, threshold: float; area = Rect()): FilterFn =
  ## Rays of light from (`cx`, `cy`) (0..1 of `area`): the picture's light parts (past `threshold`,
  ## 0..255) drawn out from that point by `length` (0..100), screened over it by `strength`
  ## (0..200). It reads all of the area (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let ar = areaIn(area, inner)
    let px = float(ar.x) + cx * float(ar.w)
    let py = float(ar.y) + cy * float(ar.h)
    let t = threshold / 255
    # (the light parts, at a quarter of the size: the rays are soft)
    let sw = max(1, ar.w div 4)
    let sh = max(1, ar.h div 4)
    var lit = newSeq[float32](sw * sh * 3)
    for y in 0 ..< sh:
      for x in 0 ..< sw:
        let p = src.at(ar.x + x * 4 + 2, ar.y + y * 4 + 2)
        let k = smooth01(t, min(1.0, t + 0.2), lumaOf(p) / 255)
        let j = (y * sw + x) * 3
        lit[j] = float32(rOf(p) / 255 * k); lit[j + 1] = float32(gOf(p) / 255 * k); lit[j + 2] = float32(bOf(p) / 255 * k)
    let lp = cast[ptr UncheckedArray[float32]](addr lit[0])
    let steps = 40
    let reach = length / 100 * 0.9
    var o = src
    let sp = pixPtr(src.px)
    let op = pixPtr(o.px)
    let w = src.w
    let s = strength / 100
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx)
        var r, g, b = 0.0
        var wsum = 0.0
        for k in 0 ..< steps:
          let f = 1 - reach * float(k) / float(steps)
          let qx = int((px + (x - px) * f - float(ar.x)) / 4)
          let qy = int((py + (y - py) * f - float(ar.y)) / 4)
          let wk = 1 - float(k) / float(steps)
          wsum += wk
          if qx < 0 or qy < 0 or qx >= sw or qy >= sh: continue
          let j = (qy * sw + qx) * 3
          r += lp[j] * wk; g += lp[j + 1] * wk; b += lp[j + 2] * wk
        let i = (inner.y + yy) * w + inner.x + xx
        op[i] = screen(sp[i], r / wsum * s * 2, g / wsum * s * 2, b / wsum * s * 2)
    o

const BokehShapes* = ["Circle", "Hexagon", "Octagon", "Heart", "Star"]
  ## (the shape a highlight takes in `bokeh`)

proc inShape(kind: int; x, y: float): float {.inline.} =
  ## (how much of a point -- x, y over the radius -- is in the shape: 1 inside, 0 out, soft at its
  ## edge)
  case kind
  of 1, 2:
    let n = if kind == 1: 6.0 else: 8.0
    let a = arctan2(y, x)
    let seg = 2 * PI / n
    let r = cos(PI / n) / cos(((a mod seg) + seg) mod seg - seg / 2)
    smooth01(r, r - 0.08, sqrt(x * x + y * y))
  of 3:
    let yy = -y * 1.1 + 0.25
    let v = (x * x + yy * yy - 0.55) ^ 3 - x * x * yy * yy * yy
    if v <= 0: 1.0 else: smooth01(0.02, 0.0, v)
  of 4:
    let a = arctan2(y, x) + PI / 2
    let r = 0.55 + 0.45 * abs(cos(2.5 * a))
    smooth01(r, r - 0.08, sqrt(x * x + y * y))
  else:
    smooth01(1.0, 0.92, sqrt(x * x + y * y))

proc bokeh*(radius, threshold, brightness: float; shape: int; catsEye: float; area = Rect()): FilterFn =
  ## A lens wide open: the picture blurred `radius` pixels, its highlights (past `threshold`,
  ## 0..255) become discs of `shape` (`BokehShapes`), `brightness` (0..200); toward the edges of
  ## `area` they are cut to a cat's eye by `catsEye` (0..100), as a real lens's are.
  result = proc (src: Img; inner: Rect): Img =
    let ar = areaIn(area, inner)
    var o = gaussianBlurImg(src, max(0.5, radius * 0.45))
    let t = threshold / 255
    let r = max(2.0, radius)
    let step = max(1, int(r / 3))
    let cxA = float(ar.x) + float(ar.w) / 2
    let cyA = float(ar.y) + float(ar.h) / 2
    let half = sqrt(float(ar.w * ar.w + ar.h * ar.h)) / 2
    let b = brightness / 100
    let ri = int(ceil(r))
    var acc = newSeq[float32](src.px.len * 3)
    # (each highlight -- the lightest pixel of each small square -- stamped as its disc)
    var y0 = 0
    while y0 < src.h:
      var x0 = 0
      while x0 < src.w:
        var best = -1.0
        var bp = 0'u32
        var bx, by = 0
        for y in y0 ..< min(src.h, y0 + step):
          for x in x0 ..< min(src.w, x0 + step):
            let p = src.px[y * src.w + x]
            let l = lumaOf(p) / 255
            if l > best: (best, bp, bx, by) = (l, p, x, y)
        let k = smooth01(t, min(1.0, t + 0.12), best)
        if k > 0:
          let ex = (float(bx) - cxA) / half
          let ey = (float(by) - cyA) / half
          let off = catsEye / 100 * 0.6
          let e = (r * r * 0.9)
          let cr = rOf(bp) / 255 * k * b / e * float(step * step) * 1.6
          let cg = gOf(bp) / 255 * k * b / e * float(step * step) * 1.6
          let cb = bOf(bp) / 255 * k * b / e * float(step * step) * 1.6
          for dy in -ri .. ri:
            let yy = by + dy
            if yy < inner.y or yy >= inner.y + inner.h: continue
            for dx in -ri .. ri:
              let xx = bx + dx
              if xx < inner.x or xx >= inner.x + inner.w: continue
              let u = float(dx) / r
              let v = float(dy) / r
              var m = inShape(shape, u, v)
              if m <= 0: continue
              if off > 0:
                # (a cat's eye: the disc cut by a second one moved toward the middle)
                let u2 = u + ex * off * 2
                let v2 = v + ey * off * 2
                m *= smooth01(1.0, 0.92, sqrt(u2 * u2 + v2 * v2))
                if m <= 0: continue
              let rim = 1 + 0.35 * smooth01(0.6, 1.0, sqrt(u * u + v * v))
              let j = (yy * src.w + xx) * 3
              acc[j] += float32(cr * m * rim); acc[j + 1] += float32(cg * m * rim); acc[j + 2] += float32(cb * m * rim)
        x0 += step
      y0 += step
    for y in inner.y ..< inner.y + inner.h:
      for x in inner.x ..< inner.x + inner.w:
        let i = y * src.w + x
        let j = i * 3
        if acc[j] + acc[j + 1] + acc[j + 2] > 0:
          o.px[i] = screen(o.px[i], acc[j], acc[j + 1], acc[j + 2])
        o.px[i] = (o.px[i] and 0x00FFFFFF'u32) or (src.px[i] and 0xFF000000'u32)
    o

proc lensDirt*(amount, size: float; seed = 21; area = Rect()): FilterFn =
  ## A dirty lens: smudges and specks that show where the picture is light, as they do against
  ## the sun; `amount` (0..200), `size` (1..100) of the smudges.
  result = proc (src: Img; inner: Rect): Img =
    let ar = areaIn(area, inner)
    let light = gaussianBlurImg(src, max(4.0, float(max(ar.w, ar.h)) * 0.04))
    var o = src
    let sc = 1 / max(8.0, size / 100 * float(max(ar.w, ar.h)) * 0.25)
    let a = amount / 100
    let sp = pixPtr(src.px)
    let lp = pixPtr(light.px)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let u = float(x - ar.x) * sc
        let v = float(y - ar.y) * sc
        var dirt = max(0.0, fbm(u, v, 4, seed) * 1.6 + 0.1)          # (smudges)
        let c = worley(u * 3, v * 3, seed + 5)
        dirt += smooth01(0.12, 0.0, c.f1) * 0.8                      # (specks)
        dirt += smooth01(0.03, 0.0, abs(c.f2 - c.f1)) * 0.15          # (a few streaks)
        let i = y * w + x
        let l = lp[i]
        let k = dirt * a * (lumaOf(l) / 255) ^ 2
        op[i] = screen(sp[i], k * (rOf(l) / 255), k * (gOf(l) / 255), k * (bOf(l) / 255))
    o

proc chromaticAberration*(amount: float; kind: int; area = Rect()): FilterFn =
  ## Color fringes: red and blue moved apart `amount` pixels (-50..50) -- out from the middle of
  ## `area`, more toward its edges, as a lens makes them (`kind` 0), or across the picture (1).
  ## It reads all of the area (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let cx = float(ar.x) + float(ar.w) / 2
    let cy = float(ar.y) + float(ar.h) / 2
    let half = sqrt(float(ar.w * ar.w + ar.h * ar.h)) / 2
    let sp = pixPtr(src.px)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx)
        var rx, ry, bx, by: float
        if kind == 0:
          let k = amount / max(1.0, half)
          rx = cx + (x - cx) * (1 + k * 0.5)
          ry = cy + (y - cy) * (1 + k * 0.5)
          bx = cx + (x - cx) * (1 - k * 0.5)
          by = cy + (y - cy) * (1 - k * 0.5)
        else:
          (rx, ry, bx, by) = (x - amount / 2, y, x + amount / 2, y)
        let i = (inner.y + yy) * w + inner.x + xx
        let p = sp[i]
        let pr = sampleIn(src, ar, rx, ry)
        let pb = sampleIn(src, ar, bx, by)
        op[i] = (p and 0xFF00FF00'u32) or (pr and 0x00FF0000'u32) or (pb and 0x000000FF'u32)
    o

# ---- projections --------------------------------------------------------------------------------------

proc littlePlanet*(rotation, zoom: float; inverse = false; area = Rect()): FilterFn =
  ## A panorama (`area`, its horizon across the middle or lower) bent into a little planet -- the
  ## ground in the middle, the sky round it -- or, `inverse`, a rabbit hole: the sky in the
  ## middle. `rotation` turns it (degrees), `zoom` (10..400 %) its size. Reads all of the area
  ## (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let cx = float(ar.x) + float(ar.w) / 2
    let cy = float(ar.y) + float(ar.h) / 2
    let rr = float(min(ar.w, ar.h)) / 2 * max(0.1, zoom / 100)
    let rot = degToRad(rotation)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx)
        let dx = x - cx
        let dy = y - cy
        let rho = sqrt(dx * dx + dy * dy) / rr
        var u = (arctan2(dx, dy) + PI + rot) / (2 * PI)
        u = u - floor(u)
        # (stereographic: the middle the bottom of the panorama, the far rim its top)
        let lat = 2 * arctan(rho) / PI          # 0..1
        let v = if inverse: lat else: 1 - lat
        op[(inner.y + yy) * w + inner.x + xx] =
          sampleIn(src, ar, float(ar.x) + u * float(ar.w - 1), float(ar.y) + v * float(ar.h - 1))
    o

proc fisheyeToFlat*(fov, strength: float; area = Rect()): FilterFn =
  ## A fisheye photo made flat, its straight lines straight again: `fov` the lens's angle across
  ## its circle (100..220 degrees), `strength` (0..100) how far. Reads all of the area
  ## (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let cx = float(ar.x) + float(ar.w) / 2
    let cy = float(ar.y) + float(ar.h) / 2
    let half = sqrt(float(ar.w * ar.w + ar.h * ar.h)) / 2
    let hf = degToRad(clamp(fov, 60.0, 220.0)) / 2
    let s = strength / 100
    # (how wide a view the flat picture shows: not all of it -- a flat picture of 180 degrees is
    # endless -- but as much as fits)
    let view = min(hf, degToRad(70.0))
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx)
        let dx = (x - cx) / half
        let dy = (y - cy) / half
        let ru = sqrt(dx * dx + dy * dy)
        var k = 1.0
        if ru > 1e-6:
          let theta = arctan(ru * tan(view))      # (the angle a flat picture shows at this radius)
          let rf = theta / hf                     # (where it is on the fisheye, equidistant)
          k = (rf / ru) * s + (1 - s)
        op[(inner.y + yy) * w + inner.x + xx] = sampleIn(src, ar, cx + dx * k * half, cy + dy * k * half)
    o

const CubeFaces* = ["Front", "Right", "Back", "Left", "Up", "Down", "All Six (Cross)"]
  ## (what `panoramaToCube` makes)

proc cubeDir(f: int; a, b: float): (float, float, float) {.inline.} =
  ## (the way a cube face's point looks out: a, b -1..1 across and down the face)
  case f
  of 0: (a, -b, 1.0)
  of 1: (1.0, -b, -a)
  of 2: (-a, -b, -1.0)
  of 3: (-1.0, -b, a)
  of 4: (a, 1.0, b)
  else: (a, -1.0, -b)

proc panoramaToCube*(face: int; area = Rect()): FilterFn =
  ## A full panorama (`area`, 360 by 180 degrees) made into one of a cube's faces, as a game or
  ## a 3D program takes it -- or all six in a cross (`CubeFaces`). Reads all of the area
  ## (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for xx in 0 ..< inner.w:
        let x = inner.x + xx
        var f = face
        var a, b: float
        let fx = float(x - ar.x) / float(max(1, ar.w))
        let fy = float(y - ar.y) / float(max(1, ar.h))
        if face >= 6:
          # (the cross: four across the middle row, up above the front, down below it)
          let cw = 0.25
          let ch = 1 / 3
          let col = int(fx / cw)
          let rowI = int(fy / ch)
          a = (fx - float(col) * cw) / cw * 2 - 1
          b = (fy - float(rowI) * ch) / ch * 2 - 1
          f = if rowI == 1: [3, 0, 1, 2][clamp(col, 0, 3)]
              elif col == 1 and rowI == 0: 4
              elif col == 1 and rowI == 2: 5
              else: -1
          if f < 0:
            op[y * w + x] = 0
            continue
        else:
          a = fx * 2 - 1
          b = fy * 2 - 1
        let (dx, dy, dz) = cubeDir(f, a, b)
        let lon = arctan2(dx, dz)                 # -pi..pi
        let lat = arctan2(dy, sqrt(dx * dx + dz * dz))
        let u = (lon / (2 * PI) + 0.5) * float(ar.w - 1)
        let v = (0.5 - lat / PI) * float(ar.h - 1)
        op[y * w + x] = sampleIn(src, ar, float(ar.x) + u, float(ar.y) + v)
    o

proc droste*(inner0, strands: float; area = Rect()): FilterFn =
  ## The picture within itself, again and again, along a spiral (as Escher's print): `inner0` how
  ## big the picture inside is (10..90 % of it), `strands` (1..3) how many spirals. Reads all of
  ## the area (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let cx = float(ar.x) + float(ar.w) / 2
    let cy = float(ar.y) + float(ar.h) / 2
    let r2 = float(min(ar.w, ar.h)) / 2
    let r1 = r2 * clamp(inner0 / 100, 0.1, 0.9)
    let scale = ln(r2 / r1)
    let p = max(1.0, round(strands))
    let alpha = arctan(p * scale / (2 * PI))
    let f = cos(alpha)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx)
        var zr = x - cx
        var zi = y - cy
        let m = max(1e-6, sqrt(zr * zr + zi * zi))
        # (log z, turned by alpha and made smaller by its cosine; the real part repeated over the
        # ring between r1 and r2; exp back)
        var lr = ln(m / r1)
        var li = arctan2(zi, zr)
        let nr = (lr * cos(alpha) + li * sin(alpha)) * f
        let ni = (-lr * sin(alpha) + li * cos(alpha)) * f
        lr = nr - floor(nr / scale) * scale
        li = ni
        let rr = r1 * exp(lr)
        zr = rr * cos(li)
        zi = rr * sin(li)
        op[(inner.y + yy) * w + inner.x + xx] = sampleIn(src, ar, cx + zr, cy + zi)
    o

proc waterReflection*(horizon, ripple, wavelength, darken: float; seed = 4; area = Rect()): FilterFn =
  ## Water below `horizon` (0..100 % down `area`) that reflects what is above it, rippled by
  ## `ripple` (0..100) waves about `wavelength` pixels long, darker and bluer by `darken`
  ## (0..100). Reads all of the area (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let hy = float(ar.y) + horizon / 100 * float(ar.h)
    let wl = max(2.0, wavelength)
    let amp = ripple / 100 * wl * 0.35
    let dk = darken / 100
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      if y >= hy:
        let depth = (y - hy) / max(1.0, float(ar.y + ar.h) - hy)       # 0 at the horizon, 1 below
        for xx in 0 ..< inner.w:
          let x = float(inner.x + xx)
          # (waves: longer and taller nearer, the noise moving them a little apart)
          let k = 0.3 + depth * 1.4
          let dx = (sin(y / (wl * k) * 2 * PI + perlin(x / 60, y / 20, seed) * 2) * amp +
                    perlin(x / (wl * 3), y / wl, seed + 1) * amp) * (0.4 + depth)
          let dy = perlin(x / (wl * 4), y / (wl * 0.8), seed + 2) * amp * 0.6
          let sy = hy - (y - hy) + dy
          let p = sampleIn(src, ar, x + dx, sy)
          let t = dk * (0.35 + 0.4 * depth)
          let r = rOf(p) / 255 * (1 - t)
          let g = gOf(p) / 255 * (1 - t * 0.8)
          let b = bOf(p) / 255 * (1 - t * 0.5) + t * 0.06
          op[(inner.y + yy) * w + inner.x + xx] = rgbF(r, g, b, alphaOf(p))
    o

# ---- pictures made from nothing ---------------------------------------------------------------------------

const PlanetKinds* = ["Rocky", "Earth-like", "Ice", "Gas Giant", "Lava"]

proc planet*(kind, seed: int; size, lightAngle, atmosphere: float; area = Rect()): FilterFn =
  ## A planet lit from one side in the middle of `area`, over what is there: `kind`
  ## (`PlanetKinds`), `size` (10..100 % of the area), `lightAngle` (degrees) where its light
  ## comes from, `atmosphere` (0..100) the glow of its air.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let cx = float(ar.x) + float(ar.w) / 2
    let cy = float(ar.y) + float(ar.h) / 2
    let rad = max(2.0, float(min(ar.w, ar.h)) / 2 * size / 100)
    let la = degToRad(lightAngle)
    let (lx, ly, lz) = (cos(la) * 0.8, -sin(la) * 0.8, 0.6)
    let atm = atmosphere / 100
    let sp = pixPtr(src.px)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = float(inner.y + yy)
      for xx in 0 ..< inner.w:
        let x = float(inner.x + xx)
        let nx = (x - cx) / rad
        let ny = (y - cy) / rad
        let d2 = nx * nx + ny * ny
        let i = (inner.y + yy) * w + inner.x + xx
        if d2 > 1:
          # (the air's glow past the rim)
          let d = sqrt(d2)
          let g = atm * exp(-(d - 1) * 14) * max(0.0, (nx * lx + ny * ly) / d * 0.6 + 0.5)
          if g > 0.002: op[i] = screen(sp[i], g * 0.45, g * 0.7, g)
          continue
        let nz = sqrt(1 - d2)
        # (the surface: noise on the sphere, its longitude and latitude)
        let u = arctan2(nx, nz) * 1.4
        let v = ny * 2.2
        var r, g, b: float
        case kind
        of 1:
          let h = fbm(u * 1.6, v * 1.6, 6, seed)
          if h > 0.02:
            let t = clamp(h * 3, 0.0, 1.0)
            (r, g, b) = (0.25 + 0.35 * t, 0.45 + 0.2 * t, 0.18 + 0.12 * t)
          else: (r, g, b) = (0.05, 0.18 + h * 0.6, 0.42 + h)
          let c = fbm(u * 2.5 + 7, v * 2.5, 5, seed + 3)
          let cl = smooth01(0.05, 0.35, c)
          (r, g, b) = (r + (0.95 - r) * cl, g + (0.95 - g) * cl, b + (0.97 - b) * cl)
          if abs(ny) > 0.85: (r, g, b) = (0.92, 0.95, 0.98)
        of 2:
          let h = fbm(u * 2, v * 2, 6, seed)
          let t = clamp(0.6 + h, 0.0, 1.0)
          (r, g, b) = (0.75 * t + 0.2, 0.85 * t + 0.12, 0.95 * t + 0.05)
          let crack = smooth01(0.04, 0.0, abs(perlin(u * 6, v * 6, seed + 1)))
          (r, g, b) = (r * (1 - crack * 0.4), g * (1 - crack * 0.3), b)
        of 3:
          let band = sin(v * 9 + fbm(u * 1.2, v * 4, 4, seed) * 3)
          let t = band * 0.5 + 0.5
          (r, g, b) = (0.75 + 0.2 * t, 0.55 + 0.25 * t, 0.35 + 0.2 * t)
          let storm = smooth01(0.16, 0.0, sqrt((u - 0.4) ^ 2 + ((v - 0.5) * 1.6) ^ 2))
          (r, g, b) = (r + (0.8 - r) * storm, g + (0.3 - g) * storm, b + (0.2 - b) * storm)
        of 4:
          let h = fbm(u * 2.2, v * 2.2, 6, seed)
          let lava = smooth01(0.05, -0.15, h)
          (r, g, b) = (0.16 + 0.12 * h, 0.13 + 0.08 * h, 0.12)
          (r, g, b) = (r + (1.0 - r) * lava, g + (0.42 - g) * lava, b + (0.05 - b) * lava)
        else:
          let h = fbm(u * 2, v * 2, 6, seed)
          let t = clamp(0.55 + h, 0.0, 1.0)
          (r, g, b) = (0.45 + 0.35 * t, 0.36 + 0.28 * t, 0.3 + 0.22 * t)
          let cr = worley(u * 4, v * 4, seed + 9)
          let rimC = smooth01(0.02, 0.0, abs(cr.f1 - 0.28)) * 0.25
          (r, g, b) = (r - rimC, g - rimC, b - rimC)
        # (lit from the light's side; the lava's own light in the dark)
        let lit = max(0.0, nx * lx + ny * ly + nz * lz)
        let shade = 0.04 + 0.96 * lit
        var rr = r * shade
        var gg = g * shade
        var bb = b * shade
        if kind == 4:
          let glow = smooth01(0.05, -0.15, fbm(u * 2.2, v * 2.2, 6, seed)) * (1 - lit) * 0.8
          rr += glow; gg += glow * 0.35
        let rim = atm * pow(1 - nz, 3) * (lit * 0.8 + 0.2)
        rr += rim * 0.35; gg += rim * 0.6; bb += rim
        # (the edge a pixel wide: smooth)
        let edge = smooth01(1.0, 1 - 2 / rad, sqrt(d2))
        op[i] = mix(sp[i], rgbF(rr, gg, bb), edge)
    o

proc starfield*(density, nebula, hue: float; seed = 1; area = Rect()): FilterFn =
  ## Space: stars, `density` (0..100) of them, some bright with a glow, and a nebula's colored
  ## clouds (`nebula` 0..100) round `hue` (degrees); over black.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let neb = nebula / 100
    let sc = 2.5 / float(max(ar.w, ar.h))
    let dens = density / 100
    let op = pixPtr(o.px)
    let w = src.w
    let (h1r, h1g, h1b) = block:
      let c = fromHsb(hue, 0.8, 1.0)
      (rOf(c) / 255, gOf(c) / 255, bOf(c) / 255)
    let (h2r, h2g, h2b) = block:
      let c = fromHsb(hue + 60, 0.7, 1.0)
      (rOf(c) / 255, gOf(c) / 255, bOf(c) / 255)
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let u = float(x - ar.x) * sc
        let v = float(y - ar.y) * sc
        var r, g, b = 0.0
        if neb > 0:
          let n1 = max(0.0, fbm(u, v, 6, seed) + 0.15)
          let n2 = max(0.0, fbm(u * 1.7 + 3, v * 1.7, 5, seed + 4))
          let dust = smooth01(0.1, -0.2, fbm(u * 2.4, v * 2.4, 5, seed + 8))
          r = (n1 * h1r * 1.4 + n2 * h2r) * neb * (1 - dust * 0.7)
          g = (n1 * h1g * 1.4 + n2 * h2g) * neb * (1 - dust * 0.7)
          b = (n1 * h1b * 1.4 + n2 * h2b) * neb * (1 - dust * 0.7)
        # (stars: one in some pixels, its brightness falling off fast; the bright ones with a glow
        # of a few pixels -- read from the neighbours' cells)
        for dy in -3 .. 3:
          for dx in -3 .. 3:
            let hx = x + dx
            let hy = y + dy
            let h = hashI(hx - ar.x, hy - ar.y, seed)
            let pick = float(h and 0xFFFF) / 65535
            if pick > dens * 0.012: continue
            let mag = float((h shr 16) and 0xFF) / 255
            let big = mag > 0.93
            if not big and (dx != 0 or dy != 0): continue
            let d = sqrt(float(dx * dx + dy * dy))
            let k = if big: exp(-d * 1.1) * (0.8 + mag) else: 0.25 + mag * 0.6
            let tint = float((h shr 24) and 0xFF) / 255
            r += k * (0.85 + 0.15 * tint)
            g += k * 0.9
            b += k * (1.0 - 0.15 * tint)
        op[y * w + x] = rgbF(r, g, b)
    o

const FractalKinds* = ["Mandelbrot", "Julia", "Burning Ship"]
const FractalPalettes* = ["Fire", "Ocean", "Rainbow", "Gold"]

proc fractal*(kind: int; zoom, cx, cy: float; iterations, palette: int; area = Rect()): FilterFn =
  ## A fractal over `area`: `kind` (`FractalKinds`), `zoom` (1..100000), its middle at (`cx`,
  ## `cy`) of the plane, `iterations` (16..2000) how fine, colored by `palette`
  ## (`FractalPalettes`).
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let span = 3.2 / max(1.0, zoom)
    let pxs = span / float(max(1, min(ar.w, ar.h)))
    let it = clamp(iterations, 16, 5000)
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let px = cx + float(x - ar.x - ar.w div 2) * pxs
        let py = cy + float(y - ar.y - ar.h div 2) * pxs
        var zr, zi, c0, c1: float
        if kind == 1: (zr, zi, c0, c1) = (px, py, -0.8, 0.156)
        else: (zr, zi, c0, c1) = (0.0, 0.0, px, py)
        var n = 0
        while n < it and zr * zr + zi * zi < 256:
          if kind == 2: (zr, zi) = (abs(zr), abs(zi))
          let t = zr * zr - zi * zi + c0
          zi = 2 * zr * zi + c1
          zr = t
          inc n
        if n >= it:
          op[y * w + x] = 0xFF000000'u32
          continue
        # (the count made smooth, as a float, so the bands do not show)
        let s = float(n) + 1 - ln(ln(sqrt(zr * zr + zi * zi))) / ln(2.0)
        let t = s / 40
        var r, g, b: float
        case palette
        of 1: (r, g, b) = (0.5 + 0.5 * cos(2 * PI * (t + 0.55)), 0.5 + 0.5 * cos(2 * PI * (t + 0.35)),
                           0.5 + 0.5 * cos(2 * PI * (t + 0.15)))
        of 2: (r, g, b) = (0.5 + 0.5 * cos(2 * PI * t), 0.5 + 0.5 * cos(2 * PI * (t + 0.33)),
                           0.5 + 0.5 * cos(2 * PI * (t + 0.67)))
        of 3:
          let k = 0.5 + 0.5 * cos(2 * PI * t)
          (r, g, b) = (0.25 + 0.75 * k, 0.15 + 0.55 * k, 0.05 + 0.2 * k)
        else:
          let k = t - floor(t)
          (r, g, b) = (min(1.0, k * 3), clamp(k * 3 - 1, 0.0, 1.0), clamp(k * 3 - 2, 0.0, 1.0))
        op[y * w + x] = rgbF(r, g, b)
    o

const CurlCorners* = ["Bottom Right", "Bottom Left", "Top Right", "Top Left"]

proc pageCurl*(corner: int; size: float; back: uint32 = 0xFFF2F0EA'u32; area = Rect()): FilterFn =
  ## A page's corner curled over: `corner` (`CurlCorners`) of `area` lifted, `size` (5..80 %)
  ## of it, its back `back` with the curl's shading, and the shadow it throws; under it is
  ## left empty (transparent).
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let s = clamp(size / 100, 0.02, 0.95) * float(min(ar.w, ar.h))
    let rad = max(1.0, s * 0.12)
    let op = pixPtr(o.px)
    let sp = pixPtr(src.px)
    let w = src.w
    let (fx, fy) = [(true, true), (false, true), (true, false), (false, false)][clamp(corner, 0, 3)]
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        # (u, v: from the corner, along the page)
        let u = if fx: float(ar.x + ar.w - 1 - x) else: float(x - ar.x)
        let v = if fy: float(ar.y + ar.h - 1 - y) else: float(y - ar.y)
        let d = (u + v) / sqrt(2.0)              # (how far from the corner, across the fold)
        let fold = s / sqrt(2.0)
        let i = y * w + x
        if d < fold - rad:
          op[i] = 0                              # (lifted away: empty)
        elif d < fold + rad:
          # (the curl: the back of the page rolled over, lit as a cylinder)
          let t = (d - (fold - rad)) / (2 * rad)
          let shade = 0.62 + 0.38 * sin(t * PI) + 0.08 * (1 - t)
          op[i] = rgbF(rOf(back) / 255 * shade, gOf(back) / 255 * shade, bOf(back) / 255 * shade)
        elif d < fold + rad * 3:
          # (the shadow the curl throws on the page)
          let t = 1 - (d - fold - rad) / (rad * 2)
          let p = sp[i]
          let f = 1 - 0.4 * t * t
          op[i] = rgbF(rOf(p) / 255 * f, gOf(p) / 255 * f, bOf(p) / 255 * f, alphaOf(p))
    o

const NoiseKinds* = ["Smooth (Perlin)", "Cells (Worley)", "Turbulence", "Ridges", "Marble", "Wood"]

proc noiseTexture*(kind: int; scale, contrast: float; octaves: int; fg, bg: uint32; seed = 0;
                   area = Rect()): FilterFn =
  ## A texture made of noise, from `bg` to `fg`: `kind` (`NoiseKinds`), its features about
  ## `scale` pixels, `octaves` (1..8) of detail, `contrast` (-100..100).
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let sc = 1 / max(1.0, scale)
    let k = 1 + contrast / 100
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let u = float(x - ar.x) * sc
        let v = float(y - ar.y) * sc
        var t: float
        case kind
        of 1:
          let c = worley(u, v, seed)
          t = clamp(c.f1 * 1.2, 0.0, 1.0)
        of 2:
          var amp = 0.5
          var f = 1.0
          for oc in 0 ..< max(1, octaves):
            t += abs(perlin(u * f, v * f, seed + oc)) * amp
            f *= 2
            amp *= 0.5
          t = clamp(t * 1.6, 0.0, 1.0)
        of 3:
          var amp = 0.5
          var f = 1.0
          for oc in 0 ..< max(1, octaves):
            let r = 1 - abs(perlin(u * f, v * f, seed + oc))
            t += r * r * amp
            f *= 2
            amp *= 0.5
          t = clamp(t, 0.0, 1.0)
        of 4: t = 0.5 + 0.5 * sin(u * 3 + fbm(u, v, max(1, octaves), seed) * 6)
        of 5:
          let r = sqrt(u * u + v * v) * 4 + fbm(u, v, max(1, octaves), seed) * 1.5
          t = r - floor(r)
          t = t * t
        else: t = clamp(fbm(u, v, max(1, octaves), seed) + 0.5, 0.0, 1.0)
        t = clamp(0.5 + (t - 0.5) * k, 0.0, 1.0)
        op[y * w + x] = mix(bg or 0xFF000000'u32, fg or 0xFF000000'u32, t)
    o

proc seamlessTile*(blend: float; area = Rect()): FilterFn =
  ## `area` made to tile without seams: its middle moved to its corners and the seams that makes
  ## blended away over `blend` (5..50 %) of it. Reads all of the area (`renderMargin`).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let bw = max(1.0, blend / 100 * float(ar.w))
    let bh = max(1.0, blend / 100 * float(ar.h))
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let lx = x - ar.x
        let ly = y - ar.y
        if lx < 0 or ly < 0 or lx >= ar.w or ly >= ar.h: continue
        # (the picture moved half its size: what was at the edges, that must tile, is now in the
        # middle; the middle's seam blended with the picture as it was)
        let sx = ar.x + (lx + ar.w div 2) mod ar.w
        let sy = ar.y + (ly + ar.h div 2) mod ar.h
        let moved = src.px[sy * w + sx]
        let dx = abs(float(lx) - float(ar.w) / 2)
        let dy = abs(float(ly) - float(ar.h) / 2)
        let tx = smooth01(bw, 0.0, dx)
        let ty = smooth01(bh, 0.0, dy)
        let t = max(tx, ty)
        op[y * w + x] = mix(moved, src.px[y * w + x], t)
    o

# ---- pixels made something else ---------------------------------------------------------------------------

const SortBy* = ["Brightness", "Hue", "Saturation"]

proc sortKey(p: uint32; by: int): float {.inline.} =
  case by
  of 1: toHsb(p).h
  of 2: toHsb(p).s
  else: lumaOf(p).float

proc pixelSort*(vertical: bool; by: int; lo, hi: float; reverse = false): FilterFn =
  ## Pixel sorting: along each row (or column, `vertical`) the runs of pixels whose brightness is
  ## between `lo` and `hi` (0..255) sorted by `by` (`SortBy`) -- glitch art's streaks.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let n = if vertical: inner.w else: inner.h
    let len = if vertical: inner.h else: inner.w
    let op = pixPtr(o.px)
    let sp = pixPtr(src.px)
    let w = src.w
    let (ix, iy) = (inner.x, inner.y)
    # (nothing made in the rows' work that the cycle collector keeps: plain loops)
    parallelRows(n, line):
      var run = newSeqOfCap[(float, uint32)](len)
      var start = 0
      for k in 0 .. len:
        var inRun = false
        if k < len:
          let i = if vertical: (iy + k) * w + ix + line else: (iy + line) * w + ix + k
          let p = sp[i]
          let l = lumaOf(p).float
          if l >= lo and l <= hi:
            if run.len == 0: start = k
            run.add (sortKey(p, by), p)
            inRun = true
        if not inRun:
          if run.len > 1:
            run.sort(cmp = system.cmp)
            if reverse: run.reverse()
            for j in 0 ..< run.len:
              let kk = start + j
              let i = if vertical: (iy + kk) * w + ix + line else: (iy + line) * w + ix + kk
              op[i] = run[j][1]
          run.setLen(0)
    o

proc lowPoly*(cells: float; seed = 2; edges = false; area = Rect()): FilterFn =
  ## The picture as triangles, each one color (the mean of the pixels in it): about `cells` (4..200)
  ## across `area`, their corners moved at random; `edges` draws their sides lighter.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let ar = areaIn(area, inner)
    let n = max(2, int(cells))
    let cs = float(ar.w) / float(n)
    let rows = max(2, int(float(ar.h) / cs + 0.5))
    let ch = float(ar.h) / float(rows)
    # (the grid's points, moved; the edge ones stay on the edge)
    var pts = newSeq[(float, float)]((n + 1) * (rows + 1))
    for j in 0 .. rows:
      for i in 0 .. n:
        var px = float(ar.x) + float(i) * cs
        var py = float(ar.y) + float(j) * ch
        if i > 0 and i < n: px += (hash01(i, j, seed) - 0.5) * cs * 0.8
        if j > 0 and j < rows: py += (hash01(i, j, seed + 1) - 0.5) * ch * 0.8
        pts[j * (n + 1) + i] = (px, py)
    proc area2(a, b, c: (float, float)): float = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
    for j in 0 ..< rows:
      for i in 0 ..< n:
        let p00 = pts[j * (n + 1) + i]
        let p10 = pts[j * (n + 1) + i + 1]
        let p01 = pts[(j + 1) * (n + 1) + i]
        let p11 = pts[(j + 1) * (n + 1) + i + 1]
        let tris = if (i + j) mod 2 == 0: [(p00, p10, p11), (p00, p11, p01)] else: [(p00, p10, p01), (p10, p11, p01)]
        for (a, b, c) in tris:
          let x0 = max(inner.x, int(floor(min(a[0], min(b[0], c[0])))))
          let x1 = min(inner.x + inner.w - 1, int(ceil(max(a[0], max(b[0], c[0])))))
          let y0 = max(inner.y, int(floor(min(a[1], min(b[1], c[1])))))
          let y1 = min(inner.y + inner.h - 1, int(ceil(max(a[1], max(b[1], c[1])))))
          if x0 > x1 or y0 > y1: continue
          let tot = area2(a, b, c)
          if abs(tot) < 1e-6: continue
          # (its color: the pixels at its middle and between it and its corners, averaged --
          # read from the whole picture, so the preview's piece has the same)
          let mx = (a[0] + b[0] + c[0]) / 3
          let my = (a[1] + b[1] + c[1]) / 3
          var sr, sg, sb, sa = 0
          for (qx, qy) in [(mx, my), ((mx + a[0]) / 2, (my + a[1]) / 2), ((mx + b[0]) / 2, (my + b[1]) / 2),
                           ((mx + c[0]) / 2, (my + c[1]) / 2)]:
            let p = src.at(int(qx), int(qy))
            sr += rOf(p); sg += gOf(p); sb += bOf(p); sa += alphaOf(p)
          let col = argb(sa div 4, sr div 4, sg div 4, sb div 4)
          for y in y0 .. y1:
            for x in x0 .. x1:
              let q = (x.float + 0.5, y.float + 0.5)
              let w0 = area2(b, c, q) / tot
              let w1 = area2(c, a, q) / tot
              let w2 = 1 - w0 - w1
              if w0 < -1e-9 or w1 < -1e-9 or w2 < -1e-9: continue
              var p = col
              if edges and min(w0, min(w1, w2)) * abs(tot) / max(1.0, sqrt(abs(tot))) < 0.6:
                p = mix(col, 0xFFFFFFFF'u32 and (col or 0x00FFFFFF'u32), 0.35)
              o.px[y * src.w + x] = p
    o

proc comicInk*(lines, levels: float; dots: bool; dotSize: float): FilterFn =
  ## A comic's look: black ink lines where the picture's edges are (`lines` 0..100 how many),
  ## its colors in a few flat `levels` (2..8), and, with `dots`, halftone dots of `dotSize` pixels
  ## in its shadows.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    let soft = gaussianBlurImg(src, 1.6)
    var o = src
    let L = lumaPlane(soft)
    let lp = cast[ptr UncheckedArray[float32]](if L.v.len > 0: unsafeAddr L.v[0] else: nil)
    let fp = pixPtr(soft.px)
    let op = pixPtr(o.px)
    let w = src.w
    let h = src.h
    let lv = max(2.0, levels)
    let th = 0.35 - lines / 100 * 0.3
    let ds = max(2.0, dotSize)
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        let xm = max(0, x - 1)
        let xp = min(w - 1, x + 1)
        let ym = max(0, y - 1)
        let yp = min(h - 1, y + 1)
        let gx = (lp[ym * w + xp] + 2 * lp[y * w + xp] + lp[yp * w + xp]) - (lp[ym * w + xm] + 2 * lp[y * w + xm] + lp[yp * w + xm])
        let gy = (lp[yp * w + xm] + 2 * lp[yp * w + x] + lp[yp * w + xp]) - (lp[ym * w + xm] + 2 * lp[ym * w + x] + lp[ym * w + xp])
        let edge = sqrt(gx * gx + gy * gy)
        let p = fp[i]
        # (the colors flat: brightness in steps, the hue kept and made a little stronger)
        let (hh, ss, bb) = toHsb(p)
        let nb = clamp(round(bb * (lv - 1)) / (lv - 1) * 0.9 + 0.1, 0.0, 1.0)
        var q = fromHsb(hh, min(1.0, ss * 1.25), nb, alphaOf(src.px[i]))
        if dots and bb < 0.55:
          # (halftone dots, on a grid turned 45 degrees, bigger where darker)
          let u = (float(x) + float(y)) / (ds * 1.414)
          let v = (float(x) - float(y)) / (ds * 1.414)
          let d = sqrt((u - round(u)) ^ 2 + (v - round(v)) ^ 2)
          let r = (0.55 - bb) * 1.1
          if d < r: q = mix(q, 0xFF000000'u32 or (q and 0xFF000000'u32), 0.75)
        let ink = smooth01(th, th + 0.12, edge)
        op[i] = mix(q, q and 0xFF000000'u32, ink)
    o

proc anaglyph*(shift: float; fromLightness: bool): FilterFn =
  ## A red and cyan 3D picture, for red-cyan glasses: the red seen by one eye, `shift` pixels
  ## (-40..40) apart from what the other sees -- the same over all of it, or, `fromLightness`,
  ## more where it is light (light as near).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        let p = src.px[i]
        let s = if fromLightness: shift * (0.2 + 0.8 * (lumaOf(p) / 255)) else: shift
        let l = sample(src, float(x) + s / 2, float(y))
        let r = sample(src, float(x) - s / 2, float(y))
        # (the left eye's red, as gray -- the colors are hard on the eyes otherwise -- and the
        # right's green and blue)
        let lr = lumaOf(l)
        op[i] = (p and 0xFF000000'u32) or (uint32(lr) shl 16) or (r and 0x0000FFFF'u32)
    o

const AsciiSets* = ["Simple", "Dense", "Blocks", "Binary"]
  ## (the characters `asciiArt` draws with)

const asciiGlyphs: array[16, array[8, uint8]] = [
  # (8 x 8 characters of the kit's own, each row a byte, its high bit the left: " .:-=+*#%@" and
  # the blocks, lightest first)
  [0'u8, 0, 0, 0, 0, 0, 0, 0],                                  # space
  [0'u8, 0, 0, 0, 0, 0x18, 0x18, 0],                            # .
  [0'u8, 0x18, 0x18, 0, 0, 0x18, 0x18, 0],                      # :
  [0'u8, 0, 0, 0x7E, 0x7E, 0, 0, 0],                            # -
  [0'u8, 0, 0x7E, 0, 0, 0x7E, 0, 0],                            # =
  [0'u8, 0x18, 0x18, 0x7E, 0x7E, 0x18, 0x18, 0],                # +
  [0'u8, 0x5A, 0x3C, 0xFF, 0xFF, 0x3C, 0x5A, 0],                # *
  [0x24'u8, 0x24, 0xFF, 0x24, 0x24, 0xFF, 0x24, 0x24],          # #
  [0xC3'u8, 0xC6, 0x0C, 0x18, 0x30, 0x63, 0xC3, 0],             # %
  [0x3C'u8, 0x66, 0xDE, 0xD6, 0xDE, 0xC0, 0x7E, 0x3C],          # @
  [0x88'u8, 0x22, 0x88, 0x22, 0x88, 0x22, 0x88, 0x22],          # light shade
  [0xAA'u8, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55],          # medium shade
  [0xEE'u8, 0xBB, 0xEE, 0xBB, 0xEE, 0xBB, 0xEE, 0xBB],          # dark shade
  [0xFF'u8, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF],          # full block
  [0x18'u8, 0x38, 0x18, 0x18, 0x18, 0x18, 0x7E, 0],             # 1
  [0x3C'u8, 0x66, 0x6E, 0x76, 0x66, 0x66, 0x3C, 0]]             # 0

proc asciiArt*(cell: float; charset: int; colored: bool; fg, bg: uint32): FilterFn =
  ## The picture drawn with characters, a character a `cell` (4..32) pixels square: the darker the
  ## part, the more ink its character has (`charset`, `AsciiSets`); in `fg` on `bg`, or each in
  ## the part's own color (`colored`).
  let ramp = case charset
    of 1: @[0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
    of 2: @[0, 10, 11, 12, 13]
    of 3: @[0, 14, 15]
    else: @[0, 1, 3, 5, 6, 7, 9]
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let cs = max(4, int(cell))
    let op = pixPtr(o.px)
    let w = src.w
    let cols = (inner.w + cs - 1) div cs
    let rows = (inner.h + cs - 1) div cs
    parallelRows(rows, cy):
      for cx in 0 ..< cols:
        let x0 = inner.x + cx * cs
        let y0 = inner.y + cy * cs
        var sr, sg, sb, n = 0
        for y in y0 ..< min(inner.y + inner.h, y0 + cs):
          for x in x0 ..< min(inner.x + inner.w, x0 + cs):
            let p = src.px[y * w + x]
            sr += rOf(p); sg += gOf(p); sb += bOf(p)
            inc n
        if n == 0: continue
        let avg = argb(255, sr div n, sg div n, sb div n)
        # (dark: much ink -- in the binary set, 1 and 0 by turns as a stream of digits)
        let dark = 1 - lumaOf(avg) / 255
        var gi = ramp[clamp(int(dark * float(ramp.len)), 0, ramp.high)]
        if charset == 3 and gi != 0: gi = if hash01(cx, cy, 9) > 0.5: 14 else: 15
        let ink = if colored: avg else: fg or 0xFF000000'u32
        for y in y0 ..< min(inner.y + inner.h, y0 + cs):
          let gy = (y - y0) * 8 div cs
          for x in x0 ..< min(inner.x + inner.w, x0 + cs):
            let gx = (x - x0) * 8 div cs
            let on = ((asciiGlyphs[gi][gy] shr (7 - gx)) and 1) == 1
            op[y * w + x] = if on: ink else: bg or 0xFF000000'u32
    o

# ---- effects on a layer's shape ----------------------------------------------------------------------------

proc alphaPlane(src: Img): Plane =
  result = Plane(w: src.w, h: src.h, v: newSeqUninit[float32](src.px.len))
  for i, p in src.px: result.v[i] = float32(alphaOf(p)) / 255

proc heightNormal(H: Plane; x, y: int; depth: float): (float, float, float) {.inline.} =
  let w = H.w
  let h = H.h
  let xm = max(0, x - 1)
  let xp = min(w - 1, x + 1)
  let ym = max(0, y - 1)
  let yp = min(h - 1, y + 1)
  let dx = (H.v[y * w + xp] - H.v[y * w + xm]).float * depth
  let dy = (H.v[yp * w + x] - H.v[ym * w + x]).float * depth
  let l = sqrt(dx * dx + dy * dy + 1)
  (-dx / l, -dy / l, 1 / l)

proc chromeEffect*(depth, smoothness: float; tint: uint32 = 0xFFFFFFFF'u32): FilterFn =
  ## The layer's shape made polished chrome: beveled `depth` (1..100) in from its edges, the bevel
  ## rounded by `smoothness` (1..30), reflecting a sky above a dark horizon and the ground below
  ## it, tinted `tint`.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let H = gaussPlane(gaussPlane(alphaPlane(src), max(2.0, depth / 4)), max(1.0, smoothness / 2))
    let op = pixPtr(o.px)
    let w = src.w
    let tr = rOf(tint) / 255
    let tg = gOf(tint) / 255
    let tb = bOf(tint) / 255
    # (the shape's top and bottom: the horizon runs through it, a little above its middle)
    var top = src.h
    var bottom = 0
    for y in 0 ..< src.h:
      for x in 0 ..< w:
        if alphaOf(src.px[y * w + x]) > 0:
          top = min(top, y)
          bottom = max(bottom, y)
          break
    let hh = float(max(1, bottom - top))
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        let a = alphaOf(src.px[i])
        if a == 0: continue
        let (nx, ny, nz) = heightNormal(H, x, y, max(1.0, depth) * 1.5)
        # (where the eye's ray goes after the surface: the sky up, the horizon, the ground)
        let t = float(y - top) / hh - 0.55 + ny * 0.9
        var v: float
        if t < 0: v = 0.98 - 0.5 * smooth01(0.0, -0.55, t)              # (the sky, lightest low)
        else: v = 0.12 + 0.55 * smooth01(0.0, 0.5, t)                   # (the ground from the horizon)
        v += 0.35 * exp(-(((t + 0.02) * 40) ^ 2))                       # (a bright line over the horizon)
        v += 0.5 * pow(max(0.0, -nx * 0.55 - ny * 0.55 + nz * 0.62), 18)   # (a highlight)
        v -= 0.15 * nx                                                  # (light from the left)
        op[i] = rgbF(v * tr, v * tg, v * tb, a)
    o

proc glassEffect*(depth, clearness: float; tint: uint32 = 0xFFCFE8FF'u32): FilterFn =
  ## The layer's shape made glass: see-through by `clearness` (0..100), rounded `depth` (1..100),
  ## its colors bent at its edges, with highlights and darker rims, tinted `tint`.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let H = gaussPlane(alphaPlane(src), 4)
    let op = pixPtr(o.px)
    let w = src.w
    let clear = clearness / 100
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        let a = alphaOf(src.px[i])
        if a == 0: continue
        let (nx, ny, nz) = heightNormal(H, x, y, depth)
        let bent = sample(src, float(x) + nx * depth * 0.6, float(y) + ny * depth * 0.6)
        let rim = 1 - nz
        let spec = pow(max(0.0, -nx * 0.5 - ny * 0.7 + nz * 0.5), 30)
        var r = rOf(bent) / 255 * (rOf(tint) / 255)
        var g = gOf(bent) / 255 * (gOf(tint) / 255)
        var b = bOf(bent) / 255 * (bOf(tint) / 255)
        r = r * (1 - rim * 0.6) + spec; g = g * (1 - rim * 0.6) + spec; b = b * (1 - rim * 0.5) + spec
        let na = clamp(int(float(a) * ((1 - clear) * 0.85 + 0.15 + rim * 0.6 + spec)), 0, 255)
        op[i] = rgbF(r, g, b, na)
    o

proc fireEffect*(height, intensity: float; seed = 6): FilterFn =
  ## Flames rising from the layer's shape, `height` (5..300 pixels) high, `intensity` (0..100):
  ## they burn behind it, its own pixels kept over them.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let A = alphaPlane(src)
    let h = max(2.0, height)
    let k = intensity / 100
    let op = pixPtr(o.px)
    let w = src.w
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        # (the heat here: the shape below, read along a line that wavers with the noise)
        var heat = 0.0
        let steps = 12
        for s in 1 .. steps:
          let dy = h * float(s) / float(steps)
          let wob = fbm(float(x) / 18, (float(y) + dy * 0.5) / 22, 4, seed) * h * 0.35 * float(s) / float(steps)
          let sx = int(float(x) + wob)
          let sy = int(float(y) + dy)
          if sx < 0 or sy < 0 or sx >= w or sy >= src.h: continue
          heat = max(heat, A.v[sy * w + sx].float * (1 - float(s) / float(steps)))
        let flick = 0.65 + 0.35 * (fbm(float(x) / 9, float(y) / 14, 3, seed + 3) + 0.5)
        heat = clamp(heat * flick * k * 1.3, 0.0, 1.0)
        if heat <= 0.01: continue
        # (black, red, orange, yellow, white)
        let r = clamp(heat * 3, 0.0, 1.0)
        let g = clamp(heat * 3 - 1, 0.0, 1.0)
        let b = clamp(heat * 3 - 2, 0.0, 1.0)
        let fa = clamp(heat * 1.6, 0.0, 1.0)
        let flame = rgbF(r, g, b, int(fa * 255))
        op[i] = blendPx(flame, src.px[i], 255, bmNormal)
    o

proc icicles*(length, density: float; seed = 8): FilterFn =
  ## Ice on the layer's shape: frost over it and icicles hanging from its lower edges, `length`
  ## (5..200 pixels) long at most, `density` (0..100) of them.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let w = src.w
    let A = alphaPlane(src)
    # (frost: the shape made colder and lighter, a little speckled)
    for y in inner.y ..< inner.y + inner.h:
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        let p = src.px[i]
        if alphaOf(p) == 0: continue
        let n = hash01(x, y, seed) * 0.15
        o.px[i] = rgbF(rOf(p) / 255 * 0.55 + 0.38 + n, gOf(p) / 255 * 0.6 + 0.4 + n, min(1.0, bOf(p) / 255 * 0.5 + 0.55 + n),
                       alphaOf(p))
    # (icicles: from pixels at the bottom of the shape, tapered points hanging down)
    let lenMax = max(4.0, length)
    for x in inner.x ..< inner.x + inner.w:
      if hash01(x, 3, seed) > density / 100 * 0.35: continue
      for y in inner.y ..< inner.y + inner.h - 1:
        if A.v[y * w + x] > 0.5 and A.v[(y + 1) * w + x] < 0.5:
          let l = lenMax * (0.25 + 0.75 * hash01(x, y, seed + 1))
          let wid = max(1.0, l * 0.12)
          for dy in 0 ..< int(l):
            let half = wid * (1 - float(dy) / l)
            for dx in -int(ceil(half)) .. int(ceil(half)):
              let xx = x + dx
              let yy = y + 1 + dy
              if xx < inner.x or yy >= inner.y + inner.h or xx >= inner.x + inner.w: continue
              let cov = clamp(half - abs(float(dx)) + 0.5, 0.0, 1.0)
              if cov <= 0: continue
              let shade = 0.75 + 0.25 * (1 - abs(float(dx)) / max(1.0, half))
              let ice = rgbF(0.78 * shade, 0.9 * shade, 1.0, int(cov * 230))
              o.px[yy * w + xx] = blendPx(o.px[yy * w + xx], ice, 255, bmNormal)
    o

proc fur*(length, density, angle: float; seed = 12): FilterFn =
  ## The layer's shape made furry: hairs of its own colors, `length` (2..60 pixels), `density`
  ## (0..100), leaning toward `angle` (degrees), grown out past its edges.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let w = src.w
    let a = degToRad(angle)
    let n = int(density / 100 * float(inner.w * inner.h) * 0.12)
    for k in 0 ..< n:
      let x0 = inner.x + int(hash01(k, 1, seed) * float(inner.w))
      let y0 = inner.y + int(hash01(k, 2, seed) * float(inner.h))
      let p = src.px[y0 * w + x0]
      if alphaOf(p) < 128: continue
      let l = length * (0.5 + 0.5 * hash01(k, 3, seed))
      let aa = a + (hash01(k, 4, seed) - 0.5) * 0.9
      let curl = (hash01(k, 5, seed) - 0.5) * 0.08
      var x = x0.float
      var y = y0.float
      var dir = aa
      let shade = 0.8 + 0.4 * hash01(k, 6, seed)
      for s in 0 ..< int(l):
        let xi = int(x)
        let yi = int(y)
        if xi >= inner.x and yi >= inner.y and xi < inner.x + inner.w and yi < inner.y + inner.h:
          let t = float(s) / l
          let hair = rgbF(rOf(p) / 255 * shade, gOf(p) / 255 * shade, bOf(p) / 255 * shade, int(220 * (1 - t)))
          o.px[yi * w + xi] = blendPx(o.px[yi * w + xi], hair, 255, bmNormal)
        x += cos(dir)
        y -= sin(dir)
        dir += curl
    o

proc waterDrops*(count, size: float; seed = 13; area = Rect()): FilterFn =
  ## Drops of water on the picture: `count` (1..500), about `size` (2..80) pixels, each bending
  ## what is under it (upside down, as a lens), with its highlight and shadow.
  result = proc (src: Img; inner: Rect): Img =
    var o = src
    let ar = areaIn(area, inner)
    let w = src.w
    for k in 0 ..< int(count):
      let cx = float(ar.x) + hash01(k, 1, seed) * float(ar.w)
      let cy = float(ar.y) + hash01(k, 2, seed) * float(ar.h)
      let r = max(1.5, size * (0.4 + 0.6 * hash01(k, 3, seed)) / 2)
      let ry = r * (0.85 + 0.3 * hash01(k, 4, seed))
      let ri = int(ceil(max(r, ry))) + 2
      for dy in -ri .. ri:
        for dx in -ri .. ri:
          let x = int(cx) + dx
          let y = int(cy) + dy
          if x < inner.x or y < inner.y or x >= inner.x + inner.w or y >= inner.y + inner.h: continue
          let u = (float(x) - cx) / r
          let v = (float(y) - cy) / ry
          let d = sqrt(u * u + v * v)
          let i = y * w + x
          if d > 1:
            # (its shadow, below and right)
            let su = (float(x) - cx - r * 0.25) / r
            let sv = (float(y) - cy - ry * 0.3) / ry
            let sd = sqrt(su * su + sv * sv)
            if sd < 1.15 and sd > 0.9:
              let p = o.px[i]
              let f = 1 - 0.25 * smooth01(1.15, 0.95, sd)
              o.px[i] = rgbF(rOf(p) / 255 * f, gOf(p) / 255 * f, bOf(p) / 255 * f, alphaOf(p))
            continue
          # (in the drop: what is round it, upside down and smaller; darker at its rim)
          let z = sqrt(max(0.0, 1 - d * d))
          let p = sample(src, cx - u * r * 0.6, cy - v * ry * 0.6)
          let rim = 1 - 0.35 * smooth01(0.6, 1.0, d)
          let spec = pow(max(0.0, (-u * 0.5 - v * 0.6 + z * 0.6)), 24) * 1.2
          let edge = smooth01(1.0, 0.92, d)
          let q = rgbF(rOf(p) / 255 * rim + spec, gOf(p) / 255 * rim + spec, bOf(p) / 255 * rim + spec, 255)
          o.px[i] = mix(o.px[i], q or (o.px[i] and 0xFF000000'u32), edge)
    o

proc motionTrail*(length, angle, fade: float): FilterFn =
  ## Copies of the layer's shape left behind it as it moved: `length` (2..400 pixels) along
  ## `angle` (degrees, the way it came from), each fainter by `fade` (0..100); the shape itself on
  ## top.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let w = src.w
    let a = degToRad(angle)
    let ux = cos(a)
    let uy = -sin(a)
    let steps = max(2, int(length / 2))
    let f = fade / 100
    let op = pixPtr(o.px)
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        var acc = 0'u32
        for s in countdown(steps, 1):
          let t = float(s) / float(steps)
          let p = sample(src, float(x) - ux * length * t, float(y) - uy * length * t)
          if alphaOf(p) == 0: continue
          let al = int(float(alphaOf(p)) * (1 - t) * (1 - f * 0.7) * 0.5)
          acc = blendPx(acc, (p and 0x00FFFFFF'u32) or (uint32(clamp(al, 0, 255)) shl 24), 255, bmNormal)
        op[i] = blendPx(acc, src.px[i], 255, bmNormal)
    o

proc melt*(amount, drips: float; seed = 14): FilterFn =
  ## The layer melting: its pixels pulled down `amount` (1..300 pixels) at most, more in the
  ## columns where it drips (`drips` 0..100 how many), its bottom running.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let w = src.w
    let op = pixPtr(o.px)
    let dr = drips / 100
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        # (how far this column runs: smooth along it, a few deep drips)
        let base = (fbm(float(x) / 40, 0.5, 3, seed) + 0.5) * 0.45
        let drip = pow(max(0.0, perlin(float(x) / 9, 1.5, seed + 1)), 2) * 4 * dr
        let pull = amount * clamp(base + drip, 0.0, 1.0)
        # (a pixel here shows what was above it: pulled more lower in the picture)
        let t = float(y - inner.y) / max(1.0, float(inner.h))
        let sy = float(y) - pull * (0.3 + 0.7 * t)
        op[y * w + x] = sample(src, float(x), sy)
    o

proc shatter*(pieces, spread: float; seed = 15; area = Rect()): FilterFn =
  ## The layer broken like glass: into about `pieces` (4..400) shards, each moved out from the
  ## middle of `area` and turned a little by `spread` (0..100), the cracks between them empty.
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = newImg(src.w, src.h)
    let ar = areaIn(area, inner)
    let cell = sqrt(float(ar.w * ar.h) / max(4.0, pieces))
    let cx = float(ar.x) + float(ar.w) / 2
    let cy = float(ar.y) + float(ar.h) / 2
    let s = spread / 100
    let w = src.w
    let op = pixPtr(o.px)
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        # (each output pixel: which shard covers it -- a shard moved -- is found by moving back)
        var found = 0'u32
        let u = float(x - ar.x) / cell
        let v = float(y - ar.y) / cell
        let xi = int(floor(u))
        let yi = int(floor(v))
        block search:
          for dy in -2 .. 2:
            for dx in -2 .. 2:
              let h = hashI(xi + dx, yi + dy, seed)
              let sx = float(ar.x) + (float(xi + dx) + float(h and 0xFFFF) / 65535) * cell
              let sy = float(ar.y) + (float(yi + dy) + float(h shr 16) / 65535) * cell
              # (this shard's move: out from the middle, and a turn)
              let ox = (sx - cx) * s * 0.25
              let oy = (sy - cy) * s * 0.25
              let rot = (float((h shr 8) and 255) / 255 - 0.5) * s * 0.4
              let qx = float(x) - ox - sx
              let qy = float(y) - oy - sy
              let px = sx + qx * cos(-rot) - qy * sin(-rot)
              let py = sy + qx * sin(-rot) + qy * cos(-rot)
              # (is px, py nearest to this shard's seed? then it is in it -- a gap of a pixel kept)
              let pu = (px - float(ar.x)) / cell
              let pv = (py - float(ar.y)) / cell
              let c = worley(pu, pv, seed)
              let own = sqrt((pu - (sx - float(ar.x)) / cell) ^ 2 + (pv - (sy - float(ar.y)) / cell) ^ 2)
              if abs(own - c.f1) < 1e-6 and c.f2 - c.f1 > 1.2 / cell:
                found = sample(src, px, py)
                break search
        op[y * w + x] = found
    o

proc burntEdges*(width, char0: float; seed = 16): FilterFn =
  ## The layer's edges burnt away: eaten in `width` (2..200 pixels) by an uneven line, a band of
  ## char along it (`char0` 0..100 how dark and wide).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let w = src.w
    # (how far inside the shape each pixel is: its alpha blurred is near enough)
    let D = gaussPlane(alphaPlane(src), max(1.0, width / 2))
    let ch = char0 / 100
    let op = pixPtr(o.px)
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let i = y * w + x
        let p = src.px[i]
        if alphaOf(p) == 0: continue
        let n = fbm(float(x) / max(4.0, width * 0.6), float(y) / max(4.0, width * 0.6), 4, seed) * 0.5
        let depth = D.v[i].float + n           # (under 0.5: burnt away)
        if depth < 0.5:
          op[i] = 0
          continue
        let c = smooth01(0.5 + 0.25 * ch + 0.02, 0.5, depth)    # (1 at the burn, 0 inside)
        let ember = smooth01(0.53, 0.5, depth) * 0.6
        let r = rOf(p) / 255 * (1 - c * ch) + ember * 0.9 * c
        let g = gOf(p) / 255 * (1 - c * ch * 1.05) + ember * 0.3 * c
        let b = bOf(p) / 255 * (1 - c * ch * 1.15)
        op[i] = rgbF(r * (1 - c * 0.3) + 0.12 * c * ch * 0.5, g * (1 - c * 0.35), b * (1 - c * 0.4), alphaOf(p))
    o

proc crumpleHeight(u, v: float; seed: int): float =
  ## (crumpled paper's height: creases where two cells meet, and folds of noise)
  let c = worley(u, v, seed)
  let c2 = worley(u * 2.3, v * 2.3, seed + 1)
  (c.f2 - c.f1) * 0.8 + (c2.f2 - c2.f1) * 0.35 + fbm(u, v, 3, seed + 2) * 0.3

proc crumple*(amount, scale: float; seed = 17): FilterFn =
  ## The layer crumpled as paper: creased into facets about `scale` (10..400 pixels), each lit a
  ## little differently and the picture bent with them, by `amount` (0..100).
  result = proc (src: Img; inner: Rect): Img =
    let src {.cursor.} = src
    var o = src
    let w = src.w
    let sc = 1 / max(4.0, scale)
    let k = amount / 100
    let op = pixPtr(o.px)
    parallelRows(inner.h, yy):
      let y = inner.y + yy
      for x in inner.x ..< inner.x + inner.w:
        let u = float(x) * sc
        let v = float(y) * sc
        let e = 0.02
        let h0 = crumpleHeight(u, v, seed)
        let nx = (crumpleHeight(u + e, v, seed) - h0) / e
        let ny = (crumpleHeight(u, v + e, seed) - h0) / e
        let light = clamp(0.75 - (nx * 0.5 + ny * 0.6) * 0.35 * k, 0.0, 1.6)
        let p = sample(src, float(x) + nx * k * 2.5, float(y) + ny * k * 2.5)
        let f = 1 + (light - 0.75) * 1.2
        op[y * w + x] = rgbF(rOf(p) / 255 * f, gOf(p) / 255 * f, bOf(p) / 255 * f, alphaOf(src.px[y * w + x]))
    o
