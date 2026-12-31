# App parts

[The guide](../controls.md) · Before: [Dialogs](dialogs.md) · Next: [Phone controls](phone-controls.md)

What an app is made of around its content: tool bars, the status bar,
windows in the window, docked panels, the shortcuts the user picks, the
settings page and the parts of a phone app.

## toolbar, toolButton, toolSeparator, toolSpace

A tool bar of small buttons; those that do not fit go into a "more" menu. `down` shows a button held in. `checked` (0.99.38) shows a set state -- its `checkedGlyph` (a filled star for an outlined one) in the accent's colour, or `tint`'s, on a clear face of its own in every look (0.99.47); a screen reader hears it pressed. `toolSeparator()` is a gap between groups, `toolSeparator(line = true)` an etched line in it; `toolSpace(20)` is room of your own, and `toolSpace()` all the room the bar has left -- what follows it is at the bar's right end. Its buttons are one stop of Tab, as in Windows: the arrows go along them, Home and End to the ends, Space or Enter presses the one lit (any run of tool buttons is so: a palette's tools); a window starts at its first box, not at its tool bar. F6 goes to it from the other parts of the window.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![toolbar, toolButton, toolSeparator, toolSpace, normal](../controls/toolbar-normal.png) | ![toolbar, toolButton, toolSeparator, toolSpace, touch screen](../controls/toolbar-touch-screen.png) | ![toolbar, toolButton, toolSeparator, toolSpace, dark scheme](../controls/toolbar-dark-scheme.png) |

More states:

| Mouse over | Pressed |
|---|---|
| ![toolbar, toolButton, toolSeparator, toolSpace, mouse over](../controls/toolbar-mouse-over.png) | ![toolbar, toolButton, toolSeparator, toolSpace, pressed](../controls/toolbar-pressed.png) |

```nim
toolbar:
  toolButton(pxNew, "New")
  toolButton(pxOpen, "Open")
  toolButton(pxSave, "Save")
  toolSeparator(line = true)
  toolButton(pxCut, "Cut")
  toolButton(pxCopy, "Copy")
  toolButton(pxPaste, "Paste", down = true)
  toolSpace()
  toolButton(pxHelp, "Help")
```

**API**

```nim
template toolbar*(body: untyped)
```

A bar of tool buttons below the menu bar.

```nim
proc toolButton*(ic: Icon; tip = ""; down = false;
                 enabled = true): bool {.discardable.}
```

A tool bar button with a 16x16 icon. `down` shows it pressed in.

```nim
proc toolButton*(label: string; tip = ""; down = false; bold = false;
                 enabled = true; size = 1.0; tint = Color(); checked = false;
                 checkedGlyph = ""): bool {.discardable.}
```

A tool bar button showing a short text, or an icon of the icon font
(`toolButton(nfCopy, "Copy", size = 1.3)`). (0.99.38) `tint`: its text's or glyph's colour;
`checked`: a state set -- a story saved, a filter on -- on the look's face of what is on
(0.99.47: the accent's; its glyph's colour alone before, little to who does not see the
colour), `checkedGlyph` in place of `label` (the same button, its focus
kept as it changes), in `tint` or the accent's colour, a screen reader told it is on
(Jamra's bookmark: `toolButton(nfBookmark, "Save", checked = saved, checkedGlyph =
nfBookmarkCheck)`).

```nim
proc toolSeparator*(line = false)
```

A gap between groups of tool buttons. `line`: an etched line in the
gap, as the tool bars after 3.1 have between their groups. With the glass effect each group
is a capsule of glass of its own -- Undo and Redo in one, Bold, Italic and Underline in
another --, a gap between them, no line.

```nim
proc toolSpace*(w = 0)
```

Room between tool buttons: `w` pixels of it, or -- 0 -- all the bar
has left, so what comes after it is at the bar's right end (a search
box, a Help button).

## window

A window of the system's own beside the app's: a tool palette, a second view for another monitor, a preview. It is laid out and drawn as the app's window is, with its own menus and dialogs, at the place in the frame the app draws it; its close button sets the `bool` to false, and it closes when it is no longer drawn. X11, Wayland, Windows and macOS open real windows; on phones, in the browser and on a screen without a desktop it is a dialog over the app.

*The window is the system's: it has the app's look inside a frame of the system's.*

```nim
var toolsOpen = true
var bold = false

if button("&Tools..."):
  toolsOpen = true
window(toolsOpen, "Tools", 240, 160):
  checkbox("&Bold", bold)
```

**API**

```nim
template window*(open: var bool; title: string; w, h: int; body: untyped)
```

A window of the system's own besides the app's, `w` x `h` design
pixels when it opens, shown while `open` is true: a tool palette, a
second view for another monitor, a preview. It is laid out and drawn
as the app's window is (menus, dialogs, tool bars in it are its own),
at the place in the frame the app draws it; its close button sets
`open` to false; it closes when it is no longer drawn. Where the
system has one window (phones, the browser) it is a dialog over the
app (`dialog`).

```nim
var toolsOpen = true
app "Editor", 800, 600:
  if menuItem("&Tools"): toolsOpen = true
  window(toolsOpen, "Tools", 240, 360):
    if button("&Bold"): bold = not bold
```

```nim
proc inWindow*(): bool
```

A window besides the program's own is being drawn (between
`beginWindow` and `endWindow`).

```nim
proc captionBar*()
```

The window's 3.1 title bar where the app draws it. Phones and tablets:
the system does not draw one there -- navy from the top of the screen
(under the status bar, whose icons turn white over it), the
control-menu box (zoom, minimize, close; also Alt+Space), the title,
and the minimize button where the system has one (Android); a window
besides the app's also gets the close button (`captionButtons`).
Desktops with the 3.1 frame on (`setClassicFrame`): the title bar
inside the sizing border, its control-menu box, its minimize, maximize
and close buttons. `app` calls it every frame; with the system's frame
it draws nothing. An app with its own frame loop that never calls it gets no room for a
title bar (`ui.captionLeft`).

## windowBox, inert, showMenu, hideMenu

A window drawn inside this one at a rectangle -- its menu bar, tool bar and status bar along the rectangle's edges, its dialogs and menus kept in it -- the way a designer or a guide shows a window. `inert` draws it without input (its dialogs do not take the window's); `showMenu` opens one of its menus as if it was clicked, `hideMenu` closes it again.

| Normal | Dark scheme |
|---|---|
| ![windowBox, inert, showMenu, hideMenu, normal](../controls/windowbox-normal.png) | ![windowBox, inert, showMenu, hideMenu, dark scheme](../controls/windowbox-dark-scheme.png) |

```nim
let frame = place(available(), 180)
windowFrame(frame, 4)
let box = inset(frame, 4)
inert:
  windowBox(box):
    let shown = showMenu(["&File"])
    menubar:
      menu "&File":
        discard menuItem("&Open...", "Ctrl+O")
        discard menuItem("E&xit")
      menu "&Help":
        discard menuItem("&Contents")
        discard menuItem("&About")
    hideMenu(shown)
    row:
      spring()
      label "A window in the window"
    discard button("OK")
    statusbar("Ready")
