## A change drawn is a change shown (0.99.60): each number of each drawing moved by its smallest step, one at a time,
## and the window as the kit drew it -- only what it took for changed -- is the window drawn whole. The kit tells what
## changed by a number made of each command; 0.99.59's laid a text's size over its color's alpha, a shape's corner over
## its second color, a frame's width over its flags: nine in ten steps of a small caption fading in were never drawn.
## And the number itself: two commands that differ in one bit of one field have two numbers.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, sets, importutils, math]
import retroui
import retroui/gfx {.all.}
import harness

fakeDriver()
startApp("cmdhash", 400, 300)
setSmoothScrolling(false)
themeFade = 0

var draw: proc ()
var v = 0
view = proc () =
  fill(rect(0, 0, 400, 300), color(250, 250, 250))
  draw()

let photo = newBitmap(24, 24)
for i in 0 ..< photo.px.len: photo.px[i] = 0xFF000000'u32 or uint32(i * 7919)
photo.changed()
let logo = newBitmap(24, 24)
for i in 0 ..< logo.px.len: logo.px[i] = if (i div 24 + i mod 24) mod 5 == 0: 0 else: 0xFF2060C0'u32
logo.changed()

let ink = color(20, 40, 200)
let box0 = rect(40, 40, 120, 70)
proc f(lo, hi: float): float = lo + (hi - lo) * float(v) / 60
proc b(lo = 2): uint8 = uint8(lo + v * 4)

var shown = 0
var stale: seq[string]
template steps(name: string; body: untyped) =
  ## (`body` at sixty values of `v`, one after the other: each drawn in part, then whole)
  draw = proc () = body
  v = 0
  invalidate()
  run(2)
  var lost = 0
  for k in 1 .. 60:
    v = k
    run(1)
    let part = pixels
    invalidate()
    run(1)
    inc shown
    if part != pixels: inc lost
  if lost > 0: stale.add name & ": " & $lost & " of 60 steps not shown"

for size in [0.7, 0.86, 1.0, 1.5, 2.3]:
  let st = style(size = size)
  let bold = style(size = size, bold = true)
  steps "words of size " & $size & " fading in": text(20, 20, "Muscat 86%", withAlpha(ink, int(b())), st)
  steps "words of size " & $size & " in another red": text(20, 20, "Muscat 86%", color(b(), 40, 200), st)
  steps "Arabic of size " & $size & " fading in": text(20, 20, "مسقط", withAlpha(ink, int(b())), bold)
  steps "outlined words of size " & $size: textOutlined(20, 20, "Sohar", color(255, 255, 255), color(b(), b(), 0), bold)
steps "words growing": text(20, 20, "Muscat", ink, style(size = f(0.7, 2.5)))
for rad in [0.0, 0.7, 1.3, 8.0, 35.0]:
  steps "a box of corner " & $rad & " fading in": roundRect(box0, rad, withAlpha(ink, int(b())))
  steps "a box of corner " & $rad & " of another blue": roundRect(box0, rad, color(20, 40, b()))
  steps "a frame of corner " & $rad & " thicker": roundFrame(box0, rad, f(0.4, 9), ink)
  steps "a frame of corner " & $rad & " fading in": roundFrame(box0, rad, 1.3, withAlpha(ink, int(b())))
  steps "a shaded box of corner " & $rad & ", its foot": roundRectShaded(box0, rad, color(10, 10, 10), color(b(), 0, 0))
  steps "a shaded box of corner " & $rad & ", its top": roundRectShaded(box0, rad, color(0, b(), 0), color(200, 0, 0))
  steps "a gradient of corner " & $rad & ", its foot": gradientFill(box0, color(0, 0, 0), color(b(), b(), 0), rad)
  steps "a shadow of corner " & $rad & " fading in": softRoundRect(box0, rad, 9, color(0, 0, 0, b()))
  steps "a shadow of corner " & $rad & " wider": softRoundRect(box0, rad, f(1, 24), color(0, 0, 0, 120))
  steps "a photo of corner " & $rad & " in its corners": drawBitmap(box0, photo, rad + f(0, 12))
steps "a box's corners growing": roundRect(box0, f(0, 35), ink)
steps "a box moved by part of a pixel": disc(100 + f(0, 3), 80, 20, ink)
steps "a disc growing": disc(100, 80, f(1, 40), ink)
steps "a ring thicker": ring(100, 80, 30, f(0.5, 28), ink)
steps "an arc going round": arc(100, 80, 30, 0, f(0.05, 6.2), 5, ink)
steps "an arc thicker": arc(100, 80, 30, 0.4, 3, f(0.5, 20), ink)
steps "an arc's ends": arc(100, 80, 30, 0.4, 3, 9, ink, round = v mod 2 == 0)
steps "an arc fading in": arc(100, 80, 30, 0.4, 3, 9, withAlpha(ink, int(b())))
steps "a line turning": thickLine(60, 60, 60 + f(0, 80), 130, 3, ink)
steps "a line thicker": thickLine(60, 60, 140, 130, f(0.4, 12), ink)
steps "a polygon's point": polygon([(40.0, 40.0), (160.0, 50.0 + f(0, 30)), (90.0, 130.0)], ink)
steps "a sprite turning": drawBitmapTurned(photo, 100, 90, 70, 60, f(0, 6.2))
steps "a sprite fading in": drawBitmapTurned(photo, 100, 90, 70, 60, 0.7, int(b()))
steps "a sprite wider": drawBitmapTurned(photo, 100, 90, f(20, 90), 60, 0.7)
steps "a sprite taller": drawBitmapTurned(photo, 100, 90, 60, f(20, 90), 0.7)
steps "a sprite moved by part of a pixel": drawBitmapTurned(photo, 100 + f(0, 2), 90, 60, 60, 0.7)
steps "a part of a picture, further": drawBitmapPart(photo, rect(v mod 12, 0, 12, 12), 100, 90, 60, 60, 0.2)
steps "a part of a picture, lower": drawBitmapPart(photo, rect(0, v mod 12, 12, 12), 100, 90, 60, 60, 0.2)
steps "a part of a picture, turned over": drawBitmapPart(photo, rect(0, 0, 12, 12), 100, 90, 60, 60, 0.2, flipX = v mod 2 == 0,
                                                         flipY = v mod 3 == 0)
