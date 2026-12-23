## 0.99.46: the Lumen look -- Windows 11's own shapes, sizes and colors (its button and text box, the
## accent, a drop-down's list over its box, a dialog's buttons on their strip, an alert as its
## dialog) --; the Glass look at iOS's measures: its schemes, text of 17, switches of 63 by 28,
## rows of 52 on plain cards, round bar buttons of 44, a tab bar of 62, its alert and action sheet
## one platter.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import retroui/[mobile, business, morecontrols, extras, parts, nerdicons]
import retroui/uirelays/[input, screen]
from retroui/typeset import faceMade, faceUnpacked
from retroui/gfx import faceOf
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

proc near(a, b: Color; d = 3): bool =
  abs(int(a.r) - int(b.r)) <= d and abs(int(a.g) - int(b.g)) <= d and abs(int(a.b) - int(b.b)) <= d

proc at(x, y: int): Color =
  let p = pixels[y * W + x]
  color(uint8(p shr 16), uint8(p shr 8), uint8(p))

fakeDriver()
startApp("v0.99.46", 640, 480)
themeFade = 0
smoothScrolling = false

# ---- the Lumen look ------------------------------------------------------------------------------

block:
  putEnv("RETRO_LOOK", "lumen")
  putEnv("RETRO_THEME", "light")
  themeFromEnv()
  delEnv("RETRO_LOOK")
  delEnv("RETRO_THEME")
  check uiLook == lookLumen and lumenLook() and flatLook() and ui.theme.window == LumenLight.window,
        "RETRO_LOOK=lumen: the look and its light scheme"
  check lookSchemes(lookLumen) == (LumenLight, LumenDark), "its schemes, light and dark"
  var b, e, sw, cb: Rect
  var s = "Muscat"
  var on = true
  var pick = 1
  view = proc () =
    discard button("Save")
    b = ui.lastRect
    edit(s)
    e = ui.lastRect
    toggle("Wi-Fi", on)
    sw = ui.lastRect
    combo(["First", "Second", "Third"], pick, w = 160)
    cb = ui.lastRect
  run(4)
  check FontH >= 16 and b.h == 32 and e.h == 32 and cb.h == 32, "a button, a text box, a drop-down 32 high (" & $b.h & ")"
  check switchSize() == (40, 20), "a switch 40 by 20"
  check near(at(b.x + 8, b.y + 8), color(251, 251, 251)) and near(at(b.x + b.w div 2, b.y + b.h - 1), color(204, 204, 204)),
        "a button near white, the line along its foot darker"
  check near(at(e.x + e.w div 2, e.y + e.h - 1), color(134, 134, 134), 5), "a text box's strong line along its foot"
  check near(at(sw.x + 6, sw.y + sw.h div 2), color(0, 103, 192)), "a switch that is on in the accent"
  # a drop-down's list: over its box, the chosen row on it; let go in place, nothing picked
  down(cb.x + 40, cb.y + 16)
  run(2)
  let list = ui.popupRect
  check list.y < cb.y and list.y + list.h > cb.y + cb.h, "its list opens over the box"
  up(cb.x + 40, cb.y + 16)
  run(3)
  check ui.popup != 0 and pick == 1, "the press that opened it let go in place: still open, nothing picked"
  down(cb.x + 40, cb.y + 16 + 37)
  up(cb.x + 40, cb.y + 16 + 37)
  run(3)
  check ui.popup == 0 and pick == 2, "the row under it clicked: picked"

block:
  # an accent of the app's own; its own style still first
  useLumenAccent(color(180, 60, 30))
  var b: Rect
  view = proc () =
    discard button("Go", accent = true)
    b = ui.lastRect
  run(3)
  let c = at(b.x + 10, b.y + b.h div 2)
  check int(c.r) > 120 and int(c.b) < 90, "an accent button in the app's accent"
  buttonStyle = ControlStyle(face: paint(color(10, 120, 60)), radius: 3, ink: color(255, 255, 255))
  view = proc () =
    discard button("Own")
    b = ui.lastRect
  run(3)
  check near(at(b.x + 8, b.y + b.h div 2), color(10, 120, 60)), "the app's own buttonStyle wins"
  buttonStyle = ControlStyle()
  useLumenAccent(color(0, 120, 212))
  check near(ui.theme.accent, color(0, 103, 192), 6), "Windows' blue picked: filled a shade deeper"

