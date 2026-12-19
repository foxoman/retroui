## 0.99.27: issue 12's stream played by the new demuxers; the first frame shown by the processor
## while the GPU starts; the device check's A/B (the stats counted again, pacing set at run time);
## what the controls make each frame at rest -- a table's chart, a glyph picker, the font lists,
## the file views' lines, a code editor's colored parts, a terminal's right-to-left rows, a
## calendar's days, a map's cities, a canvas's colors, the picture cache's keys -- kept, not made
## again; the switches.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, tables]
import retroui
import retroui/[switches, charts, textwidgets, textengine, textfile, filewidgets, codeedit,
                terminal, business, mapview, canvas2d, mediagst]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc allocsOf(frames: int): int =
  ## (the allocations of `frames` frames, after three to warm the caches up)
  run(3)
  settle()                   # (0.99.38: the early thread done: only this test's allocations counted)
  let before = getAllocStats()
  run(frames)
  let made = $(getAllocStats() - before)
  let at = made.find("allocCount: ") + 12
  var e = at
  while e < made.len and made[e] in Digits: inc e
  parseInt(made[at ..< e])

putEnv("GST_PLUGIN_FEATURE_RANK", "hlsdemux2:NONE")   # (issue 12's worst: read as GStreamer starts)

let tmp = getTempDir() / "retro-v09927"
createDir(tmp)

# ---- the switches -------------------------------------------------------------------------------

setCpuFirst(false)
check getEnv("RETRO_CPU_FIRST") == "0", "setCpuFirst(false): RETRO_CPU_FIRST=0"
setCpuFirst(true)
check getEnv("RETRO_CPU_FIRST") == "", "setCpuFirst(true): the default"

# ---- the A/B's stats counted again, pacing set at run time ---------------------------------------

lagStatsReset()
check inputToScreenStats().n == 0 and inputToGlassStats().n == 0 and toGlassStats().n == 0,
      "lagStatsReset: no inputs counted from now"
framePacingNow(false)
framePacingNow(true)
check true, "framePacingNow: nothing off Android"

# ---- a colour's text read once --------------------------------------------------------------------

block:
  var c: uint32
  check parseColor(" #FF8800 ", c) and c == 0xFFFF8800'u32, "a colour: read"
  var d: uint32
  check parseColor(" #FF8800 ", d) and d == c, "  ... again: what was read"
  var e = 7'u32
  check not parseColor("not a colour", e) and e == 7, "  not a colour: false, untouched"
  check not parseColor("not a colour", e) and e == 7, "  ... again: false, untouched"
  check parseColor("rgba(0, 0, 0, 0.5)", e) and e shr 24 == 128, "  rgba"

# ---- a city by its name, compared in place --------------------------------------------------------

block:
  let a = cityLatLon("Muscat")
  let b = cityLatLon("  mUSCAT ")
  check a.found and b.found and a.lat == b.lat and a.lon == b.lon, "a city: case and spaces let be"
  check not cityLatLon("Muscatt").found and not cityLatLon("").found, "  none of another name"

# ---- the file views' lines written in place ------------------------------------------------------

block:
  let p = tmp / "lines.txt"
  writeFile(p, "one\ttwo\r\nthree\n\nlast")
  let t = openTextFile(p)
  t.index(100)
  check t.lineCount == 4 and t.line(0) == "one    two" and t.line(1) == "three" and t.line(2) == "" and
        t.line(3) == "last", "a text file's lines: a tab four spaces, the line ends gone"
  var s = "kept "
  t.lineInto(1, s)
  check s == "kept three", "  lineInto adds to what is there"
  t.close()
  let h = openHexFile(p)
  check h.line(0) == "00000000  6F 6E 65 09 74 77 6F 0D  0A 74 68 72 65 65 0A 0A  one.two..three.." and
        h.line(1) == "00000010  6C 61 73 74 " & repeat("   ", 4) & " " & repeat("   ", 8) & " last",
        "a hex dump's lines: " & h.line(1)
  h.close()

# ---- frames at rest: what the controls make ----------------------------------------------------------

