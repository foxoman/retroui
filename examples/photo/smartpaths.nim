# (included by photo.nim) 5.22's path tools, from retroui/vectorplus: the Trim, Extend, Tangent Arc
# and Circle by 3 Points tools; Object > Smart Paths -- shapes slid until they touch, a shape filled
# with circles or with copies of another, a shape's colors adjusted as a photo's, a picture made a
# vector halftone, a live texture on a fill. (The Delete Anchor Point tool keeps the curve: Alt
# takes the point plainly.)

var
  arcFrom: tuple[on: bool; layer: Layer; sub: int; atEnd: bool] = (false, nil, -1, true)
  circlePts: seq[(float, float)]          ## the Circle by 3 Points tool's clicks
  packDlg: tuple[open, copies: bool; minR, maxR, gap, seed: int; turn: bool] =
    (false, false, 4, 40, 2, 1, true)
  htDlg: tuple[open: bool; cell, angle, shape, size: int; invert, composite: bool] =
    (false, 10, 45, 0, 100, false, false)
  vcDlg: tuple[open: bool; hue, sat, light, bright, contrast, warmth: int; invert, gray: bool;
               was: seq[(Layer, ShapeData)]; key: string] = (false, 0, 0, 0, 0, 0, 0, false, false, @[], "")
  texDlg: tuple[open: bool; kind, size, opacity, seed: int] = (false, 0, 256, 60, 1)

proc otherShapePaths(d: Doc; but: Layer): seq[Path] =
  ## (the outlines of the other shape layers shown, and the document's paths)
  for L in d.layers:
    if L != but and L.isShape and L.visible: result.add L.shape.path
  for p in d.paths: result.add p

proc nearestOpenEnd(p: Path; x, y, reach: float): tuple[sub: int; atEnd: bool] =
  result = (-1, true)
  var best = reach
  for e in openEnds(p):
    let dd = hypot(e.pt[0] - x, e.pt[1] - y)
    if dd < best:
      best = dd
      result = (e.sub, e.atEnd)

proc smartPathEvents(dw: DocWin; ev: PhotoEvent): bool =
  ## The press and release of the Trim, Extend, Tangent Arc and Circle by 3 Points tools.
  let d = dw.doc
  let r = dw.pickRadius
  result = true
  case vecMode
  of 72:
    # Trim: the piece of an outline between the paths that cross it, clicked, cut away
    if not ev.pressed or not ev.over: return
    let L = d.vecShapeAt(ev.x, ev.y, r)
    if L == nil:
      status = tr("Trim: click the piece of an outline to cut away")
      return
    let at = L.shape.path.nearestPlace(ev.x, ev.y, r.float * 2)
    if at.sub < 0:
      status = tr("Trim: click on the outline itself")
      return
    let res = trimBetween(L.shape.path, at.sub, ev.x, ev.y, d.otherShapePaths(L))
    d.beginStep("Trim")
    d.touchLayers()
    var s = L.shape
    s.path = res
    d.setShape(L, s)
    d.endStep()
  of 73:
    # Extend: an open end clicked carried on to the path it meets
    if not ev.pressed or not ev.over: return
    var best: tuple[L: Layer; sub: int; atEnd: bool] = (nil, -1, true)
    for L in d.layers:
      if not L.isShape or not L.visible: continue
      let e = nearestOpenEnd(L.shape.path, ev.x, ev.y, r.float * 3)
      if e.sub >= 0:
        best = (L, e.sub, e.atEnd)
    if best.L == nil:
      status = tr("Extend: click near the open end of a line")
      return
    let res = extendToMeet(best.L.shape.path, best.sub, best.atEnd, d.otherShapePaths(best.L))
    if res.subs[best.sub].pts.len == best.L.shape.path.subs[best.sub].pts.len:
      status = tr("Extend: nothing to meet that way")
      return
    d.beginStep("Extend")
    d.touchLayers()
    var s = best.L.shape
    s.path = res
    d.setShape(best.L, s)
    d.endStep()
  of 74:
    # Tangent Arc: from an open end, an arc on the way it goes to where the mouse comes up
    if ev.pressed and ev.over:
      arcFrom.on = false
      for L in d.layers:
        if not L.isShape or not L.visible: continue
        let e = nearestOpenEnd(L.shape.path, ev.x, ev.y, r.float * 3)
        if e.sub >= 0: arcFrom = (true, L, e.sub, e.atEnd)
      if not arcFrom.on: status = tr("Tangent Arc: press on the open end of a line, drag to where the arc ends")
    elif ev.released and arcFrom.on:
      arcFrom.on = false
      let L = arcFrom.layer
      if L == nil or L notin d.layers or arcFrom.sub >= L.shape.path.subs.len: return
      d.beginStep("Tangent Arc")
      d.touchLayers()
      var s = L.shape
      s.path = tangentArcTo(s.path, arcFrom.sub, ev.x, ev.y, arcFrom.atEnd)
      d.setShape(L, s)
      d.endStep()
  of 75:
    # Circle by 3 Points: three clicks, the circle through them a shape layer
    if not ev.pressed or not ev.over: return
    circlePts.add (ev.x, ev.y)
    if circlePts.len < 3:
      status = tr("Circle by 3 Points: ") & $circlePts.len & tr(" of 3")
      return
    let sp = circleThrough(circlePts[0], circlePts[1], circlePts[2])
    circlePts.setLen(0)
    if sp.pts.len == 0:
      status = tr("The three points are on one line: no circle goes through them")
      return
    d.beginStep("Circle by 3 Points")
    d.touchLayers()
    discard d.addShapeLayer(ShapeData(path: Path(subs: @[sp]), fill: solidPaint(fg), kind: "Ellipse"),
                            tr("Circle"))
    d.endStep()
  else: result = false

