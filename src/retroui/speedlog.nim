## The kit's own speed log (0.99.15): record, use the app, stop, then Copy or Share one text a
## person can send -- what a kit session needs to act on how an app runs on a phone it has never
## seen. Put `speedLog()` on a debug page, in a settings sheet, or behind a gesture of the app's:
##
## .. code-block:: nim
##   import retroui, retroui/speedlog
##
##   app "Dial", 400, 700:
##     ...
##     if showDebug: speedLog()          # Record / Stop, then Copy and Share
##
## The text: the device and how it draws (`deviceFacts`, the frame report's facts -- Vulkan's
## present mode among them); the memory at launch, at the start, every 5 seconds and at the end,
## and where it is at the end (`memoryFacts`); each page's frames by state -- at rest, a finger
## down, gliding, animating -- their own work as a share of a refresh of the screen; each touch,
## a tap or a drag, how long it was held, how far it moved, its frames and the longest gap
## between them (only a drag's gaps mean anything: a finger held still asks for no frame); the
## kit's own calls into the system, timed, in a frame or between frames; the allocations each
## frame made (built with `-d:nimAllocStats`); FINDINGS in plain words -- SLOW, STUTTERS or GOOD
## for each page, where the late frames' time went, which drag stuttered, how the memory grew --;
## then the frame report itself (`frameReportText`). `startSpeedLog`, `stopSpeedLog` and
## `speedLogText` without the control -- an app's own button for it:
##
## .. code-block:: nim
##   if speedLogRecording():
##     if button("Stop log"): stopSpeedLog()
##   elif button("Record log"): startSpeedLog()
##   if not speedLogRecording() and speedLogText().len > 0 and button("Send log"):
##     discard share(text = speedLogText(), title = "Speed log")
##
## (0.99.16) `speedLogNote(line)`: the app's own lines in it -- its build, the server it talks to
## at its top; "opened the dial pad" at the moment it was said while it records. The rate of the
## screen it says is the frame report's (one number for both); the app's own frame report, on
## before it, is left on and counting (its pages counted since then, said so). `speedLogGesture`:
## two fingers held still two seconds anywhere (Ctrl+Alt+Shift+L at a keyboard) open the log's
## control over the app -- no page of the app's own needed.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, monotimes, times, math, algorithm, tables]
import core, widgets, frameprof, memwatch, desktop
when defined(android):
  import native

  proc uirelaysVsyncHz(): cint {.importc: "uirelays_vsync_hz", cdecl, gcsafe.}

  proc androidRefreshHz(): int {.nimcall, gcsafe.} =
    ## (0.99.23: the display's own rate, asked of Android when the frames' pace moves; 0.99.25: as
    ## its vsyncs come first -- Choreographer's --, else the display's mode: `getRefreshRate()`
    ## said 60 and 72 on a 120 Hz Huawei, an app's override of Android 12's)
    result = int(uirelaysVsyncHz())
    if result > 0: return
    {.cast(gcsafe).}:
      if not javaAvailable(): return 0
      let wm = javaActivityObj("getWindowManager")
      let d = javaCallObj(wm, "getDefaultDisplay")
      let m = javaCallObj(d, "getMode")
      try: result = int(round(parseFloat(javaCall(m, "getRefreshRate"))))
      except ValueError: result = 0
      javaRelease(m)
      javaRelease(d)
      javaRelease(wm)

  systemRefreshHz = androidRefreshHz
import system
from uirelays/input import putClipboardText, KeyL, CtrlPressed, AltPressed, ShiftPressed

type
  LogTouch = object
    at: float                  # seconds into the log
    page: string
    heldMs: float
    moved: int                 # logical pixels, the farthest from where it went down
    frames: int
    longestGap: float          # ms between two of its frames while it moved
    slowGaps: int              # gaps of more than a refresh and a half while it moved
    x0, y0: int
    start, last: MonoTime

  LogCall = object
    n, between: int            # how many, and how many ran off the frame (`offFrame`'s thread)
    totalMs, mostMs: float

var
  logOn = false
  logStart: MonoTime
  logStarted: string
  memAtLaunch = -1.0
  memSamples: seq[tuple[secs, mb: float]]
  nextSample: MonoTime
  touches: seq[LogTouch]
  touching = false
  cur: LogTouch
  calls: OrderedTable[string, LogCall]
  innerCalls: OrderedTable[string, LogCall]   # (0.99.17: calls inside another of the system's)
  lateWent: Table[string, float]   # (where the late frames' time went: their spans of depth 0)
  lateFrames, frames: int
  allocTotal, allocMost, allocFrames, restAllocFrames: int
  logText: string
  logStopped = false
  copiedAt = -100_000
  appReport = false                # (0.99.16: the app's own frame report was on: left as it was)
  headLines: seq[string]           # (the app's own lines at the top: `speedLogNote`)
  saidLines: seq[string]           # (... said while it recorded, with when)
  gestureOpen = false
  twoSince: MonoTime               # (two fingers down, still, since)
  twoAt: tuple[x, y: int]

