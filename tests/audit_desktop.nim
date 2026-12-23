## The desktop audit's probes (0.94): each a short, scripted use of the kit's controls as a
## person makes it -- the mouse, the keys --, run in every look, its result printed as PASS or
## FINDING with how to see it again. docs/desktop-audit.md says what each found and what was
## done about it; tests/test_v094.nim keeps the fixed ones fixed.
##
##   nim c -r tests/audit_desktop.nim            (all of them, in each look)
##   nim c -r tests/audit_desktop.nim focus      (those whose name has "focus")
##   AUDIT_LOOK=gloss build/audit_desktop        (in one look: classic, glass, gloss, harmony, web, lumen)
##
## Each probe runs in each of the six looks (0.95; the Web and Lumen looks since 0.99.46): the program runs itself once a look.
##
## A probe here proves what the kit does with scripted input in a window kept in memory: not
## a system's own title bar, a screen reader on a real system, a touch screen or a second
## monitor -- those are marked untested in the audit.

import std/[os, osproc, strutils, sequtils]
import retroui
import retroui/desktop
import retroui/uirelays/input
import harness

var results: seq[(bool, string)]
let only = if paramCount() >= 1: paramStr(1) else: ""
let lookArg = getEnv("AUDIT_LOOK")

if lookArg.len == 0:
  # (every probe in each look: this program again, once a look -- each starts as an app does)
  var probes, bad = 0
  for ln in ["classic", "glass", "gloss", "harmony", "web", "lumen"]:
    putEnv("AUDIT_LOOK", ln)
    echo "== ", ln
    let (o, _) = execCmdEx(quoteShell(getAppFilename()) & (if only.len > 0: " " & quoteShell(only) else: ""))
    for l in o.splitLines:
      if l.startsWith("audit: "): continue
      if l.len > 0: echo l
      if l.startsWith("PASS"): inc probes
      if l.startsWith("FINDING"):
        inc probes
        inc bad
  echo ""
  echo "audit: ", probes, " probes in 6 looks, ", bad, " findings"
  quit(if bad > 0: 1 else: 0)

let auditLook = case lookArg
                of "glass": lookGlass
                of "gloss": lookGloss
                of "harmony": lookHarmony
                of "web": lookWeb
                of "lumen": lookLumen
                else: lookClassic

template probe(name: string; body: untyped) =
  if only.len == 0 or only in name:
    view = proc () = discard
    ui.focus = 0
    ui.popup = 0
    ui.menuOpen = false
    body
    view = proc () = discard

proc pass(name: string) =
  results.add (true, name)
  echo "PASS     ", name, " [", lookArg, "]"

proc finding(name, what, repro: string) =
  results.add (false, name)
  echo "FINDING  ", name, " [", lookArg, "]: ", what
  echo "         repro: ", repro, " -- in ", lookArg

proc expect(cond: bool; name, what, repro: string) =
  if cond: pass(name) else: finding(name, what, repro)

fakeDriver()
startApp("audit", W, H)
view = proc () = discard

const looks = [("classic", lookClassic), ("glass", lookGlass), ("gloss", lookGloss),
               ("harmony", lookHarmony), ("web", lookWeb), ("lumen", lookLumen)]

proc useLook(lk: UiLook) =
  uiLook = lk
  ui.theme = case lk
             of lookGlass: GlassLight
             of lookGloss: GlossLight
             of lookHarmony: HarmonyLight
             of lookWeb, lookLumen: lookSchemes(lk).light
             else: Classic
  view = proc () = discard           # (no probe's view left over: its variables are gone)
  run(2)

# ---- mouse ------------------------------------------------------------------------------------

probe "mouse: a press dragged off a button clicks nothing":
  for (ln, lk) in looks:
    if lk != auditLook: continue
    useLook(lk)
    var clicks = 0
    var br: Rect
    view = proc () =
      if button("Save"): inc clicks
      br = ui.lastRect
    run(2)
    down(br.x + 5, br.y + br.h div 2)
    run()
    move(br.x + br.w + 60, br.y + br.h div 2)
    run()
    up(br.x + br.w + 60, br.y + br.h div 2)
    run(2)
    expect clicks == 0, "mouse: dragged off a button (" & ln & ")",
           $clicks & " click(s) from a press let go outside the button",
           "press on a button, move 60 px off it, let go"

