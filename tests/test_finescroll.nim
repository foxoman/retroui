## A view between two units (0.99.59, found with Qaws at density 3.5: a page went by four of the screen's
## pixels at a time): what is drawn between `beginFine` and `endFine` is the same picture so many pixels
## further on -- text in both scripts, rounded cards, shadows, shapes, photos, rounded and turned ones, a blur,
## clips in clips, a view in a view --, cut at the view's edge, what is round it untouched; right to left
## too; its pixels moved where only it scrolled, the same as drawn whole. A panel follows a finger pixel for
## pixel, flies on and comes to rest between two units; a head that stays (`staysPut`) stays. The
## processor's frame, then the GPU's where there is OpenGL.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math]
import retroui
from retroui/gfx import scrollMoves, scrollMovesAlways, scrollMoveWhy
import retroui/uirelays/[eglload, screen]
import harness

const S = 3                    # (the screen's pixels in a unit)
var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let photo = newBitmap(48, 48)
for y in 0 ..< 48:
  for x in 0 ..< 48: photo.px[y * 48 + x] = 0xFF000000'u32 or uint32(x * 5) shl 16 or uint32(y * 5) shl 8 or 0x40
changed(photo)

let view0 = rect(20, 14, 170, 120)      # (units)
var
  fineX, fineY = 0
  went = false
  tied, blur, inner = false
  plain = 0                              # (1: whole units further on, and no view between two)

proc content(ox, oy: int) =
  ## (more than the view shows, every way)
  fill(rect(0, 0, 400, 400), color(248, 244, 236))
  for i in 0 .. 9:
    let y = oy + i * 26
    let c = rect(ox + 4, y, 190, 22)
    roundRect(c, 6, color(255, 255, 255))
    roundFrame(c, 6, 1, color(180, 190, 210))
    text(ox + 10, y + 4, "Row " & $i & " of it: fine", color(20, 30, 60))
    text(ox + 96, y + 4, "سطر رقم", color(140, 30, 30), style(bold = i mod 2 == 0))
    if i mod 3 == 0: drawBitmap(rect(ox + 150, y + 2, 17, 17), photo)
    if i mod 3 == 1:
      masked(rect(ox + 150, y + 2, 18, 18), 9): drawBitmap(rect(ox + 150, y + 2, 18, 18), photo)
    if i mod 3 == 2:
      drawBitmapTurned(photo, float(ox + 159), float(y + 11), 16, 16, 0.4)
    softShadow(rect(ox + 60, y + 4, 24, 10), 4, 4)
    fill(rect(ox + 60, y + 4, 24, 10), color(uint8(40 + i * 20), 120, 200))
    pushClip(rect(ox + 60, y + 5, 20, 7))
    text(ox + 58, y + 2, "clipped", color(255, 255, 255))
    popClip()
    thickLine(float(ox + 4), float(y + 23), float(ox + 170), float(y + 25), 1.3, color(200, 60, 40))
    disc(float(ox + 176), float(y + 11), 4.5, color(30, 140, 90))
    polygon([(float(ox + 182), float(y + 4)), (float(ox + 190), float(y + 10)), (float(ox + 181), float(y + 18))],
            color(90, 60, 160, 180))
    line(ox + 2, y + 1, ox + 2, y + 20, color(0, 0, 0))
  if blur: backdropBlur(rect(ox + 20, oy + 40, 60, 40), 8, color(255, 255, 255, 90), 8)
  if tied: hole(rect(ox + 30, oy + 30, 40, 40))

view = proc () =
  gradientFill(rect(0, 0, 220, 170), color(40, 70, 120), color(180, 210, 240))
  text(4, 0, "What is round it", color(255, 255, 255))
  pushClip(view0)
  let on = plain == 0 and beginFine(fineX, fineY)
  went = on
  let (ox, oy) = (view0.x - 7 + (if plain != 0: fineX div S else: 0), view0.y - 31 + (if plain != 0: fineY div S else: 0))
  content(ox, oy)
  if inner:
    # (a view of its own in it, on its own way)
    pushClip(rect(ox + 30, oy + 60, 80, 40))
    let two = if plain == 0: beginFine(0, S - 1) else: false
    fill(rect(ox + 30, oy + 50, 90, 60), color(255, 250, 200))
    for k in 0 .. 5: text(ox + 34, oy + 52 + k * 12, "inner " & $k, color(90, 40, 0))
    if two: endFine()
    popClip()
  if on: went = endFine()
  popClip()
  text(4, 146, "... and under it", color(20, 20, 20))

