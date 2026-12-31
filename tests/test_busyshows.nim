## The busy box ("Working...") and what it may not touch (0.99.59, from Daftar): an emoji whose picture is unpacked in
## the middle of a drawing pass -- work that ticks -- shows no box there, so a picture made with `pictureOnGpu`, a
## frame and `pictureOf` keep all they draw; when the box shows (`setBusyBoxShows`), the events read whichever way;
## the box in each look. And the app's own emoji (`setEmojiPainter`), the system's behind them (`systemEmoji`); a
## picture with clear pixels drawn bigger: no dark line round it. RETRO_TEST_GPU_API=vulkan: Vulkan's, off the
## screen; else OpenGL ES 3 where EGL is.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/[busy]
import retroui/uirelays/[eglload, screen, input]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- an emoji's painter that takes its time ----------------------------------------------------------

var
  slow = 0                     # (how long the next picture takes, ms)
  asked = 0
  stillThen = true             # (whether it was asked where nothing may show)

proc square(size: int; c: uint32): EmojiPixels =
  EmojiPixels(w: size, h: size, px: (block:
    var s = newSeq[uint32](size * size)
    for v in s.mitems: v = c
    s))

proc painter(cluster: string; size: int): EmojiPixels {.nimcall.} =
  ## (a green square, a red one for the heart; none for the cat -- the system's)
  inc asked
  stillThen = stillThen and busyIsStill()
  for k in 0 ..< 4:
    ticks += slow div 4
    busyTick()                 # (what unpacking a PNG does)
  if cluster == "\u{1F431}": return
  square(size, if cluster == "\u2764\uFE0F": 0xFFE01020'u32 else: 0xFF10C040'u32)

proc green(v: uint32): bool = ((v shr 8) and 255) > 150 and ((v shr 16) and 255) < 80
proc red(v: uint32): bool = ((v shr 16) and 255) > 180 and ((v shr 8) and 255) < 80

proc shot(): seq[uint32] =
  ## The window as it shows.
  if drawnWithGpu(): gpuSnapshot() else: pixels
proc count(s: seq[uint32]; what: proc (v: uint32): bool): int =
  for v in s: result += ord(what(v))

var
  words = "one \u{1F600} two"
  page = 0
  kept: Bitmap
  work: proc ()
  typed = ""
view = proc () =
  case page
  of 0:
    fill(rect(0, 0, W, H), color(255, 255, 255))
    text(40, 60, words, color(0, 0, 0), style(size = 3))
    fill(rect(300, 300, 100, 60), color(30, 60, 200))
  of 1:
    fill(rect(0, 0, W, H), color(255, 255, 255))
    if kept != nil: drawBitmap(rect(0, 0, W, H), kept)
  else:
    edit typed, w = 200
    if work != nil:
      let w = work
      work = nil
      w()

fakeDriver()
startApp("Busy box", W, H)
setEmojiPainter(painter)
check colorEmoji(), "emoji in color"

proc onThePage(what: string) =
  ## (0.99.58: the box came up over half a frame; the letters and the blue box of it were lost)
  page = 0
  invalidate()
  run()
  let before = shot().count(green)
  check before > 200, what & ": the app's own emoji (" & $before & " pixels)"
  # (another size: its picture made in the middle of the frame, which takes 400 ms)
  setEmojiPainter(painter)
  slow = 400
  invalidate()
  run()
  slow = 0
  let s = shot()
  check s.count(green) == before, what & ": made in the middle of a frame, the same frame"
  check (s[320 * W + 350] and 0xFFFFFF) == 0x1E3CC8, what & ": ... with what was drawn before and after it"

  setEmojiPainter(painter)
  slow = 400
  ui.now = ticks                          # (the frame that goes on)
  let p = pictureOf(rect(0, 0, W, H), proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    text(40, 60, words, color(0, 0, 0), style(size = 3)))
  slow = 0
  check p.px.count(green) == before, what & ": `pictureOf` as whole"

