# (included by photo.nim) 5.22's creative tools, from retroui/photolooks and retroui/photorender:
# the looks photographers added as plug-ins -- control points, the Looks Gallery and its recipes,
# Black & White Studio, film --, luminosity masks, light and lens, projections, pictures made from
# nothing, creative pixels and effects on a layer's shape (type, a logo: on a Smart Object they stay
# changeable). Each is a filter (the Filter menu, actions, Last Filter, Smart Filters).

proc creativeArea(): Rect =
  ## (where a filter places what it places -- a light, a center, a frame: the selection's
  ## rectangle; on a Smart Object all of the picture its filters are given)
  let d = cur()
  if d == nil or d.current.isSmart: Rect() else: d.workRect

proc lookFParams(k: Look): seq[FParam] =
  for p in lookParams(k):
    if p.choices.len > 0: result.add pick(p.label, p.choices, int(p.val))
    else: result.add num(p.label, p.lo, p.hi, p.val)

proc wholeArea(v: seq[float]): int = renderMargin
  ## (a filter that reads all of its area: a projection)

# ---- control points and recipes as a filter's numbers ---------------------------------------------------

proc pointsOfVals(v: seq[float]): seq[ControlPoint] =
  ## (Control Points' numbers: eight a point)
  var i = 0
  while i + 7 < v.len:
    result.add ControlPoint(x: v[i], y: v[i + 1], size: v[i + 2], brightness: v[i + 3], contrast: v[i + 4],
                            saturation: v[i + 5], warmth: v[i + 6], color: uint32(clamp(v[i + 7], 0, 4294967295.0)))
    i += 8

proc valsOfPoints(ps: seq[ControlPoint]): seq[float] =
  for p in ps: result.add [p.x, p.y, p.size, p.brightness, p.contrast, p.saturation, p.warmth, p.color.float]

proc recipeOfVals(v: seq[float]): Recipe =
  ## (a recipe's numbers: each look's number, how many settings, the settings)
  var i = 0
  while i + 1 < v.len:
    let k = int(v[i])
    let n = int(v[i + 1])
    if k < ord(Look.low) or k > ord(Look.high) or n < 0 or i + 2 + n > v.len: break
    result.steps.add (Look(k), v[i + 2 ..< i + 2 + n])
    i += 2 + n

proc valsOfRecipe(r: Recipe): seq[float] =
  for s in r.steps:
    result.add [ord(s.look).float, s.values.len.float]
    result.add s.values

# ---- the filters ----------------------------------------------------------------------------------------

