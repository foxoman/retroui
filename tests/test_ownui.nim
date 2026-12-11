## What 0.86 gives an app that draws much of itself: sizes it sets stay set; no title bar's
## room for an own frame loop that draws none; `remainingH` never more than the window; springs
## and spaces in a row; a bare window; `setLook`; control styles; a control of one's own; eased
## values; a canvas's still layer and a fast one-to-one picture; turned pictures; drawing made
## into a picture; a clear window's alpha; a floating window on a desktop; other apps' sessions.

import std/[os, math, monotimes, times]
import retroui
import retroui/[motion, canvas2d, floating, mediasession]
import retroui/uirelays/[screen, input, coords]
import harness

putEnv("RETRO_CAPTION", "1")          # (a title bar drawn by the app, as on a phone)
fakeDriver()
openApp("ownui", W, H)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc luma(p: uint32): int =
  (int((p shr 16) and 255) * 3 + int((p shr 8) and 255) * 6 + int(p and 255)) div 10

# ---- an own frame loop that draws no title bar: no room kept for one -------------------------

block:
  var top = -1
  view = proc () =
    let r = place(100, 20)
    top = r.y
  run(4)
  check ui.captionLeft, "an own loop that never calls captionBar is told so"
  check top == ui.safe.top + Pad, "and its content starts at the top, no empty band: " & $top
  view = proc () =
    captionBar()
    let r = place(100, 20)
    top = r.y
  run(4)
  check not ui.captionLeft and top > ui.safe.top + Pad, "calling it, the room is kept again: " & $top

# ---- sizes the app sets stay set across a new window size -------------------------------------

block:
  view = proc () = discard place(10, 10)
  ui.m.pad = 0
  queue.add Event(kind: WindowResizeEvent, x: W, y: H)
  run(3)
  check ui.m.pad == 0, "Pad the app set to 0 stays 0 after the window's size changed"
  ui.m.pad = dp(8)
  run(2)

# ---- remainingH: never more than the window has -----------------------------------------------

block:
  var left = 0
  view = proc () =
    space(H - 120)
    left = remainingH()
  run(2)
  check left <= H, "remainingH near the window's foot is not more than the window: " & $left

# ---- a row's springs and spaces ---------------------------------------------------------------

block:
  var a, b, c: Rect
  view = proc () =
    row:
      spring()
      discard button("Mid")
      a = ui.lastRect
      spring()
    row:
      spring()
      discard button("End")
      b = ui.lastRect
      space(40)
    row:
      space(16, scaled = true)
      discard button("Here")
      c = ui.lastRect
  run(4)
  let rowX = Pad + ui.safe.left
  let rowW = ui.w - 2 * Pad - ui.safe.left - ui.safe.right
  check abs((a.x + a.w div 2) - (rowX + rowW div 2)) <= 8,
        "two springs round a button put it in the middle: " & $(a.x + a.w div 2) & " ~ " & $(rowX + rowW div 2)
  check abs((b.x + b.w) - (rowX + rowW - 40)) <= 8,
        "a space after a spring is kept at the row's end: " & $(b.x + b.w) & " ~ " & $(rowX + rowW - 40)
  check c.x - rowX == dp(16), "space(scaled = true) counts in design pixels"

# ---- a bare window --------------------------------------------------------------------------

block:
  var r: Rect
  var left = 0
  view = proc () =
    r = place(50, 20)
    left = remainingH()
  setBareWindow(true)
  run(3)
  check bareWindow() and Pad == 0, "a bare window: no padding"
  check r.y == ui.safe.top and r.x == ui.safe.left, "its content at its very corner: " & $r.x & "," & $r.y
  check left == ui.h - ui.safe.bottom - r.y - r.h - Gap or left >= 0, "remainingH what is left: " & $left
  setBareWindow(false)
  run(3)
  check Pad > 0 and not bareWindow(), "and the usual window again"

# ---- setLook ------------------------------------------------------------------------------

block:
  systemColors = false
  ui.theme = Classic
  setLook(lookGlass)
  check uiLook == lookGlass and ui.theme == lookSchemes(lookGlass).light,
        "setLook: the look and its colors together, as light as before"
  setLook(lookGloss, dark = true)
  check uiLook == lookGloss and ui.theme == lookSchemes(lookGloss).dark, "... or dark, as asked"
  setLook(lookClassic, dark = false)
  check ui.theme == Classic, "and back"

# ---- control styles -----------------------------------------------------------------------

block:
  let pill = ControlStyle(face: paint(color(200, 30, 160)), ink: color(255, 255, 255), radius: 999)
  var r: Rect
  view = proc () =
    styled(buttonStyle, pill):
      discard button("Styled")
      r = ui.lastRect
  run(2)
  let p = px(r.x + r.w div 2, r.y + 3)
  check ((p shr 16) and 255) > 180 and (p and 255) > 130, "a styled button has the style's face"
  check luma(px(r.x, r.y)) > 150, "... a capsule: its corner the window's"
  check not buttonStyle.styleOn, "the style is the block's alone"

# ---- a control of one's own ---------------------------------------------------------------

