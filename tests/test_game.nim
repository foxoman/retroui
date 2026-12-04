## retroui/game (0.97): the game's screen as big as whole pixels allow, sprites from a sheet's
## frames -- mirrored, tinted, faded, turned, by depth --, a fixed step whatever the frames, the
## keys held, a box landing on tiles and stopped by a wall, many things meeting many through a
## grid, particles living their steps, an animation's frames.

import std/math
import retroui
import retroui/game
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Game", W, H)

# (a sheet of two frames of 4 x 4: the first red with its right half green, the second blue)
let pic = newBitmap(8, 4)
for y in 0 ..< 4:
  for x in 0 ..< 8:
    pic.px[y * 8 + x] = if x >= 4: 0xFF0000FF'u32 elif x >= 2: 0xFF00FF00'u32 else: 0xFFFF0000'u32
changed(pic)
let sheet = spriteSheet(pic, 4, 4)
check sheet.count == 2 and frameRect(sheet, 1) == rect(4, 0, 4, 4), "a sheet cut into its frames"

var sprites: seq[Sprite]
var screenAt: Rect
view = proc () =
  screenAt = gameScreen(160, 120, color(0, 0, 0))
  drawSprites(sheet, sprites)

proc at(gx, gy: float): uint32 =
  ## (the window's pixel in the middle of the game's pixel gx, gy)
  let v = gameView()
  px(int(v.x + (gx + 0.5) * v.k), int(v.y + (gy + 0.5) * v.k))

sprites = @[Sprite(x: 10, y: 10), Sprite(x: 30, y: 10, frame: 1)]
run(2)
let v = gameView()
check v.k == floor(v.k) and v.k >= 1 and v.w == 160 and v.h == 120 and
      screenAt.w >= 160 * int(v.k) and screenAt.w <= 160 * int(v.k) + 1,
      "the game's 160 x 120 at " & $int(v.k) & " screen pixels to one of its own, whole"
check at(10, 10) == 0xFF0000'u32 and at(13, 10) == 0x00FF00'u32 and at(31, 11) == 0x0000FF'u32,
      "sprites drawn from their frames, each pixel crisp"
check at(14, 10) == 0 and at(9, 10) == 0, "...and nothing beside them"

sprites = @[Sprite(x: 10, y: 10, flipX: true)]
run(2)
check at(10, 10) == 0x00FF00'u32 and at(13, 10) == 0xFF0000'u32, "mirrored across"

sprites = @[Sprite(x: 10, y: 10, frame: 1, tint: color(255, 255, 255, 255)),
            Sprite(x: 20, y: 10, tint: color(0, 0, 0, 255)),
            Sprite(x: 30, y: 10, frame: 1, fade: 0.5)]
run(2)
check at(10, 10) == 0x0000FF'u32 and at(20, 10) == 0 and
      ((at(30, 10) and 255) in 120'u32 .. 135'u32), "tinted white: as it is; black: black; half faded"

sprites = @[Sprite(x: 10, y: 10, frame: 1, depth: 2), Sprite(x: 10, y: 10, depth: 1)]
run(2)
check at(10, 10) == 0x0000FF'u32, "drawn by depth: the deeper one over"

sprites = @[Sprite(x: 50, y: 50, w: 8, h: 8, frame: 1, angle: PI / 4)]
run(2)
check at(54, 54) == 0x0000FF'u32 and at(50, 50) == 0, "turned round its middle: its corner gone"

camera = (x: 40.0, y: 0.0)
sprites = @[Sprite(x: 50, y: 10, frame: 1), Sprite(x: 0, y: 0, frame: 1, fixed: true)]
run(2)
check at(10, 10) == 0x0000FF'u32 and at(0, 0) == 0x0000FF'u32,
      "the camera moved: the world with it, what is fixed where it was"
camera = (x: 0.0, y: 0.0)
let gp = gamePoint(int(v.x + 20.5 * v.k), int(v.y + 7.5 * v.k))
check abs(gp.x - 20.5) < 1 / v.k and abs(gp.y - 7.5) < 1 / v.k,
      "a point of the window in the game's pixels (" & $gp.x & ", " & $gp.y & ")"

