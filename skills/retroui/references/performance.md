# Speed, memory, the frame report, the speed log

(Retro Nim UI 0.99.63 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

How fast a frame is and why, what the app holds in memory, and a log a person can send from
their phone.

## New in 0.99.63

- What moves on a computer goes at its screen's rate: 144 frames a second at 144 Hz. Move by time (`ui.nowFine`, ms with parts), never by frames. A frame over six tenths of a
  refresh goes at an even 60: keep `frameWork()` under 3.5 ms for 144 Hz.
- `RETRO_SCREEN_HZ=144` tries it on any screen. `python3 tools/bench.py --scroll vulkan,gl,cpu` in the kit's own tree is the target held: 99 frames in 100 in half a refresh.
- A new letter, a new picture, a shadow of a new size cost their first frame: `warmText`, `pictureAsync` for what a fling brings in; `gpuUploadBudget` spreads the pictures.

## New in 0.99.51

- Lists that draw only the rows in sight: `warmText(names)` as the names arrive; a page drawn whole needs nothing, its next
  lines' letters are made between the frames of a glide ("text made ahead, between a moving page's frames" in the report).
- An `onDone` that takes 3 ms or more is named in the report ("background work done: a picture's callback"): make the
  picture's size, its colors on the worker, not there. While a page moves the kit runs 4 ms of them a frame.
- Low latency's verdicts are kept two weeks for each rate of the screen; `glassByRate()` has the times.
- Android: `viewsSoon()` before the first web page or video of all, else the window is made anew then (once: the kit
  remembers). `webLetGo()` gives the web engine's memory back at once; by itself a few seconds after the last page closed.

## New in 0.99.49

- `setLowLatency(true)` is safe to leave in: both its halves are off until the second drag proves them, a
  verdict for each rate the screen has. "frames begun late" says why when it is off ("no room": the frame's
  work and its margin do not fit in the refresh -- make the frame cheaper, not the setting stronger).
- `warmText` for a page opened in the first run; after that a phone knows its letters ("letters learnt" in
  the report).
- Ask `volume()` as the page with the slider opens, not as the finger comes down on it: the first time waits
  for the system, the others do not.
- A job's big value nobody holds is freed while nothing moves. "jobs: what NAME held, let go" in the report is
  that, between frames.

## New in 0.99.47

- `setLowLatency(true)`: the late start and the glass's pace each try themselves on the person's own
  inputs, by the screen's times, and stop where they do not help. Read "frames begun late" and "frames
  paced by the glass" in the report: "tried", "on" or "off", the time both ways. One alone:
  `setLateStart(true)`, `setGlassPace(true)`; from a menu `lateStartNow`, `glassPaceNow`.
- A program holds only what it uses: a module's hook goes in with its first call. Keep to it in your
  own modules: no `beginFrameHooks.add` at a module's top level.

## New in 0.99.45

- A report whose "a frame given to the system, to the glass" is a refresh or more above the
  screen's pipeline, on a device with no FIFO_LATEST_READY (a Maleoon's three images): frames are
  waiting their turn at the window. `setLowLatency(true)` (or `setGlassPace(true)` alone) before
  the app starts holds a frame a refresh when eight in a row had another waiting before them;
  "frames paced by the glass" says how many were held and the least time to the glass. Ask for
  the report's "input to the glass" before and after.
- `retrokit small --lean` leaves out the inspector and the script driver (`-d:retroLean`, 177 KB):
  a lean build is driven only if the app imports `retroui/drive` itself.
- A frame long with no span to blame and text in a new size on it: look for "gpu: an atlas grown"
  -- the letters' atlas doubled and what was in it sent again. Fewer sizes on one page, or the
  page's sizes drawn once while it opens.

## New in 0.99.44

- The smallest program: `retrokit small app.nim --lean` (no Vulkan, no fonts carried, on Linux the
  X11 driver alone -- `-d:x11` -- and `--gc-sections`): a first app 1.9 MB. Measured: 0.6 ms of the
  processor for a frame that changes at 720p or 1080p, the first frame 17-23 ms after the start,
  6.5 MB of the program's own memory. A 1080p frame drawn on the CPU is 8 MB by itself: "4 MB at
  1080p" is not a target the CPU's frame can meet.
- A start on Linux takes the desktop's font and settings from the kit's cache (the font looked up
  again on a thread; the settings while their files keep their stamps): no `fc-match` or
  `gsettings` before the first frame. `RETRO_FONT_LOOKUP=1` looks the font up as it starts.
- Measured against other kits' scenes: `python3 tools/bench.py --guibench cpu,gl` (a 30- and a
  3,000-row dashboard, a million-row list). An app written as the scene is -- every row in a
  `scrollPanel`, a plain loop -- answers an input in about a millisecond; a list longer than a
  few thousand rows still goes in a `grid` (only the rows that show are made).
- Ramsa TV's: a variable font's letters are varied once and kept (a new size costs its raster
  alone); the system's font for a letter none of the app's has is read on a thread, the letter a
  frame late; the report names a GPU pipeline made mid-frame ("gpu: a pipeline made") and each
  ended job's onDone and what its work held, let go -- a job whose work captured a big text or
  list shows there: return the list as its value, capture little.
