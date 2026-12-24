## 0.99.48: a touch pad's fingers followed pixel by pixel -- sums kept, an end left to the page round
## it, sideways, right to left, a flick going on where the system makes none, a zoom by parts of a
## notch --; X11's scrolling valuators read; the words a frame drew where they show (`shownWords`: what
## a web page lays its text from), not those under a dialog; `link(url = ...)`.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[algorithm, os, strutils, times]
from std/monotimes import getMonoTime, `-`
import retroui/rawsort
when not defined(windows): import retroui/shellask
import retroui, retroui/[business, gfx, htmlview, webnative]
import retroui/uirelays/[input, services]
import retroui/uirelays/drivers/penaxes
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

# ---- the events ----------------------------------------------------------------------------------

var acc: array[2, float]
var e: Event
e.addPadScroll(acc, 0, 30, 48)
check e.y == 0 and e.dy == 30, "30 pixels of a pad are no notch yet"
e = Event()
e.addPadScroll(acc, 0, 30, 48)
check e.y == 1 and e.dy == 30, "with 30 more they are one"
e = Event()
e.addPadScroll(acc, 0, -10, 48)
check e.y == 0 and abs(acc[1] + 10 / 48) < 1e-6, "the other way what was kept is let go of"

# X11: a pad's valuators add up; the first after the pointer came in says where they are
var s = SmoothScroller(id: 9, axes: [ScrollAxis(on: true, number: 2, notch: 15), ScrollAxis(on: true, number: 3, notch: 15)])
proc told(vals: openArray[(int, float)]): tuple[x, y: float; fine, stopped: bool] =
  var mask: array[1, uint8]
  var v: array[4, float64]
  for i, (n, x) in vals:
    mask[0] = mask[0] or uint8(1 shl n)
    v[i] = x
  s.scrolled(cast[ptr UncheckedArray[uint8]](addr mask), 1, cast[ptr UncheckedArray[float64]](addr v))
discard told({2: 500.0})
var t = told({0: 3.0, 2: 506.0})
check abs(t.y - 0.4) < 1e-9 and t.fine and not t.stopped, "X11: six of fifteen are 0.4 of a notch"
t = told({2: 506.0})
check t.stopped, "X11: told again where it was: the fingers left the pad"
t = told({2: 536.0})
check t.y == 2 and not t.fine, "X11: whole notches are a wheel's"
s.forgetPlace()
t = told({2: 900.0})
check t.y == 0 and not t.stopped, "X11: what was scrolled in another window is not this one's"

# ---- a page follows the fingers --------------------------------------------------------------------

fakeDriver()
startApp("v0.99.48", W, H)
setLook(lookClassic)

proc pad(x, y: int; dy: float; dx = 0.0; ends = false) =
  move(x, y)
  var acc {.global.}: array[2, float]
  var e = Event(kind: MouseWheelEvent)
  e.addPadScroll(acc, dx, dy, PadNotch)
  if ends: e.phase = gsEnd
  queue.add e

var inner, outer = 0
view = proc () =
  beginPanel(300, "outer", plain = true)
  beginPanel(100, "inner", plain = true)
  for i in 0 ..< 12: label "Row " & $i
  endPanel()
  for i in 0 ..< 60: label "Under " & $i
  endPanel()
  inner = panelScrollOf("inner")
  outer = panelScrollOf("outer")
run(3)
for k in 0 ..< 7: 
  pad(100, 60, -7)
  run()
check inner == 49 and outer == 0, "seven times seven pixels scroll 49, at once (" & $inner & ")"
pad(100, 60, -0.4)
run()
pad(100, 60, -0.4)
run()
check inner == 50, "parts of a pixel add up (" & $inner & ")"
for k in 0 ..< 60:
  pad(100, 60, -9)
  run()
let most = inner
check outer == 0 and most > 100, "at its end the fingers that went on stay its own"
ticks += 700
run(2)
pad(100, 60, -9)
run()
check outer == 9 and inner == most, "... and once they rested, the page's round it (" & $outer & ")"
# a flick: the fingers leave the pad moving
ticks += 700
run(2)
for k in 0 ..< 8:
  pad(100, 250, -12)
  ticks += 16
  run()
let atEnd = outer
pad(100, 250, 0, ends = true)
run()
for k in 0 ..< 40:
  ticks += 16
  run()
