## Animations made easy (0.97): `animate` for a number, a color, a box -- a spring or a timed
## curve --; `animateChanges`, where the controls glide when the layout moves them (a row added
## above, the rows below sliding down, each known by its `withId`); `keyframes` for a hop or a
## pulse; less movement asked: all at their places at once, no frames asked.

import std/math
import retroui
import retroui/motion
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Animate", W, H)

# ---- animate ------------------------------------------------------------------------------------

var target = 0.0
var got = 0.0
var col = color(0, 0, 0)
var gotCol: Color
view = proc () =
  got = animate(target, ease(160, cvLinear))
  gotCol = animate(col, springSnappy)
run(2)
check got == 0, "the first time: there at once"
target = 100
run(6)                       # (96 ms of 160)
check got > 40 and got < 75, "a timed curve on its way: " & $got
run(10)
check got == 100, "...there when its time is up"
col = color(255, 255, 255)
run(3)
check gotCol.r > 0 and gotCol.r < 255 and gotCol.r == gotCol.g, "a color on its way, every channel: " & $gotCol.r
run(80)
check gotCol == color(255, 255, 255) and ui.wakeAt == 0, "...there, and no frames asked at rest"

# ---- animateChanges ---------------------------------------------------------------------------------

var rows = @["b", "c"]
var at: seq[tuple[name: string; r: Rect]]
var glide = true
view = proc () =
  at.setLen(0)
  if glide:
    animateChanges(springSmooth):
      for n in rows:
        withId(n):
          at.add (n, place(120, 30))
  else:
    for n in rows:
      withId(n):
        at.add (n, place(120, 30))

proc yOf(n: string): int =
  for (name, r) in at:
    if name == n: return r.y
  -1

run(3)
let cBefore = yOf("c")
rows.insert("a", 0)
glide = false
run(1)
let cAfter = yOf("c")                 # (where the layout puts it now)
glide = true
rows = @["b", "c"]
run(30)
rows.insert("a", 0)
run(1)
check cAfter > cBefore and yOf("c") >= cBefore and yOf("c") < cBefore + (cAfter - cBefore) div 3,
      "a row added above: the one below starts from where it was (" & $cBefore & " to " & $cAfter &
      ": " & $yOf("c") & " the frame it changed)..."
run(4)
check yOf("c") > cBefore and yOf("c") < cAfter, "...on its way down (" & $yOf("c") & ")"
run(60)
check yOf("c") == cAfter and yOf("a") < yOf("b"), "...at its place; the new row came in at once at its own"
rows = @["c", "a", "b"]
run(1)
check yOf("c") > cAfter - (cAfter - cBefore) div 3, "sorted again: each row known by its id, from where it was"
run(60)
check yOf("c") < yOf("a") and yOf("a") < yOf("b"), "...in its new order"
setSmoothScrolling(false)
rows = @["b", "c", "a"]
run(1)
check yOf("b") < yOf("c") and yOf("c") < yOf("a") and ui.wakeAt == 0,
      "less movement asked: at their places at once, no frames"
setSmoothScrolling(true)

# ---- keyframes -------------------------------------------------------------------------------------

check keyframeValue([(0, 0.0), (100, 10.0), (200, 0.0)], 50, cvLinear) == 5 and
      keyframeValue([(0, 0.0), (100, 10.0), (200, 0.0)], 150, cvLinear) == 5 and
      keyframeValue([(0, 0.0), (100, 10.0), (200, 0.0)], 900, cvLinear) == 0,
      "a line of keyframes: between two, after the last"
var hop = 0.0
var hopping = true
view = proc () =
  hop = keyframes([(0, 0.0), (160, -20.0), (320, 0.0)], cvLinear, playing = hopping)
run(1)
let h0 = hop
run(5)                         # (80 ms)
check h0 > -5 and hop < -5 and hop > -20, "played from the frame it is first asked: " & $hop
run(15)                        # (320 ms on: round again)
check hop <= 0 and ui.wakeAt > 0, "again and again, frames asked while it plays"
hopping = false
run(2)
check hop == 0 and ui.wakeAt == 0, "stopped: its first value, no frames"

echo "animate: ", passed, " checks passed"
