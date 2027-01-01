## A frame profiler: where each frame's time goes, as spans of named work on each thread, with
## counters beside them (the GPU's draw calls, its vertices, the pictures sent to it) -- written
## as a Chrome trace (the Trace Event Format: open it in chrome://tracing, ui.perfetto.dev or
## Speedscope) and kept for the last frames to look at in the app.
##
## Off, it costs a test of one bool. On -- `RETRO_TRACE=file.json`, or `startTrace` -- every
## frame is a span ("frame"), and the kit's own parts in it (laying out, drawing, the GPU's
## flushes, putting the frame on the screen) are spans of their own:
##
## .. code-block:: nim
##   import retroui/frameprof
##   startTrace("trace.json")          # (or RETRO_TRACE=trace.json)
##   profiled("load the list"):
##     loadIt()
##   profCount("rows", rows.len)
##   ...
##   stopTrace()                       # (also when the app ends)
##
## `lastFrames` gives the last frames' spans and counters to show (the inspector shows them).
##
## (0.99.7) A report (`startFrameReport`, `frameReport`, `frameReportText`): every frame counted by
## its own work -- not the time since the one before, which a finger resting on the glass
## stretches --, apart while a finger is down, while a page glides and at rest, by page
## (`profPage`), the slowest kept with their spans and counters: what an app writes in its own
## report from a phone.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[monotimes, times, os, strutils, locks, exitprocs, algorithm]
when not defined(retroTiny): import std/atomics
import uirelays/services
when defined(posix) and not (defined(wasm) or defined(emscripten)):
  import std/posix

proc threadCpuNs*(): int64 =
  ## (0.99.37) The calling thread's own processor time so far, in nanoseconds -- the time it ran,
  ## not the time it waited -- where the system tells it (Linux, Android, macOS, iOS, the BSDs);
  ## -1 elsewhere (Windows counts it in steps of 15 ms: not told).
  when defined(posix) and not (defined(wasm) or defined(emscripten)):
    var ts: Timespec
    if clock_gettime(CLOCK_THREAD_CPUTIME_ID, ts) == 0: int64(ts.tv_sec) * 1_000_000_000 + int64(ts.tv_nsec)
    else: -1
  else: -1

type
  ProfSpan* = object
    ## Work done in a frame: what, when it started (microseconds from the frame's start), how long.
    ## (0.99.15) `at` below 0: it ended before the frame, while the app waited -- the kit's call
    ## into the system on a thread of its own (`offFrame`).
    name*: string
    at*, dur*: float
    depth*: int                ## how deep in other spans of its thread (0: the frame's own)
    thread*: int
    inner*: bool               ## (0.99.18) a call into the system made inside another of the
                               ## system's on its thread (Java's methods inside a notification's),
                               ## known as it ended -- the outer one may end in a later frame

  FrameDoing* = enum
    ## (0.99.7) What went on while a frame was drawn: nothing (at rest), a finger (or the mouse's
    ## button) down, a page gliding or animating by itself. (0.99.15) `fdAnimating`: a frame no
    ## input asked for -- a timer's (`wakeIn`), a spring's, a clock's --, so "at rest" counts the
    ## frames input brought with nothing moving.
    fdRest = "at rest", fdFinger = "finger down", fdGlide = "gliding", fdAnimating = "animating"

  FrameProfile* = object
    ## A frame as the profiler saw it.
    number*: int
    ms*: float                 ## how long it took
    spans*: seq[ProfSpan]
    counters*: seq[tuple[name: string; value: float]]
    page*: string              ## (0.99.7) the page shown (`profPage`)
    state*: FrameDoing         ## (0.99.7) what went on
    waitedMs*: float           ## (0.99.7) the wait for input in it, not in `ms`
    screenMs*: float           ## (0.99.14) the wait for the screen in `ms`: the frame before put
                               ## there, the GPU's swap in step with the refresh
    workMs*: float             ## (0.99.14) its own work: `ms` without `screenMs`
    ranMs*: float              ## (0.99.37) the drawing thread's own processor time in it -- of
                               ## `workMs`, what is not this the thread waited: the system ran
                               ## something else, a page of the app read from storage, a lock;
                               ## -1 where the system does not tell (`threadCpuNs`)
    refreshHz*: int            ## (0.99.14) the screen's refresh rate then (0: not known yet)
    input*: bool               ## (0.99.15) it took input: a key, a press, a release, the wheel
    secondPass*: bool          ## (0.99.15) it ran right after one that took input, to show what
                               ## that input changed after the controls showing it were drawn
    thread*: int               ## (0.99.15) the thread that drew it: a span of another (`offFrame`'s)
                               ## ran beside it, not in it

  FrameCount* = object
    ## (0.99.7) Frames counted by their own work, ms.
    frames*: int
    totalMs*, maxMs*: float          ## (with the wait for the screen in them)
    over16*, over33*, over50*: int   ## how many took more than a 60 Hz frame, two, three (0.99.14:
                                     ## by their own work, `workMs`)
    workMs*, maxWorkMs*: float       ## (0.99.14) their own work, all of it and the longest
    late*: int                       ## (0.99.14) how many did more work than a refresh of the
                                     ## screen has time for (`refreshHz`; 60 Hz until known)
    lateTwice*: int                  ## (0.99.14) ... than two refreshes
    refreshHz*: int                  ## (0.99.14) the rate the last of them was counted by
    firstHz*: int                    ## (0.99.18) ... and the first: another when the screen
                                     ## changed its rate while they were counted

  PageReport* = object
    ## (0.99.7) A page's frames: counted by what went on, the slowest kept.
    page*: string
    counts*: array[FrameDoing, FrameCount]
    slowest*: seq[FrameProfile]      ## the slowest first
    inputs*: int                     ## (0.99.15) the frames that took input ...
    secondPasses*: int               ## ... and those run again after them: frames per input,
                                     ## `(inputs + secondPasses) / inputs`
    firstGlyphs*: string             ## (0.99.17) the glyphs its first frame had to make, by style:
                                     ## "59 (size 1.4: 25, bold 1.6: 5)" -- what `warmText` missed
    firstAt*: float                  ## (0.99.23) when its first frame came, seconds into the report
                                     ## -- the pages listed in that order: the start's page first
    shows*: int                      ## (0.99.35) the times it was shown -- the first frame each
                                     ## time, counted apart from `counts` (a page's steady frames)
    showWorkMs*, showMaxMs*: float   ## ... their own work, all told and the longest
    slowestShow*: FrameProfile       ## ... the slowest of them, its spans (`shows` > 0)