proc smartPathHint() =
  ## (the options bar's line for these tools)
  case vecMode
  of 72: label("Click the piece of an outline between the paths crossing it: it is cut away", color = ui.theme.gray)
  of 73: label("Click near the open end of a line: it goes on until it meets a path", color = ui.theme.gray)
  of 74: label("Press on the open end of a line and drag: an arc on from it, the way it goes", color = ui.theme.gray)
  of 75: label("Click three points: the circle through them", color = ui.theme.gray)
  else: discard

# ---- Object > Smart Paths ------------------------------------------------------------------------------

proc vectorPlusMenu(modern: bool) =
  let d = cur()
  let some = d != nil
  let shp = some and d.current.isShape
  let pic = some and not d.current.isShape and not d.current.group
  let notBack = some and not d.current.background
  template it(label, cmd: string; on: bool) =
    if modern: ci(label, cmd, enabled = on) else: item(label, enabled = on)
  template body() =
    it("Slide &Left Until Touching", "Slide Left Until Touching", shp)
    it("Slide &Right Until Touching", "Slide Right Until Touching", shp)
    it("Slide &Up Until Touching", "Slide Up Until Touching", shp)
    it("Slide &Down Until Touching", "Slide Down Until Touching", shp)
    if modern: sep() else: menuSeparator()
    it("Fill with &Circles...", "Fill with Circles...", shp)
    it("Fill with C&opies...", "Fill with Copies...", shp and d.pickedLayers.len >= 2)
    it("&Vector Halftone...", "Vector Halftone...", pic)
    if modern: sep() else: menuSeparator()
    it("Adjust Shape C&olors...", "Adjust Shape Colors...", some and (shp or d.pickedLayers.len > 1))
    it("Live &Texture...", "Live Texture...", notBack)
    if modern: sep() else: menuSeparator()
    it("Make Path an &Arrow", "Make Path an Arrow", some and (shp or d.curPath >= 0))
  if modern:
    psSub "&Smart Paths": body()
  else:
    submenu "&Smart Paths": body()

proc slideShape(dx, dy: float) =
  let d = cur()
  if d == nil or not d.current.isShape: return
  let L = d.current
  let t = slideUntilTouching(L.shape.path, dx, dy, d.otherShapePaths(L))
  if t <= 0:
    status = tr("It touches another shape already")
    return
  if t >= 1:
    status = tr("Nothing in the way")
    return
  let (mx, my) = (dx * t, dy * t)
  d.beginStep("Slide Until Touching")
  d.touchLayers()
  var s = L.shape
  s.path.mapPoints(proc (x, y: float): (float, float) = (x + mx, y + my))
  d.setShape(L, s)
  d.endStep()

# ---- the dialogs -----------------------------------------------------------------------------------------

