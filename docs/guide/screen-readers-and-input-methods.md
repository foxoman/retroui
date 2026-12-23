# Screen readers and input methods

[The guide](../controls.md) · Before: [Looks](looks.md) · Next: [Speed, memory and latency](speed-memory-and-latency.md)

Every control tells screen readers what it is, its name, its value and its
state as it is drawn: Orca on Linux and BSD (AT-SPI, which the kit speaks
over D-Bus itself), NVDA, JAWS and Narrator on Windows (UI Automation),
VoiceOver on macOS and iOS, TalkBack on Android. The screen reader also
moves the focus, presses buttons, menu items, list and grid items, tree
nodes and calendar days, checks boxes, puts text in boxes and moves sliders
and spin boxes: each comes into the next frame as the click or the typing
would. The grid is read as a table, the tree with each item's depth, a chart
by its title, kind, series and the point the keys are on. Nothing of this
is made while no screen reader listens (`RETRO_ACCESS=1` makes it anyway,
to try it).

A label names the control after it, so a form needs nothing more. What an
app draws itself (`canvas`, `fill`, `text`) is read once it says what it is:
`accessNode` gives it a role and a name, `accessName` names an icon-only
button, `accessNameOr` gives a box the name it has when no label names it
(a placeholder), `accessBegin` / `accessEnd` group nodes (a list of your
own, its items with `accessItem`), `accessRange` gives a value its range. A
control of your own takes a screen reader's press through `interact`, as a
click.

**Input methods** (pinyin, kana, hangul, a phone keyboard's word) compose in
the text box itself: what is being composed is drawn underlined at the
caret and typed when it is settled -- XIM on X11, IMM on Windows, marked
text on macOS, GTK 4's preedit, the kit's own input connection on Android,
UITextInput on iOS. `ui.composing` holds it for a text box of your own.

## Screen readers: what an app draws itself

The label names the box; the picture is read as "Sales by month"; the button with only an icon is read as "Print".

| Normal |
|---|
| ![Screen readers: what an app draws itself, normal](../controls/access-normal.png) |

```nim
row([60, -1]):
  label "&Name:"
  edit lookName
row:
  let r = canvas(dp(160), dp(60))
  fill(r, ui.theme.field)
  for i, v in [30, 45, 25, 55]:
    fill(rect(r.x + dp(10) + i * dp(36), r.y + r.h - dp(v), dp(24), dp(v)),
         ui.theme.select)
  accessNode(arImage, "Sales by month", id = 0, r = r)
  accessName("Print")
  if button("", pxPrint):
    discard
```

**API**

```nim
proc accessNode*(role: AccessRole; name = ""; value = ""; states: set[AccessState] = {};
                 id: Id = ui.lastId; r: Rect = ui.lastRect; help = ""): int {.discardable.}
```

Adds a node to this frame's tree under the container open now (the
window, a group, a menu...), and returns its index; -1 when no screen
reader listens. `id`, `r`: the widget's (the last one `interact` saw).
A control without a `name` takes the label drawn just before it.

```nim
template accessName*(name: string)
```

The name the next control is read by -- for a button with only an icon,
a box with no label before it. (Labels name the control after them on
their own.) (0.99.17) `name` is made only while a screen reader is on (`accessOn`):
"Line " & $i made for each row each frame was the app's allocations at rest.

```nim
proc accessNameOr*(name: string)
```

The name the next control is read by when no label before it names it
(a search box by its placeholder).

```nim
proc accessBegin*(role: AccessRole; name = ""; r: Rect = ui.lastRect; id: Id = 0;
                  states: set[AccessState] = {}; takesLabel = false): int {.discardable.}
```

Opens a container node (a group, a menu, a dialog, a list...): the
nodes added until `accessEnd` go inside it. `takesLabel`: named by the
label before it, as a control is (a list after "Files:"). Its index.

```nim
proc accessEnd*()
```

Closes the container `accessBegin` opened.

```nim
proc accessEnd*(r: Rect)
```

