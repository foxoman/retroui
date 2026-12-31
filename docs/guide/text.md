# Text

[The guide](../controls.md) · Before: [Layout](layout.md) · Next: [Buttons](buttons.md)

Text, headings, links, icons and tips. Text is the system's own font unless
the app chooses another (see [Looks](looks.md)) -- FreeSans in these pictures;
Arabic is joined and runs right to left everywhere.

## label, paragraph, heading

Static text (a `heading` wider than its room wraps, 0.99.38). A `&` before a letter underlines it, and Alt with that letter moves the focus to the control after the label. Ending in ':', it names that control: in a row that wraps, the two go to the next line together. A paragraph is in the UI's font. A right-to-left paragraph -- Arabic -- in a left-to-right interface sets its lines from the right (`lineStart` tells where a line starts); text whose marks reach out of its line -- fully vowelled Arabic in large text -- is as tall as they reach (`inkReach`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![label, paragraph, heading, normal](../controls/label-normal.png) | ![label, paragraph, heading, touch screen](../controls/label-touch-screen.png) | ![label, paragraph, heading, dark scheme](../controls/label-dark-scheme.png) |

```nim
heading("Quarterly report", 2)
label "&Name: (a label with a mnemonic)"
paragraph("A paragraph wraps to the room it has, as 3.1's static text did.")
paragraph("صحار مدينة على ساحل الباطنة، ومنها أبحر السندباد.")
```

**API**

```nim
proc label*(s: string; bold = false; color = Color(); enabled = true; literal = false)
```

Static text; '\n' starts a new line, '&' underlines the next letter
(Alt + that letter moves the focus to the control after the label, as
in a 3.1 dialog).
Wider than the room it is in (a narrow dialog, a phone), it wraps, as
a 3.1 static text does. In another language (`setUiLanguage`) the
whole text is looked up before it wraps (glued from fixed parts and
values -- `"Page " & $i & " of " & $n` -- those parts, see `tr`).
`literal`: shown as it is -- a file's name: not translated, its '&'
kept.
Ending in ':', it names the field after it: in a row that wraps, the
two go to the next line together (`keepWithNext`).

```nim
proc label*(s: string; size: float; bold = false; color = Color(); enabled = true)
```

A label at `size` times the UI's text (0.99: 1.4 a large line, 0.85 a small one); as the
other `label` -- translated, wrapped in the room it has, each line from its own side.
(0.99.39: the other `label`'s body in that size -- its lines kept while its text, room and
size are the same: Jamra's list of fifty sized labels made 534 allocations a frame, split and
measured again every frame. Its '&' is shown as it is, as before.)

```nim
proc paragraph*(s: string; w = 0; color = Color())
```

Word-wrapped text as wide as the space it is in (or `w`), in the UI font's cut for
reading (`TextStyle.read`); a right-to-left paragraph (Arabic) set from the
right.

```nim
proc heading*(s: string; level = 1; color = Color())
```

A title in large bold text (level 1 largest .. 4). (0.99.38) Wrapped at its words when it is
wider than its room, as `label(s, size)` is -- a long title was cut (Jamra's stories).

```nim
proc lineStart*(r: Rect; lineW: int; rtlText: bool): int
```

Where a line `lineW` wide starts in `r`: a right-to-left paragraph's (Arabic) at the right in
a left-to-right interface; otherwise at the interface's start (the left, or the right in a
mirrored one, `setRightToLeft`, where every line is set from the right).

## styledText, link, badge

Text in a style of its own (bold, italic, mono, underlined, larger), a link that is true when clicked, and a small count in a colored badge.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![styledText, link, badge, normal](../controls/styledtext-normal.png) | ![styledText, link, badge, touch screen](../controls/styledtext-touch-screen.png) | ![styledText, link, badge, dark scheme](../controls/styledtext-dark-scheme.png) |

```nim
styledText("Bold, italic and mono", style(bold = true))
styledText("Italic, underlined", style(italic = true, underline = true))
row:
  if link("Open the website"):
    discard
  badge("3")
  badge("NEW", color(0, 128, 0))
```

**API**

```nim
proc styledText*(s: string; st: TextStyle; color = Color())
```

One line of text in any style (`style(italic = true, size = 1.2)`), taller by what its marks
reach out of the line (vowelled Arabic: `inkReach`).

```nim
proc link*(label: string; enabled = true; url = ""): bool {.discardable.}
```

Underlined clickable text; true when clicked (or Enter/Space). In `linkStyle` (0.99.43): its
`ink`, `selectedInk` under the pointer, its `text`. `url` (0.99.48): opened by itself when it
is clicked -- `link("The manual", url = "https://...")` --, and in a web page a real link, with
the browser's menu for it.