# ---- a fixed step -------------------------------------------------------------------------------

var steps = 0
view = proc () =
  discard gameScreen(160, 120)
  for s in gameSteps(60): inc steps
run(3)
steps = 0
run(60)                        # (a second: 60 frames 16 ms apart)
check steps in 55 .. 62, "60 steps a second of frames 16 ms apart (" & $steps & ")"
steps = 0
view = proc () =
  discard gameScreen(160, 120)
  for s in gameSteps(30): inc steps
run(60)
check steps in 26 .. 32, "...30 a second asked: 30 (" & $steps & ")"
gamePaused = true
steps = 0
run(30)
check steps == 0, "paused: none"
gamePaused = false
check animFrame(4, 3, fps = 10, startMs = gameMs - 250) == 6 and
      animFrame(4, 3, fps = 10, loop = false, startMs = gameMs - 1000) == 6 and
      animFrame(4, 3, fps = 10, startMs = gameMs - 300) == 4, "an animation's frame on the game's time"

# ---- keys held -----------------------------------------------------------------------------------

queue.add Event(kind: KeyDownEvent, key: KeyRight)
run(2)
check held(KeyRight) and not held(KeyLeft), "a key held"
queue.add Event(kind: KeyUpEvent, key: KeyRight)
run(1)
check not held(KeyRight), "...let go"
queue.add Event(kind: KeyDownEvent, key: KeyLeft)
queue.add Event(kind: WindowFocusLostEvent)
run(2)
check not held(KeyLeft), "the window's focus lost: none held"
check not pad(7).connected and pad(7).buttons.card == 0, "a game controller that is not there: none"

# ---- collisions ---------------------------------------------------------------------------------

var level = tileLayer(20, 10, 16)
for c in 0 ..< 20: level[c, 8] = 1           # (the floor)
level[10, 7] = 1                              # (a wall's block)
var b = (x: 20.0, y: 0.0, w: 12.0, h: 14.0)
var landed = false
for i in 0 ..< 200:
  if moveBy(level, b, 0, 3).hitY:
    landed = true
    break
check landed and b.y == 8 * 16 - 14, "a box falling lands on the floor (" & $b.y & ")"
var hitWall = false
for i in 0 ..< 200:
  if moveBy(level, b, 2.5, 0).hitX:
    hitWall = true
    break
check hitWall and b.x == 10 * 16 - 12, "...walks into the wall and stops at it (" & $b.x & ")"
check tileAt(level, 165, 120) == 1 and tileAt(level, 5, 5) == -1, "the tile under a point"

var grid = SpatialGrid(cell: 32)
var boxes: seq[tuple[x, y, w, h: float]]
for i in 0 ..< 400: boxes.add (float(i mod 20) * 40, float(i div 20) * 40, 10.0, 10.0)
grid.clear()
for i, bx in boxes: grid.add(i, bx)
var meet: seq[int]
for j in grid.near((x: 75.0, y: 75.0, w: 10.0, h: 10.0)):
  if overlaps(boxes[j], (x: 75.0, y: 75.0, w: 10.0, h: 10.0)): meet.add j
var all: seq[int]
for i, bx in boxes:
  if overlaps(bx, (x: 75.0, y: 75.0, w: 10.0, h: 10.0)): all.add i
check meet == all and meet.len == 1, "many meeting many through a grid: the one it meets, found"
check circlesMeet(0, 0, 5, 9, 0, 5) and not circlesMeet(0, 0, 5, 11, 0, 5), "circles meeting"

# ---- particles -----------------------------------------------------------------------------------

var sparks = Particles(gravity: 0.1)
sparks.burst(80, 60, n = 50, life = 20)
check sparks.items.len == 50, "a burst of 50"
for i in 0 ..< 40: sparks.step()
check sparks.items.len == 0, "...gone when their life is lived"

echo "game: ", passed, " checks passed"
