# Animation and games

(Retro Nim UI 0.99.63 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

Things that move by themselves: a value eased to its target, a spring, a timer, sprites at a
fixed step. Frames come only while something moves.

## New in 0.99.37

- A colour animated with a spring or `cvBack`/`cvElastic` no longer overshoots: past its end it
  flashed. Positions and sizes still bounce (`colorAnimation(how)` gives the way a colour takes).
- Android: motion moves to the refresh its frame was begun by (`motionOnBeat`), not to the time
  the code ran: smoother on a busy phone. Nothing to change.
- Tuning a speed or a spring's stiffness: `knob("stiffness", 180.0, 50, 400)` (`retroui/knobs`),
  a slider under F11, kept between runs.

## New in 0.99.36

- A part that moves with the clock and nothing else (a spinner of your own, a blinking dot, a
  shimmer): `timedPart(r, everyMs, draw, ui.now)` -- the kit draws only it between the app's
  frames. Not for anything the person moves: that is the app's frame.
- A long GIF (`animation`) of big frames plays through one picture: no GPU texture a frame.

## New in 0.99.35

- Lesson 22 (tutorials/22-shader-motion): a shader of your own, a dot along a line, a shape into
  another, an SVG that moves.
- Charts' lines as steps: `ChartOpts(stepped: true)`.

## New in 0.99.34

- Along a path: `let p = alongPath(points, ms = 3000, closed = true)` then draw at `p.x`, `p.y`
  turned by `p.angle`; `pointAlong(points, t)` for a place of your own. A canvas's `Path2D`:
  `alongPath(newPath2D("M10 80 C40 10, 65 10, 95 80"))`, `pointAlong(path, t)`.
- One shape into another: `morphed(playShape, pauseShape, playing)` on a spring;
  `morphPath(a, b, t)` for paths.
- Lottie plays repeaters, text and picture layers, Fill/Tint/Drop Shadow/Gaussian Blur and the
  usual expressions (`loopOut`, `wiggle`); an SVG's own animation:
  `svgAnimation(readSvgAnimation("loading.svg"), 64, 64)` (`import retroui/svganim`).
- A shader of the app's own over a place: `python3 tools/shaders.py --effect ripple.frag`, then
  `drawEffect(r, rippleEffect, [strength])` (examples/shaderfx.nim).

## New in 0.99.32

- A page's parts come in as it opens: `risen(i): body` -- up a little from clear, each after the
  one before, timed from the page's opening by the kit (`pageOpened`; `notePageOpened()` when you
  switch pages your own way). `risen(i, rfRight)`, `rfOpen`; `beginRisen(i, ms, step, dy)`.
- Pages of a `bottomNav` or `navRail` slide or fade together: `transition = ptSlide` and
  `navPages(page): case navPage ...`.
- A number gliding to its value as text: `countUp(v, decimals = 1, suffix = "%")` (kept: nothing
  made at rest). One beat: `beat("sample")` as a value comes, `pulse("sample")` 1 to 0.
- Left alone two seconds (`restingMs()`), live values jump instead of gliding: a glide of your
  own takes `liveMs(ms)` (0 then) -- a monitor wakes once a sample, not thirty times.
- `arc(cx, cy, r, a0, a1, w, c, to = c2, glow = 4)`: an arc turning color, a soft light round it.
- Everything above stands still at once with less movement asked.

## New in 0.99.31

