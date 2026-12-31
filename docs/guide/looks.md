# Looks

[The guide](../controls.md) · Before: [The system's features](the-systems-features.md) · Next: [Screen readers and input methods](screen-readers-and-input-methods.md)

## Themes

Forty-three color schemes come with the kit (`builtinThemes`): Classic,
Gray, Dark, OLED Black, Ocean, Desert, Plum, Hot Dog, Paper, High Contrast,
High Contrast White, Midnight, Emerald, Rose, Slate, Mahogany, Amber and
Green Screen -- ten made for a phone's screen, from white to dark:
Notes (a notepad's cream paper and amber marker), Snow (white, a blue
highlight), Mint, Sky, Blossom, Lavender and Sunset (pale, each with a
colour of its own), and the dark Graphite, Dusk and Night Notes -- and a
light and a dark one for each of the looks: Glass, Gloss, Harmony, Web and
Lumen (shown here in their looks), and Gloss Onyx -- and three more in two or three
colours each: Cheddar (cheddar, iron-ore red and pine green), Twilight
(violet carmine and a meadow teal), Tangerine (tangerine and sailor
blue) and Sage (sage with honey oak). Gloss draws its bars, its blue parts and its
popovers in the hue of the scheme's highlight, so any scheme colors it.
Set one
with `ui.theme = Ocean` or `app`'s `theme`, or let the user pick it in
`appearanceSettings`. A `Theme` of your own is an object of colors
(`window`, `text`, `face`, `select`...); in every scheme the text reads on
the window, the fields, the buttons and the highlight (4.5 to 1 or more).

| Classic | Gray |
|---|---|
| ![Themes: Classic](../controls/themes-classic.png) | ![Themes: Gray](../controls/themes-gray.png) |

| Dark | OLED Black |
|---|---|
| ![Themes: Dark](../controls/themes-dark.png) | ![Themes: OLED Black](../controls/themes-oled-black.png) |

| Ocean | Desert |
|---|---|
| ![Themes: Ocean](../controls/themes-ocean.png) | ![Themes: Desert](../controls/themes-desert.png) |

| Plum | Hot Dog |
|---|---|
| ![Themes: Plum](../controls/themes-plum.png) | ![Themes: Hot Dog](../controls/themes-hot-dog.png) |

| Paper | High Contrast |
|---|---|
| ![Themes: Paper](../controls/themes-paper.png) | ![Themes: High Contrast](../controls/themes-high-contrast.png) |

| High Contrast White | Midnight |
|---|---|
| ![Themes: High Contrast White](../controls/themes-high-contrast-white.png) | ![Themes: Midnight](../controls/themes-midnight.png) |

| Emerald | Rose |
|---|---|
| ![Themes: Emerald](../controls/themes-emerald.png) | ![Themes: Rose](../controls/themes-rose.png) |

| Slate | Mahogany |
|---|---|
| ![Themes: Slate](../controls/themes-slate.png) | ![Themes: Mahogany](../controls/themes-mahogany.png) |

| Amber | Green Screen |
|---|---|
| ![Themes: Amber](../controls/themes-amber.png) | ![Themes: Green Screen](../controls/themes-green-screen.png) |

| Notes | Snow |
|---|---|
| ![Themes: Notes](../controls/themes-notes.png) | ![Themes: Snow](../controls/themes-snow.png) |

| Mint | Sky |
|---|---|
| ![Themes: Mint](../controls/themes-mint.png) | ![Themes: Sky](../controls/themes-sky.png) |

| Blossom | Lavender |
|---|---|
| ![Themes: Blossom](../controls/themes-blossom.png) | ![Themes: Lavender](../controls/themes-lavender.png) |

| Sunset | Graphite |
|---|---|
| ![Themes: Sunset](../controls/themes-sunset.png) | ![Themes: Graphite](../controls/themes-graphite.png) |

| Dusk | Night Notes |
|---|---|
| ![Themes: Dusk](../controls/themes-dusk.png) | ![Themes: Night Notes](../controls/themes-night-notes.png) |

| Glass Light | Glass Dark |
|---|---|
| ![Themes: Glass Light](../controls/themes-glass-light.png) | ![Themes: Glass Dark](../controls/themes-glass-dark.png) |

| Gloss Light | Gloss Dark |
|---|---|
| ![Themes: Gloss Light](../controls/themes-gloss-light.png) | ![Themes: Gloss Dark](../controls/themes-gloss-dark.png) |

| Gloss Onyx | Cheddar |
|---|---|
| ![Themes: Gloss Onyx](../controls/themes-gloss-onyx.png) | ![Themes: Cheddar](../controls/themes-cheddar.png) |

| Twilight | Tangerine |
|---|---|
| ![Themes: Twilight](../controls/themes-twilight.png) | ![Themes: Tangerine](../controls/themes-tangerine.png) |

| Sage | Harmony Light |
|---|---|
| ![Themes: Sage](../controls/themes-sage.png) | ![Themes: Harmony Light](../controls/themes-harmony-light.png) |

| Harmony Dark | Web Light |
|---|---|
| ![Themes: Harmony Dark](../controls/themes-harmony-dark.png) | ![Themes: Web Light](../controls/themes-web-light.png) |

| Web Dark | Lumen Light |
|---|---|
| ![Themes: Web Dark](../controls/themes-web-dark.png) | ![Themes: Lumen Light](../controls/themes-lumen-light.png) |

| Lumen Dark |
|---|
| ![Themes: Lumen Dark](../controls/themes-lumen-dark.png) |

## A look of your own

A control takes what makes it look different as options, so a window with
a look of its own is still made of the kit's controls -- the keyboard,
screen readers, right-to-left and the phone's sizes stay as they are:

- **the button that matters:** `button("Save", accent = true)` is drawn in
  the scheme's accent (`Theme.accent` and `accentText`; the highlight's
  where a scheme names none);
