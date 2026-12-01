## Arrows drawn by a drag (0.92), as the arrow plug-ins illustrators add to their drawing program
## make them: the way the line goes -- straight, an arc, a loop, a step, a smooth step, an S, bent,
## an elbow, a zigzag or any line --, its head at its end, its start or both (the line ends of
## `retroui/photo`, four more among them: a hollow arrow, a ring, a half arrow, a half open arrow),
## the head's size, length, width and angle, a gap before what it points at, the head past the
## end; the line's width, taper (a width profile), ends, corners and dashes.
##
## An arrow is an ordinary shape -- an open path stroked, its ends drawn by the renderer -- so it
## is moved, turned, exported and printed as any other. What made it is kept with it (`arrowMeta`
## in its layer's `meta`): `arrowFromMeta` gives it back, where the shape is now, so a panel can
## change one setting and draw the arrow again (`arrowShape`).
##
## .. code-block:: nim
##   var spec = defaultArrow()
##   spec.route = arLoop
##   spec.profile = apGrow
##   let s = arrowShape(spec, (40.0, 300.0), (360.0, 80.0), 0xFF000000'u32)
##   let L = d.addShapeLayer(s, "Arrow")
##   L.meta = arrowMeta(spec, (40.0, 300.0), (360.0, 80.0), @[], s.path)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, json, strutils, algorithm]
import photo, photoshapes

type
  Pt = (float, float)

  ArrowRoute* = enum
    ## The way the line goes from where the drag began to where it ended.
    arStraight = "Straight", arArc = "Arc", arLoop = "Loop", arStep = "Step",
    arSmoothStep = "Smooth Step", arSCurve = "S-Curve", arBent = "Bent", arElbow = "Elbow",
    arZigzag = "Zigzag", arFree = "Any Line"

  ArrowTip* = enum
    ## Which way the last part of a stepped, bent or elbow arrow goes (Auto: as the drag goes).
    atAuto = "Auto", atRight = "Right", atLeft = "Left", atUp = "Up", atDown = "Down"

  ArrowProfile* = enum
    ## How the line's width changes along it (a width profile).
    apUniform = "Uniform", apGrow = "Thin to Full", apShrink = "Full to Thin",
    apLens = "Thin at Both Ends", apWaist = "Thin in the Middle", apBrush = "Brush"

  ArrowSpec* = object
    ## Everything that makes an arrow (`defaultArrow` has every field its usual value).
    route*: ArrowRoute
    width*: float               ## the line's width, pixels
    head*: LineEnd              ## the arrowhead
    atStart*, atEnd*: bool      ## where it has one
    keepLook*: bool             ## the head grows with the line's width (off: drawn for a width of 4)
    headScale*: float           ## the head's size, % (100: four times the width across and along)
    headLength*, headWidth*: float  ## ... its length and its width besides, %
    headAngle*: float           ## degrees added to each side of its point (-30..30)
    gap*: float                 ## pixels left between the point and the end
    tipBeyond*: bool            ## the head past the end (off: its point at the end)
    cap*: StrokeCap
    join*: StrokeJoin
    dashes*: seq[float]         ## dash, gap... in widths (empty: solid)
    profile*: ArrowProfile
    flipProfile*: bool          ## the profile the other way round
    arcSweep*: float            ## Arc: how far round, degrees (5..350)
    arcFlip*: bool              ## Arc: bulging to the other side
    curve*: float               ## Loop: how much the line bends, -100..100 %
    hill*: bool                 ## Loop: a hill (off: a circle's arc)
    rings*: int                 ## Loop: how many (0..6)
    ringSize*, ringWidth*, ringHeight*: float  ## Loop: the rings' size (% of the length), width, height (%)
    ringTilt*: float            ## Loop: the rings leaning, degrees
    ringReverse*: bool          ## Loop: the rings on the other side
    tip*: ArrowTip              ## Step, Smooth Step, S-Curve, Bent, Elbow, Zigzag: the last part's way
    tipLength*: float           ## Bent: the last part's length, pixels
    keepAngle*: bool            ## Bent: the first part at a multiple of 45 degrees
    bendAt*: float              ## Step, Smooth Step, S-Curve: where it bends, % of the way
    zigs*: int                  ## Zigzag: its turns (1..12)

  ArrowMade* = tuple
    ## An arrow as `arrowFromMeta` gives it back: what made it, where it goes from and to now,
    ## and (Any Line) the line it follows.
    ok: bool
    spec: ArrowSpec
    a, b: (float, float)
    free: seq[PathPoint]

const ArrowDashes* = [("Solid", newSeq[float]()), ("Dashed", @[4.0, 2.0]), ("Long Dash", @[8.0, 3.0]),
                      ("Dotted", @[0.01, 2.0]), ("Dash Dot", @[6.0, 2.0, 0.01, 2.0])]
  ## The dashes the Arrows panel offers (in widths; Dotted with round ends).

