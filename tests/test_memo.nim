## `memo` (0.97): a part of the window whose code runs again only when what it shows changed --
## the same pixels drawn from what it kept, its controls' ids unchanged for what comes after it,
## run again when its inputs change, when the pointer is over it, when a key is pressed; a
## spinner in a big window re-running only itself. And animations only where seen: a spinner
## scrolled out of view asks for no frames; the inspector names what asked for one.

import std/[hashes, strutils]
import retroui
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Memo", W, H)

var
  useMemo = true
  likes = 3
  clicked = 0
  bigRuns = 0
  afterId: Id
  showSpinner = true

var likeAt: Rect
proc bigPart() =
  inc bigRuns
  if button("Like"): inc clicked
  likeAt = ui.lastRect
  for i in 0 ..< 40:
    label "Line " & $i & " of a part that does not change -- " & $likes & " likes"

view = proc () =
  if useMemo:
    memo("big", likes):
      bigPart()
  else: bigPart()
  if button("After"): discard
  afterId = ui.lastId
  if showSpinner: spinner()

run(3)
ui.focus = afterId              # (the focus elsewhere: a part with the focus in it runs, for its ring)
run(2)
var before: seq[uint32]
let ran0 = bigRuns
let (rep0, _) = memosReplayed()
run(10)
check bigRuns == ran0 and memosReplayed().replayed >= rep0 + 9,
      "a spinner turning beside it: the part's code not run again (" & $(bigRuns - ran0) & " runs, " &
      $(memosReplayed().replayed - rep0) & " drawn from what it kept)"
let idKept = afterId
before = pixels
useMemo = false
run(2)
check pixels == before, "the same pixels as the part's code draws"
check afterId == idKept, "the control after it keeps its id (its focus, its state)"
useMemo = true
run(2)

likes = 4
let r1 = bigRuns
run(1)
check bigRuns > r1, "what it shows changed: its code runs again"

# (a click on the button inside it: its code runs, the click is taken)
let c0 = clicked
click(likeAt)
check clicked == c0 + 1, "a button inside it clicked: the pointer over it runs its code"
move(W - 2, H - 2)
run(3)
let r2 = bigRuns
key(KeyA)
run(1)
check bigRuns > r2, "a key pressed: its code runs (Tab, a shortcut)"

# ---- animations only where seen -------------------------------------------------------------------

view = proc () =
  panel(200):
    for i in 0 ..< 60: label "Row " & $i
    spinner()
run(4)
check ui.wakeAt == 0 and not ui.redraw, "a spinner scrolled out of view asks for no frames"
showSpinner = true
view = proc () =
  label "At rest"
  spinner()
whyFrames = true
run(3)
check ui.wakeAt > 0 and "spinner" in wakeWhat, "...in view it does, and the inspector names it: " & wakeWhat
whyFrames = false

echo "memo: ", passed, " checks passed"