proc initCreativeFilters() =
  # looks
  for k in Look:
    let kk = k
    defFilter($k, lookFParams(k), proc (v: seq[float]): FilterFn = lookFn(kk, v, creativeArea()),
              proc (v: seq[float]): int = lookMargin(kk, v))
  defFilter("Control Points", @[], proc (v: seq[float]): FilterFn = controlPoints(pointsOfVals(v), creativeArea()))
  defFilter("Looks Recipe", @[], proc (v: seq[float]): FilterFn = recipeFn(recipeOfVals(v), creativeArea()),
            proc (v: seq[float]): int = recipeMargin(recipeOfVals(v)))
  var bwFilters, bwTonings: seq[string]
  for f in BwFilter: bwFilters.add $f
  for t in BwToning: bwTonings.add $t
  defFilter("Black & White Studio", @[pick("Lens Filter:", bwFilters, 1), num("Brightness:", -100, 100, 0),
                                      num("Contrast:", -100, 100, 15), num("Structure:", 0, 100, 25),
                                      num("Grain:", 0, 100, 20), pick("Toning:", bwTonings, 0),
                                      num("Tone Amount:", 0, 100, 60), num("Burned Edges:", 0, 100, 30)],
            proc (v: seq[float]): FilterFn =
              blackAndWhiteStudio(BwFilter(clamp(int(v[0]), 0, ord(BwFilter.high))), v[1], v[2], v[3], v[4],
                                  BwToning(clamp(int(v[5]), 0, ord(BwToning.high))), v[6], v[7], area = creativeArea()),
            proc (v: seq[float]): int = 24)
  # film
  defFilter("Halation", @[num("Threshold:", 0, 255, 200), num("Radius:", 1, 100, 12, "pixels"),
                          num("Strength:", 0, 200, 70, "%")],
            proc (v: seq[float]): FilterFn = halation(v[0], v[1], v[2]), proc (v: seq[float]): int = int(v[1] * 3) + 4)
  defFilter("Light Leak", @[pick("From:", LeakPlaces, 0), pick("Color:", LeakColors, 0), num("Amount:", 0, 100, 60, "%"),
                            num("Leak:", 1, 99, 3)],
            proc (v: seq[float]): FilterFn = lightLeak(int(v[0]), int(v[1]), v[2], int(v[3]), creativeArea()))
  defFilter("Dust & Hairs", @[num("Amount:", 0, 100, 40, "%"), num("Size:", 1, 10, 2, "pixels"), num("Seed:", 1, 99, 11)],
            proc (v: seq[float]): FilterFn = filmDust(v[0], v[1], int(v[2])))
  defFilter("Film Border", @[pick("Border:", FilmBorders, 0), num("Width:", 1, 20, 5, "%")],
            proc (v: seq[float]): FilterFn = filmBorder(int(v[0]), v[1], area = creativeArea()))
  # light and lens
  defFilter("Anamorphic Flare", @[num("Across:", 0, 100, 70, "%"), num("Down:", 0, 100, 30, "%"),
                                  num("Brightness:", 0, 200, 100, "%"), num("Length:", 5, 100, 80, "%"),
                                  pick("Color:", FlareColors, 0)],
            proc (v: seq[float]): FilterFn = anamorphicFlare(v[0] / 100, v[1] / 100, v[2], v[3], int(v[4]), creativeArea()))
  defFilter("Light Rays", @[num("Across:", 0, 100, 70, "%"), num("Down:", 0, 100, 25, "%"), num("Length:", 5, 100, 60, "%"),
                            num("Strength:", 0, 200, 100, "%"), num("Threshold:", 0, 255, 190)],
            proc (v: seq[float]): FilterFn = lightRays(v[0] / 100, v[1] / 100, v[2], v[3], v[4], creativeArea()), wholeArea)
  defFilter("Bokeh", @[num("Radius:", 2, 100, 14, "pixels"), num("Threshold:", 0, 255, 170),
                       num("Brightness:", 0, 200, 110, "%"), pick("Shape:", BokehShapes, 0),
                       num("Cat's Eye:", 0, 100, 50, "%")],
            proc (v: seq[float]): FilterFn = bokeh(v[0], v[1], v[2], int(v[3]), v[4], creativeArea()),
            proc (v: seq[float]): int = int(v[0] * 3) + 8)
  defFilter("Lens Dirt", @[num("Amount:", 0, 200, 100, "%"), num("Size:", 1, 100, 50), num("Seed:", 1, 99, 21)],
            proc (v: seq[float]): FilterFn = lensDirt(v[0], v[1], int(v[2]), creativeArea()), wholeArea)
  defFilter("Chromatic Aberration", @[num("Amount:", -50, 50, 6, "pixels", 1), pick("Kind:", ["From the Middle", "Across"], 0)],
            proc (v: seq[float]): FilterFn = chromaticAberration(v[0], int(v[1]), creativeArea()), wholeArea)
  # projections
  defFilter("Little Planet", @[num("Rotation:", -180, 180, 0, "°"), num("Zoom:", 10, 400, 100, "%")],
            proc (v: seq[float]): FilterFn = littlePlanet(v[0], v[1], false, creativeArea()), wholeArea)
  defFilter("Rabbit Hole", @[num("Rotation:", -180, 180, 0, "°"), num("Zoom:", 10, 400, 100, "%")],
            proc (v: seq[float]): FilterFn = littlePlanet(v[0], v[1], true, creativeArea()), wholeArea)
  defFilter("Fisheye to Flat", @[num("Lens Angle:", 100, 220, 180, "°"), num("Strength:", 0, 100, 100, "%")],
            proc (v: seq[float]): FilterFn = fisheyeToFlat(v[0], v[1], creativeArea()), wholeArea)
  defFilter("Panorama to Cube", @[pick("Face:", CubeFaces, 6)],
            proc (v: seq[float]): FilterFn = panoramaToCube(int(v[0]), creativeArea()), wholeArea)
  defFilter("Droste", @[num("Inner Picture:", 10, 90, 40, "%"), num("Spirals:", 1, 3, 1)],
            proc (v: seq[float]): FilterFn = droste(v[0], v[1], creativeArea()), wholeArea)
  defFilter("Water Reflection", @[num("Horizon:", 5, 95, 60, "%"), num("Ripple:", 0, 100, 40, "%"),
                                  num("Wavelength:", 2, 100, 14, "pixels"), num("Darken:", 0, 100, 35, "%"),
                                  num("Seed:", 1, 99, 4)],
            proc (v: seq[float]): FilterFn = waterReflection(v[0], v[1], v[2], v[3], int(v[4]), creativeArea()), wholeArea)
  defFilter("Seamless Tile", @[num("Blend:", 5, 50, 25, "%")],
            proc (v: seq[float]): FilterFn = seamlessTile(v[0], creativeArea()), wholeArea)
  # pictures made from nothing
  defFilter("Planet", @[pick("Kind:", PlanetKinds, 1), num("Seed:", 1, 999, 3), num("Size:", 10, 100, 70, "%"),
                        num("Light From:", -180, 180, 135, "°"), num("Atmosphere:", 0, 100, 50, "%")],
            proc (v: seq[float]): FilterFn = planet(int(v[0]), int(v[1]), v[2], v[3], v[4], creativeArea()))
  defFilter("Starfield", @[num("Stars:", 0, 100, 50, "%"), num("Nebula:", 0, 100, 60, "%"), num("Hue:", 0, 360, 260, "°"),
                           num("Seed:", 1, 999, 1)],
            proc (v: seq[float]): FilterFn = starfield(v[0], v[1], v[2], int(v[3]), creativeArea()))
  defFilter("Fractal", @[pick("Kind:", FractalKinds, 0), num("Zoom:", 1, 100000, 1), num("Middle Across:", -3, 3, -0.5, "", 3),
                         num("Middle Down:", -3, 3, 0, "", 3), num("Detail:", 16, 2000, 200), pick("Colors:", FractalPalettes, 0)],
            proc (v: seq[float]): FilterFn = fractal(int(v[0]), v[1], v[2], v[3], int(v[4]), int(v[5]), creativeArea()))
  defFilter("Page Curl", @[pick("Corner:", CurlCorners, 0), num("Size:", 5, 80, 30, "%")],
            proc (v: seq[float]): FilterFn = pageCurl(int(v[0]), v[1], area = creativeArea()))
  defFilter("Noise Texture", @[pick("Kind:", NoiseKinds, 0), num("Scale:", 2, 1000, 60, "pixels"), num("Detail:", 1, 8, 5),
                               num("Contrast:", -100, 100, 0), num("Seed:", 1, 999, 1)],
            proc (v: seq[float]): FilterFn = noiseTexture(int(v[0]), v[1], v[3], int(v[2]), fg, bg, int(v[4]), creativeArea()))
  # creative pixels
  defFilter("Pixel Sort", @[pick("Direction:", ["Across", "Down"], 0), pick("Sort By:", SortBy, 0),
                            num("From:", 0, 255, 60), num("To:", 0, 255, 220), flag("Reverse")],
            proc (v: seq[float]): FilterFn = pixelSort(v[0] > 0.5, int(v[1]), v[2], v[3], v[4] > 0.5))
  defFilter("Low Poly", @[num("Triangles Across:", 4, 200, 30), num("Seed:", 1, 999, 2), flag("Show Edges")],
            proc (v: seq[float]): FilterFn = lowPoly(v[0], int(v[1]), v[2] > 0.5, creativeArea()), wholeArea)
  defFilter("Comic Ink", @[num("Lines:", 0, 100, 55, "%"), num("Levels:", 2, 8, 4), flag("Halftone Dots", true),
                           num("Dot Size:", 2, 20, 5, "pixels")],
            proc (v: seq[float]): FilterFn = comicInk(v[0], v[1], v[2] > 0.5, v[3]), proc (v: seq[float]): int = 8)
  defFilter("Anaglyph 3D", @[num("Depth:", -40, 40, 10, "pixels"), flag("Depth from Lightness", true)],
            proc (v: seq[float]): FilterFn = anaglyph(v[0], v[1] > 0.5), proc (v: seq[float]): int = int(abs(v[0])) + 2)
  defFilter("ASCII Art", @[num("Cell Size:", 4, 32, 8, "pixels"), pick("Characters:", AsciiSets, 0), flag("In Color")],
            proc (v: seq[float]): FilterFn = asciiArt(v[0], int(v[1]), v[2] > 0.5, fg, bg),
            proc (v: seq[float]): int = int(v[0]) + 1)
  # effects on a layer's shape
  defFilter("Polished Chrome", @[num("Depth:", 1, 100, 30, "pixels"), num("Smoothness:", 1, 30, 6)],
            proc (v: seq[float]): FilterFn = chromeEffect(v[0], v[1]), wholeArea)
  defFilter("Glass Shape", @[num("Depth:", 1, 100, 25, "pixels"), num("Clearness:", 0, 100, 60, "%")],
            proc (v: seq[float]): FilterFn = glassEffect(v[0], v[1]), proc (v: seq[float]): int = int(v[0]) + 16)
  defFilter("Fire", @[num("Height:", 5, 300, 50, "pixels"), num("Intensity:", 0, 100, 80, "%"), num("Seed:", 1, 999, 6)],
            proc (v: seq[float]): FilterFn = fireEffect(v[0], v[1], int(v[2])), proc (v: seq[float]): int = int(v[0] * 1.4) + 8)
  defFilter("Icicles", @[num("Length:", 5, 200, 30, "pixels"), num("Density:", 0, 100, 50, "%"), num("Seed:", 1, 999, 8)],
            proc (v: seq[float]): FilterFn = icicles(v[0], v[1], int(v[2])), proc (v: seq[float]): int = int(v[0]) + 2)
  defFilter("Fur", @[num("Length:", 2, 60, 10, "pixels"), num("Density:", 0, 100, 50, "%"), num("Lean:", -180, 180, 90, "°"),
                     num("Seed:", 1, 999, 12)],
            proc (v: seq[float]): FilterFn = fur(v[0], v[1], v[2], int(v[3])), proc (v: seq[float]): int = int(v[0]) + 2)
  defFilter("Water Drops", @[num("Drops:", 1, 500, 40), num("Size:", 2, 80, 20, "pixels"), num("Seed:", 1, 999, 13)],
            proc (v: seq[float]): FilterFn = waterDrops(v[0], v[1], int(v[2]), creativeArea()),
            proc (v: seq[float]): int = int(v[1]) + 4)
  defFilter("Motion Trail", @[num("Length:", 2, 400, 60, "pixels"), num("Angle:", -180, 180, 180, "°"), num("Fade:", 0, 100, 30, "%")],
            proc (v: seq[float]): FilterFn = motionTrail(v[0], v[1], v[2]), proc (v: seq[float]): int = int(v[0]) + 2)
  defFilter("Melt", @[num("Amount:", 1, 300, 40, "pixels"), num("Drips:", 0, 100, 50, "%"), num("Seed:", 1, 999, 14)],
            proc (v: seq[float]): FilterFn = melt(v[0], v[1], int(v[2])), proc (v: seq[float]): int = int(v[0]) + 2)
  defFilter("Shatter", @[num("Pieces:", 4, 400, 40), num("Spread:", 0, 100, 40, "%"), num("Seed:", 1, 999, 15)],
            proc (v: seq[float]): FilterFn = shatter(v[0], v[1], int(v[2]), creativeArea()), wholeArea)
  defFilter("Burnt Edges", @[num("Width:", 2, 200, 20, "pixels"), num("Char:", 0, 100, 60, "%"), num("Seed:", 1, 999, 16)],
            proc (v: seq[float]): FilterFn = burntEdges(v[0], v[1], int(v[2])), proc (v: seq[float]): int = int(v[0] * 2) + 8)
  defFilter("Crumple", @[num("Amount:", 0, 100, 60, "%"), num("Scale:", 10, 400, 60, "pixels"), num("Seed:", 1, 999, 17)],
            proc (v: seq[float]): FilterFn = crumple(v[0], v[1], int(v[2])), proc (v: seq[float]): int = 8)

