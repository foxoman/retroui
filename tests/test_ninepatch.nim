## A nine-patch (0.99.15, retroui/ninepatch): its corners kept, its edges and middle stretched or
## tiled, the middle left out, a gray one tinted, an Android .9.png read -- on the CPU (nine
## blits; the GPU draws the same parts as one draw).

import retroui, retroui/ninepatch
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const Red = 0xFFFF0000'u32
const Green = 0xFF00FF00'u32
const Blue = 0xFF0000FF'u32
const Black = 0xFF000000'u32

# (9 x 9: 3 x 3 corners red, the edges green -- the top edge's first column black --, the middle blue)
let pic = newBitmap(9, 9)
for y in 0 ..< 9:
  for x in 0 ..< 9:
    let ex = x >= 3 and x < 6
    let ey = y >= 3 and y < 6
    pic.px[y * 9 + x] = if ex and ey: Blue elif ex or ey: Green else: Red
pic.px[0 * 9 + 3] = Black
pic.px[1 * 9 + 3] = Black
pic.px[2 * 9 + 3] = Black
changed(pic)

fakeDriver()
var r = rect(20, 20, 60, 40)
var edge = neStretch
var filled = true
var tint = Color()
var n = ninePatchOf([pic], (3, 3, 3, 3))
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  ninePatch(n, r, tint, edge, filled)
startApp("ninepatch", W, H)
setGpuMode(gmCpu)
run(2)
proc px(x, y: int): uint32 = pixels[y * W + x] or 0xFF000000'u32

check px(21, 21) == Red and px(78, 21) == Red and px(21, 58) == Red and px(78, 58) == Red,
      "its corners as they are, at its four corners"
check px(50, 40) == Blue and px(50, 21) == Green and px(21, 40) == Green, "...its edges and middle stretched"
var blacks = 0
for x in 24 .. 76:
  if px(x, 21) == Black: inc blacks
check blacks <= 20, "stretched: the top edge's black column one wide stripe (" & $blacks & " black)"
edge = neTile
invalidate()
run(2)
var stripes = 0
var was = false
for x in 23 .. 77:
  let b = px(x, 21) == Black
  if b and not was: inc stripes
  was = b
check stripes >= 10, "tiled: the top edge repeated at its own size (" & $stripes & " black stripes)"
edge = neStretch
filled = false
invalidate()
run(2)
check px(50, 40) == 0xFFFFFFFF'u32 and px(50, 21) == Green, "fill = false: the middle left out"
filled = true
r = rect(20, 20, 4, 4)
invalidate()
run(2)
check px(21, 21) == Red, "a room smaller than its corners: the corners smaller"
r = rect(20, 20, 60, 40)
# (a gray picture tinted: the theme's color)
let gray = newBitmap(9, 9)
for i in 0 ..< 81: gray.px[i] = 0xFFFFFFFF'u32
changed(gray)
n = ninePatchOf([gray], (3, 3, 3, 3))
tint = color(200, 40, 40)
invalidate()
run(2)
check (px(50, 40) and 0xFFFFFF'u32) == 0xC82828'u32, "a white picture tinted takes the tint's color"
tint = Color()

# (an Android .9.png: a border of one pixel, its black lines where it stretches and holds)
let png9 = newBitmap(11, 11)
for i in 0 ..< 121: png9.px[i] = 0
for y in 1 .. 9:
  for x in 1 .. 9: png9.px[y * 11 + x] = pic.px[(y - 1) * 9 + x - 1]
for x in 4 .. 6: png9.px[x] = Black                       # (top: stretches 3 .. 5 of the inside)
for y in 4 .. 6: png9.px[y * 11] = Black                  # (left)
for x in 2 .. 8: png9.px[10 * 11 + x] = Black             # (bottom: the content 1 .. 7)
for y in 3 .. 7: png9.px[y * 11 + 10] = Black             # (right: 2 .. 6)
changed(png9)
let nine = ninePatchOf(png9)
check nine.pics.len == 1 and nine.pics[0].w == 9 and nine.insets == (3, 3, 3, 3),
      ".9.png: the inside and its insets (" & $nine.insets & ")"
check nine.padding == (1, 2, 1, 2), "...and where its content goes (" & $nine.padding & ")"
check ninePadding(nine, rect(0, 0, 100, 50)) == rect(dp(1), dp(2), 100 - 2 * dp(1), 50 - 2 * dp(2)),
      "ninePadding: the room for what goes in it"
echo "ninepatch: ", passed, " checks passed"