proc drawn(): seq[uint32] =
  invalidate()
  run(1)
  if drawnWithGpu(): gpuSnapshot() else: pixels

proc at(p: seq[uint32]; x, y: int): uint32 = p[y * W + x] and 0xFFFFFF'u32

proc near(a, b: uint32; by: int): bool =
  for sh in [16, 8, 0]:
    if abs(int((a shr sh) and 255) - int((b shr sh) and 255)) > by: return false
  true

proc moved(base, now: seq[uint32]; dx, dy: int; by = 0): tuple[off, round: int] =
  ## (how many pixels in the view are not `base`'s so far on, and round it not `base`'s)
  let v = rect((if ui.rtl: ui.w - view0.x - view0.w else: view0.x) * S, view0.y * S, view0.w * S, view0.h * S)
  let dx = if ui.rtl: -dx else: dx         # (across the screen from the other side)
  for y in 0 ..< H:
    for x in 0 ..< W:
      if v.contains(point(x, y)):
        if v.contains(point(x - dx, y - dy)) and not near(now.at(x, y), base.at(x - dx, y - dy), by): inc result.off
      elif not near(now.at(x, y), base.at(x, y), by): inc result.round

proc wholeRound(name: string; by = 0) =
  # (at rest; a whole unit further on, laid out so: what each step between is held to, from both sides)
  for sideways in [false, true]:
    let way = if sideways: "across" else: "down"
    (plain, fineX, fineY) = (0, 0, 0)
    let rest = drawn()
    check not went, name & ": nothing to end at rest"
    (plain, fineX, fineY) = (1, (if sideways: S else: 0), (if sideways: 0 else: S))
    let next = drawn()
    let far = moved(rest, next, fineX, fineY, by)
    check far == (0, 0), name & ": (a unit " & way & ", laid out: " & $far & ")"
    plain = 0
    for d in 1 ..< S:
      (fineX, fineY) = if sideways: (d, 0) else: (0, d)
      let now = drawn()
      check went, name & ": it goes"
      let a = moved(rest, now, fineX, fineY, by)
      let b = moved(next, now, (if sideways: d - S else: 0), (if sideways: 0 else: d - S), by)
      check a == (0, 0) and b == (0, 0), name & ": " & $d & " of " & $S & " pixels " & way & ", the same picture there: " & $a & " " & $b
      # (and the other way)
      (fineX, fineY) = (-fineX, -fineY)
      let back = drawn()
      let c = moved(rest, back, fineX, fineY, by)
      check c == (0, 0), name & ": and back " & $c
  (plain, fineX, fineY) = (0, 0, 0)

fakeDriver()
startApp("Fine", W, H, zoom = S)
run(2)
wholeRound("the processor")
ui.rtl = true
wholeRound("right to left")
ui.rtl = false

blur = true
let still = drawn()
(fineX, fineY) = (0, 2)
let blurred = moved(still, drawn(), 0, 2, by = 3)
check went and blurred.round == 0 and blurred.off < 200, "a blur goes with it: " & $blurred
blur = false

tied = true
let holed = drawn()
check not went, "a hole over the system's own view: by whole units"
fineY = 0
check moved(holed, drawn(), 0, 0) == (0, 0), "... the same as at rest"
tied = false

inner = true
(fineX, fineY) = (0, 1)
let both = drawn()
(fineX, fineY) = (0, 0)
let own = drawn()
check moved(own, both, 0, 1).off == 0, "a view in it goes with it, on its own way: " & $moved(own, both, 0, 1)
inner = false

# ---- a panel under a finger -----------------------------------------------------------------------------------
var head = Rect()
var withHead = false
setTouchScreen(true)
view = proc () =
  panel:
    for i in 0 ..< 60:
      let r = place(available(), 18)
      roundRect(r, 4, color(uint8(60 + i * 3), 130, 200))
      text(r.x + 4, r.y + 2, "Row " & $i, color(255, 255, 255))
    if withHead:
      staysPut:
        head = rect(clipRect().x + 4, clipRect().y + 3, 60, 14)
        fill(head, color(200, 30, 30))
