## The app's own top bar in the title bar's place (`wfUnified`, 0.99.47), headless: on a system
## whose windows can do without their frame (X11, Wayland: the kit draws the buttons and sizes the
## window by its edges), then on one that keeps its borders and its own buttons (a Mac), then on one
## that keeps its borders and has the app draw the buttons (Windows).
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui, retroui/[mobile, native]
import retroui/uirelays/[input, screen, services]
import harness

fakeDriver()
let keepHome = getTempDir() / "retro-test-unified-" & $getCurrentProcessId()
putEnv("XDG_DATA_HOME", keepHome)
removeDir(keepHome)

var
  systemFrame = true
  unifiedOnSystem = false
  drags: seq[tuple[part: WindowPart; keyboard: bool]]
  maxed = false
  minimized = 0
  cursorNow = curDefault
  roomAsked = 0

proc fakeSetSystemFrame(on: bool): bool =
  systemFrame = on
  true
proc fakeDrag(part: WindowPart; keyboard: bool): bool =
  drags.add (part, keyboard)
  if not keyboard: queue.add Event(kind: MouseUpEvent, x: 1, y: 1, button: LeftButton)
  true
proc fakeSetMaximized(on: bool) =
  maxed = on
  queue.add Event(kind: WindowResizeEvent, x: W, y: H)
frameRelays = FrameRelays(setSystemFrame: fakeSetSystemFrame, dragWindow: fakeDrag,
                          setMaximized: fakeSetMaximized,
                          maximized: proc (): bool = maxed,
                          setFullScreen: proc (on: bool) = discard)
systemRelays.minimize = proc (): bool =
  inc minimized
  true
windowRelays.setCursor = proc (c: CursorKind) = cursorNow = c

doAssert not unifiedTitleBar()
doAssert canUnifiedTitleBar()
setUnifiedTitleBar(true)             # (before the window: how it opens)
startApp("Untitled - Notes", 400, 300)
setLook(lookGlass, false)
doAssert unifiedTitleBar() and windowFrame() == wfUnified and not classicFrame()
doAssert not systemFrame, "the window is made without the system's frame"

type Page = enum pgMenu, pgTools, pgNav, pgApp, pgNone, pgPanes, pgOwn
var
  page = pgMenu
  closes = 0
  opened, shared = 0
  own: tuple[left, right: int]
  shareAt: Rect
view = proc () =
  case page
  of pgMenu:
    menubar:
      menu "&File":
        if menuItem("&Open"): inc opened
  of pgTools:
    toolbar:
      if button("Open"): inc opened
      toolSpace()
      if button("Share"): inc shared
      shareAt = ui.lastRect
  of pgNav: discard navBar("Notes", back = "Back", action = "Done")
  of pgApp:
    appBar:
      row([0, -1, 0]):
        if button("Open"): inc opened
        label "Title"
        if button("Share"): inc shared
        shareAt = ui.lastRect
  of pgPanes:
    row([200, -1]):
      col: discard navBar("List")
      col: discard navBar("Story", action = "Edit")
  of pgOwn: own = titleBarRoom(rect(0, 0, ui.w, 60), color(255, 255, 255))
  of pgNone: discard
  label "Content"
  if closeRequested():
    inc closes
    cancelClose()
run(4)

let bw = dp(36)                       # a round button's cell
proc buttonR(n: int): Rect =          # (n from the end: 0 close, 1 maximize, 2 minimize)
  rect(W - (n + 1) * bw, 0, bw, ui.titleH)

block menuBar:
  # the menu bar is the title bar: as high as the window's buttons need, no other bar over it
  doAssert ui.captionH == 0 and ui.barY == titleStripLeast() + 1, $(ui.captionH, ui.barY)
  doAssert ui.titleH == titleStripLeast() and ui.titleR == 3 * bw + dp(4) and ui.titleL == 0,
    $(ui.titleL, ui.titleR, ui.titleH)
  # its first menu still opens
  click(rect(0, 0, 40, ui.titleH))
  doAssert ui.popup != 0 and drags.len == 0
  key(KeyO)
  run(2)
  doAssert opened == 1 and ui.popup == 0
  # an empty part of it moves the window, a double click maximizes it, another puts it back
  down(300, 12)
  run()
  doAssert drags == @[(wpCaption, false)], $drags
  run()
  doAssert not ui.mouseDown
  drags.setLen 0
  for want in [true, false]:
    down(300, 12, clicks = 2)
    run()
    up(300, 12)
    run(2)
    doAssert maxed == want and drags.len == 0

