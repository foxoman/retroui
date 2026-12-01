## What 0.92 adds: the glass look's cards in the scheme's own colors; a phone list's edges fading
## in Glass, Gloss and Harmony; Harmony's chosen tab in the highlight, dark enough to read; the
## system's font by default, Suhar App for what it lacks, the Appearance settings' choice kept; the
## arrows of `retroui/arrowtool` (every way, every head, its taper, what it keeps in a layer and
## finds again where the layer went); four line ends more; the image's view telling its tools the
## button went up after a drag.

import std/[os, strutils, math, json, tables, sequtils]
import retroui
import retroui/[photo, photoshapes, photowidgets, arrowtool, platform]
import harness

var passed = 0
proc dark(): bool = lumaOfColor(ui.theme.window) < 128
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v092", W, H)

# ---- the glass in the scheme's colors -------------------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  let own = glassRecipe().body
  ui.theme = Dusk
  let dusk = glassRecipe().body
  check own != dusk, "a glass card takes the scheme's colors (Glass Light " & $own & ", Dusk " & $dusk & ")"
  check dusk == mixColor(Dusk.field, Dusk.window, if dark(): 0.5 else: 0.25),
        "...its field with some of its window in it"
  check own == glassRecipeLight.body, "Glass Light's own: the material as it was made"
  glassFromScheme = false
  check glassRecipe().body != dusk, "glassFromScheme off: the glass's own body"
  glassFromScheme = true
  ui.theme = HighContrast
  check glassRecipe().body == (if dark(): glassRecipeDark.body else: glassRecipeLight.body),
        "High Contrast: the glass as it is"
  uiLook = lookClassic
  ui.theme = Classic

# ---- Harmony's chosen tab, dark enough to read ---------------------------------------------------

block:
  uiLook = lookHarmony
  for sc in [HarmonyLight, HarmonyDark, GlassLight, Dusk, Classic]:
    ui.theme = sc
    let c = flatChosen()
    check contrastOf(c, sc.window) >= 4.4,
          "the chosen tab's ink on the bar: " & $contrastOf(c, sc.window).round(2) & " to 1"
  check abs(contrastOf(color(0, 0, 0), color(255, 255, 255)) - 21.0) < 0.01, "black on white: 21 to 1"
  uiLook = lookClassic
  ui.theme = Classic

# ---- a phone list's edges fade ---------------------------------------------------------------------

block:
  let wasFade = fadeScrolling
  uiLook = lookHarmony
  ui.theme = HarmonyLight
  check fadingEdges() == phoneLook(), "fading edges: with a phone's look"
  fadeScrolling = false
  check not fadingEdges(), "...not when they are off"
  fadeScrolling = true
  # (drawn: a band of the window's color, strongest at the edge, the content under it)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    fill(rect(20, 20, 200, 200), color(0, 0, 0))
    scrollFade(rect(20, 20, 200, 200), 50, 400, color(255, 255, 255))
  run(2)
  let edge = px(120, 21) and 255
  let inside = px(120, 110) and 255
  let near = px(120, 214) and 255
  check edge > 150 and inside == 0 and near > 100,
        "faded at both edges, the middle as it was (" & $edge & ", " & $inside & ", " & $near & ")"
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    fill(rect(20, 20, 200, 200), color(0, 0, 0))
    scrollFade(rect(20, 20, 200, 200), 0, 400, color(255, 255, 255))
  run(2)
  check (px(120, 21) and 255) == 0 and (px(120, 214) and 255) > 100,
        "at the top: only the foot fades (there is nothing above)"
  # (kept with the appearance)
  var s: Settings
  fadeScrolling = false
  storeAppearance(s)
  check s["look.fade"] == "false", "kept with the look"
  fadeScrolling = true
  restoreAppearance(s)
  check not fadeScrolling, "...and read back"
  fadeScrolling = wasFade
  uiLook = lookClassic
  ui.theme = Classic

# ---- the system's font ---------------------------------------------------------------------------