# ---- the menus -------------------------------------------------------------------------------------------

const
  creativeGroups = [
    ("Looks", @["Looks Gallery...", "Control Points...", "-", "Detail Extractor...", "Tonal Contrast...",
                "Pro Contrast...", "Glamour Glow...", "Darken Center...", "Lighten Center...", "Graduated Filter...",
                "Polarizer...", "Orton Glow...", "Day for Night...", "-", "Black && White Studio..."]),
    ("Film", @["Halation...", "Light Leak...", "Dust && Hairs...", "Film Border..."]),
    ("Light and Lens", @["Anamorphic Flare...", "Light Rays...", "Bokeh...", "Lens Dirt...", "Chromatic Aberration..."]),
    ("Projections", @["Little Planet...", "Rabbit Hole...", "Fisheye to Flat...", "Panorama to Cube...", "Droste...",
                      "Water Reflection...", "-", "Seamless Tile..."]),
    ("Generate", @["Planet...", "Starfield...", "Fractal...", "Noise Texture...", "Page Curl..."]),
    ("Creative", @["Pixel Sort...", "Low Poly...", "Comic Ink...", "Anaglyph 3D...", "ASCII Art..."]),
    ("Shape Effects", @["Polished Chrome...", "Glass Shape...", "Fire...", "Icicles...", "Fur...", "Water Drops...",
                        "Motion Trail...", "Melt...", "Shatter...", "Burnt Edges...", "Crumple..."])]
    ## (the Filter menu's submenus of these: their items; "-" a line)