```

**API**

```nim
template windowBox*(r: Rect; body: untyped)
```

`body` laid out as a window of its own at `r`, inside this one: its
menu bar, tool bars and status bar along `r`'s edges, its content in
between, and `isCompact` and the size classes asking `r`'s width -- a
preview of a window (a designer's form, a guide's picture). Pair it with
`inert` when its controls should not take input.

```nim
template inert*(body: untyped)
```

`body` drawn without input: its controls are shown as they are but the
mouse, fingers and keys do not reach them, and a dialog or menu in it
does not take the window's input (a preview, a designer's form).

```nim
proc showMenu*(path: openArray[string]): MenuShown
```

Opens the menu bar's menu `path[0]` -- and in it the submenu `path[1]`
-- as if it had been clicked, for the menu bar drawn next: a designer
showing the menu whose items are being set, a tour of an app. The
titles are written as in `menu` and `submenu`; `hideMenu` puts back
what was open.

```nim
proc hideMenu*(s: MenuShown)
```

What was open before `showMenu` open again.

## barButton, setToolbarLook

Tool bar buttons with a picture and a label, shown as the bar's look says: icons only, or the text below or beside them (Explorer's "Text Labels"). An app can offer it as a setting.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![barButton, setToolbarLook, normal](../controls/barbutton-normal.png) | ![barButton, setToolbarLook, touch screen](../controls/barbutton-touch-screen.png) | ![barButton, setToolbarLook, dark scheme](../controls/barbutton-dark-scheme.png) |

```nim
setToolbarLook(blTextBelow)
toolbar:
  if barButton(pxBack, "Back"):
    discard
  if barButton(pxForward, "Forward"):
    discard
  toolSeparator()
  if barButton(pxCopy, "Copy", tip = "Copy (Ctrl+C)"):
    discard
  if barButton(pxDelete, "Delete"):
    discard
```

**API**

```nim
proc barButton*(pic: ButtonPic; label: string; tip = ""; down = false; enabled = true;
                look = blDefault): bool {.discardable.}
```

A tool bar button with a picture and a label, shown as the bar's look
(`toolbarLook`, Explorer's "Text Labels") or as `look` says.

```nim
proc barButton*(glyph: string; label: string; tip = ""; down = false; enabled = true;
                look = blDefault): bool {.discardable.}
```

`barButton` with a glyph of the icon font as its picture.

```nim
proc setToolbarLook*(look: ButtonLook)
```

Every tool bar's buttons from now on (blDefault: icon only). Cheap to
call every frame: only a change draws again.

## customizeToolbar

The Customize Toolbar dialog of Windows 95: the buttons the bar can have, the ones it has, their order, and how labels show. The app keeps the bar as a list of keys (`toolKeys`, `toolKeysText`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![customizeToolbar, normal](../controls/customizetoolbar-normal.png) | ![customizeToolbar, touch screen](../controls/customizetoolbar-touch-screen.png) | ![customizeToolbar, dark scheme](../controls/customizetoolbar-dark-scheme.png) |

```nim
var customizing = true
var barKeys = @["new", "open", "-", "print"]
var barLook = blTextBelow
let toolChoices = [ToolChoice(key: "new", label: "New", glyph: pxNew),
                   ToolChoice(key: "open", label: "Open", glyph: pxOpen),
                   ToolChoice(key: "save", label: "Save", glyph: pxSave),
                   ToolChoice(key: "print", label: "Print", glyph: pxPrint),
                   ToolChoice(key: "mail", label: "Mail", glyph: pxMail)]

if customizeToolbar(customizing, barKeys, toolChoices,
                    ["new", "open", "-", "print"], barLook):
  discard
```

**API**

```nim
proc customizeToolbar*(open: var bool; keys: var seq[string];
                       available: openArray[ToolChoice]; defaults: openArray[string];
                       look: var ButtonLook; title = "Customize Toolbar"): bool
```

The Customize Toolbar dialog while `open`. True when it changed the bar
(`keys`, in order) or the look of its labels (`look`).

```nim
proc toolKeys*(saved: string; defaults: openArray[string];
               available: openArray[ToolChoice]): seq[string]
```

The bar's buttons from a setting (keys joined by commas): keys the app
no longer has are left out; the defaults when there is no setting.

```nim
proc toolKeysText*(keys: openArray[string]): string
```

The bar's buttons as a setting.

## mdiArea, mdiWindow, mdiWindowMenu

Windows in the window, as in Program Manager: the 3.1 frame, moved by their title bars, sized by their edges, minimized to icons, maximized, Ctrl+F6 to the next. Keep each `MdiWindow` in a global. `mdiWindowMenu` fills a Window menu: Cascade, Tile and the windows.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![mdiArea, mdiWindow, mdiWindowMenu, normal](../controls/mdi-normal.png) | ![mdiArea, mdiWindow, mdiWindowMenu, touch screen](../controls/mdi-touch-screen.png) | ![mdiArea, mdiWindow, mdiWindowMenu, dark scheme](../controls/mdi-dark-scheme.png) |

```nim
var mdi1 = MdiWindow(title: "Accounts", r: rect(8, 8, 200, 110), open: true)
var mdi2 = MdiWindow(title: "Invoices", r: rect(120, 50, 200, 110), open: true)
var mdi3 = MdiWindow(title: "Notes", open: true, minimized: true)

mdiArea(-1):
  mdiWindow(mdi1):
    label "Cash   5,000"
    label "Bank  10,000"
  mdiWindow(mdi2):
    label "Invoice 42"
  mdiWindow(mdi3):
    label "Notes"
