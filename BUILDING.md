# Building Retro apps: desktop, Android, iOS and the web, step by step

Retro builds its own Android packages: `retroapk` compiles the app and
writes and signs the APK itself. You do **not** need the Android SDK,
Android Studio, Java, Gradle, OpenSSL or apksigner -- and not the Android
NDK either: `retroapk` carries Android's headers and libraries inside
itself (a 1.6 MB sysroot) and builds with any **clang that has lld**, or
with **zig**. Only when neither is there does it fetch the NDK (about
700 MB) once, as a fallback.

iOS apps are built on a Mac with Xcode by `retroios`: no Xcode project.

A web page is built by `retrokit web` with clang and wasm-ld alone: no
Emscripten. The packages the stores take -- an App Bundle, an MSIX, a
signed Windows program, a signed macOS app, an .ipa -- are made and
signed in Nim by `retrokit` ("Shipping to the stores", at the end).

`retroapk`, `retroios` and `retrokit` come with the package: after
`nimble install retroui` they are on your PATH (in `~/.nimble/bin`).
`retrokit doctor` checks what a machine has and says what is missing.

---

## Desktop: Windows, macOS, Linux and BSD

A desktop app needs Nim and a C compiler, nothing more: the kit links only
what every system has (Windows' own DLLs, Cocoa, libc; X11 is loaded when
the app starts).

```sh
nim c -r -d:release -d:useMalloc app.nim     # build and run on this computer (or: retrokit run app.nim)
retrokit small app.nim                       # the smallest: --opt:size, LTO, stripped
retrokit small app.nim --lean                # ... and no Vulkan, no fonts carried, X11 alone (0.99.44),
                                             # no inspector or script driver (0.99.45)
retrokit tiny app.nim --looks:classic        # the smallest there is (0.99.47): one look, the processor draws
retrokit tiny app.nim --looks:classic --gpu  # ... and the graphics card, 0.4 MB more (0.99.48)
retroapk app.nim --tiny                      # ... as an APK
retroapk app.nim --pgo                       # an APK made fast from how the app runs (0.99.49)
```

**Taught by how it runs** (0.99.49, `retroui/pgolearn`): a release APK is built with the kit's own
profile, `src/retroui/kit.profile.z` (`--no-profile`: without), where the compiler has its llvm-profdata
beside it -- the NDK's, Termux's, Debian's; zig's has none, and the build says so and goes on.
`--pgo` builds the app here with Clang's counters, runs it 12 seconds (`--pgo:N`) in a phone's window --
a screen, or `xvfb-run`; Clang and llvm-profdata no newer than the NDK's --, and builds the APK from
what that said; `--pgo:FILE.profdata`: from one made before. Not with `--tiny` or `--debuggable`.

**The least program**: `retrokit tiny app.nim --looks:classic` (0.99.47): under a megabyte for a first
app (0.99.48; 1.25 before), 0.43 MB compressed, on Linux and Windows. `-d:retroTiny` -- the processor
draws, no GPU renderer in it; no crash
screen, old font kinds, or icons the app names none of (`-d:retroIcons`, `-d:retroPixelIcons`,
`-d:retroIndic`: India's scripts, seen in the app's text) --,
`-d:retroLooks=classic,web` (the looks in it), what `--lean` leaves out, and on Linux Clang and LLD
(`-Oz`, one program, equal code once) where they are there. A Defect ends the program
(`--panics:on`). `--gpu` (0.99.48) is `-d:retroTinyGpu`: Vulkan on Linux and Android, Direct3D 12 and
11 on Windows, Metal on a Mac, with the processor behind; `--gpu:all` adds OpenGL (`-d:retroTinyGl`).
It has no script driver (`RETRO_SCRIPT`), inspector or `RETRO_SNAPSHOT`: try things in a full build.
What it is made of: `retroui/tinybuild`; its size held in CI: `sh tools/sizecheck.sh`.

**An app looked over** (0.99.48): `retrokit check app.nim` -- its source (`retroui/appcheck`), then a
build with `-d:retroCheck -d:retroInkCheck` run three times off the screen, `RETRO_CHECK=FILE` naming
where `retroui/checkrun` writes what it found. Ends with 1 when there is something to look at: a step
for your own CI.

**A lean one** (0.99.44): `retrokit small app.nim --lean` adds `-d:useOpenGl` (no
Vulkan: OpenGL's frames, or the CPU's), `-d:retroFonts=none` (the system's fonts, none carried)
and, on Linux, `-d:x11` (uirelays: the X11 driver alone -- no Wayland, terminal or screen driver)
and `--gc-sections` (what is never called left out). A first app is 2.3 MB so (4.4 MB
`small`). What it does not leave out: the screen readers' AT-SPI and the
drawing core. (0.99.45) Nor the inspector and the script driver: `-d:retroLean` keeps them out
of `import retroui` (they hook into every frame as they load) -- 177 KB less; an app that drives
itself imports `retroui/drive`. Measured on a two-core VM (Xvfb, the CPU drawing): a frame of a page that changes
takes 0.6 ms of the processor at 720p and at 1080p; the first frame is on the screen 17 to 23 ms
after the start (the desktop's font and settings kept from the start before, 0.99.44), its own
drawing 7 ms at 1080p; the program's own memory 6.5 MB, 17 MB with the system's libraries and the
frame in shared memory (a 1080p frame alone is 8 MB).

**What an app's size is made of** (0.99.46): `retrokit small app.nim --why` builds it once more with
each proc apart (in `build/why`, a few minutes), reads the linker's map and lists each module with
the code and the tables it puts in the program, the module that brought it in, and how to leave it
out where it can go (GNU ld's and lld's maps: Linux, Termux, MinGW):

```
    KB   code  carried  module                      brought in by
   742    614     129  C: sqlite3
   521    510      11  retroui/gfx                 feed
   147    130      17  retroui/htmlview            jamra
   110    102       8  retroui/mermaid             markdown       leave out: -d:retroWithout=mermaid
```

What an app never calls the linker leaves out by itself. `-d:retroWithout=markdown,mermaid` is for
what one part of the kit calls from another -- a web view shows a `.md` page with the Markdown view,
the Markdown view draws Mermaid's diagrams: without them the page is its text, the diagram its
code -- and it takes those modules' names out of `import retroui` (`UmbrellaParts` in
`src/retrokit.nim` lists what can go; `leftOut("mermaid")` asks in code). A Hacker News reader
(5.9 MB with `--lean`): 189 KB less without the two, and 354 KB less by SQLite
compiled for size in a `small` build. That SQLite reads a table 11 % slower, finds a row by its key
28 % slower (1.7 microseconds each) and writes 200,000 rows in 156 ms, not 110; a release build
keeps `-O2`.

The photo engine's hottest loops (`retroui/simd`: the layers mixed,
the tables looked up, blurs, resampling) and the kit's own
(`retroui/simdkit`: the UI renderer's fills and blends, JPEG's inverse
DCT, colors and upsampling, PNG's filters, Adler-32, the camera's and
video's rows; `simdtext.h`: mail's base64, quoted-printable and charsets)
are C written with GCC's and Clang's own vectors -- SSE2 on
any x86-64, and AVX2 besides, eight lanes, picked as the program starts
where the processor has it (the same program runs on every x86-64, the
same pixels and bytes either way); NEON on ARM; nothing to add.
`-d:retroNoSimd` keeps the plain Nim loops, to compare. A web page is
built with SIMD128 (`retrokit web` passes `-msimd128` itself; every
browser of the last years runs it).

**The build to ship on a computer, the fastest** (0.97; `nimble fast` in an app made by `retrokit new`, 0.99.57): `retrokit fast app.nim` -- for speed (`-O3`), link-time
optimization (thin in Termux and where memory is short), stripped; `--pgo` builds it twice, the
first one run for `--seconds:N` (12) with `RETRO_SMOKE` clicking through it, and the compiler
uses what that run taught it of which way the branches go (GCC's `-fprofile-use`, clang's
llvm-profdata). Measured on tools/bench.nim's scenes (0.99.2), it takes 2 to 7 % off a frame
drawn on the CPU -- the 3D view and the document most, the list nothing to speak of. The kit's
own release builds stay without it: they are made for other systems (zig, MinGW, the NDK),
where the first build cannot be run to teach the second. `--native` for this processor alone
(not a program to give others). The kit
stays built for any x86-64 and any ARMv8 processor -- AVX2 is picked as the program runs.
`RETRO_STRICT=1 ./app` says each frame over 8 ms, and each file read or download started inside
a frame, with where it was.

**Windows, on Windows:** the Nim zip for Windows comes with MinGW;
`nim c -d:release -d:useMalloc --app:gui app.nim` makes `app.exe`
(`--app:gui`: no console window).

**Windows, from Linux or macOS:** install MinGW-w64 (`apt install
mingw-w64`, `dnf install mingw64-gcc`, `brew install mingw-w64`), then

```sh
nim c -d:release -d:useMalloc -d:mingw --cpu:amd64 --app:gui app.nim
```

One `.exe`, no DLLs beside it. Wine runs it for a first look
(`wine app.exe`). To give it an icon, a version and (0.99.20) a manifest -- run
as the user, Windows 7 to 11, per-monitor DPI; a program with none of these is
one virus scanners' guesses count against (issue #11) --, in a clone of the
repository:

```sh
nim c -r tools/winicon.nim icon.png "My App" 1.0 build/myapp-res.o
nim c -d:release -d:useMalloc -d:mingw --cpu:amd64 --app:gui --passL:build/myapp-res.o app.nim
```

**macOS:** `xcode-select --install` gives the compiler. `sh
tools/macapp.sh program "My App" 1.0 icon.png com.me.myapp out.zip` (in a
clone) makes the `.app` with its icon and zips it; `RETRO_LINKS=myapp` before
it makes links of that scheme open the app (`takeLink` in `retroui/device`).
On Linux and Windows the app says so itself, once: `registerLinks(["myapp"])`.

**Linux:** gcc or clang; no `-dev` packages (libX11 is loaded when the
app starts; Wayland is spoken by the kit itself). `nim c -r tools/appimage.nim program "My App" 1.0
icon.png MyApp-x86_64.AppImage` (in a clone) packs it as an AppImage, one
file with its icon and menu entry.

The same build runs on X11, on Wayland and on a screen with no desktop;
it takes what it finds, and the environment chooses:

| | |
|---|---|
| `RETRO_DRIVER=x11` / `wayland` | X11 (or XWayland) / the Wayland driver (taken by itself when there is no X11; fontconfig and FreeType, loaded when it starts, find its fonts) |
| `RETRO_DRIVER=kms` / `fb` | the screen driver: DRM/KMS, or the framebuffer (taken by itself on a text console with no X11 or Wayland) |
| `RETRO_DRIVER=term` | (0.99.34) the terminal driver: the app in the terminal it was started from, over SSH too -- kitty's pictures (kitty, WezTerm, Ghostty, Konsole), else half-block cells in 24-bit colour; nothing else needed |
| `-d:wayland`, `-d:kiosk` | a build with only that driver (smaller; a kiosk image needs nothing else) |
| `RETRO_KMS_CARD=/dev/dri/card1`, `RETRO_KMS_MODE=1280x800`, `RETRO_FBDEV=/dev/fb1` | the screen driver's screen and mode |
| `RETRO_FB_GRAB=0` | the screen driver leaves the input devices to others too |
| `RETRO_WAYLAND_DEBUG=1` (or `2`) | what the Wayland driver finds (and every event) |

The screen driver needs the user in the `video` and `input` groups (or
root), and a console of its own: on a kiosk, start the app from a systemd
service on `tty1` (`TTYPath=/dev/tty1`, `StandardInput=tty`).

**BSD:** as on Linux, with the system's clang and X11 (or Wayland) from
packages.

**The examples** are built only when you ask, one at a time:
`RETRO_APP=photo nimble exe` (Windows, from Linux or macOS: with zig
0.15's clang when there is one -- `pip install ziglang==0.15.2`, or
`RETRO_ZIG` the path of one -- every module optimized with the others,
ThinLTO, for Windows 10 and 11; else with MinGW, or `RETRO_WINCC=gcc`
whatever there is: every Windows; `RETRO_HANG_STACKS=1`: a window that
stops answering tells what it was doing, below),
`RETRO_APP=photo nimble appimage`, `RETRO_APP=photo nimble macapp` (on a
Mac), `RETRO_APP=photo nimble appapk`; the apps are listed in
`retroui.nimble` (`RetroApps`). `nimble apps` builds every one of them
for this computer.

