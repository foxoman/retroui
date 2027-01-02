# Retro packages

A Retro package is a Nimble package that adds to Retro apps: controls of Nim only, or code of a
system's own -- Java on Android, JavaScript in a page, C, C++ and Objective-C anywhere -- called
from Nim and calling back. An app imports it as any Nim module; that is all. `retroapk` puts the
package's Java in the APK, `retroweb` its scripts in the page, `retrokit designer` its controls
in the Widget Box. Nothing to copy, no build file to edit.

I wanted this so a wrapper written once -- ExoPlayer, a maps SDK, a payment library -- can live
in its own repository and be used by anyone in one line.

Five packages come with the kit, in `packages/`:

| | What | Made of |
|---|---|---|
| [retro_gauges](../packages/retro_gauges) | `dial`: a dial gauge -- a speed, a level, a load -- in Retro Designer too | Nim only |
| [retro_exoplayer](../packages/retro_exoplayer) | `exoView`: Media3's ExoPlayer on Android (HLS, DASH, MP4, WebM...), the kit's `videoView` elsewhere; 0.2: `streamView`, a stream's player for a TV's (headers, retries, tracks, subtitles' words, preload, FFmpeg's sound decoders, its picture under the drawing or from the GPU); 0.7: the sound's focus, on with the app away; 0.8: who paused it (`pausedBy`) | Nim, and Java with ExoPlayer in it |
| [retro_geckoview](../packages/retro_geckoview) | (0.99.32) GeckoView, Firefox's engine, as a `webView` engine on Android (arm64; x86_64 on an emulator): `useWebEngine("gecko")`; each page a GeckoSession drawn by GeckoDisplay into a surface the kit lays out; profiles, private pages, tracking protection, a built-in extension for the app's scripts, styles and rules; 0.2 (0.99.33): a page's file input through the system's picker, each tab's zoom, extensions put in and taken out (`geckoExtensions`, `geckoInstallExtension`), tracking protection's level (`geckoTracking`), the app's shortcuts kept from its pages; 0.2.1 (0.99.35): built against GeckoView 162 too (a context element's text asked for by reflection); 0.3 (0.99.52): the keyboard in a page, what a page asks in the kit's dialogs, windows that know their opener, add-ons' buttons and popups, passwords, translation, PDFs, error pages, the block list as the engine's own rules | Nim, and Java built against GeckoView (`build-dex.sh`; the APK takes GeckoView with `retroapk --maven`) |
| [retro_shizuku](../packages/retro_shizuku) | (0.99.34) Shizuku's shell rights on an Android phone that is not rooted: `canRunAsShell`, `runAsShell(key, command)`, `shellNow(command)`; with it the kit's `sysmon` reads the other apps' processes (Dhakira's Apps page) | Nim, and Java calling Shizuku's API by reflection (the APK takes Shizuku's API and provider with `retroapk --maven`) |
| [retro_cef](../packages/retro_cef) | (0.99.20) Chromium -- CEF -- as a `webView` engine (`engineName = "cef"`), its pages painted in the app's frame (`inFrame = true`), input given as Chromium's own; Linux first; 0.1.1 (0.99.35): `get-cef.sh` takes CEF's .tar.xz archives | Nim against CEF's C API and its library (`get-cef.sh`, `-d:cefRoot`) |

## Using one

```sh
cd packages/retro_gauges && nimble install          # (from this repository; a package of its own: nimble install NAME)
```

```nim
import retroui, retro_gauges, retro_exoplayer

var speed = 72.0
app "Car", 640, 480:
  row:
    dial(speed, hi = 180, label = "Speed", unit = "km/h", w = dp(160), h = dp(130))
    dial(0.4, hi = 1, label = "Fuel", digits = 2, zones = [(0.15, dialBad), (1.0, dialGood)],
         w = dp(160), h = dp(130))
  slider(speed, 0, 180)
  let film = exoView("https://example.com/film.m3u8", height = dp(240))
  if film.ended: label "The end."
```

Build as always -- `retrokit run`, `retroapk app.nim`, `retrokit web app.nim`, `retroios`. The
builders say what they took:

```
  a package's Java: .../retro_exoplayer/src/android
  a package's script: .../retro_hello/src/web/retro_hello.js
```

A package in a folder of yours, not installed: `--path:` its `src` (`retroapk app.nim
--nim:--path:../retro_exoplayer/src`, `retrokit web app.nim --path:../retro_exoplayer/src`).

`retrokit designer app.nim` finds the packages the file imports (`nimble path`) and builds the
designer with their controls: they are in the Widget Box under **Packages**, the inspector edits
their parameters, the designer draws them as the app will. A package not installed:
`retrokit designer app.nim --package:../retro_gauges`.