probe "mouse: the wheel scrolls the area under the pointer":
  useLook(auditLook)
  var aTop, bTop: int
  view = proc () =
    row([-1, -1]):
      beginScroll(150, "audit-a")
      for i in 0 ..< 40:
        label("A " & $i)
        if i == 0: aTop = ui.lastRect.y
      endScroll()
      beginScroll(150, "audit-b")
      for i in 0 ..< 40:
        label("B " & $i)
        if i == 0: bTop = ui.lastRect.y
      endScroll()
  run(2)
  let (a0, b0) = (aTop, bTop)
  move(W * 3 div 4, 60)
  queue.add Event(kind: MouseWheelEvent, y: -3)
  run(4)
  expect bTop < b0 and aTop == a0, "mouse: the wheel scrolls the area under the pointer",
         "the wheel over the right area moved A " & $(a0 - aTop) & " px, B " & $(b0 - bTop) & " px",
         "two scrollPanels side by side; the wheel over the right one"

# ---- keyboard ---------------------------------------------------------------------------------

probe "keys: Tab and Shift+Tab go round every control":
  useLook(auditLook)
  var ids: seq[Id]
  view = proc () =
    ids.setLen(0)
    for s in ["One", "Two", "Three"]:
      discard button(s)
      ids.add ui.lastId
  run(2)
  var seen: seq[Id]
  for i in 0 ..< 4:
    key(KeyTab)
    run()
    seen.add ui.focus
  key(KeyTab, {ShiftPressed})
  run()
  let back = ui.focus
  expect seen[0 .. 2].deduplicate.len == 3 and seen[3] == seen[0] and back == seen[2],
         "keys: Tab goes round, Shift+Tab back",
         "the focus went " & $seen.mapIt(ids.find(it)) & ", Shift+Tab to " & $ids.find(back),
         "three buttons; Tab four times, then Shift+Tab"

probe "keys: a disabled control is no stop of Tab":
  useLook(auditLook)
  var off: Id
  view = proc () =
    discard button("One")
    discard button("Two", enabled = false)
    off = ui.lastId
    discard button("Three")
  run(2)
  var hit = false
  for i in 0 ..< 4:
    key(KeyTab)
    run()
    if ui.focus == off: hit = true
  expect not hit, "keys: a disabled button is skipped", "Tab stopped on a disabled button",
         "three buttons, the middle disabled; Tab round"

probe "keys: Enter presses the default button, Esc closes a dialog":
  useLook(auditLook)
  var open = true
  var oked, canceled = 0
  var ed = ""
  view = proc () =
    dialog(open, "Name", 300):
      edit(ed)
      row:
        if button("OK", isDefault = true):
          inc oked
          open = false
        if button("Cancel"):
          inc canceled
          open = false
  run(3)
  key(KeyEnter)
  run(2)
  let enterOk = oked == 1 and not open
  open = true
  run(3)
  key(KeyEsc)
  run(2)
  expect enterOk and not open, "keys: Enter is OK, Esc closes the dialog",
         "Enter: " & $oked & " OK; Esc left the dialog " & (if open: "open" else: "closed"),
         "a dialog with a box, OK (default) and Cancel; Enter in the box, then Esc"

probe "focus: a dialog keeps Tab inside it, and gives the focus back":
  useLook(auditLook)
  var open = false
  var opener, inside1, inside2: Id
  var outside: Id
  view = proc () =
    if button("Open..."): open = true
    opener = ui.lastId
    discard button("Behind")
    outside = ui.lastId
    dialog(open, "Choose", 280):
      discard button("A")
      inside1 = ui.lastId
      if button("Close"): open = false
      inside2 = ui.lastId
  run(2)
  ui.focus = opener
  run()
  key(KeySpace)                      # (Space presses the focused button; Enter the default)
  run(3)
  let opened = open
  var leaked = false
  for i in 0 ..< 5:
    key(KeyTab)
    run()
    if ui.focus == outside or ui.focus == opener: leaked = true
  key(KeyEsc)
  run(3)
  expect opened and not leaked and ui.focus == opener, "focus: Tab stays in a dialog; the opener has it after",
         (if not opened: "Space did not open it; " elif leaked: "Tab reached a control behind the dialog; " else: "") &
           "after Esc the focus is " & (if ui.focus == opener: "the opener" else: "elsewhere"),
         "a button opens a dialog with two buttons; Tab five times in it; Esc"

