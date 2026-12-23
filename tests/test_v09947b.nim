## 0.99.47, from Jamra 0.8.19 and 0.8.20: a page that scrolls cut at its place, never over a bar's
## words; a bar in a split's pane to the window's edge; Gloss one tone in any accent; a right click on
## a text with nothing chosen its row's; a menu with the app's own items first; a feed row's room and
## its unread dot; a tool button that is on; a thread (`threadRow`); a page in a card over a pane
## (`paneSheet`); a finger's sizes on a tablet.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net


import retroui
import retroui/uirelays/[input, screen, access]
import retroui/lang_ar
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

proc at(x, y: int): Color =
  let p = pixels[y * W + x]
  color(uint8(p shr 16), uint8(p shr 8), uint8(p))
proc near(a, b: Color; d = 6): bool =
  abs(int(a.r) - int(b.r)) <= d and abs(int(a.g) - int(b.g)) <= d and abs(int(a.b) - int(b.b)) <= d

proc wheel(x, y, dy: int) =
  move(x, y)
  queue.add Event(kind: MouseWheelEvent, y: dy)
proc rclick(x, y: int) =
  queue.add Event(kind: MouseDownEvent, x: x, y: y, button: RightButton, clicks: 1)
  queue.add Event(kind: MouseUpEvent, x: x, y: y, button: RightButton)
proc press(x, y: int; clicks = 1) =
  down(x, y, clicks)
  run()
  up(x, y)
  run()

fakeDriver()
startApp("v0.99.47", 640, 480)
themeFade = 0
smoothScrolling = false

# ---- a page cut at its place --------------------------------------------------------------------

for look in UiLook:
  setLook(look)
  setControlSizes(csTouch)
  var above, first: Rect
  let mark = color(255, 0, 255)
  view = proc () =
    label "A bar's words"
    above = ui.lastRect
    pane(300):
      for i in 0 ..< 30:
        let r = place(200, 40)
        fill(r, mark)
        if i == 0: first = r
  run(3)
  wheel(100, 200, -1)
  run(3)
  var over = false
  for y in 0 ..< above.y + above.h:
    for x in 0 ..< 300:
      if at(x, y) == mark: over = true
  check first.y < above.y + above.h and not over, $look & ": rows scrolled up stay under the words above their page"
setControlSizes(csAuto)

# ---- a bar in a split's pane ----------------------------------------------------------------------

block:
  setLook(lookGloss)
  var bar, other: Rect
  var pos = 200
  view = proc () =
    appBar: label "App"
    split(pos, -1):
      label "List"
    do:
      appBar("page", false): label "Page"
      label "x"
      other = clipRect()
  run(3)
  check other.x + other.w == ui.w, "the right pane runs to the window's edge (" & $other & ")"
  let y = 44
  check near(at(ui.w - 2, y), at(ui.w - 40, y), 2) and not near(at(ui.w - 2, y), ui.theme.window, 20),
        "... and its bar with it"

# ---- room under a bar, and no bar short of its pane --------------------------------------------------

for look in UiLook:
  setLook(look)
  for touch in [false, true]:
    setControlSizes(if touch: csTouch else: csDesktop)
    for nav in [false, true]:
      var first, pane: Rect
      var foot, top = 0
      var pos = 220
      view = proc () =
        split(pos, -1):
          label "List"
        do:
          top = layoutY()
          if nav: discard navBar("Page")
          else:
            appBar: label "Page"
          foot = barFoot.y
          pane = clipRect()
          discard button("First")
          first = ui.lastRect
      run(4)
      let what = $look & (if touch: ", a finger's, " else: ", a mouse's, ") & (if nav: "navBar" else: "appBar")
      if not flatLook():                 # (the flat looks' bar is the page's own color)
        check first.y - foot >= dp(4), what & ": room between it and the first control (" & $(first.y - foot) & ")"
      let y = foot - dp(6)
      check near(at(ui.w - 2, y), at(ui.w - 30, y), 3) and near(at(pane.x + 2, y), at(ui.w - 30, y), 3),
            what & ": from side to side of its pane"
setControlSizes(csAuto)

# ---- Gloss in an accent of one's own --------------------------------------------------------------

block:
  setLook(lookGloss)
  let amber = color(200, 81, 25)
  ui.theme.accent = amber
  ui.theme.select = amber
  let row = glossTone(0.98, 0.91)
  let sw = glossTint(color(0, 127, 234))
  check near(row, amber, 14) and near(sw, amber, 14), "a chosen row and a switch in the accent's own tone (" & $row & ", " & $sw & ")"
  setLook(lookGloss)
  ui.theme = GlossLight
  check glossTint(color(0, 127, 234)) == color(0, 127, 234), "Gloss Light's own blues as they were"

# ---- a text in a row, right-clicked ---------------------------------------------------------------

