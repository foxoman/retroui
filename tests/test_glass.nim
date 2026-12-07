## The glass material (0.86): a pane is its body, a band of light from its lower left to its
## upper right, the accent glowing up from under its foot, a grain that stays put frame to frame,
## a hairline rim, squircle corners; solid with `gsSolid`; milky on a light page. Controls on it
## (`onMaterial`) take its accent; `style(light = true)` in the UI's own font.

import std/strutils
import retroui
import harness

fakeDriver()
startApp("glass", W, H)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc luma(p: uint32): int =
  (int((p shr 16) and 255) * 3 + int((p shr 8) and 255) * 6 + int(p and 255)) div 10

proc avg(r: Rect): tuple[r, g, b, l: int] =
  var n = 0
  var sr, sg, sb: int
  for y in r.y ..< r.y + r.h:
    for x in r.x ..< r.x + r.w:
      let p = px(x, y)
      sr += int((p shr 16) and 255)
      sg += int((p shr 8) and 255)
      sb += int(p and 255)
      inc n
  (sr div n, sg div n, sb div n, (sr * 3 + sg * 6 + sb) div (10 * n))

let card = rect(100, 80, 400, 300)
let green = color(46, 209, 106)
var show = gsSolid
var accent = green

proc page() =
  fill(rect(0, 0, W, H), color(26, 26, 26))
  glassMaterial(card, 40, accent = accent, show = show)

withTheme(GlassDark):
  view = proc () = page()
  run(2)

  # ---- the body and the band of light ----------------------------------------------------
  let tl = avg(rect(card.x + 40, card.y + 40, 20, 20))
  let br = avg(rect(card.x + card.w - 60, card.y + card.h - 60, 20, 20))
  let tr = avg(rect(card.x + card.w - 60, card.y + 40, 20, 20))
  let bl = avg(rect(card.x + 40, card.y + card.h - 60, 20, 20))
  check abs(tl.l - 31) <= 8, "the body is #1e1f21 where the band is clear: " & $tl.l
  check tr.l > tl.l + 10 and bl.l > br.l + 6,
        "the band of light runs from the lower left to the upper right: " & $tl.l & " " & $tr.l &
        " " & $bl.l & " " & $br.l
  # ---- the accent's glow under its foot ---------------------------------------------------
  let foot = avg(rect(card.x + card.w div 2 - 10, card.y + card.h - 16, 20, 8))
  check foot.g > foot.r + 8, "the accent glows up from under its foot: " & $foot.r & "," & $foot.g
  let top = avg(rect(card.x + card.w div 2 - 10, card.y + 16, 20, 8))
  check top.g - top.r < 4, "... and not at its top"
  # ---- the rim, lit at the upper left -----------------------------------------------------
  let rimUL = luma(px(card.x + 100, card.y))
  let inside = luma(px(card.x + 100, card.y + 4))
  check rimUL > inside + 40, "a hairline rim just inside the edge, lit at the upper left: " &
                             $rimUL & " > " & $inside
  # ---- the corners: a squircle's, outside them the page -----------------------------------
  check luma(px(card.x + 1, card.y + 1)) <= 30, "outside the rounded corner, the page"
  check luma(px(card.x + 16, card.y + 16)) > 26, "a squircle reaches further into its corner than a circle"
  # ---- the grain stays put -----------------------------------------------------------------
  var before: seq[uint32]
  for x in card.x + 150 ..< card.x + 250: before.add px(x, card.y + 150)
  accent = Color()
  run(2)
  accent = green
  run(2)
  var same = true
  for i in 0 ..< 100:
    if px(card.x + 150 + i, card.y + 150) != before[i]: same = false
  check same, "the grain is fixed to each pixel's place: the same frame after frame"
  var levels = 0
  for i in 1 ..< before.len:
    if before[i] != before[i - 1]: inc levels
  check levels > 30, "... and there is a grain (neighbours differ): " & $levels

  # ---- what is behind shows through, frosted ----------------------------------------------
  show = gsFrosted
  view = proc () =
    fill(rect(0, 0, W, H), color(26, 26, 26))
    fill(rect(card.x + 150, card.y + 100, 60, 100), color(255, 255, 255))   # (behind it)
    glassMaterial(card, 40, accent = accent, show = show)
  run(2)
  let through = avg(rect(card.x + 170, card.y + 140, 20, 20)).l
  show = gsSolid
  run(2)
  let solid = avg(rect(card.x + 170, card.y + 140, 20, 20)).l
  check through > solid + 40, "frosted: what is behind shows through (" & $through & "), solid: not (" & $solid & ")"
  show = gsClear
  run(2)
  let clearL = avg(rect(card.x + 170, card.y + 140, 20, 20)).l
  check clearL > solid + 30, "clear: what is behind shows through too: " & $clearL

  # ---- controls on it take its accent -----------------------------------------------------
  uiLook = lookGlass
  var sel = 1
  var segR: Rect
  view = proc () =
    fill(rect(0, 0, W, H), color(26, 26, 26))
    materialCard(color(255, 59, 59)):
      segmented(["One", "Two", "Three"], sel)
      segR = ui.lastRect
  run(3)
  var red = 0
  for y in segR.y ..< segR.y + segR.h:
    for x in segR.x ..< segR.x + segR.w:
      let p = px(x, y)
      if int((p shr 16) and 255) > 200 and int((p shr 8) and 255) < 90: inc red
  check red > 100, "on a card of it the chosen segment is in its accent: " & $red
  check ui.theme.select == GlassDark.select, "the card's accent is put back after it"
  uiLook = lookClassic

# ---- light: milky ---------------------------------------------------------------------------
withTheme(GlassLight):
  show = gsSolid
  view = proc () =
    fill(rect(0, 0, W, H), color(214, 216, 220))
    glassMaterial(card, 40, accent = green, show = show)
  run(2)
  let mid = avg(rect(card.x + card.w div 2 - 10, card.y + card.h div 2 - 10, 20, 20))
  check mid.l > 225, "on a light page the material is milky (its band 85% white): " & $mid.l
  let under = avg(rect(card.x + 40, card.y + card.h + 3, 40, 4))
  check under.l < 214, "a soft shadow under it on a light page: " & $under.l

# ---- large numbers --------------------------------------------------------------------------
# (their light cut went with Suhar App, 0.95: the UI's own font)
check faceOf(style(light = true)) == faceOf(style()), "style(light = true): the UI's font"
check faceOf(style(light = true, bold = true)) == faceOf(style(bold = true)), "... its bold the bold"
let wl = textWidth("21.8 km/h", style(light = true, size = 3.0))
let wr = textWidth("21.8 km/h", style(size = 3.0))
check wl > 0 and wl == wr, "as wide as the UI's text: " & $wl & " vs " & $wr

# (0.99.9: a frameless text box in Glass lays no field's white: the box the app drew shows under it)
uiLook = lookGlass
var typed = ""
view = proc () =
  fill(rect(20, 300, 200, 40), color(200, 30, 30))
  discard editAt(idOf("frameless"), typed, rect(20, 300, 200, 40), false, false, true, frameless = true)
run(3)
check px(200, 320) == 0xC81E1E'u32, "a frameless text box in Glass: the app's box under it (" &
      toHex(px(200, 320)) & ")"

echo "test_glass: ", passed, " checks passed"
