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
proc space*(px = Gap)
```

Empty space: down in a column, right in a row.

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
proc backdropBlur*(r: Rect; radius = 16; tint = Color(); corner = 0.0; lens = 0)
```

Frosted glass: what is drawn under `r` so far, blurred -- each color spread about `radius`
logical pixels round it -- with `tint` over it (its alpha: how much of it; none when 0), in
`r` with its corners rounded `corner` pixels (the edge smooth). What is drawn after it is
drawn over it as it is. The same on the CPU and the GPU; while it is on the screen, a
change under it or near it draws it again (what is under it read back, made smaller,
blurred and put back: a little work, more the bigger it is). `lens`: its edge, that many
logical pixels in, bends what is under it as a lens's thick rim does -- what lies just
outside drawn in, squeezed, along its edge (the glass effect's).

```nim
template masked*(r: Rect; corner: float; body: untyped)
```

What `body` draws kept inside `r` with its corners rounded `corner` (`beginMask`).

```nim
proc beginMask*(r: Rect; corner: float)
```

What is drawn from here to `endMask` kept inside `r` with its corners rounded `corner`
logical pixels: clipped to `r`, and in its corners what was there before put back, the
edge smooth -- a picture in a circle (`corner` half its side), a card's content in its
rounded corners. Masks may be inside one another.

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
proc glassSurface*(r: Rect; radius: float; tint = Color(); lift = 4; clear = false)
```

A pane of the modern glass (`glassEffect`) in `r`, its corners rounded `radius`: a soft
shadow under it (`lift`), what is under it blurred and seen through it -- bent at its edge
as through a lens --, `tint` over that a little (the field's color when none), a sheen of
light down from its top and its edges lit (`glassRim`), as `glassTint` sets it from clear
to tinted. `clear`: clearer still, for glass over pictures and video (a knob held, a
player's buttons). What goes in it is drawn after it. The floating tab bar, the bars'
buttons, a toast; menus, dialogs, sheets and alerts through `frostedFace`. With
`glassSolid` (reduce transparency) nothing shows through it.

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
proc glassKnob*(k: Rect; down: bool; enabled = true)
```

The round knob of a slider or a switch in the Glass look: white; with the glass effect,
held, it swells into a lens of clear glass over the track, what is under it showing bent
through it -- as the glass effect's knobs do while they are dragged.

```nim
proc backdropBlur*(r: Rect; radius = 16; tint = Color(); corner = 0.0; lens = 0)
```

Frosted glass: what is drawn under `r` so far, blurred -- each color spread about `radius`
logical pixels round it -- with `tint` over it (its alpha: how much of it; none when 0), in
`r` with its corners rounded `corner` pixels (the edge smooth). What is drawn after it is
drawn over it as it is. The same on the CPU and the GPU; while it is on the screen, a
change under it or near it draws it again (what is under it read back, made smaller,
blurred and put back: a little work, more the bigger it is). `lens`: its edge, that many
logical pixels in, bends what is under it as a lens's thick rim does -- what lies just
outside drawn in, squeezed, along its edge (the glass effect's).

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

The window's page scrolls by itself. `scrollPanel(height)` scrolls a part of it, in a frame; `panel` is a framed white page down to the bottom (a page beside a tree, as in File Manager); `pane` scrolls on the dialog's face. `withId` gives the rows drawn by a loop ids of their own. Rows you draw yourself cost on every frame, each one: `visibleRows` draws only those in view and keeps the others' room, so a list of thousands costs what fits on the screen. Scrolling areas inside one another pass a swipe on at their ends, as on Android: a list in a panel swiped down at its top moves the panel; the scroller a swipe began with keeps it (`panShare`, for a scroller of your own).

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

`scrollPan`, `scrollPan2`, `takePan` and `takePanX` go by it; a
scroller of your own calls it with its id and moves by what it gives.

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

Two panes with a bar between them to drag: side by side (`split`) or one above the other (`vsplit`). `pos` is where the bar is; keep it in your settings.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Splitters: split, vsplit, normal](../controls/split-normal.png) | ![Splitters: split, vsplit, touch screen](../controls/split-touch-screen.png) | ![Splitters: split, vsplit, dark scheme](../controls/split-dark-scheme.png) |

```nim
var split1 = 140
var splitFruits = @["Apple", "Banana", "Cherry", "Dates", "Figs", "Grapes"]
var splitFruit = 1

split(split1, 100):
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
template vsplit*(pos: var int; height: int; upper, lower: untyped)
```

Two panes above each other; drag the bar between them.

```nim
proc splitBar*(): int
```

The thickness of the bar of `split` and `vsplit`.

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
