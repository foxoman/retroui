## Tests of what 0.85 filled in: a finger's selection in a text box has a handle at each end
## that moves that end; the system's high contrast brings the High Contrast colors, not kept
## as the user's; edit mode for swipe rows; the window's place kept for the next run.

import std/os
import retroui
import retroui/uirelays/services   # (keepWindowPlace, keptWindowPlace)
import harness

putEnv("RETRO_TOUCH", "1")
fakeDriver()
startApp("gaps", W, H)
doAssert ui.touch, "a touch screen"

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc near(p: uint32; c: Color; tol = 30): bool =
  abs(int((p shr 16) and 255) - int(c.r)) + abs(int((p shr 8) and 255) - int(c.g)) +
    abs(int(p and 255) - int(c.b)) <= tol

proc countNear(c: Color; r: Rect; tol = 30): int =
  for y in max(0, r.y) ..< min(H, r.y + r.h):
    for x in max(0, r.x) ..< min(W, r.x + r.w):
      if near(px(x, y), c, tol): inc result

# ---- a finger's selection: a handle at each end ----------------------------------------------

block:
  var s = "one two three four"
  var box: Rect
  view = proc () =
    discard edit(s, w = 400)
    box = ui.lastRect
    space(80)
    label "below"
  run(3)
  # (a tap: the caret, no handles; a double tap on "two": it is chosen, the handles come)
  let y = box.y + box.h div 2
  let twoX = box.x + 4 + textWidth("one t")
  down(twoX, y); run(); up(twoX, y); run(3)
  check ui.focus != 0, "a tap gives the box the focus"
  let bare = countNear(ui.theme.select, rect(box.x, box.y + box.h, box.w, 20))
  down(twoX, y, clicks = 2); run(); up(twoX, y); run(3)
  let st = state(ui.focus)
  check min(st.caret, st.anchor) == 4 and max(st.caret, st.anchor) == 8,
        "a double tap chooses the word (and its space, as 3.1 does): " & $st.anchor & ".." & $st.caret
  let endX = box.x + 4 + textWidth("one two ") - 1
  let dots = countNear(ui.theme.select, rect(endX - 8, box.y + box.h div 2, 16, box.h))
  check dots > bare + 10, "a handle hangs at the selection's end: " & $dots
  # (the end's handle dragged on, past "three": the selection goes with it)
  let footY = box.y + (box.h + lineHeight()) div 2 + 4
  down(endX + 1, footY); run()
  # (0.99.62: to the word's end, not to the middle of the space after it: that is the next letter's half)
  let farX = box.x + 4 + textWidth("one two three") - 1
  for k in 1 .. 6:
    move(endX + 1 + (farX - endX) * k div 6, footY); run()
  up(farX, footY); run(2)
  let st2 = state(ui.focus)
  check min(st2.caret, st2.anchor) == 4 and max(st2.caret, st2.anchor) == 13,
        "dragging the end's handle moves the end: " & $st2.anchor & ".." & $st2.caret
  check s == "one two three four", "and changes nothing of the text"
  # (the start's handle dragged back to the start of the text)
  let startX = box.x + 4 + textWidth("one ")
  let topY = box.y + (box.h - lineHeight()) div 2 - 4
  down(startX, topY); run()
  for k in 1 .. 6:
    move(startX - (startX - box.x) * k div 6, topY); run()
  up(box.x + 1, topY); run(2)
  let st3 = state(ui.focus)
  check min(st3.caret, st3.anchor) == 0 and max(st3.caret, st3.anchor) == 13,
        "dragging the start's handle moves the start: " & $st3.anchor & ".." & $st3.caret

# ---- edit mode: a swipe row is edited as a table row is ---------------------------------------

block:
  var items = @["Milk", "Bread", "Eggs"]
  var editing = false
  var rows: seq[Rect]
  var gone = -1
  view = proc () =
    rows.setLen(0)
    editTableGroup "", editing:
      for i, it in items:
        let h = swipeRow(it, ["Archive", "Delete"])
        rows.add ui.lastRect
        if h.deleted: gone = i
  run(3)
  let plain = rows[1]
  editing = true
  run(3)
  check rows.len == 3, "the swipe rows are drawn in edit mode"
  # (the second row's minus, then its Delete)
  let r = rows[1]
  click(rect(r.x, r.y, dp(50), r.h), dx = dp(24)); run(3)
  click(rect(r.x + r.w - dp(60), r.y, dp(60), r.h), dx = dp(30)); run(2)
  check gone == 1, "its minus, then its Delete: the row is to be deleted (" & $gone & ")"
  check plain.h > 0, "and out of edit mode it is a swipe row"

# ---- the system's high contrast ------------------------------------------------------------------

block:
  putEnv("RETRO_SYSTEM_CONTRAST", "1")
  check systemPrefs().highContrast, "the system's high contrast is read (RETRO_SYSTEM_CONTRAST here)"
  putEnv("RETRO_SYSTEM_CONTRAST", "0")
  check not systemPrefs().highContrast, "and when it is off"
  ui.theme = Classic
  var s: Settings
  storeAppearance(s)
  let mine = s.getOrDefault("look.colors", "")
  bringContrast(HighContrastWhite)
  check contrastFollowed(), "its colors brought are the system's"
  var s2: Settings
  s2["look.colors"] = mine
  storeAppearance(s2)
  check s2.getOrDefault("look.colors", "") == mine, "they are not kept as the user's colors"
  ui.theme = Midnight
  check not contrastFollowed(), "colors the user chooses then are the user's"

# ---- the window's place, kept for the next run ---------------------------------------------------

block:
  let f = getTempDir() / "retro-gaps-place"
  putEnv("RETRO_WINDOW_STATE", f)
  keepWindowPlace(40, 30, 500, 400, 640, 480)
  let k = keptWindowPlace(640, 480)
  check k.found and k.x == 40 and k.y == 30 and k.w == 500 and k.h == 400,
        "where the window was and its size, read back at the next start"
  let other = keptWindowPlace(800, 600)
  check other.found and other.w == 0, "a size the app asks for anew wins over the one kept"
  removeFile(f)
  delEnv("RETRO_WINDOW_STATE")

echo "gaps ok (", passed, " checks)"
