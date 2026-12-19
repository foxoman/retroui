## 0.99.15, from Dial's speed logs on a Maleoon tablet and Now Playing's desktop runs: the kit's own
## calls into the system as spans (in a frame or between frames), frames a timer drew counted
## "animating", a sheet's scrim, how much a glass pane shows, why the wallpaper is nil, a floating
## window's close box that hides it, the memory's counts; on the GPU (EGL, or the backend
## RETRO_TEST_GPU_API names; skipped where there is none): an atlas's next size made between
## frames, a page's glyphs sent ahead, a nine-patch one draw.

import std/[os, strutils]
import retroui/uirelays/[eglload, screen]
import retroui
import std/atomics
import retroui/[offframe, frameprof, memwatch, floating, wallpaper, ninepatch, picture, jobs, queries, speedlog]
import harness

putEnv("RETRO_GPU", "1")

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc spansNamed(prefix: string): seq[ProfSpan] =
  for f in lastFrames():
    for s in f.spans:
      if s.name.startsWith(prefix): result.add s

fakeDriver()
var drawn = 0
view = proc () =
  inc drawn
  label "0.99.15"
startApp("v0.99.15", W, H)
setGpuMode(gmCpu)
run(2)

# ---- the kit's calls into the system: spans, in a frame or between frames ----------------------------

startTrace()
run(1)
offFrame("system: a call of the test's", proc () {.gcsafe.} = sleep(12))
check offFrameWait(2000), "a call into the system on the kit's thread, between frames"
run(1)
let sys = spansNamed("system: a call")
check sys.len == 1 and sys[0].dur >= 10_000 and sys[0].at < 0,
      "...a span of the next frame's, before it (" & $sys & ")"
view = proc () =
  profiledCall("dial", proc () = label "a dial")
run(1)
check spansNamed("dial").len >= 1, "profiledCall: a span in one line"
stopTrace()

# ---- frames a timer drew: "animating", not "at rest" -------------------------------------------------

var ticking = true
view = proc () =
  label "tick"
  if ticking: wakeIn(16)
startFrameReport()
run(1)
for i in 0 ..< 6: run(1)
ticking = false
run(1)
invalidate()
run(1)
stopFrameReport()
let pg = frameReport()[0]
check pg.counts[fdAnimating].frames >= 5, "frames the clock asked for counted animating (" &
      $pg.counts[fdAnimating].frames & ")"
check pg.counts[fdRest].frames >= 1 and pg.counts[fdRest].frames <= 4,
      "...at rest only those input or the app asked for (" & $pg.counts[fdRest].frames & ")"
let txt = frameReportText()
check "animating" in txt and "waited for the screen" in txt, "as text: animating, the wait named\n" & txt

# ---- frames per input, in the report ----------------------------------------------------------------

view = proc () =
  label "input"
  discard button("OK")
startFrameReport()
run(2)
click(rect(0, 0, 200, 60), dx = 30, dy = 40)
run(2)
stopFrameReport()
let inp = frameReport()[0]
check inp.inputs >= 2 and inp.secondPasses >= 1, "a press and a release counted with the frames run " &
      "again for them (" & $inp.inputs & " took input, " & $inp.secondPasses & " ran again)"
check "frames an input" in frameReportText(), "...as text"

# ---- jobs of a key: the one before cancelled; debounced; a query's group --------------------------------

var ran: Atomic[int]
proc slow(n: int): int =
  ran.atomicInc
  sleep(30)
  n
let first = job(proc (c: JobCtl): int =
  for i in 0 ..< 50:
    if c.cancelled: return -1
    sleep(5)
  1, key = "search")
let second = job(proc (): int = 2, key = "search")
for i in 0 ..< 100:
  if first.ended and second.ended: break
  sleep(10)
  run(1)
check first.state == jsCancelled and second.done and second.value == 2,
      "job(key): the one before of the same key cancelled (" & $first.state & ")"
ran.store(0)
var typed: seq[Job[int]]
proc ask(n: int) = typed.add job(proc (): int = slow(n), key = "typing", debounce = 60)
for n in 1 .. 4:
  ask(n)
  sleep(10)
for i in 0 ..< 100:
  if typed[^1].ended: break
  sleep(10)
  run(1)
run(2)
check ran.load == 1 and typed[^1].done and typed[^1].value == 4,
      "debounce: four asked 10 ms apart, one ran -- the last (" & $ran.load & " ran)"
ran.store(0)
proc look(words: string): Query[int] =
  query("find:" & words, proc (): int = slow(words.len), group = "find")
discard look("a")
discard look("ab")
var q = look("abc")
for i in 0 ..< 100:
  q = look("abc")
  if q.ready: break
  sleep(10)
  run(1)
check q.ready and q.value == 3, "query(group): the last key's value"
# (0.99.38: three at most -- each key's load once. On a machine busy with other tests "a" and "ab"
# both start before "abc" is asked, the nightly's flaky run: started then stopped, never again)
check ran.load <= 3, "...the loads of the keys before it stopped, not tried again (" & $ran.load & " ran)"

