# Choices

[The guide](../controls.md) · Before: [Buttons](buttons.md) · Next: [Text input](text-input.md)

## checkbox

A yes or no, bound to a `bool`: the 3.1 box with its X. True when it flips.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![checkbox, normal](../controls/checkbox-normal.png) | ![checkbox, touch screen](../controls/checkbox-touch-screen.png) | ![checkbox, dark scheme](../controls/checkbox-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![checkbox, keyboard focus](../controls/checkbox-keyboard-focus.png) | ![checkbox, pressed](../controls/checkbox-pressed.png) | ![checkbox, disabled](../controls/checkbox-disabled.png) |

```nim
var autoSave = true
var backups = false

checkbox("&Auto save", autoSave)
checkbox("Keep &backups", backups)
```

**API**

```nim
proc checkbox*(b: Rect; checked, down, enabled: bool; hot = false; mixed = false; mark = -1.0)
```

The square of a check box (pixel exact at 100%, drawn smooth when
scaled). (Glass: rounded; ticked, the highlight with a white check mark.) `hot`: under
the mouse -- the newer looks light it (3.1 did not). `mixed`: neither on nor off (things
chosen together that differ): 3.1 fills the square with a gray check of dots, the newer
looks put a dash in it. `mark`, 0..1: how far the phone looks' tick is in, as it comes or
goes (`checkbox` moves it, 0.93); -1: as `checked` says.

```nim
proc checkbox*(label: string; v: var bool; enabled = true): bool {.discardable.}
```

A check box bound to `v`; true when toggled.

```nim
proc checkbox*(label: string; v: var CheckState; enabled = true): bool {.discardable.}
```

A check box of three states bound to `v`: `csMixed` shows what is chosen together
differs. Clicked (or Space) it goes on, then off; a box that was mixed goes back to mixed
after off, so what was there can be kept -- as the guide asks. True when it changed.

## checkbox of three states, mixedOf

A check box bound to a `CheckState`: `csMixed` shows that what is chosen together differs (some bold, some not) -- 3.1 fills it with gray dots, the newer looks put a dash in it. Clicked it goes on, then off, and back to mixed when it began mixed. `mixedOf` gives the state of several values.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![checkbox of three states, mixedOf, normal](../controls/checkbox3-normal.png) | ![checkbox of three states, mixedOf, touch screen](../controls/checkbox3-touch-screen.png) | ![checkbox of three states, mixedOf, dark scheme](../controls/checkbox3-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![checkbox of three states, mixedOf, keyboard focus](../controls/checkbox3-keyboard-focus.png) | ![checkbox of three states, mixedOf, pressed](../controls/checkbox3-pressed.png) | ![checkbox of three states, mixedOf, disabled](../controls/checkbox3-disabled.png) |

```nim
var boldState = csMixed
var italicState = mixedOf([false, false])

checkbox("&Bold", boldState)
checkbox("&Italic", italicState)
```

**API**

```nim
proc checkbox*(b: Rect; checked, down, enabled: bool; hot = false; mixed = false; mark = -1.0)
```

The square of a check box (pixel exact at 100%, drawn smooth when
scaled). (Glass: rounded; ticked, the highlight with a white check mark.) `hot`: under
the mouse -- the newer looks light it (3.1 did not). `mixed`: neither on nor off (things
chosen together that differ): 3.1 fills the square with a gray check of dots, the newer
looks put a dash in it. `mark`, 0..1: how far the phone looks' tick is in, as it comes or
goes (`checkbox` moves it, 0.93); -1: as `checked` says.

```nim
proc checkbox*(label: string; v: var bool; enabled = true): bool {.discardable.}
```

A check box bound to `v`; true when toggled.

```nim
proc checkbox*(label: string; v: var CheckState; enabled = true): bool {.discardable.}
```

A check box of three states bound to `v`: `csMixed` shows what is chosen together
differs. Clicked (or Space) it goes on, then off; a box that was mixed goes back to mixed
after off, so what was there can be kept -- as the guide asks. True when it changed.

```nim
proc mixedOf*(values: openArray[bool]): CheckState
```

The state a three-state box shows for `values` chosen together: on when all are, off
when none, mixed otherwise (`csOff` for none at all).

## radio

One of several: each radio button sets the `int` to its value when clicked.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![radio, normal](../controls/radio-normal.png) | ![radio, touch screen](../controls/radio-touch-screen.png) | ![radio, dark scheme](../controls/radio-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![radio, keyboard focus](../controls/radio-keyboard-focus.png) | ![radio, pressed](../controls/radio-pressed.png) | ![radio, disabled](../controls/radio-disabled.png) |

```nim
var size = 1

radio("&Small", size, 0)
radio("&Medium", size, 1)
radio("&Large", size, 2)
```

**API**

```nim
proc radio*(label: string; v: var int; value: int;
            enabled = true; boxed = false): bool {.discardable.}
```

One option of a group: selected when `v == value`; true when chosen.
The options sharing `v` are a group: the arrow keys move the choice
(and the focus) between them, as in 3.1. `boxed`: an option button --
the option in a box of its own as wide as its cell, all of it taking
the click, the chosen one tinted with the highlight.

## toggle (a switch)

An on/off switch in the manner of 3.1's slide switches. Click, tap or slide it; Space, Left and Right with the focus. `switchAt` is its behavior at a place of your own.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![toggle (a switch), normal](../controls/toggle-normal.png) | ![toggle (a switch), touch screen](../controls/toggle-touch-screen.png) | ![toggle (a switch), dark scheme](../controls/toggle-dark-scheme.png) |

More states:

| Keyboard focus | Pressed | Disabled |
|---|---|---|
| ![toggle (a switch), keyboard focus](../controls/toggle-keyboard-focus.png) | ![toggle (a switch), pressed](../controls/toggle-pressed.png) | ![toggle (a switch), disabled](../controls/toggle-disabled.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![toggle (a switch): Gloss](../controls/toggle-gloss.png) | ![toggle (a switch): Glass](../controls/toggle-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![toggle (a switch): Gloss, dark](../controls/toggle-gloss-dark.png) | ![toggle (a switch): Harmony](../controls/toggle-harmony.png) |

```nim
var wifi = true

toggle("&Wi-Fi", wifi)
```

**API**

```nim
proc toggle*(label: string; v: var bool; enabled = true): bool {.discardable.}
```

An on/off slide switch with a label; true when flipped. Click, tap or
slide it; Space, Left and Right with the focus; Alt + its letter.

```nim
proc switchAt*(id: Id; track: Rect; v: var bool; hit: var Hit;
               enabled = true): bool
```

The behavior of a slide switch at `track` (`hit`: the interaction of
the widget it is part of, which may be bigger): a click or a tap flips
it, the thumb can be slid with the mouse or a finger, Space flips it,
Left / Right turn it off / on. Draws it; true when it changed.

```nim
proc switchSize*(): tuple[w, h: int]
```

The size of a switch's slot (bigger on touch screens).
(Gloss: wider, room for its ON and OFF)

## chips

Words to turn on and off (filters), each with its x when `closable`: `ev.clicked` and `ev.closed` say which.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![chips, normal](../controls/chips-normal.png) | ![chips, touch screen](../controls/chips-touch-screen.png) | ![chips, dark scheme](../controls/chips-dark-scheme.png) |

More states:

| Keyboard focus | Mouse over |
|---|---|
| ![chips, keyboard focus](../controls/chips-keyboard-focus.png) | ![chips, mouse over](../controls/chips-mouse-over.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![chips: Gloss](../controls/chips-gloss.png) | ![chips: Glass](../controls/chips-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![chips: Gloss, dark](../controls/chips-gloss-dark.png) | ![chips: Harmony](../controls/chips-harmony.png) |

```nim
var tags = @["nim", "retro", "ui"]
var tagOn = @[true, false, false]

let ev = chips(tags, tagOn, closable = true)
if ev.clicked >= 0:
  tagOn[ev.clicked] = not tagOn[ev.clicked]
```

**API**

```nim
proc chips*(items: openArray[string]; selected: openArray[bool] = [];
            closable = false; enabled = true): ChipEvent {.discardable.}
```

Rounded tags in a row that wraps: filters, labels, recipients. One
stop for Tab: Left / Right move between them, Space or Enter clicks
one, Delete closes it (`closable`).

## tagInput

Tags as chips and a box to type the next one: Enter, a comma or Tab adds it, Backspace in the empty box takes the last one off.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![tagInput, normal](../controls/taginput-normal.png) | ![tagInput, touch screen](../controls/taginput-touch-screen.png) | ![tagInput, dark scheme](../controls/taginput-dark-scheme.png) |

```nim
var tagList = @["invoice", "paid"]
var tagText = ""

tagInput(tagList, tagText)
```

**API**

```nim
proc tagInput*(tags: var seq[string]; text: var string; w = 0; enabled = true;
               placeholder = "Add a tag"): bool {.discardable.}
```

Tags as chips (each with its ×) and a box to type the next: Enter, a
comma or Tab adds it, Backspace in the empty box takes the last off.
True when the tags changed.

## rating

Stars, one to five: click one, or use the arrows.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![rating, normal](../controls/rating-normal.png) | ![rating, touch screen](../controls/rating-touch-screen.png) | ![rating, dark scheme](../controls/rating-dark-scheme.png) |

More states:

| Keyboard focus | Mouse over | Pressed | Disabled |
|---|---|---|---|
| ![rating, keyboard focus](../controls/rating-keyboard-focus.png) | ![rating, mouse over](../controls/rating-mouse-over.png) | ![rating, pressed](../controls/rating-pressed.png) | ![rating, disabled](../controls/rating-disabled.png) |

```nim
var stars = 3

rating(stars)
```

**API**

```nim
proc rating*(v: var int; stars = 5; enabled = true): bool {.discardable.}
```

Stars to click or tap, 0..`stars`; clicking the current one clears it.
With the focus: Left / Right one star less / more, Home none, End all.

---

[The guide](../controls.md) · Before: [Buttons](buttons.md) · Next: [Text input](text-input.md)
