## 0.99.60: what tests/test_scenes.nim found, each by itself. A picture drawn at another size or turned: no dark line
## round what is clear in it, its first pixel first, the pixel under the screen's middle, smooth when smaller. An icon set
## anew shown anew. Right to left: glass and a scrolled view's edge ask for the ground where they are, a rounded mask for
## what is in its own corners, a list's pixels moved as it scrolls, a spinner by the time alone. A panel kept at its end
## laid out once a frame.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, importutils, sequtils, os, algorithm]
import retroui, retroui/[feed, pacewatch, shelves, inspect]
import retroui/uirelays/[eglload, screen]
import retroui/gfx {.all.}
import harness

privateAccess(typeof(ui))
var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

template check0(cond: bool) = doAssert cond

fakeDriver()
startApp("v09960", W, H)
setSmoothScrolling(false)
themeFade = 0
template red(p: uint32): int = int((p shr 16) and 255)
template green(p: uint32): int = int((p shr 8) and 255)
template blue(p: uint32): int = int(p and 255)
template at(x, y: int): uint32 = pixels[y * W + x]

# ---- pictures ---------------------------------------------------------------------------------------------
# (a white disc on nothing -- 0x00000000 --, over white: wherever it is drawn, nothing darker than white)
let disc0 = newBitmap(16, 16)
for y in 0 ..< 16:
  for x in 0 ..< 16:
    disc0.px[y * 16 + x] = if (x - 8) * (x - 8) + (y - 8) * (y - 8) < 40: 0xFFFFFFFF'u32 else: 0
disc0.changed()
var how = 0
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  case how
  of 0: drawBitmapTurned(disc0, 100, 100, 90, 90, 0.6)
  of 1: drawBitmapTurned(disc0, 100, 100, 90, 90, 0)
  of 2: drawBitmapPart(disc0, rect(0, 0, 16, 16), 100, 100, 90, 90, 0.6)
  of 3: drawBitmapMesh(disc0, 1, 1, [(50.0, 50.0), (150.0, 55.0), (45.0, 150.0), (150.0, 150.0)])
  else: drawBitmap(rect(95, 95, 11, 11), disc0)
for h, name in ["turned", "at another size", "a part of it turned", "bent", "smaller"]:
  how = h
  invalidate()
  run(1)
  var darkest = 255
  for p in pixels: darkest = min(darkest, min(red(p), min(green(p), blue(p))))
  check darkest >= 254, "a white picture on nothing, " & name & ": no dark line round it (" & $darkest & ")"

