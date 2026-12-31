## The path tools illustrators added to their drawing program as plug-ins, made here for every
## system the kit runs on (0.90):
##
## - smart path tools: an open end carried on until it meets another path (`extendToMeet`), a
##   piece cut away between the paths that cross it (`trimBetween`), a point taken out with the
##   curve kept (`removePointKeepShape`), an arc on from an end, along its direction
##   (`tangentArcTo`), the circle through three points (`circleThrough`);
## - collisions and filling a space: how far a shape moves before it touches others
##   (`slideUntilTouching`), circles packed into a shape (`packCircles`), a shape's copies in them
##   (`copiesInCircles`);
## - a shape's colors changed as a picture's are -- hue, saturation, brightness, curves -- its
##   gradients' too (`adjustShapeColors`), and a picture as a vector halftone of dots, squares,
##   diamonds or lines (`vectorHalftone`);
## - textures that stay live on a shape's fill (`textureFx`), and a hand-drawn line steadied before
##   it becomes curves (`steadyStroke`).
##
## .. code-block:: nim
##   let circles = packCircles(L.shape.path, minR = 4, maxR = 40, gap = 2, seed = 1)
##   discard d.addShapeLayer(ShapeData(path: circlesPath(circles), fill: solidPaint(gold)), "Circles")
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, algorithm]
import gfx, photo, photopaint, photoshapes, photofx, pathtools, photolooks, photorender

type Pt = (float, float)

const kappa = 0.5522847498

proc sub(a, b: Pt): Pt {.inline.} = (a[0] - b[0], a[1] - b[1])
proc add(a, b: Pt): Pt {.inline.} = (a[0] + b[0], a[1] + b[1])
proc mul(a: Pt; k: float): Pt {.inline.} = (a[0] * k, a[1] * k)
proc dot(a, b: Pt): float {.inline.} = a[0] * b[0] + a[1] * b[1]
proc cross(a, b: Pt): float {.inline.} = a[0] * b[1] - a[1] * b[0]
proc len(a: Pt): float {.inline.} = sqrt(a[0] * a[0] + a[1] * a[1])
proc unit(a: Pt): Pt {.inline.} =
  let l = a.len
  if l < 1e-12: (0.0, 0.0) else: (a[0] / l, a[1] / l)

proc bezAt(a, b: PathPoint; t: float): Pt =
  let mt = 1 - t
  (mt * mt * mt * a.p[0] + 3 * mt * mt * t * a.outH[0] + 3 * mt * t * t * b.inH[0] + t * t * t * b.p[0],
   mt * mt * mt * a.p[1] + 3 * mt * mt * t * a.outH[1] + 3 * mt * t * t * b.inH[1] + t * t * t * b.p[1])

proc segs(sp: SubPath): int = (if sp.closed: sp.pts.len else: max(0, sp.pts.len - 1))

proc segPts(sp: SubPath; k: int; n = 24): seq[Pt] =
  ## (segment `k` as n + 1 points)
  let a = sp.pts[k]
  let b = sp.pts[(k + 1) mod sp.pts.len]
  for j in 0 .. n: result.add bezAt(a, b, j / n)

proc segHit(p, p2, q, q2: Pt): tuple[hit: bool; t, u: float] =
  ## (where segment p..p2 meets q..q2: their parts t, u)
  let r = p2.sub(p)
  let s = q2.sub(q)
  let den = cross(r, s)
  if abs(den) < 1e-12: return
  let qp = q.sub(p)
  let t = cross(qp, s) / den
  let u = cross(qp, r) / den
  if t >= -1e-9 and t <= 1 + 1e-9 and u >= -1e-9 and u <= 1 + 1e-9: (true, t, u) else: (false, t, u)

# ---- smart path tools ------------------------------------------------------------------------------------

proc endTangent(sp: SubPath; atEnd: bool): (Pt, Pt) =
  ## (an open subpath's end point, and the way it goes on out of it)
  let n = sp.pts.len
  if atEnd:
    let e = sp.pts[n - 1]
    var d = e.p.sub(e.inH)
    if d.len < 1e-9 and n > 1: d = e.p.sub(sp.pts[n - 2].outH)
    if d.len < 1e-9 and n > 1: d = e.p.sub(sp.pts[n - 2].p)
    (e.p, d.unit)
  else:
    let s = sp.pts[0]
    var d = s.p.sub(s.outH)
    if d.len < 1e-9 and n > 1: d = s.p.sub(sp.pts[1].inH)
    if d.len < 1e-9 and n > 1: d = s.p.sub(sp.pts[1].p)
    (s.p, d.unit)