- `flung(hit, step, pitch, 0 .. last)` (`retroui/motion`): a value a finger or the mouse drags
  along steps -- a strip of photos, a picker's wheel, pages --, a third of the way past the ends,
  thrown and sprung to the nearest step (`step`, the app's: set it to go there); `.pos` the pixels
  to draw from. `hit` is the control's `interact(id, r, drags = true)` -- `drags` keeps a finger's
  drag on a phone.
- `drawBitmapMesh(b, cols, rows, pos, tex, tints)`: a picture over a grid of cells whose corners
  are `pos` -- bent round a cylinder, a page's curl, perspective --, each corner's tint mixed
  across (a shade where it turns away). One draw on the GPU, the same pixels on the CPU.
  examples/reel.nim and tutorials/21-reel bend a photo strip so.
- `pictureOnGpu(drawPage)` (0.99.52): the app's own drawing, where it would be in the window, made into a
  picture by the GPU and held by it alone -- the page that curls over the mesh, `tex` in device pixels. `nil` where
  the processor draws, or in the first frame of a new window size: `pictureOf(r, body)` then. Made once as the turn
  begins, again when `gpuHolds(b)` says it is gone (some 120 frames undrawn); `into = b` draws it again in its place,
  `gpuLetGo(b)` gives it back. (0.99.61) `area = r`: that part of the window only; `scale = 0.5`: half its size, a quarter
  of the memory -- for a page that moves, one behind, a cover; `tex` in the picture's own pixels then (`b.w` x `b.h`).
  `gpuKeep(b)`: made ahead, it stays though it is not drawn, until `gpuKeep(b, false)`; what they take: `gpuPictureBytes()`.

## New in 0.99.15

- Frames a timer asked for (`wakeIn`, `wakeInShown`), a spring's or a clock's, are counted
  "animating" in the frame report and the speed log, apart from "at rest": at rest is frames that
  input brought with nothing moving, and an app at rest has none.
- `discs(points, r, c)` with the dots apart (a dot-matrix clock) draws each as the GPU's disc
  shader does: a cell that changes sends nothing (0.99.14).

## In detail

- `animated(target, ms)` glides a number (a panel's x, a bar's width);
  `start = 0` counts up from there the first time (a score as its page opens);
  `easedSince(shownAt, ms, delay)` a page's own timeline (bars rising one after another).

- `retroui/motion`: `sprung(target, springBouncy)` (a spring: sent elsewhere
  half way it turns with its speed), `presence(shown)` (`.present` while it
  comes in or goes out, `.t` 0..1 to move and fade by), `glided(place(w, h),
  key = item.name)` (a box the layout moved glides there; a scroll does
  not), `dragSnap(r, points)` (`.r`, `.dragging`, `.snapped`),
  `staggered(i)`, `fixedSteps(10, running = playing)` (`.n` steps, `.alpha`),
  `played(open, [tween(0, 90, 400, cvExpo), tween(0, 1, 250, cvBack)])` (timed
  steps one after another -- back when `open` turns false; `together`, `loop`),
  `travelled(r, key)` (a box flying across the window: a card into its dialog),
  `easedTo(target, 400, cvBack)` (a value along a curve; `easedToAt(id, ...)` by an id of
  your own, the same from anywhere; `movingAt(id)` true while one is on its way -- draw again
  what moves with it, keep what does not). All of them ask for frames only while they move and
  are at their end at once with less movement asked (`reducedMotion`).

**Long feeds, pictures, games, animation (0.97).** A list of thousands of rows of any height
is a `feed` -- only the rows near the screen run, each measured once; never a plain loop over
all of them in a `panel`. Pictures in it are `picture(src, w, h)` (decoded in the background at
the size drawn, kept under `pictureBudget`), never `loadPicture` in the frame:

```nim
import retroui/[feed, picture]
var news: Feed                                 # (a global: the feed's own state)
for i in feed(posts.len, news):                # rowH = an estimate of a row's height
  withId(posts[i].id):                         # (each row by its own key)
    label posts[i].who, bold = true
    paragraph posts[i].text
    if posts[i].photo.len > 0: picture(posts[i].photo, h = dp(240))
    if i mod 10 == 5: listVideo(posts[i].clip)  # (the one most in view plays)
if news.refresh: reload()                      # (pulled down)
if news.more: loadMore()                       # (near the end, once)
news.loading = fetching                        # (its skeleton rows); news.error = "..."
scrollTo(news, 0)                              # scrollBy, inserted(news, at, n), removed
```

`memo("summary", total, count): body` keeps a part that did not change (its code runs again when
the inputs change). `animate(target, ease(200))` / `animate(target, springBouncy)` for a
number, a `Color` or a `Rect`; `animateChanges(springSmooth): body` -- the controls in it glide
when the layout moves them (wrap a list's rows in `withId(key)`); `keyframes([(0, 0.0), (300,
-24.0), (600, 0.0)])`; `lottie(readLottie("a.json"), 200, 200)` (`retroui/lottie`: masks,
track mattes and trim paths too). While the device saves power, what moves by itself gets 30
frames a second (`retroui/powerwatch`, every app; `followPowerSaving = false` for a game that
needs every frame). A game
(`retroui/game`):

```nim
import retroui/game
let sheet = spriteSheet(loadPicture("sprites.png"), 16, 16)   # (at the start, not in the frame)
var hero = Sprite(x: 40, y: 120)              # frame, angle, flipX, tint, fade, depth, fixed
app "Game", 960, 540:
  gameScreen(320, 180)                        # the game's pixels, whole-pixel scaled
  for step in gameSteps():                    # 60 a second: the logic here, not per frame
    if held(KeyRight) or pad().right: hero.x += 1.5
    if pressed(KeySpace) or padPressed(pbA): jump()
  follow(hero.x, hero.y, worldW = 2000)       # (camera)
  drawTiles(sheet, level)                     # TileLayer: tileLayer(cols, rows, 16)
  drawSprites(sheet, [hero])                  # one batch; drawParticles(sparks)
