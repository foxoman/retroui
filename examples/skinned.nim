## Skinned: buttons and a panel drawn from pictures, as a game's or a skin's are -- nine-patches
## (retroui/ninepatch): the corners kept, the rest stretched or tiled, a gray picture tinted with
## the theme's color. The pictures are made here, in code; an app's own come from its files
## (`decodeImage`) or from Android's .9.png (`ninePatchOf`).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/math
import retroui, retroui/ninepatch

proc roundPicture(size, corner: int; light, dark: uint32): Bitmap =
  ## (a gray rounded button face, lit from above, its rim dark: 1x)
  result = newBitmap(size, size)
  let c = float(corner)
  for y in 0 ..< size:
    for x in 0 ..< size:
      let dx = max(0.0, max(c - float(x) - 0.5, float(x) + 0.5 - float(size) + c))
      let dy = max(0.0, max(c - float(y) - 0.5, float(y) + 0.5 - float(size) + c))
      let d = sqrt(dx * dx + dy * dy)
      let a = clamp(c - d + 0.5, 0.0, 1.0)
      let rim = d > c - 1.5
      let base = if rim: dark elif y < size div 2: light else: (light and 0xFEFEFE'u32) shr 1 + 0x404040'u32
      result.px[y * size + x] = (uint32(a * 255) shl 24) or (base and 0xFFFFFF'u32)
  changed(result)

proc stitchedPicture(): Bitmap =
  ## (a panel's border of stitches -- a dashed line in from the edge --, tiled along its sides)
  result = newBitmap(16, 16)
  for y in 0 ..< 16:
    for x in 0 ..< 16:
      let edge = x < 4 or y < 4 or x >= 12 or y >= 12
      var p = if edge: 0xFF6B4A2B'u32 else: 0xFF8A6239'u32
      if (y == 2 or y == 13) and x mod 4 < 2: p = 0xFFE8D5B0'u32      # (the stitches)
      if (x == 2 or x == 13) and y mod 4 < 2: p = 0xFFE8D5B0'u32
      result.px[y * 16 + x] = p
  changed(result)

let face = ninePatchOf([roundPicture(24, 8, 0xFFFFFFFF'u32, 0xFF606060'u32)], (9, 9, 9, 9))
let leather = ninePatchOf([stitchedPicture()], (4, 4, 4, 4))
var presses = 0
var said = (n: -1, text: "")          # (the line as shown: made again only when the count changes)
const black = color(0, 0, 0)
const white = color(255, 255, 255)

proc skinButton(label: string; tint: Color): bool =
  ## (a button of your own, drawn from the face picture: darker while held)
  let r = place(dp(160), dp(44))
  let h = interact(idOf(label), r)
  accessNode(arButton, label)     # (named: a screen reader says it, a script clicks it)
  let t = if h.down: mixColor(tint, black, 0.3) elif h.hover: mixColor(tint, white, 0.15) else: tint
  ninePatch(face, r, tint = t)
  let st = style(bold = true)
  drawLabel(r.x + (r.w - labelWidth(label, st)) div 2, r.y + (r.h - lineHeight(st)) div 2, label, white, st)
  h.clicked

app "Skinned", 420, 320:
  let panel = rect(dp(16), dp(16), ui.w - dp(32), ui.h - dp(32))
  ninePatch(leather, panel, edge = neTile)
  pushFrame(inset(panel, dp(24)))
  if said.n != presses: said = (presses, "Pressed " & $presses & " times")
  label(said.text, color = color(240, 225, 190))
  if skinButton("Play", ui.theme.select): inc presses
  if skinButton("Stop", color(170, 50, 50)): presses = 0
  discard popFrame()