- On the GPU a shape moved whole pixels (a sheet sliding in, a card dragged) is drawn from what
  was kept of it where it was. Nothing to change; a shape whose points are worked out at whole or
  half pixels is found again most often.
- A change to what the kit draws again, moves or keeps is checked by tests/test_oracle.nim: each
  frame as drawn the same to the pixel as the frame drawn whole, through a random history. An app
  of its own can do the same -- run a frame, keep `pixels`, `invalidate()`, run it again, compare.

## New in 0.99.40

- A `memo` under a pointer at rest is drawn as kept -- its control still lit, its tooltip kept --
  and runs again when the pointer moves, a button goes down or it leaves. Nothing to change.

## New in 0.99.37

- Nothing to do for Direct3D's shaders: they come compiled with the kit (a Windows app's first
  start compiles none). A frosted glass or a scrolled view's first move no longer waits for its
  pipeline on Vulkan or OpenGL: that frame draws it the other way, the next with the GPU's pass.
  A test that counts what the GPU drew from the first frame sets `setGpuPassesWait(true)`.
- A slow frame says how much of its time its thread did not run ("X of it running, Y not: the
  system ran something else, or the thread waited -- storage, a lock"; the speed log's "the
  thread not running"): that part is not the app's code to cut. `threadCpuNs()`, the frame's
  `ranMs`.
- "judder while a page moved" in the report: each move of the biggest scrolled view against the
  screen's pace, in device pixels (`judderStats()`); a frame a refresh late shows there.
- Android: what animates moves to the refresh its frame was begun by (`motionOnBeat`, on).
- Still shapes -- a chart's area, an icon's outline -- drawn again from the GPU's tiles kept the
  first time, not masked on the CPU (`gpuPathsKept`).
- `gpuDescription()` is kept text now, made again only when the GPU's state changes: read it in
  a frame freely.
- An app at rest with labels made from numbers: `keptText(key, body)` passed straight to the
  control (`joinText` for one that changes each frame); `tools/restallocs.sh app@Page` counts a
  page's allocations at rest.
- Tuning by eye: `knob` (`retroui/knobs`, F11) instead of rebuilding for each value.
- The first second: `showLastFrameAtStart()` (`retroui/lastframe`) shows the page left last time
  at the next start.
- A label of a value that changes every frame -- a clock's seconds, a frame's time, a position
  --: `label joinText("Frame ", n, " -- ", decimal(ms, 1), " ms")` joins it into a text the kit
  keeps (one of 32, started again each frame): no string made. `keptText` stays for what is
  shown again and again; `joinText`'s is written over, so pass it straight to the control.
- A window hidden a second gives its frame's memory back by itself (`dropFrame`; X11's shared
  memory too); nothing to call.
- Your own benchmark in CI: `tools/bench.py --compare REF --check` now holds each scene to its
  budget per system (`BUDGETS`) and fails a scene that gives no numbers.

## New in 0.99.36

- A part that moves with the clock alone -- your own spinner, a pulse, a shimmer -- drawn with
  `timedPart(r, everyMs, draw, ui.now, c, arg)` (`draw` a `{.nimcall.}` proc of `(r, c, arg,
  now)`, nothing captured): between the app's frames the kit draws only it again, in place; the
  app's frame runs four times a second, not sixty. `spinner` and `skeleton` do it already.
- On the GPU, without asking: what a later opaque fill covers is not drawn (`gpuCut`), batches of
  a kind joined (`gpuBatchesJoined`), a shape not drawn before -- a chart's area moving, a
  turning star -- covered by the shader from its edges (`gpuPathsCovered`), no mask made on the
  CPU. A shape drawn again is made a mask once and kept. `RETRO_GPU_COVER=0`, `RETRO_GPU_JOIN=0`,
  `RETRO_GPU_PATHS=0` (or `setGpuCoverCut`, `setGpuJoinBatches`, `setGpuPathCover`) as before.
- A long GIF of big frames plays through one picture on the GPU, not one texture a frame.
- A font's first use is named in the report ("text: the font ... unpacked and read"). A ✓, ✗ or
  an arrow no longer brings FreeSerif in (0.99.37: FreeSans has them).
- "frame: set up" in the report is the kit's start of a frame: its parts of a millisecond or more
  are named ("frame: set up: jobs ended, their onDone" -- your `onDone` code). Name a hook of
  your own in `beginFrameHooks` with `nameFrameHook(hook, "what")`.
- "input to the glass" now says, for the same inputs, how much was before the frame was given to
  the system and how much after: compare those, not "input to the screen" with the frames' wait.

## New in 0.99.35

- Many dots apart: one `discs(points, r, c)` call is one command drawn by the shader -- not a
  `disc` for each.
- A card's rounded picture that stays the same: `roundedOnce(r, 12, key, version): body` (made
  once, drawn from then on).
- A photo over its ground in a rounded mask is rounded by the shader when the photo is known
  opaque -- a poster decoded as `bfRgb565`, or `b.opaque = true` --; else its corners are copied.
