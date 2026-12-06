## A system view over the app's drawing (0.99.3, `overView`: Android lays it under the app's
## picture, as an under view): its place cut clear at the end of its layer -- what the app draws
## after it in that layer does not cover it, a layer above (a menu, a dialog) does --, and a press
## on it is the view's even where a control of that layer was drawn after it; under the drawing
## (`underView`) such a control takes it. A part kept by `memo` with a system view in it is not
## kept (E1).

import retroui
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Over", W, H)

var presses: seq[string]
underForward = proc (key: string; action, x, y: int) {.nimcall.} =
  if action == 0: presses.add key

var over = true
let spot = rect(100, 100, 200, 120)
view = proc () =
  fill(rect(0, 0, W, H), color(200, 0, 0))
  if over: overView("v", spot) else: underView("v", spot)
  # (a button of the base layer drawn after it, over its middle)
  discard interact(Id(7), rect(150, 140, 60, 30))
  fill(rect(150, 140, 60, 30), color(0, 200, 0))
  # (a layer above: a menu's corner over it)
  pushLayer(LayerPopup)
  fill(rect(260, 180, 80, 80), color(0, 0, 200))
  popLayer()

run(3)
check px(200, 110) == 0, "over: its place clear"
check px(170, 150) == 0, "over: what its layer draws after it, not over it"
check px(280, 200) == 0x0000C8'u32, "over: a layer above drawn over it"
check px(50, 50) == 0xC80000'u32, "over: the rest as drawn"
check frameTree()[0].kind == nkView or frameTree()[1].kind == nkView, "its node in the frame tree"
click(rect(160, 145, 10, 10), dx = 5)
check presses == @["v"], "over: a press on the control drawn after it is the view's"

over = false
presses.setLen(0)
run(3)
check px(170, 150) == 0x00C800'u32, "under: what is drawn after it, over it"
click(rect(160, 145, 10, 10), dx = 5)
check presses.len == 0, "under: the control drawn on it takes the press"
click(rect(110, 200, 10, 10), dx = 5)
check presses == @["v"], "under: a press beside it is the view's"
# (a part kept by memo with a system view in it: not kept -- its view is shown by its code)
var withView = true
view = proc () =
  memo("card", 1):
    label "A card"
    if withView: viewNode("v", rect(10, 40, 100, 60))
run(3)
let ranBefore = memosReplayed().ran
run(3)
check memosReplayed().ran - ranBefore >= 3, "memo: a part with a system view runs each frame"
withView = false
invalidate()
run(2)
let keptBefore = memosReplayed().replayed
run(3)
check memosReplayed().replayed > keptBefore, "memo: without one, kept"
echo "test_overview: ", passed, " checks passed"
