## Random pictures, frame after frame (0.99.60): panels that scroll, glass, masks, fades, layers, shadows, turned
## and stretched photos, text in both scripts, what keeps its sides -- changed a little each frame, as an app does.
## Two things hold whatever comes: the window as it was drawn in part is the window drawn whole at that moment, to the
## pixel, and the graphics card's window is the processor's, soft edges aside. At scales of 1, 2 and 3, left to right
## and right to left; by the processor, OpenGL, or the backend $RETRO_TEST_GPU_API names -- Vulkan upright, and turned
## as a phone held on its side. (0.99.59's bugs -- a pass given numbers of the pass before, a clip moved and not
## turned -- were years of single tests away; they are one random scene.)
##
## SCENES_SEED=n one history (the number a failure names, or the hundreds of it: at every scale, both ways), SCENES_COUNT=n more of them (SCENES_FROM=n: from there), SCENES_STEPS=n longer, SCENES_ONLY=cpu|gpu,
## SCENES_KINDS="kGlass kMask" mostly those, SCENES_OFF=n shades apart allowed, SCENES_DUMP=path the frames that differ (PPM).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, random, strutils, math]
import retroui
import retroui/uirelays/[eglload, screen]
when not defined(wasm): import retroui/vulkan
import retroui/gpubackend
import harness

gpuPassesWait = true       # (a pass of the card's waited for: with none kept from a run before, the glass is drawn the cheaper way till it is made)

type
  Kind = enum
    kFill, kGradient, kRound, kFrame, kShadow, kShaded, kText, kArabic, kDisc, kRing, kArc, kPoly, kLine, kThin, kPhoto,
    kPart, kTurned, kMesh, kRoundPhoto, kChecker, kDots, kOutlined, kCells, kAnts, kGlass, kMask, kFade, kLayer, kClip,
    kSides, kIcon, kBox, kStill
  Op = object
    kind: Kind
    r: Rect
    a, b: Color
    k: float
    n: int
    inside: seq[Op]              # (a mask's, a fade's, a clip's, a layer's)
  Scene = object
    ops: seq[Op]                 # (over the panels)
    rows: seq[Op]                # (in the first panel, each in a row of its own)
    y1, y2: int                  # (the panels' scrolling)
    ground: Color

const Words = ["Muscat", "Rates 86%", "A longer line of words", "12:30", "Wi-Fi", "Sohar, Oman"]
const Kalimat = ["مسقط", "الأسعار 86%", "سطر أطول من الكلمات", "صحار"]

let only = getEnv("SCENES_KINDS").splitWhitespace       # ("kGlass kMask": mostly those)
var
  rnd = initRand(1)
  scene: Scene
  uw, uh = 0                     # (the window in units)
  photo, sheet: Bitmap
  steps = 0

proc any(lo, hi: int): int = (if hi <= lo: lo else: lo + rnd.rand(hi - lo))
proc shade(alpha = true): Color =
  result = color(uint8(rnd.rand(255)), uint8(rnd.rand(255)), uint8(rnd.rand(255)))
  if alpha and rnd.rand(2) == 0: result = withAlpha(result, any(40, 230))
proc place(w = 200, h = 120): Rect =
  let r = rect(any(-20, uw - 10), any(-20, uh - 10), any(4, w), any(4, h))
  r

proc newOp(depth = 0): Op =
  result.kind = Kind(rnd.rand(ord(high(Kind))))
  if only.len > 0 and rnd.rand(3) > 0: result.kind = parseEnum[Kind](only[rnd.rand(only.high)])
  if depth > 1 and result.kind in {kMask, kFade, kLayer, kClip, kSides, kGlass}: result.kind = kRound
  result.r = place()
  result.a = shade()
  result.b = shade(false)
  result.k = rnd.rand(1.0)
  result.n = rnd.rand(1000)
  if result.kind in {kMask, kFade, kLayer, kClip, kSides}:
    for _ in 0 ..< any(1, 4):
      var o = newOp(depth + 1)
      o.r = rect(result.r.x + any(-10, result.r.w), result.r.y + any(-10, result.r.h), any(4, 90), any(4, 60))
      result.inside.add o
  if result.kind == kGlass: result.r = rect(any(0, uw - 60), any(0, uh - 50), any(30, 180), any(24, 110))