```

**API**

```nim
template mdiArea*(height: int; body: untyped)
```

A workspace for `mdiWindow`s: `mdiArea(-1): mdiWindow(w1): ...`.

```nim
template mdiArea*(height: int; key: string; body: untyped)
```

An area with its own windows when there are several (`key` names it
for `mdiCascade`, `mdiTile` and `mdiWindowMenu`).

```nim
template mdiWindow*(w: var MdiWindow; body: untyped)
```

A window of the `mdiArea` around it; `body` is its content (it
scrolls when taller than the window).

```nim
proc mdiWindowMenu*(key = "")
```

The items of a 3.1 Window menu (inside `menu "&Window":`): Cascade,
Tile, then the windows, the active one checked.

```nim
proc mdiCascade*(key = "")
```

Overlaps the windows of the area, each a title bar lower.

```nim
proc mdiTile*(key = "")
```

Lays the windows of the area side by side.

```nim
proc mdiActivate*(w: var MdiWindow; key = "")
```

Brings `w` to the front (restored when it was minimized).

## dockPanels: docked panels

Panels as today's Photoshop docks them, drawn as 1994 drew its palettes: columns of tabbed groups down the right of an `mdiArea`, a column folded to icons, panels dragged between groups or out into floating palettes. The `Dock` keeps where they are (`toJson`, `loadDock`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![dockPanels: docked panels, normal](../controls/dock-normal.png) | ![dockPanels: docked panels, touch screen](../controls/dock-touch-screen.png) | ![dockPanels: docked panels, dark scheme](../controls/dock-dark-scheme.png) |

```nim
var docDock = block:
  var dk = newDock()
  discard dk.addColumn()
  discard dk.addGroup(0, [dockPanel("props", "Properties", nfSliders),
                          dockPanel("info", "Info", nfInfo)], share = 45)
  discard dk.addGroup(0, [dockPanel("layers", "Layers", nfImageMultiple)],
                      share = 55)
  discard dk.addColumn(iconic = true)
  discard dk.addGroup(1, [dockPanel("history", "History", nfHistory),
                          dockPanel("swatches", "Swatches", nfPalette)])
  dk
var docWin = MdiWindow(title: "Untitled-1", r: rect(10, 10, 220, 150),
                       open: true)
var dockOpacity = 80
var layerOn = [true, true, false]

mdiArea(-1, "work"):
  mdiWindow(docWin):
    label "The document"
  discard dockPanels(docDock, "work", proc (key: string) =
    case key
    of "props":
      label "Opacity:"
      slider(dockOpacity, 0, 100)
    of "layers":
      for i, n in ["Text", "Shapes", "Background"]:
        checkbox(n, layerOn[i])
    else:
      label("The " & key & " panel"))
```

**API**

```nim
proc dockPanels*(d: Dock; area = ""; body: proc (key: string); menu: proc (key: string) = nil): DockEvent
```

Draws the dock down the right of the `mdiArea` named `area` (call it
inside, after the documents' windows), its floating palettes, and
what a drag of a panel shows. `body(key)` draws a panel (in a column
laid out as a palette's: `place`, `row`, the widgets); `menu(key)` its
menu's items (`menuItem`...), Close and Close Tab Group after them.
`left` says where the documents' room ends.

```nim
proc newDock*(): Dock
```

An empty dock (add columns and groups, or `loadDock`).

```nim
proc addColumn*(d: Dock; width = 0; iconic = false): DockColumn {.discardable.}
```

A column at the left of the others.

```nim
proc addGroup*(d: Dock; col: int; panels: openArray[DockPanel]; share = 100; sel = 0;
               folded = false): DockGroup {.discardable.}
```

A group of `panels` at the bottom of column `col`.

```nim
proc dockPanel*(key, title: string; icon = ""): DockPanel
```

A panel to put in a group.

```nim
proc panelHeader*(r: Rect; id: Id; dir: Dir; tip = ""; side = hsRight): bool
```

The strip at the top of a docked column or a toolbar, as today's
Photoshop has it, in the title bar's color (navy in 3.1) with a double
arrow pointing `dir` (white): true when the arrows are clicked (a
column collapsed to icons or opened, a toolbar one column or two).

## paletteTabs

The tabs of a palette that holds several (Layers, Channels, Paths): the one shown joined to the palette, the others behind it, and the arrow of the palette's menu.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![paletteTabs, normal](../controls/palettetabs-normal.png) | ![paletteTabs, touch screen](../controls/palettetabs-touch-screen.png) | ![paletteTabs, dark scheme](../controls/palettetabs-dark-scheme.png) |

```nim
var palTab = 0

discard paletteTabs(["Layers", "Channels", "Paths"], palTab)
```

**API**

```nim
proc paletteTabs*(labels: openArray[string]; sel: var int; menu = true): tuple[changed, menu: bool]
```

The tabs of a palette that holds several (Brushes and Options,
Layers, Channels and Paths...): the one shown joined to the palette,
the others behind it; with `menu`, the little arrow at the right that
opens the palette's menu (`menu` reported). (The docked panels' look:
`paletteTabFace`.)

## keymapEditor, keymapPressed

Shortcuts the user picks: a `Keymap` holds the app's defaults and the user's changes; `keymapEditor` lets them change them; `keymapPressed` says which command's keys were pressed.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![keymapEditor, keymapPressed, normal](../controls/keymap-normal.png) | ![keymapEditor, keymapPressed, touch screen](../controls/keymap-touch-screen.png) | ![keymapEditor, keymapPressed, dark scheme](../controls/keymap-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![keymapEditor, keymapPressed, keyboard focus](../controls/keymap-keyboard-focus.png) |

```nim
var keys = Keymap(defaults: @[("Ctrl+N", "New"), ("Ctrl+O", "Open"),
                              ("Ctrl+S", "Save"), ("Ctrl+P", "Print")])

keymapEditor(keys, ["New", "Open", "Save", "Save As", "Print"], height = 120)
case keymapPressed(keys)
of "Save":
  discard
else:
  discard