probe "focus: the focused row deleted, the focus goes to its neighbour":
  useLook(auditLook)
  var items = @["Alpha", "Beta", "Gamma", "Delta"]
  var ids: seq[Id]
  view = proc () =
    ids.setLen(0)
    discard button("Toolbar")
    for it in items:
      withId(it):
        discard button(it)
        ids.add ui.lastId
  run(2)
  for i in 0 ..< 3:
    key(KeyTab)
    run()
  let had = ui.focus
  let at = ids.find(had)
  items.delete(at)                  # (Beta's row gone, as a Delete key's command does)
  run(3)
  let now = ui.focus
  expect at >= 0 and now != 0 and now == ids[min(at, ids.high)],
         "focus: recovered to the neighbour",
         "the focused row (" & $at & ") deleted: the focus went to " &
           (if now == 0: "nothing" else: "control " & $ids.find(now) & " of the list (-1: not in it)"),
         "a button, then four buttons in a loop; Tab to the second; remove it from the list"

probe "keys: the menu bar by Alt, the arrows, Enter; Esc gives the focus back":
  useLook(auditLook)
  var fired = ""
  var field: Id
  var ed = "x"
  view = proc () =
    menubar:
      menu "&File":
        if menuItem("&New"): fired = "New"
        if menuItem("&Open", enabled = false): fired = "Open"
        menuSeparator()
        if menuItem("E&xit"): fired = "Exit"
    edit(ed)
    field = ui.lastId
  run(2)
  ui.focus = field
  run()
  queue.add Event(kind: KeyDownEvent, key: KeyNone, mods: {AltPressed}, hasMods: true)
  queue.add Event(kind: KeyUpEvent, key: KeyNone, mods: {}, hasMods: true)
  run(2)
  let barOpen = ui.menuOpen or ui.popup != 0
  key(KeyDown)
  run()
  key(KeyDown)
  run()
  key(KeyEnter)
  run(2)
  let skip = fired == "Exit"
  fired = ""
  queue.add Event(kind: KeyDownEvent, key: KeyNone, mods: {AltPressed}, hasMods: true)
  queue.add Event(kind: KeyUpEvent, key: KeyNone, mods: {}, hasMods: true)
  run(2)
  key(KeyEsc)
  run(2)
  key(KeyEsc)
  run(2)
  expect barOpen and skip and ui.focus == field,
         "keys: Alt (File, New lit), Down to the grayed Open, Down, Enter: Exit; Esc back to the box",
         "Alt opened the bar: " & $barOpen & "; Down Down Enter chose " &
           (if skip: "Exit (by way of the grayed Open)" else: "another") &
           "; after Esc the focus is " & (if ui.focus == field: "the box" else: "not the box"),
         "a menu bar (File: New, Open disabled, -, Exit) over a text box with the focus; " &
           "Alt, Down, Down, Enter; Alt, Esc, Esc"

probe "keys: Shift+F10 and the menu key open the focused control's menu":
  useLook(auditLook)
  var ed = "hello"
  var field: Id
  view = proc () =
    edit(ed)
    field = ui.lastId
  run(2)
  ui.focus = field
  run()
  key(KeyF10, {ShiftPressed})
  run(2)
  let a = ui.popup != 0
  key(KeyEsc)
  run(2)
  key(KeyMenu)
  run(2)
  let b = ui.popup != 0
  key(KeyEsc)
  run(2)
  expect a and b, "keys: the context menu by Shift+F10 and the menu key",
         "Shift+F10: " & $a & ", the menu key: " & $b, "a text box with the focus; Shift+F10; Esc; the menu key"