- **a text style and a height** for `button`, `edit`, `spin`, `intEdit`
  and `numberEdit`: `spin(n, 0, 99, h = dp(44), style = style(bold = true, size
  = 1.5))` -- the box grows with its text, its arrows with the box;
  `withTextStyle(style(size = 1.3)): ...` sets the text of everything
  drawn in it;
- **colours for a part:** `withTheme(t): ...` draws its controls in
  another scheme, then puts the window's back;
- **groups with a title strip:** `group "Title", glCaption: ...` (or
  `groupLook = glCaption` for every group and card);
- **options in boxes:** `radio("Metric", unit, 0, boxed = true)` -- the
  whole box takes the press;
- **the state colours** `goodColor()`, `warnColor()`, `badColor()`,
  `infoColor()` and their pale backgrounds follow the scheme (a scheme may
  name its own: `Theme.good`, `goodBack`...): `banner`, `usageBar`, the
  bands of a `gauge` and a `rangeBar` are drawn in them;
- **the 3.1 title bar:** `app(..., captionIcon = true, captionAlign =
  caLeft, captionStyle = style(bold = true, serif = true, size = 1.35))`
  puts the app's icon in it and the title large at its left.

What no option gives is drawn on a `canvas` -- and made a control with
`interact` when it is pressed ("Your own control", in the tutorials).
[docs/customizing.md](../customizing.md) goes through all of it with BMI
Studio (`examples/bmi.nim`), a window made this way: the Glass look, nothing drawn by hand.

## Dark mode

Dark, OLED Black, High Contrast, Midnight, Amber, Green Screen, Graphite,
Dusk and Night Notes are the dark schemes (`themeIsDark`); in them the pixel icons are drawn as their
line twins, in the text's color (`setIconStyle`), and `codeEdit` colors
code in brighter tones on its dark field. High Contrast and High
Contrast White are for people who need every edge clear: while the system
asks for high contrast (`systemPrefs().highContrast`) the app is in them by
itself -- white on black, or black on white in a light system -- and the
user's own colors come back when it no longer does (`followSystemContrast`,
`contrastFollowed`).
To follow the system: `if systemDarkMode(): ui.theme = Dark`. OLED Black is
true black, for phones whose pixels are off where it is black.

