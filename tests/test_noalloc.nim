## A frame that only draws allocates nothing (0.97): after a few frames to warm the caches up, a
## window of controls, a dashboard of cells, a feed scrolling a few pixels every frame, a spinner
## turning and a game's sprites moving each make no allocation at all -- counted by Nim's own
## allocator (-d:nimAllocStats) over 30 frames each. 0.99.5: so do a grid of 100,000 rows
## scrolled (its text made with `cell(row, col, into)`), paragraphs wrapped to a new width every
## frame, a phone's settings page in Gloss (its rows' titles made anew), text in another size
## every frame and 500 springs in a loop.

import std/strutils
import retroui
import retroui/[feed, game, motion]
import harness

when not defined(nimAllocStats):
  {.error: "build with -d:nimAllocStats".}

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("No allocations", W, H)

const Names = ["Settings", "Network", "Display", "Sound", "Battery", "Storage"]
const Values = ["On", "Off", "42 %", "Wi-Fi", "Automatic", "12.4 GB"]
var news: Feed
var scene = 0
var tick = 0
var sprites: seq[Sprite]
let ball = newBitmap(16, 16, 0xFF3070E0'u32)
for i in 0 ..< 200: sprites.add Sprite(x: float(i * 3 mod W), y: float(i * 7 mod H), w: 16, h: 16)
var cols = @[Column(title: "Time", width: 80), Column(title: "Message", width: 300)]
var sel, tab = 0
var on = false
var buf: string
var paras: seq[string]
for i in 0 ..< 12:
  var p = "Paragraph " & $i & ". "
  while p.len < 400: p.add "The quick brown fox jumps over the lazy dog while the slow green turtle "
  paras.add p

template numbered(what: string; i: int): string =
  buf.setLen(0)
  buf.add what
  buf.addInt i
  buf

proc logCell(row, col: int; into: var string) =
  if col == 0: (into.add "12:"; into.addInt row mod 60)
  else: (into.add "Request "; into.addInt row; into.add " served")

view = proc () =
  inc tick
  case scene
  of 0:
    for i in 0 ..< 18:
      row:
        label Names[i mod Names.len]
        label Values[(i + tick div 10) mod Values.len]
        discard button("Change")
  of 1:
    let area = place(0, remainingH(), fill = true)
    for i in 0 ..< 300:
      let r = rect(area.x + (i mod 20) * 30, area.y + (i div 20) * 30, 29, 29)
      fill(r, color(uint8(i * 7 + tick), 80, 160))
      text(r.x + 2, r.y + 2, Values[(i + tick) mod Values.len], ui.theme.text)
  of 2:
    scrollBy(news, 3)
    for i in feed(2000, news):
      label Names[i mod Names.len], bold = true
      paragraph("A post that does not change, its lines kept: nothing made anew to draw it.")
  of 3:
    spinner()
  of 5:
    if tick > 1: state(idOf(sel, "grid")).scrollY += 8
    discard grid(cols, 100_000, logCell, sel, height = -1)
  of 6:
    for p in paras: paragraph(p, w = 150 + (tick * 7) mod 300)
  of 7:
    discard bottomNav([(nfHome, "Home"), (nfCog, "Settings")], tab)
    discard navBar("Settings", back = "Home", action = "Edit")
    space(tick mod 20)
    tableGroup "Network":
      discard tableSwitch("Airplane Mode", on, glyph = nfWifi)
      for i in 0 ..< 5: discard tableRow(numbered("Row ", i), "Detail", taChevron, glyph = nfCog)
  of 8:
    for i in 0 ..< 6:
      let k = (tick + i * 5) mod 96
      text(4, i * 40, "Sphinx of black quartz, judge my vow 0123456789", ui.theme.text,
           TextStyle(size: 0.6 + float32(k mod 48) * 0.1, bold: k >= 48))
  of 9:
    for i in 0 ..< 500:
      var x: float
      withId(i): x = sprung(if ((tick div 20) + i) mod 2 == 0: 0.0 else: 300.0)
      fill(rect(int(x), (i mod 100) * 4, 20, 3), color(uint8(i mod 256), 120, 200))
  else:
    for s in sprites.mitems:
      s.x = float((int(s.x) + 2) mod W)
    drawSprites(ball, sprites)

for (s, name) in [(0, "a window of controls"), (1, "a dashboard of 300 cells changing"),
                  (2, "a feed scrolling"), (3, "a spinner turning"), (4, "200 sprites moving"),
                  (5, "a grid of 100,000 rows scrolled, its text made in a kept buffer"),
                  (6, "paragraphs wrapped to a new width every frame"),
                  (7, "a phone's settings page in Gloss, its rows' titles made anew"),
                  (8, "text in another size every frame"), (9, "500 springs in a loop")]:
  scene = s
  if s == 7:
    uiLook = lookGloss
    ui.theme = GlossLight
  # (warm: a spinner's every picture loaded once, the caches filled -- the wrapped lines' and the
  # glyphs' too, each kept buffer as long as what is written into it)
  run(if s in [6, 8]: 300 else: 90)
  let a = getAllocStats()
  run(30)
  let d = $(getAllocStats() - a)
  check d.startsWith("(allocCount: 0,"), name & ": no allocation in 30 frames " & d
echo "noalloc: ", passed, " checks passed"
