# Maps, 3D, canvas and games

Maps, the 3D view, the canvas, feeds, games and animation, the whiteboard.

[The manual](README.md) · before: [Files](files.md) · next: [Mail and chat](mail-and-chat.md)

On this page: [Maps](#maps) · [3D view](#3d-view) · [Canvas](#canvas) · [Feeds, games and animation](#feeds-games-and-animation) · [Whiteboard](#whiteboard)

## Maps

Two maps. **The world map** for dashboards needs nothing from the network:
the countries of Natural Earth (public domain) are built in, about 70 KB,
and linked only into apps that use it.

```nim
var world = MapState()
let ev = mapView(world,
  values = [("OM", 120.0), ("AE", 340.0), ("Saudi Arabia", 210.0)],  # codes or names
  markers = [cityMarker("Muscat"), cityMarker("Dubai")],
  routes = [MapRoute(fromLat: 23.6, fromLon: 58.4, toLat: 51.5, toLon: -0.1)])
if ev.clicked and ev.country >= 0: showCountry(ev.name)
fitTo(world, ["OM", "AE", "SA"])          # or zoomTo, resetView
```

Countries are coloured by value with a legend, markers are dots or bubbles
with labels, routes are great-circle arcs. Drag to move, the wheel, a
double click, + / − or the corner buttons to zoom; the country under the
mouse is lit and named, and a click or a tap reports it. The map is drawn
anti-aliased into a picture of its own only when the view or the colours
change.

**The street map** (`retroui/tilemap`) shows the whole world from any map
service, or from maps of your own, with places and routes from
`retroui/geo`:

```nim
import retroui, retroui/[tilemap, geo]
var city = TileMapState(lat: 23.588, lon: 58.3829, zoom: 12)
let src = mapTilerVector(key)          # osmTiles(), googleTiles(key), azureTiles(key), pmtilesSource("oman.pmtiles")...
var trip: Route
app "Deliveries", 1000, 700:
  if button("&Route"):
    let r = route([(23.588, 58.383), (23.614, 58.593)], service(gpOsrm))
    if r.ok:
      trip = r.route
      city.fitPoints(trip.points)
  let ev = tileMap(city, src, markers = [MapMarker(lat: 23.614, lon: 58.593, label: "Airport")],
                   shapes = [routeShape(trip)])
  if ev.clicked: echo ev.lat, " ", ev.lon
```

- **Every service's tiles**: OpenStreetMap, OpenTopoMap, CARTO, Google
  (its map tiles API, with a session made for you), Azure Maps, Mapbox,
  HERE, MapTiler, Protomaps, Esri, TomTom, Stadia, China's AMap, Tencent
  and Tianditu (drawn in GCJ-02, with your GPS points moved to match), any
  TileJSON. Raster tiles at twice the pixels on dense screens; vector tiles
  (Mapbox Vector Tiles) drawn by the kit in a style of yours
  (`classicStyle`, `darkStyle`), their names upright and never on top of
  each other.
- **Maps of your own, offline**: a PMTiles file (or a PMTiles address: only
  the parts shown are read), an MBTiles file, a folder of tiles.
  `retroui/pmtiles` writes PMTiles too, and `retroui/mvt` vector tiles.
- **Places and routes** from 13 services (Nominatim, Photon, OSRM,
  Valhalla, GraphHopper, OpenRouteService, Google, Mapbox, HERE, Azure
  Maps, TomTom, MapTiler, Esri): `geocode`, `reverseGeocode`, `route`
  (with its turns, in words), or `geocodeAsync` and friends on a worker
  thread; distances, bearings, polylines (Google's and HERE's), GeoJSON in
  and out.
- Tiles come on six worker threads, are kept in memory and on the disk
  (a week), and the tile above is shown larger while one comes. The map
  shows each service's attribution, as each asks. OpenStreetMap's own
  servers are for light use: `keepArea` (tiles for offline use) refuses
  them; a business app takes a service with a key, or its own tiles.
  A kept area stays as long as it was kept for; `keepArea(..., dense = true)` keeps a
  dense screen's tiles; `keepProgress()` tells what is still to come and what failed, and why.
- A map with no service and no network: `landTiles()` -- Natural Earth's countries cut
  into tiles by the kit, land, sea, coasts, borders and names, to the street;
  `landTiles("OM")` draws the countries it names at 1:10m (a few KB each, built in only for
  those).
- Apple's maps and Google's JavaScript map are not tiles another program
  may draw: `mapKitPage` and `googleMapsPage` make a page of theirs for
  `webView`.

## 3D view

A 3D view drawn by the kit itself -- on the CPU with nothing to install, or
on the GPU where there is one -- for product viewers, car configurators,
3D bar charts and scenes that move.

```nim
var scene = Scene3()
discard scene.add box(1, 1, 1, color(0, 0, 160))
discard scene.add loadModel("part.stl")             # or .obj
scene.addGrid(); scene.addAxes()
discard scene.addShadow()                           # its soft shadow on the ground under it
var cam = camera3()
fitView(scene, cam)
let ev = view3d(scene, cam, height = -1)            # drag turns, Shift+drag moves, wheel zooms
if ev.clicked and ev.picked >= 0: echo scene.meshes[ev.picked].name
var bars = bars3d([@[3.0, 5, 4], @[4.0, 6, 7]], ["2025", "2026"], ["Q1", "Q2", "Q3"])  # a 3D bar chart
discard render3d(scene, cam, 800, 600).savePng("scene.png")
```

**Models from Blender** (and every 3D tool) come as glTF 2.0
(`retroui/gltf`): `.glb`, or `.gltf` with its files; a `.blend` is turned
into one by Blender when it is installed (`loadScene`, or once with
`retrokit model car.blend`). Their parts are nodes the app moves, turns,
hides and tints by name, their clips play, their bones and shapes follow:

```nim
import retroui, retroui/[view3d, gltf]
var car = loadGltf("car.glb")
var cam = camera3()
fitView(car, cam)
app "Showroom", 1000, 700:
  if button("&Open the door"): car.play("DoorOpen", loop = false)
  if button("&Red"): car.recolor("CarPaint", color(170, 0, 20))
  if button("&Steer"): car.turnNode("Wheel_FL", vec3(0, 1, 0), 15)  # setVisible, tint, moveNode
  car.animate(1 / 60)
  let ev = view3d(car, cam)
  if ev.clicked and ev.nodeName == "Hood": car.play("HoodOpen", loop = false)
```

Meshes: `box`, `sphere`, `cylinder`, `cone`, `plane`, or `loadObj` /
`loadStl` (text and binary) / `loadModel` / `loadGltf`. Materials are
glTF's metallic-roughness (paint, chrome, glass that lets light through,
lights that glow, pictures on surfaces, KHR_materials_unlit and
emissive_strength, KHR_texture_transform, WebP pictures); clips are
linear, stepped or cubic, of places, turns, sizes and shapes' weights;
bones skin the points. On the CPU triangles are filled with a z-buffer at
the screen's own resolution, lit on all the cores; with `RETRO_GPU=gpu`
(or where the kit draws with the GPU) the view is drawn by OpenGL into a
picture of its own, the same scene, the same light. Either way it is drawn
again only when the scene, the camera or the size changed.

