# Build and package

(Retro Nim UI 0.99.63 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

Builds for each system and the packages that ship: Windows, macOS, Linux, Android (APK and
AAB, without the NDK), iOS, a web page; signing, icons, translations.

## New in 0.99.63

- The AppImage is `NAME-VERSION-ARCH.AppImage`. `-o:DIR` holds the packages alone; what the build leaves is in `~/.cache/retro-linux`, `~/.cache/retro-mac`.
- `retroapk` adds `WAKE_LOCK` by itself for an app with `keepRunning`, `holdWork`, `notifyAt` or `wakeAppAt`, and the alarm's receiver.

## New in 0.99.62

- **Linux: `retrokit linux app.nim --appimage --name:"Notes" --version:1.2 --icon:notes.png`** builds the app and packs it: .deb, .rpm, .tar.gz with
  install.sh, PKGBUILD, AppImage. It is built by zig's clang (`pip install ziglang`) for glibc 2.31 and every x86-64 processor; `--arch:aarch64` for ARM64 from any
  machine; `-d:`, `--path:`, `--mm:`, `--opt:` go to Nim. In CI on `ubuntu-latest` (26.04) always so: a plain `nim c` there makes a program that
  stops on processors before 2013 (x86-64-v3) and under any older glibc, and nothing fails in the run.
- Given a program, `retrokit linux` reads what it asks for and warns (in GitHub Actions on the run's page). `elfNeeds(data)`, `hardToRun(needs)`
  (`retroui/elfneeds`) say it to a script of your own. The .deb depends on that glibc.

## New in 0.99.59

- `retrokit linux` sees a program that calls `askUnlock` and puts its polkit action in the .deb, the .rpm and the PKGBUILD: nothing to write. The
  .tar.gz's install.sh, for one user, cannot: `canUnlock()` is false there.
- `--opens:application/pdf,image/*,.rnote` for `retrokit linux`, `msix`, `mac`, `web` and for `retroios`, as `retroapk` had: the app in "Open With", its own
  ending told to the system. The files come as `sharedIn()` (phones, a page) or `openedFiles()` (`retroui/shell`, a desktop).
  `retrokit web --share-target:text/plain,image/*`: the installed page in Android's share sheet.
- `--files:DIR` for every packager now, `mapAsset("words.db")` (`retroui/mapfile`) to read one of them on any system. `retroapk --store:"*.pack"`: kept
  unpacked in the APK and the bundle, read in place.
- Android: build again. A field focused as the app opens brings up the keyboard, and `share(files = ...)` sends them all.

## New in 0.99.58

- The name by language: `--name:"My App" --name:ar:"تطبيقي"` (APK, AAB; the icon's, the settings', the widget's, the keyboard's), one
  `--name:LANGUAGE:TEXT` for each, the plain one for all the others.
- C of your own links EGL, OpenGL ES, OpenSL ES, zlib, Vulkan, jnigraphics, mediandk without the NDK; AAudio and nativewindow
  with `--min-sdk:26`. C++ is still the NDK's.

## New in 0.99.57

- An APK with GeckoView: `retroapk` says "the engine's script mended: a closed page's memory comes back" as it puts `omni.ja` in (Firefox
  162's window script takes its listeners back; an engine that does it itself goes in as it is). Nothing to do.
- `retrokit fast app.nim` / `nimble fast`: the build to ship on a computer.
- `retroapk` builds with Clang, lld and the Android files it carries even where an NDK is (GitHub's machines). An app with C++
  goes to that NDK by itself, and says so; `--toolchain:ndk` for it from the start, `--toolchain:clang` for never. On GitHub:
  `sudo apt-get install -y clang lld llvm` before it.

## New in 0.99.56

- iOS: the app's window is a scene's. `retroios` writes it in the Info.plist; one of your own needs
  `UIApplicationSceneManifest` with `UIApplicationSupportsMultipleScenes` false and, under
  `UIWindowSceneSessionRoleApplication`, a configuration whose `UISceneDelegateClassName` is `UrSceneDelegate`.
  Without it an app built with iOS 27's SDK is stopped at its start.

## New in 0.99.49

- `retroapk app.nim --pgo`: the app is run once on this computer (12 s; `--pgo:20`) and the APK built
  fast from what that taught; it takes Clang and a screen, or xvfb. A plain release build has the kit's own
  profile already: nothing to do (`--no-profile`: without). Not with `--tiny` or `--debuggable`.
- (0.99.61) A release APK's native code has guards: the stack protector, on arm64 signed return addresses and marked landings (BTI), about 30 KB.
  A `.so` or `.a` of someone else's without the marks turns the landings off for the app's library: retroapk says so. `--no-harden`:
  without; `--tiny --harden`: with.
- A tiny program runs threads and jobs as any other: `--tiny` is no reason to drop them.

## New in 0.99.48

- `retrokit tiny app.nim --looks:classic`: under 1 MB on Linux and Windows. `--gpu`: the graphics
  card's drawing too (Vulkan, Direct3D 12 and 11, Metal), 0.4 MB more; `--gpu:all`: OpenGL behind it.
  `retroapk app.nim --tiny [--gpu] [--looks:LIST]`: an APK of 0.7 MB. The icons' font, the pixel icons
  and India's scripts go in when the source names them; text that comes from elsewhere: `-d:retroIndic`.
  No `RETRO_SCRIPT`, `RETRO_SNAPSHOT` or inspector in a tiny program: test a full build.
- `retrokit check app.nim [--fix] [--source]` before any package.
- iOS and macOS want a reason for each thing the app asks: `--usage:"camera=To scan a code; place=To show
  what is near"` (`retroios`, `retrokit mac`); without it a plain one is written.
- A web page: its words are chosen and copied, links are links, the browser's keys and menu work: do not
  stop them. An app with its own font waits for no font of the kit's; `-d:retroFonts=none` leaves
  them out of the folder. `retrokit spell en ar`: the dictionaries `retrokit web` packs.

## New in 0.99.47

- `retrokit tiny app.nim [--looks:classic,web]`: the smallest program: the
  processor draws, the system's fonts, only the looks named, no crash screen and no inspector. For a
  small tool with controls. It keeps Arabic, screen readers, the keyboard, every control. An app with
  icons adds `-d:retroIcons` (the symbols) or `-d:retroPixelIcons`.
- `retrokit small` leaves out what is never called, on Linux too. `--why` for either says what each
  module brings.

## New in 0.99.15

Nothing new to call. The kit's own run builds an APK with `--toolchain:clang` (no NDK) in its
tests (`tests/test_apkclang`, 0.99.13): a C file that needs a header the carried sysroot lacks
fails there, not in an app's build.

## In detail

- Translations: `retrokit strings app.nim --lang:ar` writes app-ar.txt;
  `setUiLanguage("ar", @toolkitArabic, loadUiStrings(path))` (or a
  `const` table of `("English", "translation")` pairs, keys without the
  mnemonic's `&`); numbers in text with `trn(n, "{n} file", "{n} files")`;
  `RETRO_LANG=pseudo` shows what is not translated. Every text the user
  reads goes through a control or `tr` -- a status line drawn with `text`
  is `tr(...)` first; a text glued from fixed parts and values
  (`"Could not open " & name`, `"Page " & $i & " of " & $n`) has its parts
  translated when they are keys with their spaces ("Could not open ",
  " of "). docs/manual/text-and-languages.md has the whole of it.

```sh
nim c -r -d:release -d:useMalloc app.nim                      # this computer
nim c -d:release -d:mingw --cpu:amd64 --app:gui app.nim        # Windows .exe from Linux/macOS (MinGW)
RETRO_APP=photo nimble exe                                     # a kit example for Windows: zig 0.15's clang, else MinGW
retroapk app.nim --name:"My App" --id:com.me.myapp             # Android APK: no SDK, no NDK needed
retroios app.nim --simulator --run                             # iOS, on a Mac with Xcode
retrokit small app.nim                                         # smallest desktop build
retrokit small app.nim --lean --why                            # ... and what each module adds, who brings it, how to leave it out
retrokit web app.nim                                           # a web page (clang + lld, no Emscripten)
retrokit web app.nim --threads                                 # ... and a build with threads where the browser allows
retrokit run --web --watch app.nim                             # ... served, rebuilt on every save
retrokit web site.nim --files:pages --lazy-files --html:intro.html   # a site: pages read as opened, a headline until the app stands, words for search engines
retrokit web tool.nim --wasi                                   # a WASI program (Wasmtime, Wasmer, WAMR, Node): no window
retrokit web app.nim --player && retrokit play build/player/app.wasm   # the Retro Player: the app in its window, sandboxed
retrokit package new retro_maps                                # a Retro package to start from (docs/packages.md)
nim c -d:release -d:retroFonts=ui app.nim                      # fewer fonts built in: a smaller program
nim c -d:release -d:retroFonts=none -d:retroAppFontDastkhat app.nim   # its own font only; the rest the system's (setFontFallback([ffSystem]))
retroapk app.nim --home                                         # a launcher: it answers Home
retroapk app.nim --ime:en_US,ar                                 # a keyboard (retroui/ime), its settings page at its icon
```

For the stores (all made in Nim; `--help` on each; BUILDING.md "Shipping
to the stores"):

```sh
retrokit aab app.nim --key:upload.pem --cert:upload.der        # Google Play (an App Bundle)
retrokit sign app.exe --key:k.pem --cert:c.pem --timestamp:http://timestamp.digicert.com
python3 tools/winimports.py --check app.exe                    # what an antivirus sees: its import table, nothing held against it
retrokit msix app.exe --name:Company.App --version:1.2.0.0 --key:k.pem --cert:c.pem
retrokit mac app --name:"My App" --id:com.me.app               # .app signed ad hoc (any system)
retrokit mac app --sign:"Developer ID Application: ..." --notarize:PROFILE   # on a Mac
retroios app.nim --sign:... --profile:appstore.mobileprovision --ipa        # App Store
retrokit model car.blend                                       # a 3D model as the .glb the app carries
```

Without `--key`/`--cert` a test key is made (never publish with it).

A Linux build runs on X11, on Wayland (its own driver, no libwayland) and
on a console with no desktop (the screen driver: DRM/KMS or the
framebuffer, evdev input): `RETRO_DRIVER=x11|wayland|kms|fb` chooses,
`-d:wayland` or `-d:kiosk` builds only one. A web build is 32-bit with no
raw sockets: keep work short in the frame (without `--threads` the kit's
`background` tasks run there); code that starts threads compiles both
ways (`when compileOption("threads")`); `httpRequest` reaches the page's
own site with a short address; a file written in `/downloads` goes to the
user; chat (`retroui/xmpp`) needs `--threads` and a server with a
WebSocket.

In Termux on Android, `nim c -r app.nim` runs the app on Termux:X11
(`pkg install x11-repo termux-x11-nightly libx11`): it starts the X server
when none runs, brings Termux:X11 to the front and fills its screen;
`retroapk` makes the APK. To see the app as a desktop window while working
on it: `retrokit run --window app.nim` (`RETRO_WINDOW=1`): a desktop drawn
over the screen, the app at its own size grown by the tablet's density, in
the middle, in its 3.1 frame, moved and sized there, kept in view when the
screen changes size; `--scale:N`, `--size:WxH`, `--theme:NAME` too.
`retrokit run --live app.nim` (`--window` + `--watch`) builds it again on
every save and shows the new one where the window was; the app's variables
start fresh each time but for what `keep` names (`import retroui/keep`;
`keep page, names` after they are declared: each comes back as the run
before left it -- anything `std/jsonutils` reads and writes; nothing is kept
outside `--watch`). `retrokit run --android app.nim` builds the APK, installs
it on the phone adb sees, starts it and shows its log (`--watch`: again on
every save). `retrokit run --hot app.nim` (0.99.8, Linux and the BSDs)
keeps the window itself: the app's own modules built into a library on every
save and loaded between two frames -- the scrolls, what was typed, the focus,
the pictures stay; the app's variables start again (`keep` as with --watch);
the kit's code changed, or a library that does not load: started again.
Nothing to do in the app: `app`'s block is the frame. `retrokit run --watch app.nim` does the same on any
desktop (Windows, macOS, Linux): the X11, Windows, macOS and SDL drivers
reopen the window where it was ($RETRO_WINDOW_STATE, `keptWindowPlace` /
`keepWindowPlace` in `uirelays/services`). (`uirelays/target`: `androidApp` is an APK,
`androidShell` a program in Termux.) A program that manages other X11
windows (a window manager, a desktop) gets every event first with
`x11EventHook` (`retroui/uirelays/drivers/x11_driver`; `x11Display`,
`x11Window`, `x11Wake`): see Retro Desktop, github.com/foxoman/retrodesktop.
On X11 the cursors are drawn at the screen's scale when it is 150% or more
(`x11DrawnCursors`: 1 always, 0 never).

A window drawn inside the window (a preview, a guide's picture, a
designer): `windowBox(rect): body` lays `body` out as a window at that
rectangle (its menu bar, bars and dialogs kept in it), `inert: body` draws
without input (its dialogs and menus do not take the window's);
`showMenu(["&File"])` / `hideMenu` open a menu bar's menu as if clicked;
`ui.measuring` with `notePlaced` tells where things were drawn.

`retroapk` needs only clang with lld (or Zig); without either it fetches
the NDK. Keep `~/.retro/android` (the signing key) for updates. It adds
the permissions the app's code needs (camera, microphone, notifications,
the place, vibration, the network) and says which; the app asks the user
the first time a feature is used and must go on when the answer is no
(every call answers false or "denied", never raises). In Termux a build
runs at most four C compilers (`--jobs:N`; Android stops builds with too
many, "signal 9": BUILDING.md, "Building on a phone or tablet"). The
APK's library is stripped; its names are kept beside it in
`APP-symbols/ABI/libmain.so`: keep that with each APK, and `retrokit
symbolize report.txt APP-symbols` names a crash report's frames
(`--debuggable` leaves them in the APK). The activity is `singleTask`:
the app's start runs once in a process, so an app's globals are set up
once.

An APK is made for Android 16 (API 36: Google Play's floor for new apps and updates since
August 2026; `--target-sdk:N` for another). What that means for an app (0.95,
docs/android-audit.md): Back is not a key on Android 16 -- the kit's activity listens for it
and gives it to the app as the key always came (`backPressed`, Esc), so nothing changes in the
app; Java of the app's own (`--java:DIR`) that shows a view in a window of its own listens with
`RetroActivity.onBackOfView(view, runnable)`, never for `KEYCODE_BACK`. A tablet turns and sizes
the app as the person holds it whatever `--orientation` says (a phone's only): lay out for every
size. The app is laid out under the bars and the camera's cutout, and told where they are: the
kit keeps its window's content out of them (`ui.safe`, for a part you place yourself). With a
mouse the pointer is the kit's (text, hand, sizing arrows). Any app may start another's
activity, so an APK made without `--debuggable` takes only its look's `RETRO_` settings from
its start (`RETRO_THEME`, `RETRO_SCALE`...): drive one (`RETRO_DRIVE`) built with
`--debuggable`. A notification's buttons and the widget's carry the app's own key; an action
without it is not taken.
A Windows function an app declares itself: `{.stdcall, winapi: "user32",
importc.}` (`import retroui/uirelays/drivers/winimport`), not `dynlib` --
looked up by name as it starts is how a loader hides what it calls, and
antivirus programs call such a program a virus (BUILDING.md).
`retrokit run --web --threads` builds once; `--lto:thin` links a web page
with much less memory. A page runs under a CSP -- its own scripts, no inline
script: an app with a script in its `--html`/`--head` builds with `--no-csp`
--, each file with its hash; `--size-report` says what fills `app.wasm`.
Details per OS in BUILDING.md.

**Retro packages** (docs/packages.md): a Nimble package an app imports and
has nothing else to do for -- `import retro_gauges` (`dial`, a dial gauge),
`import retro_exoplayer` (0.8: `pausedBy`; `exoView`: ExoPlayer on Android, `videoView`
elsewhere; 0.2: `streamView(url, r, key, headers, audioLanguage, textLanguage,
texture, shape)` -- a stream's picture alone for a TV's player: HLS,
DASH, MPEG-TS, retries, `StreamEvent.tracks` and `.cue`, `streamChoose`,
`streamPreload`, FFmpeg's sound decoders with the app's `libffmpegJNI.so`). A package's module calls the system's own code through
`retroui/glue`: `retroGlue(android = "android", web = "web")` names its
folders (its `classes.dex`, its `.js`), `glueCall(target, what, args)` calls
its Java's static `call` or its script's registered function ("" elsewhere),
`onGlue(channel, handler)` hears what they post (any thread, between
frames), `glueView(key, rect)` lays its own view every frame
it is drawn (Android: under the app's drawing, the app's controls on it). `retrokit designer` builds the designer with the controls of
the packages the file imports (their `designer.nim`).

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Building without `-d:release -d:useMalloc` | slow, and the memory never goes back to the system | `nim c -d:release -d:useMalloc` |
| A model, a font that is not free, or a key in the package | the package is not yours to ship; a key leaked | download models when asked; keep keys out of the repository |
| A translation file edited by hand without `retrokit strings` | new texts missing | `retrokit strings app.nim --lang:ar` again |
| An APK without `--debuggable` for testing with the driver | `RETRO_DRIVE` ignored | `--debuggable` while testing |
| Signing keys in the app's folder | they go with the source | `$RETRO_KEYS`, outside the repository |

## In five lines

1. `-d:release -d:useMalloc` for every build that ships.
2. `retroapk`, `retroios`, `retroweb` package for each system.
3. Android builds need no NDK (`--toolchain:clang`).
4. Keys and models never in the package.
5. BUILDING.md has every system's steps.
