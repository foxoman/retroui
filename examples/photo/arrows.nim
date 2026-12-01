# (included by photo.nim) 5.23's Arrow tool and Arrows panel, from retroui/arrowtool: an arrow
# dragged on the canvas -- straight, an arc, a loop, a step, an S, bent, an elbow, a zigzag or any
# line drawn by hand --, its head, size, taper and line set in the panel. The current layer, when
# it is an arrow, takes what the panel changes and is drawn again; its two ends dragged with the
# tool, it goes the new way. Presets: the panel's own, saved, imported and exported.

import retroui/arrowtool

var
  arrowSpec = defaultArrow()     ## what the next arrow is made with (the panel's settings)
  arrowDrag: tuple[on: bool; dw: DocWin; a, b: (float, float); pts: seq[(float, float)]]
    ## the drag that is drawing one
  arrowGrab: tuple[on: bool; dw: DocWin; layer: Layer; atEnd: bool; made: ArrowMade]
    ## one end of the current arrow held
  arrowPresetSel = 0
  myArrows: seq[tuple[name: string; spec: ArrowSpec]]   ## the user's presets
  myArrowsRead = false
  arrowSaveDlg: tuple[open: bool; name: string]
  arrowFiles: tuple[exporting, importing: bool; path: string]
  arrowSwapProfile = true        ## Swap Ends turns the profile round too
  arrowThumbs: Table[(int, int, uint32, int), Bitmap]   ## (the panel's pictures: what, which, ink, size)
  arrowPreviewPic: tuple[key: string; pic: Bitmap]       ## (the panel's arrow as it is set)

let builtinArrows = arrowPresets()

proc arrowsFile(): string = dataDir(AppData) / "Presets" / "Arrows.rarrows"

proc arrowsJson(list: seq[tuple[name: string; spec: ArrowSpec]]): JsonNode =
  result = %*{"kind": "Retro Atelier arrows", "presets": []}
  for (n, s) in list: result["presets"].add %*{"name": n, "spec": s.toJson}

proc arrowsFrom(j: JsonNode): seq[tuple[name: string; spec: ArrowSpec]] =
  ## (the presets of a .rarrows file -- none when it is not one)
  if j == nil or j.kind != JObject: return
  let ps = j{"presets"}
  if ps == nil or ps.kind != JArray: return
  for p in ps.getElems:
    if p.kind != JObject or result.len >= 500: continue
    let n = p{"name"}.getStr.strip
    if n.len == 0: continue
    result.add (n[0 ..< min(n.len, 80)], arrowSpecFrom(p{"spec"}))

proc loadMyArrows() =
  myArrowsRead = true
  try: myArrows = arrowsFrom(parseJson(readFile(arrowsFile())))
  except CatchableError: myArrows = @[]

proc saveMyArrows() =
  try:
    createDir(arrowsFile().parentDir)
    if myArrows.len > 0: writeFile(arrowsFile(), pretty(arrowsJson(myArrows)))
    elif fileExists(arrowsFile()): removeFile(arrowsFile())
  except CatchableError as e: status = e.msg

proc allArrows(): seq[tuple[name: string; spec: ArrowSpec]] =
  if not myArrowsRead: loadMyArrows()
  builtinArrows & myArrows

# ---- the arrow the panel changes -------------------------------------------------------------------

proc arrowLayer(d: Doc): Layer =
  ## (the current layer when it is an arrow the panel can change)
  if d == nil or d.quickMask: return nil
  let L = d.current
  if L != nil and L.isShape and L.meta.isArrowMeta and not L.locked: L else: nil

proc arrowInk(L: Layer): uint32 =
  if L != nil and L.shape.stroke.kind == spColor: L.shape.stroke.color else: lineColor()

proc remade(L: Layer; m: ArrowMade): ShapeData =
  ## (the arrow made again, its paint, its other strokes, its effects kept)
  result = arrowShape(m.spec, m.a, m.b, arrowInk(L), m.free)
  let old = L.shape
  if old.stroke.kind != spNone: result.stroke = old.stroke
  result.fill = old.fill
  result.appearance = old.appearance
  result.effects = old.effects
  result.threeD = old.threeD
  result.brush = old.brush

proc redrawArrow(d: Doc; L: Layer; m: ArrowMade; step = "Arrow") =
  ## The arrow layer drawn again as `m` says (one undo step a drag of a slider).
  let s = remade(L, m)
  d.stepOnce(step, proc () =
    d.setShape(L, s)
    L.meta = arrowMeta(m.spec, m.a, m.b, m.free, s.path))

