## 0.99.46: one press, one owner (docs/hig.md): every gesture played on one row of a feed that has
## all of them -- a tap, a swipe either way, a hold, a word chosen in its text, a button of its own,
## the page scrolled from it --, by a finger and by a mouse, each heard by one owner alone. The
## row's faces (`feedRow`), its swipe's line, its menu's dimming, a held word's menu off the words,
## what `HtmlEvent` says of them, a `split`'s bar by the finger, the keys and its least sizes.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import retroui
import retroui/[mobile, business, modern, feed, htmlview, nerdicons]
import retroui/uirelays/[input, screen, coords]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("presses", W, H)
smoothScrolling = false
accessKeep = true

proc fdown(x, y: int) =
  queue.add Event(kind: MouseMoveEvent, x: x, y: y, fromFinger: true)
  queue.add Event(kind: MouseDownEvent, x: x, y: y, button: LeftButton, clicks: 1, fromFinger: true)
proc fmove(x, y: int) = queue.add Event(kind: MouseMoveEvent, x: x, y: y, fromFinger: true)
proc fup(x, y: int) = queue.add Event(kind: MouseUpEvent, x: x, y: y, button: LeftButton, fromFinger: true)

proc drag(finger: bool; x0, y0, x1, y1: int; letGo = true) =
  ## (a press at the first place, moved to the second in ten steps, let go there)
  if finger: fdown(x0, y0) else: down(x0, y0)
  run()
  for k in 1 .. 10:
    let (x, y) = (x0 + (x1 - x0) * k div 10, y0 + (y1 - y0) * k div 10)
    if finger: fmove(x, y) else: move(x, y)
    run()
  if letGo:
    if finger: fup(x1, y1) else: up(x1, y1)
    run(3)

proc hold(x, y: int) =
  ## (a finger down and still past half a second)
  fdown(x, y)
  run()
  ticks += 600
  run(2)

# ---- one row with everything ---------------------------------------------------------------------

type Heard = object
  tapped, button, link: int
  done: seq[SwipeDir]
  action: seq[int]
  picked: seq[int]
  chosen: string
  selected: bool

var
  heard: Heard
  news: Feed
  rows: array[40, Rect]
  btnR, textR: Rect
  open = -1
  look = lookHarmony

proc page() =
  for i in feed(40, news, key = "news"):
    let h = feedRow("story" & $i, selected = i == open, trailing = "Save", leading = "Hide",
                    menu = ["Save", "Copy link", "Share"]):
      label "news.example.com"
      let e = htmlBlock("<p>Row " & $i & " of the harbour lights tonight</p>", selectable = true,
                        key = "t" & $i, menu = ["Reply with quote", "Search"])
      if i == 1: textR = ui.lastRect
      if e.selected: heard.selected = true
      if e.selection.len > 0: heard.chosen = e.selection
      if e.picked >= 0: heard.picked.add e.picked
      if e.link.len > 0: inc heard.link
      if button("Follow"): inc heard.button
      if i == 1: btnR = ui.lastRect
    rows[i] = h.r
    if h.clicked: inc heard.tapped
    if h.done != sdNone: heard.done.add h.done
    if h.action >= 0: heard.action.add h.action
  if news.tapped >= 0: inc heard.tapped, 100         # (the feed's own: never, the row owns it)
  if news.held >= 0: inc heard.tapped, 1000

proc begin(l: UiLook) =
  look = l
  uiLook = l
  ui.theme = lookSchemes(l).light
  news = Feed()
  view = page
  run(4)
  heard = Heard()

