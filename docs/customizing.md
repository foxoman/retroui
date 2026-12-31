# A look of your own: changing controls, and making new ones

![BMI Studio in the Glass look: light and dark on a desktop, and on a phone](examples/bmi.png)

A window that does not look like every other is still best made of the
kit's controls: the keyboard, screen readers, right-to-left, the phone's
sizes and the dark schemes come with them. So there are three steps, in
this order, and most windows never need the third:

1. **[Change a control by its options](#1-change-a-control-by-its-options)**
   -- its colours, its text, its height, its look.
2. **[Put controls together](#2-put-controls-together)** -- a proc of your
   own that draws several of them is a control of your own.
3. **[Draw one yourself](#3-draw-one-yourself)** -- on a `canvas`, with
   `interact` when it is pressed.

And when a control of the kit should itself be different for everyone:
**[change the kit](#4-change-the-kit)**.

`examples/bmi.nim` (BMI Studio, `nimble bmi`) is the worked example: every
part of its window is a control of the kit with its options -- nothing in
it is drawn by hand --, and this page says which.

## 1. Change a control by its options

### Colours

Every colour a control is drawn in comes from the scheme, `ui.theme`.

| You want | Write |
|---|---|
| another scheme for the app | `app "Notes", 400, 600, theme = Mint:` -- one of the 37 in `builtinThemes` |
| a scheme of your own | a `Theme` object: copy one and change what differs (below) |
| the user to choose | `appearanceSettings()`, or a menu over `builtinThemes` |
| one part in other colours | `withTheme(t): ...` |
| the button that matters | `button("Save", accent = true)` |
| "good", "bad"... that follow the scheme | `goodColor()`, `warnColor()`, `badColor()`, `infoColor()`, and `goodBack()`... behind text |

A scheme of your own:

```nim
const Paper = Theme(
  window: color(214, 214, 214), text: color(0, 0, 0),         # the window and its text
  face: color(206, 206, 206), light: color(255, 255, 255),    # a button's face, its lit edge
  shadow: color(122, 122, 122), frame: color(0, 0, 0),        # its dark edge, its outline
  select: color(0, 0, 128), selectText: color(255, 255, 255), # the highlight
  gray: color(128, 128, 128),                                 # grayed text
  field: color(255, 255, 255), fieldText: color(0, 0, 0),     # text boxes and lists
  scroll: color(200, 200, 200), tip: color(255, 255, 225), tipText: color(0, 0, 0),
  line: color(150, 150, 150), edge: color(0, 0, 0), link: color(0, 0, 160),
  face2: color(232, 232, 232),                                # a lighter face (rows, headers)
  accent: color(22, 40, 140), accentText: color(255, 255, 255))   # the accent button

app "Ledger", 680, 610, theme = Paper:
  ...
```

`accent`, `accentText`, the state colours (`good`, `warn`, `bad`, `info`)
and their backgrounds (`goodBack`...) may be left out: the accent is then
the highlight, the states a green, an amber, a red and a blue fitted to
the window. Keep the text readable: 4.5 to 1 between `text` and `window`,
`fieldText` and `field`, `selectText` and `select` (the kit's schemes are
tested for it, `tests/test_looks.nim`).

One part of the window in other colours:

```nim
withTheme(Sunset):
  group "Offers":
    label "Drawn in Sunset"
    button("So is this")
# the window's own scheme again
```

The window behind the part stays as it was painted: a dark scheme's light
text is not read on a light window. Keep to schemes of the window's kind,
or paint the part first (a `canvas` filled with the scheme's `window`).

Do not write `color(0, 128, 0)` for "good" in a control: it is unreadable
on a dark scheme. `goodColor()` is the scheme's.

### Text

`style(...)` makes a text style: `bold`, `italic`, `serif`, `mono`, `size`
(1.0 is the UI's size).

| You want | Write |
|---|---|
| a line of text in a style | `styledText("Total", style(bold = true, size = 1.4))`, or `text(x, y, s, color, st)` on a canvas |
| a button's label | `button("Go", style = style(bold = true, size = 1.3))` |
| a text box's, a number box's text | `edit(name, style = style(size = 1.3))`, `spin(n, 0, 99, style = ...)`, `intEdit`, `numberEdit` |
| everything in a part | `withTextStyle(style(size = 1.2)): ...` |
| the whole app larger | `setTextScale(130)`, `setUiScale(125)` -- the text starts at the system's size by itself and follows it as it changes (0.95: iOS's, Android's, a Mac's, Windows', GNOME's, KDE's, Xfce's; `systemText`); `setBaseTextSize` for your app's own 100 % |
| secondary words -- a detail, a date, a hint | `text(x, y, s, secondaryText())`, `label(s, color = secondaryText())`: 4.5 to 1 on the window and the fields in every scheme (0.95; `Theme.gray` is for what can't be used now) |
| small words -- a badge, an axis | `style(size = smallText(0.75))`: never under 10 points on a desktop, 11 with a finger (0.95) |
| the look firmer, for people who need more contrast | `moreContrast = true` (the user's "More contrast" in Appearance; a Mac's and iOS's own setting gives it): secondary words at 7 to 1, stronger edges round fields and cards (0.95) |
| another font | `setUiFont(ufSerif)`, `loadUiFontFile("MyFont-Regular.ttf")`; the system's (`ufSystem`, the default since 0.92: Segoe UI, San Francisco, the Linux desktop's, Android's -- FreeSans for what it lacks, and where none can be read) or always FreeSans: `setUiFont(ufSans)` before `startApp`; `RETRO_FONT=system`, `sans`, `serif`, `mono` to try one; `systemFontRead()`, `systemFontName()` say what it found; `installedFonts()` lists the fonts the system has |
| less memory for text in many sizes (a zoom, a type tool) | `glyphCacheBudget = 4 * 1024 * 1024` (in bytes, 8 MB as it comes: past it, the glyphs no frame drew lately are let go of) |

A control grows with its text. Styles in `withTextStyle` multiply: a
`size = 1.3` button in a `size = 1.2` part is 1.56.

### Size

Widths are a control's `w`, or the row's (`row([120, -1]): ...`, -1: what
is left). Heights: `h` on `button`, `edit`, `spin`, `intEdit`,
`numberEdit`; everything at finger size with `setControlSizes(csTouch)`.
The sizes you give a control are design pixels: the kit scales them with
the screen. A `canvas` is yours, in real pixels: its own size too, so
write `canvas(dp(120), dp(40))`, and `dp(12)` for 12 design pixels in it.

```nim
spin(heightCm, 50, 250, w = dp(150), style = style(light = true, size = 2.0))   # (large light digits)
if button("&Calculate BMI", isDefault = true, accent = true,
          style = style(bold = true, size = 1.3), w = dp(190), h = dp(46)):
  calculate()
```

### Looks

| Control | Its other look |
|---|---|
| `group` | `group "Title", glCaption: ...` -- a raised panel under a title strip; `groupLook = glCaption` for every group and card |
| `radio` | `radio("Metric", unit, 0, boxed = true)` -- in a box that takes the press anywhere |
| `button` with a picture | `look = blTextBelow`, `blIconOnly`...; `setToolbarLook` for a tool bar's |
| `gauge` | bands of your own: `gauge("BMI", v, 16, 40, bands)`; `rangeBar(bands, v, 16)` the same bands as a bar. In the Glass look the dial's bands are round-ended arcs apart, the value's lit, a knob on the arc and the number inside it; the bar's cells rounded, tinted, the value's in its own colour |
| `pill` | `pill("Healthy", goodColor(), nfCheck)` -- a colour, an icon; a capsule in the Glass and Gloss looks |
| a tool bar | `toolSeparator(line = true)`, `toolSpace(20)`, `toolSpace()` (what follows: at the right end); with the glass effect the buttons between two separators are a group in one capsule of glass |
| the 3.1 title bar | `app(..., frame = wfClassic, captionIcon = true, captionAlign = caLeft, captionStyle = style(...))` |
| the title bars' buttons | `captionButtons = cbWin31` |
| your own bar as the title bar (macOS, Windows, Linux) | `app(..., frame = wfUnified)`; on some systems only: `unifiedOn = {dsMacos}`; its buttons' place: `titleButtons`; a bar you draw: `titleBarRoom(bar)` |
| every control | `uiLook = lookGlass`: the Glass look, frosted and rounded, in any scheme (`GlassLight`, `GlassDark` made for it); a control of your own asks `glassLook()` and draws with `glassFace(r, pressed, hot)` (a capsule's face), `glassWell(r)` (a field's), `glassAccent(r)` (the highlight's, a switch that is on), `fieldFace(r, back, enabled, focused)` (a field: rounded, the highlight's ring while it has the keys), `glassTrack(r)` (the track of a segmented choice), `glassCard()` (a card's color), `softShadow(r, radius)` (under what floats), `glassSurface(r, radius, tint)` (a pane of the modern glass -- `glassEffect`, `glassFx()` --: what is under it blurred, a sheen, its edge lit by `glassRim`), `glassBandFace(r)` (a bar of that glass at the window's top: the window's face, or what scrolled up under it blurred), `selectFill(r)` (a chosen row), `glassHair`, `glassRadius(r)`, `withAlpha(c, a)`, `roundFrame` and `roundRectShaded(r, radius, top, bottom)` (`retroui/gfx`: lit from above). `uiLook = lookGloss` (glossy, its bars and blue parts in the scheme's hue: `glossTone(s, v)`, `glossDetail()`; `GlossLight`, `GlossDark`) draws through the same procs; `glossLook()` tells it apart, `lookSchemes(look)` gives a look's own schemes, `titleBar(r, active)` a title bar's band, `barFace(r)` a tool bar's face, `tintedFace(r, color)` a button's face in a color of its own; Gloss's parts: `glossBarFill(r)` (a bar), `glossBarButton(r, pressed, back, done)`, `glossBlue(r)` (a chosen row), `glossButtonFace(r, pressed, primary)` (a push button: gray, the default one blue), `glossTwoTone(r, radius, top, mid, low, foot)` (a face lit as glass was then), `glossPopoverFrame(r, arrowX, arrowUp)` and `glossMenuEdge()` (a popover's dark frame, as Gloss's menus and dropped lists have), `buttonInk(pressed, enabled, primary)`, `buttonLabel`, `buttonBold`; `polygonShaded`, `discShaded` (`retroui/gfx`). `uiLook = lookHarmony` (flat: `HarmonyLight`, `HarmonyDark`) draws through the same procs too, each face one color; `flatLook()` tells it apart, `flatVeil(pressed, hot)` is the face of a button, a field or a track in it (the text's color, a little of it, over what is under it) `flatCard(nested)` a card's color and `flatInk()` a label's in the highlight |
| the glass effect (liquid) | `glassTint = 0.0` clear (the most seen through) .. `1.0` tinted (the easiest to read) -- the user's "Glass: clear to tinted" --, `glassSolid = true` solid (reduced transparency: the system's setting followed), `glassLight` where the light comes from (0 left .. 1 right; it follows the pointer, and the phone's tilt with `glassTilt`); `glassParams()` the blur, the tint's alpha and the lens they make now. For a control of your own: `glassButton(label, prominent, clear, glyph)` (a capsule of glass: regular, tinted with the accent, or clear over pictures), `glassSurface(r, radius, tint, lift, clear)` (a pane: blurred, bent at its rim, a sheen and a glint), `glassKnob(k, down, enabled)` (a knob that swells into clear glass while dragged), `scrollEdge(r, top)` (content fading as it goes under a bar of your own), `concentric(outer, inset)` (an inner shape's radius round the same center), `backdropBlur(r, radius, tint, corner, lens)` (`lens`: how far in from its edges what is under it bends) |
| the glass in the scheme's colors | as it comes (0.92): the glass's cards, bars and groups take the scheme's field, a little of its window in it (`glassRecipe()`); Glass Light and Glass Dark keep the glass as made; `glassFromScheme = false`: the recipes' own body in every scheme |
| a list's edges fading (Glass, Gloss, Harmony) | as it comes (0.92): what scrolls out of sight at a page's or a list's top and foot fades into what is under it; `fadeScrolling = false` cuts it off in a line (the user's "Fading edges"); a control of your own that scrolls: `if fadingEdges(): scrollFade(r, scrolled, most, under)` |
| Harmony's chosen place | the tab bar's and the side rail's: a soft pill of the highlight, the icon and name in `flatChosen()` -- the highlight made dark enough to read on the bar (`contrastOf(a, b)` >= 4.5) |
| the glass material | `glassMaterial(r, radius, accent, show)`: a dark frosted card that is mostly itself -- body, a band of light, the accent's glow from its foot, a grain fixed to its pixels, a hairline rim, squircle corners; `gsClear`, `gsFrosted`, `gsSolid`. Its numbers: `glassRecipeDark`, `glassRecipeLight` (`GlassRecipe`: `body`, `band`, `glow`, `glowReach`, `grainLow`/`grainHigh`, `rim` (five stops, upper left to lower right), `rimWidth`, `radius`, `squircle`, `clearShows`, `frostedShows`, `blur`, `shadow`). `materialCard(accent): ...` a card of it in the layout; `onMaterial(accent): ...` the controls on a pane of your own (see-through faces, the chosen part in the accent); `materialValue` and `materialLabel` its words. With the glass effect the Glass look's cards, groups, sheets, menus and bars are made of it. |
| a kind of control, your way | `ControlStyle` -- `face`, `hover`, `pressed`, `selected` (`Paint`: `paint(c)` or `paint(top, foot)`), `knob`, `ink`, `selectedInk`, `border`, `borderWidth`, `radius` (999: a capsule), `shadow`, `text` -- in `buttonStyle`, `segmentStyle`, `switchStyle`, `sliderStyle` for the whole app, or `styled(buttonStyle, pill): ...` for a block. The keys, the focus and screen readers stay the kit's. |
| a slider and a switch in your colors, the look's own drawing kept | `sliderStyle = ControlStyle(keepLook: true, face: paint(track), selected: paint(accent), knob: paint(c))`, `switchStyle` the same (0.99.51): its shapes, how it moves, the glass its knob swells into while it is held; what you leave unset is the look's |
| every chart, every code box | `chartPalette = @[...]`, `codeColors[cwComment] = c` (0.99.60): set once beside the theme; empty, the look's own |
| a red or a green of your own that a scheme can still say | `schemeOr(ui.theme.bad, color(200, 30, 40))`; a count's colour and its words': `badgeColor()`, `badgeInk()` (0.99.60) |
| every kind of control, your way, from a few colors | `styleAll(accent, face, line, ink, muted, radius, bold)` at each frame's start, after `schemePair` (0.99.43) -- light and dark follow the scheme; then any kind alone: `fieldStyle`, `checkStyle`, `toolStyle`, `linkStyle`, `chipStyle`, `cardStyle` (cards, stat tiles, table groups), `tabStyle`, `listStyle`, `menuStyle`, `progressStyle`, `bubbleStyle`, `sheetStyle`, `tipStyle`, `scrollStyle`; `styleNone()` the look's again |
| the phone controls | `MobileStyle` (below) |
| the focus ring | `focusRing = false`: 3.1's dotted rectangle alone |
| icons | `setIconStyle(...)`: 3.1's pixel icons or their line twins |

docs/controls.md has each control's options under its picture.

### The phone controls

The phone's controls -- `navBar`, `bottomNav`, `sideMenu`, `tableGroup` and its rows, the
settings rows in a group -- take the scheme's colors as every control does. In Gloss a scheme
of its own (Gloss Light, Gloss Dark, Gloss Onyx) keeps iOS 6's steel blue and black bars; any
other scheme colors the bars, the tab bar and the side menu, and the status bar over the app's
bars is the top bar's color, darker. For colors and sizes of the app's own, past the scheme,
there is `MobileStyle`, as `Theme` is for colors:

```nim
mobileStyle = MobileStyle(
  bar: color(150, 30, 60),            # the bars at the top (`barText`: their words)
  statusBar: color(90, 14, 34),       # under the system's status bar (left out: the bar's, darker)
  tabBar: color(40, 10, 20), tabChosen: color(255, 160, 180),   # bottomNav (`tabText`: the others)
  sideMenu: color(60, 16, 30),        # the side menu's face (`sideMenuText`: its words)
  group: color(255, 248, 240),        # a tableGroup's face (`groupLine`: between its rows)
  rowText: color(60, 20, 30), rowDetail: color(150, 30, 60),     # a row's title, its value
  groupCorner: 14,                    # a group's corners (a negative: square)
  rowHeight: 50)                      # a row's height, in design pixels
```

A color left out (alpha 0) and a size left at 0 stay the look's own. `withMobileStyle(s): ...`
draws a part of the window in one, then puts the app's back, as `withTheme` does.

The shapes, the edges, the focus and the movement of every control in Glass, Gloss and Harmony
are `MobileStyle`'s too (0.93) -- each left at 0 the look's own:

```nim
mobileStyle = MobileStyle(
  corner: 10,           # a control's corners (left at 0: a capsule; a negative: square)
  cardCorner: 24,       # a card's, a group's, a menu's (18; Harmony 16, Gloss its own)
  smoothing: 0.8,       # how far a corner's curve runs on into its sides, 0..1 (0.6; < 0: arcs)
  gap: 8,               # a field's label, box and caption apart (6)
  shadow: 60, edge: 80, # Glass: the shadow under a surface, the line along its top, 0..255
  focusRing: color(0, 90, 200), focusGap: 3, focusWidth: 2,   # the ring round what has the keys
  motion: 200)          # how long a change takes, ms (140; < 0: at once)
```

A surface in the phone looks has no line round it: a soft shadow under it and a line of light
along its top inside (a field's a shadow, cut in) -- `liftedFace(r, face, radius, sunk)` draws
one of your own, `softRoundRect(r, radius, blur, color, hollow)` a soft shadow, `focusHalo(r,
radius)` the ring outside a control with the keys, `smoothShape(r, rad)` a card's smoothed
corner. `fadeToTheme(t)` sets a scheme with its colors cross-fading over `themeFade` ms (220; 0
at once) -- as the Appearance settings and the system's light or dark do; `ui.theme = t` is at
once.

What makes a control of your own feel as the kit's do (0.94), in the newer looks -- Glass, Gloss
(0.95) and Harmony: draw its
shadows with `elevation(r, radius, elCard)` (in layers, as light falls; `elControl` for a button,
`elFloat` for what floats over the page), then its face in `pressShape(r, pressed)` -- 96% of it
while pressed --, then `pressLight(r, radius, onLight)`: a soft light where the press came. Time
its movements by what they are (`motionFor(mkState)`: a check, a switch; `mkPopover`, `mkPage`),
so `MobileStyle.motion` scales yours with the kit's. A pill inside a rounded box takes
`pillRadius()`, a number that changes as it is looked at `drawTabular`, a picture
`pictureEdge(r)`. Each does nothing in the 3.1 look, and none moves with less movement asked.

## 2. Put controls together

A proc that draws controls is a control. It takes its values as `var`
parameters, as the kit's do, and returns what happened:

```nim
proc unitField(label: string; v: var int; lo, hi: int; unit: string): bool =
  ## A number with its unit after it; true when it changed.
  let before = v
  row([70, 120, -1]):
    label label
    spin(v, lo, hi, w = dp(120), h = dp(40), style = style(bold = true, size = 1.5))
    label unit
  v != before

if unitField("Height:", heightCm, 50, 250, "cm"): dirty = true
```

A template takes a body, for a container of your own:

```nim
template panel(title: string; body: untyped) =
  group title, glCaption:
    withTextStyle(style(size = 1.1)):
      body
```

Three things to know:

- **A control is found again by its place in the code and its `var`.** In
  a loop, each turn's control needs its own variable (`items[i]`), or
  `pushId(i)` ... `popId()` round the turn.
- **`ui.lastRect`** is where the control drawn last is: to draw on it or
  beside it.
- **Layouts nest:** `row`, `col`, `group`, `card`, `adaptive`, `tabs`,
  `split`, `scrollPanel`. `isCompact()` says a phone's width: stack
  there what is side by side on a desktop (BMI Studio's `bmiFrame`).

## 3. Draw one yourself

`canvas(w, h)` gives a rectangle in the layout, `w` by `h` real pixels
(0 for `w`: all the width there is). What you draw there is yours:
`fill`, `box`, `hline`, `vline`, `roundRect`, `disc`, `ring`, `pieSlice`,
`polygon`, `thickLine`, `text`, `drawBitmap`; `raised` and `sunken` are
3.1's edges, `buttonFace` a button's. Mix your colours from the scheme's
(`mixColor(ui.theme.window, ui.theme.select, 0.3)`) and it follows a dark
one. A rounded rectangle's corners can be smooth -- a squircle's continuous
curve, with no point where the arc meets the straight side, as the glass
material's: `roundRect(r, 18, c, smooth = true)` (and `roundRectShaded`,
`roundFrame`), or `smoothCorners = true` once for every one drawn from
there, the controls of the Glass look's included.

A control you draw yourself and click (`interact(id, r)`) is named for screen
readers and for the driver with `accessNode(arButton, "Play", id = id, r = r)`
after it -- or at least a `tooltip("Play (Space)")`: its first line names it,
the whole is its help.

A control whose content runs to its edges -- rows, a page, a map -- takes the look's own frame:

```nim
let v = beginView(r, ui.theme.field)        # 3.1's sunken frame, or the newer looks' rounded one
pushClip(inset(r, 1))
...                                         # the rows, the page
popClip()
endView(v)                                  # its corners rounded over what was drawn
```

`viewBand(v, part, color)` fills a band that touches the frame, a header's or a gutter's.

When it scrolls, its bar goes within the frame: moved first, drawn over the face.

```nim
let late = glassLook()                      # (3.1's bar is on the frame's edge, drawn first)
if maxY > 0:
  scrollBarFor(id + 9, id, viewBar(r), true, y, maxY, page, step, paint = not late)
let v = beginView(r, ui.theme.field)
if maxY > 0 and late: scrollBarPaint(id + 9, viewBar(r), true, y, maxY, page)
...                                         # the rows, `barRoom()` narrower
endView(v)
```

`scrollPanel`, `panel` and the window's page do all of this for what you put in them.

A banner, say, is only drawn -- a heart of two `disc`s and a `polygon`, a
title beside it:

```nim
proc banner() =
  let r = canvas(0, dp(56))                 # 0: as wide as there is room
  fill(r, mixColor(ui.theme.window, ui.theme.light, 0.5))
  let (cx, cy, s) = (float(r.x + dp(30)), float(r.y + r.h div 2), float(dp(30)))
  disc(cx - s * 0.22, cy - s * 0.12, s * 0.27, badColor())
  disc(cx + s * 0.22, cy - s * 0.12, s * 0.27, badColor())
  polygon([(cx - s * 0.48, cy - s * 0.04), (cx + s * 0.48, cy - s * 0.04), (cx, cy + s * 0.46)], badColor())
  text(r.x + dp(60), r.y + dp(8), "Health Notes", ui.theme.text, style(bold = true, serif = true, size = 1.8))
```

A control that is pressed adds four lines -- an id, `interact`, the
keyboard, and what it tells screen readers:

```nim
proc star(on: var bool; label: string): bool {.discardable.} =
  ## A star that is on or off; true when it was pressed.
  let r = canvas(dp(28), dp(28))
  let id = idOf(on)                          # who it is: its variable
  var hit = interact(id, r)                  # hover, down, clicked, focused
  spaceKey(id, hit)                          # Space and Enter press it
  if hit.clicked:
    on = not on
    result = true
  let c = if on: warnColor() elif hit.hover: ui.theme.shadow else: ui.theme.gray
  disc(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w) / 2 - 3, c)
  if hit.focused: focusDots(inset(r, 2))     # 3.1's dotted rectangle (the ring is the kit's)
  accessNode(arCheckBox, label, id = id, r = r, states = (if on: {asChecked} else: {}))
```

What a control of your own owes its user:

| | |
|---|---|
| the mouse and the finger | `interact(id, r)`: `hover`, `down`, `clicked`, `focused` |
| dragged | `interact(id, r, drags = true)` (0.99.31): `dragging`, `x`, `y`, `startX`, `startY` while held -- the finger kept, as a slider keeps it; without it a finger that moves a few pixels pans the page under it and `dragging` goes false. One dragged one way only, a slider, a strip: `if hit.dragsAlong(id): v = ...` (0.99.52), with plain `interact(id, r)`: a finger that goes the other way first scrolls the page, a tap sets it (`dwUpDown` for one that stands). Thrown along steps and sprung to the nearest: `flung(hit, sel, pitch, 0 .. last)` (`retroui/motion`) |
| the keyboard | `interact` puts it in Tab's order; `spaceKey(id, hit)` for Space and Enter; `keyHit(KeyLeft)`... while `hit.focused` for its own keys; `mnemonicHit(label)` for Alt and its underlined letter |
| the focus | `focusDots(r)` inside it; the ring round it is drawn by the kit. `focusFrame(r)` when the ring should go round more than the rectangle given to `interact` (a list with its scroll bar) |
| a text box | `ui.editsText = true` while it has the focus: the arrows are its caret's, and bring no ring |
| screen readers, the driver, tests | `accessNode(role, name, value, states, id, r)` |
| disabled | `interact(id, r, enabled = false)`, drawn in `ui.theme.gray` |
| drawn on top | a press goes to the control drawn last where it went down (0.99.3): a control of yours that takes the press itself asks `takePressIn(r)` (`takePress()` is gone, 0.99.31: it took a press under one drawn over it; a press anywhere is `takeAnyPress()`); a control drawn as parts on its whole place (a row with a checkbox and a minus on it) asks `interact(id, r, whole = true)` for the whole, so its parts take their own (a part asked with `takePressIn` before the control it lies in is its part too); a part a container of yours draws over what the app drew in it after it -- a size grip -- is put on top again with `hitOnTop(id, r)` |
| a container of yours | `nodeBegin(nkGroup, 0, r)` ... `nodeEnd()` round it: the arrow keys move inside it before they leave it (`arrowFocus`), the inspector times it |
| every screen | `dp()` for your own sizes; sizes from `lineHeight()` and `textWidth()` so it grows with the text |
| every scheme | colours from `ui.theme` and the state colours, never fixed ones |
| right to left | nothing to turn: the whole frame is mirrored, and the pointer with it. An arrow drawn as a letter: `inWay(glyph)`; the arrow keys as the window reads: `wayKey()` in place of `ui.key`; what keeps its sides (a map, a code): `unmirrored(r)` |

`control(id, r, role, label, value)` does the first lines in one: the
pointer, a click or a tap, Tab's order, Space and Enter (while it has the
focus Enter is its own, and a default button leaves it alone), and the
screen reader's node -- the star above is

```nim
proc star(on: var bool; label: string): bool {.discardable.} =
  let r = canvas(dp(28), dp(28))
  let hit = control(idOf(on), r, arCheckBox, label, checked = on)
  if hit.clicked:
    on = not on
    result = true
  disc(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w) / 2 - 3,
       if on: warnColor() elif hit.hover: ui.theme.shadow else: ui.theme.gray)
  if hit.focused: focusDots(inset(r, 2))
```

A picture on a button laid out by hand (`buttonAt(key, r, label, pic)`) or in the layout
(`button(label, pic)`) takes the button style too: its face, and the picture in its ink -- one
color, a shade lighter under the pointer, a shade deeper held (`tinted(icon, color)` makes any
icon one color).

A face of your own can take a `ControlStyle`'s: `control(id, r, label = "Like", style = glass)`
draws it -- at rest, under the pointer, held, `checked` or `chosen` in its `selected` -- and the
focus round it, and you draw what is on it (0.99.51); by hand it is `styledFace(s, r, down, hot,
chosen)`, `styledInk(s, chosen)`, `styledKnob(s, cx, cy, radius)`. What moves
is `easedTo(target, ms, curve)` (`retroui/motion`): frames only while it
moves, at once with less movement asked. A picture turned or scaled is
`drawBitmapTurned(b, cx, cy, w, h, angle)`; kit controls drawn into a
picture of your own are `offscreen(r): ...`.

Lesson 12 of the tutorials, "Your own control", builds a round gauge this
way in three steps, a picture of each; lesson 15 tests one without a
window (`tests/harness.nim`: `click`, `key`, `px`).

What 0.99.9 adds for a control drawn by hand (from Dial, a clock app):

| | |
|---|---|
| a dial's track and value | `arc(cx, cy, r, a0, a1, width, c, round = true)` (radians, 0 at three o'clock, clockwise); `ring` and `disc` are the GPU's shader's -- one that grows each frame sends nothing to the GPU |
| a dial's ticks, a chart's points | `discs(points, r, c)`: one shape, one draw |
| a press held past it | `hit.dragging` (held, the pointer anywhere), `hit.x`, `hit.y`, `hit.startX`, `hit.startY` |
| a part that fades in or out | `faded(int(255 * t)): ...` -- seen through as one layer: a shape over another in it hides it as unfaded |
| text placed by its middle or end | `text(x, y, s, c, align = alCenter)`, `drawTabular(x, y, s, c, align = alRight)` |
| a place of its own that scrolls | `scrollArea(key, area, contentLen, v)`: the wheel, a finger's fling, the scroll line |
| a sheet of its own | `let (r, t) = sheetCard(open, h)`, then `sheetScrim(t, r)` (0.99.15: the page dimmed, a tap beside it, Esc, Back), `sheetFace(r)` and what is in it (SKILL.md's recipe) |
| room round it, in the middle | `padded(16):`, `centered:`, `column(maxW = 430):` |
| how its frames keep up | `screenRefreshHz()`, `frameVerdict()` (smooth, dropping frames, slow) |

What 0.99.10 adds (from Now Playing, a floating player):

| | |
|---|---|
| the glass material over a picture of its own | `glassMaterial(r, show = gsTint)`: nothing blurred again, never the cheap form |
| a picture in rounded or a squircle's corners | `drawBitmap(r, b, radius, squircle = true)`, `beginMask(r, corner, squircle)`; a pane's: `glassCorner(r)` |
| a frosted picture | `blurredPicture(b, radius)`: smaller, drawn stretched |
| a frame's own cost | `frameWork()` (`frameTime()` holds the wait for the screen's refresh: `screenWaitMs()`) |

What 0.99.11 adds (less memory, the GPU faster):

| | |
|---|---|
| a cache of its own let go of at rest | `onRest(proc () = myCache.clear())` -- after `restTrimMs` (3000) with nothing new shown; `last = true` after the kit's own. What the next frame needs (the frame kept, the atlases) goes only after `restDeepMs` (60000) |
| a picture the GPU holds, its CPU copy gone | `releasePixels(b)` once `gpuHolds(b)` (the kit's picture cache does it by itself) |
| shapes that change every frame | as before: `roundRect`, `roundFrame`, `softRoundRect`, `thickLine`, `arc`, `drawBitmap(r, b, radius)` are drawn by their shaders, nothing sent as they change |

`backdropBlur` costs nothing while what is under it stays; each frame something under it moves, its
blur is made again -- what moves goes over the glass, not under it.

What 0.99.14 adds (around the frame):

| | |
|---|---|
| dots that change every frame | `discs(points, r, c)` of dots apart: each the shader's, nothing sent (a `polygon` a dot makes a mask each time) |
| a shape fading | a one-color shape keeps its mask on the GPU as its alpha or color changes |
| a slow call into the system | `offFrame(proc () = ...)` (`retroui/offframe`): on the kit's thread for them, in order |
| a frame's own work in the report | `FrameProfile.workMs` beside `ms`; late by the screen's refresh: `FrameCount.late`, `lateTwice` |
| how much of the GPU's memory letters, shapes and icons may take | `gpuAtlasMost = (2048, 1024)`: the sides the GPU's two atlases may grow to; 4096 and 2048 (32 MB) when you say nothing, 8 MB so. Before `app` or while it runs. What does not fit is emptied and sent again: a longer first frame of a page you go back to. A screen that does not fit by itself (emptied in three frames running) gets a step more, until the next long rest. `gpuAtlasSides()` says how big they are now; for devices with little memory only: `if deviceMemory() in 1 .. 6 shl 30:` (`retroui/memwatch`) |
| where the memory is | `memoryFacts()` (`retroui/memwatch`): the GPU's driver, the dex, the kit's fonts and atlases |

What 0.99.15 adds (from Dial's speed logs and Now Playing):

| | |
|---|---|
| a control drawn from pictures: a skin, a game's panel, a chat's bubble, the user's own art | `ninePatch(ninePatchOf([at1x, at2x, at3x], (l, t, r, b)), r, tint = c, edge = neTile, fill = false)` (`retroui/ninepatch`): its corners kept, the rest stretched or tiled; Android's .9.png: `ninePatchOf(png)`, `ninePadding`; `examples/skinned.nim`. The kit's looks keep drawing their own parts with lines, fills and shaders |
| the page behind a sheet of its own | `if sheetScrim(t, r): open = false` -- dimmed, a tap beside it, Esc, Back; `sheetCard(..., aboveKeyboard = true)` |
| how much shows through a glass pane | `glassMaterial(r, show = gsTint, shows = 0.3)` |
| a control named for a screen reader and a script | `accessNode(arButton, label)` after its `interact` |
| its id from a kind and a label, no string made | `idOfLabel("dial:", key)`, `pushIdOf("list:", key)` |
| a page's words ready before it shows | `warmText(lines, style)`: their glyphs made, and sent to the GPU, while nothing moves |
| a font ready before the first line in it | `warmFont(style(mono = true))` (0.99.46): unpacked on a thread, read while nothing moves; else the frame that brings it waits 8 to 17 ms |
| a part of the frame timed in one line | `profiledCall("dial", drawDial)` |
| what it costs, from a phone | `speedLog()` (`retroui/speedlog`): Record, Stop, Copy, Share -- the findings in words |

What 0.99.16 adds (from Ramsa TV and Dial):

| | |
|---|---|
| a picture asked once, drawn when it comes | `pictureBitmap(src, w, h, keep = true)`; in a `memo`'s code nothing more -- `pictureAt` is drawn into its place, the memo not run again |
| why a picture never came | `pictureError(src)`, `picturesFailed()` |
| a provider's own order, the app's pass on the worker | `indexListAsync(names, groups, texts, byName = false, pass = proc (ix: var ListIndex; n, g, t: seq[string]): T)` |
| a recording that outlives the player | `recordStream(url, path, seconds, headers)` (`retroui/jobs`), `stopDownload(path)` |
| the app's own lines in the speed log, its control over any page | `speedLogNote(line)`, `speedLogGesture = true` |
| a sheet's input only in its layer | `sheetScrim` inside `pushLayer` / `popLayer` (as before; the end now holds) |
| a text drawn as it is when nothing is translated | `if translating(): text(x, y, tr(s)) else: text(x, y, s)` |
| a row's key with no string made | one kept string written each frame: `keyText.setLen(0); keyText.add "t"; keyText.addInt id` (examples/tasks' `keyed`) |
| a title cut short, kept cut | `ellipsizeKept(s, maxW)[]` (what `textEllipsized` draws) |
| your own Java's events with nothing asked of Java meanwhile | `RetroGlue.post(channel, event, data)` in Java, `onGlue(channel, proc (event, data: string) = ...)` in Nim -- asked of Java only when it posted |

What 0.99.17 adds (from Dial, Ramsa TV and Now Playing):

| | |
|---|---|
| why the pictures failed, all of them | `picturesFailedText()` -- the frame report's line "pictures that failed" |
| a picture from bytes in memory | `pictureFromBytes(data, maxW, maxH)` (`retroui/imaging`): PNG, JPEG, GIF, BMP, WebP |
| a number or a date written each frame | `s.setLen(0); s.addNumber(v); s.add " on "; s.addDate(d)` (`retroui/business`), a grid's `cell(row, col, into)` |
| a name for a screen reader made only when one reads | `accessName("Line " & $i)` -- a template now: its text made only while one is on |
| a page's glyphs all ready | `warmText(lines, style)` makes every quarter of a pixel; the report's "its first frame: glyphs not made ahead" says what was missed |
| what Android's alarms the app set | `notifyAtTagsKept()` |
| a page of an example at rest, counted | `tools/restallocs.sh NAME@CONTROL` (the page CONTROL opens) |

What 0.99.18 adds (from Dial 2.15, Ramsa TV 2.9.2, Now Playing 2.7.1 and the kit's CI):

| | |
|---|---|
| failed pictures counted by kind and server | `failKind(why, src)` -- "timed out, ktv.im"; the frame report's "pictures that failed" uses it |
| whether the screen changed its rate while you counted | `refreshChangesText()`; the speed log's top line and the frame report say it once |
| a late frame of memos, said between which | nothing to do: the stretch is "after memo KEY, before memo KEY2" |
| a web page shown by an engine of your own | `registerWebEngine("name", WebEngineProcs(...))`, `webView(url, engineName = "name")`; `webEngineNames()` |
| your app's memory in a script | `RETRO_SCRIPT="wait:3;memory:FILE;quit"` |
| no dialog open at your app's start | `RETRO_SCRIPT="wait:3;nodialog;quit"` fails, naming it, when one is (0.99.23) |
| whether the screen's rate was the system's or a guess | `refreshTold()`; set `systemRefreshHz` where your system says it (Android: the kit does) |
| a shape changing every frame sent whole to the GPU (a device that draws strips wrong) | `setGpuStrips(false)` before the app starts (0.99.24) |
| OpenGL's programs compiled at every start, none kept | `setGlPrograms(false)` (0.99.24) |
| Vulkan not telling the system what changed | `setVulkanIncremental(false)` (0.99.24; on Android it never does, 0.99.59) |
| Vulkan's window images upright, the system turning each frame | `setVulkanPreRotation(false)` (0.99.25) |
| Vulkan's images and buffers in blocks (a driver that limits its allocations) | `setVulkanBlocks(4)` before Vulkan starts (0.99.26; off by default) |
| the GPU's device made when the first frame shows, not as the app starts | `setGpuEarly(false)` (0.99.26) |
| the first frame drawn by the GPU too, not shown by the processor while the GPU starts (X11) | `setCpuFirst(false)` (0.99.27) |
| the lowest lag without tearing: a finger's frames begun late (Android), one frame queued for the screen | `setLowLatency(true)` (0.99.28) |
| a finger's frames begun just before the refresh (Android) | `setLateStart(true)` (0.99.28) |
| touches batched once a refresh, as Android hands them over, not each as it comes | `setUnbufferedTouch(false)` (0.99.28) |
| no performance hints, the app's thread at Android's priority | `setPerfHints(false)` (0.99.28) |
| a game's frames shown at once, tearing | `setTearing(true)` (0.99.28) |
| a pen's frames drawn straight on the screen's buffer (Android, OpenGL ES; 0.99.29 Vulkan too; then `frontBufferInk`) | `setFrontBufferInk(true)` (0.99.28) |
| Android 13's frame timelines not read: the late start by the next refresh, as 0.99.28 | `setFrameTimelines(false)` (0.99.29) |
| no note of a frame that keeps the app's thread three seconds (Android's fault log) | `setHangWatch(false)` (0.99.29) |
| how many times Vulkan's device was lost (a GPU reset) and made again | `vulkanDeviceLosses()` (0.99.29) |
| content a finger drags led as before 0.99.26, not by the system's times | `setTouchPrediction(false)`; `fingerAheadPx` says how far ahead (0.99.26) |
| Android: a frame for each move, not paced to the display's beat | `setFramePacing(false)` before the app starts (0.99.26) |
| an input's time to the glass, a frame's wait at the screen | `inputToGlassStats()`, `toGlassStats()` -- where the system says when frames were shown (0.99.26; Wayland 0.99.29; Direct3D 11 and 12, Metal 0.99.30) |
| which part of your app's memory grows | `memoryFacts()`' "grows" line after two minutes; `memoryPartsSample()`, `partsGrowth()` (0.99.26) |
| a cache keyed by a float | `hashF(x)` (gfx), never `hash(x)`: 32-bit systems |
| room a worker thread keeps | `onThreadDestruction(freeIt)` once a thread -- a proc of its own, not a closure written in the hot proc |
| a page's words warmed that come late | `if framesShown() >= 3 and not warmed: warmText(...)` |

What 0.99.19 adds:

| | |
|---|---|
| a web page under your glass, in your panels, moved by your animations | `webView(url, inFrame = true)` (Linux with WebKitGTK, Android 8 and later) |
| an engine of your own that draws in the frame | `WebEngineProcs(frames: ..., frame: ..., picture: ..., input: ...)` |
| a value you keep and give each frame | return it `lent` (`pixelIcon` does); draw each branch, not `label(if a: x else: y)` |
| where your example allocates at rest | `tools/restallocs.sh NAME` (a folder app by its name), then BUILDING.md's traced `malloc` |

## 4. Change the kit

When the control itself should be different for every app -- a new option,
a new look, a new control -- change the kit, in `src/retroui/`:

| Where | What |
|---|---|
| `core.nim` | `Theme`, the layout, `interact`, the focus, the frame |
| `gfx.nim` | drawing: shapes, text, text styles, layers and clips |
| `widgets.nim` | the basic controls: buttons, boxes, lists, menus, bars, groups, dialogs |
| `business.nim`, `records.nim`, `extras.nim`, `morecontrols.nim` | number and date boxes, grids, cards, banners, pills... |
| `charts.nim` | charts, gauges, the range bar |

How a change goes (AGENTS.md has the rules in full):

1. **An option, not a twin.** A new look is a parameter with a default
   that draws what was drawn before (`accent = false`, `boxed = false`, `h
   = 0`, `style = TextStyle()`), or an enum (`GroupLook`). Old code must
   look as it did.
2. **Colours from the scheme.** A colour a scheme may want its own of is a
   `Theme` field read through a proc that makes it up when the field is
   empty (`accentColor()`: `Theme.accent`, else `select`).
3. **Every size through the text and `dp`.** A control with a style is
   measured with that style (`labelWidth(label, st)`, `lineHeight(st)`).
4. **The keyboard and the screen reader with it.** A new control calls
   `interact` and `accessNode`; one made of several pressable parts moves
   between them with the arrows.
5. **A test without a window** in `tests/` (`tests/test_looks.nim` has one
   for each look named here), added to `retroui.nimble` and, when it needs
   nothing of Linux's, to `PORTABLE` in `.github/workflows/systems.yml`.
6. **Its picture in the guide:** an `example(...)` in `tools/shots.nim`
   naming every new exported proc; `nim c -r -d:release tools/shots.nim`
   draws docs/controls.md again. `python3 tools/controlscheck.py` says
   which exported control has none.
7. **Said where people read:** CHANGELOG.md, this page, `docs/modules.md`
   (a new module), `skills/retroui/`.

## BMI Studio, part by part

| Part of the window | Made with | Step |
|---|---|---|
| The Glass look, light or dark as the system is | `uiLook = lookGlass`, `systemColors = true`, `app(..., theme = GlassLight)`; View > Dark: `setLook(lookGlass, dark)` | 1 |
| The menus on a desktop; a phone's bar where fingers are | `menubar`; `appNavBars = true` and `navBar("BMI Studio", action = "About")` | 1 |
| "BMI Studio" large, a line under it | `largeTitle(title, subtitle)` (`retroui/modern`) | 1 |
| Three cards of the glass material, glowing from their foot in the result's colour | `beginMaterialCard(classColor(), h = ..., pad = ...)` ... `endMaterialCard()` | 1 |
| "YOUR MEASUREMENTS", "YOUR BMI" | `materialLabel(text)`; the labels in `materialMuted()` | 1 |
| Metric / Imperial | `segmented(options, units, w = layoutWidth())`: the chosen one in the card's colour | 1 |
| Height and weight in large light digits | `spin(..., w = dp(150), style = style(light = true, size = 2.0))` | 1 |
| Calculate BMI: a capsule in the result's colour, lit from its top | `styled(buttonStyle, ControlStyle(face: paint(top, foot), radius: 999, shadow: 4, text: style(...))): button(...)` | 1 |
| The dial: round-ended bands, a knob, the number inside | `gauge(title, value, lo, hi, bands)`, drawn so by the kit in the Glass look | 1 |
| The classes in a bar, the result's lit | `rangeBar(bands, value, lo)` | 1 |
| "✓ Healthy range: 18.5 – 24.9" | `pill(text, classColor(), nfCheck)` | 1 |
| Copy beside "YOUR BMI" | `button("Copy", glyphPic(nfCopy), look = blIconOnly)` | 1 |
| The sentence and the formula, wrapped | `paragraph(text, color = materialMuted())` | 1 |
| View > Colours: any of the kit's schemes | `ui.theme = builtinThemes[i].theme` | 1 |
| Two cards side by side; one column on a phone | `row([-1, -1])`, `isCompact()` | 2 |

Its colours name no colour: the result's is the scheme's blue, green, amber
or red (`goodColor()`...), so in Glass Dark, or any of the kit's schemes,
the same window takes that scheme's, with nothing changed in the app.

```sh
nimble bmi                             # or: nim c -r -d:release examples/bmi.nim
RETRO_THEME="Glass Dark" nimble bmi    # in another scheme
RETRO_SIZE=390x844 RETRO_TOUCH=1 nimble bmi   # as on a phone
RETRO_APP=bmi nimble appapk            # build/BMIStudio.apk
```
