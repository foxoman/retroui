#> key(KeyRight)
#> frames(40)
#> shot("21-reel--step2")
import std/math
import retroui, retroui/motion

proc card(i: int): Bitmap =                   # a picture for each card, made by the code
  result = newBitmap(80, 110)
  for y in 0 ..< 110:
    for x in 0 ..< 80:
      result.px[y * 80 + x] = 0xFF000000'u32 or uint32(60 + i * 15) shl 16 or
                              uint32(x + y) shl 8 or uint32(200 - i * 10)
  changed(result)

proc bend(s, flat, radius: float): tuple[x, scale, shade: float] =
  ## where a point `s` pixels along the strip is: flat in the middle, then round a cylinder
  let a = abs(s)
  if a <= flat: return (s, 1.0, 1.0)
  let th = min((a - flat) / radius, PI / 2 - 0.05)
  let z = radius * (1 - cos(th))
  (copySign(flat + radius * sin(th), s), 1 / (1 + z / (radius * 2.5)), 0.35 + 0.65 * cos(th))

var cards: seq[Bitmap]
for i in 0 .. 11: cards.add card(i)
var sel = 0
var pos: seq[(float, float)]                  # a card's corners and their shades: kept
var tints: seq[uint32]

app "Strip", 390, 520:
  setBareWindow()
  let whole = canvas(0, remainingH())
  fill(whole, color(16, 16, 20))
  let hit = interact(idOf("strip"), whole, focusable = false, drags = true)
  if keyHit(KeyLeft): sel = max(0, sel - 1)
  if keyHit(KeyRight): sel = min(11, sel + 1)
  let (w, h) = (float(dp(160)), float(dp(220)))
  let pitch = w + float(dp(12))
  let f = flung(hit, sel, pitch, 0 .. 11)
  let (cx, cy) = (float(whole.x + whole.w div 2), float(whole.y + dp(170)))
  let mid = int(round(f.pos / pitch))
  for d in countdown(11, 0):                  # the furthest first: the middle one on top
    for k in 0 .. 1:
      let i = if k == 0: mid - d else: mid + d
      if i < 0 or i > 11 or (d == 0 and k == 1): continue
      pos.setLen(0)
      tints.setLen(0)
      for row in 0 .. 1:
        for c in 0 .. 10:
          let s = float(i) * pitch - f.pos - w / 2 + w * float(c) / 10
          let b = bend(s, w / 2 + float(dp(6)), float(whole.w) * 0.22)
          pos.add (cx + b.x, cy + (float(row) - 0.5) * h * b.scale)
          let v = uint32(b.shade * 255)
          tints.add 0xFF000000'u32 or v shl 16 or v shl 8 or v
      drawBitmapMesh(cards[i], 10, 1, pos, tints = tints)