probe "menus: pressed on a title, dragged to an item, let go: chosen":
  for (ln, lk) in looks:
    if lk != auditLook: continue
    useLook(lk)
    var fired = ""
    var barR: Rect
    view = proc () =
      menubar:
        menu "&File":
          barR = ui.lastRect
          if menuItem("&New"): fired = "New"
          if menuItem("&Open", enabled = false): fired = "Open"
          if menuItem("E&xit"): fired = "Exit"
      label "Page"
    run(2)
    let tx = barR.x + 10
    let ty = barR.y + barR.h div 2
    down(tx, ty)
    run(2)
    let r = ui.popupRect
    # (down the open menu to its third row, let go there)
    let ih = max(1, r.h div 3)
    move(tx + 10, r.y + ih div 2 + 2 * ih)
    run(2)
    up(tx + 10, r.y + ih div 2 + 2 * ih)
    run(3)
    expect fired == "Exit", "menus: press, drag, let go (" & ln & ")",
           "chose " & (if fired.len == 0: "nothing" else: fired),
           "press on File, move to its third row (Exit), let go"
    # (a click on a disabled item: nothing, the menu still open)
    fired = ""
    view = proc () =
      menubar:
        menu "&File":
          barR = ui.lastRect
          if menuItem("&New"): fired = "New"
          if menuItem("&Open", enabled = false): fired = "Open"
          if menuItem("E&xit"): fired = "Exit"
      label "Page"
    run(2)
    down(tx, ty)
    run()
    up(tx, ty)
    run(2)
    let r2 = ui.popupRect
    let ih2 = max(1, r2.h div 3)
    down(tx + 10, r2.y + ih2 div 2 + ih2)
    run()
    up(tx + 10, r2.y + ih2 div 2 + ih2)
    run(2)
    expect fired.len == 0 and ui.popup != 0, "menus: a disabled item clicked (" & ln & ")",
           "chose " & (if fired.len == 0: "nothing" else: fired) & "; the menu " &
             (if ui.popup != 0: "open" else: "closed"),
           "click File, then its disabled Open"
    key(KeyEsc)
    run(2)

probe "menus: Right opens a submenu, Left closes it, Esc one level":
  useLook(auditLook)
  var fired = ""
  view = proc () =
    menubar:
      menu "&Edit":
        if menuItem("&Undo"): fired = "Undo"
        submenu "&Transform":
          if menuItem("&Rotate"): fired = "Rotate"
          if menuItem("&Flip"): fired = "Flip"
        if menuItem("&Find"): fired = "Find"
    label "Page"
  run(2)
  queue.add Event(kind: KeyDownEvent, key: KeyNone, mods: {AltPressed}, hasMods: true)
  queue.add Event(kind: KeyUpEvent, key: KeyNone, mods: {}, hasMods: true)
  run(2)                           # (Alt: the first menu open, its first item -- Undo -- lit)
  key(KeyDown)                     # (Transform)
  run()
  key(KeyRight)                    # (its submenu, Rotate lit)
  run(2)
  key(KeyDown)                     # (Flip)
  run()
  key(KeyLeft)                     # (back to Transform)
  run(2)
  key(KeyDown)                     # (Find)
  run()
  key(KeyEnter)
  run(2)
  expect fired == "Find", "menus: Right into a submenu, Left out of it",
         "chose " & (if fired.len == 0: "nothing" else: fired),
         "Alt (Edit open, Undo lit), Down (Transform), Right, Down (Flip), Left, Down (Find), Enter"

probe "windows: a window in the app -- its title bar double-clicked, Ctrl+F4, Ctrl+F6":
  useLook(auditLook)
  var a = MdiWindow(title: "Accounts", r: rect(10, 10, 240, 150), open: true)
  var b = MdiWindow(title: "Orders", r: rect(270, 10, 240, 150), open: true)
  view = proc () =
    if beginMdi(380, "audit-mdi"):
      mdiWindow(a): label "A"
      mdiWindow(b): label "B"
      endMdi()
  run(3)
  # (the title bar of Orders, the active one, double-clicked -- its place is the area's own)
  let ar = mdiAreaRect("audit-mdi")
  let tx = ar.x + b.r.x + 60
  let ty = ar.y + b.r.y + 8
  down(tx, ty, clicks = 1)
  run()
  up(tx, ty)
  run()
  down(tx, ty, clicks = 2)
  run()
  up(tx, ty)
  run(3)
  let maxed = b.maximized
  b.maximized = false
  run(2)
  key(KeyF6, {CtrlPressed})
  run(2)
  key(KeyF4, {CtrlPressed})
  run(3)
  expect maxed and (not a.open or not b.open), "windows: double-click maximizes, Ctrl+F6 and Ctrl+F4",
         "double-click maximized: " & $maxed & "; after Ctrl+F6, Ctrl+F4 open: Accounts " & $a.open &
           ", Orders " & $b.open,
         "two windows in an mdi area; double-click Orders' title; Ctrl+F6; Ctrl+F4"

