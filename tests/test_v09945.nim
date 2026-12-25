## 0.99.45: the API made simpler -- `visibleCells` (cells of your own in rows, only those in view,
## a remote's and a keyboard's arrows from cell to cell, the one reached scrolled into view),
## `memoAgain` (a memo's code run again without a counter in its inputs); the web's build of jobs
## without threads (0.99.44's Pages run).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, monotimes]
import retroui
import retroui/[feed, imaging, parts, modern]
import retroui/uirelays/[input, screen]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v0.99.45", 640, 400)
themeFade = 0

# cells of one's own in rows: only those in view, tapped, the arrows from cell to cell
block:
  const n = 200
  var seen: seq[int]
  var clicked = -1
  var focused = -1
  var rects: seq[Rect] = newSeq[Rect](n)
  view = proc () =
    seen.setLen(0)
    focused = -1
    panel(300):
      for c in visibleCells(n, cellH = 80, cellW = 140, key = "films"):
        seen.add c.i
        rects[c.i] = c.r
        fill(c.r, if c.hit.down: color(200, 60, 60) else: color(60, 60, 200))
        if c.hit.clicked: clicked = c.i
        if c.hit.focused: focused = c.i
  run(2)
  let cols = rects[1].y == rects[0].y and rects[0].w >= 140
  check seen.len > 0 and seen.len < 40 and seen[0] == 0 and cols,
        "only the cells in view drawn (" & $seen.len & " of " & $n & "), in rows"
  var perRow = 0
  for i in 0 ..< n:
    if rects[i].y == rects[0].y: inc perRow
  check perRow >= 3, "as many a row as fit (" & $perRow & ")"
  click(rects[perRow + 1])
  run(2)
  check clicked == perRow + 1 and focused == perRow + 1, "a cell tapped: clicked, and the keys on it"
  key(KeyRight)
  run(2)
  check focused == perRow + 2, "Right: the next cell"
  key(KeyDown)
  run(2)
  check focused == 2 * perRow + 2, "Down: the cell under it"
  key(KeyEnd)
  run(4)
  check focused == n - 1 and (n - 1) in seen, "End: the last, scrolled into view"
  key(KeyHome)
  run(4)
  check focused == 0 and 0 in seen, "Home: the first, back in view"
  clicked = -1
  key(KeyEnter)
  run(2)
  check clicked == 0, "Enter: the cell with the keys clicked"

# a list of one's own: one a row, the whole width; Up and Down
block:
  var focused = -1
  var widths: seq[int]
  view = proc () =
    focused = -1
    widths.setLen(0)
    panel(300):
      for c in visibleCells(50, cellH = 40, key = "rows"):
        widths.add c.r.w
        if c.hit.focused: focused = c.i
  run(2)
  check widths.len > 0 and widths[0] > 500, "cellW 0: one a row, the whole width"

# a memo's code run again when told, its inputs the same
block:
  var runs = 0
  view = proc () =
    memo("card", 1):
      inc runs
      label "A card"
  run(3)
  let before = runs
  run(3)
  check runs == before, "a memo kept while its inputs stay"
  memoAgain("card")
  run(2)
  check runs == before + 1, "memoAgain(key): its code ran again, once"
  memoAgain()
  run(2)
  check runs == before + 2, "memoAgain(): every memo's"

# the window's queue kept to one frame by the glass's times (Ramsa TV's 6)
block:
  check framesWaiting(9.0, 8.5, 8.33) == 0, "a frame on time: none waited"
  check framesWaiting(15.0, 8.5, 8.33) == 1, "three quarters of a refresh late: one waited"
  check framesWaiting(25.2, 8.5, 8.33) == 2, "two refreshes: two waited"
  check framesWaiting(25.0, -1, 8.33) == 0, "no least yet: none counted"
  var p = GlassPace()
  let r = 1000 / 120
  discard p.due(r)                              # (the rate learnt)
  var t = getMonoTime()
  for i in 0 ..< 8: p.note(9.0, t)              # (none waiting: the least)
  check not p.due(r), "frames on time: none held"
  for i in 0 ..< 8: p.note(9.0 + 2 * r, t)      # (two waiting since)
  check p.due(r), "eight with frames waiting before them: the next held a refresh"
  t = getMonoTime()
  p.held(t)
  check not p.due(r) and p.holds == 1, "after a hold: the frames given before it not counted"
  for i in 0 ..< 16: p.note(9.0 + r, t)         # (one shorter: 0.99.47 looks at sixteen)
  check p.due(r) and p.verdict == pvKept, "one sooner: still one waiting, held again"
  p.held(getMonoTime())
  t = getMonoTime()
  for i in 0 ..< 16: p.note(9.0 + r, t)         # (no sooner: the queue was not why)
  check not p.due(r) and p.verdict == pvGivenUp, "a hold that brought none sooner: no more of them (0.99.47)"
  for i in 0 ..< 8: p.note(9.0 + r, t)
  check not p.due(r), "... and not held again for it"
  discard p.due(1000 / 60)
  check abs(p.least - 18) < 0.1 and p.holds == 2, "another refresh rate: its least guessed from this one's, the holds kept"

