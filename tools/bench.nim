## The kit measured: one scene of tools/bench.sh, run as an app ($RETRO_BENCH:
## rest, list, dashboard, document, type), its numbers written as a JSON line to
## $RETRO_BENCH_OUT (else stdout) and the app ended.
##
## - startup: the program started to its first frame shown (the kit's own
##   measure, `firstFrameMs`)
## - at rest: 5 seconds after the first frame with nothing happening -- the
##   memory (resident) and the processor's time
## - a scene: 600 frames, each asked for 16 ms after the last (as a 60 Hz
##   screen would), each changing what is shown -- the processor's time a
##   frame (all of the process's threads), the slowest frames (the 99th
##   percentile of the time between frames) and the most memory
##
##   rest       a number and three buttons
##   list       a grid of 100,000 rows of three texts, scrolled 8 pixels a frame
##   dashboard  600 cells, each its own color and a number that changes every frame
##   document   40 paragraphs (about 20,000 letters) wrapped again to a width
##              that changes every frame
##   type       24 lines of a type specimen, each in another of 48 sizes and
##              four faces every frame (the glyphs' caches full: the GPU's
##              atlas grown or emptied)
##   phone      a phone's settings page in the Gloss look -- bars, glossy tiles,
##              a switch, a slider, two groups of rows -- a pixel lower each frame
##   feed       5,000 posts (a face, a name, a paragraph, every third a 1600 x 1200
##              photo, every tenth a video's still) scrolled 8 pixels a frame
##   gallery    10,000 photos (1600 x 1200 each) in 200-pixel cells, scrolled 8
##              pixels a frame
##   bunnymark  10,000 sprites (retroui/game) moving and bouncing, every one drawn each
##              frame (how many a 60 Hz frame holds: `spritesAt60`)
##   springs    500 springs, their targets changed every second
##   spinner    a window of 300 labels, fields and buttons that do not change, a spinner turning
##              beside them (what each frame costs while only the spinner moves)
##   memo       the same, the still part in a `memo` (drawn from what it kept, not run again)
##   turned     2,000 sprites drawn smooth (between a picture's pixels): half turning, half at
##              one and a half times their size, upright
##   lottie     12 Lottie animations of 200 x 200 (a turning square, a circle crossing, a stroked
##              ring, a gradient bar), each on another frame every frame: Canvas 2D's drawing
##   paths      (0.99.24) 12 blobs of 64 points and a chart's area of 100 points, their shapes
##              changing every frame: shapes with no shader of their own (on the GPU, strips)
##   long       (0.99.54) 3,000 rows of a round, texts, a pill, a bar, every one laid out in each frame
##              though thirty are seen, 8 pixels lower each: what a page costs that leaves nothing out
##   flick      (0.99.63) a page flicked again and again, 9,000 pixels a second at first, slowing: cards with a
##              shadow, a round face, words in two scripts and never the same twice, pills, icons, a photo of its
##              own in every second card -- all of it new to the screen and to every cache. What a finger asks for
##   drag       (0.99.25) a finger dragging the list of `list`, the moves from the system --
##              `tools/bench.py --latency` sends them through X11's XTest, 120 a second --, the
##              frames as they come: each input's time to the screen (`inputToScreenStats`: its
##              median, 95th percentile, longest; from the X server's time of each). Not in "all".
##   video      (0.99.27, issue #12) a video playing the whole run, its picture under no controls:
##              $RETRO_BENCH_VIDEO, a file or an address (`tools/scenesoak.py --scenes video` gives
##              it a live HLS stream of its own, made by ffmpeg). Not in "all".
##
## (0.99.44) The scenes of a benchmark of native GUI kits (Iced, GPUI, zgui, Rune and others: a
## dashboard of 30 or 3,000 rows and a list of a million), written the kit's way -- a menu bar, a
## switch that shows a chart, the rows in a scroll panel, each lit under the pointer --, driven by
## `tools/bench.py --guibench` through X11's XTest, the frames as the inputs bring them; F12 ends
## each. Each input's time to the screen (`inputToScreenStats`), the memory at the end, the
## processor's share of the time:
##
##   gbhover    the pointer onto one row after another
##   gbchart    the switch clicked: the chart shown and hidden ($RETRO_BENCH_ROWS rows: 30, 3000)
##   gbmenu     the View menu opened by a click and closed by Esc
##   gbscroll   a list of 1,000,000 rows (`grid`) scrolled by the wheel 60 times a second
##
## (0.99.4) GPUI Fast's `gpui_perf` showcase's scenes, written the kit's way (32 pixels a frame, as
## its runs scroll):
##
##   sidebar    a sidebar of 243 pages beside a page of components, the sidebar scrolled
##   table      a data table of 5,000 rows and 8 columns, scrolled
##   messages   a list of 5,000 messages (a name, a time, a line or three), scrolled
##   quotes     a trading workspace's watchlist of 60 symbols, a stream of quotes changing a
##              tenth of them every frame
##
## Every scene also counts what a frame allocates (`allocsPerFrame`: the last 120 frames, after
## the first 480 warmed the caches up; built with -d:nimAllocStats, else 0), and says what drew it
## (`renderer`: "CPU", or `gpuDescription`'s -- RETRO_GPU=1 RETRO_GPU_API=vulkan asks for one, 0.99.5);
## `medianMs` and `p99Ms` are the time between frames, the median and the 99th percentile.
##
## RETRO_BENCH_HZ=144 (0.99.63): the frames asked for that often, not 60 times a second; 0: each at once after
## the last. With the profiler on, `frameWork`: what the drawing thread itself ran in each frame, milliseconds --
## the median, the 95th and the 99th in a hundred, the longest, and how many took more than such a frame has
## (`tools/bench.py --scroll`).
##
## RETRO_BENCH_SOAK=SECONDS (0.99.26): the scene run that long instead of 600 frames, the memory
## (resident) read every 5 seconds -- `soakKb` --, and how fast its floor rose after the first
## third of the time (`growthKbPerMinute`: the least of the middle third against the least of the
## last -- what comes and goes again swings above it): a scene's floor that keeps rising is a leak. `tools/scenesoak.py` runs some of them so and holds them to a limit.
## (0.99.31) The floor and the ceiling both: a leak lifts both, a swing one of them -- the feed on
## Vulkan moved between three levels 7 MB apart, its lowest seen once in the middle third, and
## its floor "rose" 7 MB a minute, its ceiling 0.1.
##
## RETRO_BENCH_PROFILE=1: the frame profiler (`retroui/frameprof`) on for the scene, its spans
## and counters over the last frames added to the numbers ("profile": each span's average and
## longest ms, each counter's average and most) -- where a frame's time goes; drawn by the GPU,
## also what it was given a frame (`drawCalls`, `vertices`, `pixelsSent`: glyphs' and pictures').
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times, monotimes, algorithm, json, sequtils, math]
import retroui
import retroui/[frameprof, motion, feed, game, lottie, memwatch]

