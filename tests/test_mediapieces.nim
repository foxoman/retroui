## The media pieces of 0.99.4 (retroui/shelves, retroui/picture): a banner of titles swiped one
## at a time and going on by itself, the keys along it; a title's card and its keys; what is
## coming, then that it is taking long, and Try Again; a picture by its file, decoded on the
## workers at its size (`pictureBitmap`, `pictureAt`), a shelf's poster by its `src`.

import std/[os, strutils]
import retroui
import retroui/[shelves, picture, imaging]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Media pieces", W, H)
setUiScale(100)

var hh = HeroHit(hit: -1, action: -1)
var lastHit = -1
var mode = 0
var ready = false
var waited = wsReady
var cardKey = -1
var cardKeyWas = -1
var bmp: Bitmap
let file = getTempDir() / "retro-mediapieces.png"
writeFile(file, encodePng(newBitmap(64, 40, 0xFF2266CC'u32)))
var shown = false
var retried = false
view = proc () =
  case mode
  of 0:
    hh = heroBanner(5, proc (i: int): HeroItem =
      HeroItem(title: "Title " & $i, subtitle: "2024", action: "Play"), "home", height = 240, everyMs = 3000)
    if hh.hit >= 0: lastHit = hh.hit
  of 1:
    pushFrame(rect(10, 10, 300, 0))           # (a phone's bottom sheet's width)
    cardKey = titleCard(TitleCard(title: "A film", meta: "2024 · 2 h", plot: "What it is about. " .repeat(30),
                                  actions: @["Play", "My List"]))
    discard popFrame()
    if cardKey >= 0: cardKeyWas = cardKey
  of 2:
    waited = waitFor("list", ready, timeoutMs = 1000, what = "The list")
    if waited == wsRetry: retried = true
  else:
    bmp = pictureBitmap(file, 32, 20)
    shown = pictureAt(rect(10, 300, 64, 40), file)
    discard posterShelf("Shelf", 3, proc (i: int): ShelfItem = ShelfItem(title: "P" & $i, src: file), "srcshelf")

run(3)
check hh.shown == 0 and hh.hit == -1, "a banner: the first title"
# (a finger swipes it right to left, quickly: the next title, not two)
ui.touch = true
down(500, 120)
run(1)
for x in countdown(480, 300, 30):
  move(x, 120)
  run(1)
up(300, 120)
run(40)
check hh.shown == 1, "swiped: the next title, one at a time (" & $hh.shown & ")"
ui.touch = false
# (left alone: the next by itself)
for i in 0 .. 250:
  run(1)
  if hh.shown == 2: break
check hh.shown == 2, "left alone, the next by itself (" & $hh.shown & ")"
run(30)                            # (at rest)
click(rect(40, 40, 10, 10))
run(2)
check lastHit == hh.shown, "a tap: its title (" & $lastHit & ")"
key(KeyRight)
run(30)
check hh.shown == 3, "the right key: on to the next (" & $hh.shown & ")"

mode = 1
run(3)
var playAt = -1
for y in countup(0, H - 1, 4):
  click(rect(20, y, 1, 1), dx = 0, dy = 0)
  run(1)
  if cardKey == 0 or cardKeyWas == 0:
    playAt = y
    break
check playAt > 10 + 300 * 9 div 16, "a title's card: its picture, words, then Play under them (" & $playAt & ")"

mode = 2
ready = false
run(2)
check waited == wsWaiting, "not here yet: the pale lines of what is coming"
for i in 0 .. 100:
  run(1)
  if waited == wsLong: break
check waited == wsLong, "past its time: it is taking long"
for y in countup(0, 200, 4):
  click(rect(20, y, 1, 1), dx = 0, dy = 0)
  run(1)
  if retried: break
check retried, "Try Again: waited for again"
ready = true
run(2)
check waited == wsReady, "here: nothing drawn"

mode = 3
for i in 0 .. 300:
  run(1)
  if bmp != nil and shown: break
check bmp != nil and bmp.w == 32 and bmp.h == 20 and shown,
      "a picture by its file: decoded at its size on the workers, drawn where asked"
proc near(a, b: uint32): bool =
  ## (within the rounding of a photo kept in two bytes a pixel)
  for sh in [0'u32, 8, 16]:
    if abs(int((a shr sh) and 255) - int((b shr sh) and 255)) > 8: return false
  true
run(1)   # (the frame it was first drawn in is put on the screen by a thread, done by the next one's: 0.99.8)
check near(px(40, 320), 0x2266CC'u32), "... its pixels: " & $px(40, 320)
removeFile(file)
echo "mediapieces: ", passed, " checks passed"
