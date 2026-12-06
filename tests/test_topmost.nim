## A press goes to the control drawn on top (0.99.3): a button drawn over a tap area, a bar over a
## page, a button on a banner -- the one drawn last under the pointer takes it, not the first one
## that asked; a grayed one on top takes it from what is under it (nothing happens); a control of
## one's own (`takePressIn`) is on top or under as it is drawn; a part kept by `memo` keeps its
## controls on top; when the one on top is not drawn again, the press goes to the next frame's.
## A part asked first (`takePressIn`) inside a control asked after it is that control's part --
## a text box's handles, a divider between two lists -- and `hitOnTop` puts a part a container
## draws over its content (a window's size grip) on top again. A control asked before a bigger one
## it lies in -- half its size or less -- is that one's part and keeps its presses (0.99.4); one
## covered wholly by a control asked after it and not its part loses them, and that is said once
## where the cover was asked (`pressWarnings`) -- not with `whole = true`, nor in `covering`, nor
## when it is put on top again; `lastPress` says what took the last press.

import std/strutils
import retroui
import harness

fakeDriver()

var
  clicks: seq[string]
  onTop = true                  # (the button over the area is drawn)
  topEnabled = true
  ownOver = false               # (a control of one's own drawn over the button)
  inMemo = false
  partFirst = false             # (a part asked before the panel it lies in)
  gripAgain = false             # (a grip asked before the panel, said again after it)
  coverAfter = false            # (an area asked after a panel wholly in it, more than half its size)
  coverWhole = false            # (... asked with whole = true)
  bannerAfter = false           # (a banner asked after the button on it)
  scrimOver = false             # (a scrim asked after a panel, in `covering`)
  oldForm = false               # (`hover(r) and takePress()`, deprecated 0.99.4)
  coverId: Id

const area = rect(40, 40, 300, 200)     # (a video's tap area, a page)
const btn = rect(100, 100, 120, 40)     # (a button over it)

view = proc () =
  let a = interact(idOf("area"), area)
  if a.clicked: clicks.add "area"
  if onTop:
    if inMemo:
      memo("bar", (onTop, topEnabled)):
        let b = interact(idOf("button"), btn, enabled = topEnabled)
        if b.clicked: clicks.add "button"
    else:
      let b = interact(idOf("button"), btn, enabled = topEnabled)
      if b.clicked: clicks.add "button"
  if ownOver and takePressIn(rect(90, 90, 60, 60)): clicks.add "own"
  if partFirst:
    if takePressIn(rect(400, 300, 20, 20)): clicks.add "part"
  let gid = idOf("grip")
  if gripAgain:
    let g = interact(gid, rect(560, 420, 20, 20))
    if g.clicked: clicks.add "grip"
  if coverAfter or coverWhole:
    if interact(idOf("inner"), rect(430, 270, 120, 100)).clicked: clicks.add "inner"
    coverId = idOf("cover")
    if interact(coverId, rect(420, 260, 150, 120), whole = coverWhole).clicked: clicks.add "cover"
  if oldForm and hover(rect(10, 400, 40, 40)) and takePress(): clicks.add "old"
  if scrimOver:
    if interact(idOf("under"), rect(430, 270, 120, 100)).clicked: clicks.add "under"
    if covering(interact(idOf("scrim"), rect(420, 260, 150, 120))).clicked: clicks.add "scrim"
  if bannerAfter:
    if interact(idOf("small"), rect(450, 300, 40, 20)).clicked: clicks.add "small"
    if interact(idOf("banner"), rect(420, 260, 150, 120)).clicked: clicks.add "banner"
  if partFirst or gripAgain:
    let p = interact(idOf("panel"), rect(380, 240, 200, 200))
    if p.clicked: clicks.add "panel"
    if gripAgain: hitOnTop(gid, rect(560, 420, 20, 20))

startApp("topmost", W, H)
run(3)

proc tap(x, y: int): seq[string] =
  clicks.setLen(0)
  move(x, y)
  run(2)
  down(x, y)
  run()
  up(x, y)
  run(2)
  clicks

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed

check tap(150, 120) == @["button"], "the button over the area takes the press: " & $clicks
check tap(60, 60) == @["area"], "beside the button, the area: " & $clicks
topEnabled = false
run(2)
check tap(150, 120).len == 0, "a grayed button on top: nobody's (not the area's): " & $clicks
topEnabled = true
ownOver = true
run(2)
check tap(120, 110) == @["own"], "a control of one's own drawn over the button: " & $clicks
check tap(200, 120) == @["button"], "beside it, the button: " & $clicks
ownOver = false
inMemo = true
run(3)
check tap(150, 120) == @["button"], "a button kept by memo is still on top: " & $clicks
inMemo = false
run(2)
# (the button on top last frame is not drawn in the press's frame: the area, as before)
clicks.setLen(0)
move(150, 120)
run(2)
onTop = false
down(150, 120)
run()
up(150, 120)
run(2)
check clicks == @["area"], "the one on top gone: the press is the next one's: " & $clicks
partFirst = true
run(2)
check tap(410, 310) == @["part"], "a part asked before the panel it lies in: the part's: " & $clicks
check tap(500, 400) == @["panel"], "beside it, the panel's: " & $clicks
partFirst = false
gripAgain = true
run(2)
check tap(570, 430) == @["grip"], "a grip said again after the panel it is drawn over: the grip's: " & $clicks
check pressWarningsSaid().len == 0, "nothing said of a grip put on top again: " & $pressWarningsSaid()
gripAgain = false
bannerAfter = true
run(2)
check tap(460, 305) == @["small"] and tap(560, 360) == @["banner"] and pressWarningsSaid().len == 0,
      "a banner asked after the button on it: the button keeps its press, the banner beside it; nothing said"
bannerAfter = false
coverWhole = true
run(2)
check pressWarningsSaid().len == 0 and tap(460, 305) == @["inner"],
      "an area asked after a panel wholly in it with whole = true: nothing said, the panel's press"
coverWhole = false
coverAfter = true
run(2)
check tap(460, 305) == @["cover"], "without it, the area takes the panel's press (not a part: too big)"
check pressWarningsSaid().len == 1 and
      (not compileOption("stacktrace") or pressWarningsSaid()[0].startsWith("test_topmost.nim(")),
      "... and it is said once, where it was asked: " & $pressWarningsSaid()
check lastPress.id == coverId and lastPress.under == 1 and
      (not compileOption("stacktrace") or lastPress.site.startsWith("test_topmost.nim(")),
      "the last press: the area took it over one more, asked at " & lastPress.site
coverAfter = false
scrimOver = true
run(2)
check tap(460, 305) == @["scrim"] and pressWarningsSaid().len == 1,
      "a scrim asked after a panel in `covering`: its press, and nothing more said"
scrimOver = false
oldForm = true
run(2)
let saidBefore = pressWarningsSaid().len
check tap(20, 410) == @["old"] and pressWarningsSaid().len == saidBefore + 1 and
      (not compileOption("stacktrace") or pressWarningsSaid()[^1].startsWith("test_topmost.nim(")),
      "the old form still takes its press, and is said once, where: " & $pressWarningsSaid()
discard tap(20, 410)
check pressWarningsSaid().len == saidBefore + 1, "... once"
oldForm = false
echo "test_topmost: ", passed, " checks passed"
