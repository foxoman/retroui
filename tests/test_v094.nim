## What 0.94 adds: the desktop audit's fixes (docs/desktop-audit.md) -- the focus going to its
## neighbour when the control that has it goes, a tooltip put away by Esc and shown for the
## control the keys brought the focus to, a button that is an icon alone named by its glyph, the
## tooltip rounded in the newer looks --, and what makes the newer looks feel right: movement by
## what it is for (`motionFor`), shadows in layers (`elevation`), a press that shrinks a control
## and lights where it came (`pressShape`, `pressLight`), concentric pills (`pillRadius`), digits
## as wide as each other (`drawTabular`), the edge of a picture (`pictureEdge`), a form's checks
## (`inputField(check, required)`, `checkFields`), a list's row moved by its menu.

import std/[strutils]
import retroui
import retroui/[mobile, extras, nerdicons]
import retroui/uirelays/[input, access]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("v094", W, H)

proc luma(c: uint32): int = (int((c shr 16) and 255) * 77 + int((c shr 8) and 255) * 151 + int(c and 255) * 28) shr 8

proc rightClick(r: Rect) =
  queue.add Event(kind: MouseDownEvent, x: r.x + 20, y: r.y + r.h div 2, button: RightButton)
  queue.add Event(kind: MouseUpEvent, x: r.x + 20, y: r.y + r.h div 2, button: RightButton)
  run(2)

# ---- the focus to its neighbour when the control that has it goes -------------------------------

block:
  var items = @["Alpha", "Beta", "Gamma", "Delta"]
  var ids: seq[Id]
  var first: Id
  view = proc () =
    ids.setLen(0)
    discard button("Toolbar")
    first = ui.lastId
    for it in items:
      withId(it):
        discard button(it)
        ids.add ui.lastId
  run(2)
  ui.focus = ids[0]
  run()
  key(KeyTab)
  run()
  check ids.find(ui.focus) == 1, "Tab to Beta"
  items.delete(1)
  run(3)
  check ui.focus == ids[1], "Beta deleted: the focus on Gamma, which took its place"
  ui.focus = ids[^1]
  run()
  items.delete(items.high)
  run(3)
  check ui.focus == ids[^1], "the last deleted: the focus on the one before it"
  ui.focus = ids[0]
  run()
  items.delete(0)
  run(3)
  check ui.focus != first and ui.focus == ids[0], "the first deleted: on the one after it, not the window's first"
  view = proc () = discard
  run(2)

# ---- tooltips: Esc, and the keys --------------------------------------------------------------------

block:
  var br: Rect
  var bid, oid: Id
  var escSeen = false
  view = proc () =
    if ui.key == KeyEsc: escSeen = true
    discard button("Print")
    bid = ui.lastId
    br = ui.lastRect
    tooltip("Print the page")
    discard button("Other")
    oid = ui.lastId
  run(2)
  move(br.x + 5, br.y + 5)
  run(50)
  check tipShown() == "Print the page", "the pointer resting on it: its tip"
  key(KeyEsc)
  run(2)
  check tipShown() == "" and not escSeen, "Esc: the tip gone, the key not passed on"
  run(50)
  check tipShown() == "", "...and it stays away while the pointer rests there"
  key(KeyEsc)
  run(2)
  check escSeen, "a second Esc: the app's"
  move(W - 5, H - 5)
  run(2)
  ui.focus = oid
  run()
  key(KeyTab, {ShiftPressed})
  run(50)
  check ui.focus == bid and tipShown() == "Print the page", "brought there by Shift+Tab: its tip, as the mouse's"
  view = proc () = discard
  run(2)

# ---- a button that is an icon alone: its glyph's name ----------------------------------------------

block:
  accessKeep = true
  view = proc () =
    toolbar:
      discard toolButton(nfSave)
      discard toolButton(nfFolderOpen)
      discard toolButton(nfPrint, "Print it")
  run(3)
  var names: seq[string]
  for n in accessLast:
    if n.role == arButton: names.add n.name
  check "Save" in names, "a floppy with no tip: \"Save\" (" & names.join(", ") & ")"
  check "Folder open" in names, "...an open folder: \"Folder open\""
  check "Print it" in names, "a tip given: the tip"
  accessKeep = false
  view = proc () = discard
  run(2)

# ---- movement by what it is for ----------------------------------------------------------------------

block:
  check motionFor(mkPress) == 140 and motionFor(mkState) == 200 and motionFor(mkPopover) == 260 and
        motionFor(mkPage) == 450, "a press 140 ms, a state 200, a popover 260, a page 450"
  check motionFor(mkState, leaving = true) == 133, "going: two thirds of coming"
  mobileStyle.motion = 280
  check motionFor(mkPress) == 280 and motionFor(mkPage) == 900, "MobileStyle.motion scales them all"
  mobileStyle.motion = 0
  smoothScrolling = false
  check motionFor(mkPage) == 0, "less movement asked: none"
  smoothScrolling = true

