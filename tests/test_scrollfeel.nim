## How scrolling feels, one standard per system (0.99.4, `scrollFeel`): a flick slows as the
## system's does (iOS's goes further than Android's), a pull past a panel's end bounces (iOS,
## macOS), gives a little (Android) or does nothing (a desktop's touch screen), and a scroller
## with stops (`scrollSnap`) comes to rest on one -- the nearest to where its flick was going,
## or with `paging` the next one along, one at a time.

import std/os
import harness, retroui

fakeDriver()
startApp("scrollfeel", W, H)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

check platformScrollFeel("ios").overscroll == osBounce and platformScrollFeel("ios").flingTau == 500 and
      platformScrollFeel("android").overscroll == osStretch and platformScrollFeel("desktop").overscroll == osNone,
      "each system's: iOS bounces, Android gives a little, a desktop stops"
when not (defined(ios) or defined(macosx) or defined(android)):
  check getEnv("RETRO_SCROLL").len > 0 or scrollFeel == platformScrollFeel("desktop"), "this one's: a desktop's"

const sid = Id(0x5f0011'u32)
let area = rect(0, 0, 300, 300)
var v = 0
var hi = 5000
var stops: seq[int]
var every = 0
var paging = false

view = proc () =
  if stops.len > 0: scrollSnap(sid, stops, paging)
  elif every > 0: scrollSnap(sid, every, paging)
  scrollPan(sid, v, hi, area)
  scrollTick(sid, v, hi)

proc settle() =
  run(1)
  for i in 0 .. 300:
    if not scrolling(sid): break
    run(1)

proc flick(fast = 20) =
  ## (a finger dragged up the area and let go while moving: `fast` pixels a frame)
  down(100, 280)
  run(1)
  var y = 270
  move(100, y)
  run(1)
  for i in 0 .. 5:
    y -= fast
    move(100, y)
    run(1)
  up(100, y)
  settle()

ui.touch = true
run(2)
scrollFeel = platformScrollFeel("android")
v = 0
run(1)
flick()
let androidGone = v
scrollFeel = platformScrollFeel("ios")
v = 0
run(1)
flick()
let iosGone = v
check iosGone > androidGone and androidGone > 100,
      "the same flick: further on iOS (its 0.998 a ms) than on Android: " & $iosGone & " > " & $androidGone

every = 100
v = 0
run(1)
flick()
check v mod 100 == 0 and v > 100, "with a stop each 100 pixels: at rest on one (" & $v & ")"
paging = true
v = 0
run(1)
flick(fast = 40)
check v == 100, "paging: a strong flick goes one page on, not more (" & $v & ")"
flick(fast = 6)
check v == 200, "... and the next one (" & $v & ")"
every = 0
stops = @[0, 150, 420, 900]
paging = false
v = 0
run(1)
flick(fast = 8)
check v in stops, "stops of its own: at rest on one of them (" & $v & ")"
stops.setLen 0
paging = false

# a pull past a panel's top: the content follows on iOS, a little on Android, not on a desktop
var contentY = 0
view = proc () =
  beginPanel(300, "feelpanel")
  let r = place(0, 2000)
  contentY = r.y
  endPanel()
run(3)
proc pulled(): int =
  ## (how far the panel's content went down under a finger pulling 120 pixels past its top)
  run(2)
  let rest = contentY
  down(100, 60)
  run(1)
  move(100, 70)
  run(1)
  for y in countup(90, 180, 15):
    move(100, y)
    run(1)
  result = contentY - rest
  up(100, 180)
  for i in 0 .. 90: run(1)          # (sprung back)
scrollFeel = platformScrollFeel("ios")
let iosPull = pulled()
scrollFeel = platformScrollFeel("android")
let androidPull = pulled()
scrollFeel = platformScrollFeel("desktop")
let desktopPull = pulled()
check iosPull > androidPull and androidPull > 0 and desktopPull == 0,
      "pulled past the top: iOS " & $iosPull & ", Android " & $androidPull & ", a desktop " & $desktopPull
scrollFeel = platformScrollFeel()
echo "test_scrollfeel: ", passed, " checks passed"
