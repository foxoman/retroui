# Lists and data

[The guide](../controls.md) · Before: [Numbers, dates, colors](numbers-dates-colors.md) · Next: [Progress and status](progress-and-status.md)

Lists, grids and trees draw only the rows in view, so 100,000 rows cost
what 20 do. They scroll with the wheel, the scroll bars, the keys and a
finger, select with Ctrl and Shift, and find a row as its first letters are
typed.

## listbox

A list to pick one item from: `sel` is its index. `rows` is its height in items (-1: down to the bottom).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![listbox, normal](../controls/listbox-normal.png) | ![listbox, touch screen](../controls/listbox-touch-screen.png) | ![listbox, dark scheme](../controls/listbox-dark-scheme.png) |

More states:

| Keyboard focus | Mouse over | Disabled |
|---|---|---|
| ![listbox, keyboard focus](../controls/listbox-keyboard-focus.png) | ![listbox, mouse over](../controls/listbox-mouse-over.png) | ![listbox, disabled](../controls/listbox-disabled.png) |

```nim
var fruits = @["Apple", "Banana", "Cherry", "Dates", "Figs", "Grapes"]
var fruit = 1

listbox(fruits, fruit, rows = 5)
```

**API**

```nim
proc listbox*(items: openArray[string]; sel: var int; rows = 6; w = 0;
              tabs: openArray[int] = []; enabled = true): bool {.discardable.}
```