- Never ask the system in a frame (Android's state, the network, the media session): `keptAsk`
  (`retroui/offframe`) asks on the kit's thread and wakes the frame only when the answer changed.
- A web page sooner: `warmWebEngine()` before `app` (WebKitGTK, WebView2).
- Vulkan makes its first pipelines with the device now; `vulkanEarlyPipesMs()` says how long.

## New in 0.99.34

- A rounded mask with only a picture (or one fill) in each corner is rounded by the GPU's shader
  as it draws. Anything else in a corner -- a dim over the picture, a progress line, a placeholder
  -- makes the GPU copy what is under the corner and put it back, a break in its drawing each:
  draw those outside the mask, rounded themselves (`roundRect(r, radius, c)`,
  `gradientFill(r, top, bottom, radius = ...)`, `shimmer(r, radius)`) or clear of the corners.
  The speed log's "GPU masks' corners copied" counts them; "GPU flushes" the breaks.
- What changes once a minute (a clock's text, a city's time, "Today") is worked out when the
  minute changes and kept, not in each frame.
- A `memo`'s inputs are what that part shows: a counter bumped by every save of the app draws
  every card again with it.
- Dots of a dot matrix: `discs(points, r, c)` for each glyph (dots apart are drawn by the
  shader, the answer kept wherever the glyph moves).

## New in 0.99.26

Nothing to change in an app. Vulkan's device is made on a thread of its own while the app starts
(its window, its fonts, its first frame laid out). What a finger scrolls leads it by where the finger will be
as the frame shows, from the system's own times of its places (since 0.97 from its speed as the
frames took it); the finger's own place (`ui.mx`, `ui.my`) is as the system said, for strokes and
drags (`setTouchPrediction(false)`: the old lead; `fingerAheadPx`). On
Android, while something moves, frames come one a refresh -- a move between two waits for the
next -- and a finger's moves of the refresh are waited for a moment. Where the system tells when
each frame was on the screen (Vulkan's display timing, Android's EGL frame timestamps) the frame
report has "input to the glass" -- the lag a person sees, the screen's queue and the compositor
included -- and how long a frame waits at the screen: send those with a complaint of lag.
A driver that limits how many allocations there are: `setVulkanBlocks(4)` puts Vulkan's images
and buffers in shared blocks (off by default: they set memory aside). The memory facts name which part grows after two minutes ("grows: the rest, no
name +7.5 MB a minute"), with Android's own count beside the map's (its graphics the GPU's).

## New in 0.99.25

Nothing to change in an app. On Android with Vulkan, a phone held on its side draws its frames
turned on the window's images (pre-rotation): the system turns nothing. Lag is measured from the
system's own time of each touch, key or move: the frame report's "input to the screen" line
(median, 95 in 100, the most), `inputToScreenStats()`, `inputToScreenMs()`. Send that line with a
complaint of lag; `tools/bench.py --latency` measures a drag on Linux. (0.99.28) For the lowest lag:
`setLowLatency(true)` before the app starts; a game: `setTearing(true)`; a pen on Android:
`setFrontBufferInk(true)`, then `frontBufferInk(true)` while drawing (OpenGL ES; 0.99.29 Vulkan too).
Read `newestInputStats()` too -- a frame begun late shows its newest input sooner while its first
waits longer. (0.99.29) Android 13's frame timelines steer the late start and a finger's lead (off:
`setFrameTimelines(false)`); iOS frames are paced to the screen at its top rate while they move;
Wayland tells "input to the glass"; "Vulkan's pipelines at the start" says how many the cache had.
(0.99.30) "Input to the glass" on Windows (Direct3D 11, 12) and Apple's systems (Metal) too; a web
page's inputs carry the browser's time and its canvas is `desynchronized` with `setLowLatency`. The
whole method -- measure, then one switch at a time -- is docs/guide/speed-memory-and-latency.md and
lesson 20; `RETRO_BENCH_FACTS=1` makes `tools/bench.nim` print the memory's parts at rest.
A Vulkan device lost to a GPU reset is made again (`vulkanDeviceLosses()`); on Android a frame that
keeps the app's thread three seconds goes into the fault log with where it was. Release APKs leave
out the code nothing reaches (smaller library, less memory at rest). On Android the report's screen rate
is the vsyncs' own now (it was a guess from the frames' pace); `homeWidget` no longer costs a
frame; GPU caches survive kit updates (no cold start after each); a scrolled list's move costs a
tenth of what it did on a big tablet.

## New in 0.99.24

Nothing to change in an app. On the GPU a shape that changes every frame -- a path you build
from data, a chart's area, a blob -- sends only its edges' coverage (the rest plain rectangles):
build it as `polygon` / `fillContours` freely each frame. Shapes with shaders of their own still
send nothing: `roundRect`, `softRoundRect`, `arc`, `thickLine`, `disc` -- prefer them for what
moves. A turned or resized sprite and a soft shadow cost less on the CPU. At rest the kit no
longer unpacks FreeSans for its line height. Android draws only what changed and tells the system
so (and Vulkan does where it has incremental present, not on Android): one small change, one small redraw, no
screen-sized copy each frame.

## New in 0.99.23