# Jamra 0.8.15's 1: a selectable block in a feed's row takes the mouse's drag and the finger's long
# press; the row's tap only when nothing was chosen
block:
  var f: Feed
  var tapped = -1
  var rb: Rect
  view = proc () =
    tapped = -1
    for i in feed(3, f, key = "jamra15", height = 300):
      htmlBlock("<p>Reply number " & $i & " in the thread</p>", selectable = true, key = "reply" & $i)
      if i == 1: rb = ui.lastRect
    if f.tapped >= 0: tapped = f.tapped
  run(3)
  putClipboardText("")
  let y = rb.y + rb.h div 2
  down(rb.x + 2, y)
  run()
  move(rb.x + rb.w div 2, y)
  run()
  up(rb.x + rb.w div 2, y)
  run()
  check tapped < 0, "a drag over a row's block: no tap of the row"
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText().startsWith("Reply"), "a drag over a row's block chose its words (" &
        getClipboardText() & ")"
  var got = -1
  view = proc () =
    for i in feed(3, f, key = "jamra15", height = 300):
      htmlBlock("<p>Reply number " & $i & " in the thread</p>", selectable = true, key = "reply" & $i)
      if i == 1: rb = ui.lastRect
    if f.tapped >= 0: got = f.tapped
  click(rect(rb.x + 4, y - 2, 4, 4))
  run()
  check got == 1, "a click on a row's block that chose nothing: the row's tap (" & $got & ")"
  ui.touch = true
  run(3)                          # (a finger's rows: 44 points each, the block's place anew)
  putClipboardText("")
  let info = htmlPageInfo("<p>Reply number 1 in the thread</p>", rb.w)
  let w0 = info.words[0].r
  down(rb.x + w0.x + 3, rb.y + w0.y + w0.h div 2)
  run(40)
  check ui.popup != 0, "a finger held on a row's block: its words' menu"
  up(rb.x + w0.x + 3, rb.y + w0.y + w0.h div 2)
  run()
  key(KeyEsc)
  run()
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText() == "Reply", "a finger held on a row's word chose it (" & getClipboardText() & ")"
  key(KeyA, {CtrlPressed})
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText() == "Reply number 1 in the thread", "... in the row held (" & getClipboardText() & ")"
  ui.touch = false
  # (Jamra 0.8.15's 2: one band a line -- the space between two chosen words chosen too)
  let w1 = info.words[1].r
  run(2)
  let pic = framePicture()
  if existsEnv("T45_PIC"): discard savePng(pic, getEnv("T45_PIC"))
  let gx = rb.x + (w0.x + w0.w + w1.x) div 2
  let px = pic.pixelOf(gx * max(1, pxScale), (rb.y + w0.y + w0.h div 2) * max(1, pxScale))
  let sel = ui.theme.select
  check (px and 0xFFFFFF'u32) == ((uint32(sel.r) shl 16) or (uint32(sel.g) shl 8) or uint32(sel.b)),
        "the space between two chosen words: the selection's color (" & toHex(px) & ")"

# Jamra 0.8.15's 3: Gloss's side menu items in a column of the app's own, no sideMenuBack -- the
# window's ink, readable; over a sideMenuBack, white on the charcoal as before
block:
  setLook(lookGloss)
  var plain, onBack: Rect
  view = proc () =
    col(200):
      discard sideMenuItem("Inbox", detail = "4")
      plain = ui.lastRect
      sideMenuBack(rect(layoutX(), layoutY(), layoutWidth(), dp(60)))
      discard sideMenuItem("Archive")
      onBack = ui.lastRect
  run(3)
  let pic = framePicture()
  if existsEnv("T45_GLOSS"): discard savePng(pic, getEnv("T45_GLOSS"))
  proc lumas(r: Rect): tuple[lo, hi: int] =
    result = (255, 0)
    let s = max(1, pxScale)
    for y in r.y + 2 ..< r.y + r.h - 2:
      for x in r.x + dp(14) ..< r.x + r.w div 2:
        let p = pic.pixelOf(x * s, y * s)
        let l = int(((p shr 16) and 255) * 3 + ((p shr 8) and 255) * 6 + (p and 255)) div 10
        result.lo = min(result.lo, l)
        result.hi = max(result.hi, l)
  let a = lumas(plain)
  let b = lumas(onBack)
  check a.lo < 90 and a.hi < 250, "Gloss's item on the window: dark words, no white ones (" & $a & ")"
  check b.hi > 230 and b.lo < 90, "... over a sideMenuBack: white words on the charcoal (" & $b & ")"
  setLook(lookClassic)

# Jamra 0.8.15's 4: a finger by the press, not by the system -- a desktop's touch screen's press
# (`Event.fromFinger`: Windows' touch, X11's XInput 2, Wayland's wl_touch) is a finger's
block:
  ui.touch = false
  var held, wasFinger = false
  var box: Rect
  view = proc () =
    box = place(200, 40)
    let h = interact(idOf("finger45"), box)
    if h.held: held = true
    if ui.mouseDown and finger(): wasFinger = true
  run(2)
  let fx = box.x + 20
  let fy = box.y + 20
  queue.add Event(kind: MouseMoveEvent, x: fx, y: fy, fromFinger: true)
  queue.add Event(kind: MouseDownEvent, x: fx, y: fy, button: LeftButton, clicks: 1, fromFinger: true)
  run(40)
  check wasFinger and not canHover(), "a desktop's finger: `finger()` while it is down, no hover"
  check held, "... held still: a long press, as a phone's"
  queue.add Event(kind: MouseUpEvent, x: fx, y: fy, button: LeftButton, fromFinger: true)
  run(2)
  check fingersSeen, "... a finger seen: the places kept for its snap"
  wasFinger = false
  down(fx, fy)
  run()
  check not wasFinger and canHover(), "the mouse after it: not a finger, hover again"
  up(fx, fy)
  run()

# after a design's before and after: a message's box one line high that grows (`composer`), a folding section header
# (`sideMenuSection`), "••• Working" (`workingDots`)
block:
  setLook(lookWeb)
  var draft = ""
  var ev: ComposerEvent
  var box: Rect
  var sentText = ""
  view = proc () =
    ev = composer(draft, "Ask anything", maxLines = 4)
    box = ui.lastRect
    if ev.sent: sentText = ev.text
  run(2)
  check box.h == dp(44), "a composer at rest: one line, 44 points (" & $box.h & ")"
  click(rect(box.x + dp(60), box.y, 10, box.h))
  typeText("Hello")
  run()
  key(KeyEnter)
  run()
  check sentText == "Hello" and draft == "", "Enter sends: its text given, the box emptied (" & sentText & ")"
  typeText("one")
  run()
  key(KeyEnter, {ShiftPressed})
  run()
  typeText("two")
  run(2)
  check draft == "one\ntwo" and box.h > dp(44), "Shift+Enter: a new line, the box a line taller (" &
        escape(draft) & " " & $box.h & ")"
  let two = box.h
  draft = "a long line " & repeat("of words that wrap ", 40)
  run(2)
  check box.h > two and box.h <= dp(20) + 4 * FontH, "as the words wrap it grows, to its 4 lines at most (" &
        $box.h & ")"
  draft = ""
  var stopped = false
  view = proc () =
    if composer(draft, "Ask anything", busy = true).stop: stopped = true
    box = ui.lastRect
  run(2)
  click(rect(box.x + box.w - dp(30), box.y + box.h - dp(30), dp(20), dp(20)))
  check stopped, "busy: its send button is a stop button"
  # (a section's header that folds what is under it)
  var open = true
  var rows = 0
  var head: Rect
  view = proc () =
    rows = 0
    let o = sideMenuSection("Recents", open)
    head = ui.lastRect
    if o:
      for t in ["Rooms", "Kitchen", "Spa"]:
        discard sideMenuItem(t)
        inc rows
  run(2)
  check rows == 3, "an open section: its items"
  click(head)
  run(2)
  check not open and rows == 0, "a click on its header folds it"
  # (at work)
  view = proc () =
    workingDots()
  ui.wakeAt = 0
  run(2)
  check ui.lastRect.w > 0 and (not smoothScrolling or ui.wakeAt > 0), "workingDots: drawn, and moving"
  setLook(lookClassic)

# Jamra 0.8.16
proc lumaAt(x, y: int): int =
  let p = framePicture().pixelOf(x * max(1, pxScale), y * max(1, pxScale))
  int(((p shr 16) and 255) * 3 + ((p shr 8) and 255) * 6 + (p and 255)) div 10
block:
  # (1: the blur's cheap form keeps a dimming's alpha -- the page dimmed, not black)
  setLook(lookClassic)
  cheapGlass = true
  var dimR: Rect
  view = proc () =
    dimR = place(200, 60)
    fill(dimR, color(255, 255, 255))
    backdropBlur(dimR, 8, withAlpha(color(0, 0, 0), 90))
  run(2)
  let l = lumaAt(dimR.x + 100, dimR.y + 30)
  check l > 120 and l < 200, "a dimming blurred where blur costs too much: the page dimmed, not black (" & $l & ")"
  cheapGlass = false
  # (2: one key for all the rows -- only the row lifted draws its menu, and its choice comes once)
  var rowsR: array[3, Rect]
  var chosen = 0
  view = proc () =
    for i in 0 .. 2:
      rowsR[i] = place(300, 40)
      label("Story " & $i)
      if liftMenu(rowsR[i], "stories", ["Save", "Share"], radius = 0) >= 0: inc chosen
  run(2)
  queue.add Event(kind: MouseMoveEvent, x: rowsR[1].x + 20, y: rowsR[1].y + 20)
  queue.add Event(kind: MouseDownEvent, x: rowsR[1].x + 20, y: rowsR[1].y + 20, button: RightButton)
  queue.add Event(kind: MouseUpEvent, x: rowsR[1].x + 20, y: rowsR[1].y + 20, button: RightButton)
  run(20)
  check liftedItem() == "stories", "a right click on a row: lifted"
  let rowH = CtrlH + dp(8)
  click(rect(rowsR[1].x + 20, rowsR[1].y + rowsR[1].h + dp(10) + rowH div 2 - 2, 10, 4))
  run(2)
  check chosen == 1, "one key for every row: the menu drawn and its choice given once (" & $chosen & ")"
  # (4: the band under the system's navigation bar)
  mobileStyle.systemNavBar = color(10, 120, 200)
  let plainLayout = windowRelays.getWindowLayout
  windowRelays.getWindowLayout = proc (): ScreenLayout =
    result = plainLayout()
    result.safeBottom = 24                     # (a phone's navigation bar at the foot)
  queue.add Event(kind: WindowResizeEvent, x: ui.w, y: ui.h)
  view = proc () = label("A page")
  run(2)
  let p = framePicture().pixelOf(5 * max(1, pxScale), (ui.h - 6) * max(1, pxScale))
  check (p and 0xFFFFFF'u32) == 0x0A78C8'u32, "MobileStyle.systemNavBar: the band under the navigation bar (" &
        toHex(p) & ")"
  windowRelays.getWindowLayout = plainLayout
  queue.add Event(kind: WindowResizeEvent, x: ui.w, y: ui.h)
  run(2)
  mobileStyle.systemNavBar = Color()
  # (5: the status bar's band in the Web look: the window's color)
  setLook(lookWeb)
  check statusBarColor() == ui.theme.window, "the Web look's status bar: the window's color, no gray band"
  # (6: a tool button with a word in Glass: a pill, not a circle under it)
  setLook(lookGlass)
  var tb: Rect
  view = proc () =
    discard toolButton("All saved", down = true)
    tb = ui.lastRect
  run(3)
  let bg = lumaAt(tb.x - dp(6), tb.y + tb.h div 2)
  let edge = lumaAt(tb.x + dp(4), tb.y + tb.h div 2)
  check abs(edge - bg) > 3, "Glass: a word's tool button a pill reaching its ends (" & $bg & " " & $edge & ")"
  # (7: Gloss's side menu neutral whatever the accent)
  setLook(lookGloss)
  let wasTheme = ui.theme
  ui.theme.accent = color(240, 140, 20)
  var sb: Rect
  view = proc () =
    sb = place(120, 40)
    sideMenuBack(sb)
  run(2)
  let q = framePicture().pixelOf((sb.x + 60) * max(1, pxScale), (sb.y + 20) * max(1, pxScale))
  check (q and 0xFFFFFF'u32) == 0x2C2D30'u32, "Gloss's side menu: its charcoal, not the accent's (" & toHex(q) & ")"
  ui.theme = wasTheme
  setLook(lookClassic)

# Jamra 0.8.17: what an app drew by hand to follow a look
block:
  # (1, 2: a bar of the app's own controls, its words in the bar's ink, as tall as they are)
  setLook(lookGloss)
  var ink, after: Color
  var barR, tb: Rect
  view = proc () =
    appBar:
      row([0, -1, 0]):
        discard toolButton(nfChevronLeft, "Back")
        col(0):
          label("A story's title")
          label("news.example.com")
        tb = ui.lastRect
        discard toolButton(nfShare, "Share")
      ink = barInk()
    barR = ui.lastRect
    after = ui.theme.text
    label("The page")
  run(3)
  check ink == titleColors(true).fg and after != ink, "appBar: words on it in the bar's ink, the page's after"
  let wide = bleed(rect(Pad + ui.safe.left, 40, ui.w - 2 * Pad - ui.safe.left - ui.safe.right, 30))
  check wide.x == ui.winX and wide.w == ui.w, "bleed: a band at the content's edges drawn to the window's"
  # (3, 4: a row whose content is the body; a header alone in the group's style)
  setLook(lookClassic)
  var rowR: Rect
  var hit: TableHit
  var inner = false
  var rowInk: Color
  view = proc () =
    tableHeader("Top stories")
    tableGroup(""):
      hit = tableItem("s1"):
        label("news.example.com")
        label("A headline of the story")
        label("120 points · 48 comments")
        rowInk = ui.theme.text
        if button("Save"): inner = true
      rowR = ui.lastRect
  run(3)
  check rowR.h >= 3 * FontH + CtrlH, "tableItem: as tall as its content (" & $rowR.h & ")"
  var clicked = false
  view = proc () =
    tableGroup(""):
      let h = tableItem("s1"):
        label("news.example.com")
        label("A headline of the story")
        label("120 points · 48 comments")
        if button("Save"): inner = true
      if h.clicked: clicked = true
      rowR = ui.lastRect
  run(2)
  click(rect(rowR.x + rowR.w - dp(30), rowR.y + dp(6), 4, 4))
  check clicked and not inner, "a click on the row: its `clicked`"
  clicked = false
  inner = false
  # (the button in it: its own press, not the row's)
  var btn: Rect
  view = proc () =
    tableGroup(""):
      let h = tableItem("s1"):
        label("news.example.com")
        if button("Save"): inner = true
        btn = ui.lastRect
      if h.clicked: clicked = true
  run(2)
  click(btn)
  check inner and not clicked, "a button in the row: its own press, the row not clicked"
  var selInk: Color
  view = proc () =
    tableGroup(""):
      discard tableItem("s2", true):
        label("Chosen")
        selInk = hereInk()
  run(2)
  check selInk == ui.theme.selectText, "selected: its words in the highlight's ink"
  # (5: swiped past the line, done; short of it, back)
  var sc: SwipeCommit
  var rr: Rect
  var done = sdNone
  view = proc () =
    rr = place(0, dp(60), fill = true)
    sc = swipeCommit(rr, "story7", trailing = "Hide", leading = "Save")
    if sc.done != sdNone: done = sc.done
  run(2)
  let y = rr.y + rr.h div 2
  down(rr.x + rr.w - 20, y)
  run()
  move(rr.x + rr.w div 2, y)
  run()
  move(rr.x + 40, y)
  run()
  check sc.armed and sc.face.x < rr.x - rr.w div 3, "swipeCommit: the row with the finger, past the line armed"
  up(rr.x + 40, y)
  run()
  check done == sdLeft, "let go past the line: the trailing action done"
  done = sdNone
  run(20)
  down(rr.x + 20, y)
  run()
  move(rr.x + 60, y)
  run()
  up(rr.x + 60, y)
  run(20)
  check done == sdNone and sc.face.x == rr.x, "short of the line: nothing done, it glides back"
  # (6: a split bar in the look's style, its grip seen)
  setLook(lookWeb)
  var pos = 200
  var wholeR: Rect
  view = proc () =
    split(pos, 200):
      label("List")
    do:
      label("Page")
    wholeR = ui.lastRect
  run(3)
  let gx = Pad + ui.safe.left + pos + splitBar() div 2
  var found = false
  for yy in 40 .. 240:
    if lumaAt(gx, yy) < lumaAt(gx - dp(12), yy) - 20: found = true
  check found, "a split bar in the Web look: its grip seen at rest"
  setLook(lookClassic)

echo "test_v09945: ", passed, " checks passed"