var
  glyphsMadeHook*: proc (): string {.nimcall.}
    ## (0.99.17; the drawing sets it) The glyphs the last frame had to make, by style.
  pretendPressureHook*: proc (level: int) {.nimcall.}
    ## (0.99.62, `memwatch`'s, for `lowmemory` of the script and the driver) the device taken as short of memory: 2 very,
    ## 1 a little, -1 as it is again
  memoryReportHook*: proc (): string {.nimcall.}
    ## (0.99.18) the program's memory as `retroui/memwatch` says it: a script's `memory:FILE`
  profPage* = ""
    ## (0.99.7) The page the app shows now -- a variable: assign it as the page changes,
    ## `profPage = "Player"` --: `frameReport` counts each page's frames apart.
  frameReportNotes*: proc (): string {.closure.}
    ## (0.99.9) The app's own lines at the top of `frameReportText` -- its player's events, the
    ## stream's format, what it did --: what a report from a phone needs besides the frames.
  frameReportFacts*: seq[(string, string)]
    ## (0.99.12; the kit's modules set them: `setReportFact`) How the kit draws what the frames
    ## show -- "video: Vulkan, the decoder's buffers read in place" --, at the top of the report.
  profState* = fdRest
    ## (0.99.7; the kit sets it each frame) What went on while this frame was drawn.

const KeptFrames* = 120        ## the frames `lastFrames` keeps

when defined(retroTiny):
  const profOn* = false        # (0.99.48: no profiler in a tiny program: what asks for it is left out)
else:
  var profiling: Atomic[bool]  # (0.99.52: read by every thread that has a span to give)
  template profOn*(): bool = profiling.load(moRelaxed)
    ## The profiler is taking spans (`startTrace`).

var
  profLock: Lock
  traceFile: File
  traceOpen = false
  traceFirst = true
  t0 = getMonoTime()
  frameNo = 0
  frameStart: MonoTime
  current: FrameProfile
  frameOpen = false            # (0.99.15: between `profFrameBegin` and `profFrameEnd`)
  between: seq[ProfSpan]       # (... and the spans that ended outside a frame: the next one's)
  kept: seq[FrameProfile]
  keptAt = 0
  stackDepth {.threadvar.}: int
  systemDepth {.threadvar.}: int   # (0.99.18: the calls into the system open on this thread)
  threadNo {.threadvar.}: int
  nextThread = 1

initLock(profLock)

proc us(t: MonoTime): float = float((t - t0).inNanoseconds) / 1000