proc draw(o: Op)
proc drawAll(ops: seq[Op]) =
  for o in ops: draw(o)

proc draw(o: Op) =
  let r = o.r
  let (cx, cy) = (float(r.x) + float(r.w) / 2, float(r.y) + float(r.h) / 2)
  let rad = o.k * float(min(r.w, r.h)) / 2
  case o.kind
  of kFill: fill(r, o.a)
  of kGradient: gradientFill(r, o.b, o.a, rad)
  of kRound: roundRect(r, rad, o.a, smooth = o.n mod 2 == 0)
  of kFrame: roundFrame(r, rad, 0.6 + o.k * 4, o.a)
  of kShadow: softRoundRect(r, rad, 2 + o.k * 16, withAlpha(o.b, 120), hollow = o.n mod 4 == 0)
  of kShaded: roundRectShaded(r, rad, o.a, o.b)
  of kText: text(r.x, r.y, Words[o.n mod Words.len], o.b, style(bold = o.n mod 3 == 0, italic = o.n mod 7 == 0, size = 0.7 + o.k * 1.8))
  of kArabic: text(r.x, r.y, Kalimat[o.n mod Kalimat.len], o.a, style(bold = o.n mod 3 == 0, size = 0.8 + o.k * 1.5))
  of kDisc: disc(cx, cy, rad + 1, o.a)
  of kRing: ring(cx, cy, rad + 3, 1 + o.k * 5, o.a)
  of kArc: arc(cx, cy, rad + 5, o.k * 6, o.k * 6 + 1 + float(o.n mod 5), 2 + o.k * 6, o.b, o.n mod 2 == 0)
  of kPoly:
    polygon([(float(r.x), float(r.y) + o.k * float(r.h)), (float(r.x + r.w), float(r.y)), (cx + o.k * 9, float(r.y + r.h)),
             (float(r.x) + 3, float(r.y + r.h) - 5)], o.a)
  of kLine: thickLine(float(r.x), float(r.y), float(r.x + r.w), float(r.y + r.h), 0.8 + o.k * 5, o.a)
  of kThin: line(r.x, r.y, r.x + r.w, r.y + (if o.n mod 2 == 0: 0 else: r.h), o.b)
  of kPhoto: drawBitmap(r, photo)
  of kPart: drawBitmapPart(sheet, rect((o.n mod 4) * 16, 0, 16, 16), cx, cy, float(r.w), float(r.h), o.k * 3, 60 + o.n mod 196,
                           flipX = o.n mod 2 == 0, flipY = o.n mod 3 == 0)
  of kTurned: drawBitmapTurned(photo, cx, cy, float(r.w), float(r.h), o.k * 6, 80 + o.n mod 176)
  of kMesh:
    var pos: seq[(float, float)]
    for y in 0 .. 2:
      for x in 0 .. 2:
        pos.add (float(r.x) + float(x * r.w) / 2 + float((o.n * (x + 3 * y)) mod 9), float(r.y) + float(y * r.h) / 2)
    drawBitmapMesh(photo, 2, 2, pos)
  of kRoundPhoto: drawBitmap(r, photo, rad)
  of kChecker: checker(r, o.b)
  of kDots: dots(r, o.b)
  of kOutlined: textOutlined(r.x, r.y, Words[o.n mod Words.len], o.b, color(o.a.r, o.a.g, o.a.b), style(bold = true, size = 1 + o.k * 1.5))
  of kCells: textCells(r.x, r.y, "cells 0123", o.b, style(mono = true), 9)
  of kAnts: marchingAnts(r, [[2'i32, 2, int32(r.w - 2), 2], [2'i32, 2, 2, int32(r.h - 2)]], o.n)
  of kGlass:
    backdropBlur(r, 3 + o.n mod 14, withAlpha(o.b, 30 + o.n mod 90), rad, lens = (if o.n mod 3 == 0: 6 else: 0))
  of kMask:
    masked(r, max(1.0, rad)): drawAll(o.inside)
  of kFade:
    faded(30 + o.n mod 200): drawAll(o.inside)
  of kLayer:
    pushLayer(1)
    drawAll(o.inside)
    popLayer()
  of kClip:
    pushClip(r)
    drawAll(o.inside)
    popClip()
  of kSides:
    beginKeepSides(r)
    drawAll(o.inside)
    endKeepSides()
  of kIcon: pixelIconAt(rect(r.x, r.y, 16, 16), pixelIconChar(o.n mod 40), disabled = o.n mod 5 == 0)
  of kBox: box(r, o.a, 1 + o.n mod 4)
  of kStill: unmirrored(r): thickLine(float(r.x), float(r.y), cx, float(r.y + r.h), 2, o.a)