# ---- shapes: pills, presses, digits, shadows, pictures -----------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  check pillRadius() < 10.0 and pillRadius() >= 2.0, "a list's pill: its box's corners less the room round it (" &
        $pillRadius() & ")"
  let r = rect(100, 100, 200, 40)
  let p = pressShape(r, true)
  check p.w == 192 and p.h < 40 and p.x + p.w div 2 == r.x + r.w div 2, "pressed: 96%, round its middle"
  check pressShape(r, false) == r, "not pressed: as it is"
  smoothScrolling = false
  check pressShape(r, true) == r, "less movement asked: as it is"
  smoothScrolling = true
  check tabularWidth("111") == tabularWidth("888"), "digits as wide as each other"
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    elevation(rect(100, 100, 200, 100), 12, elCard)
    fill(rect(100, 100, 200, 100), color(255, 255, 255))
    pictureEdge(rect(400, 100, 100, 100))
  run(2)
  check luma(px(200, 203)) < luma(px(200, 260)) and luma(px(200, 260)) > 250,
        "a card's shadows under it, gone further off (" & $luma(px(200, 203)) & ")"
  check luma(px(400, 150)) < 250 and luma(px(401, 150)) > 250 and luma(px(450, 150)) > 250,
        "a picture's edge: a faint line just inside it"
  ui.theme = GlassDark
  view = proc () =
    fill(rect(0, 0, W, H), color(20, 20, 20))
    pictureEdge(rect(400, 100, 100, 100))
  run(2)
  check luma(px(400, 150)) > luma(px(450, 150)), "...light on a dark window"
  uiLook = lookClassic
  ui.theme = Classic
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    pictureEdge(rect(400, 100, 100, 100))
  run(2)
  check luma(px(400, 150)) > 250, "the 3.1 look: none (it frames its pictures)"
  check pressShape(r, true) == r, "...and no shrinking press"
  view = proc () = discard
  run(2)

# ---- a form's checks ---------------------------------------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
  var said: seq[string]
  accessRelays.announce = proc (t: string) = said.add t
  accessKeep = true
  var code, name = ""
  var cr, nr: Rect
  view = proc () =
    inputField("Code", code, check = proc (s: string): string =
      (if s.len < 3: "Too short" else: ""))
    cr = ui.lastRect
    inputField("Name", name, required = true)
    nr = ui.lastRect
    discard button("Save")
  run(2)
  click(rect(cr.x, cr.y + cr.h div 2 - 4, cr.w, 8), cr.w div 2)
  typeText("ab")
  run(2)
  check said.len == 0, "typing the first characters: nothing said wrong yet"
  key(KeyTab)
  run(2)
  check said == @["Code: Too short"], "left: what is wrong, said once (" & said.join("; ") & ")"
  check said.len == 1, "the empty required box passed through: not wrong yet"
  click(rect(cr.x, cr.y + cr.h div 2 - 4, cr.w, 8), cr.w div 2)
  key(KeyEnd)
  typeText("c")
  run(2)
  key(KeyBackspace)
  run(2)
  check said.len == 2 and said[1] == "Code: Too short",
        "put right, then wrong again at once (it was left before): said again"
  checkFields()
  run(2)
  check "Name: Required" in said, "Save: every box's message, the one not visited too"
  var nameNode = ""
  for n in accessLast:
    if n.name.startsWith("Name"): nameNode = n.name
  check nameNode == "Name, required", "a screen reader hears it is required (" & nameNode & ")"
  accessRelays.announce = nil
  accessKeep = false
  uiLook = lookClassic
  ui.theme = Classic
  view = proc () = discard
  run(2)

# ---- a list's row moved by its menu -------------------------------------------------------------------

block:
  uiLook = lookGlass
  ui.theme = GlassLight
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
  rightClick(rows[1])
  key(KeyDown); run()
  key(KeyDown); run()
  key(KeyDown); run()
  key(KeyEnter)
  run(3)
  check items == @["Beta", "Alpha", "Gamma"], "Beta's menu, Move to Top: " & items.join(", ")
  rightClick(rows[0])
  key(KeyEnter)
  run(3)
  key(KeyDown); run()
  key(KeyEnter)
  run(3)
  check items == @["Beta", "Alpha", "Gamma"] and ui.popup != 0,
        "the top row's: Move Up grayed -- Enter on it does nothing, the menu stays"
  key(KeyDown); run()
  key(KeyEnter)
  run(3)
  check items == @["Alpha", "Beta", "Gamma"], "...Move Down: " & items.join(", ")
  setControlSizes(csDesktop)
  uiLook = lookClassic
  ui.theme = Classic
  view = proc () = discard
  run(2)

echo "v094: ", passed, " ok"
