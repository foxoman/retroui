# Layout

[The guide](../controls.md) · Before: [Getting started](getting-started.md) · Next: [Text](text.md)

Controls go down the window, one under the other. `row` puts them side
by side, `col` stacks them inside a row, and groups, cards, forms, tabs and
splitters hold them. Sizes are **design pixels**: they grow with the
screen's density and with the size the user picks, so the same numbers fit
a phone, a laptop and a 4K screen. The window's content scrolls when it is
taller or wider than the window, always with the standard scroll bars.

## Rows and columns

`row` puts controls side by side at their own widths; when the row is full they wrap. A label that ends in ':' wraps with the control after it, never alone at the end of a line (`keepWithNext` for any other pair). `col` makes a column inside a row.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Rows and columns, normal](../controls/rows-normal.png) | ![Rows and columns, touch screen](../controls/rows-touch-screen.png) | ![Rows and columns, dark scheme](../controls/rows-dark-scheme.png) |

```nim
var colA = true
var colB = false

row:
  button "One"
  button "Two"
  button "Three"
row:
  col:
    label "A column"
    checkbox("in a row", colA)
  col:
    label "Another one"
    checkbox("beside it", colB)
```

**API**

```nim
template row*(body: untyped)
```

Widgets side by side, each at its natural width (wrapping when full).

```nim
template row*(widths: openArray[int]; body: untyped)
```

Widgets side by side in columns: a width > 0 is fixed, -1 shares the
rest, 0 is the widget's own width. More widgets than widths wrap.
The widths are design pixels, scaled as everything is: write
`row([80, -1])`, not `row([dp(80), -1])` (that scales twice: the
columns too wide on a tablet or a phone); widths measured on the
screen (a text's width) go to `rowPx`.

```nim
template col*(body: untyped)
```

Widgets stacked top to bottom (a column inside a row).

```nim
template col*(width: int; body: untyped)
```

A column `width` design pixels wide.

```nim
template rowPx*(widths: openArray[int]; body: untyped)
```

`row` with widths in logical pixels, as they are (measured on the
screen: `textWidth`, `dp`): not scaled again.

```nim
proc keepWithNext*()
```

In a row that wraps (`row:` without widths): the next widget goes to
the next line with the one after it when the two do not fit on this
one together -- a label stays with its field. A `label` that ends in
':' does this of itself. (The second widget's width is last frame's:
the first frame, one frame more.)

## Widths in a row

`row([widths])` gives each control its width: a number is fixed, -1 shares the room left, -2 takes two shares, 0 is the control's own width.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Widths in a row, normal](../controls/rowwidths-normal.png) | ![Widths in a row, touch screen](../controls/rowwidths-touch-screen.png) | ![Widths in a row, dark scheme](../controls/rowwidths-dark-scheme.png) |

```nim
var firstName = "Sultan"
var lastName = "Al Isaiee"
var docPath = "Documents/Budget.csv"

row([80, -1]):
  label "Name:"
  edit firstName
row([80, -1, -2]):
  label "Shares:"
  edit firstName
  edit lastName
row([80, 0, -1]):
  label "Own width:"
  button "Browse..."
  edit docPath
```

## spring and space

`spring()` pushes what comes after it to the row's right end: the place for OK and Cancel. In a column it pushes it to the bottom of the room there is: a button at a page's foot. `space(px)` leaves room, down in a column or right in a row.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![spring and space, normal](../controls/spring-normal.png) | ![spring and space, touch screen](../controls/spring-touch-screen.png) | ![spring and space, dark scheme](../controls/spring-dark-scheme.png) |

```nim
row:
  label "Total: 120.000"
  spring()
  button("OK", isDefault = true)
  button "Cancel"
space(12)
row:
  button "Left"
  space(40)
  button "After a space"
```

**API**

```nim
proc spring*()
```

In a row: the widgets after it go to the row's right end. In a column
(the window, a pane, a `col`, a group): those after it go to the
bottom of the room it has -- a button at a page's foot -- as tall as
they were last frame (the first frame, a frame more).

```nim
proc space*(px = Gap; scaled = false)
```

Empty space: down in a column, right in a row -- `px` logical pixels, or with `scaled`
design pixels (as `col`'s width and `beginRow`'s widths are: `space(16, scaled = true)`).
After a row's `spring` it is kept at the row's end too. In a row of widths `space(0)` is
an empty cell: `row([-1, 0]): space(0); button("OK")` puts OK at the row's end (as
`row: spring(); button("OK")` does).

## setBareWindow, a look of your own: setLook

`setBareWindow(true)`: no title bar of the kit's (a phone's caption, the 3.1 frame's, none kept for one), no padding round the content (`Pad` 0) and `remainingH` the height that is truly left, however little -- for a widget-like app, a floating window, a canvas that fills the window; switchable at any time (`bareWindow`). An app's own frame loop that never calls `captionBar` gets no room for a title bar either. Sizes the app sets in `ui.m` stay set when the window's size changes. `setLook(lookGlass)` switches the look and its colors together (as light or dark as before, or as the system with `systemColors`); `setLook(lookGlass, dark = true)` keeps them dark whatever the system says. In a row, `space` after a `spring` is kept at the row's end, several springs share the room (two round a label put it in the middle), and `space(16, scaled = true)` counts in design pixels as `col` does.

*A bare window is the app's own: nothing of the kit's round it.*

```nim
row:
  spring()
  label "In the middle"
  spring()
```

**API**

```nim
proc setBareWindow*(on = true)
```

A bare window (true) or the usual one (false), at any time: no title bar of the kit's --
a phone's, the 3.1 frame's, none kept for one --, no padding round the content (`Pad` 0),
and `remainingH` the height that is truly left, however little: for a widget-like app, a
floating window, a picture or a canvas that fills the window. The system's own title bar,
where it draws one, stays (`setClassicFrame`). `bareWindow` says which.

```nim
proc bareWindow*(): bool
```

The window is bare now (`setBareWindow`).

```nim
proc space*(px = Gap; scaled = false)
```

Empty space: down in a column, right in a row -- `px` logical pixels, or with `scaled`
design pixels (as `col`'s width and `beginRow`'s widths are: `space(16, scaled = true)`).
After a row's `spring` it is kept at the row's end too. In a row of widths `space(0)` is
an empty cell: `row([-1, 0]): space(0); button("OK")` puts OK at the row's end (as
`row: spring(); button("OK")` does).

