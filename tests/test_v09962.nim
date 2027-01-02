## 0.99.62: a letter in its key's own frame, a modifier pressed alone, where two fingers are, a pan and a pinch that
## belong to what lies on top, a text area of a height and a font of its own, its letters under a point and words chosen
## in it from outside.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math, strutils]
import retroui, retroui/[tilemap, mapview]
import retroui/uirelays/input
from retroui/typeset import faceBytes, fSerif, fMono
from retroui/ttf import FontError
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc press(k: KeyCode; mods: set[Modifier] = {}) = queue.add Event(kind: KeyDownEvent, key: k, mods: mods, hasMods: true)
proc letGo(k: KeyCode; mods: set[Modifier] = {}) = queue.add Event(kind: KeyUpEvent, key: k, mods: mods, hasMods: true)
proc typed(s: string) =
  var e = Event(kind: TextInputEvent)
  for i, c in s: e.text[i] = c
  queue.add e

fakeDriver()
startApp("v09962", W, H)
template frames(n: int; body: untyped) =
  for _ in 1 .. n:
    doAssert beginFrame()
    body
    endFrame()
    ticks += 16

# ---- a letter and its key in one frame ------------------------------------------------------------------
block:
  frames 2: discard
  press KeyH; typed "h"
  press KeyI; typed "i"
  var seen: seq[(KeyCode, string)]
  frames 4:
    if ui.key != KeyNone or ui.typed.len > 0: seen.add (ui.key, ui.typed)
  check seen == @[(KeyH, "h"), (KeyI, "i")], "a letter comes in its key's own frame: " & $seen
  var words = ""
  frames 2: edit words, w = 200
  ui.focus = ui.lastId
  frames 1: edit words, w = 200
  press KeyA; typed "a"
  frames 1: edit words, w = 200
  check words == "a", "... in the text box after one frame, not two"
  # (the text of an emoji, of a word settled by a keyboard: all of it with its key)
  press KeyNone; typed "é"; typed "s"
  frames 1: edit words, w = 200
  check words == "aés", "... several letters of one key too: " & words

# ---- a modifier's own key -------------------------------------------------------------------------------
block:
  queue.add Event(kind: KeyDownEvent, modKey: modShiftRight, mods: {ShiftPressed}, hasMods: true)
  var down, up = modNone
  var held: set[ModKey]
  frames 1:
    down = ui.modKey
    held = ui.modKeysHeld
    doAssert ui.key == KeyNone
  check down == modShiftRight and held == {modShiftRight} and ui.mods == {ShiftPressed}, "the right Shift alone: said, held"
  queue.add Event(kind: KeyDownEvent, modKey: modShiftRight, mods: {ShiftPressed}, hasMods: true)
  frames 1: down = ui.modKey
  check down == modNone, "... not again while it is held"
  queue.add Event(kind: KeyUpEvent, modKey: modShiftRight, mods: {}, hasMods: true)
  frames 1:
    up = ui.modKeyUp
    held = ui.modKeysHeld
  check up == modShiftRight and held == {}, "... and let go"
  queue.add Event(kind: KeyDownEvent, modKey: modAlt, mods: {AltPressed}, hasMods: true)
  frames 1: discard
  queue.add Event(kind: WindowFocusLostEvent)
  frames 1: held = ui.modKeysHeld
  check held == {}, "the window left: none held"
  queue.add Event(kind: WindowFocusGainedEvent)
  queue.add Event(kind: KeyUpEvent, modKey: modAlt, mods: {}, hasMods: true)
  frames 2: discard

# ---- two fingers: where each is, and whose the pinch is -------------------------------------------------
proc pinch(ph: GesturePhase; a, b: (int, int); scale = 1.0; dx = 0.0; dy = 0.0) =
  queue.add Event(kind: GestureEvent, phase: ph, x: (a[0] + b[0]) div 2, y: (a[1] + b[1]) div 2, scale: scale.float32,
                  dx: dx.float32, dy: dy.float32,
                  fingers: [a[0].float32, a[1].float32, b[0].float32, b[1].float32])

block:
  pinch gsBegin, (100, 120), (200, 220)
  frames 1: discard
  check ui.gesturing and ui.fingers[0] == (100.0, 120.0) and ui.fingers[1] == (200.0, 220.0), "two fingers: each one's place"
  check ui.pinchFrom == point(150, 170), "... and where they came down"
  pinch gsChange, (90, 120), (230, 220), 1.1
  frames 1: discard
  check ui.fingers[1].x == 230 and ui.pinchFrom == point(150, 170), "... as they move"
  pinch gsEnd, (90, 120), (230, 220)
  frames 1: discard
  check not ui.gesturing, "... lifted"

