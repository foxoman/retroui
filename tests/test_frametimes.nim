## The frames' times over the app (0.99.3: `showFrameTimes`, RETRO_FPS=1): a box at the window's
## top right while it is on, nothing of it once it is off; the frames measured only while shown.

import retroui
import retroui/inspect
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Times", W, H)
view = proc () =
  discard button("Hello")

proc corner(): seq[uint32] =
  for y in 0 ..< 60:
    for x in W - 160 ..< W: result.add pixels[y * W + x]

run(3)
let before = corner()
check not frameTimesShown() and not frameTimesOn, "off: the frames not measured"
showFrameTimes(true)
run(3)
check frameTimesShown() and frameTimesOn, "on: the frames measured"
check corner() != before, "on: the box drawn at the top right"
check lastPresentMs >= 0, "on: putting the frame on the screen timed"
showFrameTimes(false)
run(3)
check corner() == before and not frameTimesOn, "off again: nothing of it left"
echo "test_frametimes: ", passed, " checks passed"
