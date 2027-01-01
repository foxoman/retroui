# Platforms and stores

Android, iOS, web pages, screens without a desktop, and what each store takes.

[The manual](README.md) · before: [The system, the device, packages](system-and-packages.md) · next: [Speed and size](speed-and-size.md)

On this page: [Platforms](#platforms) · [Android](#android) · [iOS](#ios) · [Apps as web pages](#apps-as-web-pages) · [Screens without a desktop](#screens-without-a-desktop) · [Shipping to the stores](#shipping-to-the-stores)

## Platforms

| Target | Driver | Build | Checked |
|---|---|---|---|
| Linux / BSD, X11 | X11 (Xlib loaded at run time) | `nim c -d:release app.nim` | run, screenshots, every test; GitHub: the live check under Xvfb with WebKitGTK, on the CPU and the GPU renderer (Mesa) |
| Linux / BSD, Wayland | Wayland, the protocol spoken by the kit (no libwayland) | the same build (`RETRO_DRIVER=wayland`, or by itself with no X11) or `-d:wayland` | sway with no screen, 100 % and 150 %, the CPU's frames and the GPU's (here and on GitHub); weston by hand |
| Linux, no desktop | the screen driver: DRM/KMS, else the framebuffer; evdev input | the same build (on a console, or `RETRO_DRIVER=kms`), or `-d:kiosk` | a file as the screen and pipes as the devices, three sizes and depths, the CPU's frames and the GPU's (here and on GitHub); not yet on a real DRM screen |
| Linux / BSD / Termux, a terminal | the terminal driver: kitty's pictures, else half-block cells; xterm's keys and mouse | the same build, `RETRO_DRIVER=term` | its keys, mouse and cells from bytes given by hand (`test_termdriver`); an app in a pseudo terminal (drawn, clicked, resized, put back); not in kitty itself |
| Windows | WinAPI (GDI) | `nim c -d:release --app:gui app.nim` | Wine; GitHub: the portable tests, the live check (WebView2), a program signed and an MSIX installed by Windows |
| Windows from Linux | WinAPI | `nim c -d:release -d:mingw --cpu:amd64 --app:gui --passL:-static app.nim` | built |
| macOS | Cocoa | `nim c -d:release app.nim` (`retrokit mac` for the `.app`) | GitHub: the portable tests, the live check (WKWebView) drawn by the GPU, an `.app` signed in Nim checked by `codesign` and run |
| Android 7+ | NativeActivity | `retroapk app.nim` (`--aab` for Google Play) | built, signed, verified with `apksigner`, `aapt`, `jarsigner` and `bundletool`; built without the NDK (clang + lld, zig); run on a tablet; the driver against a simulated Android; GitHub: the live check and the device check in the emulator (OpenGL ES and Vulkan), and on real phones, tablets and TV boxes in Firebase Test Lab once its key is set (a Game Loop test) |
| iOS 14+ | UIKit | `retroios app.nim` (`--ipa` for the App Store) | linked against the iOS SDK; GitHub: the live check in the Simulator, drawn by the GPU |
| The web | WebAssembly (clang and wasm-ld, the kit's own C library) | `retrokit web app.nim` | Chromium (Playwright), 100 % and 200 %, here and on GitHub |
| WASI (Wasmtime, Wasmer, WAMR, Node) | none: a program without a window, its files through WASI | `retrokit web tool.nim --wasi` | Node's `node:wasi`, here and on GitHub; Wasmtime and WAMR's iwasm here |
| the Retro Player | the Player's window (wasm3 inside it) | `retrokit web app.nim --player`, `retrokit play app.wasm` | drawn, clicked and typed into under the tests' driver (`test_player`); the Player built for Android |
| anywhere | SDL3 | `nim c -d:release -d:sdl3 app.nim` (needs the `sdl3` wrapper package; SDL 2 the same with `-d:sdl2`) | read by the compiler (the GPU renderer on SDL's OpenGL) |
| Linux / BSD, GTK 4 | GTK 4 (its window, cairo, Pango) | `nim c -d:release -d:gtk4 app.nim` (GTK 4's development files) | Xvfb, the CPU's frames and the GPU's shown the same (0.99.3; here and on GitHub) |
| anywhere | Siwin's windows, the system's drawing | `nim c -d:release -d:features.uirelays.siwin app.nim` (Siwin's packages) | X11 under Xvfb, the CPU's frames and the GPU's (here) |

"GitHub" is the *Every system* workflow (`.github/workflows/systems.yml`),
run on a push to `main`; the README says what it runs, its
results are in each run's log and pictures.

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

**Guards in the native code** (0.99.61): a release APK is built with the stack protector, on arm64 with signed return
addresses and marked landing places too: an overflow that rewrites where a proc returns to, or a jump into the
middle of one, ends the app there. About 30 KB; phones too old for it pass over the marks. `--no-harden` leaves
them out, `--tiny --harden` puts them in the smallest one.

**The smallest APK:** `retroapk app.nim --tiny`: Hello in 0.7 MB (3 MB with `--small`), drawn by
the processor, in the system's font; `--gpu`: by Vulkan too, 0.9 MB; `--looks:harmony`: only that look
([Sizes](speed-and-size.md)).

**On the phone or tablet, in Termux:**

```sh
pkg install nim clang ndk-sysroot openssl-tool git
nimble install retroui
retroapk ledger.nim --name:Ledger --install    # the installer asks to confirm
```

**On a desktop** -- Windows, macOS, Linux or a BSD -- with a clang that has
lld, or zig: no NDK (`retroapk` carries Android's headers and libraries;
an NDK in `ANDROID_NDK_HOME` is used for what they lack, and fetched once when
there is no compiler at all). `adb` installs and starts the app:

```sh
retroapk app.nim --name:"My App" --id:com.me.myapp --run
retroapk app.nim --abi:arm64-v8a,x86_64     # also the emulator (32-bit ABIs: with the NDK)
```

**Its name in the user's language:** `--name:"Naqra" --name:ar:"نقرة"`: one more `--name:LANGUAGE:TEXT` for each
language, the plain one for all the others.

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
tile to the quick settings with Java of its own (`--java`). `--notify-icon` is the small icon of its notifications, a
shape on nothing (without it `--icon-fg`'s own shape). `--icon-fg` and `--icon-bg` make
the icon Android 8's adaptive one, `--shortcut:"New list=new"` a shortcut on the icon (its
press: the tag "shortcut"), and `--tv` puts the app on a TV box's home row (`--banner`).

**A keyboard.** `retroapk app.nim --ime:en_US,ar` makes the app a keyboard
(`retroui/ime`): the same program draws in the keyboard's window (`isIme()`), over
whatever app the user writes in, and opens from its icon as its settings page. A
page of ordinary buttons is a keyboard already; `imeCommit`, `imeBackspace`,
`imeEnter` write, `imeField()` says what is written in, `imeFingers` gives each
finger to keys of your own. It is there before the phone's first unlock after a restart, for the
password: settings both runs need are kept in `imeFilesDir()`, and `imeUnlocked()` says when the rest can be
read ([the details](../system.md#an-app-that-is-a-keyboard)). It is tried in a window on a computer first
(`RETRO_IME=1`). [Keys](../../examples/README.md#keys) is one, in English and Arabic.

**Work with no window**: `onBoot` runs after the phone starts (`retroapk --boot`;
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
.../libmain.so`) -- and `retroui/symbolize` does it from Nim. A `--debuggable` APK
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

**The system's views**: a video, a web page or a package's view
lies in the window's views under the app's picture for its whole life,
whether it is shown over the app's drawing or under it. Under it, what the
app draws after it is drawn on it (subtitles, a play button, a fade); over
it, the app leaves its place clear at the end of the layer it is drawn in
(`overView`), so the app's menus and dialogs are drawn over it and it stays
shown. Going from one to the other moves nothing -- the same view, its
player playing on. The app's picture is on top of the window (with alpha
once a view is under it), so whatever the window's views draw under it
shows: a view's own subtitles, a page, the window's ground in a freeform
window. TalkBack finds what is in such a view -- a page's links, a player's
buttons -- as it finds the app's own controls, and a finger that explores
the screen hears it.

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

What Android has words for is written in them, several joined by a bar
(`android:foregroundServiceType=mediaPlayback|microphone`,
`android:launchMode=singleTop`); a line `application
android:allowBackup=false` sets the app's own attributes, over those
`retroapk` gives. Permissions are asked for by the modules that are in
the program, whatever was built in the same folder before.

For Google Play, `--aab` (or `retrokit aab`) writes an Android App Bundle
instead: the manifest and resources in aapt2's proto formats, the
libraries of each ABI, signed with your upload key (`--key`, `--cert`);
Play makes the APKs for each phone from it, with the libraries
uncompressed on 16 KB pages.

On Android the app gets the touch metrics, the window's real density,
its own navy title bar under a matching status bar, safe margins, the
soft keyboard while a text field has the focus, Back as Esc, pause and
resume. A folding phone's other screen, or "Display size" changed in the settings, changes
the app's sizes while it runs. `fullScreenWindow(true)`, for a film or a game, takes the
system's bars away (a swipe from their edge shows them for a moment); on iOS the status bar.

A dialog is a page of the app on a phone and a box over it on a tablet: `dialogPages` (`dpAuto`)
goes by the window, under 600 across or under 480 down. Menus, drop-down lists, calendars
and dialogs stay above the on-screen keyboard, a web page's too; for a card of your own,
`popupFoot()` is how far down there is room.

## Phones that fold

A Galaxy Z Fold, a Pixel Fold, an iPhone Duo: the window changes its size as the phone opens and shuts, and the app goes on
where it was. Half open, the fold parts the window in two, and what the kit draws goes by it:

- held as a book, a split view's bar lies on the fold, `listDetail` has the list on one page and the details on the other;
- held as a laptop, a video's picture is above the fold and its controls under it;
- a dialog, a sheet, a menu, a drop-down list opens in the half that asked for it, never across the fold.

Your own layout asks `foldState()`: how the phone is held (`fpBook`, `fpTabletop`, `fpFlat`) and where the fold is.
`foldHalves()` are the two halves, `aboveFold(r)` and `belowFold(r)` a player's two parts, `popupRoom(r)` the place for a card. How far it is
open is `hingeAngle()`, for a light or a page that follows the hand.

No foldable is needed to see it: `RETRO_FOLD=book:600 ./app` folds a window on any computer 600 pixels in
(`tabletop:400` across; `:20` more, a hinge 20 wide).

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
the App Store, sign with your distribution certificate and profile. What the
app asks the user for (the camera, the place, the contacts...) is given a reason
in the kit's words; the store's reviewers want yours:
`--usage:"camera=Reads the code on your ticket; place=Shows the gate nearest you"`
(`retrokit mac` takes it too).

The window is a scene's, as iOS 27's SDK asks of every app: `retroios` writes it into the Info.plist. With an Info.plist
of your own, copy `UIApplicationSceneManifest` from the one it writes.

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

**It acts as a page.** The words are the page's: chosen with the mouse
and copied, found with Ctrl+F, read by the browser's translator. A right click
opens your app's menu where it has one (`contextMenu`), the browser's elsewhere --
a link's menu on a link, a text box's in a text box, its Paste too. `link("Our
site", url = "https://...")` and Markdown's links are real links: a new tab, the
address in the corner. The browser keeps its keys -- F5, F11, F12, Ctrl+P -- unless your app
takes one (`ui.keyUsed = true`). Two fingers on a pad scroll pixel by pixel.
A program that wants its canvas alone: `page: false` in `Retro.boot`'s options.

**It starts at once.** The program, the files of `--files` (up to 1 MB each) and what the
app saved are asked for side by side. The program comes packed, a third of its size, on any
server: the page unpacks it, and starts it once its hash is the build's. Of the kit's fonts only
FreeSans is asked for, and only by an app that draws in it; another comes when a letter wants it, that
letter in a font that is there until then. An app with a font of its own (`-d:retroAppFont=...`,
`setUiFontFile`, `setUiFontVariable`, or a `.ttf` among its files) waits for none. Text drawn once into a picture
you keep: `pageFontsNow()` (`retroui/typeset`) first, and a font is waited for as it is read; a PDF does so itself.

**Something to read before the program.** On a slow line the page is seen before the app is.
`--html:FILE` puts your own HTML there -- a headline, a picture, a few words --, and the app takes its
place with its first frame that stands: draw the headline at the same place and it does not move.
For your page's own style sheet and scripts:

```html
<!-- intro.html: retrokit web app.nim --html:intro.html -->
<h1 style="font: 700 34px Georgia, serif; margin: 48px 24px">Rooms by the sea</h1>
```

```css
html[data-retro="ready"] .waiting { display: none }     /* `data-retro`: ready, or failed */
```

```js
document.addEventListener("retroready", () => performance.mark("app"));   // that frame is on the screen
```

`retroready` comes with the first frame at the size the page stays at, a few hundredths of a second after it was
drawn: take your headline away there.

The page installs (a manifest, icons) and works offline (a service worker
keeps it); the app's files are at `/app`, and what it writes in its home
folder stays in the browser (IndexedDB) for the next visit; a big file (a
PSD of hundreds of megabytes) stays in the browser's own storage and is
read a piece at a time. With threads, WebGPU works out the image models'
products beside WebGL 2. Retro Atelier runs as a page (`retrokit web
examples/photo.nim --memory:2048`): a 132 MB PSD dropped on it opens in
seconds. Input is the
browser's: input methods, dead keys, paste, the pen, touch, the wheel;
`fullScreenWindow(true)` in answer to a press fills the screen with the
app's part of the page (asked for at another time, with the next press;
the user leaves with Esc: `windowFullScreen()`);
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
link-time optimization, the fonts beside the page, the program
packed; `--small` for the least. What a page cannot do: other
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

**In a terminal**: `RETRO_DRIVER=term ./app` runs it in the terminal it was started
from -- over SSH, in a tmux pane, on a server with no display (Linux, the BSDs, Termux). Where
the terminal draws pictures (kitty's protocol: kitty, WezTerm, Ghostty, Konsole) the window is
the terminal's own pixels; elsewhere two pixels a cell in 24-bit colour, the app drawn at
`RETRO_TERM_SCALE` pixels a cell (4) -- its layout and colours, its text too small to read --,
only the cells that changed written. `RETRO_TERM=kitty` or `cells` chooses. The keys, the text,
the mouse (presses, drags, the wheel), focus and the terminal's size are followed; the terminal
is put back as it was when the app ends. To kitty only the part of a frame that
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
