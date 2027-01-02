# Retro Nim UI

**Developed by Sultan Al Isaiee [@foxoman](https://github.com/foxoman)** --
[www.foxoman.net](https://www.foxoman.net) -- [sultan@foxoman.net](mailto:sultan@foxoman.net)  
Co-author: Claude (Anthropic)

One Nim file, an app on **Windows, macOS, Linux, Android, iOS and the web**.
No GTK, Qt, SDL, Electron or Java to install -- not for you, not for the
people who use it: one small program that starts at once, sleeps when nothing
happens and draws only what changed. It began as Windows 3.1's look, and that
is still where an app starts on a computer; five more looks are one line away.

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

That is the whole program. The code under `app` runs for each frame; a control
is a call that draws itself and says what happened: `button` is true when it is
pressed, `edit name` edits your own variable. There are no callbacks, no
objects to keep and no form files.

![Retro Files, a file manager made with Retro Nim UI](docs/filemanager.png)

## Start

You need **Nim 2.4.4 or newer** and a **C compiler** (Windows: `choosenim`
brings one; macOS: `xcode-select --install`; Linux: `gcc` or `clang`, no `-dev`
packages; a phone: Termux's `pkg install nim clang`).

```sh
nimble install retroui
retrokit new myapp --kind:business    # a ready app: hello, form, business, files, charts
cd myapp && nimble run
```

| Then | |
|---|---|
| `retrokit doctor` | what this machine has, what is missing and how to get it |
| `retrokit run --watch app.nim` | builds again and shows the new window on every save |
| `retrokit check app.nim` | your app looked over, on a desktop and a phone: words cut or pale, sizes wrong, controls with no name; `--fix` |
| `retrokit designer app.nim` | your file's windows drawn with the real controls: drag, drop, set, and the same file is written |
| `retrokit fast app.nim` | the build to hand out: a quarter faster than `run`'s |
| `retrokit small app.nim` | the smallest full build; `retrokit tiny app.nim` smaller still |
| `retrokit apk app.nim`, `aab` | Android, from any system, with no SDK, NDK, Gradle or Java |
| `retrokit web app.nim` | a web page that installs and works offline |
| `retrokit mac`, `ipa`, `msix`, `sign` | what each store takes |

The rest of it, system by system: **[Install](docs/manual/install.md)** and
**[BUILDING.md](BUILDING.md)**.

## Learn

| | |
|---|---|
| **[The tutorials](tutorials/README.md)** | lessons from a first window to a whole phone app and its APK; each step a program with a picture of what it draws |
| **[The everyday calls](docs/everyday.md)** | one page: what most apps are made of, and it stays as it is |
| **[The controls guide](docs/controls.md)** | every control with pictures, an example and its API |
| **[The syntax](docs/syntax.md)** | every form of the code and what it draws |
| **[The manual](docs/manual/README.md)** | everything else, by subject: files, charts, mail, maps, the GPU, tests... |
| **[The system's features](docs/system.md)** | notifications, sharing, permissions, the tray... with the same calls everywhere |
| **[The interface guidelines](docs/hig.md)** | how an app should behave, on a desktop and on a phone |
| **[The examples](examples/README.md)** | from five lines to whole apps |
| **[The site](https://foxoman.github.io/retroui/)** | all of this as an app made with the kit, two apps running in your browser, and [every exported name](https://foxoman.github.io/retroui/api/) |

Working with an AI assistant? Give it [skills/retroui](skills/retroui/SKILL.md)
and [llms.txt](llms.txt): the kit in the words it needs.

## What you get

- **Controls for real work.** Data grids of 100,000 rows the user sorts,
  groups, filters and arranges, forms with checks,
  trees, property grids, calendars, 21 kinds of chart, reports and PDF, a rich
  text and a code editor, maps, a 3D view, a canvas -- and a phone's own
  controls: bars, sheets, swipes, wheels, pull to refresh, on phones that fold too.
- **Six looks, light and dark.** Classic (3.1), Glass (today's iOS), Gloss
  (iOS 6), Harmony (flat), Web (shadcn/ui's way) and Lumen (Windows 11's), in
  43 color schemes or your own. The user can choose, and you decide whether
  they may ([Looks](docs/manual/looks.md)).
- **Small and light.** Hello is one file of 4.4 MB with every look, its fonts and
  icons, the GPU's drawing and the inspector in it, and holds 11 MB while it runs
  (3.3 MB of its own). `retrokit small --lean` makes it 2.3 MB, `retrokit tiny` under 1 MB
  (0.4 MB to download, 1.9 MB of memory of its own; an APK of 0.7 MB), 1.4 with the
  graphics card's drawing
  ([Speed and size](docs/manual/speed-and-size.md)).
- **Quick under a finger.** Only what changed is drawn, on the processor or
  with the system's own GPU API (Vulkan, Direct3D 12, Metal, WebGPU). A frame of
  the kit allocates nothing, and scrolling is held to half of a 144 Hz frame on
  every push ([Benchmarks](docs/benchmarks.md#scrolling-at-144-hz-09963)).
- **For everyone.** Screen readers on every platform, the keyboard for
  everything, input methods, Arabic and other right to left languages, India's
  scripts, spelling, the user's own text size and contrast -- with nothing for
  you to do but label a box.
- **The system's features, one call each.** Notifications, sharing, the tray,
  links, files, sign-in, updates, background work, purchases. And anything the
  kit has no call for, asked by its name ([`retroui/anyapi`](docs/system.md#anything-else-the-systems-own-api)):
  a service of a Linux desktop, Windows' own objects and hardware list, a page's
  browser, Java, Objective-C, a C library.
- **Careful with what it reads.** Every decoder and parser is fuzzed; the tests
  run under AddressSanitizer and as 32-bit programs too ([SECURITY.md](SECURITY.md)).

| | |
|---|---|
| ![Business data grid](docs/gallery-records.png) | ![Charts](docs/gallery-charts.png) |
| ![Planning: kanban, Gantt, agenda](docs/gallery-planning.png) | ![Map and 3D view](docs/gallery-map3d.png) |
| ![BMI Studio in the Glass look: light and dark, and on a phone](docs/examples/bmi.png) | ![Dial: a timer's dial beside the alarms, wide and on a phone](docs/examples/dial.png) |

## Made with it

The apps in [examples/](examples/README.md) are whole programs to use, read and
copy from; the ones marked • come ready with
[each release](https://github.com/foxoman/retroui/releases).

| | |
|---|---|
| **Office** | [Ledger](examples/README.md#ledger), [Invoice](examples/README.md#invoice), [HR Book](examples/README.md#hr-book), [Retro Mail](examples/README.md#retro-mail) •, [Notepad](examples/README.md#notepad), [Chart Viewer](examples/README.md#chart-viewer) |
| **Pictures and pages** | [Retro Atelier](examples/README.md#retro-atelier) •, an image editor that also lays out books, [Retro Board](examples/README.md#retro-board) •, a whiteboard |
| **The computer** | [Retro Files](examples/README.md#retro-files) •, [Retro Task Manager](examples/README.md#retro-task-manager), [Retro DNS](examples/README.md#retro-dns) •, [Dhakira](examples/README.md#dhakira) |
| **Sound, video, the web** | [Retro Podcast](examples/README.md#retro-podcast) •, [Retro Music](examples/README.md#retro-music) •, [Retro Navigator](examples/README.md#retro-navigator) •, [Retro Communicator](examples/README.md#retro-communicator) |
| **On a phone** | [Dial](examples/README.md#dial) •, [Retro Tasks](examples/README.md#retro-tasks), [Grow](examples/README.md#grow), [Reel](examples/README.md#reel), [Keys](examples/README.md#keys), a keyboard |
| **To learn from** | [Hello](examples/README.md#hello), [7GUIs](examples/README.md#7guis), [the Control Gallery](examples/README.md#control-gallery) •, [the system's calls](examples/README.md#native) |

Four more of my apps are made with the kit, each in a repository of its own with its releases:

| | |
|---|---|
| [Qaws](https://github.com/foxoman/qaws) قوس | A browser for Android tablets: tabs down a sidebar, spaces, pages side by side, on Firefox's engine |
| [Ramsa TV](https://github.com/foxoman/ramsa) رمسة | A player for your own TV playlists: phones, tablets and TV boxes |
| [Now Playing](https://github.com/foxoman/nowplaying) | What any app plays, in a small glass window that floats over the others |
| [Jamra](https://github.com/foxoman/Jamra) جمرة | A Hacker News reader for the desktop, Android and [the browser](https://foxoman.github.io/Jamra/) |

## Where it runs

| | Window | Drawn with |
|---|---|---|
| Windows | the system's, or 3.1's own frame | Direct3D 12, 11, OpenGL, or the processor |
| macOS | Cocoa | Metal, OpenGL, or the processor |
| Linux and the BSDs | X11 and Wayland, spoken by the kit itself | Vulkan, OpenGL, or the processor |
| Android 7 and newer | a native activity | Vulkan, OpenGL ES |
| iOS 14 and newer | UIKit | Metal |
| The web | WebAssembly made by clang alone | WebGPU, WebGL 2, or a canvas |
| Termux:X11, a console, a kitty terminal | | the processor |

What was tried on real devices and what the kit does not do is written down in
[Questions and limits](docs/manual/faq-and-limits.md#limits).

## Versions

The kit is 0.99.x: ready to build with, on its way to 1.0. The
[everyday calls](docs/everyday.md) stay as they are; a check in CI fails when
one changes. What may still move, and how a change reaches you:
[stability.md](docs/stability.md). From an older version:
[moving to 1.0](docs/moving-to-1.0.md). What is new: [CHANGELOG.md](CHANGELOG.md).

## License

MIT; see `LICENSE`. Included: uirelays (MIT) -- with my changes, the same
code as the `uirelays` branch, which is upstream's history and my commits on
top (`src/retroui/uirelays/RETRO.md`); **GNU FreeFont** -- FreeSans, FreeSerif
and FreeMono, subsets of release 0412 (GNU GPL v3 or later with the font
exception, `src/retroui/fonts/LICENSE-FreeFont.txt`; the exception covers
documents that embed the fonts; [the fonts](docs/manual/text-and-languages.md#text-and-icons)
says what it means for apps); the Nerd Fonts symbols (MIT and SIL OFL,
`src/retroui/fonts/LICENSE-NerdFonts.txt`); the countries and their regions of
Natural Earth (public domain, `src/retroui/fonts/LICENSE-NaturalEarth.txt`);
the handwriting fonts of `retroui/board` -- Caveat, Patrick Hand, Architects
Daughter, Gochi Hand, Indie Flower and Aref Ruqaa (SIL OFL 1.1,
`src/retroui/fonts/hand/OFL-*.txt`).
The look follows Windows 3.1 as recreated by the Win31 project of
Wiesław Šoltés (MIT); no Microsoft code, fonts or pictures are included,
and the pixel icons are original, drawn in the manner of the period.

The kit, its packages and every example here are MIT.

## Developer

Retro Nim UI, Retro Atelier, Retro Files and the examples are developed by
**Sultan Al Isaiee (@foxoman)** -- [www.foxoman.net](https://www.foxoman.net),
[sultan@foxoman.net](mailto:sultan@foxoman.net). Co-author: Claude, Anthropic's AI. Every app made with the kit
says so in its About box (`RetroCredit`, `RetroWebsite`, `RetroEmail` in
`retroui/core`).
