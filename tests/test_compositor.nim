## The frame put on the screen by a thread of its own (0.99.1: a compositor thread), where the
## driver allows it (`presentAnyThread`): the same pixels as the program's own thread puts, put by
## the other thread, the next frame waiting for the last.

import retroui
import retroui/uirelays/screen
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
var mainThread = getThreadId()
var blitThreads: seq[int]
let plainBlit = drawRelays.blitRGBA
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool =
  {.cast(gcsafe).}:
    if getThreadId() notin blitThreads: blitThreads.add getThreadId()
    plainBlit(p, w, h, dst, f)
startApp("Compositor", W, H)
var n = 0
view = proc () =
  fill(rect(0, 0, W, H), Color(r: 250, g: 250, b: 250, a: 255))
  fill(rect(20 + n * 10, 30, 40, 40), Color(r: 200, g: 30, b: 30, a: 255))
  label("frame " & $n)

run(2)
presentWait()
let plain = pixels
check blitThreads == @[mainThread], "the program's thread puts its frames (the driver does not allow another)"
windowRelays.presentAnyThread = true
blitThreads.setLen 0
invalidate()
run(1)
presentWait()
check pixels == plain, "put by the compositor thread: the same pixels"
check blitThreads.len == 1 and blitThreads[0] != mainThread and presFrames >= 1,
      "... by a thread of its own (" & $presFrames & " frames)"
for i in 1 .. 5:
  n = i
  invalidate()
  run(1)
presentWait()
check px(20 + 5 * 10 + 5, 50) == 0xC81E1E and px(20 + 4 * 10 + 5, 50) == 0xFAFAFA and presFrames >= 6,
      "frame after frame: each waits for the last, the last one shown"
presentThreadOn = false
n = 6
invalidate()
run(1)
check px(20 + 6 * 10 + 35, 50) == 0xC81E1E, "presentThreadOn = false: the program's thread again"
echo "compositor: ", passed, " checks passed"