const AllScenes = ["rest", "list", "dashboard", "document", "type", "feed", "gallery", "bunnymark",
                   "springs", "spinner", "memo", "sidebar", "table", "messages", "quotes", "phone",
                   "lottie", "turned", "shapes", "glass", "paths", "long", "flick"]
let hz = parseInt(getEnv("RETRO_BENCH_HZ", "60"))
let frameMs = (if hz == 60: 16 elif hz <= 0: 0 else: 1000 div hz)
var works = newSeqOfCap[float32](700)      # (each frame's own work, the profiler's word)
var worst: FrameProfile                    # (... the one that took the most of it)
let wanted = getEnv("RETRO_BENCH", when defined(android) or defined(wasm): "all" else: "rest")
  ## (an app on a phone or in a page has no environment of its own to be given: every scene, one
  ## after another, in one run)
var queue = if wanted == "all": @AllScenes else: @[wanted]
var scene = queue[0]
const LottieDoc = """
{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"layers":[
 {"ty":4,"ind":1,"ip":0,"op":60,"st":0,"sr":1,
  "ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"o":{"a":0,"k":100},
        "r":{"a":1,"k":[{"t":0,"s":[0],"o":{"x":0,"y":0},"i":{"x":1,"y":1}},{"t":60,"s":[360]}]}},
  "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[44,44]},"r":{"a":0,"k":6}},
            {"ty":"fl","c":{"a":0,"k":[0.2,0.5,0.9,1]},"o":{"a":0,"k":80}}]},
 {"ty":4,"ind":2,"ip":0,"op":60,"st":0,"sr":1,
  "ks":{"p":{"a":1,"k":[{"t":0,"s":[10,80],"o":{"x":0.4,"y":0},"i":{"x":0.6,"y":1}},{"t":30,"s":[90,80]},{"t":60,"s":[10,80]}]},
        "a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
  "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[18,18]}},
            {"ty":"fl","c":{"a":0,"k":[0.95,0.4,0.2,1]},"o":{"a":0,"k":100}}]},
 {"ty":4,"ind":3,"ip":0,"op":60,"st":0,"sr":1,
  "ks":{"p":{"a":0,"k":[50,50]},"a":{"a":0,"k":[0,0]},"r":{"a":0,"k":0},"o":{"a":0,"k":100},
        "s":{"a":1,"k":[{"t":0,"s":[60,60],"o":{"x":0,"y":0},"i":{"x":1,"y":1}},{"t":30,"s":[110,110]},{"t":60,"s":[60,60]}]}},
  "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[70,70]}},
            {"ty":"st","c":{"a":0,"k":[0.1,0.7,0.4,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":4},"lc":2,"lj":2}]},
 {"ty":4,"ind":4,"ip":0,"op":60,"st":0,"sr":1,
  "ks":{"p":{"a":0,"k":[50,12]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
  "shapes":[{"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[80,10]},"r":{"a":0,"k":5}},
            {"ty":"gf","o":{"a":0,"k":100},"r":1,"t":1,"s":{"a":0,"k":[-40,0]},"e":{"a":0,"k":[40,0]},
             "g":{"p":2,"k":{"a":0,"k":[0,1,0.8,0,1,0.3,0,0.9]}}}]}]}
"""
var lottieAnim: Lottie
let restMs = parseInt(getEnv("RETRO_BENCH_REST", "5000"))
  ## (how long a scene waits at rest before it starts: 5 s, the "rest" scene's measure)

when defined(windows):
  type ProcMem {.importc: "PROCESS_MEMORY_COUNTERS", header: "<psapi.h>".} = object
    cb: int32
    PageFaultCount: int32
    PeakWorkingSetSize, WorkingSetSize: csize_t
  proc getProcessMemoryInfo(p: pointer; m: ptr ProcMem; cb: int32): int32
    {.importc: "K32GetProcessMemoryInfo", header: "<psapi.h>", stdcall.}
  proc getCurrentProcess(): pointer {.importc: "GetCurrentProcess", header: "<windows.h>", stdcall.}
  type FileTime {.importc: "FILETIME", header: "<windows.h>".} = object
    dwLowDateTime, dwHighDateTime: uint32
  proc getProcessTimes(p: pointer; a, b, k, u: ptr FileTime): int32
    {.importc: "GetProcessTimes", header: "<windows.h>", stdcall.}
elif defined(macosx):
  {.emit: """/*INCLUDESECTION*/
#include <mach/mach.h>
static long long retroBenchRss(void) {
  struct mach_task_basic_info i; mach_msg_type_number_t n = MACH_TASK_BASIC_INFO_COUNT;
  if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&i, &n) != KERN_SUCCESS) return -1;
  return (long long)i.resident_size;
}
static long long retroBenchPeak(void) {
  struct mach_task_basic_info i; mach_msg_type_number_t n = MACH_TASK_BASIC_INFO_COUNT;
  if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&i, &n) != KERN_SUCCESS) return -1;
  return (long long)i.resident_size_max;
}
""".}
  proc retroBenchRss(): clonglong {.importc, nodecl.}
  proc retroBenchPeak(): clonglong {.importc, nodecl.}

proc memKb(field: string): int =
  ## (the process's memory in KB, resident now ("VmRSS") or at its most ("VmHWM"): /proc on
  ## Linux and Android, the working set on Windows, the task's on macOS; -1 elsewhere)
  when defined(windows):
    var m = ProcMem(cb: int32(sizeof(ProcMem)))
    if getProcessMemoryInfo(getCurrentProcess(), addr m, m.cb) == 0: return -1
    int(if field == "VmHWM": m.PeakWorkingSetSize else: m.WorkingSetSize) div 1024
  elif defined(macosx):
    int(if field == "VmHWM": retroBenchPeak() else: retroBenchRss()) div 1024
  else:
    try:
      for line in lines("/proc/self/status"):
        if line.startsWith(field & ":"):
          return parseInt(line.splitWhitespace()[1])
    except CatchableError: discard
    -1