proc creativeMenus(modern: bool) =
  ## The Filter menu's submenus of these (`modern`: the photo/pscc menus).
  let d = cur()
  let ok = d != nil and d.mode in editModes
  for (title, items) in creativeGroups:
    template entries() =
      for n in items:
        if n == "-":
          if modern: sep() else: menuSeparator()
        elif n in ["Looks Gallery...", "Control Points..."]:
          if modern: ci(n, enabled = ok) else: item(n, enabled = ok)
        elif modern: psFilters([n])
        else: filterItems([n])
    if modern:
      psSub title: entries()
    else:
      submenu title: entries()

# ---- Control Points: put a point on the photo, change what is like it, near it ---------------------------

var cpd: tuple[open: bool; pts: seq[ControlPoint]; sel: int; base: Img; bmp: Bitmap; key: string;
               drag: bool; after: bool] = (false, @[], -1, Img(), nil, "", false, true)

proc fittedPart(d: Doc; maxW, maxH: int): Img =
  ## (the current layer's part a filter works on, made small enough for a dialog's preview)
  let L = d.layer
  let r = d.workRect
  if L.px.len != d.w * d.h or r.w <= 0 or r.h <= 0: return Img()
  var crop = newSeq[uint32](r.w * r.h)
  for y in 0 ..< r.h:
    for x in 0 ..< r.w: crop[y * r.w + x] = L.px[(r.y + y) * d.w + r.x + x]
  let k = min(1.0, min(maxW / r.w, maxH / r.h))
  let w = max(1, int(r.w.float * k))
  let h = max(1, int(r.h.float * k))
  if w == r.w and h == r.h: return Img(w: w, h: h, px: crop)
  Img(w: w, h: h, px: resample(crop, r.w, r.h, w, h, rsBilinear))

