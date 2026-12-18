## 0.99.35: an answer of the system's asked off the frame and kept (`keptAsk`); many discs as one
## command, drawn as the discs one by one are (on the CPU and the GPU); a fill under a picture
## rounded by the shader too; a card made a picture once (`roundedOnce`); a title's text kept to
## its bar, the page under it then moved as it scrolls. (Retro Tasks' reminders looked at once a
## half minute: test_noalloc's phone search, nothing allocated.)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, atomics, strutils, times]
import retroui
import retroui/[offframe, feed]
from retroui/gfx import scrollMoveWhy, scrollMoves, scrollMovesAlways, flatMiss, masksByShader
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("0.99.35", W, H)

# ---- keptAsk: asked off the frame, the answer kept --------------------------------------------------

var asks: Atomic[int]
var answer = "a"
proc askIt(): string {.nimcall, gcsafe.} =
  discard asks.fetchAdd(1)
  sleep(30)                                   # (a call into Java: tens of ms on a slow phone)
  {.cast(gcsafe).}: answer
var kept: KeptAsk
var got = ""
let t0 = epochTime()
check not keptAsk(addr kept, 10_000, askIt, got), "asked the first time: nothing yet, the frame not held"
check epochTime() - t0 < 0.02, "...handed over at once"
check offFrameWait(2000) and keptAsk(addr kept, 10_000, askIt, got) and got == "a",
      "the answer kept, taken by the next frame (" & got & ")"
check not keptAsk(addr kept, 10_000, askIt, got) and asks.load == 1, "not asked again before its time"
answer = "b"
check not keptAsk(addr kept, 10_000, askIt, got, due = true), "due: asked again at once"
check offFrameWait(2000) and keptAsk(addr kept, 10_000, askIt, got) and got == "b" and asks.load == 2,
      "...its new answer taken (" & got & ")"
discard keptAsk(addr kept, 10_000, askIt, got, due = true)
check offFrameWait(2000) and not keptAsk(addr kept, 10_000, askIt, got), "the same answer again: nothing new"
var keys: KeptAsk
keys.append = true
var ks = ""
var keyAsks: Atomic[int]
proc askKeys(): string {.nimcall, gcsafe.} =
  discard keyAsks.fetchAdd(1)
  "play"                                      # (the same key pressed each time)
var taken = 0
for k in 0 ..< 4:
  if keptAsk(addr keys, 0, askKeys, ks): taken += ks.splitLines.len
  discard offFrameWait(2000)
if keptAsk(addr keys, 1_000_000, askKeys, ks): taken += ks.splitLines.len
check keyAsks.load >= 3 and taken == keyAsks.load,
      "append: the same answer each time, every one taken -- a key pressed again (" & $taken & " of " &
      $keyAsks.load & ")"

# ---- many discs, one command: the same pixels ---------------------------------------------------------

var pts: seq[(float, float)]
for i in 0 ..< 12:
  for j in 0 ..< 6: pts.add (12.0 + float(i) * 14.3, 10.0 + float(j) * 13.7)
let area = rect(0, 0, 190, 100)
let together = pictureOf(area, proc () = discs(pts, 5.2, color(200, 40, 90)))
let apart = pictureOf(area, proc () =
  for (x, y) in pts: disc(x, y, 5.2, color(200, 40, 90)))
var differ = 0
for i in 0 ..< together.px.len:
  if together.px[i] != apart.px[i]: inc differ
check differ == 0, "72 discs as one command: the pixels of the 72 drawn one by one (" & $differ & " differ)"
let mirrored = pictureOf(area, proc () =
  discs(pts, 5.2, withAlpha(color(20, 120, 200), 128)))
var some = 0
for p in mirrored.px:
  if (p shr 24) > 0: inc some
check some > 72 * 50, "...see-through too (" & $some & " pixels)"

# ---- a fill under a picture: rounded by the shader too ------------------------------------------------

