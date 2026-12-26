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
    square*: Bitmap          ## the artwork's middle square (the card's cover)
    blur*: Bitmap            ## the artwork, blurred (the card's body)
    poster*: Bitmap          ## the artwork going over into its blur below (the tall card's body)
    cover*: Bitmap           ## the artwork's middle square, its corners rounded (the card's cover)
    prevCover*, prevBlur*, prevPoster*: Bitmap    ## the ones before, while the new come in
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

proc squareOf*(b: Bitmap; size: int): Bitmap =
  ## A picture's middle square, `size` pixels a side.
  if b == nil or b.w <= 0 or b.h <= 0 or size <= 0: return nil
  result = newBitmap(size, size)
  let side = min(b.w, b.h)
  let ox = (b.w - side) div 2
  let oy = (b.h - side) div 2
  for y in 0 ..< size:
    let sy = oy + min(side - 1, y * side div size)
    for x in 0 ..< size:
      result.px[y * size + x] = b.px[sy * b.w + ox + min(side - 1, x * side div size)] or 0xff000000'u32
  result.opaque = true
  result.changed()

proc roundedOf*(square: Bitmap; corner = 0.23): Bitmap =
  ## A square picture with its corners rounded (`corner` of its side their radius), the edge
  ## smooth: a cover that the GPU then scales, turns and fades (`drawBitmapTurned`).
  if square == nil or square.w <= 0 or square.w != square.h: return nil
  let n = square.w
  result = newBitmap(n, n)
  # (two clear pixels round it: the GPU's turned picture has no soft edge of its own -- the
  # picture's own edge is the soft one, straight sides and corners both)
  const Margin = 2.0
  let half = float(n) / 2
  let rad = min(float(n) * corner, half - Margin)
  let inner = half - Margin - rad
  for y in 0 ..< n:
    let qy = abs(float(y) + 0.5 - half) - inner
    for x in 0 ..< n:
      let qx = abs(float(x) + 0.5 - half) - inner
      let d = hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - rad
      let cover = clamp(0.5 - d, 0.0, 1.0)
      result.px[y * n + x] = if cover <= 0: 0'u32
                             else: (square.px[y * n + x] and 0x00ffffff'u32) or
                                   (uint32(cover * 255 + 0.5) shl 24)
  result.opaque = false
  result.changed()

proc sampled(b: Bitmap; u, v: float): tuple[r, g, b: float] =
  ## The picture at (u, v), each 0 .. 1 across it, between its pixels.
  let fx = clamp(u * float(b.w) - 0.5, 0.0, float(b.w - 1))
  let fy = clamp(v * float(b.h) - 0.5, 0.0, float(b.h - 1))
  let x0 = int(fx)
  let y0 = int(fy)
  let x1 = min(b.w - 1, x0 + 1)
  let y1 = min(b.h - 1, y0 + 1)
  let ax = fx - float(x0)
  let ay = fy - float(y0)
  template at(x, y, sh: int): float = float((b.px[y * b.w + x] shr sh) and 255)
  template ch(sh: int): float =
    (at(x0, y0, sh) * (1 - ax) + at(x1, y0, sh) * ax) * (1 - ay) +
    (at(x0, y1, sh) * (1 - ax) + at(x1, y1, sh) * ax) * ay
  (ch(16), ch(8), ch(0))

proc posterOf*(square, blur: Bitmap; w, h: int): Bitmap =
  ## The tall card's body, `w` x `h` (taller than wide): the artwork across its top, going
  ## over into its own blur -- which fills the rest -- from the middle of the artwork down.
  if square == nil or blur == nil or w <= 0 or h <= w: return nil
  result = newBitmap(w, h)
  for y in 0 ..< h:
    # how much of the sharp picture is left on this row: all of it down to 0.5 of the
    # artwork's height, none from 0.97
    let k = clamp((float(y) / float(w) - 0.5) / 0.47, 0.0, 1.0)
    let sharp = 1 - k * k * (3 - 2 * k)
    for x in 0 ..< w:
      let u = (float(x) + 0.5) / float(w)
      let soft = sampled(blur, u, (float(y) + 0.5) / float(h))
      var c = soft
      if sharp > 0:
        let s = sampled(square, u, (float(y) + 0.5) / float(w))
        c = (s.r * sharp + soft.r * (1 - sharp), s.g * sharp + soft.g * (1 - sharp),
             s.b * sharp + soft.b * (1 - sharp))
      result.px[y * w + x] = 0xff000000'u32 or (uint32(clamp(int(c.r + 0.5), 0, 255)) shl 16) or
                             (uint32(clamp(int(c.g + 0.5), 0, 255)) shl 8) or
                             uint32(clamp(int(c.b + 0.5), 0, 255))
  result.opaque = true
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
    if p.fade >= 1:
      p.prevArt = nil
      p.prevCover = nil
      p.prevBlur = nil
      p.prevPoster = nil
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

proc eased*(p: Player): float =
  ## How far the new pictures have come in, 0 .. 1: quick, then settling.
  1 - pow(1 - clamp(p.fade, 0.0, 1.0), 3)

proc drawCover*(p: Player; cx, cy, side: float; dark: bool; badge = true) =
  ## The card's cover at (cx, cy), `side` across, alive while it plays as the record's
  ## artwork is: it swells and sways a little, its colour breathes round it; a new track's
  ## cover grows in as the last one fades. The playing app's icon is a badge at its corner.
  let e = p.eased
  let swell = 1 + 0.018 * sin(p.artPhase * 1.3) * p.speed
  let sway = 0.03 * sin(p.artPhase * 0.6) * p.speed
  if p.speed > 0.01 and (p.cover != nil or p.prevCover != nil):
    let g = side * (1.0 + 0.10 + 0.03 * sin(p.artPhase * 2.2))
    roundRect(rect(int(cx - g / 2), int(cy - g / 2), int(g), int(g)), g * 0.25,
              faded(p.accent, p.speed * (0.20 + 0.14 * sin(p.artPhase * 2.2))), true)
  if e < 1 and p.prevCover != nil:
    let k = swell * (1 + 0.10 * e)
    drawBitmapTurned(p.prevCover, cx, cy, side * k, side * k, sway, int((1 - e) * 255))
  if p.cover != nil:
    let k = swell * (0.82 + 0.18 * e)
    drawBitmapTurned(p.cover, cx, cy, side * k, side * k, sway, int(e * 255))
  elif e >= 1 or p.prevCover == nil:
    roundRect(rect(int(cx - side / 2), int(cy - side / 2), int(side), int(side)), side * 0.23,
              p.accent, true)
    let st = style(size = side / 26)
    let w = textWidth(nfMusic, st)
    text(int(cx) - w div 2, int(cy) - lineHeight(st) div 2 + int(2.5 * sin(p.artPhase * 1.6)),
         nfMusic, white(225), st)
  if badge and p.appIcon != nil:
    let br = max(9.0, side * 0.2)
    let bx = cx + side / 2 - br * 0.55
    let by = cy + side / 2 - br * 0.55
    disc(bx, by + 1.5, br + 1, black(60))
    disc(bx, by, br, if dark: color(58, 59, 65) else: color(255, 255, 255))
    drawBitmapTurned(p.appIcon, bx, by, 2 * br * 0.86, 2 * br * 0.86)

proc drawBody*(p: Player; now, before: Bitmap; cx, cy, w, h: float; alive = false) =
  ## A card's body in the rectangle about (cx, cy) -- to be drawn in a mask of its shape: the
  ## picture before under the new one coming in; `alive`: a little larger and swaying slowly
  ## while it plays (larger always: its edges never show).
  let e = p.eased
  let k = if alive: 1.035 + 0.012 * sin(p.artPhase * 0.5) * p.speed else: 1.0
  let turn = if alive: 0.006 * sin(p.artPhase * 0.35) * p.speed else: 0.0
  if e < 1 and before != nil: drawBitmapTurned(before, cx, cy, w * k, h * k, turn)
  if now != nil: drawBitmapTurned(now, cx, cy, w * k, h * k, turn, (if before != nil: int(e * 255) else: 255))
