# Planning and dashboards

[The guide](../controls.md) · Before: [Charts](charts.md) · Next: [Maps and 3D](maps-and-3d.md)

What a project, sales or service app shows its work with. They take the
mouse, the keyboard and fingers, and draw only what is in view, so
thousands of tasks or cards stay quick.

## kpiTile, statCard, kpiRow

The numbers of a dashboard: a value with its change (green or red), a target and a sparkline; `kpiRow` wraps them to the width.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![kpiTile, statCard, kpiRow, normal](../controls/kpi-normal.png) | ![kpiTile, statCard, kpiRow, touch screen](../controls/kpi-touch-screen.png) | ![kpiTile, statCard, kpiRow, dark scheme](../controls/kpi-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![kpiTile, statCard, kpiRow, keyboard focus](../controls/kpi-keyboard-focus.png) |

```nim
kpiRow:
  kpiTile("Revenue", "OMR 84,120", 0.125, "vs last month",
          trend = [3.0, 4, 3.5, 5, 6, 5.5, 7], target = 0.68)
  kpiTile("Complaints", "12", -0.2, "vs last month", lowerIsBetter = true,
          color = color(219, 68, 55))
  statCard(pxUser, "Guests", "214", "38 arriving today", color(15, 157, 88))
```

**API**

```nim
proc kpiTile*(label, value: string; delta = NaN; deltaNote = "";
              lowerIsBetter = false; trend: openArray[float] = [];
              target = NaN; color = Color(); w = 0): bool {.discardable.}
```

A number of a dashboard: what it is, the value (big), how it moved
(`delta` a fraction: 0.125 shows "▲ 12.5 %", green when that is good,
red when it is not -- costs and complaints are better lower:
`lowerIsBetter`), with a `deltaNote` ("vs last month"), the `trend`
drawn small and how much of a `target` is reached (0..1). `w`: its width
(0: the room there is; see `kpiRow`). True when clicked (or Enter),
to show what is behind the number.

```nim
proc statCard*(glyph, label, value: string; detail = ""; color = Color();
               w = 0): bool {.discardable.}
```

A tile with an icon (a pixel icon or an icon-font glyph) beside a
label, a value and a line of detail ("12 new today"). True when clicked.

```nim
template kpiRow*(minW: int; body: untyped)
```

Tiles side by side, as many as fit (each at least `minW` design pixels
wide), wrapping onto more lines on phones.

```nim
template kpiRow*(body: untyped)
```

Tiles side by side, as many as fit, wrapping onto more lines on phones.

## kanbanBoard

Lanes of cards: drag a card to another lane (a finger: hold, then move), or Ctrl and the arrows; Enter opens it. A lane can have a work limit.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![kanbanBoard, normal](../controls/kanban-normal.png) | ![kanbanBoard, touch screen](../controls/kanban-touch-screen.png) | ![kanbanBoard, dark scheme](../controls/kanban-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![kanbanBoard, keyboard focus](../controls/kanban-keyboard-focus.png) |

```nim
var kanbanLanes = @[KanbanLane(title: "To do", cards: @[KanbanCard(
    title: "Price list", detail: "For the new menu", tag: color(219, 68, 55),
    who: "Sultan Al-Said", due: date(2026, 10, 30)),
    KanbanCard(title: "Staff rota", who: "Amal Z")]), KanbanLane(title: "Doing",
    limit: 2, cards: @[KanbanCard(title: "Pool repair",
                                  detail: "Pump and filter",
                                  tag: color(66, 133, 244))]), KanbanLane(
    title: "Done", cards: @[KanbanCard(title: "Fire drill")])]
var kanbanSel: KanbanPos = (0, 0)

kanbanBoard(kanbanLanes, kanbanSel)
```

**API**

```nim
proc kanbanBoard*(lanes: var seq[KanbanLane]; sel: var KanbanPos; height = -1;
                  key = ""): KanbanEvent {.discardable.}
```

A board of `lanes` side by side, each a list of cards, for work that
moves through stages (To do, Doing, Done). Drag a card to another place
or lane (a finger: hold it, then move); Ctrl + the arrows move the
chosen card too. The arrows choose, Enter or a double click opens
(`opened`), "+ Add card" (or Insert) asks for a new card (`added`).
Lanes over their `limit` show their count in red. Lanes scroll on their
own, the board sideways when they do not fit (a phone shows about one
and a half). `height` in pixels (-1: the room left).

## ganttView

Tasks on a day, week or month scale, with weekends and today marked, parts that fold and links between tasks. Drag a bar to move it, its ends to change its dates.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![ganttView, normal](../controls/gantt-normal.png) | ![ganttView, touch screen](../controls/gantt-touch-screen.png) | ![ganttView, dark scheme](../controls/gantt-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![ganttView, keyboard focus](../controls/gantt-keyboard-focus.png) |

```nim
var ganttTasks = @[GanttTask(name: "Opening", start: date(2026, 10, 20),
                             finish: date(2026, 11, 12)), GanttTask(
    name: "Kitchen", start: date(2026, 10, 20), finish: date(2026, 10, 28),
    progress: 0.7, level: 1, color: color(219, 68, 55)), GanttTask(
    name: "Rooms", start: date(2026, 10, 25), finish: date(2026, 11, 4),
    progress: 0.3, level: 1, deps: @[1]), GanttTask(name: "Soft opening",
    start: date(2026, 11, 10), finish: date(2026, 11, 10), level: 1,
    milestone: true, deps: @[2])]
var taskSel = 1
var ganttScale = gsDay

ganttView(ganttTasks, taskSel, ganttScale)
```

**API**

```nim
proc ganttView*(tasks: var seq[GanttTask]; sel: var int; scale: var GanttScale;
                height = -1; listW = 0; weekend: openArray[int] = [0, 6];
                key = ""): GanttEvent {.discardable.}
```

Tasks on a time line: their names at the left (deeper ones indented
under the task they are part of, which shows as a summary bar and folds
with its ``[-]`` box), their bars at the right with how much is done, the
`deps` as arrows, milestones as diamonds, today as a red line, the
`weekend` days (0 Sunday .. 6 Saturday) shaded. Drag a bar to move it,
its ends to change its dates (whole days; a finger: hold, then move);
Ctrl + Left / Right move the chosen task a day, Ctrl + Shift + Left /
Right change its end. Zoom with the - and + buttons, the - and + keys or
Ctrl + the wheel; T or "Today" scrolls to today. Up, Down, Page Up, Page
Down, Home, End choose; Space folds; Enter or a double click opens.
`listW`: the width of the names (design pixels; 0: chosen; drag the
line to change it). `height` in pixels (-1: the room left).

## agendaView

Appointments by month, week or day; drag one to move it, its edge to make it longer.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![agendaView, normal](../controls/agenda-normal.png) | ![agendaView, touch screen](../controls/agenda-touch-screen.png) | ![agendaView, dark scheme](../controls/agenda-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![agendaView, keyboard focus](../controls/agenda-keyboard-focus.png) |

```nim
var agendaItems = @[Appointment(title: "Audit", day: date(2026, 10, 27),
                                start: 9 * 60, finish: 11 * 60), Appointment(
    title: "Holiday", day: date(2026, 10, 29), allDay: true,
    color: color(15, 157, 88)), Appointment(title: "Review",
    day: date(2026, 10, 28), start: 14 * 60, finish: 15 * 60 + 30)]
var agendaDay = date(2026, 10, 27)
var agendaMode = amMonth

agendaView(agendaItems, agendaDay, agendaMode)
```

**API**

```nim
proc agendaView*(items: var seq[Appointment]; day: var Date; mode: var AgendaMode;
                 height = -1; key = ""): AgendaEvent {.discardable.}
```

Appointments by month (a grid of weeks with the entries of each day,
"+3 more" when they do not fit), by week (seven days of hours, the
all-day ones on top) or by day; `day` is the day in focus. Previous,
Next and Today (also Page Up, Page Down, Home) move through time, the
arrows move the day. A click on an entry opens it (`opened`), on an
empty day or time asks for a new one (`added`); drag an entry to
another day or time (a finger: hold, then move), or its lower edge to
change when it ends (15 minutes at a time). `height` in pixels (-1: the
room left).

## orgChart

Who reports to whom, as boxes and lines; branches fold.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![orgChart, normal](../controls/orgchart-normal.png) | ![orgChart, touch screen](../controls/orgchart-touch-screen.png) | ![orgChart, dark scheme](../controls/orgchart-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![orgChart, keyboard focus](../controls/orgchart-keyboard-focus.png) |

```nim
var orgStaff = @[OrgNode(name: "Amal Al-Harthy", title: "General manager",
                         parent: -1), OrgNode(name: "Badr Al-Kindi",
    title: "Rooms", parent: 0, color: color(66, 133, 244)), OrgNode(
    name: "Dana Al-Said", title: "Food & beverage", parent: 0,
    color: color(219, 68, 55)),
                 OrgNode(name: "Eid Saleh", title: "Front office", parent: 1),
                 OrgNode(name: "Huda Nasser", title: "Restaurant", parent: 2)]
var orgSel = 0

orgChart(orgStaff, orgSel)
```

**API**

```nim
proc orgChart*(nodes: var seq[OrgNode]; sel: var int; height = -1;
               key = ""): OrgEvent {.discardable.}
```

Who reports to whom: each node a box (name, title) under the one in
its `parent`, joined by lines; a box with ones under it folds with the
``[-]`` box at its foot. Click to choose, double-click (or Enter) to open;
Up goes to the one above, Down to the first under, Left and Right to
the ones beside; Space folds. Bigger than its room, it scrolls (the
bars, the wheel -- Shift for sideways --, a finger). `height` in pixels
(-1: the room left).

## surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard

A dashboard's parts (0.99.32, `retroui/dashboard`), in every look, light and dark: `surfaceCard` a card as tall as what is in it (a title, `cardTrailing` a control at its end, a tap with `beginSurfaceCard(onTap = true)`); `ringProgress` a ring filled to its value, a second one inside, its number counting up the first time (`countUp`), tapped as a button; `statTile` a tile of one number with a meter; `legendDot` what a color is; `meterBar` a thin bar gliding to its value (and `tableRow(meter = ...)`); `trendChart` the last values on a fixed scale, smooth, its fill fading, gliding left as each value comes (`version`) -- the GPU's shapes, no picture kept; `busyBar` and `spinner` busy with no end known; `noticeCard` something worth knowing, as tall as its words. Parts rise in as their page opens (`risen`), numbers count up (`countUp`), a dot beats (`beat`, `pulse`).

| Classic | Classic, dark |
|---|---|
| ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Classic](../controls/dashboard-classic.png) | ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Classic, dark](../controls/dashboard-classic-dark.png) |

| Glass | Glass, dark |
|---|---|
| ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Glass](../controls/dashboard-glass.png) | ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Glass, dark](../controls/dashboard-glass-dark.png) |

| Gloss | Gloss, dark |
|---|---|
| ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Gloss](../controls/dashboard-gloss.png) | ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Gloss, dark](../controls/dashboard-gloss-dark.png) |