var speedLogGesture* = false
  ## (0.99.16) Two fingers held still for two seconds anywhere in the window -- or Ctrl+Alt+Shift+L
  ## at a keyboard -- open the speed log's control (`speedLog`) over the app, in a small window of
  ## its own: an app with no debug page of its own records one all the same. Off unless the app
  ## sets it (a map's two fingers held mean the map's own).

const
  TouchesShown = 40
  InnerSlowMs = 2.0       # (a call inside another of the system's shown from this long)

proc mbNow(): float = float(programMemory()) / 1048576

proc turnMs(f: FrameProfile): float = 1000 / float(if f.refreshHz > 0: f.refreshHz else: 60)

proc secsIn(): float = float((getMonoTime() - logStart).inMicroseconds) / 1e6

proc watch(f: FrameProfile) {.nimcall.} =
  ## (each frame while the log records: its calls into the system, its allocations, where a late
  ## one's time went, the touch going on)
  if not logOn: return
  inc frames
  let turn = turnMs(f)
  for s in f.spans:
    if s.name.startsWith("system: "):
      # (0.99.17: a call counted once -- one inside another of the system's on its thread, Java's
      # methods inside a notification's, `cancel` inside `cancelNotifyAt`, counted apart and shown
      # only when slow: Dial's log had each twice and a notification as 20 lines. 0.99.18: known
      # as it ended -- the outer call may end in the next frame, and Dial 2.15's log listed a
      # notification's methods again)
      let inner = s.inner
      template tally(tab: untyped) =
        var c = tab.getOrDefault(s.name)
        inc c.n
        if s.at < 0 or s.thread != f.thread: inc c.between   # (on the kit's thread: off the frame)
        c.totalMs += s.dur / 1000
        c.mostMs = max(c.mostMs, s.dur / 1000)
        tab[s.name] = c
      if inner: tally(innerCalls) else: tally(calls)
  if f.workMs > turn:
    inc lateFrames
    for s in f.spans:
      if s.depth == 0 and s.at >= 0: lateWent.mgetOrPut(s.name, 0.0) += s.dur / 1000
    # (0.99.37: what of its own work the thread did not run -- the system ran something else, or it
    # waited for storage or a lock: no code of the app's to make faster there)
    if f.ranMs >= 0 and f.workMs - f.ranMs >= 1:
      lateWent.mgetOrPut("the thread not running (the system ran something else, or it waited: " &
                         "storage, a lock)", 0.0) += f.workMs - f.ranMs
  for c in f.counters:
    if c.name == "allocations":
      let n = int(c.value)
      inc allocFrames
      allocTotal += n
      allocMost = max(allocMost, n)
      if n > 0 and f.state == fdRest and not f.input and not f.secondPass: inc restAllocFrames
  # (the touch: a press, its frames while held, the gaps between them as it moves)
  let now = getMonoTime()
  if ui.mouseDown:
    if not touching:
      touching = true
      cur = LogTouch(at: secsIn(), page: profPage, x0: ui.mx, y0: ui.my, start: now, last: now)
    else:
      inc cur.frames
      cur.moved = max(cur.moved, max(abs(ui.mx - cur.x0), abs(ui.my - cur.y0)))
      if cur.moved > TouchSlop:
        let gap = float((now - cur.last).inMicroseconds) / 1000
        cur.longestGap = max(cur.longestGap, gap)
        if gap > 1.5 * turn: inc cur.slowGaps
      cur.last = now
  elif touching:
    touching = false
    cur.heldMs = float((now - cur.start).inMicroseconds) / 1000
    touches.add cur
  if now >= nextSample:
    memSamples.add (secsIn(), mbNow())
    nextSample = now + initDuration(seconds = 5)

beginFrameHooks.add proc () {.nimcall.} =
  # (the memory at the first frame: "at launch")
  if memAtLaunch < 0: memAtLaunch = mbNow()

proc speedLogRecording*(): bool = logOn
  ## (0.99.15) The speed log is recording.

