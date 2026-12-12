## Star Catch: a small game made with retroui/game -- a ship at the foot of the screen catches
## the stars that fall and dodges the rocks. Arrows or A and D, a game controller's stick or
## cross, or a finger on a phone; Space, Enter or the controller's A starts again; P, Esc or
## Start pauses. Its pictures are drawn by the code below: no files.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/math
import retroui
import retroui/game

const
  GameW = 320
  GameH = 180
  Frame = 16                     # (each picture of the sheet: 16 x 16)

proc makeSheet(): Bitmap =
  ## (the sheet: two frames of the ship, its flame flickering; four of a star, turning its
  ## shine; a rock; a dot of the far stars behind)
  result = newBitmap(8 * Frame, Frame)
  template put(f, x, y: int; c: uint32) =
    if x in 0 ..< Frame and y in 0 ..< Frame: result.px[y * result.w + f * Frame + x] = c
  for f in 0 .. 1:                               # the ship
    for y in 2 .. 11:
      let half = (y - 2) div 2 + 1
      for x in 8 - half .. 7 + half: put(f, x, y, 0xFF8FD3FF'u32)
    for x in 6 .. 9: put(f, x, 6, 0xFF2050A0'u32)
    for y in 12 .. 13 + f * 2:
      put(f, 7, y, 0xFFFFB040'u32); put(f, 8, y, 0xFFFFE080'u32)
  for f in 0 .. 3:                               # a star, its shine turning
    let a = float(f) * PI / 8
    for y in 0 ..< Frame:
      for x in 0 ..< Frame:
        let dx = float(x) - 7.5
        let dy = float(y) - 7.5
        let r = sqrt(dx * dx + dy * dy)
        let t = arctan2(dy, dx) + a
        if r < 3.0 + 4.0 * pow(abs(cos(t * 2.5)), 6.0):
          put(2 + f, x, y, if r < 2.5: 0xFFFFFFFF'u32 else: 0xFFFFD040'u32)
  for y in 0 ..< Frame:                          # a rock
    for x in 0 ..< Frame:
      let dx = float(x) - 7.5
      let dy = float(y) - 7.5
      if dx * dx + dy * dy < 42 + 8 * sin(float(x * 3 + y)):
        put(6, x, y, if (x + y) mod 5 == 0: 0xFF6A5A50'u32 else: 0xFF8C7A6C'u32)
  put(7, 7, 7, 0xFF9090C0'u32)                    # a far star
  changed(result)

let sheet = spriteSheet(makeSheet(), Frame, Frame)
let ding = makeTone(1320, 70, volume = 0.3, wave = wTriangle)
let bump = makeTone(110, 220, volume = 0.4, wave = wSquare)

type Thing = object
  s: Sprite
  vy, spin: float
  rock: bool

var
  ship = Sprite(x: GameW / 2 - 8, y: GameH - 22)
  things: seq[Thing]
  sparks = Particles(gravity: 0.04, drag: 0.02)
  sky = tileLayer(GameW div Frame + 1, 40, Frame)
  score, best = 0
  lives = 3
  over = false
  seed = 7'u32

proc rnd(): float =
  seed = seed * 1664525'u32 + 1013904223'u32
  float(seed shr 8) / float(1 shl 24)

for r in 0 ..< sky.rows:
  for c in 0 ..< sky.cols:
    if rnd() < 0.12: sky[c, r] = 7

proc restart() =
  things.setLen(0)
  sparks.items.setLen(0)
  score = 0
  lives = 3
  over = false
  ship.x = GameW / 2 - 8

proc update() =
  ## (one step: a 60th of a second)
  if over: return
  let p = pad()
  var dx = 0.0
  if held(KeyLeft) or held(KeyA) or p.left: dx -= 2.2
  if held(KeyRight) or held(KeyD) or p.right: dx += 2.2
  if ui.mouseDown and ui.touch:                  # (a finger: the ship goes where it is)
    let f = gamePoint(ui.mx, ui.my, fixed = true)
    dx = clamp(f.x - (ship.x + 8), -2.6, 2.6)
  ship.x = clamp(ship.x + dx, 0, GameW - Frame)
  ship.frame = animFrame(0, 2, fps = 12)
  # (something new falls now and then, faster as the score grows)
  if rnd() < 0.035 + float(score) * 0.0004:
    let rock = rnd() < 0.3
    things.add Thing(s: Sprite(x: rnd() * float(GameW - Frame), y: -Frame,
                               frame: if rock: 6 else: 2),
                     vy: 0.7 + rnd() * 0.8 + float(score) * 0.01, spin: rnd() * 0.1 - 0.05,
                     rock: rock)
  let me = (x: ship.x + 3, y: ship.y + 3, w: 10.0, h: 10.0)
  var i = 0
  while i < things.len:
    template t: untyped = things[i]
    t.s.y += t.vy
    if t.rock: t.s.angle += t.spin
    else: t.s.frame = 2 + animFrame(0, 4, fps = 8, startMs = float(i) * 37)
    if overlaps(me, (x: t.s.x + 3, y: t.s.y + 3, w: 10.0, h: 10.0)):
      if t.rock:
        dec lives
        sparks.burst(t.s.x + 8, t.s.y + 8, n = 40, speed = 2.5, color = color(255, 120, 80))
        discard playSound(bump)
        if lives <= 0:
          over = true
          best = max(best, score)
      else:
        inc score
        sparks.burst(t.s.x + 8, t.s.y + 8, n = 16, speed = 1.6, life = 30)
        discard playSound(ding)
      things.del i
      continue
    if t.s.y > GameH:
      things.del i
      continue
    inc i
  sparks.step()

# (the score's lines made again only when it changed: nothing made a frame)
var
  hudOf, overOf = (-1, -1)
  hudText, overText: string

app "Star Catch", 960, 600:
  discard gameScreen(GameW, GameH, color(8, 10, 24), color(0, 0, 0))
  if pressed(KeyP) or pressed(KeyEsc) or padPressed(pbStart): gamePaused = not gamePaused
  if over and (pressed(KeySpace) or pressed(KeyEnter) or padPressed(pbA) or
               (ui.touch and ui.mouseDown)):
    restart()
  for step in gameSteps():
    update()
  # (the far stars drift down: the layer's place moves with the game's time)
  let drift = (gameMs / 40) mod float(sky.rows * Frame - GameH)
  drawTiles(sheet, sky, y = drift - float(sky.rows * Frame - GameH))
  for t in things: drawSprite(sheet, t.s)
  drawSprite(sheet, ship)
  drawParticles(sparks)
  let white = color(240, 240, 255)
  let top = gameRect(4, 3, 1, 1, fixed = true)
  if hudOf != (score, lives):
    hudOf = (score, lives)
    hudText = "Stars " & $score & "   Lives " & $lives
  text(top.x, top.y, hudText, white, bold = true)
  if over:
    let r = gameRect(GameW / 2 - 70, GameH / 2 - 14, 140, 28, fixed = true)
    fill(r, color(0, 0, 0, 180))
    if overOf != (score, best):
      overOf = (score, best)
      overText = "Caught " & $score & " (best " & $best & ")"
    text(r.x + 8, r.y + 4, overText, white, bold = true)
    let hint = if ui.touch: "Tap to play again" else: "Space to play again"
    text(r.x + 8, r.y + r.h div 2 + 2, hint, white)
  elif gamePaused:
    let r = gameRect(GameW / 2 - 30, GameH / 2 - 8, 60, 16, fixed = true)
    text(r.x, r.y, "Paused", white, bold = true)