# ---- the speed log: one text to send ----------------------------------------------------------------

profPage = "Dial"
view = proc () =
  fill(rect(0, 0, W, H), color(250, 250, 250))
  label "dial"
startSpeedLog()
check speedLogRecording(), "the speed log records"
run(3)
down(100, 200)
run(1)
for i in 1 .. 6:
  move(100 + i * 20, 200)
  run(1)
up(220, 200)
run(1)
down(300, 300)
run(1)
up(300, 300)
run(1)
offFrame("system: notify", proc () {.gcsafe.} = sleep(5))
discard offFrameWait(2000)
run(2)
stopSpeedLog()
let log = speedLogText()
check "SPEED LOG" in log and ("Retro Nim UI " & RetroVersion) in log and "MEMORY (resident, MB): at launch" in log,
      "the log: the kit, the device, the memory"
check "TOUCHES: 1 taps, 1 drags" in log and "drag at " in log and "longest gap" in log,
      "...each touch, a tap or a drag, its frames and gaps"
check "system: notify: 1 (" in log and " a second; 1 off the frame, 0 in a frame)" in log, "...the kit's calls into the system"
check "page Dial" in log and "FINDINGS:" in log and "Dial: GOOD" in log and "THE FRAME REPORT:" in log,
      "...each page's work and the findings in plain words"
profPage = ""

# ---- a sheet of your own: the scrim dims, a tap beside it closes it, Esc too -----------------------------

var sheetOpen = true
var closedBy = 0
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  let (r, t) = sheetCard(sheetOpen, 200)
  if t > 0:
    pushLayer(LayerDialog)
    if sheetScrim(t, r):
      sheetOpen = false
      inc closedBy
    sheetFace(r)
    popLayer()
run(30)
check px(20, 40) != 0xFFFFFF'u32 and px(20, 40) shr 16 < 200, "the page behind an open sheet dimmed"
down(20, 40)
run(1)
up(20, 40)
run(1)
check not sheetOpen and closedBy == 1, "a tap beside the sheet closes it"
run(30)
check px(20, 40) == 0xFFFFFF'u32, "...the page as it was once it is down"
sheetOpen = true
run(30)
key(KeyEsc)
run(1)
check not sheetOpen and closedBy == 2, "Esc closes it"

# ---- how much a glass pane shows, per call ----------------------------------------------------------

proc pane(shows: float) =
  fill(rect(0, 0, W, H), color(200, 40, 40))
  glassMaterial(rect(100, 100, 200, 120), show = gsTint, shows = shows)
var seen = -1.0
view = proc () = pane(seen)
proc grab(): seq[uint32] =
  invalidate()
  run(1)
  result = pixels
seen = 0.3
let given = grab()
let keptDark = glassRecipeDark.clearShows
let keptLight = glassRecipeLight.clearShows
glassRecipeDark.clearShows = 0.3
glassRecipeLight.clearShows = 0.3
seen = -1
let byRecipe = grab()
glassRecipeDark.clearShows = keptDark
glassRecipeLight.clearShows = keptLight
check given == byRecipe, "glassMaterial(shows = 0.3): as the recipe's clearShows set to 0.3 around it"
seen = 0.9
let clearer = grab()
check clearer[160 * W + 200] != given[160 * W + 200] and
      (clearer[160 * W + 200] shr 8 and 0xFF) < (given[160 * W + 200] shr 8 and 0xFF),
      "...more of the red behind shows at 0.9 (" & toHex(given[160 * W + 200]) & " -> " & toHex(clearer[160 * W + 200]) & ")"

# ---- why the wallpaper is nil ------------------------------------------------------------------------

let ws = wallpaperState()
check ws in {wsReady, wsNone}, "wallpaperState on a desktop: ready or none (" & $ws & ")"
check (ws == wsReady) == (wallpaperPicture(0, 64) != nil), "...and wallpaperPicture as it says"

# ---- a floating window's close box: hide it, the app runs on -------------------------------------------

view = proc () = label "floating"
floatingClose = fcHide
check setFloatingWindow(true), "floating"
run(1)
closeWindow()
run(1)
check ui.running and floatingHidden(), "fcHide: the close box hides it, the app runs on"
showFloating()
run(1)
check floatingWindow(), "...showFloating brings it back"
discard setFloatingWindow(false)
floatingClose = fcQuit

# ---- where the memory is: the kit's own counts --------------------------------------------------------

startTrace()
run(3)
var keys: seq[string]
for (k, v) in memoryFacts(): keys.add k
check "the profiler's frames kept" in keys and "the frame report's pages" in keys,
      "memoryFacts: the profiler's frames and the report's pages (" & $keys & ")"
