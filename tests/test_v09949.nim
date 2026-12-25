## 0.99.49: a picture changed in part is drawn again wherever and however it is drawn -- straight,
## turned, over a mesh, a part of it, small, packed --, by the CPU and by the GPU; nothing is lit
## before the pointer has been in the window; in the newer looks a table's header and rows start in
## one line, the corners of a table, a chart, a tree are cut in the color of what they are on (a
## card too, in the dark), a letter is underlined only while Alt is held, a slider has no marks, a
## scroll bar is within the frame of what it scrolls, its thumb as long as the part in view; right to
## left a check mark is not turned round and Lumen's bar is at a row's start.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, unicode]
import retroui
import retroui/[records, richedit]
from retroui/gfx import redrawTimed, drawingMemory
import retroui/uirelays/[eglload, input, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- a picture changed in part -------------------------------------------------------------------------

let pic = newBitmap(64, 48, 0xFFFF0000'u32)
changed(pic)
let big = newBitmap(1200, 900, 0xFFFF0000'u32)       # (drawn small: its smaller copy)
changed(big)
let packed = packedBitmap(64, 48, bfRgb565)
var how = 0
const ways = ["straight", "with round corners", "tinted", "a disc", "faded", "turned by nothing", "turned",
              "a part of it", "over a mesh", "small", "packed", "packed, turned"]
proc pictures() =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  case how
  of 0: drawBitmap(rect(10, 10, 64, 48), pic)
  of 1: drawBitmap(rect(10, 10, 64, 48), pic, 8.0)
  of 2: drawBitmap(rect(10, 10, 64, 48), pic, color(255, 255, 255), 255)
  of 3: drawBitmapRound(pic, 42, 34, 24)
  of 4: drawBitmapFaded(rect(10, 10, 64, 48), pic, 200)
  of 5: drawBitmapTurned(pic, 42, 34, 64, 48)
  of 6: drawBitmapTurned(pic, 42, 34, 64, 48, 0.3)
  of 7: drawBitmapPart(pic, rect(16, 12, 32, 24), 42, 34, 64, 48)
  of 8: drawBitmapMesh(pic, 1, 1, [(10.0, 10.0), (74.0, 10.0), (10.0, 58.0), (74.0, 58.0)])
  of 9: drawBitmap(rect(10, 10, 64, 48), big)
  of 10: drawBitmap(rect(10, 10, 64, 48), packed)
  else: drawBitmapTurned(packed, 42, 34, 64, 48, 0.3)

view = pictures
fakeDriver()
var sent = 0                      # (pieces of the window given to the screen)
let blit = drawRelays.blitRGBA
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool =
  inc sent
  blit(p, w, h, dst, f)
startApp("0.99.49", W, H)
if directGpu: setGpuMode(gmCpu)

proc paint(b: Bitmap; r: Rect; ink: uint32) =
  if b.format == bfRgb565:
    let v = if ink == 0xFF0000FF'u32: 0x001F'u32 else: 0xF800'u32
    for y in r.y ..< r.y + r.h:
      for x in r.x ..< r.x + r.w:
        b.packed[2 * (y * b.w + x)] = byte(v and 255)
        b.packed[2 * (y * b.w + x) + 1] = byte(v shr 8)
  else:
    for y in r.y ..< r.y + r.h:
      for x in r.x ..< r.x + r.w: b.px[y * b.w + x] = ink

proc changedInPart(shot: proc (): seq[uint32]; by: string) =
  for i in 0 .. ways.high:
    how = i
    let b = (if i == 9: big elif i >= 10: packed else: pic)
    paint(b, rect(0, 0, b.w, b.h), 0xFFFF0000'u32)
    changed(b)
    invalidate()
    run(3)
    let before = shot()[34 * W + 42] and 0xFFFFFF'u32
    let r = rect(b.w * 20 div 64, b.h * 16 div 48, b.w * 24 div 64, b.h * 16 div 48)
    paint(b, r, 0xFF0000FF'u32)
    changed(b, r)
    run(3)
    let after = shot()[34 * W + 42] and 0xFFFFFF'u32
    check (before shr 16) > 180 and (before and 255) < 90 and (after and 255) > 180 and (after shr 16) < 90,
          by & ", " & ways[i] & ": its changed part is drawn (" & toHex(before, 6) & " " & toHex(after, 6) & ")"

changedInPart(proc (): seq[uint32] = pixels, "the CPU")

# (a sheet of sprites: a change in another part of the sheet draws no sprite again)
how = 7
paint(pic, rect(0, 0, 64, 48), 0xFFFF0000'u32)
changed(pic)
invalidate()
run(3)
let was = sent
paint(pic, rect(56, 40, 6, 6), 0xFF0000FF'u32)
changed(pic, rect(56, 40, 6, 6))
run(2)
check sent == was, "a part the sprite does not show changed: nothing is sent to the screen"

# ---- nothing under the pointer until it comes -----------------------------------------------------------

const Looks = [lookClassic, lookGlass, lookGloss, lookHarmony, lookWeb, lookLumen]
proc look(l: UiLook; dark = false) =
  uiLook = l
  ui.theme = if dark: lookSchemes(l).dark else: lookSchemes(l).light

var menuAt: Rect
view = proc () =
  menubar:
    menu "&File":
      discard menuItem("&Open")
    menu "&View":
      discard menuItem("&Large")
  menuAt = rect(0, 0, 60, ui.barY)
  label "The page"
proc shot(r: Rect): seq[uint32] =
  for y in r.y ..< r.y + r.h:
    for x in r.x ..< r.x + r.w: result.add px(x, y)
for l in Looks:
  look(l)
  invalidate()
  run(3)
  let atStart = shot(menuAt)
  move(300, 300)
  run(3)
  check shot(menuAt) == atStart, $l & ": the first menu is as it is with the pointer elsewhere"
  move(OutsideWindow, OutsideWindow)       # (as the driver says it left)
  run(2)

# ---- the letters while Alt is held -----------------------------------------------------------------------

proc alt(isDown: bool) =
  queue.add Event(kind: (if isDown: KeyDownEvent else: KeyUpEvent), key: KeyNone,
                  mods: (if isDown: {AltPressed} else: {}), hasMods: true)
var pressed = 0
view = proc () =
  if button("&Save"): inc pressed
  label "The page"
for l in Looks:
  look(l)
  invalidate()
  run(3)
  let rest = pixels
  let shownAtRest = lettersShown()
  alt(true)
  run(2)
  let held = pixels
  check lettersShown() and (held == rest) == (l == lookClassic) and shownAtRest == (l == lookClassic),
        $l & ": " & (if l == lookClassic: "its letters always underlined" else: "a letter underlined while Alt is held")
  alt(false)
  run(3)
  check pixels == rest, $l & ": Alt let go, as before"
let pressedWas = pressed
queue.add Event(kind: KeyDownEvent, key: KeyS, mods: {AltPressed}, hasMods: true)
run(2)
check pressed == pressedWas + 1, "Alt+S presses it, in the newer looks too"
queue.add Event(kind: KeyUpEvent, key: KeyS, mods: {}, hasMods: true)
run(2)
accessLetters = alAlways
look(lookHarmony)
run(2)
check lettersShown(), "accessLetters = alAlways: always, in every look"
accessLetters = alAuto

# ---- a table's header over its rows, its corners ----------------------------------------------------------

type Line = object
  item, more: string
  price: int
var
  lines = @[Line(item: "HHH", more: "HHH", price: 1000), Line(item: "HHH", more: "HHH", price: 1000)]
  sel = 1
  tab = 0
  cols = @[column("HHH", 120), column("HHH", 120), numberColumn("1000", 120)]
  table, sheet: Rect
view = proc () =
  tabs tab, ["One", "Two"]:
    grid(cols, 2, proc (r, c: int): string = (if c == 2: "1000" else: "HHH"), sel, height = 5)
    table = ui.lastRect
    chart("", chBar, ["a", "b"], [series("s", [2.0, 3.0])], height = 120)
    sheet = ui.lastRect
proc inkIn(r: Rect; back: uint32; far: int): tuple[a, b: int] =
  ## (the first and the last column of `r` with ink `far` from `back`)
  result = (-1, -1)
  for x in r.x ..< r.x + r.w:
    for y in r.y ..< r.y + r.h:
      let p = px(x, y)
      var d = 0
      for k in [0, 8, 16]: d = max(d, abs(int((p shr k) and 255) - int((back shr k) and 255)))
      if d > far:
        if result.a < 0: result.a = x
        result.b = x
        break
move(OutsideWindow, OutsideWindow)
for l in Looks:
  for dark in [false, true]:
    look(l, dark)
    invalidate()
    run(4)
    let hdrH = (block:                       # (the header's height: down to its line)
      var y = table.y + 12
      while px(table.x + 60, y) == px(table.x + 60, y + 1) and y < table.y + 60: inc y
      y - table.y)
    let rowY = table.y + hdrH + (if l == lookLumen: 10 else: 4)
    let name = $l & (if dark: ", dark" else: "")
    for c in 0 .. 2:
      let hx = rect(table.x + 2 + c * dp(120), table.y + 5, dp(120) - 8, hdrH - 9)
      let bx = rect(table.x + 2 + c * dp(120), rowY + 2, dp(120) - 8, 10)
      let h = inkIn(hx, px(table.x + dp(120) div 2 + 4, table.y + 5), 60)
      let b = inkIn(bx, px(table.x + dp(120) div 2 + 4, rowY + 2), 60)
      check h.a > 0 and b.a > 0 and abs((if c == 2: h.b - b.b else: h.a - b.a)) <= 1,
            name & ": column " & $(c + 1) & "'s title and words in one line (" & $h & " " & $b & ")"
    for (r, what) in [(table, "table"), (sheet, "chart")]:
      # (its corner's pixel is the color it is on, as 2 pixels out of it)
      let cut = px(r.x, r.y) == px(r.x - 2, r.y - 2)
      check cut == (l != lookClassic), name & ": a " & what & "'s corner is " &
            (if l == lookClassic: "3.1's, square" else: "cut in the color it is on")

# (Lumen's chosen row: the accent's bar stands clear of the words)
look(lookLumen)
invalidate()
run(3)
block:
  var y = table.y + 2
  let ac = accentColor()
  let accent = uint32(ac.r) shl 16 or uint32(ac.g) shl 8 or uint32(ac.b)
  var bar = (-1, -1)
  while y < table.y + table.h and bar[0] < 0:
    for x in table.x ..< table.x + 20:
      if px(x, y) == accent:
        if bar[0] < 0: bar[0] = x
        bar[1] = x
    inc y
  check bar[0] > 0 and bar[1] + 2 < table.x + dp(10), "Lumen: the chosen row's bar before its words (" & $bar & ")"

# ---- a slider's marks ------------------------------------------------------------------------------------

var volume = 40
var slid: Rect
view = proc () =
  slider(volume, 0, 100)
  slid = ui.lastRect
for l in Looks:
  look(l)
  check sliderTicks(-1) == (if l == lookClassic: 10 else: 0) and sliderTicks(4) == 4,
        $l & ": " & (if l == lookClassic: "ten marks" else: "no marks") & " unless asked for"
look(lookClassic)
view = pictures
how = 0

# ---- a scroll bar within its frame ----------------------------------------------------------------------

var
  boxes: array[7, Rect]
  names: seq[string]
  picks = newSeq[bool](30)
  picked = newSeq[bool](30)
  at, prop, icon = 0
  words = repeat("a line of it\n", 30)
  doc = richFromHtml(repeat("<p>a line</p>", 30))
  props: seq[Prop]
  open = true
  node = ""
  col1 = @[column("Name", 100)]
for i in 0 ..< 30:
  names.add "Item " & $i
  props.add intProp("Prop " & $i, i)
const Whats = ["a list", "a check list", "a text area", "a table", "icons", "properties", "rich text"]
view = proc () =
  discard button("&First")               # (it has the keys: no ring round what follows)
  row([-1, -1]):
    col:
      listbox(names, at, rows = 4); boxes[0] = ui.lastRect
      checkList(names, picks, rows = 4); boxes[1] = ui.lastRect
      editArea(words, lines = 5); boxes[2] = ui.lastRect
      discard richEdit(doc, height = 90); boxes[6] = ui.lastRect
    col:
      grid(col1, 30, proc (r, c: int): string = names[r], at, height = 3); boxes[3] = ui.lastRect
      iconView(30, proc (i: int): string = names[i], proc (i: int; r: Rect) = discard, icon, picked, height = 100)
      boxes[4] = ui.lastRect
      discard propertyGrid(props, prop, height = 90, help = false); boxes[5] = ui.lastRect
proc apart(a, b: uint32): int =
  for k in [0, 8, 16]: result = max(result, abs(int((a shr k) and 255) - int((b shr k) and 255)))
at = 1
for l in Looks:
  look(l, dark = l != lookClassic)
  invalidate()
  run(4)
  for i, r in boxes:
    if r.y + r.h > H: continue          # (Lumen's rows are taller: the last is out of the window)
    let lane = rect(r.x + r.w - SbW, r.y, SbW, r.h)
    # (its foot, where the thumb is not: the face's own color, no strip, no window behind it)
    let y = r.y + r.h - SbW - dp(8)
    var strip = 0
    for x in lane.x + 2 ..< lane.x + lane.w - 3:
      if px(x, y) != px(r.x + r.w - SbW - dp(12), y) and i notin {0, 3}: inc strip
    # (its corner past the bar: what it is on -- a list's soft shadow over it --, not its face)
    let corner = px(r.x + r.w - 1, r.y)
    let on = px(r.x + r.w + 1, r.y - 2)
    let (left, right) = (px(r.x, r.y + r.h div 2), px(r.x + r.w - 1, r.y + r.h div 2))
    let cut = if l == lookClassic: corner == on
              else: apart(corner, on) <= apart(corner, px(r.x + r.w - SbW - dp(12), y)) and
                    apart(left, right) <= 12
    if l == lookClassic: check not cut, "Classic: " & Whats[i] & " has 3.1's bar on its edge"
    else:
      check strip == 0, $l & ": the bar of " & Whats[i] & " is on its face"
      check cut, $l & ": the frame of " & Whats[i] & " goes round its bar (" & toHex(corner, 6) & " on " &
            toHex(on, 6) & ", " & toHex(left, 6) & " and " & toHex(right, 6) & ")"
    var thumb = 0
    let mid = lane.x + lane.w div 2
    for yy in r.y + SbW ..< r.y + r.h - SbW:
      # (3.1's track is dithered: its thumb is where a row of it is one color)
      if l == lookClassic: thumb += ord(px(mid, yy) == px(mid + 1, yy))
      elif px(mid, yy) != px(mid, y) or px(mid - 1, yy) != px(mid - 1, y): inc thumb   # (Lumen's a line)
    check thumb >= dp(12), $l & ": the thumb of " & Whats[i] & " is seen (" & $thumb & ")"
# (the thumb: 3.1's a square; as long as the part in view in the newer looks; dragged to the end, the end)
proc thumbOf(n: int): int =
  names.setLen(n)
  for i in 0 ..< n: names[i] = "Item " & $i
  picks.setLen(n)
  invalidate()
  run(4)
  let r = boxes[1]
  let x = r.x + r.w - SbW + SbW div 2
  for yy in r.y + SbW ..< r.y + r.h - SbW:
    if uiLook == lookClassic: result += ord(px(x, yy) == px(x + 1, yy))
    elif px(x, yy) != px(r.x + r.w - SbW + 2, yy) or px(x - 1, yy) != px(r.x + r.w - SbW + 2, yy): inc result
view = proc () =
  checkList(names, picks, rows = 10); boxes[1] = ui.lastRect
look(lookClassic)
let square = (thumbOf(200), thumbOf(20))
check square[0] == square[1], "Classic: the thumb is 3.1's, whatever it scrolls"
for l in Looks[1 .. ^1]:
  look(l)
  let (few, many) = (thumbOf(20), thumbOf(200))
  check few > 2 * many and few > boxes[1].h div 4, $l & ": the thumb is as long as the part in view (" & $few & ", " & $many & ")"
  let r = boxes[1]
  let (x, y) = (r.x + r.w - SbW + SbW div 2, r.y + SbW + 6)
  let before = pixels
  move(x, y)
  down(x, y)
  run(2)
  move(x, r.y + r.h - 2)
  run(2)
  up(x, r.y + r.h - 2)
  move(OutsideWindow, OutsideWindow)
  run(3)
  check pixels != before and (px(x, r.y + r.h - SbW - 6) != px(x, r.y + SbW + 6) or
                              px(x - 1, r.y + r.h - SbW - 6) != px(x - 1, r.y + SbW + 6)),
        $l & ": the thumb dragged to the end"

# ---- right to left --------------------------------------------------------------------------------------

var
  paid = true
  tickAt, listAt, wordsAt, richAt: Rect
view = proc () =
  discard button("&First")
  checkbox("Paid", paid); tickAt = ui.lastRect
  listbox(names, at, rows = 4); listAt = ui.lastRect
  editArea(words, lines = 4); wordsAt = ui.lastRect
  discard richEdit(doc, height = 80); richAt = ui.lastRect
names.setLen(0)
for i in 0 ..< 30: names.add "Item " & $i
at = 1
for l in Looks:
  look(l, dark = l != lookClassic)
  var ticks: array[2, seq[uint32]]
  for way in 0 .. 1:
    setRightToLeft(way == 1)
    invalidate()
    run(6)
    let k = checkSize()
    let q = onScreenRect(rect(tickAt.x, tickAt.y + (tickAt.h - k) div 2, k, k))
    ticks[way] = shot(q)
  check ticks[0] == ticks[1], $l & ": a check mark is the same right to left"
  for (r0, what) in [(wordsAt, "text area"), (richAt, "rich text")]:
    let r = onScreenRect(r0)
    if r.y + r.h > H: continue
    # (its scroll bar at its left end, its frame where its place is)
    let y = r.y + r.h div 2
    check px(r.x, y) != px(r.x - 2, y) and px(r.x + r.w - 1, y) != px(r.x + r.w + 1, y),
          $l & ": the frame of a " & what & " is where its place is, right to left"
    var thumb = 0
    for yy in r.y + SbW ..< r.y + r.h - SbW:
      if l == lookClassic: thumb += ord(px(r.x + SbW div 2, yy) == px(r.x + SbW div 2 + 1, yy))
      else: thumb += ord(px(r.x + SbW div 2, yy) != px(r.x + 3, yy) or px(r.x + SbW div 2 + 1, yy) != px(r.x + 3, yy))
    check thumb >= dp(8), $l & ": its scroll bar at its left end"
  if l == lookLumen:
    let r = onScreenRect(listAt)
    var left, right = 0
    let c = lumenAccent()
    let bar = (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)
    for x in 2 ..< dp(12):
      for yy in r.y ..< r.y + r.h:
        let (a, b) = (px(r.x + SbW + x, yy), px(r.x + r.w - 1 - x, yy))
        if a == bar: inc left
        if b == bar: inc right
    check right > 20 and left == 0, "Lumen: the chosen row's bar is at its start, the right (" & $left & ", " & $right & ")"
setRightToLeft(false)
run(2)

# ---- a finger's way to the glass, on a screen that rests at 60 Hz (Ramsa TV's 1) -------------------------

import std/[monotimes, times]
type Tablet = object                     # (its screen: 60 Hz at rest, 120 once a finger moves)
  taken: float                           # (the refresh the last frame was taken for)
proc glassOf(t: var Tablet; ready, beat: float): float =
  var v = beat * float(int((ready + 0.5) / beat) + 1)
  if v <= t.taken + beat * 0.5: v = t.taken + beat
  t.taken = v
  v + 3
proc moment(ms: float): MonoTime = MonoTime() + initDuration(nanoseconds = int64(ms * 1e6) + 1)
proc tablet(work: float; queue: int; fingers: int; late, pace: bool): tuple[ls: LateStart; gp: GlassPace; sure: int; most: float] =
  ## `fingers` drags of 40 frames whose work is `work` ms, `queue` frames waiting from their first; `sure`:
  ## the finger a verdict came with; `most`: what the last one's frames took to the glass, the median.
  var t: Tablet
  result = (LateStart(), GlassPace(), -1, 0.0)
  var now = 1000.0
  for f in 0 ..< fingers:
    now += 1500
    for hz in [60.0, 120.0]:                   # (the rate changes under every finger)
      let beat = 1000 / hz
      now = beat * float(int(now / beat) + 1)
      if hz == 60 and late: result.ls.pressed(true, beat)
      var outs: seq[float]
      if hz == 120: t.taken = now + beat * float(queue - 1)
      for k in 0 ..< (if hz == 60: 5 else: 40):
        if pace and result.gp.due(beat):
          now += beat * float(result.gp.toHold)
          result.gp.held(moment(now))
        if late and hz == 120 and k == 0: result.ls.pressed(true, beat)
        result.ls.cost(int64(work * 1000))
        let isLate = late and result.ls.now
        let begin = if isLate: now + beat - float(result.ls.leadUs) / 1000 else: now + 0.3
        let given = begin + work
        let glass = t.glassOf(given + 0.6, beat)
        if late: result.ls.onGlass(glass - begin + 2, glass - now, beat, isLate)
        result.gp.note(glass - given, moment(given))
        if k > 20: outs.add glass - given
        now += beat
      if outs.len > 0: result.most = outs[outs.len div 2]
    let v = if late: result.ls.verdict else: result.gp.verdict
    if result.sure < 0 and v != pvTrying: result.sure = f + 1
block:
  let quick = tablet(1.0, 0, 6, true, false)
  check quick.ls.verdict == pvKept and quick.sure in 1 .. 3,
        "a late start on a tablet that changes its rate under each finger: its verdict with finger " & $quick.sure
  let slow = tablet(5.0, 0, 6, true, false)
  check slow.ls.held == 0 and slow.ls.lateWhy == lwNoRoom,
        "5 ms of work at 120 Hz: no room for a late start, and it says so (" & $slow.ls.leadUs & " us of " & $slow.ls.roomUs & ")"
  let queued = tablet(3.0, 3, 8, false, true)
  let asIs = tablet(3.0, 3, 8, false, false)
  check queued.gp.verdict == pvKept and queued.sure == 1 and queued.gp.holds == 8,
        "two frames waiting from each finger's first: held once a finger, proven with the first (" & $queued.gp.holds & ")"
  check queued.most < asIs.most - 12, "... and its frames on the glass two refreshes sooner (" &
        formatFloat(queued.most, ffDecimal, 1) & " ms, " & formatFloat(asIs.most, ffDecimal, 1) & " without)"
  var blind: LateStart
  for f in 0 ..< 20: blind.pressed(false, 1000 / 120)
  check not blind.now and blind.lateWhy == lwNoGlass, "a system that does not tell the glass's times: off"
  blind.asked = true
  blind.pressed(false, 1000 / 120)
  check blind.now, "... on where it was asked for by its own name"

# ---- letters a run had to make, made ahead in the next (Ramsa TV's 6) ------------------------------------

import retroui/[frameprof, jobs]
var opened = false
view = proc () =
  if opened:
    label "A page seen for the first time: 0123456789", 1.7, bold = true
    label "Its smaller words, in a size of their own", 0.8
  else: label "Home"
look(lookGlass)
run(4)
startFrameReport()
let wasLearning = learnLetters
setLearnLetters(true)
proc glyphsMade(): int =
  ## (how many glyphs the frames so far had to make)
  for f in lastFrames():
    for c in f.counters:
      if c.name == "CPU glyphs rendered": result += int(c.value)
let before0 = glyphsMade()
opened = true
run(3)
let firstTime = glyphsMade() - before0
let learnt = lettersText()
check firstTime > 40 and lettersLearnt().new >= firstTime, "a page's first frame made " & $firstTime &
      " glyphs, noted: " & $lettersLearnt().new
# (the next run: the glyphs forgotten, the file read, made while nothing moves)
opened = false
dropDrawingCaches()
run(2)
lettersFrom(learnt)
check lettersWaiting() == lettersLearnt().known, "the last run's read back"
var looks9 = 0
while lettersWaiting() > 0 and looks9 < 500:
  discard prepareLetters(4.0)
  inc looks9
let made = glyphsMade()
opened = true
run(3)
check glyphsMade() == made, "... made while nothing moved: the page's first frame has none to make (" & $looks9 & " looks)"
lettersFrom("RNLT1")
lettersFrom("not a file of letters")
lettersFrom(learnt[0 .. ^3])
check lettersWaiting() > 0, "a file cut short: what it has"
setLearnLetters(wasLearning)

# ---- an ended job's leavings, let go while nothing moves (Ramsa TV's 3) ------------------------------------

type Held = object
  on: bool
var letGo = 0
proc `=destroy`(h: var Held) =
  if h.on: inc letGo
view = proc () = label "Home"
block:
  proc ask() =
    discard job(proc (): seq[ref Held] =
      for i in 0 ..< 20: result.add (ref Held)(on: true))
  ask()
  var n = 0
  while jobsRunning() > 0 and n < 2000:
    noteMotion()                      # (something moves)
    run(1)
    os.sleep(1)
    inc n
  check jobsRunning() == 0 and letGo == 0, "a job whose value nobody holds ended while a page moved: not freed in that frame"
  os.sleep(200)
  for i in 0 ..< 200:
    run(1)
    os.sleep(2)
    if letGo > 0: break
  check letGo == 20, "... let go once nothing moves (" & $letGo & ")"
stopFrameReport()

# ---- what shimmers takes no more room (Jamra's 7) ---------------------------------------------------------

view = proc () =
  skeletonRows(4)
  busyState("Loading...", h = 120)
look(lookGlass)
run(3)
proc frameBytes(): int64 =
  for (what, bytes) in drawingMemory():
    if what == "frame's commands and shapes": return bytes
block:
  # (a page that waits, nothing else moving: drawn again by the time alone)
  let t0 = ui.now
  var n = 0
  for k in 1 .. 20:
    if redrawTimed(t0 + k * 33): inc n
  let early = frameBytes()
  for k in 21 .. 2000:
    if redrawTimed(t0 + k * 33): inc n
  check n == 2000 and frameBytes() == early, "a placeholder left shimmering for a minute: no more memory (" &
        $(early div 1024) & " KB, then " & $(frameBytes() div 1024) & ")"

# ---- Jamra's six ------------------------------------------------------------------------------------------

import retroui/threadrow
import retroui/uirelays/access
var
  rowR, headR, metaR, emptyR: Rect
  lineOf = 0
  foldSeen = 0
  webOpen = true
  pages = 2
  wentBack = 0
# (an empty list: on the page in the newer looks, in its box in Classic)
view = proc () =
  emptyState("", "Nothing here yet", h = 200)
  emptyR = ui.lastRect
for l in Looks:
  look(l)
  invalidate()
  run(3)
  let edge = px(8, 60)
  var boxed = false
  for x in 4 ..< 20:
    if px(x, 60) != px(3, 60): boxed = true
  check boxed == (l == lookClassic), $l & ": an empty list is " & (if l == lookClassic: "3.1's box" else: "words on the page, no box")
# (the unread dot level with the line it is asked beside)
view = proc () =
  let h = feedRow("a", unread = true, unreadLine = lineOf):
    row:
      label("example.com", 0.7)
      metaR = ui.lastRect
      discard toolButton("x", "Close")
    label("A headline")
    headR = ui.lastRect
  rowR = h.r
proc dotMid(): float =
  ## (the middle of what is in the row's margin)
  var a, b = -1
  for y in rowR.y ..< rowR.y + rowR.h - 2:
    for x in rowR.x + 2 ..< metaR.x - 3:
      if apart(px(x, y), px(rowR.x + 2, rowR.y + 3)) > 40:
        if a < 0: a = y
        b = y
  float(a + b) / 2
for l in [lookGlass, lookHarmony, lookWeb]:
  look(l)
  lineOf = 0
  invalidate()
  run(4)
  let mid = float(metaR.y) + float(metaR.h) / 2
  check abs(dotMid() - mid) <= 2, $l & ": the unread dot is level with the small words (" & $dotMid() & ", " & $mid & ")"
  lineOf = 1
  run(3)
  let mid2 = float(headR.y) + float(headR.h) / 2
  check abs(dotMid() - mid2) <= 2, $l & ": ... or with the headline (" & $dotMid() & ", " & $mid2 & ")"
# (a tool button's name)
accessKeep = true
view = proc () =
  discard toolButton("Downloaded", "The discussions kept on this device")
  discard toolButton("\uF0C7", "Save")
look(lookGlass)
run(4)
block:
  var named = (false, false)
  for n in accessLast:
    if n.name == "Downloaded" and n.help == "The discussions kept on this device": named[0] = true
    if n.name == "Save": named[1] = true
  check named == (true, true), "a tool button with a word is named by it, its tip beside; one with a glyph by its tip"
accessKeep = false
# (Back and Esc in the page first, then the card)
view = proc () =
  paneSheet(webOpen, "web"): label "The story"
  do:
    if backFirst(pages > 0):
      dec pages
      inc wentBack
    label "The page"
run(60)
for k in 1 .. 3:
  if k == 1: setTouchScreen(true)         # (a phone's Back is Esc on a touch screen)
  queue.add Event(kind: KeyDownEvent, key: KeyEsc, mods: {}, hasMods: true)
  for i in 0 ..< 40:
    run(1)
    os.sleep(10)
  if k < 3: check webOpen and wentBack == k, "Back (" & $k & "): the page's before, the card stays"
  else: check not webOpen and wentBack == 2 and ui.running, "... none before: the card closes, the app stays"
setTouchScreen(false)
# (a thread's fold mark: a finger 18 points below its middle folds)
var markAt = point(0, 0)
view = proc () =
  let t = threadRow("t1", 0, 0b10'u32, replies = 3):
    label "A reply"
  if t.fold: inc foldSeen
  markAt = point(t.r.x + dp(8), t.r.y + t.r.h)
ui.touch = true
setTouchScreen(true)
run(6)
block:
  down(markAt.x + 4, markAt.y + dp(18))
  run(2)
  up(markAt.x + 4, markAt.y + dp(18))
  run(3)
  check foldSeen == 1, "a thread's fold mark takes a finger 18 points below its middle"
setTouchScreen(false)
run(3)

# ---- text with no key before it (the website's 5) ----------------------------------------------------------
# (a phone's keyboard, an input method, an emoji panel: words put in at once, no key pressed)

proc putIn(s: string) =
  for ch in s.toRunes:
    var e = Event(kind: TextInputEvent)
    for i, c in $ch: e.text[i] = c
    queue.add e

block:
  var said = ""
  view = proc () = edit said
  ui.focus = 0
  run(3)
  let r = ui.lastRect
  down(r.x + 20, r.y + r.h div 2)
  run(1)
  up(r.x + 20, r.y + r.h div 2)
  run(2)
  putIn("\u0645\u0631\u062D\u0628\u0627")
  run(2)
  check said == "\u0645\u0631\u062D\u0628\u0627", "words put in with no key pressed (" & said & ")"
  # a shortcut's own letter is not text; what comes once it is let go is
  queue.add Event(kind: KeyDownEvent, key: KeyB, hasMods: true, mods: {CtrlPressed})
  putIn("b")
  run(2)
  check said == "\u0645\u0631\u062D\u0628\u0627", "the letter of a Ctrl+B is not typed"
  queue.add Event(kind: KeyUpEvent, key: KeyB, hasMods: true, mods: {CtrlPressed})
  queue.add Event(kind: KeyUpEvent, key: KeyNone, hasMods: true, mods: {})
  run(1)
  putIn("!")
  run(2)
  check said.endsWith("!"), "after it, what an input method puts in is"

# ---- boxes painted with one press ------------------------------------------------------------------------

block:
  var on = [false, false, true, false, false]
  var sw = [false, false, false]
  var many = @[false, true, false, false, false, false]
  var paid = @["0", "0", "1", "0", "0", "0"]
  var cols = @[column("Name", 90), checkColumn("Paid", 60)]
  var row = 0
  var at: array[5, Rect]
  var swAt: array[3, Rect]
  var list, table = Rect()
  var changes = 0
  view = proc () =
    for i in 0 ..< on.len:
      if checkbox("Box " & $i, on[i]): inc changes
      at[i] = ui.lastRect
    for i in 0 ..< sw.len:
      toggle("Switch " & $i, sw[i])
      swAt[i] = ui.lastRect
    checkList(["a", "b", "c", "d", "e", "f"], many, rows = 6)
    list = ui.lastRect
    let ev = grid(cols, 6, proc (r, c: int): string = (if c == 0: "Row " & $r else: paid[r]), row, height = 6)
    table = ui.lastRect
    if ev.toggled: paid[ev.row] = ev.text
  setTouchScreen(false)
  ui.touch = false
  run(4)
  proc mid(r: Rect): (int, int) = (r.x + 6, r.y + r.h div 2)
  # pressed on the first, dragged down over three in two leaps, let go
  down(mid(at[0])[0], mid(at[0])[1])
  run(1)
  check not on[0], "a press alone changes nothing until it is let go"
  move(mid(at[1])[0], mid(at[1])[1])
  run(2)
  check on[0] and on[1] and on[2], "dragged on to the next: both as the first becomes, and what is so already stays"
  move(mid(at[3])[0], mid(at[3])[1])
  run(2)
  up(mid(at[3])[0], mid(at[3])[1])
  run(3)
  check on == [true, true, true, true, false], "a quick drag passes none over (" & $on & ")"
  # back over the first and let go on it: it stays
  down(mid(at[1])[0], mid(at[1])[1])
  run(1)
  move(mid(at[0])[0], mid(at[0])[1])
  run(2)
  move(mid(at[1])[0], mid(at[1])[1])
  run(1)
  up(mid(at[1])[0], mid(at[1])[1])
  run(3)
  check on == [false, false, true, true, false], "dragged up and back, let go where it began: off once (" & $on & ")"
  down(mid(at[4])[0], mid(at[4])[1])
  run(1)
  up(mid(at[4])[0], mid(at[4])[1])
  run(3)
  check on[4] and on[3], "a click is a click"
  # switches: over their knobs
  down(mid(swAt[0])[0], mid(swAt[0])[1])
  run(1)
  move(mid(swAt[2])[0], mid(swAt[2])[1])
  run(2)
  up(mid(swAt[2])[0], mid(swAt[2])[1])
  run(3)
  check sw == [true, true, true], "switches too (" & $sw & ")"
  # a check list and a table's column
  let rowH = max(ItemH, 16)
  down(list.x + 10, list.y + 1 + rowH div 2)
  run(1)
  move(list.x + 10, list.y + 1 + 3 * rowH + rowH div 2)
  run(2)
  up(list.x + 10, list.y + 1 + 3 * rowH + rowH div 2)
  run(3)
  check many == @[true, true, true, true, false, false], "a check list's items (" & $many & ")"
  let line = ItemH + 2
  let top = table.y + 1 + ItemH + 4 + line div 2
  down(table.x + 120, top)
  run(1)
  move(table.x + 120, top + 4 * line)
  run(8)
  up(table.x + 120, top + 4 * line)
  run(3)
  check paid == @["1", "1", "1", "1", "1", "0"], "a table's check column, one `toggled` a frame (" & $paid & ")"

# ---- a menu round the pointer ------------------------------------------------------------------------------

block:
  var chosen = -1
  var asked = 0
  view = proc () =
    label "Page"
    let k = pieMenu("tools", ["North", "East", "South", "West"], off = {2})
    if k >= 0:
      chosen = k
      inc asked
  run(2)
  move(300, 200)
  run(1)
  openPieMenu("tools")
  run(2)
  move(345, 202)
  run(1)
  down(345, 202)
  run(1)
  up(345, 202)
  run(2)
  check chosen == 1 and asked == 1 and ui.popup == 0, "a click to its right takes East (" & $chosen & ")"
  # held, moved towards one, let go
  move(300, 200)
  run(1)
  down(300, 200)
  run(1)
  openPieMenu("tools")
  run(2)
  move(298, 160)
  run(2)
  up(298, 160)
  run(2)
  check chosen == 0 and asked == 2, "held and let go above: North"
  # the middle, one that is off, a number, an arrow, Esc
  openPieMenu("tools", 300, 200)
  run(2)
  down(302, 203)
  run(1)
  up(302, 203)
  run(2)
  check asked == 2 and ui.popup == 0, "a click in its middle: none"
  openPieMenu("tools", 300, 200)
  run(2)
  key(Key3)
  run(2)
  check asked == 2 and ui.popup != 0, "one that is off is not taken"
  key(Key4)
  run(2)
  check chosen == 3 and asked == 3 and ui.popup == 0, "its number"
  openPieMenu("tools", 300, 200)
  run(2)
  key(KeyUp)
  run(1)
  key(KeyEnter)
  run(2)
  check chosen == 0 and asked == 4, "an arrow and Enter"
  openPieMenu("tools", 2, 2)
  run(2)
  key(KeyEsc)
  run(2)
  check asked == 4 and ui.popup == 0, "Esc: none; in a corner it stays in the window"

# ---- a number dragged from one round number to the next ----------------------------------------------------

block:
  var v = 3.3
  var r = Rect()
  view = proc () =
    dragNumber(v, 0.1)
    r = ui.lastRect
  run(3)
  proc held(x: int; mods: set[Modifier]) =
    queue.add Event(kind: MouseMoveEvent, x: x, y: r.y + 5, hasMods: true, mods: mods)
    queue.add Event(kind: KeyDownEvent, key: KeyNone, hasMods: true, mods: mods)
  down(r.x + 10, r.y + 5)
  run(1)
  held(r.x + 24, {CtrlPressed})
  run(2)
  check v == 5.0, "Ctrl held: 3.3 and fourteen steps is 5, not 4.7 (" & $v & ")"
  held(r.x + 24, {})
  run(2)
  check abs(v - 4.7) < 1e-9, "without: 4.7"
  up(r.x + 24, r.y + 5)
  run(2)
  ui.mods = {}

# ---- a bare window from its first frame (the website's 4) ---------------------------------------------------

block:
  var at: seq[Rect]
  view = proc () =
    setBareWindow()
    label "First"
    at.add ui.lastRect
  setBareWindow(false)
  run(3)
  setBareWindow(false)
  at.setLen(0)
  run(3)
  check at.len > 0 and at[0].x == 0 and at[0].y == 0 and at[^1] == at[0],
        "setBareWindow first in the app's block: its first frame is laid at the window's edge " & $at[0]
  view = proc () = label "First"
  setBareWindow(false)
  run(3)

# ---- a screen reader's tree while a page moves (the website's 3) ------------------------------------------

block:
  var said = "Name"
  view = proc () =
    edit said
    for i in 0 ..< 120: label("Row " & $i)
  setAccessTree(true)
  run(8)
  let quiet = accessSends
  run(6)
  check accessSends == quiet, "a page that rests: its tree is not sent again"
  # a finger drags the page: sixty frames, each another tree
  ui.touch = true
  setTouchScreen(true)
  down(200, 300)
  run(1)
  let began = accessSends
  let t0 = getTicks()
  var frames = 0
  for i in 1 .. 60:
    move(200, 300 - i * 3)
    run(1)
    inc frames
  let spent = getTicks() - t0
  let during = accessSends - began
  check during <= 2 + spent div 1000 + spent div 120 and during * 4 < frames,
        "while it moves: " & $during & " trees for " & $frames & " frames in " & $spent & " ms"
  up(200, 120)
  let left = accessSends
  let until = getTicks() + 1500
  while getTicks() < until and accessSends == left: run(1)
  check accessSends > left, "once it is still, the tree is sent"
  run(30)
  let still = accessSends
  run(5)
  check accessSends == still, "... once"
  setTouchScreen(false)
  # what the reader waits for is not held back: the focus moved with the button held
  let f = accessSends
  ui.focus = 0
  run(1)
  key(KeyTab)
  run(1)
  check accessSends > f, "the focus moved: sent with that frame"
  setAccessTree(false)
  run(2)

# ---- the GPU's -----------------------------------------------------------------------------------------
# (last: the window is the GPU's from here on)

putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu and not egl.openOffscreen(W, H): echo "  (no OpenGL here: the GPU's not checked)"
else:
  eglload.current = egl
  if not directGpu:
    gpuRelays = GpuRelays(startGpu: proc (): bool = true, stopGpu: proc () = discard,
      swapGpu: proc (): bool = true,
      gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
      gpuIsEs: proc (): bool = true, gpuGeneration: proc (): int = 0, gpuReady: proc (): bool = true)
  setGpuMode(gmGpu)
  view = pictures
  invalidate()
  run(3)
  doAssert drawnWithGpu()
  changedInPart(proc (): seq[uint32] = gpuSnapshot(), "the GPU")

echo "test_v09949: ", passed, " checks passed"
