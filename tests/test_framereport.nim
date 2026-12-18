## The frame report (0.99.7): frames counted by their own work -- the wait for input left out --,
## apart while a finger is down, while a page glides and at rest, by page (`profPage`), the slowest
## kept with their spans and counters; and the device's facts the About box gives (`deviceFacts`).

import std/[strutils, os]
import retroui
import retroui/frameprof
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
var slow = false
view = proc () =
  beginPanel(200, key = "list")
  for i in 0 ..< 60: label "Row " & $i
  endPanel()
  if slow:
    profiled("the app's slow part"):
      sleep(30)
    slow = false
startApp("Report", W, H)
startFrameReport(slowestKept = 3)
profPage = "Channels"
run(5)
down(100, 100)
run()
for i in 0 ..< 6:
  move(100, 100 - 8 * i)
  run()
up(100, 52)
run(3)
profPage = "Player"
invalidate()
run()                       # (0.99.35: its first frame, its show, counted apart)
slow = true
invalidate()
run(2)
let rep = frameReport()
check rep.len == 2 and rep[0].page == "Channels" and rep[1].page == "Player", "two pages, in the order seen"
let ch = rep[0]
check ch.counts[fdRest].frames >= 3, "at rest counted (" & $ch.counts[fdRest].frames & ")"
check ch.counts[fdFinger].frames >= 6, "a finger down counted apart (" & $ch.counts[fdFinger].frames & ")"
check ch.slowest.len <= 3, "the slowest kept: 3 at most"
check ch.shows == 1 and rep[1].shows == 1, "each page's first frame counted apart, its show (0.99.35)"
let pl = rep[1]
var over16 = 0
var most = 0.0
for st in FrameDoing:
  over16 += pl.counts[st].over16
  most = max(most, pl.counts[st].maxMs)
check over16 >= 1 and pl.slowest.len >= 1 and pl.slowest[0].ms >= 25,
      "a slow frame counted past 16 ms and kept the slowest (" & $pl.slowest[0].ms & " ms)"
var named = false
for sp in pl.slowest[0].spans:
  if sp.name == "the app's slow part": named = true
check named, "...with its spans"
check most < 200, "a frame's time its own work, not the wait before it"
let text = frameReportText()
check "page Channels" in text and "finger down:" in text and "the app's slow part" in text,
      "as text to send:\n" & text
# (0.99.9: the app's own notes at its top; its own lines in the device's facts and Copy Info)
frameReportNotes = proc (): string = "player: 3 streams opened, 1 stalled"
check frameReportText().startsWith("player: 3 streams opened, 1 stalled\n"), "the app's notes at its top"
frameReportNotes = nil
moreDeviceFacts = proc (): seq[(string, string)] = @[("Player", "ExoPlayer 1.11.1")]
check ("Player", "ExoPlayer 1.11.1") in deviceFacts() and ("Stream", "HLS") in deviceFacts([("Stream", "HLS")]) and
      "Player: ExoPlayer 1.11.1" in aboutInfo("Report"), "the app's own lines in the device's facts, Copy Info's too"
moreDeviceFacts = nil
stopFrameReport()
let facts = deviceFacts()
var keys: seq[string]
for (k, v) in facts: keys.add k
check "System" in keys and "Drawing" in keys and "Screen" in keys and "GPU order" in keys,
      "the device's facts: " & $facts
check "Drawing" in aboutInfo("Report"), "...in Copy Info too"
echo "framereport: ", passed, " checks passed"