## Canvas

`retroui/canvas2d` is the HTML5 Canvas 2D API in Nim — the same names, so
any canvas tutorial or JavaScript drawing code carries over — drawn by
the kit's own anti-aliased rasterizer at the screen's resolution (crisp on
4K screens and phones). No browser, no GPU, no library.

![The canvas page of the gallery](../gallery-canvas.png)

```nim
import retroui, std/math
var angle = 0.0
app "Canvas", 420, 320:
  canvas2d(ctx, 400, 280):
    let g = ctx.createLinearGradient(0, 0, 400, 0)
    g.addColorStop(0, "#000080")
    g.addColorStop(1, "#00a0ff")
    ctx.fillStyle = g
    ctx.fillRect(0, 0, 400, 280)
    ctx.translate(200, 140)
    ctx.rotate(angle)
    ctx.fillStyle = "gold"
    ctx.beginPath()
    ctx.arc(0, 0, 60, 0, 2 * PI)
    ctx.fill()
    if ctx.input.down: angle += ctx.input.dx / 100    # drag to turn it
```

- **Paths:** `beginPath`, `moveTo`, `lineTo`, `quadraticCurveTo`,
  `bezierCurveTo`, `arc`, `arcTo`, `ellipse`, `rect`, `roundRect`,
  `closePath`, `Path2D`; `fill` (non-zero or even-odd), `stroke`, `clip`.
