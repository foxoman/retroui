## A view only scrolled (0.97): its pixels moved on the CPU's framebuffer and only the strip it
## uncovered drawn -- the same pixels as drawing it all again, down and back up, by small steps
## and big ones, in a feed and in a panel with a scroll bar and pictures; not moved when what is
## in it changed as it scrolled.

import retroui
import retroui/[feed, motion]
from retroui/gfx import scrollMoves, scrollMovesAlways
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Scroll", W, H)
scrollMovesAlways = true     # (else only where moving costs less than drawing: not so in a test)

var news: Feed
var changing = false
var tick = 0
let pic = newBitmap(40, 30)
for i in 0 ..< pic.px.len: pic.px[i] = 0xFF000000'u32 or ((uint32(i) * 2654435761'u32) shr 8)
changed(pic)
view = proc () =
  for i in feed(400, news):
    row:
      label "Post " & $i, bold = true
      if i mod 3 == 0: drawBitmap(place(40, 30), pic)
    paragraph("The sea was calm this morning and the boats went out early " & $(i mod 7) &
              (if changing: " " & $tick else: ""))
    if i mod 4 == 1: discard button("Like")

proc fullAgain(): seq[uint32] =
  ## (the same frame drawn all again: what moving the pixels must equal)
  invalidate()
  run(1)
  pixels

run(4)
var bad = 0
var steps = 0
# (by even steps: a focused button's dotted ring is on every other pixel of the screen -- moved by
# an odd number of rows, it is drawn, not moved)
for d in [8, 8, 16, 40, -8, -32, 4, 7, 120, -64, 6]:
  scrollBy(news, d)
  run(1)
  let moved = pixels
  if moved != fullAgain(): inc bad
  inc steps
check scrollMoves >= 5, "scrolled by small steps: its pixels moved (" & $scrollMoves & " times), not drawn again"
check bad == 0, "...the same pixels as drawing all of it again (" & $(steps - bad) & " of " & $steps & ")"
let before = scrollMoves
changing = true
for d in [6, 6, 6]:
  inc tick
  scrollBy(news, d)
  run(1)
  check pixels == fullAgain(), "what is in it changed as it scrolled: drawn, the same pixels"
check scrollMoves == before, "...its pixels not moved then"
echo "scrollmove: ", passed, " checks passed"