check outer > atEnd + 60, "a flick glides on where the system does not (" & $atEnd & " to " & $outer & ")"
# a wheel's notches as before: they glide
let w0 = outer
move(100, 250)
queue.add Event(kind: MouseWheelEvent, y: 1)
run()
let first = outer
for k in 0 ..< 20:
  ticks += 16
  run()
check first > outer and w0 - outer >= 40, "a wheel's notch glides (" & $w0 & ", " & $first & ", " & $outer & ")"

# sideways, and right to left the other way
var side = 0
view = proc () =
  scrollArea("wide", rect(0, 0, 300, 100), 2000, side, sideways = true)
run(2)
pad(50, 50, 1, dx = 20)
run()
check side == 20, "fingers going to the right move a wide view on (" & $side & ")"
setRightToLeft(true)
run(2)
pad(W - 50, 50, 1, dx = -20)
run()
check side == 40, "right to left, to the left (" & $side & ")"
setRightToLeft(false)
run()

# a zoom follows them in parts of a notch
var z = 1.0
view = proc () =
  if wheeled() and mouseIn(rect(0, 0, 200, 200)): z *= 1.0 + wheelTurns()
run(2)
pad(50, 50, 12)
run()
check abs(z - 1.25) < 1e-6, "a quarter of a notch is a quarter of its zoom (" & $z & ")"

# ---- the words a frame drew ----------------------------------------------------------------------------

var ask = false
view = proc () =
  label "Under the dialog, in the middle of the window"
  for i in 0 ..< 16: label "Line " & $i & " as wide as the window is, so a dialog's face lies on a good part of its words"
  dialog(ask, "Asked", 560):
    label "In the dialog"
    discard button("Close")
run(3)
proc drawn(): seq[string] =
  for w in shownWords(): result.add w.s
check "Line 3 as wide" in drawn().join("\n"), "the words of a frame are told"
ask = true
run(4)
let l = drawn()
check "In the dialog" in l and "Close" in l, "a dialog's too"
ask = false
run(3)

# ---- a link with its address ----------------------------------------------------------------------------

var opened = ""
systemRelays.openUrl = proc (url: string): bool =
  opened = url
  true
var lr: Rect
view = proc () =
  link("The manual", url = "https://www.foxoman.net/")
  lr = ui.lastRect
run(2)
click(lr)
run(2)
check opened == "https://www.foxoman.net/", "`link(url = ...)` opens it (" & opened & ")"

# ---- one sort for every type (a tiny build's), a program asked through the shell ----------------------------

block:
  var a: seq[(int, string)]
  for i in 0 ..< 500: a.add ((i * 7919) mod 31, $i)
  var b = a
  sortOnce(a, proc (x, y: (int, string)): int {.nimcall.} = cmp(x[0], y[0]))
  algorithm.sort(b, proc (x, y: (int, string)): int = cmp(x[0], y[0]))
  check a == b, "sortOnce: in order, equal ones as they stood, their strings whole"
  var one = @[3]
  sortOnce(one, proc (x, y: int): int {.nimcall.} = cmp(x, y))
  var none: seq[int]
  sortOnce(none, proc (x, y: int): int {.nimcall.} = cmp(x, y))
  check one == @[3] and none.len == 0, "... of one, of none"

when not defined(windows):
  let (words, code) = askShell("printf 'a b'; exit 3")
  check words == "a b" and code == 3, "askShell: what it printed, its exit code"
  var asked = startAsk("sleep 0.15; printf %s " & quoted("it's here"))
  var got = ""
  var ended = -1
  let t0 = getMonoTime()
  check not asked.answered(got, ended) and (getMonoTime() - t0).inMilliseconds < 100, "startAsk: not waited for"
  for _ in 0 ..< 200:
    if asked.answered(got, ended): break
    os.sleep(10)
  check got == "it's here" and ended == 0 and not asked.asking, "... its answer when it has come (" & got & ")"

# ---- a web page alive under the app's menus: its view left open there ------------------------------------------

