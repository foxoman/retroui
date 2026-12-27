# Buttons

[The guide](../controls.md) · Before: [Text](text.md) · Next: [Choices](choices.md)

## helpText, What's This?

What a control is for, a sentence or two, for the guide's context help: `helpText` after it. Shift+F1 (or `startHelpMode`, a Help menu's What's This? item) puts a question mark by the pointer: the next click on a control shows its help in a pop-up and works nothing; F1 with the focus on it shows it too. A control with only a `tooltip` shows its tooltip there. `helpMode` says whether the question mark is up.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![helpText, What's This?, normal](../controls/whatsthis-normal.png) | ![helpText, What's This?, touch screen](../controls/whatsthis-touch-screen.png) | ![helpText, What's This?, dark scheme](../controls/whatsthis-dark-scheme.png) |

```nim
var helpAsked = false

if not helpAsked:
  startHelpMode()
  helpAsked = true
row:
  if button("&Print"):
    discard
  helpText "Prints the document on the printer you chose."
  if button("Pre&view"):
    discard
  tooltip "Shows the pages as they will print"
```

**API**

```nim
proc helpText*(text: string)
```

What the widget drawn last is for, a sentence or two ("Prints the document on the printer
you chose"): shown in a pop-up by What's This? (`helpMode`) and by F1 while it has the
focus -- the guide's context help. A widget with only a tooltip shows its tooltip there.

```nim
proc startHelpMode*()
```

Turns What's This? on (a Help menu's item, a dialog's "?" button): the next click on a
control shows its `helpText` -- or its tooltip -- in a pop-up and works nothing.

```nim
proc helpMode*(): bool
```

What's This? is on: the pointer has a question mark, and the next click on a control shows
what it is for instead of working it (Shift+F1, `startHelpMode`; Esc ends it).

## ellipsize, ellipsizeMiddle, ellipsizePath

Words cut short to fit: `ellipsize` at their end, `ellipsizeMiddle` in their middle (names whose ends tell them apart), `ellipsizePath` a path as the guide has it -- its first folder and its name kept, "..." for the folders between. Show the whole as the tooltip. `elided(s, maxW)` is `ellipsize` kept for a text drawn every frame: nothing copied, nothing measured again. `wrappedLines(s, editTextWidth(w))` are the lines a multi-line text box `w` wide shows; `editHeight(s, w)` the height it needs to show them all.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![ellipsize, ellipsizeMiddle, ellipsizePath, normal](../controls/ellipsize-normal.png) | ![ellipsize, ellipsizeMiddle, ellipsizePath, touch screen](../controls/ellipsize-touch-screen.png) | ![ellipsize, ellipsizeMiddle, ellipsizePath, dark scheme](../controls/ellipsize-dark-scheme.png) |

```nim
label ellipsizePath("/home/sultan/Documents/Reports/2026/November/annual-report-final.pdf",
                    dp(300))
label ellipsizeMiddle("annual-report-final-version-three.pdf", dp(220))
label ellipsize("A long title that does not fit in the room it has", dp(220))
```

**API**

```nim
proc ellipsize*(s: string; maxW: int; st = TextStyle()): string
```

`s`, cut short with "..." to fit `maxW` pixels (between letters as the caret steps: a
letter's marks, an emoji kept with it).

```nim
proc ellipsizeMiddle*(s: string; maxW: int; st = TextStyle()): string
```

`s` cut short in its middle to fit `maxW` pixels -- its start and its end kept, "..."
between ("Annual report 2026 \u2026 final.pdf"): for names whose ends tell them apart.

```nim
proc ellipsizePath*(path: string; maxW: int; st = TextStyle()): string
```

A path cut short to fit `maxW` pixels as the guide has it: its first folder and as many of
its last parts as fit, "..." for the folders between ("/home/\u2026/2026/report.pdf",
"C:\\\u2026\\Example"); the name itself cut in its middle when even that is too long. Show
the whole path as its tooltip.

```nim
proc elided*(s: string; maxW: int; st = TextStyle()): lent string
```

(0.99.40, Kaff) `s` cut to `maxW` pixels with "..." (`ellipsize`), kept as text layouts are:
one that fits given as it is, one cut short made once while it, the width and the font stay
-- nothing copied, nothing measured again, drawn every frame.

```nim
proc elided*(s: string; st: TextStyle; maxW: int): lent string
```

(0.99.40) `elided` with the style first.

```nim
proc wrappedLines*(s: string; maxW: int; st = TextStyle(); most = 0): seq[string]
```

(0.99.40, Kaff) `s`'s lines as a multi-line text box wraps them (`edit`, `editAt(multi = true,
wrap = true)`): each of its own lines, long ones broken after a space where there is one,
else where the line is full -- at `maxW` pixels (`editTextWidth(w)` for a box `w` wide: then
the very lines the box shows), in style `st`; `most` of them at most (0: all). Their height:
`lines.len * FontH` in the UI's text; a box's: `editHeight`.

```nim
proc editTextWidth*(w: int): int
```

(0.99.40) The width a multi-line text box `w` pixels wide wraps its text at -- its scroll bar's
room, its frame and its margins off: `wrappedLines(s, editTextWidth(w))` are its lines.

```nim
proc editHeight*(s: string; w: int; wrap = true): int
```

(0.99.40, Kaff) How tall a multi-line text box `w` pixels wide is to show all of `s` with no
scrolling: its lines as it wraps them (`wrap`; else one a line of the text) and its frame. A
note's box sized to its note. Kept while the text, the width and the font stay.

## button

A push button: true in the frame it is clicked. `isDefault` gives it the 3.1 default ring, and Enter clicks it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![button, normal](../controls/button-normal.png) | ![button, touch screen](../controls/button-touch-screen.png) | ![button, dark scheme](../controls/button-dark-scheme.png) |

More states:

| Keyboard focus | Mouse over | Pressed | Disabled |
|---|---|---|---|
| ![button, keyboard focus](../controls/button-keyboard-focus.png) | ![button, mouse over](../controls/button-mouse-over.png) | ![button, pressed](../controls/button-pressed.png) | ![button, disabled](../controls/button-disabled.png) |

```nim
var okClicks = 0

row:
  if button("&OK", isDefault = true):
    inc okClicks
  button("Cancel")
```

**API**

```nim
proc button*(label: string; isDefault = false; enabled = true;
             w = 0; accent = false; style = TextStyle(); h = 0): bool {.discardable.}
```

A push button; true when clicked. `isDefault` = Enter clicks it.
`accent`: in the scheme's accent colours -- the button that matters
most, one a window. `style`: its label's (`style(bold = true, size =
1.3)`): the button grows with it; `h`: its height, else by its text.
`w`: as wide as its words (0), `w` pixels, or the rest of its line (-1, 0.99.53).

```nim
proc button*(label: string; pic: ButtonPic; look = blTextBeside; isDefault = false;
             enabled = true; w = 0; h = 0; accent = false;
             style = TextStyle()): bool {.discardable.}
```

A push button with a picture: icon only (the label its tooltip), text
only, the text below the icon, or beside it. True when clicked.
`accent` and `style` as the plain button's: the picture of the icon
font grows with the label.

```nim
proc button*(label: string; glyph: string; look = blTextBeside; isDefault = false;
             enabled = true; w = 0; h = 0; accent = false;
             style = TextStyle()): bool {.discardable.}
```

`button` with a glyph of the icon font as its picture (`pxSave`,
`nfCopy`...).

## unfoldButton

A button that shows more of a dialog -- "Options >>" folded, "Options <<" unfolded --: the choices most people never need, kept out of the way; the dialog grows by what the app draws while it is open.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![unfoldButton, normal](../controls/unfold-normal.png) | ![unfoldButton, touch screen](../controls/unfold-touch-screen.png) | ![unfoldButton, dark scheme](../controls/unfold-dark-scheme.png) |

```nim
var moreOptions = true
var matchCase = false

unfoldButton("&Options", moreOptions)
if moreOptions:
  checkbox("Match &case", matchCase)
```

**API**

```nim
proc unfoldButton*(label: string; open: var bool; enabled = true): bool {.discardable.}
```

A button that shows more of a dialog: "Options >>" while folded, "Options <<" unfolded; the
app draws the more while `open`, and the dialog grows by it -- for choices most people
never need, kept out of the way (the guide's unfold button). True when it flipped.

## glassButton

A button of glass: a capsule with its label or an icon, `prominent` tinted in the highlight for the one action that matters on the screen, `clear` for one over a picture. Pressed it swells a little, the light where the finger is. Without the glass effect it is a usual button (the accent one when prominent).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![glassButton, normal](../controls/glassbutton-normal.png) | ![glassButton, touch screen](../controls/glassbutton-touch-screen.png) | ![glassButton, dark scheme](../controls/glassbutton-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![glassButton: Gloss](../controls/glassbutton-gloss.png) | ![glassButton: Glass](../controls/glassbutton-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![glassButton: Gloss, dark](../controls/glassbutton-gloss-dark.png) | ![glassButton: Harmony](../controls/glassbutton-harmony.png) |

```nim
row:
  glassButton("Cancel")
  glassButton("Done", prominent = true)
  glassButton("", glyph = nfShare)
```

**API**

```nim
proc glassButton*(label: string; prominent = false; clear = false; glyph = ""; w = 0;
                  enabled = true): bool {.discardable.}
```

A button of glass: a capsule with its label (`glyph`: an icon before it, or alone when
`label` is ""), true when clicked. `prominent`: tinted in the highlight -- the one action
that matters on the screen (Done, Buy, Play) --; `clear`: clearer glass, for a button over a
picture or a video. Pressed it swells a little and lights where the finger is. Without the
glass effect, a usual `button` (`prominent`: the accent button).

## Buttons with a picture

A button with an icon shows it four ways: the text beside it, below it, the icon only (the text becomes its tooltip), or the text only. `glyphPic` makes a Nerd Fonts symbol the picture.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Buttons with a picture, normal](../controls/picbuttons-normal.png) | ![Buttons with a picture, touch screen](../controls/picbuttons-touch-screen.png) | ![Buttons with a picture, dark scheme](../controls/picbuttons-dark-scheme.png) |

```nim
row:
  button("Open", pxOpen, blTextBeside)
  button("Print", pxPrint, blTextBelow)
  button("Save", glyphPic(nfContentSave), blIconOnly)
  button("Text only", pxSave, blTextOnly)
```

**API**

```nim
proc glyphPic*(glyph: string; size = 1.25): ButtonPic
```

An icon-font glyph as a button's picture (`glyphPic(nfCopy)`).

## segmented

A row of joined buttons of which one is down: Day, Week, Month.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![segmented, normal](../controls/segmented-normal.png) | ![segmented, touch screen](../controls/segmented-touch-screen.png) | ![segmented, dark scheme](../controls/segmented-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![segmented, keyboard focus](../controls/segmented-keyboard-focus.png) | ![segmented, pressed](../controls/segmented-pressed.png) | ![segmented, disabled](../controls/segmented-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![segmented: Gloss](../controls/segmented-gloss.png) | ![segmented: Glass](../controls/segmented-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![segmented: Gloss, dark](../controls/segmented-gloss-dark.png) | ![segmented: Harmony](../controls/segmented-harmony.png) |

```nim
var view2 = 1

segmented(["Day", "Week", "Month"], view2)
```

**API**

```nim
proc segmented*(options: openArray[string]; sel: var int; w = 0;
                enabled = true): bool {.discardable.}
```

Buttons joined in a row, one of them pressed in: a choice of a few. `w`: its width (0:
its labels', in a `tableGroup` the row's -- 0.99.32). A click or a tap picks one; Left,
Right, Home and End move the choice; Alt + a letter picks that one.

```nim
proc segmentedWidth*(options: openArray[string]): int
```

(0.99.51) How wide `segmented` and `toggleGroup` are by themselves, with these labels in the look on now:
the room to leave for one beside a title.

## toggleGroup

`segmented`'s look with several pressed in at once (0.99.35): bold, italic, underline. A click or a tap presses one in or lets it out; with the focus the arrows move among them and Space presses.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![toggleGroup, normal](../controls/togglegroup-normal.png) | ![toggleGroup, touch screen](../controls/togglegroup-touch-screen.png) | ![toggleGroup, dark scheme](../controls/togglegroup-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![toggleGroup, keyboard focus](../controls/togglegroup-keyboard-focus.png) | ![toggleGroup, pressed](../controls/togglegroup-pressed.png) | ![toggleGroup, disabled](../controls/togglegroup-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![toggleGroup: Gloss](../controls/togglegroup-gloss.png) | ![toggleGroup: Glass](../controls/togglegroup-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![toggleGroup: Gloss, dark](../controls/togglegroup-gloss-dark.png) | ![toggleGroup: Harmony](../controls/togglegroup-harmony.png) |

```nim
var shotStyles = [true, false, true]

toggleGroup(["Bold", "Italic", "Underline"], shotStyles)
```

**API**

```nim
proc toggleGroup*(options: openArray[string]; on: var openArray[bool]; w = 0;
                  enabled = true): bool {.discardable.}
```

(0.99.35) `segmented`'s look, several pressed in at once: bold, italic, underline. `on[i]`
says whether option `i` is (as many as the options); a click or a tap presses one in or lets
it out, Alt + a letter too; with the focus the arrows move among them and Space presses.
True when one changed.

## Control styles: ControlStyle, styled

A kind of control drawn your way instead of the look's: its face (`Paint`: one color or shaded from top to foot), under the pointer, held, chosen or on (`selected`: none, the accent), its knob, its label's color and style, a line round it, its corners (999: a capsule) and a soft shadow. App-wide in `buttonStyle` (a `menuButton` and a `splitButton` too), `segmentStyle`, `switchStyle`, `sliderStyle` and `fieldStyle` (text boxes, combo boxes, search boxes, date fields: `selected` the ring while it has the keys) -- and every other kind's (`styleAll`); for the controls of a block with `styled(buttonStyle, pill): ...`. A style whose face has no color is off: the look draws. With `keepLook` (0.99.51) a slider or a switch is drawn by the look still, in the style's colors: its `face` the track, `selected` what is filled or on, `knob` the knob -- in Liquid Glass it swells into glass while it is held, as ever. `styledFace`, `styledInk`, `styledKnob` and `styledField` draw a face of your own control in a style.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![Control styles: ControlStyle, styled, normal](../controls/styled-normal.png) | ![Control styles: ControlStyle, styled, touch screen](../controls/styled-touch-screen.png) | ![Control styles: ControlStyle, styled, dark scheme](../controls/styled-dark-scheme.png) |

```nim
let pill = ControlStyle(face: paint(color(52, 54, 60), color(36, 38, 42)),
                        ink: color(240, 240, 242),
                        selected: paint(color(255, 92, 70)), radius: 999,
                        shadow: 4, border: color(90, 92, 98),
                        text: style(bold = true))
var styledOn = true
var styledPick = 0
var styledLevel = 40

styled(buttonStyle, pill):
  row:
    discard button("Play", isDefault = true)
    discard button("Queue")
styled(segmentStyle, pill):
  segmented(["Songs", "Albums", "Radio"], styledPick)
styled(switchStyle, pill):
  styled(sliderStyle, pill):
    row:
      toggle("Shuffle", styledOn)
      slider(styledLevel, 0, 100, w = dp(150))
```

**API**

```nim
proc paint*(c: Color): Paint
```

A fill of one color.

```nim
proc paint*(top, foot: Color): Paint
```

A fill shaded from `top` to `foot`.

```nim
template styled*(which: var ControlStyle; st: ControlStyle; body: untyped)
```

The controls of `body` of that kind drawn in `st`: `styled(buttonStyle, pill): button("OK")`.

```nim
proc fieldInk*(): Color
```

(0.99.47) The color of the words in a text field: the scheme's, or in `fieldStyle` its `ink`, else
the one that reads on its face -- cream fields in a dark scheme had white words on them.

```nim
proc styleOn*(s: ControlStyle): bool {.inline.}
```

The style is on: it draws its controls (its face has a color).

```nim
proc styledFace*(s: ControlStyle; r: Rect; down = false; hot = false; chosen = false)
```

A control's face drawn in style `s`: its shadow, its fill as it is now -- held, under the
pointer, chosen -- and the line round it.

```nim
proc styledInk*(s: ControlStyle; chosen = false; enabled = true): Color
```

The label's color of a control drawn in style `s`.

```nim
proc styledKnob*(s: ControlStyle; cx, cy, rad: float; down = false)
```

A switch's or a slider's round knob in style `s`: a soft shadow, its paint; (0.99.44) a ring
of the style's `border` round it when it has one (the Web look's slider: shadcn/ui's).

```nim
proc styledField*(r: Rect; enabled = true; focused = false; hot = false): bool
```

(0.99.42) A text field's face at `r` drawn in `fieldStyle`; false when that is off (the look
draws it).

```nim
proc fillPaint*(r: Rect; radius: float; p: Paint)
```

`r` filled with `p`, its corners rounded `radius`.

```nim
proc styleRadius*(s: ControlStyle; r: Rect): float
```

The corners a control drawn in `s` has at `r`.

```nim
proc styleDraws*(s: ControlStyle): bool {.inline.}
```

(0.99.51) The style draws its controls itself (`keepLook`: the look does, in its colors).

## styleAll: every control the app's way

Every kind of control drawn one way of the app's own from a few colors (0.99.43): `styleAll(accent, face, line, ink, muted, radius)` sets the styles of buttons, segments, switches, sliders and fields and those of check boxes and radio buttons (`checkStyle`), tool buttons (`toolStyle`), links (`linkStyle`), chips and tags (`chipStyle`), cards, stat tiles and table groups (`cardStyle`), tabs (`tabStyle`), a list's or a grid's chosen row and framed scroll areas (`listStyle`, `fieldStyle`), menus (`menuStyle`), progress bars and meters (`progressStyle`), message bubbles (`bubbleStyle`), sheets (`sheetStyle`), tooltips (`tipStyle`) and scroll bars (`scrollStyle`). Called at the frame's start after `schemePair`, the colors it is not given follow the scheme, light or dark; change any style after it. `styleNone` gives them all back to the look.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![styleAll: every control the app's way, normal](../controls/styleall-normal.png) | ![styleAll: every control the app's way, touch screen](../controls/styleall-touch-screen.png) | ![styleAll: every control the app's way, dark scheme](../controls/styleall-dark-scheme.png) |

```nim
var saOn = true
var saPick = 1
var saTab = 0

let night = lumaOfColor(ui.theme.window) < 128
styleAll(accent = (
  if night:
    color(182, 148, 255)
  else:
    color(102, 53, 174)
  ), face = (
  if night:
    color(27, 23, 37)
  else:
    color(255, 255, 255)
  ))
try:
  row:
    discard button("Refresh", isDefault = true)
    discard button("Export")
    discard checkbox("Breakfast", saOn)
  segmented(["Night", "Week", "Month"], saPick)
  row:
    discard chips(["Base", "Comp set", "All"], [true, false, false])
    link("Live rates")
  progress(0.62)
  discard tabStrip(["Rates", "Hotels", "Notes"], saTab, closable = false,
                   addButton = false)
finally:
  styleNone()
```

**API**

```nim
proc styleAll*(accent: Color; face = Color(); line = Color(); ink = Color(); muted = Color();
               radius = 9.0; bold = true)
```

(0.99.43) Every kind of control drawn one way of the app's own, from a few colors -- what Rate
Monitor set by hand, one style at a time: `accent` what is chosen, on or the default, `face`
the controls', fields' and cards' face (none: the scheme's field), `line` their lines (none:
a little of the words in the face), `ink` their words (none: the scheme's text), `muted`
quieter words -- a segment not chosen, a chip's (none: between the words and the face),
`radius` their corners, design pixels (999: capsules; cards and sheets rounder), `bold` a
button's, a tab's and a segment's words. It sets `buttonStyle` (the default button in the
accent), `segmentStyle`, `switchStyle`, `sliderStyle`, `fieldStyle`, `checkStyle`,
`toolStyle`, `linkStyle`, `chipStyle`, `cardStyle`, `tabStyle`, `listStyle`, `menuStyle`,
`progressStyle`, `bubbleStyle`, `sheetStyle`, `tipStyle` and `scrollStyle`; table groups follow
`cardStyle`, meters `progressStyle`. Change any after it. Called at
each frame's start, after `schemePair`, what it leaves unset follows the scheme of the
moment, light or dark; it makes nothing (no memory). `styleNone` gives them back to the look.

```nim
schemePair(light, dark, useDark = night)
styleAll(accent = color(102, 53, 174), face = if night: color(27, 23, 37) else: white, radius = 9)
```

```nim
proc styleNone*()
```

(0.99.43) Every kind of control back to the look's way (`styleAll` undone).

## control: a control of your own

For a control you draw yourself: `control(id, r, role, label)` gives what happened to it this frame -- the pointer over it, held, clicked or tapped, the keyboard's focus (Tab and Shift+Tab reach it in the order controls are drawn), Space or Enter as a click while it has it -- and a screen reader reads it as `role` named `label` (its `value`, `checked`, `chosen`) and can press it. Draw it by what it says; `focusDots` round it shows the focus. `style = s` (0.99.51), a `ControlStyle`, has its face drawn as a button's is -- at rest, under the pointer, held, `checked` or `chosen` -- and its focus: you draw what is on it. The looks' own pieces are for it too (0.99.46): `dropArrow` the arrow of what opens, `boxChevron` one at the end of a box, `dropFace` the face of what drops from it, `slideBar` a slider's bar and knob, `cardLine` whether the look puts a line round a card, `liquidSwell` how far a glass button swells while it is held.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![control: a control of your own, normal](../controls/control-normal.png) | ![control: a control of your own, touch screen](../controls/control-touch-screen.png) | ![control: a control of your own, dark scheme](../controls/control-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![control: a control of your own, keyboard focus](../controls/control-keyboard-focus.png) | ![control: a control of your own, pressed](../controls/control-pressed.png) | ![control: a control of your own, disabled](../controls/control-disabled.png) |

```nim
var dialOn = false

let r = place(dp(64), dp(64))
let hit = control(idOf("dial"), r, arToggleButton, "Power", checked = dialOn,
                  )
if hit.clicked:
  dialOn = not dialOn
disc(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w div 2), if hit.down:
  mixColor(ui.theme.face, ui.theme.text, 0.2)
else:
  ui.theme.face)