proc madeOf(L: Layer): ArrowMade =
  ## (the arrow the layer is, with what was changed elsewhere -- its stroke's width, ends, corners
  ## and dashes, its heads in Properties -- taken as it is now)
  if L == nil: return
  result = arrowFromMeta(L.meta, L.shape.path)
  if not result.ok: return
  let s = L.shape
  if s.strokeWidth > 0: result.spec.width = s.strokeWidth
  result.spec.cap = s.cap
  result.spec.join = s.join
  result.spec.dashes = s.dashes
  result.spec.atStart = s.startEnd != leNone
  result.spec.atEnd = s.endEnd != leNone
  if s.endEnd != leNone: result.spec.head = s.endEnd
  elif s.startEnd != leNone: result.spec.head = s.startEnd

# ---- drawing it with the tool ----------------------------------------------------------------------

proc arrowEnd(a: (float, float); x, y: float; shift: bool): (float, float) =
  ## (where the drag ends: Shift, at a multiple of 45 degrees)
  if not shift: return (x, y)
  let ang = round(arctan2(y - a[1], x - a[0]) / (PI / 4)) * (PI / 4)
  let l = hypot(x - a[0], y - a[1])
  (a[0] + cos(ang) * l, a[1] + sin(ang) * l)

proc arrowEndAt(dw: DocWin; L: Layer; m: ArrowMade): int =
  ## (the current arrow's end under the mouse: 0 its start, 1 its end, -1 neither)
  if L == nil or not m.ok: return -1
  result = -1
  var best = dp(9) * dp(9) + 1
  for k, p in [m.a, m.b]:
    let (sx, sy) = dw.view.toScreen(dw.doc, p[0], p[1])
    let e = (sx - ui.mx) * (sx - ui.mx) + (sy - ui.my) * (sy - ui.my)
    if e < best:
      best = e
      result = k

proc arrowEvents(dw: DocWin; ev: PhotoEvent): bool =
  ## The Arrow tool's press, drag and release: an arrow drawn from where the drag begins to where
  ## it ends (Shift: at 45 degrees); a drag of the current arrow's end: it goes the new way.
  let d = dw.doc
  result = true
  if ev.right and not arrowDrag.on and not arrowGrab.on: return false
  if ev.pressed and ev.over:
    let L = arrowLayer(d)
    let m = madeOf(L)
    let k = dw.arrowEndAt(L, m)
    if k >= 0:
      arrowGrab = (true, dw, L, k == 1, m)
      d.beginStep("Arrow")
      d.touchLayers()
      return
    arrowDrag = (true, dw, (ev.x, ev.y), (ev.x, ev.y), @[(ev.x, ev.y)])
    return
  if arrowGrab.on and arrowGrab.dw == dw:
    let L = arrowGrab.layer
    if L == nil or L notin d.layers:
      arrowGrab.on = false
      d.endStep()
      return
    # (let go: the button up, whether or not the view saw it go up -- `released` is not always set)
    let up = ev.released or not ev.down
    if ev.down or up:
      var m = arrowGrab.made
      let (a0, b0) = (m.a, m.b)
      let fixed = if arrowGrab.atEnd: m.a else: m.b
      let p = arrowEnd(fixed, ev.x, ev.y, ev.shift)
      if arrowGrab.atEnd: m.b = p else: m.a = p
      if m.spec.route == arFree and m.free.len >= 2:
        # (a line drawn by hand: turned and stretched about its other end, its shape kept)
        let (ox, oy) = (b0[0] - a0[0], b0[1] - a0[1])
        let (nx, ny) = (m.b[0] - m.a[0], m.b[1] - m.a[1])
        let l2 = ox * ox + oy * oy
        if l2 > 1e-9:
          let ca = (ox * nx + oy * ny) / l2
          let sa = (ox * ny - oy * nx) / l2
          let na = m.a
          template tf(q: untyped): untyped =
            (na[0] + (q[0] - a0[0]) * ca - (q[1] - a0[1]) * sa, na[1] + (q[0] - a0[0]) * sa + (q[1] - a0[1]) * ca)
          for q in m.free.mitems:
            q.p = tf(q.p)
            q.inH = tf(q.inH)
            q.outH = tf(q.outH)
      let s = remade(L, m)
      d.setShape(L, s)
      L.meta = arrowMeta(m.spec, m.a, m.b, (if m.spec.route == arFree: m.free else: @[]), s.path)
    if up:
      arrowGrab.on = false
      d.endStep()
    return
  if not arrowDrag.on or arrowDrag.dw != dw: return false
  if ev.down and not ev.released:
    arrowDrag.b = arrowEnd(arrowDrag.a, ev.x, ev.y, ev.shift)
    if ev.moved: arrowDrag.pts.add (ev.x, ev.y)
    return
  if ev.released or not ev.down:
    arrowDrag.on = false
    arrowDrag.b = arrowEnd(arrowDrag.a, ev.x, ev.y, ev.shift)
    arrowDrag.pts.add (ev.x, ev.y)
    let a = arrowDrag.a
    let b = arrowDrag.b
    let reach = dp(4).float * pxScale.float / max(1e-6, dw.view.scaleOf)
    if hypot(b[0] - a[0], b[1] - a[1]) < reach:
      status = tr("Arrow: drag from where it starts to what it points at")
      return
    let free = if arrowSpec.route == arFree:
                 freeLine(arrowDrag.pts, max(2.0, 12 * pxScale.float / max(1e-6, dw.view.scaleOf)))
               else: @[]
    let s = arrowShape(arrowSpec, a, b, lineColor(), free)
    d.beginStep("Arrow")
    d.touchLayers()
    d.editMask = false
    let L = d.addShapeLayer(s, name = tr("Arrow"))
    L.meta = arrowMeta(arrowSpec, a, b, free, s.path)
    d.endStep()
    status = tr("Arrow drawn: the Arrows panel changes it; drag its ends with the tool to move them")