## setFloatingWindow, setTransparentWindow

`retroui/floating`: the app's window floats over the other apps -- on Android a window over them (the user allows "Display over other apps" once: `canFloat`, `askToFloat`; `retroapk --overlay`, added by itself), its activity behind; on a desktop kept above the others without a frame (`setWindowAbove`). A press beside the app's controls drags it; where it is is kept. `setFloatingSize` changes the floating window's size without its picture's: nothing is shown stretched while the app draws the new size. `setFloatOnly` keeps the app a floating window when it is opened again (`retroapk --float-only`: an activity no one sees). `setTransparentWindow`: the window clear where the app draws nothing, see-through as much as what it draws has alpha -- the GPU keeps the frame's alpha, the CPU makes it; on Linux X11 a compositor must run and it is asked before the window opens.

*A window over the other apps: the system shows it.*

```nim
if not floatingWindow() and canFloat():
  discard
```

## Groups, cards and separators

A group box frames controls that belong together, as a 3.1 dialog does. A card is a raised panel with a title: the tiles of a dashboard. `separator` draws an etched line.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Groups, cards and separators, normal](../controls/group-normal.png) | ![Groups, cards and separators, touch screen](../controls/group-touch-screen.png) | ![Groups, cards and separators, dark scheme](../controls/group-dark-scheme.png) |

```nim
row([-1, -1]):
  group("Group box"):
    label "In a 3.1 group box"
  card("Card"):
    label "A raised panel"
separator()
label "Under a separator"
```

**API**

```nim
template group*(title: string; body: untyped)
```