proc extendToMeet*(p: Path; sub: int; atEnd: bool; others: openArray[Path]; reach = 100000.0): Path =
  ## The open subpath `sub` of `p` carried on straight from its end (`atEnd`, else its start), the
  ## way it goes there, to where it first meets one of `others` or another of `p`'s subpaths --
  ## a point added there. `p` as it is when it meets nothing within `reach`.
  result = p
  if sub < 0 or sub >= p.subs.len or p.subs[sub].closed or p.subs[sub].pts.len < 2: return
  let (e, dir) = endTangent(p.subs[sub], atEnd)
  if dir.len < 1e-9: return
  let far = e.add(dir.mul(reach))
  var best = 2.0
  var targets: seq[Path] = @others
  var own = p
  own.subs.delete(sub)
  targets.add own
  for q in targets:
    for poly in flatten(q, 24):
      for i in 0 ..< poly.len - 1 + (if poly.len > 2: 1 else: 0):
        let a = poly[i]
        let b = poly[(i + 1) mod poly.len]
        let h = segHit(e, far, a, b)
        if h.hit and h.t > 1e-7 and h.t < best: best = h.t
  if best > 1: return
  let hit = e.add(far.sub(e).mul(best))
  let np = PathPoint(p: hit, inH: hit, outH: hit)
  if atEnd: result.subs[sub].pts.add np
  else: result.subs[sub].pts.insert(np, 0)

proc crossings(sp: SubPath; others: seq[seq[Pt]]): seq[float] =
  ## (the places along `sp` where it crosses the polylines `others`, in order: found on its curves
  ## in short pieces, then made exact by halving)
  for k in 0 ..< sp.segs:
    let pts = segPts(sp, k)
    let a = sp.pts[k]
    let b = sp.pts[(k + 1) mod sp.pts.len]
    let m = float(pts.len - 1)
    for j in 0 ..< pts.len - 1:
      for poly in others:
        for i in 0 ..< poly.len - 1:
          let h = segHit(pts[j], pts[j + 1], poly[i], poly[i + 1])
          if not h.hit: continue
          let q0 = poly[i]
          let dq = poly[i + 1].sub(q0)
          var lo = j.float / m
          var hi = (j + 1).float / m
          let slo = cross(dq, bezAt(a, b, lo).sub(q0))
          for _ in 0 ..< 40:
            let mid = (lo + hi) / 2
            let sm = cross(dq, bezAt(a, b, mid).sub(q0))
            if (sm < 0) == (slo < 0): lo = mid else: hi = mid
          result.add k.float + (lo + hi) / 2
  result.sort()

proc trimBetween*(p: Path; sub: int; x, y: float; others: openArray[Path]): Path =
  ## The piece of subpath `sub` nearest (`x`, `y`) cut away: between the two places round it where
  ## other paths (`others`, and `p`'s other subpaths) cross it -- or, with none on a side, up to
  ## its end. A closed subpath is opened there. With no crossing at all the subpath goes.
  result = p
  if sub < 0 or sub >= p.subs.len: return
  let sp = p.subs[sub]
  let n = sp.segs
  if n == 0: return
  var polys: seq[seq[Pt]]
  for q in others:
    for poly in flatten(q, 24):
      var pl = poly
      if pl.len > 2 and q.subs.len > 0: pl.add pl[0]
      polys.add pl
  for i, s2 in p.subs:
    if i == sub: continue
    for poly in flatten(Path(subs: @[s2]), 24):
      var pl = poly
      if s2.closed and pl.len > 2: pl.add pl[0]
      polys.add pl
  let xs = crossings(sp, polys)
  let at = nearestPlace(Path(subs: @[sp]), x, y, 1e9).at
  if xs.len == 0:
    result.subs.delete(sub)
    return
  var lo = -1.0
  var hi = -1.0
  for c in xs:
    if c < at: lo = c
    elif hi < 0: hi = c
  var keep: seq[SubPath]
  if sp.closed:
    # (round the loop: what is kept goes from the crossing after the place on to the one before it)
    let loU = if lo >= 0: lo else: xs[^1] - n.float
    let hiU = if hi >= 0: hi else: xs[0] + n.float
    var a = hiU
    var b = loU + n.float
    if a >= n.float:
      a -= n.float
      b -= n.float
    if b > a + 1e-9: keep.add piece(sp, a, b)
  else:
    if lo > 1e-9: keep.add piece(sp, 0, lo)
    if hi >= 0 and hi < n.float: keep.add piece(sp, hi, n.float)
  result.subs.delete(sub)
  for k in countdown(keep.high, 0):
    var s2 = keep[k]
    s2.op = sp.op
    s2.closed = false
    if s2.pts.len >= 2: result.subs.insert(s2, sub)

