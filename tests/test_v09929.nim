## 0.99.29: lower latency, less memory, steadier. The switches; the window's driver telling when
## each frame was on the glass (Wayland's wp_presentation: a driver's numbers counted for the input's
## time to the glass, a frame given twice counted once); Android 13's frame timelines and Vulkan's
## front buffer none off Android, front-buffer ink going to the GPU backend that has it; a window put
## away letting go as an app in the background; the app's thread that does not answer written down
## (Android's watch, its C run here); iOS's Info.plist letting an iPhone go past 60 Hz.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, monotimes, times, tables, strutils]
import retroui
import retroui/[memwatch, gpubackend, switches, frameprof, floating]
import retroui/uirelays/screen
import retroui/uirelays/input except sleep
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- the switches -----------------------------------------------------------------------------------

setFrameTimelines(false)
setHangWatch(false)
check getEnv("RETRO_FRAME_TIMELINES") == "0" and getEnv("RETRO_HANG_WATCH") == "0", "the switches set"
setFrameTimelines(true)
setHangWatch(true)
check getEnv("RETRO_FRAME_TIMELINES") == "" and getEnv("RETRO_HANG_WATCH") == "", "... and back"

# ---- the driver's frames on the glass ---------------------------------------------------------------

fakeDriver()
var extra: seq[Event]                       # (events of this test's own, before the harness's)
let harnessPoll = inputRelays.pollEvent
inputRelays.pollEvent = proc (e: var Event; fl: set[InputFlag]): bool =
  if extra.len > 0:
    e = extra[0]
    extra.delete(0)
    return true
  harnessPoll(e, fl)
inputRelays.waitEvent = proc (e: var Event; t: int; fl: set[InputFlag]): bool = inputRelays.pollEvent(e, fl)

var shownNo = 0'i64
var glassAt: Table[int64, int64]
var sameAgain = false
windowRelays.shownId = proc (): int64 =
  # (each frame given its number, on the glass 3 ms after -- once, the same number twice)
  if not sameAgain: inc shownNo
  sameAgain = false
  glassAt[shownNo] = getMonoTime().ticks + 3_000_000
  shownNo
windowRelays.glassNs = proc (id: int64): int64 = glassAt.getOrDefault(id, -1)

startApp("v0.99.29", W, H)
view = proc () =
  label "The pointer at " & $ui.mx & ", " & $ui.my        # (each move a frame shown)
run(3)
lagStatsReset()
for k in 0 ..< 24:
  move(100 + k, 100 + k)
  run(1)
let q = toGlassStats()
check q.n >= 16 and q.median >= 2.9 and q.median <= 4.0,
      "the driver's frames: their time from given to the glass, as it told (" & $q.n & " frames, " &
      formatFloat(q.median, ffDecimal, 2) & " ms the median)"
check inputToGlassStats().n >= 16, "... and the inputs' times to the glass"
let before = toGlassStats().n
sameAgain = true                            # (a frame the driver did not put on the screen: its number again)
move(300, 300)
run(1)
move(301, 302)
run(1)
check toGlassStats().n == before + 1, "a frame numbered as the one before: counted once"
windowRelays.shownId = nil
windowRelays.glassNs = nil

# ---- a row of controls that take no press, its stretch divided ---------------------------------------

block:
  startFrameReport()
  var slow = 2
  view = proc () =
    var st = beginInert()                   # (the controls take no press now: a page coming in)
    row:
      discard button("Play")
      discard button("Next")
      if slow > 0: os.sleep(40)             # (the app's own code between two of them)
      discard button("Last")
    endInert(st)
    if slow > 0: dec slow
  run(4)
  let text = frameReportText()
  stopFrameReport()
  let said = "in the page: row (its longest stretch of the app's own code " in text and
             ", after a control at " in text and ", before a control at " in text
  if not said: echo text
  check said, "a row of controls that take no press: its stretch of the app's own code divided at them"

# ---- what Now Playing asked for -----------------------------------------------------------------------

check literalLabel("Rock & Roll") == "Rock && Roll" and literalLabel("Plain") == "Plain" and
      labelWidth(literalLabel("Rock & Roll")) == textWidth("Rock & Roll") and
      labelWidth("A && B") == textWidth("A & B"),
      "a name from outside on a control as it is (literalLabel); \"&&\" an \"&\""
block:
  let s = "The harbour lights are low tonight and every ferry knows its way home across the water"
  let w = 200
  let big = style(size = 1.6, bold = true)
  let plain = wrapLines(s, w)
  let rows = wrapLines(s, w, big)
  var fits = true
  for l in rows:
    if textWidth(l, big) > w: fits = false
  check wrapLines(s, w, plainTextStyle()) == plain and rows.len > plain.len and fits and
        rows.join(" ") == s, "wrapLines in a style of its own: more rows in a larger type, each fits (" &
        $rows.len & " against " & $plain.len & ")"