| Harmony | Harmony, dark |
|---|---|
| ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Harmony](../controls/dashboard-harmony.png) | ![surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard: Harmony, dark](../controls/dashboard-harmony-dark.png) |

```nim
var dashTrend = @[52.0, 55, 54, 58, 61, 60, 63, 62, 66, 64, 63, 65]

row([-1, -1]):
  surfaceCard("Memory"):
    cardTrailing:
      pill("Busy", warnColor())
    discard ringProgress(63, 0, 100, size = dp(120), inner = 20,
                         caption = "in use", name = "Memory in use")
    row([-1, -1]):
      legendDot(accentColor(), "Memory", "5.1 GB of 8 GB")
      legendDot(warnColor(), "Swap", "0.4 GB of 2 GB")
  col:
    row([-1, -1]):
      statTile("Available", "2.9 GB", 0.36, goodColor())
      statTile("Cached", "1.2 GB", 0.15, infoColor())
    surfaceCard("The last minute"):
      trendChart(dashTrend, 0, 100, h = dp(64), points = dashTrend.len,
                 name = "Memory over the last minute")
    meterBar(0.72, name = "Storage")
    busyBar(name = "Making swap")
noticeCard(nfShield, "No app can add swap without root", "Turning swap on is the kernel\'s swapon call; Android gives it to root alone.",
           bkWarning)
```