proc arrowKeys(): bool =
  ## Esc: the arrow being drawn let go.
  if (arrowDrag.on or arrowGrab.on) and keyHit(KeyEsc):
    if arrowGrab.on:
      arrowGrab.on = false
      let d = arrowGrab.dw.doc
      d.endStep()
      runCommand("Undo")
    arrowDrag.on = false
    return true

proc arrowPreview(dw: DocWin; s: ShapeData; c: Color) =
  ## (an arrow drawn over the canvas as it will be: its line as wide as it will be, its heads)
  let d = dw.doc
  let v = dw.view
  let k = v.scaleOf / max(1e-6, pxScale.float)
  let line = trimmedPath(s)
  for poly in line.flatten(16):
    var total = 0.0
    for i in 1 ..< poly.len: total += hypot(poly[i][0] - poly[i - 1][0], poly[i][1] - poly[i - 1][1])
    var at = 0.0
    for i in 1 ..< poly.len:
      let seg = hypot(poly[i][0] - poly[i - 1][0], poly[i][1] - poly[i - 1][1])
      let t = if total > 0: (at + seg / 2) / total else: 0.0
      at += seg
      let w = max(1.0, s.strokeWidth * (if s.widths.len > 0: widthAt(s.widths, t) else: 1.0) * k)
      let (ax, ay) = v.toScreen(d, poly[i - 1][0], poly[i - 1][1])
      let (bx, by) = v.toScreen(d, poly[i][0], poly[i][1])
      thickLine(ax.float, ay.float, bx.float, by.float, w, c)
  for sp in endsPath(s).subs:
    var q: seq[(float, float)]
    for p in sp.pts:
      let (x, y) = v.toScreen(d, p.p[0], p.p[1])
      q.add (x.float, y.float)
    if q.len >= 3: polygon(q, c)

proc arrowOverlay(dw: DocWin; ev: PhotoEvent) =
  ## The arrow being drawn; the current arrow's two ends, to drag.
  let d = dw.doc
  let v = dw.view
  if arrowDrag.on and arrowDrag.dw == dw:
    let a = arrowDrag.a
    let b = arrowDrag.b
    if hypot(b[0] - a[0], b[1] - a[1]) > 0.5:
      let free = if arrowSpec.route == arFree:
                   freeLine(arrowDrag.pts, max(2.0, 12 * pxScale.float / max(1e-6, v.scaleOf)))
                 else: @[]
      let ink = lineColor()
      let c = color(uint8((ink shr 16) and 255), uint8((ink shr 8) and 255), uint8(ink and 255), 170)
      dw.arrowPreview(arrowShape(arrowSpec, a, b, ink, free), c)
      if arrowSpec.route != arFree:
        status = tr("Arrow: ") & $int(round(arrowAngle(a, b))) & "°, " &
                 $int(round(hypot(b[0] - a[0], b[1] - a[1]))) & tr(" px (Shift: at 45°)")
    return
  let L = arrowLayer(d)
  if L == nil: return
  let m = madeOf(L)
  if not m.ok: return
  for p in [m.a, m.b]:
    let (sx, sy) = v.toScreen(d, p[0], p[1])
    disc(sx.float, sy.float, dp(4).float, color(255, 255, 255))
    ring(sx.float, sy.float, dp(4).float, 1.5, color(0, 120, 255))
  if ev.over and dw.arrowEndAt(L, m) >= 0: ui.cursor = curCrosshair