proc thisThread(): int =
  if threadNo == 0:
    withLock profLock:
      threadNo = nextThread
      inc nextThread
  threadNo

proc emit(line: string) =
  ## (an event into the trace file -- the lock held)
  if not traceOpen: return
  try:
    if not traceFirst: traceFile.write ",\n"
    traceFirst = false
    traceFile.write line
  except IOError:
    traceOpen = false                # (the disk full: no more of it)

proc jsonStr(s: string): string =
  result = "\""
  for c in s:
    case c
    of '"': result.add "\\\""
    of '\\': result.add "\\\\"
    of '\n': result.add "\\n"
    of '\0' .. '\9', '\11' .. '\31': result.add "\\u" & toHex(ord(c), 4)
    else: result.add c
  result.add "\""

proc startTrace*(path = "") =
  ## The profiler on: spans taken from now, kept for `lastFrames`, and -- `path` given -- written
  ## to that file as a Chrome trace (a JSON array of events; finished by `stopTrace`, or when the
  ## program ends).
  when defined(retroTiny): return
  withLock profLock:
    if path.len > 0 and not traceOpen:
      if open(traceFile, path, fmWrite):
        traceOpen = true
        traceFirst = true
        try: traceFile.write "["
        except IOError: traceOpen = false
        emit("{\"name\":\"process_name\",\"ph\":\"M\",\"pid\":1,\"args\":{\"name\":" &
             jsonStr(getAppFilename().extractFilename) & "}}")
    when not defined(retroTiny): profiling.store(true, moRelaxed)
    frameStart = getMonoTime()

proc stopTrace*() =
  ## The profiler off; the trace file finished and closed.
  when defined(retroTiny): return
  withLock profLock:
    when not defined(retroTiny): profiling.store(false, moRelaxed)
    if traceOpen:
      try: traceFile.write "\n]\n"
      except IOError: discard
      traceFile.close()
      traceOpen = false

proc profBegin*(name: string): MonoTime {.inline.} =
  ## The start of a span (pass what it gives to `profEnd`); nothing when the profiler is off.
  if profOn:
    inc stackDepth
    if name.startsWith("system"): inc systemDepth
    getMonoTime()
  else: MonoTime()

proc profAddSpan*(name: string; durMs: float; depth = 1) =
  ## (0.99.16) A span measured otherwise -- a container's own time in the page's code, the
  ## inspector's -- added to the frame going on.
  when defined(retroTiny): return
  if not profOn: return
  let tid = thisThread()
  {.cast(gcsafe).}:
    withLock profLock:
      if frameOpen:
        current.spans.add ProfSpan(name: name, at: 0, dur: durMs * 1000, depth: depth, thread: tid)

proc spanFrom(name: string; start: MonoTime) =
  ## (a span from `start` to now, at the depth the frame is at)
  let now = getMonoTime()
  let tid = thisThread()
  let a = us(start)
  let d = float((now - start).inNanoseconds) / 1000
  {.cast(gcsafe).}:          # (any thread's: under the lock -- a call into the system off the frame)
    withLock profLock:
      # (0.99.15: a span that ended between frames -- a call into the system on the kit's own
      # thread, while the app waited -- is the next frame's, before it: `at` below 0)
      let sp = ProfSpan(name: name, at: float((start - frameStart).inNanoseconds) / 1000,
                        dur: d, depth: max(0, stackDepth), thread: tid,
                        inner: systemDepth > 0 and name.startsWith("system: "))
      if frameOpen: current.spans.add sp
      else: between.add sp
      # (its line made only for a trace being written: the frame report alone made it each span,
      # every frame -- 0.99.20)
      if traceOpen:
        emit("{\"name\":" & jsonStr(name) & ",\"ph\":\"X\",\"pid\":1,\"tid\":" & $tid & ",\"ts\":" &
             formatFloat(a, ffDecimal, 1) & ",\"dur\":" & formatFloat(d, ffDecimal, 1) & "}")

proc profEnd*(name: string; start: MonoTime) =
  ## The end of the span `profBegin` started.
  when defined(retroTiny): return
  if start == MonoTime(): return
  dec stackDepth
  if name.startsWith("system"): systemDepth = max(0, systemDepth - 1)
  if not profOn: return
  spanFrom(name, start)

# (0.99.16: each call into the platform's own side a span "system: NAME" while the profiler is
# on, the speed log's count a second with it -- a poll of Java's each frame was in no span;
# `native.`'s and a package's calls make their own, by the method they call)
systemCallSpan = proc (name: string; start: MonoTime) {.gcsafe, nimcall.} =
  {.cast(gcsafe).}:
    if profOn and not name.startsWith("native.") and name != "glue.call":
      spanFrom("system: " & name, start)