A group box: a frame with a title around `body` (in the look
`groupLook` says: 3.1's etched line, or a panel with a title strip).

```nim
template group*(title: string; look: GroupLook; body: untyped)
```

A group in a look of its own: `group "Your Measurements", glCaption:`.

```nim
template card*(title: string; body: untyped)
```

A panel drawn as a 3.1 group box (its title set into the top line);
in an `adaptive` row, cards make a dashboard that reflows from one
column (phone) to several.

```nim
adaptive(260):
  card "Sales": label "12,400"
  card "Orders": label "318"
```

```nim
proc separator*()
```

A horizontal etched line.

## Surfaces: frosted glass, shadows, masks

A surface is a panel drawn as you say: what is under it blurred -- real frosted glass, on the CPU and the GPU alike, kept while what is under it does not change -- a face over the blur, its corners rounded (what is put in it kept inside them), a soft shadow under it, a hairline round it (`Surface`: `blur`, `face`, `corner`, `shadow`, `border`, `pad`). `masked` keeps what is drawn in it inside rounded corners: a picture in a circle. In the Glass look the menus, the dialogs and the lists a combo box drops down are frosted glass themselves (`frostedGlass`; the user turns it off with "See-through menus and dialogs" in `appearanceSettings`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Surfaces: frosted glass, shadows, masks, normal](../controls/surface-normal.png) | ![Surfaces: frosted glass, shadows, masks, touch screen](../controls/surface-touch-screen.png) | ![Surfaces: frosted glass, shadows, masks, dark scheme](../controls/surface-dark-scheme.png) |

```nim
let area = place(0, dp(150))
for i in 0 ..< area.w div dp(16) + 1:
  fill(rect(area.x + i * dp(16), area.y, dp(8), area.h), if i mod 2 == 0:
    color(230, 120, 60)
  else:
    color(60, 150, 220))
let glass = rect(area.x + dp(12), area.y + dp(14), dp(190), dp(110))
drawSurface(glass, frostedSurface())
text(glass.x + dp(16), glass.y + dp(16), "Frosted glass", ui.theme.text,
     style(bold = true))
let card = rect(area.x + dp(222), area.y + dp(14), dp(130), dp(56))
drawSurface(card, Surface(face: ui.theme.face, corner: float(dp(8)),
                          shadow: dp(8), border: ui.theme.shadow))
text(card.x + dp(12), card.y + dp(18), "A floating card", ui.theme.text)
let ring = rect(area.x + dp(258), area.y + dp(84), dp(56), dp(56))
masked(ring, float(ring.w) / 2):
  fill(ring, color(40, 160, 110))
  text(ring.x + dp(9), ring.y + dp(20), "circle", color(255, 255, 255))
```

**API**

```nim
template surface*(s: Surface; body: untyped)
```

A panel drawn as `s` says, as wide as the row, as high as what is in it -- frosted glass
over a picture (`frostedSurface`), a card with a shadow, a picture in a circle.

```nim
surface frostedSurface():
  label "Now playing"
  label song.title
```

```nim
proc beginSurface*(s: Surface; w = 0; h = 0; key = "")
```

A panel drawn as `s` says, `w` wide (0: the row's width) and `h` high (0: as high as what
is in it -- known a frame later, as a dialog's); what is put in it until `endSurface` goes
inside it, kept in its rounded corners.

```nim
proc endSurface*()
```

Ends a `beginSurface`.

```nim
proc frostedSurface*(): Surface
```

Frosted glass: what is under it blurred, the window's color over it most of the way,
rounded, a soft shadow and a hairline -- the Glass look's menus' and dialogs' face.

```nim
proc drawSurface*(r: Rect; s: Surface)
```

A surface's shadow, its blurred face and its border in `r` (what is drawn after it, over it).

```nim
proc backdropBlur*(r: Rect; radius = 16; tint = Color(); corner = 0.0; lens = 0; squircle = false;
                   dispersion = 0.0)
```

Frosted glass: what is drawn under `r` so far, blurred -- each color spread about `radius`
logical pixels round it -- with `tint` over it (its alpha: how much of it; none when 0), in
`r` with its corners rounded `corner` pixels (the edge smooth). What is drawn after it is
drawn over it as it is. The same on the CPU and the GPU; while it is on the screen, a
change under it or near it draws it again (what is under it read back, made smaller,
blurred and put back: a little work, more the bigger it is). `lens`: its edge, that many
logical pixels in, bends what is under it as a lens's thick rim does -- what lies just
outside drawn in, squeezed, along its edge (the glass effect's). `squircle`: its corners
a squircle's continuous curve (`glassMaterial`'s), not a circle's arc. `dispersion` (0.99.37,
0 .. 1): the lens's rim bends red less than green and green less than blue, as glass does --
colours fringed along the edge, more the nearer it. Where it would cost
much (`blurCostly`), or `cheapGlass`: its cheaper form, the tint alone, solid (0.99.3) --
(0.99.45) a dimming (a dark tint, under half there) keeps its alpha: the page dimmed behind
a lifted item, not black.

Its cost (0.99.9, as Dial found it): nothing while what is under it stays; each frame
something under it or within `radius` of it moves -- an animation under a sheet of glass,
a clock's hand beneath a frosted face -- the GPU copies what is under it, makes it smaller
and blurs it (a few hundred microseconds on a phone for a card; a whole screen's several
milliseconds), the CPU more. What moves goes over the glass, not under it; or the glass is
a color's alpha (`roundRect` with a see-through color) while it moves.

```nim
template masked*(r: Rect; corner: float; body: untyped)
```

What `body` draws kept inside `r` with its corners rounded `corner` (`beginMask`).

```nim
proc beginMask*(r: Rect; corner: float; squircle = false)
```

What is drawn from here to `endMask` kept inside `r` with its corners rounded `corner`
logical pixels: clipped to `r`, and in its corners what was there before put back, the
edge smooth -- a picture in a circle (`corner` half its side), a card's content in its
rounded corners. Masks may be inside one another. `squircle` (0.99.10): the corners a
squircle's continuous curve, `corner` as far along the sides as it reaches -- the glass
material's are `glassCorner`'s.

```nim
proc endMask*()
```

Ends `beginMask` (on the layer it began on).

```nim
proc frostedFace*(r: Rect; back: Color; corner = 0.0): bool {.discardable.}
```

A face of frosted glass in `r` when the look draws them so (`frosted`): what is under it
blurred, `back` over it most of the way, its corners rounded `corner`; false -- nothing
drawn -- otherwise. With the modern glass effect (`glassEffect`) more of what is under it
shows, a sheen of light down from its top and its edges lit (`glassSurface`).

```nim
proc frosted*(): bool {.inline.}
```

Menus, dialogs and dropped lists drawn as frosted glass now (`frostedGlass`, in the Glass
look).

## The modern glass: glassSurface

With the modern glass effect (`glassEffect`, on in the Glass look; "Glass effect" in `appearanceSettings`) Glass is glass everywhere: the tab bar a capsule floating over the content, which shows through it blurred and scrolls its end out from under it (`ui.floatInset`); the navigation bar, a search bar under it and the status bar one band of glass, what scrolls up under them seen through it blurred, their buttons capsules of glass; menus, dialogs, sheets, alerts and the side menu glass with their edges lit. `glassSurface(r, radius, tint)` draws a pane of it of your own -- what is under it blurred and seen through it, a sheen of light down from its top, its edges lit (`glassRim`); `glassFx()` says whether the effect is on.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![The modern glass: glassSurface, normal](../controls/glass-normal.png) | ![The modern glass: glassSurface, touch screen](../controls/glass-touch-screen.png) | ![The modern glass: glassSurface, dark scheme](../controls/glass-dark-scheme.png) |

```nim
let area = place(0, dp(150))
for i in 0 ..< area.w div dp(16) + 1:
  fill(rect(area.x + i * dp(16), area.y, dp(8), area.h), if i mod 2 == 0:
    color(230, 120, 60)
  else:
    color(60, 150, 220))
let pane = rect(area.x + dp(14), area.y + dp(16), dp(220), dp(56))
glassSurface(pane, float(pane.h) / 2)
text(pane.x + dp(22), pane.y + (pane.h - FontH) div 2, "A capsule of glass",
     ui.theme.text, style(bold = true))
let card = rect(area.x + dp(40), area.y + dp(86), dp(180), dp(52))
glassSurface(card, float(dp(14)), ui.theme.window)
text(card.x + dp(14), card.y + (card.h - FontH) div 2, "A card, its edge lit",
     ui.theme.text)
```

**API**

```nim
proc glassSurface*(r: Rect; radius: float; tint = Color(); lift = 4; clear = false;
                   material = false)
```

A pane of the modern glass (`glassEffect`) in `r`, its corners rounded `radius`: a soft
shadow under it (`lift`), what is under it blurred and seen through it -- bent at its edge
as through a lens --, `tint` over that a little (the field's color when none), a sheen of
light down from its top and its edges lit (`glassRim`), as `glassTint` sets it from clear
to tinted. `clear`: clearer still, for glass over pictures and video (a knob held, a
player's buttons). What goes in it is drawn after it. The floating tab bar, the bars'
buttons, a toast; menus, dialogs, sheets and alerts through `frostedFace`. With
`glassSolid` (reduce transparency) nothing shows through it. `material`: a pane of the
glass material instead (`glassMaterial`, frosted) -- a bar, a card, a menu; the lens
glass is for knobs and small buttons.

```nim
proc glassRim*(r: Rect; radius: float)
```

The lit edge of a pane of glass in `r` (`glassSurface`): a bright line round its top
fading down its sides, a faint one at its foot where the light comes through, a second line
of light just inside its top, and a faint dark hairline round it to set it off what is
behind. With the glass effect, a glint where the light falls (`glassLight`) -- under the
pointer or a finger when one is on it -- and a fainter one across at its foot.

```nim
proc glassFx*(): bool {.inline.}
```

The modern glass effect drawn now (`glassEffect`, in the Glass look).

## The glass effect: lens, light, clear or tinted

The glass bends what is under it at its edge as a lens's thick rim does (`backdropBlur`'s `lens`), its light glints where it falls (`glassLight`; under the pointer or a finger; the phone's tilt with `glassTilt`), and `glassTint` takes it from clear (0.0: what is under it shows most) to tinted (1.0: frosted, easiest to read); `glassSolid` (reduce transparency, followed from the system) makes it solid. `glassParams` says how it is drawn now; `concentric` rounds a shape inside another round the same center; `scrollEdge` fades content going under a bar of the app's own; `glassKnob` the knob of a slider or switch that swells into clear glass while dragged. Tool bars group their buttons in capsules of glass between `toolSeparator`s; menus grow out of where they hang from.

| Glass |
|---|
| ![The glass effect: lens, light, clear or tinted: Glass](../controls/liquidglass-glass.png) |

```nim
let area = place(0, dp(150))
for i in 0 ..< area.w div dp(16) + 1:
  fill(rect(area.x + i * dp(16), area.y, dp(8), area.h), if i mod 2 == 0:
    color(230, 120, 60)
  else:
    color(60, 150, 220))
let clearPane = rect(area.x + dp(14), area.y + dp(14), dp(160), dp(54))
glassSurface(clearPane, float(clearPane.h) / 2, clear = true)
text(clearPane.x + dp(20), clearPane.y + (clearPane.h - FontH) div 2, "Clear",
     ui.theme.text, style(bold = true))
let tinted = rect(area.x + dp(190), area.y + dp(14), dp(160), dp(54))
glassSurface(tinted, float(tinted.h) / 2)
text(tinted.x + dp(20), tinted.y + (tinted.h - FontH) div 2, "Regular",
     ui.theme.text, style(bold = true))
let card = rect(area.x + dp(14), area.y + dp(84), dp(336), dp(56))
glassSurface(card, float(dp(20)))
let inner = rect(card.x + dp(8), card.y + dp(8), dp(120), card.h - dp(16))
roundRect(inner, concentric(float(dp(20)), dp(8)), withAlpha(accentColor(), 120))
```

**API**

```nim
proc glassParams*(): tuple[blur, alpha, lens: int]
```

How the glass effect's glass is drawn now, by `glassTint`: how far what is under it is
blurred, how much of its own color is over it (of 255) and how far in its edge bends what
is under it (`backdropBlur`'s `lens`). Clear: a light blur, little color, a deep lens;
tinted: frosted, more color, a shallow lens.

```nim
proc concentric*(outer: float; inset: int; least = 0.0): float
```

The corner radius of a shape `inset` pixels inside one rounded `outer`, so their curves keep
one center -- a card in a sheet, a button in a bar --, never less than `least`: the glass
effect rounds things inside each other so.

```nim
proc scrollEdge*(r: Rect; top: bool)
```

The glass effect's soft edge in `r`, where content scrolls under a bar of glass: the
window's color over it, strongest at the bar (`top`: the bar above `r`, else below it) and
fading out across `r` -- words going under the bar fade before they meet it. A bar of the
app's own over scrolling content draws it beside itself.

```nim
proc glassKnob*(k: Rect; down: bool; enabled = true; tint = Color())
```

The round knob of a slider or a switch in the Glass look: white; with the glass effect,
held, it swells into a lens of clear glass over the track, what is under it showing bent
through it -- as the glass effect's knobs do while they are dragged. `tint` (0.99.51): the
knob in that color, its glass tinted with it.

```nim
proc backdropBlur*(r: Rect; radius = 16; tint = Color(); corner = 0.0; lens = 0; squircle = false;
                   dispersion = 0.0)
```

Frosted glass: what is drawn under `r` so far, blurred -- each color spread about `radius`
logical pixels round it -- with `tint` over it (its alpha: how much of it; none when 0), in
`r` with its corners rounded `corner` pixels (the edge smooth). What is drawn after it is
drawn over it as it is. The same on the CPU and the GPU; while it is on the screen, a
change under it or near it draws it again (what is under it read back, made smaller,
blurred and put back: a little work, more the bigger it is). `lens`: its edge, that many
logical pixels in, bends what is under it as a lens's thick rim does -- what lies just
outside drawn in, squeezed, along its edge (the glass effect's). `squircle`: its corners
a squircle's continuous curve (`glassMaterial`'s), not a circle's arc. `dispersion` (0.99.37,
0 .. 1): the lens's rim bends red less than green and green less than blue, as glass does --
colours fringed along the edge, more the nearer it. Where it would cost
much (`blurCostly`), or `cheapGlass`: its cheaper form, the tint alone, solid (0.99.3) --
(0.99.45) a dimming (a dark tint, under half there) keeps its alpha: the page dimmed behind
a lifted item, not black.

Its cost (0.99.9, as Dial found it): nothing while what is under it stays; each frame
something under it or within `radius` of it moves -- an animation under a sheet of glass,
a clock's hand beneath a frosted face -- the GPU copies what is under it, makes it smaller
and blurs it (a few hundred microseconds on a phone for a card; a whole screen's several
milliseconds), the CPU more. What moves goes over the glass, not under it; or the glass is
a color's alpha (`roundRect` with a see-through color) while it moves.

## The glass material: glassMaterial

A pane of the glass material: a dark frosted card that is mostly itself -- one flat body, a band of light along it from its lower left to its upper right, the accent glowing up from under its foot, a fine grain that stays put, a hairline rim lit at its upper left and lower right, the corners a squircle's. `show` says how much of what is behind it shows through: `gsClear` (a quarter to a third, hardly blurred), `gsFrosted` (about half, blurred), `gsSolid` (none; also with `glassSolid`, and where nothing can be blurred), `gsTint` (as clear, over a picture the app blurred itself: nothing blurred again, 0.99.10). A picture in its shape: `let (c, sq) = glassCorner(r)`, then `drawBitmap(r, b, c, sq)` or `beginMask(r, c, sq)`. On a light page it is milky, so dark words read on it over a dark picture too, with a soft shadow under it. Its numbers are `glassRecipeDark` and `glassRecipeLight` (`GlassRecipe`: body, band, glow, grain, rim, radius, how much shows, blur, shadow), `glassRecipe()` the one in use; the Glass look's cards, groups, sheets, menus and bars are made of it with the glass effect. What goes on it -- words, pictures, controls -- is drawn after it, solid.

| Glass, dark | Glass |
|---|---|
| ![The glass material: glassMaterial: Glass, dark](../controls/glassmaterial-glass-dark.png) | ![The glass material: glassMaterial: Glass](../controls/glassmaterial-glass.png) |

```nim
let area = place(0, dp(190))
fill(area, if lumaOfColor(ui.theme.window) < 128:
  color(26, 26, 26)
else:
  color(214, 216, 220))
let ink = if lumaOfColor(ui.theme.window) < 128:
  color(255, 255, 255)
else:
  color(40, 42, 46)
ring(float(area.x + dp(60)), float(area.y + dp(150)), float(dp(70)),
     float(dp(4)), ink)
thickLine(float(area.x + dp(250)), float(area.y + dp(10)),
          float(area.x + dp(350)), float(area.y + dp(170)), float(dp(4)), ink)
let card = rect(area.x + dp(40), area.y + dp(14), dp(300), dp(160))
glassMaterial(card, float(dp(30)), accent = color(46, 209, 106))
text(card.x + dp(24), card.y + dp(18), "21.8", ui.theme.text,
     style(light = true, size = 3.0))
text(card.x + dp(24), card.y + dp(96), "AVG. SPEED:", materialMuted(),
     style(mono = true, bold = true))
text(card.x + dp(150), card.y + dp(96), "30 KM/H", ui.theme.text,
     style(mono = true, bold = true))
for i in 0 ..< 22:
  let h = dp(6) + int(float(dp(26)) * abs(sin(float(i) * 0.5)))
  fill(rect(card.x + dp(24) + i * dp(11), card.y + dp(146) - h, dp(6), h),
       color(46, 209, 106))
```

**API**

```nim
proc glassMaterial*(r: Rect; radius = -1.0; accent = Color(); show = gsFrosted; lift = -1;
                    shows = -1.0)
```

A pane of the glass material in `r`: a card, a panel, a sheet, a bar, a control's face --
a dark frosted card that is mostly itself (`glassRecipe`: one flat body, a band of light
from its lower left to its upper right, `accent` glowing up from under its foot -- none
when it has no alpha --, a fine grain that stays put, a hairline rim). `show`: how much of
what is behind shows through it -- clear, frosted (blurred) or solid; solid with
`glassSolid` too, and where the kit can blur nothing (it draws the tinted body then).
`radius` below 0: the recipe's corners (a squircle's). `lift`: a soft shadow under it, the
recipe's on a light page and none on a dark one when below 0. What goes on it -- words,
icons, pictures, controls -- is drawn after it, solid; its controls take its accent in a
`glassAccent` block.

Over one flat color -- a plain page -- nothing is blurred: the pane is made once and only
drawn. In a window clear where the app draws nothing (`setTransparentWindow`, a floating
window) with nothing of the app's own under the pane, `gsClear` and `gsFrosted` are its body
that see-through (`clearShows`, `frostedShows`) over the other apps: they show through it
tinted, not blurred -- the kit can't read their pixels; `gsSolid` is the body whole (0.87).
`gsTint` (0.99.10): what the app drew under it -- a wallpaper it blurred itself -- seen
through it as it is, as clear; nothing blurred again. `shows` (0.99.15, 0 .. 1): how much of
what is behind shows through this pane, in place of the recipe's (`clearShows`,
`frostedShows`) -- Clear and Clearer as two strengths of one `gsTint` pane; below 0 the
recipe's.

```nim
proc glassRecipe*(): GlassRecipe
```

The glass material's numbers now: the dark ones on a dark page, else the light -- their body
the scheme's (`glassFromScheme`; Glass Light's and Glass Dark's as the material was made).

```nim
proc materialRadius*(): float
```

The glass material's corners now, logical pixels (`GlassRecipe.radius`).

```nim
proc materialBehind*(mark: int; r: Rect; radius = -1.0; accent = Color(); show = gsFrosted;
                     lift = -1)
```

A pane of the glass material (`glassMaterial`) in `r`, under what was drawn since `mark`
(`cmdMark`, or a slot from `reserveFill`): for a panel whose size is known only once what
is in it is drawn -- a card, a menu.

## materialCard, materialLabel, materialValue, onMaterial

A card of the glass material in the page's layout, as tall as what is in it (`materialCard(accent): ...`; `beginMaterialCard` takes its width, least height, corners, padding and how much shows through). Its controls are drawn on it (`onMaterial(accent): ...` for a pane of your own): in the Glass look their tracks and faces see-through, a hairline round them, and what is chosen or on in the card's accent -- the chosen segment, a switch that is on, a slider's filled part, the default button. `materialValue` writes a value in large numerals (`style(light = true)`) with its unit smaller and muted; `materialLabel` a label in small capitals of the monospaced font, muted, its value after it or at the line's far end (`apart`); `materialMuted` is that gray.

| Glass, dark | Glass |
|---|---|
| ![materialCard, materialLabel, materialValue, onMaterial: Glass, dark](../controls/materialcard-glass-dark.png) | ![materialCard, materialLabel, materialValue, onMaterial: Glass](../controls/materialcard-glass.png) |

```nim
var cardSeg = 1
var cardAlerts = true
var cardLevel = 60

materialCard(color(10, 132, 255)):
  row:
    materialValue("1.9", "L today")
    spring()
    segmented(["Day", "Week"], cardSeg)
  materialLabel("Goal", "2.5L", apart = true)
  row:
    toggle("Alerts", cardAlerts)
    slider(cardLevel, 0, 100, w = dp(120))
  row:
    discard button("Save", isDefault = true)
    discard button("Later")
```

**API**

```nim
template materialCard*(accent: Color; body: untyped)
```

A card of the glass material in the page's layout, as tall as what is in it: `body` laid
out in it, its controls drawn on it (`onMaterial`), what is chosen and its glow in `accent`.
(`beginMaterialCard` takes its width, height, corners and how much shows through it.)

```nim
proc beginMaterialCard*(accent = Color(); show = gsFrosted; w = 0; h = 0; radius = -1.0;
                        pad = -1)
```

A card of the glass material in the page's layout (see `materialCard`): `w` wide (0: the
column's width), at least `h` high (0: as tall as what is in it), `pad` round what is in
it (-1: as far in as the material's corners need).

```nim
proc endMaterialCard*()
```

Ends a `beginMaterialCard`: the material drawn under what was put in it.

```nim
template onMaterial*(accent: Color; body: untyped)
```

The controls in `body` drawn on a pane of the glass material (`glassMaterial`): in the
Glass look their tracks and faces see-through -- a little lighter than it on a dark page,
a little darker on a light one, a hairline round them, no shadow --, and what is chosen
or on in `accent` (none: the scheme's highlight) -- the chosen segment, a switch that is
on, a slider's filled part, the default button, the chosen row. (`accent` is any color:
`onMaterial(player.tint)`, 0.87.)

```nim
proc onMaterialNow*(): bool {.inline.}
```

The controls drawn on a pane of the glass material now (`onMaterial`), in the Glass look.

```nim
proc materialValue*(value: string; unit = ""; size = 3.2; ink = Color())
```

A value on a pane of the glass material: large light numerals -- "21.8" -- in the text's
color (or `ink`), and `unit` after them, smaller and muted, on the same line -- "km/h".
`size`: the numerals' size, times the UI's text.

```nim
proc materialLabel*(label: string; value = ""; ink = Color(); apart = false)
```

A line on a pane of the glass material: `label` in small capitals of the monospaced font,
muted (`materialMuted`) -- "AVG. SPEED:" --, `value` after it in the same letters in the
text's color, or `ink` (the card's accent) -- "30 KM/H"; `apart`: the value at the line's
far end ("GOAL ... 2.5L"). An empty `label`: the value alone.

```nim
proc materialMuted*(): Color
```

The muted gray of words on the glass material: its labels, a value's unit.

## The Harmony look: flat, quick, in the scheme's colors

`setLook(lookHarmony)` (or `uiLook = lookHarmony` before the app starts): each face one plain color -- no outline, light, shine or shadow, nothing blurred. Buttons are gray pills, their labels in the highlight (the default one the highlight, its label white); cards of rows are white on a light gray window; a switch, a check box, a radio button are the highlight when on, a ring when off; a chosen row a pale wash of the highlight; a page's bar its window's color, Back an arrow, the title after it. The newer looks' shapes and sizes, so an app changes look without anything moving -- and the quickest of the rounded looks to draw (docs/benchmarks.md). Its schemes are `HarmonyLight` and `HarmonyDark`; in any other scheme it takes that scheme's colors. A control of one's own: `flatLook()` says the look is on, `flatVeil()` is a button's or a field's face (the text's color, a little of it, over what is under it), `flatCard()` a card's, `flatInk()` a label in the highlight (lighter on a dark window). The tab bar's and the side rail's chosen place is a soft pill of the highlight, its icon and name in `flatChosen()` -- the highlight made dark enough to read on the bar, 4.5 to 1 at least by `contrastOf(a, b)` -- and its name bold.