## Size and text size

The UI follows the screen's scale by itself -- 125 %, 150 %, 175 % as asked,
the scale of the monitor the window is on, and of the one it is moved to --
with lines on whole pixels so they stay sharp. `setUiScale(125)` makes everything larger (Ctrl + / - / 0 do it too,
and the phone title bar's menu); `setTextScale(130)` only the text, the
controls growing with it; `setBaseTextSize(14)` changes the size at 100%
(12 pixels per em on desktops and tablets, 15 on phones).
`setControlSizes(csTouch)` gives finger-sized controls on any screen.

| 100% (the normal size) | setUiScale(150) |
|---|---|
| ![Sizes: 100% (the normal size)](../controls/sizes-100-the-normal-size.png) | ![Sizes: setUiScale(150)](../controls/sizes-setuiscale150.png) |

| setTextScale(130) |
|---|
| ![Sizes: setTextScale(130)](../controls/sizes-settextscale130.png) |

## Fonts

Text is the **system's own font** unless the app chooses another (Segoe UI,
San Francisco, Cantarell, Roboto...: `systemFontName`); where it can't be read
-- a web page, these pictures -- it is **FreeSans** (in the manner of
Helvetica), built in with its bold, oblique and bold oblique, drawn smooth in
gray with the font's own line gap. FreeSans's Arabic is RetroSans's, my own,
drawn to its weight, heights and baseline: Latin and Arabic of one size and
weight in a mixed line. `setUiFont(ufSans)` chooses it,
`setUiFont(ufSerif)` **FreeSerif** (in the manner of Times),
`setUiFont(ufMono)` **FreeMono** (in the manner of Courier); code, editors
and hex are FreeMono whatever the UI's font. A letter a font has not drawn
comes from GNU FreeFont. Arabic is everywhere, joined and right to left
(FreeSans's and FreeSerif's own, by their OpenType tables).

**A font file:** `loadUiFontFile("fonts/MyFont-Regular.ttf")` (its bold
and italic beside it are found by their names), or build the app with
`-d:retroAppFont=fonts/MyFont-Regular.ttf` to carry its own font.
`builtinUiFonts` lists the built-in ones for a menu of your own.

**Sharp text:** `setSubpixelText(true)` (or "Text edges: Sharp" in
`appearanceSettings`, or `RETRO_TEXT=sharp`) draws the letters in the
screen's red, green and blue strips, three times as fine across, as
Windows' ClearType does. It is off by default.

| FreeSans (ufSans) | FreeSerif (ufSerif) |
|---|---|
| ![Fonts: FreeSans (ufSans)](../controls/fonts-freesans-ufsans.png) | ![Fonts: FreeSerif (ufSerif)](../controls/fonts-freeserif-ufserif.png) |

| FreeMono (ufMono) | Sharp text (setSubpixelText) |
|---|---|
| ![Fonts: FreeMono (ufMono)](../controls/fonts-freemono-ufmono.png) | ![Fonts: Sharp text (setSubpixelText)](../controls/fonts-sharp-text-setsubpixeltext.png) |

## The window's frame

A desktop app has the system's own frame, or the one Windows 3.1 had: the
gray sizing border, the navy title bar with the control-menu box at its
left and the minimize, maximize and close buttons at its right, and a size
grip in the bottom right corner. The app draws it itself, in the theme's colors, and
the system still does the rest: drag the title bar to move the window (Aero
Snap on Windows), the border or the grip to size it (a finger takes the grip
too), a double click to maximize it, Alt+Space for the control menu.
`resizable = false` keeps the window's size: no sizing border, no maximize
button, no grip, and the system's frame the same. The window opens where the
user left it the last time, as big, and maximized if it was
(`windowPlaceKept`; Wayland's compositors place windows themselves).

**The title bars' buttons** are Windows 95's, _ □ X: minimize, maximize
(restore) and close, the close button a little apart. The 3.1 frame, the
dialogs, the windows in an `mdiArea` and a window besides the app's with no
frame of the system's have them. `captionButtons = cbWin31` (before
`startApp`) gives every title bar 3.1's two triangles instead, with no close
button: the control-menu box closes, as in 3.1. The user picks either as
"Title bar buttons" in `appearanceSettings` or in the 3.1 frame's window
menu, kept with the look. A message box whose last button is not Cancel,
Close or OK (Yes and No) has its close button grayed. On Windows 11 the
maximize button shows Windows' snap layouts, as Windows' own does. A
phone's caption bar has no close button in either: Back closes the app.