view = proc () =
  fill(rect(0, 0, uw, uh), scene.ground)
  text(4, 2, "Scene", color(20, 20, 20))
  space(18)
  row([-1, -1]):
    panel(uh * 2 div 3):
      panelScrollTo(scene.y1)
      for i, o in scene.rows:
        let r = place(0, 34, fill = true)
        var q = o
        # (drawn where its row is, a little past it at times)
        q.r = rect(r.x + max(0, o.r.x mod max(1, r.w)), r.y + o.r.y mod 12, min(o.r.w, 90), min(o.r.h, 38))
        for c in q.inside.mitems: c.r = rect(q.r.x + (c.n mod 40), q.r.y + (c.n mod 9), min(c.r.w, 60), min(c.r.h, 26))
        fill(rect(r.x, r.y, r.w, 1), color(200, 205, 215))
        text(r.x + 2, r.y + 3, "Row " & $i, color(30, 40, 70))
        draw(q)
    panel(uh * 2 div 3):
      panelScrollTo(scene.y2)
      for i in 0 ..< 40:
        if i mod 6 == 5: discard button("Press " & $i)
        else: label Words[i mod Words.len] & " " & $i & " " & Kalimat[i mod Kalimat.len]
  drawAll(scene.ops)

proc newScene() =
  scene = Scene(ground: shade(false))
  for _ in 0 ..< any(2, 9): scene.ops.add newOp()
  for _ in 0 ..< any(10, 26):
    var o = newOp()
    if o.kind in {kLayer, kGlass}: o.kind = kRound
    scene.rows.add o

proc touch(o: var Op): string =
  ## (one of its numbers a little other: a color fading, a corner or a line growing, a value, a side)
  case rnd.rand(7)
  of 0:
    o.a = withAlpha(o.a, max(2, int(o.a.a) - any(1, 9)))
    "its color a little clearer"
  of 1:
    o.a = color(uint8((int(o.a.r) + any(1, 5)) and 255), o.a.g, uint8((int(o.a.b) + 3) and 255), o.a.a)
    "its color a little other"
  of 2:
    o.b = color(o.b.r, uint8((int(o.b.g) + any(1, 5)) and 255), o.b.b, o.b.a)
    "its second color a little other"
  of 3:
    o.k = clamp(o.k + float(any(-3, 3)) / 40, 0.0, 1.0)
    "its corners"
  of 4:
    o.n = (o.n + 1) mod 1000
    "its number"
  of 5:
    o.r.w = max(4, o.r.w + any(-3, 3))
    "its width"
  of 6:
    o.r.h = max(4, o.r.h + any(-3, 3))
    "its height"
  else:
    if o.inside.len > 0: "in it: " & touch(o.inside[rnd.rand(o.inside.high)])
    else:
      o.r.x += 1
      "one to the right"

