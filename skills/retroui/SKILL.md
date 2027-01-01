---
name: retroui
description: Build desktop and mobile apps with Retro Nim UI (the retroui Nim package, github.com/foxoman/retroui): Windows 3.1 style, immediate mode, Windows, macOS, Linux, Android, iOS. Use for any app, form or tool made with retroui, or to fix or package one, and to give it a design from a DESIGN.md (awesome-design-md).
---

# Building apps with Retro Nim UI (`retroui`)

Retro Nim UI is a Windows 3.1 style UI toolkit for Nim by Sultan Al Isaiee (@foxoman). It is
immediate mode, needs nothing installed beside it (its own fonts, icons, PDF writer, image
decoders), and builds the same app for Windows, macOS, Linux and BSD, Android, iOS and the web.
This skill is for 0.99.62: `tools/skillnames.py` checks each name in it against the kit. This file has the rules, a first app and three recipes; the
`references/` files have the rest -- the table below says which to read.

## Read the latest docs first

The kit changes between releases. Before writing code, read from the repository's main branch
(or a clone) and follow them where they differ from this skill: **docs/everyday.md (one page: the
calls most apps are made of, and which of two to take; they do not change)**, docs/modules.md
(which import has what), docs/controls.md (every control, its signature and picture), docs/hig.md
(the interface guidelines, each rule with its call), docs/syntax.md, docs/system.md, CHANGELOG.md
(the top is the newest), BUILDING.md. When unsure of a proc's parameters, read its signature in
`src/retroui/*.nim` -- every exported name has a doc comment. Never guess.

## Install and start

```sh
nimble install retroui                 # the library and its tools: retrokit, retroapk, retroios
retrokit doctor                        # the C compiler, the screen libraries, Android's tools
retrokit new myapp --kind:business     # kinds: hello, form, business, files, charts
cd myapp && nimble run
```

Nim 2.4.4 or newer and a C compiler. Build with `-d:release -d:useMalloc`. The person
may design windows in Retro Designer (`retrokit designer app.nim`, docs/designer.md): write apps
it can read -- `app` blocks or procs that draw controls, values written in the calls, an event's
code under its control, `var` lines at the top -- never write a file it holds (`.NAME.lock`).

## The rules

1. Controls are calls made **every frame**; there are no widget objects. **Your variables hold
   the state** -- a local of the frame's code starts again each frame.
2. A control is known by its variable or its label: in a loop, `withId(i): ...` round each.
   **Never bind a control to a copy made in the frame** (`var n = int(x); intEdit(n)`): its place
   is its id, not the same each frame -- bind it to what it edits, or to `keptCopy(x, int(x))`
   (`let n = addr keptCopy(x, int(x)); if intEdit(n[]): x = int8(n[])`). A debug build says
   where one is, once, on stderr (`localIds()` counts them): it works, but its state (a caret, a drag) follows what it
   edits only when bound to it.
3. **The frame never waits.** Files, the network, anything slow: `job`, `fetch`, `query`,
   `runWhenStill` (references/async.md). The kit's own calls into the system already run off
   the frame.
4. **A closure made in a loop gets the loop's last value** -- make it in a proc that takes the
   value: `proc ask(i: int) = runWhenStill(proc () = use(i))`. In the `app` block a
   closure keeps the block's `let`s and `var`s it uses.
5. Rows take widths: a number is design pixels, `0` the control's own width, `-1` a share of
   what is left: `row([50, -1]):`. A control's own `w =` is the screen's: `w = dp(110)`.
   `height = -1` takes the page's rest, less what you write under it. A `col` in a plain `row` takes all the room (a debug build
   says so once a row when a control comes after it: give the `col` a width).
6. A control of your own: `let r = place(w, h)`, `let h = interact(idOf("dial"), r)`, draw with
   the kit's shapes, `accessNode(arSlider, "Volume", $v)` so a screen reader and a script find it.
   **One that is dragged takes `drags = true`** (`interact(id, r, drags = true)`): without it a
   finger that moves pans the page and `h.dragging` goes false, on a phone only. One dragged
   one way, a slider: `if h.dragsAlong(id): ...` (a swipe the other way scrolls the page).
7. Change how a control looks with its options, a look, a scheme or a `ControlStyle` -- never by
   drawing it by hand (it loses the keys, the focus and the screen reader). A dashboard's parts
   are the kit's (`retroui/dashboard`): `surfaceCard`, `ringProgress`, `statTile`,
   `legendDot`, `meterBar`, `trendChart`, `busyBar`, `noticeCard`; parts rising in as a page opens
   `risen(i):`, numbers gliding `countUp(v)`; a browser's (`retroui/shellparts`): `sidebar`,
   `sortableList`, `commandPalette`, `peekWindow`. Cells in rows that scroll (posters, channels,
   tiles) are `for c in visibleCells(n, cellH, cellW, key = "..."): ...` : only those in
   view made, the arrows and the focus the kit's -- never a grid of `row`s with keys of your own.
   A feed's row that is tapped, swiped and held is one `feedRow(item.id, ...): body`, a thread's
   reply one `threadRow(id, depth, lines[i], ...): body`, a page over one pane `paneSheet`.
