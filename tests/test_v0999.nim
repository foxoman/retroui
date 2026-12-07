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