| Harmony | Harmony, dark |
|---|---|
| ![The Harmony look: flat, quick, in the scheme's colors: Harmony](../controls/harmony-harmony.png) | ![The Harmony look: flat, quick, in the scheme's colors: Harmony, dark](../controls/harmony-harmony-dark.png) |

```nim
var hWifi = true
var hSync = false
var hSeg = 0
var hFind = ""

discard searchBar(hFind, "Search", cancel = "")
segmented(["Recent", "Browse", "Me"], hSeg)
tableGroup "Downloads and updates":
  discard tableRow("Auto-update apps", "Wi-Fi only", taChevron)
  discard tableSwitch("Sync apps", hSync,
                      subtitle = "Apps you install elsewhere, here too")
  discard tableSwitch("Wi-Fi", hWifi)
row:
  discard button("Open", isDefault = true)
  discard button("Install")
```

**API**

```nim
proc flatLook*(): bool {.inline.}
```

The controls drawn in the Harmony look now (`uiLook`; not with a high-contrast scheme): the
newer looks' shapes (`glassLook`), each face one plain color -- no outline, light, shine or
shadow, nothing blurred. (0.99.44) The Web look is flat too (`webLook`), its lines its styles'.

```nim
proc flatVeil*(pressed = false; hot = false): Color
```