**An app with Java of its own** (Retro DNS's VPN): the repository has its
compiled `classes.dex`, so `retroapk --java:DIR` needs no Java on the
computer. To change the Java, compile it again with a JDK and d8 or dx
(Termux: `pkg install openjdk-21`, then d8 or dx; Debian: a JDK and
`dalvik-exchange`): `sh examples/retrodns/build.sh dex`. Its tests run on
the computer with the same JDK, openssl and python3, no phone:
`sh examples/retrodns/glue/tests/check.sh` (the block list, switching
servers, the reasons a lookup failed, and the TLS hello sent in pieces or
with no name, against a TLS server of its own on 127.0.0.1).

**Two builds of one app** (0.99.7): `retroapk app.nim --variant:kitplayer` keeps its compiled
pieces apart from the other build's, takes each `--java:DIR` from `DIR/kitplayer` or
`DIR-kitplayer` where there is one, puts "-kitplayer" after the version name, writes
`app-kitplayer.apk` and gives the code `-d:variant_kitplayer` (`when defined(variant_kitplayer)`).
retroapk stops when two dex files in the APK hold the same class -- two copies of one library --
and names both.

**Apps that use `retroui/xmpp`** (Retro Communicator: `nimble
communicator`) build with `-d:ssl`: Nim's TLS through OpenSSL, loaded when
the app starts (libssl 3 or 1.1, which Linux, the BSDs and Termux have; on
Windows the OpenSSL DLLs beside the .exe). `examples/communicator.nims`
turns it on for the example. Its voice messages record with Termux:API's
`termux-microphone-record` (a phone, in Termux) or PulseAudio's `parecord`
or ALSA's `arecord` (Linux), and ffmpeg, where it is, makes them AAC; they
play with the system's sound, or mpv or ffplay. Its encryption
(`retroui/omemo`) uses libcrypto 1.1.1 or later, the same OpenSSL; where
it is missing, talks go unencrypted and the lock button is grayed.

**Connections (`retroui/netconn`: Retro Mail's IMAP and SMTP) need
nothing at build time:** each system's own TLS -- SChannel on Windows,
Secure Transport on macOS and iOS, Java in an Android app -- and on Linux,
the BSDs and Termux OpenSSL's libssl (3 or 1.1), loaded the first time a
connection is encrypted (a program without it still starts; Termux: `pkg
install openssl`).

**Screen readers and input methods need nothing at build time**: the
app speaks AT-SPI over D-Bus itself on Linux and BSD (Orca reads it when
the desktop runs the accessibility bus, as GNOME, KDE and Retro Desktop
do), UI Automation on Windows, the system's own API on macOS, iOS and
Android. To try them without a screen reader, in a clone:

- `RETRO_ACCESS=1 retrokit run app.nim` makes the tree even when no screen
  reader listens; `accerciser` (Linux) or Windows' Inspect show it.
- `nimble test` runs `test_access` headless and `test_atspi` on an X
  server with AT-SPI's bus (`apt install at-spi2-core dbus-x11`; skipped
  without them); `test_uia` runs under Wine
  (`nim c -d:mingw --cpu:amd64 -o:t.exe tests/test_uia.nim && RETRO_ACCESS=1 wine t.exe`).
- An input method on X11: `apt install uim-xim uim-anthy` (Japanese), then
  `LANG=ja_JP.UTF-8 XMODIFIERS=@im=uim uim-xim &` before the app.
- `RETRO_SURFACE=0` draws without shared memory (MIT-SHM on X11, the DIB
  section on Windows), to compare.
- (0.99.37) A window hidden a second gives back its frame and its shared
  memory (`dropFrame`); shown, it is drawn whole -- minimize it and `ipcs -m`
  lists one segment fewer.

**The inspector and the driver need nothing at build time either.** F12
over an app built without `-d:release` (or any build started with
`RETRO_INSPECT=1`) shows why each frame ran, the control under the mouse
and the frame's controls. An app started with `RETRO_DRIVE=7000` is used
from outside by its controls' names: `retrokit drive 7000 click OK`,
`retrokit drive 7000 type "Ada"`, `retrokit drive 7000 tree` ([the manual](docs/manual/inspector-and-driver.md)). Only 127.0.0.1 can connect. (0.99.45) Not in a
`retrokit small --lean` build (`-d:retroLean`), unless the app imports `retroui/drive` and
`retroui/inspect` itself. On Android:

```sh
retroapk app.nim --permission:INTERNET --debuggable --install   # (sockets, even to the phone itself)
adb shell am start -n org.example.app/org.retro.RetroActivity --es RETRO_DRIVE 7000
adb forward tcp:7000 tcp:7000
retrokit drive 7000 tree
```

**An AI agent works any app the same way**: `retrokit mcp 7000` speaks
the Model Context Protocol on its standard input and output for the app
driven on port 7000 -- an agent's settings name it as the command to start
(`{"command": "retrokit", "args": ["mcp", "7000"]}`) -- with the window's
controls listed, clicked and typed into, a picture of the window, and the
app's own tools where it publishes them (`publishTools`). The driver's
`shot` command is that picture (`retrokit drive 7000 shot window.png`).
What the agent must not do alone is the app's to mark (0.93): a control
after `agentConfirm("Deletes the message")` -- its click, a key on it, a
value set -- waits for the person when the app sets `agentAllow` (its own
question) and is refused when it does not; a value after `agentSecret()`
is filled and never given back; what `agentHidden:` draws is not in the
agent's list at all.

The kit's own tour of its apps (`sh tests/drive/run.sh`; `TOUR_STRICT=1`:
a finding fails it, as on the CI's Linux job) builds them and drives each
with the keyboard alone -- a control a screen reader can't name is a
finding too (0.94); `build/drive/tour --touch` as on a touch screen
(`RETRO_TOUCH=1`), and on a phone `build/drive/tour --port 7000 --touch
--keyboard` checks the on-screen keyboard too. Retro Designer's File >
Export Driver Test writes a window's test: `retrokit drive 7000 - <
app.drive`. `sh tests/drive/tasks.sh [APP...]` does what a person comes to
Retro Files, Retro DNS, Retro Music, Retro Mail and Retro Atelier to do,
through their windows (`tests/drive/tasks/APP.txt`; `creative` is Retro
Atelier's looks, masks, smart paths, citations, plug-ins, calendar and
flipbook; Retro Mail against
`tests/imapmock.py`, which needs Python 3), the pictures of what failed in
`build/tasks`. An AI agent drags too (`ui_drag`).

**The system's web view needs nothing at build time either**
(`webView(url, engine = weSystem)`, [the manual](docs/manual/web-and-html.md)): the engine is
loaded when the first page is shown, and without it the kit's own engine
shows the page.

- Linux and BSD (the X11 driver): WebKitGTK for GTK 3 -- `apt install
  libwebkit2gtk-4.1-0` (Debian, Ubuntu), `dnf install webkit2gtk4.1`
  (Fedora), `pacman -S webkit2gtk-4.1` (Arch), the BSDs' `webkit2-gtk`
  package; 4.0 does too. GTK runs in a thread of its own, its window put
  inside the app's. (0.99.44) `webRead` -- a page read with no window -- uses it too, in an
  off-screen window: a run with no X server (a timer's, a script's, CI's) starts an Xvfb of its
  own where `Xvfb` is installed (`apt install xvfb`).
- Termux, on Termux:X11: `pkg install x11-repo && pkg install
  webkit2gtk-4.1`.
- Windows 10 and 11: WebView2, the Edge engine Windows keeps up to date.
  `WebView2Loader.dll` beside the `.exe` (from Microsoft's
  `Microsoft.Web.WebView2` package, `build/native/x64`) is the surest
  start; without it the kit finds the engine where Windows keeps it. A
  page's data (cookies, storage) is kept in
  `%LOCALAPPDATA%\<program>\WebView2`.
- macOS and iOS: WKWebView, part of the system.
- Android: the APK's own (`tools/android/RetroWeb.java`, in every APK);
  pages on the web need `retroapk --permission:INTERNET`.

`RETRO_WEB=system` makes every `webView` that does not name its engine use
the system's (`kit` the kit's), to try an app both ways; `RETRO_WEB_TOOLS=1`
turns on the engine's developer tools.

**Retro Designer** (`retrokit designer app.nim`, [docs/designer.md](docs/designer.md))
builds itself the first time it runs, with the Nim and the C compiler you
build your apps with, into the toolkit's cache folder
(`retrodesigner` there; `--rebuild` builds it again). It reads files with
Nim's own parser, so it is compiled against the compiler's sources: those
beside the Nim that builds it (a Nim from nim-lang.org, choosenim, Homebrew
or a Linux package has them), else nimble's `compiler` package, which
`retrokit` installs when it has to. `retrokit` first checks that the parser
builds from them. Nim 2.4's compiler sources import `dist/nimony` and
`dist/checksums`, which Termux's package (and nimble's `compiler` package)
leave out: `retrokit` copies the sources into its cache (`nim-VERSION`) with
what the system has of `dist`, and fetches the rest with git, at the commits
that Nim version's `koch.nim` pins.
By hand, in a clone:

```sh
nim c -d:release -d:useMalloc --path:<nim>/ src/retrodesigner/retrodesigner.nim   # <nim>: the folder with compiler/ and lib/
```

On Windows it is built `--app:gui`; in Termux with Termux's clang (Android
before 9 has no `glob()`, which the compiler's sources name: a stand-in in
`src/retrodesigner/androidglob.c` is linked). Its tests:
`nim c -r tests/test_designer.nim` (it finds the compiler's sources the same
way, `tests/test_designer.nims`).

**The web:** clang with the WebAssembly target and wasm-ld (LLVM's lld):
`apt install clang lld`, `dnf install clang lld`, `brew install llvm
lld`, LLVM's installer on Windows. Then

```sh
retrokit web app.nim --files:data --icon:icon.png --name:"My App"   # build/web
retrokit run --web --watch app.nim      # served on http://localhost:8765, rebuilt on every save
```

`--out:DIR` puts the page elsewhere, `--small` optimizes for size (`-Oz`),
`--memory:MB` gives the build with threads more memory (1024 else, up to
4096: a big app's, Retro Atelier's 2048),
`--gpu` (0.99.3: the default) draws the frames with the GPU renderer where
the browser has a real GPU (the canvas's WebGL 2 as OpenGL ES 2; a software
one -- SwiftShader, llvmpipe -- keeps the CPU's frames, and `?gpu=1` in the
page's address tries it anyway; `?gpu=0` or `Retro.boot({ gpu: false })`
keeps the CPU's everywhere),
`--debug` keeps Nim's checks and stack traces, `--jobs:N` runs N C
compilers at once (else one a core while the memory lasts; at most 4 in
Termux), `--lto:full|thin|none` chooses how the program is optimized as a
whole (below); anything else goes to the compiler. For a site -- many
pages, pictures --: `--lazy-files` keeps the app's files for offline use only
once they are read (else those under 1 MB at once), `--html:FILE` puts your
own HTML under the app (what the page shows until the app's first frame that stands, 0.99.49, and what
search engines and browsers without JavaScript read), `--head:FILE` HTML in its head
(a description, a card for links shared). `--opens:application/pdf,.rnote` and `--share-target:text/plain,image/*` (0.99.59) put the
installed app in "Open with" (Chrome, Edge) and in the phone's share sheet (Chrome on Android): `sharedIn()`. The app reads and sets the place
after the address's "#" (`pageLink`, `setPageLink`): a link to a page of it can
be shared, and the browser's Back and Forward go through its pages
(`examples/site.nim`, the kit's own site).

**How the program is linked:** `full` (the default) optimizes the whole
program at once -- the Gallery's link takes 1.5 GB; `thin` does it in
pieces on threads of one process -- 0.9 GB, the page 6 % bigger -- and is
the default in Termux and where less than 3 GB is free; `none` skips it:
the quickest build, the default of `retrokit run --web` (to try it, on
your own computer). Put `build/web` on any web server (HTTPS, for the service
worker); the page is `index.html`. The C library is compiled once into
the cache (`RETROWEB_CACHE` another folder), once with threads and once
without.

What is beside the page: `app.wasm` and its packed copy `app.wasm.gz` (0.99.49: the one the page asks
for and unpacks itself, on any server, started once the hash of what came out is the build's; a browser
that cannot, or a server without it, gets the plain one), `retro.js`, `kit/fonts/` (the
kit's fonts, each fetched when a letter is first drawn in it), `app/` (`--files`),
`oauth.html` (where a sign-in comes back to, `retroui/oauth`), the
manifest, the icons and `sw.js` (the service worker: the page's own files
alone -- another app's page in a folder below it has its own).

**Threads:** a page is one build, `app.wasm`, without threads, and runs in
every browser (0.99.46; until then `retrokit web` linked the app twice
unless told `--no-threads`: twice the time and the room). `--threads` adds
the second, `app-threads.wasm` (`--threads:on`, WebAssembly's atomics, one shared
memory of up to 1 GB) -- `retrokit run --web --threads` once, with
threads only (its server lets the page use them); the page takes the second where the browser lets
it share memory with Web Workers (crossOriginIsolated: the server sends
`Cross-Origin-Opener-Policy: same-origin` and
`Cross-Origin-Embedder-Policy: require-corp` -- the page's service worker
adds them on any server, the page loading once more the first time;
`retrokit run --web` sends them itself). `--threads:N` starts N workers
with the page (the cores, at most 8, else); `--threads-only` builds only
with threads (an app that needs them; elsewhere the page says so). A
browser that will not give the shared memory up front (a phone short of
it, a browser on 32 bits) gets half as much, down to 256 MB -- threads with
less memory -- and only then the build without threads, whose jobs run on
the page's one thread and hold it until they end. Code
that starts threads itself compiles both ways: `when
compileOption("threads")`. With threads the page also makes a WebGPU
device (where the browser has one) for numbers its threads ask for
(`retroui/gpucompute`: the image models' products). Other sites' pages in a frame need to allow
being embedded (`Cross-Origin-Resource-Policy`) in a page with threads.

**Fonts in programs:** `-d:retroFonts=all` (the default: FreeFont's twelve
faces -- FreeSans's Arabic RetroSans's --, 1.4 MB, packed with LZMA by
`tools/packlzma.py`), `sans` (FreeSans's four, 0.72 MB), `ui` (FreeSans and
its bold, 0.42 MB) or `none`: the faces left out are read from
`fonts/` beside the program (the `.ttf.z` files of `src/retroui/fonts`) or
`$RETRO_FONTS`, else drawn with FreeSans in the same style. (0.99.40) With
`none` and no files beside it, the program starts on no face, draws in the
font the app gives (`setUiFontVariable`, `-d:retroAppFont`,
`-d:retroAppFontVariable=path` -- its weights 400 and 700, or `-d:retroAppFontWeight=380
-d:retroAppFontBoldWeight=640` (0.99.49) --, `-d:retroAppFontDastkhat`) or the system's,
and what that font has not from the system's fonts, found by the letter
(`setFontFallback([ffSystem])`; the default, `[ffBuiltin, ffSystem]`, draws
what FreeFont has not -- Chinese, Japanese, Korean, the scripts of India --
from them too). (0.99.42) The app's font is the UI's from the first frame, a
test's or a script's run too, its Arabic joined: tests/test_appfontonly.nim
and examples/appfont (its `config.nims`) build so. An app's text is in the system's font as it runs (0.92: read from
the system, nothing carried); `-d:retroNoSystemFont` keeps it in the built-in
ones -- the tests, the tools and the guide's pictures build so, to look the
same on every machine.

**What CI checks, here:** `sh tools/cicheck.sh` runs the steps GitHub's CI
runs -- the return check, the warnings on every system
(`sh tools/warncheck.sh`: the kit's own files have none, as Linux,
Termux, an Android app, Windows, macOS, iOS and the web build them, and
neither have the examples and the tests), the
tests, a short fuzz, the Android driver on a fake Android, the tests as
WebAssembly, the tools, Retro Atelier's Windows .exe (with zig 0.15, and
with MinGW when it is here: CI builds both on every push, the run's
Artifacts), Vulkan's checks under its validation layer (`sh tests/vulkan.sh`, 0.99.51: alone too;
`apt install mesa-vulkan-drivers vulkan-validationlayers xvfb`) -- and ends with the number
that failed (`quick`: the longer ones left out). GitHub's jobs take Nim from `.github/actions/nim`
(0.99.51): the repository's own cache, else nim-lang.org, asked three times, else its sources on
GitHub, built. A new version of Nim is one word there, `nim-version`.

**Testing it all**, in a clone: `nimble test` (headless, as many at once
as there are cores: `sh tests/runall.sh`), `nim c -r tests/audit_desktop.nim`
(the desktop audit's probes in each of the six looks, docs/desktop-audit.md:
PASS, or FINDING with the look and the steps to see it), `sh tools/soak.sh` (each app an
hour under random input, its memory watched; one that fails prints the
end of its own log; 0.99.39: what one holds, and where it was made -- `cc -O2 -shared -fPIC
-o build/heldblocks.so tools/heldblocks.c -ldl -lpthread`, the app built with `--debugger:native
--passL:-no-pie --passC:-fno-pie`, run with `BIG_DUMP=build/big LD_PRELOAD=build/heldblocks.so`
and the soak's own `RETRO_SMOKE_SEED`, then `python3 tools/heldblocks.py build/app build/big.*`:
the big blocks still held grouped by the app's and the kit's calls, the biggest first, and what
grew from the first minute's dump to the last), `python3 tools/scenesoak.py` (0.99.26: the bench's feed, messages and
Lottie three minutes each, drawn by the CPU and by Vulkan, failing when the memory's floor
rises more than 1 MB a minute -- its ceiling too since 0.99.31: memory that swings between levels
is no leak -- the Performance workflow runs it on each push; 0.99.27:
`--scenes video` plays a live HLS stream it makes with ffmpeg, issue 12's), `python3
tools/controlcost.py` (0.99.27: every example of the guide in its own window, its frame's time at
rest, drawn whole, and its allocations a frame at rest, the costliest first), `nimble fuzz`,
`sh tests/run32.sh` (0.99.18: each test with the flags `tests/runall.sh` gives it; as 32-bit programs: `apt install gcc-multilib` and
the i386 X11 libraries; 0.99.38: `RETRO_SHARD=2/3` a part of the tests, every third from the
second -- tests/runall.sh takes it too: the nightly's sanitizers in four parts, its 32-bit run in
three, its flaky rounds in two; 0.99.42: CI's tests in three at once, and the systems workflow's
32-bit run), `sh tests/pshost/run.sh` (the .8bf plug-in host:
a plug-in of the kit's own built with MinGW and run under Wine --
`apt install gcc-mingw-w64-x86-64 wine64`), `sh tests/web/run.sh` (Playwright's Chromium; `sh tests/web/run.sh start`, 0.99.49: how a page starts, alone -- the packed program and what replaces it, fonts as letters want them, the page's own headline, an input method's words, no network; 0.99.43: a finger on a page whose browser says it has no touch screen, tests/web/touch.js; 0.99.48: the page as pages are -- text chosen and copied, a right click, links, one font at the start, a page in it under a list --, tests/web/page.js), `sh tests/first/run.sh` (0.99.48: a newcomer's first five minutes on this system -- nimble's install, `retrokit new`, each kind of app built, used, checked, the first made tiny; `FIRST_HOME=1`: in a home of its own), tests/live/scriptweb.nim (0.99.43: a page read in a scripted run with no window and no X server -- `env -u DISPLAY RETRO_SNAPSHOT=s.png RETRO_SCRIPT="wait:40;quit"`),
`sh tests/wayland/run.sh` (sway), `sh tests/term/kittycheck.sh` (the terminal driver in a real kitty on Xvfb, 0.99.35: `apt install kitty imagemagick python3-pil`), `sh tests/kiosk/run.sh`, `sh tests/gtk4/run.sh` (GTK 4 on
Xvfb, the CPU and the GPU),
`sh tests/store/linux.sh`, `sh tests/web/node.sh` (the headless tests as
WebAssembly under Node), `python3
tools/writecheck.py` (no `var` or `result` given a value in a loop and
then another: Nim 2.4.4 still leaks the first; `docs/nim-bugs.md` 5) and
`python3 tools/addcheck.py` (no `s.add` given something read from
`s[^1]`: Nim 2.4 -- 2.4.2, 2.4.4 -- reads it after `add` has moved the seq), `python3
tools/pragmacheck.py` (0.99.48: no `{.threadvar.}` or `{.global.}` after a list of names: it is the
last name's alone), `python3
tools/maccheck.py` (0.99.49: the C made for macOS and iOS compiled here by zig, `pip install
ziglang==0.15.2`), `python3 tools/uikitcheck.py` (0.99.56: the iOS driver read by clang, Apple's names declared in
`tools/uikit/UIKit.h`), `sh tools/stackcheck.sh` (0.99.49: nothing of over 48 KB on the stack), `python3
tools/scalecheck.py` (no row's column, dialog or form given `dp(...)`: design pixels already, scaled
twice on a tablet) and `python3
tools/arabiccheck.py` (every text Retro Atelier shows has its Arabic in
`examples/photo/lang_ar.nim`: a fixed part glued to a value too).
The kit is built, tested and released with Nim 2.4.4 (since 0.99.27), and needs it: 2.4.4 or later
on every system (0.99.31: Nim 2.2 no more -- `retroui.nimble`'s `requires`). Nim 2.4's `--ic:on` and `--strings:sso` are not used yet. Tried
again with 2.4.2: `--ic:on` builds a small program and rebuilds it in 3
seconds after a change, but stops on Retro Atelier ("internal error: expr:
var not init" in `std/objectdollar`); with `--strings:sso` two strings of
the same bytes compare unequal in a release build -- one from
`newStringOfCap`, one a literal -- which fails `test_mime` and
`test_files`.
With Nim 2.4 too: `NIM=/path/to/nim-2.4 python3 tools/lentfix.py
examples/photo.nim` (and each app and test changed) builds it to C and
gives a loop whose variable a nested proc keeps a copy of its own -- Nim
2.4 refuses that capture, Nim 2.2 allowed it, and `nim check` says
nothing.
Every reader of what comes from outside under libFuzzer (clang, with its
AddressSanitizer, UBSan and leak check) -- 65 of them, by name in
`tests/fuzz/targets.nim`: pictures, pages, styles, feeds, mail, a name
server's answer, fonts, layered files, brushes, swatches, presets,
plug-ins, an app's saved state:

```sh
sh tests/fuzz/libfuzz.sh                  # every target, a minute each (nimble libfuzz)
sh tests/fuzz/libfuzz.sh -t 300 psd font  # these, five minutes each
sh tests/fuzz/libfuzz.sh -32              # all it kept, read again as a 32-bit program
```

The last reads every input a run kept (and `tests/data/fuzz`) with the readers built as a
32-bit program (`gcc-multilib`): there an `int` is as small as WebAssembly's, and a sum of two
sizes a damaged file gives overflows where a 64-bit program's does not. In 0.91 it found
thirteen readers that a file the 64-bit fuzzer had passed crashed in 32 bits.

It builds the fuzzer once (`tests/fuzz/libfuzz.nim`; the target is
`FUZZ_TARGET`), makes the seeds with the kit's own writers
(`tests/fuzz/makeseeds.nim`, into `build/fuzz/seeds`), and keeps each
target's corpus in `build/fuzz/corpus` for the next run. What makes one
crash is in `build/fuzz/crashes/TARGET` (crash-... and, for a Defect,
crash-defect-...; leak-... for memory kept; slow-unit-... for an input that took seconds) and its report in
`build/fuzz/TARGET.log`; it ends with 1 when any did. To see where, replay
it without libFuzzer, a Defect's stack trace shown:

```sh
nim c -d:fuzzStandalone --stackTrace:on --lineTrace:on -o:lfr tests/fuzz/libfuzz.nim
FUZZ_TARGET=psd ./lfr build/fuzz/crashes/psd/crash-...
```

A fix is kept with its input in `tests/data/fuzz`, named by its target
(`psd-1.bin`), which `tests/test_v091.nim` reads again.
`-d:noSignalHandler` leaves the signals to libFuzzer: with Nim's own
handlers it saves nothing.

Under the sanitizers:

```sh
ASAN_OPTIONS=detect_leaks=1 LSAN_OPTIONS=suppressions=tests/lsan.supp \
nim c -r --hints:off --cc:clang -d:useMalloc --debugger:native \
  --passC:"-fsanitize=address,undefined -fno-omit-frame-pointer -fno-sanitize=function" \
  --passL:"-fsanitize=address,undefined" tests/test_widgets.nim
```

Under ThreadSanitizer (0.99.29; the nightly run's "threads" job, the tests whose work runs on
threads -- not the ones that play media: GStreamer's and GLib's own reports are theirs):

```sh
TSAN_OPTIONS="report_thread_leaks=0 halt_on_error=1 suppressions=$PWD/tests/tsan.supp" \
nim c -r --hints:off --cc:clang -d:useMalloc --debugger:native \
  --passC:"-fsanitize=thread -fno-omit-frame-pointer" --passL:-fsanitize=thread tests/test_parallel.nim
```

`tests/tsan.supp` (0.99.36) leaves out what is Nim's own, not the kit's: `getAllocStats` reading
the allocator's counters as another thread counts (the tests built with `-d:nimAllocStats`).

**Do its words read?** (0.99.46) `nim c -r -d:retroInkCheck tests/test_inks.nim` draws every control in
every look and scheme, alone and on each surface -- a bar, a card, a pane, a chosen row, a feed's row
--, finds each line of words in the frame (`-d:retroInkCheck` keeps the lines drawn and lets a frame
be drawn without them) and measures it on what is under it: 3 to 1 at least. `INKS_ONLY=gloss`,
`INKS_CONTROL=searchBox`, `INKS_TOUCH=1`, `INKS_ALL=1`. The guide's examples the same way, before a
release: `nim c -d:release -d:retroInkCheck -o:shots tools/shots.nim`, then `SHOTS_INKS=inks.tsv
./shots` (half a minute; it ends with 1 when a control's words do not read, and the file has every
line under 3 to 1, a picture's and a wheel's fading rows too).

**Is it drawn right in part, both ways, and in any scheme?** (0.99.60) The same program tries each of the guide's
examples as a person would, in every look, left to right and right to left:

| | What it does | What it finds |
|---|---|---|
| `SHOTS_PARTS=parts.tsv ./shots` | clicks, drags, keys and the wheel at random; each frame drawn in part held against the same frame drawn whole | a change not shown, a pixel left behind; words drawn in pieces that read backwards. `SHOTS_PARTS_GPU=1`: drawn by the graphics card, and held against the processor's too; `SHOTS_PARTS_STEPS=30`, `SHOTS_PARTS_LOOK=lumen` |
| `SHOTS_BOTH=both.tsv ./shots` | presses each control in both directions | one that does something else, or stands in another place from its side, right to left |
| `SHOTS_SCHEMES=schemes.tsv ./shots` | draws in two schemes with no color of one in the other | a color no theme reaches: the ones the same in both, to be read by eye (a photo's, a chart's are the example's) |

The first two end with 1 when they found something; CI runs the first at each push, the nightly run both. `tests/test_scenes.nim` does the same with
random pictures: `SCENES_COUNT=40` more histories, `SCENES_SEED=7` one of them, `SCENES_DUMP=path` the frames that differ.

---

## Android

What each system needs (Nim builds `retroapk` itself with its usual C
compiler; clang + lld or zig compile the app for Android):

| System | Nim | Android compiler (no NDK) |
|---|---|---|
| Windows 10/11 | the Nim zip (with MinGW) | the LLVM installer, or zig |
| macOS | `brew install nim` | `brew install llvm lld`, or `brew install zig` |
| Linux | choosenim or the distribution's `nim` | `clang` and `lld` packages, or zig |
| FreeBSD, OpenBSD, NetBSD | `nim` from packages | clang and lld (base system or packages), or zig |
| Termux (on the phone) | `pkg install nim` | `pkg install clang ndk-sysroot` |

### Windows 10 or 11

1. **Nim.** Download the Nim zip for Windows (x86_64) from
   <https://nim-lang.org/install_windows.html>, unzip it to `C:\nim`, run
   `C:\nim\finish.exe`, and answer yes to adding Nim to the PATH and to
   downloading MinGW (the C compiler). Open a new terminal (PowerShell or
   cmd) and check: `nim -v`, `gcc -v`.
2. **The Android compiler**, one of:
   - **LLVM:** `winget install LLVM.LLVM`, or the installer
     (`LLVM-<version>-win64.exe`) from
     <https://github.com/llvm/llvm-project/releases>. It goes into
     `C:\Program Files\LLVM` with `clang.exe` and `ld.lld.exe`;
     `retroapk` looks there by itself, on the PATH or not.
   - **Zig:** `winget install zig.zig`, or the zip from
     <https://ziglang.org/download/> with its folder added to the PATH, or
     `pip install ziglang`.
3. **Retro.** `nimble install retroui` (or, from the source folder,
   `nimble install` there).
4. **Build.** In your app's folder:

   ```bat
   retroapk app.nim --name:"My App" --id:com.me.myapp
   ```

   The first build unpacks the sysroot into
   `%USERPROFILE%\.retro\android-sysroot` (once, about 13 MB), then makes
   `app.apk` next to `app.nim`.
5. **Put it on the phone:** see [Installing on the phone](#installing-on-the-phone).

### macOS (Apple Silicon or Intel)

1. **The C compiler for Nim:** `xcode-select --install` (the Command Line
   Tools; the whole Xcode is only needed for iOS).
2. **Nim:** `brew install nim` (Homebrew: <https://brew.sh>), or
   `curl https://nim-lang.org/choosenim/init.sh -sSf | sh`.
3. **The Android compiler:** `brew install llvm lld` -- Apple's own clang
   has no lld, so `retroapk` takes Homebrew's from
   `/opt/homebrew/opt/llvm/bin` (`/usr/local/opt/llvm/bin` on Intel); nothing
   to add to the PATH. Or `brew install zig`.
4. **Retro:** `nimble install retroui`.
5. **Build:**

   ```sh
   retroapk app.nim --name:"My App" --id:com.me.myapp
   ```

### Linux

1. **The C compilers:** Debian/Ubuntu `sudo apt install gcc clang lld`,
   Fedora `sudo dnf install gcc clang lld`, Arch `sudo pacman -S gcc clang lld`
   (or zig instead of clang and lld).
2. **Nim:** `curl https://nim-lang.org/choosenim/init.sh -sSf | sh` (or
   your distribution's `nim` package if it is 2.4.4 or newer).
3. **Retro:** `nimble install retroui`.
4. **Build:** `retroapk app.nim --name:"My App" --id:com.me.myapp`.

### FreeBSD, OpenBSD, NetBSD

Google makes the NDK for Windows, macOS and Linux only; with the sysroot
in `retroapk` a BSD needs none:

1. **Nim:** `pkg install nim` (FreeBSD), `pkg_add nim` (OpenBSD),
   `pkgin install nim` (NetBSD).
2. **The Android compiler:** a clang and an `ld.lld`: FreeBSD's base
   system has both (or `pkg install llvm`); on OpenBSD and NetBSD, clang
   and lld from packages or ports. Or zig from packages.
3. **Retro and the build** as on Linux.

`retroapk` tries each clang it finds with a small Android library first
and takes the first that works (`retrokit doctor` shows which one); a
clang built without the AArch64 or X86 targets is passed over.

### On the phone itself (Termux)

```sh
pkg install nim clang ndk-sysroot openssl-tool git
nimble install retroui
retroapk app.nim --name:"My App" --install     # the installer asks to confirm
```

Termux's clang builds for the phone's own ABI; with `pkg install lld` the
sysroot in `retroapk` builds the others too (`--abi:x86_64`...).

### Building on a phone or tablet

A build starts the Nim compiler (about 600 MB of memory for a big app),
C compilers, and a linker. Android watches all of it:

- **"[Process completed (signal 9)]":** Android 12 and later stop an app's
  processes when there are many of them (32, for all apps together), or
  when they use much of the processor while the app is in the background;
  with little memory it stops them too. The kit's builds run as many C
  compilers as the free memory allows and at most four in Termux; the next
  build says when the last one was stopped, and goes on from what it had
  compiled. Fewer: `--jobs:1` (or `RETRO_JOBS=1`).
- **Keep Termux in front** while it builds (or `termux-wake-lock`).
- **Turn Android's limit off:** Android 14 and later -- Settings, Developer
  options, "Disable child process restrictions". Android 12 and 13 -- from
  a computer with adb (or Termux's `adb` paired by Wireless debugging):
  `adb shell "settings put global settings_enable_monitor_phantom_procs false"`
  (Android 12L, 13), or
  `adb shell "/system/bin/device_config put activity_manager max_phantom_processes 2147483647"`
  (Android 12).
- **Web pages:** `retrokit run --web` builds once and links quickly; `retrokit
  web` links in pieces in Termux (`--lto:thin`, 0.9 GB instead of 1.5 GB for
  the Gallery).

### A desktop app in Termux, on Termux:X11

The same app also runs in Termux itself, in a window on Termux:X11 (the
Termux:X11 app, from F-Droid or its GitHub releases), with no APK:

```sh
pkg install x11-repo
pkg install termux-x11-nightly libx11 nim clang git
nimble install retroui
nim c -r -d:release -d:useMalloc app.nim
```

That is all: when no X server is running the app starts Termux:X11's
(`termux-x11 :0`, and `DISPLAY=:0` when it is not set), brings the
Termux:X11 app to the front and opens there. With no window manager on
Termux:X11 (as it comes) the window fills the screen and turns with the
tablet, as an Android app does; it is as big as the tablet's density says
(200 % on a 320 dpi screen; `RETRO_SCALE=150`, or Ctrl + and Ctrl -, for
another size; `RETRO_TOUCH=1` for finger-sized controls). For windows you
can move and size, run a window manager on Termux:X11 first (`pkg install
openbox`, then `openbox &`, a whole desktop such as xfce4, or
[Retro Desktop](https://github.com/foxoman/retrodesktop), the 3.1 desktop I
made with the kit): the app then opens as an ordinary window, and Termux:X11
is not brought to the front again (the desktop is there already).

**While working on an app, see it as a window:** `retrokit run --window
app.nim` (or `RETRO_WINDOW=1` before any program built with the kit). With
no window manager, the toolkit then draws a desktop (the 3.1 teal) over the
screen and opens the app on it at its own size grown by the tablet's density,
in the middle, in its 3.1 frame: move it by the title bar, size it by the
border or the grip in its corner (fingers too), maximize it, use its control
menu. Keys go to it, also after a tap on the desktop; the desktop follows the
tablet when it turns and when Termux:X11's window is made floating or sized,
and the window stays in view. It prints the size it came to and the scales behind it;
`--scale:125` (or `RETRO_SCALE=125`) makes everything and the window larger,
`--size:420x840` and `--theme:Dark` try a layout and a look. With a window
manager running, `--window` just gives the app its 3.1 frame.
`retrokit run --live app.nim` does the same and builds the app again on
every save of a `.nim` file in its folder, starting the new one where the
window was (code that does not build leaves the old one running).
`--watch` alone does that on any desktop: Windows, macOS, Linux. The app's
variables start fresh each time but for what it names with `keep`
(`retroui/keep`, through `RETRO_KEEP_STATE`). With Nim 2.4 `--watch` builds with
Nim's incremental compiler (0.98): the first build keeps every module in a cache
of its own, the next build only what changed -- an app of the kit took 75 s the
first time and 2 to 3 s after an edit here. Where the incremental compiler fails
it builds again without it and leaves it out for the session; `RETRO_IC=0`
never uses it. `retrokit run --hot app.nim` (0.99.8, Linux and the BSDs) keeps
the window itself: the app built with every function's name seen from outside
it (`-rdynamic`, a nimbase.h of its own that hides none: `retroui/hotbuild`),
and on every save its own modules (the `@m` objects of its cache) linked into
a library the window loads between two frames (`retroui/hotreload`) -- the
window, its scrolls, fields, focus, pictures and the GPU's textures as they
were; the app's variables start again as its new code makes them (`keep` as
with --watch). The kit's own code changed, or a library the window cannot
load (it says why), and the app is started again as --watch does. A build
after an edit takes the C compiler's time for the files that changed (12 s
for a small app here). `retrokit run --android app.nim`
builds the APK (retroapk, its options with it), installs it on the phone adb
sees, starts it and shows its log here; with `--watch`, again on every save.

A program can be the window manager itself: the X11 driver hands each event
to `x11EventHook` (in `retroui/uirelays/drivers/x11_driver`) before it looks
at it, and gives its connection and window (`x11Display`, `x11Window`);
`x11Wake` runs a frame. Retro Desktop is made that way.

The cursor font X has is 16 pixels, whatever the screen: on a dense one
(150% and more) the driver draws the cursors itself, in the classic shapes,
at the screen's scale. `x11DrawnCursors = 1` asks for them always, `0`
never (the cursor font, or a cursor theme through libXcursor).

In Termux, Nim builds for Android, so the kit decides by what is built:
an APK's library (`--app:lib`, what `retroapk` makes) gets Android's own
driver; a program run from the shell gets the X11 driver, its files and
services as on Linux, and draws on the CPU.

### How the compiler is chosen

1. `--cc:PATH` or `RETRO_ANDROID_CC` (a compiler of your own);
2. Termux's clang, in Termux (with Termux's `ndk-sysroot`; where that is not
   installed, with the sysroot below, 0.99.57);
3. **no NDK:** a clang with lld -- Homebrew's llvm (macOS), the PATH's
   clang (ccache's links to it too, 0.99.13), `C:\Program Files\LLVM\bin`
   (Windows), `clang-18` and the like -- with the sysroot in `retroapk`;
4. an NDK that is there: `ANDROID_NDK_HOME`, `ANDROID_NDK_ROOT`,
   `ANDROID_HOME/ndk/*`, or one fetched before into `~/.retro/ndk`;
5. zig (on the PATH, or pip's `ziglang`) with the sysroot;
6. none of these: the NDK is fetched into `~/.retro/ndk` (Windows' own
   `curl` and `tar`, the .dmg with `hdiutil` on a Mac, `unzip` on Linux).

Until 0.99.57 an NDK that was there came first: GitHub's machines have one, so apps built there were built
with it though nobody had asked for it.

A C library of your own can use EGL, OpenGL ES 2 and 3, OpenSL ES, AAudio, zlib, Vulkan, a bitmap's pixels
(`jnigraphics`), the codecs (`mediandk`) and hardware buffers with it (0.99.58): `-lEGL`, `-lGLESv2`,
`-lGLESv3`, `-lOpenSLES`, `-lz`... AAudio, `nativewindow` and what else came with Android 8 need `--min-sdk:26`.

**What the sysroot has not** -- C++, the libraries and functions newer than Android 8's --: `retroapk` says which header, library or function is wanting and
builds once more with the NDK, when one is there. With none it says so and stops: `--toolchain:ndk` fetches it.

`--toolchain:clang`, `--toolchain:zig` or `--toolchain:ndk` (or
`RETRO_ANDROID_TOOLCHAIN`) picks one. The sysroot has arm64-v8a (phones
and tablets) and x86_64 (the emulator, Chromebooks) from API 24 (Android 7,
the kit's lowest); the 32-bit ABIs (`armeabi-v7a`, `x86`) and `--min-sdk`
below 24 use the NDK. Android before 10 has no native thread-local storage,
so below `--min-sdk:29` the libraries use emulated TLS; zig cannot make it in
an LTO link, so with zig `-d:lto` is left out there (a somewhat bigger
library).

The sysroot: bionic's headers and the kernel's uapi headers, the NDK's
`android/*.h`, `log.h`, `jni.h`, Vulkan's C headers (`vulkan/`,
`vk_video/`: 1.3.275, the ones NDK r27c has); for each ABI the crt objects, stubs of
`libc`, `libm`, `libdl`, `liblog`, `libandroid`, and (0.99.58) `libEGL`, `libGLESv2`,
`libGLESv3`, `libOpenSLES`, `libz`, `libjnigraphics`, `libvulkan`, `libmediandk`, with
`libaaudio` and `libnativewindow` for `--min-sdk:26` (made from
Android's own symbol lists, as the NDK's are; the phone has the real
ones), and LLVM's compiler-rt builtins. The kit itself links none of the graphics ones:
it opens them at run time. It is unpacked once into
`~/.retro/android-sysroot/api24-<checksum>` (`RETRO_SYSROOT_DIR` puts it, or
a sysroot of your own, elsewhere). `tools/android/mksysroot.sh` makes it
again from the AOSP, LLVM and Khronos sources at pinned revisions (same
sources and same clang, the same files, wherever the sources are). Its
`NOTICE` and `licenses/` say where each part comes from: bionic (BSD and
Apache-2.0), frameworks/native and frameworks/base, liblog and
libnativehelper (Apache-2.0), compiler-rt (Apache-2.0 WITH
LLVM-exception), Vulkan's headers (Apache-2.0 or MIT).
`tests/test_apkclang.nim` builds an APK with `--toolchain:clang` and this
sysroot in the kit's tests: a C file that needs a header it lacks fails
there (the CI installs clang and lld for it).

### The options you will use

```sh
retroapk app.nim --name:"My App" --id:com.me.myapp \
  --version:1.2 --code:3 \             # the version shown, and its number (higher for each update)
  --icon:icon.png \                    # 512x512 PNG (else a drawn 3.1 window)
  --abi:arm64-v8a,x86_64 \            # phones (arm64 is the default) and the emulator
  --permission:INTERNET \              # one --permission for each
  --orientation:landscape \            # or portrait (default: any)
  -o:build/MyApp.apk
```

The name in each language (0.99.58), as the phone is set: `--name:"Naqra" --name:ar:"نقرة"`, repeatable, a
language as Android writes it (`ar`, `pt-BR`, `zh-TW`): under the icon, in the phone's lists, at the head of its
widget and in the list of keyboards; every other language shows the plain `--name`. The same in an App Bundle.

An app that runs a command (`std/osproc`: `execCmdEx`, `startProcess`, the kit's `runAsRoot`)
builds as it is (0.99.32): `retroapk` passes `-d:useFork` itself -- Android before 9, the API the
APKs are made for, has no `posix_spawn` -- so no `.nims` beside the app is needed for it.

**Guards in a release** (0.99.61): the native code of a release APK is compiled with `-fstack-protector-strong`, for arm64 with
`-mbranch-protection=standard` too (return addresses signed, landing places marked). The library says so to Android when all
in it is marked -- Nim's, the kit's C, and the start files and compiler-rt of `tools/android/sysroot.tar.gz`, which
`tools/android/mksysroot.sh` builds so --; a library of someone else's linked in without the marks turns the landings off, and
`retroapk` says it. `--no-harden`: without; `--tiny` has none unless `--harden`. What it costs: 30 KB, a quarter of a percent of
the instructions of whole frames. With an NDK the same flags go to its clang.

**Files the app brings with it** (0.99.59): `--files:DIR` puts them in the package, `mapAsset("words.db")`
(`retroui/mapfile`) reads one on every system: `retrokit linux`, `mac`, `msix`, `web` and `retroios` take the same option.
`--store:"*.pack"` keeps some as they are, for `mapAsset` to read in the package itself, nothing unpacked: for what is
packed already, or read a little at a time. (In a bundle too: Google Play's APKs keep them so.)

Three more an app may need: `--cleartext` lets it use plain `http://`
addresses (Android 9 and later refuse them; without it the kit asks for
the https address instead), `--share-target:text/plain,image/*` puts
it in the other apps' share sheets (what comes is `sharedIn()`),
`--opens:image/*,application/pdf` in a file manager's "Open with" (the
same, with the document to write back to when that app allows it), and
`--widget` gives it a widget for the home screen: its icon, a title, a
line and two buttons, which the app sets with `homeWidget` (its buttons
come as `notificationActions()` with the tag "widget"). Retro DNS and
Retro Podcast have one; an app that calls `homeWidgetPicture` (0.99.34) gets its picture there,
drawn by the kit. `--links:myapp,https://foxoman.net/app` makes those
links open the app -- a scheme of its own, or a web address's start -- (the
link comes as `takeLink()`, `retroui/device`), and `--pip` lets it go on in a
small window over the others (`pictureInPicture()`). `--home` (0.99.40) makes
it a launcher: it answers Home, `retroui/system`'s `homePressed()` says when
Home comes with it in front, `installedApps()` lists every app with an icon
(tests/android/launchercheck.nim checks them on the emulator). `--ime` (0.99.50) makes it a
keyboard, `--ime:en_US,ar` one that types those languages: a service only the system binds
(`org.retro.RetroIme`, in a process of its own, `:ime`, there before the phone's first unlock:
`directBootAware`), its `res/xml/retro_ime.xml` with a subtype a language, the app's activity its settings, and
`configChanges` (Android 12 on: its view left as it is when the screen turns or its density changes; Android 16 does
not find it, so the service does not ask); the program asks `isIme()` which of the two
it is (`retroui/ime`, examples/keys.nim). It needs Android 8 (`--min-sdk:26` by itself, 0.99.54: Android 7 puts the
picture of a keyboard's window too low; tests/android/keyscheck.sh has one typed on in the emulator, turned, read by a
screen reader and used on the lock screen). `--overlay` lets it
float its window over the other apps (`retroui/floating`'s
`setFloatingWindow`; added by itself when the code floats), `--float-only`
makes an app that is only a floating window (its activity see-through,
never seen, not in the recent apps), and `--media-sessions` lets it read
what the other apps play (`mediaSessions`: the listener the user gives
"Notification access"; added by itself when the code reads them).

Android copies an app's folder to the user's cloud, and to a new phone set up from the old one, unless the app says
otherwise: `--backup:off` (0.99.54) says it for all of it -- `allowBackup=false`, and Android 12's rules, which the
copy to a new phone goes by --, `--backup-not:keys/` (repeatable) for a file or a folder in `dataDir`.

The small icon of notifications and services (0.99.51): `--notify-icon:bell.png`, a shape on nothing, drawn by Android
in one color; without it the shape of `--icon-fg` is made into one, and with neither the status bar shows the
launcher icon, a square. The icon on Android 8 and later (0.99): `--icon-fg:front.png --icon-bg:back.png` (or
`--icon-bg:"#203040"`, one color) are its two layers -- 108 dp square, the middle 72 dp always
seen, the launcher's own shape cut round them --; `--icon` stays the icon before Android 8.
`--shortcut:"New list=new"` (repeatable) puts a shortcut on the app's icon (a long press on it):
it starts the app, and `notificationActions()` gives ("shortcut", "new"). `--tv` puts the app
on a TV box's home row too (Android TV's launcher; no touch screen needed), with
`--banner:banner.png` (320 x 180) as its picture there, else the icon. A `--java` folder's own
native libraries, `DIR/lib/<abi>/*.so` (what its Java loads: a decoder), go in beside the app's.

Work with no window (0.99.34): `--boot` runs the app's `onBoot` after the phone starts (a
receiver for BOOT_COMPLETED); `--tile:"Swap=swap"` (up to three) puts a tile in the quick
settings, its press `onTile("swap")`, its state `tileState`. An app that calls `startService`
gets the foreground service and its permissions by itself (its type `specialUse` on Android 14,
`dataSync` before), one that calls `appLabelOf` the right to see the launcher's apps. Shizuku
(`packages/retro_shizuku`): `--maven:dev.rikka.shizuku:api:13.1.5
--maven:dev.rikka.shizuku:provider:13.1.5`.

`--screenshot:shot.png,4` (repeatable) installs the app, starts it and saves the device's screen
four seconds later (adb) -- a quick look at a build without picking the phone up.

**Android libraries (`--aar`, 0.99).** `--aar:play-services-cast-framework.aar` (repeatable, or a
folder of them) puts an Android library in the app as Gradle would: its classes (and its
`libs/*.jar`) made dex by d8, its manifest's entries in the app's (`${applicationId}` filled, the
merger's `tools:node="remove"` honored), its resources linked with the app's by aapt2 -- the
app's own keep the ids retroapk gives them -- and its R classes made for the ids they got
(javac), its native libraries (`jni/<abi>`) and assets in. Give its dependencies too (a Cast
sender needs MediaRouter, AppCompat and the rest: their `.aar` and `.jar` files from
dl.google.com/android/maven2 in one folder). It needs the Android SDK's tools: aapt2 and d8
(build-tools) and a platform's `android.jar`, found in `$ANDROID_HOME` -- or
`$RETRO_AAPT2`, `$RETRO_D8` (or `$RETRO_R8_JAR`: `java -cp r8.jar ... D8`),
`$RETRO_ANDROID_JAR` --, and a JDK's `javac`. An App Bundle (`--aab`) takes them too.

**From Maven, shrunk (0.99.1).** `--maven:com.google.android.gms:play-services-cast-framework:22.1.0`
(repeatable) fetches the library and what it needs from Google's Maven and Maven Central -- the
POMs read, a library two ask for in two versions taken at the newer, as Gradle takes it -- into a
cache (`$RETRO_MAVEN_CACHE`, else the user's cache folder) and puts each in as `--aar` does;
Maven Central's mirror is asked where Central itself does not answer (0.99.53);
`$RETRO_MAVEN_REPOS` names other repositories instead (space separated, `file://` ones too);
`--maven-repo:URL` or `--maven-repo:FOLDER` (0.99.3, repeatable) one more, asked first -- a
company's repository, a folder laid out as a Maven repository with what the others lack (a
library not published, `kotlin-stdlib` kept beside the app). With no network (0.99.4):
`retroapk --maven-mirror:DIR --maven:androidx.media3:media3-exoplayer:1.11.1 ...` fetches the
libraries and all they need -- their POMs, their parents', their `.aar` and `.jar` files -- once
into `DIR`, laid out as a Maven repository, and builds nothing; then
`retroapk app.nim --maven:... --maven-repo:DIR --offline` builds from it alone (Media3, Cast,
`kotlin-stdlib`: a CI or a computer that cannot reach the repositories).
What is in an APK is packed at the highest level (0.99.52), on all the cores: a library an eighth smaller.
`--shrink` runs the libraries' classes through R8 (`$RETRO_R8_JAR`, `r8` on the PATH, or the
SDK's command-line tools): what nothing uses is left out, the libraries' own `proguard.txt`
rules and aapt2's kept; `--keep-rules:FILE` adds yours, for the classes your Java reaches. The
manifest merger takes the app's `tools:replace`, `tools:remove` and `tools:node`, and fills a
library's `${applicationId}` and those you give with `--placeholder:key=value`.

**GeckoView, Firefox's engine (0.99.32, `packages/retro_geckoview`).** A browser that shows its
pages with GeckoView instead of Android's WebView: its Java is built against GeckoView once, then
the APK takes GeckoView from Mozilla's Maven (arm64; GeckoView is large -- tens of MB):

```sh
sh packages/retro_geckoview/src/android/build-dex.sh        # classes.dex beside it (GECKOVIEW=version, else the newest)
V=$(curl -s https://maven.mozilla.org/maven2/org/mozilla/geckoview/geckoview/maven-metadata.xml |
    sed -n 's:.*<release>\(.*\)</release>.*:\1:p')
retroapk examples/navigator.nim --abi:arm64-v8a --permission:INTERNET --nim:-d:navigatorGecko \
  --maven-repo:https://maven.mozilla.org/maven2 --maven:org.mozilla.geckoview:geckoview-arm64-v8a:$V \
  --path:src --path:packages/retro_geckoview/src -o:navigator-gecko.apk
```

In the app: `import retro_geckoview` and `useWebEngine("gecko")` (Retro Navigator: Options > Web
Engine). A Java folder's `assets/` go in the APK (the package's built-in web extension). CI builds
it so, and tries its pages in the emulator (0.99.52): `sh tests/android/gecko.sh APK DIR` presses and
types in a page of its own with adb, on a phone or a tablet too (`tests/android/geckocheck.nim` has the line
that builds it). `retroapk` mends the engine's own window script as it packs `omni.ja` (0.99.57,
`src/retroui/omnijar.nim`: a closed page is let go of), and says so.

**An emulator without KVM** (a container, a virtual machine): Android's runs there too, slowly -- Android 11's
starts in six minutes on two cores. `ANDROID_I_WANT_MY_TCG=yes emulator -avd NAME -accel off -no-window
-no-snapshot -gpu swiftshader_indirect`, an image of the same processor (x86_64), 2.5 GB for it; then
`adb shell settings put global hide_error_dialogs 1`, or its "isn't responding" takes the touches. Android 11 then ends an app
that keeps it waiting five seconds, as a first web page does there: 0 for those checks. From Android 12 on it waits longer when it is asked:
`adb root`, `adb shell "stop; setprop ro.hw_timeout_multiplier 30; start"`. An emulator grows by its pictures, past 4 GB after a
hundred web pages: start it anew.

A release APK (no `--debuggable`) is built with thin link-time optimization (0.97): smaller
and faster code for a minute more of building; `--no-lto` leaves it out. Its library is
stripped, a copy with its functions' names kept beside the APK (`APP-symbols/`), and the APK
carries a small table of those names (0.99.4): its "stopped" screen names a crash's frames by
itself. `--no-crash-names` leaves the table out (a few hundred KB less).

A release build (0.99.25) puts each function and each piece of data in a section of its own and
leaves out at the link those nothing reaches (`-ffunction-sections -fdata-sections
-Wl,--gc-sections`), beside the thin LTO it has had since 0.97: the bench's program built so on
Linux (clang, thin LTO) came out 8% smaller and held 0.3 MB less at rest, its speed as it was.

`--small` (0.99.9) builds for size, not speed: Nim's `--opt:size`, each function in a section of
its own and the unused ones left out at the link, the same ones folded into one, no table of
names. `--size-report` says after the build what takes the room: the APK's files by what each
takes in it, and the library's largest functions (from the copy with their names beside the APK).

A kit cloned from git: `retroapk` puts its own packages (`packages/*/src`: retro_exoplayer,
retro_gauges) on the path itself (0.99.9) -- no `--nim:--path:` for them.

`--game-loop` (0.99.4) makes the APK a Game Loop test for Firebase Test Lab: Test Lab starts it
with a scenario's number (`RETRO_TEST_LOOP` in the app; scenario 2 draws with Vulkan) and a file
for its results (`RETRO_TEST_LOOP_FD`) -- `tests/android/devicecheck.nim` writes its PASS, FAIL
and INFO lines there.

A folder given with `--java:` may hold native libraries alone (`lib/<abi>/*.so`, 0.99.4): the
`libffmpegJNI.so` of `retro_exoplayer`'s FFmpeg sound decoders, say. A folder of `.java` files and
no `classes.dex` (0.99.9) is compiled by retroapk itself -- javac against the newest platform's
`android.jar` (`$ANDROID_HOME`, or `$RETRO_ANDROID_JAR`), then d8 (`$RETRO_D8`) or dx; its
`stubs/` built against, not put in the APK.

`retroui/notifyat` (0.99.9) brings Java of the kit's own: its receiver (`src/retroui/android/alarm`:
`RetroAlarm.java`, its `classes.dex` and `manifest.txt`) goes in the APK of an app that imports
the module, with `RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM` and `POST_NOTIFICATIONS`; after a
change to its Java, `sh src/retroui/android/alarm/build-dex.sh` makes its dex again.
`retroui/wallpaper` (0.99.10) the same way: its reader (`src/retroui/android/wallpaper`) and
`READ_EXTERNAL_STORAGE` up to Android 12 (`maxSdkVersion` 32), only in the APKs of the apps that
import it. `retroui/imaging`'s clipboard pictures (0.99.11) the same way: `src/retroui/android/clip`
(no permission), in the APK of every app that imports `retroui/imaging` (`build-dex.sh` beside it).

`--aab` makes an Android App Bundle for Google Play instead (below).
`--path:DIR` (0.99.31) is where Nim looks for modules too, as `nim c`'s (`--nim:FLAG` passes any
other flag). `retroapk --help` lists every option.

The Java of the Retro packages the app imports goes in by itself
(docs/packages.md): `retroapk` reads the app's C for their marks and puts
each package's `classes.dex` (and its `manifest.txt`) in the APK, as
`--java` would -- `a package's Java: ...` in what it prints. A package whose
dex was not made yet is left out, with a line saying so. The examples have tasks:
`nimble galleryapk`, `nimble photoapk`, `nimble apk` (Retro Files),
`nimble mailapk`, `nimble boardapk`, `nimble taskmanapk`, `nimble apks` (all), into `build/`.
`nimble ndk` fetches the NDK now, for machines that will use it.

### Signing

The first build makes a signing key in `~/.retro/android`
(`%USERPROFILE%\.retro\android` on Windows). **Keep that folder** (copy it
somewhere safe): Android installs an update only when it is signed with
the same key as the app on the phone. For a key of your own:
`--key:key.pem --cert:cert.der`; `RETRO_KEYS=folder` keeps the debug key
elsewhere.

### For Google Play

Play takes an App Bundle signed with your **upload key**:

```sh
openssl req -x509 -newkey rsa:2048 -nodes -keyout upload.pem -out upload.crt \
  -days 9125 -subj "/CN=My Company"                        # once; keep both files safe
openssl x509 -in upload.crt -outform DER -out upload.der
retroapk app.nim --aab --name:"My App" --id:com.me.myapp --version:1.2 --code:3 \
  --abi:arm64-v8a,x86_64 --key:upload.pem --cert:upload.der   # app.aab
```

In Play Console, let Google keep the app's signing key (Play App
Signing) and upload `app.aab`; register `upload.der` as the upload key the
first time.

Every APK and bundle is made for Android 16 (API 36, `--target-sdk`), what
Play asks of new apps and updates since August 31, 2026. Android 16 sends such
an app Back not as a key but to the app's Back listener: the kit's activity
has one, and gives it to the app as the key always came (the gesture and the
button alike); its tablets turn and size the app as the person holds them
(`--orientation` is a phone's). docs/android-audit.md has the rest.

**Purchases in the app** (`storeStart`, `storeBuy`... in `retroui/device`)
go through Google's Play Billing library, which the app brings itself --
the kit reaches it by name, so nothing of Google's is in the kit: its
`classes.dex` (made with d8 from the library's `classes.jar`) in a folder
with a `manifest.txt` of one line, `uses-permission
android:name=com.android.vending.BILLING`, given as `--java:DIR`. The
products are set up in Play Console; on iOS they are StoreKit's, set up in
App Store Connect. To try a bundle before uploading it, Google's bundletool makes
the APKs a phone gets: `java -jar bundletool.jar build-apks
--bundle=app.aab --output=app.apks --mode=universal`.

### My apps and the looks, before a release (0.99.54)

```sh
sh tools/apps.sh                  # Jamra, Now Playing, Ramsa TV, Qaws: fetched into build/apps, built with this tree,
sh tools/apps.sh qaws             #   checked for Android, tested, started; one of them
sh tools/lookdiff.sh              # every control in every look beside the last release: build/looks/index.html
sh tools/lookdiff.sh v0.99.50     #   ... beside another
sh tests/first/guide.sh           # the lessons' first page, done as it is written
```

GitHub runs them on each push ("My apps", "Looks", the systems workflow's `guide`); the page of the looks is the run's artifact.

### Real phones on GitHub (Firebase Test Lab)

`.github/workflows/devices.yml` runs the live check's APK on two real
phones (a Pixel 6 and a Galaxy A51) at each push to main, once it has a
project and a key; until then its jobs are skipped. Once:

1. At console.firebase.google.com, **Add project** (or pick a Google
   Cloud project you have); Test Lab is in the free Spark plan (a few
   runs a day on real phones).
2. At console.cloud.google.com, in that project: **APIs & Services >
   Enable APIs** -- turn on *Cloud Testing API* and *Cloud Tool Results
   API*.
3. **IAM & Admin > Service Accounts > Create service account**
   (`retro-ci`), with the role *Editor* (the results go to the bucket
   Test Lab makes for the project; with a bucket of your own,
   `--results-bucket`, *Firebase Test Lab Admin* and *Firebase Analytics
   Viewer* are enough); then its **Keys > Add key > JSON**: a file is
   downloaded.
4. In the GitHub repository, **Settings > Secrets and variables >
   Actions**: a secret `FIREBASE_SA_KEY` with that file's whole text, and
   a variable `FIREBASE_PROJECT` with the project's id (as
   `my-project-12345`). Delete the file afterwards.
5. **Actions > Real devices > Run workflow**: the screenshots, the video
   and the logs are in the Firebase console (Test Lab), `devices.json`
   in the run's artifacts.

The job `devicecheck` (0.99.4) runs the device check
(`tests/android/devicecheck.nim`, built with `--game-loop`) as a Game
Loop test on a phone, a tablet and a TV box -- scenario 1 drawn with
OpenGL ES, scenario 2 with Vulkan --, brings its PASS, FAIL and INFO
lines back from Test Lab's bucket into the job's log and artifact
(`tools/ftlresults.py`), and fails on a FAIL, a crash or no lines. Its
last lines (0.99.25) say as INFO what only the device shows: the frames
by the screen's buffers' age (EGL's and Vulkan's), those shown telling
the system only what changed, the shapes drawn as strips, Vulkan's
incremental present and whether its window's images are turned
(pre-rotation), each input's time to the screen, and the frame report's
facts; (0.99.26) each input's time to the glass and a frame's wait at the
screen, as the system says when each frame was there (Vulkan's
VK_GOOGLE_display_timing, EGL's frame timestamps), whether Vulkan's device
was made as the app started, the memory as the map and Android itself
count it -- its graphics the GPU's, mapped or not -- and which part grows.
The
same secret and variable; the service account also reads the results'
bucket (*Storage Object Viewer*). The variable `FTL_DEVICES` picks the
devices (`model=oriole,version=33;model=gts8wifi,version=33`), else the
catalog's newest physical phone, tablet and TV (`tools/ftldevices.py`);
`FTL_BUCKET` the bucket, else Test Lab's own. Since 0.99.5 scenario 2 is the Vulkan backend
itself; for a Mali's and an Adreno's GPU, `FTL_DEVICES` as
`model=oriole,version=33;model=<an Adreno phone's model>,version=<its version>` (the Pixel 6
has a Mali-G78; `gcloud firebase test android models list` names the others).

Without the secret the job says so and stops; nothing else needs it.
Google stops Test Lab on 30 September 2027 (its place: the Developer
Device Platform, on Google Cloud); the job moves there before then.

### Installing on the phone

- **Without a cable:** copy the .apk to the phone (a USB cable as a
  drive, a cloud folder, an email to yourself), tap it in the phone's
  Files app and allow "Install unknown apps" for that app when asked.
- **With adb** (Android's command-line tool -- "SDK Platform-Tools", a
  small zip of its own, not the SDK:
  <https://developer.android.com/tools/releases/platform-tools>; unzip it
  and add the folder to the PATH): turn on USB debugging on the phone
  (Settings > About phone > tap Build number 7 times; then Developer
  options > USB debugging), plug it in, and

  ```sh
  retroapk app.nim --name:"My App" --run        # builds, installs, starts
  adb logcat -s retro                           # the app's echo output
  ```

### If something goes wrong

- **"... cannot build for x86_64":** that clang lacks the target or
  its lld; `retroapk` goes on to the next clang, then zig. `--verbose`
  shows every command, `--toolchain:zig` skips clang.
- **A damaged sysroot:** delete `~/.retro/android-sysroot`; the next
  build unpacks it again.
- **The NDK download stops half way:** delete `~/.retro/ndk` and build
  again (or `nimble ndk`). Behind a proxy, set `HTTPS_PROXY`; with no
  internet, download the NDK zip yourself and set `RETRO_NDK_URL=file:///path/to/android-ndk-r27c-linux.zip`.
- **You already have an NDK:** set `ANDROID_NDK_HOME` to it (any r23 or
  newer); it is taken for the 32-bit ABIs and for an app that wants more than the
  sysroot has, for all with `--toolchain:ndk`, and nothing is downloaded.
- **"App not installed" on the phone:** the app is already there signed
  with another key (uninstall it first), or the `--code` is lower than the
  installed one's.
- **The app closes as it opens:** open it again -- the kit wrote down what
  stopped it (a crash of its Nim code, of the native code or of Java) and
  shows it first, before the app runs, with Copy and Send by Email; "Start
  without what was open the last time" opens it without the document,
  folder or board that may have caused it (ticked by itself when it
  stopped again right after that screen's Start).
- **A crash report with addresses only** (`libmain.so+0x386786`, or
  logcat's `#00 pc 0000000000386786 .../libmain.so`): the APK's library
  is stripped, and `retroapk` keeps a copy with its functions' names beside
  the APK, in `APP-symbols/ABI/libmain.so` (llvm-strip: the NDK's, LLVM's,
  or on the PATH; without one the library is linked stripped and no copy
  is kept). Keep that folder with each APK you hand out (the Release has
  `APP-symbols.zip`); `retrokit symbolize report.txt build/RetroAtelier-symbols`
  names the frames.
- **One activity:** the manifest makes the activity its task's only one
  (`singleTask`), so starting the app again -- its icon, an intent,
  `adb shell am start` -- brings it back as it was. The app's start runs
  once at a time in a process: a running app goes on in an activity made
  beside it or in its place (the old one finishes), and an app that ended
  starts again in the next one with the first run's cycles collected.
- **Permissions:** `retroapk` reads what the app's compiled code uses --
  the camera, the microphone, notifications, the place, a buzz, the
  network, a sound playing on in the background (`audioView`,
  `audioPlayer`: the playback service and its permissions), the equalizer,
  the device's music (`askMusicAccess`), the user's contacts, calendar and
  photos (`retroui/personal`), whether Bluetooth is on -- and lists those permissions in
  the manifest by itself (it says which; `--no-auto-permissions` leaves
  them out). It finds a function by its name in the C Nim wrote, as Nim
  2.4 names it (`name_u12__...`) and as 2.2 did (`name__...`). The app asks the user
  the first time the feature is used (Android 6 and later), and goes on
  without it when the answer is no.
- **Foldables** (0.99.44): the manifest asks for the system's window extensions
  (`androidx.window.extensions`, not required -- a phone without them installs the app as
  before); the activity reads a foldable's fold from them by reflection, no library added, and
  tells the app as it changes (`foldState`).
- **Built for Android's emulator:** `nimble emuapks` (x86_64, debuggable);
  `sh tests/android/apps.sh build/apps/list.txt` opens each with and
  without its permissions, turns the screen both ways, puts it away and
  brings it back, drives it with the monkey and fails on a crash (the
  systems workflow does it on Android 11, 15 and 16). A debuggable
  APK's library is not stripped, so a native crash's frames are named
  (with the NDK's `llvm-addr2line`), and Nim's stack traces are on.
  (0.99.42) Retro Navigator among them: tests/drive/address.nim taps its Location box, types
  an address with the system's keys and presses Enter -- the page's title must come.
  (0.99.40) On Android 11's emulator the apps draw by OpenGL ES (its host's
  Vulkan ends the emulator now and then); an emulator gone fails the apps
  left at once, and each read of its log has a minute.

---

## iOS (on a Mac)

### Once

1. **Xcode** from the App Store. Open it once, let it install its
   components, and accept the licence (`sudo xcodebuild -license accept`).
   In Xcode > Settings > Components (Platforms), install the iOS
   Simulator runtime.
2. **Nim:** `brew install nim`.
3. **Retro:** `nimble install retroui` (gives `retroios`).

### In the Simulator

```sh
open -a Simulator                               # starts an iPhone in the Simulator
retroios app.nim --simulator --run              # builds, installs and starts it there
```

The app is built into `build/ios-app/App.app` beside `app.nim` (`build/ios-<file>/<Name>.app`; `-o:` puts it elsewhere).

### On your iPhone or iPad

1. **An Apple ID in Xcode:** Xcode > Settings > Accounts > + > Apple ID. A
   free account can put apps on your own devices (they expire after 7
   days); a paid Apple Developer account (99 USD a year) is needed for a
   year's signing, TestFlight and the App Store.
2. **Developer Mode on the device:** plug it in, trust the Mac, then on
   the device Settings > Privacy & Security > Developer Mode > on (it
   restarts).
3. **A provisioning profile for your app's id.** The simplest way: in
   Xcode, File > New > Project > iOS App, give it the same bundle id you
   will use (`com.me.myapp`), choose your team under Signing &
   Capabilities, pick your device and press Run once. Xcode makes the
   profile; it is in `~/Library/Developer/Xcode/UserData/Provisioning Profiles/`
   (older Xcode: `~/Library/MobileDevice/Provisioning Profiles/`). Copy it
   next to your app as `dev.mobileprovision`.
4. **Your signing identity's name:**

   ```sh
   security find-identity -v -p codesigning
   # 1) ABCD... "Apple Development: Sultan Al Isaiee (TEAMID1234)"
   ```

5. **Your device's name:** `xcrun devicectl list devices`.
6. **Build, sign, install and start:**

   ```sh
   retroios app.nim --name:"My App" --id:com.me.myapp \
     --sign:"Apple Development: Sultan Al Isaiee (TEAMID1234)" \
     --profile:dev.mobileprovision --device:"My iPhone" --run
   ```

   The first time, the device may say the developer is not trusted:
   Settings > General > VPN & Device Management > your Apple ID > Trust.

### For TestFlight or the App Store

Sign with an "Apple Distribution" identity and an App Store
provisioning profile (made at <https://developer.apple.com/account>);
`--ipa` packs the bundle as the .ipa you send with Apple's Transporter app
(or `xcrun altool --upload-app`):

```sh
retroios app.nim --name:"My App" --id:com.me.myapp --version:1.0 --code:1 \
  --sign:"Apple Distribution: Sultan Al Isaiee (TEAMID1234)" --profile:appstore.mobileprovision --ipa
```

`retrokit ipa build/ios-app/MyApp.app` packs a bundle you built and signed
before. (The .ipa follows Apple's documented layout, `Payload/<Name>.app`;
an upload to App Store Connect is not yet among the verified steps below.)

### Options

`retroios --help`: `--name`, `--id`, `--version`, `--code`, `--icon`
(1024x1024 PNG), `--min-ios` (default 14.0), `--simulator`, `--sign`,
`--profile`, `--device`, `--run`, `--ipa`, `--links:myapp` (the schemes of
the links that open the app: `takeLink()`), `--opens:image/*,.rnote` (0.99.59: the kinds of file it opens: "Open in ..." in
the other apps' share sheets; `sharedIn()`), `--app-group:ID` (0.99.43: the app in an app group,
its folder shared with its extensions and widgets -- `sharedFolder(ID)`; a device build's profile
must have the group, a simulator's build signs it in), `--nim:FLAG`, `-o:Dir.app`, `--verbose`.
The app's Info.plist says why it asks for Face ID and the motion sensors
(`askUnlock`, `motion` in `retroui/device`); purchases are StoreKit's, set
up in App Store Connect. An app that calls `scheduleBackgroundCheck`
(0.99.11) gets the `fetch` background mode and its task
(`<bundle id>.check` in `BGTaskSchedulerPermittedIdentifiers`) by itself; one that calls
`pictureInPicture` or `setAutoPip` (0.99.12) the `audio` background mode (the small window plays
on in the background), as one that plays sounds does.
The window comes from a scene (0.99.56): an app built with iOS 27's SDK (Xcode 27) is stopped at its start without
one. `retroios` writes `UIApplicationSceneManifest` and names the kit's `UrSceneDelegate` in it; an Info.plist of your own
needs the same lines. An iPhone Duo's fold and hinge are read on iOS 27.1 whatever Xcode built the app; edge to edge on its
inner screen is for one built with 27.1's SDK.
Without a Mac, `retroios app.nim --sdk:iPhoneOS.sdk` (an iOS SDK copied
from a Mac, and LLVM's `lld`) links an unsigned bundle -- to check that
the app compiles for iOS.

---

## Shipping to the stores

Every package below is made and signed by `retrokit` in Nim, on any
system; only Apple's own signature and notarization need a Mac. Each
command has `--help`.

### Windows: a signed program, an MSIX

A code signing certificate comes from an authority (DigiCert, Sectigo,
SSL.com, Certum, or Microsoft's Trusted Signing) as a `.pfx`; take its key
and certificate out once:

```sh
openssl pkcs12 -in my.pfx -nocerts -nodes -out key.pem
openssl pkcs12 -in my.pfx -clcerts -nokeys -out cert.pem     # yours
openssl pkcs12 -in my.pfx -cacerts -nokeys -out chain.pem    # the authority's
```

```sh
retrokit sign app.exe --key:key.pem --cert:cert.pem --chain:chain.pem --name:"My App" \
  --url:https://me.example --timestamp:http://timestamp.digicert.com
retrokit msix app.exe --name:MyCompany.MyApp --display:"My App" --version:1.2.0.0 \
  --icon:icon.png --files:data --key:key.pem --cert:cert.pem --chain:chain.pem \
  --timestamp:http://timestamp.digicert.com                # app.msix, the program inside signed too
```

The time stamp keeps the signature good after the certificate expires;
use your authority's server. The MSIX's publisher is your certificate's
subject (read from it); for the **Microsoft Store**, take the package
name, publisher and publisher name Partner Center gives the app (`--name`,
and a certificate whose subject is that publisher, or let the Store sign
it: upload it as it is). `--capability:internetClient` (and webcam,
microphone...) adds what the app uses; `--arch` is read from the program.

**To install it yourself**, Windows must trust the certificate: with a
test certificate (no `--key`: one made in `~/.retro/windows`), as an
administrator, `Import-Certificate -FilePath dev-cert.der
-CertStoreLocation Cert:\LocalMachine\TrustedPeople`, then open the .msix
or `Add-AppxPackage app.msix`.

**The release on GitHub signs its Windows programs** when the
repository's secrets hold a certificate: `WINDOWS_KEY_PEM`,
`WINDOWS_CERT_PEM` and `WINDOWS_CHAIN_PEM` (the three files above, pasted
whole), and the variable `WINDOWS_TIMESTAMP` the authority's time server
(DigiCert's when there is none). Without them its programs are not signed.

### Windows: an antivirus says the program is a virus

Some antivirus programs call a program written in Nim a virus (a
"backdoor", "Trojan" or a name of a known tool) when it is not: Nim is used
for malware too, and their rules match how any Nim program is built, not
what it does. A build from this repository with MinGW or zig, and the
release's own programs, can be called so. What helps, from the most:

- **Sign it.** A program signed with a code signing certificate (above)
  is trusted by Windows' SmartScreen and by most antivirus programs; an
  unsigned one from the internet is looked at hardest.
- **Report it as a false positive** to the antivirus that named it (each
  has a page for it; Microsoft Defender's is
  https://www.microsoft.com/wdsi/filesubmission), with the program and
  where it comes from. A signature is updated for everyone in a day or
  two.
- **See what the others say:** https://www.virustotal.com scans a program
  with some 70 of them; one or two names among many clean ones is a false
  positive.
- **Build it yourself** from the source, and allow that folder in the
  antivirus, if it still blocks it.

**What the kit does about it** (0.96.1): an antivirus judges a program by
how it calls Windows, before it ever runs it, and a Nim program used to
look like a loader that hides what it calls -- every Windows function
looked up by name as it starts (Nim's `dynlib`: LoadLibrary and
GetProcAddress), its import table nearly empty. Now:

- **Windows' functions are in the program's import table**, called through
  it as a C program calls them: the kit declares them with `winapi:
  "user32"` (`uirelays/drivers/winimport`), not `dynlib` -- Retro
  Navigator's import table went from 21 functions to 246, and what it looks
  up by name from 260 to Nim's own library's few (its files, threads and
  clock). On 32-bit Windows they stay `dynlib`.
- **Nothing that takes a thread or logs keys**: a window that stops
  answering is told without holding its thread still to read its stack
  (SuspendThread, GetThreadContext, ReadProcessMemory: `-d:retroHangStacks`,
  or `RETRO_HANG_STACKS=1 nimble exe`, when you want the procs it was in);
  Esc during a drag is read with GetKeyState, not GetAsyncKeyState.
- **Nothing after the program's end**: `nimble exe` with MinGW strips it
  and adds no table of its procs (only with `RETRO_HANG_STACKS=1`).
- **Checked on every build of the CI and the release**:
  `python3 tools/winimports.py --check app.exe` fails when a program looks
  up Windows by name, names one of those calls, or carries data after its
  end (`python3 tools/winimports.py app.exe` lists its import table).

Your own declarations of Windows functions: `winapi: "kernel32"` in place
of `dynlib: "kernel32"` (`import retroui/uirelays/drivers/winimport`), and
for a function only newer Windows has, LoadLibrary and GetProcAddress where
you use it, as before.

### macOS: an app signed, notarized, stapled

```sh
nim c -d:release app.nim                                   # on a Mac (or give a program built there)
retrokit mac app --name:"My App" --id:com.me.myapp --version:1.2 --icon:icon.png   # signed ad hoc
retrokit mac app.nim --universal ...                      # built here for Apple silicon and Intel
```

That `.app` (and its `.zip`) runs on the Mac that made it and on Apple
silicon anywhere; one downloaded from the web asks once (right click,
Open). For people to open it without asking, sign it with your **Developer
ID** and have Apple notarize it, on a Mac:

```sh
xcrun notarytool store-credentials myprofile --apple-id me@example.com --team-id TEAMID1234
retrokit mac app --name:"My App" --id:com.me.myapp \
  --sign:"Developer ID Application: Sultan Al Isaiee (TEAMID1234)" --notarize:myprofile
```

It is signed with the hardened runtime and a secure time stamp, sent to
Apple, waited for, and the ticket stapled to it; the zip beside it is what
you put on your site. `--entitlements:app.entitlements` adds what the app
needs (the camera's and the microphone's usage texts are in its
Info.plist already).

### Linux: .deb, .rpm, PKGBUILD, and install.sh

```sh
retrokit linux notes.nim --appimage --name:"Notes" --version:1.2 --icon:notes.png     # built for older systems, then packed
retrokit linux build/linux/notes --name:"Notes" --version:1.2 --icon:notes.png \
  --summary:"Notes in the manner of 1995" --maintainer:"Me <me@example.com>" --license:MIT \
  --depends:libwebkit2gtk-4.1-0 --opens:text/plain,.rnote
```

(`--files:DIR`, 0.99.59: the files the app brings, in /usr/share/notes/files -- `mapAsset`, `retroui/mapfile` --;
`--opens`, for `retrokit msix` and `retrokit mac` too: the kinds of file the app opens, its own endings told to
the system with it; `openedFiles()`, `retroui/shell`, has what it was opened with) writes, in `build/linux/linux` (`-o:DIR`), made here with nothing else
installed:

- `notes_1.2_amd64.deb` -- Debian, Ubuntu, Mint (`sudo apt install ./notes_1.2_amd64.deb`)
- `notes-1.2-1.x86_64.rpm` -- Fedora, openSUSE, RHEL (`sudo dnf install ./notes-1.2-1.x86_64.rpm`)
- `notes-1.2-x86_64.tar.gz` with `install.sh`: the app for the user alone,
  in ~/.local, no administrator (so its updates can replace it);
  `sh install.sh --uninstall` takes it away
- `PKGBUILD` -- Arch (`makepkg -si` beside the .tar.gz)
- with `--appimage` (0.99.62) `Notes-1.2-x86_64.AppImage` (0.99.63: its version in the name, as the others'): one file that
  runs anywhere, its menu entry, icon and `--files` in it (appimagetool is fetched once, into ~/.cache/retro-appimage)

What Nim and the C compiler leave behind is kept in `~/.cache/retro-linux` for the next build, not beside the packages.

**Which computers it starts on** is the compiler's doing. One of a new system makes programs for that system's glibc, and Ubuntu
26.04's (GitHub's ubuntu-latest) for processors since 2013 (x86-64-v3): on an older one they stop as they start, and nobody sees it where they were
built. `retrokit linux` reads the program (`retroui/elfneeds`) and says so -- in GitHub Actions as a warning on the run's page --: a
glibc newer than 2.35, any x86-64 level. Given `APP.nim` it builds it itself (0.99.62), for glibc 2.31 (`RETRO_GLIBC`) and every x86-64, or
`--arch:aarch64`, with zig's clang: `pip install ziglang`. By hand: `nim c --cc:clang --clang.exe:tools/zigcc.sh --clang.linkerexe:tools/zigcc.sh app.nim`.
The .deb names the glibc it needs, so an older system refuses it.

The packages put the program at /usr/bin/notes, its menu entry and its
icon where the desktop finds them. An app can also install itself for the
user, on Windows, Linux and macOS, with no package at all: `retroui/install`
(docs/system.md).

### Android, iOS, the web

Google Play: `retroapk --aab` (above, "For Google Play"). The App Store:
`retroios --ipa` (above). The web: `retrokit web` (above).

**The page's safety**: `index.html` carries a Content Security Policy -- the
page's own scripts alone (no inline script, no `eval`), WebAssembly
compiled, no plugin; pictures, sounds, videos, frames and fetches from
anywhere -- and each script and `.wasm` its SHA-256 (`integrity`): a copy
changed by a server or a cache on the way is refused. A page whose
`--html` or `--head` has a script of its own: `--no-csp`. A server's own
`Content-Security-Policy` header is stricter still, if you want one.

**Smaller**: the function names are left out of `app.wasm` (`--debug` keeps
them); `wasm-opt` (Binaryen) is used when it is on the PATH;
`--size-report` lists what takes the room, by module, before they are left
out.

**Outside the browser**: `retrokit web tool.nim --wasi` makes
`build/wasi/app.wasm`, a WASI program -- `wasmtime run --dir=. app.wasm`,
`wasmer run --dir=. app.wasm`, `iwasm --dir=. app.wasm`, or Node's
`node:wasi` --, its files through the folders the runtime gives it, no
window. `retrokit web app.nim --player` makes `build/player/app.wasm` for
the Retro Player (`retrokit play build/player/app.wasm`): the app in the
Player's window, its folder read-only at `/app` (an `app` folder beside the
.wasm, else its own), a home of its own in the Player's data folder. The
Player is released with the apps, for every system and Android.

**Live on GitHub Pages**: `.github/workflows/pages.yml` builds the kit's site when main is
pushed (or by hand: Actions > Pages > Run workflow) and puts it on the repository's Pages site
-- https://foxoman.github.io/retroui/: `sh tools/site.sh` makes the site's app
(`examples/site.nim`) with its pages as its files (`--files`, read as they are opened:
`--lazy-files`), its own words under it for search engines (`--html:docs/pages/site.html`,
`--head:docs/pages/site-head.html`), and Retro Atelier and the Control Gallery in `atelier/`
and `gallery/` beside it. Once, in the repository:
Settings > Pages > Build and deployment > Source: GitHub Actions. An app of your own goes
the same way: `retrokit web` (or `retroweb`) into a folder, that folder uploaded with
`actions/upload-pages-artifact` and `actions/deploy-pages`.

### Updates inside the app

For an app shipped outside the stores (an AppImage, a Windows program, a
page): `retroui/update` takes your releases by itself, signed by you.

```sh
retrokit update-key                  # once: update-key.secret, and the public key for the app
```

Keep `update-key.secret` out of the repository (`.gitignore` has
`*.secret`); in CI give it as a secret, `RETRO_UPDATE_KEY` (the key itself).
Put the public key in the app (`checkForUpdate(url, updateKey, version)`).
For each release, beside its files, write `update.json`:

```json
{ "version": "1.3.0", "notes": "Faster search.",
  "files": { "linux-x86_64": { "url": "https://example.com/notes/Notes-1.3.0.AppImage" },
             "windows-x86_64": { "url": "https://example.com/notes/Notes-1.3.0.exe" } } }
```

```sh
retrokit update-sign update.json     # each file's size, SHA-256 and pieces filled in; update.json.sig
```

and publish `update.json`, `update.json.sig` and the files where the app
looks. The pieces let an app download only what changed since the version
it has (HTTP ranges: GitHub's releases give them). The systems' names: `linux-x86_64`, `linux-arm64`, `windows-x86_64`,
`windows-arm64`, `macos-arm64`, `macos-x86_64`, `android-arm64`, `web`.

### Verified

APKs: built without the NDK on Linux for arm64-v8a and x86_64, with
clang 18 + lld and with zig 0.17; each `libmain.so` checked
(its machine, the libraries it needs, no symbol outside Android's system
libraries, 16 KB page alignment) and each APK verified with `apksigner` and
`aapt`. Built with the NDK's compiler before, and run on an Android tablet.
App Bundles: `bundletool validate`, `bundletool build-apks` (the APK's
manifest and resources as aapt2 makes them), `jarsigner -verify`.
Windows programs and MSIX packages: `osslsigncode verify` (the
Authenticode digest, the MSIX's four digests, the time stamp of an
authority made with OpenSSL); on GitHub, Windows' own
`Get-AuthenticodeSignature`, `signtool verify` and `makeappx`, and the
MSIX installed and removed. macOS apps signed ad hoc: `rcodesign verify`,
the sealed resources the same as `rcodesign`'s to the byte; on GitHub,
`codesign --verify --deep --strict` and the app run. Windows and macOS find
their compilers in the places above and follow the same steps (a `.cmd`
wrapper on Windows); the NDK download for them follows Google's packages
(zip, .dmg). iOS: compiled and linked against the iOS SDK; the Simulator
runs the live check on GitHub; the device steps are Apple's standard ones.
Not yet tried: an upload to Google Play, to Partner Center, to App Store
Connect; Apple's notarization from `retrokit mac` (its steps are Apple's
own commands).

## The GPU's API (0.99.5; Direct3D and WebGPU 0.99.6)

The GPU renderer draws with each system's own API, the newest first, each checked on its first
frame and passed over without a word when it cannot start or draws it wrong -- then the CPU:

| System | Tried, in order |
|---|---|
| Android, Linux on X11 | Vulkan (1.1 and up), OpenGL ES 3 / 2 (OpenGL on a desktop) |
| Linux on Wayland, the screen driver | Vulkan, OpenGL (ES) -- both drawn off the screen, what changed read into the driver's buffers (0.99.7: Vulkan) |
| macOS, iOS | Metal (macOS 10.15, iOS 13), OpenGL (ES) |
| Windows 10, 11 | Direct3D 12, Direct3D 11 (feature level 10.0 and up), OpenGL (ANGLE beside the app; Vulkan when asked) |
| The web | WebGPU (where the GPU renderer draws: a real GPU, `?gpu=1`), WebGL 2 |

`gpuDescription()` says which draws and why the ones before it did not. To choose:

| In code | In the environment | At build time |
|---|---|---|
| `setGpuApis([gaVulkan, gaGl])` (`import retroui/gpubackend`) | `RETRO_GPU_API=vulkan` (that one alone, then the CPU; `vulkan,gl` for both) | `-d:useVulkan` (first; Metal not compiled in on Apple's systems) |
| `setGpuApis([gaMetal, gaGl])` | `RETRO_GPU_API=metal` | `-d:useMetal` |
| `setGpuApis([gaD3D12, gaD3D11, gaGl])` | `RETRO_GPU_API=d3d12` | `-d:useD3D12` (Windows, 0.99.6) |
| `setGpuApis([gaD3D11, gaGl])` | `RETRO_GPU_API=d3d11` | `-d:useD3D11` (Windows, 0.99.6) |
| `setGpuApis([gaWebGpu, gaGl])` | a page's `?webgpu=0`, `Retro.boot({ webgpu: false })`: WebGL 2 alone | (the web, 0.99.6) |
| `setGpuApis([gaGl])` | `RETRO_GPU_API=gl` | `-d:useOpenGl` (no other backend compiled in) |

An app with OpenGL shaders of its own (`gpuCompileProgram`) asks for OpenGL; the 3D view's and
the photo filters' GPU paths are OpenGL's too, the CPU's where another API draws. What a backend
makes ahead -- Vulkan's pipelines, Metal's binary archive, Direct3D's compiled shaders -- is kept
in the app's cache folder (`gpu`), named by the driver and the kit's version: a new driver or kit
makes it again.

Vulkan on a window (0.99.12) draws the frame straight into the window's images, upright, where
the surface lets them be drawn into -- no image of the frame's own, no copy of it put on the
screen; `RETRO_VULKAN_DIRECT=0` draws it through its own image as before. On Android,
`setVulkanVideo()` (or `RETRO_VULKAN_VIDEO=1`) keeps Vulkan with a video drawn as the kit's
texture (docs/tv.md); without it a video there makes the frames OpenGL's.

Direct3D needs nothing installed: d3d12, d3d11, dxgi and d3dcompiler_47 are in every Windows 10
and 11, linked as the kit links Windows' other functions ("Windows: an antivirus says the
program is a virus"). WARP,
Windows' own Direct3D on the processor, is passed over as a software renderer (`RETRO_GPU=1`
draws with it all the same); a see-through window stays the CPU's. On Linux and the BSDs the GPU is
tried only where /dev/dri has a render node (0.99.38): a card alone -- a virtual machine's
display, a server's, the firmware's frame buffer -- has no GPU behind it, and the software
renderers (llvmpipe, lavapipe: some 80 MB loaded) draw slower than the CPU (`RETRO_GPU=1` tries
them all the same). (0.99.60) A card that starts and draws right can still be slower than the
processor -- a driver that is a program after all, a screen sent over the network: when 90 frames
running come later than 2.4 refreshes, most of it spent in showing them, the processor draws 45
frames, and the faster of the two draws from then on (`retroui/pacewatch`; noted beside the crash guard's
file, so the next 24 starts begin with it, then the card is tried again). `RETRO_GPU_WATCH=0` leaves it out.
`RETRO_D3D_DEBUG=1` makes the
device with Direct3D's debug layer -- Settings > System > Optional features > Graphics Tools --
and writes what it says on stderr. Built on Linux with MinGW, a Windows program's Direct3D can be
tried under Wine (vkd3d draws Direct3D 12 with Vulkan, wined3d 11 with OpenGL): AGENTS.md says
how.

(0.99.33) Direct3D's shaders are compiled the first time on a thread of their own, from the
app's start while its window is made, and kept in the app's cache folder; one that Windows'
compiler has not finished in 15 seconds passes Direct3D over for the next API, and the next starts
of that version skip it at once (`d3d-stuck.txt` in the cache). The hang watcher writes in the
fault log where a start sat for 30 seconds. `tests/test_hlslcompile.nim` compiles every shader with
Windows' compiler -- the Windows runner runs it. (0.99.34) Each compile runs in a helper process --
the app's own program started with `--retro-d3d-compile` -- stopped past 15 seconds: a compiler
that never ends holds the helper, not the app. A DLL's build compiles on its thread as before.
Metal's libraries are compiled ahead as the app starts, and OpenGL's effect programs where the
driver compiles in parallel (`RETRO_GL_AHEAD=0` turns that off).

(0.99.37, Dolphin's and Cruise's ideas) The kit's Direct3D shaders come compiled when the kit was
made (`src/retroui/d3dbuilt.nim`, shader model 5): a Windows app's first start compiles none of
them, Windows' compiler not loaded at all; a level 10 device's model 4 and an app's effects are
compiled as above (`RETRO_D3D_BUILT=0`: all of them). A pass whose pipeline is not made yet at a first
start (no pipeline cache) -- the frosted glass's, a blur's, the rows moved -- is not waited for: on Vulkan it is made on a thread of
its own, on OpenGL by the driver's threads where it has them, and that frame draws it the other
way (the glass from the frame read back, the rows drawn again); a frame follows by itself once it
came (`setGpuPassesWait(true)`: waited for, as before). What a frame may ask for and has not yet --
the passes' pipelines in each blend -- is made while nothing moves, one at a time, on Vulkan
(0.99.7), OpenGL, Direct3D 12 and Metal, then kept on the disk.

The shaders are written once, in `src/retroui/shaders` (GLSL 4.50); a change to one is made
into every language by `python3 tools/shaders.py` (`src/retroui/shaders/vulkan`: Vulkan's alone,
SPIR-V only), which needs glslangValidator and
spirv-val (`apt install glslang-tools spirv-tools`), spirv-cross (`apt install spirv-cross`)
and naga (`cargo install naga-cli`). An app never needs them: `src/retroui/gpushaders.nim` is
in the repository. Then (0.99.37) `python3 tools/shaders.py --dxbc` compiles the HLSL to DXBC
once, into `src/retroui/d3dbuilt.nim` -- on Windows with its own compiler, elsewhere under Wine
(`apt install wine64 mingw-w64`; Wine's compiler is vkd3d-shader's) --: a Windows app's first
start compiles none of the kit's shaders (`--check` fails until it is made again after a
shader changed; a shader it was not made from is compiled on the device, as before). (0.99.38)
Each blob is written as pieces joined once by the compiler, not one long `&`: check the file
as Windows compiles it, `ulimit -s 1024; nim check --os:windows src/retroui/d3dbuilt.nim`
(Windows' 1 MB stack -- 0.99.37's chains crashed Nim there, docs/nim-bugs.md 12).

An app's own shader (0.99.34): `python3 tools/shaders.py --effect my.frag` (the same tools) makes
`myfx.nim` beside it -- its code for every API in it, so the app builds without them; keep the
`.frag` and the `.nim` together, and make the `.nim` again when the `.frag` changes
(`tools/shaders.py --check` checks examples/effects).

### Measuring on your devices

The busy scenes of `tools/bench.nim` with each API in turn, what drew each and what it was
given a frame (docs/benchmarks.md, "On the GPU"):

```sh
# a Linux desktop with a graphics card, on its screen (not Xvfb: $DISPLAY set)
python3 tools/bench.py --gpu vulkan,gl --runs 3
# a Mac
python3 tools/bench.py --gpu metal,gl --runs 3
# Windows (Direct3D 12 and 11: 0.99.6)
python tools/bench.py --gpu d3d12,d3d11,gl,vulkan --runs 3
# an Android phone or tablet (USB debugging on; ANDROID_SERIAL=... when two are plugged in)
python3 tools/benchdevice.py android --gpu vulkan,gl --abi:arm64-v8a
```

Against another commit, each scene held to its budget too (0.99.37: `BUDGETS` in
`tools/bench.py`, each system's -- a frame's processor time, the most memory, allocations a
frame --; a scene over its own, or one that gives no numbers, fails as a scene 10% worse does):

```sh
python3 tools/bench.py --compare v0.99.36 --runs 3 --check
```

And the device check, its posters drawn with OpenGL ES and then with Vulkan (C6), on a phone
or a tablet -- a Mali's and an Adreno's are the ones to see:

(The command-line tools' sources are `src/retroapk.nim`, `src/retroios.nim` and `src/retrokit.nim`
-- `nimble install` makes them `retroapk`, `retroios`, `retrokit`; `tools/` holds the kit's own
scripts: checks, benchmarks, the guide's pictures.)

```sh
nim c -d:release -o:build/retroapk src/retroapk.nim
build/retroapk tests/android/devicecheck.nim --debuggable --abi:arm64-v8a -o:build/devicecheck.apk
sh tests/android/devicecheck.sh build/devicecheck.apk live/tablet
```

(0.99.43) It reads a page with no window (`webRead`, W1) on a thread of its own as it starts, and
asks the keyboard again at 10 s when none has connected (B1: 30 s in all). `ONLY=reader sh tests/android/devicecheck.sh ...` does
one phase (`posters`, `reader`, `first`).

(0.99.23) It ends with what only a real GPU shows: an ETC2 picture drawn as its blocks where the
GPU reads them -- Vulkan's `textureCompressionETC2` on a phone not seen before -- against the
pixels the kit's decoder gives ("PASS ETC2: ... the GPU as its blocks"), and whether the
rectangles went as records or as corners. The posters' A2 lines are the scrolled page on that
GPU.

(0.99.27) 0.99.26's switches tried each way on the one device, the APK as above:

```sh
sh tests/android/devicecheck.sh build/devicecheck.apk live/tablet ab
```

-- its list dragged by the script (twelve strokes of `adb shell input swipe`) four ways, by OpenGL
ES and by Vulkan: frames paced to the display's beat or not, the scroll's lead from the system's
times of the finger or 0.97's; each way's input to the screen and to the glass in results.txt
("INFO gl: ab paced, ..."). Then six starts, Vulkan's early device off and on in turn, each first
frame's time ("INFO first frame: ... RETRO_GPU_EARLY=0"). (0.99.28) Six ways: as 0.99.27, not
paced, 0.97's lead, unbuffered touch, the late start, both -- and a line of what the low-latency
parts did ("INFO low latency: touch unbuffered, the app's thread at priority -8, ..."). On a Linux PC with a graphics card the live check says the same, and with
`RETRO_DMABUF_VIDEO=1` how many of its video's pictures were read from VA-API's dma-bufs in place
(`gstreamer1.0-vaapi` or `gstreamer1.0-plugins-bad`'s `va` decoders installed):

```sh
nim c -d:release -o:build/livecheck tests/live/livecheck.nim
RETRO_LIVE_ONLY=video,etc2 RETRO_GPU_API=vulkan RETRO_LIVE_OUT=live build/livecheck
RETRO_LIVE_ONLY=video,etc2 RETRO_GPU_API=gl RETRO_DMABUF_VIDEO=1 RETRO_LIVE_OUT=live build/livecheck
```

The stream check (0.99.7): retro_exoplayer playing a film whose sound is AC-3 -- its sound listed,
FFmpeg's decoders loaded --, what it waits for while nothing shows, a stream that never answers
stopped at its time out. FFmpeg's library first (`packages/retro_exoplayer/ffmpeg/build-ffmpeg.sh`,
`ABIS=arm64-v8a` for a phone), ffmpeg on the computer to make the film:

```sh
build/retroapk tests/android/streamcheck.nim --debuggable --abi:arm64-v8a --java:FFOUT \
  --nim:--path:packages/retro_exoplayer/src -o:build/streamcheck.apk
sh tests/android/streamcheck.sh build/streamcheck.apk live/stream
```

(0.99.19) A command these scripts give `run-as`'s shell is quoted twice --
`adb shell "run-as $pkg sh -c '...'"` --: adb joins its words, and quotes of the script's own
alone leave the device `sh -c rm`. In the systems workflow each check has 20 minutes
(`tests/android/emulator.sh`); 0.99.31: after each the emulator is asked if it still answers, and
one that froze ends the run with one line. A switch of a check's own given with `am start --es`
is named RETRO_ (`RETRO_DEVICECHECK_ONLY=posters`, `ab`, `first`): the activity copies those
alone. In the emulator the device check puts a web page under the drawing while it resizes the
window, not a video (`RETRO_DEVICECHECK_VIDEO=0`): the emulator's decoder, on the host, froze it
there.

The Java check (0.99.16): the app's cache folder, a sound and a buzz asked in a frame, the Java
garbage of the polls an app asks every frame (ART's own count, beside frames asking nothing),
`notifyAt` with the app's process killed -- its notification looked for at its time --, and
(0.99.42) a picture and a text put in the phone's Pictures and Download (`copyToShared`: on
Android 10 and later through the media store, no permission asked). About three
minutes; on a phone the same (the script installs it with its permissions granted, `adb install
-g`: on Android 13 and later its notification needs POST_NOTIFICATIONS):

```sh
build/retroapk tests/android/javacheck.nim --debuggable --abi:arm64-v8a -o:build/javacheck.apk
sh tests/android/javacheck.sh build/javacheck.apk live/java
```

On real phones and tablets (0.99.17) it runs as a Game Loop test in Firebase Test Lab, after the
device check (`devices.yml`, the same key and devices): built with `--game-loop`, its lines
written to the file Test Lab gives it and brought back (`tools/ftlresults.py java STATUS
javacheck`); it ends by itself, so the notification with the app closed is said as INFO there.

Examples at rest (0.99.16, 0.99.17): `tools/restallocs.sh` builds each example named with
`-d:nimAllocStats` and counts 120 frames at rest; `NAME@CONTROL` clicks CONTROL first (a page of
it; a space in its name written `_`); an app in a folder of its own by its name (`appfont`,
0.99.19), each run in a home of its own:

```sh
xvfb-run -a -s "-screen 0 1280x800x24" sh tools/restallocs.sh ledger podcast@Queue grow@See_my_plan
```

Where an example allocates at rest (0.99.19): build it with `--debugger:native` and preload a
`malloc` that keeps each call's stack once the app has settled (`backtrace`, `dladdr`), then
`addr2line -i` the app's addresses: the line of the app's own code under the allocator is the
place (0.99.20: keep only the program's main thread -- a WebKit or a Vulkan driver's threads
allocate too --, `initial-exec` for the preload's thread-local flag, and build with `--opt:none`
for lines that are exact; a line inside a template names the template's line). A page drawn in the app's frame (`webView(inFrame = true)`) is checked by the live check's
"frame" page (WebKitGTK, a press given to it; `RETRO_LIVE_ONLY=web,frame`; on Android 8 and
later, its copies drawn -- in the systems workflow's emulators).

An app's pictures as ETC2 (0.99.22): `tools/etc2pack.nim` writes each picture named as a KTX file
beside it (`--alpha` keeps its alpha, `--opaque` drops it; by itself it looks), saying its size and
how far it is from the picture in dB; `loadPicture` reads the file as it is, the GPU keeping its
blocks:

```sh
nim r -d:release tools/etc2pack.nim --alpha assets/icon.png assets/sprites.png
```

The API's checks (0.99.20; the docs step of CI runs the first two):

```sh
python3 tools/exportdocs.py      # every exported routine has a ## doc comment under its signature
python3 tools/skillnames.py      # every call the skill's code shows is one the kit exports (and SKILL.md's references there, 0.99.40)
python3 tools/apicheck.py check  # what the last release exported is still there; no name spelled two ways
python3 tools/apihtml.py site/api   # the API reference: a page a module and an index (pages.yml)
```

An app's memory from a script (0.99.18): `memory:FILE` writes `memoryReport` and every line of
`memoryFacts` -- what the kit holds by part, its fonts by face, the GPU's textures -- once the
steps before it are done:

```sh
RETRO_SCRIPT="wait:3;memory:at-rest.txt;quit" xvfb-run -a ./hello
```

A running app says it over its port (0.99.61): `RETRO_DRIVE=7000 ./hello &`, then `retrokit drive 7000 memory`, `report`,
`frames 60`. A space at a step's end is `\ `: `type:two words\ `.

No dialog open at rest (0.99.23): `nodialog` fails, naming it, when a dialog or a sheet is open --
an app's dialog once opened at every start, which no other step saw; `tools/restallocs.sh` holds
its examples to it:

```sh
RETRO_SCRIPT="wait:3;frames:5;nodialog;quit" xvfb-run -a ./hello
```

A report from a phone of the app's own frames (0.99.7): `startFrameReport()` as it starts,
`profPage = "..."` as its pages change, `frameReportText()` into its own report -- each page's
frames at rest, with a finger down and gliding, and the slowest with their spans.

On a Mac, the Metal backend's own tests, under Metal's debug layer:

```sh
for t in test_golden test_gpuscroll test_gpubudget test_under test_canvasgpu test_gpubackends; do
  RETRO_TEST_GPU_API=metal MTL_DEBUG_LAYER=1 MTL_DEBUG_LAYER_ERROR_MODE=assert \
    nim c -r --hints:off tests/$t.nim || break
done
```

On Windows, Direct3D 12's and 11's, under their debug layer (Graphics Tools installed: what it
says is on stderr, "D3D12 ERROR: ..." -- CI fails on one), the window read back from the screen
last:

```sh
for api in d3d12 d3d11; do
  for t in test_golden test_gpuscroll test_gpubudget test_under test_canvasgpu test_gpubackends test_gpuwindow; do
    RETRO_TEST_GPU_API=$api RETRO_D3D_DEBUG=1 nim c -r --hints:off tests/$t.nim || break
  done
done
```

On Linux, Vulkan on the Wayland driver and the screen driver (0.99.7: weston, headless):

```sh
sh tests/wayland/vkcheck.sh build/vkcheck
```

## A model of your own, against onnxruntime

`retroui/nnet` runs ONNX models in Nim. Before an app uses a model the
store does not offer, check that the runner gives what onnxruntime does
(and how long it takes here):

```sh
pip install numpy onnxruntime
python3 tools/netcheck.py model.onnx /tmp/check 518 518    # its first input: (1, 3, 518, 518)
nim r -d:release tools/netcheck.nim model.onnx /tmp/check --times
```

Each output's largest value and how far the runner is from onnxruntime;
`--times` adds each operation's time. An operation the runner does not
have stops it with that operation's name. The models the store offers
were checked this way: Depth Anything V2 Small, both U-2-Nets, PP-OCRv3's
detector and reader.

## Every RETRO_ setting

An app built with the kit reads these from its environment when it starts
(none is needed: each has a default). On Android an app has no
environment of its own: `adb shell am start -n PACKAGE/org.retro.RetroActivity
--es RETRO_DRIVE 7000` gives it the settings its start names -- every one to an
APK made with `--debuggable`; without it, since any app may start another's
activity, only those of its look (`RETRO_THEME`, `LOOK`, `SCALE`, `ZOOM`,
`TEXT`, `LANG`, `CONTROLS`, `TOUCH`, `FRAME`, `CAPTION`, `STATS`,
`SYSTEM_DARK`, `SYSTEM_CONTRAST`; 0.95).

From the app's own code (0.99.7): `import retroui/switches` -- each switch the kit reads as it
runs has a proc there (`setDriver("wayland")`, `setVulkanMailbox()`, `setGpuKeep(false)`,
`setPseudoText()`, `setWorkerThreads(4)` ...), or one of its own elsewhere (`setGpuMode`,
`setGpuApis`, `setUiScale` ...); `retroSwitches` lists them all with when each is read -- the
driver, the look and the theme as the window opens (set them before `startApp`), the GPU's as it
starts.

**The window and the look**

| Setting | What it does |
|---|---|
| `RETRO_DRIVER=x11`, `wayland`, `kms`, `fb`, `term` | the driver on Linux and BSD (else the one there is; `term`, 0.99.34: in the terminal) |
| `RETRO_TERM=kitty` / `cells` | (0.99.34) the terminal driver's way: pictures or half-block cells (else the terminal says: KITTY_WINDOW_ID, TERM, TERM_PROGRAM; `setTerminalWay`) |
| `RETRO_TERM_SCALE=4` | (0.99.34) the terminal driver's cells: the app's pixels a cell's width (1-16; `setTerminalScale`) |
| `RETRO_TERM_EDITS=0` | (0.99.35) the terminal driver sends kitty each frame whole, not an edit of the part that changed (`setTerminalEdits(false)`) |
| `RETRO_FRAME=classic` / `unified` / `system` | the 3.1 frame the kit draws, the app's own bar in the title bar's place (0.99.47), or the system's |
| `RETRO_CAPTION=1` | the phone's title bar on a desktop (`setPhoneCaption`) |
| `RETRO_CEF_GPU=1` | (0.99.20, packages/retro_cef) Chromium draws with the GPU; else in software (`--disable-gpu`) |
| `RETRO_SIZE=420x840` | the window this many design pixels (to try layouts; `startApp`'s size) |
| `RETRO_SCALE=150` | everything this percent of its size, the window too (`setUiScale`) |
| `RETRO_TEST=1` | a test's run (`setTestMode`, 0.99.4): the window exactly `RETRO_SIZE`, the controls exactly `RETRO_SCALE`, nothing the user kept brought back |
| `RETRO_ZOOM=2` | whole driver pixels per design pixel (1-4; `setZoom`) |
| `RETRO_TOUCH=1`, `RETRO_CONTROLS=touch` / `desktop` / `auto` | a finger, finger-sized controls (a phone, a tablet); the controls' sizes only: `RETRO_TOUCH=1 RETRO_CONTROLS=auto` is a laptop with a touch screen, or a tablet in Classic (`setTouchScreen`, `setControlSizes`) |
| `RETRO_SCREEN_HZ=144` | (0.99.63) the screen taken for one of that rate: what moves comes that often on a computer (`wakeIn(16)` is one refresh) |
| `RETRO_SCROLL=ios` / `android` / `desktop` | scrolling as that system's: a flick's slowing, a pull past an end (`scrollFeel = platformScrollFeel(...)`, 0.99.4) |
| `RETRO_FINE_SCROLL=0` | (0.99.59) views that scroll moved by whole units of the layout, as before, not by the screen's own pixels (`setFineScroll`) |
| `RETRO_THEME=Dark` | a built-in theme; `light` or `dark`: the look's own colors (`ui.theme`) |
| `RETRO_LOOK=gloss` | a look: `classic`, `glass`, `gloss`, `harmony`, (0.99.44) `web` or (0.99.46) `lumen` (`uiLook`) |
| `RETRO_ACCENT=e89b3c` | (0.99.44) the Web look made from that one color (`useWebAccent`; `setAccentAtStart`); (0.99.46) the Lumen look's accent (`useLumenAccent`) |
| `RETRO_DESIGN=DESIGN.md` | (0.99.44) the Web look in a DESIGN.md's colors and corners -- awesome-design-md's (`useDesignMd`) |
| `RETRO_FOLD=book:600` | (0.99.44) a foldable's fold across the window: `book:X`, `tabletop:Y`, `flat:X`; `:20` after it a hinge's width (`foldState`, `simulateFold`; `setFoldAtStart`) |
| `RETRO_SOUND_STREAM=alsa`, `RETRO_ALSA_DEVICE=null` | (0.99.62) `openMicrophone` and `openSpeaker` through ALSA, not PulseAudio, and which of its devices: for tests, or a machine whose usual one is another |
| `RETRO_GLIBC=2.35`, `RETRO_ZIG=/opt/zig/zig`, `RETRO_ZIG_TARGET` | (0.99.62) what `retrokit linux APP.nim` and `tools/zigcc.sh` build for, and with which zig (2.31, the one on the PATH or Python's, when nothing is said) |
| `RETRO_APPIMAGE_DIR` | where appimagetool and its runtime are kept (`retrokit linux --appimage`; ~/.cache/retro-appimage) |
| `RETRO_KEYBOARD=300` | (0.99.61) an on-screen keyboard tried on any screen, that many logical pixels high, up while a text box has the focus: the page, the sheets, `keyboardUp` go by it (`simulateKeyboard`; `setKeyboardAtStart`) |
| `RETRO_FONT_LOOKUP=1` | (0.99.44) the desktop's font looked up as the app starts, not taken from the font cache (`setFontLookup`) |
| `RETRO_TEXT=sharp` / `sharp-bgr` | letters drawn in the screen's color strips (`setSubpixelText`) |
| `RETRO_WINDOW=1` | on a screen with no window manager (Termux:X11): the app as a window of its own size, on a desktop the kit draws |
| `RETRO_WINDOW_STATE=FILE` | where the window's place and size are kept (`retrokit run --watch`) |
| `RETRO_KEEP_STATE=FILE` | where the values `keep` names are kept between runs (`retrokit run --watch`, `retroui/keep`) |
| `RETRO_HOT_DIR=DIR` | where `retrokit run --hot` says which library to load into the running window, and hears whether it did (0.99.8, `retroui/hotreload`) |
| `RETRO_IC=0` | `retrokit run --watch` builds without Nim's incremental compiler (0.98) |
| `RETRO_GPU=cpu` / `gpu` / `auto` | drawing on the CPU or with OpenGL (`setGpuMode`) (0.99.3: OpenGL on every system with a GPU -- macOS, iOS, Wayland, the screen driver, SDL too; `gpuDescription()` says why it is the CPU) |
| `RETRO_GPU_WATCH=0` | (0.99.60) Linux, the BSDs: a graphics card whose frames keep coming late is not tried against the processor (`setGpuWatch(false)`) |
| `RETRO_FPS=1` | the frames' times over the app, at its top right (`showFrameTimes`; an Android app: `--es RETRO_FPS 1`, any APK; 0.99.3) |
| `RETRO_EDITOR="code -g {file}:{line}"` | (0.99.34) the editor the inspector's Ctrl+F12 opens a control's line in (`openInEditor`; else `VISUAL`, `EDITOR`, VS Code) |
| `RETRO_TEXT_WRITE=1` | (0.99.34) `matchesFrameText` writes the frame's text where it is kept instead of comparing |
| `RETRO_PRESSES=1` | the control that took the last press drawn over the app, where it was asked (`showPresses`, 0.99.4) |
| `RETRO_GOLDEN_WRITE=1` | `tests/test_golden.nim` makes the kept pictures again from the CPU's frames (0.99.3) |
| `RETRO_LIVE_GPU_NEED=1` | the live check fails where the GPU renderer does not draw (0.99.3) |
| `RETRO_GPU_KEEP=0` | the GPU keeps no pictures between frames (to compare) |
| `RETRO_VULKAN=0` | Vulkan left out: numbers on the GPU (`retroui/gpucompute`) the OpenGL ES way, or the CPU (0.99) |
| `RETRO_VULKAN_STAGED=1` | Vulkan's numbers sent through a staging buffer to the device's own memory on any device, as on a graphics card (tests, 0.99.1) |
| `RETRO_GPU_FRAMES=1` / `vulkan` / `d3d11` / `metal` | the CPU's frame shown through the GPU's API (`retroui/gpuframes` imported, 0.99.1) |
| `RETRO_GLES2=1` | an OpenGL ES 3 context's shaders compiled as GLSL ES 1.00, as before 0.99.1 |
| `RETRO_GL_AHEAD=0` | (0.99.34) OpenGL's effect programs not begun ahead at the start (where the driver compiles in parallel; `setGlAhead`) |
| `RETRO_GPU_API=vulkan` / `metal` / `d3d12` / `d3d11` / `gl` / `angle` | the GPU's API the renderer draws with, that one alone, then the CPU (`vulkan,gl`: in that order) -- `setGpuApis`, 0.99.5; `d3d12`, `d3d11` 0.99.6; `angle` (`drawWithAngle`) with `retroui/gpuframes` imported, 0.99.2; `vkgl` (0.99.2 to 0.99.5) asks for Vulkan |
| `RETRO_D3D_DEBUG=1` | Direct3D 12 and 11 made with their debug layer (Windows' Graphics Tools), what it says written on stderr ("D3D12 ERROR: ...") (0.99.6) |
| `RETRO_D3D_WARP=1` | Direct3D draws with WARP, Windows' own on the processor (a CI's machine; 0.99.6) |
| `RETRO_VULKAN_MAILBOX=1` | Vulkan's swapchains show the newest frame at the next refresh, none waited for (MAILBOX, where the surface has it; 0.99.2) |
| `RETRO_VULKAN_DIRECT=0` | Vulkan draws a window's frame into an image of its own, put on the window turned the right way up -- not straight into the window's images (`setVulkanDirect(false)`, 0.99.12) |
| `RETRO_VULKAN_UPRIGHT=1` | tests: Vulkan's frame off the screen drawn upright, as a window's image is drawn straight (0.99.12) |
| `RETRO_VULKAN_TURN=1` | tests: Vulkan's frame off the screen drawn turned -- 1 a quarter, 2 a half, 3 three quarters -- as a window's image turned is, and read back turned again (0.99.25) |
| `RETRO_VULKAN_PREROTATE=0` | Vulkan's window images upright where the screen is held other than its own way, the system turning each frame -- not drawn turned on them (Android's pre-rotation; `vulkanTurn()`; `setVulkanPreRotation(false)`, 0.99.25) |
| `RETRO_VULKAN_BLOCK_MB=4` | Vulkan's images and buffers made in blocks of that many MB of the device's memory, a piece of one each -- for a driver that limits how many allocations there are (off by default: each an allocation of its own; `setVulkanBlocks`, 0.99.26) |
| `RETRO_VULKAN_EARLY_PIPES=0` | Vulkan's render pass and first pipelines not made with the device, while the window is made -- with the first frame as before (0.99.35; `setVulkanEarlyPipes(false)`; `vulkanEarlyPipesMs()` how long they took) |
| `RETRO_VULKAN_TIMING=0` | Vulkan's frames not numbered for the system to say when each was on the glass (VK_GOOGLE_display_timing; `setVulkanTiming(false)`, 0.99.26) |
| `RETRO_GL_TIMING=0` | Android: OpenGL's frames not timed on the glass (EGL_ANDROID_get_frame_timestamps; `setGlTiming(false)`, 0.99.26) |
| `RETRO_GPU_EARLY=0` | the GPU's device (Vulkan's) made when the first frame is shown, not on a thread of its own as the app starts (`setGpuEarly(false)`, 0.99.26) |
| `RETRO_CPU_FIRST=0` | the first frame of an app drawn by the GPU drawn by the GPU too, not shown by the processor while the GPU starts (`setCpuFirst(false)`, 0.99.27, Linux's X11) |
| `RETRO_LOW_LATENCY=1` | the lowest lag without tearing: Android's finger frames begun just before the refresh, one frame queued for the screen at most -- Vulkan's FIFO_LATEST_READY, Direct3D 12's and (0.99.29) 11's waitable swapchain of one, two Metal drawables --, X11's compositor asked to step aside, (0.99.30) a web page's canvas `desynchronized` (`setLowLatency(true)`, 0.99.28) |
| `RETRO_GLASS_PACE=1` | where the system says when each frame was on the glass and the window's images queue (no FIFO_LATEST_READY: a Maleoon's three): a frame held a refresh when eight in a row each had another waiting, so one waits at most -- the report's "frames paced by the glass" (`setGlassPace(true)`; `0`: off even with `RETRO_LOW_LATENCY=1`; 0.99.45) |
| `RETRO_LEARN_LETTERS=0` | a phone, a tablet: the glyphs the pages had to make not kept for the next run, nor those of the last one made ahead (`setLearnLetters(false)`, 0.99.49) |
| `RETRO_LATE_START=1` | Android: while a finger is on the screen, frames begun just before the next refresh, the newest input in them (`setLateStart(true)`; `0`: off even with `RETRO_LOW_LATENCY=1`; 0.99.28) |
| `RETRO_UNBUFFERED_TOUCH=0` | Android: touches handed over once a refresh, batched, as before -- not each as it comes (`setUnbufferedTouch(false)`, 0.99.28) |
| `RETRO_PERF_HINTS=0` | Android: no performance hints, the app's thread at the priority Android gave it (`setPerfHints(false)`, 0.99.28) |
| `RETRO_TEARING=1` | a game's: frames shown at once, tearing -- Vulkan's IMMEDIATE, OpenGL's swap interval 0, Wayland's tearing control, Direct3D 11's and 12's ALLOW_TEARING (0.99.29) (`setTearing(true)`, 0.99.28) |
| `RETRO_FRONT_BUFFER=1` | Android: the window's surface made so it may be drawn straight on the screen's buffer -- `frontBufferInk(true)`; OpenGL ES's mutable surface, Vulkan's shared presentable image (0.99.29) (`setFrontBufferInk(true)`, 0.99.28) |
| `RETRO_FRAME_TIMELINES=0` | Android 13 on: the system's frame timelines not read with each vsync -- the late start by the next refresh, a finger's lead by the frames' own times, as 0.99.28 (`setFrameTimelines(false)`, 0.99.29) |
| `RETRO_HANG_WATCH=0` | Android: a frame's work that goes on three seconds without the loop taking events not written into the fault log (`setHangWatch(false)`, 0.99.29) |
| `RETRO_TOUCH_PREDICT=0` | content a finger drags led by the finger's speed as the frames took it (0.97's), not by its places and the system's times of them (`setTouchPrediction(false)`, 0.99.26) |
| `RETRO_FRAME_PACING=0` | Android: a frame for each move as it comes, not paced to the display's beat while something moves (`setFramePacing(false)`, 0.99.26); iOS (0.99.29): a timer, not the display's refresh (CADisplayLink) |
| `RETRO_MEMORY_PARTS=0` | memory's parts not sampled once a minute off the frame (the memory facts' "grows" line; `setMemoryParts(false)`, 0.99.26) |
| `RETRO_VULKAN_VIDEO=1` | Android: a video drawn as the kit's texture keeps Vulkan -- the decoder's pictures read in place, as `setVulkanVideo()` (0.99.12) |
| `RETRO_GPU_STRIPS=0` | A shape the GPU has not drawn before -- one that changes every frame: a Lottie's path, a chart's area -- sent as its whole mask, not by rows of four with only its edges' coverage sent (`setGpuStrips(false)`, 0.99.24; the same pixels either way) |
| `RETRO_GPU_COVER=0` | (0.99.36) everything the GPU is given drawn: not what a later opaque fill covers left out, a fill partly under one not cut to what shows, a big rounded shape's middle drawn by its shader (`setGpuCoverCut(false)`; the same pixels either way) |
| `RETRO_GPU_JOIN=0` | (0.99.36) each of the GPU's batches drawn where it came, none joined with an earlier one of its kind (`setGpuJoinBatches(false)`; the same pixels either way) |
| `RETRO_GPU_PATHS=0` | (0.99.36) a shape the GPU has not drawn before made a mask on the CPU, not covered by the GPU's shader from its edges (`setGpuPathCover(false)`; the same pixels to a level) |
| `RETRO_D3D_BUILT=0` | (0.99.37) Direct3D's shaders compiled on the device by Windows' own compiler, not taken as they were compiled when the kit was made (`setD3dBuiltShaders(false)`; `python3 tools/shaders.py --dxbc` makes them) |
| `RETRO_GL_PROGRAMS=0` | OpenGL's programs compiled at every start, not kept on the disk as the driver's binaries (`setGlPrograms(false)`, 0.99.24) |
| `RETRO_VULKAN_INCREMENTAL=0` | Vulkan shows each frame without telling the system what changed (VK_KHR_incremental_present, used where the device has it, not on Android since 0.99.59: `setVulkanIncremental(false)`, 0.99.24) |
| `RETRO_INSTANCING=0` | The GPU is sent each rectangle as its four corners (40 bytes each), not one record of 64 drawn as an instance -- OpenGL ES 3, OpenGL 3.3 and Vulkan do (`gpuDrawsInstances()`; `setInstancing(false)`, 0.99.23) |
| `RETRO_ETC2=0` | The GPU is sent an ETC2 picture's pixels decoded, not its blocks, also where it reads ETC2 (OpenGL ES 3, OpenGL 4.3, Vulkan's `textureCompressionETC2`; `gpuReadsEtc2()`; `setEtc2Textures(false)`, 0.99.22) |
| `RETRO_DMABUF_VIDEO=1` | Linux: a video in the window from a decoder that leaves its pictures in the GPU's memory (VA-API's) drawn from there by OpenGL ES through EGL, as `setDmabufVideo()` (0.99.22, opt in) |
| `RETRO_VULKAN_ALL=1` | Linux: Vulkan's loader loads every driver installed, not only the ones of the graphics cards in the machine (`/sys/class/drm`'s vendors; `setVulkanAllDrivers()`, 0.99.21). Setting `VK_LOADER_DRIVERS_SELECT`, `VK_DRIVER_FILES` or `VK_ICD_FILENAMES` yourself does the same |
| `RETRO_ANGLE_DIR=DIR` | where ANGLE's libEGL and libGLESv2 are, before the app's own folder (0.99.2) |
| `RETRO_ANGLE=0` | Windows, macOS: an app with ANGLE beside it drawn with the system's OpenGL (or the CPU) all the same (0.99.2) |
| `RETRO_TEST_GPU_API=vulkan` / `metal` / `d3d12` / `d3d11` | tests: a test's GPU frames drawn by that backend, off the screen (0.99.5; Direct3D 0.99.6 -- a page's `?testgpu=webgpu` for WebGPU's) |
| `RETRO_GAMEINPUT=1` | Windows: a controller XInput does not see read through GameInput (0.99.1) |
| `RETRO_SURFACE=0` | no memory shared with the screen (MIT-SHM, the DIB section): the frame copied |
| `RETRO_MAC_IOSURFACE=1` | (0.99.37, macOS, opt in) the processor's frame shown from two IOSurfaces a layer over the window holds, what changed copied in -- not drawn by `drawRect:` (the main window, not a clear one; test_macreal checks it on the screen) |
| `RETRO_SYSTEM_DARK=1` / `0` | the system said to be dark (or light) on any system: `systemDarkMode`, `systemColors` (tests, screenshots; `pretendSystemDark`) |
| `RETRO_3D_GPU=0` | the 3D view drawn on the CPU |
| `RETRO_KMS_CARD`, `RETRO_KMS_MODE`, `RETRO_FBDEV` | the screen driver's card, mode, framebuffer |
| `RETRO_FB_GRAB=0` | the screen driver leaves the input devices to others too |
| `RETRO_FB_INPUT=/dev/input/event3,...` | the screen driver's input devices (else all it finds) |
| `RETRO_FB_FILE=FILE` | the screen driver draws into a file (tests) |
| `RETRO_FONTS=FOLDER` | the faces a build with fewer fonts (`-d:retroFonts`) left out, read from there |
| `RETRO_FONT=system` / `sans` / `serif` / `mono` | the app starts in that font (the system's is the default; a test, a screenshot; `suhar`, of before, is `sans`; `setUiFont`) |

**What the app does**

| Setting | What it does |
|---|---|
| `RETRO_INSPECT=1` | the inspector shown from the start (F12 in any build; `showInspector`) |
| `RETRO_DRIVE=PORT` | the driver: a program on this machine uses the app by its controls' names (`retrokit drive`) |
| `RETRO_ACCESS=1` | the screen readers' tree made with no screen reader (`setAccessTree`) |
| `RETRO_PLAYER=1` | set by the Retro Player in the app it runs (`retroui/player`): the app knows it runs there |
| `RETRO_SMOKE=SECONDS`, `RETRO_SMOKE_OUT=FILE` | the smoke run: the first frame timed, 3 s untouched measured, then clicks and keys |
| `RETRO_HELD_LOG=FILE` | what the program holds and holds on purpose, written there as it goes (`retroui/memwatch`; `tools/soak.sh` reads it) |
| `RETRO_DEVICE_MB=N` | the device taken to have N MB, the program alone on it: the caches' budgets and the memory pressure (`retroui/memwatch`) as on a small phone |
| `RETRO_POLKIT_ACTIONS=FOLDER` | where `canUnlock` and `askUnlock` look for the app's polkit action besides the system's folder (tests; a program run without its package, its `.policy` put in /usr/share/polkit-1/actions by hand) |
| `RETRO_SMOKE_SEED=N`, `RETRO_SMOKE_STAY=1` | the smoke run's other clicks and keys; an Exit or a close box clicked does not end it (`tools/soak.sh`) |
| `RETRO_STATS=1` | the frames' times and counts on stderr, every 2 seconds, and each frame of 250 ms or more (where the mouse was, the key; `showStats`) |
| `RETRO_TRACE=FILE` | the frame profiler on (`retroui/frameprof`): each frame's spans -- the app's code, laying out, drawing, the GPU's draw and swap -- and counters (draw calls, vertices, bytes and pictures sent) written to FILE as a Chrome trace (chrome://tracing, ui.perfetto.dev, Speedscope; `startTrace`) |
| `RETRO_LANG=pseudo` | every text stretched a third and marked ("[Šåvé ··]"): the layouts too tight for longer words, and the words not translated, seen at once (`setUiLanguage("pseudo")`) |
| `RETRO_BENCH=SCENE`, `RETRO_BENCH_OUT=FILE` | tools/bench.nim's scene (rest, list, dashboard, document, type, phone, feed, gallery, bunnymark, springs, spinner, memo; `all`: one after another, the default on Android and in a page) and where its numbers go (`python3 tools/bench.py` runs them all; `--compare REF --check` against another commit) |
| `RETRO_BENCH_FACTS=1` | tools/bench.nim at rest prints the memory's parts to stderr -- the process's (libraries, the heap, the GPU's driver) beside the kit's (fonts, pictures, the GPU's textures and buffers): `memoryFacts`, 0.99.30 |
| `RETRO_BENCH_HASH=1` | (0.99.57) tests/bench.nim says a hash of the pixels beside each line: two builds that draw the same say the same |
| `RETRO_BENCH_HZ=144` | (0.99.63) tools/bench.nim asks for its frames that often, not 60 times a second; 0: each right after the last. With `RETRO_BENCH_PROFILE=1` it says what the drawing thread did in each (`python3 tools/bench.py --scroll`) |
| `RETRO_BENCH_REST=MS` | how long tools/bench.nim's window rests before a scene (5000) |
| `RETRO_KNOBS=1` | (0.99.37) the knobs of `retroui/knobs` in a release build too: F11 shows their panel, their values kept in the app's knobs.txt (`setKnobs`; on in a debug build) |
| `RETRO_STRICT=1` | each frame over 8 ms, each file read or download started in a frame, said on the standard error with where it was (0.97; `strictOn`) |
| `RETRO_IDCHECK=all`, `=0` | (0.99.42, a debug build) a widget bound to a copy made in the frame: each place said, or none (else the first five whole, then one line; `setIdCheck`, `localIds`). (0.99.43) Such a widget's id is its place among the others in every build: the words say where it is bound to a copy, not that it fails |
| `RETRO_BENCH_PROFILE=1` | tools/bench.nim's numbers with the frame profiler's: each span's average and longest time, each counter's average (`python3 tools/bench.py --profile`) |
| `RETRO_THREADS=N` | the worker threads (else one a processor, at most 16); the language models' and the picture models' own threads too |
| `RETRO_MODELS=DIR` | where the models of `retroui/modelstore` are kept (else "Retro Models" in the system's place for an app's data, shared by the kit's apps; `modelsDir`) |
| `RETRO_WEB=system` | every `webView` in the system's browser engine (`webEngine`) |
| `RETRO_WEB_TOOLS=1` | the system's web view with its developer tools |
| `RETRO_WEB_SHARE=0` | (0.99.34) each page of WebKitGTK a web process of its own (`setWebShareProcess(false)`; shared by default: each page after the first some 55 MB less) |
| `RETRO_SPELL=none`, `=enchant`, `=kit` | no spell checking; Enchant's; the kit's own reader of the dictionaries in `dict/` (0.99.48). Else the system's checker, or Hunspell, or the kit's where neither is (`setSpellCheck(false)`: off) |
| `RETRO_CHECK=FILE` | (a build with `-d:retroCheck`, `retrokit check`'s) what is wrong in the window's first frames written there, a line each (0.99.48) |
| `RETRO_SECRETS_DIR=FOLDER` | `saveSecret` keeps secrets in files there, not in the system's keychain (`setSecretsFolder`) |
| `RETRO_HTTP_CURL_COMMAND=1` | `httpRequest` runs the `curl` program, not libcurl |
| `RETRO_MAIL_ISPDB=URL`, `RETRO_MAIL_DOH=URL` | where Retro Mail's setup looks a mail server up (`RETRO_MAIL_DOH`: DNS over HTTPS there, not the system's resolver) |
| `RETRO_DNS=HOST:PORT` | `retroui/dnsquery` asks that DNS server only (the tests' own) |
| `RETRO_BLENDER=PATH` | the Blender that turns `.blend` models into glTF |
| `RETRO_GPU_COMPOSITE=0` | Retro Atelier's layers put together on the CPU |
| `RETRO_SCRIPT=STEPS` | the steps run in the app as it starts: `click:NAME;type:TEXT;key:ctrl+s;wait:2` (`retroui/drive`) |
| `RETRO_TEST_LOOP=N`, `RETRO_TEST_LOOP_FD=FD` | set by an APK built with `--game-loop` when Firebase Test Lab starts it: the scenario, the file for its results (0.99.4) |
| `RETRO_SNAPSHOT=FILE.png` | the window kept in memory, its picture written once the steps are done, the app ended (1: a step failed); 0.99.42: written too when the app ends before its steps do (its Quit clicked) |
| `RETRO_PLAY=STEPS` | the steps played in the window at a person's pace, a dot where each click lands (films and GIFs of a feature) |
| `RETRO_GPU_ASYNC=0` | the GPU's composite read back waiting for each tile (not through pixel buffers and fences) |
| `RETRO_GPU_DEBUG=1`, `RETRO_3D_DEBUG=1`, `RETRO_WAYLAND_DEBUG=1` | what the GPU, the 3D view, the Wayland driver find, on stderr |

**The tools** (`retrokit`, `retroapk`, `retroweb`)

| Setting | What it does |
|---|---|
| `RETRO_APP=NAME` | the app of `retroui.nimble`'s table the `nimble` tasks build |
| `RETRO_JOBS=N` | C compilers at once |
| `RETRO_KEYS=FOLDER` | the Android signing keys (else `~/.retro/android`) |
| `RETRO_ANDROID_CC=PATH`, `RETRO_ANDROID_TOOLCHAIN=clang` / `zig` / `ndk` | the compiler for APKs |
| `RETRO_SYSROOT_DIR=FOLDER` | where Android's small sysroot is unpacked |
| `RETRO_NDK_DIR=FOLDER`, `RETRO_NDK_URL=URL` | where the NDK is kept, and where it comes from |
| `RETRO_TIMESTAMP=URL` | the time-stamp authority for Windows' signatures |
| `RETRO_UPDATE_KEY=KEY` | the key `retrokit update-sign` signs with (in CI, a secret) |
| `RETRO_MAIL_MICROSOFT_ID`, `RETRO_MAIL_GOOGLE_ID`, `RETRO_MAIL_GOOGLE_SECRET` | Retro Mail's app registrations, built in (examples/mail/appids.nim; docs/retromail.md) |
| `RETRO_MUSIC_GOOGLE_ID`, `RETRO_MUSIC_GOOGLE_SECRET` | Retro Music's Google client, built in: Sign In with Google in one tap (examples/music/appids.nim; Retro Mail's when not given). Its Google Cloud project has the YouTube Data API v3 turned on |