proc arrowHint() =
  ## (the options bar: the way, the head and the width, the panel for the rest)
  var r = ord(arrowSpec.route)
  var names: seq[string]
  for e in ArrowRoute: names.add tr($e)
  label "Way:"
  accessName(tr("The way it goes"))
  if combo(names, r, w = dp(110)): arrowSpec.route = ArrowRoute(r)
  label "Head:"
  var h = arrowSpec.head
  if lineEndCombo(h, false, dp(150)): arrowSpec.head = h
  label "Width:"
  var w = max(1, int(round(arrowSpec.width)))
  accessName(tr("Width"))
  if spin(w, 1, 500, w = dp(60)): arrowSpec.width = w.float
  if button("Arrows Panel...", w = dp(120)): showPanel("arrows")
  label("Drag: an arrow; its ends dragged: it goes the new way", color = ui.theme.gray)

# ---- the panel ---------------------------------------------------------------------------------------

proc pickArrowTool() =
  ## (the Arrow tool picked, in the Shape group)
  for g, grp in toolGroups:
    for k, it in grp.items:
      if it.tool == tVector and it.mode == 76:
        pickTool(g, k)
        return

proc thumbOf(kind, which: int; ink: uint32; w, h: int; spec = ArrowSpec()): Bitmap =
  ## (a route's or a head's picture, `w` x `h` device pixels: kind 0 a route, 1 a head, 2 the
  ## arrow the panel makes now)
  let key = (kind, which, ink, w * 10000 + h)
  if kind != 2 and key in arrowThumbs: return arrowThumbs[key]
  let pk = if kind == 2: $spec.toJson & "/" & $ink & "/" & $w & "x" & $h else: ""
  if kind == 2 and pk == arrowPreviewPic.key: return arrowPreviewPic.pic
  result = newBitmap(w, h)
  var s: ShapeData
  let pad = max(3.0, h.float * 0.18)
  case kind
  of 0:
    var sp = defaultArrow()
    sp.route = ArrowRoute(which)
    sp.width = max(1.0, h.float / 14)
    sp.headScale = 90
    sp.rings = 1
    sp.ringSize = 34
    var free: seq[PathPoint]
    let a = (pad, h.float - pad)
    let b = (w.float - pad, pad)
    if sp.route == arFree:
      var pts: seq[(float, float)]
      for i in 0 .. 40:
        let t = i / 40
        pts.add (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t + h.float * 0.18 * sin(t * 11))
      free = freeLine(pts, 2)
    s = arrowShape(sp, a, b, ink, free)
  of 1:
    var sp = defaultArrow()
    sp.head = LineEnd(which)
    sp.width = max(1.0, h.float / 10)
    sp.headScale = 80
    s = arrowShape(sp, (pad, h.float / 2), (w.float - pad, h.float / 2), ink)
  else:
    # (drawn 300 pixels long, then fitted into the box -- a loop's rings and all)
    var sp = spec
    sp.width = min(sp.width, 24.0)
    var free: seq[PathPoint]
    let a = (0.0, 110.0)
    let b = (300.0, 0.0)
    if sp.route == arFree:
      var pts: seq[(float, float)]
      for i in 0 .. 40:
        let t = i / 40
        pts.add (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t + 22 * sin(t * 9))
      free = freeLine(pts, 6)
    s = arrowShape(sp, a, b, ink, free)
    let (x0, y0, x1, y1) = pathBounds(s.path)
    let reach = shapeReach(s)
    let bw = max(1.0, x1 - x0 + 2 * reach)
    let bh = max(1.0, y1 - y0 + 2 * reach)
    let k = min((w.float - 2 * pad) / bw, (h.float - 2 * pad) / bh)
    let ox = (w.float - bw * k) / 2 - (x0 - reach) * k
    let oy = (h.float - bh * k) / 2 - (y0 - reach) * k
    for sub in s.path.subs.mitems:
      for q in sub.pts.mitems:
        q.p = (q.p[0] * k + ox, q.p[1] * k + oy)
        q.inH = (q.inH[0] * k + ox, q.inH[1] * k + oy)
        q.outH = (q.outH[0] * k + ox, q.outH[1] * k + oy)
    s.strokeWidth = max(0.75, s.strokeWidth * k)
  discard renderShape(s, result.px, w, h)
  if kind != 2: arrowThumbs[key] = result
  else: arrowPreviewPic = (pk, result)