proc defaultArrow*(): ArrowSpec =
  ## A plain arrow: straight, 4 pixels wide, its head at its end.
  ArrowSpec(route: arStraight, width: 4, head: leArrow, atEnd: true, keepLook: true, headScale: 100,
            headLength: 100, headWidth: 100, cap: lcButt, join: ljMiter, arcSweep: 90, curve: 45,
            rings: 1, ringSize: 24, ringWidth: 85, ringHeight: 60, tipLength: 40, bendAt: 50, zigs: 1)

# ---- a little geometry ---------------------------------------------------------------------------------

proc `+`(a, b: Pt): Pt {.inline.} = (a[0] + b[0], a[1] + b[1])
proc `-`(a, b: Pt): Pt {.inline.} = (a[0] - b[0], a[1] - b[1])
proc `*`(a: Pt; k: float): Pt {.inline.} = (a[0] * k, a[1] * k)
proc len(a: Pt): float {.inline.} = hypot(a[0], a[1])
proc unit(a: Pt): Pt =
  let l = a.len
  if l < 1e-12: (1.0, 0.0) else: (a[0] / l, a[1] / l)
proc corner(p: Pt): PathPoint = PathPoint(p: p, inH: p, outH: p)

proc smoothFrom(pts, ins, outs: seq[Pt]; spans: seq[float]): seq[PathPoint] =
  ## (points on a curve, its speed arriving at each and leaving it -- per unit of `spans` -- and the
  ## length between each and the next: anchors whose handles follow it, a third of the way to each
  ## neighbour)
  for i, p in pts:
    let back = if i > 0: spans[i - 1] / 3 else: 0.0
    let on = if i < spans.len: spans[i] / 3 else: 0.0
    result.add PathPoint(p: p, inH: p - ins[i] * back, outH: p + outs[i] * on)

proc roundCorners(pts: seq[Pt]; radius: float): seq[PathPoint] =
  ## (a line through `pts` with each corner rounded, as far as `radius`)
  if pts.len < 3 or radius <= 0:
    for p in pts: result.add corner(p)
    return
  result.add corner(pts[0])
  for i in 1 ..< pts.high:
    let a = pts[i - 1]
    let c = pts[i]
    let b = pts[i + 1]
    let r = min(radius, min((c - a).len, (b - c).len) / 2)
    let ua = unit(c - a)
    let ub = unit(b - c)
    let turn = arccos(clamp(ua[0] * ub[0] + ua[1] * ub[1], -1.0, 1.0))
    if r < 0.5 or turn < 1e-3:
      result.add corner(c)
      continue
    # (a circle's arc from r before the corner to r after it: its handles 4/3 tan(turn/4) of the
    # radius it has there)
    let rad = r / max(1e-9, tan(turn / 2))
    let k = 4.0 / 3.0 * tan(turn / 4) * rad
    let p0 = c - ua * r
    let p1 = c + ub * r
    result.add PathPoint(p: p0, inH: p0, outH: p0 + ua * k)
    result.add PathPoint(p: p1, inH: p1 - ub * k, outH: p1)
  result.add corner(pts[^1])

proc tipWay(spec: ArrowSpec; d: Pt; preferAcross = false): Pt =
  ## (the last part's way: as the spec says, else as the drag goes -- along its longer side, or
  ## its shorter one)
  case spec.tip
  of atRight: (1.0, 0.0)
  of atLeft: (-1.0, 0.0)
  of atUp: (0.0, -1.0)
  of atDown: (0.0, 1.0)
  of atAuto:
    let horiz = if preferAcross: abs(d[0]) < abs(d[1]) else: abs(d[0]) >= abs(d[1])
    let sx = if d[0] >= 0: 1.0 else: -1.0
    let sy = if d[1] >= 0: 1.0 else: -1.0
    if horiz: (sx, 0.0) else: (0.0, sy)

# ---- the routes ----------------------------------------------------------------------------------------