block buttons:
  click(buttonR(2))
  doAssert minimized == 1
  click(buttonR(1))
  doAssert maxed
  click(buttonR(1))
  doAssert not maxed
  click(buttonR(0))
  run()
  doAssert closes == 1 and drags.len == 0
  # a press that leaves the button does nothing
  let r = buttonR(0)
  down(r.x + 5, 10)
  run()
  up(300, 200)
  run(2)
  doAssert closes == 1
  move(r.x + 5, 10)
  run(2)
  doAssert ui.tip == "Close", ui.tip
  # the system is told where the maximize button is before a press comes
  let m = buttonR(1)
  doAssert windowPartAt(m.x + 10, 10) == wpMaxButton
  doAssert windowPartAt(r.x + 10, 2) == wpClient and windowPartAt(300, 12) == wpClient

block edges:
  # no frame of the system's: the window sized by its edges, a few pixels inside it
  for (x, y, want) in [(1, 240, wpLeft), (W - 2, 240, wpRight), (300, 1, wpTop), (300, H - 2, wpBottom),
                       (2, 2, wpTopLeft), (W - 2, H - 2, wpBottomRight), (2, H - 2, wpBottomLeft)]:
    drags.setLen 0
    move(x, y)
    run()
    doAssert cursorNow in {curSizeWE, curSizeNS, curSizeNWSE, curSizeNESW}, $(x, y, cursorNow)
    down(x, y)
    run(2)
    doAssert drags == @[(want, false)], $(x, y) & ": " & $drags
  drags.setLen 0
  maxed = true
  down(1, 240)
  run()
  up(1, 240)
  run(2)
  doAssert drags.len == 0, "a maximized window is not sized by its edges"
  maxed = false

block theWindowMenu:
  move(300, 12)
  run()
  queue.add Event(kind: MouseDownEvent, x: 300, y: 12, button: RightButton, clicks: 1)
  queue.add Event(kind: MouseUpEvent, x: 300, y: 12, button: RightButton)
  run(2)
  doAssert ui.popup != 0, "a right click on the bar's empty part opens the window's menu"
  key(KeyX)                          # Ma&ximize
  run(2)
  doAssert maxed and ui.popup == 0
  key(KeySpace, {AltPressed})
  run(2)
  doAssert ui.popup != 0, "and Alt+Space"
  key(KeyR)
  run(2)
  doAssert not maxed
  key(KeyF4, {AltPressed})
  run(2)
  doAssert closes == 2

block toolBar:
  page = pgTools
  run(4)
  doAssert ui.captionH == 0
  doAssert shareAt.x + shareAt.w <= W - ui.titleR, "what is at its end stops at the buttons: " & $shareAt
  drags.setLen 0
  click(shareAt)
  doAssert shared == 1 and drags.len == 0
  down(shareAt.x - 60, shareAt.y + 5)
  run()
  doAssert drags == @[(wpCaption, false)]
  run()

block phonesBars:
  for p in [pgNav, pgApp, pgPanes]:
    page = p
    run(5)
    doAssert ui.captionH == 0, $p & ": the bar is the title bar"
    doAssert ui.titleH >= titleStripLeast(), $(p, ui.titleH)
  page = pgApp
  run(4)
  doAssert shareAt.x + shareAt.w <= W - ui.titleR, $shareAt

block noBar:
  # no bar of the app's: the kit's own title bar, the content under it
  page = pgNone
  run(4)
  doAssert ui.captionH == titleStripLeast() and ui.barY == ui.captionH
  drags.setLen 0
  down(100, 10)
  run()
  doAssert drags == @[(wpCaption, false)]
  run()