proc fillCirclesDialog() =
  if not packDlg.open: return
  let d = cur()
  if d == nil or not d.current.isShape:
    packDlg.open = false
    return
  var go = false
  dialog(packDlg.open, if packDlg.copies: "Fill with Copies" else: "Fill with Circles", 420):
    paragraph(if packDlg.copies: "The shape filled with copies of the other shape picked, each as big as fits, " &
                                 "none touching another or the edge."
              else: "The shape filled with circles, each as big as fits, none touching another or the edge.",
              color = ui.theme.gray)
    optSlider("Smallest:", packDlg.minR, 1, 100, "px")
    optSlider("Largest:", packDlg.maxR, 2, 400, "px")
    optSlider("Gap:", packDlg.gap, 0, 50, "px")
    optSlider("Seed:", packDlg.seed, 1, 999, "")
    if packDlg.copies: checkbox("Turned at Random", packDlg.turn)
    row:
      spring()
      if button("OK", isDefault = true, w = dp(86)): go = true
      if button("Cancel", w = dp(86)): packDlg.open = false
  if go:
    packDlg.open = false
    let L = d.current
    let cs = packCircles(L.shape.path, packDlg.minR.float, max(packDlg.minR + 1, packDlg.maxR).float,
                         packDlg.gap.float, packDlg.seed)
    if cs.len == 0:
      status = tr("No room for any: make the smallest smaller")
      return
    var motif: Path
    if packDlg.copies:
      for i in d.pickedLayers:
        if d.layers[i] != L and d.layers[i].isShape: motif = d.layers[i].shape.path
    let p = if packDlg.copies and motif.subs.len > 0: copiesInCircles(motif, cs, packDlg.turn, packDlg.seed)
            else: circlesPath(cs)
    d.beginStep(if packDlg.copies: "Fill with Copies" else: "Fill with Circles")
    d.touchLayers()
    discard d.newShapeLike(L, p, if packDlg.copies: tr("Copies") else: tr("Circles"))
    d.endStep()
    status = $cs.len & (if packDlg.copies: tr(" copies") else: tr(" circles"))

proc halftoneDialog() =
  if not htDlg.open: return
  let d = cur()
  if d == nil:
    htDlg.open = false
    return
  var go = false
  dialog(htDlg.open, "Vector Halftone", 420):
    paragraph("The picture as shapes -- dots, squares, diamonds or lines --, as big as it is dark there: a shape " &
              "layer, sharp at any size, to print or cut.", color = ui.theme.gray)
    row:
      label "Shape:"
      combo(HalftoneShapes, htDlg.shape, w = dp(140))
    optSlider("Cell:", htDlg.cell, 3, 100, "px")
    optSlider("Angle:", htDlg.angle, 0, 90, "°")
    optSlider("Size:", htDlg.size, 20, 150)
    checkbox("Light Parts (Inverted)", htDlg.invert)
    checkbox("The Image as It Shows", htDlg.composite)
    row:
      spring()
      if button("OK", isDefault = true, w = dp(86)): go = true
      if button("Cancel", w = dp(86)): htDlg.open = false
  if go:
    htDlg.open = false
    var im: Img
    if htDlg.composite:
      d.updateComposite()
      im = Img(w: d.w, h: d.h, px: newSeqUninit[uint32](d.w * d.h))
      let c = d.compPtr
      for i in 0 ..< d.w * d.h: im.px[i] = c[i]
    else:
      if d.layer.px.len != d.w * d.h: return
      im = Img(w: d.w, h: d.h, px: d.layer.px)
    let p = vectorHalftone(im, 0, 0, htDlg.cell.float, htDlg.angle.float, htDlg.shape, htDlg.size / 100,
                           htDlg.invert)
    d.beginStep("Vector Halftone")
    d.touchLayers()
    discard d.addShapeLayer(ShapeData(path: p, fill: solidPaint(fg)), tr("Halftone"))
    d.endStep()

proc vcAdjust(c: uint32): uint32 =
  ## (a color through the Adjust Shape Colors settings)
  var (h, s, b) = toHsb(c)
  h = h + vcDlg.hue.float
  s = clamp(s * (1 + vcDlg.sat / 100), 0.0, 1.0)
  b = clamp(b + vcDlg.light / 200, 0.0, 1.0)
  var p = fromHsb(h, s, b)
  var r = rOf(p) / 255
  var g = gOf(p) / 255
  var bb = bOf(p) / 255
  let k = 1 + vcDlg.contrast / 100
  let br = vcDlg.bright / 200
  r = (r - 0.5) * k + 0.5 + br + vcDlg.warmth / 500
  g = (g - 0.5) * k + 0.5 + br
  bb = (bb - 0.5) * k + 0.5 + br - vcDlg.warmth / 500
  if vcDlg.gray:
    let l = r * 0.299 + g * 0.587 + bb * 0.114
    (r, g, bb) = (l, l, l)
  if vcDlg.invert: (r, g, bb) = (1 - r, 1 - g, 1 - bb)
  argb(255, int(clamp(r, 0.0, 1.0) * 255), int(clamp(g, 0.0, 1.0) * 255), int(clamp(bb, 0.0, 1.0) * 255))

proc startAdjustShapeColors() =
  let d = cur()
  if d == nil: return
  vcDlg.was.setLen(0)
  for i in d.pickedLayers:
    if d.layers[i].isShape: vcDlg.was.add (d.layers[i], d.layers[i].shape)
  if vcDlg.was.len == 0: return
  (vcDlg.hue, vcDlg.sat, vcDlg.light, vcDlg.bright, vcDlg.contrast, vcDlg.warmth) = (0, 0, 0, 0, 0, 0)
  vcDlg.invert = false
  vcDlg.gray = false
  vcDlg.key = ""
  vcDlg.open = true

