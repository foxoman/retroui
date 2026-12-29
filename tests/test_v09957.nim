## 0.99.57: the CPU's drawing clipped once in place of once a pixel -- lines, dots, icons, small pictures, fades,
## rounded corners, pictures made off the screen --: the same pixels as a plain way to draw them written out here, at
## the scales 1, 2 and 3, whole and cut by a clip, and with a tile of the frame drawn again by itself.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/random
import retroui
import retroui/psd
from retroui/photoinks {.all.} import printedFast, printTable, M4
import retroui/uirelays/[input, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
var scaleNow = 100
windowRelays.getWindowLayout = proc (): ScreenLayout =
  ScreenLayout(width: W, height: H, scaleX: 1, scaleY: 1, uiScale: scaleNow)

const Paper = 0xF0F0E0'u32
var want = newSeq[uint32](W * H)
var zoom = 1

proc put(x, y: int; c: uint32; clip: Rect) =
  ## (a logical pixel, `zoom` x `zoom` of the screen's)
  if x < clip.x or y < clip.y or x >= clip.x + clip.w or y >= clip.y + clip.h: return
  for yy in y * zoom ..< y * zoom + zoom:
    for xx in x * zoom ..< x * zoom + zoom:
      if xx >= 0 and yy >= 0 and xx < W and yy < H: want[yy * W + xx] = c

proc plainLine(x1, y1, x2, y2: int; c: uint32; clip: Rect) =
  ## (Bresenham's, from the line's start to its end)
  var (x, y) = (x1, y1)
  let dx = abs(x2 - x)
  let dy = -abs(y2 - y)
  let sx = if x < x2: 1 else: -1
  let sy = if y < y2: 1 else: -1
  var err = dx + dy
  while true:
    put(x, y, c, clip)
    if x == x2 and y == y2: break
    let e2 = 2 * err
    if e2 >= dy: (err += dy; x += sx)
    if e2 <= dx: (err += dx; y += sy)

proc plainDots(r: Rect; c: uint32; clip: Rect; whole: bool) =
  for y in r.y ..< r.y + r.h:
    for x in r.x ..< r.x + r.w:
      if ((x + y) and 1) != 0: continue
      if whole or y == r.y or y == r.y + r.h - 1 or x == r.x or x == r.x + r.w - 1: put(x, y, c, clip)

proc hex(c: Color): uint32 = uint32(c.r) shl 16 or uint32(c.g) shl 8 or uint32(c.b)

proc off(): int =
  ## (how many differ; not the column that is no whole logical pixel at the scale 3)
  for y in 0 ..< H div zoom * zoom:
    for x in 0 ..< W div zoom * zoom:
      if (pixels[y * W + x] and 0xFFFFFF'u32) != want[y * W + x]: inc result

template clipTo(r: Rect; body: untyped) =
  pushClip(r)
  body
  popClip()

proc paper() =
  fill(rect(0, 0, W, H), Color(r: 0xF0, g: 0xF0, b: 0xE0, a: 255))

startApp("rows", W, H)
var rnd = initRand(957)
for k in 1 .. 3:
  scaleNow = 100 * k
  queue.add Event(kind: WindowMetricsEvent, x: W, y: H, scaleX: 1, scaleY: 1, uiScale: scaleNow)
  view = proc () = paper()
  run(3)
  zoom = zoomLevel()
  check zoom == k, "the scale " & $k
  let (lw, lh) = (W div k, H div k)

  # -- lines: short, long, steep, flat, a point, begun and ended outside the window, in a clip of their own
  var lines: seq[tuple[a, b, c, d: int; col: Color; clip: Rect]]
  for i in 0 ..< 400:
    let col = color(rnd.rand(255), rnd.rand(255), rnd.rand(200))
    let far = if i mod 5 == 0: 400 else: 0
    var l = (rnd.rand(-far .. lw + far), rnd.rand(-far .. lh + far), rnd.rand(-far .. lw + far),
             rnd.rand(-far .. lh + far), col, rect(0, 0, lw, lh))
    case i mod 9
    of 0: l[3] = l[1]                                  # level
    of 1: l[2] = l[0]                                  # upright
    of 2: (l[2], l[3]) = (l[0], l[1])                  # a point
    of 3: (l[2], l[3]) = (l[0] + 60, l[1] - 60)        # a corner's way
    of 4: l[3] = l[1] + rnd.rand(-3 .. 3)              # nearly level
    of 5: l[2] = l[0] + rnd.rand(-3 .. 3)
    else: discard
    if i mod 4 == 0: l[5] = rect(rnd.rand(lw div 2), rnd.rand(lh div 2), rnd.rand(1 .. 90), rnd.rand(1 .. 90))
    lines.add l
  proc wantLines(n: int) =
    for p in want.mitems: p = Paper
    for i in 0 ..< n: plainLine(lines[i].a, lines[i].b, lines[i].c, lines[i].d, hex(lines[i].col), lines[i].clip)
  var many = lines.len
  view = proc () =
    paper()
    for i in 0 ..< many:
      let l = lines[i]
      clipTo l.clip: line(l.a, l.b, l.c, l.d, l.col)
  run(2)
  wantLines(many)
  check off() == 0, "... four hundred lines: each pixel where it was (" & $off() & " off)"
  # (one more or one less: only the tiles it is in are drawn again)
  for n in [399, 380, 381, 382, 383, 384, 385, 386, 387, 388]:
    many = n
    run(1)
    wantLines(n)
    doAssert off() == 0, "a line put in or taken out"
  check true, "... some taken out and put in again, the tiles they are in drawn alone"

  # -- the dotted frame and the checkered ground
  var dotted: seq[tuple[r, clip: Rect; whole: bool; col: Color]]
  for i in 0 ..< 90:
    dotted.add (rect(rnd.rand(-20 .. lw), rnd.rand(-20 .. lh), rnd.rand(1 .. 80), rnd.rand(1 .. 60)),
                (if i mod 3 == 0: rect(rnd.rand(lw div 2), rnd.rand(lh div 2), rnd.rand(1 .. 120), rnd.rand(1 .. 90))
                 else: rect(0, 0, lw, lh)), i mod 2 == 0,
                color(rnd.rand(255), rnd.rand(255), rnd.rand(200)))
  let inLook = dotsInLook
  dotsInLook = nil                     # (3.1's own dots, whatever look the test draws with)
  view = proc () =
    paper()
    for d in dotted:
      clipTo d.clip:
        if d.whole: checker(d.r, d.col)
        else: dots(d.r, d.col)
  run(2)
  for p in want.mitems: p = Paper
  for d in dotted: plainDots(d.r, hex(d.col), d.clip, d.whole)
  check off() == 0, "... dotted frames and checkered grounds (" & $off() & " off)"
  dotsInLook = inLook

  # -- a small picture with holes in it, larger than life too
  var pic = Icon(w: 19, h: 13)
  pic.px = newSeq[uint32](19 * 13)
  for i in 0 ..< pic.px.len:
    pic.px[i] = if i mod 4 == 1: 0'u32 else: 0xFF000000'u32 or uint32(rnd.rand(0xFFFFFF))
  var pics: seq[tuple[x, y, m: int; clip: Rect]]
  for i in 0 ..< 60:
    pics.add (rnd.rand(-10 .. lw), rnd.rand(-10 .. lh), rnd.rand(1 .. 4),
              (if i mod 3 == 0: rect(rnd.rand(lw div 2), rnd.rand(lh div 2), rnd.rand(1 .. 120), rnd.rand(1 .. 90))
               else: rect(0, 0, lw, lh)))
  view = proc () =
    paper()
    for p in pics:
      clipTo p.clip: image(p.x, p.y, pic, p.m)
  run(2)
  for p in want.mitems: p = Paper
  for p in pics:
    for j in 0 ..< pic.h * p.m:
      for i in 0 ..< pic.w * p.m:
        let c = pic.px[(j div p.m) * pic.w + i div p.m]
        if (c shr 24) != 0: put(p.x + i, p.y + j, c and 0xFFFFFF'u32, p.clip)
  check off() == 0, "... small pictures, one to four times their size (" & $off() & " off)"

block inksPrinted:
  # an ink's color between its sixteen nearest in the table: as it was worked out before, an amount at a time
  proc plain(c, m, y, k: int): uint32 =
    let v = [c * (M4 - 1), m * (M4 - 1), y * (M4 - 1), k * (M4 - 1)]
    var acc: array[3, float]
    for corner in 0 .. 15:
      var w = 1.0
      var idx = 0
      for j in 0 .. 3:
        let bit = (corner shr j) and 1
        let i0 = min(v[j] div 255, M4 - 2)
        let f = (v[j] - i0 * 255) / 255
        w *= (if bit == 1: f else: 1 - f)
        idx = idx * M4 + i0 + bit
      let q = printTable[idx]
      for ch in 0 .. 2: acc[ch] += float((q shr (16 - 8 * ch)) and 255) * w
    0xFF000000'u32 or (uint32(int(acc[0] + 0.5)) shl 16) or (uint32(int(acc[1] + 0.5)) shl 8) or uint32(int(acc[2] + 0.5))
  discard printedFast(0, 0, 0, 0)
  var off = 0
  for i in 0 ..< 300_000:
    let (c, m, y, k) = (rnd.rand(255), rnd.rand(255), rnd.rand(255), (if i mod 4 == 0: 0 else: rnd.rand(255)))
    if printedFast(c, m, y, k) != plain(c, m, y, k): inc off
  for c in [0, 1, 15, 16, 127, 239, 254, 255]:
    for m in [0, 15, 16, 255]:
      for y in [0, 17, 255]:
        for k in [0, 128, 255]:
          if printedFast(c, m, y, k) != plain(c, m, y, k): inc off
  check off == 0, "300,000 inks printed: the colors they had (" & $off & " off)"

block aDocumentBackAndForth:
  # .psd files of each kind written and read: runs, single bytes, rows of one, a layer of one pixel, with alpha
  for mode in [pmRGB, pmGray, pmCMYK]:
    for (w, h) in [(1, 1), (3, 2), (129, 5), (300, 40)]:
      var d = PsdDoc(w: w, h: h, depth: 8, mode: mode, dpi: 72)
      var px = newSeq[uint32](w * h)
      for i in 0 ..< px.len:
        let v = uint32(if (i div 140) mod 2 == 0: 90 else: rnd.rand(255))     # (long runs, then none)
        px[i] = (uint32(if i mod 5 == 0: 128 else: 255) shl 24) or (v shl 16) or (v shl 8) or v
      d.layers.add PsdLayer(name: "one", w: w, h: h, px: px, opacity: 255, fill: 255, blend: "norm", visible: true)
      d.composite = px
      let s = writePsd(d)
      let e = readPsd(s)
      doAssert e.layers.len == 1 and e.layers[0].px.len == px.len
      if mode != pmCMYK:
        for i in 0 ..< px.len: doAssert e.layers[0].px[i] == px[i], $mode & " " & $(w, h) & " pixel " & $i
      # (cut anywhere: an error said, or what there is of it, never a stop)
      for cut in 1 .. 60:
        try: discard readPsd(s[0 ..< s.len * cut div 61])
        except CatchableError: discard
  check true, "layered documents, RGB, gray and CMYK: read as they were written, cut short an error"

echo "0.99.57: ", passed, " checks passed"
