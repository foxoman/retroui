## Work held while a page moves (0.99.7): `pageMoving` while a finger is down, a list glides and
## 150 ms after; `runWhenStill`'s work run between frames once all is still -- one piece a wait,
## in order; no poller left in when there is nothing to do (an app at rest waits once, not every
## 50 ms).

import retroui
import harness

fakeDriver()
startApp("Still", W, H)
var ran: seq[int]
view = proc () =
  beginPanel(200, key = "list")
  for i in 0 ..< 60: label "Row " & $i
  endPanel()

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

run(3)
for i in 0 ..< 12: run()
check not pageMoving(), "at rest: nothing moves"
let pollers = idlePollers.len
runWhenStill(proc () = ran.add 1)
runWhenStill(proc () = ran.add 2)
check stillWaiting() == 2, "two pieces held"
run(4)
check ran == @[1, 2], "at rest: run in order, one at each wait (" & $ran & ")"
run(2)
check idlePollers.len == pollers, "its poller out again once nothing is held"

down(100, 100)
run()
check pageMoving(), "a finger down: moving"
runWhenStill(proc () = ran.add 3)
for i in 0 ..< 5:
  move(100, 100 - 10 * i)
  run()
check ran == @[1, 2], "held while the finger drags"
up(100, 50)
run()
check pageMoving(), "lifted: still moving for a while (a list glides, or 150 ms)"
for i in 0 ..< 60:
  if ran.len == 3: break
  run()
check ran == @[1, 2, 3], "run once the list came to rest (" & $ran & ")"
check not pageMoving(), "...and nothing moves then"
noteMotion()
check pageMoving(), "noteMotion: the app's own moving counts"
echo "still: ", passed, " checks passed"