A list bound to the selected index `sel`; true when it changed.
Items may hold '\t' columns aligned on `tabs` (pixels at 100%: they
grow with the UI's size).

## combo

A drop-down list: one item shown, the list under it when it is opened (a click, Enter, Alt+Down, F4 -- `dropKey` is that key for a control of your own). Typing a letter picks the next item that begins with it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![combo, normal](../controls/combo-normal.png) | ![combo, touch screen](../controls/combo-touch-screen.png) | ![combo, dark scheme](../controls/combo-dark-scheme.png) |

More states:

| Keyboard focus | Clicked / open | Disabled |
|---|---|---|
| ![combo, keyboard focus](../controls/combo-keyboard-focus.png) | ![combo, clicked / open](../controls/combo-clicked-open.png) | ![combo, disabled](../controls/combo-disabled.png) |

```nim
var comboFruits = @["Apple", "Banana", "Cherry", "Dates", "Figs", "Grapes"]
var fruitCombo = 2

combo(comboFruits, fruitCombo, w = dp(160))
```

**API**

```nim
proc combo*(items: openArray[string]; sel: var int; w = 0;
            enabled = true; preview: ItemPreview = nil): bool {.discardable.}
```

A drop-down list bound to the selected index `sel`; `preview` draws
its items in the list (a font's name in the font). With the focus:
Enter, Alt+Down or F4 open it (F4, Alt+Up or Enter close it on
the item lit; Esc without), Up / Down / Home / End pick, letters typed
pick the item that starts with them (in the open list; in the closed
one when Tab brought the focus -- a list clicked leaves the letters to
the app's keys).

```nim
proc dropKey*(): bool
```

F4 or Alt+Down was pressed (and is taken): what drops a drop-down with
the focus open, or closes it, as in Windows -- combo boxes, date
pickers, menu buttons, a grid's drop-down cells. (Enter opens a closed
one too; Alt+Up and Esc close an open one.)

## checkList

A list whose items each have a check box.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![checkList, normal](../controls/checklist-normal.png) | ![checkList, touch screen](../controls/checklist-touch-screen.png) | ![checkList, dark scheme](../controls/checklist-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![checkList, keyboard focus](../controls/checklist-keyboard-focus.png) | ![checkList, disabled](../controls/checklist-disabled.png) |

```nim
var checks = @[true, false, true, false]

checkList(["Cash", "Bank", "Cards", "Vouchers"], checks, rows = 4,
          )
```

**API**

```nim
proc checkList*(items: openArray[string]; checked: var seq[bool]; rows = 6;
                w = 0; enabled = true): bool {.discardable.}
```

A list with a check box on each item: a click, a tap or Space flips
the item; Up, Down, Page Up, Page Down, Home, End move.

## fontCombo, fontStyleCombo

Drop-down lists of the font families (the built-in ones and the system's) and of a family's styles, each shown in its own letters. From `retroui/textwidgets`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![fontCombo, fontStyleCombo, normal](../controls/fontcombo-normal.png) | ![fontCombo, fontStyleCombo, touch screen](../controls/fontcombo-touch-screen.png) | ![fontCombo, fontStyleCombo, dark scheme](../controls/fontcombo-dark-scheme.png) |

More states:

| Clicked / open |
|---|
| ![fontCombo, fontStyleCombo, clicked / open](../controls/fontcombo-clicked-open.png) |

```nim
var fontFamily = "FreeSerif"
var fontStyle = "Bold"

row:
  fontCombo(fontFamily, w = 160)
  fontStyleCombo(fontFamily, fontStyle, w = 100)
```

**API**

```nim
proc fontCombo*(family: var string; w = 0; enabled = true): bool {.discardable.}
```

A drop-down list of the font families (the system's and the built-in
ones), each shown in its own letters: the ones used last first (`recentFonts`), then all
of them from A to Z. A family picked becomes the first of the used ones.

```nim
proc noteFontUsed*(family: string)
```

`family` used now: the first of `recentFonts`.

```nim
proc fontListOrder*(): seq[string]
```

The font families as a font list shows them: those used last (`recentFonts`, the ones
there are), then every family from A to Z.

```nim
proc fontStyleCombo*(family: string; style: var string; w = 0; enabled = true): bool {.discardable.}
```

The styles of `family` ("Regular", "Bold"...), each in its letters.

```nim
proc fontSample*(family, style, text: string; h: int; color = 0xFF000000'u32): Bitmap
```

`text` in a font, `h` screen pixels tall (kept: drawn once). A font whose file is very big
(a CJK collection: tens of megabytes to read and make ready) is not read for it: the text is
in the kit's letters.

## glyphPicker

Every glyph of a font, each drawn in it, in a grid that scrolls (only the rows in view are drawn: a font of tens of thousands costs what one of a hundred does). A click picks one: what to type for it -- its character, or the characters the font makes it of (the Allah ligature from الله, "ffi", a stylistic set's form) with the OpenType feature to turn on. One nothing types is gray. The pointer on one tells its character (U+FDF2) or what makes it. From `retroui/textwidgets`; Retro Atelier's Glyphs panel (Show: Entire Font).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![glyphPicker, normal](../controls/glyphpicker-normal.png) | ![glyphPicker, touch screen](../controls/glyphpicker-touch-screen.png) | ![glyphPicker, dark scheme](../controls/glyphpicker-dark-scheme.png) |

```nim
var glyphPicked: FontGlyph

if glyphPicker("Scheherazade New", "Regular", glyphPicked, h = 170):
  discard
```

**API**

```nim
proc glyphPicker*(family, style: string; picked: var FontGlyph; h = 0; cell = 0): bool {.discardable.}
```

Every glyph of a font's style (`fontGlyphs`), each drawn in it, in a grid that scrolls
(`h` high; 0: down to the bottom; `cell`: each cell's side, 0 for 32): a click on one picks
it (`picked`, true) -- type `picked.text` with `picked.feature` on (`withFeature`) and the
text has it, whether a character has it (U+FDF2, a logo in the private area) or the font
makes it (the Allah ligature from الله, "ffi", a stylistic set's form). One nothing types
is gray and cannot be picked. The pointer on one tells its character or what makes it.

```nim
proc fontGlyphs*(family, style: string): seq[FontGlyph]
```

Every glyph of a font's face (but .notdef), in its order, each with what to type for it:
its character; else the characters its OpenType features make it of -- a ligature (الله,
"ffi"), an alternate, a stylistic set's form, with the feature to turn on (`feature`,
`withFeature`), checked by shaping them -- else nothing (`text` ""): a glyph only a
context reaches, or none. What a glyph picker shows (`glyphPicker`). Kept: made once.

## visibleCells

Cells of one size in rows that scroll -- posters, channels, icons, a list of your own --: as many a row as fit `cellW`, stretched to fill it, and only those in view made (a hundred thousand cost what a screenful does). Each is a control of the kit's: a tap, Enter or Space clicks it (`c.hit.clicked`); the arrows go from cell to cell, Home and End to the first and last, Page Up and Down a screen, the one reached scrolled into sight; mirrored right to left. Draw each at `c.r` (0.99.45).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![visibleCells, normal](../controls/visiblecells-normal.png) | ![visibleCells, touch screen](../controls/visiblecells-touch-screen.png) | ![visibleCells, dark scheme](../controls/visiblecells-dark-scheme.png) |

```nim
var cellPicked = 5

scrollPanel(dp(150)):
  for c in visibleCells(240, cellH = dp(44), cellW = dp(64), key = "channels"):
    if c.hit.clicked:
      cellPicked = c.i
    let on = c.i == cellPicked
    roundRect(c.r, 10, (
      if on:
        ui.theme.select
      else:
        ui.theme.face
    ), smoothCorners)
    text(c.r.x + dp(10), c.r.y + (c.r.h - FontH) div 2, $(c.i + 1), (
      if on:
        ui.theme.selectText
      else:
        ui.theme.text
    ), on)
```

**API**

```nim
iterator visibleCells*(n: int; cellH: int; cellW = 0; gap = -1; key = ""): VisibleCell
```

(0.99.45) Cells `0 ..< n` -- posters, tiles, rows of your own -- laid in rows across the room
there is, as many a row as fit `cellW` and stretched to fill it (`cellW` 0: one a row, the whole
width -- a list), `gap` between them (-1: the look's). Only those in view are yielded -- in a
`scrollPanel`, a `pane` or the page, a hundred thousand cost what a screenful does --, the
others' room kept. Each is a control of the kit's: tapped or Enter, `hit.clicked`; held,
`hit.held`; a remote's or a keyboard's arrows go from cell to cell, across and down a row,
Home and End to the first and the last, Page Up and Down a screen, scrolling the one they reach
into view; the look's ring goes round the one with the keys. Draw the cell at `c.r` in the
loop's body. Ramsa TV drew three of these by hand, each with its own arrow keys.

```nim
scrollPanel(-1):
  for c in visibleCells(films.len, cellH = dp(240), cellW = dp(150), key = "films"):
    poster(c.r, films[c.i], c.hit.down)
    if c.hit.clicked: open(films[c.i])
```

## grid

Rows and columns, the rows from a `seq` or from a proc (so a million cost what twenty do). Click a header to sort, drag its edge to size it; F2 or typing edits an `editable` cell.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![grid, normal](../controls/grid-normal.png) | ![grid, touch screen](../controls/grid-touch-screen.png) | ![grid, dark scheme](../controls/grid-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![grid, keyboard focus](../controls/grid-keyboard-focus.png) | ![grid, disabled](../controls/grid-disabled.png) |

```nim
var cols = @[column("Item", 130), numberColumn("Qty", 50),
             numberColumn("Price", 70)]
var gridSel = 1

grid(cols, @[@["Paper", "10", "4.50"], @["Ink", "2", "21.00"],
             @["Pens", "40", "0.80"]], gridSel, height = 4,
     )
```

**API**

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
           sel: var int; height = 10; w = 0; sortColumn = -1;
           sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

A table of `rows` rows; `cell(row, col)` gives the text of the cells
on screen (so a million rows cost what the visible ones cost). Click a
header to sort, drag its edge to resize; arrows, Enter, F2 to edit an
`editable` cell (or just type). `height` is in rows (-1 fills).
`sortColumn`, `sortDescending`: the order the rows are in, for the
arrow in the header (else the grid remembers the last header click).
`icon(row)`: a 16x16 icon before the first column's text.
`typeToEdit` false: typing jumps to the row that starts with it.
`tapActivates`: on a touch screen one tap opens a row (as in a file
manager), not two.

Columns can hold more than text (`Column.kind`: `checkColumn`,
`colorColumn`, `progressColumn`, `choiceColumn`, `buttonColumn`,
`linkColumn`, `iconColumn`, `numberColumn`): a check box cell flips on
a click or Space (`toggled`, `edited` with "1" / "0"), a drop-down cell
opens its `choices` (F4, Alt+Down, Enter, a click on the current cell;
`edited`), a button or link reports `clicked`. `style(row, col)` gives cells their
own colors and weight; `rowHeaders` adds the record indicator column
(an arrow at the current row); `footer(col)` a totals row.
`editText(row, col)`: what an edit of a cell starts with, when it is
not the text shown (a formula, its value in the cell). The result's
`curCol` is the current cell's column.

(0.99.35) `frozen`: that many columns at the left stay put when the grid scrolls sideways (a
name beside many months), the others scrolling under them. `cellRange`: cells are chosen as a
range, as in a spreadsheet -- Shift with the arrows or a click, a drag across them, Ctrl+A --,
shown instead of the row; Ctrl+C copies them as tab-separated text (TSV, what a spreadsheet
pastes); the result's `cells` says which, every frame, and `copied` when they were copied.

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
           sel: var int; marked: var seq[bool]; height = 10; w = 0;
           sortColumn = -1; sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; checkboxes = false; dragRows = false;
           dropOk: proc (row: int): bool = nil;
           style: proc (row, col: int): CellStyle = nil; rowHeaders = false;
           footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil;
           badges: proc (row: int): seq[Color] = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

A grid where many rows can be selected: `marked[row]`; `sel` is the
row with the focus. Ctrl+click toggles a row, Shift+click selects a
range, Ctrl+A all, dragging from below the rows draws a selection
rectangle; `checkboxes` adds a check box to every row. On a touch
screen, once a row is marked (long press, or its check box), taps mark
more rows. `dragRows`: dragging a row reports `dragStarted` (call
`startDrag`); `dropOk(row)` says which rows take a drop (-1: the empty
part), reported as `dropOver` and `dropped`. `badges(row)`: colour dots at the end of the
first column (a file's tags: `badgeDots`).

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int; into: var string);
           sel: var int; height = 10; w = 0; sortColumn = -1;
           sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

(0.99.5) The same, `cell(row, col, into)` adding the cell's text to `into` (empty as it
comes: `into.add "Row "; into.addInt row`) where the other gives a new string: the text made
in a buffer the grid keeps, a grid of 100,000 rows scrolled allocates nothing a frame.

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int; into: var string);
           sel: var int; marked: var seq[bool]; height = 10; w = 0;
           sortColumn = -1; sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; checkboxes = false; dragRows = false;
           dropOk: proc (row: int): bool = nil;
           style: proc (row, col: int): CellStyle = nil; rowHeaders = false;
           footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil;
           badges: proc (row: int): seq[Color] = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

(0.99.5) A grid where many rows can be selected, its cells' text added to `into`.

```nim
proc grid*(cols: var seq[Column]; data: seq[seq[string]]; sel: var int;
           height = 10; w = 0; sortColumn = -1; sortDescending = false;
           enabled = true; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

A table showing `data` (rows of cells). (0.99.35) `frozen`: that many columns at the left stay
put when it scrolls sideways; `cellRange`: cells chosen as a range (Shift with the arrows or a
click, a drag across them, Ctrl+A), Ctrl+C copying them as tab-separated text (`cells`,
`copied` in the result).

```nim
proc column*(title: string; width = 100; align = alLeft;
             editable = false; kind = ckText; choices: openArray[string] = []): Column
```

A column of text (or of `kind`); the others below are short cuts.

```nim
proc sortRows*(data: var seq[seq[string]]; col: int; descending = false)
```

Sort table rows by column `col`: as numbers when every cell is one
(thousands separators allowed), else alphabetically ignoring case.

```nim
proc gridEdit*(row, col: int; selectTo = -1)
```

Open the editor on cell `row`, `col` of the next grid drawn (a
"Rename" command, say). `selectTo`: select only the text before it
(a file name without its extension); -1 selects all.

## grid with cell kinds

The columns of a business screen: numbers, check boxes, status colors, drop-down choices, buttons, bars, links, icons and cells you draw. `style` colors a cell, `rowHeaders` adds the record indicator, `footer` a totals row.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![grid with cell kinds, normal](../controls/datagrid-normal.png) | ![grid with cell kinds, touch screen](../controls/datagrid-touch-screen.png) | ![grid with cell kinds, dark scheme](../controls/datagrid-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![grid with cell kinds, keyboard focus](../controls/datagrid-keyboard-focus.png) |

```nim
var orderCols = @[column("Order", 120), numberColumn("Amount", 70),
                  colorColumn("DA", 30), colorColumn("PD", 30),
                  checkColumn("S", 28), choiceColumn("Store",
    ["Engineering", "Kitchen", "Cafeteria"], 100), buttonColumn("", 56)]
var orders = @[@["Pool glass door", "70.000", "green", "green", "1",
                 "Engineering", "Open"], @["Stewarding", "51.800", "green",
    "blue", "0", "Kitchen", "Open"], @["Bread for canteen", "54.155", "orange",
                                       "green", "0", "Cafeteria", "Open"]]
var orderSel = 0

grid(orderCols, orders.len, proc (r, c: int): string =
  orders[r][c], orderSel, height = 3, rowHeaders = true, style = proc (r, c: int): CellStyle =
  if c == 1 and r == 0:
    cellStyle(fg = color(200, 0, 0), bold = true)
  else:
    CellStyle()
  , footer = proc (c: int): string =
  if c == 0:
    "Total"
  elif c == 1:
    "175.955"
  else:
    ""
  )
```

**API**

```nim
proc numberColumn*(title: string; width = 90; editable = false): Column
```

Numbers, right aligned.

```nim
proc checkColumn*(title: string; width = 40; editable = true): Column
```

Check boxes; a click flips them.

```nim
proc colorColumn*(title: string; width = 34): Column
```

Blocks of color (status lights).

```nim
proc choiceColumn*(title: string; choices: openArray[string]; width = 120;
                   editable = true): Column
```

Text picked from `choices` in a drop-down list.

```nim
proc buttonColumn*(title: string; width = 80): Column
```

Push buttons showing the text; a click is `clicked`.

```nim
proc progressColumn*(title: string; width = 100): Column
```

Progress bars ("0.62" or "62%").

```nim
proc linkColumn*(title: string; width = 100): Column
```

Links (blue underlined text); a click is `clicked`.

```nim
proc iconColumn*(title: string; width = 28): Column
```

Icons: the text is a pixel icon ("Sheet", "pxSheet" or `pxSheet`
itself) or an icon-font glyph.

```nim
proc customColumn*(title: string; width: int;
                   paint: proc (row: int; r: Rect; selected: bool)): Column
```

Cells drawn by `paint` (a sparkline, a rating, a gauge...).

```nim
proc cellStyle*(fg = Color(); bg = Color(); bold = false): CellStyle
```

A cell's look for `grid`'s `style` (a color left out is the grid's).

```nim
proc namedColor*(s: string): Color
```

"#RRGGBB", "#RGB" or a 3.1 palette name ("green", "red", "navy",
"orange"...); alpha 0 when it is none.

```nim
proc isChecked*(s: string): bool
```

How a check box cell reads its text.

## grid: frozen columns, cells chosen as a range

`frozen`: the columns at the left that stay put when the grid scrolls sideways, the others under them. `cellRange`: cells chosen as in a spreadsheet -- Shift with the arrows or a click, a drag across them, Ctrl+A --, Ctrl+C copying them as tab-separated text; the result's `cells` and `copied` (0.99.35).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![grid: frozen columns, cells chosen as a range, normal](../controls/gridrange-normal.png) | ![grid: frozen columns, cells chosen as a range, touch screen](../controls/gridrange-touch-screen.png) | ![grid: frozen columns, cells chosen as a range, dark scheme](../controls/gridrange-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![grid: frozen columns, cells chosen as a range, keyboard focus](../controls/gridrange-keyboard-focus.png) |

```nim
var monthCols = @[column("Name", 90), numberColumn("Jan", 60),
                  numberColumn("Feb", 60), numberColumn("Mar", 60),
                  numberColumn("Apr", 60), numberColumn("May", 60),
                  numberColumn("Jun", 60)]
var monthRows = @[@["Sohar", "12", "14", "9", "22", "17", "30"],
                  @["Muscat", "40", "38", "41", "45", "52", "60"],
                  @["Nizwa", "8", "6", "11", "9", "12", "10"],
                  @["Sur", "5", "7", "6", "8", "9", "11"]]
var monthSel = 1

grid(monthCols, monthRows, monthSel, height = 4, frozen = 1, cellRange = true)
```

**API**

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
           sel: var int; height = 10; w = 0; sortColumn = -1;
           sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

A table of `rows` rows; `cell(row, col)` gives the text of the cells
on screen (so a million rows cost what the visible ones cost). Click a
header to sort, drag its edge to resize; arrows, Enter, F2 to edit an
`editable` cell (or just type). `height` is in rows (-1 fills).
`sortColumn`, `sortDescending`: the order the rows are in, for the
arrow in the header (else the grid remembers the last header click).
`icon(row)`: a 16x16 icon before the first column's text.
`typeToEdit` false: typing jumps to the row that starts with it.
`tapActivates`: on a touch screen one tap opens a row (as in a file
manager), not two.

Columns can hold more than text (`Column.kind`: `checkColumn`,
`colorColumn`, `progressColumn`, `choiceColumn`, `buttonColumn`,
`linkColumn`, `iconColumn`, `numberColumn`): a check box cell flips on
a click or Space (`toggled`, `edited` with "1" / "0"), a drop-down cell
opens its `choices` (F4, Alt+Down, Enter, a click on the current cell;
`edited`), a button or link reports `clicked`. `style(row, col)` gives cells their
own colors and weight; `rowHeaders` adds the record indicator column
(an arrow at the current row); `footer(col)` a totals row.
`editText(row, col)`: what an edit of a cell starts with, when it is
not the text shown (a formula, its value in the cell). The result's
`curCol` is the current cell's column.

(0.99.35) `frozen`: that many columns at the left stay put when the grid scrolls sideways (a
name beside many months), the others scrolling under them. `cellRange`: cells are chosen as a
range, as in a spreadsheet -- Shift with the arrows or a click, a drag across them, Ctrl+A --,
shown instead of the row; Ctrl+C copies them as tab-separated text (TSV, what a spreadsheet
pastes); the result's `cells` says which, every frame, and `copied` when they were copied.

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int): string;
           sel: var int; marked: var seq[bool]; height = 10; w = 0;
           sortColumn = -1; sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; checkboxes = false; dragRows = false;
           dropOk: proc (row: int): bool = nil;
           style: proc (row, col: int): CellStyle = nil; rowHeaders = false;
           footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil;
           badges: proc (row: int): seq[Color] = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

A grid where many rows can be selected: `marked[row]`; `sel` is the
row with the focus. Ctrl+click toggles a row, Shift+click selects a
range, Ctrl+A all, dragging from below the rows draws a selection
rectangle; `checkboxes` adds a check box to every row. On a touch
screen, once a row is marked (long press, or its check box), taps mark
more rows. `dragRows`: dragging a row reports `dragStarted` (call
`startDrag`); `dropOk(row)` says which rows take a drop (-1: the empty
part), reported as `dropOver` and `dropped`. `badges(row)`: colour dots at the end of the
first column (a file's tags: `badgeDots`).

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int; into: var string);
           sel: var int; height = 10; w = 0; sortColumn = -1;
           sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

(0.99.5) The same, `cell(row, col, into)` adding the cell's text to `into` (empty as it
comes: `into.add "Row "; into.addInt row`) where the other gives a new string: the text made
in a buffer the grid keeps, a grid of 100,000 rows scrolled allocates nothing a frame.

```nim
proc grid*(cols: var seq[Column]; rows: int; cell: proc (row, col: int; into: var string);
           sel: var int; marked: var seq[bool]; height = 10; w = 0;
           sortColumn = -1; sortDescending = false; enabled = true;
           icon: proc (row: int): Icon = nil; typeToEdit = true;
           tapActivates = false; checkboxes = false; dragRows = false;
           dropOk: proc (row: int): bool = nil;
           style: proc (row, col: int): CellStyle = nil; rowHeaders = false;
           footer: proc (col: int): string = nil;
           editText: proc (row, col: int): string = nil;
           badges: proc (row: int): seq[Color] = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

(0.99.5) A grid where many rows can be selected, its cells' text added to `into`.

```nim
proc grid*(cols: var seq[Column]; data: seq[seq[string]]; sel: var int;
           height = 10; w = 0; sortColumn = -1; sortDescending = false;
           enabled = true; style: proc (row, col: int): CellStyle = nil;
           rowHeaders = false; footer: proc (col: int): string = nil; frozen = 0;
           cellRange = false): GridEvent {.discardable.}
```

A table showing `data` (rows of cells). (0.99.35) `frozen`: that many columns at the left stay
put when it scrolls sideways; `cellRange`: cells chosen as a range (Shift with the arrows or a
click, a drag across them, Ctrl+A), Ctrl+C copying them as tab-separated text (`cells`,
`copied` in the result).

## tree, branch, leaf

A tree view: `sel` is the path of the node picked ("My computer/Documents"). A `branch` shows its children while its `bool` is true, so they can be read only when it is opened.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![tree, branch, leaf, normal](../controls/tree-normal.png) | ![tree, branch, leaf, touch screen](../controls/tree-touch-screen.png) | ![tree, branch, leaf, dark scheme](../controls/tree-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![tree, branch, leaf, keyboard focus](../controls/tree-keyboard-focus.png) |

```nim
var treeSel = "My computer/Documents"
var treeOpen = true
var treeOpen2 = false

tree(treeSel, 7):
  branch("My computer", treeOpen):
    leaf("Documents")
    branch("Pictures", treeOpen2):
      leaf("Holidays")
    leaf("Music")
```

**API**

```nim
template tree*(sel: var string; rows: int; body: untyped)
```

A tree view; `sel` is the path ("Parent/Child") of the selected node.
Inside, `branch` and `leaf` make the nodes.

```nim
template branch*(label: string; expanded: var bool; body: untyped)
```

A node with children, shown in `body` while `expanded`.

```nim
template branch*(label: string; expanded: var bool; pic: Icon; id: string;
                 hasKids: bool; body: untyped)
```

A node with its own icon and identity (`id`, e.g. a folder's path);
`body` runs only while it is open, so children can be loaded lazily.

```nim
proc leaf*(label: string; icon = true; pic = Icon(); id = ""): bool {.discardable.}
```

A node without children; true when it was clicked.

```nim
proc treeClicked*(): string
```

Inside or right after a `tree`: the node clicked this frame ("" if none).

## treeGrid

A tree with columns: a chart of accounts, a bill of materials.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![treeGrid, normal](../controls/treegrid-normal.png) | ![treeGrid, touch screen](../controls/treegrid-touch-screen.png) | ![treeGrid, dark scheme](../controls/treegrid-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![treeGrid, keyboard focus](../controls/treegrid-keyboard-focus.png) |

```nim
var accCols = @[column("Account", 170), numberColumn("Balance", 90)]
var accRows = @[TreeRow(level: 0, cells: @["Assets", "15,000.00"], open: true),
                TreeRow(level: 1, cells: @["Cash", "5,000.00"]),
                TreeRow(level: 1, cells: @["Bank", "10,000.00"]),
                TreeRow(level: 0, cells: @["Liabilities", "4,000.00"])]
var accSel = 1

treeGrid(accCols, accRows, accSel, height = 4)
```

**API**

```nim
proc treeGrid*(cols: var seq[Column]; rows: var seq[TreeRow]; sel: var int;
               height = 10; w = 0; boldParents = true): TreeGridEvent {.discardable.}
```

A tree whose rows have columns (accounts with their balances, parts
with their quantities): rows with deeper rows after them open and
close with their ``[+]`` box, a double click, Right / Left or Space;
Up, Down, Page Up, Page Down, Home, End move; Enter (or a double click
on a row without children) activates. Drag a header's edge to resize
its column. `height` in rows (-1 fills). Parents are bold.

## iconView

Items as large pictures with their names under them (the Large icons view), as tiles with a detail line, or as small icons. You draw each picture.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![iconView, normal](../controls/iconview-normal.png) | ![iconView, touch screen](../controls/iconview-touch-screen.png) | ![iconView, dark scheme](../controls/iconview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![iconView, keyboard focus](../controls/iconview-keyboard-focus.png) |

```nim
var iconSel = 0
var iconMarked: seq[bool]

iconView(6, proc (i: int): string =
  ["Reports", "Budget", "Photos", "Music", "Notes", "Setup"][i], proc (i: int;
    r: Rect) =
  let g = [pxFolder, pxSheet, pxPictures, pxMusic, pxText, pxApp][i]
  image(r.x + (r.w - 32) div 2, r.y + (r.h - 32) div 2,
        glyphIcon(g, ui.theme.text, 32)), iconSel, iconMarked, height = 130)
```

**API**

```nim
proc iconView*(count: int; label: proc (i: int): string;
               picture: proc (i: int; r: Rect); sel: var int;
               marked: var seq[bool]; tile = 0; height = -1;
               tapActivates = false; checkboxes = false;
               enabled = true; picSize = 0; detail: proc (i: int): string = nil;
               dragItems = false; dropOk: proc (i: int): bool = nil;
               oneLine = false; columnWise = false): GridEvent {.discardable.}
```

Items as large pictures with their names under them, in rows (the
"Large icons" view of a file manager); with `detail` as tiles: the
picture at the left, the name and a line or two of `detail(i)` beside
it. `picture(i, r)` draws item `i` into `r` (an icon, a thumbnail with
`drawBitmap`). With `oneLine`, small tiles of one line each: the
picture and the name beside it ("Small icons"); `columnWise` too, the
items down columns that go on to the right, scrolled sideways
(Explorer's "List"). Selection, keys, touch, selection rectangles (drag
on the empty part), `dragItems` and `dropOk` work as in the
multi-select `grid`; arrows move in two dimensions.

## lineView

Lines of text from a proc, any number of them: a log, a huge file. Only the lines in view are asked for.

| Normal | Dark scheme |
|---|---|
| ![lineView, normal](../controls/lineview-normal.png) | ![lineView, dark scheme](../controls/lineview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![lineView, keyboard focus](../controls/lineview-keyboard-focus.png) |

```nim
var logSel = 3

lineView(100000, proc (i: int): string =
  "2026-10-27 10:" & $(i mod 60) & " request " & $i & " ok", logSel,
         height = 100, numbers = true)
```

**API**

```nim
proc lineView*(count: int; lineInto: proc (i: int; s: var string); sel: var int;
               height = -1; w = 0; mono = true; numbers = false;
               wrap = false): LineViewEvent {.discardable.}
```

A fast read-only view of `count` lines (only the visible ones are asked
for): logs, big text files, hex dumps. A click (or the arrows) selects
a line, Shift or a mouse drag extends, Ctrl+A all, Ctrl+C copies them.
The wheel scrolls (Shift + the wheel sideways), a finger drags. `wrap`
is off: long lines scroll sideways. (0.99.27) `lineInto` writes line `i` into `s` (emptied
for it, its room kept from line to line): nothing made a frame -- `textFileView`'s and
`hexFileView`'s.

```nim
proc lineView*(count: int; line: proc (i: int): string; sel: var int;
               height = -1; w = 0; mono = true; numbers = false;
               wrap = false): LineViewEvent {.discardable.}
```

`lineView` with each line made by `line` (a text of its own each frame for each line shown).

## dualList

Two lists to move items between (the buttons, a double click, Enter), and to order the chosen ones.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![dualList, normal](../controls/duallist-normal.png) | ![dualList, touch screen](../controls/duallist-touch-screen.png) | ![dualList, dark scheme](../controls/duallist-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![dualList, keyboard focus](../controls/duallist-keyboard-focus.png) |

```nim
var avail = @["Cash", "Bank", "Sales"]
var chosen = @["Rent", "Salaries"]

dualList(avail, chosen, rows = 5)
```

**API**

```nim
proc dualList*(available, chosen: var seq[string]; rows = 8;
               titles = ("&Available:", "&Chosen:"); sortAvailable = true;
               key = ""): bool {.discardable.}
```

Two lists and the buttons between them: > moves the item picked on
the left to the right, >> all of them, < and << back; a double click
(or Enter) moves an item across. Up / Down buttons order the chosen
ones. On phones the lists are stacked. True when the lists changed.

## propertyGrid

Properties by category: text, numbers, yes/no, choices, colors and dates, with a help line for the one picked.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![propertyGrid, normal](../controls/propertygrid-normal.png) | ![propertyGrid, touch screen](../controls/propertygrid-touch-screen.png) | ![propertyGrid, dark scheme](../controls/propertygrid-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![propertyGrid, keyboard focus](../controls/propertygrid-keyboard-focus.png) |

```nim
var props = @[textProp("Name", "Main store", "General",
                       "What the store is called"),
              boolProp("Active", true, "General"),
              choiceProp("Region", ["North", "South", "East"], 1, "General"),
              numberProp("Budget", 1500.5, 2, "Money"),
              colorProp("Label", color(0, 128, 0), "Look")]
var propSel = 0

propertyGrid(props, propSel, height = dp(220))
```

**API**

```nim
proc propertyGrid*(props: var seq[Prop]; sel: var int; height = -1;
                   help = true; key = ""): int {.discardable.}
```

Properties as names and values in two columns, by `category` (a
category folds away with its ``[-]`` box), the chosen one edited in place:
text and numbers typed, Yes / No flipped with a click or Space,
choices dropped down (or flipped through with a double click), colors
typed as #RRGGBB or picked, dates with their calendar. The `help` line
under it tells what the chosen property is. Up / Down move, Enter (or
typing) edits, Esc goes back to the list. Drag the line between the
columns to resize them. Returns the index of the property changed this
frame, -1 if none.

```nim
proc textProp*(name, value: string; category = ""; help = ""): Prop
```

A line of text to edit.

```nim
proc numberProp*(name: string; value: float; decimals = 2; category = "";
                 help = ""): Prop
```

A number to edit, shown with `decimals` places.

```nim
proc intProp*(name: string; value: int; category = ""; help = ""): Prop
```

A whole number to edit.

```nim
proc boolProp*(name: string; value: bool; category = ""; help = ""): Prop
```

A check box.

```nim
proc choiceProp*(name: string; choices: openArray[string]; chosen = 0;
                 category = ""; help = ""): Prop
```

One of `choices` (`chosen` is the index of the one chosen).

```nim
proc colorProp*(name: string; value: Color; category = ""; help = ""): Prop
```

A color to pick.

```nim
proc dateProp*(name: string; value: Date; category = ""; help = ""): Prop
```

A date to pick.

```nim
proc infoProp*(name, value: string; category = ""; help = ""): Prop
```

Text shown, not edited.

```nim
proc valueText*(p: Prop): string
```

A property's value as the grid shows it.

## formOf, gridOf: forms and grids from your types

A form made from an object's fields -- a text box for a string, a check box for a bool, a number field, a list of an enum's values, a date, a color -- with captions from the fields' names, and pragmas for the rest: `caption`, `help` (a line under it), `required`, `limits`, `maxLen`, `multiline`, `decimals`, `readonly`, `noForm`. What is wrong is said under the field; `formValid` and `formErrors` say it to the app. `gridOf` shows a seq of them, a column a field, sorted by a header's click.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![formOf, gridOf: forms and grids from your types, normal](../controls/formof-normal.png) | ![formOf, gridOf: forms and grids from your types, touch screen](../controls/formof-touch-screen.png) | ![formOf, gridOf: forms and grids from your types, dark scheme](../controls/formof-dark-scheme.png) |

```nim
type
  ShiftKind = enum
    Morning, Evening, Night
  Staff = object
var staff = Staff(fullName: "Maryam Al Balushi", age: 15, shift: Evening)
var staffRows = @[Staff(fullName: "Salim", age: 41),
                  Staff(fullName: "Aisha", age: 35, shift: Night, remote: true)]
var staffSel = 0

formOf(staff, labelW = 90)
gridOf(staffRows, staffSel, height = 3)
```

**API**

```nim
proc columnsOf*(t: TextData): int
```

How many columns text in a box is set in: its `columns`, or -- columns of a fixed width, or of
a most width (`colMode`) -- as many as its width makes.

## imageView

A picture to look at: fitted while `zoom` is 0, else that many screen pixels per picture pixel. The wheel zooms, a double click goes between fitted and actual size, a drag moves it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![imageView, normal](../controls/imageview-normal.png) | ![imageView, touch screen](../controls/imageview-touch-screen.png) | ![imageView, dark scheme](../controls/imageview-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![imageView, keyboard focus](../controls/imageview-keyboard-focus.png) |

```nim
var beach = loadPicture(getHomeDir() / "Pictures" / "Beach.png")
var picZoom = 0.0

imageView(beach, picZoom, height = 180)
```

**API**

```nim
proc imageView*(b: Bitmap; zoom: var float; height = -1; w = 0)
```

A picture to look at: fitted into the view while `zoom` is 0, else
`zoom` screen pixels per picture pixel (1.0: actual size). The wheel
zooms about the point under the mouse (+ / - / 0 with the focus, about
the middle), a double click or double tap
goes between fitted and actual size, dragging (a finger, the arrow
keys) moves it.

---

[The guide](../controls.md) · Before: [Numbers, dates, colors](numbers-dates-colors.md) · Next: [Progress and status](progress-and-status.md)
