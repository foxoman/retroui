## Gloss takes what the other newer looks have (0.95): a press that shrinks a button a little and
## lights where it came -- on its blue, the default button's or a pressed one's, and Onyx's black
## --, Glass's light along a card's rim by the pointer, check boxes and radios that show the
## pointer over them, a row dragged by the keys in Gloss's list, and the parts 0.94 tested in Glass
## alone: a picture's edge, a pill concentric with its box, digits as wide as each other.

import retroui
import retroui/[mobile]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("glossfeel", W, H)

proc luma(c: uint32): int = (int((c shr 16) and 255) * 77 + int((c shr 8) and 255) * 151 + int(c and 255) * 28) shr 8

proc gloss(scheme = GlossLight) =
  uiLook = lookGloss
  ui.theme = scheme
  view = proc () = discard
  run(2)

# ---- the press: 96%, and its light --------------------------------------------------------------

block:
  gloss()
  let r = rect(100, 100, 200, 40)
  let p = pressShape(r, true)
  check p.w == 192 and p.h < 40 and p.x + p.w div 2 == r.x + r.w div 2, "Gloss pressed: 96%, round its middle"
  smoothScrolling = false
  check pressShape(r, true) == r, "less movement asked: as it is"
  smoothScrolling = true

proc pressedSpot(scheme: Theme; primary: bool): (int, int) =
  ## (a wide button pressed near its left end, held: the light by the press against the same
  ## height at its other end)
  gloss(scheme)
  var br: Rect
  view = proc () =
    row([-1]):
      discard button("Press", isDefault = primary)    # (as wide as the window: its ends far apart)
    br = ui.lastRect
  run(2)
  let y = br.y + br.h div 2 + 3
  down(br.x + 14, y)
  run(3)
  result = (luma(px(br.x + 16, y)), luma(px(br.x + br.w - 16, y)))
  up(br.x + 14, y)
  run(30)
  view = proc () = discard
  run(2)

block:
  let (near, far) = pressedSpot(GlossLight, false)
  check near > far + 3, "Gloss Light, pressed (blue): lighter where the finger is (" & $near & " to " & $far & ")"
  let (n2, f2) = pressedSpot(GlossLight, true)
  check n2 > f2 + 3, "...the default button too (" & $n2 & " to " & $f2 & ")"
  let (n3, f3) = pressedSpot(GlossOnyx, false)
  check n3 > f3 + 3, "Gloss Onyx's black pill (" & $n3 & " to " & $f3 & ")"
  let (n4, f4) = pressedSpot(GlossDark, false)
  check n4 > f4 + 3, "Gloss Dark (" & $n4 & " to " & $f4 & ")"

block:
  # (the light kept inside the pill: the window past its rounded end as it was)
  for (name, look, scheme) in [("Gloss Onyx", lookGloss, GlossOnyx), ("Glass Dark", lookGlass, GlassDark)]:
    uiLook = look
    ui.theme = scheme
    var br: Rect
    view = proc () =
      row([-1]):
        discard button("Press")
      br = ui.lastRect
    run(3)
    let corner = (br.x + 1, br.y + 2)
    let was = px(corner[0], corner[1])
    down(br.x + 6, br.y + br.h div 2)
    run(3)
    check px(corner[0], corner[1]) == was, name & ": pressed by its end, no light past its rounded end"
    up(br.x + 6, br.y + br.h div 2)
    run(30)
  view = proc () = discard
  run(2)

# ---- a card's rim by the pointer -----------------------------------------------------------------

block:
  gloss()
  let card = rect(120, 120, 300, 160)
  view = proc () =
    fill(rect(0, 0, W, H), ui.theme.window)
    glassPlate(card, 10)
  move(W - 5, H - 5)
  run(3)
  let before = px(card.x + 60, card.y)
  move(card.x + 60, card.y - 12)
  run(3)
  check px(card.x + 60, card.y) != before, "Gloss: the card's rim lit by the pointer near it"
  uiLook = lookHarmony
  ui.theme = HarmonyLight
  run(3)
  let flat = px(card.x + 60, card.y)
  move(W - 5, H - 5)
  run(3)
  check px(card.x + 60, card.y) == flat, "Harmony (flat): no light"
  view = proc () = discard
  run(2)

# ---- check boxes and radios show the pointer over them -------------------------------------------

block:
  gloss()
  var on = false
  var pick = 0
  var cb, rb: Rect
  view = proc () =
    checkbox("Remember me", on)
    cb = ui.lastRect
    radio("One", pick, 1)
    rb = ui.lastRect
  move(W - 5, H - 5)
  run(3)
  let bx = cb.x + dp(2) + 6
  let by = cb.y + cb.h div 2
  let rx = rb.x + dp(2) + 6
  let ry = rb.y + rb.h div 2
  let (c0, r0) = (px(bx, by), px(rx, ry))
  move(bx, by)
  run(3)
  check px(bx, by) != c0, "Gloss: a check box tinted under the pointer"
  move(rx, ry)
  run(3)
  check px(rx, ry) != r0, "...a radio button too"
  view = proc () = discard
  run(2)

# ---- a row moved by the keys in Gloss's list, lifted as a card a little wider than it ----------

block:
  gloss()
  setControlSizes(csTouch)
  var items = @["Alpha", "Beta", "Gamma"]
  var rows: seq[Rect]
  view = proc () =
    rows.setLen(0)
    editTableGroup("List", true):
      for i, t in items:
        let e = editRow(t, i, deletable = false)
        rows.add ui.lastRect
        if e.kind == reMove:
          let x = items[e.index]
          items.delete(e.index)
          items.insert(x, e.to)
  run(3)
  let side = (rows[1].x - 2, rows[1].y + rows[1].h div 2)
  let before = px(side[0], side[1])
  click(rows[0], rows[0].w div 3)
  run(1)
  key(KeySpace)
  run(1)
  key(KeyDown)
  run(20)
  check px(side[0], side[1]) != before, "Gloss: the row picked up is a card, wider than its row"
  key(KeySpace)
  run(3)
  check items == @["Beta", "Alpha", "Gamma"], "...Space, Down, Space: moved one down (" & $items & ")"
  setControlSizes(csDesktop)
  view = proc () = discard
  run(2)

# ---- 0.94's parts, in Gloss -----------------------------------------------------------------------

block:
  gloss()
  check pillRadius() >= 2.0 and pillRadius() < 9.0, "a pill concentric with its box (" & $pillRadius() & ")"
  check tabularWidth("111") == tabularWidth("888"), "digits as wide as each other"
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    pictureEdge(rect(400, 100, 100, 100))
  run(2)
  check luma(px(400, 150)) < 250 and luma(px(450, 150)) > 250, "a picture's edge"
  # (0.99.9: what is between the digits drawn as one run, "·" too -- and measured as drawn)
  check tabularWidth("12 · 34") == tabularWidth("12") + textWidth(" · ") + tabularWidth("34"),
        "a run between digits as wide as text() makes it"
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    text(20, 300, "a · b", color(0, 0, 0))
    drawTabular(20, 340, "a · b", color(0, 0, 0))
  run(2)
  var same = true
  for y in 0 ..< FontH:
    for x in 20 ..< 20 + textWidth("a · b"):
      if px(x, 300 + y) != px(x, 340 + y): same = false
  check same, "no digits: drawTabular draws as text() does (\"·\" whole)"
  view = proc () = discard
  run(2)

uiLook = lookClassic
ui.theme = Classic
echo "glossfeel: ", passed, " ok"