The GPU gets each rectangle as one record of 64 bytes, drawn as an instance (OpenGL ES 3, OpenGL
3.3, Vulkan): nothing to change in an app. The frame report names the letters its first frame had
to make ("size 0.83, 10 px: 3 -- 'O','N','%'") -- warm those, in that size; a glyph is the same
in every colour, so `warmText`'s colour matters not. A rate the report says is "guessed from the
frames' pace" is not the screen's: under Xvfb or a busy machine it moves; frames are late or not
by the first guess. On a phone, the memory the system names no one: the Vulkan memory the kit
asked for is said beside it -- the rest is the driver's. `RETRO_SCRIPT="wait:3;nodialog;quit"`
checks an app's start shows no dialog.

## New in 0.99.22

An app's own pictures -- icons, backgrounds, sprites -- can be ETC2 (`import retroui/etc2`):
`etc2Of(b)` (or a KTX file made by `tools/etc2pack.nim`, read by `loadPicture`) keeps an eighth of
the pixels' memory (a quarter with alpha), and the GPU keeps the blocks as they are where it reads
ETC2 (`gpuReadsEtc2()`); drawing it is `drawBitmap` as before. Not for photos a user edits: ETC2
loses a little (35 to 40 dB). More that allocates every frame without looking like it: `for x in
aSeq` and `for k, v in aTable` copy elements holding texts or lists (`mitems`, `mpairs`, an index);
`algorithm.sort` makes a buffer each call (sort in place, or only when the list changes); a cache
lookup with a closure for a miss makes the closure's room on every hit (look up first, call the
proc with the closure only on a miss). A 2D canvas or a Lottie drawn by the GPU stays the GPU's
with gradients, even-odd fills and clipped groups in it: each is painted alone and kept while it is
the same; text, pictures (`drawImage`) and composite operations other than source-over still make
the whole canvas a picture -- keep those out of an animation drawn every frame. Linux:
`setDmabufVideo()` (`retroui/videotexture`, opt in) has a VA-API decoder's pictures drawn by
OpenGL ES as they are, never copied through the CPU.

## New in 0.99.21