proc fitCubic(pts: seq[Pt]; t1, t2: Pt): (Pt, Pt) =
  ## (the handles of one curve from pts[0] to pts[^1] through the points between, leaving along
  ## `t1` and arriving along `t2`: least squares on their lengths -- Schneider's)
  let p0 = pts[0]
  let p3 = pts[^1]
  var u = newSeq[float](pts.len)
  for i in 1 ..< pts.len: u[i] = u[i - 1] + pts[i].sub(pts[i - 1]).len
  let total = max(1e-9, u[^1])
  for i in 0 ..< u.len: u[i] /= total
  var c00, c01, c11, x0, x1 = 0.0
  for i, q in pts:
    let t = u[i]
    let mt = 1 - t
    let a1 = t1.mul(3 * mt * mt * t)
    let a2 = t2.mul(3 * mt * t * t)
    c00 += dot(a1, a1)
    c01 += dot(a1, a2)
    c11 += dot(a2, a2)
    let tmp = q.sub(p0.mul(mt * mt * mt + 3 * mt * mt * t).add(p3.mul(3 * mt * t * t + t * t * t)))
    x0 += dot(a1, tmp)
    x1 += dot(a2, tmp)
  let det = c00 * c11 - c01 * c01
  var al1, al2: float
  if abs(det) > 1e-12:
    al1 = (x0 * c11 - c01 * x1) / det
    al2 = (c00 * x1 - c01 * x0) / det
  let seg = p3.sub(p0).len
  if al1 < 1e-6 * seg or al2 < 1e-6 * seg:
    al1 = seg / 3
    al2 = seg / 3
  (p0.add(t1.mul(al1)), p3.add(t2.mul(al2)))

proc removePointKeepShape*(p: Path; sub, i: int): Path =
  ## Point `i` of subpath `sub` taken out, the curve through where it was kept as near as one
  ## curve can: its neighbours' handles fitted to the two curves it joined.
  result = p
  if sub < 0 or sub >= p.subs.len: return
  let sp = p.subs[sub]
  let n = sp.pts.len
  if i < 0 or i >= n or n <= 2: return
  if not sp.closed and (i == 0 or i == n - 1):
    result.subs[sub].pts.delete(i)
    return
  let ia = (i - 1 + n) mod n
  let ib = (i + 1) mod n
  let a = sp.pts[ia]
  let m = sp.pts[i]
  let b = sp.pts[ib]
  var samples: seq[Pt]
  for j in 0 .. 16: samples.add bezAt(a, m, j / 16)
  for j in 1 .. 16: samples.add bezAt(m, b, j / 16)
  var t1 = a.outH.sub(a.p).unit
  if t1.len < 1e-9: t1 = samples[1].sub(a.p).unit
  var t2 = b.inH.sub(b.p).unit
  if t2.len < 1e-9: t2 = samples[^2].sub(b.p).unit
  let (h1, h2) = fitCubic(samples, t1, t2)
  result.subs[sub].pts[ia].outH = h1
  result.subs[sub].pts[ib].inH = h2
  result.subs[sub].pts.delete(i)

proc arcCurves(c: Pt; r, a0, sweep: float): seq[(Pt, Pt, Pt)] =
  ## (an arc of the circle round `c` from angle a0 through `sweep`: its curves, each a quarter
  ## turn at most -- the handles out, in, and the end)
  let n = max(1, int(ceil(abs(sweep) / (PI / 2) - 1e-9)))
  let step = sweep / n.float
  let k = 4 / 3 * tan(step / 4)
  var a = a0
  for _ in 0 ..< n:
    let b = a + step
    let p0 = (c[0] + r * cos(a), c[1] + r * sin(a))
    let p1 = (c[0] + r * cos(b), c[1] + r * sin(b))
    let h0 = p0.add((-sin(a) * r * k, cos(a) * r * k))
    let h1 = p1.sub((-sin(b) * r * k, cos(b) * r * k))
    result.add (h0, h1, p1)
    a = b

