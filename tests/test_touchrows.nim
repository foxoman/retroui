## Rows under a finger (0.99.59, found with Qaws 1.7.2): one that comes down to scroll lights up no row -- the
## pressed face comes 90 ms after, as Android's does --, a quick tap shows it a moment as the finger
## lifts, a mouse's press at once, as a finger's where nothing scrolls. A box's hint gives way to the word
## the keyboard is still composing. A switch's row wraps words too long for it, none of them under the switch.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var
  rows = 60
  clicks = 0
  last: Hit
  spot = Rect()
  acted = 0
fakeDriver()
startApp("Rows", W, H)
setTouchScreen(true)

view = proc () =
  panel:
    for i in 0 ..< rows:
      let r = place(available(), 40)
      let h = interact(idOf("row " & $i), r)
      if i == 2:
        last = h
        spot = r
        if h.down and ui.pressed: inc acted
        if h.clicked: inc clicks
      fill(r, if h.down: color(200, 0, 0) else: color(230, 230, 230))
run(3)

proc at(): uint32 = px(spot.x + spot.w - 8, spot.y + 6)
proc frame(ms: int) =
  ## (one more frame, `ms` later: what is on the screen)
  atomicStoreN(addr ticks, ticks + ms, ATOMIC_RELAXED)
  discard beginFrame()
  view()
  endFrame()

let (x, y) = (spot.x + 40, spot.y + 20)
down(x, y)
frame(0)
frame(0)
check at() == 0xE6E6E6'u32, "a finger comes down: its row is not lit"
check acted == 1, "... what acts on the press has it"
frame(40)
check at() == 0xE6E6E6'u32, "... nor 40 ms on"
let (x2, y2) = (x, y)
for k in 0 ..< 6: frame(16)
frame(0)
check last.down and at() == 0xC80000'u32, "held: lit after 90 ms"
up(x2, y2)
frame(0)
check clicks == 1, "... and pressed as it is let go"
for k in 0 ..< 8: frame(16)
check at() == 0xE6E6E6'u32, "... its face as it was"

down(x2, y2)
frame(0)
frame(30)
up(x2, y2)
frame(10)
check clicks == 2 and at() == 0xC80000'u32, "a quick tap: pressed, and seen to be"
for k in 0 ..< 8: frame(16)
check at() == 0xE6E6E6'u32, "... a moment"

rows = 5
run(3)
down(x2, y2)
frame(0)
frame(0)
check at() == 0xC80000'u32, "nothing to scroll: at once"
up(x2, y2)
run(3)
rows = 60
run(3)
queue.add Event(kind: MouseMoveEvent, x: x2, y: y2, fromMouse: true)
queue.add Event(kind: MouseDownEvent, x: x2, y: y2, button: LeftButton, clicks: 1, fromMouse: true)
frame(0)
frame(0)
check at() == 0xC80000'u32, "a mouse's press: at once"
queue.add Event(kind: MouseUpEvent, x: x2, y: y2, button: LeftButton, fromMouse: true)
run(3)

let before = clicks
down(x, y)
frame(0)
frame(0)
for k in 1 .. 6:
  move(x, y - k * 6)
  frame(8)
  frame(0)
check at() == 0xE6E6E6'u32 and not last.down, "it scrolls: never lit"
up(x, y - 36)
for k in 0 ..< 120: frame(16)
check clicks == before, "... and no tap"


# ---- a hint and a word being composed --------------------------------------------------------------------------
var s = ""
var box = Rect()
view = proc () =
  edit s, hint = "Search or type an address"
  box = ui.lastRect
proc dark(): int =
  ## (how far along the box there is ink)
  for x in box.x + 4 ..< box.x + box.w - 4:
    for y in box.y + 4 ..< box.y + box.h - 4:
      let c = px(x, y)
      if (c and 255) + ((c shr 8) and 255) + ((c shr 16) and 255) < 500: result = x - box.x
run(2)
let hinted = dark()
check hinted > 100, "a hint in an empty box"
click(box)
run(2)
queue.add Event(kind: TextEditingEvent, composing: "mu", x: 2)
run(2)
check s.len == 0 and dark() < hinted div 2, "a word being composed: the hint is not under it"
queue.add Event(kind: TextEditingEvent, composing: "", x: 0)
run(2)
check dark() == hinted, "taken back: the hint again"

# ---- a search as one types, and its cross (from Qaws, on Android's own keyboard) ---------------------------------
# (a phone's keyboard holds the word it composes; it is told what is round the caret at each frame's end, and started
# again on the box when the app sets its text -- after it was told)
var find = ""
var found: seq[string]
var other = "some words"
view = proc () =
  if searchBox(find): found.add withWord(find)
  box = ui.lastRect
  edit other
