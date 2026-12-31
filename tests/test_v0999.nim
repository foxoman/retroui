## What 0.99.9 adds for apps drawn by hand (from building Dial): a part of a circle's outline
## (`arc`), many discs as one shape (`discs`), a press held past its control (`Hit.dragging`,
## `x`, `y`, `startX`, `startY`), room round a column (`padded`), its cells in the middle
## (`centered`), a column of a width in the middle (`column`), the window upright or on its side,
## text placed by its middle or its right end (`text(align)`, `drawTabular(align)`), a place of
## its own that scrolls (`scrollArea`), a sheet of its own (`sheetCard`, `sheetFace`), the screen's
## rate and how the frames keep up with it (`screenRefreshHz`, `frameVerdict`), the keyboard's
## place (`keyboardRect`).

import std/[os, math]
import retroui
import retroui/mobile
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0999", W, H)

proc dark(p: uint32): bool = ((p shr 16) and 255) < 100 and ((p shr 8) and 255) < 100 and (p and 255) < 100
proc white(p: uint32): bool = p == 0xFFFFFF'u32

# ---- arc, discs ---------------------------------------------------------------------------------

block:
  var round = true
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    # (a quarter, from three o'clock down to six: the right and bottom-right of the circle)
    arc(200, 200, 100, 0, PI / 2, 20, color(0, 0, 0), round)
    discs([(450.0, 100.0), (500.0, 100.0), (550.0, 100.0)], 10, color(0, 0, 0))
  run(2)
  check dark(px(290, 230)) and dark(px(230, 290)), "an arc: on its way from three o'clock to six"
  check white(px(110, 200)) and white(px(200, 110)) and white(px(150, 150)),
        "...and not on the rest of the circle, nor inside it"
  check dark(px(290, 194)), "a round end goes past where it starts"
  round = false
  run(2)
  check white(px(290, 194)), "a square end does not"
  check dark(px(450, 100)) and dark(px(500, 100)) and dark(px(550, 100)) and white(px(475, 100)),
        "discs: each drawn, none between"

# ---- a press held past its control ----------------------------------------------------------

block:
  var hit: Hit
  view = proc () =
    let r = rect(100, 100, 80, 40)
    hit = interact(idOf("knob"), r)
  run(2)
  down(120, 120)
  run()
  move(400, 300)
  run()
  check hit.dragging and not hit.down, "held and moved off it: still dragging, not down"
  check hit.x == 400 and hit.y == 300 and hit.startX == 120 and hit.startY == 120,
        "where the pointer is and where the press began"
  up(400, 300)
  run()
  check not hit.dragging and not hit.clicked, "let go off it: no more dragging, no click"

# ---- room round a column, its cells in the middle, a column of a width ------------------------

block:
  var a, b, c: Rect
  view = proc () =
    let left = layoutX()
    padded(16):
      a = place(100, 20)
    centered:
      b = place(100, 20)
    column(maxW = 200):
      c = place(0, 20, fill = true)
    discard left
  run(3)
  let room = layoutWidth()
  check a.x - layoutX() == dp(16), "padded: 16 design pixels in from the left (" & $(a.x - layoutX()) & ")"
  check abs((b.x - layoutX()) * 2 + 100 - room) <= 2, "centered: in the middle (" & $b.x & ")"
  check c.w == dp(200) and abs((c.x - layoutX()) * 2 + c.w - room) <= 2,
        "column: 200 wide, in the middle (" & $c.x & ", " & $c.w & ")"

# ---- upright, on its side; the keyboard -------------------------------------------------------

check sideways() and not upright(), "the test's window: wider than tall"
check keyboardRect() == Rect(), "no keyboard up: no place for it"

# ---- text by its middle, its right end --------------------------------------------------------

block:
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    text(300, 100, "WWWW", color(0, 0, 0), align = alRight)
    text(300, 140, "WWWW", color(0, 0, 0), align = alCenter)
    drawTabular(300, 180, "1234", color(0, 0, 0), align = alRight)
  run(2)
  let w = textWidth("WWWW")
  var right, mid = 0
  var leftEdge = W
  for x in 200 ..< 400:
    for y in 0 ..< FontH:
      if dark(px(x, 100 + y)): right = max(right, x)
      if dark(px(x, 140 + y)): leftEdge = min(leftEdge, x)
  check right < 300 and right >= 300 - 3, "alRight: its right end at x (" & $right & ")"
  check abs(leftEdge - (300 - w div 2)) <= 2, "alCenter: its middle at x (" & $leftEdge & ")"
  var tab = 0
  for x in 200 ..< 400:
    for y in 0 ..< FontH:
      if dark(px(x, 180 + y)): tab = max(tab, x)
  check tab < 300 and tab >= 300 - 4, "drawTabular, alRight too (" & $tab & ")"
  discard mid