```nim
app "Ledger", 640, 480, frame = wfClassic:   # wfAsBuilt (the default), wfSystem, wfClassic
  ...
app "Calculator", 260, 320, resizable = false:   # the window keeps its size
  ...
```

**The app's own bar as the title bar** (0.99.47): `frame = wfUnified`. The
app's first bar -- `menubar`, `toolbar`, `navBar`, `appBar` -- is in the title
bar's place, the window's buttons on it: a Mac's unified title bar, Windows'
extended one, client-side decorations on Linux. Off unless asked for;
`unifiedOn` says on which of the three. An empty part of the bar moves the
window, a double click maximizes it, a right click opens the window's menu.
A page with no bar at its top gets a plain title bar in the look. A bar the
app draws itself calls `titleBarRoom(bar)`.

```nim
app "Notes", 900, 600, frame = wfUnified:        # every desktop
  toolbar: ...
app "Notes", 900, 600, frame = wfUnified, unifiedOn = {dsMacos, dsWindows}:
  toolbar: ...                                   # Linux keeps the system's
setUnifiedTitleBar(false)                        # while it runs: the system's back
```

Or build with `-d:retroFrame=classic` (`unified`), or start with `RETRO_FRAME=classic` (`unified`).
**The user can always switch:** the 3.1 frame's control menu has
"Windows' Own Frame", Windows' system menu gets "Windows 3.1 Frame", and
`appearanceSettings` offers it as "Window"; the choice is kept for the
app. `setWindowFrame(f)` changes it while the app runs and `windowFrame()`
says which one is on; `userFrame = false` takes the choice away. Phones keep
their own.

| Windows 3.1 frame (frame = wfClassic) | In a dark scheme |
|---|---|
| ![The window's frame: Windows 3.1 frame (frame = wfClassic)](../controls/frame-windows-31-frame-frame-wfclassic.png) | ![The window's frame: In a dark scheme](../controls/frame-in-a-dark-scheme.png) |

| Windows 3.1's buttons (captionButtons = cbWin31) |
|---|
| ![The window's frame: Windows 3.1's buttons (captionButtons = cbWin31)](../controls/frame-windows-31s-buttons-captionbuttons-cbwin31.png) |

| Classic (frame = wfUnified) | Windows 11's look |
|---|---|
| ![The app's bar as the title bar: Classic (frame = wfUnified)](../controls/unifiedframe-classic-frame-wfunified.png) | ![The app's bar as the title bar: Windows 11's look](../controls/unifiedframe-windows-11s-look.png) |

| Glass, dark | Web, the buttons at the start |
|---|---|
| ![The app's bar as the title bar: Glass, dark](../controls/unifiedframe-glass-dark.png) | ![The app's bar as the title bar: Web, the buttons at the start](../controls/unifiedframe-web-the-buttons-at-the-start.png) |

## The accent button; a button's own text and height

`accent = true`: the button in the scheme's accent colours. `style` and `h`: its label's text and its height. `withTheme` draws any controls in another scheme's colours -- `accentTheme()` is the one the accent button is drawn in.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![The accent button; a button's own text and height, normal](../controls/accent-normal.png) | ![The accent button; a button's own text and height, touch screen](../controls/accent-touch-screen.png) | ![The accent button; a button's own text and height, dark scheme](../controls/accent-dark-scheme.png) |

```nim
row:
  button("&Calculate", nfCalculator, isDefault = true, accent = true,
         style = style(bold = true, size = 1.3), w = dp(170), h = dp(40))
  button("&Reset", style = style(bold = true, size = 1.3), w = dp(110),
         h = dp(40))
withTheme(accentTheme()):
  row:
    button("Drawn")
    button("in the accent's")
    button("colours")
```

