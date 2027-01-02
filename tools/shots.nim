## Makes docs/controls.md -- the guide to Retro Nim UI: getting started,
## layout, every control by kind, and the looks -- and its pictures
## (docs/controls/*.png). For each control: what it does, its pictures (as
## it is, on a touch screen, in a dark color scheme; some in more states),
## the example code that drew them, and its signatures with their doc
## comments, read from src/.
##
##   nim c -r -d:release --hints:off tools/shots.nim      (from the repository's root)
##   SHOTS_ONLY=button,combo ./shots                      only these pictures, no guide
##   SHOTS_MD=part.md SHOTS_ONLY=button ./shots            ... and their parts of the guide in part.md
##   SHOTS_COST=cost.tsv ./shots                           (0.99.27) each example's cost, no pictures
##   SHOTS_AUDIT=audit.tsv SHOTS_AUDIT_LOOK=lumen SHOTS_AUDIT_ALL=dir ./shots   (0.99.46) one look, whole
##   SHOTS_INKS=inks.tsv ./shots                           (0.99.46, -d:retroInkCheck) each example's
##                                                        words measured in every look and scheme
##   SHOTS_PARTS=parts.tsv ./shots                         (0.99.60) each example tried in every look, both ways:
##                                                         what is drawn wrong when only a part of it is drawn
##                                                         (SHOTS_PARTS_GPU=1: by the graphics card, and beside the
##                                                         processor's; SHOTS_PARTS_LOOK=lumen, SHOTS_PARTS_STEPS=30)
##   SHOTS_BOTH=both.tsv ./shots                           (0.99.60) each control of each example pressed, left to
##                                                         right and right to left: the same thing happens
##   SHOTS_SCHEMES=schemes.tsv ./shots                     (0.99.60) each example in every look in two schemes with no
##                                                         color of one in the other: what is the same in both
##                                                         is a color no theme reaches
##   SHOTS_AUDIT=audit.tsv ./shots                         (0.99.34) each example in the six looks,
##                                                         light and dark: what is wrong in which
##
## SHOTS_COST (0.99.27, built with -d:nimAllocStats for its allocations): each example of the guide
## drawn in its window for 60 frames that change nothing -- its own work a frame (the view and the
## frame's end: what a control costs while anything else on the page moves), its allocations a
## frame -- and 20 drawn whole (the window's every pixel again); a line each, the most costly first.
## `tools/controlcost.py` runs it and says the slowest.
##
## Headless: a fake screen driver, the built-in fonts, no window. The files
## the file controls show are made in the temp folder ($HOME is set to a
## sample home there) and removed at the end. `python3 tools/controlscheck.py`
## checks that the guide shows every control.

import std/[os, strutils, tables, algorithm, sequtils, json, math, sets, random, importutils]
when defined(posix): from std/posix import nil
when defined(posix): from std/posix import TPollfd
from std/times import fromUnix, epochTime
from std/unicode import runes, toUTF8
import retroui
import retroui/[barcode, scanner, device, systemall, spell]
import retroui/[textwidgets, richedit, qrcode, pdfview, tilemap, mvt, capture, mediasession, system,
                secrets, update, jobs, tray, motion, forcegraph, assistant, modelstore, terminal,
                textengine, floating, feed, picture, game, lottie, jpeg, shelves, ninepatch, speedlog]
import retroui/uirelays/[coords, screen, input, services]
from retroui/gfx import present, shownWords, scrollMovesAlways, drawnWithGpu, gpuSnapshot
from retroui/gpubackend import gpuPassesWait
from retroui/threadstart import noThreads
from std/atomics import store
from retroui/uirelays/eglload import Egl, openOffscreen, glProc, close
if getEnv("SHOTS_BOTH").len > 0:
  noThreads.store(true)                # (each press is tried in a copy of the program, `fork`: it has none of its threads,
                                       # and work given to one would be waited for)
include "../tests/carscene"
when defined(retroInkCheck): import ../tests/inkfaults

# ---- a sample home: the files the file controls show ------------------------------------------------

let
  # (the runs that make no pictures each their own: two at once, 0.99.60)
  sampleRoot = getTempDir() / (if getEnv("SHOTS_PARTS").len + getEnv("SHOTS_BOTH").len + getEnv("SHOTS_SCHEMES").len > 0: "retro-shots-" & $getCurrentProcessId()
                               else: "retro-shots")
  sampleHome = sampleRoot / "Sultan"

proc samplePicture(w, h, seed: int): Bitmap =
  ## A sky, a sea and a sun: something for the picture views to show.
  result = newBitmap(w, h)
  let skies = [(30, 60, 160), (200, 90, 40), (40, 120, 60), (10, 10, 50)]
  let (r0, g0, b0) = skies[seed mod skies.len]
  for y in 0 ..< h:
    for x in 0 ..< w:
      let t = y / h
      var r = int(r0.float * (1 - t) + 230 * t)
      var g = int(g0.float * (1 - t) + 200 * t)
      var b = int(b0.float * (1 - t) + 160 * t)
      if y > h * 2 div 3:
        r = 20 + (x * 3 + seed * 40) mod 30
        g = 90 + (y * 2) mod 40
        b = 150 + (x + y) mod 60
      let dx = x - w * (2 + seed mod 3) div 5
      let dy = y - h div 3
      if dx * dx + dy * dy < (h div 7) * (h div 7):
        r = 255; g = 220; b = 80
      result.px[y * w + x] = 0xFF000000'u32 or (uint32(r) shl 16) or (uint32(g) shl 8) or uint32(b)
  result.changed()

proc makeSampleHome() =
  if dirExists(sampleRoot): removeDir(sampleRoot)
  for d in ["Desktop", "Documents", "Documents/Invoices", "Documents/Projects", "Downloads",
            "Music", "Pictures", "Videos", ".local/share/Trash/files", ".local/share/Trash/info"]:
    createDir(sampleHome / d)
  let docs = sampleHome / "Documents"
  writeFile(docs / "Budget 2026.csv", "Month,Amount\nJan,120\nFeb,95\nMar,140\nApr,180\n")
  writeFile(docs / "Notes.md", "# Notes\n\n- Stock count on Friday\n- Call Al Noor Trading\n")
  writeFile(docs / "Letter.txt", "Dear Maryam,\n\nThe new price list is ready.\n\nSultan\n")
  writeFile(docs / "Invoices" / "Invoice 42.txt", "Invoice 42\nPaper A4  10  45.000\n")
  writeFile(docs / "Projects" / "Plan.txt", "1. Sketch\n2. Build\n3. Ship\n")
  writeFile(docs / "Projects" / "Letter.txt", "An older letter.\n")
  var q = newReport("Quote Q-118", author = "Gulf Print House")
  q.heading("Quote Q-118")
  q.paragraph("For Al Noor Trading: business cards, letterheads and a roll-up banner.")
  var t = newTable(["Item", "Qty", "Amount"], widths = [-3.0, -1, -1],
                   aligns = [alLeft, alRight, alRight])
  t.addRow(["Business cards", "2", "25.000"])
  t.addRow(["Letterheads", "3", "76.500"])
  t.addTotals(["Total (OMR)", "", "101.500"])
  q.table(t)
  q.savePdf(docs / "Quote Q-118.pdf")
  for i, n in ["Beach", "Sunset", "Garden", "Night"]:
    savePng(samplePicture(320, 220, i), sampleHome / "Pictures" / (n & ".png"))
  copyFile("tests/data/media/clip.avi", sampleHome / "Videos" / "Harbour.avi")
  copyFile("tests/data/media/beep.ogg", sampleHome / "Music" / "Morning bell.ogg")
  writeFile(sampleHome / "Downloads" / "setup-notes.txt", "Install, then restart.\n")
  # (a dictionary of a few words, the same picture whatever this computer has)
  createDir(sampleRoot / "dict")
  writeFile(sampleRoot / "dict" / "en_US.aff", "SET UTF-8\nTRY esianrtolcdugmphbyfvkwz\nREP 1\nREP ie ei\n")
  writeFile(sampleRoot / "dict" / "en_US.dic", "14\nand\ndear\nit\nMonday\non\norder\nreceived\nSalim\nsend\nwe\nwill\nyour\nseen\nwith\n")
  putEnv("RETRO_SPELL", "kit")
  spellFolder(sampleRoot / "dict")
  # the trash (the freedesktop.org one; what trashList shows on Linux)
  let trash = sampleHome / ".local/share/Trash"
  writeFile(trash / "files" / "Old budget.csv", "Month,Amount\nJan,100\n")
  writeFile(trash / "info" / "Old budget.csv.trashinfo",
            "[Trash Info]\nPath=" & docs / "Old budget.csv" & "\nDeletionDate=2026-10-26T16:05:00\n")
  # one date for all, so the pictures stay the same from one run to the next
  for f in walkDirRec(sampleHome, {pcFile, pcDir}):
    setLastModificationTime(f, fromUnix(1793097000))

makeSampleHome()
putEnv("HOME", sampleHome)
putEnv("XDG_DATA_HOME", sampleHome / ".local/share")
putEnv("XDG_CONFIG_HOME", sampleHome / ".config")

# ---- a fake screen of any size ---------------------------------------------------------------------

var
  W = 360
  H = 120
  touchNow = false
  pixels: seq[uint32]
  queue: seq[Event]
  ticks = 1000
  clip = ""
  view: proc ()

proc samplePlaces(): seq[tuple[name, path: string]] {.nimcall.} =
  @[("Home", getHomeDir()), ("Desktop", getHomeDir() / "Desktop"),
    ("Documents", getHomeDir() / "Documents"), ("Downloads", getHomeDir() / "Downloads"),
    ("Music", getHomeDir() / "Music"), ("Pictures", getHomeDir() / "Pictures"),
    ("Videos", getHomeDir() / "Videos")]

proc fakeDriver() =
  windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer; iconLen: int) =
    l.width = W; l.height = H; l.scaleX = 1; l.scaleY = 1; l.uiScale = 100
  windowRelays.getWindowLayout = proc (): ScreenLayout =
    ScreenLayout(width: W, height: H, scaleX: 1, scaleY: 1, uiScale: 100, touch: touchNow)
  windowRelays.refresh = proc () = discard
  windowRelays.setWindowTitle = proc (t: string) = discard
  windowRelays.setCursor = proc (c: CursorKind) = discard
  drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int;
                              dst: Rect; f: RGBAFormat): bool =
    for y in 0 ..< h:
      for x in 0 ..< w:
        let i = (dst.y + y) * W + dst.x + x
        if i >= 0 and i < pixels.len: pixels[i] = p[y * w + x]
    true
  inputRelays.pollEvent = proc (e: var Event; fl: set[InputFlag]): bool =
    if queue.len == 0: return false
    e = queue[0]
    queue.delete(0)
    true
  inputRelays.waitEvent = proc (e: var Event; t: int; fl: set[InputFlag]): bool =
    inputRelays.pollEvent(e, fl)
  inputRelays.getTicks = proc (): int = ticks
  inputRelays.shutdown = proc () = discard
  clipboardRelays.getText = proc (): string = clip
  clipboardRelays.putText = proc (t: string) = clip = t
  fontRelays.openFont = proc (path: string; size: int; style: FontStyles;
                              metrics: var FontMetrics): Font = Font(0)
  fontRelays.closeFont = proc (f: Font) = discard
  fontRelays.getFontMetrics = proc (f: Font): FontMetrics = FontMetrics()
  fontRelays.measureText = proc (f: Font; text: string): TextExtent = TextExtent()
  fontRelays.drawText = proc (f: Font; x, y: int; text: string;
                              fg, bg: Color): TextExtent = TextExtent()
  fontRelays.drawMeasuredText = nil
  systemRelays.places = samplePlaces
  systemRelays.openUrl = proc (url: string): bool {.nimcall.} = true      # (a link pressed by a check opens no browser: 0.99.60)
  # a window whose frame the app may draw (the 3.1 frame's picture)
  frameRelays.setSystemFrame = proc (on: bool): bool {.nimcall.} = true

proc run(n = 1) =
  var i = 0
  while i < n or queue.len > 0 or eventsWaiting() > 0:
    if i > 200:
      echo "too many frames; queue: ", queue.len
      quit 1
    if not beginFrame():
      echo "the app ended"
      quit 1
    view()
    endFrame()
    inc i
    ticks += 16

proc settle(ms: int) =
  ## Frames for `ms` milliseconds: work on other threads (a folder listed, pictures decoded) gets
  ## done meanwhile. (0.99.40: as many frames whatever the machine's speed -- a frame each 16 ms of
  ## the app's clock, 15 ms of real time slept between --, so a spinner's or an animation's phase is
  ## the same in every run: a busy machine's fewer frames changed a dozen pictures each time)
  for i in 0 ..< max(1, ms div 16):
    run(1)
    os.sleep(15)
  run(2)

proc resize(w, h: int; touch: bool) =
  W = w
  H = h
  touchNow = touch
  pixels = newSeq[uint32](W * H)
  queue.add Event(kind: WindowResizeEvent, x: W, y: H)
  run(2)

# ---- the guide's parts and examples -----------------------------------------------------------------

type
  ShotState = enum
    ssNormal = "Normal", ssTouch = "Touch screen", ssDark = "Dark scheme",
    ssFocused = "Keyboard focus", ssHover = "Mouse over", ssPressed = "Pressed",
    ssOpen = "Clicked / open", ssDisabled = "Disabled"
  Act = enum
    ## What is done to the control before every picture of it.
    acNone, acClick, acRightClick, acRest, acType, acDoubleClick
  Look = object
    ## A picture in a look of its own (a theme, a font, a size).
    label: string
    on, off: proc ()
    w, h: int                 ## 0: the example's
    touch: bool
  Shot = object
    name, part, title, about: string
    apis: seq[string]
    w, h: int
    states: seq[ShotState]
    looks: seq[Look]
    act: Act
    typed: string
    settle: int               ## ms of real time before the pictures
    inline: bool              ## shown where a part's text says {{pictures:name}}
    noPicture: string         ## why there is no picture
    decls, code: string
    draw: proc ()
    reset: proc ()            ## after each picture: the state put back
    both: bool                ## its states' pictures, then its looks'
  Part = object
    title, intro, outro: string

var
  parts: seq[Part]
  shots: seq[Shot]
  shotEnabled = true          ## false while the Disabled picture is drawn
  eqDemo = [6, 4, 0, -2, 3, 5]
  starsDemo = 4
  todoDemo = @[("Call the bank", true, "Today 10:00"), ("Book the hall", false, "Thu"),
               ("Send the training plan", false, "Yesterday")]
  editDemo = @[("Morning Tide", "4:12"), ("Desert Roads", "3:48"), ("Old Harbour", "5:02"), ("Night Market", "2:57")]
  flowCovers: seq[Bitmap]
  flowAt = 3
  target: Rect                ## where the mouse goes (`aim` after the widget)
  aimed = false
  hoverAfter: Rect            ## where the mouse goes after the click that opens it (an item lit)

proc part(title: string; intro = ""; outro = "") =
  parts.add Part(title: title, intro: intro, outro: outro)

proc demoCover(i: int): Bitmap =
  ## (an album's cover drawn in code: two colors, a sun, rings or stripes)
  const pal = [(color(236, 128, 44), color(116, 28, 64)), (color(40, 120, 200), color(10, 30, 70)),
               (color(250, 210, 90), color(200, 70, 40)), (color(60, 170, 140), color(20, 50, 60)),
               (color(170, 120, 220), color(40, 20, 80)), (color(220, 220, 214), color(90, 96, 110)),
               (color(230, 70, 70), color(40, 10, 20))]
  let n = 160
  result = newBitmap(n, n)
  let (a, b) = pal[i mod pal.len]
  for y in 0 ..< n:
    for x in 0 ..< n:
      var c = mixColor(a, b, y / n)
      let dx = float(x) - float(n) * 0.5 - float((i * 37) mod 40 - 20)
      let dy = float(y) - float(n) * 0.42
      let d = sqrt(dx * dx + dy * dy)
      case i mod 3
      of 0: (if d < float(n) * 0.22: c = mixColor(c, color(255, 255, 255), 0.7))
      of 1: (if (int(d) div 10) mod 2 == 0: c = mixColor(c, color(0, 0, 0), 0.25))
      else: (if ((x + y) div 14) mod 2 == 0: c = mixColor(c, color(255, 255, 255), 0.18))
      result.px[y * n + x] = 0xFF000000'u32 or (uint32(c.r) shl 16) or (uint32(c.g) shl 8) or uint32(c.b)
  result.changed()

template aim() =
  ## The widget drawn last is the one the mouse goes to.
  target = ui.lastRect
  aimed = true

template aimAt(fx, fy: float) =
  ## The mouse goes to this point of the widget drawn last (fractions of
  ## its width and height).
  target = rect(ui.lastRect.x + int(ui.lastRect.w.float * fx),
                ui.lastRect.y + int(ui.lastRect.h.float * fy), 0, 0)
  aimed = true

const
  std3 = @[ssNormal, ssTouch, ssDark]
  basic = @[ssNormal, ssTouch, ssDark, ssFocused, ssHover, ssPressed, ssDisabled]
  basicNoHover = @[ssNormal, ssTouch, ssDark, ssFocused, ssPressed, ssDisabled]
  input4 = @[ssNormal, ssTouch, ssDark, ssFocused, ssDisabled]
  focus4 = @[ssNormal, ssTouch, ssDark, ssFocused]
  popup4 = @[ssNormal, ssTouch, ssDark, ssOpen]

template example(nm, ttl, ab: string; ww, hh: int; apiNames: openArray[string];
                 st: seq[ShotState]; body: untyped) =
  shots.add Shot(name: nm, part: parts[^1].title, title: ttl, about: ab, apis: @apiNames,
                 w: ww, h: hh, states: st, code: astToStr(body), draw: proc () = body)

template example(nm, ttl, ab: string; ww, hh: int; apiNames: openArray[string];
                 st: seq[ShotState]; setup, body: untyped) =
  setup
  shots.add Shot(name: nm, part: parts[^1].title, title: ttl, about: ab, apis: @apiNames,
                 w: ww, h: hh, states: st, decls: astToStr(setup), code: astToStr(body),
                 draw: proc () = body)

proc opts(act = acNone; typed = ""; settle = 0; inline = false; noPicture = "";
          looks: seq[Look] = @[]; reset: proc () = nil; both = false) =
  ## More about the example just made. `both`: its states' pictures and its looks'.
  shots[^1].act = act
  shots[^1].typed = typed
  shots[^1].settle = settle
  shots[^1].inline = inline
  shots[^1].noPicture = noPicture
  shots[^1].looks = looks
  shots[^1].reset = reset
  shots[^1].both = both

proc look(label: string; on, off: proc (); w = 0; h = 0; touch = false): Look =
  Look(label: label, on: on, off: off, w: w, h: h, touch: touch)

proc lookOf(name: string; lk: UiLook; dark = false): Look =
  ## (a picture in one of the newer looks, in its own scheme, at a finger's sizes)
  look(name, proc () =
    uiLook = lk
    ui.theme = if dark: lookSchemes(lk).dark else: lookSchemes(lk).light,
    proc () =
      uiLook = lookClassic
      ui.theme = Classic, touch = true)

let phoneLooks = @[lookOf("Gloss", lookGloss), lookOf("Glass", lookGlass),
                   lookOf("Gloss, dark", lookGloss, true), lookOf("Harmony", lookHarmony)]

proc schemeLook(name: string; lk: UiLook; t: Theme): Look =
  ## (a picture in one of the newer looks in another scheme: its bars in that scheme's colors)
  look(name, proc () =
    uiLook = lk
    ui.theme = t,
    proc () =
      uiLook = lookClassic
      ui.theme = Classic, touch = true)

proc sized(looks: seq[Look]; w, h: int; glossOnly = true): seq[Look] =
  ## (those looks' pictures `w` x `h` -- Gloss's alone, its iOS 6 sizes bigger)
  for l in looks:
    var l = l
    if not glossOnly or l.label.startsWith("Gloss"):
      l.w = w
      l.h = h
    result.add l

# ======================================================================================================
# Getting started
# ======================================================================================================

part("Getting started", """
### Install

You need **Nim 2.4** (2.2 still builds the kit) and **a C compiler** (on Windows `choosenim`
brings MinGW-w64; on macOS `xcode-select --install`; on Linux `gcc` or
`clang` from your package manager; in Termux `pkg install nim clang`).
Then:

```sh
nimble install retroui                  # the library and its tools
retrokit doctor                       # checks what your machine has, and says how to fix it
retrokit new myapp --kind:business    # a ready app: hello, form, business, files, charts
cd myapp && nimble run
retrokit run --watch myapp.nim        # built and started again on every save (`keep` keeps values)
retrokit run --android myapp.nim      # on the phone adb sees, its log here
```

Nothing else to install: no GTK, Qt, SDL or browser engine. The fonts,
icons, PDF writer and decoders are built in, and only what an app calls
is linked.

### A first app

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

{{pictures:hello}}

`app` opens the window and runs its block once per frame, until the window
is closed. On a phone the app takes the whole screen.

### How immediate mode works

- **Controls are calls.** The UI is plain code that runs every frame. A
  control draws itself where the layout puts it and returns what happened.
  There are no widget objects to make, keep or free, and no callbacks.
- **A click is a `true`.** `if button("OK"): save()` -- `button` returns
  true in the frame it is clicked. `checkbox`, `edit`, `slider` and the
  others return true when they changed something.
- **Your variables hold the state.** `edit name` edits `name` in place;
  `checkbox("&Bold", bold)` flips `bold`; `listbox(items, sel)` moves
  `sel`. What your code draws is what the screen shows, so the screen is
  never out of step with your data.
- **Ids come by themselves.** A control is known by the variable it is
  bound to, or by its label (two "OK" buttons in one frame are told apart
  by their order). When a loop draws the same controls for each row, give
  each row its own id: `withId(i): ...` (or `pushId(i)` ... `popId()`).
  Some controls take a `key` for the same purpose.
- **Frames only when needed.** A frame runs when input comes, when a timer
  asks for one (`wakeIn(ms)`), or when work on another thread is done.
  Between frames the app sleeps. An unchanged frame is not drawn at all.
- **Mouse, keyboard and fingers.** Every control takes all three: Tab and
  the arrows, Space and Enter, `&` letters with Alt; a tap, a drag to
  scroll, a long press for the menu.

### The app's options

`app` takes options by name after the size, all optional:

```nim
const ledgerIcon = staticRead("ledger.png")

app "Ledger", 900, 600,
    theme = Dark,          # the colors (builtinThemes, or a Theme of your own)
    frame = wfClassic,     # wfAsBuilt (the default), wfSystem, wfClassic (Windows 3.1's)
    userFrame = true,      # the user may switch the frame (kept for the app)
    gpu = gmAuto,          # gmAuto, gmGpu, gmCpu
    scale = 125,           # the size of everything, in percent
    font = ufSans,         # the UI's font: ufSystem (the default), ufSans, ufSerif, ufMono
    zoom = 0,              # whole-pixel magnification (0: the display's)
    id = "ledger",         # the app's name for what the toolkit keeps for it
    icon = ledgerIcon,     # the window's picture (a PNG's bytes)
    look = "ledger":       # keep the look the user picks (appearanceSettings)
  label "Hello"
```

A misspelled option is a compile error that lists them all. `RETRO_FRAME`,
`RETRO_GPU`, `RETRO_SCALE`, `RETRO_THEME`, `RETRO_LOOK`, `RETRO_SIZE` and `RETRO_ZOOM`
win over them when the app starts: handy for trying a phone's size on a
desktop (`RETRO_SIZE=420x840 RETRO_TOUCH=1 RETRO_LOOK=gloss ./myapp`).

An app that runs its own frame loop calls `openApp` with the same options:

```nim
openApp("Hello", 320, 120, look = "hello")
while beginFrame():
  captionBar()
  label "Hello"
  endFrame()
  appFrameDone()
closeApp()
```

### Building and running

```sh
nim c -r -d:release -d:useMalloc hello.nim   # build and run
retrokit run hello.nim                       # the same, in one word
retrokit small hello.nim                     # the smallest build: optimized for size, stripped
retroapk hello.nim --install                 # an Android APK (on a phone, in Termux)
```

Build with `-d:useMalloc` (or put `switch("define", "useMalloc")` in your
`config.nims`): with it the memory a program lets go of goes back to the
system. From a clone of the repository, `nimble gallery` runs every
control in one window, and `nimble files`, `nimble ledger`, `nimble mail`
the bigger examples.

**Android, iOS, Windows from Linux, signing:** step by step in
[BUILDING.md](../BUILDING.md). An APK needs no Java, Gradle or Android
SDK, and no NDK when the computer has clang with lld, or zig.
""")

var helloName = "World"
var helloGreeting = "Hello, World!"
example("hello", "A first app", "", 320, 110, [], std3):
  row([50, -1]):
    label "&Name:"
    edit helloName
  row:
    if button("&Greet", isDefault = true):
      helloGreeting = "Hello, " & helloName & "!"
    if button("E&xit"): discard
  label helloGreeting
opts(inline = true)

# ======================================================================================================
# Layout
# ======================================================================================================

part("Layout", """
Controls go down the window, one under the other. `row` puts them side
by side, `col` stacks them inside a row, and groups, cards, forms, tabs and
splitters hold them. Sizes are **design pixels**: they grow with the
screen's density and with the size the user picks, so the same numbers fit
a phone, a laptop and a 4K screen. The window's content scrolls when it is
taller or wider than the window, always with the standard scroll bars.
""")

example("rows", "Rows and columns",
        "`row` puts controls side by side at their own widths; when the row is full they wrap. A label that ends in ':' wraps with the control after it, never alone at the end of a line (`keepWithNext` for any other pair). `col` makes a column inside a row.",
        360, 110, ["row", "col", "rowPx", "keepWithNext"], std3):
  var colA = true
  var colB = false
do:
  row:
    button "One"
    button "Two"
    button "Three"
  row:
    col:
      label "A column"
      checkbox("in a row", colA)
    col:
      label "Another one"
      checkbox("beside it", colB)

example("rowwidths", "Widths in a row",
        "`row([widths])` gives each control its width: a number is fixed, -1 shares the room left, -2 takes two shares, 0 is the control's own width.",
        380, 100, [], std3):
  var firstName = "Sultan"
  var lastName = "Al Isaiee"
  var docPath = "Documents/Budget.csv"
do:
  row([80, -1]):
    label "Name:"
    edit firstName
  row([80, -1, -2]):
    label "Shares:"
    edit firstName
    edit lastName
  row([80, 0, -1]):
    label "Own width:"
    button "Browse..."
    edit docPath

example("spring", "spring and space",
        "`spring()` pushes what comes after it to the row's right end: the place for OK and Cancel. In a column it pushes it to the bottom of the room there is: a button at a page's foot. `space(px)` leaves room, down in a column or right in a row.",
        380, 90, ["spring", "space"], std3):
  row:
    label "Total: 120.000"
    spring()
    button("OK", isDefault = true)
    button "Cancel"
  space(12)
  row:
    button "Left"
    space(40)
    button "After a space"


example("barewindow", "setBareWindow, a look of your own: setLook",
        "`setBareWindow(true)`: no title bar of the kit's (a phone's caption, the 3.1 frame's, none kept for one), no padding round the content (`Pad` 0) and `remainingH` the height that is truly left, however little -- for a widget-like app, a floating window, a canvas that fills the window; switchable at any time (`bareWindow`). An app's own frame loop that never calls `captionBar` gets no room for a title bar either. Sizes the app sets in `ui.m` stay set when the window's size changes. `setLook(lookGlass)` switches the look and its colors together (as light or dark as before, or as the system with `systemColors`); `setLook(lookGlass, dark = true)` keeps them dark whatever the system says. In a row, `space` after a `spring` is kept at the row's end, several springs share the room (two round a label put it in the middle), and `space(16, scaled = true)` counts in design pixels as `col` does.",
        360, 80, ["setBareWindow", "bareWindow", "setLook", "space"], std3):
  row:
    spring()
    label "In the middle"
    spring()
opts(noPicture = "A bare window is the app's own: nothing of the kit's round it.")

example("floating", "setFloatingWindow, setTransparentWindow",
        "`retroui/floating`: the app's window floats over the other apps -- on Android a window over them (the user allows \"Display over other apps\" once: `canFloat`, `askToFloat`; `retroapk --overlay`, added by itself), its activity behind; on a desktop kept above the others without a frame (`setWindowAbove`). A press beside the app's controls drags it; where it is is kept. `setFloatingSize` changes the floating window's size without its picture's: nothing is shown stretched while the app draws the new size. `setFloatOnly` keeps the app a floating window when it is opened again (`retroapk --float-only`: an activity no one sees). `setTransparentWindow`: the window clear where the app draws nothing, see-through as much as what it draws has alpha -- the GPU keeps the frame's alpha, the CPU makes it; on Linux X11 a compositor must run and it is asked before the window opens.",
        360, 80, ["setFloatingWindow", "floatingWindow", "canFloat", "askToFloat", "setFloatingSize",
                  "setFloatOnly", "moveFloatingWindow", "setTransparentWindow", "transparentWindow",
                  "setWindowAbove"], std3):
  if not floatingWindow() and canFloat(): discard
opts(noPicture = "A window over the other apps: the system shows it.")

example("group", "Groups, cards and separators",
        "A group box frames controls that belong together, as a 3.1 dialog does. A card is a raised panel with a title: the tiles of a dashboard. `separator` draws an etched line.",
        380, 130, ["group", "card", "separator"], std3):
  row([-1, -1]):
    group("Group box"):
      label "In a 3.1 group box"
    card("Card"):
      label "A raised panel"
  separator()
  label "Under a separator"

example("surface", "Surfaces: frosted glass, shadows, masks",
        "A surface is a panel drawn as you say: what is under it blurred -- real frosted glass, on the CPU and the GPU alike, kept while what is under it does not change -- a face over the blur, its corners rounded (what is put in it kept inside them), a soft shadow under it, a hairline round it (`Surface`: `blur`, `face`, `corner`, `shadow`, `border`, `pad`). `masked` keeps what is drawn in it inside rounded corners: a picture in a circle. In the Glass look the menus, the dialogs and the lists a combo box drops down are frosted glass themselves (`frostedGlass`; the user turns it off with \"See-through menus and dialogs\" in `appearanceSettings`).",
        380, 170, ["surface", "beginSurface", "endSurface", "frostedSurface", "drawSurface", "backdropBlur",
                   "masked", "beginMask", "endMask", "frostedFace", "frosted"], std3):
  let area = place(0, dp(150))
  for i in 0 ..< area.w div dp(16) + 1:
    fill(rect(area.x + i * dp(16), area.y, dp(8), area.h),
         if i mod 2 == 0: color(230, 120, 60) else: color(60, 150, 220))
  let glass = rect(area.x + dp(12), area.y + dp(14), dp(190), dp(110))
  drawSurface(glass, frostedSurface())
  text(glass.x + dp(16), glass.y + dp(16), "Frosted glass", ui.theme.text, style(bold = true))
  let card = rect(area.x + dp(222), area.y + dp(14), dp(130), dp(56))
  drawSurface(card, Surface(face: ui.theme.face, corner: float(dp(8)), shadow: dp(8), border: ui.theme.shadow))
  text(card.x + dp(12), card.y + dp(18), "A floating card", ui.theme.text)
  let ring = rect(area.x + dp(258), area.y + dp(84), dp(56), dp(56))
  masked(ring, float(ring.w) / 2):
    fill(ring, color(40, 160, 110))
    text(ring.x + dp(9), ring.y + dp(20), "circle", color(255, 255, 255))

example("glass", "The modern glass: glassSurface",
        "With the modern glass effect (`glassEffect`, on in the Glass look; \"Glass effect\" in `appearanceSettings`) Glass is glass everywhere: the tab bar a capsule floating over the content, which shows through it blurred and scrolls its end out from under it (`ui.floatInset`); the navigation bar, a search bar under it and the status bar one band of glass, what scrolls up under them seen through it blurred, their buttons capsules of glass; menus, dialogs, sheets, alerts and the side menu glass with their edges lit. `glassSurface(r, radius, tint)` draws a pane of it of your own -- what is under it blurred and seen through it, a sheen of light down from its top, its edges lit (`glassRim`); `glassFx()` says whether the effect is on.",
        380, 170, ["glassSurface", "glassRim", "glassFx"], std3):
  let area = place(0, dp(150))
  for i in 0 ..< area.w div dp(16) + 1:
    fill(rect(area.x + i * dp(16), area.y, dp(8), area.h),
         if i mod 2 == 0: color(230, 120, 60) else: color(60, 150, 220))
  let pane = rect(area.x + dp(14), area.y + dp(16), dp(220), dp(56))
  glassSurface(pane, float(pane.h) / 2)
  text(pane.x + dp(22), pane.y + (pane.h - FontH) div 2, "A capsule of glass", ui.theme.text, style(bold = true))
  let card = rect(area.x + dp(40), area.y + dp(86), dp(180), dp(52))
  glassSurface(card, float(dp(14)), ui.theme.window)
  text(card.x + dp(14), card.y + (card.h - FontH) div 2, "A card, its edge lit", ui.theme.text)


example("liquidglass", "The glass effect: lens, light, clear or tinted",
        "The glass bends what is under it at its edge as a lens's thick rim does (`backdropBlur`'s `lens`), its light glints where it falls (`glassLight`; under the pointer or a finger; the phone's tilt with `glassTilt`), and `glassTint` takes it from clear (0.0: what is under it shows most) to tinted (1.0: frosted, easiest to read); `glassSolid` (reduce transparency, followed from the system) makes it solid. `glassParams` says how it is drawn now; `concentric` rounds a shape inside another round the same center; `scrollEdge` fades content going under a bar of the app's own; `glassKnob` the knob of a slider or switch that swells into clear glass while dragged. Tool bars group their buttons in capsules of glass between `toolSeparator`s; menus grow out of where they hang from.",
        380, 170, ["glassTint", "glassSolid", "glassParams", "glassLight", "concentric", "scrollEdge", "glassKnob",
                   "backdropBlur"], std3):
  let area = place(0, dp(150))
  for i in 0 ..< area.w div dp(16) + 1:
    fill(rect(area.x + i * dp(16), area.y, dp(8), area.h),
         if i mod 2 == 0: color(230, 120, 60) else: color(60, 150, 220))
  let clearPane = rect(area.x + dp(14), area.y + dp(14), dp(160), dp(54))
  glassSurface(clearPane, float(clearPane.h) / 2, clear = true)
  text(clearPane.x + dp(20), clearPane.y + (clearPane.h - FontH) div 2, "Clear", ui.theme.text, style(bold = true))
  let tinted = rect(area.x + dp(190), area.y + dp(14), dp(160), dp(54))
  glassSurface(tinted, float(tinted.h) / 2)
  text(tinted.x + dp(20), tinted.y + (tinted.h - FontH) div 2, "Regular", ui.theme.text, style(bold = true))
  let card = rect(area.x + dp(14), area.y + dp(84), dp(336), dp(56))
  glassSurface(card, float(dp(20)))
  let inner = rect(card.x + dp(8), card.y + dp(8), dp(120), card.h - dp(16))
  roundRect(inner, concentric(float(dp(20)), dp(8)), withAlpha(accentColor(), 120))
opts(looks = @[lookOf("Glass", lookGlass)])


example("glassmaterial", "The glass material: glassMaterial",
        "A pane of the glass material: a dark frosted card that is mostly itself -- one flat body, a band of light along it from its lower left to its upper right, the accent glowing up from under its foot, a fine grain that stays put, a hairline rim lit at its upper left and lower right, the corners a squircle's. `show` says how much of what is behind it shows through: `gsClear` (a quarter to a third, hardly blurred), `gsFrosted` (about half, blurred), `gsSolid` (none; also with `glassSolid`, and where nothing can be blurred), `gsTint` (as clear, over a picture the app blurred itself: nothing blurred again, 0.99.10). A picture in its shape: `let (c, sq) = glassCorner(r)`, then `drawBitmap(r, b, c, sq)` or `beginMask(r, c, sq)`. On a light page it is milky, so dark words read on it over a dark picture too, with a soft shadow under it. Its numbers are `glassRecipeDark` and `glassRecipeLight` (`GlassRecipe`: body, band, glow, grain, rim, radius, how much shows, blur, shadow), `glassRecipe()` the one in use; the Glass look's cards, groups, sheets, menus and bars are made of it with the glass effect. What goes on it -- words, pictures, controls -- is drawn after it, solid.",
        380, 210, ["glassMaterial", "GlassShow", "GlassRecipe", "glassRecipeDark", "glassRecipeLight",
                   "glassRecipe", "materialRadius", "materialBehind"], std3):
  let area = place(0, dp(190))
  fill(area, if lumaOfColor(ui.theme.window) < 128: color(26, 26, 26) else: color(214, 216, 220))
  let ink = if lumaOfColor(ui.theme.window) < 128: color(255, 255, 255) else: color(40, 42, 46)
  ring(float(area.x + dp(60)), float(area.y + dp(150)), float(dp(70)), float(dp(4)), ink)
  thickLine(float(area.x + dp(250)), float(area.y + dp(10)), float(area.x + dp(350)), float(area.y + dp(170)),
            float(dp(4)), ink)
  let card = rect(area.x + dp(40), area.y + dp(14), dp(300), dp(160))
  glassMaterial(card, float(dp(30)), accent = color(46, 209, 106))
  text(card.x + dp(24), card.y + dp(18), "21.8", ui.theme.text, style(light = true, size = 3.0))
  text(card.x + dp(24), card.y + dp(96), "AVG. SPEED:", materialMuted(), style(mono = true, bold = true))
  text(card.x + dp(150), card.y + dp(96), "30 KM/H", ui.theme.text, style(mono = true, bold = true))
  for i in 0 ..< 22:
    let h = dp(6) + int(float(dp(26)) * abs(sin(float(i) * 0.5)))
    fill(rect(card.x + dp(24) + i * dp(11), card.y + dp(146) - h, dp(6), h), color(46, 209, 106))
opts(looks = @[lookOf("Glass, dark", lookGlass, true), lookOf("Glass", lookGlass)])

example("materialcard", "materialCard, materialLabel, materialValue, onMaterial",
        "A card of the glass material in the page's layout, as tall as what is in it (`materialCard(accent): ...`; `beginMaterialCard` takes its width, least height, corners, padding and how much shows through). Its controls are drawn on it (`onMaterial(accent): ...` for a pane of your own): in the Glass look their tracks and faces see-through, a hairline round them, and what is chosen or on in the card's accent -- the chosen segment, a switch that is on, a slider's filled part, the default button. `materialValue` writes a value in large numerals (`style(light = true)`) with its unit smaller and muted; `materialLabel` a label in small capitals of the monospaced font, muted, its value after it or at the line's far end (`apart`); `materialMuted` is that gray.",
        380, 260, ["materialCard", "beginMaterialCard", "endMaterialCard", "onMaterial", "onMaterialNow",
                   "materialValue", "materialLabel", "materialMuted"], std3):
  var cardSeg = 1
  var cardAlerts = true
  var cardLevel = 60
do:
  materialCard(color(10, 132, 255)):
    row:
      materialValue("1.9", "L today")
      spring()
      segmented(["Day", "Week"], cardSeg)
    materialLabel("Goal", "2.5L", apart = true)
    row:
      toggle("Alerts", cardAlerts)
      slider(cardLevel, 0, 100, w = dp(120))
    row:
      discard button("Save", isDefault = true)
      discard button("Later")
opts(looks = @[lookOf("Glass, dark", lookGlass, true), lookOf("Glass", lookGlass)])

example("harmony", "The Harmony look: flat, quick, in the scheme's colors",
        "`setLook(lookHarmony)` (or `uiLook = lookHarmony` before the app starts): each face one plain color -- no outline, light, shine or shadow, nothing blurred. Buttons are gray pills, their labels in the highlight (the default one the highlight, its label white); cards of rows are white on a light gray window; a switch, a check box, a radio button are the highlight when on, a ring when off; a chosen row a pale wash of the highlight; a page's bar its window's color, Back an arrow, the title after it. The newer looks' shapes and sizes, so an app changes look without anything moving -- and the quickest of the rounded looks to draw (docs/benchmarks.md). Its schemes are `HarmonyLight` and `HarmonyDark`; in any other scheme it takes that scheme's colors. A control of one's own: `flatLook()` says the look is on, `flatVeil()` is a button's or a field's face (the text's color, a little of it, over what is under it), `flatCard()` a card's, `flatInk()` a label in the highlight (lighter on a dark window). The tab bar's and the side rail's chosen place is a soft pill of the highlight, its icon and name in `flatChosen()` -- the highlight made dark enough to read on the bar, 4.5 to 1 at least by `contrastOf(a, b)` -- and its name bold.",
        380, 330, ["lookHarmony", "flatLook", "flatVeil", "flatCard", "flatInk", "flatChosen", "contrastOf",
                   "HarmonyLight", "HarmonyDark"], std3):
  var hWifi = true
  var hSync = false
  var hSeg = 0
  var hFind = ""
do:
  discard searchBar(hFind, "Search", cancel = "")
  segmented(["Recent", "Browse", "Me"], hSeg)
  tableGroup "Downloads and updates":
    discard tableRow("Auto-update apps", "Wi-Fi only", taChevron)
    discard tableSwitch("Sync apps", hSync, subtitle = "Apps you install elsewhere, here too")
    discard tableSwitch("Wi-Fi", hWifi)
  row:
    discard button("Open", isDefault = true)
    discard button("Install")
opts(looks = @[lookOf("Harmony", lookHarmony), lookOf("Harmony, dark", lookHarmony, true)])

example("fadingedges", "Fading edges: what scrolls out of sight",
        "In the Glass, Gloss and Harmony looks what scrolls out of sight at a page's or a list's top and foot fades into what is under it, as HarmonyOS's lists do, instead of being cut off in a line (0.92); at the very top only the foot fades. `fadeScrolling` (true as it comes; the user's \"Fading edges\" in the Appearance settings, kept with the look) turns it off. A scrolling control of one's own asks `fadingEdges()` and draws `scrollFade(r, scrolled, most, under)` over its edges, `under` the flat color its content is on.",
        360, 220, ["fadeScrolling", "fadingEdges", "scrollFade"], std3):
  discard
do:
  # (scrolled a little, for the picture: both edges fade)
  let pid = peekId(fnv("panel" & "fadecities"))
  if state(pid).aux != 0: state(pid).scrollY = dp(56)
  beginPanel(-1, "fadecities", plain = true)
  tableGroup "Cities":
    for c in ["Muscat", "Sohar", "Nizwa", "Salalah", "Sur", "Ibri", "Rustaq", "Bahla", "Khasab"]:
      discard tableRow(c, "", taChevron)
  endPanel()
opts(looks = @[lookOf("Harmony", lookHarmony), lookOf("Glass", lookGlass), lookOf("Gloss, dark", lookGloss, true)])

example("form", "Forms and fields",
        "`form` lines up labels and their controls in two columns (0: the labels as wide as the longest). On a phone the label goes above its control.",
        340, 120, ["form", "field"], std3):
  var customer = "Al Noor Trading"
  var invoiceAmount = 1234.5
  var paid = true
do:
  form 0:
    field "&Customer:": edit customer
    field "&Amount:": numberEdit invoiceAmount
    field "": checkbox("&Paid", paid)

example("adaptive", "adaptive, and the window's size",
        "`adaptive(minW)` makes as many equal columns as fit, each at least `minW` wide, and its cards flow through them. Three columns on a desktop, one on a phone, from the same code. `isCompact`, `sizeClass` and `responsive` tell the code how much room there is.",
        520, 130, ["adaptive", "responsive", "isCompact", "sizeClass", "columnsFor", "dp"], std3):
  adaptive(140):
    card("Sales"): label "OMR 1,240"
    card("Stock"): label "312 items"
    card("Orders"): label "18 open"
opts(looks = @[look("A desktop window", proc () = discard, proc () = discard),
               look("A phone", proc () = discard, proc () = discard, w = 230, h = 260, touch = true)])

example("scroll", "Scrolling: scrollPanel, panel, pane",
        "The window's page scrolls by itself. `scrollPanel(height)` scrolls a part of it, in a frame; `panel` is a framed white page down to the bottom (a page beside a tree, as in File Manager); `pane` scrolls on the dialog's face. `withId` gives the rows drawn by a loop ids of their own. Rows you draw yourself cost on every frame, each one: `visibleRows` draws only those in view and keeps the others' room, so a list of thousands costs what fits on the screen -- `scrollToRow(n, key)` brings its row `n` to the top. Scrolling areas inside one another pass a swipe on at their ends, as on Android: a list in a panel swiped down at its top moves the panel; the scroller a swipe began with keeps it (`panShare`, for a scroller of your own).",
        340, 140, ["scrollPanel", "panel", "pane", "visibleRows", "revealInPanel", "withId", "pushId", "panShare",
                   "scrollToRow"], std3):
  var scrollChecks = newSeq[bool](20)
do:
  label "Twenty rows in 100 pixels:"
  scrollPanel 100:
    for i in visibleRows(scrollChecks.len):
      withId(i):
        checkbox("Item " & $(i + 1), scrollChecks[i])

example("tabs", "Tabs",
        "Pages of a dialog. `sel` is the page shown; Ctrl+Tab and the arrows move between them. `sameHeight` keeps the pages one height, so the dialog does not jump.",
        340, 110, ["tabs", "setTabLook"], focus4):
  var tabSel = 0
do:
  tabs(tabSel, ["&General", "&Look", "&Advanced"], sameHeight = true):
    label("The page of tab " & $(tabSel + 1))

example("split", "Splitters: split, vsplit",
        "Two panes with a bar between them to drag: side by side (`split`) or one above the other (`vsplit`). `pos` is where the bar is; keep it in your settings. `setSplitLook(slQuiet)` (0.99.38) draws every bar of the app in the window's colour, a small grip in its middle lit under the pointer (`splitLook()`); `slAuto`, the default (0.99.45), the look's -- 3.1's raised bar in Classic, in the newer looks a hairline with a grip seen at rest --; `slRaised` 3.1's in every look. `split(pos, height, minLeft, minRight)` (0.99.46) gives each side a smallest size, and then `pos` is in design pixels as they are, so a place kept in the settings stays right at every scale; `beginSplit` has every option by name. The bar is a stop of Tab between its two panes: the arrows move it, Shift by more, Home and End to its ends; a finger takes it from 14 points beside it; a screen reader finds a slider (`label` names it).",
        360, 110, ["split", "vsplit", "beginSplit", "splitBar", "setSplitLook", "splitLook"], std3):
  var split1 = 140
  var splitFruits = @["Apple", "Banana", "Cherry", "Dates", "Figs", "Grapes"]
  var splitFruit = 1
do:
  split(split1, 100, 90, 120):
    listbox(splitFruits, splitFruit, rows = -1)
  do:
    paragraph("Drag the bar between the panes.")

example("sidepane", "sidePane",
        "Content with a details pane beside it when there is room, and under it on a phone held upright: the details pane of an explorer, the inspector of an editor.",
        400, 110, ["sidePane", "paneBeside"], std3):
  var paneW = 150
  var paneH = 100
  var paneFruits = @["Apple", "Banana", "Cherry", "Dates"]
  var paneFruit = 0
do:
  sidePane(true, paneW, paneH):
    listbox(paneFruits, paneFruit, rows = -1)
  do:
    factList({"Name": paneFruits[paneFruit], "Kind": "Fruit"})

# ======================================================================================================
# Text
# ======================================================================================================

part("Text", """
Text, headings, links, icons and tips. Text is the system's own font unless
the app chooses another (see [Looks](#looks)) -- FreeSans in these pictures;
Arabic is joined and runs right to left everywhere.
""")

example("label", "label, paragraph, heading",
        "Static text (a `heading` wider than its room wraps, 0.99.38). A `&` before a letter underlines it, and Alt with that letter moves the focus to the control after the label. Ending in ':', it names that control: in a row that wraps, the two go to the next line together. A paragraph is in the UI's font. A right-to-left paragraph -- Arabic -- in a left-to-right interface sets its lines from the right (`lineStart` tells where a line starts); text whose marks reach out of its line -- fully vowelled Arabic in large text -- is as tall as they reach (`inkReach`).",
        360, 150, ["label", "paragraph", "heading", "lineStart"], std3):
  heading("Quarterly report", 2)
  label "&Name: (a label with a mnemonic)"
  paragraph("A paragraph wraps to the room it has, as 3.1's static text did.")
  paragraph("صحار مدينة على ساحل الباطنة، ومنها أبحر السندباد.")

example("styledtext", "styledText, link, badge",
        "Text in a style of its own (bold, italic, mono, underlined, larger), a link that is true when clicked, and a small count in a colored badge.",
        360, 90, ["styledText", "link", "badge"], std3):
  styledText("Bold, italic and mono", style(bold = true))
  styledText("Italic, underlined", style(italic = true, underline = true))
  row:
    if link("Open the website"): discard
    badge("3")
    badge("NEW", color(0, 128, 0))

example("streamingtext", "streamingText",
        "Text that grows as it comes -- a model's answer streamed in, a log, a transcript --: what came since the frames before fades in, piece by piece, instead of popping up. Laid out as `paragraph`; the first time a text is seen it shows whole.",
        360, 70, ["streamingText"], std3):
  streamingText("The answer comes a few words at a time, and the newest fade in from the colour under them.",
                key = "answer")

example("icons", "icon, iconLabel, image",
        "The 109 pixel icons of the 3.1 manner (`px...`) and the Nerd Fonts symbols (`nf...`) are text: `icon` draws one, `iconLabel` one with a label. `image` draws an `Icon` at its size.",
        360, 110, ["icon", "iconLabel", "image"], std3):
  row:
    for g in [pxFolder, pxComputer, pxTrashFull, pxWarning, pxPrint, pxSave]: icon(g, size = 2.0)
  iconLabel(pxDocuments, "Documents")
  iconLabel(nfGithub, "Nerd Fonts icons too", iconColor = color(0, 0, 128))
  image(glyphIcon(nfFolderOpen, color(222, 170, 40), 32))

example("tooltip", "tooltip",
        "A tip for the control drawn last, shown when the mouse rests on it. Fingers have no hover, so a touch screen shows none.",
        320, 80, ["tooltip"], std3):
  if button("&Save"): discard
  tooltip "Save the document (Ctrl+S)"
opts(act = acRest)

example("marker", "marker",
        "Words marked as with a marker pen (0.99.44): a band of color behind their lower two thirds, its ends a little ragged, placed as a label. Its color a yellow by default, softer on a dark window; `marker(\"41 OMR\", goodColor())` another.",
        360, 60, ["marker"], std3):
  row:
    label "Tonight:"
    marker("sold out")
    marker("41 OMR", goodColor(), bold = true)

# ======================================================================================================
# Buttons
# ======================================================================================================

part("Buttons")


example("whatsthis", "helpText, What's This?",
        "What a control is for, a sentence or two, for the guide's context help: `helpText` after it. Shift+F1 (or `startHelpMode`, a Help menu's What's This? item) puts a question mark by the pointer: the next click on a control shows its help in a pop-up and works nothing; F1 with the focus on it shows it too. A control with only a `tooltip` shows its tooltip there. `helpMode` says whether the question mark is up.",
        340, 130, ["helpText", "startHelpMode", "helpMode"], std3):
  var helpAsked = false
do:
  if not helpAsked:           # (the pictures: What's This?, then a click on Print)
    startHelpMode()
    helpAsked = true
  row:
    if button("&Print"): discard
    target = ui.lastRect
    aimed = true
    helpText "Prints the document on the printer you chose."
    if button("Pre&view"): discard
    tooltip "Shows the pages as they will print"
opts(act = acClick, reset = proc () = helpAsked = false)

example("ellipsize", "ellipsize, ellipsizeMiddle, ellipsizePath",
        "Words cut short to fit: `ellipsize` at their end, `ellipsizeMiddle` in their middle (names whose ends tell them apart), `ellipsizePath` a path as the guide has it -- its first folder and its name kept, \"...\" for the folders between. Show the whole as the tooltip. `elided(s, maxW)` is `ellipsize` kept for a text drawn every frame: nothing copied, nothing measured again. `wrappedLines(s, editTextWidth(w))` are the lines a multi-line text box `w` wide shows; `editHeight(s, w)` the height it needs to show them all.",
        380, 90, ["ellipsize", "ellipsizeMiddle", "ellipsizePath", "elided", "wrappedLines", "editTextWidth",
                  "editHeight"], std3):
  label ellipsizePath("/home/sultan/Documents/Reports/2026/November/annual-report-final.pdf", dp(300))
  label ellipsizeMiddle("annual-report-final-version-three.pdf", dp(220))
  label ellipsize("A long title that does not fit in the room it has", dp(220))

example("button", "button",
        "A push button: true in the frame it is clicked. `isDefault` gives it the 3.1 default ring, and Enter clicks it.",
        300, 60, ["button"], basic):
  var okClicks = 0
do:
  row:
    if button("&OK", isDefault = true, enabled = shotEnabled): inc okClicks
    aim()
    button("Cancel", enabled = shotEnabled)


example("unfold", "unfoldButton",
        "A button that shows more of a dialog -- \"Options >>\" folded, \"Options <<\" unfolded --: the choices most people never need, kept out of the way; the dialog grows by what the app draws while it is open.",
        320, 110, ["unfoldButton"], std3):
  var moreOptions = true
  var matchCase = false
do:
  unfoldButton("&Options", moreOptions)
  if moreOptions: checkbox("Match &case", matchCase)

example("glassbutton", "glassButton",
        "A button of glass: a capsule with its label or an icon, `prominent` tinted in the highlight for the one action that matters on the screen, `clear` for one over a picture. Pressed it swells a little, the light where the finger is. Without the glass effect it is a usual button (the accent one when prominent).",
        360, 80, ["glassButton"], std3):
  row:
    glassButton("Cancel")
    glassButton("Done", prominent = true)
    glassButton("", glyph = nfShare)
opts(looks = phoneLooks, both = true)

example("picbuttons", "Buttons with a picture",
        "A button with an icon shows it four ways: the text beside it, below it, the icon only (the text becomes its tooltip), or the text only. `glyphPic` makes a Nerd Fonts symbol the picture.",
        420, 80, ["glyphPic"], std3):
  row:
    button("Open", pxOpen, blTextBeside)
    button("Print", pxPrint, blTextBelow)
    button("Save", glyphPic(nfContentSave), blIconOnly)
    button("Text only", pxSave, blTextOnly)

example("segmented", "segmented",
        "A row of joined buttons of which one is down: Day, Week, Month.",
        300, 60, ["segmented", "segmentedWidth"], basicNoHover):
  var view2 = 1
do:
  segmented(["Day", "Week", "Month"], view2, enabled = shotEnabled)
  aim()
opts(looks = phoneLooks, both = true)


example("togglegroup", "toggleGroup",
        "`segmented`'s look with several pressed in at once (0.99.35): bold, italic, underline. A click or a tap presses one in or lets it out; with the focus the arrows move among them and Space presses.",
        300, 60, ["toggleGroup"], basicNoHover):
  var shotStyles = [true, false, true]
do:
  toggleGroup(["Bold", "Italic", "Underline"], shotStyles, enabled = shotEnabled)
  aim()
opts(looks = phoneLooks, both = true)

example("styled", "Control styles: ControlStyle, styled",
        "A kind of control drawn your way instead of the look's: its face (`Paint`: one color or shaded from top to foot), under the pointer, held, chosen or on (`selected`: none, the accent), its knob, its label's color and style, a line round it, its corners (999: a capsule) and a soft shadow. App-wide in `buttonStyle` (a `menuButton` and a `splitButton` too), `segmentStyle`, `switchStyle`, `sliderStyle` and `fieldStyle` (text boxes, combo boxes, search boxes, date fields: `selected` the ring while it has the keys) -- and every other kind's (`styleAll`); for the controls of a block with `styled(buttonStyle, pill): ...`. A style whose face has no color is off: the look draws. With `keepLook` (0.99.51) a slider or a switch is drawn by the look still, in the style's colors: its `face` the track, `selected` what is filled or on, `knob` the knob -- in Liquid Glass it swells into glass while it is held, as ever. `styledFace`, `styledInk`, `styledKnob` and `styledField` draw a face of your own control in a style.",
        380, 130, ["ControlStyle", "Paint", "paint", "styled", "buttonStyle", "segmentStyle", "switchStyle",
                   "sliderStyle", "fieldStyle", "fieldInk", "styleOn", "styledFace", "styledInk", "styledKnob",
                   "styledField", "fillPaint", "styleRadius", "styleDraws"], std3):
  let pill = ControlStyle(face: paint(color(52, 54, 60), color(36, 38, 42)), ink: color(240, 240, 242),
                          selected: paint(color(255, 92, 70)), radius: 999, shadow: 4,
                          border: color(90, 92, 98), text: style(bold = true))
  var styledOn = true
  var styledPick = 0
  var styledLevel = 40
do:
  styled(buttonStyle, pill):
    row:
      discard button("Play", isDefault = true)
      discard button("Queue")
  styled(segmentStyle, pill):
    segmented(["Songs", "Albums", "Radio"], styledPick)
  styled(switchStyle, pill):
    styled(sliderStyle, pill):
      row:
        toggle("Shuffle", styledOn)
        slider(styledLevel, 0, 100, w = dp(150))

example("styleall", "styleAll: every control the app's way",
        "Every kind of control drawn one way of the app's own from a few colors (0.99.43): `styleAll(accent, face, line, ink, muted, radius)` sets the styles of buttons, segments, switches, sliders and fields and those of check boxes and radio buttons (`checkStyle`), tool buttons (`toolStyle`), links (`linkStyle`), chips and tags (`chipStyle`), cards, stat tiles and table groups (`cardStyle`), tabs (`tabStyle`), a list's or a grid's chosen row and framed scroll areas (`listStyle`, `fieldStyle`), menus (`menuStyle`), progress bars and meters (`progressStyle`), message bubbles (`bubbleStyle`), sheets (`sheetStyle`), tooltips (`tipStyle`) and scroll bars (`scrollStyle`). Called at the frame's start after `schemePair`, the colors it is not given follow the scheme, light or dark; change any style after it. `styleNone` gives them all back to the look.",
        380, 200, ["styleAll", "styleNone", "checkStyle", "toolStyle", "linkStyle", "chipStyle", "cardStyle",
                   "tabStyle", "listStyle", "menuStyle", "progressStyle", "bubbleStyle", "sheetStyle",
                   "tipStyle", "scrollStyle"], std3):
  var saOn = true
  var saPick = 1
  var saTab = 0
do:
  let night = lumaOfColor(ui.theme.window) < 128
  styleAll(accent = (if night: color(182, 148, 255) else: color(102, 53, 174)),
           face = (if night: color(27, 23, 37) else: color(255, 255, 255)))
  try:
    row:
      discard button("Refresh", isDefault = true, enabled = shotEnabled)
      discard button("Export", enabled = shotEnabled)
      discard checkbox("Breakfast", saOn, enabled = shotEnabled)
    segmented(["Night", "Week", "Month"], saPick, enabled = shotEnabled)
    row:
      discard chips(["Base", "Comp set", "All"], [true, false, false])
      link("Live rates")
    progress(0.62)
    discard tabStrip(["Rates", "Hotels", "Notes"], saTab, closable = false, addButton = false)
    aim()
  finally: styleNone()

example("control", "control: a control of your own",
        "For a control you draw yourself: `control(id, r, role, label)` gives what happened to it this frame -- the pointer over it, held, clicked or tapped, the keyboard's focus (Tab and Shift+Tab reach it in the order controls are drawn), Space or Enter as a click while it has it -- and a screen reader reads it as `role` named `label` (its `value`, `checked`, `chosen`) and can press it. Draw it by what it says; `focusDots` round it shows the focus. `style = s` (0.99.51), a `ControlStyle`, has its face drawn as a button's is -- at rest, under the pointer, held, `checked` or `chosen` -- and its focus: you draw what is on it. The looks' own pieces are for it too (0.99.46): `dropArrow` the arrow of what opens, `boxChevron` one at the end of a box, `dropFace` the face of what drops from it, `slideBar` a slider's bar and knob, `cardLine` whether the look puts a line round a card, `liquidSwell` how far a glass button swells while it is held.",
        320, 90, ["control", "dropArrow", "boxChevron", "dropFace", "slideBar", "cardLine", "liquidSwell"],
        basicNoHover):
  var dialOn = false
do:
  let r = place(dp(64), dp(64))
  let hit = control(idOf("dial"), r, arToggleButton, "Power", checked = dialOn, enabled = shotEnabled)
  if hit.clicked: dialOn = not dialOn
  disc(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w div 2),
       if hit.down: mixColor(ui.theme.face, ui.theme.text, 0.2) else: ui.theme.face)
  ring(float(r.x + r.w div 2), float(r.y + r.h div 2), float(r.w div 2) - 1, 2,
       if dialOn: accentColor() else: ui.theme.gray)
  text(r.x + r.w div 2 - textWidth(nfPower) div 2, r.y + (r.h - FontH) div 2, nfPower,
       if dialOn: accentColor() else: ui.theme.text)
  if hit.focused: focusDots(inset(r, -2))

example("menubutton", "menuButton, splitButton",
        "A button that drops a menu (`menuButton`: the index chosen, else -1), and a button with two parts (`splitButton`): the left one does the usual thing, the arrow offers the others.",
        340, 140, ["menuButton", "splitButton"], std3):
  row:
    let pick = menuButton("&Export", ["PNG", "JPEG", "-", "PDF"])
    aim()
    if pick >= 0: discard
    let sb = splitButton("&Save", ["Save As...", "Save a Copy..."])
    if sb.clicked: discard
opts(act = acClick)

example("buttonrow", "buttonRow",
        "The buttons at the foot of a dialog, right-aligned, the first the default: the number clicked (from 1), else 0.",
        340, 60, ["buttonRow"], std3):
  case buttonRow(["OK", "Cancel", "Help"])
  of 1: discard
  of 2: discard
  else: discard

example("buttonat", "buttonAt",
        "A button at a place of your own: over a picture, on a bar you lay out yourself. `down` draws it held in.",
        300, 90, ["buttonAt"], std3):
  var mapZoom = 3
do:
  let r = canvas(220, 60)
  fill(r, color(0, 96, 128))
  if buttonAt("zoom-in", rect(r.x + 8, r.y + 8, 30, 24), "+"): inc mapZoom
  if buttonAt("zoom-out", rect(r.x + 42, r.y + 8, 30, 24), "-"): dec mapZoom
  discard buttonAt("layers", rect(r.x + 76, r.y + 8, 30, 24), "", pxPictures, blIconOnly, down = true)

example("buttongroup", "buttonGroup",
        "Buttons joined in one row, each its own action (0.99.44) -- a choice of one is `segmented`: the one clicked, -1 none. Each is reached by Tab; Alt and its letter press it.",
        320, 60, ["buttonGroup"], basicNoHover):
  case buttonGroup(["&Copy", "&Paste", "Cu&t"], enabled = shotEnabled)
  of 0: discard
  else: discard
  aimAt(0.2, 0.5)

example("pressable", "pressable",
        "An area pressed as a whole -- a card, a row of a picture and words -- (0.99.44): whatever its block draws, lit under the pointer, shaded held, reached by Tab, a button to screen readers. `clicked` true when it was clicked or tapped; `beginPressable` and `endPressable` are its two halves.",
        320, 90, ["pressable", "beginPressable", "endPressable"], @[ssNormal, ssTouch, ssDark, ssFocused, ssHover, ssPressed]):
  var pressedHotel = 0
do:
  var tapped = false
  pressable("hotel", dp(52), tapped):
    label "Mercure Sohar", bold = true
    label "Sohar, 41 OMR tonight"
  aim()
  if tapped: inc pressedHotel

example("themetoggle", "themeToggle",
        "The light-or-dark button (0.99.44): a sun, a moon in the dark; a click opens Light, Dark and System -- `mode` 1, 2 and 0. True when it changed; the app shows it with `schemePair(light, dark, followSystem = mode == 0, useDark = mode == 2)`.",
        200, 60, ["themeToggle"], std3):
  var themeMode = 0
do:
  row:
    themeToggle(themeMode)
    label (case themeMode
           of 1: "Light"
           of 2: "Dark"
           else: "As the system")

# ======================================================================================================
# Choices
# ======================================================================================================

part("Choices")

example("checkbox", "checkbox",
        "A yes or no, bound to a `bool`: the 3.1 box with its X. True when it flips.",
        300, 70, ["checkbox"], basicNoHover):
  var autoSave = true
  var backups = false
do:
  checkbox("&Auto save", autoSave, enabled = shotEnabled)
  aim()
  checkbox("Keep &backups", backups, enabled = shotEnabled)


example("checkbox3", "checkbox of three states, mixedOf",
        "A check box bound to a `CheckState`: `csMixed` shows that what is chosen together differs (some bold, some not) -- 3.1 fills it with gray dots, the newer looks put a dash in it. Clicked it goes on, then off, and back to mixed when it began mixed. `mixedOf` gives the state of several values.",
        320, 80, ["checkbox", "CheckState", "mixedOf"], basicNoHover):
  var boldState = csMixed
  var italicState = mixedOf([false, false])
do:
  checkbox("&Bold", boldState, enabled = shotEnabled)
  checkbox("&Italic", italicState, enabled = shotEnabled)

example("radio", "radio",
        "One of several: each radio button sets the `int` to its value when clicked.",
        300, 90, ["radio"], basicNoHover):
  var size = 1
do:
  radio("&Small", size, 0, enabled = shotEnabled)
  radio("&Medium", size, 1, enabled = shotEnabled)
  aim()
  radio("&Large", size, 2, enabled = shotEnabled)

example("toggle", "toggle (a switch)",
        "An on/off switch in the manner of 3.1's slide switches. Click, tap or slide it; Space, Left and Right with the focus. `switchAt` is its behavior at a place of your own.",
        300, 60, ["toggle", "switchAt", "switchSize"], basicNoHover):
  var wifi = true
do:
  toggle("&Wi-Fi", wifi, enabled = shotEnabled)
  aim()
opts(looks = phoneLooks, both = true)

example("chips", "chips",
        "Words to turn on and off (filters), each with its x when `closable`: `ev.clicked` and `ev.closed` say which.",
        340, 60, ["chips"], @[ssNormal, ssTouch, ssDark, ssFocused, ssHover]):
  var tags = @["nim", "retro", "ui"]
  var tagOn = @[true, false, false]
do:
  let ev = chips(tags, tagOn, closable = true, enabled = shotEnabled)
  aimAt(0.5, 0.5)
  if ev.clicked >= 0: tagOn[ev.clicked] = not tagOn[ev.clicked]
opts(looks = phoneLooks, both = true)

example("taginput", "tagInput",
        "Tags as chips and a box to type the next one: Enter, a comma or Tab adds it, Backspace in the empty box takes the last one off.",
        340, 60, ["tagInput"], std3):
  var tagList = @["invoice", "paid"]
  var tagText = ""
do:
  tagInput(tagList, tagText)

example("rating", "rating",
        "Stars, one to five: click one, or use the arrows.",
        300, 60, ["rating"], basic):
  var stars = 3
do:
  rating(stars, enabled = shotEnabled)
  aim()

# ======================================================================================================
# Text input
# ======================================================================================================

part("Text input", """
Every text box has Cut, Copy, Paste, Undo and its menu (a right click, a
long press), selects with the mouse, the keyboard and fingers, and takes
Arabic and any text the system's input method gives. Its caret blinks for
`CaretBlinkFor` (10 seconds) after it last moved, then stays shown: a
window left with a text box focused runs no frames.
""")

example("edit", "edit",
        "A one-line text box bound to a `string`: true when the text changed. `password` hides it, `readOnly` lets it be selected and copied only. `focusEdit(id)` gives it the focus, its caret at the end, nothing selected (the focus Tab gives selects it all); letters typed while it is drawn `inert` wait for it. A double click chooses a word (held, the choice grows by words); on a touch screen what a finger chose has a handle at each end, dragged to move that end, and a finger held on a word chooses it with its menu.",
        320, 90, ["edit", "editAt", "focusEdit"], input4):
  var name = "Sultan"
  var secret = "hunter2"
do:
  form 0:
    field "&Name:": edit(name, enabled = shotEnabled)
    field "&Password:": edit(secret, password = true, enabled = shotEnabled)


example("autoexit", "edit with maxLen, autoExit",
        "A box for a few characters (`maxLen`), and with `autoExit` the focus goes on to the next box by itself once it is full -- with what was typed past its end: the parts of a fixed code, a card's groups of four. Sparingly, as the guide says.",
        320, 60, ["edit"], input4):
  var part1 = "4111"
  var part2 = "1111"
  var part3 = ""
do:
  row:
    edit(part1, w = dp(56), maxLen = 4, autoExit = true, enabled = shotEnabled)
    edit(part2, w = dp(56), maxLen = 4, autoExit = true, enabled = shotEnabled)
    edit(part3, w = dp(56), maxLen = 4, enabled = shotEnabled)

example("editarea", "editArea",
        "Text of several lines, `lines` high (-1: down to the bottom), with its scroll bars.",
        320, 110, ["editArea", "editLetterAt", "editLetterPlace", "editSelection", "selectInEdit"], input4):
  var notes = "Line one\nLine two\nLine three"
do:
  editArea(notes, lines = 4, enabled = shotEnabled)

example("spelling", "Spelling: spell = true, setSpellBoxes",
        "With `import retroui/spell`: a red line under a misspelled word; a right click on it (a long press) for the corrections, " &
        "Ignore All and Add to Dictionary. `setSpellBoxes()`: every box of several lines. Your own text: " &
        "`squiggle` in `spellRed()`. The checker is the system's, or the dictionaries in `dict/` " &
        "(`retrokit spell en ar`).",
        320, 130, ["squiggle", "spellRed", "setSpellBoxes"], std3):
  var subject = "Your order"
  var reply = "Dear Salim, we recieved your order and will sned it on Monday."
do:
  edit(subject, spell = true)
  editArea(reply, spell = true, lines = 4)

example("searchbox", "searchBox",
        "A box with a magnifier, its hint while empty, and an x that clears it. `entered()` (0.99.38) is true the frame Enter is pressed in the text box drawn just before -- a search box, an `edit`: the search made then, not at every letter; `typing()` says a text box has the keys, so the app's one-letter shortcuts wait.",
        320, 60, ["searchBox", "entered"], input4):
  var query = "invoices"
do:
  searchBox(query, "Search invoices", enabled = shotEnabled)

example("autocomplete", "autocomplete",
        "A text box whose choices that match drop under it as you type: Down and Up pick, Enter or a click takes one.",
        320, 170, ["autocomplete"], std3):
  var acCity = ""
do:
  autocomplete(acCity, ["Muscat", "Muttrah", "Sohar", "Salalah", "Nizwa", "Sur"], w = 200)
  aim()
opts(act = acType, typed = "Mu", reset = proc () = acCity = "")

example("maskededit", "maskedEdit",
        "Typing into a mask: `#` a digit, `A` a letter, `U` an upper-case letter, `X` a letter or digit, `*` anything. `maskRaw` gives what was typed without the mask.",
        320, 60, ["maskedEdit", "maskFormat", "maskFull", "maskRaw"], input4):
  var phone = "96891234"
do:
  row:
    label "&Phone:"
    maskedEdit(phone, "+### #### ####", enabled = shotEnabled)

example("comboedit", "comboEdit",
        "A text box with a list beside it: type anything, or drop the list (Alt+Down, F4, the arrow) and pick. It suggests what begins with what is typed.",
        320, 170, ["comboEdit"], popup4):
  var city = "Ber"
do:
  comboEdit(city, ["Berlin", "Bern", "Beirut", "Muscat", "Sohar"], w = dp(180), enabled = shotEnabled)
  aim()

example("hotkeyedit", "hotkeyEdit",
        "A box that takes the next key pressed, with Ctrl, Alt and Shift, as a shortcut (\"Ctrl+Shift+S\"). `hotkeyPressed` tells when that shortcut is pressed.",
        320, 60, ["hotkeyEdit", "hotkeyText", "parseHotkey", "hotkeyPressed"], input4):
  var hotkey = "Ctrl+Shift+S"
do:
  row:
    label "&Save as:"
    hotkeyEdit(hotkey, enabled = shotEnabled)

example("codeedit", "codeEdit",
        "A code editor: Nim, Python, C, JSON or shell colored as you type (the colors follow the scheme, dark ones too), line numbers, Tab and Shift+Tab indent the lines picked, Enter keeps the indent (and adds one after `:` or `=`), Ctrl+/ comments lines, its own undo, and what `find` names shown and found with F3. `readOnly` for code to read and copy (the Gallery's View, This Page's Code).",
        420, 190, ["codeEdit", "CodeLang", "codeColors", "CodeWord"], input4):
  var source = "import retroui\n\n# a counter\nvar count = 0\napp \"Counter\", 240, 90:\n  if button(\"&Add\"): inc count\n  label \"Count: \" & $count\n"
do:
  codeEdit(source, lines = 9, lang = clNim, find = "count", readOnly = not shotEnabled)
  aim()

example("terminal", "terminalView (retroui/terminal)",
        "A terminal (`import retroui/terminal`): the user's shell, or any program that runs in one (`top`, `vim`, `htop`, a build), through a pseudo-terminal on Linux, macOS, the BSDs and Android, and Windows 10's pseudo-console, drawn as xterm draws it -- the 16 colors, the 256 and every RGB, bold, italic, underlined, inverse; the cursor; the lines that scrolled off kept to scroll back to; the screen a full-screen program draws on and leaves; lines and boxes drawn whole from cell to cell. The mouse chooses text (a double click a word, three a line), Ctrl+Shift+C copies it (Cmd+C on a Mac), Ctrl+Shift+V or Shift+Insert pastes, a right click has the same in a menu -- and the app's own items (`menu`), and the terminal's (Clear Scrollback, Reset); `terminalEditItems`, `terminalViewItems` and `terminalItems` put them in the app's menu bar. Ctrl+Shift+= and Ctrl+Shift+- make its text bigger and smaller (`zoomText`), `findText` finds in all it kept, Shift+Page Up and Page Down scroll back a screen at a time. Arabic and Hebrew are shown as they are read -- a row in the order Unicode's bidirectional algorithm gives, its direction its first strong letter's, Arabic's letters joined (`bidi`; `shownText`) -- the mouse choosing and the cursor where the letters are; a screen reader reads the screen as text. `boldBright` shows bold text in the bright eight of the 16 colors, as a PC did, `boldText` every letter bold; `terminalKeysFirst` before an app's menu bar gives the program Alt and a letter and F10. A program that asks for the mouse gets its clicks and the wheel; one that asks for kitty's keyboard protocol gets its keys as kitty sends them (Esc and Ctrl+I told from Tab, keys let go, every key as an escape: `kbFlags`), and the pictures a program sends by kitty's graphics protocol are shown in their cells and scroll with the text (`showPicture`: one of the app's own). `term.spawn()` starts the user's shell (`running`, `exitCode`, `title`); without a program a terminal shows what the app `feed`s it -- a build's output in its colors -- and what is typed goes to `onInput`.",
        420, 180, ["newTerminal", "spawn", "terminalView", "feed", "showPicture", "terminal.send", "paste",
                   "terminal.update", "terminal.stop", "terminal.close", "resize", "screenText", "selectionText",
                   "selectNone", "findText", "zoomText", "terminal.reset", "terminalEditItems",
                   "terminalViewItems", "terminalItems", "kbFlags", "kittyKeyBytes", "pictureCount",
                   "imageCount", "waitOutput", "defaultShell", "terminalKeysFirst", "shownText"], std3):
  var term = newTerminal()
  term.feed("\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ ls\r\n" &
            "\e[1;34mdocs\e[0m  \e[1;34mexamples\e[0m  README.md  \e[1;32mretrokit\e[0m\r\n" &
            "\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ git log --oneline -1\r\n" &
            "\e[33mcd4ebc6\e[0m 0.72.0: the Glass look\r\n" &
            "\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ echo \u0645\u0631\u062D\u0628\u0627 Retro\r\n" &
            "\u0645\u0631\u062D\u0628\u0627 Retro\r\n" &
            "\e[1;32msultan@desk\e[0m:\e[1;34m~/retro\e[0m$ ")
do:
  terminalView(term, lines = 7)
  aim()

example("inputgroup", "inputGroup",
        "A text box with parts in it (0.99.44): `lead` before the text (\"https://\", a glyph), `trail` after it (\".com\", \"OMR\") and a button at its end (`action`). `ev.changed` when the text changed, `ev.acted` when the button was pressed or Enter typed in it.",
        360, 60, ["inputGroup", "InputGroupEvent"], input4):
  var siteName = "foxoman"
do:
  let ev = inputGroup(siteName, lead = "https://", trail = ".net", action = "Go", enabled = shotEnabled)
  aimAt(0.4, 0.5)
  if ev.acted: discard

example("composer", "composer",
        "The box a message is written in, as today's chat apps have it (0.99.45): one line 44 points high, growing a line at a time as the words wrap, to `maxLines` (then it scrolls); a + at its start (`attach`: `ev.attach`), the send button at its end, filled when there is something to send. Enter sends -- `ev.sent`, the words in `ev.text`, the box emptied --, Shift+Enter starts a line, a phone's keyboard says Send. `busy`: the send button stops (`ev.stop`). From `retroui/parts`.",
        380, 70, ["composer", "ComposerEvent"], input4):
  var composerDraft = "Rewrite the homepage hero"
do:
  let ev = composer(composerDraft, "Ask anything", enabled = shotEnabled)
  aimAt(0.4, 0.5)
  if ev.sent: discard
opts(looks = @[lookOf("Web", lookWeb), lookOf("Harmony", lookHarmony), lookOf("Glass, dark", lookGlass, true)])

example("workingdots", "workingDots",
        "Something at work -- an answer being written, a page loading --: three dots that brighten in turn and a word after them, in a line of their own (\"••• Working\"). They move only while drawn, and not at all when less movement is asked (0.99.45). From `retroui/parts`; `typingBubble` is the same in a message's bubble.",
        220, 40, ["workingDots"], std3):
  discard
do:
  workingDots("Working")

example("otpedit", "otpEdit",
        "A one-time code's boxes (0.99.44): a digit each, the next box taken as one is typed, Backspace goes back, a code pasted fills them all; the number keyboard on a phone. True when all are filled. `secret`: dots in place of the digits.",
        320, 70, ["otpEdit"], input4):
  var otpCode = "4831"
do:
  if otpEdit(otpCode, 6, enabled = shotEnabled): discard
  aimAt(0.5, 0.5)

example("phoneedit", "phoneEdit, phoneNumber",
        "A phone number with its country (0.99.44): the country's flag and code in a list, the number typed beside it with the phone keyboard. `phoneNumber(country, number)` the whole number, +968 and its digits; `phoneCountries` the list.",
        360, 60, ["phoneEdit", "phoneNumber", "phoneCountries"], input4):
  var phoneCountry = 0
  var phoneDigits = "9123 4567"
do:
  discard phoneEdit(phoneCountry, phoneDigits, enabled = shotEnabled)
  aimAt(0.7, 0.5)

example("multiselect", "multiSelect",
        "A choice of several shown as chips (0.99.44): each with an x to take it out; a click on the box opens the list of them all, a check box each. `chosen` the indexes chosen, in the order they were; true when it changed.",
        360, 60, ["multiSelect"], @[ssNormal, ssTouch, ssDark, ssFocused, ssDisabled, ssOpen]):
  var wantedExtras = @[0, 2]
do:
  discard multiSelect(["Breakfast", "Parking", "Pool", "Late check-out"], wantedExtras,
                      enabled = shotEnabled)
  aimAt(0.85, 0.5)

# ======================================================================================================
# Numbers, dates, colors
# ======================================================================================================

part("Numbers, dates, colors", """
Numbers are typed and shown as the user reads them ("1,234.50";
`formatNumber`, `parseNumber`; a sum typed, "1200/2", is its number: `evalNumber`). `Date` is a plain (year, month, day) with
`today()`, `addDays`, `addMonths`, `weekday` and `parseDate`.
""")

example("numbers", "spin, intEdit, numberEdit",
        "Numbers to type: `spin` with its arrows (the wheel and Up/Down too), `intEdit` whole numbers, `numberEdit` decimals with `lo`, `hi` and `decimals`. Each takes a little sum too (\"1200/2\", \"40+15\"): `evalNumber` works one out, for a field of your own.",
        340, 100, ["spin", "intEdit", "numberEdit", "evalNumber"], input4):
  var copies = 2
  var qty = 12
  var amount = 1234.5
do:
  form 0:
    field "&Copies:": spin(copies, 1, 99, enabled = shotEnabled)
    field "&Quantity:": intEdit(qty, enabled = shotEnabled)
    field "&Amount:": numberEdit(amount, enabled = shotEnabled)

example("dragnumber", "dragNumber, dragNumbers",
        "A number dragged across, as an editor's inspector has them: right more, left less, `speed` a pixel (Shift ten times as fast, Alt a tenth). A click without a drag, or Enter, types in it; the arrows step it. `label` a tab at its left -- X red, Y green, Z blue (`axisColor`). `dragNumbers` two to four side by side: a point, a size, a rotation (0.99.34).",
        420, 110, ["dragNumber", "dragNumbers", "axisColor"], input4):
  var shotPos: array[3, float32] = [12'f32, 4.5, 0]
  var shotOpacity = 80.0
do:
  dragNumbers(shotPos, w = 380, enabled = shotEnabled)
  dragNumber(shotOpacity, speed = 1, lo = 0, hi = 100, decimals = 0, w = 200, label = "Opacity",
             enabled = shotEnabled)


example("numberspin", "numberSpin, spin with wrap",
        "`numberSpin` a number with decimals -- a type size in points, a length in millimeters -- with arrows, and with `sizes` a list of the usual ones beside it, as a font's size box has; it shows no more decimals than it needs. `wrap` (on `spin` too): stepping past an end goes round to the other, as a clock's minutes.",
        340, 80, ["numberSpin", "spin"], input4):
  var typeSize = 12.0
  var minutes = 59
do:
  form 0:
    field "&Size:": numberSpin(typeSize, 1, 999, step = 1, decimals = 1, w = dp(110),
                               sizes = [8.0, 9, 10, 11, 12, 14, 18, 24, 36, 48, 72], enabled = shotEnabled)
    field "&Minutes:": spin(minutes, 0, 59, wrap = true, enabled = shotEnabled)

example("slider", "slider, progress",
        "A track bar for a value between two ends, and a 3.1 progress bar (0.0 to 1.0). The marks under it are Classic's; `ticks = 5` puts so many under it in every look (`sliderTicks` says how many a slider has).",
        340, 80, ["slider", "sliderTicks", "progress"], basicNoHover):
  var volume = 40
do:
  slider(volume, 0, 100, enabled = shotEnabled)
  aim()
  progress(0.62)
opts(looks = phoneLooks, both = true)

example("rangeslider", "rangeSlider",
        "A track bar with two thumbs: a range from `lo` to `hi`. Drag either, or the band between them to move both.",
        340, 60, ["rangeSlider"], focus4):
  var priceLo = 120
  var priceHi = 380
do:
  rangeSlider(priceLo, priceHi, 0, 500)

example("popupslider", "popupSlider",
        "A number box with a slider that drops from its arrow, as a tool's options bar has for Opacity: type the number, or press the arrow and drag.",
        280, 110, ["popupSlider"], popup4):
  var opacity = 80
do:
  row:
    label "Opacity:"
    popupSlider(opacity, 0, 100, w = 60)
    aimAt(0.92, 0.5)
opts(reset = proc () = opacity = 80)

example("knob", "knob",
        "A round knob (a volume, a balance): drag up or right to turn it up; the wheel and the arrows too. Its value shows under it.",
        200, 110, ["knob"], focus4):
  var knobVolume = 65
  var knobBass = 30
do:
  row:
    knob(knobVolume, 0, 100, size = 56, label = "Vol")
    knob(knobBass, 0, 100, size = 56, label = "Bass")

example("datepicker", "datePicker",
        "A date field with a calendar that drops down (Alt+Down or F4). Type the date, or pick it.",
        320, 230, ["datePicker"], @[ssNormal, ssTouch, ssDark, ssFocused, ssOpen, ssDisabled]):
  var day = date(2026, 10, 27)
do:
  datePicker(day, enabled = shotEnabled)
  aim()

example("calendar", "calendar",
        "A month to pick a day from: the arrows move the day, Page Up and Page Down the month. `calendarSize()` tells how big it is at the sizes now -- a finger's cells are wider --, for a pane to hold it whole.",
        300, 210, ["calendar", "calendarSize"], focus4):
  var calDay = date(2026, 10, 27)
do:
  calendar(calDay, enabled = shotEnabled)

example("calendarmonths", "calendar: months side by side, days that cannot be picked",
        "`months`: two or three side by side (`calendarSize(months)`). Days that cannot be picked -- before `minDate`, after `maxDate`, weekends with `noWeekends`, those `disabled(day)` says -- struck through, the arrows passing over them. Its title, clicked, shows the year's months, then a dozen years (0.99.35).",
        560, 210, ["calendar", "calendarSize"], focus4):
  var calDay2 = date(2026, 2, 17)
do:
  calendar(calDay2, enabled = shotEnabled, months = 2, minDate = date(2026, 2, 8),
           noWeekends = true, disabled = proc (d: Date): bool = d.month == 3 and d.day == 4)

example("daterange", "dateRange, presetRange",
        "From and to, with the ranges people ask for most (This month, Last year...) in a list.",
        460, 60, ["dateRange", "presetRange"], focus4):
  var fromDay = date(2026, 10, 1)
  var toDay = date(2026, 10, 31)
do:
  dateRange(fromDay, toDay)

example("timepicker", "timePicker",
        "Hours and minutes, each with its spin arrows.",
        300, 60, ["timePicker"], input4):
  var hh = 9
  var mm = 30
do:
  timePicker(hh, mm, enabled = shotEnabled)

example("colorpicker", "colorPicker",
        "The 48 basic colors of the 3.1 Color dialog, a preview and a box for \"#RRGGBB\".",
        320, 180, ["colorPicker", "hexOf", "parseHexColor"], @[ssNormal, ssDark, ssFocused, ssDisabled]):
  var pick = color(0, 128, 128)
do:
  colorPicker(pick, enabled = shotEnabled)

example("colorwell", "colorWell and the Color dialog",
        "A swatch of a color: a click opens the Color dialog -- the basic and custom colors, the spectrum, Hue, Sat, Lum, Red, Green, Blue and \"#RRGGBB\". OK sets the color. The pictures show the dialog after a click.",
        560, 400, ["colorWell", "openColorDialog", "checkedFill", "colorDialogResult", "storeCustomColors", "restoreCustomColors"], std3):
  var wellColor = color(30, 120, 200)
do:
  row:
    label "Color:"
    colorWell(wellColor, "label-color", w = 60)
    aim()
opts(act = acClick)

# ======================================================================================================
# Lists and data
# ======================================================================================================

part("Lists and data", """
Lists, grids and trees draw only the rows in view, so 100,000 rows cost
what 20 do. They scroll with the wheel, the scroll bars, the keys and a
finger, select with Ctrl and Shift, and find a row as its first letters are
typed.
""")

example("listbox", "listbox",
        "A list to pick one item from: `sel` is its index. `rows` is its height in items (-1: down to the bottom).",
        260, 130, ["listbox"], @[ssNormal, ssTouch, ssDark, ssFocused, ssHover, ssDisabled]):
  var fruits = @["Apple", "Banana", "Cherry", "Dates", "Figs", "Grapes"]
  var fruit = 1
do:
  listbox(fruits, fruit, rows = 5, enabled = shotEnabled)
  aim()

example("combo", "combo",
        "A drop-down list: one item shown, the list under it when it is opened (a click, Enter, Alt+Down, F4 -- `dropKey` is that key for a control of your own). Typing a letter picks the next item that begins with it.",
        260, 190, ["combo", "dropKey"], @[ssNormal, ssTouch, ssDark, ssFocused, ssOpen, ssDisabled]):
  var comboFruits = @["Apple", "Banana", "Cherry", "Dates", "Figs", "Grapes"]
  var fruitCombo = 2
do:
  combo(comboFruits, fruitCombo, w = dp(160), enabled = shotEnabled)
  aim()

example("checklist", "checkList",
        "A list whose items each have a check box.",
        260, 110, ["checkList"], input4):
  var checks = @[true, false, true, false]
do:
  checkList(["Cash", "Bank", "Cards", "Vouchers"], checks, rows = 4, enabled = shotEnabled)

example("fontcombo", "fontCombo, fontStyleCombo",
        "Drop-down lists of the font families (the built-in ones and the system's) and of a family's styles, each shown in its own letters. From `retroui/textwidgets`.",
        300, 260, ["fontCombo", "noteFontUsed", "fontListOrder", "fontStyleCombo", "fontSample"], popup4):
  var fontFamily = "FreeSerif"
  var fontStyle = "Bold"
do:
  row:
    fontCombo(fontFamily, w = 160)
    aim()
    fontStyleCombo(fontFamily, fontStyle, w = 100)

example("glyphpicker", "glyphPicker",
        "Every glyph of a font, each drawn in it, in a grid that scrolls (only the rows in view are drawn: a font of tens of thousands costs what one of a hundred does). A click picks one: what to type for it -- its character, or the characters the font makes it of (the Allah ligature from الله, \"ffi\", a stylistic set's form) with the OpenType feature to turn on. One nothing types is gray. The pointer on one tells its character (U+FDF2) or what makes it. From `retroui/textwidgets`; Retro Atelier's Glyphs panel (Show: Entire Font).",
        340, 200, ["glyphPicker", "fontGlyphs"], @[ssNormal, ssTouch, ssDark]):
  var glyphPicked: FontGlyph
do:
  if glyphPicker("Scheherazade New", "Regular", glyphPicked, h = 170):
    discard                     # (type glyphPicked.text, with its feature on: `withFeature`)

example("visiblecells", "visibleCells",
        "Cells of one size in rows that scroll -- posters, channels, icons, a list of your own --: as many a row as fit `cellW`, stretched to fill it, and only those in view made (a hundred thousand cost what a screenful does). Each is a control of the kit's: a tap, Enter or Space clicks it (`c.hit.clicked`); the arrows go from cell to cell, Home and End to the first and last, Page Up and Down a screen, the one reached scrolled into sight; mirrored right to left. Draw each at `c.r` (0.99.45).",
        320, 170, ["visibleCells", "VisibleCell"], @[ssNormal, ssTouch, ssDark]):
  var cellPicked = 5
do:
  scrollPanel(dp(150)):
    for c in visibleCells(240, cellH = dp(44), cellW = dp(64), key = "channels"):
      if c.hit.clicked: cellPicked = c.i
      let on = c.i == cellPicked
      roundRect(c.r, 10, (if on: ui.theme.select else: ui.theme.face), smoothCorners)
      text(c.r.x + dp(10), c.r.y + (c.r.h - FontH) div 2, $(c.i + 1),
           (if on: ui.theme.selectText else: ui.theme.text), on)

example("grid", "grid",
        "Rows and columns, the rows from a `seq` or from a proc (so a million cost what twenty do). Click a header to sort, drag its edge to size it; F2 or typing edits an `editable` cell.",
        300, 120, ["grid", "column", "sortRows", "gridEdit"], input4):
  var cols = @[column("Item", 130), numberColumn("Qty", 50), numberColumn("Price", 70)]
  var gridSel = 1
do:
  grid(cols, @[@["Paper", "10", "4.50"], @["Ink", "2", "21.00"], @["Pens", "40", "0.80"]],
       gridSel, height = 4, enabled = shotEnabled)

example("datagrid", "grid with cell kinds",
        "The columns of a business screen: numbers, check boxes, status colors, drop-down choices, buttons, bars, links, icons and cells you draw. `style` colors a cell, `rowHeaders` adds the record indicator, `footer` a totals row.",
        600, 150, ["numberColumn", "checkColumn", "colorColumn", "choiceColumn", "buttonColumn", "progressColumn", "linkColumn", "iconColumn", "customColumn", "cellStyle", "namedColor", "isChecked"], focus4):
  var orderCols = @[column("Order", 120), numberColumn("Amount", 70), colorColumn("DA", 30),
                    colorColumn("PD", 30), checkColumn("S", 28),
                    choiceColumn("Store", ["Engineering", "Kitchen", "Cafeteria"], 100),
                    buttonColumn("", 56)]
  var orders = @[@["Pool glass door", "70.000", "green", "green", "1", "Engineering", "Open"],
                 @["Stewarding", "51.800", "green", "blue", "0", "Kitchen", "Open"],
                 @["Bread for canteen", "54.155", "orange", "green", "0", "Cafeteria", "Open"]]
  var orderSel = 0
do:
  grid(orderCols, orders.len, proc (r, c: int): string = orders[r][c], orderSel,
       height = 3, rowHeaders = true,
       style = proc (r, c: int): CellStyle =
         (if c == 1 and r == 0: cellStyle(fg = color(200, 0, 0), bold = true) else: CellStyle()),
       footer = proc (c: int): string =
         (if c == 0: "Total" elif c == 1: "175.955" else: ""))

example("gridrange", "grid: frozen columns, cells chosen as a range",
        "`frozen`: the columns at the left that stay put when the grid scrolls sideways, the others under them. `cellRange`: cells chosen as in a spreadsheet -- Shift with the arrows or a click, a drag across them, Ctrl+A --, Ctrl+C copying them as tab-separated text; the result's `cells` and `copied` (0.99.35).",
        420, 150, ["grid"], focus4):
  var monthCols = @[column("Name", 90), numberColumn("Jan", 60), numberColumn("Feb", 60),
                    numberColumn("Mar", 60), numberColumn("Apr", 60), numberColumn("May", 60),
                    numberColumn("Jun", 60)]
  var monthRows = @[@["Sohar", "12", "14", "9", "22", "17", "30"],
                    @["Muscat", "40", "38", "41", "45", "52", "60"],
                    @["Nizwa", "8", "6", "11", "9", "12", "10"],
                    @["Sur", "5", "7", "6", "8", "9", "11"]]
  var monthSel = 1
do:
  grid(monthCols, monthRows, monthSel, height = 4, frozen = 1, cellRange = true)

example("tree", "tree, branch, leaf",
        "A tree view: `sel` is the path of the node picked (\"My computer/Documents\"). A `branch` shows its children while its `bool` is true, so they can be read only when it is opened.",
        260, 150, ["tree", "branch", "leaf", "treeClicked"], focus4):
  var treeSel = "My computer/Documents"
  var treeOpen = true
  var treeOpen2 = false
do:
  tree(treeSel, 7):
    branch("My computer", treeOpen):
      leaf("Documents")
      branch("Pictures", treeOpen2):
        leaf("Holidays")
      leaf("Music")

example("treegrid", "treeGrid",
        "A tree with columns: a chart of accounts, a bill of materials.",
        300, 130, ["treeGrid"], focus4):
  var accCols = @[column("Account", 170), numberColumn("Balance", 90)]
  var accRows = @[TreeRow(level: 0, cells: @["Assets", "15,000.00"], open: true),
                  TreeRow(level: 1, cells: @["Cash", "5,000.00"]),
                  TreeRow(level: 1, cells: @["Bank", "10,000.00"]),
                  TreeRow(level: 0, cells: @["Liabilities", "4,000.00"])]
  var accSel = 1
do:
  treeGrid(accCols, accRows, accSel, height = 4)

example("iconview", "iconView",
        "Items as large pictures with their names under them (the Large icons view), as tiles with a detail line, or as small icons. You draw each picture.",
        360, 150, ["iconView"], focus4):
  var iconSel = 0
  var iconMarked: seq[bool]
do:
  iconView(6, proc (i: int): string = ["Reports", "Budget", "Photos", "Music", "Notes", "Setup"][i],
           proc (i: int; r: Rect) =
             let g = [pxFolder, pxSheet, pxPictures, pxMusic, pxText, pxApp][i]
             image(r.x + (r.w - 32) div 2, r.y + (r.h - 32) div 2, glyphIcon(g, ui.theme.text, 32)),
           iconSel, iconMarked, height = 130)

example("lineview", "lineView",
        "Lines of text from a proc, any number of them: a log, a huge file. Only the lines in view are asked for.",
        340, 110, ["lineView"], @[ssNormal, ssDark, ssFocused]):
  var logSel = 3
do:
  lineView(100000, proc (i: int): string = "2026-10-27 10:" & $(i mod 60) & " request " & $i & " ok",
           logSel, height = 100, numbers = true)

example("duallist", "dualList",
        "Two lists to move items between (the buttons, a double click, Enter), and to order the chosen ones.",
        640, 200, ["dualList"], focus4):
  var avail = @["Cash", "Bank", "Sales"]
  var chosen = @["Rent", "Salaries"]
do:
  dualList(avail, chosen, rows = 5)

example("propertygrid", "propertyGrid",
        "Properties by category: text, numbers, yes/no, choices, colors and dates, with a help line for the one picked.",
        320, 250, ["propertyGrid", "textProp", "numberProp", "intProp", "boolProp", "choiceProp", "colorProp", "dateProp", "infoProp", "valueText"], focus4):
  var props = @[textProp("Name", "Main store", "General", "What the store is called"),
                boolProp("Active", true, "General"),
                choiceProp("Region", ["North", "South", "East"], 1, "General"),
                numberProp("Budget", 1500.5, 2, "Money"),
                colorProp("Label", color(0, 128, 0), "Look")]
  var propSel = 0
do:
  propertyGrid(props, propSel, height = dp(220))

example("formof", "formOf, gridOf: forms and grids from your types",
        "A form made from an object's fields -- a text box for a string, a check box for a bool, a number field, a list of an enum's values, a date, a color -- with captions from the fields' names, and pragmas for the rest: `caption`, `help` (a line under it), `required`, `limits`, `maxLen`, `multiline`, `decimals`, `readonly`, `noForm`. What is wrong is said under the field; `formValid` and `formErrors` say it to the app. `gridOf` shows a seq of them, a column a field, sorted by a header's click.",
        440, 330, ["formOf", "gridOf", "formValid", "formErrors", "columnsOf", "cellOf", "niceCaption"], std3):
  type
    ShiftKind = enum Morning, Evening, Night
    Staff = object
      fullName {.required, maxLen: 40.}: string
      age {.limits: (16, 70).}: int
      shift: ShiftKind
      remote {.caption: "Works from home".}: bool
      remarks {.multiline: 2, help: "Anything the manager should know".}: string
  var staff = Staff(fullName: "Maryam Al Balushi", age: 15, shift: Evening)
  var staffRows = @[Staff(fullName: "Salim", age: 41), Staff(fullName: "Aisha", age: 35, shift: Night, remote: true)]
  var staffSel = 0
do:
  formOf(staff, labelW = 90)
  gridOf(staffRows, staffSel, height = 3)

example("imageview", "imageView",
        "A picture to look at: fitted while `zoom` is 0, else that many screen pixels per picture pixel. The wheel zooms, a double click goes between fitted and actual size, a drag moves it.",
        340, 200, ["imageView"], focus4):
  var beach = loadPicture(getHomeDir() / "Pictures" / "Beach.png")
  var picZoom = 0.0
do:
  imageView(beach, picZoom, height = 180)

# ======================================================================================================
# Progress and status
# ======================================================================================================

part("Progress and status")

example("status", "progressRing, spinner, sparkline, usageBar",
        "A ring of progress, a busy spinner, a small line of numbers, and a bar of how full something is.",
        360, 100, ["progressRing", "spinner", "sparkline", "usageBar"], std3):
  row:
    progressRing(0.62)
    spinner()
    col:
      sparkline([3.0, 5, 4, 7, 6, 9, 8, 11], w = 140, h = 30)
      usageBar(62, 100, w = 140)

example("banner", "banner",
        "A message across the page, with its buttons (the index clicked, or 0 for its x).",
        420, 90, ["banner"], @[ssNormal, ssTouch, ssDark, ssHover]):
  discard banner("A new version is ready.", bkInfo, ["Update"])
  aimAt(0.8, 0.5)
  discard banner("Low on storage: 300 MB left.", bkWarning, closable = false)

example("toast", "toast",
        "What just happened, said for a moment: an icon, a title, the message. In Classic Windows 95's balloon, pale yellow with its tail; in the newer looks a card at the foot of the window, or a phone's banner. It goes away by itself. The pictures show it after the button was clicked.",
        420, 150, ["toast", "hideToast", "toastShown", "toastArea"], std3):
  if button("&Save"):
    toast("Saved \"Budget.csv\" to Documents.", glyph = pxCheck, title = "Ledger")
  aim()
opts(act = acClick)

example("snackbar", "showSnackbar, snackbar",
        "A bar at the bottom that says what was just done, with one action: the Undo of today's apps. `showSnackbar` asks for it; `snackbar()`, once a frame, draws it and is true when its action is clicked.",
        420, 120, ["showSnackbar", "snackbar", "hideSnackbar", "snackbarShown"], std3):
  if button("&Delete 3 messages"):
    showSnackbar("3 messages deleted")
  aim()
  if snackbar(): discard
opts(act = acClick)

example("ledpill", "led, pill",
        "A small light, lit or dark, with its label; and a word in a colored tag (\"Paid\", \"Overdue\").",
        300, 70, ["led", "pill"], std3):
  row:
    led(true, "Online")
    led(false, "Syncing", color(255, 160, 0))
    pill("Paid", color(0, 140, 0))
    pill("Overdue", color(200, 0, 0))

example("timeline", "timeline",
        "Events down a line: the time, a dot (the current one filled), a title and a line of detail.",
        320, 140, ["timeline"], std3):
  timeline([("09:00", "Order placed", "Al Noor Trading"), ("11:30", "Packed", ""),
            ("14:10", "Shipped", "by courier")], current = 1)

example("emptystate", "emptyState, busyState",
        "What a list shows when it has nothing (an icon, a line, what to do), and while it is loading.",
        360, 110, ["emptyState", "busyState"], std3):
  row([-1, -1]):
    emptyState(pxInbox, "No messages", 100)
    busyState("Loading...", 100)

example("statusbar", "statusbar",
        "The bar at the bottom of the window, of texts: the first takes the spare room. Content above it can fill down to it (`rows = -1`).",
        420, 60, ["statusbar"], std3):
  statusbar("Ready", "NUM", "12:30")

example("statusrow", "statusRow, statusSep",
        "A status bar with controls in it (a zoom field, a menu arrow, texts), its parts parted by `statusSep`.",
        420, 60, ["statusRow", "statusSep"], std3):
  var zoomPct = 100
do:
  statusRow:
    row:
      label "Page 3 of 12"
      statusSep()
      label "Zoom:"
      spin(zoomPct, 10, 400, w = dp(70))

example("statuspill", "statusDot, statusPill",
        "A state by its color (0.99.44): `statusDot` a dot and its word -- \"Online\", \"Offline\" --, breathing while `stWorking`; `statusPill` the state in a small pill, its color's pale one behind it, a line of it round it, a dot or a glyph in it. `StatusTone`: neutral, info, good, warning, bad, working.",
        420, 80, ["statusDot", "statusPill", "StatusTone"], std3):
  row:
    statusDot("Online", stGood)
    statusDot("Away", stWarn)
    statusDot("Offline", stNeutral)
  row:
    statusPill("Step 2/5", stInfo)
    statusPill("Released", stGood, nfCheck)
    statusPill("Failed", stBad, nfTimes)

example("steptrack", "stepTrack",
        "The steps of a task, each in its state (0.99.44) -- a release's install, build, test, scan, deploy --: waiting a ring, at work a ring going round, done a pale green one with a tick, failed a pale red one with a cross, skipped a dash; the line between two the color of the one before it. Under each its name and its note (its time) in mono. The step clicked (one done or failed), -1 none.",
        520, 110, ["stepTrack", "StepState"], std3):
  stepTrack(["Install", "Build", "Test", "Scan", "Deploy"],
            [ssDone, ssDone, ssFailed, ssSkipped, ssWaiting],
            ["15.0s", "42.3s", "8.1s", "", ""])

# ======================================================================================================
# Containers
# ======================================================================================================

part("Containers", """
Groups, cards, forms, tabs, scrolling and splitters are in
[Layout](#layout). Here are the ones that fold and the tabs of documents.
""")

example("expander", "expander",
        "A header that folds away what most people do not need.",
        300, 90, ["expander"], focus4):
  var more = true
do:
  expander("Advanced settings", more):
    label "Hidden until it is opened"

example("accordion", "accordionHeader",
        "Sections of which one is open at a time: true for the open one, so draw its content then.",
        300, 130, ["accordionHeader"], focus4):
  var openSection = 0
do:
  for i, t in ["General", "Advanced", "About"]:
    if accordionHeader(t, i, openSection):
      label("The " & t & " section")

example("tabstrip", "tabStrip (document tabs)",
        "The tabs of open documents, each with its icon and its x, and a + for a new one; tabs can be dragged to order them.",
        400, 60, ["tabStrip"], @[ssNormal, ssTouch, ssDark, ssFocused, ssHover]):
  var docTab = 0
  var docTabs = @["Report.txt", "Notes.md", "Budget.csv"]
do:
  discard tabStrip(docTabs, docTab, [pxText, pxMarkdown, pxSheet])
  aimAt(0.45, 0.5)

example("pageview", "pageView, pageHeader: pages over pages",
        "Pages one over another, as phones go through an app (Qt's StackView, Flutter's Navigator): `push` opens a page over the one shown, sliding in, and Back goes back -- `pageHeader`'s Back, Esc, Alt+Left, the phone's Back. Pages are names, so `case nav.page` reads as the app's map.",
        360, 150, ["pageView", "pageHeader", "initPages", "push", "pop", "goHome", "atHome", "PageStack"], std3):
  var pageNav = initPages("inbox")
  pageNav.push("message")
do:
  pageView(pageNav):
    case pageNav.page
    of "inbox":
      pageHeader(pageNav, "Inbox")
    of "message":
      pageHeader(pageNav, "Lunch on Thursday?")
      label "From: Aisha"
      paragraph "The new place by the harbour, at one?"
opts(settle = 400)

example("listdetail", "listDetail",
        "A list beside the details of what is picked in it -- side by side where the window has room, the list alone on a phone and the details over it (with Back) once one is picked. The second picture is a phone's, a person picked.",
        440, 150, ["listDetail"], std3):
  var people = ["Maryam", "Salim", "Aisha", "Khalid"]
  var personSel = 0
  var personOpen = false
do:
  listDetail(personOpen, 140):
    if listbox(people, personSel, rows = 6): personOpen = true
  do:
    label people[personSel], bold = true
    label "Engineer, Sohar"
    button("&Message")
opts(looks = @[look("A wide window", proc () = discard, proc () = discard, w = 640, h = 150),
               look("A phone, one picked", proc () = personOpen = true, proc () = personOpen = false,
                    w = 300, h = 160, touch = true)])

example("hovercard", "hoverCard",
        "A card about the control drawn just before -- a person, a link, an avatar -- (0.99.44): shown once the pointer has rested on it half a second, kept while the pointer is on it or on the card; on a touch screen while it is held. `beginHoverCard` and `endHoverCard` are its two halves.",
        320, 170, ["hoverCard", "beginHoverCard", "endHoverCard"], @[ssNormal, ssDark]):
  link("@foxoman")
  hoverCard(260, 90):
    label "Sultan Al Isaiee", bold = true
    label "Retro Nim UI's maker"
  aim()
opts(act = acRest)

example("aspectbox", "aspectBox",
        "A place as wide as the row that keeps its shape (0.99.44) -- 16 / 9, 4 / 3, 1 --: a picture's, a video's, a map's. `aspectBox(ratio)` gives the place to draw in; `aspectBox(ratio): ...` lays controls out in it.",
        300, 200, ["aspectBox"], std3):
  let box = aspectBox(16 / 9, w = dp(260))
  roundRect(box, float(dp(10)), mixColor(ui.theme.window, ui.theme.text, 0.1))
  text(box.x + dp(12), box.y + dp(10), "16 : 9", ui.theme.gray)

example("carousel", "carousel",
        "Slides swiped across (0.99.44) -- a finger's swipe, the arrows at its sides, the dots under it, Left and Right with the focus --; its block draws the one shown, `c.slide`. `beginCarousel` and `endCarousel` are its two halves; `CarouselState` keeps where it is.",
        360, 220, ["carousel", "beginCarousel", "endCarousel", "CarouselState"], std3):
  var roomSlides: CarouselState
  let roomPics = @[samplePicture(320, 160, 0), samplePicture(320, 160, 1), samplePicture(320, 160, 2)]
do:
  carousel(roomSlides, roomPics.len, dp(160)):
    drawBitmapCover(place(0, dp(160), fill = true), roomPics[roomSlides.slide])

example("maskedpicture", "maskedPicture",
        "A picture cut to a shape (0.99.44): a circle, a squircle, a rounded square, a hexagon, a triangle, a star, a heart, a diamond (`MaskShape`), placed in the layout. A circle's and a rounded one's are drawn as they are; the others' a copy cut once and kept.",
        420, 80, ["maskedPicture", "MaskShape"], std3):
  let maskPic = samplePicture(64, 64, 3)
do:
  row:
    for shape in [mkCircle, mkSquircle, mkHexagon, mkStar, mkHeart, mkDiamond]:
      maskedPicture(maskPic, dp(52), dp(52), shape)

# ======================================================================================================
# Menus and bars
# ======================================================================================================

part("Menus and bars")

example("menu", "menubar, menu, menuItem, submenu",
        "The window's menu bar: `menuItem` is true when chosen, with its shortcut, a check mark or disabled. Alt, F10 and the letters work as in 3.1. Menus that do not fit in the window's width go onto a second row (a phone held upright).",
        320, 180, ["menubar", "menu", "menuItem", "submenu", "menuSeparator"], popup4):
  menubar:
    menu "&File":
      discard menuItem("&New", "Ctrl+N")
      discard menuItem("&Open...", "Ctrl+O")
      menuSeparator()
      discard menuItem("&Save", "Ctrl+S", enabled = false)
      discard menuItem("&Word wrap", checked = true)
    menu "&Edit":
      discard menuItem("&Undo", "Ctrl+Z")
  target = rect(8, 2, 30, 14)
  aimed = true

example("undo", "UndoStack, undoMenuItems, undoKeys",
        "Undo and redo for the app's own changes, as FOX's undo list and Qt's undo stack keep them: `record` keeps a value before and after a change (`did` takes procs that undo and redo it, for a big document), the Edit menu says what Undo will take back (\"Undo Typing\"), keystrokes in a row are one step (`merge`), and `changed` says whether there is work not saved. The last picture shows the Edit menu open.",
        320, 120, ["UndoStack", "record", "did", "undo", "redo", "undoMenuItems", "undoKeys", "canUndo", "undoLabel", "markClean", "changed", "revision"], popup4):
  var docTitle = "Quarterly report"
  var history: UndoStack
  block:
    let before = docTitle
    docTitle = "Quarterly report 2026"
    history.record("Typing", docTitle, before)
do:
  menubar:
    menu "&Edit":
      undoMenuItems(history)
  undoKeys(history)
  target = rect(8, 2, 30, 14)
  aimed = true


example("menuhints", "menuItem's hint and default, menuHint, the keys' sheet",
        "A menu item's `hint` -- what it does, or, grayed, why it can't now -- shows across the `statusbar` while it is lit (`menuHint`). `isDefault` draws the item a double click does bolder. With the glass effect the usual commands (Cut, Copy, Paste, Undo...) show their icons by themselves. Hold Ctrl (Command on a Mac) alone for a moment: a sheet of every key shortcut of the menus comes up, menu by menu (`shortcutSheet`).",
        380, 120, ["menuItem", "menuHint", "shortcutSheet", "shortcutSheetShown"], popup4):
  menubar:
    menu "&Edit":
      if menuItem("&Copy", "Ctrl+C", hint = "Copies the selection to the Clipboard"): discard
      if menuItem("&Paste", "Ctrl+V", enabled = false, hint = "Nothing to paste: copy something first"): discard
      menuSeparator()
      if menuItem("&Open", isDefault = true, hint = "Opens the file"): discard
  label "A document"
  statusbar("Ready")
  target = rect(8, 2, 30, 14)
  aimed = true
  hoverAfter = rect(dp(12), dp(34), dp(40), dp(2))   # (the picture open: Copy lit, its hint below)

example("contextmenu", "contextMenu",
        "A menu for the control drawn last, opened by a right click, a long press or the menu key. The pictures show it open.",
        320, 150, ["contextMenu"], std3):
  label "Right click here, or hold a finger on it"
  contextMenu:
    discard menuItem("&Copy", "Ctrl+C")
    discard menuItem("&Paste", "Ctrl+V")
    menuSeparator()
    discard menuItem("P&roperties")
opts(act = acRightClick)

example("popupmenu", "popupMenu, openPopupMenu",
        "A menu dropped where you say: under a button, at the mouse. `openPopupMenu(key, x, y)` opens it, `popupMenu(key)` draws its items. `openPopupMenuBeside(key, r)` (0.99.46) opens it over `r` -- some chosen words, a row --, or under it where there is no room above: what it is about stays in sight.",
        300, 140, ["popupMenu", "openPopupMenu", "openPopupMenuBeside", "popupMenuOpen"], std3):
  var sortBy = 0
do:
  if button("&Sort by"):
    openPopupMenu("sort", ui.lastRect.x, ui.lastRect.y + ui.lastRect.h)
  aim()
  popupMenu("sort"):
    if menuItem("&Name", checked = sortBy == 0): sortBy = 0
    if menuItem("&Date", checked = sortBy == 1): sortBy = 1
    if menuItem("&Size", checked = sortBy == 2): sortBy = 2
opts(act = acClick)

example("breadcrumb", "breadcrumb",
        "Where the user is, each part a link back: the index clicked, else -1.",
        380, 60, ["breadcrumb"], @[ssNormal, ssTouch, ssDark, ssHover]):
  breadcrumb(["C:", "Users", "Foxoman", "Documents"])
  aimAt(0.4, 0.5)

example("pager", "pager, stepper",
        "Pages to go through (|< < 3 of 12 > >|), and the steps of a task (Cart, Address, Payment) with the one reached.",
        380, 100, ["pager", "stepper"], focus4):
  var page = 3
  var stepAt = 1
do:
  pager(page, 12)
  discard stepper(["Cart", "Address", "Payment"], stepAt)

example("recordnav", "recordNav",
        "The record navigator of a form: first, previous, \"3 of 20\", next, last, New, Delete and Save (`raNew`, `raSave`...).",
        640, 60, ["recordNav"], focus4):
  var recPos = 2
do:
  discard recordNav(recPos, 20, dirty = true)

example("findbar", "findBar, findIn, replaceAllIn",
        "A bar to find and replace text in: Enter or F3 the next match, Shift+F3 the one before, Esc closes it. The app does the finding with `findIn` and `replaceAllIn`.",
        760, 80, ["findBar", "findIn", "replaceAllIn"], std3):
  var findState = FindState(open: true, what: "cat", replacing: true)
do:
  discard findBar(findState)
opts(reset = proc () = findState.open = true)

example("navmenu", "navMenu, navPanel",
        "A site's menu across its top (0.99.44): its places, each with a chevron; the pointer on one opens its panel under it (a click on a touch screen; Enter or Space with the focus), kept while the pointer is on the place or the panel; Esc or a click elsewhere closes it. `navMenu` gives the place whose panel is open, -1 none; `navPanel` draws it (`beginNavPanel`, `endNavPanel` its two halves).",
        440, 190, ["navMenu", "navPanel", "beginNavPanel", "endNavPanel"], @[ssNormal, ssDark]):
  case navMenu(["Getting started", "Components", "Docs"])
  of 0:
    navPanel(380, 110):
      label "Introduction", bold = true
      label "Install the kit and make a first app."
  of 1:
    navPanel(380, 110):
      label "Buttons, fields, lists and charts."
  else: discard
  aimAt(0.15, 0.5)
opts(act = acRest)

# ======================================================================================================
# Dialogs
# ======================================================================================================

part("Dialogs", """
Dialogs are modal, have the 3.1 frame, drag by their titles and scroll
when they are taller than the screen; on a phone they take the screen.
Each is drawn while its `open` is true, and sets it false when it closes,
so `if button("Save as..."): saveOpen = true` is all it takes to show one.
""")

example("msgbox", "msgBox",
        "A message with its icon and buttons: the button clicked (from 1) in the frame it closes, else 0.",
        400, 170, ["msgBox", "msgIcon"], std3):
  var msgOpen = true
do:
  discard msgBox(msgOpen, "Retro Files", "Delete \"Budget.csv\" for good?\nThis cannot be undone.",
                 ["&Delete", "Cancel"], miWarning)
opts(reset = proc () = msgOpen = true)


example("dontask", "msgBox with Don't show this again",
        "A message box with a check box under its words bound to a `bool` the app keeps with its settings: while it is true the box isn't shown -- opened, it answers its first button at once. For a tip or a warning the user knows by heart; never for one about losing work.",
        400, 170, ["msgBox"], std3):
  var tipOpen = true
  var tipNoMore = false
do:
  discard msgBox(tipOpen, "Retro Paint", "Hold Shift while you draw for straight lines.", ["OK"], miInfo, tipNoMore)
opts(reset = proc () = tipOpen = true)

example("savechanges", "saveChangesBox, closeGuard",
        "The question before work is lost: Yes, No and Cancel in Classic; Save, Don't Save and Cancel with what is at stake under it in the newer looks. `closeGuard(dirty, name, save)` once a frame does it all: the window closed with changes asks first, Save calls `save` (closing when it saved), Don't Save closes, Cancel stays.",
        420, 170, ["saveChangesBox", "SaveChoice", "closeGuard"], std3):
  var saveAskOpen = true
do:
  discard saveChangesBox(saveAskOpen, "Report.txt")
opts(reset = proc () = saveAskOpen = true)

example("propertysheet", "propertySheet",
        "The properties of something in pages of tabs, OK, Cancel and Apply under them, as the guide has it: title it \"Name Properties\"; draw the page of `page` with controls bound to copies of the values and set `changed` when one changes. `saOk` and `saApply`: put the copies in the real thing; `saCancel`: make them again from it. Apply is grayed until something changed; switching pages takes nothing; closed with changes not applied, it asks whether to apply them.",
        420, 230, ["propertySheet", "beginPropertySheet", "endPropertySheet", "SheetAction"], std3):
  var sheetOpen = true
  var sheetPage = 0
  var sheetChanged = false
  var reportTitle = "Annual Report"
  var reportReadOnly = false
do:
  discard propertySheet(sheetOpen, "Report Properties", sheetPage, ["General", "Summary"], 380, sheetChanged):
    case sheetPage
    of 0:
      form 0:
        field "&Title:":
          if edit(reportTitle): sheetChanged = true
        field "":
          if checkbox("&Read-only", reportReadOnly): sheetChanged = true
    else: label "Pages: 12"
opts(reset = proc () = sheetOpen = true)

example("inputbox", "inputBox",
        "A question with a text box: true once, when OK is clicked.",
        400, 160, ["inputBox"], std3):
  var inputOpen = true
  var inputText = "Untitled"
do:
  discard inputBox(inputOpen, "Save as", "&File name:", inputText)
opts(reset = proc () = inputOpen = true)

example("dialog", "dialog",
        "A dialog of your own: any controls in its body. Esc closes it. Something a control in it opens over it -- a page of choices, a dialog of its own -- is drawn as the dialog ends with `afterDialog(proc () = ...)`, so it lies over the dialog and not under the rest of its content (a settings row's page of choices does it by itself). Before it (0.99.46): `noCloseButton()` -- it waits for one of its buttons, Esc nothing --, `dialogAsAlert()` -- a small box even where dialogs are whole pages. In the Lumen look its last row of buttons stands on a strip at its foot.",
        400, 180, ["dialog", "afterDialog", "noCloseButton", "dialogAsAlert"], std3):
  var dlgOpen = true
  var dlgCopies = 2
  var collate = true
do:
  dialog(dlgOpen, "Page setup", 300):
    form 0:
      field "&Copies:": spin(dlgCopies, 1, 99)
      field "": checkbox("&Collate", collate)
    row:
      spring()
      if button("OK", isDefault = true): dlgOpen = false
      if button("Cancel"): dlgOpen = false
opts(reset = proc () = dlgOpen = true)

example("progressbox", "progressBox",
        "A modal box with a progress bar while work goes on: true once when the user cancels.",
        420, 170, ["progressBox"], std3):
  var copying = true
do:
  if progressBox(copying, "Copying", "Copying 12 files to Backup...", 0.45,
                 detail = "Budget 2026.csv"):
    discard
opts(reset = proc () = copying = true)

example("wizard", "wizard, stepDone",
        "A dialog of steps with Back, Next and Finish. `stepDone(false)` keeps Next disabled until the step is filled in.",
        700, 260, ["wizard", "stepDone"], std3):
  var wizOpen = true
  var wizStep = 1
  var street = "Al Khuwair Street"
do:
  discard wizard(wizOpen, "New company", wizStep, ["Name", "Address", "Bank", "Done"], 480):
    label "&Street:"
    edit street
opts(reset = proc () = wizOpen = true)

example("aboutbox", "aboutBox",
        "The About dialog: a banner in the blue of a 1994 Setup screen with the icon, name and version; pages About, What's New and Credits; Copy Info for a report of a fault. With touch sizes in Glass and Gloss it is a phone's page (on Android and iOS the whole screen, Close on its bar): the icon large over the name and the version, then groups -- the version, who made it, the website and the e-mail to tap, what it is, What's New, Credits, This Device -- and Copy Info.",
        500, 400, ["aboutBox", "AboutShown", "aboutPhone"], @[ssNormal, ssDark]):
  var aboutOpen = true
do:
  aboutBox(aboutOpen, "Ledger", "2.0", ["(c) 2026 Foxoman. Small business accounts."],
           glyph = pxSheet, tagline = "Small business accounts",
           whatsNew = ["Invoices in PDF", "Bank files read"], credits = [RetroFontCredit])
opts(reset = proc () = aboutOpen = true, looks = phoneLooks.sized(420, 760, glossOnly = false), both = true)

example("splashbox", "splashBox",
        "The box a program shows while it starts, as the About box looks, with a progress bar of blocks.",
        560, 380, ["splashBox"], @[ssNormal, ssDark]):
  splashBox("Ledger", "2.0", "Small business accounts", glyph = pxSheet, progress = 0.4,
            note = "Reading the accounts...")

example("problembox", "problemBox, reportProblem",
        "Report a Problem: the fault log (or your text) for the user to add what they were doing, then Copy or Send by Email. `problemBox` every frame also opens it by itself after a run that ended in a fault.",
        520, 360, ["problemBox", "reportProblem"], std3):
  if button("&Report a Problem..."):
    reportProblem("The total was wrong after the bank file was read.")
  aim()
  problemBox("Ledger", "2.0")
opts(act = acClick)

example("stoppedscreen", "stoppedScreen, stoppedFrame, stoppedPending, startFresh, showStoppedScreen",
        "What a run that ended in a crash wrote down -- an error nothing caught, a fault of the native code, Java's on Android -- shown when the app starts again, before any of its own code runs (`app` does it; an app with its own frame loop calls `stoppedFrame` first in each frame, and asks `stoppedPending` before bringing back what was open): Copy, Send by Email, Start. `startFresh` is true when the user chose to start without what was open the last time.",
        520, 360, ["stoppedScreen", "stoppedFrame", "stoppedPending", "startFresh", "showStoppedScreen"], std3):
  const report = "--- the app stopped\nSIGSEGV: memory that is not the program's (signal 11) at address 0x0\n" &
                 "  #00 0x7a1c2e4b10 libmain.so+0x14fb10\n  #01 0x7a1c2e3f2c libmain.so+0x14ef2c\n"
  showStoppedScreen(report)
do:
  discard stoppedScreen()
opts(reset = proc () = showStoppedScreen(report))

example("filedialog", "fileDialog (3.1)",
        "The Windows 3.1 Open and Save As dialog: the file name with its list, the folders, the drives and the file types. True once, with `path` set.",
        520, 380, ["fileDialog"], std3):
  var openOld = true
  var oldPath = getHomeDir() / "Documents"
do:
  if fileDialog(openOld, oldPath, fmOpen, ["Text files (*.txt)", "All Files (*.*)"]):
    discard
opts(settle = 300, reset = proc () = openOld = true)

# ======================================================================================================
# App parts
# ======================================================================================================

part("App parts", """
What an app is made of around its content: tool bars, the status bar,
windows in the window, docked panels, the shortcuts the user picks, the
settings page and the parts of a phone app.
""")

example("toolbar", "toolbar, toolButton, toolSeparator, toolSpace",
        "A tool bar of small buttons; those that do not fit go into a \"more\" menu. `down` shows a button held in. `checked` (0.99.38) shows a set state -- its `checkedGlyph` (a filled star for an outlined one) in the accent's colour, or `tint`'s, on a clear face of its own in every look (0.99.47); a screen reader hears it pressed. `toolSeparator()` is a gap between groups, `toolSeparator(line = true)` an etched line in it; `toolSpace(20)` is room of your own, and `toolSpace()` all the room the bar has left -- what follows it is at the bar's right end. Its buttons are one stop of Tab, as in Windows: the arrows go along them, Home and End to the ends, Space or Enter presses the one lit (any run of tool buttons is so: a palette's tools); a window starts at its first box, not at its tool bar. F6 goes to it from the other parts of the window.",
        360, 70, ["toolbar", "toolButton", "toolSeparator", "toolSpace"],
        @[ssNormal, ssTouch, ssDark, ssHover, ssPressed]):
  toolbar:
    toolButton(pxNew, "New")
    aim()
    toolButton(pxOpen, "Open")
    toolButton(pxSave, "Save", enabled = shotEnabled)
    toolSeparator(line = true)
    toolButton(pxCut, "Cut")
    toolButton(pxCopy, "Copy")
    toolButton(pxPaste, "Paste", down = true)
    toolSpace()
    toolButton(pxHelp, "Help")

example("window", "window",
        "A window of the system's own beside the app's: a tool palette, a second view for another monitor, a preview. It is laid out and drawn as the app's window is, with its own menus and dialogs, at the place in the frame the app draws it; its close button sets the `bool` to false, and it closes when it is no longer drawn. X11, Wayland, Windows and macOS open real windows; on phones, in the browser and on a screen without a desktop it is a dialog over the app.",
        380, 120, ["window", "inWindow", "captionBar"], std3):
  var toolsOpen = true
  var bold = false
do:
  if button("&Tools..."): toolsOpen = true
  window(toolsOpen, "Tools", 240, 160):
    checkbox("&Bold", bold)
opts(noPicture = "The window is the system's: it has the app's look inside a frame of the system's.")

example("windowbox", "windowBox, inert, showMenu, hideMenu",
        "A window drawn inside this one at a rectangle -- its menu bar, tool bar and status bar along the rectangle's edges, its dialogs and menus kept in it -- the way a designer or a guide shows a window. `inert` draws it without input (its dialogs do not take the window's); `showMenu` opens one of its menus as if it was clicked, `hideMenu` closes it again.",
        380, 210, ["windowBox", "inert", "showMenu", "hideMenu"], @[ssNormal, ssDark]):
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

example("barbutton", "barButton, setToolbarLook",
        "Tool bar buttons with a picture and a label, shown as the bar's look says: icons only, or the text below or beside them (Explorer's \"Text Labels\"). An app can offer it as a setting.",
        380, 80, ["barButton", "setToolbarLook"], std3):
  setToolbarLook(blTextBelow)
  toolbar:
    if barButton(pxBack, "Back"): discard
    if barButton(pxForward, "Forward"): discard
    toolSeparator()
    if barButton(pxCopy, "Copy", tip = "Copy (Ctrl+C)"): discard
    if barButton(pxDelete, "Delete"): discard

example("customizetoolbar", "customizeToolbar",
        "The Customize Toolbar dialog of Windows 95: the buttons the bar can have, the ones it has, their order, and how labels show. The app keeps the bar as a list of keys (`toolKeys`, `toolKeysText`).",
        620, 420, ["customizeToolbar", "toolKeys", "toolKeysText"], std3):
  var customizing = true
  var barKeys = @["new", "open", "-", "print"]
  var barLook = blTextBelow
  let toolChoices = [ToolChoice(key: "new", label: "New", glyph: pxNew),
                     ToolChoice(key: "open", label: "Open", glyph: pxOpen),
                     ToolChoice(key: "save", label: "Save", glyph: pxSave),
                     ToolChoice(key: "print", label: "Print", glyph: pxPrint),
                     ToolChoice(key: "mail", label: "Mail", glyph: pxMail)]
do:
  if customizeToolbar(customizing, barKeys, toolChoices, ["new", "open", "-", "print"], barLook):
    discard
opts(reset = proc () = customizing = true)

example("mdi", "mdiArea, mdiWindow, mdiWindowMenu",
        "Windows in the window, as in Program Manager: the 3.1 frame, moved by their title bars, sized by their edges, minimized to icons, maximized, Ctrl+F6 to the next. Keep each `MdiWindow` in a global. `mdiWindowMenu` fills a Window menu: Cascade, Tile and the windows.",
        380, 240, ["mdiArea", "mdiWindow", "mdiWindowMenu", "mdiCascade", "mdiTile", "mdiActivate"], std3):
  var mdi1 = MdiWindow(title: "Accounts", r: rect(8, 8, 200, 110), open: true)
  var mdi2 = MdiWindow(title: "Invoices", r: rect(120, 50, 200, 110), open: true)
  var mdi3 = MdiWindow(title: "Notes", open: true, minimized: true)
do:
  mdiArea(-1):
    mdiWindow(mdi1):
      label "Cash   5,000"
      label "Bank  10,000"
    mdiWindow(mdi2):
      label "Invoice 42"
    mdiWindow(mdi3):
      label "Notes"

example("dock", "dockPanels: docked panels",
        "Panels as today's Photoshop docks them, drawn as 1994 drew its palettes: columns of tabbed groups down the right of an `mdiArea`, a column folded to icons, panels dragged between groups or out into floating palettes. The `Dock` keeps where they are (`toJson`, `loadDock`).",
        620, 300, ["dockPanels", "newDock", "addColumn", "addGroup", "dockPanel", "panelHeader"], std3):
  var docDock = block:
    var dk = newDock()
    discard dk.addColumn()
    discard dk.addGroup(0, [dockPanel("props", "Properties", nfSliders),
                            dockPanel("info", "Info", nfInfo)], share = 45)
    discard dk.addGroup(0, [dockPanel("layers", "Layers", nfImageMultiple)], share = 55)
    discard dk.addColumn(iconic = true)
    discard dk.addGroup(1, [dockPanel("history", "History", nfHistory),
                            dockPanel("swatches", "Swatches", nfPalette)])
    dk
  var docWin = MdiWindow(title: "Untitled-1", r: rect(10, 10, 220, 150), open: true)
  var dockOpacity = 80
  var layerOn = [true, true, false]
do:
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
      else: label("The " & key & " panel"))

example("palettetabs", "paletteTabs",
        "The tabs of a palette that holds several (Layers, Channels, Paths): the one shown joined to the palette, the others behind it, and the arrow of the palette's menu.",
        320, 70, ["paletteTabs"], std3):
  var palTab = 0
do:
  discard paletteTabs(["Layers", "Channels", "Paths"], palTab)

example("keymap", "keymapEditor, keymapPressed",
        "Shortcuts the user picks: a `Keymap` holds the app's defaults and the user's changes; `keymapEditor` lets them change them; `keymapPressed` says which command's keys were pressed.",
        380, 230, ["keymapEditor", "keymapPressed", "Keymap", "keyFor", "setKey", "storeKeymap", "restoreKeymap"], focus4):
  var keys = Keymap(defaults: @[("Ctrl+N", "New"), ("Ctrl+O", "Open"), ("Ctrl+S", "Save"),
                                ("Ctrl+P", "Print")])
do:
  keymapEditor(keys, ["New", "Open", "Save", "Save As", "Print"], height = 120)
  case keymapPressed(keys)
  of "Save": discard
  else: discard

example("settings", "settingToggle, settingChoice, settingSlider, settingCombo, settingButtons, settingLink",
        "The rows of a settings page, as a phone's or the 3.1 Control Panel's: a title, a line under it and its control at the right. `settingButtons(..., chosen = i)` (0.99.38) shows which of its buttons is the setting now, in the accent's colours.",
        420, 260, ["settingToggle", "settingChoice", "settingSlider", "settingButtons", "settingCombo", "settingLink"], focus4):
  var setOn = true
  var setChoice = 1
  var setLevel = 60
  var setCombo = 0
do:
  settingToggle("Notifications", setOn, "For new messages")
  discard settingChoice("Sync", ["Hourly", "Daily", "Never"], setChoice)
  discard settingSlider("Brightness", setLevel, 0, 100, suffix = "%")
  discard settingCombo("Color scheme", ["Classic", "Ocean", "Desert"], setCombo)
  discard settingButtons("Cache", ["Clear"], "12 MB")

example("settingsgroup", "Settings rows in a tableGroup",
        "The same rows in a `tableGroup`, as a phone's settings are: a switch's row, a choice's row with the chosen one at its end and a chevron -- a tap shows the choices on a page of their own (a dialog where dialogs are windows), a check by the chosen one --, a row that leads somewhere; the details gray under the titles. `appearanceSettings` puts its rows in groups by itself with touch sizes in Glass and Gloss, the sizes with - and +.",
        360, 230, ["settingToggle", "settingCombo", "settingLink"], std3):
  var mailOn = true
  var checkEvery = 1
do:
  tableGroup("New Mail", "Kept as they are changed."):
    settingToggle("Notifications", mailOn, "For new messages")
    discard settingCombo("Check every", ["1 minute", "5 minutes", "15 minutes"], checkEvery)
    discard settingLink("Signature", "Sent from my phone")
opts(looks = phoneLooks)

example("animated", "animated",
        "A number that glides to where it is asked to be: when `target` changes, the value goes from where it was to it in `ms` (fast, then slowing), a frame at a time -- a panel sliding in, a bar growing, a glow fading; `start` makes it glide from there the first time (a total counting up as its page opens). At once when the user asked for less movement. Each call is its own value, by where it is in the code (`key` for one in a loop). `easedSince(start, ms, delay)` is a timeline of a page's own: things that follow one another, each with its delay.",
        320, 60, ["animated", "animatedAt", "easeOut", "easedSince"], std3):
  var barOn = true
do:
  if button(if barOn: "&Narrow" else: "&Widen"): barOn = not barOn
  let r = place(0, 14)
  fill(rect(r.x, r.y, int(r.w.float * animated(if barOn: 0.8 else: 0.2, 300)), r.h), ui.theme.select)

example("motion", "sprung, presence, glided, dragSnap, staggered, fixedSteps",
        "Movement as a thing moves (`retroui/motion`). `sprung` reaches its target as a spring does: sent somewhere else half way, it turns with the speed it has (`springSmooth`, `springSnappy`, `springBouncy`). `presence` is a box that comes in and goes out -- still drawn while it goes. `glided` draws a box the layout moved gliding there from where it was (a scroll moves it at once). `dragSnap` follows the pointer and, let go, springs with its throw to the nearest point. `staggered` brings a list's rows in one after another; `fixedSteps` counts a simulation's steps whatever the frame rate. Each keeps its state by where it is in the code (`key` in a loop); frames come only while something moves, and with less movement asked each is at its end at once. The gallery's Forms & Code > Motion page has them all.",
        360, 150, ["sprung", "sprungAt", "presence", "presenceAt", "glided", "glidedAt", "dragSnap", "dragSnapAt",
                   "staggered", "fixedSteps", "mix", "reducedMotion", "layoutOrigin"], std3):
  var noteOn = true
  var apps = @["Mail", "Files", "Atelier"]
do:
  let x = sprung(if noteOn: 200.0 else: 0.0, springBouncy)
  let lane = place(0, 24)
  fill(rect(lane.x + int(x), lane.y, 40, 24), ui.theme.select)
  let p = presence(noteOn)
  if p.present: label("Saved", color = ui.theme.text)
  for name in apps:
    let r = glided(place(0, 20), key = name)
    fill(r, ui.theme.face2)
    text(r.x + 4, r.y + 3, name, ui.theme.text)


example("easedto", "easedTo, movingAt",
        "A value that goes to its target in `ms` along a `Curve` (`cvCubic`, `cvBack`, `cvBounce`...), from where it is when the target changes: frames are asked for only while it moves, and with less movement asked (`reducedMotion`) it is there at once. `easedToAt` takes an id of your own -- the same id from anywhere is the same value; `movingAt(id)` says whether a value (`easedToAt`, `sprungAt` or `animatedAt`) is still on its way: draw again what moves with it, keep what does not.",
        320, 60, ["easedTo", "easedToAt", "movingAt", "animatingAt"], std3):
  var easedOpen = true
do:
  if button(if easedOpen: "&Close" else: "&Open"): easedOpen = not easedOpen
  let w = easedTo(if easedOpen: 1.0 else: 0.15, 400, cvBack)
  let r = place(0, 14)
  fill(rect(r.x, r.y, int(float(r.w) * clamp(w, 0.0, 1.2)), r.h), ui.theme.select)

example("appearance", "appearanceSettings",
        "The look of every app in a few rows: the color scheme, the size of everything, the size of the text -- the system's to begin with, marked so, A- and A+ smaller and larger from there, A back to it --, controls for a mouse or fingers, the window's frame, the title bars' buttons and the font. `app`'s `look` keeps the user's choice by itself (the text's as a step from the system's, followed as the system's changes).",
        460, 610, ["appearanceSettings", "storeAppearance", "restoreAppearance"], std3):
  appearanceSettings()
opts(looks = phoneLooks.sized(380, 960, glossOnly = false), both = true)

example("avatar", "avatar, factList",
        "A person's initials in a colored circle (true when clicked), and facts as name and value lines.",
        360, 100, ["avatar", "initialsOf", "factList"], std3):
  row:
    avatar("Sultan Al-Said")
    avatar("Maryam Ali")
    col:
      factList({"Orders": "10", "Best month": "May"})

example("descriptionlist", "descriptionList",
        "Labels and their values in one to ten columns, a row at a time (0.99.35): an item takes `spans[i]` columns, the last of a row the rest of it; plain, each label small over its value, or `bordered`, a table of label and value cells. Values wrap.",
        560, 210, ["descriptionList"], std3):
  discard
do:
  descriptionList({"Name": "Sultan Al Isaiee", "Town": "Muscat", "Plan": "Business",
                   "Address": "Way 3021, building 14, Al Khuwair"}, columns = 3, spans = [1, 1, 1, 3])
  descriptionList({"Invoice": "INV-2026-114", "Due": "31 Dec 2026", "Amount": "1,250.000 OMR",
                   "Status": "Paid"}, columns = 2, bordered = true)

example("avatargroup", "avatarGroup, badge, badgeDot, keyCaps, copyButton",
        "People overlapping in a row, the rest a \"+3\" (`avatarGroup`, the one clicked); a count as a badge, \"99+\" past its `max`, none for 0, and a dot on the control before it (`badgeDot`); a shortcut as keys (`keyCaps(\"Ctrl+Shift+P\")`); a button that copies a text, a check for two seconds after (`copyButton`). 0.99.35.",
        460, 110, ["avatarGroup", "badge", "badgeDot", "keyCaps", "copyButton"], std3):
  discard
do:
  row:
    discard avatarGroup(["Sultan Al Isaiee", "Maryam Ali", "Ahmed Said", "Huda Salim", "Khalid Omar",
                         "Noor Hamed", "Salim Nasser"], limit = 4)
    badge(7)
    badge(150)
    button("Inbox")
    badgeDot()
  row:
    keyCaps("Ctrl+Shift+P")
    label("INV-2026-114")
    copyButton("INV-2026-114")

example("bottomnav", "bottomNav, fab",
        "The parts of a phone app: the navigation bar at the bottom and the round floating button. `bottomNav(..., transition = ptSlide)` with `navPages(page): body` (0.99.32) draws the page going and the page coming together as the place changes, slid or faded.",
        360, 160, ["bottomNav", "fab", "navPages"], std3):
  var nav = 0
do:
  label "Content"
  discard bottomNav([(pxHome, "Home"), (pxSearch, "Search"), (pxUser, "Me")], nav)
  discard fab(nfPlus, "New")
opts(looks = phoneLooks, both = true)

example("scrollpage", "scrollPage",
        "A page that scrolls, its parts in a column of a reading width: on a phone the whole width less the side margins, on a tablet or a computer a column 600 dp wide at most, in the middle; room at its end. `scrollPage(key, maxW, margin, bottomPad): body` (all three, in order) sets them; `scrollPageBegin` and `scrollPageEnd` for code of your own between (0.99.34).",
        420, 200, ["scrollPage", "scrollPageBegin", "scrollPageEnd"], std3):
  var shotNotify = true
do:
  scrollPage("shotpage", 300, 16, 16):
    label "Settings", bold = true
    paragraph "A column of a reading width in the middle of a wide window, and a page that scrolls when it is long."
    checkbox("&Notifications", shotNotify)
    discard button("&Sign out")
opts(looks = phoneLooks)


example("bottomnavbadges", "bottomNav with badges and a search place",
        "`bottomNav(items, sel, badges, search)`: a number in a red capsule on the places that have news (numbers only), and the search place -- with the glass effect -- a round button of its own at the bar's end. `tabBarMinimizes`: the floating bar shrinks to the chosen place while the page scrolls down.",
        380, 120, ["bottomNav", "tabBarMinimizes"], std3):
  var navPlace = 0
do:
  bottomNav([(nfHome, "Home"), (nfEnvelope, "Mail"), (nfCog, "Settings"), (nfSearch, "Search")], navPlace,
            ["", "3", "", ""], search = 3)
  label "Inbox"
opts(looks = phoneLooks)

example("captionbar", "captionBar",
        "The window's 3.1 title bar where the app draws it: on phones and tablets, and on desktops with the 3.1 frame. `app` calls it every frame, so an app has nothing to do. A phone app with a bar of its own leaves it out: `setTitleBar(false)` (or `app(..., caption = false)`, 0.99.38) -- the status bar's band kept in the glass looks, the content from there (`titleBarShown()`). See [The window's frame](#the-windows-frame).",
        360, 60, ["captionBar", "setTitleBar", "titleBarShown"], std3):
  captionBar()
opts(noPicture = "Drawn with the window's frame: see the pictures in [The window's frame](#the-windows-frame).")

# ======================================================================================================
# Phone controls
# ======================================================================================================

part("Phone controls", """
What phones have and desktops can use as well (`retroui/mobile`, brought by `import retroui`):
a navigation bar, a tab bar, a side menu, rows in groups, a search bar, picker wheels, a number
with - and +, page dots, rows with actions behind them, an action sheet, a bottom sheet, a
popover, an alert and more. They are drawn in every look and work with the mouse, the keys,
fingers and screen readers. Each control's pictures show Classic -- as it is, on a touch screen,
in a dark scheme -- and then the phone's looks: **Gloss**, iOS 6's glossy look; **Glass**, as
phones draw them now -- the default on Android and iOS (in Glass Light, Glass Dark when the phone
is dark; 0.95, Gloss before). In a scheme that is not Gloss's own the bars, the tab bar
and the side menu take that scheme's colors (Dusk below); `MobileStyle` gives them colors and
sizes of the app's own.

A page of a phone app is these controls one under another, as below: the tab bar first (it
takes the window's foot), then the navigation bar, the search bar, the groups of rows. The same
code is a computer's window in Classic.
""")

example("phonepage", "A phone's page: navBar, searchBar, tableGroup, bottomNav",
        "The phone controls together, as an app's page is made of them: `bottomNav` first -- the places at the window's foot --, then `navBar` (here with the side menu's button, `menu = true`, and Edit), `searchBar`, and `tableGroup`s of `tableRow`s (an icon on its tile, a count, a chevron: it leads to a page) and a `tableSwitch`. On a tablet the rows go down the left and the page chosen beside them (`tableRow(selected = true)`). Gloss in Dusk shows a scheme that is not Gloss's own coloring its bars and tab bar.",
        360, 560, ["navBar", "bottomNav", "searchBar", "tableGroup", "tableRow", "tableSwitch"], @[ssNormal, ssDark]):
  var pageFind = ""
  var pageTab = 0
  var pageAlerts = true
do:
  discard bottomNav([(nfInbox, "Mail"), (nfSearch, "Search"), (nfCog, "Settings")], pageTab)
  case navBar("Mailboxes", menu = true, action = "Edit")
  of npBack: discard            # (the side menu's button: open it)
  of npAction: discard          # (Edit)
  of npNone: discard
  searchBar(pageFind, "Search mail")
  tableGroup("Inboxes"):
    if tableRow("All Inboxes", "", taChevron, glyph = nfInbox, tint = color(38, 110, 220), count = "3").clicked:
      discard                   # (its page)
    discard tableRow("Flagged", "", taChevron, glyph = nfFlag, tint = color(236, 136, 24))
  tableGroup("Settings", "Kept as they are changed."):
    tableSwitch("New Mail Alerts", pageAlerts, glyph = nfBell, tint = color(220, 60, 50))
    discard tableRow("Signature", "Sent from my phone", taChevron)
opts(looks = phoneLooks & @[schemeLook("Gloss, Dusk", lookGloss, Dusk), schemeLook("Glass, Dusk", lookGlass, Dusk)])

example("navbar", "navBar",
        "A phone's navigation bar: the page's title in the middle, Back before it, a button after it. Alt+Left is Back too. In Gloss the glossy blue-gray bar with bordered buttons; in Glass the buttons are their labels in the highlight. With Glass's modern glass effect the bar, a `searchBar` under it and the status bar are one band of glass over the content: a plain panel or a `pageView` right under it runs on up under it, and what scrolls up there shows through it blurred (`glassBandAbove`, `glassBandFace`); its buttons are glass, and what is under it takes no tap there.",
        420, 50, ["navBar", "NavPick"], @[ssNormal, ssTouch, ssDark, ssFocused, ssPressed]):
  case navBar("Order 1042", back = "Orders", action = "Edit")
  of npBack: discard            # (back a page)
  of npAction: discard          # (edit it)
  of npNone: discard
  aimAt(0.08, 0.5)
opts(looks = phoneLooks)

example("appbar", "appBar",
        "The look's bar with the app's own controls on it (0.99.45) -- a reader's tool buttons and a title of two lines, a search box --: laid out as its body says, on the bar's face from one side of the pane to the other and up to the bars over it (`bleed`, the band `navBar` takes), as tall as its controls. The kit's labels and tool buttons on it take its ink (`barInk()`, `hereInk()`): white on Gloss's bar -- and what has a face of its own on it, a search box, a button, a chip, keeps the ink of that face (0.99.46). In a pane it reaches the pane's own edges, with a little air over and under its controls. `appBar(key, tools = true)`: a pane's tools on a tool bar's face.",
        420, 70, ["appBar", "beginAppBar", "endAppBar", "barInk", "bleed"], std3):
  discard
do:
  appBar:
    row([0, -1, 0, 0]):
      discard toolButton(nfChevronLeft, "Back")
      col(0):
        label("A reader made in Nim", bold = true)
        label("news.example.com · 3 h")
      discard toolButton(nfShare, "Share")
      discard toolButton(nfBookmark, "Save")
opts(looks = phoneLooks)

example("wheelpicker", "wheelPicker",
        "A phone's picker wheel: the items round a drum, the one chosen in the band across its middle. Drag it -- let go fast and it spins on, slowing, and stops on a row --, click a row, turn the mouse wheel; Up and Down, Page Up and Down, Home and End, a letter. A long list (years, numbers) is made as it shows: `wheelPicker(count, proc (i: int): string = ..., sel)`.",
        200, 150, ["wheelPicker"], @[ssNormal, ssTouch, ssDark, ssFocused, ssDisabled]):
  var portion = 1
do:
  wheelPicker(["Small", "Medium", "Large", "Family", "Party"], portion, label = "Size")
  aim()
opts(looks = phoneLooks.sized(220, 270), both = true)

example("datewheels", "dateWheels, timeWheels",
        "A day and a time as a phone picks them: wheels side by side -- the day, the month and the year in the order `dateStyle` writes them (a day the month has not becomes its last); the hour and the minute (by a step; 1 to 12 and AM/PM with `hours12`).",
        600, 150, ["dateWheels", "timeWheels", "wheelGroup"], std3):
  var trip = date(2026, 11, 25)
  var tripHour = 9
  var tripMinute = 30
do:
  row:
    dateWheels(trip)
    timeWheels(tripHour, tripMinute, minuteStep = 5)
opts(looks = phoneLooks.sized(590, 560))

example("quantity", "quantity",
        "A number between a - and a +, as a phone's stepper: how many in a basket, a text's size. Held, a button goes on; the arrow keys, + and -, Page Up and Down, Home and End; the wheel over it.",
        220, 50, ["quantity"], @[ssNormal, ssTouch, ssDark, ssFocused, ssDisabled]):
  var basket = 3
do:
  row:
    label "Cups:"
    quantity(basket, 1, 12, label = "Cups")
    aim()
opts(looks = phoneLooks, both = true)

example("pagedots", "pageDots",
        "A phone's page dots: one a page, the one shown filled. Click a dot, or either side of them for the page before or after; Left and Right, Home and End.",
        220, 40, ["pageDots"], @[ssNormal, ssTouch, ssDark, ssFocused]):
  var shownPage = 1
do:
  pageDots(shownPage, 5)
  aim()
opts(looks = phoneLooks.sized(220, 50), both = true)

example("cardshelf", "cardShelf",
        "A shelf of cards in a row the finger slides sideways, as phone apps show your playlists or what you played lately: a square picture with rounded corners each (or a glyph on a tint), its title and a gray line under it. Returns the one tapped; the wheel slides it too.",
        420, 210, ["cardShelf", "ShelfCard"], @[ssNormal, ssTouch, ssDark, ssFocused]):
  var shelf: seq[ShelfCard] = @[("Morning Mix", "Playlist", Bitmap(nil), nfMusic),
                                ("Oud", "Playlist", Bitmap(nil), nfHeart),
                                ("Focus", "Playlist", Bitmap(nil), nfBook),
                                ("Sohar Nights", "Playlist", Bitmap(nil), nfMoon)]
do:
  let tapped = cardShelf(shelf, "playlists")
  if tapped >= 0: discard          # (open shelf[tapped])
  aim()
opts(looks = phoneLooks)

example("pullrefresh", "pullRefresh",
        "On a touch screen a page pulled down past its top, and let go, asks for fresh content: true once, a tap felt; while `refreshing` it stays open a little with a spinner turning. Its ends stretch under the finger and spring back, the thin scroll line flashes when it comes up with more than shows, and a hairline shows under its top once its content has gone up under it (`scrollHint`). Call it right after `beginPanel`.",
        360, 160, ["pullRefresh"], @[ssNormal, ssTouch, ssDark]):
  var inboxLoading = true          # (the mail being fetched: the spinner in the room it opened)
do:
  beginPanel(-1, "inbox")
  if pullRefresh(inboxLoading): inboxLoading = true      # (fetch the mail; false when it came)
  for m in ["Al Noor Trading", "Sohar Port", "Nizwa Dates"]: label m
  endPanel()
opts(looks = phoneLooks, both = true)

example("swiperow", "swipeRow",
        "A list's row with actions behind it: swiped left (or dragged with the mouse) it slides aside and shows them; a tap on one picks it. Left, Right and Enter with the keys; a right click opens them as a menu. One row's actions show at a time. In an `editTableGroup` being edited it is edited as `tableRow`'s are: its minus, its Delete (`deleted`), its grip. `swipeActions(r, key, trailing, leading)` (0.99.38) puts the same behind any row the app draws itself -- a story, a card --, `leading` the actions a swipe to the right shows: draw the row at `area.face`, `area.action` and `area.lead` say what was picked.",
        360, 130, ["swipeRow", "SwipeHit", "swipeActions", "SwipeArea"], @[ssNormal, ssTouch, ssDark, ssFocused]):
  var inbox = @["Al Noor Trading", "Sohar Port"]
do:
  for i in countdown(inbox.high, 0):
    let hit = swipeRow(inbox[i], ["Archive", "Delete"], detail = "Invoice 104" & $i,
                       glyph = nfEnvelope, key = inbox[i])
    if hit.action == 1: inbox.delete(i)
  aim()
opts(looks = phoneLooks, both = true)

example("swipecommit", "swipeCommit",
        "A row swiped to do something at once, as a phone's mail has it (0.99.45): dragged across -- with the mouse too -- its content goes with the finger and a band behind it names the action, gray until the finger is past two fifths of the row, then in its color (red toward the start, green toward the end by default), felt once; let go past that line -- `swipeLine(w)`: never more than 140 points away, on a tablet's wide row too (0.99.46) -- it is done (`done`: `sdLeft` the `trailing` action, `sdRight` the `leading` one), else it glides back. Draw the row's content at `face`. `swipeActions` shows buttons instead.",
        360, 80, ["swipeCommit", "SwipeCommit", "swipeLine"], std3):
  var mailRead = false
do:
  let r = place(0, dp(64), fill = true)
  let s = swipeCommit(r, "mail1", trailing = "Archive", leading = (if mailRead: "Unread" else: "Read"))
  pushClip(r)
  fill(s.face, ui.theme.window)
  text(s.face.x + dp(12), s.face.y + dp(10), "Al Noor Trading", ui.theme.text, true)
  text(s.face.x + dp(12), s.face.y + dp(12) + FontH, "Invoice 1042 is paid", secondaryText())
  popClip()
  if s.done == sdRight: mailRead = not mailRead
opts(looks = phoneLooks)

example("actionsheet", "actionSheet",
        "A phone's action sheet: what can be done to something, a button each -- the destructive one in red --, Cancel apart. On a phone it comes up from the bottom, elsewhere in the middle of the window; what is behind it dims. Esc, the phone's Back or a tap beside it cancel it.",
        420, 280, ["actionSheet"], @[ssNormal, ssDark]):
  var shareOpen = true
do:
  case actionSheet(shareOpen, "Order 1042", ["Send by mail", "Print", "Delete order"], destructive = 2)
  of 0: discard                 # (mail it)
  of 2: discard                 # (delete it)
  else: discard
opts(settle = 300, reset = proc () = shareOpen = true, looks = phoneLooks)

example("bottomsheet", "bottomSheet",
        "A sheet that comes up from the bottom of the window, over the rest, with a handle and a title: filters, options, a short form. Esc, Back, a tap beside it or a drag of its top downward close it -- (0.99.44) it goes with the finger, the page behind lightening in step; let go past a third of its height or flicked down it slides away and closes, else it springs back. `sheetPlace()`: where it is now.",
        420, 280, ["bottomSheet", "sheetPlace"], @[ssNormal, ssTouch, ssDark]):
  var filtersOpen = true
  var paidOnly = true
  var filterCups = 2
do:
  # (the page under the sheet, dimmed while it is up)
  label("Coffee near you", bold = true)
  label "Al Mouj Roastery -- 0.4 km"
  label "Bait Al Luban -- 1.2 km"
  label "Dukkan Coffee -- 2.0 km"
  bottomSheet(filtersOpen, "Filters"):
    checkbox "&Paid only", paidOnly
    row:
      label "Cups:"
      quantity(filterCups, 1, 12)
    if button("&Apply", isDefault = true): filtersOpen = false
opts(settle = 300, reset = proc () = filtersOpen = true)

example("panesheet", "paneSheet",
        "A page in a card that rises over one pane (0.99.47) -- a web page over a reader's story, a film's details over its list --, the pane beside it going on as it was; `bottomSheet` and `modalSheet` have the whole window. `paneSheet(open, key): page do: sheet`: the page stays seen behind the card, dimmed, taking no input. The card's top drawn down, a tap above it, Esc and the phone's Back close it. Lay a system's view in it (a web page, a video) once `paneSheetAt()` is 1: it has stopped moving. `paneSheetClosed(key)` (0.99.51) is true in the frame the user closed it; `paneSheetWide: ...` lays its block from side to side of the card, a picture's or a video's.",
        460, 230, ["paneSheet", "paneSheetAt", "paneSheetUnder", "beginPaneSheet", "endPaneSheet", "paneSheetClosed",
                  "paneSheetWide", "beginPaneSheetWide", "endPaneSheetWide"], std3):
  var linkOpen = true
  var storiesW = 150
do:
  split(storiesW, 210, 120, 160):
    panel(210):
      for i in 1 .. 4: label "Story " & $i
  do:
    paneSheet(linkOpen, "link"):
      panel(210):
        heading "Story 1"
        paragraph "The story goes on under the card, dimmed while it is up."
        if button("Open the &link"): linkOpen = true
    do:
      row([-1, 0]):
        label("example.com", bold = true)
        if toolButton(nfTimes, "Close"): linkOpen = false
      paragraph "The page's words, in a card of this pane alone."
opts(settle = 700, reset = proc () = linkOpen = true)

example("popover", "popover",
        "A bubble with an arrow to the control it is for, under it or over it as there is room: a few controls, a note. Esc or a click outside it closes it.",
        320, 150, ["popover"], std3):
  var infoOpen = true
  var infoAt: Rect
do:
  if button("Saved"): infoOpen = true
  infoAt = ui.lastRect
  popover(infoOpen, infoAt, 220):
    label "Saved two minutes ago"
    button("Copy link")
opts(reset = proc () = infoOpen = true)

example("alertbox", "alertBox",
        "A phone's alert: a title, a message, its buttons -- two side by side, more one under another. It waits for an answer: Enter presses the last button, Esc and Back its `cancel`; a tap beside it does nothing. Gloss: the dark blue glossy box of its time.",
        360, 220, ["alertBox"], @[ssNormal, ssDark]):
  var askOpen = true
do:
  case alertBox(askOpen, "Delete this order?", "It can't be brought back.", ["Cancel", "Delete"], cancel = 0)
  of 1: discard                 # (delete it)
  else: discard
opts(settle = 300, reset = proc () = askOpen = true, looks = phoneLooks)

example("tablegroup", "tableGroup, tableRow, tableSwitch, tableButton",
        "Rows in groups, as a phone's settings: a header over a group and a note under it; a row's icon, title, gray subtitle, a value at its end, a count in a capsule (`count`) and a chevron (it leads to a page), a check mark (the one chosen) or an info button of its own; a switch's row; a button's row (red: destructive). Gloss: white rounded groups, the values in the scheme's hue, the chosen row blue; Glass: rounded cards.",
        360, 370, ["tableGroup", "tableRow", "TableAccessory", "TableHit", "tableSwitch", "tableButton"], std3):
  var airplane = false
do:
  tableGroup "":
    tableSwitch("Airplane Mode", airplane, glyph = nfBolt)
    discard tableRow("Wi-Fi", "Home", taChevron, glyph = nfWifi)
    discard tableRow("Messages", "", taChevron, glyph = nfEnvelope, count = "3")
  tableGroup("DNS", "Lookups go to the server chosen."):
    discard tableRow("Cloudflare", "12 ms", taCheck)
    discard tableRow("AdGuard", "", taInfo, subtitle = "Blocks ads")
  tableGroup "":
    discard tableButton("Reset Settings", destructive = true)
opts(looks = phoneLooks)


example("tableitem", "tableItem, tableHeader",
        "A row whose content is its body (0.99.45) -- a story's source, its headline, its points and comments --, as tall as it, pressed, chosen (`selected`, the page shown beside the list) and its line to the next drawn by the look as a `tableRow`'s; `read`: its words softer. The kit's labels in it take the row's ink, white on the highlight (`hereInk()`, `hereMuted()` for what the app draws itself, 0.99.46); controls in it take their own presses. `tableHeader(title)`: a header in a group's style alone, over cards.",
        360, 250, ["tableItem", "beginTableItem", "endTableItem", "tableHeader"], std3):
  var storyOpen = 1
do:
  tableHeader("Top stories")
  tableGroup "":
    for i, (site, head, meta) in [("news.example.com", "A reader for the news, made in Nim", "120 points · 48 comments"),
                                  ("blog.example.org", "Frames that wait for the glass", "86 points · 12 comments")]:
      let h = tableItem("story" & $i, storyOpen == i, i == 0):
        label(site)
        label(head, bold = true)
        label(meta)
      if h.clicked: storyOpen = i
opts(looks = phoneLooks)

example("feedrow", "feedRow",
        "A row of a feed -- a story, a message, a post -- in one call (0.99.46): its content is the body, the row as tall as it; the look draws it held, under the pointer, `selected` (the page beside the list shows it), `read` (softer), `unread` (0.99.47: a dot of the highlight before it) and the line to the next. One call owns the press on it: a tap opens it (`clicked`), a swipe does `trailing` or `leading` at once (`done`), a hold or a right click lifts it with its `menu` (`action`), a scroll is the page's, and a button on it takes its own. The first argument tells the rows apart: the item's own id.",
        360, 270, ["feedRow", "beginFeedRow", "endFeedRow", "FeedRowHit"], std3):
  var newsOpen = 0
  var newsSaved = [false, true, false]
do:
  for i, (site, head) in [("news.example.com", "A reader for the news, made in Nim"),
                          ("blog.example.org", "Frames that wait for the glass"),
                          ("lab.example.net", "A font with two scripts, one hand")]:
    let h = feedRow("news" & $i, selected = newsOpen == i, read = i == 2, unread = i == 1,
                    trailing = "Save", leading = "Hide", menu = ["Save", "Copy link", "Share"]):
      row([-1, 0]):
        label(site, color = hereMuted())
        if toolButton(nfBookmark, "Save", checked = newsSaved[i]):
          newsSaved[i] = not newsSaved[i]
      label(head, bold = true)
    if h.clicked: newsOpen = i
    if h.done == sdLeft or h.action == 0: newsSaved[i] = true
opts(looks = phoneLooks)

example("threadrow", "threadRow, threadLines",
        "A thread (0.99.47): replies set in by how deep they answer, each tied by a line to what it answers -- a mail's conversation, a chat's, a forum's. `threadLines(depths)` says once, as the replies change, which lines go on past each row; `threadRow(key, depth, lines)` draws a row's own, its content the body, as tall as it. `replies` is how many answers it has: a mark on the line folds them (`fold`; the app shows or leaves out those rows), `folded` turns the mark. `held` asks for the row's menu, `tint` colors its line (the person whose thread it is), `plain` leaves out the card, `step` how far each level is set in. 3.1's look has its dotted lines and its [+] box.",
        400, 250, ["threadRow", "threadLines", "beginThreadRow", "endThreadRow", "ThreadHit"], std3):
  var answersFolded = false
  let replyDepths = [0, 1, 2, 0]
  let replyLines = threadLines(replyDepths)
  let replyAnswers = [2, 1, 0, 0]
do:
  for i, (who, words) in [("Ada", "Which room is free on Friday?"), ("Omar", "The one on the second floor."),
                          ("Ada", "Thank you, booked."), ("Lina", "I can bring the projector.")]:
    if answersFolded and i in 1 .. 2: continue
    let h = threadRow("reply" & $i, replyDepths[i], replyLines[i], replies = replyAnswers[i],
                      folded = i == 0 and answersFolded):
      label(who, bold = true)
      label(words)
    if h.fold and i == 0: answersFolded = not answersFolded

example("piemenu", "pieMenu, openPieMenu",
        "Two to eight commands round the pointer (0.99.49), the first over it, the others clockwise, each always the same way from it: learned by the hand, not read. `openPieMenu(key)` opens it where the pointer is -- a right click, a finger held, a key --, `pieMenu(key, items)` draws it and gives the one chosen, that frame. Hold the button, move towards one and let go; or let go first and click; or its number, 1 to 8, or an arrow and Enter. Esc, or the middle, takes none. `icons`: a glyph before each, `off`: those that cannot be chosen now.",
        360, 170, ["pieMenu", "openPieMenu"], @[ssNormal]):
  var pieShown = false
  var pieTook = 0
do:
  let pieNames = ["Copy", "Paste", "Cut", "Delete"]
  let r = place(0, 150, fill = true)
  text(r.x, r.y, "Took: " & pieNames[pieTook], ui.theme.text)
  if not pieShown:
    pieShown = true
    openPieMenu("pie", r.x + r.w div 2, r.y + r.h div 2)
  elif ui.rpressed and mouseIn(r): openPieMenu("pie")
  let k = pieMenu("pie", pieNames, [nfCopy, nfPaste, nfCut, nfTrash], off = {2})
  if k >= 0: pieTook = k
opts(reset = proc () = (pieShown = false; pieTook = 0))

example("tableview", "tableView",
        "A table the user arranges (0.99.49): a `grid` over your rows, which stay as you keep them. A click on a header sorts by it, another turns the order round, a third takes it away; with Ctrl or Shift held it comes after the others. The three lines at a header's end open its own menu: the order, a group for each value, the values shown. A right click on a header hides a column or shows one again; a header is dragged to another place, two clicks on its edge make it as wide as its words. A group's head has its count and `total`'s for each column; a click, Enter, Left and Right close and open it, and it stays at the top while its rows go by. `v.find` keeps the rows with some words. Numbers sort by their worth, words with capitals and Arabic's vowels folded, Item 2 before Item 10, what is empty last. An event's `row` and `col` are yours, however it is arranged; `v` is kept with the app's settings (`sorts`, `groups`, `hidden`, `order`), or as one line of text, its widths too: `v.toText(cols)`, `v.fromText(text, cols)` (0.99.51). With `cellRange`, Ctrl+C copies the cells chosen, Ctrl+Shift+C with their titles, and what Ctrl+V brings from a spreadsheet is in `v.pasted`. `tableText` is the view as CSV; `refresh(v)` says the rows changed.",
        460, 250, ["tableView", "TableView", "sortBy", "unsorted", "leaveOut", "showAll", "filtered", "closeGroups",
                   "refresh", "rowCount", "rowAt", "lineOf", "tableText", "pastedCells", "toText", "fromText"], std3):
  var purchases = @[["PO-31", "Kitchen", "Rice", "42.50", "1"], ["PO-32", "Spa", "Oils", "118.00", "0"],
                    ["PO-33", "Kitchen", "Coffee", "96.20", "0"], ["PO-34", "Spa", "Towels", "210.75", "1"],
                    ["PO-35", "Kitchen", "Tea", "18.00", "1"]]
  var purchaseCols = @[column("Order", 66), column("Store", 90), column("Item", 90, editable = true),
                       numberColumn("Amount", 90), checkColumn("Paid", 60)]
  var purchase = 2
  var purchaseView = TableView(groups: @[1], sorts: @[(col: 3, descending: true)])
do:
  let ev = tableView(purchaseView, purchaseCols, purchases.len, proc (r, c: int): string = purchases[r][c],
                     purchase, height = 9, total = proc (c: int; rows: seq[int]): string =
    if c != 3: return ""
    var sum = 0.0
    for r in rows: sum += parseFloat(purchases[r][3])
    formatFloat(sum, ffDecimal, 2))
  if ev.edited: purchases[ev.row][ev.col] = ev.text

example("hereink", "hereInk, withInk, beginInk",
        "Each surface has its own ink (0.99.46): the page's, a bar's, a chosen row's, a control's own face. The kit's words and icons take the one of the surface they lie on; for what the app draws, `hereInk()` is the ink that reads here, `hereMuted()` the softer one, `hereFace()` the face under it -- not `ui.theme.text`, which is the page's. A face of your own: `withInk(ink, face)` round what lies on it -- its buttons and text boxes come in the look's scheme that reads there, `schemeOn(face)` --, or `inkOver(face)` for the ink alone. A color of your own -- a state's green, a link's blue -- is kept where it reads and moved toward white or black where it does not by `readsHere(c)` (on what is under it now) and `readsOn(c, face)`; `bareInk(c)` is what `label` makes of the color it is given, `hintInk()` a box's hint, `inkSurface()` which surface this is.",
        360, 120, ["hereInk", "hereMuted", "hereFace", "withInk", "beginInk", "endInk", "inkOver", "readsHere",
                   "readsOn", "bareInk", "hintInk", "inkSurface", "schemeOn"], std3):
  discard
do:
  let band = color(24, 60, 92)
  let r = place(0, 2 * ItemH + dp(32), fill = true)
  roundRect(r, float(dp(12)), band)
  windowBox(inset(r, dp(12))):
    withInk(inkOver(band), band):
      row([-1, 0]):
        col(0):
          label("On a face of the app's own", bold = true)
          label("the kit's words read on it", color = hereMuted())
        discard button("Open")

example("edittable", "editTableGroup, tableMoved",
        "A list an Edit button puts in edit mode: a red minus before each row -- tapped, a Delete button at its end, tapped, the row's `deleted` --, and a grip at its end to drag it to another place (`tableMoved` says from where to where). The bar's Edit becomes Done. Its rows: `tableRow`, `checkRow`, `swipeRow`.",
        360, 230, ["editTableGroup", "tableMoved", "TableHit"], std3):
  var groceries = @["Milk", "Bread", "Eggs"]
  var editingList = true
do:
  if navBar("Groceries", action = if editingList: "Done" else: "Edit") == npAction:
    editingList = not editingList
  editTableGroup("Today", editingList):
    var gone = -1
    for i, it in groceries:
      if tableRow(it, accessory = taChevron).deleted: gone = i
    if gone >= 0: groceries.delete(gone)
opts(looks = phoneLooks)

example("scopebar", "scopeBar",
        "Under a `searchBar`: where to search, two to four scopes in a segmented control the width of the row.",
        360, 110, ["scopeBar"], std3):
  var searchText = ""
  var searchScope = 0
do:
  searchBar(searchText)
  scopeBar(["All", "Mail", "Contacts"], searchScope)
opts(looks = phoneLooks)

example("modalsheet", "modalSheet",
        "A sheet for a task of its own -- a new event, a message --, Cancel and Done on a bar at its top: the whole screen on a phone, sliding up; a sheet in the middle of a tablet's or a desktop's window. A tap beside it doesn't close it; Esc and Back are Cancel, Enter is Done. Returns `shDone` or `shCancel` once, as it closes. `beginModalSheet` names the buttons and grays Done until the form is filled.",
        420, 300, ["modalSheet", "beginModalSheet", "endModalSheet", "SheetAnswer"], std3):
  var eventOpen = true
  var eventTitle = "Lunch with Sami"
do:
  label "Calendar"
  discard modalSheet(eventOpen, "New Event"):
    edit(eventTitle, hint = "Title")
opts(reset = proc () = eventOpen = true, settle = 400, looks = phoneLooks, both = true)

example("largetitle", "largeTitle, skeletonRows, skeletonBlock",
        "A page's title in large letters at the top of its content: it scrolls with it, and once it has gone up under the bars the `navBar` of the same title shows its own (until then it leaves it out). Gray placeholders where content is still coming -- `skeletonRows` for a list, `skeletonBlock` for a picture --, a light sweeping over them: the page has its shape at once.",
        360, 260, ["largeTitle", "largeTitleShown", "skeletonRows", "skeletonBlock"], std3):
  discard navBar("Library")
  largeTitle("Library", "12 albums")
  skeletonRows(3)
opts(looks = phoneLooks)

example("liftmenu", "liftMenu, growing",
        "A finger held on an item -- or a right click -- lifts it out of the page with its actions in a card under it, the rest dimmed and blurred (`liftMenu`: call it after the item). `growing(key, cardRect)` makes a page grow out of the card that opened it as it first shows.",
        360, 120, ["liftMenu", "liftedItem", "growing", "beginGrow", "endGrow"], std3):
  let song = place(0, dp(48), fill = true)
  roundRect(song, float(dp(10)), ui.theme.field)
  text(song.x + dp(14), song.y + (song.h - FontH) div 2, "Harbour Lights", ui.theme.text)
  discard liftMenu(song, "song1", ["Play Next", "Add to Library", "Delete"], destructive = 2)
opts(noPicture = "It shows when a finger is held on the item: try it in examples/androidapis.nim or examples/music.nim.")

example("mobilestyle", "MobileStyle, withMobileStyle",
        "The phone controls in colors and sizes of the app's own, past the scheme and the look, as `withTheme` does for every control: the bars at the top and the status bar over them, the tab bar, the side menu, a group's face and corners, the lines between its rows, a row's words, its value and its height (`MobileStyle`; a color with alpha 0, a size 0: the look's own). `mobileStyle` for the whole app, `withMobileStyle` for a part of it. Without one, Gloss's bars, tab bar and side menu take the scheme's colors -- iOS 6's steel blue and black in Gloss's own schemes (`glossOwnScheme`) -- and the status bar the top bar's, darker (`statusBarColor`, `glossDarkFace`).",
        360, 200, ["MobileStyle", "mobileStyle", "withMobileStyle", "statusBarColor", "glossOwnScheme",
                   "glossDarkFace"], std3):
  var wifiOn = true
do:
  withMobileStyle(MobileStyle(bar: color(150, 30, 60), group: color(255, 248, 240), rowText: color(60, 20, 30),
                              rowDetail: color(150, 30, 60), groupCorner: 14)):
    discard navBar("Settings", back = "Back")
    tableGroup "":
      tableSwitch("Wi-Fi", wifiOn)
      discard tableRow("Bluetooth", "On", taChevron)
opts(looks = phoneLooks)

example("phoneshapes", "Shadows, not lines: the phone looks' shapes",
        "In Glass, Gloss and Harmony (0.93) a surface has no line round it: a soft shadow half a design pixel under it and a line of light along its top inside -- a field's a shadow, cut in; on a dark window both softer (`liftedFace`). A control is a capsule, a line's text a third of its height in from its ends (`textInset`), an icon in the middle of the capsule's round end (`capPad`); a card's corners smoothed into its sides (`smoothShape`). The ring round what has the keys is outside it, apart from it -- black on a light window, white on a dark one, the highlight in Harmony and Gloss (`focusHalo`). Check boxes and radio buttons are as big as the letters (`checkSize`), their marks coming in over a short movement; a chosen chip a tint of the accent with a line of it (`readableAccent`). Each is `MobileStyle`'s to change: `corner`, `cardCorner`, `smoothing`, `gap`, `shadow`, `edge`, `focusRing`, `focusGap`, `focusWidth`, `motion` (`motionMs`, `lookGap`); `softRoundRect` draws a soft shadow in one shape, `fadeToTheme` sets a scheme with its colors cross-fading over `themeFade` ms.",
        360, 300, ["liftedFace", "softRoundRect", "smoothShape", "textInset", "capPad", "fieldRadius",
                   "focusHalo", "checkSize", "readableAccent", "motionMs", "lookGap", "themeFade",
                   "fadeToTheme", "mixTheme", "themeFading", "ringDrawn"], std3):
  var shapeName = "Sultan"
  var shapeFind = ""
  var shapeKeep = true
  var shapeSize = 1
do:
  searchBox(shapeFind)
  ui.focus = idOf(shapeName, "edit")
  edit(shapeName)
  checkbox("Keep me signed in", shapeKeep)
  discard chips(["Small", "Medium", "Large"], [shapeSize == 0, shapeSize == 1, shapeSize == 2])
  row([-1, -1]):
    discard button("Cancel")
    discard button("Save", isDefault = true)
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Glass, dark", lookGlass, true),
               lookOf("Harmony", lookHarmony), lookOf("Gloss", lookGloss)])

example("inputfield", "inputField",
        "A form's field as phones draw it (0.93): its label over it, an icon in its start, a caption under it in quieter words that still read (`quietInk`: 4.5 to 1) -- and what is wrong in the caption's place, the box ringed in red. The label and the caption start where the icon does, a little room between them and the box (`lookGap`). `password`: dots, and an eye at its end to show what is typed. True when the text changed.",
        360, 230, ["inputField", "quietInk"], std3):
  var formMail = "sultan@"
  var formPass = "secret"
do:
  inputField("Email", formMail, caption = "We never share it", icon = nfEnvelope,
             error = (if '.' notin formMail: "Add the part after the @" else: ""))
  inputField("Password", formPass, caption = "8 letters or more", icon = nfLock, password = true)
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Harmony, dark", lookHarmony, true),
               lookOf("Gloss", lookGloss), lookOf("Classic", lookClassic)])

example("codeinput", "codeInput",
        "A one-time code's boxes (0.93): each character typed fills the next box, Backspace empties the last, a code pasted (Ctrl+V) fills them all; `numeric` takes digits only and asks a phone for its keyboard of digits. One stop for Tab; true when the code changed -- whole when it is `digits` long.",
        360, 90, ["codeInput"], std3):
  var otp = "472"
do:
  codeInput(otp, 6)
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Harmony", lookHarmony), lookOf("Gloss", lookGloss),
               lookOf("Classic", lookClassic)])

example("dropzone", "dropZone",
        "A place to drop files (0.93): a box of dashes, an arrow going up in it, what to drop and a hint. A drag of the app's own over it (`startDrag` of its `kind`) turns it solid and says \"Release to drop\"; the files let go on it -- from the system's file manager too -- come back in `files`; clicked or tapped, `browse` (show `openFileDialog`). `dashedRoundFrame` is its outline, for a place of your own; `dropHighlight` lights a place a drag is over, `dropLine` shows where a row or a card will go between two others.",
        360, 170, ["dropZone", "DropZone", "dashedRoundFrame", "dropLine", "edgeScroll", "noteEdgeDrag"], std3):
  discard
do:
  let dz = dropZone(hint = "PNG, JPG or PDF, up to 20 MB")
  if dz.browse: discard
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Glass, dark", lookGlass, true), lookOf("Gloss", lookGloss),
               lookOf("Classic", lookClassic)])

example("formchecks", "A form's checks: checkFields",
        "What is wrong with a field, said where it is (0.94). `inputField(check = ...)` says it for what is typed -- not while the first characters go in, but once the box is left, then at every change, gone as soon as it is right; `required = true` puts a star by the label and says \"Required\" when it is left empty. A screen reader hears each message as it comes. `checkFields()` -- the form's Save pressed -- shows every box's message at once, the boxes not visited yet too, what was typed kept as it is. Save is never grayed: pressed, it says what is wrong.",
        360, 250, ["checkFields"], std3):
  var chkName = ""
  var chkPhone = "968"
do:
  inputField("Name", chkName, icon = nfUser, required = true)
  inputField("Phone", chkPhone, caption = "8 digits", icon = nfPhone,
             check = proc (s: string): string = (if s.len != 8: "8 digits, please" else: ""))
  if button("Save", isDefault = true): checkFields()
  checkFields()                # (the picture: as after Save)
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Harmony, dark", lookHarmony, true),
               lookOf("Gloss", lookGloss), lookOf("Classic", lookClassic)])

example("feel", "A press, shadows in layers, digits as wide: the newer looks' feel",
        "What makes a control of your own feel as the kit's do in Glass, Gloss and Harmony (0.94; Gloss's press and rim light 0.95). Its shadows in layers, close and crisp then wider and fainter, drawn before it: `elevation(r, radius, elControl | elCard | elFloat)` -- stronger on a dark window; Glass's and Gloss's cards catch the pointer's light (`rimLight`): a faint glow under it, the rim lit there and fading along it. Pressed, it is drawn 96% of its size (`pressShape`) and a soft light comes where the press did, a wave of it out to its edge on letting go (`pressLight`). Its movements timed by what they are (`motionFor`: `mkPress` 140 ms, `mkState` 200, `mkPopover` 260, `mkPage` 450; what goes leaves in two thirds of the time), so `MobileStyle.motion` scales them with the kit's -- none with less movement asked. A pill inside a rounded box has the box's corners less the room round it (`pillRadius`); a number that changes as it is looked at keeps its digits as wide as each other (`drawTabular`, `tabularWidth`); a picture has a faint line just inside it, so a pale one doesn't run into the page (`pictureEdge`). None of it in the 3.1 look.",
        360, 250, ["elevation", "Elevation", "rimLight", "pressShape", "pressLight", "motionFor",
                   "MotionKind", "pillRadius", "drawTabular", "tabularWidth", "pictureEdge"], std3):
  var feelCount = 12
do:
  let card = place(0, dp(64), fill = true)
  elevation(card, 18, elCard)
  roundRect(card, 18, ui.theme.field, smoothCorners)
  text(card.x + dp(16), card.y + dp(12), "Mornings", ui.theme.fieldText, true)
  drawTabular(card.x + dp(16), card.y + dp(12) + FontH + dp(4), "1,280 steps", quietInk(ui.theme.field))
  let pic = rect(card.x + card.w - dp(56), card.y + dp(8), dp(48), dp(48))
  roundRectShaded(pic, 10, color(214, 232, 250), color(252, 252, 255))   # (a pale sky)
  pictureEdge(pic, 10)
  progress(0.42)
  quantity(feelCount, 0, 99)
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Glass, dark", lookGlass, true),
               lookOf("Harmony", lookHarmony), lookOf("Gloss", lookGloss),
               lookOf("Gloss, dark", lookGloss, true)])

example("readable", "Words that read: secondaryText, goodInk, More contrast",
        "Secondary words -- a detail under a title, a date, a count, a hint -- in `secondaryText()`: the text's color moved toward the window only as far as 4.5 to 1 allows, on the window and the fields, in every scheme (0.95); `Theme.gray` is for what can't be used now. Green words in `goodInk()`, readable on the scheme's fields. Small words in `style(size = smallText(0.75))`: never under 10 points on a desktop, 11 with a finger. `moreContrast` -- More contrast in Appearance, and what a Mac's Increase Contrast and iOS's Darker Colors give -- keeps the look and firms it: secondary words at 7 to 1, the edges round fields and cards stronger.",
        360, 200, ["secondaryText", "goodInk"], std3):
  var rdHint = ""
do:
  label("Invoice 1042", bold = true)
  label("Due 12 December -- 3 items", color = secondaryText())
  label("Paid", color = goodInk(), bold = true)
  edit(rdHint, hint = "Search the invoices")
  text(ui.lastRect.x, ui.lastRect.y + ui.lastRect.h + dp(6), "Updated a minute ago", secondaryText(),
       style(size = smallText(0.75)))
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Gloss", lookGloss),
               look("Glass, more contrast", proc () =
                 uiLook = lookGlass
                 ui.theme = GlassLight
                 moreContrast = true,
                 proc () =
                   moreContrast = false
                   uiLook = lookClassic
                   ui.theme = Classic, touch = true),
               lookOf("Harmony, dark", lookHarmony, true), lookOf("Classic", lookClassic)])

example("searchbar", "searchBar",
        "A phone's search bar the width of the window: the search box on its bar, and while it has the keys or text, Cancel beside it (it empties it and lets the keyboard go).",
        360, 60, ["searchBar"], std3):
  var findText = ""
do:
  searchBar(findText, "Search servers")
opts(looks = phoneLooks)

example("actionbar", "actionBar",
        "The bar of a phone screen's actions along the bottom of the window, called before the content: a glyph and a label each, Back at its start; -2 is Back. `signature`: the screen's main action. Gloss: the steel-blue tool bar.",
        360, 110, ["actionBar"], std3):
  discard
do:
  case actionBar([(nfPlus, "New"), (nfShare, "Share"), (nfTrash, "Delete")], back = "Back", signature = 1)
  of -2: discard                # (back)
  of 1: discard                 # (share)
  else: discard
  label "The page's content"
opts(looks = phoneLooks)

example("roundbutton", "roundButton",
        "A small round button with a sign on it, as a phone's lists have them: a green plus to add, a red minus to take away (an editing list's rows), a blue chevron for more about one, an \"i\". Gloss: shining discs with a white ring round them.",
        260, 50, ["roundButton", "RoundKind"], @[ssNormal, ssTouch, ssDark, ssFocused, ssPressed, ssDisabled]):
  discard
do:
  row:
    if roundButton(rkRemove, "Remove the row", enabled = shotEnabled): discard
    aim()
    if roundButton(rkAdd, "Add a row", enabled = shotEnabled): discard
    if roundButton(rkDetail, "More about it", enabled = shotEnabled): discard
    if roundButton(rkInfo, "About", enabled = shotEnabled): discard
opts(looks = phoneLooks, both = true)

example("indexbar", "indexBar",
        "The letters down the side of a long list: touch one, or drag along them, and it returns the one under the finger while it is down, for the list to go to. Too many for its height, every other one shows.",
        200, 300, ["indexBar"], @[ssNormal, ssTouch, ssDark]):
  var contacts = @["Aisha", "Badr", "Fatma", "Hamad", "Khalid", "Maryam", "Salim", "Zainab"]
do:
  var letters: seq[string]
  for c in 'A' .. 'Z': letters.add $c
  row([-1, 0]):
    col:
      for n in contacts: label n
    let at = indexBar(letters, h = 260)
    if at >= 0: discard         # (the list goes to the first name with letters[at])
opts(looks = phoneLooks.sized(220, 330), both = true)

example("messagebubble", "messageBubble",
        "A message of a conversation in a bubble with a tail: the other's on the left in gray, yours on the right -- `bkMineText`, sent as a text message, green --, a time or \"Delivered\" small under it. Gloss: iOS 6's shining bubbles on the window's blue-gray. `typingBubble` (0.99.42): the other side at work, three dots rising in turn, what it is doing beside them.",
        360, 160, ["messageBubble", "BubbleKind", "typingBubble"], @[ssNormal, ssTouch, ssDark]):
  discard
do:
  messageBubble("Are we still on for Thursday?", bkTheirs)
  messageBubble("Yes -- the meeting room at ten.", bkMine, time = "Delivered")
  messageBubble("I'll bring the reports.", bkMineText)
  typingBubble("Typing...")
opts(looks = phoneLooks, both = true)

example("clockface", "clockFace",
        "A clock with hands -- the hour, the minute, a red second hand --, a city under it. Gloss: a world clock of its time, light by day, black by night (`night`); Classic: 3.1's Clock, dots for the minutes.",
        300, 90, ["clockFace"], @[ssNormal, ssTouch, ssDark]):
  discard
do:
  row:
    clockFace(10, 9, 30, label = "Muscat")
    clockFace(22, 41, 12, night = true, label = "Tokyo")
opts(looks = phoneLooks, both = true)

example("appicon", "appIcon",
        "An app to open, as a phone's home screen shows one: a rounded square with a glyph or a picture on it, its name under it, a red badge at its corner. Put them in a `row` for a grid. Classic: Program Manager's, the name chosen while it has the focus.",
        400, 70, ["appIcon"], @[ssNormal, ssTouch, ssDark, ssFocused, ssPressed]):
  discard
do:
  row:
    if appIcon(nfEnvelope, "Mail", tint = color(36, 112, 216), badge = "3"): discard
    aim()
    if appIcon(nfCalendar, "Calendar", tint = color(200, 40, 40)): discard
    if appIcon(nfMusic, "Music", tint = color(240, 120, 20)): discard
    if appIcon(nfCog, "Settings", tint = color(120, 124, 132)): discard
opts(looks = phoneLooks, both = true)

example("slidetoconfirm", "slideToConfirm",
        "A track with a knob to slide to its end before something happens that should not happen by a stray tap: dragged all the way, true once; let go before, it slides back. Enter or Space confirms with the focus. Gloss: a dark track, a light knob with an arrow, the words lit by a shine crossing them.",
        360, 70, ["slideToConfirm"], @[ssNormal, ssTouch, ssDark, ssFocused, ssDisabled]):
  discard
do:
  if slideToConfirm("slide to pay 12.500 OMR", enabled = shotEnabled): discard
  aim()
opts(looks = phoneLooks, both = true)

example("bigbutton", "bigButton",
        "A button as wide as the row and tall for a thumb, for the one thing a screen is for -- Start and Stop, Call, End, Pay -- gray, green, red or blue (`BigTone`). Gloss: its color lit as glass in a dark frame.",
        360, 130, ["bigButton", "BigTone"], @[ssNormal, ssTouch, ssDark, ssFocused, ssPressed, ssDisabled]):
  discard
do:
  row([-1, -1]):
    if bigButton("Start", btGreen, enabled = shotEnabled): discard
    aim()
    if bigButton("Stop", btRed, enabled = shotEnabled): discard
  if bigButton("Lap", enabled = shotEnabled): discard
opts(looks = phoneLooks, both = true)

example("texture", "texture",
        "A surface drawn in code, in every look: linen, lined paper, felt, stitched leather, pinstripes -- a page's background, a notes page, a card table, a cover. `tint` changes its color.",
        420, 140, ["texture", "Texture", "glossPinstripes"], @[ssNormal]):
  discard
do:
  let r = canvas(0, dp(120))
  let w = (r.w - 4 * dp(6)) div 5
  for i, k in [txLinen, txPaper, txFelt, txLeather, txPinstripe]:
    texture(rect(r.x + i * (w + dp(6)), r.y, w, r.h), k,
            tint = if k == txPinstripe: color(197, 204, 212) else: Color())
opts(looks = phoneLooks, both = true)

example("vslider", "vslider",
        "A slider standing up, its highest value at its top: an equalizer's bands, a mixer's channels -- a label under each. Drag the knob or click along it; Up, Down, Page Up, Page Down, Home and End with the focus. Gloss: blue from its foot up to a round knob, as the sliders of then.",
        360, 230, ["vslider"], @[ssNormal, ssTouch, ssDark, ssFocused, ssDisabled]):
  discard
do:
  row:
    for i, name in ["31", "125", "500", "2k", "8k", "16k"]:
      if vslider(eqDemo[i], -12, 12, h = dp(150), label = name, enabled = shotEnabled): discard
      if i == 2: aim()
opts(looks = phoneLooks, both = true)

example("ratingstars", "ratingStars",
        "A rating of 0 to 5 stars (or as many as asked): a tap on a star gives that many, on the one it has again none, a drag follows the finger; Left and Right, the digits, Home and End with the focus. Gloss: stars in the bars' slate blue, the missing ones dots, as the music player of then rated songs.",
        300, 70, ["ratingStars"], @[ssNormal, ssTouch, ssDark, ssFocused, ssDisabled]):
  discard
do:
  if ratingStars(starsDemo, enabled = shotEnabled): discard
  aim()
opts(looks = phoneLooks, both = true)

example("checkrow", "checkRow",
        "A to-do's row: a round check at its start -- a tap on it ticks the task or not (`toggled`; Space with the focus) --, the rest of the row its page (`clicked`; Enter). Ticked, its title is gray. A due date at its end (`detailColor` red when it is late), a flag, a chevron.",
        360, 200, ["checkRow", "TableHit"], @[ssNormal, ssTouch, ssDark, ssFocused]):
  discard
do:
  tableGroup "Reminders":
    for i in 0 ..< todoDemo.len:
      discard checkRow(todoDemo[i][0], todoDemo[i][1], detail = todoDemo[i][2], accessory = taChevron,
                       flagged = i == 1, detailColor = (if i == 2: color(220, 40, 40) else: Color()),
                       key = "todo" & $i)
      if i == 1: aim()
opts(looks = phoneLooks, both = true)

example("editrow", "editRow",
        "A list being edited, as a phone's: a red minus at each row's start -- tapped, it turns up and a Delete button comes at the row's end -- and a grip at its end to drag the row up or down (the others make way). It returns what was done (`RowEdit`: `reDelete`, `reMove` with `index` and `to`); the app changes its list. With the focus, Delete deletes and Alt+Up, Alt+Down move.",
        360, 260, ["editRow", "RowEdit", "RowEditKind"], @[ssNormal, ssTouch, ssDark, ssFocused]):
  discard
do:
  var e: RowEdit
  tableGroup "Up Next":
    for i, t in editDemo:
      let x = editRow(t[0], i, detail = t[1])
      if i == 1: aim()
      if x.kind != reNone: e = x
  case e.kind                         # (the list changed once its rows are drawn, not while they are)
  of reDelete: editDemo.delete(e.index)
  of reMove:
    let t = editDemo[e.index]
    editDemo.delete(e.index)
    editDemo.insert(t, e.to)
  of reNone: discard
opts(looks = phoneLooks, both = true)

example("coverflow", "coverFlow",
        "Covers in a row, the chosen one in the middle facing you, the others turned away to its sides and shining on the floor under them -- the music player's Cover Flow. Drag or flick them along, tap one at a side to bring it to the middle; Left, Right, Home, End with the focus; a tap on the middle one, or Enter, returns it (to open the album). Its title and subtitle under it.",
        560, 300, ["coverFlow"], @[ssNormal, ssTouch]):
  discard
do:
  let tl = ["Morning Tide", "Desert Roads", "Old Harbour", "Night Market", "Mountain Air", "Blue Hours", "Salt Wind"]
  let sub = ["Al Bahr Quartet", "The Wadi Band", "Sohar Strings", "Lantern", "Hajar", "Late Trio", "Coastline"]
  if flowCovers.len == 0:
    for i in 0 ..< tl.len: flowCovers.add demoCover(i)
  discard coverFlow(flowCovers, flowAt, tl, sub, h = dp(260))
  aim()
opts(looks = phoneLooks, both = true)

example("sidemenu", "sideMenu",
        "The app's places in a menu that slides out from the left over the page -- the page dimmed beside it --, as the music apps of 2012 had it: `sideMenuItem`s (an icon, a title, a count, the place shown drawn chosen) under `sideMenuHeader`s. `navBar(title, menu = true)` puts its three lines at the bar's start; Esc, the phone's Back or a tap beside the menu close it. On a tablet the same items sit down the left of the window, always there: `sideMenuItem` outside a `sideMenu`, `sideMenuBack` under them -- (0.99.45) without it Gloss's items take the window's ink. `sideMenuSection(title, open)`: a header with a chevron that folds what is under it (\"Recents ⌄\"). Gloss: the charcoal menu, its headers in lighter bars.",
        320, 420, ["sideMenu", "beginSideMenu", "endSideMenu", "sideMenuItem", "sideMenuHeader", "sideMenuBack",
                   "sideMenuSection"],
        std3):
  var menuShown = true
  var menuPlace = 1
  var optionsShown = true
do:
  let places = [("Home", nfHome), ("Radio", nfWifi), ("Library", nfList), ("Settings", nfCog)]
  if navBar(places[menuPlace][0], menu = true) == npBack: menuShown = true
  label("Your stations, the top ones, a genre's...")
  sideMenu(menuShown, 240):
    sideMenuHeader("Listen")
    for i in 0 .. 2:
      if sideMenuItem(places[i][0], places[i][1], if i == 1: "4" else: "", selected = menuPlace == i):
        menuPlace = i
        menuShown = false
    if sideMenuSection("Options", optionsShown):
      if sideMenuItem("Settings", nfCog, selected = menuPlace == 3):
        menuPlace = 3
        menuShown = false
opts(looks = phoneLooks, settle = 300, reset = proc () = menuShown = true)

example("drawer", "drawer",
        "A panel that slides in from an edge -- `deLeft`, `deRight`, `deTop`, `deBottom` -- over the window, dimmed beside it, `size` pixels wide (or tall): filters, details, settings beside the page. Esc, the phone's Back, a click or a tap beside it close it; `beginDrawer` also takes a title (0.99.35).",
        420, 300, ["drawer", "beginDrawer", "endDrawer", "DrawerEdge"], std3):
  var drawerShown = true
  var shotOnlyOpen = true
do:
  label("The orders, filtered by the panel beside them")
  drawer(drawerShown, deRight, 200):
    heading("Filters", 3)
    checkbox("Paid", shotOnlyOpen)
    discard button("Apply")
opts(settle = 300, reset = proc () = drawerShown = true)

example("navrail", "navRail",
        "A tablet's places down its side: an icon each with its name under it, the place shown on a capsule of the highlight -- what a phone's tab bar is at its foot, on a screen wide enough to keep its height for the page. `badges`: a count, or a dot (\"\u2022\"), on an icon. Up and Down move along it with the focus; Enter or Space chooses. True when the choice changed.",
        360, 300, ["navRail"], std3):
  var railAt = 0
do:
  row([84, -1]):
    navRail(["Home", "Search", "Library", "Settings"], railAt, [nfHome, nfSearch, nfList, nfCog],
            badges = ["", "", "3", "\u2022"])
    col:
      heading(["Home", "Search", "Library", "Settings"][railAt])
      label("The page of the place chosen.")
opts(looks = phoneLooks)

example("postershelf", "posterShelf, logoShelf",
        "Shelves of pictures, as a film or music service lays out its home (`retroui/shelves`): posters the finger slides sideways under their heading -- tall, wide or square, the ten best numbered, a line of how much was watched along each, a gray line under its name, \"See All\" by the heading -- and a row of round logos with their names. Only the posters on the screen are asked for, and the pictures of the next few before they are slid to. The left and right keys go along a shelf, as a TV's remote does (and with `arrowFocus`, on by itself on a TV, the up and down keys go between shelves); a poster with a `shared` key moves to the page it opens (`sharedRect`). A shelf scrolled out of sight is not drawn. `posterRow(title, pictures, key)` is the simplest: a heading over pictures you have and their names.",
        420, 400, ["posterShelf", "posterRow", "logoShelf", "shelfHeading", "shelfPicture", "bigNumeral", "ShelfItem", "ShelfHit", "ShelfShape"], std3):
  let shelfPics = @[samplePicture(80, 120, 0), samplePicture(80, 120, 1), samplePicture(80, 120, 2),
                    samplePicture(80, 120, 3)]
  let filmNames = ["Harbour", "The Dunes", "Night Train", "Salt", "Monsoon", "Old Town"]
do:
  discard posterShelf("Continue Watching", 6, proc (i: int): ShelfItem =
    let pic = if i < 4: shelfPics[i] else: nil       # (nil: still coming)
    ShelfItem(title: filmNames[i], subtitle: $(20 + 7 * i) & " min left", picture: pic,
              progress: 0.2 + 0.12 * float(i)),
    key = "continue", seeAll = true)
  discard posterShelf("Top 10", 6, proc (i: int): ShelfItem =
    ShelfItem(title: filmNames[5 - i], picture: shelfPics[(i + 1) mod 4]),
    key = "top", numbered = true, width = dp(70))
  discard logoShelf([ShelfItem(title: "News"), ShelfItem(title: "Sport", progress: 0.4),
                     ShelfItem(title: "Films", picture: shelfPics[2]), ShelfItem(title: "Music")],
                    "channels", size = dp(48))
opts(looks = phoneLooks)

example("herobanner", "heroBanner",
        "A banner of titles across the page, as a film service's home opens (0.99.4, `retroui/shelves`): one title at a time -- its picture filling it, darker toward its foot under its name, a line and its key --, swiped sideways one title a swipe, on to the next by itself every `everyMs` while nobody touches it, dots under it saying which. The left and right keys with the focus on it go along (a TV's remote); a tap or Enter is `hit`, its key `action`. A picture by its file or web address (`src`) is fetched, decoded at its size and kept by the kit.",
        380, 230, ["heroBanner", "HeroItem", "HeroHit"], std3):
  let heroPics = @[samplePicture(380, 210, 1), samplePicture(380, 210, 2)]
do:
  let b = heroBanner(3, proc (i: int): HeroItem =
    HeroItem(title: ["Harbour", "The Dunes", "Night Train"][i], subtitle: "2026 \u00B7 Drama \u00B7 1 h 52 min",
             picture: (if i < 2: heroPics[i] else: nil), action: "Play"), "home", height = dp(210))
  if b.action >= 0: toast("Playing " & ["Harbour", "The Dunes", "Night Train"][b.action])
opts(looks = phoneLooks)

example("titlecard", "titleCard",
        "A title's card where it is laid out -- inside a `bottomSheet`, as the film services show one when a poster is tapped (0.99.4): its picture across the top, its name, a line of what it is, a few lines of what it is about, and its keys in a row, the first the main one (Enter's). It gives the key pressed.",
        340, 400, ["titleCard", "TitleCard"], std3):
  let cardPic = samplePicture(320, 180, 2)
do:
  discard titleCard(TitleCard(title: "The Dunes", meta: "2026 \u00B7 2 h 4 min \u00B7 13+", picture: cardPic,
                              plot: "Two sisters cross the sands to find the well their father spoke of, " &
                                    "and the town that grew round it while they were away.",
                              actions: @["Play", "My List"]))
opts(looks = phoneLooks)

example("waitfor", "waitFor",
        "Something asked for and not here yet -- a page's list, a guide, a search (0.99.4): pale lines a light passes along where it will be; past `timeoutMs` the words that it is taking long, and Try Again, whose press is `wsRetry` (ask for it again). Nothing once it is `ready`.",
        340, 120, ["waitFor", "WaitState"], std3):
  var guideReady = false
do:
  case waitFor("guide", guideReady, timeoutMs = 15_000, what = "The guide")
  of wsRetry: guideReady = false
  else: discard
opts(looks = phoneLooks, settle = 300)

example("backdropheader", "backdropHeader",
        "A picture across the top of a page -- a film's -- inside its panel: as the page scrolls the picture drifts a third as fast, and its foot fades into the page (`gradientFill`). It gives its rectangle: the poster and the title go on it. Without a picture, its color shaded.",
        380, 300, ["backdropHeader", "gradientFill", "textOutlined"], std3):
  let backPic = samplePicture(380, 200, 1)
do:
  beginPanel(-1, "film-page", plain = true)
  let top = backdropHeader(backPic, dp(170))
  textOutlined(top.x + dp(12), top.y + top.h - dp(44), "Harbour", color(255, 255, 255),
               color(0, 0, 0), style(bold = true, size = 1.6), 1)
  label("2026 \u00B7 Drama \u00B7 1 h 52 min", 0.9)
  label("A town by the sea, a ship that never came in, and the people who waited for it.")
  endPanel()
opts(looks = phoneLooks)

# ======================================================================================================
# Files
# ======================================================================================================

part("Files", """
What a file manager, an Open dialog or a photo app is made of
(`retroui/filewidgets`). Folders are listed on another thread and pictures
decoded there, so a folder of 50,000 files opens at once. The pictures here
show a sample home folder.
""")

example("filelist", "fileList",
        "The items of a `FolderModel` as rows with columns (`fvDetails`), large icons (`fvIcons`, pictures as thumbnails) or tiles. Selecting, sorting, renaming (F2), type-ahead and drag and drop come with it.",
        640, 200, ["fileList", "newFolderModel", "fileIcon"], focus4):
  var folder = newFolderModel(getHomeDir() / "Documents")
do:
  let ev = fileList(folder, fvDetails, height = 180)
  if ev.activated:
    if ev.item.isDir: folder.open(ev.item.path)
    else: discard openFile(ev.item.path)
opts(settle = 400)

example("fileicons", "fileList: large icons",
        "The same list as icons; pictures show as thumbnails, decoded in the background.",
        480, 200, [], std3):
  var pics = newFolderModel(getHomeDir() / "Pictures")
do:
  discard fileList(pics, fvIcons, height = 180)
opts(settle = 800)

example("foldertree", "folderTree",
        "The places of the device (home, documents, drives) and your favorites, each opening into its folders. Files can be dragged onto them.",
        280, 220, ["folderTree"], focus4):
  var treeFolder = getHomeDir() / "Documents"
do:
  let ev = folderTree(treeFolder, [getHomeDir() / "Documents" / "Invoices"], rows = 10)
  if ev.picked: discard
opts(settle = 300)

example("placesview", "placesView",
        "\"This device\": the places and your favorites as tiles with how full their disks are. The folder clicked, else \"\".",
        480, 260, ["placesView"], std3):
  let f = placesView([getHomeDir() / "Documents" / "Invoices"])
  if f.len > 0: discard
opts(settle = 300)

example("filepreview", "filePreview",
        "The details pane: the file the mouse rests on, else the one selected, else the folder -- its picture or the start of its text, its size and dates, Open, Share and Properties.",
        300, 400, ["filePreview"], std3):
  var preview = newFolderModel(getHomeDir() / "Pictures")
  preview.selectAfterLoad([getHomeDir() / "Pictures" / "Beach.png"])
do:
  discard filePreview(preview)
opts(settle = 800)

example("pathbar", "pathBar",
        "The folder as a row of its folders, as in Explorer: click one to go there, the arrow after it for its folders; a click on the empty part turns it into a box to type a path.",
        480, 50, ["pathBar"], @[ssNormal, ssTouch, ssDark, ssHover]):
  discard pathBar("/home/sultan/Documents/Reports/2026")
  aimAt(0.3, 0.5)

example("drivebar", "driveBar",
        "The drive buttons of File Manager: the places, and your favorites.",
        480, 50, ["driveBar"], @[ssNormal, ssTouch, ssDark, ssHover]):
  discard driveBar(getHomeDir(), [getHomeDir() / "Documents"])

example("filepicker", "filePicker",
        "A modern Open and Save dialog (the whole screen on a phone): places, a path bar, the folder, a preview of the file, and for saving a name. `patterns` limits the files shown; `fmFolder` picks a folder.",
        780, 540, ["filePicker", "pickerFolder"], std3):
  var pickOpen = true
  var picked = getHomeDir() / "Pictures"
do:
  if filePicker(pickOpen, picked, fmOpen, ["*.png", "*.jpg"]):
    discard
opts(settle = 800, reset = proc () = pickOpen = true)

example("trashlist", "trashList",
        "The system's trash: what was deleted, from where and when, with Restore, Delete forever and Empty the trash.",
        680, 200, ["trashList", "newTrashList"], std3):
  var trashBin = block:
    var t = newTrashList()
    t.reload()
    t
do:
  let te = trashList(trashBin, height = 180)
  if te.changed: discard
opts(settle = 300)

example("properties", "propertiesDialog",
        "The properties of files and folders: where they are, their size (folders are measured while it is open), dates, permissions, a file's colour tags and its checksums (CRC-32, MD5, SHA-1, SHA-256, SHA-512: `retroui/digest`, worked out on a thread when asked, with a box to compare one pasted).",
        460, 420, ["propertiesDialog"], std3):
  var propsOpen = true
  let budget = listFolder(getHomeDir() / "Documents").filterIt(it.name == "Budget 2026.csv")
do:
  propertiesDialog(propsOpen, budget)
opts(settle = 300, reset = proc () = propsOpen = true)

example("filetags", "Colour tags",
        "The Finder's seven colour tags. `setFileTags` puts them on a file -- kept with it where the system keeps tags (Linux's `user.xdg.tags`, the Finder's own), and in the kit's list, which is all Windows and the phones have --; the file list shows them as dots after a name (and at an icon's corner); `tagPicker` picks them (Properties has it), `tagItems` tags the selection, `taggedFiles` finds the files with one (Retro Files' Go > Tagged).",
        560, 230, ["setFileTags", "fileTags", "taggedFiles", "tagItems", "tagPicker", "tagColor"], std3):
  let tagDir = sampleRoot / "Trip"
  createDir(tagDir)
  for n in ["Tickets.pdf", "Hotel booking.txt", "Packing list.md", "Map.png", "Budget.csv"]:
    writeFile(tagDir / n, n & "\n")
    setLastModificationTime(tagDir / n, fromUnix(1793097000))
  setFileTags(tagDir / "Tickets.pdf", {ftRed, ftOrange})
  setFileTags(tagDir / "Hotel booking.txt", {ftGreen})
  setFileTags(tagDir / "Budget.csv", {ftBlue, ftPurple, ftGray})
  var tagFolder = newFolderModel(tagDir)
  var pickTags = {ftRed, ftOrange}
do:
  discard fileList(tagFolder, fvDetails, height = 150)
  row:
    label "Tags:"
    if tagPicker(pickTags):
      tagFolder.tagItems(tagFolder.selectedPaths, ftRed, ftRed in pickTags)
opts(settle = 400)

example("filegroups", "fileList: groups, a column of your own",
        "The Details view in groups that fold, each under its header -- by kind, date, size or tag (`setGroups`; a click on a header folds it, `foldAllGroups` folds them all or opens them all) --, and a column of the app's own after the others (`extraTitle`, `extra`: a version control's status, as Retro Files' Git column).",
        760, 300, ["setGroups", "foldAllGroups"], std3):
  let groupDir = sampleRoot / "Projects"
  createDir(groupDir)
  for n in ["Budget 2026.xlsx", "Plan.md", "Notes.txt", "Todo.txt", "Logo.png", "Cover.png"]:
    writeFile(groupDir / n, n & "\n")
    setLastModificationTime(groupDir / n, fromUnix(1793097000))
  createDir(groupDir / "Drafts")
  setLastModificationTime(groupDir / "Drafts", fromUnix(1793097000))
  var groupFolder = newFolderModel(groupDir)
  groupFolder.setGroups(grKind)
  groupFolder.extraTitle = "Git"
  groupFolder.extra = proc (f: FileItem): string =
    (if f.name == "Plan.md": "M" elif f.name == "Logo.png": "?" else: "")
  var groupsFolded = false
do:
  discard fileList(groupFolder, fvDetails, height = 240)
  if not groupsFolded and not groupFolder.loading and groupFolder.items.len > 0:
    groupsFolded = true
    groupFolder.folded.incl "PNG Image"
opts(settle = 400)

example("quicklook", "quickLook",
        "Quick Look, as the Finder has it (rustyfiles' DirectLook): Space (`quickLookKey`) opens the current item large over the window -- a picture as big as the window lets it be, the start of a text, a folder measured --; Left and Right go to the one before or after it, the selection following; Space or Esc closes it.",
        640, 460, ["quickLook", "quickLookKey"], std3):
  var qlFolder = newFolderModel(getHomeDir() / "Pictures")
  qlFolder.selectAfterLoad([getHomeDir() / "Pictures" / "Beach.png"])
  var qlOpen = true
do:
  discard fileList(qlFolder, fvDetails)
  if quickLookKey(): qlOpen = not qlOpen
  discard quickLook(qlFolder, qlOpen)
opts(settle = 800, reset = proc () = qlOpen = true)

example("runjob", "runJobDialog",
        "Runs a copy, move, delete or zip job a slice a frame with a progress box, and asks Replace, Keep both or Skip when a name is taken (as in the pictures).",
        480, 240, ["runJobDialog", "newJob"], std3):
  var copyJob = newJob(jkCopy, [getHomeDir() / "Documents" / "Letter.txt"],
                       getHomeDir() / "Documents" / "Projects")
do:
  if copyJob != nil and runJobDialog(copyJob, "Copying"):
    copyJob = nil
opts(settle = 200, reset = proc () =
  copyJob = newJob(jkCopy, [getHomeDir() / "Documents" / "Letter.txt"],
                   getHomeDir() / "Documents" / "Projects"))

example("textfileview", "textFileView, hexFileView",
        "A text file of any size, its lines counted a few milliseconds a frame while the first are shown; and any file as hex, read as it is shown.",
        500, 260, ["textFileView", "hexFileView", "openTextFile", "openHexFile"], std3):
  var letter = openTextFile(getHomeDir() / "Documents" / "Letter.txt")
  var letterHex = openHexFile(getHomeDir() / "Documents" / "Letter.txt")
  var lineSel = 0
  var hexSel = 0
do:
  textFileView(letter, lineSel, height = 110)
  hexFileView(letterHex, hexSel, height = 110)
opts(settle = 200)

example("picturebox", "pictureBox",
        "A picture file as a control: busy dots while it is decoded, an icon if it cannot be.",
        340, 130, ["pictureBox"], std3):
  row:
    pictureBox(getHomeDir() / "Pictures" / "Beach.png", w = 140, h = 100)
    pictureBox(getHomeDir() / "Pictures" / "Sunset.png", w = 140, h = 100)
opts(settle = 600)

example("storagedialog", "storageDialog",
        "On Android, the dialog that asks the user to let the app reach the shared storage (`askStorage`). Draw it every frame with the other dialogs; elsewhere it draws nothing.",
        300, 60, ["storageDialog", "askStorage"], std3):
  storageDialog()
opts(noPicture = "It shows only on Android.")

# ======================================================================================================
# Charts
# ======================================================================================================

part("Charts", """
`chart` draws 21 kinds of business chart from a few lines, or straight from
a CSV table. Every chart has round axis numbers, a legend (click an entry to
hide its series), a tooltip (the mouse, a tap or the arrows), and numbers as
money, shares or 1.2K (`NumFormat`). `exportPng` saves one as a picture.
""")

var chMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun"]
var salesTable = parseCsv("Month,Sales,Costs,Staff,Target,Open,High,Low,Close\n" &
                 "Jan,120,80,5,130,10,14,8,12\nFeb,150,95,6,140,12,15,10,11\n" &
                 "Mar,90,70,4,150,11,13,7,9\nApr,180,100,7,160,9,16,8,15\n" &
                 "May,210,120,8,170,15,19,13,18\nJun,250,130,9,180,18,22,16,17")

proc kindCols(k: ChartKind): seq[string] =
  case k
  of chScatter: @["Sales", "Costs"]
  of chBubble: @["Sales", "Costs", "Staff"]
  of chCandle: @["Open", "High", "Low", "Close"]
  of chBullet: @["Sales", "Target"]
  of chPie, chDonut, chFunnel, chTreemap, chWaterfall, chHistogram, chGauge: @["Sales"]
  of chHeatmap: @["Sales", "Costs", "Target"]
  else: @["Sales", "Costs"]

example("chart", "chart",
        "A chart of series over labels. `ev.clicked` and `ev.index` tell which bar, point or slice was clicked (or picked with Enter).",
        440, 240, ["chart", "series", "lineSeries", "xySeries", "ohlcSeries", "chartColors", "chartPalette"], @[ssNormal, ssTouch, ssDark, ssFocused, ssHover]):
  chart("Sales by month", chBar, chMonths,
        [series("2025", [120.0, 150, 90, 180, 210, 250]),
         series("2026", [140.0, 170, 130, 190, 240, 280])], height = dp(220))
  aimAt(0.77, 0.6)

example("chartcombo", "A combo chart",
        "Bars, and a line on a second axis with its own number format. `ChartOpts` sets the titles, axis names, legend, data labels, ranges, bands and colors.",
        440, 240, ["ChartOpts", "NumFormat"], std3):
  chart(chCombo, chMonths,
        [series("Revenue", [120.0, 150, 90, 180, 210, 250]),
         lineSeries("Margin", [0.21, 0.25, 0.18, 0.27, 0.3, 0.33])],
        ChartOpts(title: "Revenue and margin", format: NumFormat(prefix: "$", suffix: "K"),
                  format2: NumFormat(percent: true), dataLabels: false), height = dp(220))

example("gauge", "gauge",
        "One value on a dial, with a target and bands.",
        260, 200, ["gauge"], std3):
  gauge("Sales vs target", 78, hi = 100, target = 90, format = NumFormat(suffix: "%"),
        height = dp(180))

example("gaugebands", "gauge in bands, rangeBar",
        "A dial in bands of your own, each with its name: the needle at the value, the number and the band it is in under it. The bands take the scheme's state colours by turn unless they name their own; `sweep` gives a band more of the dial than its numbers would. `rangeBar` is the same bands as a bar of cells, a marker over the value's; `bandOf` says which band a value is in.",
        400, 300, ["bandOf", "rangeBar"], std3):
  let air = [Band(upTo: 50, label: "Good"), Band(upTo: 100, label: "Moderate"),
             Band(upTo: 150, label: "Poor"), Band(upTo: 300, label: "Bad", sweep: 30)]
  gauge("Air quality", 72, 0, 300, air, height = dp(200))
  rangeBar(air, 72, 0)

example("simplecharts", "barChart, lineChart, pieChart",
        "The quick ones: a list of numbers as bars, lines or slices, in one call.",
        620, 200, ["barChart", "lineChart", "pieChart"], std3):
  row([-1, -1, -1]):
    barChart([12.0, 18, 9, 22], ["Q1", "Q2", "Q3", "Q4"], title = "Orders")
    lineChart([@[3.0, 5, 4, 7, 6], @[2.0, 3, 5, 4, 6]], ["M", "T", "W", "T", "F"],
              ["Sohar", "Muscat"], title = "Guests")
    pieChart([45.0, 30, 25], ["Rooms", "Food", "Spa"], title = "Revenue")

example("steppedchart", "ChartOpts: stepped lines, a donut's gaps",
        "`stepped`: a line (or an area) as steps, each value held until the next -- a price, a level, a plan. `sliceGap`: the gap between a pie's or a donut's slices, in pixels (0.99.35).",
        520, 200, ["ChartOpts"], std3):
  discard
do:
  row([-1, -1]):
    discard chart(chLine, ["Jan", "Feb", "Mar", "Apr", "May", "Jun"],
                  [series("Rate", [2.0, 2.0, 2.5, 2.5, 3.25, 3.0])],
                  ChartOpts(stepped: true, title: "The rate", legend: laNone))
    discard chart(chDonut, ["Rooms", "Food", "Spa"], [series("Revenue", [45.0, 30, 25])],
                  ChartOpts(sliceGap: 5, title: "Revenue"))

example("chartkinds", "The 21 kinds of chart",
        "Every kind from one CSV table: `chart(title, kind, table, labelColumn, valueColumns)`. `readCsv` reads a file (comma, semicolon or tab; quotes; a BOM); `writeCsv` saves one.",
        960, 1200, ["parseCsv", "readCsv", "writeCsv", "toCsv", "csvLine", "csvField", "tableSeries", "exportPng"], @[ssNormal]):
  adaptive(230):
    for k in ChartKind:
      card($k):
        chart("", k, salesTable, "Month", kindCols(k), height = dp(150))

example("livegraph", "liveGraph",
        "A task manager's graph: the last values, the newest at the right, on a grid that moves with them. Give it a number that grows by one with each new value: the picture is kept and moved a step, only the new part drawn -- a frame costs a copy, however many values (retroui/sysmon reads the numbers).",
        440, 120, ["liveGraph"], std3):
  var lgValues: seq[float]
  for i in 0 ..< 60: lgValues.add 35 + 25 * sin(i.float / 4) + float((i * 37) mod 11)
do:
  liveGraph("guide", lgValues, 60, h = 100, label = "% Utilization", caption = "60 seconds")

example("graphview", "graphView",
        "A graph that lays itself out (`retroui/forcegraph`): nodes push each other away and keep out of each other's room, links pull their ends to a length, a gentle pull to the middle -- it moves until it settles, frames asked for only meanwhile. Dots with their labels, or boxes (`look = nlBox`, a mind map); a node clicked is selected, dragged it stays where it is held while the others make room. `ForceGraph` (`retroui/forcelayout`) is the layout alone: `settle` lays one out with no window (Retro Board's Tidy Up by Arrows).",
        420, 240, ["graphView", "newForceGraph", "addNode", "link", "settle", "step", "reheat", "moveNode", "setRoom"], std3):
  var gvGraph = newForceGraph()
  let gvKit = gvGraph.addNode("kit", "Retro Nim UI", group = 0)
  for app in ["Mail", "Atelier", "Board", "Files", "DNS"]:
    gvGraph.link(gvKit, gvGraph.addNode(app, app, group = 1))
  gvGraph.settle()
  var gvSel = -1
do:
  discard graphView(gvGraph, 200, gvSel)

example("assistant", "assistantPanel",
        "An assistant in any app (`retroui/assistant`): a conversation with your own AI service (`retroui/aichat` -- any OpenAI-compatible one, a local Ollama or LM Studio, or Anthropic's), which does things with the app's tools -- each a Nim proc with its arguments -- and asks first when a tool changes something (Allow, Allow All, Don't). `uiTools` lets it work the app's own controls by their names; `publishTools` offers the app's tools to agents outside it too (`retrokit mcp`). Its words read as Markdown. Each tool it used is one line: the tool's `label` and what it said, cut to a line (`toolLine`); `bubbles = true` shows the messages in a phone's bubbles and the service at work as three dots rising (`typingBubble`, `doingNow`). Anthropic's answers come as they are written (`stream`, `partialAnswer`).",
        400, 330, ["newAiChat", "aiTool", "aiToolLater", "param", "send", "allow", "deny", "uiTools", "commandTool", "publishTools",
                   "toolLine", "doingNow"], std3):
  var asChat = newAiChat(AiSettings(kind: akOpenAi, url: "http://localhost:11434/v1/chat/completions", model: "llama3.1"))
  asChat.messages = @[
    AiMessage(role: arUser, text: "Put a title on it"),
    AiMessage(role: arAssistant, calls: @[AiCall(id: "1", name: "add_text", state: acDone,
              result: "added a type layer, \"Summer Sale\"")]),
    AiMessage(role: arAssistant, text: "I put **Summer Sale** at the top, in Dastkhat Bold."),
    AiMessage(role: arUser, text: "and a red circle behind it?"),
    AiMessage(role: arAssistant, calls: @[AiCall(id: "2", name: "add_shape", state: acAsking,
              args: %*{"kind": "ellipse", "fill": "#d02020", "w": 300, "h": 300})])]
  asChat.state = ciConfirm
do:
  assistantPanel(asChat, height = 300)

example("devicemodel", "aiServiceForm",
        "This device's own model (`retroui/devicemodel`, `retroui/llm`): a model the app runs itself -- BitNet b1.58's ternary weights, Qwen3 -- as one more AI service (`akDevice`): the assistant, a summary, a text made shorter, with nothing sent anywhere. `aiServiceForm` is the AI Connector's form (the kind of service; its address, model and key, or the model on this device), `modelStoreDialog` the window that downloads models when asked (`retroui/modelstore`: the size, the license, Cancel, the checksum checked, Delete), kept outside the app. `retroui/meaning` finds texts by what they mean, with an embedding model.",
        400, 190, ["aiServiceForm", "modelStoreDialog", "deviceModelPicker", "getModel", "loadLlm", "deviceAsk", "openMeaningIndex"], std3):
  # (a model there, as downloaded: its file and the mark its checksum was found right)
  modelsDir = getTempDir() / "retroui-shot-models"
  createDir(modelsDir)
  let qm = storeModel("qwen3-1.7b")
  writeFile(modelPath(qm), "")
  writeFile(modelPath(qm) & ".ok", qm.sha256)
  var dmS = AiSettings(kind: akDevice, url: modelPath(qm))
  var dmOpen = false
do:
  aiServiceForm(dmS, dmOpen)

# ======================================================================================================
# Planning and dashboards
# ======================================================================================================

part("Planning and dashboards", """
What a project, sales or service app shows its work with. They take the
mouse, the keyboard and fingers, and draw only what is in view, so
thousands of tasks or cards stay quick.
""")

example("kpi", "kpiTile, statCard, kpiRow",
        "The numbers of a dashboard: a value with its change (green or red), a target and a sparkline; `kpiRow` wraps them to the width.",
        660, 150, ["kpiTile", "statCard", "kpiRow"], focus4):
  kpiRow:
    kpiTile("Revenue", "OMR 84,120", 0.125, "vs last month",
            trend = [3.0, 4, 3.5, 5, 6, 5.5, 7], target = 0.68)
    kpiTile("Complaints", "12", -0.2, "vs last month", lowerIsBetter = true,
            color = color(219, 68, 55))
    statCard(pxUser, "Guests", "214", "38 arriving today", color(15, 157, 88))

example("kanban", "kanbanBoard",
        "Lanes of cards: drag a card to another lane (a finger: hold, then move), or Ctrl and the arrows; Enter opens it. A lane can have a work limit.",
        640, 260, ["kanbanBoard"], focus4):
  var kanbanLanes = @[
    KanbanLane(title: "To do", cards: @[
      KanbanCard(title: "Price list", detail: "For the new menu", tag: color(219, 68, 55),
                 who: "Sultan Al-Said", due: date(2026, 10, 30)),
      KanbanCard(title: "Staff rota", who: "Amal Z")]),
    KanbanLane(title: "Doing", limit: 2, cards: @[
      KanbanCard(title: "Pool repair", detail: "Pump and filter", tag: color(66, 133, 244))]),
    KanbanLane(title: "Done", cards: @[KanbanCard(title: "Fire drill")])]
  var kanbanSel: KanbanPos = (0, 0)
do:
  kanbanBoard(kanbanLanes, kanbanSel)

example("gantt", "ganttView",
        "Tasks on a day, week or month scale, with weekends and today marked, parts that fold and links between tasks. Drag a bar to move it, its ends to change its dates.",
        680, 200, ["ganttView"], focus4):
  var ganttTasks = @[
    GanttTask(name: "Opening", start: date(2026, 10, 20), finish: date(2026, 11, 12)),
    GanttTask(name: "Kitchen", start: date(2026, 10, 20), finish: date(2026, 10, 28),
              progress: 0.7, level: 1, color: color(219, 68, 55)),
    GanttTask(name: "Rooms", start: date(2026, 10, 25), finish: date(2026, 11, 4),
              progress: 0.3, level: 1, deps: @[1]),
    GanttTask(name: "Soft opening", start: date(2026, 11, 10), finish: date(2026, 11, 10),
              level: 1, milestone: true, deps: @[2])]
  var taskSel = 1
  var ganttScale = gsDay
do:
  ganttView(ganttTasks, taskSel, ganttScale)

example("agenda", "agendaView",
        "Appointments by month, week or day; drag one to move it, its edge to make it longer.",
        600, 330, ["agendaView"], focus4):
  var agendaItems = @[
    Appointment(title: "Audit", day: date(2026, 10, 27), start: 9 * 60, finish: 11 * 60),
    Appointment(title: "Holiday", day: date(2026, 10, 29), allDay: true, color: color(15, 157, 88)),
    Appointment(title: "Review", day: date(2026, 10, 28), start: 14 * 60, finish: 15 * 60 + 30)]
  var agendaDay = date(2026, 10, 27)
  var agendaMode = amMonth
do:
  agendaView(agendaItems, agendaDay, agendaMode)

example("orgchart", "orgChart",
        "Who reports to whom, as boxes and lines; branches fold.",
        560, 240, ["orgChart"], focus4):
  var orgStaff = @[
    OrgNode(name: "Amal Al-Harthy", title: "General manager", parent: -1),
    OrgNode(name: "Badr Al-Kindi", title: "Rooms", parent: 0, color: color(66, 133, 244)),
    OrgNode(name: "Dana Al-Said", title: "Food & beverage", parent: 0, color: color(219, 68, 55)),
    OrgNode(name: "Eid Saleh", title: "Front office", parent: 1),
    OrgNode(name: "Huda Nasser", title: "Restaurant", parent: 2)]
  var orgSel = 0
do:
  orgChart(orgStaff, orgSel)

let eightLooks = @[lookOf("Classic", lookClassic), lookOf("Classic, dark", lookClassic, true),
                     lookOf("Glass", lookGlass), lookOf("Glass, dark", lookGlass, true),
                     lookOf("Gloss", lookGloss), lookOf("Gloss, dark", lookGloss, true),
                     lookOf("Harmony", lookHarmony), lookOf("Harmony, dark", lookHarmony, true)]

example("dashboard", "surfaceCard, ringProgress, statTile, legendDot, meterBar, trendChart, busyBar, noticeCard",
        "A dashboard's parts (0.99.32, `retroui/dashboard`), in every look, light and dark: `surfaceCard` a card as tall as what is in it (a title, `cardTrailing` a control at its end, a tap with `beginSurfaceCard(onTap = true)`); `ringProgress` a ring filled to its value, a second one inside, its number counting up the first time (`countUp`), tapped as a button; `statTile` a tile of one number with a meter; `legendDot` what a color is; `meterBar` a thin bar gliding to its value (and `tableRow(meter = ...)`); `trendChart` the last values on a fixed scale, smooth, its fill fading, gliding left as each value comes (`version`) -- the GPU's shapes, no picture kept; `busyBar` and `spinner` busy with no end known; `noticeCard` something worth knowing, as tall as its words. Parts rise in as their page opens (`risen`), numbers count up (`countUp`), a dot beats (`beat`, `pulse`).",
        620, 560, ["surfaceCard", "ringProgress", "statTile", "legendDot", "meterBar", "trendChart",
                   "busyBar", "noticeCard", "countUp", "countUpAt", "beat", "pulse", "risen",
                   "beginRisen", "endRisen", "beginSurfaceCard", "endSurfaceCard", "cardTitleRow",
                   "cardTrailing", "cardFace", "drawMeter", "tableRadius", "restingMs", "liveMs"], std3):
  var dashTrend = @[52.0, 55, 54, 58, 61, 60, 63, 62, 66, 64, 63, 65]
do:
  row([-1, -1]):
    surfaceCard("Memory"):
      cardTrailing: pill("Busy", warnColor())
      discard ringProgress(63, 0, 100, size = dp(120), inner = 20, caption = "in use", name = "Memory in use")
      row([-1, -1]):
        legendDot(accentColor(), "Memory", "5.1 GB of 8 GB")
        legendDot(warnColor(), "Swap", "0.4 GB of 2 GB")
    col:
      row([-1, -1]):
        statTile("Available", "2.9 GB", 0.36, goodColor())
        statTile("Cached", "1.2 GB", 0.15, infoColor())
      surfaceCard("The last minute"):
        trendChart(dashTrend, 0, 100, h = dp(64), points = dashTrend.len, name = "Memory over the last minute")
      meterBar(0.72, name = "Storage")
      busyBar(name = "Making swap")
  noticeCard(nfShield, "No app can add swap without root",
             "Turning swap on is the kernel's swapon call; Android gives it to root alone.", bkWarning)
opts(looks = eightLooks, settle = 900)

example("floatcard", "floatCard: a card over the page, the page in use",
        "A card that floats over the page while the page stays in use (0.99.42): a chat beside the app's work, a queue, a tool's panel. Nothing is dimmed and nothing closes it but the app -- Esc and Back stay the page's --; a press, the pointer or a finger's drag on it are its own, never the page's under it; the page beside it works as ever. `floatCard(open, h, key)` rises from the window's foot as a sheet does; `floatCard(open, rect, key)` stands at a place of yours. Under it, `beginFloating(r)` and `endFloating()` float anything of your own so.",
        420, 260, ["floatCard", "beginFloatCard", "beginFloatCardAt", "endFloatCard"], std3):
  var floatOpen = true
do:
  label "The page: its controls in use beside the card"
  row:
    discard button("Refresh")
    discard checkbox("Show the chat", floatOpen)
  for i in 0 ..< 3: label "Night " & $(i + 24) & " December: 41.000"
  floatCard(floatOpen, rect(dp(200), dp(90), dp(200), dp(150)), "shot"):
    label("Ask", bold = true)
    messageBubble("How do I stand this weekend?", bkMine)
    typingBubble("Reading the rates...")

example("shellparts", "sidebar, sortableList, commandPalette, peekWindow",
        "A browser's parts (0.99.32, `retroui/shellparts`), in every look, light and dark: `sidebar` a pane that folds away, takes the width it is dragged to and swipes between its pages (`sidebarSwipe`); `sortableList` rows in sections and folders dragged into another order, a close button on the row under the pointer; `commandPalette` one field finding tabs, history and commands together, ranked; `peekWindow` a window over the page, made whole or dismissed. Two panes with a bar between them are `split`.",
        620, 300, ["sidebar", "sortableList", "commandPalette", "peekWindow", "sidebarSwipe",
                   "beginSidebar", "endSidebar", "sidebarRect", "beginPeek", "endPeek"], std3):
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
do:
  row([0, -1]):
    sidebar(shellOpen, shellW):
      discard sortableList(shellRows, shellSel, closable = true)
      sidebarSwipe(shellPage, 2)
    surfaceCard("The page"):
      paragraph("What the chosen tab shows. Drag a row to reorder it; drop it under an open folder to put it in.")
opts(looks = eightLooks)

# ======================================================================================================
# Maps and 3D
# ======================================================================================================

part("Maps and 3D")

example("mapview", "mapView",
        "A world map with values by country (colored), markers and routes; it pans, zooms (the wheel, a pinch) and says which country is under the mouse. The map is built in: no tiles, no network.",
        600, 320, ["mapView", "cityMarker", "fitTo", "zoomTo", "resetView", "countryName", "countryCode", "latLonOf"], @[ssNormal, ssTouch, ssDark, ssHover]):
  var worldMap = MapState()
do:
  mapView(worldMap, height = dp(300),
          values = [("OM", 120.0), ("AE", 340.0), ("SA", 510.0), ("IN", 800.0),
                    ("GB", 380.0), ("US", 950.0)],
          markers = [cityMarker("Muscat", size = 6), cityMarker("London")],
          routes = [MapRoute(fromLat: 23.59, fromLon: 58.41, toLat: 51.51, toLon: -0.13)],
          legendTitle = "Sales")
  aimAt(0.24, 0.5)

example("regionmap", "regionShapes: a country's regions",
        "A country's regions in place of the world (0.99.43): `MapState(shapes: regionShapes(\"OM\"))` -- its governorates, states or provinces from Natural Earth (public domain), built in only for the countries the app names, a few KB each. The same values (names or ISO 3166-2 codes), markers and zoom as the world's; `chosen` draws the ones the app has chosen, several at once -- a click gives the region, `toggleChosen` chooses it. With the focus the arrows go from region to region, Enter or Space chooses, Esc lets go; a screen reader reads each by name and value. `showPart(m, wpGcc, alone = true)` shows a part of the world -- the Gulf, the Middle East, Europe (`partCountries`) --, the rest faint; `mapShapes` reads such shapes from bytes of the app's own.",
        600, 320, ["regionShapes", "mapShapes", "toggleChosen", "showPart", "partCountries", "shapesRings"], @[ssNormal, ssDark]):
  var omanMap = MapState(shapes: regionShapes("OM"))
  var omanChosen = @["OM-MA"]
do:
  let ev = mapView(omanMap, height = dp(300), chosen = omanChosen,
                   values = [("Muscat", 120.0), ("Dhofar", 40.0), ("Al Batinah North", 80.0)],
                   legendTitle = "Guests")
  if ev.clicked and ev.code.len > 0: toggleChosen(omanChosen, ev.code)

example("landmap", "landTiles: a map with no network",
        "Natural Earth's countries (public domain) cut into tiles by the kit (0.99.44): land, sea, coasts, borders and the countries' names, to the street, with no service and no network -- `tileMap`'s zoom, its buttons and scale, markers and shapes over it. `landTiles(\"OM\")` draws the countries it names at 1:10m, their coasts to about a kilometre, built in only for those (a few KB each); the rest of the world at 1:50m. `landStyle(dark = true)` for the night; `landSource` takes outlines of the app's own (`coastFiles`' form). A service's tiles kept for when there is no network: `keepArea` (a dense screen's with `dense = tileDense()`), and `keepProgress` -- the tiles still to come, kept, missing and failed, and why.",
        600, 320, ["landTiles", "landSource", "landStyle", "coastFiles", "keepProgress", "tileDense"],
        @[ssNormal, ssDark]):
  var gulf = TileMapState(lat: 24.1, lon: 57.3, zoom: 6.6)
do:
  tileMap(gulf, landTiles("OM", dark = themeIsDark(ui.theme)), height = 300,
          markers = [MapMarker(lat: 24.3643, lon: 56.7468, label: "Sohar"),
                     MapMarker(lat: 23.5880, lon: 58.3829, label: "Muscat")])
opts(settle = 1500)

var
  modelScene = Scene3()
  modelCam = camera3()
  barsScene = bars3d(@[@[12.0, 18, 9, 22], @[8.0, 14, 16, 11]], ["North", "South"],
                ["Q1", "Q2", "Q3", "Q4"], showValues = true)
  barsCam = camera3(yaw = 30, pitch = 28)
block:
  var b = box(1.2, 0.6, 0.8, color(0, 0, 160), name = "Base")
  b.edges = true
  discard modelScene.add b
  var sp = sphere(0.45, color(200, 0, 0), name = "Ball")
  sp.pos = vec3(0, 0.75, 0)
  discard modelScene.add sp
  modelScene.addGrid(4, 8, -0.3)
  fitView(modelScene, modelCam)
  fitView(barsScene, barsCam)

block:
  # a vector map of a coast of our own, as a folder of tiles (no network)
  var w: MvtWriter
  w.addFeature("water", mgPolygon, [@[(0, 0), (4096, 0), (4096, 1500), (2600, 1900), (1500, 2500),
                                      (0, 2300), (0, 0)]])
  w.addFeature("landuse", mgPolygon, [@[(2600, 2600), (3500, 2600), (3500, 3400), (2600, 3400), (2600, 2600)]],
               {"class": "park"})
  w.addFeature("transportation", mgLine, [@[(0, 3000), (1800, 2800), (4096, 3200)]], {"class": "motorway"})
  w.addFeature("transportation", mgLine, [@[(1200, 2600), (1300, 4096)], @[(2200, 2200), (2400, 4096)]],
               {"class": "primary"})
  w.addFeature("place", mgPoint, [@[(1500, 2900)]], {"class": "city", "name": "Muscat"})
  w.addFeature("place", mgPoint, [@[(3300, 3700)]], {"class": "town", "name": "Seeb"})
  w.addFeature("transportation_name", mgLine, [@[(0, 3000), (1800, 2800), (4096, 3200)]], {"name": "Route 1"})
  # (the tile of zoom 12 where Muscat is: the guide shows it larger)
  let tiles = sampleRoot / "tiles"
  createDir(tiles / "12" / "2712")
  writeFile(tiles / "12" / "2712" / "1771.pbf", w.toMvt())

example("tilemap", "tileMap",
        "A street map from any map service (OpenStreetMap, Google, Azure Maps, Mapbox, HERE, MapTiler, Esri, TomTom, Stadia, AMap, Tencent, Tianditu) or maps of your own (PMTiles, MBTiles, a folder; vector tiles drawn by the kit): dragged, zoomed with the wheel, fingers, keys and its buttons, with markers, lines, areas, circles and routes over it. Places and routes come from `retroui/geo`. The picture is a vector tile of the guide's own.",
        600, 320, ["tileMap", "fitBounds", "fitPoints", "centerOn", "metersPerPixel", "mapPointOf",
                   "routeShape", "geoJsonShapes", "keepArea", "tilesIn", "loadingTiles", "clearTileCache",
                   "osmTiles", "openTopoMap", "cartoTiles", "googleTiles", "azureTiles", "mapboxTiles",
                   "mapboxVector", "hereTiles", "mapTilerTiles", "mapTilerVector", "protomapsVector",
                   "esriTiles", "tomTomTiles", "stadiaTiles", "amapTiles", "tencentTiles", "tiandituTiles",
                   "pmtilesSource", "mbtilesSource", "folderSource", "tileJsonSource", "mapKitPage",
                   "googleMapsPage", "tileUrl", "quadkey"], @[ssNormal, ssTouch, ssDark]):
  var coast = TileMapState(lat: 23.59341, lon: 58.40332, zoom: 13.25)
  let coastTiles = folderSource(sampleRoot / "tiles", "pbf", maxZoom = 12, attribution = "The guide's own map")
do:
  tileMap(coast, coastTiles, height = 300,
          markers = [MapMarker(lat: 23.59046, lon: 58.38512, label: "Office")],
          shapes = [MapShape(kind: msLine, points: @[(23.59046, 58.38512), (23.59636, 58.42804)], label: "Delivery")])
opts(settle = 1500)

example("view3d", "view3d",
        "A 3D view of meshes and models (OBJ, STL): boxes, spheres, cylinders, cones and planes, a grid and axes. Drag to turn it, the wheel to zoom.",
        380, 260, ["view3d", "box", "sphere", "cylinder", "cone", "plane", "loadModel", "addGrid", "addAxes", "addShadow", "fitView", "camera3", "material3", "render3d"], focus4):
  view3d(modelScene, modelCam, height = 240)

example("model3d", "Models: parts and clips",
        "A model's parts are nodes the app finds by name and moves, turns, hides and tints; its clips play. Models come from Blender and every 3D tool as glTF (`loadGltf` in `retroui/gltf`; a `.blend` through Blender: `loadScene`, or once with `retrokit model`), or are made in code. The picture is a car made in code, its door's clip half played.",
        380, 260, ["play", "stop", "isPlaying", "animate", "seekAnimation", "animationNames", "nodeNames",
                   "setVisible", "tint", "turnNode", "moveNode", "recolor", "findNode", "newNode", "addNode",
                   "loadGltf", "loadScene", "toGlb", "view3dOnGpu", "view3dPicture"], @[ssNormal, ssDark]):
  var car3d = carScene()
  var car3dCam = camera3(yaw = 35, pitch = 18)
  fitView(car3d, car3dCam)
  car3d.seekAnimation("DoorOpen", 0.6)
do:
  view3d(car3d, car3dCam, height = 240)

example("bars3d", "bars3d",
        "A 3D bar chart, shown in a `view3d`.",
        380, 260, ["bars3d"], @[ssNormal, ssDark]):
  view3d(barsScene, barsCam, height = 240)

# ======================================================================================================
# HTML, Markdown and rich text
# ======================================================================================================

part("HTML, Markdown and rich text", """
`htmlView` draws a safe subset of HTML and CSS itself: no browser engine, no
scripts. `webView` shows a web page with the system's own browser engine
when you choose it (`engine = weSystem`, or `RETRO_WEB=system`): WebView2 on
Windows, WKWebView on macOS and iOS, WebKitGTK on Linux and BSD, and always
in an Android app its WebView. Its scripts run and talk to your app. With
the kit's own engine local pages are drawn by the kit and a page on the web
gets a button that opens it in the browser.
""")

example("htmlview", "htmlView, htmlBlock",
        "HTML: headings, paragraphs, bold, colors, tables, lists, pictures and links (reported when clicked). `htmlBlock` is the same without its own scroll bar, as a part of a page. Text is chosen with the mouse -- dragged over, a word by a double click, Ctrl+C and Ctrl+A -- and with a finger: held on a word, then the handles at its ends dragged; a right click or a long press has Copy, Select all and Share (0.99.43). `htmlBlock(..., selectable = true)` does the same, one block's selection at a time in a page. What is chosen is the app's to use (0.99.46): `selected` when it changed, `selection` its text, and `menu = [\"Reply with quote\", \"Search\"]` puts the app's own items first in that menu, `picked` the one chosen; the menu opens over the words, never on them.",
        420, 230, ["htmlView", "htmlBlock", "htmlSelection", "htmlToMarkdown"], focus4):
  htmlView("<h3>Sales <u>report</u></h3><p>Up <b>12%</b>, costs " &
           "<span style=\"color:#c00\">down</span>, <mark>new store</mark> open.</p>" &
           "<table><tr><th>Month</th><th align=right>Sales</th></tr>" &
           "<tr><td>August</td><td align=right>1,020</td></tr>" &
           "<tr><td>September</td><td align=right>980</td></tr></table>" &
           "<ul><li>North<li>South</ul>", height = 210)

example("webview", "webView, webRun, webPost",
        "A web page in the window. With the system's engine (`engine = weSystem`; the default in an Android app) the page is the system's browser placed over the widget: scripts, forms, video, its own Back and Forward. Its scripts talk to the app: `retro.post(text)` in the page comes in `messages`, `webPost` sends a `retro` event to the page, `webRun` runs a script and its answer comes in `results`. `webAllow` keeps it to the hosts you trust, `webZoom` sizes it, `webMute` and `webAutoplay` take its sound away (its frames' too) and let its media play without a tap (`ready` says a page has loaded), `webFocus` gives its page the keyboard (a TV remote's arrows then move in it), `webStartScript` puts a script of yours in every page before its own (an ad blocker), `webBlockList` keeps the engine from fetching an ad blocker's list (`kept` counts it), `webScrollBars` draws the page's scroll bars as the kit's own beside it, `webClearData` clears the cookies and caches. `registerWebEngine` (0.99.18) adds an engine of your own -- a package's CEF, WPE WebKit --, `webView(engineName = \"name\")` picks it. On Android the page lies under the app's picture (0.99.3): its place left clear, the app's menus and dialogs are drawn over the live page; `under = true` puts it under the app's drawing, the app's own controls on it. `inFrame = true` (0.99.19) draws the page in the app's frame: the engine renders it off the screen (WebKitGTK on Linux) or under the app's picture (Android 8 and later), and the kit draws its pictures as its own -- under glass, clipped by a panel that scrolls, moved by an animation --, the presses, the wheel, the typing over it given to it; on macOS and Windows with `webFramesBySnapshot = true` (0.99.20) by the system's snapshots of it, about ten a second; where the engine cannot, the page is shown as without it. `fullscreen` says the engine shows a video of the page full screen; `webSnapshot` is the page's last picture (`webSnapshotNow` asks for one). `webEvents` (0.99.52) says what happened in a page not drawn now, a tab behind the one shown; `webVideoAlone` leaves the page's video alone in it, for a small window of the app's. The app's own pages call its procs: `webHandle` (or `webBind`, typed, in `retroui/webbind`) answers `retro.call(name, ...args)`, `webEmit` and `webBroadcast` send events (`retro.on`), `webTrust` lets another site's pages call too. A browser (0.99.32): `webSuspend` lets a page go and keeps its history and place (drawn again, or `webRestore`, it wakes), `webLetGo` (0.99.51) lets every page go that is not in sight and the engine its memory (`webPagesHeld` counts those awake), `webFind` finds in it (`findCurrent` of `findTotal`), `windows` the new windows it asked for, `menu` a long press or a right click in it, `favicon` and `security`; `webRules` allows, blocks or sends elsewhere each request, `webInject` puts scripts and styles in each site's pages, `webUserAgent`, `webDesktopMode`, `webForceDark` and `webProfile` are a page's own settings (`webSetting`), kept and sent before its first `webView` too, `webDefaultAgent` what the system's engine calls itself (0.99.61); `webCapabilities` says what the engine here has, `webAvailable()` (0.99.38) whether a page can be shown at all (an engine, or Android's system view); `useWebEngine` picks the engine of every page (a package's: `retro_geckoview`'s GeckoView), whose news `webInfoState` reads. The picture is the kit's own engine (the system's view is drawn by the system, not here).",
        420, 220, ["webView", "webAvailable", "webGoBack", "webCanGoBack", "webGoForward", "webReload", "webStop", "webRun",
                   "webPost", "webAllow", "webZoom", "webMute", "webAutoplay", "webFocus", "webClose", "webPermit", "webPrint",
                   "webStartScript", "webBlockList", "webScrollBars", "webClearData", "registerWebEngine", "webEngineNames", "webAppFolder", "webAppUrl",
                   "webSnapshot", "webSnapshotNow", "webHandle", "webEmit", "webBroadcast",
                   "webTrust", "useWebEngine", "webSuspend", "webRestore", "webSuspended", "webLetGo", "webPagesHeld", "webFind", "webFindClear",
                   "webSetting", "webUserAgent", "webDesktopMode", "webForceDark", "webProfile", "webDefaultAgent", "webRules",
                   "webInject", "webCapabilities", "webInfoState", "webAppKeys", "webAppKeysText", "webEvents", "webVideoAlone"], std3):
  let ev = webView("html:<title>Order 1042</title><h3>Order 1042</h3>" &
                   "<p>Ready to <b>ship</b> on Sunday.</p><ul><li>12 chairs<li>2 tables</ul>",
                   height = dp(150), key = "order", engine = weSystem)
  row([70, 70, -1]):
    if button("&Back", enabled = ev.canGoBack): webGoBack("order")
    if button("&Ask"): webRun("order", "document.title")
    label ev.title                # (an answer of webRun: ev.results)

example("markdownview", "markdownView, markdown",
        "Markdown: headings, emphasis, code, lists, task lists (a click ticks them: `toggleTask`), tables, quotes and links -- right to left where they are in Arabic. Screen readers read its words (`mdPlainText`). A link to a heading of the page (\"#the-heading\", as GitHub names headings) glides there; another link is returned, for the app to follow -- `markdownJump(key, anchor)` shows a heading of the page next drawn (a link from another page): the kit's own site (`examples/site.nim`) is pages read so.",
        420, 230, ["markdownView", "markdown", "mdPlainText", "markdownJump"], focus4):
  markdownView("# Notes\n\nSome **bold**, *italic* and `code`.\n\n" &
               "- [x] Invoices sent\n- [ ] Stock count\n\n" &
               "| Item | Qty |\n|---|--:|\n| Paper | 10 |\n| Ink | 2 |\n", height = 210)

example("mermaid", "mermaid: diagrams in Markdown",
        "A fenced block of a Markdown text in `mermaid` is drawn as its diagram (0.99.38), and `mermaid(src)` draws one in the layout: flowcharts (`graph`, `flowchart`: boxes, round, stadiums, circles, diamonds, hexagons, databases; links plain, dotted, thick, with words; subgraphs), sequence diagrams (participants, actors, messages, notes, `loop`, `alt`, `opt`, `par`, `autonumber`), pies and Gantt charts (sections, tasks done, active, critical, milestones, `after`); (0.99.39) state, class and entity diagrams (below). Laid out once and kept; the colours are the theme's when drawn. A diagram too wide is drawn smaller; a text it cannot read shows as code. `layoutMermaid` and `drawMermaid` draw one where the app wants it.",
        420, 230, ["mermaid", "mermaidKind", "layoutMermaid", "drawMermaid", "MermaidKind", "MermaidDiagram"], @[ssNormal, ssDark]):
  mermaid("""graph LR
  A[Order] --> B{Paid?}
  B -->|yes| C([Ship])
  B -.->|no| D[Remind]
  D --> B""", back = ui.theme.window, ink = ui.theme.text)

example("mermaidclass", "mermaid: state, class and entity diagrams",
        "(0.99.39) `stateDiagram` (`[*]` a start or an end, links with words, a state with states in it, `<<choice>>`, `<<fork>>`, `<<join>>`), `classDiagram` (classes with their fields and methods, `<<interface>>`, generics; relations `<|--`, `*--`, `o--`, `-->`, `..>`, `..|>` with numbers at their ends and words) and `erDiagram` (entities and their attributes; relations `||--o{` with each end's crow's feet as numbers, `..` dashed), laid out in layers as flowcharts are. Mind maps, timelines and the rest show as code.",
        420, 250, ["mermaid"], @[ssNormal, ssDark]):
  mermaid("""classDiagram
  direction LR
  Shape <|-- Circle
  Shape "1" o-- "*" Point : corners
  class Shape {
    <<interface>>
    +area() float
  }
  class Circle {
    +float radius
    +area() float
  }
  Point : +int x
  Point : +int y""", back = ui.theme.window, ink = ui.theme.text)

example("richedit", "richEdit, richToolbar",
        "A rich text editor (bold, italic, colors, sizes, lists, quotes, links, alignment) with its tool bar; it reads and writes HTML (`richFromHtml`, `toHtml`) and checks spelling where the system can. From `retroui/richedit`.",
        640, 280, ["richEdit", "richToolbar", "richFromHtml", "richDoc", "toHtml", "toPlainText"], focus4):
  var letterDoc = richFromHtml("<p>Dear <b>Maryam</b>,</p><p>The new <i>price list</i> is " &
                               "<span style=\"color:#c00000\">ready</span>:</p>" &
                               "<ul><li>Rooms</li><li>Food</li></ul><p>Sultan</p>")
do:
  richToolbar(letterDoc)
  richEdit(letterDoc, height = 180)

# ======================================================================================================
# Canvas and reports
# ======================================================================================================

part("Canvas and reports")

example("viewframe", "beginView, endView, viewBand, viewBar",
        "(0.99.49) The frame of a control of your own whose content runs to its edges -- rows, a page, a map --, as a table and a tree have it: 3.1's sunken frame in Classic; in the newer looks round corners and a hairline, cut in the color of what it is on, over whatever you drew. `beginView(r, back)` draws the face, `viewBand(v, part, color)` a band of it that touches the edge (a header, a gutter), `endView(v)` the corners. Its scroll bar is within that frame: `scrollBarFor(..., viewBar(r), ..., paint = not glassLook())` moves it, `scrollBarPaint` draws it over the face; the rows are `barRoom()` narrower.",
        300, 138, ["beginView", "endView", "viewBand", "viewBar", "scrollBarPaint", "gfx.unmirrored"], std3):
  let rooms = ["101  Sea view", "102  Garden", "103  Suite", "104  Family", "105  Twin", "106  Sea view"]
  var roomsY = 0
do:
  let r = canvas(0, 118)
  let id = idOf(roomsY, "rooms")
  let (hdr, rowH, late) = (24, 21, glassLook())
  let view = r.h - 2 - hdr
  let maxY = max(0, rooms.len * rowH - view)
  let lane = viewBar(r, before = (if late: hdr else: 0))
  scrollBarFor(id + 9, id, lane, true, roomsY, maxY, view - rowH, rowH, paint = not late)
  scrollWheel(id, roomsY, maxY, r, 3 * rowH)
  scrollTick(id, roomsY, maxY)
  let v = beginView(rect(r.x, r.y, r.w - (if late: 0 else: barRoom()), r.h), ui.theme.field)
  if late: scrollBarPaint(id + 9, lane, true, roomsY, maxY, view - rowH)
  let head = rect(v.r.x + 1, r.y + 1, v.r.w - 2, hdr)
  viewBand(v, head, mixColor(ui.theme.field, ui.theme.fieldText, 0.08))
  text(head.x + 10, head.y + 4, "Rooms", ui.theme.fieldText, true)
  pushClip(rect(head.x, head.y + hdr, head.w - (if late: barRoom() else: 0), view))
  for i, name in rooms:
    text(head.x + 10, head.y + hdr + 3 + i * rowH - roomsY, name, ui.theme.fieldText)
  popClip()
  endView(v)
opts(looks = @[lookOf("Glass", lookGlass), lookOf("Harmony, dark", lookHarmony, true), lookOf("Lumen", lookLumen)], both = true)

example("canvas", "canvas: your own drawing",
        "Room for your own drawing: draw into the rectangle it returns with `fill`, `box`, `line`, `text`, `image`, `drawBitmap`, and the smooth `disc`, `ring`, `roundRect`, `polygon`, `thickLine`, `pieSlice`.",
        320, 140, ["canvas", "gfx.fill", "gfx.box", "gfx.line", "gfx.disc", "gfx.roundRect", "gfx.roundRectShaded", "gfx.roundFrame", "gfx.textCells", "gfx.drawBitmap", "gfx.readScreenPixel", "gfx.screenPixelRead"], std3):
  let r = canvas(280, 110)
  fill(r, color(255, 255, 240))
  box(r, ui.theme.frame)
  roundRect(rect(r.x + 12, r.y + 12, 100, 40), 8, color(0, 0, 128))
  text(r.x + 26, r.y + 24, "Drawn", color(255, 255, 255), true)
  disc(float(r.x + 180), float(r.y + 55), 30, color(200, 0, 0))
  line(r.x + 12, r.y + 90, r.x + 268, r.y + 70, color(0, 128, 0))

example("ninepatch", "ninePatch: a picture stretched by its middle",
        "A picture drawn to any size with its corners kept as they are and its edges and middle stretched (`neStretch`) or tiled (`neTile`): a chat bubble, a game's panel, a control in the user's own art. `ninePatchOf(pics, insets)` -- the insets in the 1x picture's pixels, a 2x and 3x picture beside it drawn at those scales -- or `ninePatchOf(png9)` for Android's .9.png (its black guides read, its padding with them: `ninePadding`). A gray picture drawn in a color (`tint`); `fill = false` leaves the middle out (a frame round what the app draws). On the GPU all its parts are one draw.",
        360, 150, ["ninePatch", "ninePatchOf", "ninePadding", "NinePatch", "NineInsets", "NineEdge"], std3):
  var bubble: NinePatch
  block:
    # (a small bubble of 24 x 24: its 8-pixel corners rounded, its middle plain)
    var b = newBitmap(24, 24)
    for y in 0 ..< 24:
      for x in 0 ..< 24:
        let dx = max(0, max(8 - x, x - 15))
        let dy = max(0, max(8 - y, y - 15))
        if dx * dx + dy * dy <= 64: b.px[y * 24 + x] = 0xFFB0B0B0'u32
    b.changed()
    bubble = ninePatchOf([b], (8, 8, 8, 8), (10, 6, 10, 6))
do:
  let r = place(320, 52)
  ninePatch(bubble, r, tint = color(10, 132, 255))
  let inner = ninePadding(bubble, r)
  text(inner.x, inner.y, "Stretched to any width", color(255, 255, 255))
  let r2 = place(180, 44)
  ninePatch(bubble, r2, tint = ui.theme.face, edge = neTile)
  let in2 = ninePadding(bubble, r2)
  text(in2.x, in2.y, "Its edges tiled", ui.theme.text)

example("canvas2d", "canvas2d (the HTML5 Canvas 2D API)",
        "The whole HTML5 Canvas 2D API in Nim: paths, curves, gradients, patterns, shadows, text, pictures, transforms and compositing, as on the web. `newCanvas2D` draws off screen (`toBitmap`, `savePng`).",
        380, 230, ["canvas2d", "canvas2dWith", "beginCanvas2D", "newCanvas2D"], std3):
  canvas2d(ctx, 360, 210):
    let sky = ctx.createLinearGradient(0, 0, 0, 210)
    sky.addColorStop(0, "#000080")
    sky.addColorStop(1, "#1084d0")
    ctx.fillStyle = sky
    ctx.fillRect(0, 0, 360, 210)
    ctx.fillStyle = "#2e7d32"
    ctx.beginPath()
    ctx.moveTo(0, 210)
    ctx.bezierCurveTo(110, 100, 220, 220, 360, 130)
    ctx.lineTo(360, 210)
    ctx.closePath()
    ctx.fill()
    ctx.shadowColor = "rgba(0, 0, 0, 0.5)"
    ctx.shadowBlur = 8
    ctx.shadowOffsetX = 4
    ctx.shadowOffsetY = 4
    ctx.fillStyle = "gold"
    ctx.beginPath()
    ctx.arc(270, 60, 34, 0, 2 * PI)
    ctx.fill()
    ctx.shadowColor = "transparent"
    ctx.font = "bold 20px sans-serif"
    ctx.fillStyle = "white"
    ctx.fillText("Retro canvas", 16, 34)

example("canvas2dpainter", "circle, ellipseRect, createBoxGradient, drawBoxShadow, newPath2D(svg)",
        "What Qt's Canvas Painter has beyond the browser's canvas: `drawBoxShadow(x, y, w, h, radius, blur, color)` a card's soft shadow drawn at once -- no pixels blurred --, `createBoxGradient(x, y, w, h, radius, feather)` a rounded rectangle's soft edge (a glow, a panel's light), `circle` and `ellipseRect` in a path, and `newPath2D(d)` a path from SVG path data, as the browser's `new Path2D(d)`.",
        380, 200, ["circle", "ellipseRect", "createBoxGradient", "drawBoxShadow", "addSvgPath"], std3):
  canvas2d(ctx, 360, 180):
    ctx.fillStyle = "#eef1f6"
    ctx.fillRect(0, 0, 360, 180)
    ctx.drawBoxShadow(24, 30, 140, 110, 14, 18, "rgba(20, 30, 60, 0.45)", offsetY = 8)
    ctx.fillStyle = "white"
    ctx.beginPath()
    ctx.roundRect(24, 30, 140, 110, 14)
    ctx.fill()
    let glow = ctx.createBoxGradient(200, 40, 130, 90, 20, 36)
    glow.addColorStop(0, "#ff8a3d")
    glow.addColorStop(1, "rgba(255, 138, 61, 0)")
    ctx.fillStyle = glow
    ctx.fillRect(170, 10, 190, 160)
    ctx.fillStyle = "#1f6feb"
    ctx.beginPath()
    ctx.circle(70, 85, 26)
    ctx.ellipseRect(102, 66, 46, 38)
    ctx.fill()
    ctx.fillStyle = "white"
    ctx.fill(newPath2D("M246 70 l20 20 l40 -40 l10 10 l-50 50 l-30 -30 z"))

example("pathmotion", "pathPoints, pointAlong, alongPath, morphPath",
        "A path to move along and shapes made into others (0.99.34): `pointAlong(path, t)` the place `t` of the way along a path by its length and the way it goes there (`angle`), `alongPath(path, ms)` a thing going along it in time (`motion.alongPath` for points of your own), `morphPath(a, b, t)` the shape `t` of the way from one path to another, `pathPoints` a path as lines of points.",
        380, 200, ["pathPoints", "pointAlong", "alongPath", "morphPath"], std3):
  canvas2d(ctx, 360, 180):
    let road = newPath2D("M 20 150 C 90 10, 200 10, 240 100 S 320 170, 340 40")
    ctx.strokeStyle = "#8a94a6"
    ctx.lineWidth = 3
    ctx.stroke(road)
    for k in 0 .. 4:
      let p = pointAlong(road, k / 4)
      ctx.fillStyle = "#1f6feb"
      ctx.beginPath()
      ctx.circle(p.x, p.y, 5)
      ctx.fill()
    let at = pointAlong(road, 0.6)
    ctx.save()
    ctx.translate(at.x, at.y)
    ctx.rotate(at.angle)
    ctx.fillStyle = "#d9480f"
    ctx.fill(newPath2D("M 12 0 L -8 -8 L -4 0 L -8 8 Z"))
    ctx.restore()
    let square = newPath2D("M 40 20 h 60 v 60 h -60 Z")
    let star = newPath2D("M 70 14 L 80 40 L 106 42 L 86 58 L 92 84 L 70 70 L 48 84 L 54 58 L 34 42 L 60 40 Z")
    ctx.fillStyle = "rgba(46, 125, 50, 0.85)"
    ctx.fill(morphPath(square, star, 0.5))

const shotTemplate = """
<header><span>Gulf Print House</span><span>Quote {{number}}</span></header>
<footer><span></span><span>Page {page} of {pages}</span></footer>
<h1>Quote {{number}}</h1><p>For <b>{{customer}}</b>:</p>
<table><thead><tr><th width="60%">Item</th><th align="right">Qty</th><th align="right">Amount</th></tr></thead>
<tbody>{{#lines}}<tr><td>{{name}}</td><td>{{qty}}</td><td>{{amount|n3}}</td></tr>{{/lines}}</tbody>
<tfoot><tr><td colspan="2" align="right">Total (OMR)</td><td>{{total|n3}}</td></tr></tfoot></table>"""


example("canvaslayer", "A canvas's still layer: layer",
        "A part of the canvas that changes seldom -- a background, a dial's face -- drawn once into a picture of its own and put back one to one each frame (a copy, not a drawing again: `drawImage` of a picture one to one on whole pixels is copied straight in, fast at any size); its block runs again only when `version` changes. What moves is drawn after it: a frame costs what moves.",
        380, 150, ["layer", "layerCanvas", "putLayer"], std3):
  var faceVersion = 1
  var needle = 0.6
do:
  canvas2d(ctx, 360, 130):
    ctx.layer("face", faceVersion, back):
      back.fillStyle = "#14161a"
      back.fillRect(0, 0, 360, 130)
      back.strokeStyle = "#8a8f98"
      back.lineWidth = 2
      for i in 0 .. 10:
        back.beginPath()
        back.moveTo(30 + float(i) * 30, 100)
        back.lineTo(30 + float(i) * 30, if i mod 5 == 0: 70.0 else: 84.0)
        back.stroke()
    ctx.fillStyle = "#ff5c46"
    ctx.fillRect(30 + needle * 300 - 2, 40, 4, 64)

example("turned", "drawBitmapTurned",
        "A picture drawn turned and scaled: `drawBitmapTurned(b, cx, cy, w, h, angle, alpha)` -- its middle at `cx`, `cy`, `w` x `h` logical pixels, turned `angle` radians, `alpha` of it showing --, smooth at any size and angle with soft edges, drawn by the GPU where it draws the window: a record that spins, a needle, a picture growing as it opens.",
        320, 130, ["drawBitmapTurned"], std3):
  let disc8 = block:
    var b = newBitmap(64, 64)
    for y in 0 ..< 64:
      for x in 0 ..< 64:
        let d = sqrt(float((x - 32) * (x - 32) + (y - 32) * (y - 32)))
        b.px[y * 64 + x] = if d > 31: 0'u32 elif d < 6: 0xFFE8E2D0'u32
                           elif x < 32: 0xFF202226'u32 else: 0xFF3A3D44'u32
    b
do:
  let r = place(0, dp(110))
  for i in 0 .. 2:
    drawBitmapTurned(disc8, float(r.x + dp(60) + i * dp(100)), float(r.y + r.h div 2),
                     float(dp(50 + i * 15)), float(dp(50 + i * 15)), float(i) * 0.7)

example("mesh", "drawBitmapMesh",
        "A picture drawn over a mesh (0.99.31): `drawBitmapMesh(b, cols, rows, pos, tex, tints)` -- a grid of `cols` x `rows` cells whose corners are `pos`, each cell two triangles of the picture --, so it bends, curls, wraps round a cylinder or leans in perspective as the points do; each corner's tint mixed across the cells (a shade where it bends away). One draw on the GPU, the same pixels on the CPU. `pictureOnGpu(body)` (0.99.52) makes the picture from the app's own drawing, by the GPU and held by it alone: a page that curls as it turns; `area` a part of the window, `scale` a smaller size, a quarter of the memory at 0.5, `gpuKeep(b)` one made ahead that stays undrawn (0.99.61).",
        340, 140, ["drawBitmapMesh", "pictureOnGpu", "gpuHolds", "gpuLetGo", "gpuKeep", "gpuKept", "gpuPictureBytes"], std3):
  let strip8 = block:
    var b = newBitmap(96, 64)
    for y in 0 ..< 64:
      for x in 0 ..< 96:
        let band = (x div 12 + y div 16) mod 2
        b.px[y * 96 + x] = if band == 0: 0xFF3A6EA5'u32 else: 0xFFE8D27A'u32
    b
do:
  let r = place(0, dp(120))
  var pos: seq[(float, float)]
  var tints: seq[uint32]
  let cx = float(r.x + r.w div 2)
  for j in 0 .. 1:
    for i in 0 .. 12:
      let a = (i / 12 - 0.5) * PI * 0.8           # (round a cylinder: its sides further, darker)
      pos.add (cx + sin(a) * float(dp(150)), float(r.y + dp(10) + j * dp(96)) + (1 - cos(a)) * float(dp(14)) * float(1 - 2 * j))
      let k = uint32(255 - int(abs(i / 12 - 0.5) * 260))
      tints.add 0xFF000000'u32 or k shl 16 or k shl 8 or k
  drawBitmapMesh(strip8, 12, 1, pos, tints = tints)

example("marquee", "marqueeText, marquee, drawBitmapRound, tinted",
        "A line that glides when it doesn't fit: `marqueeText(r, text)` -- still when it fits; when it doesn't, it glides left (`speed` pixels a second), round and round with a gap, resting at its start (`pause` ms), asking for its own frames only while it can be seen. `marquee(text)` is one in the layout. `drawBitmapRound(b, cx, cy, r, angle)` draws a picture cut into a disc -- its middle filling it, the edge soft -- turned: made once for the picture and its size, then only drawn (a record's label, a round avatar). `tinted(icon, color)` makes an icon one color: a picture on a styled button is drawn so.",
        340, 120, ["marqueeText", "marquee", "drawBitmapRound", "tinted"], std3):
  let swatch8 = block:
    var b = newBitmap(48, 48)
    for y in 0 ..< 48:
      for x in 0 ..< 48:
        b.px[y * 48 + x] = 0xFF000000'u32 or (uint32(x * 4 + 40) shl 16) or (uint32(y * 3 + 60) shl 8) or 0x90'u32
    b
do:
  let r = place(0, dp(96))
  drawBitmapRound(swatch8, float(r.x + dp(48)), float(r.y + dp(48)), float(dp(44)), angle = 0.4)
  marqueeText(rect(r.x + dp(110), r.y + dp(20), dp(180), lineHeight()), "Ruwi to Mutrah Corniche, the 7:40 train",
              key = "guide")
  marqueeText(rect(r.x + dp(110), r.y + dp(52), dp(180), lineHeight()), "Fits: still", key = "guide2")

example("offscreen", "pictureOf, offscreen",
        "What some drawing would put in `r` -- kit controls laid out there, text, shapes -- made into a picture of its own instead of shown: controls inside a picture of your own, an effect over them, a canvas's still layer. Where nothing is drawn it is clear (or `back`). Controls in it take the pointer and the keys at `r` as usual: draw the picture where they are.",
        360, 90, ["pictureOf", "offscreen"], std3):
  discard
do:
  let r = place(0, dp(70))
  let half = rect(r.x, r.y, r.w div 2, r.h)
  let pic = offscreen(half):
    pushFrame(rect(half.x + dp(8), half.y + dp(8), half.w - dp(16), 0))
    discard button("Inside a picture")
    discard popFrame()
  drawBitmapTurned(pic, float(r.x + r.w * 3 div 4), float(r.y + r.h div 2), float(half.w) * 0.8,
                   float(half.h) * 0.8, -0.12, 220)

example("reportview", "reportView (an HTML template: PDF, printing)",
        "Reports, invoices and lists laid out on pages, from an HTML template and data or from Nim code; shown on a gray desk with page buttons and zoom, saved as PDF or PNG, or printed.",
        520, 380, ["reportView", "reportViewPage", "reportFromHtml", "renderTemplate", "report.newReport", "report.header", "report.footer", "report.newTable", "report.addRow", "report.addTotals", "report.savePdf", "report.savePng", "report.printReport", "report.printPdf"], focus4):
  let shotReport = reportFromHtml(renderTemplate(shotTemplate, %*{"number": "Q-118",
    "customer": "Al Noor Trading", "total": 268.5,
    "lines": [{"name": "Business cards", "qty": 2, "amount": 25.0},
              {"name": "Letterheads", "qty": 3, "amount": 76.5},
              {"name": "Roll-up banner", "qty": 1, "amount": 167.0}]}))
do:
  reportView(shotReport, height = 360)

example("pdfview", "pdfView",
        "A PDF file's pages one under another, each drawn at the size it is shown; the wheel, the scroll bars and a finger move along, Ctrl and the wheel zoom. Call `addPdfPreviews()` once at the start: it teaches the toolkit to draw PDF pages (and the file controls to show them). `pdfPreview` gives a file's first page as a picture. From `retroui/pdfview`.",
        440, 320, ["pdfView", "openPdfView", "addPdfPreviews", "pdfPreview"], focus4):
  addPdfPreviews()
  var quotePdf = openPdfView(getHomeDir() / "Documents" / "Quote Q-118.pdf")
do:
  pdfView(quotePdf, height = 300)
opts(settle = 600)

example("qrcode", "QR codes",
        "`qrEncode` makes the QR code of a text, `qrBitmap` its picture, to draw with `drawBitmap` (or put in a report). From `retroui/qrcode`.",
        240, 160, ["qrBitmap", "qrEncode"], std3):
  let qr = qrBitmap(qrEncode("https://www.foxoman.net"), scale = 4)
do:
  drawBitmap(canvas(qr.w, qr.h), qr)
  label "www.foxoman.net"

# ======================================================================================================
# Feeds, games and animation
# ======================================================================================================

part("Feeds, games and animation", """
A list of thousands of rows of any height is a `feed`: only the rows near the
screen run, each measured once, the one at the top kept in place while rows
above it change size. Pictures in it come with `picture` -- decoded in the
background at the size drawn, kept under a budget. `memo` keeps a part of the
window that did not change. `animate`, `animateChanges` and `keyframes` move
things, `lottie` plays After Effects' animations, and `retroui/game` has a
game's screen, its steps, sprites and controllers (0.97).
""")

const shotLottie = """{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"layers":[
 {"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,"ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},
  "s":{"a":0,"k":[100,100]},"r":{"a":0,"k":20},"o":{"a":0,"k":100}},
  "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[50,50]},"r":{"a":0,"k":10}},
   {"ty":"gf","o":{"a":0,"k":100},"r":1,"t":1,"s":{"a":0,"k":[-25,0]},"e":{"a":0,"k":[25,0]},
    "g":{"p":2,"k":{"a":0,"k":[0,1,0.4,0.2,1,0.3,0.2,0.9]}}}]},
 {"ty":4,"ind":2,"ip":0,"op":60,"st":0,"sr":1,"ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},
  "s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
  "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[86,86]}},
   {"ty":"st","c":{"a":0,"k":[0.2,0.5,0.9,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":4},"lc":2,"lj":2}]}]}"""
let shotLottieAnim = loadLottie(shotLottie)

example("feed", "feed: thousands of rows",
        "Rows of any height -- posts, messages, a store's items -- of which only those near the screen run, each measured once and kept; the first on the screen stays put while the rows above it change size; pull to refresh, more near the end, its loading, empty and error states; `scrollTo`, `scrollBy`, `inserted`, `removed`. On a phone, a row a finger taps is at least 44 points tall.",
        320, 220, ["feed.feed", "feed.Feed", "feed.scrollTo", "feed.scrollBy", "feed.inserted", "feed.removed"], std3):
  var shotFeed: Feed
do:
  for i in feed(5000, shotFeed, height = 200):
    label ["Amal", "Badr", "Huda"][i mod 3] & " · " & $(i + 1) & "m", bold = true
    paragraph(if i mod 2 == 0: "The sea was calm this morning." else: "Three photos from the trip, and the boats coming in at noon.")

example("picture", "picture: photos for lists",
        "A picture from a file or a web address, decoded in the background at the size it is drawn, kept under `pictureBudget` (the least recently drawn let go), a shimmer while it comes; scrolled past before its turn, it is never decoded. `dark` is a dark scheme's own picture, `fit` covers or contains, `round` a disc. `listVideo` plays the video most in view in a feed, the others a still.",
        320, 150, ["picture.picture", "picture.PictureFit", "picture.pictureBudget", "picture.listVideo", "picture.listVideoPlaying", "modern.shimmer"], std3):
  let shotPhoto = sampleRoot / "photo.jpg"
  if not fileExists(shotPhoto):
    createDir(sampleRoot)
    writeFile(shotPhoto, encodeJpeg(samplePicture(360, 240, 3), 85))
do:
  row:
    picture(shotPhoto, w = dp(180), h = dp(120))
    shimmer(place(100, 120))
opts(settle = 40)

example("memo", "memo: a part kept",
        "A part of the window whose code runs again only when `inputs` change -- or the pointer or a key is in it --, drawn from what it kept in between, its controls' ids the same: a dashboard's still half, a long form beside a spinner.",
        320, 110, ["core.memo", "core.memosReplayed"], std3):
  var shotTotal = 12
do:
  memo("summary", shotTotal):
    label "Orders today: " & $shotTotal, bold = true
    label "Kept: drawn again only when the total changes"
  spinner()

example("animate", "animate, animateChanges, keyframes",
        "`animate(target, how)` takes a number, a color or a box where it is sent -- a spring (`springBouncy`) or a timed curve (`ease(300, cvBack)`); `animateChanges(how): body` makes every control in it glide when the layout moves it (a row added above, a list sorted), each known by its `withId`; `keyframes` plays a line of values (a hop, a pulse). With less movement asked, each is at its end at once.",
        320, 120, ["motion.animate", "motion.Animation", "motion.ease", "motion.animateChanges", "motion.keyframes", "motion.keyframeValue"], std3):
  var shotOn = true
do:
  fill(place(240, 24), animate(if shotOn: color(40, 140, 90) else: color(200, 60, 60), ease(200)))
  animateChanges(springSmooth):
    for t in ["Milk", "Bread", "Eggs"]:
      withId(t): label t
  label "A hop: " & $int(keyframes([(0, 0.0), (300, -24.0), (600, 0.0)], playing = false))

example("lottie", "lottie: After Effects' animations",
        "A Lottie animation -- After Effects' through Bodymovin, LottieFiles' -- played in the layout, drawn crisp at any size: shape layers, gradients, precompositions, parents, eased and held keyframes, masks, track mattes and trim paths. `readLottie` reads a file, `drawLottie` draws a frame on a canvas; with less movement asked, a still frame.",
        200, 140, ["lottie.lottie", "lottie.readLottie", "lottie.loadLottie", "lottie.drawLottie", "lottie.Lottie", "lottie.durationMs"], std3):
  discard
do:
  lottie(shotLottieAnim, 120, 120, playing = false)

example("sprites", "game: sprites, a game's screen",
        "`gameScreen(w, h)` is a game's own pixels made as big as whole pixels allow; `gameSteps()` its logic 60 times a second whatever the display; `held`, `pressed` and `pad()` the keys and game controllers; `drawSprites` a sheet's frames -- turned, mirrored, tinted, faded, by depth -- in one batch; `drawTiles`, `moveBy`, `Particles`, `follow`.",
        320, 190, ["game.gameScreen", "game.gameSteps", "game.Sprite", "game.spriteSheet", "game.drawSprites", "game.drawTiles", "game.pad", "game.held", "game.moveBy", "game.burst"], std3):
  let shotSheet = block:
    let b = newBitmap(32, 16)
    for y in 0 ..< 16:
      for x in 0 ..< 32:
        let dx = float(x mod 16) - 7.5
        let dy = float(y) - 7.5
        if dx * dx + dy * dy < 49: b.px[y * 32 + x] = if x < 16: 0xFFF0C040'u32 else: 0xFF50A0F0'u32
    changed(b)
    spriteSheet(b, 16, 16)
do:
  discard gameScreen(80, 45, color(16, 20, 36))
  drawSprites(shotSheet, [Sprite(x: 10, y: 15), Sprite(x: 32, y: 10, frame: 1, angle: 0.5),
                          Sprite(x: 54, y: 18, tint: color(255, 120, 120, 255))])

# ======================================================================================================
# Sound and video
# ======================================================================================================

part("Sound and video", """
`playSound` plays a WAV file or its bytes, `tone` and `beep` make a sound
of their own, and `uiSound` plays the system's sounds for a message or an
error. They have no picture.
""")


example("codesread", "qrRead, barcodeRead, barcodeBitmap, scannerView",
        "Codes read from a picture: `qrRead` the QR codes in it (turned, in perspective, a little damaged: mended by their error correction), `barcodeRead` barcodes -- EAN-13, UPC-A, EAN-8, Code 128, Code 39 -- across it, down it or upside down (`retroui/barcode`, which makes them too: `barcodeBitmap`). `scannerView` (`retroui/scanner`) is the camera with a guide, reading both a few times a second on a worker and handing back each code once.",
        320, 130, ["qrRead", "qrDecodeModules", "barcodeRead", "barcodeBitmap", "barcodeModules", "scannerView"], std3):
  let ean = barcodeBitmap(bcEan13, "4006381333931", module = 2, height = 60)
  let eanRead = "Read: " & barcodeRead(ean)[0].text    # (read once: not every frame)
do:
  drawBitmap(canvas(ean.w, ean.h), ean)
  label eanRead

example("animation", "animation (animated GIFs)",
        "The frames of `loadGif` played round and round, each for its delay. The app wakes only when the next frame is due.",
        300, 70, ["animation", "loadGif", "openAnimated", "playSound", "tone", "beep", "uiSound"], std3):
  let gifFrames = loadGif(readFile("examples/assets/pattern.gif"))
do:
  row:
    animation(gifFrames, height = 48)
    label "An animated GIF"

example("videoview", "videoView",
        "A video with play, pause, a position bar and the time: a file or a web address (HLS where the system plays it), played by the system's own player and drawn by the kit in the window -- Media Foundation on Windows, AVFoundation on macOS and iOS, GStreamer on Linux, Android's VideoView. Space plays and pauses. `videoFullScreen(key, true)` gives it the whole screen: on Android the phone turned on its side, the system's bars out of the way. On Android the player lies under the app's picture (0.99.3): shown over the app's drawing its place is left clear and the app's menus and dialogs are drawn over it, it stays playing; `under = true` puts it under the drawing -- a caption, a play button, a fade of the app's drawn on it -- the same player, going from one to the other. A stream's own `headers` (User-Agent, Referer) go with each request; `preloadVideo` opens one ahead, paused and unseen; `videoTracks`, `chooseVideoTrack`, `setVideoText` and `videoCue` -- its sounds and subtitles, and the subtitles' words now -- where the system's player says (AVFoundation on macOS and iOS; on Android `retro_exoplayer`'s `streamView`) (0.99.4).",
        420, 280, ["videoView", "closeVideo", "videoPlayersOpen", "videoFullScreen", "preloadVideo", "videoTracks", "chooseVideoTrack",
                   "setVideoText", "videoCue", "VideoTrack"], std3):
  let movie = getHomeDir() / "Videos" / "Harbour.avi"
do:
  videoView(movie, height = dp(260))
opts(settle = 1200)

example("cameraview", "cameraView",
        "The camera's live picture in the window, drawn by the kit under its menus and dialogs, through the system's own API (Video4Linux, Media Foundation, AVFoundation, Camera2; getUserMedia in a web page): photos, videos of it, and sound recorded from the microphone. On an Android phone the picture stands up as the phone is held, a photo is the sensor's whole size, two fingers zoom and a tap focuses; `cameraCaps` says what the camera lets the app set.",
        420, 300, ["cameraView", "cameras", "cameraPhoto", "cameraRecord", "cameraStop", "cameraFrame",
                   "cameraClose", "cameraCaps", "cameraZoom", "cameraFlash", "cameraFocus",
                   "cameraExposure", "cameraStream", "cameraStreamError", "cameraPictures", "recordSound", "stopRecordingSound", "recordingSound",
                   "soundLevel"], std3):
  let cam = cameraView(height = dp(240))
  row:
    if button("&Photo"): cameraPhoto("", "photo.jpg")
    if button(if cam.recording: "&Stop" else: "&Record"):
      if cam.recording: cameraStop() else: cameraRecord("", "clip.mp4")
opts(noPicture = "The picture is the camera's.")

example("nowplaying", "setNowPlaying, mediaKeys",
        "What the app plays, shown where the system shows it -- the lock screen, the notification shade, the taskbar's media flyout, the menu bar's Now Playing, the desktop's media applet, the browser's media hub -- and what the user presses there and on media keys, handed to the app (MPRIS, the System Media Transport Controls, MPNowPlayingInfoCenter, a MediaSession, the browser's Media Session). Call it every frame: the system is told only what changed.",
        420, 80, ["setNowPlaying", "endNowPlaying", "mediaKeys"], std3):
  setNowPlaying(NowPlaying(title: "Morning bell", artist: "Retro", playing: true,
                           positionMs: 12_000, durationMs: 95_000, canNext: true))
  for k in mediaKeys():
    if k.key == mkPlayPause: discard
opts(noPicture = "The system draws it, outside the app.")


example("othersessions", "mediaSessions: what the other apps play",
        "The media sessions of the other apps -- a music app, a podcast, a video in a browser -- each with what plays (`title`, `artist`, `album`), where it is, whether it plays and the buttons it takes: `pressSession(s, mkPlayPause)` presses one, `pressSessionAction` one of its own (a like, a shuffle), `sessionArt` gives its picture's bytes (from an address, or the notification's, when the session gives none). Its own volume: `volume`, `volumeMax`, `setSessionVolume`; the playing app's icon: `sessionAppIcon`; its own buttons' icons: `sessionActionIcon`; the app brought up: `openSessionApp`; where it is between reads: `sessionPositionNow` (from its `speed` and `readAt`). The packages with a notification -- a launcher's dots -- `notifiedPackages` (the same access). Android: the user gives the app \"Notification access\" (`canSeeSessions`, `askToSeeSessions`; `retroapk --media-sessions`, added by itself); Linux and BSD: the MPRIS players on the session bus. Ask once a second: a position goes on by itself while it plays.",
        420, 80, ["mediaSessions", "MediaSession", "canSeeSessions", "askToSeeSessions", "sessionArt",
                  "pressSession", "pressSessionAction", "sessionPositionNow", "sessionAppIcon",
                  "sessionActionIcon", "openSessionApp", "setSessionVolume", "notifiedPackages"], std3):
  for s in mediaSessions():
    if s.playing and s.canPause: pressSession(s, mkPause)
    discard sessionPositionNow(s)
opts(noPicture = "The other apps draw them; the app reads them.")

example("audioview", "audioView",
        "A sound file or a web address to play: its name (or `title`), play and pause, a position bar and the time (MP3, AAC, OGG, FLAC, WAV where the system plays them), at any `speed` (0.5 to 3, a voice keeping its pitch). `seekVideo` and `playVideo` move and start it from the app -- where a podcast was left, the media keys. It plays on when the app stops drawing it, and on Android and iOS with the app in the background.",
        420, 140, ["audioView", "seekVideo", "playVideo", "closeVideo"], std3):
  let song = getHomeDir() / "Music" / "Morning bell.ogg"
do:
  audioView(song, height = 120, speed = 1.5, title = "Morning bell")
opts(settle = 600)

example("audioplayer", "audioPlayer",
        "A sound played with nothing drawn, for an app that draws its own player (a music app's Now Playing): called every frame for what plays, it returns where it is -- playing, `ended` in the frame it ended, the position, the length, why it cannot play. `playVideo`, `seekVideo` and `closeVideo` take its `key`; a new path for the same key plays the next song. `setPlayerVolume` sets its volume (a fade, a song's ReplayGain); `setPlayerEqualizer` its 10 bands (`EqualizerBands`, dB), where `playerEqualizer()` says there is one (Android, GStreamer). It plays on in the background as `audioView` does; with `setNowPlaying` and `mediaKeys` the lock screen shows it and works it. `musicAccess` and `askMusicAccess`: an Android app asks the user for the music on the phone; `musicFolders`: where music is kept. Each file's title, artist, album, cover and length: `retroui/audiotags`.",
        420, 60, ["audioPlayer", "setPlayerVolume", "setPlayerEqualizer", "playerEqualizer", "EqualizerBands",
                  "musicAccess", "askMusicAccess", "musicFolders"], @[ssNormal]):
  discard
do:
  let ev = audioPlayer(getHomeDir() / "Music" / "Morning bell.ogg", "music")
  setPlayerVolume("music", 0.8)
  setPlayerEqualizer("music", [4.0, 3, 0, 0, 0, 0, 0, 2, 3, 4])
  label(if ev.playing: "playing" else: "paused")
opts(noPicture = "It draws nothing: the app draws its player -- Retro Music's Now Playing (`examples/music/local.nim`).")

# ======================================================================================================
# The system's features
# ======================================================================================================

part("The system's features", """
`retroui/system` asks each system for its own notifications, share sheet,
place, voice, haptics and more, with the same calls everywhere -- Linux,
Windows, macOS, Android, iOS and a web page. Nothing waits on the system
(an answer that comes later is asked again next frame), and "not here" is
an answer (false, `psNone`, -1), never an error: the app offers what it
can instead. [docs/system.md](system.md) has what each call does on each
system and what an app declares for it (Android permissions, Info.plist,
https).
""")

example("speedlog", "speedLog: how the app runs, in one text to send",
        "`speedLog()` (`retroui/speedlog`): Record, use the app, Stop, then Copy or Share one text -- the device and how it draws, the memory as it went, each page's frames at rest, with a finger down and gliding, each touch, the kit's calls into the system (how many a second), the allocations, and FINDINGS in plain words (SLOW, STUTTERS, GOOD). `speedLogNote(line)` puts the app's own lines in it -- at its top, or as it records with the second; `startSpeedLog`, `stopSpeedLog` and `speedLogText` make a control of the app's own; `speedLogGesture` opens the log's control over any page (two fingers held still two seconds, or Ctrl+Alt+Shift+L).",
        420, 60, ["speedLog", "startSpeedLog", "stopSpeedLog", "speedLogText", "speedLogRecording",
                  "speedLogNote", "speedLogGesture"], std3):
  speedLog()

example("notify", "notify, share, haptic",
        "Tell the user outside the window (`notify`: the system's notification; `setBadge`: the count on the app's icon), offer something to other apps (`share`: a share sheet, a share menu, Web Share), a tap felt (`haptic`), a buzz (`vibrate`). False where the system has none: the example falls back to a toast and the clipboard.",
        420, 70, ["notify", "clearNotification", "setBadge", "share", "haptic", "vibrate", "requestAttention"], std3):
  row:
    if button("&Notify"):
      if not notify("Order 1042", "Ready at the counter", tag = "orders"):
        toast("Order 1042 is ready")
    if button("&Share"):
      if not share(text = "Order 1042", url = "https://example.com/o/1042"):
        putClipboardText("https://example.com/o/1042")
    if button("&Tap"): haptic(hSuccess)
    if button("&Attention"): requestAttention()


example("systemall", "systemHas, systemAllowed, askSystem",
        "Two questions before a feature of the system is offered (0.99.47, `retroui/systemall`: all of the system in one import). `systemHas(sfShare)`: is it here? -- a button is shown only where it does something. `systemAllowed(spCamera)`: may I? -- `paYes`, `paAsk` (not asked yet: `askSystem(spCamera)` shows the system's own question, once), `paNo` (only the system's settings change it: `openSettings(\"app\")`), `paNone` (no such thing here). Ask as the person presses what needs it, never at the start.",
        380, 120, ["systemHas", "systemAllowed", "askSystem", "systemFeatures", "SystemFeature", "SystemPart",
                   "iconProgress"], std3):
  if systemHas(sfNotify): label "This system shows notifications."
  form 0:
    field "The camera:":
      case systemAllowed(spCamera)
      of paYes: statusPill "Allowed", stGood
      of paNone: statusPill "Not here", stNeutral
      of paNo: (if link("Refused: open the settings"): discard openSettings("app"))
      of paAsk: (if link("Ask"): askSystem(spCamera))
  row:
    label "On the app's icon:"
    if button("42 %"): iconProgress(0.42)
    if button("Done"): iconProgress(-1)

example("device", "takeLink, askUnlock, motion, pictureInPicture, the store",
        "The device past the window (`retroui/device`): `takeLink` the link that opened the app (`retroapk --links:myapp`, `retroios --links`), `singleInstance` one copy at a time on desktops (another hands it what it was opened with), `registerLinks` on Linux and Windows; `askUnlock` and `unlockAnswer` the system's fingerprint, face or PIN sheet; `motion`, `shaken` and `glassTilt` the motion sensors; `pictureInPicture` (`retroapk --pip`); `dragToApps` and `droppedFromApps` drag and drop with the app beside it; `storeStart`, `storeProducts`, `storeBuy`, `storeEvent`, `storeFinish`, `storeOwned` purchases (Google Play's billing library the app brings, StoreKit). examples/androidapis.nim tries each.",
        380, 90, ["takeLink", "singleInstance", "registerLinks", "askUnlock", "unlockAnswer", "canUnlock",
                  "startMotion", "motion", "shaken", "glassTilt", "pictureInPicture", "inPictureInPicture",
                  "dragToApps", "droppedFromApps", "storeStart", "storeProducts", "storeBuy", "storeEvent",
                  "storeFinish", "storeOwned"], std3):
  if button("Show the &Secret"): discard askUnlock("To show the secret")
  if unlockAnswer() == laOk: label "The secret: 42"
opts(noPicture = "The sheets are the system's own: a fingerprint, a face, the PIN; the rest has no picture.")

example("appstate", "keepState, restoreState, NIF, persistent collections",
        "An app's state kept across its ends (`retroui/appstate`): `restoreState(name, default)` at the start, `keepState(name, v)` in the frame -- written as NIF when the app goes to the background or ends, so a phone that ended it meanwhile brings the user back where they were. `toNif`, `fromNif`, `saveNif`, `loadNif` (`retroui/nif`) write and read any value as NIF, Nim's own format. `PVec`, `PMap`, `PSet`, `Rope`, `PBox` (`retroui/persist`): collections whose versions share what they didn't change -- undo steps, last frame's list -- and `diff` finds what changed in a few steps.",
        380, 90, ["keepState", "restoreState", "writeStates", "forgetState", "toNif", "fromNif", "saveNif",
                  "loadNif", "parseNif", "PVec", "PMap", "PSet", "Rope", "Box", "diff", "vecBuilder", "mapBuilder"], std3):
  label "(nothing to see: the state is kept as NIF)"
opts(noPicture = "Saving and reading back have no picture.")

example("location", "location, speak",
        "Where the device is (`location`: `psWaiting` until the first fix, the user asked the first time; `stopLocation` when done) and words said aloud with the system's voice (`speak`, `stopSpeaking`, `speaking`).",
        420, 90, ["location", "stopLocation", "speak", "stopSpeaking", "speaking"], std3):
  var sysPlace = false
do:
  row:
    if button("&Where am I?"): sysPlace = true
    if button("S&peak"): speak("Your order is ready")
    if button("Sto&p"): stopSpeaking()
  if sysPlace:
    let p = location()
    label(case p.state
          of psOk: "At " & $p.lat & ", " & $p.lon
          of psWaiting: "Looking..."
          of psDenied: "The place was not allowed."
          of psNone: "No place on this device.")

example("deviceinfo", "deviceInfo, setOpenAtLogin",
        "The device in one call (`deviceInfo`: its name, system, language, battery, dark look, network, cores), the app started with the computer (`setOpenAtLogin`: Windows' Run key, a launch agent, an autostart entry), `online`, `systemLanguage`, `battery`, `revealFile`.",
        420, 160, ["deviceInfo", "online", "systemLanguage", "battery", "revealFile", "setOpenAtLogin",
                   "openAtLogin"], std3):
  let d = deviceInfo()
  factList({"Device": d.name, "System": d.system, "Language": d.language,
            "Network": (if d.online: "connected" else: "offline")})
  var atLogin = openAtLogin("Shop")
  if toggle("Start with the &computer", atLogin): setOpenAtLogin(atLogin, "Shop")
opts(noPicture = "It shows the device it runs on.")

example("secrets", "saveSecret, loadSecret",
        "Small secrets -- a sign-in's tokens, an API's key -- kept where other users and programs cannot read them: DPAPI on Windows, the keychain on macOS, the desktop's keyring on Linux, a sealed file on phones, WebCrypto in a web page.",
        420, 70, ["saveSecret", "loadSecret", "deleteSecret"], std3):
  var sysSaid = ""
do:
  row:
    if button("&Keep the key"): sysSaid = $saveSecret("Shop", "api key", "k-1042")
    if button("&Read it"): sysSaid = loadSecret("Shop", "api key")
    if button("&Forget it"): deleteSecret("Shop", "api key")
  label sysSaid

example("updates", "checkForUpdate, downloadUpdate, installUpdate",
        "Updates inside the app: the update file you publish, its signature checked (Ed25519) with the public key built into the app, the file for this system downloaded and its SHA-256 checked, then installed (`restartApp`). `retrokit update-key` makes the key, `retrokit update-sign update.json` signs each release. It waits for the network: on a thread of its own, or at a moment the app may wait.",
        420, 70, ["checkForUpdate", "downloadUpdate", "installUpdate", "restartApp", "newerVersion"], std3):
  var updateSaid = ""
do:
  if button("Check for &updates"):
    let u = checkForUpdate("https://example.com/shop/update.json", "01VFThQl2gEEkWYqnvsvw+bbRTD59hQ2SAdg6kBwDjU=", "1.2.0")
    if u.available:
      let file = downloadUpdate(u)
      if installUpdate(file): restartApp()
    else: updateSaid = if u.error.len > 0: u.error else: "This is the newest."
  label updateSaid

example("jobs", "job, fetch: work off the screen's thread",
        "Work that takes a while -- a download, a search, a file read, a sum -- on a worker thread, with what it came to handed back between frames (`retroui/jobs`): `value` once `done`, `error` when it `failed`, `progress` while it runs, `cancel` to stop it, `onDone` called on the screen's thread. `fetch` is a web request as a job. In a web page, without threads, a job runs between frames.",
        420, 70, ["job", "fetch", "JobCtl", "progress", "cancelled", "done", "failed", "value", "error", "cancel", "jobsRunning"], std3):
  var primes: Job[int]
do:
  if button("&Count the primes", enabled = primes == nil or primes.ended):
    primes = job(proc (c: JobCtl): int =
      for n in 2 ..< 1_000_000:
        if n mod 8192 == 0: c.progress(n / 1_000_000)
        var d = 2
        while d * d <= n and n mod d != 0: inc d
        if d * d > n: inc result)
  if primes != nil:
    progress(primes.progress)
    if primes.done: label $primes.value & " primes"
opts(noPicture = "A job is work, not a control: its progress shows in your own controls.")

example("tray", "trayIcon",
        "The app's icon where the system keeps icons of running programs, with a tip and a menu (Qt's QSystemTrayIcon): the notification area on Windows, the status area on Linux (StatusNotifierItem: KDE, XFCE, Cinnamon, GNOME with the AppIndicator extension), the menu bar on macOS. Call it every frame while it should be there; `clicked` is a click on it, `picked` the menu item chosen (`retroui/tray`).",
        420, 70, ["trayIcon", "TrayEvent", "trayIconShown", "removeTrayIcon"], std3):
  const timerIcon = staticRead("../examples/assets/gallery-icon.png")
  var trayTimer = "4 minutes left"
do:
  let t = trayIcon(timerIcon, "Timer: " & trayTimer,
                   ["&Show", "&Pause", "-", "E&xit"])
  if t.clicked or t.picked == 0: discard
opts(noPicture = "The system draws it, outside the app.")

# ======================================================================================================
# Looks
# ======================================================================================================

var lookName = "Al Noor Trading"
var lookPaid = true
var lookItems = @["Rooms", "Food", "Spa", "Laundry"]
var lookSel = 1

proc sampleUi() =
  ## A few controls to show a look on.
  menubar:
    menu "&File": discard menuItem("&Open")
    menu "&Edit": discard menuItem("&Copy")
  toolbar:
    toolButton(pxNew, "New")
    toolButton(pxOpen, "Open")
    toolButton(pxSave, "Save")
    toolSeparator()
    toolButton(pxPrint, "Print")
  row([-1, -1]):
    group("Order"):
      edit lookName
      checkbox("&Paid", lookPaid)
      row:
        button("&OK", isDefault = true)
        button("Cancel")
    col:
      listbox(lookItems, lookSel, rows = 4)
      progress(0.6)

proc themeLook(name: string; t: Theme): Look =
  ## (a look's own schemes in their look)
  let before = Classic
  var lk = lookClassic
  for l in [lookGlass, lookGloss, lookWeb, lookLumen]:
    if t in [lookSchemes(l).light, lookSchemes(l).dark]: lk = l
  look(name, proc () = (ui.theme = t; uiLook = lk), proc () = (ui.theme = before; uiLook = lookClassic))

part("Looks", """
### Themes

Forty-three color schemes come with the kit (`builtinThemes`): Classic,
Gray, Dark, OLED Black, Ocean, Desert, Plum, Hot Dog, Paper, High Contrast,
High Contrast White, Midnight, Emerald, Rose, Slate, Mahogany, Amber and
Green Screen -- ten made for a phone's screen, from white to dark:
Notes (a notepad's cream paper and amber marker), Snow (white, a blue
highlight), Mint, Sky, Blossom, Lavender and Sunset (pale, each with a
colour of its own), and the dark Graphite, Dusk and Night Notes -- and a
light and a dark one for each of the looks: Glass, Gloss, Harmony, Web and
Lumen (shown here in their looks), and Gloss Onyx -- and three more in two or three
colours each: Cheddar (cheddar, iron-ore red and pine green), Twilight
(violet carmine and a meadow teal), Tangerine (tangerine and sailor
blue) and Sage (sage with honey oak). Gloss draws its bars, its blue parts and its
popovers in the hue of the scheme's highlight, so any scheme colors it.
Set one
with `ui.theme = Ocean` or `app`'s `theme`, or let the user pick it in
`appearanceSettings`. A `Theme` of your own is an object of colors
(`window`, `text`, `face`, `select`...); in every scheme the text reads on
the window, the fields, the buttons and the highlight (4.5 to 1 or more).

{{pictures:themes}}

### A look of your own

A control takes what makes it look different as options, so a window with
a look of its own is still made of the kit's controls -- the keyboard,
screen readers, right-to-left and the phone's sizes stay as they are:

- **the button that matters:** `button("Save", accent = true)` is drawn in
  the scheme's accent (`Theme.accent` and `accentText`; the highlight's
  where a scheme names none);
- **a text style and a height** for `button`, `edit`, `spin`, `intEdit`
  and `numberEdit`: `spin(n, 0, 99, h = dp(44), style = style(bold = true, size
  = 1.5))` -- the box grows with its text, its arrows with the box;
  `withTextStyle(style(size = 1.3)): ...` sets the text of everything
  drawn in it;
- **colours for a part:** `withTheme(t): ...` draws its controls in
  another scheme, then puts the window's back;
- **groups with a title strip:** `group "Title", glCaption: ...` (or
  `groupLook = glCaption` for every group and card);
- **options in boxes:** `radio("Metric", unit, 0, boxed = true)` -- the
  whole box takes the press;
- **the state colours** `goodColor()`, `warnColor()`, `badColor()`,
  `infoColor()` and their pale backgrounds follow the scheme (a scheme may
  name its own: `Theme.good`, `goodBack`...): `banner`, `usageBar`, the
  bands of a `gauge` and a `rangeBar` are drawn in them;
- **the 3.1 title bar:** `app(..., captionIcon = true, captionAlign =
  caLeft, captionStyle = style(bold = true, serif = true, size = 1.35))`
  puts the app's icon in it and the title large at its left.

What no option gives is drawn on a `canvas` -- and made a control with
`interact` when it is pressed ("Your own control", in the tutorials).
[docs/customizing.md](customizing.md) goes through all of it with BMI
Studio (`examples/bmi.nim`), a window made this way: the Glass look, nothing drawn by hand.

### Dark mode

Dark, OLED Black, High Contrast, Midnight, Amber, Green Screen, Graphite,
Dusk and Night Notes are the dark schemes (`themeIsDark`); in them the pixel icons are drawn as their
line twins, in the text's color (`setIconStyle`), and `codeEdit` colors
code in brighter tones on its dark field. High Contrast and High
Contrast White are for people who need every edge clear: while the system
asks for high contrast (`systemPrefs().highContrast`) the app is in them by
itself -- white on black, or black on white in a light system -- and the
user's own colors come back when it no longer does (`followSystemContrast`,
`contrastFollowed`).
To follow the system: `if systemDarkMode(): ui.theme = Dark`. OLED Black is
true black, for phones whose pixels are off where it is black.

### Size and text size

The UI follows the screen's scale by itself -- 125 %, 150 %, 175 % as asked,
the scale of the monitor the window is on, and of the one it is moved to --
with lines on whole pixels so they stay sharp. `setUiScale(125)` makes everything larger (Ctrl + / - / 0 do it too,
and the phone title bar's menu); `setTextScale(130)` only the text, the
controls growing with it; `setBaseTextSize(14)` changes the size at 100%
(12 pixels per em on desktops and tablets, 15 on phones).
`setControlSizes(csTouch)` gives finger-sized controls on any screen.

{{pictures:sizes}}

### Fonts

Text is the **system's own font** unless the app chooses another (Segoe UI,
San Francisco, Cantarell, Roboto...: `systemFontName`); where it can't be read
-- a web page, these pictures -- it is **FreeSans** (in the manner of
Helvetica), built in with its bold, oblique and bold oblique, drawn smooth in
gray with the font's own line gap. FreeSans's Arabic is RetroSans's, my own,
drawn to its weight, heights and baseline: Latin and Arabic of one size and
weight in a mixed line. `setUiFont(ufSans)` chooses it,
`setUiFont(ufSerif)` **FreeSerif** (in the manner of Times),
`setUiFont(ufMono)` **FreeMono** (in the manner of Courier); code, editors
and hex are FreeMono whatever the UI's font. A letter a font has not drawn
comes from GNU FreeFont. Arabic is everywhere, joined and right to left
(FreeSans's and FreeSerif's own, by their OpenType tables).

**A font file:** `loadUiFontFile("fonts/MyFont-Regular.ttf")` (its bold
and italic beside it are found by their names), or build the app with
`-d:retroAppFont=fonts/MyFont-Regular.ttf` to carry its own font.
`builtinUiFonts` lists the built-in ones for a menu of your own.

**Sharp text:** `setSubpixelText(true)` (or "Text edges: Sharp" in
`appearanceSettings`, or `RETRO_TEXT=sharp`) draws the letters in the
screen's red, green and blue strips, three times as fine across, as
Windows' ClearType does. It is off by default.

{{pictures:fonts}}

### The window's frame

A desktop app has the system's own frame, or the one Windows 3.1 had: the
gray sizing border, the navy title bar with the control-menu box at its
left and the minimize, maximize and close buttons at its right, and a size
grip in the bottom right corner. The app draws it itself, in the theme's colors, and
the system still does the rest: drag the title bar to move the window (Aero
Snap on Windows), the border or the grip to size it (a finger takes the grip
too), a double click to maximize it, Alt+Space for the control menu.
`resizable = false` keeps the window's size: no sizing border, no maximize
button, no grip, and the system's frame the same. The window opens where the
user left it the last time, as big, and maximized if it was
(`windowPlaceKept`; Wayland's compositors place windows themselves).

**The title bars' buttons** are Windows 95's, _ □ X: minimize, maximize
(restore) and close, the close button a little apart. The 3.1 frame, the
dialogs, the windows in an `mdiArea` and a window besides the app's with no
frame of the system's have them. `captionButtons = cbWin31` (before
`startApp`) gives every title bar 3.1's two triangles instead, with no close
button: the control-menu box closes, as in 3.1. The user picks either as
"Title bar buttons" in `appearanceSettings` or in the 3.1 frame's window
menu, kept with the look. A message box whose last button is not Cancel,
Close or OK (Yes and No) has its close button grayed. On Windows 11 the
maximize button shows Windows' snap layouts, as Windows' own does. A
phone's caption bar has no close button in either: Back closes the app.

```nim
app "Ledger", 640, 480, frame = wfClassic:   # wfAsBuilt (the default), wfSystem, wfClassic
  ...
app "Calculator", 260, 320, resizable = false:   # the window keeps its size
  ...
```

**The app's own bar as the title bar** (0.99.47): `frame = wfUnified`. The
app's first bar -- `menubar`, `toolbar`, `navBar`, `appBar` -- is in the title
bar's place, the window's buttons on it: a Mac's unified title bar, Windows'
extended one, client-side decorations on Linux. Off unless asked for;
`unifiedOn` says on which of the three. An empty part of the bar moves the
window, a double click maximizes it, a right click opens the window's menu.
A page with no bar at its top gets a plain title bar in the look. A bar the
app draws itself calls `titleBarRoom(bar)`.

```nim
app "Notes", 900, 600, frame = wfUnified:        # every desktop
  toolbar: ...
app "Notes", 900, 600, frame = wfUnified, unifiedOn = {dsMacos, dsWindows}:
  toolbar: ...                                   # Linux keeps the system's
setUnifiedTitleBar(false)                        # while it runs: the system's back
```

Or build with `-d:retroFrame=classic` (`unified`), or start with `RETRO_FRAME=classic` (`unified`).
**The user can always switch:** the 3.1 frame's control menu has
"Windows' Own Frame", Windows' system menu gets "Windows 3.1 Frame", and
`appearanceSettings` offers it as "Window"; the choice is kept for the
app. `setWindowFrame(f)` changes it while the app runs and `windowFrame()`
says which one is on; `userFrame = false` takes the choice away. Phones keep
their own.

{{pictures:frame}}

{{pictures:unifiedframe}}
""")

example("themes", "Themes", "", 420, 200, ["builtinThemes"], @[ssNormal]):
  sampleUi()
opts(inline = true, looks = builtinThemes.mapIt(themeLook(it.name, it.theme)))

example("accent", "The accent button; a button's own text and height",
        "`accent = true`: the button in the scheme's accent colours. `style` and `h`: its label's text and its height. `withTheme` draws any controls in another scheme's colours -- `accentTheme()` is the one the accent button is drawn in.",
        440, 120, ["accentColor", "accentInk", "accentTheme", "withTheme"], std3):
  row:
    button("&Calculate", nfCalculator, isDefault = true, accent = true,
           style = style(bold = true, size = 1.3), w = dp(170), h = dp(40))
    aim()
    button("&Reset", style = style(bold = true, size = 1.3), w = dp(110), h = dp(40))
  withTheme(accentTheme()):
    row:
      button("Drawn")
      button("in the accent's")
      button("colours")

example("schemeeditor", "harmonyScheme, schemeEditor: a scheme from three colours",
        "`harmonyScheme(accent, paper, ink, dark)` makes a whole scheme from the colour that matters, the window's and the text's -- the fields, faces, lines, the hover, the gray, the tips and the state colours worked out, each readable. `schemeEditor` lets a person choose them: three wells, Dark (the other made by `darkOf`), ready ones to start from (`SchemeStarts`), how well each reads, Copy as code (`schemeCode`) and a card drawn in it; `schemeOf` is the scheme, for `ui.theme` or `schemePair` (0.99.34).",
        560, 330, ["harmonyScheme", "schemeEditor", "schemeOf", "schemeCode", "darkOf"], std3):
  var shotScheme = SchemeStarts[0].light
do:
  schemeEditor(shotScheme, "shot")

proc webLookOf(name: string; dark: bool; accent = Color()): Look =
  ## (a picture in the Web look: its own scheme, or one made from `accent`)
  look(name, proc () =
    if accent.a != 0: useWebAccent(accent)
    uiLook = lookWeb
    ui.theme = if dark: webSchemes.dark else: webSchemes.light,
    proc () =
      if accent.a != 0: useWebTokens(webTokens(), webTokens(dark = true), 10)
      uiLook = lookClassic
      ui.theme = Classic)

example("weblook", "The Web look: one color, or tokens",
        "`uiLook = lookWeb` (0.99.44): the controls as today's web apps draw theirs -- flat faces, hairlines, round corners, the main button filled, a muted trough with the chosen tab a card in it, a ring round what has the keys -- every kind by a style of the look's own (`webStyles`), so a style the app sets itself (`buttonStyle = ...`) still wins. `useWebAccent(color)` makes the whole look from one color: it on what matters most, the grays warmed or cooled a little toward its hue, the words on it dark or light as it is bright -- `RETRO_ACCENT=e89b3c` tries one on any app. `useWebTokens(light, dark, radius)` takes shadcn/ui's tokens (`WebTokens`: background, foreground, card, primary, muted, border, input, ring...) -- `webTokens(wbZinc, wcViolet)` the presets, any field changed after; `webScheme` one scheme from them.",
        460, 270, ["useWebAccent", "webAccent", "useWebTokens", "webTokens", "webScheme", "WebTokens",
                   "WebBase", "WebColor", "webRadius", "webLook"], @[ssNormal]):
  sampleUi()
opts(inline = true, looks = @[webLookOf("Web", false), webLookOf("Web, dark", true),
                              webLookOf("Web, amber", false, color(232, 155, 60)),
                              webLookOf("Web, amber, dark", true, color(232, 155, 60)),
                              webLookOf("Web, violet, dark", true, color(124, 58, 237))])

proc lumenLookOf(name: string; dark: bool; accent = Color()): Look =
  ## (a picture in the Lumen look: its own scheme, or one made from `accent`)
  look(name, proc () =
    if accent.a != 0: useLumenAccent(accent)
    uiLook = lookLumen
    ui.theme = if dark: lookSchemes(lookLumen).dark else: lookSchemes(lookLumen).light,
    proc () =
      if accent.a != 0: useLumenAccent(color(0, 120, 212))
      uiLook = lookClassic
      ui.theme = Classic)

var lumenOn = true
var lumenRoom = 1
var lumenVolume = 60
var lumenView = 0
var lumenNights = 3
var lumenMore = true
example("lumenlook", "The Lumen look: Windows 11's",
        "`uiLook = lookLumen` (0.99.46): the controls as Windows 11's own apps draw them -- a button near white with a darker line along its foot, a text box whose foot line turns to the accent with the keys, a switch of 40 by 20, a slider's white knob with the accent in it, the chosen row marked by a short bar, a drop-down's list opening over its box, corners of 4 and of 8 for what floats -- at their sizes: controls 32 high, text of 14. A dialog has its title large in it and its buttons in equal widths on a strip at its foot, the page dimmed behind; `alertBox` is one. Every kind takes a style of the look's own, so a style the app sets (`buttonStyle = ...`) still wins. `useLumenAccent(color)` takes the accent a person picks -- a shade deeper on the light scheme, a tint of it on the dark, the words on it black or white as they read; `RETRO_ACCENT=108943` tries one on any app, `RETRO_LOOK=lumen` the look. Its pieces draw a control of your own in it: `lumenButton`, `lumenField`, `lumenCard`, `lumenRow`, `lumenThumb`, `lumenTrack`, `lumenShadow`, and `lumenColor` for its inks.",
        500, 330, ["useLumenAccent", "lumenLook", "lumenSchemes", "lumenButton", "lumenField", "lumenCard",
                   "lumenRow", "lumenCheck", "lumenRadio", "lumenSwitch", "lumenThumb", "lumenTrack",
                   "lumenProgress", "lumenUnderline", "lumenFocus", "lumenChevron", "lumenCross",
                   "lumenPlus", "lumenSubtle", "lumenShadow", "lumenColor", "lumenWords", "lumenAccent",
                   "lumenOnAccent", "lumenRadius", "lumenDark", "lumenDressed", "lumenCurve", "lumenTo",
                   "LumenInk"], @[ssNormal]):
  row([-1, -1]):
    col:
      edit lookName, hint = "Guest"
      combo ["Standard room", "Sea view", "Suite"], lumenRoom
      spin lumenNights, 1, 30
      row:
        button("&Book", isDefault = true)
        button("Cancel")
      toggle("Late check-out", lumenOn)
      checkbox("&Paid", lookPaid)
    col:
      listbox(lookItems, lookSel, rows = 3)
      segmented ["Day", "Week", "Month"], lumenView
      slider lumenVolume, 0, 100, ticks = 0
      progress(0.6)
  expander("More about the stay", lumenMore):
    label "Two guests, breakfast"
opts(inline = true, looks = @[lumenLookOf("Lumen", false), lumenLookOf("Lumen, dark", true),
                              lumenLookOf("Lumen, green", false, color(16, 137, 62)),
                              lumenLookOf("Lumen, violet, dark", true, color(135, 100, 184))])

var iosWifi = true
var iosLight = 55
var iosView = 1
proc glassLookOf(name: string; dark: bool): Look =
  look(name, proc () =
    uiLook = lookGlass
    ui.theme = if dark: GlassDark else: GlassLight,
    proc () =
      uiLook = lookClassic
      ui.theme = Classic, touch = true)
example("glasslook", "The Glass look at iOS's measures",
        "`uiLook = lookGlass`, the default on Android and iOS: since 0.99.46 at the measures of iOS 26 and 27 -- text of 17 (`GlassTextEm`) with a finger, the page 16 in (`GlassMargin`), rows of 52 on plain white cards with corners of 26, a switch of 63 by 28, a slider's wide knob on a bar of 6, tabs 32 high, buttons and fields as capsules, bar buttons round glass of 44, the tab bar 62 high over the page; the system's own page, card, blue and green, light and dark. Glass is for what floats -- bars, menus, alerts, sheets --, the page's content is plain. An app that wants its text at 15, as before: `setBaseTextSize(15)`; the user's size in `appearanceSettings` counts on top.",
        402, 470, ["GlassTextEm", "GlassMargin", "GlassLight", "GlassDark"], @[ssTouch]):
  discard navBar("Settings", back = "Back", action = "Edit")
  tableGroup("Network"):
    settingToggle("Wi-Fi", iosWifi)
    discard tableRow("Personal hotspot", "Off", taChevron)
    settingSlider("Brightness", iosLight, 0, 100, suffix = "%")
  segmented ["Day", "Week", "Month"], iosView
  row:
    button("Done", isDefault = true)
    button("Later")
opts(inline = true, looks = @[glassLookOf("Glass", false), glassLookOf("Glass, dark", true)])

example("statecolors", "The state colours",
        "Good, warning, bad and for your information, in every scheme: the colour itself (text, a tag, a band) and a pale background that text reads on.",
        470, 100, ["goodColor", "warnColor", "badColor", "infoColor", "schemeOr", "badgeColor", "badgeInk", "goodBack", "warnBack", "badBack",
                   "infoBack"], std3):
  row:
    pill("Paid", goodColor(), nfCheck)
    pill("Due soon", warnColor())
    pill("Overdue", badColor())
    pill("Draft", infoColor())
  row:
    for (name, c, back) in [("goodBack", goodColor(), goodBack()), ("warnBack", warnColor(), warnBack()),
                            ("badBack", badColor(), badBack()), ("infoBack", infoColor(), infoBack())]:
      let r = canvas(104, 28)
      fill(r, back)
      box(r, c)
      text(r.x + 8, r.y + (r.h - lineHeight()) div 2, name, ui.theme.text)

example("captiongroup", "A group with a title strip; options in boxes; large digits",
        "`group title, glCaption`: a raised panel under a strip in the highlight's colour (`beginGroup(title, look)` and `endGroup` are its two halves; `raisedPanel` and `captionStrip` its pieces, for a panel of your own). `radio(boxed = true)`: the option in a box that takes the press anywhere. `spin` with `h` and `style`: a tall box, large digits, arrows to match.",
        420, 190, ["beginGroup", "raisedPanel", "captionStrip"], std3):
  var lookUnit = 0
  var lookHeight = 175
do:
  group "Your Measurements", glCaption:
    row([-1, -1]):
      radio("&Metric (cm, kg)", lookUnit, 0, boxed = true)
      radio("&Imperial (in, lb)", lookUnit, 1, boxed = true)
    row([70, 120, -1]):
      label "Height:"
      spin(lookHeight, 50, 250, w = dp(120), h = dp(40), style = style(bold = true, size = 1.5))
      label "cm"

example("sizes", "Sizes", "", 420, 200, [], @[ssNormal]):
  sampleUi()
opts(inline = true, looks = @[
  look("100% (the normal size)", proc () = discard, proc () = discard),
  look("setUiScale(150)", proc () = setUiScale(150), proc () = setUiScale(100), w = 620, h = 250),
  look("setTextScale(130)", proc () = setTextScale(130), proc () = setTextScale(100), w = 520, h = 210)])

example("fonts", "Fonts", "", 420, 200, [], @[ssNormal]):
  sampleUi()
opts(inline = true, looks = @[
  look("FreeSans (ufSans)", proc () = discard, proc () = discard),
  look("FreeSerif (ufSerif)", proc () = setUiFont(ufSerif), proc () = setUiFont(ufSystem)),
  look("FreeMono (ufMono)", proc () = setUiFont(ufMono), proc () = setUiFont(ufSystem)),
  look("Sharp text (setSubpixelText)", proc () = setSubpixelText(true), proc () = setSubpixelText(false))])

example("frame", "The window's frame", "", 440, 200, [], @[ssNormal]):
  captionBar()
  menubar:
    menu "&File": discard menuItem("&Open")
    menu "&Window": discard menuItem("&Cascade")
  label "The 3.1 frame, drawn by the app"
opts(inline = true, looks = @[
  look("Windows 3.1 frame (frame = wfClassic)", proc () = (setTitle("Ledger"); setClassicFrame(true)),
       proc () = setClassicFrame(false)),
  look("In a dark scheme", proc () = (setTitle("Ledger"); setClassicFrame(true); ui.theme = Dark),
       proc () = (setClassicFrame(false); ui.theme = Classic)),
  look("Windows 3.1's buttons (captionButtons = cbWin31)",
       proc () = (setTitle("Ledger"); setClassicFrame(true); captionButtons = cbWin31),
       proc () = (setClassicFrame(false); captionButtons = cbWin95))])

example("unifiedframe", "The app's bar as the title bar", "", 440, 200, ["titleBarRoom"], @[ssNormal]):
  captionBar()
  menubar:
    menu "&File": discard menuItem("&Open")
    menu "&Edit": discard menuItem("&Copy")
  toolbar:
    discard toolButton(nfFolderOpen, "Open")
    discard toolButton(nfSave, "Save")
  label "One bar less over the page"
opts(inline = true, looks = @[
  look("Classic (frame = wfUnified)", proc () = (setTitle("Notes"); setUnifiedTitleBar(true)),
       proc () = setUnifiedTitleBar(false)),
  look("Windows 11's look", proc () = (setLook(lookLumen, false); setTitle("Notes"); setUnifiedTitleBar(true)),
       proc () = (setUnifiedTitleBar(false); setLook(lookClassic, false))),
  look("Glass, dark", proc () = (setLook(lookGlass, true); setTitle("Notes"); setUnifiedTitleBar(true)),
       proc () = (setUnifiedTitleBar(false); setLook(lookClassic, false))),
  look("Web, the buttons at the start", proc () = (setLook(lookWeb, false); setTitle("Notes");
         titleButtons = titleButtonsOf("close,minimize,maximize:"); setUnifiedTitleBar(true)),
       proc () = (setUnifiedTitleBar(false); titleButtons = standardTitleButtons; setLook(lookClassic, false)))])

# Screen readers and input methods
# ======================================================================================================

part("Screen readers and input methods", """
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
""", outro = """
### The keyboard alone: Tab's order and F6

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

{{api:tabStops}}

{{api:tabIndex}}

{{api:area}}

{{api:beginArea}}

{{api:endArea}}

### The focus ring

While the keyboard moves about -- Tab, Shift+Tab, F6, the arrows -- the
control with the focus wears a ring two pixels wide in the scheme's
highlight colour, as today's Windows shows the focus, with 3.1's dotted
rectangle still inside it. A click takes the focus without a ring (any
press of the mouse takes the ring away), and an arrow pressed after it
brings the ring back (not in a text box, where the arrows move the caret). The kit draws it round any control, at the frame's
end; a control drawn by hand that keeps the focus itself says where it is.
`focusRing = false` keeps 3.1's focus alone.

{{api:focusAt}}

{{api:focusFrame}}

### The inspector and the driver: controls found by their names

The names screen readers read are how the inspector (F12; `RETRO_INSPECT=1`)
shows the controls, how a program uses an app from outside
(`RETRO_DRIVE=PORT`, `retrokit drive PORT click OK`; [the manual](manual/inspector-and-driver.md)) and how a test finds them without coordinates:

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
""")

example("access", "Screen readers: what an app draws itself",
        "The label names the box; the picture is read as \"Sales by month\"; the " &
        "button with only an icon is read as \"Print\".", 420, 150,
        ["accessNode", "accessName", "accessNameOr", "accessBegin", "accessEnd", "accessItem",
         "accessRange", "accessible"], @[ssNormal]):
  row([60, -1]):
    label "&Name:"
    edit lookName
  row:
    let r = canvas(dp(160), dp(60))
    fill(r, ui.theme.field)
    for i, v in [30, 45, 25, 55]:
      fill(rect(r.x + dp(10) + i * dp(36), r.y + r.h - dp(v), dp(24), dp(v)), ui.theme.select)
    accessNode(arImage, "Sales by month", id = 0, r = r)
    accessName("Print")
    if button("", pxPrint): discard

# ---- reading the API from the sources -------------------------------------------------------------

type ApiDoc = object
  sig, doc, module: string

const apiModules = ["widgets", "extras", "business", "morecontrols", "records", "desktop",
  "toolcustom", "dock", "textwidgets", "filewidgets", "charts", "planning", "mapview",
  "view3d", "htmlview", "markdown", "richedit", "media", "qrcode", "pdfview", "core", "gfx", "gfxgpu",
  "platform", "files", "textfile", "mediagif", "imaging", "templates", "native", "canvas2d",
  "report", "tilemap", "gltf", "capture", "mediasession", "motion", "forcegraph", "forcelayout", "assistant", "aichat", "aiimage", "modelstore", "devicemodel", "llm", "meaning", "terminal", "mobile", "textengine", "modern", "barcode", "scanner",
  "device", "persist", "nif", "appstate", "commandhud", "system", "shelves", "dashboard", "shellparts", "mermaid", "parts", "threadrow", "tableview", "allow",
  "systemall", "notify"]
  ## Where the API is read from; a name in several is shown from the first
  ## (or as "module.name").

proc bodyEq(s: string): int =
  ## Where the `=` that starts a routine's body is in its declaration, -1
  ## when there is none (a forward declaration).
  var depth = 0
  var i = 0
  var inStr = false
  while i < s.len:
    let c = s[i]
    if inStr:
      if c == '\\': inc i
      elif c == '"': inStr = false
    elif c == '"': inStr = true
    elif c == '`':
      let j = s.find('`', i + 1)
      if j > i: i = j
    elif c in {'(', '['}: inc depth
    elif c in {')', ']'}: dec depth
    elif c == '#' and depth == 0: return -1
    elif c == '=' and depth == 0 and i > 0 and s[i - 1] == ' ' and
         (i + 1 >= s.len or s[i + 1] in {' ', '\n'}):
      return i
    inc i
  -1

proc readApi(): Table[string, seq[ApiDoc]] =
  for m in apiModules:
    let f = "src" / "retroui" / (m & ".nim")
    if not fileExists(f): continue
    let lines = readFile(f).splitLines
    var i = 0
    while i < lines.len:
      let l = lines[i]
      if (l.startsWith("proc ") or l.startsWith("template ") or l.startsWith("func ") or
          l.startsWith("macro ") or l.startsWith("iterator ")) and "*" in l.split('(')[0]:
        let head = l.split(' ', 1)[1]
        let name = if head.startsWith("`"): head[1 ..< head.find('`', 1)]
                   else: head.split({'*', '(', '[', ':'})[0]
        # the declaration, up to the `=` of its body
        var decl = l
        var j = i
        var at = bodyEq(decl)
        while at < 0 and j + 1 < lines.len and j < i + 10 and lines[j + 1].startsWith("    ") and
              not lines[j + 1].strip.startsWith("##"):
          inc j
          decl.add "\n" & lines[j]
          at = bodyEq(decl)
        if at < 0:                       # a forward declaration: the routine comes later
          i = j + 1
          continue
        let sig = decl[0 ..< at].strip
        var doc: seq[string]
        var k = j + 1
        while k < lines.len and lines[k].strip.startsWith("##"):
          # (`## text`: the one space after `##` goes; more is indentation,
          # which a code block's lines keep)
          var dl = lines[k].strip[2 .. ^1]
          if dl.startsWith(' '): dl = dl[1 .. ^1]
          doc.add dl.strip(leading = false)
          inc k
        if "deprecated:" notin sig:      # (0.99.55: an old name, kept until 1.0, is not taught)
          result.mgetOrPut(name, @[]).add ApiDoc(sig: sig, doc: doc.join("\n"), module: m)
        i = k
      else: inc i

proc apiOf(api: Table[string, seq[ApiDoc]]; a: string): seq[ApiDoc] =
  ## The definitions of `a` ("name", or "module.name") from one module.
  var name = a
  var module = ""
  if '.' in a:
    module = a.split('.')[0]
    name = a.split('.')[1]
  let all = api.getOrDefault(name)
  if module.len == 0:
    for m in apiModules:
      if all.anyIt(it.module == m):
        module = m
        break
  all.filterIt(it.module == module)

proc cleanCode(code: string): string =
  ## The example as an app would write it (without the tool's helpers).
  var lines: seq[string]
  for l in code.splitLines:
    if l.strip in ["aim()", "aimed = true"] or l.strip.startsWith("target = ") or
       l.strip.startsWith("aimAt("): continue
    # (0.99.47: as a person writes it: Nim's own printer writes "app\'s" and "row([1, 2]) do:")
    var l = l.multiReplace((", enabled = shotEnabled", ""), ("enabled = shotEnabled", ""),
                           ("(, ", "("), ("\\'", "'"))
    if l.endsWith(") do:"): l = l[0 ..< l.len - 4] & ":"
    lines.add l
  result = lines.join("\n").strip
  if result == "discard": result = ""

proc docText(d: string): string =
  ## The doc comment as Markdown: its code blocks kept as code.
  var outL: seq[string]
  var inCode = false
  for l in d.splitLines:
    if l.startsWith(".. code-block::"):
      outL.add "```nim"
      inCode = true
    elif inCode and l.len > 0 and not l.startsWith("  "):
      outL.add "```"
      inCode = false
      outL.add l
    elif inCode: outL.add(if l.startsWith("  "): l[2 .. ^1] else: l)
    else: outL.add l
  if inCode: outL.add "```"
  outL.join("\n")

# ---- drawing the pictures ---------------------------------------------------------------------------

proc capture(path: string) =
  ## The screen, cut down to what was drawn on it (and a margin).
  var counts = initCountTable[uint32]()
  for x in 0 ..< W:
    counts.inc pixels[x]
    counts.inc pixels[(H - 1) * W + x]
  for y in 0 ..< H:
    counts.inc pixels[y * W]
    counts.inc pixels[y * W + W - 1]
  let bg = counts.largest.key
  var x0 = W
  var y0 = H
  var x1 = -1
  var y1 = -1
  for y in 0 ..< H:
    for x in 0 ..< W:
      if pixels[y * W + x] != bg:
        x0 = min(x0, x); x1 = max(x1, x)
        y0 = min(y0, y); y1 = max(y1, y)
  if x1 < 0: (x0, y0, x1, y1) = (0, 0, W - 1, H - 1)
  const m = 6
  x0 = max(0, x0 - m); y0 = max(0, y0 - m)
  x1 = min(W - 1, x1 + m); y1 = min(H - 1, y1 + m)
  let b = newBitmap(x1 - x0 + 1, y1 - y0 + 1)
  for y in y0 .. y1:
    for x in x0 .. x1:
      b.px[(y - y0) * b.w + x - x0] = pixels[y * W + x] or 0xFF000000'u32
  writeFile(path, encodePng(b, level = 9))

proc press(x, y: int; button = LeftButton; clicks = 1) =
  queue.add Event(kind: MouseMoveEvent, x: x, y: y)
  queue.add Event(kind: MouseDownEvent, x: x, y: y, button: button, clicks: clicks)
  run(1)

proc release(x, y: int; button = LeftButton) =
  queue.add Event(kind: MouseUpEvent, x: x, y: y, button: button)
  run(3)

proc typeText(s: string) =
  for r in runes(s):
    var e = Event(kind: TextInputEvent)
    let t = toUTF8(r)
    for i in 0 ..< min(4, t.len): e.text[i] = t[i]
    queue.add e
  run(3)

proc fileOf(s: Shot; label: string): string =
  ## "button-touch-screen.png"
  var words = ""
  for c in label.toLowerAscii:
    if c in {'a'..'z', '0'..'9'}: words.add c
    elif c in {' ', '-', '_'}: words.add ' '
  s.name & "-" & words.split(' ').filterIt(it.len > 0).join("-") & ".png"

proc shoot(s: Shot; st: ShotState; outDir: string; lk: Look = Look()): string =
  if existsEnv("SHOTS_VERBOSE"): echo s.name, " ", st, " ", lk.label
  shotEnabled = st != ssDisabled
  let classic = ui.theme
  if st == ssDark:
    for t in builtinThemes:
      if t.name == "Dark": ui.theme = t.theme
  if lk.on != nil: lk.on()
  # (a touch screen's controls are bigger: more room down, for dialogs too)
  let touch = st == ssTouch or lk.touch
  let h = if lk.h > 0: lk.h else: s.h
  resize(if lk.w > 0: lk.w else: s.w, (if touch and lk.h == 0: h * 3 div 2 else: h), touch)
  ui.popup = 0
  ui.focus = 0
  ui.focusCues = false             # (the ring of the picture before, by Tab)
  queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)
  view = proc () =
    # a focusable spot out of sight takes the focus first, so "Normal"
    # shows no focus and Tab gives it to the control
    discard interact(Id(0x5ec0ffee'u32), rect(-40, -40, 1, 1))
    if closeRequested(): cancelClose()       # (Esc and Back close the app otherwise)
    aimed = false
    hoverAfter = Rect()
    s.draw()
    if not aimed: target = ui.lastRect
  run(4)
  if s.settle > 0: settle(s.settle)
  # a screen as large as the content: nothing scrolls (and the picture is cut
  # down to what was drawn)
  for _ in 0 ..< 4:
    if not ui.pageOn and ui.pageMaxX == 0: break
    resize(W + (if ui.pageMaxX > 0: ui.pageMaxX + SbW + 8 else: 0),
           H + (if ui.pageOn: ui.pageMax + SbW + 8 else: 0), touchNow)
    run(4)
  let cx = target.x + min(target.w div 2, dp(24))
  let cy = target.y + target.h div 2
  case s.act
  of acClick:
    press(cx, cy)
    release(cx, cy)
    queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)
    run(3)
  of acDoubleClick:
    press(cx, cy)
    release(cx, cy)
    press(cx, cy, clicks = 2)
    release(cx, cy)
  of acRightClick:
    if touchNow:                         # a long press
      press(cx, cy)
      ticks += 800
      run(3)
      release(cx, cy)
    else:
      press(cx, cy, RightButton)
      release(cx, cy, RightButton)
  of acRest:
    queue.add Event(kind: MouseMoveEvent, x: cx, y: cy)
    run(2)
    ticks += 800
    run(3)
  of acType:
    press(cx, cy)
    release(cx, cy)
    typeText(s.typed)
  of acNone: discard
  if s.settle > 0 and s.act != acNone: settle(s.settle div 2)
  case st
  of ssFocused:
    queue.add Event(kind: KeyDownEvent, key: KeyTab)
    queue.add Event(kind: KeyUpEvent, key: KeyTab)
    run(3)
  of ssHover:
    queue.add Event(kind: MouseMoveEvent, x: cx, y: cy)
    run(3)
  of ssPressed:
    press(cx, cy)
    run(1)
  of ssOpen:
    press(cx, cy)
    release(cx, cy)
    if hoverAfter.w > 0:
      run(2)
      queue.add Event(kind: MouseMoveEvent, x: hoverAfter.x + hoverAfter.w div 2, y: hoverAfter.y + hoverAfter.h div 2)
      run(3)
  else: discard
  let file = s.fileOf(if lk.label.len > 0: lk.label else: $st)
  capture(outDir / file)
  # let go away from it, close what opened, put back what changed
  queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)
  queue.add Event(kind: MouseUpEvent, x: W + 50, y: H + 50, button: LeftButton)
  queue.add Event(kind: KeyDownEvent, key: KeyEsc)
  queue.add Event(kind: KeyUpEvent, key: KeyEsc)
  run(2)
  ui.popup = 0
  hideToast()
  hideSnackbar()
  if lk.off != nil: lk.off()
  ui.theme = classic
  setToolbarLook(blDefault)
  shotEnabled = true
  if s.reset != nil: s.reset()
  file

# ---- SHOTS_PROBE: every example tried with the mouse, the keys, the wheel and a finger ----------------

proc differ(a, b: seq[uint32]; still: seq[bool]): int =
  ## (how many pixels changed, those that change by themselves -- a caret's blink -- left out)
  if a.len != b.len: return a.len
  for i in 0 ..< a.len:
    if a[i] != b[i] and not still[i]: inc result

proc probeStart(s: Shot; touch: bool) =
  ## (the example drawn as for its picture: no focus, the mouse away, a screen as big as it)
  ui.popup = 0
  ui.focus = 0
  ui.focusCues = false
  resize(s.w, if touch: s.h * 3 div 2 else: s.h, touch)
  queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)
  view = proc () =
    discard interact(Id(0x5ec0ffee'u32), rect(-40, -40, 1, 1))
    if closeRequested(): cancelClose()
    aimed = false
    hoverAfter = Rect()
    s.draw()
    if not aimed: target = ui.lastRect
  run(4)
  if s.settle > 0: settle(min(s.settle, 300))
  for _ in 0 ..< 4:
    if not ui.pageOn and ui.pageMaxX == 0: break
    resize(W + (if ui.pageMaxX > 0: ui.pageMaxX + SbW + 8 else: 0),
           H + (if ui.pageOn: ui.pageMax + SbW + 8 else: 0), touchNow)
    run(4)

proc probeEnd(s: Shot) =
  queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)
  queue.add Event(kind: MouseUpEvent, x: W + 50, y: H + 50, button: LeftButton)
  queue.add Event(kind: KeyDownEvent, key: KeyEsc)
  queue.add Event(kind: KeyUpEvent, key: KeyEsc)
  run(2)
  ui.popup = 0
  hideToast()
  hideSnackbar()
  if s.reset != nil: s.reset()

proc steady(): tuple[px: seq[uint32]; still: seq[bool]] =
  ## (the screen, and which of its pixels change with time alone)
  run(2)
  let a = pixels
  ticks += 600
  run(2)
  result.px = pixels
  result.still = newSeq[bool](a.len)
  for i in 0 ..< a.len:
    if a[i] != pixels[i]: result.still[i] = true

const ActiveRoles = {arButton, arToggleButton, arCheckBox, arRadioButton, arSlider, arTextField,
                     arPasswordField, arComboBox, arTab, arListItem, arMenuItem, arLink, arSpinButton,
                     arTreeItem}

proc probe(s: Shot): string =
  ## One line: the example's tab stops, its focus ring, what the mouse over it, a click, the keys,
  ## the wheel and a finger do -- and its targets a finger can't hit well.
  var notes: seq[string]
  # the mouse
  probeStart(s, false)
  var (base, still) = steady()
  let cx = target.x + min(target.w div 2, dp(24))
  let cy = target.y + target.h div 2
  queue.add Event(kind: MouseMoveEvent, x: cx, y: cy)
  run(3)
  let hoverPx = differ(base, pixels, still)
  let hotOne = ui.hot != 0
  let cursorNow = ui.cursor
  queue.add Event(kind: MouseWheelEvent, y: -1)
  run(3)
  let wheelPx = differ(base, pixels, still)
  probeEnd(s)
  # the keys: Tab to it, its stops, what each key does
  probeStart(s, false)
  (base, still) = steady()
  var stops: seq[Id]
  for _ in 0 ..< 24:
    queue.add Event(kind: KeyDownEvent, key: KeyTab)
    queue.add Event(kind: KeyUpEvent, key: KeyTab)
    run(2)
    if ui.focus == Id(0x5ec0ffee'u32) or ui.focus == 0 or ui.focus in stops: break
    stops.add ui.focus
  probeEnd(s)
  var ringPx = 0
  var keys: seq[string]
  if stops.len > 0:
    for k in [KeySpace, KeyEnter, KeyDown, KeyRight, KeyEnd, KeyPageDown]:
      probeStart(s, false)
      queue.add Event(kind: KeyDownEvent, key: KeyTab)
      queue.add Event(kind: KeyUpEvent, key: KeyTab)
      run(2)
      var (before, still2) = steady()
      if k == KeySpace: ringPx = differ(base, before, still)
      queue.add Event(kind: KeyDownEvent, key: k)
      queue.add Event(kind: KeyUpEvent, key: k)
      run(3)
      if differ(before, pixels, still2) > 0: keys.add(($k).replace("Key", ""))
      probeEnd(s)
  # each control alone: a click and a finger's tap, a right click and a long press -- the same?
  accessKeep = true
  probeStart(s, false)
  discard steady()
  var nodes: seq[(string, Rect)]
  for n in accessLast:
    if n.role in ActiveRoles and nodeRect(n).w > 0 and nodeRect(n).h > 0 and nodes.len < 14:
      nodes.add (n.name, nodeRect(n))
  probeEnd(s)
  var tapDiffers, longDiffers: seq[string]
  for (name, r0) in nodes:
    var effect: array[2, array[2, int]]        # [mouse, finger][click, right click]
    for finger in countdown(1, 0):          # (the finger first: the example as it was drawn)
      for right in 0 .. 1:
        probeStart(s, finger == 1)
        let (b0, st0) = steady()
        # (the same control on the touch screen: found again by its name, its place may differ)
        var r = r0
        if finger == 1:
          r = Rect()
          for n in accessLast:
            if n.name == name and n.role in ActiveRoles: (r = nodeRect(n); break)
          if r.w <= 0 or r.y + r.h > H or r.x + r.w > W:
            effect[1] = [1, 1]                  # (not on the touch screen: nothing to compare)
            probeEnd(s)
            continue
        let x = r.x + r.w div 2
        let y = r.y + r.h div 2
        if right == 0:
          press(x, y)
          release(x, y)
        elif finger == 1:
          press(x, y)
          ticks += 800
          run(3)
          release(x, y)
        else:
          press(x, y, RightButton)
          release(x, y, RightButton)
        # (the mouse away: what stays is what the click did, not the hover)
        if finger == 0: queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)
        run(3)
        effect[finger][right] = differ(b0, pixels, st0)
        if existsEnv("SHOTS_PROBE_DEBUG"):
          echo "  ", name, " finger=", finger, " right=", right, " at ", x, ",", y, " in ", W, "x", H,
               " changed ", effect[finger][right]
        probeEnd(s)
    let nm = if name.len > 0: name[0 ..< min(name.len, 16)] else: "?"
    if effect[0][0] > 0 and effect[1][0] == 0: tapDiffers.add nm
    if effect[0][1] > 0 and effect[1][1] == 0: longDiffers.add nm
  # a finger: its targets, a tap
  probeStart(s, true)
  (base, still) = steady()
  var small: seq[string]
  for n in accessLast:
    if n.role notin ActiveRoles: continue
    let r = nodeRect(n)
    if r.w <= 0 or r.h <= 0: continue
    if min(r.w, r.h) < dp(36):
      small.add $n.role & " \"" & n.name[0 ..< min(n.name.len, 18)] & "\" " & $r.w & "x" & $r.h
  let tx = target.x + min(target.w div 2, dp(24))
  let ty = target.y + target.h div 2
  press(tx, ty)
  release(tx, ty)
  let tapPx = differ(base, pixels, still)
  # a finger that moves a little while pressing: still a tap, not a drag
  probeEnd(s)
  accessKeep = false
  if stops.len == 0: notes.add "no tab stop"
  elif ringPx == 0: notes.add "no focus seen"
  if hoverPx == 0: notes.add "no hover"
  if tapDiffers.len > 0: notes.add "TAP does nothing where a click does: " & tapDiffers.join(", ")
  if longDiffers.len > 0: notes.add "LONG PRESS does nothing where a right click does: " & longDiffers.join(", ")
  if small.len > 0: notes.add "small for a finger: " & small[0 ..< min(4, small.len)].join("; ") &
                              (if small.len > 4: " (+" & $(small.len - 4) & ")" else: "")
  result = s.name & "\t" & $stops.len & "\t" & (if ringPx > 0: "ring" else: "-") & "\t" &
           (if hoverPx > 0: "hover" elif hotOne: "hot" else: "-") & "\t" &
           (if wheelPx > hoverPx: "wheel" else: "-") & "\t" & keys.join(",") & "\t" &
           (if tapPx > 0: "tap" else: "-") & "\t" & ($cursorNow).replace("cur", "") & "\t" & notes.join(" | ")

proc slug(s: string; used: var CountTable[string]): string =
  ## The anchor GitHub gives a heading.
  for c in s.toLowerAscii:
    if c in {'a'..'z', '0'..'9', '-', '_'}: result.add c
    elif c == ' ': result.add '-'
    elif ord(c) >= 128: result.add c
  let n = used[result]
  used.inc result
  if n > 0: result.add "-" & $n

proc pictureTables(s: Shot; outDir: string; count: var int): string =
  ## The pictures of an example: the three of every control, then its other
  ## states; or one for each of its looks.
  proc table(heads, cells: seq[string]): string =
    "| " & heads.join(" | ") & " |\n|" & heads.mapIt("---").join("|") & "|\n| " &
      cells.join(" | ") & " |\n\n"
  if s.noPicture.len > 0:
    return "*" & s.noPicture & "*\n\n"
  var looksPart = ""
  if s.looks.len > 0:
    var heads, cells: seq[string]
    for lk in s.looks:
      let file = shoot(s, ssNormal, outDir, lk)
      heads.add lk.label
      cells.add "![" & s.title & ": " & lk.label & "](controls/" & file & ")"
      inc count
    # two pictures a row: the looks are big
    var i = 0
    while i < heads.len:
      looksPart.add table(heads[i ..< min(i + 2, heads.len)], cells[i ..< min(i + 2, cells.len)])
      i += 2
    if not s.both: return looksPart
  var heads, cells, moreH, moreC: seq[string]
  for st in s.states:
    let file = shoot(s, st, outDir)
    let cell = "![" & s.title & ", " & ($st).toLowerAscii & "](controls/" & file & ")"
    if st in {ssNormal, ssTouch, ssDark}:
      heads.add $st
      cells.add cell
    else:
      moreH.add $st
      moreC.add cell
    inc count
  if heads.len > 0: result.add table(heads, cells)
  if moreH.len > 0:
    result.add "More states:\n\n" & table(moreH, moreC)
  if looksPart.len > 0: result.add "In the newer looks:\n\n" & looksPart

proc section(s: Shot; api: Table[string, seq[ApiDoc]]; outDir: string; count: var int): string =
  ## (one example's part of the guide: its title, what it is, its pictures, its code, its API)
  result.add "### " & s.title & "\n\n"
  if s.about.len > 0: result.add s.about & "\n\n"
  result.add pictureTables(s, outDir, count)
  var code = cleanCode(s.code)
  let decls = cleanCode(s.decls)
  if decls.len > 0: code = decls & "\n\n" & code
  result.add "```nim\n" & code & "\n```\n\n"
  var sigs = ""
  var shown: seq[string]
  for a in s.apis:
    if a in shown: continue
    shown.add a
    for d in apiOf(api, a):
      sigs.add "```nim\n" & d.sig & "\n```\n\n"
      if d.doc.len > 0: sigs.add docText(d.doc) & "\n\n"
  if sigs.len > 0: result.add "**API**\n\n" & sigs

# ---- SHOTS_PARTS: every example in every look, both ways, drawn in part and whole ---------------------

privateAccess(typeof(ui))

# (SHOTS_PARTS_GPU=1: drawn by the graphics card, off the screen (EGL) -- in part and whole --, and what it draws beside
# what the processor does)
var partsEgl: Egl
var partsGpu, partsEglOn = false

proc seen(): seq[uint32] = (if partsGpu and drawnWithGpu(): gpuSnapshot() else: pixels)

proc startPartsGpu() =
  putEnv("RETRO_GPU", "1")
  gpuPassesWait = true                 # (the card's passes waited for, not drawn the cheaper way till they are made)
  partsEglOn = partsEgl.openOffscreen(1600, 1400)
  if not partsEglOn:
    echo "SHOTS_PARTS_GPU: no graphics card to be had here"
    quit 1
  eglload.current = partsEgl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool =
      if not partsEglOn:
        partsEglOn = partsEgl.openOffscreen(1600, 1400)
        eglload.current = partsEgl
      partsEglOn,
    stopGpu: proc () =                 # (closed, as a window's is: a software driver keeps what a living one made)
      if partsEglOn: partsEgl.close()
      partsEglOn = false,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name), gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0, gpuReady: proc (): bool = true, gpuBufferAge: proc (): int = 1,
    swapGpuDamage: proc (rects: openArray[Rect]): bool = true)
  partsGpu = true

proc besides(a, b: seq[uint32]; by: int): tuple[n, first, worst: int] =
  ## (how many pixels of two pictures are more than `by` apart)
  if a.len != b.len: return (a.len, 0, 255)
  for i in 0 ..< a.len:
    if a[i] == b[i]: continue
    var d = 0
    for k in [0, 8, 16]: d = max(d, abs(int((a[i] shr k) and 255) - int((b[i] shr k) and 255)))
    if d <= by: continue
    if result.n == 0: result.first = i
    result.worst = max(result.worst, d)
    inc result.n

proc savePpm(path: string; px: seq[uint32]; w, h: int) =
  var f = open(path, fmWrite)
  f.write "P6\n" & $w & " " & $h & "\n255\n"
  for v in px: f.write chr(int((v shr 16) and 255)) & chr(int((v shr 8) and 255)) & chr(int(v and 255))
  f.close()

proc nextWords(): seq[(string, string)] =
  ## (the words drawn right beside each other on a line, left one first: a number drawn a digit at a time)
  type Bit = tuple[r: Rect; s: string]
  var bits: seq[Bit]
  for w in shownWords():
    if w.s.strip.len in 1 .. 60 and w.s.allIt(it in {' ' .. '~'}): bits.add (w.r, w.s)
  if bits.len > 900: return
  for a in bits:
    for b in bits:
      if a.r.y == b.r.y and a.r.h == b.r.h and abs(b.r.x - a.r.x - a.r.w) <= 1 and a.r.w > 0: result.add (a.s, b.s)

proc partsOf(s: Shot; look: UiLook; dark, rtl: bool; steps: int; words: var seq[(string, string)]; dump: string): seq[string] =
  ## (one example in one look and direction, tried: each finding a line)
  uiLook = look
  ui.theme = if dark: lookSchemes(look).dark else: lookSchemes(look).light
  setRightToLeft(rtl)
  if partsGpu: setGpuMode(gmGpu)
  probeStart(s, false)
  invalidate()
  run(2)
  words = nextWords()
  var h = 17'i64
  for c in s.name: h = (h * 31 + ord(c)) and 0xFFFFFFF
  var rnd = initRand(h * 100 + int64(ord(look)) * 2 + int64(ord(rtl)) + 1)
  accessKeep = true
  run(1)
  var places: seq[Rect]
  for n in accessLast:
    let q = nodeRect(n)
    if n.role in ActiveRoles and q.w > 0 and q.h > 0 and places.len < 30: places.add q
  accessKeep = false
  for step in 0 ..< steps:
    var (x, y) = (rnd.rand(W - 1), rnd.rand(H - 1))
    if places.len > 0 and rnd.rand(2) > 0:
      let q = places[rnd.rand(places.high)]
      (x, y) = (clamp(q.x + rnd.rand(q.w - 1), 0, W - 1), clamp(q.y + rnd.rand(q.h - 1), 0, H - 1))
    var what = ""
    case rnd.rand(8)
    of 0, 1:
      what = "a click at " & $x & "," & $y
      press(x, y)
      queue.add Event(kind: MouseUpEvent, x: x, y: y, button: LeftButton)
    of 2, 3:
      what = "the pointer to " & $x & "," & $y
      queue.add Event(kind: MouseMoveEvent, x: x, y: y)
    of 4, 5:
      what = "the wheel at " & $x & "," & $y
      queue.add Event(kind: MouseMoveEvent, x: x, y: y)
      queue.add Event(kind: MouseWheelEvent, x: 0, y: (if rnd.rand(2) == 0: 1 else: -1))
    of 6:
      let k = [KeyTab, KeyDown, KeyUp, KeyRight, KeyLeft, KeyPageDown, KeyHome, KeyEnd, KeySpace][rnd.rand(8)]
      what = "the key " & $k
      queue.add Event(kind: KeyDownEvent, key: k)
      queue.add Event(kind: KeyUpEvent, key: k)
    of 7:
      what = "a drag from " & $x & "," & $y
      press(x, y)
      let (x2, y2) = (clamp(x + rnd.rand(120) - 60, 0, W - 1), clamp(y + rnd.rand(120) - 60, 0, H - 1))
      queue.add Event(kind: MouseMoveEvent, x: x2, y: y2)
      run(1)
      queue.add Event(kind: MouseUpEvent, x: x2, y: y2, button: LeftButton)
    else:
      what = "Esc"
      queue.add Event(kind: KeyDownEvent, key: KeyEsc)
      queue.add Event(kind: KeyUpEvent, key: KeyEsc)
    run(1 + rnd.rand(3))
    if W > 1600 or H > 1400: break
    # (the frame as it stands, from the same commands: drawn whole)
    # (in part first: a frame with an input waiting is laid out and left for the next one)
    discard present(ui.devW, ui.devH, false)
    if partsGpu:                       # (pictures over a frame's upload budget come with the next ones)
      for _ in 0 ..< 4: discard present(ui.devW, ui.devH, false)
    let part = seen()
    discard present(ui.devW, ui.devH, true)
    let whole = seen()
    if part != whole:
      let d = besides(part, whole, 2)              # (a shade where a light's steps begin elsewhere)
      if d.n > 0:
        result.add "drawn in part is not drawn whole after step " & $step & ", " & what & ": " & $d.n & " pixels, the first at " &
                   $(d.first mod W) & "," & $(d.first div W) & ", by " & $d.worst
        if dump.len > 0:
          savePpm(dump & "-part.ppm", part, W, H)
          savePpm(dump & "-whole.ppm", whole, W, H)
        break
    if partsGpu and step mod 6 == 5 and s.name notin ["picture", "tilemap", "landmap", "videoview", "aboutbox", "speedlog", "view3d"]:
      # (the first load or play by themselves, the last two say who draws. The same moment by the processor: once what
      # glides has come to rest)
      queue.setLen(0)
      run(60)
      invalidate()
      run(2)
      let resting = seen()
      os.sleep 40                                  # (a picture on its way from another thread: not at rest)
      run(2)
      if resting != seen(): continue
      if not drawnWithGpu():
        result.add "the graphics card does not draw it"
        break
      var byGpu, byCpu: seq[uint32]
      for turn in 1 .. 5:
        byGpu = seen()
        setGpuMode(gmCpu)
        ticks -= 32
        invalidate()
        run(2)
        discard present(ui.devW, ui.devH, true)    # (a frame that asks for another at once is laid out and not shown)
        byCpu = seen()
        # (0.99.63: pixels only the card had, a file's preview, are read again by another thread: waited for)
        for _ in 1 .. 20:
          backgroundQuiet(500)
          os.sleep 20
          run(2)
          discard present(ui.devW, ui.devH, true)
          let later = seen()
          if later == byCpu: break
          byCpu = later
        setGpuMode(gmGpu)
        ticks -= 32
        invalidate()
        run(2)
        # (0.99.61: by the card once more: another picture than before is one that came between the two, from a thread of a
        # busy machine -- a file's preview --, and it is done again)
        if besides(byGpu, seen(), 64).n == 0: break
        os.sleep 100 * turn
      let d = besides(byGpu, byCpu, 64)
      if d.n > max(80, W * H div 400):
        result.add "the graphics card's is not the processor's after step " & $step & ", " & what & ": " & $d.n &
                   " pixels, the first at " & $(d.first mod W) & "," & $(d.first div W) & ", by " & $d.worst
        if dump.len > 0:
          savePpm(dump & "-gpu.ppm", byGpu, W, H)
          savePpm(dump & "-cpu.ppm", byCpu, W, H)
        break
  probeEnd(s)
  setRightToLeft(false)

type Says = seq[tuple[who, how: string; now: float; slides: bool]]

proc saysNow(): Says =
  ## (what a screen reader is told of the example: each control's role and name, its value and state)
  accessKeep = true
  run(2)
  for n in accessLast:
    let st = n.states - {asFocused, asFocusable, asDefault}
    result.add (($n.role)[2 .. ^1] & " \"" & n.name & "\"", n.value & " " & $st, n.now, n.role == arSlider)
  accessKeep = false

proc effect(a, b: Says): seq[string] =
  ## (what a press changed: which controls, came and went; a slider with its value -- the others with their names: a check
  ## box on in one pass is off in the other)
  if a.len != b.len: return @[(if b.len > a.len: "something opened" else: "something closed")]
  for i in 0 ..< a.len:
    if a[i].who != b[i].who: result.add a[i].who & " is " & b[i].who
    elif a[i].how != b[i].how or a[i].now != b[i].now:
      result.add a[i].who & (if a[i].slides: " to " & $int(b[i].now) else: "")

proc aside(f: proc (): string): string =
  ## (`f` in a copy of this program: what it does stays there; what it says is read back. "" when it does not end)
  when defined(posix):
    var ends: array[2, cint]
    if posix.pipe(ends) != 0: return
    let pid = posix.fork()
    if pid == 0:
      let s = try: f() except CatchableError: "stopped: " & getCurrentExceptionMsg()
      if s.len > 0: discard posix.write(ends[1], unsafeAddr s[0], min(s.len, 60000))
      posix.exitnow(0)
    discard posix.close(ends[1])
    var buf = newString(4096)
    var p = TPollfd(fd: ends[0], events: posix.POLLIN)
    while true:
      if posix.poll(addr p, 1, 8000) <= 0:
        discard posix.kill(pid, posix.SIGKILL)
        break
      let n = posix.read(ends[0], addr buf[0], buf.len)
      if n <= 0: break
      result.add buf[0 ..< n]
    discard posix.close(ends[0])
    var st: cint
    discard posix.waitpid(pid, st, 0)

const KeepsSides = ["codeedit", "canvas2d", "maskededit", "landmap", "mapview", "tilemap", "regionmap", "videoview", "audioview", "tabview",
                   "timepicker", "datewheels",             # (these two: hours before minutes in every language)
                   "offscreen"]                            # (its button is in a picture, drawn elsewhere)
  ## (what is in them stays as it is: its places are not turned over)

proc pressedBoth(s: Shot; look: UiLook): seq[string] =
  ## (each control of the example pressed a third of the way in from its own start, left to right and right to left, each
  ## time from the example as it begins: the same thing happens; then the arrow key that goes on -- Right, or Left --: the
  ## same again; and each is as far from its side as the other way)
  var said: array[2, seq[(string, int, string)]]
  for rtl in [false, true]:
    var k = 0
    while k < 24:
      let at = k
      let way = rtl
      let got = aside(proc (): string =
        uiLook = look
        ui.theme = lookSchemes(look).light
        setRightToLeft(way)
        probeStart(s, false)
        accessKeep = true
        run(2)
        var places: seq[(string, Rect)]
        for n in accessLast:
          let q = nodeRect(n)
          if n.role in ActiveRoles and q.w > 0 and q.h > 0: places.add (($n.role)[2 .. ^1] & " \"" & n.name & "\"", q)
        accessKeep = false
        if at >= places.len: return "\1"
        let (what, q) = places[at]
        let turned = way and (s.name notin KeepsSides or s.name in ["timepicker", "datewheels"])
        let x = if turned: q.x + q.w - 1 - q.w div 3 else: q.x + q.w div 3
        let before = saysNow()
        press(x, q.y + q.h div 2)
        release(x, q.y + q.h div 2)
        queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)
        run(30)
        let e = effect(before, saysNow())
        # (the arrow that goes on)
        let then = saysNow()
        queue.add Event(kind: KeyDownEvent, key: (if way: KeyLeft else: KeyRight))
        queue.add Event(kind: KeyUpEvent, key: (if way: KeyLeft else: KeyRight))
        run(30)
        let on = effect(then, saysNow())
        let place = (if s.name in KeepsSides: 0 elif way: W - q.x - q.w else: q.x)
        what & "\1" & $place & "\1" & (if e.len == 0: "nothing" else: e[0 ..< min(4, e.len)].join(", ")) &
          "; the arrow on: " & (if on.len == 0: "nothing" else: on[0 ..< min(4, on.len)].join(", ")))
      let bits = got.split('\1')
      if got.len == 0: said[ord(rtl)].add ("?", 0, "it did not end")
      elif bits[0].len == 0 or bits.len < 3: break
      else: said[ord(rtl)].add (bits[0], parseInt(bits[1]), bits[2])
      inc k
  if said[0].len != said[1].len:
    result.add $said[0].len & " controls left to right, " & $said[1].len & " right to left"
  for i in 0 ..< min(said[0].len, said[1].len):
    let (l, r) = (said[0][i], said[1][i])
    if s.name in ["duallist", "keymap"] and l[1] == r[1]: continue     # (">" is "<" there; a key is named by its own name)
    if l[0] != r[0] or l[2] != r[2]:
      result.add l[0] & " pressed: " & l[2] & " // right to left, " & (if r[0] != l[0]: r[0] & ": " else: "") & r[2]
    elif abs(l[1] - r[1]) > 2:
      result.add l[0] & " is " & $l[1] & " from its side, right to left " & $r[1]

proc strangeScheme(second, dark: bool): Theme =
  ## (a scheme no color of which is in the other)
  template c(a, b, d, e: int): Color =
    let v = if dark: (if second: e else: d) elif second: b else: a
    color((v shr 16) and 255, (v shr 8) and 255, v and 255)
  result = harmonyScheme(c(0x00807A, 0xB03A92, 0x34D3B2, 0xFF9AD8), c(0xF4EEE0, 0xD6E8F6, 0x10181C, 0x2A1420),
                         c(0x1E2234, 0x46100F, 0xE2ECE9, 0xFFE9C8), dark)
  result.good = c(0x14783C, 0x005A6E, 0x5AD282, 0x5AD2E6)
  result.warn = c(0x966400, 0x7A3C78, 0xF0BE46, 0xF0A0FA)
  result.bad = c(0xB42D28, 0x8C1464, 0xFF8278, 0xFFB450)
  result.info = c(0x2850AA, 0x505014, 0x82AAFF, 0xC8C85A)
  result.goodBack = c(0xD2EBD7, 0xC8E6E1, 0x143C23, 0x0A3C46)
  result.warnBack = c(0xFAE6BE, 0xEBD2EB, 0x46370F, 0x412341)
  result.badBack = c(0xFAD7D2, 0xF0C8DC, 0x50231E, 0x503214)
  result.infoBack = c(0xD7E1FA, 0xE1E1BE, 0x1E2D55, 0x373714)

const OwnColors = ["qrcode", "barcode"]
  ## (their colors are what they are: a photo, a flag, black bars a scanner reads)

proc sameInBoth(s: Shot; look: UiLook; dark: bool): string =
  ## (the colors example `s` has in both schemes, a line each: the color, how many pixels of how many, where)
  var two: array[2, seq[uint32]]
  for k in 0 .. 1:
    uiLook = look
    ui.theme = strangeScheme(k == 1, dark)
    probeStart(s, false)
    two[k] = steady().px
    probeEnd(s)
  if two[0].len != two[1].len: return "?\t0\t0\t0,0"
  var same: OrderedTable[uint32, tuple[n, at: int]]
  for i in 0 ..< two[0].len:
    if ((two[0][i] xor two[1][i]) and 0xFFFFFF) == 0:
      let e = addr same.mgetOrPut(two[0][i] and 0xFFFFFF, (0, i))
      inc e.n
  for c, e in same:
    let (r, g, b) = (int(c shr 16), int((c shr 8) and 255), int(c and 255))
    if e.n >= 10 and max(r, max(g, b)) - min(r, min(g, b)) > 24:      # (a gray, a white: a look's own shine, its shadows)
      if result.len > 0: result.add "\n"
      result.add toHex(int(c), 6) & "\t" & $e.n & "\t" & $two[0].len & "\t" & $(e.at mod W) & "," & $(e.at div W)

proc schemesMain(outTo: string; only: seq[string]) =
  setSmoothScrolling(false)
  var lines = @["name\tlook\tcolor\tpixels\tof\tat"]
  var tried = 0
  for s in shots:
    if only.len > 0 and s.name notin only: continue
    if s.noPicture.len > 0 or s.name in OwnColors: continue
    if existsEnv("SHOTS_VERBOSE"): echo s.name
    for look in UiLook:
      for d in 0 .. 1:
        let dark = d == 1
        inc tried
        let said = sameInBoth(s, look, dark)
        for l in said.splitLines:
          if l.len == 0: continue
          lines.add s.name & "\t" & $look & (if dark: " dark" else: "") & "\t" & l
  uiLook = lookClassic
  ui.theme = Classic
  writeFile(outTo, lines.join("\n") & "\n")
  # (to be read by eye: most are an example's own -- a photo, a chart's colors --, which no list here can tell)
  echo tried, " times an example drawn in two schemes; ", lines.len - 1, " colors the same in both, in ", outTo
  removeDir(sampleRoot)

proc bothMain(outTo: string; only: seq[string]) =
  setSmoothScrolling(false)
  var lines = @["name\tlook\tfinding"]
  var tried = 0
  for s in shots:
    if only.len > 0 and s.name notin only: continue
    if s.noPicture.len > 0: continue
    if existsEnv("SHOTS_VERBOSE"): echo s.name
    for look in [lookClassic, lookLumen]:
      inc tried
      for f in pressedBoth(s, look):
        lines.add s.name & "\t" & $look & "\t" & f
        echo "  ", lines[^1].replace("\t", ", ")
  uiLook = lookClassic
  ui.theme = Classic
  writeFile(outTo, lines.join("\n") & "\n")
  echo tried, " times an example pressed both ways; ", lines.len - 1, " findings in ", outTo
  removeDir(sampleRoot)
  if lines.len > 1: quit 1

proc partsMain(outTo: string; only: seq[string]) =
  setSmoothScrolling(false)
  scrollMovesAlways = true
  let steps = parseInt(getEnv("SHOTS_PARTS_STEPS", "12"))
  if getEnv("SHOTS_PARTS_GPU") == "1": startPartsGpu()
  let oneLook = getEnv("SHOTS_PARTS_LOOK")
  let dumps = getEnv("SHOTS_PARTS_DUMP")
  if dumps.len > 0: createDir(dumps)
  var lines = @["name\tlook\tway\tfinding"]
  var tried = 0
  for s in shots:
    if only.len > 0 and s.name notin only: continue
    if s.noPicture.len > 0: continue
    if existsEnv("SHOTS_VERBOSE"): echo s.name
    for look in UiLook:
      if oneLook.len > 0 and $look != oneLook: continue
      var words: array[2, seq[(string, string)]]
      for rtl in [false, true]:
        let dark = (tried div 2) mod 2 == 1
        inc tried
        let at = s.name & "\t" & $look & (if dark: " dark" else: "") & "\t" & (if rtl: "right to left" else: "left to right") & "\t"
        for f in partsOf(s, look, dark, rtl, steps, words[ord(rtl)],
                         (if dumps.len > 0: dumps / (s.name & "-" & $look & (if rtl: "-rtl" else: "")) else: "")):
          lines.add at & f
          echo "  ", lines[^1].replace("\t", ", ")
      var turned: seq[string]
      for (a, b) in words[0]:
        if a != b and (a, b) notin words[1] and (b, a) in words[1] and (a & b) notin turned: turned.add a & b
      if turned.len > 0 and s.name notin ["bars3d", "gantt"]:       # (the numbers over its bars, two months side by side: they change sides)
        lines.add s.name & "\t" & $look & "\tright to left\tdrawn in pieces, turned over: " & turned[0 ..< min(6, turned.len)].join(", ")
        echo "  ", lines[^1].replace("\t", ", ")
  uiLook = lookClassic
  ui.theme = Classic
  writeFile(outTo, lines.join("\n") & "\n")
  echo tried, " times an example tried in a look; ", lines.len - 1, " findings in ", outTo
  removeDir(sampleRoot)
  if lines.len > 1: quit 1

proc main() =
  let outDir = "docs" / "controls"
  let only = getEnv("SHOTS_ONLY").split(',').filterIt(it.len > 0)
  createDir(outDir)
  # (the old pictures cleared only when new ones are made: not for SHOTS_IDLE's, SHOTS_PROBE's,
  # SHOTS_COST's, SHOTS_AUDIT's or SHOTS_INKS's runs, which make none here)
  if only.len == 0 and getEnv("SHOTS_IDLE").len == 0 and getEnv("SHOTS_PROBE").len == 0 and
     getEnv("SHOTS_COST").len == 0 and getEnv("SHOTS_AUDIT").len == 0 and getEnv("SHOTS_INKS").len == 0 and
     getEnv("SHOTS_PARTS").len == 0 and getEnv("SHOTS_BOTH").len == 0 and getEnv("SHOTS_SCHEMES").len == 0:
    for f in walkFiles(outDir / "*.png"): removeFile(f)
  fakeDriver()
  pixels = newSeq[uint32](W * H)
  view = proc () = discard
  startApp("shots", W, H)
  if getEnv("SHOTS_IDLE").len > 0:
    # (SHOTS_IDLE=file, 0.97: each example drawn, then left alone -- what still asks for frames
    # at rest written there, a line each: its name and what asked; tests/test_idle.nim reads it)
    var lines: seq[string]
    whyFrames = true
    for s in shots:
      if only.len > 0 and s.name notin only: continue
      if s.noPicture.len > 0: continue
      view = s.draw
      settle(s.settle)
      run(8)
      # (half a minute later: what a control does a while after it is shown -- a caret's
      # blinking, a bar's fading -- is over)
      ticks += 30_000
      run(3)
      ui.wakeAt = 0
      ui.redraw = false
      wakeWhat = ""
      run(3)
      if ui.redraw or ui.wakeAt > 0:
        lines.add s.name & "	" & (if ui.redraw: "ui.redraw at " & redrawSite.file & ":" & $redrawSite.line
                                   elif wakeWhat.len > 0: wakeWhat
                                   else: "wakeIn at " & wakeSite.file & ":" & $wakeSite.line)
    writeFile(getEnv("SHOTS_IDLE"), lines.join("\n") & (if lines.len > 0: "\n" else: ""))
    echo shots.len, " examples left alone; ", lines.len, " still asking for frames"
    removeDir(sampleRoot)
    return
  if getEnv("SHOTS_PARTS").len > 0:
    partsMain(getEnv("SHOTS_PARTS"), only)
    return
  if getEnv("SHOTS_SCHEMES").len > 0:
    schemesMain(getEnv("SHOTS_SCHEMES"), only)
    return
  if getEnv("SHOTS_BOTH").len > 0:
    bothMain(getEnv("SHOTS_BOTH"), only)
    return
  let costOut = getEnv("SHOTS_COST")
  if costOut.len > 0:
    # (SHOTS_COST=file, 0.99.27: each example's own work a frame at rest and drawn whole, its
    # allocations a frame at rest; a line each, the most costly first)
    type Cost = tuple[name: string; w, h: int; restUs, wholeUs, viewUs, allocs: float]
    var costs: seq[Cost]
    proc median(v: var seq[float]): float =
      v.sort()
      if v.len == 0: 0.0 else: v[v.len div 2]
    for s in shots:
      if only.len > 0 and s.name notin only: continue
      if s.noPicture.len > 0: continue
      resize(s.w, s.h, false)
      var viewTook = 0.0
      let draw = s.draw
      view = proc () =
        let t0 = epochTime()
        draw()
        viewTook = (epochTime() - t0) * 1e6
      settle(s.settle)
      run(8)
      var rest = newSeqOfCap[float](60)            # (made before: not counted)
      var views = newSeqOfCap[float](60)
      var whole = newSeqOfCap[float](20)
      let a0 = getAllocStats()
      for i in 0 ..< 60:
        let t0 = epochTime()
        run(1)
        rest.add (epochTime() - t0) * 1e6
        views.add viewTook
      let a1 = getAllocStats()
      for i in 0 ..< 20:
        invalidate()
        let t0 = epochTime()
        run(1)
        whole.add (epochTime() - t0) * 1e6
      let ds = $(a1 - a0)               # ("(allocCount: n, deallocCount: m)": its fields are private)
      let at = ds.find("allocCount: ") + 12
      var e = at
      while e < ds.len and ds[e] in Digits: inc e
      let allocs = (try: float(parseInt(ds[at ..< e])) except ValueError: 0.0) / 60
      costs.add (s.name, s.w, s.h, median(rest), median(whole), median(views), allocs)
      if s.reset != nil: s.reset()
    costs.sort(proc (x, y: Cost): int = cmp(y.restUs, x.restUs))
    var lines = @["name\tw\th\trestUs\tviewUs\twholeUs\tallocsPerFrame"]
    for c in costs:
      lines.add c.name & "\t" & $c.w & "\t" & $c.h & "\t" & formatFloat(c.restUs, ffDecimal, 1) & "\t" &
                formatFloat(c.viewUs, ffDecimal, 1) & "\t" & formatFloat(c.wholeUs, ffDecimal, 1) & "\t" &
                formatFloat(c.allocs, ffDecimal, 2)
    writeFile(costOut, lines.join("\n") & "\n")
    echo costs.len, " examples measured into ", costOut
    removeDir(sampleRoot)
    return
  let inksOut = getEnv("SHOTS_INKS")
  if inksOut.len > 0:
    # (SHOTS_INKS=file, 0.99.46: each example in the six looks, light and dark, its words measured on
    # what is under them (tests/inkfaults); a grayed word -- what can't be used now -- is let be, and
    # what is not the scheme's: below. Ends with 1 when a word of a control does not read.)
    const content = ["datewheels", "wheelpicker", "postershelf", "bars3d", "schemeeditor", "appicon", "icons",
                     "herobanner", "backdropheader", "buttonat", "aboutbox", "splashbox", "emptystate", "bottomsheet", "panesheet",
                     "drawer", "quicklook", "clockface"]
      ## (rows fading at a wheel's ends, words on a picture or a gradient, numbers a 3D bar stands
      ## before, a scheme being made, the page dimmed behind a sheet, a big faint symbol)
    const systems = [color(0, 136, 255), color(52, 199, 89), color(232, 178, 58), color(70, 110, 170),
                     color(74, 144, 226), color(236, 136, 24), color(86, 86, 86), color(34, 119, 240),
                     color(34, 116, 240)]
      ## (iOS's blue on its tab bar's veil, white on its green bubble and its orange tile and its iOS 6 glyphs lit from above, the pictures' own
      ## colors: a yellow folder, a blue computer, an orange flag -- told by their shapes)
    when defined(retroInkCheck):
      var bad = 0
      var lines = @["name\tlook\tscheme\twords\tratio\tink\tface"]
      var read = 0
      for s in shots:
        if only.len > 0 and s.name notin only: continue
        if s.noPicture.len > 0: continue
        for lk in [lookClassic, lookGlass, lookGloss, lookHarmony, lookWeb, lookLumen]:
          for dark in [false, true]:
            uiLook = lk
            ui.theme = if dark: lookSchemes(lk).dark else: lookSchemes(lk).light
            resize(s.w, s.h, getEnv("SHOTS_INKS_TOUCH") == "1")
            queue.add Event(kind: MouseMoveEvent, x: W + 50, y: H + 50)     # (no hint over the words)
            view = s.draw
            invalidate()
            run(4)
            if s.settle > 0: settle(s.settle)
            run(2)
            let (n, faults) = inkFaults(pixels, s.w, s.h, proc () = (invalidate(); run(1)), onGlossBar = lk == lookGloss)
            read += n
            for f in faults:
              if f.ink != ui.theme.gray:
                if s.name notin content and f.ink notin systems and f.face notin [color(48, 192, 88), color(224, 144, 48)] and f.ratio < 2.95:
                  inc bad
                  echo "  ", s.name, ", ", $lk, if dark: " dark" else: "", ": \"", f.s, "\" ", formatFloat(f.ratio, ffDecimal, 1), " to 1"
                lines.add [s.name, $lk, if dark: "dark" else: "light", f.s, formatFloat(f.ratio, ffDecimal, 1),
                           $f.ink, $f.face].join("\t")
            if s.reset != nil: s.reset()
      writeFile(inksOut, lines.join("\n") & "\n")
      echo read, " lines of words read; ", lines.len - 1, " under 3 to 1, in ", inksOut, "; ", bad, " of controls"
      removeDir(sampleRoot)
      if bad > 0: quit 1
    else: echo "SHOTS_INKS: build this with -d:retroInkCheck"
    removeDir(sampleRoot)
    return
  let auditOut = getEnv("SHOTS_AUDIT")
  if auditOut.len > 0:
    # (SHOTS_AUDIT=file, 0.99.34: each example drawn in Classic, Glass, Gloss and Harmony, in each
    # one's light and dark schemes, and looked at: a dark scheme drawn as the light one (the
    # control keeps colours of its own), a dark scheme with a light page in it, a picture with
    # nothing to see (all of one shade), the frame left asking for more (it never rests). A line
    # each finding: name, look, scheme, what; the counts at the end.)
    const content = ["herobanner", "tilemap", "landmap", "canvas", "canvas2d", "canvas2dpainter", "reportview",
                     "pdfview", "sprites", "texture", "appicon", "qrcode", "codesread", "videoview",
                     "clockface", "mobilestyle", "actionsheet", "slidetoconfirm", "schemeeditor"]
      ## (what they show is the app's, not the scheme's: a picture, a map, a page of paper, a code a
      ## camera reads -- dark on light --, an app's own colours (`MobileStyle`), a light clock and a
      ## dark one side by side; iOS 6's own silver action sheet and knob on black in Gloss; 0.99.35:
      ## the scheme editor's card, drawn in the scheme being made -- a light one on a dark page)
    proc luma(c: uint32): int =
      (int((c shr 16) and 255) * 299 + int((c shr 8) and 255) * 587 + int(c and 255) * 114) div 1000
    proc edges(px: seq[uint32]; w, h: int): seq[bool] =
      ## (where the picture's shade jumps: its shapes, whatever their colours)
      result = newSeq[bool](px.len)
      for y in 0 ..< h - 1:
        for x in 0 ..< w - 1:
          let l = luma(px[y * w + x])
          result[y * w + x] = abs(l - luma(px[y * w + x + 1])) > 40 or abs(l - luma(px[(y + 1) * w + x])) > 40
    let shapesOut = getEnv("SHOTS_AUDIT_SHAPES")
    var shapeLines: seq[string]
    var lines = @["name\tlook\tscheme\tfinding"]
    var tried = 0
    # (0.99.46: the Web and Lumen looks too. SHOTS_AUDIT_LOOK=lumen: that look alone;
    # SHOTS_AUDIT_ALL=folder: every picture kept there, to look at a look whole)
    var lks = @[lookClassic, lookGlass, lookGloss, lookHarmony, lookWeb, lookLumen]
    let oneLook = getEnv("SHOTS_AUDIT_LOOK")
    if oneLook.len > 0: lks = lks.filterIt($it == oneLook)
    let allTo = getEnv("SHOTS_AUDIT_ALL")
    if allTo.len > 0: createDir(allTo)
    for s in shots:
      if only.len > 0 and s.name notin only: continue
      if s.noPicture.len > 0: continue
      var classicEdges: seq[bool]
      for lk in lks:
        var light: seq[uint32]
        for dark in [false, true]:
          uiLook = lk
          ui.theme = if dark: lookSchemes(lk).dark else: lookSchemes(lk).light
          resize(s.w, s.h, false)       # (each look at a computer's sizes: their shapes compared)
          view = s.draw
          invalidate()
          run(4)
          if s.settle > 0: settle(s.settle)
          run(2)
          inc tried
          if allTo.len > 0: capture(allTo / (s.name & "-" & $lk & (if dark: "-dark" else: "") & ".png"))
          let before = lines.len
          let scheme = if dark: "dark" else: "light"
          var lo = 255
          var hi = 0
          var bright = 0
          for c in pixels:
            let l = luma(c)
            lo = min(lo, l)
            hi = max(hi, l)
            if l > 200: inc bright
          let n = max(1, pixels.len)
          if hi - lo < 24:
            lines.add s.name & "\t" & $lk & "\t" & scheme & "\tnothing to see: all of one shade (" & $lo & ".." & $hi & ")"
          if dark and bright * 100 div n > 45:
            lines.add s.name & "\t" & $lk & "\t" & scheme & "\ta light page in the dark scheme: " &
                      $(bright * 100 div n) & "% of it light"
          if not dark and shapesOut.len > 0 and lk != lookClassic and s.w * s.h == pixels.len:
            # (SHOTS_AUDIT_SHAPES=file: drawn in a newer look with Classic's very shapes -- its
            # outlines where Classic's are, nothing rounded --: a control the look forgot)
            let e = edges(pixels, s.w, s.h)
            if lk == lookGlass or classicEdges.len == e.len:
              var both, either = 0
              for i in 0 ..< e.len:
                if e[i] and classicEdges[i]: inc both
                if e[i] or classicEdges[i]: inc either
              if either > 200 and both * 100 div either >= 92:
                shapeLines.add s.name & "\t" & $lk & "\t" & $(both * 100 div either) & "% of Classic's edges"
                if getEnv("SHOTS_AUDIT_PICTURES").len > 0:
                  createDir(getEnv("SHOTS_AUDIT_PICTURES"))
                  capture(getEnv("SHOTS_AUDIT_PICTURES") / (s.name & "-" & $lk & "-shapes.png"))
          if not dark and lk == lookClassic: classicEdges = edges(pixels, s.w, s.h)
          if not dark: light = pixels
          elif light.len == pixels.len:
            var same, keptLight = 0
            for i in 0 ..< pixels.len:
              if pixels[i] == light[i]:
                inc same
                if luma(pixels[i]) > 200: inc keptLight
            if same * 100 div n > 85:
              lines.add s.name & "\t" & $lk & "\t" & scheme & "\tdrawn as in the light scheme: " &
                        $(same * 100 div n) & "% the same pixels"
            elif keptLight * 100 div n >= 6:
              # (a part kept light in both: a colour of the control's own, not the scheme's)
              lines.add s.name & "\t" & $lk & "\t" & scheme & "\ta part as light as in the light scheme: " &
                        $(keptLight * 100 div n) & "% of it"
          if dark and lines.len > before and getEnv("SHOTS_AUDIT_PICTURES").len > 0:
            # (the picture of a finding, to look at: SHOTS_AUDIT_PICTURES=folder)
            createDir(getEnv("SHOTS_AUDIT_PICTURES"))
            capture(getEnv("SHOTS_AUDIT_PICTURES") / (s.name & "-" & $lk & ".png"))
          if s.reset != nil: s.reset()
    uiLook = lookClassic
    ui.theme = Classic
    writeFile(auditOut, lines.join("\n") & "\n")
    if shapesOut.len > 0: writeFile(shapesOut, shapeLines.join("\n") & "\n")
    var gaps: seq[string]
    for l in lines[1 .. ^1]:
      if l.split('\t')[0] notin content: gaps.add l
    echo tried, " pictures looked at; ", lines.len - 1, " findings in ", auditOut, ", ", gaps.len,
         " of controls (the rest what an example shows)"
    for g in gaps: echo "  ", g
    removeDir(sampleRoot)
    if gaps.len > 0: quit 1
    return
  let probeOut = getEnv("SHOTS_PROBE")
  if probeOut.len > 0:
    # (SHOTS_PROBE=file: each example tried with the mouse, the keys, the wheel and a finger;
    # a line each: name, stops, ring, hover, wheel, keys that changed it, tap, notes)
    var lines = @["name\tstops\tring\thover\twheel\tkeys\ttap\tcursor\tnotes"]
    case getEnv("SHOTS_PROBE_LOOK")
    of "glass", "matte": uiLook = lookGlass
    of "gloss": uiLook = lookGloss
    else: discard
    for s in shots:
      if only.len > 0 and s.name notin only: continue
      if s.noPicture.len > 0: continue
      if existsEnv("SHOTS_VERBOSE"): echo "probe ", s.name
      lines.add probe(s)
    writeFile(probeOut, lines.join("\n") & "\n")
    echo lines.len - 1, " examples probed into ", probeOut
    removeDir(sampleRoot)
    return
  if only.len > 0:
    # (SHOTS_MD=file: those examples' parts of the guide written there, to put in it by hand)
    let mdOut = getEnv("SHOTS_MD")
    let api = if mdOut.len > 0: readApi() else: initTable[string, seq[ApiDoc]]()
    var count = 0
    var md = ""
    for s in shots:
      if s.name in only:
        if mdOut.len > 0: md.add section(s, api, outDir, count)
        else: discard pictureTables(s, outDir, count)
    if mdOut.len > 0: writeFile(mdOut, md)
    echo count, " pictures in ", outDir, " (the guide not written)"
    removeDir(sampleRoot)
    return
  let api = readApi()
  var count = 0
  var pictures = initTable[string, string]()
  for s in shots:
    if s.inline: pictures[s.name] = pictureTables(s, outDir, count)
  # (each part a page of its own in docs/guide/ -- one page of them all was more than GitHub
  # shows --, its headings' anchors its own; docs/controls.md the contents of them all)
  type GuidePage = object
    title, file, body: string
    entries: seq[tuple[title, anchor: string]]
  var guide: seq[GuidePage]
  for p in parts:
    var used = initCountTable[string]()
    var pg = GuidePage(title: p.title)
    pg.file = slug(p.title, used) & ".md"
    var body = ""
    proc headingsOf(text: string; pg: var GuidePage; used: var CountTable[string]) =
      var inCode = false
      for l in text.splitLines:
        if l.startsWith("```"): inCode = not inCode
        if not inCode and l.startsWith("### "):
          pg.entries.add (l[4 .. ^1], slug(l[4 .. ^1], used))
    if p.intro.len > 0:
      var intro = p.intro.strip
      for name, pics in pictures:
        intro = intro.replace("{{pictures:" & name & "}}", pics.strip)
      headingsOf(intro, pg, used)
      body.add intro & "\n\n"
    for s in shots:
      if s.part != p.title or s.inline: continue
      pg.entries.add (s.title, slug(s.title, used))
      body.add section(s, api, outDir, count)
    if p.outro.len > 0:
      var outro = p.outro.strip
      while true:
        let at = outro.find("{{api:")
        if at < 0: break
        let e = outro.find("}}", at)
        var sigs = ""
        for d in apiOf(api, outro[at + 6 ..< e]):
          sigs.add "```nim\n" & d.sig & "\n```\n\n"
          if d.doc.len > 0: sigs.add docText(d.doc) & "\n\n"
        outro = outro[0 ..< at] & sigs.strip & outro[e + 2 .. ^1]
      headingsOf(outro, pg, used)
      body.add outro & "\n\n"
    pg.body = body
    guide.add pg
  # (0.99.34: pages written by hand -- tools/guide/*.md, "# Title" first, "###" headings and links
  # as a part's, from docs/ -- after the parts': each a page of its own, in the contents and in the
  # pages' Before and Next. docs/guide/ is made whole here: a page put there by hand was lost.)
  var handPages: seq[string]
  for f in walkFiles("tools" / "guide" / "*.md"): handPages.add f
  handPages.sort()
  for f in handPages:
    let text = readFile(f)
    let nl = text.find('\n')
    var used = initCountTable[string]()
    var pg = GuidePage(title: text[2 ..< nl].strip)
    pg.file = slug(pg.title, used) & ".md"
    pg.body = text[nl + 1 .. ^1].strip & "\n\n"
    var inCode = false
    for l in pg.body.splitLines:
      if l.startsWith("```"): inCode = not inCode
      if not inCode and l.startsWith("### "):
        pg.entries.add (l[4 .. ^1], slug(l[4 .. ^1], used))
    guide.add pg
  # (where each anchor is: a link to one on another page goes to that page)
  var anchorPage = initTable[string, string]()
  for pg in guide:
    let top = pg.file[0 ..< pg.file.len - 3]
    if top notin anchorPage: anchorPage[top] = pg.file
    for e in pg.entries:
      if e.anchor notin anchorPage: anchorPage[e.anchor] = pg.file
  proc relink(text, here, prefix: string): string =
    ## (links made for one page of docs/ made right for a page in `prefix`: pictures and the
    ## other docs one folder up, an anchor of another part to its page)
    var inCode = false
    for l in text.splitLines(keepEol = true):
      if l.startsWith("```"):
        inCode = not inCode
        result.add l
        continue
      if inCode:
        result.add l
        continue
      var o = ""
      var i = 0
      while i < l.len:
        var at = -1
        var span = false            # (inside `code`: no link there)
        for j in i ..< l.len - 1:
          if l[j] == '`': span = not span
          elif not span and l[j] == ']' and l[j + 1] == '(':
            at = j
            break
        if at < 0:
          o.add l[i .. ^1]
          break
        o.add l[i ..< at + 2]
        let e = l.find(')', at + 2)
        if e < 0:
          o.add l[at + 2 .. ^1]
          break
        var t = l[at + 2 ..< e]
        if t.startsWith("#"):
          let a = t[1 .. ^1]
          let pgf = anchorPage.getOrDefault(a, "")
          if pgf.len > 0 and pgf != here:
            t = (if prefix.len > 0: "" else: "guide/") & pgf & (if pgf[0 ..< pgf.len - 3] == a: "" else: t)
        elif prefix.len > 0 and t.len > 0 and ' ' notin t and not t.startsWith("http") and
             not t.startsWith("mailto:"):
          t = prefix & t
        o.add t & ")"
        i = e + 1
      result.add o
  proc levelUp(text: string): string =
    ## (a part's own page: its "###" headings become "##")
    var inCode = false
    for l in text.splitLines(keepEol = true):
      if l.startsWith("```"): inCode = not inCode
      if not inCode and l.startsWith("### "): result.add l[1 .. ^1]
      else: result.add l
  let guideDir = "docs" / "guide"
  createDir(guideDir)
  for f in walkFiles(guideDir / "*.md"): removeFile(f)
  var contents = ""
  for i, pg in guide:
    var nav = "[The guide](../controls.md)"
    if i > 0: nav.add " · Before: [" & guide[i - 1].title & "](" & guide[i - 1].file & ")"
    if i < guide.high: nav.add " · Next: [" & guide[i + 1].title & "](" & guide[i + 1].file & ")"
    let page = "# " & pg.title & "\n\n" & nav & "\n\n" &
      relink(levelUp(pg.body.strip), pg.file, "../") & "\n\n---\n\n" & nav & "\n"
    writeFile(guideDir / pg.file, page)
    contents.add "- **[" & pg.title & "](guide/" & pg.file & ")**" &
                 (if pg.entries.len > 0:
                    ": " & pg.entries.mapIt("[" & it.title & "](guide/" & pg.file & "#" & it.anchor & ")").join(" · ")
                  else: "") & "\n"
  let intro = "Every control of Retro Nim UI, with pictures: what it does, how it looks, an\n" &
    "example, and its API. Start with [Getting started](#getting-started) and\n" &
    "[Layout](#layout); then look up the controls you need. The pictures show\n" &
    "each control as it is, on a touch screen and in a dark color scheme (some\n" &
    "in more states too), and they are drawn from the very example beside them,\n" &
    "so they always match the toolkit. Each part of the guide is a page of its own.\n\n" &
    "Every control works with the mouse, the keyboard (Tab, F6, the arrows, Space,\n" &
    "Enter, Esc, `&` letters with Alt, the menu key, the wheel), fingers (a tap --\n" &
    "a press just beside a small control is its, as if it were 44 points across --,\n" &
    "a drag to scroll, a long press for the menu, on a word in a text box choosing\n" &
    "it) and screen readers (see\n" &
    "[Screen readers and input methods](#screen-readers-and-input-methods)).\n" &
    "How an app made of them behaves, on the desktop and on the phone, is in\n" &
    "[the interface guidelines](hig.md); [the manual](manual/README.md) tells the rest:\n" &
    "files, mail, the image editor, the system's own APIs, Android and iOS. The calls\n" &
    "most apps are made of are on [one page](everyday.md). The reference of every\n" &
    "module is made by `nimble docs` into `docs/api/`.\n\n" &
    "-- Sultan Al Isaiee ([@foxoman](https://github.com/foxoman))\n\n"
  let md = "# Retro Nim UI: the guide\n\n" & relink(intro, "controls.md", "") &
    "## Contents\n\n" & contents & "\n---\n\n" &
    "This guide and its pictures are made by `tools/shots.nim` (`nimble docs`);\n" &
    "`tools/controlscheck.py` checks that it shows every control.\n"
  writeFile("docs" / "controls.md", md)
  removeDir(sampleRoot)
  echo shots.len, " examples, ", count, " pictures in ", outDir

main()