let pic = newBitmap(40, 40, 0xFF2060C0'u32)
pic.opaque = true                                         # (a photo: a poster's 565, a frame's)
proc card(b: Bitmap): Bitmap =
  pictureOf(rect(0, 0, 100, 100), proc () =
    masked(rect(10, 10, 60, 60), 12):
      fill(rect(10, 10, 60, 60), color(200, 200, 200))   # (the picture's place while it comes)
      drawBitmap(rect(10, 10, 60, 30), b))                # (the card's photo at its top)
var m0 = masksByShader
let cut = card(pic)
check masksByShader == m0 + 1, "a fill under an opaque picture that covers its corners: rounded by the shader"
let seeThrough = newBitmap(40, 40, 0xFF2060C0'u32)        # (the same pixels, not known opaque)
seeThrough.opaque = false
m0 = masksByShader
let whole = card(seeThrough)
check masksByShader == m0, "...one not known opaque: its corners copied, as before"
var cardOff = 0
for i in 0 ..< cut.px.len:
  if cut.px[i] != whole.px[i]: inc cardOff
check cardOff == 0, "...the same pixels: the fill cut to the picture's edge is hidden under it (" &
      $cardOff & " differ)"
m0 = masksByShader
discard pictureOf(rect(0, 0, 100, 100), proc () =
  masked(rect(10, 10, 60, 60), 12):
    drawBitmap(rect(10, 10, 60, 60), pic)
    fill(rect(10, 10, 20, 20), color(200, 0, 0)))         # (a fill over the picture: not)
check masksByShader == m0, "...a fill over a picture: the corners copied and put back, as before"

# ---- roundedOnce: a card made a picture once ----------------------------------------------------------

var made = 0
var version = 1
view = proc () =
  roundedOnce(rect(20, 20, 120, 80), 10, "card", version):
    inc made
    label "A ticket"
run(5)
check made == 1, "a card drawn five frames: made once (" & $made & ")"
version = 2
run(2)
check made == 2, "its version changed: made again"

# ---- a title's text kept to its bar: the page under it moved as it scrolls -------------------------

scrollMovesAlways = true
var f: Feed
view = proc () =
  # (a bar of the app's own over the page, kept to its place by a clip: its title's line taller
  # than the bar and the gap under it -- a plain page reaches a little above its place)
  pushClip(rect(0, 0, W, 20))
  fill(rect(0, 0, W, 20), color(40, 60, 120))
  text(10, 2, "A title", color(255, 255, 255), style(size = 2.0))
  popClip()
  pushFrame(rect(0, 32, W, H - 32))
  for i in feed(300, f, rowH = 24):
    label "Row " & $i
  discard popFrame()
run(3)
for k in 0 ..< 3:
  scrollBy(f, 24)
  run(1)
let moves = scrollMoves
scrollBy(f, 24)
run(1)
check scrollMoves > moves, "a bar above clipped to its place: the page under it moved (" & scrollMoveWhy &
      (if flatMiss.what.len > 0: "; " & flatMiss.what & " at " & $flatMiss.box else: "") & ")"
scrollMovesAlways = false

# ---- the GPU: many discs as one command, as the discs one by one ----------------------------------------

var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
if gpuHere and not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
if not gpuHere:
  echo "  (the GPU's part skipped: no OpenGL here)"
else:
  var oneCommand = true
  view = proc () =
    fill(rect(0, 0, W, H), color(250, 250, 250))
    if oneCommand: discs(pts, 5.2, color(200, 40, 90))
    else:
      for (x, y) in pts: disc(x, y, 5.2, color(200, 40, 90))
  setGpuMode(gmGpu)
  run(3)
  if not drawnWithGpu():
    doAssert not directGpu, "asked for (RETRO_TEST_GPU_API), the GPU did not start: " & gpuDescription()
    echo "  (the GPU did not start here: its part skipped)"
  else:
    invalidate()
    run(2)
    let a = gpuSnapshot()
    oneCommand = false
    invalidate()
    run(2)
    let b = gpuSnapshot()
    var off = 0
    for i in 0 ..< min(a.len, b.len):
      let (p, q) = (a[i], b[i])
      for sh in [0'u32, 8, 16]:
        if abs(int((p shr sh) and 255) - int((q shr sh) and 255)) > 2:
          inc off
          break
    check a.len == b.len and off == 0, "the GPU: 72 discs as one command, the pixels of the 72 drawn " &
          "one by one (" & $off & " off by more than 2 levels; " & gpuDescription() & ")"
    # (a card's photo over its ground, rounded by the shader: the CPU's mask's pixels)
    view = proc () =
      fill(rect(0, 0, W, H), color(250, 250, 250))
      masked(rect(40, 40, 200, 160), 24):
        fill(rect(40, 40, 200, 160), color(30, 90, 200))
        drawBitmap(rect(40, 40, 200, 80), pic)
    invalidate()
    run(2)
    let g = gpuSnapshot()
    setGpuMode(gmCpu)
    invalidate()
    run(2)
    let c = pixels
    var cardGpuOff = 0
    for i in 0 ..< min(g.len, c.len):
      for sh in [0'u32, 8, 16]:
        if abs(int((g[i] shr sh) and 255) - int((c[i] shr sh) and 255)) > 3:
          inc cardGpuOff
          break
    check g.len == c.len and cardGpuOff <= 4, "the GPU: a card's photo over its ground, rounded by the " &
          "shader -- the CPU's pixels (" & $cardGpuOff & " off by more than 3 levels)"
  setGpuMode(gmCpu)

echo "v09935: ", passed, " checks passed"