proc cpuSeconds(): float =
  ## (the process's processor time, all its threads)
  when defined(windows):
    var c, e, k, u: FileTime
    discard getProcessTimes(getCurrentProcess(), addr c, addr e, addr k, addr u)
    proc secs(t: FileTime): float = float(uint64(t.dwHighDateTime) shl 32 or uint64(t.dwLowDateTime)) / 1e7
    secs(k) + secs(u)
  else: cpuTime()

var
  phase = 0                      # 0 starting, 1 at rest, 2 the scene, 3 done
  restFrom: MonoTime
  restCpu0: float
  sceneCpu0: float
  frameStarts = newSeqOfCap[MonoTime](700)   # (room for a scene's frames: none made while counted)
  soakSecs = parseInt(getEnv("RETRO_BENCH_SOAK", "0"))
  soakFrom: MonoTime
  soakNextMs = 0'i64
  soakKb = newSeqOfCap[int](800)              # (0.99.26: a sample every 5 s, an hour's room)
  res = %*{"scene": scene}
  count = 0
  gridSel = 0
  gridId: Id
  cols = @[Column(title: "Time", width: 110), Column(title: "Level", width: 70),
           Column(title: "Message", width: 400)]
  words: seq[string]

const GbScenes = ["gbhover", "gbchart", "gbmenu", "gbscroll"]
var
  gbRows = parseInt(getEnv("RETRO_BENCH_ROWS", "30"))
  gbChart = true
  gbRowR: seq[Rect]                      # (the rows' places this frame, to say where they are)
  gbToggleR, gbMenuR: Rect
  gbSeries = @[newSeq[float](), newSeq[float]()]
  gbWall0: MonoTime
  gbGridSel = 0
for i in 0 ..< 120:
  gbSeries[0].add 50 + 30 * sin(float(i) / 9)
  gbSeries[1].add 40 + 20 * cos(float(i) / 13)

proc gbCell(row, col: int; into: var string) =
  case col
  of 0:
    into.add "Row "
    into.addInt row
  of 1: into.addInt(row * 7919 mod 100_000)
  else: into.add(if row mod 3 == 0: "Pending" else: "Done")

var phoneTab, phoneLevel = 0
var phoneOn = false
var tableId: Id
var tableSel = 0
var sideScroll = 0
var talk: Feed
var quotes: seq[(float, float)]          # (each symbol's price and change)
const TableCols = ["Symbol", "Name", "Price", "Change", "Volume", "High", "Low", "Market"]
var tableCols = TableCols.mapIt(Column(title: it, width: 96))

# (feed, gallery: photos as big as a phone's camera's, drawn far smaller; bunnymark: a small
# picture with a soft edge, many times)
var photos: seq[Bitmap]
var bunny: Bitmap
type Bunny = object
  x, y, vx, vy: float
var bunnies: seq[Bunny]
var bunnySprites: seq[Sprite]
var bunnySheet: Sheet
var turnedSprites: seq[Sprite]
var turnedSheet: Sheet
var news: Feed
var longNames: seq[(string, string)]    # (`long`'s numbers and amounts)
var allocs0: AllocStats
const Names = ["Amal", "Badr", "Huda", "Khalid", "Maryam", "Nasser", "Salma", "Yusuf"]
const Texts = ["A short note on the day.",
  "The sea was calm this morning and the boats went out early; by noon the market was full " &
    "of fish and the smell of coffee from the shops along the corniche.",
  "Three photos from the trip, and a video of the waves.",
  "Work went late again, but the new build is out and the numbers look good: faster on every " &
    "phone we tried, and lighter on the battery too. More next week."]

proc makePhoto(seed: int): Bitmap =
  result = newBitmap(1600, 1200)
  for y in 0 ..< 1200:
    for x in 0 ..< 1600:
      let r = uint32((x * 255 div 1600 + seed * 40) and 255)
      let g = uint32((y * 255 div 1200 + seed * 70) and 255)
      let b = uint32(((x xor y) shr 3 + seed * 20) and 255)
      result.px[y * 1600 + x] = 0xFF000000'u32 or (r shl 16) or (g shl 8) or b
  result.opaque = true
  changed(result)

proc setUp() =
  if scene == "drag": setTouchScreen(true)     # (a finger: a drag scrolls the list)
  if scene == "phone":          # (last of all: the looks after it would be its own)
    uiLook = lookGloss
    ui.theme = GlossLight
  if scene in ["feed", "gallery"] and photos.len == 0:
    for i in 0 ..< 4: photos.add makePhoto(i)
  if scene in ["bunnymark", "turned"] and bunny == nil:
    bunny = newBitmap(26, 37)
    for y in 0 ..< 37:
      for x in 0 ..< 26:
        let d = abs(x - 13) + abs(y - 18)
        let a = uint32(clamp(255 - d * 9, 0, 255))
        bunny.px[y * 26 + x] = (a shl 24) or 0x00F0E0D0'u32
    changed(bunny)
    var s = 1'u32
    proc rnd(): float =
      s = s * 1664525'u32 + 1013904223'u32
      float(s shr 8) / float(1 shl 24)
    for i in 0 ..< 10_000:
      bunnies.add Bunny(x: rnd() * 700, y: rnd() * 500, vx: rnd() * 8 - 4, vy: rnd() * 4 - 2)
    bunnySprites.setLen(bunnies.len)
    bunnySheet = spriteSheet(bunny)
    turnedSheet = spriteSheet(bunny, smooth = true)
    turnedSprites.setLen(2000)

var figure: string

# (0.99.63: `flick`'s posts: their photos made as they come, kept a while as an app keeps them)
var flickFeed: Feed
var flickSpeed = 0.0
var flickLeft = 0.0
var flickPhotos: array[48, tuple[post: int; pic: Bitmap]]
const FlickWords = ["sea", "morning", "market", "boats", "quiet", "harbour", "coffee", "early", "numbers", "faster",
                    "البحر", "الصباح", "السوق", "القوارب", "قهوة", "مبكرا", "ميناء", "هادئ", "أرقام", "أسرع"]

