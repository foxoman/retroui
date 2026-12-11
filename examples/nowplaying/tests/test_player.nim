## The player's own parts, without a screen: the artwork cut round, its
## colour, the record's turning, which media session is shown and its buttons.
##   nim c -r tests/test_player.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
import std/[times, strutils, math]
import retroui
import retroui/mediasession
import ../media, ../player

# the artwork's colour: its vivid pixels; a gray picture has none of its own
block:
  let red = newBitmap(40, 40, 0xffd02020'u32)
  let c = accentOf(red)
  doAssert c.r > 200 and c.g < 90 and c.b < 90, $c
  doAssert accentOf(newBitmap(40, 40, 0xff808080'u32)) == DefaultAccent
  doAssert accentOf(nil) == DefaultAccent

# cut round: a disc with a clear outside and a solid middle, from the picture's middle square
block:
  let pic = newBitmap(300, 200, 0xff204080'u32)
  let r = cutRound(pic, 64)
  doAssert r.w == 64 and r.h == 64 and not r.opaque
  doAssert (r.px[0] shr 24) == 0                           # (a corner: clear)
  doAssert r.px[32 * 64 + 32] == 0xff204080'u32            # (the middle: the picture)
  doAssert (r.px[32 * 64 + 0] shr 24) in 1'u32 .. 255'u32  # (the edge: smooth)
  doAssert cutRound(nil, 64) == nil

# the record: it speeds up when the track plays, turns, and comes to rest when it stops
block:
  var p = Player(accent: DefaultAccent, fade: 1.0)
  var t = 100.0
  discard p.tick(true, t)
  for i in 0 ..< 60:
    t += 1 / 30
    doAssert p.tick(true, t)
  doAssert p.speed > 0.99 and p.arm > 0.99 and p.angle > 0
  var still = false
  for i in 0 ..< 90:
    t += 1 / 30
    still = not p.tick(false, t)
  doAssert still and p.speed < 0.001 and p.arm < 0.001
  # a new picture comes in, then the old one is let go
  p.prevArt = newBitmap(4, 4)
  p.fade = 0
  for i in 0 ..< 30:
    t += 1 / 30
    discard p.tick(false, t)
  doAssert p.fade >= 1 and p.prevArt == nil

# which session is shown, and which of its buttons
block:
  var a = MediaSession(id: "a", playing: false)
  var b = MediaSession(id: "b", playing: true)
  var c = MediaSession(id: "c", playing: true)
  doAssert choose([a, b, c], "") == 1            # (the first that plays)
  doAssert choose([a, b, c], "c") == 2           # (the one shown, while it plays)
  doAssert choose([a, b, c], "a") == 1           # (the one shown paused, another plays)
  b.playing = false
  c.playing = false
  doAssert choose([a, b, c], "c") == 2 and choose([a, b, c], "") == 0
  doAssert choose(newSeq[MediaSession](), "a") == -1
  doAssert ownButtons([("like", "Like"), ("n:0", "Previous"), ("n:1", "Pause")]) == @[("like", "Like")]
  doAssert ownButtons([("n:0", "Previous"), ("n:1", "Pause"), ("n:2", "Next"), ("n:3", "Thumbs up")]) ==
           @[("n:3", "Thumbs up")]
  doAssert ownButtons([("a", "A"), ("b", "B"), ("c", "C"), ("d", "D")]).len == 3
  var n = media.NowPlaying(has: true, playing: true, posMs: 1500, durMs: 200_000, at: epochTime() - 2, speed: 1)
  doAssert positionNow(n) >= 3400 and positionNow(n) < 4500
  n.playing = false
  doAssert positionNow(n) == 1500

# the made-up player: its buttons
block:
  demoOn = true
  let a = readNowPlaying()
  doAssert a.has and a.playing
  mediaCommand(a, "toggle")
  doAssert not readNowPlaying().playing
  mediaCommand(a, "next")
  doAssert readNowPlaying().title != a.title
  mediaCommand(a, "seek", 5000)
  doAssert abs(readNowPlaying().posMs - 5000) < 200
echo "ok"