proc arcRoute(a, b: Pt; sweepDeg: float; flip: bool): seq[PathPoint] =
  let d = b - a
  let L = d.len
  let th = degToRad(clamp(sweepDeg, 5.0, 350.0))
  let u = unit(d)
  let s = if flip: -1.0 else: 1.0
  let n = (u[1] * s, -u[0] * s)           # (the side it bulges to: the left of the way, as y goes down)
  let r = L / (2 * sin(th / 2))
  let m = (a + b) * 0.5
  let c = m - n * (r * cos(th / 2))
  let a0 = arctan2(a[1] - c[1], a[0] - c[0])
  let bulge = m + n * (r - r * cos(th / 2))
  # (which way round: the one passing the bulge)
  var dir = 1.0
  let mid = a0 + th / 2
  let pm = (c[0] + cos(mid) * r, c[1] + sin(mid) * r)
  if (pm - bulge).len > r * 0.01 + 1e-6: dir = -1.0
  let k = max(1, int(ceil(th / (PI / 2))))
  let dA = dir * th / k.float
  let h = 4.0 / 3.0 * tan(abs(dA) / 4) * r
  for i in 0 .. k:
    let ang = a0 + dA * i.float
    let p = (c[0] + cos(ang) * r, c[1] + sin(ang) * r)
    let tg = (-sin(ang) * dir, cos(ang) * dir)
    result.add PathPoint(p: p, inH: (if i > 0: p - tg * h else: p), outH: (if i < k: p + tg * h else: p))
  result[^1].p = b                         # (exactly where the drag ended)

proc loopRoute(spec: ArrowSpec; a, b: Pt): seq[PathPoint] =
  ## (a line bending as Loop's curve says, with rings along it -- each a turn the line makes
  ## back over itself, as a hand draws a loop)
  let d = b - a
  let L = d.len
  let u = unit(d)
  let nrm = (u[1], -u[0])
  let h = clamp(spec.curve, -100.0, 100.0) / 100 * L / 2
  let hill = spec.hill
  proc base(s: float): Pt =
    var y: float
    if hill or abs(h) < 1e-6:
      y = h * 4 * s * (1 - s)
    else:
      # (a circle's arc through both ends, as high as `h` in the middle)
      let r = (L * L / 4 + h * h) / (2 * abs(h))
      let x = s * L - L / 2
      y = sgn(h).float * (sqrt(max(0.0, r * r - x * x)) - (r - abs(h)))
    a + u * (s * L) + nrm * y
  # (the base by its length: where each length along it is)
  const M = 240
  var cum = newSeq[float](M + 1)
  var prev = base(0)
  for i in 1 .. M:
    let p = base(i / M)
    cum[i] = cum[i - 1] + (p - prev).len
    prev = p
  let total = max(1e-6, cum[M])
  proc sAt(len: float): float =
    let x = clamp(len, 0.0, total)
    var lo = 0
    var hi = M
    while hi - lo > 1:
      let mid = (lo + hi) div 2
      if cum[mid] <= x: lo = mid else: hi = mid
    let span = max(1e-12, cum[hi] - cum[lo])
    (lo.float + (x - cum[lo]) / span) / M
  let rings = clamp(spec.rings, 0, 6)
  let R = clamp(spec.ringSize, 1.0, 100.0) / 100 * total / 2
  let reach = min(R * 1.4, 0.9 * total / float(rings + 1))     # (the length of the line each ring takes)
  let A = R * clamp(spec.ringWidth, 0.0, 300.0) / 100 * 1.2
  let B = R * clamp(spec.ringHeight, 0.0, 300.0) / 100 * 1.4
  let side = if spec.ringReverse: -1.0 else: 1.0
  let tilt = degToRad(spec.ringTilt)
  proc at(len: float): Pt =
    let s = sAt(len)
    var p = base(s)
    for k in 0 ..< rings:
      let c = total * float(k + 1) / float(rings + 1)
      let w = (len - (c - reach / 2)) / reach
      if w <= 0 or w >= 1: continue
      let e = 1e-4
      let tg = unit(base(min(1.0, s + e)) - base(max(0.0, s - e)))
      let nn = (tg[1] * side, -tg[0] * side)
      # (a turn round a circle drawn as the line goes on: forward at its foot, back over the top
      # -- a loop when it turns faster than the line goes)
      let along = A * sin(2 * PI * w)
      let across = B * (1 - cos(2 * PI * w))
      # (leaning most at its top, none where it leaves the line: no corner there)
      let sw = sin(PI * w)
      let lean = tilt * sw * sw
      let ta = along * cos(lean) - across * sin(lean)
      let tc = along * sin(lean) + across * cos(lean)
      p = p + tg * ta + nn * tc
    p
  # (more points in the rings than between them)
  var lens: seq[float]
  let plain = clamp(int(min(total, 1e6) / 40), 6, 400)
  for i in 0 .. plain: lens.add total * i.float / plain.float
  for k in 0 ..< rings:
    let c = total * float(k + 1) / float(rings + 1)
    for j in 0 .. 24: lens.add c - reach / 2 + reach * j.float / 24
  lens.sort(system.cmp[float])
  var pts, ins, outs: seq[Pt]
  var spans: seq[float]
  var last = -1.0
  for l in lens:
    if l - last < 1e-6: continue
    # (the speed each side: it changes where a ring begins and ends)
    let e = max(1e-3, total * 1e-5)
    let p = at(l)
    ins.add (if l > e: (p - at(l - e)) * (1 / e) else: (at(l + e) - p) * (1 / e))
    outs.add (if l < total - e: (at(l + e) - p) * (1 / e) else: ins[^1])
    if pts.len > 0: spans.add l - last
    pts.add p
    last = l
  result = smoothFrom(pts, ins, outs, spans)
  result[0].p = a
  result[0].inH = a
  result[^1].p = b
  result[^1].outH = b