proc imgBitmap(im: Img): Bitmap =
  ## (a picture over a checkerboard, as a bitmap)
  result = newBitmap(im.w, im.h)
  for y in 0 ..< im.h:
    for x in 0 ..< im.w:
      let bgc = if ((x div 8) + (y div 8)) mod 2 == 0: 0xFFFFFFFF'u32 else: 0xFFCCCCCC'u32
      result.px[y * im.w + x] = blendPx(bgc, im.px[y * im.w + x], 255, bmNormal)
  result.changed()

proc startControlPoints() =
  let d = cur()
  if d == nil or not d.needPixels("Control Points..."): return
  cpd.base = d.fittedPart(dp(420), dp(300))
  if cpd.base.w == 0: return
  cpd.pts.setLen(0)
  cpd.sel = -1
  cpd.key = ""
  cpd.after = true
  cpd.open = true

proc controlPointsDialog() =
  if not cpd.open: return
  let d = cur()
  if d == nil or cpd.base.w == 0:
    cpd.open = false
    return
  var go = false
  dialog(cpd.open, "Control Points", 720):
    paragraph("Click the photo to put a point on it: it changes the colors like the one under it, near it -- " &
              "a face, the sky, a wall -- with no mask to paint. Drag a point to move it.", color = ui.theme.gray)
    rowPx([cpd.base.w + 4, -1]):
      col:
        let r = place(cpd.base.w + 2, cpd.base.h + 2)
        let id = idOf("cppreview")
        let hit = interact(id, r, focusable = false)
        accessNode(arButton, tr("The photo: click to put a point"), id = id, r = r)
        let inner = inset(r, 1)
        let k = float(cpd.base.w) / float(max(1, inner.w))
        if hit.down and ui.pressed:
          let u = float(ui.mx - inner.x) / float(max(1, inner.w))
          let v = float(ui.my - inner.y) / float(max(1, inner.h))
          var near = -1
          for i, p in cpd.pts:
            if abs(p.x - u) * float(inner.w) < 10 and abs(p.y - v) * float(inner.h) < 10: near = i
          if near < 0:
            var p = ControlPoint(x: clamp(u, 0.0, 1.0), y: clamp(v, 0.0, 1.0), size: 0.15, brightness: 20)
            p.color = pointColor(cpd.base, rect(0, 0, cpd.base.w, cpd.base.h), p)
            cpd.pts.add p
            near = cpd.pts.high
          cpd.sel = near
          cpd.drag = true
        if ui.active == id and ui.mouseDown and cpd.drag and cpd.sel in 0 .. cpd.pts.high:
          ui.dragsActive = true
          cpd.pts[cpd.sel].x = clamp(float(ui.mx - inner.x) / float(max(1, inner.w)), 0.0, 1.0)
          cpd.pts[cpd.sel].y = clamp(float(ui.my - inner.y) / float(max(1, inner.h)), 0.0, 1.0)
        elif not ui.mouseDown and cpd.drag:
          cpd.drag = false
          if cpd.sel in 0 .. cpd.pts.high:
            cpd.pts[cpd.sel].color = pointColor(cpd.base, rect(0, 0, cpd.base.w, cpd.base.h), cpd.pts[cpd.sel])
        discard k
        let key = $cpd.pts & $cpd.after
        if key != cpd.key:
          cpd.bmp = imgBitmap(if cpd.after: controlPoints(cpd.pts)(cpd.base, rect(0, 0, cpd.base.w, cpd.base.h))
                              else: cpd.base)
          cpd.key = key
        box(r, ui.theme.frame)
        if cpd.bmp != nil: drawBitmap(inner, cpd.bmp)
        # (the points: a ring, its reach dotted round it)
        for i, p in cpd.pts:
          let cx = inner.x + int(p.x * float(inner.w))
          let cy = inner.y + int(p.y * float(inner.h))
          let col = if i == cpd.sel: color(255, 210, 0) else: color(255, 255, 255)
          box(rect(cx - 5, cy - 5, 11, 11), color(0, 0, 0))
          box(rect(cx - 4, cy - 4, 9, 9), col)
          if i == cpd.sel:
            let rr = int(p.size * float(max(inner.w, inner.h)))
            for a in countup(0, 359, 12):
              let t = degToRad(a.float)
              fill(rect(cx + int(cos(t) * rr.float), cy + int(sin(t) * rr.float), 2, 2), col)
        if hit.hover: ui.cursor = curCrosshair
        checkbox("Preview", cpd.after)
      col:
        if cpd.sel in 0 .. cpd.pts.high:
          label("Point " & $(cpd.sel + 1) & tr(" of ") & $cpd.pts.len, bold = true)
          var p = cpd.pts[cpd.sel]
          var sz = int(p.size * 200)
          var b = int(p.brightness)
          var c = int(p.contrast)
          var s = int(p.saturation)
          var w = int(p.warmth)
          optSlider("Size:", sz, 2, 100)
          optSlider("Brightness:", b, -100, 100, "")
          optSlider("Contrast:", c, -100, 100, "")
          optSlider("Saturation:", s, -100, 100, "")
          optSlider("Warmth:", w, -100, 100, "")
          p.size = sz.float / 200
          p.brightness = b.float
          p.contrast = c.float
          p.saturation = s.float
          p.warmth = w.float
          cpd.pts[cpd.sel] = p
          row:
            if button("Delete Point", w = dp(110)):
              cpd.pts.delete(cpd.sel)
              cpd.sel = min(cpd.sel, cpd.pts.high)
            if button("Duplicate", w = dp(90)):
              var q = p
              q.x = min(1.0, q.x + 0.04)
              q.y = min(1.0, q.y + 0.04)
              cpd.pts.add q
              cpd.sel = cpd.pts.high
        else:
          label("No point picked.", color = ui.theme.gray)
        if cpd.pts.len > 0 and button("Remove All", w = dp(110)):
          cpd.pts.setLen(0)
          cpd.sel = -1
    row:
      spring()
      if button("OK", isDefault = true, w = dp(86), enabled = cpd.pts.len > 0): go = true
      if button("Cancel", w = dp(86)): cpd.open = false
  if go:
    cpd.open = false
    runFilter("Control Points", valsOfPoints(cpd.pts))