scrollMovesAlways = true
setTouchPrediction(false)
run(3)

proc place0(): int =
  ## (where the first edge under the head is, the screen's pixels: how far the rows went)
  let x = W div 2
  let ground = px(x, 60)
  for y in 60 ..< H:
    if px(x, y) != ground: return y
  -1

proc whole(): seq[uint32] =
  let was = pixels
  invalidate()
  run(1)
  result = pixels
  pixels = was

down(300, 400)
run(1)
for k in 1 .. 12:
  ticks += 10
  move(300, 400 - k * 3)
  run(1)
ticks += 400                    # (slow from here on: no guess ahead of the finger)
run(1)
var last = place0()
var steps: seq[int]
let moves = scrollMoves
for k in 1 .. 20:
  # (a pixel of the screen at a time)
  ticks += 70
  move(300, 364 - k)
  run(1)
  ticks += 70                   # (at rest a moment: what it was shown ahead of the finger taken back)
  run(1)
  let now = place0()
  steps.add last - now
  last = now
var ones = 0
for s in steps:
  if s == 1: inc ones
check ones >= 17, "the rows follow a finger pixel for pixel: " & $steps
check scrollMoves > moves, "... their pixels moved, not drawn again (" & scrollMoveWhy & ")"
let part = pixels
check whole() == part, "... the same as drawn whole"
withHead = true
run(1)
check px(head.x * S + 20, head.y * S + 5) == 0xC81E1E'u32 and px(head.x * S + 20, head.y * S - 1) != 0xC81E1E'u32, "a head that stays put stays"
# (let go in a flick: it flies on by steps of every size, and rests)
for k in 1 .. 6:
  ticks += 8
  move(300, 344 - k * 11)
  run(1)
up(300, 278)
run(1)
proc frame() =
  ## (one, the time as it is)
  discard beginFrame()
  view()
  endFrame()
var sizes: seq[int]
for k in 0 ..< 60:
  last = place0()
  atomicStoreN(addr ticks, ticks + 16, ATOMIC_RELAXED)
  frame()
  frame()
  let d = (last - place0() + 200 * 60) mod (18 * S)
  if d notin sizes: sizes.add d
  let was = pixels
  invalidate()
  frame()
  doAssert pixels == was, "a frame of its flight not as drawn whole: " & $k
check true, "each frame of its flight as drawn whole"
var odd = 0
for d in sizes:
  if d mod S != 0: inc odd
check odd >= 2, "it flies on by the screen's own pixels: " & $sizes

fineScroll = false
let units = whole()
ticks += 16
run(2)
check whole().len == units.len, "off: whole units"
fineScroll = true

# ---- the GPU's frame ---------------------------------------------------------------------------------------------
view = proc () =
  gradientFill(rect(0, 0, 220, 170), color(40, 70, 120), color(180, 210, 240))
  pushClip(view0)
  let on = plain == 0 and beginFine(fineX, fineY)
  went = on
  content(view0.x - 7 + (if plain != 0: fineX div S else: 0), view0.y - 31 + (if plain != 0: fineY div S else: 0))
  if on: went = endFine()
  popClip()
run(2)
let cpuRest = drawn()
(fineX, fineY) = (0, 2)
let cpuTwo = drawn()
(fineX, fineY) = (0, 0)
putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu:
  if not egl.openOffscreen(W, H):
    echo "test_finescroll ok (no OpenGL here: ", passed, " checks)"
    quit 0
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
setGpuMode(gmGpu)
invalidate()
run(3)
check drawnWithGpu(), "the GPU draws: " & gpuDescription()

proc unlike(a, b: seq[uint32]; by: int): int =
  for i in 0 ..< a.len:
    if not near(a[i], b[i], by): inc result
let rest0 = unlike(cpuRest, drawn(), 6)
(fineX, fineY) = (0, 2)
let two = unlike(cpuTwo, drawn(), 6)
check two <= rest0 + rest0 div 4 + 60, "between two units as near the processor's as at rest: " & $two & ", " & $rest0 & " pixels of " & $(W * H)
wholeRound("the GPU", by = 6)
echo "test_finescroll ok (", passed, " checks)"