proc stepPoints(spec: ArrowSpec; a, b: Pt): seq[Pt] =
  let d = b - a
  let t = tipWay(spec, d)
  let f = clamp(spec.bendAt, 0.0, 100.0) / 100
  if t[1] == 0:
    var xm = a[0] + d[0] * f
    if spec.tip != atAuto and (b[0] - xm) * t[0] <= 0: xm = b[0] - t[0] * max(1.0, spec.tipLength)
    @[a, (xm, a[1]), (xm, b[1]), b]
  else:
    var ym = a[1] + d[1] * f
    if spec.tip != atAuto and (b[1] - ym) * t[1] <= 0: ym = b[1] - t[1] * max(1.0, spec.tipLength)
    @[a, (a[0], ym), (b[0], ym), b]

proc dropSame(pts: seq[Pt]): seq[Pt] =
  for p in pts:
    if result.len == 0 or (p - result[^1]).len > 1e-6: result.add p

proc arrowRoute*(spec: ArrowSpec; a, b: (float, float); free: seq[PathPoint] = @[]): SubPath =
  ## The middle of the arrow's line, from `a` to `b`, as its route makes it (Any Line: `free`,
  ## the line drawn or picked -- a straight one when there is none).
  result = SubPath()
  let d = b - a
  if d.len < 1e-6 and spec.route != arFree:
    result.pts = @[corner(a), corner(b)]
    return
  case spec.route
  of arStraight: result.pts = @[corner(a), corner(b)]
  of arArc: result.pts = arcRoute(a, b, spec.arcSweep, spec.arcFlip)
  of arLoop: result.pts = loopRoute(spec, a, b)
  of arStep:
    for p in dropSame(stepPoints(spec, a, b)): result.pts.add corner(p)
  of arSmoothStep:
    let pts = dropSame(stepPoints(spec, a, b))
    var r = 1e9
    for i in 1 ..< pts.len: r = min(r, (pts[i] - pts[i - 1]).len)
    result.pts = roundCorners(pts, r)
  of arSCurve:
    let t = tipWay(spec, d)
    let run = abs(d[0] * t[0] + d[1] * t[1])
    let k = max(run, d.len * 0.3) * clamp(spec.bendAt, 0.0, 100.0) / 100 * 1.6
    result.pts = @[PathPoint(p: a, inH: a, outH: a + t * k), PathPoint(p: b, inH: b - t * k, outH: b)]
  of arBent:
    let t = tipWay(spec, d)
    var c = b - t * max(0.0, spec.tipLength)
    if spec.keepAngle:
      # (the first part at a multiple of 45 degrees, meeting the last part's line)
      let ang = round(arctan2((c - a)[1], (c - a)[0]) / (PI / 4)) * (PI / 4)
      let v = (cos(ang), sin(ang))
      let den = v[0] * t[1] - v[1] * t[0]
      if abs(den) > 1e-6:
        let w = b - a
        let s = (w[0] * t[1] - w[1] * t[0]) / den
        if s > 0: c = a + v * s
    for p in dropSame(@[a, c, b]): result.pts.add corner(p)
  of arElbow:
    let t = tipWay(spec, d, preferAcross = true)
    let c = if t[1] == 0: (a[0], b[1]) else: (b[0], a[1])
    for p in dropSame(@[a, c, b]): result.pts.add corner(p)
  of arZigzag:
    let t = tipWay(spec, d)
    let z = clamp(spec.zigs, 1, 12)
    var pts: seq[Pt]
    # (as a Z: each run the same way, a slant back between them)
    for i in 0 .. z:
      let f = i.float / z.float
      if t[1] == 0:
        let y = a[1] + d[1] * f
        pts.add (a[0], y)
        pts.add (b[0], y)
      else:
        let x = a[0] + d[0] * f
        pts.add (x, a[1])
        pts.add (x, b[1])
    for p in dropSame(pts): result.pts.add corner(p)
  of arFree:
    if free.len >= 2: result.pts = free
    else: result.pts = @[corner(a), corner(b)]

# ---- the shape -----------------------------------------------------------------------------------------

