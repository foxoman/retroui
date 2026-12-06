## The arrow keys walk the frame tree (0.99.3, `arrowFocus`): the nearest control that way in the
## focused one's container first -- a shelf's next poster, not the one below that is nearer --,
## then out of it; a control a panel holds out of sight is reached, and the panel scrolls to it.

import retroui
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Arrows", W, H)
arrowFocus = true

const a1 = Id(101)
const a2 = Id(102)
const b1 = Id(103)
var col: array[20, Id]
var colRect: array[20, Rect]
var inner: Rect
var scene = 0

view = proc () =
  if scene == 0:
    # (two shelves of the app's own: the next on the first far to the right, one on the second
    # nearer down and to the right)
    nodeBegin(nkRow, 0, rect(0, 0, W, 40))
    discard interact(a1, rect(10, 10, 80, 24))
    discard interact(a2, rect(400, 10, 80, 24))
    nodeEnd(40)
    nodeBegin(nkRow, 0, rect(0, 50, W, 40))
    discard interact(b1, rect(120, 50, 80, 24))
    nodeEnd(40)
  else:
    beginPanel(height = 150, key = "list")
    for i in 0 ..< 20:
      discard button("Item " & $i)
      col[i] = ui.lastId
      colRect[i] = ui.lastRect
    endPanel()

run(2)
ui.focus = a1
run(1)
key(KeyRight)
run(2)
check ui.focus == a2, "Right: the shelf's next, not the nearer one on the shelf below"
key(KeyLeft)
run(2)
check ui.focus == a1, "Left: back along the shelf"
key(KeyDown)
run(2)
check ui.focus == b1, "Down: out of the shelf, to the one below"
let tree = frameTree()
var rows = 0
for n in tree:
  if n.kind == nkRow: inc rows
check rows == 2 and tree.len == 5, "the tree: two rows, three controls (" & $tree.len & " nodes)"

scene = 1
run(3)
# (the last item the panel shows, focused; Down: the next one, out of sight -- the panel scrolls)
var last = -1
for i in 0 ..< 20:
  let r = colRect[i]
  if r.y + r.h <= 150 + 20: last = i
doAssert last >= 0 and last < 19
ui.focus = col[last]
run(1)
key(KeyDown)
run(10)
check ui.focus == col[last + 1], "Down: the next item, out of sight in the panel"
var panelNode = -1
for i, n in frameTree():
  if n.kind == nkPanel: panelNode = i
check panelNode >= 0 and frameTree()[panelNode].scroll > 0, "the panel scrolled to it"
let seen = intersect(colRect[last + 1], frameTree()[panelNode].r)
check seen.h == colRect[last + 1].h, "... all of it in sight"
echo "test_arrowtree: ", passed, " checks passed"