ring(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w div 2) - 1, 2, if dialOn:
  accentColor()
else:
  ui.theme.gray)
text(r.x + r.w div 2 - textWidth(nfPower) div 2, r.y + (r.h - FontH) div 2,
     nfPower, if dialOn:
  accentColor()
else:
  ui.theme.text)
if hit.focused:
  focusDots(inset(r, -2))
```

**API**

```nim
proc control*(id: Id; r: Rect; role = arButton; label = ""; value = ""; enabled = true;
              focusable = true; checked = false; chosen = false; style = ControlStyle()): Hit
```

A control you draw yourself at `r` (`idOf("dial")` its id): what happened to it this
frame -- the pointer over it, held, clicked or tapped (`Hit`), the keyboard's focus (Tab and
Shift+Tab reach it in the order the controls are drawn), Space or Enter as a click while it
has it --; a screen reader reads it as `role` named `label` (its `value`; `checked`,
`chosen`) and can press it. Draw it after, by what it says; `focusDots` round it shows the
focus. Keys of its own: `keyHit` while `hit.focused`. `style` (0.99.51): its face drawn in
that style, as a button's is in `buttonStyle` -- under the pointer, held, `checked` or
`chosen` in its `selected` --, and the focus round it; only what is on it is left to draw.

```nim
proc dropArrow*(cx, cy: int; ink = Color(); d = dDown; size = 0)
```

(0.99.46) The arrow of what opens (below; `d`: another way), its middle at `cx`, `cy`: a thin
chevron in the newer looks, 3.1's triangle in the others. `ink`: its color (else the text's).

```nim
proc boxChevron*(r: Rect; hot, down, enabled: bool; up = false; color = Color())
```

(0.99.46) The chevron at the end of a box that drops a list or steps its number, in `r`, as the
newer looks draw it: a veil under the pointer, a thin chevron (in `color`; without it the look's gray).

```nim
proc dropFace*(r: Rect)
```

(0.99.46) The face of what drops from a box -- its list, its slider -- as the look draws it: a
shadow, corners, what is under it blurred through it in the looks that do so; 3.1's square one.

```nim
proc slideBar*(r: Rect; at: float; key: Id; hot, down, enabled: bool; from0 = 0.0; knob = true)
```

(0.99.46) A slider's bar and knob across the middle of `r` in the look now, `at` (0 to 1) of the
way: what a player's position, a dropped slider, a range is drawn with (`slider`'s own is the
same). `from0`: where its filled part starts; `knob` false: the bar alone.

```nim
proc cardLine*(): bool {.inline.}
```

(0.99.46) Whether a card wants a hairline round it: not in Glass, as iOS's -- its white (or its
near-black) stands off the page by itself -- but where the scheme has the two alike.

```nim
proc liquidSwell*(r: Rect): Rect
```

(0.99.46) A Liquid Glass button's place while a finger holds it: 16 points more along its longer
side, a third at the most, and as much more, in part, the other way.

## menuButton, splitButton

A button that drops a menu (`menuButton`: the index chosen, else -1), and a button with two parts (`splitButton`): the left one does the usual thing, the arrow offers the others.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![menuButton, splitButton, normal](../controls/menubutton-normal.png) | ![menuButton, splitButton, touch screen](../controls/menubutton-touch-screen.png) | ![menuButton, splitButton, dark scheme](../controls/menubutton-dark-scheme.png) |

```nim
row:
  let pick = menuButton("&Export", ["PNG", "JPEG", "-", "PDF"])
  if pick >= 0:
    discard
  let sb = splitButton("&Save", ["Save As...", "Save a Copy..."])
  if sb.clicked:
    discard