template profiled*(name: string; body: untyped) =
  ## `body` as a span named `name` (nothing more when the profiler is off). A block of its own:
  ## after `of 0:` it goes on the next line (`of 0: profiled("x"): call()` does not parse) -- or
  ## `profiledCall("x", call)` on one line (0.99.15).
  let profStart = profBegin(name)
  try: body
  finally: profEnd(name, profStart)

proc profiledCall*(name: string; work: proc ()) =
  ## (0.99.15) `work()` as a span named `name`: `profiled` as a call, for one line --
  ## `of 0: profiledCall("dial", drawDial)`, `of 1: profiledCall("list", proc () = drawList(items))`.
  let profStart = profBegin(name)
  try: work()
  finally: profEnd(name, profStart)

proc profCount*(name: string; value: float) =
  ## A counter's value in this frame (draw calls, rows laid out, bytes sent): shown under the
  ## spans in the trace, kept with the frame.
  if not profOn: return
  withLock profLock:
    var found = false
    for c in current.counters.mitems:
      if c.name == name:
        c.value += value
        found = true
    if not found: current.counters.add (name, value)

proc profCount*(name: string; value: int) = profCount(name, float(value))

var
  reportOn = false
  reportKeep = 8
  reportPages: seq[PageReport]
  reportFrom: MonoTime
  rateNow = 0
  rateChanges: seq[tuple[secs: float; hz: int]]
    ## (0.99.18) the screen's rate as the report started, then each change -- Dial 2.15's log
    ## counted one page by 144 Hz and the others by 120 and did not say why. (0.99.23) A change
    ## only as the system says it (`systemRefreshHz`): the frames' pace guessed anew is not one
    ## -- under Xvfb the log said "60 Hz, 50 Hz from 1.8 s, 48 Hz from 3.6 s" of no screen
  rateTold = false                 # (0.99.23: `rateNow` the system's, not guessed)
  reportLastPage = "\0"             # (0.99.35: the page of the frame before: a frame of another, a show)
  lastGuess = 0                    # (... the frames' pace as last guessed: the system asked when it moves)

var systemRefreshHz*: proc (): int {.nimcall, gcsafe.}
  ## (0.99.23) The screen's refresh rate as the system says it, 0 when it does not; asked when the
  ## rate guessed from the frames' pace (`screenRefreshHz`) moves. Not set -- the rate is a guess:
  ## the first one counts the report's frames late or not to its end, and no change is said.
  ## `retroui/speedlog` sets it on Android (the display's own rate).

proc refreshTold*(): bool =
  ## (0.99.23) The report counts by the rate the system said, not one guessed from the frames.
  withLock profLock: result = rateTold

proc noteReport(f: FrameProfile) =
  ## (a frame into the report: its page's counts, and its slowest if it is one -- the lock held)
  when defined(retroTiny): return
  var k = -1
  for i in 0 ..< reportPages.len:
    if reportPages[i].page == f.page:
      k = i
      break
  if k < 0:
    # (0.99.17: its first frame's glyphs made -- what was not made ahead -- said by the drawing)
    reportPages.add PageReport(page: f.page,
                               firstGlyphs: if glyphsMadeHook != nil: glyphsMadeHook() else: "",
                               firstAt: float((getMonoTime() - reportFrom).inMilliseconds) / 1000)
    k = reportPages.high
  if f.input: inc reportPages[k].inputs
  if f.secondPass: inc reportPages[k].secondPasses
  if f.page != reportLastPage:
    # (0.99.35: a page shown -- its first frame, its layout made, its pictures read: counted apart,
    # Ramsa's and Dial's pages read as slow at rest by the frame each was opened with)
    reportLastPage = f.page
    template p: untyped = reportPages[k]
    inc p.shows
    p.showWorkMs += f.workMs
    if p.shows == 1 or f.workMs > p.showMaxMs: p.slowestShow = f
    p.showMaxMs = max(p.showMaxMs, f.workMs)
    return
  template c: untyped = reportPages[k].counts[f.state]
  inc c.frames
  c.totalMs += f.ms
  c.maxMs = max(c.maxMs, f.ms)
  # (0.99.14: late by its own work -- the wait for the screen is no work: a frame of 11.6 ms that
  # waited 11.4 of them is not late -- against the screen's own refresh, not 60 Hz's)
  # (0.99.23: the rate the system says, where it does, asked when the guess moves -- else the
  # first guess, kept: a guess moved by busy frames does not move "late")
  if f.refreshHz > 0 and f.refreshHz != lastGuess:
    lastGuess = f.refreshHz
    let told = if systemRefreshHz != nil: systemRefreshHz() else: 0
    let secs = float((getMonoTime() - reportFrom).inMilliseconds) / 1000
    if told > 0:
      # (0.99.34: 59, 60 and 61 Hz are one rate -- a system that measures its own says each in
      # turn, and the report read as if the screen changed its rate eight times a minute)
      if rateNow == 0 or abs(told - rateNow) > 2:
        rateChanges.add (secs, told)
        rateNow = told
      rateTold = true
    elif rateNow == 0:
      rateNow = f.refreshHz
      rateChanges.add (secs, rateNow)
  let hz = if rateNow > 0: rateNow else: 60
  let turn = 1000 / float(hz)
  if c.firstHz == 0: c.firstHz = hz
  c.refreshHz = hz
  c.workMs += f.workMs
  c.maxWorkMs = max(c.maxWorkMs, f.workMs)
  if f.workMs > turn: inc c.late
  if f.workMs > 2 * turn: inc c.lateTwice
  if f.workMs > 16.7: inc c.over16
  if f.workMs > 33.3: inc c.over33
  if f.workMs > 50: inc c.over50
  # (the slowest by their own work)
  template sl: untyped = reportPages[k].slowest
  if sl.len < reportKeep or f.workMs > sl[^1].workMs:
    var i = sl.len
    while i > 0 and sl[i - 1].workMs < f.workMs: dec i
    sl.insert(f, i)
    if sl.len > reportKeep: sl.setLen(reportKeep)