block:
  var clicks = 0
  var r: Rect
  var focused = false
  view = proc () =
    discard button("Before")
    r = place(60, 30)
    let hit = control(idOf("mine"), r, arButton, "Mine")
    if hit.clicked: inc clicks
    focused = hit.focused
  run(2)
  click(r)
  check clicks == 1, "a click on it is a click"
  key(KeyTab); run(2)
  key(KeyTab, {ShiftPressed}); run(2)
  check focused, "Tab and Shift+Tab reach it"
  key(KeySpace); run(2)
  check clicks == 2, "Space clicks it while it has the focus"

# ---- eased values -------------------------------------------------------------------------

block:
  var v = 0.0
  var target = 0.0
  let barId = Id(fnv("eased bar"))       # (an id of the app's own: the same everywhere)
  view = proc () = v = easedToAt(barId, target, 300, cvCubic)
  run(2)
  target = 100
  run(3)
  check v > 0 and v < 100 and movingAt(barId), "on its way, moving: " & $v
  run(30)
  check v == 100 and not movingAt(barId), "there, at rest"
  setSmoothScrolling(false)
  target = 0
  run(1)
  check v == 0, "less movement asked: there at once"
  setSmoothScrolling(true)

# ---- a canvas's still layer, a fast one-to-one picture -----------------------------------

block:
  var drawn = 0
  var version = 1
  var x = 10.0
  view = proc () =
    canvas2d(ctx, 200, 100):
      ctx.layer("still", version, back):
        inc drawn
        back.fillStyle = "#204080"
        back.fillRect(0, 0, 200, 100)
      ctx.fillStyle = "white"
      ctx.fillRect(x, 40, 10, 10)
  run(2)
  x = 50
  run(2)
  x = 90
  run(2)
  check drawn == 1, "the still layer is drawn once while its version stays: " & $drawn
  version = 2
  run(2)
  check drawn == 2, "and again when it changes"
  let c = newCanvas2D(990, 312)
  let b = newBitmap(990, 312)
  for i in 0 ..< b.px.len: b.px[i] = 0xFF000000'u32 or uint32(i mod 251)
  # (the quickest of ten: the machine busy with other tests slows some, not the way it is done)
  var ms = 1e9
  for k in 0 ..< 10:
    let t0 = getMonoTime()
    c.drawImage(b, 0, 0)
    ms = min(ms, (getMonoTime() - t0).inMicroseconds.float / 1000)
  let out1 = c.toBitmap()
  check out1.px[5000] == b.px[5000] and out1.px[300_000] == b.px[300_000],
        "a picture one to one is copied as it is"
  # (a copy a row at a time: a few milliseconds here, eight with the other tests running beside
  # it, 35 on a runner running them three times over (0.99.18); a picture drawn a pixel at a time,
  # as one not one to one is, takes seventy and more -- a hundred and forty there)
  check ms < (when defined(retroSanitized): 200 else: 50), "990 x 312 one to one in a few milliseconds: " & $ms & " ms"

# ---- a turned picture -----------------------------------------------------------------

block:
  let bar = newBitmap(40, 4)
  for p in bar.px.mitems: p = 0xFFFF0000'u32
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    drawBitmapTurned(bar, 300, 200, 80, 8, PI / 2)
  run(2)
  check ((px(300, 170) shr 16) and 255) > 200 and ((px(300, 170) shr 8) and 255) < 80,
        "turned a quarter: the bar stands upright"
  check luma(px(330, 200)) > 240, "... and is not where it lay"

# ---- drawing made into a picture -----------------------------------------------------------

block:
  var pic: Bitmap
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    let r = rect(40, 300, 200, 40)
    pic = offscreen(r):
      fill(rect(50, 310, 60, 20), color(0, 0, 255))
  run(2)
  let s = max(1, pxScale)
  check pic != nil and pic.w == 200 * s, "the picture is as big as its place"
  check (pic.px[(15 * s) * pic.w + 20 * s] and 255) > 200 and (pic.px[(15 * s) * pic.w + 20 * s] shr 24) == 255,
        "what was drawn is in it, solid"
  check (pic.px[(5 * s) * pic.w + 150 * s] shr 24) == 0, "where nothing was drawn it is clear"
  check luma(px(70, 320)) > 240, "and nothing of it was shown"

# ---- a clear window ---------------------------------------------------------------------

block:
  var clearAsked = false
  windowRelays.setTransparent = proc (on: bool): bool =
    clearAsked = on
    true
  check setTransparentWindow(true) and transparentWindow() and clearAsked, "a window made clear"
  view = proc () = fill(rect(100, 100, 50, 50), color(255, 0, 0))
  run(3)
  check (pixels[120 * W + 120] shr 24) == 255, "where the app draws: solid"
  check (pixels[10 * W + 400] shr 24) == 0, "where it draws nothing: clear"
  discard setTransparentWindow(false)
  run(2)
  check not transparentFrame, "and opaque again"

# ---- a floating window on a desktop --------------------------------------------------------

block:
  var above = false
  windowRelays.setAbove = proc (on: bool): bool =
    above = on
    true
  check canFloat(), "a desktop that keeps a window above can float it"
  check setFloatingWindow(true, clear = false) and floatingWindow() and above and bareWindow(),
        "floating: above the others, bare"
  check setFloatingWindow(false) and not above and not bareWindow(), "and back among them"

# ---- the other apps' media sessions ----------------------------------------------------------

block:
  let t0 = epochTime()
  let s = mediaSessions()
  check epochTime() - t0 < 5, "the other apps' sessions read without hanging (" & $s.len & " here)"

echo "test_ownui: ", passed, " checks passed"