block:
  var shows, hides, cuts = 0
  var holes: seq[Rect]
  var size: (int, int)
  {.push nimcall.}
  proc fakeShow(key: string; r: Rect; url: string; zoom: float) = (inc shows; size = (r.w, r.h))
  proc fakeHide(key: string) = inc hides
  proc fakeKey(key: string) = discard
  proc fakeNav(key: string; what: WebNav) = discard
  proc fakeRun(key, js: string) = discard
  proc fakeAllow(key: string; hosts: seq[string]) = discard
  proc fakeTake(key: string): WebNativeState = WebNativeState(progress: 100, url: "https://example.org/")
  proc fakePermit(key: string; allowed: set[WebPermission]) = discard
  proc fakeCut(key: string; w, h: int; open: openArray[Rect]): bool =
    inc cuts
    holes = @open
    doAssert (w, h) == size
    true
  {.pop.}
  var engine = WebEngineProcs(show: fakeShow, hide: fakeHide, close: fakeKey, nav: fakeNav, run: fakeRun,
                              allow: fakeAllow, take: fakeTake, snap: fakeKey, permit: fakePermit, cut: fakeCut)
  registerWebEngine("cuts", engine)
  engine.cut = nil
  registerWebEngine("hides", engine)
  var pick = 0
  var name = "cuts"
  var dialogOpen = false
  var box: Rect
  view = proc () =
    discard combo(["One", "Two", "Three", "Four"], pick, w = 120)
    box = ui.lastRect
    webView("https://example.org/", height = 200, key = name, engineName = name)
    dialog dialogOpen, "Over it", 200:
      label "In a dialog"
  run(4)
  check shows > 0 and hides == 0 and cuts == 0, "the page shown whole"
  click(box)
  run(4)
  check cuts > 0 and holes.len > 0 and hides == 0, "a drop-down over it: left open in its view, not hidden (" & $holes & ")"
  var apart = true
  for i, a in holes:
    for b in holes[i + 1 .. ^1]:
      if intersect(a, b).w > 0 and intersect(a, b).h > 0: apart = false
  check apart, "its holes do not lie over each other"
  key(KeyEsc)
  run(4)
  check holes.len == 0 and hides == 0, "closed: whole again"
  dialogOpen = true
  run(4)
  check hides == 1, "under a dialog: hidden, its picture there, as before"
  dialogOpen = false
  run(4)
  name = "hides"
  run(4)
  let had = hides
  click(box)
  run(4)
  check hides > had, "an engine that cannot be cut: hidden under the menu, as before"
  key(KeyEsc)
  run(2)

# ---- `height = -1` leaves room for what is written under it (`fillH`) --------------------------------------------

block:
  var mode, sel, pos, tab = 0
  var at = 150
  var table, under: Rect
  var cols = @[column("Customer", 200), numberColumn("Amount", 100)]
  template rest() =
    grid(cols, 40, proc (r, c: int): string = $r, sel, height = -1)
    table = ui.lastRect
  template foot() =
    row: discard button("OK")
    under = ui.lastRect
  view = proc () =
    case mode
    of 0: (rest(); foot())
    of 1:
      row([200, -1]):
        col: discard listbox(["a", "b"], sel, rows = -1)
        col:
          label "Beside"
          rest()
      foot()
    of 2:
      tabs tab, ["One", "Two"]:
        rest()
        foot()
      row: discard button("Under them")
      under = ui.lastRect
    of 3:
      vsplit(at, -1):
        rest()
      do:
        rest()
        foot()
    of 4:
      rest()
      for i in 0 ..< 40: label "Line " & $i
    of 5: (rest(); rest(); foot())
    else: rest()
    statusbar "Ready"
  for m in 0 .. 3:
    mode = m
    run(1)
    var more = 0
    while ui.redraw and more < 10: (run(1); inc more)
    let foot = under.y + under.h
    check ui.pageMax == 0 and foot in ui.prevBottom - 2 * Pad .. ui.prevBottom and
          table.y + table.h <= under.y and more <= 1,
          "what is under a control that takes the rest is seen (" & $m & ": " & $foot & " of " & $ui.prevBottom & ", " &
          $more & " frame more)"
  mode = 4
  run(3)
  let whole = table.h
  check ui.pageMax > 0 and whole > ui.h * 3 div 4, "a long page under it: it keeps the window, the page scrolls"
  mode = 5
  run(3)
  check ui.pageMax > 0, "two of them in a column: each as it was"
  mode = 6
  run(3)
  check ui.pageMax == 0 and table.h >= whole - 1, "nothing under it: all of the room (" & $table.h & ")"

echo passed, " checks passed"
