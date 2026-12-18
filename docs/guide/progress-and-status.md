# Progress and status

[The guide](../controls.md) · Before: [Lists and data](lists-and-data.md) · Next: [Containers](containers.md)

## progressRing, spinner, sparkline, usageBar

A ring of progress, a busy spinner, a small line of numbers, and a bar of how full something is.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![progressRing, spinner, sparkline, usageBar, normal](../controls/status-normal.png) | ![progressRing, spinner, sparkline, usageBar, touch screen](../controls/status-touch-screen.png) | ![progressRing, spinner, sparkline, usageBar, dark scheme](../controls/status-dark-scheme.png) |

```nim
row:
  progressRing(0.62)
  spinner()
  col:
    sparkline([3.0, 5, 4, 7, 6, 9, 8, 11], w = 140, h = 30)
    usageBar(62, 100, w = 140)
```

**API**

```nim
proc progressRing*(value: float; size = 0; color = Color(); showText = true)
```

A round progress indicator, `value` from 0.0 to 1.0.

```nim
proc spinner*(size = 0; color = Color())
```

A busy indicator: dots going round (animates by itself) -- Glass and Gloss: spokes, the
light going round them; Harmony (0.99.32): an arc of the accent going round. A screen
reader reads it as "Busy". (0.99.36) It turns by the time alone (`timedPart`): between the
app's frames the kit draws only it again, and the app's code runs four times a second while
it turns.

```nim
proc sparkline*(values: openArray[float]; w = 0; h = 0; color = Color();
                fillUnder = true)
```

A tiny line chart without axes, for a trend next to a number.

```nim
proc usageBar*(used, total: int64; w = 0; h = 0)
```

How full something is (a drive): a bar, red when over 90%.

## banner

A message across the page, with its buttons (the index clicked, or 0 for its x).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![banner, normal](../controls/banner-normal.png) | ![banner, touch screen](../controls/banner-touch-screen.png) | ![banner, dark scheme](../controls/banner-dark-scheme.png) |

More states:

| Mouse over |
|---|
| ![banner, mouse over](../controls/banner-mouse-over.png) |

```nim
discard banner("A new version is ready.", bkInfo, ["Update"])
discard banner("Low on storage: 300 MB left.", bkWarning, closable = false)
```

**API**

```nim
proc banner*(msg: string; kind = bkInfo; actions: openArray[string] = [];
             closable = true): int
```

A colored strip with an icon, a message and buttons ("Update", "Undo"):
the button clicked (1-based), 0 when closed with its x, -1 if none.

## toast

A balloon in the style of Windows 95 and 98: pale yellow, with its tail, an icon and a title. It goes away by itself. The pictures show it after the button was clicked.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![toast, normal](../controls/toast-normal.png) | ![toast, touch screen](../controls/toast-touch-screen.png) | ![toast, dark scheme](../controls/toast-dark-scheme.png) |

```nim
if button("&Save"):
  toast("Saved \"Budget.csv\" to Documents.", glyph = pxCheck, title = "Ledger")
```

**API**

```nim
proc toast*(msg: string; ms = 3500; glyph = ""; title = "")
```

A notification in the style of the Windows 95 / 98 balloons: pale
yellow, a black border, a tail pointing at the corner, an optional
icon and bold `title`. It goes away by itself (or when clicked).

```nim
proc dismissToast*()
```

Closes the balloon (`toast`) now.

```nim
proc toastShown*(): bool
```

A balloon (`toast`) is on screen.

```nim
proc toastArea*(): Rect
```

Where the balloon was drawn last (empty before the first one).

## showSnackbar, snackbar

A bar at the bottom that says what was just done, with one action: the Undo of today's apps. `showSnackbar` asks for it; `snackbar()`, once a frame, draws it and is true when its action is clicked.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![showSnackbar, snackbar, normal](../controls/snackbar-normal.png) | ![showSnackbar, snackbar, touch screen](../controls/snackbar-touch-screen.png) | ![showSnackbar, snackbar, dark scheme](../controls/snackbar-dark-scheme.png) |

```nim
if button("&Delete 3 messages"):
  showSnackbar("3 messages deleted")
if snackbar():
  discard
```

**API**

```nim
proc showSnackbar*(msg: string; action = "Undo"; ms = 8000)
```

Shows a bar at the bottom of the window saying what was just done
("3 messages deleted") with one action (`action`, "" none) for `ms`
milliseconds: the Undo of today's apps. `snackbar` draws it and says
when the action was clicked.

```nim
proc snackbar*(): bool
```

