# The basics

The first app, how to work on one (each change seen as you save), how the kit works, layout and sizes.

[The manual](README.md) · before: [Install](install.md) · next: [Looks, colors and the window's frame](looks.md)

On this page: [Your first app](#your-first-app) · [How it works](#how-it-works) · [Controls](#controls) · [Layout](#layout)

## Your first app

The calls you will use every day are on [one page](../everyday.md); this one is how an app is
built, how it works and how it is laid out.

```nim
import retroui

var name = "World"
var greeting = ""

app "Hello", 320, 120:
  row([50, -1]):
    label "&Name:"
    edit name
  row:
    if button("&Greet", isDefault = true):
      greeting = "Hello, " & name & "!"
    if button("E&xit"): quitApp()
  label greeting
```

```sh
nim c -r -d:release -d:useMalloc hello.nim   # or: retrokit run hello.nim
retrokit small hello.nim          # optimized for size, LTO, stripped: 4.4 MB, one file
retroapk hello.nim --install      # on a phone in Termux
```

**Live: see each change as you save**, on any desktop. `retrokit run --watch
app.nim` builds the app again whenever a `.nim` file in its folder (or two
levels below) is saved, starts the new one where the window was -- the place
and the size you gave it -- and then closes the one before, so the window
never goes blank. It is the same on Windows, macOS, Linux (any window
manager, or none) and Termux, where `--live` is `--watch` with `--window`.
Only what changed is compiled again: a few seconds, most of it Nim reading
the kit. Code that does not build leaves the window running what it had,
with the compiler's message in the terminal; an app that crashes starts
again with the next save. The app starts fresh each time (its variables are
new) but for what `keep` names (`retroui/keep`: `keep page, names` -- each
comes back as the run before left it, so a change to the code is seen with
the app where you were); closing its window, or Ctrl+C, ends it. The window's place is kept by
the X11, Windows, macOS, SDL 2 and SDL 3 drivers (`RETRO_WINDOW_STATE`,
`keptWindowPlace`); GTK 4 and Siwin cannot place a window, so theirs opens
where the system puts it.

```sh
retrokit run --watch app.nim              # Windows, macOS, a Linux desktop
retrokit run --live app.nim               # Termux:X11: --window and --watch
retrokit run --android app.nim            # an APK on the phone adb sees, its log here
retrokit run --android --watch app.nim    # ... built, installed and started again on every save
```

On Windows from Linux: `nim c -d:release -d:useMalloc -d:lto --opt:size --passL:-s -d:mingw
--cpu:amd64 --app:gui hello.nim`.

Build with `-d:useMalloc` (or put `switch("define", "useMalloc")` in your
`config.nims`; `retroapk` adds it by itself): with Nim's own allocator a
program never gives memory back to the system, and one that shows many
pictures only grows. The toolkit warns at compile time without it, and
`retroui/memwatch` gives back what the program lets go of
(`trimHeap`, by itself when it rests and when it goes to the background);
short of memory or in the background it lets go of what drawing keeps to be
fast -- the CPU's glyphs and buffers, the GPU's textures of pictures, its
blurs and the kept frame (`dropDrawingCaches`) -- made again when needed.

`app` opens the window and runs its body once per frame. Each widget
draws itself and returns what happened: `button` is `true` when it is
clicked, and `edit name` edits `name` in place and returns `true` when it
changes.

`app` takes options by name after the size, all optional:

```nim
const ledgerIcon = staticRead("ledger.png")

app "Ledger", 900, 600,
    theme = Dark,                    # the colors (builtinThemes, or your own Theme)
    frame = wfClassic,               # wfAsBuilt (default), wfSystem, wfClassic, wfUnified
    userFrame = true,                # the user may switch it (kept per app)
    gpu = gmAuto,                    # gmAuto, gmGpu, gmCpu
    scale = 125,                     # the size of everything, in percent
    font = ufSans,                   # the UI's font (ufSerif, ufMono)
    zoom = 0,                        # whole-pixel magnification (0: the display's)
    id = "ledger",                   # the app's name for what the toolkit keeps
    icon = ledgerIcon,               # the window's picture (a PNG's bytes)
    resizable = true,                # false: the window keeps its size
    version = "2.0",                 # what a fault's report says it is
    look = "ledger":                 # keep the look the user picks (appearanceSettings)
  label "Hello"
```

A misspelled option is a compile error that lists them all.
$RETRO_FRAME, $RETRO_GPU, $RETRO_SCALE, $RETRO_THEME, $RETRO_LOOK (classic, glass,
gloss, harmony, web, lumen), $RETRO_SIZE and
$RETRO_ZOOM win over the options when the app starts (tests, screenshots);
$RETRO_SCALE makes the window larger with everything in it.
$RETRO_WINDOW=1 opens the app as a window in its 3.1 frame, in the middle of
a desktop the toolkit draws, where the screen has no window manager ([In Termux](#in-termux)).

### In Termux

In Termux the same `nim c -r` runs it in a window on Termux:X11 (see
BUILDING.md, "A desktop app in Termux").

Without a window manager, Termux:X11 gives
an app the whole screen, as Android does. To see it as a desktop window
while you work on it:

```sh
retrokit run --window app.nim              # its own size, in its 3.1 frame, in the middle
retrokit run --live app.nim                # the same, built again and shown again on every save
retrokit run --window --scale:125 app.nim  # everything (and the window) a quarter larger
retrokit run --window --theme:Dark --size:420x840 app.nim
```

The toolkit draws a desktop (the 3.1 teal) over the screen and puts the
window on it at the size the app asked for, grown by the screen's own scale
(its density, so a 2K tablet shows it at its real size), with the title bar
to move it, the border and the grip to size it, the maximize button and the
control menu. Keys go to the window, also after a tap on the desktop. When
the screen changes size (the tablet turns, Termux:X11's window is made
floating or sized) the desktop follows, and the window stays in view: made
smaller while the screen is, its size again when there is room. The
line it prints says what it came to (`RETRO_WINDOW: 660 x 304 pixels on a
2560 x 1600 screen; the screen's scale 200 %`); `--scale:N` makes it
larger or smaller. `retrokit run` passes anything else to the compiler.

## How it works

- **Immediate mode.** The UI is plain code that runs every frame, and
  widgets are procs bound to your own variables. There are no callbacks
  and no widget objects to create, keep or free; whatever your code draws
  is what the screen shows. A widget is known by the variable it is bound
  to or by its label, so you never manage ids (use `pushId` / `withId` for
  rows of the same widgets). Underneath, each frame makes a tree of what
  it drew (`frameTree`) -- a node for each panel, row, group, bar,
  sheet, dialog and control --: a press goes to the control on top where it
  went down (`takePressIn(r)` for one of your own, `interact(...,
  whole = true)` for a control drawn as parts), a scrolled panel is moved,
  not drawn again, and the arrow keys walk it (`arrowFocus`). A debug build
  says, once and with your line, a control asked over others that it takes
  the presses of (`pressWarnings`; `covering(...)` when that is
  meant), and `showPresses()` draws the control that took the last press.
- **Frames only when needed.** A frame runs when input arrives, when a
  timer asked for one (`wakeIn(ms)`) or when work on a background thread
  finished -- the inspector (F12) says which, and which line of yours. Between frames the app sleeps. Drawing commands carry hashes:
  an unchanged frame is skipped, and a changed one redraws only the bands
  that changed. A window minimized or covered all over by others draws
  nothing at all (`ui.hidden`: its frames and timers go on, so it can read
  less often), and a caret stops blinking 10 seconds after it last moved,
  so a window left with a text box focused runs no frames.
- **What a frame costs.** The code you run each frame, so a list you draw
  yourself in a loop costs each of its rows on every frame, whatever
  changed (a key or a click runs the frame twice: what it changed shows
  at once). For thousands of rows use `grid` or `listbox`, which
  draw only the rows in view, or draw yours with `visibleRows`, which does
  the same for any rows (3,000 labels: 1.5 ms a frame drawn all, under
  0.1 ms so).
- **Input, the same everywhere.** Mouse: click, double-click, the wheel
  (Shift for sideways, Ctrl to zoom where it makes sense), drag, the right
  button for menus, the middle and side buttons. Keyboard: Tab and
  Shift+Tab move the focus (shown as the dotted 3.1 rectangle, and while
  the keyboard moves about by a ring in the highlight colour round the
  control, as today's Windows has it: a click takes the focus without
  one; `focusRing = false` keeps 3.1's alone), F6 and
  Shift+F6 from one part of the window to the next, Space and
  Enter activate, arrows/Home/End/PageUp/PageDown move, Esc closes,
  Alt+letter for `&` mnemonics, the menu key or Shift+F10 for context
  menus; the wheel changes a slider, a number box or a drop-down list
  while it has the focus (scrolling a page past one never does). Fingers:
  a tap activates (a drag cancels it -- a move of 8 points, at any
  density), a press just beside a small control is that control's, as if
  it were 44 points across (`TouchTarget`), dragging scrolls lists and
  pages, a long press is the right click -- on a word in a text box it
  chooses the word, on a list's row that row --, what a finger chose in a
  text box has a handle at each end to drag, and a held-then-moved
  finger drags items. Hover effects appear only for a real mouse; Glass
  and Gloss light text boxes, check boxes and radio buttons under it.
- **Looks.** The 3.1 look (bevels, X check boxes, navy selections, group
  boxes, bold menus) in forty-three color schemes (`builtinThemes`:
  Classic, Gray, Dark, OLED Black, Ocean, Desert, Plum, Hot Dog, Paper,
  High Contrast, High Contrast White, Midnight, Emerald, Rose, Slate,
  Mahogany, Amber, Green Screen, ten made for a phone's screen, from
  white to dark: Notes, Snow, Mint, Sky, Blossom, Lavender, Sunset,
  Graphite, Dusk, Night Notes, a light and a dark one for each of the
  Glass, Gloss, Harmony, Web and Lumen looks, Gloss Onyx, and Cheddar, Twilight, Tangerine and Sage),
  or your own `Theme` (`ui.theme = Dark`).
  While the system asks for high contrast the app is in High Contrast (or
  High Contrast White in a light system), the user's own colors back when
  it no longer does (`followSystemContrast`); and a desktop app's window
  opens where the user left it, as big (`windowPlaceKept`).
  A window with a look of its own is still the kit's controls, by their
  options: the accent button (`button("Save", accent = true)`), a text
  style and a height for buttons and number boxes, groups with a title
  strip (`glCaption`), options in boxes (`radio(boxed = true)`), a gauge
  in bands, the state colours of the scheme (`goodColor()`...), colours
  for a part (`withTheme`), the 3.1 title bar with the app's icon and a
  large title -- [docs/customizing.md](../customizing.md) goes through
  them, then through putting controls together and drawing your own, with
  BMI Studio (`examples/bmi.nim`) as the worked example.
  Text is the system's font (the default; FreeSans for what it lacks),
  FreeSans (its Arabic RetroSans's),
  FreeSerif or FreeMono -- built in, each in its four styles, Arabic
  everywhere -- or a font file
  (`setUiFont`, `loadUiFontFile`); icons are
  the 3.1-style pixel icons or the Nerd Fonts symbols.
- **Sizes.** Layout uses design pixels that follow the screen's density
  (Xft.dpi, GDK_SCALE, the monitor's real size, Android's density, Windows
  per-monitor DPI), in whole pixels so lines stay sharp. Users can make
  everything larger (Ctrl + / − / 0, `setUiScale`) or just the text
  (`setTextScale`). The text starts at the system's size, as iOS's apps
  do -- iOS's, Android's, a Mac's, Windows', GNOME's, KDE's, Xfce's --, and
  the user makes it larger or smaller from there (`systemText`).
  Touch screens get finger-sized metrics.
- **Content larger than its place scrolls**, with the standard 3.1 scroll
  bar: the window's page (both ways), dialogs, panes, lists, grids, MDI
  windows, the details pane. A finger drags the content too; on a touch
  screen in Glass and Gloss the bar is a thin line over the content,
  shown while it moves and fading a second after, as phones show it
  (`overlayBars`; `scrollBarFor(..., overlay = false)` keeps the bar for a
  view a finger doesn't move, as the terminal does).

## Controls

The full catalogue, with every signature, a usage example and pictures of
each state, is **[docs/controls.md](../controls.md)**. In short:

| Group | Controls |
|---|---|
| Text | `label`, `paragraph`, `heading`, `styledText`, `link`, `badge` (and a count: `badge(n)`, `badgeDot`), `icon`, `iconLabel`, `tooltip`, `keyCaps` (keys drawn as keys), `descriptionList` (labels and values in columns) |
| Buttons | `button` (also with a picture: icon only, text only, text below or beside the icon -- `ButtonLook`), `barButton` (tool bars; `setToolbarLook`), `buttonAt`, `toolButton`, `menuButton`, `splitButton`, `segmented`, `toggleGroup` (several pressed in), `copyButton`, `buttonRow`, `glassButton` (regular, prominent, clear) |
| Choices | `checkbox` (also on, off or mixed: `CheckState`, `mixedOf`), `radio`, `toggle` (3.1 slide switch), `chips`, `tagInput`, `rating`, `knob`, `unfoldButton` (Options >>) |
| Text input | `edit` (`maxLen`, `autoExit`), `editArea`, `searchBox`, `inputField` (a form's field: its label, an icon, a caption, an error; a password's eye), `codeInput` (a one-time code's boxes), `autocomplete`, `maskedEdit`, `comboEdit`, `hotkeyEdit`, `codeEdit` (code, colored; a language server's errors, completion and help: `retroui/lspclient`) |
| Numbers, dates, colours | `spin` (`wrap`), `numberSpin` (decimals, a list of the usual), `intEdit`, `numberEdit`, `dragNumber` and `dragNumbers` (dragged across, X Y Z tabs), `schemeEditor` (a scheme from three colours), `slider`, `rangeSlider`, `progress`, `datePicker`, `calendar`, `dateRange`, `timePicker`, `colorPicker` -- a calendar of several months, its days kept to a range, its own month and year pickers |
| Lists | `listbox`, `combo`, `checkList`, `grid` (with cell kinds; columns that stay, `frozen`; a range of cells copied, `cellRange`), `gridOf` (a seq of your type), `tree`, `treeGrid`, `iconView`, `lineView`, `dualList`, `propertyGrid` |
| Status | `progressRing`, `spinner`, `sparkline`, `usageBar`, `banner`, `toast`, `led`, `pill`, `timeline`, `emptyState`, `busyState`, `statusbar` |
| Containers | `group`, `card`, `tabs`, `tabStrip`, `expander`, `accordionHeader`, `form`/`field`, `formOf` (a form of your type), `pageView` (pages over pages), `listDetail`, `split`, `vsplit`, `sidePane`, `scrollPanel`, `scrollPage` (a column of a reading width that scrolls), `adaptive`, `row`, `col` |
| Menus and bars | `menubar`, `menu`, `menuItem`, `submenu`, `undoMenuItems`, `contextMenu`, `popupMenu`, `pieMenu` (round the pointer), `toolbar`, `statusbar`, `breadcrumb`, `pathBar`, `driveBar`, `pager`, `stepper`, `recordNav`, `findBar`, `trayIcon` (the system's tray) |
| Dialogs | `dialog`, `msgBox` (with "Don't show this again"), `inputBox`, `progressBox`, `wizard`, `propertySheet` (OK, Cancel, Apply), `saveChangesBox`, `closeGuard`, `aboutBox`, `fileDialog` (3.1), `filePicker` (modern), `propertiesDialog` |
| Help | `tooltip`, `helpText` (What's This? -- Shift+F1, `startHelpMode` -- and F1), `menuItem(hint = ...)` in the status bar (`menuHint`), the keys' sheet (Ctrl held, `shortcutSheet`), the command search (Ctrl+Shift+P) |
| Desktop | `mdiArea` / `mdiWindow`, `mdiWindowMenu`, `hotkeyPressed`, `findIn`, `replaceAllIn` |
| App parts | `settingToggle`, `settingChoice`, `settingSlider`, `settingButtons`, `settingCombo`, `settingLink`, `appearanceSettings`, `avatar`, `avatarGroup`, `factList`, `bottomNav`, `fab`, `captionBar` |
| From phones | `navBar`, `searchBar`, `tableGroup` (`tableRow`, `tableSwitch`, `tableButton`), `wheelPicker`, `wheelGroup`, `dateWheels`, `timeWheels`, `quantity`, `pageDots`, `swipeRow`, `actionSheet`, `alertBox`, `actionBar`, `bottomSheet`, `drawer` (from any edge), `popover`, `cardShelf`, `roundButton`, `indexBar`, `messageBubble`, `clockFace`, `appIcon`, `texture`, `checkRow` (a to-do's round check), `editRow` (a list edited: delete, drag in order), `vslider`, `ratingStars`, `coverFlow`, `slideToConfirm`, `bigButton`, `sideMenu` (`sideMenuItem`, `sideMenuHeader`; `navBar(menu = true)`; on a tablet the items down the left, `sideMenuBack`), `editTableGroup` (edit mode: minus, Delete, grips), `scopeBar`, `modalSheet`, `posterShelf` and `logoShelf` (a film or music service's shelves: tall, wide or square posters slid sideways, the ten best numbered, how much was watched, `retroui/shelves`; `posterRow`, the simplest; `backdropHeader`, a film page's picture that drifts as it scrolls), `bottomNav` with badges and the search place apart (`retroui/mobile`: on desktops too; `largeTitle`, `skeletonRows`, `liftMenu`, `growing` in `retroui/modern`; `appNavBars`: the app's own bars instead of the window's caption on phones); on a touch screen a page's ends stretch and a flick into one goes on past it and springs back, `pullRefresh`, `scrollHint`, a long page's thumb, Back by a swipe (`pageView`); dialogs as pages in Gloss on Android and iOS (`setDialogPages`); the on-screen keyboard a box asks for (`textKeyboard`: digits, an email's, a web address's...; Enter as Next, Done, Search), the bottom bars left out while it is up, a tap on nothing letting it go |
| Business views | `chart` (21 kinds), `gauge`, `kanbanBoard`, `ganttView`, `agendaView`, `kpiTile`, `statCard`, `orgChart`, `reportView` |
| Files | `fileList`, `filePreview`, `folderTree`, `placesView`, `trashList`, `driveBar`, `pathBar`, `textFileView`, `hexFileView`, `runJobDialog` |
| Media and more | `mapView`, `view3d`, `canvas2d`, `htmlView`, `webView`, `markdownView` (Mermaid diagrams in it), `mermaid`, `imageView`, `animation`, `videoView`, `audioView` (any speed) |

Buttons with a picture show it four ways -- icon only (the label becomes the
tooltip), text only, the text below the icon, or beside it -- and a tool bar
shows all of its `barButton`s one way, which the app can offer as a setting
(Explorer 98's "Text Labels"):

```nim
setToolbarLook(blTextBelow)            # labels under the icons; the bar grows
toolbar:
  if barButton(pxBack, "Back"): goBack()
  toolSeparator(line = true)           # an etched line between groups (plain: a gap)
  if barButton(pxCopy, "Copy", tip = "Copy (Ctrl+C)"): copy()
  toolSpace()                          # all the room left: what follows is at the right end
  if barButton(pxHelp, "Help"): help() # (toolSpace(20): 20 pixels of room)
if button("Open", pxOpen, blTextBeside): openIt()
if button("Save", glyphPic(nfSave), blIconOnly): saveIt()
```

Drawing your own: `canvas(w, h)` gives a rectangle to draw into with
`fill`, `box`, `hline`, `vline`, `line`, `text`, `image`, `drawBitmap`
and the smooth shapes `disc`, `ring`, `roundRect`, `polygon`,
`thickLine`, `pieSlice`; `canvas2d` adds the whole HTML5 Canvas API, and what
Qt's Canvas Painter adds to it (`drawBoxShadow`, `createBoxGradient`, `circle`,
`ellipseRect`, paths from SVG path data).

## Layout

```nim
row([120, -1, -2]):             # fixed, one share, two shares
  label "Name:"
  edit name
  edit notes
row:
  label "Total: 120"
  spring()                       # the buttons go to the right end
  button "OK"
  button "Cancel"
adaptive(260):                   # 1 column on a phone, 3 on a desktop
  card "Sales": ...
  card "Stock": ...
  card "Orders": ...
if isCompact(): ...              # sizeClass(): scCompact, scMedium, scExpanded
let cols = responsive(1, 2, 3)
```

Widths in rows, `col(w)`, dialogs and grid columns are design pixels:
they grow with the screen and the user's size. `dp(13)` scales your own.
Content larger than the window scrolls both ways under the fixed menu,
tool and status bars, with the standard scroll bars (a thin line over the
content on a touch screen in the newer looks): the wheel (Shift + the wheel goes sideways), a finger,
PageUp / PageDown, Ctrl+Home / End, and Tab brings the focused control
into view. A dialog taller than the screen scrolls inside; `scrollPanel`
scrolls a part of a page (`scrollPanel -1:` down to the bottom).

**The rest of the page.** `height = -1` (a list's `rows = -1`, a text box's `lines = -1`)
takes what is left of the page or the pane, less what you write under it:

```nim
grid(cols, orders.len, cellOf, sel, height = -1)   # all the room ...
row:                                               # ... but this row's
  spring()
  button "OK"
```

A control of your own: `canvas(0, fillH())`. Two such controls in one column, or more
under one than half the room, and it takes all that is left: the page scrolls.

**Smooth scrolling.** Lists, grids, trees, text areas and pages glide a
short way per wheel notch or key, follow a finger pixel for pixel and fly
on when it is flicked; a finger landing on a flying list stops it without
picking an item. `setSmoothScrolling(false)` (or the user, in
`appearanceSettings`) makes every scroll jump at once. Views of your own
get the same with `scrollWheel`, `scrollPan`, `scrollTo` / `scrollBy` /
`scrollShow` and one `scrollTick` a frame.

**Scrolling areas inside one another** pass a swipe on at their ends, as
on Android: a list in a scrolling panel follows the finger while it can,
and a swipe down on it at its top (up at its bottom, or up and down over
a sideways carousel) moves the panel around it. The scroller a swipe began
with keeps it to the end, the way back too; one that reaches its end in
the middle of it hands the rest on, outward, never back in. The wheel
does the same at a list's end, once its notches have paused (notches that
keep coming stay with the list). A scroller of your own goes by the same
rule with `panShare`.

**Sizes.** The UI follows the display's density: whole pixels keep lines
sharp (2x, 3x) and the text and controls make up the rest (a 1.33x tablet
gets 1x lines and 1.33x text). `setUiScale(125)` (and Ctrl + / - / 0, and
the phone title bar's menu) scales everything; `setTextScale(120)` only
the text (controls grow with it); `setBaseTextSize(14)` changes the 100%
size (12 pixels per em on desktops and tablets, 15 on phones). An app starts
at the system's text size (`systemText`: an iPhone's body 17 points is 113 %,
Android's 16 sp 107 %, a Mac's 13 points 108 %, GNOME's 11-point font 122 %,
KDE's and Xfce's 10 points 111 %, Windows' 9 points 100 % times its Text
size); Appearance's A- and A+ step from it, A goes back to it, and the step is
what `storeAppearance` keeps (docs/android-audit.md).
[docs/syntax.md](../syntax.md#widths-in-a-row) shows each kind of width
with the pixels it came to. Try layouts on a desktop with `RETRO_SIZE=420x840`, `RETRO_TOUCH=1`,
`RETRO_CAPTION=1` (the phone title bar), `RETRO_SCALE=150`, `RETRO_ZOOM=2`.

**Controls for a mouse or for fingers.** `setControlSizes` chooses:
`csAuto` (the default: finger-sized on a phone, and on an Android or iOS tablet
in every look but Classic; a desktop's sizes elsewhere, also on a laptop with a
touch screen), `csDesktop` or `csTouch` (one or the other everywhere). The user
chooses in Appearance (`appearanceSettings`, Controls), kept with the look. To
see each on your desktop:

| Start it with | What you see |
|---|---|
| `RETRO_TOUCH=1` | a phone, a tablet: a finger, finger-sized controls, no hover, tooltips above the finger |
| `RETRO_TOUCH=1 RETRO_CONTROLS=auto` | a laptop with a touch screen, or a tablet in Classic: a finger, a desktop's sizes |
| `RETRO_CONTROLS=touch` | a mouse, finger-sized controls |

Try an app in the first two (`retrokit run --touch`, `--controls:auto`): a
layout can fit one and not the other. Both win over what the user kept. Dialogs open as pages
of the app on Android and iOS (`setDialogPages`);
`RETRO_DIALOGS=pages` tries that on a desktop, `RETRO_DIALOGS=windows` keeps
them windows everywhere.
