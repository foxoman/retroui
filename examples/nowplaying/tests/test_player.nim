## The player's own parts, without a screen: the artwork cut round, its
## colour, the record's turning, which media session is shown and its buttons.
##   nim c -r tests/test_player.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
import std/[times, math]
import retroui
import retroui/mediasession
import ../media, ../player, ../online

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

# the card's pictures: the middle square, and the cover going over into its blur
block:
  let pic = newBitmap(300, 200, 0xff204080'u32)
  let sq = squareOf(pic, 64)
  doAssert sq.w == 64 and sq.h == 64 and sq.opaque and sq.px[0] == 0xff204080'u32
  let top = newBitmap(64, 64, 0xffff0000'u32)          # (a red cover)
  let soft = newBitmap(4, 4, 0xff0000ff'u32)           # (its "blur", blue: to tell them apart)
  let p = posterOf(top, soft, 64, 96)
  doAssert p.w == 64 and p.h == 96 and p.opaque
  doAssert p.px[10 * 64 + 30] == 0xffff0000'u32        # (the top: the cover)
  doAssert p.px[90 * 64 + 30] == 0xff0000ff'u32        # (the bottom: the blur)
  let mid = p.px[48 * 64 + 30]                         # (between: both)
  doAssert ((mid shr 16) and 255) in 20'u32 .. 235'u32 and (mid and 255) in 20'u32 .. 235'u32
  doAssert posterOf(nil, soft, 64, 96) == nil and posterOf(top, soft, 64, 64) == nil
  let rc = roundedOf(top)                              # (the cover: its corners clear)
  doAssert rc.w == 64 and not rc.opaque and (rc.px[0] shr 24) == 0
  doAssert rc.px[32 * 64 + 32] == 0xffff0000'u32 and rc.px[2 * 64 + 32] == 0xffff0000'u32
  doAssert roundedOf(nil) == nil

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
  doAssert choose([a, b, c], "c", "a") == 0 and choose([a, b, c], "c", "gone") == 2   # (the user's choice)
  doAssert ownButtons([("like", "Like"), ("n:0", "Previous"), ("n:1", "Pause")]) == @[("like", "Like")]
  doAssert ownButtons([("n:0", "Previous"), ("n:1", "Pause"), ("n:2", "Next"), ("n:3", "Thumbs up")]) ==
           @[("n:3", "Thumbs up")]
  doAssert ownButtons([("a", "A"), ("b", "B"), ("c", "C"), ("d", "D")]).len == 3
  var n = media.NowPlaying(has: true, playing: true, posMs: 1500, durMs: 200_000, at: epochTime() - 2, speed: 1)
  doAssert positionNow(n) >= 3400 and positionNow(n) < 4500
  n.playing = false
  doAssert positionNow(n) == 1500

# the web's answers read: a title tidied, lyrics with their times, an artist's songs
block:
  doAssert tidy("Levitating (Official Video) [4K] | Dua Lipa") == "Levitating"
  doAssert whoAndWhat("STARNEWS", "Ariana Grande - bye (Slowed)") == ("Ariana Grande", "bye")
  doAssert whoAndWhat("Dua Lipa - Topic", "Levitating") == ("Dua Lipa", "Levitating")
  let lines = parseLrc("[ar:Someone]\n[00:12.50] First\n[01:02.00][00:30.00] Again\n\nno time\n[00:20,25]")
  doAssert lines.len == 4 and lines[0] == LyricLine(ms: 12_500, text: "First")
  doAssert lines[1] == LyricLine(ms: 20_250, text: "") and lines[2].ms == 30_000 and lines[3].ms == 62_000
  let body = """[{"trackName":"A","duration":100.0,"syncedLyrics":"[00:01.00] far"},
                 {"trackName":"A","duration":203.4,"syncedLyrics":"[00:05.00] one\n[00:09.00] two","plainLyrics":"one\ntwo"},
                 {"trackName":"A","duration":203.0,"plainLyrics":"plain"}]"""
  let l = lyricsFrom(body, 203_000)
  doAssert l.found and l.timed and l.lines.len == 2 and l.lines[1].text == "two"
  doAssert lineAt(l, 0) == -1 and lineAt(l, 5000) == 0 and lineAt(l, 60_000) == 1
  let p = lyricsFrom("""[{"duration":50,"plainLyrics":"x\ny"}]""", 50_000)
  doAssert p.found and not p.timed and p.lines.len == 2 and lineAt(p, 1000) == -1
  doAssert not lyricsFrom("[]", 1000).found and not lyricsFrom("not json", 1000).found
  let a = artistFrom("""{"resultCount":3,"results":[
    {"kind":"song","artistName":"Dua Lipa","primaryGenreName":"Pop","trackName":"One Kiss","collectionName":"One Kiss - Single","releaseDate":"2018-04-06T07:00:00Z","artworkUrl100":"https://x/a.jpg"},
    {"kind":"song","artistName":"Dua Lipa","trackName":"One Kiss (Remix)","collectionName":"R","releaseDate":"2018"},
    {"kind":"music-video","trackName":"Skipped"},
    {"kind":"song","artistName":"Dua Lipa","trackName":"New Rules","collectionName":"Dua Lipa (Deluxe)","releaseDate":"2017-06-02T07:00:00Z"}]}""")
  doAssert a.found and a.name == "Dua Lipa" and a.genre == "Pop" and a.songs.len == 2
  doAssert a.songs[0].year == "2018" and a.songs[1].title == "New Rules"
  doAssert not artistFrom("{}").found
  let found = """{"results":[
    {"kind":"song","artistName":"Someone Else","trackName":"New Rules","artworkUrl100":"https://x/no/100x100bb.jpg"},
    {"kind":"song","artistName":"Dua Lipa","trackName":"New Rules (Live)","artworkUrl100":"https://x/yes/100x100bb.jpg"}]}"""
  doAssert coverFrom(found, "Dua Lipa", "New Rules [Official Video]") == "https://x/yes/1000x1000bb.jpg"
  doAssert coverFrom(found, "Dua Lipa", "Levitating") == "" and coverFrom("{}", "a", "b") == ""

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
