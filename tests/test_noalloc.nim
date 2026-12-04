## A frame that only draws allocates nothing (0.97): after a few frames to warm the caches up, a
## window of controls, a dashboard of cells, a feed scrolling a few pixels every frame, a spinner
## turning and a game's sprites moving each make no allocation at all -- counted by Nim's own
## allocator (-d:nimAllocStats) over 30 frames each.

import std/strutils
import retroui
import retroui/[feed, game]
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
  else:
    for s in sprites.mitems:
      s.x = float((int(s.x) + 2) mod W)
    drawSprites(ball, sprites)

for (s, name) in [(0, "a window of controls"), (1, "a dashboard of 300 cells changing"),
                  (2, "a feed scrolling"), (3, "a spinner turning"), (4, "200 sprites moving")]:
  scene = s
  run(90)                # (warm: a spinner's every picture loaded once, the caches filled)
  let a = getAllocStats()
  run(30)
  let d = $(getAllocStats() - a)
  check d.startsWith("(allocCount: 0,"), name & ": no allocation in 30 frames " & d
echo "noalloc: ", passed, " checks passed"