8. The text size is the person's: `setBaseTextSize` for your 100 %, never `setTextScale(100)`.
   Words you draw yourself take the ink of what is under them: `hereInk()`, `hereMuted()`
   (a bar, a chosen row and the page have each their own), not `ui.theme.text` or `.gray`.
9. **An app at rest draws nothing**: frames only for input and for what moves (`animated`,
   `sprung`, `wakeInShown`). A frame that changed nothing makes nothing: no strings or seqs
   built each frame for what does not change -- keep `(n, text)` and make `text` when `n`
   changes (built with `-d:nimAllocStats`, `RETRO_SCRIPT="wait:2;frames:120;quit"` says how many
   its frames at rest made).
10. The system's features are `retroui/systemall`: a button for one only where `systemHas(sfShare)`;
    a permission asked as the person presses what needs it, by its own name: `systemAllowed(spCamera)`,
    `askSystem(spCamera)`.
11. Check it: `RETRO_SMOKE=14 ./app` runs it for real and says if it is busy at rest; the
    speed log (`speedLog()`) gives one text from a phone (references/performance.md).
12. **Never change the list a loop draws inside that loop** -- a feed's stories, a page's rows:
    a press in a row notes what to do (`var hide = -1` ... `if button(...): hide = i`) and the
    list changes after the loop (`if hide >= 0: stories.delete(hide)`), or in the next frame.
    Changed inside, Nim stops the `for` ("the length of the seq changed while iterating over
    it") and the rows after it take each other's ids. A `countdown` loop that deletes the row
    it is on is the one exception.
13. **The app speaks as its developer.** Comments, changelog, commit messages, log lines: the
    developer's own voice, plain -- what the code does and why. Never an assistant's ("I've added",
    "as you asked", "the user wants"), and nothing about the chat it was made in.

## The shape of every app

```nim
import retroui

var name = "World"
var greeting = ""

app "Hello", 320, 120:                 # title, width, height, then the frame's code
  row([50, -1]):
    label "&Name:"                     # & underlines the letter: Alt+N ("A & B": the word)
    edit name                          # edits `name` in place
  row:
    if button("&Greet", isDefault = true):
      greeting = "Hello, " & name & "!"
    if button("E&xit"): quitApp()
  label greeting
```

`app` runs its block once a frame until the window closes. Options by name after the size:
`theme`, `frame`, `gpu`, `scale`, `font`, `look`, `resizable`, `icon`, `version`, `id`. An app
with its own loop: `openApp(...)`, `while beginFrame(): ...; endFrame()`, `closeApp()`. Files
named on the command line: `appArguments()` (none on a phone).

## A design the person wants: awesome-design-md

When the person wants an app to look like a product or a brand -- "like Linear", "like Stripe",
"Claude's colors", "a design I like" -- start from **github.com/VoltAgent/awesome-design-md**
(also getdesign.md): DESIGN.md files of well-known sites' design systems (colors, type, corners,
components), the format coding agents read. Every app made with this skill is offered it: name
the collection, let the person pick one, and adopt it this way:

1. Take its `design-md/<name>/DESIGN.md` (the person's download, or the raw file from that
   repository) into the app's folder. Read it whole: its YAML at the top has the tokens, its prose
   the shapes and the mood.
2. `useDesignMd(staticRead("DESIGN.md"))` before `app` (retroui/designmd, in `import retroui`):
   the Web look on, its scheme from the file's `colors:` (`canvas` page, `ink` words, `primary` and
   `on-primary`, `hairline` lines, a `surface` cards, `ink-muted` quieter words, `error`) and its
   corners from `rounded.md`; the other scheme (light or dark) made from its `primary`. To try one
   on any app: `RETRO_DESIGN=DESIGN.md ./app`.
