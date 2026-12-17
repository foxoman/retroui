## dragNumber and dragNumbers (0.99.34): a number dragged across (Shift faster), kept to its range
## and its places; a click types in it; the arrows step it; two to four side by side, their axes'
## tabs.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui
import retroui/uirelays/[input, access]
import harness

fakeDriver()
startApp("Drag", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var
  a = 0.0
  pos: array[3, float32] = [1'f32, 2, 3]
  size = [10.0, 20.0]
  changed = 0

view = proc () =
  if dragNumber(a, speed = 0.5, lo = -100, hi = 100, decimals = 1, w = 120, label = "X"): inc changed
  dragNumbers(pos, speed = 0.1, decimals = 2, w = 360)
  dragNumbers(size, speed = 1, lo = 0, decimals = 0, w = 240, labels = "WH")

run(3)
let first = findNode(accessLast, "X", {arSpinButton})
check first > 0 and accessLast[first].value == "0.0", "a number field to drag, named by its tab"
let r = nodeRect(accessLast[first])
let cx = r.x + r.w div 2
let cy = r.y + r.h div 2
down(cx, cy)
run()
move(cx + 20, cy)
run()
move(cx + 40, cy)
run()
up(cx + 40, cy)
run(2)
check a == 20.0 and changed > 0, "dragged 40 pixels right at 0.5: 20 (" & $a & ")"
check ui.focus != 0 and accessLast[findNode(accessLast, "X", {arSpinButton})].value == "20.0",
      "...shown to its places"

down(cx, cy)
run()
move(cx - 10, cy)
run()
key(KeyNone, {ShiftPressed})
move(cx - 30, cy)
run()
up(cx - 30, cy)
run(2)
check a == -100.0, "Shift: ten times as fast, kept to its range (" & $a & ")"

click(r, dx = r.w div 2)
run(3)
typeText("12.5")
key(KeyEnter)
run(3)
check a == 12.5, "a click without a drag: typed in (" & $a & ")"
run(3)
check findNode(accessLast, "X", {arSpinButton}) > 0, "...a field to drag again after Enter"

let y = findNode(accessLast, "Y", {arSpinButton})
check y > 0 and accessLast[y].value == "2.00", "three side by side: X, Y, Z"
let yr = nodeRect(accessLast[y])
let zx = findNode(accessLast, "Z", {arSpinButton})
check zx > 0 and nodeRect(accessLast[zx]).x > yr.x + yr.w and nodeRect(accessLast[zx]).y == yr.y,
      "...in a row"
down(yr.x + yr.w div 2, yr.y + 4)
run()
up(yr.x + yr.w div 2, yr.y + 4)
run(2)
key(KeyEsc)
run(2)
key(KeyRight)
run(2)
check abs(pos[1] - 2.1) < 1e-5, "typed in, Esc: the arrows step it (" & $pos[1] & ")"

let wn = findNode(accessLast, "W", {arSpinButton})
let wr = nodeRect(accessLast[wn])
down(wr.x + wr.w div 2, wr.y + 4)
run()
move(wr.x + wr.w div 2 - 50, wr.y + 4)
run()
up(wr.x + wr.w div 2 - 50, wr.y + 4)
run(2)
check size[0] == 0.0 and size[1] == 20.0, "W dragged below 0: kept at 0, H as it was (" & $size[0] & ")"

echo "test_dragnumber: ", passed, " passed"