proc startFrameReport*(slowestKept = 8) =
  ## (0.99.7) The report on: from now each frame counted by its own work (`frameReport`), by page
  ## (`profPage`) and by what went on -- at rest, a finger down, gliding --, the `slowestKept`
  ## slowest of each page kept with their spans and counters. The profiler takes spans meanwhile
  ## (`profOn`); no trace file unless one was asked for.
  when defined(retroTiny): return
  withLock profLock:
    reportOn = true
    reportKeep = max(1, slowestKept)
    reportPages.setLen(0)
    reportLastPage = "\0"
    reportFrom = getMonoTime()
    rateNow = 0
    rateChanges.setLen(0)
    rateTold = false
    lastGuess = 0
    when not defined(retroTiny): profiling.store(true, moRelaxed)
    frameStart = getMonoTime()

proc frameReportOn*(): bool =
  ## (0.99.16) The frame report is counting (`startFrameReport`).
  withLock profLock: result = reportOn

proc stopFrameReport*() =
  ## (0.99.7) The report off (what it has is kept for `frameReport`); the profiler too, unless a
  ## trace is being written.
  when defined(retroTiny): return
  withLock profLock:
    reportOn = false
    when not defined(retroTiny):
      if not traceOpen: profiling.store(false, moRelaxed)

proc frameReport*(): seq[PageReport] =
  ## (0.99.7) The report so far: each page's frames, in the order the pages were first seen.
  withLock profLock: result = reportPages

proc refreshChangesText*(): string =
  ## (0.99.18) "" while the screen kept one rate since the report started, else what it was and
  ## when it changed: "144 Hz, 120 Hz from 10.5 s" -- each frame late by the rate it was drawn at.
  ## (0.99.23) Changes the system said (`systemRefreshHz`) only.
  withLock profLock:
    if rateChanges.len < 2: return ""
    for i, c in rateChanges:
      if i > 0: result.add ", "
      result.add $c.hz & " Hz"
      if i > 0: result.add " from " & formatFloat(c.secs, ffDecimal, 1) & " s"

proc setReportFact*(name, fact: string) =
  ## (0.99.12) The line `name: fact` at the top of `frameReportText`, in place of the last of that
  ## name.
  when defined(retroTiny): return
  for f in frameReportFacts.mitems:
    if f[0] == name:
      f[1] = fact
      return
  frameReportFacts.add (name, fact)

