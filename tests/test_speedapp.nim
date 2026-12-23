## The speed example (examples/speed.nim) checked as a design is (0.97): at a small phone's, a
## phone's, a tablet's and a desktop's widths nothing it places goes past the window's edge and
## the page never scrolls sideways; its text stands out from its background as WCAG asks (4.5:1)
## in the light and the dark colors; at rest -- the feed and the gallery shown, nothing scrolling
## by itself -- it asks for no frames; scrolling by itself, it does.

import std/[os, monotimes, times]
import retroui
import retroui/background
import retroui/uirelays/screen
import harness
import ../examples/speed

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var winW, winH = 0
fakeDriver()
windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer; iconLen: int) =
  l.width = winW; l.height = winH; l.scaleX = 1; l.scaleY = 1; l.uiScale = 100
windowRelays.getWindowLayout = proc (): ScreenLayout =
  ScreenLayout(width: winW, height: winH, scaleX: 1, scaleY: 1, uiScale: 100)
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool = true

var widest = 0
placeGlide = proc (r: Rect): Rect =             # (each box the app places: how far right it goes)
  widest = max(widest, r.x + r.w)
  r
view = proc () =
  widest = 0
  speedView()

for (name, w, h, touch) in [("a small phone", 320, 640, true), ("a phone", 390, 844, true),
                            ("a tablet", 820, 1180, false), ("a desktop", 1280, 800, false)]:
  winW = w
  winH = h
  startApp("Retro Speed", w, h)
  setControlSizes(if touch: csTouch else: csDesktop)
  for t in 0 .. 1:
    tab = t
    run(4)
    let page = if t == 0: "the feed" else: "the gallery"
    check widest <= w and ui.pageMaxX == 0,
          name & " (" & $w & " wide), " & page & ": nothing past the edge (" & $widest & "), no sideways scroll"
  stopApp()

for th in [Classic, Dark]:
  check contrastOf(th.text, th.window) >= 4.5 and contrastOf(th.text, th.face) >= 4.5,
        "its text against its background: " & $contrastOf(th.text, th.window) & ":1"

proc settle() =
  ## (frames, real time passing, until the pictures' workers have nothing left)
  let t0 = getMonoTime()
  run(2)
  while busy() and (getMonoTime() - t0).inMilliseconds < 60_000:
    sleep(20)
    run()
  run(24)        # (0.99.47: a placeholder's last wake, 250 ms: it sweeps between the app's frames now)

winW = 480
winH = 820
startApp("Retro Speed", 480, 820)
tab = 0
selfScroll = false
whyFrames = true
settle()
check ui.wakeAt == 0 and not ui.redraw, "at rest, the feed shown: no frames asked (" & wakeWhat & ")"
tab = 1
settle()
check ui.wakeAt == 0 and not ui.redraw, "...the gallery shown: none"
selfScroll = true
run(3)
check ui.wakeAt > 0 or ui.redraw, "scrolling by itself: frames asked"
selfScroll = false
stopApp()
echo "speedapp: ", passed, " checks passed"
