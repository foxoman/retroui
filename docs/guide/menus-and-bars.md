# Menus and bars

[The guide](../controls.md) · Before: [Containers](containers.md) · Next: [Dialogs](dialogs.md)

## menubar, menu, menuItem, submenu

The window's menu bar: `menuItem` is true when chosen, with its shortcut, a check mark or disabled. Alt, F10 and the letters work as in 3.1. Menus that do not fit in the window's width go onto a second row (a phone held upright).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![menubar, menu, menuItem, submenu, normal](../controls/menu-normal.png) | ![menubar, menu, menuItem, submenu, touch screen](../controls/menu-touch-screen.png) | ![menubar, menu, menuItem, submenu, dark scheme](../controls/menu-dark-scheme.png) |

More states:

| Clicked / open |
|---|
| ![menubar, menu, menuItem, submenu, clicked / open](../controls/menu-clicked-open.png) |

```nim
menubar:
  menu "&File":
    discard menuItem("&New", "Ctrl+N")
    discard menuItem("&Open...", "Ctrl+O")
    menuSeparator()
    discard menuItem("&Save", "Ctrl+S", enabled = false)
    discard menuItem("&Word wrap", checked = true)
  menu "&Edit":(discard menuItem("&Undo", "Ctrl+Z"))
```

**API**

```nim
template menubar*(body: untyped)
```

The menu bar at the top of the window; call it first.

```nim
template menu*(title: string; body: untyped)
```

A menu of the menu bar; `body` (its items) runs only while it is open.

```nim
proc menuItem*(label: string; shortcut = ""; checked = false;
               enabled = true; hint = ""; isDefault = false): bool
```

