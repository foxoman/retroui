## Lottie animations (0.97): the JSON files After Effects exports with Bodymovin -- and LottieFiles,
## Figma's plug-ins, Rive's export, a designer's tool -- played in the layout, drawn by the kit's
## own Canvas 2D at the screen's resolution (crisp at any size), each frame from the file's
## keyframes as they are timed and eased.
##
## .. code-block:: nim
##   import retroui, retroui/lottie
##   let wave = readLottie("hello.json")          # nil: not a Lottie file
##   app "Hello", 360, 360:
##     lottie(wave, 320, 320)                     # plays, again and again
##     lottie(wave, 120, 120, loop = false)       # once, then its last frame
##
## What it draws: shape layers (groups, paths, rectangles with round corners, ellipses, fills,
## strokes, linear and radial gradients, each group's transform and opacity), solid layers, null
## layers as parents, precompositions (their own layers, their own time), each layer's
## transform -- anchor, position (one value or x and y apart, along its motion path), scale,
## rotation, opacity --, keyframes linear, held or eased by their curves, in and out points,
## start times and stretch; masks (adding, taking away, intersecting, inverted: as clips, their
## feather and opacity left out), track mattes (alpha and inverted alpha; a luma matte taken by
## its alpha) and trim paths (all the paths together or each apart, with the offset: 0.98).
## What it leaves out: repeaters, text and image layers, effects and expressions -- a file that
## needs them draws what it can.
##
## With less movement asked (the system's or `setSmoothScrolling(false)`), an animation shows one
## still frame (`still`). Frames are asked only while it is on the screen and playing.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[json, math, tables, strutils, monotimes, times, hashes]
import core, gfx, motion, canvas2d
import uirelays/[coords, screen]

type
  Key = object
    t: float
    s, e: seq[float]           # (its value; the old files' end value)
    shape: seq[PathData]       # (a path's: its shapes, start and end)
    ox, oy, ix, iy: float      # (the curve it is eased by: out of it, into the next)
    hold: bool
    to, ti: seq[float]         # (a position's way to the next: its tangents)

  Prop = object
    keys: seq[Key]
    still: seq[float]
    stillShape: PathData

  PathData = object
    v, i, o: seq[array[2, float]]
    closed: bool

  Tr = object
    a, p, s, r, o, px, py: Prop
    split: bool

  ItemKind = enum ikGroup, ikPath, ikRect, ikEllipse, ikFill, ikStroke, ikGFill, ikGStroke, ikTrim, ikOther

  Item {.acyclic.} = ref object      # (trees, made once: ORC never walks them, 0.98)
    kind: ItemKind
    hidden: bool
    items: seq[Item]
    tr: Tr
    hasTr: bool
    shape, p, s, r, c, o, w, g, gs, ge: Prop
    cap, join, rule, stops, gtype: int
    ts, te, toff: Prop           # (a trim path's start, end and offset; `tmode` 2: each path apart)
    tmode: int
    grad: CanvasGradient         # (0.99.22: its gradient as last made, and what made it: one that
    gradKey: Hash                # does not change made once)

  Mask = object
    mode: char                   # (a add, s subtract, i intersect, n none)
    inv: bool
    pt: Prop

  Layer {.acyclic.} = ref object
    ty, ind, parent: int
    ip, op, st, sr: float
    ks: Tr
    shapes: seq[Item]
    comp: seq[Layer]
    solid: Color
    sw, sh: float
    hidden, matte: bool
    tt: int                      # (its track matte: 1 alpha, 2 alpha inverted, 3 luma, 4 luma inverted)
    masks: seq[Mask]

  LottieObj = object
    w*, h*: float              ## its size
    fr*: float                 ## frames a second
    ip*, op*: float            ## its first frame, and the frame after its last
    name*: string
    layers: seq[Layer]
  Lottie* = ref LottieObj
    ## An animation read from a Lottie file (`readLottie`, `loadLottie`).

  Mat = array[6, float]        # (a b c d e f: x' = a x + c y + e, y' = b x + d y + f)

const Ident: Mat = [1.0, 0, 0, 1, 0, 0]

proc mul(m, n: Mat): Mat =
  ## (m after n)
  [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1],
   m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
   m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]]

proc ap(m: Mat; x, y: float): array[2, float] = [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]]

# ---- reading --------------------------------------------------------------------------------------

proc nums(n: JsonNode): seq[float] =
  if n == nil: return
  case n.kind
  of JArray:
    for x in n:
      if x.kind in {JInt, JFloat}: result.add x.getFloat
  of JInt, JFloat: result.add n.getFloat
  else: discard

proc first(n: JsonNode; d: float): float =
  ## (an easing handle: a number, or the first of a list)
  let v = nums(n)
  if v.len > 0: v[0] else: d