```

**API**

```nim
proc keymapEditor*(km: var Keymap; commands: openArray[string]; height = 260): bool {.discardable.}
```

Rows to change the shortcuts: the commands (with theirs), the one
chosen's box -- press the keys -- and Use Default. True when one
changed.

```nim
proc keymapPressed*(km: Keymap): string
```

The command whose shortcut was pressed this frame ("" none); the key
is used.

```nim
proc keyFor*(km: Keymap; command: string): string
```

The shortcut of `command` ("" none).

```nim
proc setKey*(km: var Keymap; command, keys: string)
```

`command`'s shortcut made `keys` (taken off the command that had it).

```nim
proc storeKeymap*(s: var Settings; km: Keymap; prefix = "keys.")
```

The user's shortcuts into `s` (the defaults are not kept).

```nim
proc restoreKeymap*(s: Settings; km: var Keymap; prefix = "keys.")
```

The user's shortcuts back from `s` (as `storeKeymap` put them).

## settingToggle, settingChoice, settingSlider, settingCombo, settingButtons, settingLink

The rows of a settings page, as a phone's or the 3.1 Control Panel's: a title, a line under it and its control at the right. `settingButtons(..., chosen = i)` (0.99.38) shows which of its buttons is the setting now, in the accent's colours.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![settingToggle, settingChoice, settingSlider, settingCombo, settingButtons, settingLink, normal](../controls/settings-normal.png) | ![settingToggle, settingChoice, settingSlider, settingCombo, settingButtons, settingLink, touch screen](../controls/settings-touch-screen.png) | ![settingToggle, settingChoice, settingSlider, settingCombo, settingButtons, settingLink, dark scheme](../controls/settings-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![settingToggle, settingChoice, settingSlider, settingCombo, settingButtons, settingLink, keyboard focus](../controls/settings-keyboard-focus.png) |

```nim
var setOn = true
var setChoice = 1
var setLevel = 60
var setCombo = 0

settingToggle("Notifications", setOn, "For new messages")
discard settingChoice("Sync", ["Hourly", "Daily", "Never"], setChoice)
discard settingSlider("Brightness", setLevel, 0, 100, suffix = "%")
discard settingCombo("Color scheme", ["Classic", "Ocean", "Desert"], setCombo)
discard settingButtons("Cache", ["Clear"], "12 MB")
```

**API**

```nim
proc settingToggle*(title: string; v: var bool; detail = "";
                    enabled = true): bool {.discardable.}
```

A settings row: a title, a line or two of detail, and a switch at the
right; a click anywhere on the row flips it. True when it changed. In a `tableGroup`: a
row of it, as a phone's settings have them (`tableSwitch`, with the detail under the
title). The row is known by its title, so `v` may be a local filled from the app's settings
every frame.

```nim
proc settingChoice*(title: string; options: openArray[string]; v: var int;
                    detail = ""; enabled = true): bool {.discardable.}
```

A settings row with a choice of a few (segmented buttons), under the
title when the row is narrow.

```nim
proc settingSlider*(title: string; v: var int; lo, hi: int; detail = "";
                    suffix = ""; enabled = true; usual = low(int)): bool {.discardable.}
```

A settings row with a slider and its value ("120%"). (0.99.52) A press on the value types it -- Enter
or a press elsewhere takes it, Esc leaves it as it was --; `usual`: what two quick presses on the
slider bring back.

```nim
proc settingButtons*(title: string; buttons: openArray[string]; detail = "";
                     enabled = true; chosen = 0): int
```

A settings row with buttons (`["Smaller", "Normal", "Larger"]`);
which was clicked (1-based), 0 if none. (0.99.38) `chosen`: the one in force (1-based; 0:
none), in the accent's colours -- a preset of text sizes shows which is on (Jamra's).

```nim
proc settingCombo*(title: string; options: openArray[string]; v: var int;
                   detail = ""; enabled = true): bool {.discardable.}
```

A settings row with a drop-down list at the right (a choice of many). In a `tableGroup`: a
row of it with the chosen one at its end and a chevron, as a phone's settings have them --
a tap shows the choices on a page of their own (a dialog where dialogs are windows), a check
by the chosen one; "Name (what it is)" is shown as the name, what it is under it.

```nim
proc settingLink*(title: string; detail = ""; glyph = nfChevronRight;
                  enabled = true): bool
```

A settings row that leads somewhere (another page, a dialog): true
when clicked. In a `tableGroup`: a row of it with a chevron, lit while it is pressed.

## Settings rows in a tableGroup

The same rows in a `tableGroup`, as a phone's settings are: a switch's row, a choice's row with the chosen one at its end and a chevron -- a tap shows the choices on a page of their own (a dialog where dialogs are windows), a check by the chosen one --, a row that leads somewhere; the details gray under the titles. `appearanceSettings` puts its rows in groups by itself with touch sizes in Glass and Gloss, the sizes with - and +.

| Gloss | Glass |
|---|---|
| ![Settings rows in a tableGroup: Gloss](../controls/settingsgroup-gloss.png) | ![Settings rows in a tableGroup: Glass](../controls/settingsgroup-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![Settings rows in a tableGroup: Gloss, dark](../controls/settingsgroup-gloss-dark.png) | ![Settings rows in a tableGroup: Harmony](../controls/settingsgroup-harmony.png) |

```nim
var mailOn = true
var checkEvery = 1

tableGroup("New Mail", "Kept as they are changed."):
  settingToggle("Notifications", mailOn, "For new messages")
  discard settingCombo("Check every", ["1 minute", "5 minutes", "15 minutes"],
                       checkEvery)
  discard settingLink("Signature", "Sent from my phone")
```

**API**

```nim
proc settingToggle*(title: string; v: var bool; detail = "";
                    enabled = true): bool {.discardable.}
```

A settings row: a title, a line or two of detail, and a switch at the
right; a click anywhere on the row flips it. True when it changed. In a `tableGroup`: a
row of it, as a phone's settings have them (`tableSwitch`, with the detail under the
title). The row is known by its title, so `v` may be a local filled from the app's settings
every frame.

```nim
proc settingCombo*(title: string; options: openArray[string]; v: var int;
                   detail = ""; enabled = true): bool {.discardable.}
```

A settings row with a drop-down list at the right (a choice of many). In a `tableGroup`: a
row of it with the chosen one at its end and a chevron, as a phone's settings have them --
a tap shows the choices on a page of their own (a dialog where dialogs are windows), a check
by the chosen one; "Name (what it is)" is shown as the name, what it is under it.

```nim
proc settingLink*(title: string; detail = ""; glyph = nfChevronRight;
                  enabled = true): bool
```

A settings row that leads somewhere (another page, a dialog): true
when clicked. In a `tableGroup`: a row of it with a chevron, lit while it is pressed.

## animated

A number that glides to where it is asked to be: when `target` changes, the value goes from where it was to it in `ms` (fast, then slowing), a frame at a time -- a panel sliding in, a bar growing, a glow fading; `start` makes it glide from there the first time (a total counting up as its page opens). At once when the user asked for less movement. Each call is its own value, by where it is in the code (`key` for one in a loop). `easedSince(start, ms, delay)` is a timeline of a page's own: things that follow one another, each with its delay.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![animated, normal](../controls/animated-normal.png) | ![animated, touch screen](../controls/animated-touch-screen.png) | ![animated, dark scheme](../controls/animated-dark-scheme.png) |

```nim
var barOn = true