block:
  setLook(lookHarmony)
  var rowMenu = false
  var picked = -1
  var block1: Rect
  view = proc () =
    let e = htmlBlock("<p>Words of a reply that can be chosen</p>", selectable = true, key = "r",
                      menu = ["Reply with quote"])
    block1 = ui.lastRect
    if e.picked >= 0: picked = e.picked
    if takeHold(block1): rowMenu = true
  run(3)
  rclick(block1.x + 20, block1.y + block1.h div 2)
  run(2)
  check rowMenu, "nothing chosen: a right click on the text is its row's"
  rowMenu = false
  press(block1.x + 20, block1.y + block1.h div 2, 2)
  run(2)
  rclick(block1.x + 20, block1.y + block1.h div 2)
  run(2)
  check not rowMenu and htmlSelection().len > 0, "a word chosen: the text's own menu"
  key(KeyDown)
  key(KeyEnter)
  run(2)
  check picked == 0, "... the app's own item first in it"

# ---- a feed's row ---------------------------------------------------------------------------------

for look in [lookHarmony, lookGlass, lookLumen, lookWeb, lookGloss, lookClassic]:
  setLook(look)
  for touch in [false, true]:
    setControlSizes(if touch: csTouch else: csDesktop)
    var words, r: Rect
    var pos = 300
    view = proc () =
      split(pos, -1):
        let h = feedRow("a", selected = true, unread = true):
          discard place(0, 30, fill = true)
          words = ui.lastRect
          words = rect(layoutX(), layoutY() - 30, layoutWidth(), 30)
        r = h.r
      do: label "x"
    run(4)
    let face = if look in {lookClassic, lookGloss}: 0 elif look == lookLumen: dp(6) else: dp(4)
    check words.x - (r.x + face) >= dp(12) and r.x + r.w - face - (words.x + words.w) >= dp(12) - 1,
          $look & (if touch: ", a finger's" else: ", a mouse's") & ": the words 12 in from a chosen row's face"
setControlSizes(csAuto)

# ---- a tool button that is on ----------------------------------------------------------------------

for look in UiLook:
  setLook(look)
  var a, b: Rect
  view = proc () =
    row:
      discard toolButton("Wrap", "off")
      a = ui.lastRect
      discard toolButton("Wrap", "on", checked = true)
      b = ui.lastRect
  run(3)
  var differs = 0
  for y in 0 ..< min(a.h, b.h):
    for x in 0 ..< min(a.w, b.w):
      if not near(at(a.x + x, a.y + y), at(b.x + x, b.y + y), 12): inc differs
  check differs * 3 > a.w * a.h, $look & ": one that is on has a face of its own (" & $(differs * 100 div (a.w * a.h)) & " %)"

# ---- a thread --------------------------------------------------------------------------------------