check "the pictures kept (retroui/picture)" in keys and keptPictureBytes() >= 0, "...the pictures kept"
stopTrace()

# ---- the GPU: an atlas grown with its next size made between frames, glyphs sent ahead, a nine-patch ----

var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
if gpuHere and not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
if not gpuHere:
  echo "  (the GPU's part skipped: no OpenGL here)"
else:
  proc counted(name: string; frames: int; step: proc ()): float =
    let before = lastFrames()
    let after = if before.len > 0: before[^1].number else: -1
    startTrace()
    for i in 0 ..< frames:
      step()
      invalidate()
      run(1)
    for f in lastFrames():
      if f.number > after:
        for c in f.counters:
          if c.name == name: result += c.value
    stopTrace()
  # (shapes of their own -- masks of 150 x 150 each, apart by their shape --, 30 a frame; 0.99.24:
  # sent whole, as this fills the atlas -- by strips their edges alone, a tenth of it)
  gpuStrips = false
  var shapes = 0
  view = proc () =
    fill(rect(0, 0, W, H), color(20, 20, 30))
    for i in 0 ..< 30:
      let k = float(shapes + i)
      polygon([(10.0, 10.0), (160.0, 10.0 + k * 0.37), (150.0 - k * 0.11, 160.0), (12.0, 150.0)],
               color(200, 160, 40))
  setGpuMode(gmGpu)
  run(3)
  check drawnWithGpu(), "the GPU draws"
  var asked = false
  for i in 0 ..< 40:
    if gpuWarmWanted():
      asked = true
      break
    shapes += 30
    invalidate()
    run(1)
  check asked, "an atlas filling up: its next size asked for between frames"
  check gpuWarmStep(), "...made between frames"
  var grown, grownAhead: float
  for i in 0 ..< 40:
    grownAhead += counted("GPU atlas grown (made ahead)", 1, proc () = shapes += 30)
    grown += counted("GPU atlas grown", 1, proc () = discard)
    if grownAhead > 0: break
  check grownAhead == 1 and grown == 0,
        "...and the atlas grown into it: no texture made in a frame (" & $grownAhead & " ahead, " &
        $grown & " in a frame; Dial: 18 ms of one frame)"
  # (a page's glyphs: noted, made and sent while nothing moves, its first frame sending none)
  let lines = ["Tokyo 09:41", "Lisbon 01:41", "Reykjavik 00:41", "Muscat 04:41", "Wellington 13:41"]
  var page = 0
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    if page >= 1:
      # (0.99.18: a page's sizes -- 2.3 and 2.5 times the text's; 23 times, letters of 300 pixels,
      # did not fit an atlas four times over, and warmed letters never make one bigger now)
      for i, s in lines: text(20, 20 + i * 40, s, color(0, 0, 0), style(size = float(21 + 2 * page) / 10))
  # (0.99.18: the machine's own memory kept out of it -- CI's runner, short of it with the other
  # tests running, let the glyphs made ahead go before the page came: 9 sent in its first frame)
  pretendMemoryPressure(mpNone)
  setGpuMode(gmCpu)            # (the atlases as they start: the shapes above filled the mask's)
  run(1)
  setGpuMode(gmGpu)
  run(3)
  warmText(lines, style(size = 2.3))
  for i in 0 ..< 20:
    if prepareTextAhead(50) == 0: break
  let firstUploads = counted("GPU atlas uploads", 1, proc () = page = 1)
  # (the same page in another size, not made ahead: what its first frame sends)
  let unwarmed = counted("GPU atlas uploads", 1, proc () = page = 2)
  check firstUploads == 0 and unwarmed > 20,
        "warmText: a page's first frame sends its glyphs ahead of it -- " & $firstUploads &
        " atlas uploads in it, " & $unwarmed & " for the same page not made ahead (Dial's World: 138)"
  pretendMemoryPressure(mpNone, on = false)
  # (a nine-patch: one picture's parts, one draw)
  var gray = newBitmap(24, 24)
  for p in gray.px.mitems: p = 0xFFC0C0C0'u32
  changed(gray)
  let face = ninePatchOf([gray], (8, 8, 8, 8))
  var withPatch = false
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    if withPatch: ninePatch(face, rect(40, 40, 300, 120), tint = color(40, 90, 200))
  discard counted("GPU draw calls", 2, proc () = withPatch = true)
  let one = counted("GPU draw calls", 1, proc () = discard)
  withPatch = false
  let none = counted("GPU draw calls", 1, proc () = discard)
  check one > 0 and one - none <= 1, "ninePatch: its nine parts one draw (" & $one & " draws, " &
        $none & " without it)"
  setGpuMode(gmCpu)

# (0.99.33: the off-screen context let go of -- Mesa's EGL keeps blocks reachable only from its
# display until it is ended: Valgrind's "definitely lost" in the nightly's memory job)
if gpuHere and not directGpu: egl.close()
echo "v0.99.15: ", passed, " checks passed"