proc pathOf(n: JsonNode): PathData =
  if n == nil: return
  var j = n
  if j.kind == JArray and j.len > 0: j = j[0]     # (old files: a list of one)
  if j.kind != JObject: return
  result.closed = j{"c"}.getBool(false)
  for (name, dst) in [("v", addr result.v), ("i", addr result.i), ("o", addr result.o)]:
    let a = j{name}
    if a != nil and a.kind == JArray:
      for p in a:
        let q = nums(p)
        dst[].add [(if q.len > 0: q[0] else: 0.0), (if q.len > 1: q[1] else: 0.0)]
  while result.i.len < result.v.len: result.i.add [0.0, 0.0]
  while result.o.len < result.v.len: result.o.add [0.0, 0.0]

proc propOf(n: JsonNode; shape = false): Prop =
  if n == nil or n.kind != JObject: return
  let k = n{"k"}
  let animated = n{"a"}.getInt(0) == 1 or
                 (k != nil and k.kind == JArray and k.len > 0 and k[0].kind == JObject and k[0].hasKey("t"))
  if not animated:
    if shape: result.stillShape = pathOf(k)
    else: result.still = nums(k)
    return
  for kf in k.getElems:              # (an animated value whose keyframes are not a list: none)
    var key = Key(t: kf{"t"}.getFloat(0), hold: kf{"h"}.getInt(0) == 1,
                  ox: first(kf{"o"}{"x"}, 0), oy: first(kf{"o"}{"y"}, 0),
                  ix: first(kf{"i"}{"x"}, 1), iy: first(kf{"i"}{"y"}, 1),
                  to: nums(kf{"to"}), ti: nums(kf{"ti"}))
    if shape:
      if kf{"s"} != nil: key.shape.add pathOf(kf{"s"})
      if kf{"e"} != nil: key.shape.add pathOf(kf{"e"})
    else:
      key.s = nums(kf{"s"})
      key.e = nums(kf{"e"})
    result.keys.add key

proc trOf(n: JsonNode): Tr =
  if n == nil: return
  result.a = propOf(n{"a"})
  let p = n{"p"}
  if p != nil and p{"s"}.getBool(false):
    result.split = true
    result.px = propOf(p{"x"})
    result.py = propOf(p{"y"})
  else:
    result.p = propOf(p)
  result.s = propOf(n{"s"})
  result.r = propOf(if n.hasKey("r"): n{"r"} else: n{"rz"})
  result.o = propOf(n{"o"})

proc itemsOf(n: JsonNode): seq[Item]

proc itemOf(n: JsonNode): Item =
  result = Item(hidden: n{"hd"}.getBool(false))
  case n{"ty"}.getStr
  of "gr":
    result.kind = ikGroup
    for it in n{"it"}.getElems:
      if it{"ty"}.getStr == "tr":
        result.tr = trOf(it)
        result.hasTr = true
    result.items = itemsOf(n{"it"})
  of "sh":
    result.kind = ikPath
    result.shape = propOf(n{"ks"}, shape = true)
  of "rc":
    result.kind = ikRect
    result.p = propOf(n{"p"}); result.s = propOf(n{"s"}); result.r = propOf(n{"r"})
  of "el":
    result.kind = ikEllipse
    result.p = propOf(n{"p"}); result.s = propOf(n{"s"})
  of "fl", "st", "gf", "gs":
    let t = n{"ty"}.getStr
    result.kind = case t
                  of "fl": ikFill
                  of "st": ikStroke
                  of "gf": ikGFill
                  else: ikGStroke
    result.c = propOf(n{"c"}); result.o = propOf(n{"o"}); result.w = propOf(n{"w"})
    result.cap = n{"lc"}.getInt(2); result.join = n{"lj"}.getInt(2); result.rule = n{"r"}.getInt(1)
    if t in ["gf", "gs"]:
      result.stops = n{"g"}{"p"}.getInt(0)
      result.g = propOf(n{"g"}{"k"})
      result.gs = propOf(n{"s"}); result.ge = propOf(n{"e"})
      result.gtype = n{"t"}.getInt(1)
  of "tm":
    result.kind = ikTrim
    result.ts = propOf(n{"s"}); result.te = propOf(n{"e"}); result.toff = propOf(n{"o"})
    result.tmode = n{"m"}.getInt(1)
  else: result.kind = ikOther

proc itemsOf(n: JsonNode): seq[Item] =
  if n == nil or n.kind != JArray: return
  for it in n:
    if it.kind == JObject and it{"ty"}.getStr != "tr": result.add itemOf(it)

proc colorOf(hex: string): Color =
  var h = hex.strip
  if h.startsWith("#"): h = h[1 .. ^1]
  try:
    let v = parseHexInt(h)
    color(uint8((v shr 16) and 255), uint8((v shr 8) and 255), uint8(v and 255))
  except ValueError: color(0, 0, 0)