```

`moveBy(level, box, dx, dy)` walks a box against solid tiles; `overlaps(a, b)`,
`SpatialGrid` for many things; `Particles` (`burst`, `step`); `playSound(makeTone(880, 80))`.

- Pictures: `drawBitmapTurned(b, cx, cy, w, h, angle, alpha)` (turned and scaled, smooth, the
  GPU's where it draws; `smooth = false` while it moves), `drawBitmapRound(b, cx, cy, r, angle)`
  (cut into a disc once, turned), `drawBitmapFaded(r, b, alpha, radius)` (laid `alpha` of it
  over what is there), `marqueeText(r, text, fade = 16)` / `marquee(text)` (glides when it
  doesn't fit, its ends faded), `ui.dt` (seconds since the last frame); `let pic = offscreen(r): button("Play")` makes what kit drawing puts
  in `r` a picture (clear where nothing is; the controls still take clicks at `r`) --
  `offscreen(w, h): report()` lays it out from the top left, taller than the window if need be,
  and `copyToShared(file, sfPictures)` puts its PNG in the user's Pictures (0.99.42); a canvas's
  still part: `ctx.layer("face", version, back): back.fillRect(...)` drawn once, put back one to
  one each frame -- what moves is drawn on `ctx` after it. `ctx.drawImage(b, x, y)` one to one
  on whole pixels is a straight copy (fast); scaled or turned it samples.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `wakeIn(16)` every frame for something that does not move now | the app never rests: battery, heat | `animated`, `sprung`: they ask for frames only while they move |
| An animation drawn while scrolled out of view | frames for nothing | `wakeInShown(rect, ms)` |
| Moving a game's logic by the frame's time | faster on a 120 Hz screen | `gameSteps`: a fixed step whatever the display |
| A dot-matrix built as one `polygon` of every dot | a mask made and sent each change | `discs(points, r, c)` |
| Easing with your own timer and `ui.redraw` | frames for ever, the eased look lost | `animated(target, ms)`, `easedTo` |

## In five lines

1. `animated` and `sprung` move a number and ask for frames while it moves.
2. `wakeInShown` for what changes where it is drawn.
3. Games: `gameSteps`, `spriteSheet`, `Particles`.
4. Frames a timer drew are "animating" in the report.
5. Discs, rings and arcs are the GPU's shaders: growing ones cost nothing more.