# ---- the Looks Gallery: looks put one over another, kept as recipes -------------------------------------

var lg: tuple[open: bool; stack: seq[RecipeStep]; sel: int; base, small: Img; thumbs: array[Look, Bitmap];
              bmp: Bitmap; key: string; recipes: seq[Recipe]; recipe: int; name: string] =
  (false, @[], -1, Img(), Img(), default(array[Look, Bitmap]), nil, "", @[], 0, "")

proc myRecipesFile(): string = dataDir(AppData) / "Looks.txt"
  ## (the recipes of one's own: a line each)

proc loadRecipes(): seq[Recipe] =
  result = builtInRecipes()
  try:
    if fileExists(myRecipesFile()):
      for line in readFile(myRecipesFile()).splitLines:
        if line.strip.len > 0:
          let r = parseRecipe(line)
          if r.steps.len > 0: result.add r
  except CatchableError: discard

proc saveRecipe(r: Recipe) =
  var lines: seq[string]
  try:
    if fileExists(myRecipesFile()):
      for line in readFile(myRecipesFile()).splitLines:
        if line.strip.len > 0 and parseRecipe(line).name != r.name: lines.add line
    lines.add recipeText(r)
    createDir(myRecipesFile().parentDir)
    writeWhole(myRecipesFile(), lines.join("\n") & "\n")
    status = tr("Recipe saved: ") & r.name
  except CatchableError as e:
    status = tr("Could not save the recipe: ") & e.msg

proc startLooksGallery() =
  let d = cur()
  if d == nil or not d.needPixels("Looks Gallery..."): return
  lg.base = d.fittedPart(dp(360), dp(260))
  if lg.base.w == 0: return
  lg.small = d.fittedPart(dp(112), dp(70))
  for k in Look:
    lg.thumbs[k] = imgBitmap(lookFn(k, @[])(lg.small, rect(0, 0, lg.small.w, lg.small.h)))
  lg.stack.setLen(0)
  lg.sel = -1
  lg.key = ""
  lg.recipes = loadRecipes()
  lg.open = true