An item of the open menu; true when chosen. `hint`: a line saying what it does (or, grayed,
why it can't now), shown in the status bar while it is lit (`menuHint`). `isDefault`: the
item a double click does (Open in a file's menu), drawn bolder. In the Glass look the usual
commands -- Cut, Copy, Paste, Undo, Redo, Delete, Find, Print, Save, Share... -- show their
icon beside them by themselves.

```nim
template submenu*(label: string; body: untyped)
```

An item that opens a menu of its own -- in a menu, or in a submenu (four deep at most).

```nim
proc menuSeparator*()
```

A line between groups of menu items (none at the top of a column).

## UndoStack, undoMenuItems, undoKeys

Undo and redo for the app's own changes, as FOX's undo list and Qt's undo stack keep them: `record` keeps a value before and after a change (`did` takes procs that undo and redo it, for a big document), the Edit menu says what Undo will take back ("Undo Typing"), keystrokes in a row are one step (`merge`), and `changed` says whether there is work not saved. The last picture shows the Edit menu open.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![UndoStack, undoMenuItems, undoKeys, normal](../controls/undo-normal.png) | ![UndoStack, undoMenuItems, undoKeys, touch screen](../controls/undo-touch-screen.png) | ![UndoStack, undoMenuItems, undoKeys, dark scheme](../controls/undo-dark-scheme.png) |

More states:

| Clicked / open |
|---|
| ![UndoStack, undoMenuItems, undoKeys, clicked / open](../controls/undo-clicked-open.png) |

```nim
var docTitle = "Quarterly report"
var history: UndoStack
block:
  let before = docTitle
  docTitle = "Quarterly report 2026"
  history.record("Typing", docTitle, before)

menubar:
  menu "&Edit":
    undoMenuItems(history)
undoKeys(history)
```

**API**

```nim
proc undo*(): tuple[error: string; touched: seq[string]]
```

Takes back the last step: names back, moves back, copies and new items
to the trash, deleted items out of it. `touched`: the folders that
changed (to list again).

```nim
proc canUndo*(): bool
```

There is a file operation to undo (see `undoLabel`).

```nim
proc undoLabel*(): lent string
```

"Undo Rename notes.txt" ("Undo" when there is nothing). (0.99.20) Made when the last step or
the language changed, given as it is kept: a menu or a tip that shows it every frame makes
nothing.

```nim
proc changed*(b: Bitmap) {.gcsafe.}
```

Tell the screen that `b.px` changed.

```nim
proc changed*(b: Bitmap; r: Rect)
```

Tell the screen that `r` (bitmap pixels) of `b.px` changed: only the
part of the screen it is drawn on is drawn and sent again.

## menuItem's hint and default, menuHint, the keys' sheet

A menu item's `hint` -- what it does, or, grayed, why it can't now -- shows across the `statusbar` while it is lit (`menuHint`). `isDefault` draws the item a double click does bolder. With the glass effect the usual commands (Cut, Copy, Paste, Undo...) show their icons by themselves. Hold Ctrl (Command on a Mac) alone for a moment: a sheet of every key shortcut of the menus comes up, menu by menu (`shortcutSheet`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![menuItem's hint and default, menuHint, the keys' sheet, normal](../controls/menuhints-normal.png) | ![menuItem's hint and default, menuHint, the keys' sheet, touch screen](../controls/menuhints-touch-screen.png) | ![menuItem's hint and default, menuHint, the keys' sheet, dark scheme](../controls/menuhints-dark-scheme.png) |

More states:

| Clicked / open |
|---|
| ![menuItem's hint and default, menuHint, the keys' sheet, clicked / open](../controls/menuhints-clicked-open.png) |

```nim
menubar:
  menu "&Edit":
    if menuItem("&Copy", "Ctrl+C",
                hint = "Copies the selection to the Clipboard"):
      discard
    if menuItem("&Paste", "Ctrl+V", enabled = false,
                hint = "Nothing to paste: copy something first"):
      discard
    menuSeparator()
    if menuItem("&Open", isDefault = true, hint = "Opens the file"):
      discard
label "A document"
statusbar("Ready")
hoverAfter = rect(dp(12), dp(34), dp(40), dp(2))
```

**API**

```nim
proc menuItem*(label: string; shortcut = ""; checked = false;
               enabled = true; hint = ""; isDefault = false): bool
```

An item of the open menu; true when chosen. `hint`: a line saying what it does (or, grayed,
why it can't now), shown in the status bar while it is lit (`menuHint`). `isDefault`: the
item a double click does (Open in a file's menu), drawn bolder. In the Glass look the usual
commands -- Cut, Copy, Paste, Undo, Redo, Delete, Find, Print, Save, Share... -- show their
icon beside them by themselves.

```nim
proc menuHint*(): string
```

What the menu item lit now says of itself (its `hint`): `statusbar` shows it across the
whole bar while a menu is open, as the guide asks ("Copies the selection to the
Clipboard"; for one grayed, why). Empty when no menu is open or its item has none.

```nim
proc shortcutSheetShown*(): bool
```

The sheet of key shortcuts is up now (Ctrl held).

## contextMenu

A menu for the control drawn last, opened by a right click, a long press or the menu key. The pictures show it open.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![contextMenu, normal](../controls/contextmenu-normal.png) | ![contextMenu, touch screen](../controls/contextmenu-touch-screen.png) | ![contextMenu, dark scheme](../controls/contextmenu-dark-scheme.png) |

```nim
label "Right click here, or hold a finger on it"
contextMenu:
  discard menuItem("&Copy", "Ctrl+C")
  discard menuItem("&Paste", "Ctrl+V")
  menuSeparator()
  discard menuItem("P&roperties")
```

**API**

```nim
template contextMenu*(body: untyped)
```

A menu that a right click (a long press on a touch screen) on the
widget drawn last opens.

## popupMenu, openPopupMenu

A menu dropped where you say: under a button, at the mouse. `openPopupMenu(key, x, y)` opens it, `popupMenu(key)` draws its items. `openPopupMenuBeside(key, r)` (0.99.46) opens it over `r` -- some chosen words, a row --, or under it where there is no room above: what it is about stays in sight.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![popupMenu, openPopupMenu, normal](../controls/popupmenu-normal.png) | ![popupMenu, openPopupMenu, touch screen](../controls/popupmenu-touch-screen.png) | ![popupMenu, openPopupMenu, dark scheme](../controls/popupmenu-dark-scheme.png) |

```nim
var sortBy = 0

if button("&Sort by"):
  openPopupMenu("sort", ui.lastRect.x, ui.lastRect.y + ui.lastRect.h)
popupMenu("sort"):
  if menuItem("&Name", checked = sortBy == 0):
    sortBy = 0
  if menuItem("&Date", checked = sortBy == 1):
    sortBy = 1
  if menuItem("&Size", checked = sortBy == 2):
    sortBy = 2
```

**API**

```nim
template popupMenu*(key: string; body: untyped)
```

The menu opened with `openPopupMenu(key, x, y)`: `menuItem`s in
`body`; it closes when one is chosen, on Esc or a click outside.

```nim
proc openPopupMenu*(key: string; x, y: int)
```

Opens the menu `key` with its top left at `x`, `y` (under a button
that drops it down); draw it with `popupMenu(key)`. (0.99.45) In the newer looks it comes
six points under `y`, apart from what dropped it -- their menus had touched it, or sat over
its edge; 3.1's hangs from it.

```nim
proc openPopupMenuBeside*(key: string; r: Rect; rows = 3)
```

(0.99.46) Opens the menu `key` for what is in `r` -- the words chosen, a picture -- without
covering it: over it, where a phone's selection has its menu; under it where there is no room
over. `rows`: about how many items it has, for its first frame.

```nim
proc popupMenuOpen*(key: string): bool
```

The menu `key` is open.

## breadcrumb

Where the user is, each part a link back: the index clicked, else -1.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![breadcrumb, normal](../controls/breadcrumb-normal.png) | ![breadcrumb, touch screen](../controls/breadcrumb-touch-screen.png) | ![breadcrumb, dark scheme](../controls/breadcrumb-dark-scheme.png) |

More states:

| Mouse over |
|---|
| ![breadcrumb, mouse over](../controls/breadcrumb-mouse-over.png) |

```nim
breadcrumb(["C:", "Users", "Foxoman", "Documents"])
```

**API**

```nim
proc breadcrumb*(parts: openArray[string]; w = 0;
                 enabled = true): int {.discardable.}
```

The parts of a path as buttons in a row ("C: > Users > me"); returns
the index of the part clicked, -1 if none. Parts that do not fit are
folded into a "<<" button at the start. One stop of Tab: Left and Right
go along its parts, Home and End to its ends, Enter or Space opens one.

## pager, stepper

Pages to go through (|< < 3 of 12 > >|), and the steps of a task (Cart, Address, Payment) with the one reached.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![pager, stepper, normal](../controls/pager-normal.png) | ![pager, stepper, touch screen](../controls/pager-touch-screen.png) | ![pager, stepper, dark scheme](../controls/pager-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![pager, stepper, keyboard focus](../controls/pager-keyboard-focus.png) |

```nim
var page = 3
var stepAt = 1

pager(page, 12)
discard stepper(["Cart", "Address", "Payment"], stepAt)
```

**API**

```nim
proc pager*(page: var int; pages: int; enabled = true): bool {.discardable.}
```

Page buttons: "< 1 ... 4 5 6 ... 20 >"; `page` is 0-based. True when
it changed.

```nim
proc stepper*(steps: openArray[string]; current: int; enabled = true): int
```

The steps of a task (a wizard, a checkout) as numbered circles joined
by a line: done ones ticked, the current one highlighted. Returns the
step clicked (only steps already done can be), -1 if none.

## recordNav

The record navigator of a form: first, previous, "3 of 20", next, last, New, Delete and Save (`raNew`, `raSave`...).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![recordNav, normal](../controls/recordnav-normal.png) | ![recordNav, touch screen](../controls/recordnav-touch-screen.png) | ![recordNav, dark scheme](../controls/recordnav-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![recordNav, keyboard focus](../controls/recordnav-keyboard-focus.png) |

```nim
var recPos = 2

discard recordNav(recPos, 20, dirty = true)
```

**API**

```nim
proc recordNav*(pos: var int; count: int; dirty = false; canAdd = true;
                canDelete = true; key = ""): RecordAction {.discardable.}
```

The navigator of a form over records: first, previous, "Record 3 of
20" (type a number to go there), next, last, then New, Delete, Save and
Cancel (Save and Cancel while the record is `dirty`). `pos` is the
record shown (0-based); the moves change it. Ctrl+Home / Ctrl+End,
Ctrl+PageUp / Ctrl+PageDown move too. On phones it is shorter.

## findBar, findIn, replaceAllIn

A bar to find and replace text in: Enter or F3 the next match, Shift+F3 the one before, Esc closes it. The app does the finding with `findIn` and `replaceAllIn`.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![findBar, findIn, replaceAllIn, normal](../controls/findbar-normal.png) | ![findBar, findIn, replaceAllIn, touch screen](../controls/findbar-touch-screen.png) | ![findBar, findIn, replaceAllIn, dark scheme](../controls/findbar-dark-scheme.png) |

```nim
var findState = FindState(open: true, what: "cat", replacing: true)

discard findBar(findState)
```

**API**

```nim
proc findBar*(f: var FindState; key = ""): FindEvent
```

A bar to find (and replace) text in: Enter or F3 finds the next match,
Shift+Enter or Shift+F3 the previous one, Esc closes it. With
`replacing`, a second line replaces the match or all of them. The app
does the finding (`findIn`, `replaceAllIn`) on its text.

```nim
proc findIn*(text, what: string; start: int; matchCase = false; wholeWord = false;
             backwards = false; wrap = true): int
```

Where `what` is in `text` from `start` on (backwards: before it); it
goes round the end when `wrap`. -1 when it is not there.

```nim
proc replaceAllIn*(text: var string; what, with: string; matchCase = false;
                   wholeWord = false): int {.discardable.}
```

Replaces every match; returns how many.

## navMenu, navPanel

A site's menu across its top (0.99.44): its places, each with a chevron; the pointer on one opens its panel under it (a click on a touch screen; Enter or Space with the focus), kept while the pointer is on the place or the panel; Esc or a click elsewhere closes it. `navMenu` gives the place whose panel is open, -1 none; `navPanel` draws it (`beginNavPanel`, `endNavPanel` its two halves).

| Normal | Dark scheme |
|---|---|
| ![navMenu, navPanel, normal](../controls/navmenu-normal.png) | ![navMenu, navPanel, dark scheme](../controls/navmenu-dark-scheme.png) |

```nim
case navMenu(["Getting started", "Components", "Docs"])
of 0:
  navPanel(380, 110):
    label "Introduction", bold = true
    label "Install the kit and make a first app."
of 1:
  navPanel(380, 110):
    label "Buttons, fields, lists and charts."
else:
  discard
```

**API**

```nim
proc navMenu*(items: openArray[string]; key = ""): int
```

(0.99.44) A site's menu across its top: its places, each with a chevron; the pointer on one
opens its panel under it (a click on a touch screen; with the focus, Enter or Space) and it
stays while the pointer is on the place or the panel; Esc or a click elsewhere closes it. The
place whose panel is open, -1 none: draw it with `navPanel`.

```nim
template navPanel*(w, h: int; body: untyped)
```

(0.99.44) The panel of the place open in the `navMenu` drawn just before.

```nim
proc beginNavPanel*(w = 420; h = 200): bool
```

(0.99.44) Starts the open place's panel of `navMenu` under it: true while it shows -- its
links and words in it, then `endNavPanel`.

```nim
proc endNavPanel*()
```

(0.99.44) Ends a `beginNavPanel`.

---

[The guide](../controls.md) · Before: [Containers](containers.md) · Next: [Dialogs](dialogs.md)
