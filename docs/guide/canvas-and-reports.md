# Canvas and reports

[The guide](../controls.md) · Before: [HTML, Markdown and rich text](html-markdown-and-rich-text.md) · Next: [Feeds, games and animation](feeds-games-and-animation.md)

## beginView, endView, viewBand, viewBar

(0.99.49) The frame of a control of your own whose content runs to its edges -- rows, a page, a map --, as a table and a tree have it: 3.1's sunken frame in Classic; in the newer looks round corners and a hairline, cut in the color of what it is on, over whatever you drew. `beginView(r, back)` draws the face, `viewBand(v, part, color)` a band of it that touches the edge (a header, a gutter), `endView(v)` the corners. Its scroll bar is within that frame: `scrollBarFor(..., viewBar(r), ..., paint = not glassLook())` moves it, `scrollBarPaint` draws it over the face; the rows are `barRoom()` narrower.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![beginView, endView, viewBand, viewBar, normal](../controls/viewframe-normal.png) | ![beginView, endView, viewBand, viewBar, touch screen](../controls/viewframe-touch-screen.png) | ![beginView, endView, viewBand, viewBar, dark scheme](../controls/viewframe-dark-scheme.png) |

In the newer looks:

| Glass | Harmony, dark |
|---|---|
| ![beginView, endView, viewBand, viewBar: Glass](../controls/viewframe-glass.png) | ![beginView, endView, viewBand, viewBar: Harmony, dark](../controls/viewframe-harmony-dark.png) |

| Lumen |
|---|
| ![beginView, endView, viewBand, viewBar: Lumen](../controls/viewframe-lumen.png) |

```nim
let rooms = ["101  Sea view", "102  Garden", "103  Suite", "104  Family",
             "105  Twin", "106  Sea view"]
var roomsY = 0

let r = canvas(0, 118)
let id = idOf(roomsY, "rooms")
let (hdr, rowH, late) = (24, 21, glassLook())
let view = r.h - 2 - hdr
let maxY = max(0, rooms.len * rowH - view)
let lane = viewBar(r, before = (
  if late:
    hdr
  else:
    0
  ))
scrollBarFor(id + 9, id, lane, true, roomsY, maxY, view - rowH, rowH,
             paint = not late)
scrollWheel(id, roomsY, maxY, r, 3 * rowH)
scrollTick(id, roomsY, maxY)
let v = beginView(rect(r.x, r.y, r.w -
    (
  if late:
    0
  else:
    barRoom()
  ), r.h), ui.theme.field)
if late:
  scrollBarPaint(id + 9, lane, true, roomsY, maxY, view - rowH)
let head = rect(v.r.x + 1, r.y + 1, v.r.w - 2, hdr)
viewBand(v, head, mixColor(ui.theme.field, ui.theme.fieldText, 0.08))
text(head.x + 10, head.y + 4, "Rooms", ui.theme.fieldText, true)
pushClip(rect(head.x, head.y + hdr, head.w -
    (
  if late:
    barRoom()
  else:
    0
  ), view))
for i, name in rooms:
  text(head.x + 10, head.y + hdr + 3 + i * rowH - roomsY, name,
       ui.theme.fieldText)
popClip()
endView(v)
```

**API**

```nim
proc beginView*(r: Rect; back: Color; enabled = true): ViewFace
```

(0.99.49) The face of a control whose content runs to its edges -- a table, a tree, a page of
code -- in every look: 3.1's sunken frame; in the newer ones the corners and the hairline a
list box has. Draw the content inside `inset(r, 1)`, then `endView`:

```nim
let v = beginView(r, ui.theme.field)
pushClip(inset(r, 1))
...                       # the rows
popClip()
endView(v)
```

```nim
proc endView*(v: ViewFace)
```

Ends the frame `beginView` began: its corners rounded over what was drawn in it.

```nim
proc viewBand*(v: ViewFace; r: Rect; c: Color)
```

A band of `c` over `r`, a part of the view that runs to its edges -- a table's header, a line
numbers' gutter --, its corners the view's.

```nim
proc viewBar*(r: Rect; vert = true; before = 0; after = 0): Rect
```

(0.99.49) Where the scroll bar of the framed view `r` is: at its right end (`vert` false: along
its foot), `before` and `after` left free at its two ends (a header, the other bar). In the newer
looks it is within the frame, and drawn after the face; in 3.1's its own line is the frame.

```nim
proc scrollBarPaint*(barId: Id; r: Rect; vert: bool; v, hi, page: int; enabled = true; overlay = true)
```

(0.99.49) Draws the bar of `scrollBarFor(..., paint = false)`, `v` where the view is now: over
the view's own face, so the bar is inside its frame.

```nim
template unmirrored*(area: Rect; body: untyped)
```

(0.99.49) `body` drawn as it is where `area` is, in a right-to-left interface too: a check mark, a
clock, a logo -- what a mirror would turn into another sign. Within `beginNoMirror` nothing more.

## canvas: your own drawing

Room for your own drawing: draw into the rectangle it returns with `fill`, `box`, `line`, `text`, `image`, `drawBitmap`, and the smooth `disc`, `ring`, `roundRect`, `polygon`, `thickLine`, `pieSlice`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![canvas: your own drawing, normal](../controls/canvas-normal.png) | ![canvas: your own drawing, touch screen](../controls/canvas-touch-screen.png) | ![canvas: your own drawing, dark scheme](../controls/canvas-dark-scheme.png) |

```nim
let r = canvas(280, 110)
fill(r, color(255, 255, 240))
box(r, ui.theme.frame)
roundRect(rect(r.x + 12, r.y + 12, 100, 40), 8, color(0, 0, 128))
text(r.x + 26, r.y + 24, "Drawn", color(255, 255, 255), true)
disc(float(r.x + 180), float(r.y + 55), 30, color(200, 0, 0))
line(r.x + 12, r.y + 90, r.x + 268, r.y + 70, color(0, 128, 0))
```

**API**

```nim
proc canvas*(w, h: int): Rect
```