**API**

```nim
template surfaceCard*(body: untyped)
```

(0.99.32) A card as tall as what is in it (a frame later, as a dialog's), in the look's face
(`cardFace`): `body` laid out inside it, the look's room round it. As an expression, its
`Hit`. `beginSurfaceCard` takes the rest: its room, corner, tint, a tap, a shadow.

```nim
template surfaceCard*(title: string; body: untyped)
```

A card with `title` at its top (a screen reader's name for it, and RETRO_SCRIPT's);
`cardTrailing` puts a control at the title's end.

```nim
surfaceCard("The last minute"):
  cardTrailing: pill("Busy", warnColor())
  trendChart(trend, 0, 100, version = sampleNo)
```

```nim
proc ringProgress*(value: float; lo = 0.0; hi = 1.0; size = 0; width = 0; color = Color();
                   inner = NaN; innerColor = Color(); label = ""; caption = ""; name = "";
                   countUp = true; roundEnds = true; to = Color(); glow = 0;
                   key = ""): Hit {.discardable.}
```

(0.99.32) A ring filled from the top as `value` goes from `lo` to `hi`, gliding to it; in its
middle `label` (else the value's percent, counting up from 0 the first time: `countUp`)
and `caption` under it ("in use"). `inner`: a second value, a thinner ring inside (swap
beside memory), in `innerColor`. `size`: across, pixels (0: 160 design pixels); `width`:
the ring's (0: a tenth of it). `to` and `glow`: the arc turning to another color, a light
round it (`arc`); `roundEnds` false: cut square (3.1's always). Tap it: its `Hit` (it
springs in under a finger). A screen reader reads it as a progress bar named `name` (else
the caption), with its value.

```nim
proc statTile*(label, value: string; frac = NaN; color = Color(); glyph = ""; key = "")
```

(0.99.32) A tile of one number: `label` small at its top, `value` large under it (its digits
in their places as it changes), a `meterBar` `frac` full at its foot (NaN: none) in `color`.
As wide as its cell: three in a `row([-1, -1, -1])`, folding in an `adaptive` row.

```nim
proc statTile*(label: string; value: float; decimals = 0; suffix = ""; frac = NaN;
               color = Color(); glyph = ""; key = "")
```

A tile of a number that glides to `value` as it changes (`countUp`), with `decimals` and
`suffix`.

```nim
proc legendDot*(color: Color; title: string; detail = ""; key = "")
```

(0.99.32) What a color of a chart is: a dot of `color`, `title` beside it, `detail` small
under it -- each cut with "..." to its cell's width.

```nim
proc meterBar*(frac: float; color = Color(); h = 0; name = ""; key = "")
```

(0.99.32) A thin rounded bar `frac` (0..1) full, in `color` (the accent's), gliding to it
when it changes: a tile's, a storage row's. `h`: its height (6 design pixels; 3.1's 8).
`name`: a screen reader's (and RETRO_SCRIPT's).

```nim
proc trendChart*(values: openArray[float]; lo = 0.0; hi = 100.0; version = -1; h = 0;
                 color = Color(); smooth = true; fill = true; grid = 3; points = 60;
                 name = ""; key = "")
```

(0.99.32) The last `values` (the newest at the right) on a fixed scale, `lo` to `hi` -- a
small change stays small --: a line in `color` (the accent's), `smooth` through its
points, a soft fill under it fading down (`fill`), `grid` light lines across, a dot on the
newest. `version` grows by one with each value (a sample's number): the line glides left a
step as it comes, as `liveGraph`'s; -1 none. `points`: how many fit across. Drawn by the
GPU's shapes, no picture kept. `name`: a screen reader's.

```nim
proc busyBar*(shown = true; h = 0; color = Color(); name = "Busy"; key = "")
```

(0.99.32) An indeterminate bar while `shown`: a light crossing it, over and over, fading in
and out as it comes and goes (it takes its room only then). 3.1: blocks crossing a sunk
box; the phone looks: a capsule. Frames only while it can be seen; with less movement
asked, a still part of it. `name`: a screen reader's.

```nim
proc noticeCard*(glyph, title, text: string; kind = bkInfo; key = "")
```

(0.99.32) A card that says something worth knowing: `glyph` in the color of its `kind`
(info, success, warning, error), `title` bold beside it, `text` under it wrapped -- as tall
as the text. Its face tinted faintly with the kind's color.

```nim
template countUp*(value: float; ms = 700; decimals = 0; suffix = ""; key = ""): untyped
```

(0.99.32) The text of `value` gliding to it -- from 0 the first time, then from the number
shown to the new one -- with `decimals` and `suffix` ("%", " GB"): for `text` or
`drawTabular` (its digits keep their places as they change). The text is kept, written only
as the number shown changes: a frame at rest makes none. At once with less movement asked,
and with the app left alone (`liveMs`).
Each call is its own number by where it is in the code (and `key`, for one in a loop).

```nim
drawTabular(x, y, countUp(usedPct, suffix = "%"), ui.theme.text, style(size = 2.4))
```

```nim
proc countUpAt*(id: Id; value: float; ms = 700; decimals = 0; suffix = ""): lent string
```

`countUp` for a number of your own id (`idOf`).

```nim
proc beat*(key: string)
```

(0.99.32) One beat of `key` starts now: `pulse(key)` goes from 1 to 0 -- a dot that beats as a
value comes, a tile that flashes when its number changes.

```nim
proc pulse*(key: string; ms = 700; steps = 0): float
```

(0.99.32) The beat of `key` (`beat`) now: 1 as it starts, eased to 0 over `ms` -- frames asked
only on its way; 0 before the first, with less movement asked and with the app left alone
(`liveMs`). `steps`: in so many frames, not smoothly -- a monitor's beat each second that
leaves it near rest (2: on, then half, then off).

```nim
template risen*(i: int; body: untyped)
```

(0.99.32) `body` comes in as its page opens -- up a little, from clear --, the `i`-th part
after the ones before it (staggered): timed from the page's opening by itself
(`pageOpened`: a `bottomNav`'s place, a page pushed), no time of the app's to keep. It
stands where it is at once with less movement asked, and while its page goes (`navPages`).
`beginRisen` takes the rest: its time, its stagger, how far, from where (`RiseFrom`).

```nim
template risen*(i: int; comesFrom: RiseFrom; body: untyped)
```

`risen` from another side: `rfRight`, `rfOpen`.

```nim
proc beginRisen*(i: int; ms = 420; step = 70; dy = 22; comesFrom = rfBelow)
```

Starts a part that rises in (see `risen`): `ms` its movement, `step` the delay of each one
after the one before (`i`'s), `dy` how far it comes from, design pixels.

```nim
proc endRisen*(i = 0)
```

Ends a `beginRisen` (`i`: the same).

```nim
proc beginSurfaceCard*(title = ""; pad = -1; corner = -1.0; tint = Color(); onTap = false;
                       elevation = 0; key = ""; border = Color(); borderWidth = 1.0)
```

Starts a card (see `surfaceCard`): `pad` the room round what is in it and `corner` its
corner, design pixels (-1: the look's); `tint` its face (`cardFace`); `onTap` a card to tap,
pressed in under a finger (`endSurfaceCard` gives its `Hit`); `elevation` a shadow under it
(Harmony's cards have none without one). `key`: two cards of one title apart. `border` a
line round it, `borderWidth` design pixels wide (0.99.42).

```nim
proc endSurfaceCard*(): Hit {.discardable.}
```

Ends a `beginSurfaceCard`: what happened to it, a card to tap (`onTap`).

```nim
proc cardTitleRow*(): Rect
```

(0.99.32) The line of the `surfaceCard` being drawn's title (`cardTrailing`'s room).

```nim
template cardTrailing*(body: untyped)
```

(0.99.32) In a `surfaceCard` with a title: `body` at the end of the title's line (a pill, a
button, a switch).

```nim
proc cardFace*(r: Rect; radius = -1.0; tint = Color(); elevation = 0; pressed = false;
               border = Color(); borderWidth = 1.0)
```

(0.99.32) A card's face in `r` in the look now -- 3.1: white, a line round it, a shadow under
it when it stands off; Gloss: off-white, a gray line round it; Glass: a card over the
window, its soft shadow; Harmony: one flat color, its shadow only with an `elevation` (1 a
card's, 2 floating). `tint` another face; `pressed` darker, as under a finger; `border` a
line round it of that color, `borderWidth` design pixels wide (0.99.42), in place of the
look's.

```nim
proc drawMeter*(r: Rect; frac: float; color = Color(); id: Id = 0)
```

(0.99.32) `meterBar`'s bar in `r`, drawn where you put it (in a row of your own): `id` makes
it glide to `frac` (0 at once).

```nim
proc tableRadius*(): float
```

(0.99.32) The corner of a card or a group of rows in the look now (`tableGroup`, `surfaceCard`).

```nim
proc restingMs*(): int
```

(0.99.32) How long the person has left the app alone -- no press, pointer, key or wheel --,
ms; 0 as they use it (and as it opens).

```nim
proc liveMs*(ms: int): int
```

(0.99.32) `ms` for a glide while the person is at the app; 0 -- there at once -- once they
have left it alone two seconds: a live value (a monitor's, each second) then moves in one
frame, not thirty. The dashboard's parts glide so (`countUp`, `ringProgress`, `drawMeter`,
`trendChart`, `pulse`).

## floatCard: a card over the page, the page in use

A card that floats over the page while the page stays in use (0.99.42): a chat beside the app's work, a queue, a tool's panel. Nothing is dimmed and nothing closes it but the app -- Esc and Back stay the page's --; a press, the pointer or a finger's drag on it are its own, never the page's under it; the page beside it works as ever. `floatCard(open, h, key)` rises from the window's foot as a sheet does; `floatCard(open, rect, key)` stands at a place of yours. Under it, `beginFloating(r)` and `endFloating()` float anything of your own so.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![floatCard: a card over the page, the page in use, normal](../controls/floatcard-normal.png) | ![floatCard: a card over the page, the page in use, touch screen](../controls/floatcard-touch-screen.png) | ![floatCard: a card over the page, the page in use, dark scheme](../controls/floatcard-dark-scheme.png) |

```nim
var floatOpen = true

label "The page: its controls in use beside the card"
row:
  discard button("Refresh")
  discard checkbox("Show the chat", floatOpen)
for i in 0 ..< 3:
  label "Night " & $(i + 24) & " December: 41.000"
floatCard(floatOpen, rect(dp(200), dp(90), dp(200), dp(150)), "shot"):
  label("Ask", bold = true)
  messageBubble("How do I stand this weekend?", bkMine)
  typingBubble("Reading the rates...")
```

**API**

```nim
template floatCard*(open: bool; h: int; key: string; body: untyped)
```

(0.99.42) A card rising from the window's foot over the page, the page in use:

```nim
floatCard(chatOpen, dp(520), "chat"):
  assistantPanel(chat, bubbles = true)
```

```nim
template floatCard*(open: bool; r: Rect; key: string; body: untyped)
```

(0.99.42) A card at `r` over the page while `open`, the page in use (`beginFloatCardAt`).

```nim
proc beginFloatCard*(open: bool; h: int; key = ""; within = Rect()): bool
```

(0.99.42) A card that rises from the window's foot as `sheetCard`'s does, `h` pixels tall,
and floats over the page while the page stays in use (`beginFloatCardAt`) -- a chat beside
the app's work, a player's queue. True while it shows (as it rises and as it goes): what is
in it, then `endFloatCard`. Its face `sheetFace`'s; `within`: a column's foot, as
`sheetCard`'s.

```nim
proc beginFloatCardAt*(r: Rect; key = "")
```

(0.99.42) A card at `r` floating over the page while the page stays in use (`beginFloating`):
nothing dimmed, nothing closes it but the app -- Esc and Back are the page's --, a press or a
finger's drag on it its own, not the page's under it. Its face `cardFace`'s, standing off;
what is in it laid out inside its room; `endFloatCard` ends it.

```nim
proc endFloatCard*()
```

Ends a `beginFloatCard` or a `beginFloatCardAt`.

## sidebar, sortableList, commandPalette, peekWindow

A browser's parts (0.99.32, `retroui/shellparts`), in every look, light and dark: `sidebar` a pane that folds away, takes the width it is dragged to and swipes between its pages (`sidebarSwipe`); `sortableList` rows in sections and folders dragged into another order, a close button on the row under the pointer; `commandPalette` one field finding tabs, history and commands together, ranked; `peekWindow` a window over the page, made whole or dismissed. Two panes with a bar between them are `split`.

| Classic | Classic, dark |
|---|---|
| ![sidebar, sortableList, commandPalette, peekWindow: Classic](../controls/shellparts-classic.png) | ![sidebar, sortableList, commandPalette, peekWindow: Classic, dark](../controls/shellparts-classic-dark.png) |

| Glass | Glass, dark |
|---|---|
| ![sidebar, sortableList, commandPalette, peekWindow: Glass](../controls/shellparts-glass.png) | ![sidebar, sortableList, commandPalette, peekWindow: Glass, dark](../controls/shellparts-glass-dark.png) |

| Gloss | Gloss, dark |
|---|---|
| ![sidebar, sortableList, commandPalette, peekWindow: Gloss](../controls/shellparts-gloss.png) | ![sidebar, sortableList, commandPalette, peekWindow: Gloss, dark](../controls/shellparts-gloss-dark.png) |

| Harmony | Harmony, dark |
|---|---|
| ![sidebar, sortableList, commandPalette, peekWindow: Harmony](../controls/shellparts-harmony.png) | ![sidebar, sortableList, commandPalette, peekWindow: Harmony, dark](../controls/shellparts-harmony-dark.png) |

```nim
var shellOpen = true
var shellW = 220
var shellPage = 0
var shellRows = @[SortRow(title: "Today", section: true),
                  SortRow(title: "Retro Nim UI", glyph: nfGlobe, detail: "2"),
                  SortRow(title: "Work", folder: true, open: true),
                  SortRow(title: "Invoices", glyph: nfGlobe, depth: 1),
                  SortRow(title: "Calendar", glyph: nfGlobe, depth: 1),
                  SortRow(title: "Pinned", section: true),
                  SortRow(title: "Mail", glyph: nfGlobe)]
var shellSel = 1

row([0, -1]):
  sidebar(shellOpen, shellW):
    discard sortableList(shellRows, shellSel, closable = true)
    sidebarSwipe(shellPage, 2)
  surfaceCard("The page"):
    paragraph("What the chosen tab shows. Drag a row to reorder it; drop it under an open folder to put it in.")
```

**API**

```nim
template sidebar*(open: var bool; width: var int; body: untyped)
```

(0.99.32) A pane at the side of a row -- a browser's tabs, an editor's files --, `width`
design pixels wide (dragging its edge changes it), folding away and back as `open` changes.
Put it first in a `row([0, -1])`, the page after it. `sidebarSwipe` in it: pages swiped
between. A screen reader reads it as a pane.

```nim
proc sortableList*(rows: var seq[SortRow]; sel: var int; closable = false; key = "sortable"): SortEvent
```

(0.99.32) Rows in sections and folders, as a browser's tabs and an editor's files: a click
or a tap chooses one (`sel`); a folder's chevron opens and closes it; a row dragged up or
down goes there -- a folder with what is in it, into a folder when let go under an open one
--; `closable`: a close button on the row under the pointer (and the chosen one). Up and
Down move the choice with the focus; 0.99.33: Alt+Up and Alt+Down move the chosen row (and
what is in it) a place, a screen reader told where. What happened: `SortEvent`.

```nim
proc commandPalette*(open: var bool; query: var string; items: openArray[PaletteItem];
                     placeholder = "Search, or type an address"; rows = 8; busy = false;
                     version = 0): int
```

(0.99.32) A palette over the window while `open`: one field, and under it what it finds of
`items` -- tabs, history, commands, all together --, ranked by how well each matches what
is typed (its letters in order, at its words' starts first) and by its `weight`. Up and
Down move the choice, Enter or a click takes it: its index in `items` (and it closes);
Enter with nothing found: -2, what is typed is the app's (an address to open). Esc, a
click beside it: closed, -1. What it finds is worked out as the text changes, not each frame.
(0.99.33) Results that come later -- a search, a history read off the frame -- are added to
`items` as they come: ranked again as their number (or `version`) changes, the chosen one
kept chosen; `busy`: a bar under the field while more may come.

```nim
template peekWindow*(open: var bool; expanded: var bool; title: string; body: untyped)
```

(0.99.32) A window over the page while `open` -- a link looked at before it is opened, a
picture, a note --: `title` on its bar, `body` in it (a `webView` the whole of it: `height
= -1`), what is behind it dimmed. Its bar's Expand makes it as big as the window
(`expanded`; again: back), Close, Esc, the phone's Back or a press beside it dismiss it.

```nim
proc sidebarSwipe*(page: var int; count: int; key = "sidebar"): bool {.discardable.}
```

(0.99.32) In a `sidebar`, its pages -- a browser's spaces --: a finger's or the pointer's
sideways swipe across it goes to the next or the one before, dots at its foot say which;
true when `page` changed. Left and Right with Ctrl too.

```nim
proc beginSidebar*(open: var bool; width: var int; key = "sidebar"; minW = 160; maxW = 480): bool
```

Starts a sidebar (see `sidebar`): false while it is folded away (its content is not drawn).
`width`, design pixels, is what dragging its edge makes it, `minW` .. `maxW`.

```nim
proc endSidebar*()
```

Ends a `beginSidebar` that gave true.

```nim
proc sidebarRect*(): Rect
```

(0.99.32) Where the `sidebar` drawn last is (as it folds away: narrower, to 0) -- what is
beside it starts at its right.

```nim
proc beginPeek*(open: var bool; expanded: var bool; title: string; key = "peek"): bool
```

Starts a peek window (see `peekWindow`): true while it is `open`.

```nim
proc endPeek*()
```

Ends a `beginPeek` that gave true.

---

[The guide](../controls.md) · Before: [Charts](charts.md) · Next: [Maps and 3D](maps-and-3d.md)