```

**API**

```nim
proc menuButton*(label: string; items: openArray[string]; w = 0; enabled = true): int
```

A button with an arrow that drops a menu of `items`: the index
chosen, or -1. ("-" in `items` is a separator.) A click, Space,
Enter, Down, Alt+Down or F4 drop it.

```nim
proc splitButton*(label: string; items: openArray[string]; w = 0; enabled = true): tuple[clicked: bool; chose: int]
```

A button whose left part does its default (`clicked`: a click, Space,
Enter) and whose arrow part drops a menu of the other ways (`chose`:
the index, else -1; Alt+Down or F4 drop it too).

## buttonRow

The buttons at the foot of a dialog, right-aligned, the first the default: the number clicked (from 1), else 0.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![buttonRow, normal](../controls/buttonrow-normal.png) | ![buttonRow, touch screen](../controls/buttonrow-touch-screen.png) | ![buttonRow, dark scheme](../controls/buttonrow-dark-scheme.png) |

```nim
case buttonRow(["OK", "Cancel", "Help"])
of 1:
  discard
of 2:
  discard
else:
  discard
```

**API**

```nim
proc buttonRow*(labels: openArray[string]): int
```

Buttons right-aligned in a row (the first is the default); returns
which was clicked (1-based), 0 if none.

## buttonAt

A button at a place of your own: over a picture, on a bar you lay out yourself. `down` draws it held in.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![buttonAt, normal](../controls/buttonat-normal.png) | ![buttonAt, touch screen](../controls/buttonat-touch-screen.png) | ![buttonAt, dark scheme](../controls/buttonat-dark-scheme.png) |

```nim
var mapZoom = 3