proc looksGalleryDialog() =
  if not lg.open: return
  let d = cur()
  if d == nil or lg.base.w == 0:
    lg.open = false
    return
  var go = false
  dialog(lg.open, "Looks Gallery", 960):
    paragraph("Click a look to put it on; the looks go one over another, each changed with its own sliders. " &
              "Keep the ones you like as a recipe.", color = ui.theme.gray)
    rowPx([dp(250), lg.base.w + 6, -1]):
      col:
        beginScroll(dp(420), "lglooks")
        for k in Look:
          # (a look a line: its picture -- click it -- and its name)
          row([118, -1]):
            let b = lg.thumbs[k]
            let r = place(dp(116), (if b != nil: b.h else: dp(70)) + 4)
            let id = idOf("look" & $ord(k))
            let hit = interact(id, r)
            accessNode(arButton, tr($k), id = id, r = r)
            if hit.hover: fill(r, ui.theme.select)
            if b != nil: drawBitmap(rect(r.x + 2, r.y + 2, b.w, b.h), b)
            if hit.clicked:
              lg.stack.add (k, lookValues(k))
              lg.sel = lg.stack.high
            label(tr($k))
        endScroll()
      col:
        let key = $lg.stack
        if key != lg.key:
          let r0 = Recipe(steps: lg.stack)
          lg.bmp = imgBitmap(recipeFn(r0)(lg.base, rect(0, 0, lg.base.w, lg.base.h)))
          lg.key = key
        let r = place(lg.base.w + 2, lg.base.h + 2)
        box(r, ui.theme.frame)
        if lg.bmp != nil: drawBitmap(inset(r, 1), lg.bmp)
        label("Recipes:", bold = true)
        var names: seq[string]
        for rc in lg.recipes: names.add rc.name
        row:
          lg.recipe = clamp(lg.recipe, 0, max(0, names.high))
          if names.len > 0: combo(names, lg.recipe, w = dp(190))
          if button("Use", w = dp(70), enabled = names.len > 0):
            lg.stack = lg.recipes[lg.recipe].steps
            lg.sel = lg.stack.high
        row:
          pushId("lgname")
          edit(lg.name, w = dp(190), hint = tr("A name for it"))
          popId()
          if button("Save", w = dp(70), enabled = lg.stack.len > 0 and lg.name.strip.len > 0):
            let rc = Recipe(name: lg.name.strip, steps: lg.stack)
            saveRecipe(rc)
            lg.recipes = loadRecipes()
      col:
        label("Looks put on:", bold = true)
        var items: seq[string]
        for i, s in lg.stack: items.add $(i + 1) & ". " & tr($s.look)
        if items.len == 0: label("None yet.", color = ui.theme.gray)
        else:
          var sel = clamp(lg.sel, 0, items.high)
          if listbox(items, sel, rows = 6, w = dp(250)): discard
          lg.sel = sel
        row:
          if button("Up", w = dp(60), enabled = lg.sel > 0):
            swap(lg.stack[lg.sel], lg.stack[lg.sel - 1])
            dec lg.sel
          if button("Down", w = dp(60), enabled = lg.sel >= 0 and lg.sel < lg.stack.high):
            swap(lg.stack[lg.sel], lg.stack[lg.sel + 1])
            inc lg.sel
          if button("Remove", w = dp(80), enabled = lg.sel in 0 .. lg.stack.high):
            lg.stack.delete(lg.sel)
            lg.sel = min(lg.sel, lg.stack.high)
        if lg.sel in 0 .. lg.stack.high:
          let s = lg.stack[lg.sel]
          let ps = lookParams(s.look)
          var vals = lookValues(s.look, s.values)
          for i, p in ps:
            pushId("lgp" & $i)
            if p.choices.len > 0:
              row:
                label p.label
                var c = clamp(int(vals[i]), 0, p.choices.high)
                if combo(p.choices, c, w = dp(150)): vals[i] = c.float
            else:
              var v = int(vals[i])
              optSlider(p.label, v, int(p.lo), int(p.hi), "")
              vals[i] = v.float
            popId()
          lg.stack[lg.sel].values = vals
    row:
      spring()
      if button("OK", isDefault = true, w = dp(86), enabled = lg.stack.len > 0): go = true
      if button("Cancel", w = dp(86)): lg.open = false
  if go:
    lg.open = false
    runFilter("Looks Recipe", valsOfRecipe(Recipe(steps: lg.stack)))

# ---- Luminosity Masks: the picture's own light as a selection, a mask or a channel ------------------------

var lmd: tuple[open: bool; kind: LumMask; level: int; source: int; bmp: Bitmap; key: string] =
  (false, lmLights, 1, 0, nil, "")

proc lumMaskName(): string =
  (if lmd.kind == lmZone: tr("Zone ") else: tr($lmd.kind) & " ") & $lmd.level

