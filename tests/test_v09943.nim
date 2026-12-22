## 0.99.43: every kind of control drawn the app's own way -- `styleAll` from a few colors, or a
## style of each kind: check boxes, radio buttons, tool buttons, links, chips, tags, cards, tabs,
## the chosen row of a list, menus, progress bars, message bubbles, sheets and tooltips, as
## buttons, segments, switches, sliders and fields were; `styleNone` gives them back to the look.
## A scheme's fade at rest runs to its end. DartNative's ideas: Enter as Send, a control's own
## actions for screen readers (a swipe's, Move up and down), test ids, the app's notification
## channels. Jamra's: an htmlBlock's text chosen, a feed's row held, the system's look asked
## anew as the app comes back.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import retroui/[dashboard, mobile, morecontrols, extras, inspect, notify, assistant, picture, mapview, webread,
                feed, system]
import retroui/uirelays/[access, input]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed

fakeDriver()
startApp("v0.99.43", 480, 360)
themeFade = 0

proc rgb(c: Color): uint32 = (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)

let accent = color(102, 53, 174)
let face = color(255, 255, 255)

# every kind at once, from a few colors
block:
  var on = true
  var r = 1
  var rs: array[8, Rect]
  var q = 0
  view = proc () =
    styleAll(accent, face = face, radius = 6)
    discard checkbox("Breakfast", on)
    rs[0] = ui.lastRect
    discard radio("Per night", r, 1)
    rs[1] = ui.lastRect
    discard chips(["Base", "All"], [true, false])
    rs[2] = ui.lastRect
    progress(1.0, showText = false)
    rs[3] = ui.lastRect
    messageBubble("Mine", bkMine)
    rs[4] = ui.lastRect
    surfaceCard("Tonight"):
      label "41.000"
    rs[5] = ui.lastRect
    discard tabStrip(["Rates", "Notes"], q, closable = false, addButton = false)
    rs[6] = ui.lastRect
  run(2)
  let a = rgb(accent)
  let cb = rs[0]
  let box = checkSize()
  check px(cb.x + box div 2, cb.y + (cb.h - box) div 2 + 2) == a, "a check box on: the accent"
  let rb = rs[1]
  check px(rb.x + 2, rb.y + rb.h div 2) == a, "a radio button chosen: the accent round its dot"
  check px(rs[3].x + rs[3].w div 2, rs[3].y + rs[3].h div 2) == a, "a progress bar done: the accent"
  let mine = rs[4]
  check px(mine.x + mine.w - dp(30), mine.y + dp(6)) == a, "my message: the accent"
  check px(rs[5].x + rs[5].w div 2, rs[5].y + rs[5].h - dp(4)) == rgb(face), "a card: the face"
  check checkStyle.styleOn and toolStyle.styleOn and linkStyle.styleOn and chipStyle.styleOn and
        cardStyle.styleOn and tabStyle.styleOn and listStyle.styleOn and menuStyle.styleOn and
        progressStyle.styleOn and bubbleStyle.styleOn and sheetStyle.styleOn and tipStyle.styleOn and
        buttonStyle.styleOn and segmentStyle.styleOn and switchStyle.styleOn and sliderStyle.styleOn and
        fieldStyle.styleOn and scrollStyle.styleOn, "styleAll sets every kind"

# a style of one kind: a chosen tab, a chip, a tool button switched on
block:
  var q = 1
  var tabsR, chipR, toolR: Rect
  let chosen = color(200, 40, 60)
  view = proc () =
    styleNone()
    styled(tabStyle, ControlStyle(face: paint(color(230, 230, 230)), selected: paint(chosen))):
      discard tabStrip(["One", "Two"], q, closable = false, addButton = false)
      tabsR = ui.lastRect
    styled(chipStyle, ControlStyle(face: paint(color(240, 240, 240)), selected: paint(chosen))):
      discard chips(["On"], [true])
      chipR = ui.lastRect
    styled(toolStyle, ControlStyle(face: paint(withAlpha(face, 1)), selected: paint(chosen))):
      discard toolButton("B", "Bold", down = true)
      toolR = ui.lastRect
  run(2)
  var seen = false
  for x in tabsR.x ..< tabsR.x + tabsR.w:
    if px(x, tabsR.y + tabsR.h div 2) == rgb(chosen): seen = true
  check seen, "the chosen tab in tabStyle's selected"
  check px(chipR.x + 3, chipR.y + chipR.h div 2) == rgb(chosen) or
        px(chipR.x + dp(4), chipR.y + chipR.h div 2) == rgb(chosen), "a chosen chip in chipStyle's selected"
  check px(toolR.x + toolR.w div 2, toolR.y + 2) == rgb(chosen), "a tool button switched on in toolStyle's selected"