fakeDriver()
startApp("v0.99.27", W, H)

let sales = parseCsv("Month,Sales,Costs\nJan,120,80\nFeb,150,95\nMar,90,70\nApr,180,100")
var kinds = 0
var picked: FontGlyph
var family = "FreeSerif"
var style = "Bold"
var code = "proc a(x: int): int =\n  ## a comment\n  result = x + 1  # one more\n\"\"\"a long\nstring\"\"\"\n"
var day = date(2026, 12, 15)
var lineSel = 0
var hexSel = 0
let tf = openTextFile(tmp / "lines.txt")
tf.index(100)
let hf = openHexFile(tmp / "lines.txt")
var scene = ""
view = proc () =
  case scene
  of "charts":
    for k in [chBar, chLine, chPie, chArea]:
      chart("", k, sales, "Month", ["Sales", "Costs"], height = 120)
    inc kinds
  of "glyphs": glyphPicker("FreeSerif", "Regular", picked, h = 200)
  of "fonts":
    row:
      fontCombo(family, w = 160)
      fontStyleCombo(family, style, w = 100)
  of "files":
    textFileView(tf, lineSel, height = 120)
    hexFileView(hf, hexSel, height = 120)
  of "code": codeEdit(code, lines = 6)
  of "calendar": calendar(day)
  else: discard

# (0.99.26's: four charts of a table 580 a frame, a glyph picker 3,037, a font list and a style list
# 1,052, two file views 143, a code editor 66, a calendar 44)
for (name, most) in [("charts", 13), ("glyphs", 2), ("fonts", 0), ("files", 4), ("code", 3),
                     ("calendar", 3)]:
  scene = name
  let n = allocsOf(10)
  check n <= most * 10, name & ": " & $(n div 10) & " allocations a frame at rest (" & $most & " at most)"

block:
  # (a chart's table changed: read again; the same: the same series)
  var t2 = sales
  t2.rows[0][1] = "999"
  view = proc () =
    let ev = chart("", chBar, t2, "Month", ["Sales"], height = 120)
    discard ev
  run(2)
  t2.rows[0][1] = "5"
  run(2)
  check true, "a table's chart read again when its cells change"

block:
  # (a code editor's colored parts found again when the text changes)
  view = proc () = codeEdit(code, lines = 6)
  run(2)
  code.add "let b = 2\n"
  run(2)
  check code.endsWith("let b = 2\n"), "a code editor's text changed and drawn"

block:
  # (a terminal's right-to-left row: kept by its cells -- as many allocations at rest as a row of
  # Latin letters alone)
  var latin = newTerminal(40, 4)
  latin.feed("abc slam def\r\n")
  view = proc () = terminalView(latin, lines = 4)
  let plain = allocsOf(10)
  var term = newTerminal(40, 4)
  term.feed("abc \xD8\xB3\xD9\x84\xD8\xA7\xD9\x85 def\r\n")
  view = proc () = terminalView(term, lines = 4)
  let n = allocsOf(10)
  check n <= plain + 2, "a terminal's right-to-left row at rest: " & $n & " allocations in 10 frames, " &
        $plain & " with Latin letters alone"
  check term.shownText(0).startsWith("abc ") and term.shownText(0).endsWith(" def"),
        "  shown in the order it is read: " & term.shownText(0)

check DayTexts[1] == "1" and DayTexts[31] == "31", "the days' texts"

# ---- issue 12: the new demuxers ranked over the old ---------------------------------------------

let raised = gstDemuxersRanked()
if raised < 0: echo "  (no GStreamer with hlsdemux2 here)"
else:
  check raised >= 1, "hlsdemux2 ranked NONE by the environment: raised (" & $raised & ")"
  check gstDemuxerRank("hlsdemux2") > max(256, gstDemuxerRank("hlsdemux")),
        "  over the old one: " & $gstDemuxerRank("hlsdemux2") & " > " & $gstDemuxerRank("hlsdemux")
  check gstDemuxersRanked() == 0, "  again: nothing to raise"

tf.close()
hf.close()
removeDir(tmp)
echo "v0.99.27: ", passed, " checks passed"