# ---- digits in places of their own, right to left ---------------------------------------------

type Ink = seq[tuple[x, y: int]]
proc near(a, b: Ink; dx: int): bool =
  ## (each dot of one within two of the other's)
  proc covers(a, b: Ink; dx: int): bool =
    var there = newSeq[bool](W * H)
    for p in a:
      for k in -2 .. 2:
        if p.x + dx + k in 0 ..< W: there[p.y * W + p.x + dx + k] = true
    for p in b:
      if not there[p.y * W + p.x]: return false
    true
  a.len > 0 and covers(a, b, dx) and covers(b, a, -dx)

block:
  # (0.99.59: each digit is a text of its own, so in a right-to-left interface each went across by itself: 86% was
  # read %68, 24 was 42)
  proc signs(a: Ink): seq[Ink] =
    ## (what is apart from its neighbors, from the left, each at 10: a digit's place is wider than the digit)
    var there: array[W, bool]
    for p in a: there[p.x] = true
    var start, sign: array[W, int]
    for x in 0 ..< W:
      if there[x]:
        if x == 0 or not there[x - 1]:
          result.add @[]
          start[x] = x
        else: start[x] = start[x - 1]
        sign[x] = result.high
    for p in a: result[sign[p.x]].add (p.x - start[p.x] + 10, p.y)
  proc same(a, b: Ink): bool =
    let (x, y) = (signs(a), signs(b))
    result = x.len == y.len and x.len > 1
    for i in 0 ..< min(x.len, y.len): result = result and near(x[i], y[i], 0)
  var words = ""
  var how = 0
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    case how
    of 0: text(300, 100, words, color(0, 0, 0), style(size = 2))
    of 1: drawTabular(300, 100, words, color(0, 0, 0), style(size = 2))
    of 2: drawTabular(300, 100, words, color(0, 0, 0), style(size = 2), alCenter)
    else: drawTabular(300, 100, words, color(0, 0, 0), style(size = 2), alRight)
  proc ink(k: int): Ink =
    how = k
    invalidate()
    run(2)
    for y in 90 ..< 150:
      for x in 0 ..< W:
        if dark(px(x, y)): result.add (x, y)
  for w in ["86%", "24", "12:30", "1,234.50", "12 · 34", "-7.5 kg", "12 يوم", "من 12 إلى 345", "(12) يوم",
            "نسبة (12)", "12.5% / 48 ساعة"]:
    words = w
    setRightToLeft(false)
    let left = ink(1)
    check same(left, ink(0)), w & ": as `text` writes it"
    setRightToLeft(true)
    check same(ink(1), ink(0)), "... right to left too"
    let tw = tabularWidth(w, style(size = 2))
    check left.len == ink(1).len and near(left, ink(1), W - 600 - tw), "... the same signs, across the window"
    check near(left, ink(2), W - 600 - tw + tw div 2) and near(left, ink(3), W - 600), "... by its middle, by its right end"
  setRightToLeft(false)
  # (`progress` draws its number twice, each half where the bar is or is not: the halves cut where they were)
  var bar: Rect
  view = proc () =
    progress(0.5, w = 200)
    bar = ui.lastRect
  proc number(): Ink =
    invalidate()
    run(2)
    let r = onScreenRect(bar)
    let mid = r.x + r.w div 2
    for y in r.y + 3 ..< r.y + r.h - 3:
      for x in mid - 20 .. mid + 20:
        if abs(x - mid) > 1 and (((px(x, y) shr 8) and 255) > 128) == ((x < mid) != rightToLeft()): result.add (x, y)
  let one = number()
  let from1 = onScreenRect(bar).x
  setRightToLeft(true)
  let other = number()
  check near(one, other, onScreenRect(bar).x - from1), "progress, right to left: 50%, whole"
  setRightToLeft(false)

# ---- a code, a time, a clock, right to left ----------------------------------------------------