proc change(): string =
  ## (what an app changes from one frame to the next)
  case rnd.rand(17)
  of 12, 13, 14, 15:
    if scene.ops.len > 0:
      let i = rnd.rand(scene.ops.high)
      "a " & $scene.ops[i].kind & ", " & touch(scene.ops[i])
    else: "nothing"
  of 16, 17:
    let i = rnd.rand(scene.rows.high)
    "row " & $i & "'s " & $scene.rows[i].kind & ", " & touch(scene.rows[i])
  of 0, 1, 2:
    scene.y1 = max(0, scene.y1 + any(-60, 90)); "the first panel at " & $scene.y1
  of 3:
    scene.y2 = max(0, scene.y2 + any(-60, 90)); "the second panel at " & $scene.y2
  of 4:
    if scene.ops.len > 0:
      let i = rnd.rand(scene.ops.high)
      scene.ops[i].r.x += any(-12, 12)
      scene.ops[i].r.y += any(-12, 12)
      "a " & $scene.ops[i].kind & " moved"
    else: "nothing"
  of 5:
    if scene.ops.len > 0:
      let i = rnd.rand(scene.ops.high)
      scene.ops[i].a = shade()
      "a " & $scene.ops[i].kind & " of another color"
    else: "nothing"
  of 6:
    let o = newOp()
    scene.ops.add o
    "a " & $o.kind & " more"
  of 7:
    if scene.ops.len > 1:
      let i = rnd.rand(scene.ops.high)
      let k = scene.ops[i].kind
      scene.ops.delete(i)
      "a " & $k & " less"
    else: "nothing"
  of 8:
    let i = rnd.rand(scene.rows.high)
    scene.rows[i].n = rnd.rand(1000)
    scene.rows[i].b = shade(false)
    "row " & $i & "'s " & $scene.rows[i].kind & " another"
  of 9:
    let r = rect(any(0, 40), any(0, 40), any(1, 8), any(1, 8))
    let c = 0xFF000000'u32 or uint32(rnd.rand(0xFFFFFF))
    for y in r.y ..< min(photo.h, r.y + r.h):
      for x in r.x ..< min(photo.w, r.x + r.w): photo.px[y * photo.w + x] = c
    photo.changed(r)
    "a part of the photo"
  of 10:
    if scene.ops.len > 1:
      swap(scene.ops[0], scene.ops[^1])
      "two of them, the other over the one"
    else: "nothing"
  else: "nothing"

var failed = 0

proc shown(): seq[uint32] = (if drawnWithGpu(): gpuSnapshot() else: pixels)

proc dump(name: string; p: seq[uint32]) =
  let at = getEnv("SCENES_DUMP")
  if at.len == 0 or failed > 0: return        # (the first of them)
  var s = "P6\n" & $W & " " & $H & "\n255\n"
  for v in p:
    s.add chr(int((v shr 16) and 255))
    s.add chr(int((v shr 8) and 255))
    s.add chr(int(v and 255))
  writeFile(at & "-" & name & ".ppm", s)

proc apart(a, b: seq[uint32]; by: int): tuple[n, first, worst: int] =
  result.first = -1
  if a.len != b.len: return (max(a.len, b.len), 0, 255)
  for i in 0 ..< a.len:
    if a[i] == b[i]: continue
    var d = 0
    for sh in [0, 8, 16]: d = max(d, abs(int((a[i] shr sh) and 255) - int((b[i] shr sh) and 255)))
    result.worst = max(result.worst, d)
    if d > by:
      inc result.n
      if result.first < 0: result.first = i

const TossMost = 8
proc tossed(a, b: uint32; roundA, roundB: array[4, uint32]): bool =
  ## (0.99.63) An edge that goes through a pixel's very middle gives it to one side or the other, by the last bit of a number,
  ## and a picture of a part begins at another corner: each picture has there what lies beside it in the other one. The
  ## graphics card's alone, a handful in a picture.
  proc near(p, q: uint32): bool =
    for sh in [0, 8, 16]:
      if abs(int((p shr sh) and 255) - int((q shr sh) and 255)) > 12: return false
    true
  var (left, right) = (false, false)
  for k in 0 .. 3:
    left = left or near(a, roundB[k])
    right = right or near(b, roundA[k])
  left and right

proc fail(what: string) =
  inc failed
  echo "FAILED: ", what