if button(if barOn:
  "&Narrow"
else:
  "&Widen"):
  barOn = not barOn
let r = place(0, 14)
fill(rect(r.x, r.y, int(r.w.float *
    animated(if barOn:
  0.8
else:
  0.2, 300)), r.h), ui.theme.select)
```

**API**

```nim
template animated*(target: float; ms = 200; key = ""; start = NaN): float
```

`target`, reached smoothly: when it changes, the value glides from
where it was to it in `ms` milliseconds (fast at first, then slowing),
a frame at a time; at once when the user asked for less movement
(`smoothScrolling` off). The first time it is `target` at once -- or,
with `start`, glides there from `start` (a score counting up as its
page opens). Each call is its own value, by where it is in the code
(and `key`, for one call in a loop):

```nim
let x = animated(if panelOpen: 0.0 else: -260.0)   # a panel sliding in
let a = animated(if hovering: 1.0 else: 0.0, 120)  # a glow fading
let n = animated(score.float, 800, start = 0)      # counting up
```

```nim
proc animatedAt*(id: Id; target: float; ms: int; start = NaN): float
```

`animated` for a value of your own id (`idOf`).

```nim
proc easeOut*(t: float): float
```

0 .. 1 eased as `animated` moves: fast at first, then slowing (`t`
kept in 0 .. 1).

```nim
proc easedSince*(start: int; ms: int; delay = 0): float
```

How far a movement that began at `start` (a `ui.now`: when a page
opened) is, 0 .. 1 eased (`easeOut`): 0 for `delay` milliseconds,
then 1 after `ms` more -- frames asked for until then. Things that
follow one another take delays of their own (a bar a year, each 140
ms after the one before). 1 at once when the user asked for less
movement (`smoothScrolling` off).

## sprung, presence, glided, dragSnap, staggered, fixedSteps

Movement as a thing moves (`retroui/motion`). `sprung` reaches its target as a spring does: sent somewhere else half way, it turns with the speed it has (`springSmooth`, `springSnappy`, `springBouncy`). `presence` is a box that comes in and goes out -- still drawn while it goes. `glided` draws a box the layout moved gliding there from where it was (a scroll moves it at once). `dragSnap` follows the pointer and, let go, springs with its throw to the nearest point. `staggered` brings a list's rows in one after another; `fixedSteps` counts a simulation's steps whatever the frame rate. Each keeps its state by where it is in the code (`key` in a loop); frames come only while something moves, and with less movement asked each is at its end at once. The gallery's Forms & Code > Motion page has them all.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![sprung, presence, glided, dragSnap, staggered, fixedSteps, normal](../controls/motion-normal.png) | ![sprung, presence, glided, dragSnap, staggered, fixedSteps, touch screen](../controls/motion-touch-screen.png) | ![sprung, presence, glided, dragSnap, staggered, fixedSteps, dark scheme](../controls/motion-dark-scheme.png) |

```nim
var noteOn = true
var apps = @["Mail", "Files", "Atelier"]

let x = sprung(if noteOn:
  200.0
else:
  0.0, springBouncy)
let lane = place(0, 24)
fill(rect(lane.x + int(x), lane.y, 40, 24), ui.theme.select)
let p = presence(noteOn)
if p.present:
  label("Saved", color = ui.theme.text)
for name in apps:
  let r = glided(place(0, 20), key = name)
  fill(r, ui.theme.face2)
  text(r.x + 4, r.y + 3, name, ui.theme.text)
```

**API**

```nim
template sprung*(target: float; spec = springSmooth; key = ""; start = NaN): float
```

`target`, reached as a spring would (`Spring`: `springSmooth`, `springSnappy`,
`springBouncy`): sent somewhere else on the way, it turns from where it is with the speed
it has -- no stop and start again as `animated` does. The first time it is `target` at
once, or springs there from `start`. Each call is its own value, by where it is in the code
(and `key`, for one call in a loop).

```nim
proc sprungAt*(id: Id; target: float; spec = springSmooth; start = NaN): float
```

`sprung` for a value of your own id (`idOf`).

```nim
template presence*(shown: bool; ms = 180; msOut = -1; key = ""; enter = false): Presence
```

A box that comes in when `shown` turns true and goes out when it turns false -- still
drawn, `present`, until it is out: a toast, a menu, a row deleted. `t` goes 0 to 1 in `ms`
milliseconds (out in `msOut`, -1 the same), eased; move and fade the box by it. The first
time it is where `shown` says at once, unless `enter` (a row just added: it comes in).

```nim
let p = presence(saved)
if p.present:
  let r = rect(x, int(mix(-40.0, 12.0, p.t)), 220, 32)
  fill(r, withAlpha(ui.theme.tip, uint8(255 * p.t)))
```

```nim
proc presenceAt*(id: Id; shown: bool; ms = 180; msOut = -1; enter = false): Presence
```

`presence` for a box of your own id (`idOf`).

```nim
template glided*(r: Rect; key = ""; spec = springSmooth): Rect
```

Where to draw a box the layout put at `r`: when the layout puts it somewhere else (a row
moved up a list, a card to another column, a window made wider), it springs there from
where it was. Its place is taken in the row or column it is in, so a scroll moves it at
once. A box in a loop takes the `key` of what it shows (its name, not its index: the row
keeps its key when it moves).

```nim
for t in tasks:
  let r = glided(place(dp(240), dp(28)), key = t.name)
  drawTask(r, t)
```

```nim
proc glidedAt*(id: Id; r: Rect; origin: (int, int) = (0, 0); spec = springSmooth): Rect
```

`glided` for a box of your own id (`idOf`), its place taken from `origin` (what moving it
does not glide: a scroll).

```nim
template dragSnap*(r: Rect; snaps: openArray[(int, int)] = []; key = ""; spec = springSnappy): Drag
```

A box at `r` that a mouse or a finger drags: it follows the pointer, and let go it springs
-- with the speed it was thrown at -- to the nearest of `snaps` (top left corners), and
stays there; with none, back to `r`. Draw it at `.r`; `.snapped` says which point it is
at (keep it: the box's new place). Its place is taken in the row or column it is in, so
a scroll moves it at once.

```nim
let d = dragSnap(place(dp(64), dp(64)), [(20, 300), (200, 300)])
fill(d.r, if d.dragging: ui.theme.select else: ui.theme.face)
```

```nim
proc dragSnapAt*(id: Id; r: Rect; snaps: openArray[(int, int)]; origin: (int, int) = (0, 0);
                 spec = springSnappy; throw = 0.12): Drag