block ownBar:
  # a bar the app draws itself asks for the room by itself
  page = pgOwn
  run(4)
  doAssert ui.captionH == 0 and ui.titleH == 60 and own == (0, ui.titleR), $(own, ui.titleH)

block leftButtons:
  # as the desktop has them: GNOME's setting, as GTK writes it
  doAssert titleButtonsOf("'appmenu:minimize,maximize,close'") == standardTitleButtons
  doAssert titleButtonsOf("") == standardTitleButtons
  doAssert titleButtonsOf("appmenu:close").atEnd == [tbClose, tbNone, tbNone]
  doAssert prefsOfGnome("true\n1.0\nfalse\n'Cantarell 11'\n'close,minimize:'").titleButtons ==
    (atStart: [tbClose, tbMinimize, tbNone], atEnd: [tbNone, tbNone, tbNone])
  titleButtons = titleButtonsOf("close,minimize:maximize")
  page = pgOwn
  run(4)
  doAssert own == (2 * bw + dp(4), bw + dp(4)), $own
  let was = closes
  click(rect(0, 0, bw, ui.titleH))
  run()
  doAssert closes == was + 1
  titleButtons = standardTitleButtons
  # right to left the bar is mirrored whole
  ui.rtl = true
  run(3)
  doAssert own == (0, 3 * bw + dp(4)) and windowPartAt(bw + 5, 10) == wpMaxButton
  ui.rtl = false

block fullScreen:
  page = pgOwn
  fullScreenWindow(true)
  run(3)
  doAssert own == (0, 0), "no room for the buttons in full screen"
  fullScreenWindow(false)
  run(3)
  doAssert own.right > 0

block switching:
  page = pgMenu
  for look in UiLook:
    uiLook = look
    run(4)
    doAssert ui.captionH == 0 and ui.titleH >= MenuH, $look
  chooseWindowFrame(wfSystem)
  run(3)
  doAssert systemFrame and not unifiedTitleBar() and windowFrame() == wfSystem and ui.titleR > 0 and keptFrame() == "system"
  doAssert ui.barY == MenuH + 1
  setWindowFrame(wfClassic)
  run(3)
  doAssert classicFrame() and not unifiedTitleBar() and ui.captionH > 0
  chooseWindowFrame(wfUnified)
  run(4)
  doAssert unifiedTitleBar() and not classicFrame() and not systemFrame and keptFrame() == "unified"
  # a desktop the app leaves out keeps the system's title bar
  unifiedOn = {}
  doAssert not canUnifiedTitleBar()
  setUnifiedTitleBar(true)
  run(3)
  doAssert systemFrame and windowFrame() == wfSystem
  unifiedOn = {dsMacos, dsWindows, dsLinux}

block macsWay:
  # the system keeps its borders and its three buttons: only their room is kept
  frameRelays.setUnified = proc (on: bool): bool =
    unifiedOnSystem = on
    systemFrame = true
    true
  frameRelays.titleRoom = proc (barH: int): tuple[left, right: int] =
    roomAsked = barH
    (78, 0)
  uiLook = lookGlass
  setUnifiedTitleBar(true)
  page = pgOwn
  run(4)
  doAssert unifiedOnSystem and systemFrame and own == (78, 0) and roomAsked == 60
  drags.setLen 0
  down(1, 240)
  run()
  up(1, 240)
  run(2)
  doAssert drags.len == 0, "its edges are the system's"
  doAssert windowPartAt(300, 1) == wpTop, "but the top one, where it asks"
  # under two panes only the first bar gives room
  page = pgPanes
  run(5)
  doAssert ui.captionH == 0
  setUnifiedTitleBar(false)
  run(3)
  doAssert not unifiedOnSystem and systemFrame

block windowsWay:
  frameRelays.titleRoom = nil
  setUnifiedTitleBar(true)
  page = pgOwn
  run(4)
  doAssert unifiedOnSystem and own.right > 0 and own.left == 0
  setWindowFrame(wfClassic)
  run(3)
  doAssert not unifiedOnSystem and not systemFrame and classicFrame()
  setUnifiedTitleBar(true)
  run(3)
  doAssert unifiedOnSystem and systemFrame and not classicFrame()

removeDir(keepHome)
echo "ok"
