## What 0.99.53 brought, most of it what Qaws found (a browser on a tablet): a finger that says it is one, a button
## held long and let go, a bar's buttons that leave a page its keyboard, a press beside a card over a page, menus
## over the keyboard, dialogs by the window's width, a button for the rest of its line.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/sets
import retroui, retroui/uirelays/[input, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var sent: seq[string]
underForward = proc (key: string; action, x, y: int) {.nimcall.} =
  sent.add key & " " & $action

fakeDriver()
startApp("0.99.53", W, H)

proc still(ms: int) =
  ## (a finger that rests: the frames go on)
  let until = ticks + ms
  while ticks < until: run()

# ---- a finger on a phone's screen is one ----------------------------------------------------------------------------
block:
  setTouchScreen(true)
  view = proc () = label("page")
  run(2)
  down(50, 50); run()
  check pointerIsFinger and finger(), "a finger's press on a touch screen: pointerIsFinger"
  move(60, 50); run()
  check pointerIsFinger, "... as it moves"
  up(60, 50); run()
  queue.add Event(kind: MouseMoveEvent, x: 80, y: 80, fromMouse: true)
  run()
  check not pointerIsFinger and canHover(), "a mouse moved there: not a finger, it hovers"

# ---- a button held long is pressed as it is let go -------------------------------------------------------------------
block:
  var clicks, holds, menuPicks: int
  var on: bool
  var b, sw, m, row, own: Rect
  var ownClicks: int
  view = proc () =
    if button("Reload"): inc clicks
    b = ui.lastRect
    checkbox("Desktop site", on)
    sw = ui.lastRect
    if button("With a menu"): inc menuPicks
    m = ui.lastRect
    if takeHold(m): openPopupMenu("held", m.x, m.y + m.h)
    popupMenu("held"):
      discard menuItem("One")
      discard menuItem("Two")
    own = place(200, dp(48))
    if interact(idOf("own"), own).clicked: inc ownClicks
  for look in UiLook:
    uiLook = (look)
    clicks = 0
    menuPicks = 0
    ownClicks = 0
    on = false
    run(2)
    let c = (b.x + b.w div 2, b.y + b.h div 2)
    down(c[0], c[1]); run(); up(c[0], c[1]); run()
    check clicks == 1, $look & ": a button tapped"
    down(c[0], c[1]); run()
    still(900)
    check longPressed() and clicks == 1, $look & ": held, not pressed yet"
    up(c[0], c[1]); run()
    check clicks == 2, $look & ": let go after 0.9 s: pressed"
    run(2)
    check clicks == 2, $look & ": once"
    down(c[0], c[1]); run()
    still(900)
    move(W - 5, H - 5); run()
    up(W - 5, H - 5); run()
    check clicks == 2, $look & ": let go elsewhere: not pressed"
    down(sw.x + dp(8), sw.y + sw.h div 2); run()
    still(900)
    up(sw.x + dp(8), sw.y + sw.h div 2); run()
    check on, $look & ": a check box held and let go is ticked"
    down(m.x + m.w div 2, m.y + m.h div 2); run()
    still(900)
    check ui.popup != 0, $look & ": a button with a menu of its own, held: its menu"
    up(m.x + m.w div 2, m.y + m.h div 2); run()
    check menuPicks == 0, $look & ": ... and not pressed too"
    ui.popup = 0
    run(2)
    down(own.x + 20, own.y + 10); run()
    still(900)
    up(own.x + 20, own.y + 10); run()
    check ownClicks == 0, $look & ": a control of one's own without `holdToo`: a long press is no click, as before"
  uiLook = (lookClassic)

# ---- a bar over a page: the page keeps its keyboard ------------------------------------------------------------------
block:
  transparentFrame = true
  let spot = rect(0, 100, W, H - 100)
  var plain, kept, picks: int
  var pr, kr, item: Rect
  view = proc () =
    underView("web:a", spot, keys = true)
    row([120, 120, -1]):
      if button("Plain"): inc plain
      pr = ui.lastRect
      keepsKeys:
        if button("Copy"): inc kept
        kr = ui.lastRect
        if button("More"): openPopupMenu("more", ui.lastRect.x, ui.lastRect.y + ui.lastRect.h)
        item = ui.lastRect
        popupMenu("more"):
          if menuItem("Pick"): inc picks
  run(2)
  click(rect(200, 300, 10, 10))
  check underHasKeys() == "web:a", "a press in a page's box: the page has the keyboard"
  click(kr)
  check kept == 1 and underHasKeys() == "web:a", "keepsKeys: a button pressed, the page still has it"
  click(item)
  run(2)
  check ui.popup != 0 and underHasKeys() == "web:a", "... its menu open"
  let at = ui.popupRect
  click(rect(at.x + 4, at.y + 4, 40, dp(30)), dx = 8)
  check picks == 1 and underHasKeys() == "web:a", "... and an item of it chosen"
  run(2)
  click(pr)
  check plain == 1 and underHasKeys() == "", "without it a button takes the keyboard back, as before"

# ---- a press beside a card that floats over a page --------------------------------------------------------------------
block:
  let spot = rect(0, 60, W, H - 60)
  let card = rect(120, 120, 220, 160)
  var open = true
  var beside: int
  view = proc () =
    underView("web:a", spot, keys = true)
    if open:
      beginFloating(card)
      fill(card, color(255, 255, 255))
      endFloating()
      if pressedBeside(card):
        inc beside
        open = false
  run(3)
  sent.setLen 0
  click(rect(160, 200, 10, 10))
  check open and sent.len == 0, "a press on the card's bare face: neither the page's under it nor beside it"
  click(rect(400, 330, 10, 10))
  check not open and beside == 1, "a press on the page beside it: the card hears of it"
  check sent.len > 0, "... and the page has it"
  open = true
  run(2)
  click(rect(20, 20, 10, 10))
  check not open and beside == 2, "a press on the app's own page beside it too"

# ---- menus over the on-screen keyboard, dialogs over it -----------------------------------------------------------------
var keysHigh = 0
block:
  let was {.global.} = windowRelays.getWindowLayout
  windowRelays.getWindowLayout = proc (): ScreenLayout {.nimcall.} =
    result = was()
    result.touch = true
    result.safeBottom = keysHigh
  proc keyboard(high: int) =
    keysHigh = high
    queue.add Event(kind: WindowResizeEvent, x: W, y: H)
    run(2)
  var sel = 0
  var text = ""
  var b, cb: Rect
  var dlg = false
  var dr: Rect
  view = proc () =
    space(dp(90))
    edit(text)
    b = ui.lastRect
    combo(["One", "Two", "Three", "Four", "Five", "Six"], sel)
    cb = ui.lastRect
    popupMenu("big"):
      for i in 1 .. 5: discard menuItem("Item " & $i)
    dialog(dlg, "Name", 240):
      edit(text)
      dr = ui.lastRect
  for look in UiLook:
    uiLook = (look)
    keyboard(0)
    check popupFoot() == ui.h, $look & ": no keyboard: menus reach the window's foot"
    click(b)
    let high = H div 2
    keyboard(high)
    check keyboardUp() and popupFoot() == H - high, $look & ": the keyboard up: as far as its top"
    openPopupMenu("big", 40, H - high - dp(20))
    run(4)
    check ui.popup != 0 and ui.popupRect.w > 0 and ui.popupRect.y + ui.popupRect.h <= H - high + dp(12),
          $look & ": a menu over the keyboard (" & $ui.popupRect & ")"
    ui.popup = 0
    run(2)
    dlg = true
    run(4)
    click(dr)
    run(3)
    check keyboardUp() and dr.y + dr.h < H - high, $look & ": a dialog's box over the keyboard (" & $dr & ")"
    dlg = false
    run(2)
  uiLook = (lookClassic)
  windowRelays.getWindowLayout = was

# ---- the app sent away with a word still composed ----------------------------------------------------------------------
var draft = ""
var kept = "?"
block:
  var b: Rect
  view = proc () =
    edit(draft)
    b = ui.lastRect
  pauseHooks.add proc () {.nimcall.} = kept = draft
  run(2)
  click(b)
  # (Android's side: the word settled as the activity pauses, then the pause -- in one frame's events)
  queue.add Event(kind: TextEditingEvent, composing: "bread", x: 5)
  run(2)
  queue.add Event(kind: TextEditingEvent, composing: "", x: 0)
  for part in ["bre", "ad"]:
    var e = Event(kind: TextInputEvent)
    for i, c in part: e.text[i] = c
    queue.add e
  queue.add Event(kind: AppPauseEvent)
  run(3)
  check draft == "bread" and kept == "bread", "the word still composed is in the box as the app's pause hook runs (" & kept & ")"
  queue.add Event(kind: AppResumeEvent)
  run(2)

# ---- a button for the rest of its line -----------------------------------------------------------------------------------
block:
  var r: array[4, Rect]
  var room: int
  view = proc () =
    room = available()
    button("Whole", w = -1)
    r[0] = ui.lastRect
    button("Own")
    r[1] = ui.lastRect
    button("Icon", icNew, w = -1)
    r[2] = ui.lastRect
    row([100, -1]):
      label("Name")
      button("Rest", w = -1)
      r[3] = ui.lastRect
  for look in UiLook:
    uiLook = (look)
    run(2)
    check r[0].w == room and r[2].w == room, $look & ": w = -1: the rest of the line (" & $r[0].w & ")"
    check r[1].w < room div 2, $look & ": w = 0: its words' width"
    check r[3].x + r[3].w == r[0].x + r[0].w, $look & ": ... in a row, up to its end"
  uiLook = (lookClassic)

# ---- more controls of one name than the frame's table of ids had places ---------------------------------------------------
block:
  var ids, first: seq[Id]
  var failed = 0
  view = proc () =
    ids.setLen(0)
    for i in 0 ..< 1500:
      let next = peekId(fnv("Same"))
      ids.add makeId(fnv("Same"))
      if ids[^1] != next: inc failed
    for i in 0 ..< 300: ids.add makeId(fnv("Row " & $i))
  run(1)
  first = ids
  run(2)
  check failed == 0, "the next control's id is the one said before it is drawn"
  check toHashSet(ids).len == 1800, "1,800 controls, 1,500 of one name: an id each (" & $toHashSet(ids).len & ")"
  check ids == first, "... the same every frame"

echo "0.99.53: ", passed, " checks passed"