let off = parseInt(getEnv("SCENES_OFF", "2"))     # (a shade or two where a picture's or a light's steps begin elsewhere)
let apartBy = parseInt(getEnv("SCENES_BY", "48"))        # (the graphics card's: this many shades apart ...
let apartMost = parseInt(getEnv("SCENES_MOST", "60"))   # ... in this many pixels, soft edges)
var gpuMode = gmCpu

var pictured = 0
proc inPictures(where: string): bool =
  ## (0.99.61, `pictureOnGpu`) What lies over the panels, made into a picture of a part of the window: its pixels are the
  ## window's there; at half its size each is the mean of the four it stands for. In parts of some hundred pixels.
  let was = view
  defer: view = was
  view = proc () =
    fill(rect(0, 0, uw, uh), scene.ground)
    drawAll(scene.ops)
  let page = view
  proc frame(): seq[uint32] =
    ticks -= 32
    invalidate()
    run(1)
    shown()
  let live = frame()
  # (even places: a half's four pixels are the window's own)
  let area = rect(any(0, uw div 4) * 2, any(0, uh div 4) * 2, any(8, uw div 5) * 2, any(8, uh div 5) * 2)
  gpuPicturePart = any(60, 400)
  defer: gpuPicturePart = 1024
  for half in [false, true]:
    let b = pictureOnGpu(page, area = area, scale = (if half: 0.5 else: 1.0))
    if b == nil:
      fail where & ": no picture of " & $area & (if half: " at half its size" else: "")
      return false
    view = proc () =
      fill(rect(0, 0, uw, uh), color(0, 0, 0))
      # (its pixels one for one: drawn in units, a half of an odd scale is none)
      drawBitmap(rect(0, 0, area.w, area.h), b)
    let got = frame()
    let s = max(1, pxScale)
    let (ax, bx) = (onScreenRect(area).x * s, onScreenRect(rect(0, 0, area.w, area.h)).x * s)
    var n, worst, all, tosses = 0
    var sums: seq[array[3, int]]          # (blocks of eight by eight: each one's colours, there and here, summed up)
    let bw = area.w * s div 8 + 1
    sums.setLen(bw * (area.h * s div 8 + 1))
    for y in 0 ..< area.h * s:
      for x in 0 ..< area.w * s:
        let i = (area.y * s + y) * W + ax + x
        if bx + x >= W or y >= H or ax + x >= W or i >= live.len: continue
        var d = 0
        for c, sh in [0, 8, 16]:
          let e = int((got[y * W + bx + x] shr sh) and 255) - int((live[i] shr sh) and 255)
          d = max(d, abs(e))
          sums[y div 8 * bw + x div 8][c] += e
        inc all
        if d > off + 4:
          template there(dx, dy: int): uint32 = got[clamp(y + dy, 0, H - 1) * W + clamp(bx + x + dx, 0, W - 1)]
          template here(dx, dy: int): uint32 = live[clamp(area.y * s + y + dy, 0, H - 1) * W + clamp(ax + x + dx, 0, W - 1)]
          if not half and tosses < TossMost and
             tossed(there(0, 0), here(0, 0), [there(-1, 0), there(1, 0), there(0, -1), there(0, 1)],
                    [here(-1, 0), here(1, 0), here(0, -1), here(0, 1)]):
            inc tosses
            continue
          inc n
        worst = max(worst, d)
    gpuLetGo(b)
    # (made small and shown large again: soft, but the same picture on the whole)
    var sum = 0
    for b in sums: sum += max(abs(b[0]), max(abs(b[1]), abs(b[2])))
    if (not half and n > 0) or (half and sum > all * 5):
      dump("picture", got)
      dump("live", live)
      fail where & ": " & (if half: "at half its size " else: "") & "the picture of " & $area & " is not the window's there: " &
           (if half: $(sum div max(1, all)) & " shades apart in the mean" else: $n & " pixels, by " & $worst)
      return false
    view = page
  inc pictured
  true

