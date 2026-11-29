## A player's frame: a pane of the glass material in a clear 822 x 252 window, a 192-pixel picture
## turning on it, drawn by the CPU and sent -- what a floating player as Now Playing draws 30
## times a second. Prints the mean of 200 frames.
##
##   nim c -r -d:release tests/bench_player.nim [round]
import std/[monotimes, times, os, math, strutils]
import retroui, retroui/headless
const W = 822
const H = 252
let round = paramCount() >= 1 and paramStr(1) == "round"
useHeadless(W, H)
transparentFrame = true
uiLook = lookGlass
startApp("Bench", W, H)
ui.theme = GlassDark
var pic = newBitmap(192, 192)
for y in 0 ..< 192:
  for x in 0 ..< 192:
    pic.px[y * 192 + x] = 0xFF000000'u32 or uint32((x * 255 div 191) shl 16) or uint32((y * 255 div 191) shl 8) or 0x40'u32
changed(pic)
var took: seq[float]
for i in 0 ..< 240:
  discard beginFrame()
  glassMaterial(rect(8, 8, W - 16, H - 16), accent = color(255, 120, 40))
  let a = float(i) * 0.05
  if round: drawBitmapRound(pic, 130.0, 126.0, 96.0, a)
  else: drawBitmapTurned(pic, 130.0, 126.0, 192.0, 192.0, a)
  ui.redraw = true
  let t0 = getMonoTime()
  endFrame()
  took.add float((getMonoTime() - t0).inMicroseconds) / 1000
let kept = took[40 .. ^1]
var s = 0.0
for t in kept: s += t
echo "frame (drawn and sent): ", formatFloat(s / float(kept.len), ffDecimal, 2), " ms"
stopApp()