Harmony: the face of a button, a field, a track -- the text's color, a little of it, over
what it is on: a gray on a light window or card, a lighter gray on a dark one; more of it
under the pointer and pressed.

```nim
proc flatCard*(nested = false): Color
```

Harmony: a card's color -- a group's, a tab's page: the scheme's field (white) on the
window; on another card (`nested`) a shade of it toward the text, so it stands out of the
one it is on; on a window as light as the field, a shade of the window.

```nim
proc flatInk*(): Color
```

Harmony: the color of a label in the highlight -- a button's, a chosen place's: the
highlight, a little lighter on a dark window so it reads there.

```nim
proc flatChosen*(): Color
```

Harmony: the color of the place chosen in a tab bar or a rail -- the accent, darker on a
light window (lighter on a dark one) until it reads clearly there (4.5:1), so where you
are shows at a glance whatever the scheme (0.92).

```nim
proc contrastOf*(a, b: Color): float
```

How well `a` reads on `b`: WCAG's contrast ratio, 1 (none) .. 21 (black on white); 4.5 is
enough for text, 3 for large text and icons.

## Fading edges: what scrolls out of sight

In the Glass, Gloss and Harmony looks what scrolls out of sight at a page's or a list's top and foot fades into what is under it, as HarmonyOS's lists do, instead of being cut off in a line (0.92); at the very top only the foot fades. `fadeScrolling` (true as it comes; the user's "Fading edges" in the Appearance settings, kept with the look) turns it off. A scrolling control of one's own asks `fadingEdges()` and draws `scrollFade(r, scrolled, most, under)` over its edges, `under` the flat color its content is on.