A proc with a closure in it makes the closure's room each time it is called, also when it returns
at its first line: a dialog with a closure (`stepOnce(..., proc () = ...)`, `job(proc ...)`, a
callback) drawn each frame "if open" made one each frame, closed. Write the check and the body as
two procs -- the check calls the body only while the dialog is open -- or put the closure in a small
proc taking what it reads (`proc stepMove(d: Doc; dx, dy: int) = d.stepOnce("Move", proc () = ...)`).
A list given to a call each frame (`filePicker(..., @["*.png"], ...)`, `["*" & ext]`) is made each
frame: a `const` (several lengths: `pats.toOpenArray(0, n)`), or a variable made when it changes.
A table's entry reached through a template (`template m: untyped = t[key]`) is copied by `for x in
m.items`: `let mp = addr t[key]` once. `webView` gives its event `lent`: `let ev {.cursor.} =
webView(...)` reads it without a copy (the kit keeps it, its address and title set only when they
change). Fonts: `setUserFont(fontFileBytes(path))` maps a TrueType file instead of reading it,
and the kit, its layout and the PDF writer share one copy of a font's bytes (`FontBytes`; a
`string` still works). On the GPU, small pictures share pages (one texture bound for many,
`memoryFacts()` counts "GPU pages of small pictures"); a canvas that changes a few rows sends
those rows only. `smokeReport` says what the GPU was given a frame (`gpuTally`: draw calls,
vertices, pixels sent).

## New in 0.99.20

`keptText(key, body)` makes a text once for its key at its place in the code and gives the kept
one after: `label(keptText(n, "Pressed " & $n & " times"))`, `beginArea(keptText(i, "row" & $i))`
-- no `(n, text)` of your own to keep. The key is anything `hash` takes -- several as `hashOf(a) !& hashOf(b)` (`hashOf`, 0.99.58: a fraction in it counts in the browser too)
(a tuple of texts copies them); the texts are kept for the app's life, so key them by what is shown, not by time.
More that allocates every frame without looking like it: `for i, x in aSeq` copies each `x` (read
`aSeq[i]` by index, or `template x: untyped = aSeq[i]`); `let x = aSeq[i]` copies; a text made
into a key each frame (`name & "/" & $size`): key a table by a tuple of numbers and a hash
(`(hash(name), size)`) or write the text into one kept (`buf.setLen(0); buf.add ...`); a proc that
returns a whole list kept elsewhere copies it each call (keep your own until it changes); `if c: a else:
b` between two texts that are not literals copies the one chosen; `[a, b]` of text variables
copies them; `@arr` makes a seq; `tr(s)` copies a text that is not a literal (`if translating():
tr(s) else: s`); a closure in a proc makes that proc's room at every call, even when the closure
does not run (a `job(proc ...)` in a page's proc: put it in a proc of its own). A menu or a sheet's
items: make them while it is open, and keep them while it closes. The kit's own -- a message box, the
tabs and tab strips, labels of several lines, the path and drive bars, the folder tree, `factList`,
`pictureAt`, markdown, the frame profiler, memos -- make nothing now; `placeList()` and `undoLabel()`
are given as kept, `laterValue` is `later` without the copy. A `webView` still gives its page's
address and title in its event each frame: two texts.

## New in 0.99.19

Every example was counted at rest (`tools/restallocs.sh NAME`, an app in a folder by its name):
what made Android APIs, Retro Mail, Native APIs and Retro Podcast allocate each frame is what to
avoid in yours -- a closure written anywhere in the app's block (its room made every frame, even
for a page not shown: a proc of its own), a text made only to compare with the last frame's (keep
its parts), a query of the store asked again because it found nothing (keep "asked for this
version"), a title made before `if shown`, `"Ctrl+" & $n` for each shortcut (a const array).
`pixelIcon`, `deviceName`, `osVersion` and `userName` are kept by the kit and given as kept
(`lent`): call them each frame, but do not put them in an `if` expression with another text --
draw each branch.

## New in 0.99.18

The speed log counts a call into the system once even when the call round it (a notification's)
ends in the next frame, and names sound and buzz ("system: media.play", "system: vibrate"). When
the screen changes its rate while you record, the log's top line and the frame report say it once
("144 Hz, 120 Hz from 10.5 s"; `refreshChangesText()`), each frame late by its own. A page's first
frame gives its glyphs' sizes as `style(size = ...)` takes them -- "size 0.75, 12 px: 25" -- so
`warmText(texts, style(size = 0.75))` is exact; words you only know later (the GPU's name, a list
being read) are warmed once they are: `if framesShown() >= 3 and not warmed: warmText(...)`. A
warmed letter costs four glyphs (its quarters of a pixel), some 1.3 KB at 16 pixels; on the GPU
it goes in only where the atlas has room -- an atlas is never made bigger for it. Pictures that
failed are counted by kind and server ("timed out, ktv.im": 5; `failKind(why, src)`), and a late
frame drawn from memos names them: "after memo home:places, before memo prow:new". Your app's
memory in a script: `RETRO_SCRIPT="wait:3;memory:at-rest.txt;quit"` (`memoryReport` and every
`memoryFacts` line, the kit's fonts by face and the fonts handed over, the system's). From a running app (0.99.61,
`RETRO_DRIVE=7000`): `retrokit drive 7000 memory`, `report`, and `frames 60` -- a frame's milliseconds in the mean and the longest.

## New in 0.99.17

The frame report says more by itself: a late frame's slowest container names its longest stretch
of your own code and between which of its parts ("in the page: panel tv:home 43.4 (its longest
stretch of the app's own code 38.2, after memo tv:row3, before memo tv:row4)") -- wrap a part in
`profiled("name"): ...` to name it; "pictures that failed: 34 -- "HTTP 404": 30, ..."
(`picturesFailedText`); "Vulkan's pipeline cache: PATH, N KB read" and "... written"; a page's
first frame "glyphs not made ahead 59 (size 1.4: 25, ...)" -- pass those texts to `warmText`
before the page shows (it makes every quarter of a pixel now, 8 ms at a time at rest); "present in
none of its parts" when the GPU's wait is not the screen's. `memoryFacts`: "the rest, its own by
name" and "the kit's GPU textures" by part (`drawingTextures`). The speed log counts a call inside
another once ("inside them:" when slow); a stutter is two gaps or one past two refreshes.

At rest: write numbers and dates in place -- `s.setLen(0); s.addNumber(total); s.add " due "; s.addDate(d)`
(`retroui/business`), and a grid's cells with `cell(row, col, into)`; `accessName(...)` makes its
name only while a screen reader is on, so `"Line " & $i` there costs nothing; a phone control's
text cut to fit is kept by the kit. `RETRO_SCRIPT`'s `frames:N` counts without the tree for
screen readers, as your users have it; `tools/restallocs.sh ledger podcast@Queue` (a page opened
by a click first). Make your document, filter or sort again only when its data changed (a hash of
it beside it: invoice and ledger do).

## New in 0.99.16

The speed log: `speedLogNote("Server: eu-2")` before it records puts the line at its top; while it
records, under NOTES with the second ("opened the keypad"). `speedLogGesture = true`: two fingers
held still two seconds anywhere, or Ctrl+Alt+Shift+L, open its control over any page -- no debug
page needed. Its refresh rate is the report's; each system call's count a second (five a second
or more is a finding: each is a call into Java). Your own frame report, on before it, is left on.
A late frame's spans name its three slowest containers ("in the page: group Posters 40.1") and a
memo's making ("memo: home 25.1"). Frames at rest: built with `-d:nimAllocStats`,
`RETRO_SCRIPT="wait:2;frames:120;quit"` prints "frames:120 made N allocations" (the kit's own five
examples: none, `tools/restallocs.sh`); keep what you draw from your state as a string beside the
state, made again when it changes.

A whole app's pages at rest with none (examples/tasks, every page, `tests/test_noalloc.nim`):

```nim
var keyText: string                      # (a row's key, written in the same string each frame)
proc keyed(a: string; n: int): lent string =
  keyText.setLen(0); keyText.add a; keyText.addInt n; keyText
proc page(): lent string = stacks[tab][^1]     # read where it is: `string` would copy it
var shown: seq[int]                      # (the rows of a list, filled into the same seq)
inListInto(shown, list)                  # not `let idx = inList(list)`: a new seq a frame
for i in shown:
  template t: Task = store.tasks[i]      # not `let t = store.tasks[i]`: its strings copied
  discard checkRow(t.title, done, detail = dayText(t), key = keyed("t", t.id))
