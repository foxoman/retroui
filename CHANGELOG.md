# Changes

## 0.99.38

Jamra's fourteen findings, every one, and all 0.99.37's CI and nightly said: Windows builds
again (0.99.37 built nothing there), a Windows frame allocates nothing, the Mac's dark mode
checked as an app sees it, the nightly's flaky tests steady. Mermaid diagrams in Markdown --
flowcharts, sequence diagrams, pies and Gantt charts, drawn by the kit -- and the names
deprecated in 0.99.37 gone.

**Windows, the CI, the nightly**

- Windows: 0.99.37 built nothing -- the Direct3D shaders made into `src/retroui/d3dbuilt.nim`
  were each a chain of hundreds of string literals joined by `&`, and Nim's compiler, on
  Windows' 1 MB stack, crashed on it without a word (CI's Windows tests, tools, benchmarks and
  every system). Each shader's bytes are now pieces of 32 joined once when the kit is compiled
  (`tools/dxbc.nim` writes them so); the same bytes, and `nim check --os:windows` passes under
  `ulimit -s 1024`.
- Windows: the benchmark's scenes allocate nothing a frame (3 to 13 before): the kit's switches
  read Windows' environment without a copy (`retroui/envread`: `envSet`, `envIs` -- Nim's
  `getEnv` and `existsEnv` make a wide string at each call, and `RETRO_THEME` was asked every
  frame), the threads counted once (`threadCount`). tools/bench.py holds Windows to one
  allocation a frame, as Linux.
- macOS: test_macreal's dark Mac -- the test's own frame loop never called `appFrameDone`, which
  `app` calls after every frame: the Mac made dark stayed light to it since it came (0.99.34); an
  app followed all along. uirelays' Cocoa test links IOSurface (uirelays' macOS CI).
  `RETRO_MAC_IOSURFACE=1` stays opt in until the Mac's own check of the screen has run.
- A program that ends while Vulkan's early thread is still in the driver waits for it, five
  seconds at most: the driver's code torn down under it aborted the program ("pure virtual
  method called", the nightly's test_ninepatch). Tests that count allocations let that thread
  end first (`settle()` in tests/harness.nim): Nim's counters are the whole process's.
- The nightly's soak of Retro Atelier, failing every night: an hour of random clicks put eight
  big layers on the Content Collector's conveyor -- 190 MB, kept as the person's Copy is -- and
  the soak took them for a leak. What the conveyor carries is counted as held on purpose now, and
  random input keeps four objects on it at most, as it keeps four images (found by a recorder of
  the blocks still held, the soak's own seed again).
- The nightly's flaky ones: test_v09915's group of queries counts each key's load once, a
  busy machine starting the two before the last (three, not two);
  test_v09926 says when the machine is too busy to time a move
  instead of failing, and asks for the early GPU whatever the job says (the web job's 32-bit run
  has `RETRO_GPU=cpu`: its guard check failed there since 0.99.36); test_x11input unlocks Num Lock through XKB before the keypad's keys (a test
  beside it on the shared display may leave it on). The fuzzers' finds of the night before (a
  Type 1 font, a CFF INDEX and patterns on 32 bits) were 0.99.34's, mended in 0.99.36; the first
  night of 0.99.37 found three more, mended: a WOFF font's table lengths and a pattern's name
  length overflowed a 32-bit int (`comp > len - off`; a negative length refused), and a damaged
  font's coverage of thousands of ranges was set a glyph at a time -- eight Arabic letters shaped
  in 0.7 s, in 7 ms now (a range a word at a time, `otshape`).
- The nightly's sanitizers (every test under ASan and UBSan) and its 32-bit run (every test as
  a 32-bit program under UBSan) took more than their five and four hours on one runner and were
  cancelled each night, saying nothing of the tests they had not reached: now in four and three
  parts (`RETRO_SHARD=2/4` takes a part of the tests, tests/runall.sh and tests/run32.sh); the
  flaky job's three rounds of every test in two; test_designer has an hour (13 minutes alone under the
  sanitizers, stopped at runall's 30 beside three others).
- Linux: a machine with a display but no GPU -- a virtual machine's card (Hyper-V's, QEMU's), a
  server's, the firmware's frame buffer -- no longer loads the software renderer as the app
  starts: a GPU is a render node in /dev/dri, not a card alone (`hasGpuDevice`). CI's runners
  have such a card: every program loaded lavapipe and made its pipelines, some 80 MB, and
  test_memsoak held 123 MB of its 120 (38 MB now).
- The device check's soft keyboard digit (B1) waits until it came, five seconds at most (Android
  11's emulator took more than the 800 ms it had).
- Android's audit taps the WebView's field again until the keyboard is up (Android 35's
  emulator took the first tap before the page was ready).
- Android's emulator run (tests/android/emulator.sh): a check during which the emulator stopped
  answering makes adb's link anew and runs once more -- Android 36's went "offline" to adb in the
  middle of the device check, every check passed so far. The Android jobs have two hours (Android 11's ran out of
  90 minutes).
- The GPU's caches trimmed (the app hidden, memory short) give back the atlases' textures made
  ahead and take the mask and colour atlases back to their first size.

**Jamra's findings** (an HN reader in Harmony's look)

1. Android: a dark Harmony app went white behind a page the system shows: where nothing was
   drawn the frame was cleared see-through, for the views under the app's picture -- the
   WebView's white showed through all of it. Now the window's colour is opaque there and only a
   view's own place is clear (`clearGround`, on with `setTransparentWindow`); `harmonyScheme`'s
   colours are made opaque.
2. `htmlBlock` in a right-to-left app was mirrored: its page keeps its own sides now.
3. `htmlBlock`'s words: a gap before an italic, bold or linked run -- a space was measured
   alone, a pixel wider in another style; its advance is now what it adds between two words.
4. The fault log's "the app did not answer for 57 seconds" counted the time the app was in the
   background or the phone asleep: the watch stops while the app is paused, a long sleep is not
   a hang, and a report says "(back from the background N seconds before)". A `--debuggable`
   APK names its frames too (`retroapk` keeps the names table; `namedFrames`).
5. `webAvailable()`: whether a page can be shown here (an engine, or Android's system view).
6. A phone's title bar of the kit's left out: `setTitleBar(false)` or `app(..., caption =
   false)`, `titleBarShown()` -- the status bar's band kept in the glass looks.
7. `swipeActions(r, key, trailing, leading)`: actions behind any row the app draws, at its end
   and at its start (`leading`: a swipe to the right), coloured (`colors`, `leadColors`); keys,
   a right click's menu, a screen reader's actions as `swipeRow`'s, which is built on it now.
8. `toolButton(..., checked, checkedGlyph, tint)`: a set state -- a filled star for an outlined
   one in the accent's colour --, pressed to a screen reader.
9. `settingButtons(..., chosen)`: which button is the setting now.
10. `setSplitLook(slQuiet)`: every split's bar in the window's colour, a small grip lit under the
    pointer (`splitLook()`; 3.1's raised bar, `slRaised`, by default).
11. `typing()` says a text box has the keys (keep one-letter shortcuts for when it is false);
    `entered()` is true the frame Enter is pressed in the text box drawn just before -- a
    `searchBox`'s search made then.
12. A `heading` wider than its room wraps.
13. A debug build says once a row when a control comes after a `col` (or a cell that fills) in a
    `row:` -- the column took the rest of the line, the control went out of sight.
14. The skill: never change the list a loop draws inside that loop; note what was picked and
    change it after the loop.

**Mermaid diagrams** (Rune's eighth idea)

- `retroui/mermaid`: flowcharts (`graph`, `flowchart`, every direction; boxes, round boxes,
  stadiums, circles, diamonds, hexagons, databases, subroutines, flags; links plain, open,
  dotted, thick, both ways, to a circle or a cross, with their words; chains and `&`;
  subgraphs), sequence diagrams (participants and actors, messages of every arrow, notes,
  `loop`, `alt`/`else`, `opt`, `par`/`and`, `critical`, `break`, `rect`, `autonumber`), pies
  (`showData`) and Gantt charts (sections, tasks done, active, critical, milestones, `after`,
  days, weeks and hours, `axisFormat`). Laid out in layers by the kit, the colours the theme's
  when drawn; one too wide drawn smaller. `mermaid(src)` in the layout, `layoutMermaid` and
  `drawMermaid` where the app wants it, `mermaidKind`.
- A Markdown text's ```mermaid block is drawn as its diagram (`markdown`, `markdownView`); one
  the kit cannot read stays code. Laid out once with the text, nothing allocated a frame.

**More**

- `joinText` takes `padded(v, width)`: a clock's zeros without a string made (Dial 2.21's
  stopwatch).
- The ten names deprecated in 0.99.37 are gone: `useVulkanVideo`, `useDmabufVideo`,
  `forceAccessTree`, `setGpuPaths`, `vulkanFramesOff`, `d3d11FramesOff`, `videoTextOff`,
  `accessOff`, `scrollPan2`, `loadModel3` (docs/api-breaks.txt: what to write).
- tests/test_v09938.nim.

## 0.99.37

Rune's ideas for a smoother screen, Dolphin's and Cruise's for pipelines and FerroUI's for
glass and 3D, each where it fits the kit, Dial at rest on every page, and 0.99.36's one CI failure put right: Direct3D's shaders
compiled when the kit is made, a pass not waited for while its pipeline is made, the rest made
while nothing moves; a lens's dispersion, a 3D view light while it turns; what animates moves on the screen's beat, a slow frame says
the time its thread did not run, the judder of a page that moves is counted, a colour never
overshoots, the page left last time is shown at the next start, streamed words fade in, and
knobs for tuning by eye. FreeSans has the symbols a label wants, a tab moves to its stop, and a
shape that stays is drawn by the GPU from the tiles it kept. From CPUI: a hidden window gives its
frame's memory back, a text joined each frame without a new string, each benchmark scene held to
a budget of its own, and on macOS a frame shown from IOSurfaces (opt in). And every macOS app
starts again: 0.99.35 and 0.99.36 crashed at the start reading the system's appearance.

**From Rune** (a terminal's renderer: ideas only)

- Android: a frame's `ui.now` is the refresh it was begun by -- the last vsync's time, within a
  refresh and a half --, not when its code began: what animates moves on the screen's beat when
  the frame starts late (`setMotionOnBeat`, on).
- A slow frame says how much of its work its thread did not run: "(X of it running, Y not: the
  system ran something else, or the thread waited -- storage, a lock)" -- the thread's own
  processor time (`threadCpuNs`, the frame's `ranMs`; POSIX systems); the speed log's late frames
  say "the thread not running".
- The judder of a page that moves: each move of the biggest scrolled view against the screen's
  pace -- its speed times its frame's time off a refresh, in device pixels -- counted ("judder
  (device px)") and named in the frame report ("judder while a page moved": the median, 95 in
  100, the most; `judderStats()`, `biggestScroll()`).
- A colour's spring or bounce never overshoots: a spring's damping under 1, `cvBack` and
  `cvElastic` take a colour past its end, a flash; a colour takes a critically damped spring or a
  cubic (`colorAnimation`). Positions and sizes as before.
- The last frame at start (`retroui/lastframe`): `showLastFrameAtStart()` keeps the window's
  picture as the app goes to the background or ends (`keepLastFrame` any time) and shows it at
  the next start before the app's first frame -- the page the person left, while the fonts
  unpack. The app's cache folder, a million pixels at most, the same window size only
  (`lastFrameShownMs`, `forgetLastFrame`, `lastFramePath`).
- `streamingText(t, key, w, color, back)`: text that grows as it comes -- a model's answer, a
  log --, what came since the frames before fading in piece by piece from the colour under it;
  frames asked only while a piece fades; at once with less movement asked, and for
  right-to-left text.
- Knobs (`retroui/knobs`): `knob(name, value, lo, hi, step)` and `knobInt` -- the value in the
  code, a slider in a panel F11 shows, kept in the app's knobs.txt between runs; the panel's Copy
  gives the values as Nim (`knobsText`), Reset the code's. A value changed in the code wins over
  the kept one. A release build has no panel and no file (`setKnobs`, `RETRO_KNOBS=1`,
  `showKnobs`, `knobsShown`, `knobFile`).

**From Dolphin and Cruise** (an emulator's ubershaders, a VM's compile ahead: ideas only)

- Direct3D's shaders compiled when the kit is made: `python3 tools/shaders.py --dxbc` compiles
  the kit's HLSL to DXBC once (`tools/dxbc.nim`, on Windows or under Wine -- vkd3d-shader's
  compiler there, each blob's checksum checked) into `src/retroui/d3dbuilt.nim`, 75 KB; a Windows
  app's first start compiles none of the kit's shaders and never loads d3dcompiler_47. Each is
  taken only for the very HLSL it was made from; a level 10 device's model 4, an app's effects,
  and one the device does not take are compiled as before (`setD3dBuiltShaders`,
  `RETRO_D3D_BUILT=0`). `tools/shaders.py --check` fails until it is made again after a shader
  changed.
- A pass not waited for: at a first start (no pipeline cache yet), the frosted glass, a blur, the
  rows moved, a lens asked for before their pipelines are made draw the other way that frame -- the glass from the frame read back, the
  rows drawn again -- while Vulkan makes them on a thread of its own (all the frame asked for at
  once, as it ends; `vulkanPassPipesApart`) and OpenGL's driver threads finish theirs
  (`GL_COMPLETION_STATUS_KHR`); a frame follows by itself once they came (`gpuPassesComing`,
  `gpuPassesArrived`). A pipeline not in the cache took 20-70 ms of a Maleoon's frame.
  `setGpuPassesWait(true)` waits, as before.
- What a frame may ask for made while nothing moves, one at a time -- the passes' pipelines in
  each blend --: OpenGL, Direct3D 12 and Metal as Vulkan since 0.99.7, then kept on the disk
  (OpenGL's program binaries, Direct3D 12's pipeline library, Metal's binary archive).

**From FerroUI's ray tracer** (ideas only)

- A read back goes through one kept buffer on Vulkan, grown when a read is bigger -- a frosted
  glass read back, a snapshot, the frame read into a driver's buffer each frame made and let
  go of a buffer and its memory each time; let go of at a trim.
- A 3D view the CPU draws, while it is turned, moved, zoomed or animated -- by the person or by
  the app's code frame after frame -- and its whole picture takes 12 ms or more: drawn at half
  its size and stretched, a quarter of the work, whole again the frame it stops
  (`setView3dLightMoves`; their "Fast-IPR").
- A lens's dispersion: `backdropBlur(..., lens = 24, dispersion = 0.6)` -- its rim bends red
  less than green and green less than blue, as glass does, colours fringed along the edge; no
  colour from further out than the lens reached before. The CPU and every GPU API alike
  (`lens.frag`'s `uSrc.w`).

**From CPUI** (a CPU renderer's ideas)

- A window hidden a second -- minimized, covered, on another desktop -- gives back the frame the
  processor drew in: its pixels, and on X11 the shared memory the window's driver lent for them
  (`dropFrame`; uirelays' `dropSurface`); shown again, the frame is drawn whole in a new one
  (`dropFrameHooks` run first: `retroui/lastframe` keeps the picture then). Not
  while the GPU draws, nor where the system shows the window from the buffer it lent (Windows,
  macOS). 8 MB for a window of 1920 x 1080.
- `joinText(parts...)`: a text joined from texts, characters, numbers, `decimal(v, places)` and
  anything `$` takes, into one of 32 the kit keeps and starts again from each frame -- a label of
  a value that changes each frame without a new string each frame
  (`label joinText("Frame ", n, " -- ", decimal(ms, 1), " ms")`). `keptText` for what stays.
- `tools/bench.py --compare ... --check` holds each scene to a budget of its own on Linux,
  macOS and Windows -- a frame's processor time, the most memory, allocations a frame; three
  times the time, twice the memory and one allocation more than the runners measured (`BUDGETS`)
  --: a creep of pushes each under the 10% gate is caught, and a scene that gives no numbers at
  all (macOS' crashed at every start in 0.99.35 and 0.99.36, the job green). A plain run says
  the scenes over theirs.
- macOS, `RETRO_MAC_IOSURFACE=1` (opt in): what changed copied from the window's bitmap into one
  of two IOSurfaces a layer over the view shows -- the window server takes the pixels as they
  are, no `drawRect:` and no picture of the bitmap made and drawn each refresh. The processor's
  frame in the main window only, not a clear one; checked by CI on the screen
  (`screencapture`), not yet on a Mac by hand.

**The kit**

- macOS: every app made with `app` or `openApp` crashed at its start since 0.99.35 (one with a
  theme of its own did not) -- the appearance read from the system's
  preferences took `kCFPreferencesAnyApplication` declared in the proc, which Nim makes a local
  of that name, nil (CI's smoke run and the macOS benchmark). Declared once, outside.
- FreeSans carries FreeSerif's symbols -- check marks, crosses, arrows, stars, boxes, 284 of them
  (`tools/genfreefont.py --symbols`) --: a ✓ in a label no longer unpacks and reads FreeSerif the
  first time (8 ms on a desktop, 17 on Ramsa TV's tablet).
- A tab moves to the next stop, every `TabStops` spaces (4), not a fixed advance from where it
  is: columns of text line up.
- A character with U+FE0F after it -- an emoji's look asked for -- taken from the emoji font
  even where the text's font has it (FreeSans's sun now): its run's shaping stops before it
  (`retroui/textengine`).
- A shape covered by the GPU's shader that is drawn again -- a chart's area that stays, an icon's
  outline -- is drawn from the tiles it kept in the colour atlas, not made a mask on the CPU
  (`gpuPathsKept`).
- `gpuDescription()` kept text (`lent string`), made again only when the GPU or its state
  changes: the inspector and the speed log read it each frame without making it.
- The Android device check prints what the GPU's ways saved (shapes covered and kept, batches
  joined, fills cut, timed redraws) and Vulkan's suboptimal swapchains kept
  (`vulkanSuboptimalKept`); `windowDeviceSize()`.

**Names for 1.0** (the API review: each old name deprecated, kept for a release; docs/api-breaks.txt)

- One verb for what sets a switch: `setVulkanVideo` (`useVulkanVideo`), `setDmabufVideo`
  (`useDmabufVideo`), `setAccessTree` (`forceAccessTree`), `setGpuPathCover` (`setGpuPaths`: the
  var is `gpuPathCover`), and a setter beside each var that had none -- `setMemoryParts`,
  `setWebShareProcess`, `setSpellCheck`, `setSecretsFolder`, `setDialogPages`, `setSystemFont`,
  `setGpuCompute`, `setStrict`, `setPresentThread`, `setTextAhead` --: the vars are read.
  `retroSwitches` names them.
- No name ends in Off: `setVulkanFrames(false)` (`vulkanFramesOff()`), `setD3d11Frames(false)`
  (`d3d11FramesOff()`), `setVideoText(key, false)` (`videoTextOff(key)`), `accessStates(enabled)`
  (`accessOff`: it gives a node's states). `xOn()` reads.
- `scrollPanXY` (`scrollPan2`), `loadScene` (`loadModel3`: a scene, beside `loadModel`'s mesh).
- The counters the kit adds to (`gpuPathsCovered`, `gpuBatchesJoined`, `timedRedraws`...) say
  "read only".
- 0.99.37's own names as they ship: `setKnobs`, `knobsShown`, `colorAnimation`, `setMotionOnBeat`,
  `setGpuPassesWait`, `setD3dBuiltShaders`, `setView3dLightMoves`.

**Examples**

- Dial 2.20: the Stopwatch and World pages at rest make nothing -- the running time's text made
  once a hundredth, the laps', the alarm wheel's, the buttons' and the presets' words once each
  (`keptText`), the speed log's lines once a change: 609 and 212 allocations in 120 frames at
  rest before, none now (`tools/restallocs.sh dial@Stopwatch dial@World`, in CI).
- Ramsa TV: a chosen thumb carries the icons' check (`nfCheck`), its keys' test the icons' check
  and cross.

**From CI and the nightly**

- 0.99.36's CI: Retro Designer's registry made again (a control's doc comment had changed after
  it was made); every test after that step had not run.
- macOS's appearance check (test_macreal): frames all along while the Mac turns dark -- an app at
  rest waits for input, and the one frame after a minute's wait read the dark Mac but the check
  came before it was drawn so.
- Android's audit: the WebView's field tapped once the page said it loaded and typed into once the
  keyboard is up (Android 11's and 15's emulators: "the letters typed did not reach the page");
  sideways before Android 15 the system lays the window beside a cutout, not under it -- kept
  clear, with no margin of the app's to keep.
- The CPU's blur timed over a dozen blurs, not a cold first one (test_cheapglass on a busy
  runner, the 32-bit one not timed).

`test_v09937`.

## 0.99.36

Eight ideas from GPUI's November (Zed's kit), each where it fits the kit, Ramsa TV 2.9.10's speed
log answered, and every check CI or the nightly found failing in 0.99.35 put right: macOS's refresh waited for through the view's own
display link; the GPU's batches joined, what later fills cover not drawn, a shape's coverage
worked out by the GPU from its edges; a spinner and a shimmer drawn again by the time alone; an
emoji, a flag, a letter's marks never cut in two; a long animation through one picture.

**From GPUI**

- macOS 14 and later: the display's next refresh waited for through the window's view's own
  `CADisplayLink` -- it follows the window from display to display and starts again when a
  display wakes (CVDisplayLink, deprecated in macOS 15, kept for the systems before). Its own
  thread, paused after a second nobody asked for it (uirelays).
- Fewer of the GPU's batches: one drawn with an earlier one of its kind -- the same picture, or
  none -- when nothing between them touches its pixels: rows of two pictures in turn, text
  between, two draws, not one a row (`gpuBatchesJoined` counts them; `RETRO_GPU_JOIN=0`,
  `setGpuJoinBatches(false)` or `gpuJoinBatches = false` each where it came). The same pixels.
- Less overdraw: what a later opaque fill covers is not drawn -- a text under a panel, a list's
  ground under its rows --, a fill partly under one drawn only where it shows (six pieces at
  most), a big rounded shape's middle a plain fill and a frame's or a hollow shadow's nothing
  (`gpuCut`: hidden, cut, pieces, middles; `RETRO_GPU_COVER=0`, `setGpuCoverCut(false)` or
  `gpuCoverCut = false` all of it drawn). A blur, a material, a mask keep what they read.
- A shape the GPU has not drawn before -- a chart's area moving, a turning star, a Lottie's path
  -- covered by the GPU: its outline cut into tiles of 16 x 16 pixels, each tile's edges and how
  much lies left of it in each row sent, a few bytes in the colour atlas, and the shader adds
  up their areas as the CPU's raster does (font-rs'); a tile all inside a plain rectangle, one
  outside nothing. No mask made on the CPU nor sent; one drawn again is made a mask and kept, as
  before. A tile of more than 32 edges, or a shape past 4096 pixels: its mask
  (`gpuPathsCovered`; `RETRO_GPU_PATHS=0`, `setGpuPaths(false)` or `gpuPathCover = false` masks
  as before). The CPU's pixels to a level, on OpenGL, OpenGL ES 2, Vulkan, Metal, Direct3D and
  WebGPU (the main shader's `ModePath`).
- Shadows: the soft shapes were already a closed form (a smoothstep over the distance); a hollow
  one's middle is now not drawn at all.
- Motion by the time: `timedPart(r, everyMs, draw, now)` draws a part that changes with the
  clock alone and keeps it; between the app's frames the kit draws only those parts again, at
  their time, in place (`redrawTimed`, `timedDue`), the app's code not run. `spinner` (all four
  looks) and `skeleton`'s shimmer are such parts: a spinner turning runs the app's frame four
  times a second, not sixty (`timedRedraws` counts the others). Not in a mirrored layout nor
  while a page fades.
- Text: an emoji of several joined -- a family, a profession, a flag, a skin tone, a tag
  sequence -- one step of the caret and never cut by `ellipsize` or `ellipsizeMiddle`, nor
  between a letter and its marks (`clusterAfter`, `clusterBefore`). No glyph drift found along
  a long line; a tab stays a fixed advance.
- A long animation -- a GIF of many big frames, past 4 million pixels in all -- shown through
  one picture its frame is copied into, not one texture a frame on the GPU; a short one as
  before.

**From Ramsa TV 2.9.10's speed log** (a Maleoon 920, Vulkan, Android 12)

- A font first used in a frame -- unpacked and read: FreeSerif for a check mark after a thumb's
  icon, 8.6 ms here and 17 on the tablet -- is the kit's time, not the app's: taken out of the
  app's longest stretch and named in the frame ("text: the font FreeSerif unpacked and read,
  first used"; `facesMadeUs`, `facesMadeNow`). A letter only FreeSerif has (✓, ✗, arrows) in an
  app's label costs that the first time: an icon of the icons' font costs nothing.
- "Input to the glass" split for the same inputs: to their frame given to the system, and from
  there to the glass. "Input to the screen" counts every input, a frame changed or not, and the
  frames' wait every frame: their medians never added up to it.
- Vulkan's "suboptimal" with the window as it was -- the Maleoon said it as its screen went from
  60 to 120 Hz at rest -- keeps the swapchain (it still shows; "screen: suboptimal, the
  swapchain kept"); the window's images are made again only when its size or its way round
  changed, and their span says why ("out of date", "suboptimal, the window changed",
  "see-through, or whole again", "a new window").
- A frame's set-up named in its parts: the screen readers' tree, the drawing begun, and each
  hook of `beginFrameHooks` of a millisecond or more by its name -- "frame: set up: jobs ended,
  their onDone", "pictures decoded, taken in", "background work done, its callbacks", "web
  pages' news", "the media session" ...; `nameFrameHook(hook, name)` names an app's own.

**From CI and the nightly**

- The terminal driver's check in a real kitty: waits for the first frame and for the change
  (files beside the program), not fixed times (CI: "the first frame: 0 magenta pixels").
- The fuzzers' finds: a Type 1 font whose string ends with a backslash (read past its end); a
  CFF INDEX's offsets kept within the file (32-bit: an overflow); a Photoshop pattern's size
  counted in 64 bits. Their inputs kept in tests/data/fuzz.
- ThreadSanitizer: Nim's own `getAllocStats` against its counters is not the kit's
  (tests/tsan.supp).
- Android: the device check's adb timed again (0.99.35's `timeout command adb` could not run);
  Android 11's emulator audited by OpenGL ES (its Vulkan stopped the emulator); Android 16:
  a web page laid under the app's picture no longer takes every Back gesture from the app (its
  callback only in a window of its own), the keyboard goes to the page's own view, not the box
  round it, and a page no longer drawn gives the keyboard back to the app.
- Retro Atelier's soak: an image in two windows (Window > New Window) counted once in what it
  holds on purpose -- a book in two windows hid 50 MB half way in, and the end's count looked
  like growth.

`test_v09936`.

## 0.99.35

Nine ideas from looking at another kit, eight things to make the kit faster and its lessons
whole, and every check CI found failing in 0.99.34 put right: a grid with columns that stay and
cells copied as a range, a calendar of several months and its own month and year pickers, a
toggle group, badges, a copy button, avatars in a row, keys drawn as keys, a description list, a
drawer from any edge, stepped charts, theme files, and the code editor asking a language server;
Vulkan's first pipelines made with the device, the system asked off the frame, dots drawn as one
command, rounded pictures without copied corners, a page's first frame counted apart, the web
engine warmed before the first page, the terminal sent only what changed, two lessons more.

**Controls**

- `grid(..., frozen = 2)`: the first columns stay where they are while the rest scroll under
  them. `cellRange = true`: a range of cells chosen -- Shift with the arrows, a click and Shift's
  click, a drag, Ctrl+A --, Ctrl+C putting it on the clipboard as tab-separated text (a
  spreadsheet's paste); `GridEvent.cells` (top, left, bottom, right) and `copied`.
  `test_gridrange`.
- `calendar(d, months = 2)`: months side by side (`calendarSize(months)` how wide); `minDate`,
  `maxDate`, `noWeekends` and `disabled(day)`: days that cannot be picked, struck through, passed
  over by the arrows. Its title, clicked, shows the year's twelve months, clicked again a dozen
  years (the arrows a month, a year there; Esc back). `test_calendarmore`.
- `toggleGroup(options, on)`: `segmented`'s look, several pressed in at once (bold, italic,
  underline); a click, Alt and a letter, the arrows and Space; pressed or not to a screen reader.
- `badge(count, max = 99)` (a count in a pill, "99+" past it, none at 0) and `badgeDot(r)` (a dot
  at a place's corner: something new there).
- `copyButton(text)`: a button that puts the text on the clipboard and shows a check for two
  seconds ("Copied").
- `avatarGroup(names, limit = 4)`: faces overlapping in a row, "+N" for the rest; the one
  clicked given back.
- `keyCaps("Ctrl+Shift+P")`: the keys drawn as keys ("Ctrl++" too).
- `descriptionList(items, columns = 2, bordered)`: labels and their values in columns, a value
  over several (`spans`); its layout kept from frame to frame, each pair one item to a screen
  reader.
- `drawer(open, deLeft, 320): body` (`beginDrawer`, `endDrawer`): a panel sliding in from any
  edge -- left, right, top, bottom -- over a shadow, the phone's safe area kept.
- Charts: `ChartOpts.stepped` (a value held until the next: lines and areas as steps) and
  `sliceGap` (a pie's or a donut's gap between slices).
- `test_newcontrols`; their pictures in docs/controls.md.

**Theme files**

- A scheme saved and read as JSON: `schemeJson(s, name)`, `parseScheme(text, s, name)` (why not,
  when not: "not JSON", "no "ink" colour"), `saveScheme(path, s)`, `loadScheme(path, s)`;
  docs/scheme.schema.json the file's schema (`SchemeSchema`, an editor's completion and checks).
  `schemeEditor` has Save... and Open....

**The code editor and a language server**

- `retroui/lspclient`: a language server -- `nimlangserver`, `pylsp`, `clangd` -- started beside
  the app (`startLanguageServer`) and asked, by the Language Server Protocol, what is wrong in the
  text, what can be typed at a place, what a word is; its answers read by a thread of its own and
  taken in by the frames (`pollServer`). `codeEdit(src, server = ls)`: the text sent 300 ms after
  typing stops, wavy lines under what is wrong (by how bad), Ctrl+Space's list (and after a ".":
  Up, Down, Enter, Tab, Esc, a click), a word's help where the mouse rests, the message too. Not
  on Android, iOS and the web. `test_lspclient` (a server of its own, tests/lsp/fakelsp.nim).

**Faster**

- Vulkan: the render pass and the first pipelines -- the ones every window's first frame draws
  with, for both of the swapchain's orders -- made with the device, from the pipeline cache,
  while the window is still being made (`vulkanEarlyPipesMs()` how long; the devicecheck's Vulkan
  line says it; `RETRO_VULKAN_EARLY_PIPES=0` or `setVulkanEarlyPipes(false)` not).
- The system asked off the frame (`offframe`'s `keptAsk`: asked on the kit's thread every so
  often or when told, the answer kept, the frame woken only when it changed): Android's picture
  in picture and its events, online every 5 s, metered every 30 s, the media session's pump. Ramsa
  TV's player poll named in its spans (downloads, the jobs' answers, media keys).
- `discs` (up to 4096, apart): one command, one quad a disc drawn by the shader, the CPU's pixels
  as they were each drawn alone.
- A fill under an opaque picture that covers its corners -- a card's photo over its ground, a
  poster's 565 --: the fill cut to the picture's edge (hidden there), the mask rounded by the
  shader (`masksByShader`), no corners copied and put back; `roundedOnce(r, corner, key, version): body` makes a rounded
  picture once and draws it from then on (`forgetRoundedOnce`).
- The frame report counts a page's first frame each time it is shown apart from the rest
  (`PageReport.shows`, `showWorkMs`, `showMaxMs`, `slowestShow`; "shown: N times" in its text): a
  first frame's work no longer counted as slow frames. The speed log's WORK line has it, and
  finds a page "SLOW TO SHOW".
- `warmWebEngine()`: the web engine started before the first page asks for it (WebKitGTK's
  thread and web process, WebView2's environment). Navigator 0.8.2 warms it.
- The terminal driver sends kitty only the part of the frame that changed (an edit of the frame
  shown) and every picture compressed (zlib, when there): a caret blinking is a few dozen bytes
  (`RETRO_TERM_EDITS=0` or `setTerminalEdits(false)` the whole frame). tests/term/kittycheck.sh runs an app in a real kitty;
  CI's Linux job too.

**Lessons**

- Lesson 22, an effect of your own and things that move: a shader drawn by every GPU and by the
  processor, a thing along a line, a shape into another, an SVG that moves.
- Lesson 23, work while the app is closed: a check every so often, the device's start, a Quick
  Settings tile, a service, the home screen's widget.

**Fixed (from CI)**

- The task manager's samples wake the window; a page of tasks checks its reminders once in half a
  minute, not each frame of the second they fall on, and copies no task to do it (the phone's
  search allocated nothing again).
- A window's own caption keeps its title inside the bar: its line, taller than the bar, reached
  into the page, and no page under it was moved by scrolling (Android's A2 on the emulator);
  `flatMiss` says what was under a view that was not one colour.
- The looks' audit allows the scheme editor's swatches (its colours on purpose).
- macOS: dark mode read from the system's preferences as they are now (`CFPreferences`), not as
  the app's defaults kept them; `test_macreal` puts the light look back after.
- GeckoView 162 has no `textContent` on a context element: asked for by reflection (Android 35's
  build; retro_geckoview 0.2.1).
- The CEF package's download: CEF's archives are .tar.xz now (retro_cef 0.1.1).
- Android's devicecheck: each adb call given a minute, each phase timed; the emulator not resized;
  Android 30's emulator drawn by OpenGL (its Vulkan ended the emulator); auditcheck's page a text
  field the tap finds, the keyboard closed before Back.
- Wayland's check waits for sway's output; the live check gives WebView2 45 s; a test of
  0.99.28's medians a hundredth more.
- CI's Linux job runs each driver's step even when one before it failed.
- The 32-bit tests run as a pool -- each started as one ends, not in fours each waiting for its
  slowest --, one that fails among the others run again alone ("flaky" when it passes then); the
  web job has three hours (its 32-bit run was cut off at two).

## 0.99.34

All of the list in one release: the app's own shaders, Lottie and SVG that move as their files
say, a path to move along and a shape made into another, the designer's keyframes, every look
checked for what it draws wrong, the iPad's pointer, Windows' shaders compiled where they cannot
stop the app, the web views told and asleep, CI on real Macs and Android phones; what Dhakira's
second brief asked -- work at the boot, a service, a tile, a picture on the home screen, the
processes of the whole phone --; and six ideas from looking at other kits: the app in a terminal,
the inspector naming the line that made a control, a feed held at its end, numbers dragged, a
scheme made from three colours, a frame read as text in tests.

**The app in a terminal**

- `RETRO_DRIVER=term` runs an app in a terminal -- over SSH, in a tmux pane, on a machine with no
  display -- on Linux, the BSDs and Termux (`term_driver`, `useTerminal`). Where the terminal
  draws pictures (kitty's protocol: kitty, WezTerm, Ghostty, Konsole) the window is its own
  pixels, each frame in the stream (to kitty itself on this computer through a file of its own);
  elsewhere two pixels a cell (▀) in 24-bit colour, the app drawn at
  `RETRO_TERM_SCALE` pixels a cell (4) and only the cells that changed written. `RETRO_TERM=kitty`
  or `cells` chooses.
- Its keys as the terminal sends them -- arrows, Home, End, Page Up and Down, Insert, Delete,
  F1 to F12 with Shift, Ctrl and Alt, Ctrl and a letter, Alt and a key, Esc alone, Shift+Tab --,
  its text as typed (UTF-8, a paste too); the mouse by SGR reports (presses, drags, moves, the
  wheel; pixels under kitty); focus in and out; the terminal's size followed; copying to the
  terminal's clipboard (OSC 52). The terminal as it was on the way out. `test_termdriver`.

**Shaders of the app's own**

- `tools/shaders.py --effect file.frag` makes an app's fragment shader -- `vec4 effect(vec2 uv,
  vec2 px)` with a uniform block of up to 128 bytes, `picture(uv)` what is under it -- into a
  Nim module (`<name>fx.nim`) with its code for every API: GLSL ES 1 and 3, SPIR-V, Metal, HLSL,
  WGSL. `drawEffect(r, effect, params)` draws it over a place of the window (`effects.nim`:
  `newEffect`, `effectBlock`, `effectInput`, `closeEffect`); on OpenGL, Vulkan, Direct3D 11 and
  12, Metal and WebGPU (`GpuBackend.effect`), its `cpu` proc where there is no GPU. One that asks
  for `uTime` asks for frames only while it is shown. examples/shaderfx.nim, examples/effects/,
  `test_effects` (and under Vulkan's validation, upright and turned).

**Motion**

- Lottie: repeaters; text layers (each keyframe's words, size, font, fill, stroke,
  justification); image layers (in the file, or beside it); the effects Fill, Tint, Drop Shadow
  and Gaussian Blur; masks' opacity and feather; luma mattes; and the expressions files carry
  most -- `loopOut`, `loopIn` (cycle, pingpong, offset, continue), `wiggle`, a value growing
  with `time` --, read from their text (no JavaScript is run).
- SVG's own animation (SMIL): `animate`, `set`, `animateTransform`, `animateMotion` (along a path,
  turned with it), from, to, by and values, linear, discrete, paced and spline timing, `additive`,
  `accumulate`, repeats and `freeze` (`parseSvgAnimation`, `svgFrame`); `retroui/svganim`:
  `readSvgAnimation`, `svgAnimation(a, w, h)` in the layout, frames only while it is shown. CSS
  animations and those begun by a click are not played.
- A path to move along and a shape made into another: `pointAlong(points, t)` (where and which
  way), `alongPath(points, ms)` a thing going along it in time, `morphPoints` and `morphed(a, b,
  toB)` one shape to another on a spring; for a canvas's `Path2D`: `pathPoints`, `pointAlong`,
  `alongPath`, `morphPath`.

**Controls**

- `dragNumber(v, speed, lo, hi, decimals)`: a number dragged across, as an editor's inspector has
  them (Shift ten times as fast, Alt a tenth); a click types in it, the arrows step it; an axis's
  tab (X red, Y green, Z blue: `axisColor`). `dragNumbers` two to four side by side.
  `test_dragnumber`.
- `schemeEditor(s, key)`: a scheme made from three colours -- the highlight, the window's, the
  text's -- with Dark (the other made from it: `darkOf`), six ready ones (`SchemeStarts`), how
  well each reads, Copy as code (`schemeCode`) and a card drawn in it; `SchemeColors`, `schemeOf`.
  `test_schemeeditor`.
- `feed` held at its end -- a chat, a log -- with `Feed.follow`: it starts at its last row and
  stays there as rows come, while it was there; scrolled up it stays put and a pill says how many
  came ("3 new", `newBelow`), a tap back at the end (`toEnd`); `atEnd`; `older` at its top, once
  until rows come. `test_feedfollow`.
- `scrollPage(key): body`: a page that scrolls, its parts in a column of a reading width.
- The newer looks' calendar is theirs (a rounded card, the month on it, the day picked a disc of
  the highlight, today a ring), the timeline's dots round, the drive bar's current drive a soft
  pill -- found by the looks' audit below.

**The inspector and tests**

- The inspector (F12) names the line of the app's code that made the control under the mouse
  ("Made at app.nim:42", a debug build's), and Ctrl+F12 opens it in the editor: `openInEditor`,
  `editorCommand` (`RETRO_EDITOR` with `{file}` and `{line}`, else `VISUAL` or `EDITOR` in the
  form its editor takes, else VS Code). `sourcePlacesOn`, `sourcePlaces`.
- `frameText()`: the last frame as text, a line a control indented under what holds it, its
  states, where it is with `places`; `matchesFrameText(path)` checks it against the text kept
  there -- written the first time or with `RETRO_TEXT_WRITE=1`, the new one beside it and the
  lines that differ when it changed. `test_frametext`.
- `tools/shots.nim` `SHOTS_AUDIT`: every example of the guide in the four looks, light and dark,
  each picture checked (nothing drawn, a light page in a dark scheme, a part as light as in the
  light scheme, a newer look in Classic's shapes) -- 2048 pictures, on CI; it no longer clears the
  guide's pictures. The guide's pictures made again (some had stood since 0.99.20).

**Dhakira's second brief**

- `harmonyScheme(accent, paper, ink, dark)`: a whole scheme from three colours, each part
  readable; `schemePair(light, dark)` the app's light and dark, following the system.
- `scrollPage` (above). Root's work (`runAsRoot`) wakes the frame when it ends -- no `wakeIn` to
  wait with --; `runAsRootNow` for work with no window.
- `onBoot` and `runAtBoot`: work after the device starts (Android's boot, a Windows logon task, a
  macOS launch agent, Linux's autostart), `runsAtBoot`, `canRunAtBoot`; `retroapk --boot`.
- `retroui/service`: a foreground service on Android -- `startService`, `updateService` (its
  notification's line), `stopService`, `serviceRunning`, `onServiceTick` (each tick, on a thread
  of its own, with or without the window) --, the app kept while it runs.
- `onTile` and `tileState`: up to three Quick Settings tiles (`retroapk --tile:"Swap=swap"`).
- `homeWidgetPicture(key, w, h, draw)`: the home screen's widget as a picture the kit draws --
  a ring, a chart, text --, in the system's light or dark, from any thread.
- `sysmon`: the processes of the whole phone with root or Shizuku (`setProcessInterval`,
  `canListProcesses`, a process's swap, package and label, `appLabelOf`, `appIconOf`);
  `packages/retro_shizuku` 0.1 (`canRunAsShell`, `runAsShell`, `shellNow`).
- Dhakira 1.2: its own scheme light and dark, swap turned on at the boot, a tile, a service
  watching in the background, the widget's ring, an Apps page.

**The designer**

- A Motion tab: a control's number animated by keyframes on a strip -- a ruler, the curve, keys to
  choose, drag and add, a play head, Play, the curve, Loop -- written as `keyframes(...)`.
- A Colors tab: `schemeEditor`, and Look: Own colors shows the page in it.

**Quicker to start, steadier**

- Direct3D's shaders are compiled in a helper process (the app's own program with
  `--retro-d3d-compile`), stopped past 15 seconds: a compiler that never ends cannot hold the app.
- Metal's libraries are compiled ahead, as the app starts; OpenGL's effect programs begun ahead
  where the driver compiles in parallel (`RETRO_GL_AHEAD=0`).
- WebView2 and WKWebView tell the kit when a page changed (its address, title, history, loading)
  instead of being asked.
- WebKitGTK: pages share one web process (`webShareProcess`, `RETRO_WEB_SHARE=0`), the second
  page ~55 MB instead of ~110; pages hidden for `webSleepAfter` (10 minutes) put to sleep; memory
  running short tells them after 20 seconds, not 60. Retro Navigator 0.8.1.
- `tools/webmeasure.nim` measured 25 ms an overlay: its own full redraw. The palette's, sidebar's
  and peek's frames are under a millisecond.

**From two speed logs: Dial's World page, Ramsa TV on a TV box**

- A dot drawn by its middle and radius (`disc`) writes four points, not a dozen: a dot matrix's
  hundreds of dots a frame were each a polygon of points written and hashed, drawn by the
  shader anyway. `discs` keeps whether its dots overlap by their places from the first: a
  clock's digits on a card that moves -- scrolled, rising as its page opens -- were sorted again
  each frame. Dial's World page: 0.32 ms a frame here, 0.09 now; its dots 0.21 ms, 0.05.
- Dial 2.19: the cities' times, offsets and days worked out once a minute, not each frame.
- A shelf's poster (`posterShelf`, `posterRow`, `logoShelf`) and a title card keep only the
  picture in their rounded mask -- the GPU's shader rounds it as it draws --; the placeholder,
  the dim and the progress line round themselves or keep clear of the corners. With them in the
  mask the GPU copied what was under each corner and put it back: Ramsa TV's home broke its
  drawing 40 times a frame, 48 ms of drawing on an Adreno 610.
- `inPictureInPicture` asks Java every 10 seconds besides the system's own notice (it was 2: one
  ask took 12.7 ms on a TV box).
- The speed log: 59, 60 and 61 Hz are one rate (it said the screen changed its rate eight times a
  minute); Vulkan's display timing's number is said beside the system's when they differ (an
  Adreno 610 says 30 Hz of a 60 Hz screen -- the frames are paced by the screen, not by it).
- Ramsa TV in the examples: a stream's probe answering no longer draws every card again (it
  marked the whole page changed, each time, as the list scrolled).

**The iPad's pointer**

- A mouse or a trackpad on an iPad: the pointer's moves (hover), the wheel and the trackpad's
  scroll, the right button; an I-beam over text.

**Tests and CI**

- macOS on CI: a real Cocoa window's menu bar (About first, Settings… with Command+comma, no
  Exit) and the system's dark mode followed (`test_macreal`). Android's emulators: the web view's
  keys, Back, the font scale, a cutout turned sideways, a mouse's I-beam (`auditcheck`).
- A fuzzer's input printed in its log; `tests/fuzz/fromlog.sh` takes them back out, a GitHub
  job's log too. The designer's registry checked on CI (`tools/gendesigner.py --check`).
- Under the sanitizers: memwatch's samples while resting, the PDF's and the report's budgets,
  the picture's waits; `## runall: minutes N` in a test that needs longer.
- New: test_v09934, test_effects, test_macreal, test_dhakirakit, test_termdriver,
  test_feedfollow, test_dragnumber, test_schemeeditor, test_frametext.

## 0.99.33

What an issue from Windows and the nightly run asked: an app that stood still as it started on
some Windows machines made to start, and every failure the nightly found fixed -- a use after free,
a read past a raw photo's end, the 32-bit run's, the fuzzers' --; the web view told by its engine
when a page changed instead of asking it, its pages put to sleep for real and when memory runs
short; and what 0.99.32 left: GeckoView's file chooser, zoom, extensions and tracking levels, the
app's shortcuts kept from a page, the designer knowing the dashboard's and the browser's parts.

**Windows: an app that stood still as it started (#15)**

- The frosted glass's shader, the box blur's and the blur's took a sample in a loop whose level
  came of its neighbours: Windows' shader compiler unrolled the loop to have them and, on some
  machines, never ended -- every app on Direct3D stood still before its first frame. They take
  their samples at level 0 (the GPU has no smaller copies of the frame anyway) and keep their
  loops (`[loop]` in HLSL); OpenGL ES 2 keeps its own, as it has no level in a fragment shader
  (`tools/shaders.py` makes it with `RETRO_GLES2`).
- Direct3D's shaders are compiled on a thread of their own from the app's start, while its window
  is made, and the device takes them ready; one that takes 15 seconds passes Direct3D over for the
  next API -- and this version's next starts skip it at once (`d3d-stuck.txt` in its cache).
- The GPU's start guard read its file by words: "Direct3D 12" is two, and its stops were never
  counted -- a Direct3D that stopped the app was tried again at every start. Names are read whole.
- The hang watcher tells a start that does not answer for 30 seconds, where its thread is (it said
  nothing while an app started).
- `test_hlslcompile`, on the Windows runner: every HLSL shader compiled by Windows' own compiler,
  for shader models 5 and 4, ten seconds each at most.

**The nightly made green**

- `keptText`: a call with two -- `label(keptText(a, ...), tip = keptText(b, ...))` -- read the
  first from where the store had been before the second grew it: a use after free
  (AddressSanitizer's, on RetroBoard). Each text is kept in a place of its own; `countUp`'s too.
- The camera raw reader: a CR2 offset below 0 or past the end, and a lossless JPEG's frame header
  cut short, read past the file's end (the fuzzer's). A tag's number is kept within 2e9 either
  way and not a number is 0: `int` of a damaged float was undefined, a 32-bit program's too.
- CFF fonts: a real number kept within 2e9; a DICT read 64 KB at most and 256 font dicts at most
  (one said to run on a megabyte, read for each of thousands of dicts, took half a minute).
  FDSelect's ranges are read going up: 65535 of them over each other were two billion steps.
- An ICC profile's color table of a precision other than one or two bytes read past the
  profile's end (the fuzzer's; kept in tests/data/fuzz, read again by test_v091).
- A mail's date: a zone of more digits than four is no zone (one of 19 overflowed).
- NIF: trees 500 deep at most (a 32-bit program's stack ran out first).
- A Photoshop pattern's lengths, channel count and rectangle checked before they are added up: a
  32-bit program's sum overflowed (the fuzzer's).
- Retro Atelier: a book's window closed after its Export, Print Booklet, Booklet or Save PDF
  dialog stayed in memory with its page -- the dialog kept the book (an hour of random input on
  CI ended with three images closed and still held, 400 MB). So did the artboards' names, Print's
  dialog, Text Wrap's handle and the 360 view's source. `test_photoleaks` opens each on a book.
- The fuzzers read a JPEG's or a WebP's head and skip its pixels past 16 million: a few bytes
  saying 16383 x 16383 took more than ten seconds each under the sanitizers.
- Retro Atelier's frames kept each layer's box by its address: a new layer at a freed one's place
  took its box, and a frame's pixels were moved away (the 32-bit run's). By its uid now.
- HTTP with the curl command -- where libcurl is not, a 32-bit program's -- gives `onChunk` the
  body as curl writes it, not whole at the end.
- Tests: random 32-bit pixels made to fit a 32-bit program; the time a test allows under the
  sanitizers raised where they took longer; a feed's finger tried again on a busy machine; the
  off-screen EGL context let go of at the end (Mesa's blocks were "definitely lost").

**Quicker, lighter**

- An engine that says when a page changed is asked then -- and every 5 seconds -- not every second:
  WebKitGTK's (`webNativeChanged`), Android's WebView (`systemRelays.webChanged`), GeckoView's,
  and a package's engine with `told`. Retro Navigator left alone: 9 frames in 3 seconds, from 19.
  A page at rest is no longer pictured every 10 seconds.
- `webSuspend` with WebKitGTK puts the page to sleep for real: its history and place kept, its
  view and web process let go (`WebEngineProcs.sleep`) -- some 100 MB a page; it comes back where
  it was. A tab behind is only paused, as before.
- Short of memory (`onMemoryPressure`), the pictures of pages not drawn this second are let go,
  and pages hidden a minute -- every one hidden, when it is critical -- put to sleep.
- A `videoView` not drawn and not playing -- on a tab behind -- lets its player go when memory
  runs short (GStreamer's pipeline and its decoders, Media Foundation's, AVFoundation's) and opens
  again where it was when drawn; `videoPlayersOpen` counts the players open. The Control
  Gallery's System tab kept 13 MB so for the rest of an hour's soak.
- The gauges glide only while someone is at the app (`liveMs`), as the dashboard's parts; the
  plain gauge makes no text each frame for its id.
- Measured (`tools/webmeasure.nim`, WebKitGTK drawn by the processor): the first page 273 MB with
  the engine's own processes, each page after it about 105 MB, eight pages 1,034 MB -- 302 MB
  with seven of them asleep. A frame over a page: 4.3 ms of the processor with the command
  palette, 1.4 ms with the sidebar, 6.3 ms with a peek window and its page.

**Controls**

- `sortableList`: Alt+Up and Alt+Down move the chosen row (and what is in it) a place, a screen
  reader told where.
- `commandPalette(busy, version)`: results that come later are ranked as they come, the chosen
  one kept chosen; a line crosses under the field while more may come.
- `webAppKeys(["Ctrl+L", "F9"])`: the app's shortcuts stay the app's while a page has the
  keyboard -- WebKitGTK, Android's WebView and GeckoView keep them from it and the app has them
  (`hotkeyPressed`). `webAppKeysText` says them as Android's key codes.
- `webCapabilities` says `wcZoom` and `wcFileChooser`; `WebNativeState` carries a file input
  pressed (`fileAsked`, `fileMultiple`, `fileAccept`) and the app's shortcuts pressed (`appKeys`).
- Retro Designer knows the dashboard's and the browser's parts: `surfaceCard`, `ringProgress`,
  `statTile`, `trendChart`, `sidebar`, `sortableList`, `commandPalette`, `peekWindow` and the rest
  are in its registry and drawn on its canvas. The registry is made again whole: the guide's
  examples since 0.99.19 in the Widget Box (242), `ninepatch` and `speedlog` among its modules, a
  call whose result is `lent` given its first argument in a variable (C has no address of a
  converted value: `countUpAt(Id(...))`).

**GeckoView** (`retro_geckoview` 0.2.0)

- A page's file input asks the system's picker and gives the page what was picked.
- Each tab's zoom (`webZoom`), by the built-in extension.
- Extensions: `geckoExtensions`, `geckoInstallExtension(url)` (an .xpi; it gets what it asks
  for -- ask the person first), `geckoRemoveExtension`, `geckoEnableExtension`.
- Tracking protection's level, every page: `geckoTracking(gtOff | gtStandard | gtStrict)`.
- It tells the app when a page changed, and keeps the app's shortcuts from its pages.

**Examples**

- Retro Navigator 0.8: its shortcuts its own over a page; with GeckoView, Options > Web Engine >
  Tracking Protection (Off, Standard, Strict) and Extensions...; tabs asleep free their engine's
  memory on Linux too; its handbook tells the sidebar, Split View, the palette, peeking at a link
  and the keys.
- `tools/webmeasure.nim`: the web view's memory a page and its frames under the overlays.
- CI's smoke run on Linux starts Retro Navigator and Dhakira too (`RETRO_SMOKE_MORE`).
- The Control Gallery writes a memory log under `tools/soak.sh` (`RETRO_MEMLOG=1`): what it holds
  every 20 seconds, the tabs shown since, the memory's parts -- a soak's growth names its tab.

## 0.99.32

What building Dhakira -- a memory monitor with real swap for rooted phones -- asked of the kit:
its seven findings fixed, the parts it drew by hand made controls of the kit's, in every look,
light and dark; and the web view made able to carry a tablet's browser -- many pages, pages
asleep and woken, find in page, each request's rules, each page's settings, GeckoView beside the
system's engine -- with Retro Navigator carrying it all in its 1995 dress.

**From Dhakira**

- `retroapk` passes `-d:useFork` itself: `std/osproc` (an app that runs a command) built for
  Android with no `.nims` beside it -- Android before 9 has no `posix_spawn`. BUILDING says so.
- A bottom sheet's content stands as far in from its sides as a table row's words do.
- Harmony, dark: a segmented choice's chosen part is a soft pill of the chosen place's color
  (`flatChosen`), its label in it -- it was the card's face on a track of nearly the same; an app
  no longer sets `segmentStyle` each frame for it.
- A `segmented` given no width in a `tableGroup` fills the row (`pushFrame(filled = true)`,
  `columnFilled`).
- `rangeBar` and `gauge` drawn flat in Harmony: rounded cells and round-ended bands, no outline,
  no shadow under the knob; bands given no color take the scheme's good, warn and bad. Their
  numbers kept, not written each frame (Glass made them each frame too).
- `row([-1, 0]): space(0); button(...)` puts the button at the row's end: `space(0)` in a row of
  widths is that column's cell, left empty (it took no cell: the button took the wide one).
  `row: spring(); button(...)` stays the other way. Retro Photo's dialogs had the same.
- A test's run (`RETRO_TEST=1`, `setTestMode`) keeps nothing: `restoreState` gives the default,
  `writeStates` writes none.

**A dashboard's parts** (`retroui/dashboard`, every look, light and dark, CPU and GPU, read by a
screen reader, named for RETRO_SCRIPT, nothing made at rest -- `test_v09932` draws them all in
each)

- `surfaceCard(title): body` -- a card as tall as what is in it; `cardTrailing:` a control at its
  title's end; `beginSurfaceCard(pad, corner, tint, onTap, elevation)` for the rest, its `Hit` from
  `endSurfaceCard`. `cardFace(r, ...)` the look's card face for a box of one's own; Harmony's has a
  shadow only with an `elevation`.
- `ringProgress(value, lo, hi, ...)` -- a ring to its value, a thinner one inside (`inner`), its
  number counting up the first time, a label and a caption, round ends or cut, a color turning
  to another and a glow; tapped, its `Hit`; a progress bar to a screen reader, with its value.
- `statTile(label, value, frac, color)` -- a tile of one number with a meter, folding in an
  `adaptive` row; a number's own form glides to it.
- `legendDot(color, title, detail)` -- what a color is, cut with "..." to its cell.
- `meterBar(frac, color, h)` -- a thin bar gliding to its value; `drawMeter` for a place of one's
  own; `tableRow(..., meter = frac, meterColor = c)`.
- `trendChart(values, lo, hi, version = n)` -- the last values on a fixed scale, smooth, a soft
  fill fading down, a light grid, a dot on the newest, gliding left a step as each value comes;
  the GPU's shapes, no picture kept.
- `busyBar(shown)` -- busy with no end known: 3.1's blocks crossing a sunk box, the newer looks' a
  capsule; frames only while it can be seen; still with less movement asked. `spinner` drawn in
  Harmony as an arc of the accent going round, and read by a screen reader as "Busy".
- `noticeCard(glyph, title, text, kind)` -- something worth knowing, as tall as its words, tinted
  by its kind.

**Movement**

- `risen(i): body` -- a part coming in as its page opens, up a little from clear, after the ones
  before it; timed from the page's opening by itself (`pageOpened`, `notePageOpened`: a
  `bottomNav`'s or `navRail`'s place, a page pushed), standing still with less movement asked
  and while its page goes. `risen(i, rfRight)`, `rfOpen`; `beginRisen` for its time and distance.
- `bottomNav(..., transition = ptSlide)` and `navRail(..., transition)` with `navPages(page): body`
  (the page drawn `navPage`): the page going and the page coming drawn together for a page's
  movement, faded or slid the way the places are in order; the one going takes no input.
- `countUp(value, decimals, suffix)` -- the text of a number gliding to it, kept, written in its
  own room as it changes; for `drawTabular`.
- `beat(key)` and `pulse(key, ms)` -- one beat, 1 to 0.
- Live values rest when the app is left alone: `restingMs()` is how long nobody has been at it,
  `liveMs(ms)` the glide's time while someone is and 0 after two seconds -- `countUp`,
  `ringProgress`, `drawMeter`, `trendChart` and `pulse` take it, so a monitor left on a table wakes
  once a sample (Dhakira: 6 frames in its 3 s untouched, from 132). `animatedAt(..., 0)` is there
  at once.
- `arc(..., to = color2, glow = n)` -- an arc turning from one color to another, a soft light round
  it; arcs, on the CPU and the GPU alike.

**The system**

- `runAsRoot(key, command, why)` and `canRunAsRoot()` (`retroui/admin`): a rooted Android's `su -c`
  off the frame, answering as `runAsAdmin` does; a computer's administrator elsewhere (`sh -c`,
  `cmd /c`). `runAsAdmin` still answers `adNone` on phones.
- `sysmon`: a sample wakes the window's frame as it comes (`sampleWakes`, on); its memory's own
  numbers where the system lets them be read -- `memInfo` (the kernel's lines), each swap area,
  the swappiness, zram's size, what it holds and its algorithm, the memory's pressure (PSI) --,
  and Android's own view of it (`lowMemory`, `lowThreshold`).
- `openSystemSettings(sspMemory | sspStorage | sspDeveloper | sspAppDetails | ...)`: the system's
  settings at that page (Android's intents; a memory page where the device has one, else the
  developer options; macOS, Windows their pages; iOS the app's).

**A browser's web view**

- One engine interface for them all (`WebEngineProcs`): besides showing, loading, the history and
  the input, now `restore`, `find`, `setting`, `rules`, `inject`, `caps` and `place`; `useWebEngine`
  picks the engine of every page as the app starts (`webEngineNames`).
- Pages asleep: `webSuspend(key)` lets a page go, its history and place kept (`webSuspended`);
  shown again, or `webRestore`, it comes back as it was. Android: its WebView's state kept, the view
  destroyed.
- What a page says, the same from every engine (`WebEvent`): its icon (`favicon`), how safely it
  came (`security`), the windows it asked for (`windows`, the app opening them as tabs or not), a
  long press's or a right click's `menu` (a link, a picture), find in page's count
  (`findCurrent`, `findTotal`), a download's name, type and size.
- `webFind(key, text, forward)`, `webFindClear`; `webRules([WebRule(pattern, action, to)])` --
  each request allowed, blocked or sent elsewhere; `webInject([WebInjection(site, js, css,
  atStart)])`; `webUserAgent`, `webDesktopMode`, `webForceDark` (Android 10 and later),
  `webProfile(key, profile, private)` where the engine keeps cookies apart; `webCapabilities()`
  says what the engine has here (Android's WebView: no profiles).
- `webInfoState(info)`: the Android glue's way of telling a page's state, for a package's engine.
- `retro_geckoview` (packages/retro_geckoview): GeckoView as an engine (Android, arm64) -- one
  GeckoRuntime, a GeckoSession a page, drawn by GeckoDisplay into a surface the kit lays out
  (not GeckoView's View), touches, the wheel, keys and the on-screen keyboard given to it; its
  delegates told as the WebView glue tells; profiles (`contextId`), private pages, tracking
  protection, a built-in web extension for the app's scripts, styles, each request's rules and
  the pages' icons. Its Java is built against GeckoView from Mozilla's Maven
  (`build-dex.sh`); the APK takes GeckoView with `retroapk --maven`. `retroapk` puts a Java
  folder's `assets/` in the APK (the extension's).

**A browser's parts** (`retroui/shellparts`, every look, light and dark)

- `sidebar(open, width): body` -- folds away, takes the width it is dragged to; `sidebarSwipe(page,
  count)` its pages swiped between; `sidebarRect()` where it is.
- `sortableList(rows, sel, closable)` -- rows in sections and folders dragged into another order,
  into a folder under an open one; `SortEvent` says what happened.
- `commandPalette(open, query, items)` -- one field, tabs, history and commands found together,
  ranked by how well each matches and its weight; Enter with nothing found gives what is typed.
- `peekWindow(open, expanded, title): body` -- a window over the page, made whole or dismissed.
- Two panes with a bar dragged between them: `split` and `vsplit`, as they were.

**Found on the way**

- A card in Glass and Gloss made a closure each frame the pointer was near it (`rimLight`'s light):
  none now. Harmony's table group headers were written in capitals each frame: kept.
- `runAsAdmin`'s worker and the frame raced on Nim's channel growing as the first command was sent
  (its size read unlocked; ThreadSanitizer named it as `runAsRoot` was tested): the channels grow
  before the worker starts. `test_v09932` joins the nightly ThreadSanitizer run.

**Examples**

- [examples/dhakira.nim](examples/dhakira.nim): Dhakira, the memory monitor, on the kit's
  new calls: its ring, tiles, trend, legend, meters, busy bar and notice the kit's; its root
  `runAsRoot`, its kernel numbers `sysmon`'s; its pages rising in and sliding; no `.nims`; 326
  lines (494 before); nothing made at rest, a frame a sample when left alone.
- Retro Navigator 0.7: in its 1995 dress, the tabs down a sidebar (F9) dragged into order with
  their pictures on its second page, two tabs side by side (Ctrl+\\), the command palette (Ctrl+K),
  a link peeked at, tabs asleep woken where they were, find in page counted, a page's new window a
  tab, and Options > Web Engine: the system's, or GeckoView with `-d:navigatorGecko`.

## 0.99.31

Nim 2.4.4 or newer only; what was left deprecated, gone; every failure of 0.99.29's and
0.99.30's CI runs looked into, and fixed where the kit or its checks were at fault; and what
building Reel -- a photo strip that bends at its sides -- found, with Reel as an example and a
lesson.

**From Reel**

- A control of your own lost a finger's drag: `interact` gave `dragging` with the mouse, but a
  finger that moved past a few pixels started the page's pan, and the control's press was
  dropped. `interact(id, r, drags = true)` keeps it, as a slider does (`ui.dragsActive` while it
  is held); `dragSnap` uses it -- it had the same fault on a phone. The skill's recipe of a
  control of your own takes it, and the common mistakes in the skill's controls and device notes
  name it.
- It could not be seen on a desktop: a script's drag with RETRO_TOUCH=1 is a finger's now (past
  the slop it pans, unless the control keeps it) -- `test_fingerdrag` drags a control of its own
  both ways.
- `drawBitmapMesh(b, cols, rows, pos, tex, tints, alpha, smooth)`: a picture over a grid of cells
  whose corners are `pos`, each cell two triangles -- bent, curled, round a cylinder, leaning in
  perspective --, each corner's tint mixed across (a shade, a fade). One command, one draw on the
  GPU (OpenGL, Vulkan, Direct3D 12 and 11 checked; Metal and WebGPU draw the same vertices); the
  CPU draws the same pixels -- each whose middle is in a triangle, an edge two share drawn once.
  Reel had cut each photo into 2 dp slices with `drawBitmapPart`: 1,900 vertices a frame, its
  edges steps. `test_mesh`; the guide's page on canvases.
- `flung(hit, step, pitch, 0 .. last)` (`retroui/motion`): a value dragged along steps, a third
  of the way past the ends, thrown and sprung to the nearest step -- the step the app's, set it
  to go there --, frames asked for only while it moves. `dragSnap` was for a box and points.
- `photoPicture` on Android: the system's decoder straight to pixels (BitmapFactory through the
  glue, a content:// address read as it is), not a PNG made in Java, sent as base64 and decoded
  again. `photosJob(most)` and `photoPictureJob(p, side)`: the two on a worker thread; iOS's
  picture handler's state is each thread's. `docs/system.md` shows the pattern.
- `color(r, g, b, a)` takes ints too -- numbers from a calculation --, each kept to 0 .. 255.
- `retroapk --path:DIR`, as `nim c`'s (it needed `--nim:--path:DIR`); `--help` says it.
- The skill: a whole window drawn by hand, `setBareWindow()` and `canvas(0, remainingH())`,
  beside the recipe of a control of your own.
- [examples/reel.nim](examples/reel.nim): the photo library as a strip flat in the middle that
  bends away into a narrow neck at both sides -- Reel as it was written, on the new calls:
  `drags = true` in place of setting `ui.dragsActive` by hand, `flung` in place of its own spring,
  `drawBitmapMesh` in place of 2 dp slices (smooth edges where the slices showed stripes),
  `photosJob` and `photoPictureJob` in place of its own jobs; nothing allocated at rest (and in
  the at-rest check). [Lesson 21, A strip that bends](tutorials/21-reel/) teaches its parts in
  three steps.

**Nim 2.4.4 or newer**

- `retroui.nimble` and the apps `retrokit` makes require Nim 2.4.4: the kit is made, tested and
  released with it. CI's Nim 2.2.6 job is gone, and with it the return check (its tool) -- the leak it
  kept away (`return x` after `result` was set) is fixed in 2.4. `tools/writecheck.py` and
  `tools/addcheck.py` stay: 2.4 still leaks the first value of a `var` given in a loop, and an
  `add` that reads its own seq from its end.

**Gone (deprecated before)**

- `takePress()`, the old form since 0.99.4: a call to it says as it builds what to write --
  `takePressIn(r)` for a control's own presses, `takeAnyPress()` for a press anywhere (the same
  as `takePress()` was, without the warning).
- `RETRO_WINDOW_SURFACE` and `setWholeWindowSurface`: Android's views are in the picture always
  (`viewsInPicture()` is true on Android, false elsewhere).
- A photo layer's `hiVer` and `hdrVer`, kept for old code and never read.
- `matte` as a look's name (`RETRO_LOOK`, a saved look): Glass since 0.87. `vkgl` in
  `RETRO_GPU_API`: since 0.99.6. Each in `docs/api-breaks.txt` where an app would miss it.

**The CI's failures**

- The examples at rest (CI's test job): Now Playing made 957 allocations in its 120 frames, Dial
  476, the report and the mail wizard showed a dialog. The script's `frames:` counted every
  frame, those that changed the screen too -- a clock turning over, a song's place moving -- and
  left out the last; it counts now as RETRO_STRICT does, only the frames that changed nothing
  (`frameChangedScreen`), and says how many changed it and what they made. `tools/restallocs.sh`
  closes the dialogs it opens by their buttons, settles, and takes the smaller of two windows of
  120 frames: Nim's count is every thread's, a worker's one allocation not the frame's.
- test_docfs on Nim 2.2.6, and in ThreadSanitizer: a worker listed a folder after the program's
  globals were gone. `backgroundQuiet()` -- what was asked and not begun dropped, what runs waited
  for -- runs as the app ends; the test harness's clock is read and moved atomically. The nightly
  run checks test_docfs under ThreadSanitizer, and test_v09931 -- thirty folders listed at once:
  two of the background's askers raced on whether the other apps' folders were read yet
  (`docRoots`), now read under its lock.
- Direct3D 12 on CI's runner (WARP, its debug layer): a second start crashed in
  `LoadGraphicsPipeline`, the exit in `Serialize`. A pipeline library reads the bytes it was made
  from as it goes, not a copy: the kit gave it the Nim side's string, freed as the call returned.
  The bytes are kept with the library now. test_golden, test_gpubudget, test_v09910, test_under
  and test_canvasgpu crashed so.
- test_canvasgpu on Metal and Direct3D: its rectangles-as-records check is OpenGL's (the others
  draw no records); there it is said, not failed.
- iOS: the Metal backend's presented-time handler is called through the runtime -- iOS's SDK in
  Xcode 26 did not declare it, and the iOS build failed.
- The headless tests on Windows and macOS: test_timezones read Android's time zones where there
  is no `/usr/share/zoneinfo` (Windows: left out, said); test_keys -- macOS's Option+Delete goes
  to the word's end and leaves the space; test_simdkit -- clang on arm64 joins a multiply and an
  add into one (fused), a hair from the plain loop's numbers: built with `-ffp-contract=off`.
- The web: Chromium's software WebGPU (SwiftShader, Chrome 153) draws the kit's start-up test
  wrong at every load since 0.99.8 pinned Playwright 1.63.0 -- the kit refuses it and draws with
  WebGL 2, as it should. The WebGPU checks say so (SKIP, a warning) and still compare the frame
  drawn by what it fell back to.
- Performance: Windows' bench gave no numbers at all since 0.99.19 (each scene stopped at 120 s,
  the job cancelled at 90 minutes): the runner's only adapter is WARP; drawn by the processor
  there now, as the smoke and drive runs are. `tools/bench.py` takes a scene's numbers as they
  are printed, stops a run still going 10 s after them (said, its numbers kept), and says the
  last words of one that printed none. A scene that got worse is run as many times again each
  way before it fails the job: macOS' gallery, 1.53 -> 1.77 ms one push, was its noise. On a
  phone and in a page the slowest frames are worse only when later by more than a frame: one
  missed beat, 16.7 -> 33.3 ms, came and went from scene to scene, push to push.
- The memory soak: the feed on Vulkan (lavapipe) moved between three levels some 7 MB apart, its
  lowest seen once in the middle third, and its floor "rose" 6.6 MB a minute (0.99.29: -6.5). A
  leak lifts the floor and the ceiling both; the smaller rise of the two is taken now (24 KB a
  minute here).
- Android's emulator: the device check's runs of one part -- the posters drawn by Vulkan, the A/B,
  the first frame -- never ran as asked: `DEVICECHECK_ONLY` was not a RETRO_ setting, and the
  activity passes those alone. `RETRO_DEVICECHECK_ONLY` now. The emulator froze in two runs of
  three during the device check, at the window's resize with a video under the drawing (its
  decoder is the host's): there a web page is under it (`RETRO_DEVICECHECK_VIDEO=0`, the script
  says it), and after each check the emulator is asked if it still answers -- one that does not
  is said once and the job ends in its time, not cancelled at 90 minutes.
- A scrolled view whose pixels cannot be moved says why in `scrollMoveWhy` -- more than one flat
  color under it, the page mirrored, a GPU picture, a blur or glass in it: the emulator's A2 said
  "0 times" and no reason.

**Not fixed**

- Reel on a phone: its drag (now `drags = true`) and its photos read through the decoder were
  checked here -- the drag through a script's finger, the photos on a computer, the APK built --,
  not on a device.
- A2 on the emulator (the posters' pixels moved 0 times, the same pixels as drawn whole): it
  passes on Linux's lavapipe and llvmpipe and drawn by the processor, touch or not, in every look;
  the next run says why.
- WebGL 2 on a canvas WebGPU took and lost: a canvas keeps the first kind of context it gives.
- Windows' runner drawing the bench by its GPU (WARP): why it gave nothing is not known yet --
  the bench says its last words now.
- iOS's build and the macOS tests are not run here: CI says.

## 0.99.30

When frames reach the glass, now on Windows and Apple's systems too; the kit's finger prediction
on a web page, and a canvas drawn past the page's compositor; the headless tests on Windows and
macOS in CI; a guide page and a lesson on speed, memory and latency.

**When frames reach the glass: Windows, macOS, iOS**

- Direct3D 11 and 12 read DXGI's frame statistics against each frame's present count
  (`dxgiglass.h`, one for both): `inputToGlassStats`, `toGlassStats` and the frame report's
  "input to the glass" on Windows, where Android and Wayland had them. A swapchain of the flip
  model (what the kit makes from Windows 8 on); an older one in a window has no statistics, and
  nothing is told, as before. On Nim's clock as Windows has it (the counter times 10^9 div its
  frequency, whole numbers): the glass times and the inputs' on one clock.
- Metal: the drawable's `presentedTime` (macOS 10.15.4 and iOS 10.3 on), told on a thread of
  Metal's, on Nim's clock through Core Animation's (how long ago, now). A drawable not shown -- a
  newer one in its place --: never.

**A web page**

- The page's pointer events carry the browser's time of each (`timeStamp`: performance.now()'s,
  the program's own clock): the inputs timed by the system on the web too
  (`inputToScreenStats().fromSystem`, their wait in the page counted), and the kit's finger
  prediction runs there -- it goes by the system's times of a finger's places, and the page gave
  none. The browser's own prediction (`getPredictedEvents`, Chromium's) is not taken: the kit's
  reaches as far as the frame will take to the glass, on every system the same.
- `setLowLatency(true)` (or the page's RETRO_LOW_LATENCY=1) reaches the page: its canvas
  `desynchronized`, drawn past the page's compositor where the browser has it -- WebGL 2 and 2D,
  also in the worker that puts the frame.
- The page's comment said every sample the browser joined into a move was handed over; the newest
  is, with its time (the driver joins a frame's moves into one anyway).

**CI**

- The headless tests on Windows and macOS (`desktop-tests`): CI only built the tools there. The 44
  of the kit's own logic -- layout, text, the keys, Undo, threads, the timer, the SIMD paths, the
  0.99.28 and 0.99.29 checks -- that pass built with MinGW and run under Wine here; of the 53 tried,
  the rest want Linux's paths, Python or Nim at run time, the system's own Recycle Bin, Windows'
  UI Automation (Wine has none) or a quiet machine's speed (test_charts' 100,000 points), and stay
  on the Linux runner's list. macOS runs the same 44, not tried here.
- "On real phones" (Firebase's robo run) ran without pipefail, `tee` after it: a run that failed on
  the phones passed the step. The other piped steps were read one by one: the device checks read
  `PIPESTATUS` themselves; `ccache -s | head` and the lookups through `grep | head` must not fail
  a step, so pipefail is set where it is wanted, not on every workflow.
- The nightly run makes Vulkan's device lost and made again twenty times (test_vklost, under
  xvfb): it hung once in 0.99.29's checks, in 40 runs, and not again.

**The guide and a lesson**

- [Speed, memory and latency](docs/guide/speed-memory-and-latency.md): how to measure first (the
  frame report, a trace, `speedLog`, the lag numbers, where each system says when frames reach the
  glass), every latency switch with what it costs, the first frame, the memory, a frame that does
  little.
- [Lesson 20, Fast and light](tutorials/20-fast-and-light/): one small app measured, its frame at
  rest from 178619 allocations in 120 frames to none, then the lowest lag under a finger, measured
  both ways.

**Measured: Vulkan's memory at rest**

- The bench's rest scene on lavapipe: 154.6 MB on Vulkan, 110.7 on OpenGL (llvmpipe). Of Vulkan's,
  the kit's own memory of the device is 5.0 MB (8 allocations); the rest is lavapipe's -- its
  library (20.5 MB against llvmpipe's 11.1), its unnamed memory (20.1 against 2.8), and some 2 MB
  of compiled code in the heap for each pipeline (without the four of instancing 34.2 MB of heap,
  not 43.3). A GPU's pipeline is a few KB: nothing of the kit's to cut. `RETRO_BENCH_FACTS=1`
  prints the memory's parts at rest (`tools/bench.nim`).

**Not done**

- Android: each frame told which refresh it is for. The NDK names a frame's vsync to the system
  only through a SurfaceControl (`ASurfaceTransaction_setFrameTimeline`): the kit puts its frames
  on the window's own surface, and moving to a SurfaceControl is how the whole of it reaches the
  screen. A window's desired present time (EGL's `eglPresentationTimeANDROID`, Vulkan's
  `desiredPresentTime`) holds a frame back so it is not shown early -- Android's frame pacing
  library keeps an even beat so, below the screen's rate --; it never brings a frame sooner, and
  can only add to the lag.
- Vulkan's pipelines made on the early thread, as the app starts. They are made on every core at
  once since 0.99.18; making them before the window means Vulkan's start split in two across
  threads (the device's part -- its functions, the render pass, the shaders, the cache -- there,
  the window's here), and what it saves comes once, at the first start after an update: 0.99.29
  keeps every pipeline in the cache after. On lavapipe they are 24.7 ms of the GPU's 27.4 at the
  start, on the second frame (the processor draws the first).

**Checks**

- test_v09930 (12 checks): dxgiglass.h against a swapchain of the test's own -- a frame told, a
  frame between two reads never known, one not told after 48 frames, a counter of 3.58 MHz on
  Nim's clock.
- The web check in headless Chromium: the inputs with the browser's time of each; Chromium takes
  `desynchronized` on WebGL 2 and 2D.
- Direct3D 11 and 12 compiled with MinGW, their Nim side checked for Windows; Metal's not built
  here (no Apple SDK): read, not run.
- Direct3D 11 and 12 built with MinGW and run under Wine (its Direct3D on OpenGL): both draw; Wine
  tells no frame statistics, so nothing is told there -- as on a swapchain without them. The glass
  times themselves not seen on Windows here.
- The whole suite here on Nim 2.4.4, 358 tests: all pass. The files changed, checked for warnings
  on each system they are built for: none. The docs, names, API, return, write, add and tutorial
  checks: 0.
- Against 0.99.29 on the processor (`tools/bench.py --compare`): the same (docs/benchmarks.md).
  Vulkan's code did not change: its validation run not made again.

## 0.99.29

Lower latency, less memory, steadier. The late start and a finger's lead go by Android's own plan
of each frame; iOS frames come in step with the screen at its top rate; Direct3D tears for a game
and queues one frame; Wayland says when frames were on the glass; Vulkan draws a pen's ink on the
screen's own buffer. An app in the background lets go when Android asks; a lost Vulkan device is
made again; a thread that does not answer is written down with where it was.

**Android 13's frame timelines**

- The vsync comes with the system's frame timelines (`AChoreographer_postVsyncCallback`): the
  frame begun now, by when it must be done and when it will be on the glass. The late start
  begins a finger's frame its lead before that deadline (the next refresh before, a guess); a
  finger's lead reaches to when the frame will be on the glass, three refreshes at most (its work
  and its wait lately before). `frameTimelinesTold()`; `setFrameTimelines(false)`
  (RETRO_FRAME_TIMELINES=0: as 0.99.28); the device check says them.

**iOS: in step with the screen, at 120 Hz**

- The Info.plist `retroios` writes lets an iPhone's app go past 60 Hz
  (`CADisableMinimumFrameDurationOnPhone`): on a ProMotion iPhone every app of the kit was held at
  60. While something moves, a frame waits for the display's refresh (CADisplayLink) -- a timer
  before -- and asks for the screen's top rate (iOS 15 on), the system's rate at rest; a press, a
  release, a key at once, the moves one frame for all of them. RETRO_FRAME_PACING=0: as before.

**Direct3D**

- `setTearing` reaches Direct3D 11 and 12: frames shown at once (DXGI's ALLOW_TEARING, where the
  system lets a window; sync interval 0). `setLowLatency` gives Direct3D 11 the waitable swapchain
  of one Direct3D 12 got in 0.99.28 (flip model; a system that will not, as before).

**Wayland: the glass**

- The compositor asked when each frame was on the glass (`wp_presentation`): the frame report's
  "input to the glass" on Wayland too, the processor's frames and the GPU's -- on sway, headless,
  16.1 ms from an input to the glass, the median. The relays `shownId` and `glassNs` for a driver
  that puts the frames on the screen itself; a frame numbered as the one before (nothing new
  shown) is counted once. A frame's target time (commit timing) is not asked: it helps only a
  desktop late start, measured worse in 0.99.28.

**Front-buffer ink on Vulkan**

- `frontBufferInk` with Vulkan too (Android, after `setFrontBufferInk(true)`): the window's
  swapchain one image the screen shows as it is drawn (VK_KHR_shared_presentable_image, refreshed
  when asked), the frame drawn in its own image and copied into it; where the device and the
  window's surface can (`vulkanFrontBuffer`; the GPU backends' `gpuFrontBuffer`).

**Memory**

- An app in the background lets go when Android asks: TRIM_MEMORY_BACKGROUND tells its caches
  too (only RUNNING_LOW, RUNNING_CRITICAL and MODERATE on did), and the warning wakes the app's
  loop -- waiting with nothing to draw, it saw the warning only when it came back. The kit's own
  pause already told its caches to keep little.
- A window put away (minimized, hidden) lets go as an app in the background does.
- Vulkan's memory in blocks (0.99.26, off): the same here with blocks of 16, 32 and 64 MB as
  without (docs/benchmarks.md), left off; a phone's driver is where it could tell.

**Steadier**

- Vulkan's device lost (a GPU reset, VK_ERROR_DEVICE_LOST) is made again: the window's swapchain
  and surface destroyed, what was made on it forgotten, a new instance and device at the GPU's
  next start, the processor drawing meanwhile. Before, the kit's three tries started on the lost
  device, and the processor drew from then on. `vulkanDeviceLosses()`, the report's "Vulkan's
  device"; `vulkanLoseDeviceAt` for tests.
- Android: a frame's work that goes on three seconds without the app's loop taking its events --
  Android says "not responding" at five -- is written into the fault log the next start shows,
  with where the app's thread was (its code addresses, as a crash's): once each time, six a run,
  not while the app starts. `setHangWatch(false)` (RETRO_HANG_WATCH=0). Windows has had its own
  since 0.53 (`retroui/hangwatch`).
- ThreadSanitizer in the nightly run ("threads": ten tests whose work runs on threads). It found
  the processor's AVX2, FMA and F16C flags set by one of the work's threads as another read them
  -- read and set atomically now (`RUK_GET`, `RUK_SET`) --, and two zip archives read at once
  racing on std/times's local time (C's `localtime`, one buffer for every thread): taken under a
  lock (`retroui/zip`; docs/nim-bugs.md 10, for Nim).
- `tools/bench.py --compare` left out a scene sharing its `of` with another in the older tree's
  bench (`of "spinner", "memo":`): the memo scene is compared now.
- CI's Vulkan step ran without pipefail (GitHub's bash with no `shell:`), so a test failing into
  `tee` passed it: two had failed there unseen since 0.99.24 under `RETRO_TEST_GPU_API=vulkan`.
  test_gpubackends looked for Vulkan's pipelines under a name with the kit's version (named by the
  device and its driver since 0.99.25); test_canvasgpu checked OpenGL's kept programs on Vulkan.
  Both right now, and the step fails with any test in it.

**Ramsa TV's report on 0.99.28** (a Maleoon 920 tablet)

- Each pipeline Vulkan makes says whether the cache had it (VK_EXT_pipeline_creation_feedback):
  the first frame's span reads "(from the cache)" only when all were there, "(some not in the
  cache)" or "(none in the cache)" else, and the report's "Vulkan's pipelines at the start" counts
  both. Ramsa TV's first start on 0.99.28 read 0.99.24's cache, 103 KB, and wrote 206 KB: the
  pipelines changed since were made anew -- the 170 ms "from the cache" -- and are in it for the
  next start. A cache that does not all match is not thrown away: the driver takes what is its own
  and the rest is made, as it would be with none.
- A download list asks the network nothing while nothing waits or runs (`Downloads.tick`): it
  asked once a second, 2 to 3 ms inside a frame on Android. And on Android the answer is the
  system's network callback's (Android 7 on): `online` and `metered` no longer call into the
  system's service each time.
- The profiler's longest stretch of a container's own code is divided at every control in it,
  also one that takes no press now -- out of sight, under a dialog, a page coming in: the title
  page's row of six buttons said one stretch of 12.3 ms, "after its start, before its end".
- Frame to the glass 14.2 ms, the median, at 120 Hz: SurfaceFlinger takes a frame at the refresh
  after it is given and shows it at the one after -- not frames queued behind each other, which the
  pacing keeps from happening, so MAILBOX (a newer frame in place of one waiting) has nothing to
  replace and would not shorten it. The late start (`setLateStart(true)`), now by Android 13's own
  deadline, cuts the input's wait before the frame begins: try it with the device check's A/B.

**Now Playing 2.10.1 in the examples, and what it asked for**

- `examples/nowplaying` is Now Playing 2.10.1, its own repository's 2.8.0 to 2.10.1 taken whole
  (it was 2.7.3): the Card style, small and tall; lyrics and the artist's songs, looked up on the
  web only once turned on (`online.nim`: lrclib.net and iTunes Search, the title and the artist
  sent, nothing else); the glass's lip; a new track's cover asked for again; the card's cover
  alive; Motion, Sleep, Source and the time left. Its test's unused import left out (the kit's
  warning check).
- `MediaSession.artStamp`: moves when the session's picture does (Android: its size and sixteen
  of its pixels, else its address, else when its notification was posted; Linux: its address) --
  `sessionArt` asked once each time, not every 0.3 s while a cover is late.
- `floatingTap(r)`: a tap in `r` beside the controls while the window floats, told from a drag
  (Android: a drag never reaches the app; a desktop: the window where it was at the release).
- `wrapLines(text, width, style)`: wrapped in a style's own size, weight and font -- the lyrics in
  a large type, kept as the plain wraps are (`plainTextStyle` the style plain text is in).
- `drawBitmapFaded(r, b, alpha, radius)`: a picture laid `alpha` of it over what is there, its
  corners rounded where asked -- the GPU's turned-picture draw, unturned, no layer faded.
- `marqueeText(..., fade = 16)` (and `marquee`): its ends faded while it glides -- the right one
  always, the left once it has moved off its start.
- `literalLabel(s)`: a name from outside on a button or a segmented choice as it is, each "&"
  doubled; "&&" in a label of the app's own was already an "&".
- Already there: `gradientFill(r, top, bottom)` fills with both colors' alphas between them
  (`withAlpha(c, 0)` to `c`: a veil in one shape, not 65 rows).

**Pull request 14** (ryback08)

- The web driver's clock read into the web C library's own `struct timespec`: clang 22 takes a
  pointer of another type where `clock_gettime` wants it for an error, and the web build stopped.
  nim-lang/uirelays' open pull requests looked at: #74 (Nimony) is not one the kit needs now.

**Not done**

- A scrolled view shifted at the last moment ("late latching"): in an immediate-mode kit the
  content past a view's edge is never drawn -- a list draws the rows that show --, so a shift at
  the submit has nothing for the strip it opens. Done right, every scrolling control would draw a
  margin into a layer of its own on each GPU API. A finger's lead to the system's planned glass
  time covers the same lag.

**Checks**

- `tests/test_v09929.nim` (22 checks): the switches; Wayland's frames on the glass as a driver
  numbers them, a frame numbered twice counted once; frame timelines and front-buffer ink off
  Android, front-buffer ink going to the GPU backend that has it; a window put away letting go;
  Android's watch of a thread that does not answer, its C run here (told once each time, not while
  it waits nor while it takes its events, not while it starts); iOS's Info.plist; what Now Playing
  asked for: `literalLabel` and "&&", `wrapLines` in a style, `drawBitmapFaded`, a marquee's faded
  end, `floatingTap` beside a button and not on it.
- `tests/test_vklost.nim`: the device lost and made again, the window's pixels right before,
  meanwhile and after -- forty runs, and six under the validation layer (nothing found). CI's
  Vulkan step runs it under the layer.
- The Wayland check on sway (the processor and the GPU): all pass, "input to the glass" among them.
- Built here: Direct3D 11 and 12 with MinGW, the glue and crashlog.c with the NDK (arm64), the
  activity's Java (androiddex.nim made again). Metal, iOS and every Android part not run here.
- The whole suite here on Nim 2.4.4, 357 tests: all pass; `tools/warncheck.sh` 0 warnings in the
  kit's files; the docs, names, API, return, write and add checks 0.
- CI's Vulkan step run here as CI runs it, under the validation layer: its 16 tests and
  test_v09929, upright and turned, the window drawn straight and through its own image and with
  `RETRO_LOW_LATENCY`, `RETRO_TEARING`, both and `RETRO_FRONT_BUFFER`, test_vklost -- 53 runs,
  no validation error (the two tests above fixed, run under it again).
- The nightly's ThreadSanitizer tests here: nothing found in the ten.
- Against 0.99.28 (`tools/bench.py --compare`, the processor, OpenGL and Vulkan): the same time a
  frame, the same memory, the same first frame, nothing allocated a frame (docs/benchmarks.md).
- Now Playing: `tools/restallocs.sh nowplaying` -- nothing allocated a frame at rest; its own
  test passes.

## 0.99.28

Ultra low latency: what a touch takes to reach the glass cut where the system lets an app cut it.
On Android each touch handed over as it comes, the screen at its highest rate while a finger is
on it, the system told what each frame takes and the app's thread at the display's priority; a
finger's frames begun just before the refresh, and its lead to when the frame will be on the
glass; one frame queued for the screen at most on every API that queues; tearing for games;
front-buffer ink for a pen. What only a device can prove is said as such: the device check's A/B
tries each way on a tablet.

**Android: each touch as it comes**

- 0.99.26 found Android hands an app its touches once a refresh, batched and resampled after the
  vsync. The activity now asks for each as it comes (`requestUnbufferedDispatch`, Android 11 on):
  a move reaches the frame that is being made, not the next. On by default;
  `setUnbufferedTouch(false)` (RETRO_UNBUFFERED_TOUCH=0), `unbufferedTouchNow` at run time.
- The window asked for the screen's highest rate while something moves or a finger is on the
  screen -- the activity's display says its modes (`displayMaxHz`) -- where it asked for 120: a
  144 Hz tablet's gestures were held at 120.
- The system told what frames take (performance hints, Android 13 on): a session of the app's
  thread, its target the refresh, each frame that moved reported, so the processor's clock is
  raised before a frame is late (a gesture's first frames after a rest); the app's thread at the
  display's priority (-8, else -4, where Android lets an app). On by default; `setPerfHints(false)`
  (RETRO_PERF_HINTS=0). The frame report says both ("touch", "the app's thread").

**A finger's frames begun just before the refresh** (Android, off by default)

- `setLateStart(true)` (RETRO_LATE_START=1, or `setLowLatency`): while a finger is on the screen,
  its moves are held until just before the next refresh -- the lead what the app's frames that
  moved took lately (their 90th percentile, their wait on the screen not counted) and a margin,
  4 ms to start, grown by a millisecond each time a frame's work ended after its refresh, shrunk
  slowly as they make it -- so the frame shows where the finger is then, not where it was at the
  refresh before. A press, a release, a key at once; a refresh with no move makes no frame.
  `lateLeadNs`, `frameCostUs`, `lateHeld`, `lateMissed`; the report's "frames begun late".
- Tried on the desktop too and left out: on Xvfb, where nothing holds frames to a refresh, it only
  added lag -- a drag's newest input 8.0 ms to the screen where it took 5.2, OpenGL and Vulkan,
  and on the processor 2.1 where 0.5. Android's frames are always held to the refresh.
- The lead of what a finger scrolls (0.99.26's) reaches as far as the frame will take to get to
  the glass -- its work lately and its wait at the screen, where the system tells when frames
  were shown --, two refreshes at most (a refresh before). The submit-time shift of a scrolled view
  ("late latching") needs the view drawn past its edges: not done.
- `newestInputStats()`: each frame's newest input to the screen, beside `inputToScreenStats`'
  first -- what a frame begun late shows sooner; `tools/bench.py --latency` says it, and the frames
  begun late.

**One frame queued for the screen at most** (`setLowLatency(true)`, RETRO_LOW_LATENCY=1)

- Vulkan: FIFO_LATEST_READY where the device has it (VK_KHR_ or VK_EXT_present_mode_fifo_latest_ready,
  its feature on) -- in step with the display, never tearing, the newest frame ready shown at each
  refresh, none behind another (`pickPresentMode`, `PresentLatestReady`). Not on lavapipe here.
- Direct3D 11: one frame of latency (DXGI's three before); Direct3D 12: a waitable swapchain of
  one, each frame begun once the screen has taken the one before. Metal: two drawables, not three.
  X11: the compositor asked to step aside for a window that fills the screen
  (`_NET_WM_BYPASS_COMPOSITOR`). Built here with MinGW for Direct3D; Metal's is CI's.

**Tearing, for games** (`setTearing(true)`, RETRO_TEARING=1)

- Frames shown at once, tearing where they meet the refresh: Vulkan's IMMEDIATE (else MAILBOX),
  OpenGL's swap interval 0 (EGL on Linux and Android, WGL), Wayland's tearing control
  (`wp_tearing_control_v1`, "async") for the kit's own window.

**Front-buffer ink** (Android, OpenGL ES)

- `setFrontBufferInk(true)` (RETRO_FRONT_BUFFER=1) before the start makes the window's surface so
  it may be single-buffered (EGL_KHR_mutable_render_buffer); `frontBufferInk(true)` then draws the
  frames straight on the buffer the screen shows (with EGL_ANDROID_front_buffer_auto_refresh) -- a
  pen's stroke on the glass a refresh or two sooner; a big change may tear, so a drawing page turns
  it on while it shows. With Vulkan none: its shared presentable image needs its images' layouts
  changed, which wants a device to test.

**uirelays: nim-lang's latest merged** (724be1f)

- macOS's and GTK 4's waits return the events already queued before they pump the system again
  (upstream #73): each frame drained more pointer moves into the queue and input lagged behind --
  as the X11 and Windows waits already did.

**The device check tries them**

- `sh tests/android/devicecheck.sh APK DIR ab`: six ways now -- as 0.99.27, not paced, 0.97's lead,
  unbuffered touch, the late start, both --, each way's input to the screen and to the glass, and a
  line of what the low-latency parts did (`lowLatencyFacts`: touch, the thread's priority, the
  hints, the screen's highest rate, frames begun late and missed). Not run on a device here.

**Checks**

- `tests/test_v09928.nim` (19 checks): the switches; the present mode picked from a surface's
  modes; OpenGL's swap interval with tearing; frames that moved counted for the lead, their wait
  on the screen left out; each frame's newest input to the screen; the parts' word off Android;
  front-buffer ink none there.
- The device check built as an APK here (arm64, NDK r27c): the glue, the Java (androiddex.nim made
  again) and the Nim compile.
- The suite, 355 tests, on Nim 2.4.4: all pass, none flaky. `tools/warncheck.sh`: no warning on
  any system.
- The Vulkan window under the validation layer, as it was, with `RETRO_LOW_LATENCY=1`, with
  `RETRO_TEARING=1` and with both, drawn straight into the window and through the frame's own
  image, and test_vkpixels and test_golden: the layer found nothing.
- Against 0.99.27 (docs/benchmarks.md), both built with Nim 2.4.4, in turn: the first frame and
  the memory at rest the same on the processor, OpenGL and Vulkan (medians of eight); every scene
  of the bench the same time a frame within the noise, none allocating a frame.

## 0.99.27

Issue 12 found and fixed, the first frame sooner, what each control costs a frame measured and the
costliest made cheap, the device check able to try 0.99.26's switches each way on one tablet, a
crash of Vulkan's display timing on a Maleoon 920 fixed, and Nim 2.4.4. Each measured against
0.99.26 at one sitting (docs/benchmarks.md).

**Issue 12: a TV channel's memory growing to gigabytes**

- Reproduced with a live HLS stream of this machine's own (ffmpeg's test picture and tone, 1280 x
  720, 2-second pieces, served here), played for 8 minutes at a time on the CPU, OpenGL and
  Vulkan. 0.99.26 as it is grew some 1 MB a minute at first on the CPU (119 to 127 MB), 0.5 on
  OpenGL and Vulkan. The old path -- playbin with the old hlsdemux, what a GStreamer before 1.22
  gets -- 8 MB a minute. And playbin3 with hlsdemux2 ranked under the old demuxer
  (`GST_PLUGIN_FEATURE_RANK=hlsdemux2:NONE`, as a system may have it) 50 MB a minute, 116 to 341 MB
  in five minutes: 3 GB an hour, the issue's gigabytes and then a crash. The kit chose playbin3
  whenever hlsdemux2 was there, whether or not GStreamer would use it.
- The new demuxers -- hlsdemux2, dashdemux2, mssdemux2 -- are ranked over the old ones now before
  a stream is opened (`gstDemuxersRanked()`, `gstDemuxerRank(name)`): the same run with
  hlsdemux2 ranked NONE stayed at 116 to 120 MB over four minutes.
- What is left is GStreamer's own: 15 minutes on the CPU went from 116 to 121 MB, all of it in
  memory with no name (its threads'), and `gst-launch-1.0 playbin3` alone, no kit, from 97 to 104
  MB in ten minutes, slowing. Two malloc arenas instead of many made no difference. Without
  hlsdemux2 (GStreamer before 1.22) a stream is still played by playbin, 8 MB a minute: update
  GStreamer.
- The bench has a video scene (`RETRO_BENCH=video`, `RETRO_BENCH_VIDEO`), and `tools/scenesoak.py
  --scenes video` plays a live HLS stream it makes with ffmpeg; the Performance workflow's soak job
  plays one six minutes on the CPU and on Vulkan with hlsdemux2 ranked NONE, failing past 2 MB a
  minute. Here, four minutes: +1.2 MB a minute on the CPU, +1.8 on Vulkan (lavapipe), both
  GStreamer's first minutes; ten on Vulkan: 281 MB after the first minute, 286 at the end.

**The first frame shown by the processor while the GPU starts**

- On Linux's X11 an app drawn by the GPU shows its first frame drawn by the processor at once and
  starts the GPU for the second, asked for at once: on Xvfb the first frame came at 49 ms where
  OpenGL's came at 77, and at 66 where Vulkan's came at 97 (the median of four, the same program
  with it on and off). The window takes the GPU's surface after it. Android's window cannot be
  given back by the processor without a private call, and Windows' and macOS' are not measured
  here: there, as before. `RETRO_CPU_FIRST=0` (`setCpuFirst(false)`): the GPU's from the first
  frame.

**What each control costs a frame, and the costliest made cheap**

- `tools/controlcost.py` (the shots tool's `SHOTS_COST`): every example of the guide drawn in its
  own window, 60 frames that change nothing and 20 drawn whole -- the frame's time at rest, the
  view's alone, a frame drawn whole, the allocations a frame at rest. To find where they came from
  I counted malloc's callers by their place in the source (a small LD_PRELOAD library, not in the
  repository) and fixed them where the kit made them:
  - a chart of a table (`chart(title, kind, table, labelCol, valueCols)`) read every cell into
    numbers and labels each frame: kept until the table's cells change -- the guide's 21 charts
    3,054 allocations a frame to 219, 250 to 146 us;
  - the glyph picker copied the font's list of glyphs out of its cache each frame, and made a key
    of text for each glyph in view: 3,037 to 1, 152 to 23 us;
  - the font lists (`fontCombo`, `fontStyleCombo`) made and sorted the families and the styles
    each frame, and a text key for each sample: 1,052 to 0, 56 to 5 us (`fontsChanged` counts the
    fonts there are changing);
  - the file views wrote each line in view into a new text, the hex view three texts a byte:
    `lineView` takes `lineInto(i, s)` now, written in place (`TextFile.lineInto`,
    `HexFile.lineInto`) -- 143 to 3;
  - a code editor went through every line above the view each frame for a comment going on, and
    cut each line in view into words: its lines' colored parts found again only when its text
    changes, the words compared in place -- 66 to 6;
  - a terminal's row with right-to-left letters put in order and its runs written again each frame:
    kept by its cells, the run's letters written in place -- 78 to 0;
  - a calendar's 42 day numbers and its days' names made each frame (`DayTexts`), an agenda's and a
    Gantt chart's too, the agenda's title -- 44 to 2, 63 to 19;
  - a map's cities found by making each one's name lower case: compared in place, 102 to 18;
  - a canvas's colour read from its text each time it is set: read once (`parseColor`), 124 to 31;
  - the device model picker looked for each model's files and read its checksum's file each frame:
    every two seconds now, 45 to 4;
  - the picture cache made three texts for its key for each picture shown: written in place (a
    folder's icons 58 to 42);
  - a pager's page numbers and their tips, and a masked field's letters (two texts each): kept --
    38 to 10, 37 to 9.
  The guide's own example read a barcode every frame (1,636 allocations); it reads it once now.
  All the examples together: 2,081 allocations a frame at rest, where they made 10,613.

**The device check tries 0.99.26's switches each way on one device**

- `sh tests/android/devicecheck.sh APK DIR ab`: the device check started with
  `DEVICECHECK_ONLY=ab`, by OpenGL ES and by Vulkan, its list dragged by the script (adb's `input
  swipe`, twelve strokes) four ways -- frames paced to the display's beat or not, the scroll's lead
  from the system's times of the finger or 0.97's -- and each way's input to the screen and to the
  glass said ("ab ..."); then started six times with Vulkan's early device off and on in turn
  (`DEVICECHECK_ONLY=first`), each first frame's time. `lagStatsReset()` counts the inputs again
  from now; `framePacingNow(on)` paces Android's frames or not from now. Not run on a device here.

**Vulkan's display timing on a Maleoon 920**

- The driver says "not known" for a frame's time on the glass with a number past int64's, and the
  conversion raised RangeDefect in the middle of a frame: such a time is taken as not told now, and
  a refresh of a second or more is not taken (found on the tablet).

**Ramsa TV's channel list, Dial's Focus page**

- The channel list's 4 to 5 ms of a scroll frame comparing tiles was 0.99.24's: at 2560 x 1600 on
  Vulkan here the bench's messages spend 0.02 ms of a frame in "GPU: tiles compared" and its feed
  0.05 (0.99.25's ring of edge tiles). Nothing to change; the tablet's next log says.
- Dial's Focus page animating went from 2.0 to 4.3 ms of its own work a frame on the tablet between
  0.99.16 and 0.99.17. The frame profiler's own cost, which 0.99.17 added to, is not it: the
  bench's sidebar took 0.51 to 0.57 ms a frame with it on and off. Not seen here; the A/B's
  tablet run and the memory's parts are what can tell.

**Nim 2.4.4**

- The kit is built, tested and released with Nim 2.4.4 (CI, the APKs, the web pages); 2.2.6 stays
  in CI's matrix. Of docs/nim-bugs.md's programs under the sanitizers, 2.4.4 fixes the leak of
  `return x` after `result` was set (nim-lang/Nim#26845) and the long exponent's overflow, and
  half of the leak of a `var` given twice (the `if` cases; the loop's is still there); a thread's
  cycle buffer, `s.add s[^1] + x`, a literal array's strings in a `for` and a constructor whose
  field raises are as they were. Its other fixes the kit may meet: seq and string growth with the
  GC locked (#26782), two of ORC's use-after-frees (#26773, #26808), no huge temporaries on the
  stack (#26850 and others), a table's `clear`. The whole suite passes on it, and the warnings
  check: one warning, an unused import in examples/speed.nim (0.99.26's too), is gone.

**Checks**

- `tests/test_v09927.nim` (28 checks): the demuxers ranked over the old ones when the
  environment put hlsdemux2 under; what a table's four charts, a glyph picker, the font lists, two
  file views, a code editor and a calendar make a frame at rest; a terminal's right-to-left row
  making no more than a row of Latin letters; the file views' lines, a tab, the line ends, the hex
  dump's columns; a colour read once, right and wrong; a city by its name in any case; the stats
  counted again; the switch.
- The suite, 354 tests, on Nim 2.4.4: all pass (test_v09920 once again after docs/api.txt was
  written: the skill named `setCpuFirst` before the list had it).
- CI's Vulkan step under the validation layer, on the final code: 17 tests, 8 drawn upright, 7 in
  each of the three turns, the X11 window both ways (the first frame the processor's) -- the layer
  found nothing. Two stop at a check of their own here, test_canvasgpu's programs and
  test_gpubackends' pipelines kept on the disk, and 0.99.26's stop at the same checks on this
  machine: its lavapipe's, not this release's.
- Against 0.99.26 (docs/benchmarks.md), both built with Nim 2.4.4, in turn: the first frame by
  OpenGL 80 ms where it came at 114, by Vulkan 83 where it came at 112.5 (medians of eight),
  Vulkan's memory at rest 130.7 MB against 135.3; every scene of the bench the same time a frame
  within the noise on the processor, OpenGL and Vulkan, none allocating a frame -- the gallery
  and the paths a little quicker; what the comparison flagged (Vulkan's type, OpenGL's Lottie)
  the same when run again in turn.

## 0.99.26

Speed, memory and lag, made better and steady: what the last releases could not say without a
phone -- the lag a person sees, which part of the memory grows -- now said by the device itself;
Vulkan's device made while the app starts, the scroll's lead from the system's own times of the
finger, frames paced to the screen on Android; Vulkan's memory in blocks for a driver that needs
it; and CI holding the slowest frames and memory that keeps growing. Each measured against
0.99.25 at one sitting (docs/benchmarks.md).

**The lag a person sees: an input's time to the glass**

- Where the system says when each frame was on the screen -- Vulkan's VK_GOOGLE_display_timing
  (Android's drivers have it), Android's EGL_ANDROID_get_frame_timestamps for OpenGL -- each frame
  shown is numbered and its time on the glass read back: `inputToGlassStats()` and the frame
  report's "input to the glass" count from the system's time of the input to the light leaving
  the screen (the screen's queue, the compositor, the display included -- "input to the screen"
  ends where the frame is handed over); `toGlassStats()` and "a frame given to the system, to the
  glass" say how long a frame waits at the screen. Vulkan's refresh as the display timing says it
  goes into the report too. `RETRO_VULKAN_TIMING=0`, `RETRO_GL_TIMING=0` (`setVulkanTiming`,
  `setGlTiming`). Desktops (Mesa's X11 and Wayland, lavapipe) do not tell: nothing changes there.
  Not run on a device here; the device check says it.

**Frames paced to the screen on Android**

- Read before changing it: Android hands NativeActivity its touches once a refresh (batched and
  resampled by the system, a Java thread after the vsync), so a frame started later would show an
  older touch, not a newer one -- the plan's "draw as late as possible" was not made. What was:
  while something moves, a move that comes between two beats waits for the next with the others
  (it made a second frame in the same refresh, queued at the screen behind the first); a press, a
  release, a key still at once; and at the beat, a finger on the screen whose moves of that refresh
  are not there yet is given a moment for them (a quarter of a refresh, 2 ms at most), so the
  frame shows where the finger is now, not where it was a refresh ago. `RETRO_FRAME_PACING=0`
  (`setFramePacing(false)`): a frame for each move, as before. Not run on a device here.

**A view a finger scrolls, kept with where the finger is going -- by the system's times**

- Content a finger drags has been shown a little ahead of it since 0.97 (its speed as the frames
  took it, 8 ms on, 24 points at most). Where the system says when the finger was at each place
  (`Event.moveUs`: X11's, Wayland's, Android's, the latest of the moves joined into one), the lead
  comes from those times now: a line fitted to the finger's last 32 ms (`retroui/predict`), the
  place a refresh on (8 ms at most) counted from the system's own time of it -- the time the system
  and the kit held the touch included --, none once the finger turns back, slows to a third, stops
  (24 ms with no move) or lifts. Without the system's times, as before. `fingerAheadPx` says how
  far; `RETRO_TOUCH_PREDICT=0` (`setTouchPrediction(false)`): the lead as before. The plan to draw
  the finger's own place ahead was made first and taken out: the suite's finger-painting test found
  the last dot drawn past where the finger lifted, and the latency test the drag 74 points ahead
  -- the old lead and the new one on top of each other. A stroke, a drag, a slider have `ui.mx`,
  `ui.my` as the system said.

**Vulkan's device made while the app starts**

- The instance and the device are made on a thread of their own from `startApp`, while the
  window opens, the fonts load and the first frame is laid out -- Ramsa TV's first frame waited
  52.7 ms for the device after all that. The frames' start waits for the thread; the loader's
  drivers are told on the app's thread and taken out of the environment after (a `setenv` while
  another thread reads is a crash). The GPU's start guard says "starting Vulkan" while the thread
  works and is taken off once it ended, so a start the system ends meanwhile is not counted
  against Vulkan. On lavapipe the first frame came at 123.5 ms, the median of ten, where 0.99.25's
  came at 133.5 and this one with it off at 144 (the device took 48 to 58 ms on its thread).
  `RETRO_GPU_EARLY=0` (`setGpuEarly(false)`); `vulkanEarlyMs()`.

**Vulkan's memory in blocks, for a driver that needs it**

- `RETRO_VULKAN_BLOCK_MB=N` (`setVulkanBlocks(N)`): images and buffers take a piece of an N MB
  block of the device's memory -- images and buffers in blocks apart, a block the CPU sees mapped
  once, a piece past a quarter of a block an allocation of its own, one empty block kept a kind,
  the rest let go of at rest -- where each is an allocation of its own: for a driver that limits
  how many there are. Off by default, by its numbers: the kit already packs small pictures into
  atlases, so the test's frame had 9 allocations; 4 MB blocks made them 3 but set aside 9.2 MB for
  the 5.4 used (1 MB blocks: 8 allocations, 7.2 MB) -- and a phone's driver gives all of a block at
  once. The memory facts' Vulkan line says the allocations, and the blocks and what of them is used
  where they are on.

**Which part of the memory grows**

- Memory's parts are sampled half a minute after the start and then every minute, on the kit's
  own thread -- the system's map read 64 KB at a time (a driver's process maps megabytes of it),
  Android's own count beside it (Debug.getMemoryInfo: Java heap, native heap, code, stacks,
  graphics -- the GPU's, by the system's memory tracker, mapped or not --, the rest) and the kit's
  own --, and after two minutes the memory facts say which part grew and how fast ("grows: the
  rest, no name +7.5 MB a minute"): Dial's tablet's 7.8 MB a minute, 37.7 MB of it no one's, gets
  an owner. `memoryPartsSample()`, `memoryPartsLast()`, `partsGrowth()`; `RETRO_MEMORY_PARTS=0`.
  The device check says Android's count and what grows.

**CI holds the slowest frames and memory that keeps growing**

- `tools/bench.py --compare --check` fails a scene whose slowest frames (the 99th percentile) got
  25% and 1 ms slower, beside its time a frame, memory and allocations.
- `tools/scenesoak.py` (the Performance workflow's new `soak` job): the bench's feed, messages and
  Lottie three minutes each, drawn by the processor and by Vulkan, the memory read every 5 s
  (`RETRO_BENCH_SOAK`); a scene whose floor -- the least of the middle third against the least of
  the last: pictures that come and go swing 7 MB above it -- rose more than 1 MB a minute fails.
  Feed and messages on Vulkan here: +12 and +4 KB a minute, 0.99.25's +24 and +0.

**Every tutorial step builds by itself** (issue 13)

- 16 steps called `mark`, a helper of the tool that makes the lessons' pictures, and failed to
  compile when copied out ("undeclared identifier: 'mark'"). The picture's own calls are comments
  in the steps now (an indented `#> ` line, made code only in the pictures' build), and lesson
  17's README shows none. Lesson 6 used `Feed`, a name gone since 0.99.20: `NewsFeed` now. CI
  builds each step alone.

**Measured before release**

- A sample of memory's parts once a minute made each frame of every scene allocate once: the
  closure handed to the kit's thread was in the proc that runs each frame, and Nim makes a
  closure's captured values as that proc starts, whether it gets there or not. In a proc of its
  own now: 0 again. Then the turned scene, long enough to reach a sample, counted 183 allocations
  a frame -- the map parsed line by line into strings on the kit's thread (the bench counts every
  thread's) -- and held 6 to 13 MB more on Vulkan (the whole map read at once): now read 64 KB at
  a time into buffers kept, 0.36 allocations a frame over that scene and its memory as 0.99.25's
  (one run of three 6 MB more, as the kit's thread started).

**Checks**

- `tests/test_v09926.nim` (31 checks): the early thread returns at once and makes the device, the
  loader's drivers not left in the environment, the guard while it works and after; where a finger
  will be (straight, stopped, turned back, too fast, too few places), a feed's lead from the
  system's times of the finger -- 24 points at most, none held still --, the finger's own place as
  the system said; an input's time to the glass and a frame's wait at the screen from a system
  that tells; memory's parts sampled, the heap that grew named, the map read in pieces adding up
  to what is resident; a block's ranges, a frame's images and buffers in blocks, a picture drawn
  right in one; the switches.
- The suite, 353 tests: one failed first and is fixed (`test_switches`: the memory switch was
  declared inside a `var` block); before it, `test_canvas2d` and `test_latency` caught the finger's
  own place moved and two leads on top of each other (above).
- The Vulkan tests turned -- golden, vkpixels, gpuscroll, v09926 -- each in turns 0 to 3 under the
  validation layer on the final code: 16 runs, nothing found; before the blocks were made a switch,
  with them on for every image, golden, vkpixels, gpuscroll, cheapglass, v09916, v09925 and v09926
  in turns 0 to 3: 28 runs, nothing.
- warncheck 0 (the web's build without threads too), the Android glue checked by the NDK's clang,
  the docs checks, apicheck (8,960 names), the shaders (20) as they are.

## 0.99.25

The fastest for 2027, measured: what was left after 0.99.24 -- Vulkan turning the frame itself,
lag measured where it starts, less code in an APK, the kit beside the immediate-mode kits --,
each measured on one machine before release and against 0.99.24 (`tools/bench.py --compare
v0.99.24`; Vulkan and OpenGL the same way).

**Vulkan turns the frame itself (Android's pre-rotation)**

- A phone held on its side shows a window turned from the screen's own way, and the system turned
  every frame Vulkan showed -- on a Pixel 4 that took 1 to 3 ms of the GPU a frame (Android's own
  measure). The window's images are made as the screen lies now (`preTransform` the surface's
  `currentTransform`: a quarter, a half, three quarters) and the frame drawn turned on them: the
  vertex shaders turn what they draw, the passes that read where their pixel is turn back,
  scissors, clears and the rectangles told to the system (incremental present) are turned; a
  turned image's part is copied out by drawing it turned back (a copy cannot turn), and read back
  turned again. The turn is a constant of the pipeline (`TURN`): read from a push constant it
  held 5 MB more on lavapipe in every scene, turned or not; as a constant an upright pipeline is
  the one it was. `vulkanTurn()` says how; the frame report's "Vulkan's window" line too.
  `RETRO_VULKAN_PREROTATE=0` (`setVulkanPreRotation(false)`) leaves the images upright, the
  system turning each frame as before. Frames drawn straight into the window only.
- Off the screen `RETRO_VULKAN_TURN=1|2|3` turns the frame's own image: the GPU tests -- the
  golden frames, scrolled views, pages under the drawing, glass, 0.99.12's, 0.99.14's to 0.99.16's,
  the driver's buffer read back, fades -- the same pixels drawn turned as upright, Khronos'
  validation layer finding nothing; CI runs them so. Breaking the turn back on purpose made the
  golden test fail by 94,452 pixels: the test sees a turn. Not run on a device here.

**Lag, measured where it starts**

- An event carries when the system says it happened (`Event.time`: X11's server time, Wayland's,
  Android's `AMotionEvent_getEventTime` -- each CLOCK_MONOTONIC; 0 where a system does not say),
  and an input's time to the screen is counted from then: its wait in the system's queue and the
  kit's too (`inputToScreenMs`). `inputToScreenStats()` keeps the last 128: the median, 95 in 100,
  the longest; the frame report has the line "input to the screen" at its top, with the kit's
  other facts, before the app's notes.
- `tools/bench.py --latency` drags a list with a finger through X11's XTest, 120 moves a second
  (the bench's new `drag` scene). On Xvfb: drawn by the processor 0.4 ms the median (0.6 for 95 in
  100), by OpenGL 4.0 (6.4), by Vulkan 4.2 (5.9) -- llvmpipe's and lavapipe's present is nearly
  all of that, the kit's own work 0.1 ms. No cut made blind: what a phone's screen adds (its
  frames queued, its refresh) needs a phone's numbers, and the device check says them now.

**What only the device shows, said by the device check**

- Its last lines say as INFO: the frames by the screen's buffers' age (`gpuScreenAges`: EGL's and
  Vulkan's -- 1, only what changed drawn), those shown telling the system only what changed
  (`gpuDamageShown`), the shapes drawn as strips (`gpuStripsDrawn`), Vulkan's incremental present
  (`vulkanIncremental()`) and its window's turn, each input's time to the screen, and the frame
  report's facts (OpenGL's programs kept, Vulkan's present mode, ...): 0.99.24's EGL and Vulkan
  work, never run on a device here, told by Firebase's phones and the person's own.

**Less code in an APK**

- A release APK's library puts each function and each piece of data in a section of its own and
  leaves out at the link what nothing reaches (`-ffunction-sections -fdata-sections
  -Wl,--gc-sections`): built so on Linux beside thin LTO, the bench's program came out 8% smaller
  (5.44 MB where 5.94) and held 0.3 MB less at rest, its speed as it was (release APKs have had
  thin LTO since 0.97).
- Measured and not made: a glyph atlas kept on the disk -- a window's first frame made its 11
  glyphs in 0.08 ms of a 40 ms start; the UI's face unpacked ahead on the worker thread (it is unpacked
  by the first text, 4 ms) -- no quicker on two cores, the median of twelve starts 50 ms against
  48.5.

**Beside the immediate-mode kits**

- `tools/benchnative.py` builds Dear ImGui (`tools/compare/imgui-list`, the library fetched at
  v1.91.5) and egui (`tools/compare/egui-list`) where it can, and runs the kit drawn by OpenGL
  too: the same list of 100,000 rows, scrolled 8 pixels a frame, each drawn by the same software
  OpenGL on Xvfb (`docs/benchmarks.md`): the kit 0.68 ms of the processor a frame on its own
  drawing, 0.93 on OpenGL; Dear ImGui 9.29, egui 6.18 (they lay out and draw the whole window
  every frame, the kit only the strip that came in); Qt 6 0.82, GTK 4 10.00. Drawn by the
  processor the kit holds the least memory (15.7 MB); on OpenGL it holds more than ImGui (120
  against 99 MB) and starts later (161 ms against 74): what is next to win.
- egui's list (`tools/compare/egui-list`) counts its first frame from the program's start (it
  counted from its app, made after the window: 2 ms) and has the kit's bench's window, 800 x 600.

**The apps' reports**

- Ramsa TV 2.9.5 and 2.9.6 on a Huawei MRDI-W09 (Maleoon 920, Vulkan 1.3, Android 12): the
  screen's rate read 72 Hz in one run and 100 in the next, "guessed from the frames' pace", where
  0.99.17 said 120. 0.99.17 read nothing of the system's: it took each frame's own pace as the
  rate (120 while scrolling, an impossible 144 in the player). Since 0.99.23 the first guess was
  kept, the system asked only through Java's `Display.getRefreshRate()` -- with the speed log alone
  in the app, and on Android 12 that may be the app's override, not the screen's. The kit asks the
  screen's beat itself now: the vsyncs' times Choreographer gives, the shortest of the last 32
  gaps (`uirelays_vsync_hz`, every Android app's frame report); the speed log falls back to the
  display's mode (`getMode().getRefreshRate()`). Not run on the tablet here.
- Vulkan's pipeline cache and OpenGL's programs are named by the device and its driver, no longer
  by the kit's version too: each kit update was a start with none cached (241 ms of a first frame
  of 430 on the Maleoon, made one at a time whatever the cores). The driver checks the cache's
  header is its own; a shader changed since is not found in it and made. A file named with a
  version by 0.99.24 is read once (this update is not a cold start either), and one past its room
  (2 MB, 4 MB for OpenGL's) is begun again.
- A start with none cached makes 9 pipelines where it made 17: a see-through window's and subpixel
  text's (neither the default) are made while nothing moves, or when first drawn with -- lavapipe's
  first frame with nothing cached 158 ms where it was 202.
- The first frame's parts named (184 ms in "present", 147 in none of them): Vulkan's device, the
  window's surface, Vulkan's shaders and layouts, the pipeline cache read, the commands sent, and
  `GPU: started` round the backend's start. A frame's setting up ("frame: set up") and the rest's
  trims ("rest: the kit's caches let go of", "... deep", "rest: the app's own (onRest)") named
  too: Ramsa TV's Home had a frame of 36.5 ms, 29 of them in no part named.
- `homeWidget` goes off the drawing thread on Android ("system: homeWidget", in the order asked; its
  answer the last call's): 7.4 ms in the frame the player opened with.
- A scrolled view's move marks the tiles under what is drawn over it -- this frame or the last,
  there or where its rows came from -- once, not each tile against each rectangle, and hashes only
  the ring of its edge tiles: the bench's messages at 2560 x 1600 spent 0.04 ms of a frame in it
  where it spent 0.34 (the frame 0.63 ms of the processor where 0.94); the tablet's channel list
  spent 4 to 5 ms of a scroll frame there (not run on it here). The same pixels (`test_scrollmove`, `test_gpuscroll`, the
  golden frames, upright and turned).
- Dial 2.18 (examples/dial.nim): its small style's warm line takes the speed meter's words too --
  "glyphs not made ahead 3 ('%','H','z')" --, no page's first frame makes one now. Its bell's tone
  and buzz were already off the frame (0.99.16, 0.99.17), named in the report since 0.99.18; a
  recording of one ringing is still the tablet's to make.
- Dial on Vulkan (lavapipe), its Focus timer running four minutes: 181.2 MB from the 45th second
  to the end, nothing climbing (the tablet's +7.8 MB a minute was 0.99.17's; its next log has
  Vulkan's own memory beside it). Focus animating here: 0.7 ms of its own work a frame on Vulkan,
  1.0 on the processor -- the tablet's 2.0 to 4.3 (0.99.16 to 0.99.17) is not seen here, and
  Dial's source needs 0.99.23's names, so it cannot be built on 0.99.16 to find the step.
- Now Playing 2.7.3: a rebuild on 0.99.24 -- its version, its build's code 32, its README. Its
  floating window drawn into 30 times a second while it plays and twice at rest does not make and
  let go of the kept frame in turn: it is let go of only after 600 frames not drawn into (five
  minutes at two a second), made again only when a frame needs it; `gpuKeptMade` counts them, the
  device check says it, and `test_v09925` draws 1,300 frames of a small change: none made.

**Measured before release** (`docs/benchmarks.md`, "0.99.25 against 0.99.24")

- Every scene against 0.99.24, the processor, Vulkan and OpenGL, in turn: the same time a frame,
  the same draws and pixels sent. The comparison caught the turn read from a push constant holding
  5 MB more on Vulkan in every scene (made a constant of the pipeline: 0.7 to 2 MB on lavapipe
  now), and showed OpenGL 9 MB worse that was only 0.99.24's programs kept on the disk from an
  earlier run: neither writes them in a bench run, and with none on the disk the two are the
  same.

**Checks**

- `tests/test_v09925.nim`: the switch; frames turned 1, 2 and 3 against the upright one (the
  snapshot and the driver's own buffer); the screen's ages and strips counted, no turn by default;
  1,300 frames of a small change make one kept frame at most; an input the system stamped 30 ms ago
  measured as 30 ms or more, one with no time as the kit's own.
- The Vulkan tests turned -- golden, gpuscroll, cheapglass, under, v09912, v09914, v09915, v09916,
  vkpixels, fade -- each in turns 0 to 3: 40 runs, the validation layer silent. CI runs seven of
  them in turns 1 to 3; scrollmove, scrollground and v09920 for the scroll's tiles.
- The suite, 352 tests: two failed and are fixed -- `test_frameprof` (the set-up span began before
  its frame: it begins after now) and `test_script` (the report's first line is the kit's "input
  to the screen", the app's notes after it).
- warncheck 0 (Android's compile too), the docs checks, apicheck (8,930 names), the shaders (20)
  made again and checked.

## 0.99.24

Less memory, less sent to the GPU, quicker on the processor -- each change measured against
0.99.23 on one machine, in turn (`tools/bench.py --compare v0.99.23`; Vulkan and OpenGL the same
way), and its pixels compared with 0.99.23's (`tests/test_v09924.nim`, `test_canvasgpu`).

**Memory**

- FreeSans was unpacked at every start (517 KB) to read its line's height, though an app draws in
  the system's font: the built-in faces' numbers are a table now (`builtinLines`, held to the
  fonts by the test). The faces unpacked ahead for the UI are let go of when the UI's font is
  another (`forgetSoonBut`, `unpacking.forgetUnpacked`). A window at rest holds 12.6 to 12.8 MB
  where it held 13.1 to 13.4; its heap 0.86 MB where it was 1.4.
- On the GPU, the kept frame -- a screen's worth, 16 MB on a 2560 x 1600 tablet -- is let go of
  after 600 frames it was not drawn into, where the screen's buffer holds the last frame (a
  scrolled view's kept frame, the view gone still); made again for the next scroll. Drawing what
  changed straight into an older buffer (Vulkan's three images), with no kept frame at all, was
  tried and left: `test_gpuparts` found pixels apart at age 2.
- Measured and already so: glyph masks one byte a pixel; two frames in flight; small pictures in
  one atlas (120 icons: 4 textures, 8 Vulkan blocks in all -- no allocator of its own needed).
  ASTC not made: ETC2 already keeps an eighth, and every GPU with ASTC reads ETC2; ASTC's 6 x 6 is
  11% smaller.

**The GPU**

- A shape the GPU has not drawn before -- one that changes every frame: a Lottie's path, a
  chart's area -- is drawn by rows of four: where it covers all of a run, a plain rectangle; none,
  nothing; only its edges' coverage is sent, packed into one picture of the atlas. A shape drawn
  again has its whole mask, kept, as before. The bench's new `paths` scene: 46,737 pixels sent a
  frame where whole masks sent 299,591. The same pixels on Vulkan and OpenGL (`test_v09924`); `RETRO_GPU_STRIPS=0`
  (`setGpuStrips(false)`) sends whole masks. Its mask and raster are kept for the next shape: 18
  allocations a frame there, 0 now.
- Android shows only what changed: the window's buffer's age (EGL_EXT_buffer_age) and the frame
  shown with what changed (EGL_KHR_swap_buffers_with_damage) -- what changed drawn straight onto a
  buffer that holds the last frame, else only the parts the buffer lacks copied from the kept
  frame (it was all of it, every frame: the age was not known), the system composing only that. OpenGL ES 3 is asked for first (records,
  ETC2), 2 where there is none. Not run on a device here: the device check and Firebase say it.
- Vulkan tells the system what changed with each frame where the device has
  VK_KHR_incremental_present (`RETRO_VULKAN_INCREMENTAL=0` not); lavapipe has it, and Khronos'
  validation layer finds nothing.
- OpenGL's programs are kept on the disk as the driver's binaries (the app's cache folder, beside
  Vulkan's pipelines), written as the GPU stops and when its caches are trimmed (at rest, in the
  background, short of memory: Android may end an app without a stop), and given back at the next
  start -- the driver checks them; one refused is linked again (`RETRO_GL_PROGRAMS=0` not).
  llvmpipe with Mesa's own cache off: the first frame 549 ms where it was 596 (its draw-time
  compiles remain), and every scene 5 to 10 MB less on llvmpipe (its GLSL compiler not run); a
  driver with no cache of its own saves all its linking.
- Measured and already so: Lottie's shapes send nothing (Canvas 2D drawn by the GPU since 0.99.1:
  `docs/benchmarks.md`'s 480,000 pixels a frame were 0.99.5's).

**The processor**

- A turned or resized picture's row is drawn four pixels at a time where no edge of it is
  (`simdkit.turnedRow`, `uprightRow`: SSE2, NEON; the very values of the loop -- the test holds
  them side by side): the turned sprites' scene 24.5 ms a frame where it was 29.2.
- An arc's coverage worked out only near its band (its turn's cosine and sine once an arc, not
  each pixel); a soft shape's -- a shadow's -- corner rows measured only where they fade: the shapes scene 4.8 ms a frame where it was 5.8.
  The same pixels as 0.99.23's, frame by frame.
- Measured and already so: no scene allocates every frame -- GPUI Fast's scenes' 494, 266, 81 and
  360 in `docs/benchmarks.md` were 0.99.4's; the feed's few are its caches filling as posts come.
- Not made: records of fewer than 64 bytes. Lossless they reach 60 (a line's and an arc's numbers
  ride in the picture's corners), 16-bit corners would move pixels.

**Measured before release** (`docs/benchmarks.md`, "0.99.24 against 0.99.23")

- Every scene against 0.99.23, the processor, Vulkan and OpenGL, in turn. The comparison caught one
  of these changes making Lottie worse on the GPU (50,566 bytes a frame where it sent 4,928: its
  frames, each back every 60, forgotten by the strips after two frames and so never kept whole):
  shapes are remembered for 600 frames now, Lottie's numbers 0.99.23's again. The first frame came
  out 10 ms later in that sitting and the same in runs of each in turn after it.

**Checks**

- `tests/test_v09924.nim`: the table against the fonts, FreeSans not unpacked at the start, a face
  let go of, the four-at-a-time rows against their loop, the switches, strips against whole masks
  on Vulkan. `test_canvasgpu`: OpenGL's programs written as it stops and read at the next start,
  the same pixels.

## 0.99.23

The hardening release, with what the apps' reports asked: Dial 2.17's log on 0.99.22, Now Playing
2.7.2, Ramsa TV's New Block dialog. Each change has a check (`tests/test_v09923.nim`, the GPU tests,
the fuzzers' new targets, CI's examples at rest).

**A rectangle a record** (OpenGL ES 3, OpenGL 3.3, Vulkan)

- The frame's rectangles are sent to the GPU as records of 64 bytes (`Inst`: its two corners, its
  texture's, its colour at its top and foot, what is drawn, a shape's numbers), each drawn as an
  instance of the square's four corners (`shaders/inst.vert`), not four corners of 40 bytes.
  Turned pictures and the other backends keep corners. bunnymark's 10,000 sprites: 0.64 MB sent a
  frame where it was 1.6; on Vulkan (lavapipe) the GPU's drawing 1.04 ms of the processor a frame
  where it was 1.40; on OpenGL (llvmpipe) the same as before -- its own work on the vertices is
  most of it. The same pixels as corners (`test_v09923`, `test_canvasgpu`). A driver whose start-up
  test draws records wrong is drawn with corners; `RETRO_INSTANCING=0` (`setInstancing(false)`)
  asks for them; `gpuDrawsInstances()` says which.

**The apps' reports**

- **Ramsa TV**: its New Block dialog opened at every start (0.99.20 to 0.99.22) -- the sheet's
  "last item" compared with a list filled only while it is open: -1 and -1. `b >= 0` now (Ramsa
  TV 2.9.4 has it). The driver's `nodialog` step (`RETRO_SCRIPT`, `driveAsk`) fails when a dialog
  or a sheet is open, naming it; CI starts Ramsa TV with it, and the twenty-eight examples at rest
  are held to it too.
- **Dial 2.17**: the stopwatch's and timer's buttons warmed in bold 1.1 (its report's first frame
  made 4 glyphs).
- **Now Playing 2.7.2** (on 0.99.22): its version, the example the app's source.
- **The screen's rate as a guess**: the kit has the rate from the frames' pace only, and under
  Xvfb each new guess was reported as the screen changing ("60 Hz, 50 Hz from 1.8 s, 48 Hz from
  3.6 s"). A guess is said to be one now ("guessed from the frames' pace"), the report's frames are
  late or not by the first guess to its end, and a change is said only as the system says it
  (`systemRefreshHz`: Android's display, asked when the guess moves; `refreshTold()`).
- **The letters of glyphs not made ahead**: "size 0.83, 10 px: 3 -- 'O','N','%'". A glyph is the
  same in every colour: what makes one apart is its face, its size to a quarter of a pixel, the
  quarter of a pixel it falls on, sharp text and an outline (and on the GPU, small text under 20
  pixels) -- `warmText`'s doc said light text on dark was made apart, which it was not.
- **The report's pages with their first frame's time**: "page World (first shown at 1.2 s)" --
  in the order first seen, the start's page first.
- **`cancelNotifyAt` on Linux** of a tag the system's schedule never took (systemd-run or
  notify-send missing) ran `systemctl --user stop` of no timer: 5.4 ms on average, off the frame.
  The system is asked only for a tag it holds, or one whose set is still on its way; `notifyAt`
  the same for the tag set before.
- **Vulkan's memory beside the unnamed**: the device memory the kit asked for
  (`vkAllocateMemory`, counted at each call and free) is in the memory's facts ("Vulkan memory the
  kit allocated") and beside "(no name: anonymous memory)" in the map's parts -- the rest of that
  is the driver's or another's (`gpuMemoryAsked`).

**Hardening**

- The fuzzers' new targets: `ktx` (a KTX file of ETC2 read and decoded), `etc2` (any bytes
  decoded as blocks), `drmformat` (a dma-buf's format as GStreamer names it), and `font` reads a
  font's family and whether it can be read before its tables. Their seeds made by
  `tests/fuzz/makeseeds.nim`.
- What the runs found: libFuzzer under ASan and UBSan, two minutes a target on `ktx`, `etc2`,
  `drmformat`, `font` and `lottie` -- nothing; the inputs it kept read again by a 32-bit build --
  KTX's sizes out of an int's range (Fixes). Eight tests under ASan and UBSan (`test_v09923`,
  `test_v09922`, `test_v09918`, `test_notifyat`, `test_canvasgpu`, `test_canvas2d`,
  `test_lottie`, `test_media`): nothing of the kit's -- lavapipe keeps what it made for a
  pipeline where LeakSanitizer does not see it, a program that only asks `vulkanReady()` shows
  three, so `tests/lsan.supp` names it (the nightly's runner has no Vulkan: it was not seen
  there). Valgrind: `test_notifyat` no error, nothing lost; `test_v09918` no error in what it ran
  (it stops at a check of 200 ms, which Valgrind is too slow for). Ten minutes of the soak: Dial
  0.1 MB more at the end than half way in, the Control Gallery 11.7 (its limit 16).
- **What only real hardware shows, said by the checks that run there**: the Android device check
  (CI's emulator; Firebase Test Lab's phones, OpenGL ES and Vulkan) ends with an ETC2 picture
  drawn as its blocks where the GPU reads them, against the decoder's pixels, and whether the
  rectangles went as records; the live check says the same on a PC, and with
  `RETRO_DMABUF_VIDEO=1` how many of its video's pictures were read from VA-API's dma-bufs in
  place (`dmabufPictures`). BUILDING.md has the commands. Not run on such hardware by me: here
  lavapipe has no ETC2 (its decoded way passes), GStreamer's decoder is the software one (the
  live check says SKIP), and there is no phone.

**Fixes**

- `readKtx` read a KTX file's sizes as `int`: where an int is 32 bits (WebAssembly, an old
  phone) a size over 2 GB was a RangeDefect, not a refused file. Read as 64 bits now; the two
  files the fuzzer's 32-bit pass found it with are in `tests/data/fuzz` (`test_v091` reads them
  again, the nightly's 32-bit run too).
- `test_v09922` checked the version was 0.99.22: the next release's failed it (test_v09920 holds
  the version said alike everywhere).

## 0.99.22

Fewer copies, less memory, faster -- the last of it before the hardening (0.99.23). Each change has
a check (`tests/test_v09922.nim`, `tests/test_canvasgpu.nim`, the examples' count at rest, the
bench).

**Pictures as ETC2** (`retroui/etc2`, new)

- `etc2Of(b)` keeps a picture as ETC2 blocks: `bfEtc2` (opaque, half a byte a pixel) or
  `bfEtc2Alpha` (with EAC alpha, a byte a pixel) -- an eighth or a quarter of its pixels' memory,
  35 to 40 dB from the picture (the encoder tries each block's individual and differential colors,
  both ways of splitting it, and EAC's tables; under a microsecond a pixel). For an app's own
  pictures -- icons, backgrounds, a game's sprites --, not a photo a user edits.
- The GPU keeps the blocks as they are where it reads ETC2: OpenGL ES 3 and OpenGL 4.3 (its
  swizzle giving the kit's blue-first order), Vulkan with `textureCompressionETC2` (asked for when
  the device has it). Elsewhere, and with `RETRO_ETC2=0` (`setEtc2Textures(false)`), they are decoded once and sent as
  pixels; on the CPU a block is decoded where it is drawn. `gpuReadsEtc2()` says which. (Vulkan's
  blocks have not run here -- lavapipe has no ETC2 --; its decoded way is checked.) The
  decoder (`retroui/etc2dec`: `etc2Decode`, `colorBlock`, `alphaBlock`, `etc2Bytes`) gives Mesa's
  pixels bit for bit -- every mode, T, H and planar too, 4,096 blocks made at random --, and EAC's
  alpha within one step.
- KTX files: `ktxBytes`, `readKtx`, `isKtx`; `loadPicture` and `pictureFromBytes` read one as it is
  (made smaller first only when it is bigger than asked). `tools/etc2pack.nim` writes pictures as
  KTX files beside them (`--alpha`, `--opaque`), saying their size and dB. `memoryFacts()` counts
  them at their size.

**Lottie and the 2D canvas on the GPU**

- A canvas drawn by the GPU as the window's own shapes (0.99.1) stays so with a gradient's shape,
  one filled even-odd, and a clipped group in it -- a Lottie's gradient fills and strokes and its
  layers' masks: each is an island, painted by the CPU alone, as big as its box, a picture of its
  own drawn in its place and kept while it hashes the same; the rest is still the GPU's shapes.
  The bench's Lottie scene on OpenGL: one draw call a frame where it made 7.9, no pixels sent
  where it sent 362,260 (its twelve canvases were made pictures each frame for their gradient).
  Text, `drawImage`, `putImageData` and other ways of combining still make the whole canvas a
  picture: what reads or clears what is under it cannot be painted alone.
- Strokes, fills and Lottie's frames allocate nothing: a stroke's outline is written into kept
  lists (`strokeInto`), its helpers no longer closures; the GPU's outlines of a shape kept; a
  Lottie's gradient made once while its stops, ends and opacity stay the same.

**Allocations a frame**

- The bench's scenes on the CPU and on OpenGL --

  | Scene | 0.99.21, the CPU | 0.99.22, the CPU | 0.99.21, OpenGL | 0.99.22, OpenGL |
  |---|---|---|---|---|
  | the sidebar (243 pages down the side) | 494 | 0 | 494 | 0 |
  | quotes | 360 | 0 | 360 | 0 |
  | Lottie (twelve animations) | 240 | 0 | 240 | 0 |
  | the table | 234 | 0 | 234 | 0 |
  | messages | 81 | 0 | 81 | 0 |
  | the feed | 13.3 | 0.12 (a new post's words shaped) | 13.5 | 0.12 |
  | turned sprites | 0 | 0 | 5,000 | 0 |
  | glass | 0 | 0 | 1.2 | 0 |
  | bunnymark, the gallery, the list, memo, spinner | 0 | 0 | 0.01 to 0.12 | 0 |

  Vulkan's (lavapipe) the same. The Lottie scene on OpenGL takes 0.75 ms of the processor a frame
  where it took 3.1.

  What made them: `for x in aSeq` and `for k, v in aTable` copied each element holding a text or a
  list (`mitems`, `mpairs` now); a cache's lookup made its miss's closure on every hit (gfxgpu's
  `atlasOr`: the closure in a proc called on a miss); `algorithm.sort`'s buffer each frame (sorted
  in place: `sortInPlace`); a row's line heights in a list of their own (its first four kept in the
  row); a grid's cells, a feed's posts and quotes written in kept texts; `later()`'s copy of its
  answer (`laterValue`); the GPU's own text and the textures trimmed into kept lists; a turned
  sprite cut to the clip in new lists five times (cut in place now), the glass pane's, a glass's
  and a mask corner's numbers for their shaders in a new list each frame (one kept).
- **Retro Files at rest allocates nothing**: the folder's date and the disk's free space of a
  local disk are asked in place (`stat`, `statvfs`), on the frame, written into what it keeps --
  a network file system (NFS, SMB, 9p, a FUSE one but the portal's) on a thread as before, which
  `/proc/self/mounts` says, read again only when it changed. A frame is drawn when an answer
  changed, not when it came the same.
- **Task Manager makes its Performance page once a sample**: its lists, graphs and texts made
  when a new sample comes or the page changes, not each frame; its processes sorted in place,
  their numbers written in kept texts (`addBytesText`, `addRateText`, `monitorHistoryInto` in
  `retroui/sysmon`). A sample made some 2,000 allocations; it makes about 25 (its new texts).
- CI counts Retro Files and Task Manager at rest too: twenty-eight examples.

**Starting**

- A user font's styles are read when first drawn: `setUserFont` reads the regular, looks at the
  others (`fontReadable`: their tables are there) and makes each a face when text first needs it
  -- a PostScript font made TrueType then, not at the start. The system's fonts are listed by
  their names alone (`fontFamily`: the name table, not the whole font). hello's first frame in a
  new home: 74 ms where it was 130 (its system font's four styles were made TrueType at the
  start); 56 ms after.
- Measured and kept: OpenGL's programs are linked when a pass first needs one, and Mesa keeps
  compiled shaders itself (hello's first start on OpenGL 332 ms, the next 105); Vulkan keeps its
  pipeline cache (0.99.17). Nothing of the kit's to add.

**Video on Linux**

- GStreamer's pictures are copied a word at a time, their alpha made whole, and marked opaque:
  a 1080p picture in 0.63 ms where its bytes were put together one at a time in 1.9.
- `useDmabufVideo()` (`retroui/videotexture`, or `RETRO_DMABUF_VIDEO=1`; opt in): a video in the
  window (`videoView`, `drawVideoTexture`) asks GStreamer for dma-bufs where the decoder can leave
  its pictures in the GPU's memory (VA-API's), and OpenGL ES reads each in place -- an EGL image of
  its planes (`EGL_EXT_image_dma_buf_import`, its layout's modifier, BT.709 or BT.601) on an
  external texture, copied by the GPU into the picture drawn, as Android's are: nothing through
  the processor, nothing sent again. A decoder that cannot gives its pictures as before (checked:
  GStreamer's software decoder here); frames drawn by Vulkan or the CPU, an EGL without the
  extension: as before. The way from an EGL image to the picture is checked on Mesa; a VA-API
  decoder's dma-bufs have not run on a PC's GPU yet. `gstOpen(dmabuf = true)`, `GstPlayer.dma`
  (`DmaFrame`), `gstDmabufReady`, `fourccOf`, `modifierOf`, `dmaAttrs`.

**Measured, not built**

- Drawing on the processor uses every core already: the frame's commands are drawn in bands by
  the threads when a frame covers 96 K pixels or more. bunnymark: 12.3 ms of the processor a frame
  on one thread, 8.1 on two.
- Instancing (one record a rectangle on OpenGL and Vulkan): bunnymark, the busiest scene (10,000
  sprites), sends 1.6 MB of vertices a frame; of its 4.1 ms of GPU drawing here, 3.0 are the
  driver's (llvmpipe's own work on the vertices, which instancing keeps), and copying the vertices
  is a fraction of the rest. Not worth new shaders in two backends.

**Fixes**

- `gpuTally`'s doc comment had moved to the next variable.
- `retroui/webnative` imported `times` where it is not used (Android, the web): a warning.
- actionlint knows the device workflow's own runner (`.github/actionlint.yaml`).

## 0.99.21

Less memory, and faster on the GPU and on the processor, before the hardening (0.99.22). Each change
has a check (`tests/test_v09921.nim`, the examples' count at rest, `tools/appbench.sh` in the
Performance workflow, the Android device check).

**Memory**

- **A font's bytes kept once** (`FontBytes`): the faces parsed from a font, the layout and the PDF
  writer share one copy of its bytes, where the kit kept copies of them. A TrueType or OpenType
  file on the disk is mapped, not read (`fontFileBytes(path)`): the system pages in what is read.
  A window with a label in it (hello) holds 19.8 MB at rest where it held 22.2 (its heap 6.3 MB
  where it was 12, Valgrind's massif). `setUserFont`, `setUserFontVariable`, `setUiFontFile` and
  `setUiFontVariable` take `FontBytes` (a `string` as before); `parseFace(FontBytes)`,
  `fontBytes(s)`, `size`, `bytes`, `copyBytes`.
- **Pictures on a phone**: the GPU's budget for pictures on Android and iOS is 2 % of the device's
  memory, 24 to 96 MB.
- **The examples at rest make nothing**: 120 frames with nothing changed (`tools/restallocs.sh`),
  the allocations they made --

  | App | 0.99.20 | 0.99.21 |
  |---|---|---|
  | Retro Atelier | 5,593 | 0 |
  | Retro Board | 3,213 | 0 |
  | Dial | 639 | 0 |
  | Retro Navigator | 367 | 0 (its page loaded first: settled 10 seconds) |
  | Task Manager | 357 | 0 (between its samples) |
  | Ramsa TV | 144 | 0 |
  | Retro Files | 4 | 4 to 8 (not a frame's: the folder's date, the disk's free space -- on a thread) |
  | speed | 24 | 18 (the numbers of the frames it is made to draw) |

  CI counts Dial, Retro Board and Retro Atelier now too: twenty-six examples (Task Manager,
  Navigator and Ramsa TV only here -- a sample each second, WebKitGTK, the network).
  `tools/restallocs.sh NAME~SECONDS` lets an app settle that long first (`photo~20`: its start
  looks through the system's fonts). What made them:
  - a proc with a closure makes the closure's room at each call, also when it returns at its
    first line: some thirty dialogs of Retro Atelier drawn each frame "if open", closed, made one
    each frame; each is two procs now, its check and its body, or its closures in small procs of
    their own (the Properties panel's `stepMove`, `stepAdjust`...);
  - a loop over a table's entry reached through a template copied the entry's lists each frame
    (the MDI areas: `let mp = addr t[key]` once);
  - a `webView`'s event was copied each frame: it is given `lent` now (`let ev {.cursor.} =
    webView(...)`), its address and title set only when they change;
  - lists for a file picker made each frame (`@["*.png"]`, `"*" & ext`), `for g, grp in` a list
    of tool groups (a copy of each);
  - the system's places listed every five seconds (Linux: asked again when the mounts or the
    user's folders change), `online()` reading /proc/net/route into a new string (a buffer of its
    own now).

**The GPU**

- **Small pictures share pages**: a picture up to 254 pixels a side goes in a page of them (512 x
  512, a pixel of its edge around it, eight pages of each kind at most), so a screen of
  thumbnails and icons binds one texture, not one each. The bench's gallery (`tools/bench.py`, on
  OpenGL here): 1 draw call a frame where it made 10.9, the processor's time a frame 0.24 ms
  where it was 0.28, the same memory. A picture changed in its page has its changed rows sent in
  its place; one that keeps changing (an animation) gets a texture of its own after three changes
  -- a page written while the GPU still draws from it may be copied whole first. `memoryFacts()`
  says "GPU pages of small pictures".
- **A 2D canvas sends only the rows that changed**: its picture compared row by row as it is made
  (`endCanvas2D`), changed where it changed -- a moving part sent to the GPU, or drawn again on
  the screen, only where it moved. One that changed in half its rows or more (an animation) is
  made whole for the next seven frames: comparing would cost what it saves (the bench's Lottie
  scene as fast as before).
- **What the GPU was given a frame, counted** (`gpuTally`: frames, draw calls, vertices, pixels
  sent), in the renderer for all six backends: `smokeReport`'s line says it, and
  `tools/appbench.sh` measures every example drawn by the CPU and by the GPU (`APPBENCH_PATHS`),
  its draw calls and pixels sent a frame beside its memory. The Performance workflow's new `apps`
  job runs it on every push and puts the table in its summary.
- **Android: a page in the frame read in place**: `webView(inFrame = true)` on Android 10 and
  later, drawn with Vulkan, takes the page's own drawing as the system's HardwareBuffers (an
  `ImageReader`, `lockHardwareCanvas`), read by the GPU as they are (`be.video`) -- where 0.99.19
  copied the window's pixels (`PixelCopy`) and sent them. OpenGL, and Android before 10, as
  before; a buffer that does not come for 3 seconds: the copies again.
- **Vulkan on Linux loads only the drivers of the machine's cards**: the loader loaded every
  driver installed (Intel's, AMD's, NVIDIA's, the software one with LLVM) to ask each; the kit
  gives it the drivers of the cards in `/sys/class/drm` (`VK_LOADER_DRIVERS_SELECT`), every driver
  when none of them gives a device, a card of another maker, or `RETRO_VULKAN_ALL=1`
  (`setVulkanAllDrivers()`).
- **The Android device check's posters (A2)**: they scroll by frames, not by time (Vulkan on a slow
  emulator drew no frame in the time asked: nothing moved), and the comparison of the same pixels
  waits a frame for the page's picture (OpenGL's was 9 pixels off). Both pass here on the
  processor's OpenGL and Vulkan (llvmpipe, lavapipe); CI's emulator is the next run's to say.

**The processor**

- **Turned sprites**: the general path steps through the source in fixed point (16.16), not
  floats: the bench's turned scene (2,000 sprites drawn smooth, half turning, half larger) 26.5 ms
  a frame on the processor where it took 34.6, the same pixels.

**Not done**

- One GPU record a rectangle (instancing) is left out: the busiest of the bench's interface
  scenes sends 9,336 vertices a frame (365 KB), bunnymark's 10,000 sprites 40,001 (1.6 MB);
  instancing takes these to about a third, for new pipelines on all six backends -- Metal's and
  Direct3D's run on no machine here. The pages above took the draw calls down instead.

**The apps**

- The release builds Dial for Linux, Windows, macOS and Android (its icon `tools/gendialicon.py`),
  and Ramsa TV for Android (a phone's and a TV box's app: its widget, picture in picture, the
  TV's banner); 7GUIs no longer (an example to read, not an app to use). Every example in a folder
  of its own builds by its name (`nimble apps`).

## 0.99.20

The 1.0 candidate: the deprecated names gone and each name spelled one way, every exported routine
documented and the API reference on the site, the examples' frames at rest, a web page in the
frame on macOS and Windows, Chromium as a package, issues #11 and #12. Each change has a check
(`tests/test_v09920.nim`, `tools/exportdocs.py`, `tools/skillnames.py`, `tools/apicheck.py`, the
examples' count at rest, the live check, `packages/retro_cef/tests/cefcheck.nim`). 0.99.21 is the
hardening.

**Issues**

- **#11, a virus scanner's guess at a Windows app**: an app built for Windows (`nimble exe`,
  `tools/winicon.nim`) carries a manifest beside its icon and version: run as the user, Windows 7
  to 11, per-monitor DPI v2 (what the driver asked for at start anyway). Scanners that guess from
  a program's shape count a program with none against it. False-positive reports to the two
  scanners that name it are Sultan's to send.
- **#12, Retro Music's memory while it shows TV, found**: GStreamer's `playbin` itself grew on a
  live HLS stream -- some 10 MB a minute here, 12 to 16 in 0.99.18's runs, hours of TV to
  gigabytes --, where `playbin3` with GStreamer's HLS demuxer of 1.22 on (`hlsdemux2`) stays the
  same size (92 MB from its first minute to its fourth, `gst-launch-1.0` alone). The kit plays a
  stream with `playbin3` where `hlsdemux2` is there (Linux), a file and an older GStreamer with
  `playbin` as before: a `videoView` watching the stream grew some 1 MB a minute, then nothing.
  The nightly soak fails at 8 MB a minute now (60 before), and when the stream did not play for
  half its time.

**The API for 1.0**

- **The deprecated names are gone** -- 33 of them, deprecated from 0.87 to 0.99.16. What to write
  instead:

  | Gone | Write |
  |---|---|
  | `lookMatte`, `MatteLight`, `MatteDark` | `lookGlass`, `GlassLight`, `GlassDark` |
  | `matteLook()` | nothing: it was never true |
  | `ufSuhar`, `ufW98`, `ufRetro`, `ufSmooth`, `ufOpenSans` | `ufSans` |
  | `ufKawkab`, `ufFixedsys` | `ufMono` |
  | `fSuhar`, `fSuharBold`... (12 faces) | `fSans`, `fSansBold`... |
  | `suharFace(id)` | nothing: it was never true |
  | `setPixelFont(on)` / `usesPixelFont()` | `setUiFont(ufSans)` / nothing |
  | retroui/feeds' `Feed` | `NewsFeed` |
  | retroui/nnet's `NetError` | `ModelError` (`NetError` is retroui/netconn's) |
  | `drawWithVulkanGl()` | `drawWithVulkan()` |
  | `vkglCopiesInPass()` | `vulkanCopiesInPass()` |
  | `vulkanRendererRelays()` | nothing: Vulkan draws through its own backend |

  A look, a scheme or a font kept by name in an app's settings still loads as before.
- **Each name spelled one way**: Nim reads `checkBox` and `checkbox` as one name, and the kit had
  three spelled two ways -- the check box's drawing `checkBox(rect, ...)` beside the control
  `checkbox(label, v)`, photo's `toCmyk(pixel)` beside `toCMYK(doc)`, `zigZag(path)` beside
  photofx's `zigzag`. Now `checkbox`, `toCMYK` and `zigzag` everywhere; an app's calls build as
  before (the same name to Nim). `tools/apicheck.py check` fails on a name spelled two ways, and
  takes one spelled again as kept.
- **Every exported routine says what it does**: 61 had no doc comment. `tools/exportdocs.py` lists
  any that has none, and CI runs it.
- **An API reference on the site** (`site/api`, `tools/apihtml.py`): every exported name of the 331
  modules the docs name, its signature and its doc comment, a page a module and an index that
  filters as you type. Nim's own `nim doc` stops at a `*` in the prose; its `jsondoc` reads them.
- **Every call the skill shows is the kit's** (`tools/skillnames.py`, in CI): a name in its code
  that the kit does not export -- one renamed or gone -- is listed.

**Docs for 1.0**

- The guide's 1,053 control pictures drawn again (`tools/shots.nim`; last done whole in 0.99.5)
  and looked at against the ones before: 252 changed -- the date (the Gantt chart's today), the
  disk's free space (the file pickers, the places), the version (the About box, the splash), the
  charts' sample numbers and the clocks, and round edges' anti-aliasing as the drawing changed
  since 0.99.5; none for the worse.
- The skill is for 0.99.20, the 1.0 candidate: every name it uses is checked against the kit
  (`tools/skillnames.py`); its notes say what to write for the names gone.
- `docs/stability.md`: the deprecated names gone before 1.0; one spelling a name.

**Frames at rest**

- **`keptText(key, body)`**: a text made once for its key at its place in the code and given as
  it is kept after -- `label(keptText(n, "Pressed " & $n & " times"))` makes nothing in a frame
  where `n` is the same. Its key is anything `hash` takes; several as `hash(a) !& hash(b)` (a
  tuple of texts would copy them).
- **The kit's own, found by tracing the examples' frames at rest** -- each made something every
  frame, now nothing: a message box's width and its buttons; the tabs' and a tab strip's labels
  (and their widths, cut to fit where they are kept); a label of several lines; a bottom bar's
  badges; a large title; the dock's zones, tabs and keys; `watchInbox` (the folder read only when
  it changed); the path bar's parts and widths; the drive bar's buttons; the folder tree's lists,
  names and choice; `placeList()` and `undoLabel()` (given as kept: `lent`); `diskSpaceCached`
  (`laterValue`: `later`'s answer as kept); `factList`'s height (laid out once with
  `drawFacts`); a search box's hint; `pictureAt`'s key; markdown's pictures and layouts (keyed by
  their folder's hash); a page's text and keys on the kit's own web engine; the web view's node
  and the frame hook's keys; text with pixel icons in it; the tool bar's "more" menu; the frame
  profiler (its trace lines made only while a trace is written, the oldest frame kept giving its
  room to the next); a memo looked up where it is kept (all it recorded was copied each frame);
  the screen's refresh rate (the frames' gaps sorted in place); `discs` (whether the same dots
  overlap, kept); the job pool's wait (`addWaitSource(fd, ready)`, `eachWaitFd()`: one socket,
  nothing made at each wait); Vulkan's programs' blocks (copied at each draw).
- **The examples at rest** (`tools/restallocs.sh`: what 120 frames at rest allocated, counted as
  this release began and now; CI holds the eight at none to it, twenty-three in all):

  | Example | Before | Now |
  |---|---|---|
  | Retro Music | 5,950 | 0 |
  | the site | 2,499 | 0 |
  | Retro DNS | 77,350 | 0 |
  | the gallery | 1,309 | 0 |
  | HIG desk, HIG phone | 714, 476 (partly mended already) | 0, 0 |
  | Star Catch | 357 | 0 |
  | Now Playing | 119 | 0 |
  | Retro Files | 18,925 | 4 (the places asked again every 5 seconds) |
  | speed | 6,803 | 24 (its frame counter's numbers) |
  | Ramsa TV | 9,179 | 144 |
  | Task Manager | 17,969 | 357 (its samples come while it rests) |
  | Retro Navigator | 4,232 | 367 (the web view's event: its page's address and title) |
  | Dial | 19,457 | 639 |
  | Retro Board | 103,768 | 3,213 |
  | Retro Atelier | 80,682 | 5,593 |

- What makes something every frame without looking like it, for an app's own code
  (`skills/retroui/references/performance.md`): `for i, x in aSeq` copies each `x`; `let x =
  aSeq[i]` copies; an `if` that gives one of two texts copies the one given (draw each branch); an
  array of text variables copies them; `tr(s)` of a text that is not a literal copies it; a
  closure in a proc makes the proc's room at every call, whether the closure runs or not (a proc
  of its own).

**Web in the frame on macOS and Windows**

- `webFramesBySnapshot = true` draws a `webView(url, inFrame = true)` in the app's frame with
  WKWebView and WebView2 too: the system's view kept off the window, about ten of its snapshots a
  second drawn by the kit -- under glass, in a panel that scrolls, under the app's menus --, a
  press, the wheel and typing given to the page as its own events (`webInputScript`: the element
  at the point, `mousedown`, `click`, `insertText`). Off by default: a page that moves a lot is
  smoother as the system's view. The live check turns it on on macOS and Windows; what it finds
  there is a warning until it has passed on the runners.
- Android keeps copying the page from under the app's picture (PixelCopy). Drawing the page into
  a hardware buffer of the app's own (an `ImageReader`'s) is not in this release: it wants a phone
  to measure against PixelCopy, and a phone is not here.

**retro_cef, Chromium as a package**

- `packages/retro_cef` (0.1): Chromium -- the Chromium Embedded Framework -- as a `webView`
  engine of its own (`engineName = "cef"`), its pages drawn off the screen and painted in the
  app's frame (`inFrame = true`), the presses, the wheel and the typing given to it as Chromium's
  own input; `retro.post`, `webRun`, `webPost`, Back, Forward, Reload. Built against a CEF
  distribution (`get-cef.sh` fetches the newest stable one, `-d:cefRoot=...`); without one it
  builds and registers nothing. Linux first. The kit's `webNativeAppFolderNow()` gives it the
  app's own pages' folder. Newer CEF starts some of its structs (the window's, the mouse's, the
  key's) with their `size`: the package reads that from the distribution's headers as it builds
  and sets it, so one source builds against old and new. CEF's site could not be reached from where this was written: the
  package is checked in CI only (the systems workflow's Linux job,
  `packages/retro_cef/tests/cefcheck.nim`), and its failures there are not the run's until it has
  passed.

**Fixes**

- The kit said it was 0.99.18 in 0.99.19 (`RetroVersion`, `retroui.nimble`'s `version`): 0.99.20
  in both now.

**Diagnostics**

- `scrollMoveWhy`: why the last scrolled frame was drawn again rather than moved ("the view not
  seen in the frame before", "its drawing changed, or the move was refused"...; "" when it was
  moved). The Android device check's A2 says it beside its count.

**Not in 0.99.20** (0.99.21 is the hardening: fuzzers, the sanitizers, Valgrind, a soak of hours)

- The GPU's draws: the bench's busy scenes take 1 to 3 draw calls a frame on Vulkan and OpenGL
  since 0.99.5; the gallery's 11 (a texture a picture) and Lottie's upload (its frame drawn by the
  processor, 480,000 pixels a frame) stay -- an atlas and Lottie on the GPU are larger work.
- Android's page in the frame from a hardware buffer of the app's own: PixelCopy as before.
- The device check's A2 (scrolled frames moved on the emulator's GPU) says why now
  (`scrollMoveWhy`); what it says is for the next CI run to show.
- A `webView` gives its page's address and title in its event each frame: two texts a frame in an
  app at rest with a page (Retro Navigator's).

## 0.99.19

The web in the app's frame, the examples at rest, the nightly workflow back, and the checks that
hung or ran out of time. Each change has a check that failed before it (`tests/test_v09919.nim`,
the live check's new page, the examples' count at rest, the emulator).

**The web in the app's frame**

- **`webView(..., inFrame = true)`**: the page drawn in the app's frame -- the engine renders it,
  the kit draws its pictures as its own: under glass that blurs it, clipped by a panel that
  scrolls, moved by an animation, under the app's menus and dialogs with nothing hidden. What the
  user does over it is given to it: presses (left, middle, right), moves, the wheel and a finger's
  drags as its scroll, the keys and the typing once it has the keyboard (a press in it, or Tab to
  it). Where the engine cannot, the page shows as without it.
  - **Linux and BSD**: WebKitGTK in a window off the screen (GTK's off-screen window), its pixels
    taken each time it is drawn into, input given as GTK's own events -- an X server is all it
    needs, not the X11 driver's window (`RETRO_SNAPSHOT` and the GTK 4 or SDL drivers too). WPE
    WebKit, the way with no copy, is not in Ubuntu since 24.04: WebKitGTK is the way here.
  - **Android 8 and later**: the page laid under the app's picture as `under = true` lays it --
    it runs, loads and takes the presses as before --, its part of the window copied each time it
    draws (`PixelCopy`), the copy drawn over its place; until the first comes, the page itself
    shows through. The report says the copies ("web in the frame: copy 30, 1080x1560").
  - **macOS, iOS and Windows**: the system's view as before (WKWebView and WebView2 drawn into the
    frame come with a Mac and a PC to run them on).
- **Android: a page whose engine went no longer stops the app.** WebView's renderer crashed (or
  let go for memory) and Android stopped the app with it, since nothing said it was handled. The
  page goes, the app stays, and the page is made afresh: shown, allowed and framed again --
  three times a minute at most: an engine that crashes as it starts is let be (`WebNativeState.gone`).
- **Android: an app no longer stops when accessibility goes off.** The tree for screen readers was
  told of a change just as the last reader let go -- uiautomator's dump, a screen reader switched
  off --, and Android threw ("Accessibility off"): the app stopped. It is told only while
  accessibility is on, and a throw is let pass.
- **`WebEngineProcs` draws in the frame too**: `frames`, `frame`, `picture` and `input` -- an
  engine of a package's (CEF, WPE) gives its pages' pictures and takes their input the same way.
  `webNativeFrames`, `webNativeFrame`, `webNativePicture`, `webNativeInput` and `WebInput` are
  the system's.

**The examples at rest**

- **Every example counted at rest** (`tools/restallocs.sh`, 120 frames with nothing changed):
  Android APIs, Retro Mail, Native APIs, Retro Podcast and Grow allocated each frame and allocate
  nothing now; the list CI holds grows from eight to fifteen. Found on the way, in the kit:
  - `pixelIcon` made the icon at each call (two for a big one): kept once made, given as kept
    (`lent`) -- an app's bar of big icons made 10 allocations a frame.
  - `Settings.getInt` and `getBool` made the default's text and copied the value: read in place.
  - `deviceName`, `osVersion` and `userName` read the system at each call (a file each, on Linux),
    `batteryLevel` too: kept, the battery for 5 seconds.
  - `card` copied its title into its stack each frame: the room of each depth's title kept.
  - In the examples: a closure written in the app's block made its room every frame, though its
    page was not shown (Android APIs' drag source: a proc of its own now); texts made each frame
    to compare with the last (Podcast's widget); a query of the store each frame (Mail's contacts,
    with none it read them every frame; its status bar's counts); a plan worked out again each
    frame from numbers that had not changed (Grow's).
  - Not yet: Music, Navigator, Site, Speed, Star Catch, Task Manager, Retro Atelier, Retro Board,
    Retro DNS, Retro Files, the gallery, the guidelines' two apps and the three released apps
    (Dial, Ramsa TV, Now Playing, as they are released) still allocate at rest (3 to 860 a frame)
    -- for 0.99.20.
- `tools/restallocs.sh` takes an app in a folder of its own (`ramsatv`) and runs each in its own
  home (Retro Magazine wrote its PDF where the script ran).

**CI**

- **The nightly workflow runs again**: a step's name of 0.99.18's had ": " in it unquoted, and
  GitHub ran none of the file's jobs (a run of no jobs, failed). CI reads every workflow as YAML
  first now; `test_v09919` finds such a name.
- **The web job's WebGPU checks**: on GitHub's runner, SwiftShader in Playwright's Chromium 153 now
  and then loses its device as a page starts -- the kit's start-up test drawn wrong, "a valid
  external Instance reference no longer exists" --, where the same Chromium here never does: the
  page is loaded again, twice at most, and fails if it keeps failing.
- **Windows in the systems workflow, in two jobs**: its tests took an hour, each Direct3D 12 test
  three minutes to build, and the job was cancelled at its two hours before its live check, its
  screen readers and its apps had run (since 0.99.17). The tests are one job; Direct3D, the live
  check and the apps another, beside it.
- **Android's checks in the emulator end**: the device check's app stopped as above, and from
  0.99.17 the step hung until the job's 90 minutes ran out, on Android 11, 15 and 16 -- the stream
  check, the Java check and every app never ran. Each check has 20 minutes at most now
  (`tests/android/emulator.sh`), and fails when it runs past them. Found on the way, in the
  scripts that drive it:
  - A command for `run-as`'s shell was quoted once: adb joins its words, the single quotes were
    the script's own, and the device ran `sh -c rm` and `sh -c mkdir` -- nothing removed, no
    folder made. The stream check's film was never put in its data folder ("A1: ac3.mkv is in
    its data folder" failed), and the device check's run on Vulkan read the first run's results
    as its own. Quoted twice now.
  - The Java check's notification never showed on Android 13 and later: its alarm came, but
    POST_NOTIFICATIONS was not granted and no one was there to answer. Its permissions are
    granted as it is installed (`adb install -g`).
  - The 3D check on Android 11's emulator failed each comparison: its frames were drawn by
    Vulkan, and the 3D view draws on the GPU through OpenGL -- so it drew on the CPU. The check
    asks for OpenGL's frames (`setGpuApis([gaGl])`).
  - Not yet: the device check's "A2" -- a scrolled page's pixels moved on the GPU, and drawn the
    same as whole -- fails in the emulator (Vulkan on SwiftShader there, llvmpipe here), as it did
    in 0.99.16, the last run that reached it; the real devices' workflow has no Firebase key set and
    runs none. For 0.99.20.
- **The Performance workflow on Windows** has run past its 90 minutes since 0.99.7 with nothing in
  its log (the benchmark says its table at the end; it took 35 minutes in 0.99.6); under Wine the
  same benchmark's scenes end in seconds. `tools/bench.py` says each scene that gave no
  result as it happens now, for the next run to show which -- the fix is for 0.99.20.
- **CI's test job has four hours**: the same tests took 85 minutes on one runner and 130 on
  another; with the steps after them, the three hours it had were close.

## 0.99.18

From Dial 2.15 and Ramsa TV 2.9.2 on Maleoon tablets (Vulkan 1.3, 120 and 144 Hz), Now Playing
2.7.1, the issues opened on GitHub and every workflow of the kit's CI: CI passes again on every
system, three of my apps are examples now, and the speed log says what Dial's and Ramsa TV's logs
left unsaid. Each change has a check that failed before it (`tests/test_v09918.nim`, the tests
named below, the CI jobs named below); numbers are before -> after.

**CI, every workflow** (red since 0.99.12: CI, Every system, Performance, Nightly)

- **Hot reload on gcc 14 and 15** (Ubuntu 26.04's runner): `jmp_buf` is an array in C, and its
  address passed to `setjmp` and `longjmp` is an error there, no longer a warning. It is passed as
  it is now (`test_hotreload`, gcc 14 here).
- **Metal's pipeline archive in the iOS Simulator** stopped the app as it started
  (`-[_MTLBinaryArchive serializeToURL]` asserts there, it returns no error); a virtual machine's
  Metal ("Apple Paravirtual device", CI's Macs) the same. No archive is kept on either: the
  pipelines are made as before 0.99.16. The Mac's live check asks for Metal by name (the workflow's
  `RETRO_GPU=cpu` is the other systems' -- it drew on the CPU and said so).
- **WebGPU in the browser check**: the runner's Google Chrome moved to 159, whose SwiftShader
  loses WebGPU's instance; the check uses Playwright's own Chromium, held at the version the kit is
  checked with (153), as the rest of the web check does.
- **The Wayland check's double click at 1x on the GPU** came as one: sway gave the window its
  focus with the first click. A click on the title first.
- **`test_v09910` on a Mac** said no wallpaper is read on a desktop; macOS's is read since
  0.99.11. **`test_v09915`** sent its warmed letters' glyphs in the page's first frame with the
  other tests running: the runner, short of memory, had the caches let go of them. The test keeps
  the machine's memory out of it (`pretendMemoryPressure`), and warms a page's real sizes.
- **Performance on the emulator**: a frame of 0.542 -> 0.597 ms was called worse -- an emulator's
  one run a scene moves a tenth from run to run. A device's frame time is worse past a quarter
  now, and past the runs' own spread everywhere (`tools/bench.py`).
- **Nightly**: `--mm:atomicArc` built again (`GC_orcStats` is ORC's alone); the 32-bit run gives
  a test its own flags (`test_noalloc`'s `-d:nimAllocStats`) and `readElfSymbols` reads 32-bit
  programs and libraries (ARM's Thumb addresses too: `test_apkinfo` found no functions in itself);
  the fuzzers' 32-bit run has its X11 libraries; two tests' servers were stopped after they were
  freed (ASan's use after free in their exit procs); three time limits are twice as long on a
  runner running every test three times over; Nimony's job says how many of the kit's modules it
  builds and fails no more (Nimony's main moves every day); the photo fuzzer runs 8,000 steps
  with ASan keeping less of what was freed (at step 17,400 the runner ran out of memory).
- **What the fuzzers found**: a PSD of a few bytes asked for a picture of 8.6 billion pixels
  (ASan: 32 GB) -- a PSD's merged picture is bounded by what its bytes can hold, its pixels too,
  and one that says no channels is damaged; a layer the same (a file of 470 bytes made one of a
  gigabyte, 13 seconds under the sanitizers to say it was damaged); a CMYK picture of one bit a
  pixel read past a plane's end; a font whose character ranges overlap took minutes in `charMap`
  -- no more characters are tried than Unicode has. The PSDs are fuzzing seeds now
  (`tests/fuzz/seeds/psd-*.psd`).
- **What the sanitizers found**: a glyph's points and a WebP's rows kept on a worker thread were
  never let go when it ended (a thread's own variables are not); they are now. A failed request's
  headers, written by libcurl through the answer's address, were lost when the failure replaced
  the answer (Nim takes that for the answer's first write and destroys nothing): let go first.
- **A chart's numbers on a 32-bit system** -- WebAssembly is one -- were made again every frame:
  Nim's `hash` of a float keeps its low 32 bits there, where 10, 20 and 40 hash alike, and the
  chart's kept numbers took each other's place. The kit hashes floats by all their bits
  (`hashF`): a chart's numbers, a text's size in the wrapped-lines and measured-text caches, a
  board's arrow, a shape's mesh.

**The issues**

- **#12, Retro Music's memory while it shows TV**: not found here. A live HLS stream of 720p
  watched in a `videoView` for five minutes grew as GStreamer's own `playbin` does alone, 12 to 16
  MB a minute, on the CPU and on the GPU, and the kit's own parts stayed the same size. Found on
  the way: an error of the stream's was let go unseen when the end was asked for first (GStreamer's
  bus drops what it is not asked for); both are asked for together now. A script can write the
  memory now (`memory:FILE`, below) for a report. The nightly workflow watches such a stream
  for four minutes now (`tests/streamsoak/run.sh`, ffmpeg's HLS served on 127.0.0.1): more than
  60 MB a minute after the first minute fails.
- **#11** (an antivirus's false alarm on a Windows build) is for 0.99.20.

**Dial 2.15**

- **The speed log counts a call once, the call round it ending a frame later**: a notification's
  Java methods were listed again as calls of their own when the notification's own span ended in
  the next frame. A span knows as it ends whether a call into the system is open round it on its
  thread (`ProfSpan.inner`).
- **Sound and buzz named**: `media.play`, `stop`, `volume` and `vibrate` are "system: media.play",
  "system: vibrate" in SYSTEM CALLS -- they went off the frame unnamed (an emulator's log lists
  both, Java's calls in them once, under "inside them").
- **The screen's change of rate said once**: "Refresh: 120 Hz ...; it changed while recording:
  144 Hz, 120 Hz from 10.5 s, each frame late by its own" at the top, "the screen changed its rate
  while counting" in the frame report, and a page counted at two rates says both ("144 Hz, then
  120 Hz"). `refreshChangesText()`.
- **A page's first frame says its glyphs by the size `warmText` takes**: "size 0.75, 12 px: 25"
  (it printed "size 0.7" for 0.75 and "size 1.3" for 1.35).
- **Warmed letters never make an atlas bigger**: a glyph made ahead goes in only where the atlas
  has room -- made bigger, an atlas is emptied, of the page's own letters too; Dial's atlases went
  2 to 6 MB. `warmText`'s doc says what a letter costs (four quarters of a pixel, some 1.3 KB at
  16 pixels) and to warm words not known at the start once they are (`framesShown() >= 3`).
- **The time before the next frame**: glyphs made ahead while a page animates by itself (Dial's
  Focus dots) take at most the time to the next frame, less 2 ms -- `warmText`'s 8 ms came before
  frames due sooner.
- **The memory while a page animates, the profiler and the speed log on**: on an Android
  emulator (Vulkan) 157.2 MB at the start, 158.5 after a minute, 158.6 after three -- Dial's 7.8
  MB a minute did not come back, and its atlases' part of it cannot now (above). Its "(no name)"
  memory is not the kit's to name: the kit maps no memory of its own, its allocator names its
  own.

**Ramsa TV 2.9.2**

- **Pictures that failed, by kind and server**: "timed out, ktv.im": 5 -- not five lines of a
  timeout's words, each with another port (`failKind`: timed out, refused, no such host, TLS, HTTP
  N, not a picture).
- **Vulkan's first pipelines made on the cores at once**, into the one cache: nothing cached,
  they took 243 ms of a first frame of 450 one after another.
- **A late frame's stretch named by the memos it lies between**: "after memo home:places, before
  memo prow:new" -- a page drawn from its memos had no controls to name it by.
- **`inPictureInPicture` and `pipChanged` ask Java only when Android says**: the small window's
  coming and going is told to the native side (`onPictureInPictureModeChanged`), and the answer is
  kept -- "system: inPip" was 0.7 to 2.7 ms of the player's frames; on an emulator the first ask
  took 40 ms, the ten after it 0.16 ms together.

**Now Playing 2.7.1**

- **`--media-sessions`** puts the media browser services' apps in `<queries>` too: a player with
  no icon in the launcher comes with its name and icons.

**Three apps in the examples**

- **Dial** (`examples/dial.nim`), **Ramsa TV** (`examples/ramsatv/`) and **Now Playing**
  (`examples/nowplaying/`), as they are released, with a picture each and a section in the
  examples' README; checked on every system with the others (`tools/examplescheck.sh` finds an app
  in a folder of its own), their own tests run in CI, an APK of each made in the Android job. Ramsa
  TV's folder is GPL-3 (its LICENSE: it carries FFmpeg's sound decoders, built for it -- the script
  that builds them and their sources are in it); the kit and its other examples are MIT, and the
  nimble package carries no example.

**The web view's engines**

- **`registerWebEngine(name, WebEngineProcs)`** and `webView(..., engineName = "name")`: an engine
  besides the kit's own -- the first step to CEF and WPE WebKit drawn in the GPU's frame. The
  system's engine is the first registered ("system"), unchanged; `webEngineNames()`.

**And**

- **A script writes the memory**: `RETRO_SCRIPT="wait:3;memory:at-rest.txt;quit"` -- `memoryReport`
  and every line of `memoryFacts`; the kit's fonts say which faces they are ("the kit's fonts: 3.4
  MB -- User 591 KB, Sans 506 KB, handed over 2.3 MB": the system's font as it came).
- **A closure written in a hot proc is made at each call**: the thread-end hooks above are procs
  of their own -- written in place, a frame of text in new sizes made 23 allocations
  (`test_noalloc`).

**Checked here**: the whole suite (344 tests) on Linux; this release's tests and those it changed
on Nim 2.2.6 too; `test_v09918`, `test_v09917` and `test_golden` under Wine on Direct3D 12 and 11
(`test_v09918` reads its own program's functions only where programs are ELF); the stream soak;
an Android emulator (Vulkan): the memory, sound and buzz named, picture in picture asked once,
the media sessions read. **Not run on a device**: the tablets' numbers -- Vulkan's first pipelines
made at once (SwiftShader keeps no pipelines in its cache), a page's frames at 120 and 144 Hz.

## 0.99.17

From Dial 2.13 and Ramsa TV 2.9.0 on Maleoon tablets (Android 12, Vulkan 1.3, 120 and 144 Hz),
Now Playing on the desktop and the list left after 0.99.16: a report that says where the time went
and why pictures failed, Vulkan's pipelines kept on Android, fewer calls into Java, and three more
examples at rest with nothing made. Each change has a check that failed before it
(`tests/test_v09917.nim`, `tests/test_noalloc.nim`, `tests/test_apk.nim`,
`tests/test_gpubackends.nim`, `tools/restallocs.sh`); numbers are before -> after.

**Ramsa TV 2.9.0**

- **Vulkan's pipelines on Android**: the first frame took 333 ms, 161 of them "Vulkan's pipelines
  made (none cached)", on every start. The folder for the pipelines (`gpuCacheFolder`) was set
  after the window was made -- where the window brings the GPU up with it, as an APK's can, Vulkan
  started with no folder: nothing read, nothing kept. It is set before the window now. The report
  says where the cache is and what came of it: "Vulkan's pipeline cache: PATH, 212 KB read" (or
  "nothing there to read", or "none: no folder for it"), and "Vulkan's pipeline cache written:
  PATH, 212 KB" (or why not).
- **Where in a container's own code the time went**: "in the page: panel tv:home 43.4" with every
  memo in it under 2 ms said nothing of which part. A late frame's slowest container now says its
  longest stretch of the app's own code and between which of its parts: "in the page: panel
  tv:home 43.4 (its longest stretch of the app's own code 38.2, after memo tv:row3, before memo
  tv:row4)". The stretches are measured only while the profiler is on. Sampling the app's stack
  while a frame is late was not done: a release build has no stack trace, and its procs' names are
  not in an APK's library (`profiled("name"): ...` names a part of the app's own; its span shows in
  the slow frame's line).
- **Why the pictures failed, counted**: the report's line `pictures that failed: 34 -- "HTTP
  404": 30, "timed out": 4`, written by the kit; `picturesFailedText()` gives it.
- **A picture's arrival outside a memo**: said, not changed. Outside a `memo` the kit keeps no
  drawing of the page, so drawing a picture that came means running the page's code. A row in a
  `memo` draws its picture into its place without its code running (0.99.16).
- **What Ramsa TV still does itself** -- the kit has: its playlist put in order on a worker with
  its own pass after it (`indexListAsync(names, groups, texts, pass)`: groups as shelves, `findIn`
  for lookups, the pass's result taken with the index in one move); its report's own lines
  (`speedLogNote` for plays and events, `frameReportNotes` for the frame report's); memory over
  time (the speed log samples it every 5 seconds and says how it grew).

**Dial 2.13**

- **`cancelNotifyAt` on Android asks Java only for a tag it set**: the tags set are kept on the
  Nim side too (a file beside the store, written at a frame's end), so a tag never set, or taken
  away already, costs nothing -- 48 calls into Java a minute before. An app updated from 0.99.16
  asks Java's own tags once (RetroAlarm's "tags"). `notifyAtTagsKept()`.
- **The speed log counts a call once**: a call into the system inside another on its thread (a
  notification's Java methods, `cancel` inside `cancelNotifyAt`) was counted twice and listed
  line by line; it is counted under its outer call now, and shown ("inside them: ...") only when
  it took 2 ms or more.
- **"present" said in parts**: the GPU's frame begun, the pictures owed sent and the tiles
  compared are spans of their own, and a slow frame's line says what of "present" is in none of
  them ("present in none of its parts 5.5").
- **"The rest" of the memory named**: its own bytes by the mappings' names ("the rest, its own by
  name: (no name: anonymous memory) 18.2 MB, ..."), and the kit's GPU textures counted by part
  (`drawingTextures`: atlases, pictures' tiles, blurs kept, blurs' spares, the frame kept) -- of
  Dial's 68 textures, the blurs' spares are at most 64 (`FxSpareMost`).
- **After a rest, the blurs the last frame used are kept**: the deep trim let go of every spare
  texture, so the first frame after made them again; the ones used in the frame before stay.
- **A stutter is two gaps, or one past two refreshes**: one gap of 16.7 ms in 59 frames at 120 Hz
  was called a stutter.
- **`powerSavingNow` and `haptic` off the frame on Android**: each was a call into Java in the
  frame (5 and 13 in Dial's log); `powerSavingNow` (the kit asks it every few seconds) gives Java's
  last answer and asks again on the kit's thread, `haptic` hands its buzz there.
- **`warmText` makes what a page's first frame needs**: a glyph is made for its quarter of a
  pixel, and a line warmed at the left edge had only those of its own phase (Dial's World page
  still made 26); it makes all four now, 8 ms at a time while nothing moves (3 before) -- the
  other three sent to the GPU's atlas only where it has room, so the lines' own are never pushed
  out. A page's
  first frame says what it still made: "its first frame: glyphs not made ahead 59 (size 1.4: 25,
  bold 1.6: 5, ...)" -- what to pass to `warmText`. The glyphs it makes are the CPU's and the
  GPU's both (the CPU path draws from them, `test_v09917`).

**Now Playing**

- **`retroapk --media-sessions`** adds INTERNET (a session's picture at an address) and the
  launchers' apps to `<queries>` (`sessionAppIcon`, `openSessionApp`) -- not QUERY_ALL_PACKAGES,
  which Play asks a reason for.
- **`pictureFromBytes(data, maxW, maxH)`** (retroui/imaging): a file's bytes -- PNG, JPEG (decoded
  small when it is bigger than asked), GIF's first frame, BMP, WebP -- as a picture no larger than
  asked; nil for bytes that are none. `sessionArt`'s doc named `decodeImage`, which was not public.

**Frames at rest make nothing** (built with `-d:nimAllocStats`)

- **invoice, ledger and charts** examples: 133, 538 and 243 allocations a frame -> none
  (`tools/restallocs.sh`, in CI with the five of 0.99.16). In the kit: `numberEdit` made its
  number text and copied its state twice each frame, and read its text with two new strings while
  it had the focus (`parseNumber`); `combo` copied every item to measure it and the chosen one to
  draw it; `grid`'s column titles were copied (`tr`); a chart copied its options to set its title,
  its labels, its legend's entries and a pie's slices' ends and shares; `reportView` copied its
  title to compare it; a closed `msgBox` wrapped and measured its message; a `tree`'s nodes' paths
  were made anew, and a closure a row. The examples write their cells and status lines in place
  (`addNumber`, `addDate`, `grid`'s `into`) and make their document again only when its data
  changed.
- **Phone controls cut to fit**: alert and sheet titles, segmented and tab labels, cards, rows,
  bars and buttons copied their text each frame through `ellipsize` (a text that fits was copied
  too); `ellipsizeKept` now.
- **`accessName` is a template**: its name is made only while a screen reader is on -- "Line " &
  $i for each row each frame was the app's allocations at rest.
- **RETRO_SCRIPT's `frames:N`** counts as the user has them: the tree for screen readers is not
  made unless one is on (the driver made it for itself each frame). `tools/restallocs.sh`
  takes NAME@CONTROL -- a page that clicking CONTROL opens.
- **grow and podcast, page by page**: grow's plan page 61 allocations a frame -> 11, its result
  page 57 -> 25 (its 3D bars turn all the time: not at rest), podcast's sections 14 -> 9. The
  kit's part is gone -- a progress bar's digits (`drawTabular`), a bar button's key, a progress
  ring's percentage, a KPI tile's change and trend line, a 3D view's meshes copied --; what is left
  is the examples' own words made each frame ("In " & $years, a money value, a count on a
  button), which they keep as written: they show the plain way.
- `addNumber(s, v, decimals, thousands)` and `addDate(s, d)` (retroui/business): `formatNumber`'s
  and `$`'s text added to a string, nothing made on the way.

**The kit's list**

- `tools/warncheck.sh`: an unused import on Android (uirelays' services) and on the web
  (offframe), and one in `test_v09915` -- none now.
- **The Java check on real phones and tablets**: as a Game Loop test in Firebase Test Lab
  (`devices.yml`, after the device check), its lines brought back; the notification with the app
  closed is said as INFO there (no script kills it).
- **The system font's text on Android** reuses one Bitmap, its Canvas and an int[] (grown as a run
  needs) and reads only the run's pixels -- a new Bitmap, Canvas and int[] for each run drawn were
  Java's garbage each frame such text was drawn.
- **A control that covers another's presses** (`pressWarnings`, a debug build): the gallery's
  Windows page said one -- an MDI window's scroll bar ran over its size grip, its lower arrow and
  the grip one place. The bar ends above the grip now, as Windows has it; a scroll bar with no
  thumb asks for no thumb's place. The warning says both places now ("(406,367 17x17) covers 1
  ... (406,367 17x17)"): a kit's control asked from the app's code said only the app's line. The
  Appearance dialog said nothing here, in a debug build.
- **A 3D view does not copy its meshes**: posing a mesh and drawing it copied it each frame, its
  points and all (grow's result page, its bars turning).
- A KPI tile's change, a trend line and a progress ring write their text and points in place.

**Run on Android 12** (its emulator, x86_64, software only -- SwiftShader's Vulkan 1.3), a check app
started twice: Vulkan's pipeline cache at `/data/user/0/APP/cache/gpu/vulkan-...-0.99.17.pipelines`,
written by the first run and read by the second (the report's two lines); `cancelNotifyAt` of a tag
never set 17 ms on the second start (reading the tags' file once), 0.3 ms for a tag set -- the first
start's first call 511 ms in the software emulator (the kit's thread for system calls made); the
tags kept; `pictureFromBytes`; `haptic` 0.15-0.27 ms and `powerSavingNow` 0.01-0.1 ms in a frame; six
runs of Thai (drawn by the system's font) a frame made no Java garbage that could be told from the
frames without them. **Under Wine** (Direct3D 12 and 11): `test_v09916` five times on D3D12 -- its
rate check's failure seen once did not come again --, `test_v09917` and `test_golden` on both.
**Not run on a device**: the tablets' numbers (the 333 ms first frame, the glyphs a page made).
**Not done**: more of the kit under Nimony (Nim 3).

## 0.99.16

From Ramsa TV 2.8.3 on a tablet, Dial 2.5-2.12's speed logs on a Maleoon tablet (Android 12,
Vulkan 1.3, 120 Hz) and the list left after 0.99.15: pictures that come, a list kept in its own
order, a recording with no player, the speed log as one source, the frames at rest of five
examples and of a whole app's pages (Retro Tasks) allocating nothing, and Java asked only when it
has something for the app. Each change has a check that failed before it (`tests/test_v09916.nim`,
`tests/test_dialfixes.nim`, `tests/test_noalloc.nim`, `tools/restallocs.sh`); numbers are before ->
after.

**Ramsa TV (confirmed on the device)**

- **Android: the cache folder is the app's own** (`privateTempDir`, in uirelays' services): it
  was /data/local/tmp, which an app cannot write -- every picture downloaded, never kept, and the
  same for htmlview's, photo's and update's files. Now Android's cache folder of the app (asked
  once), the app's data folder where that fails. Not run on a phone here: the mock is not an APK.
- **A picture whose file the cache already holds comes**: `fetchAsync` of a kept address answered
  before the group's handler was set to hear it (`hitsDue`, handed to it at the next pump) -- on
  every run after the first, no web picture came. A second run's poster comes now, without the
  network (`test_v09916`).
- **Why a picture failed**: `pictureError(src)` -- the download's own words ("HTTP 404", curl's)
  or "this picture cannot be read" --, `picturesFailed()` a count.
- **Pictures in a memo's code**: `pictureBitmap(src, w, h, keep = true)` asked once and kept asked
  for until it comes; in a `memo`'s code a picture not there yet is noted by the memo -- a
  `pictureBitmap` one runs the memo's code again once it comes (3 runs in 8 frames, not each
  frame), a `pictureAt` one is drawn into its place with the memo replayed: Ramsa TV's Home ran its
  code again, 30-55 ms, for every poster that came; once now (`runs == 1`).
- **A late frame's slowest parts named**: while the profiler is on, a frame late by its own work
  gets spans "in the page: group Posters 40.1" -- its three slowest containers by their own time
  -- and "memo: home 25.1" for a memo's making; "page" alone said nothing of which part. The
  containers are timed while the profiler is on (`frameTimesOn` before only), the report's rate
  until the screen's is known.
- **The first frame's 250-350 ms named**: Vulkan's "screen: the window's images made" and
  "screen: Vulkan's pipelines made (from the cache)" or "(none cached)" -- what the first
  present waits for, in the report; not made faster (that needs the tablet's numbers).
- **A long list in its provider's order**: `indexList(..., byName = false)` keeps each group's
  records as they came (a provider's channel numbers), groups as before; `indexListAsync(...,
  pass = proc (ix: var ListIndex; names, groups, texts: seq[string]): T)` runs the app's own pass on
  the same worker after the order is made -- its pinned channels first, its counts -- and gives
  `(ix, own)` in one move.
- **A recording that outlives the player** (`recordStream(url, path, seconds, headers)`, a job, in
  `retroui/jobs`): a live stream recorded from its address with no player -- HLS's pieces one after
  another (the variant of the most bits, fragmented MP4 with its header; an encrypted one is not),
  an MPEG-TS stream as it comes --, to its end, after `seconds`, or `stopDownload(path)`; what came
  kept whole. A timer's recording, one going on after the channel was left. Not on iOS for a stream
  without end (its HTTP gives a body whole). retro_exoplayer's `streamRecord` points to it.

**Dial 2.12 (from its patch, over 0.99.15)**

- **A short rest keeps what the next frame needs** (`restDeepMs`, 60 s; `trimDrawingAtRest(deep)`):
  after `restTrimMs` (3 s with nothing new shown) the kit let go of the frame kept (a texture the
  screen's size), a scroll's rows, the atlases grown, the blurs' spare textures and Vulkan's own
  image -- so a tap three seconds after the last one made them all again in its first frame: 10 to
  18 ms waiting in "present" with 0.5 ms drawn, a tap's frames 16 to 25 ms apart, a page's glyphs
  drawn again. At the first rest only what the screen does not show goes (pictures' textures, the
  blurs, the app's `onRest`); the rest after `restDeepMs`.
- **A blur whose reach changes each frame takes the textures of the frame before**: what it reads
  is taken in steps of 16 pixels each way (more round it, never less), and the spare textures are
  kept by what they hold (8 MB, 64 of them) not by 8 -- five small blurs, each a pixel wider than
  the frame before, asked for sizes no spare one had: 15 textures made a frame ("GPU blur textures
  made 5", 8.9 ms of drawing in a frame on the tablet), none now.
- **A sound and a buzz asked off the frame** (Android: `playSound`, `stopSound`, a sound's volume,
  `vibrate`): Java makes a player and readies it in the call -- 35 to 72 ms in the frame that
  asked, three frames running as a timer's bell rang on the tablet ("sheets 70.6" of a 71.7 ms
  frame in Dial 2.10's log). On the kit's thread for such calls now, in the order asked; `playSound`
  answers its number at once. `mediaAsks = true` for a test that reads what was asked at once.
- **`memoryFacts`: what is the program's own** beside each part's resident size -- its private
  pages and its fair share of the shared ones (PSS) --, and Java's part apart: its heap, the code
  made as it runs (JIT), the app's own dex, the system's code shared with every app. 160 MB
  resident of a small app read as its own; Java held 6 MB of objects.

**The speed log, one source** (Dial 2.12's notes)

- **One rate**: "Refresh: 60 Hz (as the frame report counts by)" -- it said "48 Hz" (the screen's
  guess under Xvfb) over a report counted at 60.
- **The app's own lines**: `speedLogNote(line)` -- at the log's top (its build, its server), or
  under NOTES with the second it was said while it records.
- **A control of the app's own**, shown in its doc: `startSpeedLog`, `stopSpeedLog`, `speedLogText`.
- **FINDINGS**: "the N late frames' time went to" only past three late frames, with their count;
  a tap's "0 frames" left out (a finger held still asks for none); each system call's count a
  second, and a finding for one called five times a second or more (each is a call into Java: its
  strings, its answer -- where a timer's Java garbage would show).
- **The app's frame report left on**: a log started while the app's own report counts does not
  start it again (its pages let go) nor stop it at the end; the log says so.
- **A gesture of its own**: `speedLogGesture = true` -- two fingers held still two seconds, or
  Ctrl+Alt+Shift+L -- opens the log's control over any page.
- "Allocations" are allocations, said in the log: a string copied into the room it had is none.
- **notifyAt on Linux, 36-101 ms**: two programs and the user's systemd answering each over D-Bus
  -- `systemctl --user stop` of the tag's timer, then `systemd-run --user`; off the frame. The stop
  is not run for a tag never set now (one program, not two, for a new alarm).
- The command-line tools' sources are `src/retroapk.nim`, `src/retroios.nim`, `src/retrokit.nim`
  (BUILDING says so); `tools/` holds the kit's scripts.

**Frames at rest allocate nothing** (built with `-d:nimAllocStats`; a frame of each alone, 30
frames)

- `alertBox` 7 -> 0 (its id glued from its words, its title and message copied, its lines wrapped
  anew), `actionSheet` 2 -> 0 (Gloss's shade 1 more), `materialLabel` 2 -> 0 (capitals kept),
  `label` of two lines 7 -> 0 and wrapped 13 -> 0 (its lines kept, by its text, room and style),
  `grid(cols, data, sel)` 25 -> 0 (no closure, no cell copied), a line chart 76 -> 0 (its axis's
  numbers written twice a frame, its series copied), the Open dialog 81 -> 0 (its preview's facts,
  its path's parts, its rows' sizes and dates; `fileList`'s closures made only for icons and
  groups, and with Nim 2.2 the table of kinds of file was copied as it was read), the access tree
  while a screen reader or a script listens 16 -> 0 (each node's strings in the room of the last
  frame's).
- **A whole app's pages, none** (Retro Tasks 1.0.9, `examples/tasks`, a phone's and a tablet's: its lists,
  a list, Today, Upcoming, Completed, a task, a list in Edit, its notes, a note, a search, its
  settings, Appearance -- 16 to 166 a frame each before): the app's own words kept (the page read
  where it is kept, its part after ":" until the page changes, the rows' keys and the bars' words
  written in strings kept from frame to frame, a task's day and a note's title and preview made
  when they change, its lists filled in lists kept the same way, sorted in place), and the kit's
  under it -- `dateWheels`' days and years and `timeWheels`' hours and minutes written once (84 a
  frame for a day's wheels), a wheel's item drawn where it is, a row's detail and a bar's title that
  fit drawn as they are, a text cut short kept cut (`ellipsizeKept`; `textEllipsized` uses it), a
  group's header and footer, a settings row's detail, `settingCombo`'s chosen one and its closure
  made only for a row in a dialog, Appearance's lists and numbers, several empty states kept
  (a tablet's two columns took each other's), `systemFontName` read in place.
- The kit's sweep of old controls' states, each 1,024th frame, made a list each time: kept.
- 37 more ids glued from a kind and a key made with no string (`chip`, `stepper`, `marquee`,
  `roundButton`, `indexBar`, `swipeRow`...); `statusbar` (its parts copied, read for a reader),
  `spin` (its value and name), an icon button's tip, `beginTabs`, `breadcrumb`, a glass card's
  layers (`reorderSpans`, moved, not copied), `inkReach`'s key, the glass gauge's numbers,
  `ninePatch` (a closure each draw), a text box's value read by a reader, `drawFacts`, `canGoUp`,
  file kinds and pictures known by their extension with nothing made.
- The driver of `RETRO_SCRIPT` copied what it waited for each frame (3 a frame): read in place.
- **Five examples at rest, none** (`tools/restallocs.sh`, in CI: 120 frames each after `wait:2`,
  counted by `frames:N`, which says its count now): hello 3 -> 0, notepad 10 -> 0, sevenguis 18 ->
  0, bmi 40 -> 0, skinned 5 -> 0 -- their own strings kept (a title, a status line, a sentence)
  besides the kit's; it passes with Nim 2.2.6 too. The charts example's series and title are kept
  until a choice changes. Left: invoice, ledger, charts' other kinds.
- `translating()`: a text drawn as it is when no language is set (`tr` copies).

**Java asked only when it has something** (Dial's 6 MB of Java's garbage a minute)

- **The polls an app asks every frame** -- `notificationActions`, `sharedIn`, `takeLink`,
  `storeEvent`, the packages' events (`onGlue`), a media session's keys -- each crossed into Java
  every frame: its name and argument made Java strings, the answer an array, `takeLink` and
  `storeEvent` by reflection. At 120 Hz that is Java's garbage by the megabyte a minute with
  nothing happening. Java counts what it keeps for the app now (the loop's wake, `nativeWake`, from
  a notification's button, a share, a link, a package's event, a media key, the store), and each
  poll asks Java only when that count moved, at its first frame and every 5 seconds besides
  (`askJava`, `SystemRelays.javaPosted`). Still cheap to ask every frame.
- **Every call into the system named**: each `systemCall` is a span "system: NAME" while the
  profiler is on (`systemCallSpan`), so the speed log counts each a second -- the kit's own polls
  were in no span, and the log could not name them.
- **Text the kit's fonts lack** (emoji, a script none of them has) was measured by the system at
  every `textWidth` -- on Android a call into Java with a string made there: its widths kept.
- classes.dex is built against an android.jar of API 33 or later (`tools/android/build_dex.sh`).

**CI and tools**

- With Nim 2.2.6 (CI's other compiler) `test_noalloc` failed: the Open dialog made 3 a frame there
  (Nim 2.2 copied the table of kinds of file as it read it), and 2.2.6's report of the failed check
  crashed. None now with either; `tools/restallocs.sh` passes with both.
- The Java check (`tests/android/javacheck.nim`, `javacheck.sh`) in the systems workflow's emulator:
  the cache folder, a sound and a buzz asked in a frame, the polls' garbage in Java, `notifyAt` with
  the app's process killed.
- The examples read for iOS in CI (`EXAMPLES_FOR=ios`: all 31 pass).
- `retroweb` (`retrokit web`) finds clang as the PATH has it: with ccache's folder first it found
  ccache itself and called it with clang's options (`test_player` failed so); `retroios` too.
- `tools/apicheck.py` fails when the kit's modules do not build for their docs -- the combined doc
  build had failed quietly (netconn's posix names, two modules' in a doc build), and netconn's
  exports were missing from docs/api.txt.
- Nimony is built as its README says now -- its `hastur` tool is a folder of its own, and the
  nightly job's command built nothing; checked here: the compiler and its tools built, and 3 of
  the kit's 12 pure modules pass `nimony c` (the reasons of the others in docs/nim3.md).
  docs/nim3.md has what Nimony's differences from Nim 2 change for the kit.
- The README's table of tests has 0.99.7's to 0.99.16's; the guide (docs/controls.md) has
  `ninePatch` and `speedLog`.

**Renamed**: retroui/nnet's error is `ModelError` -- it was `NetError`, which retroui/netconn's
connections (and imap, pop3, ews) raise too: an app with both could not name either (found once
the doc build above read netconn). `NetError` in nnet stays a deprecated name for a release.

**Fixed**: `sheetScrim` left its sheet the dialog on top to the frame's end -- what was drawn after
its layer was in it; until its layer is popped now (`layerDepth`, `layerPopped`). `apicheck`'s
doc build (above).

**Measured, not changed**: a nine-patch is one draw on the GPU already (one quad a part, one
texture); Gloss's parts a picture could draw (stitched leather, torn paper) stay listed, not
changed.

**Run on Android 12** (its emulator, x86_64, software only -- no device here), a check app built
with 0.99.15's kit and with this one: the cache folder `/data/local/tmp/...`, not writable ->
`/data/user/0/APP/cache/...`, written and read back; `playSound` asked in a frame 7,869 ms -> 20 ms
and `vibrate` 599 -> 0.25 ms (software emulation: a tablet's were 35-72 ms before); three polls asked
each frame 2,812 bytes of Java's garbage a frame -> none measured (ART's `art.gc.bytes-allocated`,
frames asking nothing beside: 19 MB a minute at 120 Hz before); `notifyAt` with the app's process
killed: Android started it for the alarm and its notification came, with both kits. The same checks
run in the systems workflow's emulator now (`tests/android/javacheck.nim`, Android 11, 15 and 16).
**Not run on a device**: the Java parts of `memoryFacts` and the first frame's spans on the tablet;
Vulkan ran under its validation layer (lavapipe) here, not on a GPU.

## 0.99.15

From Dial's speed logs on a Maleoon tablet (Android 12, Vulkan 1.3, 120 Hz) and Now Playing's
runs on the desktop: what was left around the drawing, the kit's own speed log, the Nim 2 rules
measured on the kit, the kit kept ready for Nim 3, a picture as a frame, and the skill split in
parts. Each change has a test that failed before it; numbers are before -> after.

**Seen on the tablet**

- **The kit's calls into the system, timed**: every Java call and every glue call is a span of
  the frame report ("system: keepScreenOn", "system: share", "system: haptic", the wallpaper's,
  the files'...), with no work in the app; one that runs on the kit's thread and ends between
  frames is the next frame's, before it ("before it, off the frame"; `ProfSpan.at` below 0) --
  such spans were lost before. `offFrame(name, work)` names one.
- **`floatingPlace()` is a read**: the kit keeps the floating window's place as it moves it and
  asks Android off the frame, a few times a second while it floats -- a call into the system
  each frame before.
- **`cancelNotifyAt` of a tag that is not set does nothing**: no file written, no system call (8
  such cancels then 3 alarms: 11 writes in 0.99.13, 1 in 0.99.14, 1 now and no cancel asked of the
  system).
- **Memory, counted for the next log**: `memoryFacts()` adds the Vulkan backend's textures and
  buffers (their size), those let go and not yet destroyed, the descriptor sets the last frame
  took; the Java objects the app keeps (Android); the pictures `picture` keeps; the profiler's
  frames and spans and the frame report's pages (`profilerFacts`); a module adds its own
  (`memoryFactsMore`). A Vulkan soak on Linux (lavapipe off the screen, 20,000 Dial-like frames --
  digits, dots, an arc, a blur --, the frame report on): 127.4 MB, one step to 147.7 MB between
  frames 2,000 and 4,000, then flat to the end; the backend's counts flat all along (8 textures,
  2 buffers, none waiting to be destroyed, one descriptor set a frame), the profiler's 120 frames.
  So the tablet's 8 MB a minute is not these; its next speed log names what grows.
- **The waits for the screen named apart**: Vulkan's wait for the frame before ("screen: the frame
  before done"), for the window's image ("screen: the window's image") and the present ("screen:
  shown") are spans, and their time is the frame's wait for the screen, not its work.
- **An atlas grown between frames**: an atlas past 60 % full gets its next size made while nothing
  moves; the frame that fills it takes it ("GPU atlas grown (made ahead)") -- the texture was made
  in that frame (2048 x 2048: 18.2 ms of a Maleoon's frame).
- **A page's glyphs made ahead**: `warmText(lines, style, color)` notes a page's words; while
  nothing moves their glyphs are made and, on the GPU, sent to the atlas. The page's first frame
  sends none: 5 lines of a clock page, 0 uploads (not made ahead: 44) -- Dial's World page made
  88 glyphs and sent 138 masks in its first frame, 13.3 ms.
- **"Animating" apart from "at rest"**: a frame no input brought, asked for by the clock
  (`wakeIn`, a spring, a clock) is `fdAnimating` in the report; at rest is frames input brought with
  nothing moving (a timer's 14 frames: "at rest" before).
- **The frame report**: each slowest frame's line says its wait for the screen ("waited for the
  screen 11.4"); "input: N frames took it, M more ran to show what it changed (2.00 frames an
  input)" -- `PageReport.inputs`, `secondPasses`, `FrameProfile.input`, `secondPass`.
- **runWhenStill's capture**: the doc of `job` says what `runWhenStill`'s says: a closure gets what
  it captured; a loop at a module's top level shares its variable -- make each in a proc.

**The Nim 2 rules, measured on the kit** (kept only where the numbers moved)

- **Nothing made in a frame that changed nothing**, counted: built with `-d:nimAllocStats`, the
  profiler's counter "allocations" a frame (`frameAllocs`), and `RETRO_STRICT=1` says each frame
  that changed nothing on the screen and made some (once a second); `RETRO_SCRIPT` takes
  `frames:N` (frames with nothing changed). Found and fixed: a text box measured its caret with
  three new strings a frame (hello's form: 103 in 30 frames -> 0); an icon button's id (1 -> 0);
  `segmented` (1 -> 0); a pill with an icon (1 -> 0); `emptyState` (4 -> 0, its lines kept while
  its words and width stay); the Glass look's gauge (40 -> 0 for Retro BMI's); a report's pages on
  their desk -- every page's drawing copied each frame, and a closure made each frame (invoice:
  some 50 -> 0); 62 ids of a kind and a key made a string each frame -- now `idOfLabel` (the same
  ids) and `pushIdOf(kind, key)`; the frame's sweep of old states copied each one (every 1024
  frames). `tests/test_noalloc.nim` has these scenes. In the examples, what is still made each
  frame is the app's own (strings it builds, charts parsed from a table) and the access tree while
  a screen reader or a script listens: not yet none for five examples.
- **Copies**: `--expandArc` on the frame's procs (`beginFrame`, `endFrame`, `button`, `place`,
  `text`, `fill`, `present`): none. `label` copies text on several lines or wrapped (as before).
  A proc's `lent` result taken into a `let` copied it: a report's pages are read in place.
- **No cycles**: `test_noalloc` built with `-d:nimOrcStats` frees no cyclic object in any scene (the
  profiler counts "cyclic objects freed"); under `--mm:arc` Valgrind finds nothing lost in
  `test_v09915` and `test_widgets`; under `--mm:atomicArc` -- Nim 3's only model --
  `test_v09915`, `test_noalloc` and `test_widgets` pass. The nightly's "memory" job runs them, and
  two apps' smoke runs under Valgrind (`RETRO_SMOKE_FLAGS`, `RETRO_SMOKE_WRAP` in
  `tests/smoke/run.sh`).
- **Jobs of a key**: `job(work, key = "search", debounce = 250)` -- a new one of the key cancels the
  one before; `debounce` starts it once the asking stops (four asked 10 ms apart: one ran, the
  last). `query(key, load, group = "find", debounce = 250)` stops the load of the key before, not
  tried again. The kit's system calls stay on `offFrame`'s thread: in the order asked, which the
  jobs' four workers do not keep.
- **Left out, measured**: a second frame after a press or a release nothing took would save a
  frame only on taps beside every control, and apps read `ui.pressed` themselves (ten places in
  the examples) -- their change would show an input late; `{.raises: [].}` on the frame's path
  would bind every app's frame code to it. Text widths were already kept by their content.

**Nim 3 (Nimony)**: docs/nim3.md -- where the kit stands (atomicArc passes; six macros: `app`,
`keep`, `retroGlue`, `objcSend`, `webBind`, `winapi`; no `method`; nil, raises and `func`
counted) and the rules for new code; a nightly job, allowed to fail, builds Nimony and runs
`nimony c` on twelve pure modules.

**New**

- **The speed log** (`retroui/speedlog`): `speedLog()` -- Record, Stop, Copy, Share -- one text: the
  device and how it draws (Vulkan's present mode), the memory at launch, at the start, every 5 s
  and at the end, each page's frames by state as a share of a refresh, each touch (tap or drag,
  held, moved, frames, the longest gap while it moved), the kit's system calls timed, allocations a
  frame, FINDINGS in plain words (SLOW, STUTTERS, GOOD per page; where the late frames' time went;
  which drag stuttered; how the memory grew), then the frame report. `startSpeedLog`,
  `stopSpeedLog`, `speedLogText`, `speedLogRecording`; `frameWatchers` (each frame as it ends).
- **`ninePatch`** (`retroui/ninepatch`): a picture drawn with its corners kept and its sides and
  middle stretched or tiled (`neStretch`, `neTile`), the middle left out (`fill = false`), tinted;
  insets in the picture's pixels, corners in dp; 1x, 2x, 3x chosen by the screen; Android's .9.png
  read (`ninePatchOf(png9)`, its padding: `ninePadding`). On the GPU, one draw. The looks do not
  use it: Classic's bevels stay lines; in Gloss, what only a picture could draw (stitched leather,
  torn paper, an embossed bar) is listed before any is changed. `examples/skinned.nim`: a skinned
  button and a stitched panel.
- **`sheetScrim(t, sheet, key)`**: what a sheet of your own has round it -- the page dimmed by `t`,
  true for a tap beside it, Esc or Back, the sheet the dialog on top while it shows;
  `sheetCard(..., aboveKeyboard = true)` lifts it over the keyboard.
- **`profiledCall(name, work)`**: a span in one line (`of 0: profiledCall("dial", drawDial)`).
- **`glassMaterial(..., shows = 0.3)`**: how much shows through, per call.
- **`wallpaperState()`**: `wsReady`, `wsAsking`, `wsRefused`, `wsNone` -- why `wallpaperPicture` is nil.
- **`floatingClose = fcHide`**: the floating window's close box hides it and the app runs on.
- **The media session's buttons**: the app's notification's actions come with its own ("n:0"...);
  docs/system.md lists what the session covers.
- **The skill in parts**: `skills/retroui/SKILL.md` (the rules, a first app, three recipes, which
  reference to read), `references/` (controls, async, animation-games, looks, device, packaging,
  performance, troubleshooting, nim-rules -- each ending with its common mistakes and five lines),
  `CHANGES.md`.

**Fixed**: an iOS app that notifies builds again -- 0.99.14 asked Android's `androidApp` where an
iOS build did not know it (Retro Tasks and Notepad for iOS: `nim check` failed).

**Not run on the systems themselves**: everything Android -- the Java calls as spans, the floating
window's place, `wallpaperState`, the notification's buttons in the media session (built with the
sysroot and the NDK, the Java compiled; not on a phone) -- and the Maleoon's numbers: the atlas made
ahead, a page's glyphs sent ahead and the waits named apart ran under Vulkan's validation layer
(lavapipe) and on OpenGL (llvmpipe). Whether the tablet's memory stops growing, and why the first
frame after a rest waits in "present", needs the next speed log from the tablet (its present mode
is in it now; `RETRO_VULKAN_MAILBOX=1` was not tried there).

## 0.99.14

From Dial 2.4's speed log on a tablet (Android 12, a Maleoon GPU, Vulkan 1.3, 120 Hz): the drawing
was fast -- 0.8 to 2.7 ms of work a frame --; what was slow was around it. Each fix with a test
that failed before it.

- **Calls into the system off the frame** (`retroui/offframe`: `offFrame`, `offFramePending`,
  `offFrameWait`): on Android `notify`, `clearNotification`, `setBadge`, `keepScreenOn`,
  `notifyAt` and `cancelNotifyAt` -- Java calls of 10 to 46 ms each, in the frame that asked --
  run on a thread of the kit's for such calls, in the order asked; the frame is drawn on time.
  `notify` answers as the last post did (false once the user refused), `keepScreenOn` and
  `notifyAt` true: asked. `notifyWait` waits for them too.
- **`notifyAt` written once a frame**: what is set and taken in a frame is written at its end,
  once -- each call wrote the file before --, and on Linux and the BSDs the system's schedule
  (systemd-run, systemctl: processes) is set off the frame too (a save with 8 taken and 3 set:
  30-50 ms before). Windows' toasts and Apple's notification center are still asked on the
  drawing thread (their objects are its); a program without frames writes at once, as before.
- **Dots under a small blur send the GPU nothing**: `discs` none of which overlaps another (a dot
  matrix, a dial's ticks; up to 512) are each drawn as `disc` draws one -- the GPU's shader, no
  mask --, so a cell of dots changing each frame sends nothing (Dial's 6 x 10 dot cell sent its
  mask, 6912 pixels, each frame: that was the upload, not the blur); a shape of one color keeps
  its mask as it fades or changes color (the GPU gives the alpha as it draws); a blur made again
  each frame -- what is under it moving -- takes the textures of the blurs before it of its size,
  not three new ones a frame (a texture made and let go of costs a Maleoon's Vulkan milliseconds).
- **The frame report by each frame's own work**: a frame's time has the wait for the screen in
  it (11.6 ms of which 11.4 waiting: 0.3 ms of work); `frameReportText` prints each frame's own
  work beside its time, keeps the slowest by their own work, and counts the late ones by the
  screen's own refresh -- late: more work than a refresh has time for (8.3 ms at 120 Hz), and
  past two -- not by 16, 33 and 50 ms (`FrameProfile.workMs`, `screenMs`, `refreshHz`;
  `FrameCount.late`, `lateTwice`, `workMs`, `maxWorkMs`, `refreshHz`; `over16`... by own work;
  `profScreen`, the kit's).
- **Where the memory is**: `memoryFacts()` (`retroui/memwatch`) -- all the program uses, then what
  each part holds as the system maps it: the GPU's driver, Java and its code (Android's dex), the
  native heap, stacks, fonts mapped, the program's code, the libraries (Linux, Android) --, then
  what the kit holds: its fonts (`fontMemory`), the glyphs drawn, the GPU's atlases, pictures,
  blurs, frame kept and vertices, the frame's pixels (`drawingMemory`). For a log: it reads the
  system's map each call.
- **The `app` block's names are each frame's own**: at a module's top level its `let`s and `var`s
  were the module's, destroyed as each frame ended -- a closure that used one (`runWhenStill`, a
  callback) read nil after (a SIGSEGV on the tablet). There the block is now a proc of its own, run
  each frame, as `retrokit run --hot` already ran it; inside a proc nothing changes. A loop at a
  module's top level is still the module's (`runWhenStill` says how to give each its own).

**Not run on the systems themselves**: the Android calls off the frame (built for Android with
the NDK and with the sysroot; the thread, its order and a call that fails tested here, not the
Java calls on a phone). The GPU's part ran under Vulkan's validation layer (lavapipe) and on
OpenGL (llvmpipe), not on a Maleoon.

## 0.99.13

0.99.12 built Android apps with the NDK only: built without it, every one stopped at
`vkvideo_android.c` -- `'vulkan/vulkan.h' file not found`. Fixed, with the test that would have
caught it.

- **The sysroot `retroapk` carries has Vulkan's headers**: `vulkan/` (`vulkan.h`, `vk_platform.h`,
  `vulkan_core.h`, `vulkan_android.h`) and `vk_video/`, Khronos's 1.3.275 -- the very files NDK
  r27c has --, pinned in `tools/android/mksysroot.sh` (Apache-2.0 or MIT: `licenses/` in it). An
  app's C builds the same with clang and lld, with zig, or with the NDK; the sysroot is 1.3 MB,
  unpacked once more into a folder of its own (`~/.retro/android-sysroot/api24-ac34eef9`).
- **A test builds an APK without the NDK**: `tests/test_apkclang.nim` makes `retroapk` and builds
  an app with `--toolchain:clang` and that sysroot, arm64-v8a and x86_64, in every run of the
  tests -- on 0.99.12's sysroot it fails as apps did. The CI installs clang and lld for it (there
  it fails rather than skip).
- `retroapk` finds clang through ccache's links first on the PATH (Fedora's way, and how the CI
  runs the tests): the link, not ccache itself, which took `--target` for its own; and lld by the
  name that links (`ld.lld`: Debian's is a link to `lld`, which run by that name does not).
- `mksysroot.sh` makes the same files wherever its sources are (`-ffile-prefix-map`: compiler-rt's
  objects named their source folder).

What 0.99.11 left out, done: exact places, Vulkan straight to the window and to Android's video
decoder, and the same features on more systems. Each fix with a test that failed before it; for
a system no test runs on, built for it and run where it can be (Wine, Xvfb, weston, the Android
NDK) -- what has not run on the system itself is said below.

**Exact**

- **Picture in picture comes back where it was**: the small window over the others
  (`pictureInPicture` on Windows, macOS, X11) puts the app's window back exactly as it was --
  its frame, not its inside, so not a title bar lower and not shorter (the window manager's
  frame read: `_NET_FRAME_EXTENTS` on X11, the outer rectangle on Windows, the frame on macOS).
  `tests/test_pipback.nim`, with a window manager and without.
- **The GPU's shapes are the same pixels wherever they are drawn**: a rounded rectangle, a
  frame, a line, an arc, a disc, a picture in rounded corners -- their edges worked out from the
  pixel's own place, not from a corner's distance carried across the quad -- so a view scrolled on
  the GPU moves its pixels and draws the same (the 1/255 difference 0.99.11's
  `test_gpuscroll` allowed is gone: it is exact again on OpenGL, Vulkan, Direct3D 11 and 12).

**Vulkan**

- **Drawn straight into the window's images**: where the surface's images can be drawn into
  (Vulkan 1.1, R, G, B, A or B, G, R, A), the frame is drawn into the swapchain's image upright
  -- a viewport turned over, the renderer's numbers as they are -- not into an image of its own
  copied, turned, onto it: a frame drawn whole costs no copy and no image of the window's size.
  The passes that read where their pixel is (glass, the material, masks' corners, lenses, moved
  rows) are told an upright target's height, in Vulkan's SPIR-V only; a frame drawn in part goes
  through the renderer's kept frame, as on OpenGL with a swapchain of several images (what each
  image holds told as its age). `RETRO_VULKAN_DIRECT=0` keeps the old way; `RETRO_VULKAN_UPRIGHT=1`
  draws the tests' frames upright off the screen -- the goldens and the GPU tests pass both ways
  under the validation layer.
- **Video on Android without OpenGL** (`useVulkanVideo`, or `RETRO_VULKAN_VIDEO=1`; opt in): the
  decoder's pictures, HardwareBuffers of an `ImageReader`, imported into Vulkan in place
  (`VK_ANDROID_external_memory_android_hardware_buffer`) and turned from YUV by a sampler of
  their format's (`VkSamplerYcbcrConversion`), drawn into the kit's texture -- frames drawn by
  Vulkan stay so with `drawVideoTexture`, `videoSurface`, `streamView(texture = true)`. A video
  file turned (a phone's held upright) is shown upright; where a step is missing, OpenGL as before,
  and the frame report's new `video:` line says which (`setReportFact`, `frameReportFacts`).
  `src/retroui/shaders/vulkan/` holds Vulkan's own shaders (`gpuVulkanShaderList`).

**The same features on more systems**

- **iOS: picture in picture** (iOS 15 and later): `pictureInPicture`, `setAutoPip`,
  `pipChanged`, `inPictureInPicture` -- the system's small window showing the app's frames as
  drawn (the middle of them of the shape asked for), on in the background (drawn on the CPU
  there, the GPU's again as the app comes back); `retroios` gives such an app the "audio"
  background mode.
- **iOS: drag and drop with other apps**: `droppedFromApps` (files copied into the app's
  temporary folder, text), `dragToApps` (the system lifts a drag with its long press: call it as
  the finger comes down on what may be dragged).
- **Windows: a toast's buttons with the app closed**: the app has a toast activator of its own
  (a COM class, `CustomActivator`); a button pressed with the app closed starts it
  (`-ToastActivated`, left out of `appArguments`) and the press comes to `notificationActions`
  as one pressed while it runs. Each button carries its tag and its text.
- **macOS: buttons for a bare program**: the kit makes it a helper bundle of its own (a copy of
  the program under Application Support, no Dock icon) that shows them, writes what is pressed
  for the program, and brings it up -- starts it when it is closed.
- **Wayland: the blur behind a clear window** (`setFloatingBlur`): the standard
  `ext-background-effect-v1` (newer KWin, Mutter, niri), else KWin's own protocol; all of the
  window (no rounded corners: a region is rectangles).
- `retroios` finds the procs an app uses whatever Nim names them in C (2.4's `name_u12__...`):
  an app playing sounds got no background audio mode built with Nim 2.4.

**Not run on the systems themselves**: Vulkan's video on Android (built with the NDK for arm64
and armv7; no phone here), iOS's picture in picture and drag and drop (built for iOS; no device),
macOS's helper bundle (built for macOS; no Mac), Windows' activator (run under Wine: the
arguments, the class, the command line -- Wine shows no toasts), Wayland's blur (weston has
neither protocol: false there, as it should be). Vulkan straight to the window ran on lavapipe
under X11 with the validation layer.

## 0.99.11

Less memory, the GPU faster, and the same features on more systems -- each with a test that
failed before it (or, for a system no test runs on, built for it and run where it can be: Wine,
Xvfb, a bus of the test's own); the old code drawn as it was.

**Less memory**

- **At rest the app lets go** (`restTrimMs`, 3 seconds with nothing new shown; `onRest(p)` for
  the app's own): the blurs and the GPU's textures not on the screen, the atlases grown for a
  busy moment, the glass material's pictures of other sizes, Vulkan's own picture of the frame
  (made again, whole, with the next one), then the heap given back to the system. A frame that
  shows something is drawn as before; nothing is let go of while the app is busy.
- **One copy of a picture**: a picture of the kit's cache the GPU holds lets go of its pixels on
  the CPU (`releasePixels`, `gpuHolds`); decoded again only if the GPU's copy goes.
  `pictureBitmap` never hands the app one without its pixels.
- **The drawing's budgets follow the device's memory** (`gpuTextureBudget`, `smallCopyBudget`,
  `glyphCacheBudget`): a phone of 3 GB keeps less than a desktop of 32.

**The GPU faster**

- **Shapes by their shaders**: rounded rectangles, their frames, soft shadows, shaded cards,
  thick lines and arcs are one quad each, drawn exactly by the shader -- no mask made on the CPU,
  nothing sent as their corners, blurs, lengths or angles change every frame. The CPU draws lines
  and arcs exactly too (the goldens of charts and gloss moved by a pixel's edge).
- **The glass material by its shader** (`materialPane`): its body, band, glow, rim and grain
  drawn on the GPU, no picture of it made for each size; a pane growing every frame sends nothing.
- **Pictures and cards in rounded corners by the shader**: `drawBitmap(r, b, radius)` and a
  `beginMask` card whose corners show one thing are cut round as they are drawn -- no copy of the
  frame's corners.
- **Direct3D 12 keeps its pipelines** (a pipeline library in `gpuCacheFolder`): the second start
  makes none of them again (Metal already kept its).
- Every backend -- OpenGL, Vulkan, Direct3D 11 and 12, Metal, WebGPU -- has the shapes' shader
  and the material's; `tools/bench.nim`'s new scenes `shapes` and `glass`.

**The same features on more systems**

- `setFloatingBlur`: Windows 10 and 11, macOS and KDE on X11 blur what is behind the app's
  clear window (Android's since 0.87).
- `wallpaperPicture`: Windows, macOS, GNOME and KDE (the desktop's picture, the window's
  screen's shape); `floatingPlace`, `setFloatingSize`, `moveFloatingWindow`: the app's window on
  Windows, macOS and X11.
- `mediaSessions`, `pressSession`, `sessionArt`: Windows 10 and later (the system's media
  sessions).
- `notifyAt` with the app closed: Windows (its toasts' schedule), iOS and macOS (the
  notification center; a bare program: a launchd job), Linux (a systemd timer and
  `notify-send`).
- `notify(actions = ...)` and `notificationActions`: Windows (a toast, while the app runs), iOS
  and macOS (an app in a bundle).
- `retroui/timezones` on Windows: the system's ICU (Windows 10 1903 and on).
- `drawVideoTexture`: Windows, macOS, iOS, Linux and the web -- the player `videoView` uses, its
  pictures drawn as the kit's.
- `copyPicture` and `pastePicture`: Android and iOS; `pastePicture` on the web (a picture pasted
  into the page).
- `cameraCaps` and its setters: iOS (the zoom, the torch, focus, exposure), macOS (the torch and
  focus where a camera has them).
- `askUnlock`, `canUnlock`: Windows Hello.
- `scheduleBackgroundCheck`: Windows (Task Scheduler), macOS (launchd), Linux (a systemd timer
  of the user's) start the program with `--retro-background-check`; iOS a background refresh
  (`retroios` names its task in the Info.plist).
- `pictureInPicture`: Windows, macOS and X11 (the app's window small, frameless, over the
  others in the screen's corner; a double click or Esc brings it back).
- `dragToApps`: desktops (the system's drag of files).
- `metered`: macOS and iOS; `printPdf`: iOS (the system's print sheet); `globalHotkey`: Wayland,
  through the desktop's shortcuts portal.

**Not in 0.99.11**: Vulkan drawing straight into the swapchain (the kit's frame is turned as it
is shown, and the effects' shaders count on it -- its own picture is let go of at rest instead);
Vulkan's video on Android (docs/tv.md keeps the plan); picture in picture and dragging to other
apps on iOS; buttons of a toast pressed with the Windows app closed, and of a bare program on
macOS; the system's blur on GNOME and Wayland. Windows', macOS's and iOS's new parts are built
for them and run under Wine where Wine has them -- not on the systems themselves.

## 0.99.10

What Now Playing found, rebuilt on 0.99.8 from 0.87 -- a clear floating window with two panes of
the glass material, on a tablet with Vulkan -- each fixed with a test that failed before it, each
addition a new proc or option with the old code drawn as it was.

**Fixed**

- **A picture held back by `gpuUploadBudget` for ever**: the first to ask in a frame had all its
  room, and a shape new every frame asked before a pane too big for what was left -- the pane
  stayed its placeholder. A picture held back has the next frame's room first now, before
  anything new, however big; a shape made at a place the frame before is not held there (one
  moving or resized blinked out); a picture with see-through corners (a rounded pane) waits
  unseen, not as a square placeholder.
- **Vulkan in a see-through window** asked for OPAQUE wherever the surface offered it: the
  black box round a widget again on such a device. Its swapchain is pre-multiplied (then the
  system's own) when the window is clear, made again as that changes.
- **Memory at rest with Vulkan**: each of the two frames in flight kept a 4 MB buffer for its
  vertices and uploads, 8 MB held by every app; they start at 512 KB and grow as a frame fills
  them (up to 16 MB).
- **`frameTime()`** counts the wait on the screen -- with the GPU the swap waits for the
  screen's refresh, 14 to 16 ms at 60 Hz however little the frame did --: said so. The frame's own
  cost is `frameWork()` (new), the wait `screenWaitMs()` (new).

**New**

- `glassMaterial(r, show = gsTint)`: the material over what the app drew under it -- a wallpaper
  it blurred itself -- seen through as it is, as clear; nothing blurred again, never the cheap
  form (`cheapGlassAuto` takes no part).
- `drawBitmap(r, b, radius, squircle = false)` and `beginMask(r, corner, squircle)`: a picture, or
  what is drawn, in rounded or a squircle's corners, on the CPU and the GPU (the mask's shader
  takes a squircle); `glassCorner(r)` the material's corners, to match a pane.
- `blurredPicture(b, radius)`: a picture blurred as `backdropBlur` blurs, made smaller -- drawn
  stretched, a frosted picture.
- `floatingPlace()`: Android, where the floating window is on the screen and the screen's size.
- `retroui/wallpaper`: `wallpaperPicture(blur, most)`, the home screen's wallpaper as the home
  screen shows it (Android; the storage permission asked to Android 12; Android 13 and on give it
  to few apps: nil) -- with `floatingPlace`, `glassCorner` and `gsTint`, frosted glass in a floating
  window where the system blurs nothing (the kit's reader goes in the APK of an app that imports
  it: `src/retroui/android/wallpaper`).

**Not in 0.99.10**: the memory at rest measured on a phone (the CPU's part of a scene like Now
Playing's is 13.9 MB, 0.87's 13.5 MB, on Linux); the wallpaper on a desktop (nil there).

## 0.99.9

What Dial, a clock app drawn by hand, and Ramsa TV found -- each fixed with a test that failed
before it, each addition a new proc or option with the old code drawn as it was -- and discs and
rings drawn by the GPU's shader.

**Fixed (Dial)**

- **Animated shapes past the upload budget** drew every other frame: a disc resized each frame
  was new each frame, held back each frame. A shape held at a place the frame before is not held
  again there (`gpuUploadBudget`); tests/test_gpubudget.nim resizes two past it.
- **`timeWheels` in a narrow cell** wrapped its wheels under each other: a wheel group's row keeps
  to one line now (`keepOneLine`, new).
- **`setBareWindow`** took the room out of the kit's own sheets, dialogs and alerts too: their
  insides keep 8 design pixels (`CardPad`, new); the app's own layout is as bare as before.
- **`editAt(frameless = true)` in Glass** filled its place white over the app's own box: the
  field's face is left to the box around it.
- **`drawTabular`** drew "·" (any letter of more than one byte) as two broken halves, and measured
  each letter alone where `textWidth` measures the run: it lays out runs between the digits now,
  `tabularWidth` the same way.
- **RETRO_SCRIPT**: `wait:SECONDS` waits the seconds as they pass with RETRO_SNAPSHOT too (its
  window kept a faster clock of its own: a thread's answer never came); `drag:FROM>@X,Y` (new);
  RETRO_SNAPSHOT with no steps wrote a black picture -- the first frame drawn is not always shown:
  the first step waits for one shown.
- **`retrokit drive` "click Dial"** clicked the window called Dial, not the tab: a control acted on
  comes before the window, a pane or a group of that name.

**New for apps drawn by hand (Dial)**

- `arc(cx, cy, r, a0, a1, width, c, round = true)`: a part of a circle's outline, its ends round
  or square; `discs(points, r, c)`: many discs as one shape.
- **Discs and rings by the GPU's shader** (`disc`, `ring`): no mask made, sent or kept for them --
  a dial that grows each frame costs what one that stays does; on the CPU each pixel's cover from
  its distance to the middle, as the shader works it out (the goldens made again; the GPU's within
  2 levels on OpenGL and Vulkan).
- `faded(alpha): body` (`beginFade`, `endFade`): a part of the frame seen through as one layer --
  a shape over another in it hides it as it does unfaded --, on the CPU and the GPU (the mask's
  shader takes how much is kept).
- `Hit.dragging`, `x`, `y`, `startX`, `startY`: a press held past its control, where it is and
  where it began (a dial turned, a knob dragged off its track).
- `padded(16):`, `centered:`, `column(maxW = 430):` (`beginBox`, `endBox`): room round a column,
  its cells in the middle, a column of a width in the middle of the room.
- `upright()`, `sideways()`, `keyboardRect()`; the window's size class is `sizeClass` (as it was).
- `scrollArea(key, area, contentLen, v, sideways)`: a place of the app's own that scrolls -- the
  wheel, a finger's fling, the scroll line.
- `text(x, y, s, c, align = alRight)`, `drawTabular(..., align)`: `x` the text's left end, middle
  or right end (`Align`, business's, now gfx's).
- `sheetCard(open, h)`: a sheet of the app's own, placed and moved as the kit's bottom sheet,
  how far it is open; `sheetFace(r)` its face in the look.
- `screenRefreshHz()`, `frameVerdict()` (`fvSmooth`, `fvDropping`, `fvSlow`): the frames shown
  one after another lately, measured.
- `retroui/timezones`: `zoneTime`, `utcOffsetAt`, `zoneAbbrev`, `summerTimeAt`, `zone` (a
  std/times `Timezone`), `zoneNames`, `zoneKnown` -- the system's zone files, Android's one file of
  them, a folder of the app's own (`zoneDirs`; Windows has none the kit reads).
- `retroui/notifyat`: `notifyAt(time, title, body, tag, repeatDays)`, `cancelNotifyAt(tag)`,
  `notifyAtTags`, `exactAllowed`, `askExactAllowed` -- on Android the system's alarm clock posts
  it with the app closed, set again when the phone starts (the kit's receiver goes in the APK of
  an app that imports it: `src/retroui/android/alarm`); elsewhere while the app runs, kept across
  its restarts.
- `retroapk --small` (Nim's `--opt:size`, unused functions left out at the link, the same ones
  folded), `--size-report` (the APK's files and the library's largest functions, `apkSizeReport`);
  `--java:DIR` with .java files and no classes.dex compiles them (javac, the SDK's android.jar, d8
  or dx).
- SKILL.md: three short recipes near its top -- an animated control of your own, a sheet of your
  own, a phone, an upright tablet and one on its side.
- Docs: `wakeInShown` (where to ask it), `backdropBlur`'s cost while what is under it moves.

**For Ramsa TV**

- `profPage` is a variable: assign it (`profPage = "Player"`) -- said so where it is documented.
- `retroapk` puts the kit's own packages (`packages/*/src` beside a kit cloned from git) on the
  path: an app that imports retro_exoplayer builds with no `--nim:--path`.
- retro_exoplayer 0.4: `streamShape(key, shape)` (and `shape` changed while it plays is sent);
  `streamView(cueStyle = CueStyle(size, ink, plate))` the subtitles' look -- the player's own view's
  too --, `drawCue` for a picture of the app's own; `StreamEvent.bitrate`, `droppedFrames`,
  `soundFormat`, `recordedBytes`; `streamRecord(key, path)`, `streamRecordStop` -- what it plays
  written to a file as it comes (an MPEG-TS stream, HLS of TS pieces).
- `pictureBitmap`, `pictureAt`, `picture`: `pfTop` cuts round the upper third (a face, a poster's
  title, a wide backdrop from a tall poster); `fullColor` keeps one in four bytes a pixel whatever
  `compactPictures` says; `pictureBitmap(src, place)`. `assetCacheBytes` beside `trimAssetCache`
  (0 empties it) and `cachedPath` (the file of an address).
- `retroui/lists`: `indexList(names, groups, texts)`, `indexListAsync` (on a worker, taken whole
  with the new `Job.take` -- moved, not copied), `findIn(ix, query)`: 86 000 channels in order, by
  group, found by their words' beginnings.
- `deviceFacts(extra)`, `moreDeviceFacts` (the app's own lines in This Device and Copy Info),
  `frameReportNotes` (the app's own lines at the top of `frameReportText`).
- A self test from the command line: `scroll:SECONDS[:NAME]` (a finger's swipes that long) and
  `report:FILE` (the frame report, the app's notes with it) as RETRO_SCRIPT's steps.
- The GPU's start guard: an app closed at once or put away (an update replacing it) after its
  first frame is not counted as a start that failed (`guardAway`).
- Docs: what shows beside a film narrower than its place under the app (the player's own black);
  `under =` goes in 1.0 (a view is laid under the app's picture since 0.99.3 either way);
  `hover(r) and takePress()` is marked deprecated in 1.0 (both procs stay: the kit's own).

**Also**: Metal's fragment numbers rounded up to 16 bytes as its shaders read them; the web page
asks WebGPU once more when its first ask comes back empty; the Wayland and iOS Simulator checks
say more when they fail.

Not in 0.99.9: Android's video buffers into Vulkan (the plan, opt-in, is in docs/tv.md -- it
needs the tablet it is for); Cast (Google's Cast library is not on Maven Central); devices in CI;
notifications' buttons on Windows; Dial's own source as an example (not given).

### What changed for app code

| Before | Now | Why |
|---|---|---|
| `business.Align` | `Align` in gfx (the same values) | `text(align)` takes it too |
| `disc`, `ring` drawn from a polygon | drawn exactly (their edge pixels a little different) | the GPU's shader, no mask |
| `drawTabular(x, y, s, c, st)` | `..., align = alLeft` | as `text(align)` |
| (new) | `arc`, `discs`, `faded`, `beginFade`, `endFade`, `padded`, `centered`, `column`, `beginBox`, `endBox`, `keepOneLine`, `CardPad`, `upright`, `sideways`, `keyboardRect`, `scrollArea`, `sheetCard`, `sheetFace`, `screenRefreshHz`, `frameVerdict`, `Hit.dragging`/`x`/`y`/`startX`/`startY`, `retroui/timezones`, `retroui/notifyat`, `indexList`, `indexListAsync`, `findIn`, `Job.take`, `pfTop`, `fullColor`, `assetCacheBytes`, `moreDeviceFacts`, `frameReportNotes`, `guardAway`, `apkSizeReport` | Dial's and Ramsa TV's asks |

Run here: every new test on the CPU, on OpenGL (llvmpipe) and on Vulkan (lavapipe, under the
validation layer); the goldens made again from the CPU and the GPU's checked against them; the
alarm receiver's and retro_exoplayer's dex made (dx, R8) and read back. Not run: anything on a
phone (the receiver, the recording, the subtitles' look), Metal, Direct3D, WebGPU's new shader on
a browser's GPU (CI runs them).

## 0.99.8

Every CI failure found and mended, a canvas and an avatar that allocate (next to) nothing a frame,
and what 0.99.7 left: a notification's buttons on Linux, hot reload in the running window, iced
and Slint beside the kit.

- **macOS and iOS build again**: the Metal backend named a function of its own `pipe`, which
  `unistd.h` has too -- every Apple build had failed since 0.99.5 (CI's, the systems', the
  releases'). Renamed; every app of the release and the GPU tests checked here against a macOS SDK
  (clang, `-fsyntax-only`: what Nim makes of them, the kit's Objective-C with it).
- **Vulkan's swapchain**: the semaphore a frame's drawing signals for its present was the frame
  slot's -- two for three images --, signalled again while a present still held it (the
  validation layer of Ubuntu 26.04's runners says so: Mali and Adreno may stall or tear on it).
  One a swapchain image now, chosen by the image acquired; `test_vkwindow` and every Vulkan test
  run clean under that layer here.
- **test_vkpixels as CI runs it**: with `RETRO_TEST_GPU_API=vulkan` the harness gave it the
  backend's own image, not the driver's buffer it checks -- it undoes that now.
- **retro_exoplayer's FFmpeg script**: the apostrophe in `${FF:?FFmpeg's source}` began a quote
  that ran to the next line -- `FF` came out as the decoder's folder and the build stopped
  (since 0.99.4; 0.99.7's stream check was its first run in CI). Built here for x86_64 with the
  NDK: `libffmpegJNI.so`, 16 KB pages, `JNI_OnLoad`.
- **Nim 2.6 on Windows**: a `winapi` function declared inside a proc links its DLL's import
  library with a `passL` there, which Nim's next version takes only at a module's level (the
  uirelays branch's CI, on Nim's devel, stopped at `DwmFlush`). Every one is at a module's level
  now; tests/test_winimports.nim finds a new one inside a proc.
- **The web tests on Chromium 159**: its SwiftShader lost WebGPU's instance under a `mapAsync`
  (the page's and the test's); Playwright, and with it Chromium, is held at 1.63.0 (Chromium 158)
  in the workflows -- every check of `tests/web/run.sh` passes on it here. Raised by hand.
- **Canvas2D and Lottie allocate a tenth** (12 animations each drawn anew: 2,400 allocations a
  frame before, 272 now): a path's subpath was copied each time its end was read; each subpath
  made its list of points anew, each fill copied the path and its polygons -- their lists kept
  from frame to frame now; a gradient's stop of a kit `Color` became a text to be parsed again.
  tests/test_noalloc.nim holds it under 400.
- **An avatar allocates nothing**: its initials and its id were made as new text each frame (the
  list of 5,000 messages: 77 allocations a frame, 0 now).
- **Notifications' buttons on Linux and the BSDs**: `notify(..., actions = [...], tag = ...)`
  shows them through the app's own D-Bus connection (`uirelays/dbus`), and the one pressed comes
  in `notificationActions` with its tag -- the app woken for it (an idle poller, there only while
  such a notification is shown). tests/test_notifyactions.nim: a private bus, a stand-in for the
  desktop's notification service.
- **Hot reload in the running window** (`retrokit run --hot`, Linux and the BSDs;
  `retroui/hotreload`, `retroui/hotbuild`): the app built so that its own modules can be built
  again into a library, which the window loads between two frames -- the window where and as it
  was, all the kit holds kept (scrolls, what was typed, the focus, the pictures, the GPU's
  textures); the app's own variables start again as its new code makes them (`keep` as with
  `--live`). A change the library cannot carry -- the kit's own code -- or one that does not load
  starts the app again, as `--watch` does. tests/test_hotreload.nim: the same process, the kit's
  frames counted on.
- **Beside other kits** (docs/benchmarks.md): iced (0.14, wgpu and tiny-skia) and Slint (1.18,
  OpenGL and its software renderer) beside egui, silky and the kit, at one sitting
  (tools/compare/iced-list, tools/compare/slint-list).
- **Fixes**: This Device (the About box, Copy Info) named a Linux by its distribution alone
  ("Ubuntu 24.04.1 LTS"): "Linux (Ubuntu 24.04.1 LTS)" now, as test_desktop wants it.
  test_mediapieces read the screen on the frame a picture was first drawn, before the thread that
  puts a frame there was done with it (0.99.7 takes a decoded picture in as a frame begins).

Not in 0.99.8: Android's video buffers taken into Vulkan (`videoSurface` still makes the renderer
draw with OpenGL while it shows a video; a player's own view over or under the app keeps Vulkan);
the frame handed to the Wayland compositor as a dmabuf; notifications' buttons on Windows (a
toast's, through WinRT); hot reload on Windows and macOS (`--hot` is `--watch` there). Each needs a
device or a system this machine has not to be written against, and a stable release takes none
untried.

### What changed for app code

| Before | Now | Why |
|---|---|---|
| `notify`'s `actions` shown on Android alone | on Linux and the BSDs too, `notificationActions` hears them | buttons where the desktop has them |
| (new) | `retrokit run --hot`; `retroui/hotreload` (`hotFrame`, `hotLoading`, `hotLoads`, `hotError`), `retroui/hotbuild` (`hotFlags`, `hotBuild`, `hotLib`, `hotSignal`, `hotWait`) | the window kept as the code changes |

Run here: the Metal and Cocoa code against macOS 14.5's SDK (every release app), the Vulkan tests
under Ubuntu 26.04's validation layer (1.4.341) on lavapipe, the Wayland and screen-driver Vulkan
check on weston, the web tests in Chromium 158, the FFmpeg script with NDK r27c, the Windows
imports with MinGW, the notification buttons on a private bus, the hot reload on Xvfb. Not run:
Metal on a Mac, the iOS build (no iOS SDK here), the player on a device.

## 0.99.7

What Ramsa TV, an IPTV player of 86 000 channels, found on a HUAWEI tablet (Maleoon 920, Android
12) made right in the kit, and what 0.99.6 moved here: Vulkan on the Wayland driver and the screen
driver, and the kit measured beside egui and silky.

- **retro_exoplayer 0.3: silent films** (Ramsa TV's patch): R8 renamed a class `libffmpegJNI.so`
  registers its native methods by, the library did not load and a film in AC-3, E-AC-3 or DTS was
  silent -- the decoder's buffers kept by name now (tests/test_glue.nim reads the dex for them, the
  emulator plays an AC-3 film: tests/android/streamcheck.nim). `StreamEvent.unplayable` lists the
  sounds no decoder in the APK plays, `ffmpeg` says whether FFmpeg's decoders loaded.
- **retro_exoplayer 0.3: a film that never shows** says what it waits for: `StreamEvent.waiting`
  -- `swConnecting`, `swHeader` (its first bytes in, its tracks not read), `swKeyFrame` -- and
  `waitedMs`; `streamView(timeoutMs = ...)` stops it after that long with nothing shown, `error`
  saying what it waited for (`streamPlay` tries again). The player's state is posted to the app as
  it changes: nothing is asked of the Java each frame (it cost a page with a finger down a third of
  its frames).
- **One copy of Media3** (retro_exoplayer's README): `-d:exoplayerShared` puts ExoGlue alone in the
  APK (32 KB), the app bringing Media3 with `--maven`; `retroapk` stops when two dex files hold the
  same class, naming both -- two ExoPlayers were found on a tablet before.
- **A package imported under a flag**: its Java went into an APK that did not import it when an
  earlier build's C was still in the cache (`gluemarks.glueDirs` reads only the objects of Nim's
  own list of the program now -- Ramsa TV's patch; tests/test_glue.nim builds with the flag,
  without, with again).
- **retroapk --variant:NAME**: one build of several of an app -- its own cache, each `--java:DIR`
  taken from DIR/NAME or DIR-NAME, "-NAME" after the version, `-d:variant_NAME` for its code.
- **The first move of a scrolled view** (a 71 ms frame on Vulkan): the rows moved through one
  texture kept, not one made and let go at each move; the passes' pipelines made while nothing
  moves (`GpuBackend.warm`), the Vulkan pipelines made kept on the disk then (Android may end an
  app without its stop: what was made at first use was compiled again at every start).
- **A row of posters scrolling in** (252 uploads and 14 ms in one frame): new pictures and shapes
  sent to the GPU wait for the next frames past `gpuUploadBudget` (384 K pixels a frame; a faint
  placeholder meanwhile; text is never held back), and the glyphs of lines a view's height out of
  sight are made while nothing moves (`textAheadOn`), ready when they scroll in.
- **Pictures** (`retroui/picture`, what Ramsa TV's own pipeline learned): a photo packed to two bytes
  a pixel on the worker that decoded it, not on the thread that draws (`pictureAsync(compact =
  true)`); `picturesPerFrame` (2) taken in a frame, the rest in the next; a poster server that does
  not answer given up on after `pictureFetchTimeoutSec` (8 s; `fetchAsync(timeoutSec = ...)`); the
  budget still a share of the device's memory (`pictureBudget`). `toFormat` reads each pixel
  straight from its format (an 800 x 460 picture took 43 ms on the tablet -- Ramsa TV's patch).
- **When no page moves** (`pageMoving`, `runWhenStill`, `noteMotion`): heavy work on the drawing
  thread held while a finger is down, a list glides or a value slides, and run between frames once
  all is still -- a playlist of 86 000 channels taken in, the settings saved.
- **The frame report** (`retroui/frameprof`: `startFrameReport`, `frameReport`, `frameReportText`,
  `profPage`): each frame counted by its own work -- the wait for input left out --, apart while a
  finger is down, while a page glides and at rest, by page, the slowest kept with their spans and
  counters. An app no longer counts a resting finger's gap as a slow frame.
- **This Device** (the About box, Copy Info; `deviceFacts`): the system and its version, the
  device's model (Android), what draws the frames and why the APIs before it do not
  (`gpuDescription`), the GPU's APIs in the order tried.
- **The GPU's start guard counts**: an API that stopped the app as it started is tried again once,
  passed over for the next after two starts running (`gpuStartTries`); a frame shown and 3 seconds,
  or the app ending as it should, and its count is back to 0. Before, one stop drew on the CPU
  until the guard went -- and a page at rest, never drawing 30 frames, kept it.
- **Vulkan on the Wayland driver and the screen driver**: drawn off the screen, what changed read
  into the driver's buffers at each frame, as OpenGL's are there (`GpuRelays.gpuPixels`) -- the
  kit's own Wayland connection has nothing Vulkan's window code takes. Checked on weston and on the
  screen driver drawing into a file, the CPU's pixels to the byte (tests/wayland/vkcheck.sh), and
  against a driver of the test's own under the validation layer (tests/test_vkpixels.nim).
- **The RETRO_* switches from the code** (`retroui/switches`): each switch the kit reads as it runs
  has a proc -- `setDriver`, `setVulkanMailbox`, `setGpuKeep`, `setPseudoText`... (`retroSwitches`
  names them all, those of their own elsewhere too); tests/test_switches.nim finds a new one with
  none.
- **Beside other kits** (docs/benchmarks.md): the list scene -- 100,000 rows of three texts,
  scrolled 8 pixels a frame -- written with egui and with silky, measured on the same machine.
- **Fixes**: a scrolled page's frames counted the wait for input as their time; the start guard
  kept by a page at rest (above); `RETRO_DIALOGS` had no proc.

Not in 0.99.7: Android's video buffers taken into Vulkan (`drawVideoTexture` still makes the
renderer draw with OpenGL while it shows a video: the import of a hardware buffer needs a device to
be written against); the frame handed to the Wayland compositor as a dmabuf, not read into its
buffer; iced and Slint beside the kit; notifications' buttons on Linux and Windows (Android's have
them with a progress bar since 0.99 and 0.99.4); hot reload in the running window (`retrokit run
--watch` builds and starts it again, `keep` bringing its values back).

### What changed for app code

| Before | Now | Why |
|---|---|---|
| retro_exoplayer's format ended "SOUND NOT PLAYABLE: ... ffmpeg:yes" (Ramsa TV's patch) | `StreamEvent.unplayable`, `StreamEvent.ffmpeg` | fields, not words to read |
| `streamView` asked the player's state each frame | posted when it changes | a call a frame cost frames |
| a picture packed on the thread that draws | on the worker | 25 ms frames on a tablet |
| a scrolled view's move: a texture made each time | one kept | a 71 ms first move |
| (new) | `pageMoving`, `runWhenStill`, `noteMotion`, `stillWaiting`; `startFrameReport`, `frameReport`, `frameReportText`, `profPage`; `deviceFacts`; `gpuUploadBudget`, `gpuStartTries`, `textAheadOn`; `picturesPerFrame`, `pictureFetchTimeoutSec`; `retroui/switches`; `GpuBackend.warm`, `GpuRelays.gpuPixels`; `StreamEvent.waiting`, `waitedMs`, `streamView(timeoutMs)`; `retroapk --variant`; `-d:exoplayerShared` | |

Run here: the Vulkan changes on lavapipe under the validation layer, OpenGL's on llvmpipe,
Direct3D 12 and 11 under Wine, Vulkan on weston and on the screen driver into a file; the player's
Java built and its dex read, not played -- the emulator's stream check runs in CI. Not run on a
device: anything of the player's (the AC-3 film, the waiting, the time out), the moves and uploads
on a Maleoon, a Mali or an Adreno.

## 0.99.6

Windows draws with Direct3D 12, then 11, and a web page with WebGPU, then WebGL 2 -- each backend
written straight against its API, as Vulkan and Metal were in 0.99.5 -- and OpenGL ES on Vulkan is
gone: Vulkan draws through its own backend alone.

- **Direct3D 12** (`retroui/d3d12`, Windows 10 and 11): one root signature for every program --
  its numbers as root constants, its three textures in a table, the samplers fixed but the
  picture's --, a pipeline for each of the few ways it draws, made the first time; two frames in
  flight, each with its own allocator, ring of what is sent and run of descriptors, used again
  once its fence says the GPU is done with them; each resource's state known and moved before it
  is used another way, what is let go of kept until the frame that last used it is done; a flip
  model swapchain on the window. The first tried on Windows.
- **Direct3D 11** (`retroui/d3d11`, feature level 10.0 and up): the same frames through Direct3D
  11's immediate context -- its blend states made as the device starts, a ring of vertices written
  after what the GPU may still read, a flip model swapchain on Windows 10 (8's, then the blt
  model's, where there is none). Tried after Direct3D 12, before OpenGL.
- **The shaders compiled once** (`retroui/d3dshaders`): the HLSL made ahead (`retroui/gpushaders`)
  compiled to DXBC by Windows' own compiler (d3dcompiler_47, in every Windows 10 and 11) the first
  time a device asks, then kept in the app's cache folder -- the next start reads them; one the
  device does not take is compiled again. Both backends take them.
- **On Windows: Direct3D 12, then 11, then OpenGL, then the CPU.** WARP (Windows' own on the
  processor) is said to be the processor's, so the renderer passes it over, as it does lavapipe;
  a see-through (layered) window stays the CPU's. `RETRO_GPU_API=d3d12` or `d3d11`,
  `setGpuApis([gaD3D11])`, `-d:useD3D12`, `-d:useD3D11`; `RETRO_D3D_DEBUG=1` makes the device with
  Direct3D's debug layer (Windows' Graphics Tools) and writes what it says on stderr,
  `RETRO_D3D_WARP=1` takes WARP. CI draws the kit's pictures with both on WARP under their debug
  layers: an error fails it.
- **WebGPU in a page** (`retroui/webgpu`, retro.js's `RetroWg`): the page asks for the device
  before the app starts -- where the GPU renderer draws: a real GPU, or `?gpu=1` -- and leaves the
  canvas free until WebGPU's first frame is shown, so WebGL 2 takes it where WebGPU cannot start
  or draws its first frame wrong. Each draw's numbers in a uniform buffer at a dynamic offset,
  every upload and copy recorded in the frame's commands in order with its draws, the frame in a
  texture of its own kept from frame to frame; a lost device asked for again and everything made
  again. `Retro.boot({ webgpu: false })` or `?webgpu=0`: WebGL 2 always. The shaders' WGSL takes its
  numbers from a uniform buffer and reads its textures at their one level (WebGPU samples with
  derivatives only in uniform control flow); naga turns Vulkan's clip space into WebGPU's itself.
- **OpenGL ES on Vulkan is gone** (`vkgl`, 0.99.2 to 0.99.5): the Vulkan backend's plumbing --
  images, the ring, the slots in flight, the swapchain -- is `vkframes` now, and every Vulkan frame
  is the backend's. `drawWithVulkanGl()` and `vulkanRendererRelays()` are kept, deprecated:
  `drawWithVulkan()`, and the driver's own relays; `RETRO_GPU_API=vkgl` asks for Vulkan;
  `vkglCopiesInPass` is `vulkanCopiesInPass`. tests/test_vkupload.nim drives the backend itself.
- **Checked**: the kit's pictures (tests/test_golden: the controls in three looks, text, pictures,
  charts, frosted glass, a lens), scrolled views moved on the GPU, glass and masks on a see-through
  frame, a canvas's shapes, 60 frames of type in 96 sizes, and a window shown and read back from
  the screen (tests/test_gpuwindow.nim) -- with Direct3D 12 and 11 here under Wine (vkd3d on
  lavapipe, wined3d on llvmpipe), on Windows in CI (WARP); WebGPU's in Google Chrome
  (tests/web/webgpu.js: WebGPU, WebGL 2 and the CPU each the CPU's frame, 0 pixels apart; the
  kit's pictures in a page, tests/web/webgputest.js); Vulkan's under its validation layer.
- **Measured** (docs/benchmarks.md, "On the GPU"): Vulkan's and OpenGL's tables again, here on
  the processor -- the same as 0.99.5's within a run's noise (Vulkan's bunnymark 66.6 ms a frame,
  OpenGL's 92.6), so nothing of Vulkan's went with `vkgl`; on Windows `tools/bench.py --gpu
  d3d12,d3d11,gl` gives Direct3D's.
- **Fixes**: a debug build made for Windows on another system said the kit's own presses were the
  old form (its files' names kept with '/', the kit's with '\'); the main shader's `mod` written
  out (a function of several overloads Wine's HLSL compiler does not take); a page's caret placed
  before its window was open; a grid in a page stopped the app when its id was past what a page's
  32-bit int holds (0.99.5's key for its choice list).

Not in 0.99.6, moved to 0.99.7: Vulkan on the Wayland driver and the screen driver (the kit's own
Wayland connection has no libwayland objects to give Vulkan's surface; the frame handed to the
compositor as a dmabuf instead -- E2, the screen driver's scanout with it), Android's video buffers
taken into Vulkan (`drawVideoTexture` keeps drawing with OpenGL there), and the comparison with
egui, iced, Slint and silky (D).

### What changed for app code

| Before | Now | Why |
|---|---|---|
| Windows: OpenGL drew every frame on the GPU | Direct3D 12, then 11, then OpenGL | Windows' own APIs; `setGpuApis([gaGl])`, `RETRO_GPU_API=gl` or `-d:useOpenGl` keeps OpenGL |
| a page: WebGL 2 drew with the GPU | WebGPU first where the browser has it, then WebGL 2 | `Retro.boot({ webgpu: false })` or `?webgpu=0` keeps WebGL 2 |
| `drawWithVulkanGl()`, `RETRO_GPU_API=vkgl` | `drawWithVulkan()` (the old name kept, deprecated) | OpenGL ES on Vulkan is gone |
| `vulkanRendererRelays()` | the driver's own relays (deprecated) | Vulkan draws through its backend |
| `vkglCopiesInPass` | `vulkanCopiesInPass` (the old name kept, deprecated) | no `vkgl` |
| (new) | `retroui/d3d12` (`d3d12Backend`, `d3d12BackendOffscreen`), `retroui/d3d11` (`d3d11Backend`, `d3d11BackendOffscreen`), `retroui/webgpu` (`webGpuBackend`, `webGpuBackendOffscreen`), `retroui/d3dshaders`; `RETRO_GPU_API=d3d12`, `d3d11`, `webgpu`; `-d:useD3D12`, `-d:useD3D11`; `RETRO_D3D_DEBUG`, `RETRO_D3D_WARP`; a page's `?webgpu=0`, `?gpudebug=1` | |

Run here: Direct3D 12 and 11 under Wine (translated to Vulkan and OpenGL on the processor) and
WebGPU on Chrome's SwiftShader -- they draw the same pixels as the CPU, which says nothing of their
speed; Windows' CI runs them on WARP. Not run on a graphics card: Direct3D (any GPU), WebGPU (a
real adapter), Metal (still), Vulkan on Mali and Adreno (still).

## 0.99.5

The GPU renderer written straight against each system's own API: Vulkan on Android and X11,
Metal on macOS and iOS, OpenGL where they cannot start -- the newest tried first, its first frame
checked, the next one taken without a word when it is wrong; the shaders written once and made
ahead into every language; and seven busy scenes that allocated a few hundred times a frame
allocating nothing.

- **One face for every GPU API** (A1, `retroui/gpubackend`): what the renderer asks of an API is
  the kit's own shape -- textures, the frame's rectangles in batches, a target, a clip, the few
  passes the glass and the masks need, a read back, the frame shown -- not OpenGL's calls. The
  renderer keeps all it decides (the atlases, what changed, the glass, the parts drawn again); a
  backend only draws. OpenGL is one backend among them now (`gpugl`), with the same pictures as
  before (the goldens, within 2 levels).
- **Shaders written once** (A2): `src/retroui/shaders` in GLSL 4.50, made ahead by
  `tools/shaders.py` into SPIR-V (Vulkan 1.1), GLSL ES 1.00 and 3.00 and desktop GLSL, MSL
  (Metal), HLSL (Direct3D) and WGSL (WebGPU) -- `retroui/gpushaders`, each binary keeping only
  its backends' text. CI fails when a shader changed and the file was not made again
  (`tools/shaders.py --check`).
- **Vulkan, straight** (A3): Vulkan 1.1 and up on Linux, Android and Windows: a pipeline for each
  of the few ways the kit draws, all known ahead and kept in a pipeline cache in the app's cache
  folder (named by the device, its driver and the kit's version: an old one is let go of); the
  numbers each draw takes as push constants; the frame in an image of its own kept from frame to
  frame, only what changed drawn again, a render pass that loads what it holds only when it is
  drawn in part -- a phone's tile GPU reads nothing back for a frame drawn whole --, a copy never
  recorded inside one. CI runs its tests under Vulkan's validation layer: it must say nothing.
  `drawWithVulkan()` is this backend now; the OpenGL ES on Vulkan of 0.99.2 is
  `drawWithVulkanGl()` (`RETRO_GPU_API=vkgl`) until 0.99.6 lets it go.
- **Metal, straight** (A4, macOS 10.15 and iOS 13 up): a layer of Metal's on the window's view,
  the frame in a texture of its own kept from frame to frame, the shaders as MSL compiled once at
  the start and their pipelines kept in a binary archive in the cache folder (macOS 11, iOS 14).
  CI runs its tests on macOS under Metal's debug layer.
- **The newest API first** (A5): Vulkan then OpenGL (ES) on Android and X11 (Wayland and the
  screen driver: OpenGL, their windows Vulkan's in 0.99.6), Metal then OpenGL on macOS and iOS,
  OpenGL on Windows (Vulkan when asked) and the web (Direct3D 12 and 11, WebGPU: 0.99.6), then
  the CPU. Each is started and its first frame drawn and read back; one that cannot start, or
  draws it wrong, is passed over for the next with nothing shown. `gpuDescription()` says which
  draws and why the ones tried first do not ("GPU: Mali-G78 (Vulkan 1.3)"; "GPU: ... (OpenGL);
  Vulkan: ..." -- each one's reason). Asked for: `setGpuApis([gaVulkan, gaGl])`,
  `RETRO_GPU_API=vulkan` (that one alone, then the CPU), `-d:useVulkan`, `-d:useMetal`,
  `-d:useOpenGl` (the others not compiled in); `gpuApi()` and `gpuApisTried()` say what is.
  Vulkan was asked for on Android until now (0.99.4: until it had run on Mali and Adreno); the
  Vulkan backend has not run on either yet -- `RETRO_GPU_API=gl` or `setGpuApis([gaGl])` keeps
  OpenGL ES where that matters.
- **Nothing allocated a frame** (E1): the list (220 allocations a frame before), the dashboard
  (600), the document (451), type (105), the phone (185), the springs (500) and the spinner (200)
  allocate nothing a frame now, on the CPU and the GPU alike (`tests/test_noalloc.nim`). A grid's
  text can be added to a buffer the grid keeps (`grid(cols, rows, proc (row, col: int; into: var
  string) = ...)`); a row's title cut short is drawn without a copy (`textEllipsized`); an id made
  of a number hashes its digits (`fnv(i, h)`); a paragraph wrapped to a new width writes its lines
  into the buffers of the one it takes the place of (`slot` of `retroui/lru`), a glyph rendered
  into the room of the one it replaces (`renderInto`); a shortcut is not read until a key is
  pressed; the desktop's settings are asked again only when their files changed (dconf's, KDE's,
  Xfce's), not every ten seconds by a new process; the memory is measured without making strings.
- **Measured on the GPU** (B): each scene says what drew it and its median frame
  (`renderer`, `medianMs`); with the frame profiler on, what the GPU was given a frame
  (`drawCalls`, `vertices`, `pixelsSent`). `python3 tools/bench.py --gpu vulkan,gl` runs the busy
  scenes with each API in turn into docs/benchmarks.md's "On the GPU";
  `python3 tools/benchdevice.py android --gpu vulkan,gl --abi:arm64-v8a` on a phone.
- **Fixes**: X11's refreshes were counted by xcb into a place on the stack that was gone (a crash
  in a build without optimization, and memory written each refresh in any); a frame of the GPU's
  with more glyphs than the cache's places kept its own copies past its end.

### What changed for app code

| Before | Now | Why |
|---|---|---|
| OpenGL drew every frame on the GPU | Vulkan first on Android and X11, Metal first on macOS and iOS; OpenGL where they cannot start | each system's own API; `setGpuApis([gaGl])`, `RETRO_GPU_API=gl` or `-d:useOpenGl` keeps OpenGL |
| `drawWithVulkan()`: OpenGL ES on Vulkan | the Vulkan backend | `drawWithVulkanGl()` for the old way, until 0.99.6 |
| `gpuCompileProgram`, the 3D view and the photo filters on the GPU | only while OpenGL draws (`gpuApi() == gaGl`); else 0, the CPU | their shaders are OpenGL's; `setGpuApis([gaGl])` keeps them |
| Android: a video's texture drawn by the GPU | drawn with OpenGL (the renderer goes to it the first time) | Vulkan takes the system's video buffers in 0.99.6 |
| `grid(cols, n, proc (row, col: int): string = ..., sel)` | the same; or `proc (row, col: int; into: var string)` | the text made in a kept buffer: nothing allocated |
| `text(x, y, ellipsize(s, w), c)` | `textEllipsized(x, y, s, w, c)` (optional) | a text that fits is not copied |
| `idOf("row:" & $i)` | `makeId(fnv(i, fnv("row:")))` (optional) | the same id, no string made |
| (new) | `retroui/gpubackend` (`GpuApi`, `GpuBackend`, `gpuBackendMakers`...), `setGpuApis`, `gpuApi`, `gpuApisTried`, `drawWithVulkanGl`, `gpuShowBackendTexture`, `gpuBackend`, `textEllipsized`, `fnv(n: int)`, `slot` (`retroui/lru`), `renderInto` (`retroui/ttf`), `grid(..., cell: proc (row, col: int; into: var string), ...)`; `retroui/gpushaders`, `retroui/metal`; `RETRO_GPU_API=vulkan`, `metal`, `gl`, `vkgl`; `-d:useVulkan`, `-d:useMetal`, `-d:useOpenGl` | |

Measured here on lavapipe and llvmpipe (Mesa's Vulkan and OpenGL on the processor), not on a
graphics card; built for macOS and iOS and not run here: the Metal backend (its Objective-C is
compiled by the macOS and iOS workflows, its tests run by the macOS one). Not run on a phone by
me: Vulkan on Mali and Adreno (the devices workflow runs the device check with it once its
Firebase key is set). Left for 0.99.6: Direct3D 12 and 11, WebGPU, the OpenGL ES on Vulkan let
go of, Vulkan's video import, dmabuf on Wayland, GTK 4 and the screen driver, the comparison with
egui, iced, Slint and silky.

## 0.99.4

What Ramsa TV still carried, in the kit: a stream's player of its own, video as a picture for any
player, scrolling as each system scrolls, pictures by their address, a film service's banner and
cards; a debug build that says where a control covers another's presses, a test's run with
nothing kept brought back, a crash screen that names its frames, and CI on real devices.

- **Vulkan, as a Mali tablet showed it** (A1, A2): a texture written twice with other drawing
  between had its second copy recorded inside a render pass, which Vulkan does not allow -- Mali
  drew letters with pieces missing and checker blocks at cards' corners as a page scrolled. Every
  copy is now recorded outside one (`tests/test_vkupload.nim`, and CI runs the Vulkan tests under
  Vulkan's validation layer: a call it does not allow fails the build). The system's bars on
  Android take the frame's colors with Vulkan too, as with OpenGL and the CPU (they stayed white).
  Vulkan stays opt-in (`drawWithVulkan()`, `RETRO_GPU_API=vulkan`) until it has run on Mali and
  Adreno devices (A3).
- **Presses said where they go** (A4): a debug build says on stderr, once and with the line of
  yours, a control asked over controls asked before it in its layer -- each wholly inside it, so
  it takes their presses (`pressWarnings`). `showPresses()` (or `RETRO_PRESSES=1`) draws the
  control that took the last press, where it was asked and how many others were under it
  (`lastPress`). A control asked before a bigger one it lies in -- half its size or less, its
  middle inside -- is that one's part and keeps its presses, in whatever order the two were asked;
  a cover meant to cover (a tap over a video's picture, a scrim) is asked in `covering(...)`; a
  window, a dialog or a sheet over another's controls covers them as meant (a window in the
  window is a node of its own, `nkWindow`). The kit's own controls, checked across the tests, say
  nothing.
- **A test's run** (A5, C4): `setTestMode()` or `RETRO_TEST=1` -- the window exactly as
  `RETRO_SIZE` asks, the controls exactly at `RETRO_SCALE`, nothing the user kept (a size, colors,
  a look, the window's place) brought back. A kiosk (`kioskScreen()`: the screen driver, or
  `-d:kiosk`) never takes a kept size either.
- **A stream's player** (B1, `retro_exoplayer` 0.2's `streamView`): the picture alone in a place,
  for a TV's or a film's player that draws its own keys on it -- HLS, DASH, MPEG-TS; each request
  with the stream's own headers (User-Agent, Referer); a short start and a broken stream tried
  again three times, at the live edge when it fell behind; the sound's and the subtitles' tracks
  named by their language (`streamChoose`, `streamTextOff`, the languages asked for first), the
  subtitles' words drawn on the picture or told; a player opened ahead and held
  (`streamPreload`); FFmpeg's sound decoders after the device's own where the app brings
  `libffmpegJNI.so` (`ffmpeg/build-ffmpeg.sh`); its picture over the app's drawing, under it, or
  drawn by the kit from the GPU (`texture`). Media3 1.11.1 with its HLS and DASH, in the package's
  own dex: nothing to set up. Elsewhere it is the kit's `videoView`, which takes `headers` now,
  `preloadVideo`, `videoTracks`, `chooseVideoTrack`, `videoTextOff` and `videoCue` -- on macOS and
  iOS from AVFoundation (an Android `videoView` takes the headers too). Picture in picture: the
  kit's own (`setAutoPip`, `pictureInPicture`).
- **Video as a picture for any player** (B2): `videoSurface(key, r)` on Android is the kit's
  texture with a Surface any player draws into -- a package's ExoPlayer, MediaCodec -- taken in
  Java with `org.retro.RetroMedia.surface(key)`, its pictures drawn by the kit as its own
  (rounded, under glass, under the menus); on macOS and iOS `drawPlayerVideo(key, player, r)`
  draws any AVPlayer's pictures, on the CPU or the GPU.
- **Scrolling as each system scrolls** (B3): one standard for every scroller of the kit's and the
  app's (`scrollFeel`, `platformScrollFeel`, `RETRO_SCROLL`): a flick slows as iOS's (and
  macOS's) does or as Android's; a pull past an end bounces on iOS and macOS, gives a little and
  comes back quickly on Android, and does nothing on a desktop's touch screen (a pull to refresh
  still pulls). `scrollSnap(id, stops)` or `scrollSnap(id, every)` brings a let-go scroller to
  rest on a stop -- the nearest to where its flick was going, or with `paging` the next one, one
  at a time. A debug build says once where a pull past an end no longer bounces.
- **Pictures by their address, anywhere** (B4): `retroui/picture`'s pipeline -- downloaded once
  into the cache folder, decoded on the workers at the size shown, kept within `pictureBudget`,
  its place shimmering until it comes -- for drawing of the app's own: `pictureBitmap(src, w, h)`,
  `pictureAt(r, src)`, `pictureFailed`; a shelf's poster by its address (`ShelfItem.src`).
- **A film service's pieces** (B5, `retroui/shelves`): `heroBanner` -- titles across the page
  swiped one at a time, on to the next by themselves, dots under them, a remote's keys along
  them; `titleCard` -- a title's card for a bottom sheet, its picture, its words and its keys;
  `waitFor` -- the pale lines of what is coming, then that it is taking long, and Try Again. A
  poster shelf glides to the poster the keys bring, the focused one a little larger (a TV's
  remote), and with `snap` comes to rest on a poster. The designer's Widget Box has the shelves
  now (`retroui/shelves` was not in it).
- **Maven with no network** (B6): `retroapk --maven-mirror:DIR --maven:...` fetches the libraries
  and all they need once into a folder laid out as a Maven repository; `--maven-repo:DIR
  --offline` builds from it, nothing asked of the network.
- **A notification's buttons in place** (B7): `notify(..., actions, inPlace = true)` -- a
  download's Pause and Cancel -- leaves the app where it is; what was pressed comes to
  `notificationActions` while it runs (it is woken for it), the notification stays.
- **Real devices in CI** (B8, `.github/workflows/devices.yml`): the device check as a Game Loop
  test in Firebase Test Lab on a phone, a tablet and a TV box -- OpenGL ES and Vulkan each
  (`retroapk --game-loop`); its PASS, FAIL and INFO lines brought back into the job's log, a
  FAIL, a crash or no lines failing it. Needs `FIREBASE_SA_KEY` and `FIREBASE_PROJECT`
  (BUILDING.md).
- **A crash screen that names its frames** (B9): an APK carries a small table of its functions'
  names (`retroapk`; `--no-crash-names` leaves it out), and the "stopped" screen puts each
  frame's function beside it -- nothing to look up on a computer.
- **Saved, seen where it was** (B10): `retrokit run --live` brings the app back after a save with
  the kit's own state as it was -- every scroll, a field's caret and what was being typed, the
  tabs, the focus -- with nothing named by the app (`keep` for its own values), and starts it
  again when a file it reads changes (a picture, a list).
- **The old forms said** (C1): `hover(r) and takePress()` asked by an app's own code is said once
  in a debug build (`takePressIn(r)`); `RETRO_WINDOW_SURFACE=1` is said deprecated (it goes in 1.0).
- **Every switch in code** (C2): the code's way to each `RETRO_` setting an app would want --
  `setTouchScreen`, `showStats`, `setPhoneCaption`, `forceAccessTree`, `pretendSystemDark`,
  `spellCheckOff`, `secretsFolder` beside the ones there were -- in BUILDING.md's table.
- **Faster, measured against GPUI Fast** (its gpui_perf scenes in `tools/bench.nim`: `sidebar`,
  `table`, `messages`, `quotes`): a data table scrolled has its rows' pixels moved and only the
  strip that came into view drawn, as a panel's (`grid`); the GPU's main shader works out its
  colors in 16-bit floats where the GPU has them -- twice the work a cycle on Apple's GPUs (as
  dougallj/applegpu documents them), Mali and Adreno --, the places it reads in 32. The numbers
  are in docs/benchmarks.md.
- **Fixes**: the tests' harness drew a frame after the app had ended (a test could see controls
  twice); `retroapk --java:DIR` takes a folder of native libraries alone.

### What changed for app code

| Before | Now | Why |
|---|---|---|
| a control asked after a smaller one lying in it took the smaller one's presses | the smaller one keeps them | a part asked before its container is its part, whatever the order |
| a tap meant to cover a picture's own control | `covering(interact(...))` | covered as meant: nothing said |
| `if hover(r) and takePress():` | `if takePressIn(r):` | said once in a debug build (deprecated) |
| a pull past a panel's end bounced on every touch screen | as the system: bounces on iOS and macOS, gives a little on Android, none on a desktop | `scrollFeel = platformScrollFeel("ios")` (or `RETRO_SCROLL=ios`) for the bounce everywhere |
| a test's window grown by `RETRO_SCALE`, the user's kept size brought back | `setTestMode()` / `RETRO_TEST=1`: exact, nothing kept | tests that see the same thing on every machine |
| `notify(...)` | `notify(..., inPlace = true)` (optional) | buttons that leave the app where it is |
| `videoView(...)` | `videoView(..., headers = [...])` (optional) | a stream's own headers |
| `posterShelf(...)` | `posterShelf(..., snap = true)` (optional) | at rest on a poster |
| `RETRO_WINDOW_SURFACE=1` | deprecated, said | goes in 1.0 |
| (new) | `pressWarnings`, `pressWarningsSaid`, `lastPress`, `covering`, `showPresses`, `pressesAreShown`, `nkWindow`, `setTestMode`, `testMode`, `kioskScreen`, `scrollFeel`, `ScrollFeel`, `Overscroll`, `platformScrollFeel`, `scrollSnap`, `pictureBitmap`, `pictureAt`, `pictureFailed`, `ShelfItem.src`, `heroBanner`, `HeroItem`, `HeroHit`, `titleCard`, `TitleCard`, `waitFor`, `WaitState`, `videoSurface`, `drawPlayerVideo`, `closePlayerVideo`, `preloadVideo`, `videoTracks`, `VideoTrack`, `chooseVideoTrack`, `videoTextOff`, `videoCue`, `widgetStates`, `setTouchScreen`, `showStats`, `setPhoneCaption`, `forceAccessTree`, `pretendSystemDark`, `spellCheckOff`, `secretsFolder`, `symbolTable`, `readSymbolTable`, `symbolizeWith`; `retro_exoplayer`'s `streamView`, `streamPreload`, `streamPlay`, `streamSeek`, `streamSpeed`, `streamVolume`, `streamChoose`, `streamTextOff`, `streamClose`, `StreamEvent`, `StreamTrack`, `StreamShape`; `retroapk --game-loop`, `--maven-mirror`, `--offline`, `--no-crash-names`; `RETRO_TEST`, `RETRO_PRESSES`, `RETRO_SCROLL` | |

What Ramsa TV can take out: its own ExoPlayer and its FFmpeg extension's Java (`streamView`, its
`libffmpegJNI.so` given with `--java:`), its poster and logo pipeline (`pictureBitmap`), the
system bars' colors said by hand under Vulkan, its own banner's paging (`heroBanner`), the
shimmer of what is coming (`waitFor`), and the patch to the kit for Vulkan's uploads.

Built for their systems by the workflows and not run there by me: the stream's player on a phone
(its Java compiled and shrunk here, against Media3 1.11.1), AVFoundation's headers, tracks and
subtitles on macOS and iOS, the Game Loop test in Firebase Test Lab (it needs the key), the
notification's buttons in place, the crash screen's names on a phone.

## 0.99.3

The GPU first on every system that has one, the CPU as able as before; a frame tree under the
immediate-mode code, so a press goes to the control on top, a scrolled page is moved and not drawn
again, and the arrow keys walk the window as it is laid out; and every bug Ramsa TV found on an
Android tablet, fixed where it starts.

- **The frame tree** (`frameTree`, `nodeBegin`, `nodeEnd`): as the frame's code runs, a node for
  each container -- a panel, a row, a group, a bar over the page (`barOver`), a bottom sheet, a
  dialog -- and each control and system view in it: where it is, its clip, its layer, its
  container. Made each frame with nothing allocated, said to be the frame before's
  (`frameTreeSame`) when nothing in it moved. Nothing to change in an app: the kit's containers
  make their nodes; an app's own container (a card of a few controls) may make one.
- **A press goes to the control on top**: where the press went down, the control drawn last --
  in the highest layer -- takes it; one drawn first under it no longer does (a button over a
  video's tap area, an unlock button, a floating tab bar over a page, a button on a banner).
  `takePressIn(r)` is `hover(r) and takePress()` that knows it; a control made of parts asks for
  its whole place with `interact(..., whole = true)`, so its parts drawn on it take theirs (a
  part asked with `takePressIn` before the control it lies in is its part too: a text box's
  handles, a divider between two lists); `hitOnTop(id, r)` puts a part a container draws over
  its content on top again (a window's size grip). The kit's glass tab bar, a window's grip and
  edges, Retro Music's full-screen tap and Retro Mail's buttons on a row were changed for it.
- **A scrolled page moved, not drawn again** (A2, D3): a panel's node owns what is in it. On the
  CPU its pixels are moved and only the strip that came in is drawn -- now also with clips that
  move with the content (a card's own clip), rounded cards across its edges, pictures in rounded
  masks (`masked`) and a page over a hole for a view under the app's drawing. On the GPU the
  pixels are copied where the last frame is (the screen's buffer, or the kept frame) and only the
  strip is drawn -- with OpenGL and with Vulkan. A ground that stays where it is while the
  content moves (a gradient behind the page) is drawn, as it must be.
- **The arrow keys walk the tree** (`arrowFocus`): the nearest control that way in the focused
  one's container first -- a shelf's next poster, not a nearer one on the shelf below --, then
  out of it; a control a panel holds out of sight is reached, and the panel scrolls to it.
- **System views on Android, one place for life** (A3, B3, B4, B5, E2): a video, a web page, a
  package's view lies in the window's views under the app's picture whether it is over the
  app's drawing or under it -- over it, the app leaves its place clear at the end of its layer
  (`overView`), so a menu or a dialog is drawn over it and it stays shown; under it, what the app
  draws after it is on it. Going from one to the other moves nothing: the same view, its player
  playing on. The app's picture is on top of the window now, not a media overlay behind it that
  cut a hole in it: a video's subtitles of its own, a page under the drawing, the window's ground
  in a freeform window all show. A view under the drawing is left out of a screen reader's tree
  (its views are not moved between windows any more, which TalkBack stopped on).
  `RETRO_WINDOW_SURFACE=1` keeps the window's own surface, and the old ways with it.
- **The GPU everywhere there is one**: macOS (OpenGL 2.1 on the window), iOS (OpenGL ES in a view
  of its own over the app's), Wayland and the screen driver (OpenGL ES with no window -- the
  protocol is the kit's own --, the parts that changed read into the buffer shown), SDL 2 and SDL
  3 (a context on the window), GTK 4 (the same way as Wayland's, into the surface GTK paints),
  Siwin (on X11 through the X11 driver's EGL), the web where the browser has a real GPU (`?gpu=0`
  or `Retro.boot({ gpu: false })` not), beside X11, Windows and Android. `gpuDescription()` says
  why the CPU draws when it does (no context, functions missing, the start-up test drawn wrong,
  the context lost three times). Masks (`masked`), a lens's rim on frosted glass and frosted glass
  over a see-through frame (Android with a system view: its alpha blurred too, as the CPU does)
  are drawn by shaders, nothing read back (`gpuReadBacks`, 0 in the tests). `framePicture()` gives
  the GPU's frame too (it was nil): the live check is drawn by the GPU where there is one.
- **Cheaper forms** (R3): frosted glass that would cost much to blur -- more than 4 ms a time on
  the CPU as fast as its blurs went, or a GPU with no shaders for it reading its frame back --
  is drawn as its tint alone, solid (`blurCostly`; `cheapGlass` always, `cheapGlassAuto = false`
  never). Shadows were already patches made once.
- **Measuring on a device** (A5): `showFrameTimes()` or `RETRO_FPS=1` (`--es RETRO_FPS 1` on
  Android, in any APK) shows the frames a second, the app's code and putting the frame on the
  screen (the last and the slowest of 60), GPU or CPU, and the containers that took longest
  (`slowestNodes`); the inspector (F12) shows the containers under the pointer with their times.
- **Golden pictures** (R2): `tests/test_golden.nim` draws the controls in three looks, text,
  pictures and masks, charts, frosted glass and a lens, and compares them with
  `tests/golden/*.png` on the CPU, OpenGL and Vulkan (CI runs Vulkan on Mesa's lavapipe).
- **Android in CI** (E6): `tests/android/devicecheck.nim` in the emulator -- a soft keyboard's
  digit sent as a key, pages under and over the drawing on the screen (its colors counted in a
  screenshot), the window resized while a video plays under the drawing, the window read as a
  screen reader reads it while views come and go, posters scrolled on the GPU and drawn by
  Vulkan.
- **Fixes**: a soft keyboard that sends digits as keys types them (B1); `parallelFor` from a job
  while the window draws no longer mixes the two's work (B2); a freeform window resized with a
  view under the drawing no longer stops the app (B3); `Downloads.tick` asks the system whether it
  is online once a second, not every frame (B6); a part kept by `memo` with a system view in it
  runs every frame, so the view stays shown (E1); `--maven-repo:URL` or a folder for
  `retroapk --maven`, asked before Google's and Central (E3); the arrow keys went to another
  control's place when the window used `tabIndex`; drawn with Vulkan, a frame that read its pixels
  back halfway (frosted glass, a picture of it) let go of pictures the GPU was still drawing with,
  and could crash: now let go of once the commands that use them are done, and a shader is never
  handed the image it draws into; Vulkan's frames after the CPU drew a while (`setGpuMode`) waited
  five seconds for a frame long done, and each start made its command pools and fences again: now
  kept, nothing waited for; frosted glass and masks over a see-through frame (Android with a
  system view) were drawn opaque on the GPU: now see-through as on the CPU.

### What changed for app code

| Before | Now | Why |
|---|---|---|
| `if hover(r) and takePress():` | `if takePressIn(r):` | the old form still works, but takes a press under a control drawn on top of `r` |
| `interact(id, rowRect)` for a control drawn as parts on its whole place | `interact(id, rowRect, whole = true)` | its parts (a minus, a checkbox drawn on the row) take their own presses |
| a tap over a picture asked first to take the picture's own presses (`interact`, then `videoView`) | asked after it; a row asked after its own buttons: `whole = true` | the press goes to the one drawn last |
| `noteScrolled(area, offset, mark, flat)` | `noteScrolled(area, offset, mark, flat, viewClip)` (optional) | clips inside it move with the content |
| `flatUnder(r, c, mark)` | `flatUnder(r, c, mark, holes = true)` (optional) | a hole for a view under the drawing counts as flat ground |
| Android: a view over the drawing hidden while a menu or a dialog was over it | shown, the menu drawn over it | an app that hid it itself need not |
| `memo` with `videoView`/`webView`/`glueView` in it | the same code: the part runs every frame | the view would go when the part was kept |
| `setGpuMode(gmCpu)` to save `framePicture()` | not needed | the GPU's frame is read back |
| the web: `?gpu=1` for the GPU renderer | by itself on a real GPU; `?gpu=0` not | GPU first |
| SDL 2 / SDL 3: a window for the renderer | a window for OpenGL (`RETRO_GPU=cpu`: as before) | the GPU renderer draws on it |
| `backdropBlur` blurred everywhere | its tint alone where blurring costs much | `cheapGlassAuto = false` keeps blurring |
| (new) | `showFrameTimes`, `frameTimesShown`, `slowestNodes`, `frameTree`, `frameTreeSame`, `nodeBegin`, `nodeEnd`, `nodeScroll`, `FrameNode`, `NodeKind`, `overView`, `viewNode`, `viewsInPicture`, `holeAtEnd`, `cheapGlass`, `cheapGlassAuto`, `blurCostly`, `gpuReadBacks`, `frameTimesOn`, `lastPresentMs`, `hitOnTop`; `gpuSnapshot(alpha = true)`, `openOffscreen(..., alpha = true)` (tests); `RETRO_FPS`, `RETRO_LIVE_GPU_NEED`; `retroapk --maven-repo` | |

What Ramsa TV can take out: the digits injected from key events (B1), `runAlone()` in its picture
jobs (B2), the guard round its main loop (B3, B4), subtitles drawn by the app and the video's
hole cut to the film's shape (B5), its queue ticked once a second (B6), the picture's tap asked
last and the tab bar's presses asked before the page's (A1), the flat page ground, no masks and
no clips moving with the page (D3).

### Where 0.99.2 stood, and 0.99.3

| | In 0.99.2 | In 0.99.3 |
|---|---|---|
| A1 presses to the topmost | open: the first control asked took it | done: the tree's controls, layer by layer |
| A2 scrolling | the CPU moved a panel's pixels, refusing most pages | done on both, the panel's node owning its content |
| A3 system views as nodes | open: moved between a window of their own and the window's views | done: one place for life (Android) |
| A4 arrows | partly: 0.99.1's nearest that way | done: the tree walked |
| A5 inspector | partly: F12's panel | done: times per container, `showFrameTimes`, `RETRO_FPS` |
| B1 keyboard digits | open | fixed |
| B2 `parallelFor` from a job | open | fixed: one caller at a time |
| B3 freeform crash | open | fixed (the glue's, the video's and the web's views) |
| B4 TalkBack crash | open | fixed |
| B5 under the picture | open | fixed |
| B6 `Downloads.tick` | partly: metered asked every 30 s | fixed: online once a second |
| C1 GPU by itself | partly: Android, X11, Windows | done: and iOS, macOS, Wayland, the screen, SDL, GTK 4, Siwin, the web; why the CPU said |
| C2 one buffer, few draws | done in 0.99.2 | the same, checked by the golden pictures |
| C3 rounded shapes as patches | done in 0.99.2 | the same |
| C4 no CPU frame with the GPU | done in 0.99.1 | the same |
| C5 all the CPU draws | partly: masks and a lens read back; glass over a see-through frame drawn opaque | done: by shaders, a see-through frame's alpha too |
| C6 Vulkan on Android | partly: built, never run | run in the emulator by CI |
| D1 one list | done | the same |
| D2 only what changed | partly: tiles hashed | done: the tree's panels say what moved, the hashes what changed |
| D3 the four refusals | open | done |
| D4 one framebuffer | done | the same |
| E1 `memo` and system views | open | done |
| E2 drawn on over-views | open | done |
| E3 `--maven-repo` | partly: `RETRO_MAVEN_REPOS` | done |
| E4 a progress notification | done in 0.99 | the same |
| E5 a profiler and its trace | done in 0.68 | the same |
| E6 Android in tests | partly: the emulator's live check | done: the device check |
| R1 one list and atlas | done | the same |
| R2 golden pictures | partly | done: CPU, OpenGL, Vulkan |
| R3 cheaper forms | partly | done: frosted glass's |

Memory at rest (`tools/bench.py`'s window at rest, on X11): the program's own memory the same as
0.99.2's to the kilobyte, 4.4 MB, on the CPU and with the GPU (112 MB there with Mesa's llvmpipe,
0.99.2's too); its resident total 14.6 to 14.9 MB against 14.5 to 14.7, the difference its code's
pages -- the program is 57 KB bigger -- which vary as much from one run to the next.

Built for their systems by the workflows and not yet run there by me: the GPU on macOS and iOS,
the device check in Android's emulator; on Wayland and the screen driver the GPU's parts are read
into the buffer shown (dmabuf and the screen's own scanout would save that copy), and on GTK 4
into the surface it paints. Siwin's window drawn by the GPU was checked here on X11 only; FigDraw's
drivers draw with FigDraw's own GPU renderer.

## 0.99.2

The frames drawn by the GPU's own APIs, not only shown by them: Vulkan draws the kit's GPU
renderer, ANGLE carries it to Direct3D 11 and Metal, and frosted glass is blurred on the GPU
with nothing read back. And what 0.99.1 made slower on X11 is nearly as fast as before.

- **The GPU renderer drawn with Vulkan** (`retroui/gpuframes`): `drawWithVulkan()` (or
  `RETRO_GPU_API=vulkan`) has the kit's GPU drawing -- pictures, text, shapes, frosted glass,
  masks -- done by Vulkan on the window, X11, Windows and Android; `drawnWithVulkan()`,
  `vulkanRendererError()`. The frame is drawn into an image of its own, kept from frame to frame,
  so a frame where little changed is drawn only there. Retro Atelier's filters on the GPU (its
  blurs, Levels and Curves, Liquify) go through it too, giving OpenGL's pixels. Its shaders come
  ready as SPIR-V (`tools/vulkan/build_glspv.py`).
- **ANGLE** (`retroui/angle`): `drawWithAngle()` (or `RETRO_GPU_API=angle`) draws through
  ANGLE's libEGL and libGLESv2 where the app has them beside it -- Direct3D 11 on Windows, Metal
  on macOS, where frames were drawn on the CPU --, and an app with them there on Windows or macOS
  takes them by itself (`RETRO_ANGLE=0` not; `RETRO_ANGLE_DIR` to point at them). The kit never
  ships them.
- **Frosted glass on the GPU**: `backdropBlur` is made and drawn by shaders -- what is under it
  copied on the GPU, made smaller, blurred, its rounded or squircle corners and its tint drawn
  there -- where it was read back to the CPU and sent again, a wait on every frame something
  moved under it. The same pixels as the CPU's (whole levels summed and divided as its integers
  are), with OpenGL and with Vulkan.
- **Frames nearly as fast as 0.99.0 again**: 0.99.1 waited for X11's refresh by looking for it
  every millisecond, which made a list's frame three quarters again as long (0.54 ms, 0.85); it
  now sleeps until just before the refresh is due (0.62 ms: the rest is what asking for the
  refresh costs -- [docs/benchmarks.md](docs/benchmarks.md)). Rounded shapes work their middle
  rows out once, and a squircle frame's corners by their reach -- a glass window's whole frame 8 %
  less work, its pixels unchanged.
- **The newest frame at each refresh**: `RETRO_VULKAN_MAILBOX=1` has Vulkan's swapchains (the
  renderer's and `showFramesWithGpu`'s) show the newest frame where the display has MAILBOX,
  none waited for.
- **Android**: the window is Vulkan's too (`windowRelays.nativeWindow`), its swapchain turned as
  the phone is held by the system; `drawVideoTexture(key, path, r)` (`retroui/videotexture`)
  has the system's player decode a video into a GPU texture the kit draws as a picture of its
  own -- glass over it blurs it, its corners rounded, under the app's menus.
- **The web**: a build with threads puts its frame from a worker of its own by default (the
  OffscreenCanvas presenter; `Retro.boot({ offscreen: false })` or `?offscreen=0` keeps it on the
  page's thread); `Retro.boot({ webgpu: true })` (or `?webgpu=1`) puts it through WebGPU.
- **Measured and left**: a release built from what a run of it taught the compiler (`retrokit
  fast --pgo`) takes 2 to 7 % off a frame drawn on the CPU; the kit's own release builds stay
  without it, made as they are for other systems. The GPU renderer makes one draw call a frame,
  so vertex arrays, instancing and uniform buffers would save nothing to speak of; the glass is
  blurred as the CPU blurs it (not a Kawase blur), so the two draw the same; X11 keeps one
  buffer, which only what changed is drawn into.

Built for their systems and not yet run there by me: ANGLE on Windows and macOS (on Linux the
system's EGL stood in for it), Vulkan on an Android window, the video in a GPU texture.

## 0.99.1

What Ramsa TV asked of the kit next, and what 0.99 left: TV apps, long lists read as they come on
every system, downloads that go on where they stopped, the frame shown by the GPU's own APIs, and
the processor's busiest loops four pixels at a time.

- **TV apps** ([docs/tv.md](docs/tv.md)): `isTv()` says the app runs on a TV; there `arrowFocus`
  (the remote's arrows move the focus to the control nearest that way when the one with it does
  not use them: down from a poster to the shelf under it) and `tvSafe` (the controls kept 48
  points off the sides, 27 off the top and foot, where a set may cut the picture) are on by
  themselves; an app for the keyboard alone can turn `arrowFocus` on too. `posterRow(title,
  pictures, key)` is the simplest shelf. A shelf scrolled out of sight is not drawn, and the
  pictures of those a screen away are asked for already.
- **Pictures in less memory**: the picture cache keeps opaque photos in two bytes a pixel
  (`compactPictures`, on: twice the posters in the same budget); a packed picture's small copy
  is packed too, it goes to the GPU two bytes a pixel, and it is drawn turned, round or in parts
  as the others are. On Android the kit lets its caches go (decoded pictures, small copies, the
  GPU's pictures) when the system runs low or the app is put away (`onTrimMemory`).
- **Answers as they come, everywhere**: `httpRequest(onChunk = ...)` now reads the body a piece
  at a time on Android, iOS and in a browser page's threads too (the page's fetch worker streams
  it). `retroui/lists` reads what comes that way: `lineChunks` splits the pieces into lines,
  `m3uEntries` and `m3uChunks` read an M3U playlist, `xmltvProgrammes`, `xmltvChannels`,
  `xmltvChunks` and `xmltvTime` a TV guide -- 50 MB of it as it arrives, never whole in memory.
- **Downloads that go on** (`retroui/downloads`): `openDownloads("films", unmeteredOnly = true)`
  is a queue kept in the app's data folder -- `add`, `pause`, `resume`, `remove`, and `tick` each
  frame --: two at a time, each from where it stopped (from the start where the server cannot
  give the rest), on Wi-Fi only when asked (`waitingForWifi`), its progress in a notification.
- **Views under the app's drawing, more of them** (Android): two fingers go to the view (a page
  or a map pinched), and the keys (`underFocus(key)`, `webFocus(key)`: a page's box takes the
  typing, a TV remote's arrows move in it; Back gives them back to the app). `webMute` mutes a
  page's frames too (all of them on WebView2 and WebKitGTK, by a message on WebKit, those of
  its own site on Android); `webAutoplay` on WebKitGTK, WebKit, WebView2 and a browser page's
  frame; `webFocus` on the desktop's engines.
- **Outlined text in one draw**: `textOutlined` draws each letter's outline grown from it in the
  glyph cache -- one draw on the CPU and the GPU where it was the text over and over.
- **A notification's bar on Windows and macOS**: the taskbar button shows the progress, the Dock
  icon "42%"; the bubble is shown once, not at every step.
- **retroapk**: `--maven:group:artifact:version` fetches a library and what it needs from
  Google's Maven or Maven Central (the newer version where two ask, as Gradle takes it) into a
  cache and puts it in as `--aar` does; `--shrink` runs the libraries' classes through R8, what
  nothing uses left out (`--keep-rules:FILE` for what your Java uses); the manifest merger takes
  `tools:replace`, `tools:remove` and `tools:node`, and fills `${applicationId}` and the
  `--placeholder:key=value` ones.
- **Vulkan compute, further**: matrices kept on the GPU from call to call (`keepA`, `keepB`: a
  model's weights sent once, known by their content), in the device's own memory on a graphics
  card; `vulkanSoftmax` and `vulkanConv` (`gpuSoftmax`, `gpuConv`), which the image models'
  runner uses.
- **Four at a time**: the rasterizer's coverage, the software 3D view's triangles (about twice
  as fast), a video's colors (YUV 4:2:0 to RGB) and the sound mixer -- SSE2 and NEON, each giving
  its plain loop's very bytes (`tests/test_simdkit.nim`).
- **Frames in step with the screen, without a copy**: `waitVblank` waits for the next refresh on
  X11 (the Present extension) and macOS (CVDisplayLink) too; Android and macOS lend the window's
  own pixels to the CPU, which draws straight into them, as Linux and Windows did; an OpenGL ES 3
  context gets GLSL ES 3.00 (`gpuShaders()`; `RETRO_GLES2=1` keeps 1.00), and a tile GPU does
  not keep the screen's depth and stencil past the frame; a framebuffer console's frame is put by
  a thread of its own while the next is made (`presentThreadOn`).
- **Frames shown by the GPU's own APIs** (`retroui/gpuframes`): `showFramesWithGpu()` (or
  `RETRO_GPU_FRAMES=1`) puts the frame the CPU drew on the window through Vulkan (X11, Windows),
  Direct3D 11 (Windows) or Metal (macOS) -- its changed rows only, in step with the display;
  `framesShownWith`, `gpuFramesError`. uirelays' drivers say what their window is
  (`windowRelays.nativeWindow`).
- **Canvas 2D and Lottie on the GPU**: where the window is drawn by the GPU, a `Canvas2D`'s
  shapes and a Lottie animation go to it as triangles (`canvasOnGpu`).
- **Controllers through GameInput** (Windows 11): `RETRO_GAMEINPUT=1` reads a controller XInput
  does not see -- a PlayStation's, a Switch's.
- **The web**: `Retro.boot({ offscreen: true })` (or `?offscreen=1`) has a build with threads
  put its frame from a worker of its own, through an OffscreenCanvas; a picture the kit does not
  read itself (AVIF, ...) is decoded by the browser for a thread (`decodeWithSystem`) --
  WebCodecs' ImageDecoder, else createImageBitmap.
- **The list beside the phones' toolkits**: `bench/native/` has it in Android Views, Jetpack
  Compose, UIKit, WinUI 3 and React Native, each measuring itself as the others do
  ([docs/benchmarks.md](docs/benchmarks.md)).

Built for their systems by the workflows and not yet run there by me: Direct3D 11's and Metal's
frames, GameInput, iOS's answers as they come, macOS's lent pixels and CVDisplayLink.

## 0.99.0

A release made from what Ramsa TV, my IPTV player, needed of the kit: a video and a web page
under the app's own drawing on Android, a film service's shelves and pages, pictures in less
memory, streams read as they come -- and Vulkan, loaded when the machine has it.

- **Vulkan**: `retroui/vulkan` loads Vulkan when it is first asked for -- `libvulkan`, `vulkan-1.dll`,
  the macOS loader or MoltenVK; nothing linked, nothing to build with -- picks the best device and
  computes there. The GPU's products of matrices (`retroui/gpucompute`, the image models' runner)
  go to it first: GPU compute on Windows and macOS now, as on Linux and Android, from any thread.
  Its shader is compiled ahead into the kit (`tools/vulkan/build_spv.sh`). `RETRO_VULKAN=0` leaves
  it out. The frames are still drawn with OpenGL or the CPU.
- **Draw over a video, a web page or a package's view on Android**: `videoView(under = true)`,
  `webView(under = true)` and `glueView(key, r, under = true)` put the system's view under the
  app's drawing instead of over it. What the app draws after it -- its own play button, Skip
  Intro, subtitles, a card, a bar -- is drawn on the picture; a menu or a dialog over it leaves
  it playing; a press that no control of the app takes there goes to the view, its moves and
  its end with it, so a page scrolls and its boxes take the keyboard. `underView(key, r)` is
  what they call (the spot made see-through with `hole(r)`, the press handed on), for a view of
  your own.
- **retroapk: the adaptive icon, shortcuts, TV**: `--icon-fg` and `--icon-bg` (a picture or one
  color) give Android 8 and later the icon of two layers, cut to the launcher's own shape;
  `--shortcut:"Label=action"` puts shortcuts on the app's icon -- their press comes as
  `notificationActions()` with the tag "shortcut"; `--tv` puts the app on Android TV's home
  row, with `--banner` as its picture there; a `--java` folder's `lib/<abi>/*.so` go in beside
  the app's library.
- **Pictures in less memory**: a `Bitmap` may be `bfRgb565` (two bytes a pixel: a poster, a
  backdrop, in half the memory) or `bfAlpha8` (one: a mask or a shade, drawn in its `ink`).
  `drawBitmap` draws them on the CPU and the GPU as it draws the others; `decodeJpeg(data,
  scale, format = bfRgb565)` packs as it decodes, with no picture of four bytes a pixel on the
  way; `toFormat`, `pixelOf`, `bitmapBytes`, `packedBitmap`. `drawBitmapCover(r, b)` fills `r`
  with a picture, its shape kept, what passes `r` cut off.
- **Shelves, as a film service lays out its home** (`retroui/shelves`, drawn for Ramsa TV):
  `posterShelf` -- tall, wide or square pictures slid sideways under their heading, the ten
  best numbered, a line of how much was watched, a gray line under each name, "See All", the
  left and right keys along it; only the posters on the screen asked for, the pictures of the
  next ones fetched before they are slid to --, `logoShelf` (round logos with their names) and
  `backdropHeader` (a film page's picture that drifts a third as fast as the page and fades into
  it).
- **A picture moving from one page to the next**: `sharedRect("poster:42", r)` on the list and on
  the film's page, and as the page opens the poster grows from its place in the list to its place
  on the page (and back as it closes). `pagesChanged()` for an app switching pages its own way.
- **The page under the app's own bar**: `barOver(r): ...` lays the app's bar over the page -- a
  plain panel right under it runs on up under it, showing through where it is see-through --,
  and `panelScrollOf(key)` reads how far a panel is scrolled before it is drawn.
- **Answers as they come, downloads you can follow and stop**: `httpRequest(..., onChunk =
  proc (data: string; total: int64): bool)` gives the body a piece at a time -- a playlist of
  50 MB read as it arrives, never whole in memory -- and false stops it. `httpDownload(url, dest,
  ctl)` inside a job tells its progress (by the size the server says) and stops when the job is
  cancelled, what came kept for the next time (`resume`); the `download` job does the same.
- **A file read where it lies**: `mapFile(path)` (`retroui/mapfile`) maps a file read-only --
  `bytes` as an `openArray[char]`, `lineSpans`, `text`, `startsWith`, `find` -- nothing copied.
- **Notifications with a bar**: `notify(..., progress = 0.6, ongoing = true, silent = true)` -- a
  download's progress updated silently under its tag, kept until the app takes it away (Android;
  Linux gives the desktop the hints, GNOME and KDE draw the bar).
- **Picture in picture by itself**: `setAutoPip(true, 16, 9)` while a video plays, and the app
  goes into its small window as the user leaves it (Android 8 and later); `pipChanged()` says it
  went in or came out; `pictureInPicture(16, 9)` takes the shape.
- **Smaller things**: `withAlpha(c, 0)` draws nothing (it drew `c` whole -- a fade that reached
  0 flashed); `gradientFill(r, top, bottom)` fades the alpha too (a picture's foot into the page),
  on the CPU and the GPU; `textOutlined` (letters with an outline: a caption on a picture, a large
  numeral); `label(s, size)`. A web view's `ready` (its page loaded, once a page), `webMute`
  (its sound off, on every page it goes to) and `webAutoplay` (its media without a tap: Android).
  `singleInstance` no longer hands what the app was opened with to a first copy that is being
  killed or hangs: after two seconds untaken, this copy runs. `retroapk --screenshot:shot.png,4`
  starts the app on the device and saves its screen.
- **retroapk --aar**: an Android library (a Cast sender, MediaRouter...) goes in as Gradle puts
  it: its classes as dex (d8), its manifest's entries in the app's, its resources linked with
  the app's (aapt2) and its R classes made for them, its native libraries and assets -- in an
  APK and in an App Bundle. The app's own resources keep their ids.

## 0.98.0

A release for speed and safety: more of the kit's drawing and reading several pixels at a time,
fonts mapped from the disk, frames at 30 a second while the device saves power, the kit's waits
as steps of a flow, Lottie's masks, mattes and trim paths -- and its readers fuzzed, its
memory checked, its apps toured again with a mouse and a finger.

- **Quicker rebuilds while you work**: `retrokit run --watch` builds with Nim 2.4's incremental
  compiler -- the first build keeps every module, the next build only what changed (an app of
  the kit: 75 s the first time, 2 to 3 s after an edit, on the test machine). Where the
  incremental compiler fails, it builds again without it and leaves it out for the session;
  `RETRO_IC=0` never uses it.
- **Canvas 2D four pixels at a time**: a run of one color filled or painted over in one call,
  the canvas made straight for the screen four pixels at a time (a multiply where a divide
  was), the canvas cleared at once, gradients' tables made from the stop before. A new bench
  scene, `lottie` (12 Lottie animations of 200 x 200, each on another frame every frame): a
  frame 3.85 ms of the processor before, 3.3 to 3.5 now (Linux, Xvfb); one animation of
  400 x 400 drawn in 0.59 ms (0.80 before).
- **Smooth pictures at another size, quicker**: a picture drawn between its pixels, upright at
  another size (a sprite grown, a photo shrunk smooth), works out each column's place in the
  picture once, not again in every row -- the very same pixels. A new bench scene, `turned`
  (2,000 sprites drawn smooth, half turning, half one and a half times their size): a frame
  50 ms of the processor before, 27.5 now, drawn by the processor (Linux, Xvfb).
- **WebP and GIF read quicker**, the very same pixels: WebP's loop filter on eight places at a
  time and its colors made four or eight pixels at a time (a lossy photo of 2000 x 1500: 37%
  fewer instructions); a lossless one's color transform four pixels at a time and its
  predictions each in a loop of their own (46% fewer). GIF's codes written straight where they
  go, row by row (16% fewer).
- **Fonts mapped from the disk** (`openFace`): a TrueType font file, or a collection of them,
  is mapped, not copied into the program's memory -- its pages read as its glyphs need them and
  shared with the other programs using it. The text engine's fonts (the families of a document,
  a font menu's previews) open so: 122 of Linux's fonts drawn, 115 MB of the program's memory
  before, 13 MB now (and 23 MB of the files' pages, the system's to take back). WOFF, Type 1,
  bitmap and PostScript-outlined fonts are read and made TrueType as before; `fontMapped` says.
- **Frames by the device's power** (`retroui/powerwatch`, in every app): while the device saves
  power -- Android's battery saver, iOS's and macOS's Low Power Mode, Windows' battery saver,
  Linux's low-power platform profile -- what moves by itself runs at 30 frames a second (core's
  `wakeFloorMs`), input as quick as ever; looked at every ten seconds, nothing allocated.
  `followPowerSaving = false` keeps every frame asked; `pretendPowerSaving` tries it.
- **Lottie: masks, track mattes, trim paths**: masks that add, take away, intersect or are
  inverted (as clips: their feather and opacity left out), track mattes (alpha, inverted; a luma
  matte by its alpha), trim paths (all the paths together or each apart, with the offset).
- **The kit's waits as steps of a flow** (`retroui/flowkit`): `unlocked(reason)` (the screen
  lock), `bought(id)` (the store's sheet), `allowed(acContacts)` (and the calendar, the photos,
  the music), `signedIn(provider)`, `updateFound(...)` and `fetchedUpdate(u)` on a worker,
  `downloaded(url, dest)`, `keepChanges(name, save)` (the question before a document with
  changes closes, `saveChangesBox`'s words) -- each one line in a flow, read top to bottom; a
  desktop's Close All is a loop of `keepChanges`.
- **Memory**: the kit built with ARC (no cycle collector) and run under Valgrind's leak check
  through the feed, picture, game, Lottie, Canvas 2D, animation and speed app tests: nothing
  lost. Canvas 2D's canvases, gradients, patterns, paths and Lottie's layers are marked
  `{.acyclic.}` (ORC never walks them), Lottie's drawing reads its tree without counting.
- **Two more readers under the fuzzer**: GIF (`gif`) and Lottie (`lottie`: an animation read and
  three of its frames drawn) in tests/fuzz/libfuzz.sh, with their seeds. It found one: a Lottie
  file whose keyframes, or a group's items, were not a list ended the program -- read as none now
  (tests/data/fuzz/lottie-notalist.bin).
- **The examples, with the kit's newest parts**: the gallery's Motion page has `animateChanges`
  and `keyframes` and a Lottie animation (a ring drawn by a trim path, a dot through a mask);
  Retro Podcast 1.2.3 draws its shows' pictures with `picture` (decoded at their size, in the
  background); every app runs at 30 frames a second while the device saves power.
- **Notepad** asks its "Save changes?" with `keepChanges`, in a flow: Exit, New and the close box
  on an untitled text go to Save As and then on to what was asked (before, Exit stopped after
  Save As and had to be chosen again).

Changed:

- `retroui/feeds`' RSS and Atom feed is `NewsFeed` (`Feed` before): an app that imported it and
  `retroui/feed` -- whose list's state is `Feed` -- could not name either. `Feed` stays in
  `retroui/feeds` for this release, deprecated.

Fixed:

- Finger-sized controls: 4 points more under the menu bar, so its menus and the tool bar or the
  controls under it are 8 points apart at least (the touch tours found Retro Podcast's and Retro
  DNS's 4 apart).
- A file picker opened by a flow beside the app's own of the same mode and title (Save As and
  Save As) lost what was typed every frame, and Save did nothing: the closed one no longer starts
  the open one again (found driving Notepad).

## 0.97.0

A release for speed: less work in every frame, less memory, frames timed by the display, and
numbers on every system to keep it so.

- **Measured everywhere, kept so** (docs/benchmarks.md): `tools/bench.nim` has twelve scenes now --
  a list, a dashboard, a document, type, a phone's page, a feed of 5,000 posts, a gallery of
  10,000 photos, bunnymark (10,000 sprites), 500 springs, a spinner, the same with `memo` -- and
  counts each frame's allocations (`-d:nimAllocStats`) and the memory on Windows and macOS too.
  `tools/bench.py --compare REF --check` builds this tree and `REF` and runs them in turn; the
  **Performance** workflow does it on every push on Linux, Windows, macOS, Android's emulator and
  headless Chromium (`tools/benchdevice.py`), and fails a push that makes a scene more than 10%
  slower, bigger or allocating -- and a window at rest on Linux over 20 MB.
  - **Beside the systems' own toolkits** (`tools/benchnative.py`, `bench/native/`): the same list
    of 100,000 rows in GTK 4, Qt 6, Win32, SwiftUI and Flutter, built where the machine has
    them, measured the same way, in the workflow's summary. On Linux (Xvfb): the kit's first
    frame in 33 ms (Qt 6 40, GTK 4 197), 14 MB (Qt 6 35, GTK 4 205), a frame scrolling 0.69 ms of
    the processor (Qt 6 0.60, GTK 4 9.0) -- faster where the numbers say so, not everywhere.
- **Long lists** (`retroui/feed`): `for i in feed(5000, news): post(i)` -- each row measured once
  and kept, only those near the screen run, the first on the screen held in place while rows
  above it change size (photos coming in), pull to refresh, more asked for near the end, loading,
  empty and error states, `scrollTo`, `scrollBy`, `inserted`, `removed`; rows a finger taps at
  least 44 points tall on a phone, a small control's press taken a little beside it.
- **Pictures for lists** (`retroui/picture`): `picture(src, w, h)` -- a file or a web address,
  decoded in the background at the size it is drawn (JPEGs at a half, a quarter, an eighth;
  the system's decoder on macOS, iOS and Windows), kept under a budget (`pictureBudget`), the
  ones scrolled past before their turn dropped, a dark scheme's own, cut to cover its cell.
  `listVideo` plays the video most in view, the others a still. `shimmer` for what is loading.
  A big picture drawn small twice running is drawn from a copy at that size (`smallCopyBudget`).
- **Less work a frame**: `memo(key, inputs): body` -- a part of the window whose code runs again
  only when its inputs change (or the pointer or a key is in it), drawn from what it kept, its
  controls' ids the same; a scrolled view's pixels **moved, not drawn again**, where moving
  is cheaper on that machine; animations only where they are seen (a spinner scrolled away asks
  for no frames) and the inspector names what asks; carets stop blinking after a while; the
  caches of text wrapped and shaped keep the most recently used (`retroui/lru`), not emptied
  when full.
- **Frames that allocate nothing**: a window of controls, a dashboard, a feed scrolling, a
  spinner, a game's sprites -- no allocation at all a frame once warm (`test_noalloc`).
- **Faster drawing**: pictures with soft edges mixed in 16-bit lanes (SSE2) and eight pixels at a
  time (AVX2) -- bunnymark twice as fast, 22,000 sprites in a 60 Hz frame on the processor;
  scaled pictures four pixels at a time; blurs' last step too.
- **Games** (`retroui/game`, `examples/starcatch.nim`): `gameScreen(320, 180)` -- the game's own
  pixels made as big as whole pixels allow; `for step in gameSteps(): update()` -- 60 steps a
  second whatever the display, none while hidden or `gamePaused`; `held(KeyLeft)`, `pressed`;
  `pad()` -- game controllers on Windows (XInput), macOS and iOS (Game Controller), Linux
  (evdev), Android and in a browser (its Gamepad API); `spriteSheet`, `Sprite` (frame, turn,
  mirror, tint, fade, depth) and `drawSprites` -- one batch for the GPU; `animFrame`; a camera
  and `follow`; tile layers with parallax; boxes, circles, tiles to walk on (`moveBy`), a grid for
  many things meeting; particles; the kit's sounds.
- **Animations made easy** (`retroui/motion`): `animate(target, how)` for a number, a color, a
  box -- a spring or `ease(300, cvBack)`; `animateChanges(springBouncy): body` -- every control in
  it glides when the layout moves it (a row added above, a list sorted); `keyframes([(0, 0.0),
  (300, -24.0), (600, 0.0)])`. **Lottie** (`retroui/lottie`): After Effects' animations from
  Bodymovin and LottieFiles played in the layout -- shape layers, gradients, precompositions,
  parents, eased and held keyframes; a still frame with less movement asked.
- **Frames with the display**: Android waits for the display's next frame (Choreographer) while
  something moves and asks for 120 Hz then, the screen's own rate at rest; Windows waits for DWM
  (DwmFlush); Wayland for the compositor's frame callback. A hot phone (Android's thermal
  status) draws with one thread.
- **The finger followed closer**: a drag is drawn 8 ms ahead of the finger, a fling from where it
  shows; `inputToScreenMs` says how long input takes to reach the screen.
- **Starts sooner, holds less**: fonts with PostScript outlines (Noto Sans CJK, Source Han,
  many Linux systems' UI fonts) made TrueType once and kept in the system's folder for caches;
  the system's own memory warnings (Android's onLowMemory, iOS's) tell the caches at once.
- **The fastest builds**: `retrokit fast app.nim` -- link-time optimization (thin in Termux),
  `--pgo` (a run of the app teaches the compiler which way its branches go), `--native`;
  `retroapk` builds release APKs with thin LTO (`--no-lto` to leave it out).
- **`RETRO_STRICT=1`**: a frame over 8 ms, a file read or a download started in a frame, said on
  the standard error with where it was -- for finding what makes an app stutter.
- **`examples/speed.nim`**: Retro Speed -- a feed of 5,000 posts with photos and a gallery of
  10,000, the time to the first frame, frames a second, a frame's milliseconds and memory over
  them; checked at a small phone's, a phone's, a tablet's and a desktop's widths.
- Fixed: an autocomplete's list reset its box's focus every frame (its caret blinked for ever).
- Not in this release: Metal and Direct3D 11 drawing (OpenGL and OpenGL ES 2 as before), a
  compositor thread, OffscreenCanvas in a page, macOS's and X11's display timing, fonts mapped
  from the disk, Android Views, Compose, UIKit, WinUI and React Native in the comparison.
- Tests: `test_lru`, `test_feed`, `test_feedsizes`, `test_picture`, `test_memo`, `test_idle`,
  `test_scrollmove`, `test_noalloc`, `test_strict`, `test_latency`, `test_game`, `test_animate`,
  `test_lottie`, `test_speedapp`; `test_cff` (fonts kept), `test_memcache` (the system's
  warning), `test_simdkit` (rows mixed, blurs).

## 0.96.1

- **Windows programs that do not look like malware** (issue #11: an antivirus
  called Retro Navigator "Backdoor/CobaltStrike"). An antivirus judges a
  program by how it calls Windows before it runs it, and ours looked like a
  loader that hides what it calls: every Windows function looked up by name
  as it started (Nim's `dynlib`), its import table nearly empty, and among
  the names a thread held still and read, the keyboard read wherever it is.
  - **Windows' functions in the import table**: the kit declares them with
    `winapi: "user32"` (`uirelays/drivers/winimport`), called through the
    import table as a C program calls them -- Retro Navigator's import table
    went from 21 functions to 246, what it looks up by name from 260 to Nim's
    own library's few. 64-bit Windows; 32-bit stays `dynlib`.
  - **A window that stops answering** is told without reading its thread's
    stack (SuspendThread, GetThreadContext, ReadProcessMemory):
    `-d:retroHangStacks`, or `RETRO_HANG_STACKS=1 nimble exe`, for the procs
    it was in. `nimble exe` with MinGW adds nothing after the program's end
    unless asked so.
  - Esc during a drag is read with GetKeyState, not GetAsyncKeyState.
  - **`tools/winimports.py`** lists a Windows program's import table and,
    with `--check`, fails on a program that looks up Windows by name, names a
    thread-taking or key-logging call, or carries data after its end: the
    CI's and the release's Windows builds are checked with it.
- Tests: `test_winimports` (no Windows DLL with an import library looked up
  by name in the sources; an app's C for Windows; `-d:retroHangStacks`;
  32-bit Windows; with MinGW, hello.exe read by tools/winimports.py).

## 0.96.0

- **Retro packages** (docs/packages.md): a Nimble package that adds to Retro apps -- controls of
  Nim only, or code of a system's own, Java on Android, JavaScript in a page, C, C++ and
  Objective-C anywhere -- imported like any Nim module, nothing else to do: `retroapk` puts the
  package's Java in the APK, `retroweb` its scripts in the page, `retrokit designer` its controls
  in the Widget Box. A package's module names its folders with `retroGlue(android = "android",
  web = "web")`; only the packages an app imports go in.
  - **Nim and the system's code, both ways** (`retroui/glue`): `glueCall(target, what, args)`
    calls the package's Java (its class's static `call`) or what its script registered;
    `onGlue(channel, handler)` hears what the package's code posts, from any thread --
    `RetroGlue.post` in Java, `Retro.glue.post` in a page, `retro_glue_post` in C --, between
    frames; `glueView(key, rect)` lays the package's own view over the window where the app draws
    it -- a video, a map --, hidden under menus and dialogs, as `videoView`'s video is.
  - **`retrokit package new NAME`**: a package to start from -- its module, its Java and the
    script that makes its dex, its page's script, its designer module, a test, a README.
  - **Retro Designer lists the packages' controls**: `retrokit designer app.nim` finds the
    packages the file imports and builds the designer with them (`--package:DIR` for one not
    installed); a package adds its controls and Widget Box examples in its `designer.nim`.
  - **Two packages in `packages/`**: **retro_gauges** -- `dial`, a dial gauge with zones, Nim only,
    in the designer too -- and **retro_exoplayer** -- `exoView`, Media3's ExoPlayer on Android
    (HLS, DASH, MP4, WebM...) with the kit's controls under its picture, the kit's `videoView`
    elsewhere; its Java with ExoPlayer in it is 1.1 MB of dex, shrunk by R8 and kept apart from
    another package's copy of the same library.
- **Apps outside the browser** (docs: Apps as web pages):
  - **WASI**: `retrokit web app.nim --wasi` makes `build/wasi/app.wasm`, a program for
    Wasmtime, Wasmer, WAMR's iwasm and Node -- its files through WASI's folders, its math
    in C (no JavaScript under it). A program with a window has none there; a tool, a converter, a
    server's job runs as on a computer.
  - **The Retro Player** (`retrokit play app.wasm`, `nimble player`, and a release of its own on
    every system and on phones): runs a retro app built for it (`retrokit web app.nim --player`)
    in its window, sandboxed -- its folder read-only at `/app`, a home of its own, the kit's fonts
    from the Player's --, on wasm3, an interpreter of WebAssembly carried in the Player (MIT).
- **The web, faster**: a frame goes to the canvas with its colors put in the browser's order by
  the WebAssembly (`retro_rgba`), not by JavaScript a pixel at a time; a video's and a camera's
  pictures come by WebCodecs where the browser has it (`VideoFrame.copyTo`), not through a
  canvas. **Less memory**: a page starts with 16 MB, grown as the app asks (32 before).
  **Smaller**: the function names left out of `app.wasm` (`--debug` keeps them); `wasm-opt`
  used when it is on the computer; `--size-report` says what takes the room, by module.
  **Safer**: a Content Security Policy in the page -- its own scripts alone, no inline script, no
  plugin; `--no-csp` for a page with scripts of its own in its HTML --; every script and every
  `.wasm` with its hash (Subresource Integrity), a copy changed on the way refused; a web view's
  frame sandboxed; a browser without WebAssembly gets a message, not a blank page.
- Tests: `test_glue` (the marks, a post from another thread, `glueCall` on a desktop,
  `retrokit package new`, an app importing three packages, the packages' designer modules,
  `dial` drawn), `test_player` (an app built for the Player run in it: drawn, clicked, typed
  into, its files in its home); `tests/web/run.sh` checks a package's script in a real browser --
  called, its post heard, its element shown -- and the page's CSP and hashes.

## 0.95.0

- **FreeSans speaks Arabic -- RetroSans's**: my own sans Arabic, drawn to FreeSans's weight,
  heights and baseline, is in the kit's FreeSans now, in its four styles -- Latin and Arabic on
  one line, of one size and weight, shaped by the font's own tables (its joining, lam-alef, its
  marks where they go). **Suhar App is gone from the kit**: the built-in fonts are FreeSans,
  FreeSerif and FreeMono. Where the system's font can't be read -- a web page, the tests, the
  guide's pictures -- the text is FreeSans; a system's font without Arabic (Roboto, Segoe UI, a
  font of the user's) takes FreeSans's in the same style, and serif text keeps FreeSerif's.
  **Every app is 0.43 MB smaller** (its fonts 1.4 MB, where they were 1.8). Paragraphs
  (`style(read = true)`) and large numbers (`style(light = true)`) are in the UI's font: their
  cuts went with Suhar. `ufSuhar` and the `fSuhar` faces compile for one release as FreeSans; a
  look kept with Suhar App chosen opens in FreeSans, and so does `RETRO_FONT=suhar`.
- Tests: `test_sansarabic` (in place of `test_suhar`): FreeSans the default where the system's
  font isn't read, its Arabic in its four faces, joined, a look kept with Suhar App, and the
  Arabic and variable-font checks of before on fonts cut from FreeSans
  (`tools/gensanstestfonts.py`: a font of weights and optical sizes among them).
- **Gloss takes what the other newer looks have**, in its own shapes -- on the desktop, a phone
  and a tablet alike:
  - **The press**: a button a little smaller while pressed (96%), and a soft light where the
    finger or the pointer came down -- on its blue (a pressed button, the default one), on Gloss
    Dark's and Onyx's faces; on its light gray a faint shade (`pressShape`, `pressLight`).
  - **Its cards catch the pointer's light** along their rim, as Glass's do (`rimLight`).
  - **The wheel picker** takes the look's focus ring with the keys, as every control does.
  - **Dragging a list's row**: the row lifted as a card a little wider than it, over a dashed
    outline where it will land, the rows making way -- its grip stays the three lines of its
    time. The board's (`kanbanBoard`) cards are rounded, standing on their lane with shadows.
  - **Check boxes and radio buttons** tinted under the pointer.
  - Already its: the layered shadows, movement timed by what it is for, digits as wide, a
    picture's edge, the rounded tooltip, a form's checks, a row's Move menu.
- **Glass is the default look on Android and iOS** (Gloss before): as phones draw their controls
  now -- Apple's guidance has iOS 6's gradients for a brand an app chooses, not a current phone's
  default. Gloss is one choice away in Appearance; an app that sets `uiLook = lookGloss` keeps it.
- **A card catching the pointer's light, as today's glass does** (`rimLight`, Glass and Gloss): a
  faint glow on the card under the pointer, kept to its rounded shape, and its edge lit there,
  fading smoothly along the rim -- where it was an outline in the accent, lit in square steps.
  White on a dark card; on a light one the edge a little firmer and the glow a breath of the
  accent. Not with less movement asked.
- **The chosen card on a board** shows the focus as the newer looks' other controls do -- a ring
  outside it while the keys move, not the 3.1 look's dotted line inside --, in Glass, Gloss and
  Harmony.
- **The desktop audit runs in every look**: each probe in Classic, Glass, Gloss and Harmony
  (the program runs itself once a look), the focus ring in Gloss Dark and Onyx too -- 73 probes,
  no findings (`tests/audit_desktop.nim`, docs/desktop-audit.md).
- **A press's light stays inside the control**: it was clipped to a square, and past a
  capsule's rounded end it lit the window -- in Glass too.
- The guide shows `codeInput`, `dropZone`, the form's checks and the newer looks' feel in Gloss.
- **The Apple audit** (docs/apple-audit.md): the kit against Apple's Human Interface Guidelines,
  lens by lens, with the numbers measured -- and what it changed, for every system:
  - **The text's size as the system's**: iOS's text size read (`contentSizeScale`: its body text's
    size, 17 at the standard one), and on every system that has the setting followed as it
    changes, smaller sizes too.
  - **Secondary words that read**: a detail, a date, a count, a hint, a chart's axis, a menu's
    shortcut in `secondaryText()` -- 4.5 to 1 on the window and the fields in every scheme, where
    the grayed color gave 2.4 to 4.5 --; green words in `goodInk()`; the accent's words on a
    navigation bar or a tab bar readable on dark schemes; Glass Light's links darker (5.0 to 1).
  - **Small words never under the least that reads**: 10 points on a desktop, 11 with a finger
    (`smallText`) -- a tab bar's labels, badges, a chart's small figures.
  - **More contrast** (`moreContrast`): the look's own colors firmer -- secondary words at 7 to 1,
    stronger hairlines, an edge round every surface. A Mac's Increase Contrast and iOS's Darker
    Colors give it, the look kept, where they gave Windows' High Contrast colors; a choice in
    Appearance on every system.
  - **A Mac app's menu**: its About first in the app's menu, its Options, Settings or Preferences
    as "Settings…" with Command-comma, File's Exit left to the app menu's Quit -- nothing to change
    in the app (`macRoleOf`).
  - **The Mac's keys in text** (`macTextKeys`): Command with the arrows the line's and the text's
    ends, Option a word, Control+A and Control+E -- Command+Left moved a word before.
  - **Dark on a Mac**: the colors follow its Light and Dark appearance by default (`systemColors`).
  - **A list's row 20 pixels high on a desktop** (18 before): the least target for a pointer.
  - **A page's Back by a flick** from its left edge, not only past a third of its width.
- **The text starts at the system's size, everywhere** -- as iOS's apps do: as big as the
  system's own apps' text at the size the person chose. iOS's body (17 points), Android's 16 sp
  (its larger sizes growing less, as Android's own text does), a Mac's 13 points, GNOME's
  interface font (11 points, times its Text scaling), KDE's, Xfce's and MATE's (10), Windows' 9
  points times its Text size. The controls grow with it. In Appearance it reads System;
  A- and A+ make it smaller or larger from there and A brings it back -- and that step
  is what the app keeps, so when the system's size changes the text follows, still that much
  larger or smaller (`systemText`). A size chosen in 0.94 stays, unless it was the old default.
  Tests and the guide's pictures stay at 100 %.
- **The Android audit** (docs/android-audit.md): the kit against Google's Android skills and
  Android 16:
  - **APKs made for Android 16** (`--target-sdk` 36 by default): Google Play takes nothing older
    for new apps and updates since August 31.
  - **Back as Android 16 sends it**: not as a key any more, but to the app's Back listener -- the
    kit's activity has one and gives the app Back as it always came; a web page's window and a
    video's full screen too. Nothing to change in an app; Android 13 to 15 send the key as before.
  - **No app can drive yours**: an APK made without `--debuggable` takes only its look's
    `RETRO_` settings from its start -- another app could start one with `RETRO_DRIVE` and press
    its buttons, or give it a script or a command. Build with `--debuggable` to drive it.
  - **A notification's buttons and the widget's** carry the app's own key: another app starting
    yours with an action in its intent no longer presses one.
  - **A camera's cutout** kept clear: a phone on its side lays the app under it since Android 15.
  - **The mouse's pointer** on Android -- a text cursor over text, a hand over links, the sizing
    arrows on edges --, with a mouse or a touchpad on a tablet, in DeX, in a desktop window.
  - uirelays' own Android activity has Back, the cutout and the pointer too.
- **Fixed**:
  - **A program ending while a job ran could crash** as it closed: the job queue was let go
    under a worker still taking from it, or a download started libcurl as the program's own
    libraries closed (Retro Music's test, now and then). The queue lives as long as the
    program; once it ends no job starts, and those running get two seconds to finish.
  - **A GIMP brush with a damaged header** crashed a 32-bit program (a web page's): its sizes are
    refused as they are on 64 bits.
  - **An animated WebP of a few hundred bytes** could ask for gigabytes and seconds: its frames,
    each the whole canvas and all held, are at most 512 MB in all.
  - **On 32 bits (a web page's)**: an LZMA stream's distance past 2 GB read outside its buffer; a
    Photoshop brush's bounds far apart, a Windows program's damaged sections and a TIFF's
    offset past 2 GB stopped the program. Each is refused as on 64 bits.
  - **A Photoshop file of a hundred bytes** could say a picture of millions of CMYK pixels and
    keep the reader busy for seconds: a merged picture its bytes cannot hold is refused.
  - **Retro Files' and the Control Gallery's soaks**: what the viewer holds of the file it shows
    -- a .tar.gz unpacked, a sheet, a model -- is counted as an open document, and a font chosen
    from the system's as the UI's font as the user's choice (`userFontBytes`), not as memory
    the app grew by: random clicks in Appearance picked a CJK font of tens of megabytes.
- **CI**:
  - **Retro Music is built with the release** for every system, and its APK in the emulator
    with the other apps on every push.
  - **The emulator runs Android 16 too**, and the live check presses Back there, as people do:
    it fails when Back never reaches the app.
  - The sanitizers' report of a test that failed shows where the memory went wrong, not the
    end of its shadow bytes; a speed check allows for their slowness.
  - What the fuzzers find is told in the log -- the Defect, the sanitizer's report, the input
    too slow -- as is where a 32-bit replay stopped.
  - **Twelve tests CI never ran** -- 0.89's to 0.94's, the glass, an app's own drawing, the
    Apple and Android audits', Gloss's feel, the system's text size -- are in its list now, and
    a test left out of it fails the run.
- Retro Music 2.2.4 (no crash as it closes during a download, Glass on phones, Back on
  Android 16, FreeSans's Arabic), the Gallery 0.95.0.

## 0.94.0

- **The desktop audit** (docs/desktop-audit.md): 32 scripted probes of the mouse, the keys, the
  menus, the windows in the app, the focus, the tooltips and the names a screen reader reads,
  in every look (`tests/audit_desktop.nim`), each finding with how to see it again; what could
  not be tested here said plainly. Its fixes:
  - **The focus goes to the neighbour** when the control the keys brought it to goes -- a row
    deleted, a button taken away --: to the one that took its place, else the one before it; no
    more lost. A grayed one keeps it (Tab goes on from its place), and with the mouse it stays
    where it was, so Space and Enter stay the app's.
  - **A button that is an icon alone is named** by its glyph for a screen reader -- the floppy
    "Save", the folder "Folder open" (`glyphName`, from `nerdIconNames`); a debug build writes
    each button it still can't name, once, with where it is. A tip or `accessName` still wins.
  - **Esc puts a tooltip away** (WCAG 1.4.13) -- the key is the tip's: the dialog under it stays
    --, until the pointer rests on another; **the keys show a tip** too: the control Tab brought
    the focus to shows its tooltip under it, as the mouse's would.
  - **Shapes that fit**: a list's, a grid's, a tree's and a menu's pill has its box's corners
    less the room round it (`pillRadius`), the curves side by side; the tooltip rounded with a
    soft shadow in the newer looks; `quantity` and the wheel picker take the look's focus ring,
    not one of their own.
- **What makes a look feel right** (the newer looks; the 3.1 look and Gloss keep their own):
  - **A press**: a control 96% of its size while pressed (`pressShape`), and a soft light where
    the finger or the pointer came down, a wave of it out to the edge on letting go on a dark or
    colored face (`pressLight`) -- the keys' press from the middle. None with less movement asked.
  - **Movement by what it is for** (`motionFor`): a press 140 ms, a state 200, a popover 260, a
    page 450 -- what goes leaving in two thirds of the time it came in; `MobileStyle.motion`
    scales them all.
  - **Shadows in layers** (`elevation`: a control, a card, a menu or a dialog): a thin, crisp
    ring where it touches, then a soft layer round it, as light falls -- stronger on a dark
    window, and costing about what one shadow did (docs/benchmarks.md). Glass's cards catch the
    pointer's light along their rim (`rimLight`).
  - **Digits as wide as each other** where a number changes as it is looked at -- the progress
    bar's percentage (in every look), `quantity`'s count -- so what is beside it doesn't shift
    (`drawTabular`, `tabularWidth`).
  - **A picture's edge**: a faint line just inside it, black on light and white on dark, so a
    pale photo doesn't run into a white page (`pictureEdge`; `pictureBox` and the file views'
    thumbnails have it).
- **A form's checks** (`inputField(check = ..., required = true)`): what is wrong said under the
  box once it is left, then at every change, gone as soon as it is right -- not while the first
  characters go in; a required box's label with a star, "Required" when left empty; the message
  said to a screen reader as it comes. `checkFields()` -- on Save -- shows every box's at once.
- **A list's row moved without dragging**: `editRow`'s menu -- a right click, a long press, the
  menu key -- has Move Up, Move Down, Move to Top and Move to Bottom.
- **The design check** (docs/hig.md, "Before you keep a choice") and **which chart for which
  question** (docs/hig.md, "Charts"); the skill has both.
- The tour (`tests/drive/run.sh`) finds a control a screen reader can't name on every page, and
  two tap targets closer than 8 design pixels on the phone's.
- Retro Music 2.2.3 (the press, the shadows, the focus), the Gallery 0.94.0.

## 0.93.0

- **The phone looks drawn with shadows, not lines** (Glass, Gloss, Harmony), every control: a
  surface has no line round it -- a soft shadow half a design pixel under it and, along its top
  inside, a line of light (a field's: a shadow, cut in; on a dark window a soft glow, and both
  softer there) -- `liftedFace`; its corners smoothed into its sides as drawing programs'
  "corner smoothing" does (`smoothShape`, `smoothCorners`'s squircle). A control is a capsule
  (`glassRadius`), a card's corners 18 design pixels (Harmony's 16); Gloss keeps the rounded
  rectangles and arcs of its time, Harmony stays flat -- no shadows -- with the new shapes.
- **A line of text in a capsule**: its text a third of its height in from the ends
  (`textInset`), a search box's magnifier as big as the line's letters in the middle of the
  capsule's round end (`capPad`), the hint where the text starts.
- **The focus ring outside a control, apart from it** (`focusHalo`): 2 design pixels away, 2
  wide, black on a light window and white on a dark one (Harmony and Gloss: the highlight),
  moving out to its place as the focus comes; a row's just inside its edge. The window's own
  ring (`focusRing`) is rounded in the phone looks and not drawn over a control's own.
- **Check boxes and radio buttons** as big as the line's letters in the phone looks
  (`checkSize()`), their edge a line that shows (3 to 1), their tick and dot coming in over a
  short movement (`checkBox(mark)`, `radioDisc(mark)`); their ring round the box.
- **Chips** chosen in a tint of the accent with a line of it and their words in it, dark enough
  to read (`readableAccent`); the others a hairline; one that can't be chosen a faint face.
- **A menu's lit item** a pill of the highlight with a soft glow (Glass).
- **`softRoundRect`**: a shadow in one shape, its edge fading over as many pixels as asked --
  `hollow`, only where it shows. Menus, dialogs, sheets, cards, the default button's glow and a
  lifted row use it where rings of outlines were: a menu's shadow draws in about half the time,
  a Glass button in two thirds (docs/benchmarks.md); a squircle's corners now take the fast way
  a circle's do.
- **`MobileStyle`, more of it yours**: `corner` and `cardCorner`, `smoothing`, `gap`, `shadow`
  and `edge`, `focusRing`, `focusGap` and `focusWidth`, `motion` (`motionMs()`, `lookGap()`).
- **The colors cross-fade** from one scheme to another -- the user's pick in the Appearance
  settings, the system going light or dark, an app's own `fadeToTheme(t)` -- over `themeFade` ms
  (220), as a phone's do (`mixTheme`, `themeFading()`); at once with less movement asked and in a
  headless window. `ui.theme` set by itself changes at once, as always.
- **`inputField`**: a text box with its label over it, an icon in its start, a caption under it
  (quieter words, still 4.5 to 1: `quietInk`) and an error in the caption's place, the box
  ringed in red; the label and caption start where the icon does; a password's eye to show what
  is typed.
- **`codeInput`**: a one-time code's boxes -- each typed fills the next, Backspace empties the
  last, a pasted code fills them all; digits only, and a phone's keyboard of digits.
- **`dropZone`**: a place to drop files -- a box of dashes, an arrow up in it, what to drop and a
  hint; solid, "Release to drop", while a drag is over it; the files dropped (from the system's
  file manager too), or `browse` when it is clicked. `dashedRoundFrame`.
- **Dragging**: a list or a page scrolls by itself while a drag nears its top or its foot (48
  design pixels in, faster nearer the edge: `edgeScroll`, `noteEdgeDrag`); what is dragged is a
  card lifted off the page in the phone looks, ringed in the highlight over a place that takes
  it; a place a drag is over a tint of the highlight with a ring (`dropHighlight`); where a row
  or a card will go between two others a line with a ring at its start (`dropLine`). A list's
  row moved by its grip (`editRow`): the newer looks' grip six dots, darker under the pointer;
  the row lifted, a dashed outline where it will land, the page scrolling under it. **Space
  picks a row up**, the arrows move it, Space or Enter drops it, Esc puts it back -- each step
  said to a screen reader ("Picked up Alpha, position 1 of 3."). A board's cards (`kanbanBoard`)
  rounded and drawn with shadows in the phone looks, the one dragged faded where it was.
- **What an AI agent may do** with a control, for the driver (`retroui/drive`, `retrokit mcp`)
  and an assistant in the app: `agentConfirm` -- one it must not use alone (delete, pay, send):
  its click, key or value waits for the person (`agentAllow`, the app's own question) or is
  refused, the change left to them --, `agentSecret` -- a value it may fill and never read (a
  password box is one) --, `agentHidden` -- a part it does not see; `agentAsks` for a part of
  the window. `byAgent()`: the change came from an agent. The MCP tools show them.
- Retro Music 2.2.2 (the new shapes and focus), the Gallery 0.93.0.

## 0.92.0

- **Arrows** (`retroui/arrowtool`), as the arrow plug-ins illustrators add to their drawing
  program: an arrow from where a drag begins to where it ends, its way straight, an arc (how far
  round, which side), a loop (rings along a bending line: how many, their size, width, height,
  lean and side; the line an arc or a hill), a step, a smooth step, an S, bent (its last part's
  length, its first at 45 degrees), an elbow, a zigzag or any line drawn by hand (`freeLine`);
  the last part pointing as the drag goes or as asked (`ArrowTip`). Its head at its end, its
  start or both, its size, length, width and angle, a gap before what it points at, its point at
  the end or past it, grown with the line's width or not (`headSize`); the line's width, taper
  (`ArrowProfile`: thin to full, full to thin, thin at both ends, in the middle, a brush's;
  turned round), ends, corners and dashes. `arrowShape` makes it an ordinary shape -- an open
  path stroked, its ends drawn by the renderer --; `arrowMeta` keeps what made it with its
  layer, and `arrowFromMeta` gives it back where the layer is now (moved, turned or scaled with
  it; its path changed by hand: an Any Line arrow along the path as it is, nothing lost); JSON
  both ways (`toJson`, `arrowSpecFrom`), ten presets (`arrowPresets`). A fuzz target of its own
  (`arrow`), as every reader has.
- **Four line ends more** for any shape's open line (`LineEnd`): Hollow Arrow (a triangle's
  outline as thick as the line), Ring, Half Arrow and Half Open Arrow (a barb on one side).
- **Retro Atelier 5.23**: the Arrow tool (in the Shape tools, after the Line tool) and the
  Arrows panel (Window > Arrows) -- the way it goes and the head as pictures, the settings of
  each way, where it points, the head, the line; presets saved, deleted, imported and exported
  (.rarrows); the current arrow changes as the panel does, and its two ends dragged with the
  tool send it the new way. Object > Smart Paths > Make Path an Arrow makes a line you drew an
  arrow along it. The tool's own pixel icon and its line twin (329 icons).
- **The glass look in the scheme's colors**: its cards, bars and groups take the color scheme's
  own (its field with a little of its window in it): a warm scheme's glass warm, a dark one's
  dark, where it was a cool white or a neutral dark whatever the scheme. Glass Light and Glass
  Dark keep the glass as it was made; `glassFromScheme = false` puts the old body back.
- **Fading edges** in the Glass, Gloss and Harmony looks: a page or a list that scrolls has what
  goes out of sight at its top and foot fade into what is under it, as HarmonyOS's lists do,
  instead of a line cutting it (`fadeScrolling`, `fadingEdges()`, `scrollFade` for a control of
  your own); the content kept to its own place, under a glass bar as before. "Fading edges" in
  the Appearance settings, kept with the look.
- **Harmony's chosen tab** shows where you are: the tab bar's and the side rail's chosen place a
  soft pill of the highlight, its icon and name in the highlight made dark enough to read on the
  bar -- 4.5 to 1 at least -- and its name bold (`flatChosen()`, `contrastOf`).
- **The system's font, by default**: an app's text in the font its system's apps use -- Segoe UI
  on Windows, the San Francisco font on macOS, the desktop's own on Linux (KDE's setting,
  GNOME's or MATE's, else fontconfig's sans-serif), Android's (Roboto, or its maker's: HarmonyOS
  Sans on a Huawei), the San Francisco files on iOS when it can read them --, its bold and
  italic too, and Suhar App for the letters it does not have (Arabic on most). On the web, and
  where none can be read, Suhar App as before. `ufSystem` ("System") among the fonts,
  `defaultUiFont`, `systemFontRead()`, `systemFontName()`, `systemFontFiles()`;
  `RETRO_FONT=system|suhar|sans|serif|mono` to try another. The Appearance settings list
  "System (its name)" first, then the built-in fonts, then any installed font (Another font >
  Installed..., `installedFonts()`) or one from a file; an app that chose its font keeps it.
  Tests and the guide's pictures never use the machine's font (`-d:retroNoSystemFont`,
  `systemFontOff`).
- **The image's view tells its tools the button went up** after a press on it
  (`PhotoEvent.released`): it never did -- so Retro Atelier's Tangent Arc tool never drew its
  arc, Lighting Effects' light, once dragged, jumped to the next press anywhere on the picture,
  and Puppet Warp and Perspective Warp did not draw a big layer where its pin was let go. Each
  works now.
- **Retro Atelier's Search** lists the tools again: the Assistant's list of commands left
  Search's index without them.
- Retro Atelier 5.23.0, Retro Music 2.2.1 (the glass, the fading edges and the tab bar), the
  Gallery 0.92.0.

## 0.91.0

- **Every reader under libFuzzer.** All 65 readers of what comes from outside the program --
  pictures and animations, raw and HDR files, color profiles, zlib and LZMA, Markdown, HTML and
  its styles, PDF, SVG, fonts and their CFF outlines, glTF, map tiles, feeds and lists of them,
  chapters, transcripts, board files, mail, a name server's answers, layered files (.psd and
  TIFF), brushes, swatches, color books, curves, levels, gradients, patterns, descriptors, type,
  raw presets, actions, styles, custom shapes, color tables, plug-ins, citations, an app's
  translations and its saved state, an asset library's catalog -- each a target of its own
  (`tests/fuzz/targets.nim`: `fuzzOne`), run coverage-guided under AddressSanitizer, UBSan and the
  leak check by `sh tests/fuzz/libfuzz.sh` (`nimble libfuzz`), one build for them all, the seeds
  made by the kit's own writers when it runs (`tests/fuzz/makeseeds.nim`); the font's target
  shapes Arabic and Latin text with it too. Every night on GitHub as well, four minutes a target
  in four groups. A slow input (slow-unit-...) is a finding like a crash.
- **What it found, fixed** -- each now refused with an error an app catches, and its input kept
  (`tests/data/fuzz`) and read again by `tests/test_v091.nim`:
  - layered files (.psd): one cut short in its header, an adjustment layer with no data, a
    pattern of a damaged size (it asked for gigabytes), and a descriptor ending mid-value --
    in a layered file, a gradient (.grd), an action (.atn) or a style (.asl) -- which kept the
    part it had read in memory;
  - a TIFF whose width times height overflowed even 64 bits; a DNG whose tag points past its
    end;
  - a font whose table, a glyph's place or a character map runs past the end of the file
    (what a font reads outside its file is now nothing: a glyph drawn empty); CFF outlines
    whose index runs past their table;
  - a color profile whose text is shorter than its own head;
  - brushes: an .abr cut short, and one of 180 bytes that asked for 557 MB (its depth damaged)
    -- what a brush holds is now checked against the file before its memory is taken; a GIMP
    brush whose size overflowed;
  - a pattern (.pat) whose name is longer than the file, whose palette or a channel is cut
    short, or whose size asked for gigabytes;
  - raw presets: a number too big for a develop setting, an .xmp list item never closed; a
    .cube table with a size and no number; an action (.atn) whose step is cut short;
  - a JPEG XL file of 90 bytes that kept its reader busy for four seconds (an ICC profile said
    to be 268 million bytes long: 16 MB at most now).
- **In 32 bits (and WebAssembly):** the inputs the fuzzer kept, read again by the readers built
  as a 32-bit program, crashed thirteen readers that the 64-bit run had passed: there a 32-bit
  number with its top bit set is below 0, and two damaged sizes added overflow. The layered-file,
  font, raw and color profile readers now cap a place or a size they read (just past the file's
  end, or a gigabyte in 32 bits; a float's or a signed number's bits read apart, as they are),
  and brushes, color books, styles, custom shapes, Windows programs' resources, audio tags, map
  tiles and WebP check their sizes by taking away. `sh tests/fuzz/libfuzz.sh -32` reads a run's
  inputs so; the nightly run does after each group.
- **A damaged font:** a table that runs past the end of the file is dropped when the font can
  do without it (kerning, color, its names), and the font refused (`FontError`) when it cannot
  (its outlines, its map of characters, its sizes); a glyph whose place in `loca` -- or whose
  outline -- runs past its table is drawn empty; more advances than `hmtx` holds, those it
  holds. Fonts and layered files cut at every eighth of their length are read or refused in
  the test, never a crash.
- **A document's count:** a document copied over another (`a[] = b[]`) was counted twice in
  `docsAlive`, so a soak's memory log saw one alive that was not; its tally now lets go of the
  one it replaces.
- **A sign-in let go too early:** an `OAuthFlow` no sign-in had made (`new(OAuthFlow)`, or one
  zeroed as a moved one is) cancelled the sign-in in the first slot when it was freed. An
  empty one now holds no slot (`tests/test_oauth.nim`).
- Nim 2.4's leak when a `ref object`'s field, or a tuple's, is a call that raises written up for Nim
  (`docs/nim-bugs.md` 9); the kit reads into a `let` first. AGENTS.md and the retroui skill say
  how a reader refuses, when a new one gets its fuzz target, and how a `=copy` lets go.
- The designer knows `flatInk` (its registry made again).
- Retro Atelier 5.22.1, Retro Mail 1.6.1, the Gallery 0.91.0.

## 0.90.0

- **The Harmony look** (`lookHarmony`; `HarmonyLight`, `HarmonyDark`): flat and quick. Every face
  one plain color -- no outline, light, shine or shadow, nothing blurred: buttons gray pills
  with their labels in the highlight (the default one the highlight), fields and tracks a veil
  of the text's color over what is under them (`flatVeil`), white cards on a light gray window
  and a shade grayer on another card (`flatCard`), labels in the highlight (`flatInk`), a switch, a check box and a radio button the
  highlight when on and a ring when off, a chosen row a pale wash of the highlight, a page's bar
  the window's own color with Back an arrow and the title after it, the tab bar and the
  navigation rail their chosen place in the highlight (a tablet's tab bar the icon beside its
  name), menus and dialogs round cards with a hairline round them. The same sizes as Glass and
  Gloss; `flatLook()` tells it apart; any scheme's colors. Picked in the Appearance settings
  ("Harmony (flat)"), `setLook(lookHarmony)`, `RETRO_LOOK=harmony`; the Gallery's look picker
  has it.
- **Rounded shapes drawn quicker, in every look**: a corner's coverage is measured only near
  its circle -- the pixels well inside or outside it are known --, for fills, frames and
  shapes as narrow as their corners; the same pixels as before. A window of controls redrawn:
  Glass 2.8 to 2.6 ms (dark 3.0 to 2.6, solid 2.9 to 2.4), Gloss 2.6 to 2.4 ms; Harmony 1.8 ms,
  the 3.1 look 1.6 ms (docs/benchmarks.md).
- **The photographers' plug-ins, built in** (`retroui/photolooks`):
  - control points (`controlPoints`): a point put on the photo changes the brightness, the
    contrast, the saturation and the warmth of the colors like the one under it, near it -- a
    face, the sky -- with no mask to paint;
  - the looks (`lookFn`): Detail Extractor, Tonal Contrast, Pro Contrast, Glamour Glow, Darken and
    Lighten Center, a graduated filter, a polarizer, the Orton glow, day for night; put one over
    another and kept as a recipe (`Recipe`, `recipeFn`, `recipeText`, `parseRecipe`, five that
    come with it);
  - black and white as the darkroom made it (`blackAndWhiteStudio`): a lens filter's color,
    structure, grain by tone, sepia, selenium, cool or split toning, burned edges;
  - film (`halation`, `lightLeak`, `filmDust`, `filmBorder`);
  - luminosity masks (`luminosityMaskOf`): Lights, Darks and Midtones 1 to 5, the eleven zones.
  What a filter places -- a center, a light, a frame -- it places in an area (`areaIn`), the same
  in a dialog's preview of a piece of it as on the whole.
- **Render, projections, effects** (`retroui/photorender`): an anamorphic flare, light rays,
  bokeh with its iris's shape and the cat's eye, a dirty lens, chromatic aberration; a little
  planet and a rabbit hole, a fisheye made flat, a panorama made a cube's faces, Droste's spiral,
  water reflecting; a planet, a starfield and its nebula, fractals, a page curl, noise textures
  (`perlin`, `fbm`, `worley`), a seamless tile; pixel sorting, low poly, comic ink, red-cyan 3D,
  ASCII art; on a layer's shape -- type, a logo -- polished chrome, glass, fire, icicles, fur,
  water drops, a motion trail, melting, shattering, burnt edges, crumpled paper (on a Smart
  Object they stay changeable, as its smart filters).
- **Path tools** (`retroui/vectorplus`): an open end carried on until it meets a path
  (`extendToMeet`), a piece cut away between the paths crossing it (`trimBetween`), a point taken
  out with the curve kept (`removePointKeepShape`), an arc on from an end (`tangentArcTo`), the
  circle through three points (`circleThrough`); a shape slid until it touches another
  (`slideUntilTouching`, exact); circles packed in a shape (`packCircles`) and a shape's copies
  in them (`copiesInCircles`); a shape's colors adjusted as a photo's (`adjustShapeColors`,
  `colorThrough`), a picture as a vector halftone (`vectorHalftone`); a texture live on a fill
  (`textureFx`, `texturePattern`); a hand-drawn line steadied (`steadyStroke`).
  `retroui/geopatterns`: ten-pointed and twelve-pointed stars, and the girih's rosettes.
- **Layout**: a calendar (`retroui/calendarmaker`): a month's grid, Gregorian or Hijri, in
  English or Arabic, the other calendar's dates small in each day, laid on a page as a few
  layers that stay editable; citations and a bibliography (`retroui/citations`): BibTeX and RIS
  read, cited in APA, MLA, Chicago, Harvard or IEEE, the titles in italics; a book as a
  flipbook (`retroui/flipbook`): a web page whose pages turn, by arrows, clicks, swipes and keys,
  one at a time on a phone, the other way for an Arabic book (`writeFlipbook`; a page at a time, the
  window answering, `writeFlipbookPage` and `finishFlipbook`).
- **Plug-ins and the presets of other programs**:
  - photo filter plug-ins (.8bf, `retroui/pshost`): found and named on every system (their PiPL,
    read by `retroui/peres` from the Windows file), run on Windows with their own dialog and
    preview -- their settings kept for the next run;
  - Filter Factory's plug-ins (.8bf) and files (.afs, .pff) read on every system and run as the
    kit's own (`readFactoryFile`, `readParm`, `readAfs`; `loadPlugins` takes them);
  - G'MIC's filters when `gmic` is installed (`retroui/gmicbridge`: `gmicFilters`, `runGmic`,
    `gmicFn`);
  - `retroui/otherpresets`: a raw developer's presets (.xmp) as `Develop` settings and adjustment
    layers (the tone curve, the colors one by one, split toning, color grading); actions (.atn);
    layer styles (.asl, `photofiles.layerStyleOf`); custom shapes (.csh); `photofx.parse3dl`
    reads .3dl color tables, and `colorLookup` takes them as .cube's;
  - `psd.readDescriptorAt` and `psd.readPatternsData` for files that keep descriptors and
    patterns one after another.
- **Retro Atelier 5.22**: Filter > Looks (the Looks Gallery, Control Points, the looks, Black &
  White Studio), Film, Light and Lens, Projections, Generate, Creative and Shape Effects; Select >
  Luminosity Masks; the Trim, Extend, Tangent Arc and Circle by 3 Points tools (four pixel icons
  of their own, with their line twins: `pxTrimTool`, `pxExtendTool`, `pxTangentArc`,
  `pxCircleThreePoints`); Layer > Smart
  Paths (slide until touching, fill with circles or copies, a vector halftone, a shape's colors,
  a live texture); the Delete Anchor Point tool keeps the curve (Alt: it does not); the Freeform
  Pen's Steady; Layout > Calendar, Citations, Export Flipbook; Plugins > Plug-in Manager (a
  folder of one's own, each plug-in on or off) and External Filters; Import Presets and Load
  Actions take .xmp, .atn, .asl, .csh, .3dl. A usability task does them through its window
  (`tests/drive/tasks/creative.txt`).
- The usability tasks (`tests/drive/tasks.nim`): `file`, `nofile` and `filehas` wait as long as
  `--timeout` says (5 seconds if not said) -- a flipbook written a page a frame.

## 0.89.0

- **Safer with what comes from outside**:
  - `openLink(url)` opens a link from a page, a message or a document only when it is safe
    (`linkIsSafe`): `http`, `https`, `mailto`, `tel`, `sms`, `geo`, `maps`, and the app's own
    schemes (`trustedSchemes`; `registerLinks` puts them there). A `javascript:`, a `file:`, a
    share (`\\server`, `//host`) or another program's scheme (`ms-msdt:`...) is refused --
    spaces and controls in front of it do not hide it. `htmlView` and `markdownView` open
    their links so, and the examples' messages, pages and notes do;
  - an archive's entry whose path leads out of the folder -- by `..`, or through a link already
    there -- is left out (`staysInside`; Retro Files' Extract says so);
  - the kit's temporary folders (thumbnails, prints, updates, the photo scratch, a page's
    picture) are `privateTempDir(name)`: a folder of the user's alone, 0700, and one someone
    else made first, or a link in its place, is passed by;
  - on Windows a scheme registered for an app is only letters, digits, `+`, `-` and `.`;
  - a connection that cannot be made says why from IPv4 ("connection refused"), not IPv6's
    "address family not supported" on a machine without it -- which a socket made outside the
    attempt also raised for every name, ending the attempt.
- **Less memory when short of it**: short of memory, or in the background (a hidden tab on the
  web too), the GPU's textures of pictures, its blurs' and the kept frame are given back with
  the CPU's caches (`dropDrawingCaches`); they are made again when next drawn.
- **The API kept**: `tools/apicheck.py` lists what the kit exports in `docs/api.txt` (every
  module the docs name: procs with their parameters, types with their fields or values,
  constants, variables) and names what an app of the last release would miss -- run before
  each release (docs/stability.md). 0.88's whole API is there in 0.89.
- **Used as a person uses them**: `tests/drive/tasks.sh` does what one comes to Retro Files,
  Retro DNS, Retro Music, Retro Mail and Retro Atelier to do, through their windows, and checks
  it was done -- a folder made and a file copied, renamed, deleted and taken back; a server
  found, added and still there after a restart; songs found, played and played faster; an
  account added against a stand-in server, a message read, one written and sent; a picture
  painted, blurred, taken back and saved (the Linux job runs it). The tour of every tab and
  menu takes these five apps too. What they found is fixed:
  - **the driver**: a modal dialog's control is found before one of the same name behind it;
    after a shortcut its Ctrl, Shift or Alt is let go (a click after Ctrl+V was a Ctrl+click);
    a control scrolled out of its pane's view is scrolled to before it is clicked; a new
    `drag` command (and `ui_drag` for an AI agent): pressed, moved a frame at a time, let go;
  - **screen readers**: a control drawn by hand with a `tooltip` is named by its first line,
    and every tooltip is its control's help; a label no longer names a tab strip, a menu or a
    dialog after it; `inputBox`'s box is named by its question; Retro Mail's message list is
    read a row each (who, the subject, when, unread), its wizard's service buttons are there
    at all, and its ports and security choices have names; Retro Music's player buttons and
    sliders, Retro Atelier's tools, color sliders, timeline frames, graphic styles and New
    dialog have names;
  - **Retro Mail 1.6**: Tab goes from the Subject to the message, not to the formatting
    buttons;
  - **Retro Music**: what changed in its last five seconds before it was closed -- a star, a
    playlist, the song playing -- was lost; it is written as it closes. Songs of the same title
    keep one order.
- **Retro Music 2.2**, after a study of OpenTune: On Repeat and Rediscover, lists made by
  themselves; Your Replay, the songs, artists and albums played most; the speed of your own
  songs (half as fast to twice, the pitch kept); the sleep timer fades the sound over its last
  minute; it opens on the song it played, paused where it was; the lyrics: a tap on a line
  plays from it, sooner or later for a song, smaller or larger; Settings > Your Library keeps
  your plays, stars and playlists in a file and brings them in on another device.
- **After a study of miuix**: `navRail` -- a tablet's places down its side, an icon and its
  name each, the chosen one on a capsule, a count or a dot on one --; and smooth corners: a
  rounded rectangle's corners as a squircle's continuous curve (`smooth`, or `smoothCorners`
  for all of them) on `roundRect`, `roundRectShaded`, `roundFrame` and `patchRoundRect`, the
  CPU's and the GPU's.
- **Stable under the sanitizers, and the CI's other failures**: the window's place was
  written, as the app ended, from strings already freed (an exit proc that ran after the
  globals' destructors); `tagPicker(enabled = false)` grays its tags -- the Gallery's did
  nothing with no file chosen, and the CI's tour said so; checks of speed allow for the
  sanitizers' slowness; worker threads alive at the end are not leaks; the test runner keeps
  a failed test's log when its second run passes.

## 0.88.0

- **Retro Files 3.9**, and what it needed in the kit (after a study of rustyfiles):
  - many small files copied at once, on worker threads (`FileJob.parallel`, on by default; not
    with `verify`) -- 3000 small files in half the time with two cores, sooner with more;
  - a copy or a move kept in a journal while it runs (`journal`): cut short -- the app closed or
    killed, the device off -- it is in `interruptedJobs()` the next time, and `resumeJob` goes
    on with it: a file already there whole is left, one half copied is copied again, a source
    already moved is passed by; `forgetJob` lets it go. Retro Files asks as it starts: Go On or
    Forget It;
  - a copy keeps the files' colour tags (`copyFileTags`); a copy read back to check it reads
    from the disk on Linux and Android, not from the system's memory of what was written;
  - the Details view in groups that fold -- by kind, date, size or tag (`setGroups`,
    `FileGroups`; `foldAllGroups`, Ctrl+Shift+G in Retro Files) --, and a column of the app's
    own (`extraTitle`, `extra`, `extraWidth`: Retro Files' Git status);
  - Quick Look with the app's own viewer (`quickLook(m, open, viewer = ...)`): Retro Files plays
    videos and sounds in it and shows a PDF's pages;
  - files renamed by a pattern: `changeAll(pattern, s, change)` (`$1`: a group found), and
    `batchNames(change = ...)` for a name made by the app;
  - in Retro Files: File > Sessions (the open tabs kept by a name, to come back to), View > Group
    By, View > Git Status (and the branch in the status bar), each folder keeping its own view
    when asked (Folder Options), Rename's "Find is a pattern".
- **The glass material of a tall pane in strips**: a card as tall as a long list (Retro Music's
  pages in the Glass look) was made whole each time it was shown -- half a second here, more on
  a tablet, so going between two pages stuttered. Now it is made in strips, only those seen,
  a few each frame; going between them takes a couple of milliseconds.
- **The dial, the bar of classes and the tag in the Glass look**: `gauge` with bands draws its
  bands as round-ended arcs apart, the value's lit and a knob on the arc, the number in light
  numerals inside it; `rangeBar`'s cells are rounded and tinted, the value's in its own colour;
  `pill` is a capsule (Gloss too).
- **BMI Studio 2.0**, made again with the kit's styling and nothing drawn by hand: the Glass
  look, light or dark as the system is, on cards of the glass material that glow in the colour
  of the result's class; the units a segmented choice, the numbers in large light digits,
  Calculate BMI a capsule of the app's own `ControlStyle`; two cards side by side on a desktop
  and a tablet, one column and a phone's bar on a phone. docs/customizing.md goes through it.
- **A new colour scheme, Sage** (37 now): sage-green faces on a pale window, a honey-oak
  highlight; its text reads 4.5 to 1 or more everywhere.
- **Retro Atelier 5.20, its filters as Photoshop's**: Gaussian Blur, Unsharp Mask and High
  Pass to a radius of 1000; Median and Dust & Scratches to 100; Maximum and Minimum to 500, as
  quick at 500 as at 1 (three comparisons a pixel); Mosaic's cells to 200; Emboss's height to
  100; Mezzotint's ten patterns (`mezzotintType`, `MezzotintTypes`); Diffuse's Anisotropic;
  Wind's Stagger.
- **Fixed**: the Control Gallery stopped on Forms & Code > Pictures on a phone or a tablet with
  many cores. A turned picture (`drawBitmapTurned`, `drawBitmapRound`) drawn by the CPU, where
  the frame's bands are drawn on several threads at once, counted its picture's references from
  each of them together; a count could be lost and the picture let go of while still shown.

## 0.87.0

- **The glass on every control**: in the Glass look a tree has no dotted lines -- a chevron that
  turns down when a branch opens, the folder and the page as glyphs, the chosen row a pill of the
  highlight across it --; a grid's header is a light band with short hairlines between its titles,
  its rows have no lines down them, the chosen one a pill; the date box shows the calendar's glyph;
  the menu bar and the tool and status bars are glass lit from above, a hairline at their edge.
- **The white glass made white**: the light material is a clean, cool white (0.86's was a warm
  gray that read as beige on the light blue page), a white rim inside a faint dark hairline so a
  white pane has an edge, less of the dimmed page through sheets and alerts, almost no grain.
  `GlassRecipe.edge` is the hairline.
- **Pop-ups on a phone, in Glass and Gloss**: a menu's rows are 44 high, as wide as a thumb wants
  (250), the usual command's icon at the end, Delete in red, a band between groups, pressed a
  tint; a toast is a pane of the glass material across the top, pushed up to go away.
- **The Matte look is gone**: `lookMatte`, `MatteLight`, `MatteDark` and `matteLook()` are
  Glass's, deprecated; a look or a scheme kept as Matte comes back as Glass. The schemes kept by
  name too (`keptScheme`): those after Matte's keep theirs for the user.
- **Three new colour schemes**, at the end of `builtinThemes` (36 now): **Cheddar** -- cheddar
  faces on cream, an iron-ore red to choose with, a pine-green accent --, **Twilight** -- dark,
  violet carmine with a meadow teal -- and **Tangerine** -- tangerine faces, sailor-blue text and
  highlight. Each one's text reads 4.5 to 1 or more on its window, fields, buttons and highlight.
- **The system, more of it, the same way everywhere** (`canX()`, `askX()` where the user allows
  it, then the call):
  - `retroui/hardware`: the torch (`setTorch`: Android, iOS), the screen's brightness (Android,
    iOS, Windows laptops, Linux backlights), the volume (Android, iOS, macOS, Windows, Linux),
    NFC and Bluetooth (`nfcState`, `bluetoothState`; iOS once the user allowed it), the sensors
    (`startSensor`, `sensor`: light, nearness, pressure, the compass, steps, temperature on
    Android; pressure, steps, the compass and nearness on iOS), the screen on and locked
    (`screenOn`, `screenLocked`), saving power (`powerSaving`);
  - `retroui/shell`: the kinds of file the app opens (`registerFileTypes`: Linux, Windows), the
    files it was opened with (`openedFiles`, the Finder's too), recent files (`addRecentFile`,
    `recentFiles`: the app's own list and the system's), a menu on its icon in the Dock, the
    launcher or Windows' taskbar (`setDockMenu`, `dockMenuPicked`: the jump list's tasks), the
    power it runs on (`onBattery`, `powerChanged`);
  - `retroui/personal`: the user's contacts, calendar and photos, each once they allow it
    (`contacts`, `calendarEvents`, `addCalendarEvent`, `photos`, `photoPicture`: Android, iOS,
    macOS; on Linux and Windows the contacts and events the desktop's apps keep -- GNOME's,
    Thunderbird's, Windows Contacts' --, repeating events too, a new one opened in the calendar
    app, the photos from the Pictures folder); `retroapk` adds the permissions and retroios the
    reasons by themselves;
  - filled in: notifications and the badge on iOS, the dock's count on Linux, the place on
    Windows and on Linux with GeoClue, the battery on macOS, Windows 10 and 11's share sheet
    (`share`: text, a link, files).
- **For an app that draws much of itself** (from Now Playing 2.0):
  - a picture on a button (`buttonAt`, `button`) takes the button style, the picture in its
    ink -- a shade lighter under the pointer, deeper held;
  - `onMaterial(player.tint)` takes any color (its parameter named `accent` clashed with the
    theme's field);
  - `setFloatingWindow(false, toFront = false)`, `hideFloating()`, `showFloating()`: the
    floating window gone for now, the app running on behind the others;
  - `screenOn()`, and no frames by the clock while the screen is dark or the floating window
    hidden (`framesHeld`);
  - `ui.dt`: seconds since the last frame;
  - `drawBitmapRound(b, cx, cy, r, angle)`: a picture cut into a disc, made once, turned;
  - `marqueeText(r, text)` and `marquee(text)`: a line that glides when it doesn't fit;
  - the other apps' sessions: their volume (`setSessionVolume`), the app's icon
    (`sessionAppIcon`), their own buttons' icons (`sessionActionIcon`), the app opened
    (`openSessionApp`), their speed and when they were read (`sessionPositionNow`), and their
    picture from an address or the notification's when they give none;
  - glass in a clear floating window, said plainly: the other apps show through a pane, tinted,
    not blurred -- and on Android 12 and later, blurred by the system (`setFloatingBlur`,
    `floatingBlurred`: the window rounded as asked).
- **The floating window on the GPU** (from Now Playing 2.0.3):
  - its picture moving to the floating window's own surface lost the GPU for good (the CPU drew
    from then on, a frame in 120 ms on a tablet): the GPU is started again on the new surface;
  - drawn by the GPU it was black where nothing was drawn: the kept frame went to the screen
    without its alpha;
  - only the part the window shows is drawn and put on the screen, not all of its picture
    (`frameShown`);
  - drawn by the CPU, a clear window is one pass with its real alpha and only the tiles that
    changed, as any frame (it was the whole picture twice, on black and on white): Now
    Playing's kind of frame in about 0.3 ms.
- **Faster, less memory**:
  - the glass material over one flat color -- a plain page, nothing in a clear window -- is not
    blurred: made once and only drawn, its tiles left alone; Now Playing's kind of frame from
    about 2.4 ms to 1 ms;
  - turned pictures draw only where the picture is, stepped along each row; `smooth = false`
    takes the nearest pixel (a picture in motion);
  - the material's panes kept within a share of the device's memory, let go of when it runs short.
- **Retro Atelier**: a curve dragged by itself with the Direct Selection tool bends it so the
  place grabbed follows the pointer, its ends staying; a smooth point's other handle stays on its
  line at its own length (Alt: a corner; Shift: steps of 45 degrees); every shape's fill and
  stroke -- the options bar, Properties, the Appearance panel -- takes a gradient with its color
  stops, each with its opacity, its kind and angle, from a gradient well. The Width tool on the
  canvas as the illustration programs': each width point a diamond on the path with a handle at
  each edge of the stroke -- a handle pulled widens both sides, Alt only its own (a width that
  leans: `WidthPoint.bias`) --, the diamond dragged along the path, where a new one would go shown
  under the pointer, a double click Width Point Edit (its two sides, the total, the points either
  side with it). Where a color is picked a gradient can be too: the Layer Style's Stroke and
  glows (Fill Type: Gradient; the stroke Linear to Shape Burst), the Gradient Overlay's stops
  with their opacity, and the letters of type (`CharStyle.fill`).
- **Retro Files 3.8, what rustyfiles does well, in the kit**:
  - **Quick Look** (`quickLook`, `quickLookKey`): Space shows the current file large over the
    window, Left and Right go through the folder with it open, the selection following;
  - **colour tags**, the Finder's seven (`FileTag`, `fileTags`, `setFileTags`, `toggleFileTag`,
    `taggedFiles`, `tagColor`): kept with the file where the system keeps tags -- Linux's
    `user.xdg.tags` (Dolphin's), the Finder's `_kMDItemUserTags` (`bplistOf`, `bplistStrings`)
    -- and in the kit's own list, all Windows and the phones have; a listing reads them
    (`FileItem.tags`), the file list draws them as dots after a name and at an icon's corner
    (`grid`'s `badges`, `badgeDots`), `tagPicker` picks them, `tagItems` tags the selection, a
    rename or a move takes them along;
  - **checksums** (`retroui/digest`): CRC-32, MD5, SHA-1, SHA-256 and SHA-512, several in one
    reading of a file on a thread of its own (`newFileHashJob`; a piece a frame on the web),
    `hashHex`, `fileHash`, and `sameHash` / `hashKindsOf` for one pasted from a download page;
    Properties has them, with a box to compare, and the tags;
  - a copy **read back** to check it (`FileJob.verify`: each file's CRC-32 as it was read and as
    it reads back; one that differs is removed and said);
  - names **found as people type them** (`retroui/textfold`: `foldedText`, `foldedHas`): case,
    Latin accents -- written as one letter or a letter and its accent, as macOS keeps names --,
    the Turkish ş and ı, ß, Ł, and Arabic with or without its harakat, hamza's seats, ى and ة;
    the file list's filter and search take it;
  - a typed path made whole (`typedPath`): `~`, `$NAME`, `${NAME}` and Windows' `%NAME%`;
  - Retro Files: File > Quick Look, Tags, Reopen Closed Tab (Ctrl+Shift+T); Go > Tagged; Copy as
    Path on Ctrl+Shift+C; Folder Sizes as a map of rectangles (a click opens a folder); Folder
    Options > Work > Check each copy.
- **The canvas, from Qt's Canvas Painter** (`retroui/canvas2d`): `drawBoxShadow` (a card's soft
  shadow drawn at once, no pixels blurred), `createBoxGradient` (a rounded rectangle's soft edge),
  `circle` and `ellipseRect` in a path, and `newPath2D(d)` / `addSvgPath` taking SVG path data
  as the browser's `new Path2D(d)` does.
- **Fixed**:
  - on the kit's web page (and any app made a web page) a finger's drag didn't scroll -- only a
    mouse's wheel did: the page now tells the kit its screen takes fingers, so a drag scrolls and
    a long press is a right click, as in a phone's app;
  - the GPU's frosted panels took a wrong alpha at their rounded corners;
  - an APK with the Gallery didn't build (`retroui/floating` read the clock without importing it);
  - an app that keeps its state (`keepState`) wrote it after the program's variables were freed
    as it ended -- a crash on some systems; it is written as the frame loop ends (`endHooks`);
  - the macOS live check kept the menus in the Mac's menu bar, so every frame differed from the
    reference;
  - two compiler warnings (an unused import in `retroui/device` and `retroui/mediasession`).
- **The Gallery**: the System tab has the hardware, the desktop's shell and the user's own data;
  the Pictures page a round picture turning and a marquee.
- Retro Files 3.8.0, Retro Music 2.1.8, Retro Mail 1.5.8, Retro DNS 1.9.8, Retro Tasks 1.0.7, the
  Gallery 0.87.0.

## 0.86.0

- **The glass material**: `glassMaterial(r, radius, accent, show)` draws a pane of frosted glass
  that is mostly itself -- one flat body, a band of light along it from its lower left to its
  upper right, the accent glowing up from under its foot, a fine grain fixed to each pixel (no
  shimmer), a hairline rim lit at its upper left and lower right, squircle corners. `show`:
  `gsClear` (a quarter to a third of what is behind, hardly blurred), `gsFrosted` (about half,
  blurred), `gsSolid`. On a light page it is milky with a soft shadow under it. Its numbers are
  `glassRecipeDark` and `glassRecipeLight` (`GlassRecipe`), yours to change. Its still parts are
  one picture per size and accent, made once.
  - `materialCard(accent): ...` a card of it in the layout; `onMaterial(accent): ...` the
    controls on a pane of your own: in the Glass look their tracks and faces see-through, what
    is chosen or on in the accent (segmented, toggle, slider, the default button).
  - `materialValue("21.8", "km/h")`: large light numerals and a muted unit; `materialLabel("Avg.
    speed:", "30 km/h")`: small capitals of the monospaced font, muted, the value after it.
  - With the glass effect, the Glass look's cards, groups, sheets, menus, the floating tab bar
    and the lists' lifted rows are made of it (its knobs and small buttons stay lens glass).
  - `backdropBlur(..., squircle = true)`: a blur with squircle corners.
- **Suhar App Light**: Suhar App's light cut, for large numbers (`style(light = true)`), made
  from Suhar's variable font (`tools/gensuharlight.py`). 110 KB, unpacked when first used.
- **Control styles**: `ControlStyle` draws a kind of control your way -- its face (`Paint`: one
  color or shaded), under the pointer, held, chosen, its knob, its label's color and style, a
  line round it, its corners, a shadow. App-wide in `buttonStyle`, `segmentStyle`, `switchStyle`,
  `sliderStyle`; for a block with `styled(buttonStyle, pill): ...`.
- **A control of your own**: `control(id, r, role, label)` gives the pointer, a click or a tap,
  the keyboard's focus (Tab reaches it), Space and Enter (Enter its own while it has the focus,
  not the default button's), and a screen reader's node.
- **Eased values**: `easedTo(target, ms, curve)` and `easedToAt(id, ...)` go along a curve,
  asking for frames only while they move, at once with less movement asked; `movingAt(id)` says
  whether one is still on its way.
- **Canvases and pictures**:
  - a canvas's still layer: `ctx.layer("face", version, back): ...` is drawn once and put back
    one to one each frame;
  - `drawImage` of a picture one to one on whole pixels is copied straight in: 990 x 312 in
    1 ms (it took 11);
  - `drawBitmapTurned(b, cx, cy, w, h, angle, alpha)`: a picture turned and scaled, smooth, on
    the GPU where it draws the window;
  - `pictureOf(r, body)` / `offscreen(r): ...`: what kit controls and drawing would put in `r`,
    made into a picture instead of shown.
- **Windows that float and windows you see through** (`retroui/floating`):
  - `setTransparentWindow`: the window clear where the app draws nothing; the GPU keeps the
    frame's alpha, the CPU makes it. Android, Wayland, Windows (a layered window), macOS; X11
    with a compositor, asked before the window opens;
  - `setFloatingWindow`: on Android a window over the other apps ("Display over other apps":
    `canFloat`, `askToFloat`), the app's activity behind; on a desktop kept above the others
    without a frame (`setWindowAbove`). A press beside the app's controls drags it;
  - `setFloatingSize`: the floating window grows or shrinks without its picture: nothing shown
    stretched; `setFloatOnly`: the app is only a floating window;
  - `retroapk --overlay` (added by itself when the code floats), `--float-only` (an activity no
    one sees).
- **What the other apps play**: `mediaSessions()` -- each app's title, artist, album, where it
  is, whether it plays, its buttons; `pressSession`, `pressSessionAction`, `sessionArt`. Android
  (the user gives "Notification access": `canSeeSessions`, `askToSeeSessions`; `retroapk
  --media-sessions`, added by itself) and Linux (MPRIS).
- **A bare window**: `setBareWindow(true)` -- no title bar of the kit's, no padding, and
  `remainingH` the height truly left; at any time.
- **`setLook(look)`** switches the look and its colors together; `setLook(look, dark)` keeps them
  dark or light whatever the system says.
- **Fixed**:
  - a size the app sets in `ui.m` (`ui.m.pad = 0`) stays set when the window's size changes;
  - an app with its own frame loop that never calls `captionBar` gets no empty band for a title
    bar (Android);
  - `remainingH` is never more than the window has;
  - in a row, a `space` after a `spring` is kept at the row's end, and two springs round a
    label put it in the middle; `space(16, scaled = true)` counts in design pixels as `col` does;
  - saving a PNG (and anything compressed with `zlibCompressLevel` at level 4 or more) could, on
    rare pictures, write past the end of its buffer and crash the app.
- **The Gallery**: Forms & Code has five new pages -- Glass (the material, dark and light, four
  cards rebuilt in the kit's own words), Styles, Pictures, Bare window, Media.
- Retro Music 2.1.7, Retro Mail 1.5.7, Retro DNS 1.9.7, Retro Tasks 1.0.6, the Gallery 0.86.0.

## 0.85.0

- **The kit's site, made with the kit**: [foxoman.github.io/retroui](https://foxoman.github.io/retroui/)
  is now an app of its own (`examples/site.nim`) -- the read-me, the controls guide, the syntax,
  the guidelines, the tutorials, the examples, building, the numbers and what is new, read as
  they are in the repository: a window of 3.1 with menus, a tool bar, Back and Forward and a
  tree of the pages on a desktop; a phone's app with a tab bar and Back on a phone. A page's
  place is in the address -- a link to it can be shared, the browser's Back and Forward go
  through the pages read --, links out open in a tab of their own, the code a page names opens
  on GitHub. Its own words are under it for search engines and browsers without JavaScript;
  Retro Atelier and the Control Gallery stay beside it (`atelier/`, `gallery/`). `sh
  tools/site.sh` builds it as Pages has it.
- **For a site of your own** (`retrokit web`, `retroweb`): `--lazy-files` (the app's files kept
  for offline use only once read), `--html:FILE` (your HTML under the app: shown while it starts,
  read by search engines), `--head:FILE`; `pageLink`, `setPageLink` (the place after the
  address's "#": shared links, Back and Forward), `pageUrl` (the address of a file or an app
  beside the page). A page's service worker keeps to its own files: an app's page in a folder
  below another's has its own.
- **The controls guide in pages**: `docs/controls.md` was one page of half a megabyte, more
  than GitHub shows -- it is now the guide's start and contents, each part a page of
  `docs/guide/` (Getting started, Layout, Text, ... Looks), with Before and Next; links between
  the pages go to the right page and heading. `tools/docscheck.py` checks every link between the
  docs' pages, and its heading.
- **The docs for what is new**: [the syntax](docs/syntax.md) has the forms of 0.84 and 0.85, each
  a program with its picture -- a block that answers (`let answer = propertySheet(...):`), begin
  and end (`beginModalSheet` ... `endModalSheet`), three states (`CheckState`, `mixedOf`), a
  question as the window closes (`closeGuard(...) do () -> bool:`), every version kept (`PVec`)
  --, and all its pictures made again from the kit as it is now. The guidelines name what the
  kit now does by itself. The tutorials have an eighteenth lesson, [a desktop app by the
  guidelines](tutorials/18-guidelines/) (menus that say what they do, a property sheet, a check
  box of three states, Undo, "Save changes?"), and lesson 4's "Save changes?" is `closeGuard`.
- **One way to import**: every module the docs name can be imported together, with `import
  retroui`, without a name that two of them have (`tools/namescheck.py`, on CI too). The
  persistent collections are in `import retroui` again, their box named `PBox`; the names that
  were in two modules have names of their own -- in your code, write:
  - Retro Board (`retroui/board`): `ArrowEnd` (was `Terminal`), `boardUndoBudget` (`undoBudget`);
  - `retroui/files`: `FileJobState` (`JobState`);
  - `retroui/freehand`: `FreehandPoint` (`InkPoint`);
  - `retroui/geo`: `GeoPlace` (`Place`), `FeatureKind` (`GeoKind`);
  - `retroui/htmlcss`: `CssProp`, `CssTextAlign`, `CssDir`, `CssFlexJustify`, `CssFlexAlign`
    (`Prop`, `TextAlign`, `Dir`, `FlexJustify`, `FlexAlign`);
  - `retroui/htmllayout`: `LayoutDoc`, `LayoutPage` (`Doc`, `Page`);
  - `retroui/persist`: `PBox`, `pbox` (`Box`, `box`); a vector's items as a seq: `@v` (or
    `toSeq(v)` of std/sequtils) -- a `toSeq` of its own took sequtils' away from an app that
    reads an iterator into a seq (`toSeq(s.runes)`);
  - `retroui/photo`: `LayerEffect`, `StrokeCap`, `StrokeJoin` (`Effect`, `LineCap`, `LineJoin`).
- **Faster, and less memory**: a persistent vector's `add` four times faster (its versions share
  their last items' block; the newest adds to it in place) and its reads too -- as fast as
  thetos's --, no references counted on the way down a tree; a map's node keeps its keys beside
  their values, one block for both. The glyphs kept for the next frames have a budget in bytes
  as well as in number (`glyphCacheBudget`, 8 MB): text in many sizes no longer holds its
  memory. `tests/bench_glass.nim` measures the glass solid too; the numbers are in
  [docs/benchmarks.md](docs/benchmarks.md).
- **The controls' gaps**:
  - on a touch screen what a finger chose in a text box has a handle at each end, dragged to
    move that end; a double click held chooses by whole words as it is dragged;
  - a desktop app's window opens where the user left it, as big, and maximized if it was
    (`windowPlaceKept`: Windows, macOS, X11, SDL);
  - the system's high contrast brings the High Contrast colors -- white on black, or black on
    white in a light system -- from the start and as it changes, not kept as the user's
    (`followSystemContrast`, `contrastFollowed`; `RETRO_SYSTEM_CONTRAST` for a test);
  - Android's biometric sheet for `askUnlock` from Android 9 (the PIN beside the fingerprint
    from Android 10; the screen lock's page before, or with no fingerprint or face set up);
  - on Wayland a second copy's window comes forward with its launcher's token
    (`singleInstance`, `bringForward`, `activateApp`);
  - a swipe row in an edited list is edited as a table row is (`SwipeHit.deleted`);
  - a modal sheet's Done is gray until it may be pressed (`beginModalSheet(doneEnabled)`,
    `navBar(actionEnabled)`);
  - a Markdown page's headings have GitHub's anchors (a heading named again: "-1", "-2"), and
    `markdownJump` shows one of another page.
- **Fixed**: a double click held in a text box lost its word a frame later; a modal sheet's Done
  looked pressable while it wasn't; the pictures of the syntax and the tutorials no longer
  carry one program's look or open question into the next.
- **Apps**: Retro Music 2.1.6, Retro Mail 1.5.6, Retro DNS 1.9.6, Retro Tasks 1.0.5, the Gallery
  0.85.0; the kit's site.

## 0.84.0

- **The Retro UI Interface Guidelines** ([docs/hig.md](docs/hig.md)): how an app made with the
  kit looks and behaves on the desktop (Classic, with what Windows 95 added) and on the phone
  (Gloss), and the glass of both -- the window, the mouse and the keys, selection, menus, which
  control for what, dialogs, message boxes, property sheets, help, drag and drop, words and
  layout; the phone's app, touch, bars, lists, modal views, saving by itself, the device --,
  each rule with what the kit does by itself and the call the app makes, checklists for a
  desktop app and a phone app, and two apps that do all of it: Retro Report
  (`examples/higdesk.nim`) and Retro Groceries (`examples/higphone.nim`). The Gallery's
  Guidelines page has the new parts side by side.
- **The desktop's missing pieces**:
  - check boxes that say "some are" (`checkbox(label, var CheckState)`: on, off, mixed;
    `mixedOf`), for things chosen together that differ;
  - property sheets (`propertySheet`): tabs, OK, Cancel and Apply -- grayed until something
    changed --, asking whether to apply what wasn't when closed;
  - "Save changes?" (`saveChangesBox`: Yes, No, Cancel; Save, Don't Save, Cancel in the newer
    looks) and `closeGuard`, which asks it by itself when the window closes with work not saved;
  - "Don't show this again" on a message box (`msgBox(..., dontAsk)`);
  - What's This? (Shift+F1, `startHelpMode`) and F1 on a control: its `helpText` in a pop-up;
  - a menu item's `hint` in the status bar while it is lit (`menuHint`), the default item in
    bold (`isDefault`), and the usual commands' icons in the glass effect's menus;
  - the sheet of every key shortcut, held Ctrl (`shortcutSheet`);
  - the Options >> button (`unfoldButton`); spin boxes that wrap round (`spin(wrap = true)`);
    boxes of a fixed length that go on to the next when full (`edit(maxLen, autoExit)`);
    paths cut in the middle (`ellipsizePath`, `ellipsizeMiddle`);
  - a scroll bar's thumb dragged far off its bar goes back; a drag cancelled by Esc; a list
    under a drag scrolls by itself near its edge;
  - on a Mac the menus in the system's menu bar at the top of the screen (`macMenuBar`, on by
    default), Ctrl's shortcuts as Command's;
  - one copy running (`singleInstance`): started again, what it was opened with goes to the
    first, which comes forward (`bringForward`: Windows, macOS, X11).
- **The phone's missing pieces**: edit mode -- a red minus and its Delete, grips to move rows --
  (`editTableGroup`, `TableHit.deleted`, `tableMoved`; a `checkRow` too); a scope bar under the
  search bar (`scopeBar`); modal sheets with Cancel and Done for a task of their own
  (`modalSheet`: the whole screen on a phone, a sheet in the middle of a tablet); a number on a
  tab bar's place and the search place apart (`bottomNav(items, sel, badges, search)`); an
  action sheet out of the button that opened it (`actionSheet(anchor)`: a popover without
  Cancel on a tablet and with the glass effect); a tap on the status bar or the bar's title
  scrolls the page to its top; a large title at the top of a page (`largeTitle`), placeholders
  while content comes (`skeletonRows`, `skeletonBlock`), an item lifted with its menu by a
  finger held on it (`liftMenu`), a page that grows out of what was tapped (`growing`) --
  `retroui/modern`.
- **Liquid glass**: the glass effect now bends what is under it at its edges as through the rim
  of a lens, a glint of light along it following the pointer -- and the phone's tilt with
  `glassTilt` --, from clear to tinted (`glassTint`; "Glass: clear to tinted" in Appearance),
  solid when the system asks for less transparency (`glassSolid`; "Reduce transparency"). Tool
  bars group their buttons in capsules of glass (`toolSeparator` between groups); menus grow out
  of where they hang from; content fades as it goes under the bars (`scrollEdge`); a slider's
  or a switch's knob swells into clear glass while dragged (`glassKnob`); the tab bar may shrink
  as the page scrolls down (`tabBarMinimizes`); bottom sheets float in from the screen's edges;
  rows are taller and rounder, inner shapes rounded round the same center (`concentric`).
  For an app's own: `glassButton` (regular, `prominent`, `clear`), `glassSurface`,
  `glassParams`; `backdropBlur` and `patchBlur` take `lens`, the same on the CPU and the GPU.
- **The device** (`retroui/device`): links that open the app (`takeLink`; `retroapk --links`,
  `retroios --links`, `RETRO_LINKS` for a Mac's app, `registerLinks` on Linux and Windows), the
  screen lock asked before something private (`askUnlock`, `unlockAnswer`: fingerprint, face or
  PIN), how the device is held and a shake (`motion`, `shaken`), picture in picture
  (`pictureInPicture`, `retroapk --pip`), drag and drop with the app beside it on Android
  (`dragToApps`, `droppedFromApps`), and purchases in the app (`storeStart`, `storeProducts`,
  `storeBuy`, `storeFinish`: Google Play's billing and Apple's StoreKit). `examples/androidapis.nim`
  has a page for each of the phone's features.
- **Codes read**: QR codes (`qrRead`: found in a photo, straightened, mended by their error
  correction) and bar codes -- EAN-13, UPC-A, EAN-8, Code 128, Code 39 -- (`barcodeRead`,
  `retroui/barcode`), and a camera view that reads them as they come in front of it
  (`scannerView`, `retroui/scanner`).
- **Values that are never changed in place** (`retroui/persist`): a vector, a map, a set and a
  rope (`PVec`, `PMap`, `PSet`, `Rope`) whose versions share all they didn't change -- a
  thousand undo steps of a big document for next to nothing, and what changed between two
  versions found at once (`diff`); builders for making a large one. `retroui/nif` writes any
  value as NIF text and reads it back (`toNif`, `fromNif`, `saveNif`, `loadNif`), and
  `retroui/appstate` keeps the app's state as it goes to the background or ends and brings it
  back as it starts (`keepState`, `restoreState`), as Android and iOS end apps whenever they
  need their memory. Their numbers, beside copying and beside thetos, are in
  [docs/benchmarks.md](docs/benchmarks.md).
- **Retro Atelier**: type sizes are boxes with arrows -- a point a step, half a millimeter --
  and the usual sizes in a list beside them, as the photo program has them (`numberSpin`).
- A full-screen form sheet is solid (content, not glass); the glass bars and the sheets start
  under the kit's own title bar when it draws one (they covered it).
- Retro Music 2.1.5, Retro Mail 1.5.5, Retro DNS 1.9.5, Retro Tasks 1.0.4, the Gallery 0.84.0.

## 0.83.1

- **A small window's frame works on Android**: its title bar's buttons and a drag on it -- to
  move the window, make it whole or close it -- and its edges reach the system again. A touch
  that comes down beside the app's picture is the window's, not the app's (the app took every
  touch in its window, the frame's too).
- **Split screen and small windows on Android**: the app is laid out between the status and
  navigation bars there, as other apps are (it ran on under the status bar in split screen, its
  bar under the clock), and under them only when it fills the screen. The insets the app gets
  are the picture's own -- the window's, less what lies between the picture and the window's
  edges --, worked out again after every layout. The application says it is resizable too, not
  only its activity.
- Retro Music 2.1.4, Retro Mail 1.5.4, Retro DNS 1.9.4, Retro Tasks 1.0.3, the Gallery 0.83.1.

## 0.83.0

- **Glass's bars are glass**: with the glass effect the navigation bar, a search bar under it and
  the status bar over them are one band of glass over the content -- the window's own face while
  nothing is under it, and what scrolls up under it blurred and seen through it, as through a
  menu or a dialog, a hairline at its foot. A plain panel or a `pageView` right under the bars
  runs on up under them (`glassBandAbove`); the bars' buttons take their taps, the content under
  them none. `glassBandFace(r)` draws the bars' glass for an app's own bar. The bars float on the
  dialogs' layer, their buttons taking input with the window's: `inputAs` lets a widget drawn on
  one layer take input with another.
- **No scroll bar on a phone's page in Glass**: a page filled by its panel scrolled by the room
  the floating tab bar leaves, so its scroll bar was always there. It scrolls only when there is
  more than shows (`ui.floatTaken`), and on a touch screen in Glass, Matte and Gloss every scroll
  bar the kit draws -- the window's page, lists, grids, editors, views -- is a thin line over the
  content, shown while it moves and fading a second after (`overlayBars`, `scrollBarFor`'s
  `overlay`: the terminal keeps its bar).
- **The touch keyboard flickered open and closed** while typing or searching in Retro Music:
  work in a frame (pictures decoded as a search's results came) read the system's events asking
  for no keyboard, and the phone let it go, then showed it again the next frame. Every read asks
  for the keyboard as it is now.
- **A window like other apps' on Android**: in split screen, a tablet's small floating window or
  desktop windowing an app gets the system's frame -- its title bar, the edges it is sized by --
  and sizes down to a phone's (320 by 320 dp; it was 480 by 360). The picture is in a surface
  view in the window's own views now, which draw that frame; touches, the web views and videos
  over it and a screen reader's boxes follow its place. Filling the screen it is as before.
  `RETRO_WINDOW_SURFACE=1` takes the window's surface whole again.
- `settingToggle` knows its row by its title, as `settingCombo` does: a switch whose value is a
  local filled from the app's settings every frame stays the same row (Retro Mail's switches did
  not flip under the sanitizers, whose stack moves locals between frames).
- `RETRO_SYSTEM_DARK=1` (or `0`) says the system is dark (or light) on any system: test_looks
  uses it on Windows and macOS too.
- **CI**: the fake Android's status bar check expects the bar's color darker; the live pixel
  references were made again with Suhar (`tools/live/makeref.sh`); a web page carries Suhar App
  beside it (the web build had FreeFont only: "not a font file" in every web check); Retro
  Podcast's soak keeps a show's newest hundred episodes, as it keeps eight shows.
- Retro Music 2.1.3, Retro Mail 1.5.3, Retro DNS 1.9.3, Retro Tasks 1.0.2, the Gallery 0.83.0.

## 0.82.0

- **The modern glass effect** (`glassEffect`, on by default in the Glass look; "Glass effect" in
  Appearance, kept with the look): Glass is glass everywhere now. The tab bar is a capsule of
  glass floating over the content, which runs on under it and shows through it blurred -- the
  page and the panels scroll their end out from under it (`ui.floatInset`), and what is under it
  takes no tap there; the bars have no band, their buttons -- Back too -- capsules of glass;
  menus, dialogs, sheets, alerts, toasts and the side menu are glass with more of what is under
  them showing, a sheen of light down from the top and their edges lit. `glassSurface(r,
  radius)` draws a pane of it, `glassRim` its lit edge, `glassFx()` says whether it is on.
  Off: Glass as 0.81 drew it.
- **A settings row's page of choices in a dialog** (Look, Color scheme, Font in an app's
  Appearance) is drawn over the dialog: its rows were drawn through it, the dialog's rows after
  that one over the choices. `afterDialog(draw)` draws something asked in a dialog as the dialog
  ends.
- **Right-to-left paragraphs from the right**: an Arabic `paragraph`, a wrapped `label`, an
  About page's words and a group's note in a left-to-right interface set their lines from the
  right, as Arabic reads; in a mirrored interface every line is from the right as before
  (`lineStart`).
- **A color or a link in the middle of a word** (the rich editor) keeps the font's kerning and
  joined forms across its edges: the pieces of one word in one font are measured and drawn as
  the word whole, cut to each piece (in Suhar a colored letter in an Arabic word made the word
  wider).
- **Symbols drawn into Suhar App**: the 23 the kit writes or names that Suhar had not drawn --
  ∀ ∂ ∃ ∅ ∆ ∇ ∈ ∉ ∋ ∏ ∗ ∝ ⌀ ⟨ ⟩ ⁁ ▁ ☎ ♀ ♂ ♭ ♮ ♯ -- are in its eight faces now, in each face's
  weight and slant, made from its own letters where one of them is the symbol turned or moved
  (∀ its A turned round, ∃ its E mirrored, ∂ its 6 mirrored, ∈ its є on the axis) and drawn in
  its strokes where none is (`tools/suharsymbols.py`, run by `tools/gensuharfont.py`). They came
  from FreeFont before; Thai still does.
- **Text as tall as its marks**: `label`, `paragraph`, `styledText` and `heading` grow by what
  the marks of a line reach out of it (`inkReach`) -- fully vowelled Arabic in large text, a
  font whose marks go far -- so none is cut or runs into the line above; a pixel past the line
  is left alone (of the interface's own Arabic at 12 pixels two lines grow, eighteen in bold, by
  two or three pixels). `setTallLines` stays for apps of vowelled text, every row and field
  taller.
- **Optical size tested with Suhar's own variable font** (`SuharVar-Test.ttf`, cut from Suhar
  2.8's `Suhar[opsz,wght].ttf`): `setUiFontVariable` gives regular and bold at their weights and
  the letters drawn for the text's size -- narrower at 64 pixels than at 12 -- and the font's own
  with `opticalSize = false`.
- **Retro Mail on a tablet**: Calendar, People, To Do and Notes take the whole width, as a
  tablet's own apps (they were squeezed into the mailboxes' column beside an empty message), and
  the Calendar's month is whole in its pane. `calendarSize()` tells how big `calendar` is.
- **Retro Music: artwork made from the music on its album shelf and pages**: Home's On This Device,
  an album's page and a song's draw the artwork made for an album with no cover, as Now Playing
  does (a plain note before); a track from the network with no cover too. `cardShelf(art = ...)`
  draws a card's own picture when it has none.
- docs/benchmarks.md: Retro Navigator measured again with WebKitGTK (158.5 MB at rest, most of it
  the engine; 24 MB without it).
- `tasksAsked()` (`retroui/background`): how many requests were made so far -- test_filecolumns
  counts the listings asked for over 50 frames instead of looking at the time, steady on a busy
  machine.
- **A page's status bar** (a dialog as a page on a phone or a tablet) is its bar's color, darker,
  as over the app's own bars: the bar's shading ran up under it, lighter.
- **Retro Music stopped on Android 12** ("ForegroundServiceDidNotStartInTimeException"): the
  service that keeps a sound playing in the background is in the foreground as soon as it is
  made and on every start, and a stop asked before that waits until it is.
- Retro Music 2.1.2, Retro Mail 1.5.2, Retro DNS 1.9.2, Retro Tasks 1.0.1, the Gallery 0.82.0: the
  glass effect in Glass, the symbols in Suhar, the fixes above.
- Tests: test_phoneparts (a choice page in a dialog over it, a page's status bar, the glass tab
  bar floating over the content), test_suhar (the symbols in the eight faces, right-to-left
  paragraphs, text as tall as its marks, Suhar's variable font's optical sizes), test_bidi (a
  colored piece of a word in Suhar), test_mailtouch (People and Calendar on a tablet),
  test_touchpages (a shelf card's own art), test_apk (the playback service in the foreground).

## 0.81.0

- **Suhar App is every app's font**: Suhar, my own typeface, cut for apps -- Latin and Arabic
  drawn together, of one size and weight in a mixed line -- built in, in its regular, bold,
  italic and bold italic (`ufSuhar`, the default). **Suhar App Read**, its cut for reading,
  draws paragraphs: `paragraph`, Markdown's text, the About page's words, `style(read =
  true)` (`TextStyle.read`). FreeSans, FreeSerif and FreeMono stay built in and in Appearance
  ("Font"); a letter Suhar has not drawn (Thai, a symbol) comes from FreeFont in the same
  style. A look kept before, with FreeSans as it was the default then, comes up in Suhar.
  Suhar is under the SIL Open Font License 1.1 (`LICENSE-Suhar.txt`; `tools/gensuharfont.py`).
  `-d:retroFonts=ui` carries Suhar App and its bold and FreeSans; `sans` Suhar App's four and
  FreeSans's four. Documents (`retroui/textengine`) offer "Suhar App" and "Suhar App Read".
- **Arabic shaped by the font's own tables**: a font with Arabic and GSUB's joining forms --
  Suhar, a font from a file -- has its letters joined by its GSUB and its marks put where its
  GPOS puts them (`otshape`), whether it has the presentation forms or not (one without them
  fell back to the built-in font). FreeFont keeps the kit's own joining.
- **Marks that cross the baseline are drawn**: a damma, a fathatan or a kasra whose outline
  crossed y = 0 (Suhar Bold's) stayed at the baseline, inside its letter; with GPOS it goes
  where the font says, and without it above or below its letter by where most of the mark is.
- **`setTallLines(true)`**: lines tall enough for fully vowelled Arabic (1.3 em above the
  baseline, 0.72 under it) in every row, label and field.
- **`setRightToLeft(on)`**: the interface mirrored -- captions on the right of their fields,
  buttons from the right -- without changing its language (`setUiLanguage("ar")` does it with
  the translations); `setRtlInterface` changes only the direction mixed lines read in, as its
  documentation now says.
- **`setUiFontVariable(data)`**: one variable font file as the UI's font -- its regular and bold
  at their weights, its italic where it has one, its optical size following the text's size
  (`setUserFontVariable`, `userFontAxes` in `retroui/typeset`).
- **The About box as a phone's page** with touch sizes in Glass, Matte and Gloss: the icon large
  over the name and the version, then groups -- the version, who made it, the website and the
  e-mail to tap, what it is, What's New, Credits, This Device -- and Copy Info.
- A group's note that wraps (`tableGroup`'s footer) and an alert's message keep their lines close
  together; a row's gap was between them.
- The status bar over the kit's own title bar (an app without `appNavBars` on a phone) is the
  bar's color, darker, as over the app's own bars.
- Retro Music 2.1.1, Retro Mail 1.5.1, Retro DNS 1.9.1: Suhar, and the About page on a phone; Retro
  Mail's from About Retro Mail at the foot of its Settings.
- Tests: test_suhar (the default, the reading cut, the fallback, marks crossing the baseline with
  GPOS and without, Arabic without presentation forms, tall lines, the mirrored layout, a
  variable font); the phone's About page in test_phoneparts and test_mailtouch.

## 0.80.0

- **Gloss is the default look on Android and iOS** (Gloss Light or Gloss Dark, as the system is);
  Classic (Windows 3.1's) stays the default on computers and the web. An app that has a look of
  its own sets `uiLook` before it starts (Retro Atelier and BMI Studio keep Classic).
- **The phone controls in the scheme's colors**: in Gloss, a scheme that is not one of Gloss's own
  (`glossOwnScheme`) colors the bars, their buttons, the tab bar and the side menu -- Dusk's in its
  purples --; Gloss Light, Gloss Dark and Gloss Onyx keep iOS 6's steel blue and black. The
  status bar over the app's own bars is the top bar's color, darker, in every look
  (`statusBarColor`; before: black in Gloss and Matte).
- **`MobileStyle`**, for the phone controls what `Theme` is for every control: the bars at the
  top and their words, the status bar, the tab bar and its places, the side menu, a group's face,
  corners and lines, a row's words, value and height, in colors and sizes of the app's own
  (`mobileStyle`, `withMobileStyle`); what is left out stays the look's.
- **Appearance as a phone's settings**: with touch sizes in Glass, Matte or Gloss,
  `appearanceSettings` draws its rows in groups -- Look, Color scheme, Light or dark as the system;
  the sizes with - and + (Normal Sizes when they are not); the font --, a choice a row with the
  chosen one at its end, a tap showing the choices on a page of their own with a check by the
  chosen one. The settings rows (`settingToggle`, `settingCombo`, `settingLink`, `settingChoice`,
  `settingSlider`, `settingButtons`) are rows of a `tableGroup` they are put in. They live in
  `retroui/mobile` now (`import retroui` brings them as before). `bringIntoSight(r)`: a page or a
  dialog scrolls to `r` (the chosen one as a list of choices opens).
- **Glass, made again for phones and tablets**, and for
  desktops alike:
  - its own colors anew: a light blue-white window, white cards standing on it with a soft
    shadow; dark, deep blue-black, the cards smoked and lighter than the window (they read as
    cards, not holes);
  - the highlight's blue lit from above and glowing on the window -- the default button, a chosen
    row, the chosen segment of `segmented`, a switch on, a chosen place in the side menu
    (`glassBlue`, `glassPlate` for a card's face and shadow);
  - `tableGroup`s rounder, their rows' icons on tiles lit from above, a pressed or chosen row a
    blue pill in the card, white on it;
  - `navBar`: a hairline under it, its buttons pills of glass (Done the blue one), the side
    menu's button round;
  - `bottomNav`: a capsule of glass floating over the window's foot, the chosen place in a
    tinted pill;
  - `searchBar`'s box a capsule; `bigButton`s capsules glowing in their color;
  - sheets, action sheets and alerts: white glass on a light window, smoked glass on a dark one
    (before: a light card with pale words, on a dark window too);
  - `sideMenu`: a card of frosted glass over the page, in from the screen's edges, round;
  - a toast on a phone: a card of glass sliding down from the top.
- **Glass acts as Gloss on Android and iOS**: touch sizes on a tablet too (`fingers`, the new
  `phoneLook`), dialogs as pages (`dialogPages`). Appearance's "Controls" now shows on a phone or
  a tablet too, so the desktop's sizes can be chosen back.
- **Light or dark as the system** (`systemColors`, `followSystemColors`): on Android and iOS the
  look's own colors follow the system's dark theme by themselves, changing over when it does;
  Appearance has "Light or dark as the system" (picking a scheme turns it off). A theme of the
  app's own, and $RETRO_THEME, stay. $RETRO_THEME takes `light` and `dark`: the look's own.
- **Gloss Onyx**, a third scheme for Gloss: black, its highlight crimson; its tab bar a capsule
  of black gloss floating over the window, the chosen place lit in the highlight; its buttons
  pills of black gloss. Gloss Dark stays as it was. Gloss Dark's cards and fields are lighter
  than its window now, the lines between rows seen.
- `tableRow` says when a finger was held on it or it was right-clicked (`menu`): the app's menu
  for that row.
- **`videoView` on Android shows the picture**: before, only its sound came -- the system's
  video view sat inside the window the app draws itself. It is in a small window of its own
  over the app now, as a web page is, touches going to the app under it; a video's error is
  said. `videoFullScreen(key, on)`: the phone on its side and the system's bars out of the
  way while the app draws the video as big as the window.
- **`retroui/comfyui`**: a ComfyUI server of your own -- on your computer, reached from a phone
  or a tablet over your network -- making pictures: from words, a picture's part made again
  where a mask says, something taken out (LaMa when the server has the inpaint nodes). Its
  checkpoints and LaMa found (`comfyModels`, `comfyLama`), the workflows made here.
  `retroui/aiimage` takes it as a kind of service (`kind = "comfyui"`) and has
  `removeFromImage`.
- **Retro Atelier 5.19.0**: Edit > AI Connector > Pictures takes ComfyUI on your computer (its
  address, Find It, its checkpoint); Generative Fill, Expand and Generate Image through it, and a
  new **Generative Remove** (Edit): what is in the selection taken out, on a new layer masked to
  it, one step to undo.
- **Retro Music 2.1.0**:
  - **TV**: the free channels of the world (the Free-TV list, fetched when TV is opened), by
    country, their logos, a search; a channel held is kept in Your Channels. A channel plays in
    the app as the players of 2012 showed a film: Done and its name, the time it has played
    (LIVE), the picture, a panel with the channel before, play or pause, the next; Full Screen
    turns the phone on its side, the picture the whole screen (a tap or Back: as it was). Left while it plays -- Done, the phone's Home -- its sound
    goes on in the app's own player: in the background, on the lock screen, with a headset's
    keys.
  - **Sign In with Google** in one tap when it is built with the app's own Google client
    (`RETRO_MUSIC_GOOGLE_ID`, `RETRO_MUSIC_GOOGLE_SECRET`; Retro Mail's when not given):
    your YouTube playlists and likes, nothing to set up. A client of your own stays under
    Advanced.
  - Now Playing's cover fills the place between its panel and its controls on a tall phone; the
    shade at its foot is a shade (it was a black band).
  - **A music video plays with its picture** on Now Playing (MP4, M4V, MOV, MKV, WebM on the
    device; an MP4 of sound alone stays a song), from where its sound was; left, its sound goes
    on from there in the player that plays in the background.
  - **Artwork for a song with no cover**, made from it: its album's two colors, waves of sound, a
    record's grooves or a meter's bars, its title and artist written on it -- the same for all of
    an album's songs.
- **Retro Mail 1.5.0** on a phone or a tablet in the newer looks -- Gloss drawn as phones had
  their mail in 2012: Mailboxes (All Inboxes, each account's, Flagged, Unread; your accounts and
  Add Account; Calendar, People, To Do, Notes; Settings), an account's folders, a folder's
  messages on white (the unread ones' blue dot, Focused and Other, the search, pulled down:
  checked; Edit or a finger held: several chosen, Mark, Move, Trash), one message with "3 of 9"
  and its arrows, its sender and who it went to in capsules, its toolbar (Flag or Mark, Move,
  Trash, Reply, New Message) and their sheets; writing with Cancel and Send, To, Cc, Bcc,
  Subject, Insert Photo or Video, the signature. On a tablet the mailboxes and the list stay
  down the left, the message beside them. A phone starts in Gloss.
- **Retro DNS 1.9.0** on a phone or a tablet, in Gloss and Glass: the state at the top of DNS (a
  badge, Protected or not, where the lookups go, the VPN's lookups, their time, the names
  blocked) and a big Connect or Disconnect; Encryption (Automatic, HTTPS, TLS); Fastest from
  Here, numbered, and Use the Fastest; a server held: Connect, Test, Favourite, Copy; Activity:
  the names the phone looked up, the newest first, one held to Block or Unblock, and what reached
  what; Favourites' Edit, their order the one the VPN goes on to; on a tablet the state over the
  sections down the left.
- **Retro Mail's Settings on a phone**: the accounts and Add Account; New Mail (check every, keep
  to read offline, while closed, Tell Me, Sound); Reading; Writing; Kept Safe; Appearance; More
  Options for the rest -- each kept as it is changed.
- Tests: test_dnsapp, test_mailtouch, test_comfyui; TV, a music video and artwork in
  test_musicsources; the system's dark theme, Gloss's bars in a scheme's colors and `MobileStyle`
  in test_looks; Settings and Appearance in test_mailtouch.

## 0.79.0

- **New phone parts**, drawn in every look (Gloss as iOS 6 had them), worked
  by the finger, the mouse, the keys and screen readers:
  - `checkRow`: a to-do's row -- a round check at its start (a tap ticks it,
    `toggled`; Space), the rest of the row its page (`clicked`; Enter), a due
    date at its end (red when it is late), a flag, a chevron;
  - `editRow`: a list being edited -- a red minus that turns up and brings a
    Delete to the row's end, a grip to drag the row up or down while the
    others make way; it returns what was done (`RowEdit`: `reDelete`,
    `reMove`), the app changes its list; Delete, Alt+Up and Alt+Down with
    the focus;
  - `vslider`: a slider standing up -- an equalizer's bands, a mixer's
    channels -- a label under it;
  - `ratingStars`: 0 to 5 stars, a tap, a drag along them, the digits;
  - `coverFlow`: covers in a row, the chosen one facing you, the others turned
    to its sides and shining on the floor -- dragged, flicked, a side one
    tapped to the middle, the middle one tapped to open it;
  - `slideToConfirm`: a knob slid to the end before something happens;
  - `bigButton`: a button as wide as the row, for a thumb, gray, green, red
    or blue (`BigTone`);
  - `tableRow(count = "3")`: a number in a capsule before a row's end;
  - `edit(hint = "New task")`: gray words in an empty field;
  - `sideMenu`: the app's places in a menu that slides out from the left (the
    right in a right-to-left interface), over the page dimmed beside it --
    `sideMenuItem`s under `sideMenuHeader`s; Esc, the phone's Back or a tap
    beside it close it; Gloss draws it charcoal, as the music apps of 2012
    had it. On a tablet the same items sit down the left of the window
    (`sideMenuBack`); `navBar(menu = true)` puts its three-line button at the
    bar's start.
- **The mouse, the keys and a finger, in every control**:
  - a finger's press just beside a small control -- a button, a round
    button, a chip's cross, a dialog's close box -- is that control's, as if
    it were 44 points across (`TouchTarget`, iOS's 44 points), the rest of
    the gesture with it; a press on a bigger control stays its own, and of
    two small ones the nearer wins;
  - how far a finger moves before a tap is a drag is 8 points at any
    density (`TouchSlop`), not 8 of the screen's pixels;
  - a long press is felt on a phone, as the system's own are (with
    `retroui/system`: Android, iOS);
  - a finger held on a word in a text box chooses the word, its menu with
    Cut and Copy for it; a right click or a held finger on a list's row
    chooses that row before the app's menu opens;
  - a chip's cross is wider for a finger;
  - the breadcrumb is one stop of Tab: Left and Right along its parts, Home,
    End, Enter or Space to open one;
  - the wheel changes a drop-down list's choice while it has the focus, as
    a slider's and a number box's already did;
  - Glass and Matte light a text box's line, a check box and a radio button
    under the mouse (3.1 and Gloss stay as they were); Matte's slider knob
    shows the highlight under it;
  - `SHOTS_PROBE=file nim c -r tools/shots.nim`: every example of the guide
    tried with the mouse, the keys, the wheel and a finger -- its stops,
    its ring, what each key did, its targets too small for a finger, a tap
    that did not do what a click did -- a line each, for whoever works on
    the controls.
- **Touch, as phones do it**: a page flicked into its top or its foot goes
  on past it by as much as the flick had and springs back (`flingHitEnd`);
  pull to refresh in Gloss is iOS 6's stretching drop; a `toast` on a phone
  in Gloss is a black banner sliding in at the top; in Glass and Matte the
  focus ring shows only while the keys move the focus, not after a tap.
- **Music in the kit**:
  - `retroui/audiotags` reads what a music file says about itself, in Nim,
    nothing to install: title, artist, album, album artist, track and disc,
    year, genre, composer, lyrics, its cover, its length, rate and channels,
    ReplayGain -- MP3 (ID3v2.2, 2.3, 2.4, ID3v1; the length from the Xing,
    Info or VBRI header), FLAC, M4A, Ogg Vorbis, Opus and WAV, reading only
    the parts it needs (`readAudioTags`, `readAudioTagsFrom`, `isAudioFile`);
  - `audioPlayer`: a sound played with nothing drawn, for an app that draws
    its own player, on in the background as `audioView`'s; `setPlayerVolume`
    (a fade, ReplayGain) and `setPlayerEqualizer` -- 10 bands
    (`EqualizerBands`), Android's equalizer and GStreamer's
    equalizer-10bands (`playerEqualizer`);
  - `musicAccess`, `askMusicAccess`: an Android app lets the user give it
    the music on the phone (Android 13's "Music and audio", the storage
    before it); `musicFolders`: where music is kept;
  - `retroapk` asks for what these need by itself: playing on in the
    background, the equalizer, the music; `retroios` gives an app with
    `audioPlayer` iOS's background audio, as with `audioView`.
  - `retroapk` finds what an app's code uses again: Nim 2.4 names its
    functions otherwise (`name_u12__...`), and since then no permission had
    been added by itself -- the camera's, notifications', the place's, a
    sound playing on in the background (its service too: Retro Podcast's
    APKs built with Nim 2.4 had none).
- **Retro Music 2.0.0: your own music too.** The songs on the phone or the
  computer -- Songs, Albums (in Cover Flow on its side), Artists, Genres --,
  looked through on a worker thread with their tags and covers; your
  playlists, put in order and kept, and lists made by themselves (Favorites,
  Most Played, Recently Added, Recently Played); Up Next (Play Next, Add to
  Queue, put in order, taken out), shuffle, repeat, stars; the equalizer
  (eighteen presets or your own 10 bands), songs played at one loudness
  (ReplayGain), a sleep timer; it plays on in the background with the lock
  screen's and the notification's controls and a headset's keys.
  - **Free music, nothing to set up**: YouTube Music -- songs, albums and
    playlists searched through Piped's public servers (Invidious' when they
    don't answer; your own Piped server in Settings), played in YouTube's own
    player; a playlist's or an album's link pasted stays in Library, no
    Google account and no Cloud project --; radio stations of the world
    (Radio Browser: the top ones, by genre, by name; yours kept); Audius
    (what trends, a search, an artist's tracks and playlists by their
    handle); the Internet Archive (live concerts, netlabels, 78s, old radio).
  - **Your own server**: Navidrome, Airsonic, Gonic, any Subsonic server --
    its address, your name and password (kept with `retroui/secrets`; the
    password never sent, its salted hash instead): its newest albums, your
    playlists, random songs, a search.
  - Search looks through any of them, your own songs and Spotify too.
  - **Now Playing, as the players of 2012 had it**: a dark bar with the
    artist, the title and the album; the place in the queue, where the song
    is, Repeat and Shuffle over the cover; the cover as wide as the screen,
    the lyrics over its foot with the line sung lit; a tap and its back has
    the queue, numbered, the song playing marked; the controls and the volume
    at the foot.
  - **A side menu** on a phone, the places in it under Music, Free to Listen,
    Your Accounts and Options; on a tablet the same list down the left.
  - Signing in with Google is under Settings > YouTube Music > Advanced, for
    your own YouTube playlists and likes; Spotify goes on as before. One
    plays at a time.
- **Retro Tasks 1.0.0**, a new example: a whole phone app -- tasks in lists,
  ticked off and put in order, each with its day and time on wheels, a
  reminder (the phone's notification, also while the app is closed), a flag
  and a priority; Today, Upcoming, Flagged and Completed; notes beside them;
  a search; kept on the device. On a tablet, a phone on its side or a
  computer, its lists sit down the left and the page chosen beside them. Its
  APK is in the table of apps.
- **A new lesson: [17 A whole phone app](tutorials/17-whole-app/)** --
  tasks and notes built step by step: a tab bar, pages with Back, a list
  edited in place, notes, then its APK.
- **Retro Gallery's APK 0.79.0**: its Phone page has every one of the new
  parts.
- **The nightly checks, fixed**:
  - a soak now judges what the app holds: every 20 seconds its caches let go
    of what can be made again, then its memory allocator says what is held
    (`heapHeld`), less what the app holds on purpose (`heldAccounted`: Retro
    Atelier's open images and their undo steps) -- not what the system shows
    as used, which grows with memory let go of and not taken back
    (`RETRO_HELD_LOG`);
  - Retro Atelier's soak stopped answering once: the Spot Healing Brush
    dragged corner to corner of a big picture made a long thin hole, and
    Content-Aware Fill started patch by patch on the whole picture, for
    minutes. It starts on a picture of 128 by 128 at most now, and the same
    stroke takes under a second. The drawing's buffers for a shape (as big
    as the biggest shape drawn: a gradient filling a big picture) are let
    go of with its other caches when memory runs short, and so are the
    fonts read for a font list's samples and for texts (`letGoOfFonts`:
    up to 96 MB of them, read again when wanted) -- what Copy keeps is
    counted as Retro Atelier's on purpose;
  - the 32-bit run makes the carousel test's slides at a quarter of their
    size: at half, now and then, their layers' addresses did not fit;
  - the examples are checked on every push for Linux, Windows, macOS and
    Android (`sh tools/examplescheck.sh`).
- **Safety**: the tag reader is fuzzed (a target of the mutation fuzzer and
  of libFuzzer, with seeds): a length or a time from a damaged file can no
  longer overflow, on 32-bit systems either; the new parts and apps run
  under ASan and UBSan.
- **Speed**: the benchmarks have a phone scene -- a settings page in Gloss,
  its bars, glossy tiles, a switch, a slider and two groups of rows drawn
  again each frame: 0.58 ms of the processor a frame (docs/benchmarks.md).
  Head to head with 0.78.0 on one machine, every scene costs the same
  within the noise, and so do the start and the memory at rest.

## 0.78.0

- **Gloss is iOS 6 again, measured.** Its parts now take their sizes,
  colors, lines and shadows from a full set of iOS 6 reference drawings,
  part by part, drawn in code (nothing copied in), in the kit's own font:
  - **the navigation bar**: its steel blue through its four stops, two
    light lines along its top and a faint dark one at its foot, a soft
    shadow on the page; its title 20 points bold, pressed in; its buttons
    29 high, 10 either side of the label (at least 32 for it), Back's point
    13 wide (`glossBarFill`, `glossBarButton`, `glossButtonStyle`);
  - **bar buttons in three colors**: steel, blue for Done and Save, red for
    Delete (`glossBarButton(destructive = true)`), set into the bar with a
    dark line inside their top;
  - **the tool bar** at the foot (`actionBar`), a shade lighter, a dark line
    along its top (`glossToolFill`);
  - **the search bar**: grayer and lighter, its field a capsule with a steel
    line round it and a shadow inside its top, Cancel in the bar's grayer
    steel, 55 wide (`glossSearchFill`; `searchBox` in Gloss everywhere);
  - **the tab bar** (`bottomNav`): black, its top half lit as glass, 49
    high, the chosen tab in a lighter box, the others' glyphs gray lighter at
    their top, a pixel icon drawn as its line twin on the black;
  - **the switch**: 77 by 27, ON in iOS 6's blue, OFF light gray, each
    lighter along its foot, a shadow inside along its top, the knob lighter
    at its foot with a light ring in it;
  - **the slider**: its track 9 high cut in, blue darker at its top up to
    the knob, gray to white after it; the knob 23 across, gray to white;
  - **the alert**: dark blue, see-through, a white line round it, the shine
    across its top; its title 18 points, its message 16; its buttons 40 high,
    10 apart, lit as glass with a hard edge at their middle, the last of two
    lighter (`glossAlertButton`);
  - **the action sheet**: gray and see-through (black on a dark window), the
    light along its top fading out; each button in a dark well, 20 in from
    the sides, light gray lit at its top, red for the destructive one, slate
    for Cancel (black on a dark window), blue while pressed; labels 20
    points bold (`glossSheetButton`);
  - **the wheels** (`wheelPicker`, `dateWheels`, `timeWheels`): the
    picker's dark glass round them, each drum white with its sides shaded
    lavender, a dark line between the drums, the rows black and bold (25
    points, 44 high on a phone), the drum darkest at its ends, the band a
    pane of lavender glass under the rows;
  - **grouped tables**: the group's faint line round it and shadow inside
    its top, a white line under each row's separator, the header and footer
    in iOS 6's slate, values at a row's end in its slate blue, the chevron
    its gray;
  - **chips** are iOS 6's tokens: pale blue capsules lit along their top,
    deep blue when on.
- **Gloss in any scheme still**: every one of these colors is iOS 6's own in
  Gloss Light and turns to the scheme's hue in the others (`glossTint`),
  grayed in a grayish one; the dark Gloss keeps its black bars.
- **The pinstripes, when you want them**: `glossPinstripes = true` gives
  Gloss on a light window the thin upright stripes iOS 6's settings had
  behind their groups; the window stays plain by default.
- **New phone parts**, drawn in every look:
  - `roundButton`: a small round button with a sign -- a green plus to add, a
    red minus to take away (an editing list's rows), a blue chevron for more,
    an "i" (`RoundKind`);
  - `indexBar`: the A to Z down a long list's side, the letter under the
    finger while it is down;
  - `messageBubble`: a message in a bubble with a tail, the other's gray on
    the left, yours on the right (`bkMine`; `bkMineText`, a text message,
    green), a time or "Delivered" under it;
  - `clockFace`: a clock with hands and a red second hand, light by day and
    black by `night` in Gloss, 3.1's Clock in Classic;
  - `appIcon`: an app to open as a home screen shows it, a rounded square
    with a glyph or a picture, its name, a red badge;
  - `texture`: a surface drawn in code -- linen, lined paper, felt, stitched
    leather, pinstripes (`Texture`).
- **Faces through stops**: `glossStopsAt` and `glossStops` shade a face
  through as many stops as it has (a band each, its corners only at its own
  top and foot); `glossStopsShape` a polygon; `glossInsetLines` and
  `glossTopShade` the lines and shadows inside a face.
- **A row in a row after one that took its line** gets the whole of the next
  line (it got 20 pixels, so its widgets stood one under another):
  `timeWheels` after `dateWheels` in a row are side by side again.
- **The controls guide** shows the switch, the slider, chips, the tab bar
  and the wheels in the newer looks too, `glyphPicker` with a picture, and
  every section is made by `tools/shots.nim` from the code (`shots` makes
  the whole guide again with nothing lost).
- **Retro Designer's Widget Box** has the new parts; the terminal's example
  stays out of it (it runs a program).
- **The APKs' Java made again** (Retro Music 1.2.1's, Retro Atelier
  5.18.2's and Retro DNS 1.8.1's APKs had it; the source comes here). 0.77.0
  gave an app's own page in an Android web view the app's address, but the
  Java of the APKs (`src/retroui/androiddex.nim`) was not made again from
  it: no APK had it, so YouTube's player had no Referer and said "Video
  player configuration error" (Error 153) for every song. 0.77.0's other
  Java reaches the APKs with it: the touch keyboard that fits the field
  (digits, an email's, a web address's, a password's) and its Next, Done,
  Search and Go keys. An app's own page ("html:") also plays its media
  without a tap on it, so the songs start from the app's Play and Next and
  one follows another; a website still waits for a tap. `androiddex.nim`
  keeps the SHA-256 of the Java it was made from (`classesDexOf`) and
  `test_apk` fails when the Java has changed since, so this cannot happen
  again.
- **Retro Music 1.2.2**: your YouTube Music plays (the Java above). When
  YouTube's player can't play a song, the line at the foot says its error
  number; when the player doesn't start in 15 seconds, it says so.
- **Retro Atelier 5.18.2** and **Retro DNS 1.8.1**: built with that Java,
  so their touch keyboard fits the field at last -- digits for a number,
  an email's and a web address's keys, Next to the next field, Search in
  the search bar -- as 0.77.0 said it did.

## 0.77.2

- **The terminal reads Arabic and Hebrew** (`retroui/terminal`): a row with
  right-to-left letters is shown as it is read -- in the order Unicode's
  bidirectional algorithm gives, the row's direction its first strong
  letter's: a prompt's line left to right with the Arabic typed in it right
  to left, a line of an Arabic file right to left -- Arabic's letters
  joined, lam and alef as one, each right-to-left run kept in its cells.
  What the program wrote stays as it wrote it: the text chosen with the
  mouse (a double click on an Arabic word chooses it), the cursor, Find,
  the mouse's reports to a program and a screen reader all go by its
  columns. `bidi` (true) turns it off for a program that orders its text
  itself; `shownText(row)` is a row as it is shown.
- **The terminal for screen readers**: its screen is a text area of its
  lines, the caret at the cursor.
- **`terminalKeysFirst(t)`**: called before an app's menu bar, the keys the
  bar would take -- Alt and a letter, F10 -- go to the program while the
  terminal has the keys (bash's Alt+B and Alt+F, mc's and htop's F10); Alt
  pressed alone still opens the menus.
- **Alt and a mark is Esc and the mark** (bash's Alt+. and Alt+<), as xterm
  sends them; it sent nothing.
- **Shift+Page Up and Page Down** scroll back through what scrolled off a
  screen at a time, as xterm has them, nothing sent to the program.
- **`boldBright`**: bold text in the bright eight of the 16 colors, as a
  PC's text screen showed it (the text's own color too when it is one of
  the eight: MS-DOS's gray made white); **`boldText`**: every letter bold.
- The chosen text white on a dark selection color whatever the scheme (3.1's
  white on navy over a white terminal); the cursor hollow while another
  window has the keys.
- **A program in Termux sleeps with its terminal**: in a program built for
  Termux (the X11 driver) the pseudo-terminal is watched with the window's
  events as on Linux -- it was asked 30 times a second while a program ran.
- A program started in a terminal has its signals as a shell expects them
  (SIGPIPE, SIGCHLD, SIGINT, SIGQUIT, SIGTERM, SIGHUP back to their
  defaults): `yes | head` ends.
- The terminal's Bigger Text, Smaller Text, Normal Size, Reset and Reset and
  Clear in Arabic.
- CI: the fake Android of `tests/android_mock` has `ALooper_wake` (0.77.1's
  `interruptWaitEvent` on Android calls it: the test could not link).
  `test_diagrams` sets its eight slides at half their size as a 32-bit
  program (each layer is as big as the document: eight slides of 1080 x 1350
  did not fit in its address space). The photo fuzzer goes on when its
  random clicks choose File > Exit and Quit (`keepRunning` in the tests'
  harness). The soak lets an app holding more than 320 MB grow by a
  twentieth before it calls it a leak (File Manager's random clicks open the
  system's folders and their pictures).

## 0.77.1

- **The Move tool on type with a selection made** (`movesWhole` in
  `retroui/photo`): type, a shape or a Smart Object moves whole and stays
  what it is, the selection left where it is, as the photo program does;
  `beginMove` lifts it whole. A press on a text box asked "This type layer
  must be rasterized" while a selection was made anywhere. A layer of
  pixels still has its selected pixels moved.
- **Retro Atelier 5.18.1** with it.
- **uirelays: `interruptWaitEvent`** (nim-lang/uirelays merged): another
  thread ends a blocked `waitEvent` -- work handed to the UI thread is
  taken at once. Every driver wakes natively: X11 and Wayland and the
  screen driver through a pipe in their `select`/`poll`, Windows by an
  event, macOS by a posted event, GTK 4 by its context's wakeup, SDL2 and
  SDL3 by a pushed event, Android's looper woken, iOS's run loop stopped;
  the web's wait never blocks.
- CI: a runner with no Ubuntu archive among its apt sources (GitHub's
  ubuntu-26.04 image had Microsoft's alone, and Every system's web job
  could not find clang) gets Ubuntu's own for its release before
  `tools/apt.sh` installs anything.

## 0.77.0

Phones and tablets as their own apps: in the Gloss look on Android and iOS
dialogs open as pages of the app and controls are finger-sized on tablets
too; a page stretches at its ends and springs back, pulls down to refresh,
says there is more above or below it, has a thumb to drag when it is long,
and a swipe from its left edge goes back; a shelf of cards; Appearance with
what matters on a phone. Artboards as pages: their numbers in type, facing
pages in spreads, placed beside, over or under one another, the artwork
moved from one to another, each one named and sized in the Artboards
panel; Save PDF and Print ask whether they go out as pages, as spreads or
as the whole canvas, and a book's pages print the same way. Text: an
English paragraph in Arabic text keeps to its column, justified Arabic
draws out a few joins instead of almost every one, and a gutter's printed
size is shown. Retro Music 1.2 plays your YouTube Music in the app, your
playlists and likes signed in with Google; Retro DNS 1.8; Retro Atelier
5.18.0. Diagrams for pages and slides -- a family tree, a dendrogram, a
timeline, a numbered list, a note, a title -- typed as a few lines in two
languages and placed as shapes and type, and a carousel of bilingual
slides with their page numbers. Retro Atelier measures type in points
at the document's resolution, as the photo program does.

- **Dialogs as pages** (`dialogPages`, `DialogPages`, `dialogsAsPages`):
  in the Gloss look on Android and iOS a dialog fills the window, slides
  up as it opens, has a navigation bar with its title and Close (Back and
  Esc close it too) and its content scrolls under it, as wide as reads
  well; a message box (`msgBox`) stays a small alert. `dpPages` and
  `dpWindows` choose either everywhere.
- **Gloss is finger-sized on Android and iOS tablets** (`fingers`), its
  sizes made again when the look changes.
- **Appearance on a phone or a tablet** (`appearanceSettings` in an
  Android or iOS app): the look, the color scheme, the sizes and the font;
  not the desktop's controls' sizes, frame, title bar buttons, drawing,
  icons or smooth scrolling.
- **A page under the finger** (`beginPanel` on a touch screen,
  `stretched`): pulled past its top or its end it follows the finger,
  held back more the further it goes, and springs back when let go;
  `pullRefresh(refreshing)` right after `beginPanel` asks for fresh
  content when it is pulled down past a threshold and let go -- a tap
  felt, a spinner in the room it opened while it refreshes.
- **More above, more below** (`scrollHint`, the Apple way): the thin
  scroll line flashes when a page comes up with more than shows and while
  it moves, fading a second after; once its content has gone up under its
  top edge, a hairline with a soft shadow there. A dialog as a page has it
  too (`scrollLine` takes how much of it shows).
- **A long page's thumb** (more than three screens on a touch screen): a
  pill at the right, shown while it moves, a finger drags it anywhere at
  once.
- **Back by a swipe** (`pageSwipe`, in `pageView`): a finger from a page's
  left edge (the right, right to left) drags it off with a shadow at its
  edge; let go past a third of the way it goes back a page, else it slides
  home.
- **A shelf of cards** (`cardShelf`, `ShelfCard`): square pictures with
  rounded corners, their titles and a gray line under them, in a row the
  finger slides sideways; one tapped is returned.
- **The on-screen keyboard as phone apps have it**: a text box asks for
  its keyboard (`textKeyboard(kind, enter)`: `kbNumber`, `kbDecimal`,
  `kbPhone`, `kbEmail`, `kbUrl`, `kbPassword`; its Enter key saying Next
  -- which comes as Tab, the next box --, Done, Search or Go); number
  boxes ask for digits by themselves, a password box for a password's, a
  search box's Enter says Search (uirelays: `WantNumbers`... `EnterNext`...
  with `WantTextInput`, Android's input type and action key, iOS's
  keyboard and Return key types); while it is up the tab bar and the
  action bar are left out (`keyboardUp`); a tap on nothing lets it go;
  `keyboardFlagsNow`.
- `touchFeel`: the kit's own taps felt (`haptic` sets it).
- **YouTube's player in an app's web view** (`webPageBase`): an "html:"
  page comes from the app's address -- in an Android app "https://" and
  its package, in WKWebView the bundle identifier or `webPageBase` --, the
  Referer YouTube's embedded player asks for (else it says "Watch on
  YouTube" and plays nothing).
- **Retro Music 1.2**: your YouTube Music plays in the app, in YouTube's
  own player (its IFrame Player API) -- on a phone on Now Playing, on a
  tablet under the sections, playing while it is on the screen as
  YouTube's rules ask, the next song when one ends, previous, play, pause,
  next and how far, timed lyrics; Sign In with Google (Settings > YouTube:
  a Desktop app client of your own Google Cloud project, yourself a test
  user, its Client ID and secret pasted) brings your playlists -- YouTube
  Music's are YouTube's -- and Liked Music into Library and on a shelf on
  Home, and searches without a key; Home and Library pulled down are asked
  again; the search bar right under the navigation bar.
- **Retro DNS 1.8**: the search bar right under the navigation bar, from
  one side of the phone to the other; Servers and Favourites pulled down
  test every server again; adding a server, a web address's keyboard for
  its addresses and Next from one box to the next.

- **Artboards as pages** (`retroui/photo`, `retroui/photocc`): type on an
  artboard with `<#>` shows its number and `<##>` how many there are, as
  on a book's pages (`boardOfText`, `boardLabel`); numbered from
  `Doc.boardFirst`; drawn again when an artboard is made, moved, deleted
  or numbered again, or the type is moved onto another one
  (`syncBoardNumbers`, `Layer.boardMark`). `Doc.boardFacing`: facing
  pages, the first alone (a right page), then two by two, left and right
  (`boardSpreads`, `boardSide`). Both kept in the file and undone with the
  artboards.
- **Placed by another**: `placeArtboard(i, beside, side, gap)` puts one at
  another's right or left (tops in line) or under or over it (left edges
  in line), the gap apart or touching, its artwork with it;
  `snapArtboardMove` brings one dragged in line with the others -- an
  edge on theirs, the gap from them, touching them, their middles in line.
  Rearrange All Artboards > Spreads (`alSpreads`): each spread's pages
  touching at the spine, so many spreads to a row.
- **The artwork moved between them**: `moveToArtboard(layers, i)` -- as far
  from the new one's corner as it was from the old one's; `boardUnder`.
- **Page numbers on artboards**: `artboardFolios` puts a "Folio" (`<#>`)
  and a "Running Head" on each, in its margin, outside (the right of a
  right page, the left of a left one), not on the first and last when
  asked; made again each time (`BoardFolio`, `BoardHead`).
- **Artboards out as pages or spreads** (`retroui/screenexport`):
  `saveArtboardsPdf(path, o, which, spreads)` -- each a page of its own
  size, or each spread one page, its pages side by side and each showing
  only on its side of the spine; `artboardSheets`, `artboardList` (a range:
  "1-3, 5, 8-").
- **Text in columns**: the columns' order is the box's direction, not each
  line's -- an English paragraph in Arabic text went on in the other
  column.
- **Justified Arabic**: a few joins in a loose line drawn out, the best
  places by the scribes' rules and the later of equal ones, each about
  half of Insert Kashida's most and never less than a fifth of an em, the
  spaces taking the rest -- not almost every word drawn out a little.
- A type layer's box counts as where it is while nothing is drawn in it
  (empty, its text flowed on): it moves with its artboard.
- **Diagrams** (`retroui/diagrams`): a family tree, a dendrogram, a
  timeline, a numbered list, a note and a title, each typed as a few lines
  (`|` between an item's fields, two spaces in a level down; `*`
  highlighted, `~` dashed, `>` its children one under another) and placed
  as shape and type layers in one group (`placeDiagram`) that keeps what it
  was made from (`diagramOf`, `Layer.meta`) -- boxes wrapping their text,
  every word still to change, sharp in a PDF. Two languages side by side:
  each field's script picks its font (`DiagramTheme.arabicFont`,
  `latinFont`; Dastkhat by itself) and its direction; Arabic first puts a
  tree's first child, a list's numbers and a stack on the right; Arabic-
  Indic digits. A tree's lines elbow (a bus under the parent), curve or go
  straight, the highlighted path in the accent over the others; it is made
  smaller when it would not fit its box and spread when there is room.
  Six themes (`diagramThemes`: Parchment's cream, ink and rust first),
  every color its own. `diagramParts` gives the layers without a document.
- **Slides** (`retroui/diagrams`): `newCarousel` makes a document of
  artboards side by side in the theme's paper, each with a header (the
  English title and subtitle at the left, the Arabic ones at the right,
  its subtitle in the accent, a rule under them) and a footer (a hairline,
  the sources in both languages, the page number "3 / 8" in Arabic-Indic
  digits: `<#> / <##>`), a title page first and a diagram on the next ones
  to type over; `placeSlideFrame`, `slideContent` (the room between the
  header and the footer).
- An artboard exported as a picture, an SVG or a PDF page says its number
  where `<#>` is (`itemDoc`), as it does on the canvas.
- **Type in points** (`retroui/photowidgets`): `ViewPrefs.typeUnit`
  (`TypeUnit`: points -- the default --, pixels, millimeters),
  `typeUnitPixels(u, dpi)` (a point is `dpi` / 72 pixels),
  `typeUnitAbbrev`.
- **.rpd: a layer kept only where it has pixels** (`box` in its layer's
  description; an empty one not at all), read back where it was: a
  document of many artboards and many layers saved and opened without
  holding every layer at the canvas's size -- eight slides' 120 layers, a
  390 KB file, saved in a few seconds instead of running out of memory. A
  layer that fills most of the image is kept whole, as before.
- **Retro Atelier 5.18.0**:
  - The Artboards panel: the picked one's name, size, preset and which way
    round; Place it at the right or left of another, or under or over it,
    touching (a spread) or apart; Move Art Here; Facing Pages; the first
    page number; Page Numbers; Export. Each row says its page and side.
  - Layer > Artboards > Move to Artboard (each one), Page Numbers, Facing
    Pages (Spreads); Rearrange All > Spreads.
  - The Artboard tool's drag snaps to the other artboards, a line along
    the edges that meet (Ctrl: no snapping).
  - Save As > PDF of a document with artboards: as pages, as spreads or
    the whole canvas; all, this one or a range. File > Print the same; for
    a book: all its pages, the one shown or a range, as pages or spreads.
    Export > Artboards to PDF makes spreads when they face.
  - The Character panel's direction: Auto (each paragraph as its language
    runs), left to right, right to left; Fill with Placeholder Text sets
    Auto, so its English is set left to right in an Arabic box.
  - New type has Hyphenate on, as the layout program has it.
  - Gutter: its size in millimeters beside its pixels when the rulers
    count pixels ("= 4.2 mm at 300 ppi").
  - **Type measured as in the photo program**: sizes, leading, baseline
    shift, the tashkeel's raise, a script font's raise and the Paragraph
    panel's indents and spacing are shown and typed in points at the
    document's resolution -- 12 pt is 12 pixels at 72 ppi, 50 at 300, 67
    at 400, the same size on paper -- in the Character and Paragraph
    panels, the Type tool's bar, the Diagram, Chart, Equation and Table of
    Contents dialogs. Preferences > Units & Rulers > Type: Points, Pixels
    or Millimeters. New type starts at 12 pt, the next text's size kept in
    points from one document to another: on an A4 page at 400 ppi it was
    48 pixels (under 9 points), now 67.
  - Layout > Insert Diagram...: the kind, its lines, the theme and each
    color, the Arabic and the Latin font, the size, Arabic first, Arabic
    digits, the lines and corners, with a preview; on an artboard it goes
    between a slide's header and footer. Layout > Edit Diagram... opens it
    again on the one picked (or a layer in it) and makes it anew.
  - File > New Carousel...: how many slides, Portrait 1080 x 1350, Square,
    Story or Wide, the theme, the header's and the footer's words in
    English and Arabic, page numbers in Arabic-Indic digits, a title page
    and a diagram on each slide to start from.

## 0.76.0

Gloss in any color scheme: its bars, its blue parts and its popovers take
the hue of the scheme's highlight, its window is one color, and its menus
open as popover lists. Retro Music 1.1 in Gloss, on phones, tablets and
computers, with a step-by-step guide to connect Spotify and YouTube;
Retro DNS 1.7 and Retro Atelier 5.17.4 with it; on Android the status
bar's icons dark on a light window again.

- **Gloss in the scheme's colors** (`glossTone(s, v)`, `glossDetail`):
  every part that was steel blue or blue -- the navigation, tool, search
  and title bars, their bordered buttons and Done, the chosen row, the
  default button and a pressed one, the switch, the chosen segment, the
  slider, the progress bar, the chosen tab's glyph, check marks and values
  at a row's end, table headers and footers, the picker's band, the info
  button, the alert, the action sheet, the popover -- is drawn in the hue
  of the scheme's highlight (`accentColor`), as colored as iOS 6's blue
  parts were and as deep (a grayish highlight grays them); Gloss Light's
  own stays the blue of then. Its window is the scheme's color, without
  pinstripes.
- **Gloss's menus as popover lists**: the menu bar a bar lit from above,
  its titles white, the open one a bar button held down; a menu, a
  submenu, a context menu in a dark frame round a white list, an arrow up
  at its title, a line between rows, a band between groups, check marks in
  the scheme's hue (`glossPopoverFrame`, `glossMenuEdge`); a combo box's
  list the same, the chosen item ticked at its end.
- **Gloss closer to then**: a soft shadow under a navigation bar, a
  second line of light along a bar's top, the knobs of the switch and the
  slider shining on their top half over a softer shadow, the chosen
  segment shaded as pressed in, the chosen tab's glyph lit from above.
- **Retro Music 1.1**: in Gloss (its look kept under a new name, once);
  on a tablet or a computer the sections in a list down the left with
  what plays and its controls, the page beside it under its own
  navigation bar; Settings > Spotify and Settings > YouTube walk through
  connecting them step by step, a button to each page (Spotify for
  Developers; Google Cloud's project, its YouTube Data API v3, its
  credentials), the Redirect URI copied with a tap, the Client ID and the
  key pasted, the key tried with a search and what a refusal means in a
  sentence; Settings > Appearance a page of its own.
- **Retro DNS 1.7**: the new Gloss.
- **Android: the status bar's icons on a light window** (Glass Light,
  Gloss Light, any light scheme): drawn with the GPU, the colors under the
  status and navigation bars were read from the processor's picture, which
  is not drawn then -- the icons went white on white. They are read from
  the frame the GPU shows now (`uirelays`' Android glue). Retro Atelier
  5.17.4 with it.

## 0.75.0

Two more looks beside Classic and Glass: Matte, flat and sharp, and
Gloss, as phones drew their controls in 2012; the controls phones have,
for phones and desktops alike: a navigation bar, a search bar, rows in
groups, picker wheels, a number with - and +, page dots, rows with
actions behind them, an action sheet, an alert, an action bar, a bottom
sheet, a popover. Retro DNS 1.6 a phone app in them; Retro Music 1.0,
Spotify and YouTube in one player; Retro Atelier 5.17.3 with Layout >
Booklet.

- **The Matte look** (`uiLook = lookMatte`; Look: Matte in
  `appearanceSettings`): flat and sharp -- one color a face with a thin
  line round it, corners of 3 pixels, the highlight a clear blue: a check
  box ticked, a switch on, a page's chosen tab, two lines of it under a
  title bar and round a field that has the keys; a slim shadow under what
  floats. Its schemes: Matte Light and Matte Dark (`MatteLight`,
  `MatteDark`).
- **The Gloss look** (`uiLook = lookGloss`; Look: Gloss): glossy -- a
  shine on every button's top half, a deep outline and a white line under
  it, fields cut in, the window in pinstripes, title bars, tool bars and
  navigation and tool bars lit from above in steel blue, a switch that says
  ON and OFF, a thin progress bar. Its schemes: Gloss Light and Gloss Dark
  (`GlossLight`, `GlossDark`). Picking a look with a scheme of before, or
  with another look's own, takes its own (light or dark as it was:
  `lookSchemes`). The test of every look on the GPU covers both.
- **Gloss, drawn as then** (matched to the iOS 6 reference sheets): push
  buttons light gray lit from above with a gray line round them, their
  labels bold, the default one blue with white on it, blue while pressed
  (`glossButtonFace`, `glossTwoTone`; `buttonFace(primary = ...)`,
  `buttonInk(pressed, enabled, primary)`, `buttonLabel`, `buttonBold`); the
  steel-blue bars lit from above (`glossBarFill`), their bordered buttons
  and Back with a point (`glossBarButton`); the switch as phones had it
  (blue with ON, gray with OFF, a round knob as tall as it); segments white
  to gray, the chosen one blue; a slider's track cut in, blue to a white
  knob; the progress bar thin, blue in a gray track, its percentage after
  it; the stepper (`quantity`) one piece with - and +, after the number;
  the chosen row blue (`glossBlue`); bolder chevrons; the tab bar black and
  glossy; the tool bar (`actionBar`) white glyphs without words, a glow
  round the one pressed; the popover's dark frame round its white inside;
  the search bar lighter than the navigation bar, its box a white capsule;
  the status bar black over an app's own bars; twelve spokes for busy; the
  red count with a white ring. Glass's busy sign spokes too; Matte's an
  arc.
- **Matte, flat and sharp**: a switch as a slot with a block of a knob and
  grip lines; radio buttons a ring with the highlight's dot; a slider's thin
  line to a ring of a knob; the tab bar dark, the chosen one marked along
  its top.
- On phones the window's caption follows the look (Gloss's steel blue, its
  title white); an app with bars of its own leaves it out (`appNavBars`),
  the status bar over it black (Gloss, Matte) or the window's (Glass). In the newer looks a page's scroll
  bar on a touch screen is a thin line over its content (`overlayBars`,
  `scrollLine`). `RETRO_LOOK` picks the look (classic, glass, matte, gloss)
  as `RETRO_THEME` picks the colors. `polygonShaded`, `discShaded` in
  `retroui/gfx`: shapes lit from above.
- For a control of your own: `matteLook()`, `glossLook()`, `titleBar(r,
  active)` (a title bar's band as the look draws it), `barFace(r)` (a tool
  bar's), `tintedFace(r, color)` (a button's face in a color of its own: a
  destructive one's red), `glossBar()`. `glassLook()` is true in all three
  newer looks; `frostedGlass` stays Glass's.
- **Controls from phones** (`retroui/mobile`, in every look, with the
  mouse, the keys, fingers and screen readers):
  - `navBar(title, back, action)`: a phone's navigation bar -- the title in
    the middle, Back (Alt+Left too) and a button; `NavPick`.
  - `wheelPicker(items, sel)`: a picker wheel -- dragged and flung, a row
    clicked, the mouse wheel, the arrows, a letter; `wheelPicker(count,
    item, sel)` made as it shows. `dateWheels(d)` (in the order
    `dateStyle` writes a day) and `timeWheels(h, m, minuteStep, hours12)`.
  - `quantity(v, lo, hi, step)`: a number between - and + (held, it goes
    on).
  - `pageDots(page, pages)`: the dots of a phone's pages.
  - `swipeRow(title, actions, detail, glyph)`: a row with actions behind
    it -- swiped or dragged aside, Left and Enter, a right click;
    `SwipeHit`.
  - `actionSheet(open, title, actions, destructive)`: the actions, Cancel
    apart -- from the bottom on a phone, in the middle elsewhere.
  - `bottomSheet(open, title): ...` (a handle, dragged down to close) and
    `popover(open, anchor, width): ...` (a bubble with an arrow to its
    control).
  - `tableGroup(header, footer): ...` with `tableRow(title, detail,
    accessory, glyph, subtitle, picture, tint, selected)` (a chevron, a
    check mark, an info button of its own; an icon on a tile, a cover; the
    row whose page is beside the list drawn chosen; `TableHit`),
    `tableSwitch` and `tableButton`: rows in groups as a phone's settings.
  - `alertBox(open, title, message, buttons, cancel)`: a phone's alert that
    waits for an answer; `searchBar(s)`: the search box on a bar, with
    Cancel; `actionBar(actions, back, signature)`: a screen's actions along
    the bottom; `wheelGroup: ...`: wheels as one picker, one frame and one
    band (`dateWheels` and `timeWheels` are).
  - The gallery's Forms & Code > Phone page shows them all; docs/controls.md
    has a part for them (`SHOTS_MD=file SHOTS_ONLY=...` writes chosen
    examples' parts of the guide, to put in it by hand).
- **Retro DNS 1.6**: on a phone in the Glass, Matte or Gloss look, a phone
  app -- a tab bar (DNS, Servers, Favourites, More), a navigation bar,
  pages that slide in, the VPN's switch, the servers in rows in groups (the
  one picked ticked, each one's page from its info button, its addresses
  copied with a tap), Test All Servers and Pick the Fastest as buttons
  under the groups, an alert before a server of yours is deleted; on a
  tablet the sections in a list down the left and the page of the one
  picked beside it, each under its own navigation bar. Its APK starts in
  Gloss (its look is kept under a new name, once).
- **Retro Music 1.0** (`examples/music.nim`, new): Spotify and YouTube in one
  player through their own services -- Spotify's Web API with your own
  developer app (search, playlists, liked songs, played lately) and Spotify
  Connect (your Spotify apps and speakers play, Premium; this is their
  remote: play, pause, next, seek, the device), the YouTube Data API (music
  videos) and YouTube's embedded player, lyrics from LrcLib timed to the
  song; a tab bar, a mini player and pages on a phone, the pages beside a
  list on a computer. `tableRow(picture = ...)` shows covers.
- **Retro Atelier: Layout > Booklet**: a booklet's format (A5 or B5 saddle
  stitch, an A4 sheet; New Booklet), its grid in millimeters, a folio and a
  running head on the outside -- not on the cover, the blank pages and the
  back cover --, its pages one at a time, in spreads or on the printer's
  sheets.
- **A dialog is known by its title** (`beginDialog`), not by where its
  `open` flag is: one drawn from a proc's own flag -- the Color dialog's --
  had it on the stack, at an address the same each frame only by luck;
  under AddressSanitizer each frame's was another, the dialog never the
  one on top: no keys, no Tab (`test_input` failed the nightly's
  sanitizers).
- Retro Atelier: an adjustment dialog closes with its document (Close All
  under it read the document closed: UBSan, `test_photoleaks`).
- The assistant (`retroui/aichat`): an OpenAI model that reasons refuses
  function tools through chat completions; the chat asks it again with
  `reasoning_effort: "none"`, and so since (`AiChat.noReasoning`,
  `reasoningRefused`; `chatRequest(..., noReasoning)`).
- Windows: the release signs its programs (Authenticode, time stamped,
  `retrokit sign`) when the repository's secrets hold a code signing
  certificate (`WINDOWS_KEY_PEM`, `WINDOWS_CERT_PEM`, `WINDOWS_CHAIN_PEM`);
  their version says their internal and original file names too
  (`tools/winicon.nim`). BUILDING.md: what to do when an antivirus calls a
  Nim program a virus (issue #11).
- Tests: `test_apps`'s last view read its loop's tuple after the loop
  (ASan: stack use after scope); timing checks give the sanitizers more
  time (`test_imagetrace`, `test_mapview`, `test_photo`). The hand pass
  (`test_handpass`) answers Cancel when a finger's Esc, the phone's Back,
  asks "Quit Retro Atelier?" -- with the dialog known by its title, the
  next Enter quit it, where before it was a new dialog each frame and let
  the Enter go; and a headless test whose app ended with input still to
  come fails (`tests/harness.nim`), instead of running frames forever.
  In the Classic look with Matte Light's colors, the palette tabs behind
  the front one have dark labels (`paletteTabFace`; white on light gray
  before, `test_hardening`).

## 0.74.0

The terminal speaks kitty's keyboard and graphics protocols and takes the
app's menus; the Glass look lit from above, its fields, tabs, groups,
menus and lists rounded; the rounded shapes drawn by spans, the
terminal's rows by runs. Retro Atelier 5.17.2: artboards as the drawing
program has them, Column Rules down the gutters picked, the color
picker's swatches; the new Glass look, in a third less time.

- **The terminal speaks kitty's keyboard protocol** (`retroui/terminal`): a
  program that pushes its flags (`CSI > flags u`, popped with `CSI < u`,
  set with `CSI = flags; mode u`, asked with `CSI ? u`; a stack for each
  screen) gets its keys as kitty sends them -- Esc, Tab, Enter and
  Backspace told from Ctrl+[, Ctrl+I, Ctrl+M and Ctrl+H, Ctrl, Alt and
  Super with any key (`CSI code;mods u`), the keypad's keys, keys let go
  (flag 2), the shifted key (4), every key as an escape (8) with its text
  (16) (`kbFlags`, `kittyKeyBytes`).
- **And kitty's graphics protocol**: the pictures a program sends
  (`ESC _G ... ESC \`: RGB, RGBA or PNG, zlib'ed or not, in pieces, by id
  or number, from a file too) are shown in their cells, scaled to the cells
  asked for, under the text or over it, and scroll with their lines into
  what scrolled off; placed again, deleted (by id, number, cell, row,
  column, all), asked about, answered (`OK`, `ENOENT`, `EBADPNG`) unless
  told to be quiet; 320 MB of them kept at most. The cell's size in pixels
  is told to the program (`CSI 14 t`, `16 t`, `18 t`, the window's pixels
  with its size). `showPicture(png, cols, rows)` shows one of the app's own
  (`pictureCount`, `imageCount`).
- **Menus for the terminal**: `terminalView(term, menu = proc () = ...)`
  puts the app's own items in its right-click menu, between Copy, Paste,
  Select All and the terminal's own (Clear Scrollback, Reset, Reset and
  Clear); `terminalEditItems`, `terminalViewItems` (its text bigger,
  smaller and back: Ctrl+Shift+=, Ctrl+Shift+-, Ctrl+Shift+0, `zoomText`)
  and `terminalItems` put them in the app's menu bar. `findText(text,
  back, matchCase)` finds in all it kept and scrolls to it, `selectNone`,
  `reset(clear)`, `selectionStart`. The gallery's Terminal page has a
  Terminal menu while it is shown, a find bar (Ctrl+Shift+F) and a picture
  shown by kitty's protocol. In the Glass look the terminal is a rounded
  field.
- **The Glass look, more beautiful**:
  - buttons and what is on (a check box ticked, a switch, a slider's part)
    lit from above, their faces shaded from top to foot
    (`roundRectShaded`, on the CPU and the GPU alike), a softer shadow
    under them;
  - text boxes, lists, combo boxes, spin boxes, the search box and the tag
    box rounded fields with the highlight's ring while they have the keys
    (`fieldFace`); a combo box one field with a chevron, a spin box's
    arrows a stepper; a list's rows lit and chosen as pills;
  - a page's tabs a segmented control over a rounded card, `segmented`
    the same (`glassTrack`); groups and cards rounded cards with their
    titles at their tops (`glassCard`), a caption group's strip rounded;
  - menus and dropped lists rounded with a soft shadow under them
    (`softShadow`), their separators inset; dialogs with a deeper shadow,
    their title bar's buttons drawn with fine strokes; document tabs' x's
    seen on every tab.
- **Rounded shapes drawn by spans** (`roundRect`, `roundRectShaded`,
  `roundFrame`, `patchRoundRect`): a row at a time, filled between the
  corners, only the corners' pixels and a frame's sides worked out --
  not a coverage for every pixel of the shape as any shape's. On the GPU
  its middle and its sides are rectangles and its corners small masks kept
  in the atlas by their shape -- not a mask as big as it, a card the size
  of the window -- the same pixels as the CPU's (`test_gpu` in the Glass
  look). A see-through span is mixed in by one
  kernel for all its pixels (`blendConstRow`, SSE2 or the compiler's
  vectors), and the corners' points are worked out once
  (`quarterArcs`). A window full of controls in the Glass look, every
  pixel redrawn at 1600 x 1000: 3.3 ms, where 0.73's plainer Glass took
  4.9 to 5.1 and the new one drawn as any shape 13 to 18
  (`tests/bench_glass.nim`, docs/benchmarks.md). The shadows under menus, dropped lists and
  dialogs are bands round their edges (`patchRoundRect`'s `width`): a
  frosted surface no longer blurs its own shadow.
- **The terminal drawn by runs**: a row's backgrounds a fill for each
  run of one color, its letters a command for each run of plain ASCII in
  one color and style (`textCells`: each letter in its cell, where it
  would be alone -- the same pixels), its colors worked out once for
  cells that share them. A screen of 195 x 65 colored cells redrawn: 2.1
  ms, from 3.8; a line written to it, 1.7 ms from 3.9; its frame built in
  0.3 ms, from 0.7 to 1.1.

- **Retro Atelier 5.17.2**:
  - a chart or a map is one thing to the Move tool: a click on its bars,
    its labels or between them picks it whole -- moved, scaled, turned
    as one -- where it picked a bar alone, or the page under it;
  - the color picker ("Select color") shows the swatches under its
    field -- the Swatches panel's, or the kit's own (`defaultSwatches`)
    -- and any Color Library's colors from a list beside them: a click
    takes one (`pickerSwatches`); its buttons no wider than their column;
  - a text box's gutter is 12 points when none was given -- a pica, at the
    document's resolution (50 pixels at 300 ppi), where it was 12 pixels
    (a millimetre on a page for print);
  - Column Rules as the layout program has them (`ColumnRule`): down every
    gutter or only those ticked (`gutters`), solid, dashed, dotted, two
    thin lines or a thick and a thin (`kind`), tinted (`tint`), a dashed
    or dotted rule's gaps filled (`gapColor`), shifted sideways
    (`offset`), the text frame's height or the text's, offset from the
    top and the foot;
  - a placed picture (a Smart Object) moved with the Move tool takes its
    box with it: its pixels moved and its corners stayed, so the box
    showed where it was placed -- and Free Transform or a Smart Filter
    drew it back there; a nudge's corners are undone with its pixels;
  - Overprint Preview no longer stops the app: the table of how inks
    print (`printedFast`) was made by every core at once, each over the
    others', and read where one had been freed -- now made once, under a
    lock, before the cores read it. Separations and Overprint Preview are
    worked out on the processor where the GPU draws the view (there they
    showed the image as it is);
  - **artboards as the drawing program has them**: pages of the canvas
    the document keeps (`Doc.boards`, `Artboard`), not layers -- the
    artwork lies anywhere, on one or round them on the canvas, and goes
    with the artboard it is on. The Artboard tool (in the Move tool's
    place, V): a box dragged where there is none is a new one; a click
    picks one, a drag moves it with its artwork (Move/Copy Artwork with
    Artboard, in the options bar), Alt+drag a copy of it and its
    artwork; its eight handles size it (Shift: in proportion; Alt: from
    its middle), what is on it following by its Constraints; a double
    click its options. The canvas grows round them as they are made or
    moved -- the view kept where it was --, see-through round them as a
    pasteboard, each artboard's paper under its artwork (white, black,
    none or a color); their numbers and names over them, the picked one's
    handles, a center mark, cross hairs and video safe areas when its
    options say (View > Show > Artboards, Ctrl+Shift+H). The options bar:
    a preset (Letter, A4, Phone, Web...), which way round, New, Delete,
    its name, X, Y, W, H, Options, Rearrange All, Export. Window >
    Artboards: them in their order, a click fits one in the window, its
    name typed over, New, Duplicate, Delete, Move Up and Down, Delete
    Empty Artboards in its menu. Artboard Options: name, preset, size,
    place, orientation, the marks, the paper. Object > Artboards: Convert
    to Artboards, Rearrange All Artboards (grid by row or column, a row,
    a column, right to left, the spacing, with the artwork or not), Fit
    to Artwork Bounds, Fit to Selected Art; View > Fit Artboard in
    Window, Fit All in Window. New Document makes so many artboards on a
    see-through canvas. Artboards to Files, Artboards to PDF (each a page
    of its own size, its type and shapes as vectors) and Export for
    Screens take them over their paper. Kept in the file; a file of
    before has its artboard groups made artboards when it is opened
    (`boardsFromGroups`). In the kit (`retroui/photocc`): `addArtboard`,
    `moveArtboard`, `duplicateArtboard`, `resizeArtboard`,
    `deleteArtboard`, `artboardArt`, `rearrangeArtboards`,
    `fitArtboardTo`, `convertToArtboards`, `deleteEmptyArtboards`,
    `renameArtboard`, `reorderArtboard`, `artboardName`, `growCanvasFor`;
    `keepInView` (`retroui/photowidgets`).
- **A web page keeps its threads on a phone**: a browser that will not
  give the page the shared memory its threads were built with (1 GB for
  the gallery, 2 GB for Retro Atelier: a browser on 32 bits keeps no
  gigabyte in one piece) gets half as much, down to 256 MB, before the
  page falls back to one thread -- where a job (the gallery's Count)
  held the window until it ended. The gallery's Jobs page says when it
  runs without threads.

- Tests: the harness's `run` goes on while the kit holds events
  (`eventsWaiting`) -- keys a frame's busy work had read into the kit's own
  list were left there, and `test_photobookapp` lost four of six Tabs on a
  busy machine.

## 0.73.1

- **Retro Atelier and the Control Gallery live on GitHub Pages**
  (https://foxoman.github.io/retroui/): a new workflow (`pages.yml`) builds
  them as web pages when main is pushed, or by hand, and puts them there
  with a front page (`docs/pages/index.html`).
- CI: the guide shows `frosted` (the check that the guide names every control
  of the kit stopped 0.73.0's run before its tests).

## 0.73.0

What Freya, the Rust toolkit, has and the kit did not: a terminal with
your shell in it, real frosted glass and masks, data loaded once and
shared between pages, timed steps and a box that flies across the
window, a box's first sight and its size changed. Retro Atelier lets go
of every closed image -- its commands and its tools tried one by one --
and its menus and dialogs are frosted glass in the Glass look. Retro
Atelier 5.17.1.

- **A terminal** (`retroui/terminal`, from what Freya has): `terminalView(term)`
  shows the user's shell -- or `top`, `vim`, a build -- through a
  pseudo-terminal on Linux, macOS, the BSDs and Android, and Windows 10's
  pseudo-console (1809 and later; cmd.exe, PowerShell), as xterm draws it:
  16, 256 and RGB colors, bold, italic, underlined, inverse; the screen a
  full-screen program draws on and leaves; a scroll region; the lines that
  scrolled off kept (10,000) to scroll back to; wide characters; lines and
  boxes drawn whole from cell to cell; the keys as xterm sends them (the
  arrows in a program's own mode, F1 to F12, Ctrl and Alt); text chosen with
  the mouse (a word, a line), copied and pasted (bracketed for a shell that
  asks); the mouse and the wheel to a program that asks for them; its size
  told as the box changes. Without a program it shows what the app writes to
  it. The gallery's Terminal page runs your shell. (`test_terminal`)
- **Real frosted glass** (from what Freya has): `backdropBlur(r, radius,
  tint, corner)` blurs what is drawn under `r` so far, the tint over it,
  its corners rounded and smooth -- on the CPU (the frame drawn in phases:
  up to the blur, the blur, on from it) and on the GPU (read back, made
  smaller, blurred, drawn back with its filter) alike. A blur is kept
  while what is under it stays the same: a menu's item lit or a dialog's
  caret draws only that again, over the kept blur. In the Glass look the
  menus, the dialogs and the lists a combo box drops down are frosted
  glass now -- what is under them shows through, blurred
  (`frostedGlass`; "See-through menus and dialogs" in the Appearance
  settings to turn it off).
- **Masks**: `masked(r, corner): ...` keeps what is drawn in it inside
  `r` with its corners rounded -- a picture in a circle, a card's content
  in its rounded corners -- the edge smooth; one inside another too.
- **Surfaces**: `surface Surface(blur: 16, face: ..., corner: 12, shadow:
  6, border: ...): ...` -- a panel blurred, shadowed and rounded, what is
  put in it kept in its corners; `frostedSurface()` the Glass look's own,
  `drawSurface(r, s)` one at a rectangle of the app's. (`test_backdrop`:
  what is under a blur smoothed, its corners and a mask's keeping what
  was there, a change near a blur or far from it or over it the pixels of
  a whole frame, the GPU's frames the CPU's.)
- **Data loaded once and shared** (`retroui/queries`, from what Freya
  has): `query("feed:" & url, proc (): seq[Episode] = loadFeed(url),
  maxAge = 15 * 60_000)` loads on a worker the first time it is asked;
  every page asking for the key that frame and after gets the one entry
  -- `loading`, `value` (`has`), `failed`, `error`. Too old, or
  `invalidate("feed:")`, it is loaded again with its value still shown; a
  failed load is tried again a second later (then two, four) before it is
  told, the value before it kept; `setQuery` puts a change in at once;
  one nobody asks for in `keepFor` is let go of. The gallery's Jobs page
  shows two views of one load. (`test_queries`)
- **Timed steps, one after another** (`retroui/motion`, from what Freya
  has): `played(open, [tween(0, 90, 400, cvExpo), tween(0, 1, 250,
  cvBack)])` -- a value each, from `a` to `b` along a curve, one after
  another or `together`, played forward while `open` and back from where
  they are when it turns false (closing, the last step first); `loop`
  goes round while on (a spinner). Eleven curves (`Curve`: Linear, Quad,
  Cubic, Quart, Quint, Sine, Expo, Circ, Back, Elastic, Bounce), slow at
  the end, the start or both (`eased`). With less movement asked, at the
  end at once.
- **A box that travels across the window** (`travelled(r, key)`): a card
  drawn in a grid, then in the dialog that shows it bigger, flies from
  the one place to the other, in the window's own coordinates (`glided`
  glides a box within its row or column).
- **A box coming into sight, a box of another size** (`retroui/core`):
  `appeared(r, key)` is true the frame a box can first be seen -- and
  again when it is scrolled back into view: a long list's pictures loaded
  for the rows scrolled to only; `resized(r, key)` the frame it is laid
  out at another size; `onScreen(r)`. (A control Tab moves to was already
  scrolled into view by its scroll panel.) The gallery's Motion page has
  the steps and the travelling box.
- **Retro Atelier lets go of a closed image.** Edit > Fade, Generate
  Vector, Record Timelapse and Text in Picture kept the image they were
  opened on -- its layers and its history -- for as long as the program
  ran, and an AI request in flight kept its own; the Gap tool, the
  transform tools and the warp tools kept the image they were last
  dragged on; closed, the image is let go of now (`forgetDoc`). A new test
  runs every command of the program (900 and more) and every tool of the
  tool box (156, dragged, double-clicked) on an image, closes it and counts
  the documents still alive: none (`test_photoleaks`).
- CI: a test that fails as a 32-bit program shows how in the log (the
  sanitizer's message, the end of its output), which the CI does not keep.
  `test_http` no longer fails on a machine busy with other tests (the
  nightly's three rounds of four at once): its requests from four threads
  are known to be answered side by side by its server counting them, not
  by the clock, and its timeout is of a second against an answer 8 s away.

## 0.72.0

Every tool of Retro Atelier with an icon of its own, a brush's outline
as you paint, an eyedropper in the Color panel that takes a color from
anywhere in the window, the swatches and libraries there to choose
from, the Glass look (frosted, rounded controls, Glass Light and Glass
Dark), every glyph of a font to put in the text, three Arabic families
carried, a chart's text as big as the chart, and the Open dialog on
Android in your own folders; and Arabic set right where it was not:
a lam-alef lost beside a bullet, a justified line out of its box.
Retro Atelier 5.17.0.

- **The Glass look** (Appearance: **Look: Glass**; `uiLook = lookGlass`):
  every control as frosted glass instead of 3.1's raised gray --
  capsule buttons lit along their top with a hairline and a soft shadow,
  check boxes, radio buttons and switches rounded and in the scheme's
  highlight when on, a slim scroll bar thumb, menus with a soft shadow and
  the chosen item a rounded pill, rounded group boxes, tabs and focus
  rings -- at the same sizes, so nothing moves. Two schemes made for it,
  **Glass Light** and **Glass Dark** (`GlassLight`, `GlassDark`), and it
  goes with every other scheme but the high-contrast ones. For an app's
  own controls: `glassLook()`, `glassFace`, `glassWell`, `glassAccent`,
  `selectFill`, `roundFrame` (`retroui/gfx`).
- **Every glyph of a font** (Window > Glyphs, Show: Entire Font):
  the font of the text being typed, each glyph drawn in it -- the Allah
  ligature, ornaments, a logo in the private area, a ligature or a
  stylistic set's form no character has -- a click puts it in the
  text, with the OpenType feature the font makes it by turned on for it
  alone. Opening it while typing (the bar's Glyphs, Window > Glyphs) --
  or Character, Paragraph, any panel -- no longer ends the typing. In the
  kit: `glyphPicker` (`retroui/textwidgets`), `fontGlyphs`
  (`retroui/textengine`: each glyph and what to type for it, checked by
  shaping), `charMap` (`retroui/ttf`), `glyphRecipes`
  (`retroui/otshape`: what the font's single, alternate and ligature
  substitutions make, of what).
- **Three Arabic families carried** (`retroui/arabicfonts`,
  `carryArabicFonts`; 640 KB packed): Scheherazade New and Lateef,
  SIL's naskh faces for Arabic, Persian, Urdu, Pashto and Sindhi, and
  Markazi Text, Regular and Bold each, under the SIL Open Font License.
  Retro Atelier offers them.
- **A list on the paragraphs you choose**: bullets and numbers (the
  Paragraph panel) go to the paragraphs the selection is in while
  typing, not every paragraph of the box; each paragraph's own format
  says whether it is a list's (`hasList`), and the numbers go on across
  a paragraph that is not. A justified paragraph of its own format no
  longer runs under its mark.
- **Arabic set right**:
  - a character the font lacks -- a bullet before Arabic words -- no
    longer sends the whole run to another font, a letter at a time
    (لأ, لإ and لا lost in some fonts, the letters in other shapes):
    the font shapes what it has, the bullet comes from another;
  - a line that breaks after "(Justified" in an Arabic paragraph shows
    the space it breaks at at its end, not in its middle (Unicode's
    rule L1): it was a space wider than its box;
  - a justified line the Paragraph Composer made a little too long has
    its spaces narrowed, kashidas or not, and a paragraph's last line
    too: not out of its box;
  - a kashida is stretched by its tatweel's ink, not its advance: a
    font whose tatweel is inked wider than it steps (Dubai's) drew it
    on past the line, out of the box.
  - lam with alef maksura (إلى، على) is one glyph again in a font that
    has it only as a presentation form, as HarfBuzz 15 makes it
    (U+FC43; Traditional Arabic of Windows 3.1);
  - the Arabic fonts of Windows 3.1 shape as HarfBuzz shapes them:
    Simplified and Traditional Arabic (a symbol map, the font page in
    OS/2) read through HarfBuzz's private-use map, the ones encoded as
    Windows-1256 with its own lookups for them (their joining forms,
    lam-alef, shadda with a vowel).
- **Shaped as HarfBuzz, laid out as Unicode says, checked.** 13 Arabic
  fonts (the three above, Noto Naskh and Noto Sans Arabic, FreeSerif,
  Reem Kufi, Dastkhat, Dubai, four Traditional Arabic files of Windows
  3.1 and later) each shaped a paragraph of fully voweled Arabic and its
  words, 269 runs, as HarfBuzz 15 does, every glyph, cluster, advance
  and offset; test_otshape now holds 6124 runs (the carried families'
  and two fonts made as Windows 3.1's among them). The bidirectional
  algorithm passes every line of Unicode 18's own conformance tests
  (BidiTest and BidiCharacterTest: 861,948 cases, test_bidi). Both are
  in the kit's own Nim, nothing linked.
- **The font list: the fonts you used last first**, then every family
  A to Z (`fontListOrder`, `recentFonts`, `noteFontUsed` in
  `retroui/textwidgets`; Retro Atelier remembers the last eight).
- **Bigger swatches** to click: 20 pixels a side (30 for a finger,
  `swatchSize`), each framed, the one under the pointer outlined with
  its color in a tooltip.
- **A transparent color wherever one is wanted.** The color picker has
  an Opacity (a slider and a number, **Transparent** and **Opaque**, the
  colors over a checkerboard, #RRGGBBAA typed) where a color may be
  see-through: a gradient's color stops (and the Gradient Editor's own
  Transparent button: the gradient fades out to that stop, its color
  kept), a shape's fill and stroke and their gradient's second colors
  (the Options bar, the palette, Properties, live shapes), a line, a
  fill layer's color, type, a paragraph's shading, a table's fills and a
  cell's, a chart's card. Its swatch shows the checkerboard through it.
  In the kit: `colorWell(..., alpha = true)` and
  `openColorDialog(..., alpha = true)` (the Color dialog with its
  Opacity, Transparent and Opaque), `checkedFill` (`retroui/extras`);
  `colorPickerDialog(..., alpha = true)`, `ColorPickerState.alpha`,
  `alphaSwatch` (`retroui/photowidgets`).
- **A text box's eight handles** with the Type tool: its corners and
  the middles of its sides size the box, the text flowing in it again at
  its size (the Move tool's scale it); bigger for a finger.

- **Retro Atelier: every tool its own icon.** 69 tools showed another
  tool's icon (the nine Graph tools one chart, the Type tools one T,
  the Symbol and liquify tools a zoom or a warp); each now has its own,
  drawn as the others, with its line twin for the dark schemes -- on the
  toolbar, its groups, the Options bar and the vector tools' strip. A
  test keeps it so: no two tools with the same icon.
- **The brush's outline.** The brush, pencil, eraser, stamp, healing,
  blur and toning tools show their tip's own outline at the pointer (an
  ellipse at its angle, a sampled tip's shape), as Preferences >
  Cursors says (normal: where it paints at least half; full size); and
  when a brush tool is picked or its size or tip changes, its outline a
  moment in the view's middle with its size under it -- a finger has no
  pointer to show it at. (`retroui/photopaint`: `tipOutline`.)
- **The Color panel's eyedropper**: a press anywhere in the window --
  a picture, a swatch, the toolbar -- takes the color shown there, the
  press its own (nothing painted); Alt picks the background color. And
  the panel's colors to choose from: the Swatches or any of the color
  libraries, each color's name in the status line.
  (`readScreenPixel`, `screenPixelRead`: the screen's pixel, read as the
  next frame is drawn, by the GPU or the CPU; `swatchGrid(key = ...)`.)
- **A chart's text as big as the chart**: an infographic's title,
  labels and legend grow with its box (a chart drawn across a page no
  longer has 14-pixel labels); the Chart dialog shows the sizes it will
  have. (`chartTextSizes`.)
- **Android: the Open dialog in your folders.** It opened in the app's
  own cache (where the files other apps hand it are copies); it starts
  in your Pictures now, Places (the star) goes to the phone's storage
  and its folders, and without Android's access to your files a line
  asks for it (Allow Access to Your Files...). (`pickerFolder`.)
- **Pattern Options with a big tile** (found by a random-input run): its
  preview, three times three of the tile, was made at full size -- a
  tile thousands of pixels a side took gigabytes, and failed. It is at
  most 600 pixels a side now, sampled; the tile saved stays whole.
- Maintainers: `tools/genicons.py` and `tools/genlineicons.py` write
  into `src/retroui` again; the first changes only the icons' constants,
  count and names in `pixelicons.nim` (the rest of it is kept), the
  second only the twins' table, and adds the new glyphs to the icon font
  keeping the old ones exactly.

## 0.71.0

Retro Atelier 5.16.0 takes what was missing from today's photo, drawing
and layout programs: of the 850 tools, filters, commands and extensions
counted in four of them, 640 were here, and most of the rest are now --
53 drawing tools, a dozen filters and adjustments, the layout program's
commands, the file and photo commands, and generative edits through your
own AI service. From Whisker (a Rust UI kit): values kept across
`retrokit run --watch`'s reloads, signals, and `retrokit run --android`.
And faster where the profiler said, and lighter: a paragraph wrapped in
half the time, every window's text drawn faster, a Photoshop document
opened in half the time with a third of the memory it took, and what
0.70's nightly run found, fixed. Retro Atelier 5.16.0, Retro Files
3.7.1, Retro Podcast 1.2.2.

- **Retro Atelier: 53 new drawing tools**, each with its help card
  (F1), in the drawing tools' families on the toolbar:
  - transform: Rotate, Reflect, Scale, Shear (round a reference point:
    a click sets it, Alt+click types the numbers), Reshape, Free
    Transform, Puppet Warp;
  - liquify: Warp, Twirl, Pucker, Bloat, Scallop, Crystallize,
    Wrinkle -- the shape's outline worked like clay; Mesh Warp (a grid
    over a layer of pixels), Deform (bones in a chain);
  - Blend; Live Paint Bucket and Live Paint Selection;
  - the eight Symbol tools (Sprayer, Shifter, Scruncher, Sizer, Spinner,
    Stainer, Screener, Styler);
  - nine Graph tools (column, stacked column, bar, stacked bar, line,
    area, scatter, pie, radar: a box dragged, its numbers typed);
  - Shaper (a rough rectangle, ellipse, triangle, polygon or line drawn
    becomes a neat one; a scribble over shapes takes them away), Print
    Tiling, Page, Gradient Feather, Color Theme (five colors of a place
    to the swatches), Corner, Point Transform, Contour, Vector Crop,
    Transparency, Fill, Area (the Measurement Log);
  - Touch Type (one letter moved, sized, turned -- still text), Area
    Type, Type on a Path, Vertical Area Type, Vertical Type on a Path;
  - and the Median Brush with the Blur tools (dust and specks painted
    away).
- **Retro Atelier's new filters and adjustments** (`retroui/photomore`):
  - **Shake Reduction**: which way and how far the camera moved found
    from the picture's cepstrum (the spectra of up to nine windows
    averaged: a shake of 11 pixels at 30° found as 12 at 29°), then taken
    out by Richardson-Lucy along it -- the picture turned so the shake
    runs along the rows, a running sum a pass, the change turned back
    onto the lightness and held to the local range, so it does not ring;
  - Adaptive Wide Angle (fisheye, perspective, full spherical), Bilateral
    Blur, Multi Band Sharpen, Texture Detail, Ambient Occlusion, Glitch,
    Remove Background Gradient; Filter > Render > Flame, Tree (five
    kinds) and Picture Frame (seven);
  - adjustment layers with numbers (`paramAdjust`): **Split Toning**,
    **Color Grading** (shadows, midtones, highlights, global), Infrared;
    Channel Inversion (a color negative, a black and white one, an
    infrared swap), Mixed Light Correction, Tone Compression, Tone
    Stretch, **SDR to HDR** (the highlights given back their light, the
    document made 32 bits a channel); Hue Curves' two more curves
    (Saturation vs Saturation, Luminance vs Saturation);
  - Layer Mask > From Luminosity Range, From Hue Range, Compound Mask
    (Affinity's).
- **Retro Atelier's drawing and type commands**: Make and Release
  Compound Path, Add and Remove Anchor Points, Divide Objects Below,
  Split Into Grid, Clean Up (stray points, unpainted objects, empty text
  paths), Objects on Path, Make Pixel Perfect, Soft Mix, Create Object
  Mosaic, Create Trim Marks, Step and Repeat, Convert Shape, Open and
  Close Path, Reverse Spine and Front to Back, Make Gradient Perceptual
  (Oklab stops), Hatch Fill, Convert to Artboards, Rearrange All
  Artboards, Fit to Artwork Bounds; ten more live shapes (diamond,
  double and square stars, segment, two callouts, tear, crescent, cloud,
  cat); **letters turned one by one** (`CharStyle.rotation`), **Type on a
  Path's effects** (`TextData.pathEffect`: Rainbow, Skew, 3D Ribbon, Stair
  Step, Gravity), Area Type's frame (`WrapOptions.frameOf`: an inverted
  wrap for one type layer), Change Case, Smart Punctuation, Fit
  Headline, Auto Style, Quick Apply, Insert Sidenote, Dynamic Text; the
  Scatter chart (`ckScatter`).
- **Scale Strokes & Effects** (Retro Atelier: Preferences, the Scale tool's
  bar and its dialog): a shape made bigger or smaller with Free Transform,
  the Scale tool or Transform Each takes its strokes -- its brush, its
  Appearance strokes, its dashes and ends -- and its layer style with it
  (`scaleStrokes`, `scaleFx` in `retroui/photo`; `areaScale` and
  `carryShots(..., strokes = true)` in `retroui/photowarp`). Off, as before:
  the stroke keeps its width.
- **Retro Atelier's layout commands**: Create Guides, Adjust Layout,
  Create Alternate Layout (scaled or re-centered), Insert HTML, Basic and
  Directional Feather, Clipping Path (traced from the picture), Multi-State
  Objects, Content-Aware Fit, Stroke Styles (dashed, Japanese dots, thick -
  thin...), Flattener Preview, Articles (the reading order), Window >
  **Accessibility Check** (text too small or too faint, a picture with no
  alternative text, overset text, a missing font, too few pixels for
  print, an empty frame, spelling), Merge Document, Export and Place
  Snippet.
- **Retro Atelier's file and photo commands**: the **Measurement Log**
  (Image > Analysis: recorded, exported as CSV), Define Custom Shape (the
  Shapes panel's Defined set, kept), Transform Selection, Copy CSS and
  Copy SVG, New Layer Based Slice, Manage Missing Fonts, Conditional Mode
  Change, Delete All Empty Layers, Flatten All Layer Effects and Masks,
  Layer Comps to Files, Artboards to PDF; File > Export > **Color Lookup
  Tables** (what the adjustment layers do, as a 33 x 33 x 33 .cube),
  Render Video (the Timeline, or a timelapse of the work), **Zoomify**
  (Deep Zoom tiles with a page that zooms and pans), Save for Web (JPEG,
  PNG-24, PNG-8, GIF, WebP, its size seen), Content Credentials (how the
  picture was made, as a plain record beside it -- not signed);
  Generate > **Image Assets** (layers named like files saved as files with
  each save); **Version History** (the last twenty saves kept); Record
  Timelapse; the Script Events Manager; **droplets** (a script on the
  desktop: pictures dropped on it opened, an action played, saved --
  with the new command "Play Action: NAME"); Focus Merge; the
  **Astrophotography Stack** (light, dark, flat and bias frames, lined up
  on the stars by phase correlation, stacked by mean, median or sigma
  clipping: the noise of six frames down by 60%); Image > 360 Panorama >
  Edit and Apply 360 View; Decompose Layers; Layer to 3D (a relief, as a
  .glb); Select > People.
- **Retro Atelier's Generative Edits** (Edit > Generative Edits, through
  the image service of Edit > AI Connector -- nothing is sent until you
  set one): Generate Background (the subject kept), Generative Upscale
  (twice or four times, a tile of 1024 at a time, their edges blended),
  Style Transfer (from words or from another open picture, set beside the
  one sent), Camera Angle, Rotate Object, Recompose, Remove Ambient
  Effect, Smart Portrait, Makeup Transfer, Landscape Mixer -- each a new
  layer or document to keep or throw away; and through the AI service:
  Generative Recolor, Text to Pattern (seamless), Generative Shape Fill,
  Rewrite, Turntable. Not here, and why: editing together live (it needs
  a server), opening .indd and .af files (closed formats; IDML opens),
  video layers (no video decoder), signed C2PA credentials. Everything
  new is in Arabic too.
- **Values kept across `retrokit run --watch`'s reloads**
  (`retroui/keep`, from Whisker's hot reload that keeps state): `keep
  page, names` -- each comes back as the run before left it, so a change
  to the code is seen with the app where you were. Off but in `--watch`
  ($RETRO_KEEP_STATE); anything `std/jsonutils` writes and reads; a value
  whose type changed starts from what the code gives it.
- **Signals** (`retroui/signals`, from Whisker's fine-grained
  reactivity, for an immediate mode app): `signal`, `computed` (worked
  out again only when what it read changed -- found by itself, a read in
  an `if` counted when that branch ran; a computed value whose answer did
  not change leaves what reads it alone) and `effect`; setting one asks
  for a frame.
- **Strix for the kit** (`tools/strix.sh`, the Strix workflow, by hand):
  AI agents that build and run the kit in a sandbox and report the
  security holes they can show, pointed at what a file, a page, a message
  or another program can make an app do (`tools/strix/instructions.md`).
- **`retrokit run APP.nim --android`**: built as an APK, installed on the
  phone adb sees, started, its log shown here until it ends; with
  `--watch`, again on every save.

- **A paragraph wraps in half the time** (`paragraph`, `wrapLines`). Each
  word is measured once and the line's width carried on (`LineMeter`:
  `lineMeter`, `add`, `width` -- each time the very number `textWidth`
  gives for the whole line, its sum made in the same order); before, each
  line was measured again for every word it got. The benchmarks' document
  (40 paragraphs wrapped to a new width every frame): 1.65 to 0.86 ms a
  frame. The same lines as before: 7,800 paragraphs and widths in
  `test_text` say so, one by one.
- **Text is mixed into the screen faster**: a glyph's coverage four pixels
  at a time in 16-bit lanes, a lane a channel (SSE2's own multiply of
  eight; the 32-bit lanes before had none on SSE2), the very pixels of
  before -- every coverage, through no table and two, in `test_simdkit`,
  with GCC, clang, without SSE2 and without the kernels. The type
  benchmark 13% faster, the dashboard 7%.
- **A Photoshop document opens in half the time and holds a third of the
  memory while it opens** (`loadPsd`): the file's bytes let go once read,
  the decoded document given to ours (`docOfPsd` takes it as `sink`: a
  parameter read by its nested procs was copied whole into their
  closure), a layer as big as the canvas taken as it is, the others let go
  as each is placed, and the merged picture not read when there are
  layers (`readPsd`'s `merged`). A 40 MB file of five layers: 2.1 s to
  1.0 s, at the most 844 MB to 340 MB -- what a web page keeps, its memory
  never shrinking back. **Its picture while it opens** (and an Open
  dialog's preview of one without a thumbnail) reads only the merged
  picture (`readPsd(data, layerPixels = false)`): 959 ms to 234 ms, at
  the most 408 MB to 178 MB.
- **46 MB less for a document open** (Retro Atelier): what is under the
  current layer, kept mixed to paint faster (`Doc.below`), is made only
  where a stroke needs it -- before, opening a picture of layers made the
  whole of it and then did not use it. The 40 MB file open: 362 MB to
  316 MB.
- **Fixed: Retro Atelier did not answer while Browse Assets fetched what
  was inserted** (a hang report from Windows: the window's thread was in
  `downloadFile`, waiting for curl). A download made on the thread that
  draws keeps the window alive now -- the busy box drawn, the system's
  events read -- and the box's Cancel (`beginBusy(..., cancel = true)`)
  ends it ("cancelled"); on Android the app's Java part is asked from a
  thread of its own meanwhile (Android calls an app that does not answer
  for 5 seconds not responding). Browse Assets' Insert and Open as
  Document can be cancelled.
- **Windows downloads through WinHTTP, Windows' own** (`downloadFile`;
  `retroui/http`'s `winDownload`): curl, a console program, flashed a
  window up for every download. Written to the file as they come, gone on
  with from a part (a Range), redirects followed, stopped and cancelled
  between pieces, the system's proxy and certificates. The kit's other
  programs started on Windows start without a window too (PowerShell's
  speech, Blender's glTF). `test_downloads` checks a download against a
  server of its own on every system -- on GitHub's Windows too.
- **Fixed: kashidas in the wrong place** in justified Arabic, on the canvas
  and in the PDF alike. In a font that draws two letters as one glyph
  (Traditional Arabic's بر, ير, لى), the kashida went before that glyph --
  after the word's end ("أكبرـ", "إلىـ"); no kashida goes inside a font's
  ligature now. And a tooth (ب ت ث ن ي) before a final Reh or Yeh is
  never drawn out between them but before the tooth, as the scribes do
  ("أكـبر", "لـيرى", not "أكبـر", "ليـرى").
- **Retro Atelier's About box and splash screen say what it is now**: a
  studio for pictures, drawings and pages (they still said an image
  editor). The About box's line under the name, and the splash screen's
  lines, are shown in the app's language (`aboutBox`, `splashBox`: they
  were drawn as written).
- **Fixed: a right-to-left paragraph split into columns of its own**
  (Paragraph > Span Columns > Split Column) drew its second column
  outside the box, to the left of it, and its first at the left. Its
  sub-columns are in the box now, the first at the right, as Arabic
  reads (`test_textcompose` checks it in one column and in two).
- **Fixed: the picture off to one side in an Arabic interface, drawn by
  the GPU** (a phone, a tablet): Retro Atelier's page was drawn where the
  frame would be if it were not mirrored -- in steps after the window
  changed size, its text away from its caret -- while its box and what
  is drawn over it were where they belong. A GPU's picture and the
  checkerboard under it keep their place in device pixels of their own,
  and the mirroring moved only their box; it moves them too now (the
  3D view and the stroke painted behind the picture with them).
  `test_bidi` checks the checkerboard kept and mirrored, `test_gpu` the
  GPU's frame in Arabic against the CPU's.
- **Fixed: a space typed at the end did not move the caret**: it stayed
  at the word, and the next word came a space away from it -- in Arabic
  as in English. A paragraph's last spaces are not part of its width
  (they hang, as in every layout program), but the caret after them goes
  past them now (`test_textengine`; `test_atelierextras` types Arabic on
  the canvas key by key, in the English interface and the Arabic one).
- **The Arabic interface says more in Arabic**: a text glued from fixed
  parts and values -- `"Could not open " & name`, `"Page " & $i & " of "
  & $n` -- has its parts translated by `tr` (and so by every control)
  when the table has them, with their spaces, as keys: Retro Atelier's
  status line, its labels and menus with a number or a name in them were
  English. And 117 more of Atelier's texts in Arabic; `tools/arabiccheck.py`
  (in CI) lists a text Atelier shows with no Arabic.
- **Fixed** (0.70's nightly and release runs):
  - **Retro Mail for Windows did not link with zig** (the Release
    workflow): Nim's `std/selectors` names Winsock's library for GCC and
    VC++ only; `nimble exe` names it for zig's clang.
  - **Retro Files stopped answering** (the soak: "no frame for 754 s"):
    a copy, a move or a zip that took in a device, a pipe or a socket
    (/dev/zero never ends, a FIFO waits for a writer for ever) read it.
    The file jobs leave one as it is and say so (`specialFile`); the
    errors of a job are shown in the UI's language.
  - **A feed's numbers** (libFuzzer): a length of many parts, or a year of
    any size, overflowed (`parseDuration`, `parseFeedDate`: refused now);
    the libFuzzer harness keeps a Defect's input itself
    (crash-defect-...) and is built with `-d:noSignalHandler`, so that
    libFuzzer keeps its own -- Nim's handlers took its abort, and the
    nightly kept nothing.
  - **Type 1 fonts as 32-bit programs** (UBSan): the decryption multiplied
    two 16-bit numbers, which C makes signed ints first -- an overflow.
    In 32 bits without a sign now (`retroui/fontconv`,
    `retroui/pdfreadfonts`).
  - **A leak in a test under the sanitizers** (`test_otshape`): Nim 2.4.2
    leaks a copy of each string of a literal array in a `for` whose runes
    are read (docs/nim-bugs.md 8; the kit's own code has none). The tests
    that failed with others running and passed alone now show in the CI's
    log how they failed the first time.

## 0.70.0

Every font Windows has opens now, and Arabic is shaped as HarfBuzz shapes
it even in a font with no shaping tables, Hebrew, Thai and Lao too; a
command search in every app with a menu bar; placeholder text in Latin and
Arabic; the Windows programs built with zig's clang by default. Retro
Atelier 5.15.0 brings what the Affinity apps do best: studios, a help card
for every tool, the Mask and Tone Brushes, Hue Curves, live blends,
symbols, constraints, G2 curves, a diffusion gradient, Procedural Texture
and an isometric grid.

- **Traditional Arabic, and the other Arabic fonts of Windows 3.1 and
  95, draw as they should.** Those fonts have no Unicode map: their
  glyphs are at 0xF200 plus a byte, one glyph for each joining form, no
  shaping tables. The kit reads that old encoding (`legacyArabic` in
  `retroui/ttf`: the table worked out by drawing each of the font's glyphs
  against today's Traditional Arabic) and finds each letter's forms in it;
  before, they fell back to FreeSans. When an old font and a Unicode one
  share a family name and style, the Unicode one is drawn.
- **Arabic shaped as HarfBuzz shapes it in a font without the
  features**: the joining forms and the ligatures (lam-alef, lam-lam-heh,
  beh-meem... shadda with its vowel) from the presentation forms the
  font's map has, as HarfBuzz's Arabic fallback makes them; marks placed by
  their class above or below the letter, stacked, when the font has no
  GPOS (HarfBuzz's fallback mark positioning, joiners passed over as
  HarfBuzz 15 does); and variation sequences (cmap 14: an ideograph's or
  an emoji's form). The shaping test now has 4,779 runs that must equal
  HarfBuzz 15.0.0's -- 473 of them new: 185 in a font with no layout
  tables at all (Arabic, Latin with accents, variation sequences), 288
  in Hebrew and Thai.
- **Hebrew, Thai and Lao shaped as HarfBuzz shapes them**: Hebrew's points
  in the order its shaper puts them (patah or qamats, sheva or hiriq, then
  meteg), the presentation forms of letters with dagesh, rafe and the shin
  and sin dots for a font that does not place marks itself, the font's
  GPOS only under its Hebrew script; Thai and Lao's SARA AM taken apart
  into NIKHAHIT and SARA AA, the NIKHAHIT moved back over a tone mark (น้ำ
  as Uniscribe and HarfBuzz draw it).
- **Placeholder text** (`retroui/lorem`): `lorem(paragraphs, language)` --
  Lorem Ipsum's Latin, Arabic written for the kit (plain sentences about a
  page being laid out, Arabic-Indic digits in a few), or the two in turn
  -- each paragraph three to five sentences, no two together alike, the
  same each time; `loremWords` for a title; `loremSentenceEnd` to cut at a
  sentence.
- **Procedural Texture** (`retroui/proctexture`, the Affinity filter): a
  picture made or changed by a formula for each of red, green, blue and
  alpha and one shared value, with where the pixel is (x, y, rx, ry, cx,
  cy, rad, ang), its colors, four sliders and noise, fbm, cells, rnd,
  wave, smoothstep...; twelve presets (clouds, wood, marble, stripes,
  checkerboard, vignette, halftone dots, ripples, film grain, sun rays,
  cells, duotone). A formula that cannot be read says what and where.
- **Shapes and layout in the kit**: `smoothCurvature` (G2: at every smooth
  point the curve bends as much on either side, `pathCurvatureJump` says
  how much it did not); a freeform gradient spread by diffusion
  (`ShapePaint.diffuse`, `freeformDiffusedAt`: Laplace's equation on a
  grid, coarse to fine, 9 ms, kept with the file); Constraints
  (`Layer.pins`: a side kept, both sides stretched, centered, scaled when
  an artboard changes size -- `pinnedBox`, `fitLayerTo`,
  `resizeArtboard`); Symbols (`makeSymbol`, `insertSymbol`,
  `keepSymbols`: change what is in one instance and the others change the
  same, each where it is; undo brings them all back); an isometric
  perspective grid (`isometric`: planes at 30 degrees, no vanishing
  point).
- **Fonts of every kind** (`retroui/fontconv`, made TrueType when read):
  the bitmap fonts of Windows (.fon, .fnt: MS Sans Serif, Courier,
  Fixedsys, System, Terminal -- each size a face, "Regular 13px", each
  pixel a square, sharp at its size), PostScript Type 1 fonts (.pfb, .pfa:
  Adobe Type Manager's, accented letters made of two), WOFF web fonts,
  CFF2 (Adobe's variable fonts, at their default), symbol fonts typed as
  Windows types them (Wingdings, Symbol: "a" is alpha), fonts with only a
  Mac map, cmap formats 6, 13 and 14. The font folders list a file that
  could not be read and say why (`unreadFontFiles`; a WOFF2 web font:
  not read yet).
- **A command search in every app with a menu bar** (`retroui/commandhud`):
  Ctrl+Shift+P opens it (`commandHudKeys`), a few letters of each word
  find the command in any menu or submenu ("sv as" is File > Save As...),
  the ones chosen lately first, Enter does it exactly as its menu would.
  It reads the menus the app already draws: no code to write.
- **The Windows programs are built with zig 0.15's clang** (`nimble exe`,
  CI and the release): every module optimized with the others (ThinLTO),
  for Windows 10 and 11; MinGW's GCC where there is no zig 0.15, or
  `RETRO_WINCC=gcc` (Windows before 10, and a table of the program's procs
  for a window that stops answering). CI's artifact RetroAtelier-windows is
  zig's now, RetroAtelier-windows-gcc GCC's.
- **Retro Atelier: Text Wrap is easy to find.** Window lists its panels A
  to Z (Text Wrap was among the A's), Ctrl+Shift+W shows it (InDesign's
  Ctrl+Alt+W is Close All here), Properties has a Text Wrap part with a
  button for the panel, and the task bar under a shape (or a picture
  where there is type) has it too. Edit > Search lists the commands done
  lately first.
- **Retro Atelier 5.15.0, from the Affinity apps**:
  - **Studios**: Window > Workspace keeps the panels, the toolbar's tools
    and the options bar under a name of your own; Delete, Export (a
    .rworkspace file) and Import (on another computer).
  - **A help card for every tool**: resting on a tool shows what it does
    and its keys; F1 while the card is up opens the tool's help.
  - **Painting on type or a shape makes a pixel layer** above it (a group
    or an adjustment layer too), not the question to rasterize it
    (Preferences > Performance, on by default).
  - **The Mask Brush** (with the Brush tools, B): paints the layer's mask
    -- one made if it has none, the Background made a layer first --
    black hiding, white showing, Alt the other; the pixels untouched.
  - **The Tone Brush**: dodge and burn that can be taken back -- it paints
    white or black on a Tone layer of its own (50% gray in Soft Light).
  - **Hue Curves** (Image > Adjustments, and an adjustment layer): hue vs
    hue, saturation and lightness along the color wheel.
  - **Live blends**: Make Blend's group remembers how it was made; move or
    change either end and the steps follow; Expand Blend makes them
    shapes of their own.
  - **Symbols** (Layer > Symbols): Create Symbol, Insert another instance,
    Detach; change what is in one and the others change the same.
  - **Constraints** (Properties, for a layer on an artboard): Left, Right,
    Top, Bottom, Center Across, Center Down, Scale; the Artboard tool sizes
    an artboard by its bottom right corner, and what is on it follows.
  - **Smooth Curvature (G2)** (Object > Path Operations), **a Diffusion
    method for the Freeform Gradient**, **Filter > Render > Procedural
    Texture...** (a live preview, the presets, the formulas), and
    **View > Perspective Grid > Isometric**.
  - **Type > Fill with Placeholder Text...**: English (Lorem Ipsum),
    Arabic, the two in turn, or your own; how many paragraphs, or as many
    as fill the box (cut at the end of a sentence); its text replaced or
    added to. Paste Lorem Ipsum (for actions and scripts) does it at once
    as it was set last.
- **Fixed**: a PDF whose dictionary was nested too deep leaked its last
  key (the value now read before the key is put in the table); a PDF
  number of a hundred digits overflowed in the standard library's parse
  (the reader adds up its digits as a float now); `busyTick` can be called
  from any thread (only the one that draws runs the hook), so zlib and the
  font readers are safe on the font folders' thread; a vector map tile
  with a coordinate past what an int holds crashed (`retroui/mvt` adds
  them up in 64 bits and clamps; five minutes of libFuzzer find nothing
  now), and the libFuzzer harness stops at a Defect instead of going on
  with its error set; a font made from a symbol Type 1 font, and the APNG
  test's CRC, did not build or run as 32-bit programs; the thread count
  test waits a moment for another test's worker to end; Retro Atelier's
  Browse Assets offers only the library it carries under the soak's random
  input (an hour of clicks downloading 4K textures measured the files, not
  a leak).

## 0.69.0

What 0.68 added, put to work in the kit and its apps: text that changes
size drawn three times faster (the profiler found where), the GPU
renderer in a web page, the inspector
showing where each frame's time goes, Generate Vector as the kit's own
dialog (Retro Atelier 5.14.0 and Retro Board 1.7.0 use it), and the Book
sample laid out with 0.68's engine. Retro DNS 1.5 gets past networks that
block encrypted DNS by its name, goes on to another server when one stops
answering, says why a lookup failed, and keeps a block list.

- **Text that changes size draws three times faster.** The glyphs drawn
  on the CPU are kept in a cache twice as big (16,384), each glyph with two
  places in it instead of one: two glyphs of a frame no longer push each
  other out to be drawn again every frame. The bench's type scene (24
  lines in 48 sizes and four faces): 4.2 ms a frame to 1.4 ms, its glyphs
  drawn again 400 a frame to 12 -- found with the frame profiler, which
  put three quarters of that frame there; 0.1 MB more at rest.
- **Generate Vector is the kit's** (`retroui/aivector`): `newVectorAsk`
  and `vectorDialog` -- the words, the content type, the app's colors if
  asked, the request on a worker, the SVG handed back -- so any app has
  Retro Atelier's dialog. Retro Atelier uses it; **Retro Board** has File
  > Draw from Words (the art put on the board as a picture) and an AI
  Connector of its own (a service, or a model on the device). Its words are
  in the kit's Arabic.
- **The Book sample shows the 0.68 engine**: the title page has margins
  of its own and the master's items hidden, its title's two lines one
  width with kashidas; the running head's rule is a paragraph rule; the
  story has footnotes numbered again on each page; a table at the end,
  sorted by its column of months.
- **Retro DNS 1.5** (version code 8): on Android, where a network blocks
  encrypted DNS by the server's name, the VPN finds its TLS hello cut and
  from then sends it in pieces of 40 bytes, so no piece holds the whole
  name (as GreenTunnel does) -- or, where the server's certificate is for
  its address too (1.1.1.1, 8.8.8.8, 9.9.9.9), connects by address with no
  name at all (`glue/java/.../SplitTls.java`: only Retro DNS's own queries;
  the certificate checked as always). VPN > Switch When a Server Stops
  Answering (on): three failures in a row and it goes on to the next of
  your favourites, then the fastest the tests found, saying why; every
  failure says why in plain words ("it timed out", "its certificate is not
  trusted", "the connection was cut as it said hello"). VPN > Block List:
  names answered "no such name" on the phone, sending nothing -- a name a
  line and its subdomains, `!name` an exception (as zapret's host lists),
  a hosts file's lines as they are. `glue/tests/check.sh` tests the Java
  on a computer, against a TLS server of its own.
- **The GPU renderer in a web page.** `retrokit web --gpu` (or
  `Retro.boot({ gpu: true })`) draws the frames as a desktop does: the
  canvas's WebGL 2 as OpenGL ES 2 (`drivers/webgles.nim`, retro.js's
  `glu`), the textures, buffers and shaders of the desktop's renderer, the
  canvas keeping the last frame so only what changed is drawn again.
  Where the browser's GPU is a software one (SwiftShader) the CPU's frames
  stay, as they do without `--gpu`; `?gpu=1` in the address tries it on
  any. `tests/web/gpu.js` compares the GPU's frame with the CPU's in
  Chromium, with and without threads: no pixel more than 24 levels apart.
- **The inspector shows where the time goes** (F12 over any app): the
  frame profiler is on while its panel is shown, and the panel has the
  last frames' spans -- the app's code, finishing, putting it on the
  screen, the CPU's and the GPU's drawing, each one's average and longest
  -- and the counters (glyphs drawn, draw calls, bytes sent). Hidden, the
  profiler is off again (unless the app or `RETRO_TRACE` has it on). The
  kit's heavy parts are spans of their own now, so every app that uses
  them shows them: a picture's composite and its view (`retroui/photo`:
  Retro Atelier), an HTML page and a Markdown text laid out (Retro Mail,
  the chat apps); Retro Board marks its shapes and counts those drawn.
- **Retro Atelier for Windows again.** The 0.67 and 0.68 releases had no
  Atelier .exe: built with link-time optimization, its main module's
  object had more sections than MinGW's COFF holds ("file too big"), so
  that one build failed. The big-object form (`-Wa,-mbig-obj`) is no way
  out -- GCC's LTO plugin does not read it --, so with GCC that one module
  is compiled without LTO (`localPassC`), the rest of the program still
  optimized when linked. `RETRO_WINCC=zig nimble exe` builds with zig's
  clang instead (`tools/zigcc.sh`, `RETRO_ZIG_TARGET=x86_64-windows-gnu`):
  every module optimized with the others by LLVM (ThinLTO: Atelier's full
  LTO needs over 6 GB to link), no COFF limit -- with zig 0.15 (`pip
  install ziglang==0.15.2`): 0.16 and 0.17 leave their own C library's
  names undefined in a Windows program linked so, a C program of three
  lines too. zig's linker writes no symbol table, so that build has no
  table of procs for a window that stops answering. CI builds Retro
  Atelier's .exe both ways on every push (the run's Artifacts:
  `RetroAtelier-windows`, `RetroAtelier-windows-zig`).

## 0.68.0

The layout program's pages, as asked: tables edited as it edits them --
edges dragged, cells split, rows and columns made even, the body sorted,
rows kept together --, a page's or a master's own margins and columns, a
master's items made a page's own, a photo inside a frame across the spine,
a box's first baseline and its columns' widths, footnote options and a
table of contents set as asked with PDF bookmarks, Hyphenation Settings,
Paragraph Rules, Underline and Strikethrough Options, OpenType's figure
styles, positional forms and stylistic sets; point text justified, an
Arabic title's lines one width with kashidas. A frame profiler that shows
where each frame's time goes, and the GPU sending a third less a frame and
keeping its glyphs (a skyline atlas that grows). Vector art from words, by
the user's AI service or the device's own model.

- **Tables edited as a layout program edits them** (`retroui/textengine`):
  a table's columns and rows as laid out (`TextLayout.gridCols`,
  `gridRows`, `gridRtl`), their edges found under the pointer
  (`tableEdgeAt`) and dragged (`dragColumnEdge`: the columns either side
  change, or with `grow` only the one before it and the box as much wider;
  `dragRowEdge`: the row at least so tall); columns and rows made even
  (`distributeColumns`, `distributeRows`); a cell split across or down
  (`splitCell`: a merged cell parted, else a row or column put in and the
  other cells merged over it, a column's width halved); the body sorted by
  a column (`sortTable`: numbers by their value, words as a dictionary has
  them -- Arabic with its marks passed over and its alefs as one --, empty
  cells last, each row's cells' looks and height going with it); a row no
  taller than so much, kept with the next row, started in the next box
  (`TableRowFmt.maxHeight`, `keepNext`, `startNext`); the header left out
  of the first box and the footer out of the last
  (`TableStyle.skipFirstHeader`, `skipLastFooter`); `tableParts`; all kept
  in the file and in IDML. A right-to-left table's column widths are its
  columns' own now (they were taken from the other end).

- **Margins and columns of a page or a master** (`retroui/photobook`):
  `PageMargins` on a page and on a master (`BookPage.margins`,
  `Master.margins`) -- a page's own, else its master's (or the master it is
  based on), else the book's (`marginsOf`, `masterMargins`, `bookMargins`);
  `setPageMargins`, `setMasterMargins` (kept within the page, 1 to 12
  columns); `marginBox`, `columnBoxes`, `snapLines` and `boxed` by page or
  by master; kept in the book's file and in IDML both ways. IDML's Left and
  Right margins are written as the inside and the outside, as the layout
  program reads them (a left page's were written the other way round).
- **A master's items made a page's own** (`retroui/photobook`,
  `retroui/photo`): `overrideMasterItem` (the layout program's
  Ctrl+Shift+click: the item unlocked on that page, to change there, the
  master's left off it -- `BookPage.overrides` --, the rest of the master
  still followed), `overrideAllMasterItems`, `removeLocalOverrides` (all,
  or those given: the master's items as on the master again),
  `detachFromMaster` (ordinary layers of the page from then on),
  `setHideMaster` (`BookPage.hideMaster`), `overridable` and
  `Layer.noOverride` (a master's item its pages may not make their own);
  a page's copy of a master item knows which it is (`Layer.masterUid`,
  `masterId`; `fromMaster` is the master it came from, the page's or one
  it is based on); an override undone is the master's again; kept in the
  book's file. In IDML a page's own items are written as its items; the
  layout program's override list is not written yet.
- **A photo inside a frame across the spine** (`retroui/photobook`): a
  layer clipped to a frame (Place Into, Put Inside) goes on past the
  spine with its frame, clipped to the frame's part on the facing page --
  it went across as a picture of its own, not clipped, or not at all;
  inside a frame that stays on its page it shows nothing there; a frame
  moved wholly past the spine takes what is inside it along. Place Into
  sizes the picture to the whole frame, past the page's edge too (it
  covered only the frame's part on the page).
- **A box's first baseline and its columns' widths** (`retroui/textengine`):
  `TextData.firstBase` (`FirstBaseline`: the ascent, the capitals' height,
  the leading, the small letters' height, fixed) and `firstMin` (at least so
  far under the top); `colMode` (`ColumnMode`: so many columns, columns of a
  fixed width -- as many as fit, the text as wide as they are --, or as many
  as keep each no wider than `colWidth`) and `columnsOf`; kept in the file
  and in IDML (`FirstBaselineOffset`, `MinimumFirstBaselineOffset`,
  `UseFixedColumnWidth`, `UseFlexibleColumnWidth`).
- **Footnote options as the layout program has them** (`retroui/textengine`,
  `NoteOptions`): `restart` (the numbers from the first again in each box
  -- each page --, by the references' order there), `affixIn` (the prefix
  and suffix round the reference, the note's number or both), `refNormal`
  (the reference as big as the text, on its line), `between` (room between
  footnotes), the line above them standing in (`ruleIndent`), so far above
  (`ruleOffset`), in dashes (`ruleDash`); kept in the file.
- **A table of contents set as asked** (`retroui/booklists`): `TocOptions`
  for `tocText` -- the page number after the entry, before it or none
  (`TocNumbers`), what is between them, the leader, the entries sorted, a
  style for each level and for the title; `tocEntries(hidden = true)` takes
  text on hidden layers too. `Book.tocStyles` keeps a table's settings by
  name in the book's file (TOC Styles).
- **Typesetting as a layout program sets it** (`retroui/textengine`):
  Hyphenation Settings (`ParaStyle.hyphWord`: the shortest word broken,
  `hyphAfter`, `hyphBefore`: the letters at least before and after a
  hyphen, `hyphLimit`: hyphens on lines one after another -- the
  Single-line Composer --, `hyphZone`, `noHyphCaps`, `noHyphLast`);
  `balanceRagged` (a paragraph not justified broken into lines as even
  as they can be); `singleWord` (`SingleWord`: a justified line of one
  word spread, or at the left, middle or right); `autoLead` (Auto
  Leading, % of the size); Paragraph Rules (`ruleAbove`, `ruleBelow`:
  `ParaRule` -- weight, color, the column's width or the text's, offset,
  indents, dashed); Underline and Strikethrough Options
  (`CharStyle.ulWeight`, `ulOffset`, `ulColor`, `stWeight`, `stOffset`,
  `stColor`); figure styles and positional forms (`FigureStyles`,
  `withFigureStyle`, `figureStyleOf`, `PositionalForms`,
  `withPositionalForm`, `positionalFormOf`) and three more OpenType items
  (Scientific Inferior, Numerator, Denominator); all kept in the file.
  A right tab at a box's edge keeps its text on its line: a table of
  contents' page number was sometimes put on a line of its own, the sums
  of the widths a hair over the box.
- **Point text justified** (`retroui/textengine`): text not in a box whose
  paragraphs are justified has each line as wide as its widest, set where
  its lines were -- an Arabic title's second line lengthened at its joins
  (Insert Kashida) to the first one's width; Justify All did nothing to
  point text (its lines only went from the left). In IDML, a right-to-left
  paragraph's alignment is read by the page's sides, as it is written: the
  layout program's Right Align is where its lines start (its lines went to
  the left).
- **Vector art from words** (`retroui/aivector`): `askVector` asks the
  user's AI service -- or, offline, the device's own model -- for a
  subject, a scene, an icon or a pattern (`VectorKind`), in given colors,
  as an SVG of plain shapes; `vectorAnswer` finds it in the answer's words
  and keeps it to what draws (`safeSvg`: shapes, groups and gradients, no
  scripts, pictures, text, links, events, styles or paint from elsewhere),
  for `placeSvg` to make shapes of.
- **A read after free with Nim 2.4.2** (docs/nim-bugs.md, 7): `s.add
  s[^1] + x` is built to make room in `s` first, then read `s[^1]` where
  the seq was. Make Blend's lengths along a path came out wrong now and
  then (and Replace Spine's, the Width tool's points); a JPEG XL decoder's
  levels, a merge's weights and the widgets' ids took the same shape. Each takes the
  value first now; `tools/addcheck.py` finds the shape (on every push).
- **A frame profiler** (`retroui/frameprof`): `RETRO_TRACE=trace.json` (or
  `startTrace`) writes every frame as a Chrome trace (chrome://tracing,
  ui.perfetto.dev, Speedscope) -- the kit's spans (the app's code,
  finishing the frame, putting it on the screen; the CPU's drawing and
  sending, the GPU's drawing and swap) and counters (the GPU's draw calls,
  vertices, bytes, flushes, atlas uploads and wipes, pictures' pixels sent;
  the pixels the CPU drew); an app's own with `profiled(name): body` and
  `profCount`; `lastFrames` and `summary` for the last 120 frames. Off, a
  span is a test of one bool. `tools/bench.nim` adds them to its numbers
  with `RETRO_BENCH_PROFILE=1`, `python3 tools/bench.py --profile` to the
  page (which keeps the apps' table now).
- **The GPU sends less a frame**: a rectangle is four corners and two
  triangles of an index buffer kept on the GPU (it was six corners): a
  third fewer bytes sent a frame (the list scene: 175 KB to 117 KB). The
  atlases of glyphs and icons are packed by a skyline, start smaller (1024
  and 512 pixels a side) and grow to 4096 and 2048 (as the GPU allows)
  before they are emptied: a page of type in 48 sizes and four faces sends
  an eighth of the glyphs' pixels it did (447,000 a frame to 57,000), the
  atlas never emptied (it was every fifth frame).
- **Retro Atelier**: a table's column edges and row feet dragged with the
  Type tool (Shift: the table wider), the pointer showing where; Type >
  Table: Insert Rows... and Insert Columns... (several at once, above or
  below), Delete Table, Select (Cell, Row, Column, Table -- the cells lit as
  cells), Split Cell Horizontally and Vertically, Distribute Rows Evenly and
  Distribute Columns Evenly, Sort... (by a column, ascending or
  descending); Table Options' Skip First and Skip Last; Cell Options > Rows:
  Maximum, Start Row (In Next Frame), Keep with Next Row.

- **Retro Atelier**: Layout > Margins and Columns... for the page shown or the
  master being edited (As the Master's, As the Book's to take its own
  away; View's toggle is Show Margins and Columns now); Type > Text Frame
  Options in tabs -- General (columns: Fixed Number, Fixed Width, Flexible
  Width; the inset; Ignore Text Wrap), Baseline Options (the first
  baseline, its least distance), Auto-Size, Column Rules; the four sides of
  a frame's inset, a cell's inset and a paragraph's shading and border
  (its offsets and its weights, each side its own now) typed with a link
  that makes them the same.

- **Retro Atelier**: Ctrl+Shift+click on a master's item on a page makes it the
  page's own; Layout > Masters: Override All Master Page Items, Remove
  All Local Overrides, Remove Selected Local Overrides, Detach All Objects
  from Master, Detach Selection from Master, Hide Master Items, Allow
  Master Item Overrides on Selection (while editing a master).

- **Retro Atelier**: Layout > Table of Contents: TOC Style (kept by name in the
  book: Save Style), a paragraph style for each level's entries, Page
  Number (After Entry, Before Entry, No Page Number), Between, Leader,
  Sort Entries in Alphabetical Order, Include Text on Hidden Layers,
  Create PDF Bookmarks (each entry one, on its page, made again with the
  table), Replace Existing Table of Contents. Type > Footnotes: Restart
  Numbering Every Page, where the prefix and suffix show, the reference's
  position, the space between notes, the line's indent, offset and
  dashes.

- **Retro Atelier**: the Paragraph panel's Hyphenation... (Words with at
  Least, After First, Before Last, Hyphen Limit, Hyphenation Zone,
  Hyphenate Capitalized Words, Hyphenate Last Word, Balance Ragged Lines)
  and Paragraph Rules... (Rule Above, Rule Below: weight -- 1 pt to start
  --, color, width, offset, indents, dashed), Justification's Auto Leading and Single Word
  Justification; Type and the Character panel's menu: Underline Options...
  and Strikethrough Options...; OpenType > Figure Style, Positional Form
  and Stylistic Sets (the font's own, by the font's own names).

- **Retro Atelier**: Edit > Generate Vector... -- vector art from words (Subject,
  Scene, Icon, Pattern; in the foreground and background colors if asked)
  by the AI service or this device's model, made as shapes in a group
  named after the words, in the selection or the middle of the image; the
  Assistant draws vector art in the conversation too (its `add_vector`
  tool: the SVG it writes kept to shapes, placed where it says).

## 0.67.0

The whole list in one release. The layout program's ways: Text Wrap as
layout programs have it -- round a picture's turned outline or its real
shape, offsets on every side, Invert, the next column, the spine, live
while an object moves --, tab stops with leaders, tables with real cells
and their styles, colour fonts and emoji, fonts with PostScript outlines.
The drawing program's: Select > Same, Align To a key object, Isolation
Mode, Draw Behind and Inside, gradients along a stroke, 3D on shapes,
dimensions, Export for Screens, DXF and EPS as vectors. The GPU: a brush's
dabs stamped on it, big brushes painted behind the stroke, the image
models' big products worked out on it where that is quicker (OpenGL ES
natively, WebGPU in a page). Retro Atelier as a web page that opens a
132 MB PSD in seconds. And from Yaqout's Arabic typesetting manual: Arabic
found as it is written either way, white spaces of a set width, Copyfit,
the Quran's text from Tanzil, Islamic patterns. Retro Atelier 5.12 has all
of it, with the three programs' keys and commands from their help, on
Android "Open with" and its own Open and Save dialog.

- **Fonts with PostScript outlines** (`retroui/cff`, new): .otf fonts whose
  outlines are CFF -- most Arabic fonts sold today, Adobe's and Google's CJK
  fonts, .otc collections -- read, drawn, shaped and put in PDFs as
  TrueType ones are: each glyph's cubic curves cut into quadratic ones
  within a thousandth of an em as the font is first drawn (`otfToTtf`;
  65,535 CJK glyphs in about a second, an Arabic font in milliseconds),
  every other table as it was. `faceInfo` names their faces; font folders,
  the system's fonts, Get Google Fonts and every font picker take them.
  The PDF reader's CFF code is this module's now (`parseCff`, `cffGlyph`),
  and no longer copies the whole font at every charstring it runs. CFF2
  (variable PostScript outlines) is not read.
- **Font folders looked through as the app runs** (`retroui/fontfolders`):
  every folder inside a font folder, to the last (on Android there was a
  limit of 4,000 files and folders), a few milliseconds each frame
  instead of all at once as the app started; `fontScan` says how far it
  has got (files and folders looked at, fonts found, the folder it is in)
  for a progress bar, `stopFontScan` stops it, `waitFontScan` finishes it
  at once (tools, tests). A desktop's folder's fonts are kept in the index
  beside the list too, by their size and time, and not opened again at the
  next start. The Font Folders panel shows the progress with Stop.
- **"Open with" on Android** (`retroapk --opens:TYPES`, new): an app in a
  file manager's "Open with" for the kinds named (VIEW and EDIT); the file
  comes through `sharedIn` as a shared one does, with `origins` -- the
  document it came from when the other app let it be written --, and
  `adoptSystemFile` (`retroui/systemfiles`, new) writes the copy's changes
  back to it as a picked document's are.
- **Text Wrap, as layout programs have it** (`retroui/photo`,
  `retroui/textengine`): the line breaker asks for each line's free spans
  beside what is in its band (`freeSpans`, public now) and sets the line in
  them in turn, right to left for Arabic. A layer's outline
  (`wrapOutline`): a placed picture's corners as it is placed -- turned or
  slanted, kept out of band by band, not its upright box --, a shape's
  narrowest box, a text box. `Layer.wrapOpts` (`WrapOptions`): an offset
  for each side in points (top, bottom, left, right, along the object's own
  sides as it is turned; files before keep their one gap), Invert (the
  text inside the outline), and for a type layer the shortest piece of a
  line set beside an object (no word left alone in a sliver). New kinds
  and sides: Jump to the Next Column (`wrap` 4: below its top the columns
  it is in take no more, the text goes on in the next one or the next
  box), toward and away from the spine (`wrapSide` 4 and 5: `Doc.spine`,
  set for a book's pages by their side as the binding has them); the side
  with more room takes the text's direction when both are the same. Kept
  in the .rpd, in Object Styles (`useWrap`), and in IDML
  (TextWrapPreference, its offsets, Inverse, IgnoreWrap -- written and
  read). Wraps round objects across the spine on both facing pages.
- **Text Wrap round an object's shape** (`wrap` 2, `wrapContour`): its
  real outline, kept until the layer or its options change -- from its
  pixels (those more solid than `WrapOptions.threshold`, 24 of 255 when 0),
  from its edges (what is not the plain background round it: a photo on
  white), from a document path (`contour` 2, `contourPath`: edit its points
  and the text follows), or a shape's own path with its stroke; drawn in or
  out by `inset` (points). Each part of the outline is kept out of band by
  band, two pixels a band, grown by the offset round every side, in place
  of the four-pixel bands of before. In IDML as the ContourOption
  (AlphaChannel, DetectEdges, PhotoshopPath and its name).
- **Text Wrap as an object moves** (`retroui/photo`): `wrapHoles` takes a
  layer where it is shown while it is moved or transformed and not put
  down yet (`setLive`'s shift or warp), so `rewrap` in the middle of a drag
  sets the text round it as it goes; a step cancelled sets it round where
  it is again. `wrapBoundary` (the outline it keeps text out of, grown by
  its offsets: to draw) and `wrapHandles` (a handle in the middle of each
  side, with the way out of it; one for round its shape); `wrapBands`
  (round its shape, band by band, each part of it).
- **Tab stops** (`retroui/textengine`): a paragraph's own (`ParaStyle.tabs`,
  `TabStop`: where, from the edge its lines start from; Left, Right,
  Center, or Align On a character -- a decimal point --; a leader that
  fills the room before it, again and again, the dots of one line over the
  next's), past them one every two ems (a tab was two ems wide wherever it
  was); `setTab`, `removeTab`. Right to left, measured from the right edge,
  numbers on their decimal point too. A Right Indent Tab ("\b"): what
  follows it ends where the lines do. Kept in JSON, in Paragraph Styles,
  and in IDML (TabList, the program's own Right Indent Tab). A paragraph
  with tabs is broken a line at a time.
- **Tables with real cells** (`retroui/textengine`): a table's cells merged
  across and down (`TableCell.rowSpan`, `colSpan`; `mergeCells`,
  `unmergeCells`), several paragraphs in a cell (U+2029 between them), a
  cell's own fill, sides (`CellStroke`), inset, place up and down
  (`vAlign`) and turned text (90, 180, 270: `LaidGlyph.angle`); each row
  as tall as it needs, at least or exactly so tall (`TableRowFmt`,
  `rhAtLeast`, `rhExactly`: what passes its foot cut off); footer rows
  (`footerRows`); too long for its box, the rows that fit and the footer
  under them, the rest on in the next box under the header again
  (`tableRow0`, `tableHead`; `noRepeat` not), right to left from the right.
  Rows and columns put in and taken out with their cells' looks
  (`insertRow`, `deleteRow`, `insertColumn`, `deleteColumn`; `tableCells`,
  `cellOfChar`). Table Styles and Cell Styles (`retroui/photo`:
  `TableStyleDef`, `CellStyleDef`, `setTableStyle`, `applyTableStyle`,
  `setCellStyle`, `applyCellStyle`; made again, the tables and cells that
  have them follow), kept in the document. In IDML: merged cells, their
  paragraphs, fills, sides, insets, Vertical Justification, rotation, the
  rows' heights, the footer -- written and read. The tables of before are
  these tables, their cells the table's look.
- **Tables of contents and indexes with dot leaders** (`retroui/booklists`):
  `tocText` and `indexText` set each entry's page numbers at the box's far
  edge -- the left one, right to left -- at a right tab stop with dots
  before them, in place of a table of two columns.
- **Colour fonts and emoji** (`retroui/ttf`, `retroui/textengine`): a
  glyph in layers of colour (COLR version 0, its colours from CPAL: any of
  its palettes, `colorLayers`; an entry of 0xFFFF the text's own colour)
  drawn layer by layer, each in its colour; a glyph that is a picture
  (sbix, as Apple's emoji are; CBDT and CBLC, formats 17 and 18, as Noto
  Color Emoji is: `colorPicture`) drawn as its picture from the strike
  nearest its size, halved again and again so it stays smooth small, turned,
  slanted and scaled with its text, on a path and in a warp. A font of
  pictures only (no outlines) is read, listed in the font folders and
  picked. A character no font of the text's has comes from an emoji font
  in the font folders (Noto Color Emoji, Apple Color Emoji, Segoe UI Emoji,
  Twemoji...); a joiner or variation selector no font has is drawn as
  nothing. `TextOutline` has `picture` and `glyph`; `isColorGlyph`. In a
  PDF the layers are filled outlines and the pictures pictures, the other
  letters still text (`PdfPage.image` takes three corners); in SVG with
  type as outlines, pictures. COLR version 1 (gradients) and OpenType SVG
  glyphs are not drawn in colour (their plain outlines are). tools/
  gencolorfont.py makes the tests' font.
- **The Gap tool's engine** (`retroui/photo`): `gapAt` finds the space
  between objects at a point -- side by side or above and below, or
  between one and the page's edge -- with every object whose edge lines up
  with it as far as they touch (or the two nearest); `applyGap` drags it:
  the gap moved (the objects one side grow, the other shrink), sized, the
  objects moved or spread instead (`GapKind`), no object less than a pixel
  and no gap less than nothing. `sizeLayerBox` sizes a frame (a box of
  type, a shape stretched, its stroke as thick); `sizable`, `objectBox`.
- **Objects carried between documents** (`retroui/photo`): `layerFor`
  copies a layer for a document of another size (its pixels and mask put
  where they go, its type, shape or placed picture moved); `placeLayers`
  puts copies in and draws them there.
- **Selecting, aligning and drawing as the drawing program does**
  (`retroui/photo`, `retroui/pathtools`, `retroui/photoshapes`):
  `selectSame` (`SameBy`: fill and stroke, fill color -- type's too --,
  stroke color and weight, opacity, blending mode, appearance, Object
  Style, font, kind of shape, kind of layer); `alignBox` (`AlignTo`: the
  selection, a key object that stays put, the artboard) and
  `distributeSpacing` (a set room between objects, out from the key
  object); Isolation Mode (`isolate`, `exitIsolation`, `inIsolation`: the
  rest not picked); `Doc.drawMode` (`DrawMode`: Draw Behind puts new shapes
  and type under everything, Draw Inside puts them inside `drawInto`;
  `drawModePlace`); Align to Pixel Grid (`alignToPixels`, `Doc.pixelAlign`:
  straight sides across and down on whole pixels, on the middle of one for
  an odd stroke, kept as shapes change; saved); a gradient on a stroke
  along it or across it (`ShapePaint.onStroke`), as well as within it.
- **Animated PNG** (`retroui/apng`, new): `decodeApng` reads every frame
  as it is shown (each put on the picture over what is there or in place
  of it, its area cleared or put back after), `encodeApng` writes frames as
  one (the first the picture a program that shows one shows), `isApng`,
  `apngLoop`. `openPicture` opens one as layers and frames (looking at its
  first bytes only), `exportAnimation` saves one (`format = "apng"`). The
  Timeline's frames and how many times it plays are undone with the layers.
- **Export for Screens** (`retroui/screenexport`, new): artboards
  (`artboardItems`), the objects picked (`assetItems`: each cut to what it
  shows) or the whole document (`documentItem`), each written at several
  scales -- type and shapes drawn again at each, sharp (`itemDoc`) -- with
  each scale's suffix, as PNG, JPEG and WebP, and once each as SVG and PDF;
  a prefix; a folder for each scale or format (`ScreenExport`,
  `exportForScreens`).
- **DXF drawings opened as vectors** (`retroui/dxf`, new): `importDxf` --
  each layer of the drawing a shape layer in its color (the CAD palette,
  `aciColor`; true color) and weight, layers turned off left out; lines,
  polylines with their bulges, circles, arcs, ellipses, splines, solids,
  blocks inserted where they are (scaled, turned, nested); text and MTEXT
  as type; fitted on a page, y up made y down. `openPicture` opens .dxf.
- **EPS drawings opened as vectors** (`retroui/psvector`, new): `psShapes`,
  a small PostScript interpreter -- its stack, dictionaries, procedures,
  arithmetic, loops and conditions, enough for what drawing programs write
  (cairo's, the kit's own) --, its fills and strokes shapes in their gray,
  RGB or CMYK colors, widths and dashes, through the transformations, a
  path's holes kept; an endless program cut short. `importPs` opens an EPS
  so (a run of shapes alike one layer) before its preview picture.
- **3D on shapes, live** (`retroui/threed`, new; `ShapeData.threeD`,
  `ThreeD`): a shape's outline extruded (with a bevel), revolved round its
  left edge, or inflated; turned in three dimensions, seen flat or with
  perspective, lit from an angle and height, shaded matte, shiny or in flat
  colors -- drawn as flat faces in their shades, back to front (vectors:
  SVG and PDF get them as they are), made again when the outline or the
  settings change; kept in the file (`threeDParts`, `defaultThreeD`).
- **Dimensions** (`retroui/dimensions`, new): a distance, an angle or a
  radius drawn as a drawing program draws it -- a line with arrowheads and
  extension lines, an arc, a radius line -- with its value in the rulers'
  unit; each point may be fixed to a layer's corner, side's middle or centre
  (`anchorAt`), and `updateDimensions` draws them again when what they
  measure moves or changes size, in the step that moved it
  (`addDimension`, `dimensionOf`).
- **Edit > Fade, and more of a photo editor's commands** (`retroui/photo`,
  `retroui/photowarp`, `retroui/photostyles`, `retroui/photoinks`):
  `fadeLast` mixes the last change to a layer's pixels back with the layer as
  it was, at an opacity in a blend mode, as a step of its own (`dropRedo`
  forgets what a trial left to redo); `pasteAsLayer(keepPlace)` pastes where
  it was copied from even past the edges; `spinBlurImg` (a wheel turning in
  an ellipse, softening to its edge) and `pathBlurImg` (motion along a path,
  centred or trailing, tapering); `scaleEffects` scales a style's sizes and
  distances; `effectLayers` / `createEffectLayers` make each effect a layer of
  its own (named for it; those over the layer clipped to it), the look kept;
  `splitChannels` and `mergeChannels` take an image apart into gray channels
  and put them together again (RGB, Lab, CMYK); `colorBlindTablePtr` and
  `colorBlind` show colors as someone with Protanopia or Deuteranopia sees
  them, and `Doc.blindView` shows the canvas so.
- **More of a layout program** (`retroui/textengine`, `retroui/photobook`,
  `retroui/photopdf`, `retroui/photo`): a table's stripes in a pattern
  (`TableStyle.altFirst`, `altNext`, `altSkip`, `rowStriped`; columns
  striped, `colAltFill`) and a cell's diagonal lines (`TableCell.diagonal`,
  `diagColor`, `diagWidth`; `Decoration.line` and `rise` -- drawn, in the
  PDF, kept in the file); column rules down a text box's gutters
  (`TextData.colRule`, `ColumnRule`: weight, color, dashed, in from the top
  and foot, the box's height or the text's); Print Booklet
  (`bookletSpreads`, `saveBookletPdf`, `Booklet`, `BookletKind`: 2-up saddle
  stitch or perfect bound in signatures of 4 to 32, blanks added, space
  between pages, creep; `addBookletPage`); Find Font (`fontsOf`,
  `replaceFont`, `fontsUsed`, `replaceFontAll`); a page's color label
  (`BookPage.label`, `setPageLabel`, kept in the book); Smart Text Reflow
  (`smartReflow`: a threaded story's last box goes on through new pages
  at the end; the empty pages it added taken out again).
- **Objects as the drawing and layout programs have them** (`retroui/liveeffects`,
  `retroui/pathtools`, `retroui/photo`): Corner Options as a live effect
  (`leCornerOptions`, `cornerEffect`, `CornerShapes`: rounded, inverse
  rounded, inset, bevel, fancy, a size; on any path's corners, kept in the
  file); `releaseToLayers` makes each part of a shape a layer of its own, or
  builds them up a part at a time (an animation's frames); `makeOpacityMask`
  makes the object over a layer its mask (light shows, dark and nothing
  hide) and `releaseOpacityMask` makes it a layer again; `layerCopy` copies
  a layer as a new one, for any document of its size.
- **Ink on the GPU** (`retroui/ink`, new; `gpuStampDabs` in
  `retroui/gfxgpu`): a brush's dabs spaced along a stroke (`dabsAlong`: a
  part of the stroke at a time as it is drawn, the spacing going on from
  one part to the next; pressure to size and opacity; scatter, angle and
  roundness), a tip from its hardness, and `stampInk` putting them down --
  drawn into a texture on the GPU where there is one and the stroke is big
  enough, else on the CPU, the same pixels within a few levels either way;
  the eraser too.
- **Big brushes painted behind the stroke** (`retroui/photopaint`:
  `deferDabs`, `paintDabs`, `strokeInk`, `bigDabs`, `deferred`, `placed`;
  `PhotoView.ink` in `retroui/photowidgets`; `gpuInkImage` and
  `drawGpuImage`'s `alpha` in `retroui/gfx`): a stroke's dabs kept as they
  are placed -- each one's size, turn, strength and color decided then, the
  stroke's random numbers drawn in the same order -- and painted in each
  frame's spare time, or as the stroke ends when one takes longer than a
  frame (one while the pen rests): the very pixels of painting each at once.
  Until it ends the canvas holds the picture as it was and draws the stroke
  over it at the screen's own resolution -- on the GPU straight into a
  picture of its own, nothing sent or read back, else on the CPU -- each new
  dab added to what is there; the picture as it is once the stroke ends.
  The picture's own pixels stay the CPU's: the same with or without a GPU,
  every brush setting, undo and tiles as they were. For the paintbrush, the
  pencil and the airbrush painting normally on a layer's colors; the other
  tools, modes and masks painted as before. On 6000 x 4000 over nine
  layers, two cores, a soft brush moved 0.4 of its size a frame:

  | | each dab at once | behind the stroke |
  |---|---|---|
  | 1500 px, a frame | 37.8 ms | 2.8 ms |
  | 1500 px, the slowest frame | 143.8 ms | 7.3 ms |
  | 3000 px, a frame | 64.8 ms | 4.2 ms |
  | 3000 px, the slowest frame | 573.9 ms | 27.0 ms |

  (the stroke drawn on the CPU; the same work, 1.2 and 1.8 s, done as it
  ends.)
- **The image models' big products on the GPU** (`retroui/gpucompute`,
  new; `setNetGpu`, `setNetGpuWork`, `netGpuUsed` in `retroui/nnet`; in
  uirelays' `eglload`, `openOffscreen`'s `version`, `Egl.shared`,
  `contextCurrentHere`): products of matrices worked out in an off-screen
  OpenGL ES context of the runner's thread -- with OpenGL ES 3 and float
  textures to draw into, four floats a texel and four sums a pixel; else
  (any OpenGL ES 2 GPU with 32-bit floats in its shaders) floats carried in
  8-bit textures, each float's bytes a texel put together again in the
  shader -- the CPU's numbers within rounding. The runner sends its big
  products there (convolutions gathered as columns, linear layers,
  attention's) on a real GPU that a product timed both ways once found the
  quicker; `$RETRO_NET_GPU` 1 any GPU, -1 never. Never on a thread that
  draws with EGL already. Here, with only the processor drawing
  (llvmpipe), the CPU's own vectors are some 28 times quicker (a 3 x 3
  convolution of 64 channels at 96 x 96: 11.9 ms against 331.8 ms) -- so a
  software GPU is never taken by itself.
- **What a big app needs in a web page** (`retroui/web/retro.js`,
  `retroui/gpucompute`): a big file (8 MB or more) dropped on the page,
  picked, or kept from an earlier visit stays in the browser's own storage
  -- a Blob, on its disk -- and is read 4 MB at a time as the app asks (the
  last eight pieces kept): the page holds no second copy of a big PSD;
  written to, it becomes an ordinary file; kept files of 8 MB or more go to
  IndexedDB as Blobs, left on the disk at the next visit until read. Beside
  WebGL2, WebGPU works out the image models' products for the app's
  threads: the thread hands its numbers over and waits on a word of the
  shared memory the page sets once the GPU is done (the page's own thread
  is never asked). Threads (crossOriginIsolated through the service worker
  on any server) and working offline after the first visit were there;
  `tests/web/bigcheck.nim` and `tests/web/big.js` now check them with the
  big files and WebGPU in Chromium.
- **A big app's page with more memory** (`retrokit web --memory:MB`,
  256 to 4096): the most memory the build with threads may have (1 GB
  else) -- a big picture's; a browser that will not give it gets the build
  without threads. The kit's fonts (under a megabyte) come with the page
  and its service worker keeps them from the first visit: a page reading
  one from a thread with the network gone found it missing.
- **Arabic typesetting, from Yaqout's manual** (`retroui/textsearch`,
  `retroui/textengine`, `retroui/spell`, `retroui/photo`): Arabic found as
  it is written either way (`arabicFolded`, `findFolded`; `findIn` and
  `changeIn` with `arabic`) -- harakat and tatweel left out, أ إ آ ٱ as ا,
  ؤ as و, ئ and ى as ي, ة as ه --, each match where it is in the text as
  typed; a word with harakat spelled without them. White spaces of a set
  width (`fixedSpaceEm`): em, en, third, quarter, sixth, thin (an eighth),
  hair (a 24th), figure (a digit's width) and punctuation (a full stop's),
  neither broken at nor stretched by justification. Copyfit (`copyfit`,
  `scaledType`): a box's type made as big as still fits it whole, smaller
  or bigger, its sizes kept in proportion. `<#->` and `<#+>` in a type
  layer: the pages of the boxes its story comes from and goes on in
  (`Doc.jumps`, filled for a book's pages; in one document, its own page).
  The tashkeel moved by hand (`CharStyle.markShift`, with `markRaise`):
  across, toward the line's end, the letters where they were.
- **The Quran's text** (`retroui/quran`, new): a Tanzil text file
  (`sura|aya|text`, Uthmani or simple) read (`loadQuran`, `parseQuran`); a
  sura's ayat, an ayah, a passage with each ayah's number in Arabic-Indic
  digits in ornate brackets (﴿١﴾, which most Arabic fonts draw) or after
  the end-of-ayah sign (۝١, a Quran font's ornament; `AyahEnds`,
  `passage`), searched as written either way
  (`search`), the sura names; a text typed by hand checked against it
  letter by letter and mark by mark (`checkTyped`: the places it differs).
  No text in the library: the file is the user's own or downloaded.
- **Islamic geometric patterns** (`retroui/geopatterns`, new): eight-pointed
  stars and crosses (khatam), six-pointed stars, octagons with a star cut
  out of each (`geoPattern`), and a border of eight-pointed stars
  (`geoBorder`), as a path of closed motifs -- a shape layer's outline, to
  fill, stroke or put inside a frame.
- **Fonts kept within a memory budget** (`retroui/textengine`,
  `retroui/textwidgets`): the faces read are let go past
  `fontMemoryBudget` (96 MB), those asked for least lately first, and read
  again when wanted (`fontMemoryHeld`). A font list's samples no longer
  read a font file bigger than 8 MB (a CJK collection, tens of megabytes
  once its PostScript outlines are made TrueType): its name is shown in the
  kit's letters. Drawing the 60 families of a desktop with Noto's CJK
  fonts went from 16.5 s and 465 MB kept to 1.2 s and 48 MB.
- **Nim 2.4 is the kit's compiler** (CI, the APKs, the web pages, the
  releases); Nim 2.2 still builds it and CI runs the whole suite with it
  too. `retrokit doctor` says which you have; the project `retrokit new` makes asks
  for Nim 2.2 or later. Of 2.4's new switches, incremental builds
  (`--ic:on`, NIF files) read every module of the kit now (one tuple taken
  apart with a type, which its parser does not read, written another way)
  but 2.4.2's C code for Retro Atelier's main module names one seq type
  two ways, which gcc refuses; small strings (`--strings:sso`) build it,
  but `test_files` and `test_mime` fail -- code that reaches a string's
  bytes by address. Both stay off for now; YRC (2.4's notes measure it
  half as quick as ORC) is not used.
- **Scrubby labels in the app's language** (`retroui/widgets`): `scrubLabel`
  draws its label translated, as it was measured (in Arabic the Layers
  panel's Opacity and Fill were English and cut off). Retro Atelier's
  Properties panel names the layer's kind in the app's language.
- **Number boxes take sums** (`retroui/widgets`, `retroui/business`):
  `spin`, `popupSlider`, `numberEdit` and `intEdit` take "1200/2", "40+15",
  "3*(8-2)" as the number they make (`evalNumber`; + - * /, brackets,
  decimals).
- **Fonts of one name** (`retroui/textengine`): a TrueType face before a
  PostScript-outlined .otf of the same family and style (no converting;
  it may be the variable font the other is one instance of), the files in
  the same order on every system.
- **Submenus in submenus** (`retroui/widgets`): a submenu opens one of its
  own, four deep at most, by the pointer (the way to it kept open as for
  the first level), a finger, its letter and the arrow keys; Left and Esc
  close the innermost. Before, a submenu in a submenu never opened.
- **Put inside a frame** (`putInside`, `retroui/photo`): layers put inside
  a shape, type or a photo placeholder -- each just over it, clipped to it,
  in their order -- as the layout program's Paste Into and the drawing
  program's Draw Inside.
- **Scripts click a point** (`retroui/drive`): `click:@X,Y` in
  `RETRO_SCRIPT`, a point in logical pixels -- a canvas, a picture.
- **Retro Atelier as a web page** (`retrokit web examples/photo.nim
  --memory:2048`): no install, the files never leave the device. Its frames
  are the page's (it ran its own loop, which a page cannot); files dropped
  on its window open, on the desktop too. A 4000 x 3000 PSD of eight layers
  (132 MB) dropped on the page opens in 5 seconds in Chromium on two cores,
  the program then using 891 MB (the PSD itself left in the browser's
  storage); `tests/web/atelier.js` measures it.
- **Retro Atelier**: a paintbrush, pencil or airbrush 512 pixels across or
  more is painted behind its stroke -- the stroke drawn where the pen goes
  at once (by the GPU when it draws the window), the picture's pixels
  following in each frame's spare time and the rest as it ends, while it
  says it is busy. Preferences > Performance > Paint Big Brushes Behind the
  Stroke (on). In Arabic, the Preferences' list of pages, the processor's
  choices and the device found are in Arabic too.
- **Retro Atelier**, from the layout program's help: Table Options' stripes
  (plain and striped rows, rows skipped, column stripes) and Cell Options'
  diagonal lines; Text Frame Options > Column Rules; File > Print Booklet;
  Type > Find Font (a book: every page); the Pages panel's Color Label (its
  right-click menu); Preferences > Type > Smart Text Reflow (on) and Delete
  Empty Pages.
- **Retro Atelier**, from the drawing and layout programs' help: Edit > Paste
  Special > Paste in Front and Paste in Back (Copy and Cut with nothing
  selected keep the picked layers whole); View > Outline View (the paths,
  the type's letters, the pictures' boxes alone, on white); Layer > Live
  Effects > Stylize > Corner Options; Layer > Release to Layers (Sequence)
  and (Build); Layer > Layer Mask > Make Opacity Mask and Release Opacity
  Mask. The contextual task bar's buttons in Arabic.
- **Retro Atelier**, from the three programs' help: a tool's letter held is
  that tool while it is (let go, the one before; a tap keeps the new one);
  Shift+Alt and a letter picks a blend mode (the painting tool's, or the
  layer's), Shift with + and - the next and the one before; Shift and the
  numbers set the brush's flow; F2, F3, F4 Cut, Copy, Paste; Ctrl+Shift+V
  Paste in Place, Ctrl+Shift+F Edit > Fade, Ctrl+Alt+Shift+C Content-Aware
  Scale, Ctrl+Alt+V Vanishing Point (today's keys). Edit > Fade, Paste
  Special > Paste Outside and Paste in Place (no longer plain Paste); Filter >
  Blur Gallery > Path Blur and Spin Blur; Layer > Layer Style > Create Layers
  and Scale Effects; the Channels panel's Split Channels and Merge Channels;
  View > Proof Setup (Working CMYK, Color Blindness - Protanopia-type and
  Deuteranopia-type: what Proof Colors shows).
- **Retro Atelier**: Layer > Live Effects > 3D and Materials (Extrude &
  Bevel, Revolve, Inflate; rotation, perspective, light, material; live);
  the Dimension tool (in the Eyedropper's group: a distance dragged, an
  angle's three points clicked, a circle's radius clicked; fixed to the
  objects it touches, drawn again as they move, in the rulers' unit).
- **Retro Atelier**: File > Export > Export for Screens (artboards, the
  objects picked or the document; 0.5x to 4x with their suffixes; PNG,
  JPEG, WebP, SVG, PDF; a prefix; folders for scales and formats). File >
  Open takes DXF drawings, and an EPS opens as shapes.
- **Retro Atelier**: the Timeline panel (Window > Timeline): the frames
  side by side with their pictures and delays, a click showing one; play,
  stop, first, back, on, last; once, three times or for ever; New Frame,
  Delete, Tween (frames between this one and the next), Make Frames From
  Layers, Flatten Frames Into Layers, a delay for one or for all; onion
  skin (what the frame before has that this one does not, faint). An
  animated GIF, WebP or PNG opens as its frames (before, as its first
  picture); File > Export > Save Animation saves them as a GIF, WebP or
  PNG by the name's ending.
- **Retro Atelier**: Select > Same; Align To (the selection, the key
  object -- the current layer, outlined thick --, the artboard) in the
  options bar, Properties and Layer > Align, and Distribute Spacing by a
  value (Properties, Layer > Distribute); Layer > Enter Isolation Mode (the
  rest washed out and not picked, Esc leaves); Layer > Draw Mode (Normal,
  Behind, Inside; Shift+D), shown at the canvas's corner; View > Align to
  Pixel Grid; a shape's stroke as a gradient within, along or across it.
- **Retro Atelier**: the Gap tool (in the Move tool's group): the space
  between frames shaded under the pointer, dragged to move it -- the frames
  on each side grow and shrink with it --; Shift, the two nearest only;
  Ctrl, the gap sized; Alt, the objects moved; Ctrl+Alt, spread. Pictures
  and pixels, which have no frame, move with their edge.
- **Retro Atelier**: the Content Collector and Content Placer tools: a
  click puts a copy of an object (or of all picked) on a conveyor; on any
  page or document a click puts it down there -- then taken off and the
  next loaded, kept and the next loaded, or put down again and again; the
  options bar goes through the conveyor, takes one off, empties it.
- **Retro Atelier**: emoji and colour fonts in type -- on the canvas, in
  PDFs and in SVG -- in their own colours; an emoji typed in a font that
  has none comes from the system's emoji font.
- **Retro Atelier**: the layout dialogs' lengths in the rulers' unit
  (Preferences > Units & Rulers: millimetres, points, inches...), each
  with its unit's name: Text Frame Options (gutter, inset), the Type
  panel's columns, the Paragraph panel (indents, space before and after),
  Table Options (line weight, padding), Cell Options (inset, stroke
  weight, row height), Object Style Options' text frame, Paragraph Shading
  and Borders, Flex Layout, Footnotes (space above them), Photo Grid,
  Frame Options' moves, New Guide. Before, they were pixels.
- **Retro Atelier**: text flows round a picture or a shape while you drag,
  turn or size it, not once it is put down; the layer picked shows where
  its Text Wrap keeps text out of, outlined in light blue, and with the
  Text Wrap panel open the Move tool drags a side's handle to set its
  offset (round its shape, or with the four made the same, all of them).
- **Retro Atelier**: tables with real cells -- Type > Table: Cell Options
  (inset, Vertical Justification, rotation, fill, sides, the row's height),
  Insert Row Above and Below, Insert Column Before and After, Delete Rows
  and Columns, Merge Cells and Unmerge Cells, for the cells a selection
  reaches while typing; Enter in a cell a paragraph more in it; the Table
  Styles and Cell Styles panels (a click gives one; New, Redefine,
  Delete); Table Options' footer rows and the header and footer again in
  each box a table goes on into.
- **Retro Atelier**: the Tabs panel (Window > Tabs; Type > Panels > Tabs):
  the paragraphs' stops on a ruler as wide as the column -- its zero at the
  right for Arabic --, a click putting one of the kind picked there, a drag
  moving it, off the ruler taking it away; where it is in the rulers' unit,
  its leader, the character it aligns on, Repeat Tab, Clear All. Paragraph
  Style Options has a Tabs page; Shift+Tab, typing, is a Right Indent Tab.
  The table of contents and the index have dots to their page numbers.
- **Retro Atelier**: Text Wrap's Round its Shape in the panel: where its
  outline comes from (its pixels, its edges, a path), the threshold, the
  inset, and Edit as a Path -- the outline a path of the document, to drag
  point by point with the Direct Selection tool.
- **Retro Atelier**: File > Save as PDF of a book's page saves the book --
  all its pages, the page shown or a range (1-3, 5, 8-), as pages or as
  spreads -- and Export Book as PDF has the same choices; before, Save as
  PDF saved only the page shown.
- **Retro Atelier**: pictures into frames. File > Place Into Frame; File >
  Place with a photo placeholder picked puts the picture inside it (in
  place of the one there, filling it or fitting it whole as the
  placeholder says); the templates' picture frames are placeholders (a
  double-click or a tap puts a picture in, the screen says so on an empty
  one, the file has no words about it); Layer > Put Inside puts the
  picked layers inside the frame picked last; Edit > Paste Into with
  nothing selected pastes inside the frame picked.
- **Retro Atelier**: Filter > Filter Gallery's groups open (their submenus
  are in a submenu); a gallery filter's window goes to another of the
  gallery's filters from its group and name.
- **Retro Atelier**: the Text Wrap panel (Window > Text Wrap; Layout >
  Text Wrap; a layer's right-click menu) in place of the dialog: its five
  kinds as buttons, Invert, the four offsets in the rulers' unit with one
  to make them the same, the side, and for a type layer Ignore Text Wrap
  and the shortest line beside an object; each change applied at once,
  one step to undo.
- **Retro Atelier**: a font folder's progress in the status line while
  it is looked through; .otf fonts in every font list. On Android,
  Preferences > General > Open and Save: the system's file picker or
  Retro Atelier's own dialog -- your folders, PSD, IDML, PDF and the rest
  with their previews, with the access to all your files (asked for when
  it is chosen). In a file manager's "Open with" and in the share sheets
  for pictures, PSD, PDF, AI, EPS and IDML; a file opened so is written
  back when that app allows it, else Save asks where.
- **Retro Atelier**, from Yaqout's Arabic typesetting manual: Type >
  Quran... -- the text downloaded once from Tanzil or opened from a file,
  a sura's ayat set in the text being typed or as a new text box (each
  ayah's number in ornate brackets, after the end-of-ayah sign, or none), searched, and a passage typed by hand checked
  against it (the places it differs marked). Layout > Islamic Pattern...
  (a pattern or a border over the page or the selection, filled with the
  foreground colour, stroked with the background one). Type > Insert White
  Space (em to hair, figure, punctuation, nonbreaking), Insert Break
  Character (column, frame, page), Insert Special Character's next and
  previous page numbers ("continued on page"), and Copyfit. Find/Change's
  "Arabic as written either way". The Character panel's "Move Tashkeel"
  beside raising it. All of it in Arabic too.
- **Retro Atelier** in Arabic, more of it: some 220 texts that had none
  (found by running every command in Arabic and noting each text with no
  translation) -- the Properties panel's canvas, the status line's tool
  hints, the transform hints, Image Size, the histogram, Preferences'
  memory, the live effects' messages, the asset store's categories, the
  templates, the text clean-up queries, the color settings -- and the texts
  made with a number or a name in them translated in their parts. README's
  new "Translating an app" says how any app is translated.

## 0.66.0

Models trained for pictures, run by the app itself. `retroui/nnet` runs
ONNX models in Nim -- convolutions, attention, normalizations, resizing,
the shape operations models are full of -- on the device's own cores, with
the compilers' vectors; `retroui/vision` puts pictures through them: how
near each place is (Depth Anything), a picture's subject (U-2-Net), the
text in it (PaddleOCR's detector and readers, Arabic too). The model store
offers them, downloaded when you ask, as the language models of 0.65 are.
Retro Atelier 5.11 uses them: Select Subject and Remove Background with
U-2-Net, Depth Blur, Lens Blur and Relight with the photo's own depth, and
Type > Text in Picture. Without them, each works as it did.

- **ONNX models in Nim** (`retroui/onnx`: `readOnnx`, `metaOf`;
  `retroui/nnet`: `loadNet`, `run`, `Tensor`, `floats`, `matmul`, `conv`):
  the file read by hand (protobuf, the weights in it or beside it), 88
  operations of ONNX's own domain (opsets 11 to 21: Conv grouped, strided,
  dilated and transposed, MatMul and Gemm, BatchNormalization,
  LayerNormalization, InstanceNormalization, GroupNormalization, Softmax,
  the pools with `ceil_mode`, Resize nearest, linear and cubic with every
  coordinate transformation, DFT, Reshape, Transpose, Slice, Gather, Pad,
  Where and the rest), floats and whole numbers. The matrix products four
  rows by sixteen columns at a time (`simdnet.h`: AVX2 with FMA picked at
  run time, SSE2, NEON, SIMD128), b's blocks packed side by side;
  convolutions in strips of places gathered as columns, 1 x 1 ones read as
  they are, depthwise ones directly, a Relu after a Conv in the same pass,
  a BatchNormalization after one folded into its weights as it loads;
  softmax, exp and erf several at a time; the operations' inputs moved,
  not copied, at their last use; the model's own threads (the kit's pool
  belongs to the drawing thread: models run in jobs). `netProfile` adds up
  each operation's time. `test_nnet`: four graphs of random weights
  against onnxruntime (`tools/gennet.py`); `tools/netcheck.py` and
  `tools/netcheck.nim` compare any model with onnxruntime -- Depth
  Anything V2 Small, both U-2-Nets and PP-OCRv3's detector and reader
  agree within 1e-4 of their outputs' size.
- **Pictures understood** (`retroui/vision`): `depthOf` (0 .. 1 a pixel,
  1 the nearest, as Depth Anything sees it), `subjectOf` (0 .. 255, as
  U-2-Net finds it), `readText` (each line's words, its corners and how
  sure: DB's boxes found -- the places joined, the smallest rectangle,
  grown as the detector was taught -- each line made upright and read,
  CTC; a reader's characters its own or a dictionary, `arabicChars` for
  the Arabic one; Arabic put in the order it is written, `logicalOrder`).
  `test_vision`, with stand-in models.
- **The store's models of pictures** (`retroui/modelstore`: `muDepth`,
  `muSubject`, `muText`; `ModelFile`, `filesOf`, `modelFilePath`): a
  model of several files, and files taken out of an archive (a Python
  wheel) once its checksum is right. Depth Anything V2 Small (99 MB),
  U-2-Net small (4.6 MB) and U-2-Net (176 MB), PP-OCRv3 for English and
  Chinese (RapidOCR's, 12 MB), PP-OCRv3 Arabic (11 MB: Arabic, Persian,
  Urdu) -- each Apache 2.0.
- **A prompt read together** (`retroui/llm`: `readMany`, `readChunk`): a
  language model reads a prompt's tokens 32 at a time, each matrix's rows
  read from memory once for all of them -- the very numbers of reading
  them one by one (`test_llm` checks it), and the first answer sooner
  where the cores wait on memory, as a phone's do. `generate` and `embed`
  read so.
- `photosmart.subjectHook` and `photoneural.depthHook`: Select Subject and
  the depth of Depth Blur, Lens Blur and Relight ask a model first when an
  app sets them.
- **Retro Atelier 5.11**: Edit > Models on This Device has the models of
  pictures too; Select Subject and Remove Background use U-2-Net when it
  is on the device (the larger first), Depth Blur, Lens Blur's Estimated
  Depth and Relight use Depth Anything's depth; Type > Text in Picture:
  the selection, else the whole picture, read by the reader chosen --
  the text to change, Copy All, or Add as Type: each line a type layer
  over the line it was read from, as wide as it, in the type tool's
  font, one step to undo.

## 0.65.0

An AI of the device's own. `retroui/llm` runs language models in Nim, in
the app itself: BitNet b1.58's ternary ones (their weights -1, 0 or 1: a
2B model in 1.2 GB) and Llama's, Qwen 2's and 3's, from their GGUF files.
`retroui/modelstore` downloads one when you ask -- the size, the license,
Cancel, the checksum checked, Delete -- into a folder outside the app, and
`retroui/devicemodel` makes it one more AI service (`akDevice`: "This
device"), so the assistant, a summary or a text made shorter work offline
and send nothing anywhere. `retroui/meaning` finds texts by what they mean
with an embedding model. Retro Atelier 5.10 works offline with it and
shortens overset text to fit its box; Retro Mail 1.4 sums up and
translates with any service and finds mail by meaning; Retro Files 3.7
finds files by what they say; Retro Navigator 0.6 sums up a page.

- **A language model in Nim** (`retroui/llm`: `loadLlm`, `newLlmState`,
  `step`, `pick`, `generate`, `chat`, `chatPrompt`, `embed`,
  `similarity`; `retroui/gguf`, `retroui/llmtokens`): the architectures
  llama (and mistral), qwen2, qwen3, bitnet, bitnet-25 and bitnet-b1.58
  (the norms inside attention and the feed-forward, ReLU squared), the
  weights F32, F16, BF16, Q8_0, Q4_0 and the ternary TQ1_0, TQ2_0 and
  I2_S (bitnet.cpp's, as it packs it on x86), mapped from the file, not
  read into memory. Byte-pair tokenizers as Llama 3 and Qwen cut text,
  SentencePiece as Llama 2's, the control tokens kept whole; the
  conversation in the form each was taught (Llama 3's headers, ChatML,
  BitNet's roles), Qwen 3 without its thinking; a conversation kept
  between answers (only what is new is read); sampling by temperature,
  top-k, top-p and a repeat penalty; the text given as it comes, in whole
  letters. The rows go sixteen weights at a time (`simdllm.h`: SSE2, AVX2
  where it is, NEON, SIMD128), the ternary rows -- and Q8_0's and
  Q4_0's -- with the input as whole numbers, as BitNet was taught and
  llama.cpp does, so their sums are exact; on the model's own lasting
  threads. Measured on one core of the test machine, a model of BitNet
  b1.58 2B's shape reads a token in 0.22 s and writes one in 0.30 s (its
  2560 x 128256 F16 scores the rest) -- bitnet.cpp's 29 ms is on eight
  cores with its own assembly. `test_llm`: five small models of random
  weights (`tools/genllm.py`), each kind's rows, the scores token by token
  and the greedy answers against numpy's own reference, the tokens
  against Hugging Face's tokenizer.
- **Models when you ask for them** (`retroui/modelstore`:
  `storeModels`, `getModel`, `stopModel`, `deleteModel`, `isInstalled`,
  `modelStoreDialog`, `deviceModelPicker`, `aiServiceForm`): BitNet b1.58
  2B (Microsoft, MIT), Qwen3 1.7B (Apache 2.0) and Qwen3 Embedding 0.6B
  (Apache 2.0), each license letting any app use it; downloaded on a
  worker into "Retro Models" in the system's place for an app's data
  ($RETRO_MODELS), one copy for every app of the kit on a computer;
  Cancel keeps what came and Download goes on from there (a Range
  request: `downloadFile(resume = true)`, `stopDownload`, on Android too);
  the SHA-256 checked before it is used. `aiServiceForm` is the AI
  Connector's form any app shows: the kind of service, its address,
  model and key -- or which model on this device.
- **This device as an AI service** (`retroui/devicemodel`: `akDevice`,
  `deviceAnswer`, `deviceFetch`, `deviceAsk`, `deviceEmbed`): an OpenAI
  request in, an OpenAI answer out, so `retroui/aichat` and
  `assistantPanel` use it as any service -- the tools offered as Qwen 3
  was taught them (`<tool_call>`), its calls read back; the model kept
  loaded; the answer shown as it is written. `askOnce`/`onceAnswer` in
  `retroui/aichat`: one question to any service, no conversation.
  `test_devicemodel`.
- **Search by meaning** (`retroui/meaning`: `openMeaningIndex`,
  `update`, `find`, `rank`): texts made vectors by the embedding model on
  a worker, kept in a file, read again only when they change; a question's
  nearest first.
- **Retro Atelier 5.10**: Edit > Models on This Device; Edit > AI
  Connector > This device: the Assistant offline (fewer tools for it, the
  commands matched as it writes them -- what it reads first, it reads
  slowly); Type > Shorten to Fit (AI): an overset box's text made as short
  as fits by the AI service, asked again shorter when it still does not,
  one step to undo. A swatch, the foreground color, a library's color or
  the eyedropper chosen while the Type tool is on a type layer colors the
  text (the selection while editing, else the whole layer), as the layout
  program does.
- **Retro Mail 1.4**: Summarize and Translate use the Assistant's service
  (this device's own sends nothing anywhere; with none set, Claude with the
  older key); the Assistant finds mail by meaning (`find_by_meaning`) when
  an embedding model is on the device; Tools > Options > Assistant:
  This device, and its models.
- **Retro Files 3.7**: Tools > Find > By Meaning: the folder's files and
  its subfolders' found by what they say, read on the device (2000 files
  at most; text files' first 1500 letters, the others' names), kept for
  the next time. `showFound` (`retroui/filewidgets`) shows files found by
  other means as a search's results.
- **Retro Navigator 0.6**: View > Summary: the page's article summed up
  by the AI service of Options > AI Connector -- this device's own too.
- `tools/warncheck.sh` checks the vector kernels too: no vector of 32
  bytes or more handed to or from a function by value, which a function of
  AVX2 and one without pass two ways -- a build without optimizing (the
  tests') called one, and the model's rows read from the wrong place.
  `test_hardening`: no glob where an Android app runs (Android's libc has
  none before Android 9; the store first listed its folder with one).

## 0.64.0

AI in any app, with the service you choose. `retroui/aichat` is a
conversation with your own AI service that can use the app: the app gives
it tools -- Nim procs with their arguments --, the service calls them,
sees what they did and goes on; a tool that changes something asks you
first. `retroui/assistant` draws it beside the app's work, as a copilot
does in an office program, and `uiTools` lets it work any app's own
controls by their names. Every app can be worked by an AI agent outside it
too: `retrokit mcp` makes it an MCP server. `retroui/aiimage` makes
pictures from words and changes a picture where a mask says. In Retro
Atelier 5.9: the Assistant, Generate Image, Generative Fill and
Generative Expand; in Retro Mail 1.3: the Assistant pane, which finds and
reads your mail and drafts replies for you to send. Nothing is sent
anywhere until you set a service.

- **A conversation that uses the app** (`retroui/aichat`: `newAiChat`,
  `aiTool`, `aiToolLater`, `param`, `send`, `allow`, `deny`, `stop`,
  `clear`): any service that speaks OpenAI's chat completions with tools
  (OpenAI, a local Ollama or LM Studio, many more) or Anthropic's Messages
  with tool use -- the same tools for both. The request goes on a worker;
  the tools run on the UI thread at the start of a frame and may touch
  anything; a tool that finishes some frames later says so through
  `done` (`aiToolLater`); one that `confirm`s waits for the user (Allow,
  Allow All for the conversation, Don't -- the service is told it was not
  done). Several calls in one answer go in order, their results back
  together; the rounds are limited (8). A picture goes with what is
  written to services that see them (`send(text, png)`, or `attach` each
  time); `context` tells it what the app shows. `commandTool` runs the
  app's menu commands by name, the AI Connector's Ask in one tool.
  `chatRequest`/`chatReply` are the two kinds' requests and answers.
  `test_aichat` (against `tests/aimock.py`, a service of the test's own).
- **An assistant in any app** (`retroui/assistant`: `assistantPanel`,
  `uiTools`): the messages (Markdown, Arabic right to left), what each
  tool did, a tool waiting with Allow and Don't, Thinking..., the box to
  write in (Enter sends), Stop and New. `uiTools`: the app's own window
  as tools -- its controls listed, a control clicked, typed into, a key,
  a value set -- by the names a screen reader reads, so an app with no
  tools of its own has an assistant too.
- **Any app worked by AI agents** (`retroui/mcpserver`, `retrokit mcp
  PORT`): the app started with RETRO_DRIVE, `retrokit mcp` speaks the
  Model Context Protocol on its standard input and output -- what an
  agent's program (Claude's desktop app, an editor's agent) starts --
  with the window's tools (`ui_controls`, `ui_click`, `ui_type`, `ui_key`,
  `ui_set`, `ui_wait`, `ui_screenshot`, a picture) and the app's own
  (`publishTools`). The driver has three commands more: `shot` (the
  window's picture as a PNG), `tools` and `tool` (the app's own tools,
  listed and run), and `driveAsk` runs a driver's command from inside the
  app. `test_mcp`.
- **Pictures from words, and a picture changed through a mask**
  (`retroui/aiimage`: `generateImage`, `editImage`): any service that
  speaks OpenAI's images API (gpt-image-1, dall-e-2, a server on your
  computer that takes the same requests); asked at the nearest of its
  sizes, the picture comes back at the size asked; the key in the
  keyring (`saveAiImageSettings`).
- **Retro Atelier 5.9**: the Assistant (Window > Assistant; Edit > Ask AI
  opens it) -- a conversation with the AI Connector's service that works
  the image with the app's tools: the document described, type added (in
  Dastkhat, Arabic as Arabic), shapes added, a layer set (made current,
  renamed, shown or hidden, its opacity, moved, deleted), a selection
  made, any menu command run, a picture made, the selection filled; each
  change asked first and one step to undo; the image shown to it with
  each message if you like (Show it the image). **Generate Image**,
  **Generative Fill** (the selection made again as you describe it, or
  -- said nothing -- filled from what is round it, to take something
  away) and **Generative Expand** (the canvas grown, what is new made to
  carry the picture on) in the Edit menu, each a new layer (masked to
  where it is new), through the image service: Edit > AI Connector,
  Pictures. Its tools are published to agents outside it too.
- **Retro Mail 1.3**: the Assistant pane (View > Assistant): ask it what
  came from the bank this week, to sum up a thread, to answer someone --
  it lists, finds and reads messages (without what they quote) and opens
  a reply or a new message for you to read and send, never sending; it
  marks messages read or flagged when asked. Any service (Tools > Options
  > Assistant: OpenAI-compatible or Anthropic); an older version's
  Anthropic key is used until one is set. `test_mailassist`.
- `markdown` keeps 48 laid-out texts (6): a conversation's messages are
  laid out once, not every frame.
- **Retro DNS grew 1.5 MB a minute** under random input where `pkexec`
  was there (not on GitHub's runners): `retroui/admin` started a thread
  for each command run as the administrator, and a thread that ends leaves
  behind what Nim's cycle collector began for it (`docs/nim-bugs.md` 6,
  ready to report). One thread runs them all now, for the program's life;
  the soak is flat (15 MB). `test_system` checks twenty asks start no
  thread more.
- `retroapk` refuses a library linked as a program (its compiler not given
  `-shared`, or given its own start files: a compiler wrapper did that to
  Retro Atelier 5.8.0's first APK): Android cannot load one, and the app
  would not start at all.

## 0.63.0

Movement and graphs in the kit -- springs that keep their speed, boxes
that come and go, rows that glide, a box thrown to a point, a graph that
lays itself out (Retro Board tidies a mind map by its arrows, Retro DNS
shows what the phone reached) -- and UI steps that wait written one after
another (`retroui/flows`: Retro Atelier's close asks, saves and closes in
one go). Any app scripted and pictured from the command line. In Retro
Atelier 5.8: new text in Dastkhat (Arabic, Persian and Latin, nine
weights), font folders of your own on every system, every Google Fonts
family, Arabic in fonts that build letters from dots drawn right, a report
when a PSD opens, the AI key in the keyring, the GPU's results read back
while it works. A label stays with its field when a row wraps.

- **Arabic in fonts that build their letters from dots** (Reem Kufi and
  the other fonts that make ب ت ي ق from a dotless letter and dot glyphs):
  the tashkeel's own color, its raise and "without tashkeel" took those
  dots for tashkeel -- raised, the dots under ي and ب went into the
  letter's ink and those over ق floated with the marks. Tashkeel is now
  what a combining mark made (`ShapedGlyph.fromMark`, from the character
  the glyph came from, as HarfBuzz keeps it), the dots stay with their
  letter. Reem Kufi's shaping checked against HarfBuzz: 209 runs more in
  `test_otshape` (the test lines, letters and tashkeel at random), all the
  same glyph for glyph.
- **Retro Atelier**: new text that starts in Arabic takes Arabic as its
  language (it was English: USA); a language chosen is kept.
- **The AI service's key in the system's keyring** (`retroui/aiconnect`:
  `saveAiSettings`, `loadAiSettings`): Retro Atelier's AI Connector wrote
  the key into its settings file in plain text. The settings keep the
  service, its address and model; the key is in `retroui/secrets` (the
  keychain, the desktop's keyring, DPAPI, sealed on a phone and in a web
  page), asked for only when it is wanted, and a key an older version
  left in the file is moved over then. `toJson` leaves the key out.
- **Any app scripted and pictured from the command line**
  (`retroui/drive`): `RETRO_SCRIPT="click:Add;type:Milk;key:ctrl+s;wait:Saved"`
  runs the steps as the app starts -- no port, unlike `RETRO_DRIVE` --;
  `RETRO_SNAPSHOT=out.png` keeps the window in memory and writes its
  picture once they are done and the app is at rest, then ends it (1: a
  step failed, saying which; 2: not a script); `RETRO_PLAY` plays them in
  the window at a person's pace, a dot where each click lands, letters
  typed one at a time -- for films and GIFs of a feature. After nanoui's
  `--nanoui-script`, `--nanoui-snapshot`, `--nanoui-play`. `test_script`.
- **Flows that wait** (`retroui/flows`): UI steps that wait -- a question
  (`ask`), a file picked (`pickFile`), a job on a worker (`onWorker`), a
  condition (`waitUntil`), a pause, the next frame -- written one after
  another as a plain proc reads (`flow(name): ...`), not as state kept
  across frames: a closure iterator taken on at the end of a frame once
  what it waits for has come; `return` ends it; `ownedFlow(owner, ...)` and
  `cancelFlows(owner)` drop a closed window's; a flow that fails is ended
  and its fault logged. The shape of Nimony's `.passive` procs on Nim 2.
  **Retro Atelier**'s closing with changes not saved is one: asked, saved
  -- Save As waited for, the document closing once it is saved (it stayed
  open before: a second Close was needed) --, closed; quitting asks each
  document in turn, Cancel stops it. `test_flows` (Nim 2.2 and 2.4).
- **Font folders of your own** (`retroui/fontfolders`: `useFontFolders`,
  `fontFoldersPanel`): a folder of fonts the user keeps, its fonts in every
  font list -- on a desktop by its path, looked through again when it
  changes; on Android picked through the system's folder picker, the right
  kept for good, its fonts listed once and read through the documents
  provider the first time they draw; on iOS a bookmark of the folder picked
  in Files; in a web page font files chosen, kept in the page's storage.
  Retro Atelier: Preferences > Type > Your Font Folders (Add, Remove,
  Refresh). The text engine takes font files one by one, read when first
  drawn (`addFontFile`, `fontReader`, `dropFontFiles`, `removeFontDir`);
  `faceInfo` reads an open file. `test_fontfolders`.
- **Dastkhat, new text's font in Retro Atelier** (`retroui/dastkhat`:
  `carryDastkhat`): Arabic -- its kaf and yeh --, Persian and Latin in one
  font (from Vazirmatn, its Latin from Roboto; SIL Open Font License), nine
  weights from Thin to Black in one variable font, 160 KB packed; scripts
  it has not are drawn in the kit's fonts. Its shaping checked against
  HarfBuzz. **A variable font's weights are styles of its family**
  (`fontStyles`: its named instances; `fontFace(family, "SemiBold")` drawn
  at that weight by its axis, not made bold from Regular; `styleWeight`),
  and a PDF gets such a weight's own outlines, not the file's default ones
  (`canEmbed`, `isInstance`).
- **Graphs that lay themselves out** (`retroui/forcelayout`,
  `retroui/forcegraph`): `ForceGraph` -- nodes push each other away and
  keep out of each other's room, links pull their ends to a length, a
  gentle pull to the middle, cooling until it settles (as d3-force does);
  the push among neighbours only, in a grid, so 1,500 nodes settle in a
  moment; a node linked to one there is starts a link's length from it, so
  a tree starts unfolded; the same layout every time. `graphView` shows one
  -- dots with labels or boxes (a mind map) -- a fixed step at a time while
  it moves; a node clicked is selected, dragged it stays where it is held
  while the others make room; each node a list item for a screen reader.
  **Retro Board**: Arrange > Tidy Up by Arrows lays out the shapes arrows
  join, gliding there, one step to undo (`linkedLayout`). **Retro DNS**: on
  Android, what the phone reached -- each app joined to the sites it looked
  up in the last two minutes, live (the VPN notes each lookup's name and,
  from Android 10, its app). The gallery's Forms & Code > Graph page;
  `test_forcegraph`, `test_board`.
- **Motion** (`retroui/motion`): `sprung` -- a spring that, sent somewhere
  else half way, turns with the speed it has (`springSmooth`,
  `springSnappy`, `springBouncy`), the same at any frame rate; `presence`
  -- a box that comes in and goes out, drawn until it is out; `glided` --
  a box the layout moved glides to its new place (a scroll moves it at
  once); `dragSnap` -- a box dragged follows the pointer and, let go,
  springs with its throw to the nearest point; `staggered` -- rows one
  after another; `fixedSteps` -- a simulation's whole steps whatever the
  frame rate. Each keeps its state by where it is in the code; frames are
  asked for only while something moves; with less movement asked each is
  at its end at once (`reducedMotion`). The gallery's Forms & Code >
  Motion page; `test_motion`. After nanoui's `ui.motion`.
- **The GPU's layers read back while it goes on** (`retroui/photogpu`):
  each tile of a big image's composite went back to the processor with a
  plain readPixels, the processor idle while the GPU worked and the GPU
  idle while it copied -- once for each tile. Each tile now goes into a
  pixel buffer with a fence after it and is taken while the GPU makes the
  next: one wait, for the last tile (OpenGL ES 3 and OpenGL 3.2; WebGL and
  ES 2 read back as before; `RETRO_GPU_ASYNC=0` turns it off). The same
  pixels either way (`test_gpucomposite`, which also times both). Retro
  Atelier's Preferences > Performance says how often the GPU mixed the
  layers and how long the last one waited.
- **What a Photoshop document kept, said when it opens** (`Doc.opened`,
  `openReportText`): Retro Atelier said nothing -- only a layer's name
  took "not kept". Now a box, when something needs saying: the type layers
  whose fonts are not on this device (as Photoshop warns -- named as
  people know them, "Arial", not "Arial MT"), what became pixels (type
  whose text could not be read, a placed file not in the document, a group
  with a style mixed into one layer), what was not kept (an adjustment not
  done here, a Duotone's inks); else the status bar says what was kept to
  change (type layers, shapes, Smart Objects, adjustment layers, groups,
  styles).
- **Every Google Fonts family** (`googleFontCatalog`, made by
  `tools/gengooglefonts.py` from Google Fonts' list): Retro Atelier's Type >
  Get Google Fonts showed about 130 picked families -- Kufam was not
  there. It shows all 1,908, the 53 with Arabic letters first (Kufam,
  Vazirmatn, Qahiri, Reem Kufi Fun and Ink, Beiruti, Ruwudu among them);
  the list is made once, not every frame. Kufam's shaping checked against
  HarfBuzz.
- **A label stays with its field** (`keepWithNext`): in a row that wraps,
  a label that ends in ':' goes to the next line with the control after
  it -- Retro Atelier's Properties on a tablet left "Y:" at the end of the
  X line and its box on the next. Any other pair: `keepWithNext()`.
- **What GitHub's runs of 0.62.0 found**: on macOS Retro Mail (1.2.2) asked the
  keyring ten times a second while it waited, which the smoke run takes
  for an app busy with nothing (four times a second for the first second
  now, then once a second); Android's emulator run left a picker or a frozen app
  holding the driver's port, and every app after Retro Atelier had no
  answer (each app its own port now, stopped before it is taken off, the
  pickers closed); the Nim setup's download cut off in three jobs (tried
  once more now, in every workflow). Under the sanitizers: two of Retro
  Mail's tests stopped their mock servers through an object already freed
  (the exit proc keeps its own reference now, as the other mail tests'
  do); Retro Designer's box selection left its first list behind
  (`bandPicks`: a `result` filled in a loop, then given another -- Nim's
  leak, `docs/nim-bugs.md` 5), which `tools/writecheck.py` missed because
  of a proc declared inside it: it reads past those now, and found one
  more (the text of a PDF line written right to left, `pageText`); the
  GPU tests' leaks are Mesa's own (`tests/lsan.supp`). A soak that fails
  prints the end of the app's own log -- a fault's trace, Retro Atelier's
  memory log -- in the run's log as well. Retro Atelier's asset browser
  kept every picture it had ever shown (with GitHub's seed the random
  input browses it for most of the hour, online there): they are let go
  when it closes and on a new search. Its random input keeps its images
  under 256 MB of layers (four of forty big layers are 1.6 GB: how many
  stood open at the end, not a leak, would make the hour's memory).

## 0.62.0

Retro Atelier picks several layers at once as each of the three programs
does -- a photo shows one box with handles round all of them, a drawing
each object's outline in its layer's color with its anchor points, a page
each frame's edge -- and transforms, deletes, duplicates and sets them
together, picked by touch too; layers have the drawing and layout
programs' colors. File > Open on a phone starts where you were. And what
GitHub's checks found: the Windows programs build again, Retro Mail no
longer waits for a keychain before its window shows, Retro Atelier lets
go of the images it closes, Retro Files no longer stops at a file it
cannot read to its end, a zip with impossible sizes is refused instead
of crashing, and Retro Podcast's History keeps what changed, not copies
of the whole library.

- **Several layers picked, seen** (Retro Atelier 5.7, `examples/photo/picking.nim`):
  shown as the program the document is for shows them -- a photo as the
  photo editor (one box with handles round all of them, Show Transform
  Controls; View > Show > Layer Edges outlines each, with any tool), a
  drawing (SVG, AI, EPS) as the drawing program (each object's outline in
  its layer's color, its anchor points, and one box in that color; View >
  Hide Edges), a page of a book as the layout program (each frame's edge in
  its layer's color, one box; View > Extras > Hide Frame Edges). The layer
  under the pointer is outlined and its row in Layers framed; the row the
  pointer is over in Layers outlines its layer on the image.
- **Picked** with the Move tool: a box dragged from where nothing is --
  from the gray round the image too -- picks what it touches, each outlined
  as the box goes (Shift: added to those picked); Shift+click adds a layer
  and, on one picked, takes it out; a click on one of those picked keeps
  them all. On a phone or a tablet a long press on a layer (or Pick Several
  in its menu) picks by taps -- here and on the image, a tick on each row --
  until Done in the bar under the image (or Esc).
- **Worked together**: Free Transform (Ctrl+T, the bar's Transform) and
  the box's handles change all of them in one box, one step -- pixels
  warped once at the end (each only where it has something: three layers of
  6000 x 4000 put down in 0.2 s, a frame of them shown live in 18 ms), shapes
  still shapes, type still type (scaled; turned, slanted or in perspective,
  set flat and drawn through its corners), Smart Objects drawn again from
  what they hold (`retroui/photowarp`: `LayerShot`, `shotsOf`, `shotsBox`,
  `carryShots`, `liveShots`, `putDownShots`, `squareQuad`). Moving them
  moves type and shapes as what they are. Delete (the key, the bin, the
  menus), Duplicate, the blend mode, Opacity, Fill and the four locks take
  all of them (`deleteLayers`, `duplicateLayers`); Properties shows them
  together -- how many, W, H, X, Y (set: all of them scaled or moved),
  Align, Distribute, Group, Merge.
- **Layer colors** (`Layer.label`, `LayerColors`, `labelColorOf`,
  `nextLabel`): Layer Options > Color, the drawing and layout programs'
  twenty-seven (Light Blue, Red, Green...); a layer without one has its
  group's; a new group in a drawing or a layout gets the next, as those
  programs give their new layers one. The Layers panel marks it in the
  eye's column; PSD keeps it ('lclr', Photoshop's seven).
- **Open on a phone** (`tools/android/RetroActivity.java`): the system's
  picker starts in the folder of the file last opened or saved (else
  Downloads), not in Recent -- which lists pictures and PDFs only, never a
  PSD, an AI or an IDML. A web page's file chooser on a phone offers them
  too (`application/octet-stream` asked with the names it has no type for).
- **SIMD**: where a layer has something, a row four pixels at a time
  (`retroui/simdkit`: `firstAlpha`, `lastAlpha`; 2.7 times sooner: the
  Move tool's box, Align, Properties); the place left by a transform filled
  as fast as memory. A warp of the transform four pixels at a time was
  tried and dropped: its sixteen reads a pixel cost as much as it saved.
  The layers' boxes are kept while they are the same (the Move tool's box
  is drawn each frame).
- **What GitHub's checks found**: a `return` after `result` in
  `retroui/dnsquery` and three variables given twice (`tools/returncheck.py`,
  `tools/writecheck.py`); the Windows programs (built on Linux) not
  building since 0.58 -- the SIMD headers' paths were turned into Windows'
  (`os./` with Windows the target): cut from the module's own path now;
  Retro Mail on macOS waiting for a keychain that never answered before its
  first frame -- the store's key is asked on a thread of its own now, *Opening
  the mail kept on this device...* shown meanwhile, asked once and kept
  (`storeKey`), and `retroui/secrets`' tools stopped after two minutes and
  not asked again (Retro Mail 1.2.1); macOS's own openssl, which will not act
  as a time-stamping authority, skipped in `test_store`; the gradient mesh's
  colors kept in a ring the leak checker sees held; `test_bigpicture`'s
  memory bound not asked of the sanitizers' build.
- **What the nightly runs found**: Retro Atelier kept every image closed
  once Save As had been begun for it -- the Save As dialog held its window
  (800 MB of closed images in an hour of random input); it, the question
  asked on closing and Lighting Effects let go of it now, as do the
  caches, sources and dialogs that held an image or its layers
  (`forgetDoc`), and the memory log says how many documents are still
  alive (`docsAlive`). Retro Files stopped at a file that gives an error
  partway through reading it (Linux's own under /sys; a disk failing, a
  share gone would too): `retroui/textfile` shows what was read and keeps
  why (`TextFile.error`, `HexFile.error`; the status says *could not be
  read further*; Retro Files 3.6.1, which also lets go of a font it showed
  once its sheet is drawn: `dropFontData` in `retroui/textengine`; each
  was kept for as long as it ran). The store's fuzzer found a zip whose
  zip64 numbers, near the largest there is, overflowed a sum in
  `retroui/zip` (a crash, not *damaged*): each limit is asked by taking
  away now (`zipEntries`, `readEntry`). Retro Podcast's History kept two
  copies of every show for each Unfollow and of every episode's state for
  each Mark Played (`UndoStack.record`), up to 200 steps: on GitHub, where
  the hour of random input reads real feeds, Retro Podcast's memory still
  grew in the second half (+17 MB, up to 380 MB); it keeps the one show
  and the one episode now (`did`; 120 steps on a library of 8 shows of 300
  episodes: 89 MB more before, nothing now; Retro Podcast 1.2.1). The
  photo fuzzer, once it took Quit, drew each frame over the last until it
  ran out of memory: it goes on as if started again -- and then found a
  floating palette dragged onto the dock by its title faulting
  (`retroui/dock`: it left the list of floating palettes in the middle of
  their loop; `dockPanels` walks copies of its lists now).

## 0.61.0

Retro Mail made safe, and for any mail: who a
message is from checked -- its provider's own checks, believed only from its
own servers, and its DKIM signature verified here -- the senders, domains
and links made to fool told over the message, tracking pictures and codes
taken out, the mail kept on the device encrypted; new mail the moment it
comes (IMAP IDLE), and POP3, JMAP and a company's own Exchange besides IMAP,
Microsoft 365 and Gmail. The kit got each piece: DNS, domain names as people
read them, DKIM and DMARC, an encrypted SQLite, POP3, JMAP, EWS with NTLM,
mail's text sixteen bytes at a time. And Retro Designer chooses several
controls at once, with a box.

- **Who a message is from** (`retroui/mailauth`: `checkSender`,
  `checkHeaders`, `verifyDkim`, `dmarcPolicy`, `parseAuthResults`,
  `providerAuthservs`, `topAuthserv`; `SenderCheck`, `DkimResult`): DKIM
  verified here, RSA and Ed25519 (RFC 6376, 8463), in each
  canonicalization, the key asked of DNS; a signature counts only for the
  From address's own domain or its organization's, and one that proves
  nothing (SHA-1, a body signed in part, a testing key, a short key) is not
  counted as proof. The provider's Authentication-Results (DMARC, DKIM,
  SPF; Microsoft's compauth) believed only from its own servers -- Gmail's,
  Microsoft's, iCloud's, Yahoo's, Fastmail's, Zoho's, or one learned from
  the account's mail -- and only the topmost. A domain's DMARC policy makes
  an unproven message unproven. Tested with RFC 8463's own example and
  messages dkimpy signed.
- **DNS** (`retroui/dnsquery`: `dnsQuery`, `dnsLookup`): TXT, MX, SRV, A,
  AAAA from the system's own resolver over UDP and TCP (resolv.conf,
  Windows' list), DNS over HTTPS where there is none; answers kept as long
  as they say; names kept for examples never asked. Retro Mail's setup
  asks it too, rather than Google's DNS over HTTPS.
- **Domain names as people read them** (`retroui/domains`:
  `registrableDomain`, `publicSuffix`, `sameOrganization`, `toAsciiHost`,
  `toUnicodeHost`, `punyEncode`, `punyDecode`, `skeleton`, `looksLike`,
  `mixedScripts`, `editDistance`): the Public Suffix List (10,000 rules,
  packed), IDNA's Punycode both ways, and Unicode's look-alike letters
  (UTS #39).
- **What is there to fool** (`retroui/mailsafety`: `cleanMail`,
  `isTracker`, `stripTracking`, `linkWarning`, `senderWarnings`;
  `MailSafety`, `LinkProblem`): tracking pictures taken out (a pixel or
  two, hidden, a tracking service's), tracking codes taken off links (utm_*,
  fbclid, gclid, mc_eid and seventy more), links whose words name another
  site or that hide where they go (a name before an @, an IP address,
  letters of two alphabets, a well-known site's look-alike), a sender whose
  name says a company the mail is not from, an address in the name that is
  not theirs, a domain like a contact's.
- **An encrypted database** (`openDb(path, key = ...)`, `encryptDb`,
  `decryptDb`, `isPlainDb`; `src/retroui/cryptvfs.c`): every page of the
  file and its WAL sealed with XChaCha20-Poly1305 where it is (a fresh
  nonce each write, its place bound in), a byte changed on disk found when
  it is read (code 8202), SQLite's journal and temporary files encrypted
  too; a file made without a key made encrypted and back, a crash part way
  put right. A writer killed five times (kill -9) leaves every transaction
  it finished. Writing takes about twice as long (20,000 rows in 120 ms,
  65 without); reading is as quick once a page is in the cache (16 MB for
  an encrypted file). Monocypher is now always compiled with -O2.
- **POP3** (`retroui/pop3`: `pop3Connect`, `login`, `loginOAuth`, `stat`,
  `uidl`, `list`, `top`, `retr`, `dele`, `rset`, `quit`; CAPA, STLS,
  SASL), **JMAP** (`retroui/jmap`: `jmapConnect`, `jmapBearer`,
  `jmapBasic`, `call`, `mailboxes`, `queryEmails`, `getEmails`,
  `emailChanges`, `setKeyword`, `setMailboxes`, `destroyEmails`,
  `download`, `upload`, `importEmail`, `identities`, `sendRaw`) and
  **Exchange Web Services** (`retroui/ews`: `ewsConnect`, `folders`,
  `syncItems`, `getItems`, `mimeOf`, `setRead`, `setFlag`, `setCategories`,
  `moveItems`, `deleteItems`, `sendMime`, `findItems`; Exchange 2010 and
  later), signed in with Basic or **NTLM** (`retroui/ntlm`: NTLMv2, with
  MD4, MD5 and HMAC-MD5 of its own, checked against MS-NLMP's numbers).
- **IMAP IDLE** (`idle(c, seconds, stop)`) and `waitRead` on a connection
  (`retroui/netconn`): the server says when mail comes.
- **SMTP never writes the Bcc header** (`withoutBcc`): a message sent
  through SMTP with Bcc showed it to everyone it went to.
- **Mail's text sixteen bytes at a time** (`simdtext.h`, in
  `retroui/mime`): base64 2x as fast, quoted-printable 9x, UTF-8 checked
  3.6x, an 8-bit charset made UTF-8 8x -- the plain loops' very bytes
  (`test_mimefast`).
- `retroui/mailsetup`: each big provider's POP3 server and how to make its
  app password (`MailServers.pop3`, `jmap`, `appPassword`); a domain's
  JMAP server from DNS; Proton Mail Bridge, Mail.ru.
- `retroui/rsa`'s SHA-256 is `retroui/sha2`'s (it was a slow one of its own).
- **Retro Mail 1.2.0:** POP3, JMAP and Exchange accounts in the Add Account
  Wizard (*Read with:*), with the provider's app-password steps; new mail
  at once on IMAP; who a message is from checked as its body comes, a red
  or yellow banner over one that is not, or may not be, from who it says,
  with Block Sender and Move to Junk; a sender's name or domain, or a link,
  made to fool, told; a link that is not what it looks like asked about
  before it opens, tracking codes taken off the links opened, tracking
  pictures taken out; the mail on the device encrypted (Tools > Options >
  Security), an older version's encrypted as it starts; *Search the
  server* said each server's way (IMAP SEARCH, Gmail's q, Microsoft's KQL,
  JMAP's filter, Exchange's AQS). 50,000 messages: a folder of 3,000 in
  9 ms, a search in 6 ms, 28,000 headers stored a second
  (`tools/mailbench.nim`).
- **Retro Designer** chooses several controls at once: a box dragged on the
  window (Ctrl or Shift to add), Ctrl+A, Ctrl+click and Shift+click; a
  property set on all of them of the same kind, moved, grouped and deleted
  together, one Undo each.
- The docs: `docs/retromail.md` (the new accounts, Safety), `docs/designer.md`,
  `THIRD-PARTY-NOTICES.md` (the Public Suffix List, Unicode's
  confusables).

## 0.60.0

The rest of what the four programs have that Retro Atelier had not, in one
release (animation and version history left for another): the layout
program's print and output -- Separations Preview, Overprint Preview, spot
inks and the Ink Manager, tagged PDF with alt text, Flex Layout, paragraph
shading and borders, conditional text, track changes and notes, PDF forms,
buttons and page transitions, EPUB, equations; the drawing program's Global
Edit, Envelope Distort, Live Paint, Intertwine and Pattern Options; the photo
editor's Relight with its lights on the canvas, Remove with its shadow,
Upscale, each layer's size and your own placeholder text; the quick-design
programs' Mockups, Styles and font pairs, Tidy Up, Lift Subject, remixable
templates with photo placeholders, Publish as a web page and an AI service of
your own driving the app's commands. And the kit eight or sixteen pixels at a
time where the processor can (AVX2 found at run time, NEON, WebAssembly's
SIMD128) -- the same pixels to the last bit.

- **SIMD in the kit** (`retroui/simdkit`, `simdkit.h`: GCC and Clang
  vector extensions; AVX2 found at run time, NEON on ARM, SIMD128 in a web
  page; `-d:retroNoSimd` for none): the UI renderer's fills, blends, masks
  and the opaque runs it copies (`blendMaskRow`, `overRow`, `widenRow`,
  `gatherOpaque`); JPEG's inverse DCT (`idctBlock`: whole numbers, a block
  with only its DC filled at once, the plain loop where a value could
  overflow), its colors (`yccRow`) and 4:2:0 upsampling (`fancyRow`), its
  Huffman codes read with their run and value at once; PNG's filters
  (`pngFilterSums`, `pngFilterRow`) and zlib's Adler-32 (`adlerUpdate`)
  and CRC-32 (`crcUpdate`, a table of slices); the camera's YUYV
  (`yuyvRow`) and video's luma (`lumaRow`); the CMYK planes of a PSD on all
  the cores. Each kernel tested against the plain loop (`test_simdkit`), on
  x86 with and without AVX2, 32-bit and ARM64. 12 megapixels on two cores:
  a JPEG decoded in 185 ms (301 before), 4:2:0 in 101 ms (149), at 1/8 in
  89 ms (113); a PNG saved in 1.13 s (1.57).
- **Spot inks and separations** (`retroui/inks`: `SpotInk`, `InkSettings`
  -- aliases, all spots to process --, `plates`, `inkAmounts`, `coverage`,
  `separationPx`, `overprinted`; `retroui/photoseps`: `docPlates`,
  `spotPlanes`, `inkAmountsAt`, `overprintPicture`, `sepContext`,
  `sepPixel`; `Doc.spotInks`, `inkSettings`, `sepView`, `overprintView`;
  `ShapePaint.spot`, `tint`): a shape filled with a spot ink prints on a
  plate of its own; View > Separations Preview shows the plates, each on
  or off (alone in black), and the ink at the pointer; View > Overprint
  Preview shows what overprints printed over what is under it; the Ink
  Manager aliases inks and sends spots to process.
- **The PDF for a press and for readers** (`retroui/pdf`: `spotInk`,
  `fillSpot`, `strokeSpot`, `overprint`, `beginTag`, `endTag`, `PdfDoc.tagged`,
  `displayTitle`; `retroui/photopdf`: `PdfOptions.tagged`, `interactive`,
  `noSpots`, `tagFor`; the Save PDF dialog's Accessibility and
  Interactivity): spot inks as Separation color spaces with their
  tints, overprint as the press wants it (`OPM 1`); a tagged PDF -- its
  parts in reading order in a structure tree, headings by their paragraph
  styles, each picture's alt text, decorations left out, its language.
- **Interactive PDF** (`PdfField`, `PdfFieldKind`, `formField`,
  `PageTransition`; `LayerAttrs.field`, `FieldSpec`, `pdfFieldOf`,
  `addFields`; Window > Buttons and Forms, Layout > Page Transitions): text
  fields, check boxes, radio buttons, combo and list boxes, signature
  fields and buttons that go to a page, a web address, show or hide a field,
  print, clear or submit -- each drawn as its layer looks; transitions when
  the PDF is shown full screen (Split, Blinds, Box, Wipe, Dissolve,
  Glitter, Fly, Push, Cover, Uncover, Fade).
- **What a layer is in print and for readers** (`LayerAttrs`: overprint
  fill and stroke, nonprinting, alt text, a decoration, its tag, a form
  field, a photo placeholder; `attrsToJson`, `attrsFrom`; Window >
  Attributes, Layer > Object Export Options), saved in the document.
- **Conditional text, track changes and notes** (`retroui/textengine`:
  `CharStyle.condition`, `added`, `deleted`, `memo`; `withConditions`,
  `applyCondition`, `trackedInsert`, `trackedDelete`, `withoutDeleted`,
  `showingChanges`, `changesOf`, `acceptChanges`, `rejectChanges`,
  `addMemo`, `memosOf`; `Doc.conditions`): text under a hidden condition
  left out as the document shows, prints and exports; what is typed and
  deleted kept as changes, by who and when, shown in color, accepted or
  rejected; notes on the words (Window > Conditional Text, Track Changes
  and Notes).
- **Paragraph shading and borders** (`ParaStyle.shading`, `shadeToText`,
  `shadeOffsets`, `border`, `borderWidths`): a color behind a paragraph,
  as wide as its column or its text, and lines round it.
- **Equations** (`retroui/mathtype`: `setMath`, `mathPolys`): math as TeX
  writes it -- fractions, roots, sub- and superscripts, sums, integrals,
  Greek letters, brackets that grow, words -- set as a shape, its source its
  alt text, tagged a formula (Type > Insert Equation).
- **Flex Layout** (`retroui/flexlayout`: `FlexBox`, `flexArrange`;
  `retroui/vectormake`: `flexOf`, `setFlex`, `arrangeFlex`): a group's
  frames in a row or a column, justified, aligned, wrapping, with a gap and
  padding, hugging what they hold; change one -- a text frame that grows
  -- and the others move, in the same step.
- **`stepEndHook`** (`retroui/photo`): an app's work as each step ends,
  while it is open still -- what follows a change done in that step and
  undone with it (Flex Layout's frames, Global Edit's shapes).
- **E-books and web pages** (`retroui/publish`: `PubDoc`, `epubOf`,
  `webPage`, `publishSite`; `retroui/photopublish`: `pubDocOf` of
  documents and books): EPUB 3, reflowable or fixed layout, its text text,
  its headings headings, each picture with its alt text, its cover, its
  table of contents, right to left for Arabic; a web page that keeps the
  layout on a computer and puts the text and pictures one under another on
  a phone (File > Export > EPUB, Publish as Web Page).
- **The drawing program's makers** (`retroui/vectormake`): Global Edit
  (`similarLayers`, `globalEdit`: the shapes like the one picked follow
  what is done to it); Live Paint (`LivePaint`, `faceMask`, `paintFaces`,
  `fillFace`: the faces where shapes overlap filled with the bucket, kept
  as the shapes move); Intertwine (`crossing`: where two cross, the one
  under brought over); Pattern Options (`PatternSpec`, `patternTile`: grid,
  bricks by row or column, hexagons, spacing, which overlaps in front);
  Tidy Up (`tidyUp`: a row, a column or a grid, the room between even).
- **Envelope Distort** (`retroui/liveeffects`: `leEnvelope`,
  `envelopeMesh`, `envelopeTop`): a shape bent by a mesh whose points are
  dragged, or fitted into the outline of the object over it (a Coons patch
  between its sides) -- live, released at any time.
- **Relight, without AI** (`retroui/photorelight`: `RelightLight` -- point,
  spot, sun --, `relight`): lights put on a photo by its own relief (its
  depth map, smoothed in proportion to the picture), their color, reach,
  height, angle and cone -- a spot's pool of light an ellipse where it
  points --, dragged on the image; Lighting Effects' light dragged on the
  image too.
- **Upscale and Remove with its shadow** (`upscaleDetail`, `upscaleDoc`,
  `shadowOf`): a picture two to four times as big, its edges kept sharp
  along their lines and its detail made again from the picture itself;
  the shadow an object casts found and removed with it.
- **Mockups** (`retroui/mockups`: `MockupKind`, `scene`, `makeMockup`): a
  design on a T-shirt, a mug, a phone, a laptop, a poster on a wall, a book
  cover, business cards, a tote bag -- a new document, the design a Smart
  Object in its place, the light and shade over it.
- **Styles and font pairs** (`retroui/designstyles`: `DesignStyle`,
  `builtInStyles`, `applyStyle`, `fontPairs`, `paletteMap`): a palette and
  a heading and body font on a whole design at once, each color to the
  palette's of its lightness (photo placeholders left as they are).
- **An AI service of your own** (`retroui/aiconnect`: `AiSettings`,
  `askAi`, `commandsOf`, `requestOf`): one that speaks OpenAI's chat
  completions (a local Ollama or LM Studio too) or Anthropic's Messages
  turns what you ask into the app's own commands, shown before they run;
  off until you set one, nothing sent before.
- **Liquify's preview on the GPU** (`gpuWarpMesh`; `liquifyImg`'s
  `preview`): the picture moved by the mesh as it is brushed, within a
  level of the CPU's; the picture itself always the CPU's.
- **Templates** (`retroui/phototemplates`): ten more (Product Launch, Real
  Estate Listing, Sale Post, Team Member, Photo Story, Travel Postcard,
  Magazine Cover, Recipe Card, Wedding Invitation, Portfolio Page), in the
  Assets store too; every template's frames photo placeholders
  (`LayerAttrs.placeholder`) -- a double-click puts a photo in.
- **`layerBytes`, `bytesText`**: how much memory a layer takes, as people
  read it.
- **Retro Atelier 5.6.0** (code 45): all of the above in its menus and
  panels (View, Window > Separations Preview, Attributes, Buttons and
  Forms, Conditional Text, Track Changes and Notes, Styles and Fonts,
  Pattern Options; Type > Track Changes, Insert Equation, Paragraph
  Shading and Borders; Layout > Flex Layout, Tidy Up, Page Transitions;
  Layer > Envelope Distort, Live Paint, Intertwine, Make Photo Placeholder;
  Select > Start Global Edit; Filter > Render > Relight; Image > Upscale;
  Edit > Remove with Its Shadow, Ink Manager, AI Connector, Ask AI; File >
  Mockups, Export > EPUB, Publish as Web Page), in Arabic too; previews
  while a dialog's slider is dragged made at the size shown and without
  the proof's colors, the picture itself when it is let go; Preferences:
  your own placeholder text, each layer's size in the Layers panel.

## 0.59.0

What was still missing from the three programs, all in one: nested line
styles, type on a perspective plane, the phone's own spell checker,
graphic styles, Round Corners and Scribble, Replace Spine, the Shape
Builder tool, artboard options, Gradient Feather, tangent and
perpendicular Smart Guides, layers renamed by what they hold, Data Merge
into files, hanging punctuation and Optical Margin Alignment, hyphenation
in six more languages, Find/Change for glyphs and objects with saved
queries, masters based on masters, the Hijri date, Check Document's
Arabic checks, IDML keeping styles, links and bookmarks; and the speed
work's rest -- the hot loops eight lanes at a time where the processor
has AVX2, the layers under the one painted on kept mixed, idle layers
kept small, Blend If and Box Blur on the GPU, threads in a web page by
default, an Android app that stays open when the phone changes its look.

- **Nested Line Styles** (`retroui/textengine`: `NestedLine`,
  `ParaStyle.lineStyles`, `repeatLast`): a paragraph's first lines in
  character styles of their own (small caps for the first line, as a
  chapter opens), the last ones repeated; laid out again until the lines
  stand still, a nested style over them as the layout program has it.
  IDML writes and reads them (`AllLineStyles`), with the nested and GREP
  styles (`AllNestedStyles`, `AllGREPStyles`) and the character and
  object styles they name, in `Styles.xml`.
- **Type on a perspective plane** (`TextData.persp`, `perspBox`,
  `perspOn`; `retroui/perspectivegrid`: `textOntoPlane`, `textOffPlane`;
  `flatTextLayer`): the text set flat and drawn through the plane, still
  text -- typed in flat, put back on the plane when done; Release with
  Perspective lets it go.
- **The phone's own spell checker** (`retroui/spell`,
  `tools/android/RetroSpell.java`): Android's (its keyboard's:
  Gboard's, Samsung's) and iOS's `UITextChecker`, words checked and
  suggestions, in the text's language.
- **Graphic Styles** (`GraphicStyleDef`, `Doc.graphicStyles`,
  `graphicStyleIndex`, `graphicStyleOf`, `applyGraphicStyle`,
  `graphicStyleToJson`, `graphicStyleFromJson`): all of how a shape looks
  -- its fills and strokes, brush, widths, live effects, the layer's
  style, opacity and mode -- kept by name and given to other shapes,
  their outlines kept; saved in the document.
- **Live effects** (`retroui/liveeffects`: `roundCorners`, `scribble`;
  `leRoundCorners`, `leScribble`): Stylize > Round Corners (each corner
  cut back and curved, smooth points as they are) and Scribble (the
  inside as lines drawn back and forth, their spacing, width, angle and
  looseness).
- **Replace Spine** (`retroui/photovector`: `alongSpine`): a
  blend's shapes along a path, evenly apart, turned with it when asked
  (Align to Path).
- **Smart Guides for lines** (`retroui/pathtools`: `snapTangentPerp`):
  the end of a line drawn snaps where it would meet a shape's outline at
  a right angle, or just touch it.
- **Artboards** (`retroui/photocc`: `artboardColor`, `setArtboardColor`,
  `lockArtboard`): an artboard's color (transparent: none) and its lock.
- **Gradient Feather** (`GradientFeather`, `Layer.gradFeather`): a layer
  fading across itself, linear at an angle or radial, from one opacity
  to another, with its mask if it has one; saved; the GPU leaves such a
  layer to the CPU.
- **Layers renamed by what they hold** (`retroui/photocc`: `autoRename`;
  `contentName` knows more): a shape by its color and kind ("Red
  Rectangle"), a small thing by where it is ("Red Shape, Bottom Right"),
  a band of blue at the top "Sky", of green at the bottom "Grass", a
  group by its layers ("Title and 2 more").
- **Data Merge into files** (`retroui/datamerge`: `exportRows`,
  `fileNameFor`): a PNG or JPEG a row, each named by a column (made safe
  for a file name, made unique) or numbered -- for a single picture, as
  Photoshop's Data Sets as Files.
- **Hanging punctuation** (`ParaStyle.hanging`, `ignoreOptical`;
  `TextData.opticalMargin`; `hangOf`): Roman Hanging Punctuation (quotes,
  periods, commas, hyphens all out of the line; dashes, colons,
  semicolons, ellipses half) and Optical Margin Alignment (some letters'
  edges too: A, T, V, W, Y); the room they leave counted when the lines
  are broken, by both composers; Arabic's comma and full stop hang too.
  PSD keeps Roman Hanging Punctuation; IDML Optical Margin Alignment
  (`StoryPreference`) and Ignore Optical Margin (`IgnoreEdgeAlignment`).
- **Hyphenation in its language** (`retroui/hyphenate`:
  `hyphenLanguages`, `hasPatterns`, `hyphenPoints(..., lang)`,
  `hyphenated(..., lang)`; `CharStyle.lang`): French, German (the reformed
  spelling, 2006), Spanish, Italian, Portuguese and Dutch besides English --
  hyph-utf8's patterns, each with its notice (`vendor/hyph-*.tex`; the
  programs carry them packed with LZMA, `tools/packlzma.py`: 175 KB for
  all seven, each unpacked the first time its language is hyphenated) --
  accented letters, an apostrophe in a French or Italian word, each
  language's own least letters at a word's ends; the five-letter least
  word of the layout program. IDML keeps each word's language
  (`AppliedLanguage`).
- **Find/Change** (`retroui/textsearch`: `glyphOf`, `findGlyph`,
  `changeGlyph`, `QueryKind`, `SavedQuery`, `builtInQueries`,
  `queriesToJson`, `queriesFrom`; `retroui/photo`: `ObjectKind`,
  `ObjectQuery`, `ObjectChange`, `matchesObject`, `findObjects`,
  `changeObjects`): a glyph in a font (or any) changed to another in a
  font of its own; frames by their fill, stroke, weight, opacity, Object
  Style, kind and name, changed to others in a step; searches kept by
  name, and the ones it comes with (spaces and returns made single,
  whitespace at the ends of lines, dashes, quotes, phone numbers; Arabic's
  tatweel taken away, its comma and question mark).
- **Masters based on masters** (`retroui/photobook`: `Master.basedOn`,
  `masterChain`, `setBasedOn`): a master's pages show the master it is
  based on too, under its own -- and so does the master, as it is edited;
  never round; saved with the book; IDML as the layout program writes it
  (the master's pages with the other applied).
- **The Hijri calendar** (new `retroui/hijri`: `toHijri`, `fromHijri`,
  `hijriMonthName`, `arabicMonthName`, `arabicDayName`, `arabicDigits`,
  `hijriDate`, `arabicDate`): Umm al-Qura's (1924 to 2077; its months'
  first days from the hijridate package's table, MIT -- checked against
  its 840 dates both ways), the arithmetical calendar outside it; dates in
  Arabic, the Gulf's and Egypt's month names or the Levant's, Arabic-Indic
  digits. **Text Variables** (`dayIn`, `withVariables`): `<hijri>`,
  `<hijri:en>`, `<hijri:num>`, `<hijri:full>`, `<date:ar>`,
  `<date:ar-sy>`, `<date:ar-full>`, `<date:dd/MM/yyyy>` (any format), and
  `<modified:...>` the same.
- **Check Document's Arabic** (`retroui/preflight`): Arabic in a font
  picked for it that has no Arabic letters, set left to right, slanted, tracked apart, typed as
  presentation forms (copied from a PDF), lengthened by tatweel typed by
  hand in justified text, its digits of two kinds.
- **IDML** (`retroui/idml`): hyperlinks (`HyperlinkTextSource`, to an
  address, a destination, a page), destinations and bookmarks, written
  and read; Object Styles on frames and shapes.
- **Eight lanes, and fewer passes** (`retroui/simd`, `simdkern.h`,
  `simdmix.h`: `mixOpt`, `lutAdj`, `lutInk`, `preRow`, `hasAvx2`,
  `forceAvx2`): the layers mixed four or eight pixels at a time over any
  pixels now -- masks, clipping, Blend If, opacity, fill -- AVX2 picked
  when the processor has it, the same pixels either way; Hue/Saturation,
  Curves and the other tables, and a CMYK proof, looked up with exact
  arithmetic four at a time; a gaussian blur's strips sized to the cache.
  **The layers under the one painted on kept mixed** (`compositeBelow`):
  in tiles, the painted layer and those over it mixed on them -- the same
  pixels, six times sooner over nine layers. **Idle layers kept small**
  (`Layer.pxRaw`, `px`, `parked`; `canPark`, `parkLayer`, `parkHidden`,
  `parkAll`, `parkedBytes`): their pixels deflated in tiles, or on the
  scratch disk, until they are next read -- the app parks, after a
  minute unchanged, the layers of the documents not shown and the hidden
  ones of those shown, and all it can when the system is short of memory.
  At 4000 x 3000 on two cores (best of three, `-d:useMalloc`):

  | | 0.58.0 | now | |
  |---|---|---|---|
  | 300 dabs painted over nine layers | 95.3 ms | 15.7 ms | 6.1x |
  | three masked layers mixed | 198.8 ms | 35.0 ms | 5.7x |
  | two clipped layers | 150.3 ms | 33.7 ms | 4.5x |
  | two Blend If layers | 242.0 ms | 74.9 ms | 3.2x |
  | five layers mixed | 121.2 ms | 64.5 ms | 1.9x |
  | Hue, Color, Luminosity layers | 1491.1 ms | 762.0 ms | 2.0x |
  | two Hue/Saturation adjustment layers | 500.1 ms | 278.9 ms | 1.8x |
  | a CMYK proof (one core) | 499.9 ms | 291.3 ms | 1.7x |
  | Gaussian Blur 5 px | 308.3 ms | 181.7 ms | 1.7x |
  | Gaussian Blur 8 px | 436.7 ms | 232.8 ms | 1.9x |
  | bicubic to 6000 x 4500 | 280.9 ms | 194.5 ms | 1.4x |

- **On the GPU** (`retroui/photogpu`, `retroui/gfxgpu`: `gpuBoxBlur`):
  Blend If mixed on the GPU (the same pixels as the CPU's), Box Blur
  there for big pictures.
- **Web pages** (`retroweb`, `retro.js`): built with threads by default
  (`--no-threads` for one build without), the page falling back to the
  build without them where the browser will not give the memory; SIMD128
  was already on.
- **Android** (`uirelays/drivers/android_glue.c`): an app stays open when
  the phone changes its look (a new theme, its fonts): the activity made
  again is taken over, nothing lost; the mock tests drive it.
- **Tests**: `test_simd`, `test_photospeed`, `test_gpucomposite`,
  `test_textcompose`, `test_idml`, `test_perspectivegrid`,
  `test_photocc`, `test_pathtools`, `test_datamerge`, `test_textsearch`,
  `test_textengine`, `test_photobook`, `test_hyperlinks` grow; the
  Android mock tests a relaunch.

Retro Atelier 5.5.0: Paragraph > **Drop Caps and Nested Styles** with
Nested Line Styles; **Layer > Perspective > Release with Perspective**,
type staying type on a plane; the phone's spell checker; **Window >
Graphic Styles**; **Layer > Live Effects > Stylize > Round Corners,
Scribble**; the **Shape Builder tool** (drag across the parts of
overlapping shapes; Alt+drag takes them away); **Layer > Path Operations
> Replace Spine**; **Artboard Options** (the options bar); **Layer >
Gradient Feather**; tangent and perpendicular Smart Guides; **Recolor
Design** from another open picture's colors; **Layer > Rename Layers by
Content** (and in the Layers palette's menu); **Data Merge: Export a File
a Row**; the Paragraph panel's **Roman Hanging Punctuation**, **Optical
Margin Alignment**, **Ignore Optical Margin**; the Character panel's
**Language**; **Find/Change** with Text, GREP, Glyph and Object searches
and its Query menu; **Layout > Masters > Master Options** (Based on
Master); **Type > Text Variables > Insert Date As** (the Hijri date, the
Arabic date); Check Document's Arabic checks; painting over many layers
much sooner; idle layers kept small; every new word in Arabic.

## 0.58.0

The three programs side by side: the photo program's missing filters and
looks, the drawing program's tools on shapes and paths, and the layout
program's text -- paragraphs in formats of their own set by the
Paragraph Composer, kept together, across or split in columns, nested
and GREP styles, object styles, spelling, hyperlinks, cross-references,
text variables, bookmarks, linked pictures and packaging; the layers
mixed, blurs and resizing four pixels at a time; the phone's own folder
picker.

- **Filters** (`retroui/photoblurs`: `averageBlur`, `boxBlur`,
  `shapeBlur`, `smartBlur`, `lensBlur`, `LensBlur`, `runsOf`,
  `irisRuns`): Average; Box Blur (running sums: any radius the same
  cost); Shape Blur (any shape as the kernel); Smart Blur (Normal, Edge
  Only, Overlay Edge, its threshold and quality); Lens Blur (a depth map
  from the transparency, a layer mask or a channel, the iris's shape,
  blade curvature and rotation, specular highlights, noise). The Filter
  Gallery's own (`retroui/photoartistic`): Fresco, Neon Glow, Palette
  Knife, Rough Pastels, Smudge Stick, Underpainting, Dark Strokes,
  Sprayed Strokes, Diffuse Glow, Glass (its textures), Ocean Ripple,
  Chalk & Charcoal, Conté Crayon, Note Paper, Plaster, Water Paper,
  Glowing Edges, and HSB/HSL. `filterOrigin`: where the part filtered is.
- **Light** (`retroui/photodevelop`: `lightLut`, `lightFn`): an
  adjustment layer of exposure, contrast, highlights, shadows, whites and
  blacks; PSD keeps it as Curves.
- **Pattern Overlay** (`fxPatternOverlay`, `Effect.pattern`, `scale`;
  `retroui/photostyles`: `patternTile`, `PatternNames`): a layer style of
  a tile repeated from the layer's corner, scaled and turned; PSD reads and writes it and its
  patterns (`PsdPattern`). Gradients drawn dithered (no bands).
- **Matting** (`removeMatte`, `defringe`): Defringe, Remove Black Matte,
  Remove White Matte.
- **Pattern Preview** (`Doc.patternPreview`, `PaintOpts.wrap`): the image
  shown tiled round itself; a dab past an edge goes on at the other.
- **The drawing program's tools** (`retroui/pathtools`: `erasePath`,
  `smoothPath`, `cutAt`, `knifeCut`, `joinEnds`, `openEnds`, `eraseShape`,
  `blobMerge`, `similarShapes`, `groupOfLayer`, `anchorsIn`, `arcPath`,
  `rectGridPath`, `polarGridPath`, `flareShapes`, `meshAddLines`,
  `meshNearest`, `meshRemoveAt`): Group Selection, the Magic Wand and the
  Lasso for shapes and points, Smooth, Path Eraser, Join, Eraser,
  Scissors, Knife, Blob Brush, Arc, Rectangular and Polar Grids, Flare,
  Mesh; Ellipse and Polygon frames.
- **Strokes drawn with a brush** (`StrokeBrush`: Calligraphic, Art,
  Pattern, Scatter; `retroui/pathbrush`: `strokeBrushOf`) and **variable
  widths** (`WidthPoint`, `widthAt`, `varStrokeOutline`): the Paintbrush's
  strokes stay paths; the Width tool's points and profiles.
- **Appearance** (`Appearance`, `ShapeData.appearance`, `expanded`,
  `exportParts`, `isPlain`): more fills and strokes on a shape, each with
  its opacity, blend mode, effects, above or below; SVG and PDF draw each
  part.
- **Live effects** (`retroui/liveeffects`: `LiveEffect`, `puckerBloat`,
  `roughen`, `transformEffect`, `tweak`, `twist`, `zigZag`, `freeDistort`,
  `warpEffect`, `offsetEffect`, `repeatRadial`, `repeatGrid`,
  `repeatMirror`, `applyEffects`): Distort & Transform, Warp, Offset Path,
  and Repeat (radial, grid, mirror) done to the path each time it is
  drawn; Expand Appearance makes them real.
- **Three-point perspective** (`pkThreePoint`, `vertY`, `threePoint`).
- **The layout program's text** (`retroui/textengine`): each paragraph a
  format of its own (`CharStyle.para`, `TextData.paraFmts`, `tailFmt`,
  `fmtOf`, `paraFmtAt`, `paraBounds`, `setParaFmt`, `changeParas`) --
  joined, a paragraph takes the first's; split, both halves keep it. The
  **Paragraph Composer** (`ParaStyle.composer`, `Composer`: every way of
  breaking a paragraph weighed at once, Knuth and Plass's; Auto for
  justified text, the Single-line Composer for the rest).
  **Justification** (`wordSpacing`, `letterSpacing`, `glyphScaling`: the
  least, wanted and most). **Keep Options** (`keepWithNext`,
  `keepTogether`, `keepStart`, `keepEnd`, `startAt`: in the next column,
  frame or page). **Span Columns** (`spanAll`: a heading across the
  columns, the columns above it balanced; `splitColumns`). **Balance
  Columns**, **Inset Spacing** and **Vertical Justification**
  (`TextData.balance`, `inset`, `vjust`, `VertJust`). **Nested and GREP
  styles** (`NestedStyle`, `NestedUnit`, `GrepStyle`, `grepHook` -- set
  by `retroui/textsearch`). **Next Style** (`nextStyle`). Saved in the
  document; IDML writes and reads each paragraph's range with its keeps,
  spans, composer and spacing, and the frame's inset, vertical
  justification and balance. A table of contents finds each paragraph in
  its style.
- **Hyperlinks, destinations and cross-references**
  (`CharStyle.link`: a web or mail address, `#name`, `page:N`, `=name`;
  `linkRuns`): text variables shown in place (`withVariables`:
  `<file>`, `<date>`, `<modified>`, `<head:Style>` -- `runningHead` --
  and `<ref:name>`, the page a destination is on: `Doc.refPages`, a book
  keeping where each is). The PDF (`retroui/photopdf`: `linkRects`,
  `docDests`, `addBookmarks`; `PdfOptions.noLinks`, `noBookmarks`,
  `dests`, `pageMap`) makes them links -- to an address, a page, a
  destination -- and **bookmarks** (`DocBookmark`, `Doc.bookmarks`;
  `retroui/pdf`: `PdfBookmark`, `PdfDoc.bookmarks`, `linkToPage`) its
  outline, entries under entries.
- **Object Styles** (`ObjectStyleDef`, `Doc.objectStyles`,
  `Layer.objectStyle`, `objectStyleOf`, `applyObjectStyle`,
  `redefineObjectStyle`, `renameObjectStyle`, `deleteObjectStyle`,
  `objectStyleOverridden`): a shape's fill and stroke, the layer's
  effects, a text frame's options and its paragraph style, kept by name;
  each layer that has one changes when it is redefined. Paragraph styles
  go to the paragraphs picked (`applyParaStyle(..., a, b)`); a character
  style redefined changes the nested and GREP styles that use it.
- **Linked pictures** (`SmartData.link`, `linkStamp`) and
  `fontFileOf`: what Package needs.
- **The phone's own folder picker** (`retroui/systemfiles`:
  `systemFolderDialog`, `systemFoldersOn`, `hasSystemFolders`,
  `flushSystemFolders`; `SystemFilesBackend.askFolder`, `folderPicked`,
  `putInto`): `fileDialog` and `filePicker` picking a folder show
  Android's; what the app writes into the folder it is given goes into
  the one picked, its folders as folders.
- **Four pixels at a time** (`retroui/simd`, `simdkern.h`: the compilers'
  own vectors -- SSE2 or AVX on x86, NEON on ARM, SIMD128 in a web page
  built with it, lane by lane elsewhere; `-d:retroNoSimd` for the plain
  loops): the layers mixed over opaque pixels (Normal and the separable
  modes, exactly as before), a gaussian blur's passes, Box Blur, and
  resampling across then down. At 4000 x 3000 on two cores (best of
  three, `-d:useMalloc`):

  | | before | now | |
  |---|---|---|---|
  | five layers mixed | 212 ms | 117 ms | 1.81x |
  | Gaussian Blur 5 px | 390 ms | 320 ms | 1.22x |
  | Gaussian Blur 10 px | 267 ms | 181 ms | 1.47x |
  | Gaussian Blur 40 px | 126 ms | 68 ms | 1.86x |
  | Box Blur 10 px | 305 ms | 135 ms | 2.26x |
  | bicubic to 6000 x 4500 | 654 ms | 246 ms | 2.67x |

- **Google Fonts** (`FontFetchHooks.progress`, `stop`): a download says
  how far it has come and can be stopped.
- **Tests**: `test_photoparity` (every new filter, tool, panel and dialog
  of Retro Atelier through its menus and its window's input),
  `test_textcompose`, `test_hyperlinks`, `test_simd`, `test_photoblurs`,
  `test_pathtools`; the IDML, system files, book and perspective tests
  grow.

Retro Atelier 5.4.0: **Filter > Blur > Average, Box Blur, Shape Blur,
Smart Blur, Lens Blur** and the new Filter Gallery filters;
**Layer > New Adjustment Layer > Light**; **Layer Style > Pattern
Overlay**; **Layer > Matting**; **View > Pattern Preview** and **Pixel
Grid**; the drawing program's tools in the toolbar's Vector group (with
their options in the bar), **Window > Brushes (Vector)** and
**Appearance**, **Effect > Distort & Transform, Warp, Repeat**, **Object
> Transform Each**, the Eyedropper taking a shape's whole look, the
three-point perspective grid and the Perspective Selection tool; the
Paragraph panel's **Composer**, **Justification**, **Keep Options**,
**Span Columns**, **Nested Styles** and **GREP Styles** for the
paragraphs the selection is in; **Type > Text Frame Options** with
Balance Columns, Inset Spacing and Vertical Justification; **Paragraph
Style Options** (a double-click on a style: its name, Next Style, keeps,
justification, drop caps and nested styles, GREP styles); **Window >
Object Styles**; **Edit > Spelling > Check Spelling, Dynamic Spelling**
(the system's checker, English and Arabic); **Type > Text Variables**
and **Hyperlinks & Cross-References**; **Window > Bookmarks** and
**Links**; **File > Place Linked** and **Package** (the document or the
book, its linked pictures and fonts, IDML, PDF and a report, in a folder
-- on a phone, the system's folder picker); Google Fonts' progress and
Cancel; every new word in Arabic.

## 0.57.0

Layout and drawing as the layout and drawing programs work them:
footnotes and endnotes, a table of contents and an index, English
hyphenation, objects anchored in text, Find/Change with patterns and the
Story Editor, Data Merge, text frames threaded by their ports and sized by
Auto-Size, a perspective grid, brushes along a path, a real gradient mesh,
ligatures as the Arabic edition sets them; IDML with real tables, notes and
threads; a program run without a window; and painted layers that take
memory only where they are painted.

- **Footnotes and endnotes** (`retroui/textengine`: `Footnote`,
  `NoteOptions`, `insertNote`, `noteMarks`, `tidyNotes`, `noteNumber`,
  `notesAsText`): a reference in the text, numbered (digits, Arabic-Indic,
  Roman, letters, abjad; a first number, before and after it, its size),
  its note at the foot of the box -- the text kept above them, a rule over
  them (its width, length and color) -- or after the text under a heading
  ("Notes", "الحواشي"). A note whose reference is deleted goes with it.
  PSD and SVG carry them as text; IDML as the layout program's own
  footnotes, both ways.
- **A table of contents and an index** (`retroui/booklists`: `tocEntries`,
  `indexEntries`, `tocText`, `indexText`): the headings of a book -- the
  paragraph styles picked, each a level, or the type at a size and over --
  in the pages' order with their page numbers; the words and phrases
  asked for found on their pages as whole words, in any case, Arabic with
  or without its marks, sorted, a heading for each first letter if asked;
  each as a text box (a table of two columns, the numbers at the edge),
  made again when the pages change.
- **Hyphenation** (`retroui/hyphenate`: `hyphenPoints`, `hyphenated`;
  `ParaStyle.hyphenate`): English words broken at a line's end in a box,
  by Liang's patterns (the TeX patterns for American English, Gerard D. C.
  Kuiken's, vendored as `vendor/hyph-en-us.tex`). PSD and IDML keep it.
- **Paragraph styles carry drop caps and the baseline grid**
  (`ParaStyle.gridAlign`): a style put on a paragraph sets them too.
- **Objects anchored in text** (`Layer.anchorTo`, `anchorAt`,
  `anchorToText`, `releaseAnchor`, `anchorOrigin`, `anchorPlaces`): a
  shape, a picture or a frame keeps its place by a character of a text
  and moves with its line as the text changes; kept in the file.
- **Find and change** (`retroui/textsearch`: `compilePattern`, `find`,
  `findAll`, `expand`, `findIn`, `changeIn`): words, or patterns as GREP
  writes them -- digits (Arabic-Indic too), letters, spaces, classes,
  groups, either-or, counts, the fewest, a line's start and end, word
  edges -- found in characters, not bytes; the change with the groups
  ($1), each text keeping its styles. `editPlain`: a text's words changed
  as plain text, the styles kept for what did not change (a story editor).
- **Data Merge** (`retroui/datamerge`: `fieldsOf`, `merged`): a design
  whose text says «Field» (or <<Field>>) and whose frames are named for a
  column with an @ (@Photo), and a table (CSV): each row a copy with the
  fields filled and the pictures the row names placed to fill their
  frames.
- **Text frames as the layout program has them**: text in a box keeps to
  it -- what does not fit is overset, not drawn below it, a line too tall
  for the box too (`TextLayout.overflow`). **Auto-Size**
  (`TextData.autoSize`, `autoRef`, `TextAutoSize`, `autoSized`): the box
  as tall as its text, as wide as its longest line, both, or both in
  proportion, the reference point picked staying; drawn so by `drawText`.
  **Threads** (`followerOf`, `storyHead`, `canThread`, `threadText`,
  `unthreadText`; a book: `storyStart`, `threadPages`, `unlinkPages(...,
  keepText = false)`): a box threaded after another, its own words added
  to the story's end, one put in between; the thread broken, the boxes
  after it empty and the text overset in the box before -- on one page or
  from page to page.
- **IDML**: real tables both ways; footnotes; ligatures, OpenType features
  and hyphenation; columns and Auto-Size read; threaded frames written as
  one story (each frame's previous and next) and read back threaded, on a
  page and from page to page.
- **A perspective grid** (`retroui/perspectivegrid`: `PerspectiveGrid`,
  `defaultGrid`, `onePoint`, `planeQuad`, `gridLines`, `ontoPlane`,
  `pixelsOntoPlane`, `gridToJson`, `gridFrom`; `Doc.perspective`): one or
  two vanishing points, the walls and the floor; a path or a painted
  layer laid on a plane where it is (the corners of its box stay, the
  rest follows the plane). `retroui/photovp`: `onFront`.
- **Brushes along a path** (`retroui/pathbrush`: `PathBrush`,
  `brushedPath`, `builtinBrush`, `BuiltinBrushes`): artwork laid along a
  path -- Art (stretched and bent along all of it), Pattern (copies one
  after another, each bent), Scatter (copies turned with it) -- as
  outlines to fill; eight brushes come with it, any shape's outline is one.
- **A gradient mesh** (`ShapePaint` style 6, `meshCols`, `meshPaint`,
  `meshAt`): a grid of colored points over a shape, each point movable --
  the colors bend with it; in SVG as a picture.
- **Ligatures as the Arabic edition sets them** (`ligaturesOn`,
  `withLigatures`, `featureOn`, `withFeature`, `OpenTypeMenu`): standard
  ligatures on or off (Arabic's required ones stay), and the OpenType
  features a font has; PSD and IDML both ways.
- **A program without a window** (`retroui/headless`: `useHeadless`,
  `headlessInput`, `headlessShot`, `headlessPixels`): its frames drawn in
  memory, the input it is given used -- for a command line, a server,
  tests.
- **Memory**: a painted layer, its copies (Duplicate Layer, a page
  copied) and a layer read back from its file take memory only where
  something is painted (`sparseCopy`; `zeroPixels` gets pages never used);
  the undo history's room shared by the open documents; a closed
  document's last references let go; the heap trimmed while input keeps
  coming; `RETRO_DEVICE_MB` sets the memory a program takes the device to
  have.
- **Tests**: `test_handpass` uses every tool of Retro Atelier's toolbar
  as a person would -- a click, a drag, Shift, Alt and Ctrl, a double
  click, the arrows, a finger's tap, drag and long press, a pen and its
  eraser end -- and undoes it all to the picture it began with; and
  `test_booklists`, `test_datamerge`, `test_textsearch`, `test_headless`,
  `test_perspectivegrid`, `test_pathbrush`.

Retro Atelier 5.3.0: **Type > Insert Footnote, Insert Endnote, Footnotes
and Endnotes**; **Layout > Table of Contents, Index** (and Update);
**Paragraph > Hyphenate**; **Layer > Anchor to Text, Release Anchor**;
**Edit > Find/Change** (patterns, this text, the page or the book) and
**Type > Story Editor**; **Layout > Data Merge** (a preview row, Create
Merged Document); **Type > Text Frame Options** (columns, gutter,
Auto-Size and its reference point) -- the template's titles and headings
grow with their size; a text box picked with the Move tool shows its **in
and out ports** (a triangle when threaded, a red plus when overset): the
out port clicked loads the text, a box clicked takes it, a click or drag
where there is none makes one (on another page of a book too), the port
of a threaded box then the box at the thread's other end -- or a
double-click on the port -- breaks it, Esc lets the text go; the
thread's lines show (View > Show > Text Threads); **View > Perspective
Grid** (Show, Lock, One and Two Point, Define Grid, the planes) with the
plane widget at the view's corner and handles to move the points, the
horizon, the ground, the height and the depth -- the Shape tools draw on
the active plane, **Layer > Perspective > Attach to Active Plane**;
**Path Operations > Apply Brush to Path** and **Gradient Mesh**; the
Character panel's menu **Ligatures** and **Type > OpenType**; **Check
Document** counts the notes; `--headless` (with `--shot OUT.png` for the
window's picture), `--help`; every new word in Arabic. Fixed: the
Channels panel of a page-shaped picture (it failed); the memory of long
sessions (a closed document's pictures kept, each document's undo room
taken as all of the device's).

## 0.56.0

Drawing and layout nearer the photo side: pictures made vectors, type
made shapes, blends, Shape Builder, live shapes, tables, charts and maps,
pictures in shapes and type, a font for Arabic and one for Latin, drop
caps, a baseline grid, export by pages or spreads, IDML, Check Document,
new drawings and books from templates -- and shape and type layers that
take memory only where they draw.

- **Tables** (`retroui/textengine`, `TextData.table`, `TableStyle`): text
  in a box as a table -- each paragraph a row, tabs between its cells,
  each cell's text set in its column (wrapped, aligned, Arabic from the
  right, numbers at the right if asked), the rows as tall as their
  tallest cell; header rows (fill, text color, bold), the rows' fill and
  stripes, lines round it, under the header, between the rows or round
  every cell, their color and width, padding, the columns' widths as
  parts; nine themes (`tableTheme`, `tableThemes`). Fills go under the
  letters (`TextLayout.backs`); a click lands in the cell under it. In a
  PDF with live text, and in SVG (as outlines).
- **A font for Arabic and one for Latin** (`CharStyle.arabicFont`,
  `latinFont`: `ScriptFont`): each script's letters -- and the spaces and
  digits between them -- in a font, style, size, raise, color and
  tracking of their own, as Arabic and English are set together.
  `scriptFontsApplied` gives the text as runs of one font each (the PSD
  writer and IDML use it).
- **Charts and maps for pages** (`retroui/infographics`): `chartSvg` --
  columns, bars, stacked, lines, areas, pies, donuts, radar -- in nine
  themes, every part set (title, subtitle, legend, grid, axes' names,
  value labels, decimals, before and after the numbers, Arabic digits,
  fonts and sizes, corners, gaps, line widths, dots, smooth lines, a
  donut's hole, a card behind, right to left); `mapSvg` -- the world or a
  part of it (ten regions, or the countries named) in three projections
  (Equal Earth, Mercator, Plate Carrée), countries colored on a scale by
  their values or as chosen, names, numbers, cities, a scale, a
  graticule, in seven themes. Placed (`placeSvg`), their parts are shape
  and type layers. Their settings as JSON (`toJson`, `chartFrom`,
  `mapFrom`); the numbers from a table (`chartData`, `mapValues`).
  `retroui/mapview`: `countryRings`, `countryLabelAt`, `countryCodeAt`.
- **Pictures in shapes and type** (`retroui/photowarp`, `contentQuad`,
  `FrameFit`): a placed picture fitted to its frame -- Fill Frame
  Proportionally, Fit Content Proportionally, Fit Content to Frame,
  Center Content, Original Size -- then scaled, turned, moved, flipped.
- **Live shapes** (`retroui/liveshapes`): twenty shapes drawn from a few
  numbers that can be changed again (arrows, chevrons, speech and thought
  bubbles, badges, ribbons, hearts, gears, polygons and stars with round
  corners, rectangles with each corner its own, crosses, rings,
  triangles, parallelograms, trapezoids, tags, pies, blobs):
  `liveShapePath`, `paramsOf`, `defaultParams`.
- **Shape Builder** (`shapeRegions`, `buildShapes`): where shapes overlap,
  each a region; the regions picked made one shape, others taken away,
  each shape what is left (traced and fitted with curves).
- **Freeform gradients** (`ShapePaint.points`, style 5, `freeformPaint`,
  `freeformAt`): colors at points of a shape, blended smoothly between --
  the look of a gradient mesh (the points do not bend a grid).
- **Blends** ease their steps and their colors apart (`BlendEase`,
  `eased`).
- **Export by pages or spreads** (`retroui/photobook`, `exportBook`,
  `BookExport`, `pageList`, `exportSheets`): a book's pages, all or a
  range ("1-3, 5, 8-"), as pages or as spreads (facing pages one sheet),
  into one PDF -- `retroui/photopdf`'s `addSpreadPage` puts pages side by
  side, the marks round the spread, each page's bleed only past its outer
  edges -- or a JPEG or PNG a sheet, at a resolution of its own.
- **IDML** (`retroui/idml`): a book as the exchange package the page
  layout program opens -- spreads, masters (the page number as its own),
  text frames and their stories (fonts, sizes, colors, alignment,
  indents, direction, drop caps), rectangles, ovals and polygons, a layer
  of one color as a filled frame (white paper left out), the rest as
  linked pictures (`saveBookIdml`, `saveDocIdml`) -- and read back
  as a book (`readIdml`: pages, text frames, shapes, linked pictures).
- **Check Document** (`retroui/preflight`): text that does not fit and
  goes nowhere, fonts not here, pictures too coarse as placed, empty
  frames, type too near the edge, hidden and empty layers, a resolution
  under the print's -- for a document or every page of a book.
- `Layer.meta`: what an app keeps with a layer (kept by undo and in the
  file).
- Vibrance takes Temperature and Tint (`vibranceFn`; the adjustment
  layer's third and fourth numbers).

- **Image Trace** (`retroui/imagetrace`): a picture made filled vector
  shapes that look like it -- `traceImage(px, w, h, options)`, one shape
  a color, from the biggest up, each with its holes; in color (k-means++
  colors), grays or black and white; stacked (no gaps between shapes) or
  side by side; specks under `noise` pixels left out, the outlines
  fitted with curves (`paths`, `corners`), white left out (`ignoreWhite`)
  or softened first (`blur`). Ten presets (`tracePreset`: 3, 6 and 16
  colors, photos, grays, a logo, sketched art, silhouettes). A big
  picture is traced smaller and the shapes scaled back (`maxSide`).
  `tracedSvg` writes them as SVG. A 1080 x 1350 flat illustration in 6
  colors: 0.14 s.
- **Pencil Sketch** (`retroui/photoartistic`, `pencilSketch`): a photo
  as pencil lines on paper (its edges drawn, its flat parts paper), its
  colors kept as much as asked.
- **Type made shapes** (`retroui/photovector`, `textShapes`): Convert to
  Shape / Create Outlines -- one shape a color, its letters outlines of
  curves fitted within a fifth of a pixel, placed as drawn (on a path,
  warped, vertical); faux bold a stroke.
- **Blends** (`blendShapes`, `colorSteps`): the shapes between two --
  outlines, fills, strokes and their widths in even steps; outlines of
  the same points mixed point by point (their curves kept), others
  walked along at even distances, a hole shrinking away; Smooth Color
  works out the steps the colors need.
- **Drop caps** (`ParaStyle.dropLines`, `dropChars`): the first
  paragraph's first letters as tall as so many lines, from the first
  line's capitals to the last one's baseline, the lines beside them
  standing in -- at the right for Arabic. Not where the text goes on in
  another box.
- **The baseline grid** (`TextData.gridStep`, `gridStart`): Align to
  Baseline Grid puts every line of a text on the next grid line down.
  A book has one (`BookSetup.baseline`, `baselineStart`; `gridLines`,
  `alignToGrid`); Document Setup changing it moves the text on it.
- **Snapping in a book** (`snapLines`): boxes snap to a page's margins,
  its columns' edges and its baseline grid.
- **New drawings and books from templates** (`retroui/layouttemplates`):
  blank presets by kind (icons, logos, web, social, print, illustration;
  books, magazines, brochures, social cards) and ready-made ones --
  `drawingTemplates` (a badge logo, a flat landscape, an app icon, an
  event poster, a business card, a quote post: SVG whose parts open as
  layers) and `bookTemplates` (a novel, an Arabic book, a magazine with
  a band across a spread and text through its pages, infographic cards
  in English and Arabic: each a book with masters and page numbers).
- **Shape and type layers are light** (`retroui/photo`): a new layer's
  pixels are memory the system gives as zeros, and drawing a shape or
  text clears only what is not zero already (`clearSet`) -- so a layer
  takes memory only where it draws. Twenty shapes and ten captions on an
  A4 page at 300 ppi: 700 and 1,030 MB before, 59 and 63 MB now. The
  composite mixes such a layer only in the box it drew
  (`compositeSpans`): 330 ms before, 52 ms now for twenty small shapes;
  the same picture, every way a layer is mixed (modes, opacity, masks,
  clipping, groups, effects, the sampled view; `tests/test_photospeed`).
  A shape or type layer just made is known to be all zeros
  (`addLayer(fresh = true)`, `freshPixels`): its first drawing clears
  nothing and is mixed again only where it drew -- a chart of 45 shape
  and type layers placed on that page in 24 ms instead of 458.
- Books: a new layer goes over the master's layers and the facing
  page's parts, not under them.
- Retro Atelier 5.2.0: Image > Image Trace (presets, a preview that
  follows the settings, the colors, Save as SVG; the shapes in a group,
  the picture hidden under them, one step). Filter > Sketch > Pencil
  Sketch. File > New Drawing (SVG) and File > New Book as today's New
  dialog: tabs by kind, presets, templates with their pictures. Type >
  Convert to Shape (Layer > Rasterize > Type to Shapes; its opacity,
  mode, style and mask kept). Layer > Path Operations > Make Blend
  (between two picked shape layers, or the current one and the shape
  under it; Smooth Color or so many steps; in a group with them).
  Paragraph: drop cap lines and letters; Align to baseline grid (on a
  book's page). Document Setup: the baseline grid. Layout > Baseline
  Grid shows it. Boxes drawn on a page snap to its margins, columns and
  grid. Shortcuts as the usual apps have them: Ctrl+Shift+O Convert to
  Shape, Ctrl+Alt+B Make Blend, Ctrl+7 Create Clipping Mask,
  Ctrl+Shift+P Add Page, Ctrl+Alt+Shift+N Insert Page Number. The new
  words in Arabic.
- Retro Atelier 5.2.0, more: Layout > Export (PDF, JPEG or PNG; all or a
  range; pages or spreads; the PDF's General, Compression, Marks and
  Bleeds, Output and Summary under a preset), Save Book as IDML, Open an
  .idml; Save As .ai (a PDF its drawing program edits) and .idml; Type >
  Insert Table, Table Options (a theme gallery, header, fills, stripes,
  lines, padding, widths), Convert Text to Table and back, Tab from cell
  to cell (a new row after the last); Character: fonts for Arabic and
  Latin; Layout > Insert Chart and Insert Map (a dialog with a preview;
  Edit Chart or Map makes them again); Layer > Fitting (and Frame
  Options); Layer > More Shapes and Shape Options (live); Path Operations
  > Shape Builder and Freeform Gradient; Blend Options' easing; Layout >
  Photo Grid, Resize for (a design at many sizes, each a document),
  Brand Kit (colors, fonts, logo), Recolor Design (eight palettes), Check
  Document; Type > Text Effects (shadow, lift, hollow, outline, neon,
  echo, glow, curve); Vibrance: Temperature and Tint. The command line:
  `--run "Command"`, `--script file.rs`, `--list-commands` -- the same list
  of commands as the menus, Edit > Search and scripts (`app.commands`).
- `tools/benchphoto.nim` times the new work too. On a 12-megapixel
  image, two cores: sixty small shape and type layers take 86 MB (a
  layer of all of it would be 48 MB each) and are mixed in 12.5 ms;
  Image Trace of a 1200 x 900 picture, 0.13 s in 6 colors, 0.18 s in
  16; Pencil Sketch of a layer, 0.33 s; a line of type made shapes,
  0.5 ms; a blend of 64 steps, 0.2 ms.

## 0.55.0

Objects across the spine of a book, and Retro Photo's new name.

- **Objects across the spine** (`retroui/photobook`): type, a shape or a
  placed picture (a Smart Object) of a page that reaches past the spine
  goes on, on the facing page -- as one object does on a spread.
  `syncSpread(i)` keeps the two pages one spread: the object's other
  part is made on the facing page (a copy the book keeps there, locked,
  under that page's own layers: `Layer.fromSpan`), and made again when
  the object moves or changes; an object moved wholly past the spine is
  the facing page's own from then on. Each page, and each page of the
  PDF, has its half; a text box across the spine has the same lines on
  both. `fullBox(d, L)` (`retroui/photo`): where all of a layer's object
  is, past the image's edges too. A layer of pixels has nothing past its
  page's edge: place the picture (File > Place) to have it across.
  `bookSmartFilter`: how a placed picture's Smart Filters are done there.
- **Lists** (`retroui/textengine`): text in a box as a list
  (`ParaStyle.list`): a mark before every paragraph that says something,
  its lines standing in from it, at the right for right-to-left text.
  Bullets of any letters the font has (`listMark`: "•", "–", "▪", "◆",
  "★", "✓"), or numbers in any `NumberStyle` (digits, Arabic-Indic,
  Persian, Roman, letters, abjad: `listNumbers`, `listStart`,
  `listSuffix`), in a color of their own (`listColor`), kept with the
  text, in columns and round holes, in the PDF. `NumberStyle` and
  `formatNumber` are the type engine's now (`retroui/photobook` still
  gives them).
- **A text that ignores Text Wrap** (`Layer.ignoreWrap`): a caption on a
  picture, a pull quote on its panel.
- Fixed: a text of no spans in a box (a box that takes what did not fit
  another, when all of it fit) stopped the type engine.
- **Retro Photo is Retro Atelier** (5.1.0): photo, drawing and layout in
  one. The app's name, its window, its package's label and its files'
  names (`RetroAtelier.apk`, `RetroAtelier.exe`) change; its package id
  (`org.retro.photo`: it installs over Retro Photo), its settings'
  folder, its documents (.rpd, .rpb) and the kit's modules
  (`retroui/photo...`) do not.
- Retro Atelier: Paragraph > List (None, Bullets, Numbers; the mark, the
  numbers' style, the first number, what follows it, the marks in the
  foreground color); Layout > Text Wrap > This text ignores Text Wrap.
- Retro Atelier: the spread is kept as you work (the part on the facing
  page appears when the mouse is let go; the status bar says when an
  object became the facing page's); the facing page beside the canvas
  is drawn sharper; a click on a part or on a master's layer says where
  it is from.
- `examples/book.nim`: a band across a spread.
- **Nim 2.4** builds the apps: it refuses a loop variable kept by a
  nested proc, which Nim 2.2 allowed (Retro Atelier's web build stopped
  at it; Retro Board had five). Each such loop has a copy of its own
  now. `tools/lentfix.py` finds and fixes them: only a real build says
  so, not `nim check`. Every example, tool and test is built to C with
  Nim 2.4.2 as well as 2.2.6.

## 0.54.0

Layout: books and magazines in Retro Photo, with the engine for them in
the kit -- pages, facing pages bound on either side, master pages, page
numbers, text that goes on from page to page and keeps out of pictures.
Arabic set finer. And on a phone, the system's own file picker.

- **Books** (`retroui/photobook`, new): a `Book` is its pages, each a
  `Doc` of the image editor's engine, and what makes them a book.
  - Pages added, taken out, moved, copied (`insertPage`, `deletePage`,
    `movePage`, `duplicatePage`); single or **facing** (`sideOf`,
    `partner`, `spreadOf`), bound on the left or, for Arabic and Hebrew,
    on the right (`bindRight`: the first page is a left page, a spread
    reads from the right). Margins, inside and outside swapping on facing
    pages (`marginBox`, `columnBoxes`); `bookSetup` from millimeters,
    `BookPapers`.
  - **Master pages** (`addMaster`, `masterDoc`, `setMaster`): what is on
    a master is on every page that has it, locked, under the page's own;
    a left and a right one for facing pages; change the master and the
    pages follow when they are next turned to.
  - **Page numbers**: `<#>` in any text is the page's number, `<##>` the
    number of pages (`Doc.pageLabel`, `pageTotal`; shown as written while
    typed: `Doc.rawText`). From a first number, started again at a page
    (`restart`), as digits, Arabic-Indic or Persian digits, Roman
    numerals, letters or abjad (`formatNumber`, `label`).
  - **Text from page to page**: `flowOnto` makes a box on another page
    that takes what does not fit a box; `autoflow` adds pages until a
    long text is all set; `reflow` sets it again through the book;
    `unlinkPages`.
  - Only the pages looked at are in memory; the others are parked as
    files (`park`), so a book may be long. `thumb`, `pagePicture`,
    `spreadPicture` for pictures of pages.
  - One file (".rpb", `saveBook`, `loadBook`: a zip of the pages as
    ".rpd" documents; a damaged one is refused) and a PDF of all pages,
    type as type (`saveBookPdf`; `newPressPdf` in `retroui/photopdf` for
    documents made a PDF one after another).
- **Text Wrap** (`retroui/textengine`, `retroui/photo`): text in a box
  keeps out of what is in its way. `TextData.holes` (rectangles its
  lines keep out of): a line beside a hole goes on at its other side on
  the same baseline, a word is not broken to fit beside one, columns keep
  out too. A layer has `wrap` (round its box, round its shape row by row,
  or jumped over), `wrapSide` (both sides, its left, its right, the side
  with more room) and `wrapGap`; `wrapHoles`, `rewrap` (after a step, an
  undo). A layer at Opacity 0 still wraps: a shape drawn with the Pen is
  a wrap of any outline.
- **Arabic set finer** (`retroui/textengine`), after what Tasmeem gave
  InDesign: the room between words (`CharStyle.wordSpace`); the tashkeel
  in a color of its own, raised or lowered, or left out (`markColor`,
  `markRaise`, `noMarks`); and `alternatesFor(word, style)`: the shapes a
  font has for a word -- its stylistic sets, swashes, the other forms of
  a letter and of its joins -- each to turn on. (Kashida lengths, digits
  and OpenType features were there.)
- **The system's own file picker on Android and iOS**
  (`retroui/systemfiles`, new): after `systemFiles(true)` the kit's
  `fileDialog` and `filePicker` show the phone's picker to open a file
  and to name one to save -- the storage, an SD card, Drive, any app
  that offers its files -- and an app's code stays as it is. The
  document picked is given as a copy in the app's cache; what the app
  writes there is written back into the document by itself (Android: a
  later Save goes to the same document without asking; iOS: Files asks
  where). No access to the storage is asked for. Nothing changes on a
  desktop, in a web page (the browser's chooser was there) or for an app
  that does not ask for it.
- **Retro Photo 5.0.0**
  - **File > New Book**, the **Layout** menu and the **Pages** panel: a
    book in one window, its pages turned (Shift+Page Down and Up, a click
    on a page in the panel or on the facing page beside the canvas),
    added, copied, moved, taken out; Document Setup; masters worked on
    like pages; Insert Page Number; Start Page Numbers Again Here; Flow
    Onto the Next Page and Autoflow Through New Pages; the margins and
    columns drawn over the page. Save writes the book (".rpb"), Export
    Book as PDF all its pages; File > Open opens one.
  - **Layout > Text Wrap** for any layer.
  - **Window > Workspace: Photo, Drawing, Layout**: the panels and the
    toolbar set out for the work (the tools not needed are under "...").
  - **The Move tool dragged from where nothing is** draws a box: the
    layers it touches are picked, to move, align and group together
    (Shift: with those picked before).
  - **Character**: Word space, Tashkeel (as the letters, in the
    foreground color, hidden; raised). **Type > Word Shapes**: the font's
    other shapes of the word selected, each drawn, a click to have it.
  - On Android and iOS, Open and Save As are the system's picker.
  - The caret of text beside a wrapped picture is where the letters are.

## 0.53.0

SVG, the rest of it: filters, patterns, masks, blending, every way of
placing type -- read, drawn, made layers, written back; and what an SVG
has no word for kept in it for Retro Photo. A window that never waits for
a disk, and says where it waited when it does.

- **The window never asks a disk anything itself** (Retro Files stuck in
  some folders on Windows, and on Exit). The file widgets asked the disk
  on the window's own thread, again and again: every drive letter probed
  every five seconds, the free space every three, the folder's date every
  second and a half, each folder of the tree looked into, the start of a
  text and a picture's size read for the details pane. A disk that is
  slow to answer -- a mapped network drive that is not connected, a cloud
  folder, a card being read -- held the window for as long as it took,
  Exit with it. Now:
  - `later(what, path)` (`retroui/background`): what the file system says
    -- has a folder folders, which, a disk's free space, a folder's date,
    is a path there, the start of a file, a picture's size (`AskKind`) --
    answered at once with what is known and asked on a thread; a frame is
    drawn when the answer comes. `askNow` for what the user asked for (a
    folder to go to): waited for a second and a half at most. `tellLater`,
    `forgetLater`.
  - Folders are listed and questions answered on threads of their own
    (two; more, up to eight, when those are held up), not on the ones
    that decode pictures: a folder shows while thumbnails are still being
    made, and a question no disk answers holds up nothing else.
  - `folderTree`, `driveBar`, `placesView`, `pathBar`, `filePreview`,
    `diskSpaceCached` and the folder model (`fileList`, `filePicker`) ask
    so. On Windows the drives are those Windows lists
    (`GetLogicalDrives`): none is probed.
  - **Cloud files that are not on the disk** (OneDrive's Files On-Demand)
    are known (`FileItem.offline`, `offlineFile`): no thumbnail, no
    preview fetches one; opened, it goes to the system, which fetches it
    and opens its program. A Windows folder is listed without opening
    each file (`GetFileAttributesEx`): faster, and nothing is fetched.
  - Retro Files goes to a folder, and opens its saved tabs at the start,
    without waiting on a disk longer than a second and a half.
- **A window that does not answer says where it waited** (Windows,
  `retroui/hangwatch`, started with every app): when the window has not
  taken its messages for five seconds, the procs its thread is in go to
  the fault log -- by name: `nimble exe` puts the table of the program's
  procs at its end (tools/winsym.py) -- and the next start's "Report a
  Problem" box shows them, to copy or send. A program still there thirty
  seconds after its window closed is ended.

- **Drawn as other programs draw it.** `rasterizeSvg` is compared with
  resvg on 53 new drawings (tests/data/svg/fx-*.svg: each with a .png of
  it as resvg draws it), beside the 12 icons and flags it was compared on.
  - **Filters**: every step of them -- feGaussianBlur, feOffset, feFlood,
    feComposite (arithmetic too), feMerge, feBlend, feColorMatrix,
    feComponentTransfer, feDropShadow, feMorphology, feTile, feImage (a
    picture, or something else in the drawing), feConvolveMatrix,
    feTurbulence (the specification's own noise, stitched too),
    feDisplacementMap, feDiffuseLighting and feSpecularLighting (a far
    light, a point of light, a spot) -- in linear light as a filter is
    unless it says sRGB (`color-interpolation-filters`, on the filter or a
    step), each step in its own rectangle (x, y, width, height), a filter
    that goes on from another (href); CSS's `blur()` and `drop-shadow()`.
    A blur is the specification's three box blurs, or the bell itself when
    it is small.
  - **Patterns** (units, patternTransform, viewBox, href; a pattern in a
    pattern), as a fill or a line; a turned one drawn between its tile's
    pixels.
  - **Blending modes** (`mix-blend-mode`, feBlend): the sixteen, hue,
    saturation, color and luminosity among them.
  - **Type**: a letter where the file puts it -- x, y, dx, dy and rotate
    as lists, on the text or its tspans; `textLength`; `word-spacing`; an
    outline (stroke) over its fill, or alone (fill: none); a gradient or a
    pattern as its fill; `direction: rtl`; `writing-mode` running down,
    the letters on their side about the middle of their height;
    `font-variant: small-caps`, `text-transform`. Text is set on any
    thread now (a thread other than the first has the kit's three fonts):
    **an SVG's thumbnail in Retro Files has its text**.
  - Pictures that are SVGs themselves; `display: none` and `visibility:
    hidden`.
- **Retro Photo 4.12.0: an SVG opens as it looks, and as layers.**
  - A filter that is a plain drop shadow (feDropShadow, or the blur,
    offset, flood and merge drawing programs write for one) is the layer's
    **Drop Shadow**; any other filter makes its layer pixels, drawn as the
    filter draws it. A pattern is a **pattern fill** (a turned one on a
    tile the size of its shape). A mask or a clip path is the **layer's
    mask**. A blending mode is the layer's. A group with a name, or of
    several things under one opacity, mask or mode, is a **group** with
    them. What is hidden is a layer that is off.
  - Type: an outline is the layer's **Stroke**, outlined alone it is the
    Stroke with Fill at 0; a gradient is a **Gradient Overlay**; letters
    with places of their own are one text spaced to fit; a turned letter
    is a text of its own; running down is vertical type.
  - **File > Save** writes all of it back: masks and clipping masks as
    masks, Drop Shadow and Outer Glow as a filter, a type layer's Stroke
    and Gradient Overlay as its stroke and fill, pattern fills as
    patterns, layers that are off as hidden. **What an SVG has no word
    for is kept in it for Retro Photo** -- every layer effect (Bevel and
    Emboss, Inner Shadow, Satin...) with the layer's Fill, the blending
    modes CSS has no name for, adjustment layers -- in attributes of its
    own (`data-retro-fx`, `data-retro-mode`, `data-retro-adjust`): Retro
    Photo opens them again as they were; other programs do not show them,
    and the status bar says which those are (`svgOwn`).
  - **File > Export > SVG, Type as Outlines**: the letters as paths, for
    where the fonts are not (`svgOf(outlines = true)`).
  - `retroui/svgimport`: `SvgDoc.patterns`, `filters`, `groups` (their
    opacity, mask, filter, blending, name); `SvgFilterPrim`; `SvgText`'s
    `places`, `hollow`, `stroke`, `fitChars`, `vertical`, `rtl`;
    `svgShadow`, `svgRaster`, `svgMask`; `parseSvg(data, base, hidden =
    true)` and `placeSvg(..., hidden = true)` keep what is not shown.
    `retroui/photosvg`: `svgOwn`. `retroui/textengine`: `typeWorker()`.
- **Retro Files 3.6.0**: it no longer waits on a disk (above); cloud
  files that are not on the disk are left there until they are opened;
  an SVG's thumbnail and preview show its text, patterns and filters. A
  device or a pipe (`/dev/...`, a FIFO) is said to be one and is not
  opened: reading it would never end (`FileItem.special`, `specialFile`).
- **The nightly soak** (0.51.0's failed for three apps): Retro Task
  Manager no longer ends or reprioritizes a process under random input
  (it ended the soak's own shell); Retro Files does not read devices and
  pipes; Retro Podcast keeps eight shows at most under random input.

## 0.52.0

A look of your own, by the controls' options; ten colour schemes for
phones; SVG as a format of Retro Photo, read and written.

- **Controls that take a look** (docs/customizing.md, new: changing a
  control by its options, putting controls together, drawing one, changing
  the kit):
  - `button(..., accent = true)`: the button that matters, in the scheme's
    accent (`Theme.accent`, `accentText`; the highlight's where a scheme
    names none; `accentColor()`, `accentInk()`, `accentTheme()`).
  - A text style and a height: `button(..., style = style(bold = true,
    size = 1.3), h = 42)`, and `h`, `style` on `edit`, `spin`, `intEdit`
    and `numberEdit` -- large digits in a tall box, the spin's arrows
    grown with it. `labelWidth(label, st)` and `drawLabel(x, y, label, c,
    st)` measure and draw a label with its underlined letter at any size.
  - `withTheme(t): ...` draws a part in another scheme's colours;
    `withTextStyle(st): ...` sets the text of everything drawn in it
    (styles multiply; both put back what was, after an error too).
  - `group "Title", glCaption: ...`: a raised panel under a title strip in
    the highlight's colour (`GroupLook`; `groupLook = glCaption` for every
    group and card; `beginGroup(title, look)`, `raisedPanel`,
    `captionStrip`).
  - `radio(label, v, value, boxed = true)`: the option in a box that takes
    the press anywhere, tinted when it is the one chosen.
  - `gauge(title, value, lo, hi, bands)`: a dial in bands of your own
    (`Band`: where it ends, its name, its colour, its share of the dial),
    the number in a style of your own; `rangeBar(bands, value, lo)`: the
    bands as a bar of cells, a marker over the value's; `bandOf`.
  - **State colours in every scheme**: `goodColor()`, `warnColor()`,
    `badColor()`, `infoColor()` and `goodBack()`... behind text
    (`Theme.good`... where a scheme names its own). `banner`, `usageBar`,
    the gauge's bands and the range bar are drawn in them, so they follow
    Dark and the rest.
  - The 3.1 title bar: `app(..., captionIcon = true, captionAlign = caLeft,
    captionStyle = style(bold = true, serif = true, size = 1.35))` -- the
    app's icon in it, the title large at its left; the bar as tall as its
    title.
  - `pill(text, colour, glyph)`: a tag with an icon; it follows
    `withTextStyle`. `nfCalculator` in the icon font.
- **The tool bar**: `toolSeparator(line = true)` is an etched line between
  groups (plain: the gap it was), `toolSpace(20)` room of your own, and
  `toolSpace()` all the room the bar has left: what follows it is at the
  bar's right end (a Help button, a search box). Too narrow a bar puts
  them in its "more" menu as before.
- **Ten colour schemes for a phone's screen**, from white to dark, in
  `builtinThemes` (28 now) and so in `appearanceSettings` and every app's
  theme menu: Notes (a notepad's cream paper, an amber marker), Snow,
  Mint, Sky, Blossom, Lavender, Sunset, and the dark Graphite, Dusk and
  Night Notes. Every scheme's text is tested readable (4.5 to 1) on its
  window, fields, buttons, highlight and accent button.
- **BMI Studio** (`examples/bmi.nim`, `nimble bmi`, `RETRO_APP=bmi nimble
  appapk`): a body mass index calculator whose window has a look of its
  own -- the title bar with its icon, panels with title strips, options in
  boxes, large digits, the navy accent button, a dial in four bands, the
  classes as a range bar -- made of the kit's controls by their options,
  in its own colours or any of the kit's schemes (View > Colours). The
  worked example of docs/customizing.md.
- **Retro Photo 4.11.0: SVG, read and written.**
  - An .svg opens as layers: its shapes as shape layers (as before), **its
    text as type that can be typed in** -- font family (the one there is,
    else FreeSans, FreeSerif or FreeMono by its kind), size, bold and
    italic, colour, letter spacing, underline, each run in its own look;
    lines one under another as one text with its leading; text-anchor;
    turned text and `textPath` as text on a path -- **its pictures as
    layers of pixels** (PNG, JPEG, WebP in the file, or a file beside it),
    and **its named groups as groups** (a `<g>` with a `data-name` or an
    `inkscape:label`). A drawing opens at its own size (an icon, 1024
    pixels across, as before).
  - **File > New SVG Drawing** starts one; **File > Save** writes an SVG
    back (File > Save As has .svg): shapes as paths (a stroke inside or
    outside its outline kept as one), type as text with a tspan a run, text
    on a path as a `textPath`, groups as `<g>`, layers under their names,
    opacity and the blending modes CSS has, a one-colour Background as a
    rectangle. What an SVG does not hold -- adjustment layers, layer
    effects, masks on shapes and type, clipping masks -- is said in the
    status bar (`svgLosses`). What is written opens again as the same
    layers.
  - For a picture or for print: File > Export As (PNG, JPEG, WebP...),
    File > Save as PDF (the shapes vectors, the type type) and File > Print,
    as for any document.
  - `retroui/svgimport`: `parseSvg(data, base)` gives `texts`, `images` and
    `groupNames` beside the items; `svgPieces` (shapes, texts and pictures
    in their order), `svgTextData`, `svgFont`, `drawImageInto`;
    `rasterizeSvg` draws pictures, and text on the thread that draws (a
    thumbnail decoded on a worker has an SVG's shapes and pictures, not its
    text). `retroui/photosvg`: `svgLosses`.
- **0.50.0's CI** (fixed in 0.51.0, which this release carries): the test
  APK is in the commit, retroapk compiles as a 32-bit program.

## 0.51.0

- **The focus ring of today's Windows, in 3.1's colours**: while the
  keyboard moves about (Tab, Shift+Tab, F6, the arrows) the control with
  the focus wears an outline two pixels wide in the scheme's highlight
  colour -- navy in the classic one -- with 3.1's dotted rectangle still
  inside it. A click takes the focus without a ring, and any press of the
  mouse takes the ring away; an arrow pressed after it (a list clicked,
  then walked) brings it back; the arrows in a text box move its caret
  and bring none, nor do those in an open menu. It is drawn once, at the
  frame's end, round whatever control has the focus -- buttons, text
  boxes, lists, check boxes, radios, sliders, spin boxes, tabs, the grid,
  an app's own (`tabStop`, `focusAt`) -- clipped as the control is, and on
  the control's own edge where a panel would cut it off. Not in a window
  that is not the active one. `focusRing = false` keeps 3.1's focus alone;
  `ui.focusCues` says whether the keyboard is moving about. A list, a grid
  or a text area with a scroll bar has it round the whole of it
  (`focusFrame`).
- **0.50.0's CI, fixed**: the APK the new tests read (`tests/data/apk/notes.apk`)
  was not in the commit -- `.gitignore` leaves every `*.apk` out -- so
  `test_apkinfo` and `test_filesapp` failed on Linux, Windows, macOS and
  as 32-bit programs; it is in now (`!tests/data/apk/*.apk`). `retroapk`
  did not compile where an `int` has 32 bits: the widget's colours
  (#FFDFDFDF) do not fit one (`colorAttr`). A release is checked from a
  clean clone from now on (AGENTS.md).

## 0.50.0

Android, all the way: apps on the home screen (widgets) and in the quick
settings, in the other apps' share sheets, with buttons on their
notifications; a camera that stands up and takes full-size photos with
the zoom, the flash and the focus; Retro Files opening and installing
APKs and much more inside; Retro Photo laid out for a phone.

- **Retro Files 3.5.0 opens much more inside**: an app's package (.apk)
  shows its icon, name, version, package, the Android versions it runs on,
  its permissions, activities and services -- and on Android **Install**
  hands it to the system's installer (the first time Android asks to allow
  it: its setting opens); tar archives (.tar, .tar.gz, .tgz) open as zip
  files do and Extract all; web pages, fonts (a sample sheet), 3D models
  (glTF, GLB, OBJ, STL), spreadsheets (.xlsx, .csv, .tsv, a sheet at a
  time) and mail (.eml: its header, text and attachments) open in the
  viewer. **One details pane** (Alt+P) in place of the preview pane and
  View as Web Page, which showed the same thing twice. Files shared from
  another app wait in a bar until **Save here** copies them into the
  folder open.
- **`retroui/apkinfo`**: `readApk(path)` reads an APK without installing it
  -- its binary manifest and resource table, the label in the user's
  language, the densest icon (an adaptive one's foreground) -- every read
  bounds-checked, no sum of sizes past a 32-bit int (`tests/test_apkinfo.nim`:
  an APK made by aapt2, and 3,000 damaged copies of it, as a 32-bit program
  too). **`retroui/tar`**: ustar, GNU long names and pax
  headers, gzip members; `jkUnzip` extracts them, links left out.
- **Home-screen widgets** (`retroapk --widget`, `homeWidget(title, text,
  buttons)`): the app's icon, a title, a line or two and two buttons, in
  3.1's colours, kept while the app is closed; a button's press comes as
  `notificationActions()` with the tag "widget". retroapk writes the
  layout, the ids and the widget's info into resources.arsc and, for
  Google Play, into resources.pb (checked with aapt2 both ways). **Retro
  DNS 1.3** turns the VPN on and off from it, **Retro Podcast 1.2.0**
  plays, pauses and skips ahead.
- **Retro DNS 1.3: a tile in the quick settings** that turns the VPN on
  and off with the server last used, in the VPN's own process (the app
  opens when Android's consent is still to give), and **a graph** of each
  server's speed over its last 30 tests, and of the lookups while the VPN
  is on.
- **Notifications with buttons**: `notify(..., actions = ["Mark as
  read"])` (Android: up to three) and `notificationActions()` for the
  presses; Retro Mail 1.1.6 marks the new mail read from its notification.
- **In the other apps' share sheets**: Retro Files (anything), Retro Photo
  (pictures: "Edit in Retro Photo"), Retro Board 1.5.1 (a text comes as a
  note, a picture as a picture) and Notepad (text: a new document, or at
  the caret).
- **The camera on Android** stands up as the phone is held (the
  pictures came as the sensor lies, on their side in portrait); a photo is
  a JPEG at the sensor's whole size; two fingers on `cameraView` zoom and
  a tap focuses there; `cameraCaps`, `cameraZoom` (under 1: the wide lens
  on Android 11+), `cameraFlash` (off, auto, on, the torch),
  `cameraFocus`, `cameraExposure`; `cameras()` names each lens with its
  focal length. Retro Gallery's camera card has them.
- **Retro Photo 4.10.0 on a phone held upright**: the picture fills the
  screen between a bar (the menus behind one button, Undo, Redo, Open,
  Save, the pictures open) and the tools in rows at the bottom (held, a
  group's others); the panels slide up under the picture; two fingers zoom
  and move it (`photoView`); the phone may turn (a tablet, or the phone
  turned, keeps the workspace).
- **The menu bar goes onto a second row** when its menus do not fit the
  window's width (they ran off its edge on a phone).
- **A web page at rest costs a frame a second**, not four (`webView` with
  the system's engine: four a second for ten seconds after the page last
  changed, then one): Retro Navigator 0.5.1. Under the soak's random input
  Navigator keeps eight tabs at most and Retro Board starts a new board
  past 400 shapes, and both are soaked every night again, ten apps in all.
  Navigator is soaked on the kit's engine (it follows `RETRO_WEB=kit` now):
  on WebKitGTK its memory grows by some 20 MB a minute under random input,
  the same with the GPU's compositing off, and levels off at 90 MB on the
  kit's. A page closed on WebKitGTK no longer keeps its script and its
  content manager (each was held once more than WebKit needs).
- **Firebase Test Lab, step by step** (BUILDING.md): the project, the
  service account and its role, the secret and the variable the real
  phones' workflow needs -- and that Google ends Test Lab in September 2027.
- **Tests**: `test_apkinfo`; `test_apk` builds the widget's resources both
  ways and has aapt2 read them; `test_filesapp` opens each new kind of
  file in its viewer (an APK, a tar.gz extracted, a page, a font, a model,
  a CSV, an .xlsx, a message); the Android script shares text only with
  apps that take it.

## 0.49.0

Faster and steadier: the tests as many at once as there are cores (a
flaky one named), apps soaked under random input every night (the soaks
found a fault each in Retro Files and Retro Board), the fonts 12 %
smaller, Retro Board moving zoomed in on thousands of notes, and JSON
from outside that never stops a program.

- **Retro Board 1.5.0 zoomed in on thousands of readable shapes**: making their
  drawings takes 8 ms of a frame at most (`startDrawing`, `drawingFor`,
  `behind`); the rest are drawn in brief for a frame or two and made in the
  next ones -- 972 notes in view: the first frame in 28 ms, not 173, all of
  them drawn in full by the 8th frame. A shape's brief drawing goes once its
  full one is made (both kept could pass `drawingBudget` and be made again
  each frame); a note's brief drawing no longer measures its words. Next
  step (Ctrl+Right, Ctrl+Down) pressed while a text left empty was typed in
  no longer stops the app (the soak found it).
- **The fonts 12 % smaller, packed with LZMA** (`retroui/lzma`, the kit's
  own decoder from the LZMA specification; `tools/packlzma.py`): every app
  118 KB smaller (Hello 2.23 MB -> 2.11 MB). The faces every program
  unpacks as it starts (the UI's text, its bold, the icons) stay zlib,
  five times as fast to unpack, and so do Retro Board's handwriting fonts:
  the apps start as fast as before, Retro Board 10 ms later (its Text
  panel draws the serif and mono faces at once: `useHandFonts` has them
  unpacked on a thread as the window opens). Packed files of either kind are read.
- **Retro Files 3.4.1: the folder tree no longer stops the app** -- a
  folder opened or closed below another while the tree was drawn moved
  the lists the tree keeps, and the folder above went on reading its list
  where it no longer was ("the length of the seq changed while iterating
  over it"). The soak found it, in its first six minutes of random input.
- **JSON from outside never stops a program**: a list or an object read
  from a server or a file (a podcast's chapters -- Retro Podcast 1.1.1 --
  the photo and icon services, GeoJSON, brush presets, saved settings)
  that is missing or of another kind is skipped -- Nim's json stopped the
  program with a nil read or a failed assertion (libFuzzer found it in the
  chapters reader in its first minute).
- **Fuzzed every night**: LZMA, podcast feeds, chapters, transcripts and
  board files (drawn too) join the libFuzzer targets, with seeds.
- **The CI**: Retro Files' test of jobs that wait starts from no job and
  copies files of its own (random input before it could leave a job asking
  "replace?", or move the files it copied) -- it failed 0.48.0's CI and
  its 32-bit run.
- **The tests, as many at once as there are cores** (`sh tests/runall.sh`,
  what `nimble test` runs now but on Windows): each in a temporary folder
  of its own, a log each in `build/tests`, the slowest named; one that
  fails among the others runs again alone, and is named "flaky" when it
  passes then (a warning on GitHub, not a red run). `RETRO_REPEAT=5`: every
  test five times over, to find the flaky ones. The CI keeps the C
  compiler's work between runs (ccache: four fifths of a test's build;
  87 % of it found again after this release's changes). The 152 tests on
  two cores: 34 minutes, where the CI took 45 one at a time on four.
- **A flaky test**: `test_drawalloc` failed one time in six with other
  tests running (0.48.0's too): one allocation in sixty frames, from a
  thread of the kit. It measures up to three times now.
- **The faces unpacked under one lock on every thread**: a worker thread
  asking for a face's bytes and the window's thread loading it could
  unpack it at the same moment.
- **Nightly**: the tests three times over (a flaky one fails the night),
  eight apps soaked for an hour each (`tools/soak.sh`: the kit's random
  input, `RETRO_SMOKE_STAY=1` so an Exit clicked does not end it, the
  memory sampled -- one that keeps growing once warm, or faults, fails),
  and the sanitizers' run four tests at once.
- **The smoke run opens no other program** (`RETRO_SMOKE`: `openUrl` and
  `openFile` say false): its clicks opened the files and links they
  reached in the system's programs, a word processor among them, and an
  hour's soak left 5 GB of them running after the apps had ended.
- **`RETRO_DEVICE_MB=2048`**: the device taken to have 2 GB, the program
  alone on it (`retroui/memwatch`): the caches' budgets and the memory
  pressure as on a small phone, on any computer. The soak runs so.
- **Android's emulator**: the 3D view on Android's GPU against the CPU
  (`tests/gpu3d/gpu3dcheck.nim` as an APK, its results fetched like the
  live check's), Retro Podcast and Grow driven too, and a link shared
  with an app in the share sheet, running and stopped; the desktop tour
  drives Podcast and Grow too.

## 0.48.0

Sixteen tutorials, step by step with pictures; Grow, a phone app made with
the kit alone, and what it had to build itself now in the kit; Retro
Navigator 0.5.0, Retro Board with thousands of shapes, Retro Podcast's
sounds on Android; the 3D view on the GPU without materials.

- **Tutorials** (`tutorials/`): sixteen lessons, step by step, each step a
  whole program with a picture of what it draws -- easy (hello, a to-do
  list, a tip calculator, Notepad), intermediate (contacts from a type, a
  news reader on a worker, a dashboard, other languages), mobile (phone
  layouts, Android and iOS), the web, and advanced (your own control,
  your own loop and threads, the system's APIs, testing, shipping).
  `nimble tutorials` makes the pictures again from the steps and builds
  every step for every system; CI checks each lesson shows its steps' code.
- **`spring()` in a column**: what follows it goes to the bottom of the
  room there is -- a button at a page's foot -- in the window, a pane, a
  `col` or a group (it did nothing outside a row).
- **`animated(..., start = x)`**: the first time, the value glides from
  `start` to its target -- a score counting up as its page opens (it was
  the target at once).
- **Grow** (`examples/grow.nim`), a savings goal planner for phones: the
  plan, then its result -- the total counted up, a ring, a 3D bar for each
  year rising one after another, a gold coin over the last; tap a bar,
  turn them with a finger, share the plan. Made with the kit alone; what
  it had to build itself is in the kit now:
- **`easedSince(start, ms, delay)`** and **`easeOut(t)`**: a page's own
  timeline, things that follow one another each with its delay (a bar a
  year), frames asked for while it runs; at once when the user asked for
  less movement.
- **`material3(name, color, metallic, roughness, glow)`**: a 3D material
  of one color, in a line.
- **The 3D view on the GPU without materials**: a scene of plain meshes
  (3D bar charts, shapes of one color, a color a triangle) is drawn by the
  GPU where frames are, shaded as the CPU shades it, with its outlines;
  before, only scenes with materials were.
- **Retro Board with thousands of shapes**: a shape too small to read at
  the zoom (`briefAt`: letters under 6 pixels) is drawn in brief -- its
  box, fill and colors, its words as bars (`drawingOf(s, brief = true)`,
  `renderBitmap(..., brief = true)`) -- so 5,000 shapes zoomed out take 9 ms
  a frame instead of 1.2 s; the drawings kept past `drawingBudget` lose the
  half asked for longest ago instead of all (they were all made again each
  frame). Presenting the frames as slides (F5), and pictures dropped on the
  board.
- **The simple charts' height scales**: `barChart`, `lineChart` and
  `pieChart` are 170 design pixels high when `h` is not given (they were
  170 screen pixels: half as high at 200 %).
- **Android's sounds say why they do not play**: when the system's player
  cannot play an `audioView`'s sound (the network, the server, a kind of
  sound Android does not play), the error is the `VideoEvent`'s `error`
  and is shown under the player, Play tries again from where it was, and a
  web address it is still getting reads "Loading..." instead of 0:00 / 0:00.
  Before, the player kept its pause button and never started.
- **Plain http on Android and iOS**: `retroapk --cleartext` and
  `retroios --cleartext` let the app use `http://` addresses, which
  Android 9 and later and iOS refuse by default. Without it, the kit's
  downloads, web requests and Android's sound player ask for the https
  address instead of an http one, also when a redirect goes to http.
- **Shared in** (`sharedIn()` in `retroui/system`, `retroapk
  --share-target:TYPES`): an Android app in the other apps' share sheets
  for the kinds it names; a text, a link or files shared to it come to
  `sharedIn()` (the files copied into its cache).
- **Retro Podcast 1.1.0**: made with `--cleartext` (many feeds still send
  their episodes from http addresses); a sound that cannot be played says
  why in the status line; a link shared to it from another app (a
  browser's Share) is followed.
- **Retro Navigator 0.5.0**: private tabs (New Private Tab, Ctrl+Shift+N:
  kept out of the history, the session and the closed tabs); History
  (Ctrl+H: find, go to, remove, clear), Downloads (Ctrl+J: open, show in
  the folder, clear the finished) and Reader (Ctrl+Alt+R: the page's
  article alone); made with `--cleartext`, so pages on plain http open in
  its Android app; no letter underlined twice.
- **Retro Files 3.4.0**: a copy, move or trash asked for while another
  runs waits for it and starts after (it was refused).
- **Retro DNS 1.2**, **Retro Podcast**: no letter underlined twice (two
  controls answered one Alt key).
- **`chips` as tall as a finger** on a touch screen (they were 26 design
  pixels: under the kit's own finger sizes).
- **The tour** (`tests/drive/tour.nim`): an editable drop-down (a text box
  with a list: a browser's Location box) is opened with Alt+Down -- Enter
  takes what was typed, as on Windows -- and the on-screen keyboard check
  taps a text box that takes the focus, not one under a dialog.
- **The apps measured** (`tools/appbench.sh`, docs/benchmarks.md): each
  app's size, first frame, memory at rest and at most, and the processor
  at rest, under the kit's smoke run.
- **The CI**: the live check in Android's emulator is started by its
  launcher activity and waited for, as the apps are, and once more when no
  results come, with what the system says of the app printed (the monkey's
  one event stopped the emulator's system UI now and then: no pictures, no
  results). Retro Mail's search box under its account wizard is no longer
  a finding of the tour. `writecheck` reads the tutorials too, and none of
  a build's own files.

## 0.47.0

What most apps build for themselves is in the kit now -- work on worker
threads, undo, pages, forms from your types, translations, a code editor,
the system's tray -- and Retro Podcast, a podcast player for every system
and the web, is built from them.

- **Work off the screen's thread** (`retroui/jobs`): `job(proc (c: JobCtl): T)`
  runs on a worker and returns a `Job` at once; the frames read its
  `progress`, its `value` once `done`, its `error` when it `failed`, and
  can `cancel` it; `onDone` runs on the screen's thread. `fetch(url)` is a
  web request as a job. The kit draws a frame when one ends; in a web page
  (no threads) a job runs between frames.
- **Undo** (`UndoStack`): `record` keeps a value before and after a change,
  `did` takes the procs that undo and redo one; typing in a row is one
  step (`merge`); `undoMenuItems` names what Undo takes back ("Undo
  Typing"), `undoKeys` reads Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z; `changed`,
  `markClean` and `revision` for work not saved.
- **Pages** (`pageView`, `pageHeader`, `PageStack`): pages over pages, as
  phones go through an app, sliding in; Back is the header's button, Esc,
  Alt+Left and the phone's. `listDetail` puts a list beside the details of
  what is picked, and one over the other on a phone.
- **Forms and grids from your types** (`formOf`, `gridOf`): a field for
  each field of an object -- text, numbers, a bool, an enum's values, a
  date, a color -- captioned from its name, the rules in pragmas
  (`caption`, `help`, `required`, `limits`, `maxLen`, `multiline`,
  `decimals`, `readonly`, `noForm`), what breaks one said under the field;
  `formValid`, `formErrors`. `gridOf` shows a seq of them, sorted by a
  header's click.
- **`animated(target, ms)`:** a number that glides to where it is asked to
  be, a frame at a time; at once when the user asked for less movement.
- **Translations:** `retrokit strings app.nim --lang:ar` writes every text
  the app shows (labels, buttons, menus, titles, `tr`, `trn`) into
  app-ar.txt for a translator, and keeps the translations when run again;
  `loadUiStrings` reads it for `setUiLanguage`. `trn(n, "{n} file", "{n}
  files")` takes the number's form in each language (`pluralForm`:
  Arabic's six, Russian's and Polish's three, French's, one for Chinese
  and Japanese...).
- **`codeEdit`:** a code editor -- Nim, Python, C, JSON and shell colored
  as typed (the colors follow the scheme), line numbers, Tab and Shift+Tab
  indent, Enter keeps the indent, Ctrl+/ comments lines, its own undo,
  find with F3, read only.
- **The system's tray** (`retroui/tray`): `trayIcon(png, tip, menu)` -- the
  notification area on Windows, StatusNotifierItem with its menu on Linux
  (KDE, XFCE, Cinnamon, GNOME with AppIndicator), the menu bar on macOS --
  its clicks and its menu's picks as events. uirelays' X11 and Wayland
  drivers wait on the descriptors of `addWaitSource` too.
- **Feeds** (`retroui/feeds`): RSS with the iTunes and Podcasting 2.0
  tags, Atom, OPML read and written, the dates and lengths feeds write.
- **Sound:** `audioView` and `videoView` play at any `speed` (0.5 to 3, a
  voice keeping its pitch: GStreamer's scaletempo, Media Foundation,
  AVFoundation, Android's MediaPlayer, the browser) and take a `title`;
  `seekVideo` and `playVideo` move and start them from the app. A sound
  plays on when the app stops drawing it; in an Android app it plays its
  own MediaPlayer, on with the app in the background, with a foreground
  service of the media playback kind (retroapk declares it and its
  permissions for apps that use `audioView`); on iOS with the audio
  session's playback category and `UIBackgroundModes` audio (retroios
  adds it for such apps).
- **Retro Podcast 1.0.0** (`examples/podcast.nim`): shows found by name
  (Apple's podcast directory) or by feed, OPML in and out, any speed, where
  you left off, downloads, a queue, a sleep timer, the system's media
  controls, the sound on in the background, a tray icon, Undo; on every
  system, as an APK, and as a web page (a feed proxy in Settings: CORS).
  Released with the apps.
- **The Gallery** has a Forms & Code page (forms and grids from a type,
  Undo in the Edit menu, the code editor, pages, a job, `animated`, the
  tray icon), and View, This Page's Code (Ctrl+U) shows how the page in
  front is made, from its own source.
- **Docs:** the guide shows the new parts with pictures (397 controls);
  the syntax study has work off the screen's thread, pages, a form from a
  type, Undo, words in other languages and `animated`.
- **Tests:** `test_jobs`, `test_undo`, `test_pages`, `test_typeforms`,
  `test_uistrings`, `test_codeedit`, `test_feeds`, `test_tray` (on a D-Bus
  of its own) and `test_podcast`; the portable ones under Node too.

## 0.46.0

Nine more color schemes, 7GUIs as an app of its own, and fixes from using
Retro Navigator on an Android tablet.

- **Nine more color schemes** (eighteen in all, in every app's Appearance):
  High Contrast and High Contrast White, for people who need every edge
  clear; Midnight, a dark one in night blues; Emerald, Rose, Slate and
  Mahogany; and two terminals of the 1980s, Amber and Green Screen. New
  schemes go at the end of `builtinThemes`: the number a setting keeps
  still names the same scheme.
- **7GUIs is an app:** its own icon, a menu (the seven tasks, Ctrl+1 to
  Ctrl+7; Appearance; About), its look kept; built with the released apps
  (Linux, Windows, Android, macOS).
- **Android apps have a folder for temporary files.** Android gives none
  and `getTempDir()` said /tmp, which is not there: a page's picture in
  Retro Navigator, downloads, Retro Photo's scratch files and pictures the
  system decodes could not be written. The app's cache folder is
  `$TMPDIR` now.
- **Retro Navigator 0.4.1:**
  - **Fixed: it stopped on Android** (HUAWEI's WebView, Android 12): the
    page's window was taken away while the engine's handles of selected
    text were over it, and the engine moved them after. A page hidden
    under a menu or a list is now only out of sight (no touch reaches it),
    and its window is let go a few seconds later if it stays hidden (a tab
    behind) or a frame later when it is closed.
  - **Classic:** a site's dark code box kept its background under
    Classic's black letters (the site's `!important` won over Classic's).
    Classic's rules are in a cascade layer now, which wins over the site's
    `!important` whatever its selectors: the box is white with black text.
  - **Picture works on Android** (the folder above).
- **A fault's report says the app's version** at the next start too:
  `app`'s and `openApp`'s `version` (Retro Navigator, 7GUIs, Retro DNS, HR
  Book; Retro Files, Photo, Board and Task Manager set `reportedVersion`).
  It said "Version: -" until an About box had been drawn.
- **The smoke run** takes `RETRO_SMOKE_SEED`: the same app driven another
  way (other clicks, other keys). `tests/smoke/run.sh` starts each app in
  its own home folder, so what its clicks save or delete stays there (Ledger
  saved a CSV into the repository's folder). Retro Files, Photo, Board,
  Mail, the Gallery, Task Manager, Notepad and Ledger were each driven
  with four more seeds, 20 seconds each: no fault.

## 0.45.0

Retro Navigator 0.4.0, from using it: the page's look on the tool bar, the
window's own scroll bars on pages, white Classic pages, and three fixes.

- **Retro Navigator 0.4.0:**
  - **The page's look is a switch on the tool bar** (Modern, Classic,
    Plain), as well as in View > Page Look.
  - **The zoom is a slider** in the status bar, 50 to 300 %, with the
    percent beside it.
  - **The page's scroll bar is the window's own**, drawn by the kit beside
    the page, not a style the page is given: it follows the page and
    scrolls it. Boxes inside pages keep Windows 3.1's.
  - **Classic pages are white** for reading; the buttons and fields stay
    3.1's.
  - **Fixed:** the Location box's suggestions were under the page.
  - **Fixed:** Picture took no picture on some Linux desktops.
- **The web view:**
  - `webScrollBars(key)`: the page's scroll bars drawn by the kit beside
    the view (the arrows, the track, the thumb, the wheel), the engine's
    hidden; the page's inner boxes keep theirs.
  - A drop-down over the view (a combo box's list, the Location box's
    suggestions) hides it, as menus and dialogs did: the list was under the
    page.
  - The page's picture on Linux is WebKit's own (it was read from the X
    server: nothing on some desktops, and the program could end on a
    window partly off the screen). A picture the engine refuses no longer
    stops the next ones (WebView2).
  - The picture under a menu is drawn at its own size, not stretched.
  - **Less work at rest:** a page that does nothing is looked at 4 times a
    second (10 before), and its picture is taken again only when it changed
    (every 10 seconds at most otherwise).
- **Tool bars:** a control in one (a switch, a box) is a stop of Tab but
  not where the window's focus starts: that stays on the content.
- **7GUIs:** its timer wakes the window only while its tab is shown (20
  times a second before, whatever the tab). Every example was run for real
  (the kit's smoke run): the others do nothing at rest.
- **CI:** the WebAssembly tests build again (the updates' pieces looked for
  older downloads with a pattern; the web's C library has none), and
  uirelays' own Cocoa test links Carbon (the hot keys).

## 0.44.0

Retro Navigator 0.3.0 grows up, and the kit gets what it needed for it and
what other toolkits have that it did not: typed calls from pages, the
clipboard's pictures, the desktop's shortcuts, packages and smaller updates.

- **Retro Navigator 0.3.0:**
  - **Ads blocked by the engine**: more than 250 ad and tracker sites and
    the ad addresses of sites that serve their pages too are never fetched,
    a list of the user's own can be imported (a hosts file, `||site^`
    lines), more ad boxes are hidden, and YouTube's ads in its player are
    skipped.
  - **Page looks** (View > Page Look): Modern; Classic, the site's layout
    and scripts in 1995's type and colors; Plain, the HTML alone, none of
    the site's style sheets or scripts, its `<noscript>` shown. And Windows
    3.1's scroll bars on every page, in the window's colors.
  - **Video full screen**: the bars and the window's frame go, the window
    fills the screen, Esc brings them back; Pop Out Video, and F11.
  - **The Location box suggests** the pages visited (the last 400, kept)
    and the bookmarks as it is typed in.
  - **The zoom in the status bar** (Ctrl and +, -, 0 too).
  - **Screenshots marked up** with Retro Board's tools -- pen, highlighter,
    boxes, ovals, arrows, words, its colors and sizes, undo -- copied, or
    saved as PNG or as a board.
  - **Less memory**: a tab behind is paused at once (WebView2), and tabs
    sleep after five minutes, on at first.
- **The web view:**
  - `webBlockList(hosts, patterns, spared)`: the engine never fetches what
    an ad blocker's list names (WebKit's content rules, WebView2's resource
    filter, Android's WebView); `WebEvent.kept` counts it.
  - `WebEvent.fullscreen`, told by the engine, not by the page (a page
    cannot make the window full screen by pretending); `fullScreenWindow`
    for the window (a new relay in every driver).
  - `webSnapshot`, `webSnapshotNow`: the page's picture.
  - **Typed calls from the app's pages** (`retroui/webbind`): `webBind
    addNote` makes a proc a function the pages call (`await
    retro.call("addNote", note)`), its arguments and answer as JSON, its
    errors a rejected promise, streams (`retro.stream`), events
    (`webEmit`, `retro.on`); `webClientTs()` writes the pages' TypeScript.
    Only the app's own pages may call, and sites `webTrust` names; never a
    frame of another site.
- **The system** (`retroui/system`, docs/system.md):
  - pictures on the clipboard: `copyPicture`, `pastePicture` (Windows' DIB
    and PNG, X11, Wayland, macOS, GTK 4, SDL 3; copy in a page);
  - shortcuts of the whole desktop: `globalHotkey` (Windows, X11, macOS);
  - `metered()`, `systemWoke()`, `systemPrefs()` (less movement, high
    contrast, the text's size: the kit's glides and text follow them as an
    app starts), `keepScreenOn` on Linux and macOS too;
  - a folder watched: `watchFolder`, `changes` (`retroui/files`).
- **Shipping:**
  - `retrokit linux PROGRAM`: a .deb, an .rpm, Arch's PKGBUILD and a
    .tar.gz with an `install.sh` that needs no administrator, made here
    with nothing installed (`retroui/linuxpkg`).
  - `retroui/install`: the app installs itself for the user alone
    (Windows' Start menu and Settings > Apps, Linux's menu, a Mac's
    ~/Applications), so its updates replace it with no question.
  - **Smaller updates:** `update-sign` lists each file's pieces, and
    `downloadUpdate` fetches only the pieces the app's own file does not
    hold.
- **Benchmarks:** `python3 tools/bench.py` measures the kit at rest and
  busy, and writes docs/benchmarks.md.
- **A pseudo language:** `RETRO_LANG=pseudo` shows every text stretched
  and marked, to find layouts too tight for other languages and words not
  translated.
- The gallery and the small examples 0.44.0.

## 0.43.1

The night's tests after 0.43.0, both green again.

- **`retroapk --java`: a manifest.txt line it refuses no longer leaks**
  the attribute it had half made (the nightly's LeakSanitizer, on
  test_apk's bad lines): its id is looked up before anything is made.
- **The WebAssembly tests under Node** no longer copy `tests/build/` into
  each test's files: the other tests' builds write there at the same time,
  and a file gone between the listing and the reading stopped
  test_mapview. Files that go away meanwhile are passed over too, and each
  test's files no longer hold every build's C.
- The gallery and the small examples 0.43.1.

## 0.43.0

Retro DNS joins the examples, on every system, and the kit gets what it
needed: an Android app's own Java, and a command run as the computer's
administrator.

- **Retro DNS 1.1** (`examples/retrodns.nim`, `nimble dns`): a DNS changer
  with 47 public servers, what each is good for, speed tests, favourites
  and servers of your own (CSV).
  - **Android:** a VPN of its own Java that stays on the device and
    carries DNS only, encrypted (DNS over HTTPS or TLS), in a process of
    its own, with a notification while it is on.
  - **Windows, Linux, macOS:** Use on This Computer gives the computer the
    server's addresses as its administrator: every adapter on Windows (with
    DNS over HTTPS where Windows 11 has it), NetworkManager's connections
    on Linux (DNS over TLS where systemd-resolved does it; else
    systemd-resolved alone), every network service on a Mac. Back to
    Automatic gives back the network's own. The scripts are made of checked
    addresses only, whatever a CSV file holds.
  - **macOS, iOS:** a server with encrypted DNS comes as a profile that
    Settings installs.
  - In the release builds with Retro Navigator: an AppImage, an .exe, an
    APK and the macOS app.
  - `test_retrodns` checks its servers, the CSV, the VPN's settings, the
    scripts and the profile.
- **`retroapk --java:DIR`**: an app's own Java. DIR's `classes.dex` goes
  in as `classes2.dex` and the entries of its `manifest.txt` (an element a
  line, `name=value` attributes, two spaces of indent inside) into the
  manifest, of an APK or a bundle; `--manifest:FILE` adds entries alone.
  Android starts a service, a receiver or a VPN only from a class its
  manifest declares: now an app can bring one, and call it by reflection
  (`retroui/native`).
- **`retroui/admin`**: `runAsAdmin(key, exe, args, why)` runs a short
  command as the computer's administrator, the system asking first --
  Windows' UAC, macOS's password dialog, polkit's pkexec -- on a thread of
  its own, asked each frame until it is done; `canRunAsAdmin()`; `adNone`
  on phones and pages. In docs/system.md.
- **A run of tool buttons in a 32-bit program** (and WebAssembly): the one
  lit could be -1, and the buttons past the 30th were counted with a shift
  past an int's bits. The nightly 32-bit tests (under UBSan) failed on it
  in test_report, test_photoapp and test_channelspanel.
- **CI:** the actions on Node 24 (checkout 5, setup-node 5, upload-artifact
  6, download-artifact 7, action-gh-release 3, Google's auth and gcloud 3):
  GitHub said Node 20's were going away. The release builds Retro
  Navigator and Retro DNS too. `nimble apps` builds every app of the
  table, not a list of its own that had fallen behind.
- The gallery and the small examples 0.43.0.

## 0.42.0

Retro Navigator gets what a browser has now -- tabs, ads and trackers kept
off the pages, secure connections, links loaded ahead, Clear Browsing Data
-- in its 1995 window, and the web view gets the calls it needs for them.

- **Retro Navigator 0.2.0** (`examples/navigator.nim`):
  - **Tabs**, shown above the page while there are two or more, in Windows
    3.1's document style (`tabStrip` with `tlDocument`): New Tab (Ctrl+T),
    Close Tab (Ctrl+W), Reopen Closed Tab (Ctrl+Shift+T), Ctrl+Tab, a
    tab's menu (Duplicate, Close Other Tabs), dragged into order. A link
    with Ctrl, Cmd or the middle button opens in a tab behind (loaded when
    it is first shown), a link for a new window in a new tab. Each tab is a
    `webView` of its own.
  - **The shield** (`examples/navigator/shield.nim`), a script put in every
    page before the page's own: ads and trackers blocked (the page's
    requests to about 80 of their hosts, their scripts, frames and
    pictures, the usual ad boxes), with the number kept off the page in
    the status bar and Allow Ads on This Site; sites asked not to track
    (Global Privacy Control); links to `http://` taken to `https://`, not
    on this computer or the local network (an address typed with `http://`
    goes as it is).
  - **Faster:** a link of the site is loaded ahead while the pointer rests
    on it (not one with a query, a download, or one that signs out or
    deletes); videos and sounds kept from playing by themselves, and tabs
    not looked at for ten minutes put to sleep to free their memory (both
    settings, off at first).
  - **Clear Browsing Data** (Ctrl+Shift+Delete): the pages visited (the Go
    menu, Back in every tab), and cookies, cache and site data.
  - **Preferences** as Netscape had them: one tabbed dialog, opened at its
    tab by General, Appearance, Security and Network Preferences in the
    Options menu. Appearance has the colors, the frame and the title bars'
    buttons.
  - The handbook tells all of it; `test_navigator` checks the secure
    addresses, the ad and tracker hosts, the shield's settings and its
    script.
- **`webStartScript(key, js)`**: a script of the app's in every page of a
  view, before the page's own, on every engine (WebKitGTK's user script,
  WebView2's script on document creation, WKWebView's user script,
  Android's at the page's start: `web.script`). A view takes it when it is
  made: to change it, set it and `webClose` the view.
- **`webClearData()`**: the engine's cookies, storage and cache cleared
  (WebKitGTK's website data manager, WebView2's DevTools protocol,
  WKWebView's data store, Android's cookie manager, web storage and cache:
  `web.clear`).
- **A system web view under a menu or dialog** comes back a frame after
  they let it go, so a dialog opened from a menu no longer has the page
  flash over it; and its picture is not taken in the moment after it is
  shown, before the engine drew it (on X11 the picture held a piece of the
  menu that had been there).
- **A menu's letter is not typed** into the box with the focus: choosing
  an item with its letter (Options, then I) left the letter in the
  Location box after the menu closed.
- **Windows: the busy box after a resize.** While the app worked in a
  frame, a resize read meanwhile made the window's buffer anew, and the
  busy box was then drawn into the one let go. It now waits for the next
  frame; so does `framePicture`.
- The gallery and the small examples 0.42.0.

## 0.41.0

Retro Navigator, a web browser in the manner of 1995's around the
system's engine, and the three title bar pieces 0.40.0 left out.

- **Retro Navigator** (`examples/navigator.nim`, `nimble navigator`; one
  of the apps the packages are made of): a 1995 browser window
  around `webView` with `weSystem` -- WebView2, WKWebView, WebKitGTK,
  Android's WebView -- so today's web works in it.
  - The tool bar with its labels and, at its right, a logo of its own (a
    planet in the night) with a comet going round it while a page loads;
    a click on it goes home.
  - The Location box: an address, a host (`https://` before it), a file
    that is there, or words, searched for with DuckDuckGo, Google, Bing or
    Wikipedia (General Preferences).
  - The directory buttons, the status bar (what happens, the key for
    https or a warning sign, how much is loaded, downloads), bookmarks
    (Ctrl+D, View Bookmarks), the Go menu with this session's pages, find
    on the page, print, the document's source, larger and smaller pages.
  - Its own pages, `about:welcome` (the home page at first) and
    `about:handbook`, in HTML and CSS; Back goes back to them too, which
    the engine keeps no history of.
  - Where the system has no engine it shows its own pages and opens the
    others in the browser.
  - `tests/test_navigator.nim` (on every system too): the Location box's
    addresses, the key, the bookmarks kept, the session's pages. Its icon
    (`tools/gennavigatoricon.py`) and its picture in the examples' guide.
- **Snap layouts on Windows 11** over the 3.1 frame's maximize button, as
  over Windows' own. uirelays' `WindowPart` gains `wpMaxButton`, which the
  frame answers for the button (`windowPartAt`). The WinAPI driver tells
  Windows it is the maximize button (WM_NCHITTEST, HTMAXBUTTON), and gives
  the app the mouse over it as its own (the non-client moves, the press
  and the release), so the kit still draws the button and takes its
  clicks. SDL's hit test answers it as the app's.
- **The title bars' buttons in the window menu:** the 3.1 frame's control
  menu has "Windows 3.1 Buttons" (with Windows 95's: "Windows 95
  Buttons"), kept with the look as Appearance's choice is.
- **A grayed X on a question:** a message box whose last button is not
  Cancel, Close or OK (Yes and No; Abort, Retry and Ignore) has its close
  button grayed and doing nothing, as Windows has it. Esc still counts as
  its last button.
- Tests: `test_frame` (the window menu's item, `wpMaxButton` for the
  maximize button), `test_desktop` (a message box's X: Cancel, and grayed
  on Yes and No), `test_navigator`.
- The gallery and the small examples 0.41.0.

## 0.40.0

Windows 95's title bar buttons, _ □ X, are the default: every window and
dialog the kit draws has a close button. Windows 3.1's two are a setting
away.

- **The title bars the kit draws** -- the 3.1 frame's, a dialog's, a
  window's in an `mdiArea`, and the caption bar of a window besides the
  app's where the system draws no frame round it -- have minimize,
  maximize (restore) and close at their right, the close button two
  pixels apart so a slip off maximize doesn't close. The marks are
  Windows 95's: _, □, two windows, X. The control-menu box stays at the
  left, with its menu, its double click and Alt+Space.
  - The 3.1 frame: X asks the app to close, as Alt+F4 does
    (`closeRequested`: it can still ask "Save changes?"); a press that
    leaves the button does nothing; the buttons have tooltips.
    `frameLayout().close`; `framePartAt` gives `fpClose`.
  - A dialog: X does what Esc does (a message box: its last button).
  - A window in an `mdiArea`: X closes that window only, as Ctrl+F4; its
    pin stays left of the buttons.
  - A window besides the app's with no frame of the system's (Wayland
    without one): X closes it.
  - A phone's caption bar has no close button (Back closes the app);
    Android's minimize button has the _ mark. iOS and a screen without a
    desktop keep the box only.
- **Windows 3.1's buttons:** `captionButtons = cbWin31` (before
  `startApp`: the app's default) gives every title bar the two triangles
  and no close button: the control-menu box closes, as in 3.1. The user
  picks either as "Title bar buttons" in `appearanceSettings`; it is kept
  with the look (`storeAppearance`, `look.buttons`) and wins over the
  app's. A title bar the system draws keeps the system's buttons.
- `captionMark(r, mark, pressed, enabled)` draws a title bar button's mark
  in either style, for a title bar of your own.
- Tests: `test_frame` (the layout, the parts, the close button, 3.1's
  buttons, the setting kept), `test_desktop` (an inner window's and a
  dialog's close button, and 3.1's), `test_windows` (a window's caption
  bar).
- The guide's pictures of the frame, dialogs, boxes and inner windows, the
  syntax guide's and the examples' pictures.
- The gallery and the small examples 0.40.0.

## 0.39.2

Scrolling areas inside one another pass a swipe on at their ends, as on
Android.

- **A list in a scrolling panel on a phone** took every swipe that began
  on it, even at its top or bottom: the page around it could hardly be
  scrolled (a phone's layout with a list of 47 over half the screen).
  Now:
  - a gesture goes along the axis of its first move; a scroller that
    scrolls only the other way leaves it (a swipe up and down over a
    sideways carousel scrolls the page);
  - a scroller at its end that way leaves it (a list at its top, swiped
    down: the panel moves);
  - the first scroller that takes a gesture keeps it until the finger
    lifts, the way back too (a swipe that began moving the page keeps
    moving it when it turns back over the list);
  - one that reaches its end in the middle of a gesture hands the rest of
    it, and the gesture from then on, to the nearest scroller around it
    that can move that way -- never back inward;
  - a flick flies on in the scroller that had the gesture when the finger
    lifted (its leftover speed is not handed on);
  - unchanged: a tap picks, a drag does not; a finger that lands on a
    flying list stops only that list (`scrollCaught`); scroll thumbs,
    sliders, a long press; the map views and the business grids, which
    take the finger themselves.

  One rule in `retroui/core`, `panShare(id, area, vx, hiX, vy, hiY)`,
  used by `scrollPan`, `scrollPan2`, `takePan` and `takePanX` (which take
  an `id` now, their place by default): every list, tree, grid, table,
  text box, panel, pane, dialog and the page behave the same; a scroller
  of your own calls it.
- **The wheel** does the same at a list's end: a notch over a list at its
  bottom scrolls the panel or the page around it. Notches that keep
  coming stay with the scroller they began in (400 ms, the pointer still,
  as a browser latches them), so scrolling a list to its end does not run
  on into the page (`wheelLatched`, `noteWheel` for a wheel of your own).
- `tests/test_nestedscroll.nim`: the list at its top swiped up and down,
  at its bottom swiped up, an end reached mid-swipe, a swipe that turns
  back, a tap and a drag, a carousel in a panel, a caught flick, the
  wheel at a list's end and its latch.
- The rich text box's keystroke and Page Up limits allow for a debug
  build on GitHub's Windows runner (70 ms where 60 were asked).
- The gallery and the small examples 0.39.2.

## 0.39.1

The CI steadier, and what running every test under the sanitizers found:
the chat's encryption and a failed TLS connection keeping memory, a link
that could not be read keeping a little each time, and the script
engine's stack guard blind there.

- **The CI's packages:** every job that installs Ubuntu packages goes
  through `tools/apt.sh`, which tries again (six times, some 7 minutes)
  when a mirror does not answer and stops a try that hangs (Playwright's
  browser install: three times). 0.39.0's runs went red for one: a GitHub
  runner's name lookups failed for a few minutes, and the tests, the
  WebAssembly build and the Windows packages of the release never
  started. On another runner apt's own retries spun ("Tried to start
  delayed item", twelve million lines) for nearly two hours before it
  gave up; `tools/apt.sh` turns them off and tries again itself. Every
  job has a time limit now (some three times its usual time), not
  GitHub's six hours.
- **retroui/rscript's stack guard** measures the machine's stack from the
  frame itself (`__builtin_frame_address`), not from a local's address:
  under AddressSanitizer a local may live on its fake stack, on the heap,
  and a script that recursed deep went past the guard and took the
  program down instead of getting "Maximum call stack size exceeded".
  (A WebAssembly or MSVC build measures as before.) Under the sanitizers
  (`-d:retroSanitized`) its recursion test, and the HTML view's hostile
  pages, allow for frames many times larger and code 7 times slower.
- **retroui/omemo** (Retro Communicator's encryption): a message changed
  on its way, or sent with the wrong key, left what was opened of it in
  memory, never freed (Nim 2.2's second leak, `docs/nim-bugs.md`); so did
  a weak or bad key, and a wrong padding. AES-GCM and AES-CBC open, the
  key agreement, the signature and the digests now fill a local and give
  `result` at the end.
- **A connection that failed:** a TLS connection whose certificate was
  refused (or that timed out in its handshake) kept OpenSSL's state, some
  80 KB, never freed; an IMAP or SMTP server that did not greet, refused
  STARTTLS or broke during it left the socket open. `netOpen`,
  `imapConnect` and `smtpConnect` close what they opened before they
  raise. (Retro Mail 1.1.5 tries again and again when a server is down.)
- **A link that cannot be read:** Nim's `expandSymlink` raises with its
  string already made, never freed -- once for every process Retro Task
  Manager (1.0.6) could not look into, every link a file's Properties
  showed broken. `linkTarget` (retroui/files) reads a link and never
  raises; the system monitor and the file views use it.
- **The spelling's dictionaries** (Hunspell's), opened once, are kept to
  the program's very end, as the workers' queues are: as the program
  ended they seemed lost (16 MB under LeakSanitizer).
- **The sanitizer run** (all the tests under ASan, UBSan and LSan, here):
  the HTML view's and the HTML mail's hostile pages, the rich text box's
  Page Up and the spelling's second look allow for the sanitizers;
  GStreamer's libav decoders' own buffers are suppressed in
  `tests/lsan.supp` (the video test reads its file back through them).
- **uirelays upstream** is looked at before every release now (AGENTS.md,
  5: `tools/uirelays.sh merge`, and upstream's open pull requests):
  nim-lang/uirelays has nothing new since cb82378, which the branch has.
- Retro Task Manager 1.0.6, Retro Mail 1.1.5; the gallery and the small
  examples 0.39.1.

## 0.39.0

Memory that was never freed, a crash as a program ends, Up twice in Retro
Files, and the CI green again: some 70 places where Nim 2.2 kept a value
it should have freed, found by a new check that GitHub runs on every
push; the background workers' queues kept to the program's very end.

- **Nim 2.2's third leak** (`docs/nim-bugs.md`, 5, ready to report: it is
  in Nim's devel too): `var x: T` declared without a value, given one in
  an `if` or filled in a loop, then given another -- the first is never
  freed; `result` the same. It was in a chart's areas and treemaps (their
  points, every frame), the names a screen reader or the inspector is
  given (every frame), Retro Board's smooth lines, the font's hinting of
  stems, numbers grouped in a report's templates, an SVG's dash lists,
  Retro Photo's layer from a file (the whole file kept), Content-Aware
  Scale's masks, a smart object's contents, the edge tracer's small copy,
  Retro Mail's calendar and sync, HR Book's importer. Each now has its
  value where it is declared (`result` one at the proc's start).
  `python3 tools/writecheck.py` finds the shape (0 now; your own files:
  `python3 path/to/retroui/tools/writecheck.py app.nim src/`); the CI runs
  it with `returncheck.py`.
- **A program's end:** a worker that finished a picture, a listing, a
  download, a map tile, a place's address or a font as the program ended
  wrote into a queue Nim had already freed (AddressSanitizer: a use after
  free in `test_memcache`, now and then). The queues of
  `retroui/background`, `assetfetch`, `tilemap`, `geo` and `unpacking`
  are kept to the very end.
- **An SVG's dash list** of an odd count read freed memory as it doubled
  itself.
- **Retro Files 3.3.10, the column view:** Left pressed twice (or Up
  twice) before the folder above was listed went up one folder only; it
  goes up two now, from the folder on its way, and Back comes back the
  same way. (Seen on the CI's 32-bit run, where the listing came late.)
- **The CI:** the docs check took `docs/api` -- made by `nimble docs`,
  not kept in git -- for missing, and failed every push since 0.37.0
  (what git ignores is made by a build: not looked for). The nightly run's
  sanitizers, which make a program 7 times slower and keep freed memory a
  while, no longer fail the memory soak's ceiling, the fuzzers' and a
  keystroke's time limits (`-d:retroSanitized`).
- Retro Photo 4.9.12, Retro Files 3.3.10, Retro Board 1.3.10, Retro Mail
  1.1.4, HR Book 0.2.5; the gallery and the small examples 0.39.0.

## 0.38.0

The keyboard, a finger and the start of every app: a tool bar one stop of
Tab, F6 from part to part of a window, `tabIndex`, no letter underlined
twice; a tour as fingers find the apps and the on-screen keyboard
checked; apps that open in a third of the time; HTML grids by areas and
positioned boxes; the iOS input method in the box; Retro Designer's Tab
order dragged, its windows exported as tests; Retro Files' Paste
Shortcut.

- **A run of tool buttons is one stop of Tab**, as Windows' tool bars
  are: the arrows go along it (right to left too), Home and End to its
  ends, Space or Enter presses the one lit, a disabled one is passed
  over; a tool bar's buttons between its boxes, a palette's tools, the
  "More" button of a narrow bar. A window starts at its first box or
  list, not at its tool bar (`tabStop(..., first = false)`). A click on a
  tool button leaves the focus where it was. A screen reader is told the
  lit one.
- **F6 and Shift+F6** go from one part of a window to the next: its tool
  bars, the panes of a split, the docked panels, the MDI windows and
  palettes, the menu bar (its first menu opened; F6 again closes it and
  goes on) -- each part back at the control that had the focus last. In
  an app whose keys are its canvas's when nothing is focused (`autoFocus
  = false`: Retro Photo, Retro Board) the canvas is one of the parts.
  `area "key": ...` (`beginArea`, `endArea`) makes a part of your own
  layout one. Retro Files' and Retro Mail's own F6 stay theirs.
- **`tabIndex n`** before a control puts it first in Tab's order, as
  HTML's tabindex: 1 before 2, then the others as they are drawn.
- **The tour** (`tests/drive/tour.nim`) also finds a letter underlined
  twice where one Alt reaches both -- the window, each dialog: only the
  first was reached. It found the gallery's eighteen tabs taking letters
  its pages' controls had (the tabs have none now: Ctrl+Tab goes through
  them), the kit's find bar's Find and Next, Previous and Replace (Next
  and Previous are Enter and F3, Shift+Enter and Shift+F3), Retro Photo's
  Layer and Filter menus, Retro Board's File menu and Free Memory and its
  Export dialog's PNG and The page, PDF and Dark, Retro Mail's Edit menu
  and a contact's E-mail, Name and New Message, the Find Message dialog's
  To and attachments, Ledger's File and Find, Invoice's Address and Add a
  line. The CI's Linux job tours with `TOUR_STRICT=1`: a finding fails it.
  The driver gives each node its underlined `letter`.
- **Menus: a letter two items share lights the next of them** (Enter then
  chooses it), as Windows' menus do -- before, the second could not be
  reached by its letter; a letter one item has still chooses it, and a
  submenu opens by its letter, its first item lit. Digits count too ("&1
  notes.txt"). Retro Task Manager's View, the gallery's View, Retro
  Files' item menu have a letter for each item now anyway; in the rich
  text box's menu Select all is S (A adds a word to the dictionary).
- **As a finger finds them:** `tour --touch` starts the apps as on a touch
  screen (`RETRO_TOUCH=1`) and clicks with a finger; on every page it
  finds what is too small for one (`--min-dp`, 28 design pixels by
  default: under the kit's own finger sizes, 31 to 35 -- Apple asks 44,
  Google 48), what shows only with the mouse over a control (a finger has
  no hover), and a control whose right click opens a menu a long press
  does not. `--keyboard` (on a phone: the emulator job) taps a text box
  and checks that the on-screen keyboard comes, the box is above it, and
  the keyboard goes when the focus leaves. The driver: `click ... --hold
  MS` (a finger held: a long press), `focused NAME` (it has the focus),
  `info`'s `dp`, `touch`, `fingers`, `keyboard` and `below`.
- **A finger's size** wherever the tour found less, on a touch screen: the
  stars of `rating` a finger high, `rangeSlider`'s thumbs and a
  `splitButton`'s arrow a finger wide, `tagInput`'s tags, `stepper`'s
  steps, the tab strip's + button, `pathBar`'s short folders ("/"), the
  strip at the top of the docked columns (`panelHeaderH`, its arrows), the
  gallery's palette. It finds nothing now in the gallery, Retro Photo,
  Retro Board, Retro Files, Retro Mail and Notepad.
- **The on-screen keyboard:** a text box with the focus when the
  keyboard comes up is scrolled above it in every view that scrolls
  (before, only a box Tab had just moved to). `keyboardWanted()`.
- **Apps open sooner.** What the kit carries packed is unpacked on a
  thread from the start (`retroui/unpacking`: `unpackSoon`, `unpacked`):
  the UI's bold and the icons' font, the pixel icons (indexed when the
  first is shown), the fonts an app offers packed (`addFontData`). A font
  the program has is found without looking through the system's font
  folders (Retro Board looked through them at its start); `scanFontsSoon()`
  looks through them on a thread for an app that will list them (Retro
  Photo, once its window shows). A face's kerning of every two ASCII
  letters is made a subtable at a time (`kerningTable`, 16 times
  quicker); zlib's tables are made when the program is built, OpenEXR's
  half floats when the first EXR is read. `framesShown()` for work the
  first frame can do without. The first frame on the screen, release
  builds: Retro Photo 30 ms (55 to 95 before), Retro Board 25-30 (127),
  Mail 22 (26), Files 21 (34), HR Book 17 (34), Communicator 15 (32),
  Chart Viewer 10 (32), the gallery 17 (18).
- **A frame after an input that nothing asked to draw again** -- a letter
  typed into a box -- is shown at once, and the next one only if it
  differs: what is typed is on the screen a frame sooner.
- **HTML** (`htmlView`): grids by `grid-template-areas` and `grid-area`,
  `grid-template-rows`, `grid-row` and `grid-column` by lines (`1 / 3`,
  `-1`, `span`), the boxes placed first, the rest in the next cells free;
  `position: relative` (moved by `top`, `left`...), `absolute` (out of the
  flow, in the positioned box around it, by its `top`, `right`, `bottom`,
  `left`, or where it would have been), `fixed` (in the page); `inset`.
- **iOS: the input method in the box.** The view is a UITextInput: what an
  input method composes (Chinese, Japanese, Korean, a swiped word) is
  drawn underlined at the box's caret and typed when it is settled, its
  suggestions by the caret (`setTextCaret`).
- **Retro Designer:** View > Names and Tab Order -- drag a number onto
  another and that control takes its place in Tab's order: `tabIndex`
  written before as few controls as it takes, the old ones taken away.
  File > Export Driver Test: the window as a test for `retrokit drive
  PORT - < app.drive` -- each control found by its name and role, then
  Tab through the stops, each one checked. `tabIndex` and `area` are in
  its Widget Box.
- **Retro Files 3.3.9: Edit > Paste Shortcut** -- a link here to each item
  copied ("Shortcut to notes.txt"; on Windows an Internet shortcut, .url,
  that Explorer opens too, followed by Retro Files), taken back by Undo
  (`makeShortcuts`, `shortcutTarget`). And a fault fixed: emptying the
  trash went through a link to a folder in it and deleted what was in the
  folder it led to (`deleteForever`).
- **Retro Photo 4.9.11** opens in a third of the time: its brushes' tips
  are filled a row of samples at a time (the same pixels, thirty times
  quicker), its opening picture painted once the window shows.
- **Retro Board 1.3.9:** its hands unpacked while the window opens, the
  Text panel's samples made once.
- Retro Task Manager 1.0.5; the gallery and the small examples 0.38.0.

## 0.37.0

Every app walked with the keyboard alone and driven by its controls'
names until nothing was left to find; Thai and Vietnamese in the fonts
built in; flexible boxes and grids in HTML; Retro Photo's Multichannel
images, Retro Files' List view, a model's shadow on the ground; and Retro
Designer shows what screen readers and drivers know of a window.

- **The keyboard alone, in every app.** The driven tour
  (`tests/drive/tour.nim`) now walks each page with Tab as a person
  without a mouse would: every control reached once, the focus never
  stuck, Shift+Tab back the same way, a drop-down opened by Enter and
  Alt+Down and closed by Esc with the focus kept, a check box ticked by
  Space, every control with a name; and each "..." of the menus opened
  and closed by Esc. It walked the 15 apps; what it found is fixed, and
  it now finds nothing in them:
  - a control whose screen reader's node had an id of its own (a second
    `idOf` of its label is another id): the gallery's palette tabs, menu
    buttons, split buttons, the tag box's ×, accordion headers, a snack
    bar's action, color wells, docked panels' menus, Retro Board's
    buttons -- their focus was not shown to a reader and a reader's press
    did not reach them. One id each now; `tests/test_hardening.nim`
    (`oneIdPerWidget`) keeps it so.
  - which controls take the focus is known at the frame's end, from the
    stops of Tab: a tool button, a row of chips, a drawing named for
    readers no longer say they do.
  - `rangeSlider`: its right end could not be reached by Tab (only by
    Shift+arrows): the two ends are two stops now, each read as its own
    slider ("From", "To").
  - names: `timePicker`'s hours and minutes, `rating` ("Rating"); the
    gallery's city box and settings, Retro Invoice's line boxes, 7GUIs'
    list, a report's zoom, a record's range, Retro Task Manager's three
    tables, Retro Photo's library box and the 19 drop-downs of its
    options bar (Arabic too). A name is read without the kit's icons in
    it (private-use letters, which a reader cannot say: "Notify", not
    "🔔 Notify"), so an icon alone is no name.
  - the tab strip's "New tab" button said it was the strip's stop of Tab
    (it had the strip's id): it has its own now.
  - Retro Photo and Retro Board hid their panels with Tab even when one
    of their controls had the keyboard, so Tab could not go through them:
    Tab hides the panels now only when no control has the keyboard
    (`focusInControls`); clicking the picture or the board gives it the
    keys again, and they start with the keys their canvas's (`autoFocus
    = false`).
  - On Android the emulator job drives every APK the same way:
    `RETRO_DRIVE` given with its start, the port through `adb forward`,
    `build/tour --port`. Through `adb forward` the port takes a
    connection before the app on the phone listens, then drops it: the
    tour and `retrokit drive` ask the app once before they count it as
    there (`driveConnect(..., probe = true)`).
- **Screen readers:** an open drop-down's items are read and pressed
  (`combo`, the editable drop-down, every popup list), the editable
  drop-down and the date box say whether they are open, as `combo` did; a control a reader asks to see is
  scrolled to in every view that scrolls, not only the page (`wantSeen()`
  for a view of your own). The driver finds a node by its id (`"node"`),
  and a name alone prefers a control to a label of the same text.
- **Thai and Vietnamese** in the fonts built in: FreeSerif's Thai (in its
  regular and bold: every face draws Thai with it) and the 90 Vietnamese
  letters in all twelve faces -- 56 KB more in every app (0.94 MB to
  1.0). `tools/genfreefont.py --add` adds letters to the subsets from any
  FreeFont release and keeps the rest of each face as it is (Debian's
  2021 FreeFont, cut whole, would have been 230 KB more for the same
  letters). Thai's vowels and tone marks are stacked by the kit
  (`thaiPlace`): a tone mark over a vowel above (กี่), over sara am's
  circle (น้ำ), left of a tall letter's stem (ปั้น), a vowel under a
  letter's tail (ฎุ) -- in labels and boxes and in documents
  (`textengine`, where a font without Thai tables is not shaped for
  Thai). A letter and its marks are one step of the caret and one word.
- **A bug of Nim's, worked round:** `unicode.strip` -- the `strip` a
  module that imports `std/unicode` calls -- cuts the last byte of a line
  ending in a letter whose last byte is 0x85 or 0xA0: Thai ภ, †, one
  Chinese character in 32, the kit's own pixel icons. Found when the
  driver's tree of the gallery was not UTF-8 (an icon's label, cut).
  Every module of the kit and the examples that strips imports
  `std/unicode except strip`; `test_hardening` (`noRuneStrip`) keeps it
  so; the report is ready in `docs/nim-bugs.md`.
- **HTML: flexible boxes and grids.** `htmlView` lays out `display:
  flex` -- rows wrapped or not, columns, the room shared by `flex-grow`
  and `-shrink` from each box's `flex-basis`, width or content,
  `justify-content`, `align-items` and `-self`, `gap`, `order`, right to
  left -- and `display: grid` with `grid-template-columns` (pixels,
  percents, `fr`, `repeat`, `minmax`, `auto-fill`) and `grid-column:
  span`.
- **Retro Photo 4.9.10: Image > Mode > Multichannel.** Each channel an
  ink of its own -- RGB's red, green and blue become cyan, magenta and
  yellow, CMYK's four inks stay, a gray image is one black; the layers
  flattened. Deleting a channel in Channels takes its ink out (an RGB
  image becomes Multichannel first). Saved as Photoshop's Multichannel
  documents (mode 7: the plates and their names) and opened from them, as
  any Multichannel file is (four inks printed as CMYK, three as cyan,
  magenta, yellow); `.rpd` keeps them. A Multichannel image made from
  CMYK keeps its four inks: the kit keeps CMYK as the picture it prints,
  and a black taken out would come back when separated again.
- **Retro Files 3.3.8: View > List** -- small icons in columns that go on
  to the right, scrolled sideways, as Explorer's List. `iconView`'s
  `columnWise`; `FileView.fvList`.
- **3D: shadows on the ground.** `addShadow` lays a soft shadow under
  the scene's meshes (on the floor when there is one); called again after
  a pose changes, it replaces the old one. A mesh can be `ghost`: seen,
  not picked; glTF export leaves it out. The gallery's car and model have
  theirs.
- **Input methods with SDL 2 and SDL 3** are drawn in the text box, as on
  the other systems: what is composing (`TEXTEDITING`), its candidates
  under the caret (`setTextCaret`). And a word an input method gives at
  once was cut to its first letter there: every letter comes now.
- **Retro Designer: View > Names and Tab Order** numbers the window's
  stops of Tab in their order and outlines in red the controls a screen
  reader cannot name; Properties says how the chosen control is read
  (`Read as: button "Save"`), **Name It...** writes `accessName "..."`
  before one without a name, **Driver Command** copies the command that
  clicks it. The designer draws `accessName` and `accessNameOr` (they
  are in its registry now).
- **Frames, measured.** Release builds of the big apps, a smoke run each
  with `RETRO_STATS=1`: a frame takes 0.3 to 0.4 ms on average (the
  gallery, Retro Photo, Retro Mail...), and an input runs two of them --
  the second rule stays: cheap, and some 170 places read a press
  directly. `RETRO_STATS` now names every frame of 250 ms or more (where
  the mouse was, the key, the control with the focus with
  `RETRO_ACCESS=1`), and found one: the gallery's System page asked the
  system's dark look of `gsettings` in the frame -- 400 ms the first time
  on a desktop without a session bus, 5 to 15 ms every 5 seconds after.
  `systemDarkMode` waits for it the first time only; then it asks in the
  background and keeps the last answer. The SDL 2 and GTK 4 drivers wait
  for an event without waking every few milliseconds to look.
- **The docs against the code:** `tools/docscheck.py` (in CI) checks
  that what the pages name is there -- every `RETRO_` setting read and
  documented, `nimble` tasks, `retrokit` commands, files, the calls the
  examples show, README's tests. BUILDING.md lists every `RETRO_`
  setting; README's Limits say what is left. `nim jsondoc` reads the kit
  again (a doc comment and the driver's sockets stopped it).
- The smoke run fails an app that draws more than 10 frames in 3 seconds
  untouched (was 30): a driver that draws twice is caught.
- New: `tabStops`, `focusInControls`, `wantSeen` (core); `thaiPlace`
  (typeset); `placesMark` (otshape); `addShadow`, `Mesh3.ghost`
  (view3d); `SpotChannel`, `toMultichannel`, `deleteSpot`,
  `canDeleteSpot`, `channelGrayOf`, `hasComposite` (photo); `spots`,
  `spotNames` (psd); `BoxFlow`, `FlexJustify`, `FlexAlign`, `GridTrack`
  and the style's flex and grid fields (htmlcss).
- The kit, Retro Gallery and the small examples 0.37.0; Retro Photo
  4.9.10, Retro Files 3.3.8, Retro Board 1.3.8, Retro Task Manager
  1.0.4, HR Book 0.2.4, Retro Communicator 1.3.1.

## 0.36.0

Enter opens a drop-down past a default button, an inspector says why
each frame ran, a driver uses any app by its controls' names, and 7GUIs
is among the examples.

- **Enter belongs to the focused control that acts on it** (#9). A
  default button drawn before a drop-down took Enter, so the gallery's
  pickers could not be opened from the keyboard. Every control that does
  something with Enter -- the drop-down, the date picker, the editable
  drop-down, the grid while it edits or on a list cell, the property
  grid and its edit, links, color wells, avatars, the floating button,
  MDI icons, drive tiles, accordion headers, KPI tiles, stat cards, the
  tag box, the path bar, find's box, a chart's points, a list of
  suggestions, a banner's close box, the number box's slider -- now says
  so (`ui.takesEnter = true`), and the default button leaves Enter to it.
  A control of your own does the same. `tests/test_keys.nim` opens two
  drop-downs and a date picker past a default button with Enter;
  `tests/test_hardening.nim` checks the kit's source: every Enter it
  reads has the claim before it.
- **The inspector: F12** in a debug build, or `RETRO_INSPECT=1` in any
  (shown from the start). A panel at the side of the window says how long
  the frame took and how many ran in the last second, **why it ran** --
  the input, or the line of the program that asked for it, `ui.redraw =
  true` or `wakeIn` -- and what the next one waits for; outlines the
  control under the mouse with its kind, name, value, id, place and
  states, and the one with the focus; and lists the frame's controls as
  a screen reader gets them. Shift+F12 moves it to the other side; it
  takes no click. `retroui/inspect`: `showInspector`, `findNode`,
  `nodeAt`, `nodeRect`, `nodeLine`; `accessKeep` keeps the last frame's
  whole tree in `accessLast` (tests find controls by name with it);
  `whyFrames` and `frameCause` in the core. `ui.redraw` is read and set
  as before (it is a template now, which notes where it was set).
- **X11: one frame where there were two.** The inspector's first find:
  every frame shown woke the program again -- the server's NoExpose
  answer to the copy of the picture -- so every caret blink and every
  timer ran two frames. The copies ask for no such answer now, and the
  wait goes on through the server's own traffic until an event of the
  program's or the time asked for.
- **The driver: `RETRO_DRIVE=PORT`.** An app started with it takes
  commands on 127.0.0.1 -- a JSON object a line, an answer a line -- and
  does them as a person would: finds a control by its name, clicks it
  (or a point), moves the pointer, scrolls, presses or focuses it or sets
  its value as a screen reader does, presses keys (`ctrl+s`), types any
  text, waits for frames, for a time or for a control to come or go, and
  closes the window by its close box. An action is answered once the app
  has taken it and drawn the frames after it. While it waits it draws
  nothing (`idlePollers`, asked every 50 ms). `retroui/drive`,
  `retroui/driveclient` (the other end, for tests and tools, without a
  window), `retrokit drive PORT COMMAND...` (or a command a line from
  stdin). On Android the start's `--es RETRO_...` extras are the app's
  environment (`adb shell am start -n ... --es RETRO_DRIVE 7000`). Every
  app carries it for about 40 KB: it reads its commands itself and
  speaks to the system's sockets directly (Nim's JSON and `net` would be
  70 KB); "hello" is 2.1 MB with `retrokit small` (the README said 1.9,
  from before the last releases).
- **The apps driven by their controls' names:** `tests/drive/run.sh`
  clicks every tab of the gallery, Notepad, Retro Task Manager, HR Book
  and 7GUIs, opens and closes every menu, asks after each step that the
  app is still there, then closes it by its close box; the systems
  workflow runs it on Linux, Windows and macOS. `tests/test_drive.nim`
  drives an app from the same program (Arabic typed, a drop-down opened
  by Enter past a default button).
- **7GUIs** (`examples/sevenguis.nim`, `nimble sevenguis`): the seven
  tasks of the GUI benchmark -- counter, temperature converter, flight
  booker, timer, CRUD, circle drawer with undo, and a spreadsheet with
  formulas that reach every cell that reads them, cycles said.
  `tests/test_sevenguis.nim` uses each task by its controls' names; its
  picture in examples/README.md was taken by driving it to its last tab.
  What it asked of the kit: the grid's `editText` (an edit starts from
  the formula, not the value shown) and its event's `curCol`, and
  `edit(..., invalid = true)` -- a box drawn red while what is in it is
  wrong (`InvalidRed`).
- **The red runs of 0.35.0's systems workflow:**
  - Android 11 and 15: Retro Photo closed at its first start. The
    emulator job's new report named it: its opening picture was painted
    before the window had a size (a width below zero), an index out of
    range. The splash waits for a window now. **Retro Photo 4.9.9.**
  - Android 15: the emulator went offline after it, and the six apps
    after it "did not install": the job waits up to a minute for the
    emulator before each app, and installs once more.
  - Windows: a check of the Android glue in `test_hardening` read the
    file with Windows' line ends (CR LF): read with LF now.
  - macOS: `test_richedit`'s F7 jumped past "mornin", which the Mac's
    spell checker knows: the test takes words every checker flags, and
    the system's own first suggestion.
- New in the core: `feedEvent` (an event as if from the system),
  `eventsWaiting`, `idlePollers`.
- The kit, Retro Gallery and the small examples 0.36.0; Retro 7GUIs 0.36.0
  among the apps `nimble` builds for every system; Retro Photo 4.9.9.

## 0.35.0

Lists drawn by hand cost what is on the screen, every example has a page
with its picture, and the CI's red runs are fixed.

- **`visibleRows`**: a list you draw yourself in a `panel`, `scrollPanel`,
  `pane` or the page draws only the rows in view; the others keep their
  room, so the scroll bar and what comes after are where they would be.
  Rows of one height (measured as drawn) or, `varying = true`, each of
  its own, kept from the last time it was drawn (text that wraps). 3,000
  labels, a release build: 1.5 ms a frame drawn all, under 0.1 ms so
  (`tests/test_rows.nim` measures it). New in the layout, for lists of
  your own: `layoutY`, `layoutWidth`, `inColumn`, `skipDown`.
- **Retro Communicator 1.3** draws only the lines of a talk in view, so a
  long talk stays quick to type in; it still opens at the newest line.
- The README's "How it works" says what a frame costs: the code you run
  each frame, a list in your own loop each row (a key or a click runs the
  frame twice, so what it changed shows at once -- kept: some 170 places
  in the kit and the examples read a press directly, and would show a
  stale screen without the second run).
- **examples/README.md**: every example with its picture, what it is and
  how to run it; `tools/exampleshots.sh` takes the pictures no other page
  has (hello, the gallery, Chart Viewer, Native, HR Book's demo book, the
  magazine).
- **Android: a second activity takes the app over.** Retro Photo no
  longer crashed on the emulator with 0.34.0, but still closed at its
  first start, without a crash: most likely an activity Android made a
  second time, which 0.34.0 closed. Now the app goes on in an activity
  Android makes beside it or in its place: the old one's window and
  input are let go, then it finishes. And the emulator job says why an
  app's process ended when one closes (Android's exit record, the crash
  log, the activity's events, on a 16 MB log), so the next run tells.
- **The systems workflow on Windows:** the smoke runs read the processor
  time from `GetProcessTimes` (the C library's `clock()`, `cpuTime`'s, is
  the time on the wall there: every app was "busy").
- **The nightly runs:**
  - 32-bit programs and WebAssembly (UBSan): the JPEG decoder's IDCT, the
    WebP encoder's scores, a JPEG XL tree's limits, OpenEXR's B44 and its
    offsets, and the grain of Develop went past 32 bits, which C
    leaves undefined -- 64 bits or wrapping now, the same results as
    before on 64-bit systems. The job installs the 32-bit OpenSSL (the
    XMPP, OMEMO and IMAP tests need it).
  - Fuzzing: a Gantt task's progress of NaN drawn as a whole number
    (undefined): drawn as 0 now.
  - Sanitizers: LeakSanitizer's suppressions given by full path (two
    tests change folder), and the SVG blow-up check given more time
    under ASan.
  - WebAssembly: a test that did not build (four big builds at once can
    run out of memory) is built again once, and its log's end shown.
- Retro Communicator 1.3; the kit, Retro Gallery and the small examples
  0.35.0.

## 0.34.0

The kit checks itself as people use it: every app started for real on
every system, measured at rest, its crashes named -- and the fault this
found in Retro Photo on Android.

- **Retro Photo stopped on Android's emulator, in its start** (Android 11
  and 15, since 0.32): a second activity in the same process ran the
  app's start (NimMain) again on a new thread while Photo's table of
  filters still held the first run's closures -- counted by Nim's cycle
  collector as roots of the first app thread -- and the new thread's empty
  list of roots was read at -1 (`SIGSEGV` at `-16`, in `rememberCycle`, from
  `defFilter`; the stripped 0.32 APKs said only addresses, the 0.33.1 run
  named it). Now the activity is its task's only one (`singleTask`:
  started again by its icon, an intent or `am start`, it comes back as it
  was); an activity made while the app runs closes, every callback of an
  activity no longer the app's is let go, and when NimMain returns its
  thread's cycles are collected (uirelays, `uirelays_main_ended`), so an
  app started again in the same process never reads the first thread's
  list. `tests/test_hardening.nim` checks all four.
- **Every app started for real** (`RETRO_SMOKE=14`; `tests/smoke/run.sh`,
  in the systems workflow on Linux, Windows and macOS): its own window and
  the system's driver, in a home of its own; the kit times the first frame
  (`firstFrameMs`), measures 3 seconds untouched -- the frames run and the
  processor's time -- then clicks, presses keys, turns the wheel and types
  until the time is up (on X, xdotool's real input too). It ends 0, 1 on a
  fault, 2 when the app was busy while untouched; a line for each app goes
  to `build/smoke/results.txt`. Its first run found Retro Mail drawing 17
  frames a second at rest (it set its tool bar's look every frame:
  `setToolbarLook` and `setTabLook` now draw again only on a change, as
  `setUiScale`, `setTextScale`, `setBaseTextSize` and `setResizable` do),
  and that a caret blinked for ever.
- **A caret rests:** it blinks for `CaretBlinkFor` (10 seconds) after it
  last moved, then stays shown, as Windows' does -- a window left with a
  text box focused runs no frames (the text box, the masked one, the rich
  text editor).
- **A covered window draws nothing**, as a minimized one: X11's
  `VisibilityNotify` (fully obscured), macOS' occlusion state, Wayland's
  suspended state (xdg-shell 6); `ui.hidden` meanwhile.
- **No crash loop:** the "stopped" screen's Start marks the start; when the
  app stops again within seconds, the next screen says it stopped right
  after it started, and its box "Start without what was open the last
  time" is ticked (`lastStartMark`, `markStarting`). A start mark is kept
  for the first 20 seconds of every run.
- **A crash report with its functions' names:** `retroapk` strips the
  APK's library with llvm-strip and keeps a copy with its names beside it,
  `APP-symbols/ABI/libmain.so` (the Release has `APP-symbols.zip`);
  `retrokit symbolize report.txt build/RetroPhoto-symbols` (or
  `retroui/symbolize`) names each frame of the "stopped" screen's report
  or of logcat's. A `--debuggable` APK keeps its names and exports them.
- **Android's emulator job** turns each app both ways, puts it away and
  brings it back (as its icon does) before the monkey, and prints the
  app's own log lines and its activity's starts with a crash.
- **Retro Task Manager on a Mac:** the connections with their programs
  (`proc_pidfdinfo`: TCP with its state, UDP) and the disks' reads and
  writes (IOKit's statistics of each disk, loaded at run time).
- Retro Files 3.3.7, Retro Photo 4.9.8, Retro Board 1.3.7, Retro Mail
  1.1.3, HR Book 0.2.3, Retro Task Manager 1.0.3; Retro Gallery and the
  small examples 0.34.0.

## 0.33.1

One branch: `main`.

- **GitHub's workflows run on a push to `main` only.** "Every system" ran on
  `next` and on `main`, so pushing both at once ran it twice on the same
  commit; "Real devices" ran only on `next`. Both now run on `main` (and by
  hand from the Actions tab), with CI as before -- there is no `next` to
  push to any more. AGENTS.md and the README say so.
- Retro Gallery and the small examples 0.33.1.

## 0.33.0

What GitHub's runs of 0.32 showed -- above all, every Mac app stopped at its
first event -- and a minimized window that draws nothing.

- **macOS: every app stopped at its first click or key** (since 0.29): the
  Cocoa backend's `sendOne`, which keeps the window an event is for while
  Cocoa handles it, called itself where it meant `[NSApp sendEvent:]`, and
  the first event ran the stack out. The live check's run under lldb (from
  0.31.1) showed it at once. `tests/test_hardening.nim` now fails when a C
  or Objective-C function of the drivers calls itself.
- **A minimized window draws nothing** (as Argus reads less often while
  nobody looks): uirelays has `WindowHiddenEvent` and `WindowShownEvent`
  (X11: unmapped or `_NET_WM_STATE_HIDDEN`; Windows: minimized; macOS: in
  the Dock); the kit's `ui.hidden` is true meanwhile -- the app's frames
  and timers go on, nothing is drawn or sent to the screen, and all of it
  is drawn when the window is back. Retro Task Manager reads the system
  every 5 seconds then. Tested on a real X server (Xvfb) and in
  `tests/test_frame.nim`.
- **Retro Designer builds on Windows and macOS again:**
  `mediaSessionBusName` is there on every system ("" without D-Bus), and
  its drawing of a page has no unused import there.
- **Windows:** a PMTiles archive that cannot be read is closed (a map's
  file could not be removed after), and an archive is opened for each
  read, so an offline map shown is never kept open; the IMAP test closes
  its database, the tile map test its archive, and the Authenticode test's
  time-stamp authority is given its paths with forward slashes (OpenSSL's
  configuration reads a backslash as an escape). The check for apps that
  ask Nim for the command line compares Windows' paths too.
- **A Mac's spell checker** takes the Arabic word the rich text test marks
  as wrong: the test asks the checker first.
- **Android's emulator job names a native crash's functions:**
  `retroapk --debuggable` leaves the library unstripped and turns Nim's
  stack traces on, and `tests/android/apps.sh` looks the crash's frames
  up in it (the NDK's `llvm-addr2line`). Retro Photo stops on the emulator
  in a worker thread: the next run says where.
- Retro Files 3.3.6, Retro Photo 4.9.7, Retro Board 1.3.6, Retro Mail
  1.1.2, HR Book 0.2.2, Retro Task Manager 1.0.2; Retro Gallery and the
  small examples 0.33.0.

## 0.32.1

Retro Files opens as an Android app again.

- **Retro Files closed at its start as an APK** ("paramCount is not
  implemented on current platform"): it asked Nim for its command line (a
  folder to open), and an Android app has none -- Nim raises. The kit
  has `appArguments()` now: the words on the command line where there is
  one (a desktop, Termux), none in an Android or iOS app and in a web page.
  Retro Files, Retro Photo, Retro Board and the Chart Viewer ask it (the
  Chart Viewer had the same fault as an APK); Retro Photo and Retro Board
  now open what is named on Termux's command line too.
  `tests/test_hardening.nim` fails when an app or a module asks Nim for
  the command line itself; AGENTS.md and the skill say why.
- **The report of a fault says the app's version** (the "stopped" screen
  said "Version: -"): `reportedVersion`, set before the window opens (the
  "stopped" screen comes before any About box), and kept by `aboutBox`
  from its `version`; `problemBox` uses it unless given another. Retro
  Files, Photo, Board, Mail, HR Book and Task Manager set it.
- Retro Files 3.3.5, Retro Photo 4.9.6, Retro Board 1.3.5, Retro Mail
  1.1.1, HR Book 0.2.1, Retro Task Manager 1.0.1; Retro Gallery and the
  small examples 0.32.1.

## 0.32.0

Retro Task Manager -- what the computer is doing, on every system -- and
what Argus taught about doing that lightly, in the kit.

- **Retro Task Manager 1.0** (`examples/taskman.nim`, `nimble taskman`,
  `nimble taskmanapk`): the processes with their share of the processor,
  the memory and the disk (search, sort by any column, End task, End
  process tree, a priority, Open file location, Properties; Delete ends
  the one selected, after asking), the processor (and each core), the
  memory, the disks and the network as graphs that move, the programs
  that start with the system (turned off and on), the network's
  connections with their programs, and the last week's history; the
  update speed (twice a second, every second, every 4 seconds, paused);
  on a phone, a bottom bar. Linux, Windows, macOS, Termux (a BSD: what its
  Linux /proc shows); an
  Android app sees its own process, the memory, the storage, the network
  and the battery.
- **`retroui/sysmon`:** the system read on a thread of its own, every
  second or as often as asked (`setMonitorInterval`), never waited for
  (`latestSample`: the last good numbers, `stale` when a read failed);
  each process known by its id and its start time (an id is used again:
  `endProcess` leaves another program alone, and checks a process newer
  than the last sample with a read of its own), its rates from the real
  time between two reads, what does not change (its file, its command
  line, its user) read once and kept; `takeSample` (one read at a time,
  whichever thread asks), `monitorHistory`, `endProcess`,
  `endProcessTree` (a child is one that started after its parent: on
  Windows a parent's id may be another program's by now), `setPriority`,
  `startupItems`, `setStartupEnabled`, `connections`, `appendHistory`,
  `loadHistory`. /proc and /sys (Linux, Termux, Android; a BSD's linprocfs); one
  NtQuerySystemInformation for every process, each physical drive's
  counters, the connections' tables (Windows); host_statistics64 and
  proc_pidinfo, the memory as Activity Monitor counts it (macOS).
- **`liveGraph`** (charts): a task manager's graph -- black, a green grid
  that moves with the line -- kept as a picture that moves left a step for
  each new value, only the new part drawn: a frame costs a copy, whatever
  the number of values (Argus scrolls its chart layers so). Graphs no
  longer drawn let go of their pictures.
- No unused import in `retroui/mediaaudio` on the BSDs, nor in the guide's
  tool (`tools/shots.nim`). The guide shows `liveGraph`, and `popupSlider`'s
  whole description.
- `tests/test_sysmon.nim` (a sample's numbers, this program among the
  processes, the reading thread, a child given another priority and
  ended, an id that is another process's left alone, the autostart
  entries turned off and on, a socket of its own among the connections,
  the history on disk, the graph's frame), `tests/test_taskman.nim` (the
  app: the list, the selection kept on the same process as the samples
  come, search and sort, the graphs, the other pages, paused).
  Both run on Windows and macOS too, in the systems workflow.
- Retro Gallery and the small examples 0.32.0.

## 0.31.1

What GitHub's CI found in 0.30.1 and 0.31.0, fixed -- among it Retro
Photo's filters at 16 and 32 bits, which 0.30.1's cleanup of unused
imports had taken away.

- **Modules imported for what they set up are imported again.**
  `retroui/photodeep` fills in Retro Photo's filters, flattening and
  gradients at 16 and 32 bits when it is imported; nothing of it is called
  by name, so Nim called the import unused, and 0.30.1 took it out of
  Retro Photo (4.9.5 has it again). The same for the Magazine example
  (`photostyles`, `photodevelop`: layer styles and adjustment layers),
  `retroui/adobefiles` (`photoshapes`: a file's shape layers) and the
  tests of the blend tables, Photo's color adjustments, 16-bit pictures,
  SVG and the GPU's composite (the CI's crash in `test_blendfast`). Such
  an import now sits between `{.push warning[UnusedImport]: off.}` and
  `{.pop.}` with a word on what it sets up; `tests/test_photoapp.nim`
  checks that every hook of `retroui/photo` is filled in Retro Photo.
- **The tests' last unused imports** (a test built before, from the
  cache, showed none here): gone, the UI fuzzer's too. The fonts option
  test, built a second time with `-d:retroFonts=ui` as `nimble test`'s
  last step, had lost its `getEnv` to the same cleanup (only that build
  uses it): it imports it for that build alone. The whole suite ran from
  a clean cache, that step included.
- **On a Mac** the tests press Alt + a letter as everywhere else:
  `optionLetters` (false by default: Option types on a Mac) lets Option +
  a letter pick the underlined letter, and the tests' driver turns it on.
- **The live check on Linux** ended with SIGABRT after "all passed":
  WebKitGTK's own teardown at the program's end runs on the main thread,
  not on WebKit's, and aborts once a video played too. A program that
  showed a web page now ends before that teardown (its work done, its exit
  code kept); the live check's exit code follows its results. On a Mac the
  live check stops at its start: the systems workflow now builds it again
  with its stack trace and runs it under lldb, so the next run says where.
- **A fault as the program ends** (a signal during that teardown) went
  into a file named from freed memory, in the current folder, instead of
  the fault log: the log's path is now also kept where nothing frees it,
  and on Linux, macOS and Android it is written with the calls a signal
  handler may make. `tests/test_stopped.nim` scribbles over the path's
  string and checks the log.
- **The live check's pictures** have no pointer in them (the CI desktop's
  mouse lit a bar of the chart on Windows).
- **The pixel compare** leaves out a phone's pictures (a screen of its
  own shape, not the desktop's 800 x 600): they are kept to look at.
- **Windows:** the mail tests' stand-in server finds its time zones there
  too (Python without the tzdata package: the workflow installs it, and
  the server has the tests' zones at their November offsets).
- **The emulator job** tried only the first app: `adb shell` read the
  list of apps meant for the loop. Every adb call reads nothing now; an
  app is opened by its launcher activity and waited for (up to 30 s for a
  big library on an emulator), the system UI's own stops are not the
  app's, and a failure shows what the system said of the app's process.
- **The systems workflow** runs every portable test even after one
  fails, so a run shows them all.
- Retro Photo 4.9.5; Retro Gallery and the small examples 0.31.1.

## 0.31.0

Retro Mail reads and sends the mail of any provider -- IMAP and SMTP,
with a password -- and the kit has what that takes: connections with the
system's own TLS, IMAP, SMTP, and finding an address's servers.

- **IMAP accounts in Retro Mail (#2 on GitHub).** File > Add Account, an
  address Retro Mail does not know (or "Another provider (IMAP)"): type
  the password, and the servers are found by themselves (below); check
  them or change them, Next signs in to both and the mail comes. Folders
  with what they are for (Sent, Drafts, Trash, Junk, Archive: the
  server's special-use flags, else their names in English, German,
  French, Spanish, Italian, Dutch, Russian and Arabic), the newest mail
  first for the days kept, then only what is new (UIDs) and only the flags
  that changed (CONDSTORE); read, flag, tags (as IMAP keywords: what
  Thunderbird's five are, they are here), move, delete, Trash, Junk, all
  sent to the server; sending through SMTP with a copy in Sent (Gmail and
  Microsoft 365 keep one themselves); a reply marks what it answers;
  meeting invitations read from the message and answered by mail;
  searching the server's Inbox and Sent too. The password is kept
  encrypted with the account's sign-in (as the tokens are); when the
  server stops taking it, the account asks for it again (Tools > Options >
  Accounts > Servers... changes the servers). An IMAP account has no
  calendar and no automatic replies here (IMAP has neither).
- **`retroui/netconn`:** a connection to a server over TCP, encrypted
  with TLS from the start or after STARTTLS, read by lines and bytes with
  a timeout -- through each system's own TLS, with its certificate
  authorities: SChannel on Windows, Secure Transport on macOS and iOS,
  Java in an Android app, OpenSSL on Linux, the BSDs and Termux (loaded
  the first time a connection is encrypted, so a program without it still
  starts). `insecure` takes a server's own certificate (a server at home).
- **`retroui/imap`:** IMAP4rev1 / IMAP4rev2: sign in (PLAIN, LOGIN,
  XOAUTH2), folders and their special use, SELECT with CONDSTORE, SEARCH,
  FETCH of header fields, flags and whole messages (literals of any size),
  STORE, COPY, MOVE (or copy, then delete), EXPUNGE, APPEND, CREATE,
  DELETE, RENAME, STATUS, any other command (`command`); folder names in
  modified UTF-7 both ways.
- **`retroui/smtp`:** sending through a server: TLS or STARTTLS, AUTH
  PLAIN, LOGIN or XOAUTH2, SIZE, 8BITMIME, SMTPUTF8, dots doubled, each
  recipient refused said (`smtpSend`, or `smtpConnect`, `login`,
  `sendMail`, `quit`).
- **`retroui/mailsetup`:** where an address's mail is (`findMailServers`):
  the biggest providers known, then the provider's own autoconfig file,
  Thunderbird's list (ISPDB), DNS (SRV records, then the MX host's
  provider), and last the usual names.
- `retroapk` adds INTERNET for an app that opens connections.
- Tests: `tests/test_imap.nim` against a server of its own
  (`tests/imapmock.py`: IMAP and SMTP, plain, STARTTLS and TLS), with
  Retro Mail's engine and an IMAP account; on Windows and macOS too, so
  SChannel and Secure Transport are tried by the systems workflow (a step
  of its own, that does not fail the job until it has passed there).
- Retro Designer's registry builds without a warning (a module whose
  calls were all left out was imported; `tools/gendesigner.py` writes it
  so now).
- Retro Mail 1.1; Retro Gallery and the small examples 0.31.0.

## 0.30.1

Every CI failure fixed, builds that a phone or tablet finishes, no
warnings anywhere, an app's crash shown at its next start, the
permissions an app needs added by themselves, and the bugs people
reported on GitHub.

- **Builds on a phone or tablet.** In Termux, Android 12 and later stop a
  build that runs too many processes or uses much memory ("[Process
  completed (signal 9)]"). Every build -- `retrokit run`, `retrokit web`,
  `retroapk` -- now runs as many C compilers as the free memory allows,
  at most four in Termux (`--jobs:N`, `$RETRO_JOBS`; `retroui/buildjobs`),
  and the next build says when the last one was stopped, and that what it
  compiled is kept. `retrokit run --web --threads` builds once (with
  threads only: its server lets the page use them) instead of twice. A web
  page's link: `--lto:full` (as before, 1.5 GB for the Gallery), `thin`
  (in pieces: 0.9 GB, the default in Termux and with under 3 GB free) or
  `none` (the default of `run --web`: quick). BUILDING.md, "Building on a
  phone or tablet", says how to turn Android's limit off.
- **No warnings, on any system.** The kit's files had unused imports and
  code after a `return` that only some systems compile (the web, Windows,
  macOS, iOS, Android); all gone: an import used on some systems is
  imported under the same `when` as its use; the tests' own unused
  imports are gone too. `sh tools/warncheck.sh` checks every module, the
  tools and the examples as Linux, Termux, an Android app, Windows, macOS,
  iOS and the web (with threads and without) build them, and the tests. Retro Photo's saving, its undo's scratch disk and the asset
  downloads now build in a web page without threads (they did not).
- **CI.** The return check took `"oauth.result"` (a string) for a use of
  `result`, and the 3D view's picture had a real `return nil` after
  `result`: both fixed. The live check, the screen-reader check and the
  pixel compare did not find the kit (`tests/` and `tools/`' config named
  `$projectDir`: wrong for a program in a subfolder) -- they build now.
  `systemLanguage` gave "C" for `LANG=C.UTF-8` (English now). The tests
  that differ on a system say so: a Mac has no Alt+letter shortcuts; the
  spelling test types a word no dictionary has (Windows' took "Gud");
  `$RETRO_SCALE` wins over a kept size. The
  32-bit job installs its OpenSSL. **`sh tools/cicheck.sh`** runs what
  GitHub's CI runs, here.
- **MSIX packages as Windows' own packager writes them:** the sizes in the
  local headers, a data descriptor only past 4 GB (Windows did not verify
  the signature of the old layout; osslsigncode did). `retrokit msix
  --unsigned` makes one to sign elsewhere; when Windows still refuses one,
  the systems workflow signs the same package with signtool and prints the
  two signatures' digests side by side.
- **An app's crash, shown the next time it starts.** A crash of the native
  code on Android (a signal: `src/retroui/crashlog.c`, the addresses in
  the library) and of Java (any thread) is written to the app's fault log,
  as Nim's errors were. The next start shows it **before the app's own code
  runs** -- so a crash at the start shows too -- with Copy, Send by Email
  and Start (`stoppedScreen`; `app` does it, an app with its own frame
  loop calls `stoppedFrame`); "Start without what was open the last time"
  (`startFresh`) opens Files without its last folders, Photo without its
  last pictures, Board without its last board. `stoppedPending`,
  `showStoppedScreen`, `lastRunStopped`, `peekFaults`.
- **The permissions an Android app needs, by themselves.** `retroapk`
  reads the app's compiled code and adds the permissions of what it uses
  -- the camera, the microphone, notifications, the place, a buzz, the
  network -- and says which (`--no-auto-permissions` leaves them out); the
  hardware they imply is not required, so the app installs on a device
  without a camera or GPS. The app asks the user the first time the
  feature is used. The Gallery's System page now has all it asks for.
- **Every app on Android's emulator.** The systems workflow builds the
  main apps for the emulator (`nimble emuapks`) and opens each on Android
  11 and 15 with nothing allowed, then with every permission, drives it
  with the monkey, and fails on a crash (`tests/android/apps.sh`; the
  screens, the log and the app's own fault log are kept).
- **What people reported on GitHub:**
  - #1: Ctrl+Backspace takes the word before the caret, Ctrl+Delete the
    one after (Option on a Mac; Cmd+Backspace the line), in every text box
    and in Board's texts.
  - #3: the picture viewer (`imageView`: Retro Files' viewer) zooms about
    the mouse.
  - #4: Retro Photo's Move tool turns and sizes the layer from its box's
    handles and the corners' turning room before Auto-Select picks the
    layer under them.
  - #5: after Retro Files' viewer (Enter, then Esc) the keys go on from the
    file that was opened; the file list keeps the focus while it reads a
    folder or shows it empty (Backspace up a folder no longer sent the keys
    to the tree).
  - #6: a right click elsewhere while a menu is open closes it and opens
    the menu of what was clicked.
  - #7: a list (`listbox`) leaves Ctrl and Alt with the arrows to the app:
    Board's Ctrl+Shift+Up / Down make the next step and no longer change
    the page as well.
  - #8: letters typed on a drop-down list (`combo`) pick the item that
    starts with them: in the open list, and in the closed one when the
    keyboard brought the focus (Tab) -- a list clicked once leaves the
    letters, and Space, to the app's own keys (Retro Photo's tools, its
    Hand) (`ui.focusByKeys`).
  - #9: Enter opens a closed `combo`, a `datePicker`'s calendar
    and a `comboEdit`'s whole list (F4 and Alt+Down too); a date picked in
    the calendar shows in the box at once. And the round of keys its
    comments asked for -- the same keys for every drop-down: F4, Alt+Down
    and Enter open a grid's drop-down cells (the Records page's Store), a
    property list's choices, a `menuButton`'s menu (Space too) and a
    `splitButton`'s (Enter and Space do its default), a `popupSlider`'s
    slider; F4, Alt+Up and Alt+Down close an open one (a list on the item
    lit), Esc without picking (`dropKey`). docs/syntax.md has the table.
    A `splitButton`'s `ui.lastRect` is the whole button (it was its
    arrow).
- Retro Files 3.3.4, Retro Photo 4.9.4, Retro Board 1.3.4, HR Book 0.2,
  Retro Gallery and the small examples 0.30.1.

## 0.30.0

Web pages that do what apps do everywhere else -- threads, the camera,
the GPU, chat, signing in, Retro Mail itself -- smaller and faster; one
API for the system's features on every system; updates inside apps,
signed. Not 1.0 yet.

- **One API for the system's features: `retroui/system`.** Notifications
  and the badge, sharing (`share`: text, a link, files -- the share sheet
  of phones, macOS's menu, Web Share), a tap felt (`haptic`), the place
  (`location`, `stopLocation`), speech (`speak`, `stopSpeaking`,
  `speaking`), starting with the computer (`setOpenAtLogin`), asking for
  attention (`requestAttention`: the taskbar flashes, the Dock bounces, the
  tab blinks), `online`, `systemLanguage`, `battery`, `revealFile`,
  `deviceInfo` -- the same calls on Linux, Windows, macOS, Android, iOS and
  in a page; "not here" answers false, never an error, and nothing waits on
  the system. **`docs/system.md`** says what every call does on every
  system, what an app declares for it (Android permissions, Info.plist,
  https) and how to write it so it works everywhere. Android's part is
  `tools/android/RetroSystem.java`. The Gallery has a System page: the
  device, notifications, sharing, speech, the place, the camera, a
  recording, a secret, native code of each system.
- **Threads in web pages.** `retrokit web --threads` makes a second build
  with threads (`app-threads.wasm`) that the page takes where the browser
  lets it share memory with workers: the kit's drawing (`parallelFor`),
  pictures, maps and the app's own `createThread` run in Web Workers on one
  memory, each with its own stack and thread-local storage. The kit's C
  library has real locks (futexes: WebAssembly's atomic wait and notify;
  the page's own thread spins, and meanwhile does what the threads ask of
  the page), a heap behind a lock, `pthread_create` / `join` / `detach`,
  conditions, `sleep` in a thread. What a thread asks of the page -- its
  files, its console, the canvas -- the page does for it; its HTTP requests
  wait in the worker. The page is kept apart from other sites
  (crossOriginIsolated) on any server: its service worker adds the headers
  and the page loads once more the first time; without that (or with
  `?threads=0`) the build without threads runs. `--threads:N` starts N
  workers with the page; `--threads-only` builds only with them, for an app
  that cannot do without. `tests/web/threadcheck.nim` checks locks,
  atomics, channels, thread-local variables, files and memory from
  threads, conditions, `parallelFor`; the web checks run once more with
  threads.
- **Retro Mail as a web page.** `retrokit web examples/mail.nim
  --threads-only`: Microsoft 365 and Gmail through Graph and the Gmail API
  (HTTPS, from its sync thread), its SQLite database in the page's
  storage, signing in through a pop-up that comes back to `oauth.html`
  beside the page (`retrokit web` writes it; register its address).
  `retroui/oauth` signs in this way in any page.
- **The camera and the microphone in a page** (`retroui/capture`:
  getUserMedia; a recording is a 16-bit WAV), **the media keys and the lock
  screen** (`retroui/mediasession`: the browser's Media Session),
  **secrets** (`retroui/secrets`: sealed with AES-GCM by a WebCrypto key the
  browser keeps and never hands out), **screen readers** (the window's
  controls mirrored as ARIA elements over the canvas, the focus said as it
  moves, a screen reader's click a press), **chat** (`retroui/xmpp` over a
  WebSocket, RFC 7395: the server's host-meta says where), **the 3D view on
  the GPU** (WebGL 2, a context of its own, the picture read back),
  **printing** (the browser's print dialog), **files out and in** (what an
  app writes in `/downloads` is handed to the user -- the browser's Save
  As, or a download; Open is the browser's file chooser), **the end of the
  program** (File, Exit closes the window or says it ended, with Start
  again), **sound through an AudioWorklet**.
- **Smaller, faster pages.** WebAssembly SIMD, link-time optimization
  (`-flto`, the names section left out), `--small` with `-Oz`, the kit's
  fonts beside the page (fetched when a face is first used: 0.94 MB out of
  every app), a gzipped copy beside the wasm (`retrokit run --web` serves
  it), compiled while it downloads, frames shown through WebGL 2 (the
  changed rows uploaded straight from the program's memory; a 2D canvas
  where there is none). Character sets through the browser (`iconv`: every
  encoding the web knows), `getrandom`, file locks for SQLite in the page's
  C library: SQLite works in a page (Retro Mail's database, MBTiles maps).
  The app's data folder is made on demand there too (the fault log).
- **Updates inside apps: `retroui/update`.** The app reads the update file
  you publish (`update.json`: the newest version, its file for each
  system), checks its Ed25519 signature with the public key built into it,
  downloads the file for its system, checks its SHA-256, and installs it
  (an AppImage replaced, a Windows program or installer, a package handed
  to the system's installer, a page's newest build); `restartApp`.
  `retrokit update-key` makes the key (keep `update-key.secret` out of the
  repository: `.gitignore` has `*.secret`), `retrokit update-sign
  update.json` fills in the files' sizes and SHA-256s and signs it.
  Monocypher's Ed25519 (`vendor/monocypher-ed25519.c`); RFC 8032's test
  vectors in `tests/test_update.nim`.
- **Smaller programs: `-d:retroFonts`.** `all` (the twelve faces built in,
  as before), `sans` (FreeSans's four), `ui` (FreeSans and its bold: Hello
  goes from 2.2 MB to 1.4 MB), `none`; the faces left out are read from
  `fonts/` beside the program (or `$RETRO_FONTS`) when they are there, else
  drawn with FreeSans in the same style.
- **Tested further.** `.github/workflows/nightly.yml`: every night the
  headless tests under AddressSanitizer and UBSan, the mutation fuzzers
  for long runs, the decoders under libFuzzer (`tests/fuzz/libfuzz.nim`:
  PNG, BMP, JPEG, WebP, inflate, Markdown, HTML, PDF, glTF, vector tiles),
  the tests as 32-bit programs under UBSan (`RETRO32_UBSAN=1 sh
  tests/run32.sh`), and as WebAssembly under Node (`tests/web/node.sh`, on
  every push too). `.github/workflows/devices.yml`: the live check on real
  phones in Firebase Test Lab (with the `FIREBASE_SA_KEY` secret) and on a
  Raspberry Pi (a self-hosted runner). Screen readers on Windows: UI
  Automation finds the controls and presses a button
  (`tests/access/windows.ps1`). Chat over a WebSocket against a small
  server (`tests/web/xmppws.py`).
- **Before 1.0:** `docs/stability.md` says which APIs are settled, which
  still move, and how a change reaches you (deprecated before removed).
  `docs/nim-bugs.md` has two leaks of Nim 2.2's ORC and an overflow in
  its float parsing (libFuzzer found it in a glTF model), written up to
  report.
- **Fixed:** a shift by 32 of a 32-bit `uint` (undefined in C) that froze
  windows in web pages (Desktop's window ids); a program without windows
  in a page; the web builds of several apps in one folder at once (a
  cache each).

## 0.29.0

The kit on every system, on screens without a desktop and in the
browser, with maps, Blender's models, the system's media, more windows,
and the packages each store takes -- made in Nim. Not 1.0 yet: this
release is for trying in real apps.

- **Apps as web pages, without Emscripten.** `retrokit web app.nim` makes
  the app WebAssembly with clang and wasm-ld alone, with the kit's own C
  library (`src/retroui/web/libc`: memory, `printf` with exact floats,
  `strtod`, files, time, math through the browser) and its page side
  (`src/retroui/web/retro.js`), both carried inside the tool
  (`src/retroweb.nim`). The page installs (a manifest, icons) and works
  offline (a service worker: the app's files of 1 MB or less kept when it
  installs, bigger ones when first read); the app's files are at `/app`,
  its home folder kept in IndexedDB; input is the browser's (input methods,
  dead keys, paste, pens, touch); drops go to `/tmp/dropped`; sound through
  Web Audio, video through `<video>`; `httpRequest` through the browser
  (a short address is the page's own site); a web view is an iframe that
  talks with `retro.post`. The driver is
  `src/retroui/uirelays/drivers/web_driver.nim` (`-d:wasm`); the app runs
  frame by frame (`app` registers its frame; an uncaught error shows in a
  red box instead of stopping the page silently). `retrokit run --web
  [--watch]` serves it on localhost (ranges, no cache, reloaded on every
  save; `--port`, `--no-open`). `tests/web/run.sh` checks it in Chromium
  at 100 % and 200 %: clicks, typing, paste, the canvas against the
  frame, files kept across a reload, the server.
- **The screen driver: a screen with no desktop.** Kiosks, tills, panels,
  a Raspberry Pi with no X11 or Wayland:
  `src/retroui/uirelays/drivers/fb_driver.nim` draws to DRM/KMS (a dumb
  buffer in the connector's preferred mode; `RETRO_KMS_CARD`,
  `RETRO_KMS_MODE`) or the framebuffer (`RETRO_FBDEV`; 32, 24 and 16 bits),
  with a software cursor, and reads evdev itself: keyboards (the layout
  from `/etc/default/keyboard` or `vconsole.conf`), mice, touch screens,
  touch pads, pens with pressure, wheels, plugged in while it runs. The
  console is put in graphics mode; Ctrl+Alt+F1..F12 switch consoles (the
  screen given back and taken again), Ctrl+Alt+Backspace closes. The scale
  comes from the screen's millimetres. The default Linux build takes it
  when started on a console (or `RETRO_DRIVER=kms`, `fb`); `-d:kiosk`
  builds only it. `tests/kiosk/run.sh` checks it with a file as the screen
  (`RETRO_FB_FILE`) and pipes as the devices (`RETRO_FB_INPUT`).
- **The Wayland driver.** `src/retroui/uirelays/drivers/wayland_driver.nim`
  speaks Wayland's protocol itself (`wlwire.nim`: no libwayland), draws
  into shared memory (`pixbuf.nim`), finds fonts with fontconfig and
  FreeType loaded at run time (`ftfonts.nim`), keys with the compositor's
  keymap (`xkbload.nim`). Fractional scales (fractional-scale and
  viewporter), the system's frame (xdg-decoration) or the 3.1 frame by
  itself, cursor shapes or the classic cursors drawn, input methods
  (text-input-v3), activation, the clipboard and drops, touch, key repeat,
  compose. The default Linux build has X11 and Wayland and takes Wayland
  when there is no X11 (`RETRO_DRIVER=wayland`, `x11` to choose);
  `-d:wayland` builds only it; the BSDs too. `RETRO_WAYLAND_DEBUG=1` (or 2)
  says what goes on. `tests/wayland/run.sh` checks it on sway with no
  screen, at 100 % and 150 %. The system's web view needs X11: on Wayland's
  own driver the kit's engine shows pages.
- **More windows.** `window(open, title, w, h): body` opens a window of the
  system's own beside the app's -- a tool palette, a second view, a
  preview -- laid out and drawn as the app's is, with its own menus,
  dialogs and focus; its close button sets `open` to false, and it closes
  when it is no longer drawn. X11, Wayland, WinAPI and Cocoa open real
  windows; phones, the browser and the screen driver show a dialog.
  `beginWindow`, `endWindow`, `inWindow`; `Event.window` says which window
  an event is for (uirelays' `WindowsRelays`). `captionBar` draws the 3.1
  title bar where the system draws none (Wayland without server-side
  frames, the screen driver), as on phones.
- **Maps from every service.** `retroui/tilemap`: `tileMap(state, source)`
  is a street map of the whole world -- dragged, zoomed with the wheel,
  fingers, keys and its buttons -- from OpenStreetMap, OpenTopoMap, CARTO,
  Google (`googleTiles`, its session made for you), Azure Maps, Mapbox
  (raster and vector), HERE, MapTiler (raster and vector), Protomaps, Esri,
  TomTom, Stadia, AMap and Tencent (in GCJ-02, your GPS points moved to
  match), Tianditu, TileJSON, or your own maps: PMTiles (a file, or an
  address read in ranges), MBTiles, a folder. Markers, lines, areas with
  holes, circles; `fitBounds`, `fitPoints`, `centerOn`, `mapPointOf`,
  `metersPerPixel`; `keepArea` saves tiles for offline use (and refuses
  OpenStreetMap's servers, as their policy asks); the attribution of each
  source is shown. Tiles come on six worker threads (in the browser,
  fetched by it), are kept in memory (192 MB at most) and on the disk (a
  week), the tile above shown larger while one comes. `mapKitPage` and
  `googleMapsPage` make pages for `webView` of the maps that are not tiles.
  `retroui/mvt` decodes, draws (`classicStyle`, `darkStyle`, labels that
  never overlap) and writes Mapbox Vector Tiles; `retroui/pmtiles` reads and
  writes PMTiles. `retroui/geo`: places, reverse places and routes from 13
  services (Nominatim, Photon, OSRM, Valhalla, GraphHopper,
  OpenRouteService, Google, Mapbox, HERE, Azure Maps, TomTom, MapTiler,
  Esri), waiting or on a worker thread (`geocodeAsync`, `routeAsync`,
  `geoFinished`), the turns in words; distances, bearings, polylines
  (Google's, HERE's flexible), WGS 84 / GCJ-02 / BD-09, GeoJSON in and out;
  `routeShape`, `geoJsonShapes` put them on the map.
- **Blender's models in the 3D view.** `retroui/gltf` reads glTF 2.0
  (`.glb`, `.gltf` with its files or data: addresses): every accessor kind,
  normalized and sparse, triangles, strips and fans, the node tree, skins,
  morph targets, clips (linear, step, cubic spline), materials
  (metallic-roughness, pictures, alpha mask and blend, double-sided,
  KHR_materials_unlit, KHR_materials_emissive_strength,
  KHR_texture_transform, EXT_texture_webp); `toGlb` writes one;
  `loadModel3` takes a `.blend` through Blender when it is installed
  (`RETRO_BLENDER`), and `retrokit model car.blend` makes the `.glb` once,
  naming its parts and clips. The 3D view has nodes (`findNode`,
  `nodeNames`, `setVisible`, `tint`, `turnNode`, `moveNode`, `recolor`),
  clips (`play`, `stop`, `seekAnimation`, `animate`, `isPlaying`), bones
  and shapes, light that knows metal from paint and glass from chrome, a
  picked part's name (`View3DEvent.node`, `nodeName`), and draws lit
  triangles on all the cores. With the GPU (`RETRO_GPU=gpu`, or where the
  kit draws with it) it is drawn by OpenGL (`view3dgl.nim`: GLSL ES 1.00,
  a depth buffer of 24 bits where there is one), the same light, checked
  against the CPU's pixels (`tests/gpu3d`). `view3dOnGpu`, `view3dPicture`.
- **Store packages, made in Nim.** `retroapk --aab` (`retrokit aab`): an
  Android App Bundle for Google Play -- the manifest and resources in
  aapt2's proto formats, `BundleConfig.pb` (libraries uncompressed, 16 KB
  pages), JAR-signed with the upload key; it passes `bundletool validate`
  and makes APKs. `retrokit sign app.exe`: Windows' Authenticode signature
  (SHA-256, the checksum made again, an older signature replaced), with an
  RFC 3161 time stamp (`--timestamp:URL`). `retrokit msix app.exe`: an MSIX
  (its manifest for a desktop program, logos from the icon, the block map
  with each 64 KB block compressed on its own, the content types, ZIP64
  records, the signature over its four digests), the program inside signed
  too; the publisher is read from the certificate. `retrokit mac app`: a
  macOS `.app` (Info.plist, the `.icns` written in Nim, the files),
  signed ad hoc in Nim -- the code directory of each architecture, the
  sealed resources, as `codesign --sign -` makes them -- or on a Mac with
  your Developer ID (hardened runtime, secure time stamp), notarized and
  stapled (`--notarize`: `xcrun notarytool`, `stapler`), zipped.
  `retroios --ipa` and `retrokit ipa`: the `.ipa`. The modules:
  `retroui/sign` (DER, certificates, CMS, JAR, Authenticode, time stamps),
  `retroui/msix`, `retroui/macapp`; `src/retrostore.nim` the commands.
  Checked with `jarsigner`, `bundletool`, `osslsigncode` (every digest, and
  the time stamp of an authority made with OpenSSL) and `rcodesign`
  (`tests/store/linux.sh`); on GitHub by Windows itself
  (`Get-AuthenticodeSignature`, `signtool verify`, `makeappx unpack`, the
  MSIX installed and removed) and by macOS (`codesign --verify --deep
  --strict`, the app run, a universal build).
- **The system's media.** `videoView` plays in the window on Windows
  (Media Foundation) and macOS and iOS (AVFoundation) as on Linux and
  Android, files and web addresses (HLS where the system plays it), drawn
  by the kit under its menus and dialogs. `retroui/mediasession`
  (`setNowPlaying`, `endNowPlaying`, `mediaKeys`): what the app plays on the
  lock screen, the taskbar's flyout, Now Playing, the desktop's applet --
  MPRIS, the System Media Transport Controls, MPNowPlayingInfoCenter, a
  MediaSession -- and their buttons and the media keys back to the app.
  `retroui/capture`: the camera in the window (`cameraView`, `cameras`,
  `cameraPhoto`, `cameraRecord`, `cameraStop`, `cameraFrame`,
  `cameraClose`; Video4Linux, Media Foundation, AVFoundation, Camera2,
  Termux:API) and the microphone (`recordSound`, `stopRecordingSound`,
  `recordingSound`, `soundLevel`).
- **The web view inside the app.** Under the app's menus and dialogs the
  system's view steps aside and a picture of the page stands in (every
  engine). `webPermit` says what a page may use (camera, microphone,
  location, notifications), `WebEvent.asked` what it asked for and was
  refused; `WebEvent.downloads` the files it downloads (into Downloads);
  a page's file box opens the system's chooser; `webAppFolder` and
  `webAppUrl` give the app's own pages an address of their own
  (`app://local/`; `https://app.local/` on Windows; Android's asset
  loader); `webPrint` prints the page.
- **On every system, with its own drivers.** The live check
  (`tests/live/livecheck.nim`) runs on GitHub on Linux, Windows, macOS, the
  iOS Simulator and the Android emulator (`.github/workflows/systems.yml`),
  its frames compared with `tests/live/ref` (`tools/live/compare.nim`):
  the kit draws the same pixels everywhere. The same workflow runs the
  Wayland, screen driver, web, GPU 3D, 32-bit and store checks.
- **Touch sizes from the environment**: `RETRO_TOUCH=1`, `RETRO_CONTROLS`
  (`touch`, `desktop`, `auto`) and `retrokit run --touch`, `--controls`:
  finger-sized controls on a desktop screen to try a tablet's layout; they
  win over the sizes kept in the app's settings, as `RETRO_SCALE` does.
- **32-bit, and so WebAssembly.** `tests/run32.sh` runs the tests as
  32-bit programs. What only fitted in 64 bits now fits everywhere: PNG
  checksums, WAV sizes, photo merging's noise, PSD's 16-bit alpha and
  paths, the photo engine's look-up tables, warps and bilinear sums (a
  perspective crop came out wrong), 16-bit picture files, TrueType's
  32-bit numbers, a JPEG's EXIF offsets, the designer's numbers, the edge
  finder's key (it overflowed with many layers on 64-bit too). Floats are
  hashed with all their bits (`hashF`: Nim's own `hash(float)` drops half
  of them on 32-bit).
- **Found by the new fuzzers, fixed:** a glTF index into a missing array,
  a JSON node of another kind, sizes and offsets whose products overflow
  (`fuzz_models`); a PMTiles offset past `int64` (`fuzz_maps`); a macOS
  program's sections read past its load commands, a universal program
  whose alignment no number holds, a Windows program's signature inside
  its headers
  (`fuzz_store`).
- **A picture the system decodes no longer leaks.** `loadPicture` handed
  back a picture from the system's decoder (every picture on Android and
  iOS, and on macOS and Windows the kinds the kit does not decode) with
  `return` after `result` was set, which Nim 2.2 does not free: each
  picture's pixels stayed until the app ended. The same shape freed
  nothing in the HDR reader (a damaged file), the PDF reader (a picture it
  does not read), font tables, links in rich text, the media players, D-Bus
  and the script engine. `tools/returncheck.py` finds the shape (0 in the
  kit and the apps; GitHub runs it), and `test_hardening` keeps it fixed.
  Found under LeakSanitizer too: a glTF model that an error stopped half
  read kept its parts when read into a variable the caller had, and a PEM,
  a board's picture, a data: address or a token with a letter that is not
  base64 kept what Nim's `decode` had made; `codec.unbase64` decodes
  without that.
- **The column view** keeps its columns for each folder model: two folder
  windows in columns (Retro Files' View > Folders in Windows) drawn with
  one `key` listed each other's folders again every frame, and the
  memory grew until the app was stopped. A model's listings and
  thumbnails not started are dropped when the view lets it go.
- `retroui/zip` reads ZIP64 archives (MSIX, files over 4 GB) and marks
  programs as such when it writes (`addFile(..., executable = true)`).
  `codec.deflatePieces` compresses in pieces each on its own.
  `rsa.selfSignedCert` keeps the subject in the order it is written and can
  mark a certificate for signing code; `imaging.windowIconFromPng` takes
  any sizes.
- Docs: README (apps as web pages, screens without a desktop, shipping to
  the stores, more windows, camera and microphone, the street map, models
  from Blender, the platforms table, tests, safety, limits), SECURITY.md,
  THIRD-PARTY-NOTICES.md (and LICENSE, which named files the kit no longer
  has), BUILDING.md, the controls guide, the syntax study, the skill and
  llms.txt.
- Retro Gallery and the small examples are 0.29.0. The Gallery's map page
  has a Streets button (OpenStreetMap's tiles, from the network) and its 3D
  side a Car: a model with named parts and two clips -- the door opens and
  closes, the wheels turn, Paint changes its color, a click names the part.

## 0.28.0

- **`webView` with the system's browser engine, on every system.** Give a
  view `engine = weSystem` (or set `RETRO_WEB=system` for all of them) and
  the page is the system's own browser placed over the widget: WebView2 on
  Windows 10 and 11, WKWebView on macOS and iOS, WebKitGTK on Linux and BSD
  (and Termux:X11), Android's WebView in an APK, as before. Nothing is
  linked: the engine is loaded when the first page is shown, and where
  there is none the kit's own engine shows the page. `WebEngine` (`weAuto`,
  `weSystem`, `weKit`) and `webEngine` choose; `weAuto` stays the kit's on
  desktops and the system's in an Android app. `src/retroui/webnative.nim`
  and one file per system.
- **The page and the app talk both ways**, as Qt's web view does through its
  web channel, without a bridge object: `retro.post(text)` in the page's
  scripts comes in `WebEvent.messages`; `webPost(key, text)` sends a
  `retro` event to the page (`addEventListener("retro", e => e.detail)`);
  `webRun(key, js)` runs a script and its answer, as JSON, or the error it
  raised, comes in `WebEvent.results` with the number `webRun` returned.
  Also new: `webGoForward`, `webStop`, `webAllow(key, hosts)` (other hosts
  are kept from the page and listed in `WebEvent.blocked`, for the app to
  open in the browser if it wants), `webZoom(key, zoom)`, and
  `WebEvent.canGoForward` and `native`. Android's web view does all of it
  too (`tools/android/RetroWeb.java`). The engines' developer tools are off
  unless `RETRO_WEB_TOOLS=1`.
- The system's view hides under the app's menus and dialogs and shows again
  after them; the widget shows the page's title meanwhile. It is no longer
  loaded again when it only moves or is zoomed (Android's too). Relative,
  `./` and `~` paths are given to the engines as whole paths.
- **The keyboard comes back to the app** when its window is clicked while a
  window put inside it (the web view) has it: the X11 and WinAPI drivers,
  and UIKit, which no longer takes the keys back from such a view on every
  frame (uirelays; `winWindow` gives the WinAPI driver's window).
- **Retro Designer builds in Termux.** Termux's Nim 2.4 has `dist/checksums`
  but not `dist/nimony`; 0.27.1 fetched nimony into its copy of the
  compiler's sources but left checksums out of it, and stopped at
  `ast2nif.nim: cannot open file: ../dist/checksums/src/checksums/sha1`. Now
  the copy takes the `dist` folders the system has, fetches the ones it has
  not, and fetches a folder again when the parser still misses a file of it.
  A copy left by 0.27.1 is made again by itself. Retro Designer draws a web
  view the kit's way, whatever `RETRO_WEB` says.
- Docs: the controls guide had `webView` as a window of its own on
  desktops; it now has a `webView` section with all its commands and a
  picture. The syntax study has a new form, "A web page, and its scripts",
  and counts 303 controls. README "Web and HTML", BUILDING.md (what each
  system needs for the web view), the skill and llms.txt follow.
- Retro Gallery and the small examples are 0.28.0. The Gallery's HTML page
  has a System engine box, and its web page a button whose script says
  hello to the app.

## 0.27.1

- **Retro Designer builds with Nim 2.4 as Termux packages it.** Nim 2.4's
  compiler sources import two folders of its `dist` (nimony and checksums)
  that Termux's `nim` leaves out, so `retrokit designer` stopped at
  `cannot open file: ../dist/nimony/src/lib/nifpools`. `retrokit` now checks
  that Nim's parser builds from the sources it found before it builds the
  designer; when those folders are missing it copies the sources into its
  cache and fetches them with git at the commits that Nim version pins
  (its `koch.nim`), once. It looks for the sources only when it builds, so
  the designer starts as quickly as before. `retrokit doctor` says what the
  designer needs; `tests/test_designer.nims` finds the completed sources too.
- Retro Gallery and the small examples are 0.27.1.

## 0.27.0

- **Retro Designer.** `retrokit designer app.nim` opens your `.nim` file in
  the kit's visual designer, in the manner of Qt Designer: the file's
  windows drawn with the real controls; the Widget Box with every control of
  the guide (dropped with the variables and the imports it needs); the
  Object Tree; the chosen control's properties, its event, the file's
  variables. Drop controls, drag them, put them in rows, columns, groups,
  panels, cards and forms and take them out again, cut, copy, paste,
  duplicate, delete, undo; set properties, add events, rename variables;
  drag the window's corner to its size. Every change is written into the
  same file as Nim, touching only the lines that changed -- no form file, no
  generated code -- and the file is read again before a change is kept. The
  windows are found by themselves: `app` blocks, `while beginFrame()`
  windows, and every proc that draws (drawn where a window calls it);
  dialogs are listed under their window and shown open over it, a menu opens
  when one of its items is chosen, the tab or `case` arm of what is chosen is
  shown. F5 previews the window working, in each look (touch, dark, right to
  left). It is purely a designer: **Edit Code** gives the file to your editor
  at the control's code and takes it back when the editor closes, and only
  one of the two has the file at a time (a `.NAME.lock` beside it; the file
  read-only for others on Linux, macOS, BSD and Termux, held on Windows; a
  lock left by a designer that is gone is taken over). It builds itself the
  first time, for your computer and your Nim (the compiler's sources, or
  nimble's `compiler` package), on Windows, macOS, Linux/BSD and Termux.
  docs/designer.md; `src/retrodesigner/`; `tools/gendesigner.py` makes its
  registry from the API; `tests/test_designer.nim`.
- **A window in the window.** `windowBox(rect): body` lays `body` out as a
  window of its own at a rectangle -- its menu bar, tool bars and status bar
  along the rectangle's edges, its dialogs centred in it and its menus kept
  in it (`ui.winX`, `ui.winY`; `screenClip` / `setScreenClip` for what a
  pushed layer is clipped to). `inert: body` draws without input: its
  controls take no mouse, finger or key, and a dialog or menu in it does not
  take the window's input. `showMenu(["&File", "Sub"])` / `hideMenu` open a
  menu bar's menu (and a submenu) as if they were clicked: a tour, a guide's
  picture. `ui.measuring` with `notePlaced` tells where things were drawn
  (cells, bars, menus and their rows, dialogs, tree rows); `peekId` the id
  a widget will take.
- A list box scrolls to its selection when the app changes it, as the tree
  does.
- Retro Gallery and the small examples are 0.27.0.

## 0.26.1

- The Cocoa driver's backend builds on its own again (the uirelays tests
  compile it as plain Objective-C, without the Nim side): the two calls it
  makes into the program for VoiceOver have weak stand-ins that do nothing,
  and the program's own take their place when it is linked.
- Retro Gallery and the small examples are 0.26.1.

## 0.26.0

- **Screen readers, on every platform.** Orca on Linux and BSD (AT-SPI,
  spoken to over D-Bus by the kit itself: no library to link or install),
  NVDA, JAWS and Narrator on Windows (UI Automation), VoiceOver on macOS and
  iOS, TalkBack on Android read every control: what it is, its name (a
  label names the box after it: `label "&Name:"; edit name`), its value and
  state, where it is in its list, and the keyboard focus as it moves. They
  also do what their user asks: press a button, a menu, an item; check a
  box; put text in a box; move a slider or a spin box; move the focus.
  The grid is read as a table (its headers, the rows in view, their
  cells), the property grid as names and values, the tree and the tree grid
  with each item's depth and whether it is open, charts by their title,
  kind and series and the point the keys are on; the check list, the
  calendar's days, the icon view, the column view, document, palette and
  docked panels' tabs, switches, segmented buttons, chips, ratings, range
  sliders, knobs, menu and split buttons, the board's lanes and cards, the
  Gantt chart, the agenda, the org chart, KPI tiles, the drive and path
  bars, windows in the window, the About box; Markdown, HTML and the rich
  editor as their text; maps, 3D, PDF, reports, video and photo views as
  pictures. The tree is made only while a screen reader listens: without
  one nothing of it runs. For what an app draws itself: `accessNode`
  (`arImage`, `arLabel`, `arButton`...), `accessBegin` / `accessEnd`,
  `accessRange`, `accessItem`, `accessName` (an icon-only button);
  `accessible()`; `RETRO_ACCESS=1` makes the tree to try it.
  `uirelays/access` (generic), `uirelays/dbus`, `uirelays/atspi`, the WinAPI
  driver's `winuia`, the Cocoa and UIKit drivers, `RetroAccess.java`.
- **Input methods.** What a Chinese, Japanese or Korean input method (or a
  phone keyboard's word) is composing is drawn in the text box at the
  caret, underlined, and typed once it is settled: X11 (XIM, in place;
  else at the caret), Windows (IMM, in place), macOS (marked text), GTK 4
  (preedit), Android (an input connection of the kit's own,
  `RetroInput.java`). `TextEditingEvent` (`composing`; its caret in `x`)
  and `ui.composing`. SDL 2, SDL 3 and iOS show it in the input method's
  own window still.
- **Frames go straight to the screen.** X11 draws into memory it shares
  with the X server (MIT-SHM: libXext loaded when it is there; in Termux
  libandroid-shmem) and puts only the tiles that changed; Windows draws into
  a DIB section and paints only the rectangles that changed; macOS asks to
  draw only what changed. No copy of the frame is made: resizing a window at
  1080p costs less than half of what it did. For drivers: `SurfaceRelays`
  (`lockSurface`, `presentSurface`) in `uirelays/screen`; `RETRO_SURFACE=0`
  draws the old way.
- **A frame that changes nothing takes no memory.** No string, seq or
  closure is made while the controls are drawn (the gallery: 130
  allocations a frame before, none now; a grid page 277 before, 217 now;
  Retro Files 268 before, 152 now). Hello takes 7.1 MB (9.7 before), 14.6 MB
  at 1080p (17.5 before): half of what iced or Slint drawing on the CPU
  take, a sixth of their GPU paths (`tools/compare`). The 255 pixel icons are unpacked one by one when
  one is drawn (`setPixelIconSource`).
- **Fractional scaling follows the monitor.** On X11 the window takes the
  scale of the monitor it is on (RandR, every output), and again when it
  is moved to another, as on Windows and macOS. At 125 %, 150 %, 175 %...
  controls and text are the size the scale asks for; lines stay on whole
  pixels.
- **CPU, GPU or automatic**: automatic (the default) still draws with the
  GPU when it is a real one and on the CPU when OpenGL is a software one (a
  VM, a remote desktop, Termux:X11), now into the shared memory above.
- `tools/compare/`: the same Hello in egui, iced and Slint, and
  `compare.sh` measuring them and the kit the same way (memory, size,
  threads, CPU idle, resizing, hovering).
- Tests: `test_access` (the tree, the requests, every control),
  `test_atspi` (Orca's side on a real X server and AT-SPI bus),
  `test_uia` (Windows, under Wine), `test_scale`, `test_shm`; the Android
  mock checks composing and the keys.
- Retro Gallery, Retro Files and HR Book give their own drawings to screen
  readers (the canvas, the colors, the web view, the lock screen); the
  examples are 0.26.0.

## 0.25.0

- **`retrokit run --watch`: see each change as you save, on any desktop.**
  It builds the app again whenever a `.nim` file in its folder (or two
  levels below: hidden folders, caches and links to folders left out) is
  saved, starts the new one where the window was, then closes the one
  before, so the window never goes blank. The same on Windows, macOS, Linux
  (any window manager, or none) and Termux, where `--live` is `--window` and
  `--watch` together. Only what changed is compiled again (the compiler's
  usual cache): about 4 seconds from a save to the new window, most of it
  Nim reading the kit. Code that does not build leaves the window running
  what it had, with the compiler's message; an app that crashes starts again
  with the next save; closing the window ends it. The app's variables start
  fresh each time.
- **The window keeps its place between runs**: `RETRO_WINDOW_STATE` names a
  file where the driver keeps where the window's inside is and the size the
  user gave it (unless the app now asks for another size), and `--watch`
  gives each run the same one. X11 (with a window manager: said as the
  user's place, StaticGravity; without: on the desktop of `--window`),
  Windows, macOS, SDL 2 and SDL 3 do it; GTK 4 and Siwin cannot place a
  window. `keptWindowPlace` and `keepWindowPlace` in `uirelays/services`.
- **The window stays in view when the screen changes size** on the desktop
  of `--window` -- the tablet turns, Termux:X11's window is made floating or
  sized: it keeps its middle where it was in proportion, is made smaller
  while the screen is, gets its size again once there is room; maximized,
  it takes the new screen.
- `test_retrokit`: run's options, what `--watch` watches.
- Retro Gallery and the small examples are 0.25.0.

## 0.24.0

- **The syntax, studied: [docs/syntax.md](docs/syntax.md).** The whole way
  of writing an app, every form of it as a small program with a picture of
  what it draws: what each number in `row([50, -1, 0, -2])` gives (the
  pictures measure the widths in red), binding, events, containers, forms,
  menus, dialogs, message boxes, ids in loops, shortcuts, time; a frame step
  by step; how the syntax is built and why it is easy to follow; the rules
  that prevent most mistakes, shown; and a whole app that stays easy to
  read. The README links it first. Its pictures are made by
  `tools/syntaxshots` from the very programs the page shows (`sh
  tools/syntaxshots/make.sh`, which also checks the page's code is theirs).
- **`retrokit run --window`: an app as a desktop window on Termux:X11.**
  With no window manager the toolkit draws a desktop (the 3.1 teal) over the
  screen and opens the app on it at its own size, grown by the tablet's
  density, in the middle, in its 3.1 frame: moved by its title bar, sized by
  its border or its grip, maximized, its control menu; keys go to it, also
  after a tap on the desktop; the desktop follows the tablet when it turns.
  It is `RETRO_WINDOW=1` for any program built with the kit (on a bare X
  server too); with a window manager it gives the 3.1 frame. `retrokit run`
  also takes `--scale:N` (everything and the window N %), `--size:WxH` and
  `--theme:NAME`, before or after the file; the rest goes to the compiler.
- **The 3.1 frame has a size grip** in its bottom right corner (the bottom
  left right to left): drag it with the mouse or a finger to size the
  window, on every platform the frame is drawn. A status bar leaves it its
  end, the window's scroll bars stop short of it; `sizeGrip()` says where it
  is. The frame takes the theme's colors and follows the user's theme.
- **`resizable = false`** (`app`'s option; `setResizable`, `resizable()`):
  a window that keeps its size. The 3.1 frame has no sizing border to drag
  (the plain band of 3.1's dialogs), no maximize button and no grip; a double
  click on its title bar does not maximize it; its control menu has Size and
  Maximize grayed. The system's frame is told the same through the new
  `FrameRelays.setResizable`: Windows drops the sizing border and the
  maximize box, macOS the resize edges and the zoom button, X11 window
  managers get the same least and largest size, GTK 4 and SDL 2 / SDL 3
  make the window fixed.
- `RETRO_SCALE` (and `app`'s `scale`) make the window larger with
  everything in it, so it all still fits.
- `test_frame`: the grip (where it is, what a press on it does, its ridges)
  and a window that keeps its size.
- Retro Gallery and the small examples are 0.24.0.

## 0.23.0

- **`retroui/omemo`: end-to-end encryption for chat**, as Conversations,
  Monal, Gajim, Dino and Siskin do it: OMEMO 0.3
  (eu.siacs.conversations.axolotl), the Signal protocol underneath -- X3DH
  to begin a session from the keys a device published, then the double
  ratchet, a new key for every message, messages that come late or out of
  order opened. Each device has an identity (XEdDSA: its X25519 key
  published, its signatures Ed25519's), a signed key and 100 one-time keys,
  kept in one file readable by you alone; a one-time key used is replaced
  and published again. Its devices' list and keys go to the server (PEP),
  others' are fetched when needed; a message waits for them and goes to
  each device of the other one and your own others (`omemoSend`, then
  onSent or onFailed). Trust is blind until you verify a device
  (`omemoTrust`, the fingerprints with `omemoFingerprint` and
  `fingerprint`); a device whose key changes is not trusted. Files are
  locked as the apps do it (XEP-0454: `encryptFile`, `aesgcmUrl`,
  `decryptFile`). The cryptography is OpenSSL's libcrypto (1.1.1 or
  later), loaded when needed (`omemoAvailable`). Tested against
  python-omemo's oldmemo (the libsignal-compatible one) over a server:
  sessions begun from either side, answers, restarts.
- `retroui/xmpp`: `xeStanza` -- the answer to an iq whose id starts "q-",
  whole, and the server's pubsub notices; `raw`, an encrypted message's
  XML (live and from the archive); a message with no words but encrypted
  comes too; the disco answer says it follows OMEMO's device lists.
- **Retro Communicator 1.2: encrypted talks.** The lock button in a talk:
  on by itself when the other one's app has OMEMO (off again by a click,
  remembered), locked lines show a green lock, a message that could not go
  encrypted says so and is not sent in the clear. Files and voice messages
  in an encrypted talk are locked before they go (aesgcm://), and the ones
  that come are opened here. Info shows the other one's devices with their
  fingerprints (Verified, Don't Trust), My Profile this device's.
- `test_omemo`: the RFCs' vectors, XEdDSA, two devices talking, trust, files.
- Retro Gallery and the small examples are 0.23.0.

## 0.22.0

- **`retroui/xmpp`: the server's history (the message archive, XEP-0313).**
  xeServices says "archive" when the account's server keeps one;
  `askArchive` asks it for a page -- with someone or everyone, after or
  before a message, the latest, or since a time -- and the messages come
  as `xeArchived` (yours and theirs, in the order they were said, with
  `mine` and their `archiveId`), then `xeArchiveDone` with the last one's
  id for the next page and whether that was all. A message that comes as
  it is said carries its `archiveId` too (the server's stanza-id), so an
  app keeps each once. An archive's answer from anyone but the account's
  own server is left out.
- **Retro Communicator 1.1: the history synced, and voice messages.**
  Signing on brings in what was said while it was off -- from your phone,
  your other computer, or to them -- from the server's archive (the first
  time on a device, the last 30 days), a page at a time, each line once,
  in the order said; a new talk with nobody's log here starts with the
  last 50 of the archive, and **Earlier messages** at the top of a talk
  goes further back. The microphone button records a voice message
  (Termux:API's microphone on a phone; PulseAudio or ALSA on Linux, made
  AAC by ffmpeg where it is) and sends it as a file, as Conversations,
  Monal and the others do; a voice message that comes shows **Play**, is
  fetched once and played (the system's sound, or mpv or ffplay). It ends
  by itself after five minutes; Cancel lets it go. Times from the server
  show in this device's time zone.
- `test_xmpp`: a session with a small server of the test's own -- signing
  on, the archive found, a page taken in order, a forged answer left out.
- Retro Gallery and the small examples are 0.22.0.

## 0.21.2

- **Markdown in Arabic reads right to left:** a list item whose first words
  are Arabic (Hebrew...) has its bullet, number or task box at the right and
  its text from there; a quote in Arabic has its bar at the right; a table
  whose first words are Arabic has its first column at the right, its cells
  from the right (a `:---` column is the start side, `---:` the end), and,
  narrower than the page, sits at the right. The paragraphs were already
  right to left; now all of a help page in Arabic is.
- A table's Arabic header in bold no longer wraps where it fits: its cells
  are measured word by word, as its lines are made.
- Retro Gallery and the small examples are 0.21.2.

## 0.21.1

- **Retro Communicator's windows complete on tablets:** a room's window
  shows the talk and who is in the room side by side, with the message
  box and Send under them (the list went below the talk and pushed them off
  the window); the Friends window's state chooser (Available, Away, Busy,
  Invisible) and a talk's Send a file and Info buttons keep their room
  beside a long name or address instead of slipping off the side. The
  windows open at the interface's size (larger on a tablet), inside the
  area.
- The skill's common mistakes: a `col` in a plain `row` takes all the room
  left -- give the row its widths.
- Retro Gallery and the small examples are 0.21.1.

## 0.21.0

- **`retroui/xmpp`: chat on XMPP (Jabber).** An account on any public
  server -- nobody's to run -- with what a messenger needs: signing on
  (STARTTLS, SASL PLAIN), the contact list and its groups, presence and
  status notes, messages with typing notifications and delivery receipts,
  the messages you send from another device (carbons), asking to add
  someone and answering who asks, profiles (vCard, with a picture), chat
  rooms (MUC), files (HTTP upload) and making an account from inside the
  app where the server allows it (in-band registration). The server is
  found by its SRV record (DNS over HTTPS through `retroui/http`). The
  connection runs on a thread of its own; the app takes what came with
  `xmppEvents()` each frame. Build with `-d:ssl` (OpenSSL, loaded at run
  time). In Termux and on Android before 9, where bionic has no `glob`
  (std/net looks for the certificate authorities with it), the module
  brings its own (`androidglob.c`).
- **Retro Communicator** (`examples/communicator.nim`, `nimble
  communicator`): an instant messenger in the look of 1999 on it -- sign
  on or make an account, the friends list with groups (folded), who is
  there, away or busy and their notes, a search; a window for each talk
  with typing and Delivered; rooms with who is in them; away messages
  answered once per talk; your profile with a picture and a QR code to add
  you; files and pictures sent; requests to accept; the sounds of a door,
  a message in and out; notifications; history kept per friend; the
  password in the system's keyring when you ask.
- **Notepad prints to PDF** (File > Print to PDF, Ctrl+P), on A4 pages in
  FreeMono, through `retroui/report`. Ctrl+O and Ctrl+S work as keys too.
- The icons of minimized windows in the window (MDI) show their titles in
  the interface's language (`tr`), as their title bars do.
- Retro Gallery and the small examples are 0.21.0.

## 0.20.8

- **Retro Files opens the folder it is given**: `retro-files ~/Pictures`
  (or a file: its folder) starts there -- a desktop's "open this folder",
  Retro Desktop's Android Files.
- Retro Gallery and the small examples are 0.20.8.

## 0.20.7

- **Cursors at the screen's size on X11.** The X cursor font has one size,
  16 pixels -- a speck on a 2K tablet in Termux:X11 or on a 4K monitor.
  When the screen is at 150% or more, the X11 driver draws its cursors
  itself in the classic shapes (the arrow, the I-beam, the hourglass, the
  hand, the cross, the sizing arrows, the four-way arrow), each pixel a
  square of the screen's scale, and keeps one of each instead of making a
  new cursor at every change. `x11DrawnCursors` (1 always, 0 never, -1 the
  screen decides) and `x11ClassicCursor` for a window manager's own
  windows; `classicCursorArt` gives the drawings (Retro Desktop writes them
  as a cursor theme for other programs).
- Retro Gallery and the small examples are 0.20.7.

## 0.20.6

- **A window manager on the app's own X connection.** The X11 driver hands
  every event it takes off the queue to `x11EventHook` first (an `XEvent*`;
  true: it was the hook's), and gives the connection and its window
  (`x11Display`, `x11Window`); `x11Wake` runs a frame when the hook changed
  something the window shows. With them a Retro Nim UI program can manage
  other programs' windows -- I use them for
  [Retro Desktop](https://github.com/foxoman/retrodesktop), a 3.1 desktop
  for Termux and Linux.
- **`_NET_WM_PID` and `WM_CLIENT_MACHINE`** on every X11 window: a task
  list shows how much memory the program takes and can end one that hangs.
- **Termux:X11 in front only when it has to be:** with a window manager on
  the server (a desktop), a program started in Termux opens without
  bringing the Termux:X11 app forward again (`am start` takes Android about
  a second).
- **`MdiWindow.noPin`:** a window in the window with no pin in its title bar
  and no "Always on Top" in its menus -- Program Manager's groups, as 3.1
  had them.
- Retro Gallery and the small examples are 0.20.6.

## 0.20.5

- **Termux:X11 by itself.** A program run in Termux starts Termux:X11's
  server when none is running (`termux-x11 :0`, `DISPLAY=:0` when unset)
  and brings the Termux:X11 app to the front: `nim c -r app.nim` is all
  it takes. With no window manager there, the window fills the screen and
  follows it when the tablet turns, as an Android app does; with one
  (openbox, xfce...), windows are ordinary ones.
- Retro Gallery and the small examples are 0.20.5.

## 0.20.4

- **Termux:X11 at the screen's size.** An X server on Android draws on the
  device's own pixels and says 96 dpi, so apps came up tiny on a 2K or
  2.8K tablet. In Termux the X11 driver now takes Android's own density
  (`ro.sf.lcd_density`, 160 a plain screen's: 320 is 200 %), after
  `Xft.dpi`, `GDK_SCALE` and `QT_SCALE_FACTOR`; `RETRO_SCALE=150` (or Ctrl
  + / -) sets it by hand.
- Retro Gallery and the small examples are 0.20.4.

## 0.20.3

- **Apps run in Termux, on Termux:X11.** In Termux, Nim builds for
  Android, and the kit took every such build for an APK: a program run
  from the shell waited for an Android activity that never came, and
  nothing showed. Now an APK's library (`--app:lib`, what `retroapk`
  makes) gets Android's own driver, and a program run from the shell the
  X11 driver, with files, links and services as on Linux and drawing on
  the CPU (Android's own EGL knows no X11 windows, so it is not loaded
  there). `uirelays/target`: `androidApp` and `androidShell`. Steps in
  BUILDING.md, "A desktop app in Termux".
- **An editor's check passes:** the kit's own `=destroy` hooks
  (`mediaaudio`, `oauth`, `db`) take `var` under `--mm:refc`, as that mode
  asks -- `nim check` with refc (as some editors run it) failed on them.
  Checked with Nim 2.4.0 as well as 2.2.
- Retro Gallery and the small examples are 0.20.3.

## 0.20.2

- **Retro Board 1.3.3: bigger words.** The letters on the board are
  twice as big, as Excalidraw's beside the shapes: S, M, L and XL are 38,
  48, 68 and 86 page units (were 18, 24, 36, 44; a unit is a screen dot at
  100 % on a tablet). Boards saved before (`version` 1) keep their words as
  they were drawn (`Shape.scale`) until a size is chosen; labels of
  shapes and arrows follow `scale` as text does.
- **The kit's own text is 12 pixels per em again** (15 on phones), as in
  0.20.0: 0.20.1's bigger text (13.5) was meant for the board's words,
  not the controls. `DesktopTextEm` and `TouchTextEm` stay, with those
  values; `DesktopMetrics` and `TouchMetrics` match them.
- Retro Gallery and the small examples are 0.20.2.

## 0.20.1

- **GitHub releases carry the apps.** The Release workflow, on a `v...`
  tag or by hand (Actions > Release > Run workflow), builds Retro
  Gallery, Files, Photo, Board and Mail for Linux (AppImage), Windows
  (.exe), Android (APK) and macOS (.app) and puts them on the release.
- **uirelays brought up to date** with nim-lang/uirelays master
  (`cb82378`, merged on the `uirelays` branch): KeySlash on X11 (it was
  already there in the kit's translation, now one case), precise wheel
  lines for touchpads (`Event.preciseLines`, `wheelLines`), the figdraw
  driver's clips and scrolling. It stays inside the package: `nimble
  install retroui` brings it, nothing else to download.
- **Docked panels' tabs keep their labels whole** (less room around them,
  then a size smaller) before cutting them short.
- Fixed: CI's Android driver test (a fake Android) lacked
  `AMotionEvent_getMetaState`, which the driver now reads; it takes
  Android's headers from the sysroot `retroapk` carries, no NDK needed.
- The kit's text was 13.5 pixels per em in this release (back to 12 in
  0.20.2).

## 0.20.0

- **The package is `retroui`** (github.com/foxoman/retroui): `nimble install
  retroui`, `import retroui`, `import retroui/report`... (`retroui.nimble`,
  `src/retroui.nim`, `src/retroui/`). An app of before changes `retro` to
  `retroui` in its imports; the tools keep their names (`retroapk`,
  `retroios`, `retrokit`), and so do the settings folders (`~/.retro`).
- **The examples are built only when asked**, one at a time: `nimble
  photo`, `nimble photoexe`, or any app of the table with `RETRO_APP=...
  nimble exe` / `appapk` / `appimage` / `macapp`; CI compiles the
  examples only when run by hand. **HR Book** joins them: employee records of
  several hotels, sealed with a PIN, smart Excel import, letters, charts.
- **For AI agents and their users:** `skills/retroui/SKILL.md` (building
  apps with the kit), `AGENTS.md` and `CLAUDE.md` (rules for changing it),
  `llms.txt`.
- **Menus answer at once.** A row under the pointer takes over the moment
  the pointer moves down or up the menu; only on its way to an open
  submenu (inside the triangle from the pointer to the submenu's edge) do
  the rows it crosses wait, and a rest of 300 ms there gives the row the
  menu. Long menus (Retro Photo's) no longer feel slow.
- **CSV written as well as read:** `writeCsv(path, table)`, `toCsv`,
  `csvLine`, `csvField` (`retroui/charts`): quoted only where needed,
  CRLF lines; `parseCsv` reads them back to the same table.
- **`numberEdit` and `intEdit`:** clicking or tabbing into one selects its
  text, so typing replaces the number; a value the app changes while the
  box has the focus shows at once.
- **BUILDING.md** covers the desktop too: Windows from Windows, Linux or
  macOS (MinGW), its icon and version, macOS `.app`s, Linux AppImages.
- Fixed: `retrokit new` made apps that imported `retro` (now `retroui`).
- **The apps, with the new text, menus and frame:** Retro Photo 4.9.3,
  Retro Files 3.3.3, Retro Mail 1.0.4, Retro Board 1.3.2 (its About box
  no longer shows the credit twice), HR Book 0.1.

- **GNU FreeFont is the kit's text: FreeSans the default, FreeSerif and
  FreeMono beside it, each in its regular, bold, italic (oblique) and bold
  italic.** `UiFont` is now `ufSans` (the default), `ufSerif`, `ufMono`
  and `ufFile`; `TextStyle.italic` and bold italic draw the
  fonts' own italics (no slanted copies), `mono` text is FreeMono,
  `TextStyle.serif` (and serif families in HTML, the canvas and
  documents) FreeSerif. **Arabic everywhere:** FreeSans's Arabic is
  FreeSerif's (bold: FreeSerif Bold's), FreeMono draws its own in its
  regular, a font file without Arabic gets FreeSerif's; joined, lam-alef,
  bidi and mirroring as before -- in text boxes, the rich editor,
  `htmlView`, the canvas, PDF and reports. Documents (`retroui/textengine`)
  set Arabic by FreeSerif's OpenType tables instead of Amiri's; a document
  naming a font the kit had before is drawn in its FreeFont like (Amiri:
  FreeSerif, DejaVu Sans: FreeSans).
  - **Gone:** MS W98 UI (+HD), Retro Sans (+Arabic, HD, its bitmaps:
    `font.nim`, `unifontar.nim`), Kawkab Mono, Fixedsys Excelsior (+HD),
    Open Sans, DejaVu Sans and Mono, Amiri, their generators and licences,
    and `-d:retroNoW98`, `-d:retroNoKawkab`, `-d:retroNoFixedsys`,
    `-d:retroNoOpenSans`. The icon font and Retro Board's handwriting
    fonts stay. `ufW98`, `ufRetro`, `ufSmooth`, `ufOpenSans` (FreeSans) and
    `ufKawkab`, `ufFixedsys` (FreeMono) compile for this release as
    deprecated aliases; `setPixelFont` and `usesPixelFont` are deprecated;
    `setHdText` now only smooths pixel icons and small marks on HD screens.
    Retro Board's "Retro" font slot is FreeSerif Italic (the name kept for
    saved boards).
  - **The look of a font file of before:** the letters are drawn in gray
    as Retro Photo 4.9 drew FreeSans from a file -- the heights on whole
    pixels, the strokes as the font has them (not narrowed to a pixel:
    FreeSans keeps its weight), the font's line gap in every line, small
    text's light gamma (1.2); FreeMono's thin strokes darkened at small
    sizes. **Sharp text** is a choice (`setSubpixelText`, "Text edges" in
    `appearanceSettings`, `RETRO_TEXT=sharp`): the screen's red, green and
    blue strips, three times as fine across, as ClearType, the stems fitted
    to the pixels (CPU and GPU; off by default everywhere).
  - **Size:** `tools/genfreefont.py` cuts the twelve fonts to what an app
    needs (Latin, Greek, Cyrillic, Hebrew, Arabic, punctuation and
    symbols; no TrueType hinting): 0.94 MB compressed in every app, where
    the fonts before took 0.96 MB (a "hello" grows 16 KB); apps with
    `retroui/textengine` lose Amiri's 0.21 MB (Retro Board: 4.92 to 4.69 MB).
  - **Crisp at every scale:** the zones (baseline, x-height, cap height)
    on whole pixels for every face (stems fitted to the pixels too in
    Sharp text), thin faces darkened at small sizes (FreeMono), kerning
    read from GPOS (most fonts of today kern only there; FreeFont's legacy
    `kern` tables are dropped), a style a font lacks made bold or slanted
    as FreeType does (its outline emboldened, the letters wider). Line
    height, baseline and the controls' sizes come from FreeSans with its
    line gap (a 15-pixel line at 12).
  - Settings: "look.fontv" is 3; a font stored before (MS W98 UI, Kawkab
    Mono...) is FreeSans now, a font file stays one; `uiFontKey` words are
    "sans", "serif", "mono", "file" (the old ones still read).
    `RetroFontCredit` is the About box's credit for the fonts.
- **A font file of the user's, more kinds.** `appearanceSettings` offers
  FreeSans, FreeSerif, FreeMono and a font file. `.ttc` collections are
  read (`sfntOf` gives one face as a file), a font file's italic and bold
  italic are found beside it (`styleBeside`), `setUiFontFile` takes all
  four styles; documents draw variable fonts at the weight asked for.
- Fixed: `noKerning` in `retroui/textengine` turned off only the legacy
  kerning, not a font's GPOS kerning.
- **Right-to-left text, by the whole Unicode bidi algorithm.** The
  explicit embeddings, overrides and isolates (U+202A..202E,
  U+2066..2069) work, and every case of Unicode's conformance tests
  passes (BidiTest.txt, BidiCharacterTest.txt; 40 % and 99.7 % before);
  more of Unicode's classes, brackets and mirror images. The zero width
  non-joiner and joiner, the word joiner and the byte order mark no
  longer split a run (a Persian می‌خواهم in Latin text reads as one word),
  and joining follows Unicode (the direction marks let it through, the
  isolates break it). New: `plainLetters`, `joinsAt`, `shownRtl`.
  - **Text boxes and the rich editor:** the caret goes through a line as
    it reads (Left goes on in an Arabic line), a letter and its vowels are
    one step (Backspace takes a vowel off, Delete a letter with its
    vowels), and it sits where the next letter typed goes when Latin and
    Arabic meet; a selection of mixed text is drawn where its parts are;
    pasted joined shapes come in as letters; a word styled in its middle
    keeps its letters joined. `htmlView` keeps the joiners in its words.
  - **The Arabic interface** mirrors the frame, menus, lists and scroll
    bars, not the text being read or typed: text boxes, the rich editor,
    Markdown and HTML views keep their own directions, and charts, the
    map and the media controls their sides (they were mirrored: a caret
    at the wrong end, a chart's months backwards, a map's mouse across).
  - **PDF:** a line with right-to-left text carries its text as written
    (`/ActualText`: reading order, the letters, a zero width non-joiner
    kept), and every glyph maps to its letters, not their joined shapes;
    `lang` (BCP 47; "ar" by itself when the first text is Arabic) and
    right-to-left page order. `pageText` honours `/ActualText` and reads
    Arabic in reading order from other files too, whether they have its
    glyphs as they stand or as they read.
  - **Excel:** `XlsxSheet.direction` -- a sheet whose first letters are
    Arabic opens right to left (`sdAuto`), or as said; `readXlsx` gives a
    sheet's own.
- **The window's frame is always the user's choice.** In every app, with
  nothing to write: the Windows 3.1 frame's control menu has **Windows' Own
  Frame** (elsewhere **Desktop's Own Frame**), and on Windows the system's
  frame gets **Windows 3.1 Frame** in its system menu (Alt+Space, the title
  bar's icon). The choice is kept for the app (`window.ini` in its data
  folder) and wins over the frame it was built with. `chooseClassicFrame`,
  `keptFrame`, `userFrameChoice`, `appIdent`; `storeAppearance` no longer
  keeps the frame (a kept one is brought over once).
- **The 3.1 frame on every desktop, and the way back from the system's:**
  - macOS: **Windows 3.1 Frame** in the menu bar's **Window** menu (there
    with either frame); the control menu's Move and Size with the arrow
    keys (Return keeps, Esc puts back).
  - X11 (Linux, the BSDs, Wayland desktops through XWayland): with no
    window manager, or one without EWMH, the driver itself moves, sizes
    (the pointer or the arrow keys) and maximizes the window. The window
    manager keeps its own menu: `appearanceSettings` (**Window**) is the
    way back to the 3.1 frame there.
  - Wayland's own windows: the GTK 4 driver (undecorated; moved and sized
    by the compositor from the press; the arrow keys on X11 only) and the
    SDL 3 and SDL 2 drivers (borderless; SDL's hit test, from
    `windowPartAt`: no arrow keys, and a double click on the title bar
    maximizes on Windows only). Siwin too (not on macOS; on Windows the
    frame chosen is the next window's). Minimize for SDL and GTK 4.
  - The system menu's item is checked while the 3.1 frame is on; a window
    that cannot have the system's frame back keeps the 3.1 one;
    `appearanceSettings` leaves the choice out with `userFrame = false`.
  - X11: focus moving to a window inside the app's no longer draws its
    title bar inactive.
- **`app` takes every option by name:** `theme`, `frame` (`wfAsBuilt`,
  `wfSystem`, `wfClassic`), `userFrame`, `gpu`, `zoom`, `scale`, `font`,
  `id`, `icon`, `look` (the look the user picks kept in those settings:
  brought back at the start, kept as it changes). A misspelled option is a
  compile error that lists them. `openApp`, `closeApp`, `keepLook`,
  `noteLookChanged`, `lookChanged`.
- **Faster, the same pixels:**
  - Typing in a long `editArea` about 50 times faster (only the changed
    lines are wrapped again).
  - Charts on the GPU: 2.7 s to 28 ms a frame.
  - The GPU keeps the frame in a texture and redraws only what changed
    (hovering, typing); `RETRO_GPU_KEEP=0` turns it off.
  - About 60 % fewer allocations a frame; text measured without copies;
    shapes' buffers reused.
  - A fast wheel (a notch every frame) scrolls at once instead of stalling.
  - Small changes -- a lit button, a letter typed, a slider -- take half the
    time or less on the CPU (800 x 600: a hover 227 to 98 µs, a value 224 to
    94 µs; a whole frame 343 to 249 µs): each command's box is worked out
    once a frame, tiles are 64 pixels wide (were 256), and a change under
    96 K pixels is drawn on the app's own thread (waking the other cores
    cost more).
  - On the GPU, only what changed is drawn, in up to eight rectangles:
    straight onto the window where it keeps its pixels (EGL's buffer age 1:
    X11 with Mesa), through the kept frame where it holds an older one;
    the system is told what changed (`eglSwapBuffersWithDamage`). Hovering,
    typing, a value: 2.8 to 3.9 times faster with Mesa's software GPU.
  - No memory taken by a frame of the kit's own drawing: rows, labels with
    their `&`, text, fills, the tiles drawn and sent (`tests/test_drawalloc`);
    `idOfLabel` makes a widget's id from its kind and label without a string.
  - Apps built for size (`--opt:size`: `nimble apps`, the packages) compile
    the drawing for speed: their frames twice as fast, for about 50 KB.
- **Linux needs only libX11.** Xft and XRender are loaded when the system
  has them (the system's fonts for scripts the kit's lack, translucent
  fills); without them the app starts and draws as before.
- **Memory:** `dropDrawingCaches` lets go of the glyphs, magnified icons and
  frame buffers the drawing keeps (called when memory is critical and when
  the app goes to the background); glyphs of a size or font no longer used
  are let go of at once. `wakeInShown(rect, ms)`: an animation asks for
  frames only while it can be seen.
- **New in uirelays:** `GpuRelays.gpuBufferAge` and `swapGpuDamage` (X11's
  EGL gives both).
- **Fixed:** keys and letters typed while a frame worked (a picture decoded,
  anything calling `busyTick`) were lost; they are kept for the next
  frames until the busy box shows. The GPU's 3.1 dither (scroll bar
  tracks) could be a pixel off in a frame drawn into the kept texture.
- **Fixed, found with AddressSanitizer, UBSan and LeakSanitizer, the
  fuzzers and Wine:**
  - X11: every app crashed on exit (libXrandr was unloaded too early);
    fonts left open at exit; closing twice is safe.
  - Leaks in PNG reading, the funnel chart's labels and damaged zip
    entries (Nim 2.2.6 compiler issues, worked around).
  - Unaligned reads in deflate and the selection outline.
  - At 150-300 %: list columns, the message box's icon and width, the
    tree's boxes and icons now scale.
  - The Gray theme's back tabs readable; kanban initials fit their badge.
  - Alt+Space and Ctrl+Space no longer press the focused button (Alt+Space
    closed an app whose Quit button had the focus); Alt+Space opens
    Windows' system menu again.
  - A focused widget that is not a stop of Tab (a list taking the keys
    itself) keeps the focus.
  - A banner's buttons wrap instead of running out of the strip; its text
    starts after its icon at any scale.
  - `$RETRO_SCALE` wins over a kept size; `$RETRO_GPU` takes `auto`,
    `gpu`, `cpu` (and `1`, `0`).
- **Hardening** (the tests under AddressSanitizer, UBSan and
  LeakSanitizer again, before the release):
  - Retro Photo's engine: a picture of several layers kept its first
    layer when it was closed (`simpleLayer`, asked each frame: Nim 2.2's
    `return nil` over a `result` already set does not free it) -- the
    layer's pixels stayed in memory for good.
  - Retro Board: a flowchart's next shape (`addConnected`) read its
    arrow's look from memory already freed.
  - JPEG XL and OpenEXR: a damaged file left what was read before it
    failed in memory (readers' results going into fields).
  - The rich editor leaked the pieces of each right-to-left paragraph
    laid out; GIF: the bits after the end code shifted further than a
    number holds (undefined in C).
  - Tests: `test_hardening` keeps the leaks fixed; the mail tests' mock
    server is stopped at exit without touching what was freed;
    `tests/lsan.supp` holds what Nim's runtime keeps for each thread.
- **New:** `readOnly` for `edit` and `editArea` (selected and copied, not
  changed); `peekId` (a widget's id without counting a use). uirelays: an
  item of the app's in the system's menu (`setFrameMenuItem`,
  `frameMenuItemChosen`; Windows, macOS); `windowPartAt`, the app's frame
  for drivers whose system asks before a press (SDL's hit test);
  `frameRelays` for GTK 4, SDL 3, SDL 2 and Siwin.
- Tests: `test_widgetfixes`, `test_hardening`, `test_x11close`;
  `test_frame` (the hit test's parts, the menu item's check mark, a frame
  that cannot come back) and `test_scroll` cover the above.
- The examples are 0.20.0; the gallery keeps its look, its Drawing tab grows
  with the UI's scale, and its tabs' Alt letters no longer clash with the
  menus.

## 0.19.0

- **Retro Mail 1.0.3:**
  - **Print** (File, Print, Ctrl+P): the message as Outlook Express printed
    it -- From, Sent, To, Subject, a line, the text and its pictures --
    seen first, then printed or saved as a PDF.
  - **Properties** (Alt+Enter) with the message's Internet headers, and
    **Message Source** (View, Ctrl+F3), as in Outlook Express; Local Folders
    messages too.
  - **Find Message** (Edit, Ctrl+Shift+F): Outlook Express's dialog -- from,
    to, subject, words, received before and after, an attachment, flagged,
    unread, where to look.
  - **Search Folders:** a search kept in the folder list ("Save as Search
    Folder" over the results), run again each time it is opened.
  - **Newsletters:** Unsubscribe in one click (RFC 8058 one-click, else a
    message to the list's address, else its page), Block Sender (to Junk,
    now and from now on), **Ignore Conversation** (to Deleted Items, with
    its replies as they come).
  - **My Templates** while writing (Insert, or the Templates button): start
    from one, or keep the message being written as one.
  - View, Current View, **Hide Read Messages**; Options, **Read all messages
    in plain text**; pictures from the web: **Trust this sender**.
  - **The sound of new mail** (Options, General): a chime, a ding, the old
    beep or a sound file of your own.
  - Imported newsletters no longer show their style sheet as the preview.
  - **Events and meetings** made, changed and deleted in the calendar, in
    both Microsoft 365 and Gmail: New Event (or a double click on a time),
    a double click on an event to change it, a drag to move it; title,
    start and end or all day, location, attendees (invited by the services
    themselves), a Teams meeting or Google Meet (*Join*), repeat, reminder,
    notes; only this event or the whole series; a meeting you organize is
    cancelled for its attendees when deleted. Message, New Meeting invites
    the people of a message. Google asks for `calendar.events` now (in place
    of `calendar.readonly`): Gmail accounts sign in again once.
  - **New mail while it is closed** (Android): a check of the system every
    15 minutes or so tells it in a notification and keeps the count on the
    icon; mail is told once, by the window or by the check.
- `platform`: `-d:retroAppFont=path/X-Regular.ttf` builds a font into an
  app (its bold found beside it, or `-d:retroAppFontBold`); it is the UI's
  font unless the user picks another. The bold is found when building for
  Windows from Linux too.
- `typeset`: an Arabic letter in its isolated form that a font lacks is
  drawn with the font's plain letter (fonts that map only the plain one).
- **Files dragged out of the window** to the system's file manager, the
  desktop or another program (Windows: OLE; X11: XDND; macOS: a dragging
  session): `fileDragSource(r, paths)` (the files made only once dragged),
  `dragFilesOut`, and `startDrag(..., files = ...)` -- the toolkit's own drag
  becomes the system's when it leaves the window, and comes back.
  uirelays: `startFileDragOut`, `uriListOfFiles`, `hdropOfFiles`. Retro
  Mail: attachments and messages (as .eml files) dragged out.
- **New module** `bgcheck`: work an app does while it is closed -- a check
  the system runs every so often with no window (Android's JobScheduler:
  `onBackgroundCheck`, `scheduleBackgroundCheck`, `inBackgroundCheck`);
  `retroapk --background` adds the job to the APK.
- uirelays (Android): a process started by a job of the system, with no
  activity, runs the app's start for its check; an activity opened later
  carries on from there.

## 0.18.0

- **Retro Mail 1.0.2:**
  - **The list:** beside the reading pane each message takes three lines
    (who and when, the subject and its marks, the tags and the start of
    the text), as Outlook shows it there. Arrange by date, sender, subject,
    size, flag or unread (a click on a column's header; again: the other way
    round); columns as wide as you drag them; the panes keep their sizes.
  - **Many at once:** Ctrl+click, Shift+click, Shift+arrows, Ctrl+A; the
    reading pane then offers what to do with them all. On a phone, a long
    press starts choosing (check boxes, and a bar of actions).
  - **Undo:** a delete, an archive or a move can be taken back for a few
    seconds (the bar at the bottom, or Ctrl+Z); **Undo Send** holds a message
    back 10 seconds (Options: 0 to 30).
  - **Threads:** a message picked inside a thread opens in the conversation
    and comes to the top of the pane; Reply answers that one. A double click
    (or Enter) opens a message in a window of its own, with Previous and Next.
  - **Mouse:** buttons over the row under the mouse (flag, pin, delete); drag
    messages onto a folder (moved), a tag (tagged), Flagged or Pinned.
  - **Keys:** Ctrl+Enter sends, Ctrl+Shift+V moves, Ctrl+Y goes to a folder,
    Ctrl+. and Ctrl+, the next and previous message, F6 the next pane,
    letters jump to a sender, Alt+Q "Tell me what you want to do"
    (every command by name); Help, Keyboard Shortcuts lists them.
  - **Workflow:** Quick Steps (several actions in one: Message, Quick Steps),
    Sweep (everything from one sender, now and from now on), Follow Up (a
    flag with a day, and a reminder when it comes), Message Rules (as
    Outlook Express had them: applied to mail as it comes, every account),
    meeting invitations answered in the message (Accept, Tentative,
    Decline: Microsoft 365 and Gmail), Automatic Replies (out of office),
    Forward as Attachment, Save As (.eml) and Open a saved message.
  - **Local Folders,** as in Outlook Express: File, Import brings mail from
    Outlook Express 4 to 6 (.mbx, .dbx: found on the computer by itself),
    mbox files (Thunderbird, Apple Mail, a Gmail Takeout) and .eml files;
    File, Export writes the list as an mbox file.
  - **Assistant:** Summarize a conversation, Translate a message, with your
    own key (Options, Assistant; nothing is sent before it is on).
  - **Writing:** spelling as you type (red lines; the right button
    suggests), AutoCorrect in English and Arabic (Options, Spelling).
  - **Attachments:** one click opens a file in its program; pictures show
    small under the message; Preview (a picture, a PDF) before opening;
    Save As and Save All start in Downloads.
  - **Reading:** Ctrl+wheel, Ctrl +/- and a pinch make the text larger
    (kept); mail is read once opened ("Mark as Unread" stays); the system's
    notification for new mail and the unread count on the icon.
  - **Phone:** pull down to check for mail, swipe a message sideways to the
    next one, the round Compose button, a tap of the motor as a swipe acts.
  - Tags: changes made here (read, flags, tags, moves) are no longer undone
    by a sync that read the server before they went out; the Tags menu finds
    a tag as you type, or makes it.
  - The signature comes from the web: Gmail's settings, and what Outlook put
    under the mail you sent last (for new mail and for replies).
  - Customize Toolbar (right-click the tool bar, or View).
  - New permissions asked at sign-in: Microsoft `Calendars.ReadWrite` and
    `MailboxSettings.ReadWrite` (invitations, automatic replies), Google
    `gmail.settings.basic` (the vacation reply, the signature): accounts
    added before sign in again for those.
- **New modules:** `toolcustom` (Customize Toolbar for any app: the buttons
  there are, the bar's, their order, the labels' look), `spell` (spelling
  through the system's checker -- Windows' own, Hunspell, Enchant -- and
  AutoCorrect, English and Arabic; `RichDoc.spell`, `RichDoc.autoCorrect`
  in the rich text editor), `notify` (the system's notifications: D-Bus,
  the Windows tray balloon, macOS, Android; the badge), `mailimport`
  (Outlook Express .dbx and .mbx, mbox, .eml in; mbox and .eml out).
- **New in the widgets:** `showSnackbar` / `snackbar` (what was just done,
  and Undo), `revealInPanel` (a panel scrolled so a part of it comes to
  the top), `downloadsDir`, `htmlView`'s `zoom` (Ctrl+wheel, Ctrl +/-, a
  pinch; `htmlBlock` too).
- **Two more UI fonts:** `ufFixedsys`, **Fixedsys Excelsior** (Darien
  Valentine's 8 x 16 Fixedsys, public domain): its pixels traced into clean
  outlines (`tools/genfixedsys.py`), crisp on its grid at 100 % and whole
  multiples, smoothed (Fixedsys Excelsior HD) on HD screens and in large
  text, monospaced text in it too, bold as Windows drew it, Arabic from
  Unifont; and `ufOpenSans`, **Open Sans** (SIL OFL 1.1), smooth, its stems
  fitted at small sizes. In `appearanceSettings`, kept by
  `storeAppearance`, named "Fixedsys" and "Open Sans" on a canvas;
  `-d:retroNoFixedsys` / `-d:retroNoOpenSans` leave them out.
  `builtinUiFonts`, `uiFontKey` and `uiFontOfKey` for an app's own font
  menu; Ledger has one (View > Font).

## 0.17.0

- **Retro Mail 1.0** (`examples/mail.nim`, `nimble mail`): Outlook Express 4
  to look at and to use, with what the new Outlook does, for Microsoft 365,
  Outlook.com and Gmail. Signed in in the browser (the services' own pages:
  no password typed here, the tokens kept encrypted); Microsoft Graph and
  the Gmail API only. Adding an account is your address and Enter: Retro
  Mail finds the service (by name, by the domain's Microsoft tenant, by its
  MX records) and the browser opens its sign-in page, done (the app registrations
  are built in: `examples/mail/appids.nim` or CI secrets; `docs/retromail.md`
  says how to make them once). Everything is kept in a local SQLite store: the list opens at
  once, search answers offline in milliseconds (`from:`, `tag:`, `is:`,
  `has:attachment`, `before:`), and changes made offline go out later.
  The start page, the Outlook bar, the folder tree with sub-folders and
  unread counts, the contacts pane, threads with + and - boxes (your
  replies in Sent Items in them), Focused and Other, tags in their colors
  (Outlook categories, Gmail labels), flags, pin, snooze, quick replies,
  rich text writing with signatures for new mail and for replies (a reply
  written in Outlook's blue, as it used to be; Options turns it off), send
  later, attachments of any size (Graph's upload sessions), the calendar,
  people, to do, notes, Tools > Options in OE's tabs, a phone layout where
  a message swipes right to archive and left to delete. Pictures from the
  web wait until asked. `tests/test_mail.nim` runs the engine against
  `tests/mailmock.py`, a stand-in for both sign-ins, Graph and Gmail.
- **New modules** (imported on their own: `import retroui/http`):
  - `http`: requests from any thread -- WinHTTP on Windows, libcurl (or the
    curl command) elsewhere, Java's HTTP on Android (PATCH too).
  - `oauth`: OAuth 2.0 in the system browser with PKCE and a loopback
    redirect; Microsoft and Google ready; refresh; the id token's claims.
  - `secrets`: tokens kept safe -- DPAPI, the keychain, libsecret, else an
    encrypted file.
  - `sha2`: SHA-256 and HMAC.
  - `db`: SQLite 3.54 compiled in, with FTS5 and an Arabic-aware folding
    for search; prepared statements kept, transactions that nest.
  - `mime`: mail messages read and written -- multipart, charsets
    (Arabic's windows-1256 and ISO-8859-6 among them), encoded words,
    RFC 2231 file names, addresses, dates.
  - `richedit`: a rich text editor that reads and writes HTML -- bold,
    italic, colors, sizes, lists, quotes, links, undo, the clipboard,
    Arabic paragraphs, a ready tool bar; `base`, the look of what is typed
    on an empty line (a reply's blue).
- **The HTML view reads mail.** `htmlView` / `htmlBlock` have a layout
  engine of their own (`htmldom`, `htmlcss`, `htmllayout`): style sheets
  and inline styles, tables as newsletters nest them, hidden preheaders
  left hidden, quotes as mail clients draw them, right to left,
  pictures through the app (`images`: cid: and the web only when allowed),
  selection and copying, `htmlToText`. No script, no network; a 200 KB
  newsletter lays out in about 15 ms.
- `tools/android/build_dex.sh` writes the dex in groups (a single long
  chain made the compiler crash).

## 0.16.3

- **uirelays is the code of the `uirelays` branch.** That branch is
  nim-lang/uirelays with my commits on top, ready for a pull request, and
  `src/retro/uirelays` holds the same files: nothing in it knows about
  retro any more (the C side's `retro_*` names are `uirelays_*`, the
  activity's `retroCall` is `uirelaysCall`, the Termux place is Retro
  Files' own), and the phone drivers draw rectangles, lines and points
  too, so any uirelays program runs on them. `tools/uirelays.sh` keeps the
  two the same (`push`, `pull`, `diff`); the pull request's text is
  `docs/uirelays-pr.md`.
- **Every app for every system.** One table in `retro.nimble` (Photo,
  Files, Board, the gallery, Notepad, Ledger, Charts, Invoice, Native,
  Hello) drives `nimble apks`, `exes`, `appimages` and `macapps`
  (`tools/macapp.sh`: the .app, its icon and Info.plist, zipped). GitHub
  Actions: **CI** runs the tests, the fuzzers, the Android driver on a fake
  Android and builds every example on Linux, Windows and macOS; **Release**
  makes all the packages, and a GitHub release for a `v...` tag. The
  gallery's APK is 0.16.3, and smaller (LTO, built for size).
- Fixes: the rasterizer skips a line with a NaN or an infinite end (the
  UI fuzzer's charts of NaN wrote outside its buffer); a PSD's color mode
  read without an unsafe conversion; EGL's functions looked up without a
  copy of their name; Photo's scratch files let go of from a destructor
  that cannot raise; the Android mock test and the Photo fuzzer up to
  date (neither ran any more); the README's signing-key folder.

- **Retro Board 1.3.1.** A line drawn from a shape, or onto one, holds on
  to it: a connector (an arrow with no heads, straight, curved or elbow
  from the Arrow panel) that follows the shapes as they move; Alt draws a
  free line. 100% is a page unit to each dot of the screen: half the size
  it was on tablets and phones (and sharp desktop screens), as the zoom box
  says.
- **Retro Board 1.3: the panels as Retro Photo's.** The properties panel
  is now `retroui/dock`'s docked panels down the right, in tabs grouped by
  what they are about: Color, Stroke and Fill (how a shape looks); Text,
  Arrow and Shapes (what it is); Arrange, Board and Info (where it goes,
  the pages and the canvas, the memory). Dragged by their tabs into other
  groups or out as floating palettes, folded, collapsed to icons; a menu
  per panel (Reset Panels); View > Panels shows and hides each; Tab hides
  them all; kept as left between runs. On a phone, a strip of icons whose
  panels open beside it. The canvas leaves the panels' clicks to them.
- **Exit Zen and Edit (View mode) work again**: the canvas under the
  button took its press first.
- `Dock.coverRects`: where the dock covers its area (its columns, its
  floating palettes, a collapsed column's group shown) -- for a canvas
  drawn by hand under it. An edge-to-edge `beginMdi` stops above a status
  bar drawn before it.
- **Retro Board 1.2: Excalidraw's options.** A properties panel in
  sections -- stroke, background (a fill color of its own), fill
  (hachure, cross-hatch, zigzag, dots), stroke style, sloppiness
  (architect, artist, cartoonist), edges (sharp, round), arrow type
  (straight, curved, elbow), arrowheads, size, font, text align (and top,
  middle, bottom), opacity, layers, align and distribute, actions
  (duplicate, delete, link, group, lock, next step) and, with nothing
  selected, the canvas's color; it scrolls when taller than the window.
  Links on shapes (a badge opens them), Ctrl+Arrow (or Arrange > Next Step)
  adds a flowchart's next shape with an arrow, Edit > Find (Ctrl+F, F3),
  Arrange > Position and Size, View > Stats (the board, the memory used,
  Free Memory), Zen mode (Alt+Z) and View mode (Alt+R), export in the dark
  colors. The engine (`retroui/board`): `fillColor`, `roughness`, `round`,
  `elbow`, `link`, `Board.paper`; `fillLines`, `roundCorners`,
  `elbowPath`, `addConnected`, `findText`, `paperOf`.
- **Shapes stay in their clip when the GPU draws** (`gfxgpu`): a path was
  clipped to the whole screen, not to its clip -- a canvas's shapes were
  drawn over the title bar, the menus and the status bar (and a button's
  hatching out of the button), on phones and tablets.
- **Retro Board 1.1**: six handwriting fonts, a font picker that shows
  each in its own letters (Caveat by default); 12 more shapes (rounded
  rectangle, right triangle, cylinder, document, speech bubble, cross,
  double arrow, chevron, lightning, moon, cube, person); the **Sketch**
  line style (View > Sketch Style for new shapes); the navy 3.1 title bar
  on phones and tablets, a status bar with the memory used, View > Colors
  (every scheme) and Appearance... (kept); File > Exit on every system.
- **Lines no longer vanish when zoomed in on a phone** (`gfxgpu`): a shape
  bigger than the GPU's mask atlas (2048 pixels: a stroke across a phone's
  screen, zoomed in) was drawn as nothing -- the atlas said "too big" in a
  field the caller did not look at. It is now drawn with a texture of its
  own, what came before it drawn first.
- **Memory** (`retroui/board`): pictures are kept once per board
  (`assets`, `addAsset`, `assetOf`; files keep them once too, older ones
  are read) -- a 3 MB photo moved 60 times took 354 MB, now 3 MB; the
  steps to undo keep at most `undoBudget` bytes (16 MB), the drawings
  `drawingBudget`; Retro Board lets them go when memory is short.
- `addFontData(family, style, data, packed)` (`retroui/textengine`): a font
  the program carries, offered by name and read when first drawn.
- `fontSpans`: text set in a board font, letters it lacks in another.

- **Retro Board 1.0** (`examples/retroboard.nim`, `nimble board`,
  `nimble boardapk`): a whiteboard in the manner of tldraw. Tools: select,
  hand, draw (pen pressure), highlighter, eraser, laser pointer, 19
  shapes, arrow, line, text, sticky note, frame, picture. A style panel
  (twelve colors, opacity, fill, dash, size, font, alignment, arrowheads,
  smooth lines), pages, zoom; move, size, turn, snap, group, lock, align,
  distribute, flip, order, copy and paste, undo and redo; double click (or
  tap) to type in a shape; pinch and two-finger pan on phones, a long
  press for the menu; tldraw's keyboard shortcuts; a dark mode; saved as
  you go; `.board` files; PNG, SVG and PDF export, shared from a phone.
- **`retroui/board`**, the whiteboard's document: pages of shapes, styles,
  bound arrows, undo and redo of changes (`change`, `begin` / `commit` /
  `cancelChange`), hit-testing, snapping guides, groups, clipboard,
  align / distribute / flip, the drawing of each shape as outlines (kept
  till it changes), `.board` JSON, `renderBitmap`, `toSvg`, `toPdf`.
- **`retroui/freehand`**: the outline of a stroke drawn with a pen, a finger
  or the mouse -- thinner where it went fast or was pressed lightly,
  streamlined, tapered and capped -- as one polygon.
- **Two-finger gestures** on Android: a pinch and a two-finger drag come as
  `GestureEvent`s (`scale`, `dx`, `dy`, `phase`) and to apps as
  `ui.pinch`, `ui.pinchX` / `pinchY`, `ui.panDX` / `panDY` and
  `ui.gesturing`; the first finger's press is let go far away when the
  second comes down (nothing is clicked).
- `fillContours(contours, color, ox, oy, k)`: several outlines filled as
  one shape, panned and zoomed (a drawing kept in its own units).
- **Paths drawn in part are drawn right** (`gfx`, `raster`): when only
  some of the screen changed, a path crossing the edge of a part was
  drawn with its corners moved onto that edge (a wrong slant near it), a
  1-pixel gap at the part's right side, and -- a line ending on the left
  side a hair past it -- a faint tint across the rest of the row. Its
  edges are now cut where they cross (`Raster.edge`, which no longer
  allocates); `Raster.line` keeps a row's area whatever the rounding.

## 0.16.2

- **uirelays brought up to date** (upstream `f885a4f`, merged with retro's
  own changes): the `renderText` font relay -- a run of the platform's text
  as pixels -- in every driver, retro's Android one too; Windows opens a
  font file by the face it holds (a bold file no longer opens regular);
  fonts need no window; native font resources are released.
- **The platform's text drawn in its place**: text in scripts the built-in
  fonts lack (CJK, and others) is now made into pixels by the driver
  (`renderText`) and blended into the frame among the rest of the drawing
  -- before, the system drew it over the finished frame, so it showed
  through a menu or dialog opened over it; and with the GPU it is drawn at
  all (it was left out). Kept per text and size; a driver without
  `renderText` draws it as before.
- **The control gallery up to date**, and built for every system:
  `nimble galleryexe` (Windows), `galleryappimage` (Linux), `galleryapk`
  (now versioned). Its Windows page has docked panels (tabs, groups, a
  column of icons, the side panel sized from its edge), a window kept on
  top and size grips; its menu bar a Window menu (`mdiWindowMenu`) and
  Insert > Field, a long submenu; its folder tree room inside its frame
  and a menu on a right click.
- **Lines with arrowheads** (`retroui/photoshapes`): a shape's open lines
  get an end at their start and their end (`ShapeData.startEnd`,
  `endEnd`: `LineEnd` -- an arrow, an open arrow, a stealth arrow, a
  circle, a square, a diamond, a bar; `endW`, `endL` their size), drawn in
  the stroke's color and turned as the line goes (a curve's too), the line
  cut back under an arrowhead; kept in documents, in SVG and EPS as
  outlines (`endsPath`, `trimmedPath`). Retro Photo's Line tool makes such
  a line: it stays a line, its ends dragged with the Move tool.
- **Rows with own-width columns** (`row([-1, 0])`): a column of the
  widget's own width now takes its room from the shared ones (as wide as
  last frame) -- the shared column took all of it and pushed the rest out
  of the row (Retro Photo's Libraries panel: its New... button cut off).
- **The ink tables made once, by one thread** (`retroui/photoinks`): a CMYK
  or grayscale picture separated on all the cores asked for them at once
  -- each thread made them over the others' and freed tables still being
  read (a crash now and then saving a CMYK TIFF; AddressSanitizer found it).
- `Doc.stepsMade` counts the steps made (an operation's own: those since it
  began -- Retro Photo's Esc takes them back); `Layer.box`, `boxVer` keep a
  layer's measured box on the layer (a cache by its address gave a new
  layer a deleted one's).
- **Windows kept on top** (`MdiWindow.pinned`): a pin in a document
  window's title bar (latched in while on), "Always on Top" in its control
  menu and in `mdiWindowMenu`; a pinned window stays over the other
  documents (the palettes still over it), and clicking one under it makes
  that one the active window without hiding the pinned one.
- **The whole side panel sized from its edge** (`retroui/dock`): a split bar
  between the documents and the dock -- dragged, the first open column
  widens or narrows (up to what leaves the documents room); with every
  column collapsed to icons, dragged out it opens the main one again.
- **The About box's pages scroll inside their tab** (`beginScroll(...,
  framed = false)`: a scroll bar only when the page is taller), the
  buttons and the tabs staying put.
- **Tooltips beside the pointer on Windows**: placed under the cursor by
  its real size (the system's cursor size and the display's scale, new
  `WindowRelays.pointerHeight`), no longer under the arrow itself.
- **Retro Files 3.3**: View > Folders in Windows -- each folder in a
  window of its own, as the 3.1 File Manager had them (Window > New Window,
  Cascade Shift+F5, Tile Shift+F4, Always on Top, the windows' list;
  Ctrl+F6 the next, Ctrl+F4 closes), each with its address bar, search and
  preview -- or in tabs, as before (Folder Options > Folders).
- **Pointers for sizing and moving** (`CursorKind`): `curSizeNWSE`,
  `curSizeNESW` and `curMove` in every driver (X11, Windows, GTK, SDL,
  macOS; the others their nearest).
- **`retroui/edgetrace`** (new): the edges of a picture found (as Canny's
  detector: the color channel that changes most, alpha too) and linked
  into ordered lines -- `newEdgeMap`, `chainAt`, `chainPoints`,
  `chainPart`, `chainClosed`, `simplify`; pictures over 6 MP traced on a
  smaller copy (a 4000 x 3000 photo in about 0.3 s).
- **Retro Photo 4.8**:
  - the Move tool as Photoshop's: the transform box's handles take the
    pointer from further away (a side anywhere along it), the one under it
    lights up (filled blue, larger; the outline thicker inside; a curved
    arrow where it turns), the pointer shows what a drag does (slanted
    arrows at the corners, following a turned box; four arrows inside --
    the pointer was always an arrow before); a double-click on type edits
    it in the Type tool, the Move tool back when done; a right click lists
    the layers under the pointer (and Free Transform, Duplicate, Delete,
    Blending Options); Auto-Select by Layer or Group;
  - Smart Guides (View > Show > Smart Guides, Preferences): a move snaps
    to the other layers' edges and middles, the image's and the guides,
    magenta lines where it lines up, the room to the nearest layer on each
    side, how far it has gone; Ctrl held: free;
  - the Selection Brush (in the selection tools: Add or Subtract, its size
    and hardness, the red overlay), the Adjustment Brush (in the brushes:
    Brightness, Contrast, Exposure, Saturation, Vibrance, Warmth, Clarity,
    Dehaze, Black & White, Invert painted as an adjustment layer's mask;
    the amount changes it afterwards) and Content-Aware Tracing (in the
    pens: the edge under the pointer lit up, a click makes it a path,
    Shift+click goes on along an edge; Detail and Detailed / Normal /
    Simplified);
  - Window > Arrange > Always on Top for floating images; the panels'
    side sized by its edge.
  - the tools work on the image only: a press on the gray round it does
    nothing (the Hand and the Zoom anywhere; a box's handles, the crop's,
    a lasso being drawn still take it);
  - several layers picked: Group, Merge (new Layer > Merge Layers) in the
    bar under the image, a right click on the layers or the image; the
    Layers panel's folder button groups them;
  - no other program's names in the menus, dialogs and help ("PSD" for
    the format).
- **Always on Top waits while a window is maximized** (its pin grayed,
  its menu items off); `MdiWindow.gripSize` sizes a window's grip, and a
  window that is not flush gets the grip too.
- `beginTree`, `folderTree`: `padding`, room inside the frame.
- **The menu bar by the keyboard**: F10, or Alt pressed and let go alone
  (a tablet's keyboard has no F10), opens the first menu -- again closes
  it; Left / Right go along the bar even with the pointer resting on a
  menu's title (it took the menu back every frame: only a pointer that
  moves there opens another now); a menu opened by a key after the bar
  was drawn is no longer closed in the same frame (F10 did nothing).
- **Menus taller than the screen go on in columns**, as 3.1's long menus
  did (a tablet's Window menu): the rows wrap at the bottom of the screen
  into columns of about the same height, a line between them. A submenu
  or context menu that would only pass the bottom moves up instead, in
  one column (it wrapped into a strip of short columns along the bottom);
  a submenu opens beside the whole menu -- right of all its columns, else
  left of it -- and is drawn over it (it opened beside its own column,
  over the next one).
  The pointer on its way to an open submenu, over the rows of another
  column, leaves it open; resting on another row closes it after a moment
  (400 ms), as 3.1's menus waited (the submenu closed as soon as the
  pointer crossed a row: one beside a menu in columns could not be reached).
- **Type (and shapes) moved off the image come back**: their box is
  their whole text's, off the image too -- shown round it on the gray, a
  press there picks it and drags it back, Properties gives its X and Y
  (before, the box was cut to the image: all of it off, nothing to grab).
- `gfx.intersects(a, b)`.
- **The pin of a window's title bar works**: the title bar's drag took
  its press (it reached up to the minimize button), so a click on the pin
  moved the window instead.
- **Retro Files 3.3** also: Tabs or Windows from the tool bar, View >
  Folders In and the Window menu (always there on a desktop); each
  folder's window with a size grip (Folder Options: none to large); in a
  narrow window the search is a button, its box under the address bar;
  room inside the folder tree's frame; the folder tree's menu (a right
  click: open in a new tab or window, new folder, paste into it,
  favorites, copy as path, terminal, folder sizes, empty the trash,
  properties).

## 0.16.1

**The memory of the programs no longer only grows** (Retro Files showed
1.8 GB after a while of use).

- **The system's malloc for every program** (the examples' and tests'
  config.nims; `retroapk` adds `-d:useMalloc` to every APK): Nim's own
  allocator keeps every page it ever took -- on each thread, and the
  picture workers decode on three -- and never gives them back, so a
  program that shows many pictures only grew. The toolkit warns at compile
  time without it (`-d:retroNimAlloc` keeps Nim's allocator, quietly).
- **What is let go of goes back to the system** (`memwatch.trimHeap`:
  glibc's malloc_trim, Android's M_PURGE; big blocks -- pictures -- mapped
  on their own so freeing one returns it at once): after the caches let
  go, when the program goes to the background, and when it rests after
  its memory grew.
- **A budget for the program too** (`programBudget`: a tenth of the
  device's memory, 384 MB to 1.5 GB): past it the caches let go even with
  the device far from short.
- **The GPU's textures within a budget** (`gpuTextureBudget`, 160 MB): a
  viewer flicking through photos keeps a few, not one for every photo of
  the last two seconds.
- Pictures over 2 MP shown at less than half their size, and any over 24
  MB decoded, are read a band at a time (`bigPictureBytes`): a 12 MP photo
  in the viewer no longer takes its whole decode first.
- A long session in a folder of 25 big photos a time, six folders round:
  425 MB held with Nim's allocator, 269 MB with malloc alone, 162 MB now
  -- the pictures kept (124 MB) and little more (tests/test_memsoak keeps
  it so).

**Windows**

- A window opens with its inside the size the program asks for (the title
  bar and borders added around it, as on the other systems), grown by the
  display's scale and kept within the desktop: the content no longer
  scrolls in a window too small for it.
- `nimble photoexe` and `nimble filesexe` build Retro Photo and Retro Files
  for Windows from Linux or macOS, with their icons and version
  (`tools/winicon.nim`: a .ico and a VERSIONINFO linked in by windres).
- Smaller programs: `retrokit small` (and the examples' Windows builds)
  link with LTO, stripped -- a window with a photo and a button: 2.6 MB
  before, 1.48 MB now, 1.12 MB with `-d:retroNoW98 -d:retroNoKawkab` (Retro
  Sans and DejaVu Sans Mono standing in for MS W98 UI and Kawkab Mono).

Retro Files 3.2, Retro Photo 4.7.

## 0.16.0

**Retro Photo 4.6**

- **Pictures too big to edit whole** (a gigapixel scan, a 30000-pixel
  map: more than the device's memory allows) are no longer refused: Open
  offers **A Smaller Copy** (all of it, as big as the device allows) or
  **A Part of It...** (picked on a preview, at full size), read a band at
  a time; the copy is a new image, so saving never writes over the big
  file. (`photofiles`: `pictureTooBig`, `largestSize`, `bigPictureSize`,
  `openPictureScaled`, `openPictureRegion`, `PictureTooBigError`.)
- **JPEG XL written lossy too** (Export As > JPEG XL: Lossless off, a
  quality as cjxl's -q, 90 looking the same as the picture): XYB, the
  Squeeze transform and quantization through the MA tree, as `cjxl -m 1`
  -- about a tenth of the lossless size at quality 90, every file read by
  libjxl 0.12 to within one level of our own decoder.
- **Pexels and Unsplash** in the Assets window (photos and backgrounds;
  each with a free key in Assets > Settings): search, the curated or
  popular ones, credits and links as their rules ask (Unsplash told when
  one of its photos is used).

- **Dialogs on tablets and phones:** the controls at the right of Select
  and Mask (and of Layer Style, Export As, the color dialog and others)
  were cut off when the interface was scaled up -- their columns were
  scaled twice. Select and Mask is wider, and on a narrow screen puts its
  settings under the picture.

**Retro Files 3.1**

- Very big pictures no longer take their whole size in memory: their
  thumbnails and the picture viewer read them a band at a time (a
  12000 x 9000 PNG: a few MB instead of 1.1 GB).
- In the Arabic interface a line that mixes Arabic with numbers ("812 MB
  متاحة من 252 GB") reads right to left, in its order; the copy progress,
  the times left, the line counts and Rename's "Title Case" are Arabic too.

**Toolkit**

- `bigpicture`: very big pictures (gigapixel scans, panoramas, maps 30000
  pixels a side) read a band at a time straight from the file (mapped):
  `readScaled` (all of it fitted, averaged: the memory is what is made),
  `readRegion` (a part, 1:1 or at 1/n), `bigPictureInfo`, `fittedSize` --
  PNG (every kind, interlaced too), JPEG (baseline a few rows of blocks at
  a time, restart intervals skipped; progressive keeping only the
  coefficients of the rows wanted, or at 1/8 only the averages; EXIF
  turned), BMP, TGA, TIFF (strips inflated as they go, tiles a row at a
  time); a progress callback, Cancel. `loadPicture` reads big PNG, JPEG
  and BMP files so (`bigPictureBytes`): a 12000 x 9000 PNG shown at 1024
  pixels takes a few MB instead of 1.1 GB, a JPEG 14 MB in a tenth of a
  second. `codec`: `Inflater` (`initInflater`, `inflateRead`: deflate a
  little at a time). `jpeg`: `jpegLayout`, `jpegBands`, `exifTurned`;
  `decodeJpeg` reads from the file's bytes without a copy.
  `imageformats`: `tiffInfo`, `tiffCheck`, `tiffPiece`, `tiffSample`,
  `tiffPixel`, `tgaInfo`, `tgaPixel`, `maxFilePixels`; `decodeTiff` and
  `decodeTga` check the size a header claims against the data first (a
  damaged file cannot ask for gigabytes), and PackBits TIFFs whose last
  strip is short read.
- Fixed: 40 rows of the apps and the kit (`row([dp(80), -1])`) scaled their
  widths twice -- right on a desktop at 100 %, cut off on a tablet. `row`'s
  widths are design pixels (scaled once); `rowPx` takes widths measured on
  the screen.
- `typeset.setRtlInterface` (set by `setUiLanguage`): in a right-to-left
  interface a line that mixes Arabic with Latin and numbers reads right to
  left ("1.0 GB متاحة من 252 GB" in its order); one without Arabic keeps
  its own direction.
- `jxl`: `encodeJxl(b, quality, effort)`, `encodeJxlDistance`,
  `jxlDistance` -- lossy JPEG XL (lossy modular). `assetstore`: Pexels and
  Unsplash (`pexelsKey`, `unsplashKey`, `hasKey`, `AssetItem.pingUrl`);
  `assetfetch`: `withHeaders`, `splitHeaders` -- request headers (an API's
  key) sent with downloads on every system, Android too; `fetch.downloadFile`
  takes `headers`.
- Camera raw thumbnails checked on real files: a Canon CR2 and a Nikon NEF
  give their previews in 6 to 70 ms at thumbnail size; real Canon, Fuji,
  DNG and Panasonic files of exiftool's test set read cleanly.

## 0.15.0

**Retro Photo 4.5**

- **File > New as today's Photoshop, kept simple:** tabs by what the
  document is for -- Recent, Saved, Photo, Print, Social, Web, Mobile, Art &
  Illustration, Film & Video -- with blank presets as cards (A4 to roll-up
  banners, Instagram to YouTube, phones, 4K), the recent files and sizes,
  your own saved presets, and **15 ready-made templates** with their
  pictures: event flyer, employee of the month, certificate, staff notice,
  business card, announcement post, event story, Eid greeting, Facebook
  cover, YouTube thumbnail, photo collage, before and after, title card...
  Their type stays type, their photos go into frames (Layer > Place Into);
  in the Arabic interface their words are Arabic. Preset Details at the
  right: size in pixels, inches, centimeters, millimeters, points or picas,
  orientation, artboards, resolution, color mode, background. Preferences
  > General > Use Legacy "New Document" Interface brings back the 1994
  dialog.
- **Assets** (File > Browse Assets, Window > Assets): free photos,
  illustrations, SVG vectors, icons, textures and backgrounds from
  Openverse, Wikimedia Commons, Iconify (300,000 open-source icons), Poly
  Haven and ambientCG -- and Pixabay with your free key -- by kind and
  category, with a search; Insert puts one straight into the image (a
  photo as a Smart Object, an icon or SVG as vector shape layers in the
  foreground color, a texture as a layer), Open as Document, Download
  (to Pictures/Retro Photo Assets with CREDITS.txt); the credit kept in
  File Info. Through the sources' APIs only, as their terms ask.
- **The Retro Photo Library**, carried in the app (works offline) and
  online (a catalog on GitHub adds to it with no new version): 14 brushes
  (bokeh, sparkle, snowflake, crescent, khatam star, calligraphy nib...),
  14 patterns (Islamic khatam stars, arabesque, Moroccan trellis...), 12
  gradients (gold foil, rose gold, Oman flag...), 6 swatch sets, 10 layer
  styles and the designs; a pattern or gradient comes in as a fill layer,
  a style on the layer, a brush into the Brushes.
- **8 more templates** (23 in all): National Day greeting, Ramadan Kareem,
  We're Hiring, Quote Post, Wi-Fi Card (with its QR code), Thank You Card,
  Restaurant Menu, Welcome Card.
- **New QR Code** (Layer menu): links, text, Wi-Fi, phone, email, contact
  cards -- a vector shape layer, sharp at any size.
- **Retro Photo is a still-image editor again:** the Timeline (frame
  animation), animated GIF/WebP export and video import are taken out of
  the app; an animated GIF, WebP or JPEG XL opens as its first picture.
  The toolkit keeps all of it for other apps (`photoanim`, `gifanim`,
  `media`: frames, tweens, video reading and H.264 writing;
  `photofiles.openAnimations`).
- **Quick Actions** panel: Remove Background, Blur Background, Black &
  White Background (each a layer with its mask, editable), Select Subject,
  Enhance Image, Smooth Skin, Restore Old Photo, Frequency Separation, Crop
  and Straighten Photos, Share.
- **File > Share** (Android's share sheet: WhatsApp, mail...); **Export >
  Layers to Files**; **Automate > Image Processor** (a folder resized,
  converted to JPEG, PNG or WebP, watermarked), **Contact Sheet**, **Crop
  and Straighten Photos** (several photos scanned at once, each cut out and
  made straight).
- **Image > Adjustments > Match Color**, **Select > Focus Area**, **Filter
  > Other > Frequency Separation**, the **Color Themes** panel (analogous,
  triad, complementary... added to the Swatches), **View > Before &
  After** (a line to drag), **Type > Paste Lorem Ipsum**; R picks Rotate
  View, as in Photoshop.
- **Files:** **JPEG XL** (read: lossy, lossless, animated, 16-bit; written
  lossless), **SVG** opened and placed as editable shape layers, Canon
  **CR3** (lossless and C-RAW), HEIC and AVIF on desktops
  through the system's libraries (libheif, libavif, ImageIO, WIC; 10-bit
  kept at 16), AVIF and HEIC written where the system can.
- **The layers composited on the GPU** when that is quicker (the same
  pixels as the CPU's, exactly; it measures and keeps to the faster).
- **A pen's pressure, tilt and rotation on Windows, macOS and Linux (X11,
  GTK 4, SDL 3)**, its eraser end too.
- In the Arabic interface the color field, sliders, curves, gradients,
  the Navigator, Liquify, Lens Correction, Blur Gallery and Vanishing
  Point keep left and right.

- About boxes of every app made with the kit name the developer: Sultan
  Al Isaiee @foxoman, www.foxoman.net, sultan@foxoman.net.
- Help > Report a Problem is the toolkit's box now: add what you were
  doing, then Copy or **Send by Email**. The thumbnails of the Open dialog
  and the Assets window are kept on disk; when the device runs short of
  memory the zoomed-out copies are let go.

**Retro Files 3.0**

- **Thumbnails of almost every picture there is:** camera raw photos (CR3,
  CR2, NEF, ARW, DNG, RAF, ORF, RW2, PEF... -- the camera's own preview,
  turned the right way), Photoshop and Retro Photo documents, SVG, JPEG
  XL, WebP and GIF on every system, TIFF, TGA, EXR and HDR, HEIC and AVIF
  on desktops through the system's libraries.
- **Thumbnails kept on disk** (Folder Options > Work: on, at most 32 MB to
  1 GB, Clear): a folder of photos, videos or documents opens at once the
  second time -- 120 camera JPEGs: 2.7 s the first time, 0.06 s after.
- **Smart memory:** the pictures kept in memory are a share of the
  device's memory (16 to 192 MB, not a fixed 96 MB); when the device runs
  short they are let go, all but those on the screen, and all of them
  when the app goes to the background (a phone ends first the apps that
  keep the most). Tools > Free Memory; the About box says what is used.
- **Arabic interface**, mirrored right to left (Folder Options > Look >
  Language).
- **Tools > Folder Sizes:** what takes the room in a folder, measured in
  the background, largest first; double-click one to go there.
- Edit > **Copy To Folder / Move To Folder**, File > **Send To**
  (compressed folder, a folder, the other pane, Favorites), **Open with
  app**, **Share** on phones, New > **Markdown Document**; Help > What's
  New, **Report a Problem** (a fault no longer closes the app: it is kept
  for the report), Retro Files on the Web.
- Very large folders stay quick: 20,200 items are listed in about 0.1 s
  and every view draws a frame in under a millisecond while scrolling
  (tests/test_filespeed); thousands of random taps, drags and keys run
  without a fault (tests/test_filesapp).

**Toolkit**

- `memwatch`: `deviceMemory`, `freeMemory`, `programMemory`,
  `memoryNumbers`, `cacheBudget`, `memoryPressure`, `onMemoryPressure`,
  `releaseMemory`, `memoryReport` (Linux and Android from /proc, Windows
  from GlobalMemoryStatusEx and the working set, macOS and iOS from
  sysctl). The shared picture cache (`pictures()`) follows it:
  `newPictureCache()` sizes itself from the device's memory,
  `PictureCache.release`.
- `thumbcache`: `useThumbCache`, `thumbCacheFolder`, `cachedThumb`,
  `keepThumb`, `worthKeeping`, `thumbCacheBytes`, `clearThumbCache` --
  `background` keeps the thumbnails of slow files there by itself, on its
  worker threads, trimmed to the limit (least recently used first).
- `morepictures`: `addMorePictures` -- thumbnails and previews for camera
  raw files (their embedded previews), PSD/PSB, RPD, SVG, JPEG XL, TIFF,
  TGA, EXR, HDR everywhere; GIF, WebP, HEIC, AVIF on desktops.
- `desktop`: `reportProblem`, `problemBox` (the faults of the last run
  told at the next start; Copy, Send by Email); the About box's facts say
  how much memory is used and free.
- Fixed: the worker threads that decode thumbnails (`background`) shared
  the drawing thread's pool of cores, which could crash when several big
  pictures were decoded at once; each worker now decodes by itself.
  `decodeWithSystem` uses a file of its own per thread.
- **Another language goes further:** a label is looked up whole before it
  wraps (`label(name, literal = true)` shows a file's name as it is), and
  grid column titles, toasts, banners, empty and busy states, status bars,
  setting details, headings, search placeholders, combo lists, palette
  tabs, fact labels, the drive bar's and the tree's places, kinds of file
  ("صورة PNG"), counts, sizes, job summaries and the undo label are
  translated; the toolkit's Arabic table grew.

- `assetstore` / `assetfetch`: open asset sources (Openverse, Wikimedia
  Commons, Pixabay, Iconify, Poly Haven, ambientCG, a library catalog),
  their categories, queries and answers, a pool of download threads with
  a cache (Android through `RetroNet.java`). `svgimport`: SVG read
  (paths, shapes, transforms, gradients, clips, masks, CSS classes, use,
  markers), as shape layers (`placeSvg`) or drawn (`rasterizeSvg`). `jxl`:
  JPEG XL decoder and lossless encoder, pure Nim. `qrcode`: QR codes
  (versions 1-40, every level, as a bitmap or as outlines). `media`:
  `videoFrameAt`, `videoInfo`, `beginVideo` / `addFrame` / `finish` (H.264
  MP4: Android's MediaCodec, ffmpeg on desktops).
- `core`: `RetroDeveloper`, `RetroCredit`, `RetroWebsite`, `RetroEmail`.
- `phototemplates`: `docPresets`, `DocPreset.sizeLabel`, `docTemplates`,
  `templatesOf`, `buildTemplate`, `templateThumb`.
- `photoquick`: `blurBackground`, `bwBackground`, `frequencySeparation`,
  `focusArea`, `findPhotos`, `cutPhoto`, `colorTheme`, `featherMask`.
- `photogpu`: `enableGpuComposite`, `gpuComposite`, `gpuCompositeSupport`,
  `releaseGpuComposite`; `photo.gpuCompositeHook`.
- `cr3` (CRX codec), `rawformats` reads CR3; `systemimage`:
  `decodeWithSystem(path, hi)`, `encodeWithSystem`, `systemEncodeExts`.
- Pen events on the desktop drivers (`drivers/penaxes`).

## 0.14.0

**Retro Photo 4.4**

- **16 bits a channel, kept through the work:** blurs, sharpening, High
  Pass, Levels, Curves and every adjustment made of tables, gradients,
  Image Size, Canvas Size, Crop, Flip and Rotate work on the 16-bit
  numbers; the layers are composited at 16 bits (masks, opacity and fill,
  blend modes, clipping, adjustment layers). A tool that paints at 8 bits
  changes only the pixels it touched. 32-bit light is kept the same way.
- **CMYK by its ICC profile:** Color Settings > Load CMYK Profile (any
  printer's .icc), rendering intent and black point compensation; used for
  CMYK and Proof Colors and named as the PDF/X output intent.
- **OpenType:** text shaped by the font's own tables (GSUB and GPOS:
  ligatures, Arabic joining and its marks placed, kerning), the Amiri
  naskh font built in; **variable fonts** (weight, width, slant... and the
  named instances); an **OpenType panel** (the font's features on and off,
  its axes); **Character and Paragraph Styles** panels (define, apply,
  redefine, overrides shown with a +).
- **PSD:** type layers saved editable (Photoshop opens them as type);
  Smart Objects saved and read as smart objects (their file inside);
  **layered TIFF** read and written.
- **Formats:** WebP (lossy, lossless, animated; read and written), OpenEXR
  (half or float, read and written), camera raw files NEF, ARW, CR2, ORF,
  RW2, PEF and RAF, HEIC and AVIF opened (by Android itself; on a desktop
  by a converter installed there), Export > SVG (shapes and paths as
  vectors, the rest as a picture).
- **Timeline:** frame animation as Photoshop's -- frames, their delays,
  Play, loop, Make Frames From Layers, Tween, Flatten Frames Into Layers;
  animated GIF and WebP opened as frames and saved; Place Video Frames to
  Layers.
- **Rotate View** (in the Hand tool's group; Esc or Reset View) and the
  **Art History Brush** (10 styles).
- **Scripts:** File > Scripts -- a script editor, scripts run from files,
  in Retro Script (reads like JavaScript: `app`, `doc`, `layer`; safe: no
  files, no network).
- **A pen's pressure, tilt and rotation** (Android and iPad): Brush
  Settings > Pen Tilt and Rotation; the eraser end erases.
- **Liquify:** Smooth, Push Left, Freeze and Thaw Mask, pressure. **Filter
  > Vanishing Point:** a plane in perspective, Paste onto it, Stamp along
  it. **Select and Mask:** Color Aware edges.
- **The GPU for filters:** Gaussian Blur and the adjustments made of
  tables run on the GPU on big pictures (the CPU when there is none).
- **العربية:** the whole interface in Arabic, right to left
  (Preferences > Interface > Language); the picture is not mirrored.

**Toolkit**

- `photodeep` (16-bit composite, filters, gradients), `photo`: `hi`
  tracking (`syncHi`, `setHi`, `hiPixels`, `flattened16`), character and
  paragraph styles, `AnimFrame`; `photofx`: `HiWay`, `withHi`, `DeepImg`.
- `otshape` (OpenType shaping), `ttf`: variable axes and instances;
  `textengine`: `features`, `variation`, style names.
- `icclut`, `photoinks`: `setInkProfile`; `webp`, `exr`, `gifanim`,
  `rawformats`, `systemimage`, `photosvg`, `photoanim`, `photovp`,
  `rscript`; `psd`: TySh, smart objects; `media`: `videoFrames`.
- `core`: `ui.rtl`, `setUiLanguage`, `tr`, `beginKeepSides`; `gfx`:
  mirrored drawing; `lang_ar`; pen pressure, tilt, azimuth and twist in
  events (Android, iOS); `gfxgpu`: `gpuBlur`, `gpuColorTable`.

**Not yet:** layers composited on the GPU (the filters and the display
are), tiles for pictures bigger than memory, Canon CR3 and JPEG XL, video
layers (frames are placed as layers), pen pressure on Windows, macOS and
X11.

## 0.13.0

**Retro Photo 4.3**

- **32 Bits/Channel** (Image > Mode): the light kept as it is, brighter
  than white too -- from Image > Mode, or a Radiance (.hdr) or PFM picture
  opened; View > 32-bit Preview Options shows it at an exposure and gamma;
  HDR Toning (Exposure and Gamma, Highlight Compression, Equalize
  Histogram, Local Adaptation) brings it down to 16 or 8 bits. Kept in
  .rpd; saved as .hdr and .pfm.
- **24-bit output:** Export As names PNG-24 (24-bit color; 32 with its
  transparency; 48-bit from a 16-bit image) beside PNG-8; BMP at 24 bits
  or 32 (its transparency kept -- and read back).
- **PDF for a press:** PDF/X-4 or PDF/X-1a:2003 with its printing
  condition (FOGRA39, FOGRA51, GRACoL2006, SWOP2006, Japan Color 2001),
  crop marks, registration marks, color bars, page information, the bleed
  drawn from the picture's edges, trim and bleed boxes. **Type stays
  text:** its font (only the letters used) goes into the file, so a PDF
  editor finds, copies and edits it later -- Arabic too; outlines when
  asked. The web preset keeps the text and makes the pictures small.
- **Arabic justification by the scribes' rules:** a typed tatweel first,
  then after Seen and Sad (سـ صـ), before a final Heh, Teh Marbuta or Dal,
  after Jeem, Hah, Khah (جـ), after Tah, before a final Alef, Lam, Kaf...;
  never before the "teeth" letters in the middle of a word. The tashkeel
  stays over its letter while the join is drawn out.
- **Text in columns, and flowing on:** a paragraph box in up to 12
  columns with a gutter (Paragraph panel); Type > Flow Into a New Box makes
  a box that shows what does not fit the first (and on, box after box);
  "Overset" says when text is left out.
- **A new splash** with a 3.1 progress bar; **Help > Report a Problem:** a
  fault of the program (a panel that fails, a slip in a frame) no longer
  closes it -- the panel says so, the work stays, and what happened is
  kept for a report (shown at the next start if the program stopped).
- The Channels panel shows Photoshop's keys (Ctrl+2 for all, Ctrl+3, 4,
  5 for each); icons drawn in the theme's text color everywhere (dark
  and OLED themes).

**Toolkit**

- `retroui/photohdr`: 32-bit light (`Layer.hdr`), `toHdr`, `setExposure`,
  `toneMap`, `flattenedHdr`, `readHdr`/`writeHdr` (Radiance RGBE, run
  length), `readPfm`/`writePfm`; `encodeBmp32`, `decodeBmp` keeps alpha;
  `ExportFormat` `efHdr`, `efPfm`; `ExportOptions.bmpBits`.
- `pdf`: TrueType fonts embedded as Type 0 / CIDFontType2 with ToUnicode
  (`glyphText`, `textRender`, `canEmbed`), `subsetTtf`; `outputIntent`,
  `pdfx`. `photopdf`: `liveText`, `regMarks`, `colorBars`, `pageInfo`,
  `standard`, `condition`, `profile`.
- `textengine`: kashida ranking by the scribes' rules, marks kept with
  their letter; `TextData.columns`, `gutter`, `clipOverflow`,
  `TextLayout.overflow`, `remainder`. `photo`: `Layer.flowFrom`,
  `effectiveText`, `flowsOn`.
- `core`: `guarded`, `noteFault`, `takeFaults`, `layoutMark` /
  `layoutRestore`, `ui.lastFault`; faults written to the app's data folder
  (`errorMessageWriter`); the dock guards each panel. `gfx`: `drawMark` /
  `drawRestore`. `desktop`: `splashBox`.

## 0.12.0

**Retro Photo 4.2**

- **The Filter Gallery** (Filter > Filter Gallery): Artistic -- Colored
  Pencil, Cutout, Dry Brush, Film Grain, Paint Daubs, Plastic Wrap, Poster
  Edges, Sponge, Watercolor; Brush Strokes -- Accented Edges, Angled
  Strokes, Crosshatch, Ink Outlines, Spatter, Sumi-e; Sketch (in the
  foreground and background colors) -- Bas Relief, Charcoal, Chrome,
  Graphic Pen, Halftone Pattern, Photocopy, Reticulation, Stamp, Torn
  Edges; Texture -- Craquelure, Grain (ten kinds), Mosaic Tiles, Patchwork,
  Stained Glass, Texturizer (canvas, brick, burlap, sandstone). Each with
  its settings and the preview on the image.
- **More of the Filter menu:** Stylize > Oil Paint, Render > Fibers and
  Lighting Effects (spot, point, infinite; a texture's relief), Distort >
  Displace, Sharpen > Smart Sharpen.
- **109 custom shapes in 12 sets** (Shapes, Arrows, Banners & Awards,
  Frames, Nature, Animals, Objects, Symbols, Talk Bubbles, Music,
  Ornaments, Web); the Shapes panel shows a set at a time. **Live Shape**
  in Properties: the shape's W and H, a rectangle's corner radius, Flip
  Horizontal and Vertical, Rotate 90°.
- **New tools:** the Slice and Slice Select tools (with the Crop tool, C:
  boxes over the image, numbered; Slices From Guides; File > Export >
  Slices to Files saves each as a PNG), the Note tool (notes pinned on
  the image) and the Count tool (numbers on what is clicked, Alt+click to
  take one away), with the Eyedropper (I).
- **The toolbar docked down the left edge**, its header the docked panels'
  thin blue strip, its arrows (◂◂ ▸▸) one column or two. The workspace
  fills the window edge to edge: no margin of white round it, the
  pictures' tabs right under the options bar.
- **One look for every tab:** the documents' tabs, the docked panels',
  the palettes' and the dialogs' are drawn by the same code -- the same
  height, gray and labels. The Win 3.1 look stays: the white menu bar,
  the white windows.

**Toolkit**

- `retroui/photoartistic`: the 36 filters above, built on Kuwahara filters
  made of box sums, Voronoi cells and value noise, on all the cores.
- `photoshapes`: `CustomShape.category`, `ShapeCategories`, the shapes
  built from polygons, stars, circles and bands (`CustomShapes` is a seq).
- `dock.panelHeader`, `panelHeaderH`, `HeaderSide`: the docked column's
  header for any toolbar; `widgets.paletteTabFace`, `paletteTabH`: one
  palette tab look (dock, `tabStrip`, `beginTabs`, `paletteTabs`);
  `beginMdi(edgeToEdge = true)`; `core.barsBottom`.
- Pixel icons: Slice, Note, Count.

## 0.11.0

**Retro Photo 4.1**

- **Documents as tabs, filling the workspace:** pictures open as tabs in
  all the room between the toolbar and the panels, top to bottom, as
  Photoshop's. Windows of their own (MDI, as in 1994: Cascade, Tile) are an
  option: Window > Arrange > Floating Windows (MDI), or Preferences >
  Workspace; Tabbed Documents brings the tabs back.
- **A status bar under each picture**, as today's Photoshop: its zoom
  (typed in it), then what its menu shows (sizes, profile, dimensions,
  the tool, timing).
- **Type:** right-to-left and left-to-right buttons in the options bar and
  the Paragraph panel; **Arabic kashida** (Paragraph > Insert Kashida:
  None, Short, Medium, Long, Stylistic) lengthens justified Arabic lines at
  the places a scribe would, one a word.
- **New tools:** the Magnetic Lasso (sides that cling to edges as you go,
  its Width, Contrast and Frequency), the Triangle shape, the Frame tool
  (K: a box or an ellipse that a picture fills).
- **The selection tools as Photoshop's:** a drag inside the selection
  moves its outline, not the pixels (Ctrl+drag moves the pixels); a click
  inside deselects (the Magic Wand: selects again); the arrow keys move the
  outline; Shift held after the drag began makes a square or a circle, Alt
  draws from the middle; the Polygonal Lasso's sides at 45 degrees with
  Shift; the Magic Wand's Contiguous.
- **More of Photoshop's ways:** the Gradient at 45 degrees with Shift; the
  Paint Bucket's Contiguous and All Layers; the Zoom tool zooms to a box
  dragged; the number keys set the layer's opacity with the tools that do
  not paint, and two typed quickly set that value (4, 5: 45 %); a click
  (no drag) with a shape tool asks its size (Create Rectangle, Ellipse,
  Polygon...: width, height, From Center); the Move tool's Shift+click
  picks another layer to move with the first, Ctrl+click picks with
  Auto-Select off; Alt swaps Dodge and Burn.
- **A new About box:** a banner with the icon, the version, pages for
  What's New and Credits, Copy Info (the version, system and screen, for a
  report).
- **One gray everywhere:** the workspace, the toolbar, the options bar and
  the panels in the same face color, tabs as the docked panels' in every
  dialog; the dock's header in the title bar's blue.
- **Panels docked as today's Photoshop has them** (the toolkit's new
  `retroui/dock`): down the right, Color / Swatches / Gradients / Patterns,
  Properties / Adjustments / Libraries and Layers / Channels / Paths open,
  the rest as a strip of icons beside them (a click shows that panel
  beside the strip). Drag the bars between groups to share the height,
  double-click a group's tabs to fold it, the arrows at the top of a
  column collapse it to icons, its left edge sizes it. A panel dragged by
  its tab goes into another group, between groups (a group of its own),
  to the left of the dock (a column of its own) or out over the documents
  (a floating palette, dragged back by its title bar). Each panel's menu
  has Close and Close Tab Group; Window shows a closed panel where it was.
  The workspace (Window > Workspace) keeps it all.
- **The Layers panel as Photoshop's:** a filter (by kind -- pixels,
  adjustments, type, shapes, Smart Objects -- or by name, with its on/off
  switch), the blend mode and Opacity, the four locks (transparent pixels,
  image pixels, position, all) and Fill, and at the bottom Link, Style,
  Mask, Adjustment, Group, New, Delete. Linked layers (and layers picked
  together) move together; a layer whose position is locked does not
  move, one whose pixels are locked is not painted.
- **Adjustment Presets** in the Adjustments panel: 36 looks in six kinds
  (Portraits, Landscapes, Photography, Creative, Black & White,
  Cinematic), each shown on your image; a click puts its adjustment
  layers on in a group. Your own: pick adjustment layers, then the
  panel's menu > Save Adjustment Preset (My Presets); Import and Export
  (.radj); Batch: Apply a Preset to Files.
- **New adjustment layers: Clarity, Dehaze, Grain** (Layer > New
  Adjustment Layer, the Adjustments panel; set in Properties). Clarity and
  Grain look at the pixels around each, so the composite does them
  between the layers under and over them.
- **Layer > Layer Cleanup:** empty layers and groups (and, when asked,
  hidden ones) thrown away; layers still called "Layer 3" named after what
  they hold ("Blue Shape", the words of a type layer, "Gradient Fill").
- **Layer > Harmonize:** a placed object's colors and light made to fit
  the picture, and a shadow cast away from where the light comes from
  (with a darker touch where it stands), on a layer under it.
- **Colorize** (Filter > Neural Filters): click the picture to put colors
  on it; each runs out along what is alike and stops at edges, the
  picture's light kept.
- **Content-Aware Expand:** drag the Crop tool's handles past the image;
  with Fill: Content-Aware the new room is made up from what is near it.
- **The Artboard tool** (with the Move tool, V): drag a box for an
  artboard, drag one by its name to move it with all on it, sizes (A4,
  Phone, Square, HD) in the options bar; File > Export > Artboards to
  Files saves each as a PNG.
- **Dynamic Text** (Paragraph panel): text in a box drawn as big as fills
  the box -- size the box, the text follows.
- **The color picker on the canvas:** Alt+Shift + the right button on the
  image with a painting tool (a long press on a tablet): a square of
  shades and a strip of hues where you press; move to pick.
- **The healing tools as Photoshop's:** the Spot Healing Brush's Type
  (Content-Aware, Create Texture, Proximity Match); the Patch's Source /
  Destination, Transparent and Content-Aware (Structure, Color).
- **Quick Actions** in Properties for what is picked: Remove Background,
  Select Subject, Auto Tone and Color on a picture; Warp, Rasterize on
  type; Select and Mask, Content-Aware Fill, Layer via Copy on a
  selection.
- **A faster engine** (a 12-megapixel image, 8 layers, 2 cores; `tools/benchphoto.nim`):

  | | before | now |
  |---|---:|---:|
  | composite, the whole image | 619 ms | 257 ms |
  | composite, a 400 x 400 part | 9.1 ms | 5.0 ms |
  | brush stroke + composite | 333 ms | 186 ms |
  | Gaussian Blur 10 px | 240 ms | 192 ms |
  | Add Noise | 836 ms | 77 ms |
  | layer style made again | 827 ms | 389 ms |
  | save .rpd | 3470 ms | 1890 ms |
  | open .rpd | 2060 ms | 1070 ms |
  | flattened copy | 631 ms | 282 ms |

  The blend modes that mix each channel alone use a table, and over opaque
  pixels skip the divisions (to the same pixel); Curves, Levels and the
  other adjustments of each channel alone use a table by channel instead of
  the 3-D one; layer styles blur and measure distances along rows (kind to
  the cache) on all the cores; Add Noise is drawn from a table on all the
  cores; .rpd files are packed at the quick level (a little bigger) and
  their layers unpacked at once on all the cores; the resampler's loops are
  laid out for each number of taps.
- **Fixed:** fonts got from Google Fonts were listed but drawn in DejaVu
  Sans: they are now taken from Google's font repository (whole TTFs, the
  plain styles before the variable ones), each file checked before it is
  installed (WOFF/WOFF2, CFF-only and broken files refused; an Arabic family
  must have Arabic letters), and a font that cannot be read says why in the
  Character palette ("Drawn in DejaVu Sans: ...").

**Toolkit**

- `retroui/dock`: docked panels (groups of tabs, columns collapsed to icons,
  fly-outs, floating palettes, drag and drop of panels, kept as JSON).
- `retroui/photocc`: Layer Cleanup, Harmonize with a shadow, Colorize from
  color hints, Content-Aware Expand, artboards; `photosmart`: Spot Healing
  types, the Patch's options; `photodevelop`: Dehaze; the composite:
  Clarity and Grain layers; `textengine`: Dynamic Text (`fit`,
  `fitScale`); `photowidgets`: the on-canvas color picker
  (`hudPickerRects`, `drawHudPicker`, `hudPick`); `canvasSizeAt`.
- `retroui/photopresets`: Adjustment Presets -- 36 built in, put on an image
  as adjustment layers, their look on pixels, files, batches.
- `aboutBox`: a banner (the icon from a PNG or a glyph, name, version,
  tagline, a rainbow), pages of What's New and Credits, Copy Info
  (`aboutInfo`, `systemName`). MDI windows and dialogs default to the
  face gray; `beginTabs` in the palette look fills its page.
- `photo`: `moveSelection`, `shiftedMask` (the outline moved, the pixels
  stay); `photopaint.bucketFill`: `contiguous`, `allLayers`;
  `photowidgets`: `zoomToRect`, a status strip under the view
  (`statusW`, `statusRect`); `textengine`: kashida (`ParaStyle.kashida`),
  `magneticPath` (live-wire edges) in `photocc`.
- The photo engine: Lock Image Pixels, Lock Position and linked layers
  (`lockPixels`, `lockPosition`, `link`, `linkLayers`, `movedLayers`);
  the layer rows show links; MDI palettes can be `bare` (no title or
  frame).

## 0.10.0

**Retro Photo 4.0: the tools as Photoshop has them today**

- **New tools:** the Perspective Crop (four corners dragged onto the
  slanted thing, made straight), the Background Eraser (samples the color
  under its middle, erases it -- Once / Continuous, Contiguous / Discontiguous,
  Protect Foreground; the Background becomes a layer), the Color Replacement
  tool, the Freeform and Curvature pens, the Star and Spiral shapes. The
  Crop tool works as today's: handles pressed and dragged, Enter or the task
  bar commits.
- **The Move tool comes first, picking what you click** (Auto-Select on): the
  thing on the page under the click -- type, a shape, a placed picture, as
  far as its mask shows it, within a few pixels of a thin line (a finger's
  width on a touch screen) -- before a layer as big as the page, and the
  page before a texture laid over all (grain, light); not hidden layers or
  groups. The Layers palette scrolls to the layer picked; the click that
  picks a layer moves it (it does not grab its handles).
- **Smarter selections:** Select Subject and Remove Background know skin
  and go over the subject's edge a second time, finer.
- **Illustrator's path tools** (Layer > Path Operations): Merge Shape
  Components, Offset Path, Outline Stroke, Simplify, Reverse Path Direction,
  Join -- outlines fitted with curves, holes kept as holes.
- **Neural Filters** (Filter > Neural Filters): JPEG Artifacts Removal,
  Photo Restoration, Depth Blur, Color Transfer, Harmonization, Super Zoom,
  in a workspace of their own, output to a new layer or the current one.
- **Save Adobe PDF** with Photoshop's presets -- for the web, for print, for
  a press -- up to 3500 pixels an inch, CMYK, crop marks and bleed, type
  and shapes as outlines (they stay sharp at any size); **File > Automate >
  PDF Presentation** puts several documents in one PDF.
- **Opens PDF and Illustrator (.ai) files**: a page as pixels, or its
  drawing as shape layers (the Import PDF dialog: page, resolution); opens
  and saves **PostScript and EPS** (its picture or its preview).
- **Arabic on the canvas:** the alignment buttons go the way Arabic reads,
  justified Arabic is lengthened at its joins (kashida) before its spaces,
  Arabic-Indic and Persian digits, the arrow keys move the way the text
  runs.
- **Type > Get Google Fonts...** (and "+ Google Fonts" in the Character
  palette): search the catalog, a family downloaded into the app's folder,
  ready at once.
- **Layer Comps** keep positions too and are saved in the document; the
  **Libraries** panel keeps colors, styles and graphics between documents.
- Filters preview **on the canvas** as they are set (Preview).
- **The Open dialog shows the file** (pictures, Retro Photo and Photoshop
  documents, PDFs) and a picture of it while it opens.
- Documents in **windows** again by default (Preferences > Workspace:
  tabs); a new **icon**; Exit and the close box **ask before leaving
  unsaved work**; the open documents **come back** at the next start
  (Preferences: Reopen Documents).
- Retro Photo's documents are **.rpd** (no version in the name; .rp3 files
  still open), with a picture inside for the file lists.
- `examples/magazine.nim`: a three-page magazine made with the engine, tool
  by tool, saved as .rpd and exported as a PDF presentation.
- **Starts eight times faster:** the window is up in under a tenth of a
  second (it took 0.6 s: the printing inks' table, for the Info palette's
  CMYK, is made only when first needed, and then on all the cores).

**Retro Files 2.1**

- **The Columns view** (as Finder and DeskFiles have it): each folder of
  the way a column with its count, a sort button and "so many folders · so
  many files" under it; the picked file's preview in a column of its own.
  Left and Right go up and into folders, Up and Down along a column, typing
  goes to a name; a folder picked with the keys shows what is in it. Details
  / Icons / Columns buttons beside the address.
  More columns than fit scroll sideways, with a scroll bar under them (the
  newest kept in view; Shift + the wheel or a finger too) while the preview
  stays put at the right; a folder just opened has nothing picked yet, as
  in Finder.
- **Viewers for PDF** (the pages one under another, drawn on worker threads
  at the size shown; page box, zoom, as wide as the window), **video** (in
  the window on Linux and Android) and **sound** (a player with the folder's
  sounds as a play list, played on in order); a **slide show** in the
  picture viewer.
- **Pictures of PDFs and videos** in the lists and the preview (the first
  page; a frame of the video, a little way in when it starts black, with a
  play mark).
- **Rename several at once** by a pattern ("Holiday ###", find and replace,
  the letters' case) with the new names shown first; **Edit > Select
  Matching** (Ctrl+Shift+A: *.jpg *.png); **File > Duplicate** (Ctrl+D);
  **Tools > Open Terminal Here** (Ctrl+Alt+T); Rename and Refresh buttons.
- Faster: the column view makes only the rows in view (a folder of 5000
  files scrolls in under a millisecond a frame); the window is up in 25 ms
  (GStreamer is started by the first video picture, on a worker thread).

**Toolkit**

- `fileColumns` and `fvColumns`; `batchNames`, `renameAll` (names that swap
  places too), `selectMatching`, `globMatch`; `FileListEvent.preview`.
- **`retroui/pdfview`**: `openPdfView`, `pdfView` (pages drawn on workers at
  the size shown, zoom, page in view), `pdfPage`, `pdfPreview`,
  `addPdfPreviews`. `pageAsync` and `addPageReader` draw pages of documents
  on the worker threads.
- `audioView` (a sound file's player; `videoView(audio = true)`),
  `videoFrame` and `addVideoPreviews`; Android: `media.frame`.
- `openTerminal`, `canOpenTerminal`.
- `nimble photoapk` / `nimble apk`: 4.0 / 11 and 2.1 / 21; `nimble magazine`
  makes the sample magazine.
- `addPictureReader` teaches every picture list, preview and Open dialog a
  kind of file; `windowIcon` (the taskbar's picture), `busyPicture`,
  `filePicker(preview = true)`.
- New modules: `photopdf`, `pdfread` (a PDF reader: xref streams, object
  streams, damaged files, TrueType / CFF / Type 1 / Type 3 fonts, shadings,
  functions), `photoimport`, `photoneural`, `photovector`, `fetch`,
  `googlefonts`.
- Fonts named in a PDF but not in it (the standard 14) are drawn at
  Adobe's widths: the words fill their lines as they should.
- Tooltips sit above the pointer on tablets and phones (Android's mouse
  pointer, big, hid them under it); under its arrow on desktops, as before.
- **Fixes:** a data race when the screen was drawn on several threads with
  big pixel icons (it could crash a window full of file icons); PDF pages
  drawn on several threads at once shared objects (fresh ones each now);
  GStreamer no longer ends the program on a machine without sound (it
  plays silent).

## 0.9.0

**Retro Photo 3.9: today's Photoshop, for its tutorials** (drawn as 1994 drew)

- The menus as Photoshop CC has them -- File, Edit, Image, Layer, Type,
  Select, Filter, Plugins, View, Window, Help -- so a tutorial's paths work as
  written: Image > Adjustments > Curves, Image > Mode, Image > Image Rotation,
  Edit > Free Transform and Edit > Transform (Again, Rotate 180° / 90°, Flip),
  Layer > New, Layer > Layer Mask (Delete, Apply, Disable), Layer > Rasterize,
  Select > Modify, Select > All Layers, Filter > Camera Raw Filter, Filter >
  Convert for Smart Filters, View > Show, View > Screen Mode, Window's panels
  A to Z. The Retro Photo 1994 key set keeps Photoshop 3's menus.
- **Edit > Search** (Ctrl+F): any command, panel or tool by a few letters,
  with where it is in the menus and its keys; Enter does it.
- Today's keys: Ctrl+T Free Transform, Ctrl+Shift+T Transform Again,
  Ctrl+Alt+Z Toggle Last State, Ctrl+Alt+F Last Filter, Ctrl+, Hide Layers,
  Ctrl+Alt+A All Layers, Ctrl+Alt+P Close Others, F12 Revert, F6 Color.
- **Free Transform as since 2019:** a corner keeps the proportions (Shift
  frees them; shapes the other way round), Ctrl moves a corner alone,
  Ctrl+Alt+Shift in perspective, Ctrl+Shift on a side skews. Preferences >
  Tools > Use Legacy Free Transform brings back the old Shift.
- **New panels:** Adjustments (with Properties), Histogram (with the
  Navigator and History; kept up as the image changes, from a sample of a
  million pixels), Gradients and Patterns (with Color and Swatches; eight
  patterns made in the program, those defined and loaded), Styles (fifteen
  layer styles: shadows, bevels, glows, gold, chrome, neon, glass, a 1994
  button; Shift adds; New Style keeps the layer's), Shapes, Tool Presets,
  Layer Comps (visibility and appearance kept by name), Clone Source (five
  sources), Glyphs (with Character and Paragraph; recently used first).
- **The Contextual Task Bar** under the image: the next steps for what is
  there (Select Subject, Remove Background, Select and Mask, Feather,
  Invert, Mask, Fill, Deselect, Warp Text, Commit / Cancel a transform or a
  crop). Window > Contextual Task Bar or Preferences hides it.
- **New tools:** the Ruler (A, L, W, H in the options bar; Straighten Layer
  levels the photo), the Color Sampler (four points an image, their colors
  in the options bar), the Magic Eraser (a color made transparent; the
  Background becomes a layer, as Photoshop does).
- Palette tabs that do not fit share the width, their names shortened
  (the full name as a tooltip).

**Retro Files 2.0: Windows 98 Explorer**

- The Standard Buttons with text labels under the icons (View > Toolbars >
  Text Labels: under, beside, none, text only): Back, Forward, Up, Cut,
  Copy, Paste, Undo, Delete, Properties, Views, New Folder, Folders, Two
  Panes, Preview, Search, Options.
- **View as Web Page:** at the left of the files, the folder's name large
  over a rule in the title color, and the selection described (its kind,
  size, date, a picture's preview, a total for several).
- Explorer 98's menus: File > New (Folder, Text Document), View > Toolbars,
  Status Bar, Explorer Bar (Folders, Preview), As Web Page, Arrange Icons,
  Folder Options; Tools > Find > Files or Folders (F3), Go to Folder
  (Ctrl+G). The Address label (Alt+D), the zone (the place the folder is
  in) in the status bar, Properties of the folder when nothing is selected.
- The **Small icons** view; Ctrl+wheel still steps through the icon sizes.
- Keys: F3 finds (as Explorer; Alt+P the preview pane), Ctrl+G, Ctrl+A.
- **Termux from the side panel:** picking Termux (or another app's folder)
  in the folder tree or the drive bar did nothing; it opens now (and asks
  for access the first time).

**Toolkit**

- **Buttons with a picture and a label, four looks:** `ButtonLook`
  (`blIconOnly`, `blTextOnly`, `blTextBelow`, `blTextBeside`); `button(label,
  pic, look)`, `barButton` for tool bars (the bar's look: `setToolbarLook`,
  a taller bar for text below), `buttonAt` placed by hand; a picture is an
  `Icon` or a glyph of the icon font (`glyphPic`); `labeledSize`,
  `drawLabeled` for your own. Tool buttons fill a taller bar.
- **`retroui/morecontrols`:** `rangeSlider` (two thumbs; drag the band to move
  both), `menuButton`, `splitButton`, `tagInput` (chips with ×; Enter or a
  comma adds, Backspace takes the last off), `autocomplete` (a text box
  whose matches drop under it), `knob`, `led`, `accordionHeader`,
  `timeline`, `pill`. In the gallery's More page.
- `fvSmallIcons` for `fileList`; `iconView(oneLine = true)`.
- **Less memory:** where there is no graphics device (no /dev/dri: a
  server, a container, a VM without one), automatic drawing no longer
  starts OpenGL only to find a software renderer: an app takes some 15 MB
  instead of 88 MB. `$RETRO_GPU` now wins over the drawing kept in the
  settings. `nimble apps` strips the binaries (about 14 % smaller).
- `paletteTabs` fit any number of tabs.
- Shortcuts can use the comma and the period ("Ctrl+,").
- `retrokit doctor` knows the NDK is fetched by itself and the signing is
  built in.
- `retroapk`: the compiled pieces go to the user's cache folder
  (`~/.cache/retro/apk`), not beside the source; `--clean` removes them
  after, `--work:DIR` puts them elsewhere.
- `nimble photoapk` / `nimble apk` give the version and its code (3.9 / 10,
  2.0 / 20).

**The repository**

- Every module has a header and every exported routine a doc comment.
- `.github/workflows/ci.yml`: the tests and the fuzzers on Linux, every
  example built on Linux, Windows and macOS, the APKs built and kept.
- `CONTRIBUTING.md`; `.gitignore` keeps out builds, compiled examples and
  tests, and the generated `docs/api`.

## 0.8.1

- **A font from a file:** `setUiFontFile` / `loadUiFontFile` (a .ttf of the
  user's, its bold found beside it) make it every app's font (`ufFile`);
  `appearanceSettings` has "A Font File..." and `storeAppearance` keeps it.
  A pixel font (a bitmap font made outlines, as the Windows 3.1 and 98 ones
  people convert) is found to be one and drawn at whole multiples of its
  pixels, crisp at 100 %, 2x and in between (`pixelGrid`).
- **Kawkab Mono**, the new default font of every app: monospaced Arabic
  and Latin (Abdullah Arif's, with Source Code Pro's Latin; SIL OFL 1.1),
  regular and bold. A light hinter fits its stems to whole pixels and its
  size is set so each letter is a whole number of screen pixels wide, at
  100 %, 2x and in-between scales, so it is crisp everywhere and lines up
  in columns. `ufKawkab`; Retro Sans (`ufRetro`) and DejaVu Sans
  (`ufSmooth`) are still there, in `appearanceSettings` too.
- The panes of `split` (and `sidePane`) scroll when what they hold is
  taller than they are: their own scroll bar, the wheel, a finger, Tab.
- What split panes, scroll panels and MDI windows hold never makes the
  window scroll sideways (`beginClipped` / `endClipped` for your own).
- Grid cells, headers and totals too long for their column end in "...".
- Progress cells of a grid write their figure in two colors, as a 3.1
  gauge does, so it reads over the bar and beside it.
- `iconColumn` takes pixel icons by name ("Sheet", "pxSheet"), as its
  documentation said.
- `factList`: a label too long for its column puts the value under it
  instead of over it.
- `branch` with an icon of its own and an id did not compile when its
  arguments were expressions.
- `panel`: a framed white area with padding that scrolls when what it
  holds is taller (the content area of a business app).
- **Excel files:** `retroui/xlsx` reads .xlsx workbooks (shared strings,
  numbers, dates from their styles, both date systems) and writes plain
  ones (`readXlsx`, `writeXlsx`).
- **Sealed files:** `retroui/vault` seals data with a password or PIN
  (Monocypher, vendored: Argon2id and XChaCha20-Poly1305): `newVaultKey`,
  `seal`, `unseal`, `isSealed`, `vaultKeyFor`, `wipe`.
- `retroui/templates`: `#[tags]#` filled from a table (`fillTags`, with
  filters: `|words`, `|words-ar`, `|long`, `|long-ar`, `|n3`,
  `|ar-digits`, `|upper`...), blanks to ask (`#[?Purpose]#`), and amounts
  in words in English and Arabic (`amountWords`, `numberWords`,
  `arabicNumberWords`; Omani rials and baisa by default).
- Reports: `setBackground` puts a picture (a letterhead) behind every page.
- `editArea` wraps long lines at the words (`wrap = false` for the old
  sideways scrolling); Up, Down, Home and End go by the lines as shown.
  `editAt` takes `wrap` too.
- `focusFirstText()`: the next text box drawn takes the focus (a dialog
  that asks for a PIN can be typed into at once).
- A wrapped paragraph keeps its direction on every line: an English line
  that starts with an Arabic word is still laid out from the left (and
  the other way round). The marks U+200F and U+061C count as right to
  left.
- Charts write every category label when each has some room (shortened
  with "..." when long) instead of every other one.
- Touch: a tap that opens a row of a list (`tapActivates`) leaves nothing
  selected, so the next tap opens again instead of adding to a
  selection; `filePicker` forgets what was selected the last time it was
  open, and starts on the file it was given.
- **Image editing:** `retroui/photo` (documents of layers with 16 blend
  modes, a soft selection, alpha channels, Quick Mask, paths, tile-based
  undo of pixels, selections and paths, transforms by four corners
  (`warpedPixels`: scale, skew, perspective, distort, rotate), Apply Image
  and Calculations, .rp3 / PNG / JPEG / BMP files, size limits
  `sizeOk`), `retroui/photopaint` (brushes, the painting tools with Erase to
  Saved and the stamp From Snapshot / From Saved, bucket, gradients, lines
  with arrowheads, type, paths filled, stroked and edited point by
  point), `retroui/photofx` (over 45 filters with Shear and Extrude, Levels,
  Curves, Color Balance, Hue/Saturation by color range, Selective Color,
  Variations, Color Range, previews; a quick median for any radius) and
  `retroui/photowidgets` (the document view with zoom, rulers, marching ants
  and a Quick Mask of any color; the color picker, the curves, levels and
  shear editors, brush, swatch and layer rows). `examples/photo.nim` is
  Retro Photo 3, an image editor of 1994 made with them.
- **Warps:** `retroui/photowarp` -- Liquify on a mesh (`LiquifyMesh`:
  `push` for the Forward Warp, `reconstruct`, `twirl`, `pucker` / bloat,
  `reconstructAll`; `liquifyImg` of the whole, a part or a preview), Lens
  Correction (`LensCorrection`: distortion, red/cyan and blue/yellow
  fringes, vignette, vertical and horizontal perspective, angle, scale,
  the edges transparent, extended or of a color; `lensImg`) and
  Straighten (`straighten`: turned and cut to the biggest upright
  rectangle it fills, `innerRect`). Retro Photo has Filter > Liquify...,
  Filter > Lens Correction... and the crop tool's Straighten.
- **Styled type:** `retroui/textengine` sets text as an image editor does:
  any TrueType font of the system (`systemFontDirs`, `addFontDir`,
  `scanFonts`, `fontFamilies`, `fontStyles`, `fontFace` with faux bold
  and italic for the styles a family lacks) or the built-in ones; per
  character (`CharStyle`) the font, size, color, tracking, kerning on or
  off, leading, baseline shift, horizontal and vertical scale, faux bold
  and italic, all caps, small caps, superscript, subscript, underline,
  strikethrough; per paragraph (`ParaStyle`) the alignment (left, center,
  right, four justifications), indents, space before and after, the
  direction; point text or text in a box (wrapped at the words);
  right-to-left and joined Arabic; warps (`TextWarp`: Arc, Arc Lower and
  Upper, Arch, Bulge, Shell, Flag, Wave, Fish, Rise, Fisheye, Inflate,
  Squeeze, Twist, horizontal or vertical, with distortions) and text along
  a path. `layoutText` (the caret, `charAt`, `lineMove`, `wordLeft`...),
  `renderText` / `renderTextInto`, the caret and clicks on warped text
  (`caretLine`, `charAtDrawn`, `placePoint`), editing by spans
  (`insertText`, `deleteText`, `restyle`, `styleAt`), `scaled`, `moved`,
  JSON (`toJson`, `textFrom`). `ttf` reads a font's names, weight and
  slant (`family`, `style`, `weight`, `italic`, `faceInfo` without loading
  it), .ttc collections (`fontCount`, `parseFace(data, index)`), the
  underline's place and the outlines (`contours`).
- `retroui/textwidgets`: `fontCombo` (each family shown in its own letters),
  `fontStyleCombo`, `fontSample`. `combo` takes `preview` to draw its
  items (`ItemPreview`). Fills and polygons of a see-through color are
  drawn see-through (a selection's highlight over a picture).
- **Type layers and layer styles** (`retroui/photo`): `Layer.text` (a type
  layer: `isText`, `addTextLayer`, `setText`, `drawText`,
  `rasterizeText`, `rasterizeAllText`), kept editable through undo
  (`touchLayers`), Image Size (set again, sharp), Crop and Canvas Size,
  duplicated, merged and saved in .rp3. Layer styles (`Layer.fx`,
  `LayerFx`, `Effect`, Fill Opacity `fill`): Drop Shadow, Outer Glow,
  Gradient and Color Overlay, Satin, Inner Glow, Inner Shadow, Stroke
  (outside, inside, centered), Bevel and Emboss (inner, outer, emboss,
  pillow) -- made by `retroui/photostyles` (`defaultEffect`,
  `renderFx`, distance fields and blurs on all the cores), kept until the
  layer or the style changes, merged down, scaled by Image Size, saved.
  `layerRows`: a "T" for type layers (`thumbGlyph`) and an "fx" mark
  (`fx`, `fxOff`, `fxClicked`). Pixel icons for the alignments, the
  character switches, Warp Text, type on a path, layer styles, the
  Character and Paragraph palettes.
- Retro Photo: the Type tool of today -- type on the image (a click: a
  line; a box dragged: a paragraph; a click on the work path: along it),
  with the caret, selections, the keys and the clipboard; the Character
  and Paragraph palettes, Warp Text, Layer > Layer Style (every effect,
  copy, paste, hide), Layer > Type, Rasterize, and a new Layer menu. Text
  is still text after a move, an undo, an Image Size; painting or a filter
  on it asks to rasterize it first.
- `pictureBox` (photowidgets): a framed box with a picture fitted in it,
  where the mouse goes (`toPicture`) and whether it is dragged.
- **Layer masks and adjustment layers** (`retroui/photo`): a layer's
  `mask` (gray: white shows, black hides; `maskOff`), painted on when
  `editMask` is on (`layer` gives it; `current` the layer itself);
  `addLayerMask` (Reveal All, Hide All, Reveal / Hide Selection),
  `removeLayerMask` (thrown away or applied). Adjustment layers
  (`newAdjustmentLayer`, `setAdjustment`, `Adjustment`) change what is
  under them where their own pixels -- their mask -- let: Levels, Curves,
  Brightness/Contrast, Color Balance, Hue/Saturation, Selective Color,
  Vibrance, Exposure, Photo Filter, Black & White, Channel Mixer,
  Threshold, Posterize, Invert (`adjustmentFn` in `retroui/photodevelop`;
  composited through a 33^3 color table). Masks follow Image Size, Canvas
  Size, Crop, Flip, Rotate and Content-Aware Scale (`pixelLayers`), merge
  down with their layer and are kept in .rp3 files. Painting on any mask
  is gray (`Layer.gray`).
- 13 more blend modes: Color Burn, Linear Burn, Darker Color, Color Dodge,
  Linear Dodge (Add), Lighter Color, Vivid Light, Linear Light, Pin Light,
  Hard Mix, Exclusion, Subtract, Divide (`LayerModes` and `PaintModes`
  in their families).
- `touchLayers`: adding, removing, moving layers, masks and adjustment
  layers, and changing their settings, is undone without copying the image.
- `layerRows` shows a layer's mask beside its thumbnail (framed when it is
  painted on, crossed out when off) and an icon (`LayerRow.maskThumb`,
  `maskActive`, `maskOff`, `icon`; `LayerRowsEvent.maskClicked`,
  `thumbClicked`). Pixel icons for adjustment layers and layer masks.
- **Smart tools, on the device:** `retroui/photosmart` -- Content-Aware
  Fill (PatchMatch from a small copy up, lines that meet the hole carried
  into it, its colors made to meet the surroundings), healing (`heal`:
  another place's texture with the light and color of where it goes), the
  Spot Healing Brush, the Healing Brush and the Patch (`spotHeal`,
  `healStroke`, `patch`), red eye, Select Subject (what stands out from
  the picture's edges, in focus, near the middle, refined by GrabCut and
  a guided filter) and Select Sky, Content-Aware Scale (seams of least
  detail on a small copy, the subject and skin spared) and enlarging with
  Preserve Details (`enlarge`; Lanczos resampling, `rsLanczos`, in
  `retroui/photo`). Also a minimum cut of a graph (`CutGraph`, `maxflow`,
  Boykov-Kolmogorov). Retro Photo has them as tools (J), in Edit (Content-
  Aware Fill, Content-Aware Scale...), Select (Subject, Sky) and Image Size.
- `photopaint`: a stroke tells its document, layer, coverage and stamp
  offset (`strokeDoc`, `strokeLayer`, `coverage`, `stampOffset`).
- **Develop:** `retroui/photodevelop` makes a photo's everyday corrections in
  one go, as camera raw programs do: white balance (temperature, tint),
  exposure, contrast, highlights, shadows, whites, blacks, clarity,
  dehaze, vibrance, saturation, noise reduction (of the light, edges
  kept; of the color), sharpening, vignette and grain (`Develop`,
  `developImg`, `develop`), with Auto (`autoDevelop`), presets
  (`developPresets`, `$` / `parseDevelop` to keep your own) and quick
  previews of the whole or of a part 1:1 (`smallCopy`, `developBase`).
  Highlights, shadows and clarity follow the light around each pixel
  (a guided filter: edges kept, no halos). Also Auto Tone, Auto Contrast,
  Auto Color, Shadows/Highlights, Vibrance, Exposure, Photo Filter (20
  filters), Black & White (with a tint), Channel Mixer, and Reduce Noise
  (`detailImg`). Retro Photo has them in Image > Adjust and
  Filter > Develop... (Ctrl+Shift+A).
- **All the cores:** `retroui/parallel` shares work out among the
  processor's cores (`parallelFor`, `parallelRows`, `parallelChunks`;
  `threadCount`, `setThreadCount`, $RETRO_THREADS). The image engine uses
  it everywhere: compositing, the filters and adjustments, resampling,
  rotating, the histogram, JPEG decoding, the view. A 24 megapixel photo
  opens, blurs and sharpens in about half a second on two cores.
- The image engine is quicker on one core too: the gaussian blur in whole
  numbers in strips (a big radius through a smaller copy), adjustments of
  a big picture through a 3D colour table, resampling with its weights
  worked out once, filters written back without copies (`writeBack` with
  a `base` for previews made again and again). `mipLevel` keeps smaller
  copies of the image up to date where it changed: a zoomed-out view is
  drawn smoothly from them.
- A JPEG encoder: `encodeJpeg(bitmap, quality)`.
- MDI palettes: an `MdiWindow` with `palette` floats over the documents
  with a thin title bar and is never the active document; `sizable`,
  `flush` (no padding: a canvas); `paletteTabs`, `paletteSize`,
  `mdiIsActive`, `mdiAreaRect`.
- 35 more pixel icons: the tools of an image editor (marquee, lasso,
  magic wand, airbrush, rubber stamp, smudge, dodge, burn, sponge, the pen
  and its arrow, add, delete and convert point) and the mask and screen
  modes.
- `focusFirstText(inDialog = true)`: the first text box of the dialog
  being opened takes the focus, not a box of a palette drawn before it.
- `autoFocus` (true): false keeps the first box of a palette from taking
  the keys when nothing has the focus (a canvas program); dialogs still
  focus their first control.
- An empty `label("")` no longer takes the whole row.
- Palettes scroll when what they hold is taller than they are (a short
  or touch screen); `mdiWindowSize` gives the size a document window needs
  for its content.
- `picturesDir()` (the phone's Pictures with the access to all files, the
  user's Pictures on a desktop) and `askStorage` / `storageDialog`: asks
  for Android's "All files access" once, with the reason, or goes on in
  the app's own folder.
- `filePicker`: several pickers in one program (Open, Save As, Place) no
  longer reset each other; saving puts the focus in the file name.
- **Photoshop documents:** `retroui/psd` reads .psd and .psb (8, 16 and 32
  bits; RGB, grayscale, CMYK, Lab, indexed, duotone, bitmap,
  multichannel; RLE and ZIP data, with or without prediction): the
  layers, groups (`lsct` with the group's own blend mode), masks (with
  the "real" mask beside a vector mask), vector masks (`vmsk`, `vsms`:
  the path records and their combinations), shape strokes (`vstk`), fill
  and adjustment layers, effects and other action descriptors (a reader
  and now a writer: `descriptorData`, `psdObj`, `psdRgb`...), the merged
  picture, the resolution and the light's angles. `writePsd` writes them
  back (RGB, grayscale or CMYK; .psb when big) with any extra blocks
  (`PsdLayer.extra`, `vectorMaskData`).
- `retroui/photofiles`: any picture in, any picture out. `openPicture`
  (Retro Photo, Photoshop, PNG, JPEG, BMP, GIF, TIFF, Targa), `docOfPsd`
  (groups that pass through give their opacity and masks to their
  layers, others are merged into one; shape layers stay shapes; clipping
  masks, layer styles, Levels, Curves, Hue/Saturation with its ranges,
  Color Balance, Brightness/Contrast, Exposure, Vibrance, Selective
  Color, Channel Mixer, Black & White, Invert, Threshold, Posterize;
  gradient fills with all their stops and the five styles), `psdOf` /
  `savePsd` (shapes as fill layers with vector masks, styles as
  Photoshop's effects, adjustments, clipping, masks), `exportPicture`
  with `ExportOptions` (JPEG quality and 4:2:0, PNG compression, PNG-8
  and GIF with a palette and dither, TIFF compression -- CMYK
  separations for a CMYK image --, Targa RLE, BMP, transparency or a
  matte, scaled). All 316 files of psd-tools' test set open.
- **Shape layers** (`retroui/photoshapes`): `rectPath` (rounded),
  `ellipsePath`, `polygonPath` (stars, smooth corners), `linePath` (with
  arrowheads), `svgPath` (SVG path data), 19 `CustomShapes`
  (`customPath`), `combine` with the path operations (`PathOp`: combine,
  subtract, intersect, exclude; `SubPath.op`, `joined`). `ShapeData`: a
  fill and a stroke (`ShapePaint`: none, a color, a gradient through
  `GradientStop`s; inside, centered or outside; caps, miter, round or
  bevel joins; dashes), drawn sharp (`renderShape`, exact coverage in
  bands on every core) after every resize, turn, flip, crop or transform
  (`mapShape`, `quadMap`), kept in .rp3 and undo; `shapeMask` for vector
  masks; `gradientT` lays gradients out as Photoshop does. `Raster`:
  `edge` (outlines past the sides), `accumulate`, `clear`.
- **Clipping masks:** `Layer.clipped` -- a layer shows only where the
  layer under it does (its effects too), composited directly.
- **Printing inks, Lab, duotones:** `retroui/photoinks` models how cyan,
  magenta, yellow and black print on paper (Neugebauer's mixing of the
  inks and their overprints, dot gain, black generation, the total ink
  and black limits: `InkSetup`, `setInks`): `inkOf`, `printed`,
  `printedFast`, `proofOf`, `inGamut`, `gamutDistance`; Lab (`labOf`,
  `fromLab`, `labBytes`) and duotones (`DuotoneInk`, `duotoneTable`,
  `defaultDuotone`). `retroui/photo` has the CMYK Color, Lab Color and
  Duotone modes (`toCMYK`, `toLab`, `toDuotone`; `channelCount`,
  `channelNames`, `channelGray`, `showChannel`; one channel edited keeps
  the others in its own space), Proof Colors and the gamut warning
  (`Doc.proof`, `gamutWarning`, drawn by the view); `toCmyk` gives the
  printing inks.
- **Brushes:** `BrushDynamics` -- size, angle and roundness jitter, the
  smallest size, scattering (across or both ways), the dabs' count, flow,
  opacity and flow jitter, hue, brightness and foreground/background
  jitter -- and symmetry painting (`SymmetryKind`: vertical, horizontal,
  dual axis, radial and mandala with up to 16 axes; `symmetric`). A
  stroke's own buffers are made in 64-pixel tiles only where it paints
  (a stroke on a 96 megapixel image no longer takes 576 MB).
- **Filter Factory plug-ins:** `retroui/filterfactory` runs filters written
  as four formulas in the language of Adobe's Filter Factory (the
  channels, the place, eight sliders, `src`, `rad`, `cnv`, `sin`, `mix`,
  `scl`, `rnd`, `? :`...; `compileFormula`, `compileFilter`, `filterFn`
  on every core) and keeps them as plug-in files (`savePlugin`,
  `loadPlugins`, `builtInPlugins`: twelve to start with).
- Adjustments as Photoshop makes them: Curves through a natural spline,
  each channel's curve or levels before the master's, Hue/Saturation with
  the master's lightness first and the ranges' own limits (`HueRanges`,
  `rangeMask`).
- The busy box comes up sooner (a quarter of a second), names what is
  being done (nested work keeps the outer name, `busyLabels`) and shows
  how far it has got: opening and saving pictures (deflate and inflate
  quicker, PNG with a quick filter choice, JPEG decoded in bands on every
  core), filters, compositing. An image of one plain layer is drawn from
  that layer without a copy (`simpleLayer`, `compPtr`, `compCopy`); with
  `-d:useMalloc` big pictures give their memory back when closed.
- Retro Photo 3.4: File > Open reads Photoshop, TIFF and Targa too;
  Save As keeps layers in .psd; File > Export > Export As... (every
  format with its options, scaled) and Quick Export as PNG / JPEG;
  Layer > Layer from File... (a picture as a new layer above the current
  one; also in the Layers palette's menu); the Shape tools (Rectangle,
  Rounded Rectangle, Ellipse, Polygon, Line, Custom Shape) as shape
  layers, paths or pixels, with fill, stroke and path operations; the
  Move tool, the arrow keys and Free Transform move shapes and type as
  what they are; Layer > Create Clipping Mask (Ctrl+Alt+G); Mode > CMYK
  Color, Lab Color, Duotone..., Printing Inks Setup..., CMYK Preview
  (Ctrl+Alt+Y) and Gamut Warning (Ctrl+Shift+Y), CMYK and Lab channels;
  the color picker warns of colors that cannot print; Smoothing,
  Symmetry and Brush Dynamics... for the brushes; Filter > Plug-ins with
  Filter Factory... and its plug-ins.
- **Retro Photo 3.5**, toward a Photoshop of today in the clothes of 1994:
  - Layers: groups (pass through or mixing their own way, nested,
    collapsed, moved, duplicated and merged whole; clipping to a group);
    Blend If; mask Density and Feather; Lock Layer; Align and Distribute;
    Bring to Front... (Ctrl+] and Ctrl+[); fill layers (Solid Color,
    Gradient, Pattern); Gradient Map and Color Lookup (.cube files and
    built-in looks) as adjustments and adjustment layers.
  - The History palette (states and snapshots, the History Brush paints
    any of them), the Navigator, the Properties palette (the canvas,
    rulers and guides; a layer's place, its mask's density and feather;
    an adjustment's or fill's settings; type and shape; Smart Filters).
  - Actions: recorded, played, steps turned off, stops, kept, saved and
    loaded (.actions); File > Automate > Batch... (an action on a folder of
    pictures, saved where and as asked), Fit Image....
  - An options bar under the menu bar (Window > Options Bar): each tool's
    settings, with sliders that drop down, selection modes, align
    buttons, the gradient's kinds.
  - Guides, the grid and snapping (View); Select and Mask...; the Quick
    Selection and Object Selection tools; the Remove tool and
    Content-Aware Move; the Mixer Brush; textured and dual brushes; a
    gradient editor with midpoints; the Path Selection tool.
  - Smart Objects: Convert to Smart Object, Place... (one), scaled,
    turned and distorted without loss, flipped, Smart Filters (changed,
    hidden or taken off later), Edit Contents (in a window of its own,
    saved back), Replace and Export Contents, New Smart Object via Copy.
  - Warp (a grid, or a style), Puppet Warp (pins: rigid, normal or
    distort), Perspective Warp (a plane laid out, then moved, made upright
    or level); the Blur Gallery (Field, Iris, Tilt-Shift, with Light
    Bokeh); Surface Blur; Skin Smoothing.
  - Photomerge (panoramas: perspective, collage or reposition, blended,
    cropped, the edges filled), Merge to HDR Pro (exposures fused), Load
    Files into Stack, Auto-Align and Auto-Blend Layers (panorama, focus
    stacking), Sky Replacement (painted skies or a picture, its edge and
    light).
  - Color profiles: read from JPEG, PNG, TIFF and Photoshop files,
    converted to sRGB (or kept and shown converted), Assign / Convert to
    Profile, embedded on export. Raw photos: DNG (Camera Raw: white
    balance and exposure on the light itself). Brushes from .abr and .gbr
    files, and saved as .abr.
  - Big images are saved in the background; Edit > Purge > Everything.
- New in the toolkit for it: `retroui/photomerge` (corners matched,
  RANSAC, `photomerge`, `exposureFusion`, `focusStackMasks`, Surface Blur,
  Skin Smoothing, skies), `retroui/photowarp` (`drawMesh`, Warp,
  `puppetWarp`, `renderSmart`, `variableBlur` and the Blur Gallery's
  radii), `retroui/iccprofile`, `retroui/rawphoto` (DNG, lossless JPEG,
  demosaicing, `developRaw`), `retroui/abr`, `retroui/photosave` (saving on
  a thread of its own), `popupSlider`, `filePicker(fmFolder)` (a folder),
  pixel icons for the selection modes and gradient kinds.
- **MS W98 UI**, the new default font of every app: martyr—'s outline
  conversion (2022, after Lev Leontev's 2019 one) of the MS Sans Serif of
  Windows 98, regular and bold, drawn on its pixel grid so it is crisp at
  every scale. **It comes with no licence**: its authors say it is free to
  use, but MS Sans Serif is Microsoft's (see
  `src/retro/fonts/NOTICE-MSW98UI.txt`). Build with `-d:retroNoW98` to
  leave it out; `setUiFont(ufKawkab)`, `ufRetro` or `ufSmooth` for
  another. Arabic and the icon glyphs fall back to the other fonts.
- **Control sizes:** `setControlSizes(csAuto / csDesktop / csTouch)` and
  "Controls" in `appearanceSettings`: on a tablet the desktop sizes by
  default (Automatic: touch sizes on phones only), touch sizes when asked.
- `beginStatusBar` / `statusRow` / `statusSep` / `endStatusBar`: a status
  bar of cells, clipped to itself. `pane`: a plain panel of a height.
- `tabStrip`: tabs torn off (dragged out) and moved (`tornOff`, `moved`).
- MDI: a window docked behind the floating ones (`docked`), the chosen one
  of them, `mdiTitleDragged`.
- **Keymaps** (`retroui/desktop`): commands' keys with defaults and the
  user's own over them (`keyFor`, `setKey`, `keymapPressed`,
  `storeKeymap`, `restoreKeymap`, `keymapEditor`).
- `recentFiles` / `addRecentFile` (`retroui/platform`).
- `busy`: `lastBusy` and `busyNow`, what the last long command took.
- `retroui/adobefiles`: Photoshop's swatches (.aco v1/v2, .ase: read and
  written), curves (.acv) and levels (.alv) (read and written), gradients
  (.grd v5) and patterns (.pat) (read).
- `retroui/photobrushes`: brush presets in folders, tips (round, square,
  chalk, bristles, star, leaf, grass, splatter... and sampled), saved as
  JSON, `strokePreview`, `tipPreview`.
- Painting: brushes from 1 to 5000 pixels (tips over 1024 kept at 1024 and
  scaled), the dabs' rows on all cores, tiles made before a stroke, the
  color sampled only when a dynamic needs it. A 6000 x 4000 picture, a
  5000-pixel stroke on 2 cores: a 20-pixel soft brush 51 -> 24 ms, 500
  pixels 838 -> 252 ms, 1000 pixels 1846 -> 512 ms, 5000 pixels 8918 ->
  2814 ms; the memory at its peak 515 -> 336 MB.
- Photoshop files: masks' Density and Feather, a group's fill opacity, the
  merged picture matted on white as Photoshop keeps it, 16 bits a channel
  read and written. Of 316 test files (psd-tools' corpus) all open; drawn
  by our engine, 157 of 280 look the same as Photoshop's merged picture
  (116 before), 46 near, 77 different.
- 16-bit PNG read (`decodePng(data, addr hi)`) and written
  (`encodePng16`); a document's depth (`Doc.depth`, `setDepth`,
  `flattened16`).
- **Retro Photo 3.6**:
  - The window sized with the mouse (and on Android tablets and
    ChromeOS: freeform, 1280 x 800 to start); desktop-sized controls on
    tablets (Preferences > Interface for touch sizes).
  - Documents as tabs (dragged out to float, Window > Arrange >
    Consolidate All to Tabs / Float All in Windows, Ctrl+Tab), the
    status bar of today's Photoshop (the zoom typed in, and its menu:
    document sizes, profile, dimensions, measurement scale, scratch
    sizes, efficiency, timing, the tool, save progress, smart objects,
    layer count).
  - Preferences in pages, as Photoshop has them: General, Interface,
    Workspace, Tools, History & Saving, Performance, Scratch Disks,
    Cursors, Transparency & Gamut, Units & Rulers, Guides, Grid & Slices,
    Type, Color Profiles.
  - Keyboard Shortcuts... (Edit): Photoshop's keys by default, 1994's when
    asked, any changed.
  - Brushes as in Photoshop 2026: presets in folders, each shown as it
    paints; Brush Settings (F5) with the tip shape and the dynamics; 1 to
    5000 pixels; [ and ] (Shift: hardness), , and . the presets; Alt and
    the right button dragged for size and hardness; brush tips of one's
    own from the selection.
  - Presets: Photoshop's swatches, curves, levels, gradients, patterns and
    brushes read (Edit > Presets, and the Curves, Levels and Gradient
    dialogs); swatches, curves and levels saved.
  - Autosave and recovery; File > Open Recent; Window > Workspace (the
    palettes where they were, kept); Image > Mode > 8 / 16 Bits/Channel.
  - Idle: no CPU used, about 21 MB with three pictures open.
- **Drawing on the GPU:** OpenGL ES 2 (or OpenGL 2.1) loaded at run time --
  nothing to link -- through new optional relays (`GpuRelays`: EGL on X11
  and Android, WGL on Windows). Every command becomes rectangles: glyphs
  and shapes from a texture of masks the CPU makes as it always has (the
  text looks the same), icons from a texture of pictures, bitmaps from
  textures of their own (only the rows that changed sent again), the 3.1
  dither and the marching ants worked out by the shader. A self-test at
  the start, a fall back to the CPU when anything fails, and a guard file:
  a crash while starting the GPU means the CPU next time. `setGpuMode`
  (`gmAuto`: a real GPU, not a software one; `gmGpu`; `gmCpu`),
  `drawnWithGpu`, `gpuDescription`, "Drawing" in `appearanceSettings`,
  `RETRO_GPU=0/1`. On the GPU the CPU's framebuffer is let go (33 MB at
  4K). Under Mesa's llvmpipe the GPU's frames are the CPU's to the pixel
  (tests/test_gpu).
- `gpuImage` / `drawGpuImage` / `gpuHasImage`: an app's own picture on the
  GPU, sent while its pixels are there, drawn at any size (the photo
  editor's canvas: zoomed and scrolled by the GPU). `checkerAt`, a
  checkerboard command; `marchingAnts`, a selection's outline as a command
  (no copy of the picture under it).
- **The CPU draws less:** the screen in tiles (256 x 32) -- only those that
  changed drawn and sent; a bitmap changed in part (`changed(b, r)`) only
  there; the tiles drawn on all cores (the texts made ready first on the
  drawing thread); a bitmap drawn 1:1 copied by rows. At 3840 x 2160, the
  photo editor: a whole redraw 18.1 -> 10.2 ms, scrolling 18.4 -> 8.3 ms,
  zooming 26.0 -> 17.1 ms, a 64-pixel dab 18.9 -> 1.3 ms; the cursor over a
  menu sends 16 k pixels instead of 245 k. `parallelFor(keepAlive = false)`
  and `drawingRows` for work that is part of a frame (no events read).
- X11: only what pictures covered is copied to the window, and pictures are
  no longer hashed pixel by pixel.
- **HD and 4K:** MS W98 UI HD (tools/genw98hd.py): the W98 pixels traced
  into smooth outlines, the same advances; text whose pixels would be 1.5x
  or more is drawn from it -- 2x and 4K screens, large text, and a tablet's
  1.5x at exactly its size (not the next multiple of 11). Pixel icons
  magnified 2x, 3x, 4x by Scale2x / Scale3x (smooth diagonals, hard
  edges). Check marks, radio dots and arrows at the screen's resolution
  (`hdDetail`). `setHdText(false)` (or "Pixels" in the settings): the 1998
  look magnified. The OLED Black theme (`Oled`).
- `tabStrip(look = tlPalette)`: document tabs drawn as a palette's.
  Docked MDI windows can be `sizable` (their right and bottom edges, a grip
  at the corner; `userSized`). `scrubLabel` -- Photoshop's scrubby
  sliders: a label dragged sideways changes its number.
- `retroui/adobefiles`: color books (.acb: `readAcb`, `writeAcb`,
  `ColorBook`, `builtinBooks` -- the web's colors, CSS's, process tints,
  grays); `retroui/photosmart`: `refineHair`, `segment` / `regionAt` /
  `findObject` (an Object Finder), `removeBackground`.
- **Retro Photo 3.7**:
  - The canvas on the GPU when there is one (Preferences > Performance >
    Use Graphics Processor), only the part painted on sent.
  - Document tabs like the palettes'; the documents' panel sized by its
    edges and its grip (Window > Arrange > Fit Documents Panel).
  - Photoshop's held keys (Space the Hand, Ctrl+Space the Zoom, Ctrl the
    Move tool, Alt the Eyedropper), Alt+drag a copy, Alt+[ / Alt+], Stamp
    Visible, Alt/Ctrl+Backspace fills, Reselect, Ctrl+click a thumbnail to
    select its pixels, Alt+click between layers to clip, scrubby labels.
  - The Move tool's transform controls: the current layer's blue box,
    eight handles (Shift: proportions, Alt: from the middle), turning
    outside the corners, Auto-Select with the layer under the mouse
    outlined; type sized stays type, shapes stay sharp; Free Transform
    (Ctrl+T) on a layer's own box; W and H % in the options bar.
  - New in Bitmap, Grayscale, RGB, CMYK and Lab, at 8 or 16 bits; Edit >
    Color Settings; CMYK and Lab numbers in the color picker; Color
    Libraries (the books above, and the user's .acb files -- Pantone's
    included, which cannot come with it).
  - Layer > Layer Mask (Reveal / Hide All or the selection, Gradient
    Mask), Place Into (a picture inside type, a shape or a frame), New
    Frame; the Type Mask tool; paint on a mask in grays.
  - Select > Remove Background, the Object Finder, Refine Hair.
- **Big photos, live:** a change made with the mouse is shown before it
  is done (`LivePart`, `setLive`, `liveChanged`, `endLive`): the view's
  pixels made straight from the layers at their own size
  (`compositeSampled`: groups, masks, clipping, adjustment layers, effects
  -- at 1:1 exactly what putting it down makes), the full-size pixels
  changed once, when it is put down. `moveTo` / `endMove` work this way
  (nothing copied when a layer is lifted), and Free Transform, and an
  adjustment's slider on a big photo. On a 70-megapixel photo (2 cores):
  dragging a layer 440 -> 8 ms a frame, Free Transform's corner 3.3 s ->
  25 ms, Ctrl+T 313 -> 23 ms, the Move tool's press 282 -> 1 ms.
- `touchWhole`: a change of all of a layer hands its old pixels to the
  undo step (no copy; undo and redo swap them); filters on all of a layer,
  moves and transforms use it. `liftForWarp` / `warpOnto` / `vacatedCopy`:
  a transform's pixels taken up once and put down on all the cores (a
  stretch without perspective a row at a time, in fixed point; shrunk
  from a copy halved as often as it shrinks).
- `selBounds` kept while the selection stays (`selVer`) and found on all
  the cores; the marching ants' edges traced row by row on all the cores:
  Select All on 70 megapixels 820 -> 140 ms, its ants 100 -> 0.4 ms a frame.
- The composite: the first layer of a row copied; the zoomed-out copies of
  an opaque photo averaged four channels at a time. Old undo steps' files
  deleted by the scratch disk's writer (`waitScratch`), a step being
  written stopped in pieces. JPEG: a component's pixels no longer copied
  for each scan (a 70-megapixel file opens in 1.75 s instead of 2.45 s).
  The undo history keeps at most 512 MB in memory (the rest on the scratch
  disk).
- **Line icons:** every pixel icon has a twin among the Nerd Fonts symbols
  (`setPixelTwin`, `lineTwins`, tools/genlineicons.py: 176 symbols added to
  the icon font); `setIconStyle(isAuto / isPixel / isLine)` -- by default
  line icons in a dark theme, where the pixel art's black outlines do not
  show, in the text's color (folders, warnings, stars keep their own),
  crisp at any size. "Icons" in `appearanceSettings`; `storeAppearance`
  keeps it. Symbols asked for in black are drawn in the text's color in a
  dark theme. Six new pixel icons (`pxMarqueeRow`, `pxMarqueeColumn`,
  `pxPolyLasso`, `pxTypeMask`, `pxPatternStamp`, `pxMoreTools`).
- **OLED black and Dark:** the tabs behind (palettes', documents',
  notebooks') lifted from the black and labelled in what shows on it
  (`contrastInk`, `lumaOfColor`); `themeIsDark`. `RETRO_THEME` picks a
  theme by name for tests and screenshots.
- MS W98 UI HD (the smooth one: tablets, 4K, large text) as big as the
  other fonts -- its x-height theirs -- and on its own pixel grid only
  where that is within 9 % (it was rounded to the grid at any error: up to
  a fifth smaller on a 2.25x screen).
- **Retro Photo 3.8**:
  - Photoshop's toolbar: one column (two with the arrows; as many as fit
    when left to itself), the tools in Photoshop's groups -- a group shows
    the tool used last, a triangle when it holds more; hold it down,
    right-click or long-press: its tools beside it with their names and
    keys; Alt+click the next one; the letter picks the group, Shift and the
    letter the next tool in it; "..." and Edit > Toolbar for the groups
    taken off. The Pen, the Path Selection tools, the Pattern Stamp, the
    single row and column marquees, the Type Mask tool are on it.
  - The Polygonal Lasso (click the corners; on the first one, a
    double-click or Enter closes it; Backspace takes one back).
  - A big photo: moving, Free Transform and the adjustments' sliders live
    (above), the Object Finder and the palettes not made again meanwhile.
  - OLED Black and Dark: line icons, brush previews in the text's color,
    a dark workspace.

## 0.8.0

The 3.1 look, down to the pixel, that holds up on a 4K screen and a phone.

- **Retro Sans**, the new default font of every app: a recreation of the
  Windows 3.1 MS Sans Serif (after lou's, CC BY-SA 3.0), regular and bold,
  with the characters it lacked drawn in the same style (all of ASCII in
  bold, Latin-1, Latin Extended-A, punctuation) and the Arabic of GNU
  Unifont, joined and right to left. Drawn from its bitmaps at 100 % (one
  screen pixel per font pixel) and from smoothed outlines of the same
  letters when larger and on HD, 2K and 4K screens. Also shipped as
  TrueType files (`src/retro/fonts/RetroSans*.ttf`); the Arabic is a
  separate file, as its licence (OFL) cannot be merged with the Latin
  letters' (CC BY-SA).
- **Choose the font:** `setUiFont(ufRetro)` / `setUiFont(ufSmooth)`
  (DejaVu Sans), `uiFont()`; a "Font" choice in `appearanceSettings`, kept
  by `storeAppearance` ("look.font"). The layout's sizes follow a change
  at once. `setPixelFont` is deprecated (it maps to `setUiFont`).
- **The Windows 3.1 look**, studied from the Win31 project by Wiesław
  Šoltés: black outlines and two-step bevels (`Theme.face2`), the default
  button's ring, a dotted focus inside the face, embossed disabled labels,
  dithered scroll tracks, etched group boxes, separators and status bar
  parts, roomy menus with a hard black shadow, 3.1 window frames with the
  control-menu box and the caption buttons on dialogs and MDI windows,
  navy title bars in front and white ones behind
  (`Theme.inactiveTitle`, `inactiveTitleText`), tool buttons that stay
  down on a dither. New drawing helpers for your own controls:
  `raisedFace`, `buttonFace`, `fieldFrame`, `etchedBox`, `etchedLine`,
  `windowFrame`, `captionButton`, `controlMenuMark`, `titleColors`,
  `ditherFill`, `checker`.
- **Smooth scrolling everywhere:** lists, grids, trees, text areas, panels
  and pages glide a short way per wheel notch or key, follow a finger
  pixel for pixel and fly on after a flick (a finger landing stops them
  without picking an item); rows scroll by pixels, not whole rows.
  `setSmoothScrolling(false)` (a setting in `appearanceSettings`) turns it
  off. For your own views: `scrollWheel`, `scrollPan`, `scrollPan2`,
  `scrollTo`, `scrollBy`, `scrollShow`, `scrollTick`, `scrollStop`,
  `scrolling`, `scrollTarget`, `scrollCaught`.
- **109 pixel icons** (from 78), redrawn in the manner of the period:
  charts, reports, maps, mail, calendar, clock, database, terminal, media
  keys, zoom, filter, sort and more. They are stored compressed (12 KB),
  so apps are smaller: "hello" is 0.77 MB.
- **Notepad** (`examples/notepad.nim`) is a full 3.1 Notepad: New, Open,
  Save, Save As, Cut / Copy / Paste / Delete, Select All, Time/Date (F5),
  Find (Ctrl+F, F3), a status bar and "Save changes?".
- The gallery's Canvas, HTML, Reports and System pages; its pages use the
  room of big screens (the map, 3D, canvas and HTML views grow to the
  bottom) and fold on phones.
- `scrollPanel -1` fills down to the bottom; `buttonWidth(label)` tells
  how wide a button is.
- Fixes: a tool bar's "more" button or a status bar drawn before the
  content could give a phone-sized window needless scroll bars both ways;
  a banner's buttons could cover its close box; Markdown table cells could
  wrap a short word; struck-through and underlined text lost its line at
  100 %; the breadcrumb's last (bold) part could overflow its hover box;
  Android builds failed where `osproc` needs `posix_spawn` (before API
  28): commands now run through `popen` there; `setLineDash` read freed
  memory; the copy dialog's choices could lose their ids; PDFs are written
  to a temporary file and moved into place.

## 0.7.0

The business and desktop release: everything a business app is made of,
the system's own APIs, and a full reference of every control.

- **Data grids as business screens:** cells hold check boxes
  (`checkColumn`), status colours (`colorColumn`), progress bars
  (`progressColumn`), drop-down lists (`choiceColumn`), push buttons and
  links (`buttonColumn`, `linkColumn`), icons (`iconColumn`) or anything
  you draw (`customColumn`); `style(row, col)` gives any cell its own text
  and background colours and bold; `rowHeaders` adds the record indicator,
  `footer` a totals row. Clicks, Space and F4 work on the cells
  (`ev.toggled`, `ev.clicked`, `ev.edited`).
- **Records and forms** (`retroui/records`): `maskedEdit` (phone numbers,
  codes, dates; Arabic-Indic digits), `recordNav` (|< < 3 of 20 > >| New
  Delete Save, Ctrl+Home / End / PageUp / PageDown), `dateRange` with
  presets (this month, last quarter...), `dualList`, `propertyGrid`,
  `treeGrid`, `wizard`.
- **Desktop apps** (`retroui/desktop`): windows in the window (`mdiArea`,
  `mdiWindow`: move, size, minimize, maximize, the control menu, Ctrl+F6,
  Ctrl+F4, cascade, tile, the Window menu), `findBar` with `findIn` and
  `replaceAllIn`, hot keys the user picks (`hotkeyEdit`,
  `hotkeyPressed`), `aboutBox`.
- **Charts** (`retroui/charts`): 21 kinds -- bars (grouped, stacked, 100 %,
  sideways), lines, areas, combo with a second axis, pies, donuts,
  scatter, bubbles, waterfalls, funnels, gauges, candlesticks,
  histograms, heat maps, radars, tree maps, bullets -- with legends that
  hide series, tooltips by mouse, finger and keys, click events, money /
  percent / 1.2K formats, CSV tables (`readCsv`, `chart(..., table, ...)`)
  and PNG export. `examples/charts.nim` is a ready chart viewer.
- **Reports, PDF and printing** (`retroui/report`, `retroui/pdf`,
  `retroui/templates`): reports from Nim code or from HTML templates with
  data (Mustache style), laid out in pages with headers, footers, page
  numbers, repeated table headers and totals; on screen (`reportView`),
  as PDF (real text, the built-in fonts, Arabic), PNG pages, or printed
  through the system. `examples/invoice.nim`.
- **Planning views** (`retroui/planning`): `kanbanBoard`, `ganttView`,
  `agendaView`, `orgChart`, `kpiTile`, `statCard`, `kpiRow`.
- **Maps** (`retroui/mapview`): a world map with the countries of Natural
  Earth built in -- values by country, markers, routes, zoom and pan, no
  network.
- **3D** (`retroui/view3d`): scenes of boxes, spheres, cylinders, cones,
  OBJ and STL models, 3D bar charts; turn, move, zoom, pick; no GPU.
- **Canvas** (`retroui/canvas2d`): the HTML5 Canvas 2D API -- paths,
  curves, gradients, patterns, dashes, transforms, text, pictures,
  shadows, compositing, hit tests -- drawn anti-aliased by the kit.
- **HTML and the web** (`retroui/htmlview`): `htmlView` / `htmlBlock` show a
  safe subset of HTML (no scripts, no network), `htmlToMarkdown`;
  `webView` is the system's WebView on Android and local HTML elsewhere.
- **Sound and video** (`retroui/media`): WAV and tones made and mixed by the
  kit and played through the system's own audio (PulseAudio / ALSA,
  waveOut, AudioQueue, MediaPlayer), other formats through the system's
  player, `videoView`, animated GIFs (`loadGif`, `animation`), `uiSound`.
- **The system's own APIs** (`retroui/native`): any shared library
  (`nativeLib`, `nativeProc`), any Java API on Android by reflection
  (`javaStatic`, `javaCall`...), Objective-C on macOS and iOS (`objcSend`),
  Win32 and COM, Termux:API; `vibrate`, `deviceName`, `osVersion`,
  `batteryLevel`, `systemDarkMode`, `keepScreenOn`...
- **Standard scroll bars everywhere:** on touch screens too, content
  larger than its place scrolls in a 3.1 scroll bar (and by finger); the
  page scrolls sideways as well (Shift + the wheel), dialogs clip and
  scroll, Ctrl+Home / End jump. Labels wrap to their room (no more cut
  text in About boxes); `tabs(..., sameHeight = true)` keeps a dialog the
  same size on every tab; `popupMenu` drops a menu under a button.
- **Path bar as in Explorer:** a click on a folder goes there, the arrow
  after it drops a menu of the folders in it, "<<" lists the hidden ones.
  The drive bar scrolls when it does not fit; the preview pane scrolls.
- **retrokit:** `retrokit new` (hello, form, business, files and charts
  apps), `doctor` (checks the machine and says what is missing), `run`,
  `small` (the smallest build) and `apk`.
- **Smaller:** the fonts are stored compressed and unpacked on first use
  (an app is about 180 KB smaller); a stripped "hello" is about 920 KB.
- **Hardening:** every widget audited for mouse, keyboard and touch; NaN,
  negative and huge values clamped; new fuzzers for charts, HTML, 3D
  models, sounds, the canvas and report templates; the tests run under
  AddressSanitizer. Faster file lists (-54 %), icon views (-54 %) and
  label mnemonics.
- **Fixes found by the new tests and sanitizers:** a dash list of odd
  length read freed memory (`setLineDash`); the file job dialogs lost
  their keyboard when their state lived on the stack; a tree with nothing
  selected showed no focus (and Down now picks the first node); a masked
  field showed its caret late; map labels covered each other; Android
  builds no longer need `posix_spawn` (Android 9+) for system commands.
- **docs/controls.md:** every control with its signature, documentation,
  example and pictures in each state (normal, focus, mouse over, pressed,
  open, disabled, touch, dark), drawn by `tools/shots.nim`; the API
  reference in `docs/api/`.
- Retro Files 1.5: Settings in tabs, the Explorer path bar, About that
  fits, Termux access in the settings. The gallery has new pages:
  Records, Windows, Planning, Map & 3D, HTML, Canvas, Reports, System
  (native APIs, sound and video).


## 0.6.0

- **Windows 3.1 pixel icons everywhere** (`retroui/pixelicons`): 78 icons
  drawn pixel by pixel in the manner of 3.1 (folders, drives, the
  computer, file kinds, tool bar actions, message box signs, the
  hourglass...), each in 16x16 and 32x32, used as text like the icon font
  (`pxFolder`, `toolButton(pxCopy, "Copy")`). They grow by whole pixels
  only (sharp at any size), and show embossed when disabled.
  `retroOr(px, nf)` picks between them and the Nerd icons (`retroIcons`).
  Original art (not copied from Windows); `tools/genicons.py` makes them
  and the app icons.
- **The classic pixel font reads Arabic:** the Arabic glyphs of GNU
  Unifont (SIL OFL 1.1) are built in, joined and ordered right to left
  like the vector text. With the pixel font, 150% screens get 2x (it
  cannot grow by part of a pixel).
- **Fits the screen:** on X11 the scale comes from Xft.dpi, `GDK_SCALE`,
  `QT_SCALE_FACTOR` or, without them, the monitor's real size (XRandR),
  in steps of 25%: 4K monitors get 2x, small HD laptops stay 1x with
  larger text.
- **3.1 look:** a slide switch drawn as a 3.1 control (`toggle`,
  `settingToggle`; click, slide, keys), cards as group boxes with their
  title in the frame line, dialogs with the navy frame, bold menus
  (`boldMenus`), settings rows without hover fills, tiles that highlight
  only their text (Program Manager), the hourglass as the busy sign,
  color schemes Ocean, Desert, Plum, Hot Dog and Paper ("Color scheme" in
  `appearanceSettings`, `settingCombo`), `driveBar` (the drive buttons of
  File Manager).
- **Mouse, keyboard and touch everywhere:** the mouse's back and forward
  buttons (`mouseBack`, `mouseForward`; X11, Windows, macOS), the middle
  button (`middleClicked`: `tabStrip` closes, `fileList` reports
  `ev.middle`), the menu key and Shift+F10 open the menu of the focused
  row; `tabStrip` takes the arrows, Home and End, scrolls with the wheel
  and a finger, reports `ev.menu`; chips, steps, banners, the bottom bar
  and the floating button take the focus and keys; `tabStop`,
  `takePanX`, `heldFor`, `lifted`.
- **Other apps' files** (`retroui/docfs`): folders that another app shares
  through Android's documents providers -- Termux's home -- are listed,
  opened, copied, moved, zipped, renamed and deleted like folders on
  disk (`vIsDir`, `vOpen`, `vMove`... and the file jobs use them).
  `FolderModel` shows "Allow access" for such a folder (`needsAccess`,
  `askAccess`: the system's folder picker, asked once); `localCopy` for
  viewers. Inside Termux, its places ("Termux home", "Termux system",
  "Shared storage") are listed. `retroapk --query:PACKAGE`, and
  `--storage` lets the app see Termux.
- **Faster folders:** a folder not shown yet is listed in two steps --
  the names at once, then sizes and dates (`listFolder(quick = true)`,
  `FileItem.stub`) -- so a folder of thousands of photos on a phone's
  shared storage shows without waiting. `RETRO_STATS=1` prints frame
  times.
- **Selection fixes:** a click on the empty part, or a new rectangle,
  no longer leaves the first item selected (`clearMarks`); Ctrl plus a
  rectangle adds to the selection; Space selects, Ctrl+Space toggles.
- Classic tabs are measured in bold, so their labels sit centered in
  both weights.
- Retro Files 1.4: pixel icons, the drive bar, a tab menu (duplicate,
  close others, move to the other pane), the middle button opens a
  folder in a new tab, the mouse's side buttons go back and forward, a
  selection bar on phones, Termux's files, a cache of copies for other
  apps' documents.
- The gallery shows all the pixel icons and the new widgets.

## 0.5.0

- **Drag and drop** in the core: `startDrag`, `dragging`, `dropTarget`
  (`dsOver`, `dsDropped`), `dropHighlight`, `dragCopies` (Ctrl), `cancelDrag`
  (Esc), a label that follows the pointer; on touch screens a held, then
  moved, finger drags (`lifted`). Grids and icon views drag their rows
  (`dragRows`, `dragItems`) and take drops on rows (`dropOk`), draw a
  selection rectangle from the empty part, scroll while dragging near an
  edge, and report the row under the mouse (`hot`).
- **Explorer parts:** `tabStrip` (closable tabs, a + button, Ctrl+Tab,
  drop on a tab), `pathBar` (folder buttons, typing with suggestions),
  `placesView` ("This device"), tiles (`fvTiles`) and icon sizes with
  Ctrl + the wheel (`ev.zoom`), the preview following the mouse, drops on
  file lists, the tree and the path (`FileDrop`, `jobFor`, `jobTitle`),
  the trash (`moveToTrash`, `trashItems`, `restore`, `deleteForever`,
  `emptyTrash`, `trashList`, `jkTrash`), undo (`remember`, `canUndo`,
  `undoLabel`, `undo`), copy speed and time left in job boxes.
- **Balloons:** `toast` is a pale yellow Windows 95 / 98 balloon with a
  tail, an icon, a bold `title` and a close box; a click closes it
  (`dismissToast`, `toastShown`, `toastArea`).
- **Classic tabs that do not fit** scroll with two arrow buttons, as on
  Windows 95, and keep the chosen tab in view.
- `encodePng`, `savePng`; `RetroVersion`; `beginScroll` takes a key.
- Fixes: a frame asked for with `wakeIn` is no longer lost when another
  frame runs first (hover delays, background results); a key or click
  that changes something late in the frame shows on the next one;
  modifier keys are read from mouse and wheel events and cleared when let
  go (X11 reported them one event late, so Ctrl stuck); suggestions of
  `comboEdit` are not picked until Down, so Enter keeps what was typed;
  touch screens no longer focus the first text box by themselves (no
  keyboard popping up).
- The gallery has a **Files** tab (two lists on a sandbox folder, tabs,
  path bars, views, the details pane, "This device", the trash, undo) and
  is built as an APK too.
- **File widgets in the toolkit** (`retroui/filewidgets`): `FolderModel`
  (listing on a worker thread, filter, natural sort, search through
  subfolders, history, selection, make / rename, watching for changes),
  `fileList` (details or icons with thumbnails), `filePreview` (the
  details pane), `folderTree`, `PictureCache` / `cachedPicture` /
  `drawPicture` / `pictureBox`, `textFileView`, `hexFileView`,
  `runJobDialog`, `jobSummary`, `propertiesDialog`, `filePicker` (a modern
  Open / Save dialog), `fileGlyph`, `fileIcon`, `placeGlyph`, `placeList`,
  `diskSpaceCached`, `permissionsText`. Retro Files is now a thin app on
  top of them (1,000 lines instead of 1,800).
- **New widgets:** settings rows (`settingToggle`, `settingChoice`,
  `settingSlider`, `settingButtons`, `settingLink`), `appearanceSettings`
  with `storeAppearance` / `restoreAppearance`, `avatar`, `stepper`,
  `banner`, `pager`, `bottomNav`, `fab`, `sparkline`, `progressRing`,
  `emptyState`, `busyState`, `factList`, `drawFacts`, `drawSpinner`,
  `drawFit`; `sidePane` (beside the content, under it on phones),
  `paneBeside`, `splitBar`; `buttonRow` is public; `builtinThemes`,
  `themeIndex`.
- **Tool bars** put the buttons that do not fit into a "more" menu.
- **Background work:** requests take an `onDone` callback (run on the UI
  thread at the start of a frame) and a `group` to cancel together;
  cancelled requests tell their callback. `beginFrameHooks`.
- **Faster:** drawing loops use a local framebuffer pointer (a full
  redraw takes half the time), text and pictures blend with two
  multiplies, pictures scale with a column table; inflate decodes with
  lookup tables (PNG 3x faster); JPEG uses an integer IDCT and smooth
  chroma upsampling (1.8x faster, within 3 levels of libjpeg).
- **Safer:** fuzzed decoders and parsers (`tests/fuzz`); fixed crashes on
  damaged PNG headers and depths, BMP offsets, JPEG Huffman tables,
  coefficient ranges, scans and segment lengths, zip dates, Arabic
  tatweel, type-ahead with an out-of-range selection, deeply nested
  Markdown (stack), long Markdown words (time), shrinking text files;
  `maxPicturePixels`, inflate output limits (zip bombs), atomic bitmap
  stamps across threads, `saveSettings` no longer raises.
- The slider is finger-sized on touch screens; `wrapLines` and Markdown
  break long words by bisection; composite widgets set `ui.lastRect` to
  their whole area.

## 0.4.0

- **Faster drawing:** each drawing command carries a hash and the frame is
  redrawn in bands 32 pixels high, only where commands changed (a changed
  value costs 0.2 ms instead of 0.8); glyph masks in a direct-mapped
  cache; kerning of ASCII text from a table; cheaper alpha blending.
  Android keeps its frame in the window's pixel format, so showing it is
  a copy.
- **Work off the UI thread** (`retroui/background`): `folderAsync`,
  `pictureAsync`, `finished`, `cancelTasks`, `busy`, `toBitmap`. Android
  decodes pictures with the system decoder, scaled straight to the size
  asked for (and turned by EXIF), from any thread.
- **Files of any size** (`retroui/textfile`): `TextFile` (lines found in
  slices, read as shown) and `HexFile`; zip listings read only the
  archive's directory; listings ask the file system once per file;
  `cmpNatural` and natural sorting; `pictureSize` from the file header.
- **Hover:** a `hover` theme color; buttons, tool buttons, list and grid
  rows, tree nodes, icon tiles, scroll bars, combo boxes and menu titles
  light up under a mouse -- also a mouse on a phone (Android tells the
  tool type) -- and never under a finger. `hovered`, `canHover`, `finger`.
- **Back is not Exit:** `backPressed()` is true only for the phone's Back,
  so apps go back on Back and leave on Exit or the close box.
- `wrapLines` breaks long paths after a "/" (and finds the break by
  bisection); kinds "Markdown Document" and "Log File".
- APKs ask for a large heap (big photos).
- **Retro Files 1.2:** folders listed and pictures decoded in the
  background (big folders open at once, a spinner while they read),
  thumbnails without stalls, big texts and logs open at once (hex for
  anything), photos fitted to the screen and 1:1 on demand, a preview
  pane beside the listing (under it on phones) with the picture or text,
  sizes, folder contents and Open / Share / Properties, a Settings dialog,
  natural sorting, mouse hover, single tap to open (optional), Back goes
  back through folders and File > Exit leaves.

## 0.3.0 -- Retro Nim UI

- The project is now **Retro Nim UI**: package and module `retro`, tools
  `retroapk` and `retroios`, `RETRO_*` environment variables, Java
  package `org.retro`, default app ids `org.retro.<name>`.
- **Vector text:** DejaVu Sans, Sans Bold, Sans Mono and Mono Bold built
  in, with a TrueType reader and an anti-aliased rasterizer in plain Nim
  (exact area coverage, light hinting on 1x screens, glyph cache); kerning;
  `TextStyle` (bold, italic, mono, underline, strike, size, rtl);
  `lineHeight`; the 3.1 bitmap font stays as `setPixelFont(true)`.
- **Arabic and right-to-left text:** letters join (presentation forms,
  lam-alef ligatures, Persian and Urdu letters), marks sit over their
  letters, lines follow the Unicode bidi algorithm (numbers, brackets).
- **Icons:** 300 Nerd Fonts symbols (`nfFolder`, `nfCog`, ...) usable in
  any text, `glyphIcon` for an `Icon` at any size, `toolButton(nfSave,
  size = 1.3)`.
- **Sizes and layout:** sizes follow fractional densities, `setUiScale`,
  `setTextScale`, Ctrl + / - / 0 and the phone title-bar menu; `dp`;
  weighted row shares, `spring`, `adaptive` columns, `card`, size classes
  (`sizeClass`, `isCompact`, `responsive`, `columnsFor`), forms with an
  automatic label column that stack on phones, the window's content
  scrolls when it is taller than the window, tall dialogs scroll.
- **Shapes:** `disc`, `ring`, `roundRect`, `polygon`, `thickLine`,
  `pieSlice`, anti-aliased at full resolution.
- **New widgets:** `searchBox`, `toggle`, `segmented`, `expander`, `card`,
  `chips`, `badge`, `rating`, `spinner`, `toast`, `colorPicker`,
  `timePicker`, `lineView`, `icon`, `iconLabel`, `heading`, `styledText`.
- **Markdown:** `markdownView` and `markdown` (CommonMark plus GitHub
  tables, task lists, strikethrough and autolinks), `parseMarkdown`,
  `toggleTask`.
- **Files and pictures:** a JPEG decoder (baseline, progressive, EXIF
  orientation, fast 1/8 thumbnails); file jobs, zip and imaging from 0.2
  are part of the library.
- **Retro Files** (`examples/filemanager.nim`): a full file manager for
  desktops, tablets and phones.
- Gallery: "More" and "Markdown" tabs. Check boxes and radio buttons stay
  round and crisp when scaled; grids, trees and icon views scale too.

## 0.2.0

- uirelays is included (`retroui/uirelays`); retro needs only Nim.
- Android: a NativeActivity driver in C (touch, soft keyboard including
  Arabic text, Back, pause/resume, system-bar and keyboard insets,
  clipboard, links, system-font text) and `retroapk`, which builds,
  signs and installs an APK with no Gradle, Java or SDK -- also on the
  device itself in Termux. A 3 KB Java activity ships precompiled.
- iOS: a UIKit driver and `retroios`, which builds the .app (Simulator
  and device signing on a Mac).
- Business widgets: `grid` (virtual rows, sort, resize, in-place edit),
  `tree`, `split`/`vsplit`, `calendar`, `datePicker`, `checkList`,
  `numberEdit`, `intEdit`, `comboEdit` (auto-complete), `form`/`field`,
  `link`, `inputBox`, `fileDialog` (3.1 Open / Save As), `barChart`,
  `lineChart`, `pieChart`; `Date` helpers, `formatNumber`, `sortRows`.
- High DPI: zoom follows the display (2x, 3x), `setZoom`, touch metrics on
  touch screens, drag to scroll, long press for context menus.
- Platform services: `dataDir`, `loadSettings`/`saveSettings`/`put`,
  `openUrl`, `platformName`, `isMobile`.
- Windows: Alt shortcuts and F10 work (`WM_SYSKEYDOWN`), mouse capture.
- Popups (menus, drop-downs, date picker) keep their dialog's layer and are
  not clipped by the panel they open from.
- Examples: `ledger.nim` (a small business app), gallery tabs for the
  business widgets and charts.

## 0.1.0

- First release: the Windows 3.1 widgets, menus, dialogs, themes, the pixel
  font, X11 / GDI / Cocoa / SDL3 through uirelays.
