## The frame drawn from scratch is the frame (0.99.44, after GPUI Fast's oracle test): a window of
## many controls -- a grid and a list that scroll (their rows moved, not drawn again), a panel
## that scrolls, tabs, text boxes, check boxes, a slider, a switch, a segmented choice, a progress
## bar -- driven through a long random history of clicks, wheel turns, drags and keys, in the
## Classic, Glass and Web looks. After each step the window as the kit drew it, a tile at a time,
## is the window drawn again whole at the same moment: nothing a changed tile, a moved row or a
## kept picture left behind.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, random, os]
import retroui
import retroui/uirelays/input
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed

fakeDriver()
startApp("oracle", W, H)
themeFade = 0
setSmoothScrolling(false)          # (nothing moving on its own: two draws of a moment are one)

var
  cols = @[Column(title: "Item", width: 120), Column(title: "Value", width: 90), Column(title: "State", width: 80)]
  gridSel = 0
  listSel = 3
  items: seq[string]
  name = "Muscat"
  note = "Rates"
  paid = true
  extra = false
  level = 40
  seg = 1
  tab = 0
  on = true
  q = 3
for i in 0 ..< 200: items.add "Row " & $i

proc cell(row, col: int): string =
  case col
  of 0: "Item " & $row
  of 1: $(row * 7919 mod 1000)
  else: (if row mod 3 == 0: "Pending" else: "Done")

view = proc () =
  menubar:
    menu "&File":
      discard menuItem("&New")
      discard menuItem("&Open...")
    menu "&View":
      discard menuItem("&Compact")
  row([-1, -1]):
    col:
      edit(name)
      edit(note)
      row:
        discard checkbox("&Paid", paid)
        discard checkbox("E&xtra", extra)
      slider(level, 0, 100)
      toggle("Alerts", on)
      segmented(["Night", "Week", "Month"], seg)
      progress(float(level) / 100)
      quantity(q, 0, 10)
      tabs(tab, ["One", "Two"]):
        if tab == 0:
          scrollPanel(dp(90)):
            for i in 0 ..< 40: label "Line " & $i & " of the panel"
        else:
          discard listbox(items, listSel, rows = 5)
    col:
      discard grid(cols, 1000, cell, gridSel, height = -1)

proc pixelsNow(): seq[uint32] = pixels

proc sameAsWhole(step: string) =
  ## (the window as drawn, then drawn again whole at the same moments: the same pixels)
  run(1)
  let drawn = pixelsNow()
  ticks -= 32                      # (run(1) is two frames, 16 ms apart: the same two again)
  invalidate()
  run(1)
  let whole = pixelsNow()
  if drawn != whole:
    if getEnv("ORACLE_DUMP").len > 0:
      for (nm, px) in [("drawn", drawn), ("whole", whole)]:
        var f = open(getEnv("ORACLE_DUMP") & "-" & nm & ".ppm", fmWrite)
        f.write "P6\n" & $W & " " & $H & "\n255\n"
        for v in px: f.write chr(int((v shr 16) and 255)) & chr(int((v shr 8) and 255)) & chr(int(v and 255))
        f.close()
    var first = -1
    var n = 0
    for i in 0 ..< drawn.len:
      if drawn[i] != whole[i]:
        if first < 0: first = i
        inc n
    check false, step & ": the window as drawn differs from it drawn whole -- " & $n &
          " pixels, the first at " & $(first mod W) & "," & $(first div W)
  inc passed

var r = initRand(if getEnv("ORACLE_SEED").len > 0: parseInt(getEnv("ORACLE_SEED")) else: 4419)
let steps = if getEnv("ORACLE_STEPS").len > 0: parseInt(getEnv("ORACLE_STEPS")) else: 90
  ## (ORACLE_SEED, ORACLE_STEPS: another history, a longer one -- ORACLE_DUMP=path: the two frames
  ## that differ written as PPMs)
for look in [lookClassic, lookGlass, lookWeb]:
  uiLook = look
  ui.theme = if look == lookClassic: Classic else: lookSchemes(look).light
  invalidate()
  run(3)
  for step in 0 ..< steps:
    let x = r.rand(W - 1)
    let y = r.rand(H - 1)
    var what = ""
    case r.rand(9)
    of 0, 1, 2:
      what = "a click at " & $x & "," & $y
      click(rect(x, y, 1, 1), dx = 0, dy = 0)
    of 3, 4:
      what = "the wheel at " & $x & "," & $y
      move(x, y)
      queue.add Event(kind: MouseWheelEvent, x: 0, y: (if r.rand(1) == 0: 1 else: -1))
      run(1)
    of 5:
      what = "a drag from " & $x & "," & $y
      let x2 = clamp(x + r.rand(120) - 60, 0, W - 1)
      let y2 = clamp(y + r.rand(120) - 60, 0, H - 1)
      down(x, y)
      run(1)
      move((x + x2) div 2, (y + y2) div 2)
      run(1)
      move(x2, y2)
      up(x2, y2)
      run(1)
    of 6:
      what = "the pointer to " & $x & "," & $y
      move(x, y)
      run(1)
    of 7:
      let k = [KeyTab, KeyDown, KeyUp, KeyRight, KeyLeft, KeyPageDown, KeyHome, KeyEnd][r.rand(7)]
      what = "the key " & $k
      key(k)
      run(1)
    of 8:
      what = "typing"
      typeText("ab")
      run(1)
    else:
      what = "Esc"
      key(KeyEsc)
      run(1)
    sameAsWhole($look & ", step " & $step & ", " & what)

echo "test_oracle: ", passed, " checks passed"