proc profileWidths*(p: ArrowProfile; flip = false): seq[WidthPoint] =
  ## The width points a profile gives a line (none: as wide all along).
  var w: seq[(float, float)]
  case p
  of apUniform: return
  of apGrow: w = @[(0.0, 0.08), (1.0, 1.0)]
  of apShrink: w = @[(0.0, 1.0), (1.0, 0.08)]
  of apLens: w = @[(0.0, 0.08), (0.5, 1.0), (1.0, 0.08)]
  of apWaist: w = @[(0.0, 1.0), (0.5, 0.35), (1.0, 1.0)]
  of apBrush: w = @[(0.0, 0.15), (0.3, 1.0), (1.0, 0.55)]
  if flip:
    for i in countdown(w.high, 0): result.add WidthPoint(t: 1 - w[i][0], w: w[i][1])
  else:
    for (t, k) in w: result.add WidthPoint(t: t, w: k)

proc headSize*(spec: ArrowSpec): tuple[endW, endL: float] =
  ## The head's width and length, times the line's width (a shape's `endW`, `endL`).
  let w = max(0.5, spec.width)
  let s = clamp(spec.headScale, 1.0, 1000.0) / 100
  var ew = 4 * s * clamp(spec.headWidth, 1.0, 1000.0) / 100
  var el = 4 * s * clamp(spec.headLength, 1.0, 1000.0) / 100
  if not spec.keepLook:
    ew = ew * 4 / w
    el = el * 4 / w
  if spec.headAngle != 0:
    let half = arctan2(ew / 2, el) + degToRad(clamp(spec.headAngle, -30.0, 30.0))
    ew = 2 * el * tan(clamp(half, degToRad(4.0), degToRad(80.0)))
  (min(ew, 100.0), min(el, 100.0))

proc bezPt(a, b: PathPoint; t: float): Pt =
  let mt = 1 - t
  a.p * (mt * mt * mt) + a.outH * (3 * mt * mt * t) + b.inH * (3 * mt * t * t) + b.p * (t * t * t)

proc cutStart(sp: var SubPath; dist: float) =
  ## (the subpath without its first `dist` pixels, cut on its curve)
  if dist <= 0 or sp.pts.len < 2: return
  var left = dist
  var i = 0
  while i < sp.pts.high:
    let a = sp.pts[i]
    let b = sp.pts[i + 1]
    const n = 32
    var acc = 0.0
    var prev = a.p
    for k in 1 .. n:
      let q = bezPt(a, b, k / n)
      let l = (q - prev).len
      if acc + l >= left:
        let t = (k.float - 1 + (left - acc) / max(1e-12, l)) / n
        # (de Casteljau: the piece split at t, its second half kept)
        let p01 = a.p + (a.outH - a.p) * t
        let p12 = a.outH + (b.inH - a.outH) * t
        let p23 = b.inH + (b.p - b.inH) * t
        let q0 = p01 + (p12 - p01) * t
        let q1 = p12 + (p23 - p12) * t
        let m = q0 + (q1 - q0) * t
        var rest = @[PathPoint(p: m, inH: m, outH: q1)]
        var nb = b
        nb.inH = p23
        rest.add nb
        for j in i + 2 .. sp.pts.high: rest.add sp.pts[j]
        sp.pts = rest
        return
      acc += l
      prev = q
    left -= acc
    inc i
  let last = sp.pts[^1].p
  sp.pts = @[corner(last), corner(last)]

proc reversedSub(sp: SubPath): SubPath =
  result = sp
  result.pts.setLen(0)
  for i in countdown(sp.pts.high, 0):
    let q = sp.pts[i]
    result.pts.add PathPoint(p: q.p, inH: q.outH, outH: q.inH)

proc extendStart(sp: var SubPath; dist: float) =
  ## (the subpath carried on before its first point, the way it goes there)
  if dist <= 0 or sp.pts.len < 2: return
  let a = sp.pts[0]
  var dir = a.outH - a.p
  if dir.len < 1e-9: dir = sp.pts[1].inH - a.p
  if dir.len < 1e-9: dir = sp.pts[1].p - a.p
  let u = unit(dir)
  sp.pts[0].inH = a.p
  sp.pts.insert(corner(a.p - u * dist), 0)