- **Style:** colours as CSS strings (`"#c00"`, `"rgba(0,0,0,.5)"`,
  `"gold"`) or `Color`; linear, radial and conic gradients; patterns; line
  width, caps, joins, miter limit, dashes; `globalAlpha`; 16
  `globalCompositeOperation` modes; shadows with blur.
- **Transforms:** `translate`, `rotate`, `scale`, `transform`,
  `setTransform`, `save` / `restore`.
- **Text:** `fillText`, `strokeText`, `measureText`, `font`,
  `textAlign`, `textBaseline` (the built-in Sans, Bold and Mono; Arabic
  is shaped).
- **Pictures:** `drawImage` (any `Bitmap`: loaded PNG / JPEG, another
  canvas), `getImageData`, `putImageData`, `createImageData`. A picture one
  to one on whole pixels is copied straight in (990 x 312 in a millisecond).
- **Still layers:** `ctx.layer("face", version, back): ...` draws a part that
  changes seldom once, into a picture of its own, and puts it back one to one
  each frame; what moves is drawn after it, so a frame costs what moves.
- **Input:** `ctx.input` has the pointer, buttons, fingers, the wheel and
  keys in the canvas's coordinates; `isPointInPath` / `isPointInStroke`
  tell which shape is under them — for diagrams, games, signature pads.
- **Speed:** immediate mode like the rest of the kit — the canvas is
  drawn again only when what you drew changed; `canvas2dWith(...,
  CanvasOptions(retained: true))` keeps the picture between frames (a
  paint program). `newCanvas2D(w, h)` draws without a window, and
  `savePng` / `toBitmap` take the result (charts for a report, thumbnails
  on a server).

`canvas(w, h)` is the simpler, faster alternative for pixel-exact 3.1
drawing (`fill`, `box`, `line`, `text`, `disc`, `polygon`…).
`drawBitmapTurned(b, cx, cy, w, h, angle)` draws a picture turned and scaled
(smooth, on the GPU where it draws the window), and `offscreen(r): ...` makes
what kit controls and drawing put in `r` a picture of its own, for an effect
over them or a layer.

## Feeds, games and animation

**A feed** (`retroui/feed`) is a list of thousands of rows of any height -- posts with
photos, messages, a store's items -- where only the rows near the screen run: each row is
measured once and kept, the one at the top of the screen stays put while rows above it change
size (a photo coming in), and pull to refresh, more near the end, loading, empty and error states
are part of it. **Pictures** for it (`retroui/picture`) come from a file or the web, are decoded in
the background at the size they are drawn, kept under a budget, and dropped from the queue when
scrolled past before their turn; the video most in view plays (`listVideo`):

```nim
import retroui, retroui/[feed, picture]
var news: Feed
app "News", 420, 800:
  for i in feed(posts.len, news):
    label posts[i].who, bold = true
    paragraph posts[i].text
    if posts[i].photo.len > 0: picture(posts[i].photo, h = dp(240))
  if news.refresh: reload()
  if news.more: loadMore()
```

A chat or a log is a feed held at its end: `talk.follow = true`, and it starts at
its last row and stays there as rows come, gliding to them, while it was there; scrolled up it
stays where it is and a pill at its foot says how many came ("3 new": `newBelow`, a tap back at
the end: `toEnd`). `older` says its top is near -- fetch the history and put it in with
`inserted(talk, 0, n)`: what is in view stays.

`pictureBitmap(src, w, h)` and `pictureAt(r, src)` give the same pipeline to drawing
of the app's own -- a poster on a shelf (`ShelfItem.src`), a backdrop, a face on a card.