for l in [lookHarmony, lookGloss, lookGlass, lookLumen, lookWeb, lookClassic]:
  begin(l)
  let r = rows[1]
  let quiet = r.y + 6 + (textR.y - r.y - 6) div 2      # (on the row itself: the source's line)
  let x0 = r.x + r.w - 40
  check r.h > 60 and rows[2].y == r.y + r.h, $l & ": rows as tall as what is in them, one after another"
  for byFinger in [true, false]:
    let who = $l & (if byFinger: ", a finger: " else: ", the mouse: ")
    heard = Heard()
    if byFinger: (fdown(x0, quiet); run(); fup(x0, quiet)) else: (down(x0, quiet); run(); up(x0, quiet))
    run(3)
    check heard.tapped == 1 and heard.done.len == 0 and heard.action.len == 0, who & "a tap opens it, once"
    heard = Heard()
    let (bx, by) = (btnR.x + 12, btnR.y + btnR.h div 2)
    if byFinger: (fdown(bx, by); run(); fup(bx, by)) else: (down(bx, by); run(); up(bx, by))
    run(3)
    check heard.button == 1 and heard.tapped == 0, who & "its button is the button's"
    heard = Heard()
    let y = rows[1].y
    drag(byFinger, x0, quiet, x0 - 160, quiet + 6)
    check heard.done == @[sdLeft] and heard.tapped == 0, who & "swiped 160 toward its start: `trailing`, no tap"
    check rows[1].y == y, who & "... the page still"
    heard = Heard()
    drag(byFinger, x0 - 300, quiet, x0 - 300 + 160, quiet + 6)
    check heard.done == @[sdRight] and heard.tapped == 0, who & "toward its end: `leading`"
    heard = Heard()
    drag(byFinger, x0, quiet, x0 - 60, quiet)
    check heard.done.len == 0 and heard.tapped == 0, who & "60: not past the line, nothing"
    run(3)
  # the page from a row
  heard = Heard()
  let y1 = rows[1].y
  drag(true, x0, quiet, x0 - 6, quiet - 60)
  check rows[1].y <= y1 - 40 and heard.tapped == 0 and heard.done.len == 0, $l & ": moved up: the page scrolls, the row nothing"
  news.scrollTo(0)
  run(6)
  # held: its menu, and nothing else
  heard = Heard()
  hold(x0, quiet)
  check liftedItem() == "story1" and not heard.selected, $l & ": held: lifted with its menu"
  fup(x0, quiet)
  run(3)
  check heard.tapped == 0, $l & ": ... let go: no tap"
  let m = findNode(accessLast, "Copy link", {arMenuItem})
  check m >= 0, $l & ": its menu on the screen"
  let mr = nodeRect(accessLast[m])
  ticks += 300
  run()
  fdown(mr.x + 20, mr.y + mr.h div 2)
  run()
  fup(mr.x + 20, mr.y + mr.h div 2)
  run(3)
  check heard.action == @[1] and liftedItem() == "" and heard.tapped == 0, $l & ": its second: `action`"
  # held on a word of its text: the word, not the row's menu
  heard = Heard()
  let (wx, wy) = (textR.x + 60, textR.y + textR.h div 2)
  hold(wx, wy)
  check liftedItem() == "" and heard.selected, $l & ": held on a word: the word chosen, not the row's menu"
  let p = ui.popupRect
  check p.w > 0 and (p.y + p.h <= wy - 6 or p.y >= wy + 6), $l & ": ... its menu off the word (" & $p & " word at " & $wy & ")"
  fup(wx, wy)
  run(3)
  check heard.chosen.len > 0 and ' ' notin heard.chosen and heard.tapped == 0, $l & ": told: \"" & heard.chosen & "\""
  check htmlSelection() == heard.chosen, $l & ": `htmlSelection` too"
  let q = findNode(accessLast, "Reply with quote", {arMenuItem})
  check q >= 0, $l & ": the app's own items in it"
  let qr = nodeRect(accessLast[q])
  heard.chosen = ""
  fdown(qr.x + 20, qr.y + qr.h div 2)
  run()
  fup(qr.x + 20, qr.y + qr.h div 2)
  run(3)
  check heard.picked == @[0] and heard.chosen.len > 0, $l & ": picked, with the words"
  # the mouse over its text: words, not a swipe
  heard = Heard()
  drag(false, textR.x + 4, textR.y + textR.h div 2, textR.x + 150, textR.y + textR.h div 2)
  check heard.selected and heard.done.len == 0 and heard.tapped == 0, $l & ": the mouse across its text: words chosen (" & heard.chosen & ")"
  # the keys
  heard = Heard()
  let nd = findNode(accessLast, "story1", {arButton})
  check nd >= 0 and accessLast[nd].actions == @["Save", "Hide", "Save", "Copy link", "Share"], $l & ": what a swipe and a hold do, for a screen reader"
  # a faint tap somewhere else lets the words go
  down(rows[2].x + rows[2].w - 40, rows[2].y + 8)
  run()
  up(rows[2].x + rows[2].w - 40, rows[2].y + 8)
  run(3)
  check htmlSelection() == "", $l & ": a press elsewhere lets them go"