proc arrowShape*(spec: ArrowSpec; a, b: (float, float); color: uint32; free: seq[PathPoint] = @[]): ShapeData =
  ## The arrow from `a` to `b` as a shape: its line stroked in `color`, its heads its ends.
  var sp = arrowRoute(spec, a, b, free)
  let (ew, el) = headSize(spec)
  let w = max(0.5, spec.width)
  let headLen = max(10.0, el * w)
  let atS = spec.atStart and spec.head != leNone
  let atE = spec.atEnd and spec.head != leNone
  # (a gap before what it points at; the head past the end)
  if atE:
    var r = reversedSub(sp)
    if spec.gap > 0: cutStart(r, spec.gap)
    if spec.tipBeyond: extendStart(r, headLen)
    sp = reversedSub(r)
  if atS:
    if spec.gap > 0: cutStart(sp, spec.gap)
    if spec.tipBeyond: extendStart(sp, headLen)
  result.path = Path(name: "Arrow", subs: @[sp])
  result.fill = ShapePaint(kind: spNone, color: color, color2: color, angle: 90, opacity: 100)
  result.stroke = solidPaint(color)
  result.strokeWidth = w
  result.align = saCenter
  result.cap = spec.cap
  result.join = spec.join
  result.dashes = spec.dashes
  result.kind = "Arrow"
  result.startEnd = if atS: spec.head else: leNone
  result.endEnd = if atE: spec.head else: leNone
  result.endW = ew
  result.endL = el
  result.widths = profileWidths(spec.profile, spec.flipProfile)

proc swapEnds*(spec: var ArrowSpec; withProfile = true) =
  ## The heads to the other end (and the profile turned round with them).
  swap(spec.atStart, spec.atEnd)
  if withProfile and spec.profile != apUniform: spec.flipProfile = not spec.flipProfile

# ---- kept with the shape -------------------------------------------------------------------------------

proc toJson*(spec: ArrowSpec): JsonNode =
  ## The spec as JSON (every field by name; `arrowSpecFrom` reads it back).
  result = %*{"route": $spec.route, "width": spec.width, "head": $spec.head, "atStart": spec.atStart,
              "atEnd": spec.atEnd, "keepLook": spec.keepLook, "headScale": spec.headScale,
              "headLength": spec.headLength, "headWidth": spec.headWidth, "headAngle": spec.headAngle,
              "gap": spec.gap, "tipBeyond": spec.tipBeyond, "cap": $spec.cap, "join": $spec.join,
              "dashes": spec.dashes, "profile": $spec.profile, "flipProfile": spec.flipProfile,
              "arcSweep": spec.arcSweep, "arcFlip": spec.arcFlip, "curve": spec.curve, "hill": spec.hill,
              "rings": spec.rings, "ringSize": spec.ringSize, "ringWidth": spec.ringWidth,
              "ringHeight": spec.ringHeight, "ringTilt": spec.ringTilt, "ringReverse": spec.ringReverse,
              "tip": $spec.tip, "tipLength": spec.tipLength, "keepAngle": spec.keepAngle,
              "bendAt": spec.bendAt, "zigs": spec.zigs}

proc arrowSpecFrom*(j: JsonNode): ArrowSpec =
  ## A spec read from JSON (`toJson`): what is missing or out of range its usual value.
  result = defaultArrow()
  if j == nil or j.kind != JObject: return
  template num(field: untyped; key: string; lo, hi: float) =
    let v = j{key}
    if v != nil and v.kind in {JInt, JFloat}:
      let f = v.getFloat
      if f.classify notin {fcNan, fcInf, fcNegInf}: result.field = clamp(f, lo, hi)
  template flag(field: untyped; key: string) =
    let v = j{key}
    if v != nil and v.kind == JBool: result.field = v.getBool
  template pick(field: untyped; key: string; T: typedesc) =
    let s = j{key}.getStr
    for e in T:
      if $e == s: result.field = e
  pick(route, "route", ArrowRoute)
  pick(head, "head", LineEnd)
  pick(cap, "cap", StrokeCap)
  pick(join, "join", StrokeJoin)
  pick(profile, "profile", ArrowProfile)
  pick(tip, "tip", ArrowTip)
  num(width, "width", 0.5, 1000.0)
  num(headScale, "headScale", 1.0, 1000.0)
  num(headLength, "headLength", 1.0, 1000.0)
  num(headWidth, "headWidth", 1.0, 1000.0)
  num(headAngle, "headAngle", -30.0, 30.0)
  num(gap, "gap", 0.0, 10000.0)
  num(arcSweep, "arcSweep", 5.0, 350.0)
  num(curve, "curve", -100.0, 100.0)
  num(ringSize, "ringSize", 1.0, 100.0)
  num(ringWidth, "ringWidth", 0.0, 300.0)
  num(ringHeight, "ringHeight", 0.0, 300.0)
  num(ringTilt, "ringTilt", -180.0, 180.0)
  num(tipLength, "tipLength", 0.0, 10000.0)
  num(bendAt, "bendAt", 0.0, 100.0)
  flag(atStart, "atStart")
  flag(atEnd, "atEnd")
  flag(keepLook, "keepLook")
  flag(tipBeyond, "tipBeyond")
  flag(flipProfile, "flipProfile")
  flag(arcFlip, "arcFlip")
  flag(hill, "hill")
  flag(ringReverse, "ringReverse")
  flag(keepAngle, "keepAngle")
  let r = j{"rings"}
  if r != nil and r.kind == JInt: result.rings = clamp(r.getBiggestInt, 0, 6).int
  let z = j{"zigs"}
  if z != nil and z.kind == JInt: result.zigs = clamp(z.getBiggestInt, 1, 12).int
  let ds = j{"dashes"}
  if ds != nil and ds.kind == JArray:
    for v in ds.getElems:
      if result.dashes.len < 16 and v.kind in {JInt, JFloat}:
        let f = v.getFloat
        if f.classify notin {fcNan, fcInf, fcNegInf}: result.dashes.add clamp(f, 0.0, 1000.0)