proc pictureGrid(key: string; names: openArray[string]; kind, cw, ch: int; sel: var int): bool =
  ## (choices as pictures in rows as wide as the panel: each a button named for a screen reader,
  ## its picture over it)
  let gap = dp(3)
  let room = available()
  let cols = max(1, (room + gap) div (cw + gap))
  let rows = (names.len + cols - 1) div cols
  let r = place(room, rows * (ch + gap))
  let tc = ui.theme.text
  let ink = argb(255, int(tc.r), int(tc.g), int(tc.b))
  for i, n in names:
    let cr = rect(r.x + (i mod cols) * (cw + gap), r.y + (i div cols) * (ch + gap), cw, ch)
    if buttonAt(key & ":" & $i, cr, tr(n), ButtonPic(), look = blIconOnly, down = i == sel):
      if sel != i:
        sel = i
        result = true
    let bw = (cw - dp(6)) * pxScale
    let bh = (ch - dp(6)) * pxScale
    let first = if kind == 1: 1 else: 0
    if i == sel:
      # (the one picked: framed, as the Shapes panel frames its shape)
      box(inset(cr, 1), ui.theme.text)
      box(inset(cr, 2), ui.theme.text)
    drawBitmap(rect(cr.x + dp(3), cr.y + dp(3), cw - dp(6), ch - dp(6)), thumbOf(kind, i + first, ink, bw, bh))

proc numRow(lab: string; v: var float; lo, hi: int; unit = ""; scale = 1.0): bool =
  ## (a setting as a slider and a number beside it)
  var n = int(round(v * scale))
  row([dp(84), -1, dp(62)]):
    label lab
    accessName(tr(lab.strip(chars = {':'})))
    if slider(n, lo, hi, ticks = 0): result = true
    accessName(tr(lab.strip(chars = {':'})) & (if unit.len > 0: " (" & unit & ")" else: ""))
    if spin(n, lo, hi, w = dp(58)): result = true
  if result: v = n.float / scale

proc quickRow(what: string; values: openArray[int]; v: var float; unit = ""; plus = false): bool =
  ## (a row of buttons that each set `v` to their number)
  var cols: seq[int]
  for _ in values: cols.add -1
  row(cols):
    for x in values:
      let cap = (if plus and x > 0: "+" else: "") & $x
      if toolButton(cap, tr(what) & " " & cap & unit, down = int(round(v)) == x):
        v = x.float
        result = true

proc tipCombo(spec: var ArrowSpec): bool =
  var t = ord(spec.tip)
  var names: seq[string]
  for e in ArrowTip: names.add tr($e)
  label "Points:"
  accessName(tr("Which way the last part points"))
  if segmented(names, t, w = available()):
    spec.tip = ArrowTip(t)
    result = true