proc lumMaskOf(d: Doc): seq[uint8] =
  ## (the mask picked, as big as the image: from the image as it shows, or the current layer)
  var im: Img
  if lmd.source == 0:
    d.updateComposite()
    im = Img(w: d.w, h: d.h, px: newSeqUninit[uint32](d.w * d.h))
    let c = d.compPtr
    for i in 0 ..< d.w * d.h: im.px[i] = c[i]
  else:
    let L = d.layer
    if L.px.len != d.w * d.h: return newSeq[uint8](d.w * d.h)
    im = Img(w: d.w, h: d.h, px: L.px)
  luminosityMaskOf(lumaPlane(im), lmd.kind, lmd.level)

proc luminosityMasksDialog() =
  if not lmd.open: return
  let d = cur()
  if d == nil:
    lmd.open = false
    return
  dialog(lmd.open, "Luminosity Masks", 680):
    paragraph("Masks made of the picture's own light: Lights 1 the light half, each next one only the lighter " &
              "part of it; Darks the same for the shadows; Midtones what neither holds; the zones a band of " &
              "light each. Select with one, mask a layer with it or keep it as a channel.", color = ui.theme.gray)
    row([380, -1]):
      col:
        for (k, n) in [(lmLights, "Lights"), (lmDarks, "Darks"), (lmMidtones, "Midtones")]:
          row([80, 44, 44, 44, 44, 44]):
            label(tr(n))
            for lv in 1 .. 5:
              pushId(n & $lv)
              if button($lv, isDefault = lmd.kind == k and lmd.level == lv):
                lmd.kind = k
                lmd.level = lv
              popId()
        row([80, 38, 38, 38, 38, 38, 38]):
          label("Zones")
          for z in 0 .. 5:
            pushId("z" & $z)
            if button($z, isDefault = lmd.kind == lmZone and lmd.level == z):
              lmd.kind = lmZone
              lmd.level = z
            popId()
        row([80, 38, 38, 38, 38, 38]):
          label("")
          for z in 6 .. 10:
            pushId("z" & $z)
            if button($z, isDefault = lmd.kind == lmZone and lmd.level == z):
              lmd.kind = lmZone
              lmd.level = z
            popId()
        label("From:", bold = true)
        radio("The image as it shows", lmd.source, 0)
        radio("The current layer", lmd.source, 1)
      col:
        let key = $lmd.kind & $lmd.level & $lmd.source & $d.ver
        if key != lmd.key:
          let m = lumMaskOf(d)
          var px = newSeq[uint32](m.len)
          for i, v in m: px[i] = grayPx(int(v))
          lmd.bmp = thumbnailOf(px, d.w, d.h, dp(200), dp(160), checker = false)
          lmd.key = key
        label(lumMaskName(), bold = true)
        if lmd.bmp != nil:
          let r = place(lmd.bmp.w + 2, lmd.bmp.h + 2)
          box(r, ui.theme.frame)
          drawBitmap(inset(r, 1), lmd.bmp)
    row:
      if button("Select", w = dp(80)):
        d.change("Luminosity Mask: " & lumMaskName()):
          d.touchSel()
          d.setSelection(lumMaskOf(d), soReplace)
      if button("Add", w = dp(60), enabled = d.hasSelection):
        d.change("Luminosity Mask: " & lumMaskName()):
          d.touchSel()
          d.setSelection(lumMaskOf(d), soAdd)
      if button("Subtract", w = dp(80), enabled = d.hasSelection):
        d.change("Luminosity Mask: " & lumMaskName()):
          d.touchSel()
          d.setSelection(lumMaskOf(d), soSubtract)
      if button("Intersect", w = dp(80), enabled = d.hasSelection):
        d.change("Luminosity Mask: " & lumMaskName()):
          d.touchSel()
          d.setSelection(lumMaskOf(d), soIntersect)
      if button("Layer Mask", w = dp(100), enabled = d.maskTarget != nil):
        d.setMask(d.maskTarget, lumMaskOf(d), "Luminosity Mask: " & lumMaskName())
      if button("Channel", w = dp(80)):
        let m = lumMaskOf(d)
        let nm = lumMaskName()
        d.change("New Channel"):
          d.alphas.add AlphaChannel(name: nm, m: m)
      spring()
      if button("Close", w = dp(80)): lmd.open = false

# ---- dialogs and commands ---------------------------------------------------------------------------------

proc creativeDialogs() =
  controlPointsDialog()
  looksGalleryDialog()
  luminosityMasksDialog()
  pluginDialogs()
  smartPathDialogs()

proc creativeCommand(name: string): bool =
  ## The commands above (true: done here).
  result = true
  case name
  of "Control Points...": startControlPoints()
  of "Looks Gallery...": startLooksGallery()
  of "Luminosity Masks...":
    if cur() != nil: lmd.open = true
  else: result = pluginCommand(name)
