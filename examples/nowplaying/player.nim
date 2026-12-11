## The player's own pictures -- the record that turns and the artwork --
## drawn with the kit's shapes and its turned pictures (the GPU's work where it
## draws the window): nothing is made again each frame. Everything else of
## the player is the kit's own: its glass material, its buttons, its slider
## (nowplaying.nim).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/math
import retroui
import retroui/nerdicons

type
  Player* = object
    ## The pictures' state, kept between frames.
    angle*: float            ## how far the record has turned, radians
    speed*: float            ## 1: turning, 0: still (eased between)
    arm*: float              ## the tone arm: 0 at rest, 1 on the record
    art*: Bitmap             ## the artwork, cut round (nil: none)
    prevArt*: Bitmap         ## the one before it, while the new one comes in
    fade*: float             ## 0: the old picture .. 1: the new one
    artPhase*: float         ## where the artwork's own movement is (moves on while it plays)
    appIcon*: Bitmap         ## the icon of the app that plays, cut round (nil: none)
    accent*: Color           ## the artwork's colour: the glow, the slider, the play button
    lastTick: float

const DefaultAccent* = Color(r: 240, g: 160, b: 40, a: 255)

proc accentOf*(b: Bitmap): Color =
  ## The colour a picture is mostly: its vivid pixels count more; kept bright
  ## enough to show on a light and a dark player.
  if b == nil or b.w <= 0 or b.h <= 0: return DefaultAccent
  var sr, sg, sb, sw = 0.0
  let step = max(1, max(b.w, b.h) div 48)
  var y = 0
  while y < b.h:
    var x = 0
    while x < b.w:
      let p = b.px[y * b.w + x]
      let r = float((p shr 16) and 0xff)
      let g = float((p shr 8) and 0xff)
      let bl = float(p and 0xff)
      let hi = max(r, max(g, bl))
      let lo = min(r, min(g, bl))
      let sat = if hi <= 0: 0.0 else: (hi - lo) / hi
      let w = sat * sat * (hi / 255) + 0.002
      sr += r * w; sg += g * w; sb += bl * w; sw += w
      x += step
    y += step
  if sw <= 0: return DefaultAccent
  var r = sr / sw
  var g = sg / sw
  var bl = sb / sw
  let hi = max(r, max(g, bl))
  let lo = min(r, min(g, bl))
  if hi < 1 or (hi - lo) / hi < 0.18: return DefaultAccent    # (a gray picture)
  let k = 235 / hi
  r *= k; g *= k; bl *= k
  let mean = (r + g + bl) / 3
  r = mean + (r - mean) * 1.15
  g = mean + (g - mean) * 1.15
  bl = mean + (bl - mean) * 1.15
  Color(r: uint8(clamp(int(r), 0, 255)), g: uint8(clamp(int(g), 0, 255)),
        b: uint8(clamp(int(bl), 0, 255)), a: 255)

proc cutRound*(b: Bitmap; size: int): Bitmap =
  ## A picture's middle square as a disc `size` pixels across, its edge smooth:
  ## small, made once, turned and scaled by the GPU after (`drawBitmapTurned`).
  if b == nil or b.w <= 0 or b.h <= 0 or size <= 0: return nil
  result = newBitmap(size, size)
  let side = min(b.w, b.h)
  let ox = (b.w - side) div 2
  let oy = (b.h - side) div 2
  let half = float(size) / 2
  let n = max(1, side div size)            # (each of its pixels: the mean of an n x n block)
  for y in 0 ..< size:
    for x in 0 ..< size:
      let d = hypot(float(x) + 0.5 - half, float(y) + 0.5 - half)
      let cover = clamp(half - d, 0.0, 1.0)
      if cover <= 0: continue
      let sx = ox + x * side div size
      let sy = oy + y * side div size
      var r, g, bl, cnt = 0
      for yy in 0 ..< n:
        for xx in 0 ..< n:
          let p = b.px[min(b.h - 1, sy + yy) * b.w + min(b.w - 1, sx + xx)]
          r += int((p shr 16) and 0xff)
          g += int((p shr 8) and 0xff)
          bl += int(p and 0xff)
          inc cnt
      result.px[y * size + x] = (uint32(cover * 255) shl 24) or (uint32(r div cnt) shl 16) or
                                (uint32(g div cnt) shl 8) or uint32(bl div cnt)
  result.opaque = false
  result.changed()

proc tick*(p: var Player; playing: bool; now: float): bool =
  ## Moves the record, the arm and the artwork on to `now`. True while
  ## something still moves (a frame is wanted).
  let dt = if p.lastTick <= 0: 0.0 else: clamp(now - p.lastTick, 0.0, 0.1)
  p.lastTick = now
  let want = if playing: 1.0 else: 0.0
  let before = (p.speed, p.arm)
  p.speed += clamp(want - p.speed, -dt * 1.6, dt * 1.6)
  p.arm += clamp(want - p.arm, -dt * 2.4, dt * 2.4)
  p.angle += p.speed * dt * (2 * PI * 33.333 / 60)
  if p.angle > 2 * PI: p.angle -= 2 * PI
  p.artPhase += p.speed * dt
  let fading = p.fade < 1
  if fading:
    p.fade = min(1.0, p.fade + dt * 2.2)
    if p.fade >= 1: p.prevArt = nil
  playing or fading or p.speed > 0.001 or (p.speed, p.arm) != before

