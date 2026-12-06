## A view only scrolled, its pixels moved on the CPU (0.99.3) where 0.99.2 drew it all again: a
## clip that moves with what is in it (a card's own clip), rounded cards that cross the view's
## edge, pictures in rounded masks (`masked`), a view over a hole cut for a view under the app's
## drawing -- each the same pixels as drawing it all again. Over a gradient that stays where it is
## while the content moves, nothing can be moved: drawn, the same pixels.

import retroui
import retroui/feed
from retroui/gfx import scrollMoves, scrollMovesAlways
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Scroll", W, H)
scrollMovesAlways = true

type Ground = enum gPlain, gHole, gGradient
var news: Feed
var ground = gPlain
var withClip, withRound, withMask = false
let pic = newBitmap(40, 40)
for i in 0 ..< pic.px.len: pic.px[i] = 0xFF000000'u32 or ((uint32(i) * 2654435761'u32) shr 8)
changed(pic)

view = proc () =
  case ground
  of gPlain: discard
  of gHole: hole(rect(0, 0, W, H))
  of gGradient: gradientFill(rect(0, 0, W, H), color(30, 60, 120), color(200, 220, 250))
  for i in feed(300, news):
    let r = place(available(), 56)
    if withRound: roundRect(r, 12, color(240, 240, 250))
    if withMask:
      masked(rect(r.x + 8, r.y + 8, 40, 40), 20):
        drawBitmap(rect(r.x + 8, r.y + 8, 40, 40), pic)
    if withClip:
      # (a card's own clip: the end of a long line cut off at its edge -- it moves with the card)
      pushClip(rect(r.x + 56, r.y + 6, 160, 20))
      drawLabel(r.x + 56, r.y + 8, "A line far longer than its card, cut at the card's edge " & $i,
                color(20, 20, 20))
      popClip()
    else:
      drawLabel(r.x + 56, r.y + 8, "Post " & $i, color(20, 20, 20))

proc fullAgain(): seq[uint32] =
  invalidate()
  run(1)
  pixels

proc scrolled(what: string; expectMoves = true) =
  run(3)
  let before = scrollMoves
  var bad = 0
  for d in [8, 8, 16, -8, 24, -16, 8]:
    scrollBy(news, d)
    run(1)
    if pixels != fullAgain(): inc bad
  check bad == 0, what & ": the same pixels as drawing it all again (" & $bad & " differ)"
  if expectMoves:
    check scrollMoves - before >= 4, what & ": its pixels moved (" & $(scrollMoves - before) & " times)"

withClip = true
scrolled("a clip moving with the content")
withClip = false
withRound = true
scrolled("rounded cards crossing the view's edge")
withMask = true
scrolled("pictures in rounded masks")
ground = gHole
scrolled("over a hole for a view under the app's drawing")
ground = gGradient
scrolled("over a gradient that stays", expectMoves = false)
echo "test_scrollground: ", passed, " checks passed"