**A film service's pieces** (`retroui/shelves`): poster shelves slid by a finger, the wheel or a
TV's remote (the focused poster a little larger, `snap` to rest on one), round logos, and
`heroBanner` -- titles across the page swiped one at a time, on to the next by
themselves --, `titleCard` for a bottom sheet, and `waitFor` -- the pale lines of what is coming,
then "It is taking long" and Try Again:

```nim
let b = heroBanner(featured.len, proc (i: int): HeroItem =
  HeroItem(title: featured[i].name, subtitle: featured[i].line, src: featured[i].backdrop,
           action: "Play"), "home")
if b.action >= 0: play(featured[b.action])
if waitFor("guide", guideReady, timeoutMs = 15_000, what = "The guide") == wsRetry:
  guideAsked = false                              # (the app asks for its guide again)
```

**Scrolling as each system scrolls** (`scrollFeel`): a flick slows as iOS's or Android's
does, a pull past an end bounces on iOS and macOS, gives a little on Android, and does nothing on
a desktop's touch screen -- every scroller of the kit's and the app's (`scrollPan`, `scrollTick`);
`scrollSnap(id, every)` brings one to rest on a stop, or a page at a time (`paging`).
`RETRO_SCROLL=ios` (or `android`) tries another system's.

A view moves by the screen's own pixels: on a phone a unit of the layout is two to four of them. The kit's panels, pages,
lists and shelves do it themselves; a view of your own draws its content between `beginFine(0, scrollFine(id, v))` and
`endFine()`, and `staysPut: body` is for what keeps its place in it, a head over the rows. Tell the kit of such a view with
`inScroller(true)` before its content and `inScroller(false)` after: a finger that comes down on a row lights it after
`pressShowMs` (90), not on its way to scroll.

`memo(key, inputs): body` keeps a part of the window that has not changed: its code does not
run again until `inputs` do (or the pointer or a key is in it), and it is drawn from what it
kept -- a dashboard's still half, a long form beside a spinner.

**Games** (`retroui/game`) run in the window's frame like any other part of an app: a screen
of the game's own pixels made as big as whole pixels allow, a fixed step whatever the display,
the keyboard and game controllers on every system (XInput, Game Controller, evdev, Android's and
the browser's), sprites from a sheet drawn in one batch, a camera, tile layers, collisions,
particles and sounds. `examples/starcatch.nim` is a whole game:

```nim
import retroui, retroui/game
let sheet = spriteSheet(loadPicture("hero.png"), 16, 16)
var hero = Sprite(x: 40, y: 120)
app "Runner", 960, 540:
  gameScreen(320, 180, color(20, 24, 40))
  for step in gameSteps():                  # 60 a second
    if held(KeyRight) or pad().right: hero.x += 1.5
    hero.frame = animFrame(0, 4, fps = 8)
  follow(hero.x, hero.y, worldW = 2000)
  drawSprites(sheet, [hero])
```

**Animations** (`retroui/motion`): `animate(target, how)` takes a number, a color or a box to
where it is sent -- a spring (`springBouncy`) or a timed curve (`ease(300, cvBack)`);
`animateChanges(how): body` makes every control in it glide when the layout moves it, as
SwiftUI's `withAnimation` does; `keyframes([(0), (300, -24.0), (600)])` for a hop or a
pulse. **Lottie** animations -- After Effects' through Bodymovin, LottieFiles' -- play with
`lottie(readLottie("hello.json"), 240, 240)` (`retroui/lottie`), drawn crisp at any size, with
their masks, track mattes and trim paths. Drawn by the GPU, a Lottie of shapes is the
window's own shapes; its gradients and masked layers are each painted alone, as big as
their box, and kept while they stay the same -- a frame of one allocates nothing, on the CPU or
the GPU. With less movement asked, each is at its end,
or a still frame, at once; while the device saves power, what moves by itself runs at 30 frames
a second (`retroui/powerwatch`).

0.99.34 plays more of what files carry: a Lottie's repeaters, text and picture layers, the
effects Fill, Tint, Drop Shadow and Gaussian Blur, masks' feather and opacity, luma mattes and
the expressions After Effects writes most -- `loopOut`, `loopIn`, `wiggle`, a value growing with
`time` -- (read from their text: no JavaScript is run). An **SVG's own animation** (SMIL:
`animate`, `set`, `animateTransform`, `animateMotion`) plays with
`svgAnimation(readSvgAnimation("loading.svg"), 64, 64)` (`retroui/svganim`), each frame drawn by
the kit's SVG reader at the screen's resolution; CSS animations and those a click begins are not
played. **Along a path**: `alongPath(points, ms)` gives a place and the way it goes there
(`x`, `y`, `angle`) moving in time, `pointAlong(points, t)` one place; `morphed(a, b, toB)` makes
one shape into another on a spring (a play mark into a pause), `morphPoints` at a place of your
own. A canvas's paths take the same: `pointAlong(path, t)`, `alongPath(path)`, `morphPath(a, b,
t)`, `pathPoints`.

```nim
import retroui, retroui/canvas2d
let road = newPath2D("M 20 150 C 90 10, 200 10, 240 100 S 320 170, 340 40")
app "Along", 380, 200:
  canvas2d(ctx, 360, 180):
    ctx.stroke(road)
    let p = alongPath(road, ms = 3000)
    ctx.translate(p.x, p.y)
    ctx.rotate(p.angle)
    ctx.fill(newPath2D("M 12 0 L -8 -8 L -4 0 L -8 8 Z"))
