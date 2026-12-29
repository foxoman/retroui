## 0.99.56: a foldable's two halves, tried with a fold of the test's own (`simulateFold`): what crosses the fold of a
## phone half open keeps to one side of it -- a drop-down list, a menu, a dialog, a sheet, a popover, an alert, a
## banner --, a split's bar covers the hinge, a video plays above the fold with its controls under it; how far it is
## open, whether it folds at all, where a camera is. (What the systems themselves say: tests/android_input's CheckFold
## on a made-up Android, the iOS job of systems.yml on Apple's Simulator.)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui
import retroui/[media, device, business]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
setAccessTree(true)
view = proc () = discard
startApp("fold", W, H)
run(1)

proc node(name: string): Rect =
  for n in accessTree:
    if n.name == name: return rect(n.x, n.y, n.w, n.h)

template at(r: Rect; body: untyped) =
  pushFrame(r)
  body
  discard popFrame()

proc oneSide(r: Rect; what: string) =
  let f = foldState().hinge
  let ok = r.w > 0 and r.h > 0 and (r.x + r.w <= f.x or r.x >= f.x + f.w or r.y + r.h <= f.y or r.y >= f.y + f.h)
  check ok and r.x >= 0 and r.y >= 0 and r.x + r.w <= W + 4 and r.y + r.h <= H + 4, what & ": " & $r

# ---- what is told of it ------------------------------------------------------------------------------------------

check not isFoldable() and hingeAngle() < 0 and cameraHoles().len == 0 and outerScreen() == ouNone, "no foldable"
check popupRoom(rect(10, 10, 10, 10)) == rect(0, 0, W, H) and foldHalf(5, 5) == rect(0, 0, W, H), "... nothing parts the window"
check aboveFold(rect(0, 0, W, H)) == rect(0, 0, W, H) and belowFold(rect(0, 0, W, H)).h == 0, "... nothing is above a fold"
check not showOnOuterScreen(), "... no outer screen"
simulateFold("book:320:20:95,hole:600:0:30:30")
check isFoldable() and hingeAngle() == 95 and foldState().posture == fpBook, "held as a book, 95 degrees open"
check cameraHoles() == @[rect(600, 0, 30, 30)], "a camera's hole at the top"
check foldHalf(100, 100) == rect(0, 0, 310, H) and foldHalf(400, 100) == rect(330, 0, 310, H), "its halves"
check popupRoom(rect(400, 100, 40, 20)).x == 330, "... a menu's room in one"
check aboveFold(rect(0, 0, W, H)).h == H, "... a book has nothing above its fold"
simulateFold("flat:320")
check hingeAngle() == 180 and foldHalf(400, 100) == rect(0, 0, W, H), "open flat: one window"
simulateFold("hole:10:0:20:20")
check foldState().posture == fpNone and cameraHoles().len == 1, "a camera with no fold"
simulateFold("tabletop:240:20")
check hingeAngle() == 110 and aboveFold(rect(0, 0, W, H)).h == 230 and belowFold(rect(0, 0, W, H)) == rect(0, 250, W, 230),
      "held as a laptop: above the fold and under it"
check aboveFold(rect(0, 180, W, 160)).h == 160, "... a picture of a page that scrolls stays whole"

# ---- lists and menus ---------------------------------------------------------------------------------------------

