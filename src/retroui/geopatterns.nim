## Islamic geometric patterns as shapes: the eight-pointed stars and crosses (khatam: two squares
## turned through each other on a square grid, the crosses between them), six-pointed stars on a
## grid of triangles (hexagons and triangles between them), and octagons with an eight-pointed star
## inside each and squares between them; ten-pointed stars with five-pointed ones between them,
## twelve-pointed stars with six-pointed ones, and the girih's ten-fold rosettes -- a star in a ring
## of petals -- with small stars in the spaces between (0.90); a border of eight-pointed stars along a frame's four
## sides, a star in each corner. Each motif a closed subpath of one path, whole motifs over the area
## (put inside a frame to cut them to its edge): a shape layer's outline, to fill and stroke.
##
## .. code-block:: nim
##   let p = geoPattern(gpStarCross, 0, 0, 800, 600, cell = 80)
##   discard d.addShapeLayer(ShapeData(path: p, fill: solidPaint(gold), stroke: solidPaint(navy),
##                                     strokeWidth: 2), "Khatam")
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/math
import photo

type
  GeoPattern* = enum
    ## The patterns `geoPattern` draws.
    gpStarCross = "Eight-Pointed Stars and Crosses", gpHexagrams = "Six-Pointed Stars",
    gpOctagons = "Octagons and Stars", gpTenStars = "Ten-Pointed Stars",
    gpTwelveStars = "Twelve-Pointed Stars", gpGirih = "Girih Rosettes"

proc ring(cx, cy: float; radii: openArray[float]; turn: float): SubPath =
  ## (a closed motif round (cx, cy): its corners at the radii given in turn, evenly round, the first
  ## at angle `turn`)
  result = SubPath(closed: true)
  let n = radii.len
  for i in 0 ..< n:
    let a = turn + i.float * 2 * PI / n.float
    let p = (cx + cos(a) * radii[i], cy + sin(a) * radii[i])
    result.pts.add PathPoint(p: p, inH: p, outH: p)

proc star(cx, cy, r: float; points, step: int; turn = 0.0): SubPath =
  ## (a star polygon {points/step}: its points at `r`, its inner corners where the lines cross)
  let inner = r * cos(PI * step.float / points.float) / cos(PI * (step - 1).float / points.float)
  var radii: seq[float]
  for i in 0 ..< points:
    radii.add r
    radii.add inner
  ring(cx, cy, radii, turn)

proc inside(cx, cy, x0, y0, x1, y1: float): bool = cx >= x0 and cx <= x1 and cy >= y0 and cy <= y1

