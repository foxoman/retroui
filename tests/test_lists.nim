## Long lists read as they come (retroui/lists, 0.99.1): lines across the pieces of an answer,
## an M3U playlist's channels, an XMLTV guide's programmes -- split anywhere, from a string and
## from httpRequest(onChunk) against a local server.

import std/[os, osproc, strutils, exitprocs]
import retroui/[lists, http, mapfile, jobs]

var passed {.threadvar.}: int
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc main() =
  # ---- lines ---------------------------------------------------------------------------------------

  let text = "one\r\ntwo\n\nthree\r\nfour"
  for cut in 0 .. text.len:
    var got: seq[string]
    let r = lineChunks(proc (l: string): bool = got.add l; true)
    doAssert r.feed(text[0 ..< cut]) and r.feed(text[cut .. ^1])
    r.finish()
    doAssert got == @["one", "two", "", "three", "four"], $cut & ": " & $got
  check true, "lines: the same however the text is cut, CRLF or LF, the last without its line end"
  var n = 0
  let stopper = lineChunks(proc (l: string): bool = inc n; n < 2)
  check not stopper.feed("a\nb\nc\nd\n") and n == 2 and not stopper.feed("e\n"), "false from onLine: it stops"

  # ---- M3U -----------------------------------------------------------------------------------------

  let m3u = """#EXTM3U x-tvg-url="http://guide.example/epg.xml"
  #EXTINF:-1 tvg-id="news.one" tvg-name="News One" tvg-logo="http://logo.example/n1.png" group-title="News, World",News One HD
  http://tv.example/live/news1.m3u8
  #EXTINF:-1 tvg-id="film" group-title="Films",Films "24"
  #EXTVLCOPT:http-user-agent=Box
  http://tv.example/live/film.ts
  #EXTINF:3600,A Recording
  #EXTGRP:Recorded
  rec/one.mp4
  http://bare.example/stream
  """
  var es: seq[M3uEntry]
  for e in m3uEntries(m3u): es.add e
  check es.len == 4, "M3U: four entries"
  check es[0].name == "News One HD" and es[0].id == "news.one" and es[0].group == "News, World" and
        es[0].logo == "http://logo.example/n1.png" and es[0].url == "http://tv.example/live/news1.m3u8" and
        es[0].duration == -1, "M3U: its name, id, group (a comma in quotes), logo, address"
  check es[1].name == "Films \"24\"" and es[1].url.endsWith("film.ts"), "M3U: #EXTVLCOPT passed over"
  check es[2].duration == 3600 and es[2].group == "Recorded" and es[2].url == "rec/one.mp4", "M3U: #EXTGRP, a length"
  check es[3].name == "http://bare.example/stream", "M3U: an address alone"
  for cut in [1, 17, 60, 130, 200, m3u.len - 3]:
    var got: seq[M3uEntry]
    let r = m3uChunks(proc (e: M3uEntry): bool = got.add e; true)
    discard r.feed(m3u[0 ..< cut])
    discard r.feed(m3u[cut .. ^1])
    r.finish()
    doAssert got == es, $cut
  check true, "M3U as it comes: the same entries however it is cut"

  # ---- XMLTV ---------------------------------------------------------------------------------------

  let guide = """<?xml version="1.0" encoding="UTF-8"?>
  <!DOCTYPE tv SYSTEM "xmltv.dtd">
  <tv generator-info-name="test">
    <channel id="news.one"><display-name lang="en">News One</display-name><icon src="http://logo.example/n1.png"/></channel>
    <channel id="film"><display-name>Films &amp; More</display-name></channel>
    <programme start="20261205200000 +0400" stop="20261205210000 +0400" channel="news.one">
      <title lang="en">Evening News</title>
      <sub-title>Part &#49;</sub-title>
      <desc lang="en">The day&apos;s news &lt;live&gt;</desc>
      <category lang="en">News</category>
      <episode-num system="onscreen">S1E5</episode-num>
      <icon src="http://img.example/p.jpg" />
    </programme>
    <programme start="20261205210000" stop="20261205223000" channel="film">
      <title><![CDATA[A Film <uncut>]]></title>
    </programme>
    <programme start="20261231233000 -0130" channel="film"><title>Late</title></programme>
  </tv>
  """
  var ps: seq[XmltvProgramme]
  for p in xmltvProgrammes(guide): ps.add p
  var cs: seq[XmltvChannel]
  for c in xmltvChannels(guide): cs.add c
  check ps.len == 3 and cs.len == 2, "XMLTV: three programmes, two channels"
  # (2026-12-05 20:00 at +04:00 is 16:00 UTC)
  check ps[0].start == 1796486400 and ps[0].stop == ps[0].start + 3600, "XMLTV: a time with its zone, in UTC"
  check ps[0].title == "Evening News" and ps[0].subTitle == "Part 1" and ps[0].desc == "The day's news <live>" and
        ps[0].category == "News" and ps[0].episode == "S1E5" and ps[0].icon == "http://img.example/p.jpg" and
        ps[0].channel == "news.one", "XMLTV: its title, sub-title, description (entities read), category, episode, icon"
  check ps[1].title == "A Film <uncut>" and ps[1].start == 1796504400, "XMLTV: CDATA, a time without a zone (UTC)"
  check ps[2].stop == 0 and ps[2].start == xmltvTime("20270101010000 +0000"), "XMLTV: no stop; a zone behind UTC"
  check cs[0].id == "news.one" and cs[0].name == "News One" and cs[0].icon.endsWith("n1.png") and
        cs[1].name == "Films & More", "XMLTV: a channel's id, name, icon"
  for cut in countup(1, guide.len - 1, 7):
    var got: seq[XmltvProgramme]
    var chans = 0
    let r = xmltvChunks(proc (p: XmltvProgramme): bool = got.add p; true,
                        proc (c: XmltvChannel): bool = inc chans; true)
    doAssert r.feed(guide[0 ..< cut]) and r.feed(guide[cut .. ^1])
    doAssert got == ps and chans == 2, $cut
  check true, "XMLTV as it comes: the same programmes however it is cut"
  var first = 0
  let only = xmltvChunks(proc (p: XmltvProgramme): bool = inc first; false)
  check not only.feed(guide) and first == 1, "false from onProgramme: it stops"

  # ---- from a file and from the network ---------------------------------------------------------------

  let dir = getTempDir() / "retro-lists-test"
  createDir(dir)
  var big = "#EXTM3U\n"
  for i in 0 ..< 20000:
    big.add "#EXTINF:-1 tvg-id=\"c" & $i & "\" group-title=\"G" & $(i mod 7) & "\",Channel " & $i & "\n"
    big.add "http://tv.example/" & $i & ".ts\n"
  writeFile(dir / "big.m3u", big)
  var m = mapFile(dir / "big.m3u")
  var count = 0
  for e in m3uEntries(m.bytes):
    if count == 12345: doAssert e.name == "Channel 12345" and e.group == "G4"
    inc count
  m.close()
  check count == 20000, "a mapped playlist of 20 000 channels"

  let python = if findExe("python3").len > 0: "python3" else: "python"
  let server = startProcess(python, args = ["-m", "http.server", "8771", "--bind", "127.0.0.1", "--directory", dir],
                            options = {poUsePath, poStdErrToStdOut})
  addExitProc(proc () = server.terminate())
  var net = 0
  var tries = 0
  while tries < 50:
    let r = m3uChunks(proc (e: M3uEntry): bool = inc net; true)
    let a = httpRequest("GET", "http://127.0.0.1:8771/big.m3u", onChunk = r.chunks)
    r.finish()
    if a.status == 200: break
    net = 0
    inc tries
    sleep(100)
  check net == 20000, "httpRequest(onChunk = m3uChunks(...).chunks): 20 000 channels as they came"
  removeDir(dir)

  # (0.99.9: a long list's order, groups and words made on a worker, taken in one move)
  block:
    let names = @["BBC Arabic", "al Jazeera", "Zee TV", "BBC One", "Oman TV", "beIN Sports 1"]
    let groups = @["News", "News", "Movies", "News", "Local", "Sports"]
    let texts = @["", "Qatar", "India", "", "Muscat", ""]
    let ix = indexList(names, groups, texts)
    check ix.order == @[1'i32, 0, 3, 2, 4, 5], "by group as they came, then by name, case aside (" & $ix.order & ")"
    check ix.groups.len == 4 and ix.groups[0] == ("News", 0'i32, 3'i32) and ix.groups[3].name == "Sports",
          "each group's run"
    check ix.findIn("bbc") == @[0'i32, 3] and ix.findIn("bbc ar") == @[0'i32] and ix.findIn("musc") == @[4'i32],
          "found by the words' beginnings, its own and its more words"
    check ix.findIn("").len == 6 and ix.findIn("nothing").len == 0, "all for nothing asked; none for no match"
    var many, kinds: seq[string]
    for i in 0 ..< 86_000:
      many.add "Channel " & $(86_000 - i)
      kinds.add ["News", "Movies", "Sports", "Kids"][i mod 4]
    let j = indexListAsync(many, kinds, @[])
    var waited = 0
    while not j.done and waited < 60_000:
      sleep(20)
      waited += 20
    let big = j.take
    check big.order.len == 86_000 and big.groups.len == 4 and big.findIn("channel 4200").len >= 1,
          "86 000 records put in order on a worker, taken whole"
    check j.value.order.len == 0, "...moved, not copied"
  echo "lists: ", passed, " checks passed"

main()