Closes the container `accessBegin` opened, now that its place `r` is
known (a group's height is when its last control is drawn).

```nim
proc accessItem*(i: int; pos, count: int; level = 0)
```

Node `i` is item `pos` (1-based) of `count` (`level`: a tree item's depth).

```nim
proc accessRange*(i: int; lo, hi, now: float; step = 1.0)
```

Node `i`'s range and value (a slider, a spin box, a progress bar).

```nim
proc accessible*(): bool {.inline.}
```

A screen reader reads this frame (widgets of your own add themselves
with `accessNode` then).

## The keyboard alone: Tab's order and F6

Tab goes through the controls in the order they are drawn, a run of tool
buttons one stop (the arrows go along it). `tabIndex` before a control puts
it first; F6 and Shift+F6 go from one part of the window to the next, each
back at the control it had the focus on: the tool bars, the panes of a
split, the docked panels, the windows in the window, the menu bar -- and
a part of your own:

```nim
row:
  tabIndex 1
  edit first        # (Tab: first, then last, then the city)
  tabIndex 3
  edit city
tabIndex 2
edit last
area "preview":     # (F6 comes here, to the list's selection)
  listbox(items, sel)
```

```nim
proc tabStops*(): seq[Id]
```

The controls Tab stops at so far this frame, in the order it goes
(Retro Designer numbers them on the window being designed).

```nim
proc tabIndex*(n: int)
```

The next control's place in the order Tab goes, as HTML's tabindex:
the controls given one come first, 1 before 2, then the others in the
order they are drawn. For a window laid out in one order and read in
another (a form in two columns read down each); Retro Designer writes
them when its Tab order's numbers are dragged.

```nim
row:
  tabIndex 1
  edit first      # (Tab: first, then last, then the city)
  tabIndex 3
  edit city
tabIndex 2
edit last
```

```nim
template area*(key: string; body: untyped)
```

An area F6 and Shift+F6 go to (see `beginArea`).

```nim
proc beginArea*(key: string)
```

Starts an area of the window that F6 and Shift+F6 go to: its stops of
Tab are one place for them (a pane, a panel, a tool bar). The kit's
tool bars, split panes, docked panels and MDI windows are areas
already; `area` is for a part of your own layout. F6 comes back to the
control of the area that had the focus last.

```nim
proc beginArea*(id: Id)
```

`beginArea` by the id of the widget it is.

```nim
proc endArea*()
```

Ends the area `beginArea` started.

## The focus ring

While the keyboard moves about -- Tab, Shift+Tab, F6, the arrows -- the
control with the focus wears a ring two pixels wide in the scheme's
highlight colour, as today's Windows shows the focus, with 3.1's dotted
rectangle still inside it. A click takes the focus without a ring (any
press of the mouse takes the ring away), and an arrow pressed after it
brings the ring back (not in a text box, where the arrows move the caret). The kit draws it round any control, at the frame's
end; a control drawn by hand that keeps the focus itself says where it is.
`focusRing = false` keeps 3.1's focus alone.

```nim
proc focusAt*(r: Rect)
```

The control with the keyboard focus is drawn at `r` (a control that
keeps the focus without `interact` says so: the ring goes round it).

```nim
proc focusFrame*(r: Rect)
```

The focus ring goes round `r`: the whole of a control whose part that
takes the clicks is smaller (a list beside its scroll bar: round
both). Called by the control that has the focus, after `interact`.

## The inspector and the driver: controls found by their names

The names screen readers read are how the inspector (F12; `RETRO_INSPECT=1`)
shows the controls, how a program uses an app from outside
(`RETRO_DRIVE=PORT`, `retrokit drive PORT click OK`; [the manual](../manual/inspector-and-driver.md)) and how a test finds them without coordinates:

```nim
accessKeep = true                                   # the last frame's tree in accessLast
let i = findNode(accessLast, "Save", {arButton})    # -1: none
click(nodeRect(accessLast[i]))                      # (the tests' harness)
```

```nim
proc findNode*(tree: openArray[AccessNode]; name: string; roles: set[AccessRole] = {};
               nth = 0): int
```

The control called `name` (any case; failing that, one whose name has it
in it; "" any), of one of `roles`, the `nth` of them; -1 when there is none.

```nim
proc nodeRect*(n: AccessNode): Rect
proc nodeAt*(tree: openArray[AccessNode]; x, y: int): int
proc nodeLine*(n: AccessNode): string
```

A node's place in the window's logical pixels; the smallest control at a
point (0: the window); a node as one line (`Button "OK"`, `Text field
"Name:" = Ada`).

```nim
proc showInspector*(on = true)
proc inspectorShown*(): bool
proc startDriver*(port: int): int
proc drivePort*(): int
```

Show the inspector as F12 does; listen for a driver as `RETRO_DRIVE` does
(0: any free port; the port, or 0). `whyFrames` and `frameCause` (the
core) say why each frame ran. While the inspector is shown the frame
profiler is on (`retroui/frameprof`) and the panel lists where the last
frames' time went: each span's average and longest -- an app's own
`profiled("name"): ...` among them -- and the counters (glyphs drawn,
draw calls, bytes sent).

---

[The guide](../controls.md) · Before: [Looks](looks.md) · Next: [Speed, memory and latency](speed-memory-and-latency.md)