proc geoPattern*(kind: GeoPattern; x0, y0, x1, y1, cell: float): Path =
  ## `kind` over the box `x0, y0` .. `x1, y1`, its grid `cell` pixels: each star (and, for the
  ## octagons, each octagon round its star, the star cut out of it) a closed subpath; whole motifs, every one whose middle
  ## is in the box.
  let c = max(4.0, cell)
  let (a, b) = (min(x0, x1), min(y0, y1))
  let (e, f) = (max(x0, x1), max(y0, y1))
  result.name = $kind
  case kind
  of gpStarCross:
    # (the stars' axis points touch their neighbours': crosses left between them)
    let r = c / 2
    var y = b + c / 2
    while y <= f + 0.01:
      var x = a + c / 2
      while x <= e + 0.01:
        result.subs.add star(x, y, r, 8, 2, -PI / 2)
        x += c
      y += c
  of gpHexagrams:
    # (on a grid of triangles: each star's points meet its six neighbours')
    let r = c / 2
    let dy = c * sqrt(3.0) / 2
    var row = 0
    var y = b + r
    while y <= f + 0.01:
      var x = a + r + (if row mod 2 == 1: c / 2 else: 0.0)
      while x <= e + 0.01:
        if inside(x, y, a, b, e, f): result.subs.add star(x, y, r, 6, 2, -PI / 2)
        x += c
      y += dy
      inc row
  of gpOctagons:
    # (octagons edge to edge on a square grid, squares between them; an eight-pointed star in each)
    let ro = c / 2 / cos(PI / 8)               # (the octagon's corners: its sides touch the cell's)
    var y = b + c / 2
    while y <= f + 0.01:
      var x = a + c / 2
      while x <= e + 0.01:
        result.subs.add ring(x, y, [ro, ro, ro, ro, ro, ro, ro, ro], PI / 8)
        # (the star cut out of its octagon: the paper showing)
        var s = star(x, y, c / 2 * 0.86, 8, 3, -PI / 2)
        s.op = poSubtract
        result.subs.add s
        x += c
      y += c
  of gpTenStars:
    # (ten-pointed stars {10/3} in rows, each row half a step along; a five-pointed star in each
    # space between four of them)
    let r = c / 2
    let dy = c * 0.95
    var row = 0
    var y = b + r
    while y <= f + 0.01:
      var x = a + r + (if row mod 2 == 1: c / 2 else: 0.0)
      while x <= e + 0.01:
        if inside(x, y, a, b, e, f):
          result.subs.add star(x, y, r * 0.98, 10, 3, -PI / 2)
          let sx = x + c / 2
          let sy = y + dy / 2
          if inside(sx, sy, a, b, e, f): result.subs.add star(sx, sy, r * 0.32, 5, 2, -PI / 2)
        x += c
      y += dy
      inc row
  of gpTwelveStars:
    # (twelve-pointed stars {12/5} on a grid of triangles; a six-pointed star in each triangle's
    # middle)
    let r = c / 2
    let dy = c * sqrt(3.0) / 2
    var row = 0
    var y = b + r
    while y <= f + 0.01:
      var x = a + r + (if row mod 2 == 1: c / 2 else: 0.0)
      while x <= e + 0.01:
        if inside(x, y, a, b, e, f):
          result.subs.add star(x, y, r * 0.97, 12, 5, -PI / 2)
          # (the two triangles to the right and below: their middles)
          for (tx, ty) in [(x + c / 2, y + dy / 3), (x + c, y + dy * 2 / 3)]:
            if inside(tx, ty, a, b, e, f): result.subs.add star(tx, ty, r * 0.22, 6, 2, -PI / 2)
        x += c
      y += dy
      inc row
  of gpGirih:
    # (decagons edge to edge along rows and at 72 degrees: in each a rosette -- a ten-pointed star
    # and the ten petals round it --; in the spaces between three of them a five-pointed star)
    let apo = c / 2                                  # (the decagon's apothem)
    let ro = apo / cos(PI / 10)
    let v1 = (2 * apo, 0.0)
    let v2 = (2 * apo * cos(2 * PI / 5), 2 * apo * sin(2 * PI / 5))
    let rows = int((f - b) / v2[1]) + 2
    let cols = int((e - a) / v1[0]) + 2
    for j in -1 .. rows:
      for i in -cols .. cols:
        let x = a + apo + i.float * v1[0] + j.float * v2[0]
        let y = b + apo + j.float * v2[1]
        if not inside(x, y, a, b, e, f): continue
        # (the star)
        result.subs.add star(x, y, ro * 0.56, 10, 3, -PI / 2)
        # (the petals: one in each notch of the star, from its two points out to the decagon's
        # corner -- a little smaller, so that the paper shows between them)
        let rs = ro * 0.56
        let rin = rs * cos(PI * 3 / 10) / cos(PI * 2 / 10)
        for k in 0 ..< 10:
          let t = -PI / 2 + k.float * PI / 5
          var pts: seq[(float, float)]
          for (rr, da) in [(rs, 0.0), (ro * 0.8, PI / 30), (ro * 0.97, PI / 10), (ro * 0.8, PI / 5 - PI / 30),
                           (rs, PI / 5), (rin, PI / 10)]:
            pts.add (x + cos(t + da) * rr, y + sin(t + da) * rr)
          var mx, my = 0.0
          for q in pts:
            mx += q[0] / pts.len.float
            my += q[1] / pts.len.float
          var pt = SubPath(closed: true)
          for q in pts:
            let s = (mx + (q[0] - mx) * 0.86, my + (q[1] - my) * 0.86)
            pt.pts.add PathPoint(p: s, inH: s, outH: s)
          result.subs.add pt
        # (the spaces between three of them: a small star in each)
        for (gx, gy) in [(x + (v1[0] + v2[0]) / 3, y + (v1[1] + v2[1]) / 3),
                         (x + (2 * v2[0] - v1[0]) / 3, y + (2 * v2[1] - v1[1]) / 3)]:
          if inside(gx, gy, a, b, e, f): result.subs.add star(gx, gy, apo * 0.3, 5, 2, -PI / 2)

proc geoBorder*(x0, y0, x1, y1, band: float): Path =
  ## A border of eight-pointed stars in a band `band` pixels wide inside the box's edges: a row of
  ## them along each side, as many as fit evenly, one in each corner.
  let w = max(4.0, band)
  let (a, b) = (min(x0, x1), min(y0, y1))
  let (e, f) = (max(x0, x1), max(y0, y1))
  result.name = "Star Border"
  let r = w / 2
  # (the corners first)
  for (cx, cy) in [(a + r, b + r), (e - r, b + r), (e - r, f - r), (a + r, f - r)]:
    result.subs.add star(cx, cy, r, 8, 2, -PI / 2)
  # (the sides: as many as fit between the corners, spread evenly)
  for (sx, sy, ex, ey) in [(a + w, b + r, e - w, b + r), (a + w, f - r, e - w, f - r),
                           (a + r, b + w, a + r, f - w), (e - r, b + w, e - r, f - w)]:
    let len = hypot(ex - sx, ey - sy)
    let n = int(floor(len / w))
    if n <= 0: continue
    let step = len / n.float
    for i in 0 ..< n:
      let t = (i.float + 0.5) * step / len
      result.subs.add star(sx + (ex - sx) * t, sy + (ey - sy) * t, min(r, step / 2), 8, 2, -PI / 2)