proc tangentArcTo*(p: Path; sub: int; x, y: float; atEnd = true): Path =
  ## An arc added to the open subpath `sub` from its end (`atEnd`, else its start), going on the way
  ## the path goes there, to (`x`, `y`): a circle's arc tangent to it (a straight line when the
  ## point is straight ahead).
  result = p
  if sub < 0 or sub >= p.subs.len or p.subs[sub].closed or p.subs[sub].pts.len < 1: return
  if not atEnd:
    # (from the start: the subpath the other way round, the arc on its end, turned back)
    var q = p
    q.subs[sub] = reversed(p.subs[sub])
    q = tangentArcTo(q, sub, x, y, true)
    result.subs[sub] = reversed(q.subs[sub])
    return
  let sp = p.subs[sub]
  let (e, t) = if sp.pts.len >= 2: endTangent(sp, true) else: (sp.pts[0].p, (1.0, 0.0))
  let q = (x, y)
  let d = q.sub(e)
  let nrm = (-t[1], t[0])
  let dn = dot(d, nrm)
  if abs(dn) < 1e-6 * max(1.0, d.len):
    result.subs[sub].pts.add PathPoint(p: q, inH: q, outH: q)
    return
  let r = dot(d, d) / (2 * dn)                 # (signed: the side the center is on)
  let c = e.add(nrm.mul(r))
  let a0 = arctan2(e[1] - c[1], e[0] - c[0])
  let a1 = arctan2(q[1] - c[1], q[0] - c[0])
  var sweep = a1 - a0
  # (round the way the path goes at its end)
  if r > 0:
    while sweep <= 0: sweep += 2 * PI
  else:
    while sweep >= 0: sweep -= 2 * PI
  var last = result.subs[sub].pts.high
  for (h0, h1, p1) in arcCurves(c, abs(r), a0, sweep):
    result.subs[sub].pts[last].outH = h0
    result.subs[sub].pts.add PathPoint(p: p1, inH: h1, outH: p1)
    last = result.subs[sub].pts.high

proc circleThrough*(a, b, c: (float, float)): SubPath =
  ## The circle through three points (closed, four curves); none (no points) when they are on one
  ## line.
  let d = 2 * (a[0] * (b[1] - c[1]) + b[0] * (c[1] - a[1]) + c[0] * (a[1] - b[1]))
  if abs(d) < 1e-9: return
  let a2 = a[0] * a[0] + a[1] * a[1]
  let b2 = b[0] * b[0] + b[1] * b[1]
  let c2 = c[0] * c[0] + c[1] * c[1]
  let ux = (a2 * (b[1] - c[1]) + b2 * (c[1] - a[1]) + c2 * (a[1] - b[1])) / d
  let uy = (a2 * (c[0] - b[0]) + b2 * (a[0] - c[0]) + c2 * (b[0] - a[0])) / d
  let r = hypot(a[0] - ux, a[1] - uy)
  ellipsePath(ux - r, uy - r, ux + r, uy + r).subs[0]

# ---- collisions and filling a space ----------------------------------------------------------------------

proc polysOf(p: Path): seq[seq[Pt]] =
  for poly in flatten(p, 12):
    if poly.len >= 2: result.add poly

proc inPoly(poly: seq[Pt]; x, y: float): bool =
  var j = poly.high
  for i in 0 ..< poly.len:
    let (xi, yi) = poly[i]
    let (xj, yj) = poly[j]
    if ((yi > y) != (yj > y)) and x < (xj - xi) * (y - yi) / (yj - yi + 1e-300) + xi: result = not result
    j = i

proc inside*(p: Path; x, y: float): bool =
  ## Whether (`x`, `y`) is inside the outline of `p` (its closed subpaths, even-odd).
  for poly in polysOf(p):
    if poly.inPoly(x, y): result = not result

proc touches(a, b: seq[seq[Pt]]; dx, dy: float): bool =
  ## (whether polygons `a` moved by dx, dy meet polygons `b`: an edge crossing, or one inside the other)
  for pa in a:
    for pb in b:
      for i in 0 ..< pa.len:
        let p0 = (pa[i][0] + dx, pa[i][1] + dy)
        let p1 = (pa[(i + 1) mod pa.len][0] + dx, pa[(i + 1) mod pa.len][1] + dy)
        for j in 0 ..< pb.len:
          if segHit(p0, p1, pb[j], pb[(j + 1) mod pb.len]).hit: return true
      if pb.inPoly(pa[0][0] + dx, pa[0][1] + dy) or pa.inPoly(pb[0][0] - dx, pb[0][1] - dy): return true

proc polyBox(poly: seq[Pt]): (float, float, float, float) =
  result = (1e300, 1e300, -1e300, -1e300)
  for (x, y) in poly:
    result = (min(result[0], x), min(result[1], y), max(result[2], x), max(result[3], y))