proc frameReportText*(spansOfSlowest = 3): string =
  ## (0.99.7) The report as lines to read or to send: for each page, its frames at rest, with a
  ## finger down and gliding -- how many, their average and longest time and own work (0.99.14:
  ## without the wait for the screen), how many were late by their own work at the screen's
  ## refresh rate (and past two refreshes) --, then its slowest frames by their own work with their
  ## `spansOfSlowest` longest spans and their counters. (0.99.15) Its frames animating by
  ## themselves apart, and the frames each input cost.
  let pages = frameReport()
  for (name, fact) in frameReportFacts: result.add name & ": " & fact & "\n"
  if frameReportNotes != nil:
    try:
      let n = frameReportNotes()
      if n.len > 0: result.add n & (if n.endsWith("\n"): "" else: "\n")
    except CatchableError: discard
  let rates = refreshChangesText()
  if rates.len > 0:
    result.add "the screen changed its rate while counting: " & rates &
               " (each frame late by its own)\n"
  elif not refreshTold() and pages.len > 0:
    # (0.99.23: a rate guessed from the frames' pace is said to be one)
    var hz = 0
    for p in pages:
      for st in FrameDoing:
        if p.counts[st].refreshHz > 0: hz = p.counts[st].refreshHz
    if hz > 0:
      result.add "the screen's rate: " & $hz & " Hz, guessed from the frames' pace (the system " &
                 "does not say it here) -- each frame late or not by it\n"
  for p in pages:
    result.add "page " & (if p.page.len > 0: p.page else: "(none set)") & " (first shown at " &
               formatFloat(p.firstAt, ffDecimal, 1) & " s)\n"
    for st in FrameDoing:
      let c = p.counts[st]
      if c.frames == 0: continue
      let turn = 1000 / float(max(1, c.refreshHz))
      result.add "  " & $st & ": " & $c.frames & " frames, " & formatFloat(c.totalMs / float(c.frames), ffDecimal, 1) &
                 " ms on average (own work " & formatFloat(c.workMs / float(c.frames), ffDecimal, 1) &
                 "), longest " & formatFloat(c.maxMs, ffDecimal, 1) & " ms (own work " &
                 formatFloat(c.maxWorkMs, ffDecimal, 1) & "); late " & $c.late & ", past two refreshes " &
                 $c.lateTwice & " (" & (if c.firstHz > 0 and c.firstHz != c.refreshHz: $c.firstHz & " Hz, then " else: "") &
                 $c.refreshHz & " Hz: " & formatFloat(turn, ffDecimal, 1) & " ms a refresh)\n"
    if p.inputs > 0:
      # (0.99.15: what each input cost in frames -- one, or two when it changed what was drawn
      # before the control that took it)
      result.add "  input: " & $p.inputs & " frames took it, " & $p.secondPasses &
                 " more ran to show what it changed (" &
                 formatFloat(float(p.inputs + p.secondPasses) / float(p.inputs), ffDecimal, 2) &
                 " frames an input)\n"
    if p.shows > 0:
      # (0.99.35: its first frames apart -- each time it was shown --, the slowest's spans)
      var top = p.slowestShow.spans
      top.sort(proc (a, b: ProfSpan): int = cmp(b.dur, a.dur))
      var line = "  shown: " & $p.shows & " times, its first frame's own work " &
                 formatFloat(p.showWorkMs / float(p.shows), ffDecimal, 1) & " ms on average, longest " &
                 formatFloat(p.showMaxMs, ffDecimal, 1) & " (not in the counts above)"
      for i in 0 ..< min(spansOfSlowest, top.len):
        line.add "; " & top[i].name & " " & formatFloat(top[i].dur / 1000, ffDecimal, 1)
      result.add line & "\n"
    if p.firstGlyphs.len > 0:
      result.add "  its first frame: glyphs not made ahead " & p.firstGlyphs & "\n"
    for f in p.slowest:
      var top = f.spans
      top.sort(proc (a, b: ProfSpan): int = cmp(b.dur, a.dur))
      var line = "    frame " & $f.number & " (" & $f.state & "): " & formatFloat(f.ms, ffDecimal, 1) &
                 " ms, own work " & formatFloat(f.workMs, ffDecimal, 1)
      # (0.99.37: of its own work, how much the thread ran -- the rest it waited: the system, storage,
      # a lock -- where the system tells; said when 2 ms or more went so)
      if f.ranMs >= 0 and f.workMs - f.ranMs >= 2:
        line.add " (" & formatFloat(f.ranMs, ffDecimal, 1) & " of it running, " &
                 formatFloat(f.workMs - f.ranMs, ffDecimal, 1) & " not: the system ran something else, " &
                 "or the thread waited -- storage, a lock)"
      line.add ", waited for the screen " & formatFloat(f.screenMs, ffDecimal, 1)
      for i in 0 ..< min(spansOfSlowest, top.len):
        line.add "; " & top[i].name & " " & formatFloat(top[i].dur / 1000, ffDecimal, 1) &
                 (if top[i].at < 0: " (before it, off the frame)"
                  elif f.thread != 0 and top[i].thread != f.thread: " (beside it, off the frame)"
                  else: "")
      # (0.99.17: what of "present" is in none of its parts' spans, said -- Dial's "present 6.2"
      # with 0.7 waited and 5.5 named nowhere)
      for s in f.spans:
        if s.name != "present": continue
        var inner = 0.0
        for c in f.spans:
          if c.thread == s.thread and c.depth == s.depth + 1 and c.at >= s.at and
             c.at + c.dur <= s.at + s.dur + 1: inner += c.dur
        if s.dur - inner >= 1000:
          line.add "; present in none of its parts " & formatFloat((s.dur - inner) / 1000, ffDecimal, 1)
      for c in f.counters:
        line.add "; " & c.name & " " & (if c.value == float(int(c.value)): $int(c.value)
                                        else: formatFloat(c.value, ffDecimal, 1))
      result.add line & "\n"