```

`dragSnap` for a box of your own id (`idOf`); its springs kept from `origin` (what moving
it does not spring: a scroll).

```nim
template staggered*(i: int; ms = 220; step = 40; maxDelay = 400; key = ""): float
```

How far row `i` of a list that has just come into view is in, 0 .. 1: each row `step`
milliseconds after the one before (no more than `maxDelay`), `ms` to come in. All the rows
of one call share when the list came; not shown for half a second, it comes in again.

```nim
for i, m in mails:
  let a = staggered(i)
  let r = place(dp(300), dp(40))
  drawMail(rect(r.x + int(24 * (1 - a)), r.y, r.w, r.h), m, alpha = a)
```

```nim
template fixedSteps*(stepMs = 1000 / 60; running = true; maxSteps = 8; key = ""): tuple[n: int; alpha: float]
```

How many steps of `stepMs` milliseconds a simulation (a game, physics) takes this frame,
whatever the frame rate: the time since the last frame, plus what was left over, in whole
steps -- `alpha` is how far into the next one this frame is (draw between the last two
states by it). No more than `maxSteps` at once (a slow frame drops time, not the app);
while `running`, frames come at the step's pace; not running, nothing is counted. Less
movement does not change it: a simulation is not a decoration.

```nim
proc mix*(a, b, t: float): float {.inline.}
```

From `a` (t 0) to `b` (t 1).

```nim
proc mix*(a, b: Rect; t: float): Rect
```

A box between `a` (t 0) and `b` (t 1).

```nim
proc reducedMotion*(): bool
```

Less movement is asked (the system's setting when the app started, or `smoothScrolling`
turned off): every movement here is at its end at once.

```nim
proc layoutOrigin*(): (int, int)
```

The top left corner of the row or column being laid out (where it is
now: scrolled with its page).

## easedTo, movingAt

A value that goes to its target in `ms` along a `Curve` (`cvCubic`, `cvBack`, `cvBounce`...), from where it is when the target changes: frames are asked for only while it moves, and with less movement asked (`reducedMotion`) it is there at once. `easedToAt` takes an id of your own -- the same id from anywhere is the same value; `movingAt(id)` says whether a value (`easedToAt`, `sprungAt` or `animatedAt`) is still on its way: draw again what moves with it, keep what does not.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![easedTo, movingAt, normal](../controls/easedto-normal.png) | ![easedTo, movingAt, touch screen](../controls/easedto-touch-screen.png) | ![easedTo, movingAt, dark scheme](../controls/easedto-dark-scheme.png) |

```nim
var easedOpen = true

if button(if easedOpen:
  "&Close"
else:
  "&Open"):
  easedOpen = not easedOpen
let w = easedTo(if easedOpen:
  1.0
else:
  0.15, 400, cvBack)
let r = place(0, 14)
fill(rect(r.x, r.y, int(float(r.w) * clamp(w, 0.0, 1.2)), r.h), ui.theme.select)
```

**API**

```nim
template easedTo*(target: float; ms = 250; curve = cvCubic; side = easeEnd; key = "";
                  start = NaN): float
```

`target`, reached in `ms` milliseconds along `curve` (`Curve`: `cvCubic`, `cvBack`,
`cvBounce`...): when it changes, the value goes from where it is to it. Frames are asked
for only while it moves; with less movement asked (`reducedMotion`) it is there at once.
The first time it is `target` at once, or goes there from `start`. Each call is its own
value, by where it is in the code (and `key`); `easedToAt` takes an id of your own.

```nim
proc easedToAt*(id: Id; target: float; ms = 250; curve = cvCubic; side = easeEnd;
                start = NaN): float
```

`easedTo` for a value of your own id (`idOf("knob")`): the same id from anywhere in the
code is the same value.

```nim
proc movingAt*(id: Id): bool
```

A value of id `id` -- `easedToAt`, `sprungAt` or `animatedAt` -- is still on its way: draw
what moves with it again (a canvas's layer), keep what does not.

```nim
proc animatingAt*(id: Id): bool
```

The value `animatedAt(id, ...)` moves is still on its way (a frame more is coming).

## appearanceSettings

The look of every app in a few rows: the color scheme, the size of everything, the size of the text -- the system's to begin with, marked so, A- and A+ smaller and larger from there, A back to it --, controls for a mouse or fingers, the window's frame, the title bars' buttons and the font. `app`'s `look` keeps the user's choice by itself (the text's as a step from the system's, followed as the system's changes).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![appearanceSettings, normal](../controls/appearance-normal.png) | ![appearanceSettings, touch screen](../controls/appearance-touch-screen.png) | ![appearanceSettings, dark scheme](../controls/appearance-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![appearanceSettings: Gloss](../controls/appearance-gloss.png) | ![appearanceSettings: Glass](../controls/appearance-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![appearanceSettings: Gloss, dark](../controls/appearance-gloss-dark.png) | ![appearanceSettings: Harmony](../controls/appearance-harmony.png) |

```nim
appearanceSettings()
```

**API**

```nim
proc appearanceSettings*(): bool {.discardable.}
```

Settings rows for how every app looks: the color scheme, the look of the controls
(`uiLook`: Classic, Glass or Gloss), the size of
everything, the size of the text, the size of controls (for a mouse
or fingers), the window's frame (on desktops: the system's or Windows
3.1's), the title bars' buttons (`captionButtons`) and the font. In an
Android or iOS app only the look, its colors, the sizes and the font. With touch sizes in
Glass or Gloss: in groups, as a phone's settings are -- a choice a row with a
chevron and a page of its own, the sizes with - and +. True
when something changed (store them with
`storeAppearance`; `app`'s `look` keeps them by itself).

```nim
proc storeAppearance*(s: var Settings)
```

Puts the look the user chose (colors, sizes, font, the title bars'
buttons) into `s`.

```nim
proc restoreAppearance*(s: Settings)
```

Brings back the look `storeAppearance` stored -- none of it in a test's run (`setTestMode`).

## avatar, factList

A person's initials in a colored circle (true when clicked), and facts as name and value lines.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![avatar, factList, normal](../controls/avatar-normal.png) | ![avatar, factList, touch screen](../controls/avatar-touch-screen.png) | ![avatar, factList, dark scheme](../controls/avatar-dark-scheme.png) |

```nim
row:
  avatar("Sultan Al-Said")
  avatar("Maryam Ali")
  col:
    factList({"Orders": "10", "Best month": "May"})