**API**

```nim
proc accentColor*(): Color
```

The face of the button that matters most (`Theme.accent`, else the
highlight's).

```nim
proc accentInk*(): Color
```

... and its text (`Theme.accentText`, else the highlight's text).

```nim
proc accentTheme*(): Theme
```

The scheme with a button's face, edges and text in the accent's
colours: what `button(accent = true)` is drawn in (`withTheme`).

```nim
template withTheme*(t: Theme; body: untyped)
```

Draws `body` in the colours of `t`, then puts the window's own back:
one control, or a part of the window, in colours of its own.

## harmonyScheme, schemeEditor: a scheme from three colours

`harmonyScheme(accent, paper, ink, dark)` makes a whole scheme from the colour that matters, the window's and the text's -- the fields, faces, lines, the hover, the gray, the tips and the state colours worked out, each readable. `schemeEditor` lets a person choose them: three wells, Dark (the other made by `darkOf`), ready ones to start from (`SchemeStarts`), how well each reads, Copy as code (`schemeCode`) and a card drawn in it; `schemeOf` is the scheme, for `ui.theme` or `schemePair` (0.99.34).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![harmonyScheme, schemeEditor: a scheme from three colours, normal](../controls/schemeeditor-normal.png) | ![harmonyScheme, schemeEditor: a scheme from three colours, touch screen](../controls/schemeeditor-touch-screen.png) | ![harmonyScheme, schemeEditor: a scheme from three colours, dark scheme](../controls/schemeeditor-dark-scheme.png) |

```nim
var shotScheme = SchemeStarts[0].light

schemeEditor(shotScheme, "shot")
```

**API**

```nim
proc harmonyScheme*(accent, paper, ink: Color; dark: bool): Theme
```

(0.99.34) A whole scheme from a few colors -- the one that matters (`accent`), the window's
(`paper`) and the text's (`ink`) --, Harmony's way: the fields, faces, lines, edges, the hover,
the gray, the tooltips and the state colors (good, warn, bad, info) worked out from them, each
readable on the window (4.5 to 1 for text, by `contrastOf`). `dark`: a dark scheme's (lighter
states, black shadows). For `schemePair` (light and dark) or `ui.theme`.

```nim
schemePair(harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false),
           harmonyScheme(color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), true))

```
(0.99.38) Its colours opaque whatever alpha they came with: a scheme's window is never clear.

```nim
proc schemeEditor*(s: var SchemeColors; key: string; preview = true): bool {.discardable.}
```

(0.99.34) Makes a scheme from three colours, as people choose one: wells for the highlight,
the window and the text, a Dark check box (the other made from it, `darkOf`), ready ones to
start from (`SchemeStarts`), how well each reads (4.5 to 1 and more for text: a warning
below), Copy as code (`schemeCode`), and -- `preview` -- a card drawn in it. True when `s`
changed; `schemeOf(s)` is the scheme, for `ui.theme` or `schemePair`. (0.99.35) Save... and
Open...: the scheme kept as a theme file (JSON, `schemeJson`), or one read.

```nim
var mine = SchemeStarts[0].light
if schemeEditor(mine, "colors"): ui.theme = schemeOf(mine)
```

```nim
proc schemeOf*(s: SchemeColors): Theme
```

(0.99.34) The whole scheme `s` makes (`harmonyScheme`).

```nim
proc schemeCode*(s: SchemeColors): string
```

(0.99.34) `s` as the line of Nim that makes it: `harmonyScheme(color(0, 128, 114), ...)`.

```nim
proc darkOf*(s: SchemeColors): SchemeColors
```

(0.99.34) A dark scheme from a light one (or a light from a dark): the window and the text
changing places, deepened or lightened, the highlight lightened (or deepened) until it reads.

## The state colours

Good, warning, bad and for your information, in every scheme: the colour itself (text, a tag, a band) and a pale background that text reads on.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![The state colours, normal](../controls/statecolors-normal.png) | ![The state colours, touch screen](../controls/statecolors-touch-screen.png) | ![The state colours, dark scheme](../controls/statecolors-dark-scheme.png) |

```nim
row:
  pill("Paid", goodColor(), nfCheck)
  pill("Due soon", warnColor())
  pill("Overdue", badColor())
  pill("Draft", infoColor())
row:
  for (name, c, back) in [("goodBack", goodColor(), goodBack()),
                          ("warnBack", warnColor(), warnBack()),
                          ("badBack", badColor(), badBack()),
                          ("infoBack", infoColor(), infoBack())]:
    let r = canvas(104, 28)
    fill(r, back)
    box(r, c)
    text(r.x + 8, r.y + (r.h - lineHeight()) div 2, name, ui.theme.text)
```

**API**

```nim
proc goodColor*(): Color
```

The scheme's colour of "all is well" (`Theme.good`, else a green that
shows on its window).