proc layersOf(n: JsonNode; assets: Table[string, JsonNode]; depth: int): seq[Layer] =
  if n == nil or n.kind != JArray or depth > 8: return
  for l in n:
    let y = Layer(ty: l{"ty"}.getInt(-1), ind: l{"ind"}.getInt(-1), parent: l{"parent"}.getInt(-1),
                  ip: l{"ip"}.getFloat(0), op: l{"op"}.getFloat(1e9), st: l{"st"}.getFloat(0),
                  sr: l{"sr"}.getFloat(1), ks: trOf(l{"ks"}), hidden: l{"hd"}.getBool(false),
                  matte: l{"td"}.getInt(0) != 0, tt: l{"tt"}.getInt(0))
    if y.sr == 0: y.sr = 1
    for mk in l{"masksProperties"}.getElems:
      let mode = mk{"mode"}.getStr("a")
      y.masks.add Mask(mode: (if mode.len > 0: mode[0] else: 'a'), inv: mk{"inv"}.getBool(false),
                       pt: propOf(mk{"pt"}, shape = true))
    case y.ty
    of 4: y.shapes = itemsOf(l{"shapes"})
    of 1:
      y.solid = colorOf(l{"sc"}.getStr("#000000"))
      y.sw = l{"sw"}.getFloat(0); y.sh = l{"sh"}.getFloat(0)
    of 0:
      let a = assets.getOrDefault(l{"refId"}.getStr)
      if a != nil: y.comp = layersOf(a{"layers"}, assets, depth + 1)
    else: discard
    result.add y

proc loadLottie*(text: string): Lottie =
  ## An animation from a Lottie file's text; nil when it is not one.
  var j: JsonNode
  try: j = parseJson(text)
  except CatchableError: return nil
  if j.kind != JObject or not j.hasKey("layers"): return nil
  result = Lottie(w: j{"w"}.getFloat(100), h: j{"h"}.getFloat(100), fr: j{"fr"}.getFloat(30),
                  ip: j{"ip"}.getFloat(0), op: j{"op"}.getFloat(60), name: j{"nm"}.getStr)
  if result.fr <= 0: result.fr = 30
  var assets: Table[string, JsonNode]
  for a in j{"assets"}.getElems:
    if a{"layers"} != nil: assets[a{"id"}.getStr] = a
  result.layers = layersOf(j{"layers"}, assets, 0)

proc readLottie*(path: string): Lottie =
  ## The animation in the Lottie file at `path`; nil when it cannot be read or is not one.
  try: loadLottie(readFile(path))
  except IOError, OSError: nil

proc durationMs*(a: Lottie): float =
  ## How long it plays once, milliseconds.
  if a == nil: 0.0 else: (a.op - a.ip) * 1000 / a.fr

# ---- a frame's values -----------------------------------------------------------------------------

proc bezierAt(x1, y1, x2, y2, x: float): float =
  ## (the curve from 0, 0 to 1, 1 through its two handles: y where it is at x)
  if x <= 0: return 0
  if x >= 1: return 1
  var lo = 0.0
  var hi = 1.0
  var u = x
  for _ in 0 ..< 24:
    let bx = 3 * (1 - u) * (1 - u) * u * x1 + 3 * (1 - u) * u * u * x2 + u * u * u
    if abs(bx - x) < 1e-5: break
    if bx < x: lo = u else: hi = u
    u = (lo + hi) / 2
  3 * (1 - u) * (1 - u) * u * y1 + 3 * (1 - u) * u * u * y2 + u * u * u

proc segment(p: Prop; t: float): tuple[k: int; f: float] =
  ## (the keyframe `t` is after, and how far it is to the next, eased)
  template ks: untyped = p.keys
  if t <= ks[0].t: return (0, 0.0)
  for k in 0 ..< ks.len - 1:
    if t < ks[k + 1].t:
      if ks[k].hold: return (k, 0.0)
      let span = ks[k + 1].t - ks[k].t
      let x = if span > 0: (t - ks[k].t) / span else: 1.0
      return (k, bezierAt(ks[k].ox, ks[k].oy, ks[k].ix, ks[k].iy, x))
  (ks.len - 1, 0.0)