proc arrowsBody() =
  ## Window > Arrows: what the Arrow tool draws, or the current arrow changed -- its way, its head,
  ## its size, its line; presets.
  let d = cur()
  let L = arrowLayer(d)
  var m = madeOf(L)
  var spec = if m.ok: m.spec else: arrowSpec
  var changed = false
  # (the presets)
  let all = allArrows()
  var names: seq[string]
  for i, p in all: names.add(if i < builtinArrows.len: tr(p.name) else: p.name)
  row([-1, dp(26), dp(26)]):
    accessName(tr("Arrow presets"))
    var k = clamp(arrowPresetSel, 0, all.high)
    if combo(names, k):
      arrowPresetSel = k
      let keepW = spec.width
      spec = all[k].spec
      if m.ok: spec.width = keepW
      changed = true
    if toolButton("+", "Save these settings as a preset"):
      arrowSaveDlg = (true, tr("My Arrow") & " " & $(myArrows.len + 1))
    let mine = arrowPresetSel >= builtinArrows.len and arrowPresetSel < all.len
    if toolButton("-", "Delete the preset (yours only)", enabled = mine):
      myArrows.delete(arrowPresetSel - builtinArrows.len)
      saveMyArrows()
      arrowPresetSel = 0
  row([-1, -1]):
    if button("Import..."): arrowFiles.importing = true
    if button("Export...", enabled = myArrows.len > 0):
      arrowFiles.exporting = true
      arrowFiles.path = "Arrows.rarrows"
  if not (tool == tVector and vecMode == 76):
    if button("Draw with the Arrow Tool", w = available()): pickArrowTool()
  # (the arrow as it is set)
  block:
    let pr = place(available(), dp(58))
    fill(pr, ui.theme.field)
    box(pr, ui.theme.frame)
    let tc = ui.theme.text
    var ink = argb(255, int(tc.r), int(tc.g), int(tc.b))
    if L != nil and L.shape.stroke.kind == spColor:
      # (the arrow's own color, when it shows on the box: a white arrow drawn in the text's)
      let c = L.shape.stroke.color
      let own = color(uint8((c shr 16) and 255), uint8((c shr 8) and 255), uint8(c and 255))
      if abs(lumaOfColor(own) - lumaOfColor(ui.theme.field)) > 60: ink = c or 0xFF000000'u32
    drawBitmap(inset(pr, 1), thumbOf(2, 0, ink, (pr.w - 2) * pxScale, (pr.h - 2) * pxScale, spec))
    if L != nil: label("The current arrow: what you change here changes it.", color = ui.theme.gray)
    else: label("For the next arrow the Arrow tool draws.", color = ui.theme.gray)
  separator()
  # (the way it goes)
  label "The way it goes:"
  var routeNames: seq[string]
  for e in ArrowRoute: routeNames.add $e
  var r = ord(spec.route)
  if pictureGrid("arrowroute", routeNames, 0, dp(46), dp(28), r):
    spec.route = ArrowRoute(r)
    changed = true
  case spec.route
  of arArc:
    if numRow("How far round:", spec.arcSweep, 5, 350, "°"): changed = true
    if quickRow("How far round:", [45, 90, 135, 180, 270], spec.arcSweep, "°"): changed = true
    if checkbox("Bulge to the other side", spec.arcFlip): changed = true
  of arLoop:
    if numRow("Curve:", spec.curve, -100, 100, "%"): changed = true
    if quickRow("Curve:", [-100, -50, 0, 50, 100], spec.curve, "%", plus = true): changed = true
    row([dp(84), -1]):
      label "Line:"
      var hm = if spec.hill: 1 else: 0
      accessName(tr("The line's bend"))
      if segmented([tr("Arc"), tr("Hill")], hm):
        spec.hill = hm == 1
        changed = true
    var rings = spec.rings.float
    if numRow("Rings:", rings, 0, 6):
      spec.rings = int(rings)
      changed = true
    if numRow("Ring size:", spec.ringSize, 1, 100, "%"): changed = true
    if numRow("Ring width:", spec.ringWidth, 0, 300, "%"): changed = true
    if numRow("Ring height:", spec.ringHeight, 0, 300, "%"): changed = true
    if numRow("Ring lean:", spec.ringTilt, -90, 90, "°"): changed = true
    if checkbox("Rings on the other side", spec.ringReverse): changed = true
  of arStep, arSmoothStep, arSCurve:
    if tipCombo(spec): changed = true
    if numRow("Bend at:", spec.bendAt, 0, 100, "%"): changed = true
  of arBent:
    if tipCombo(spec): changed = true
    if numRow("Last part:", spec.tipLength, 0, 1000, "px"): changed = true
    if checkbox("First part at 45°", spec.keepAngle): changed = true
  of arElbow:
    if tipCombo(spec): changed = true
  of arZigzag:
    if tipCombo(spec): changed = true
    var z = spec.zigs.float
    if numRow("Turns:", z, 1, 12):
      spec.zigs = int(z)
      changed = true
  of arFree:
    paragraph(tr("Drag with the Arrow tool as you would draw: the arrow follows your hand. " &
                 "Or make a path or a line you drew an arrow:"), color = ui.theme.gray)
    if button("Make the Selected Path an Arrow", enabled = d != nil):
      runCommand("Make Path an Arrow")
  of arStraight: discard
  # (where it points: the current arrow turned about its start)
  if m.ok and spec.route != arFree:
    var ang = arrowAngle(m.a, m.b)
    let was = ang
    if numRow("Points at:", ang, 0, 360, "°"): discard
    if quickRow("Points at:", [0, 45, 90, 135, 180, 225, 270, 315], ang, "°"): discard
    if abs(ang - was) > 1e-6:
      m.b = turnedTo(m.a, m.b, ang)
      changed = true
  separator()
  # (the head)
  label "Head:"
  var headNames: seq[string]
  for e in LineEnd:
    if e != leNone: headNames.add $e
  var hk = ord(spec.head) - 1
  if pictureGrid("arrowhead", headNames, 1, dp(46), dp(22), hk):
    spec.head = LineEnd(hk + 1)
    changed = true
  row([-1, -1, dp(30)]):
    if checkbox("At the start", spec.atStart): changed = true
    if checkbox("At the end", spec.atEnd): changed = true
    if toolButton("<>", "Swap the ends (the heads and, if checked, the profile)"):
      spec.swapEnds(arrowSwapProfile)
      changed = true
  checkbox("Swap the profile with the ends", arrowSwapProfile)
  if numRow("Size:", spec.headScale, 10, 400, "%"): changed = true
  if quickRow("Size:", [40, 60, 80, 100, 150, 200], spec.headScale, "%"): changed = true
  if numRow("Length:", spec.headLength, 10, 400, "%"): changed = true
  if numRow("Width:", spec.headWidth, 10, 400, "%"): changed = true
  if numRow("Angle:", spec.headAngle, -30, 30, "°"): changed = true
  if numRow("Gap:", spec.gap, 0, 500, "px"): changed = true
  if checkbox("Grows with the line's width", spec.keepLook): changed = true
  label "Point:"
  var tb = if spec.tipBeyond: 1 else: 0
  accessName(tr("Where the head's point is"))
  if segmented([tr("At the end"), tr("Past the end")], tb, w = available()):
    spec.tipBeyond = tb == 1
    changed = true
  separator()
  # (the line)
  label "Line:"
  if numRow("Width:", spec.width, 1, 400, "px"): changed = true
  row([dp(84), -1, dp(30)]):
    label "Taper:"
    var pk = ord(spec.profile)
    var pn: seq[string]
    for e in ArrowProfile: pn.add tr($e)
    accessName(tr("Width profile"))
    if combo(pn, pk):
      spec.profile = ArrowProfile(pk)
      changed = true
    if toolButton("<>", "The profile the other way round", down = spec.flipProfile,
                  enabled = spec.profile != apUniform):
      spec.flipProfile = not spec.flipProfile
      changed = true
  label "Ends:"
  var ck = ord(spec.cap)
  accessName(tr("The line's ends"))
  if segmented([tr("Butt"), tr("Round"), tr("Square")], ck, w = available()):
    spec.cap = StrokeCap(ck)
    changed = true
  label "Corners:"
  var jk = ord(spec.join)
  accessName(tr("The line's corners"))
  if segmented([tr("Miter"), tr("Round"), tr("Bevel")], jk, w = available()):
    spec.join = StrokeJoin(jk)
    changed = true
  row([dp(84), -1]):
    label "Dashes:"
    var dk = 0
    var dn: seq[string]
    for i, (n, ds) in ArrowDashes:
      dn.add tr(n)
      if ds == spec.dashes: dk = i
    accessName(tr("Dashes"))
    if combo(dn, dk):
      spec.dashes = ArrowDashes[dk][1]
      if dk == 3: spec.cap = lcRound
      changed = true
  separator()
  if button("Reset", w = available()):
    let keep = spec.route
    spec = defaultArrow()
    spec.route = keep
    changed = true
  paragraph(tr("Reset keeps the way it goes; every number goes back to its first value."),
            color = ui.theme.gray)
  if changed:
    if spec.route == arFree and m.ok and m.free.len < 2:
      # (an arrow made Any Line: the line it has now, to change by hand)
      m.free = arrowRoute(m.spec, m.a, m.b).pts
    arrowSpec = spec
    if m.ok and L != nil and d != nil:
      m.spec = spec
      d.redrawArrow(L, m)