proc flickPhoto(i: int): Bitmap =
  let k = addr flickPhotos[i mod flickPhotos.len]
  if k.pic == nil or k.post != i:
    k.post = i
    k.pic = newBitmap(360, 200)
    for y in 0 ..< 200:
      for x in 0 ..< 360:
        k.pic.px[y * 360 + x] = 0xFF000000'u32 or uint32((x + i * 31) and 255) shl 16 or uint32((y * 2 + i * 17) and 255) shl 8 or
                                uint32((x xor y) and 255)
    k.pic.opaque = true
    changed(k.pic)
  k.pic

proc flickCard(i, w: int) =
  ## (a card of `flick`)
  withId(i):
    let tall = if i mod 2 == 0: dp(188) else: dp(104)
    let r = place(w, tall)
    softRoundRect(rect(r.x + dp(8), r.y + dp(6), r.w - dp(16), r.h - dp(10)), 14, 10, color(0, 0, 0, 60))
    roundRect(rect(r.x + dp(8), r.y + dp(6), r.w - dp(16), r.h - dp(12)), 14, color(255, 255, 255))
    roundRect(rect(r.x + dp(18), r.y + dp(16), dp(36), dp(36)), 18, color(uint8(60 + i * 40 mod 160), 0x66, 0xF1))
    text(r.x + dp(28), r.y + dp(26), nfBell, color(255, 255, 255))
    figure.setLen(0)
    figure.add Names[i mod Names.len]
    figure.add " "
    figure.addInt i * 7919 mod 100_000
    text(r.x + dp(64), r.y + dp(16), figure, color(20, 24, 32), true)
    for line in 0 .. 1:
      figure.setLen(0)
      let first = (i + line) mod 2 * 10
      for k in 0 ..< 7:
        if k > 0: figure.add ' '
        figure.add FlickWords[first + (i * (k + 3) + line * 5 + k) mod 10]
      figure.add ' '
      figure.addInt i * 104729 mod 1_000_000
      text(r.x + dp(64), r.y + dp(36 + line * 18), figure, color(90, 96, 110))
    for k in 0 .. 2:
      let pill = rect(r.x + dp(64 + k * 76), r.y + dp(74), dp(68), dp(20))
      roundRect(pill, 10, color(0xE0, 0xF2, 0xFE))
      figure.setLen(0)
      figure.addInt i * (k + 3) mod 9973
      text(pill.x + dp(20), pill.y + dp(3), figure, color(3, 105, 161))
    if i mod 2 == 0:
      drawBitmap(rect(r.x + r.w - dp(190), r.y + dp(16), dp(172), dp(96)), flickPhoto(i), 10)

proc flickStep(): int =
  ## (how many pixels lower this frame: a flick each second and a quarter, slowing as a page does)
  let dt = (if frameMs > 0: float(frameMs) else: 1000 / 144) / 1000
  if flickSpeed < 120: flickSpeed = 9000
  flickLeft += flickSpeed * dt
  flickSpeed *= exp(-dt * 3.4)
  result = int(flickLeft)
  flickLeft -= float(result)

proc add2(s: var string; n: int) =
  if n < 10: s.add '0'
  s.addInt n

template numbered(what: string; i: int): string =
  figure.setLen(0)
  figure.add what
  figure.addInt i
  figure

template written(body: untyped): string =
  # (0.99.22: a text of several parts written in the kept buffer -- `figure.add`... --, as GPUI
  # Fast's scenes and the feed now write theirs: what is counted is the kit's)
  figure.setLen(0)
  body
  figure

proc post(i: int; w: int) =
  ## (one post of the feed)
  withId(i):
    row:
      avatar(Names[i mod Names.len], size = dp(36))
      label written((figure.add Names[i mod Names.len]; figure.add " · "; figure.addInt(i mod 59 + 1);
                    figure.add 'm')), bold = true
    paragraph(Texts[(i * 7) mod Texts.len], w = w)
    if i mod 3 == 0:
      drawBitmap(place(0, w * 9 div 16, fill = true), photos[i mod photos.len])
    elif i mod 10 == 5:
      let r = place(0, w * 9 div 16, fill = true)
      fill(r, color(20, 20, 24))
      text(r.x + r.w div 2 - dp(6), r.y + r.h div 2 - FontH div 2, "▶", color(240, 240, 240))
    space()

const SceneFrames = 600

# (0.99.5: each scene's text made in a buffer kept from frame to frame -- `addInt`, a grid's
# `cell(row, col, into)`, `withId` for a spring in a loop --, as an app that allocates nothing a
# frame writes it: what is counted is the kit's)
proc quoteCell(row, col: int; into: var string) =
  case col
  of 0: (into.add "SYM"; into.addInt row)
  of 1: (into.add Names[row mod Names.len]; into.add " Holdings")
  of 2: into.addNumber(float(row mod 997) + 0.25, 2, thousands = false)
  of 3:
    into.add(if row mod 3 == 0: "-" else: "+")
    into.addNumber(float(row mod 13) / 10, 2, thousands = false)
    into.add '%'
  of 4: into.addInt(row * 37 mod 100_000)
  of 5: into.addNumber(float(row mod 997) + 1.5, 2, thousands = false)
  of 6: into.addNumber(float(row mod 997) - 1.5, 2, thousands = false)
  else: into.add(if row mod 2 == 0: "NASDAQ" else: "NYSE")

proc logCell(row, col: int; into: var string) =
  case col
  of 0:
    into.add "12:"
    into.add2 row div 60 mod 60
    into.add ':'
    into.add2 row mod 60
  of 1: into.add(if row mod 7 == 0: "WARN" else: "INFO")
  else:
    into.add "Request "
    into.addInt row
    into.add " served in "
    into.addInt row mod 97
    into.add " ms"

for i in 0 ..< 40:
  var p = "Paragraph " & $(i + 1) & ". "
  while p.len < 500:
    p.add "The quick brown fox jumps over the lazy dog while the slow green turtle "
  words.add p