## Making one

```sh
retrokit package new retro_hello
```

```
retro_hello/retro_hello.nimble
retro_hello/src/retro_hello.nim              the module: what apps import
retro_hello/src/android/Glue.java            its Java (Android)
retro_hello/src/android/build-dex.sh         makes retro_hello/src/android/classes.dex from it
retro_hello/src/web/retro_hello.js           its script (a page)
retro_hello/src/retro_hello/designer.nim     its controls in Retro Designer
retro_hello/tests/test_retro_hello.nim       nimble test
retro_hello/README.md
```

Name it `retro_` and what it does (`retro_maps`, `retro_payments`): `retrokit designer` looks
for packages by that start. Publish it as any Nimble package (its own repository, `nimble
publish`).

### A control of Nim only

A proc that places itself and draws with the kit is a control: `place` for its rectangle,
`interact` for clicks and the focus, `fill`, `text`, `polygon`, `disc`, `thickLine`, `ui.theme`
for its colors, `accessNode` for screen readers. retro_gauges is one (a hundred lines):

```nim
proc dial*(value: float; lo = 0.0; hi = 100.0; label = ""; unit = ""; w = 0; h = 0;
            zones: openArray[(float, Color)] = []; digits = 0; ticks = 10) =
  let r = place(if w > 0: w else: 0, if h > 0: h else: dp(120), fill = w <= 0)
  let th = ui.theme
  ...
```

It runs wherever the kit runs, the web and the Retro Player included.

### Code of the system's own

`retroGlue` names the package's folders, beside its module:

```nim
import retroui, retroui/glue
retroGlue(android = "android", web = "web")
```

It writes a mark into the C of every app that imports the package; `retroapk` and `retroweb`
read the app's C and take each package's folder once. A package the app does not import leaves
no mark, so nothing of it goes in.

**Nim to the package's code:**

```nim
let answer = glueCall("org.retro.hello.Glue", "hello", "Nim")   # target, what, args...
```

- Android: the static `call` of the class `target`, from the APK's dex:

  ```java
  public static String call(Activity a, String what, String[] args)
  ```

  It runs on the app's thread: work for the main thread goes through `a.runOnUiThread` (as
  ExoPlayer's does), and what Nim reads back is best kept ready (retro_exoplayer keeps the
  position four times a second, answered at once).
- A page: what the script registered under `target`:

  ```js
  Retro.glue.register("org.retro.hello.Glue", {
    hello(name) { return "Hello from the page"; },
  });
  ```

- Elsewhere `glueCall` answers `""`: the package's Nim answers itself there.

**The package's code to Nim**, from any thread:

```java
RetroGlue.post("hello", "greeted", "Nim");          // Java
```
```js
Retro.glue.post("hello", "greeted", "Nim");         // a page
```
```c
retro_glue_post("hello", "greeted", "Nim");         /* C, C++, Objective-C */
```

```nim
onGlue("hello", proc (event, data: string) =
  echo event, " ", data)
```

The handler runs between frames, on the app's thread; a frame follows, so what it changed is
drawn. A library loaded while the app runs (`nativeLib`) gets the function from
`gluePostAddress()`.

**A view of the package's own over the app's window**, where the app lays it out -- a video, a
map, a camera's picture:

```java
RetroGlue.view(activity, "exo-1", surfaceView);    // Android: the view, by its key
```
```js
Retro.glue.view("exo-1", element);                 // a page: the element
```
```nim
glueView("exo-1", rect(x, y, w, h))                # every frame it is drawn
closeGlueView("exo-1")                             # let go
```

It is hidden in a frame that does not draw it; on a page also while a menu or a dialog is over it (it
sits above the kit's drawing there).

On Android it lies under the app's picture (since 0.99.55 always, with nothing asked for): what
the app draws after it -- a player's controls, subtitles, a card -- is drawn on it, a menu or a
dialog over it leaves it shown, and a press no control of the app takes there goes to the view,
its moves and its end with it (`underView`). A SurfaceView of the package's own keeps its
default order there (not `setZOrderMediaOverlay`): the app's picture is the one in front. Since 0.99.52
Android itself hands a press there to the view, past the app's frames, and all that follows it;
`keys = true` gives the view the keyboard with it, as a web page's text box needs.

Two views that lie on each other -- a page in a card over a page, a small video over a large one --
come out in the order they are drawn: the later one is over (0.99.52; `liesOver(key)` says so). Two
surfaces of one window have no order of their own, so the kit tells the later one's SurfaceView;
there are two levels, not three.

A screen reader finds the view and what is in it, beside the app's own controls, and a finger that explores
the screen is handed to it (0.99.57): nothing to do for a player or a map with words of its own.

A view an accessibility service reads -- a web engine's page -- must be one that holds others (a
`FrameLayout` with the surface in it, not a `SurfaceView` of its own): GeckoView takes the view it is
given as a `ViewParent` when it tells a screen reader of the page, and an app whose view is a plain
one stops as soon as any such service is on.