proc arrowsMenu() =
  ## The Arrows panel's menu.
  if menuItem("Save Preset..."): arrowSaveDlg = (true, tr("My Arrow") & " " & $(myArrows.len + 1))
  if menuItem("Import Presets..."): arrowFiles.importing = true
  if menuItem("Export Presets...", enabled = myArrows.len > 0):
    arrowFiles.exporting = true
    arrowFiles.path = "Arrows.rarrows"
  menuSeparator()
  if menuItem("Make the Selected Path an Arrow", enabled = cur() != nil): runCommand("Make Path an Arrow")
  if menuItem("Reset Arrow Settings"): arrowSpec = defaultArrow()

proc makePathArrow(d: Doc) =
  ## The current shape layer's line -- or the path picked in Paths -- made an arrow, with the
  ## panel's settings: it follows the line as it is.
  var sp: SubPath
  var L: Layer = nil
  if d.current.isShape and d.current.shape.path.subs.len > 0 and not d.current.locked:
    L = d.current
    for s in L.shape.path.subs:
      if not s.closed and s.pts.len >= 2:
        sp = s
        break
  elif d.curPath >= 0 and d.curPath < d.paths.len:
    for s in d.paths[d.curPath].subs:
      if not s.closed and s.pts.len >= 2:
        sp = s
        break
  if sp.pts.len < 2:
    status = tr("Pick a line (an open path) first: a shape layer, or a path in the Paths panel")
    return
  var spec = arrowSpec
  spec.route = arFree
  let a = sp.pts[0].p
  let b = sp.pts[^1].p
  let ink = if L != nil: arrowInk(L) else: lineColor()
  var s = arrowShape(spec, a, b, ink, sp.pts)
  d.beginStep("Make Path an Arrow")
  d.touchLayers()
  if L != nil:
    let old = L.shape
    if old.stroke.kind != spNone: s.stroke = old.stroke
    if old.strokeWidth > 0 and old.stroke.kind != spNone:
      spec.width = old.strokeWidth
      s = arrowShape(spec, a, b, ink, sp.pts)
      s.stroke = old.stroke
    d.setShape(L, s)
  else:
    d.editMask = false
    L = d.addShapeLayer(s, name = tr("Arrow"))
  L.meta = arrowMeta(spec, a, b, sp.pts, s.path)
  d.endStep()
  arrowSpec.route = arFree
  status = tr("Made an arrow: the Arrows panel changes it")

