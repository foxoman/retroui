# Getting started

[The guide](../controls.md) · Next: [Layout](layout.md)

## Install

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

## A first app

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

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![A first app, normal](../controls/hello-normal.png) | ![A first app, touch screen](../controls/hello-touch-screen.png) | ![A first app, dark scheme](../controls/hello-dark-scheme.png) |

`app` opens the window and runs its block once per frame, until the window
is closed. On a phone the app takes the whole screen.

## How immediate mode works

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

## The app's options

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

## Building and running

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
[BUILDING.md](../../BUILDING.md). An APK needs no Java, Gradle or Android
SDK, and no NDK when the computer has clang with lld, or zig.

---

[The guide](../controls.md) · Next: [Layout](layout.md)
