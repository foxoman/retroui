# Feeds, games and animation

[The guide](../controls.md) · Before: [Canvas and reports](canvas-and-reports.md) · Next: [Sound and video](sound-and-video.md)

A list of thousands of rows of any height is a `feed`: only the rows near the
screen run, each measured once, the one at the top kept in place while rows
above it change size. Pictures in it come with `picture` -- decoded in the
background at the size drawn, kept under a budget. `memo` keeps a part of the
window that did not change. `animate`, `animateChanges` and `keyframes` move
things, `lottie` plays After Effects' animations, and `retroui/game` has a
game's screen, its steps, sprites and controllers (0.97).

## feed: thousands of rows

Rows of any height -- posts, messages, a store's items -- of which only those near the screen run, each measured once and kept; the first on the screen stays put while the rows above it change size; pull to refresh, more near the end, its loading, empty and error states; `scrollTo`, `scrollBy`, `inserted`, `removed`. On a phone, a row a finger taps is at least 44 points tall.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![feed: thousands of rows, normal](../controls/feed-normal.png) | ![feed: thousands of rows, touch screen](../controls/feed-touch-screen.png) | ![feed: thousands of rows, dark scheme](../controls/feed-dark-scheme.png) |

```nim
var shotFeed: Feed

for i in feed(5000, shotFeed, height = 200):
  label ["Amal", "Badr", "Huda"][i mod 3] & " · " & $(i + 1) & "m", bold = true
  paragraph(if i mod 2 == 0:
    "The sea was calm this morning."
  else:
    "Three photos from the trip, and the boats coming in at noon.")
```

## picture: photos for lists

A picture from a file or a web address, decoded in the background at the size it is drawn, kept under `pictureBudget` (the least recently drawn let go), a shimmer while it comes; scrolled past before its turn, it is never decoded. `dark` is a dark scheme's own picture, `fit` covers or contains, `round` a disc. `listVideo` plays the video most in view in a feed, the others a still.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![picture: photos for lists, normal](../controls/picture-normal.png) | ![picture: photos for lists, touch screen](../controls/picture-touch-screen.png) | ![picture: photos for lists, dark scheme](../controls/picture-dark-scheme.png) |

```nim
let shotPhoto = sampleRoot / "photo.jpg"
if not fileExists(shotPhoto):
  createDir(sampleRoot)
  writeFile(shotPhoto, encodeJpeg(samplePicture(360, 240, 3), 85))

row:
  picture(shotPhoto, w = 180, h = 120)
  shimmer(place(100, 120))
```

**API**

```nim
proc shimmer*(r: Rect; radius = -1.0)
```

A gray placeholder in `r` where something is still coming, a band of light sweeping across
it (unless motion is reduced) -- frames asked for only while it is in view (0.97: what a
picture shows until it is decoded). `radius` -1: 6 design pixels.

## memo: a part kept

A part of the window whose code runs again only when `inputs` change -- or the pointer or a key is in it --, drawn from what it kept in between, its controls' ids the same: a dashboard's still half, a long form beside a spinner.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![memo: a part kept, normal](../controls/memo-normal.png) | ![memo: a part kept, touch screen](../controls/memo-touch-screen.png) | ![memo: a part kept, dark scheme](../controls/memo-dark-scheme.png) |

```nim
var shotTotal = 12

memo("summary", shotTotal):
  label "Orders today: " & $shotTotal, bold = true
  label "Kept: drawn again only when the total changes"
spinner()
```

**API**

```nim
template memo*(key: string; inputs: typed; body: untyped)
```