block:
  # (Rate Monitor's 37: a card over a map, dragged and pinched, moved the map under it)
  var world = TileMapState(lat: 20, lon: 50, zoom: 4)
  let tiles = folderSource(getTempDir() / "no-such-tiles", maxZoom = 8)
  var atlas: MapState
  let over = rect(150, 200, 200, 150)
  template page(card: bool) =
    frames 1:
      tileMap(world, tiles, height = 400)
      if card:
        beginFloatCardAt(over, "chat")
        label "Chat"
        endFloatCard()
  for _ in 1 .. 4: page true
  template drag(x0, y0, x1, y1: int; card: bool) =
    queue.add Event(kind: MouseDownEvent, x: x0, y: y0, button: LeftButton, clicks: 1)
    page card
    for k in 1 .. 6:
      queue.add Event(kind: MouseMoveEvent, x: x0 + (x1 - x0) * k div 6, y: y0 + (y1 - y0) * k div 6)
      page card
    queue.add Event(kind: MouseUpEvent, x: x1, y: y1, button: LeftButton)
    page card
    for _ in 1 .. 30: page card
  setTouchScreen(true)
  for _ in 1 .. 3: page true
  template where(): untyped = (world.lat, world.lon, world.zoom)
  let w0 = where()
  drag 250, 280, 250, 220, true
  check where() == w0, "a finger's drag on the card: the map under it stays"
  pinch gsBegin, (200, 250), (300, 300); page true
  pinch gsChange, (180, 240), (320, 310), 1.6, 0, 0; page true
  pinch gsEnd, (180, 240), (320, 310); page true
  check where() == w0, "... a pinch on it too"
  drag 80, 120, 140, 160, true
  check where() != w0, "beside the card the map moves as ever"
  let w1 = where()
  pinch gsBegin, (60, 100), (120, 160); page true
  pinch gsChange, (40, 80), (140, 180), 1.6, 0, 0; page true
  pinch gsEnd, (40, 80), (140, 180); page true
  check world.zoom > w1[2] + 0.3, "... and is pinched"
  # (two fingers that came down on the card and whose middle leaves it: the card's still)
  let w2 = where()
  pinch gsBegin, (200, 250), (300, 300); page true
  pinch gsChange, (40, 80), (140, 180), 1.6, 0, 0; page true
  pinch gsEnd, (40, 80), (140, 180); page true
  check where() == w2, "... a pinch begun on the card is the card's, wherever it goes"
  template worldPage() =
    frames 1: mapView(atlas, height = 400)
  for _ in 1 .. 3: worldPage()
  let z0 = atlas.zoom
  pinch gsBegin, (200, 200), (300, 260); worldPage()
  pinch gsChange, (150, 180), (350, 280), 2.0, 0, 0; worldPage()
  pinch gsEnd, (150, 180), (350, 280); worldPage()
  check atlas.zoom > z0 * 1.8, "the world's map is zoomed by two fingers"
  setTouchScreen(false)

# ---- the text area --------------------------------------------------------------------------------------
block:
  var words = "First line\nA second, rather longer line that goes on and wraps at the words of it\nعربي\nLast"
  frames 2: editArea words, w = 220, h = 90
  check ui.lastRect.h == 90, "a text area as tall as it is told"
  let id = ui.lastId
  frames 1:
    editArea words, w = 220, h = 90
    let r = ui.lastRect
    doAssert editLetterAt(words, r.x - 50, r.y - 50) == 0
    for at in [0, 3, 10, 11, 20, 40]:
      let p = editLetterPlace(words, at)
      doAssert p.h > 0
      let back = editLetterAt(words, p.x, p.y + p.h div 2)
      doAssert back == at, $at & " came back as " & $back
  check true, "the letter under a point, and where a letter is: each says the other"
  # (a click far along a line: its letter, not some letters before it; in a word of Arabic too)
  for line in ["The quick brown fox jumps over the lazy dog, 0123456789, and il, ill, illicit",
               "الخط العربي يجلس على السطر كما يجلس الخط اللاتيني"]:
    var one = line
    frames 1:
      edit one, w = 620
      var i = 0
      while i <= one.len:
        let p = editLetterPlace(one, i)
        let back = editLetterAt(one, p.x, p.y)
        let there = editLetterPlace(one, back)
        doAssert abs(there.x - p.x) <= 1, $i & " at " & $p.x & " came back as " & $back & " at " & $there.x
        inc i
        while i < one.len and (one[i].uint8 and 0xC0) == 0x80: inc i
  check true, "... all along a line, in Arabic too"
  let arab = words.find("عربي")
  selectInEdit(id, arab, arab + 4)
  frames 2: editArea words, w = 220, h = 90
  check editSelection(id) == (arab, arab + 4) and ui.focus == id, "words chosen from outside"
  frames 1:
    editArea words, w = 220, h = 90
    let p = editLetterPlace(words, arab + 4)
    doAssert p.y >= ui.lastRect.y and p.y + p.h <= ui.lastRect.y + ui.lastRect.h, $p & " in " & $ui.lastRect
  check true, "... and brought into sight"
  press KeyX; typed "X"
  frames 1: editArea words, w = 220, h = 90
  check "عر" notin words and "X" in words, "... typed over"
  selectInEdit(id, arab + 1000, 1)
  words = "né"
  frames 2: editArea words, w = 220, h = 90
  check editSelection(id) == (3, 1), "past the end: its end; with its text set in the same frame: as asked"
  selectInEdit(id, 2, 2)
  frames 1: editArea words, w = 220, h = 90
  check editSelection(id) == (1, 1), "... and never in the middle of a letter"