let r = canvas(220, 60)
fill(r, color(0, 96, 128))
if buttonAt("zoom-in", rect(r.x + 8, r.y + 8, 30, 24), "+"):
  inc mapZoom
if buttonAt("zoom-out", rect(r.x + 42, r.y + 8, 30, 24), "-"):
  dec mapZoom
discard buttonAt("layers", rect(r.x + 76, r.y + 8, 30, 24), "", pxPictures,
                 blIconOnly, down = true)
```

**API**

```nim
proc buttonAt*(key: string; r: Rect; label: string; st = TextStyle(); enabled = true;
               down = false): bool {.discardable.}
```

A push button at `r` (for bars and overlays laid out by hand); true
when clicked. `down` draws it held in (a toggle that is on).

```nim
proc buttonAt*(key: string; r: Rect; label: string; pic: ButtonPic; look = blTextBeside;
               enabled = true; down = false): bool {.discardable.}
```

`buttonAt` with a picture, the `look` way.

```nim
proc buttonAt*(key: string; r: Rect; label: string; glyph: string; look = blTextBeside;
               enabled = true; down = false): bool {.discardable.}
```

`buttonAt` with a glyph of the icon font as its picture.

## buttonGroup

Buttons joined in one row, each its own action (0.99.44) -- a choice of one is `segmented`: the one clicked, -1 none. Each is reached by Tab; Alt and its letter press it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![buttonGroup, normal](../controls/buttongroup-normal.png) | ![buttonGroup, touch screen](../controls/buttongroup-touch-screen.png) | ![buttonGroup, dark scheme](../controls/buttongroup-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![buttonGroup, keyboard focus](../controls/buttongroup-keyboard-focus.png) | ![buttonGroup, pressed](../controls/buttongroup-pressed.png) | ![buttonGroup, disabled](../controls/buttongroup-disabled.png) |

```nim
case buttonGroup(["&Copy", "&Paste", "Cu&t"])
of 0:
  discard