```

`sort` makes room for its merge: sort a list of rows in place (an insertion sort for a page's
handful). `for i, x in seq` copies `x`; a closure in a proc makes its room at the proc's start
whatever branch runs -- put it in a proc of its own. Android: each call into Java makes Java
garbage -- the kit's polls (`notificationActions`, `sharedIn`, `takeLink`, `storeEvent`, `onGlue`)
ask Java only when it said something came now, so asking them every frame is cheap; the speed log
names every system call by name with its count a second.

## New in 0.99.15

**The speed log** (`import retroui/speedlog`): put `speedLog()` on a debug page or a settings
sheet -- Record, use the app, Stop, then Copy or Share. One text: the device and how it draws
(Vulkan's present mode), the memory at launch, at the start, every 5 s and at the end (and
`memoryFacts`), each page's frames by state as a share of a refresh, each touch (tap or drag,
held, moved, its frames, the longest gap while it moved), the kit's own system calls timed, the
allocations a frame (built with `-d:nimAllocStats`), then FINDINGS in plain words -- SLOW,
STUTTERS or GOOD per page, where the late frames' time went, which drag stuttered, how the
memory grew -- and the frame report. `startSpeedLog`, `stopSpeedLog`, `speedLogText` without the
control.

**The frame report** (`startFrameReport`, `frameReportText`): each frame's own work beside the
wait for the screen ("waited for the screen"), late counted in refreshes of the screen
(`screenRefreshHz`); frames a timer drew are "animating", apart from "at rest"; "input: N frames
took it, M more ran to show what it changed" -- what each input cost. `profiledCall("dial",
drawDial)` is a span in one line (`profiled("x"): body` cannot follow `of 0:`).

**Memory** (`memoryFacts()`): the resident size and its parts, the kit's fonts, atlases, GPU
textures and buffers (Vulkan's let go and not yet destroyed, its descriptor sets last frame),
Java objects kept (Android), the pictures kept, the profiler's frames.

**Allocations**: built with `-d:nimAllocStats`, the profiler counts "allocations" a frame and
`RETRO_STRICT=1` says each frame that changed nothing on the screen and made some (once a second);
`RETRO_SCRIPT="wait:1;frames:120;quit"` runs frames with nothing changed. With `-d:nimOrcStats`,
"cyclic objects freed" -- none at rest.

**Made ahead between frames, by the kit**: an atlas past 60 % full gets its next size made while
nothing moves (a 2048 x 2048 texture made in a frame cost a Maleoon 18 ms); `warmText(lines,
style)` makes a page's glyphs -- and on the GPU sends them -- before the page shows (a page's
first frame made 88 glyphs and sent 138 masks in it, 13 ms).

**The GPU's memory** (0.99.56): letters, shapes and small pictures lie in two textures that grow as they fill, to
16 MB each. `gpuAtlasMost = (2048, 1024)` before `app` stops them at 4 MB each, for an app with full pages of ink or
hundreds of big shapes; going back to a page sends its shapes again. The frame report's "GPU atlas wiped" says how often one was
emptied, "GPU atlas let past its limit" that a window needs more than it was given (one emptied in three frames running gets a step
more until the next long rest): raise it. `gpuAtlasSides()` (0.99.57): how big the two are now.

## In detail

- **Long lists you draw yourself:** a `for` loop of labels or rows costs
  every row on every frame (and a key or a click runs the frame twice: the
  frame report counts it, "frames an input").
  For thousands, draw them with `visibleRows` inside a `panel` or
  `scrollPanel`: only the rows in view are drawn, the others keep their
  room (`varying = true` for rows of their own heights, a chat's wrapped
  lines). Or use `grid` / `listbox`, which do it themselves.
  ```nim
  panel:
    for i in visibleRows(lines.len, key = "log", varying = true):
      withId(i): paragraph(lines[i])
  ```

- **Wrapping text yourself:** don't measure a growing line with
  `textWidth(line & " " & word)` for every word -- that measures each line
  again and again. A `LineMeter` carries the width on, the same number
  `textWidth` would give (plain ASCII; `m.ok` false: use `textWidth`):
  ```nim
  var m = lineMeter()            # (bold, mag as textWidth's)
  m.add "The quick"
  var cand = m
  cand.add " brown"
  if cand.width > maxW: echo "a new line" else: m = cand
  ```
  `paragraph` and `wrapLines` wrap so already.

- **Check it at rest:** `RETRO_SMOKE=14 ./app` starts it for real, times
  the first frame (`firstFrameMs()`), measures 3 seconds untouched, then
  clicks and types until 14 s; it ends 0 (ok), 1 (a fault) or 2 (busy
  while untouched), with a line on stderr (and in `$RETRO_SMOKE_OUT`). Run
  it in a home of its own: the clicks reach anything. The kit's
  `tests/smoke/run.sh` does it for its apps. For a leak: `RETRO_SMOKE=3600
  RETRO_SMOKE_STAY=1 RETRO_DEVICE_MB=2048 ./app` (an hour; an Exit clicked
  does not end it; the caches sized as on a 2 GB phone) with its memory
  watched -- the kit's `tools/soak.sh` does it and says which kept growing.

- **See why it draws:** F12 in a debug build (`RETRO_INSPECT=1` in any)
  shows the inspector: each frame's time, **why it ran** (the input, or
  the line that asked: `ui.redraw = true at app.nim:42`, `wakeIn at
  ...`), what the next one waits for, the control under the mouse and
  the frame's controls by name, and where the last frames' time went (the
  frame profiler's spans and counters). An app at rest says "at rest".

- **See where a frame's time goes:** `RETRO_TRACE=trace.json ./app` writes
  each frame as a Chrome trace (chrome://tracing, ui.perfetto.dev):
  the app's code, finishing, drawing, the GPU's draw and swap, with
  counters (draw calls, vertices, bytes sent). Spans of your own:
  `profiled("load"): ...` and `profCount("rows", n)` (`retroui/frameprof`;
  off, a test of one bool). Measure before and after a change for speed.

- **Start fast**: work the first frame can do without waits for
  `framesShown() > 0`; `scanFontsSoon()` at the start of an app that lists
  the system's fonts; `addFontData(..., packed = true)` early (unpacked on
  a thread from then). A font offered only to be shown once (a preview of
  a font file) is let go after with `dropFontData(family)`: offered fonts
  are kept for as long as the app runs.

- A value worked out from others that is slow to work out (a filtered and
  sorted list of thousands): `import retroui/signals`; `let q = signal("")`,
  `let shown = computed(proc (): seq[Row] = rows.filterIt(q.value in it.name))`,
  then `shown.value` in the frame -- worked out again only when `q` changed
  (`q.value = text` sets it and asks for a frame). Not for ordinary state:
  an immediate mode frame reads plain variables.

**Speed.** Run `python3 tools/bench.py --compare HEAD~1 --check` after a change to drawing;
`python3 tools/bench.py --gpu vulkan,gl` (`metal,gl` on a Mac) measures each GPU API, and
`python3 tools/benchdevice.py android --gpu vulkan,gl --abi:arm64-v8a` a phone's.
`RETRO_STRICT=1 ./app` names frames over 8 ms and files read in a frame. `retrokit fast app.nim
--pgo` for the fastest build.

- Vulkan (0.99, `retroui/vulkan`): `vulkanReady()`, `vulkanDevice()`, `vulkanSoftware()`,
  `vulkanMatmul(a, b, m, k, n)`; `gpuMatmul` goes there first (`computeVulkan = false`: the OpenGL
  ES way only; `RETRO_VULKAN=0`). 0.99.1: `gpuMatmul(a, b, m, k, n, keepB = true)` keeps a model's
  weights on the GPU (known by their content); `gpuSoftmax`, `gpuConv`.

- The picture cache keeps opaque photos in two bytes a pixel (`compactPictures = false` for four;
  0.99.1).

- Frames shown by the GPU (0.99.1): `import retroui/gpuframes`; `showFramesWithGpu()` (Metal on
  macOS, Direct3D 11 on Windows, Vulkan on X11; `faVulkan` etc. to choose; `RETRO_GPU_FRAMES=1`)
  -- `framesShownWith()`, `gpuFramesError()`. `presentThreadOn` (a framebuffer console's frame put
  by a thread of its own). Web: a threads build's frame goes up from a worker by itself (0.99.2;
  `Retro.boot({ offscreen: false })` / `?offscreen=0` keeps it on the page), `?webgpu=1` through
  WebGPU.

- Frames drawn by other GPU APIs (0.99.2, `import retroui/gpuframes`): `drawWithVulkan()` (or
  `RETRO_GPU_API=vulkan`; X11, Windows, Android) -- `drawnWithVulkan()`, `vulkanRendererError()`;
  `drawWithAngle()` (`RETRO_GPU_API=angle`: ANGLE's libEGL and libGLESv2 beside the app, Direct3D
  11 on Windows, Metal on macOS; taken by itself there unless `RETRO_ANGLE=0`) -- `drawnWithAngle()`,
  `angleError()`. Frosted glass (`backdropBlur`) is blurred on the GPU, nothing read back.
  `RETRO_VULKAN_MAILBOX=1`: the newest frame at each refresh. Android: `drawVideoTexture(key, path,
  r)` (`retroui/videotexture`) draws a video from a GPU texture as the kit's own picture (glass over
  it blurs it); elsewhere (0.99.11) the player `videoView` uses, its pictures drawn the same way --
  false only where there is no player (`videoView` then). 0.99.12: `setVulkanVideo()` before the
  window opens keeps Vulkan with a video on Android (the decoder's pictures read in place; opt in:
  the frame report's `video:` line says which way it went). Vulkan draws the frame straight into
  the window's images (`RETRO_VULKAN_DIRECT=0`: through its own image, as before).

- 0.99.11, memory and speed: at rest (`restTrimMs`, 3 s with nothing new shown) the kit lets go of
  what is not on the screen -- `onRest(proc)` for the app's own caches; a picture the GPU holds
  keeps no CPU copy (`releasePixels`); rounded shapes, shadows, lines, arcs, pictures in rounded
  corners and the glass material are drawn by their shaders (nothing to do: draw them as before).

- 0.99.3: the GPU draws by itself on every system with one (macOS, iOS, Wayland, the screen
  driver, SDL, GTK 4, Siwin, a browser with a real GPU too) -- `gpuDescription()` says why when
  it does not; `framePicture()` reads its frame (0.99.42: `readFramePicture()` and
  `framePictureRead()` the next one drawn, never passed over). `showFrameTimes()` / `RETRO_FPS=1` (`--es
  RETRO_FPS 1` on Android): frames a second, the app's and the screen's time, the slowest containers
  (`slowestNodes`). The frame tree (`frameTree`): a press goes to the control on top; the arrow
  keys walk containers (`nodeBegin(nkGroup, 0, r)` ... `nodeEnd()` for one of yours). Android: a
  video or a web page over the drawing lies under the app's picture too, its place left clear --
  menus and dialogs are drawn over it, never hidden for them; under it, the app draws on it.
  `backdropBlur` draws its tint alone where blurring costs much (`blurCostly`; `cheapGlass`).
  `retroapk --maven-repo:URL|FOLDER`.

- 0.99.5: the GPU draws with each system's own API -- Vulkan on Android and X11, Metal on macOS
  and iOS, OpenGL elsewhere and where they cannot start (its first frame checked; the next taken
  without a word); `gpuDescription()` says which and why the others did not, `gpuApi()` which
  draws. Choose: `setGpuApis([gaGl])` (`import retroui/gpubackend` for the names; or
  `RETRO_GPU_API=gl|vulkan|metal`, `-d:useOpenGl`, `-d:useVulkan`, `-d:useMetal`). Your own
  OpenGL shaders (`gpuCompileProgram`), the 3D view's and the photo filters' GPU paths need
  OpenGL: `setGpuApis([gaGl])` in such an app. A frame that allocates nothing: a grid's text into
  its buffer -- `grid(cols, n, proc (row, col: int; into: var string) = (into.add "Row ";
  into.addInt row), sel)` --, `textEllipsized(x, y, s, w, color)` for a text cut short, ids of
  numbers `makeId(fnv(i, fnv("row:")))`, a label of a number written into a string you keep
  (`buf.setLen 0; buf.addInt n; label buf`), springs in a loop under `withId(i)`.

- 0.99.6: Windows draws with Direct3D 12, then 11 (`retroui/d3d12`, `retroui/d3d11`; nothing to
  install), a page with WebGPU, then WebGL 2 (`retroui/webgpu`; `?webgpu=0` or `Retro.boot({ webgpu:
  false })` keeps WebGL 2); `RETRO_GPU_API=d3d12|d3d11`, `-d:useD3D12`, `-d:useD3D11`,
  `RETRO_D3D_DEBUG=1` (the debug layer's words on stderr). OpenGL ES on Vulkan is gone:
  `drawWithVulkan()` (`drawWithVulkanGl` and `vulkanRendererRelays` are gone, 0.99.20). An app's own
  OpenGL shaders still ask for `setGpuApis([gaGl])`.

- Pictures in less memory (0.99): `decodeJpeg(data, scale = 2, format = bfRgb565)` (two bytes a
  pixel: posters, backdrops), `toFormat(b, bfRgb565)`, `toFormat(b, bfAlpha8, ink = 0x000000)`
  (a mask or a shade, one byte), `bitmapBytes(b)`; for drawing only (`drawBitmap`,
  `drawBitmapCover(r, b)`: filling `r`, its shape kept) -- `toFormat(b, bfArgb32)` for the rest.

- `drawImage` of a whole canvas-sized picture every frame to keep a still
  background: use `ctx.layer(...)` (drawn once, copied after).

- Making a string or a seq in the frame code of something that does not change
  (`"Total: " & $n` every frame is fine; building big lists every frame is not):
  an unchanged frame of the kit itself takes no memory.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Reading "ms" of a frame as its cost | the wait for the screen is in it: 11.6 ms of which 11.4 waited | "own work" in `frameReportText` |
| Building strings and seqs every frame for what does not change | allocations at rest: the allocator's work, memory churn | keep them; `RETRO_STRICT=1` with `-d:nimAllocStats` says which frames |
| A page's first frame laying out hundreds of new words | a frame of 10-15 ms as it shows | `warmText(words, style)` before it shows |
| The first line of code (or bold, or Arabic) a scroll brings | one frame of 8-17 ms: its font unpacked in it | `warmFont(style(mono = true))` when the page opens (0.99.46) |
| Judging speed in a debug build | ten times slower | `-d:release` |
| `drawImage` of a whole canvas picture every frame | a copy a frame | `ctx.layer(...)`: drawn once, copied after |
| Sending a speed log without a drag in it | no gaps measured: a still finger asks for no frame | drag the lists and the dials while it records |
| `label("Pressed " & $n & " times")` every frame | a string or two made each frame at rest | keep `(n, text)` and make the text when `n` changes |

## In five lines

1. `speedLog()`: record, use, stop, share -- the findings in words.
2. The frame report counts own work, the screen's wait, frames per input.
3. `memoryFacts()` names where the memory is.
4. Nothing made in a frame at rest: `-d:nimAllocStats` and `RETRO_STRICT=1` prove it.
5. Big lists through `visibleRows`; pages' words through `warmText`.