onThePage("the processor")
check stillThen, "no picture of one asked for where the box could show"

# ---- the emoji ---------------------------------------------------------------------------------------

asked = 0
words = "\u2764\uFE0F"
invalidate()
run()
check shot().count(red) > 200 and asked > 0, "another emoji: asked of the painter"
let was = asked
run(3)
check asked == was, "... once"
let own = systemEmoji("\u{1F600}", 32)
check own.w == 0 or own.px[own.w * (own.h div 2) + own.w div 2] != 0xFF10C040'u32,
      "the system's behind it (" & $own.w & " x " & $own.h & " here)"
words = "\u{1F431}"
invalidate()
run()
check shot().count(green) == 0, "one the painter has none of: the system's, or the font's"
words = "one \u{1F600} two"
setEmojiPainter(nil)
invalidate()
run()
check shot().count(green) == 0, "no painter: the system's own set again"
setEmojiPainter(painter)
invalidate()
run()
check shot().count(green) > 200, "... and the app's, nothing else to clear"

# ---- when the box shows ------------------------------------------------------------------------------

page = 2
var before: seq[uint32]
var seen: seq[uint32]
proc longWork(named: bool) =
  if named: beginBusy("Opening the book")
  for k in 0 ..< 12:
    ticks += 60
    busyTick()
  seen = pixels
  if named: endBusy()
proc boxed(how: BusyBoxShows; named: bool): bool =
  setBusyBoxShows(how)
  invalidate()
  run(2)
  before = pixels
  typed = ""
  click(rect(10, 10, 100, 20))
  run(2)
  before = pixels
  key(KeyNone)
  work = proc () = longWork(named)
  typeText("k")
  run(1)
  result = seen[(H div 2) * W + W div 2 - 60 ..< (H div 2) * W + W div 2 + 60] !=
           before[(H div 2) * W + W div 2 - 60 ..< (H div 2) * W + W div 2 + 60]
  run(3)

check busyBoxShows == bbAlways, "as it was: in any long frame"
check boxed(bbAlways, false), "a long frame: the box"
check not boxed(bbNamed, false), "only for named work: none in a frame that takes long"
check boxed(bbNamed, true), "... and there in work the app names"
check not boxed(bbNever, true), "never: not even there"
setBusyBoxShows(bbNever)
typed = ""
invalidate()
run(2)
queue.add Event(kind: MouseMoveEvent, x: 5, y: 400)
work = proc () =
  typeText("late")
  longWork(true)
  check queue.len == 0, "no box: the events read all the same"
run(4)
check typed.len > 0, "... and what was typed is there after it: " & typed
setBusyBoxShows(bbAlways)

# ---- in each look ------------------------------------------------------------------------------------

for look in [lookClassic, lookGlass, lookGloss, lookHarmony, lookLumen]:
  setLook(look)
  run(3)
  let on = pixels
  work = proc () =
    beginBusy("Opening the book", cancel = true)
    for k in 0 ..< 12:
      ticks += 60
      if k > 6: busyFraction = 0.4
      busyTick()
    seen = pixels
    endBusy(cancel = true)
  invalidate()
  run(1)
  # (the box: from the first pixel that changed to the last)
  var x0, y0 = high(int)
  var x1, y1 = -1
  for y in 60 ..< H:
    for x in 0 ..< W:
      if seen[y * W + x] != on[y * W + x]:
        (x0, y0, x1, y1) = (min(x0, x), min(y0, y), max(x1, x), max(y1, y))
  check x1 > x0 and abs((x0 + x1) - (W - 1)) <= 2, $look & ": in the middle, " & $(x1 - x0 + 1) & " x " & $(y1 - y0 + 1)
  let round = seen[y0 * W + x0] == on[y0 * W + x0]
  check round == (look != lookClassic), $look & ": its corners " & (if round: "round" else: "square, as 3.1's")
  if getEnv("SHOTS").len > 0:
    let pic = newBitmap(W, H)
    for i in 0 ..< W * H: pic.px[i] = seen[i] or 0xFF000000'u32
    writeFile(getEnv("SHOTS") / $look & ".png", encodePng(pic))
  run(2)