proc startSpeedLog*() =
  ## (0.99.15) The speed log from now: the frame report started (`startFrameReport`: what it had
  ## is let go), the memory sampled every 5 seconds, each touch and each call into the system
  ## noted.
  if logOn: return
  logOn = true
  logStopped = false
  logText.setLen(0)
  logStart = getMonoTime()
  logStarted = now().format("yyyy-MM-dd HH:mm:ss")
  memSamples.setLen(0)
  memSamples.add (0.0, mbNow())
  nextSample = logStart + initDuration(seconds = 5)
  touches.setLen(0)
  touching = false
  calls.clear()
  innerCalls.clear()
  lateWent.clear()
  lateFrames = 0
  frames = 0
  allocTotal = 0
  allocMost = 0
  allocFrames = 0
  restAllocFrames = 0
  saidLines.setLen(0)
  if watch notin frameWatchers: frameWatchers.add watch
  # (0.99.16: the app's own report, on already, left on and counting -- not started again, its
  # pages let go)
  appReport = frameReportOn()
  if not appReport: startFrameReport()

proc pct(part, whole: float): string =
  if whole <= 0: "0 %" else: $int(round(100 * part / whole)) & " %"

proc ms(v: float): string = formatFloat(v, ffDecimal, 1)

proc buildText(secs: float): string =
  var t = "SPEED LOG -- " & (if ui.title.len > 0: ui.title else: "the app") & " -- Retro Nim UI " &
          RetroVersion & " -- " & logStarted & " -- " & ms(secs) & " s recorded\n"
  for (k, v) in deviceFacts(): t.add k & ": " & v & "\n"
  # (0.99.16: the screen's rate as the frame report counted its frames by -- one number for both;
  # "Refresh: 48 Hz" over a report of 60 said two things)
  let pages = frameReport()
  var hz = 0
  for p in pages:
    for st in FrameDoing:
      if p.counts[st].frames > 0 and p.counts[st].refreshHz > 0: hz = p.counts[st].refreshHz
  if hz == 0: hz = screenRefreshHz()
  # (0.99.23: the system's rate, or a guess from the frames' pace called one -- a guess moved by
  # busy frames under Xvfb was said as the screen changing)
  t.add "Refresh: " & (if hz == 0: "not known"
                       elif refreshTold(): $hz & " Hz (the system's, as the frame report counts by)"
                       else: $hz & " Hz (guessed from the frames' pace -- the system does not say it " &
                             "here --, as the frame report counts by)")
  # (0.99.18: the screen's rate changed while recording -- said once, here; 0.99.23: as the system
  # said it)
  let rates = refreshChangesText()
  if rates.len > 0: t.add "; the system changed it while recording: " & rates & ", each frame late by its own"
  t.add "\n"
  let logTurn = 1000 / float(if hz > 0: hz else: 60)
  for line in headLines: t.add line & "\n"
  if appReport: t.add "The app's own frame report was on before the log: its pages counted since then\n"
  # (memory)
  let endMb = mbNow()
  t.add "\nMEMORY (resident, MB): at launch " & (if memAtLaunch >= 0: ms(memAtLaunch) else: "-") &
        ", at the start " & ms(memSamples[0].mb)
  if memSamples.len > 1:
    t.add ", every 5 s:"
    for i in 1 ..< memSamples.len: t.add " " & ms(memSamples[i].mb)
  t.add ", at the end " & ms(endMb) & "\n"
  for (k, v) in memoryFacts(): t.add "  " & k & ": " & v & "\n"
  if saidLines.len > 0:
    t.add "\nNOTES (the app's, as it recorded):\n"
    for line in saidLines: t.add "  " & line & "\n"
  # (work by page and state)
  t.add "\nWORK (each page's frames by what went on; own work as a share of a refresh):\n"
  for p in pages:
    t.add "  page " & (if p.page.len > 0: p.page else: "(none set)") & "\n"
    for st in FrameDoing:
      let c = p.counts[st]
      if c.frames == 0: continue
      let turn = 1000 / float(max(1, c.refreshHz))
      let avg = c.workMs / float(c.frames)
      t.add "    " & $st & ": " & $c.frames & " frames, own work " & ms(avg) & " ms on average (" &
            pct(avg, turn) & " of a refresh), longest " & ms(c.maxWorkMs) & " ms; late " & $c.late &
            "\n"
    if p.inputs > 0:
      t.add "    input: " & $p.inputs & " frames took it, " & $p.secondPasses & " ran again for it\n"
    if p.shows > 0:
      # (0.99.35: the frame it was shown with, each time, apart from its steady frames)
      t.add "    shown: " & $p.shows & " times, its first frame's own work " &
            ms(p.showWorkMs / float(p.shows)) & " ms on average, longest " & ms(p.showMaxMs) &
            " ms (apart from the counts above)\n"
  # (touches)
  var taps, drags: int
  for x in touches:
    if x.moved > TouchSlop: inc drags else: inc taps
  t.add "\nTOUCHES: " & $taps & " taps, " & $drags & " drags (the last " & $TouchesShown & " below)\n"
  for x in touches[max(0, touches.len - TouchesShown) .. ^1]:
    let kind = if x.moved > TouchSlop: "drag" else: "tap"
    # (0.99.16: a tap's frames left out -- a finger held still asks for none: "0 frames" said
    # nothing)
    t.add "  " & kind & " at " & ms(x.at) & " s" & (if x.page.len > 0: " (" & x.page & ")" else: "") &
          ": held " & ms(x.heldMs) & " ms, moved " & $x.moved & " px" &
          (if kind == "drag": ", " & $x.frames & " frames, longest gap " & ms(x.longestGap) & " ms, " &
                              $x.slowGaps & " over a refresh and a half" else: "") & "\n"
  # (the kit's calls into the system)
  t.add "\nSYSTEM CALLS (the kit's own, timed):\n"
  if calls.len == 0: t.add "  none\n"
  for name, c in calls:
    # (0.99.16: how many a second too -- each a Java call's strings and answer: a timer's page
    # calling one every frame makes Java's garbage by the megabyte a minute)
    t.add "  " & name & ": " & $c.n & " (" & ms(float(c.n) / max(0.1, secs)) & " a second; " &
          $c.between & " off the frame, " & $(c.n - c.between) &
          " in a frame), " & ms(c.totalMs / float(max(1, c.n))) & " ms on average, " & ms(c.mostMs) &
          " the longest\n"
  # (0.99.17: the calls inside those -- Java's methods of a notification -- only when one was slow)
  for name, c in innerCalls:
    if c.mostMs >= InnerSlowMs:
      t.add "    inside them: " & name & ": " & $c.n & ", " & ms(c.mostMs) & " ms the longest\n"
  # (allocations)
  t.add "\nALLOCATIONS: "
  if allocFrames == 0: t.add "not counted (build with -d:nimAllocStats to count them)\n"
  else:
    t.add $(allocTotal div max(1, allocFrames)) & " a frame on average, " & $allocMost &
          " the most; frames at rest that made some: " & $restAllocFrames &
          " (allocations -- a string copied into the room it had is none)\n"
  # (findings)
  t.add "\nFINDINGS:\n"
  for p in pages:
    let name = if p.page.len > 0: p.page else: "(none set)"
    var work, all, late, moving, lateMoving = 0.0
    var turn = 1000 / 60
    for st in FrameDoing:
      let c = p.counts[st]
      if c.frames == 0: continue
      turn = 1000 / float(max(1, c.refreshHz))
      work += c.workMs
      all += float(c.frames)
      late += float(c.late)
      if st in {fdFinger, fdGlide}:
        moving += float(c.frames)
        lateMoving += float(c.late)
    if p.shows > 0 and p.showMaxMs > 4 * turn:
      t.add "  " & name & ": SLOW TO SHOW -- its first frame " & ms(p.showMaxMs) &
            " ms the longest of " & $p.shows & " (" & pct(p.showMaxMs, turn) & " of a refresh)\n"
    if all == 0: continue
    let avg = work / all
    if avg > turn / 2 or late / all > 0.05:
      t.add "  " & name & ": SLOW -- its frames' own work " & ms(avg) & " ms on average, " &
            pct(avg, turn) & " of a refresh (" & ms(turn) & " ms); " & $int(late) & " of " &
            $int(all) & " late\n"
    elif lateMoving >= 2 and lateMoving / max(1.0, moving) > 0.01:
      t.add "  " & name & ": STUTTERS -- " & $int(lateMoving) & " of " & $int(moving) &
            " frames late with a finger down or gliding\n"
    else:
      t.add "  " & name & ": GOOD -- " & $int(late) & " late of " & $int(all) & ", own work " &
            ms(avg) & " ms on average\n"
  if lateFrames >= 3:
    # (0.99.16: past a few, with their count -- one late frame's parts are no finding)
    var went: seq[(float, string)]
    var sum = 0.0
    for k, v in lateWent:
      went.add (v, k)
      sum += v
    went.sort(proc (a, b: (float, string)): int = cmp(b[0], a[0]))
    t.add "  the " & $lateFrames & " late frames' time went to:"
    for i in 0 ..< min(5, went.len): t.add " " & went[i][1] & " " & pct(went[i][0], sum) & ","
    t.setLen(t.len - 1)
    t.add "\n"
  for x in touches:
    # (0.99.17: a stutter is two gaps, or one past two refreshes -- one gap of 16.7 ms in 59 frames
    # at 120 Hz was called one)
    if x.moved > TouchSlop and (x.slowGaps >= 2 or (x.slowGaps == 1 and x.longestGap > 2 * logTurn)):
      t.add "  the drag at " & ms(x.at) & " s stuttered: " & $x.slowGaps &
            " gaps over a refresh and a half, the longest " & ms(x.longestGap) & " ms\n"
  for name, c in calls:
    if secs >= 10 and float(c.n) / secs >= 5:
      t.add "  " & name & " ran " & ms(float(c.n) / secs) & " times a second: each a call into Java " &
            "(its strings, its answer) -- say so\n"
    if c.n > c.between:
      t.add "  " & name & " ran in a frame " & $(c.n - c.between) & " times, " & ms(c.mostMs) &
            " ms the longest: the kit's own call there -- say so\n"
  if secs >= 20 and memSamples.len >= 3:
    let grew = (endMb - memSamples[0].mb) / (secs / 60)
    if grew > 2: t.add "  memory GREW " & ms(grew) & " MB a minute (" & ms(memSamples[0].mb) & " -> " &
                       ms(endMb) & " MB in " & ms(secs) & " s)\n"
    else: t.add "  memory steady (" & ms(memSamples[0].mb) & " -> " & ms(endMb) & " MB)\n"
  if restAllocFrames > 0:
    t.add "  " & $restAllocFrames & " frames at rest made allocations\n"
  t.add "\nTHE FRAME REPORT:\n" & frameReportText()
  t