# ---- the line of a swipe ------------------------------------------------------------------------

check swipeLine(1200) == 140 and swipeLine(300) == 120 and swipeLine(100) == 72, "a swipe's line: two fifths, 140 at the most"

# ---- lifted: dimmed the same all round, its corners too ---------------------------------------------

block:
  uiLook = lookHarmony
  ui.theme = HarmonyLight
  var cell: Rect
  view = proc () =
    space(120)
    cell = place(300, 60)
    fill(cell, color(255, 255, 255))
    discard liftMenu(cell, "one", ["A", "B"])
  run(3)
  hold(cell.x + 100, cell.y + 30)
  run(3)
  proc lum(x, y: int): int =
    let p = pixels[y * W + x]
    int((p shr 8) and 255)
  let g = 6                               # (it grows six, lifted)
  let (above, below) = (lum(cell.x + 150, cell.y - g - 40), lum(cell.x + 150, H - 20))
  let (left, right) = (lum(0, cell.y + 30), lum(W - 4, cell.y + 30))
  check abs(above - below) <= 3 and abs(left - right) <= 3 and abs(above - left) <= 3,
        "dimmed alike over, under and beside it (" & $above & " " & $below & " " & $left & " " & $right & ")"
  check lum(cell.x + 150, cell.y + 30) > 250, "itself as it is"
  check lum(cell.x - g + 1, cell.y - g + 1) < 200, "its corner outside the outline dimmed (" & $lum(cell.x - g + 1, cell.y - g + 1) & ")"
  fup(cell.x + 100, cell.y + 30)
  key(KeyEsc)
  run(3)

# ---- the ink on a face of the app's own ---------------------------------------------------------

for (name, th0) in [("light", GlassLight), ("dark", GlassDark)]:
  uiLook = lookGlass
  ui.theme = th0
  let (white, black) = (color(255, 255, 255), color(0, 0, 0))
  for face in [color(24, 60, 92), color(250, 240, 200), white, black]:
    check contrastOf(inkOver(face), face) >= 3, name & ": words read on a face of " & $face & ", on the window too"

# ---- a split's bar ------------------------------------------------------------------------------

block:
  var pos = 200
  var a, b: Rect
  view = proc () =
    split(pos, 400, 150, 240):
      a = place(0, 300, fill = true)
      discard interact(idOf("a"), a)
    do:
      b = place(0, 300, fill = true)
      discard interact(idOf("b"), b)
  ui.focus = Id(0)
  run(3)
  let mid = a.y + 150
  check a.w == 200 and b.x > a.x + a.w, "200 wide, as asked"
  drag(false, a.x + a.w + 2, mid, a.x + a.w + 62, mid)
  check pos == 260, "the mouse moves it (" & $pos & ")"
  drag(false, a.x + a.w + 2, mid, a.x + 20, mid)
  check pos == 150, "never under its first's least (" & $pos & ")"
  drag(false, a.x + a.w + 2, mid, W - 10, mid)
  check b.w >= 240 and b.w <= 242, "nor its second's (" & $b.w & ")"
  pos = 200
  run(2)
  drag(true, a.x + a.w - 9, mid, a.x + a.w + 31, mid)
  check pos in 238 .. 242, "a finger takes it from beside it (" & $pos & ")"
  # the keys: it has the focus from the drag
  let was = pos
  key(KeyRight)
  run(2)
  check pos == was + 12, "Right: 12 on"
  key(KeyLeft, {ShiftPressed})
  run(2)
  check pos == was + 12 - 48, "Shift+Left: 48 back"
  key(KeyHome)
  run(2)
  check pos == 150, "Home: its least"
  let n = findNode(accessLast, "Split", {arSlider})
  check n >= 0 and accessLast[n].value == "150", "a slider to a screen reader"

echo "test_presses: ", passed, " checks passed"
