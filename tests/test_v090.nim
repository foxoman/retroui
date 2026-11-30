## What 0.90 adds: the photographers' looks (control points, the looks and their recipes, black and
## white, film, luminosity masks), the render, projection and effect filters, the path tools
## (extend, trim, a point taken out keeping the curve, a tangent arc, a circle through three
## points, sliding until touching, circles packed, a halftone, colors adjusted, a live texture, a
## steadied hand), the Islamic patterns of ten and twelve points and the girih, the calendar, the
## citations, the flipbook; and the plug-ins and presets of other programs -- Filter Factory's
## files read on every system, a .8bf's PiPL, raw developer presets, actions, styles, custom
## shapes, .3dl tables, the external filters of gmic.

import std/[os, strutils, times, math, json]
import retroui/[gfx, photo, photofx, photomore, photolooks, photorender, vectorplus, photoshapes, pathtools,
                photopaint, geopatterns, calendarmaker, citations, flipbook, photobook, filterfactory, peres,
                pshost, otherpresets, gmicbridge, psd, photofiles]

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc picture(w, h: int): Img =
  result = newImg(w, h)
  for y in 0 ..< h:
    for x in 0 ..< w:
      let sky = y < h div 2
      result.px[y * w + x] = if sky: argb(255, 90 + y, 140 + y div 2, 230)
                             else: argb(255, 60, 120 + (x mod 40), 50)
  # (a light: the sun)
  for y in 10 ..< 30:
    for x in w - 40 ..< w - 20: result.px[y * w + x] = 0xFFFFF4D0'u32

proc changed(a, b: Img): int =
  for i in 0 ..< a.px.len:
    if a.px[i] != b.px[i]: inc result

let W = 160
let H = 120
let pic = picture(W, H)
let all = rect(0, 0, W, H)

# ---- the looks ------------------------------------------------------------------------------------

block:
  for k in Look:
    let o = lookFn(k, @[])(pic, all)
    check o.w == W and o.h == H and changed(o, pic) > W * H div 4, $k & ": the picture changed"
  check lookValues(lkGraduated).len == lookParams(lkGraduated).len, "a look's settings: as many as it has"
  let r = builtInRecipes()[0]
  let back = parseRecipe(recipeText(r))
  check back.name == r.name and back.steps.len == r.steps.len and back.steps[0].look == r.steps[0].look,
        "a recipe kept as a line of text and read back"
  check changed(recipeFn(r)(pic, all), pic) > 0, "a recipe's looks, one after another"
  # (a look placed in an area: the same in a piece of it -- a preview -- as in the whole)
  filterOrigin = (40, 30)
  let piece = Img(w: 50, h: 40, px: newSeq[uint32](50 * 40))
  var pc = piece
  for y in 0 ..< 40:
    for x in 0 ..< 50: pc.px[y * 50 + x] = pic.px[(30 + y) * W + 40 + x]
  let whole = lookFn(lkDarkenCenter, @[60.0, 40, 50, 50], all)
  filterOrigin = (0, 0)
  let w0 = whole(pic, all)
  filterOrigin = (40, 30)
  let p0 = whole(pc, rect(0, 0, 50, 40))
  filterOrigin = (0, 0)
  var same = true
  for y in 0 ..< 40:
    for x in 0 ..< 50:
      if p0.px[y * 50 + x] != w0.px[(30 + y) * W + 40 + x]: same = false
  check same, "Darken Center: a piece previewed as the whole has it"

block:
  let cp = controlPoints(@[ControlPoint(x: 0.5, y: 0.25, size: 0.3, brightness: 60)])(pic, all)
  let near = changed(Img(w: W, h: 40, px: cp.px[0 ..< W * 40]), Img(w: W, h: 40, px: pic.px[0 ..< W * 40]))
  check near > 100, "a control point brightens the sky round it (" & $near & " pixels)"
  check cp.px[(H - 5) * W + 5] == pic.px[(H - 5) * W + 5], "... not the grass far from it, of another color"

block:
  let bw = blackAndWhiteStudio(bwRed, 0, 20, 30, 0, btNone, 0, 0)(pic, all)
  let p = bw.px[5 * W + 5]
  check rOf(p) == gOf(p) and gOf(p) == bOf(p), "black and white: gray"
  let sep = blackAndWhiteStudio(bwNone, 0, 0, 0, 0, btSepia, 100, 0)(pic, all)
  let q = sep.px[(H - 10) * W + 10]
  check rOf(q) > bOf(q), "sepia: warmer than gray"
  for f in [halation(200, 6, 80), lightLeak(0, 0, 70), filmDust(80, 2), filmBorder(1, 6)]:
    check changed(f(pic, all), pic) > 0, "a film filter changes the picture"