proc slideUntilTouching*(moving: Path; dx, dy: float; obstacles: openArray[Path]): float =
  ## How much (0..1) of the move (`dx`, `dy`) `moving` makes before it touches one of `obstacles`:
  ## 1 when it touches none on the way; 0 when it touches one already. Exact for outlines moved
  ## straight: each corner's way met with the other's sides.
  let a = polysOf(moving)
  if a.len == 0: return 1
  var ax0, ay0 = 1e300
  var ax1, ay1 = -1e300
  for pa in a:
    let bb = polyBox(pa)
    ax0 = min(ax0, bb[0]); ay0 = min(ay0, bb[1]); ax1 = max(ax1, bb[2]); ay1 = max(ay1, bb[3])
  # (only the obstacles in the way: their box meets the box the move sweeps)
  let sx0 = min(ax0, ax0 + dx) - 1
  let sy0 = min(ay0, ay0 + dy) - 1
  let sx1 = max(ax1, ax1 + dx) + 1
  let sy1 = max(ay1, ay1 + dy) + 1
  var b: seq[seq[Pt]]
  for o in obstacles:
    for pb in polysOf(o):
      let bb = polyBox(pb)
      if bb[2] >= sx0 and bb[0] <= sx1 and bb[3] >= sy0 and bb[1] <= sy1: b.add pb
  if b.len == 0: return 1
  if touches(a, b, 0, 0): return 0
  var t = 1.0
  for pa in a:
    for p in pa:
      let p2 = (p[0] + dx, p[1] + dy)
      for pb in b:
        for j in 0 ..< pb.len:
          let h = segHit(p, p2, pb[j], pb[(j + 1) mod pb.len])
          if h.hit: t = min(t, h.t)
  for pb in b:
    for q in pb:
      let q2 = (q[0] - dx, q[1] - dy)
      for pa in a:
        for i in 0 ..< pa.len:
          let h = segHit(q, q2, pa[i], pa[(i + 1) mod pa.len])
          if h.hit: t = min(t, h.t)
  if t >= 1: return 1
  # (a hair short of touching: moved there, it does not overlap)
  let len = max(1e-9, hypot(dx, dy))
  max(0.0, t - 0.01 / len)

proc pathBox(p: Path): (float, float, float, float) =
  var x0, y0 = 1e300
  var x1, y1 = -1e300
  for poly in polysOf(p):
    for (x, y) in poly:
      x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y)
  (x0, y0, x1, y1)

proc segDist(p, a, b: Pt): float =
  let ab = b.sub(a)
  let t = clamp(dot(p.sub(a), ab) / max(1e-12, dot(ab, ab)), 0.0, 1.0)
  p.sub(a.add(ab.mul(t))).len