# a list's chosen row and a menu's face
block:
  var sel = 1
  var lr: Rect
  let rowC = color(20, 140, 90)
  view = proc () =
    styleNone()
    styled(listStyle, ControlStyle(selected: paint(rowC), face: paint(face), radius: 4)):
      discard listbox(["A", "B", "C"], sel, rows = 3)
      lr = ui.lastRect
  run(2)
  var hits = 0
  for y in lr.y ..< lr.y + lr.h:
    if px(lr.x + lr.w div 2, y) == rgb(rowC): inc hits
  check hits >= ItemH - dp(2) - 2, "a list's chosen row in listStyle's selected (" & $hits & " rows)"

# back to the look
block:
  view = proc () =
    styleAll(accent)
    styleNone()
  run(1)
  check not checkStyle.styleOn and not cardStyle.styleOn and not buttonStyle.styleOn and
        not tipStyle.styleOn, "styleNone: the look's again"

# a scheme's fade begun at rest: each of its frames asks for the next -- from that frame's time, not
# the frame before's (Rate Monitor: the frames stopped after three, the window in the fade's first
# colors) -- and it ends in the scheme, the ground under the page too
block:
  styleNone()
  let lightT = harmonyScheme(accent, color(247, 247, 251), color(34, 28, 52), dark = false)
  let darkT = harmonyScheme(color(182, 148, 255), color(17, 14, 24), color(236, 232, 246), dark = true)
  var dark = false
  view = proc () =
    schemePair(lightT, darkT, followSystem = false, useDark = dark)
    label "Rates"
  themeFade = 220
  run(4)
  check ui.theme == lightT, "the light one first"
  dark = true
  atomicStoreN(addr ticks, ticks + 2000, ATOMIC_RELAXED)    # (at rest a while)
  run(1)
  var frames = 0
  while themeFading() and frames < 40:
    check ui.wakeAt > ui.now, "the fade's next frame asked (frame " & $frames & ")"
    atomicStoreN(addr ticks, ticks + 30, ATOMIC_RELAXED)    # (a frame of 46 ms)
    run(1)
    inc frames
  check not themeFading() and frames in 2 .. 20, "the fade ended (" & $frames & " frames)"
  check ui.theme == darkT, "the dark one at its end"
  run(1)
  check px(W - 4, H - 4) == rgb(darkT.window), "the ground under the page the dark one's"
  themeFade = 0

# a message's box: its keyboard's Enter says Send
block:
  var draft = ""
  view = proc () =
    textKeyboard(kbText, keSend)
    edit(draft)
    ui.focus = ui.lastId
  run(3)
  check EnterSend in keyboardFlagsNow(), "keSend: the keyboard's Enter says Send"

