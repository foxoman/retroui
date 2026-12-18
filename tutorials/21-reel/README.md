# Lesson 21: A strip that bends

**Level:** advanced · **Time:** 25 minutes · **You learn:** a control of your own that a finger drags, a value thrown and sprung to a step, a picture drawn over a mesh, photos read off the frame

A strip of photos you drag sideways with a finger -- thrown, it glides and settles on a photo; at the sides the strip bends away. This lesson builds one in three steps, the strip round a drum; [examples/reel.nim](../../examples/reel.nim) is the whole app, its strip bending into a narrow neck.

![The strip bent at its sides, the middle card flat, the others shaded as they turn away](step2.png)

## Step 1: dragged and thrown

```nim
import retroui, retroui/motion

var sel = 0                                   # the card shown: the app's, the strip springs to it

app "Strip", 390, 520:
  setBareWindow()                             # no title bar of the kit's, no padding
  let whole = canvas(0, remainingH())         # all of the window, to draw in
  fill(whole, color(16, 16, 20))
  let hit = interact(idOf("strip"), whole, focusable = false, drags = true)
  if keyHit(KeyLeft): sel = max(0, sel - 1)
  if keyHit(KeyRight): sel = min(11, sel + 1)
  let pitch = float(dp(172))
  let f = flung(hit, sel, pitch, 0 .. 11)     # dragged, thrown, sprung to a card
  let cx = float(whole.x + whole.w div 2)
  for i in 0 .. 11:
    let x = cx + float(i) * pitch - f.pos
    let r = rect(int(x) - dp(80), whole.y + dp(60), dp(160), dp(220))
    roundRect(r, float(dp(12)), color(60 + i * 15, 90, 200 - i * 10))
```

![Cards in a row, the second in the middle](step1.png)

`setBareWindow()` takes the kit's title bar and padding away, and `canvas(0, remainingH())` is all of the window to draw in -- a page drawn whole by hand.

`interact(id, r, drags = true)` makes the window one control of your own. **`drags = true` matters on a phone**: without it, a finger that moves a few pixels pans the page under it, and the control's drag ends; the mouse would drag fine, so you would never see it on a desktop. A slider keeps its finger the same way.

`flung(hit, sel, pitch, 0 .. 11)` is the strip's place, in pixels: it follows the finger, goes a third of the way past the ends, and let go it springs -- with the speed it was thrown at -- to the nearest card, which it writes into `sel`. Set `sel` yourself (the arrow keys here) and it springs there. It asks for frames only while it moves. `color(60 + i * 15, 90, 200 - i * 10)` takes numbers from a calculation, each kept to 0 .. 255.

## Step 2: bent at the sides

```nim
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
```

![The strip bent at its sides, the middle card flat, the others shaded as they turn away](step2.png)

`drawBitmapMesh(picture, cols, rows, pos, tints = tints)` draws a picture over a grid of `cols` x `rows` cells whose corners are `pos`: each cell is two triangles of the picture, so the picture bends as the points do. Here each card is ten columns: `bend` puts each column's edge flat in the middle and round a cylinder past it, smaller and darker as it turns away -- the shade is each corner's tint, mixed across the cells. On the GPU it is one draw; the CPU draws the same pixels.

The cards are drawn the furthest first, so the one in the middle is on top. `pos` and `tints` are kept and filled again each frame: nothing is made while the strip moves.

## Step 3: your photos

```nim
import retroui, retroui/[personal, jobs]

var list: Job[seq[PhotoItem]]
var pics: seq[Job[Bitmap]]
var asked = false

app "Photos", 390, 520:
  if not asked:
    asked = true
    if photosAllowed() == paAsk: askPhotos()  # the system's own question, once
  if list == nil and photosAllowed() == paYes: list = photosJob(12)
  if list != nil and list.done and pics.len == 0:
    for p in list.value: pics.add photoPictureJob(p, 720)   # each read on a worker
  for j in pics:
    if j.done and j.value != nil: drawBitmapCover(place(dp(160), dp(220)), j.value)
```

`photosJob` and `photoPictureJob` read the photos on a worker thread -- the system's list, then each picture --, and the frame goes on meanwhile; each answer comes in a later frame (`done`, then `value`). On Android the picture comes straight from the system's decoder as pixels. `photosAllowed()` and `askPhotos()` ask once, with the system's own question; `retroapk` adds the permission by itself.

[examples/reel.nim](../../examples/reel.nim) puts the three together: its own `bend`, the strip narrowing into a neck at both sides; the photos read one at a time, the nearest to the middle first, the far ones let go; a photo cut to the card's shape (`tex`, where each corner is in the picture); the wheel a photo at a time; the system's question asked by a button.

```sh
nim c -r -d:release -d:useMalloc reel.nim
retroapk reel.nim --name:"Reel" --id:net.foxoman.reel
```

## What you learned

- A control of your own that is dragged takes `drags = true`, or a finger loses it on a phone.
- `flung` drags a value along steps, throws it and springs it to one -- the step is the app's.
- `drawBitmapMesh` draws a picture bent, curled or leaning, shaded by its corners' tints.
- What the system takes a while to give -- photos -- is read off the frame with a job.

Next: [Lesson 22, An effect of your own, and things that move](../22-shader-motion/) -- a shader of the app's own, a thing along a line, a shape into another.