```

**Shaders of your own** (`retroui/effects`): write a fragment shader's
`vec4 effect(vec2 uv, vec2 px)` -- `picture(uv)` is what is under it, its numbers in a uniform
block of up to 128 bytes --, make it a Nim module with `python3 tools/shaders.py --effect
ripple.frag` (its code for OpenGL, OpenGL ES, Vulkan, Direct3D 11 and 12, Metal and WebGPU), and
draw it over a place: `drawEffect(r, rippleEffect, [strength])`. One that uses `uTime` moves while
it is shown and asks for nothing when it is not; `newEffect(..., cpu = ...)` gives it a way on
the CPU where there is no GPU. examples/shaderfx.nim.

## Whiteboard

`retroui/board` is a whiteboard's document, in the manner of tldraw: pages
of shapes on an endless canvas, with undo and redo, hit-testing, snapping
and the outlines each shape is drawn with -- at any zoom, on the CPU or the
GPU (`fillContours`). `retroui/freehand` is its ink: the outline of a stroke
from a pen, a finger or the mouse, thinner where it was drawn fast or
pressed lightly (real pressure from a pen), tapered if asked, as one
polygon.

![Retro Board: notes, shapes with labels, arrows held by the shapes, a frame](../board.png)

```nim
import retroui/board
let b = newBoard()
b.change("Flow"):                       # one step to undo
  let a = b.addShape(b.geoShape(gkRectangle, 0, 0, 200, 120))
  var n = b.noteShape(400, 60, "Ship it")
  let c = b.addShape(n)
  var ar = b.arrowShape(0, 0, 0, 0)     # held by both: it follows them
  ar.t0 = Terminal(bound: a, nx: 0.5, ny: 0.5)
  ar.t1 = Terminal(bound: c, nx: 0.5, ny: 0.5)
  discard b.addShape(ar)
