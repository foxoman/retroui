## 0.99.34's checks: what is under an overlay is not drawn again when it did not change; the memory's
## parts sampled rarely while the app is left alone.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils]
import retroui
import std/[math, os]
import retroui/[frameprof, shellparts, motion, canvas2d, svganim, svgimport, business, morecontrols]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0.99.34", W, H)

proc pixelsDrawn(frames: int): int =
  ## (the most pixels the CPU drew again in one of the last `frames` frames, as the profiler
  ## counted them)
  let fs = lastFrames()
  for f in fs[max(0, fs.len - frames) .. ^1]:
    for (name, v) in f.counters:
      if name == "CPU pixels drawn": result = max(result, int(v))

# ---- an overlay over a page: the page not drawn again ---------------------------------------------

block overlay:
  let page = newBitmap(W, H, 0xFF3070E0'u32)
  for y in 0 ..< H:
    for x in 0 ..< W: page.px[y * W + x] = 0xFF000000'u32 or uint32((x * 3 + y) and 255)
  var open = true
  var query = ""
  let items = @[PaletteItem(title: "New Tab"), PaletteItem(title: "History"), PaletteItem(title: "Settings")]
  view = proc () =
    drawBitmap(rect(0, 0, W, H), page)
    discard commandPalette(open, query, items)
  startTrace()
  run(30)
  query = "h"
  run(1)
  let drawn = pixelsDrawn(2)
  stopTrace()
  check drawn > 0 and drawn < W * H div 2,
        "a key typed in the palette over a page: only its part drawn again (" & $drawn & " of " &
        $(W * H) & " pixels)"

# ---- along a path, one shape into another --------------------------------------------------------

block paths:
  let square = @[(0.0, 0.0), (100.0, 0.0), (100.0, 100.0), (0.0, 100.0)]
  let half = pointAlong(square, 0.5, closed = true)
  check abs(half.x - 100) < 1e-6 and abs(half.y - 100) < 1e-6,
        "pointAlong: half way round a square is its far corner (" & $half.x & ", " & $half.y & ")"
  let q = pointAlong(square, 0.125, closed = true)
  check abs(q.x - 50) < 1e-6 and q.y == 0 and q.angle == 0, "...an eighth: half way along the top, going right"
  let down = pointAlong(square, 0.3, closed = true)
  check abs(down.angle - PI / 2) < 1e-6, "...on the right side the way is down (" & $down.angle & ")"
  var circle: seq[(float, float)]
  for k in 0 ..< 64: circle.add (50 + 50 * cos(float(k) / 64 * 2 * PI), 50 + 50 * sin(float(k) / 64 * 2 * PI))
  let m0 = morphPoints(square, circle, 0.0, 32)
  let m1 = morphPoints(square, circle, 1.0, 32)
  let mh = morphPoints(square, circle, 0.5, 32)
  check m0.len == 32 and m1.len == 32 and mh.len == 32, "morphPoints: both brought to 32 points"
  var onCircle = true
  for p in m1:
    if abs(hypot(p[0] - 50, p[1] - 50) - 50) > 0.5: onCircle = false
  check onCircle, "...at 1 every point on the circle"
  var between = true
  for i in 0 ..< 32:
    let d = hypot(mh[i][0] - 50, mh[i][1] - 50)
    if d < 45 or d > 72: between = false
  check between, "...half way between the square and the circle"
  let path = newPath2D("M 0 0 L 200 0")
  check abs(pointAlong(path, 0.25).x - 50) < 1e-6, "pointAlong a Path2D: a quarter of a 200 line is at 50"
  let curvy = newPath2D("M 0 0 C 50 -40, 150 -40, 200 0")
  let lines = pathPoints(curvy)
  check lines.len == 1 and lines[0].len > 4, "pathPoints: a curve made into short lines (" & $lines[0].len & ")"
  let mp = morphPath(newPath2D("M 0 0 L 100 0 L 100 100 L 0 100 Z"),
                     newPath2D("M 50 0 L 100 100 L 0 100 Z"), 1.0, 24)
  let ml = pathPoints(mp)
  check ml.len == 1 and ml[0].len >= 24, "morphPath: a square into a triangle, a path of lines"
  # moving along it with time: at its start, then on its way, frames asked while it moves
  var p0, p1: PathPosition
  view = proc () = p0 = alongPath(square, ms = 400, closed = true, key = "dot")
  run(1)
  let first = p0
  sleep(120)
  run(1)
  p1 = p0
  check first.x < 30 and first.y == 0 and (p1.x > first.x or p1.y > 0),
        "alongPath: it starts at the start and moves on as time goes (" & $first.x & " -> " & $p1.x & ", " &
        $p1.y & ")"
  view = proc () = discard

# ---- SVG animation ------------------------------------------------------------------------------

block svgAnim:
  const Svg = """<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100">
    <rect id="mover" x="0" y="0" width="10" height="10" fill="#ff0000">
      <animate attributeName="x" from="0" to="80" dur="1s" repeatCount="indefinite"/>
      <animate attributeName="fill" values="#ff0000;#0000ff" dur="1s" fill="freeze"/>
    </rect>
    <rect x="40" y="40" width="20" height="4" fill="#00ff00">
      <animateTransform attributeName="transform" type="rotate" from="0 50 42" to="90 50 42" dur="2s" fill="freeze"/>
    </rect>
    <circle r="3" fill="#000000"><animateMotion path="M 10 90 L 90 90" dur="1s" fill="freeze"/></circle>
    <rect x="80" y="0" width="10" height="10" fill="#ffffff" visibility="hidden">
      <set attributeName="visibility" to="visible" begin="0.5s"/>
    </rect>
    <rect x="0" y="20" width="5" height="5"><animate attributeName="x" to="50" dur="1s" begin="mover.click"/></rect>
  </svg>"""
  let a = parseSvgAnimation(Svg)
  check a != nil and a.duration == Inf, "an SVG's SMIL animation read (one repeats for ever)"
  check parseSvgAnimation("""<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"/>""") == nil,
        "...a still one: none"
  proc at(t: float): Bitmap = rasterizeSvg(svgFrame(a, t), 100, 100)
  proc px(b: Bitmap; x, y: int): uint32 = b.px[y * b.w + x]
  let b0 = at(0)
  let bh = at(0.5)
  check (px(b0, 5, 5) and 0xFFFFFF) == 0xFF0000 and (px(bh, 45, 5) shr 24) > 200 and (px(bh, 5, 5) shr 24) == 0,
        "animate x: from 0 to 80 in a second -- half way at 40"
  let c = px(bh, 45, 5)
  check int((c shr 16) and 255) in 100 .. 160 and int(c and 255) in 100 .. 160, "animate fill: half way from red to blue"
  check (px(at(1.5), 45, 5) and 0xFFFFFF) == 0x0000FF and (px(at(1.0), 5, 5) shr 24) > 200,
        "...frozen at its end: blue; the x repeating: back at 0 after a second"
  check (px(at(2.5), 49, 50) and 0xFFFFFF) == 0x00FF00 and (px(at(2.5), 57, 42) shr 24) == 0 and
        (px(b0, 57, 42) and 0xFFFFFF) == 0x00FF00,
        "animateTransform: the bar turned a quarter about its middle, upright"
  check (px(at(1.0), 90, 90) shr 24) > 200 and (px(b0, 10, 90) shr 24) > 200 and (px(at(1.0), 10, 90) shr 24) == 0,
        "animateMotion: along its path from one end to the other"
  check (px(b0, 85, 5) shr 24) == 0 and (px(at(0.6), 85, 5) shr 24) > 200, "set: shown from half a second on"
  check (px(at(0.9), 2, 22) shr 24) > 200, "an animation begun by a click: not played, the shape where it is"
  fakeDriver()
  var where: Rect
  view = proc () = where = svgAnimation(a, 100, 100)
  run(2)
  check where.w == 100 and ui.wakeAt > 0, "svgAnimation in the layout: frames asked while it plays"
  setSmoothScrolling(false)
  run(3)
  check ui.wakeAt == 0, "...less movement asked: its first frame, none asked"
  setSmoothScrolling(true)
  view = proc () = discard

# ---- the newer looks' calendar and timeline (the looks' audit) -------------------------------------

block looksAudit:
  var day = date(2026, 10, 14)
  var cal: Rect
  view = proc () =
    fill(rect(0, 0, W, H), ui.theme.window)
    calendar(day)
    cal = ui.lastRect
    timeline([("09:00", "Placed", ""), ("11:30", "Packed", "")], 1)
  proc px(x, y: int): uint32 = pixels[y * W + x] and 0xFFFFFF'u32
  proc rgbOf(c: Color): uint32 = (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)
  for lk in [lookClassic, lookGlass, lookHarmony]:
    uiLook = lk
    ui.theme = lookSchemes(lk).light
    invalidate()
    run(3)
    # (the 14th: find the picked day's colour, then its cell's corner)
    let sel = rgbOf(ui.theme.select)
    var x0, y0 = -1
    var x1, y1 = -1
    for y in cal.y + cal.h div 3 ..< cal.y + cal.h:
      for x in cal.x ..< cal.x + cal.w:
        if px(x, y) == sel:
          if x0 < 0 or x < x0: x0 = x
          if y0 < 0: y0 = y
          x1 = max(x1, x)
          y1 = max(y1, y)
    check x0 >= 0, $lk & ": the picked day drawn in the highlight"
    let cx = (x0 + x1) div 2
    let cy = (y0 + y1) div 2
    if lk == lookClassic:
      check px(x0 + 2, y0 + 2) == sel and px(x1 - 2, y1 - 2) == sel, "Classic: the picked day a square of the highlight"
    else:
      check px(x0 + 2, y0 + 2) != sel and px(x1 - 2, y1 - 2) != sel and px(cx, y0 + 3) == sel,
            $lk & ": the picked day a disc of the highlight, its corners not (0.99.34)"
  uiLook = lookClassic
  ui.theme = Classic
  view = nil

echo "test_v09934: ", passed, " checks passed"