# a control's own actions and its test id, as a screen reader and a test see them
block:
  accessKeep = true
  var asked = -1
  var archived, deleted = 0
  var mails = @["Rates for Friday", "Crowne Plaza", "Radisson"]
  var editing = false
  var moved: tuple[moved: bool; a, b: int]
  view = proc () =
    if button("Send"): discard
    testId("send")
    tableGroup("Inbox"):
      for m in mails:
        discard tableRow(m)
        let k = accessActions(["Archive", "Delete"])
        if k == 0: inc archived
        elif k == 1: inc deleted
    let s = swipeActions(place(0, dp(40), fill = true), "story", ["Hide"], ["Save"], label = "A story")
    if s.lead >= 0: asked = 100 + s.lead
    if s.action >= 0: asked = s.action
    editTableGroup("Order", editing):
      for m in mails: discard tableRow(m, key = "order:" & m)
    let m = tableMoved()
    if m.moved: moved = m
  run(3)
  let t = accessLast
  let send = findNode(t, "send")
  check send >= 0 and t[send].testId == "send" and t[send].name == "Send", "testId: found by it"
  let row = findNode(t, "Crowne Plaza", {arListItem})
  check row >= 0 and t[row].actions == @["Archive", "Delete"], "a row's own actions: " & $(if row >= 0: t[row].actions else: @[])
  accessRequests.add AccessRequest(action: aaCustom, id: t[row].id, num: 1)
  run(2)
  check deleted == 1 and archived == 0, "the screen reader's Delete: the row's action 1"
  let story = findNode(t, "A story")
  check story >= 0 and accessLast[story].actions == @["Save", "Hide"], "a swipe's actions: leading, then trailing"
  accessRequests.add AccessRequest(action: aaCustom, id: accessLast[story].id, num: 0)
  run(2)
  check asked == 100, "a swipe's leading action asked by the screen reader (" & $asked & ")"
  editing = true
  run(3)
  var second = -1
  var k = 0
  for i, n in accessLast:
    if n.name == "Crowne Plaza" and n.role == arListItem:
      if k == 1: second = i
      inc k
  check second >= 0 and accessLast[second].actions == @["Delete", "Move up", "Move down"],
        "an edited row's actions: Delete, Move up, Move down"
  accessRequests.add AccessRequest(action: aaCustom, id: accessLast[second].id, num: 1)
  run(3)
  check moved.moved and moved.a == 1 and moved.b == 0, "Move up: the row from 1 to 0 (" & $moved & ")"
  accessKeep = false

# a picture's place in the app's own looks: while it comes, and when it could not be had
var lookLoading, lookFailed = 0
var failedWhy = ""
block:
  pictureLoadingLook = proc (r: Rect; radius: float) = inc lookLoading
  pictureFailedLook = proc (r: Rect; src, why: string) =
    inc lookFailed
    failedWhy = why
  let missing = getTempDir() / "retro-v09943-none.png"
  view = proc () =
    picture(missing, 80, 60)
  var n = 0
  while lookFailed == 0 and n < 200:
    run(1)
    os.sleep(5)
    inc n
  check lookLoading > 0, "the app's look while a picture comes"
  check lookFailed > 0 and failedWhy.len > 0, "the app's look of a picture that failed (" & failedWhy & ")"
  pictureLoadingLook = nil
  pictureFailedLook = nil

# a country's regions as a map: Oman's governorates by value, chosen, by the keys and a screen reader
var oman = MapState(shapes: regionShapes("OM"))
var omanPicked: seq[string]
var omanEv: MapEvent
var omanId: Id
block:
  check oman.shapes.country == "OM", "regionShapes: Oman's"
  view = proc () =
    omanEv = mapView(oman, height = 260, values = [("Muscat", 120.0), ("Dhofar", 40.0), ("OM-BU", 10.0)],
                     chosen = omanPicked)
    omanId = ui.lastId
    if omanEv.clicked and omanEv.code.len > 0: toggleChosen(omanPicked, omanEv.code)
  run(3)
  # (the world's lookups untouched by it)
  check countryIndex("OM") >= 0 and countryName("OMN") == "Oman", "the world's lookups after a region map"
  let mr = ui.lastRect
  # Muscat's middle, by its label: a click chooses it
  let p = mapPoint(oman, 23.55, 58.4)
  check p.x > mr.x and p.x < mr.x + mr.w and p.y > mr.y and p.y < mr.y + mr.h, "Muscat in the view"
  click(rect(p.x - 2, p.y - 2, 4, 4), dx = 2)
  run(2)
  check omanPicked == @["OM-MA"], "a click on Muscat chooses it (" & $omanPicked & ")"
  # the keys: the focus, an arrow to the next governorate, Enter chooses it too
  ui.focus = omanId
  key(KeyLeft)
  run(2)
  key(KeyEnter)
  run(2)
  check omanPicked.len == 2 and omanPicked[0] == "OM-MA" and omanPicked[1].startsWith("OM-"),
        "an arrow, then Enter: another governorate chosen (" & $omanPicked & ")"
  # a screen reader: a node each governorate, Muscat chosen; its press a click
  accessKeep = true
  run(2)
  let t = accessLast
  let mus = findNode(t, "Muscat", {arListItem})
  check mus >= 0 and asSelected in t[mus].states and t[mus].value == "120", "Muscat read with its value, chosen"
  var other = -1
  var items = 0
  for i, n in t:
    if n.role == arListItem:
      inc items
      if asSelected notin n.states and other < 0: other = i
  check items == 11 and other >= 0, "a node each governorate (" & $items & ")"
  let before = omanPicked.len
  accessRequests.add AccessRequest(action: aaPress, id: t[other].id)
  run(2)
  check omanPicked.len == before + 1, "the screen reader's press chooses " & t[other].name & " (" & $omanPicked & ")"
  accessKeep = false