writeFile("flow.png", encodePng(b.renderBitmap([], scale = 2)))
writeFile("flow.svg", b.toSvg([]))
b.saveBoard("flow.board")
```

- **Shapes:** freehand ink and the highlighter; 31 geometric shapes
  (rectangle, rounded, ellipse, diamond, star, cloud, heart, check box,
  cylinder, document, speech bubble, cube, person, lightning, moon,
  arrows…) with labels; arrows that hold on to shapes (to their edge, or a point
  of them), bent, with seven kinds of head and a label; lines through
  points, straight or smooth; text (wrapped or as wide as its words);
  sticky notes; frames; pictures; groups.
- **Styles:** twelve colors (light and dark sets), fill none / semi /
  solid / pattern, hand-drawn / dashed / dotted / solid / sketch lines
  (sketch: each edge drawn twice, loosely, the pattern a quick hatching),
  four sizes, alignment, opacity; ten fonts -- six handwriting fonts the
  module carries (Caveat, Patrick Hand, Architects Daughter, Gochi Hand,
  Indie Flower, and Aref Ruqaa for Arabic; SIL OFL, about 480 KB) and
  FreeSans, FreeSerif, FreeMono and FreeSerif Italic. A letter the font
  lacks is set in another (`fontSpans`): Arabic after a handwriting font
  in Aref Ruqaa, else in FreeSerif.
- **As Excalidraw's options:** a fill color of its own (`fillColor`),
  fills hachure / cross-hatch / zigzag / dots (`fillLines`), sloppiness
  (`roughness`: architect, artist, cartoonist), sharp or round edges
  (`round`, `roundCorners`), straight, curved and elbow arrows (`elbow`,
  `elbowPath`), the canvas's color (`paper`, `paperColors`), links
  (`link`), the next step of a flowchart (`addConnected`), `findText`.
- **Editing:** move, size and turn (about any point, rotated shapes in
  their own frame), flip, align, distribute, order, group, lock, copy and
  paste (`toClipboard`, `pasteShapes`), duplicate; `snapBox` lines edges
  and middles up; `textCaret` / `textIndexAt` for typing in a shape.
- **Memory:** a picture is kept once (`addAsset`), however often it is
  moved or undone; the steps to undo keep at most `boardUndoBudget` bytes, the
  drawings `drawingBudget` (the ones asked for longest ago go first;
  `forgetDrawings` when memory is short).
- **Thousands of shapes:** a shape too small to read at the zoom
  (`briefAt`: letters under 6 pixels) is drawn in brief
  (`drawingOf(s, brief = true)`) -- its box, fill and colors, its words as
  bars -- made in a fraction of the time: 5,000 shapes zoomed out in 9 ms a
  frame, not a second. Zoomed in, making drawings takes 8 ms of a frame at
  most (`startDrawing`, `drawingFor`; `behind`: ask for a frame more), the
  rest drawn in brief until the next frames make them.
- **Files:** `.board` (JSON, pictures inside), PNG (`renderBitmap`: any
  scale, transparent or on the canvas's color), SVG and PDF (vectors,
  text as outlines).

`examples/retroboard.nim` is **Retro Board 1.7.0**, a whiteboard app made of
it: the 3.1 title bar on phones and tablets, a status bar (the tool's
hint, page, shapes, zoom, memory), the color schemes and Appearance, a
floating tool bar (select, hand, draw, highlighter, eraser, laser,
shapes, arrow, line, text, note, frame, picture), pages, zoom; Excalidraw's
options in Retro Atelier's docked panels (`retroui/dock`), tabs grouped by
what they are about -- **Color, Stroke, Fill** (stroke and background
colors, opacity; stroke style, width, sloppiness, edges; hachure,
cross-hatch, zigzag, dots), **Text, Arrow, Shapes** (fonts, size, align;
arrow type and arrowheads; all 31 shapes) and **Arrange, Board, Info**
(layers, align, distribute, flip, actions; pages, the canvas's color,
grid and snap; the memory) -- dragged, floated, folded to icons (on a
phone, a strip of them), hidden with Tab, kept between runs; lines that
hold on to the shapes they are drawn from and to; links opened from
a badge, Ctrl+Arrow for a flowchart's next step, Find, Position and Size,
Stats (with the memory used, and Free Memory), Zen and View modes; File >
Draw from Words (vector art by your AI service or the device's model, put
on the board as a picture); pinch to
zoom and two fingers to pan on a phone (the toolkit's
`ui.pinch`, `ui.panDX` / `panDY`); a long press for the menu; the
keyboard shortcuts of tldraw on a desktop; saved as you go. About 2 MB as
an APK (`nimble boardapk`).

| | |
|---|---|
| ![Retro Board in the dark](../board-dark.png) | ![Retro Board on a phone](../board-phone.png) |