else:
  discard
```

**API**

```nim
proc buttonGroup*(labels: openArray[string]; w = 0; enabled = true; key = ""): int
```

(0.99.44) Buttons joined in one row, each its own action -- Copy, Paste, Cut -- (a choice of
one is `segmented`): the one clicked, -1 none. `w` its width (0: its labels'). Each is reached
by Tab, Alt and its letter press it.

## pressable

An area pressed as a whole -- a card, a row of a picture and words -- (0.99.44): whatever its block draws, lit under the pointer, shaded held, reached by Tab, a button to screen readers. `clicked` true when it was clicked or tapped; `beginPressable` and `endPressable` are its two halves.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pressable, normal](../controls/pressable-normal.png) | ![pressable, touch screen](../controls/pressable-touch-screen.png) | ![pressable, dark scheme](../controls/pressable-dark-scheme.png) |

More states:

| Keyboard focus | Mouse over | Pressed |
|---|---|---|
| ![pressable, keyboard focus](../controls/pressable-keyboard-focus.png) | ![pressable, mouse over](../controls/pressable-mouse-over.png) | ![pressable, pressed](../controls/pressable-pressed.png) |

```nim
var pressedHotel = 0

var tapped = false
pressable("hotel", dp(52), tapped):
  label "Mercure Sohar", bold = true
  label "Sohar, 41 OMR tonight"