block:
  # (a white picture faded half over black; a marquee's ends faded)
  let white = newBitmap(8, 8)
  for i in 0 ..< white.px.len: white.px[i] = 0xFFFFFFFF'u32
  white.changed()
  let long = "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM"
  view = proc () =
    fill(rect(0, 0, W, H), color(0, 0, 0))
    drawBitmapFaded(rect(10, 10, 40, 40), white, 128)
    drawBitmapFaded(rect(60, 10, 40, 40), white, 255, radius = 20)
    marqueeText(rect(10, 100, 200, 30), long, color(255, 255, 255), fade = 24, key = "faded")
  run(2)
  let mid = int(px(30, 30) and 0xFF)
  check mid in 118 .. 138 and (px(80, 30) and 0xFF) == 0xFF and (px(61, 11) and 0xFF) < 0x80,
        "drawBitmapFaded: half of it over black (" & $mid & "), rounded where asked"
  proc brightest(x0, x1: int): int =
    for y in 100 ..< 130:
      for x in x0 ..< x1: result = max(result, int(px(x, y) and 0xFF))
  let edge = brightest(207, 210)
  let inside = brightest(100, 120)
  check inside > 200 and edge < inside div 3, "a marquee's right end faded (" & $edge & " at the edge, " &
        $inside & " inside)"

block:
  # (a tap beside the controls while the window floats; a press on a control is none)
  discard setFloatingWindow(true)
  var tapped, onButton = 0
  view = proc () =
    if floatingTap(rect(0, 0, W, H)): inc tapped
    if buttonAt("np:play", rect(20, 20, 80, 30), "Play"): inc onButton
  run(2)
  down(300, 300)
  run(1)
  up(300, 300)
  run(1)
  down(40, 30)
  run(1)
  up(40, 30)
  run(1)
  check tapped == 1 and onButton == 1, "floatingTap: a tap beside the controls (" & $tapped &
        "), a press on a button its own"
  discard setFloatingWindow(false)

# ---- off Android: the frame timelines, the front buffer -------------------------------------------------

check frameTimelinesTold() == 0, "the system's frame timelines: none off Android"
check not frontBufferInk(true), "front-buffer ink: none, no backend having it"
var asked: seq[bool]
gpuFrontBuffer = proc (on: bool): bool =
  asked.add on
  on
check frontBufferInk(true) and not frontBufferInk(false) and asked == @[true, false],
      "front-buffer ink: the GPU backend's, where it has one (Vulkan's shared image)"
gpuFrontBuffer = nil

# ---- a window put away -------------------------------------------------------------------------------

var told: seq[MemoryPressure]
onMemoryPressure(proc (level: MemoryPressure) = told.add level)
run(2)
told.setLen(0)
extra.add Event(kind: WindowHiddenEvent)
run(2)
check told.len >= 1 and told[0] >= mpLow, "a window put away: its caches told to keep little (" & $told & ")"
extra.add Event(kind: WindowShownEvent)
run(2)

# ---- the app's thread that does not answer (Android's watch; its C here) ------------------------------

when defined(linux) and not defined(android):
  {.compile: "../src/retroui/crashlog.c".}
  proc retroCrashLog(path: cstring) {.importc: "retro_crash_log", cdecl.}
  proc retroHangWatch(ms: cint) {.importc: "retro_hang_watch", cdecl.}
  proc retroHangUp() {.importc: "retro_hang_up", cdecl.}
  proc retroHangBusy(on: cint) {.importc: "retro_hang_busy", cdecl.}
  let log = getTempDir() / "retro-v09929-faults.log"
  removeFile(log)
  retroCrashLog(log.cstring)
  retroHangWatch(300)
  retroHangBusy(1)
  var spin = 0'u64
  let t0 = getMonoTime()
  while (getMonoTime() - t0).inMilliseconds < 700: inc spin    # (not up yet: a start is as long as it is)
  retroHangBusy(0)
  sleep(300)
  check not fileExists(log) or "did not answer" notin readFile(log), "while the app starts: not told"
  retroHangUp()
  retroHangBusy(1)
  let t1 = getMonoTime()
  while (getMonoTime() - t1).inMilliseconds < 900: inc spin
  retroHangBusy(0)
  sleep(300)
  let text = if fileExists(log): readFile(log) else: ""
  check "--- the app did not answer for" in text and "  #00 0x" in text,
        "a frame's work of 900 ms, watched at 300: where its thread was, written down"
  check text.count("did not answer") == 1, "  ... once for each time"
  sleep(600)                                # (the loop waiting for an event: not stuck)
  check readFile(log).count("did not answer") == 1, "  ... a long wait for the next event not told"
  retroHangBusy(1)
  sleep(600)                                # (a frame stuck again: in a call that blocks)
  retroHangBusy(0)
  sleep(300)
  check readFile(log).count("did not answer") == 2, "  ... and again the next time it does not answer"
  for k in 0 ..< 6:
    retroHangBusy(1)                        # (an event polled between pieces of long work: it answers)
    sleep(150)
  retroHangBusy(0)
  sleep(300)
  check readFile(log).count("did not answer") == 2, "  ... long work that takes its events between, not told"
  removeFile(log)
  doAssert spin > 0

# ---- iOS's Info.plist ---------------------------------------------------------------------------------

check "<key>CADisableMinimumFrameDurationOnPhone</key><true/>" in readFile(currentSourcePath().parentDir /
      ".." / "src" / "retroios.nim"), "iOS: an iPhone's app may go past 60 Hz (ProMotion)"

echo "v0.99.29: ", passed, " checks passed"