proc valueAt(p: Prop; t: float; i: int; d: float): float =
  ## (dimension `i` of the property at frame `t`)
  if p.keys.len == 0:
    return if i < p.still.len: p.still[i] else: d
  let (k, f) = segment(p, t)
  template ks: untyped = p.keys
  # (an old file's last key has no value: where the one before it went)
  let v0 = if ks[k].s.len > i: ks[k].s[i]
           elif ks[k].s.len == 0 and k > 0 and ks[k - 1].e.len > i: ks[k - 1].e[i]
           else: d
  if f == 0: return v0
  let v1 = if ks[k].e.len > i: ks[k].e[i]
           elif k + 1 < ks.len and ks[k + 1].s.len > i: ks[k + 1].s[i]
           else: v0
  if ks[k].to.len > i and ks[k].ti.len > i and (ks[k].to[i] != 0 or ks[k].ti[i] != 0):
    # (along the motion path: a curve through its tangents)
    let c1 = v0 + ks[k].to[i]
    let c2 = v1 + ks[k].ti[i]
    let u = 1 - f
    return u * u * u * v0 + 3 * u * u * f * c1 + 3 * u * f * f * c2 + f * f * f * v1
  v0 + (v1 - v0) * f

proc shapeAt(p: Prop; t: float): PathData =
  if p.keys.len == 0: return p.stillShape
  let (k, f) = segment(p, t)
  let a = p.keys[k]
  let s = if a.shape.len > 0: a.shape[0] elif k > 0 and p.keys[k - 1].shape.len > 1: p.keys[k - 1].shape[1]
          else: PathData()
  let e = if a.shape.len > 1: a.shape[1]
          elif k + 1 < p.keys.len and p.keys[k + 1].shape.len > 0: p.keys[k + 1].shape[0]
          else: s
  if f == 0 or e.v.len != s.v.len: return s
  result = PathData(closed: s.closed)
  for j in 0 ..< s.v.len:
    template mixPt(x, y: array[2, float]): array[2, float] = [x[0] + (y[0] - x[0]) * f, x[1] + (y[1] - x[1]) * f]
    result.v.add mixPt(s.v[j], e.v[j])
    result.i.add mixPt(s.i[j], e.i[j])
    result.o.add mixPt(s.o[j], e.o[j])

proc trMat(tr: Tr; t: float): Mat =
  ## (a transform's matrix: to its position, turned, scaled, from its anchor)
  let ax = valueAt(tr.a, t, 0, 0)
  let ay = valueAt(tr.a, t, 1, 0)
  let px = if tr.split: valueAt(tr.px, t, 0, 0) else: valueAt(tr.p, t, 0, 0)
  let py = if tr.split: valueAt(tr.py, t, 0, 0) else: valueAt(tr.p, t, 1, 0)
  let sx = valueAt(tr.s, t, 0, 100) / 100
  let sy = valueAt(tr.s, t, 1, 100) / 100
  let r = valueAt(tr.r, t, 0, 0) * PI / 180
  let c = cos(r)
  let s = sin(r)
  # T(p) R(r) S(s) T(-a)
  [c * sx, s * sx, -s * sy, c * sy, px - (c * sx * ax - s * sy * ay), py - (s * sx * ax + c * sy * ay)]

proc opacityAt(tr: Tr; t: float): float = clamp(valueAt(tr.o, t, 0, 100) / 100, 0, 1)

# ---- drawing ---------------------------------------------------------------------------------------

proc colorAt(p: Prop; t, alpha: float): Color =
  var c: array[4, float]
  for i in 0 .. 3: c[i] = valueAt(p, t, i, 1)
  let k = if c[0] > 1 or c[1] > 1 or c[2] > 1: 1.0 else: 255.0   # (old files: 0..255)
  color(uint8(clamp(c[0] * k, 0, 255)), uint8(clamp(c[1] * k, 0, 255)), uint8(clamp(c[2] * k, 0, 255)),
        uint8(clamp(alpha * 255, 0, 255)))

type Flat = ref object
  ## (paths flattened to lines -- for a trim path, which cuts them by their length)
  polys: seq[seq[array[2, float]]]
  closed: seq[bool]

proc moveTo(f: Flat; x, y: float) =
  f.polys.add @[[x, y]]
  f.closed.add false
proc lineTo(f: Flat; x, y: float) =
  if f.polys.len == 0: f.moveTo(x, y) else: f.polys[^1].add [x, y]
proc bezierCurveTo(f: Flat; ax, ay, bx, by, x, y: float) =
  if f.polys.len == 0: f.moveTo(ax, ay)
  let p = f.polys[^1][^1]
  const N = 16
  for k in 1 .. N:
    let u = k / N
    let v = 1 - u
    f.polys[^1].add [v * v * v * p[0] + 3 * v * v * u * ax + 3 * v * u * u * bx + u * u * u * x,
                     v * v * v * p[1] + 3 * v * v * u * ay + 3 * v * u * u * by + u * u * u * y]
proc closePath(f: Flat) =
  if f.closed.len > 0: f.closed[^1] = true