proc finish() =
  if phase == 3: return
  phase = 3
  var gaps: seq[float]
  for i in 1 ..< frameStarts.len:
    gaps.add (frameStarts[i] - frameStarts[i - 1]).inNanoseconds.float / 1e6
  gaps.sort()
  if gaps.len > 0:
    res["medianMs"] = %gaps[gaps.len div 2]
    res["p99Ms"] = %gaps[min(gaps.high, int(gaps.len.float * 0.99))]
    let span = (frameStarts[^1] - frameStarts[0]).inNanoseconds.float / 1e9
    res["fps"] = %(gaps.len.float / max(1e-9, span))
  if works.len > 0:
    works.sort()
    template at(p: float): float = float(works[min(works.high, int(float(works.len) * p))])
    let most = (if hz <= 0: 1000 / 144 else: 1000 / float(hz))
    var over = 0
    for w in works: (if float(w) > most: inc over)
    var spans = newJArray()
    for s in worst.spans:
      if s.dur > 200: spans.add %(s.name & " " & formatFloat(s.dur / 1000, ffDecimal, 2))
    res["worstFrame"] = spans
    res["frameWork"] = %*{"median": at(0.5), "p95": at(0.95), "p99": at(0.99), "most": float(works[^1]), "over": over, "frames": works.len}
  res["peakKb"] = %memKb(if wanted == "all": "VmRSS" else: "VmHWM")   # (all: the process's most is the earlier scenes' too)
  if profOn:
    let s = summary(lastFrames())
    var spans = newJObject()
    for sp in s.spans: spans[sp.name] = %*{"avgMs": sp.avgMs, "maxMs": sp.maxMs, "frames": sp.frames}
    var counts = newJObject()
    for c in s.counters: counts[c.name] = %*{"avg": c.avg, "most": c.most}
    res["profile"] = %*{"spans": spans, "counters": counts}
    # (0.99.5: what the GPU was given a frame -- its draws, the vertices, the pixels sent to it --,
    # the counters' averages)
    proc avgOf(name: string): float =
      for c in s.counters:
        if c.name == name: return c.avg
    if drawnWithGpu():
      res["drawCalls"] = %avgOf("GPU draw calls")
      res["vertices"] = %avgOf("GPU vertices")
      res["pixelsSent"] = %(avgOf("GPU atlas pixels sent") + avgOf("GPU picture pixels sent"))
  res["renderer"] = %(if drawnWithGpu(): gpuDescription() else: "CPU")
  let line = $res
  let f = getEnv("RETRO_BENCH_OUT")
  if f.len > 0:
    let h = open(f, fmAppend)
    h.writeLine line
    h.close()
  else: echo line
  if queue.len <= 1:
    echo "bench: done"            # (benchdevice.py waits for it in a phone's log, a page's console)
    stdout.flushFile()            # (0.99.31: in the pipe before the end, whatever the end does)
    quit 0
  # (all: the next scene, in the same window)
  queue.delete(0)
  scene = queue[0]
  res = %*{"scene": scene}
  frameStarts.setLen(0)
  if profOn: stopTrace()
  phase = 1
  restFrom = getMonoTime()
  restCpu0 = cpuSeconds()
  setUp()
  wakeIn(16)