```

**API**

```nim
proc avatar*(name: string; size = 0; color = Color()): bool {.discardable.}
```

A round badge with someone's initials, in a color of their own (from
the name); true when clicked.

```nim
proc initialsOf*(name: string): string
```

"Sultan Al-Said" -> "SA" (the first letters of the first two words).

```nim
proc factList*(facts: openArray[(string, string)]; w = 0)
```

Label / value lines as a widget: `factList({"Size": "4.5 KB",
"Modified": "today"})`; long values wrap under themselves.

## descriptionList

Labels and their values in one to ten columns, a row at a time (0.99.35): an item takes `spans[i]` columns, the last of a row the rest of it; plain, each label small over its value, or `bordered`, a table of label and value cells. Values wrap.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![descriptionList, normal](../controls/descriptionlist-normal.png) | ![descriptionList, touch screen](../controls/descriptionlist-touch-screen.png) | ![descriptionList, dark scheme](../controls/descriptionlist-dark-scheme.png) |

```nim
descriptionList({"Name": "Sultan Al Isaiee", "Town": "Muscat",
                 "Plan": "Business",
                 "Address": "Way 3021, building 14, Al Khuwair"}, columns = 3,
                spans = [1, 1, 1, 3])
descriptionList({"Invoice": "INV-2026-114", "Due": "31 Dec 2026",
                 "Amount": "1,250.000 OMR", "Status": "Paid"}, columns = 2,
                bordered = true)
```

**API**

```nim
proc descriptionList*(items: openArray[(string, string)]; columns = 2; bordered = false;
                      spans: openArray[int] = []; w = 0)
```

(0.99.35) Labels and their values in `columns` columns (1 to 10), a row at a time: an item
takes `spans[i]` columns (1 when not given), the last of a row the rest of it. Plain: each
label small and gray over its value; `bordered`: a table, each label in a shaded cell beside
its value. Values wrap.

## avatarGroup, badge, badgeDot, keyCaps, copyButton

People overlapping in a row, the rest a "+3" (`avatarGroup`, the one clicked); a count as a badge, "99+" past its `max`, none for 0, and a dot on the control before it (`badgeDot`); a shortcut as keys (`keyCaps("Ctrl+Shift+P")`); a button that copies a text, a check for two seconds after (`copyButton`). 0.99.35.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![avatarGroup, badge, badgeDot, keyCaps, copyButton, normal](../controls/avatargroup-normal.png) | ![avatarGroup, badge, badgeDot, keyCaps, copyButton, touch screen](../controls/avatargroup-touch-screen.png) | ![avatarGroup, badge, badgeDot, keyCaps, copyButton, dark scheme](../controls/avatargroup-dark-scheme.png) |

```nim
row:
  discard avatarGroup(["Sultan Al Isaiee", "Maryam Ali", "Ahmed Said",
                       "Huda Salim", "Khalid Omar", "Noor Hamed", "Salim Nasser"],
                      limit = 4)
  badge(7)
  badge(150)
  button("Inbox")
  badgeDot()
row:
  keyCaps("Ctrl+Shift+P")
  label("INV-2026-114")
  copyButton("INV-2026-114")
```

**API**

```nim
proc avatarGroup*(names: openArray[string]; limit = 4; size = 0): int
```

(0.99.35) People's avatars overlapping in a row, at most `limit` of them, the rest a gray
"+3"; each ringed in the window's colour. The index of the one clicked (`limit`: the "+3"),
else -1.

```nim
proc badge*(s: string; bg = Color(); fg = Color())
```

A small rounded count or status label ("3", "NEW"): red, the scheme's own red (`Theme.bad`) where it names one, its
words white or black, whichever reads -- or in the colours given.

```nim
proc badge*(count: int; max = 99; bg = Color(); fg = Color())
```

(0.99.35) A count as a badge -- past `max`, "99+" --; none at all for 0.

```nim
proc badgeDot*(r = Rect(); color = Color(); size = 0)
```

(0.99.35) A dot at the top right of `r` -- the control placed last when none is given --,
something new there; a ring of the window's colour round it. Takes no room.

```nim
proc keyCaps*(keys: string; size = 0.9)
```

(0.99.35) A shortcut as keys to press -- "Ctrl+Shift+P" three caps side by side --, as a
menu or a help page shows it.

```nim
proc copyButton*(text: string; tip = "Copy"; key = ""): bool {.discardable.}
```

(0.99.35) A small button that puts `text` on the clipboard: its icon a check for two seconds
after, its tip "Copied". `key`: told apart from another copying the same text. True when
clicked.

## bottomNav, fab

The parts of a phone app: the navigation bar at the bottom and the round floating button. `bottomNav(..., transition = ptSlide)` with `navPages(page): body` (0.99.32) draws the page going and the page coming together as the place changes, slid or faded.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![bottomNav, fab, normal](../controls/bottomnav-normal.png) | ![bottomNav, fab, touch screen](../controls/bottomnav-touch-screen.png) | ![bottomNav, fab, dark scheme](../controls/bottomnav-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![bottomNav, fab: Gloss](../controls/bottomnav-gloss.png) | ![bottomNav, fab: Glass](../controls/bottomnav-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![bottomNav, fab: Gloss, dark](../controls/bottomnav-gloss-dark.png) | ![bottomNav, fab: Harmony](../controls/bottomnav-harmony.png) |

```nim
var nav = 0

label "Content"
discard bottomNav([(pxHome, "Home"), (pxSearch, "Search"), (pxUser, "Me")], nav)
discard fab(nfPlus, "New")
```

**API**

```nim
proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                badges: openArray[string]; search = -1; transition = ptNone): bool {.discardable.}
```

`bottomNav` with a badge on the places that have news: a number in a red capsule at the top
of the glyph ("3" unread; "" none). Numbers only, as the guide says -- for what the user
would like to know of but needn't see at once. `search`: the place that is search -- with
the glass effect a round button of its own at the bar's end, apart from the others.

```nim
proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                transition = ptNone): bool {.discardable.}
```

The navigation bar of a phone app at the bottom of the window: a glyph
and a label per place (`[(nfHome, "Home"), (nfSearch, "Search")]`).
Call it before the content (like `statusbar`). True when `sel` changed.
While the on-screen keyboard is up it is left out, as phone apps leave it (`keyboardUp`).
`transition` (0.99.32): how `navPages` changes the pages it draws -- faded, slid.

```nim
proc fab*(glyph: string; tip = ""; color = Color()): bool
```

The round "floating action button" at the bottom right, over the
content (the main action of a screen: new message, add item). Call it
after the status or navigation bar and before the content.

```nim
template navPages*(page: int; body: untyped)
```

The pages of a `bottomNav` or a `navRail` (0.99.32): `body` draws the page `navPage` -- while
`page` changes, twice, the page going and the page coming together, as the `bottomNav`'s or `navRail`'s `transition` has
them (`navTransition`) (faded, slid the way the places are in order) for a page's movement (`motionFor`,
`mkPage`); the one going takes no input. At once with less movement asked.

```nim
discard bottomNav([(nfHome, "Home"), (nfCog, "Settings")], page, transition = ptSlide)
navPages(page):
  case navPage
  of 0: homePage()
  else: settingsPage()
