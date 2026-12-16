# Lesson 19: A game

**Level:** intermediate · **Time:** 30 minutes · **You make:** Catch -- a ship at the foot of the screen that catches the stars that fall, with the keys, a game controller or a finger, a score, sparks and a chime

![The ship at the foot of the screen, stars falling, the score at the top](step3.png)

A game made with Retro Nim UI is an app like the others: the same `app` block, run once a frame. `retroui/game` adds what a game needs -- a screen of the game's own pixels, a fixed step for its logic, the keys held, game controllers, sprites, collisions, particles. The whole game of this lesson, with rocks to dodge and lives, is [examples/starcatch.nim](../../examples/starcatch.nim).

## Step 1: a screen and a ship that moves

```nim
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
```

![A dark screen with a small blue ship near its foot](step1.png)

- `gameScreen(320, 180, ...)` is the game's own 320 x 180 pixels, made as many whole times bigger as the window holds -- crisp pixels, bars beside them. From there on, positions are the game's pixels.
- `gameSteps()` runs the game's logic 60 times a second whatever the display: twice in a frame on a 30 Hz screen, once in two on a 120 Hz one. The same game everywhere; none while the window is hidden.
- `held(KeyLeft)` is true while the key is down -- not once per press, as `pressed` is.
- `spriteSheet(picture)` makes a picture something to draw sprites from; `drawSprites(sheet, [hero])` draws them where they are. A `Sprite` is a plain object: its place, its size, its frame, its turn.

## Step 2: stars, a score, sparks

```nim
import std/random
import retroui
import retroui/game

proc sheetPic(): Bitmap =
  ## (two frames of 16 x 16: the ship, a star)
  result = newBitmap(32, 16)
  for y in 2 .. 13:
    let half = (y - 2) div 2 + 1
    for x in 8 - half .. 7 + half: result.px[y * 32 + x] = 0xFF8FD3FF'u32
  for y in 0 ..< 16:
    for x in 0 ..< 16:
      if abs(x - 8) + abs(y - 8) < 6: result.px[y * 32 + 16 + x] = 0xFFFFD040'u32
  changed(result)

let sheet = spriteSheet(sheetPic(), 16, 16)
var hero = Sprite(x: 152, y: 150)
var stars: seq[Sprite]
var sparks = Particles(gravity: 0.05)
var score = 0

app "Catch", 660, 400:
  gameScreen(320, 180, color(8, 10, 24))
  for step in gameSteps():
    if held(KeyLeft): hero.x -= 2
    if held(KeyRight): hero.x += 2
    hero.x = clamp(hero.x, 0, 320 - 16)
    if rand(1.0) < 0.03: stars.add Sprite(x: rand(304.0), y: -16, frame: 1)
    var i = 0
    while i < stars.len:
      stars[i].y += 1.2
      if overlaps(box(stars[i], sheet), box(hero, sheet)):
        inc score
        sparks.burst(stars[i].x + 8, stars[i].y + 8, n = 16)
        stars.del i
      elif stars[i].y > 180: stars.del i
      else: inc i
    sparks.step()
  drawSprites(sheet, stars)
  drawSprite(sheet, hero)
  drawParticles(sparks)
  let at = gameRect(4, 4, 1, 1)
  text(at.x, at.y, "Stars " & $score, color(240, 240, 255), bold = true)
```

![Stars falling, the ship catching one in a burst of sparks, the score](step2.png)

- The sheet has two frames of 16 x 16 side by side: `spriteSheet(pic, 16, 16)` cuts it, and a sprite's `frame` picks one (`frame: 1`, the star).
- `box(sprite, sheet)` is where a sprite is and its size; `overlaps(a, b)` says two boxes meet.
- `Particles` are sparks: `burst` makes them, `step` moves them each step, `drawParticles` draws them fading.
- `gameRect` turns the game's pixels into the window's, for the kit's own drawing over the game -- here the score with `text`.
- All the stars are drawn by one `drawSprites`: one batch for the GPU, a few rows at a time for the processor.

## Step 3: a controller, a finger, sounds, a pause

```nim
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
```

![The ship at the right, stars turning as they fall](step3.png)

- `pad()` is the first game controller -- Xbox's, PlayStation's, Switch's, on every system and in a browser --; `p.left` and `p.right` are its stick or its cross. `padPressed(pbStart)` is its Start button pressed this frame.
- On a phone, `ui.touch` is true and `ui.mouseDown` while a finger is on the screen; `gamePoint` turns where it is into the game's pixels.
- `makeTone` makes a short sound once; `playSound` plays it at once, mixed with any other.
- `gamePaused = true` stops the steps; the frames are still drawn (the word "paused").
- A sprite's `angle` turns it round its middle; `tint`, `fade`, `flipX` and `depth` are there too.

## What's next

- [examples/starcatch.nim](../../examples/starcatch.nim): rocks, lives, a tile layer of far stars drifting, a game over.
- `retroui/game`'s tile layers (`tileLayer`, `drawTiles`, `moveBy` against solid tiles: a platformer), `follow` for a camera over a world bigger than the screen, `SpatialGrid` for many things meeting many.
- `retroapk tutorials/19-game/step3.nim` makes it an APK; `retrokit web` a page.

Next: [Lesson 20, Fast and light](../20-fast-and-light/) -- the app measured, and made faster where the numbers say.