proc compose(s: string) =
  queue.add Event(kind: TextEditingEvent, composing: s, x: s.len)
  run(1)
proc settle(s: string) =
  queue.add Event(kind: TextEditingEvent, composing: "", x: 0)
  typeText(s)
  run(1)
keyboardSees = true
run(2)
let whole = rect(box.x, box.y, box.w, box.h)
click(rect(whole.x + 30, whole.y, 60, whole.h))
run(2)
compose("d")
compose("da")
check find.len == 0 and found == @["d", "da"], "a search told of each letter of the word held: " & $found
check withWord(find) == "da" and withWord(other) == "some words", "`withWord`: the box's own words with it, no other box's"
settle("da ")
queue.add Event(kind: KeyDownEvent, key: KeyHome)
run(1)
compose("mu")
check withWord(find) == "muda ", "at the caret: " & withWord(find)
queue.add Event(kind: KeyDownEvent, key: KeyEnd)
run(3)
check find == "muda " and withWord(find) == "muda " and ui.composing.len == 0, "a key pressed meanwhile: the word goes into the box where it is, not along with the caret"
settle("")
compose("")
find = ""
run(3)
found.setLen(0)
compose("da")
proc cross(): Rect = rect(whole.x + whole.w - whole.h, whole.y, whole.h, whole.h)
run(1)
let started = keyboardStarts
# (the cross is there while the word is held; the press settles it, as Android's does)
let (cx, cy) = (cross().x + whole.h div 2, cross().y + whole.h div 2)
down(cx, cy)
run(1)
settle("da")
check find == "da", "the press settles the word"
up(cx, cy)
# (a frame at a time)
var told: seq[tuple[starts: int; before: string]]
for k in 0 ..< 4:
  discard beginFrame()
  view()
  endFrame()
  told.add (keyboardStarts - started, aroundTold.before)
check find.len == 0 and ui.composing.len == 0, "the cross empties the box"
check told[0] == (0, "da") and told[1].before == "" and told[2] == (1, "") and told[3] == (1, ""), "... the keyboard started again once it knows of it, not on the words it was told of before: " & $told
run(5)
check keyboardStarts == started + 1, "... once"
compose("da")
check withWord(find) == "da", "and typed again it is `da`"
settle("da")
run(1)
# (emptied by the app: a message sent)
let again = keyboardStarts
find = ""
run(4)
check keyboardStarts == again + 1 and aroundTold.before == "", "a box the app empties: started again too"
# (what is told of the box put off a frame, more of the keyboard's words waiting: of the box as it is by then. It was
# told "da" of a box that was empty as before the word -- seen on Android 11's own keyboard)
find = ""
run(4)
compose("da")
run(1)
keyboardSaid = -1              # (no frame that has the word in the box tells of it)
settle("da")
check find == "da" and aroundTold.before == "", "the word settled, not told yet: " & find & ", " & aroundTold.before
keyboardSaid = 1
find = ""
run(4)
check aroundTold.before == "", "a box empty again: told so, not of the word it had meanwhile: " & aroundTold.before
settle("d")
run(2)
check aroundTold.before == "d" and find == "d", "... and of the next letter"
find = ""
run(3)
keyboardSees = false

# ---- a switch's row ----------------------------------------------------------------------------------------------
var on = false
var short, long: Rect
view = proc () =
  tableGroup("Page"):
    tableSwitch "Short", on
    short = ui.lastRect
    tableSwitch "Ask every site that wants to show notifications, use the camera or know where this phone is " &
                "before it may, each time and not only the first, on every network there is", on, subtitle = "Its words under it, longer than one line of this row too, so that they wrap as the title's do"
    long = ui.lastRect
col(260):
  discard
let wide = view
view = proc () =
  col(260): wide()
run(4)
check short.h < long.h and long.h >= 4 * FontH, "long words make a taller row"
# (a strip as wide as the room before the switch that nothing reaches into, the row's height through)
var clear, most = 0
for x in long.x + long.w div 2 ..< long.x + long.w:
  var same = true
  for y in long.y + 5 ..< long.y + long.h - 5:
    if px(x, y) != px(x, long.y + 5): same = false
  clear = if same: clear + 1 else: 0
  if x < long.x + long.w - 24: most = max(most, clear)
check most >= 6, "no word reaches the switch: " & $most
when defined(shot):
  import std/os
  var pic = newBitmap(W, H)
  for i in 0 ..< W * H: pic.px[i] = pixels[i] or 0xFF000000'u32
  writeFile(getEnv("SHOT"), encodePng(pic))
echo "test_touchrows ok (", passed, " checks)"