```

## scrollPage

A page that scrolls, its parts in a column of a reading width: on a phone the whole width less the side margins, on a tablet or a computer a column 600 dp wide at most, in the middle; room at its end. `scrollPage(key, maxW, margin, bottomPad): body` (all three, in order) sets them; `scrollPageBegin` and `scrollPageEnd` for code of your own between (0.99.34).

| Gloss | Glass |
|---|---|
| ![scrollPage: Gloss](../controls/scrollpage-gloss.png) | ![scrollPage: Glass](../controls/scrollpage-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![scrollPage: Gloss, dark](../controls/scrollpage-gloss-dark.png) | ![scrollPage: Harmony](../controls/scrollpage-harmony.png) |

```nim
var shotNotify = true

scrollPage("shotpage", 300, 16, 16):
  label "Settings", bold = true
  paragraph "A column of a reading width in the middle of a wide window, and a page that scrolls when it is long."
  checkbox("&Notifications", shotNotify)
  discard button("&Sign out")
```

**API**

```nim
template scrollPage*(key: string; body: untyped)
```

(0.99.34) A page that scrolls, its parts in a column of a reading width: on a phone (compact)
the whole width less the side margins, on a tablet or a computer a column `maxW` wide at most
(600 dp), in the middle; room at its end. Its place is kept by `key`; it works inside
`navPages`. `scrollPage(key, maxW, margin, bottomPad): body` -- all three, in order -- for the
column's width (dp), the side margins (dp; -1: 16 on a phone, 24 else) and the room at the end.

```nim
scrollPage("settings"):
  largeTitle("Settings")
  tableGroup("Colors"): ...
```

```nim
template scrollPage*(key: string; maxW, margin, bottomPad: int; body: untyped)
```

(0.99.34) `scrollPage` with its column's width, its side margins and the room at its end, all
three in order (a named one before the body would not be taken).

```nim
proc scrollPageBegin*(key: string; maxW = 600; margin = -1)
```

(`scrollPage`'s start)

```nim
proc scrollPageEnd*(bottomPad = 16)
```

(`scrollPage`'s end: its parts' height, and room after them)

## bottomNav with badges and a search place

`bottomNav(items, sel, badges, search)`: a number in a red capsule on the places that have news (numbers only), and the search place -- with the glass effect -- a round button of its own at the bar's end. `tabBarMinimizes`: the floating bar shrinks to the chosen place while the page scrolls down.

| Gloss | Glass |
|---|---|
| ![bottomNav with badges and a search place: Gloss](../controls/bottomnavbadges-gloss.png) | ![bottomNav with badges and a search place: Glass](../controls/bottomnavbadges-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![bottomNav with badges and a search place: Gloss, dark](../controls/bottomnavbadges-gloss-dark.png) | ![bottomNav with badges and a search place: Harmony](../controls/bottomnavbadges-harmony.png) |

```nim
var navPlace = 0

bottomNav([(nfHome, "Home"), (nfEnvelope, "Mail"), (nfCog, "Settings"),
           (nfSearch, "Search")], navPlace, ["", "3", "", ""], search = 3)
label "Inbox"
```

**API**

```nim
proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                badges: openArray[string]; search = -1; transition = ptNone): bool {.discardable.}
```

`bottomNav` with a badge on the places that have news: a number in a red capsule at the top
of the glyph ("3" unread; "" none). Numbers only, as the guide says -- for what the user
would like to know of but needn't see at once. `search`: the place that is search -- with
the glass effect a round button of its own at the bar's end, apart from the others.

```nim
proc bottomNav*(items: openArray[(string, string)]; sel: var int;
                transition = ptNone): bool {.discardable.}
```

The navigation bar of a phone app at the bottom of the window: a glyph
and a label per place (`[(nfHome, "Home"), (nfSearch, "Search")]`).
Call it before the content (like `statusbar`). True when `sel` changed.
While the on-screen keyboard is up it is left out, as phone apps leave it (`keyboardUp`).
`transition` (0.99.32): how `navPages` changes the pages it draws -- faded, slid.

## captionBar

The window's 3.1 title bar where the app draws it: on phones and tablets, and on desktops with the 3.1 frame. `app` calls it every frame, so an app has nothing to do. A phone app with a bar of its own leaves it out: `setTitleBar(false)` (or `app(..., caption = false)`, 0.99.38) -- the status bar's band kept in the glass looks, the content from there (`titleBarShown()`). See [The window's frame](looks.md#the-windows-frame).

*Drawn with the window's frame: see the pictures in [The window's frame](looks.md#the-windows-frame).*

```nim
captionBar()
```

**API**

```nim
proc captionBar*()
```

The window's 3.1 title bar where the app draws it. Phones and tablets:
the system does not draw one there -- navy from the top of the screen
(under the status bar, whose icons turn white over it), the
control-menu box (zoom, minimize, close; also Alt+Space), the title,
and the minimize button where the system has one (Android); a window
besides the app's also gets the close button (`captionButtons`).
Desktops with the 3.1 frame on (`setClassicFrame`): the title bar
inside the sizing border, its control-menu box, its minimize, maximize
and close buttons. `app` calls it every frame; with the system's frame
it draws nothing. An app with its own frame loop that never calls it gets no room for a
title bar (`ui.captionLeft`).

```nim
proc setTitleBar*(on: bool)
```

(0.99.38) A phone's and a tablet's title bar of the kit's -- the bar `captionBar` draws there,
its buttons -- shown (true, the default) or not: the app's own top from under the status bar,
the status bar's band its colour, the padding round the content kept (`setBareWindow` takes
that too). `app(..., caption = false)` says it at the start (Jamra's: a Harmony app on a
tablet had the bar). Desktops: the 3.1 frame's title bar is the frame's, not this.

```nim
proc titleBarShown*(): bool
```

(0.99.38) A phone's title bar of the kit's is shown (`setTitleBar`).

---

[The guide](../controls.md) · Before: [Dialogs](dialogs.md) · Next: [Phone controls](phone-controls.md)
