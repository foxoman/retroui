## What a frame costs the processor on a page of many rows, none left out by the app: an orders' table of 30, 300 and
## 3,000 rows in 1280 x 800 -- its number, a round of initials, a name, a status in a pill, a bar, an amount --, every
## row's code run each frame: as it is, the pointer moving over it, scrolled. The table other toolkits measure
## themselves by (GPUI's `dashboard_table`), so the numbers can be laid side by side: the frame's own work, nothing
## drawn on a GPU (its commands made and compared; `RETRO_BENCH_PIXELS=1`: painted too).
##
##   nim c -r -d:release --path:src tests/bench_table.nim [frames]
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, monotimes, times, algorithm]
import retroui
import retroui/uirelays/[coords, screen, input]

const (BW, BH) = (1280, 800)
var
  queue: seq[Event]
  ticks = 1000
windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer; iconLen: int) =
  l.width = BW; l.height = BH; l.scaleX = 1; l.scaleY = 1; l.uiScale = 100
windowRelays.getWindowLayout = proc (): ScreenLayout = ScreenLayout(width: BW, height: BH, scaleX: 1, scaleY: 1, uiScale: 100)
windowRelays.refresh = proc () = discard
windowRelays.setWindowTitle = proc (t: string) = discard
windowRelays.setCursor = proc (c: CursorKind) = discard
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool = true
inputRelays.pollEvent = proc (e: var Event; fl: set[InputFlag]): bool =
  if queue.len == 0: return false
  e = queue[0]
  queue.delete(0)
  true
inputRelays.waitEvent = proc (e: var Event; t: int; fl: set[InputFlag]): bool = inputRelays.pollEvent(e, fl)
inputRelays.getTicks = proc (): int = ticks
inputRelays.shutdown = proc () = discard

type Order = object
  number, customer, initials, status, amount: string
  progress: float
  avatar: Color

const
  Names = ["Ada Lovelace", "Grace Hopper", "Alan Turing", "Edsger Dijkstra"]
  Short = ["AL", "GH", "AT", "ED"]
  States = ["Paid", "Pending", "Refunded", "Shipped"]
  Faces = [color(0x63, 0x66, 0xF1), color(0xF5, 0x9E, 0x0B), color(0x10, 0xB9, 0x81), color(0xEF, 0x44, 0x44)]

proc orders(n: int): seq[Order] =
  for i in 0 ..< n:
    result.add Order(number: "#" & $(10000 + i), customer: Names[i mod 4], initials: Short[i mod 4], status: States[i mod 4],
                     amount: "$" & $(20 + i * 7 mod 900) & "." & align($(i mod 100), 2, '0'),
                     progress: float(i * 13 mod 100) / 100, avatar: Faces[i mod 4])

var table: seq[Order]
var chosen = -1

proc orderRow(o: Order; i: int) =
  let r = place(-1, 44)
  let hit = interact(makeId(fnv(i, 0x6F72u32)), r, focusable = false)
  if hit.clicked: chosen = i
  fill(r, if hit.hover or chosen == i: color(0xF5, 0xF5, 0xFF) else: color(255, 255, 255))
  hline(r.x, r.y + r.h - 1, r.w, color(0xEE, 0xEE, 0xEE))
  let ty = r.y + (r.h - FontH) div 2
  text(r.x + 16, ty, o.number, color(0x77, 0x77, 0x77))
  let face = rect(r.x + 136, r.y + 8, 28, 28)
  roundRect(face, 14, o.avatar)
  let small = style(size = 0.8)
  text(face.x + (face.w - textWidth(o.initials, small)) div 2, face.y + (face.h - lineHeight(small)) div 2, o.initials,
       color(255, 255, 255), small)
  text(face.x + 38, ty, o.customer, color(0x11, 0x18, 0x27))
  let pill = rect(r.x + 396, r.y + 11, textWidth(o.status, small) + 20, 22)
  roundRect(pill, 11, color(0xE0, 0xF2, 0xFE))
  text(pill.x + 10, pill.y + (pill.h - lineHeight(small)) div 2, o.status, color(0x03, 0x69, 0xA1), small)
  let bar = rect(r.x + 536, r.y + 19, 160, 6)
  roundRect(bar, 3, color(0xE5, 0xE7, 0xEB))
  roundRect(rect(bar.x, bar.y, int(160 * o.progress), 6), 3, color(0x63, 0x66, 0xF1))
  text(r.x + r.w - 16 - textWidth(o.amount), ty, o.amount, color(0x11, 0x18, 0x27))

type Took = tuple[code, frame: float]

proc oneFrame(): Took =
  ## (the app's code alone -- its controls and what they record --, and the whole frame: that, what the kit does
  ## around it, what changed painted)
  let t0 = getMonoTime()
  if not beginFrame(): return
  let t = getMonoTime()
  scrollPanel(ui.h):
    for i in 0 ..< table.len: orderRow(table[i], i)
  let t1 = getMonoTime()
  endFrame()
  ticks += 16
  ((t1 - t).inNanoseconds.float / 1e6, (getMonoTime() - t0).inNanoseconds.float / 1e6)

proc middle(a: seq[float]): float =
  var a = a
  a.sort()
  a[a.len div 2]

proc measure(what: string; frames: int; step: proc (k: int)) =
  var code, whole: seq[float]
  for k in 0 ..< frames:
    step(k)
    let r = oneFrame()
    code.add r.code
    whole.add r.frame
  echo alignLeft(what, 34), align(formatFloat(middle(code), ffDecimal, 3), 9), " ms the page's code, ",
       align(formatFloat(middle(whole), ffDecimal, 3), 9), " ms the frame"

let frames = if paramCount() >= 1: parseInt(paramStr(1)) else: 200
startApp("Orders", BW, BH)
for n in [30, 300, 3000]:
  table = orders(n)
  for _ in 1 .. 3: discard oneFrame()
  let few = if n == 3000: max(20, frames div 4) else: frames
  measure($n & " rows, run again", few, proc (k: int) = ui.redraw = true)
  measure($n & " rows, the pointer over them", few, proc (k: int) =
    queue.add Event(kind: MouseMoveEvent, x: 400, y: 40 + 44 * (2 + k mod 2) + 22))
  measure($n & " rows, scrolled", few, proc (k: int) =
    queue.add Event(kind: MouseWheelEvent, x: 0, y: if (k div 4) mod 2 == 0: -1 else: 1))