app "Bench", 800, 600:
  inc count
  if count == 1: setUp()
  case phase
  of 0:
    wakeIn(16)                   # (until the first frame is on the screen)
    if framesShown() > 0 and count > 2:
      phase = 1
      res["startupMs"] = %firstFrameMs()
      restFrom = getMonoTime()
      restCpu0 = cpuSeconds()
      wakeIn(restMs)
  of 1:
    let rested = (getMonoTime() - restFrom).inMilliseconds
    if rested < restMs: wakeIn(int(restMs - rested))
    else:
      res["restKb"] = %memKb("VmRSS")
      if getEnv("RETRO_BENCH_FACTS") == "1":
        # (0.99.30: what the memory at rest is, the kit's and the driver's -- `memoryFacts`)
        for (k, v) in memoryFacts(): stderr.writeLine "bench: ", k, ": ", v
      res["restCpuPct"] = %((cpuSeconds() - restCpu0) / max(0.001, rested.float / 1000) * 100)
      if scene == "rest": finish()
      phase = 2
      if getEnv("RETRO_BENCH_PROFILE") == "1":
        startTrace()
        works.setLen(0)
        frameWatchers = @[proc (f: FrameProfile) {.nimcall.} =
          if phase == 2 and frameStarts.len > 2 and works.len < SceneFrames:
            let ran = if f.ranMs >= 0: f.ranMs else: f.workMs
            works.add float32(ran)
            if ran > max(worst.ranMs, worst.workMs * float(ord(worst.ranMs < 0))): worst = f]
      sceneCpu0 = cpuSeconds()
      wakeIn(16)
  of 2:
    if scene in GbScenes:
      # (0.99.44: the frames as the inputs bring them; where to click said once the scene is drawn,
      # F12 ends it)
      if frameStarts.len == 1:
        var where = "bench: " & scene & " ready"
        if scene == "gbhover":
          for r in gbRowR: where.add " " & $(r.x + r.w div 2) & "," & $(r.y + r.h div 2)
        elif scene == "gbchart": where.add " " & $(gbToggleR.x + gbToggleR.w div 2) & "," & $(gbToggleR.y + gbToggleR.h div 2)
        elif scene == "gbmenu": where.add " " & $(gbMenuR.x + gbMenuR.w div 2) & "," & $(gbMenuR.y + gbMenuR.h div 2)
        else: where.add " 400,300"
        echo where
        stdout.flushFile()
        sceneCpu0 = cpuSeconds()
        gbWall0 = getMonoTime()
      if frameStarts.len < 2: wakeIn(16)
      frameStarts.add getMonoTime()
      if ui.key == KeyF12:
        let st = inputToScreenStats()
        res["inputs"] = %st.n
        res["fromSystem"] = %st.fromSystem
        res["inputMedianMs"] = %st.median
        res["inputP95Ms"] = %st.p95
        res["inputMostMs"] = %st.most
        let wall = max(0.001, (getMonoTime() - gbWall0).inMicroseconds.float / 1e6)
        res["cpuPct"] = %((cpuSeconds() - sceneCpu0) / wall * 100)
        res["endKb"] = %memKb("VmRSS")
        res["rows"] = %(if scene == "gbscroll": 1_000_000 else: gbRows)
        res["frames"] = %frameStarts.len
        finish()
    elif scene == "drag":
      # (0.99.25: the frames as the moves bring them -- none asked for; tools/bench.py told to start)
      if frameStarts.len == 0:
        echo "bench: drag ready"
        stdout.flushFile()
        sceneCpu0 = cpuSeconds()
      frameStarts.add getMonoTime()
      if ui.released and frameStarts.len > 30:
        let st = inputToScreenStats()
        res["inputs"] = %st.n
        res["fromSystem"] = %st.fromSystem
        res["inputMedianMs"] = %st.median
        res["inputP95Ms"] = %st.p95
        res["inputMostMs"] = %st.most
        # (0.99.28: each frame's newest input too -- what a frame begun late shows sooner -- and the
        # frames begun late)
        let nw = newestInputStats()
        res["newestMedianMs"] = %nw.median
        res["newestP95Ms"] = %nw.p95
        res["lateHeld"] = %lateHeld
        res["lateMissed"] = %lateMissed
        res["cpuMsPerFrame"] = %((cpuSeconds() - sceneCpu0) * 1000 / float(frameStarts.len))
        res["frames"] = %frameStarts.len
        finish()
    elif soakSecs > 0:
      # (0.99.26: the scene run for a while, its memory read every 5 s -- the frames' starts kept
      # as a ring, so the scenes that change with their count go on changing)
      let at = getMonoTime()
      if soakFrom == MonoTime():
        soakFrom = at
        soakNextMs = 0
      if frameStarts.len >= SceneFrames: frameStarts.setLen(0)
      frameStarts.add at
      let el = (at - soakFrom).inMilliseconds
      if el >= soakNextMs:
        soakKb.add memKb("VmRSS")
        soakNextMs += 5000
      if el >= int64(soakSecs) * 1000:
        # (how fast its floor rose: the least of the middle third against the least of the last,
        # KB a minute -- what a scene takes and lets go of again, pictures coming and going, swings
        # above it; a leak lifts it)
        let a = soakKb.len div 3
        let b = soakKb.len * 2 div 3
        var growth = 0.0
        if soakKb.len >= 6 and b > a:
          let lowA = min(soakKb[a ..< b])
          let lowB = min(soakKb[b .. ^1])
          let minutes = float((soakKb.len - b + b - a) div 2) * 5 / 60
          # (0.99.31: and its ceiling -- a leak lifts both, what swings between levels one)
          let rise = min(lowB - lowA, max(soakKb[b .. ^1]) - max(soakKb[a ..< b]))
          growth = float(rise) / max(minutes, 1e-3)
        res["soakKb"] = %soakKb
        res["growthKbPerMinute"] = %growth
        res["soakSeconds"] = %soakSecs
        finish()
      wakeIn(16)
    else:
      frameStarts.add getMonoTime()
      if frameStarts.len == SceneFrames - 120: allocs0 = getAllocStats()
      if frameStarts.len > SceneFrames:
        let d = getAllocStats() - allocs0     # (first: the numbers' own allocations not counted)
        res["cpuMsPerFrame"] = %((cpuSeconds() - sceneCpu0) * 1000 / SceneFrames.float)
        let ds = $d                    # ("(allocCount: n, deallocCount: m)": its fields are private)
        let a = ds.find("allocCount: ") + 12
        res["allocsPerFrame"] = %(float(parseInt(ds[a ..< ds.find(',', a)])) / 121.0)
        if scene == "bunnymark":
          res["spritesAt60"] = %int(float(bunnies.len) * 16.6 /
                                    max(0.01, (cpuSeconds() - sceneCpu0) * 1000 / SceneFrames.float))
        finish()
      if frameMs > 0: wakeIn(frameMs) else: ui.redraw = true
  else: discard

  let n = frameStarts.len
  case scene
  of "gbhover", "gbchart", "gbmenu":
    # (0.99.44: a dashboard -- a menu bar, a switch that shows a chart, its rows each lit under the
    # pointer -- the way an app writes one: every row in the panel, none left out)
    menubar:
      menu "&File":
        discard menuItem("&New")
        discard menuItem("&Open...")
      menu "&View":
        discard menuItem("&Compact")
        discard menuItem("&Chart", checked = gbChart)
        discard menuItem("&Refresh")
    let bar = ui.lastRect
    let wf = labelWidth("&File", false) + dp(16)
    gbMenuR = rect(bar.x + wf, bar.y, labelWidth("&View", false) + dp(16), min(bar.h, MenuH))
    toggle("Show the chart", gbChart)
    gbToggleR = ui.lastRect
    if gbChart: lineChart(gbSeries, names = ["Sales", "Costs"], h = 150)
    gbRowR.setLen(0)
    scrollPanel(remainingH()):
      for i in 0 ..< gbRows:
        let r = place(0, dp(20), fill = true)
        let hot = mouseIn(r)
        if hot: fill(r, mixColor(ui.theme.window, ui.theme.select, 0.18))
        var s = "Row "
        s.addInt i
        text(r.x + dp(6), r.y + 2, s, ui.theme.text)
        text(r.x + dp(160), r.y + 2, $(i * 7919 mod 100_000), ui.theme.text)
        text(r.x + dp(300), r.y + 2, (if i mod 3 == 0: "Pending" else: "Done"), ui.theme.gray)
        if gbRowR.len < 24 and r.y + r.h < ui.h: gbRowR.add r
  of "gbscroll":
    discard grid(cols, 1_000_000, gbCell, gbGridSel, height = -1)
  of "drag":
    # (0.99.25: the list a finger drags -- the system's moves scroll it)
    discard grid(cols, 100_000, logCell, gridSel, height = -1)
  of "list":
    if phase == 2 and gridId != 0: state(gridId).scrollY += 8
    discard grid(cols, 100_000, logCell, gridSel, height = -1)
    gridId = ui.lastId
  of "dashboard":
    let area = place(0, remainingH(), fill = true)
    let cw = area.w div 30
    let ch = area.h div 20
    for i in 0 ..< 600:
      let r = rect(area.x + (i mod 30) * cw, area.y + (i div 30) * ch, cw - 1, ch - 1)
      let v = (i * 7919 + n * 31) mod 1000
      fill(r, color(uint8(v mod 256), uint8((v * 3) mod 256), uint8(255 - v mod 256)))
      text(r.x + 2, r.y + 2, numbered("", v), ui.theme.text)
  of "document":
    let w = 300 + (n * 7) mod 400
    for p in words: paragraph(p, w = w)
  of "phone":
    # (a phone's settings page in the Gloss look, its rows a pixel lower each frame: every
    # banded bar, glossy tile, switch and slider drawn again)
    discard bottomNav([(nfHome, "Home"), (nfSearch, "Search"), (nfCog, "Settings")], phoneTab)
    discard navBar("Settings", back = "Home", action = "Edit")
    space(n mod 40)
    tableGroup "Network":
      if tableSwitch("Airplane Mode", phoneOn, glyph = nfWifi): discard
      for i in 0 ..< 6:
        discard tableRow(numbered("Row ", i), "Detail", taChevron, glyph = nfCog, count = (if i == 2: "3" else: ""))
    discard slider(phoneLevel, 0, 100)
    tableGroup "More":
      for i in 0 ..< 8:
        discard tableRow(numbered("Item ", i), "", taChevron, subtitle = "A line under it")
    phoneLevel = n mod 100
  of "type":
    let area = place(0, remainingH(), fill = true)
    for i in 0 ..< 24:
      let k = (n + i * 5) mod 192
      let st = TextStyle(size: 0.6 + float32(k mod 48) * 0.1, bold: (k div 48) mod 2 == 1,
                         serif: k div 96 == 1)
      text(area.x + 4, area.y + i * (area.h div 24), "Sphinx of black quartz, judge my vow 0123456789",
           ui.theme.text, st)
  of "feed":
    # (0.97's `feed`: the rows in view and the screen after them run, each kept at its height)
    if phase == 2: scrollBy(news, 8)
    for i in feed(5000, news, rowH = 300): post(i, available())
  of "flick":
    if phase == 2: scrollBy(flickFeed, flickStep())
    for i in feed(50_000, flickFeed, rowH = dp(146)): flickCard(i, available())
  of "gallery":
    let area = place(0, remainingH(), fill = true)
    const cell = 200
    let cols = max(1, area.w div cell)
    let y0 = n * 8
    let first = y0 div cell
    pushClip(area)
    for r in first .. first + area.h div cell + 1:
      for c in 0 ..< cols:
        let i = r * cols + c
        if i >= 10_000: break
        drawBitmap(rect(area.x + c * cell + 2, area.y + r * cell - y0 + 2, cell - 4, (cell - 4) * 3 div 4),
                   photos[i mod photos.len])
    popClip()
  of "bunnymark":
    let area = place(0, remainingH(), fill = true)
    for b in bunnies.mitems:
      if phase == 2:
        b.x += b.vx
        b.y += b.vy
        b.vy += 0.5
        if b.x < 0 or b.x > float(area.w - 26):
          b.vx = -b.vx
          b.x = clamp(b.x, 0, float(area.w - 26))
        if b.y > float(area.h - 37):
          b.vy *= -0.85
          b.y = float(area.h - 37)
        elif b.y < 0:
          b.vy = 0
          b.y = 0
    for i, b in bunnies:
      bunnySprites[i].x = float(area.x) + b.x
      bunnySprites[i].y = float(area.y) + b.y
    drawSprites(bunnySheet, bunnySprites)     # (one batch: retroui/game)
  of "springs":
    let area = place(0, remainingH(), fill = true)
    let lane = max(3, area.h div 100)
    for i in 0 ..< 500:
      let target = if ((n div 60) + i) mod 2 == 0: 0.0 else: float(area.w - 24)
      var x: float
      withId(i): x = sprung(target)
      fill(rect(area.x + int(x), area.y + (i mod 100) * lane, 24, lane - 1),
           color(uint8(i * 37 mod 256), uint8(120 + i mod 100), 200))
  of "shapes":
    # (0.99.11: 60 cards whose corners and shadows change every frame, dials' arcs growing, hands
    # turning -- each by its shader on the GPU, nothing sent to it as they change)
    let area = place(0, remainingH(), fill = true)
    for i in 0 ..< 60:
      let x = area.x + (i mod 10) * (area.w div 10)
      let y = area.y + (i div 10) * (area.h div 6)
      let k = float((n + i * 7) mod 60) / 60
      let r = rect(x + 8, y + 8, area.w div 10 - 16, area.h div 6 - 16)
      softRoundRect(r, 6 + 20 * k, 8 + 12 * k, color(0, 0, 0, 90))
      roundRect(r, 6 + 20 * k, color(uint8(i * 37 mod 256), 140, 220))
      let (cx, cy) = (float(r.x + r.w div 2), float(r.y + r.h div 2))
      arc(cx, cy, float(min(r.w, r.h)) / 2 - 4, -PI / 2, -PI / 2 + 2 * PI * k, 5, color(250, 250, 250))
      thickLine(cx, cy, cx + 20 * cos(k * 2 * PI), cy + 20 * sin(k * 2 * PI), 3, color(20, 20, 20))
  of "paths":
    # (0.99.24: shapes of curves changing every frame -- a Lottie's paths, a chart's area, a blob --
    # no shader of their own: each its coverage made on the CPU, sent to the GPU)
    let area = place(0, remainingH(), fill = true)
    for i in 0 ..< 12:
      let cx = float(area.x + 110 + (i mod 6) * 200)
      let cy = float(area.y + 110 + (i div 6) * 230)
      var pts: array[64, (float, float)]
      for k in 0 ..< 64:
        let t = float(k) / 64 * 2 * PI
        let r = 70 + 18 * sin(3 * t + float(n) * 0.11 + float(i)) + 9 * cos(5 * t - float(n) * 0.07)
        pts[k] = (cx + r * cos(t), cy + r * sin(t))
      polygon(pts, color(uint8(40 + i * 17), 120, 200))
    var area2: array[102, (float, float)]
    for k in 0 ..< 100:
      area2[k] = (float(area.x + 20 + k * 12),
                  float(area.y + area.h - 40) - 60 - 50 * sin(float(k) * 0.2 + float(n) * 0.09))
    area2[100] = (float(area.x + 20 + 99 * 12), float(area.y + area.h - 40))
    area2[101] = (float(area.x + 20), float(area.y + area.h - 40))
    polygon(area2, color(46, 160, 90, 200))
  of "long":
    # (0.99.54: 3,000 rows, every one laid out in each frame though thirty are seen -- a page made with a plain loop)
    if longNames.len == 0:
      for i in 0 ..< 3000: longNames.add ("#" & $(10000 + i), "$" & $(20 + i * 7 mod 900) & ".50")
    if phase == 2: state(peekId(fnv("", static(fnv("scroll-panel"))))).scrollY += 8
    scrollPanel(remainingH()):
      for i in 0 ..< longNames.len:
        let r = place(-1, 44)
        let hit = interact(makeId(fnv(i, 0x6C6Fu32)), r, focusable = false)
        fill(r, if hit.hover: color(0xF5, 0xF5, 0xFF) else: color(255, 255, 255))
        hline(r.x, r.y + r.h - 1, r.w, color(0xEE, 0xEE, 0xEE))
        text(r.x + 16, r.y + 14, longNames[i][0], color(0x77, 0x77, 0x77))
        roundRect(rect(r.x + 136, r.y + 8, 28, 28), 14, color(uint8(60 + i * 40 mod 160), 0x66, 0xF1))
        text(r.x + 174, r.y + 14, Names[i mod Names.len], color(0x11, 0x18, 0x27))
        roundRect(rect(r.x + 396, r.y + 11, textWidth(Names[i mod Names.len]) + 20, 22), 11, color(0xE0, 0xF2, 0xFE))
        roundRect(rect(r.x + 536, r.y + 19, i * 13 mod 160 + 6, 6), 3, color(0x63, 0x66, 0xF1))
        text(r.x + r.w - 16 - textWidth(longNames[i][1]), r.y + 14, longNames[i][1], color(0x11, 0x18, 0x27))
  of "glass":
    # (0.99.11: six panes of the glass material, one growing and shrinking every frame -- the
    # GPU's shader: no picture made for each size)
    let area = place(0, remainingH(), fill = true)
    fill(area, color(30, 34, 44))
    for i in 0 ..< 6:
      let grow = if i == 0: (n mod 60) * 3 else: 0
      glassMaterial(rect(area.x + 20 + (i mod 3) * (area.w div 3), area.y + 20 + (i div 3) * (area.h div 2),
                         area.w div 3 - 40, area.h div 2 - 160 + grow), accent = color(46, 209, 106),
                    show = gsSolid)
  of "turned":
    let area = place(0, remainingH(), fill = true)
    for i in 0 ..< 2000:
      let b = bunnies[i]
      var sp = Sprite(x: float(area.x) + b.x + float((n * 3 + i) mod 40), y: float(area.y) + b.y)
      if i mod 2 == 0: sp.angle = float(n) * 0.02 + float(i)
      else:
        sp.w = 39
        sp.h = 55.5
      turnedSprites[i] = sp
    drawSprites(turnedSheet, turnedSprites)
  of "lottie":
    # (each animation its own frame, a new one every frame: drawn again, not kept)
    if lottieAnim == nil: lottieAnim = loadLottie(LottieDoc)
    let cols = max(1, available() div 204)
    var i = 0
    while i < 12:
      row:
        for c in 0 ..< cols:
          if i < 12:
            lottieAt(Id(9000 + i), lottieAnim, 200, 200, playing = false, still = float((n + i * 7) mod 60))
            inc i
  of "spinner", "memo":
    proc still() =
      for i in 0 ..< 100:
        row:
          label numbered("Setting ", i)
          discard button("Change")
          label "A value that does not change"
    spinner()
    if scene == "memo":
      memo("still", 1):
        still()
    else: still()
  of "sidebar":
    # (GPUI Fast's: 243 pages down the side, a page of components beside them; the side scrolled)
    let area = place(0, remainingH(), fill = true)
    pushFrame(rect(area.x, area.y, 220, 0))
    let was = panelScrollOf("side")
    beginPanel(area.h, "side", scrollBy = (if phase != 2: 0 elif was == sideScroll and was > 0: -was else: 32))
    sideScroll = was                       # (at its end it stays: back to its top then)
    for i in 0 ..< 243:
      label written((figure.add "Page "; figure.addInt(i + 1); figure.add ": ";
                    figure.add Names[i mod Names.len]; figure.add "'s components"))
    endPanel()
    discard popFrame()
    pushFrame(rect(area.x + 230, area.y, area.w - 230, 0))
    label "Buttons", bold = true
    row:
      for k in 0 ..< 4: discard button(numbered("Button ", k))
    var on = true
    discard checkbox("A checkbox", on)
    var v = 40
    discard slider(v, 0, 100)
    for k in 0 ..< 6: paragraph(Texts[k mod Texts.len], w = area.w - 260)
    discard popFrame()
  of "table":
    # (GPUI Fast's: a data table of 5,000 rows, scrolled 32 pixels a frame, back at its end)
    if phase == 2 and tableId != 0:
      state(tableId).scrollY = (state(tableId).scrollY + 32) mod (5000 * ItemH - 400)
    discard grid(tableCols, 5000, quoteCell, tableSel, height = -1)
    tableId = ui.lastId
  of "messages":
    # (GPUI Fast's: a list of 5,000 messages, scrolled 32 pixels a frame)
    if phase == 2: scrollBy(talk, 32)
    for i in feed(5000, talk, rowH = 80):
      withId(i):
        row:
          avatar(Names[i mod Names.len], size = dp(28))
          label Names[i mod Names.len], bold = true
          label written((figure.addInt(i mod 12 + 1); figure.add ':'; figure.add2(i mod 60))),
                color = ui.theme.gray
        paragraph(Texts[(i * 3) mod Texts.len], w = available())
  of "video":
    let src = getEnv("RETRO_BENCH_VIDEO")
    if src.len == 0: label "RETRO_BENCH_VIDEO: a file or an address to play"
    else: videoView(src, autoplay = true, controls = false, key = "bench")
  of "quotes":
    # (GPUI Fast's: a trading workspace's watchlist, a stream of quotes changing a tenth of it
    # every frame)
    if quotes.len == 0:
      for i in 0 ..< 60: quotes.add (100.0 + float(i * 7 mod 300), 0.0)
    if phase == 2:
      for k in 0 ..< 6:
        let i = (n * 13 + k * 7) mod 60
        let d = float((n * 31 + k * 17) mod 21 - 10) / 100
        quotes[i] = (quotes[i][0] + d, d)
    for i in 0 ..< 60:
      row([70, 180, 90, 80]):
        label numbered("SYM", i), bold = true
        label written((figure.add Names[i mod Names.len]; figure.add " Holdings"))
        label written(figure.addNumber(quotes[i][0], 2, thousands = false))
        label written((if quotes[i][1] >= 0: figure.add '+'
                       figure.addNumber(quotes[i][1], 2, thousands = false))),
              color = (if quotes[i][1] >= 0: color(20, 140, 60) else: color(200, 40, 40))
  else:
    label $count, bold = true
    row:
      discard button("One")
      discard button("Two")
      discard button("Three")
