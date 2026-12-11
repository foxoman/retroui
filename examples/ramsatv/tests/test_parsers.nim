## Ramsa TV's readers, checked without a screen or a network:
##   nim c -r --threads:on --path:<retroui>/src tests/test_parsers.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
## Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).
import std/[unittest, strutils, tables, sets, times, json]
import ../tvdata

suite "M3U":
  let list = parseM3u("""#EXTM3U
#EXTINF:-1 tvg-id="news.one" tvg-logo="http://x/l.png" group-title="News",News One, HD
#EXTVLCOPT:http-user-agent=Player/1.0
#EXTVLCOPT:http-referrer=http://site/
http://host/news/index.m3u8
#EXTINF:-1 catchup="shift" catchup-source="http://host/{utc}",Kept
#EXTGRP:Films
http://host/kept.m3u8

http://host/alone.ts
""")
  test "channels, their names, groups and logos":
    check list.len == 3
    check list[0].name == "News One, HD"
    check list[0].group == "News"
    check list[0].logo == "http://x/l.png"
    check list[0].tvg == "news.one"
    check list[0].url == "http://host/news/index.m3u8"
    check list[1].group == "Films"
  test "what a server wants sent, and catch-up, in the one packed field":
    check list[0].ua == "Player/1.0"
    check list[0].rf == "http://site/"
    check list[0].cu == "" and list[0].cus == ""
    check list[1].cu == "shift"
    check list[1].cus == "http://host/{utc}"
    check not list[2].hasMore
  test "an address alone is a channel":
    check list[2].url == "http://host/alone.ts"
    check list[2].name.len > 0

suite "a channel":
  test "its group is a number, the name kept once":
    var a, b: Chan
    a.group = "Sport"
    b.group = "Sport"
    check a.g == b.g and a.g != 0
    check a.group == "Sport"
    check Chan().group == ""
    check groupId("") == 0
  test "the packed fields, set in any order":
    var c: Chan
    c.rf = "r"
    c.src = "s1"
    check c.rf == "r" and c.src == "s1" and c.ua == "" and c.cu == ""
    c.rf = ""
    c.src = ""
    check not c.hasMore
  test "JSON and back":
    var c = chan(name = "N", logo = "L", url = "U", id = "7", ext = "mkv", tvg = "t", kind = ckMovie)
    c.group = "G"
    c.ua = "agent"
    c.src = "p1"
    let d = channelOf(toJson(c))
    check d.name == "N" and d.group == "G" and d.ua == "agent" and d.src == "p1" and d.kind == ckMovie

suite "the kept list":
  test "written and read back the same":
    var a = chan(name = "One\tTab", logo = "http://l", url = "http://u", kind = ckLive, tvg = "one")
    a.group = "News"
    var b = chan(name = "Film", id = "55", ext = "mkv", kind = ckMovie, added = 2500, rating = 74)
    b.group = "Drama"
    b.ua = "UA"
    b.cus = "http://c/{utc}"
    let text = toLines([a, b])
    let back = fromLines(text)
    check back.len == 2
    check back[0].name == "One Tab" and back[0].group == "News" and back[0].tvg == "one" and back[0].added == 0
    check back[1].id == "55" and back[1].kind == ckMovie and back[1].added == 2500 and back[1].rating == 74
    check fromLines(toLines([chan(name = "R", id = "1", kind = ckMovie, rating = 81)]))[0].rating == 81      # (a rating, no day)
    check back[1].ua == "UA" and back[1].cus == "http://c/{utc}" and back[1].rf == ""
    check toLines(back) == text
  test "a list kept by 2.7 and before (no day, Windows line ends, a short line)":
    let back = fromLines("A\tl\tG\tu\t\t\t0\ttv\tua\trf\tshift\tsrc\r\nbad\tline\r\nB\t\t\t\t9\tmp4\t1")
    check back.len == 2
    check back[0].ua == "ua" and back[0].rf == "rf" and back[0].cu == "shift" and back[0].cus == "src"
    check back[1].name == "B" and back[1].kind == ckMovie and back[1].group == ""

suite "a long JSON list, read as it goes by":
  test "numbers, texts, lists, what is missing":
    var got: seq[seq[string]]
    let ok = eachObject("""[{"name":"A","stream_id":12,"rating":6.5,"tags":["x","y"],"more":{"name":"no"},"gone":null},
                             5, {"stream_id":"13","name":"B م"}]""", ["name", "stream_id", "rating", "tags", "gone"],
      proc (v: openArray[string]) {.gcsafe.} = {.cast(gcsafe).}: got.add @v)
    check ok
    check got == @[@["A", "12", "6.5", "x, y", ""], @["B \xD9\x85", "13", "", "", ""]]
  test "the shapes servers send a list in":
    proc ids(body: string): (bool, seq[string]) =
      var got: seq[string]
      let ok = eachObject(body, ["stream_id"], proc (v: openArray[string]) {.gcsafe.} =
        {.cast(gcsafe).}:
          if v[0].len > 0: got.add v[0])
      (ok, got)
    check ids("""[{"stream_id":1},{"stream_id":2}]""") == (true, @["1", "2"])
    check ids("""{"7":{"stream_id":1,"x":[1,2]},"9":{"stream_id":"2"}}""") == (true, @["1", "2"])    # its members
    check ids("""{"total":2,"data":[{"stream_id":1},{"stream_id":2}]}""") == (true, @["1", "2"])        # holding the array
    check ids("\xEF\xBB\xBF\n<br />Warning: x\n[{\"stream_id\":5}]") == (true, @["5"])             # a mark, a warning before it
    check ids("""{"user_info":{"auth":0}}""") == (true, newSeq[string]())                             # an answer, no channel in it
  test "not a list":
    var n = 0
    check not eachObject("Access denied", ["a"], proc (v: openArray[string]) {.gcsafe.} = {.cast(gcsafe).}: inc n)
    check not eachObject("", ["a"], proc (v: openArray[string]) {.gcsafe.} = {.cast(gcsafe).}: inc n)
    check n == 0
  test "a list cut short keeps what came":
    var n = 0
    discard eachObject("""[{"a":"1"},{"a":"2"},{"a":"3""", ["a"], proc (v: openArray[string]) {.gcsafe.} = {.cast(gcsafe).}: inc n)
    check n >= 2