var frameCpuAt: int64          # (0.99.37: the drawing thread's processor time as the frame began)

proc profFrameBegin*() =
  ## (the kit: a frame starts)
  when defined(retroTiny): return
  if not profOn: return
  frameCpuAt = threadCpuNs()
  withLock profLock:
    let was = frameStart
    frameStart = getMonoTime()
    # (0.99.20: the frame's record started afresh in the room of the oldest frame kept -- swapped
    # out of the ring at the end of the frame before --: its lists' room kept, not made each frame)
    current.number = frameNo
    current.ms = 0
    current.counters.setLen(0)
    current.state = default(FrameDoing)
    current.waitedMs = 0
    current.screenMs = 0
    current.workMs = 0
    current.refreshHz = 0
    current.input = false
    current.secondPass = false
    current.thread = 0
    current.spans.setLen(0)
    for sp in between.mitems:
      sp.at -= float((frameStart - was).inNanoseconds) / 1000
      current.spans.add sp
    between.setLen(0)
    frameOpen = true

var waitFrom: MonoTime
var screenNow: tuple[ms: float; hz: int]   # (0.99.14: the frame's wait for the screen: `profScreen`)

proc profScreen*(waitMs: float; refreshHz: int) =
  ## (0.99.14; the kit, before `profFrameEnd`) How long this frame waited for the screen -- the
  ## frame before put there, the GPU's swap --, and the screen's refresh rate (0 not known yet).
  when defined(retroTiny): return
  if profOn: screenNow = (max(0.0, waitMs), refreshHz)

var inputNow: tuple[input, again: bool]

var frameWatchers*: seq[proc (f: FrameProfile) {.nimcall.}]
  ## (0.99.15) Told of each frame as it ends while the profiler is on, its spans and counters with
  ## it -- on the drawing thread (`retroui/speedlog`).

proc profInput*(input, secondPass: bool) =
  ## (0.99.15; the kit, before `profFrameEnd`) This frame took input, or ran again after one that
  ## did (`FrameProfile.secondPass`).
  when defined(retroTiny): return
  if profOn: inputNow = (input, secondPass)

proc profWaitBegin*() =
  ## (0.99.7; the kit, before it waits for input: that wait is not the frame's work)
  when defined(retroTiny): return
  if profOn: waitFrom = getMonoTime()

proc profWaitEnd*() =
  ## (0.99.7; the kit, the wait over)
  when defined(retroTiny): return
  if profOn and waitFrom != MonoTime():
    let d = float((getMonoTime() - waitFrom).inNanoseconds) / 1e6
    withLock profLock: current.waitedMs += d
    waitFrom = MonoTime()