proc addShape[S](ctx: S; s: PathData; m: Mat) =
  ## (one path, its curves, by `m`)
  if s.v.len == 0: return
  let p0 = ap(m, s.v[0][0], s.v[0][1])
  ctx.moveTo(p0[0], p0[1])
  let n = s.v.len
  for j in 0 ..< (if s.closed: n else: n - 1):
    let a = s.v[j]
    let b = s.v[(j + 1) mod n]
    let c1 = ap(m, a[0] + s.o[j][0], a[1] + s.o[j][1])
    let c2 = ap(m, b[0] + s.i[(j + 1) mod n][0], b[1] + s.i[(j + 1) mod n][1])
    let e = ap(m, b[0], b[1])
    ctx.bezierCurveTo(c1[0], c1[1], c2[0], c2[1], e[0], e[1])
  if s.closed: ctx.closePath()

proc addGeometry[S](ctx: S; items: openArray[Item]; t: float; m: Mat) =
  ## (the paths of `items` -- and of the groups among them, by their transforms -- added to the
  ## canvas's path, in the canvas's own pixels)
  for it in items:
    if it.hidden: continue
    case it.kind
    of ikGroup:
      addGeometry(ctx, it.items, t, if it.hasTr: mul(m, trMat(it.tr, t)) else: m)
    of ikPath:
      addShape(ctx, shapeAt(it.shape, t), m)
    of ikRect, ikEllipse:
      let cx = valueAt(it.p, t, 0, 0)
      let cy = valueAt(it.p, t, 1, 0)
      let w = valueAt(it.s, t, 0, 0) / 2
      let h = valueAt(it.s, t, 1, 0) / 2
      let k = 0.5522847498
      if it.kind == ikEllipse:
        let pts = [ap(m, cx + w, cy), ap(m, cx + w, cy + h * k), ap(m, cx + w * k, cy + h), ap(m, cx, cy + h),
                   ap(m, cx - w * k, cy + h), ap(m, cx - w, cy + h * k), ap(m, cx - w, cy),
                   ap(m, cx - w, cy - h * k), ap(m, cx - w * k, cy - h), ap(m, cx, cy - h),
                   ap(m, cx + w * k, cy - h), ap(m, cx + w, cy - h * k)]
        ctx.moveTo(pts[0][0], pts[0][1])
        for q in 0 ..< 4:
          let a = pts[q * 3 + 1]
          let b = pts[q * 3 + 2]
          let e = pts[(q * 3 + 3) mod 12]
          ctx.bezierCurveTo(a[0], a[1], b[0], b[1], e[0], e[1])
        ctx.closePath()
      else:
        let r = min(valueAt(it.r, t, 0, 0), min(w, h))
        if r <= 0:
          let a = ap(m, cx - w, cy - h)
          let b = ap(m, cx + w, cy - h)
          let c = ap(m, cx + w, cy + h)
          let d = ap(m, cx - w, cy + h)
          ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1]); ctx.lineTo(c[0], c[1]); ctx.lineTo(d[0], d[1])
          ctx.closePath()
        else:
          # (the corners as quarter curves, clockwise from the top left's end)
          let q = r * (1 - k)
          template P(x, y: float): array[2, float] = ap(m, x, y)
          let x0 = cx - w
          let x1 = cx + w
          let y0 = cy - h
          let y1 = cy + h
          let s0 = P(x0 + r, y0)
          ctx.moveTo(s0[0], s0[1])
          for (lx, ly, c1x, c1y, c2x, c2y, ex, ey) in [
              (x1 - r, y0, x1 - q, y0, x1, y0 + q, x1, y0 + r),
              (x1, y1 - r, x1, y1 - q, x1 - q, y1, x1 - r, y1),
              (x0 + r, y1, x0 + q, y1, x0, y1 - q, x0, y1 - r),
              (x0, y0 + r, x0, y0 + q, x0 + q, y0, x0 + r, y0)]:
            let l = P(lx, ly)
            let c1 = P(c1x, c1y)
            let c2 = P(c2x, c2y)
            let e = P(ex, ey)
            ctx.lineTo(l[0], l[1])
            ctx.bezierCurveTo(c1[0], c1[1], c2[0], c2[1], e[0], e[1])
          ctx.closePath()
    else: discard

