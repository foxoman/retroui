# Numbers, dates, colors

[The guide](../controls.md) · Before: [Text input](text-input.md) · Next: [Lists and data](lists-and-data.md)

Numbers are typed and shown as the user reads them ("1,234.50";
`formatNumber`, `parseNumber`; a sum typed, "1200/2", is its number: `evalNumber`). `Date` is a plain (year, month, day) with
`today()`, `addDays`, `addMonths`, `weekday` and `parseDate`.

## spin, intEdit, numberEdit

Numbers to type: `spin` with its arrows (the wheel and Up/Down too), `intEdit` whole numbers, `numberEdit` decimals with `lo`, `hi` and `decimals`. Each takes a little sum too ("1200/2", "40+15"): `evalNumber` works one out, for a field of your own.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![spin, intEdit, numberEdit, normal](../controls/numbers-normal.png) | ![spin, intEdit, numberEdit, touch screen](../controls/numbers-touch-screen.png) | ![spin, intEdit, numberEdit, dark scheme](../controls/numbers-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![spin, intEdit, numberEdit, keyboard focus](../controls/numbers-keyboard-focus.png) | ![spin, intEdit, numberEdit, disabled](../controls/numbers-disabled.png) |

```nim
var copies = 2
var qty = 12
var amount = 1234.5

form 0:
  field "&Copies:":
    spin(copies, 1, 99)
  field "&Quantity:":
    intEdit(qty)
  field "&Amount:":
    numberEdit(amount)
```

**API**

```nim
proc spin*(v: var int; lo, hi: int; w = 80; step = 1;
           enabled = true; h = 0; style = TextStyle(); wrap = false): bool {.discardable.}
```

A number box with up and down arrows bound to `v` in `lo..hi`: type a
number (or a little sum: "1200/2", `evalNumber`), click or hold the arrows, or with the
focus Up / Down (`step`), Page Up / Page Down (ten steps) and the wheel. `style`: its
digits' (`style(size = 1.6, bold = true)`); the box and its arrows grow with
them, or to `h`. `wrap`: stepping past an end goes round to the other (minutes, a
month's days, degrees); typed, it stops at the end.

```nim
proc intEdit*(v: var int; w = 80; lo = low(int); hi = high(int);
              thousands = false; enabled = true; h = 0;
              style = TextStyle()): bool {.discardable.}
```

A right-aligned whole-number field. Only whole numbers from `lo` to
`hi` are taken (true when `v` changed); clicking or tabbing into it
selects the number, so typing replaces it. `style` and `h` as
`numberEdit`'s.

```nim
proc numberEdit*(v: var float; decimals = 2; w = 110; lo = NegInf;
                 hi = Inf; thousands = true;
                 enabled = true; h = 0; style = TextStyle()): bool {.discardable.}
```

A right-aligned number field; shows `decimals` places (0 to 12) and
thousands separators when it does not have the focus. Only numbers
from `lo` to `hi` are taken (true when `v` changed); a little sum typed
("12.5*4", `evalNumber`) is taken as the number it makes. Clicking or
tabbing into it selects the number, so typing replaces it. `style`:
its digits' (large, bold); the field grows with them, or to `h`.

```nim
proc evalNumber*(s: string; v: var float): bool
```

A number typed, or a little sum that makes one -- "1200/2", "40+15",
"3*(8-2)", "-2.5" -- into `v` (as a photo editor's fields take them): + - * /,
brackets, decimals, spaces; thousands separators (",") ignored. False (`v`
left alone) when it is not one yet ("12*"), divides by nothing, or is too big.

## dragNumber, dragNumbers

A number dragged across, as an editor's inspector has them: right more, left less, `speed` a pixel (Shift ten times as fast, Alt a tenth). A click without a drag, or Enter, types in it; the arrows step it. `label` a tab at its left -- X red, Y green, Z blue (`axisColor`). `dragNumbers` two to four side by side: a point, a size, a rotation (0.99.34).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![dragNumber, dragNumbers, normal](../controls/dragnumber-normal.png) | ![dragNumber, dragNumbers, touch screen](../controls/dragnumber-touch-screen.png) | ![dragNumber, dragNumbers, dark scheme](../controls/dragnumber-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![dragNumber, dragNumbers, keyboard focus](../controls/dragnumber-keyboard-focus.png) | ![dragNumber, dragNumbers, disabled](../controls/dragnumber-disabled.png) |

```nim
var shotPos: array[3, float32] = [12.0'f32, 4.5, 0]
var shotOpacity = 80.0

dragNumbers(shotPos, w = 380)
dragNumber(shotOpacity, speed = 1, lo = 0, hi = 100, decimals = 0, w = 200,
           label = "Opacity")
```

**API**

```nim
proc dragNumber*(v: var float; speed = 0.1; lo = NegInf; hi = Inf; decimals = 2; w = 80;
                 label = ""; enabled = true): bool {.discardable.}
```

(0.99.34) A number dragged across: right more, left less, `speed` a pixel (Shift ten times
as fast, Alt a tenth, Ctrl from one round number to the next: 0.99.49) -- a position's, a size's, a strength's, as an editor's inspector has
them. A click without a drag (or Enter) types in it (`numberEdit`'s field: Enter or a click
away takes it, Esc leaves it); with the keyboard the arrows step it. `label`: a tab at its
left ("X": red, "Y": green, "Z": blue -- `axisColor`). Kept from `lo` to `hi`, shown and kept
to `decimals` places. True when `v` changed.

```nim
proc dragNumbers*[T: SomeFloat](v: var openArray[T]; speed = 0.1; lo = NegInf; hi = Inf;
                                decimals = 2; w = 0; labels = "XYZW"; enabled = true): bool {.discardable.}
```

(0.99.34) Two to four `dragNumber`s side by side, one for each of `v` -- a point's x and y, a
size, a colour's or a rotation's x, y, z (and w) --, `labels`' letters on their tabs (""
none), `w` the whole row's width (0: the room there is). True when any changed.

```nim
proc axisColor*(label: string): Color
```

(0.99.34) The colour of an axis's tab (`dragNumber`): X red, Y green, Z blue, W and any other
the accent's.

## numberSpin, spin with wrap

`numberSpin` a number with decimals -- a type size in points, a length in millimeters -- with arrows, and with `sizes` a list of the usual ones beside it, as a font's size box has; it shows no more decimals than it needs. `wrap` (on `spin` too): stepping past an end goes round to the other, as a clock's minutes.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![numberSpin, spin with wrap, normal](../controls/numberspin-normal.png) | ![numberSpin, spin with wrap, touch screen](../controls/numberspin-touch-screen.png) | ![numberSpin, spin with wrap, dark scheme](../controls/numberspin-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![numberSpin, spin with wrap, keyboard focus](../controls/numberspin-keyboard-focus.png) | ![numberSpin, spin with wrap, disabled](../controls/numberspin-disabled.png) |

```nim
var typeSize = 12.0
var minutes = 59

form 0:
  field "&Size:":
    numberSpin(typeSize, 1, 999, step = 1, decimals = 1, w = dp(110),
               sizes = [8.0, 9, 10, 11, 12, 14, 18, 24, 36, 48, 72],
               )
  field "&Minutes:":
    spin(minutes, 0, 59, wrap = true)
```

**API**

```nim
proc numberSpin*(v: var float; lo, hi: float; step = 1.0; decimals = 1; w = 90;
                 sizes: openArray[float] = []; enabled = true; wrap = false): bool {.discardable.}
```

A number box with up and down arrows for a number with decimals -- a type size in points, a
length in millimeters -- and, with `sizes`, a list of the usual ones beside it, as a font's
size box has (8, 9, 10, 12, 14, 18, 24...). Type a number (or a little sum: "12*1.5",
`evalNumber`), click or hold the arrows (`step`), Up / Down with the focus (Page Up / Page
Down: ten steps), the wheel, or pick one from the list (its arrow, Alt+Down, F4). It shows at
most `decimals` places, none for a whole number ("12", "10.5"); true when `v` changed. It is
known by its place among the number spins of its id scope (`pushId` tells them apart), so
`v` may be a local made from the app's value each frame -- a size in points from pixels.
`wrap`: stepping past an end goes round to the other (an angle: 359 -> 0).

```nim
proc spin*(v: var int; lo, hi: int; w = 80; step = 1;
           enabled = true; h = 0; style = TextStyle(); wrap = false): bool {.discardable.}
```

A number box with up and down arrows bound to `v` in `lo..hi`: type a
number (or a little sum: "1200/2", `evalNumber`), click or hold the arrows, or with the
focus Up / Down (`step`), Page Up / Page Down (ten steps) and the wheel. `style`: its
digits' (`style(size = 1.6, bold = true)`); the box and its arrows grow with
them, or to `h`. `wrap`: stepping past an end goes round to the other (minutes, a
month's days, degrees); typed, it stops at the end.

## slider, progress

A track bar for a value between two ends, and a 3.1 progress bar (0.0 to 1.0). The marks under it are Classic's; `ticks = 5` puts so many under it in every look (`sliderTicks` says how many a slider has).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![slider, progress, normal](../controls/slider-normal.png) | ![slider, progress, touch screen](../controls/slider-touch-screen.png) | ![slider, progress, dark scheme](../controls/slider-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![slider, progress, keyboard focus](../controls/slider-keyboard-focus.png) | ![slider, progress, pressed](../controls/slider-pressed.png) | ![slider, progress, disabled](../controls/slider-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![slider, progress: Gloss](../controls/slider-gloss.png) | ![slider, progress: Glass](../controls/slider-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![slider, progress: Gloss, dark](../controls/slider-gloss-dark.png) | ![slider, progress: Harmony](../controls/slider-harmony.png) |

```nim
var volume = 40

slider(volume, 0, 100)
progress(0.62)
```

**API**

```nim
proc slider*(v: var int; lo, hi: int; w = 0; ticks = -1;
             enabled = true; usual = low(int)): bool {.discardable.}
```

A track bar bound to `v` in `lo..hi`; arrows, PgUp/PgDn, Home/End.
On touch screens the thumb is large enough for a finger, and a swipe up or down that starts on it
scrolls the page (0.99.52). `ticks`: so many marks under it; 0
none; not given, ten in Classic, none in the newer looks. `usual` (0.99.52): what two quick
presses on it bring back -- a balance's middle, an effect's own value; not given, nothing.

```nim
proc sliderTicks*(ticks: int): int {.inline.}
```

(0.99.49) The marks under a slider: `ticks` as given, else (-1) 3.1's ten in Classic and none in
the newer looks, whose sliders have none.

```nim
proc progress*(value: float; w = 0; showText = true)
```

A progress bar, `value` from 0.0 to 1.0, with the percentage.

## rangeSlider

A track bar with two thumbs: a range from `lo` to `hi`. Drag either, or the band between them to move both.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![rangeSlider, normal](../controls/rangeslider-normal.png) | ![rangeSlider, touch screen](../controls/rangeslider-touch-screen.png) | ![rangeSlider, dark scheme](../controls/rangeslider-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![rangeSlider, keyboard focus](../controls/rangeslider-keyboard-focus.png) |

```nim
var priceLo = 120
var priceHi = 380

rangeSlider(priceLo, priceHi, 0, 500)
```

**API**

```nim
proc rangeSlider*(lo, hi: var int; minV, maxV: int; w = 0; ticks = -1;
                  enabled = true): bool {.discardable.}
```

A track bar with two thumbs, `lo` and `hi` (`minV <= lo <= hi <=
maxV`): drag either (the nearer is taken), or the band between them
to move both. Keys: Tab stops at each end, the left first; the arrows
move the focused one (Shift+arrows the other). True when either
changed. `ticks`: the marks under it, as `slider`'s.

## popupSlider

A number box with a slider that drops from its arrow, as a tool's options bar has for Opacity: type the number, or press the arrow and drag.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![popupSlider, normal](../controls/popupslider-normal.png) | ![popupSlider, touch screen](../controls/popupslider-touch-screen.png) | ![popupSlider, dark scheme](../controls/popupslider-dark-scheme.png) |

More states:

| Clicked / open |
|---|
| ![popupSlider, clicked / open](../controls/popupslider-clicked-open.png) |

```nim
var opacity = 80

row:
  label "Opacity:"
  popupSlider(opacity, 0, 100, w = 60)
```

**API**

```nim
proc popupSlider*(v: var int; lo, hi: int; w = 0; unit = "%";
                  enabled = true): bool {.discardable.}
```

A number box with a slider that drops down from its arrow, as a tool's
options bar has for Opacity, Flow or Tolerance: type the number (or a sum); or
press the arrow and drag (letting go closes it); or click the arrow,
then click or drag on the slider (Enter, Esc or a click outside close
it). Up / Down and the wheel step it when it has the focus; F4 or
Alt+Down drop the slider from the keyboard (Left / Right move it).

## knob

A round knob (a volume, a balance): drag up or right to turn it up; the wheel and the arrows too. Its value shows under it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![knob, normal](../controls/knob-normal.png) | ![knob, touch screen](../controls/knob-touch-screen.png) | ![knob, dark scheme](../controls/knob-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![knob, keyboard focus](../controls/knob-keyboard-focus.png) |

```nim
var knobVolume = 65
var knobBass = 30

row:
  knob(knobVolume, 0, 100, size = 56, label = "Vol")
  knob(knobBass, 0, 100, size = 56, label = "Bass")
```

**API**

```nim
proc knob*(v: var int; lo, hi: int; size = 0; label = ""; enabled = true;
           usual = low(int)): bool {.discardable.}
```

A round knob (a volume, a pan): drag up or right to turn it up, the
wheel and the arrow keys too; its value under it. `usual` (0.99.52): what two quick presses on it
bring back (a pan's middle).

## datePicker

A date field with a calendar that drops down (Alt+Down or F4). Type the date, or pick it.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![datePicker, normal](../controls/datepicker-normal.png) | ![datePicker, touch screen](../controls/datepicker-touch-screen.png) | ![datePicker, dark scheme](../controls/datepicker-dark-scheme.png) |

More states:

| Keyboard focus | Clicked / open | Disabled |
|---|---|---|
| ![datePicker, keyboard focus](../controls/datepicker-keyboard-focus.png) | ![datePicker, clicked / open](../controls/datepicker-clicked-open.png) | ![datePicker, disabled](../controls/datepicker-disabled.png) |

```nim
var day = date(2026, 10, 27)

datePicker(day)
```

**API**

```nim
proc datePicker*(d: var Date; w = 0; enabled = true): bool {.discardable.}
```

A date field (typed in `dateStyle`) with a drop-down calendar (its
button, Enter, Alt+Down or F4; F4, Alt+Up or Esc close it). With the
focus, Up / Down move a day and Page Up / Page Down a month.

## calendar

A month to pick a day from: the arrows move the day, Page Up and Page Down the month. `calendarSize()` tells how big it is at the sizes now -- a finger's cells are wider --, for a pane to hold it whole.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![calendar, normal](../controls/calendar-normal.png) | ![calendar, touch screen](../controls/calendar-touch-screen.png) | ![calendar, dark scheme](../controls/calendar-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![calendar, keyboard focus](../controls/calendar-keyboard-focus.png) |

```nim
var calDay = date(2026, 10, 27)

calendar(calDay)
```

**API**

```nim
proc calendar*(d: var Date; enabled = true; months = 1; minDate = Date(); maxDate = Date();
               noWeekends = false; disabled: proc (d: Date): bool = nil): bool {.discardable.}
```

A month calendar bound to `d`: click or tap a day; the arrows move a
day or a week, Page Up / Page Down a month, Home / End the first /
last day; the wheel and the < > buttons show other months.

(0.99.35) `months`: that many side by side (`calendarSize(months)` says how wide). Days that
cannot be picked -- before `minDate`, after `maxDate`, Saturdays and Sundays with `noWeekends`,
those `disabled(day)` says -- are struck through; the arrows pass over them. The title,
clicked, shows the year's twelve months to choose from, clicked again a dozen years (the
arrows then a year, a dozen; Esc back).

```nim
proc calendarSize*(months = 1): tuple[w, h, cw, ch: int]
```

How big `calendar` is -- its width and height, a day's cell's -- at the sizes now (a finger's
cells wider): for a pane that is to hold it whole. (0.99.35) `months`: that many side by side.

## calendar: months side by side, days that cannot be picked

`months`: two or three side by side (`calendarSize(months)`). Days that cannot be picked -- before `minDate`, after `maxDate`, weekends with `noWeekends`, those `disabled(day)` says -- struck through, the arrows passing over them. Its title, clicked, shows the year's months, then a dozen years (0.99.35).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![calendar: months side by side, days that cannot be picked, normal](../controls/calendarmonths-normal.png) | ![calendar: months side by side, days that cannot be picked, touch screen](../controls/calendarmonths-touch-screen.png) | ![calendar: months side by side, days that cannot be picked, dark scheme](../controls/calendarmonths-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![calendar: months side by side, days that cannot be picked, keyboard focus](../controls/calendarmonths-keyboard-focus.png) |

```nim
var calDay2 = date(2026, 2, 17)

calendar(calDay2, months = 2, minDate = date(2026, 2, 8),
         noWeekends = true, disabled = proc (d: Date): bool =
  d.month == 3 and d.day == 4)
```

**API**

```nim
proc calendar*(d: var Date; enabled = true; months = 1; minDate = Date(); maxDate = Date();
               noWeekends = false; disabled: proc (d: Date): bool = nil): bool {.discardable.}
```

A month calendar bound to `d`: click or tap a day; the arrows move a
day or a week, Page Up / Page Down a month, Home / End the first /
last day; the wheel and the < > buttons show other months.

(0.99.35) `months`: that many side by side (`calendarSize(months)` says how wide). Days that
cannot be picked -- before `minDate`, after `maxDate`, Saturdays and Sundays with `noWeekends`,
those `disabled(day)` says -- are struck through; the arrows pass over them. The title,
clicked, shows the year's twelve months to choose from, clicked again a dozen years (the
arrows then a year, a dozen; Esc back).

```nim
proc calendarSize*(months = 1): tuple[w, h, cw, ch: int]
```

How big `calendar` is -- its width and height, a day's cell's -- at the sizes now (a finger's
cells wider): for a pane that is to hold it whole. (0.99.35) `months`: that many side by side.

## dateRange, presetRange

From and to, with the ranges people ask for most (This month, Last year...) in a list.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![dateRange, presetRange, normal](../controls/daterange-normal.png) | ![dateRange, presetRange, touch screen](../controls/daterange-touch-screen.png) | ![dateRange, presetRange, dark scheme](../controls/daterange-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![dateRange, presetRange, keyboard focus](../controls/daterange-keyboard-focus.png) |

```nim
var fromDay = date(2026, 10, 1)
var toDay = date(2026, 10, 31)

dateRange(fromDay, toDay)
```

**API**

```nim
proc dateRange*(a, b: var Date; presets = true; key = ""): bool {.discardable.}
```

From and to dates (each with its drop-down calendar) and, with
`presets`, a list of periods (Today, This month, Last year...) that
sets both; it shows the period the dates make, else "Custom". The
"to" date is never before the "from" one. True when they changed.

```nim
proc presetRange*(p: RangePreset; day = today()): tuple[a, b: Date]
```

The first and last day of the period `p` around `day` (weeks start on
`firstWeekday`).

## timePicker

Hours and minutes, each with its spin arrows.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![timePicker, normal](../controls/timepicker-normal.png) | ![timePicker, touch screen](../controls/timepicker-touch-screen.png) | ![timePicker, dark scheme](../controls/timepicker-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![timePicker, keyboard focus](../controls/timepicker-keyboard-focus.png) | ![timePicker, disabled](../controls/timepicker-disabled.png) |

```nim
var hh = 9
var mm = 30

timePicker(hh, mm)
```

**API**

```nim
proc timePicker*(h, m: var int; enabled = true): bool {.discardable.}
```

Hours (0..23) and minutes as two spin boxes.

## colorPicker

The 48 basic colors of the 3.1 Color dialog, a preview and a box for "#RRGGBB".

| Normal | Dark scheme |
|---|---|
| ![colorPicker, normal](../controls/colorpicker-normal.png) | ![colorPicker, dark scheme](../controls/colorpicker-dark-scheme.png) |

More states:

| Keyboard focus | Disabled |
|---|---|
| ![colorPicker, keyboard focus](../controls/colorpicker-keyboard-focus.png) | ![colorPicker, disabled](../controls/colorpicker-disabled.png) |

```nim
var pick = color(0, 128, 128)

colorPicker(pick)
```

**API**

```nim
proc colorPicker*(c: var Color; enabled = true): bool {.discardable.}
```

The 48 basic colors of the 3.1 color dialog to pick from (a click, a
tap, or the arrow keys with the focus), a preview and a "#RRGGBB" box
to type any color in. True when `c` changed.

```nim
proc hexOf*(c: Color): string
```

"#RRGGBB" of `c`.

```nim
proc parseHexColor*(s: string; c: var Color): bool
```

"#RRGGBB" or "RRGGBB" (or "#RGB") into `c`.

## colorWell and the Color dialog

A swatch of a color: a click opens the Color dialog -- the basic and custom colors, the spectrum, Hue, Sat, Lum, Red, Green, Blue and "#RRGGBB". OK sets the color. The pictures show the dialog after a click.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![colorWell and the Color dialog, normal](../controls/colorwell-normal.png) | ![colorWell and the Color dialog, touch screen](../controls/colorwell-touch-screen.png) | ![colorWell and the Color dialog, dark scheme](../controls/colorwell-dark-scheme.png) |

```nim
var wellColor = color(30, 120, 200)

row:
  label "Color:"
  colorWell(wellColor, "label-color", w = 60)
```

**API**

```nim
proc colorWell*(c: var Color; key: string; w = 0; title = "Color"; enabled = true;
                alpha = false): bool {.discardable.}
```

A swatch of `c` in a sunken frame: a click (Enter, Space) opens the
Color dialog -- the basic and custom colors, the spectrum, Hue / Sat /
Lum, Red / Green / Blue, "#RRGGBB" -- and OK sets `c` (true then).
Use one wherever a color is chosen; `key` tells the wells apart.
`alpha`: its opacity too (Opacity, Transparent, Opaque; the swatch over a
checkerboard): for a color that may be see-through -- a fill, a
gradient's stop, a card behind something.

```nim
var fill = color(40, 110, 220, 128)        # half see-through
colorWell(fill, "fill", alpha = true)
```

```nim
proc openColorDialog*(key: string; c: Color; title = "Color"; alpha = false)
```

Opens the Color dialog for `key` at color `c`; `colorDialogResult(key)`
gives the color chosen (`colorWell` does both). `alpha`: its opacity too, to
Transparent (the color chosen keeps it; else it is opaque).

```nim
proc checkedFill*(r: Rect; c: Color)
```

`c` filling `r` over a checkerboard where it is see-through (a color with its opacity).

```nim
proc colorDialogResult*(key: string; c: var Color): bool
```

True once, after OK in the Color dialog opened for `key`: `c` is set.

```nim
proc storeCustomColors*(s: var Settings)
```

The custom colors into the settings (`restoreCustomColors` reads them).

```nim
proc restoreCustomColors*(s: Settings)
```

The custom colors as `storeCustomColors` kept them.

---

[The guide](../controls.md) · Before: [Text input](text-input.md) · Next: [Lists and data](lists-and-data.md)