# ---- tooltips ---------------------------------------------------------------------------------

probe "tips: a tooltip goes with Esc, and comes with the keys too":
  useLook(auditLook)
  var br: Rect
  var bid: Id
  view = proc () =
    discard button("Print")
    bid = ui.lastId
    br = ui.lastRect
    tooltip("Print the page")
  run(2)
  move(br.x + 5, br.y + 5)
  run(50)                            # (800 ms: past the tip's 600)
  let shown = tipShown() == "Print the page"
  key(KeyEsc)
  run(2)
  let gone = tipShown() == ""
  move(W - 5, H - 5)
  run(2)
  ui.focus = 0
  run()
  key(KeyTab)
  run(50)
  let byKeys = ui.focus == bid and tipShown() == "Print the page"
  expect shown and gone, "tips: Esc puts a tooltip away (WCAG 1.4.13)",
         "shown: " & $shown & ", still there after Esc: " & $(not gone),
         "rest the pointer on a button with a tip 800 ms; Esc"
  expect byKeys, "tips: a tooltip for the control the keys brought the focus to",
         "the focus on the button by the keys, 800 ms: no tip",
         "Tab to a button with a tip; wait"

# ---- what each look shows ---------------------------------------------------------------------

proc ringSeen(lk: UiLook; sc: Theme): bool =
  ## (the focus shown round a button brought to it by Tab: pixels round it differ)
  uiLook = lk
  ui.theme = sc
  var br: Rect
  view = proc () =
    discard button("Ring")
    br = ui.lastRect
    discard button("Other")
  run(3)
  ui.focus = 0
  run(2)
  var before: seq[uint32]
  let o = inset(br, -6)
  for y in o.y ..< o.y + o.h:
    for x in o.x ..< o.x + o.w: before.add px(x, y)
  key(KeyTab)
  run(20)
  var changed = 0
  var k = 0
  for y in o.y ..< o.y + o.h:
    for x in o.x ..< o.x + o.w:
      if px(x, y) != before[k]: inc changed
      inc k
  changed > 20

probe "focus: the focus shows in every look and scheme":
  for (ln, lk, sc) in [("classic", lookClassic, Classic), ("glass", lookGlass, GlassLight),
                       ("glass dark", lookGlass, GlassDark), ("gloss", lookGloss, GlossLight),
                       ("gloss dark", lookGloss, GlossDark), ("gloss onyx", lookGloss, GlossOnyx),
                       ("harmony", lookHarmony, HarmonyLight), ("harmony dark", lookHarmony, HarmonyDark),
                       ("web", lookWeb, lookSchemes(lookWeb).light), ("web dark", lookWeb, lookSchemes(lookWeb).dark),
                       ("lumen", lookLumen, LumenLight), ("lumen dark", lookLumen, LumenDark),
                       ("high contrast", lookClassic, HighContrast)]:
    if lk != auditLook: continue
    expect ringSeen(lk, sc), "focus: shown by Tab (" & ln & ")",
           "Tab to a button: no ring round it", "two buttons; Tab to the first (" & ln & ")"

# ---- names a screen reader reads --------------------------------------------------------------

probe "access: a tool button with only an icon has a name":
  useLook(auditLook)
  accessKeep = true
  view = proc () =
    toolbar:
      discard toolButton(nfSave)
  run(3)
  var unnamed = 0
  for n in accessLast:
    if n.role == arButton and n.name.strip.len == 0: inc unnamed
  accessKeep = false
  expect unnamed == 0, "access: every button named",
         $unnamed & " button(s) with no name (an icon alone, no tip)",
         "toolbar: toolButton(nfSave) -- no tip given"

echo ""
let bad = results.countIt(not it[0])
echo "audit: ", results.len, " probes, ", bad, " findings"
quit(if bad > 0: 1 else: 0)
