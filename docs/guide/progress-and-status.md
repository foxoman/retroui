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

What just happened, said for a moment: an icon, a title, the message. In Classic Windows 95's balloon, pale yellow with its tail; in the newer looks a card at the foot of the window, or a phone's banner. It goes away by itself. The pictures show it after the button was clicked.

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

What just happened, said over the window for a moment: an optional
icon, a bold `title`, the message. It goes away by itself (or when
clicked), and a screen reader says it. Drawn as the look's: Windows 95's
balloon in Classic -- pale yellow, a tail pointing at the corner --, a
phone's banner from the top in Glass and Gloss, and (0.99.62) a card that
rises at the foot of the window in the newer looks: in the middle on a
touch screen, at the corner on a computer, over a `bottomNav`.

```nim
proc hideToast*()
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

A large glyph and a message where a list has nothing ("This folder is
empty", "No results"); `h` -1: the room left. In 3.1's sunken box in Classic; on the page
itself, no box, in the newer looks (0.99.49, Jamra: a white box with square corners in all of them).

```nim
proc busyState*(msg: string; h = -1)
```

Busy dots and a message ("Loading...") where a list will be: in a box in Classic, on the page in the
newer looks (0.99.49).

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
    spin(zoomPct, 10, 400, w = dp(70))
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

## statusDot, statusPill

A state by its color (0.99.44): `statusDot` a dot and its word -- "Online", "Offline" --, breathing while `stWorking`; `statusPill` the state in a small pill, its color's pale one behind it, a line of it round it, a dot or a glyph in it. `StatusTone`: neutral, info, good, warning, bad, working.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![statusDot, statusPill, normal](../controls/statuspill-normal.png) | ![statusDot, statusPill, touch screen](../controls/statuspill-touch-screen.png) | ![statusDot, statusPill, dark scheme](../controls/statuspill-dark-scheme.png) |

```nim
row:
  statusDot("Online", stGood)
  statusDot("Away", stWarn)
  statusDot("Offline", stNeutral)
row:
  statusPill("Step 2/5", stInfo)
  statusPill("Released", stGood, nfCheck)
  statusPill("Failed", stBad, nfTimes)
```

**API**

```nim
proc statusDot*(s: string; tone = stGood)
```

(0.99.44) A dot of the state's color and its word -- "Online", "Busy", "Offline" --; while
working (`stWorking`) the dot breathes.

```nim
proc statusPill*(s: string; tone = stInfo; glyph = "")
```

(0.99.44) A state in a small pill -- "Step 2/5", "Failed", "Released" --: its color's pale one
behind it, a line of it round it, a dot (or `glyph`: `nfCheck`, `nfTimes`) and the words in it.
In Classic a square label, white in a black line.

## stepTrack

The steps of a task, each in its state (0.99.44) -- a release's install, build, test, scan, deploy --: waiting a ring, at work a ring going round, done a pale green one with a tick, failed a pale red one with a cross, skipped a dash; the line between two the color of the one before it. Under each its name and its note (its time) in mono. The step clicked (one done or failed), -1 none.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![stepTrack, normal](../controls/steptrack-normal.png) | ![stepTrack, touch screen](../controls/steptrack-touch-screen.png) | ![stepTrack, dark scheme](../controls/steptrack-dark-scheme.png) |

```nim
stepTrack(["Install", "Build", "Test", "Scan", "Deploy"],
          [ssDone, ssDone, ssFailed, ssSkipped, ssWaiting],
          ["15.0s", "42.3s", "8.1s", "", ""])
```

**API**

```nim
proc stepTrack*(steps: openArray[string]; states: openArray[StepState]; notes: openArray[string] = [];
                key = ""): int {.discardable.}
```

(0.99.44) The steps of a task -- a release's install, build, test, scan, deploy -- each in its
state: waiting a ring, at work a ring going round, done a pale green one with a tick, failed a
pale red one with a cross, skipped a dash; the line between two the color of the one before
it. Under each its name, and its note (its time: "15.0s"), in mono. The step clicked (one done
or failed), -1 none.

---

[The guide](../controls.md) · Before: [Lists and data](lists-and-data.md) · Next: [Containers](containers.md)