var pick = 0
let towns = ["Sohar", "Muscat", "Nizwa", "Sur", "Salalah", "Ibri", "Rustaq", "Khasab"]
for look in [lookClassic, lookGlass, lookLumen]:
  uiLook = look
  for (spec, y) in [("tabletop:240:20", 170), ("tabletop:240:20", 300), ("book:320:20", 60)]:
    simulateFold(spec)
    pick = 1
    let place = rect(if spec[0] == 'b': 200 else: 40, y, 100, 24)
    view = proc () = at(place): discard combo(towns, pick)
    run(3)
    let r = ui.lastRect
    down(r.x + r.w - 8, r.y + r.h div 2)
    up(r.x + r.w - 8, r.y + r.h div 2)
    run(3)
    check ui.popup != 0, "a drop-down list open"
    oneSide(ui.popupRect, $look & ", " & spec & ": the list on its box's side")
    key(KeyEsc)
    run(2)

  for (spec, x, y) in [("tabletop:240:20", 100, 200), ("tabletop:240:20", 100, 420), ("book:320:20", 290, 100), ("book:320:20", 600, 100)]:
    simulateFold(spec)
    var asked = true
    view = proc () =
      if asked: openPopupMenu("m", x, y)
      asked = false
      popupMenu("m"):
        for t in towns[0 .. 4]: discard menuItem(t)
    run(4)
    oneSide(ui.popupRect, $look & ", " & spec & ": a menu at " & $x & ", " & $y)
    key(KeyEsc)
    run(2)
uiLook = lookClassic

# ---- a split -----------------------------------------------------------------------------------------------------

simulateFold("book:320:40")
var pos = 100
var left, right: Rect
view = proc () =
  split(pos, 300):
    fill(rect(0, 0, 0, 0), color(0, 0, 0))
    label "left"
    left = ui.lastRect
  do:
    label "right"
    right = ui.lastRect
run(3)
check right.x >= 340 and left.x + left.w <= 300, "a split: nothing of its panes on the hinge (" & $left & " " & $right & ")"

check pos == 100, "... the app's place for its bar kept"
var detail = true
for (spec, least) in [("book:320:40", 340), ("book:320", 320), ("book:320:10", 325)]:
  simulateFold(spec)
  view = proc () =
    listDetail(detail, 200):
      discard button("In the list", w = -1)
      left = ui.lastRect
    do:
      discard button("Its detail", w = -1)
      right = ui.lastRect
  run(3)
  check right.x >= least and right.x <= least + 12 and left.x + left.w <= 640 - least,
        spec & ": a list on one page, its detail on the other (" & $left & " " & $right & ")"
simulateFold("flat:320")
run(3)
check right.x < 260, "open flat: the list as wide as it was asked"

# ---- dialogs and sheets ------------------------------------------------------------------------------------------

var open = true
var many = 3
proc card() =
  for i in 0 ..< many: discard button("Button " & $i)
for spec in ["tabletop:240:20", "book:320:20"]:
  simulateFold(spec)
  for n in [3, 14]:
    many = n
    open = true
    view = proc () = dialog(open, "Settings", 300): card()
    run(4)
    oneSide(node("Settings"), spec & ": a dialog of " & $n & " buttons")
    open = false
    run(2)
setControlSizes(csTouch)
var shown = false
for (spec, x, y) in [("tabletop:240:20", 100, 100), ("book:320:20", 100, 100), ("book:320:20", 500, 100)]:
  simulateFold(spec)
  shown = false
  many = 3
  view = proc () =
    at(rect(x, y, 90, 40)):
      if button("Open"): shown = true
    bottomSheet(shown, "Share"): card()
  run(2)
  down(x + 20, y + 20)
  up(x + 20, y + 20)
  run(3)
  ticks += 1000
  run(3)
  check shown, "a sheet asked for"
  let r = sheetPlace()
  oneSide(r, spec & ": a sheet from below, asked for at " & $x)
  check (if spec[0] == 't': r.y >= 250 else: (r.x >= 330) == (x > 320)), "... in the half that asked for it, or the lower one"
  shown = false
  run(2)
setControlSizes(csDesktop)

# ---- a video -----------------------------------------------------------------------------------------------------

simulateFold("tabletop:240:20")
view = proc () = discard videoView("/no/such/film.mp4", height = -1, key = "film")
run(3)
let bar = node("Play in the system's player")
check bar.y >= 250 and bar.y < 300, "a video's controls right under the fold (" & $bar & ")"
check px(320, 245) == 0 and px(320, 460) == 0, "... black on the fold and under them"
simulateFold("")
run(3)
check node("Play in the system's player").y > 400, "no fold: at its foot"

echo "foldables: ", passed, " checks passed"