### Android: the package's dex

A package's `retro_hello/src/android/` holds `classes.dex` -- what the APK gets -- and, if the package needs entries in
the manifest (a service, a permission), `manifest.txt` as `retroapk --java` takes it (a value with spaces in quotes: `android:label="Quick note"`). The
package's users build no Java: `build-dex.sh` makes the dex, and it is kept in the package.

- It compiles the Java against an `android.jar` and a stand-in of the kit's `RetroGlue` (every
  retro APK has the real one), then D8 makes the dex (from Google's Maven, no Android Studio).
- A library from Google's Maven (an AAR) goes in the same dex, shrunk by R8 to what the Java uses:
  retro_exoplayer's `build-dex.sh` takes Media3's parts and Guava, keeps
  `ExoGlue.call`, and moves the rest under `org.retro.exoplayer.lib` -- so two packages with a copy
  of the same library cannot clash in one APK. ExoPlayer is 1.1 MB of dex that way.
- **One copy of a library** (0.99.7): two packages -- or a package and the app -- that each carry
  a library unrenamed put the same class in two dex files; `retroapk` stops then, naming the class
  and both places. A package whose library an app may bring itself offers a dex without it, chosen
  by a flag: retro_exoplayer's `-d:exoplayerShared` takes `packages/retro_exoplayer/src/android-shared/` (ExoGlue alone,
  Media3 as Media3 names itself) and the app adds Media3 with `--maven` (its README).
- One dex per package (64K methods at most). A library with resources (layouts, a theme) does not
  fit: a package makes its views in code.
- An app that imports a package whose dex was not built yet still builds; `retroapk` says so.

### A page: the package's scripts

Every `.js` in a package's `retro_hello/src/web/` goes in the page, before the app starts, with its hash (`integrity`)
and in the service worker's cache. The page runs under its CSP: a package's script cannot use
`eval` or put inline scripts in the page; it can fetch from anywhere, show pictures, videos and
frames from anywhere. `Retro.glue` is there when it runs.

### iOS, macOS, Windows, Linux

A package calls the system straight from Nim there: `{.compile: "x.c".}`, `{.compile: "x.m".}`,
`{.passL: "-framework AVKit".}`, `importc`; or at run time `nativeLib`, `nativeProc`, `objcSend`
(`retroui/native`). Its C posts back with `retro_glue_post`. `glueView` is Android's and the
page's for now: elsewhere a package draws its pictures itself (`drawBitmap`).

### In Retro Designer

A package's `retro_hello/src/retro_hello/designer.nim` adds its controls once the kit's are in:

```nim
import std/tables
import retrodesigner/[registry, values]
import ../retro_gauges

proc callDial(a: var Args): Value =
  dial(a.argFloat(0, 0.0), hi = a.argFloat(1, 100.0), label = a.argStr(2, ""))
  Value()

packageControls.add proc () =
  controls["dial"] = Control(name: "dial", module: "retro_gauges", doc: "A dial.",
    overloads: @[Overload(params: @[
      Param(name: "value", typ: "float", default: "", kind: kFloat),
      Param(name: "hi", typ: "float", default: "100.0", kind: kFloat),
      Param(name: "label", typ: "string", default: "\"\"", kind: kStr)], call: callDial)])
  widgetBox.add Example(name: "dial", title: "Dial", about: "A dial.", part: "Packages",
    w: 200, h: 150, code: "dial(72, label = \"Speed\")", imports: @["retro_gauges"])
```

The parameters are in the order the call reads them (`argFloat(0, ...)` is the first). An
example's `imports` are added to the file it goes into.

## Checked

`tests/test_glue.nim`: the marks, only for the packages an app imports, each once; a post from
another thread heard between frames; `glueCall` on a desktop; `retrokit package new`; an app
importing retro_exoplayer, retro_gauges and a new package; the packages' designer modules.
`tests/web/run.sh`: a package's script in a real browser -- called, its post heard, its element
shown over the canvas, under the page's CSP with its hash. Android's side -- the dex in the APK,
ExoPlayer playing -- on a phone.