steps "a picture's place": drawBitmap(rect(40 + v, 40, 60, 60), photo)
steps "a picture's tint": drawBitmap(box0, logo, color(b(), 90, 90), 255)
steps "a picture's fading": drawBitmap(box0, logo, color(200, 90, 90), int(b()))
steps "a mask's corners":
  masked(box0, f(1, 35)): fill(box0, ink)
steps "a fade":
  faded(int(b())): fill(box0, ink)
steps "a checkerboard's color": checker(box0, color(b(), 0, 0))
steps "cells' color": textCells(20, 20, "0123 cells", color(b(), 0, 90), style(mono = true), 9)
steps "glass, blurred more":
  text(50, 60, "behind it", ink)
  backdropBlur(box0, 1 + v div 3, color(255, 255, 255, 90), 8)
steps "glass, its tint":
  text(50, 60, "behind it", ink)
  backdropBlur(box0, 8, color(b(), 255, 255, 90), 8)
steps "glass, its tint clearer":
  text(50, 60, "behind it", ink)
  backdropBlur(box0, 8, color(30, 90, 255, b()), 8)

# (what turns over: a shape, then its mirror image, each way and both. Their points' signs alone differ)
for (flipX, flipY) in [(true, false), (false, true), (true, true)]:
  let how = (if flipX: " left and right" else: "") & (if flipY: " up and down" else: "")
  template side(k: float): float = (if flipX and v mod 2 == 1: -k else: k)
  template down(k: float): float = (if flipY and v mod 2 == 1: -k else: k)
  steps "an arrow," & how:
    polygon([(100.0, 80.0), (100 + side(20), 80 + down(-15)), (100 + side(20), 80 + down(25))], ink)
  steps "an arrow round its middle," & how:
    polygon([(100.0, 80.0), (100 + side(20), 80 + down(-15)), (100 + side(-8), 80 + down(9)), (100 + side(20), 80 + down(25))], ink)
  steps "a clock's hand," & how: thickLine(100, 80, 100 + side(30), 80 + down(12), 3, ink)
  steps "a wedge," & how:
    let mid = arctan2(down(1.0), side(1.0))
    arc(100, 80, 30, mid - 0.4, mid + 0.4, 9, ink)
steps "an arc's side, as a pie menu's": arc(100, 80, 30, (v mod 4).float * PI / 2 - 0.5, (v mod 4).float * PI / 2 + 0.5, 4, ink)

echo "  ", shown, " steps drawn in part and whole"
for s in stale: echo "  FAILED ", s
doAssert stale.len == 0

# ---- the number itself --------------------------------------------------------------------------------------
privateAccess(Cmd)
var seen: HashSet[uint64]
var made = 0
template one(c: Cmd) =
  inc made
  let h = cmdHash(c)
  doAssert not seen.containsOrIncl(h), "two commands of one number: " & $c.kind
for kind in [ckFill, ckPath, ckVText, ckBitmap, ckBlur]:
  let base = Cmd(kind: kind, r: rect(10, 20, 30, 40), clip: rect(1, 2, 300, 200), color: 0x40123456'u32, size: 1.25, mag: 77)
  one base
  for bit in 0 .. 31:
    var c = base
    c.color = base.color xor (1'u32 shl bit)
    one c
    c = base
    c.mag = base.mag xor cast[int32](1'u32 shl bit)
    one c
    c = base
    c.size = cast[typeof(c.size)](cast[uint32](base.size) xor (1'u32 shl bit))
    one c
  for bit in 0 .. 15:
    var c = base
    c.flags = base.flags xor (1'u16 shl bit)
    one c
    for k in 0 .. 7:
      c = base
      case k
      of 0: c.r.x = c.r.x xor (1 shl bit)
      of 1: c.r.y = c.r.y xor (1 shl bit)
      of 2: c.r.w = c.r.w xor (1 shl bit)
      of 3: c.r.h = c.r.h xor (1 shl bit)
      of 4: c.clip.x = c.clip.x xor (1 shl bit)
      of 5: c.clip.y = c.clip.y xor (1 shl bit)
      of 6: c.clip.w = c.clip.w xor (1 shl bit)
      else: c.clip.h = c.clip.h xor (1 shl bit)
      one c
  var c = base
  c.bold = true
  one c
echo "  ", made, " commands a bit apart: ", seen.len, " numbers"
echo "test_cmdhash: every step shown"