block:
  let L = lumaPlane(pic)
  let lights = luminosityMaskOf(L, lmLights, 1)
  let darks = luminosityMaskOf(L, lmDarks, 1)
  let sun = 20 * W + W - 30
  check lights[sun] > 240 and darks[sun] < 15, "Lights 1 holds the sun, Darks 1 does not"
  let l3 = luminosityMaskOf(L, lmLights, 3)
  check l3[(H - 5) * W + 5] < lights[(H - 5) * W + 5], "Lights 3: narrower than Lights 1"
  let mid = luminosityMaskOf(Plane(w: 1, h: 1, v: @[0.5'f32]), lmMidtones, 2)
  check mid[0] > 250, "Midtones: full at middle gray"

# ---- render, projections, effects -------------------------------------------------------------------

block:
  let fs = [anamorphicFlare(0.7, 0.2, 100, 80, 0), lightRays(0.8, 0.2, 60, 120, 180), bokeh(8, 150, 100, 1, 50),
            lensDirt(150, 50), chromaticAberration(6, 0), littlePlanet(0, 80), littlePlanet(0, 80, true),
            fisheyeToFlat(180, 100), panoramaToCube(6), droste(40, 1), waterReflection(50, 50, 10, 40),
            planet(1, 3, 70, 45, 50), starfield(50, 60, 260), fractal(0, 1, -0.5, 0, 100, 0), pageCurl(0, 30),
            noiseTexture(1, 30, 0, 4, 0xFFFFFFFF'u32, 0xFF000000'u32), seamlessTile(20), pixelSort(false, 0, 60, 220),
            lowPoly(12), comicInk(50, 4, true, 5), anaglyph(8, true), asciiArt(8, 0, false, 0xFF000000'u32, 0xFFFFFFFF'u32),
            waterDrops(20, 16), crumple(60, 40)]
  var n = 0
  for f in fs:
    let o = f(pic, all)
    if o.w == W and o.h == H and changed(o, pic) > 0: inc n
  check n == fs.len, "every render, projection and pixel filter changes the picture (" & $n & " of " & $fs.len & ")"
  var shape = newImg(W, H)
  for y in 30 ..< 90:
    for x in 40 ..< 120: shape.px[y * W + x] = 0xFFC03030'u32
  let se = [chromeEffect(20, 4), glassEffect(20, 60), fireEffect(30, 90), icicles(20, 80), fur(8, 60, 90),
            motionTrail(40, 180, 30), melt(30, 60), shatter(20, 60), burntEdges(12, 60)]
  n = 0
  for f in se:
    if changed(f(shape, all), shape) > 0: inc n
  check n == se.len, "every effect on a shape changes it (" & $n & " of " & $se.len & ")"
  let ch = chromeEffect(20, 4)(shape, all)
  check ch.px[5 * W + 5] == 0 and (ch.px[60 * W + 80] shr 24) == 255, "chrome: only the shape, its alpha kept"
  check perlin(1.5, 2.5, 3) == perlin(1.5, 2.5, 3) and abs(perlin(1.5, 2.5, 3)) <= 1, "noise: the same again, -1..1"

# ---- the path tools ---------------------------------------------------------------------------------

proc line(a, b: (float, float)): Path =
  Path(subs: @[SubPath(pts: @[PathPoint(p: a, inH: a, outH: a), PathPoint(p: b, inH: b, outH: b)])])

block:
  let e = extendToMeet(line((0.0, 50.0), (40.0, 50.0)), 0, true, [line((100.0, 0.0), (100.0, 200.0))])
  check e.subs[0].pts.len == 3 and abs(e.subs[0].pts[^1].p[0] - 100) < 1e-6, "a line extended to the one it meets"
  let t = trimBetween(line((0.0, 100.0), (200.0, 100.0)), 0, 75, 100,
                      [line((50.0, -10.0), (50.0, 210.0)), line((100.0, 0.0), (100.0, 200.0))])
  check t.subs.len == 2 and abs(t.subs[0].pts[^1].p[0] - 50) < 1e-6 and abs(t.subs[1].pts[0].p[0] - 100) < 1e-6,
        "the piece between two crossings trimmed away"
  let c = ellipsePath(0, 0, 100, 100)
  let r = removePointKeepShape(c, 0, 1)
  var worst = 0.0
  for poly in flatten(r, 24):
    for (x, y) in poly: worst = max(worst, abs(hypot(x - 50, y - 50) - 50))
  check r.subs[0].pts.len == 3 and worst < 6, "a circle's point taken out: still near the circle (" &
        formatFloat(worst, ffDecimal, 2) & ")"
  let a = tangentArcTo(line((0.0, 0.0), (50.0, 0.0)), 0, 100, 50)
  check a.subs[0].pts.len >= 3 and abs(a.subs[0].pts[^1].p[0] - 100) < 1e-6 and abs(a.subs[0].pts[^1].p[1] - 50) < 1e-6,
        "a tangent arc ends where asked"
  check circleThrough((0.0, 0.0), (100.0, 0.0), (50.0, 50.0)).pts.len == 4 and
        circleThrough((0.0, 0.0), (1.0, 1.0), (2.0, 2.0)).pts.len == 0, "a circle through 3 points; none on a line"
  let s = slideUntilTouching(rectPath(0, 0, 20, 20), 100, 0, [rectPath(60, 0, 80, 20)])
  check abs(s - 0.4) < 0.01, "a shape slid until it touches another (" & $s & ")"
  let cs = packCircles(ellipsePath(0, 0, 300, 200), 4, 30, 2, 1, 300)
  var overlap = false
  for i in 0 ..< cs.len:
    for j in i + 1 ..< cs.len:
      if hypot(cs[i].x - cs[j].x, cs[i].y - cs[j].y) < cs[i].r + cs[j].r: overlap = true
  check cs.len > 20 and not overlap, "circles packed in a shape, none overlapping (" & $cs.len & ")"
  check copiesInCircles(polygonPath(0, 0, 10, 10, 5, star = true), cs).subs.len == cs.len, "a copy in each circle"
  var sd = ShapeData(fill: solidPaint(0xFF808080'u32))
  adjustShapeColors(sd, proc (c: uint32): uint32 = 0xFFFF0000'u32)
  check sd.fill.color == 0xFFFF0000'u32, "a shape's colors adjusted"
  var g = newImg(80, 60)
  for y in 0 ..< 60:
    for x in 0 ..< 80: g.px[y * 80 + x] = argb(255, x * 3, x * 3, x * 3)
  check vectorHalftone(g, 0, 0, 8, 0, 0).subs.len > 20, "a vector halftone of dots"
  var fx = LayerFx()
  textureFx(fx, 0, 64, 50)
  check fx.fx[fxPatternOverlay].on and fx.fx[fxPatternOverlay].patternW == 64, "a live texture in a layer's style"
  check steadyStroke([(0.0, 0.0), (3.0, 4.0), (6.0, 0.0), (9.0, 4.0), (40.0, 0.0)], 80).len >= 2, "a hand steadied"

block:
  for k in [gpTenStars, gpTwelveStars, gpGirih]:
    check geoPattern(k, 0, 0, 400, 300, 80).subs.len > 4, $k & ": motifs over the box"

# ---- calendar, citations, flipbook -----------------------------------------------------------------------

block:
  let m = calendarMonth(2027, 3, CalendarOptions(firstDay: dSun, showOther: true))
  check m.title == "March 2027" and m.days[1].day == 1 and m.days[0].day == 0, "March 2027 starts on a Monday"
  check "Ramadan" in m.subtitle, "... its Hijri months: Ramadan"
  let h = calendarMonth(1448, 9, CalendarOptions(system: calHijri, arabic: true, firstDay: dSat))
  check "رمضان" in h.title and h.weeks >= 4, "Ramadan 1448 in Arabic"
  var d = newDoc(600, 800, 0xFFFFFFFF'u32)
  let ls = d.addCalendarPage(m, rect(20, 20, 560, 760), CalendarLook(photo: true, lines: true))
  check ls.len >= 7 and ls.len <= 10, "a month's page: a few editable layers (" & $ls.len & ")"
  let srcs = parseBibtex("@book{k84, author = {Donald E. Knuth}, title = {The TeXbook}, publisher = {Addison-Wesley}, year = 1984}")
  check srcs.len == 1 and srcs[0].authors == @["Knuth, Donald E."], "BibTeX read"
  check citeText(srcs[0], csApa, page = "12") == "(Knuth, 1984, p. 12)", "an APA citation"
  check plainEntry(bibEntry(srcs[0], csApa)) == "Knuth, D. E. (1984). The TeXbook. Addison-Wesley.", "an APA entry"
  check bibEntry(srcs[0], csMla)[1].italic, "MLA: the book's title in italics"
  let ris = parseRis("TY  - JOUR\nAU  - Al Isaiee, Sultan\nTI  - Retro\nJO  - Today\nPY  - 2026\nER  - \n")
  check ris.len == 1 and ris[0].kind == skArticle and citeText(ris[0], csIeee, 3) == "[3]", "RIS read; IEEE numbered"
  check sourceOf(toJson(srcs[0])) == srcs[0], "a source kept as JSON"
  let html = flipbookHtml("Brochure", 8, 800, 1100, rtl = true)
  check "pages/" in html and "RTL = true" in html and "<title>Brochure</title>" in html, "a flipbook's page"
  let dir = getTempDir() / ("retro-v090-flip-" & $getCurrentProcessId())
  let b = newBook(bookSetup(100, 140, dpi = 72, facing = true), 3, "Flip")
  let index = writeFlipbook(b, dir)
  check fileExists(index) and fileExists(dir / "pages" / "003.jpg"), "a book written as a flipbook"
  removeDir(dir)

# ---- plug-ins and presets of other programs ------------------------------------------------------------

block:
  let ff = readFactoryFile(readFile("tests/data/plugins/WarmFade.8bf"))
  check ff.name == "Warm Fade" and ff.category == "Retro Tests" and ff.sliders[0] == "Warmth" and
        ff.r == "r + ctl(0) / 8" and ff.values[0] == 128, "a Filter Factory .8bf read on every system"
  discard compileFilter(ff)
  let afs = readAfs("%RGB-1.0\n10\n20\n0\n0\n0\n0\n0\n0\nr + ctl(0)\n\ng\n\nb - ctl(1)\n\na\n\n", "Mine")
  check afs.r == "r + ctl(0)" and afs.b == "b - ctl(1)" and afs.values[1] == 20 and afs.sliders[0].len > 0 and
        afs.sliders[2].len == 0, "a Filter Factory .afs read, its sliders used shown"
  check readPsPlugins("tests/data/plugins/WarmFade.8bf").len == 0, "a Filter Factory plug-in has no PiPL of a filter to host"
  check peMachine(readFile("tests/data/plugins/WarmFade.8bf")) == 0x8664, "a PE file's processor"
  # (a PiPL as plug-ins have it)
  var pipl = "\x01\x00" & "\x00\x00\x00\x00" & "\x03\x00\x00\x00"
  proc prop(key: uint32; data: string): string =
    proc le(v: uint32): string = $char(v and 255) & $char((v shr 8) and 255) & $char((v shr 16) and 255) & $char(v shr 24)
    result = le(0x3842494D'u32) & le(key) & le(0) & le(uint32(data.len)) & data
    while result.len mod 4 != 0: result.add '\0'
  pipl.add prop(0x6B696E64'u32, "\x4D\x46\x42\x38")
  pipl.add prop(0x6E616D65'u32, "\x05Twirl")
  pipl.add prop(0x38363634'u32, "Main\0")
  let p = readPipl(pipl, 0x8664)
  check p.filter and p.name == "Twirl" and p.entry == "Main", "a PiPL: a filter, its name, its function"
  check not canRunPsPlugins() or defined(windows), "a .8bf runs on Windows only"
  let xmp = """<x:xmpmeta><rdf:RDF><rdf:Description crs:Exposure2012="+0.50" crs:Contrast2012="+20"
    crs:Vibrance="15" crs:HueAdjustmentBlue="-20" crs:SaturationAdjustmentBlue="+30" crs:SplitToningShadowHue="220"
    crs:SplitToningShadowSaturation="25"><crs:Name><rdf:Alt><rdf:li xml:lang="x-default">Blue Hour</rdf:li></rdf:Alt>
    </crs:Name><crs:ToneCurvePV2012><rdf:Seq><rdf:li>0, 10</rdf:li><rdf:li>255, 245</rdf:li></rdf:Seq>
    </crs:ToneCurvePV2012></rdf:Description></rdf:RDF></x:xmpmeta>"""
  let dp = readDevelopXmp(xmp)
  check dp.name == "Blue Hour" and dp.develop.exposure == 50 and dp.develop.contrast == 20 and dp.develop.vibrance == 15,
        "a raw developer's preset: its name and sliders"
  var kinds: seq[string]
  for s in dp.layers.steps: kinds.add s.adjust.kind
  check "Curves" in kinds and "Hue/Saturation" in kinds and "Split Toning" in kinds,
        "... its curve, colors and split toning as adjustment layers"
  # (an actions file: a set, an action, Gaussian Blur 3 px and Invert)
  proc be32(v: int): string = $char((v shr 24) and 255) & $char((v shr 16) and 255) & $char((v shr 8) and 255) & $char(v and 255)
  proc uni(s: string): string =
    result = be32(s.len + 1)
    for c in s: result.add "\0" & $c
    result.add "\0\0"
  proc text(s: string): string = be32(s.len) & s
  var desc = uni("") & be32(0) & "GsnB" & be32(1) & be32(0) & "Rds " & "UntF" & "#Pxl"
  var f = 3.0
  let bits = cast[uint64](f)
  for k in countdown(7, 0): desc.add char((bits shr (k * 8)) and 255)
  var atn = be32(16) & uni("Retro Set") & "\x01" & be32(1)
  atn.add "\0\0" & "\0" & "\0" & "\0\0" & uni("Soften") & "\x01" & be32(2)
  atn.add "\x00\x01\x00\x00" & "long" & "GsnB" & text("Gaussian Blur") & be32(-1) & desc
  atn.add "\x00\x01\x00\x00" & "long" & "Invr" & text("Invert") & be32(0)
  let set = readAtn(atn)
  check set.name == "Retro Set" and set.actions.len == 1 and set.actions[0].steps.len == 2, "an actions file read"
  check set.actions[0].steps[0].event == "GsnB" and set.actions[0].steps[0].settings["Rds "].num == 3 and
        set.actions[0].steps[1].event == "Invr", "... its steps and their settings"
  check presetKind("x.atn", atn) == "actions" and presetKind("x.xmp", xmp) == "develop", "a preset file's kind"
  var lut = "0 341 682 1023\n"
  for r in 0 .. 3:
    for g in 0 .. 3:
      for b in 0 .. 3: lut.add $(r * 1365) & " " & $(g * 1365) & " " & $(b * 1365) & "\n"
  let c3 = parse3dl(lut)
  check c3.n == 4 and abs(c3.data[3] - 1 / 3) < 0.01 and abs(c3.data[16 * 3 + 2] - 1 / 3) < 0.01,
        "a .3dl table read, red the fastest"
  check colorLookup("cube:" & lut) != nil, "Color Lookup takes a .3dl's text too"
  # (custom shapes: a .csh of one triangle)
  var csh = "cush" & be32(2) & be32(1) & uni("Tri")
  while csh.len mod 4 != 0: csh.add '\0'
  var rec = ""
  proc knot(sel: int; x, y: float): string =
    result = $char(0) & $char(sel)
    for _ in 0 .. 2: result.add be32(int(y * 16777216)) & be32(int(x * 16777216))
  rec.add $char(0) & $char(0) & $char(0) & $char(3) & $char(0) & $char(1) & repeat('\0', 20)
  rec.add knot(2, 0.5, 0.0) & knot(2, 1.0, 1.0) & knot(2, 0.0, 1.0)
  let body = "\x00" & be32(0) & be32(0) & be32(100) & be32(100) & rec
  csh.add be32(1) & be32(body.len) & body
  let shapes = readCsh(csh)
  check shapes.len == 1 and shapes[0].name == "Tri" and shapes[0].parts.len == 1 and "50" in shapes[0].parts[0][1],
        "a custom shapes file read"

block:
  if gmicPath().len > 0:
    let o = runGmic(gmicCommand(gmicFilters()[0], @[]), pic, rect(10, 10, 60, 40))
    check o.w == W and o.px[0] == pic.px[0] and changed(o, pic) > 0, "gmic: a filter on a part of the picture"
  else: echo "  --   gmic not installed: the external filters left out"
  check gmicCommand(GmicFilter(command: "blur $1", params: @[GmicParam(lo: 0, hi: 10, val: 3)]), @[]) == "blur 3",
        "an external filter's command with its settings"

echo "v090 ok (", passed, " checks)"