const metaTag = "arrow:"

proc isArrowMeta*(meta: string): bool = meta.startsWith(metaTag)
  ## The layer's `meta` is an arrow's (`arrowMeta`).

proc ptsJson(pts: seq[PathPoint]): JsonNode =
  result = newJArray()
  for q in pts:
    result.add %*[q.p[0], q.p[1], q.inH[0], q.inH[1], q.outH[0], q.outH[1]]

proc arrowMeta*(spec: ArrowSpec; a, b: (float, float); free: seq[PathPoint]; made: Path): string =
  ## What to keep in the arrow's layer (its `meta`): the spec, its ends, the line it follows (Any
  ## Line) and where its path's ends were drawn -- so that, moved, turned or scaled, it is found again.
  var j = %*{"spec": spec.toJson, "a": [a[0], a[1]], "b": [b[0], b[1]]}
  if free.len > 0: j["free"] = ptsJson(free)
  if made.subs.len > 0 and made.subs[0].pts.len > 0:
    let s = made.subs[0]
    j["m0"] = %*[s.pts[0].p[0], s.pts[0].p[1]]
    j["m1"] = %*[s.pts[^1].p[0], s.pts[^1].p[1]]
    j["made"] = ptsJson(s.pts)
  metaTag & $j

proc finite(n: JsonNode): bool =
  ## (a number, and a place on a page: ten million pixels each way at most)
  n != nil and n.kind in {JInt, JFloat} and n.getFloat.classify notin {fcNan, fcInf, fcNegInf} and
    abs(n.getFloat) <= 1e7

proc readPts(n: JsonNode): seq[PathPoint] =
  if n == nil or n.kind != JArray: return
  for q in n.getElems:
    if q.kind != JArray or q.len < 6 or result.len >= 100_000: continue
    var v: array[6, float]
    var good = true
    for k in 0 .. 5:
      if not finite(q[k]): good = false
      else: v[k] = q[k].getFloat
    if good: result.add PathPoint(p: (v[0], v[1]), inH: (v[2], v[3]), outH: (v[4], v[5]))

proc arrowFromMeta*(meta: string; now: Path): ArrowMade =
  ## The arrow kept in `meta` (`arrowMeta`), its ends and line carried to where its shape's path
  ## `now` is -- moved, turned or scaled as the path was. Its path changed some other way (a point
  ## moved, an arc added): an Any Line arrow along the path as it is now, so nothing done to it is
  ## lost. `ok` false: not an arrow's.
  if not meta.isArrowMeta: return
  let j = try: parseJson(meta[metaTag.len .. ^1]) except CatchableError: nil
  if j == nil or j.kind != JObject: return
  proc pt(n: JsonNode): (bool, Pt) =
    if n == nil or n.kind != JArray or n.len < 2 or not finite(n[0]) or not finite(n[1]):
      return (false, (0.0, 0.0))
    (true, (n[0].getFloat, n[1].getFloat))
  let (okA, a) = pt(j{"a"})
  let (okB, b) = pt(j{"b"})
  if not okA or not okB: return
  result.ok = true
  result.spec = arrowSpecFrom(j{"spec"})
  result.a = a
  result.b = b
  result.free = readPts(j{"free"})
  # (carried as the path's ends were: the move, turn and scale taking where they were drawn to
  # where they are)
  let (ok0, m0) = pt(j{"m0"})
  let (ok1, m1) = pt(j{"m1"})
  if not ok0 or not ok1 or now.subs.len == 0 or now.subs[0].pts.len == 0: return
  let c0 = now.subs[0].pts[0].p
  let c1 = now.subs[0].pts[^1].p
  let dm = m1 - m0
  let dc = c1 - c0
  var k = 1.0
  var ang = 0.0
  if dm.len > 1e-6 and dc.len > 1e-6:
    k = dc.len / dm.len
    ang = arctan2(dc[1], dc[0]) - arctan2(dm[1], dm[0])
  let ca = cos(ang) * k
  let sa = sin(ang) * k
  proc tf(p: Pt): Pt =
    let q = p - m0
    (c0[0] + q[0] * ca - q[1] * sa, c0[1] + q[0] * sa + q[1] * ca)
  result.a = tf(result.a)
  result.b = tf(result.b)
  for q in result.free.mitems:
    q.p = tf(q.p)
    q.inH = tf(q.inH)
    q.outH = tf(q.outH)
  if abs(k - 1.0) > 1e-6:
    result.spec.width = clamp(result.spec.width * k, 0.5, 1000.0)
    result.spec.gap = result.spec.gap * k
    result.spec.tipLength = result.spec.tipLength * k
  # (the path as drawn, carried the same way: not the path as it is now -- changed by hand)
  let made = readPts(j{"made"})
  if made.len > 0:
    let cur = now.subs[0].pts
    var same = now.subs.len == 1 and cur.len == made.len
    let tol = max(1.0, k)
    if same:
      for i in 0 ..< made.len:
        for (x, y) in [(tf(made[i].p), cur[i].p), (tf(made[i].inH), cur[i].inH), (tf(made[i].outH), cur[i].outH)]:
          if hypot(x[0] - y[0], x[1] - y[1]) > tol: same = false
    if not same:
      result.spec.route = arFree
      result.spec.gap = 0
      result.spec.tipBeyond = false
      result.free = cur
      result.a = cur[0].p
      result.b = cur[^1].p