if tapped:
  inc pressedHotel
```

**API**

```nim
template pressable*(key: string; h: int; clicked: var bool; body: untyped)
```

(0.99.44) An area pressed as a whole -- whatever `body` draws in it --; `clicked` true when
it was clicked or tapped:

```nim
var tapped = false
pressable("hotel:" & h.id, dp(64), tapped):
  label h.name, bold = true
  label h.city
if tapped: open(h)
```

```nim
proc beginPressable*(key: string; h: int; w = 0): Rect
```

(0.99.44) Starts an area pressed as a whole -- a card, a row of a picture and words --, `h`
high (`w` 0: the row's width): its place, to draw in. `endPressable` says it was clicked.

```nim
proc endPressable*(label = ""): bool
```

(0.99.44) Ends a `beginPressable`: what it holds pressed and lit as a whole -- a shade over
it held, a lighter one under the pointer --, reached by Tab, a button to screen readers.
True when it was clicked or tapped.

## themeToggle

The light-or-dark button (0.99.44): a sun, a moon in the dark; a click opens Light, Dark and System -- `mode` 1, 2 and 0. True when it changed; the app shows it with `schemePair(light, dark, followSystem = mode == 0, useDark = mode == 2)`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![themeToggle, normal](../controls/themetoggle-normal.png) | ![themeToggle, touch screen](../controls/themetoggle-touch-screen.png) | ![themeToggle, dark scheme](../controls/themetoggle-dark-scheme.png) |

```nim
var themeMode = 0

row:
  themeToggle(themeMode)
  label :
    case themeMode
    of 1:
      "Light"
    of 2:
      "Dark"
    else:
      "As the system"
```

**API**

```nim
proc themeToggle*(mode: var int; key = ""): bool {.discardable.}
```

(0.99.44) The light-or-dark button: a sun (a moon in the dark), a click opens Light, Dark
and System -- `mode` 1, 2 and 0. True when it changed; the app shows it:
`schemePair(light, dark, followSystem = mode == 0, useDark = mode == 2)`.

---

[The guide](../controls.md) · Before: [Text](text.md) · Next: [Choices](choices.md)
