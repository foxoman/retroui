# Retro Nim UI

**Developed by Sultan Al Isaiee [@foxoman](https://github.com/foxoman)** --
[www.foxoman.net](https://www.foxoman.net) -- [sultan@foxoman.net](mailto:sultan@foxoman.net)  
Co-author: Claude (Anthropic)

A **Windows 3.1 style UI toolkit for Nim** that builds business and desktop
apps for **Windows, macOS, Linux, Android, iOS and the web** from one code
base, and packs them for the stores itself. The
package and its module are called `retroui`: `nimble install retroui`, `import retroui`.

**Every platform, a look for each.** On a computer an app comes up in
Windows 3.1's look (Classic); on a phone or a tablet (Android, iOS) in Glass,
today's iOS at its own measures, light or dark as the phone is. Neither is the only one:
six looks -- Classic, Glass, Gloss (iOS 6's), the flat Harmony, Web and (0.99.46) Lumen, Windows
11's -- go with any of 43 color schemes, and the user picks them in the app's Appearance settings
(`appearanceSettings`), the developer with `uiLook` and `theme`. The phone
controls take the scheme's colors -- their bars, the status bar over them,
the tab bar, the side menu -- and an app gives them colors and sizes of its own
with `MobileStyle`, as it does the desktop's controls with `Theme` and
`withTheme`.

**The site: [foxoman.github.io/retroui](https://foxoman.github.io/retroui/)** -- an
app made with the kit ([examples/site.nim](examples/site.nim)): this read-me, the
controls guide, the syntax, the guidelines, the tutorials and what is new, in a
window of 3.1 on a desktop and as a phone's app on a phone; a page's link can be
shared. Beside it, Retro Atelier and the Control Gallery running in your browser, and
(0.99.20) the API reference -- every exported name with its signature and what it does,
filtered as you type ([foxoman.github.io/retroui/api](https://foxoman.github.io/retroui/api/),
`tools/apihtml.py`) --, all built from the latest version (`tools/site.sh`,
`.github/workflows/pages.yml`).

**Learn the syntax: [docs/syntax.md](docs/syntax.md)** -- the whole way of
writing an app, every form of it as a small program with a picture of what
it draws: what `row([50, -1])` does with the 50 and the -1, binding, events,
containers, dialogs, how it is built and why it is easy to follow.

**Step by step: [tutorials/](tutorials/)** -- eighteen lessons, from a first
window to phone layouts, the web, your own controls, the stores, a whole
phone app (tasks and notes, then its APK) and a desktop app by the
guidelines: each step a whole program with a picture of what it draws.

**Documentation: [docs/controls.md](docs/controls.md)** -- every control with
pictures: getting started, layout, each control's example and API, the looks.

**How an app should behave: [the Retro UI Interface Guidelines](docs/hig.md)**
-- the desktop (Classic, with what Windows 95 added), the phone (Gloss) and the
glass of both, each rule with what the kit does by itself and the call the app
makes, and two apps that follow them all: Retro Report and Retro Groceries.

**Design it: [Retro Designer](docs/designer.md)** -- `retrokit designer
app.nim` shows your file's windows drawn with the real controls: drop
controls, drag them, set their properties, add their events, and every
change is written into the same `.nim` file.

![Retro Files, a file manager made with Retro Nim UI](docs/filemanager.png)

## Why Retro

- **Small and light.** A "hello" app is a single 3.6 MB file (Linux
  x86-64, built with `retrokit small`; about 1.4 MB of it the fonts) that
  runs in 10 MB of memory on one thread -- the same Hello in egui, iced or
  Slint is a 15-22 MB file in 15-120 MB (see [Speed and size](#speed-and-size));
  the full file manager is 7.7 MB, and the gallery with every control, the
  street map, 3D models, the canvas and PDF 8.5 MB. Fonts, icons, the PDF writer, the world map, the 3D view and
  the decoders are all built in, and only what an app calls is linked.
- **No dependencies.** You need Nim and a C compiler — nothing else to
  install, now or on the user's machine: no GTK, Qt, SDL, Electron, browser
  engine or Java toolchain. On Linux, libX11 is the one library an app
  needs, loaded when it starts (Xft, XRender, EGL and the rest are used when
  the system has them), so building needs no `-dev` packages; sound, video
  and printing use whatever the system offers, loaded only when used.
- **Runs anywhere.** One code base for Windows, macOS, Linux/BSD (X11, and
  Wayland with a driver of its own), Termux:X11, Android 7+, iOS, a web page
  (WebAssembly made by clang alone, no Emscripten) and a screen with no
  windowing system at all (a kiosk, a device: the Linux framebuffer or DRM).
  Touch, mouse and keyboard all work everywhere, and the layout adapts to
  phones, tablets, laptops and 4K screens.
- **Ships itself.** `retrokit` makes what each store takes, in Nim, on any
  system: an APK and an App Bundle for Google Play, an MSIX and an
  Authenticode-signed program for Windows and the Microsoft Store, a signed
  macOS app (notarized on a Mac), an .ipa for the App Store, a web page
  that installs and works offline.
- **Fast.** Immediate mode with a software renderer that redraws only the
  32-pixel bands that changed: a full 800×600 window takes about 0.25 ms, an
  unchanged frame costs nothing and is not sent to the screen, and the app
  uses no CPU while it waits. A 50,000-file folder or a 100,000-row grid
  scrolls in well under a millisecond per frame.
- **For everyone.** Screen readers read every control and act through it
  on every platform -- Orca, NVDA, JAWS, Narrator, VoiceOver, TalkBack --
  with nothing for an app to do but put a label before a box; input
  methods (Chinese, Japanese, Korean) compose in the text box; the window
  takes the scale of the monitor it is on, 125 % or 175 % alike.
- **Reaches any OS API.** `retroui/native` calls any Android Java API without
  writing Java, any macOS/iOS API through the Objective-C runtime, Win32 and
  COM, and any C library through `dlopen`, with ready-made cross-platform
  calls (battery, vibrate, dark mode, device name…).
- **Business ready.** Data grids with check boxes, colour status cells,
  drop-downs, buttons, per-cell colours and totals; forms with masked
  fields; record navigators; property grids; tree grids; 21 chart types;
  PDF reports from HTML templates, with printing; kanban, Gantt, agenda and
  org charts; maps; MDI windows; wizards.
- **Looks the part.** The 3.1 look down to the pixel — black outlines, the
  two-step bevels, the default button's ring, navy and white title bars,
  dithered scroll tracks, etched group boxes, hard menu shadows — in the
  system's own font, or **FreeSans** where it can't be read (GNU FreeFont,
  its Arabic RetroSans's -- my own, drawn to it: Latin and Arabic on one
  line --, with its bold, oblique and bold oblique), its heights on whole
  pixels so it is crisp at 100 %, at 125 % and 150 %, and on HD, 2K and 4K
  screens, with Arabic everywhere. **FreeSans**,
  **FreeSerif**, **FreeMono** (GNU FreeFont) or a font file are the other
  choices (`setUiFont`, or the user in `appearanceSettings`; see "The
  fonts" below). 328 pixel icons in
  the manner of the period. Lists and pages glide when scrolled, and a
  flicked finger keeps them moving.
- **Safe.** Every decoder and parser (pictures, zip and ZIP64, CSV,
  Markdown, HTML, OBJ, STL and glTF models, vector tiles, the map services'
  answers, certificates, the programs it signs) is fuzzed with hostile
  input, and the tests also run under AddressSanitizer and as 32-bit
  programs. See [SECURITY.md](SECURITY.md).

| | |
|---|---|
| ![Business data grid](docs/gallery-records.png) | ![Charts](docs/gallery-charts.png) |
| ![Planning: kanban, Gantt, agenda](docs/gallery-planning.png) | ![Map and 3D view](docs/gallery-map3d.png) |
| ![Windows in the window](docs/gallery-windows.png) | ![Settings, 3.1 style](docs/filemanager-settings.png) |
| ![On a phone](docs/filemanager-phone.png) | ![Two panes, tabs, drag and drop](docs/filemanager-explorer.png) |
| ![Pixel icons and switches](docs/gallery-more.png) | ![Files tab of the gallery](docs/gallery-files.png) |

**Every control, its API and how it looks in each state** (normal, keyboard
focus, mouse over, pressed, disabled, open, touch screen, dark scheme) is in
**[docs/controls.md](docs/controls.md)**; the generated API reference of
every module is in `docs/api/` (open `docs/api/retro.html`).

## Contents

[The syntax, studied](docs/syntax.md) · [Tutorials](tutorials/) · [Interface guidelines](docs/hig.md) · [TV apps](docs/tv.md) · [Install](#install) · [Your first app](#your-first-app) ·
[Retro Designer](#retro-designer) · [How it works](#how-it-works) · [Controls](#controls) · [Layout](#layout) ·
[Text and icons](#text-and-icons) · [Jobs, undo, pages and words](#jobs-undo-pages-and-words) ·
[Translating an app](#translating-an-app) · [Screen readers and input methods](#screen-readers-and-input-methods) ·
[The inspector and the driver](#the-inspector-and-the-driver) · [Business apps](#business-apps) ·
[Charts](#charts) · [Reports, PDF and printing](#reports-pdf-and-printing) ·
[Planning views](#planning-views) · [Desktop apps](#desktop-apps) ·
[Files](#files) · [Maps](#maps) · [3D](#3d-view) · [Canvas](#canvas) ·
[Feeds, games and animation](#feeds-games-and-animation) · [Whiteboard](#whiteboard) ·
[What the computer is doing](#what-the-computer-is-doing) ·
[Image editing](#image-editing) · [Web and HTML](#web-and-html) · [Sound and video](#sound-and-video) ·
[Camera and microphone](#camera-and-microphone) · [More windows](#more-windows) ·
[The system's features](#the-systems-features) · [The device](#the-device) · [The system's own APIs](#the-systems-own-apis) ·
[Retro packages](#retro-packages) ·
[Updates inside the app](#updates-inside-the-app) · [Platform services](#platform-services) · [Android](#android) · [iOS](#ios) ·
[Apps as web pages](#apps-as-web-pages) · [Screens without a desktop](#screens-without-a-desktop) ·
[Shipping to the stores](#shipping-to-the-stores) ·
[Platforms](#platforms) · [Speed and size](#speed-and-size) ·
[Safety](#safety) · [Tests](#tests) · [Examples](#examples) · [FAQ](#faq) ·
[Limits](#limits) · [License](#license)

## Install

You need **Nim 2.4.4 or newer** (the kit is built, tested and released with
it; Nim 2.2 no more since 0.99.31) and **a C compiler**:

| System | Get them | Notes |
|---|---|---|
| Windows | `choosenim` (brings MinGW-w64) | GDI, nothing else |
| macOS | `brew install nim`, `xcode-select --install` | Cocoa |
| Linux / BSD | your package manager: `nim`, `gcc` or `clang` | X11 is loaded at run time, Wayland spoken by the kit itself: no `-dev` packages |
| Android, on the device | Termux: `pkg install nim clang ndk-sysroot git` | builds APKs right on the phone |
| Android, from a desktop | a clang with lld (LLVM on Windows, `brew install llvm lld`, `clang lld` packages) or zig; with neither, the first APK build fetches the NDK into `~/.retro/ndk` | no NDK, no Java, no Gradle, no SDK, no OpenSSL |
| iOS | a Mac with Xcode | |
| The web | clang and lld (`apt install clang lld`, LLVM on Windows, `brew install llvm lld`) | WebAssembly without Emscripten |

Then:

```sh
nimble install retroui          # the library and its tools (or the repository's URL)
retrokit doctor                                # checks what this machine has
retrokit new myapp --kind:business             # a ready app: hello, form, business, files, charts
cd myapp && nimble run
```

`retrokit` is the helper that comes with the package:

| Command | What it does |
|---|---|
| `retrokit new NAME --kind:K` | a folder with `NAME.nim`, `NAME.nimble` (tasks run, small, apk) and an icon |
| `retrokit doctor` | checks Nim, the C compiler, the screen libraries, the Android tools, what Retro Designer needs, and says how to fix what is missing |
| `retrokit run app.nim` | builds in release mode and runs it |
| `retrokit small app.nim` | the smallest build (optimized for size, stripped), and its size; `--why`: what each module adds to it |
| `retrokit apk app.nim` | an Android APK (the `retroapk` tool, below) |
| `retrokit aab app.nim` | an Android App Bundle for Google Play, signed with your upload key |
| `retrokit web app.nim` | the app as a web page: installable, offline ([Apps as web pages](#apps-as-web-pages)); `retrokit run --web --watch` serves it and reloads on every save |
| `retrokit sign app.exe` | Windows' Authenticode signature, made here, with a time stamp |
| `retrokit msix app.exe` | an MSIX for the Microsoft Store and Windows' installer, signed |
| `retrokit mac app` | a macOS `.app`, signed ad hoc here or with your Developer ID, notarized and stapled on a Mac |
| `retrokit ipa App.app` | an iOS app as the `.ipa` TestFlight and the App Store take |
| `retrokit model car.blend` | a 3D model (Blender's, glTF, OBJ, STL) as the `.glb` an app carries, its parts and clips named |
| `retrokit designer app.nim` | [Retro Designer](#retro-designer): the file's windows to design, every change written into the file (built once for this computer); with the controls of the Retro packages it imports |
| `retrokit package new NAME` | a [Retro package](#retro-packages) to start from: its module, its Java, its page's script, its designer module, a test |
| `retrokit play app.wasm` | the Retro Player: an app built with `retrokit web app.nim --player`, run in its window, sandboxed ([outside the browser](#apps-as-web-pages)) |

From a clone of this repository (the examples are built only when you ask,
one at a time; `nimble install retroui` installs only the toolkit and its
tools):

```sh
nimble gallery        # every control in one window
nimble files          # Retro Files, the file manager (a folder after it: opens there)
nimble ledger         # a small business app: invoices, customers, reports
nimble invoice        # an invoice from an HTML template: preview, PDF, printing
nimble charts         # Chart Viewer: a CSV file as charts, saved as PNG
nimble photo          # Retro Atelier: pictures, drawings and pages
nimble board          # Retro Board, the whiteboard
nimble taskman        # Retro Task Manager: the programs, the processor, the memory, the network
nimble mail           # Retro Mail: Microsoft 365, Outlook.com, Gmail, IMAP, POP3, JMAP, Exchange (mailexe, mailapk)
nimble hrbook         # HR Book: employee records of several hotels, sealed with a PIN
nimble apk            # Retro Files as an Android APK (build/RetroFiles.apk)
nimble photoapk       # Retro Atelier as an APK (photoinstall: build and adb install)
nimble galleryapk     # the gallery as an APK
nimble boardapk       # Retro Board as an APK (boardinstall: build and adb install)
nimble taskmanapk     # Retro Task Manager as an APK (taskmanexe: for Windows)
nimble photoexe       # Retro Atelier for Windows, with its icon (from Linux or macOS: MinGW; build/win/)
nimble filesexe       # Retro Files for Windows (galleryexe, boardexe: the others)
nimble photoappimage  # Retro Atelier as a Linux AppImage, with its icon and menu entry (one file, runs anywhere:
nimble filesappimage  # Retro Files as an AppImage      built against glibc 2.31 with zig when it is there)
RETRO_APP=hrbook nimble exe        # any one app of the table in retroui.nimble: exe, appapk,
RETRO_APP=hrbook nimble appapk     #   appimage, macapp
nimble apks           # every app as an APK            (the apps: the table in retroui.nimble)
nimble exes           # every app for Windows
nimble appimages      # every app as an AppImage
nimble macapps        # every app for macOS, zipped .app (on a Mac: build/mac/)
nimble apps           # every example for this computer, into build/
nimble dist           # the apps and all the APKs, into build/
nimble test           # the headless tests
nimble fuzz           # the fuzzers
nimble libfuzz        # every reader under libFuzzer, a minute each (clang)
nimble docs           # the API reference (docs/api) and docs/controls.md
```

**Step by step** -- an APK from Windows, macOS, Linux or a BSD without
the Android SDK, an iOS app on a Mac, signing and installing: see
[BUILDING.md](BUILDING.md).

Every task builds with what `nimble install` brought: the APK tasks need
no Android NDK -- `retroapk` carries Android's headers and libraries (1.3 MB,
unpacked once into `~/.retro/android-sysroot`) and builds with a clang that
has lld, or zig; with neither they fetch the NDK once (about 700 MB, into
`~/.retro/ndk`; `nimble ndk` does it now, `ANDROID_NDK_HOME` uses yours), sign with a key made for you in
`~/.retro/android` (`RETRO_KEYS` another folder), and need no Java, Gradle, SDK, OpenSSL or apksigner. In
Termux the compiler is installed with `pkg` the first time.

GitHub builds them too: **CI** runs the tests on each push, compiles
the tools on Linux, Windows and macOS (the examples when run by hand) and
builds Retro Atelier's Windows .exe with MinGW's GCC and with zig (the
run's Artifacts: `RetroAtelier-windows`, `RetroAtelier-windows-zig`);
**Release** -- a `v...` tag pushed, or by hand -- makes the apps I use
every day, Retro Gallery, Retro Files, Retro Atelier, Retro Board, Retro
Mail, Retro Navigator, Retro DNS, Retro Podcast, Retro Music, Dial and the
Retro Player, as an AppImage, a Windows .exe, an APK and a macOS .app (Ramsa
TV as an APK only, 0.99.21), and puts them on the GitHub release of that tag. Its APKs are signed with the key in
the secrets `ANDROID_KEY_PEM` and `ANDROID_CERT_DER` (base64 of the files in
`~/.retro/android`), so a new one installs over the one before.

### The window's frame

A desktop app has the system's own frame, or the one Windows 3.1 had: the
gray sizing border with dark lines at its corners, the navy title bar (white
while another window is in front) with the control-menu box at its left and
the minimize, maximize and close buttons at its right. The app draws that one
itself, in a window without the system's frame, and the system still does
the rest: drag the title bar to move the window (Aero Snap on Windows), the
border or a corner to size it; a double click or the maximize button
maximizes it, down to the taskbar; Alt+Space opens the control menu
(Restore, Move, Size, Minimize, Maximize, Close, the UI's size). The menu bar,
tool bars and the content move down under it as under a phone's title bar,
so an app needs no change. A **size grip** sits in the bottom right corner
inside the frame (in the status bar's end when there is one; the bottom
left, right to left): drag it to size the window, with the mouse or a
finger, on every platform the 3.1 frame is drawn. The frame takes the
theme's colors, and follows when the user picks another theme.

**The title bars' buttons** are Windows 95's, _ □ X: minimize, maximize
(restore) and close, the close button a little apart so a slip off
maximize doesn't close. The 3.1 frame, every dialog, the windows in an
`mdiArea` and a window besides the app's with no frame of the system's have
them; X does what Alt+F4 does (the app is asked first, so it can still say
"Save changes?"), a dialog's what Esc does, an inner window's what Ctrl+F4
does. A message box whose last button is not Cancel, Close or OK (Yes and
No, Abort, Retry and Ignore) has its close button grayed, as Windows has
it: the question has to be answered (Esc still counts as its last button).
`captionButtons = cbWin31` (before `startApp`) gives every title bar
Windows 3.1's two triangles instead, with no close button: the control-menu
box closes, as in 3.1. The user picks either as **Title bar buttons** in
`appearanceSettings`, or with **Windows 3.1 Buttons** (**Windows 95
Buttons**) in the 3.1 frame's window menu; it is kept with the look. On
Windows 11 the 3.1 frame's maximize button shows Windows' snap layouts when
the mouse rests on it, as Windows' own does (the kit tells Windows where it
is: `wpMaxButton`, and still takes its clicks). A phone's caption bar has no
close button in either (Back closes the app), and a title bar the system
draws keeps the system's buttons.

**The Glass look.** `uiLook = lookGlass` (or **Look: Glass** in
`appearanceSettings`, kept with the look) draws the controls as frosted
glass instead of 3.1's raised gray: capsule buttons with the light on
their upper half, a hairline round them and a soft shadow under them;
rounded check boxes, radio buttons and switches in the scheme's
highlight when on; a slim scroll bar thumb; menus with a soft shadow and
the chosen item a rounded pill; group boxes and tabs with rounded
corners. The sizes are 3.1's, so nothing moves. It goes with every color
scheme -- its own Glass Light and Glass Dark, made for it, or any other
-- but the high-contrast ones, which keep their clear black and white
edges. Its menus, dialogs and the lists a combo box drops down are real
frosted glass: what is under them shows through, blurred ("See-through
menus and dialogs" in the Appearance settings turns it off). Its own
schemes are a light blue-white with white cards standing on it in a soft
shadow, and a deep blue-black with smoked cards lighter than it; the
highlight's blue is lit from above and glows on the window -- the default
button, a chosen row (a pill in its card), the chosen segment, a switch
on. On a phone or a tablet its navigation bar's buttons are pills of glass,
its tab bar a capsule floating over the window's foot, its side menu a card
of frosted glass over the page, its sheets and alerts white or smoked glass
as the scheme is. On Android and iOS -- the default there since 0.95 --: touch sizes on
a tablet too, dialogs as pages.

(0.99.44) Its controls are Liquid Glass's: buttons capsules of clear glass lit along their rims
(the main one of the accent's glass), icon buttons round; a switch green when on with an oblong
white knob that swells into a lens of clear glass while it is held, a slider's thumb the same on
a slim track; a segmented choice a white capsule on a quiet gray trough, a stepper a gray capsule
with "-" and "+", the page dots on a glass platter, chips of glass, text boxes the quiet gray, a
slim progress bar; the tab bar's chosen place a gray pill, its glyph and name in the highlight.
`liquidLook()`, `liquidFace`, `liquidFill`, `liquidChosen` and `liquidOn` draw a control of your
own so.

**The modern glass effect.** In Glass, `glassEffect` (on by default; "Glass
effect" in Appearance, kept with the look) makes it glass everywhere, as
2026's phones draw it: the tab bar is a capsule of glass floating over the
content, which runs on under it and shows through it blurred -- the page and
the panels scroll their end out from under it, and what is under it takes no
tap there (a page its panel fills doesn't scroll for it); the navigation bar,
a search bar under it and the status bar over them are one band of glass:
the window's own face while nothing is under it, and what scrolls up under it
-- a plain panel or a `pageView` right under the bars runs on up there --
blurred and seen through it, as through a menu, a hairline at its foot; its
buttons (Back too) are capsules of glass, and what is under the bars takes no
tap there. Menus, dialogs, sheets, alerts, toasts and the side menu are glass
with more of what is under them showing, a sheen of light down from the top
and their edges lit. `glassSurface(r, radius)` draws a pane of it for an
app's own parts (`glassRim` its lit edge; `glassFx()`: the effect is on;
`glassBandFace(r)` the bars' glass, `glassBandAbove(r)` how far a view right
under them runs on up). The bars float on the dialogs' layer, their buttons
taking input with the window's (`inputAs`). Off, Glass is drawn as 0.81 drew
it.

**The default look.** `uiLook` is Classic (Windows 3.1's) on Windows, macOS,
Linux and the web, and Glass on Android and iOS, in Glass Light or Glass Dark
(0.95: Gloss, iOS 6's, before -- one choice away in Appearance); an app sets
its own before it starts (`uiLook = lookClassic`:
Retro Atelier and BMI Studio keep their own looks on a tablet too), and the
user's choice in Appearance wins.

**Light or dark as the system.** On Android and iOS the look's own colors
follow the phone's dark theme by themselves, changing over when it does
(`systemColors`; "Light or dark as the system" in Appearance -- picking a
scheme turns it off). An app's own theme stays as it is. `RETRO_SYSTEM_DARK=1` (or `0`)
says the system is dark (or light) on any system, for a test or a screenshot.

**A scheme of the app's own from three colours** (0.99.34): `harmonyScheme(accent, paper, ink,
dark)` works out the rest -- fields, faces, lines, the hover, the gray, the tips, the state
colours --, each readable on the window; `schemePair(light, dark)` gives the app both, following
the system. `schemeEditor(colors, "key")` lets a person choose them: three wells, Dark (the other
made from it), six ready schemes, how well each reads, Copy as code, a card drawn in it
(`SchemeColors`, `schemeOf`, `schemeCode`, `darkOf`). Retro Designer has it as its Colors tab.
A scheme is a file too (0.99.35): `saveScheme(path, colors, "Dusk")` writes it as JSON,
`loadScheme(path, colors)` reads it back ("" or why not), `schemeJson` and `parseScheme` with
text of your own; [docs/scheme.schema.json](docs/scheme.schema.json) is its schema for an editor.
The scheme editor has Save... and Open....

```nim
schemePair(harmonyScheme(color(0, 128, 114), color(244, 241, 234), color(22, 34, 36), false),
           harmonyScheme(color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), true))
```

**Appearance as a phone's settings.** With touch sizes in Glass or
Gloss, `appearanceSettings` draws its rows in groups, as phones had their
settings: Look, Color scheme and Light or dark as the system; the sizes with -
and +; the font. A choice is a row with the chosen one at its end; a tap shows
the choices on a page of their own, a check by the chosen one -- over the
dialog when Appearance is in one (`afterDialog`). The settings rows
(`settingToggle`, `settingCombo`, `settingLink`...) do the same in a
`tableGroup` of an app's own.

**The phone controls in the scheme's colors, or the app's.** In Gloss a
scheme of its own keeps iOS 6's steel blue and black bars; any other scheme
colors the bars, the tab bar and the side menu (Dusk's in its purples), and the
status bar over the app's bars is the top bar's color, darker, in every look
(`statusBarColor`). `MobileStyle` -- set `mobileStyle`, or `withMobileStyle`
for a part of the window -- gives the bars, the status bar, the tab bar, the
side menu, a group's face, corners and lines, a row's words, value and height
colors and sizes of the app's own; what is left out stays the look's.

**Gloss.** One more look, at the same sizes. `lookGloss` is glossy, as phones drew their controls in
2012 -- iOS 6's parts measured one by one and drawn in code: light gray
buttons with a shine on their top half (the default one blue), fields cut
into the window, navigation and tool bars in steel blue with their
bordered buttons (steel, blue for Done, red for Delete), a black tab bar,
a switch that says ON and OFF, the alert in dark blue glass, the action
sheet's buttons in their wells, the wheels' drums under a lavender band,
chips as tokens, the window's pinstripes if you want them (`glossPinstripes`), a thin
progress bar, the stepper in one piece, popovers in a dark frame, menus
that open as popover lists -- its bars and blue parts in the hue of
whatever color scheme you pick. It has a light and a dark scheme of its own
(Gloss Light, Gloss Dark), and a third:
Gloss Onyx, black with a crimson highlight, its tab bar a capsule of black
gloss floating over the window and its buttons pills of black gloss; a
control of your own asks `glossLook()` or `glossOnyx()`. (The Matte look is gone since 0.87,
its names since 0.99.20: `lookMatte`, `MatteLight` and `MatteDark` are `lookGlass`,
`GlassLight` and `GlassDark`; a look or scheme kept as Matte comes back as Glass.)

**Harmony.** A flat look, at the same sizes again, and the quickest of the rounded ones to
draw. `lookHarmony` gives every face one plain color -- no outline, light, shine or shadow,
nothing blurred: buttons are gray pills with their labels in the text's color (0.99.44: the
default one the text's color, its label the window's -- black on a light window), fields and tracks a veil of the text's color over whatever is
under them, groups and tables white cards on a light gray window (a card on a card a shade
grayer), a switch, a check box and a radio button the highlight when on and a ring when off, a
chosen row a pale wash of the highlight, a page's bar the window's own color with Back an arrow
and the title after it, the tab bar and the navigation rail the chosen place in the highlight,
menus and dialogs round cards with a hairline round them. It has a light and a dark scheme
(Harmony Light, Harmony Dark) and takes any other scheme's colors as they are; a control of
your own asks `flatLook()` and draws with `flatVeil()`, `flatCard()` and `flatInk()`. It redraws a window
of controls in about the time the 3.1 look takes and is quicker than it when only a part
changes (docs/benchmarks.md).

**Web.** (0.99.44) The controls as today's web apps draw theirs -- shadcn/ui's way: flat faces
with a hairline, round corners, the main button filled, a muted trough with the chosen tab a card
in it, a ring round what has the keys, the sizes of a web page's controls. `lookWeb` puts a style
of its own on every kind of control each frame, so a style the app sets itself (`buttonStyle`,
`styleAll`) still wins. One color makes all of it -- `useWebAccent(color(232, 155, 60))`: the
grays lean to its hue, the words on it are dark or light as it is bright -- or shadcn/ui's tokens
do (`useWebTokens(webTokens(wbSlate, wcBlue), webTokens(wbSlate, wcBlue, dark = true))`, any
token changed). `RETRO_LOOK=web RETRO_ACCENT=e89b3c ./app` tries it on any app.

**Lumen.** (0.99.46) Windows 11's own look: a button near white with a darker line along its foot,
a text box whose foot line turns to the accent with the keys, a switch of 40 by 20, a slider's
white knob with the accent in it, the chosen row marked by a short bar, a drop-down's list opening
over its box, tabs with a line under the chosen one, a dialog with its title large in it and its
buttons in equal widths on a strip at its foot, corners of 4 and of 8 for what floats, thin scroll
bars, controls 32 high and text of 14 -- each drawn beside WinUI's until they agreed, light and
dark. `uiLook = lookLumen` (or the user, in `appearanceSettings`); `useLumenAccent(color(16, 137,
62))` takes the accent a person picks in Windows' settings, a shade deeper on the light scheme and a
tint of it on the dark; an app's own style still wins, as in the Web look. A control of your own is
drawn in it with `lumenButton`, `lumenField`, `lumenCard`, `lumenRow`. On Windows it writes in Segoe
UI, its titles in the semibold. `RETRO_LOOK=lumen RETRO_ACCENT=108943 ./app` tries it on any app.

**A design from a DESIGN.md.** (0.99.44) The design systems of well-known products, written as
DESIGN.md files for coding agents -- github.com/VoltAgent/awesome-design-md has Linear's,
Stripe's, Claude's, Notion's and a hundred more -- are the Web look's in one call:
`useDesignMd(staticRead("DESIGN.md"))` takes its colors (`canvas`, `ink`, `primary`, `hairline`,
a `surface`...) and its corners, light or dark as it is, the other scheme made from its primary;
`readDesignMd` hands them over to change first. `RETRO_DESIGN=DESIGN.md ./app` tries one. The
retroui skill offers the collection whenever an app's look is open.

**Surfaces: frosted glass, shadows, masks.** `surface frostedSurface(): ...`
is a panel of frosted glass over whatever is under it -- a photo, a map --
blurred on the CPU or the GPU alike, and kept while what is under it does
not change; `Surface(blur, face, corner, shadow, border)` says how one is
drawn (a card that floats, a rounded panel), what is put in it kept in its
rounded corners. `backdropBlur(r, radius, tint, corner)` blurs what is
drawn so far under a rectangle of your own, and `masked(r, corner): ...`
keeps what is drawn in it inside rounded corners -- a picture in a
circle.

**A window that keeps its size:** `app "Calculator", 260, 320, resizable = false:`
(or `setResizable(false)`). The 3.1 frame then has no sizing border to drag,
no maximize button and no grip (its border is the plain band 3.1's dialogs
had), and the system's frame is told the same: Windows drops the sizing
border and the maximize box, macOS the resize edges and the zoom button,
X11 window managers get the same least and largest size, GTK 4 and SDL
make the window fixed.

```sh
RETRO_FRAME=classic nimble mailexe    # Retro Mail for Windows with the 3.1 frame
RETRO_FRAME=classic nimble apps       # every example (exes and appimages the same way)
nim c -d:retroFrame=classic app.nim   # by hand (system: the default)
RETRO_FRAME=system ./app              # when it starts: the system's frame after all
```

**The user can always switch.** In every app, with nothing to write: the
3.1 frame's control menu has **Windows' Own Frame** (elsewhere **Desktop's
Own Frame**); on Windows the system's frame gets **Windows 3.1 Frame** in
its system menu (the title bar's icon, Alt+Space), and on macOS the menu
bar gets it in a **Window** menu (checked while that frame is on). The
choice is kept for the app (`window.ini` in its data folder) and wins over
the frame it was built with at the next start; `appearanceSettings` offers
it too, as **Window**. On X11 and Wayland the window manager keeps its menu
(Alt+Space, a right click on the title bar) to itself: there
`appearanceSettings` is the way back to the 3.1 frame, so offer it.

**Where:** every desktop. Windows; macOS; Linux and the BSDs on X11, with
any window manager (EWMH: GNOME, KDE, Xfce, openbox... -- snapping and
tiling as for other windows) or none (an X server that shows one app: the
app's window is then moved, sized and maximized by the driver); Wayland
desktops with the kit's own Wayland driver (the default build takes it when
there is no X11, `RETRO_DRIVER=wayland` asks for it: the system's frame
where the compositor draws one, else the 3.1 frame by itself), through
XWayland, or with `-d:gtk4` or `-d:sdl3`. The other drivers have it too: GTK 4, SDL 3
and SDL 2 (where a double click on the title bar maximizes on Windows only,
and the control menu's Move and Size do nothing), Siwin (not on macOS; on
Windows the frame chosen is the next window's). Only the phones keep their
own.

**For the developer:** `app`'s `frame` (`wfAsBuilt`, `wfSystem`,
`wfClassic`) is the frame the window opens with, `userFrame = false` takes
the user's choice away; `setClassicFrame(on)` changes it while the app runs,
`chooseClassicFrame(on)` changes it as the user would (and keeps it),
`classicFrame()` says which one is on. A window manager's own keys stay its
own: openbox, say, opens its window menu for Alt+Space before the app sees
it (the control-menu box still opens the app's).

## Your first app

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
retrokit small hello.nim          # optimized for size, LTO, stripped: about 3.6 MB, one file
retroapk hello.nim --install      # on a phone in Termux
```

In Termux the same `nim c -r` runs it in a window on Termux:X11 (see
BUILDING.md, "A desktop app in Termux").

**Working on an app in Termux.** Without a window manager, Termux:X11 gives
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
    frame = wfClassic,               # wfAsBuilt (default), wfSystem, wfClassic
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
a desktop the toolkit draws, where the screen has no window manager (see
"Working on an app in Termux" below).

## Retro Designer

![Retro Designer: the invoice dialog of Ledger designed over its window](docs/designer/dialog.png)

`retrokit designer app.nim` opens your `.nim` file in **Retro Designer**, the
kit's visual designer, in the manner of Qt Designer: its windows drawn with
the real controls, the Widget Box with every control of the kit, the Object
Tree, the properties, events and variables of what you choose. Drop and drag
controls, put them in rows and groups, set their properties, add their
events -- each change is written into the same file as Nim, touching only
the lines that changed: no form file, no generated code. It is purely a
designer: **Edit Code** opens your editor at the control's code, and while
one of them has the file the other leaves it alone (a lock beside it, the
file read-only for the others). Dialogs and menus open over their window
when you choose something in them; F5 shows the window working, in each
look. View > Names and Tab Order numbers the stops of Tab -- drag a
number onto another to change the order (`tabIndex` written) -- and File >
Export Driver Test writes a test of the window for `retrokit drive`. Its
Motion tab (0.99.34) animates a control's number by keyframes on a strip --
keys chosen, dragged and added, the curve, a play head, Play and Loop --,
written as `keyframes(...)`; its Colors tab makes a scheme from three
colours (`schemeEditor`) and shows the page in it.

It comes with the package and builds itself the first time you run it, for
your computer and your Nim: Windows, macOS, Linux and BSD, and Termux on
Android (Termux:X11). The whole guide: **[docs/designer.md](docs/designer.md)**.

```sh
retrokit designer app.nim       # app.nim's windows (a new file when there is none)
```

## How it works

- **Immediate mode.** The UI is plain code that runs every frame, and
  widgets are procs bound to your own variables. There are no callbacks
  and no widget objects to create, keep or free; whatever your code draws
  is what the screen shows. A widget is known by the variable it is bound
  to or by its label, so you never manage ids (use `pushId` / `withId` for
  rows of the same widgets). Underneath, each frame makes a tree of what
  it drew (0.99.3: `frameTree`) -- a node for each panel, row, group, bar,
  sheet, dialog and control --: a press goes to the control on top where it
  went down (`takePressIn(r)` for one of your own, `interact(...,
  whole = true)` for a control drawn as parts), a scrolled panel is moved,
  not drawn again, and the arrow keys walk it (`arrowFocus`). A debug build
  says, once and with your line, a control asked over others that it takes
  the presses of (0.99.4: `pressWarnings`; `covering(...)` when that is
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
  large title -- [docs/customizing.md](docs/customizing.md) goes through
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
  the user makes it larger or smaller from there (`systemText`, 0.95).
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
each state, is **[docs/controls.md](docs/controls.md)**. In short:

| Group | Controls |
|---|---|
| Text | `label`, `paragraph`, `heading`, `styledText`, `link`, `badge` (and a count: `badge(n)`, `badgeDot`), `icon`, `iconLabel`, `tooltip`, `keyCaps` (keys drawn as keys), `descriptionList` (labels and values in columns) |
| Buttons | `button` (also with a picture: icon only, text only, text below or beside the icon -- `ButtonLook`), `barButton` (tool bars; `setToolbarLook`), `buttonAt`, `toolButton`, `menuButton`, `splitButton`, `segmented`, `toggleGroup` (several pressed in), `copyButton`, `buttonRow`, `glassButton` (regular, prominent, clear) |
| Choices | `checkbox` (also on, off or mixed: `CheckState`, `mixedOf`), `radio`, `toggle` (3.1 slide switch), `chips`, `tagInput`, `rating`, `knob`, `unfoldButton` (Options >>) |
| Text input | `edit` (`maxLen`, `autoExit`), `editArea`, `searchBox`, `inputField` (a form's field: its label, an icon, a caption, an error; a password's eye), `codeInput` (a one-time code's boxes), `autocomplete`, `maskedEdit`, `comboEdit`, `hotkeyEdit`, `codeEdit` (code, colored; a language server's errors, completion and help: `retroui/lspclient`) |
| Numbers, dates, colours | `spin` (`wrap`), `numberSpin` (decimals, a list of the usual), `intEdit`, `numberEdit`, `dragNumber` and `dragNumbers` (dragged across, X Y Z tabs), `schemeEditor` (a scheme from three colours), `slider`, `rangeSlider`, `progress`, `datePicker`, `calendar`, `dateRange`, `timePicker`, `colorPicker` -- a calendar of several months, its days kept to a range, its own month and year pickers (0.99.35) |
| Lists | `listbox`, `combo`, `checkList`, `grid` (with cell kinds; columns that stay, `frozen`; a range of cells copied, `cellRange`), `gridOf` (a seq of your type), `tree`, `treeGrid`, `iconView`, `lineView`, `dualList`, `propertyGrid` |
| Status | `progressRing`, `spinner`, `sparkline`, `usageBar`, `banner`, `toast`, `led`, `pill`, `timeline`, `emptyState`, `busyState`, `statusbar` |
| Containers | `group`, `card`, `tabs`, `tabStrip`, `expander`, `accordionHeader`, `form`/`field`, `formOf` (a form of your type), `pageView` (pages over pages), `listDetail`, `split`, `vsplit`, `sidePane`, `scrollPanel`, `scrollPage` (a column of a reading width that scrolls), `adaptive`, `row`, `col` |
| Menus and bars | `menubar`, `menu`, `menuItem`, `submenu`, `undoMenuItems`, `contextMenu`, `popupMenu`, `toolbar`, `statusbar`, `breadcrumb`, `pathBar`, `driveBar`, `pager`, `stepper`, `recordNav`, `findBar`, `trayIcon` (the system's tray) |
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
what `storeAppearance` keeps (0.95, docs/android-audit.md).
[docs/syntax.md](docs/syntax.md#widths-in-a-row) shows each kind of width
with the pixels it came to. Try layouts on a desktop with `RETRO_SIZE=420x840`, `RETRO_TOUCH=1`,
`RETRO_CAPTION=1` (the phone title bar), `RETRO_SCALE=150`, `RETRO_ZOOM=2`.

**Controls for a mouse or for fingers.** `setControlSizes` chooses:
`csAuto` (finger-sized on a phone, desktop-sized on a tablet and a desktop,
whose screens hold a desktop layout), `csDesktop` or `csTouch` (finger-sized
everywhere). The user chooses in Appearance (`appearanceSettings`, Controls),
kept with the look. `RETRO_TOUCH=1` is a finger on any screen: finger-sized
controls, no hover, tooltips above the finger; `RETRO_CONTROLS=touch`,
`desktop` or `auto` sets the sizes alone (`retrokit run --touch`,
`--controls:touch`). Both win over what the user kept. Dialogs open as pages
of the app on Android and iOS (`setDialogPages`);
`RETRO_DIALOGS=pages` tries that on a desktop, `RETRO_DIALOGS=windows` keeps
them windows everywhere.

## Jobs, undo, pages and words

What most apps build for themselves, in the kit:

```nim
import retroui, retroui/jobs

var feed: Job[HttpResponse]
var history: UndoStack
var nav = initPages("list")
var note = "Draft"

app "Notes", 420, 300:
  menubar:
    menu "&Edit": undoMenuItems(history)          # "Undo Typing", grayed when nothing
  if button("&Refresh"): feed = fetch("https://example.com/notes.json")   # on a worker
  if feed != nil and feed.done: label $feed.value.status   # read between frames, like a click
  pageView(nav):                                  # pages over pages, sliding in
    case nav.page
    of "list":
      pageHeader(nav, "Notes")
      if button("&Open"): nav.push("note")
    of "note":
      pageHeader(nav, "Note")                     # Back: the button, Esc, the phone's
      let before = note
      if edit(note): history.record("Typing", note, before, merge = "note")
  undoKeys(history)                               # Ctrl+Z, Ctrl+Y
```

- **Work off the screen's thread** (`retroui/jobs`): `job(proc (c: JobCtl): T = ...)`
  runs on a worker and returns a `Job` at once; the frames read its
  `progress`, `value` once `done`, `error` when it `failed`, and `cancel`
  it. `fetch(url)` is a web request as a job. The kit draws a frame when
  one ends; in a web page, without threads, a job runs between frames.
- **A terminal** (`retroui/terminal`): `terminalView(term)` with `term.spawn()`
  runs the user's shell (or `top`, `vim`, a build) in a box of the window --
  xterm's colors and keys, scrolling back, copy and paste, the mouse to a
  program that asks, kitty's keyboard and graphics protocols (its keys told apart,
  its pictures in the cells), Arabic and Hebrew shown as they are read (Unicode's
  bidirectional order, Arabic's letters joined: `bidi`), its screen read by screen
  readers; Linux, macOS, the BSDs, Android, Windows 10. Fed by the
  app, it shows a build's output in its colors. Its right-click menu takes the app's
  own items, and its Copy, Paste, text size, Clear Scrollback and Reset go in the app's
  menu bar (`terminalEditItems`, `terminalViewItems`, `terminalItems`;
  `terminalKeysFirst` before it gives the program Alt and a letter and F10).
- **Frosted glass, masks, surfaces**: `surface frostedSurface(): ...` (a
  panel blurring what is under it, rounded, shadowed), `backdropBlur(r, radius,
  tint, corner)`, `masked(r, corner): ...` (kept inside rounded corners: a
  picture in a circle); the Glass look's menus and dialogs are frosted glass.
- **Data loaded once and shared** (`retroui/queries`): `query("feed:" & url,
  proc (): seq[Episode] = loadFeed(url), maxAge = 15 * 60_000)` -- loaded on a
  worker the first time; every page asking for the same key gets the one entry
  (`loading`, `value`, `has`, `failed`, `error`); loaded again when too old or
  `invalidate("feed:")` says so, its value shown meanwhile; a failed load tried
  again before it is told; `setQuery` puts a change in at once; one nobody asks
  for let go of.
- **Undo** (`UndoStack`): `record` keeps a value before and after a change
  (`did` takes procs, for a big document); typing in a row is one step,
  `undoMenuItems` says what Undo takes back, `changed` and `markClean`
  track work not saved, and `revision` tells an app that saves as it goes.
- **Pages** (`pageView`, `pageHeader`, `push`, `pop`, `goHome`): pages one
  over another as phones go through an app; `listDetail(open, listW)` puts
  a list beside the details of what is picked where there is room, and one
  over the other on a phone.
- **Forms and grids from your types** (`formOf`, `gridOf`): a field for
  each field of an object, captioned from its name, with pragmas for the
  rules (`caption`, `help`, `required`, `limits`, `maxLen`, `multiline`,
  `decimals`, `readonly`, `noForm`) and what breaks one said under it;
  `gridOf` shows a seq of them, sorted by a header's click.
- **Movement** (`animated(target, ms)`): a number that glides to where it
  is asked to be, a frame at a time; at once when the user asked for less;
  `start = 0` counts up from there when its page first shows.
  `retroui/motion` moves things as things move: `sprung` (a spring that
  turns with the speed it has when sent elsewhere), `presence` (a box
  that comes in, and goes out before it is gone), `glided` (a box the
  layout moved glides there), `dragSnap` (dragged, thrown, sprung to the
  nearest point), `staggered` (rows one after another), `fixedSteps` (a
  simulation's steps at any frame rate), `played` (timed steps one after
  another or together, played forward and back from where they are, in a
  loop -- eleven curves: Expo, Back, Elastic, Bounce...), `travelled` (a
  box flying from one part of the window to another: a card into the
  dialog that shows it) -- frames only while something moves, nothing to
  hold. And from `retroui/core`: `appeared(r)` (a box coming into sight:
  pictures loaded only for the rows scrolled to), `resized(r)` (a box
  laid out at another size).
- **Flows that wait** (`retroui/flows`): `flow("close"): case ask("Save
  changes?", ["&Yes", "&No", "Cancel"]) ...` -- a question, a file picked,
  work on a worker, a condition, each waited for, written one after
  another; the window goes on meanwhile. The kit's own waits are steps of
  a flow too (`retroui/flowkit`, 0.98): `if not unlocked("To show the
  passwords"): return` (the screen lock), `bought(id)` (the store's sheet),
  `allowed(acContacts)`, `signedIn(provider)`, `updateFound(...)`,
  `downloaded(url, dest)`, and `keepChanges(doc.name, saveDoc(doc))` -- the
  question before a document with changes closes; a Close All is a loop
  of it.
- **Font folders of your own** (`retroui/fontfolders`): `useFontFolders(app)`
  at the start, `fontFoldersPanel(app)` in a settings page -- a folder of
  fonts on a desktop, a phone (the system's picker) or in a web page.
- **AI in your app, with the service its user chooses** (`retroui/aichat`,
  `retroui/assistant`): `newAiChat(settings, "You help with...", tools)`
  -- the tools are Nim procs with their arguments (`aiTool(name, what,
  [param(...)], proc)`); the service (any OpenAI-compatible one, a local
  Ollama or LM Studio, or Anthropic's) calls them, sees what they did and
  answers; one that changes something asks first. `assistantPanel(chat)`
  draws the conversation beside the app's work, a copilot; `uiTools()`
  lets it work the app's own controls by their names. `publishTools`
  offers the tools to agents outside the app, which `retrokit mcp PORT`
  serves over MCP -- any app worked by an AI agent. What an agent must
  not do alone is the app's to mark (0.93): `agentConfirm("Deletes the
  message")` before a control -- its click waits for the person
  (`agentAllow`) or is refused --, `agentSecret()` a value it fills and
  never reads, `agentHidden:` a part it does not see; `byAgent()` says a
  change came from one. `retroui/aiimage`:
  pictures from words, a picture changed where a mask says, something
  taken out -- through OpenAI's images API or a ComfyUI server on your own
  computer (`retroui/comfyui`, reached from a phone over your network).
  `retroui/aivector`: vector art from words -- a subject, a scene, an icon,
  a pattern -- as an SVG of plain shapes kept to what draws (`safeSvg`:
  no scripts, pictures, links or styles), placed as shapes to edit
  (`placeSvg`); by the user's service, or offline by the device's model.
  `vectorDialog(ask, settings, onDone)` is the whole Generate Vector dialog
  -- the words, the kind, the app's colors, the request on a worker --
  as Retro Atelier and Retro Board have it.
- **An AI of the device's own** (`retroui/llm`, `retroui/modelstore`,
  `retroui/devicemodel`, `retroui/meaning`): language models run in Nim
  in the app itself -- BitNet b1.58's ternary ones, Llama's, Qwen's,
  from their GGUF files -- downloaded when the user asks
  (`modelStoreDialog`: size, license, Cancel, checksum, Delete), kept
  outside the app; "This device" is one more AI service (`akDevice`), so
  the assistant, a summary or a shorter text work offline and send
  nothing anywhere; `retroui/meaning` finds texts by what they mean.
  `aiServiceForm` is the AI Connector's form.
- **Models trained for pictures** (`retroui/nnet`, `retroui/vision`):
  ONNX models run in Nim on the device's own cores -- convolutions,
  attention, 88 of ONNX's operations, the matrix products with the
  compilers' vectors (`simdnet.h`) -- and pictures put through them:
  `depthOf` (how near each place is, Depth Anything), `subjectOf` (the
  subject, U-2-Net), `readText` (the lines of text and where they are,
  PaddleOCR's detector and readers, Arabic too). The store downloads them
  as it does the language models; `tools/netcheck.py` and `netcheck.nim`
  compare any model with onnxruntime. Their big matrix products go to the
  GPU (`retroui/gpucompute`) where there is a real one and a product timed
  both ways found it quicker -- `setNetGpu`, or `RETRO_NET_GPU` at the
  start: 1 any GPU, a software one too, -1 the CPU only. The GPU is
  Vulkan's first (0.99, `retroui/vulkan`: loaded at run time, nothing to
  build with -- Windows, Linux, Android, macOS with MoltenVK; any thread),
  else an OpenGL ES context of the thread's own.
- **Long lists as they come, downloads that go on** (`retroui/lists`,
  `retroui/downloads`): `httpRequest(onChunk = ...)` hands the body over a
  piece at a time on every system, the web's threads too; `lineChunks`,
  `m3uEntries` and `xmltvProgrammes` read a playlist or a TV guide of 50 MB
  as it arrives. `openDownloads` keeps a queue that goes on where it
  stopped after the app is closed -- two at a time, on Wi-Fi only when
  asked, its progress in a notification (0.99.1).
- **Frames shown by the GPU's own APIs** (`retroui/gpuframes`, 0.99.1):
  `showFramesWithGpu()` puts the frame the CPU drew on the window through
  Vulkan, Direct3D 11 or Metal -- its changed rows only, in step with the
  display. A TV's remote moves between the controls by itself (`isTv`,
  `arrowFocus`, `tvSafe`: [TV apps](docs/tv.md)).
- **Frames drawn by Vulkan, Direct3D 11 and Metal** (0.99.2): `drawWithVulkan()`
  (or `RETRO_GPU_API=vulkan`) has the GPU renderer draw with Vulkan -- pictures,
  text, frosted glass, Retro Atelier's filters -- on X11, Windows and Android;
  `drawWithAngle()` draws through ANGLE (Direct3D 11 on Windows, Metal on macOS)
  where the app has its libEGL and libGLESv2 beside it. Frosted glass is blurred
  on the GPU with nothing read back, the same pixels as the CPU's. On Android a
  video goes into a GPU texture and is drawn as any picture
  (`retroui/videotexture`); in a browser the frame goes up from a worker by
  default, or through WebGPU (`?webgpu=1`).
- **Each system's own GPU API** (0.99.5): the GPU renderer is written
  straight against Vulkan (Android, Linux on X11) and Metal (macOS, iOS),
  OpenGL where they cannot start -- the newest tried first, its first frame
  checked, the next one taken without a word when it is wrong
  (`gpuDescription()` says which and why); its shaders written once and
  made ahead into SPIR-V, GLSL, MSL, HLSL and WGSL (`tools/shaders.py`), its
  pipelines kept on disk for the next start. `setGpuApis([gaGl])`,
  `RETRO_GPU_API=gl|vulkan|metal`, `-d:useOpenGl` choose.
- **Direct3D and WebGPU** (0.99.6): Windows draws with Direct3D 12, then 11
  (`retroui/d3d12`, `retroui/d3d11`: nothing to install, the shaders
  compiled once and kept), a page with WebGPU, then WebGL 2
  (`retroui/webgpu`; `?webgpu=0` keeps WebGL 2) -- the same pixels as the
  CPU's, the kept pictures say. OpenGL ES on Vulkan (`vkgl`) is gone: Vulkan
  draws through its backend. `RETRO_GPU_API=d3d12|d3d11`, `-d:useD3D12`,
  `-d:useD3D11` choose; `RETRO_D3D_DEBUG=1` puts the debug layer's words on
  the console.
- **Smooth on a phone** (0.99.7, from an IPTV player's reports on a
  tablet): heavy work held until nothing moves (`runWhenStill`,
  `pageMoving`); new pictures sent to the GPU a few a frame, a placeholder
  meanwhile (`gpuUploadBudget`), the glyphs of the next rows made ahead; a
  scrolled view's first move as quick as the rest; a frame report by page
  and by what went on (`startFrameReport`, `frameReportText`); This Device
  in the About box (`deviceFacts`). Vulkan draws on the Wayland driver and
  the screen driver too; `retroui/switches` sets each `RETRO_*` switch from
  the code; `retroapk --variant:NAME`. retro_exoplayer 0.3: what a stream
  that shows nothing waits for, a time out, the sounds no decoder plays.
- **Stable on every system** (0.99.8): macOS and iOS build again, Vulkan's
  swapchain as its validation layer wants it, Canvas2D and Lottie a tenth of
  their allocations, avatars none; a notification's buttons on Linux
  (`notify(actions = ...)`, `notificationActions`); `retrokit run --hot`
  loads the app's changed code into the running window (Linux), the window
  and all the kit holds kept; iced and Slint measured beside the kit
  (docs/benchmarks.md).
- **Drawn by hand, and a TV's lists** (0.99.9, from a clock app's and an
  IPTV player's asks): discs and rings drawn by the GPU's shader (one that
  grows each frame costs nothing more), `arc`, `discs`, `faded` (a part of
  the frame seen through as one layer), `Hit.dragging`, `padded`,
  `centered`, `column(maxW)`, `scrollArea`, `sheetCard`, `text(align)`,
  `screenRefreshHz`, `frameVerdict`; `retroui/timezones` (any zone's time,
  Android's zone file too), `retroui/notifyat` (a notification at a time,
  repeating on weekdays -- the system's alarm on Android, the app closed);
  `indexListAsync` (86 000 channels in order and searchable, made on a
  worker); `retroapk --small`, `--size-report`; a self test from the
  command line (`scroll:`, `report:`); retro_exoplayer 0.4: the subtitles'
  look, the bit rate and frames dropped, a recording.
- **Glass in a floating window** (0.99.10, from a floating player's asks):
  a picture held back by the GPU's upload budget comes the next frame, a
  rounded one never as a square; Vulkan keeps a clear window clear;
  `glassMaterial(show = gsTint)` (the app's own blurred picture under it,
  nothing blurred again); `drawBitmap(r, b, radius, squircle)`,
  `beginMask(squircle)`, `glassCorner`; `blurredPicture`;
  `floatingPlace()`; `retroui/wallpaper` (the home screen's wallpaper:
  frosted glass where the system blurs nothing); `frameWork()` (a frame's
  own cost, the wait for the screen left out); 8 MB less held with Vulkan.
- **Less memory, the GPU faster, the same on every system** (0.99.11): at
  rest the app lets go of what is not on the screen (`restTrimMs`,
  `onRest`), a picture the GPU holds kept once; rounded shapes, shadows,
  lines, arcs, pictures in rounded corners and the glass material drawn by
  their shaders, nothing sent as they change; Direct3D 12 keeps its
  pipelines. The system's blur, the wallpaper and the window's place on the
  desktops; other apps' media sessions, Windows Hello and ICU's time zones
  on Windows; notifications at a time with the app closed and with buttons
  on Windows, macOS and iOS; a background check on the desktops and iOS;
  `drawVideoTexture` off Android; clipboard pictures on phones and the web;
  picture in picture on the desktops; Wayland's desktop shortcuts.
- **Exact, Vulkan straight to the window, the rest on more systems**
  (0.99.12): picture in picture back exactly where it was; the GPU's shapes
  the same pixels wherever they are drawn; Vulkan draws the frame straight
  into the window's images (no copy of it put on the screen), and on
  Android reads a video decoder's pictures in place (`setVulkanVideo`, opt
  in); iOS's picture in picture and drag and drop with other apps; a
  Windows toast's buttons with the app closed; notification buttons for a
  bare program on macOS; the blur behind a clear window on Wayland.
- **Around the frame** (0.99.14, from a clock app's speed log on a tablet):
  calls into Android off the frame (`retroui/offframe`: notifications,
  `keepScreenOn`, `notifyAt` -- 10-46 ms each before), `notifyAt` written
  once a frame; dots under a small blur send the GPU nothing (`discs` apart
  are their shader's, a fading shape keeps its mask, a blur's textures kept);
  the frame report by each frame's own work, late by the screen's refresh;
  `memoryFacts()` (the GPU's driver, the dex, the kit's fonts and atlases);
  the `app` block's names safe to capture in a closure.
- **The speed log, a picture as a frame, the Nim rules measured** (0.99.15,
  from the same tablet and a floating player): `speedLog()` (`retroui/speedlog`:
  Record, Stop, Copy, Share -- the device, the memory every 5 s, each page's
  frames as a share of a refresh, each touch, the kit's system calls timed,
  findings in plain words); `ninePatch` (`retroui/ninepatch`: the user's art,
  a skin, a game's panel -- corners kept, the rest stretched or tiled, .9.png
  read); `sheetScrim`; every call into the system a span of the report;
  an atlas grown and a page's glyphs made between frames (`warmText`);
  "animating" apart from "at rest", frames per input counted; nothing made
  in a frame that changed nothing (counted with `-d:nimAllocStats`,
  `RETRO_STRICT`); `job(key, debounce)`, `query(group)`; no cycles, clean
  under `--mm:atomicArc` -- the kit kept ready for Nim 3 (docs/nim3.md).
- **Pictures that come, a recording with no player, nothing made at rest**
  (0.99.16, from an IPTV player and a clock app on a tablet): Android's
  cache folder the app's own (pictures were downloaded and never kept); a
  picture whose file the cache kept comes on the next run; `pictureError`
  says why one failed; pictures in a `memo`'s code drawn into their places,
  the memo not run again; `indexListAsync(byName, pass)` (a provider's own
  order, the app's pass on the worker); `recordStream` (a live stream
  recorded from its address, the channel left); a late frame's slowest
  containers named; the speed log's notes, one rate and a gesture of its
  own; a short rest keeps what the next frame needs, a blur's textures
  reused, sound and vibration off the frame (Android); alerts, sheets,
  labels of several lines, charts' axes, `grid(data)`, the Open dialog and
  the screen readers' tree make nothing at rest -- five examples checked
  with none in CI (`tools/restallocs.sh`), and a whole app's pages
  (Retro Tasks, a phone's and a tablet's); Java asked only when it has
  something for the app (a notification's button, a share, a link):
  Android apps asked it every frame, Java's garbage by the megabyte a
  minute.
- **Where the time went, said by the kit** (0.99.17, from a clock app and
  an IPTV player on tablets, and a media app): a late frame's container
  says its longest stretch of the app's own code and between which of its
  parts; the report counts the pictures that failed by why, and says where
  Vulkan's pipelines are kept and what was read (on Android they were
  never kept: every start made them again); a page's first frame lists
  the glyphs `warmText` should have made; "the rest" of the memory by
  name and the GPU's textures by part. `pictureFromBytes` for a picture
  in memory; Android asks Java less (`cancelNotifyAt` of a tag never set,
  `haptic`, `powerSavingNow`, the system font's text); invoice, ledger and
  charts make nothing at rest too (numbers, dates, combos, grids' titles,
  charts' legends, trees, phone controls' cut text).
- **CI passes everywhere again, and three real apps to read** (0.99.18):
  Dial (a timer, alarms, a stopwatch, world clocks), Ramsa TV (an IPTV
  player for phones, tablets and TV boxes; its folder GPL-3, the kit MIT)
  and Now Playing (what any app plays, floating over the others) are in
  `examples/`. The speed log counts a call once even when the call round
  it ends a frame later, names sound and buzz, says once that the screen
  changed its rate, and gives glyph sizes as `warmText` takes them; failed
  pictures counted by kind and server; a late frame's stretch named by the
  memos it lies between; Vulkan's first pipelines made on the cores at
  once; a web view's engine of your own (`registerWebEngine`); what the
  fuzzers and the sanitizers found mended (a PSD of 32 GB, a font's ranges
  that took minutes, two threads' buffers and a request's headers never let
  go of); a chart's numbers no longer made each frame on 32-bit systems.
- **The web in the app's frame** (0.99.19): `webView(..., inFrame = true)`
  draws the page as the kit's own -- under glass, clipped by a panel that
  scrolls, moved by an animation, under the app's menus --, the presses,
  the wheel and the typing over it given to it: WebKitGTK off the screen on
  Linux, the page laid under the app's picture and copied as it draws on
  Android 8 and later; elsewhere the system's view as before. An engine of
  your own draws in the frame the same way (`WebEngineProcs.frames`).
  Every example counted at rest: five more allocate nothing (pixel icons,
  settings, the device's name and battery no longer made or read each
  frame); the nightly workflow runs again. On Android a page whose engine
  crashed, or accessibility going off, no longer stops the app.
- **The 1.0 candidate** (0.99.20): the deprecated names gone (the
  CHANGELOG says what to write), each name spelled one way, every exported
  routine documented and the API reference on the site (`/api`); a text made
  once for what it shows (`keptText`) and the kit's own frames at rest made
  of nothing -- eight more examples allocate nothing; `webView(..., inFrame =
  true)` on macOS and Windows too (`webFramesBySnapshot`); Chromium as a
  `webView` engine of its own (`packages/retro_cef`); a Windows build with a
  manifest (#11), a stream's memory kept flat on Linux (#12).
- **Less memory, the GPU and the CPU faster** (0.99.21): a font's bytes
  kept once and shared, a font file mapped instead of read; small pictures on
  the GPU sharing pages, a canvas sending only the rows that changed; Retro
  Atelier, Retro Board, Dial, Task Manager, Retro Navigator and Ramsa TV at
  rest making nothing; an Android page in the frame read by Vulkan in
  place; Vulkan on Linux loading only the drivers of the machine's cards;
  turned sprites drawn in fixed point; every example measured on the CPU and
  the GPU (`tools/appbench.sh`, the Performance workflow). The release builds
  Dial for every system and Ramsa TV for Android.
- **A dashboard's parts, a tablet's browser** (0.99.32): what building Dhakira found -- a
  bottom sheet's room, Harmony's segmented and bars, a segmented filling its group, `space(0)`
  a cell, a test's run keeping nothing, `std/osproc` on Android with no `.nims` -- fixed, and
  what it drew by hand made the kit's: `surfaceCard`, `ringProgress`, `statTile`, `legendDot`,
  `meterBar`, `trendChart`, `busyBar`, `noticeCard`, in every look, light and dark; parts that
  rise in as their page opens, pages that slide, numbers that count up; root on a rooted phone
  (`runAsRoot`), the memory's own numbers, the system's settings pages. The web view carries a
  browser: pages asleep and woken where they were, find in page, each request's rules, each
  site's scripts and styles, a page's settings and profile, what the engine can do asked; a
  sidebar, rows dragged into order, a command palette, a peek window; GeckoView as an engine on
  Android (`retro_geckoview`). Dhakira as an example; Retro Navigator 0.7 with all of it.
- **Windows starting again, the nightly green, pages told and asleep** (0.99.33): an app that
  stood still on some Windows machines as Direct3D compiled its glass (#15) starts -- the shaders'
  loops sample at level 0, compiled on their own thread from the start with a time at most, the
  GPU guard reading "Direct3D 12" whole, the hang watcher telling a start that sits; every
  failure of the nightly fixed (a use after free in `keptText`, a raw photo read past its end, a
  CFF font's half minute, the 32-bit run's, Retro Atelier's book windows held by their dialogs);
  a web engine that says when its page changed asked then, not every second; WebKitGTK's pages
  asleep for real, and pages hidden -- and videos behind -- let go of when memory runs short; `webAppKeys`, a palette's results that come later, a sortable row moved by
  its keys; GeckoView's file chooser, zoom, extensions and tracking levels; the designer knowing
  the dashboard's and the browser's parts; Retro Navigator 0.8.
- **Another kit's ideas, faster first frames, CI green again** (0.99.35): Vulkan's first
  pipelines made with the device while the window is made (`vulkanEarlyPipesMs`); the system
  asked off the frame and its answer kept (`keptAsk`: Android's picture in picture, online,
  metered, the media session); many dots one command for the shader; a fill under an opaque
  picture rounded by the shader, `roundedOnce`; a page's first frame counted apart ("SLOW TO SHOW");
  `warmWebEngine()`; kitty sent only what changed. A grid's frozen columns and a range of
  cells, calendars of several months, `toggleGroup`, `badge`, `copyButton`, `avatarGroup`,
  `keyCaps`, `descriptionList`, `drawer`, stepped charts, theme files, a language server in the
  code editor; lessons 22 and 23; every failure of 0.99.34's CI fixed.
- **GPUI's November, the kit's way** (0.99.36): macOS's refresh through the view's own display
  link (macOS 14); the GPU's batches joined where nothing between them touches; what later fills
  cover not drawn (`gpuCut`); a shape not drawn before covered by the GPU's shader from its
  edges, no mask made on the CPU (`gpuPathsCovered`); a spinner and a shimmer drawn again by the
  time alone (`timedPart`), the app's frames four a second; an emoji, a flag, a letter's marks
  never cut in two; a long GIF through one picture. From Ramsa TV's log: a font's first use, a
  frame's set-up and input to the glass named in their parts, Vulkan's swapchain kept on a
  "suboptimal" that changed nothing. Android 16's Back and keys with a web page, every failure of
  0.99.35's CI and nightly fixed.
- **Rune's, Dolphin's, Cruise's, FerroUI's and CPUI's ideas, Dial at rest, macOS starting again** (0.99.37): a lens's
  dispersion (`backdropBlur(..., dispersion)`); a slow 3D view drawn at half size while it turns;
  Vulkan's read backs through one kept buffer; Direct3D's shaders compiled
  when the kit is made (a Windows app's first start compiles none); a pass on the GPU not waited
  for while its pipeline is made, drawn the other way that frame, and what is left made while
  nothing moves on every API; what animates moves on the screen's beat (Android);
  a slow frame says the time its thread did not run, and the judder of a page that moves is
  counted; a colour never overshoots; the page left last time shown at the next start
  (`retroui/lastframe`); streamed words fade in (`streamingText`); knobs to tune by eye
  (`retroui/knobs`, F11). FreeSans has the symbols a label wants (✓ ✗ ←), a tab moves to its
  stop, a shape that stays drawn by the GPU from the tiles it kept; Dial's every page with no
  allocation at rest; 0.99.36's CI failure fixed. From CPUI: a hidden window gives its frame's
  memory back (`dropFrame`), a text joined each frame without a new string (`joinText`), each
  benchmark scene held to a budget of its own, a macOS frame shown from IOSurfaces (opt in,
  `RETRO_MAC_IOSURFACE=1`). macOS apps start again (0.99.35 and 0.99.36 crashed at the start).
- **Jamra 0.8.7's findings, Mermaid's state, class and entity diagrams, Smart Objects shared**
  (0.99.39): a sized `label` keeps its lines (none allocated a frame), a tool button switched on
  without 3.1's dithering in the newer looks, `htmlBlock`'s gap before a styled word at a font
  size gone; `stateDiagram`, `classDiagram` and `erDiagram` drawn; a Smart Object's picture shared
  by every one made from it, not copied (`SmartPx`); `tools/heldblocks.py` names what an app still
  holds; Every system's Windows GPU job green again.
- **Ramsa TV's fonts, Kaff's launcher calls, 0.99.39's CI** (0.99.40): an app that carries only
  its own font (`-d:retroFonts=none`) starts, and what its font has not comes from the system's
  fonts, found by the letter (`setFontFallback`) -- Chinese, which drew nothing, is drawn; a
  launcher's calls (`retroapk --home`, `installedApps` with the work profile, `packagesChanged`,
  `homePressed`, `themedIcon`, `notifiedPackages`); a picture in a colour, text cut and wrapped as
  a text box wraps it, `focusEdit`, `swiped`, a sheet in a column; a `memo` under a pointer at rest is drawn as kept --
  on Windows it ran every frame the mouse lay on it; a Smart Object's shared picture counted once
  in what Retro Atelier holds; `htmlBlock`'s pieces measured word by word; the guide's pictures
  made in a fixed count of frames; Android's emulator checks bounded where the emulator ended.
- **An address typed opens its page, widgets bound to a copy** (0.99.42): Retro Navigator's
  Location box chooses the whole address at a tap, as every browser's (on a tablet the address
  went after "about:welcome" and the welcome page stayed); a keyboard's new line taken as Enter;
  a page asleep woken for another address loads it; a widget bound to a copy made in the frame
  said in a debug build, `keptCopy` for it, and known by its place under AddressSanitizer; Rate
  Monitor's list -- an app's own font alone with its Arabic joined from the first frame, a
  scheme's fade that ends, `offscreen(w, h)` taller than the window, `copyToShared` into the
  phone's Pictures, `fieldStyle`, a card's own line, "&" before a space the word, no allocation
  at rest in a date field or a menu button, `floatCard` over a page in use, `assistantPanel`'s
  short tool lines and bubbles, Anthropic's answers streamed --; examples/appfont; CI's tests in
  three parts at once.
- **A style for every control, regions as maps, DartNative's ideas** (0.99.43): `styleAll` draws
  every kind of control the app's way from a few colors (`checkStyle`, `toolStyle`, `linkStyle`,
  `chipStyle`, `cardStyle`, `tabStyle`, `listStyle`, `menuStyle`, `progressStyle`, `bubbleStyle`,
  `sheetStyle`, `tipStyle`, `scrollStyle` beside 0.99.42's), `styleNone` gives them back; a
  scheme's fade runs to its end at rest, the page under a sheet with it; `keSend`,
  `notifyChannel`, `httpUpload` and `upload` with their progress, `accessActions` (a swipe's
  actions, Move up and down for a screen reader), `testId`, `backGesture` (Android's predictive
  Back), `keepKitState`, a network picture tried again and drawn the app's way while it comes,
  `sharedFolder`; `regionShapes("OM")` -- a country's regions as a map --, `chosen` regions,
  the arrows from region to region, a node each for a screen reader, `showPart(m, wpGcc)`;
  `webRead` -- a page read with no window on Android, in a background check too (0.99.44: and on
  Linux, WebKitGTK) --; a widget bound
  to a copy made in the frame keeps its id in every build. Jamra's: `htmlBlock(selectable = true)`
  (the mouse, a finger held on a word and its handles, Copy, Select all, Share; `htmlView` by a
  finger too), `Feed.held`, the system's light or dark followed as the app comes back and as
  Android's night mode changes. On the web: a finger on a tablet whose browser says it has no
  touch screen scrolls, and the keyboard comes up for a text box on phones and tablets.
- **The Web look, the parts of web apps, foldables** (0.99.44): `lookWeb` draws every control as
  today's web apps do, from shadcn/ui's tokens (`useWebTokens`, `webTokens(wbZinc, wcViolet)`)
  or from one color (`useWebAccent`, `RETRO_ACCENT`), an app's own style still winning; Harmony's
  black main button and white segment, Gloss with today's edges; `retroui/parts` --
  `buttonGroup`, `inputGroup`, `otpEdit`, `phoneEdit`, `multiSelect`, `hoverCard`, `navMenu`,
  `pressable`, `themeToggle`, `maskedPicture`, `marker`, `statusDot`, `statusPill`, `aspectBox`,
  `carousel`, `stepTrack` --; `foldState`, a split's divider on a foldable's fold and dialogs
  beside it (`RETRO_FOLD` to try); a start three times quicker on Linux, `retrokit small
  --lean` for a small program; gui-bench's scenes measured (`tools/bench.py --guibench`).
- **Cells that scroll, the window's queue kept to one** (0.99.45): `visibleCells` lays cells of
  one size in rows that scroll -- only those in view made, each a control with its keys, the
  arrows going from cell to cell --; `memoAgain` runs a memo's code again; `setGlassPace` (on with
  `setLowLatency`) holds a frame a refresh when the glass's times say more than one waits at the
  window; `retrokit small --lean` leaves the inspector and the script driver out; a GPU atlas
  grown named in the frame report; Jamra 0.8.15's: a selectable block in a feed's row,
  selections in one band a line, Gloss's side items off the charcoal, a desktop's finger a
  finger's (`Event.fromFinger`: Windows, X11, Wayland); `composer` -- a message's box one line
  high that grows --, `workingDots`, `sideMenuSection`, menus six points under their button in
  today's weight; Jamra 0.8.16's: `liftMenu`'s dimming, rows and corners, `MobileStyle.systemNavBar`
  and no gray scrim under Android's bars, the Web look's status bar, a word's tool button in
  Glass, Gloss's side menu neutral; Jamra 0.8.17's: `appBar` (the app's controls on the look's
  bar, `barInk`, `bleed` exported), `tableItem` (a row whose content is its body), `tableHeader`,
  `swipeCommit` (a swipe that does it), split bars in the look's style with a grip; 0.99.44's web
  build fixed.
- **Windows 11's look, iOS's measures** (0.99.46): `lookLumen` draws every control as Windows 11's
  own apps do, at their sizes and colors, light and dark, in the accent a person picks
  (`useLumenAccent`); the Glass look at iOS 26 and 27's measures -- text of 17 with a finger, rows
  of 52 on plain cards, a switch of 63 by 28, bar buttons of 44, a tab bar of 62, alerts, action
  sheets and menus as the system's --; symbols drawn as lines and titles in the semibold in both;
  `button(accent = true)` in Glass in its color again.
- **Each surface its ink, one owner for a press** (0.99.46, Jamra 0.8.18's findings): the page, a
  bar, a chosen row and a control's own face each have their ink (`hereInk`, `withInk`), and 72
  controls and the guide's 315 examples are measured on what is under them in every look
  (`tests/test_inks.nim`, `SHOTS_INKS`: no control's words under 3 to 1);
  `feedRow`, a feed's row in one call -- tap, swipe, hold and scroll never answer the same press,
  the order written in docs/hig.md --; `split` with a smallest size for each side, the arrow keys and
  a finger's room; the chosen text of an `htmlBlock` given to the app, with items of its own in its
  menu; `warmFont`; long threads of blocks no longer laid out anew every frame; `retrokit small
  --why`, what each module adds to a program; the web build one program unless `--threads`.
- **0.99.40's CI on Android** (0.99.41): `homePressed` told on Android 15 and 16 too (the app
  started, not only focused); the launcher check's notification listener named right; the
  WebView's typing check's field fills its view -- the tap had landed under it.
- **Jamra's findings, 0.99.37's CI and nightly, Mermaid diagrams** (0.99.38): Windows builds again
  (0.99.37's Direct3D shaders crashed Nim's compiler on Windows' stack) and its frames allocate
  nothing; Mermaid's flowcharts, sequence diagrams, pies and Gantt charts drawn in Markdown
  (`retroui/mermaid`); from an HN reader's findings: a dark Android app no longer white behind the
  system's page, `htmlBlock` right to left and its spaces, a hang report that does not count the
  background, `swipeActions` behind any row, a tool button's set state, the chosen setting, a quiet
  split bar, `typing()` and `entered()`, a heading that wraps, `setTitleBar`, `webAvailable`;
  the names deprecated in 0.99.37 gone.
- **Nim 2.4.4 only, nothing deprecated, CI's failures fixed** (0.99.31): the
  kit made and tested with Nim 2.4.4 or newer, 2.2 no more; `takePress()`,
  `RETRO_WINDOW_SURFACE` and the last old names gone; Direct3D 12's pipeline
  library given bytes that outlive it (CI's crashes at a second start and at
  exit); the examples at rest counted on the frames that changed nothing; the
  background quiet before the app's globals go; Windows' bench drawn by the
  processor on the runner, a worse scene run again before it fails; Android's
  emulator checks running the parts they ask for, and ending in their time
  when the emulator freezes. From Reel: a control of your own that keeps a
  finger's drag (`interact(id, r, drags = true)`), a picture drawn over a
  mesh on the GPU and the CPU (`drawBitmapMesh`), a value thrown to a step
  (`flung`), photos read off the frame, Reel as an example and lesson 21.
- **Glass times everywhere, the web's lag, measured** (0.99.30): when frames
  reach the glass on Windows (DXGI's frame statistics, Direct3D 11 and 12) and
  on macOS and iOS (Metal's presented time), beside Android's and Wayland's; a
  web page's inputs with the browser's time of each -- the kit's finger
  prediction there too -- and its canvas drawn past the page's compositor
  with `setLowLatency`; the headless tests on Windows and macOS in CI; a
  guide page and lesson 20 on speed, memory and latency.
- **Lower latency, less memory, steadier** (0.99.29): Android 13's frame
  timelines steering the late start and a finger's lead; iOS frames paced to
  the screen at a ProMotion screen's 120 Hz; tearing on Direct3D 11 and 12,
  Direct3D 11's waitable swapchain; Wayland's "input to the glass";
  front-buffer ink on Vulkan; an app in the background letting go when
  Android asks; a lost Vulkan device made again; Android's "not responding"
  written into the fault log with where the app's thread was; ThreadSanitizer
  in the nightly run. From Ramsa TV's report: each Vulkan pipeline said found
  in the cache or made anew, a download list asking the network nothing while
  idle, a row of controls dividing the profiler's stretch; pull request 14's
  web clock. For Now Playing (2.10.1 in the examples): a session picture's
  stamp, `floatingTap`, `wrapLines` in a style, `drawBitmapFaded`, a marquee
  faded at its ends, `literalLabel`.
- **Ultra low latency** (0.99.28): on Android each touch handed over as it
  comes, the screen at its highest rate during a gesture, the system told
  what frames take and the app's thread at the display's priority; a
  finger's frames begun just before the refresh (`setLateStart`) and its lead
  to the glass; one frame queued for the screen at most on Vulkan
  (FIFO_LATEST_READY; 0.99.45 elsewhere by the glass's times, `setGlassPace`), Direct3D and Metal
  (`setLowLatency`); tearing for games
  (`setTearing`); front-buffer ink for a pen (`frontBufferInk`); the device
  check trying each way on a tablet.
- **A TV channel's memory flat, the first frame sooner, the controls cheap at
  rest** (0.99.27): a live stream played by GStreamer's new demuxers even
  where the system ranks them under the old ones (issue 12: 50 MB a minute,
  now GStreamer's own half a megabyte); the first frame of an X11 app drawn
  by the processor while the GPU starts (49 ms where OpenGL's came at 77);
  every example of the guide measured a frame at rest (`tools/controlcost.py`)
  and the costliest made cheap -- a table's charts, the glyph picker, the
  font lists, the file views, the code editor, the terminal's Arabic rows, the
  calendars; the device check trying 0.99.26's switches each way on one
  tablet; and Nim 2.4.4.
- **Speed, memory and lag, better and steady** (0.99.26): the lag a person
  sees, from the input to the light on the glass, where the system says when
  each frame was shown (Vulkan's display timing, Android's EGL timestamps);
  Vulkan's device made while the app starts (the first frame 123.5 ms where
  it was 133.5 on lavapipe); the lead of what a finger scrolls from the
  system's own times of the finger; frames
  paced to the screen on Android; which part of an app's memory grows, by
  the system's map and Android's own count; CI failing the slowest frames
  and memory whose floor keeps rising (`tools/scenesoak.py`); and every
  tutorial step building by itself (issue 13).
- **The fastest for 2027, measured** (0.99.25): Vulkan on Android draws a
  phone held on its side turned on the window's images, so the system
  turns no frame (pre-rotation); lag is measured from the system's own
  time of each input (the frame report's "input to the screen";
  `tools/bench.py --latency`); release APKs leave out the code nothing
  reaches; and the kit beside Dear ImGui and egui on the same list,
  each drawn by the same software OpenGL (Mesa's, on Xvfb): a tenth of
  their processor's time a frame -- it draws only what changed. And the
  apps' reports: the screen's rate from its vsyncs on Android, GPU caches
  kept across kit updates, a scroll frame's move 8 times cheaper at
  tablet size, Dial 2.18 and Now Playing 2.7.3.
- **Less memory, less sent to the GPU, quicker on the processor** (0.99.24):
  a shape that changes every frame sends only its edges' coverage to the
  GPU (the bench's new paths scene: 46,737 pixels a frame where it sent
  299,591); Android and Vulkan show only what changed, a kept frame not
  drawn into is let go of; OpenGL's programs kept on the disk;
  turned and resized pictures four pixels at a time (the turned sprites
  24.5 ms where 29.2), arcs and shadows measured only where they fade
  (4.8 ms where 5.8); FreeSans no longer unpacked at the start -- each
  measured against 0.99.23 in turn, the same pixels.
- **A rectangle a record, and the apps' reports** (0.99.23): the GPU sent
  each rectangle as one record of 64 bytes drawn as an instance (OpenGL
  ES 3, OpenGL 3.3, Vulkan), not four corners of 40 -- bunnymark's 1.6 MB
  a frame now 0.64; the driver's `nodialog` step (Ramsa TV's New Block
  dialog opened at every start); the frame report's glyphs named by their
  letters, its pages with their first frame's time, a refresh rate guessed
  from the frames called a guess; Vulkan's own memory said beside the
  memory no one is named for; new fuzz targets for KTX, ETC2 and fonts;
  the device check and the live check saying on real hardware what runs
  only there (ETC2 on a phone's Vulkan, VA-API's dma-bufs).
- **Fewer copies, less memory, faster** (0.99.22): pictures kept as ETC2
  blocks (`retroui/etc2`, KTX files, `tools/etc2pack.nim`) that the GPU
  reads as they are; a Lottie's gradients and masks drawn by the GPU beside
  its shapes, its frames allocating nothing; the bench's scrolling scenes
  allocating nothing a frame; a font's styles read when first drawn (a
  first start 130 ms to 74); Retro Files answering a local disk at once and
  Task Manager making its pages once a sample (both counted at rest in CI);
  a video's pictures copied a word at a time on Linux, and taken as
  dma-bufs where the decoder can (`setDmabufVideo`, opt in).
- **Graphs that lay themselves out** (`retroui/forcegraph`):
  `graphView(g, h, sel)` shows a `ForceGraph` -- nodes that push each
  other away, links that pull -- moving until it settles, its nodes
  dragged; `retroui/forcelayout` is the layout alone, with no window
  (`settle`: a mind map arranged, Retro Board's Tidy Up by Arrows).
- **Words in other languages:** `retrokit strings app.nim --lang:ar`
  writes every text the app shows into app-ar.txt for a translator (and
  keeps the translations when run again); `loadUiStrings` reads it for
  `setUiLanguage`. `trn(n, "{n} file", "{n} files")` takes the number's
  form in each language (`pluralForm`: Arabic's six, Russian's and
  Polish's three...).
- **Code** (`codeEdit`): Nim, Python, C, JSON and shell colored as typed,
  line numbers, indenting, Ctrl+/ comments, find, its own undo.
- **The system's tray** (`retroui/tray`): `trayIcon(png, tip, menu)` --
  the notification area on Windows, StatusNotifierItem on Linux, the menu
  bar on macOS -- with its clicks and its menu's picks as events.
- **Feeds** (`retroui/feeds`): RSS (with the iTunes and Podcasting 2.0
  tags), Atom and OPML read and written, in pure Nim.
- **The app's state kept** (`keepState`, `restoreState`): what the user
  was doing -- the page, a draft, the list -- written as NIF as the app
  goes to the background or ends, and read back as it starts: Android and
  iOS end an app whenever they need its memory. `retroui/nif` writes any
  value as NIF text and reads it back (`toNif`, `fromNif`, `saveNif`,
  `loadNif`).
- **Values never changed in place** (`retroui/persist`, in `import
  retroui`): a vector, a map, a set, a rope and a box (`PVec`, `PMap`,
  `PSet`, `Rope`, `PBox`) whose versions share all they didn't change -- a
  thousand undo steps of a big document for next to nothing, what changed
  between two versions found at once (`diff`); builders for a large one.
  Their numbers are in
  [docs/benchmarks.md](docs/benchmarks.md#persistent-collections).

[Retro Podcast](examples/README.md#retro-podcast) is built from all of
them; the Gallery's Forms & Code page shows them, and its View, This
Page's Code (Ctrl+U) shows how each page is made.

## Text and icons

```nim
text(x, y, "Plain", c)
text(x, y, "Big bold", c, style(bold = true, size = 2.0))
text(x, y, "مرحبا بالعالم", c)                  # joined, right to left
label nfFolderOpen & " Documents"              # an icon inside text
toolButton(nfCopy, "Copy", size = 1.3)
image(x, y, glyphIcon(nfFolder, color(222, 170, 40), 24))   # as an Icon
```

`TextStyle` has `bold`, `italic` (the font's own italic, not a slanted
copy), `mono` (FreeMono), `serif` (FreeSerif), `read` (a paragraph's text;
the UI's font), `underline`, `strike`, `size` (times the UI's text size)
and `rtl`. `textWidth`, `lineHeight` and
`FontH` measure. The icon constants (`nfFolder`, `nfCog`, `nfGithub`...,
`nerdIconNames` lists them all) come from Font Awesome, Material Design,
Seti and Devicons via Nerd Fonts. Characters in no built-in font (CJK,
emoji) are drawn by the platform.

**Drawing.** Apps draw into one software framebuffer cut in tiles: only
the tiles whose commands changed are drawn (on all cores) and sent, and a
picture changed in part (`changed(bitmap, rect)`) only there; nothing at
all when nothing changed. The framebuffer is the window's own memory where
the system lends it -- shared with the X server (MIT-SHM) on X11, a DIB
section on Windows -- so a frame is never copied on its way to the screen
(`RETRO_SURFACE=0` copies it, as before 0.26). Where the platform has OpenGL ES 2 / OpenGL 2.1
(EGL on X11, Wayland, the screen driver and Android, WGL on Windows, OpenGL
on macOS, OpenGL ES on iOS, SDL's on SDL, WebGL 2 in a browser with a real
GPU -- loaded at run time, nothing to link; 0.99.3 for macOS, iOS,
Wayland, the screen and SDL) the frames are drawn by the GPU instead: the same commands as
rectangles from textures the CPU makes once (text, icons, shapes),
pictures as textures sent only where they changed. A start-up self-test,
a fall back to the CPU and a guard against a crash at start keep a bad
driver from hurting; `setGpuMode(gmAuto/gmGpu/gmCpu)` or "Drawing" in
`appearanceSettings` chooses. The text is drawn at the screen's own
resolution on every screen; on HD and 4K screens pixel icons are scaled
with Scale2x and Scale3x, and small marks are drawn at the screen's
resolution (`setHdText(false)`: the pixels of 1998, magnified). There is a true-black OLED theme; in it (and in Dark) the pixel icons are
drawn as their line twins -- Nerd Fonts symbols in the text's color, crisp
at any size (`setIconStyle`).

**Big images.** The photo engine (`retroui/photo`) shows a change being made
with the mouse -- a layer moved, transformed, adjusted -- before it is done
(`LivePart`): the view's pixels are composited straight from the layers at
the view's size, and the full-size pixels change once, when it is put down
(`touchWhole` hands the old ones to the undo step without a copy). On a
70-megapixel photo, dragging a layer costs about 8 ms a frame and Free
Transform 25 ms.

**The fonts.** Every app's text is in **the system's font** (0.92) unless
it chooses otherwise -- Segoe UI on Windows, San Francisco on macOS, the
desktop's own on Linux (KDE's, GNOME's or MATE's setting, else fontconfig's
sans-serif), Android's (Roboto, or its maker's), San Francisco on iOS where
its files can be read -- with its bold and italic, and **FreeSans** for the
letters it lacks (Arabic, most often) and on the web or wherever no font of
the system's can be read (`ufSystem`, `systemFontRead()`, `systemFontName()`;
`setUiFont(ufSans)` before `app` for FreeSans always; `RETRO_FONT=sans`
to try; tests and the guide's pictures build with `-d:retroNoSystemFont`).
FreeSans's Arabic is **RetroSans**'s, my own, drawn to FreeSans's weight,
heights and baseline -- Latin and Arabic of one size and weight in a mixed
line -- in its regular, bold, oblique and bold oblique (the Arabic has an
italic too), merged into the kit's FreeSans by `tools/genfreefont.py
--arabic` with FreeSans's Latin, Greek, Cyrillic and Hebrew as they were.
Its Arabic is shaped by its own OpenType tables: the joining forms from
GSUB, the vowels and marks where GPOS puts them. Paragraphs (`paragraph`,
Markdown's text, `style(read = true)`) and large numbers (`style(light =
true)`) are in the UI's font. A letter a face has not drawn (Thai, a symbol
in the bold) comes from GNU FreeFont in the same style, else its regular.
FreeSans carries FreeSerif's symbols (0.99.37) -- check marks, crosses,
arrows, stars, boxes, 284 of them --: a ✓ in a label no longer unpacks and
reads FreeSerif the first time. A tab moves to the next stop, every
`TabStops` spaces (4), as in an editor.
Suhar App, the kit's font from 0.81 to 0.94, is gone (0.95), its names too (0.99.20:
`ufSuhar` is `ufSans`, the `fSuhar` faces `fSans`...), and a look kept with it is FreeSans.

GNU FreeFont is built in, to be chosen in Appearance or by the app:
`setUiFont(ufSans)` gives **FreeSans** (in the manner of Helvetica and
Arial), `setUiFont(ufSerif)` **FreeSerif** (in the manner of Times),
`setUiFont(ufMono)` **FreeMono** (in the manner of Courier); monospaced
text (code blocks, editors, hex) is FreeMono whatever the UI's font, and
serif families in HTML, on the canvas and in documents are FreeSerif.
Italic and bold italic are the fonts' own italics, not slanted copies.
`setUiFontFile` takes a font of your own (its four styles in four files),
`setUiFontVariable` one variable font file for all of them (its weights,
its italic, its optical size following the text's size -- tested with a
font of weights and optical sizes, `SansVar-Test.ttf`: narrower letters at
64 pixels than at 12). Both take a file's bytes as a `string` or as
`fontFileBytes(path)` (0.99.21): the file mapped, not read, its bytes kept
once for the faces, the layout and the PDF writer.
A font with Arabic and GSUB's joining forms is shaped by its own tables,
with presentation forms or without them; its marks go where its GPOS puts
them, and where it has none the kit places them above or below their
letter by where most of the mark is (a damma's foot may cross the
baseline). Fully vowelled text -- a shadda and a vowel over a tall letter,
tanween under a deep one -- reaches past a font's line: a `label`, a
`paragraph`, `styledText` and a `heading` grow by what it reaches
(`inkReach`; a pixel past the line is left alone: of the interface's own
Arabic at 12 pixels a few lines grow, by two or three pixels -- a kasratan
under a letter, a vowel over a hamza), and `setTallLines(true)` makes every line, row and
field tall enough for it. A right-to-left paragraph in a left-to-right
interface sets its lines from the right (`lineStart`). `streamingText(t)`
is a paragraph that grows as it comes -- a model's answer, a log, a
transcript --: what came since the frames before fades in, piece by piece
(0.99.37). In the rich editor a
color or a link in the middle of a word keeps the font's kerning and forms
across its edges: the word is measured and drawn whole, cut to each piece.
**Arabic is everywhere:** FreeSans's own (RetroSans's) and FreeSerif's
in every style, joined, lam-alef as one letter, right to left among Latin
text, mirrored brackets; FreeMono draws its own in its regular and
FreeSans's in its other styles; a font of the user's or the system's
without Arabic gets FreeSans's in the same style. The same holds in text boxes,
the rich editor, `htmlView`, the canvas, PDF files and reports, and in
documents (`retroui/textengine`: FreeSans's and FreeSerif's OpenType
tables set the Arabic). Characters no
built-in font has (CJK, emoji) are drawn by the platform.

**Right to left** is the whole Unicode bidirectional algorithm (UAX #9):
numbers and brackets, the direction marks, and the explicit embeddings,
overrides and isolates (U+202A..202E, U+2066..2069) -- every case of
Unicode's conformance tests passes. The zero width non-joiner and joiner
steer the joining (Persian می‌خواهم) and never cut a word in two; text is
kept in its letters (joined shapes pasted in, or read from an old PDF,
come back as letters: `plainLetters`). In text boxes and the rich editor
the caret goes through a line as it reads -- Left goes on in an Arabic
line, a letter and its vowels are one step, Backspace takes a vowel off
and Delete a letter with its vowels -- and stands where the next letter
typed goes when Latin and Arabic meet; a selection of both is drawn where
its parts are. PDF files carry Arabic as it is written (`/ActualText`,
the letters themselves) and say their language (`lang`); an Arabic
sheet written to Excel opens right to left (`XlsxSheet.direction`). The
Arabic interface (`setUiLanguage("ar", @toolkitArabic)`, or
`setRightToLeft(true)` for the mirroring alone) mirrors the
frame, menus, lists, scroll bars and back and forward arrows -- a caption on
the right of its field, buttons in a row from the right --; `setRtlInterface`
changes only the direction mixed lines read in; text
boxes, documents and Markdown keep their own direction, and charts,
maps, the media controls (play, the time bar) and pictures their sides.

The fonts are subsets of GNU FreeFont 0412 made by `tools/genfreefont.py`
from the fonts GNU publishes: Latin (with Latin-1, Extended-A and -B,
IPA, Vietnamese), Greek, Cyrillic, Hebrew, Arabic (FreeSans's RetroSans's,
FreeSerif, FreeMono),
Thai (FreeSerif: its vowels and tone marks stacked over and under their
letter by the kit, in labels and in documents alike), punctuation,
currency, arrows, mathematical operators, box drawing, geometric shapes
and the symbols the kit's own text uses -- the bold and italic styles the
letters, their symbols coming from the regular -- with their OpenType
kerning, marks, ligatures and Arabic forms, without the TrueType hinting.
FreeFont's twelve files take 1.37 MB in every app, FreeSans's Arabic 0.49 MB
of it -- 0.43 MB less than with Suhar App (packed with LZMA by `tools/packlzma.py`, unpacked when a face is first
used; the faces every program unpacks as it starts, the UI's text, its bold
and the icons, with zlib, five times as fast to unpack).
An app that wants more for its documents' type carries Dastkhat
(`retroui/dastkhat`, 160 KB packed): Arabic, Persian and Latin in one
variable font, nine weights from Thin to Black, each a style of its family
-- Retro Atelier's new text is in it; and three Arabic families for books
and text (`retroui/arabicfonts`, 640 KB packed): Scheherazade New and
Lateef (SIL's naskh faces, for Arabic, Persian, Urdu, Pashto, Sindhi) and
Markazi Text, Regular and Bold each.

**Crisp at every scale.** Glyphs are drawn by the kit's own TrueType
engine (`retroui/ttf`; .otf fonts' PostScript outlines -- CFF, and CFF2
at its default instance -- made TrueType as they are read: `retroui/cff`),
at the screen's own resolution, on the CPU and the
same masks on the GPU: the coverage of each pixel computed exactly, in
gray, the baseline, x-height, cap height and ascender set on whole pixels
at small sizes (below 26 pixels to the em), the strokes as the font draws
them (FreeSans' stems, a little over a pixel at 12, keep their weight),
letters placed at quarter pixels without drift; FreeMono's thin strokes
(half a pixel at 12) are darkened to a whole pixel there; small text is
drawn with a light gamma (1.2). Lines take the font's own line gap.

**Colour fonts and emoji.** In documents (`retroui/textengine`: the
canvas, PDF, SVG), a colour font's glyphs are drawn in its colours: layers
of colour (COLR and CPAL, any of its palettes) and pictures (sbix, as
Apple's emoji are; CBDT, as Noto Color Emoji is), turned and scaled with
their text. A character no font of the text's has comes from an emoji
font in the font folders. In a PDF the pictures go in as pictures and the
other letters stay text. (The UI's own labels draw in one colour.)

**Every font Windows has.** Besides TrueType and OpenType (.ttf, .otf,
.ttc, .otc), the kit reads the older kinds and web fonts, each made a
TrueType font as it is read (`retroui/fontconv`): the bitmap fonts of
Windows (.fon, .fnt -- MS Sans Serif, Courier, Fixedsys, System,
Terminal: each size a face of its own, "Regular 13px", each pixel a
square, so they draw sharp at their size), PostScript Type 1 fonts (.pfb,
.pfa: Adobe Type Manager's), WOFF web fonts. A symbol font (Wingdings,
Symbol) is typed as Windows types it -- "a" gives its first picture --,
the Arabic fonts of Windows 3.1 and 95 (Traditional Arabic, Simplified
Arabic of then: no Unicode map) are read through their old encoding
(HarfBuzz's private-use map; the ones encoded as Windows-1256 shaped
with HarfBuzz's own lookups for them), and
an Arabic font without shaping tables is joined and its marks placed as
HarfBuzz does it. Arabic is shaped glyph for glyph as HarfBuzz 15 shapes
it (13 Arabic fonts checked, every glyph, advance and offset), and the
bidirectional algorithm passes every line of Unicode's own conformance
tests -- all of it the kit's own Nim, no HarfBuzz or FriBidi linked.
Hebrew and Thai are shaped as HarfBuzz's own shapers
shape them (Hebrew's points in their order and, in a font that does not
place them, its presentation forms; Thai and Lao's SARA AM taken apart). When two files have one family and style -- the old
Traditional Arabic and today's -- the one with a Unicode map is drawn. A
font folder lists the files it could not read and why
(`unreadFontFiles`: a WOFF2 web font is not read yet).

**Sharp text** (`setSubpixelText(true)`, or "Text edges: Sharp" in
`appearanceSettings`; `RETRO_TEXT=sharp`) draws the letters in the
screen's red, green and blue strips, three times as fine across, as
Windows' ClearType does, the stems then fitted to the pixels: off by
default on every platform, used on screens of one device pixel per pixel
(it follows Windows' strip order, RGB or BGR).

`loadUiFontFile(path)` gives a font of the user's (a .ttf, or the first
face of a .ttc; its bold, italic and bold italic beside it when they are,
"X-Bold.ttf", "X-Italic.ttf"...); an app built with
`-d:retroAppFont=path/X-Regular.ttf` carries its own and starts with it
(`useAppFont`). Choose before `app` for one app's default, or at any
time; `uiFont()` tells which is on; `appearanceSettings` puts the choice
in an app's Settings -- the system's ("System (its name)"),
FreeSans, FreeSerif, FreeMono, a font the system has (`installedFonts()`) or
a font file -- and `storeAppearance` / `restoreAppearance` keep it (a choice stored
before FreeFont, or a font kept when it was the default, is the default now;
Suhar App chosen is FreeSans; a font file stays one). `builtinUiFonts` lists
the built-in fonts for a menu of an app's own, `uiFontKey` / `uiFontOfKey`
name them in its settings ("system", "sans", "serif", "mono"; the words
of before -- "suhar", "w98", "kawkab"... -- still read). The fonts' names of before
are gone (0.99.20): for `ufSuhar`, `ufW98`, `ufRetro`, `ufSmooth`, `ufOpenSans` write
`ufSans`, for `ufKawkab`, `ufFixedsys` `ufMono`, for the faces `fSuhar`... `fSans`...

**Licences.** GNU FreeFont is under the GNU GPL v3 or later with the
font exception ("if you create a document which uses this font, and embed
this font or unaltered portions of this font into the document, this font
does not by itself cause the resulting document to be covered by the GNU
GPL"), `src/retroui/fonts/LICENSE-FreeFont.txt`; the subsets keep that
text, and the files GNU publishes (and their FontForge sources) are where
the licence says. The rest of the kit is MIT; the icon font is the Nerd
Fonts symbols (MIT and SIL OFL, `src/retroui/fonts/LICENSE-NerdFonts.txt`).
An app that hands out its binaries hands out the fonts in it: keep the
licence text with it (the About box's credit is `RetroFontCredit`).

**Pixel icons** (`retroui/pixelicons`) are used the same way, as text:

```nim
toolButton(pxCopy, "Copy", size = 1.3)          # a 3.1-style tool bar icon
iconLabel(pxFolder, "Documents")
image(x, y, glyphIcon(pxComputer, black, 32))   # the 32x32 art at 32
label retroOr(pxSave, nfSave) & " Save"         # pixel icon, or the Nerd one
```

There are 328 (`pixelIconNames` lists them): folders and places, drives,
file kinds, the tool bar's actions, the message box signs, the
hourglass, charts, maps, mail, calendar, clock, media keys, an image
editor's tools and panels, a drawing program's (every tool its own),
and more. Each has 16x16 and 32x32 art and is drawn at a whole number
of screen pixels per art pixel; disabled ones look embossed. Set
`retroIcons = false` to have `retroOr` (and the toolkit's own parts) use
the Nerd icons. The art is original, drawn in the manner of 3.1, made by
`tools/genicons.py` (and each icon's line twin, for the dark schemes, chosen
in `tools/genlineicons.py`).

## Translating an app

Every text the kit shows -- a label, a button, a menu, a tab, a title, a
tooltip, a status line passed through `tr` -- is looked up in the tables
the app gives `setUiLanguage`; a text with no translation stays as it is.
Arabic, Persian, Hebrew and Urdu lay the window out right to left.

```nim
import retroui, retroui/lang_ar                  # the toolkit's own words in Arabic

const myArabic = [
  ("&File", "ملف"),                              # ("File": the & of a mnemonic is left out of the key)
  ("Save changes?", "حفظ التغييرات؟"),
  ("Could not open ", "تعذّر فتح "),              # (a part glued to a value keeps its spaces)
]
setUiLanguage("ar", @toolkitArabic, @myArabic)  # "" or "en": English again
```

- **The keys** are the code's texts exactly as written, the `&` of a
  mnemonic taken out ("&File" is "File", "Black && &White" is "Black &
  White"); "...", ":" and capitals stay. Shortcuts are not part of a key.
- **A text with a number**: `trn(n, "{n} file", "{n} files")`, its
  forms in each language's order (Arabic's six: zero, one, two, few,
  many, other -- `pluralForm`).
- **A text glued from fixed parts and values** (`status = "Could not
  open " & name`, `$n & " pages left"`, `"Page " & $i & " of " & $n`):
  its fixed parts are keys of their own, with their spaces as the code
  glues them ("Could not open ", " pages left", " of "); `tr` -- and so
  every control -- translates them when the text starts or ends with one,
  and keeps the values as they are.
- **For a translator without Nim**: `retrokit strings app.nim --lang:ar`
  writes every text the app shows into `app-ar.txt`, a line each,
  `English = translation` (empty: not done yet). Run it again after
  changing the app: what is translated stays, new texts are added. The app
  reads it with `setUiLanguage("ar", @toolkitArabic, loadUiStrings(getAppDir() / "app-ar.txt"))`.
- **Finding what is not translated**: `RETRO_LANG=pseudo ./app` shows
  every text that goes through the tables stretched and between brackets
  (`[Šåvé ··]`): what is still plain English on screen is not looked up
  -- a text drawn without `tr` -- and what is stretched has no entry yet.
- **The toolkit's own words** (OK, Cancel, the file dialogs, the color
  picker, the about box...) are in `src/retroui/lang_ar.nim`
  (`toolkitArabic`); for another language, give a table of them too.
- **Retro Atelier's** Arabic is `examples/photo/lang_ar.nim` (the words
  of its menus, panels, dialogs and tool hints); Preferences > Interface >
  Language switches it at once. To add a language, copy that file to
  `lang_xx.nim`, translate its right-hand sides, and add it beside
  Arabic in `applyLanguage` (`examples/photo/prefs.nim`).

## Screen readers and input methods

Every control tells screen readers what it is, its name, its value and
its state as it is drawn: Orca on Linux and BSD (AT-SPI, over D-Bus,
which the kit speaks itself), NVDA, JAWS and Narrator on Windows (UI
Automation), VoiceOver on macOS and iOS, TalkBack on Android. A label
names the control after it, so a form needs nothing more:

```nim
row([70, -1]):
  label "&Name:"        # read as the text box's name
  edit name
if button("&Save"): save()
```

The screen reader moves the focus, presses buttons and menu items, checks
boxes, picks list and grid items, tree nodes and calendar days, puts text
in a box and moves sliders and spin boxes: each comes into the next frame
as the click or the typing would. The grid is read as a table (its
headers, the rows in view, their cells), the tree with each item's depth
and whether it is open, a chart by its title, kind and series and the
point the keys are on. The tree is made only while a screen reader
listens; `RETRO_ACCESS=1` makes it without one, to try it.

What an app draws itself is not read until it says what it is:

```nim
let r = canvas(dp(300), dp(200))
drawSales(r)
accessNode(arImage, "Sales by month", id = 0, r = r)   # a picture, read by its name
accessName("Delete")                                   # an icon-only button's name
if toolButton(nfTrash): deleteIt()
```

`accessBegin` / `accessEnd` group nodes (a list of your own, its items
`accessNode(arListItem, ...)` with `accessItem`), `accessRange` gives a
value a range, `accessible()` says whether a screen reader listens. A
custom control takes a screen reader's press through `interact`, as a
click. An open drop-down's items are read and pressed; a control the
screen reader asks to see is scrolled to in every view that scrolls
(`wantSeen()` for a view of your own).

**The keyboard alone.** Tab stops at every control, in the order they
are drawn (`tabStops()`; a range slider's two ends are two stops), and
Shift+Tab goes back; `tabIndex 1`, `tabIndex 2`... before controls put
them first, in that order, as HTML's tabindex does (Retro Designer writes
them when its Tab order's numbers are dragged). A run of tool buttons --
a tool bar's, a palette's tools -- is one stop, as in Windows: the arrows
go along it, Home and End to its ends, Space or Enter presses the one
lit; a window starts at its first box or list, not at its tool bar.

F6 and Shift+F6 go from one part of the window to the next: its tool
bars, the panes of a split, the docked panels, the MDI windows and
palettes, the menu bar (its first menu opened) -- each part's control
that had the focus last; `area "key": ...` makes a part of your own
layout one. In an app whose keys are its canvas's when nothing is focused
(`autoFocus = false`), the canvas is one of them. An app that gives Tab a
meaning of its own -- an
image editor hides its panels with it -- does so only when
`not focusInControls()`, and sets `autoFocus = false` when its keys
belong to its canvas until a control is clicked (Retro Atelier and Retro
Board do both). `tests/drive/run.sh` walks every page of the kit's apps
with Tab alone: each control reached, each one named, no letter
underlined twice where one Alt reaches both. In a menu, a letter two
items share lights the next of them (Enter then chooses it), as Windows'
menus do; a submenu opens by its letter.

**Input methods.** What the system's input method is composing (pinyin,
kana, hangul, a phone keyboard's word) is drawn underlined in the text box
at the caret, and typed when it is settled: XIM on X11, IMM on Windows,
marked text on macOS, GTK 4's preedit, the kit's own input connection on
Android, UITextInput on iOS, SDL 2's and SDL 3's text editing (their
candidates under the caret). `ui.composing` holds it for a text box of
your own. On a phone a box that takes the focus while the on-screen
keyboard comes up is scrolled above it, and the keyboard goes when the
focus leaves the box (`keyboardWanted()`).

**Scaling.** The window takes the scale of the screen it is on -- on X11
the monitor's DPI (RandR), on Windows and macOS the system's -- and again
when it moves to another monitor; at 125 %, 150 % or 175 % controls and
text are the size asked for, and lines stay on whole pixels.

## The inspector and the driver

**The inspector.** F12 over any app built without `-d:release` (in any
build with `RETRO_INSPECT=1`, which shows it from the start) puts a panel
at the side of the window:

- the frame: how long it took to build, how many ran in the last second;
- where the last frames' time went (the frame profiler, on while the
  panel is shown): the app's code, finishing, putting it on the screen,
  the CPU's and the GPU's drawing -- each one's average and longest --
  and the counters (glyphs drawn, draw calls, bytes sent);
- why it ran -- the input it took, or the line of your program that asked
  for it (`ui.redraw = true`, `wakeIn`) -- and what the next one waits
  for: an app at rest waits for input;
- the control under the mouse, outlined, with its kind, name, value, id,
  place and states, and the one with the focus;
- the frame's controls as a tree, as a screen reader reads them;
- the frame tree's containers under the mouse -- panel, row, group, bar,
  sheet, dialog -- each with the time its code took, and the slowest of
  the frame (0.99.3);
- (0.99.34) the line of your code that made the control under the mouse
  ("Made at app.nim:42"), and Ctrl+F12 opens it in your editor
  (`openInEditor`): `RETRO_EDITOR` -- a command with `{file}` and
  `{line}` in it, `code -g {file}:{line}` --, else `VISUAL` or `EDITOR` in
  the form that editor takes, else VS Code when it is there.

On a device, without the panel: `showFrameTimes()` or `RETRO_FPS=1` (an
Android app: `adb shell am start --es RETRO_FPS 1 ...`, in any APK) puts a
small box at the window's top right -- frames in the last second, the app's
code and putting the frame on the screen (the last, the slowest of 60), GPU
or CPU, and the containers that took longest (`slowestNodes`).

Shift+F12 moves it to the other side. It takes no click: what is under it
gets them.

**A frame as text** (0.99.34): `frameText()` writes the last frame as a person
reads it -- a line a control, indented under what holds it, its kind, name,
value and states (`places = true`: where it is) --, and
`matchesFrameText("tests/frames/form.txt")` checks a frame against the text
kept there: written the first time (or with `RETRO_TEXT_WRITE=1`), the new
one beside it and the lines that differ when it changed. A test that says
what changed in words, not in pixels (`accessKeep = true` first).

```text
Window "Text"
  Label "Name:"
  Text field "Name:" = World [focused]
  Label "Password:"
  Password field "Password:" [protected]
  Check box "Agree" [checked]
  Button "Send" [default]
``` Its first find was in the kit itself: on X11 every frame shown
woke the program for a second frame (the server's answer to the copy of
the picture), so each caret blink and each timer cost two frames. Now one.

**Knobs** (0.99.37, `retroui/knobs`): `knob("corner", 14.0, 0, 40)` is
14 in the app's code and a slider in a panel F11 shows over the window
(`knobInt` for a whole number): a size, a speed, a colour's part tried
while the app runs, kept in the app's knobs.txt between runs, the panel's
Copy putting the values as code on the clipboard. A value changed in the
code wins over the one kept. A release build has no panel and no file:
each knob is its value (`setKnobs()` or `RETRO_KNOBS=1` to try them on a
phone).

**The driver.** An app started with `RETRO_DRIVE=PORT` takes commands on
127.0.0.1:PORT -- a JSON object a line, an answer a line -- and does them
as a person would: it finds a control by its name (as the inspector shows
it), clicks it, types, presses keys, waits for a window to come. From a
shell:

```sh
RETRO_DRIVE=7000 ./notepad &
retrokit drive 7000 click File --role menu
retrokit drive 7000 key Escape
retrokit drive 7000 type "Shopping list"
retrokit drive 7000 key ctrl+s
retrokit drive 7000 wait "Save As" --timeout 3000
retrokit drive 7000 tree
```

From Nim (`retroui/driveclient`, which needs no window) or any language
that opens a socket:

```nim
import std/json, retroui/driveclient
let app = driveConnect(7000)
discard app.ask(request(["click", "Greet"]))
echo app.ask(%*{"cmd": "find", "name": "Name:"})["node"]["value"]
```

The commands: `tree`, `find`, `info`, `click` (by name or at x, y; right,
double), `move`, `scroll`, `drag` (pressed on a control or at x, y, moved a
frame at a time to X2, Y2, let go: a stroke on a canvas, a slider's knob),
`press`, `focus` and `set` (as a screen reader does them), `key`, `type`,
`wait` (frames, milliseconds, or until a control is there or gone), `quit`
(the close box). A name with no `--role` finds the control, not the label
that names it (`set "Name:" Ada` is the box); with a modal dialog open, its
controls are found first (its "Next >", not the one behind it); a control
scrolled out of its pane's view is scrolled to before it is clicked, as a
screen reader asks; a shortcut's Ctrl, Shift or Alt is let go after it, as
a hand does; `"node": ID` finds a node by the id `tree` gave it. `info` answers with
the window, the control with the focus and the ids of what it is in.
An action is answered once the app has taken it and drawn the frames
after it, with the control as it is then: the next command sees what it
did. Only the machine itself can connect, only an app started with
`RETRO_DRIVE` listens (`RETRO_DRIVE=0`: any free port, said on stderr),
and while it waits it draws nothing. On
Android: `adb shell am start -n PACKAGE/ACTIVITY --es RETRO_DRIVE 7000`,
then `adb forward tcp:7000 tcp:7000` (an APK built with
`--permission:INTERNET --debuggable`: any app may start another's activity,
so an APK made without `--debuggable` takes only the settings of its look
from its start -- 0.95). Not in web pages.

`sh tests/drive/run.sh` drives the examples so: every tab clicked, every
menu opened and closed (its "..." dialogs too, closed by Esc), every page
walked with Tab alone -- each control reached once, named, Shift+Tab
back, a drop-down opened by Enter and closed by Esc --, every letter
underlined (`&`) one of its kind where one Alt reaches it (the window, a
dialog; in a menu a letter two items share lights the next of them, as
in Windows), the app asked after each step that it is still there,
then closed by its close box (`--strict`, `TOUR_STRICT=1`: what it finds
fails it); the systems workflow runs it on Linux (strict), Windows and
macOS. `--touch` tours them as on a touch screen (`RETRO_TOUCH=1`,
fingers): a control too small for a finger (`--min-dp`, 28 by default;
the kit's own finger sizes are 31 to 35, Apple asks 44 and Google 48),
what shows only with the mouse over a control, a right click's menu a
long press does not open; `--keyboard` also taps a text box on a phone
and checks the on-screen keyboard comes, the box is above it, and it
goes with the focus (the emulator job). The driver's `click ... --hold
700 --finger` is a long press, `focused NAME` says the focus is there,
`info` has `dp`, `touch`, `keyboard` and `below` (what the system
covers), and each node its underlined `letter`. A test in the same program as its app runs the
frames while it waits for the answer (`ask(..., idle = proc () = run())`,
`tests/test_drive.nim`), and a headless test finds controls by name with
`findNode(accessLast, "OK", {arButton})` and `nodeRect` once `accessKeep`
is on (`tests/test_sevenguis.nim`).

`sh tests/drive/tasks.sh` does what a person comes to an app to do,
through its window, and checks it was done (`tests/drive/tasks.nim`): a
task is a few steps in `tests/drive/tasks/APP.txt` -- the driver's words,
`expect` a control there (and its `--value`), `gone`, `file` on the disk,
`sent` (a message the stand-in mail server took), `restart` (the app closed
by its close box and started again in the same home: what it kept) -- in a
home of its own with the files the script puts there. Retro Files makes a
folder, copies, renames, deletes and takes back a file, finds one; Retro
DNS finds, adds, keeps and tests servers; Retro Music finds songs, plays
them faster, opens Your Replay; Retro Mail adds an account against the
stand-in IMAP and SMTP server, reads a message, writes and sends one;
Retro Atelier makes a picture, paints a stroke, blurs it, undoes it and
saves it as PNG and as its own kind. A step that fails, or that keeps the
person waiting more than two seconds, is a finding; the Linux job runs it.

## Business apps

### The data grid

`grid` shows rows that come from a proc, so 100,000 rows cost only what
the visible ones cost. Click a header to sort, drag its edge to resize;
arrows, Home, End, PageUp/PageDown; F2, a double click or typing edits an
`editable` cell, Enter commits, Esc cancels. Pass `marked` for multi-select
(Ctrl/Shift click, Ctrl+A, a rectangle, check boxes on phones).

Columns can hold more than text — the controls of a business screen:

| Column | Cells show | Interaction |
|---|---|---|
| `column`, `numberColumn` | text, numbers (right aligned) | edited in place when `editable` |
| `checkColumn` | a check box ("1", "yes", "x"…) | a click or Space flips it: `ev.toggled` |
| `colorColumn` | a block of colour ("#RRGGBB", "green", "orange"…) | status lights |
| `progressColumn` | a bar ("0.62" or "62%") | |
| `choiceColumn` | text picked from a list | F4 or a click drops the list: `ev.edited` |
| `buttonColumn`, `linkColumn` | a push button, a link | `ev.clicked` |
| `iconColumn` | a pixel icon or icon-font glyph | |
| `customColumn` | anything you draw in `paint(row, rect, selected)` | |

`style(row, col)` gives any cell its own text and background colours and
bold text; `rowHeaders` adds the record indicator column (an arrow at the
current row, a star while it is edited); `footer(col)` adds a totals row.

```nim
var cols = @[column("Order", 160), numberColumn("Amount", 90),
             colorColumn("Status"), checkColumn("Paid"),
             choiceColumn("Store", ["Kitchen", "Engineering"], 110), buttonColumn("", 60)]
let ev = grid(cols, orders.len, proc (r, c: int): string = orders[r][c], sel,
              height = -1, rowHeaders = true,
              style = proc (r, c: int): CellStyle =
                if c == 1 and isLate(r): cellStyle(fg = color(200, 0, 0), bold = true)
                else: CellStyle(),
              footer = proc (c: int): string = (if c == 1: total() else: ""))
if ev.edited: orders[ev.row][ev.col] = ev.text   # typed, picked or a check box flipped
if ev.clicked: openOrder(ev.row)                 # its button
```

### Forms and records

```nim
form 0:
  field "&Customer:": comboEdit draft.customer, customers   # suggests as you type
  field "&Phone:":    maskedEdit(draft.phone, "+### #### ####")
  field "&Date:":     datePicker draft.date                 # Alt+Down or F4 drops it
  field "&Amount:":   numberEdit draft.amount, lo = 0
  field "&Period:":   dateRange(fromDay, toDay)             # with This month, Last year...
  field "Status:":    checkbox "&Paid", draft.paid
case recordNav(pos, customers.len, dirty)                     # |< < 3 of 20 > >|  New Delete Save
of raNew: addCustomer()
of raSave: saveCustomer()
else: discard
```

- `maskedEdit` types into a mask (`#` digit, `A` letter, `U` upper case,
  `X` letter or digit, `*` anything; Arabic-Indic digits count as digits);
  `maskFormat`, `maskFull`, `maskRaw` read the value.
- `dualList(available, chosen)` moves items between two lists (buttons,
  double click, Enter, up/down order).
- `propertyGrid(props, sel)` edits properties by category: text, numbers,
  yes/no, choices, colours and dates, with a help line.
- `treeGrid(cols, rows, sel)` is a tree with columns (a chart of accounts).
- `wizard(open, title, step, steps, width): body` is a dialog of steps
  with Back / Next / Finish; `stepDone(false)` keeps Next disabled.

`Date` is a plain `(year, month, day)` with `today()`, `addDays`,
`addMonths`, `weekday`, `parseDate`, `$` in `dateStyle`, `presetRange`.
`formatNumber` / `parseNumber` read and write "1,234.50".

`examples/ledger.nim` puts it together: a tree, a splitter, a sortable,
editable grid, an invoice form, CSV import and export, reports, settings.

## Charts

`chart` draws 21 kinds of business chart from the same few lines:

| Kind | | Kind | |
|---|---|---|---|
| `chBar`, `chBarH` | bars, up or sideways | `chScatter`, `chBubble` | points, sized points |
| `chStacked`, `chStacked100` | stacked, as shares | `chWaterfall` | changes adding up to a total |
| `chLine`, `chArea`, `chStackedArea` | lines and areas (`smooth`) | `chFunnel` | the stages of a pipeline |
| `chCombo` | bars with a line on a second axis | `chGauge` (`gauge`) | one value on a dial, a target, bands |
| `chPie`, `chDonut` | shares (the total in the hole) | `chCandle` | open, high, low, close |
| `chHistogram` | how values spread | `chHeatmap` | a table as colours |
| `chRadar` | series around the labels | `chTreemap` | shares as rectangles |
| `chBullet` | values against targets | | |

```nim
let months = ["Jan", "Feb", "Mar", "Apr"]
chart("Sales", chBar, months, [series("2025", [12.0, 15, 9, 20]),
                               series("2026", [14.0, 18, 11, 24])])
chart("Revenue and margin", chCombo, months,
      [series("Revenue", rev), lineSeries("Margin %", margin)],
      opts = ChartOpts(format: NumFormat(prefix: "$", short: true),
                       format2: NumFormat(percent: true)))
gauge("Target", 0.82, lo = 0, hi = 1, target = 0.9, format = NumFormat(percent: true))

# Straight from a CSV file (comma, semicolon or tab; quotes; a BOM):
let t = readCsv("sales.csv")
let ev = chart("By region", chDonut, t, "Region", ["Amount"], height = -1)
if ev.clicked: showRegion(ev.index)        # a bar, point or slice (or Enter)
exportPng(ui.lastRect, "chart.png")        # the chart as a picture
discard writeCsv("sales-copy.csv", t)      # and a table back to CSV (quoted where needed)
```

Every chart has round axis numbers, a legend (click an entry to hide that
series), a tooltip (the mouse, a tap, or the arrow keys once it has the
focus) and numbers written as money, shares, or 1.2K / 3.4M (`NumFormat`).
`ChartOpts` sets the titles, axis names, legend place, data labels, axis
range, bands and palette. Empty, missing (NaN), negative and huge values
are drawn as well as they can be, never a crash.

**A chart app in a minute.** `examples/charts.nim` is a ready Chart
Viewer: open a CSV, pick the kind, the label column and the value columns,
and save the PNG. `retrokit new sales --kind:charts` starts your own.

## Reports, PDF and printing

Invoices, quotes, statements and lists are laid out on pages and come out
as PDF files, PNG pictures, an on-screen preview, or paper — all in Nim,
with nothing to install, and linked only into apps that use them (PDF
alone adds about 45 KB). The fonts are embedded, the text in the PDF can
be selected and searched, and Arabic is joined, runs right to left and
is copied out of the file as it reads.

![examples/invoice.nim: an invoice from an HTML template, its pages beside the form](docs/invoice.png)

**From an HTML template and data** — the way most business apps do it.
Templates are Mustache style: `{{name}}` (escaped), `{{{raw}}}`,
`{{#items}}…{{/items}}` repeats, `{{^items}}` for "none", `{{a.b}}`,
`{{price|n2}}` formats a number:

```nim
import retroui, std/json

const tpl = """
<header><span>Acme Trading</span><span>Invoice {{number}}</span></header>
<footer><span>{{date}}</span><span>Page {page} of {pages}</span></footer>
<h1>Invoice {{number}}</h1>
<p>Bill to: <b>{{customer}}</b></p>
<table>
<thead><tr><th width="60%">Item</th><th align="right">Price</th></tr></thead>
{{#items}}<tr><td>{{name}}</td><td>{{price|n2}}</td></tr>{{/items}}
<tfoot><tr><td>Total</td><td>{{total|n2}}</td></tr></tfoot>
</table>"""

let doc = reportFromHtml(renderTemplate(tpl, %*{"number": 42, "date": $today(),
  "customer": "Sohar Steel", "items": [{"name": "Paper", "price": 45}], "total": 45}))
doc.savePdf("invoice.pdf")          # or: reportView(doc) / printReport(doc) / savePng(doc, 0, "p1.png")
```

The HTML it reads: `h1`–`h4`, `p`, `div`, `br`, `hr`, `pre`, lists, `b`,
`i`, `u`, `code`, `small`, links, `span` / `font` with colour, weight,
style and size, tables (`thead`, `tfoot` for totals, `th`, `td`,
`colspan`, `width`, `align`, `bgcolor`; `border="1"` for a grid,
`class="plain"` for layout), local pictures, `text-align`, `dir="rtl"`,
`page-break-before`, and `<header>` / `<footer>` for every page with
`{page}`, `{pages}`, `{title}`, `{date}`.

**From Nim code**, when the document is built by the program:

```nim
var doc = newReport("Invoice 42", author = "Acme Trading LLC")
doc.header("Acme Trading LLC", "", "Invoice 42")
doc.footer("", "Page {page} of {pages}", "")
doc.heading("Invoice 42")
doc.paragraph([span("Bill to: "), span("Sohar Steel", bold = true)])
var t = newTable(["Item", "Qty", "Price"], widths = [-3.0, -1, -1],
                 aligns = [alLeft, alRight, alRight])
t.addRow(["Paper A4", "10", "45.00"])
t.addTotals(["Total", "", "45.00"])
doc.table(t)
doc.savePdf("invoice.pdf")
```

Pages flow by themselves: a table's header row comes again on each page,
rows are never cut, headings stay with what follows, and `keepTogether`
keeps a group on one page. `reportView(doc)` shows the pages on a gray
desk with page buttons and zoom (wheel, keys, fingers, the standard
scroll bars). `retroui/pdf` draws PDF pages directly (`newPdf`, `addPage`,
`text`, `line`, `rect`, `image`, `link`) for forms and labels.

**Printing:** `printReport(doc)` (or `printPdf(path)`) returns
`(ok, message)`:

| Platform | How it prints |
|---|---|
| Linux, BSD, macOS | CUPS (`lp`): the default printer or the one named |
| Windows | the app that prints PDF files (a PDF reader must be installed) |
| Android | the system's print dialog (printers, Save as PDF) |
| iOS | not yet: save the PDF and share it |

`examples/invoice.nim` is a complete invoice app: edit the customer and
lines at the left, the pages follow at the right; save the PDF or print.

## Planning views

What a project, sales or service app shows its work with:

```nim
kpiRow:                                              # numbers of a dashboard
  kpiTile("Revenue", "$1.24M", delta = 0.12, trend = weekly)
  kpiTile("Open tickets", "37", delta = -0.08, lowerIsBetter = true)
  statCard(nfUsers, "Customers", "1,208", "+52 this month")
let k = kanbanBoard(lanes, cardSel)      # drag cards between lanes (a finger: hold, then move)
let g = ganttView(tasks, taskSel, scale) # bars move and stretch; parts fold; links between tasks
let a = agendaView(meetings, day, mode)  # month, week or day; drag to move or resize
let o = orgChart(staff, person)          # who reports to whom; branches fold
```

- `kanbanBoard`: lanes (`KanbanLane`: title, cards, a work limit) of cards
  (`KanbanCard`: title, detail, colour tag, due date, who has it). Drag,
  or Ctrl + the arrows, to move one; Enter opens it.
- `ganttView`: `GanttTask` (name, start, finish, progress, colour, level,
  dependencies, milestone) on a day, week or month scale with weekends and
  today marked; drag a bar to move it, its ends to change its dates.
- `agendaView`: `Appointment` (title, day, start and end minutes, all day,
  colour) by month, week or day.
- `kpiTile`, `statCard`, `kpiRow`: a value with its change (green or red),
  a target and a sparkline; `kpiRow` wraps them to the width.
- `orgChart`: `OrgNode` (name, title, parent, colour) as boxes and lines.

All of them take mouse, keyboard and fingers, draw only what is in view
(thousands of tasks or cards stay fast) and scroll with the standard
scroll bars.

A phone's or a tablet's dashboard (0.99.32, `retroui/dashboard`), in every look, light and dark,
each read by a screen reader and making nothing at rest:

```nim
risen(0):                                    # comes in as its page opens, after those before it
  surfaceCard("Memory"):                     # as tall as what is in it
    cardTrailing: pill("Busy", warnColor())
    if ringProgress(used, 0, 100, inner = swap, caption = "in use").clicked: showGb = not showGb
row([-1, -1, -1]):
  statTile("Available", tAvail, availFrac, goodColor())     # a number and its meter
legendDot(accentColor(), "Memory", tSubtitle)
trendChart(lastMinute, 0, 100, version = sampleNo)          # glides left as each value comes
meterBar(0.72); busyBar(working)
noticeCard(nfShield, "Root", "Real swap needs root.", bkWarning)
drawTabular(x, y, countUp(usedPct, suffix = "%"), ink)      # a number counting up to its value
```

Left alone two seconds (`restingMs()`), these stop gliding: a sample each second changes the
page in one frame, not thirty. A glide of your own does the same with `liveMs(ms)`.

A browser's parts beside them (`retroui/shellparts`): `sidebar(open, width): body` (folds away,
dragged to its width, `sidebarSwipe` between its pages), `sortableList(rows, sel)` (sections and
folders, dragged into order), `commandPalette(open, query, items)` (everything found together,
ranked), `peekWindow(open, expanded, title): body`. `examples/dhakira.nim` is a dashboard of them.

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

## Files

```nim
for f in listFolder(dir): echo f.name, " ", sizeText(f.size), " ", kindName(f)
if specialFile("/dev/ttyS0"): echo "a device or a pipe: not a file to read (also f.special)"
let job = newJob(jkCopy, @["a.txt", "photos"], "/backup")   # also jkMove, jkDelete,
while job.state == jsRunning: job.run(12)                   # jkZip, jkUnzip, jkMeasure
# job.progressOf, job.conflict + resolve(cfReplace / cfSkip / cfKeepBoth), cancel()

zipFolder("photos", "photos.zip"); extractZip("photos.zip", "out")
let pic = loadPicture("IMG_0001.jpg", 1600, 1600)   # PNG, JPEG (baseline, progressive,
drawBitmap(rect(10, 10, 160, 120), pic)              # EXIF turned), BMP; more on phones
let poster = decodeJpeg(data, scale = 2, format = bfRgb565)   # two bytes a pixel (0.99)
drawBitmapCover(card, poster)                        # filling the card, its shape kept
```

A picture only drawn -- a poster, a backdrop -- can be kept in half the memory as `bfRgb565`
(`toFormat(b, bfRgb565)`, `decodeJpeg(format = bfRgb565)`), and a mask or a shade in a quarter as
`bfAlpha8` (drawn in its `ink`); `bitmapBytes(b)` says what one takes. They are for drawing
(`drawBitmap`, `drawBitmapCover`, on the CPU and the GPU alike); `toFormat(b, bfArgb32)` gives
the kit's other tools one they read.

An app's own pictures -- icons, backgrounds, a game's sprites -- can be kept as ETC2 (0.99.22,
`retroui/etc2`): `etc2Of(b)` makes one `bfEtc2` (half a byte a pixel, opaque) or `bfEtc2Alpha` (a
byte a pixel, with EAC alpha), an eighth or a quarter of its pixels' memory, about 35 to 40 dB
from the picture. The GPU keeps the blocks as they are where it reads ETC2 (OpenGL ES 3, OpenGL
4.3, Vulkan with `textureCompressionETC2`: phones, most PCs' drivers -- `gpuReadsEtc2()`); else
they are decoded once, as the GPU would (the decoder gives Mesa's pixels bit for bit), and on the
CPU a block is read where it is drawn. `tools/etc2pack.nim` writes a picture as a KTX file
(`--alpha`, `--opaque`), and `loadPicture` reads one as it is; `ktxBytes`, `readKtx`, `isKtx` in
code. `RETRO_ETC2=0` has the GPU sent decoded pixels.

File jobs work in slices so the window stays alive, never follow links
out of a folder they delete, refuse to copy a folder into itself, and
leave no half-written file when cancelled. `jkUnzip` extracts tar
archives too (.tar, .tar.gz, .tgz: `retroui/tar` reads them, links left
out); `retroui/apkinfo`'s `readApk` reads an Android package's name,
version, permissions and icon without installing it.

Slow work goes to worker threads, and big files are read a window at a
time:

```nim
let t = folderAsync(dir)                  # or pictureAsync(path, 1600, 1600)
for r in finished():                      # every frame: what is done
  if r.ticket == t: items = r.items       # (pictures: r.toBitmap)
discard pictureAsync(path, 800, 800, onDone = proc (r: var TaskResult) =
  photo = r.toBitmap)                     # or a callback, on the UI thread

# what is drawn every frame never asks a disk itself: a network drive that is not
# connected, a cloud folder, would hold the window for as long as it took to answer
let space = later(akDiskSpace, dir, freshMs = 3000)       # known at once, asked on a thread
if space.known and space.value.len == 2: label space.value[0] & " bytes free"
if askNow(akExists, typed, waitMs = 1500).value == @["d"]: go(typed)   # the user asked: a short wait

var log = openTextFile("huge.log")        # opens at once, any size
textFileView(log, sel)                    # lines counted a few ms a frame
hexFileView(openHexFile("app.bin"), sel)  # any file as hex, read as shown
```

### Files on screen

`retroui/filewidgets` has what a file manager, an Open dialog or a photo
app is made of:

```nim
var folder = newFolderModel(getHomeDir())        # listed on a worker thread
app "Files", 900, 600:
  sidePane(true, previewW, previewH):            # beside, or under on phones
    let ev = fileList(folder, fvIcons)           # or fvDetails; thumbnails
    if ev.activated and ev.item.isDir: folder.open(ev.item.path)
  do:
    let p = filePreview(folder)                  # picture or text, sizes...
    if p.open: openFile(p.item.path)
```

- `FolderModel`: `open`, `goBack`, `goForward`, `goUp` (the folder you
  were in stays selected), `reload`, `setFilter`, `search` (through the
  subfolders, a few milliseconds a frame), `patterns` (`["*.png"]`),
  natural sorting, a selection (`marked`, `selectedItems`, `selectAll`),
  `makeFolder`, `makeFile`, `rename`, and it lists the folder again when
  another program changes it. The old listing stays until the new one is
  there, so a slow folder never blanks the window.
- `fileList`: details (sortable, resizable columns, rename in place) or
  icons with picture thumbnails; empty, searching and "reading..." states.
- `filePreview`: the details pane -- the picture (decoded in the
  background) or the start of a text, size, what a folder holds
  (measured as you look), dates, picture size, Open / Share / Properties.
- `folderTree`: places (home, documents, storage, drives) and favorites.
- `cachedPicture`, `drawPicture`, `pictureBox`: pictures decoded on
  worker threads and kept up to a memory budget (`PictureCache`).
- `runJobDialog(job, "Copying")`: runs a file job with its progress box
  and asks "Replace / Keep both / Skip"; `propertiesDialog`; `filePicker`.
- `fileGlyph`, `fileIcon`: an icon and a color for each kind of file.
- `quickLook(folder, open)`, `quickLookKey()`: Space shows the file large
  over the window, Left and Right go through the folder with it open.
- Colour tags (`retroui/files`): `fileTags`, `setFileTags`, `taggedFiles`
  -- kept with the file in Linux's `user.xdg.tags` and the Finder's own,
  else in the kit's list --; the list draws them as dots, `tagPicker`
  picks them, `tagItems` tags the selection.
- Checksums (`retroui/digest`): CRC-32, MD5, SHA-1, SHA-256, SHA-512 in
  one reading of a file on a thread (`newFileHashJob`), `sameHash` for one
  pasted; `propertiesDialog` has them. `FileJob.verify` reads each copy
  back (from the disk on Linux and Android).
- Copies (`retroui/files`): `FileJob.parallel` copies many small files at
  once on worker threads; with `FileJob.journal` a copy or a move cut
  short -- the app closed, the device off -- is in `interruptedJobs()` the
  next time, `resumeJob` goes on with it (what was copied whole is left)
  and `forgetJob` lets it go; a copy keeps the files' colour tags
  (`copyFileTags`).
- The Details view in groups that fold (`setGroups(m, grKind)`: by kind,
  date, size or tag; a click on a header folds it, `foldAllGroups`), and a
  column of the app's own (`m.extraTitle`, `m.extra`: Retro Files' Git
  status). `quickLook(m, open, viewer = ...)`: the app's own viewer for
  the kinds it plays. A rename by a pattern: `changeAll` (`retroui/textsearch`,
  `$1` a group) and `batchNames(change = ...)`.
- `retroui/textfold`: `foldedText`, `foldedHas` -- the filter and the
  search find names as people type them ("sarki" finds "Şarkı", Arabic
  with or without its marks). `typedPath`: `~`, `$NAME`, `%NAME%`.
- `fileList` views: `fvDetails`, `fvTiles` (icon, name, kind, size) and
  `fvIcons` at any `iconSize`; Ctrl + the wheel reports `ev.zoom` so the
  app can step through sizes. Hovering a row highlights it, and after a
  short rest `filePreview(m, followHover = true)` shows that item.
  Dragging from the empty part draws a selection rectangle.
- Drag and drop: rows and tiles drag as `"files"`; folders in the list,
  in `folderTree`, on `tabStrip` tabs and on the folders of `pathBar` take
  them, and each reports a `FileDrop` (`paths`, `into`, `copy` when Ctrl
  is held). `jobFor(drop)` makes the move, copy or trash job and
  `runJobDialog(job, jobTitle(job.kind))` runs it. On touch screens a
  finger held on a file until its menu opens, then moved, drags it.
- `pathBar(path)`: the folders as buttons, as in Windows Explorer: a
  click on one goes there, the arrow after each drops a menu of the
  folders in it, "<<" lists the folders that do not fit; a click on the
  empty part, or `editNow` (F4, Alt+D, Ctrl+L), turns it into a box with
  the subfolders suggested.
- `placesView`: "This device" -- places and favorites as tiles with how
  full their disks are.
- The trash: `moveToTrash`, `trashItems`, `restore`, `deleteForever`,
  `emptyTrash` (the freedesktop.org trash on Linux and Android, the
  Recycle Bin on Windows, ~/.Trash on macOS) and `trashList`, a widget
  with Restore, Delete forever and Empty the trash. `jkTrash` jobs.
- Undo: `remember(job)` after a job (or `remember(UndoStep(...))` after
  a rename); `canUndo`, `undoLabel`, `undo()` moves things back.
- `driveBar(current, favorites)`: the drive buttons of the 3.1 File
  Manager (places and favorites), taking drops.
- A folder not shown yet comes in two steps: the names at once, then the
  sizes and dates (`listFolder(dir, quick = true)` gives `stub` items),
  so thousands of photos on a phone's shared storage show without
  waiting.

**Other apps' files** (`retroui/docfs`). On Android, an app's files are
its own; one that shares them offers a documents provider. Termux does,
for its home, and Retro's file parts treat it as a folder:
`/data/data/com.termux/files/home` is listed, opened, copied to and
from, moved, zipped, renamed and deleted like any other (the `v...`
procs -- `vIsDir`, `vOpen`, `vWalk`, `vMove`... -- go through the provider
there and to the disk elsewhere; the file jobs use them). Until the user
allows it, a `FolderModel` showing it has `needsAccess`, and `fileList`
offers "Allow access", which opens the system's folder picker at
Termux's home (`askAccess`), asked once. `localCopy` gives viewers a
file to read. Inside Termux itself its files are simply files, and
"Termux home", "Termux system" and "Shared storage" are among the places.
The parts any app can use for this:

```nim
# drag and drop of anything
if dragStarted: startDrag("cards", [cardId], label = "1 card")
case dropTarget(lane, "cards")          # dsOver: draw it highlighted
of dsDropped: moveCard(ui.drag.items, laneId)
else: discard

# files dropped from Explorer, Nautilus... (Windows, X11): attach them
for path in fileDropTarget(attachmentsBox): attach(path)
# ... and dragged out to them (Windows, X11, macOS): made only once dragged
fileDragSource(iconRect, proc (): seq[string] = @[saveToTemp(att)])

let t = tabStrip(names, cur, closable = true, addButton = true)  # browser tabs
if t.closed >= 0: names.delete(t.closed)
toast("Copied 12 items", title = "Files")    # a yellow Windows 95 balloon
```

### Retro Files

`examples/filemanager.nim` (about 2,100 lines: the rest is the toolkit's)
is **Retro Files 3.9.0**, a complete file manager in the manner of the Windows 98
Explorer -- the Standard Buttons with their labels under the icons (View >
Toolbars > Text Labels), the Address bar, View as Web Page (the folder's
name large and the selection described at the left), Large and Small icons,
List (small icons in columns, scrolled sideways), Details, Tiles, Columns (each folder of the way a column, as Finder has it,
with type-ahead and the picked file's preview), Arrange Icons, Explorer Bar >
Folders, Tools > Find (F3),
Folder Options, the zone in the status bar -- and what one does today:
tabs (Ctrl+T, Ctrl+W, drag files onto a tab) -- or each folder in a
window of its own, as the 3.1 File Manager had them (View > Folders in
Windows: Cascade, Tile, Always on Top) -- two panes side by side
(F9, F6 to switch, copy or move to the other pane), drag and drop
between lists, the tree, tabs and the path bar (Ctrl copies), a
path bar whose folders are clicked or dropped down as in Explorer and
that takes a typed path with suggestions (F4, Alt+D, Ctrl+L), "This device"
with how full each disk is, the trash with restore (Delete moves there,
Shift+Delete deletes for good), undo of renames, moves, copies, new items
and trashing (Ctrl+Z), Edit > Paste Shortcut (a link to each item copied,
"Shortcut to ..."), details, tiles and five icon sizes (Ctrl + the
wheel), a selection rectangle, a preview that follows the mouse, file
name extensions shown or hidden, copy speed and time left,
folder tree with places and favorites, the 3.1 drive bar, picture
thumbnails, pixel icons, a tab menu (duplicate, close the others, move to
the other pane), the middle button opening a folder in a new tab, the
mouse's back and forward buttons, a selection bar on phones, Termux's
home folder (after "Allow access"), a preview
pane (the picture or the start of a text,
size, contents of folders, picture size, Open / Share / Properties; under
the listing on phones), natural sorting ("photo 2" before "photo 10"),
multi-select (check boxes on phones), cut / copy / paste in the background
with progress and "Replace / Keep both / Skip", rename in place (F2),
delete, new folders and files, zip and extract, search in the folder or
all its subfolders, properties with folder sizes and permissions, viewers
for text of any size (with editing and saving for small ones), Markdown
(preview and source), pictures (next / previous, fit / 1:1, a slide show),
PDF documents (pages drawn as you scroll, zoom, a page box), videos and
sounds (with the folder's sounds as a play list), zip archives and hex,
pictures of PDFs and videos in the lists, renaming many by a pattern,
Select Matching, Duplicate, Open Terminal Here, open with and share, a Settings dialog in tabs (look, sizes,
the font -- FreeSans, FreeSerif, FreeMono, the system's or a font file --, smooth scrolling, thumbnails,
preview, single tap, confirm delete, start folder, Termux access), an
About box that fits any screen, mouse hover, and settings that stick.

New in 3.9, more of what rustyfiles does well: **many small files copied at once** on worker
threads (`FileJob.parallel`); a copy or a move **cut short goes on** where it was -- the app asks
as it starts (`FileJob.journal`, `interruptedJobs`, `resumeJob`); a copy keeps the files' colour
tags; **Quick Look plays** videos and sounds and shows a PDF's pages (`quickLook`'s `viewer`);
**File > Sessions** keeps the open tabs by a name; **View > Group By** kind, date, size or tag, the
groups folding (`setGroups`); **View > Git Status**, a column and the branch in the status bar
(`extraTitle`, `extra`); each folder keeping its own view when asked (Folder Options); Rename's
"Find is a pattern" (`changeAll`).

New in 3.8, what [rustyfiles](https://github.com/gelenmedya/rustyfiles) does well, in the kit:
**Quick Look** -- Space shows the file large, Left and Right go through the folder with it open
(`quickLook`); **colour tags**, the Finder's seven, kept with the file where the system keeps
them (Linux's `user.xdg.tags`, the Finder's own) and in the kit's list elsewhere -- dots after a
name, File > Tags, Go > Tagged, Properties (`fileTags`, `setFileTags`, `taggedFiles`,
`tagPicker`); **checksums** in Properties -- CRC-32, MD5, SHA-1, SHA-256, SHA-512 on a thread,
with a box to paste one into and compare (`retroui/digest`); Folder Sizes as a **map** of
rectangles; File > Reopen Closed Tab (Ctrl+Shift+T), Copy as Path (Ctrl+Shift+C); copies **read
back** to check them (Folder Options > Work: `FileJob.verify`); and names found as people type
them -- "sarki" finds "Şarkı", Arabic with or without its marks (`retroui/textfold`).

New in 3.5: an app's package (.apk) opens to its icon, name, version,
package, the Android versions it runs on, its permissions, activities and
services (`retroui/apkinfo`), and on Android **Install** hands it to the
system's installer; tar archives (.tar, .tar.gz, .tgz) open as zip files
do and extract (`retroui/tar`); web pages, fonts (a sample sheet of the
face), 3D models (glTF, GLB, OBJ, STL: turned with the mouse), spreadsheets
(.xlsx, .csv, .tsv: a sheet at a time) and mail (.eml: its header, its
text, its attachments) open inside; one **details pane** at the left
(View > Explorer Bar > Details, Alt+P) in place of Preview and View as Web Page; and on
Android, files shared from another app wait in a bar until **Save here**
copies them into the folder open.

New in 3.1: very big pictures (gigapixel scans, huge maps) are shown and
thumbnailed a band at a time (`retroui/bigpicture`), and in Arabic a line
that mixes Arabic with numbers reads right to left. New in 3.0: thumbnails of almost every picture (camera raw photos by
their own previews, PSD and Retro Atelier documents, SVG, JPEG XL,
WebP, TIFF, EXR, HEIC/AVIF) **kept on disk**, so a folder of photos opens
at once the second time; **smart memory** -- the pictures kept are a share
of the device's memory and are let go when it runs short or the app goes
to the background (`retroui/memwatch`, `retroui/thumbcache`); an **Arabic
interface** mirrored right to left; Tools > **Folder Sizes**; Copy To /
Move To Folder, Send To, Share; Help > **Report a Problem** (a fault no
longer closes the app). Its window does not wait for a disk: the tree, the
drives, the free space and the details pane are asked for on threads
(`later`), so a network drive that is not connected or a cloud folder
holds nothing up; a cloud file that is not on the disk (OneDrive's Files
On-Demand) is not fetched for a thumbnail or a preview. On Windows a
window that stops answering for five seconds writes which procs it was in
to the fault log (`retroui/hangwatch`), for Report a Problem to show.

Fast with big folders and big files: lists glide when scrolled (a flick
goes on, a tap stops it), folders are listed and pictures
decoded on worker threads (the window never waits), a 1 GB log opens at
once and its lines are counted while you read, zip files are read from
their directory only. On Android it asks for "All files access" and
starts in the internal storage; Back goes back through the folders, File
> Exit leaves.

```sh
nimble files                                                # desktop
retroapk examples/filemanager.nim --name:"Retro Files" --id:org.retro.files \
  --storage --icon:examples/assets/filemanager-icon.png --install
```

![Retro Files 2.0: the Standard Buttons with text labels, View as Web Page, the preview](docs/filemanager-98.png)

![Two panes, tabs and drag and drop](docs/filemanager-explorer.png)

![Viewing Markdown](docs/filemanager-markdown.png)

## Maps

Two maps. **The world map** for dashboards needs nothing from the network:
the countries of Natural Earth (public domain) are built in, about 70 KB,
and linked only into apps that use it.

```nim
var world = MapState()
let ev = mapView(world,
  values = [("OM", 120.0), ("AE", 340.0), ("Saudi Arabia", 210.0)],  # codes or names
  markers = [cityMarker("Muscat"), cityMarker("Dubai")],
  routes = [MapRoute(fromLat: 23.6, fromLon: 58.4, toLat: 51.5, toLon: -0.1)])
if ev.clicked and ev.country >= 0: showCountry(ev.name)
fitTo(world, ["OM", "AE", "SA"])          # or zoomTo, resetView
```

Countries are coloured by value with a legend, markers are dots or bubbles
with labels, routes are great-circle arcs. Drag to move, the wheel, a
double click, + / − or the corner buttons to zoom; the country under the
mouse is lit and named, and a click or a tap reports it. The map is drawn
anti-aliased into a picture of its own only when the view or the colours
change.

**The street map** (`retroui/tilemap`) shows the whole world from any map
service, or from maps of your own, with places and routes from
`retroui/geo`:

```nim
import retroui, retroui/[tilemap, geo]
var city = TileMapState(lat: 23.588, lon: 58.3829, zoom: 12)
let src = mapTilerVector(key)          # osmTiles(), googleTiles(key), azureTiles(key), pmtilesSource("oman.pmtiles")...
var trip: Route
app "Deliveries", 1000, 700:
  if button("&Route"):
    let r = route([(23.588, 58.383), (23.614, 58.593)], service(gpOsrm))
    if r.ok:
      trip = r.route
      city.fitPoints(trip.points)
  let ev = tileMap(city, src, markers = [MapMarker(lat: 23.614, lon: 58.593, label: "Airport")],
                   shapes = [routeShape(trip)])
  if ev.clicked: echo ev.lat, " ", ev.lon
```

- **Every service's tiles**: OpenStreetMap, OpenTopoMap, CARTO, Google
  (its map tiles API, with a session made for you), Azure Maps, Mapbox,
  HERE, MapTiler, Protomaps, Esri, TomTom, Stadia, China's AMap, Tencent
  and Tianditu (drawn in GCJ-02, with your GPS points moved to match), any
  TileJSON. Raster tiles at twice the pixels on dense screens; vector tiles
  (Mapbox Vector Tiles) drawn by the kit in a style of yours
  (`classicStyle`, `darkStyle`), their names upright and never on top of
  each other.
- **Maps of your own, offline**: a PMTiles file (or a PMTiles address: only
  the parts shown are read), an MBTiles file, a folder of tiles.
  `retroui/pmtiles` writes PMTiles too, and `retroui/mvt` vector tiles.
- **Places and routes** from 13 services (Nominatim, Photon, OSRM,
  Valhalla, GraphHopper, OpenRouteService, Google, Mapbox, HERE, Azure
  Maps, TomTom, MapTiler, Esri): `geocode`, `reverseGeocode`, `route`
  (with its turns, in words), or `geocodeAsync` and friends on a worker
  thread; distances, bearings, polylines (Google's and HERE's), GeoJSON in
  and out.
- Tiles come on six worker threads, are kept in memory and on the disk
  (a week), and the tile above is shown larger while one comes. The map
  shows each service's attribution, as each asks. OpenStreetMap's own
  servers are for light use: `keepArea` (tiles for offline use) refuses
  them; a business app takes a service with a key, or its own tiles.
  (0.99.44) A kept area stays as long as it was kept for; `keepArea(..., dense = true)` keeps a
  dense screen's tiles; `keepProgress()` tells what is still to come and what failed, and why.
- (0.99.44) A map with no service and no network: `landTiles()` -- Natural Earth's countries cut
  into tiles by the kit, land, sea, coasts, borders and names, to the street;
  `landTiles("OM")` draws the countries it names at 1:10m (a few KB each, built in only for
  those).
- Apple's maps and Google's JavaScript map are not tiles another program
  may draw: `mapKitPage` and `googleMapsPage` make a page of theirs for
  `webView`.

## 3D view

A 3D view drawn by the kit itself -- on the CPU with nothing to install, or
on the GPU where there is one -- for product viewers, car configurators,
3D bar charts and scenes that move.

```nim
var scene = Scene3()
discard scene.add box(1, 1, 1, color(0, 0, 160))
discard scene.add loadModel("part.stl")             # or .obj
scene.addGrid(); scene.addAxes()
discard scene.addShadow()                           # its soft shadow on the ground under it
var cam = camera3()
fitView(scene, cam)
let ev = view3d(scene, cam, height = -1)            # drag turns, Shift+drag moves, wheel zooms
if ev.clicked and ev.picked >= 0: echo scene.meshes[ev.picked].name
var bars = bars3d([@[3.0, 5, 4], @[4.0, 6, 7]], ["2025", "2026"], ["Q1", "Q2", "Q3"])  # a 3D bar chart
discard render3d(scene, cam, 800, 600).savePng("scene.png")
```

**Models from Blender** (and every 3D tool) come as glTF 2.0
(`retroui/gltf`): `.glb`, or `.gltf` with its files; a `.blend` is turned
into one by Blender when it is installed (`loadScene`, or once with
`retrokit model car.blend`). Their parts are nodes the app moves, turns,
hides and tints by name, their clips play, their bones and shapes follow:

```nim
import retroui, retroui/[view3d, gltf]
var car = loadGltf("car.glb")
var cam = camera3()
fitView(car, cam)
app "Showroom", 1000, 700:
  if button("&Open the door"): car.play("DoorOpen", loop = false)
  if button("&Red"): car.recolor("CarPaint", color(170, 0, 20))
  if button("&Steer"): car.turnNode("Wheel_FL", vec3(0, 1, 0), 15)  # setVisible, tint, moveNode
  car.animate(1 / 60)
  let ev = view3d(car, cam)
  if ev.clicked and ev.nodeName == "Hood": car.play("HoodOpen", loop = false)
```

Meshes: `box`, `sphere`, `cylinder`, `cone`, `plane`, or `loadObj` /
`loadStl` (text and binary) / `loadModel` / `loadGltf`. Materials are
glTF's metallic-roughness (paint, chrome, glass that lets light through,
lights that glow, pictures on surfaces, KHR_materials_unlit and
emissive_strength, KHR_texture_transform, WebP pictures); clips are
linear, stepped or cubic, of places, turns, sizes and shapes' weights;
bones skin the points. On the CPU triangles are filled with a z-buffer at
the screen's own resolution, lit on all the cores; with `RETRO_GPU=gpu`
(or where the kit draws with the GPU) the view is drawn by OpenGL into a
picture of its own, the same scene, the same light. Either way it is drawn
again only when the scene, the camera or the size changed.

## Canvas

`retroui/canvas2d` is the HTML5 Canvas 2D API in Nim — the same names, so
any canvas tutorial or JavaScript drawing code carries over — drawn by
the kit's own anti-aliased rasterizer at the screen's resolution (crisp on
4K screens and phones). No browser, no GPU, no library.

![The canvas page of the gallery](docs/gallery-canvas.png)

```nim
import retroui, std/math
var angle = 0.0
app "Canvas", 420, 320:
  canvas2d(ctx, 400, 280):
    let g = ctx.createLinearGradient(0, 0, 400, 0)
    g.addColorStop(0, "#000080")
    g.addColorStop(1, "#00a0ff")
    ctx.fillStyle = g
    ctx.fillRect(0, 0, 400, 280)
    ctx.translate(200, 140)
    ctx.rotate(angle)
    ctx.fillStyle = "gold"
    ctx.beginPath()
    ctx.arc(0, 0, 60, 0, 2 * PI)
    ctx.fill()
    if ctx.input.down: angle += ctx.input.dx / 100    # drag to turn it
```

- **Paths:** `beginPath`, `moveTo`, `lineTo`, `quadraticCurveTo`,
  `bezierCurveTo`, `arc`, `arcTo`, `ellipse`, `rect`, `roundRect`,
  `closePath`, `Path2D`; `fill` (non-zero or even-odd), `stroke`, `clip`.
- **Style:** colours as CSS strings (`"#c00"`, `"rgba(0,0,0,.5)"`,
  `"gold"`) or `Color`; linear, radial and conic gradients; patterns; line
  width, caps, joins, miter limit, dashes; `globalAlpha`; 16
  `globalCompositeOperation` modes; shadows with blur.
- **Transforms:** `translate`, `rotate`, `scale`, `transform`,
  `setTransform`, `save` / `restore`.
- **Text:** `fillText`, `strokeText`, `measureText`, `font`,
  `textAlign`, `textBaseline` (the built-in Sans, Bold and Mono; Arabic
  is shaped).
- **Pictures:** `drawImage` (any `Bitmap`: loaded PNG / JPEG, another
  canvas), `getImageData`, `putImageData`, `createImageData`. A picture one
  to one on whole pixels is copied straight in (990 x 312 in a millisecond).
- **Still layers:** `ctx.layer("face", version, back): ...` draws a part that
  changes seldom once, into a picture of its own, and puts it back one to one
  each frame; what moves is drawn after it, so a frame costs what moves.
- **Input:** `ctx.input` has the pointer, buttons, fingers, the wheel and
  keys in the canvas's coordinates; `isPointInPath` / `isPointInStroke`
  tell which shape is under them — for diagrams, games, signature pads.
- **Speed:** immediate mode like the rest of the kit — the canvas is
  drawn again only when what you drew changed; `canvas2dWith(...,
  CanvasOptions(retained: true))` keeps the picture between frames (a
  paint program). `newCanvas2D(w, h)` draws without a window, and
  `savePng` / `toBitmap` take the result (charts for a report, thumbnails
  on a server).

`canvas(w, h)` is the simpler, faster alternative for pixel-exact 3.1
drawing (`fill`, `box`, `line`, `text`, `disc`, `polygon`…).
`drawBitmapTurned(b, cx, cy, w, h, angle)` draws a picture turned and scaled
(smooth, on the GPU where it draws the window), and `offscreen(r): ...` makes
what kit controls and drawing put in `r` a picture of its own, for an effect
over them or a layer.

## Mail

![Retro Mail: All Inboxes in threads, tags, the conversation in the preview pane](docs/mail.png)

`examples/mail.nim` is **Retro Mail 1.5.0**: Outlook Express 4 to look at and to
use, with what the new Outlook does, for Microsoft 365, Outlook.com and Gmail
-- and any other provider through IMAP (new mail the moment it comes),
POP3, JMAP (Fastmail) or a company's own Exchange (EWS). Its mail is kept
encrypted on the device; who a message is from is checked (the
provider's checks, its DKIM signature verified here), and what is there to
fool -- a sender's name that is not theirs, a look-alike domain, a link that
goes somewhere other than it says, tracking pictures -- is told or taken
out. It is the toolkit's network modules at work:

- `retroui/oauth` signs in in the system browser (OAuth 2.0, PKCE, a loopback
  address) and `retroui/secrets` keeps the tokens (DPAPI, the keychain,
  libsecret): no password is ever typed into the app.
- `retroui/http` talks to Microsoft Graph and the Gmail API from the sync
  thread (WinHTTP, libcurl, Java's HTTP on Android).
- `retroui/imap` (with IDLE: push), `retroui/pop3`, `retroui/jmap`,
  `retroui/ews` (Exchange, signed in with NTLM by `retroui/ntlm`) and
  `retroui/smtp` read and send any other provider's mail, over
  `retroui/netconn`'s connections (the system's own TLS: SChannel, Secure
  Transport, Java's, OpenSSL loaded when needed); `retroui/mailsetup` finds
  an address's servers (autoconfig, Thunderbird's list, DNS; the big
  providers' POP3 and app-password steps known).
- `retroui/mailauth` checks who a message is from: DKIM (RSA and Ed25519)
  verified here against the keys in DNS (`retroui/dnsquery`: the system's
  resolver), the provider's Authentication-Results believed from its own
  servers only, DMARC's policy; `retroui/mailsafety` takes tracking out and
  finds the links and senders made to fool, by the Public Suffix List and
  Unicode's look-alike letters (`retroui/domains`).
- `retroui/db` keeps every message in SQLite with a full-text index --
  encrypted, page by page (`openDb(path, key = ...)`): search is offline
  and instant; `retroui/mime` reads and writes the messages (base64,
  quoted-printable and charsets sixteen bytes at a time).
- `htmlView` draws the mail -- newsletters' nested tables and styles,
  hidden preheaders, quotes, Arabic -- with no browser and no script;
  pictures from the web wait until asked.
- `retroui/richedit` writes it: bold, colors, lists, quotes, links,
  signatures.

Threads with + and - boxes, Focused and Other, tags in their colors,
flags, pin, snooze, quick replies, send later, the calendar, people, to do
and notes; Undo and Undo Send, many messages at once, Quick Steps, Sweep,
Follow Up, Message Rules, meeting invitations, Automatic Replies, Local
Folders (Outlook Express's mail imported), spelling and AutoCorrect in
English and Arabic, Summarize and Translate with your own key, Print with a
preview, Properties and Message Source, Find Message, Search Folders,
Unsubscribe, Block Sender, Ignore Conversation, My Templates, the new-mail
sound; on a phone in the 3.1 look,
swipe a message right to archive it, left to delete it, hold one to choose
several, pull to refresh. On a phone or a tablet in Glass or Gloss
(a phone starts in Gloss) it is a phone's mail as 2012 drew it: Mailboxes
with each inbox's unread, a folder's messages with their blue dots, one
message with "3 of 9" and its arrows, names in capsules, sheets for Flag,
Mark as Unread and Reply, writing with Cancel and Send, Settings in groups as
a phone's (the accounts, when mail comes, reading, writing, what is kept safe,
Appearance; the rest in More Options; About Retro Mail as a phone's page); on a tablet the
list down the left, the message beside it, and Calendar, People, To Do and Notes the whole width. Adding an account is your address and Enter: the browser opens the
right sign-in page, done (`docs/retromail.md`: the app registrations a build
carries, made once); for any other provider, the password, and the servers
are found -- IMAP, POP3, JMAP or Exchange, and where the provider wants an
app password, how to make one.

How fast (`tools/mailbench.nim`, 50,000 messages, encrypted): the store
opens in under a millisecond, a folder of 3,000 shows in 9 ms, a search in
6 ms, a sync stores 28,000 headers a second.

| | |
|---|---|
| ![Retro Mail's start page and Add Account Wizard](docs/mail-wizard.png) | ![Retro Mail on a phone, a message swiped](docs/mail-phone.png) |

## Chat

`retroui/xmpp` is chat on XMPP (Jabber): an account on any public server,
talking to anyone on any XMPP app (Conversations, Gajim, Monal, Dino...).
Signing on (STARTTLS, SASL), the contact list and its groups, presence and
status notes, typing notifications, delivery receipts, the messages you
send from another device, asking to add someone, profiles with a picture,
chat rooms, files (HTTP upload), making an account from inside the app
where the server allows it, and the history the server keeps (the message
archive, XEP-0313: `askArchive` -- what you said from your other devices,
or while this one was off, a page at a time). The connection runs on a
thread of its own:

```nim
import retroui, retroui/xmpp
xmppStart("me@yax.im", "my password")
app "Chat", 400, 300:
  for e in xmppEvents():
    if e.kind == xeMessage: echo e.jid, ": ", e.text
  if button("Hello"): discard sendChat("friend@xmpp.jp", "Hello!")
  if xmppRunning(): wakeIn(250)
```

`retroui/omemo` locks the messages end to end, as Conversations, Monal,
Gajim, Dino and Siskin do (OMEMO 0.3, the Signal protocol: X3DH, then the
double ratchet -- a new key for every message): the server carries words
it cannot read. Each device has its own keys, kept in one file; trust is
blind until you verify a device's fingerprint. Files go locked too
(`encryptFile`, aesgcm://). The cryptography is OpenSSL's libcrypto
(X25519, Ed25519, AES), loaded when needed:

```nim
import retroui/omemo
let keys = omemoOpen(dataDir("chat"), "me@yax.im")
for e in xmppEvents():
  if keys.omemoHandle(e): continue                 # its own answers
  if e.kind == xeOnline: keys.omemoStart()          # this device's keys published
  if e.kind == xeMessage and isEncrypted(e):
    let (ok, words, why) = keys.omemoDecrypt(e)
discard keys.omemoSend("friend@xmpp.jp", "Hello!")  # when their keys are here
for n in keys.omemoNotes(): echo n                  # sent, could not send, devices
```

![Retro Communicator: the friends list and a talk](docs/communicator.png)

Build with `-d:ssl` (OpenSSL, loaded at run time). `examples/communicator.nim`
is **Retro Communicator** on it (`nimble communicator`): the friends list
with groups, a window for each talk, rooms, away messages, your profile
with a picture and a QR code to add you, files sent, the sounds of 1999 --
and the history synced from the server when you sign on (Earlier messages
in a talk goes further back), and **voice messages**: the microphone
button records (Termux:API on a phone, PulseAudio or ALSA on Linux; AAC in
an .m4a with ffmpeg, as Conversations and Monal play it) and sends it, and
a voice message that comes plays in the talk -- and **encryption**: the
lock button in a talk (on by itself when the other one's app has OMEMO),
the fingerprints in Info and My Profile, files and voice messages locked
too.

In a web page (`retrokit web --threads`) the connection is a WebSocket
(RFC 7395) to the address the server's host-meta names (Prosody's
`mod_websocket`, ejabberd's `ejabberd_http_ws`).

## Feeds, games and animation

**A feed** (`retroui/feed`, 0.97) is a list of thousands of rows of any height -- posts with
photos, messages, a store's items -- where only the rows near the screen run: each row is
measured once and kept, the one at the top of the screen stays put while rows above it change
size (a photo coming in), and pull to refresh, more near the end, loading, empty and error states
are part of it. **Pictures** for it (`retroui/picture`) come from a file or the web, are decoded in
the background at the size they are drawn, kept under a budget, and dropped from the queue when
scrolled past before their turn; the video most in view plays (`listVideo`):

```nim
import retroui, retroui/[feed, picture]
var news: Feed
app "News", 420, 800:
  for i in feed(posts.len, news):
    label posts[i].who, bold = true
    paragraph posts[i].text
    if posts[i].photo.len > 0: picture(posts[i].photo, h = 240)
  if news.refresh: reload()
  if news.more: loadMore()
```

A chat or a log is a feed held at its end (0.99.34): `talk.follow = true`, and it starts at
its last row and stays there as rows come, gliding to them, while it was there; scrolled up it
stays where it is and a pill at its foot says how many came ("3 new": `newBelow`, a tap back at
the end: `toEnd`). `older` says its top is near -- fetch the history and put it in with
`inserted(talk, 0, n)`: what is in view stays.

`pictureBitmap(src, w, h)` and `pictureAt(r, src)` (0.99.4) give the same pipeline to drawing
of the app's own -- a poster on a shelf (`ShelfItem.src`), a backdrop, a face on a card.

**A film service's pieces** (`retroui/shelves`): poster shelves slid by a finger, the wheel or a
TV's remote (the focused poster a little larger, `snap` to rest on one), round logos, and
(0.99.4) `heroBanner` -- titles across the page swiped one at a time, on to the next by
themselves --, `titleCard` for a bottom sheet, and `waitFor` -- the pale lines of what is coming,
then "It is taking long" and Try Again:

```nim
let b = heroBanner(featured.len, proc (i: int): HeroItem =
  HeroItem(title: featured[i].name, subtitle: featured[i].line, src: featured[i].backdrop,
           action: "Play"), "home")
if b.action >= 0: play(featured[b.action])
if waitFor("guide", guideReady, timeoutMs = 15_000, what = "The guide") == wsRetry:
  guideAsked = false                              # (the app asks for its guide again)
```

**Scrolling as each system scrolls** (0.99.4, `scrollFeel`): a flick slows as iOS's or Android's
does, a pull past an end bounces on iOS and macOS, gives a little on Android, and does nothing on
a desktop's touch screen -- every scroller of the kit's and the app's (`scrollPan`, `scrollTick`);
`scrollSnap(id, every)` brings one to rest on a stop, or a page at a time (`paging`).
`RETRO_SCROLL=ios` (or `android`) tries another system's.

`memo(key, inputs): body` keeps a part of the window that has not changed: its code does not
run again until `inputs` do (or the pointer or a key is in it), and it is drawn from what it
kept -- a dashboard's still half, a long form beside a spinner.

**Games** (`retroui/game`) run in the window's frame like any other part of an app: a screen
of the game's own pixels made as big as whole pixels allow, a fixed step whatever the display,
the keyboard and game controllers on every system (XInput, Game Controller, evdev, Android's and
the browser's), sprites from a sheet drawn in one batch, a camera, tile layers, collisions,
particles and sounds. `examples/starcatch.nim` is a whole game:

```nim
import retroui, retroui/game
let sheet = spriteSheet(loadPicture("hero.png"), 16, 16)
var hero = Sprite(x: 40, y: 120)
app "Runner", 960, 540:
  gameScreen(320, 180, color(20, 24, 40))
  for step in gameSteps():                  # 60 a second
    if held(KeyRight) or pad().right: hero.x += 1.5
    hero.frame = animFrame(0, 4, fps = 8)
  follow(hero.x, hero.y, worldW = 2000)
  drawSprites(sheet, [hero])
```

**Animations** (`retroui/motion`): `animate(target, how)` takes a number, a color or a box to
where it is sent -- a spring (`springBouncy`) or a timed curve (`ease(300, cvBack)`);
`animateChanges(how): body` makes every control in it glide when the layout moves it, as
SwiftUI's `withAnimation` does; `keyframes([(0, 0.0), (300, -24.0), (600, 0.0)])` for a hop or a
pulse. **Lottie** animations -- After Effects' through Bodymovin, LottieFiles' -- play with
`lottie(readLottie("hello.json"), 240, 240)` (`retroui/lottie`), drawn crisp at any size, with
their masks, track mattes and trim paths (0.98). Drawn by the GPU, a Lottie of shapes is the
window's own shapes; its gradients and masked layers (0.99.22) are each painted alone, as big as
their box, and kept while they stay the same -- a frame of one allocates nothing, on the CPU or
the GPU. With less movement asked, each is at its end,
or a still frame, at once; while the device saves power, what moves by itself runs at 30 frames
a second (`retroui/powerwatch`, 0.98).

0.99.34 plays more of what files carry: a Lottie's repeaters, text and picture layers, the
effects Fill, Tint, Drop Shadow and Gaussian Blur, masks' feather and opacity, luma mattes and
the expressions After Effects writes most -- `loopOut`, `loopIn`, `wiggle`, a value growing with
`time` -- (read from their text: no JavaScript is run). An **SVG's own animation** (SMIL:
`animate`, `set`, `animateTransform`, `animateMotion`) plays with
`svgAnimation(readSvgAnimation("loading.svg"), 64, 64)` (`retroui/svganim`), each frame drawn by
the kit's SVG reader at the screen's resolution; CSS animations and those a click begins are not
played. **Along a path**: `alongPath(points, ms)` gives a place and the way it goes there
(`x`, `y`, `angle`) moving in time, `pointAlong(points, t)` one place; `morphed(a, b, toB)` makes
one shape into another on a spring (a play mark into a pause), `morphPoints` at a place of your
own. A canvas's paths take the same: `pointAlong(path, t)`, `alongPath(path)`, `morphPath(a, b,
t)`, `pathPoints`.

```nim
import retroui, retroui/canvas2d
let road = newPath2D("M 20 150 C 90 10, 200 10, 240 100 S 320 170, 340 40")
app "Along", 380, 200:
  canvas2d(ctx, 360, 180):
    ctx.stroke(road)
    let p = alongPath(road, ms = 3000)
    ctx.translate(p.x, p.y)
    ctx.rotate(p.angle)
    ctx.fill(newPath2D("M 12 0 L -8 -8 L -4 0 L -8 8 Z"))
```

**Shaders of your own** (0.99.34, `retroui/effects`): write a fragment shader's
`vec4 effect(vec2 uv, vec2 px)` -- `picture(uv)` is what is under it, its numbers in a uniform
block of up to 128 bytes --, make it a Nim module with `python3 tools/shaders.py --effect
ripple.frag` (its code for OpenGL, OpenGL ES, Vulkan, Direct3D 11 and 12, Metal and WebGPU), and
draw it over a place: `drawEffect(r, rippleEffect, [strength])`. One that uses `uTime` moves while
it is shown and asks for nothing when it is not; `newEffect(..., cpu = ...)` gives it a way on
the CPU where there is no GPU. examples/shaderfx.nim.

## Whiteboard

`retroui/board` is a whiteboard's document, in the manner of tldraw: pages
of shapes on an endless canvas, with undo and redo, hit-testing, snapping
and the outlines each shape is drawn with -- at any zoom, on the CPU or the
GPU (`fillContours`). `retroui/freehand` is its ink: the outline of a stroke
from a pen, a finger or the mouse, thinner where it was drawn fast or
pressed lightly (real pressure from a pen), tapered if asked, as one
polygon.

![Retro Board: notes, shapes with labels, arrows held by the shapes, a frame](docs/board.png)

```nim
import retroui/board
let b = newBoard()
b.change("Flow"):                       # one step to undo
  let a = b.addShape(b.geoShape(gkRectangle, 0, 0, 200, 120))
  var n = b.noteShape(400, 60, "Ship it")
  let c = b.addShape(n)
  var ar = b.arrowShape(0, 0, 0, 0)     # held by both: it follows them
  ar.t0 = Terminal(bound: a, nx: 0.5, ny: 0.5)
  ar.t1 = Terminal(bound: c, nx: 0.5, ny: 0.5)
  discard b.addShape(ar)
writeFile("flow.png", encodePng(b.renderBitmap([], scale = 2)))
writeFile("flow.svg", b.toSvg([]))
b.saveBoard("flow.board")
```

- **Shapes:** freehand ink and the highlighter; 31 geometric shapes
  (rectangle, rounded, ellipse, diamond, star, cloud, heart, check box,
  cylinder, document, speech bubble, cube, person, lightning, moon,
  arrows…) with labels; arrows that hold on to shapes (to their edge, or a point
  of them), bent, with seven kinds of head and a label; lines through
  points, straight or smooth; text (wrapped or as wide as its words);
  sticky notes; frames; pictures; groups.
- **Styles:** twelve colors (light and dark sets), fill none / semi /
  solid / pattern, hand-drawn / dashed / dotted / solid / sketch lines
  (sketch: each edge drawn twice, loosely, the pattern a quick hatching),
  four sizes, alignment, opacity; ten fonts -- six handwriting fonts the
  module carries (Caveat, Patrick Hand, Architects Daughter, Gochi Hand,
  Indie Flower, and Aref Ruqaa for Arabic; SIL OFL, about 480 KB) and
  FreeSans, FreeSerif, FreeMono and FreeSerif Italic. A letter the font
  lacks is set in another (`fontSpans`): Arabic after a handwriting font
  in Aref Ruqaa, else in FreeSerif.
- **As Excalidraw's options:** a fill color of its own (`fillColor`),
  fills hachure / cross-hatch / zigzag / dots (`fillLines`), sloppiness
  (`roughness`: architect, artist, cartoonist), sharp or round edges
  (`round`, `roundCorners`), straight, curved and elbow arrows (`elbow`,
  `elbowPath`), the canvas's color (`paper`, `paperColors`), links
  (`link`), the next step of a flowchart (`addConnected`), `findText`.
- **Editing:** move, size and turn (about any point, rotated shapes in
  their own frame), flip, align, distribute, order, group, lock, copy and
  paste (`toClipboard`, `pasteShapes`), duplicate; `snapBox` lines edges
  and middles up; `textCaret` / `textIndexAt` for typing in a shape.
- **Memory:** a picture is kept once (`addAsset`), however often it is
  moved or undone; the steps to undo keep at most `boardUndoBudget` bytes, the
  drawings `drawingBudget` (the ones asked for longest ago go first;
  `forgetDrawings` when memory is short).
- **Thousands of shapes:** a shape too small to read at the zoom
  (`briefAt`: letters under 6 pixels) is drawn in brief
  (`drawingOf(s, brief = true)`) -- its box, fill and colors, its words as
  bars -- made in a fraction of the time: 5,000 shapes zoomed out in 9 ms a
  frame, not a second. Zoomed in, making drawings takes 8 ms of a frame at
  most (`startDrawing`, `drawingFor`; `behind`: ask for a frame more), the
  rest drawn in brief until the next frames make them.
- **Files:** `.board` (JSON, pictures inside), PNG (`renderBitmap`: any
  scale, transparent or on the canvas's color), SVG and PDF (vectors,
  text as outlines).

`examples/retroboard.nim` is **Retro Board 1.7.0**, a whiteboard app made of
it: the 3.1 title bar on phones and tablets, a status bar (the tool's
hint, page, shapes, zoom, memory), the color schemes and Appearance, a
floating tool bar (select, hand, draw, highlighter, eraser, laser,
shapes, arrow, line, text, note, frame, picture), pages, zoom; Excalidraw's
options in Retro Atelier's docked panels (`retroui/dock`), tabs grouped by
what they are about -- **Color, Stroke, Fill** (stroke and background
colors, opacity; stroke style, width, sloppiness, edges; hachure,
cross-hatch, zigzag, dots), **Text, Arrow, Shapes** (fonts, size, align;
arrow type and arrowheads; all 31 shapes) and **Arrange, Board, Info**
(layers, align, distribute, flip, actions; pages, the canvas's color,
grid and snap; the memory) -- dragged, floated, folded to icons (on a
phone, a strip of them), hidden with Tab, kept between runs; lines that
hold on to the shapes they are drawn from and to; links opened from
a badge, Ctrl+Arrow for a flowchart's next step, Find, Position and Size,
Stats (with the memory used, and Free Memory), Zen and View modes; File >
Draw from Words (vector art by your AI service or the device's model, put
on the board as a picture); pinch to
zoom and two fingers to pan on a phone (the toolkit's
`ui.pinch`, `ui.panDX` / `panDY`); a long press for the menu; the
keyboard shortcuts of tldraw on a desktop; saved as you go. About 2 MB as
an APK (`nimble boardapk`).

| | |
|---|---|
| ![Retro Board in the dark](docs/board-dark.png) | ![Retro Board on a phone](docs/board-phone.png) |

## What the computer is doing

`retroui/sysmon` reads the processor (all of it and each core), the
memory (0.99.32: its kernel's own lines, each swap area, the swappiness, zram, the pressure, and
Android's own view of it), the disks, the network, the battery and every process with its
share of them -- each sample waking the window's frame as it comes -- on a thread of its own, so the window never waits for the
system. What Argus taught about doing that lightly is in it: a read that
fails leaves the last good numbers (`stale`), a process is known by its id
*and* its start (an id is used again: `endProcess` leaves another program
alone), rates come from the real time between two reads, what does not
change (a program's file, its command line, its user) is read once per
process, and the system is read less often while nobody looks
(`setMonitorInterval`). On Android (0.99.34) the other apps' processes are read with root, or
with Shizuku (`packages/retro_shizuku`) on a phone that is not rooted -- each with its swap, its
package and its label (`appLabelOf`, `appIconOf`) --, only while asked (`setProcessInterval`;
`canListProcesses`).

```nim
import retroui, retroui/sysmon
startMonitor()                        # read every second, on its thread
app "Monitor", 500, 400:
  let s = latestSample()              # never waits; nil before the first
  if s != nil:
    label "CPU " & $int(s.cpu) & " %, memory " & bytesText(s.memUsed)
    for p in s.processes[0 ..< min(10, s.processes.len)]:
      label p.name & "  " & $p.pid & "  " & formatFloat(p.cpu, ffDecimal, 1) & " %"
```

| Where | What it reads |
|---|---|
| Linux, Termux | /proc and /sys (Termux: Android shows a shell its own processes; the cores' speeds instead of their times); a BSD: what its Linux /proc (linprocfs) shows |
| Windows | one `NtQuerySystemInformation` for every process and the cores; the memory, the disks, the network, the battery |
| macOS | `host_statistics64`, `host_processor_info`, `proc_pidinfo`, the disks' statistics (IOKit), the connections (`proc_pidfdinfo`) |
| Android app | its own process, the memory, the storage, the network, the battery (Android shows an app no other) |

Also: `endProcessTree` (a process and every one it started), `setPriority`,
`startupItems` / `setStartupEnabled` (the programs that start with the
system: freedesktop's autostart entries, Windows' Run keys turned off and
on as Task Manager does, a Mac's launch agents to look at),
`connections` (TCP and UDP, with their programs: Linux, Termux, Windows
and macOS), `appendHistory` / `loadHistory` (a point every few seconds on disk, the
last week).

`liveGraph` (charts) is the graph of a task manager: black, a green grid
that moves with the line. It keeps its picture and moves it left a step
for each new value, drawing only the new part -- a frame costs a copy of
the picture whatever the number of values.

![Retro Task Manager: the processes](docs/taskman.png)

`examples/taskman.nim` is **Retro Task Manager 1.0.5**: the processes with
their share of the processor, the memory and the disk (search, sort by any
column, End task, End process tree, a priority, Open file location,
Properties; Delete ends the one selected, after asking), the processor (and
each core), the memory, the disks and the network as graphs that move, the
programs that start with the system (turned off and on), the network's
connections with their programs, and the last week's history; the update
speed (twice a second, every second, every 4 seconds, paused); on a phone,
a bottom bar. `nimble taskman` builds and runs it, `nimble taskmanapk`
makes its APK (about 1.8 MB).

| | |
|---|---|
| ![Retro Task Manager: the processor](docs/taskman-performance.png) | ![Retro Task Manager: the programs that start with the system](docs/taskman-startup.png) |

## Image editing

`retroui/photo` is an image editor's engine: documents of layers (opacity,
29 blend modes from Multiply to Luminosity, Preserve Transparency, the
Background, layer masks, adjustment layers), a soft selection with
feathering, Grow, Border and Smooth,
alpha channels, Quick Mask, Bézier paths, and many undos (only the 64-pixel
tiles a change touched are kept). Its native files (.rpd) keep all of
that; PNG, JPEG and BMP are read and written (`openImage`, `saveFlat`), and
`retroui/photofiles` reads and writes PSD and the other formats.
`retroui/photopaint` paints on them: soft or hard brushes of any size,
angle and roundness (or cut from the image), the airbrush, pencil,
eraser, rubber stamp, smudge, blur and sharpen, dodge, burn and sponge,
the paint bucket, gradients, lines with arrowheads, type. `retroui/photofx`
has over 45 filters (Gaussian Blur, Unsharp Mask, Motion Blur, Twirl,
Shear, Lens Flare, Emboss, Extrude, Crystallize...) and the color
adjustments (Levels, Curves, Color Balance, Hue/Saturation by color range,
Selective Color, Variations, Replace Color...), each with a preview.
`retroui/photodevelop` makes a photo's everyday corrections in one go, as
camera raw programs do: white balance, exposure, contrast, highlights,
shadows, whites, blacks, clarity, dehaze, vibrance, saturation, noise
reduction, sharpening, vignette and grain, with Auto and presets; and
Auto Tone / Contrast / Color, Shadows/Highlights, Vibrance, Exposure,
Photo Filter, Black & White and Channel Mixer. `retroui/photosmart` has the
smart tools, all worked out on the device: Content-Aware Fill, the
healing tools (Spot Healing, Healing Brush, Patch), red eye, Select
Subject and Select Sky, Content-Aware Scale and enlarging with Preserve
Details. `retroui/photowarp` has Liquify, Lens Correction and Straighten.
Type layers stay editable: `retroui/textengine` sets styled text in any
font of the system (tracking, kerning, leading, scales, caps, super- and
subscript, underline; paragraphs aligned and justified, indented; Arabic
and other right-to-left text; warps such as Arc, Flag and Fisheye; text
along a path), and `retroui/photostyles` gives layers their styles (drop
and inner shadows, glows, bevel and emboss, satin, overlays, strokes).
`retroui/photoshapes` makes shape layers (rectangles, rounded rectangles,
ellipses, polygons and stars, lines with arrowheads, 19 custom shapes, any
SVG path; combined, subtracted, intersected; filled with a color or a
gradient and stroked inside, centered or outside, solid or dashed) that
stay sharp at any size, and layers can be clipped to the one under them.
`retroui/photofiles` opens and saves PSD documents (.psd and .psb:
layers, groups, masks, vector masks, shapes, clipping, adjustment and fill
layers, layer styles) and exports to JPEG, PNG, PNG-8, GIF, TIFF, Targa
and BMP with their options. A big one is held once while it opens: the
file's bytes let go once read, a layer as big as the canvas given to the
document as it is, the merged picture not read when there are layers (a
40 MB file of five layers: 1.0 s and 340 MB at the most, from 2.1 s and
844 MB in 0.70); `readPsd(data, layerPixels = false)` reads a preview's
merged picture alone, in a quarter of the time. `retroui/photoinks` models printing inks for
the CMYK mode, Proof Colors and the gamut warning, with Lab, duotones and
Multichannel images (each channel an ink of its own -- RGB's become cyan,
magenta and yellow --; one deleted in Channels takes its ink out; saved as
Photoshop's Multichannel documents, opened from them).
Brushes have dynamics (jitter, scattering, flow, color) and symmetry, and
`retroui/filterfactory` runs filters written as formulas, kept as plug-ins -- and reads the
1994 Filter Factory's own (.afs, .pff) and the .8bf plug-ins it made, on every system
(`readFactoryFile`). The photographers' plug-ins are built in (0.90): control points, looks put
one over another and kept as recipes, black and white as the darkroom made it, film, luminosity
masks (`retroui/photolooks`); light and lens, projections (a little planet, a panorama made a
cube's faces, Droste), pictures made from nothing (a planet, stars and nebulae, fractals, noise),
pixel sorting, low poly, comic ink, and effects on a layer's shape -- chrome, glass, fire,
icicles, fur, melting, shattering (`retroui/photorender`). Other programs' filter plug-ins (.8bf)
are named on every system and run on Windows (`retroui/pshost`), G'MIC's filters when `gmic` is
installed (`retroui/gmicbridge`), and the presets one has from them -- a raw developer's .xmp,
actions, layer styles, custom shapes, .3dl tables -- are read (`retroui/otherpresets`). The
drawing tools extend, trim, take a point out keeping the curve, draw tangent arcs and circles
through three points, slide a shape until it touches, pack circles into a shape, recolor shapes
and make vector halftones (`retroui/vectorplus`); arrows are dragged straight, as arcs, loops,
steps, an S, bent, elbows, zigzags or by hand, their heads, taper and line set, kept with the
layer to change later (`retroui/arrowtool`); a calendar, Gregorian or Hijri, in English or
Arabic (`retroui/calendarmaker`), citations and a bibliography (`retroui/citations`) and a book
as a flipbook web page (`retroui/flipbook`) are made from a few lines.
`retroui/photowidgets` shows
a document (zoom 1:16 to 16:1, rulers, marching ants; drawn from smaller
copies when zoomed out) and has the editor's controls: the color picker,
the curves and levels editors, brush and swatch grids, layer rows.

All of it runs on every core (`retroui/parallel`): a 24 megapixel photo
opens, blurs, sharpens and develops in about a second.

![examples/photo.nim: Retro Atelier, an elliptical selection colorized with Hue/Saturation](docs/photo.png)

```nim
import retroui/[photo, photopaint, photofx, photodevelop]
let d = openImage("cat.png")
d.setSelection(d.ellipseMask(80, 40, 360, 280))
d.feather(8)
d.beginStep("Hue/Saturation")                    # one undo step
d.applyFilter(0, hueSaturation(40, 25, 0, colorize = true))
d.endStep()
d.saveFlat("cat-sepia.jpg", "jpg", 90)

# a dull photo made right: Auto, then a little more of everything
let p = openImage("beach.jpg")
var s = autoDevelop(Img(w: p.w, h: p.h, px: p.layer.px))
s.clarity = 20
s.dehaze = 10
p.applyFilter(developMargin(s), develop(s))
```

`examples/photo.nim` is **Retro Atelier 5.20.0** (Retro Photo until 5.0: its modules, documents and package id keep that name), a studio for
pictures, drawings and pages in the manner of the programs of 1994: the toolbox, the tabbed floating palettes (Brushes
and Options; Picker, Swatches and Scratch; Layers, Channels and Paths;
Info; Commands; Navigator, History and Actions; Properties), an options
bar, document windows, every menu of the time and its dialogs -- and
what a photo editor has since: layer groups, Smart Objects and Smart
Filters, Warp and Puppet Warp, the Blur Gallery, Select and Mask,
Content-Aware tools, Photomerge, Merge to HDR, Sky Replacement, actions
and Batch, color profiles, raw photos (DNG), saving in the background.
Since 3.6: documents in tabs, the status bar of today's image editors,
Preferences in pages, today's keys (or 1994's, or your
own), brush presets in folders with Brush Settings and tips from 1 to
5000 pixels, the standard preset files (.aco, .ase, .acv, .alv, .grd,
.pat, .abr), 16 bits a channel, autosave and recovery, recent files and
workspaces. Since 3.7: the canvas and the window drawn by the GPU when
there is one, the transform box on the Move tool (type stays
type), held keys (Space, Ctrl, Alt), Place Into (a picture inside type or
a frame), gradient masks, the Type Mask tool, Remove Background, the Object
Finder, Refine Hair, CMYK/Lab/Bitmap images from New, Color Settings and
Color Libraries (.acb books). Since 3.8: today's toolbar (one column,
grouped tools that open when held, Shift+letter to go through a group, Edit
> Toolbar), the Polygonal Lasso, and big photos that move, transform and
adjust live (the view made from the layers at its own size while dragging).
Since 4.0: the Perspective Crop, Background Eraser, Color Replacement,
Freeform and Curvature pens, Star and Spiral shapes; Illustrator's path
operations (Merge Shape Components, Offset Path, Outline Stroke, Simplify);
Neural Filters; Save Adobe PDF for the web, print or a press (up to 3500
ppi, CMYK, marks and bleed, type and shapes as outlines) and PDF
Presentation; PDF, Illustrator, PostScript and EPS files opened; Arabic set
on the canvas with kashida; Get Google Fonts; documents that come back at
the next start. Since 4.1: a faster engine (composite, open and save about
twice as fast), panels docked as in today's editors (`retroui/dock`), documents
as tabs filling the workspace (windows of their own, MDI, as an option), a
status bar under each picture, Adjustment Presets, Clarity, Dehaze and
Grain, Layer Cleanup, Harmonize, Colorize, Content-Aware Expand, artboards
(since 5.17.2 as the drawing program has them: pages of the canvas the
document keeps, not layers -- the artwork goes with the one it is on;
the Artboard tool's handles, Alt+drag for a copy, Window > Artboards,
Rearrange All, Artboard Options' presets and marks; since 5.18 as pages:
`<#>` their numbers, facing pages in spreads, placed beside, over or under
one another and snapped, the artwork moved between them, page numbers,
PDF and print as pages, spreads or the whole canvas; diagrams -- a family tree, a tree of
dots, a timeline, a numbered list, a note, a title -- typed in two languages and placed as shapes
and type, and File > New Carousel's bilingual slides with their page numbers; type measured in
points at the document's resolution, as the photo program does), the Frame tool, the Triangle, the Magnetic Lasso, Dynamic Text, RTL/LTR and
kashida lengths, and the selection tools as today's (a drag inside moves
the outline). Since 4.2: the Filter Gallery (30 filters) with Oil Paint, Lighting
Effects, Fibers, Displace and Smart Sharpen (`retroui/photoartistic`), 109
custom shapes in 12 sets with Live Shape properties, the Slice, Note and
Count tools, and the toolbar docked at the left with the panels' header. Since 4.3:
32 Bits/Channel (HDR: Radiance and PFM files, HDR Toning), press-ready PDF
(PDF/X, printer's marks, bleed, type kept as editable text), Arabic
justified by the scribes' kashida rules with the tashkeel kept, text in
columns and flowing between boxes. Since 4.4: 16 bits a channel kept through filters,
adjustments, transforms and the composite; CMYK by any ICC profile; OpenType shaping
(FreeSerif built in), variable fonts, the OpenType, Character Styles and Paragraph Styles
panels; editable type and Smart Objects in PSD, layered TIFF; WebP, OpenEXR, camera
raw (NEF, ARW, CR2, ORF, RW2, PEF, RAF), HEIC/AVIF, SVG export; the Timeline (frame
animation, animated GIF and WebP); Rotate View, the Art History Brush, Vanishing Point;
scripts (File > Scripts); a pen's pressure and tilt; filters on the GPU; the interface
in Arabic, right to left. Since 4.5: File > New with presets and 23 templates, the
Assets window (free photos, icons, SVG, textures from open sources; the Retro Atelier
Library of brushes, patterns, gradients, styles and designs), Quick Actions, Share,
Image Processor, Contact Sheet, Crop and Straighten Photos, Match Color, Focus Area,
Before & After, QR codes, JPEG XL, SVG, CR3, layers composited on the GPU (the
Timeline and video left to the toolkit: `photoanim`, `media`). Since 4.6: pictures too
big to edit whole open as a smaller copy or a part of them (read a band at a time),
JPEG XL written lossy too, Pexels and Unsplash in the Assets window. Since 4.8: the Move
tool as today's editors have it (handles that light up and take the pointer from further away, the
pointer showing what a drag does, a double-click on type to edit it, the layers under the
pointer on a right click, Auto-Select by Layer or Group), Smart Guides, the Selection
Brush, the Adjustment Brush and Content-Aware Tracing (`retroui/edgetrace`), floating
images kept on top, the panels' side sized from its edge. Since 4.9: lines with arrowheads and other
ends that stay lines (their ends dragged with the Move tool), Image Size in pixels, percent, inches,
centimeters, millimeters, points or picas with a link for the proportions, Esc letting go of what is
under way, File > Save as PDF. Since 4.11: SVG as a format of its own -- an .svg opens as
layers (its shapes as shape layers, its text as type that can be typed in, in its fonts, sizes,
colours and lines, along a path too; its pictures as layers of pixels; its named groups as
groups), File > New SVG Drawing starts one, File > Save writes it back (and Save As, Export As
and Save as PDF make a picture or a PDF of it, the vectors and the type kept in the PDF), and
what an SVG does not hold is said when it is saved. Since 4.12: the rest of SVG -- filters (a
plain shadow the layer's Drop Shadow, any other drawn as pixels), patterns as pattern fills,
masks and clip paths as layer masks, blending modes, groups with their opacity, hidden layers;
type with its outline (a Stroke; alone, with Fill at 0), its gradient, running down, each
letter where the file puts it; every layer effect, blending mode and adjustment layer kept in
the saved SVG for Retro Atelier to open again; File > Export > SVG, Type as Outlines. `examples/magazine.nim` makes a three-page
magazine with the engine, tool by tool.

Since 5.0 it lays out too: **File > New Book** makes a document of pages in one window -- single
or facing, bound on the left or (Arabic) on the right, with margins and columns, **master
pages**, **page numbers** (Layout > Page Numbers > Insert Page Number: digits, Arabic-Indic,
Roman, letters, abjad), text that **goes on from page to page** (Flow Onto the Next Page;
Autoflow adds the pages a long text needs) and **keeps out of pictures** (Window > Text Wrap, a
panel that applies as you change it: round a layer's box -- a placed picture's turned or slanted
box as it is --, round its shape (traced from its pixels or its edges, a threshold and an inset,
or a path you edit point by point: Edit as a Path), under it, or on in the next column -- the text
flowing round it while you drag it, its boundary outlined, its offsets dragged by their handles; its offsets on each side
in the rulers' unit; on both sides, one, the side with more room, toward or away from the spine;
the text inside it instead; the shortest piece of a line set beside an object, so no word is left
alone there; kept in Object Styles and in IDML; a shape drawn with the Pen at Opacity 0 is a
wrap of any outline). The **Pages** panel turns, adds, copies and removes pages; the book
is one file (.rpb) and one PDF, type as type -- all its pages, a range, or as spreads (File > Save as
PDF). A picture goes **into a frame** with File > Place Into Frame, with File > Place when a photo
placeholder is picked (the templates' frames are; a double-click or a tap does it too), and the
picked layers with Layer > Put Inside. Type, a shape or a placed picture drawn out
past the spine **goes on, on the facing page** (one object on both pages). **Window > Workspace** sets the panels and tools
out for Photo, Drawing or Layout. Arabic is set finer: the room between words, the tashkeel in
a colour of its own, raised or hidden, **lists** (Paragraph > List: bullets of any shape, numbers
in digits, Arabic-Indic, Roman, letters or abjad) and **Type > Word Shapes** -- the font's other shapes of
the word selected, each drawn, a click to have it. **Drop caps** (Paragraph: so many lines,
so many letters) and a **baseline grid** (Document Setup; Paragraph > Align to baseline grid)
set a page as a magazine is set, and boxes snap to a page's margins, columns and grid. **File >
New Book** and **New Drawing (SVG)** open with presets and templates by kind: a novel, an Arabic
book, a magazine, infographic cards; a logo, a poster, a business card, an app icon.
**Image > Image Trace** makes a picture vector shapes (presets, a preview, Save as SVG), **Type
> Convert to Shape** makes type shapes, and **Make Blend** puts the shapes between two (their
steps and colors eased apart). **Type > Insert Table** sets a text box as a table (nine themes,
header rows, stripes, lines, padding, widths; Tab goes from cell to cell); **Layout > Insert
Chart** and **Insert Map** place charts (columns to radar, nine themes) and maps (ten regions,
three projections, seven themes) as shapes and type, made again by **Edit Chart or Map**.
Character gives **Arabic and Latin each a font** of its own (style, size, raise, color,
tracking). **Layer > More Shapes** has twenty shapes that keep their settings (**Shape
Options**); **Layer > Fitting** fits a picture to the shape or type it is clipped to; **Path
Operations > Shape Builder** joins and takes away regions, **Freeform Gradient** puts colors at
points. **Layout** also has **Photo Grid**, **Resize for** (a design at many sizes), **Brand
Kit**, **Recolor Design**, **Check Document**, **Export** (PDF, JPEG or PNG; pages or spreads;
a range) and **Save Book as IDML**; an .idml opens as a book, and Save As writes .ai. **Type >
Text Effects** has eight looks. Since 5.3 a page is set as the layout program sets it:
**footnotes and endnotes**, a **table of contents** and an **index** (Layout; dots to their page
numbers), **tab stops** (Window > Tabs: left, right, centre, on a decimal point, with leaders; mirrored
for Arabic; Shift+Tab a Right Indent Tab), **tables with real cells** (Type > Table: cells merged,
several paragraphs in one, each cell's fill, sides, inset, vertical place and turned text; rows at least
or exactly so tall; header and footer rows repeated in each box a long table goes on into; Table and Cell
Styles; right to left; in IDML), English
**hyphenation**, objects **anchored to text**, **Edit > Find/Change** (words or GREP patterns, in
a text, the page or the book) and the **Story Editor**, **Layout > Data Merge** (a design and a
CSV: a page a row), and text frames as there: text that does not fit is overset, **Type > Text
Frame Options** sizes a box to its text (**Auto-Size**), and a box picked shows its **in and out
ports** -- click the out port, then another box (or where there is none), and the text goes on
there; a threaded port, then the box at the other end, breaks the thread. **View > Perspective
Grid** draws one or two vanishing points with their walls and floor: the Shape tools draw on the
plane picked in its widget, and **Layer > Perspective > Attach to Active Plane** lays a shape or
what is painted on it. **Path Operations > Apply Brush to Path** draws a path with artwork (Art,
Pattern, Scatter) and **Gradient Mesh** bends colors over a grid; the Character panel has
**Ligatures** and Type has **OpenType**. Since 5.4 the three programs stand side by side: the
photo program's **Average, Box, Shape, Smart and Lens Blur**, the Filter Gallery's Fresco, Neon
Glow, Glass, Chalk & Charcoal, Glowing Edges and the rest, the **Light** adjustment layer,
**Pattern Overlay**, **Matting**, **Pattern Preview** and the **Pixel Grid**; the drawing
program's tools in the toolbar's Vector group (Group Selection, the Magic Wand and Lasso for
shapes, the **Paintbrush** with calligraphic and art brushes, the **Blob Brush**, Smooth, Path
Eraser, Join, Eraser, Scissors, Knife, the **Width** tool, Arc, grids, Flare, **Mesh**,
Perspective Selection), the **Appearance** panel's fills and strokes and live **Distort &
Transform**, **Warp** and **Repeat**; and the layout program's text -- the **Paragraph
Composer**, **Justification**, **Keep Options**, **Span Columns**, Balance Columns, Inset
Spacing and Vertical Justification, each paragraph in a format of its own, **Next Style**,
**nested and GREP styles**, **Object Styles**, **Check Spelling** and Dynamic Spelling (the
phone's own checker on Android and iOS), **text
variables**, **hyperlinks and cross-references**, **bookmarks**, **Place Linked**, the **Links**
panel and **File > Package**; nested line styles, type on a perspective plane, **Graphic
Styles**, Round Corners and Scribble, **Replace Spine**, the **Shape Builder tool**, artboard
options, **Gradient Feather**, tangent and perpendicular Smart Guides, layers renamed by what
they hold, Data Merge into files, **Roman Hanging Punctuation** and **Optical Margin
Alignment**, hyphenation in English, French, German, Spanish, Italian, Portuguese and Dutch,
**Find/Change** for glyphs and objects with saved queries, masters based on masters, the
**Hijri date** and dates in Arabic as text variables, and Check Document's Arabic checks. Since
5.6 it prints and publishes as the layout program does -- **Separations Preview**, **Overprint
Preview**, spot inks and the **Ink Manager**, a **tagged PDF** with each picture's alt text, PDF
**forms, buttons and page transitions**, **EPUB** and **Publish as Web Page** -- with **Flex
Layout**, paragraph shading and borders, **conditional text**, **track changes** and notes, and
**equations**; it has the drawing program's **Global Edit**, **Envelope Distort**, **Live
Paint**, **Intertwine** and **Pattern Options**, the photo program's **Relight** (its lights
dragged on the image, no AI), **Remove with its shadow**, **Upscale** and each layer's size, and
the quick-design programs' **Mockups**, **Styles** and font pairs, **Tidy Up**, **Lift
Subject**, templates with photo placeholders and an **AI service of your own** that runs the
app's commands (shown first, nothing sent before you set one) -- since 5.10 also **the device's
own model**, offline, and **Shorten to Fit** for overset text; since 5.11 **models trained for
pictures** on the device -- U-2-Net for Select Subject and Remove Background, Depth Anything for
Depth Blur, Lens Blur and Relight, PaddleOCR for **Text in Picture** (Arabic too). Since 5.7 **several layers
picked** are shown as each program shows them -- a photo: one box with handles round them all;
a drawing: each object's outline in its layer's color with its anchor points; a page: each
frame's edge -- and transformed, deleted, duplicated and set together (each as what it is:
`retroui/photowarp`'s `LayerShot`, `shotsOf`, `carryShots`, `putDownShots`); a long press
picks them by touch; layers have the drawing and layout programs' colors (`Layer.label`,
`LayerColors`, kept in PSD). The
layers are mixed, blurred and resized four or eight pixels at a time (`retroui/simd`, AVX2
where the processor has it), the layers under the one painted on kept mixed (painting over nine
layers six times sooner), idle layers kept small in memory; the kit draws the screen, opens
JPEGs and saves PNGs eight or sixteen pixels at a time (`retroui/simdkit`: a JPEG opened 1.6
times sooner, a PNG saved 1.4 times sooner, the same bytes). The engine for all of it is the
kit's (`retroui/photobook`, `retroui/textengine`, `retroui/imagetrace`, `retroui/photovector`,
`retroui/layouttemplates`, `retroui/infographics`, `retroui/liveshapes`, `retroui/idml`,
`retroui/preflight`, `retroui/booklists`, `retroui/hyphenate`, `retroui/textsearch` (its
Arabic folding in `retroui/textfold`),
`retroui/datamerge`, `retroui/perspectivegrid`, `retroui/pathbrush`, `retroui/photoblurs`,
`retroui/pathtools`, `retroui/liveeffects`, `retroui/hijri`, `retroui/simd`, `retroui/inks`,
`retroui/photoseps`, `retroui/mathtype`, `retroui/flexlayout`, `retroui/publish`,
`retroui/photopublish`, `retroui/vectormake`, `retroui/photorelight`, `retroui/mockups`,
`retroui/designstyles`, `retroui/aiconnect`, `retroui/quran`, `retroui/geopatterns`,
`retroui/proctexture`, `retroui/lorem`, `retroui/photomore`, `retroui/diagrams`, `retroui/photolooks`,
`retroui/photorender`, `retroui/vectorplus`, `retroui/arrowtool`, `retroui/calendarmaker`, `retroui/citations`,
`retroui/flipbook`, `retroui/peres`, `retroui/pshost`, `retroui/gmicbridge`, `retroui/otherpresets`), for any app. From today's photo,
drawing and layout programs (Retro Atelier 5.16, `retroui/photomore`): Shake Reduction
(`estimateShake`: the shake found from the picture's cepstrum; `shakeReduction`: taken out by
Richardson-Lucy along it), Adaptive Wide Angle, Bilateral Blur, Multi Band Sharpen, Texture Detail,
Ambient Occlusion, Glitch, Flame, Tree, Picture Frame, Color Grading and Split Toning as
adjustment layers with numbers (`paramAdjust`), Channel Inversion, Mixed Light Correction, Tone
Compression and Stretch, SDR to HDR (`sdrToHdrDeep`), masks from a range of lightness or hues
(`luminosityMask`, `hueRangeMask`, `compoundMask`), stars stacked (`astroStack`, lined up by
`phaseShift`; `removeGradient`), 360 views (`equirectView`, `equirectApply`) and a relief as a
mesh (`heightfieldMesh`); letters turned one by one (`CharStyle.rotation`), Type on a Path's
effects (`TextData.pathEffect`), Area Type's frame (`WrapOptions.frameOf`), ten more live shapes
and the Scatter chart. From the Affinity apps (Retro Atelier
5.15): Procedural Texture (formulas per channel with noise, cells and waves, twelve presets),
G2 curves (`smoothCurvature`), a freeform gradient spread by diffusion (`ShapePaint.diffuse`),
Constraints for what is on an artboard (`Layer.pins`, `pinnedBox`), Symbols kept alike
(`makeSymbol`, `insertSymbol`, `keepSymbols`) and an isometric grid (`isometric`):

```nim
import retroui/[photo, photopdf, textengine]
let d = newDoc(800, 1000, 0xFFFFFFFF'u32)
var t = newText("Results\nThe year in numbers ...\nSee page <ref:results>.", defaultStyle())
t.boxW = 600; t.boxH = 800; t.columns = 2
var head = t.para
head.spanAll = true                                             # across both columns
head.keepWithNext = 2                                           # never alone at a column's foot
head.styleName = "Heading"
t.setParaFmt(0, 0, head)                                        # this paragraph only
t.changeParas(8, 8, proc (p: var ParaStyle) =                  # justified, the whole paragraph weighed
  p.align = justifyLeft
  p.composer = cpParagraph)
t.restyle(0, 7, proc (s: var CharStyle) = s.link = "=results")  # a destination
t.vjust = vjCenter                                              # up and down in the box
let L = d.addTextLayer(t)
d.objectStyles.add objectStyleOf(L, "Report box")               # an Object Style from its look
d.bookmarks.add DocBookmark(title: "Results", dest: "results")  # the PDF's outline
d.savePdf("report.pdf", pdfPreset(ppPrint))                     # links and bookmarks in it
```

```nim
import retroui/[photo, photobook, photopdf, textengine]
let b = newBook(bookSetup(148, 210, dpi = 150, facing = true))    # A5, facing pages
let m = b.addMaster("A")
var folio = newText("<#>", defaultStyle(), 0, 0)                  # the page's number
discard b.masterDoc(m, psRight).addTextLayer(folio)
b.setMaster(0, m.id)
let d = b.doc(0)                                                  # a page: a document
let story = d.addTextLayer(b.boxed(newText(longText), 0))         # in its margins
let picture = d.addLayer("Picture")                               # ... paint on it, then:
picture.wrap = 2                                                  # text keeps out of its shape
d.rewrap()
echo b.autoflow(0, story), " pages added"                         # until all of it is set
discard b.syncSpread(1)                                           # what reaches past the spine: on the facing page too
b.saveBook("novel.rpb")
b.saveBookPdf("novel.pdf", pdfPreset(ppPress))
b.close()
```

```nim
import retroui/[photo, photoshapes, photovector, imagetrace, textengine]
let r = traceImage(pic.px, pic.w, pic.h, tracePreset(tp6Colors))  # a picture as vector shapes
for s in r.shapes: discard d.addShapeLayer(ShapeData(path: s.path, fill: solidPaint(s.color)))
writeFile("traced.svg", tracedSvg(r))
for s in textShapes(title.text): discard d.addShapeLayer(s)       # type made shapes
for s in blendShapes(a.shape, b.shape, colorSteps(a.shape, b.shape)): discard d.addShapeLayer(s)
var t = newText(story, defaultStyle(), 40, 40)
t.boxW = 400; t.boxH = 600
t.para.dropLines = 3                                               # a drop cap three lines tall
t.gridStep = 14; t.gridStart = 40                                  # its lines on a baseline grid
```

```nim
import retroui/[photo, photoshapes, photobook, textengine, infographics, liveshapes, idml, preflight, svgimport, diagrams]
var t = newText("Name\tQ1\tQ2\nNorth\t120\t140\nSouth\t90\t95", defaultStyle(), 40, 40)
t.boxW = 500; t.boxH = 200
t.table = tableTheme("Striped Blue")                               # a table: rows, tabs between cells
discard t.sortTable(1, descending = true)                          # its body by the second column
t.splitCell(0, 0, across = false)                                  # a cell split in two, side by side
t.spans[0].style.arabicFont = ScriptFont(family: "Amiri", scale: 1.1)   # Arabic in a font of its own
discard d.addTextLayer(t)
let (labels, series) = chartData("Name,Q1,Q2\nNorth,120,140\nSouth,90,95")
let c = ChartSpec(kind: ckColumn, title: "Sales", labels: labels, series: series, theme: "Ocean",
                  w: 1800, h: 1200)                                # its text as big as it: chartTextSizes(c)
discard d.placeSvg(chartSvg(c), rect(40, 300, 600, 400))          # shapes and type layers
let m = MapSpec(region: "Gulf", theme: "Sand", projection: "Mercator", values: mapValues("OM, 5\nQA, 3"))
discard d.placeSvg(mapSvg(m), rect(40, 750, 600, 400))
discard d.addShapeLayer(ShapeData(path: liveShapePath(defaultParams(lsStar), 0, 0, 200, 200)))
var tree = defaultDiagram(dkTree)                                  # retroui/diagrams: a family tree...
tree.data = "الآرامية | Aramaic\n  * النبطية | Nabataean\n    * العربية | Arabic\n  ~ السريانية | Syriac"
discard d.placeDiagram(tree, rect(40, 1200, 900, 0))               # ... boxes, lines and type in a group
let slides = newCarousel(defaultCarousel())                        # 8 bilingual slides, "٣ / ٨" on each
discard b.exportBook("book.pdf", BookExport(kind: exPdf, pages: "1-4", spreads: true))
b.saveBookIdml("book.idml")                                        # for the page layout program
for it in b.preflight(300): echo it.page + 1, ": ", it.message    # Check Document
```

```nim
import retroui/[photo, photobook, photoshapes, textengine, booklists, textsearch, datamerge, charts, perspectivegrid, pathbrush]
var t = b.boxed(newText(story, defaultStyle()), 1)
t.insertNote(120, "Where the number came from.")                  # a footnote at the box's foot
t.para.hyphenate = true                                            # words broken at a line's end ...
t.spans[0].style.lang = "fr"                                       # ... in French (de, es, it, pt, nl too)
t.para.hyphWord = 7                                                # ... only words of 7 letters or more
t.para.hyphLimit = 2                                               # ... no more than 2 lines in a row
t.para.ruleBelow = ParaRule(on: true, weight: 2, offset: 6)       # a line under the paragraph
t.opticalMargin = true                                             # punctuation hung out of the edges
t.autoSize = asHeight                                              # the box as tall as its text
let s = d.addTextLayer(t)
discard d.threadText(s, d.addTextLayer(nextBox))                   # what does not fit goes on there
discard b.threadPages(1, s, 4, laterBox)                           # ... or on another page
discard d.addTextLayer(tocText(b.tocEntries(@["Chapter"]), "Contents", defaultStyle(), 400))
discard d.addTextLayer(indexText(b.indexEntries(@["Muscat", "Sohar"]), "Index", defaultStyle(), 400))
echo t.changeIn("(\\d+) km", "$1 kilometres", patterns = true), " changed"   # GREP
let card = merged(design, readCsv("people.csv"), row = 0, pictures = loadIt)   # Data Merge
discard design.exportRows(readCsv("people.csv"), "cards", "png", column = "Name") # a PNG a row
discard d.addTextLayer(newText("<hijri> -- <date:ar>", defaultStyle()))          # ٧ جمادى الآخرة ١٤٤٨ هـ
let g = defaultGrid(d.w, d.h)                                      # two vanishing points
var sh = d.current.shape
sh.path = sh.path.ontoPlane(g, ppLeft)                             # laid on the left wall
d.setShape(d.current, sh)
let rope = brushedPath(line, builtinBrush("Chain", width = 16))    # a path drawn with artwork
discard d.addShapeLayer(ShapeData(path: rope, fill: solidPaint(ink)))
```

```nim
import retroui/[photo, photoshapes, photopdf, textengine, inks, mathtype, publish, photopublish, vectormake, photorelight, mockups, designstyles]
d.spotInks.add spotInk("Gold", 0xFFD4AF37'u32)                   # a spot ink: a plate of its own
var gold = solidPaint(0xFFD4AF37'u32)
gold.spot = "Gold"
let logo = d.addShapeLayer(ShapeData(path: rectPath(40, 40, 240, 120), fill: gold))
logo.attrs.alt = "The company's logo"                              # for screen readers
var o = pdfPreset(ppPress)
o.tagged = true                                                    # its parts in reading order
d.savePdf("card.pdf", o)
var t = d.current.text
t.track = true
t.trackedInsert(5, " new", t.styleAt(5), "Sultan")                 # kept as a change, by who
t.acceptChanges()
d.setText(d.current, t)
let m = setMath("x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}", 48)  # an equation: shapes
writeFile("book.epub", epubOf(pubDocOf(@[d])))                     # an e-book
publishSite(pubDocOf(@[d]), "site")                                # a web page that fits a phone
d.updateComposite()
let mug = makeMockup(mkMug, d.compCopy, d.w, d.h)                  # the design on a mug
discard d.applyStyle(builtInStyles()[0])                           # a palette and a font pair
d.upscaleDoc(2)                                                    # twice as big, its edges sharp
```

```nim
import retroui/[adobefiles, photobrushes]
let swatches = readAco(readFile("Pastels.aco"))         # (name, color) pairs
writeFile("Pastels.ase", writeAse(swatches))
let curves = readAcv(readFile("Contrast.acv"))           # a curve a channel
let presets = defaultPresets()                           # 32 brushes in 4 folders
let pic = strokePreview(presets[0], 200, 40)             # as the Brushes palette shows it
```

```nim
import retroui/[photo, photomerge, rawphoto, iccprofile]
let pano = photomerge(@[left, middle, right], amPerspective)   # layers and their blending masks
let hdr = exposureFusion(@[dark, normal, bright])
let raw = readDng(readFile("IMG_0042.dng"))                  # light, white balanced
let img = developRaw(raw, Develop(exposure: 50))             # +0.5 stop, before 8 bits
var px = img.px
convertPixels(px, displayP3Profile(), srgbProfile())
```

```nim
import retroui/[photo, photofiles, photosvg, svgimport]
let d = openPicture("poster.svg")              # layers: shapes, type, pictures, groups, masks, shadows
for L in d.layers:
  if L.isText: echo L.name, ": ", L.text.plainText
writeFile("poster-2.svg", d.svgOf())           # and back: paths, text, pictures, groups, masks, filters
writeFile("poster-print.svg", d.svgOf(outlines = true))      # the type as paths: no fonts needed
echo d.svgOwn                                  # kept for Retro Atelier alone (a bevel, an adjustment layer...)
echo d.svgLosses                               # what the SVG does not hold at all
let thumb = rasterizeSvg(readFile("poster.svg"), 256, 256)   # or just a picture of it: filters, patterns, text
```

```nim
import retroui/[webp, gifanim, exr, core, lang_ar]
var frames: seq[tuple[px: seq[uint32]; delayMs: int]]
for (bmp, ms) in decodeWebpFrames(readFile("spin.webp")): frames.add (bmp.px, ms)
writeFile("spin.gif", encodeGifFrames(240, 240, frames))      # an animated GIF
let light = readExr(readFile("sky.exr"))                      # floats, brighter than white
setUiLanguage("ar", @toolkitArabic)                           # the toolkit in Arabic, right to left
```

### Following a tutorial

Retro Atelier 4.9 is laid out as today's image editors are, so their tutorials
work step by step, in a 1994 window: the menus have today's names and
places (Image > Adjustments > Curves, Edit > Free Transform, Edit >
Transform > Flip Horizontal, Layer > New > Layer, Select > Modify > Feather,
Filter > Camera Raw Filter, View > Show > Grid), the panels are in Window A
to Z (Adjustments, Brushes, Channels, Character, Clone Source, Color,
Glyphs, Gradients, Histogram, History, Info, Layer Comps, Layers, Navigator,
Paragraph, Paths, Patterns, Properties, Shapes, Styles, Swatches, Tool
Presets), the tools have their names and letters (the Ruler and Straighten
Layer, the Color Sampler, the Magic Eraser among them), the keys are
today's (Ctrl+T, Ctrl+J, Ctrl+Shift+N, Shift+F6, Ctrl+Alt+F...), and Free
Transform keeps the proportions as it has since 2019. **Edit > Search**
(Ctrl+F) finds any command, panel or tool by name; the **Contextual Task
Bar** under the image offers the next steps. With the Retro Atelier 1994 key
set (Preferences > Tools) the menus are 1994's.

On a phone held upright Retro Atelier 4.10 is laid out for one hand: the
picture fills the screen between a bar at the top (the menus behind one
button, Undo, Redo, Open, Save, the pictures open) and the tools in rows
at the bottom (held, a group's other tools); Layers, Options, Color,
Adjust, Brushes and History slide up under the picture, two fingers zoom
and move it, and a picture shared from another app opens in it ("Edit in
Retro Atelier"). A tablet, or the phone turned, keeps the desktop's
workspace. The kit's menu bar goes onto a second row when its menus do
not fit in one.

![Retro Atelier 3.9: Histogram, Adjustments, Styles and Layer Comps panels, the Contextual Task Bar](docs/photo-cc.png)

## Web and HTML

```nim
let ev = htmlView(readFile("help/index.html"), baseDir = "help")   # framed, scrolls
if ev.link.len > 0: openLink(ev.link)          # a web, mail, phone or map link: never a script
htmlBlock "<b>Bold</b> and <span style='color:red'>red</span> in a card"
let w = webView("https://nim-lang.org", key = "docs", engine = weSystem)  # the system's browser
if button("Back"): webGoBack("docs")
for m in w.messages: echo "the page says ", m     # retro.post(text) in its scripts
```

`htmlView` shows a safe subset of HTML — headings, paragraphs, bold,
italic, underline, strike, code, marked and coloured text, links, lists,
quotes, preformatted text, tables, pictures next to the page, definition
lists — read by a forgiving parser and styled by its CSS: style sheets,
`style` attributes and the old attributes, with floats, nested tables,
flexible boxes (`display: flex`: rows and columns, wrapped, `flex-grow`,
`justify-content`, `align-items`, `gap`), grids
(`grid-template-columns`: pixels, `fr`, `repeat`, `minmax`, `auto-fill`;
`grid-template-rows`; `grid-template-areas` and `grid-area`;
`grid-column` and `grid-row` by lines or `span`) and positioned boxes
(`position: relative`, `absolute`, `fixed`, with `top`, `right`,
`bottom`, `left`, `inset`). Scripts, frames and forms are left out, so no
page can run code or reach the network. `htmlToMarkdown` converts a page.

`webView` is a web page, shown by one of two engines:

- **The system's** (`engine = weSystem`, or `RETRO_WEB=system` for every
  view; the default in an Android app): the browser the system already has,
  placed over the widget — WebView2 on Windows 10 and 11, WKWebView on
  macOS and iOS, WebKitGTK on Linux and BSD (`libwebkit2gtk-4.1`, or 4.0,
  when it is installed), Android's WebView. Nothing is linked: it is loaded
  when the first page is shown, and without it the kit's engine stands in.
  Scripts, forms and video work; links are followed in it, with
  `webGoBack`, `webGoForward`, `webReload`, `webStop` and `webClose`.
  `webView(inFrame = true)` (0.99.19) draws its page in the app's frame:
  WebKitGTK renders it off the screen (any X server, not only the X11
  driver's window), Android 8 and later copy it from under the app's
  picture, and the kit draws the pictures as its own -- glass over it, a
  panel that scrolls it, an animation that moves it -- and gives it the
  presses, the wheel and the typing over it.
- **The kit's own** (`weKit`, and the default on desktops): local pages
  (`file://`, paths, `html:` text) drawn with `htmlView`, and pages on the
  web get a button that opens them in the browser.

**Retro DNS** (`examples/retrodns.nim`, `nimble dns`) changes the DNS
server of a phone or a computer: Android's with a VPN of its own Java
(`--java`), a computer's as its administrator (`retroui/admin`), a Mac's,
an iPhone's and an iPad's with a profile of encrypted DNS
([the examples](examples/README.md#retro-dns)); on Android a tile in the
quick settings and a widget on the home screen turn it on and off, and a
graph shows each server's speed over its last tests. Where a network
blocks encrypted DNS by the server's name, the VPN sends its TLS hello in
pieces (or connects by address with no name); it goes on to another server
when one stops answering, says why each lookup failed, and keeps a block
list of names answered on the phone (`!name` an exception). Since 1.6 a
phone in the Glass or Gloss look gets a phone app's design: a tab
bar (DNS, Servers, Favourites, More), a navigation bar, pages that slide
in, the servers in rows in groups with a switch for the VPN -- in Gloss,
the look its APK starts in, as phone apps were drawn in 2012. On a tablet
the sections are a list down the left, the page of the one picked beside
it. Since 1.9 its DNS page opens with the state -- Protected or not, where
the lookups go, the VPN's numbers -- and a big Connect; Encryption
(Automatic, HTTPS, TLS), the fastest servers from here numbered, a server
held for Connect, Test, Favourite and Copy, the phone's lookups in Activity
(one held to block it), Favourites in your order.

**Retro Music** (`examples/music.nim`, `nimble music`) plays your own
music -- the songs on the phone or the computer by songs, albums (Cover Flow
on its side), artists and genres, your playlists and lists made by
themselves, Up Next, shuffle and repeat, an equalizer of 10 bands, songs at
one loudness, a sleep timer, on in the background with the lock screen's
controls (`retroui/audiotags`, `audioPlayer`) -- and Spotify and YouTube
through their own services: Spotify's Web API (search, your
playlists and liked songs) with your own developer app, playback on your
Spotify apps and speakers through Spotify Connect (Premium) with Retro
Music as their remote and screen; your YouTube Music -- your playlists and
the songs you like, signed in with Google, and its search -- through the
YouTube Data API, played in the app in YouTube's own player; lyrics from
LrcLib, timed to the song. A tab bar, a mini player and pages on a phone;
on a tablet or a computer the sections down the left, the page beside
them; in Gloss, with a step-by-step guide in its Settings to connect
Spotify and YouTube ([the examples](examples/README.md#retro-music)). Since
2.1 it has TV: the free channels of the world by country with their logos
(the Free-TV list, fetched when it is opened), played in the app, their
sound going on in the background when you leave them; and Sign In with
Google in one tap when it is built with its own Google client. A music video
on the device plays with its picture on Now Playing (its sound on when you
leave it), and a song with no cover gets artwork made from it -- its album's
colors, waves of sound, a record's grooves or a meter's bars, its title
written on it -- on Now Playing, on Home's shelf of albums and on an album's
page (`cardShelf(art = ...)` draws a card's own picture).

**Retro Tasks** (`examples/tasks.nim`, `nimble tasks`) is a whole phone
app: tasks in lists, ticked off with a round check and put in order, each
with its day and time on wheels, a reminder (the phone's notification, also
with the app closed), a flag and a priority; Today, Upcoming, Flagged and
Completed; notes; a search -- its lists beside the page chosen on a
tablet -- [lesson 17](tutorials/17-whole-app/) builds it step by step.

**Retro Navigator** (`examples/navigator.nim`, `nimble navigator`) is a
whole browser made this way: a 1995 window around the system's engine,
with tabs, ads and trackers kept off the pages before they are fetched,
pages in 1995's look, the window's own scroll bars, secure connections,
videos full screen, screenshots marked up, and links loaded ahead
([the examples](examples/README.md#retro-navigator)).

![Retro Navigator: its welcome page, the look switch on the tool bar, the Location box](docs/examples/navigator.png)

The app's pages can call the app's procs, typed both ways
(`retroui/webbind`, as Tauri's and MyGo's bound functions):

```nim
import retroui, retroui/webbind
type Note = object
  title, text: string
var notes: seq[Note]
proc addNote(n: Note): int =
  ## Keeps a note; how many there are.
  notes.add n
  notes.len
webBind addNote                               # the page: await retro.call("addNote", {title, text})
writeFile("web/app.ts", webClientTs())       # its TypeScript: app.addNote(n): Promise<number>
webEmit("ui", "saved", %*{"count": notes.len})   # the page: retro.on("saved", f)
```

Arguments and answers go as JSON (`std/jsonutils`); a proc that raises
rejects the page's promise with an Error named "CallError"; a proc that
takes a `WebCall` answers later, or streams values (`send`, `finish`:
`retro.stream` in the page). Only the app's own pages may call -- its
HTML, a file, `webAppUrl` -- and the sites `webTrust` names; never a frame
of another site.

The system's engine talks to your app both ways, as Qt's web view does with
its web channel, without a bridge object to set up:

```nim
var ask = 0                                  # (beside your other state)

# in the frame:
webAllow("help", ["nim-lang.org"])           # other hosts: kept out, in page.blocked
let page = webView("help/index.html", key = "help", engine = weSystem)
for m in page.messages: handle(m)            # the page called retro.post(text)
if button("&Dark"): webPost("help", "dark")  # the page gets a "retro" event
if button("&Count"): ask = webRun("help", "document.querySelectorAll('h2').length")
for r in page.results:                       # a later frame: its answer, as JSON
  if r.id == ask: echo "headings: ", r.value, r.error
if button("&Larger"): webZoom("help", 1.25)  # text and pictures 125 %
```

In the page: `retro.post("text")` to the app, and
`window.addEventListener("retro", e => use(e.detail))` from it. The
`WebEvent` also says the address, the title, how much is loaded, and
whether Back and Forward can go. While a menu or a dialog of the app is
over it, the view steps aside and the widget shows a picture of the page
as it last was, so the menu is drawn over the page as over any control;
a click in the app takes the keyboard back from it.

The page is part of the app, as a page in a browser is part of the
browser:

```nim
webAppFolder(getAppDir() / "web")            # the app's own pages, scripts, styles
let ui = webView(webAppUrl("index.html"), key = "ui", engine = weSystem)  # app://local/...
webPermit("ui", {wpCamera, wpMicrophone})    # what the page may use when it asks (none by default)
for p in ui.asked: echo "the page wanted ", p # asked and not allowed
for d in ui.downloads: echo d.file, " ", d.done   # into the Downloads folder
if button("&Print"): webPrint("ui")          # the system's print dialog
```

A browser (0.99.32; Retro Navigator is one) asks more of its pages:

```nim
webSuspend("tab3")                           # asleep: its memory given back, its history and place kept
let ev {.cursor.} = webView(url, key = "tab1")
for u in ev.windows: tabs.add u              # a new window the page asked for: the app's to open
if ev.menu.shown: link = ev.menu.link        # a long press or a right click on a link: its menu
webFind("tab1", "nim")                       # ev.findCurrent of ev.findTotal
webRules([WebRule(pattern: "ads.example", action: wrBlock)])   # each request, every page
webDesktopMode("tab1", true)                 # a computer's pages; webProfile("tab2", "work")
if wcProfiles in webCapabilities(): discard  # what the engine here can do
```

`useWebEngine("gecko")` with `import retro_geckoview` (packages/; Android, arm64) shows every page
with GeckoView, Firefox's engine: profiles kept apart, private pages, tracking protection.

A browser's own keys stay its own while a page has the keyboard (0.99.33; WebKitGTK, Android's
WebView, GeckoView), and an engine that says when its page changed is asked only then:

```nim
webAppKeys(["Ctrl+L", "Ctrl+K", "F9", "Ctrl+T"])   # once: hotkeyPressed("Ctrl+L") sees them
webSuspend("tab3")                                  # WebKitGTK: its process let go, about 100 MB
geckoTracking(gtStrict); geckoInstallExtension(url) # retro_geckoview 0.2
```

A script of the app's can go into every page a view shows, before the
page's own (an ad blocker's, a polyfill), and what the engine keeps can be
cleared:

```nim
webStartScript("page", "navigator.globalPrivacyControl = true;")  # before its first draw
let page = webView(url, key = "page", engine = weSystem)
if button("&Clear Data"): webClearData()     # cookies, storage and cache of every view
```

A view takes its start script when it is made: to change it, call
`webStartScript` again and `webClose` the view, and the next draw makes it
anew.

The page's scroll bars can be the window's own, drawn by the kit beside
the view as every other scroll bar of the app is, instead of the engine's;
they follow the page as it scrolls and scroll it (the arrows, the track,
the thumb, the wheel over them):

```nim
webScrollBars("page")                        # before its first draw
let page = webView(url, key = "page", engine = weSystem)
```

The engine itself can be kept from fetching what an ad blocker's list
names -- a site and those under it, or addresses with `*` in them -- but
nothing on the pages of the sites spared:

```nim
webBlockList(["doubleclick.net", "ads.example.com"], ["*://*/pagead/*"], spared = ["news.org"])
let page = webView(url, key = "page", engine = weSystem)
status = $page.kept & " requests kept off"   # WebView2 and Android count them
showBars = not page.fullscreen               # a video's full-screen button (the engine says so)
let pic = webSnapshot("page")                 # the page's last picture (webSnapshotNow asks one)
```

WebKit compiles the list into its content rules, WebView2 refuses the
requests before they go, Android's WebView answers them itself. A tab not
shown is paused (WebView2's TrySuspend) until it is shown again.

`webAppUrl` gives the app's pages an address of their own
(`app://local/`, `https://app.local/` on Windows,
`https://appassets.androidplatform.net/app/` on Android), so they fetch
each other as a site's files do, which a `file://` page may not. A page's
file box opens the system's file chooser. An Android app needs
the INTERNET permission for pages on the web (`retroapk
--permission:INTERNET`). While you make the app, `RETRO_WEB_TOOLS=1` offers
the engine's developer tools (Inspect Element in the page's menu, F12 in
WebView2, Safari's Web Inspector for WKWebView); without it they are off.

### Markdown

```nim
var notes = readFile("README.md")
let ev = markdownView(notes, baseDir = ".")   # framed, scrolls
if ev.link.len > 0: openLink(ev.link)         # "#heading" links scroll by themselves
if ev.task >= 0: toggleTask(notes, ev.task)   # a "- [ ]" box was clicked
markdown "**Inline** in a card or a page"
```

Headings (ATX and setext), paragraphs, **bold**, *italic*, ~~strike~~,
`code`, links (inline, reference, `<auto>` and bare `www.`), images,
fenced and indented code, block quotes (nested), bullet, numbered and
task lists (nested), tables with alignment, rules, hard breaks, escapes
and entities. Right-to-left paragraphs are aligned right, with Latin
words and numbers kept in their order; a list item or a quote in Arabic
has its bullet, number or bar at the right, and a table in Arabic its
first column at the right (a help page in Arabic reads right to left all
through).

## Sound and video

```nim
let ding = decodeWav(readFile("ding.wav"))       # WAV decoded by the kit
if button("&Ding"): discard playSound(ding)
discard playSound("music.mp3")                    # other formats: the system's player
tone(880, 150)                                    # a sound made on the spot
uiSound(usError)                                  # the toolkit's own sounds
let v = videoView("intro.mp4", height = 240)      # play / pause, position, time
audioView("https://example.com/ep12.mp3", speed = 1.5, title = "Episode 12")   # any speed
seekVideo("https://example.com/ep12.mp3", 754_000)   # where it was left (a key or the path)
discard videoView("https://example.com/live.m3u8")  # web addresses and streams (HLS)
discard videoView(url, headers = [("Referer", "https://example.com/")])   # a stream's own headers
preloadVideo(nextUrl, "next")                     # (0.99.4) opened ahead, paused, not seen
for t in videoTracks(url): echo t.name            # its sounds and subtitles; videoCue: the words now
animation(spinner)        # spinner = loadGif(readFile("spinner.gif"))
```

**A stream's player** (0.99.4): `retro_exoplayer`'s `streamView(url, r)` is a stream's picture
alone in a place, for a TV's or a film's player that draws its own keys on it -- on Android
Media3's ExoPlayer with HLS, DASH and MPEG-TS, the stream's own headers, a broken stream tried
again, the sound's and the subtitles' tracks and the subtitles' words, a player opened ahead
(`streamPreload`), FFmpeg's sound decoders where the app brings them, its picture over the app's
drawing, under it or drawn by the kit from the GPU; elsewhere the kit's `videoView`
(packages/retro_exoplayer/README.md). **Video as a picture for any player**: `videoSurface(key,
r)` (`retroui/videotexture`, Android) is the kit's texture with a Surface a player of another's
draws into (`org.retro.RetroMedia.surface(key)` in Java), drawn as the kit's own picture;
`drawPlayerVideo(key, player, r)` draws any AVPlayer's pictures on macOS and iOS.

The kit decodes WAV and makes tones itself and plays them through the
system's own audio, loaded only when the first sound plays; videos and the
other formats are played by the system's own player, and the kit draws
the video's pictures in the window itself, under its menus and dialogs:

| Platform | WAV, tones | MP3, OGG, AAC… | Video (`videoView`) |
|---|---|---|---|
| Linux, BSD, Termux:X11 | PulseAudio or ALSA | GStreamer, when installed | in the window (GStreamer) |
| Windows | waveOut | the system (MCI) | in the window (Media Foundation) |
| macOS, iOS | AudioQueue | AVAudioPlayer | in the window (AVFoundation) |
| Android | MediaPlayer | MediaPlayer | in the window (VideoView) |

Without a sound device, or a format the system cannot play, sounds are
quietly not heard; nothing waits or crashes. A sound of `audioView` plays
at any `speed` (0.5 to 3, a voice keeping its pitch: GStreamer's
scaletempo, Media Foundation, AVFoundation, Android's MediaPlayer, the
browser), and plays on when the app stops drawing it: in an Android app in
the background too, with the system's notification (a foreground service
retroapk declares for apps that use `audioView`, in the foreground from the
moment it is made, as Android 12 and later want), on iOS with
`UIBackgroundModes` audio (`retroios` adds it); `seekVideo` and
`playVideo` move and start it from the app. `videoInfo`, `videoFrameAt`
and `videoFrames` read a video's pictures; `beginVideo`, `addFrame` and
`finish` write an MP4.

On Linux a decoder that leaves its pictures in the GPU's memory (VA-API's) can hand them to the
window as they are (0.99.22, `setDmabufVideo()` from `retroui/videotexture`, or
`RETRO_DMABUF_VIDEO=1`): each a dma-buf read by OpenGL ES through EGL, copied by the GPU into the
picture drawn -- no copy through the processor, nothing sent to the GPU again. Opt in: it has not
run on a PC's GPU yet; a decoder that cannot, frames drawn by Vulkan or on the CPU show the
pictures GStreamer converts, as before (copied a word at a time now: a 1080p picture in a third
of the time). `dmabufPictures` (0.99.23) counts the pictures read in place; the live check says
it with `RETRO_DMABUF_VIDEO=1` (BUILDING.md).

What the other apps play is `mediaSessions()` (`retroui/mediasession`): each
app's title, artist, album, where it is, whether it plays, and its buttons --
`pressSession(s, mkPlayPause)`, `pressSessionAction`, `sessionArt` -- and their volume
(`setSessionVolume`), the playing app's icon (`sessionAppIcon`), their own buttons' icons
(`sessionActionIcon`), the app brought up (`openSessionApp`), and where they are between reads
(`sessionPositionNow`, from their speed and when they were read). On
Android the user gives the app "Notification access" once (`canSeeSessions`,
`askToSeeSessions`; retroapk adds the listener); on Linux and BSD it reads the
MPRIS players.

**The system's media controls** (`retroui/mediasession`): what the app
plays shows on the lock screen, the notification shade, the taskbar's
media flyout, the menu bar's Now Playing or the desktop's media applet,
and their buttons and the keyboard's media keys come back to the app --
MPRIS on Linux and the BSDs, the System Media Transport Controls on
Windows, MPNowPlayingInfoCenter on macOS and iOS, a MediaSession on
Android:

```nim
setNowPlaying(NowPlaying(title: song.title, artist: song.artist, playing: playing,
                         positionMs: pos, durationMs: dur, canNext: true))
for k in mediaKeys():
  case k.key
  of mkPlayPause: playing = not playing
  of mkNext: nextSong()
  else: discard
```

## Camera and microphone

`retroui/capture` takes the camera and the microphone through each
system's own API, loaded when first used: a live picture in the window
(drawn by the kit, under its menus and dialogs), photos, videos of the
camera, sound recorded to a file.

```nim
let cam = cameraView(height = 420)                  # cameras() lists them
if button("&Photo"): cameraPhoto("", "photo.jpg")
if button(if cam.recording: "&Stop" else: "&Record"):
  if cam.recording: cameraStop() else: cameraRecord("", "clip.mp4")
if button("&Voice"):
  if recordingSound(): discard stopRecordingSound() else: discard recordSound("note.wav")
progress(soundLevel())
```

| Platform | Camera | Microphone |
|---|---|---|
| Linux, BSD | Video4Linux (YUYV, MJPEG) | PulseAudio (or PipeWire's), else ALSA |
| Windows | Media Foundation | waveIn |
| macOS, iOS | AVFoundation | AVAudioRecorder |
| Android app | Camera2, its preview over the widget | MediaRecorder |
| Termux | Termux:API (photos) | Termux:API |

Phones ask the user the first time: an Android app needs `retroapk
--permission:CAMERA --permission:RECORD_AUDIO`; `retroios` and `retrokit
mac` put the usage texts in Info.plist.

On Android the picture stands up as the phone is held, `cameraPhoto` takes
a JPEG at the sensor's whole size, two fingers on the view zoom and a tap
focuses there. `cameraCaps` says what the camera has, and the app sets it:

```nim
let caps = cameraCaps()
if caps.zoomMax > 1: cameraZoom("", 2.0)    # under 1: the wide lens, where there is one
if caps.flash: cameraFlash("", cflAuto)     # cflOff, cflAuto, cflOn, cflTorch
cameraExposure("", -0.7)                    # EV
cameraFocus("", 0.5, 0.3)                   # a point of the picture, 0..1
```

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

## The hardware, the desktop, the user's own data

Three modules with one shape -- `canX()`, `askX()` where the user allows
it, then the call (docs/system.md has what works where):

```nim
import retroui/[hardware, shell, personal]
if canTorch(): setTorch(true)
setVolume(0.5)
addRecentFile(path)
setDockMenu(["New Window"])
if contactsAllowed() == paAsk: askContacts()
for p in photos(20): show(photoPicture(p, 160))
```

`retroui/hardware`: the torch, the screen's brightness, the volume, NFC,
Bluetooth, the sensors, the screen on and locked, saving power.
`retroui/shell`: the kinds of file the app opens, the files it was opened
with, recent files, a menu on its icon in the Dock or the launcher, the
power it runs on. `retroui/personal`: the user's contacts, calendar and
photos.

## The system's features

Notifications, sharing, the place, speech, a tap felt, starting with the
computer, the battery, the device: `retroui/system` asks each system for
its own, with the same calls on Linux, Windows, macOS, Android, iOS and
in a web page. Nothing waits on the system (an answer that comes later is
asked again next frame), and "not here" is an answer, never an error:
the app offers what it can instead. **[docs/system.md](docs/system.md)**
says what every call does on every system, what the app declares for it
(Android permissions, Info.plist, https) and how to write it so it works
everywhere.

```nim
import retroui, retroui/system
var askPlace = false
app "Shop", 420, 300:
  if button("&Notify"):
    if not notify("Order 1042", "Ready at the counter", tag = "orders"):
      toast("Order 1042 is ready")                       # no system notifications here
  if button("&Share"):
    if not share(text = "Order 1042 is ready", url = "https://example.com/o/1042"):
      putClipboardText("https://example.com/o/1042")     # no share sheet: copied
  if button("&Where am I?"): askPlace = true
  if askPlace:
    let p = location()                                   # psWaiting until the first fix
    if p.state == psOk: label "At " & $p.lat & ", " & $p.lon
  if button("S&peak"): speak("Your order is ready")
  if button("&Tap"): haptic(hSuccess)
  let d = deviceInfo()                                   # name, system, language, battery, dark, online
  label d.name & ", " & d.system
```

| | Linux | Windows | macOS | Android | iOS | Web |
|---|---|---|---|---|---|---|
| `notify`, `setBadge` | ✓ | ✓ | ✓ | ✓ | – | ✓ |
| `share` | – | – | ✓ | ✓ | ✓ | ✓ |
| `location` | – | – | ✓ | ✓ | ✓ | ✓ |
| `speak` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `haptic`, `vibrate` | – | – | ✓ | ✓ | ✓ | ✓ |
| `setOpenAtLogin` | ✓ | ✓ | ✓ | – | – | – |
| `requestAttention` | ✓ | ✓ | ✓ | – | – | ✓ |
| camera, microphone, media keys, secrets, signing in | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

The Gallery's System page tries each one. A notification's buttons may act
with the app left where it is (0.99.4, Android): `notify(..., actions =
["Pause", "Cancel"], inPlace = true)` -- what was pressed comes to
`notificationActions` while it runs.

## The device

What an app reaches past its window, in `retroui/device`: the links it is
opened with, one copy of it running, the screen lock asked before something
private, how the device is held and shaken, picture in picture, drag and drop
with the app beside it, and purchases in the app. Where a system has no such
thing the calls say so (false, `laUnavailable`, an empty `Motion`) and the app
offers another way. `examples/androidapis.nim` has a page for each.

```nim
import retroui, retroui/device

if not singleInstance("shop"): quit 0       # a second copy hands its link to the first, which comes forward
var showSecrets = false
app "Shop", 420, 300:
  let link = takeLink()                     # "shop://order/1042": opened by a link (each once)
  if link.len > 0: openOrder(link)
  if button("Show the &Secrets"): askUnlock("To show your saved cards")
  if unlockAnswer() == laOk: showSecrets = true
  if shaken() and history.canUndo: undoAsked = true
  if button("&Buy Pro"): storeBuy("pro")    # Play Billing or StoreKit
```

| | Linux | Windows | macOS | Android | iOS |
|---|---|---|---|---|---|
| `takeLink` (`registerLinks`; `retroapk --links`, `retroios --links`, `RETRO_LINKS`) | ✓ | ✓ | ✓ | ✓ | ✓ |
| `singleInstance`, `bringForward` | ✓ (X11) | ✓ | ✓ | – | – |
| `askUnlock` | – | – | ✓ | ✓ | ✓ |
| `motion`, `shaken`, `glassTilt` | – | – | – | ✓ | ✓ |
| `pictureInPicture` (`retroapk --pip`) | – | – | – | ✓ | – |
| Drag and drop with other apps | ✓ (X11) | ✓ | ✓ | ✓ (`dragToApps`, `droppedFromApps`) | – |
| `storeStart`, `storeBuy`... | – | – | – | ✓ (Play Billing, brought with `--java`) | ✓ (StoreKit) |

On a desktop a drag of the kit's with files (`startDrag(..., files = ...)`,
`fileDragSource`) goes on out of the window by itself, and what other apps
drop comes as `droppedFiles` and `fileDropTarget` -- or a `dropZone`, a
place of dashes for them (0.93: solid, "Release to drop", while a drag is
over it; clicked, `browse`). A list or a page scrolls by itself as a drag
nears its top or foot; `dropLine` shows where a row or a card will go.

Codes are read by the kit itself: `qrRead(bitmap)` finds and reads QR codes
in a photo, `barcodeRead(bitmap)` EAN-13, UPC-A, EAN-8, Code 128 and Code 39
(`retroui/barcode`), and `scannerView()` (`retroui/scanner`) is a camera view
that reads them as they come in front of it, with a tap felt.

## The system's own APIs

Retro never stands between an app and its system: `retroui/native` reaches
**any** OS API from Nim, with nothing to install and no second language to
write.

```nim
import retroui
echo deviceName(), ", ", osVersion(), ", battery ", batteryLevel(), "%"
if systemDarkMode(): ui.theme = Dark
vibrate(40); keepScreenOn(true)

# Any C library, on any system
let lib = nativeLib("libm.so.6")                    # .so, .dll, .dylib, a framework
let cbrt = nativeProc[proc (x: cdouble): cdouble {.cdecl.}](lib, "cbrt")
echo cbrt(27.0)

when defined(android):                              # any Java API, by reflection
  echo javaStatic("android.os.Build", "MODEL")
  echo javaActivity("getPackageName")
when defined(macosx) or defined(ios):               # any Objective-C API
  let info = objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo")
  echo toNim(objcSend(ObjcId, info, "hostName"))
when defined(windows):                              # Win32 and COM
  echo windowsDocumentsFolder(); taskbarProgress(0.4)
```

| | How |
|---|---|
| any system | `nativeLib`, `nativeProc`: a typed proc of any function in any shared library |
| Android | `javaStatic`, `javaActivity`, `javaCall`, `javaNew`, `javaRelease`, `onUiThread`: any Java API, no JNI or Java to write |
| macOS, iOS | `objcClass`, `sel`, `objcSend`, `nsString`, `toNim`, `autoreleasePool` |
| Windows | typed Win32 helpers and COM (`taskbarProgress`); anything else through `nativeProc` |
| Linux, Termux | `termuxApi` (Termux:API commands), any library through `nativeLib` |
| everywhere | `vibrate`, `deviceName`, `osVersion`, `batteryLevel`, `systemDarkMode`, `systemPrefs`, `beepSystem`, `userName`, `keepScreenOn`, `openSettings` — neutral answers where a system has no such thing; they never raise |

Nim also compiles to C, so `{.importc.}` and C headers work as in any Nim
program; `examples/native.nim` shows each platform.

## Retro packages

A wrapper written once -- ExoPlayer, a maps SDK, a payment library, a control of Nim only --
lives in its own Nimble package, and any app has it with one `import`: `retroapk` puts the
package's Java in the APK, `retroweb` its scripts in the page, `retrokit designer` its controls
in the Widget Box. Nothing to copy, no build file to edit ([docs/packages.md](docs/packages.md)).

```nim
import retroui, retro_gauges, retro_exoplayer

app "Car", 640, 480:
  dial(72, hi = 180, label = "Speed", unit = "km/h", w = 160, h = 130)
  discard exoView("https://example.com/film.m3u8", height = 240)   # ExoPlayer on Android
```

```nim
# a package's module: its Java, its page's script, beside it
import retroui, retroui/glue
retroGlue(android = "android", web = "web")

let answer = glueCall("org.retro.maps.Glue", "open", "23.58,58.38")  # Java's call(), the script's
onGlue("maps", proc (event, data: string) = echo event, " ", data)   # what they post, any thread
glueView("map-1", rect(x, y, w, h))                                  # their view over the window
```

`retrokit package new retro_maps` makes one to start from. `packages/` has three:
**retro_gauges** (`dial`, a dial gauge, Nim only), **retro_exoplayer** (`exoView`: Media3's
ExoPlayer on Android, the kit's player elsewhere; 0.2, `streamView`: a TV's or a film's stream
player, [its README](packages/retro_exoplayer/README.md)) and (0.99.20) **retro_cef** (Chromium
as a `webView` engine, its pages painted in the app's frame; [its README](packages/retro_cef/README.md)).
Beside them **retro_geckoview** (0.99.32: GeckoView as an Android app's web engine) and (0.99.34)
**retro_shizuku** (shell commands with the shell's rights through Shizuku, on an Android phone
that is not rooted: `canRunAsShell`, `runAsShell`, `shellNow`; [its README](packages/retro_shizuku/README.md)).

## Updates inside the app

`retroui/update`: the app reads the update file you publish, checks its
signature (Ed25519) with the public key built into it, downloads its file
for the system, checks its SHA-256, and installs it -- an AppImage
replaced, a Windows program or installer, a package handed to the
system's installer, a web page's newest build. Nothing comes from anyone
without your key.

```nim
import retroui/update
const updateKey = "01VFThQl2gEEkWYqnvsvw+bbRTD59hQ2SAdg6kBwDjU="   # retrokit update-key printed it
let u = checkForUpdate("https://example.com/notes/update.json", updateKey, "1.2.0")
if u.available:
  let file = downloadUpdate(u)        # raises UpdateError when it is not the signed file
  if installUpdate(file): restartApp()
```

```sh
retrokit update-key                   # once: update-key.secret (yours alone) and the public key
retrokit update-sign update.json      # each release: sizes, SHA-256s and pieces filled in, update.json.sig
```

The update file lists each file's pieces (cut where its bytes say, 64 KB
on average): the app downloads only the pieces its own file does not hold
(HTTP ranges), so a small change is a small download, and checks the whole
file as before. An app shipped outside packages can install itself for the
user alone -- no administrator, so its updates replace it with no question:
`retroui/install` (`installFlags`, `installForUser`; Windows' Start menu and
Settings > Apps, Linux's menu, a Mac's ~/Applications). `retrokit linux`
makes the Linux packages: .deb, .rpm, Arch's PKGBUILD, a .tar.gz with
`install.sh`.

## Platform services

```nim
let dir = dataDir("myapp")         # a folder the app may write to (any platform)
var s = loadSettings("myapp")       # key = value, saved safely
s.put("theme", 2)
storeAppearance(s)                  # the look the user chose (restoreAppearance)
saveSettings("myapp", s)
openUrl("https://nim-lang.org")     # browser, mail, maps...
openLink(ev.link)                   # a link from a page or a message: only if it is safe
let tmp = privateTempDir("myapp")   # a temporary folder of this user's alone (0700)
openFile(path); shareFile(path)     # the system's app for it; Android's share sheet
for (name, path) in places(): ...   # Home, Documents, Downloads, SD cards, drives
if not storageAccess(): requestStorageAccess()   # Android "All files access"
if isMobile(): ...                  # platformName(): "android", "ios", "windows"...
```

A link that came from somewhere else -- a page, a message, a document -- is
opened with `openLink`, not `openUrl`: only `http`, `https`, `mailto`,
`tel`, `sms`, `geo` and `maps` (`linkIsSafe`), and the schemes the app
registered for itself (`registerLinks` puts them in `trustedSchemes`); a
`javascript:`, a `file:`, a share (`\\server`) or a scheme of another
program's (`ms-msdt:`...) is refused, so a message cannot start one by a
click. The kit's own views (`htmlView`, `markdownView`) open their links so.
A zip's entry whose path leads out of the folder it is unpacked into --
by `..`, or through a link already there (`staysInside`) -- is left out;
`privateTempDir` makes the kit's own temporary folders (thumbnails, prints,
updates, a page's picture) a folder of the user's alone, never one another
user made first.

The clipboard works everywhere (`getClipboardText`, `putClipboardText`,
`Ctrl+C`/`Ctrl+V`, `Cmd` on iPad keyboards). `closeRequested()` /
`cancelClose()` catch the window's close button, Alt+F4 and, on Android,
the Back button.

## Android

`retroapk` compiles the app into `libmain.so` for Android's
`NativeActivity` and writes the APK itself: binary manifest, resource
table, icon, zip and APK Signature Scheme v2 signature. The Android side
is one C file in the driver plus a small Java activity that comes already
compiled inside the tool (soft-keyboard text, system-bar colors and
insets, opening and sharing files, decoding pictures, storage access) --
you never need Java or Gradle. The parts that need Android's own
classes come compiled the same way: the web view, sound and video,
printing, and the reflection calls of `retroui/native`.

**On the phone or tablet, in Termux:**

```sh
pkg install nim clang ndk-sysroot openssl-tool git
nimble install retroui
retroapk ledger.nim --name:Ledger --install    # the installer asks to confirm
```

**On a desktop** -- Windows, macOS, Linux or a BSD -- with a clang that has
lld, or zig: no NDK (`retroapk` carries Android's headers and libraries;
an NDK in `ANDROID_NDK_HOME` is used when it is there, and fetched once when
there is no compiler at all). `adb` installs and starts the app:

```sh
retroapk app.nim --name:"My App" --id:com.me.myapp --run
retroapk app.nim --abi:arm64-v8a,x86_64     # also the emulator (32-bit ABIs: with the NDK)
```

**Permissions:** `retroapk` reads what the app's compiled code uses -- the
camera, the microphone, notifications, the place, a buzz, the network --
and lists those permissions by itself (it says which; the hardware they
imply is not required, so the app still installs where there is none).
The app asks the user the first time the feature is used, and goes on
without it when the answer is no.

**The home screen, the share sheet, notifications' buttons:** `--widget`
gives the app a widget (`homeWidget`: its icon, a title, a line, two
buttons; Retro DNS and Retro Podcast have one), `--share-target` puts it
in the other apps' share sheets (`sharedIn`: Files, Photo, Board, Notepad
and Podcast are there), `--opens` in a file manager's "Open with" (Retro
Atelier: pictures, PSD, PDF, AI, IDML), and `notify(..., actions = ["Mark as read"])`
puts buttons on a notification (`notificationActions`). Retro DNS adds a
tile to the quick settings with Java of its own (`--java`). `--icon-fg` and `--icon-bg` make
the icon Android 8's adaptive one, `--shortcut:"New list=new"` a shortcut on the icon (its
press: the tag "shortcut"), and `--tv` puts the app on a TV box's home row (`--banner`).

**Work with no window** (0.99.34): `onBoot` runs after the phone starts (`retroapk --boot`;
`runAtBoot(true)` turns it on -- on a desktop a logon task, a launch agent or an autostart
entry); `--tile:"Swap=swap"` puts up to three tiles in the quick settings (`onTile`,
`tileState`); `retroui/service` keeps a foreground service -- `startService(title, text)`,
`updateService`, `stopService`, `onServiceTick(ms, work)` each tick on a thread of its own --
and the app with it. `homeWidgetPicture(key, w, h, draw)` makes the widget a picture the kit
draws (a ring, a chart), in the system's light or dark, from any of them. What they call must not
need the window. `retroui/sysmon` reads every app's processes with root, or with Shizuku
through `packages/retro_shizuku` on a phone that is not rooted (`setProcessInterval`,
`canListProcesses`, `appLabelOf`). Dhakira (examples/dhakira.nim) uses all of them.

**When an app stops:** a crash of its Nim code, of its native code (a
signal) or of Java is written to its fault log; the next start shows it
first -- before the app's own code runs, so a crash at the start shows too
-- with Copy and Send by Email, and "Start without what was open the last
time" (`startFresh`: Files, Photo and Board leave their last folders,
pictures and board), ticked by itself when it stopped again right after
that screen's Start.

**A crash's report with its functions' names:** without `--debuggable`
the library in the APK is stripped and a copy with its names is kept
beside it (`RetroAtelier-symbols/arm64-v8a/libmain.so`; the Release has it
as `RetroAtelier-symbols.zip`). `retrokit symbolize report.txt
build/RetroAtelier-symbols` names each frame of a report -- the "stopped"
screen's (`libmain.so+0x386786`) or logcat's (`#00 pc 0000000000386786
.../libmain.so`) -- and `retroui/symbolize` does it from Nim. A `--debuggable` APK (0.99.38)
carries its names table too: its reports name each frame themselves (`namedFrames`).

**One activity, one start:** the activity is its task's only one
(`singleTask`): started again -- its icon, an intent, `adb shell am
start` -- it comes back as it was, and the app's start (NimMain) never
runs twice at once in one process: an activity Android makes beside the
running app, or in its place, takes the app over.

**A window like other apps':** in split screen, a tablet's small floating
window or desktop windowing the app gets the system's frame -- its title bar,
the edges it is sized by -- and follows every size, down to a phone's (320 by
320 dp). The app's picture is in a surface view in the window's own views,
which draw that frame (a native activity taking the window's surface whole
had none), and a touch that comes down beside the picture -- the title bar,
the window's edges -- is the frame's. In split screen and a small window the
app is laid out between the status and navigation bars, as other apps are;
filling the screen it is as before, under them. (`RETRO_WINDOW_SURFACE=1`, the window's surface
taken whole again, is gone in 0.99.31.)

**The system's views** (0.99.3): a video, a web page or a package's view
lies in the window's views under the app's picture for its whole life,
whether it is shown over the app's drawing or under it. Under it, what the
app draws after it is drawn on it (subtitles, a play button, a fade); over
it, the app leaves its place clear at the end of the layer it is drawn in
(`overView`), so the app's menus and dialogs are drawn over it and it stays
shown. Going from one to the other moves nothing -- the same view, its
player playing on. The app's picture is on top of the window (with alpha
once a view is under it), so whatever the window's views draw under it
shows: a view's own subtitles, a page, the window's ground in a freeform
window. A view under the drawing is left out of a screen reader's tree.

**On a phone or tablet,** a build runs as many C compilers as the memory
allows, at most four in Termux (Android stops builds with too many:
"signal 9"; BUILDING.md has the setting that turns that off).

Other options: `--icon:icon.png`, `--version:1.2 --code:3`, `--jobs:N`,
`--orientation:portrait`, `--permission:INTERNET`, `--storage` (a file
manager; it may also see Termux), `--query:com.termux` (another app this
one looks for), `--debuggable`, `--key:key.pem --cert:cert.der` (else a debug
key is made once in `~/.retro/android`; keep it: updates must be signed
with the same key). `echo` output goes to `adb logcat -s retro`.

**Java of the app's own.** Android starts a service, a receiver or a VPN
only from a class its manifest declares. An app that needs one brings it:
`--java:DIR` puts the folder's `classes.dex` (compiled ahead with javac
and d8 or dx) in as `classes2.dex`, and the entries of its `manifest.txt`
into the manifest, APK or bundle alike; Nim calls the Java by reflection
(`retroui/native`). Retro DNS's VPN is made so
(`examples/retrodns/glue`: its Java, the stand-ins it compiles against
with no android.jar, its manifest.txt and build-dex.sh):

```
# manifest.txt: an element a line, name=value attributes, two spaces inside
service android:name=org.me.MyVpn android:permission=android.permission.BIND_VPN_SERVICE android:exported=false
  intent-filter
    action android:name=android.net.VpnService
```

For Google Play, `--aab` (or `retrokit aab`) writes an Android App Bundle
instead: the manifest and resources in aapt2's proto formats, the
libraries of each ABI, signed with your upload key (`--key`, `--cert`);
Play makes the APKs for each phone from it, with the libraries
uncompressed on 16 KB pages.

On Android the app gets the touch metrics, the window's real density,
its own navy title bar under a matching status bar, safe margins, the
soft keyboard while a text field has the focus, Back as Esc, pause and
resume.

## iOS

On a Mac with Xcode:

```sh
retroios app.nim --simulator --run                      # in the Simulator
retroios app.nim --sign:"Apple Development: Me (TEAMID)" \
           --profile:dev.mobileprovision --device:"My iPad" --run
```

The driver is UIKit in one Objective-C file: the frame is the view's
layer image, touches and the keyboard (`UIKeyInput`, hardware keys with
Cmd as Ctrl) come in. Without a Mac, `retroios app.nim --sdk:iPhoneOS.sdk`
cross-links an unsigned bundle with `lld`. `--ipa` also writes the `.ipa`
(`Payload/<Name>.app`, zipped) that Transporter and TestFlight take; for
the App Store, sign with your distribution certificate and profile.

## Apps as web pages

`retrokit web app.nim` makes the app a web page, with nothing but Nim and
clang: Nim's C becomes WebAssembly by clang and wasm-ld alone -- no
Emscripten, no WASI SDK -- with the kit's own small C library and page
script, carried inside the tool. The same app, the same code, the same
pixels:

```sh
retrokit web ledger.nim --files:data --icon:ledger.png    # build/web: index.html, app.wasm, retro.js, ...
retrokit run --web --watch ledger.nim                     # served on localhost, built again on every save
```

The page installs (a manifest, icons) and works offline (a service worker
keeps it); the app's files are at `/app`, and what it writes in its home
folder stays in the browser (IndexedDB) for the next visit; a big file (a
PSD of hundreds of megabytes) stays in the browser's own storage and is
read a piece at a time. With threads, WebGPU works out the image models'
products beside WebGL 2. Retro Atelier runs as a page (`retrokit web
examples/photo.nim --memory:2048`): a 132 MB PSD dropped on it opens in
seconds. Input is the
browser's: input methods, dead keys, paste, the pen, touch, the wheel;
drops land in `/tmp/dropped`; sound plays through an AudioWorklet, video
through the browser's own; `httpRequest` reaches the page's own site with
a short address, other sites when they allow the page (CORS). A web view
is the page's own frame. What the app writes in `/downloads` is handed to
the user (the browser's Save As), Open is the browser's file chooser,
printing is the browser's print dialog. The camera and the microphone,
the media keys, notifications, sharing, the place, secrets (sealed by a
key the browser keeps), signing in (a pop-up back to `oauth.html`), chat
(XMPP over a WebSocket), the 3D view on the GPU (WebGL 2) and screen
readers (the controls mirrored as ARIA) work in a page too. With `--gpu`
the frames are drawn by the GPU renderer, as on a desktop: the canvas's
WebGL 2 as OpenGL ES 2, where the browser has a real GPU (else the CPU's
frames, as without it); `?gpu=1` in the page's address tries it on any.

```sh
retrokit web app.nim --threads        # and a build with threads, taken where the browser allows it
retrokit web mail.nim --threads-only  # an app that needs them: Retro Mail in a page
```

**Threads:** with `--threads` the kit's drawing, pictures and maps run on
every core, and the app's own `createThread` works: Web Workers on one
memory, real locks. The page keeps itself apart from other sites
(crossOriginIsolated) on any server through its service worker; a browser
that will not runs the build without threads. **Small:** SIMD,
link-time optimization, the fonts beside the page (fetched when used), a
gzipped copy; `--small` for the least. What a page cannot do: other
programs and raw sockets. **Safe:** a Content Security Policy in the page
(its own scripts alone; `--no-csp` for a page with scripts in its HTML),
each script and `.wasm` with its hash, a web view's frame sandboxed; a
frame's colors swapped by the WebAssembly, video by WebCodecs; 16 MB to
start; `--size-report` says what takes the room. `tests/web/run.sh` checks it all in a real
Chromium (at 100 % and 200 %, with and without threads, the GPU's frame
against the CPU's), and
`tests/web/node.sh` runs the headless tests as WebAssembly under Node.

**Outside the browser:** `--wasi` makes a WASI program (Wasmtime, Wasmer,
WAMR, Node: its files through WASI, no window); `--player` makes an app for
the **Retro Player**, which runs it in its window, sandboxed, on a computer
or a phone (wasm3 inside it):

```sh
retrokit web tool.nim --wasi && wasmtime run --dir=. build/wasi/app.wasm
retrokit web app.nim --player && retrokit play build/player/app.wasm
```

## Screens without a desktop

A kiosk, a till, a machine's panel, a Raspberry Pi with no desktop
installed: the screen driver draws straight to the Linux screen (DRM/KMS,
or the framebuffer `/dev/fb0` where there is no DRM) and reads the
keyboard, mouse, touch screen, touch pad and pen itself (evdev). Started
on a text console with no X11 or Wayland, an app takes it by itself;
`RETRO_DRIVER=kms` (or `fb`) asks for it, `-d:kiosk` builds an app with
only it.

It takes the screen's own mode (`RETRO_KMS_MODE=1280x800` another), the
keyboard's layout from the system's settings, and the scale from the
screen's size in millimetres; Ctrl+Alt+F1..F12 switch consoles and give
the screen back, Ctrl+Alt+Backspace closes the app. `tests/kiosk/run.sh`
checks it with a file as the screen and pipes as the devices.

**In a terminal** (0.99.34): `RETRO_DRIVER=term ./app` runs it in the terminal it was started
from -- over SSH, in a tmux pane, on a server with no display (Linux, the BSDs, Termux). Where
the terminal draws pictures (kitty's protocol: kitty, WezTerm, Ghostty, Konsole) the window is
the terminal's own pixels; elsewhere two pixels a cell in 24-bit colour, the app drawn at
`RETRO_TERM_SCALE` pixels a cell (4) -- its layout and colours, its text too small to read --,
only the cells that changed written. `RETRO_TERM=kitty` or `cells` chooses. The keys, the text,
the mouse (presses, drags, the wheel), focus and the terminal's size are followed; the terminal
is put back as it was when the app ends. To kitty (0.99.35) only the part of a frame that
changed is sent, an edit of the frame it shows, compressed: a caret blinking is a few dozen bytes
(`RETRO_TERM_EDITS=0` sends whole frames).

## Shipping to the stores

What each store takes is made in Nim, on any system: no Android SDK, no
Windows SDK, no Xcode (except where Apple's own tools must sign).

| Store | Command | What it makes |
|---|---|---|
| Google Play | `retrokit aab app.nim --key:upload.pem --cert:upload.der` | an Android App Bundle (aapt2's proto formats, JAR-signed with your upload key); Play makes the APKs |
| Android, side-loaded | `retrokit apk app.nim` | an APK, signed (APK signature v2) |
| Microsoft Store, Windows | `retrokit msix app.exe --name:Company.App --version:1.2.0.0 --key:k.pem --cert:c.pem --timestamp:URL` | an MSIX (its manifest, block map, logos, signature) with the program inside signed too |
| Windows, any | `retrokit sign app.exe --key:k.pem --cert:c.pem --timestamp:URL` | the program signed (Authenticode, SHA-256, an RFC 3161 time stamp) |
| macOS, outside the store | `retrokit mac app --sign:"Developer ID Application: ..." --notarize:PROFILE` | an `.app` (Info.plist, the icon as `.icns`), signed with the hardened runtime, notarized and stapled (on a Mac), zipped |
| macOS, to try | `retrokit mac app` | the `.app` signed ad hoc, on whatever system builds it (Apple silicon runs it; a downloaded copy asks once) |
| App Store, TestFlight | `retroios app.nim --sign:... --profile:... --ipa` (or `retrokit ipa App.app`) | the `.ipa` |
| The web | `retrokit web app.nim` | a page that installs and works offline |

Without `--key` and `--cert` a test key is made once (`~/.retro/android`,
`~/.retro/windows`): good to try a package, never to publish. A key from a
`.pfx` is two `openssl pkcs12` commands away (`retrokit sign --help`). Each
package is checked with the tools of others: `jarsigner` and `bundletool`
for the bundle, `osslsigncode` for the program and the MSIX (all its
digests), `rcodesign` for the Mac's signature -- and on GitHub, by
Windows itself (`Get-AuthenticodeSignature`, `signtool verify`, the MSIX
installed and removed) and by macOS (`codesign --verify --deep --strict`).

## Platforms

| Target | Driver | Build | Checked |
|---|---|---|---|
| Linux / BSD, X11 | X11 (Xlib loaded at run time) | `nim c -d:release app.nim` | run, screenshots, every test; GitHub: the live check under Xvfb with WebKitGTK, on the CPU and the GPU renderer (Mesa) |
| Linux / BSD, Wayland | Wayland, the protocol spoken by the kit (no libwayland) | the same build (`RETRO_DRIVER=wayland`, or by itself with no X11) or `-d:wayland` | sway with no screen, 100 % and 150 %, the CPU's frames and the GPU's (here and on GitHub); weston by hand |
| Linux, no desktop | the screen driver: DRM/KMS, else the framebuffer; evdev input | the same build (on a console, or `RETRO_DRIVER=kms`), or `-d:kiosk` | a file as the screen and pipes as the devices, three sizes and depths, the CPU's frames and the GPU's (here and on GitHub); not yet on a real DRM screen |
| Linux / BSD / Termux, a terminal | the terminal driver: kitty's pictures, else half-block cells; xterm's keys and mouse | the same build, `RETRO_DRIVER=term` (0.99.34) | its keys, mouse and cells from bytes given by hand (`test_termdriver`); an app in a pseudo terminal (drawn, clicked, resized, put back); not in kitty itself |
| Windows | WinAPI (GDI) | `nim c -d:release --app:gui app.nim` | Wine; GitHub: the portable tests, the live check (WebView2), a program signed and an MSIX installed by Windows |
| Windows from Linux | WinAPI | `nim c -d:release -d:mingw --cpu:amd64 --app:gui --passL:-static app.nim` | built |
| macOS | Cocoa | `nim c -d:release app.nim` (`retrokit mac` for the `.app`) | GitHub: the portable tests, the live check (WKWebView) drawn by the GPU, an `.app` signed in Nim checked by `codesign` and run |
| Android 7+ | NativeActivity | `retroapk app.nim` (`--aab` for Google Play) | built, signed, verified with `apksigner`, `aapt`, `jarsigner` and `bundletool`; built without the NDK (clang + lld, zig); run on a tablet; the driver against a simulated Android; GitHub: the live check and the device check in the emulator (OpenGL ES and Vulkan), and on real phones, tablets and TV boxes in Firebase Test Lab once its key is set (0.99.4, a Game Loop test) |
| iOS 14+ | UIKit | `retroios app.nim` (`--ipa` for the App Store) | linked against the iOS SDK; GitHub: the live check in the Simulator, drawn by the GPU |
| The web | WebAssembly (clang and wasm-ld, the kit's own C library) | `retrokit web app.nim` | Chromium (Playwright), 100 % and 200 %, here and on GitHub |
| WASI (Wasmtime, Wasmer, WAMR, Node) | none: a program without a window, its files through WASI | `retrokit web tool.nim --wasi` | Node's `node:wasi`, here and on GitHub; Wasmtime and WAMR's iwasm here |
| the Retro Player | the Player's window (wasm3 inside it) | `retrokit web app.nim --player`, `retrokit play app.wasm` | drawn, clicked and typed into under the tests' driver (`test_player`); the Player built for Android |
| anywhere | SDL3 | `nim c -d:release -d:sdl3 app.nim` (needs the `sdl3` wrapper package; SDL 2 the same with `-d:sdl2`) | read by the compiler (0.99.3: the GPU renderer on SDL's OpenGL) |
| Linux / BSD, GTK 4 | GTK 4 (its window, cairo, Pango) | `nim c -d:release -d:gtk4 app.nim` (GTK 4's development files) | Xvfb, the CPU's frames and the GPU's shown the same (0.99.3; here and on GitHub) |
| anywhere | Siwin's windows, the system's drawing | `nim c -d:release -d:features.uirelays.siwin app.nim` (Siwin's packages) | X11 under Xvfb, the CPU's frames and the GPU's (0.99.3, here) |

"GitHub" is the *Every system* workflow (`.github/workflows/systems.yml`),
run on a push to `main`; the README says what it runs, its
results are in each run's log and pictures.

## Speed and size

Widgets record small drawing commands, each with a hash. At the end of a
frame the screen is cut into tiles 64 pixels wide and 32 high: an
unchanged frame costs no drawing and no driver call at all, and otherwise
only the tiles whose commands changed are drawn again and sent to the
screen (with the GPU, only they are drawn, in a few rectangles). The
tiles are drawn straight into the window's own memory where the system
lends it (shared with the X server on X11, a DIB section on Windows), and
drawing the controls makes no string, list or closure: a frame of the kit
takes no memory at all. A small
change is drawn on the app's own thread; a big one on all the cores. When
nothing happens the app sleeps: no frame, no CPU, until input or a timer.
Glyphs are rendered once per size and kept, and mixed into the screen
four pixels at a time in 16-bit lanes (SSE2 multiplies eight of those at
once); Canvas 2D's fills and its pictures made for the screen, WebP's loop
filter and colors, and pictures drawn smooth at another size go several
pixels at a time too (0.98), each kernel giving its plain loop's very
bytes; fonts on the disk are mapped, not copied into memory (`openFace`); a paragraph is wrapped with each word measured once, the line's
width carried on (`LineMeter`), not the line measured again for every
word -- the document of the benchmarks wraps in half the time it took in
0.70. Maps, 3D scenes, canvases and
report pages are drawn into pictures of their own only when they change;
slow work (listing folders, decoding pictures) runs on worker threads
(`retroui/background`). Against GPUI Fast's own scenes (a sidebar, a data
table, a list and a stream of quotes scrolled or changing), the kit costs
as little or less on a modest machine drawing on the CPU
(docs/benchmarks.md, 0.99.4); the GPU's main shader works out its colors
in 16-bit floats where the GPU has them (Apple's, Mali, Adreno). A frame
allocates nothing (0.99.5) -- a list of 100,000 rows scrolled, a dashboard
of numbers changing, a document wrapped to a new width, type in a new size,
a phone's settings page, springs, a spinner -- on the CPU and the GPU alike
(a grid's text added to its buffer: `grid(cols, n, proc (row, col: int;
into: var string) = ..., sel)`; `textEllipsized`).

**Starting.** What a program carries packed -- the bold of the UI's font,
the icons' font, the pixel icons, an app's own fonts (`addFontData(...,
packed = true)`) -- is unpacked on a thread of its own from the start
(`retroui/unpacking`: `unpackSoon`, `unpacked`) while the window opens; a
font the program carries is found without looking through the system's
font folders (`scanFontsSoon()` looks through them on a thread, for an app
that will list them); the tables a codec needs are made when the program
is built or when it first needs them. What the first frame can do without
waits for `framesShown() > 0` (Retro Atelier paints its splash then). A
frame after an input that nothing asked to draw again -- a letter typed --
is shown at once, the next one only if it differs. The first frame on the
screen, release builds on the 2-core machine below: Retro Atelier 30 ms,
Retro Board 25-30 ms, Mail 22, Files 21, the gallery and HR Book 17,
Communicator 15, Chart Viewer 10.

**The last frame at start** (0.99.37, `retroui/lastframe`):
`showLastFrameAtStart()` before `startApp` keeps the window's picture as
the app goes to the background, is hidden a second or ends (`keepLastFrame`
any time), and
the next start shows it before the app's own first frame -- the page the
person left, not an empty window, while the fonts unpack and the app's
data is read. Kept in the app's cache folder, a million pixels at most,
for the same window size only (`lastFrameShownMs()` says when it was shown,
`forgetLastFrame()` drops it -- after a sign-out, say).

Measured on Linux (`nimble bench`, library cost without the OS: a change
and the frames until it is on the screen; a small, shared 2-core cloud
machine, so the numbers wander by a third):

| | per change | memory taken |
|---|---|---|
| full redraw, 800×600, ~60 widgets | 0.24 ms | none |
| nothing changed | 0.04 ms, nothing sent | none |
| one value changed | 0.08 ms, only its tiles drawn and sent | none |
| the pointer onto a tool button (lit) | 0.09 ms | none |
| a letter typed in a text box | 0.13 ms (two frames) | 6 allocations (the text) |
| 100,000-row grid, tree and chart, full redraw | 0.26 ms | the cells' strings the app gives |
| scrolling that grid with the wheel | 0.28 ms (two frames) | the same |
| a folder of 50,000 files: details / icons, full redraw | 0.36 / 0.49 ms | its names and sizes as text |
| ... scrolling it with the wheel | 0.45 / 0.63 ms | the same |

| | once |
|---|---|
| sort 50,000 names naturally | 16 ms |
| decode a 2000×1500 PNG | 65 ms |
| decode a 12 MP JPEG (baseline / progressive) | 330 / 780 ms |
| ... its thumbnail (1/8, the blocks' averages) | 40 ms |
| the world map at a new zoom | 32 ms (then nothing until it changes) |
| a 106-page table report laid out and written as PDF | 0.15–0.3 s |
| 1,000 filled and stroked canvas shapes, 800×600 | 15 ms |
| a street map's vector tile decoded and drawn, 512 px | 7 ms |
| a glTF model read (the tests' car) / drawn lit on the CPU, 800×600 | 0.4 / 11 ms |
| a 4 MB program signed (Authenticode) / made into a signed MSIX | 80 / 75 ms |

JPEG colours are scaled up smoothly as libjpeg does (within 3 levels of it
on every pixel); on Android and iOS the system decodes pictures.

**Sizes** (Linux x86-64, `retrokit small`: optimized for size, LTO,
stripped):

| App | Size |
|---|---|
| `examples/hello.nim` | 3.6 MB |
| `examples/ledger.nim` (grids, forms, CSV) | 4.1 MB |
| `examples/taskman.nim` (Retro Task Manager) | 4.1 MB |
| `examples/charts.nim` (Chart Viewer) | 4.3 MB |
| `examples/notepad.nim` (with the file dialogs) | 4.3 MB |
| `examples/invoice.nim` (templates, reports, PDF, printing) | 4.4 MB |
| `examples/communicator.nim` (chat, end-to-end encryption) | 4.5 MB |
| `examples/hrbook.nim` (HR Book) | 5.3 MB |
| `examples/retroboard.nim` (the whiteboard) | 6.9 MB |
| `examples/filemanager.nim` (Retro Files) | 7.7 MB |
| `examples/gallery.nim` (everything: street map, 3D models, canvas, PDF, HTML, media) | 8.5 MB |
| `examples/mail.nim` (Retro Mail) | 9.3 MB |
| `examples/photo.nim` (Retro Atelier) | 21.4 MB |

Only what an app calls is linked: an app without the map, the 3D view or
PDF does not carry them. The fonts (FreeSans -- its Arabic RetroSans's --,
FreeSerif and FreeMono, in four styles each) are about 1.4 MB of every app
(`-d:retroFonts=ui`: 0.42 MB), the Nerd icons 52 KB and the
328 pixel icons 32 KB, all stored compressed and unpacked when first used.

**Beside other toolkits.** `tools/compare/compare.sh` builds the same
Hello -- a label, a text box, two buttons -- with egui 0.37, iced 0.14 and
Slint 1.18 (release builds, stripped) and measures each the same way on an
X screen of its own (Xvfb 1920×1080, no window manager, no graphics card:
OpenGL is Mesa's llvmpipe, as in a VM, a remote desktop or Termux:X11).
Resizing at 1080p draws every pixel again; CPU is per step, counted in
10 ms ticks, so the small numbers are within a tenth of a millisecond:

| | file | memory idle | at 1080p | threads | CPU idle | a resize at 1080p | a hover |
|---|---|---|---|---|---|---|---|
| **Retro Nim UI** | **3.9 MB** | **9.9 MB** | **17.6 MB** | **1** | 0 % | **1.5 ms** | **0.15 ms** |
| Retro Nim UI, no shared memory | | 10.0 MB | 17.8 MB | 1 | 0 % | 3.5 ms | 0.15 ms |
| Retro Nim UI, OpenGL | | 110 MB | 117 MB | 6 | 0 % | 12 ms | 0.6 ms |
| egui (OpenGL) | 20.2 MB | 122 MB | 153 MB | 8 | 0 % | 46 ms | 88 ms |
| iced (wgpu) | 15.5 MB | 120 MB | 142 MB | 12 | 0 % | 33 ms | 16 ms |
| iced (tiny-skia, CPU) | | 15.1 MB | 26.4 MB | 6 | 0 % | 2.2 ms | 0.45 ms |
| Slint (OpenGL) | 21.6 MB | 121 MB | 151 MB | 8 | 0 % | 16 ms | 13 ms |
| Slint (software) | | 19.9 MB | 27.5 MB | 3 | 0 % | 1.7 ms | 0.6 ms |

On a software OpenGL every GPU path pays for Mesa's own memory and
threads; "automatic", the kit's default, draws on the CPU there and with
the GPU when the GPU is a real one. With a real graphics card the GPU paths
of all four are faster than here, and the kit's CPU path is what it is
here.

**Busy.** `python3 tools/bench.py` measures the kit at rest and busy --
a list of 100,000 rows scrolling, 600 cells changing every frame, a
document wrapped anew every frame, a page of type in 48 sizes and four
faces, a phone's page, a feed of 5,000 posts, a gallery of 10,000 photos,
10,000 sprites, 500 springs, a spinner beside a still window with and
without `memo` -- and writes [docs/benchmarks.md](docs/benchmarks.md)
(`--profile`: where each frame's time goes too; `--compare REF`: against
another commit). On a 2-core Xeon with no graphics card: a stripped program
of 5.1 MB, its first frame 51 ms after it started, 14.5 MB of memory and
0.01 % of a core at rest, and 0.14 to 1.2 ms of the processor a frame
(10,000 sprites: 7 ms).

**What 0.97 did for speed.** A scrolled view's pixels are moved instead of drawn again where
that is cheaper on the machine; a big picture drawn small twice running is drawn from a copy at
that size; pictures with soft edges are mixed eight pixels at a time (AVX2) -- bunnymark went
from 11,900 to 22,500 sprites in a 60 Hz frame on the processor --; the caches of text keep the
most recently used; a window of controls, a dashboard, a feed scrolling, a spinner and a game's
sprites make no allocation in a frame; frames come with the display on Android, Windows and
Wayland; fonts with PostScript outlines are made TrueType once and kept. `retrokit fast app.nim`
builds with link-time optimization (`--pgo`: taught by a run of the app); `RETRO_STRICT=1` says
which frames took over 8 ms and which read a file. The **Performance** workflow measures every
push against the one before on Linux, Windows, macOS, Android and in Chromium, and fails one that
makes a scene slower or bigger; `tools/benchnative.py` puts the same list in GTK 4, Qt 6, Win32,
SwiftUI and Flutter beside the kit's (docs/benchmarks.md).

**Where a frame's time goes.** `retroui/frameprof` is a frame profiler:
`RETRO_TRACE=trace.json` (or `startTrace`) and every frame is written as a
Chrome trace -- open it in chrome://tracing, ui.perfetto.dev or Speedscope
-- with the kit's own spans in it (the app's code, finishing the frame,
putting it on the screen; the CPU's drawing and sending, the GPU's drawing
and swap; a picture's composite and its view, an HTML page and a Markdown
text laid out) and counters under them (the GPU's draw calls, vertices, bytes,
pictures and atlas uploads; the pixels the CPU drew). An app adds its own:

```nim
import retroui/frameprof
profiled("read the log"):                  # a span of its own in the frame
  rows = readFile("app.log").splitLines()
profCount("rows", rows.len)                # a counter beside the kit's
let s = summary(lastFrames())              # the last 120 frames: each span's average and longest
```

Off, a span costs a test of one bool. The inspector (F12) turns it on while
its panel is shown and lists the last frames' spans and counters, an app's
own among them.

**Pipelines not waited for** (0.99.37). Direct3D's shaders come compiled with the kit
(`src/retroui/d3dbuilt.nim`, made by `python3 tools/shaders.py --dxbc`): a Windows app's first
start compiles none of them. A pass whose pipeline is not made yet at a first start -- the frosted
glass, a blur, the rows of a scrolled view moved -- draws the other way for that frame while Vulkan makes it on a
thread (OpenGL: its driver's threads), and a frame follows once it came; what is left is made
while nothing moves, on every API, and kept on the disk.

**What the screen shows of it** (0.99.37). A slow frame says how much of its
work its thread did not run -- the system ran something else, or the
thread waited on storage or a lock (`threadCpuNs`, the frame's `ranMs`;
"the thread not running" in the speed log). The judder of a page that
moves -- each move against the screen's pace: its speed times its frame's
time off a refresh -- is counted and named in the frame report
(`judderStats()`; "judder while a page moved"). On Android what animates
moves to the refresh its frame was begun by, not to whenever its code
began (`motionOnBeat`), and a colour's spring or bounce never overshoots
(`colorAnimation`): a colour past its end is a flash.

**Less of it kept, less made** (0.99.37, from CPUI). A window hidden a second --
minimized, covered, on another desktop -- gives back the frame the processor
drew in, and on X11 the shared memory its driver lent for it (`dropFrame`):
8 MB for a window of 1920 x 1080; shown again, the frame is drawn whole.
`joinText("Frame ", n, " -- ", decimal(ms, 1), " ms")` joins a label's parts
into one of 32 texts the kit keeps and starts again from each frame: a value
that changes every frame shown without a new string each frame (`keptText`
for what stays). `tools/bench.py --compare REF --check` holds each scene to
a budget of its own on each system -- a frame's time, its memory,
allocations a frame -- and fails a scene that gives no numbers. On macOS,
`RETRO_MAC_IOSURFACE=1` shows the processor's frame from two IOSurfaces a
layer over the window holds, copying only what changed: no `drawRect:` (opt
in: CI checks it on the screen).

## Safety

- **Every decoder and parser checks what it reads:** PNG, BMP, JPEG and
  GIF headers, Huffman tables and coefficient ranges, deflate streams, zip
  directories (ZIP64 too) and dates, WAV chunks, CSV, OBJ, STL and glTF
  models (every index, kind and size of the JSON, every accessor inside its
  buffer), vector tiles and PMTiles archives, the map services' answers
  (JSON of any shape), Markdown and HTML nesting (deeper than 24 levels is
  text), report templates, certificates, time-stamping answers, and the
  Windows and macOS programs it signs. A damaged or hostile file is refused
  with an error, never a crash.
- **Limits on size:** pictures larger than `maxPicturePixels` (120 million)
  are refused, inflating stops at the size the file claims (a "zip bomb"
  cannot use up the memory), models, sounds and templates have limits of
  their own, and zip names that would climb out of their folder ("../")
  are refused.
- **Pages cannot run code:** `htmlView` leaves out scripts, frames and
  forms and never reaches the network; report templates only read the
  data they are given.
- **Fuzzed:** `tests/fuzz/fuzz.nim` feeds hundreds of thousands of damaged
  files to every decoder; `fuzzui.nim` drives the widgets with random
  Unicode (Arabic, marks, bidi controls, broken UTF-8), keys, clicks,
  touches and hostile data — the explorer parts, the grids with every cell
  kind, masks, property and tree grids, MDI windows, find, the planning
  views, the map, the 3D view and HTML; `fuzz_charts`, `fuzz_htmlview`,
  `fuzz_view3d`, `fuzz_media`, `fuzz_canvas2d`, `fuzz_report`,
  `fuzz_models` (glTF: damaged bytes, and JSON with its numbers, kinds and
  indices changed, then played and drawn), `fuzz_maps` (vector tiles,
  PMTiles, the answers of all 13 services, polylines) and `fuzz_store`
  (certificates, time stamps, Windows and macOS programs, zip archives and
  MSIX packages) do the same for their modules. They found real bugs, now
  fixed and kept as tests. Every night every reader of what comes from
  outside also runs under libFuzzer (`sh tests/fuzz/libfuzz.sh`:
  coverage-guided, with the sanitizers and the leak check, 67 of them):
  the pictures and animations, raw and HDR files, color profiles, zlib
  and LZMA, Markdown, HTML and its styles, PDF, SVG, fonts, glTF, map
  tiles, feeds and lists of them, chapters and transcripts, board files,
  mail and a name server's answers, layered files, brushes, swatches,
  gradients, patterns, other programs' presets, actions, styles and
  plug-ins, citations, an app's translations and saved state, an asset
  library's catalog, an arrow kept in a layer, Android's list of its
  fonts. In
  0.91 it found over twenty ways a damaged file could crash, keep memory or
  take seconds -- layered files, TIFF and DNG, color profiles, fonts and
  their CFF outlines, brushes, patterns, raw presets, actions, color
  tables, descriptors, a JPEG XL file -- each fixed and its input read again by
  `tests/test_v091.nim`; what it kept, read again by the readers built as a
  32-bit program (`libfuzz.sh -32`, WebAssembly's size of `int`), found
  thirteen readers more whose sums overflowed there.
- **32-bit:** `tests/run32.sh` runs the tests as 32-bit programs, where an
  `int` is as small as WebAssembly's: a number that only fits in 64 bits
  (a checksum, a color's weighted sum, a file's size) shows up there.
- **Memory checked:** the tests also run under AddressSanitizer, UBSan
  and LeakSanitizer (`--cc:clang -d:useMalloc
  --passC:"-fsanitize=address,undefined" --passL:"-fsanitize=address,undefined"`,
  `LSAN_OPTIONS=suppressions=tests/lsan.supp` for what Nim's runtime keeps
  for each thread), without a report. `tools/writecheck.py` finds the shape
  of code Nim 2.4.4 still leaks with (a `var` or `result` filled in a loop
  and then given another, the first never freed): none in the kit or the
  apps, on every push; `tools/addcheck.py` the shape Nim 2.4 (2.4.2, 2.4.4)
  reads freed memory with (`s.add s[^1] + x`).
- **Threads:** work on worker threads never shares state with the UI
  thread except through a locked queue; results are handed over at the
  start of a frame. A file that changes or shrinks while it is shown (a
  log rotated) is read safely.
- **Updates only from you:** `retroui/update` installs nothing that your
  key did not sign (Ed25519), and only the download whose SHA-256 was signed.
- **Files written safely:** settings, PDFs and pictures are written to a
  temporary file and moved into place; file jobs leave no half-written
  file when cancelled and never follow links out of a folder they delete.
- **No exceptions out of the UI:** the widgets clamp what they are given
  (negative sizes, NaN, empty lists, a selection past the end) instead of
  raising.

## Tests

The tests swap the screen for a fake driver that plays back scripted
mouse, keyboard and touch input and keeps the pixels, so no window is
needed. `nimble test` runs them all, as many at once as the machine has
cores (`sh tests/runall.sh`: each in a temporary folder of its own, a log
each in `build/tests`; one that fails among the others runs again alone,
and is named "flaky" when it passes then; `RETRO_REPEAT=5` runs every
test five times to find them, and the nightly workflow runs them three
times); `nimble fuzz` runs the fuzzers.
`sh tools/cicheck.sh` runs what GitHub's CI runs, here, and
`sh tools/warncheck.sh` checks that the kit's own files build without a
warning as every system builds them (Linux, Termux, an Android app,
Windows, macOS, iOS, the web with threads and without), and the examples
and the tests too. A few need what a fake cannot be and are skipped
without it: an X server for `test_x11present` (Xvfb has the Present
extension) and `test_gpuframes`, which reads back the window Vulkan showed
(lavapipe, Mesa's Vulkan on the CPU, and ImageMagick's `import`);
`test_vkwindow` and `test_vkupload` have the GPU renderer draw with Vulkan
(lavapipe too), `test_angle` through EGL found as ANGLE's would be, and
`RETRO_TEST_GPU_API=vulkan` runs any GPU test the Vulkan way (`d3d12`,
`d3d11` on Windows or under Wine, with `test_gpuwindow`; a page's
`?testgpu=webgpu`, 0.99.6).
`test_golden` (0.99.3) draws the controls in three looks, text, pictures
and masks, charts, frosted glass and a lens and compares them with the
pictures kept in `tests/golden` -- on the CPU, with OpenGL and with Vulkan
(within 2 levels a color); a change to how the kit draws makes them again
with `RETRO_GOLDEN_WRITE=1 nim c -r tests/test_golden.nim`, looked at
before they are committed.

**The device check on Android's emulator** (0.99.3,
`tests/android/devicecheck.sh`): a soft keyboard's digit sent as a key
typed, a page under the app's drawing and one over it on the screen with
the app's drawing on them (each color counted in a screenshot), the window
resized while a video plays under the drawing (in the emulator a web page:
its own decoder froze it there, 0.99.31), the window read the way a
screen reader reads it (uiautomator) while views come and go, a page of
posters scrolled on the GPU -- the same pixels as drawn whole, its views
moved, its frames a second -- and drawn again by Vulkan.

**Every app on Android's emulator:** the systems workflow builds the main
apps for the emulator (`nimble emuapks`) and `tests/android/apps.sh` opens
each on Android 11, 15 and 16 -- with nothing allowed, then with every
permission -- turns the screen both ways, puts it away and brings it
back, drives it with the monkey (random taps and keys, the same each
time), and fails on a crash of Java or of the native code, with the
screens, the log and the app's own fault log kept; a native crash's
frames are named (the emulator's APKs are built `--debuggable`). The live
check presses Back once it is done, as people do, and fails when Back never
reaches the app (Android 16 sends it to the app's Back listener, not as a
key).

**Every app started for real:** `sh tests/smoke/run.sh` (on Linux without
a screen: `xvfb-run -a sh tests/smoke/run.sh`) builds the apps and starts
each in a home of its own with `RETRO_SMOKE=14`: the kit measures the
first frame, then 3 seconds untouched (the frames and the processor's
time: an app at rest does next to nothing), then clicks, keys, the wheel
and typing until the time is up (on X, xdotool's real input too; it opens
no other program: `openUrl` and `openFile` say false). A fault, a crash,
a hang or an app busy while untouched fails it; a line
for each app goes to `build/smoke/results.txt`. The systems workflow runs
it on Linux, Windows and macOS. `RETRO_SMOKE_SEED=n` drives an app another
way (other clicks, other keys).

**Every app worked for an hour:** `sh tools/soak.sh [minutes] [apps]`
(`xvfb-run -a` on Linux without a screen) gives each app the smoke run's
random input for an hour (`RETRO_SMOKE_STAY=1`: an Exit or a close box
clicked does not end it) and samples its memory every 20 seconds, as on a
phone of 2 GB (`RETRO_DEVICE_MB`: the caches' budgets follow it). What it
judges is what the app holds: each time its caches let go of what can be
made again, then its memory allocator says what is still held (`heapHeld`),
less what the app holds on purpose and knows the size of (`heldAccounted`:
Retro Atelier's open images) -- not what the system shows as used, which
keeps memory let go of and not taken back. An app that holds more than
16 MB more at the end than half way in, or that faults, fails. The nightly
workflow soaks ten apps for an hour each.

**A live stream watched for minutes:** `xvfb-run -a sh tests/streamsoak/run.sh`
makes a live HLS stream with ffmpeg (720p, 25 frames a second, a tone),
serves it on 127.0.0.1, watches it in a `videoView` for four minutes
(`SOAK_SECS`) and samples the memory every 10 seconds; more than 60 MB a
minute after the first minute (`SOAK_MB_MIN`) fails -- GStreamer's own
player grows 12 to 16 MB a minute here. Needs ffmpeg and GStreamer's good,
bad and libav plugins; the nightly workflow runs it.

**Every app driven by its controls' names:** `sh tests/drive/run.sh`
starts the apps with `RETRO_DRIVE` and clicks every tab, opens and closes
every menu, asks after each step that the app is still there, then closes
it by its close box (see [The inspector and the
driver](#the-inspector-and-the-driver)); on Linux, Windows and macOS too.

**On every system, with its own drivers.** `tests/live/livecheck.nim` opens
a real window and goes through pages of the guide by itself -- controls, a
grid, a chart, HTML, an open menu, a dialog -- saving each frame, then
shows a page in the system's browser engine and talks to it (`webRun`,
`webPost`, `retro.post`), and writes `results.txt`. GitHub Actions
(`.github/workflows/systems.yml`, on a push to `main`) runs it on
Linux (Xvfb, WebKitGTK), Windows (WebView2), macOS (WKWebView), the iOS
Simulator and the Android emulator, with the tests made for every system
on Windows and macOS; `tools/live/compare.nim` checks every system's
frames against `tests/live/ref`, made on Linux: the kit draws the same
pixels everywhere. The pictures, the results and the differences (in red)
are kept with each run. After a change to how one of those pages draws,
`sh tools/live/makeref.sh` makes the reference again.

The same workflow checks what has no window of its own to test with a
fake: the Wayland driver on sway with no screen (`tests/wayland/run.sh`,
100 % and 150 %), the screen driver with a file as the screen
(`tests/kiosk/run.sh`), the GTK 4 driver on Xvfb with the CPU's frames and the GPU's
(`tests/gtk4/run.sh`), the terminal driver in a real kitty (`tests/term/kittycheck.sh`, 0.99.35:
its pictures read off the screen), the 3D view on the GPU against the CPU
(`tests/gpu3d`), an app as a web page in Chromium (`tests/web/run.sh`), the
headless tests as 32-bit programs (`tests/run32.sh`: an `int` as small as
WebAssembly's), and the store packages with the tools of others and the
systems themselves (`tests/store`).

Every night (`.github/workflows/nightly.yml`) the headless tests run under
AddressSanitizer and UBSan, the fuzzers run for long under them, every
reader runs under libFuzzer (`tests/fuzz/libfuzz.sh`), the tests run as
32-bit programs under UBSan and as WebAssembly under Node
(`tests/web/node.sh`). `.github/workflows/devices.yml` runs the live check
on real phones (Firebase Test Lab) and on a Raspberry Pi when they are set
up; on Windows, UI Automation reads the controls and presses a button as a
screen reader does (`tests/access/windows.ps1`). `.github/workflows/strix.yml`
(by hand) and `sh tools/strix.sh` run Strix's AI agents over the code, in
a sandbox: the security holes they can show, each with its proof.

| Test | What it checks |
|---|---|
| `test_widgets` | clicks, slide-off, default button, typing and the clipboard, Tab and Space, mnemonics, lists, modal dialogs, pixels, frame skipping, hover (mouse yes, finger no), Back versus Exit |
| `test_business` | dates, number formats, sorting; the grid (selection, multi-select, sorting, editing, resizing, every cell kind, cell colours, record indicator, totals); tree; icon view; calendar and date picker; check list; number fields; auto-complete; splitter; dialogs |
| `test_text` | fonts (FreeSans the tests' default, its Arabic its own, its real bold, oblique and bold oblique, GPOS kerning, crisp stems at 100 %, 125 %, 150 % and 2x, Arabic joined in every face and in a font file, the settings of before), Arabic joining and lam-alef, bidi order, the rasterizer, sizes, rows, `spring`, `adaptive`, forms, page scrolling both ways with the standard scroll bars, Tab scrolling into view, Markdown (right to left in Arabic: lists and tables), the wrap that carries a line's width on (`LineMeter`) giving the very lines of the one that measured each line again, for 7,800 paragraphs and widths |
| `test_bidi` | the bidi algorithm against Unicode's (a corpus of Arabic, Persian and mixed lines, explicit embeddings and isolates, every line of Unicode 18's BidiTest and BidiCharacterTest: 861,948 cases), the joiners, Arabic in text boxes and the rich editor (caret, marks, Backspace and Delete, selections, the clipboard; a colored piece of a word as wide as the word whole, in FreeSans and FreeSerif), PDF read back in reading order, right-to-left Excel sheets, the Arabic interface's text boxes and charts |
| `test_uifonts` | the font choices and their settings words, a .ttc collection read and used as the UI's font, the canvas's font names, every character of the kit's strings and the Arabic translations in the fonts |
| `test_sansarabic` | FreeSans the default font where the system's is not read (the tests), a paragraph's and a large number's text in it too, FreeFont's three to choose and no other built in, a look kept with Suhar App FreeSans; FreeSans's Arabic (RetroSans's) its own in its four faces, joined, by its tables, its bold heavier, a letter it has not drawn (Thai) from FreeFont, the symbols the kit names drawn; marks whose outline crosses the baseline drawn where they go (by the font's GPOS and by the kit without one); a font with Arabic and GSUB's joining but no presentation forms drawing its own Arabic, joined; tall lines for vowelled Arabic, and text as tall as its marks (`inkReach`: a large vowelled line's ink all in its place, the interface's Arabic its line's height); `setRightToLeft` mirroring the layout, `setRtlInterface` the text alone, an Arabic paragraph in an English interface set from the right; one variable font file as the UI's font, its bold the font at weight 700, and a font's optical sizes (narrower letters at 64 pixels than at 12; `opticalSize = false` the font's own) |
| `test_input` | every kind of input on the widgets that take it: the slide switch, the tab strip, chips, the bottom bar, the menu key, the mouse's side buttons, a tall dialog on a touch screen |
| `test_files` | listings (quick and full), natural sorting, copy / move / delete / zip / unzip jobs with conflicts, links and cancelling, JPEG decoding, big text and hex files, worker threads, what the window asks of a disk answered on a thread (`later`: six questions held up by pipes nobody writes to hold up neither the window nor a folder's listing), thousands of damaged files, zip bombs, names that climb out, a FIFO and /dev/zero left as they are by a copy, a move and a zip (said, the rest done) |
| `test_apps` | settings rows, appearance, avatars, steps, pages, banners, the bottom bar, the folder model, the file list, thumbnails, the preview, text and hex views, properties, file jobs |
| `test_explorer` | drag and drop (mouse, Ctrl, Esc, a finger held then moved), drops and the jobs and undo they lead to, the tab strip, the path bar (clicks on folders, the folder menus, typing, suggestions), names first and then sizes, balloons |
| `test_docfs` | another app's folder through a fake documents provider: "Allow access", listing, reading and writing, renames, every file job in and out of it, undo |
| `test_records` | masked fields (typing, pasting, Arabic digits), the record navigator by mouse and keys, date ranges, the dual list, the property grid, the tree grid, the wizard |
| `test_desktop` | MDI windows (moving, sizing, min / max / restore, the control menu, z order, Ctrl+F6 and Ctrl+F4, cascade and tile, clicks blocked under windows), find and replace, hot keys, the About box |
| `test_charts` | every kind of chart with odd data (empty, NaN, negative, huge), axes, legends, tooltips by mouse and keys, events, CSV reading, PNG export |
| `test_planning` | the kanban board, Gantt, agenda and org chart by mouse, keys and finger; KPI tiles |
| `test_mapview` | the built-in countries, lookups, values, markers, routes, zoom and pan, hits |
| `test_windows` | windows besides the app's own: opened, drawn, their input, closed by their button or by not being drawn, a dialog where the system has one window |
| `test_capture` | the camera and the microphone without either: a webcam's YUYV picture turned into pixels exactly, a recording's WAV header, the view and the recorder saying plainly there is nothing |
| `test_mediasession` | the app's MPRIS player on a session bus of the test's own: its state and track as a desktop's applet reads them, the applet's buttons coming back in `mediaKeys` |
| `test_view3d` | meshes, OBJ and STL (text and binary), the camera, picking, rendering |
| `test_htmlview` | the HTML parser, entities, nesting, tables, pictures, links, `htmlToMarkdown`, the web view's fallbacks, its talk with the page (messages, scripts' answers, allowed hosts, zoom, Forward) through a fake system; the page's calls to the app (`webBind`: typed arguments and answers, defaults, failures, streams, events, a frame's and another site's refused, `webTrust`) and their TypeScript; the block list as WebKit's rules and Android's; the kit's scroll bars of a page (`webScrollBars`: the view narrower, the arrow scrolling the page, the bar following it) |
| `test_media` | WAV decoding and encoding, tones, GIF frames, the video and animation widgets without a device |
| `test_native` | loading libraries and functions, the cross-platform calls, neutral answers where there is no such thing |
| `test_photo` | the image engine: blend modes, layers, undo and cancelled steps, the selection and channels, Quick Mask, paths, every painting tool, transforms, color modes, every filter and adjustment, .rpd / PNG / JPEG / BMP files |
| `test_canvas2d` | the Canvas 2D API: paths, fills and strokes, transforms, gradients and patterns, text, pictures, clipping, compositing, against expected pixels |
| `test_pdf`, `test_report` | the PDF writer (structure, fonts, pictures, cross-reference table), templates, HTML reports, page breaks, repeated headers, totals, previews |
| `test_apk` | the APK tool's SHA-256, CRC-32, deflate and PNG; `androiddex.nim` made from the Java there is now (`classesDexOf`); the playback service in the foreground as it is made and on every start, a stop before it waiting for it; the picture in a surface view in the window (a free window's frame), the views over it, a screen reader's boxes and the touches moved by its place, a touch beside it left to the frame, the insets the picture's; the App Bundle's proto manifest and resources, its JAR signature (checked with `jarsigner` and `bundletool` when they are there); `--java`'s manifest.txt read, nested and merged into both manifests, a bad line refused; the permissions read from an app's C, Nim 2.4's function names and 2.2's |
| `test_store` | DER, certificates and their subjects, JAR signatures, Authenticode (the digest, the checksum, signing again, a time stamp from an authority made with OpenSSL), MSIX (ZIP64 records, the block map's blocks one by one, the signed digests rebuilt by the test), macOS: the `.icns`, the code directory read back page by page (one architecture and universal), the sealed resources, the `.ipa`; `osslsigncode` and `rcodesign` when they are there |
| `test_tilemap` | the street map: tiles of every kind of source, the cache, dragging, zooming, markers and shapes, the services' answers (places and routes of each), polylines, GCJ-02, GeoJSON, vector tiles decoded and drawn, PMTiles and MBTiles read and written |
| `test_system` | `retroui/system` on Linux: what answers and what says false, the autostart entry made and taken away, the answers of a page and of phones read right, speech when a voice is installed; `retroui/admin`'s words for sh, Windows and AppleScript, and its answer with no polkit; GNOME's settings read, a folder watched (made, changed, removed), the clipboard's pictures and the desktop's shortcuts with no driver, the app installed for the user and taken away, the Linux packages |
| `test_update` | Ed25519 against RFC 8032, signatures checked (a byte changed, another key), versions compared, an update found, checked and downloaded from a small server, a changed file or update file refused; a file's pieces, and an update made of the pieces the old file holds and of one request for the rest |
| `test_fontsoption` | `-d:retroFonts`: the faces left out drawn with FreeSans, or read from a folder of their files |
| `test_gltf` | glTF read and written, the car's parts moved, turned, hidden and tinted, its clips (linear, step, cubic), shapes and bones, a picture on a surface (unlit), damaged files refused, Blender's `.blend` when Blender is there |
| `test_sysmon`, `test_taskman` | what the computer is doing: a sample's numbers in their ranges, this program among the processes with its start time, the reading thread, a child given another priority and ended, an id that is another process's left alone, the autostart entries turned off and on, a socket of its own among the connections, the history on disk, the live graph's frame with a new value; Retro Task Manager as a program -- the list and the selection kept on the same process as samples come, search and sort, the graphs, the other pages, paused |
| `test_board`, `test_boardapp` | the whiteboard: ink, shapes, arrows held by shapes, typing, undo, files, PDF, the memory kept; Retro Board as a program -- its docked panels, Tab, the panels kept between runs, Zen and View mode and the button that leaves them |
| `test_xmpp` | chat on XMPP with a small server of the test's own: signing on, the account's archive found, a page of it (yours and theirs, in order, with their archive ids), a forged answer from someone else left out; a port where nothing answers |
| `test_omemo` | OMEMO: X25519, Ed25519 and HKDF against the RFCs' vectors, XEdDSA (the identity's X25519 key and its signatures, keys of both signs), AES-GCM, protobuf; two devices talking (a session from a bundle, answers, messages out of order, one twice, a changed one, one not for this device, the store read back from its file), trust (a verified device: only it), a bundle not signed right; files (aesgcm://) |
| `test_access` | the screen readers' tree: every control's role, name (from the label before it), value, state, place in its list; the grid's headers, rows and cells, the tree's levels, the check list, the calendar's days, charts; presses, text, values and focus asked for, done by the next frame; nothing made without a screen reader |
| `test_atspi` | Orca's side on a real X server and AT-SPI bus: the window's objects walked, text put in a box, a button pressed, the focus moved and its event heard |
| `test_uia` | (Windows, also under Wine) the UI Automation provider: the tree a client reads, names, the patterns (invoke, value, toggle, range, selection) |
| `test_inspect` | the inspector: its panel over the app, why each frame ran (the input, the line that asked: `ui.redraw = true`, `wakeIn`), where the last frames' time went (the profiler on while it is shown, off when hidden), the control under the mouse and found by name, F12; the line of the test that made the control under the mouse, the editor command Ctrl+F12 runs (0.99.34) |
| `test_drive` | the driver: a client in the same program finds controls by name, clicks, types (Arabic too), presses keys, sets values, waits for a control and for its going, opens a drop-down past a default button with Enter, closes the window |
| `test_sevenguis` | the 7GUIs example driven by its controls' names: each task as its rules ask (the flight booked only when the dates allow, the timer stopping at its duration, CRUD's filter, the circles' undo, the cells' formulas and their cycles) |
| `test_navigator` | Retro Navigator's places: what the Location box goes to (an address, a host, a file that is there, words searched for), the key, the bookmarks kept, the pages of a session, the history kept and what the Location box suggests; its shield: secure addresses (not on the local network), the ad and tracker hosts and patterns, a block list imported (hosts files, `||site^`), its settings and the sites ads are allowed on, its script; the pages' looks (Modern, Classic, Plain, the 3.1 scroll bars) |
| `test_retrodns` | Retro DNS: its 47 servers well formed, the user's own kept as CSV, the VPN's settings (the servers it goes on to, the block list as typed: remarks, a hosts file's lines, exceptions), the scripts that change a computer's DNS (Windows, Linux, macOS) made of checked addresses only whatever a CSV holds, PowerShell's encoded command, the profile of encrypted DNS for macOS and iOS; the encryption chosen (HTTPS, TLS) |
| `test_dnsapp` | Retro DNS's pages on a phone and a tablet: the state at the top of DNS, the fastest servers numbered and one tapped, a server held (its menu: Add to Favourites), Favourites' Edit and Done, Activity's names (the newest first; one held, Blocked and Unblocked), the state and the sections down the left on a tablet -- every page in every look, light and dark, and Gloss Onyx |
| `test_jobs`, `test_undo`, `test_pages`, `test_typeforms` | jobs on workers (values, progress, failures, cancel, more jobs than workers); the undo stack (typing merged, the saved state, a change after an undo, Ctrl+Z / Ctrl+Y, the limit); pages pushed and popped by Esc and Alt+Left, sliding in, `listDetail` side by side, `animated`; forms of an object's fields with their pragmas' rules, captions from names, typing into one, a grid of them sorted by a header |
| `test_uistrings`, `test_codeedit`, `test_feeds` | `retrokit strings`' scan of an app's texts (comments and long strings left out, `trn`'s two forms), the file written, filled and written again with the translations kept, Arabic's six forms; the code editor (indent kept, Tab, Ctrl+/, its undo, read only, Nim's colors); RSS with the iTunes and Podcasting 2.0 tags, Atom, OPML both ways, dates and lengths as feeds write them |
| `test_downloads` | `downloadFile` against a server of its own (`tests/dlmock.py`), on every system -- WinHTTP on Windows, no program started: a file whole, a redirect, a 404, a download gone on with from its part, no server, `stopDownload`; on the thread that draws, the busy box ticking while it waits and its Cancel ending it |
| `test_tray` | the tray icon on Linux: the app's StatusNotifierItem on a bus of the test's own, registered with a stand-in tray, its title, picture and menu as a tray reads them, a click and a menu item coming back as events, the icon gone with a frame without it |
| `test_grow` | Grow without a window: the plan's numbers, the main button at the page's foot, the result's timeline played to its end (every bar risen, the coin, the goal felt), Back |
| `test_looks` | what a control takes to look different: the accent button, a text style and a height for buttons and number boxes, groups with a title strip, options in boxes, the gauge in bands and the range bar, a tool bar's line and space, `withTheme` and `withTextStyle`; Gloss's bars in the scheme's colors (Gloss Dark's black, Dusk's purple), the status bar darker than the top bar, `MobileStyle`'s own colors and `withMobileStyle` -- and the 39 colour schemes, each one's text readable (4.5 to 1) on its window, fields, buttons and highlight; the Glass, Gloss and Harmony looks, each with its own schemes (a button's corners rounded off, a check box and a switch that are on in the highlight; Classic in the high-contrast schemes); Harmony flat (a button a veil over the window, a card the field's white, a page's bar the window's color); a font list's order (the fonts used last, then A to Z); docs/customizing.md's own samples |
| `test_bmi` | BMI Studio without a window: the numbers in both unit systems (classed as shown), in the Glass look Calculate BMI the default button, a capsule in the accent and then in the result's class colour, the units' segmented choice, a dark scheme taken by the bands and the button, the dial and the bar of classes as a screen reader reads them, a phone's layout with its bar |
| `test_hangwatch` | the table of a program's procs read and a place in the program named by it (a Windows window that stops answering writes the procs its thread is in); no watch elsewhere |
| `test_photobook`, `test_photobookapp` | text that keeps out of holes (lines on both sides on one baseline, columns), Text Wrap in a document (box, shape, jump, sides, undo, saved), page numbers in text, books: sides and margins bound either way, numbers in every style, master pages that follow, masters based on masters (the other's layers under their own, on the master too, never round, saved, let go), text through added pages (every word once), the book's file and PDF, damaged books refused; Retro Atelier's books headless: pages turned, masters, a number typed in, Autoflow, Text Wrap, save and open, the workspaces, the Move tool's box; snapping to a page's margins, columns and baseline grid, text on the grid following Document Setup; New Drawing and New Book, Image Trace, Convert to Shape and Make Blend in the app; export by pages and spreads (PDF, JPEG, PNG, a range); tables, charts, maps, Fitting and Frame Options, More Shapes and Shape Options, Resize for, Brand Kit, Photo Grid, Text Effects, Recolor, Shape Builder, Freeform Gradient (Cancel leaves it as it was), Check Document and the command list in the app; anchored objects; threaded frames on a page and across pages (a box's own words to the story's end, one put in between, the thread broken); in the app: footnotes, ligatures, the table of contents and the index, Data Merge, Find/Change and the Story Editor, the gradient mesh and anchors, the perspective grid (drawing on a plane, a handle dragged, Attach to Active Plane, Define Grid live), threading by the ports (loaded text, a new box, a double-click breaking it, Esc), Text Frame Options and Auto-Size (a template's heading growing with its size), Apply Brush to Path |
| `test_imagetrace` | Image Trace: a picture traced looks like it (under 2 % of it differs; holes and corners kept, specks left out, curves not stairs), black and white, grays, side by side, transparency, a big picture traced smaller and scaled back, noise in under 8 s, the SVG read back the same; Pencil Sketch; every preset and template of a new drawing or book made |
| `test_outlines` | type made shapes (at 120, 36 and 14 px they draw what the type drew; colors, faux bold), blends (point by point, walked along, a hole shrinking away, Smooth Color's steps, eased), the twenty live shapes (in their box, closed, their numbers kept), Shape Builder's regions joined and taken away, freeform gradients (each color at its point, saved); the gradient mesh (each color at its point, a point moved bending the colors) |
| `test_infographics` | charts of every kind as SVG (bars where their numbers say, stacked, pies adding to a turn, radar, legends, labels with decimals and Arabic digits, right to left, themes), placed as shapes and type; maps (regions, projections, values on a scale, names, themes), their settings back from JSON, the numbers from a table |
| `test_diagrams` | diagrams placed as shape and type layers in one group that gives back what it was made from (a family tree, a dendrogram, a timeline, a numbered list, a note, a title, each inside its box); a tree's highlighted boxes in the accent, a stack under its parent and beside its line, a tree too wide made smaller; a timeline's dot a date, a date for each side; a list's numbers in Arabic-Indic digits or as typed; a note's labels on one baseline; a title's rule; a carousel of eight slides in its paper, its groups side by side, its page numbers on the canvas and in an exported slide; a .rpd keeping small layers only where they have pixels, read back the same |
| `test_idml` | IDML: a book as the package (its parts, well-formed XML, spreads, masters with the page number, stories, shapes, linked pictures) and read back; one document; a damaged package refused; Check Document's findings (text that does not fit, a missing font, a coarse picture, an empty frame, hidden layers); ligatures, footnotes, real tables, Auto-Size and columns, threaded frames written as one story and read back threaded |
| `test_photocc` | today's features made offline: Layer Cleanup, layers renamed by what they hold (Sky, Grass, a red shape at the bottom right, a group by its layers), Find/Change's Object search and Change All (by fill, stroke, weight, opacity, kind, name, Object Style; undone), Graphic Styles (given, its outline kept, saved, undone), an artboard's paper, Gradient Feather, Harmonize, Colorize, Content-Aware Expand, artboards (made round a canvas grown for them, moved with their artwork or alone, copied with it, undone and redone, rearranged in a row and a grid, fitted to their artwork, renamed, reordered, kept in the file, deleted, a rectangle made one, the empty ones deleted, an old file's artboard groups made artboards; as pages: `<#>` and `<##>` their numbers, numbered from another, undone, facing in spreads, rearranged as spreads, placed under and beside another, snapped while dragged, type moved onto another, page numbers outside, kept in the file), Dynamic Text, the locks and linked layers |
| `test_photospeed` | shape and type layers light: thirty of them on an A4 page at 300 ppi under 200 MB; the composite the same with and without mixing each only where it drew (modes, opacity, masks, clipping, groups, effects, the sampled view); five copies of a layer painted in a corner of a 4000 x 3000 picture under 60 MB; the layers under the one painted on kept mixed giving the same pixels as mixing them all; idle layers parked small (in memory and on the scratch disk) and opened out unchanged |
| `test_booklists` | a book's table of contents from its paragraph styles (each a level) or its type's size, in the pages' order, a master's text left out; the index's words on their pages (whole words, any case, Arabic with or without its marks), sorted; both as text boxes, their numbers at the edge after dots; hyphenation's own words |
| `test_datamerge` | Data Merge: the fields a design asks for, a row's values in its text, a picture in each frame named for it, the design left as it was; a PNG or JPEG a row, named by a column (made safe, made unique) or numbered |
| `test_textsearch` | Find/Change: GREP patterns (digits Arabic-Indic too, classes, groups, either-or, counts, the fewest, line and word edges) in characters, changes with their groups keeping the styles, plain words in any case or whole, the story editor's edit keeping the styles, a pattern that cannot be read refused; a glyph in a font found and changed to another in a font of its own; the queries it comes with at work, saved queries kept as JSON |
| `test_headless` | a program without a window: frames drawn in memory, a click given as a person would, the picture of what it drew; a label that ends in ':' wrapping with its field |
| `test_frameprof` | the frame profiler: off, nothing kept; on, each frame's spans (the app's code, finishing, on the screen, the CPU's drawing, a Markdown text laid out, a picture's composite, an app's own inside its code) and counters, the last 120 frames kept and summed up, the Chrome trace a JSON array of spans and counters |
| `test_script` | an app run by `RETRO_SCRIPT`: clicks, typing, a key, a wait for a control done in order, `RETRO_SNAPSHOT`'s picture written and the app ended; a step that fails names itself and ends it with 1; a script that is not one, 2 |
| `test_flows` | on a clock of its own: a flow goes on at the end of a frame; a question answered (Esc: the last button); a wait until something is so, a pause, work on a worker and its value; a file picker cancelled; a closed window's flow dropped; one that fails ended, the others going on |
| `test_fontfolders` | a folder's fonts offered and its families named, taken away with it, a font put in while the app runs found, fonts chosen kept in "Your Fonts", a font read through `fontReader` the first time it draws |
| `test_aivector` | vector art from words: what the service is told (the kind, the colors), the SVG found in an answer's words and kept to shapes (no script, picture, link, event, style or paint from elsewhere), placed as shape layers, asked of the test's own service |
| `test_aichat` | a conversation against a service of the test's own: OpenAI's and Anthropic's requests and answers (tools, calls, results, a picture), a tool called, one that asks first allowed or denied, two calls in one answer, a tool done frames later, the rounds limited; the assistant's panel and its Allow; a picture made and one changed through a mask, at the sizes asked |
| `test_mcp` | the driver's picture of the window and the app's own tools, a command run from inside the app, the assistant's tools that work the controls, the MCP server: initialize, the tools listed, a control clicked, read, pictured, the app's tool run |
| `test_mailassist` | Retro Mail's Assistant tools on a store of the test's own: the Inbox, its unread, a search, a message read without what it quotes, a reply and a new message opened (not sent), a message marked; the service from the kit's settings or an older key |
| `test_llm` | five small models of random weights, one of each kind (Llama, BitNet b1.58, BitNet, Qwen 2, Qwen 3; F16, Q8_0, Q4_0, I2_S, TQ2_0, TQ1_0): each kind's rows with and without AVX2, the scores token by token and the greedy answers against numpy's, the byte-pair tokens against Hugging Face's tokenizer, SentencePiece's, the conversation forms, a conversation kept, texts as vectors, the text in whole letters, files that are not models |
| `test_nnet` | ONNX models run in Nim: four graphs of random weights -- convolutions grouped, strided, dilated and transposed, a Conv and its Relu in one pass, pools past the edge, attention, normalizations, the shape operations, resizing nearest, linear and cubic, DFT -- against onnxruntime's answers (`tools/gennet.py`) |
| `test_vision` | pictures through models: the text detector's boxes (joined, the smallest rectangle, grown), the reader's answer (CTC), Arabic in its written order, `readText`, `subjectOf` and `depthOf` with stand-in models, stopped |
| `test_devicemodel` | this device as an AI service: the conversation and its tools as the model reads them, its calls read back, its answer as OpenAI's, a chat answered and stopped; a model downloaded (a file address), stopped and gone on with, its checksum checked, a damaged one refused, deleted; a model of several files, two out of an archive; search by meaning; the store's window and the AI Connector's form |
| `test_forcegraph` | a graph laid out: linked nodes near their length, the others apart, a pinned node where it is put, the same layout every time, 1,500 nodes settled; the control on a clock of its own: frames while it moves and none once settled, a node clicked and dragged |
| `test_motion` | on a clock of its own: a spring keeps its speed when sent elsewhere and is the same at 8 and 40 ms a frame, a bouncy one goes past and a smooth one never does; a box in and out (turned back half way: no jump); a box the layout moved glides, a scroll does not; dragged, thrown and let go to the nearest point, or back; rows one after another, again after a while; a fixed step's whole steps, no more than its most; less movement at the end at once; no frame asked once all is at rest |
| `test_perspectivegrid` | the perspective grid: the planes meet where they should (two points and one), go back to their points, a path laid on a plane (its corners kept, the far side shorter, a curve cut and still on it), refused over the horizon; a painted layer laid on a plane and undone |
| `test_pathbrush` | brushes along a path: Art from end to end as wide as asked, round a corner, Pattern and Scatter copies counted and turned, a closed path, drawn |
| `test_photoparity` | Retro Atelier's 5.4 additions through its menus and its window's input: every new filter by its menu name (changing the picture, undone), Lens Blur's depth sources, Light, Pattern Overlay, Matting, Pattern Preview and the Pixel Grid; the drawing program's tools (Group Selection, the shape Magic Wand and Lasso, Smooth, Path Eraser, Join, Eraser, Scissors, Knife, the Paintbrush, the Blob Brush, Width, Arc, grids, Flare, Mesh, Perspective Selection), Appearance, live effects, Repeat, Transform Each and the Eyedropper's look; paragraphs in formats of their own while typing, the Justification, Keep Options and Span Columns dialogs (Preview, Cancel, OK), Text Frame Options' inset, vertical justification and balance; Next Style, nested and GREP styles, Paragraph Style Options, Object Styles; Check Spelling and Dynamic Spelling; hyperlinks, destinations, cross-references, text variables and bookmarks; Place Linked, the Links panel's states and File > Package (the document, its pictures, fonts, IDML, PDF and report) |
| `test_textcompose` | each paragraph its own format (kept when paragraphs are split and joined, an empty last one's, saved), the Paragraph Composer's even spaces, glyph scaling and letter spacing, Keep Lines Together, Keep with Next and Start Paragraph, Span Columns (the columns above balanced) and Split Column (right to left too: in the box, the first at the right), Balance Columns, Inset Spacing, Vertical Justification, nested styles (words, up to a letter) and GREP styles; nested line styles (repeated, a nested style over them); Roman Hanging Punctuation and Optical Margin Alignment (a quote out of the box's edge, a justified line out by its period, Ignore Optical Margin, a right-aligned line, saved); tab stops (left, centre, right, on a decimal point, past them every two ems, leaders, right to left and its decimals, a Right Indent Tab, saved) |
| `test_hyperlinks` | hyperlinks kept with the text; text variables (the file's name, the date, a running header, a cross-reference in a document and across a book's pages, saved and read back; the Hijri date as Umm al-Qura has it, in English, in numbers, the Arabic date with the Levant's months, a date format of its own); the PDF's links to an address, a page and a destination, and its bookmarks under bookmarks |
| `test_simd` | the four- and eight-lane kernels give the plain loops' pixels, with AVX2 and without: the mix over opaque pixels and over any pixels (masks, clipping, Blend If, opacity, fill; every separable mode), the tables' lookups and a CMYK proof exactly, resampling a flat color and keeping transparent colors out, Box Blur's means, a gaussian blur of a flat color |
| `test_simdkit` | the kit's own kernels give the plain loops' very bytes, with AVX2 and without: the UI renderer's fills, blends, masks and opaque runs; JPEG's inverse DCT (big values left to the loop, a block of its DC alone), its colors and 4:2:0 upsampling; PNG's five filters and the sums that choose them, Adler-32 and CRC-32; the camera's YUYV and video's luma; a glyph's coverage mixed in 16-bit lanes, every coverage through no table and two, with SSE2 and the lanes of any other system; a see-through span's one coverage (the mask's values); a picture's row mixed in 16-bit lanes and eight at a time (0.97), a blur's last step |
| `test_textchanges` | paragraph shading (the column's width or the text's) and borders, saved; conditional text (hidden, shown, under several conditions, saved, hidden as the document prints); track changes (typed and deleted, shown underlined and struck, accepted and rejected), notes on words |
| `test_mathtype` | equations as TeX writes them: variables in italic, sub- and superscripts, fractions, roots (a cube root's index), sums and limits with what goes over and under them, Greek letters, brackets as tall as what they hold, words; a source that cannot be read told |
| `test_flexlayout` | Flex Layout: rows and columns, reversed, justified, aligned and stretched, growing and shrinking, wrapping, gaps and padding, a box that hugs what it holds, saved |
| `test_publish` | EPUB 3 (the mimetype first and stored, the package, navigation, accessibility, a cover, fixed layout, right to left; a zip any reader opens) and web pages (each page as laid out, its text text, pictures with their alt text, one under another on a phone) of documents and books |
| `test_vectormake` | Global Edit (the shapes alike, each kept where it is, as big as asked), Live Paint's faces filled and kept as the shapes move, Intertwine's crossing, Pattern Options' tiles (grid, bricks, hexagons) repeating without a seam, Tidy Up's rows, columns and grids, Flex Layout on a group, Envelope Distort by a mesh and by an outline |
| `test_relight` | Relight's point, spot and sun lights (bright by the light, dim far off, warm where a warm one falls, the side of a mound toward the sun lit), Upscale (made smaller again: the picture it came from; its edges as sharp as the picture's), an object's shadow found and not the floor, the object or what is far off |
| `test_mockups` | each mockup a document: the design a Smart Object where it goes (bent round the mug), the light and shade over it mixed by Multiply, the scene round it |
| `test_designstyles` | a style on a design: colors to the palette by their lightness, big type in the heading font, the rest in the body font, locked layers left as they are; font pairs of the fonts there are |
| `test_aiconnect` | an AI service's requests (OpenAI's chat completions, Anthropic's Messages), its answers read, only the app's own commands taken, errors told; a service on this computer the whole way round; nothing asked with no service set; the key kept in the keyring, an older settings file's moved over and out of it |
| `test_mailauth` | who a message is from: RFC 8463's own example (Ed25519 and RSA) and messages another program (dkimpy) signed, in all four canonicalizations, verified here; changed after signing, a withdrawn or testing key, a body signed in part, a second From; the provider's Authentication-Results believed from its own servers only (Gmail, Microsoft, iCloud) and only the topmost; DMARC policies; the Public Suffix List, IDN, look-alike names; DNS over UDP and TCP against a server of the test's own |
| `test_mailsafety` | tracking pictures taken out (tiny, hidden, a tracking service's), tracking codes taken off links, links whose words name another site or that hide where they go, senders whose name or domain is a company's they are not, or a look-alike of a contact's |
| `test_dbcrypt` | an encrypted database: nothing readable in the file or its WAL, a wrong key or none refused, a byte changed on disk found, FTS5 and big rows, two connections, VACUUM, a rollback journal; an unencrypted file made encrypted and back, a crash between its renames put right; a writer killed five times (kill -9) leaves every transaction it finished |
| `test_mailkinds` | POP3, JMAP and Exchange (EWS, NTLM checked by the server against MS-NLMP's own numbers) against servers of the test's own; then Retro Mail with an account of each: the first sync, bodies, changes on the server, sending (a Bcc too), new mail on all three, a POP3 message deleted here gone from the server; a search said each server's way |
| `test_mimefast` | mail's text sixteen bytes at a time: base64, quoted-printable, UTF-8 checked and Latin-1 made UTF-8 give the plain loops' very bytes on thousands of inputs; how fast each is |
| `test_photoblurs`, `test_pathtools` | Average, Box, Shape, Smart and Lens Blur; the drawing program's path operations (erase, smooth, cut, knife, join, blob, arcs, grids, flare, the mesh's points); tangent and perpendicular Smart Guides, Replace Spine, Round Corners and Scribble |
| `test_handpass` | the hand pass: every tool of Retro Atelier's toolbar used through the window's input -- a click, Alt+click, a drag, Shift, Alt and Ctrl, a double click, the arrows, a finger's tap, drag and long press, a pen and its eraser -- nothing failing, and everything undone to the picture it began with (975 tries) |
| `test_systemfiles` | the system's own file picker behind the kit's file dialogs, with a made-up system: a document opened as a copy and written back when the app saves it, Save As where the picker said (asked before, or after the file is there), what cannot be written told |
| `test_svgimport`, `test_photosvg` | SVG drawn as resvg draws it (65 drawings: icons, flags, and one for each filter step, pattern, blending mode, mask and way of placing type), its text (runs, lines, along a path, the font found, letters in their own places, outlined, hollow, running down) and pictures (in the file, beside it, nowhere else) read, drawn -- on worker threads too -- and made layers; filters by numbers (linear light, a step's rectangle, noise, displacement, lighting); damaged files never a crash; a document written as SVG and opened again: the same layers by name, the same type, masks, effects, pattern fills, adjustment layers and blending modes, the same picture, the same file written twice; type as outlines |
| `test_podcast` | Retro Podcast without a window: a feed file followed (read by a job), an episode played from where it was left, the queue, Mark Played and Unfollow undone, OPML, the library saved and read back |
| `test_scale` | fractional scales (125 % to 300 %): controls and text the size asked for, lines on whole pixels, a change of scale followed |
| `test_touchsizes` | `RETRO_TOUCH` and `RETRO_CONTROLS`: finger-sized controls on a tablet's screen when asked, desktop and automatic sizes |
| `test_shm` | the frame drawn into memory shared with the X server and what the window then shows, with and without it (`RETRO_SURFACE=0`) |
| `test_designer` | Retro Designer: every example app read and drawn, each of their controls deleted and the file still Nim, every control of the Widget Box dropped into one app that compiles, moves, groups, events, properties, renames, undo, the lock on the file; several controls chosen with a box (and Ctrl, Shift, Ctrl+A) and a property set, moved, grouped and deleted on all of them at once; `windowBox`, `inert`, `showMenu` |
| `test_cff` | .otf fonts with PostScript outlines: each glyph drawn as the same TrueType font draws it, its advances, Arabic shaped the same, its faces named, a PDF made with it; what is not such a font refused; made TrueType once and kept on the disk, read back, made again when the kept one is damaged (0.97) |
| `test_fontkinds` | the other kinds of font file against the fonts they were made from: WOFF, a Windows bitmap font (each size a face, on the pixel grid, sharp at its size), PostScript Type 1 (outlines and advances as FreeSerif's, an accented letter made of two), a symbol font typed as Windows types it, CFF2 at its default, variation sequences (cmap 14), an Arabic font of before Unicode; all of them listed from a font folder |
| `test_commandhud` | the command search in a window with menus: its keys open it, every menu and submenu walked without being drawn, a few letters of each word find a command, Enter does it, the one done last first, a command that cannot be chosen now not done, Esc closes it |
| `test_lorem` | placeholder text: as many paragraphs as asked, Lorem Ipsum, Arabic (no Latin letters, Arabic-Indic digits) or the two in turn, three to five sentences each, neighbours not alike, the same each time; a few words; cut at a sentence's end |
| `test_proctexture` | Procedural Texture: formulas read and what is wrong with one said, each value and function, a channel left as it was, the shared value and the sliders, noise smooth and within 0..1, every preset read, clouds varying, the checkerboard's squares exact, the vignette dark at the corners only |
| `test_photoextras` | Retro Atelier 5.16's engine: every new filter keeps the size and changes the picture; Tone Stretch uses the whole range, Invert Channels inverts, Split Toning cools the shadows and warms the highlights, the adjustment layers with numbers, Hue Curves' Saturation vs Saturation; Bilateral Blur takes the noise and keeps the edge; the range masks and the four Compound Mask ways; the FFT there and back; a known shake found (angle, length) and taken out; a shift found exactly, six noisy frames stacked, a gradient made even; a 360 view put back; the relief's mesh; the ten live shapes in their box; letters turned, kept in the file; each Type on a Path effect kept and placing the letters elsewhere; Area Type's frame kept; the Scatter chart |
| `test_atelierextras` | Retro Atelier 5.16 as a program: SDR to HDR, a mask from the lightness and Compound Mask; Transform Selection, Copy CSS and SVG, Define Custom Shape kept, Delete All Empty Layers, the Measurement Log; Color Lookup Tables (the Invert layer's .cube), Zoomify, Save for Web's five formats, Layer to 3D's .glb; a 360 view edited and put back; Version History and Image Assets on each save; Play Action by name; Accessibility Check; Generate Background, Generative Upscale, Style Transfer from a picture, Rewrite, Generative Recolor and Text to Pattern against the test's own service; every new tool dragged on the canvas, every new command run; 5.17's: a text box sized by its handle (its letters as big, its lines flowing again), glyphs put with the feature that makes them, the brush's outline shown and gone, a color taken from anywhere in the window, a gradient's color stop made transparent in the picker, every tool its own icon; 5.18's: type and a shape moved whole by the Move tool while a selection is made (nothing to rasterize, the selection where it was), a layer of pixels its selected pixels; type in points at the document's resolution; a type size with arrows and a list of the usual ones |
| `test_photoleaks` | Retro Atelier lets go of a closed image: every command of the program (900 and more) run on an image of pixels, a shape, type and a selection, the image closed, no document left alive |
| `test_queries` | `retroui/queries` on a clock of its own: an entry two pages ask for loaded once, its value kept while it is loaded again (out of date, too old), a failed load tried again then told (its value before kept), a change put in at once, another type under a key another entry, one nobody asks for let go of |
| `test_backdrop` | frosted glass and masks: what is under a blur smoothed and lighter, its rounded corners keeping what is outside them, a mask's circle and a mask inside it; a change near a blur, far from it, of its tint and over it the very pixels of a whole frame; the GPU's frames the CPU's (3 levels at most apart), and its partial frames, at every buffer age, a whole frame's |
| `test_terminal` | the terminal: text, the 16, 256 and RGB colors (semicolons and colons), bold, underlined, inverse, struck; the cursor moved, lines and characters erased, inserted, deleted; a line wrapped and the lines scrolled off kept; a scroll region; the other screen and back; wide characters and the line-drawing set; the answers asked for (the cursor's place, what it is), the title; the keys as xterm sends them; a size changed; a shell in a pseudo-terminal -- its colors, its size, an exit code, what is typed answered; the view taking the keys, a word chosen with a double click and copied; found text (back and on, any case), its size bigger and smaller, a reset; kitty's keyboard protocol (its flags pushed and popped per screen, Esc, Ctrl, Alt and the keypad told apart, releases, every key as an escape with its text) and graphics protocol (RGB, RGBA and PNG, zlib'ed, in pieces, by number, placed again, quiet, deleted, scrolled with the text, its answers and errors; an app's own picture) |
| `test_mobile` | the controls from phones: the navigation bar's Back (and Alt+Left) and its action; an alert (Enter its last button, Esc its cancel, a tap beside it waits); rows in groups (a row, its info button apart, a switch's row, a button's row, Enter); a search bar's Cancel; an action bar's action and Back; a wheel picker by the keys, a click on a row, the mouse wheel, a letter, a drag, a fling that stops on a row, the app's own value, a long wheel made as it shows; a day's wheels (31 January to February: the 28th) and a time's (12 hours, a step of minutes); a number with - and + (held, it goes on; the keys, + typed, the wheel); page dots; rows with actions behind them swiped, picked, closed by a tap, one at a time, by the keys and a right click's menu; the action sheet (the keys, Esc, a click beside it, from the bottom on a phone), the bottom sheet (its controls, dragged down, Esc), the popover (under its button, closed by a click outside) -- in every look, light and dark |
| `test_higdesk` | the interface guidelines' desktop parts: a check box on, off and mixed (Space cycles them, `mixedOf`); spin boxes that wrap; a code in boxes that go on to the next when full; Options >>; a property sheet's OK, Cancel and Apply, asking before changes not applied are lost; "Save changes?" and `closeGuard` when the window closes; "Don't show this again"; a menu item's hint in the status bar; What's This? and F1; a scroll bar's thumb going back when dragged far off; a drag cancelled by Esc and a list scrolling under it; paths cut in the middle |
| `test_higphone` | the interface guidelines' phone parts: edit mode (the minus, its Delete, a row moved by its grip; a to-do's check rows too), a scope bar, a modal sheet (Cancel, Done, Enter, Esc; the whole screen on a phone, in the middle of a tablet), a tab bar's badges, an action sheet out of its button, a tap on the title back to the top |
| `test_modern` | `retroui/modern`: a large title and the bar's own left out while it shows, placeholders, an item lifted with its menu (a right click; an action picked, it settles back), a page grown out of what was tapped; the keys' sheet held Ctrl |
| `test_persist` | `retroui/persist`: vectors, maps, sets and ropes against seqs, tables and strings (20,000 random edits, every version kept and checked), `diff`, builders; NIF written and read back (every kind of value, escapes, a document's state); the app's state kept as it was paused, read back (`keepState`, `restoreState`) |
| `test_codes` | QR codes made by the kit and read back (every level, Arabic too; from their modules and from pictures -- placed, turned, rotated --; damaged and mended), bar codes (EAN-13, UPC-A, EAN-8, Code 128, Code 39) read across, turned, upside down and small; a wrong check digit refused |
| `test_gaps` | what 0.85 filled in: a finger's selection in a text box -- a double tap chooses a word, each end's handle dragged moves that end, the text unchanged --; a swipe row in an edited list deleted by its minus and Delete; the system's high contrast read, its colors not kept as the user's; the window's place and size kept for the next run, a size asked anew winning |
| `test_v087` | what 0.87 adds and fixes: the state written as the app ends, pictures on styled buttons, a floating window hidden and back, `ui.dt`, round and turned pictures, a marquee, the glass over a flat color without a blur, the Matte look gone and schemes kept by name (the three new ones at the end), the tree and the grid in the newer looks, a phone's menus, the hardware, the desktop's shell, the user's own data, a width point that leans, gradients in layer effects and on letters, a clear window drawn in one pass with its alpha, the canvas's box shadow and SVG paths; Retro Files 3.8's: names found as typed ("sarki" finds "Şarkı", Arabic with or without its marks), the five checksums against the standards' vectors and a file's on a thread, a copy read back, colour tags kept with the file and drawn as dots, a rename taking them along, Quick Look on Space and Right |
| `test_v088` | what 0.88 adds and fixes: many small files copied at once and the same as one at a time, colour tags kept by a copy, a copy cut short gone on with from its journal, a rename by a pattern (`changeAll`, a proc of the app's in `batchNames`), the Details view in groups that fold and a column of the app's own, Quick Look with the app's own viewer, a tall pane of the glass material made in strips, the Sage scheme, the dial, the bar of classes and the tag in the Glass look, turned pictures drawn on many threads with their pictures kept, Maximum and Minimum to 500 the same as the square's lightest and darkest, Mezzotint's ten patterns, Diffuse's Anisotropic and Wind's Stagger |
| `test_v089` | what 0.89 adds and fixes: links opened only for the safe schemes and the app's own, an archive's entry that leads out through a link left out, a private temporary folder (and a link in its place passed by), a connection's error told from IPv4; the driver -- a modal dialog's control found first, Ctrl let go after a shortcut, a drag, a control scrolled out of view scrolled to --; a hand-drawn control named by its tooltip, a tab strip not named by a label, `inputBox`'s box named by its question; the navigation rail and its badges; smooth (squircle) corners |
| `test_v092` | what 0.92 adds and fixes: the glass in the scheme's colors (Glass Light's and Dark's as made, High Contrast's untouched), Harmony's chosen tab readable on every scheme (4.5 to 1), a list's edges faded and kept with the look, the system's font chosen by default and named in the settings, Android's list of its fonts read (a variable font, a name leading out of the folder not taken), the image's view telling a press's release once, every arrow's way from the drag's start to its end and drawn, the step, elbow, zigzag, bent, arc and loop as they should be, the head's size, a gap, past the end, swapped ends and a turned taper, the eleven line ends drawn (a hollow arrow empty inside), an arrow kept in its layer found again when moved, turned and scaled and kept as Any Line when changed by hand, a damaged one refused, the presets drawn |
| `test_v093` | what 0.93 adds: a soft shadow in one shape (its middle, its fading edge, nothing past it), the colors cross-fading to a scheme (`fadeToTheme`: between them on the way, the new scheme between frames, `ui.theme` set by itself at once and ending a fade, at once with `themeFade` 0 or less movement), the phone looks' shapes (a control a capsule, a card 18, `MobileStyle`'s corners, smoothing and motion), a text's and an icon's inset, the accent and a caption readable on every scheme (4.5 to 1), a button's own focus ring and not the window's over it, a check box's tick on its way, `inputField` (typed into; the eye), `codeInput` (digits only, Backspace, a paste), `dropZone` (clicked, a drag over it, its files), an area scrolling under a drag near its foot, a row picked up by Space, moved by the arrows, dropped -- and put back by Esc -- each step said, what an agent may do (a control marked: refused with no one to ask, asked and done, asked and not; a secret value and a hidden part not in its tree; `byAgent`) |
| `test_v094` | what 0.94 adds and fixes: the focus to its neighbour when the control that has it goes (the one that took its place, the one before the last, the one after the first -- never the window's first), a tooltip put away by Esc and the key not passed on, then the app's; a tip for the control Shift+Tab brought the focus to; an icon alone named by its glyph ("Save", "Folder open"), a tip winning; `motionFor`'s times, two thirds going, scaled by `MobileStyle.motion`, none with less movement; a pill concentric with its box, a press 96% round its middle (not in the 3.1 look, not with less movement), digits as wide as each other, a card's shadows in layers, a picture's edge (dark on light, light on dark, none in the 3.1 look); a form's checks (nothing while typing, said once when left, again when wrong after right, every box's on `checkFields`, a required box's name); a list's row moved by its menu (Move to Top; a grayed Move Up does nothing and the menu stays) |
| `test_glossfeel` | what Gloss takes of the newer looks (0.95): a pressed button 96% round its middle, as it is with less movement; the light where the finger came, on Gloss Light's blue (pressed or the default button), Onyx's and Gloss Dark's, never past the pill's rounded end (Glass Dark's too); a card's rim lit by the pointer (not in Harmony); a check box and a radio tinted under the pointer; a row picked up by Space a card wider than its row, moved by Down and dropped; a pill concentric with its box, digits as wide, a picture's edge |
| `test_apple` | the Apple audit's fixes (0.95): iOS's text size categories as the kit's text scale (17 at the standard size, 14 to 53); small words never under 10 points on a desktop, 11 with a finger; a desktop list row 20 pixels; secondary words 4.5 to 1 on the window and the fields of every built-in scheme (7 with More contrast), green words readable, Glass Light's link; More contrast darkening a Glass text box's edge; a Mac menu's About, Settings and Exit placed by their words; the Mac's keys in a text box (Command+Left and Right the line's ends, Option+Right to a word's end, Control+A, Option+ and Command+Backspace), Ctrl+Left a word elsewhere |
| `test_androidaudit` | the Android audit's fixes (0.95, read from the sources): APKs made for Android 16 (API 36); Back as Android 16 sends it -- the activity's listener, a web page's window's and a video's full screen's -- given to the app as the key always came; a camera's cutout over the bars' margins; the kit's pointer for each cursor, a mouse's hover through the window's views; a release APK's start taking only its look's RETRO_ settings; notification and widget buttons taken only with the app's own key; Android's text at its 16 sp body |
| `test_systemtext` | the system's text size (0.95): GNOME's, KDE's, Xfce's font settings read as points and as the kit's scale (11 pt 122 %, 10 pt 111 %), gsettings' answers with the font; the user's size kept as a step larger or smaller than the system's and followed with it, 0.94's sizes; Appearance's A back to the system's size, A+ ten larger |
| `test_glue` | Retro packages (0.96): the marks a package's `retroGlue` leaves in an app's C, found once and only for the packages it imports; a post from another thread heard by `onGlue` between frames; `glueCall` answering "" on a desktop; `retrokit package new`; an app importing retro_exoplayer, retro_gauges and a new package -- their Java and script found --; the packages' designer modules; `dial` drawn with its zones and needle |
| `test_lru` | the caches that keep the most recently used (0.97): found, added and dropped in the same time however many it keeps, the oldest used let go for a new one, a key kept once; (0.99.5) `slot` -- a full cache's oldest entry taken over, its value's room kept |
| `test_feed` | `feed` (0.97): only the rows near the screen run, each measured once, the first on the screen kept in place while rows above change size, `scrollTo` and `scrollBy` (a fling kept), rows inserted and removed, more asked once near the end, pull to refresh, the loading, empty and error states |
| `test_feedsizes` | a feed at a phone's, a tablet's and a desktop's sizes: nothing past its edge, rows a finger taps at least 44 points tall, a small control's press taken beside it, the states in the room there is |
| `test_picture` | `picture` (0.97): JPEGs decoded at a half, a quarter and an eighth as the whole one made smaller, a photo cut to cover its cell, only the pictures near the screen decoded, each at its size, none decoded again scrolled back, those passed by dropped from the queue, the budget kept, a dark scheme's own; the video most in view plays |
| `test_memo` | `memo` (0.97): a part not run again while a spinner turns beside it, the same pixels as its code draws, the control after it keeps its id, run again when its inputs change, a click inside it, a key; a spinner scrolled out of view asks for no frames, the inspector names one in view |
| `test_idle` | every example of the guide drawn and left: none asks for frames at rest but those that show something moving |
| `test_scrollmove` | a scrolled view's pixels moved instead of drawn again: the same pixels as drawn, a scroll bar and what is over it drawn, a band at each edge drawn |
| `test_noalloc` | frames that allocate nothing (0.97, `-d:nimAllocStats`): a window of controls, a dashboard, a feed scrolling, a spinner, 200 sprites -- 30 frames each, no allocation; (0.99.5) a grid of 100,000 rows scrolled (`cell(row, col, into)`), paragraphs wrapped to a new width every frame, a phone's settings page in Gloss, type in another size every frame, 500 springs; (0.99.16) an alert and an action sheet, a line chart's axis, a label of two lines and a wrapped one, a grid of a table's rows, a form a screen reader reads, the Open dialog (none, 81 before), Retro Tasks' every page on a phone and a tablet (none, 16 to 166 before); (0.99.17) number fields, a list of a table's headers, charts with a legend and a title, a phone's rows and buttons with words made at run time (invoice's, charts', none); (0.99.45) the system's settings asked 100 times, as `app` asks them each frame (none; 0.99.44's one each) |
| `test_strict` | `RETRO_STRICT=1`: a slow frame named with where it was, a file read in a frame said |
| `test_latency` | input to the screen: `inputToScreenMs`, a drag drawn ahead of the finger, a fling from where it shows |
| `test_game` | `retroui/game` (0.97): the game's screen in whole pixels, sprites from a sheet's frames -- mirrored, tinted, faded, turned, by depth --, the camera, a point of the window in the game, 60 and 30 steps a second, none paused, an animation's frames, keys held and let go, a box landing on tiles and stopped by a wall, a grid of many things, particles |
| `test_animate` | `animate` (a timed curve, a color's channels), `animateChanges` (a row added above: the one below gliding down; sorted again: each row by its id; less movement: at once), `keyframes` |
| `test_lottie` | Lottie (0.97): a file read, its frames drawn -- keyframes linear, eased and held, a group's transform, an ellipse's stroke, a parent, a precomposition, a solid, a gradient, twice its size --; played in the layout, frames only while it plays, a still frame with less movement; (0.99.34) repeaters, text and image layers, Fill, Tint, Drop Shadow and Gaussian Blur, feathered masks, luma mattes, `loopOut`, `loopIn` and `wiggle` |
| `test_speedapp` | the speed example as a design: nothing past the edge at four widths, no sideways scroll, its text 4.5 to 1 in light and dark, no frames at rest, frames scrolling by itself |
| `test_winimports` | Windows programs that do not look like malware (0.96.1): the kit's Windows functions declared with `winapi`, in the import table, none looked up by name in the sources; an app's C for Windows without the thread-taking calls (`-d:retroHangStacks` has them) or GetAsyncKeyState; 32-bit Windows' `dynlib`; with MinGW, hello.exe read by `tools/winimports.py --check` |
| `test_player` | the Retro Player (0.96): an app built for it (`retrokit web --player`) run in its window on wasm3 -- its picture drawn in the kit's fonts, clicks and typing handed to it, its files written in its own home, an import the Player has no answer for answered 0 |
| `test_phoneparts` | the phone's newer parts in every look: round buttons (a click, Space, disabled; Gloss's green inside a white ring), the index down a list (the letter under the finger, dragged past its foot, -1 let go), bubbles (the other's gray on the left, yours pale blue on the right), the clock (its red second hand, the hour hand at three), app icons (a click, Enter, the badge), the textures (their colors, the same grain each frame); Gloss's colors (iOS 6's own in Gloss Light, green in a green scheme) and the window plain by default, its pinstripes when asked for; a row in a row after one that took the line, side by side on the next; `vslider` dragged past its top and its keys, `ratingStars` (a tap, the same again, the keys, a digit), `editRow` (the minus alone deletes nothing, then Delete; a grip dragged two rows down; Alt+Down), `coverFlow` (the middle one tapped, Right, a tap at a side, a drag, End); the About box at touch sizes in Gloss and Glass a phone's page (Website, Copy Info putting its facts on the clipboard), in Classic the desktop's; a settings row's page of choices in a dialog drawn over it (the dialog's rows not through it, one tapped chosen); a page's status bar the bar's color, darker; Glass's modern glass effect -- the tab bar floating over the content, which runs to the foot, scrolls its end out from under it and shows through it blurred, takes no tap under it; without it, the band; Glass effect in Appearance, kept with the look; a page its panel fills not scrolling for the capsule; the navigation bar of glass, a panel scrolled up under it seen through it blurred, no tap reaching it there, its Back still tapped |
| `test_glosstouch` | Gloss on a touch screen: a flick into a page's top goes on past it and springs back; pull to refresh's drop and fresh content asked once; a toast as the black banner at the top; `slideToConfirm` (part way: nothing, back; all the way: once); `bigButton`; a row's count capsule; the Glass focus ring only while the keys move the focus |
| `test_reach` | how the controls take the mouse, the keys and a finger: a finger's press just beside a small button or a round button is its, not far off, not beside a list it is on, the nearer of two, the gesture with it; a mouse not moved so; a tap or a drag by 8 points at 100 % and 200 %; a finger held on a word chooses it (Copy gives the word); a right click on a list's row chooses it; a breadcrumb by the keys; a drop-down list's wheel only with the focus; Glass and Gloss light a text box, a check box, a radio button under the mouse, 3.1 not; a chip's cross for a finger |
| `test_audiotags` | music files' tags: MP3 (ID3v2.3 in UTF-16, ID3v2.4), FLAC, M4A, Ogg Vorbis, Opus and WAV -- title with its accents, artist, album, album artist, track and disc, year, genre, composer, the cover as it was (and not read when not asked for), the length, rate, channels and bit rate, ReplayGain --, the same from memory, cut short anywhere or damaged with no fault, music by its name |
| `test_musiclibrary` | Retro Music's own music: a folder looked through (4 songs, a title from a file's name, ReplayGain read), albums and their order, artists, genres, the lists made by themselves; played through a fake Android player -- the song asked for as a sound, its volume, the equalizer's 10 bands, a play counted once, the next at the end, Repeat One --; Play Next, Add to Queue, Shuffle and back; the sleep timer; a playlist and stars kept and read back; every page in every look |
| `test_musicsources` | Retro Music's free sources: what Piped, Invidious, Radio Browser, Audius, the Internet Archive and a Subsonic server say, read (made-up answers, `tests/musicanswers.nim`); YouTube links; the Subsonic token (the password's salted MD5, never the password); in the app: a search with each, Piped's servers not answering and Invidious' asked, a playlist's link pasted and kept, a station kept and played live, an artist's Audius, an Archive recording, a server's "no" then signed in; Search over them; TV (a Free-TV list read: names with commas, the in-its-country mark, YouTube pages left out; its countries, a search; a country, a channel held kept, a channel played on the screen, the one before, Done: its sound on in our player, live); a music video's picture on Now Playing and its sound on when it is left, an MP4 of sound alone a song; artwork made for a song with no cover, the same for its album; the side menu on a phone (its button, a place, a tap beside it, Esc); the places down the left on a tablet; Now Playing; every place in every look on both |
| `test_mailtouch` | Retro Mail on a phone and a tablet in the newer looks: Mailboxes (All Inboxes, the accounts), a list (Focused and Other), a message tapped and read, its place on the bar, Mark as Unread, Flag, the arrow to the one before, Reply's sheet and writing, Cancel and Delete Draft, a finger held (several chosen, Mark), an account's folders, a folder; Settings as a phone's (a switch kept at once, a choice's page of them and one tapped, Close), Appearance in groups, About Retro Mail the phone's About page; on a tablet the message beside the list, People and Calendar the whole width -- every page in every look, light and dark |
| `test_comfyui` | `retroui/comfyui` against a made-up ComfyUI server: found (its checkpoints, its LaMa), a picture from words (the workflow it got), a fill (the picture sent clear where the mask is), Remove (LaMa's workflow; without it, the model asked), a work that failed on the server, no server; through `retroui/aiimage` (`kind = "comfyui"`), kept |
| `test_tasks` | Retro Tasks: tasks in lists, late or not, their days written, Today, Upcoming, Flagged, Completed, put in order; notes (their titles and previews, pinned first); the search; a reminder raised once; the file kept and read back; then by taps -- a row's check (done, not done), the row's page, Edit's minus and Delete, the phone's Back -- and every page in every look |
| `test_touchpages` | a page under the finger on a touch screen: pulled down past its top and let go it asks for fresh content once, a short pull nothing; a dialog as a page of the app closed by its Close; a shelf of cards, the one tapped, a card with no picture the app's own art; Back by a swipe from a page's left edge, a short one staying, a quick flick going back (0.95); a text box's keyboard on a phone (its kind, a number box's digits, a tap on nothing letting it go), and kept asked for while work in a frame reads the system's events (`busyTick`) |
| `test_music` | Retro Music without a window: Spotify's answers read (a search, a playlist's items -- a missing track and a local file left out --, your playlists, the devices, what plays, nothing playing), the bodies of play and transfer, YouTube's search (its HTML entities), your YouTube playlists, a playlist's songs (a deleted one left out, an artist's Topic channel as the artist), the ones you like and their lengths, the player's page, a YouTube queue, LrcLib's timed lines (several times a line, the line at a time), and its screens drawn with no account in every look; your own songs' lists made by themselves (On Repeat, Rediscover), the sleep timer's fade, the speed, the library kept in a file and brought in on another device by title and artist |
| `test_signals` | signals and computed values worked out again only when what they read changed (through two, a branch not taken, an answer that stayed the same, a change in place), effects run and stopped; `keep`: nothing outside `--watch`, the values written, and a second program started with the file getting them back |
| `test_photoaffinity` | Retro Atelier 5.15 as a program: studios kept, deleted, exported and imported; a help card for every tool of the toolbar; paint on type making a pixel layer; a live blend following its end and expanded; Hue Curves; the Mask Brush (a mask made, black hides, Alt shows, the pixels untouched, the Background made a layer); the Tone Brush; Procedural Texture's dialog; the Artboard tool: a box drawn a new artboard, sized by its corner with what is on it following its Constraints, moved with its artwork, Alt+dragged a copy with its artwork, deleted with its artwork kept; Symbols made, inserted, kept alike and detached; each new menu command run by its name doing its work; Fill with Placeholder Text (Arabic, paragraphs, added after, as many as fill the box, your own, the choices kept) |
| `test_colorfonts` | colour fonts: COLR/CPAL layers, sbix and CBDT pictures and a layer in the text's own colour, found by the font reader, drawn by the text engine, in PDF and SVG |
| `test_threed`, `test_dimensions` | 3D on shapes (extruded, bevelled, revolved, inflated: faces of their own shade, kept in the file, in SVG and PDF); dimensions fixed to what they measure, drawn again when it moves, in another unit, undone, kept |
| `test_dxf`, `test_psvector` | DXF drawings opened as shape layers by layer and colour (lines, arcs, splines, text, blocks); PostScript's drawing read as shapes (drawing programs' short names, holes, curves, CMYK), an endless loop stopped |
| `test_screenexport`, `test_apng` | Export for Screens at 1x, 2x and 3x in each format, artboards cut to their pages with what is on them, type drawn again; artboards as a PDF, each a page or in spreads, a range of them; animated PNG written and read back (delays, the loop, partial frames), a document's animation saved and opened as one |
| `test_editcommands`, `test_photokeys`, `test_objectcmds` | Edit > Fade, Paste in Place, the Spin and Path blurs, a style's effects as layers, Split and Merge Channels, proofs for colour blindness, sums in number boxes; the three programs' keys (a tool's letter held or tapped, blend modes, F2-F4); Corner Options, Release to Layers, opacity masks |
| `test_layoutmore` | table stripes in a pattern and cell diagonals (in the file and the PDF), column rules, Print Booklet's spreads and creep, Find Font, page colour labels, Smart Text Reflow |
| `test_ink`, `test_paintbehind` | brush dabs along a stroke stamped on the CPU and on the GPU (EGL, off screen) to the same pixels within a few levels; a big brush painted behind its stroke giving the very pixels of painting at once, the stroke shown as ink until it ends, one step to undo |
| `test_gpucompute` | products of matrices on the GPU (float textures, or floats in 8-bit ones) within rounding of the CPU's, on another thread too; the image models' convolution, linear layers and attention through it; skipped without OpenGL |
| `test_arabictype` | Arabic found as written either way, break characters, the pages a story comes from and goes on in, white spaces of a set width, Copyfit, the Quran's text (a Tanzil file's lines: looked up, searched, ayah numbers, a typed text checked), the tashkeel moved by hand, Islamic patterns |
| `test_topmost` | a press goes to the control on top where it went down (0.99.3): a button over an area that takes presses, a grayed control on top, `takePressIn`, a part kept by `memo` on top, the control on top gone the next frame, a part asked before the panel it lies in, a grip put on top again (`hitOnTop`); (0.99.4) a smaller control asked before a banner it lies on keeps its press, a cover said once where it was asked (not with `whole`, nor in `covering`), `lastPress`, the old `hover(r) and takePress()` said once |
| `test_scrollground`, `test_gpuscroll` | a scrolled view's pixels moved where 0.99.2 drew it again -- clips that move with the content, rounded cards over its edge, pictures in rounded masks, over a hole -- the same pixels as drawn whole; on the GPU, copied where the last frame is (the screen's buffer kept, an older one, not known), with OpenGL and Vulkan |
| `test_arrowtree` | the arrow keys walk the frame tree: along a shelf before the nearer one below, out of it, to a control a panel holds out of sight (scrolled to it); the tree's rows and controls |
| `test_frametimes` | `showFrameTimes`: a box at the top right while it is on, nothing of it once off, the frames measured only then |
| `test_golden` | the kept pictures on the CPU, OpenGL and Vulkan; masks, frosted glass and a lens drawn by the GPU with nothing read back |
| `test_vkupload` | Vulkan's texture writes (0.99.4): a texture written again after a render pass began has both writes in it, and no copy is recorded inside a render pass (CI: under Vulkan's validation layer) |
| `test_testmode` | a test's run (0.99.4, `setTestMode`): the window exactly as `RETRO_SIZE` asks, the controls at `RETRO_SCALE`, nothing kept brought back; out of it, the kept size back |
| `test_scrollfeel` | scrolling as each system scrolls (0.99.4): a flick further on iOS than on Android, `scrollSnap` at rest on a stop, a page at a time with `paging`, stops of its own; a pull past a panel's top -- iOS's bounce, Android's give, a desktop's none |
| `test_mediapieces` | the media pieces (0.99.4): `heroBanner` swiped one title at a time, on to the next by itself, tapped, the keys along it; `titleCard`'s Play; `waitFor`'s lines, its "taking long" and Try Again; a picture by its file decoded on the workers at its size (`pictureBitmap`, `pictureAt`) |
| `test_livereload` | `retrokit run --live` (0.99.4): a second run finds a panel's scroll, the focus and what `keep` names as the first left them |
| `test_overview`, `test_cheapglass`, `test_under` | a system view over the app's drawing: its place cut clear at its layer's end, a layer above drawn over it, a press on it the view's; under it, the control drawn on it takes it; a `memo` with a system view runs each frame; frosted glass's cheaper form (its tint alone, solid); frosted glass, a lens and a mask over a view laid under, drawn by the GPU (OpenGL and Vulkan) as the CPU draws them, their alpha too, nothing read back |
| `test_gpubackends` | the GPU's APIs (0.99.5): tried newest first -- one that cannot start, or draws its first frame wrong, passed over for the next with nothing shown, then the CPU --, `gpuDescription` saying which draws and why the others do not, Vulkan's pipelines kept in the cache folder, 60 frames of type in 96 sizes; `RETRO_TEST_GPU_API=vulkan` or `metal` (CI: under Vulkan's validation layer, Metal's debug layer): that backend's own |
| `test_gpubudget`, `test_gpuguard`, `test_still` | the GPU's room a frame (0.99.7): new pictures past `gpuUploadBudget` drawn in the frames after, the same pixels; a GPU that stopped the app as it started tried again once, then passed over; work held while a page moves, run between frames once all is still |
| `test_framereport`, `test_switches`, `test_vkpixels` | the frame report by page and by what went on (0.99.7), the slowest frames with their spans; every RETRO_* switch settable from the code; Vulkan onto a screen that takes pixels from memory |
| `test_notifyactions`, `test_hotreload` | a notification's buttons on Linux through D-Bus (0.99.8); `retrokit run --hot`: the app's module built again into a library, the window running on |
| `test_fade`, `test_v0999`, `test_timezones`, `test_notifyat` | 0.99.9: a part seen through as one layer (`faded`); arcs, discs, a press held past its control, boxes and columns of Dial's; the world's time zones by their names; a notification at a time, kept where the system has no alarm |
| `test_v09910`, `test_v09911`, `test_v09912` | 0.99.10-0.99.12: pictures in a rounded or squircle's shape on the CPU and the GPU; less memory at rest (`restTrimMs`), budgets by the device; a toast's buttons, the frame report's lines of how the kit draws |
| `test_pipback`, `test_apkclang`, `test_appblock` | the small window over the others and back where it was (X11); an APK built with clang and lld without the NDK (0.99.13); the `app` block's names each frame's own (0.99.14) |
| `test_v09914`, `test_ninepatch`, `test_v09915` | 0.99.14-0.99.15 from Dial's speed logs: calls into the system off the frame, the report by each frame's own work, `memoryFacts`; nine-patches stretched and tiled; the speed log, a sheet's scrim, `query(group)`, `job(key, debounce)` |
| `test_dialfixes`, `test_v09916` | 0.99.16: a short rest keeping what the next frame needs (`restDeepMs`), the blur's source in steps, sound and vibration off the frame; a web picture whose file the cache kept, why a picture failed (`pictureError`), pictures in a memo's code drawn into their places, a list in its own order with the app's pass on the worker, a stream recorded with no player (`recordStream`), a late frame's slowest containers named, the speed log's notes and gesture, a sheet the dialog on top only in its layer, any call into the system named in the speed log, Java asked only when it said something came (`askJava`) |
| `test_v09919` | 0.99.19: a page drawn in the app's frame (`webView(inFrame = true)`): the engine's picture drawn in the page's place, a press, typing, Backspace and the wheel given to it in its pixels, the system's view where the engine cannot; Android's copies drawn, a page whose engine went made afresh; no workflow's step name that would make it no YAML |
| `test_v09924` | 0.99.24: the built-in faces' lines from a table, FreeSans not unpacked at the start, the table held to the fonts; a face unpacked ahead let go of; a turned and a resized picture's rows four at a time, the very values of their loop; the new switches; on Vulkan, shapes drawn first by strips the pixels of their whole masks |
| `test_v09926` | 0.99.26: Vulkan's device made on an early thread and the guard around it; where a finger will be (`retroui/predict`), a feed's lead from the system's times of it, the finger's own place left as it was; an input's time to the glass from a system that says when frames were shown; memory's parts sampled, the one that grew named, the map read in pieces adding up to what is resident; Vulkan's blocks: their ranges, a frame's images and buffers in them, a picture drawn right; the switches |
| `test_v09927` | 0.99.27: hlsdemux2 ranked over the old demuxer when the environment put it under (issue 12); what a table's charts, a glyph picker, the font lists, two file views, a code editor and a calendar make a frame at rest; a terminal's right-to-left row making no more than a Latin one; the file views' lines and the hex dump's columns written in place; a colour read once; a city by its name in any case; the A/B's stats counted again; the switch |
| `test_v09928` | 0.99.28: the low-latency switches; the present mode picked from a surface's modes (FIFO_LATEST_READY, IMMEDIATE, MAILBOX, FIFO); OpenGL's swap interval with tearing; frames that moved counted for the late start's lead, their wait on the screen left out; each frame's newest input to the screen; the parts' word and front-buffer ink off Android |
| `test_v09929` | 0.99.29: the switches; Wayland's frames on the glass (a driver's numbers counted, a frame numbered twice once); frame timelines and front-buffer ink off Android, front-buffer ink going to the GPU backend that has it; a window put away letting go; Android's watch of a thread that does not answer, its C run (told once each time, not while waiting nor while taking events, not while starting); iOS's Info.plist past 60 Hz |
| `test_vklost` | 0.99.29: Vulkan's device lost (`vulkanLoseDeviceAt`) and made again -- the processor drawing meanwhile, a new device after, the window's pixels right each time |
| `test_v09931` | 0.99.31: built by Nim 2.4.4 or newer; `takePress()` gone, `takeAnyPress()` in its place; views in the picture Android's alone; `backgroundQuiet` (what was not begun dropped and no longer waited for, nothing finished after it); a frame that changed the screen told from frames at rest (`frameChangedScreen`); a scrolled view over two colors saying why it is not moved, over one moved and saying nothing; `flung` held, let go on the nearest step, a third of the way past an end, sprung to a step the app set |
| `test_fingerdrag` | 0.99.31 (from Reel): a control of your own dragged by a finger -- a script's drag on a touch screen (RETRO_TOUCH=1) a finger's: `interact(id, r)` alone loses it a few pixels on, `drags = true` keeps it to the end |
| `test_v09934` | 0.99.34: under an overlay nothing drawn again that did not change (the palette's part alone); a path's points, a place along it and a thing moving on it in time, one shape made into another; an SVG's SMIL animation at its times (a colour, a length, a turn, a motion along a path, a frozen end); the newer looks' calendar, timeline and drive bar in their own shapes |
| `test_effects` | an app's own shader (0.99.34): made by `tools/shaders.py --effect`, drawn over a place on the CPU and the GPU alike, its numbers taken, `uTime` asking for frames only while shown (CI: OpenGL, Vulkan under its validation, upright and turned, Direct3D, Metal) |
| `test_termdriver` | the terminal driver (0.99.34): the terminal's keys, text, mouse and focus made events from bytes given by hand, a sequence cut in two waited for; half-block cells written only when they change, a colour said once; kitty's picture in chunks |
| `test_feedfollow` | a feed held at its end (0.99.34): it starts there and stays as rows come; scrolled up it stays put, "2 new" said and tapped back; older rows asked for at its top once and put in above, what is in view staying |
| `test_dragnumber` | `dragNumber` (0.99.34): dragged 40 pixels at 0.5 is 20, Shift ten times as fast, kept to its range; a click types in it, Enter and Esc give it the keyboard again, the arrows step it; `dragNumbers` in a row |
| `test_schemeeditor` | `schemeEditor` (0.99.34): the ready schemes read well light and dark, `darkOf` too; a swatch picks one, Dark makes the other, Copy as code, the preview |
| `test_v09935` | 0.99.35: `keptAsk` (asked when due, kept, taken once, appended), many dots as one command the pixels of each drawn alone (the CPU's and the GPU's), a fill under an opaque picture rounded by the shader (CPU and GPU the same pixels), `roundedOnce` made once, a bar clipped to its place under which a page still moves |
| `test_v09936` | 0.99.36: clusters (a family of emoji, flags, skin tones, marks) never cut by `ellipsize` or `ellipsizeMiddle`; a spinner and a shimmer drawn again by the time alone, the app's code not run, as a whole frame would; a long animation through one picture (one texture on the GPU); the GPU's overdraw cut, its batches joined and shapes covered by its shader, each the CPU's pixels (OpenGL, OpenGL ES 2, Vulkan) |
| `test_v09937` | 0.99.37: FreeSans's symbols (a ✓ with no FreeSerif); tab stops; a colour's bounce that never overshoots; streamed text fading in; knobs kept and a code change winning; a slow frame's time its thread did not run; the judder of a page that moves; `gpuDescription` kept; a frosted glass's passes not waited for (OpenGL, Vulkan) and what is left made while nothing moves; a lens's dispersion, the GPU's pixels the CPU's; a slow 3D view drawn at half size while it turns; the last frame shown at the next start; a hidden window's frame given back and drawn whole when shown; `joinText` with no allocation in 30 frames (test_hlslcompile: the kit's DXBC taken as made; test_v09936: shapes that stay drawn again from their kept tiles; test_macreal: the window on the screen as drawn, by `drawRect:` and by the IOSurfaces) |
| `test_landkeep` | 0.99.44 (Rate Monitor's 27, 29-31): `landTiles` -- the sea and the land where they are, Sohar to the street with every tile come and nothing fetched, Oman's 1:10m coast in place of the world's --; `keepArea` keeping a dense screen's tiles and then the plain ones, `keepProgress`'s counts and a wrong key's "HTTP 401", a kept tile's time the day it is kept until, a map reading kept tiles with none asked again, an old tile shown when the service is down (a tile server of the test's own) |
| `test_webreadgtk` | 0.99.44 (Rate Monitor's 28): `webRead` over WebKitGTK with no window and no X server (the run's own Xvfb): a value a script puts on the page once ready, an object as JSON, the script's error, never ready, a `ready` that throws, a page that did not come, a read from a thread of the app's own; skipped where WebKitGTK is not there |
| `test_oracle` | 0.99.44 (after GPUI Fast): the frame as drawn -- only what changed, scrolled views moved -- the same to the pixel as the frame drawn whole, after each step of a random history (clicks, keys, drags, the wheel) in a window of menus, text boxes, a slider, a switch, a stepper, tabs, a scrolled page, a list and a grid of 1,000 rows, in Classic, Glass and Web; `ORACLE_SEED`, `ORACLE_STEPS`, `ORACLE_DUMP=path` |
| `test_inks` | 0.99.46: 72 controls in the six looks' schemes, light and dark, alone, on a bar, in a card, in a pane, in a chosen row, in a feed's row, chosen and read, and on a card in a color of the app's own: each line of words found in the frame and measured on what is under it, 3 to 1 at least; `INKS_TOUCH=1` with a finger's sizes, `INKS_ONLY=gloss`, `INKS_CONTROL=searchBox`; built with `-d:retroInkCheck` |
| `test_presses` | 0.99.46: every gesture on one row with a button, words to choose, a swipe each way, a menu and a page that scrolls, by finger and by mouse, in every look: one of them answers, the one docs/hig.md names; a lifted row's dimming in one piece; a split bar's keys, least sizes and a finger's grab |
| `test_v09946` | 0.99.46: the Lumen look -- its schemes, a button, a text box and a drop-down 32 high, a switch 40 by 20, the foot lines, the list over its box, the accent picked, the app's own style first, a dialog's strip, an alert, its styles taken back --; Glass at iOS's measures -- text of 17, a switch of 63 by 28, rows of 52, plain cards, a held row, Back's circle, the tab bar, the alert, the action sheet, the accent button's face, symbols as lines, the side menu's chosen place |
| `test_v09945` | 0.99.45: `visibleCells` -- only the cells in view, as many a row as fit, a tap, Right and Down, End and Home scrolled into view, Enter, one a row with `cellW` 0 --; `memoAgain` for one memo and for all; the glass's pacing (`framesWaiting`, `GlassPace`: none held while frames are on time, eight with one waiting hold the next, the frames given before a hold not counted, a hold that brought none sooner teaching the least, another refresh rate learnt anew); Jamra 0.8.15's: a selectable block in a feed's row chooses with a drag and a finger held on a word, a click that chose nothing the row's tap, one band a line across the spaces, Gloss's side menu items readable off the charcoal, a desktop's finger (`fromFinger`) a finger's -- held, no hover, the mouse after it hovering again --; `composer` one line at rest, Enter sending and emptying it, Shift+Enter a line taller, growing to its lines at most, a stop button while busy; `sideMenuSection` folding; `workingDots`; Jamra 0.8.16's: a dimming blurred cheaply stays a dimming, `liftMenu` with one key for every row drawn and chosen once, `MobileStyle.systemNavBar`'s band, the Web look's status bar the window's color, a word's tool button a pill in Glass, Gloss's side menu charcoal whatever the accent; Jamra 0.8.17's: `appBar` in its bar's ink and back to the page's after, `bleed` to the window's edges, `tableItem` as tall as its body, clicked as a whole, a button in it its own, chosen in the highlight's ink, `swipeCommit` armed past its line and done let go there, back short of it, the Web look's split bar with its grip seen |
| `test_v09944` | 0.99.44 (Ramsa TV's too: a deck let go in a memo glides on to its stop, a search bar's `hasKeys`, a word set from outside while the box has the keys taken and the keyboard's composed one dropped, a bottom sheet dragged by its top -- with the finger, the page behind lighter, springing back, sliding away past a third or flicked --, a web view's rounded corners): a DESIGN.md's tokens, corners and scheme read and put on (`useDesignMd`), Liquid Glass's green switch; the Web look's styles put on every kind, its corners and its sizes, an app's own style kept and the look's taken back; a scheme from one color (its words dark on a bright color, light on a deep one, warm grays for amber, neutral for a gray), shadcn/ui's presets, `RETRO_ACCENT`; Harmony's black main button; a button group's clicks, a one-time code typed whole, a text box's group acting on Enter, several chosen kept; a book's and a laptop's fold, its halves, a dialog moved off it, a split's divider on it |
| `test_gridrange`, `test_calendarmore` | a grid's frozen columns and its range of cells (Shift, a drag, Ctrl+A, Ctrl+C as tab-separated text); calendars of several months, days that cannot be picked, the months' and the years' views |
| `test_newcontrols` | 0.99.35's controls: `toggleGroup`, `segmented`, `copyButton`, `avatarGroup`, `keyCaps`, `descriptionList`, `drawer` from each edge, stepped lines and a pie's gaps, theme files read and written |
| `test_lspclient` | a language server (tests/lsp/fakelsp.nim) started, sent the text, its diagnostics, completion and hover taken in; `codeEdit`'s squiggles and list |
| `test_frametext` | `frameText` (0.99.34): a frame as lines, its states, a password's text never; `matchesFrameText` written the first time, false and the new one beside it when it changed, RETRO_TEXT_WRITE |
| `test_dhakirakit` | Dhakira's second brief (0.99.34): `scrollPage`, root's work waking the frame, `harmonyScheme` and `schemePair`, boot and tile and service hooks run with no window, `homeWidgetPicture`, `parseOthers` and the process list's parts |
| `test_macreal` | a real Cocoa window on macOS (0.99.34, CI): the menu bar as a Mac's -- About first, Settings… with Command+comma, no Exit -- and the system's dark mode followed |
| `test_v09930` | 0.99.30: Windows' glass times from DXGI's frame statistics (`dxgiglass.h` against a swapchain of the test's own: a frame told, one between two reads never known, one not told after 48 frames, a 3.58 MHz counter on Nim's clock) |
| `test_v09925` | 0.99.25: Vulkan's frame drawn turned a quarter, a half and three quarters (pre-rotation) and read back, the pixels drawn upright -- the driver's buffer too; an input's time to the screen from the system's time of it; the device check's counts; the switch |
| `test_v09923` | 0.99.23: a rectangle a record and its corners again; a first frame's glyphs named by their letters, the page's first time, a rate guessed anew not said as a change and the first kept; the driver's `nodialog` failing on a dialog open and passing with none; Vulkan's rectangles as records, the same pixels as corners, and the memory the kit asked it for in the memory's facts |
| `test_v09922` | 0.99.22: ETC2 made, read back, kept in KTX files and drawn by the GPU as blocks (the CPU's pixels), random blocks of every mode decoded whole; a font's family read from its names, its styles read when drawn; a local file's time answered at once; a system monitor's numbers written in place; dma-buf formats and EGL's numbers, a decoder that cannot giving its pictures as before, an EGL image drawn through the external texture; a Lottie's frames allocating nothing |
| `test_v09921` | 0.99.21: a font's bytes shared, a font file mapped and its one copy kept; `online()` and a `webView` at rest making nothing; on the GPU (OpenGL off the screen) small pictures on one page in few draws, a canvas sending only the rows that changed |
| `test_v09920` | 0.99.20: the deprecated names gone and the ones in their place there; a Windows build's manifest; why a scrolled view was drawn again (`scrollMoveWhy`); `keptText` made once a key and a place, given as kept, one in another's; `webInputScript`'s scripts as the page's events (node reads them); the version the kit says `retroui.nimble`'s and the changelog's; every exported routine documented, every call the skill shows the kit's |
| `test_v09918` | 0.99.18: a call into the system counted once though the call round it ends a frame later, the screen's change of rate said once (`refreshChangesText`), a page's first glyphs by the size `warmText` takes, the pictures that failed by kind and server (`failKind`), a late frame's stretch named by memos, an engine of the web view's own (`registerWebEngine`), a 32-bit program's functions (`readElfSymbols`) |
| `test_v09917` | 0.99.17: a call into the system inside another counted once and named only when slow, a late frame's container saying its longest stretch of the app's own code, the pictures that failed counted by why (`picturesFailedText`), `pictureFromBytes`, Android's alarm tags kept on the Nim side, a page's first frame saying the glyphs not made ahead and `warmText`'s made, the textures by part (`drawingTextures`), `accessName` made only with a screen reader, `addNumber` and `addDate` |
| `android_mock/run.sh` | the real Android driver against a fake Android (looper, input queue, window, JNI): frames, taps, keyboard, Arabic text, insets, cancelled touches, keys, rotation, Back, an input method composing |
| `soak_maps3d` (not in `nimble test`: a few minutes, `nim c -r -d:release -d:useMalloc tests/soak_maps3d.nim`) | a long session: the street map moved and zoomed over the world through thousands of tiles, then a model's clips played for thousands of frames -- the memory levels off |

## Examples

[examples/README.md](examples/README.md) shows each one with a picture, what
it is and how to run it.

| File | What it is |
|---|---|
| `examples/hello.nim` | the first app above |
| `examples/gallery.nim` | every control, page by page (also an APK: `nimble galleryapk`) |
| `examples/filemanager.nim` | Retro Files: an Explorer-class file manager (also an APK: `nimble apk`) |
| `examples/ledger.nim` | a small accounting app: grids, forms, CSV, reports |
| `examples/notepad.nim` | a 3.1 Notepad: open, save, cut / copy / paste, time and date, find, print to PDF, "Save changes?" |
| `examples/communicator.nim` | Retro Communicator: chat on XMPP -- friends, groups, rooms, away messages, profiles, files, the history synced from the server, voice messages, OMEMO encryption (`-d:ssl`) |
| `examples/charts.nim` | Chart Viewer: open a CSV, pick a chart, save a PNG |
| `examples/invoice.nim` | an invoice from an HTML template: preview, PDF, print |
| `examples/native.nim` | calling the system's own APIs on each platform |
| `examples/speed.nim` | Retro Speed: a feed of 5,000 posts with photos and a gallery of 10,000, with its start, frames a second and memory over them |
| `examples/starcatch.nim` | Star Catch: a small game with `retroui/game` -- sprites, a fixed step, keys, game controllers, a finger, particles, sounds |
| `examples/photo.nim` | Retro Atelier 5: an image editor of 1994 that also lays out books and magazines, laid out as today's image editors -- layers and groups, Smart Objects, 62 tools, filters, Neural Filters, PDF for print, Arabic type, panoramas, raw photos |
| `examples/magazine.nim` | a three-page magazine made with Retro Atelier's engine, tool by tool, saved as .rpd and PDF |
| `examples/book.nim` | a small Arabic book made with the layout engine (`retroui/photobook`): bound on the right, facing pages, a title page of its own margins, its title justified with kashidas, masters with a running head under a paragraph rule and page numbers, a story through as many pages as it needs, round a picture, with footnotes, a sorted table; saved as .rpb, PDF and pictures of its spreads |
| `examples/taskman.nim` | Retro Task Manager: the processes (end one or a tree, a priority), the processor, the memory, the disks and the network as graphs that move, what starts with the system, the connections, the last week (also an APK: `nimble taskmanapk`) |
| `examples/retroboard.nim` | Retro Board: a whiteboard in the manner of tldraw -- ink, shapes, arrows, notes, frames, pages; PNG, SVG and PDF (also an APK: `nimble boardapk`) |
| `examples/sevenguis.nim` | 7GUIs: the seven tasks of the GUI benchmark -- a counter, a temperature converter, a flight booker, a timer, CRUD, a circle drawer with undo, a spreadsheet with formulas (also an APK: `RETRO_APP=sevenguis nimble appapk`) |
| `examples/navigator.nim` | Retro Navigator: a web browser in the manner of 1995's -- the tool bar, the Location box, the directory buttons, a logo that moves while a page loads, the key, bookmarks, the Go menu, find, print, the source -- around the system's own engine (`webView`, `weSystem`), with tabs, ads and trackers blocked, secure connections, links loaded ahead, tabs that sleep, Clear Browsing Data |
| `examples/retrodns.nim` | Retro DNS: a DNS changer with 47 public servers, what each is good for, speed tests and your own -- on Android a VPN of its own Java (`--java`), on Windows, Linux and macOS the computer's DNS as its administrator (`retroui/admin`), on macOS and iOS a profile of encrypted DNS |
| `examples/music.nim` | Retro Music: your own music (songs, albums, artists, genres, playlists, Up Next, an equalizer, a sleep timer, on in the background); free music with nothing to set up -- YouTube Music (through Piped and Invidious, in YouTube's own player; a playlist's link pasted stays), radio stations (Radio Browser), Audius, the Internet Archive --; your own Subsonic server (Navidrome, Airsonic, Gonic); Spotify Connect (Premium); lyrics from LrcLib timed to the song, over the cover on Now Playing; a side menu on a phone, the places down the left on a tablet (also an APK: `RETRO_APP=music nimble appapk`; released with the apps) |
| `examples/podcast.nim` | Retro Podcast: a podcast player for every system and the web -- shows found by name or by feed, OPML, any speed, where you left off, downloads, a queue, a sleep timer, the system's media controls, the sound playing on in the background, a tray icon (also an APK: `RETRO_APP=podcast nimble appapk`; released with the apps) |
| `src/retroplayer.nim` | the Retro Player: runs a retro app built for it (`retrokit web app.nim --player`) in its window, sandboxed, on a computer or a phone (`retrokit play app.wasm`, `nimble player`; released with the apps) |
| `packages/` | three Retro packages (docs/packages.md): retro_gauges (`dial`, a dial gauge, Nim only), retro_exoplayer (`exoView`: Media3's ExoPlayer on Android, the kit's player elsewhere) and retro_cef (Chromium as a `webView` engine, 0.99.20) |
| `examples/tasks.nim` | Retro Tasks: tasks and notes for a phone -- lists ticked off and put in order, a day and time on wheels, reminders also with the app closed, Today, Upcoming, Flagged, Completed, notes, a search (also an APK: `RETRO_APP=tasks nimble appapk`; [lesson 17](tutorials/17-whole-app/) builds it) |
| `examples/grow.nim` | Grow: a savings goal planner for phones -- the plan, then its result counted up, a ring, a 3D bar for each year rising one after another, a gold coin, Share (also an APK: `RETRO_APP=grow nimble appapk`) |
| `examples/dial.nim` | Dial: a timer on a dial, alarms that ring with the app closed (`notifyAt`), a stopwatch with laps, the time in other cities -- a phone app in one file, and the speed log's own app (0.99.18; released with the apps since 0.99.21: `RETRO_APP=dial nimble appapk`) |
| `examples/ramsatv/` | Ramsa TV: an IPTV player for phones, tablets and TV boxes -- M3U, Xtream Codes and Stalker playlists, films and series as a film service lays them out, the guide, recordings, picture in picture, a TV's remote; GPL-3, with FFmpeg's sound decoders (0.99.18; its APK released with the apps since 0.99.21: `RETRO_APP=ramsatv nimble appapk`) |
| `examples/nowplaying/` | Now Playing: what any app on the phone plays, read from the system's media sessions, as a record that turns on a pill of glass floating over the other apps (0.99.18) |
| `examples/bmi.nim` | BMI Studio: a window with a look of its own made of the kit's styling, nothing drawn by hand -- the Glass look, cards of the glass material glowing in the result's colour, a segmented choice, large light digits, a capsule button of its own style, a dial in bands -- light or dark, on a desktop and a phone; the worked example of docs/customizing.md (`nimble bmi`; also an APK: `RETRO_APP=bmi nimble appapk`) |
| `examples/hrbook.nim` | HR Book: the staff records of a group of hotels, private on a tablet -- smart Excel import, letters and certificates, charts, expiry alerts, encrypted backups |
| `examples/site.nim` | The kit's site: its read-me, guides, syntax, guidelines, tutorials and what is new as a 3.1 program with a tree of the pages, and as a phone's app with a tab bar; on the web a page's place in the address, shared and gone back to ([foxoman.github.io/retroui](https://foxoman.github.io/retroui/); `sh tools/site.sh`) |

`examples/hrbook.nim` is **HR Book**: every employee of your hotels in one
private book -- records, salaries and allowances, documents and the dates
they expire, groups; Excel sheets of any layout imported smartly (the
header row, the columns, the hotel and the people found by themselves, in
English or Arabic; what is not sure is asked); letters and certificates
from templates, in English and Arabic on each hotel's paper, saved as PDF
or printed; charts and alerts. Everything stays on the device: the app
has no internet permission, and its data file and its backups (which move
to another tablet and merge) are sealed with a PIN (`retroui/vault`).
`tests/test_hrbook.nim` tests its engine; `tests/hrbook_demo.nim` makes a
book of invented people to try it with (PIN 246810).

```sh
nim c -r -d:release examples/hrbook.nim
```

| | |
|---|---|
| ![Ledger](docs/ledger.png) | ![Ledger on a phone](docs/ledger-phone.png) |
| ![Retro Files on a tablet](docs/filemanager-tablet.png) | ![Notepad](docs/notepad.png) |
| ![Retro Navigator](docs/examples/navigator.png) | ![Retro DNS](docs/examples/retrodns.png) |
| ![Retro Podcast](docs/examples/podcast.png) | ![The Gallery's Forms & Code page](docs/examples/gallery-forms.png) |
| ![Grow on a phone: the plan and its result](docs/examples/grow.png) | ![BMI Studio in the Glass look: light and dark on a desktop, and on a phone](docs/examples/bmi.png) |
| ![Dial: the timer's dial beside the alarms, wide and on a phone](docs/examples/dial.png) | ![Ramsa TV on a tablet: Home](docs/examples/ramsatv.png) |
| ![Now Playing: its player of glass in four looks](docs/examples/nowplaying.png) | |

## FAQ

**Why Windows 3.1?**
Because its controls are the clearest ever made for business work: every
control looks like what it does, data is dense, the keyboard reaches
everything, and nothing moves for no reason. It is also cheap to draw,
which is why Retro is small and fast. Everything else is modern: touch,
high-DPI screens, Arabic text, phones, threads.

**Can it look less retro?**
Yes. `ui.theme` takes one of eight colour schemes or your own `Theme`;
`setUiFont(ufSerif)` draws in FreeSerif, `loadUiFontFile("...")` in a
font of your own;
`retroIcons = false` uses the Nerd Fonts icons; `appearanceSettings()`
gives users the choices. Cards, banners, chips, bottom bars, floating
buttons and switches are there for app-style screens.

**Does the 3.1 look hold up on a 4K screen or a phone?**
Yes. Lines and bevels stay whole pixels (2x, 3x), the text is drawn at
the screen's own resolution with its heights fitted to the pixels at
every scale (100 %, 125 %, 150 %, 2x), and the pixel icons are
scaled by whole pixels. On touch screens the controls get
finger-sized, lists and pages scroll with momentum, and the layout folds
into one column (`adaptive`, `isCompact`).

**Can I use the fonts in my other programs?**
Yes: `src/retroui/fonts/Free*.ttf` are ordinary TrueType files, subsets of
GNU FreeFont under the GNU GPL v3 or later with the font exception (keep
the licence with them; `tools/genfreefont.py` makes them from GNU's
files).

**What do my users need to install?**
Nothing. The app is one file (an `.exe`, a binary, an `.app`, an `.apk`).
On Linux it needs a desktop -- X11 or Wayland, or Termux:X11 -- which every
desktop has, or none at all (a console: the screen driver); sound and
video use the system's audio and, for compressed formats, GStreamer when
it is there.

**How big is an app?**
About 3.6 MB for "hello" (`retrokit small`; 1.4 MB of it the fonts), 7.7 MB
for a full file manager, 3.1 MB as an APK. Only what the app calls is
linked: an app without the map does not carry the map. With fewer fonts
built in (`-d:retroFonts=ui`: FreeSans and its bold; `sans`; `none`) hello
is 2.4 MB; the faces left out are read from `fonts/` beside the program
when they are there.

**Is drawing every frame slow, or bad for the battery?**
No. A frame runs only when something happened (input, a timer you asked
for with `wakeIn`, finished background work); an unchanged frame is not
drawn or sent; a changed one redraws only the bands that changed; a
minimized or covered window draws nothing; a caret rests after 10
seconds. An idle app uses no CPU (`RETRO_SMOKE` measures it).

**Where do widget ids come from? What about lists of rows?**
From the variable a widget is bound to, or its label. When the same
widgets repeat (a row per record), wrap each in `withId(record.id): ...`
or `pushId(i)` / `popId()`.

**How do I show data from a database or a server?**
Retro is the UI only, so any Nim library works: `db_connector` for SQLite,
PostgreSQL or MySQL, `std/httpclient` for web services, `std/json`. The
grid asks for each cell through a proc, so it can show a query's rows
without copying them; slow work goes to a thread with `retroui/background`
and comes back to the UI at the next frame.

**How do I make a report, a PDF or print?**
Write the report as HTML with `{{name}}` fields and `{{#items}}` loops
(Mustache style), or as Nim code; `retroui/report` lays it out in pages (headers, footers, totals,
page numbers), shows a preview, saves a PDF and prints. See
[Reports](#reports-pdf-and-printing).

**Can I call something the toolkit does not wrap?**
Yes, always. `retroui/native` loads any library and calls any Java (Android)
or Objective-C (macOS, iOS) API by reflection; Nim's `{.importc.}` works
as in any Nim program. See [The system's own APIs](#the-systems-own-apis).

**Does it work with right-to-left languages?**
Arabic, Persian and Urdu are shaped (joined letters, lam-alef) and laid out
right to left, mixed with Latin words and numbers in the right order, in
labels, fields, lists, Markdown, HTML, charts and PDFs.

**How do I try a phone layout on my desktop?**
`RETRO_SIZE=420x840 RETRO_TOUCH=1 RETRO_CAPTION=1 ./myapp`: a phone-sized
window with touch metrics and the phone title bar. `isCompact()` and
`responsive(1, 2, 3)` adapt the layout.

**Can I have more than one window?**
One top-level window per app; dialogs, popups and MDI windows
(`mdiArea`) live inside it, as in 3.1's Program Manager. On phones there
is only one window anyway.

**Does it support screen readers?**
Yes, on every platform: Orca (Linux and BSD), NVDA, JAWS and Narrator
(Windows), VoiceOver (macOS and iOS) and TalkBack (Android) read every
control and can press, check, type and move the focus through it, with
nothing for an app to do but put a label before a box (see
[Screen readers and input methods](#screen-readers-and-input-methods)).
Everything also works from the keyboard, with a visible focus, and users
can enlarge the UI or the text and pick the high-contrast Paper scheme.

**Can I type Chinese, Japanese or Korean?**
Yes: the system's input method composes in the text box itself (X11,
Windows, macOS, GTK 4, Android), and the platform's fonts draw what the
kit's own do not.

**Can I use it commercially?**
Yes: the kit is MIT, and the included data allow it; the text fonts are
GNU FreeFont, GPL v3 or later with the font exception -- hand out their
licence with the app (see [License](#license)).

**Is the API stable?**
It is 0.x: names may still change between versions, and the CHANGELOG
says how.

## Limits

- Not run on a real phone in this release: Android was run on a tablet
  before; the Android parts new since 0.7 (the web view, sound and video,
  the camera, the media session, printing, the Java calls, the new look
  and font) build into the APKs and pass the desktop-side tests, and
  Termux's files are tested against a fake documents provider. The live
  check runs in the Android emulator and the iOS Simulator on GitHub; no
  phone or tablet has run this release yet.
- What an input method is composing is drawn in the text box on X11,
  Windows, macOS, GTK 4, Android, iOS, SDL 2 and SDL 3 (its list of
  candidates under the caret). The iOS one (UITextInput) is new in this
  release and builds on GitHub for the iOS Simulator; it has not been typed
  in on an iPhone yet.
  Screen readers were tried end to end with AT-SPI's own client (what Orca
  uses) and with UI Automation under Wine; VoiceOver and TalkBack build and pass the tests of their parts, but
  have not been run on a device in this release.
- Retro Atelier's own picture controls (curves, levels, gradients, the
  brushes and swatches, the color field) and a canvas an app draws itself
  are read only as what they are (a picture) until the app says more with
  `accessNode`; the panels' tabs, buttons, boxes and the layer list around
  them are read.
- At fractional scales lines stay one whole pixel (or two at 200 %...):
  sizes and text follow the scale exactly, lines do not.
- Text shaping covers Latin (Vietnamese too), Greek, Cyrillic, Hebrew,
  Arabic (with Persian and Urdu letters) and Thai (its vowels and tone
  marks stacked by the kit); in the UI a font's own tables place Arabic's
  marks only where they shape its Arabic (FreeSans, a font file with GSUB's
  joining) -- FreeSerif and FreeMono are joined by the kit, their marks
  placed by it (documents use their tables). The Indic scripts, Khmer,
  Myanmar and Lao are not shaped (their letters are drawn one by one, in a
  font of yours that has them, or the platform's text where it has one).
  A font file is drawn with its own Arabic when it has GSUB's joining or
  the joined forms (presentation forms) in its character map; else
  FreeSans's Arabic stands in.
- `webView`'s system engine is a window of the system's over the app's:
  under the app's menus and dialogs it steps aside and a picture of the
  page stands in, so a page that changes then (a video) is still until
  the menu closes. In an Android app the page lies under the app's
  picture: shown over the app's drawing, its place is left clear and the
  app's menus and dialogs are drawn over the live page (0.99.3);
  `webView(under = true)` puts it under the app's drawing instead (as
  `videoView(under = true)` does a video): the app's own controls are
  drawn on it too; `webView(inFrame = true)` draws a copy of the page as
  the kit's own (0.99.19: WebKitGTK off the screen, Android's page
  copied from under the app's picture -- macOS, iOS and Windows keep the
  system's view). It is used with the X11 driver (and Termux:X11),
  WinAPI, Cocoa and UIKit; on Wayland's own driver, SDL, GTK 4 and Siwin
  the kit's engine shows pages. WebKitGTK was run end to end on X11;
  WebView2 and WKWebView run in the live check on GitHub: on Windows,
  `WebView2Loader.dll` beside the program is the surest start (without it
  the kit finds the runtime where Windows keeps it). In a web page
  (`retrokit web`) a web view is the page's own frame: pages of the same
  site talk with the app, others are shown but not driven. `htmlView` lays
  out blocks, floats, tables, flexible boxes, grids (with named areas and
  lines) and positioned boxes; not scripts, `z-index` (a box out of the
  flow is drawn over the content of the box it is in), nor a grid's `fr`
  rows (as tall as their content).
- Video in the window on Windows (Media Foundation) and macOS and iOS
  (AVFoundation) is new in this release: it runs in the live check on
  GitHub, not yet by hand on those systems.
- More windows (`window`) open on X11, Wayland, WinAPI and Cocoa; on
  phones, in a web page and on a screen without a desktop they are dialogs
  over the app.
- An app as a web page has threads only in its `--threads` build and only
  where the browser keeps the page apart from other sites (else background
  work runs in the frame); no raw sockets and no other programs (chat goes
  over a WebSocket the server must offer); `httpRequest` waits for its
  answer (another site must allow the page: CORS). A thread started while
  every worker is busy starts once the page's thread is free again: a
  program that starts many threads and waits for them at once asks for
  more workers (`--threads:N`).
- The screen driver (DRM/KMS, framebuffer) is tested with a file as the
  screen, not yet on a real DRM screen.
- Store packages: a Developer ID signature, notarization and stapling are
  Apple's tools' (`retrokit mac --sign --notarize` runs them on a Mac); an
  iOS app is signed with your profile by `codesign`. The App Bundle passes
  `bundletool`'s checks and the MSIX `osslsigncode`'s and Windows' own
  (installed on GitHub), but neither has gone through Google Play's or
  Partner Center's upload in this release. Windows signatures are stamped
  with the time only when `--timestamp` names an authority (the network is
  needed then).
- Maps: Apple's maps and Google's JavaScript map are web pages of theirs
  (`mapKitPage`, `googleMapsPage`), not tiles the kit draws; vector tiles
  are drawn flat (no 3D buildings or terrain).
- 3D: a model casts its shadow on the ground under it (`addShadow`), not
  on itself or on other models; no Draco or meshopt compression in glTF
  (export without them); cameras and lights of a model are not read (the
  view has its own).
- Retro Atelier: no Generative Fill; a Multichannel image made from CMYK
  keeps its four inks (one deleted would come back, separated again from
  the picture: delete inks from RGB's three). PostScript and EPS files open by the picture they hold (or their
  preview): there is no PostScript interpreter. Get Google Fonts has not
  been tried against the live catalog in this release (only against saved
  copies of its answers); its list of families is the one made with the
  kit (`tools/gengooglefonts.py`) -- a family Google added since is
  fetched by its name in the box below the list.
- Retro Files: sounds play from the start, without seeking, where
  neither GStreamer nor Android plays them (Windows and macOS use the
  system's sound playing). Paste Shortcut makes a symbolic link, and on
  Windows an Internet shortcut (.url) rather than a .lnk; a phone's shared
  storage has no links.

## License

MIT; see `LICENSE`. Included: uirelays (MIT) -- with my changes, the same
code as the `uirelays` branch, which is upstream's history and my commits on
top, ready for a pull request (`src/retroui/uirelays/RETRO.md`); **GNU
FreeFont** -- FreeSans, FreeSerif and FreeMono, subsets of release 0412
(GNU GPL v3 or later with the font exception,
`src/retroui/fonts/LICENSE-FreeFont.txt`; the exception covers documents
that embed the fonts; see "The fonts" for apps); the Nerd Fonts symbols
(MIT and SIL OFL, `src/retroui/fonts/LICENSE-NerdFonts.txt`); the countries
and (0.99.43) their regions of Natural Earth (public domain, `src/retroui/fonts/LICENSE-NaturalEarth.txt`);
the handwriting fonts of `retroui/board` -- Caveat, Patrick Hand, Architects
Daughter, Gochi Hand, Indie Flower and Aref Ruqaa (SIL OFL 1.1,
`src/retroui/fonts/hand/OFL-*.txt`).
The look follows Windows 3.1 as recreated by the Win31 project of
Wiesław Šoltés (MIT); no Microsoft code, fonts or pictures are included,
and the pixel icons are original, drawn in the manner of the period.
`tools/genfreefont.py`, `tools/genfonts.py`, `tools/genicons.py` and
`tools/genworld.py` rebuild the text fonts, the icon font, the icons and
the map.

One example is not MIT: `examples/ramsatv/` (Ramsa TV) is GNU GPL v3 -- its
`LICENSE` -- because it carries FFmpeg's sound decoders, built for it (the
script and the sources they are built from are in its folder). Read it for
how a whole app is made; copy from it only into a GPL app. The nimble package
carries no example.

## Developer

Retro Nim UI, Retro Atelier, Retro Files and the examples are developed by
**Sultan Al Isaiee (@foxoman)** -- [www.foxoman.net](https://www.foxoman.net),
[sultan@foxoman.net](mailto:sultan@foxoman.net). Co-author: Claude, Anthropic's AI. Every app made with the kit
says so in its About box (`RetroCredit`, `RetroWebsite`, `RetroEmail` in
`retroui/core`).