proc arrowAngle*(a, b: (float, float)): float =
  ## The way the arrow points from `a` to `b`, degrees counterclockwise from the right (0..360).
  result = radToDeg(arctan2(a[1] - b[1], b[0] - a[0]))
  if result < 0: result += 360

proc turnedTo*(a, b: (float, float); deg: float): (float, float) =
  ## Where `b` goes for the arrow to point `deg` degrees (`arrowAngle`), as long as it is.
  let L = hypot(b[0] - a[0], b[1] - a[1])
  let r = degToRad(deg)
  (a[0] + cos(r) * L, a[1] - sin(r) * L)

proc freeLine*(pts: openArray[(float, float)]; spacing = 12.0): seq[PathPoint] =
  ## A line drawn by hand as curves: its points thinned to about `spacing` pixels apart, a smooth
  ## curve through them (for the Any Line route).
  var kept: seq[Pt]
  for p in pts:
    if kept.len == 0 or (p - kept[^1]).len >= spacing: kept.add p
  if pts.len > 0 and kept.len > 0 and (pts[^1] - kept[^1]).len > 1e-6:
    if kept.len >= 2 and (pts[^1] - kept[^1]).len < spacing / 2: kept[^1] = pts[^1]
    else: kept.add pts[^1]
  if kept.len < 2: return
  for i, p in kept:
    let prev = kept[max(0, i - 1)]
    let next = kept[min(kept.high, i + 1)]
    let tg = (next - prev) * (1.0 / 6.0)
    result.add PathPoint(p: p, inH: (if i > 0: p - tg else: p), outH: (if i < kept.high: p + tg else: p))

proc arrowPresets*(): seq[tuple[name: string; spec: ArrowSpec]] =
  ## The arrows the Arrows panel starts with.
  var s = defaultArrow()
  result.add ("Simple", s)
  s = defaultArrow()
  s.width = 10
  s.route = arArc
  s.profile = apGrow
  result.add ("Swept", s)
  s = defaultArrow()
  s.width = 12
  s.route = arLoop
  s.profile = apGrow
  s.headScale = 110
  result.add ("Loop", s)
  s = defaultArrow()
  s.route = arElbow
  s.width = 3
  s.head = leStealth
  result.add ("Connector", s)
  s = defaultArrow()
  s.route = arSmoothStep
  s.width = 3
  s.head = leOpenArrow
  s.cap = lcRound
  s.join = ljRound
  result.add ("Flow", s)
  s = defaultArrow()
  s.atStart = true
  s.width = 3
  result.add ("Both Ways", s)
  s = defaultArrow()
  s.route = arArc
  s.arcSweep = 120
  s.width = 3
  s.dashes = @[4.0, 2.0]
  s.head = leOpenArrow
  result.add ("Dashed Arc", s)
  s = defaultArrow()
  s.route = arFree
  s.width = 8
  s.profile = apBrush
  s.head = leHalfOpenArrow
  s.cap = lcRound
  s.join = ljRound
  result.add ("Hand-Drawn", s)
  s = defaultArrow()
  s.route = arZigzag
  s.width = 4
  s.head = leHollowArrow
  result.add ("Zigzag", s)
  s = defaultArrow()
  s.route = arBent
  s.width = 20
  s.headScale = 70
  s.keepAngle = true
  result.add ("Bold Bend", s)
