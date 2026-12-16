## 0.99.31's checks: built by Nim 2.4.4 or newer (2.2 no more); `takePress` gone, `takeAnyPress`
## in its place; Android's views in the picture always (RETRO_WINDOW_SURFACE gone); the background
## let go quiet (`backgroundQuiet`: what was not begun dropped and no longer waited for, what ran
## waited for); a frame that changed the screen told from one at rest (`frameChangedScreen`); a
## scrolled view whose pixels cannot be moved says why (`scrollMoveWhy`).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, monotimes, times]
import retroui
import retroui/[background, feed, motion]
from retroui/gfx import scrollMoveWhy, scrollMoves, scrollMovesAlways
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- what is gone -----------------------------------------------------------------------------------

check (NimMajor, NimMinor, NimPatch) >= (2, 4, 4), "built by Nim 2.4.4 or newer"
check not compiles(takePress()), "takePress() gone"
check compiles(takeAnyPress()), "takeAnyPress() in its place"
check not viewsInPicture(), "views in the picture: Android's alone, always there"

# ---- the background let go quiet --------------------------------------------------------------------

let dir = getTempDir() / "retro-v09931"
createDir(dir)
for i in 0 ..< 40: writeFile(dir / ($i & ".txt"), "x")
fakeDriver()
startApp("v0.99.31", W, H)
var called = 0
let counted: TaskDone = proc (r: var TaskResult) {.closure.} = inc called
for i in 0 ..< 30: discard folderAsync(dir, onDone = counted)
let t0 = getMonoTime()
backgroundQuiet()
check (getMonoTime() - t0).inMilliseconds < 2000, "backgroundQuiet back before its time"
discard finished()                     # (what ran: its callbacks)
let after = called
sleep(100)
discard finished()
check called == after, "nothing finished after it: what was not begun dropped, what ran waited for"
check not busy(), "... and no longer waited for (" & $called & " of 30 ran)"
removeDir(dir)

# ---- a frame that changed the screen, one at rest ---------------------------------------------------

var f: Feed
var twoColors = false
var changed = 0                         # (frames that changed something: the frame before's, read in this one)
view = proc () =
  if frameChangedScreen: inc changed
  if twoColors:
    fill(rect(0, 0, W div 2, H), color(200, 40, 40))
    fill(rect(W div 2, 0, W - W div 2, H), color(40, 40, 200))
  for i in feed(300, f, rowH = 24):
    label "Row " & $i
  drawLabel(4, H - 20, "The pointer at " & $ui.mx, color(20, 20, 20))   # (over the view: a move shows)
run(3)
var was = changed
run(3)
check changed == was, "frames at rest: none changed anything"
move(40, 40)
run(1)
check changed > was, "the pointer moved: a frame that changed something (" & $(changed - was) & ")"

# ---- a scrolled view that cannot be moved says why ---------------------------------------------------

scrollMovesAlways = true                # (moved on the CPU however fast it draws)
twoColors = true
run(2)
for k in 0 ..< 3:
  scrollBy(f, 24)
  run(1)
check scrollMoveWhy == "more than one flat color under the view",
      "two colors under the view: said (" & scrollMoveWhy & ")"
twoColors = false
run(2)
for k in 0 ..< 3:
  scrollBy(f, 24)
  run(1)
let moves = scrollMoves
scrollBy(f, 24)
run(1)
check scrollMoveWhy == "" and scrollMoves > moves, "one flat color under it: moved, nothing said"

# ---- flung: dragged along steps, thrown, sprung to one -----------------------------------------------

ui.touch = true
var sel = 2
var fl: Fling
view = proc () =
  let r = rect(0, 40, W, 100)
  let hit = interact(idOf("strip"), r, drags = true)
  fl = flung(hit, sel, 100.0, 0 .. 4)
run(3)
check fl.pos == 200.0 and not fl.moving, "at rest on its step: 2 steps of 100 (" & $fl.pos & ")"
# (held still, dragged 150 px to the left: a step and a half on, let go after a pause -- no throw)
down(300, 80)
run(1)
for k in 1 .. 15:
  move(300 - 10 * k, 80)
  run(1)
check fl.held and abs(fl.pos - 350.0) < 1, "held: the finger's 150 pixels on (" & $fl.pos & ")"
harness.ticks += 200                                     # (held still a moment: let go without a throw)
up(150, 80)
run(1)
check sel == 4 and fl.moving, "let go: the nearest step, 3.5 rounded up -- 4 -- springing there"
for k in 0 ..< 120: run(1)
check fl.pos == 400.0 and not fl.moving, "... and at rest there (" & $fl.pos & ")"
# (past the last step: a third of the way)
down(300, 80)
run(1)
for k in 1 .. 15:
  move(300 - 10 * k, 80)
  run(1)
check abs(fl.pos - 450.0) < 1, "dragged 150 pixels past the end: 50 of them (" & $fl.pos & ")"
harness.ticks += 200
up(150, 80)
run(1)
for k in 0 ..< 120: run(1)
check sel == 4 and fl.pos == 400.0, "let go: back on the last step"
# (the app moves it: a key, a tap)
sel = 0
run(1)
check fl.moving, "the app's step changed: it springs there"
for k in 0 ..< 120: run(1)
check fl.pos == 0.0 and not fl.moving, "... and rests on it"

echo "test_v09931: ", passed, " checks passed"