# a part of the world: the Gulf, the rest faint
var gulf = MapState()
block:
  view = proc () = discard mapView(gulf, height = 240)
  run(2)
  showPart(gulf, wpGcc, alone = true)
  run(2)
  check gulf.zoom > 3 and gulf.only.len == 6, "the Gulf's countries fill the view (zoom " & $gulf.zoom & ")"
  check partCountries(wpMiddleEast).len > 10 and "OM" in partCountries(wpGcc), "a part's countries"

# a widget bound to a copy made in the frame, the copy somewhere else each frame (another call
# path): its id by its place among the others -- a press in one frame and its release in the next
# are one click
var flag = false
var flagRect: Rect
var depthNow = 0
proc flagRow(depth: int) =
  var pad: array[48, int]       # (each level deeper on the stack)
  pad[depth mod 48] = depth
  if depth > 0: flagRow(depth - 1)
  else:
    var on = flag
    if checkbox("Flag", on): flag = on
    flagRect = ui.lastRect
  if pad[0] < 0: echo pad[1]
block:
  view = proc () =
    inc depthNow
    flagRow(depthNow mod 3)
  run(2)
  click(flagRect, dx = 6)
  run(3)
  check flag, "a copy somewhere else each frame: its click taken"

# a page read with no window: Android's (0.99.44: and Linux's, WebKitGTK -- test_webreadgtk); where
# it is not there it says so -- a value's text from its JSON
block:
  let r = webRead("data:text/html,<p>42</p>", "document.body.textContent")
  check (r.ok and r.text == "42") or (not r.ok and r.error.len > 0),
        "webRead here: the page's answer, or not there and why"
  check WebRead(ok: true, value: "\"28.000\"").text == "28.000" and WebRead(ok: true, value: "42").text == "42",
        "a read value's text"

# a tool button out of a tool bar with no toolStyle: the app's buttonStyle (Rate Monitor's: it drew
# its own icon buttons, the look's round one beside its styled buttons)
block:
  styleNone()
  move(470, 350)                   # (the pointer away: not its hovered face)
  var tr: Rect
  view = proc () =
    buttonStyle = ControlStyle(face: paint(color(200, 30, 30)), ink: color(255, 255, 255), radius: 0)
    discard toolButton(nfCopy, "Copy", size = 1.3)
    tr = ui.lastRect
    buttonStyle = ControlStyle()
  run(2)
  check px(tr.x + 3, tr.y + tr.h div 2) == 0xC81E1E'u32, "a tool button with buttonStyle alone: its face " &
        toHex(px(tr.x + 3, tr.y + tr.h div 2))
  view = proc () =
    toolbar:
      buttonStyle = ControlStyle(face: paint(color(200, 30, 30)), ink: color(255, 255, 255), radius: 0)
      discard toolButton(nfCopy, "Copy", size = 1.3)
      tr = ui.lastRect
      buttonStyle = ControlStyle()
  run(2)
  check px(tr.x + 3, tr.y + tr.h div 2) != 0xC81E1E'u32, "in a tool bar, the bar's own way (toolStyle for it)"

