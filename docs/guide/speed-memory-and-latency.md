# Speed, memory and latency

[The guide](../controls.md) · Before: [Screen readers and input methods](screen-readers-and-input-methods.md)

An app made with the kit is quick and small without anything set: a frame
at rest allocates nothing, the GPU draws where the system has one, a page
not seen lets go of its drawing caches. This page is for when you want more
-- the lowest lag under a finger or a pen, the first frame sooner, the
memory down on a small phone -- and for how to see what an app really does
before you change anything. Each switch is set before the app starts
(`retroui/switches`, or the environment variable beside it); each says
what it costs. [Lesson 20](../../tutorials/20-fast-and-light/) takes a
whole app through it.

## Measure first

What is slow is seldom what you think. The kit measures itself:

- **The frame report** (`retroui/frameprof`): `startFrameReport()` keeps
  the slowest frames with their parts -- your code, laying out, drawing,
  the GPU, waiting for the screen -- and facts about the app (the GPU, its
  caches, the first frame); `frameReportText()` is all of it as text.
- **A trace**: `RETRO_TRACE=trace.json` writes every frame's parts for
  chrome://tracing or ui.perfetto.dev.
- **speedLog** (`retroui/speedlog`): `speedLog()` on a page of the app --
  Record, use it, Stop, Copy -- one text from a phone you do not have in
  your hands: the device, the memory as it went, each touch, FINDINGS in
  plain words. A page's first frame each time it is shown is counted apart
  from the rest (0.99.35: `PageReport.shows`, `showMaxMs`, `slowestShow`;
  "shown: N times" in the report): a page that takes long to show is
  "SLOW TO SHOW" there, not slow frames.
- **The lag, measured**: `inputToScreenStats()` from an input to its frame
  given to the system (`fromSystem`: how many of them came with the
  system's own time); `inputToGlassStats()` to the glass, where the system
  says when each frame was on the screen; `toGlassStats()` how long a frame
  waits at the screen; `newestInputStats()` the frame's newest input.
  `lagStatsReset()` counts again: one way, then the other.

```nim
import retroui, retroui/frameprof

startFrameReport()
app "Measured", 640, 480:
  label "Move a finger, then press Show"
  if button("&Show"):
    let s = inputToScreenStats()
    let g = inputToGlassStats()
    echo "to the screen: ", s.median, " ms (", s.fromSystem, " of ", s.n, " timed by the system)"
    if g.n > 0: echo "to the glass: ", g.median, " ms"
    echo frameReportText()
```

Where the system says when frames reach the glass:

| System | How | Since |
|---|---|---|
| Android, Vulkan | VK_GOOGLE_display_timing | 0.99.26 |
| Android, OpenGL ES | EGL_ANDROID_get_frame_timestamps | 0.99.26 |
| Linux, Wayland | wp_presentation | 0.99.29 |
| Windows, Direct3D 11 and 12 | DXGI's frame statistics (a flip-model swapchain) | 0.99.30 |
| macOS and iOS, Metal | the drawable's presentedTime | 0.99.30 |
| A web page | the browser's time of each input (`fromSystem`) -- not the glass | 0.99.30 |

## The lowest lag

| Switch | What it does | Where | What it costs |
|---|---|---|---|
| `setLowLatency(true)` (`RETRO_LOW_LATENCY=1`) | one frame queued for the screen at most: Vulkan's FIFO_LATEST_READY, Direct3D's waitable swapchain of one, two Metal drawables; a finger's frames begun late on Android; X11's compositor asked to step aside; on a web page a canvas drawn past the page's compositor (`desynchronized`) | every system | a frame that runs past a refresh is a refresh late: a stutter you may see |
| `setLateStart(true)` | while a finger is down, a frame begun just before the refresh, by Android 13's own deadline: its input the newest | Android | a frame that takes longer than it did lately misses its refresh |
| `setFramePacing` (on) | frames paced to the display's beat while something moves -- and on iOS at its 120 Hz | Android, iOS | off: a frame for each move, some shown twice, some never |
| `setFrameTimelines` (on) | the late start and a finger's lead by Android 13's frame timelines | Android 13 on | -- |
| `setTouchPrediction` (on) | a view under a finger led to where it will be as the frame is shown | every system with times (the web too, 0.99.30) | a sharp turn is overshot for a frame |
| `setFrontBufferInk(true)`, then `frontBufferInk(true)` on a drawing page | ink drawn straight on the screen's buffer | Android (OpenGL ES; Vulkan's shared image) | tearing while the page draws; the rest of the app as before |
| `setTearing(true)` | frames shown at once, torn where they meet the refresh | every GPU API | tearing: for games, not for text |

Try one at a time and measure: `lagStatsReset()`, a minute with the
finger, then the numbers above. The device check (`tests/android/devicecheck.nim`)
does this as an A/B on a phone.

## The first frame

- `setGpuEarly` (on): Vulkan's device made on a thread while the app
  starts.
- `setCpuFirst` (on, X11): the first frame drawn by the processor, the GPU
  started for the second.
- Vulkan's pipelines are kept in the app's cache folder for the next start;
  the frame report's "Vulkan's pipelines at the start" says how many were
  found there and how many were made anew (all of them once after an update
  of the kit). They are made on every core at once; the render pass and
  the pipelines of the first frame (0.99.35) with the device itself, while
  the window is still being made (`vulkanEarlyPipesMs()`;
  `RETRO_VULKAN_EARLY_PIPES=0` not).
