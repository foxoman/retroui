# Tutorials

Step-by-step lessons, from a first window to your own controls, the stores, a whole phone app, a desktop app by the guidelines, a game, an app made fast and light, and a strip of photos that bends. Each step is a whole program you can run, with a picture of what it draws; the pictures are made from the very programs (`sh tools/tutorialshots/make.sh`), so code and pictures never drift apart. A step builds by itself, `nim c -r step1.nim` as well as `retrokit run step1.nim` (which adds `-d:release -d:useMalloc`, nothing more); its `#>` lines are the picture's script, comments to Nim, and can go. Start with [Start here](00-start-here/), then go in order, or jump to what you need.

| | Lesson | You make | Time |
|---|---|---|---|
| | [Start here](00-start-here/) | the kit installed, a first app, `--watch`, Retro Designer | 10 min |
| **Easy** | [1 Hello, and the frame](01-hello/) | a window that greets you: immediate mode in three steps | 15 min |
| | [2 A to-do list](02-todo/) | lists, check boxes, a file saved when it changes | 20 min |
| | [3 A tip calculator](03-tip-calculator/) | numbers, sliders, rows and forms | 20 min |
| | [4 Notepad](04-notepad/) | menus, open and save, "Save changes?", a status bar | 30 min |
| **Intermediate** | [5 Contacts](05-contacts/) | a form and a grid from one Nim type, Undo, CSV | 30 min |
| | [6 A news reader](06-news-reader/) | work on a worker thread, feeds, a list beside its details | 30 min |
| | [7 A dashboard](07-dashboard/) | tiles, charts, a graph that moves | 25 min |
| | [8 Other languages](08-translate/) | Arabic right to left, plurals, `retrokit strings` | 20 min |
| **Mobile** | [9 Phone layouts](09-phone-layouts/) | one app right on a desktop and a phone: pages, a bottom bar | 25 min |
| | [10 Android and iOS](10-android-ios/) | an APK without the SDK, the phone's Back, sound in the background, iOS | 30 min |
| **Web** | [11 The app as a web page](11-web/) | WebAssembly, CORS, files and threads in the browser | 20 min |
| **Advanced** | [12 Your own control](12-own-control/) | a gauge for the mouse, the keyboard and screen readers | 40 min |
| | [13 Your own loop, and threads](13-own-loop-threads/) | what `app` is made of; what a worker may touch | 30 min |
| | [14 The system's own APIs](14-system-apis/) | Win32, Objective-C, Java and D-Bus from Nim | 30 min |
| | [15 Testing](15-testing/) | tests without a window; an app driven by its controls' names | 30 min |
| | [16 Shipping](16-shipping/) | packages for every store, signed updates inside the app | 30 min |
| **A whole app** | [17 A whole phone app](17-whole-app/) | tasks and notes: a tab bar, pages with Back, a list edited in place, its APK | 45 min |
| | [18 A desktop app by the guidelines](18-guidelines/) | menus that say what they do, a property sheet, a check box of three states, Undo, "Save changes?" | 30 min |
| **A game** | [19 A game](19-game/) | a game's own screen, a fixed step, sprites, the keys and a controller, sparks and sounds | 30 min |
| **Fast and light** | [20 Fast and light](20-fast-and-light/) | the app measured, a frame at rest that allocates nothing, the lowest lag under a finger | 30 min |
| | [21 A strip that bends](21-reel/) | a finger's drag on a control of your own, a value thrown to a step, a picture over a mesh, photos off the frame | 25 min |
| **Beyond the window** | [22 An effect of your own, and things that move](22-shader-motion/) | a shader of the app's own on every GPU and the processor, a thing along a line, a shape into another, an SVG that moves | 30 min |
| | [23 Work while the app is closed](23-closed-app/) | a check every so often, the device's start, a Quick Settings tile, a service, the home screen's widget | 30 min |

| | | |
|---|---|---|
| ![Lesson 1](01-hello/step3.png) | ![Lesson 5](05-contacts/step2.png) | ![Lesson 9](09-phone-layouts/step2.png) |
| ![Lesson 6](06-news-reader/step2.png) | ![Lesson 7](07-dashboard/step2.png) | ![Lesson 12](12-own-control/step3.png) |

If you know immediate-mode toolkits already (Dear ImGui, egui), [the syntax study](../docs/syntax.md) is the short way in; [the controls guide](../docs/controls.md) has every control with its pictures; [the examples](../examples/README.md) are whole apps to read.