proc addTrimmed(ctx: Canvas2D; items: openArray[Item]; tm: Item; t: float; m: Mat) =
  ## (the paths of `items` cut by the trim path `tm`: from its start to its end, of their length
  ## together -- or of each apart --, turned by its offset)
  let f = Flat()
  addGeometry(f, items, t, m)
  var a = clamp(valueAt(tm.ts, t, 0, 0) / 100, 0, 1)
  var b = clamp(valueAt(tm.te, t, 0, 100) / 100, 0, 1)
  if a > b: swap(a, b)
  if b - a <= 1e-9: return
  let off = valueAt(tm.toff, t, 0, 0) / 360
  var spans: seq[(float, float)]
  if b - a >= 1 - 1e-9: spans.add (0.0, 1.0)
  else:
    let s0 = (a + off) - floor(a + off)
    let s1 = s0 + (b - a)
    if s1 <= 1: spans.add (s0, s1)
    else:
      spans.add (s0, 1.0)
      spans.add (0.0, s1 - 1)
  # each path's points, closed ones back to their start
  var paths: seq[seq[array[2, float]]]
  for i, p in f.polys:
    var q = p
    if f.closed[i] and q.len > 1: q.add q[0]
    if q.len > 1: paths.add q
  proc lenOf(q: seq[array[2, float]]): float =
    for k in 1 ..< q.len: result += hypot(q[k][0] - q[k - 1][0], q[k][1] - q[k - 1][1])
  proc emit(ctx: Canvas2D; q: seq[array[2, float]]; d0, d1: float) =
    ## (the part of `q` from `d0` to `d1` along it)
    var d = 0.0
    var drawing = false
    for k in 1 ..< q.len:
      let seg = hypot(q[k][0] - q[k - 1][0], q[k][1] - q[k - 1][1])
      if seg <= 0: continue
      let e0 = max(d0, d)
      let e1 = min(d1, d + seg)
      if e1 > e0:
        let u0 = (e0 - d) / seg
        let u1 = (e1 - d) / seg
        if not drawing:
          ctx.moveTo(q[k - 1][0] + (q[k][0] - q[k - 1][0]) * u0, q[k - 1][1] + (q[k][1] - q[k - 1][1]) * u0)
          drawing = true
        ctx.lineTo(q[k - 1][0] + (q[k][0] - q[k - 1][0]) * u1, q[k - 1][1] + (q[k][1] - q[k - 1][1]) * u1)
      d += seg
      if d >= d1: break
  if tm.tmode == 2:
    for q in paths:
      let L = lenOf(q)
      for (s0, s1) in spans: emit(ctx, q, s0 * L, s1 * L)
  else:
    var total = 0.0
    for q in paths: total += lenOf(q)
    var at = 0.0
    for q in paths:
      let L = lenOf(q)
      for (s0, s1) in spans:
        let d0 = s0 * total - at
        let d1 = s1 * total - at
        if d1 > 0 and d0 < L: emit(ctx, q, max(0.0, d0), min(L, d1))
      at += L

var gradVals {.threadvar.}: seq[float]

proc gradientOf(ctx: Canvas2D; it: Item; t: float; m: Mat; alpha: float): CanvasGradient =
  let s = ap(m, valueAt(it.gs, t, 0, 0), valueAt(it.gs, t, 1, 0))
  let e = ap(m, valueAt(it.ge, t, 0, 0), valueAt(it.ge, t, 1, 0))
  let n = max(1, it.stops)
  template vals: untyped = gradVals
  let count = if it.g.keys.len == 0: it.g.still.len else: max(it.g.keys[0].s.len, n * 4)
  vals.setLen(count)
  for i in 0 ..< count: vals[i] = valueAt(it.g, t, i, 0)
  var key = hash(it.gtype) !& hash(s[0]) !& hash(s[1]) !& hash(e[0]) !& hash(e[1]) !& hash(alpha)
  for v in vals: key = key !& hash(v)
  key = !$key
  if it.grad != nil and it.gradKey == key: return it.grad
  result = if it.gtype == 2: ctx.createRadialGradient(s[0], s[1], 0, s[0], s[1], hypot(e[0] - s[0], e[1] - s[1]))
           else: ctx.createLinearGradient(s[0], s[1], e[0], e[1])
  let k = block:
    var big = false
    for i in 0 ..< min(vals.len, n * 4):
      if i mod 4 != 0 and vals[i] > 1: big = true
    if big: 1.0 else: 255.0
  for i in 0 ..< n:
    if i * 4 + 3 >= vals.len: break
    var a = alpha
    if vals.len >= n * 4 + n * 2: a *= vals[n * 4 + i * 2 + 1]     # (its stops' alphas, after the colors)
    result.addColorStop(clamp(vals[i * 4], 0, 1),
                        color(uint8(clamp(vals[i * 4 + 1] * k, 0, 255)), uint8(clamp(vals[i * 4 + 2] * k, 0, 255)),
                              uint8(clamp(vals[i * 4 + 3] * k, 0, 255)), uint8(clamp(a * 255, 0, 255))))
  it.grad = result
  it.gradKey = key

