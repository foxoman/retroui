# Desktop apps and windows

Menus, documents, more windows, windows that float.

[The manual](README.md) · before: [Business apps](business.md) · next: [Files](files.md)

On this page: [Desktop apps](#desktop-apps) · [More windows](#more-windows) · [Windows that float](#windows-that-float)

## Desktop apps

- **Menus and bars:** `menubar` / `menu` / `menuItem` (shortcuts, check
  marks, `submenu`), `contextMenu` (right click, long press, the menu
  key), `popupMenu` (drop it down under a button), `toolbar` (buttons that
  do not fit go into a "more" menu), `statusbar`.
- **Windows in the window (MDI)**, as in Program Manager:

  ```nim
  var accounts = MdiWindow(title: "Accounts", open: true)   # keep them in globals
  var invoices = MdiWindow(title: "Invoices", open: true)
  menu "&Window": mdiWindowMenu()           # Cascade, Tile, the window list
  mdiArea(-1):
    mdiWindow(accounts): grid(...)
    mdiWindow(invoices): listbox(...)
  ```

  They have the 3.1 frame (a thick sizing border, the control-menu box,
  a navy title bar when in front and a white one behind, minimize,
  maximize and close buttons), move by their title bars, size by their
  edges, minimize to icons, maximize (also with a double click on the
  title), and come to the front with a click; Ctrl+F6 goes to the next
  one and Ctrl+F4 or the close button closes; their content scrolls when it is taller. A pin
  in the title bar keeps one on top; `noPin = true` leaves it out (a
  window that is never kept on top, as Program Manager's groups).
- **The command search** (`retroui/commandhud`): Ctrl+Shift+P in any app
  with a menu bar opens a box where a few letters of each word find a
  command in any of its menus and submenus ("sv as" is File > Save
  As...), the ones chosen lately first; Enter does it as its menu would. It
  reads the menus the app draws -- nothing to write; `commandHudKeys`
  changes the keys ("" none: an app with a search of its own), and
  `openCommandHud()` opens it from a menu item of your own.
- **Signals** (`retroui/signals`): a value worked out from others that is
  slow to work out -- a filtered and sorted list of thousands, a chart's
  points -- worked out again only when what it was made from changed:

  ```nim
  import retroui/signals
  let query = signal("")
  let shown = computed(proc (): seq[Row] = rows.filterIt(query.value in it.name))
  # in the frame:
  var q = query.value
  if edit(q): query.value = q       # shown is worked out again on its next read
  for r in shown.value: label r.name
  ```

  `computed` finds what it read by itself (a read in an `if` counts when
  that branch ran), and a computed value whose answer did not change
  leaves what reads it alone; `effect` runs again when what it read
  changes; setting a signal asks for a frame.
- **Placeholder text** (`retroui/lorem`): `lorem(3)` is three paragraphs
  of Lorem Ipsum, `lorem(2, loremArabic)` two of Arabic written for the
  kit, `lorem(4, loremBoth)` the two in turn (text of both directions, to
  try a layout with); each paragraph three to five sentences, the same
  each time. `loremWords(4, loremArabic)` for a title.
- **Find and replace:** `findBar(state)` (Enter / F3 next, Shift+F3
  previous, Esc closes; Match case, Whole word, Replace, Replace all) with
  `findIn` and `replaceAllIn` for the text.
- **Shortcuts the user chooses:** `hotkeyEdit(keys)` takes the next key
  pressed ("Ctrl+Shift+S"); `hotkeyPressed(keys)` tells when it is pressed.
- **When the app stopped:** `app` shows what the last run's crash wrote
  down before the app's own code runs (`stoppedScreen`: Copy, Send by
  Email, Start); an app with its own frame loop calls `stoppedFrame` first
  in each frame and `stoppedPending` before it brings back what was open,
  and leaves that out when `startFresh` (the user chose so). When it stops
  again within seconds of that screen's Start -- a loop, what it brings
  back at its start the likely cause -- the screen says so and the box to
  start without it is ticked (`lastStartMark`).
- **About:** `aboutBox(open, "Ledger", "2.0", ["(c) 2026 ..."], tagline = ...,
  iconPng = staticRead("icon.png"), whatsNew = [...], credits = [...])`: a
  banner in the blue of a 1994 Setup screen with the icon, name, version
  and a rainbow; pages About (with the system, the screen, the toolkit's
  and Nim's versions), What's New and Credits; Copy Info.
- **Dialogs:** modal `dialog`s with a 3.1 frame that drag by their titles
  and scroll when taller than the screen; `msgBox`, `inputBox`,
  `progressBox`, the 3.1 `fileDialog` and the modern `filePicker`.

## More windows

`window` opens a window of the system's own beside the app's -- a tool
palette, a second view for another monitor, a preview -- laid out and
drawn as the app's own is, with its own menus and dialogs, at the place in
the frame the app draws it:

```nim
var toolsOpen = true
app "Editor", 800, 600:
  if menuItem("&Tools"): toolsOpen = true
  window(toolsOpen, "Tools", 240, 360):     # its close button sets toolsOpen to false
    if button("&Bold"): bold = not bold
  textArea(doc)
```

It closes when it is no longer drawn; `inWindow` says whether the code
runs inside one, and `Event.window` which window an event came from. X11,
Wayland, WinAPI and Cocoa open real windows; where the system has one
window (phones, the browser, a screen without a desktop) it is a dialog
over the app. Where the system draws no title bar (phones, Wayland
without server-side frames, the screen driver), `captionBar` draws the
3.1 one.

## Windows that float

`retroui/floating` makes the app's window a small one of its own -- a
player in a pill, a clock, a note that stays in sight:

```nim
import retroui, retroui/floating
app "Clock", 240, 96:
  setBareWindow(true)                  # no title bar, no padding
  if not floatingWindow() and canFloat(): discard setFloatingWindow(true, 240, 96)
  glassMaterial(rect(0, 0, ui.w, ui.h), show = gsSolid)
  materialValue(now().format("HH:mm"))
```

`setFloatingWindow` floats it over the other apps: on Android a window over
them (the user allows "Display over other apps" once: `canFloat`,
`askToFloat`; `retroapk --overlay`, added by itself), the app's activity
behind; on a desktop kept above the others, without a frame. A press
beside the app's controls drags it. `setFloatingSize` grows or shrinks it
without its picture, so nothing is shown stretched; `setFloatOnly` keeps
the app a floating window (`retroapk --float-only`: its activity is never
seen). `setTransparentWindow` makes the window clear where the app draws
nothing: Android, Wayland, Windows, macOS, and X11 with a compositor (asked
before the window opens). A close box: `hideFloating()` takes it away for
now, the app running on behind the others, and `showFloating()` brings it
back; while it is hidden or the phone's screen is dark the kit runs no
frames by the clock. A pane of the glass material over nothing of the
app's own there shows the other apps through it tinted, not blurred -- on
Android 12 and later the system blurs them when asked (`setFloatingBlur`,
before it floats). A clear floating window is drawn by the GPU where there
is one, by the CPU in one pass with its real alpha otherwise, only what
changed and only the part the window shows.

For an app that draws much of itself: `drawBitmapRound(b, cx, cy, r,
angle)` (a picture cut into a disc once, turned -- a record's label),
`marqueeText(r, text)` (a line that glides when it doesn't fit), `ui.dt`
(seconds since the last frame), and a picture on a `buttonAt` takes the
button style, in its ink.