# ---- a font of the app's own -----------------------------------------------------------------------------
block:
  check appFont("serif") == 0, "no such font yet"
  let serif = faceBytes(fSerif)
  let mono = faceBytes(fMono)
  let n = appFont("serif", serif)
  check n in 1 .. 8 and appFont("serif") == n, "a font of the app's own, kept by its key"
  let m = appFont("mono", mono)
  check m != n, "... another beside it"
  check textWidth("iiii", style(font = m)) == textWidth("WWWW", style(font = m)), "text in it: its own widths"
  check textWidth("iiii", style(font = n)) < textWidth("WWWW", style(font = n)), "... each its own"
  check textWidth("iiii", style(font = n, bold = true)) > 0, "... bold made"
  var notes = "iiii\nWWWW"
  var w1, w2: int
  frames 2:
    editArea notes, w = 300, h = 100, style = style(font = m, size = 1.5)
    w1 = editLetterPlace(notes, 4).x - editLetterPlace(notes, 0).x
    w2 = editLetterPlace(notes, 9).x - editLetterPlace(notes, 5).x
  check w1 == w2 and w1 == textWidth("WWWW", style(font = m, size = 1.5)), "a text area in it"
  for k in 1 .. 12: discard appFont("f" & $k, if (k and 1) == 0: serif else: mono)
  check appFont("serif") == 0 and appFont("f12") > 0 and appFont("f1") == 0, "eight at a time: the one asked for least lately goes"
  doAssertRaises(FontError): discard appFont("bad", "not a font")
  check appFont("f12") > 0 and appFont("bad") == 0, "one that is no font: an error, the others as they were"
  dropAppFont("f12")
  check appFont("f12") == 0, "let go of"

# ---- a dialog over a dialog, on a touch screen: the one under it has the keys back ------------------------------
block:
  let wasTouch = ui.touch
  ui.touch = true
  ui.focus = 0
  var under, over = false
  var name, search = ""
  template twoDialogs() =
    edit search
    dialog under, "Playlist", 300:
      label "Name"
      edit name
    dialog over, "Notice", 200: label "Saved"
  frames 1: twoDialogs()
  under = true
  focusFirstText(inDialog = true)
  frames 4: twoDialogs()
  let box = ui.focus
  check box != 0, "a dialog opened with its text box ready"
  over = true
  frames 4: twoDialogs()
  check ui.focus == 0, "another over it: the box has no keys"
  over = false
  frames 4: twoDialogs()
  check ui.focus == box, "... closed: it has them again"
  typed "hi"
  frames 2: twoDialogs()
  check name == "hi" and search.len == 0, "... and is typed into"
  under = false
  frames 4: twoDialogs()
  check ui.focus == 0, "both closed: as before them"
  ui.touch = wasTouch

# ---- (0.99.63, Ramsa TV) the box a dialog is opened for, on an app's first frames: its dialog is there, is not, is there ----
block:
  let wasTouch = ui.touch
  ui.touch = true
  ui.focus = 0
  var open = false
  var name = ""
  var there = true
  template firstFrames() =
    label "Films"
    if there:
      dialog open, "Your code", 300: edit name
  frames 2: firstFrames()
  open = true
  focusFirstText(inDialog = true)
  frames 2: firstFrames()
  there = false
  frames 1: firstFrames()
  there = true
  frames 4: firstFrames()
  check ui.focus != 0 and not ui.textFocusWanted, "a dialog left out of one frame: its box has the keys again"
  typed "42"
  frames 2: firstFrames()
  check name == "42", "... and is typed into"
  there = false
  frames 3: firstFrames()
  there = true
  frames 4: firstFrames()
  check ui.focus == 0 and not ui.textFocusWanted, "... but not once somebody typed"
  open = false
  frames 4: firstFrames()
  ui.touch = wasTouch

echo "test_v09962: ", passed, " ok"
