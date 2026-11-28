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

---

[The guide](../controls.md) · Before: [Charts](charts.md) · Next: [Maps and 3D](maps-and-3d.md)