A part of the window whose code runs again only when `inputs` changed (React's memo,
Compose's skipping; 0.97): while they are the same, what it drew last is drawn again as it
was -- its code is not run -- so an animation elsewhere in the window, a caret blinking, a
video playing re-run their own parts, not this one. It runs as usual when the pointer moves
over it, a button is down, a key is pressed, it has the focus, a screen reader reads the
window, its place, its width, the colors or the look changed, or it asked for a frame itself
(an animation). (0.99.40) While the pointer rests where it was when it ran, nothing pressed,
it is drawn as kept: the control under it still lit, its tooltip and the pointer's shape kept.
(0.99.3) A part with a system view in it -- a video, a web page, a package's view
(`viewNode`) -- is not kept: the view is shown by its code, which runs every frame.
`inputs`: everything it shows (a tuple of them, an object) -- what it reads that is not in
them is not seen to change. `key`: tells this part from the others.

```nim
memo("post:" & $p.id, (p.text, p.likes, p.liked)):
  label p.author, bold = true
  paragraph p.text
```

```nim
proc memosReplayed*(): tuple[replayed, ran: int]
```

How many `memo` blocks were drawn from what they kept, and how many ran their code, since
the program started (0.97).

## animate, animateChanges, keyframes

`animate(target, how)` takes a number, a color or a box where it is sent -- a spring (`springBouncy`) or a timed curve (`ease(300, cvBack)`); `animateChanges(how): body` makes every control in it glide when the layout moves it (a row added above, a list sorted), each known by its `withId`; `keyframes` plays a line of values (a hop, a pulse). With less movement asked, each is at its end at once.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![animate, animateChanges, keyframes, normal](../controls/animate-normal.png) | ![animate, animateChanges, keyframes, touch screen](../controls/animate-touch-screen.png) | ![animate, animateChanges, keyframes, dark scheme](../controls/animate-dark-scheme.png) |

```nim
var shotOn = true

fill(place(240, 24), animate(if shotOn:
  color(40, 140, 90)
else:
  color(200, 60, 60), ease(200)))
animateChanges(springSmooth):
  for t in ["Milk", "Bread", "Eggs"]:
    withId(t):
      label t
label "A hop: " &
    $int(keyframes([(0, 0.0), (300, -24.0), (600, 0.0)], playing = false))
```

**API**

```nim
template animate*[T: float | Color | Rect](target: T; how: Animation = springSmooth; key = ""): T
```

`target` -- a number, a color, a box -- reached the way `how` says (0.97): a spring
(`springSmooth`, the default; `springBouncy`...) or a timed curve (`ease(300, cvBack)`).
Sent somewhere else on the way, it goes on from where it is. The first time it is there at
once; frames are asked only while it moves; with less movement asked, there at once. Each
call is its own value by where it is in the code (and `key`, in a loop).

```nim
fill(r, animate(if hovered: th.accent else: th.face, ease(150)))
let x = animate(if open: 0.0 else: -260.0, springSnappy)
```

```nim
proc ease*(ms = 250; curve = cvCubic; side = easeEnd): Animation
```

A timed way: `ms` milliseconds along `curve` (0.97).

```nim
template animateChanges*(how: Animation = springSmooth; body: untyped)
```

Every control `body` places glides to where the layout puts it when that changes -- a row
added above pushes the others down smoothly, a panel that opens moves what is under it, a
list sorted again goes to its new order -- the way `how` says (0.97), as SwiftUI's
withAnimation and Compose's animateContentSize do. Each control is known by its place among
the boxes of its scope: wrap a list's rows in `withId(key)` (their names, not their
indexes) and a row keeps its own as it moves. The layout itself goes on from where they
are, at once: a click lands where the control is drawn; a scroll moves them at once. With
less movement asked, all at their places at once.

```nim
animateChanges(springBouncy):
  for t in tasks:                     # (sorted, filtered, added to: each row glides)
    withId(t.name):
      checkbox t.name, t.done
```

```nim
template keyframes*(frames: openArray[tuple[ms: int; value: float]]; curve = cvCubic;
                    side = easeBoth; loop = true; playing = true; key = ""): float
```

A value along a line of keyframes -- `(ms, value)` each, in order -- played from the frame it
is first asked (0.97): eased between each two along `curve`, again and again while `loop`
(else it stays at the last); not `playing`, or with less movement asked, its first value
and no frames asked. A bounce, a pulse, a shake: what one curve is not enough for.

```nim
let y = keyframes([(0, 0.0), (300, -24.0), (600, 0.0), (1400, 0.0)])   # a hop, a rest
let s = keyframes([(0, 1.0), (500, 1.15), (1000, 1.0)], cvSine)        # a pulse
```

```nim
proc keyframeValue*(frames: openArray[tuple[ms: int; value: float]]; at: float;
                    curve = cvCubic; side = easeBoth): float
```

The value at `at` milliseconds of a line of keyframes -- each a time and a value, in order
--, eased between each two along `curve`; before the first its value, after the last its.

## lottie: After Effects' animations

A Lottie animation -- After Effects' through Bodymovin, LottieFiles' -- played in the layout, drawn crisp at any size: shape layers, gradients, precompositions, parents, eased and held keyframes, masks, track mattes and trim paths. `readLottie` reads a file, `drawLottie` draws a frame on a canvas; with less movement asked, a still frame.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![lottie: After Effects' animations, normal](../controls/lottie-normal.png) | ![lottie: After Effects' animations, touch screen](../controls/lottie-touch-screen.png) | ![lottie: After Effects' animations, dark scheme](../controls/lottie-dark-scheme.png) |

```nim
discard

lottie(shotLottieAnim, 120, 120, playing = false)
```

## game: sprites, a game's screen

`gameScreen(w, h)` is a game's own pixels made as big as whole pixels allow; `gameSteps()` its logic 60 times a second whatever the display; `held`, `pressed` and `pad()` the keys and game controllers; `drawSprites` a sheet's frames -- turned, mirrored, tinted, faded, by depth -- in one batch; `drawTiles`, `moveBy`, `Particles`, `follow`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![game: sprites, a game's screen, normal](../controls/sprites-normal.png) | ![game: sprites, a game's screen, touch screen](../controls/sprites-touch-screen.png) | ![game: sprites, a game's screen, dark scheme](../controls/sprites-dark-scheme.png) |

```nim
let shotSheet = block:
  let b = newBitmap(32, 16)
  for y in 0 ..< 16:
    for x in 0 ..< 32:
      let dx = float(x mod 16) - 7.5
      let dy = float(y) - 7.5
      if dx * dx + dy * dy < 49:
        b.px[y * 32 + x] = if x < 16:
          0xFFF0C040'u32
        else:
          0xFF50A0F0'u32
  changed(b)
  spriteSheet(b, 16, 16)

discard gameScreen(80, 45, color(16, 20, 36))
drawSprites(shotSheet, [Sprite(x: 10, y: 15),
                        Sprite(x: 32, y: 10, frame: 1, angle: 0.5),
                        Sprite(x: 54, y: 18, tint: color(255, 120, 120, 255))])
```

---

[The guide](../controls.md) · Before: [Canvas and reports](canvas-and-reports.md) · Next: [Sound and video](sound-and-video.md)
