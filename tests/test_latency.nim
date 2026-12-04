## Input to the screen (0.97): how long an input took from coming in to its frame on the screen is
## measured (`inputToScreenMs`); content dragged by a finger is drawn a little ahead of it, where it
## will be when the frame is shown -- never more than 24 points, taken back when the finger holds
## still, and where the finger left it when it lifts without a flick.

import std/os
import retroui
import retroui/feed
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

putEnv("RETRO_TOUCH", "1")
fakeDriver()
startApp("Latency", W, H)
var news: Feed
var clicks = 0
var scrolled = 0
view = proc () =
  if button("Tap"): inc clicks
  var once = true
  for i in feed(300, news):
    if once:
      scrolled = panelScrollY()
      once = false
    label "Post " & $i
    paragraph("A line or two of a post, to be dragged by a finger.")
run(3)
click(rect(10, 10, 40, 20))
check inputToScreenMs().last > 0, "a tap: its time to the screen measured (" & $inputToScreenMs().last & " ms)"

# (a finger dragging the feed up, 12 pixels a frame)
var y = 300
down(200, y)
run(1)
let start = scrolled
var aheadSeen = 0
for k in 0 ..< 10:
  y -= 12
  move(200, y)
  run(1)
  aheadSeen = max(aheadSeen, (scrolled - start) - (300 - y))
let travel = 300 - y
check aheadSeen > 0 and aheadSeen <= 24, "a finger dragging it: drawn ahead of the finger, at most 24 " &
      "points (" & $aheadSeen & ")"
# (the finger held still: its speed falls, the guess ahead taken back)
for k in 0 ..< 8: run(1)
let held = scrolled - start
up(200, y)
run(3)
check abs(held - travel) <= 1, "held still: where the finger has it (" & $held & " for " & $travel & ")"
check inputToScreenMs().lately > 0, "...each move's time to the screen measured (lately " &
      $inputToScreenMs().lately & " ms)"
echo "latency: ", passed, " checks passed"
