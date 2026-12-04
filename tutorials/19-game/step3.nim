import std/random
import retroui
import retroui/game

proc sheetPic(): Bitmap =
  result = newBitmap(32, 16)
  for y in 2 .. 13:
    let half = (y - 2) div 2 + 1
    for x in 8 - half .. 7 + half: result.px[y * 32 + x] = 0xFF8FD3FF'u32
  for y in 0 ..< 16:
    for x in 0 ..< 16:
      if abs(x - 8) + abs(y - 8) < 6: result.px[y * 32 + 16 + x] = 0xFFFFD040'u32
  changed(result)

let sheet = spriteSheet(sheetPic(), 16, 16)
let ding = makeTone(1320, 70, volume = 0.3, wave = wTriangle)
var hero = Sprite(x: 152, y: 150)
var stars: seq[Sprite]
var sparks = Particles(gravity: 0.05)
var score = 0

app "Catch", 660, 400:
  gameScreen(320, 180, color(8, 10, 24))
  # (pause: P or a controller's Start)
  if pressed(KeyP) or padPressed(pbStart): gamePaused = not gamePaused
  for step in gameSteps():
    let p = pad()                              # a game controller: its stick and cross
    if held(KeyLeft) or p.left: hero.x -= 2
    if held(KeyRight) or p.right: hero.x += 2
    if ui.touch and ui.mouseDown:              # a finger: the ship goes where it is
      hero.x += clamp(gamePoint(ui.mx, ui.my).x - (hero.x + 8), -2.5, 2.5)
    hero.x = clamp(hero.x, 0, 320 - 16)
    if rand(1.0) < 0.03: stars.add Sprite(x: rand(304.0), y: -16, frame: 1)
    var i = 0
    while i < stars.len:
      stars[i].y += 1.2
      stars[i].angle += 0.05
      if overlaps(box(stars[i], sheet), box(hero, sheet)):
        inc score
        sparks.burst(stars[i].x + 8, stars[i].y + 8, n = 16)
        discard playSound(ding)
        stars.del i
      elif stars[i].y > 180: stars.del i
      else: inc i
    sparks.step()
  drawSprites(sheet, stars)
  drawSprite(sheet, hero)
  drawParticles(sparks)
  let at = gameRect(4, 4, 1, 1)
  text(at.x, at.y, "Stars " & $score & (if gamePaused: "  (paused)" else: ""), color(240, 240, 255),
       bold = true)
#> queue.add Event(kind: KeyDownEvent, key: KeyRight)
#> frames(300)
#> queue.add Event(kind: KeyUpEvent, key: KeyRight)
#> shot("19-game--step3")
