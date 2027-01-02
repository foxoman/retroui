# Speed and size

What a frame, a program and its memory come to, how they are measured, and how to make yours small and quick.

[The manual](README.md) · before: [Platforms and stores](platforms-and-stores.md) · next: [Safety and tests](safety-and-tests.md)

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
pixels at a time too, each kernel giving its plain loop's very
bytes; fonts on the disk are mapped, not copied into memory (`openFace`); a paragraph is wrapped with each word measured once, the line's
width carried on (`LineMeter`), not the line measured again for every
word -- the document of the benchmarks wraps in half the time it took in
0.70. Maps, 3D scenes, canvases and
report pages are drawn into pictures of their own only when they change;
slow work (listing folders, decoding pictures) runs on worker threads
(`retroui/background`). Against GPUI Fast's own scenes (a sidebar, a data
table, a list and a stream of quotes scrolled or changing), the kit costs
as little or less on a modest machine drawing on the CPU
(docs/benchmarks.md); the GPU's main shader works out its colors
in 16-bit floats where the GPU has them (Apple's, Mali, Adreno). A frame
allocates nothing -- a list of 100,000 rows scrolled, a dashboard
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

**The last frame at start** (`retroui/lastframe`):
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

**Sizes** (Linux x86-64, stripped):

| Hello, built with | File | Compressed | Its own memory at rest | With the shared libraries' |
|---|---|---|---|---|
| `retrokit small`: everything -- six looks, the fonts, Vulkan and OpenGL, the inspector | 4.4 MB | 2.6 MB | 3.3 MB | 10.8 MB |
| `retrokit small --lean`: the system's fonts, OpenGL alone, X11 alone, no inspector | 2.3 MB | 0.9 MB | 3.3 MB | 10.0 MB |
| `retrokit tiny --looks:classic --gpu`: one look, Vulkan and the processor | 1.4 MB | 0.6 MB | | |
| `retrokit tiny --looks:classic`: one look, the processor draws | 1.0 MB | 0.4 MB | 1.9 MB | 7.4 MB |

The same Hello on Windows: 965 KB, 1.4 MB with `--gpu` (Direct3D 12 and 11). As an APK:
3.1 MB with `--small`, 0.7 MB with `--tiny`, 0.9 MB with `--tiny --gpu`.

A tiny program keeps what a person needs of it: every control, Arabic, the
keyboard, screen readers, input methods; its own threads and jobs run as in any other. It has no crash screen, no inspector and no script driver, no
icon font unless the app names an icon, India's scripts only when the app's own text has them
(`-d:retroIndic` for text that comes later), and only the looks you list (none listed: all
six, 0.1 MB more). It draws as quickly as a full one: what is left out is what it does not
call. `--gpu` puts the graphics card's drawing back, the processor's behind it, `--gpu:all`
OpenGL for older machines too. Clang and LLD make it a tenth quicker than GCC, GCC a twentieth
smaller. `--why` after any of these says what each module adds.

| App (`retrokit small`) | Size |
|---|---|
| `examples/ledger.nim` (grids, forms, CSV) | 4.8 MB |
| `examples/taskman.nim` (Retro Task Manager) | 4.9 MB |
| `examples/charts.nim` (Chart Viewer) | 5.3 MB |
| `examples/notepad.nim` (with the file dialogs) | 5.4 MB |
| `examples/invoice.nim` (templates, reports, PDF, printing) | 5.4 MB |
| `examples/communicator.nim` (chat, end-to-end encryption) | 5.4 MB |
| `examples/hrbook.nim` (HR Book) | 6.4 MB |
| `examples/retroboard.nim` (the whiteboard) | 7.9 MB |
| `examples/filemanager.nim` (Retro Files) | 9.2 MB |
| `examples/gallery.nim` (everything: street map, 3D models, canvas, PDF, HTML, media) | 10.1 MB |
| `examples/mail.nim` (Retro Mail) | 10.2 MB |
| `examples/photo.nim` (Retro Atelier) | 23.6 MB |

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
without `memo` -- and writes [docs/benchmarks.md](../benchmarks.md)
(`--profile`: where each frame's time goes too; `--compare REF`: against
another commit). On a 2-core Xeon with no graphics card: a stripped program
of 5.1 MB, its first frame 51 ms after it started, 14.5 MB of memory and
0.01 % of a core at rest, and 0.14 to 1.2 ms of the processor a frame
(10,000 sprites: 7 ms).

**What keeps it quick.** A scrolled view's pixels are moved instead of drawn again where
that is cheaper on the machine; a big picture drawn small twice running is drawn from a copy at
that size; pictures with soft edges are mixed eight pixels at a time (AVX2); the caches of text
keep the most recently used; frames come with the display on Android, Windows and Wayland; a font
is read from its file letter by letter, of 65,000 Chinese ones only those drawn. While a page glides, the next
lines' letters are made in the time each frame leaves over, and what background work brings back is spread
over its frames, 4 ms in each.

**The build you ship.** `retrokit fast app.nim` builds for speed with link-time optimization: frames a quarter faster than a plain
release build's and a program 7 % smaller, for a build that takes a little longer (`--pgo`: taught by a run of the app). An app made with
`retrokit new` has it as `nimble fast`. `retrokit run` stays quick.

**The GPU's own memory.** Letters, shapes and small pictures are sent once and kept in two textures, a byte a pixel and four.
They start at 1 MB each, grow as they fill, to 16 MB each at most, and are small again after a long rest. An app whose
pages are full of ink on a big screen can say less: `gpuAtlasMost = (2048, 1024)` before `app` is 8 MB for both. Turning
the pages of a heavy notebook then takes 62 MB of the GPU's memory where it took 86. The price: a page you go back to is sent again,
160 to 240 ms of that frame where it was 57 to 67. A window whose frames never fit gets a step more until the next long
rest. `gpuAtlasSides()` says how big they are now.

**Taught by how it runs.** Every release build of `retroapk` is given the kit's own profile: which of
its functions run often, learned from the examples in every look (`tools/kitprofile.py`). Clang makes
those fast: 3 to 10 % less of the processor's time a frame and 0.6 MB less memory, measured on a
computer with a profile learned from another program; `--no-profile` leaves it out. `retrokit fast` has it
on a Mac and with `--cc:clang`. `retroapk app.nim --pgo` learns your app's: it is run once on
your computer, 12 seconds (`--pgo:20`: 20), clicked and typed at in a phone's window with a home of its
own, then built for the phone. What the run never reached is built as always.

**Looking for a slow frame.** `RETRO_STRICT=1` says which frames
took over 8 ms and which read a file. The **Performance** workflow measures every push against the
one before on Linux, Windows, macOS, Android and in Chromium, and fails one that makes a scene
slower or bigger; `tools/benchnative.py` puts the same list in GTK 4, Qt 6, Win32, SwiftUI and
Flutter beside the kit's (docs/benchmarks.md).

## Which API draws

The kit picks by itself, and checks its first frame: the newest API of the system is tried first,
and the next one taken without a word when it cannot start or draws wrong. Where the only GPU is a
program (a VM, a remote desktop), the processor draws: it is quicker there. Every path gives the
same pixels. On Linux and the BSDs it goes on looking (0.99.60): a card whose frames keep coming late is tried
against the processor for less than a second, and the faster of the two draws from then on and at the next starts.

Three ways, then: **by itself** (`gmAuto`, the default), **the card alone** (`gpu = gmGpu` in `app`, `setGpuMode(gmGpu)`:
a software one too), **the processor alone** (`gmCpu`: nothing of the graphics loaded, the least memory).
`setGpuMode` may change it while the app runs.

| System | Tried in turn | To choose |
|---|---|---|
| Windows | Direct3D 12, Direct3D 11, OpenGL, the processor | `RETRO_GPU_API=d3d12`, `d3d11`, `gl` |
| Linux, BSD, Termux:X11 | Vulkan, OpenGL, the processor | `RETRO_GPU_API=vulkan`, `gl` |
| Android | Vulkan, OpenGL ES, the processor | the same |
| macOS, iOS | Metal, OpenGL (macOS), the processor | `RETRO_GPU_API=metal`, `gl` |
| a web page | WebGPU, WebGL 2, the processor | `?webgpu=0` |

`gpuDescription()` says which one draws, and why the others do not; `setGpuApis([gaGl])` before
`startApp` chooses in the code, `gpu = gmCpu` in `app` (or `RETRO_GPU=cpu`) is the processor
always. `RETRO_D3D_DEBUG=1` puts Direct3D's debug words on the console. The shaders are written
once and made ahead into SPIR-V, GLSL, MSL, HLSL and WGSL (`tools/shaders.py`); the pipelines are
kept on the disk for the next start.

## At 144 Hz and more

What moves asks for its next frame with `wakeIn(16)`, and that is the screen's next refresh (0.99.63):
6.94 ms at 144 Hz, 4.17 at 240, whatever screen the window was dragged to. A frame that takes more than
six tenths of a refresh to make goes at an even 60 a second instead, where it would miss every other one.
Two things an app does for it:

- **Move by time, not by frames**: `x += speed * (ui.nowFine - last)`. `ui.nowFine` is `ui.now` in parts of
  a millisecond, evened out from frame to frame; `motion`, `sprung`, `animated` and every scroll do it by themselves.
- **Keep the frame under half a refresh**, 3.5 ms: `frameWork()` says it, F12 and the frame report say where it went.

The kit holds itself to that: `python3 tools/bench.py --scroll vulkan,gl` asks for 144 frames a second of
nine scenes that scroll, and fails when the drawing thread takes more than half of a frame in one of a
hundred, or more than a whole one at all. CI runs it with each push; [the tables](../benchmarks.md#scrolling-at-144-hz-09963).
`RETRO_SCREEN_HZ=144` has the kit take the screen for one of 144 Hz, to try it on another.

## From a touch to the glass

A frame is begun by the input, not by the clock, so most of the wait is the screen's own. For an
app where it matters -- drawing, a game, a long feed under a finger -- `setLowLatency(true)`
(`retroui/switches`) asks for the rest:

| Part of it | What it does | Alone |
|---|---|---|
| one frame at the window | no queue of finished frames before the screen: Vulkan's newest-frame mode where the device has it, Direct3D's waitable swapchain of one, two Metal drawables | |
| a late start (Android) | a finger's frame begun just before the refresh, with the finger's newest place | `setLateStart` |
| the glass's pace | a frame held for one refresh when the screen's own times say more than one waits | `setGlassPace` |
| a lead | what a finger drags drawn where the finger will be as the frame is shown (`retroui/predict`) | on by itself |
| front-buffer ink (Android) | a pen's line put straight on the glass, not a frame later | `frontBufferInk` |
| tearing | for games: no wait for the refresh at all | `setTearing` |

The late start and the glass's pace are off until they **prove themselves**: the first finger's
frames are timed as they are, the next one's with it, and the screen's own times say which reached the
glass sooner -- a verdict with the second drag, kept for each rate the screen has, and for the next starts, two weeks. One that does not
help on this device stays off, and the frame report says which it is and why: no room for it in a
refresh, a system that does not tell its times, no sooner here. `lateStartNow` and `glassPaceNow`
turn one on or off while the app runs, from a menu say; turned on, it is tried anew.

**A page's first frame** draws letters nobody drew before. `warmText(words, style)` makes a page's
letters while nothing moves, before it is opened. On a phone and a tablet the kit also learns by itself:
the glyphs each page had to make are noted, and the next run makes them ahead (`setLearnLetters`).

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

**Pipelines not waited for**. Direct3D's shaders come compiled with the kit
(`src/retroui/d3dbuilt.nim`, made by `python3 tools/shaders.py --dxbc`): a Windows app's first
start compiles none of them. A pass whose pipeline is not made yet at a first start -- the frosted
glass, a blur, the rows of a scrolled view moved -- draws the other way for that frame while Vulkan makes it on a
thread (OpenGL: its driver's threads), and a frame follows once it came; what is left is made
while nothing moves, on every API, and kept on the disk.

**What the screen shows of it**. A slow frame says how much of its
work its thread did not run -- the system ran something else, or the
thread waited on storage or a lock (`threadCpuNs`, the frame's `ranMs`;
"the thread not running" in the speed log). The judder of a page that
moves -- each move against the screen's pace: its speed times its frame's
time off a refresh -- is counted and named in the frame report
(`judderStats()`; "judder while a page moved"). On Android what animates
moves to the refresh its frame was begun by, not to whenever its code
began (`motionOnBeat`), and a colour's spring or bounce never overshoots
(`colorAnimation`): a colour past its end is a flash.

**Less of it kept, less made** (from CPUI). A window hidden a second --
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