| Harmony | Glass |
|---|---|
| ![Fading edges: what scrolls out of sight: Harmony](../controls/fadingedges-harmony.png) | ![Fading edges: what scrolls out of sight: Glass](../controls/fadingedges-glass.png) |

| Gloss, dark |
|---|
| ![Fading edges: what scrolls out of sight: Gloss, dark](../controls/fadingedges-gloss-dark.png) |

```nim
let pid = peekId(fnv("panel" & "fadecities"))
if state(pid).aux != 0:
  state(pid).scrollY = dp(56)
beginPanel(-1, "fadecities", plain = true)
tableGroup "Cities":
  for c in ["Muscat", "Sohar", "Nizwa", "Salalah", "Sur", "Ibri", "Rustaq",
            "Bahla", "Khasab"]:
    discard tableRow(c, "", taChevron)
endPanel()
```

**API**

```nim
proc fadingEdges*(): bool {.inline.}
```

A scrolling view's edges fade now (`fadeScrolling`, in one of the newer looks).

```nim
proc scrollFade*(r: Rect; y, maxY: int; under: Color; top = true; bottom = true; depth = -1)
```

The edges of a scrolling view `r` faded: its top, once its content has gone up under it
(`y` > 0), and its foot while more of it is below (`y` < `maxY`), `under` -- the color the
view is on -- coming over its content there, a little at first and then all of it, `depth`
pixels deep (-1: 32 dp, or a fifth of the view when that is less). `panel`s and the page do
it in the newer looks (`fadingEdges`); a scroller of your own may.

## Forms and fields

`form` lines up labels and their controls in two columns (0: the labels as wide as the longest). On a phone the label goes above its control.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Forms and fields, normal](../controls/form-normal.png) | ![Forms and fields, touch screen](../controls/form-touch-screen.png) | ![Forms and fields, dark scheme](../controls/form-dark-scheme.png) |

```nim
var customer = "Al Noor Trading"
var invoiceAmount = 1234.5
var paid = true

form 0:
  field "&Customer:":
    edit customer
  field "&Amount:":
    numberEdit invoiceAmount
  field "":
    checkbox("&Paid", paid)
```

**API**

```nim
template form*(labelWidth: int; body: untyped)
```