block:
  check defaultUiFont == ufSystem, "an app's font: the system's, if it says nothing"
  check systemFontOff, "the tests: never the machine's own font (the pictures the same everywhere)"
  var f: UiFont
  check uiFontKey(ufSystem) == "system" and uiFontOfKey("system", f) and f == ufSystem,
        "the system font kept by name"
  check $ufSystem == "System", "its name in the list"
  # (Android's list of its fonts: its sans-serif family's files, a variable one's single file)
  let dir = getTempDir() / "retro-v092-fonts"
  createDir(dir)
  for n in ["Roboto-Regular.ttf", "Roboto-Italic.ttf", "Sans-Bold.ttf"]: writeFile(dir / n, "x")
  let xml = """<familyset><family name="serif"><font weight="400" style="normal">Serif.ttf</font></family>
<family name="sans-serif">
  <font weight="400" style="normal">Roboto-Regular.ttf
    <axis tag="wght" stylevalue="400" />
  </font>
  <font weight="700" style="normal">Roboto-Regular.ttf</font>
  <font weight="400" style="italic">Roboto-Italic.ttf</font>
</family></familyset>"""
  let a = androidFontsIn(xml, @["/nonexistent", dir])
  check a.regular == dir / "Roboto-Regular.ttf" and a.variable, "Android's font: one file with axes, variable"
  let b = androidFontsIn("""<family name="sans-serif"><font weight="400" style="normal">Roboto-Regular.ttf</font>
<font weight="700" style="normal">Sans-Bold.ttf</font><font weight="400" style="italic">../../etc/passwd</font>
</family>""", @[dir])
  check b.regular.len > 0 and b.bold == dir / "Sans-Bold.ttf" and not b.variable and b.italic == "",
        "...its cuts in their own files; a name with a way out of the folder not taken"
  check androidFontsIn("<family name=\"serif\"></family>", @[dir]).regular == "", "no sans-serif: nothing"
  removeDir(dir)

# ---- the image's view: the button up after a drag on it -------------------------------------------

