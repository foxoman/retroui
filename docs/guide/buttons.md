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

Words cut short to fit: `ellipsize` at their end, `ellipsizeMiddle` in their middle (names whose ends tell them apart), `ellipsizePath` a path as the guide has it -- its first folder and its name kept, "..." for the folders between. Show the whole as the tooltip.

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

`s`, cut short with "..." to fit `maxW` pixels.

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

| Matte | Gloss, dark |
|---|---|
| ![glassButton: Matte](../controls/glassbutton-matte.png) | ![glassButton: Gloss, dark](../controls/glassbutton-gloss-dark.png) |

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

| Matte | Gloss, dark |
|---|---|
| ![segmented: Matte](../controls/segmented-matte.png) | ![segmented: Gloss, dark](../controls/segmented-gloss-dark.png) |

```nim
var view2 = 1

segmented(["Day", "Week", "Month"], view2)
```

**API**

```nim
proc segmented*(options: openArray[string]; sel: var int; w = 0;
                enabled = true): bool {.discardable.}
```

Buttons joined in a row, one of them pressed in: a choice of a few.
A click or a tap picks one; Left, Right, Home and End move the choice;
Alt + a letter picks that one.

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

---

[The guide](../controls.md) · Before: [Text](text.md) · Next: [Choices](choices.md)