`field` rows with a label column `labelWidth` design pixels wide, or,
with 0, as wide as the widest caption.

```nim
template field*(caption: string; body: untyped)
```

A form row: `caption` in a label column, then the control(s). In a
narrow space (a phone) the caption goes above the control instead.

## adaptive, and the window's size

`adaptive(minW)` makes as many equal columns as fit, each at least `minW` wide, and its cards flow through them. Three columns on a desktop, one on a phone, from the same code. `isCompact`, `sizeClass` and `responsive` tell the code how much room there is.

| A desktop window | A phone |
|---|---|
| ![adaptive, and the window's size: A desktop window](../controls/adaptive-a-desktop-window.png) | ![adaptive, and the window's size: A phone](../controls/adaptive-a-phone.png) |

```nim
adaptive(140):
  card("Sales"):
    label "OMR 1,240"
  card("Stock"):
    label "312 items"
  card("Orders"):
    label "18 open"
```

**API**

```nim
template adaptive*(minW: int; body: untyped)
```

As many equal columns as fit, each at least `minW` design pixels
wide; the widgets (groups, cards) of `body` flow through them and wrap.
One column on a phone, three on a desktop -- with the same code.

```nim
proc responsive*[T](compact, medium, expanded: T): T
```

The value for the window's size class.

```nim
proc isCompact*(): bool
```

A phone in portrait, or a narrow window.

```nim
proc sizeClass*(): SizeClass
```

How much room the window has: phone, tablet, desktop.

```nim
proc columnsFor*(minW: int; maxCols = 6): int
```

How many columns at least `minW` design pixels wide fit in the space
the layout is at.

```nim
proc dp*(v: int): int
```

`v` design pixels in logical pixels: sizes follow the screen's density
and the user's UI size (`setUiScale`). 1 stays 1.

## Scrolling: scrollPanel, panel, pane

The window's page scrolls by itself. `scrollPanel(height)` scrolls a part of it, in a frame; `panel` is a framed white page down to the bottom (a page beside a tree, as in File Manager); `pane` scrolls on the dialog's face. `withId` gives the rows drawn by a loop ids of their own. Rows you draw yourself cost on every frame, each one: `visibleRows` draws only those in view and keeps the others' room, so a list of thousands costs what fits on the screen -- `scrollToRow(n, key)` brings its row `n` to the top. Scrolling areas inside one another pass a swipe on at their ends, as on Android: a list in a panel swiped down at its top moves the panel; the scroller a swipe began with keeps it (`panShare`, for a scroller of your own).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Scrolling: scrollPanel, panel, pane, normal](../controls/scroll-normal.png) | ![Scrolling: scrollPanel, panel, pane, touch screen](../controls/scroll-touch-screen.png) | ![Scrolling: scrollPanel, panel, pane, dark scheme](../controls/scroll-dark-scheme.png) |

```nim
var scrollChecks = newSeq[bool](20)

label "Twenty rows in 100 pixels:"
scrollPanel 100:
  for i in visibleRows(scrollChecks.len):
    withId(i):
      checkbox("Item " & $(i + 1), scrollChecks[i])
```

**API**

```nim
template scrollPanel*(height: int; body: untyped)
```

A framed area of `height` pixels whose content scrolls (-1: down to
the bottom).

```nim
template panel*(body: untyped)
```

A framed white area down to the bottom, its content `Pad` in from
every edge, scrolling (with a scroll bar) only when it is taller: the
page of an app beside a tree or a list, as in File Manager.

```nim
template panel*(height: int; body: untyped)
```

`panel` `height` pixels high.

```nim
template pane*(height: int; body: untyped)
```

An area `height` pixels high on the dialog's face (no frame) whose
content scrolls when it is taller: the pages of a dialog that keeps its
size (Preferences).

```nim
iterator visibleRows*(n: int; rowH = -1; key = ""; varying = false): int
```

The rows `0 ..< n` that are in view, to draw in the loop's body: in a
`panel`, `scrollPanel`, `pane` or the page, a list you draw yourself
costs what is on the screen, not its length (3,000 labels, a release
build: 1.5 ms a frame drawn all, under 0.1 ms so; `tests/test_rows.nim`
measures it). The others keep their room, so
the scroll bar and what comes after are where they would be.

Each row is what the body places in the column for its index, the same
height each (`rowH`: its cells' height, `ItemH` when -1; measured as
drawn) or, `varying`, its own -- text that wraps, a message with a
picture: each row's is kept from the last time it was drawn, `rowH`
guessed for those not drawn yet. `key` tells several lists apart.
Rows not drawn take no focus, no Tab stop; never `break` out of it (the
room of the rows after would be lost). In a `row` it draws them all.

```nim
panel:
  for i in visibleRows(lines.len, key = "log"):
    withId(i): label(lines[i])
```

```nim
proc revealInPanel*(r: Rect; glide = true)
```

Inside a `panel` (or `pane`): scrolls it so that `r` (drawn this frame)
comes to its top, or as near as it can: a message picked in a
conversation, a heading jumped to. `glide` false: at once.

```nim
template withId*(key: typed; body: untyped)
```

Give the widgets in `body` their own id scope (e.g. per list row).

```nim
proc pushId*(key: string)
```

Widgets made until `popId` get ids of their own under `key` (rows of a
list drawn with the same code; see `withId`).

```nim
proc pushId*(key: int)
```

