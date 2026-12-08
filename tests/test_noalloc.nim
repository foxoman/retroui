## A frame that only draws allocates nothing (0.97): after a few frames to warm the caches up, a
## window of controls, a dashboard of cells, a feed scrolling a few pixels every frame, a spinner
## turning and a game's sprites moving each make no allocation at all -- counted by Nim's own
## allocator (-d:nimAllocStats) over 30 frames each. 0.99.5: so do a grid of 100,000 rows
## scrolled (its text made with `cell(row, col, into)`), paragraphs wrapped to a new width every
## frame, a phone's settings page in Gloss (its rows' titles made anew), text in another size
## every frame and 500 springs in a loop. 0.99.8: avatars beside their names (their initials and ids
## made with no text), and 12 Lottie animations each drawn anew every frame -- not none there, a
## canvas's shapes are made again, but under 400 a frame (0.99.7's: 2,400). 0.99.15: a form with a
## text box (hello's: three a frame before); an icon button, a segmented choice, a pill, an empty
## state (one to four a frame before); a report's pages (each page's drawing copied a frame before). A widget's id of a kind and a label: no string made for it.

import std/strutils
import retroui
import retroui/[feed, game, motion, lottie, report]
import harness

when not defined(nimAllocStats):
  {.error: "build with -d:nimAllocStats".}

# (0.99.15: `idOfLabel(kind, label)` is `idOf(kind & label)` -- the same id, no string made)
static: doAssert fnv("ab:" & "cd") == fnv("cd", fnv("ab:"))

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
var buf2 = "World"
var paras: seq[string]
for i in 0 ..< 12:
  var p = "Paragraph " & $i & ". "
  while p.len < 400: p.add "The quick brown fox jumps over the lazy dog while the slow green turtle "
  paras.add p

# (a shape of each kind a Lottie has: a filled star turning, a stroked circle growing, a gradient)
const LottieDoc = """{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":120,"h":120,"layers":[
{"ty":4,"ip":0,"op":60,"st":0,"ks":{"o":{"a":0,"k":100},"r":{"a":1,"k":[{"t":0,"s":[0]},{"t":60,"s":[360]}]},
 "p":{"a":0,"k":[60,60]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]}},
 "shapes":[{"ty":"sr","sy":1,"pt":{"a":0,"k":5},"p":{"a":0,"k":[0,0]},"r":{"a":0,"k":0},
   "ir":{"a":0,"k":15},"or":{"a":0,"k":40},"is":{"a":0,"k":0},"os":{"a":0,"k":0}},
  {"ty":"gf","t":1,"s":{"a":0,"k":[-40,0]},"e":{"a":0,"k":[40,0]},"o":{"a":0,"k":100},
   "g":{"p":2,"k":{"a":0,"k":[0,1,0.5,0,1,0,0.5,1]}}}]},
{"ty":4,"ip":0,"op":60,"st":0,"ks":{"o":{"a":0,"k":100},"p":{"a":0,"k":[60,60]},"a":{"a":0,"k":[0,0]},
 "s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0}},
 "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":1,"k":[{"t":0,"s":[20,20]},{"t":60,"s":[100,100]}]}},
  {"ty":"st","c":{"a":0,"k":[0.1,0.4,0.9,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":4}}]}]}"""
var anim: Lottie
var doc: Report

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
  of 10:
    for i in 0 ..< 30:
      row:
        avatar(Names[i mod Names.len], size = 28)
        label Names[i mod Names.len], bold = true
  of 11:
    if anim == nil: anim = loadLottie(LottieDoc)
    for i in 0 ..< 12:
      lottieAt(Id(9000 + i), anim, 120, 120, playing = false, still = float((tick + i * 7) mod 60))
  of 12:
    # (0.99.15: hello's form -- a text box drew three new strings a frame, measuring its caret)
    row([50, -1]):
      label "&Name:"
      discard edit(buf2)
    row:
      discard button("&Greet", isDefault = true)
      discard button("E&xit")
  of 13:
    # (0.99.15: a button with an icon -- its id made from a new string --, a segmented choice, a
    # pill with an icon, an empty state: each made one to four a frame)
    discard button("Settings", nfCog)
    discard segmented(["One", "Two", "Three"], sel)
    pill("Healthy", color(40, 160, 80), nfCheck)
    emptyState(nfCog, "Nothing here yet", h = 120, detail = "Add one with the button above")
  of 14:
    # (0.99.15: a report's pages on their desk -- every page's drawing copied each frame before)
    if doc == nil:
      doc = newReport("Invoice")
      doc.heading("Invoice 42")
      for i in 0 ..< 30: doc.paragraph("Line " & $i & ": the quick brown fox jumps over the lazy dog.")
    reportView(doc, height = 360)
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
                  (8, "text in another size every frame"), (9, "500 springs in a loop"),
                  (10, "avatars beside their names"), (12, "a form with a text box (hello's)"),
                  (13, "an icon button, a segmented choice, a pill, an empty state"),
                  (14, "a report's pages on their desk (invoice's)")]:
  scene = s
  if s == 7:
    uiLook = lookGloss
    ui.theme = GlossLight
  # (warm: a spinner's every picture loaded once, the caches filled -- the wrapped lines' and the
  # glyphs' too, each kept buffer as long as what is written into it)
  run(if s in [6, 8]: 300 else: 90)
  let a = getAllocStats()
  var c0 = 0
  when defined(nimOrcStats): c0 = GC_orcStats().freedCyclicObjects
  run(30)
  let d = $(getAllocStats() - a)
  check d.startsWith("(allocCount: 0,"), name & ": no allocation in 30 frames " & d
  when defined(nimOrcStats):
    # (0.99.15: nor cycles for ORC's collector to find -- Nim 3 has none)
    let cyc = GC_orcStats().freedCyclicObjects - c0
    check cyc == 0, name & ": ...no cycle freed (" & $cyc & ")"
# (0.99.8: a canvas's shapes are made again each frame -- the strokes' outlines, a gradient's
# colors --, its paths' points and polygons kept from frame to frame)
scene = 11
run(90)
block:
  let a = getAllocStats()
  run(30)
  let d = getAllocStats() - a
  let per = parseInt(($d).split(':')[1].split(',')[0].strip) div 30
  check per < 400, "12 Lottie animations each drawn anew: " & $per & " allocations a frame (0.99.7's: 2,400)"
echo "noalloc: ", passed, " checks passed"