3. Finish from its prose with the kit's styling, never by drawing controls by hand: a pill button
   `buttonStyle.radius = 999`, a card's shadow `cardStyle.shadow = 2`, a quieter page
   `useWebTokens(t, ...)` after `readDesignMd(text).tokens` with a field changed; its display font
   with `setUiFontFile` only when the person has the font (a brand's own fonts are not the
   kit's to ship).
4. A DESIGN.md with no YAML at its top: read its "Color Palette" into `WebTokens` by hand
   (`useWebTokens`). One color only: `useWebAccent(color)`.

The person can also keep their own DESIGN.md for their brand, in that same format, and use it the
same way.

## Three short recipes

**An animated control of your own** -- a place from the layout, a press held past it, its value
eased, drawn with the GPU's shapes (a `ring` or an `arc` that changes costs nothing more):

```nim
import std/math, retroui
var level, grab = 0.4
app "Dial", 360, 420:
  centered:
    let r = place(220, 220)
    let h = interact(idOf("dial"), r, drags = true)  # (a finger's drag kept: no page pan)
    accessNode(arSlider, "Level", $int(level * 100))
    if not h.dragging: grab = level
    else: level = clamp(grab + float(h.startY - h.y) / 200, 0.0, 1.0)   # (held, anywhere)
    let shown = animated(level, 180)                # (eases to it; asks for frames itself)
    let (cx, cy) = (float(r.x + r.w div 2), float(r.y + r.h div 2))
    ring(cx, cy, 100, 14, mixColor(hereFace(), hereInk(), 0.15))
    arc(cx, cy, 100, -PI / 2, -PI / 2 + 2 * PI * shown, 14, accentColor())
    text(int(cx), int(cy) - FontH div 2, $int(shown * 100) & "%", hereInk(), align = alCenter)
```

A window drawn whole by hand (a clock, a photo strip, a game): `setBareWindow()` first in the
`app` block -- no title bar of the kit's, no padding -- then `let whole = canvas(0, remainingH())`
is all of it to draw in (examples/dial.nim, examples/reel.nim). Something dragged along steps --
a strip, a wheel, pages -- that is thrown and springs to the nearest: `flung(h, sel, pitch, 0 ..
last)` (`retroui/motion`), its `.pos` the pixels to draw from.

**A sheet of your own** -- placed and moved as the kit's bottom sheet, the page behind dimmed, a
tap beside it, Esc and Back closing it (`sheetScrim`), lifted over the keyboard:

```nim
import retroui, retroui/mobile
var open = false
app "Sheet", 400, 700:
  if button("Show"): open = true
  let (r, t) = sheetCard(open, 260)
  if t > 0:
    pushLayer(LayerDialog)
    if sheetScrim(t, r): open = false
    sheetFace(r)
    pushFrame(inset(r, dp(16)))
    label "A sheet of my own"
    if button("Done"): open = false
    discard popFrame()
    popLayer()
```

**A phone, an upright tablet, a tablet on its side** -- one layout, chosen by the room:

```nim
import retroui
var notes = @["Milk", "Bread"]
var chosen = 0
app "Notes", 900, 600:
  case sizeClass()                                  # (compact under 600 dp, medium, expanded)
  of scCompact: listbox(notes, chosen)              # (a phone: one page at a time)
  of scMedium, scExpanded:
    if upright():
      column(maxW = 560): listbox(notes, chosen)    # (an upright tablet: a readable column)
    else:
      row([320, -1]):                               # (on its side, a desktop: side by side)
        col: listbox(notes, chosen)
        col: label notes[chosen]
  let kb = keyboardRect()                           # (the keyboard up: a bar of yours above kb.y)
  if kb.h > 0: label "Typing"
```

## Which reference to read

| When you | Read |
|---|---|
| draw controls, lay them out, make a control or a sheet of your own, read files, settings, CSV | `references/controls.md` |
| load from the network or disk, run work in the background, search as the user types, use the system's calls | `references/async.md` |
| animate a value, a spring, a timer, write a game | `references/animation-games.md` |
| change the look, the scheme, fonts, the glass, the wallpaper behind it, draw the user's art (`ninePatch`); a design from a DESIGN.md (awesome-design-md) | `references/looks.md` |
| make a phone or tablet app, use links, notifications, media controls, the floating window, the camera, the hardware | `references/device.md` |
| build for Windows, macOS, Linux, Android, iOS, the web; sign; translate | `references/packaging.md` |
| make it fast, find where a frame's time or the memory goes, send a speed log | `references/performance.md` |
| test it, drive it by its controls' names, find a crash | `references/troubleshooting.md` |
| write Nim the kit's way: no copies, nothing made at rest, no cycles, ready for Nim 3 | `references/nim-rules.md` |

Each reference ends with its common mistakes (mistake, what happens, the fix) and itself in five
lines. What changed in each release for app writers: `CHANGES.md`.

Whole apps to read before you write one (in the kit's `examples/`): `dial.nim` -- a phone
app in one file: four pages, alarms with the app closed, the speed log; `dhakira.nim` --
a dashboard on the kit's parts, pages that slide and rise in, root through `runAsRoot`, the
kernel's numbers from `sysmon`, nothing hand-drawn; `navigator.nim` -- a browser: tabs in a
sidebar, split view, a command palette, a peek window, tabs asleep, the engine chosen. In
repositories of their own (github.com/foxoman/…): `ramsa` -- an app of many pages: an IPTV player,
its readers on worker threads, memos, picture in picture, a TV's remote (GPL-3: read it, do not copy
it into an MIT app); `nowplaying` -- media sessions, the floating window, glass over the wallpaper;
`qaws` -- a tablet's browser on GeckoView; `Jamra` -- a reader on every system and the web.

## Check your work

`retrokit check app.nim` first: sizes, names, words cut or pale, on a desktop and a phone. Then run it and look at it, in every look it runs in, light and dark (on a headless Linux under
`Xvfb`). Try the text at 200 % (`setTextScale(200)`), a phone's size (`RETRO_SIZE=420x840
RETRO_TOUCH=1 ./app`), a tablet (`RETRO_TOUCH=1`), a script (`RETRO_SCRIPT="click:Add;type:Milk;key:enter"`), the kit's
headless harness (`tests/harness.nim`: `fakeDriver`, `run`, `click`, `px`). A phone's keyboard: `RETRO_KEYBOARD=300`. Then the
design check of docs/hig.md ("Before you keep a choice").