proc stopSpeedLog*() =
  ## (0.99.15) The log stopped, its text made (`speedLogText`).
  if not logOn: return
  let secs = secsIn()
  logOn = false
  logStopped = true
  if not appReport: stopFrameReport()     # (the app's own report: left on)
  logText = buildText(secs)

proc speedLogNote*(line: string) =
  ## (0.99.16) A line of the app's own in the speed log: while it records, under NOTES with the
  ## second it was said ("opened the dial pad", "call connected"); else at the top of every log
  ## from then (its build, its server: "Server: eu-2").
  if logOn: saidLines.add ms(secsIn()) & " s: " & line
  else: headLines.add line

proc speedLogText*(): string =
  ## (0.99.15) The last log's text, once stopped ("" before; while it records, as it is so far).
  if logOn: buildText(secsIn()) else: logText

proc speedLog*() =
  ## (0.99.15) The speed log's control: Record, then Stop as the app is used, then Copy and
  ## Share the text (Share where the system has a share sheet).
  if logOn:
    row:
      label "Recording " & $int(secsIn()) & " s -- use the app"
      if button("Stop"): stopSpeedLog()
    wakeIn(1000)                       # (the seconds shown)
  else:
    row:
      if button(if logStopped: "Record again" else: "Record speed log"): startSpeedLog()
      if logStopped:
        if button("Copy"):
          putClipboardText(logText)
          copiedAt = ui.now
        if button("Share"):
          if not share(text = logText, title = "Speed log"):
            putClipboardText(logText)    # (no share sheet here: copied)
            copiedAt = ui.now
    if logStopped and ui.now - copiedAt < 2500:
      label "Copied"
      wakeIn(2500)

endFrameHooks.add proc () {.nimcall.} =
  # (0.99.16: `speedLogGesture` -- two fingers held still two seconds, or Ctrl+Alt+Shift+L: the
  # control in a small window over the app)
  if not speedLogGesture: return
  if ui.gesturing:
    let now = getMonoTime()
    if twoSince == MonoTime() or abs(ui.pinchX - twoAt.x) > TouchSlop or abs(ui.pinchY - twoAt.y) > TouchSlop:
      twoSince = now
      twoAt = (ui.pinchX, ui.pinchY)
    elif (now - twoSince).inMilliseconds >= 2000:
      gestureOpen = true
      twoSince = now + initDuration(seconds = 3600)   # (not again while they stay down)
    wakeIn(250)
  else: twoSince = MonoTime()
  if ui.key == KeyL and ui.mods * {CtrlPressed, AltPressed, ShiftPressed} ==
     {CtrlPressed, AltPressed, ShiftPressed} and not ui.keyUsed:
    ui.keyUsed = true
    gestureOpen = not gestureOpen
    ui.redraw = true
  if gestureOpen:
    dialog(gestureOpen, "Speed log", dp(420)):
      speedLog()