# (three columns, red, green, blue: the first half of its first pixel is red -- it was its second)
let bars = newBitmap(3, 3, 0xFFFF0000'u32)
for y in 0 ..< 3:
  bars.px[y * 3 + 1] = 0xFF00FF00'u32
  bars.px[y * 3 + 2] = 0xFF0000FF'u32
bars.changed()
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  drawBitmapTurned(bars, 150, 150, 90, 90, 0)
  drawBitmapTurned(bars, 350, 150, 90, 90, 0.0001)      # (by the other loop: turned, as good as not)
invalidate()
run(1)
for x0 in [105, 305]:
  check red(at(x0 + 2, 150)) > 250 and green(at(x0 + 2, 150)) < 5 and blue(at(x0 + 87, 150)) > 250 and
        green(at(x0 + 45, 150)) > 250, "a picture's first pixel is its first, at " & $x0

# (a line one pixel wide in a picture drawn at 5/8 of its size: there whatever row it falls on)
var lost = 0
let lines = newBitmap(64, 64)
for row in 0 ..< 64:
  for i in 0 ..< lines.px.len: lines.px[i] = if i div 64 == row: 0xFF000000'u32 else: 0xFFFFFFFF'u32
  lines.changed()
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    drawBitmap(rect(100, 100, 40, 40), lines)
  invalidate()
  run(1)
  var darkest = 255
  for y in 100 ..< 140: darkest = min(darkest, red(at(120, y)))
  if darkest > 200: inc lost
check lost == 0, "a thin line in a photo drawn smaller is never left out (" & $lost & " of 64 were)"

# (packed pictures the same)
for format in [bfRgb565, bfAlpha8]:
  let b = newBitmap(64, 64)
  for i in 0 ..< b.px.len: b.px[i] = if i div 64 mod 2 == 0: 0xFF000000'u32 else: (if format == bfAlpha8: 0'u32 else: 0xFFFFFFFF'u32)
  b.changed()
  let small = toFormat(b, format)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    drawBitmap(rect(100, 100, 32, 32), small)
  invalidate()
  run(1)
  var (lo, hi) = (255, 0)
  for y in 102 ..< 130:
    lo = min(lo, green(at(116, y)))
    hi = max(hi, green(at(116, y)))
  check lo > 100 and hi < 156, "a packed picture at half its size: its rows of black and white gray (" & $format & ", " & $lo & " .. " & $hi & ")"

# ---- an icon set anew -------------------------------------------------------------------------------------
proc solid(c: uint32): Icon =
  result = Icon(w: 16, h: 16, px: newSeq[uint32](256))
  for p in result.px.mitems: p = c
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  pixelIconAt(rect(20, 20, 16, 16), pixelIconChar(300))
  text(60, 20, pixelIconChar(300) & " word", color(0, 0, 0))
for c in [0xFFFF0000'u32, 0xFF00FF00'u32, 0xFF0000FF'u32]:
  setPixelIcon(300, solid(c))
  run(2)
  check (at(28, 28) and 0xFFFFFF) == (c and 0xFFFFFF) and (at(67, 28) and 0xFFFFFF) == (c and 0xFFFFFF),
        "an icon set again while it shows: the new one, alone and in a line (" & toHex(c and 0xFFFFFF, 6) & ")"

# ---- right to left ----------------------------------------------------------------------------------------
for rtl in [false, true]:
  setRightToLeft(rtl)
  let way = if rtl: ", right to left" else: ""
  var over, beside, card: tuple[flat: bool; c: Color]
  view = proc () =
    fill(rect(0, 0, W, H), color(240, 240, 240))
    fill(rect(20, 20, 60, 60), color(200, 0, 0))
    fill(rect(80, 20, 60, 60), color(0, 0, 200))
    fill(rect(20, 200, 200, 100), color(0, 120, 0))
    over.flat = flatUnder(rect(40, 30, 80, 40), over.c)
    beside.flat = flatUnder(rect(W - 160, 30, 80, 40), beside.c)
    card.flat = flatUnder(rect(40, 220, 80, 40), card.c)
  run(1)
  check not over.flat and beside.flat and beside.c == color(240, 240, 240) and card.flat and card.c == color(0, 120, 0),
        "what is under a pane is what is under it" & way

  var news: Feed
  view = proc () =
    for i in feed(400, news): paragraph("The sea was calm this morning " & $(i mod 7))
  scrollMovesAlways = true
  run(4)
  scrollBy(news, 8)
  run(1)
  let before = scrollMoves
  for step in [8, 3, 40, -5]:
    scrollBy(news, step)
    run(1)
    let part = pixels
    invalidate()
    run(1)
    check part == pixels, "a list scrolled by " & $step & " is the list drawn whole" & way
    scrollBy(news, 1)
    run(1)
  check scrollMoves >= before + 4, "... its pixels moved (" & $(scrollMoves - before) & " times)" & way
  scrollMovesAlways = false

  # (a spinner: its next moment drawn by the time alone, where a whole frame draws it)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    discard timedPart(rect(30, 40, 60, 60), 100, proc (r: Rect; c: Color; arg: float; now: int) {.nimcall.} =
      fill(rect(r.x + (now div 100) mod 40, r.y, 10, r.h), c), ui.now, color(200, 0, 0))
  run(2)
  let n = timedRedraws
  let now = ui.now + 700
  check redrawTimed(now) and timedRedraws == n + 1, "a part that moves with the time drawn again by itself" & way
  discard present(ui.devW, ui.devH, false)
  let alone = pixels
  let x = 30 + (now div 100) mod 40
  let shownAt = if rtl: W - x - 5 else: x + 5
  check red(alone[70 * W + shownAt]) == 200 and green(alone[70 * W + shownAt]) == 0, "... where it belongs" & way
  setRightToLeft(false)

# ---- right to left, turned over once ---------------------------------------------------------------------
# (what the kit turned by hand on top of the window's own turning: a shelf began at the left, a side menu came from there;
# and the place `nodeRect` said, where a click goes, was the other side's -- it hid them from the tests)
accessKeep = true
proc placeOf(name: string): Rect =
  for n in accessLast:
    if n.name == name: return nodeRect(n)
proc press(k: KeyCode) = (key(k); run(2))
for rtl in [false, true]:
  setRightToLeft(rtl)
  let way = if rtl: ", right to left" else: ""
  proc fromStart(r: Rect): int = (if rtl: W - r.x - r.w else: r.x)
  var hit = ""
  var opened = true
  var sel = 0
  var level = 30
  var on = false
  var phone = "9681234"
  view = proc () =
    discard navBar("Films", menu = true)
    if posterShelf("Popular", [ShelfItem(title: "First"), ShelfItem(title: "Second")], "s", seeAll = true).hit == 0: hit = "First"
    segmented(["Day", "Week", "Month"], sel)
    slider(level, 0, 100)
    toggle("Alerts", on)
    maskedEdit(phone, "+999 9999")
  run(3)
  check fromStart(placeOf("First")) < 40 and fromStart(placeOf("Second")) > fromStart(placeOf("First")) and
        fromStart(placeOf("See All")) > W div 2, "a shelf begins where the reading does, its \"See All\" at the other end" & way
  click(placeOf("First"))
  check hit == "First", "... a click goes where `nodeRect` says" & way
  let (on1, back) = if rtl: (KeyLeft, KeyRight) else: (KeyRight, KeyLeft)
  click(placeOf("Day"))
  press(on1)
  check sel == 1, "the arrow toward the next one goes to the next one" & way
  press(back)
  check sel == 0, "... and back" & way
  var digits: seq[(int, string)]
  for w in shownWords():
    if w.s.len == 1 and w.s[0] in {'0' .. '9', '+'} and w.r.y > placeOf("Alerts").y: digits.add (w.r.x, w.s)
  digits.sort()
  check digits.mapIt(it[1]).join("") == "+9681234", "a telephone number in its box reads as one (" & digits.mapIt(it[1]).join("") & ")" & way
  view = proc () =
    sideMenu(opened, 240):
      discard sideMenuItem("Home", nfHome)
  run(3)
  check fromStart(placeOf("Home")) < 20, "a side menu comes from the side the reading starts at" & way
  var code = "let a = 12 + 34"
  view = proc () = codeEdit(code, lines = 3)
  run(3)
  var pieces: seq[(int, string)]
  for w in shownWords():
    if w.s.strip.len > 0 and w.s.strip != "1": pieces.add (w.r.x, w.s)
  pieces.sort()
  check pieces.mapIt(it[1].strip).join("").replace(" ", "") == "leta=12+34", "a line of code reads as one" & way
  # (a canvas: a picture, its left on the left, and the pointer in it)
  var at = -1.0
  view = proc () =
    canvas2d(ctx, 200, 100):
      ctx.fillStyle = "red"
      ctx.fillRect(0, 0, 50, 100)
      if ctx.input.pressed: at = ctx.input.x
  run(3)
  var reds: seq[int]
  for x in 0 ..< W:
    if red(pixels[60 * W + x]) > 200 and green(pixels[60 * W + x]) < 60: reds.add x
  let left = if rtl: W - 8 - 200 else: 8
  check reds.len == 50 and reds[0] == left, "a canvas is not turned over (" & $reds[0] & ")" & way
  down(left + 30, 60)
  run(1)
  up(left + 30, 60)
  run(1)
  check abs(at - 30) < 1.5, "... nor the pointer in it (" & $at & ")" & way
  setRightToLeft(false)
accessKeep = false

# ---- a panel kept at its end ------------------------------------------------------------------------------
var rows = 14
var laid = 0
var foot = 0
view = proc () =
  panel(300):
    panelScrollTo(high(int))
    for i in 0 ..< rows:
      let r = place(0, 34, fill = true)
      if i == rows - 1:
        inc laid
        foot = r.y + r.h
run(3)
let end0 = foot
for want in [14, 30, 15]:
  rows = want
  run(3)
  laid = 0
  run(1)
  check foot == end0 and laid <= 2, "a panel asked for its end each frame: there with " & $want & " rows, laid out once a frame (" &
        $laid & " in 2)"

# ---- who draws faster here -------------------------------------------------------------------------------
# (the arithmetic, then the kit with a card made slow: its frames shown 45 ms late)
block:
  var w: PaceWatch
  for i in 0 ..< 400: check0 w.note(16.8, 15, 16.7) == paNothing
  for i in 0 ..< 400: check0 w.note(60, 8, 16.7) == paNothing        # (late, but by the app's own work)
  for i in 0 ..< 400: check0 w.note((if i mod 90 < 60: 60.0 else: 16.7), 50, 16.7) == paNothing     # (busy a while)
  for i in 0 ..< 400: check0 w.note(900, 890, 16.7) == paNothing     # (a window covered)
  var acts: seq[PaceAct]
  for i in 0 ..< 90: acts.add w.note(50, 45, 16.7)
  check acts[^1] == paTryCpu and acts.count(paNothing) == 89, "a card late in every frame: the processor tried after ninety"
  acts.setLen(0)
  var w2 = w
  for i in 0 ..< 60: acts.add w.note(17, 5, 16.7)
  check paKeepCpu in acts and w.phase == ppSettled, "... faster: it stays"
  acts.setLen(0)
  for i in 0 ..< 60: acts.add w2.note(44, 40, 16.7)
  check paBackToGpu in acts and w2.phase == ppSettled, "... not faster: the card again"
  for i in 0 ..< 400: check0 w2.note(60, 55, 16.7) == paNothing
  check true, "... and never a second time"

when not defined(wasm):
  var egl: Egl
  if egl.openOffscreen(W, H):
    egl.close()
    var open = false
    var cardMs {.global.} = 45
    putEnv("RETRO_GPU", "1")            # (llvmpipe counts here)
    gpuRelays = GpuRelays(
      startGpu: proc (): bool =
        if not open: open = egl.openOffscreen(W, H)
        eglload.current = egl
        open,
      stopGpu: proc () = (if open: egl.close(); open = false),
      swapGpu: proc (): bool = (sleep(cardMs); true),
      gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name), gpuIsEs: proc (): bool = true,
      gpuGeneration: proc (): int = 0, gpuReady: proc (): bool = true, gpuBufferAge: proc (): int = 1,
      swapGpuDamage: proc (rects: openArray[Rect]): bool = (sleep(cardMs); true))
    let guard = getTempDir() / "retro-v09960-guard-" & $getCurrentProcessId()
    gpuGuardPath = guard
    var x = 0
    view = proc () =
      fill(rect(0, 0, W, H), color(255, 255, 255))
      x = (x + 7) mod 400
      fill(rect(x, 100, 40, 40), color(200, 0, 0))
      wakeIn(1)
    let blit = drawRelays.blitRGBA
    drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool =
      sleep(3)
      blit(p, w, h, dst, f)
    setGpuMode(gmCpu)
    setGpuMode(gmAuto)
    gpuPaceWatch = true
    run(20)
    check drawnWithGpu(), "the automatic mode: the card draws"
    run(90)
    check not drawnWithGpu() and gpuMode() == gmAuto, "a slow card: the processor draws (" & gpuDescription() & ")"
    run(80)
    check not drawnWithGpu() and "faster here" in gpuDescription() and "slower" in readFile(guard),
          "... it was faster: it stays, and the next starts begin with it (" & gpuDescription() & ")"
    setGpuMode(gmGpu)
    run(3)
    check drawnWithGpu() and not fileExists(guard) or "slower" notin readFile(guard), "the card asked for: the card, what was remembered forgotten"
    setGpuMode(gmCpu)
    delEnv("RETRO_GPU")
    if fileExists(guard): removeFile(guard)
    drawRelays.blitRGBA = blit
  else: echo "  (no EGL here: the slow card not tried)"

echo "test_v09960: ", passed, " checks"