proc packCircles*(boundary: Path; minR, maxR, gap: float; seed = 1; most = 3000): seq[tuple[x, y, r: float]] =
  ## Circles packed inside `boundary`'s outline, none touching another or the edge (`gap` pixels
  ## kept), each as big as fits up to `maxR` and no smaller than `minR`, the big ones first: up to
  ## `most` of them, placed at random by `seed`.
  let polys = polysOf(boundary)
  if polys.len == 0: return
  let (x0, y0, x1, y1) = pathBox(boundary)
  let w = x1 - x0
  let h = y1 - y0
  if w <= 0 or h <= 0: return
  # (inside or not: the outline filled once, even-odd, on a grid of at most 1024 a side)
  let k = max(1.0, max(w, h) / 1024)
  let mw = int(w / k) + 1
  let mh = int(h / k) + 1
  var mask = newSeq[bool](mw * mh)
  for my in 0 ..< mh:
    let y = y0 + (my.float + 0.5) * k
    var xs: seq[float]
    for poly in polys:
      for i in 0 ..< poly.len:
        let a = poly[i]
        let b = poly[(i + 1) mod poly.len]
        if (a[1] > y) != (b[1] > y): xs.add a[0] + (y - a[1]) / (b[1] - a[1]) * (b[0] - a[0])
    xs.sort()
    var j = 0
    while j + 1 < xs.len:
      let s0 = clamp(int((xs[j] - x0) / k + 0.5), 0, mw)
      let s1 = clamp(int((xs[j + 1] - x0) / k + 0.5), 0, mw)
      for mx in s0 ..< s1: mask[my * mw + mx] = true
      j += 2
  proc isIn(x, y: float): bool =
    let mx = int((x - x0) / k)
    let my = int((y - y0) / k)
    mx >= 0 and my >= 0 and mx < mw and my < mh and mask[my * mw + mx]
  # (the edges in buckets: only those near a point are measured -- a circle is no bigger than maxR)
  let reach = maxR + gap + 1
  let cell = max(2.0, reach)
  let gw = max(1, int(w / cell) + 1)
  let gh = max(1, int(h / cell) + 1)
  var edges: seq[(Pt, Pt)]
  var egrid = newSeq[seq[int]](gw * gh)
  for poly in polys:
    for i in 0 ..< poly.len:
      let a = poly[i]
      let b = poly[(i + 1) mod poly.len]
      edges.add (a, b)
      let e = edges.high
      let cx0 = clamp(int((min(a[0], b[0]) - reach - x0) / cell), 0, gw - 1)
      let cx1 = clamp(int((max(a[0], b[0]) + reach - x0) / cell), 0, gw - 1)
      let cy0 = clamp(int((min(a[1], b[1]) - reach - y0) / cell), 0, gh - 1)
      let cy1 = clamp(int((max(a[1], b[1]) + reach - y0) / cell), 0, gh - 1)
      for cy in cy0 .. cy1:
        for cx in cx0 .. cx1: egrid[cy * gw + cx].add e
  # (the circles in buckets too, big enough that two touching circles are in neighbouring ones)
  let ccell = 2 * maxR + gap + 1
  let cw = max(1, int(w / ccell) + 1)
  let ch = max(1, int(h / ccell) + 1)
  var grid = newSeq[seq[int]](cw * ch)
  var tries = 0
  let budget = min(most * 40, 200_000)
  var n = 0
  while tries < budget and result.len < most:
    inc tries
    inc n
    let x = x0 + hash01(n, 1, seed) * w
    let y = y0 + hash01(n, 2, seed) * h
    if not isIn(x, y): continue
    let gx = clamp(int((x - x0) / cell), 0, gw - 1)
    let gy = clamp(int((y - y0) / cell), 0, gh - 1)
    var r = maxR
    for e in egrid[gy * gw + gx]:
      r = min(r, segDist((x, y), edges[e][0], edges[e][1]) - gap)
      if r < minR: break
    if r < minR: continue
    var ok = true
    let qx = clamp(int((x - x0) / ccell), 0, cw - 1)
    let qy = clamp(int((y - y0) / ccell), 0, ch - 1)
    for yy in max(0, qy - 1) .. min(ch - 1, qy + 1):
      for xx in max(0, qx - 1) .. min(cw - 1, qx + 1):
        for idx in grid[yy * cw + xx]:
          let c = result[idx]
          r = min(r, hypot(c.x - x, c.y - y) - c.r - gap)
          if r < minR:
            ok = false
            break
        if not ok: break
      if not ok: break
    if not ok: continue
    # (the big ones first: early on, a circle much smaller than it could be waits)
    let wantBig = maxR * (1 - tries / budget)
    if r < wantBig * 0.5 and tries < budget div 2: continue
    result.add (x, y, r)
    grid[qy * cw + qx].add result.high

proc circlesPath*(cs: openArray[tuple[x, y, r: float]]): Path =
  ## The circles as one path, a closed subpath each.
  for c in cs: result.subs.add ellipsePath(c.x - c.r, c.y - c.r, c.x + c.r, c.y + c.r).subs[0]

proc copiesInCircles*(shape: Path; cs: openArray[tuple[x, y, r: float]]; turn = false; seed = 1): Path =
  ## `shape` copied into each circle, as big as fits in it, turned at random with `turn`.
  let (x0, y0, x1, y1) = pathBox(shape)
  let sw = max(1e-9, x1 - x0)
  let sh = max(1e-9, y1 - y0)
  let mx = (x0 + x1) / 2
  let my = (y0 + y1) / 2
  let half = hypot(sw, sh) / 2
  for k, c in cs:
    let s = c.r / half
    let a = if turn: hash01(k, 7, seed) * 2 * PI else: 0.0
    let (ca, sa) = (cos(a), sin(a))
    var cp = shape
    cp.mapPoints(proc (x, y: float): (float, float) =
      let u = (x - mx) * s
      let v = (y - my) * s
      (c.x + u * ca - v * sa, c.y + u * sa + v * ca))
    for k2, sp in cp.subs:
      var s2 = sp
      if k2 == 0: s2.joined = false
      result.subs.add s2

# ---- a shape's colors, and vector halftones --------------------------------------------------------------