block:
  # (0.99.59: 123456 in its boxes was read 654321, 14:35 was 35:14, a clock's hands went round to the left)
  var code = "123456"
  var h = 14
  var m = 35
  var how = 0
  var start: int
  var at: Rect
  view = proc () =
    start = layoutX()
    discard button("Go")            # (the keyboard is here, not in what is looked at)
    ui.focus = ui.lastId
    case how
    of 0: otpEdit(code)
    of 1: codeInput(code)
    of 2: clockFace(h, m, 20, size = 91, label = "Sohar")
    of 3: timePicker(h, m)
    of 4: timeWheels(h, m)
    else: timeWheels(h, m, hours12 = true)
    at = ui.lastRect
  proc picture(): Ink =
    invalidate()
    run(3)
    let r = onScreenRect(at)
    for y in r.y ..< r.y + r.h:
      for x in r.x ..< r.x + r.w:
        if ((px(x, y) shr 8) and 255) < 110: result.add (x - r.x, y)
  for look in [lookClassic, lookGloss, lookHarmony]:
    setLook(look)
    for k, what in ["a code's boxes", "a code's boxes, `codeInput`", "a clock"]:
      how = k
      setRightToLeft(false)
      let left = picture()
      setRightToLeft(true)
      check near(left, picture(), 0), $look & ": " & what & ", the same signs right to left"
    for k in 3 .. 4:
      how = k
      setRightToLeft(false)
      discard picture()
      let after = at.x - start
      setRightToLeft(true)
      discard picture()
      check after > 0 and at.x == start, $look & ": the minutes right of the hours, either way"
    how = 5
    discard picture()
    check at.x > start + 60, "... and AM or PM left of both"
  setLook(lookClassic)
  # (what keeps its sides, half out of a view: cut where the view ends)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    pushClip(rect(100, 90, 50, 60))
    unmirrored(rect(80, 100, 60, 20)): fill(rect(80, 100, 60, 20), color(0, 0, 0))
    pushClip(rect(100, 90, 20, 60))
    beginKeepSides(rect(80, 130, 60, 10))
    pushClip(rect(80, 130, 60, 10))
    fill(rect(80, 130, 60, 10), color(0, 0, 0))
    popClip()
    endKeepSides()
    fill(rect(0, 145, W, 4), color(0, 0, 0))
    popClip()
    popClip()
  invalidate()
  run(2)
  proc span(y: int): (int, int) =
    result = (W, -1)
    for x in 0 ..< W:
      if dark(px(x, y)): result = (min(result[0], x), max(result[1], x))
  check span(110) == (W - 140, W - 101) and span(135) == (W - 120, W - 101), "a part of it out of the view: cut at that side"
  check span(146) == (W - 120, W - 101), "... and the clip as it was after it"
  # (a fault while a text box or a picture keeps its sides: what comes after it goes across as before)
  let mark = layoutMark()
  let mouse = ui.mx
  beginKeepSides(rect(80, 130, 60, 10))
  check not mirrorsNow(), "a box that keeps its sides"
  layoutRestore(mark)
  check mirrorsNow() and ui.mx == mouse, "... left by a fault: the interface is right to left again"
  setRightToLeft(false)

# ---- a place of its own that scrolls ----------------------------------------------------------

block:
  var v = 0
  let area = rect(100, 100, 300, 200)
  view = proc () =
    scrollArea("list", area, 1000, v)
  run(2)
  queue.add Event(kind: MouseMoveEvent, x: 200, y: 200)
  queue.add Event(kind: MouseWheelEvent, y: -3)
  run(30)
  check v > 0, "the wheel over it scrolls it (" & $v & ")"
  v = 5000
  run(1)
  check v == 1000 - 200, "never past its end (" & $v & ")"

# ---- a sheet of its own -------------------------------------------------------------------------

block:
  var open = false
  var got: tuple[r: Rect; t: float]
  view = proc () =
    got = sheetCard(open, 200)
    if got.t > 0: sheetFace(got.r)
  run(2)
  check got.t == 0, "closed: t 0"
  open = true
  run(40)
  check got.t == 1 and got.r.y + got.r.h == H and got.r.h == 200, "open: along the window's foot (" & $got.r & ")"

# ---- the screen's rate, the frames keeping up ------------------------------------------------

block:
  var i = 0
  view = proc () =
    fill(rect(0, 0, 4, 4), color(uint8(i * 5), 0, 0))   # (each frame a change: shown)
    wakeIn(1)
  check screenRefreshHz() == 0 and frameVerdict() == fvUnknown, "nothing moved yet: not known"
  while i < 40:
    inc i
    run(1)
    os.sleep(16)
  let hz = screenRefreshHz()
  check hz in [50, 60, 72], "frames paced 16 ms apart: about 60 a second (" & $hz & ")"
  check frameVerdict() != fvUnknown, "and a verdict on them (" & $frameVerdict() & ")"

echo "v0999: ", passed, " ok"