proc white(a: int): Color = Color(r: 255, g: 255, b: 255, a: uint8(clamp(a, 0, 255)))
proc black(a: int): Color = Color(r: 0, g: 0, b: 0, a: uint8(clamp(a, 0, 255)))
proc faded(c: Color; a: float): Color =
  Color(r: c.r, g: c.g, b: c.b, a: uint8(clamp(int(a * 255), 0, 255)))

proc drawRecord*(p: Player; cx, cy, r: float; dark: bool) =
  ## The record at (cx, cy), `r` its radius: its grooves and the light on
  ## them, its label -- the artwork, turning --, the spindle, the tone arm
  ## (beside the record at rest, on it while it plays).
  disc(cx, cy, r, color(16, 16, 19))
  for i in 0 .. 5:
    ring(cx, cy, r * (0.50 + float(i) * 0.085), max(1.0, r * 0.012), white(if i mod 2 == 0: 18 else: 9))
  for a in [-0.95, PI - 0.95]:
    pieSlice(cx, cy, r - 1, a - 0.21, a + 0.21, white(19))
  let lab = r * 0.38
  if p.art != nil:
    if p.fade < 1 and p.prevArt != nil:
      drawBitmapTurned(p.prevArt, cx, cy, 2 * lab, 2 * lab, p.angle)
    drawBitmapTurned(p.art, cx, cy, 2 * lab, 2 * lab, p.angle,
                     int(clamp(p.fade, 0.0, 1.0) * 255))
  else:
    disc(cx, cy, lab, p.accent)
    # (two marks on a bare label: the turning shows)
    disc(cx + cos(p.angle) * lab * 0.55, cy + sin(p.angle) * lab * 0.55, lab * 0.12, white(190))
    disc(cx - cos(p.angle) * lab * 0.55, cy - sin(p.angle) * lab * 0.55, lab * 0.12, black(70))
  ring(cx, cy, lab, max(1.0, r * 0.02), black(110))
  disc(cx, cy, r * 0.063, color(23, 23, 26))
  disc(cx, cy, r * 0.036, color(233, 233, 236))
  # the tone arm
  let px = cx + r * 0.90
  let py = cy - r * 0.82
  let a = 0.02 + p.arm * 0.40
  let len = r * 1.16
  let ex = px - sin(a) * len
  let ey = py + cos(a) * len
  let metal = if dark: color(185, 186, 194) else: color(201, 198, 189)
  thickLine(px + 1.5, py + 2, ex + 1.5, ey + 2, r * 0.075, black(70))
  thickLine(px, py, ex, ey, r * 0.055, metal)
  # (its head: a small block along the arm)
  let hw = r * 0.085
  let hl = r * 0.26
  let ux = -sin(a)
  let uy = cos(a)
  polygon([(ex - uy * hw - ux * hl * 0.2, ey + ux * hw - uy * hl * 0.2),
           (ex + uy * hw - ux * hl * 0.2, ey - ux * hw - uy * hl * 0.2),
           (ex + uy * hw + ux * hl * 0.8, ey - ux * hw + uy * hl * 0.8),
           (ex - uy * hw + ux * hl * 0.8, ey + ux * hw + uy * hl * 0.8)],
          if dark: color(230, 230, 234) else: color(244, 242, 236))
  disc(px, py, r * 0.115, if dark: color(214, 214, 219) else: color(239, 237, 231))
  ring(px, py, r * 0.115, 1, black(56))
  disc(px, py, r * 0.045, p.accent)

proc drawArtwork*(p: Player; cx, cy, r: float; dark: bool) =
  ## The artwork at (cx, cy), `r` its radius, alive while it plays: it swells
  ## and sways a little, a ring in its colour breathes round it; a new
  ## track's picture grows in as the last one fades. The playing app's icon
  ## is a badge at its corner.
  if p.speed > 0.01:
    ring(cx, cy, r + r * 0.085, max(1.5, r * 0.05),
         faded(p.accent, p.speed * (0.30 + 0.22 * sin(p.artPhase * 2.2))))
  let e = 1 - pow(1 - clamp(p.fade, 0.0, 1.0), 3)          # (quick, then settling)
  let swell = 1 + 0.018 * sin(p.artPhase * 1.3) * p.speed
  let sway = 0.035 * sin(p.artPhase * 0.6) * p.speed
  if e < 1 and p.prevArt != nil:
    let k = swell * (1 + 0.10 * e)
    drawBitmapTurned(p.prevArt, cx, cy, 2 * r * k, 2 * r * k, sway, int((1 - e) * 255))
  if p.art != nil:
    let k = swell * (0.82 + 0.18 * e)
    drawBitmapTurned(p.art, cx, cy, 2 * r * k, 2 * r * k, sway, int(e * 255))
  elif e >= 1 or p.prevArt == nil:
    disc(cx, cy, r, p.accent)
    let st = style(size = r / 14)
    let w = textWidth(nfMusic, st)
    text(int(cx) - w div 2, int(cy) - lineHeight(st) div 2 + int(2.5 * sin(p.artPhase * 1.6)),
         nfMusic, white(225), st)
  ring(cx, cy, r * swell, 1.5, black(56))
  if p.appIcon != nil:
    let bx = cx + r * 0.72
    let by = cy + r * 0.72
    let br = r * 0.30
    disc(bx, by + 1.5, br + 1, black(60))
    disc(bx, by, br, if dark: color(58, 59, 65) else: color(255, 255, 255))
    drawBitmapTurned(p.appIcon, bx, by, 2 * br * 0.86, 2 * br * 0.86)