proc adjustPaintColors*(p: var ShapePaint; f: proc (c: uint32): uint32) =
  ## Every color of a fill or stroke -- a solid color, a gradient's ends and stops, a freeform
  ## gradient's points, a pattern's pixels -- through `f` (its alpha kept).
  template keepA(c: uint32): uint32 = (c and 0xFF000000'u32) or (f(c or 0xFF000000'u32) and 0x00FFFFFF'u32)
  p.color = keepA(p.color)
  p.color2 = keepA(p.color2)
  for s in p.stops.mitems: s.color = keepA(s.color)
  for q in p.points.mitems: q.color = keepA(q.color)
  for c in p.pattern.mitems: c = keepA(c)

proc adjustShapeColors*(s: var ShapeData; f: proc (c: uint32): uint32) =
  ## A shape's fill and stroke colors through `f` (`adjustPaintColors`).
  adjustPaintColors(s.fill, f)
  adjustPaintColors(s.stroke, f)

proc colorThrough*(fn: FilterFn; c: uint32): uint32 =
  ## A color through a picture's filter (an adjustment: Hue/Saturation, Curves...): one pixel.
  let o = fn(Img(w: 1, h: 1, px: @[c]), rect(0, 0, 1, 1))
  if o.px.len == 1: o.px[0] else: c

const HalftoneShapes* = ["Dots", "Squares", "Diamonds", "Lines"]
  ## (what `vectorHalftone` draws)

proc vectorHalftone*(im: Img; x0, y0: float; cell, angle: float; shape: int; most = 1.0;
                     invert = false): Path =
  ## The picture `im` (placed at `x0`, `y0`) as a halftone of shapes -- dots, squares, diamonds
  ## (`HalftoneShapes`) on a grid of `cell` pixels turned `angle` degrees, as big as the picture
  ## is dark there (`most`: the biggest, 1 touching), or lines across it as thick; light ones
  ## with `invert`. One path: a shape layer to fill.
  # (0.99.59: a cursor -- the closures under here kept a copy of it all, made at every call)
  let im {.cursor.} = im
  let c = max(2.0, cell)
  let a = degToRad(angle)
  let (ca, sa) = (cos(a), sin(a))
  let w = float(im.w)
  let h = float(im.h)
  let diag = hypot(w, h)
  let n = int(diag / c) + 2
  let cx = w / 2
  let cy = h / 2
  proc darkAt(x, y: float): float =
    # (the mean over the cell, a few samples)
    var s = 0.0
    var k = 0
    for dy in [-0.25, 0.25]:
      for dx in [-0.25, 0.25]:
        let px = im.at(int(x + dx * c), int(y + dy * c))
        let al = float(px shr 24) / 255
        s += (1 - lumaOf(px) / 255) * al
        inc k
    let d = s / k.float
    if invert: 1 - d else: d
  for j in -n .. n:
    if shape == 3:
      # (lines: along each grid row, its thickness following the dark)
      var top, bottom: seq[Pt]
      for i in -n .. n:
        let u = i.float * c
        let v = j.float * c
        let x = cx + u * ca - v * sa
        let y = cy + u * sa + v * ca
        if x < -c or y < -c or x > w + c or y > h + c: continue
        let t = if x >= 0 and y >= 0 and x < w and y < h: darkAt(x, y) * most * c / 2 else: 0.0
        top.add (x0 + x + sa * t, y0 + y - ca * t)
        bottom.add (x0 + x - sa * t, y0 + y + ca * t)
      if top.len >= 2:
        var sp = SubPath(closed: true)
        for q in top: sp.pts.add PathPoint(p: q, inH: q, outH: q)
        for k in countdown(bottom.high, 0): sp.pts.add PathPoint(p: bottom[k], inH: bottom[k], outH: bottom[k])
        result.subs.add sp
      continue
    for i in -n .. n:
      let u = i.float * c
      let v = j.float * c
      let x = cx + u * ca - v * sa
      let y = cy + u * sa + v * ca
      if x < 0 or y < 0 or x >= w or y >= h: continue
      let d = darkAt(x, y)
      if d < 0.02: continue
      let px = x0 + x
      let py = y0 + y
      case shape
      of 1, 2:
        # (a square, as big as the dark's share of the cell; turned with the grid, or a diamond)
        let half = sqrt(d) * c / 2 * most
        let t = if shape == 2: a + PI / 4 else: a
        var sp = SubPath(closed: true)
        for k in 0 .. 3:
          let ang = t + PI / 4 + k.float * PI / 2
          let q = (px + cos(ang) * half * sqrt(2.0), py + sin(ang) * half * sqrt(2.0))
          sp.pts.add PathPoint(p: q, inH: q, outH: q)
        result.subs.add sp
      else:
        # (a dot whose area is the dark's share of the cell's)
        let r = sqrt(d / PI) * c * most
        result.subs.add ellipsePath(px - r, py - r, px + r, py + r).subs[0]