Room for your own drawing: draw into the returned rectangle with
`fill`, `box`, `hline`, `vline`, `text` and `image`. `w` and `h` are
pixels as they are (0 or less for `w`: all the width there is): give
`dp(74)` for a size that follows the UI's scale, as a row's widths do
by themselves.

```nim
proc fill*(r: Rect; c: Color)
```

A solid rectangle (see-through when the color's alpha is not 0 or
255: a selection's highlight over a picture).

```nim
proc fill*(x, y, w, h: int; c: Color) {.inline.}
```

A solid rectangle at `x`, `y`, `w` x `h`.

```nim
proc box*(r: Rect; c: Color; t = 1)
```

A rectangle outline `t` pixels thick, inside `r`.

```nim
proc line*(x1, y1, x2, y2: int; c: Color)
```

A one-pixel line in any direction.

```nim
proc disc*(cx, cy, r: float; c: Color)
```

A filled circle centered at `cx`, `cy`.

```nim
proc roundRect*(r: Rect; radius: float; c: Color; smooth = smoothCorners)
```

A filled rectangle with rounded corners (`smooth`: a squircle's, `smoothCorners`).

```nim
proc roundRectShaded*(r: Rect; radius: float; top, bottom: Color; smooth = smoothCorners)
```

A rectangle with rounded corners shaded from `top` at its top to `bottom` at its foot
(`top`'s alpha for both: see-through when it is not 255; `smooth`: a squircle's corners).

```nim
proc roundFrame*(r: Rect; radius, width: float; c: Color; smooth = smoothCorners)
```

The outline of a rectangle with rounded corners, `width` thick, inside `r` (a hairline:
1) -- what is in it left as it is. `smooth`: a squircle's corners.

```nim
proc textCells*(x, y: int; s: string; c: Color; st: TextStyle; cellW: int)
```

Plain ASCII `s` in style `st` (monospaced: `mono`), each letter in a cell of its own
`cellW` wide from `x` -- where `text` would put each one alone: a terminal's row, a grid of
letters. One command for all of them, not one a letter. Not plain ASCII: drawn by `text`.

```nim
proc drawBitmap*(r: Rect; b: Bitmap)
```

Draw `b` stretched into `r`; the pixels are sampled at the screen's
full resolution, so a photo stays sharp at any zoom. A big picture drawn
at a quarter of its size or less, the same two frames running, is drawn
from a copy made at that size (`smallCopyBudget`). (0.99.22) An ETC2 picture goes to the GPU
as it is; drawn by the processor, it is unpacked while it is drawn (the last four kept).

```nim
proc drawBitmap*(r: Rect; b: Bitmap; tint: Color; alpha = 255)
```

(0.99.40) `b` stretched into `r` in a colour: an ARGB picture's colours times `tint`'s (a
white icon drawn in `tint`; white: as it is), a mask's (`bfAlpha8`) in `tint` itself in place
of its `ink` -- the picture not changed, nothing made again --, `alpha` of it showing
(0..255). An icon in the theme's colour, a mask fading in: as cheap as `drawBitmap`.

```nim
proc drawBitmap*(r: Rect; b: Bitmap; radius: float; squircle = false)
```

`b` stretched into `r` with its corners rounded `radius` logical pixels -- a squircle's with
`squircle` (`beginMask`): a wallpaper ending at a pane's corners, a photo in a circle
(`radius` half its side), 0.99.10. A pane of the glass material's shape: `glassCorner`.

```nim
proc readScreenPixel*(x, y: int)
```

An eyedropper's color from anywhere in the window: asks for the pixel the
screen shows at `x`, `y` (logical pixels, as on the screen -- not
mirrored in an Arabic interface); it is read as the next frame is drawn,
by the GPU or the CPU, and `screenPixelRead` gives it (0xFFRRGGBB) once
`done`.

```nim
proc screenPixelRead*(): tuple[done: bool; color: uint32]
```

The pixel `readScreenPixel` asked for (0xFFRRGGBB), once a frame was shown.

## ninePatch: a picture stretched by its middle

A picture drawn to any size with its corners kept as they are and its edges and middle stretched (`neStretch`) or tiled (`neTile`): a chat bubble, a game's panel, a control in the user's own art. `ninePatchOf(pics, insets)` -- the insets in the 1x picture's pixels, a 2x and 3x picture beside it drawn at those scales -- or `ninePatchOf(png9)` for Android's .9.png (its black guides read, its padding with them: `ninePadding`). A gray picture drawn in a color (`tint`); `fill = false` leaves the middle out (a frame round what the app draws). On the GPU all its parts are one draw.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![ninePatch: a picture stretched by its middle, normal](../controls/ninepatch-normal.png) | ![ninePatch: a picture stretched by its middle, touch screen](../controls/ninepatch-touch-screen.png) | ![ninePatch: a picture stretched by its middle, dark scheme](../controls/ninepatch-dark-scheme.png) |

```nim
var bubble: NinePatch
block:
  var b = newBitmap(24, 24)
  for y in 0 ..< 24:
    for x in 0 ..< 24:
      let dx = max(0, max(8 - x, x - 15))
      let dy = max(0, max(8 - y, y - 15))
      if dx * dx + dy * dy <= 64:
        b.px[y * 24 + x] = 0xFFB0B0B0'u32
  b.changed()
  bubble = ninePatchOf([b], (8, 8, 8, 8), (10, 6, 10, 6))

let r = place(320, 52)
ninePatch(bubble, r, tint = color(10, 132, 255))
let inner = ninePadding(bubble, r)
text(inner.x, inner.y, "Stretched to any width", color(255, 255, 255))
let r2 = place(180, 44)
ninePatch(bubble, r2, tint = ui.theme.face, edge = neTile)
let in2 = ninePadding(bubble, r2)
text(in2.x, in2.y, "Its edges tiled", ui.theme.text)
```

## canvas2d (the HTML5 Canvas 2D API)

The whole HTML5 Canvas 2D API in Nim: paths, curves, gradients, patterns, shadows, text, pictures, transforms and compositing, as on the web. `newCanvas2D` draws off screen (`toBitmap`, `savePng`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![canvas2d (the HTML5 Canvas 2D API), normal](../controls/canvas2d-normal.png) | ![canvas2d (the HTML5 Canvas 2D API), touch screen](../controls/canvas2d-touch-screen.png) | ![canvas2d (the HTML5 Canvas 2D API), dark scheme](../controls/canvas2d-dark-scheme.png) |

```nim
canvas2d(ctx, 360, 210):
  let sky = ctx.createLinearGradient(0, 0, 0, 210)
  sky.addColorStop(0, "#000080")
  sky.addColorStop(1, "#1084d0")
  ctx.fillStyle = sky
  ctx.fillRect(0, 0, 360, 210)
  ctx.fillStyle = "#2e7d32"
  ctx.beginPath()
  ctx.moveTo(0, 210)
  ctx.bezierCurveTo(110, 100, 220, 220, 360, 130)
  ctx.lineTo(360, 210)
  ctx.closePath()
  ctx.fill()
  ctx.shadowColor = "rgba(0, 0, 0, 0.5)"
  ctx.shadowBlur = 8
  ctx.shadowOffsetX = 4
  ctx.shadowOffsetY = 4
  ctx.fillStyle = "gold"
  ctx.beginPath()
  ctx.arc(270, 60, 34, 0, 2 * PI)
  ctx.fill()
  ctx.shadowColor = "transparent"
  ctx.font = "bold 20px sans-serif"
  ctx.fillStyle = "white"
  ctx.fillText("Retro canvas", 16, 34)
```

**API**

```nim
template canvas2d*(ctx: untyped; w, h: int; body: untyped)
```

A canvas `w` x `h` (logical pixels; `w` <= 0: the room's width) in the
layout, its context named `ctx` in `body`:

```nim
canvas2d(ctx, 300, 200):
  ctx.fillStyle = "navy"
  ctx.fillRect(10, 10, 100, 50)
  if ctx.input.clicked: echo "clicked at ", ctx.input.x, ", ", ctx.input.y
```

```nim
template canvas2dWith*(ctx: untyped; w, h: int; options: CanvasOptions; body: untyped)
```

`canvas2d` with options: `canvas2dWith(ctx, 400, 300,
CanvasOptions(retained: true, key: "pad")): ...`.

```nim
proc beginCanvas2D*(w, h: int; key = ""; retained = false; focusable = false;
                    captureDrag = true; captureWheel = false): Canvas2D
```

A canvas `w` x `h` logical pixels in the layout (`w` <= 0: as wide as
the room); draw on what it returns, then call `endCanvas2D` (the
`canvas2d` template does both). Each frame starts with a fresh state;
the pixels are made again only when the drawing changed. `retained`:
the picture stays from frame to frame and only what you draw is added
(`reset` clears it). `focusable`: it takes the keyboard (Tab, a click)
and reports keys in `input`. `captureDrag`: a finger dragging on it
draws (reported in `input`) instead of scrolling the page.
`captureWheel`: the wheel over it is the canvas's, not the page's. In a right-to-left interface
a canvas keeps its left and right, as a picture does, and so does its pointer (0.99.60).

```nim
proc newCanvas2D*(w, h: int; pixelRatio = 1.0): Canvas2D
```

A canvas of `w` x `h` (logical pixels) without a window: draw on it,
then take `toBitmap`, `getImageData` or `savePng`. `pixelRatio`:
backing pixels per logical pixel (2 for a sharper picture). Sizes are
capped at 8192 pixels a side.

## circle, ellipseRect, createBoxGradient, drawBoxShadow, newPath2D(svg)

What Qt's Canvas Painter has beyond the browser's canvas: `drawBoxShadow(x, y, w, h, radius, blur, color)` a card's soft shadow drawn at once -- no pixels blurred --, `createBoxGradient(x, y, w, h, radius, feather)` a rounded rectangle's soft edge (a glow, a panel's light), `circle` and `ellipseRect` in a path, and `newPath2D(d)` a path from SVG path data, as the browser's `new Path2D(d)`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![circle, ellipseRect, createBoxGradient, drawBoxShadow, newPath2D(svg), normal](../controls/canvas2dpainter-normal.png) | ![circle, ellipseRect, createBoxGradient, drawBoxShadow, newPath2D(svg), touch screen](../controls/canvas2dpainter-touch-screen.png) | ![circle, ellipseRect, createBoxGradient, drawBoxShadow, newPath2D(svg), dark scheme](../controls/canvas2dpainter-dark-scheme.png) |

```nim
canvas2d(ctx, 360, 180):
  ctx.fillStyle = "#eef1f6"
  ctx.fillRect(0, 0, 360, 180)
  ctx.drawBoxShadow(24, 30, 140, 110, 14, 18, "rgba(20, 30, 60, 0.45)",
                    offsetY = 8)
  ctx.fillStyle = "white"
  ctx.beginPath()
  ctx.roundRect(24, 30, 140, 110, 14)
  ctx.fill()
  let glow = ctx.createBoxGradient(200, 40, 130, 90, 20, 36)
  glow.addColorStop(0, "#ff8a3d")
  glow.addColorStop(1, "rgba(255, 138, 61, 0)")
  ctx.fillStyle = glow
  ctx.fillRect(170, 10, 190, 160)
  ctx.fillStyle = "#1f6feb"
  ctx.beginPath()
  ctx.circle(70, 85, 26)
  ctx.ellipseRect(102, 66, 46, 38)
  ctx.fill()
  ctx.fillStyle = "white"
  ctx.fill(newPath2D("M246 70 l20 20 l40 -40 l10 10 l-50 50 l-30 -30 z"))
```

**API**

```nim
proc circle*(p: Path2D; cx, cy, r: float)
```

A closed circle about `cx`, `cy` (Qt Canvas Painter's: an arc of 2 pi). 0.87.

```nim
proc circle*(c: Canvas2D; cx, cy, r: float)
```

A closed circle about `cx`, `cy` in the path (Qt Canvas Painter's). 0.87.

```nim
proc ellipseRect*(p: Path2D; x, y, w, h: float)
```

A closed ellipse filling the rectangle `x`, `y`, `w` x `h` (as Qt Quick's Canvas takes an
ellipse; `ellipse` takes its middle and radii). 0.87.

```nim
proc ellipseRect*(c: Canvas2D; x, y, w, h: float)
```

A closed ellipse filling the rectangle `x`, `y`, `w` x `h` in the path (Qt Quick's Canvas's
ellipse; `ellipse` takes a middle and radii). 0.87.

```nim
proc createBoxGradient*(c: Canvas2D; x, y, w, h, radius, feather: float): CanvasGradient
```

A gradient about a rectangle rounded `radius`: its offset 0 inside, 1 outside, the
colors between them over `feather` across the edge -- a soft glow, a panel's inner light, a
shadow (Qt Canvas Painter's and NanoVG's box gradient). 0.87.

```nim
proc drawBoxShadow*(c: Canvas2D; x, y, w, h, radius, blur: float; color: string;
                    spread = 0.0; offsetX = 0.0; offsetY = 0.0)
```

The soft shadow of a rectangle rounded `radius`, `blur` wide, grown by `spread` and moved
by `offsetX`, `offsetY` -- drawn at once as a box gradient, no pixels blurred (Qt Canvas
Painter's `drawBoxShadow`, CSS's box-shadow): a card's, a button's, under its own fill.
0.87.

```nim
proc addSvgPath*(p: Path2D; d: string)
```

The path of SVG path data `d` added ("M10 10 h 80 v 80 h -80 Z": the letters M L H V C S Q
T A Z, small for relative), as the browser's `new Path2D(d)` reads it; what it can't read
from there on is left out. 0.87.

## pathPoints, pointAlong, alongPath, morphPath

A path to move along and shapes made into others (0.99.34): `pointAlong(path, t)` the place `t` of the way along a path by its length and the way it goes there (`angle`), `alongPath(path, ms)` a thing going along it in time (`motion.alongPath` for points of your own), `morphPath(a, b, t)` the shape `t` of the way from one path to another, `pathPoints` a path as lines of points.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pathPoints, pointAlong, alongPath, morphPath, normal](../controls/pathmotion-normal.png) | ![pathPoints, pointAlong, alongPath, morphPath, touch screen](../controls/pathmotion-touch-screen.png) | ![pathPoints, pointAlong, alongPath, morphPath, dark scheme](../controls/pathmotion-dark-scheme.png) |

```nim
canvas2d(ctx, 360, 180):
  let road = newPath2D("M 20 150 C 90 10, 200 10, 240 100 S 320 170, 340 40")
  ctx.strokeStyle = "#8a94a6"
  ctx.lineWidth = 3
  ctx.stroke(road)
  for k in 0 .. 4:
    let p = pointAlong(road, k / 4)
    ctx.fillStyle = "#1f6feb"
    ctx.beginPath()
    ctx.circle(p.x, p.y, 5)
    ctx.fill()
  let at = pointAlong(road, 0.6)
  ctx.save()
  ctx.translate(at.x, at.y)
  ctx.rotate(at.angle)
  ctx.fillStyle = "#d9480f"
  ctx.fill(newPath2D("M 12 0 L -8 -8 L -4 0 L -8 8 Z"))
  ctx.restore()
  let square = newPath2D("M 40 20 h 60 v 60 h -60 Z")
  let star = newPath2D("M 70 14 L 80 40 L 106 42 L 86 58 L 92 84 L 70 70 L 48 84 L 54 58 L 34 42 L 60 40 Z")
  ctx.fillStyle = "rgba(46, 125, 50, 0.85)"
  ctx.fill(morphPath(square, star, 0.5))
```

**API**

```nim
proc pathPoints*(path: Path2D): seq[seq[(float, float)]]
```

(0.99.34) A kept path as lines of points, in its own coordinates -- its curves and arcs made
into short lines --, one a subpath: what `alongPath` follows and `morphPath` mixes.

```nim
proc pointAlong*(path: Path2D; t: float): PathPosition
```

(0.99.34) The place `t` of the way along a kept path's first subpath, by its length, and the
way it goes there (`motion.pointAlong`).

```nim
template alongPath*(path: Path2D; ms = 2000; loop = true; playing = true; curve = cvLinear;
                    side = easeBoth; key = ""): PathPosition
```

(0.99.34) A thing moving along a kept path's first subpath -- `motion.alongPath` for a
`Path2D` (one of SVG's `d`: `newPath2D("M 10 80 C 40 10, 65 10, 95 80")`).

```nim
proc morphPath*(a, b: Path2D; t: float; n = 0): Path2D
```

(0.99.34) The shape `t` of the way from path `a` to path `b`, subpath by subpath (one without
a match shrinks to its middle, or grows from it), as a path of lines to fill or stroke:
`motion.morphPoints` for each.

## A canvas's still layer: layer

A part of the canvas that changes seldom -- a background, a dial's face -- drawn once into a picture of its own and put back one to one each frame (a copy, not a drawing again: `drawImage` of a picture one to one on whole pixels is copied straight in, fast at any size); its block runs again only when `version` changes. What moves is drawn after it: a frame costs what moves.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![A canvas's still layer: layer, normal](../controls/canvaslayer-normal.png) | ![A canvas's still layer: layer, touch screen](../controls/canvaslayer-touch-screen.png) | ![A canvas's still layer: layer, dark scheme](../controls/canvaslayer-dark-scheme.png) |

```nim
var faceVersion = 1
var needle = 0.6

canvas2d(ctx, 360, 130):
  ctx.layer("face", faceVersion, back):
    back.fillStyle = "#14161a"
    back.fillRect(0, 0, 360, 130)
    back.strokeStyle = "#8a8f98"
    back.lineWidth = 2
    for i in 0 .. 10:
      back.beginPath()
      back.moveTo(30 + float(i) * 30, 100)
      back.lineTo(30 + float(i) * 30, if i mod 5 == 0:
        70.0
      else:
        84.0)
      back.stroke()
  ctx.fillStyle = "#ff5c46"
  ctx.fillRect(30 + needle * 300 - 2, 40, 4, 64)
```

**API**

```nim
proc layer*(): int
```

The layer drawing goes to now.

```nim
proc layerCanvas*(c: Canvas2D; key: string; version: int): tuple[layer: Canvas2D; fresh: bool]
```

(`layer`'s canvas for `key`: as big as `c`, cleared and `fresh` when `version` changed)

```nim
proc putLayer*(c: Canvas2D; key: string; fresh: bool)
```

(`layer`'s picture put on `c` one to one; made from its canvas when `fresh`)

## drawBitmapTurned

A picture drawn turned and scaled: `drawBitmapTurned(b, cx, cy, w, h, angle, alpha)` -- its middle at `cx`, `cy`, `w` x `h` logical pixels, turned `angle` radians, `alpha` of it showing --, smooth at any size and angle with soft edges, drawn by the GPU where it draws the window: a record that spins, a needle, a picture growing as it opens.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![drawBitmapTurned, normal](../controls/turned-normal.png) | ![drawBitmapTurned, touch screen](../controls/turned-touch-screen.png) | ![drawBitmapTurned, dark scheme](../controls/turned-dark-scheme.png) |

```nim
let disc8 = block:
  var b = newBitmap(64, 64)
  for y in 0 ..< 64:
    for x in 0 ..< 64:
      let d = sqrt(float((x - 32) * (x - 32) + (y - 32) * (y - 32)))
      b.px[y * 64 + x] = if d > 31:
        0'u32
      elif d < 6:
        0xFFE8E2D0'u32
      elif x < 32:
        0xFF202226'u32
      else:
        0xFF3A3D44'u32
  b

let r = place(0, dp(110))
for i in 0 .. 2:
  drawBitmapTurned(disc8, float(r.x + dp(60) + i * dp(100)),
                   float(r.y + r.h div 2), float(dp(50 + i * 15)),
                   float(dp(50 + i * 15)), float(i) * 0.7)
```

**API**

```nim
proc drawBitmapTurned*(b: Bitmap; cx, cy, w, h: float; angle = 0.0; alpha = 255; smooth = true)
```

`b` drawn `w` x `h` logical pixels with its middle at `cx`, `cy`, turned `angle` radians
(clockwise, the screen's y growing down), `alpha` of it showing (0..255): a record that
spins, a picture that grows as it opens, a needle on a dial. Smooth at any size and angle,
its edges soft; drawn by the GPU where it draws the window, else by the CPU. `smooth`
false: each pixel the picture's nearest -- less work for the CPU while it moves (0.87).

## drawBitmapMesh

A picture drawn over a mesh (0.99.31): `drawBitmapMesh(b, cols, rows, pos, tex, tints)` -- a grid of `cols` x `rows` cells whose corners are `pos`, each cell two triangles of the picture --, so it bends, curls, wraps round a cylinder or leans in perspective as the points do; each corner's tint mixed across the cells (a shade where it bends away). One draw on the GPU, the same pixels on the CPU. `pictureOnGpu(body)` (0.99.52) makes the picture from the app's own drawing, by the GPU and held by it alone: a page that curls as it turns; `area` a part of the window, `scale` a smaller size, a quarter of the memory at 0.5, `gpuKeep(b)` one made ahead that stays undrawn (0.99.61).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![drawBitmapMesh, normal](../controls/mesh-normal.png) | ![drawBitmapMesh, touch screen](../controls/mesh-touch-screen.png) | ![drawBitmapMesh, dark scheme](../controls/mesh-dark-scheme.png) |

```nim
let strip8 = block:
  var b = newBitmap(96, 64)
  for y in 0 ..< 64:
    for x in 0 ..< 96:
      let band = (x div 12 + y div 16) mod 2
      b.px[y * 96 + x] = if band == 0:
        0xFF3A6EA5'u32
      else:
        0xFFE8D27A'u32
  b

let r = place(0, dp(120))
var pos: seq[(float, float)]
var tints: seq[uint32]
let cx = float(r.x + r.w div 2)
for j in 0 .. 1:
  for i in 0 .. 12:
    let a = (i / 12 - 0.5) * PI * 0.8
    pos.add (cx + sin(a) * float(dp(150)), float(r.y + dp(10) + j * dp(96)) +
        (1 - cos(a)) * float(dp(14)) * float(1 - 2 * j))
    let k = uint32(255 - int(abs(i / 12 - 0.5) * 260))
    tints.add 0xFF000000'u32 or k shl 16 or k shl 8 or k
drawBitmapMesh(strip8, 12, 1, pos, tints = tints)
```

**API**

```nim
proc drawBitmapMesh*(b: Bitmap; cols, rows: int; pos: openArray[(float, float)];
                     tex: openArray[(float, float)] = []; tints: openArray[uint32] = [];
                     alpha = 255; smooth = true)
```

(0.99.31) `b` drawn over a grid of `cols` x `rows` cells whose corners are `pos` -- (cols + 1)
x (rows + 1) points, logical pixels, row by row --: each cell two triangles of the picture,
so it bends, curls, wraps round a cylinder or leans in perspective as the points do.
`tex`: where each corner is in the picture, in its own pixels, `b.w` x `b.h` (none: an even grid over all of
it; past its edges nothing is drawn). `tints`: each corner's colors and alpha times its own
(0xAARRGGBB; white as they are), mixed across the cells -- a shade where it bends away, a
fade at an end. One command, one draw on the GPU; the CPU draws the same pixels (each whose
middle is in a triangle). `smooth` false: each pixel the picture's nearest.

```nim
var pos: seq[(float, float)]
for j in 0 .. 1:
  for i in 0 .. 8:                          # (a strip of 8 cells, bent round its middle)
    let a = (i / 8 - 0.5) * PI / 2
    pos.add (cx + sin(a) * 120, top + float(j) * 160 - cos(a) * 12)
drawBitmapMesh(photo, 8, 1, pos)
```

```nim
proc pictureOnGpu*(body: proc (); into: Bitmap = nil; area = Rect(); scale = 1.0): Bitmap
```

(0.99.52) What `body` draws -- where it would be in the window, all of it -- made by the GPU into a
picture of the window, device pixels, held by the GPU alone: no pixel made by the processor, none
sent. Drawn like any other bitmap (`drawBitmap`, `drawBitmapMesh`): a page
that curls as it turns, a view that shrinks into its card, a still page drawn as one picture while
something moves over it. Any app, wherever the GPU draws (0.99.53: Metal, Direct3D, WebGPU, WebGL and OpenGL
ES 2 too). nil while the processor draws -- `pictureOf` then --, and in the first frame after the window's size
changed. `into`: one made before, drawn again in its place, its texture used again.

`area` (0.99.61): only that part of the window (logical pixels; none given: all of it), the picture as big as it.
`scale`: the picture that much of its size, 0.1 to 1 -- at 0.5 a quarter of the memory: a page behind another, one
that moves, a cover. It is drawn small part by part, no texture of the window's size made on the way, and every
line and letter of it counts; drawn larger again it is read smoothly. Its pixels are its own: `b.w` x `b.h`,
`area` times the screen's pixels a unit times `scale` -- what `drawBitmapMesh`'s `tex` counts in. (A blur or a rounded
clip in `body` needs what is round it: the window is drawn whole aside for a moment then.)

It is gone when the GPU's memory is short, the GPU was lost, or it was not drawn for some 120
frames (`gpuKeep(b)` keeps it all the same): `gpuHolds(b)` says; make it again then. Done with one, `gpuLetGo(b)`.

```nim
proc gpuHolds*(b: Bitmap): bool
```

`b`'s pixels are on the GPU, whole (`releasePixels` may let go of the CPU's copy).

```nim
proc gpuLetGo*(b: Bitmap)
```

(0.99.52) `b`'s textures given back now, not once it was not drawn for a while: a picture of the
window's size (`pictureOnGpu`) done with. Drawn again, it is sent again -- one the GPU held alone is gone.

```nim
proc gpuKeep*(b: Bitmap; on = true)
```

(0.99.61) `b` stays on the GPU though it is not drawn -- the page after this one, made ahead with
`pictureOnGpu` -- until `gpuKeep(b, false)` or `gpuLetGo(b)`: without it, a picture not drawn for some 120 frames is
given back. It counts in `gpuTextureBudget`, and goes after all others, the one drawn longest ago first: when
the kept alone are more than the budget, when the device stays short of memory, or with the GPU itself. `gpuHolds(b)`
is false then: make it again. The kit holds `b` as long; for a picture the GPU has (nothing happens to another).

```nim
proc gpuKept*(b: Bitmap): bool
```

(0.99.61) `b` is there, and stays there undrawn (`gpuKeep`).

```nim
proc gpuPictureBytes*(): tuple[all, kept: int]
```

(0.99.61) What the pictures' textures take on the GPU, bytes -- `gpuTextureBudget` is their most --, and how much of
it are the ones the app keeps (`gpuKeep`).

## marqueeText, marquee, drawBitmapRound, tinted

A line that glides when it doesn't fit: `marqueeText(r, text)` -- still when it fits; when it doesn't, it glides left (`speed` pixels a second), round and round with a gap, resting at its start (`pause` ms), asking for its own frames only while it can be seen. `marquee(text)` is one in the layout. `drawBitmapRound(b, cx, cy, r, angle)` draws a picture cut into a disc -- its middle filling it, the edge soft -- turned: made once for the picture and its size, then only drawn (a record's label, a round avatar). `tinted(icon, color)` makes an icon one color: a picture on a styled button is drawn so.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![marqueeText, marquee, drawBitmapRound, tinted, normal](../controls/marquee-normal.png) | ![marqueeText, marquee, drawBitmapRound, tinted, touch screen](../controls/marquee-touch-screen.png) | ![marqueeText, marquee, drawBitmapRound, tinted, dark scheme](../controls/marquee-dark-scheme.png) |

```nim
let swatch8 = block:
  var b = newBitmap(48, 48)
  for y in 0 ..< 48:
    for x in 0 ..< 48:
      b.px[y * 48 + x] = 0xFF000000'u32 or (uint32(x * 4 + 40) shl 16) or
          (uint32(y * 3 + 60) shl 8) or
          0x00000090'u32
  b

let r = place(0, dp(96))
drawBitmapRound(swatch8, float(r.x + dp(48)), float(r.y + dp(48)),
                float(dp(44)), angle = 0.4)
marqueeText(rect(r.x + dp(110), r.y + dp(20), dp(180), lineHeight()),
            "Ruwi to Mutrah Corniche, the 7:40 train", key = "guide")
marqueeText(rect(r.x + dp(110), r.y + dp(52), dp(180), lineHeight()),
            "Fits: still", key = "guide2")
```

**API**

```nim
proc marqueeText*(r: Rect; s: string; color = Color(); st = TextStyle(); speed = 30.0;
                  pause = 1500; key = ""; fade = 0)
```

`s` in `r` on one line: when it fits, still; when it doesn't, gliding left `speed` logical
pixels a second, round and round with a gap, resting `pause` ms at its start each time --
a long song title in a player. Asks for its own frames only while it moves and can be seen
(`wakeInShown`). `key` tells apart two with the same text (0.87). `fade` (0.99.29): its ends
faded over that many logical pixels while it does not fit -- the right one always, the left
once it has moved off its start: words going under an edge, not cut by it.

```nim
proc marquee*(s: string; w = 0; color = Color(); bold = false; speed = 30.0; fade = 0)
```

A label of one line (`marqueeText`) in the layout, `w` wide (0: the room left): it glides
when it doesn't fit (0.87); `fade`: its ends faded (0.99.29).

```nim
proc drawBitmapRound*(b: Bitmap; cx, cy, r: float; angle = 0.0; alpha = 255; smooth = true)
```

`b` as a disc of radius `r` logical pixels round `cx`, `cy` -- its middle filling it, the
edge soft --, turned `angle` radians: a record's label, an artwork that spins, a round
avatar. The disc is cut once for the picture and its size, then only drawn (0.87).

```nim
proc tinted*(ic: Icon; c: Color): Icon
```

`ic` in one color: each pixel `c`, as see-through as it was (a glyph: in `c`). For a
picture on a button of a `ControlStyle`, in its ink.

## pictureOf, offscreen

What some drawing would put in `r` -- kit controls laid out there, text, shapes -- made into a picture of its own instead of shown: controls inside a picture of your own, an effect over them, a canvas's still layer. Where nothing is drawn it is clear (or `back`). Controls in it take the pointer and the keys at `r` as usual: draw the picture where they are.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pictureOf, offscreen, normal](../controls/offscreen-normal.png) | ![pictureOf, offscreen, touch screen](../controls/offscreen-touch-screen.png) | ![pictureOf, offscreen, dark scheme](../controls/offscreen-dark-scheme.png) |

```nim
let r = place(0, dp(70))
let half = rect(r.x, r.y, r.w div 2, r.h)
let pic = offscreen(half):
  pushFrame(rect(half.x + dp(8), half.y + dp(8), half.w - dp(16), 0))
  discard button("Inside a picture")
  discard popFrame()
drawBitmapTurned(pic, float(r.x + r.w * 3 div 4), float(r.y + r.h div 2),
                 float(half.w) * 0.8, float(half.h) * 0.8, -0.12, 220)
```

**API**

```nim
proc pictureOf*(r: Rect; body: proc (); back = Color()): Bitmap
```

What `body` draws in `r` -- the window's logical pixels: kit controls laid out there, text,
shapes, as they would be on the screen -- made into a picture of `r` (device pixels)
instead of being shown: controls inside a picture of your own, an effect over them, a
canvas's still layer. Where nothing was drawn it is clear (`back` with alpha: that color
behind instead). `r` may reach past the window (a picture taller than it). Controls in it
take the pointer and the keys at `r` as usual: draw the picture where they are. Drawn by the CPU, whatever draws the window; the system's own
fonts are left out, and a frosted surface in it blurs only what is in it.

```nim
template offscreen*(w, h: int; body: untyped): Bitmap
```

(0.99.42) A picture `w` by `h` logical pixels of what `body` lays out from its top left, `w`
wide -- off the screen, and as tall as you make it, taller than the window or not: a
report, a card, a long list to save or share (`let pic = offscreen(dp(360), dp(1400)):
report()`; `offscreen(r)` draws at `r` as it is). What settles a frame later -- a card's
height -- is settled in it (drawn twice when it must be). Controls in it take the pointer at
the window's top left: give one also on the screen a key of its own.

## reportView (an HTML template: PDF, printing)

Reports, invoices and lists laid out on pages, from an HTML template and data or from Nim code; shown on a gray desk with page buttons and zoom, saved as PDF or PNG, or printed.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![reportView (an HTML template: PDF, printing), normal](../controls/reportview-normal.png) | ![reportView (an HTML template: PDF, printing), touch screen](../controls/reportview-touch-screen.png) | ![reportView (an HTML template: PDF, printing), dark scheme](../controls/reportview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![reportView (an HTML template: PDF, printing), keyboard focus](../controls/reportview-keyboard-focus.png) |

```nim
let shotReport = reportFromHtml(renderTemplate(shotTemplate, %*{
    "number": "Q-118", "customer": "Al Noor Trading", "total": 268.5, "lines": [
    {"name": "Business cards", "qty": 2, "amount": 25.0},
    {"name": "Letterheads", "qty": 3, "amount": 76.5},
    {"name": "Roll-up banner", "qty": 1, "amount": 167.0}]}))

reportView(shotReport, height = 360)
```

**API**

```nim
proc reportView*(r: Report; height = -1; key = ""): ReportViewEvent {.discardable.}
```

The pages of `r` on a gray desk, one under the other, with page
buttons and a zoom list above them (fit the width, the whole page, 50%
to 200%; 100% is the paper's real size on a 96 dpi screen). The wheel
and the standard scroll bars move through the pages (Shift + the wheel
sideways, Ctrl + the wheel zooms); a finger or a mouse drag moves them;
with the keyboard focus: arrows, Page Up / Page Down, Home / End, + and
-. A click on a link reports it in `link`. `height` -1 takes the room
left; `key` tells two views apart. Pages are drawn once per zoom and
kept (the last 6), so scrolling is quick.

```nim
proc reportViewPage*(key = ""): int
```

The page the `reportView` with `key` shows (from 0).

```nim
proc reportFromHtml*(html: string; baseDir = ""; title = ""): Report
```

A document from HTML -- typically a filled-in template
(`reportFromHtml(renderTemplate(tpl, data))`). It reads:

- `h1`-`h4` (titles), `p`, `div`, `br`, `hr`, `pre`, `blockquote`,
  `ul` / `ol` / `li`
- `b` / `strong`, `i` / `em`, `u`, `code` / `tt` / `kbd`, `small`,
  `a href` (links), `span` and `font` with `style="color: #c00;
  font-weight: bold; font-style: italic; font-size: 14px"`
- `table` (`border="1"`: lines around every cell), `thead` / `tbody` / `tfoot`
  (totals), `tr`, `th`, `td`
  with `colspan`, `align`, `width` (px, pt or %) and a background
  (`bgcolor`, `style="background: ..."`); a header cell's `align` is
  its column's; `class="plain"`: no lines or shading (for layout)
- `img src width height` (PNG, JPEG, BMP files, relative to
  `baseDir`; in a table cell, above the cell's text)
- `style="text-align: center | right"` and `dir="rtl"` on blocks,
  `style="page-break-before: always"` (or `class="page-break"`) for a
  new page
- `<header>` and `<footer>`: the text of every page's top and bottom;
  with spans in them, the first goes left, the last right
  (`{page}` and `{pages}` are filled in); `<title>`: the title

Scripts, styles and forms are left out. Anything else shows its text.

```nim
proc renderTemplate*(tpl: string; data: JsonNode): string
```

The template `tpl` filled in from `data` (see the module's notes for
what a template holds). Parsed templates are kept, so rendering the
same one again is quick.

```nim
proc renderTemplate*[T: not JsonNode](tpl: string; data: T): string
```

The template filled in from any Nim value that `%` (std/json) turns
into JSON: objects, tables, sequences, tuples.

```nim
proc newReport*(title = ""; author = ""; page = A4): Report
```

An empty document with 2 cm margins and 10 pt text.

```nim
proc header*(r: Report; left = ""; center = ""; right = "")
```

The text at the top of every page, at the left, middle and right.
`{page}`, `{pages}`, `{title}` and `{date}` are filled in.

```nim
proc footer*(r: Report; left = ""; center = ""; right = "")
```

The text at the bottom of every page (see `header`):
`doc.footer("", "Page {page} of {pages}", "")`.

```nim
proc newTable*(headers: openArray[string] = []; widths: openArray[float] = [];
               aligns: openArray[Align] = []; grid = false; zebra = true): ReportTable
```

A table with a header row of `headers` (repeated on every page; none
when empty). `widths`: > 0 points, < 0 shares (`[-3.0, -1, -1]`: the
first column three times as wide), `aligns` per column.

```nim
proc addRow*(t: var ReportTable; cells: openArray[string])
```

A row of plain cells.

```nim
proc addRow*(t: var ReportTable; cells: openArray[Cell])
```

A row of cells made with `cell`.

```nim
proc addTotals*(t: var ReportTable; cells: openArray[string])
```

A totals row: bold, with a line above it.

```nim
proc savePdf*(r: Report; path: string)
```

Writes the document as a PDF file -- first to a temporary file next to
it, then moved into place, so a reader never sees half a file. Raises
`IOError` (or `OSError`) when it cannot.

```nim
proc savePng*(r: Report; index: int; path: string; dpi = 150.0): bool {.discardable.}
```

Writes page `index` (from 0) as a PNG picture at `dpi`.

```nim
proc printReport*(r: Report; jobName = ""; printer = ""): tuple[ok: bool; message: string]
```

Prints the document (see `printPdf` for each system): it is written as
a PDF file in a temporary folder first.

```nim
proc printPdf*(path: string; jobName = ""; printer = ""; pages = 0): tuple[ok: bool; message: string]
```

Sends the PDF file `path` to a printer, and says what happened (or why
it could not) in `message`:

- Linux, the BSDs, macOS: through CUPS (`lp`) to `printer`, or the
  default one; it fails cleanly when no printer is set up.
- Windows: to the app that prints PDF files (the "print" verb), so a
  PDF reader must be installed (Acrobat Reader, SumatraPDF, Foxit...).
- Android: the system's print dialog (its printers, Save as PDF);
  `pages` (if known) shows there.
- iOS (0.99.11): the system's print sheet (its printers, AirPrint), the
  PDF in it; ok as it opens. (0.99.48) On an iPad from the window's middle.
- A web page: the browser's print dialog, with the PDF in it (its
  printers, Save as PDF).

## pdfView

A PDF file's pages one under another, each drawn at the size it is shown; the wheel, the scroll bars and a finger move along, Ctrl and the wheel zoom. Call `addPdfPreviews()` once at the start: it teaches the toolkit to draw PDF pages (and the file controls to show them). `pdfPreview` gives a file's first page as a picture. From `retroui/pdfview`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pdfView, normal](../controls/pdfview-normal.png) | ![pdfView, touch screen](../controls/pdfview-touch-screen.png) | ![pdfView, dark scheme](../controls/pdfview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![pdfView, keyboard focus](../controls/pdfview-keyboard-focus.png) |

```nim
addPdfPreviews()
var quotePdf = openPdfView(getHomeDir() / "Documents" / "Quote Q-118.pdf")

pdfView(quotePdf, height = 300)
```

**API**

```nim
proc pdfView*(v: PdfView; height = -1; w = 0): PdfViewEvent {.discardable.}
```

The pages of `v` one under another on a gray ground, each drawn at the
size it is shown (while it is being drawn, the one drawn before, or a
blank page). The wheel and the scroll bars (a finger) move along;
Ctrl + the wheel zooms; a double click (a double tap) goes between as
wide as the view and twice that. With the focus: Page Up / Down,
Space, Home, End, the arrows, + / - / 0 (as wide as the view).

```nim
proc openPdfView*(path: string): PdfView
```

Opens the PDF `path` to read (its pages are drawn when shown). Raises
`PdfError` when it is not one or is damaged past reading, `IOError`
when it cannot be read.

```nim
proc addPdfPreviews*()
```

Teaches the file widgets (lists, previews, Open dialogs) to show the
first pages of PDF and Illustrator files, and `pageAsync` to draw
their pages.

```nim
proc pdfPreview*(path: string; maxW = 512; maxH = 512): Bitmap
```

The first page of a PDF (or an .ai) drawn to fit `maxW` x `maxH`; nil
when it is not one.

## QR codes

`qrEncode` makes the QR code of a text, `qrBitmap` its picture, to draw with `drawBitmap` (or put in a report). From `retroui/qrcode`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![QR codes, normal](../controls/qrcode-normal.png) | ![QR codes, touch screen](../controls/qrcode-touch-screen.png) | ![QR codes, dark scheme](../controls/qrcode-dark-scheme.png) |

```nim
let qr = qrBitmap(qrEncode("https://www.foxoman.net"), scale = 4)

drawBitmap(canvas(qr.w, qr.h), qr)
label "www.foxoman.net"
```

**API**

```nim
proc qrBitmap*(q: QrCode; scale = 4; border = 4; dark = color(0, 0, 0);
               light = color(255, 255, 255)): Bitmap
```

The code as a picture: `scale` pixels a module, `border` modules of
quiet zone (`light`) around it (4 is what the standard asks).

```nim
proc qrEncode*(text: string; ec = qrM; minVersion = 1; mask = -1): QrCode
```

The QR code of `text` (UTF-8): the smallest version from `minVersion`
that holds it at the error correction `ec`; the best mask, or `mask`
(0..7). Raises `ValueError` when it is too long for version 40 (2953
bytes at L, 2331 at M, 1663 at Q, 1273 at H; more digits).

---

[The guide](../controls.md) · Before: [HTML, Markdown and rich text](html-markdown-and-rich-text.md) · Next: [Feeds, games and animation](feeds-games-and-animation.md)
