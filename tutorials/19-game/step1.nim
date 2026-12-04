import retroui
import retroui/game

proc ship(): Bitmap =
  ## (a ship of 16 x 16, drawn by the code: no picture file)
  result = newBitmap(16, 16)
  for y in 2 .. 13:
    let half = (y - 2) div 2 + 1
    for x in 8 - half .. 7 + half: result.px[y * 16 + x] = 0xFF8FD3FF'u32
  changed(result)

let sheet = spriteSheet(ship())
var hero = Sprite(x: 152, y: 150)

app "Catch", 660, 400:
  gameScreen(320, 180, color(8, 10, 24))       # the game's 320 x 180, whole pixels bigger
  for step in gameSteps():                     # 60 steps a second, whatever the display
    if held(KeyLeft): hero.x -= 2
    if held(KeyRight): hero.x += 2
    hero.x = clamp(hero.x, 0, 320 - 16)
  drawSprites(sheet, [hero])
#> queue.add Event(kind: KeyDownEvent, key: KeyRight)
#> frames(40)
#> queue.add Event(kind: KeyUpEvent, key: KeyRight)
#> shot("19-game--step1")