- `warmWebEngine()` before `app` (0.99.35): the web engine started while
  the window is made -- WebKitGTK's thread and web process, WebView2's
  environment --, the first page not waiting for it.

`firstFrameMs()` is the time to the first frame, from the app's start.

Direct3D's shaders come compiled with the kit (0.99.37): a Windows app's
first start compiles none of them (`RETRO_D3D_BUILT=0` compiles them on
the device, as before). A pass whose pipeline is not made yet at a first
start -- the frosted glass, a blur, the rows moved -- is not waited for: drawn the
other way that frame while Vulkan makes it on a thread (OpenGL: its
driver's threads), a frame after by itself; the rest are made while
nothing moves (`setGpuPassesWait(true)` waits, as before).

The page left last time can be shown before the first frame:
`showLastFrameAtStart()` (0.99.37, `retroui/lastframe`) before
`startApp` keeps the window's picture as the app goes to the background
or ends, and shows it at the next start while the fonts unpack.

## Memory

- `memoryFacts()` and `memoryReport()` (`retroui/memwatch`): the process's
  memory by part -- libraries, the heap, the GPU's driver -- beside what the
  kit holds: fonts, glyphs, pictures, the GPU's textures and buffers. The
  driver's part is not yours to cut: on a desktop's software Vulkan
  (lavapipe) it is most of it.
- A page or a window not seen lets go of its drawing caches; a warning from
  the system wakes the app to do it now. `onMemoryPressure` lets the app
  let go of its own; `releaseMemory()` does all of it at once.
- A frame at rest allocates nothing: `tools/restallocs.sh` checks an app
  (built with `-d:nimAllocStats`, 120 frames with nothing changed), and
  `tools/bench.py --compare` checks a release against another
  (`RETRO_BENCH_FACTS=1` prints the memory's parts at rest).

## A frame that does little

The kit draws only what changed and asks for a frame only when something
moves. What keeps it so in your app:

- Work off the screen's thread (`job`, `fetch`): a frame does not wait.
- The system asked off the frame (0.99.35, `retroui/offframe`): `keptAsk`
  asks on the kit's thread every so often, or when told, keeps the answer
  and wakes the frame only when it changed -- a call into Java, D-Bus or a
  web view is never made by a frame.
- Many dots at once in one `discs(points, r, c)`: one command, one quad a
  dot for the shader.
- A rounded picture that stays the same made once: `roundedOnce(r, 12,
  key, version): body` (0.99.35).
- A part that moves with the clock alone -- a spinner, a placeholder's
  shimmer -- drawn by `timedPart(r, everyMs, draw, now)` (0.99.36): between
  the app's frames the kit draws only it again, in place, and the app's
  code runs four times a second, not sixty (`timedRedraws`).
- A font's first use -- unpacked and read -- is named in the frame report
  ("text: the font ... unpacked and read, first used", 0.99.36), not as
  the app's code. ✓, ✗, arrows, stars and boxes are FreeSans's own
  (0.99.37): they no longer bring FreeSerif in.
- Text made from numbers each frame -- `$n`, `&` -- is an allocation each
  frame: `keptText(key, body)` passed straight to the control makes it
  once a key (0.99.37: Dial's Stopwatch and World pages, none at rest). A
  value that changes every frame -- a clock's seconds, a frame's time --:
  `joinText("Frame ", n, " ", decimal(ms, 1))` passed straight to the
  control joins it into a text the kit keeps (0.99.37), no string made.
- A window hidden a second gives back the frame the processor drew in --
  on X11 its shared memory too -- and draws it whole when shown again
  (0.99.37, `dropFrame`).
- A frame late with little of the app's code in it: the report says how
  much of it the thread did not run -- the system ran something else, or
  it waited on storage or a lock (0.99.37, `threadCpuNs`) --, and
  "judder while a page moved" how far a scrolled page's moves were off the
  screen's pace (`judderStats`).
- "frame: set up" is the kit's work before the app's code: the screen
  readers' tree, the drawing begun, and the hooks at a frame's start --
  jobs' `onDone`, pictures decoded, background work's callbacks -- each
  of a millisecond or more named (0.99.36; `nameFrameHook` an app's own).
- On the GPU (0.99.36): what a later opaque fill covers is not drawn and
  a fill partly under one is cut (`gpuCut`); batches of a kind are joined
  where nothing between them touches (`gpuBatchesJoined`); a shape not
  drawn before -- a chart's area moving -- is covered by the GPU's shader
  from its edges, no mask made on the processor (`gpuPathsCovered`).
  `RETRO_GPU_COVER=0`, `RETRO_GPU_JOIN=0`, `RETRO_GPU_PATHS=0` each as
  before, the same pixels.
- A long list in a `feed`, a part that seldom changes in a `memo`.
- A template, not a proc made in the frame: a proc that captures the
  frame's variables is an allocation each frame.
- Strings made once, not in each frame: `label "Total: " & $n` builds a
  string each frame; a number that has not changed can keep its text.

---

[The guide](../controls.md) · Before: [Screen readers and input methods](screen-readers-and-input-methods.md)