block:
  let d = newDoc(80, 60, 0xFFFFFFFF'u32)
  var pv = PhotoView()
  var seen: seq[string]
  view = proc () =
    let ev = photoView(d, pv)
    if ev.pressed: seen.add "pressed"
    if ev.released: seen.add "released"
  run(2)
  down(100, 100)
  run(2)
  move(140, 130)
  run(2)
  up(140, 130)
  run(2)
  check "pressed" in seen and seen.count("released") == 1,
        "a press on the image and its release, each told once: " & $seen
  view = proc () = discard

# ---- arrows ---------------------------------------------------------------------------------------

proc near(p, q: (float, float); tol = 0.01): bool = hypot(p[0] - q[0], p[1] - q[1]) <= tol

proc inked(s: ShapeData; w = 400; h = 300): int =
  var px = newSeq[uint32](w * h)
  discard renderShape(s, px, w, h)
  for p in px:
    if (p shr 24) > 128: inc result

block:
  let a = (40.0, 240.0)
  let b = (340.0, 60.0)
  for r in ArrowRoute:
    var spec = defaultArrow()
    spec.route = r
    let sp = arrowRoute(spec, a, b)
    check sp.pts.len >= 2 and near(sp.pts[0].p, a) and near(sp.pts[^1].p, b),
          $r & ": from where the drag began to where it ended (" & $sp.pts.len & " points)"
    check inked(arrowShape(spec, a, b, 0xFF000000'u32)) > 300, $r & ": drawn"
  # (the ways' own shapes)
  var spec = defaultArrow()
  spec.route = arStep
  var sp = arrowRoute(spec, a, b)
  check sp.pts.len == 4 and sp.pts[1].p[1] == a[1] and sp.pts[2].p[1] == b[1] and
        sp.pts[1].p[0] == (a[0] + b[0]) / 2, "Step: along, across at half way, along"
  spec.tip = atUp
  sp = arrowRoute(spec, a, b)
  check sp.pts[^2].p[0] == b[0] and sp.pts[^1].p[1] < sp.pts[^2].p[1], "...its last part pointing up when asked"
  spec = defaultArrow()
  spec.route = arElbow
  sp = arrowRoute(spec, a, b)
  check sp.pts.len == 3 and sp.pts[1].p == (b[0], a[1]), "Elbow: along the longer way, then up to it"
  spec = defaultArrow()
  spec.route = arZigzag
  spec.zigs = 3
  sp = arrowRoute(spec, a, b)
  check sp.pts.len == 8, "Zigzag: four runs for three turns"
  spec = defaultArrow()
  spec.route = arBent
  spec.tipLength = 50
  sp = arrowRoute(spec, a, b)
  check sp.pts.len == 3 and near(sp.pts[1].p, (b[0] - 50, b[1])), "Bent: its last 50 pixels level"
  spec.keepAngle = true
  sp = arrowRoute(spec, a, b)
  let ang = radToDeg(arctan2(sp.pts[1].p[1] - a[1], sp.pts[1].p[0] - a[0]))
  check abs(ang / 45 - round(ang / 45)) < 1e-6, "...its first part at 45 degrees when asked (" & $ang & ")"
  spec = defaultArrow()
  spec.route = arArc
  spec.arcSweep = 180
  sp = arrowRoute(spec, (100.0, 150.0), (300.0, 150.0))
  var far = 0.0
  for q in sp.pts: far = max(far, abs(q.p[1] - 150))
  check abs(far - 100) < 0.5, "Arc of 180 degrees: a half circle, 100 out from a 200 line"
  spec.arcFlip = true
  let other = arrowRoute(spec, (100.0, 150.0), (300.0, 150.0))
  check other.pts[1].p[1] > 150 != (sp.pts[1].p[1] > 150), "...the other side when flipped"
  # (a loop: the line goes back over itself)
  spec = defaultArrow()
  spec.route = arLoop
  spec.curve = 0
  sp = arrowRoute(spec, (0.0, 200.0), (400.0, 200.0))
  var back = false
  for i in 1 ..< sp.pts.len:
    if sp.pts[i].p[0] < sp.pts[i - 1].p[0] - 1: back = true
  check back, "Loop: the line turns back on itself"
  spec.rings = 0
  sp = arrowRoute(spec, (0.0, 200.0), (400.0, 200.0))
  for i in 1 ..< sp.pts.len: back = back and sp.pts[i].p[0] >= sp.pts[i - 1].p[0] - 1e-6
  check back, "...and with no rings, it does not"

block:
  # (the head: its size, a gap, past the end; the ends drawn)
  var spec = defaultArrow()
  spec.width = 10
  let (ew, el) = headSize(spec)
  check ew == 4 and el == 4, "a head four widths across and along"
  spec.headScale = 50
  spec.headLength = 200
  check headSize(spec) == (2.0, 4.0), "...half the size, twice as long"
  spec.headScale = 100
  spec.headLength = 100
  spec.headAngle = 10
  check headSize(spec).endW > 4, "...its point opened by 10 degrees: wider"
  spec = defaultArrow()
  spec.keepLook = false
  spec.width = 20
  check abs(headSize(spec).endW * 20 - 16) < 1e-9, "not grown with the width: as for a width of 4"
  spec = defaultArrow()
  spec.gap = 20
  let s = arrowShape(spec, (0.0, 50.0), (200.0, 50.0), 0xFF000000'u32)
  check near(s.path.subs[0].pts[^1].p, (180.0, 50.0), 0.5), "a gap of 20 before what it points at"
  spec.gap = 0
  spec.tipBeyond = true
  let t = arrowShape(spec, (0.0, 50.0), (200.0, 50.0), 0xFF000000'u32)
  check t.path.subs[0].pts[^1].p[0] > 200 + 10, "the head past the end"
  spec = defaultArrow()
  spec.atStart = true
  let both = arrowShape(spec, (0.0, 50.0), (200.0, 50.0), 0xFF000000'u32)
  check both.startEnd == leArrow and both.endEnd == leArrow, "a head at both ends"
  spec.swapEnds()
  check spec.atStart and spec.atEnd, "...swapped: still both"
  spec.atStart = false
  spec.profile = apGrow
  spec.swapEnds()
  check spec.atStart and not spec.atEnd and spec.flipProfile, "swapped: the head at the start, the taper turned"
  check profileWidths(apGrow)[0].w < profileWidths(apGrow)[^1].w and
        profileWidths(apGrow, flip = true)[0].w > profileWidths(apGrow, flip = true)[^1].w and
        profileWidths(apGrow, flip = true)[0].t == 0, "a taper, and turned round"
  check profileWidths(apUniform).len == 0, "uniform: no width points"
  # (every head drawn, the four new ones among them, at either end)
  for e in LineEnd:
    if e == leNone: continue
    var sp = defaultArrow()
    sp.head = e
    sp.width = 6
    let sh = arrowShape(sp, (40.0, 150.0), (360.0, 150.0), 0xFF000000'u32)
    let plain = inked(arrowShape(ArrowSpec(route: arStraight, width: 6, headScale: 100, headLength: 100,
                                           headWidth: 100, keepLook: true), (40.0, 150.0), (360.0, 150.0),
                                 0xFF000000'u32))
    check inked(sh) != plain and endsPath(sh).subs.len >= 1, $e & ": drawn"
  var hollow = defaultArrow()
  hollow.head = leHollowArrow
  hollow.width = 4
  hollow.headScale = 300
  var px = newSeq[uint32](400 * 300)
  discard renderShape(arrowShape(hollow, (40.0, 150.0), (360.0, 150.0), 0xFF000000'u32), px, 400, 300)
  check (px[150 * 400 + 330] shr 24) < 60 and (px[150 * 400 + 356] shr 24) > 128,
        "Hollow Arrow: empty inside, its point drawn"

block:
  # (kept with the layer: read back, carried where the layer went)
  var spec = defaultArrow()
  spec.route = arLoop
  spec.profile = apLens
  spec.dashes = @[4.0, 2.0]
  spec.head = leRing
  let back = arrowSpecFrom(parseJson($spec.toJson))
  check $back.toJson == $spec.toJson, "every setting kept as JSON and read back"
  check arrowSpecFrom(parseJson("""{"width": 1e999, "rings": 99, "route": "Nowhere", "dashes": [1, "x"]}""")).rings == 6,
        "a damaged spec: each setting in its range"
  let a = (50.0, 200.0)
  let b = (250.0, 100.0)
  let s = arrowShape(spec, a, b, 0xFF000000'u32)
  let meta = arrowMeta(spec, a, b, @[], s.path)
  check meta.isArrowMeta and not "chart:x".isArrowMeta, "an arrow's layer known by its meta"
  var m = arrowFromMeta(meta, s.path)
  check m.ok and near(m.a, a) and near(m.b, b) and m.spec.route == arLoop, "found again where it was drawn"
  # (the layer moved by 30, 40; turned a quarter round and made twice as big)
  var moved = s.path.translated(30, 40)
  m = arrowFromMeta(meta, moved)
  check near(m.a, (80.0, 240.0), 1e-6) and near(m.b, (280.0, 140.0), 1e-6) and m.spec.route == arLoop,
        "moved: its ends where the layer went"
  var turned = s.path
  for sub in turned.subs.mitems:
    for q in sub.pts.mitems:
      proc tf(p: (float, float)): (float, float) = (100 - (p[1] - 100) * 2, 100 + (p[0] - 100) * 2)
      q.p = tf(q.p)
      q.inH = tf(q.inH)
      q.outH = tf(q.outH)
  m = arrowFromMeta(meta, turned)
  check m.ok and m.spec.route == arLoop and near(m.b, (100 - (100 - 100) * 2.0, 100 + (250 - 100) * 2.0), 1e-6) and
        abs(m.spec.width - spec.width * 2) < 1e-6, "turned and scaled: its ends with it, its width twice"
  # (a point of it moved by hand: an Any Line arrow along the path as it is, nothing lost)
  var edited = s.path
  edited.subs[0].pts[3].p[1] += 25
  m = arrowFromMeta(meta, edited)
  check m.ok and m.spec.route == arFree and m.free.len == edited.subs[0].pts.len and
        m.spec.gap == 0, "changed by hand: an Any Line arrow along it"
  let redrawn = arrowShape(m.spec, m.a, m.b, 0xFF000000'u32, m.free)
  check redrawn.path.subs[0].pts.len == edited.subs[0].pts.len and
        near(redrawn.path.subs[0].pts[3].p, edited.subs[0].pts[3].p, 1e-6), "...drawn again just so"
  check not arrowFromMeta("arrow:{not json", s.path).ok and not arrowFromMeta("arrow:{\"a\":[1e30,0]}", s.path).ok,
        "a damaged meta: not an arrow"
  # (any line: the points of a hand thinned, a curve through them)
  var pts: seq[(float, float)]
  for i in 0 .. 200: pts.add (i.float, 100 + 30 * sin(i.float / 20))
  let fl = freeLine(pts, 12)
  check fl.len in 14 .. 26 and near(fl[0].p, pts[0]) and near(fl[^1].p, pts[^1]), "a hand's line: about 12 pixels a point"
  check abs(arrowAngle((0.0, 0.0), (10.0, -10.0)) - 45) < 1e-9 and near(turnedTo((0.0, 0.0), (10.0, 0.0), 90), (0.0, -10.0), 1e-9),
        "where it points, and turned to point elsewhere"
  # (the presets: each drawn)
  for (n, p) in arrowPresets():
    var free: seq[PathPoint]
    if p.route == arFree: free = fl
    check inked(arrowShape(p, (40.0, 250.0), (360.0, 60.0), 0xFF000000'u32, free)) > 200, "preset " & n & ": drawn"

echo "v092 ok (", passed, " checks)"