Draws the bar `showSnackbar` asked for (call it once a frame, after the
window's content); true the frame its action is clicked (or Ctrl+Z
pressed and no text box took it), which also takes the bar away.

```nim
proc hideSnackbar*()
```

Takes the bar (`showSnackbar`) away now.

```nim
proc snackbarShown*(): bool
```

The bar (`showSnackbar`) is on screen.

## led, pill

A small light, lit or dark, with its label; and a word in a colored tag ("Paid", "Overdue").

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![led, pill, normal](../controls/ledpill-normal.png) | ![led, pill, touch screen](../controls/ledpill-touch-screen.png) | ![led, pill, dark scheme](../controls/ledpill-dark-scheme.png) |

```nim
row:
  led(true, "Online")
  led(false, "Syncing", color(255, 160, 0))
  pill("Paid", color(0, 140, 0))
  pill("Overdue", color(200, 0, 0))
```

**API**

```nim
proc led*(on: bool; label = ""; c = Color())
```

A small light: lit (in `c`, green when not given) or dark, with a label.

```nim
proc pill*(text: string; c = Color(); glyph = "")
```

A short word in a colored, rounded tag ("Paid", "Overdue", "New").
`glyph`: an icon before the word (`pill("Healthy range", goodColor(),
nfCheck)`). In the Glass and Gloss looks a capsule (0.88).

## timeline

Events down a line: the time, a dot (the current one filled), a title and a line of detail.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![timeline, normal](../controls/timeline-normal.png) | ![timeline, touch screen](../controls/timeline-touch-screen.png) | ![timeline, dark scheme](../controls/timeline-dark-scheme.png) |

```nim
timeline([("09:00", "Order placed", "Al Noor Trading"),
          ("11:30", "Packed", ""), ("14:10", "Shipped", "by courier")],
         current = 1)
```

**API**

```nim
proc timeline*(items: openArray[tuple[time, title, detail: string]]; current = -1)
```

Events down a line: their time, a dot (the `current` one filled), the
title and a line of detail. (0.99.34) In Glass, Gloss and Harmony the dots are round.

## emptyState, busyState

What a list shows when it has nothing (an icon, a line, what to do), and while it is loading.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![emptyState, busyState, normal](../controls/emptystate-normal.png) | ![emptyState, busyState, touch screen](../controls/emptystate-touch-screen.png) | ![emptyState, busyState, dark scheme](../controls/emptystate-dark-scheme.png) |

```nim
row([-1, -1]):
  emptyState(pxInbox, "No messages", 100)
  busyState("Loading...", 100)
```

**API**

```nim
proc emptyState*(glyph, msg: string; h = -1; detail = "")
```

A framed area with a large glyph and a message ("This folder is
empty", "No results"); `h` -1: the room left.

```nim
proc busyState*(msg: string; h = -1)
```

A framed area with busy dots and a message ("Loading...").

## statusbar

The bar at the bottom of the window, of texts: the first takes the spare room. Content above it can fill down to it (`rows = -1`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![statusbar, normal](../controls/statusbar-normal.png) | ![statusbar, touch screen](../controls/statusbar-touch-screen.png) | ![statusbar, dark scheme](../controls/statusbar-dark-scheme.png) |

```nim
statusbar("Ready", "NUM", "12:30")
```

**API**

```nim
proc statusbar*(parts: varargs[string])
```

The status bar at the bottom of the window: the first part takes the
spare room. Content above it can fill down to it (`rows = -1`).

## statusRow, statusSep

A status bar with controls in it (a zoom field, a menu arrow, texts), its parts parted by `statusSep`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![statusRow, statusSep, normal](../controls/statusrow-normal.png) | ![statusRow, statusSep, touch screen](../controls/statusrow-touch-screen.png) | ![statusRow, statusSep, dark scheme](../controls/statusrow-dark-scheme.png) |

```nim
var zoomPct = 100

statusRow:
  row:
    label "Page 3 of 12"
    statusSep()
    label "Zoom:"
    spin(zoomPct, 10, 400, w = 70)
```

**API**

```nim
template statusRow*(body: untyped)
```

A status bar with controls in it (an editable zoom field, a menu
arrow, texts), laid out by `body` -- usually one `row`. Separate the
parts with `statusSep`. (`statusbar` is the one of texts only.)

```nim
proc statusSep*()
```

The etched line between two parts of a status bar.

---

[The guide](../controls.md) · Before: [Lists and data](lists-and-data.md) · Next: [Containers](containers.md)