block:
  let ls = threadLines([0, 1, 2, 2, 1, 0, 1])
  check ls == @[2'u32, 2 + 4, 2 + 4, 2, 0, 2, 0], "the lines that go on below each reply (" & $ls & ")"
  setLook(lookHarmony)
  var folded = false
  var held = -1
  var rs: array[3, Rect]
  view = proc () =
    let depths = if folded: @[0, 1] else: @[0, 1, 2]
    let lines = threadLines(depths)
    for i, d in depths:
      let h = threadRow("t" & $i, d, lines[i], replies = [1, 1, 0][i], folded = folded and i == 1):
        label "Reply " & $i
      rs[i] = h.r
      if h.fold and i == 1: folded = not folded
      if h.held: held = i
  run(3)
  check rs[1].x - rs[0].x == dp(20) and rs[2].x - rs[1].x == dp(20) and rs[1].y >= rs[0].y + rs[0].h,
        "each level set in by 20"
  press(rs[1].x + dp(10), rs[1].y + rs[1].h)
  run(3)
  check folded, "the mark on its line folds a reply's answers"
  press(rs[1].x + dp(10), rs[1].y + rs[1].h)
  run(3)
  check not folded, "... and shows them again"
  rclick(rs[2].x + 40, rs[2].y + 10)
  run(2)
  check held == 2, "a right click on a reply: its menu"

# ---- a page in a card over a pane -------------------------------------------------------------------

block:
  setLook(lookHarmony)
  var open = true
  var pos = 200
  var under, beside, inside = 0
  var ub, bb, ib: Rect
  view = proc () =
    split(pos, -1):
      if button("Beside"): inc beside
      bb = ui.lastRect
    do:
      paneSheet(open, "web"):
        space(dp(200))
        if button("Under"): inc under
        ub = ui.lastRect
      do:
        row([-1, 0]):
          label "A page"
          if button("In it"): inc inside
          ib = ui.lastRect
  run(4)
  press(ib.x + 5, ib.y + 5)
  press(bb.x + 5, bb.y + 5)
  press(ub.x + 5, ub.y + 5)
  run(2)
  check inside == 1 and beside == 1 and under == 0, "the card's own controls and the other pane's work, the page's under it do not"
  let x = ub.x + 150
  down(x, dp(50))
  run()
  for k in 1 .. 8:
    move(x, dp(50) + k * dp(30))
    run()
  up(x, dp(50) + 8 * dp(30))
  run(3)
  check not open, "its top drawn down: closed"
  press(ub.x + 5, ub.y + 5)
  run(2)
  check under == 1, "... and the page takes input again"
  open = true
  run(3)
  key(KeyEsc)
  run(2)
  check not open, "Esc closes it"

# ---- Rate Monitor: a button in the accent with a picture; a composer one line high ------------------

for look in UiLook:
  setLook(look)
  var a, b, c: Rect
  var draft = ""
  view = proc () =
    row:
      discard button("Refresh", accent = true)
      a = ui.lastRect
      discard button("Refresh", nfRefresh, accent = true)
      b = ui.lastRect
    composer(draft, "Ask")
    c = ui.lastRect
    # (the keys elsewhere: no ring, no dots)
    ui.focus = 0
  run(3)
  let y = a.y + dp(6)
  check near(at(a.x + a.w - dp(5), y), at(b.x + b.w - dp(5), y), 4) and not near(at(b.x + b.w - dp(5), y), ui.theme.window, 30),
        $look & ": the accent fills a button with a picture as one of words"
  move(c.x + c.w div 2, c.y + c.h div 2)
  run(2)
  let sendX = c.x + c.w - dp(8) - max(dp(28), FontH + dp(10))
  let face = at(sendX - dp(40), c.y + c.h div 2)
  var marks = 0
  for y in c.y + dp(6) ..< c.y + c.h - dp(6):
    for x in sendX - SbW - dp(6) ..< sendX - 2:
      if not near(at(x, y), face, 4): inc marks
  check marks == 0, $look & ": no scroll bar in a composer one line high"

block marks:
  # (a small mark in a form's field: its own width, not the row's)
  setLook(lookClassic)
  var pillW, badgeW: int
  view = proc () =
    form 0:
      field "State:":
        statusPill("Ready", stGood)
        pillW = ui.lastRect.w
      field "New:":
        badge("3")
        badgeW = ui.lastRect.w
  run(3)
  check pillW < 120 and badgeW < 40, "a pill and a count keep their own width in a field (" & $pillW & ", " & $badgeW & ")"

block rowsAnswer:
  # (a row in an `if`, as a button)
  var opened = 0
  var row: Rect
  view = proc () =
    tableGroup "":
      if tableRow("Account"): inc opened
      row = ui.lastRect
  run(3)
  press(row.x + 40, row.y + row.h div 2)
  check opened == 1, "if tableRow(...): pressed once"

block arabicHeard:
  # (0.99.47: a screen reader in Arabic heard English names on Arabic buttons)
  setUiLanguage("ar", @toolkitArabic, @{"Save": "\u062D\u0641\u0638", "Paid": "\u0645\u062F\u0641\u0648\u0639"})
  accessKeep = true
  var paid = true
  var note = ""
  view = proc () =
    discard button("&Save")
    discard checkbox("&Paid", paid)
    discard searchBox(note)
    discard toolButton(nfSave, "Save")
  run(3)
  var names: seq[string]
  for n in accessLast: names.add n.name
  check "\u062D\u0641\u0638" in names and "\u0645\u062F\u0641\u0648\u0639" in names, "a button and a box read in Arabic"
  check "Save" notin names and "Paid" notin names, "none of them in English"
  check findNode(accessLast, "Save", {arButton}) >= 0, "a script finds a button by the name in the code"
  setUiLanguage("en")

block twiceAsLarge:
  # (0.99.47: at 200 % a message box was twice as wide as its words, two columns' words touched)
  var widths: array[2, int]
  var ask = true
  for i, scale in [100, 200]:
    setUiScale(scale)
    ask = true
    view = proc () =
      discard msgBox(ask, "Report", "Choose a section on the left to edit it.", ["OK"])
    run(4)
    for n in accessLast:
      if n.role in {arDialog, arAlert}: widths[i] = n.w
    ask = false
    run(2)
  setUiScale(100)
  run(2)
  check widths[0] > 0 and abs(widths[1] - 2 * widths[0]) < 24, "a message box at 200 % is twice the one at 100 %: " & $widths

block wordsOnTheirFace:
  # (0.99.47: a cream field in a dark scheme had white words, a heat map's cell too)
  let was = ui.theme
  ui.theme = Dark
  check fieldInk() == ui.theme.fieldText, "no style: the scheme's"
  fieldStyle = ControlStyle(face: paint(color(250, 248, 243)))
  check fieldInk().r < 60, "a light face in a dark scheme: dark words"
  fieldStyle.ink = color(10, 90, 80)
  check fieldInk() == color(10, 90, 80), "the style's own ink"
  fieldStyle = ControlStyle()
  ui.theme = was

echo "test_v09947b: ", passed, " checks passed"