block:
  # a dialog: its last row of buttons on a strip of the page's gray
  var open = true
  var pressed = 0
  var save, words: Rect
  view = proc () =
    dialog(open, "Save your work?", 400):
      label("What you wrote is kept in this folder.")
      words = ui.lastRect
      row([110, 110]):
        if button("Save", isDefault = true): pressed = 1
        save = ui.lastRect
        if button("Cancel"): pressed = 2
  run(8)
  check save.y - (words.y + words.h) >= 44, "room between what it says and its buttons (" & $(save.y - words.y - words.h) & ")"
  check near(at(words.x + 250, words.y - 6), color(255, 255, 255)) and near(at(save.x + 300, save.y + 8), color(243, 243, 243)),
        "what it says on white, its buttons on the page's gray"
  check near(at(4, 240), color(170, 170, 170), 6), "the page dimmed behind it"
  click(save)
  run(2)
  check pressed == 1, "its button pressed"
  open = false
  run(3)

block:
  # an alert is its dialog, the one that matters first
  var open = true
  var got = -1
  view = proc () =
    let k = alertBox(open, "Delete this order?", "It can't be brought back.", ["Cancel", "Delete"], cancel = 0)
    if k >= 0: got = k
  run(6)
  check open, "an alert shown"
  key(KeyEnter)
  run(3)
  check got == 1 and not open, "Enter: its last button, the main one"
  open = true
  got = -1
  run(6)
  key(KeyEsc)
  run(3)
  check got == 0 and not open, "Esc: Cancel"

block:
  # every kind of control drawn once in it, and the look taken off: no style left behind
  view = proc () = label("x")
  run(2)
  check toolStyle.styleOn and cardStyle.styleOn and not buttonStyle.styleOn, "its styles for the kinds a style says whole"
  setLook(lookGlass)
  run(2)
  check not toolStyle.styleOn and not cardStyle.styleOn, "another look: Lumen's styles taken back"

# ---- the Glass look at iOS's measures ---------------------------------------------------------------

setTouchScreen(true)
setLook(lookGlass)
ui.theme = GlassLight
run(2)

block:
  check GlassLight.window == color(242, 242, 247) and GlassLight.field == color(255, 255, 255) and
        GlassDark.window == color(0, 0, 0) and GlassDark.field == color(28, 28, 30), "iOS's page and cards, light and dark"
  check fingers() and abs(textWidth("m", style()) / textWidth("m", style(size = 1.0)) - 1) < 0.01 and FontH >= 19,
        "text of 17 with a finger (a line of " & $FontH & ")"
  check switchSize() == (63, 28), "a switch 63 by 28"
  var on = true
  var v = 50
  var r1, r2, sl: Rect
  view = proc () =
    tableGroup("Alerts"):
      settingToggle("Notifications", on)
      r1 = ui.lastRect
      settingToggle("Sounds", on)
      r2 = ui.lastRect
      settingSlider("Volume", v, 0, 100)
      sl = ui.lastRect
  run(4)
  check r1.x == 16 and r1.w == W - 32, "a group 16 in from the page's sides"
  check r1.h == 52 and r2.y == r1.y + 52, "rows of 52 (" & $r1.h & ")"
  check at(r1.x + r1.w div 2, r1.y + 8) == color(255, 255, 255), "on a plain white card"
  check near(at(r2.x + 20, r2.y), color(198, 198, 200), 30) and at(r2.x + 6, r2.y) == color(255, 255, 255) and
        at(r2.x + r2.w - 6, r2.y) == color(255, 255, 255), "the line between them in from both sides"
  check near(at(r1.x + r1.w - 16 - 50, r1.y + 26), color(52, 199, 89)), "a switch's green"
  check sl.h > 70, "a slider's row: its title and value over it"
  # held: gray from side to side, no blue
  var hit = false
  view = proc () =
    tableGroup("Order"):
      if tableRow("Send by mail", accessory = taChevron).clicked: hit = true
      r1 = ui.lastRect
  run(3)
  down(r1.x + 60, r1.y + 20)
  run(1)
  check near(at(r1.x + r1.w div 2, r1.y + 8), color(209, 209, 214)), "a row held is gray"
  up(r1.x + 60, r1.y + 20)
  run(2)
  check hit, "... and clicked let go"

block:
  # its bar: Back a circle of 44, the tab bar 62 high and 21 in
  var got = npNone
  var tab = 0
  view = proc () =
    bottomNav([(nfHome, "Home"), (nfSearch, "Search"), (nfCog, "Settings")], tab)
    let p = navBar("Orders", back = "Back", action = "Edit")
    if p != npNone: got = p
  run(4)
  click(rect(16, 4, 44, 44), 22, 22)
  run(2)
  check got == npBack, "Back: a circle of 44, 16 in"
  click(rect(W - 16 - 50, 4, 50, 44), 25, 22)
  run(2)
  check got == npAction, "the action at the other end"
  click(rect(21 + 4 + 400, H - 21 - 62, 100, 62), 60, 31)
  run(2)
  check tab == 2, "a place of the tab bar, 62 high over the foot"