# Jamra's 1: an htmlBlock's text chosen -- dragged over by the mouse, a word by a double click,
# Ctrl+C; one selection at a time in a page; a finger held on a word, its menu
block:
  var ra, rb: Rect
  view = proc () =
    htmlBlock("<p>Rates for Friday night</p>", selectable = true, key = "a")
    ra = ui.lastRect
    htmlBlock("<p>Crowne Plaza Sohar</p>", selectable = true, key = "b")
    rb = ui.lastRect
  run(2)
  putClipboardText("")
  let y = ra.y + ra.h div 2
  down(ra.x + 1, y)
  run()
  move(ra.x + ra.w - 2, y)
  run()
  up(ra.x + ra.w - 2, y)
  run()
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText() == "Rates for Friday night", "a block's text dragged over, Ctrl+C: " &
        getClipboardText()
  # (a word of the other block: the first one's lets go)
  let info = htmlPageInfo("<p>Crowne Plaza Sohar</p>", rb.w)
  let w0 = info.words[0].r
  click(rect(rb.x + w0.x, rb.y + w0.y, w0.w, w0.h), dx = 3, clicks = 2)
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText() == "Crowne", "a double click: the word, Ctrl+C (" & getClipboardText() & ")"
  key(KeyA, {CtrlPressed})
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText() == "Crowne Plaza Sohar", "Ctrl+A: the block's text (" & getClipboardText() & ")"
  # (a finger held on a word: the word chosen, the menu open)
  ui.touch = true
  putClipboardText("")
  down(rb.x + w0.x + 3, rb.y + w0.y + w0.h div 2)
  run(40)
  check ui.popup != 0, "a finger held on a block's word: its menu (Copy, Select all, Share)"
  up(rb.x + w0.x + 3, rb.y + w0.y + w0.h div 2)
  run()
  key(KeyEsc)
  run()
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText() == "Crowne", "a finger held on a word chose it (" & getClipboardText() & ")"
  ui.touch = false
  # (a press elsewhere lets it go)
  click(rect(ra.x, ra.y + ra.h + 40, 10, 10))
  putClipboardText("")
  key(KeyC, {CtrlPressed})
  run()
  check getClipboardText() == "", "a press outside: nothing chosen"

# Jamra's 3: a feed's row held -- a right click, a finger held -- is said (`held`)
block:
  var f: Feed
  var held, tapped = -1
  var top: Rect
  view = proc () =
    for i in feed(10, f, key = "jamra", height = 300):
      label("Story " & $i)
      if i == 2: top = ui.lastRect
    if f.held >= 0: held = f.held
    if f.tapped >= 0: tapped = f.tapped
  run(2)
  queue.add Event(kind: MouseMoveEvent, x: top.x + 4, y: top.y + top.h div 2)
  queue.add Event(kind: MouseDownEvent, x: top.x + 4, y: top.y + top.h div 2, button: RightButton)
  queue.add Event(kind: MouseUpEvent, x: top.x + 4, y: top.y + top.h div 2, button: RightButton)
  run(2)
  check held == 2 and tapped == -1, "a feed's row right-clicked: held " & $held

# Jamra's 2: the system's light or dark asked anew as the app comes back -- not kept 5 seconds
when defined(linux) and not defined(android):
  block:
    putEnv("GTK_THEME", "Adwaita:dark")
    view = proc () = label("Look")
    run(1)
    check systemDarkMode(), "GTK_THEME dark: dark"
    putEnv("GTK_THEME", "Adwaita")
    check systemDarkMode(), "kept as it was (5 seconds)"
    queue.add Event(kind: AppPauseEvent)
    queue.add Event(kind: AppResumeEvent)
    run(2)
    var n = 0
    while (systemLookPending() or systemDarkMode()) and n < 300:
      run(1)
      os.sleep(10)
      inc n
    check not systemDarkMode(), "back in front: asked anew, light"
    delEnv("GTK_THEME")

# the app's notification channels: Android's; none here
check not notifyChannel("messages", "Messages", niHigh) and notifyChannels().len == 0 and
      notificationsShown().len == 0, "notification channels: none where the system has none"

echo "test_v09943: ", passed, " checks passed"