proc drawItems(ctx: Canvas2D; items: seq[Item]; t: float; m: Mat; alpha: float) =
  ## (a group's items, the last first -- under the ones before it --: each group drawn as it
  ## comes, each fill or stroke painting the paths before it)
  for idx in countdown(items.high, 0):
    let it {.cursor.} = items[idx]          # (no count kept: the tree stays as it is, 0.98)
    if it.hidden: continue
    case it.kind
    of ikGroup:
      let gm = if it.hasTr: mul(m, trMat(it.tr, t)) else: m
      let ga = if it.hasTr: alpha * opacityAt(it.tr, t) else: alpha
      if ga > 0: drawItems(ctx, it.items, t, gm, ga)
    of ikFill, ikStroke, ikGFill, ikGStroke:
      let a = alpha * clamp(valueAt(it.o, t, 0, 100) / 100, 0, 1)
      if a <= 0: continue
      ctx.beginPath()
      var trim = -1                          # (a trim path among those before it: the last)
      for k in countdown(idx - 1, 0):
        if items[k].kind == ikTrim and not items[k].hidden:
          trim = k
          break
      if trim < 0: addGeometry(ctx, items.toOpenArray(0, idx - 1), t, m)
      else: addTrimmed(ctx, items.toOpenArray(0, idx - 1), items[trim], t, m)
      case it.kind
      of ikFill:
        ctx.fillStyle = colorAt(it.c, t, a)
        ctx.fill(if it.rule == 2: frEvenOdd else: frNonZero)
      of ikGFill:
        ctx.fillStyle = gradientOf(ctx, it, t, m, a)
        ctx.fill(if it.rule == 2: frEvenOdd else: frNonZero)
      else:
        if it.kind == ikStroke: ctx.strokeStyle = colorAt(it.c, t, a)
        else: ctx.strokeStyle = gradientOf(ctx, it, t, m, a)
        ctx.lineWidth = valueAt(it.w, t, 0, 1) * sqrt(abs(m[0] * m[3] - m[1] * m[2]))
        ctx.lineCap = case it.cap
                      of 1: lcButt
                      of 3: lcSquare
                      else: lcRound
        ctx.lineJoin = case it.join
                       of 1: ljMiter
                       of 3: ljBevel
                       else: ljRound
        ctx.stroke()
    else: discard

proc worldOf(layers: seq[Layer]; l: Layer; frame: float; depth = 0): Mat =
  ## (a layer's transform after its parents')
  result = trMat(l.ks, (frame - l.st) / l.sr)
  if l.parent >= 0 and depth < 16:
    for p in layers:
      if p.ind == l.parent and p != l:
        return mul(worldOf(layers, p, frame, depth + 1), result)

proc drawLayers(ctx: Canvas2D; layers: seq[Layer]; frame: float; base: Mat; alpha: float; depth = 0)

proc applyMasks(ctx: Canvas2D; l: Layer; t: float; m: Mat) =
  ## (a layer's masks as clips: those that add, together; those that take away or are turned
  ## inside out, each the rest of the canvas; those that intersect, each its own)
  var adds = false
  for mk in l.masks:
    if mk.mode == 'a' and not mk.inv: adds = true
  if adds:
    ctx.beginPath()
    for mk in l.masks:
      if mk.mode == 'a' and not mk.inv: addShape(ctx, shapeAt(mk.pt, t), m)
    ctx.clip()
  for mk in l.masks:
    if mk.mode == 's' or (mk.mode == 'a' and mk.inv) or (mk.mode == 'i' and mk.inv):
      ctx.beginPath()
      ctx.rect(-1e6, -1e6, 2e6, 2e6)
      addShape(ctx, shapeAt(mk.pt, t), m)
      ctx.clip(frEvenOdd)
    elif mk.mode == 'i':
      ctx.beginPath()
      addShape(ctx, shapeAt(mk.pt, t), m)
      ctx.clip()

proc drawOne(ctx: Canvas2D; layers: seq[Layer]; i: int; frame: float; base: Mat; alpha: float;
             depth: int; asMatte = false) =
  ## (layer `i` of `layers`; `asMatte`: the one used as a matte, else never drawn)
  let l {.cursor.} = layers[i]
  if l.hidden or (l.matte and not asMatte) or l.ty == 3 or frame < l.ip or frame >= l.op: return
  let t = (frame - l.st) / l.sr
  let a = alpha * opacityAt(l.ks, t)
  if a <= 0: return
  let m = mul(base, worldOf(layers, l, frame))
  let masked = l.masks.len > 0
  if masked:
    ctx.save()
    applyMasks(ctx, l, t, m)
  case l.ty
  of 4: drawItems(ctx, l.shapes, t, m, a)
  of 1:
    ctx.beginPath()
    let p = [ap(m, 0, 0), ap(m, l.sw, 0), ap(m, l.sw, l.sh), ap(m, 0, l.sh)]
    ctx.moveTo(p[0][0], p[0][1])
    for q in 1 .. 3: ctx.lineTo(p[q][0], p[q][1])
    ctx.closePath()
    var c = l.solid
    c.a = uint8(clamp(a * 255, 0, 255))
    ctx.fillStyle = c
    ctx.fill()
  of 0:
    if depth < 8: drawLayers(ctx, l.comp, t, m, a, depth + 1)
  else: discard
  if masked: ctx.restore()