suite "the guide":
  test "programmes of the channels asked for, around now":
    let now = int64(1_800_000_000)
    proc stamp(t: int64): string = t.fromUnix.utc.format("yyyyMMddHHmmss") & " +0000"
    let xml = "<tv>" &
      "<programme start=\"" & stamp(now - 600) & "\" stop=\"" & stamp(now + 1200) & "\" channel=\"one\"><title>News &amp; Weather</title><desc>Today</desc></programme>" &
      "<programme start=\"" & stamp(now + 1200) & "\" stop=\"" & stamp(now + 3000) & "\" channel=\"one\"><title>Film</title></programme>" &
      "<programme start=\"" & stamp(now) & "\" stop=\"" & stamp(now + 60) & "\" channel=\"other\"><title>No</title></programme>" &
      "<programme start=\"" & stamp(now - 90000) & "\" stop=\"" & stamp(now - 80000) & "\" channel=\"one\"><title>Old</title></programme></tv>"
    let g = parseGuide(xml, ["one"].toHashSet, now)
    check "other" notin g
    check g["one"].len == 2
    check g["one"][0].title == "News & Weather"
    check g["one"][0].start == now - 600 and g["one"][0].stop == now + 1200

suite "search":
  test "a name a letter away":
    check fuzzyWord("The Avengers (2012)", "avengrs")
    check fuzzyWord("Game of Thrones", "throns")
    check fuzzyWord("The Lighthouse Keeper", "lighthuose")       # (two letters swapped: a long word allows two)
    check not fuzzyWord("The Avengers", "batman")
    check not fuzzyWord("Up", "cup")                             # (short words must be typed right)

suite "addresses":
  test "an account's channel, film and episode":
    let s = Source(kind: skXtream, url: "http://srv:8080", user: "u", pass: "p")
    check playUrl(s, chan(id = "5", kind = ckLive)) == "http://srv:8080/live/u/p/5.m3u8"
    check playUrl(s, chan(id = "5", kind = ckLive), ts = true) == "http://srv:8080/live/u/p/5.ts"
    check playUrl(s, chan(id = "9", ext = "mkv", kind = ckMovie)) == "http://srv:8080/movie/u/p/9.mkv"
    check playUrl(s, chan(url = "http://own/x.m3u8", id = "5")) == "http://own/x.m3u8"
  test "the day a title was added":
    check dayOf(0) == 0
    check dayOf(1577836800 + 86400 * 10 + 5) == 10

suite "a channel's words in one text (1.4)":
  test "read and set as fields":
    var c = chan(name = "Dune: Part Two (2024)", logo = "http://x/p.jpg", id = "77", kind = ckMovie)
    check c.name == "Dune: Part Two (2024)"
    check c.logo == "http://x/p.jpg"
    check c.url == ""
    check c.id == "77"
    check not c.hasUrl and c.hasId and c.hasLogo and not c.hasMore
    c.url = "http://x/77.mkv"
    c.ua = "VLC"
    check c.url == "http://x/77.mkv" and c.ua == "VLC" and c.rf == "" and c.name == "Dune: Part Two (2024)"
    check c.hasMore
    c.ua = ""
    check not c.hasMore and c.url == "http://x/77.mkv"
    c.name = "Other"
    check c.name == "Other" and c.id == "77"
  test "looked at without a copy":
    let a = chan(name = "The Lighthouse Keeper (2021)", id = "5")
    let b = chan(name = "the lighthouse keeper (2021)", id = "5")
    check a.nameHas("lighthouse") and a.nameHas("(2021)") and not a.nameHas("harbor")
    check a.nameStarts("the lighthouse keeper") and not a.nameStarts("the light")
    check cmpNames(a, b) == 0 and cmpNames(chan(name = "Alpha"), chan(name = "beta")) < 0
    check sameChan(a, a) and not sameChan(a, b)
  test "a kept list comes back the same":
    var c = chan(name = "News 1", logo = "http://x/l.png", url = "http://x/1.m3u8", tvg = "news1", g = groupId("News"))
    c.ua = "Agent"
    c.cus = "http://x/{utc}"
    var d = chan(name = "Film", id = "9", ext = "mp4", kind = ckMovie, added = 2500, rating = 81)
    let back = fromLines(toLines(@[c, d]))
    check back.len == 2
    check back[0].text == c.text and back[0].group == "News"
    check back[1].text == d.text and back[1].added == 2500 and back[1].rating == 81 and back[1].kind == ckMovie
  test "a number looked at without a copy":
    let a = chan(name = "Show", id = "900", kind = ckSeries)
    check a.idIs("900") and not a.idIs("90") and not a.idIs("") and not chan(name = "x").idIs("900")