proc arrowCommand(name: string): bool =
  ## Window > Arrows; Object > Path > Make Path an Arrow.
  result = true
  case name
  of "Arrows": togglePanel("arrows")
  of "Make Path an Arrow":
    let d = cur()
    if d != nil: d.makePathArrow()
  else: result = false

proc arrowDialogs() =
  ## Save Preset's name; Import and Export.
  if arrowSaveDlg.open:
    dialog(arrowSaveDlg.open, "Save Arrow Preset", 320):
      label "&Name:"
      edit(arrowSaveDlg.name)
      row([-1, dp(80), dp(80)]):
        label ""
        if button("OK", isDefault = true, enabled = arrowSaveDlg.name.strip.len > 0):
          if not myArrowsRead: loadMyArrows()
          let d = cur()
          let m = madeOf(arrowLayer(d))
          myArrows.add (arrowSaveDlg.name.strip, if m.ok: m.spec else: arrowSpec)
          saveMyArrows()
          arrowPresetSel = builtinArrows.len + myArrows.high
          arrowSaveDlg.open = false
        if button("Cancel"): arrowSaveDlg.open = false
  if filePicker(arrowFiles.exporting, arrowFiles.path, fmSave, ["*.rarrows"], "Export Arrow Presets"):
    try:
      writeFile(arrowFiles.path, pretty(arrowsJson(myArrows)))
      status = tr("Written: ") & arrowFiles.path
    except CatchableError as e: status = e.msg
  var pick = ""
  if filePicker(arrowFiles.importing, pick, fmOpen, ["*.rarrows"], "Import Arrow Presets"):
    let got = try: arrowsFrom(parseJson(readFile(pick))) except CatchableError: @[]
    if got.len == 0: status = tr("No arrow presets in ") & pick
    else:
      if not myArrowsRead: loadMyArrows()
      myArrows.add got
      saveMyArrows()
      status = tr("Arrow presets added: ") & $got.len