proc play(seed, stepCount: int; name: string) =
  rnd = initRand(seed)
  photo = newBitmap(48, 48)
  for y in 0 ..< 48:
    for x in 0 ..< 48: photo.px[y * 48 + x] = 0xFF000000'u32 or uint32(x * 5) shl 16 or uint32(y * 5) shl 8 or 0x40
  photo.changed()
  sheet = newBitmap(64, 16)
  for y in 0 ..< 16:
    for x in 0 ..< 64:
      let inside = (x mod 16 - 8) * (x mod 16 - 8) + (y - 8) * (y - 8) < 50
      sheet.px[y * 64 + x] = if inside: 0xFF000000'u32 or uint32((x div 16 + 1) * 60) shl 16 or uint32(y * 14) else: 0
  sheet.changed()
  newScene()
  invalidate()
  run(2)
  var last = "the first frame"
  for step in 0 .. stepCount:
    let where = name & ", seed " & $seed & ", step " & $step & " (" & last & ")"
    let drawn = shown()
    ticks -= 32
    invalidate()
    run(1)
    let whole = shown()
    let d = apart(drawn, whole, off)
    var tosses = 0
    if gpuMode == gmGpu and d.n in 1 .. TossMost:
      for i in W ..< drawn.len - W:
        if drawn[i] != whole[i] and
           tossed(drawn[i], whole[i], [drawn[i - 1], drawn[i + 1], drawn[i - W], drawn[i + W]],
                  [whole[i - 1], whole[i + 1], whole[i - W], whole[i + W]]): inc tosses
    if d.n > tosses:
      dump("part", drawn)
      dump("whole", whole)
      fail where & ": drawn in part differs from drawn whole, " & $d.n & " pixels, the first at " & $(d.first mod W) & "," &
           $(d.first div W) & ", by " & $d.worst
      return
    if gpuMode == gmCpu and drawnWithGpu():
      fail where & ": the graphics card drew what the processor was asked for"
      return
    if gpuMode == gmGpu and step mod 5 == 0:
      if not drawnWithGpu():
        fail where & ": the graphics card does not draw any more"
        return
      # (the same moment by the processor: soft edges a little apart, nothing else)
      setGpuMode(gmCpu)
      ticks -= 32
      invalidate()
      run(1)
      let cpu = shown()
      setGpuMode(gmGpu)
      ticks -= 32
      invalidate()
      run(1)
      let e = apart(whole, cpu, apartBy)
      if e.n > apartMost:
        dump("gpu", whole)
        dump("cpu", cpu)
        fail where & ": the graphics card's differs from the processor's, " & $e.n & " pixels, the first at " &
             $(e.first mod W) & "," & $(e.first div W)
        return
      if step mod 10 == 0 and not inPictures(where): return
    inc steps
    last = change()
    run(1)

# ---- right to left is the mirror ----------------------------------------------------------------
# (0.99.60: a page of shapes with no side of their own, drawn right to left, is the page left to right turned over: what
# is worked out from what is under a pane or in a mask's corner must look where it is drawn, not where the app put it)
const NoSide = {kFill, kGradient, kRound, kFrame, kShadow, kShaded, kDisc, kRing, kPoly, kLine, kGlass, kMask, kFade, kLayer, kClip, kBox}
proc sided(o: Op): bool =
  if o.kind notin NoSide: return true
  for q in o.inside:
    if sided(q): return true

proc mirrored(seed: int; name: string) =
  rnd = initRand(seed)
  newScene()
  var kept: seq[Op]
  while kept.len < 14:
    let o = newOp()
    if not sided(o): kept.add o
  scene.ops = kept
  let was = view
  view = proc () =
    fill(rect(0, 0, uw, uh), scene.ground)
    drawAll(scene.ops)
  var pics: array[2, seq[uint32]]
  for rtl in [false, true]:
    setRightToLeft(rtl)
    invalidate()
    run(1)
    pics[ord(rtl)] = shown()
  setRightToLeft(false)
  view = was
  var over = pics[0]
  for y in 0 ..< H:
    for x in 0 ..< W: over[y * W + x] = pics[0][y * W + W - 1 - x]
  let e = apart(over, pics[1], 40)
  if e.n > 60:
    dump("ltr", over)
    dump("rtl", pics[1])
    fail name & ", seed " & $seed & ": right to left is not left to right turned over, " & $e.n & " pixels, the first at " &
         $(e.first mod W) & "," & $(e.first div W) & ", by " & $e.worst