proc drawLayers(ctx: Canvas2D; layers: seq[Layer]; frame: float; base: Mat; alpha: float; depth = 0) =
  for i in countdown(layers.high, 0):
    let l {.cursor.} = layers[i]
    if l.tt > 0 and i > 0 and layers[i - 1].matte and not l.hidden and frame >= l.ip and frame < l.op:
      # (a track matte: the layer drawn on a canvas of its own, kept where the layer above it --
      # its matte -- is (or is not, inverted), then put on this one; a luma matte is taken by
      # its alpha)
      let content = newCanvas2D(int(ceil(ctx.width)), int(ceil(ctx.height)), ctx.pixelRatio)
      drawOne(content, layers, i, frame, base, alpha, depth)
      let mc = newCanvas2D(int(ceil(ctx.width)), int(ceil(ctx.height)), ctx.pixelRatio)
      drawOne(mc, layers, i - 1, frame, base, 1.0, depth, asMatte = true)
      content.globalCompositeOperation = if l.tt in {2, 4}: coDestinationOut else: coDestinationIn
      content.drawImage(mc.toBitmap, 0, 0, content.width, content.height)
      ctx.save()
      ctx.resetTransform()
      ctx.drawImage(content.toBitmap, 0, 0, content.width, content.height)
      ctx.restore()
    else:
      drawOne(ctx, layers, i, frame, base, alpha, depth)

proc drawLottie*(ctx: Canvas2D; a: Lottie; frame: float; x = 0.0; y = 0.0; w = -1.0; h = -1.0) =
  ## Frame `frame` of `a` (its own frame numbers: `ip` ..< `op`) drawn on a canvas, `w` x `h`
  ## at `x`, `y` (its own size where they are -1), as big as fits, in the middle.
  if a == nil or a.w <= 0 or a.h <= 0: return
  let dw = if w < 0: a.w else: w
  let dh = if h < 0: a.h else: h
  let k = min(dw / a.w, dh / a.h)
  let base: Mat = [k, 0, 0, k, x + (dw - a.w * k) / 2, y + (dh - a.h * k) / 2]
  ctx.save()
  ctx.resetTransform()
  drawLayers(ctx, a.layers, frame, base, 1.0)
  ctx.restore()

# ---- playing in the layout ------------------------------------------------------------------------

var started: Table[Id, MonoTime]

proc lottieFrameAt*(id: Id; a: Lottie; playing = true; loop = true; speed = 1.0; still = -1.0): float =
  ## The frame `lottie` shows now, for an animation of your own id (`idOf`).
  if a == nil: return 0
  let len = max(1.0, a.op - a.ip)
  if reducedMotion() or not playing:
    started.del id
    return if still >= 0: still elif loop: a.ip else: a.op - 1
  let now = getMonoTime()
  let t0 = started.mgetOrPut(id, now)
  let f = (now - t0).inMicroseconds.float / 1e6 * a.fr * speed
  if loop: a.ip + (f mod len) else: a.ip + min(f, len - 1)

proc lottieAt*(id: Id; a: Lottie; w, h: int; playing = true; loop = true; speed = 1.0;
               still = -1.0): Rect {.discardable.} =
  ## `lottie` for an animation of your own id.
  let ww = if w > 0: w elif a != nil: int(a.w) else: 100
  let hh = if h > 0: h elif a != nil: int(a.h) else: 100
  let frame = lottieFrameAt(id, a, playing, loop, speed, still)
  let ctx = beginCanvas2D(ww, hh, key = keptText(int(id), "lottie" & $id), captureDrag = false)
  drawLottie(ctx, a, frame, 0, 0, float(ww), float(hh))
  endCanvas2D(ctx)
  result = ui.lastRect
  if a != nil and playing and not reducedMotion() and (loop or frame < a.op - 1):
    wakeInShown(result, max(8, int(1000 / (a.fr * max(0.1, speed)))), "a Lottie animation")

template lottie*(a: Lottie; w = 0; h = 0; playing = true; loop = true; speed = 1.0; still = -1.0;
                 key = ""): Rect =
  ## Animation `a` in the layout, `w` x `h` logical pixels (0: its own size), as big as fits in
  ## them: playing from the first frame it is shown -- again and again while `loop`, else once
  ## to its last frame --, `speed` times as fast; not `playing`, or with less movement asked,
  ## frame `still` (-1: its first, or its last when it does not loop). Returns where it is.
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  lottieAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, a, w, h, playing, loop, speed, still)