```nim
proc warnColor*(): Color
```

... of "take care" (`Theme.warn`, else an amber).

```nim
proc badColor*(): Color
```

... of "something is wrong" (`Theme.bad`, else a red).

```nim
proc infoColor*(): Color
```

... of "for your information" (`Theme.info`, else a blue).

```nim
proc schemeOr*(named, own: Color): Color {.inline.}
```

(0.99.60) A colour the scheme names -- `ui.theme.bad`, `ui.theme.good`... -- where it names it, else `own`: a red, a
green of a control's own that a scheme can still say.

```nim
proc badgeColor*(): Color
```

(0.99.60) What a count and a dot for something new are drawn in: the scheme's `bad` where it names it, else red.

```nim
proc badgeInk*(on = badgeColor()): Color
```

... and the words on it: white, or nearly black where white is hard to read on it.

```nim
proc goodBack*(): Color
```

The pale green behind text that says all is well: a cell, a strip
(`Theme.goodBack`, else the window a fifth of the way to `goodColor`).

```nim
proc warnBack*(): Color
```

... behind "take care".

```nim
proc badBack*(): Color
```

... behind "something is wrong".

```nim
proc infoBack*(): Color
```

... behind "for your information".

## A group with a title strip; options in boxes; large digits

`group title, glCaption`: a raised panel under a strip in the highlight's colour (`beginGroup(title, look)` and `endGroup` are its two halves; `raisedPanel` and `captionStrip` its pieces, for a panel of your own). `radio(boxed = true)`: the option in a box that takes the press anywhere. `spin` with `h` and `style`: a tall box, large digits, arrows to match.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![A group with a title strip; options in boxes; large digits, normal](../controls/captiongroup-normal.png) | ![A group with a title strip; options in boxes; large digits, touch screen](../controls/captiongroup-touch-screen.png) | ![A group with a title strip; options in boxes; large digits, dark scheme](../controls/captiongroup-dark-scheme.png) |

```nim
var lookUnit = 0
var lookHeight = 175

group "Your Measurements", glCaption:
  row([-1, -1]):
    radio("&Metric (cm, kg)", lookUnit, 0, boxed = true)
    radio("&Imperial (in, lb)", lookUnit, 1, boxed = true)
  row([70, 120, -1]):
    label "Height:"
    spin(lookHeight, 50, 250, w = dp(120), h = dp(40),
         style = style(bold = true, size = 1.5))
    label "cm"
```

**API**

```nim
proc beginGroup*(title: string; look: GroupLook)
```

Starts a group in the `look` way (see `group`); `endGroup` ends it.

```nim
proc raisedPanel*(r: Rect; c: Color)
```

A panel standing out of the window: `c` inside a gray line, lighter
along its top and left, darker along its bottom and right.

```nim
proc captionStrip*(r: Rect; title: string)
```

A strip in the highlight colour with a bold title: the head of a
panel (`glCaption`'s). (Glass: rounded, lit from above.)

---

[The guide](../controls.md) · Before: [The system's features](the-systems-features.md) · Next: [Screen readers and input methods](screen-readers-and-input-methods.md)
