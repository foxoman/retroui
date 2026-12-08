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
## `speedLogText` without the control.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, monotimes, times, math, algorithm, tables]
import core, widgets, frameprof, memwatch, desktop
import system
from uirelays/input import putClipboardText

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
  lateWent: Table[string, float]   # (where the late frames' time went: their spans of depth 0)
  lateFrames, frames: int
  allocTotal, allocMost, allocFrames, restAllocFrames: int
  logText: string
  logStopped = false
  copiedAt = -100_000

const TouchesShown = 40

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
      var c = calls.getOrDefault(s.name)
      inc c.n
      if s.at < 0 or s.thread != f.thread: inc c.between   # (on the kit's thread: off the frame)
      c.totalMs += s.dur / 1000
      c.mostMs = max(c.mostMs, s.dur / 1000)
      calls[s.name] = c
  if f.workMs > turn:
    inc lateFrames
    for s in f.spans:
      if s.depth == 0 and s.at >= 0: lateWent.mgetOrPut(s.name, 0.0) += s.dur / 1000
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
  lateWent.clear()
  lateFrames = 0
  frames = 0
  allocTotal = 0
  allocMost = 0
  allocFrames = 0
  restAllocFrames = 0
  if watch notin frameWatchers: frameWatchers.add watch
  startFrameReport()

proc pct(part, whole: float): string =
  if whole <= 0: "0 %" else: $int(round(100 * part / whole)) & " %"

proc ms(v: float): string = formatFloat(v, ffDecimal, 1)

proc buildText(secs: float): string =
  var t = "SPEED LOG -- " & (if ui.title.len > 0: ui.title else: "the app") & " -- Retro Nim UI " &
          RetroVersion & " -- " & logStarted & " -- " & ms(secs) & " s recorded\n"
  for (k, v) in deviceFacts(): t.add k & ": " & v & "\n"
  let hz = screenRefreshHz()
  t.add "Refresh: " & (if hz > 0: $hz & " Hz" else: "not known") & "\n"
  # (memory)
  let endMb = mbNow()
  t.add "\nMEMORY (resident, MB): at launch " & (if memAtLaunch >= 0: ms(memAtLaunch) else: "-") &
        ", at the start " & ms(memSamples[0].mb)
  if memSamples.len > 1:
    t.add ", every 5 s:"
    for i in 1 ..< memSamples.len: t.add " " & ms(memSamples[i].mb)
  t.add ", at the end " & ms(endMb) & "\n"
  for (k, v) in memoryFacts(): t.add "  " & k & ": " & v & "\n"
  # (work by page and state)
  let pages = frameReport()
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
  # (touches)
  var taps, drags: int
  for x in touches:
    if x.moved > TouchSlop: inc drags else: inc taps
  t.add "\nTOUCHES: " & $taps & " taps, " & $drags & " drags (the last " & $TouchesShown & " below)\n"
  for x in touches[max(0, touches.len - TouchesShown) .. ^1]:
    let kind = if x.moved > TouchSlop: "drag" else: "tap"
    t.add "  " & kind & " at " & ms(x.at) & " s" & (if x.page.len > 0: " (" & x.page & ")" else: "") &
          ": held " & ms(x.heldMs) & " ms, moved " & $x.moved & " px, " & $x.frames & " frames" &
          (if kind == "drag": ", longest gap " & ms(x.longestGap) & " ms, " & $x.slowGaps &
                              " over a refresh and a half" else: "") & "\n"
  # (the kit's calls into the system)
  t.add "\nSYSTEM CALLS (the kit's own, timed):\n"
  if calls.len == 0: t.add "  none\n"
  for name, c in calls:
    t.add "  " & name & ": " & $c.n & " (" & $c.between & " off the frame, " & $(c.n - c.between) &
          " in a frame), " & ms(c.totalMs / float(max(1, c.n))) & " ms on average, " & ms(c.mostMs) &
          " the longest\n"
  # (allocations)
  t.add "\nALLOCATIONS: "
  if allocFrames == 0: t.add "not counted (build with -d:nimAllocStats to count them)\n"
  else:
    t.add $(allocTotal div max(1, allocFrames)) & " a frame on average, " & $allocMost &
          " the most; frames at rest that made some: " & $restAllocFrames & "\n"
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
  if lateFrames > 0:
    var went: seq[(float, string)]
    var sum = 0.0
    for k, v in lateWent:
      went.add (v, k)
      sum += v
    went.sort(proc (a, b: (float, string)): int = cmp(b[0], a[0]))
    t.add "  the late frames' time went to:"
    for i in 0 ..< min(5, went.len): t.add " " & went[i][1] & " " & pct(went[i][0], sum) & ","
    t.setLen(t.len - 1)
    t.add "\n"
  for x in touches:
    if x.moved > TouchSlop and x.slowGaps > 0:
      t.add "  the drag at " & ms(x.at) & " s stuttered: " & $x.slowGaps &
            " gaps over a refresh and a half, the longest " & ms(x.longestGap) & " ms\n"
  for name, c in calls:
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
  stopFrameReport()
  logText = buildText(secs)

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