proc profFrameEnd*() =
  ## (the kit: a frame ends -- its span and counters written, the frame kept; its time its own
  ## work, the wait for input left out -- 0.99.7)
  when defined(retroTiny): return
  if not profOn: return
  let now = getMonoTime()
  let cpu = threadCpuNs()
  let tid = thisThread()
  var seen: FrameProfile
  withLock profLock:
    current.ms = max(0.0, float((now - frameStart).inNanoseconds) / 1e6 - current.waitedMs)
    current.screenMs = min(screenNow.ms, current.ms)
    current.workMs = current.ms - current.screenMs
    current.ranMs = if cpu >= 0 and frameCpuAt >= 0: min(current.workMs, float(cpu - frameCpuAt) / 1e6) else: -1
    current.refreshHz = screenNow.hz
    screenNow = (0.0, screenNow.hz)
    current.thread = tid
    current.input = inputNow.input
    current.secondPass = inputNow.again
    inputNow = (false, false)
    if traceOpen:                     # (the trace's lines made only while one is written)
      emit("{\"name\":\"frame\",\"ph\":\"X\",\"pid\":1,\"tid\":" & $tid & ",\"ts\":" &
           formatFloat(us(frameStart), ffDecimal, 1) & ",\"dur\":" & formatFloat(current.ms * 1000, ffDecimal, 1) &
           ",\"args\":{\"frame\":" & $frameNo & "}}")
    if traceOpen and current.counters.len > 0:
      var args = ""
      for c in current.counters:
        args.add (if args.len > 0: "," else: "") & jsonStr(c.name) & ":" & formatFloat(c.value, ffDecimal, 1)
      emit("{\"name\":\"counters\",\"ph\":\"C\",\"pid\":1,\"ts\":" & formatFloat(us(frameStart), ffDecimal, 1) &
           ",\"args\":{" & args & "}}")
    frameOpen = false
    current.page = profPage           # (written into its kept room: no copy made when it fits)
    current.state = profState
    if reportOn: noteReport(current)
    if frameWatchers.len > 0: seen = current
    if kept.len < KeptFrames:
      kept.add current
    else:
      swap(kept[keptAt], current)     # (the oldest one's room is the next frame's: nothing made)
      keptAt = (keptAt + 1) mod KeptFrames
    inc frameNo
  for w in frameWatchers: w(seen)

proc profilerFacts*(): seq[(string, string)] =
  ## (0.99.15, `memwatch.memoryFacts`) What the profiler holds: the frames kept (`lastFrames`) and
  ## their spans, the report's pages and their slowest frames -- nothing while it is off.
  withLock profLock:
    if not profOn and kept.len == 0 and reportPages.len == 0: return
    var spans = 0
    for f in kept: spans += f.spans.len
    var slow = 0
    for p in reportPages: slow += p.slowest.len
    result.add ("the profiler's frames kept", $kept.len & ", " & $spans & " spans")
    result.add ("the frame report's pages", $reportPages.len & ", " & $slow & " slowest frames")

proc lastFrames*(): seq[FrameProfile] =
  ## The last frames the profiler saw (at most `KeptFrames`), the oldest first.
  withLock profLock:
    if kept.len < KeptFrames: return kept
    for k in 0 ..< KeptFrames: result.add kept[(keptAt + k) mod KeptFrames]

type
  SpanSummary* = tuple[name: string; frames: int; avgMs, maxMs: float]
    ## A span's time over frames: in how many of them, its average and its longest (ms)
  CountSummary* = tuple[name: string; avg, most: float]
    ## A counter over frames: its average and its most

proc summary*(frames: openArray[FrameProfile]): tuple[spans: seq[SpanSummary]; counters: seq[CountSummary]] =
  ## The spans' and counters' averages over `frames` (as `lastFrames` gives them): the spans by
  ## their total time, the longest first; the counters by name. The frames' own time is the span
  ## "frame".
  if frames.len == 0: return
  var names: seq[string]
  var tot, most: seq[float]
  var seen: seq[int]
  proc at(n: string): int =
    result = names.find(n)
    if result < 0:
      names.add n
      tot.add 0
      most.add 0
      seen.add 0
      result = names.high
  for f in frames:
    var inThis: seq[int]
    var add = @[("frame", f.ms)]
    for sp in f.spans: add.add (sp.name, sp.dur / 1000)
    for (n, ms) in add:
      let k = at(n)
      tot[k] += ms
      if k notin inThis:
        inThis.add k
        inc seen[k]
    # (a span's longest: its time in one frame, all its pieces)
    for k in inThis:
      var inFrame = 0.0
      for (n, ms) in add:
        if n == names[k]: inFrame += ms
      most[k] = max(most[k], inFrame)
  for k in 0 ..< names.len:
    result.spans.add (names[k], seen[k], tot[k] / float(frames.len), most[k])
  result.spans.sort(proc (a, b: SpanSummary): int = cmp(b.avgMs, a.avgMs))
  var cn: seq[string]
  var csum, cmost: seq[float]
  for f in frames:
    for c in f.counters:
      var k = cn.find(c.name)
      if k < 0:
        cn.add c.name
        csum.add 0
        cmost.add 0
        k = cn.high
      csum[k] += c.value
      cmost[k] = max(cmost[k], c.value)
  for k in 0 ..< cn.len: result.counters.add (cn[k], csum[k] / float(frames.len), cmost[k])
  result.counters.sort(proc (a, b: CountSummary): int = cmp(a.name, b.name))

let envTrace = getEnv("RETRO_TRACE")
if envTrace.len > 0: startTrace(envTrace)
addExitProc(proc () {.noconv.} = stopTrace())