# ---- live textures on a fill; a steadied hand ------------------------------------------------------------

const TextureKinds* = ["Paper", "Canvas", "Grain", "Linen", "Concrete", "Watercolor"]
  ## (the textures `textureFx` lays over a fill)

proc texturePattern*(kind, size: int; seed = 1): Img =
  ## A tile of texture `kind` (`TextureKinds`), `size` pixels square, seamless: gray, light
  ## around the middle, to multiply a fill by.
  let s = clamp(size, 16, 1024)
  var im = newImg(s, s)
  # (the noise of a texture, made seamless: worked out on a torus)
  for y in 0 ..< s:
    for x in 0 ..< s:
      let a = x.float / s.float * 2 * PI
      let b = y.float / s.float * 2 * PI
      let (u, v, w, z) = (cos(a), sin(a), cos(b), sin(b))
      var t: float
      case kind
      of 1:
        # (canvas: a weave)
        let wx = sin(x.float * 2 * PI / 6) * 0.5 + 0.5
        let wy = sin(y.float * 2 * PI / 6) * 0.5 + 0.5
        t = 0.78 + 0.12 * (if ((x div 6) + (y div 6)) mod 2 == 0: wx else: wy) + perlin(u * 3 + w, v * 3 + z, seed) * 0.06
      of 2: t = 0.82 + (hash01(x, y, seed) - 0.5) * 0.3
      of 3:
        # (linen: threads across and down, uneven)
        t = 0.82 + 0.08 * sin(y.float * 2.1 + perlin(u * 8, w * 2, seed) * 3) +
            0.06 * sin(x.float * 2.3 + perlin(v * 8, z * 2, seed + 1) * 3)
      of 4:
        t = 0.75 + fbm(u * 2 + w * 2, v * 2 + z * 2, 5, seed) * 0.3 + (hash01(x, y, seed) - 0.5) * 0.12
      of 5:
        t = 0.8 + fbm(u * 1.5 + w, v * 1.5 + z, 4, seed) * 0.35
      else:
        # (paper: fibres and a light grain)
        t = 0.88 + fbm(u * 3 + w * 3, v * 3 + z * 3, 5, seed) * 0.12 + (hash01(x, y, seed) - 0.5) * 0.06
      let g = clamp(int(t * 255), 0, 255)
      im.px[y * s + x] = argb(255, g, g, g)
  im

proc textureFx*(fx: var LayerFx; kind, size, opacity: int; seed = 1) =
  ## A texture (`TextureKinds`) laid over a layer's fill as its style's Pattern Overlay, multiplied:
  ## it stays live -- the shape changed, the texture follows; changed or taken off in the style.
  let t = texturePattern(kind, size, seed)
  var e = fx.fx[fxPatternOverlay]
  e.on = true
  e.mode = bmMultiply
  e.opacity = clamp(opacity, 0, 100)
  e.pattern = t.px
  e.patternW = t.w
  e.patternH = t.h
  if e.scale == 0: e.scale = 100
  fx.fx[fxPatternOverlay] = e

proc steadyStroke*(pts: openArray[(float, float)]; amount: float): seq[(float, float)] =
  ## A line drawn by hand steadied before it becomes curves (`fitPath`): the point drawn pulled
  ## along behind the hand on a string (`amount` 0..100: how long), then its corners softened.
  if pts.len < 3 or amount <= 0: return @pts
  let str = amount / 100 * 24
  var cur = pts[0]
  result.add cur
  for i in 1 ..< pts.len:
    let d = pts[i].sub(cur)
    let l = d.len
    if l > str:
      cur = cur.add(d.mul((l - str) / l))
      result.add cur
  result.add pts[^1]
  # (twice round Chaikin's corner cutting: the steps between the points gone)
  for _ in 0 ..< (if amount > 50: 2 else: 1):
    if result.len < 3: break
    var r2 = @[result[0]]
    for i in 0 ..< result.len - 1:
      let a = result[i]
      let b = result[i + 1]
      r2.add a.mul(0.75).add(b.mul(0.25))
      r2.add a.mul(0.25).add(b.mul(0.75))
    r2.add result[^1]
    result = r2
