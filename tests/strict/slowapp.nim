## (tests/test_strict.nim's program: a frame that decodes a picture on the window's thread, then
## one that takes 15 ms of the app's code)
import std/[os, monotimes, times]
import retroui
include "../harness.nim"
fakeDriver()
startApp("Slow", W, H)
let pic = getTempDir() / "retro-strict.png"
writeFile(pic, "not a picture")
var phase = 0
view = proc () =
  label "Slow"
  if phase == 1: discard loadPicture(pic, 10, 10)
  if phase == 2:
    let t0 = getMonoTime()
    while (getMonoTime() - t0).inMilliseconds < 15: discard
run(3)
phase = 1
ui.redraw = true
run(1)
phase = 2
invalidate()
run(1)
removeFile(pic)