setLook(lookClassic)

# ---- with the GPU ------------------------------------------------------------------------------------

var egl: Egl
if not directGpu:
  if not egl.openOffscreen(W, H):
    echo "test_busyshows ok (no OpenGL here: ", passed, " checks)"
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
putEnv("RETRO_GPU", "1")
page = 0
setGpuMode(gmGpu)
invalidate()
run()
run()
check drawnWithGpu(), "the GPU draws: " & gpuDescription()
onThePage("the GPU")

let whole = shot().count(green)
setEmojiPainter(painter)
slow = 400
ui.now = ticks
kept = pictureOnGpu(proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  text(40, 60, words, color(0, 0, 0), style(size = 3))
  fill(rect(300, 300, 100, 60), color(30, 60, 200)))
slow = 0
check kept != nil, "a picture on the GPU, an emoji of it unpacked meanwhile"
page = 1
invalidate()
run()
let s = shot()
check s.count(green) == whole and (s[320 * W + 350] and 0xFFFFFF) == 0x1E3CC8, "... with all that was drawn into it"
check stillThen, "no picture of one asked for where the box could show"

# ---- clear pixels --------------------------------------------------------------------------------------

# (a red disc on nothing -- 0x00000000 --, drawn eight times as big over white: read between its pixels the GPU
# mixed the black of the clear ones in)
let disc = newBitmap(24, 24)
proc paint(d: Bitmap; c: uint32) =
  for y in 0 ..< 24:
    for x in 0 ..< 24:
      let (dx, dy) = (x - 12, y - 12)
      d.px[y * 24 + x] = if dx * dx + dy * dy < 80: c else: 0'u32
  changed(d)
paint(disc, 0xFFFF2020'u32)
let big = newBitmap(300, 300)                # (one of a texture of its own, past a page's size)
for y in 0 ..< 300:
  for x in 0 ..< 300: big.px[y * 300 + x] = if x in 100 ..< 200 and y in 100 ..< 200: 0xFFFF2020'u32 else: 0'u32
changed(big)
var what = 0
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  case what
  of 0: drawBitmapPart(disc, rect(0, 0, 24, 24), 200, 200, 192, 192)
  of 1: drawBitmapPart(big, rect(90, 90, 120, 120), 240, 240, 400, 400)
  of 2: drawBitmapMesh(disc, 1, 1, [(100.0, 100.0), (300.0, 100.0), (100.0, 300.0), (300.0, 300.0)])
  else: drawBitmapPart(disc, rect(0, 0, 24, 24), 200, 200, 192, 192, smooth = false)
proc darkest(): int =
  ## (the least red of any pixel: 255 where only red and white are mixed)
  result = 255
  for v in shot(): result = min(result, int((v shr 16) and 255))
for (k, name) in [(3, "its nearest pixels"), (0, "a small one, a part drawn bigger"), (1, "one of its own texture"),
                  (2, "over a mesh")]:
  what = k
  invalidate()
  run()
  check darkest() >= 252, name & ": no dark line (" & $darkest() & ")"
# (changed after: its clear pixels take the new color)
what = 0
paint(disc, 0xFFFFE020'u32)
invalidate()
run()
check darkest() >= 252, "changed: none either (" & $darkest() & ")"
what = 1
for y in 120 ..< 140:
  for x in 200 ..< 206: big.px[y * 300 + x] = 0xFFFF2020'u32
changed(big, rect(200, 120, 6, 20))
invalidate()
run()
check darkest() >= 252, "some of it changed: none either (" & $darkest() & ")"
var clear = true
for y in 0 ..< 24:
  for x in 0 ..< 24:
    let (dx, dy) = (x - 12, y - 12)
    if dx * dx + dy * dy >= 80 and disc.px[y * 24 + x] != 0: clear = false
check clear, "the app's own pixels as they were"
echo "test_busyshows ok (", passed, " checks)"