`pushId` with a number (a row's index).

```nim
proc panShare*(id: uint32; area: Rect; vx, hiX, vy, hiY: int): tuple[dx, dy: int]
```

The part of this frame's finger movement the scroller `id` takes: its
`area`, at `vx` of 0 .. `hiX` and `vy` of 0 .. `hiY` (a `hi` of 0: it
does not scroll that way). Scrollers inside one another share a swipe
as Android's do -- the inner one is drawn, and asks, first:

- a gesture goes along the axis of its first move; a scroller that
  scrolls only the other way leaves it (a carousel, to the page);
- a scroller at its end that way leaves it (a list at its top, swiped
  down: the page around it moves);
- the first one that takes a gesture keeps it until the finger lifts,
  the way back too;
- one that reaches its end in the middle of it hands the rest, and
  the gesture from then on, to the nearest one around it that can move
  that way -- never back inward.

`scrollPan`, `scrollPanXY`, `takePan` and `takePanX` go by it; a
scroller of your own calls it with its id and moves by what it gives.

```nim
proc scrollToRow*(row: int; key = ""; glide = false)
```

(0.99.40, Kaff) In the `panel` (or `pane`) a `visibleRows` list of `key` is in: scrolled so
its row `row` comes to the top -- from the rows' heights as they were last drawn, those not
drawn yet guessed --, at once from the next frame, or gliding there (`glide`). Call it inside
that panel. Nothing before the list was drawn once.

## Tabs

Pages of a dialog. `sel` is the page shown; Ctrl+Tab and the arrows move between them. `sameHeight` keeps the pages one height, so the dialog does not jump.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Tabs, normal](../controls/tabs-normal.png) | ![Tabs, touch screen](../controls/tabs-touch-screen.png) | ![Tabs, dark scheme](../controls/tabs-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![Tabs, keyboard focus](../controls/tabs-keyboard-focus.png) |

```nim
var tabSel = 0

tabs(tabSel, ["&General", "&Look", "&Advanced"], sameHeight = true):
  label("The page of tab " & $(tabSel + 1))
```

**API**

```nim
template tabs*(sel: var int; labels: openArray[string]; body: untyped)
```

Tabs bound to `sel`; draw the page for `sel` in `body`.

```nim
template tabs*(sel: var int; labels: openArray[string]; sameHeight: bool;
               body: untyped)
```

Tabs whose page keeps the height of the tallest one shown so far
(property sheets, settings dialogs).

```nim
proc setTabLook*(look: TabLook)
```

Every `tabs` and `tabStrip` from now on in this look (a change draws
again; the same look again, nothing).

## Splitters: split, vsplit

Two panes with a bar between them to drag: side by side (`split`) or one above the other (`vsplit`). `pos` is where the bar is; keep it in your settings. `setSplitLook(slQuiet)` (0.99.38) draws every bar of the app in the window's colour, a small grip in its middle lit under the pointer (`splitLook()`); `slAuto`, the default (0.99.45), the look's -- 3.1's raised bar in Classic, in the newer looks a hairline with a grip seen at rest --; `slRaised` 3.1's in every look. `split(pos, height, minLeft, minRight)` (0.99.46) gives each side a smallest size, and then `pos` is in design pixels as they are, so a place kept in the settings stays right at every scale; `beginSplit` has every option by name. The bar is a stop of Tab between its two panes: the arrows move it, Shift by more, Home and End to its ends; a finger takes it from 14 points beside it; a screen reader finds a slider (`label` names it).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Splitters: split, vsplit, normal](../controls/split-normal.png) | ![Splitters: split, vsplit, touch screen](../controls/split-touch-screen.png) | ![Splitters: split, vsplit, dark scheme](../controls/split-dark-scheme.png) |

```nim
var split1 = 140
var splitFruits = @["Apple", "Banana", "Cherry", "Dates", "Figs", "Grapes"]
var splitFruit = 1

split(split1, 100, 90, 120):
  listbox(splitFruits, splitFruit, rows = -1)
do:
  paragraph("Drag the bar between the panes.")
```

**API**

```nim
template split*(pos: var int; height: int; left, right: untyped)
```

Two panes side by side; drag the bar between them (`pos` is its x).

```nim
split(listW, 300):
  listbox items, sel, rows = -1
do:
  editArea text, lines = -1
```

```nim
template split*(pos: var int; height, minLeft, minRight: int; left, right: untyped)
```

(0.99.46) `split` with the least each side is left: `pos` and both in design pixels, as a
row's widths are -- `split(listW, -1, 240, 400): ... do: ...`: a list never under 240, the page
beside it never under 400, on every screen.

```nim
template vsplit*(pos: var int; height, minUpper, minLower: int; upper, lower: untyped)
```

(0.99.46) `vsplit` with the least each side is left, all in design pixels.

```nim
template vsplit*(pos: var int; height: int; upper, lower: untyped)
```

Two panes above each other; drag the bar between them.

```nim
proc beginSplit*(pos: var int; height: int; vertical = false; minFirst = 0; minSecond = 0;
                 design = false; label = "")
```

Starts two panes (see `split` / `vsplit`): the first one's widgets
follow, then `splitNext`, the second's, and `endSplit`. A pane whose
content is taller than it scrolls. (0.99.46) `minFirst`, `minSecond`: the least each side is
left (30 pixels when 0); `design`: `pos` and both in design pixels -- the same share on every
screen, and what an app keeps in its settings --, else logical ones; `label`: what a screen
reader calls the bar. The bar is a stop of Tab and a slider to a screen reader: the arrows
move it (Shift: further), Home and End to its ends; a finger takes it from 14 points beside it.

```nim
proc splitBar*(): int
```

The thickness of the bar of `split` and `vsplit`.

```nim
proc setSplitLook*(look: SplitLook)
```

(0.99.38) The split bars' look from now on, the app's (`slAuto`: the look's, the default --
0.99.45; `slRaised` 3.1's in every look).

```nim
proc splitLook*(): SplitLook
```

(0.99.38) The split bars' look (`setSplitLook`).

## sidePane

Content with a details pane beside it when there is room, and under it on a phone held upright: the details pane of an explorer, the inspector of an editor.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![sidePane, normal](../controls/sidepane-normal.png) | ![sidePane, touch screen](../controls/sidepane-touch-screen.png) | ![sidePane, dark scheme](../controls/sidepane-dark-scheme.png) |

```nim
var paneW = 150
var paneH = 100
var paneFruits = @["Apple", "Banana", "Cherry", "Dates"]
var paneFruit = 0

sidePane(true, paneW, paneH):
  listbox(paneFruits, paneFruit, rows = -1)
do:
  factList({"Name": paneFruits[paneFruit], "Kind": "Fruit"})
```

**API**

```nim
template sidePane*(show: bool; paneW, paneH: var int; main, pane: untyped)
```

`main` with a `pane` beside it (`paneW` wide, in design pixels) when
there is room, else under it (`paneH` tall): the details pane of an
explorer, the inspector of an editor. Dragging the bar between them
changes `paneW` or `paneH` (keep them in the app's settings).

```nim
sidePane(showDetails, detailsW, detailsH):
  listbox items, sel, rows = -1
do:
  factList(details(items[sel]))
```

```nim
proc paneBeside*(paneW: int; minMain = 320): bool
```

A pane `paneW` logical pixels wide fits beside content that needs
`minMain` (not on phones held upright).

---

[The guide](../controls.md) · Before: [Getting started](getting-started.md) · Next: [Text](text.md)