# ---- who draws ------------------------------------------------------------------------------------
putEnv("RETRO_GPU", "1")                 # (llvmpipe counts: it is what there is here)
fakeDriver()
themeFade = 0
setSmoothScrolling(false)
var egl: Egl
var haveGl, eglOpen = false
when not defined(wasm):
  if directGpu:
    windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] = ("", nil, nil)
  elif getEnv("SCENES_ONLY") != "cpu" and egl.openOffscreen(W, H):
    haveGl = true
    eglOpen = true
    eglload.current = egl
    gpuRelays = GpuRelays(
      startGpu: proc (): bool =
        if not eglOpen:
          eglOpen = egl.openOffscreen(W, H)
          eglload.current = egl
        eglOpen,
      stopGpu: proc () =               # (closed, as a window's is)
        if eglOpen: egl.close()
        eglOpen = false,
      swapGpu: proc (): bool = true,
      gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
      gpuIsEs: proc (): bool = true,
      gpuGeneration: proc (): int = 0,
      gpuReady: proc (): bool = true,
      gpuBufferAge: proc (): int = 1,
      swapGpuDamage: proc (rects: openArray[Rect]): bool = true)
let canGpu = haveGl or directGpu
let one = parseInt(getEnv("SCENES_SEED", "0"))
let seeds = if one > 0: @[if one >= 100: one div 100 else: one]
            else: (var s: seq[int]; for i in parseInt(getEnv("SCENES_FROM", "1")) .. parseInt(getEnv("SCENES_COUNT", "3")): s.add i; s)
let count = parseInt(getEnv("SCENES_STEPS", "24"))
let mirrors = parseInt(getEnv("SCENES_MIRRORS", (if one > 0: "0" else: "8")))
let ways = if getEnv("SCENES_ONLY") == "gpu": @[gmGpu] elif canGpu: @[gmCpu, gmGpu] else: @[gmCpu]

for way in ways:
  for scale in 1 .. 3:
    gpuMode = way
    setGpuMode(way)
    startApp("scenes", W, H, zoom = scale)
    setGpuMode(way)                      # (after the start: it reads $RETRO_GPU)
    (uw, uh) = (W div scale, H div scale)
    for rtl in [false, true]:
      setRightToLeft(rtl)
      for seed in seeds:
        if one >= 100 and one mod 100 != scale * 10 + ord(rtl): continue
        let turns = if way == gmGpu and getEnv("RETRO_TEST_GPU_API") == "vulkan": @["0", "1", "2", "3", "upright"] else: @["0"]
        # (each history by one turn of the screen: over the histories, all of them)
        let turn = turns[(seed + scale) mod turns.len]
        if turn == "upright": putEnv("RETRO_VULKAN_UPRIGHT", "1") else: putEnv("RETRO_VULKAN_TURN", turn)
        if turns.len > 1:
          setGpuMode(gmCpu)
          setGpuMode(gmGpu)
        play(seed * 100 + scale * 10 + ord(rtl), count, $way & ", scale " & $scale & (if rtl: ", right to left" else: "") &
             (if turns.len > 1: ", turn " & turn else: ""))
        delEnv("RETRO_VULKAN_UPRIGHT")
        delEnv("RETRO_VULKAN_TURN")
      setRightToLeft(false)
    if W mod scale == 0:                 # (at three times a column of the window is nobody's: a blur takes it in)
      for seed in 1 .. mirrors: mirrored(seed * 100 + scale * 10, $way & ", scale " & $scale)

if failed > 0:
  echo "test_scenes: ", failed, " histories failed"
  quit 1
echo "test_scenes: ", steps, " frames, each the frame drawn whole", (if canGpu: "; the graphics card's (" & gpuDescription() & ") as the processor's; " & $pictured & " of them made into pictures" else: "")
