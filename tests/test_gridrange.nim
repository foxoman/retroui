## A grid's frozen columns and its cells chosen as a range (0.99.35): the first column stays put
## scrolled sideways, the others under it; Shift with the arrows, a click and a drag choose cells,
## Ctrl+A all of them, Ctrl+C copies them as tab-separated text.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import retroui
import retroui/business
import retroui/uirelays/[input, access]
import harness

fakeDriver()
startApp("Grid range", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var
  cols = @[column("Name", 100), column("Jan", 100), column("Feb", 100), column("Mar", 100),
           column("Apr", 100), column("May", 100)]
  data: seq[seq[string]]
  sel = 0
  ev: GridEvent
for r in 0 ..< 20:
  var row: seq[string]
  for c in 0 ..< 6: row.add "r" & $r & "c" & $c
  data.add row
data[2][2] = "a\tb"           # (a tab in a cell: a space in the copy)

view = proc () =
  ev = grid(cols, data, sel, height = 8, w = 360, frozen = 1, cellRange = true)

run(3)
proc cellRect(name: string): Rect =
  let k = findNode(accessLast, name, {arCell})
  doAssert k > 0, "no cell " & name
  nodeRect(accessLast[k])

let c11 = cellRect("r1c1")
click(c11)
run(2)
check ev.cells == (1, 1, 1, 1), "a click: that cell chosen (" & $ev.cells & ")"
key(KeyRight, {ShiftPressed})
key(KeyDown, {ShiftPressed})
run(2)
check ev.cells == (1, 1, 2, 2), "Shift with the arrows: two by two (" & $ev.cells & ")"
key(KeyC, {CtrlPressed})
run()
check ev.copied or getClipboardText() == "r1c1\tr1c2\nr2c1\ta b\n",
      "Ctrl+C: the cells as tab-separated text, a cell's tab a space (" &
      getClipboardText().escape & ")"
check getClipboardText() == "r1c1\tr1c2\nr2c1\ta b\n", "...exactly"

key(KeyRight)
run()
check ev.cells == (2, 3, 2, 3), "an arrow without Shift: one cell again (" & $ev.cells & ")"

# (frozen: the first column where it was, scrolled to the last)
let nameAt = cellRect("r2c0").x
for i in 0 ..< 4: key(KeyRight)
run(30)
check ev.curCol == 5, "the last column the current one"
check cellRect("r2c0").x == nameAt, "the frozen column stayed put (" & $nameAt & ", " &
      $cellRect("r2c0").x & ")"
check cellRect("r2c5").x + cellRect("r2c5").w <= nameAt + 360,
      "the last column scrolled into view beside it"
check cellRect("r2c5").x >= nameAt + 100, "...not under the frozen one"

# (a drag across cells)
key(KeyHome)
for i in 0 ..< 6: key(KeyLeft)
run(30)
let a = cellRect("r3c0")
let b = cellRect("r5c1")
down(a.x + 10, a.y + a.h div 2)
run()
move(a.x + 30, a.y + a.h div 2 + 4)
run()
move(b.x + 10, b.y + b.h div 2)
run()
up(b.x + 10, b.y + b.h div 2)
run(2)
check ev.cells == (3, 0, 5, 1), "dragged from one cell to another: those between (" & $ev.cells & ")"

key(KeyA, {CtrlPressed})
run(2)
check ev.cells == (0, 0, 19, 5), "Ctrl+A: every cell (" & $ev.cells & ")"

echo "gridrange: ", passed, " checks passed"
