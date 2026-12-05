## Shelves (retroui/shelves, 0.99): a poster shelf asks only for what shows and the pictures
## ahead, slides, takes a tap, a hold and the keys; a poster moves to the page it opens
## (`sharedRect`); the app's own bar over the page (`barOver`), the page's scroll read before it
## is drawn (`panelScrollOf`); a page's backdrop drifting.

import std/sequtils
import retroui
import retroui/[shelves, pages]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Shelves", W, H)
setUiScale(100)

var asked, wanted: seq[int]
var hit = ShelfHit(hit: -1, held: -1)
var nav = initPages("home")
var posterAt, detailAt: Rect
let pic = newBitmap(20, 30, 0xFF3366AA'u32)
var mode = 0
var scrolledBefore = -1
var headAt: (int, int)
var barAt: Rect
view = proc () =
  case mode
  of 0:
    asked.setLen 0
    pageView(nav):
      case nav.page
      of "home":
        headAt = (layoutOrigin()[0] + layoutWidth(), layoutY())
        let h = posterShelf("Films", 1000, proc (i: int): ShelfItem =
          asked.add i
          ShelfItem(title: "Film " & $i, subtitle: "2 h", picture: pic, progress: 0.5,
                    shared: "poster:" & $i),
          key = "films", seeAll = true, wantPicture = proc (i: int) = wanted.add i)
        if h.hit >= 0 or h.held >= 0 or h.seeAll: hit = h
        if h.hit >= 0: nav.push("film")
        if h.first == 0: posterAt = ui.lastRect
      else:
        detailAt = sharedRect("poster:0", rect(300, 200, 140, 210))
        drawBitmapCover(detailAt, pic)
  of 1:
    scrolledBefore = panelScrollOf("page")
    let bar = place(0, 40, fill = true)
    barAt = bar
    barOver(bar):
      fill(bar, withAlpha(color(0, 0, 0), 120))
      if buttonAt("bar", rect(bar.x + 4, bar.y + 4, 60, 30), "Bar"): hit.hit = 99
    beginPanel(-1, "page", plain = true)
    for i in 0 ..< 60: label("Row " & $i & " of the page, long enough to reach under the bar")
    endPanel()
  else:
    beginPanel(-1, "film", plain = true)
    discard backdropHeader(pic, 200)
    for i in 0 ..< 40: label("Line " & $i)
    endPanel()
run(2)
check asked.len > 0 and asked.len < 10 and asked[0] == 0, "only the posters on the screen asked for (" & $asked.len & ")"
check wanted.deduplicate == @[asked[^1] + 1, asked[^1] + 2, asked[^1] + 3],
      "the pictures of the next ones wanted before they are slid to"
# (a tap on the first poster: the film's page opens, the poster moving to its place there)
click(rect(20, 80, 10, 10))
check hit.hit == 0, "a tap on a poster: its index"
check nav.page == "film" and sharedMoving("poster:0"), "the page opens; the poster on its way to it"
let mid = detailAt
harness.ticks += 500
run(3)
check detailAt == rect(300, 200, 140, 210) and not sharedMoving("poster:0") and mid != detailAt,
      "the poster comes to its place on the page"
nav.pop()
run(2)
# (the keys along the shelf)
hit = ShelfHit(hit: -1, held: -1)
click(rect(20, 80, 10, 10))
nav.pop()
run(2)
key(KeyRight)
run(1)
key(KeyEnter)
run(1)
check hit.hit == 1, "Right then Enter: the next poster"
nav.pop()
run(2)
harness.ticks += 500                       # (the page back in its place)
run(2)
hit = ShelfHit(hit: -1, held: -1)
click(rect(headAt[0] - 24, headAt[1] + 8, 10, 10), dx = 0)
check hit.seeAll, "See All by its heading"
# (dragged sideways: further posters asked for)
let before = asked[0]
ui.touch = true
down(400, 120); run()
move(300, 120); run()
move(100, 120); run()
up(100, 120); run(3)
ui.touch = false
check asked[0] > before, "slid by a finger: the next ones shown"

# the app's own bar over the page
mode = 1
run(2)
ui.wheel = 0
move(200, 300)
queue.add Event(kind: MouseWheelEvent, y: -5)
run(4)
harness.ticks += 1000                     # (its glide over)
run(3)

check panelScrollOf("page") > 0 and scrolledBefore == panelScrollOf("page"),
      "panelScrollOf: the page's scroll, read before the page is drawn"
var shades: seq[uint32]
for x in barAt.x + 80 ..< barAt.x + 200:
  for y in barAt.y + 2 ..< barAt.y + barAt.h - 2:
    if px(x, y) notin shades: shades.add px(x, y)
check shades.len > 2, "under the bar: the page's rows showing through it (" & $shades.len & " shades)"
hit.hit = -1
click(rect(barAt.x + 4, barAt.y + 4, 60, 30))
check hit.hit == 99, "a press on the bar is the bar's"

# the backdrop drifting a third as fast
mode = 2
run(2)
queue.add Event(kind: MouseWheelEvent, y: -3)
run(4)
check panelScrollOf("film") > 0, "a film's page with its backdrop scrolls"

# (0.99.1) shelves out of sight ask for nothing; the arrows go from a shelf to the one under it;
# posterRow
mode = 3
var askedBy: array[3, int]
var rowHit = -1
var hits: array[3, int]
view = proc () =
  beginPanel(-1, "home", plain = true)
  for s in 0 ..< 3:
    let h = posterShelf("Shelf " & $s, 50, proc (i: int): ShelfItem =
      inc askedBy[s]
      ShelfItem(title: "P" & $i, picture: pic), key = "s" & $s)
    if h.hit >= 0: hits[s] = h.hit + 1
    for _ in 0 ..< (if s == 1: 30 else: 0): label("a line between the shelves")
  rowHit = posterRow("Row", [("A", pic), ("B", pic)], "row")
  endPanel()
run(2)
askedBy = [0, 0, 0]
run(1)
check askedBy[0] > 0 and askedBy[2] == 0, "a shelf out of sight asks for nothing (" & $askedBy & ")"
arrowFocus = true
click(rect(20, 80, 10, 10))
hits = [0, 0, 0]
key(KeyDown)
run(2)
key(KeyEnter)
run(2)
check hits[0] == 0 and hits[1] > 0, "Down from a poster: the shelf under it (" & $hits & ")"
arrowFocus = false
tvSafe = true
setZoom(0)
check ui.safe.left >= dp(48) and ui.safe.top >= dp(27), "a TV: the controls kept off its edges"
tvSafe = false
setZoom(0)
echo "shelves: ", passed, " checks passed"