proc adjustShapeColorsDialog() =
  if not vcDlg.open: return
  let d = cur()
  if d == nil:
    vcDlg.open = false
    return
  var go, cancel = false
  dialog(vcDlg.open, "Adjust Shape Colors", 420):
    paragraph("The colors of the shapes picked -- fills, strokes, gradients -- changed as a photo's are; they stay " &
              "shapes.", color = ui.theme.gray)
    optSlider("Hue:", vcDlg.hue, -180, 180, "°")
    optSlider("Saturation:", vcDlg.sat, -100, 100)
    optSlider("Lightness:", vcDlg.light, -100, 100)
    optSlider("Brightness:", vcDlg.bright, -100, 100)
    optSlider("Contrast:", vcDlg.contrast, -100, 100)
    optSlider("Warmth:", vcDlg.warmth, -100, 100, "")
    row:
      checkbox("Grayscale", vcDlg.gray)
      checkbox("Invert", vcDlg.invert)
    row:
      spring()
      if button("OK", isDefault = true, w = dp(86)): go = true
      if button("Cancel", w = dp(86)): cancel = true
  # (the shapes show the colors as they are set, made again from their own when a setting changes)
  let key = $vcDlg.hue & " " & $vcDlg.sat & " " & $vcDlg.light & " " & $vcDlg.bright & " " & $vcDlg.contrast &
            " " & $vcDlg.warmth & " " & $vcDlg.gray & " " & $vcDlg.invert
  if key != vcDlg.key:
    vcDlg.key = key
    for (L, s) in vcDlg.was:
      var t = s
      adjustShapeColors(t, vcAdjust)
      d.setShape(L, t)
  if cancel or not vcDlg.open:
    for (L, s) in vcDlg.was: d.setShape(L, s)
    vcDlg.open = false
    vcDlg.was.setLen(0)
  elif go:
    vcDlg.open = false
    var after: seq[(Layer, ShapeData)]
    for (L, s) in vcDlg.was:
      after.add (L, L.shape)
      d.setShape(L, s)
    d.beginStep("Adjust Shape Colors")
    d.touchLayers()
    for (L, s) in after: d.setShape(L, s)
    d.endStep()
    vcDlg.was.setLen(0)

proc liveTextureDialog() =
  if not texDlg.open: return
  let d = cur()
  if d == nil:
    texDlg.open = false
    return
  var go, off = false
  dialog(texDlg.open, "Live Texture", 400):
    paragraph("A texture over the layer's fill, kept in its style: the shape or the text changed, the texture " &
              "follows; Layer Style changes it or takes it off.", color = ui.theme.gray)
    row:
      label "Texture:"
      combo(TextureKinds, texDlg.kind, w = dp(140))
    optSlider("Size:", texDlg.size, 32, 1024, "px")
    optSlider("Strength:", texDlg.opacity, 0, 100)
    optSlider("Seed:", texDlg.seed, 1, 999, "")
    row:
      if button("Take Off", w = dp(96), enabled = d.current.fx.fx[fxPatternOverlay].on): off = true
      spring()
      if button("OK", isDefault = true, w = dp(86)): go = true
      if button("Cancel", w = dp(86)): texDlg.open = false
  if go or off:
    texDlg.open = false
    let L = d.current
    d.beginStep("Live Texture")
    d.touchLayers()
    var fx = L.fx
    if off: fx.fx[fxPatternOverlay].on = false
    else: textureFx(fx, texDlg.kind, texDlg.size, texDlg.opacity, texDlg.seed)
    L.fx = fx
    inc L.ver
    d.markAll()
    d.endStep()
    d.modified = true

proc smartPathDialogs() =
  arrowDialogs()
  fillCirclesDialog()
  halftoneDialog()
  adjustShapeColorsDialog()
  liveTextureDialog()

proc smartPathCommand(name: string): bool =
  result = true
  let d = cur()
  let big = if d != nil: float(max(d.w, d.h)) * 2 else: 0.0
  case name
  of "Slide Left Until Touching": slideShape(-big, 0)
  of "Slide Right Until Touching": slideShape(big, 0)
  of "Slide Up Until Touching": slideShape(0, -big)
  of "Slide Down Until Touching": slideShape(0, big)
  of "Fill with Circles...":
    packDlg.copies = false
    packDlg.open = d != nil
  of "Fill with Copies...":
    packDlg.copies = true
    packDlg.open = d != nil
  of "Vector Halftone...": htDlg.open = d != nil
  of "Adjust Shape Colors...": startAdjustShapeColors()
  of "Live Texture...": texDlg.open = d != nil
  else: result = false