```nim
proc badge*(s: string; bg = Color(); fg = Color())
```

A small rounded count or status label ("3", "NEW"): red, the scheme's own red (`Theme.bad`) where it names one, its
words white or black, whichever reads -- or in the colours given.

```nim
proc badge*(count: int; max = 99; bg = Color(); fg = Color())
```

(0.99.35) A count as a badge -- past `max`, "99+" --; none at all for 0.

## streamingText

Text that grows as it comes -- a model's answer streamed in, a log, a transcript --: what came since the frames before fades in, piece by piece, instead of popping up. Laid out as `paragraph`; the first time a text is seen it shows whole.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![streamingText, normal](../controls/streamingtext-normal.png) | ![streamingText, touch screen](../controls/streamingtext-touch-screen.png) | ![streamingText, dark scheme](../controls/streamingtext-dark-scheme.png) |

```nim
streamingText("The answer comes a few words at a time, and the newest fade in from the colour under them.",
              key = "answer")
```

**API**

```nim
proc streamingText*(t: string; key = ""; w = 0; color = Color(); back = Color())
```

(0.99.37) Word-wrapped text that grows as it comes -- a model's answer streamed in
(`partialAnswer`), a log, a transcript --: what came since the frames before fades in, piece
by piece, not words popping up -- from `back`, the colour under it (the window's when not
given: a bubble's own on a bubble). Laid out as `paragraph`; `key` tells one text from
another. The first time a text is seen, or when it is another, it shows whole at once; with
less movement asked, each piece at once; right-to-left text (Arabic) too, its letters joined
across the pieces. Frames are asked only while a piece fades.

## icon, iconLabel, image

The 109 pixel icons of the 3.1 manner (`px...`) and the Nerd Fonts symbols (`nf...`) are text: `icon` draws one, `iconLabel` one with a label. `image` draws an `Icon` at its size.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![icon, iconLabel, image, normal](../controls/icons-normal.png) | ![icon, iconLabel, image, touch screen](../controls/icons-touch-screen.png) | ![icon, iconLabel, image, dark scheme](../controls/icons-dark-scheme.png) |

```nim
row:
  for g in [pxFolder, pxComputer, pxTrashFull, pxWarning, pxPrint, pxSave]:
    icon(g, size = 2.0)
iconLabel(pxDocuments, "Documents")
iconLabel(nfGithub, "Nerd Fonts icons too", iconColor = color(0, 0, 128))
image(glyphIcon(nfFolderOpen, color(222, 170, 40), 32))
```

**API**

```nim
proc icon*(glyph: string; color = Color(); size = 1.0): Rect {.discardable.}
```

An icon of the icon font (`nfStar`...) as a widget, `size` times the
text size; returns where it is.

```nim
proc iconLabel*(glyph, s: string; color = Color(); iconColor = Color();
                bold = false)
```

An icon followed by a label: `iconLabel(nfFolder, "Documents")`.

```nim
proc image*(ic: Icon)
```

A picture at its own size.

## tooltip

A tip for the control drawn last, shown when the mouse rests on it. Fingers have no hover, so a touch screen shows none.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![tooltip, normal](../controls/tooltip-normal.png) | ![tooltip, touch screen](../controls/tooltip-touch-screen.png) | ![tooltip, dark scheme](../controls/tooltip-dark-scheme.png) |

```nim
if button("&Save"):
  discard
tooltip "Save the document (Ctrl+S)"
```

**API**

```nim
proc tooltip*(text: string)
```

Show `text` when the mouse rests on the widget drawn last (never after
a finger was lifted there).

## marker

Words marked as with a marker pen (0.99.44): a band of color behind their lower two thirds, its ends a little ragged, placed as a label. Its color a yellow by default, softer on a dark window; `marker("41 OMR", goodColor())` another.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![marker, normal](../controls/marker-normal.png) | ![marker, touch screen](../controls/marker-touch-screen.png) | ![marker, dark scheme](../controls/marker-dark-scheme.png) |

```nim
row:
  label "Tonight:"
  marker("sold out")
  marker("41 OMR", goodColor(), bold = true)
```

**API**

```nim
proc marker*(s: string; c = Color(); bold = false)
```

(0.99.44) Words marked as with a marker pen -- a band of color behind their lower two thirds,
its ends a little ragged -- placed as a label: `marker("sold out")`, `marker("41 OMR",
goodColor())`. Its color: a yellow by default, softer on a dark window.

---

[The guide](../controls.md) · Before: [Layout](layout.md) · Next: [Buttons](buttons.md)