block:
  # the alert and the action sheet
  var al = true
  var got = -9
  view = proc () =
    let k = alertBox(al, "Delete this order?", "It can't be brought back.", ["Cancel", "Delete"], cancel = 0)
    if k >= 0: got = k
  run(6)
  # (320 wide in the middle; its buttons 48 high side by side, 16 in)
  let mid = W div 2
  var foot = -1
  for y in countdown(H - 1, H div 2):
    if near(at(mid + 80, y), color(0, 136, 255), 6):
      foot = y
      break
  check foot > 0, "its main button a plain blue capsule"
  click(rect(mid + 40, foot - 30, 80, 20), 40, 10)
  run(3)
  check got == 1 and not al, "pressed"
  var sh = true
  got = -9
  var n = 0
  view = proc () =
    let k = actionSheet(sh, "Order 1042", ["Send by mail", "Print", "Delete order"], destructive = 2)
    if k >= 0: got = k
    inc n
  run(6)
  check sh, "an action sheet shown"
  key(KeyDown)
  run(2)
  key(KeyEnter)
  run(3)
  check got == 1 and not sh, "Down and Enter: its second action (" & $got & ")"
  sh = true
  got = -9
  run(6)
  key(KeyEsc)
  run(3)
  check got == -9 and not sh, "Esc: cancelled"

block:
  # a disabled button's words are not embossed out of the 3.1 look
  ui.theme = GlassDark
  var b: Rect
  view = proc () =
    discard button("Off", enabled = false)
    b = ui.lastRect
  run(3)
  var bright = 0
  for y in b.y ..< b.y + b.h:
    for x in b.x + 10 ..< b.x + b.w - 10:
      if int(at(x, y).r) > 160: inc bright
  check bright == 0, "a grayed label with no light copy behind it"

block:
  # an accent button in the accent (white on white before), its focus ring too; symbols as lines; a
  # low card a card, not a capsule; the menu's chosen place a quiet gray
  ui.theme = GlassLight
  var b, c, m: Rect
  view = proc () =
    discard button("Go", accent = true)
    b = ui.lastRect
    card("Low"):
      label("One line")
      c = ui.lastRect
    discard sideMenuItem("Home", nfHome, selected = true)
    m = ui.lastRect
  run(3)
  let ac = at(b.x + 12, b.y + b.h div 2)
  check near(ac, color(0, 136, 255), 6), "accent = true: the accent's face (" & $ac & " at " & $b & ")"
  check lineIcons(), "symbols as lines of one color"
  check near(at(c.x + 300, c.y + 4), color(255, 255, 255)), "a card plain white"
  let mc = at(m.x + m.w - 40, m.y + m.h div 2)
  check int(mc.b) - int(mc.r) < 24 and int(mc.r) < 235 and int(mc.r) > 190, "the menu's chosen place gray"
  setIconStyle(isPixel)
  run(2)
  check not lineIcons(), "the user's pixels kept"
  setIconStyle(isAuto)

block:
  # a pane of glass where a blur costs too much: its face as round as its rim, not cut inside it
  uiLook = lookGlass
  ui.theme = GlassLight
  let (behind, was) = (color(200, 90, 20), cheapGlass)
  for cheap in [false, true]:
    cheapGlass = cheap
    view = proc () =
      fill(rect(0, 0, W, H), behind)
      glassMaterial(rect(40, 40, 240, 300), 22.0, lift = 0)
    run(3)
    check near(at(42, 42), behind, 12), "outside its corner: the page (cheap: " & $cheap & ")"
    let c = at(49, 49)
    check not near(c, behind, 60), "just inside its corner: the glass (cheap: " & $cheap & ", " & $c & ")"
  cheapGlass = was

block:
  # a font made ready before a frame needs it: unpacked on a thread, read while nothing moves
  let mono = faceOf(style(mono = true, bold = true))
  check not faceMade(mono), "FreeMono's bold not used yet"
  warmFont(style(mono = true, bold = true))
  check fontsAheadWaiting() == 1 and not faceMade(mono), "`warmFont`: asked for, nothing made now"
  var n = 0
  while not faceUnpacked(mono) and n < 400:
    os.sleep(5)
    inc n
  check faceUnpacked(mono), "... unpacked on its thread"
  prepareFontsAhead(1000)
  check faceMade(mono) and fontsAheadWaiting() == 0, "... read when nothing moves"
  warmFont(style(mono = true, bold = true))
  check fontsAheadWaiting() == 0, "asked again: nothing"

echo "test_v09946: ", passed, " checks passed"
