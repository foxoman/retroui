## Any slow work off the UI thread: `job` runs a proc on a worker thread and
## its result comes back in a later frame, while the window keeps drawing.
## Ask, keep drawing, and take the value when it is there:
##
## .. code-block:: nim
##   import retroui, retroui/jobs
##
##   var prices: Job[HttpResponse]
##   app "Prices", 400, 200:
##     if button("&Load"): prices = fetch("https://example.com/prices.json")
##     if prices.running: label "Loading..."
##     elif prices.done: label prices.value.body
##     elif prices.failed: label "No prices: " & prices.error
##
##   # any proc: what it returns is the job's value
##   let sums = job(proc (j: JobCtl): int =
##     for i in 1 .. 100:
##       if j.cancelled: return 0       # (`cancel` was asked)
##       j.progress(i / 100)            # (`progress` on the UI's side)
##       result += slowSum(i))
##
## The work gets its own copies of what it captures: it must not touch the
## app's variables, which the UI thread changes meanwhile (what it needs,
## pass it in; what it makes, return it). A raised exception fails the job
## (`failed`, `error`). While jobs run, the frames keep coming (one every
## 15 ms), so their results show without input; `onDone` runs on the UI
## thread at the start of the frame after the job ended, and may touch any
## state of the app.
##
## Without threads (a web page built without them) a job runs on the UI
## thread at the start of the next frame: the frame that asked is drawn
## first. `fetch` is `httpRequest` as a job (`retroui/http` comes with this
## module).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[locks, atomics]
import threadstart
from std/strutils import parseBiggestInt, parseInt, startsWith, endsWith, splitLines, strip, split,
                         toLowerAscii, find
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import core, http, fetch
from uirelays/exits import letGoOfCaught
from frameprof import profOn, profAddSpan
import std/[monotimes, times]       # (0.99.44: an onDone's time, with threads or without -- 0.99.45:
                                    # its `inNanoseconds` is times', the web's build has no threads)
when compileOption("threads"):
  import std/[monotimes, times, uri]
  from std/os import nil
  from std/os import fileExists, createDir, removeFile, moveFile, getFileSize, parentDir
export http, fetch.downloadedSoFar, fetch.stopDownload
when compileOption("threads"):
  import std/typedthreads
  # (a job's end wakes the window at once: a byte on a pipe the X11 and
  # Wayland drivers wait on, a message to the window on Windows; elsewhere
  # the frames look a few times a second)
  when defined(windows):
    import uirelays/drivers/winapi_driver
    proc PostMessageW(h: pointer; msg: uint32; wp: uint; lp: int): int32 {.stdcall, winapi: "user32", importc.}
  elif (defined(linux) or defined(bsd)) and not defined(android):
    import std/posix
    import uirelays/input

type
  JobState* = enum
    ## Where a job is.
    jsWaiting     ## asked, not started yet
    jsRunning     ## a worker is doing it
    jsDone        ## it ended with its value
    jsFailed      ## it raised: `error` says what
    jsCancelled   ## `cancel` was asked and it stopped (or never started)

  JobHead = object
    state: Atomic[int]          # a JobState
    progress: Atomic[int]       # 0 .. 1_000_000
    cancel: Atomic[bool]
    error: string               # (written by the worker before the state says it ended)

  JobCtl* = object
    ## What the work gets: to tell its progress, and to see whether it was
    ## cancelled.
    head: ptr JobHead

  JobObj[T] = object
    head: JobHead
    value: T
    onDone: proc () {.closure.}
    seen: bool                  # (the UI thread saw it end: `onDone` ran)

  Job*[T] = ref JobObj[T]
    ## A piece of work running elsewhere (`job`); nil until one is asked.

  Runner = proc () {.closure, gcsafe.}
  Work = tuple[r: Runner; what: string]   # (0.99.44: what the job is -- its value's type, its key --
                                          # named in the frame report as it is let go)

  Pool = object
    queue: seq[Work]            # guarded by lock
    ran: seq[Work]              # guarded by lock: let go on the UI thread
                                # (their closures were made there: ORC frees
                                # them where it counted them)
    # UI thread only: the jobs not seen to end yet
    pending: seq[tuple[look: proc (): bool {.closure.}; what: string]]

var
  lock: Lock
  cond: Cond
  pool = cast[ptr Pool](allocShared0(sizeof(Pool)))
    # (kept for the program's whole life, never let go: as a program ends its globals are
    # destroyed, and a worker may still be taking from the queue or finishing a job -- 0.95)
  started = false
  hooked = false

when compileOption("threads"):
  const workerCount = 4
  var
    workers = cast[ptr array[workerCount, Thread[void]]](allocShared0(sizeof(array[workerCount, Thread[void]])))
      # (the threads' own: the program's life, as `pool`)
    workersUp = 0               # (how many of them the system gave: 0.99.59)
    busy: Atomic[int]           # the workers running a job now
    closing: Atomic[bool]       # the program is ending: no job is started any more
  when (defined(linux) or defined(bsd)) and not defined(android):
    var wakePipe: array[2, cint] = [-1.cint, -1]

    proc pipeReady(): bool {.nimcall, gcsafe.} =
      ## (the bytes taken: a job ended, a frame is wanted)
      {.cast(gcsafe).}:
        if wakePipe[0] < 0: return false
        var buf: array[64, char]
        while read(wakePipe[0], addr buf[0], buf.len) > 0: result = true

  proc wakeUi() {.gcsafe.} =
    ## (from a worker: the window's loop woken to see a job that ended)
    {.cast(gcsafe).}:
      when defined(windows):
        let w = winWindow()
        if w != nil: discard PostMessageW(w, 0, 0, 0)          # WM_NULL
      elif (defined(linux) or defined(bsd)) and not defined(android):
        if wakePipe[1] >= 0:
          var b = 'j'
          discard write(wakePipe[1], addr b, 1)

  const wakesAtOnce = defined(windows) or ((defined(linux) or defined(bsd)) and not defined(android))

  proc work() {.thread.} =
    while true:
      var r: Work
      {.cast(gcsafe).}:
        acquire(lock)
        # (the program ending: what is left in the queue is not started -- it would run into
        # the program's own end, its libraries let go under it)
        while pool.queue.len == 0 or closing.load: wait(cond, lock)
        r = move pool.queue[0]
        pool.queue.delete(0)
        busy.atomicInc
        release(lock)
      r.r()
      letGoOfCaught()
      {.cast(gcsafe).}:
        acquire(lock)
        pool.ran.add move(r)
        busy.atomicDec
        release(lock)
      wakeUi()

  type Ending = object
    ## (a value that ends with the program: see `ending`)
    unused: int

  proc `=destroy`(e: Ending) =
    ## The program ends (its globals are destroyed, then its libraries' own ends run): no job
    ## is started any more, and those running are given two seconds to end, so that none
    ## runs into what is let go under it -- a download starting libcurl as the program
    ## ends, 0.95.
    if not started: return
    closing.store(true)
    let until = getMonoTime() + initDuration(seconds = 2)
    while busy.load > 0 and getMonoTime() < until: os.sleep(5)

  var ending {.used.} = Ending()

proc progress*(c: JobCtl; f: float) =
  ## The work tells how far it is, 0.0 to 1.0 (`progress` on the UI's side).
  c.head.progress.store(int(clamp(f, 0.0, 1.0) * 1_000_000))

proc cancelled*(c: JobCtl): bool =
  ## `cancel` was asked: the work should stop soon (what it returns then is
  ## not taken).
  c.head.cancel.load

proc state*[T](j: Job[T]): JobState =
  ## Where the job is (`jsWaiting` for nil: none asked).
  if j == nil: jsWaiting else: JobState(j.head.state.load)

proc running*[T](j: Job[T]): bool =
  ## Asked and not ended yet.
  j != nil and j.state in {jsWaiting, jsRunning}

proc done*[T](j: Job[T]): bool =
  ## It ended with its value (`value`).
  j != nil and j.state == jsDone

proc failed*[T](j: Job[T]): bool =
  ## It raised (`error` says what).
  j != nil and j.state == jsFailed

proc ended*[T](j: Job[T]): bool =
  ## It is over: done, failed or cancelled.
  j != nil and j.state in {jsDone, jsFailed, jsCancelled}

proc error*[T](j: Job[T]): string =
  ## Why it failed ("" when it did not).
  if j != nil and j.state == jsFailed: j.head.error else: ""

proc value*[T](j: Job[T]): lent T =
  ## What the work returned (the type's empty value until it is done).
  j.value

proc take*[T](j: Job[T]): T =
  ## (0.99.9) What the work returned, taken whole -- moved, not copied: a list of 86 000 records
  ## handed over in one move --; the job keeps the type's empty value after. Ask it once it is
  ## `done`.
  if j != nil and j.state == jsDone: result = move(j.value)

proc progress*[T](j: Job[T]): float =
  ## How far it is, 0.0 to 1.0, as the work told it (1.0 once it is done).
  if j == nil: 0.0
  elif j.state == jsDone: 1.0
  else: j.head.progress.load / 1_000_000

proc cancel*[T](j: Job[T]) =
  ## Asks the work to stop (it sees `cancelled`); one not started yet never
  ## starts.
  if j != nil: j.head.cancel.store(true)

# (0.99.49) What an ended job leaves behind -- what its work held, and its value where the app has let
# go of it already -- is freed while nothing moves, not in the frame that sees it end: a channel list
# of a few thousand strings took 34.6 ms of a frame of Ramsa TV's, under "their onDone" (it had none).

type Leaving = object
  what: string
  ran: Runner                        # (a job's work, with all it captured)
  look: proc (): bool {.closure.}    # (its end's, which holds the job and its value)

var leaving: seq[Leaving]            # (UI thread)
const LeavingMost = 64               # (more than these: the oldest at once)

proc letGoOne() =
  let what = leaving[0].what
  let t0 = getMonoTime()
  leaving.delete(0)
  let ms = float((getMonoTime() - t0).inNanoseconds) / 1e6
  if ms >= 1 and profOn: profAddSpan("jobs: what " & what & " held, let go", ms, 3)

proc letGoPoll(): bool {.nimcall.} =
  # (between two frames, a few ms at a time)
  if leaving.len == 0 or pageMoving(): return false
  let t0 = getMonoTime()
  while leaving.len > 0 and (getMonoTime() - t0).inMilliseconds < 4: letGoOne()
  if leaving.len == 0:
    let i = idlePollers.find(letGoPoll)
    if i >= 0: idlePollers.delete(i)
  false

proc leave(l: sink Leaving) =
  leaving.add l
  if leaving.len > LeavingMost: letGoOne()
  if letGoPoll notin idlePollers: idlePollers.add letGoPoll

when compileOption("threads"):
  proc moreWorkers() =
    ## (0.99.59: the workers there are not yet, as many as the system gives; none: asked again while
    ## jobs wait)
    while workersUp < workerCount and startThread(workers[workersUp], work, wait = false): inc workersUp

proc checkJobs() {.nimcall.} =
  ## (each frame: the jobs that ended let go, their `onDone` run; more
  ## frames while some run)
  when not compileOption("threads"):
    # (no threads: the work asked runs now, on the UI thread)
    var todo: seq[Work]
    swap(todo, pool.queue)
    for r in todo: r.r()
  else:
    if started:
      var gone: seq[Work]
      withLock lock: swap(gone, pool.ran)
      for g in gone.mitems: leave(Leaving(what: g.what, ran: move g.r))
      if workersUp == 0 and pool.pending.len > 0:
        moreWorkers()
  var i = 0
  while i < pool.pending.len:
    if pool.pending[i].look():
      leave(Leaving(what: pool.pending[i].what, look: move pool.pending[i].look))
      pool.pending.delete(i)
    else: inc i
  # (more frames while some run: their progress drawn a few times a second;
  # an end wakes the window itself where it can)
  when compileOption("threads"):
    if pool.pending.len > 0: wakeIn(if wakesAtOnce: 250 else: 60)
  else:
    if pool.pending.len > 0: wakeIn(15)

proc submit(r: sink Runner; what = "a job") =
  if not started:
    started = true
    initLock(lock)
    initCond(cond)
    when compileOption("threads"):
      when (defined(linux) or defined(bsd)) and not defined(android):
        if pipe(wakePipe) == 0:
          for fd in wakePipe:
            discard fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) or O_NONBLOCK)
          addWaitSource(wakePipe[0], pipeReady)     # (one socket: nothing made at each wait)
  when compileOption("threads"): moreWorkers()
  if not hooked:
    hooked = true
    beginFrameHooks.add checkJobs
    nameFrameHook(checkJobs, "jobs ended, their onDone")   # (0.99.36: the frame report names it)
  withLock lock:
    pool.queue.add (r, what)
  signal(cond)
  wakeIn(15)

var keyed: seq[tuple[key: string; head: ptr JobHead]]
  # (UI thread: the latest job of each key -- `job(key = ...)` -- while it is not seen to end)

proc job*[T](work: proc (c: JobCtl): T {.closure, gcsafe.};
             onDone: proc () {.closure.} = nil; key = ""; debounce = 0): Job[T] =
  ## Runs `work` on a worker thread (four of them, for the app's jobs);
  ## its result is the job's `value` once it is `done`. `onDone`, when
  ## given, runs on the UI thread in the frame after it ended (done, failed
  ## or cancelled).
  ##
  ## (0.99.15) `key`: a job of the same key asked before and not ended is cancelled -- a search
  ## asked again as the user types, only the last one's result wanted. `debounce` (ms): it starts
  ## that long after it is asked, and never when another of its key is asked meanwhile -- one
  ## search when the typing stops, not one a letter:
  ##
  ## .. code-block:: nim
  ##   if edit(words).changed:
  ##     found = job(proc (): seq[Hit] = search(words), key = "search", debounce = 250)
  ##
  ## (0.99.15) `work` and `onDone` run after the frame that made them: what they capture of it is
  ## theirs -- the `app` block's names too (a proc of its own each frame since 0.99.14). A loop at a
  ## module's top level is not a proc: its variable is one, the module's, read by all of them as it
  ## is then -- make each job in a proc (`proc ask(i: int) = jobs.add job(...)`), as
  ## `runWhenStill`'s work.
  result = Job[T](onDone: onDone)
  # (the worker reaches it by its address alone: `pending` keeps it until
  # the UI thread sees it end)
  let p = cast[ptr JobObj[T]](result)
  let head = addr p.head
  if key.len > 0:
    var found = false
    for k in keyed.mitems:
      if k.key == key:
        k.head.cancel.store(true)          # (the one before: its result no longer wanted)
        k.head = head
        found = true
    if not found: keyed.add (key, head)
  let waitMs = max(0, debounce)
  let what = "a job of " & $T & (if key.len > 0: " (" & key & ")" else: "")
  submit(proc () {.closure, gcsafe.} =
    if waitMs > 0:
      # (the debounce: waited for on the worker, a look every 5 ms -- asked again meanwhile, this
      # one never starts)
      when compileOption("threads"):
        let until = getMonoTime() + initDuration(milliseconds = waitMs)
        while getMonoTime() < until and not head.cancel.load: os.sleep(5)
    if head.cancel.load:
      head.state.store(ord(jsCancelled))
      return
    head.state.store(ord(jsRunning))
    var ended = jsDone
    var why = ""
    try:
      {.cast(gcsafe).}:
        var v = work(JobCtl(head: head))
        if head.cancel.load: ended = jsCancelled
        else: p.value = move(v)
    except CatchableError, Defect:
      why = getCurrentExceptionMsg()
      ended = jsFailed
    # (told only once the exception is let go here: the UI thread may end
    # the program as soon as it sees the job end)
    head.error = why
    head.state.store(ord(ended)), what)
  let j = result
  pool.pending.add (proc (): bool {.closure.} =
    result = j.state in {jsDone, jsFailed, jsCancelled}
    if result and not j.seen:
      j.seen = true
      if key.len > 0:
        for i in 0 ..< keyed.len:
          if keyed[i].head == addr j.head:
            keyed.delete(i)
            break
      if j.onDone != nil:
        let t0 = getMonoTime()
        j.onDone()
        let ms = float((getMonoTime() - t0).inNanoseconds) / 1e6
        if ms >= 1 and profOn: profAddSpan("frame: set up: jobs: the onDone of " & what, ms, 3), what)
  ui.redraw = true

proc job*[T](work: proc (): T {.closure, gcsafe.};
             onDone: proc () {.closure.} = nil; key = ""; debounce = 0): Job[T] =
  ## `job` for work that tells no progress and does not look whether it was cancelled (one of a
  ## `key` asked again is cancelled before it starts, and its value dropped after).
  job(proc (c: JobCtl): T {.closure, gcsafe.} = work(), onDone, key, debounce)

proc jobsRunning*(): int =
  ## How many jobs are asked and not seen to end (all of the app's).
  pool.pending.len

proc fetch*(url: string; meth = "GET"; headers: openArray[(string, string)] = [];
            body = ""; timeoutSec = 60; onDone: proc () {.closure.} = nil): Job[HttpResponse] =
  ## `httpRequest` as a job: the request goes on a worker thread, the answer
  ## is the job's `value` (its `status` 0 and `error` when none came).
  let hs = @headers
  job(proc (): HttpResponse {.gcsafe.} = httpRequest(meth, url, hs, body, timeoutSec), onDone)

when compileOption("threads"):
  type Fetching = object
    url, dest, error: string
    headers: seq[(string, string)]
    resume: bool
    timeoutSec: int
    done: Atomic[bool]

  proc fetching(f: ptr Fetching) {.thread.} =
    {.cast(gcsafe).}:
      f.error = downloadFile(f.url, f.dest, timeoutSec = f.timeoutSec, headers = f.headers,
                             resume = f.resume)
    f.done.store(true)

proc httpDownload*(url, dest: string; ctl: JobCtl; headers: openArray[(string, string)] = [];
                   resume = true; size = -1'i64; timeoutSec = 0): string {.gcsafe.} =
  ## Inside a `job` (0.99): `url` into the file `dest`, straight to the disk, telling `ctl` how far
  ## it is -- by `size`, or the size the server says when asked first -- and stopped when the job
  ## is cancelled. With `resume`, what came is kept when it stops or is cut off, and the next
  ## download of it goes on from there (the server permitting). "" when it is whole, else what
  ## went wrong ("stopped": cancelled). `timeoutSec` 0: no limit on the whole, only on a minute
  ## with nothing coming.
  var total = size
  if total < 0:
    let h = httpRequest("HEAD", url, headers, timeoutSec = 20)
    if h.ok:
      total = try: int64(parseBiggestInt(h.header("content-length"))) except ValueError: -1'i64
  when compileOption("threads"):
    # (the download on a thread of its own; its progress and a cancel looked at here)
    var f = Fetching(url: url, dest: dest, headers: @headers, resume: resume, timeoutSec: timeoutSec)
    var th: Thread[ptr Fetching]
    let apart = startThread(th, fetching, addr f)
    if not apart: fetching(addr f)                   # (0.99.59: no thread: here, its progress not told)
    var asked = false
    while not f.done.load:
      if ctl.head != nil:
        if ctl.cancelled and not asked:
          stopDownload(dest)
          asked = true
        if total > 0: ctl.progress(float(downloadedSoFar(dest)) / float(total) * 0.999)
      os.sleep(100)
    if apart: joinThread(th)
    result = f.error
  else:
    result = downloadFile(url, dest, timeoutSec = timeoutSec, headers = headers, resume = resume)
  if result == "estopped": result = "stopped"
  if result.len == 0 and ctl.head != nil: ctl.progress(1.0)

proc httpUpload*(url, path: string; ctl: JobCtl; meth = "PUT"; headers: openArray[(string, string)] = [];
                 timeoutSec = 60): HttpResponse {.gcsafe.} =
  ## (0.99.43) Inside a `job`: the file `path` sent to `url` as a `meth` request's body (`http`'s
  ## `httpUpload`), telling `ctl` how far it is and stopped when the job is cancelled (`error`
  ## "stopped").
  let c = ctl
  httpUpload(meth, url, path, headers, timeoutSec, proc (sent, total: int64): bool {.gcsafe.} =
    if c.head != nil:
      if c.cancelled: return false
      if total > 0: c.progress(float(sent) / float(total) * 0.999)
    true)

proc upload*(url, path: string; meth = "PUT"; headers: openArray[(string, string)] = [];
             timeoutSec = 60; onDone: proc () {.closure.} = nil): Job[HttpResponse] =
  ## (0.99.43) A file sent as a job (`httpUpload`): a photo, a backup, a recording to a server's
  ## upload address, on a worker thread. Its `progress` says how far it is, `cancel` stops it;
  ## its `value` the server's answer (`status`, `body` -- a 2xx: taken).
  let hs = @headers
  job(proc (c: JobCtl): HttpResponse {.gcsafe.} =
    result = httpUpload(url, path, c, meth, hs, timeoutSec)
    if result.status > 0 and c.head != nil: c.progress(1.0), onDone)

proc download*(url, dest: string; headers: openArray[(string, string)] = [];
               timeoutSec = 120; onDone: proc () {.closure.} = nil; resume = false;
               size = -1'i64): Job[string] =
  ## `downloadFile` as a job: `url` into the file `dest` on a worker thread,
  ## straight to the disk (a podcast's episode, a big file: not through
  ## memory); the job's `value` is `dest` once it is `done`, its `error` what
  ## went wrong. Its `progress` says how far it is (0.99: by `size`, or the size the server
  ## says), `cancel` stops it -- with `resume`, what came is kept for the next time
  ## (`httpDownload`). `downloadedSoFar(dest)` says how many bytes are there.
  let hs = @headers
  job(proc (c: JobCtl): string {.gcsafe.} =
    let err = httpDownload(url, dest, c, hs, resume, size, timeoutSec)
    if err.len > 0: raise newException(IOError, err)
    dest, onDone)

when compileOption("threads"):
  proc hlsAttr(line, name: string): string =
    ## (an attribute of an HLS tag's line -- BANDWIDTH=800000, URI="key.bin" --, "" when none)
    var i = 0
    while true:
      i = line.find(name & "=", i)
      if i < 0: return ""
      if i > 0 and line[i - 1] in {':', ','}: break
      inc i
    let j = i + name.len + 1
    if j < line.len and line[j] == '"':
      let e = line.find('"', j + 1)
      return if e < 0: line[j + 1 .. ^1] else: line[j + 1 ..< e]
    let e = line.find(',', j)
    line[j ..< (if e < 0: line.len else: e)]

  proc recordHls(url, part, stop: string; hs: seq[(string, string)]; until: MonoTime;
                 ctl: JobCtl): string {.gcsafe.} =
    ## (an HLS stream's pieces, as its playlist names them, written on to `part` one after another
    ## -- a live one's playlist read again as its pieces come -- until it ends, `stop` is there,
    ## `until` passes or the job is cancelled; "" when something came)
    proc over(): bool =
      (ctl.head != nil and ctl.cancelled) or fileExists(stop) or
        (until != MonoTime() and getMonoTime() >= until)
    var f: File
    if not open(f, part, fmAppend): return "cannot write " & part
    defer: f.close()
    var media = url
    var last = -1
    var mapDone, gotAny = false
    var misses = 0
    while not over():
      let r = httpRequest("GET", media, hs, timeoutSec = 20)
      if not r.ok or not r.body.startsWith("#EXTM3U"):
        inc misses
        if misses < 3 and gotAny:
          os.sleep(1000)
          continue
        if gotAny: break              # (the stream ended)
        return if r.status == 0: r.error
               elif r.ok: "not a stream's playlist"
               else: "the server answered " & $r.status
      misses = 0
      let lines = r.body.splitLines
      var best = -1
      var variant, mapUri = ""
      var first, target = 0
      var ended = false
      var pieces: seq[string]
      for i, l0 in lines:
        let l = l0.strip
        if l.startsWith("#EXT-X-STREAM-INF"):
          # (a master playlist: the variant of the most bits a second)
          let bw = try: parseInt(hlsAttr(l, "BANDWIDTH")) except ValueError: 0
          var k = i + 1
          while k < lines.len and (lines[k].strip.len == 0 or lines[k].startsWith("#")): inc k
          if k < lines.len and bw > best:
            best = bw
            variant = lines[k].strip
        elif l.startsWith("#EXT-X-MEDIA-SEQUENCE:"):
          first = try: parseInt(l[22 .. ^1].strip) except ValueError: 0
        elif l.startsWith("#EXT-X-TARGETDURATION:"):
          target = try: parseInt(l[22 .. ^1].strip) except ValueError: 0
        elif l.startsWith("#EXT-X-ENDLIST"): ended = true
        elif l.startsWith("#EXT-X-KEY") and hlsAttr(l, "METHOD") notin ["", "NONE"]:
          return "the stream is encrypted: it cannot be recorded"
        elif l.startsWith("#EXT-X-MAP"): mapUri = hlsAttr(l, "URI")
        elif l.len > 0 and l[0] != '#': pieces.add l
      if variant.len > 0:
        media = $combine(parseUri(media), parseUri(variant))
        continue
      if mapUri.len > 0 and not mapDone:
        # (fragmented MP4: its header first, once)
        let m = httpRequest("GET", $combine(parseUri(media), parseUri(mapUri)), hs, timeoutSec = 30)
        if not m.ok: return "the stream's header did not come (" & $m.status & ")"
        f.write m.body
        mapDone = true
      for j, p in pieces:
        let n = first + j
        if n <= last: continue
        if over(): break
        let g = httpRequest("GET", $combine(parseUri(media), parseUri(p)), hs, timeoutSec = 30)
        if g.ok:
          f.write g.body
          f.flushFile()
          gotAny = true
        last = n                      # (one that did not come is not asked again: the stream goes on)
      if ended: break
      # (a live stream: its playlist read again in half a piece's time)
      var waited = 0
      while waited < max(1, target) * 500 and not over():
        os.sleep(100)
        waited += 100
    if not gotAny: return (if over(): "stopped" else: "nothing came")

  proc recordInto(url, dest: string; seconds: int; hs: seq[(string, string)];
                  ctl: JobCtl): string {.gcsafe.} =
    let part = dest & ".part"
    let stop = dest & ".stop"
    try:
      createDir(dest.parentDir)
      removeFile(stop)
      removeFile(part)
    except OSError: discard
    let until = if seconds > 0: getMonoTime() + initDuration(seconds = seconds) else: MonoTime()
    let path = url.split('?')[0].toLowerAscii
    var hls = path.endsWith(".m3u8") or path.endsWith(".m3u")
    if not hls:
      when defined(ios) or defined(wasm):
        return "a stream without end is not recorded here (iOS's HTTP gives a body whole): HLS is"
      else:
        # (a stream of one piece without end -- MPEG-TS --: downloaded on a thread of its own, its
        # part kept when it is stopped)
        var f = Fetching(url: url, dest: dest, headers: hs, resume: true, timeoutSec: 0)
        var th: Thread[ptr Fetching]
        if not startThread(th, fetching, addr f): return "the system gives no thread to record on"
        var asked = false
        while not f.done.load:
          if not asked and ((ctl.head != nil and ctl.cancelled) or
                            (seconds > 0 and getMonoTime() >= until)):
            stopDownload(dest)
            asked = true
          os.sleep(100)
        joinThread(th)
        if f.error.endsWith("stopped"):
          try:
            moveFile(part, dest)
            removeFile(stop)
          except OSError as e: return e.msg
          return ""
        if f.error.len > 0: return f.error
        # (it ended by itself: a playlist after all, or a stream that ended)
        var head = newString(7)
        try:
          var h = open(dest)
          head.setLen h.readChars(toOpenArray(head, 0, 6))
          h.close()
        except IOError: discard
        if head != "#EXTM3U": return ""
        hls = true
        try: removeFile(dest) except OSError: discard
    result = recordHls(url, part, stop, hs, until, ctl)
    try:
      removeFile(stop)
      if fileExists(part) and getFileSize(part) > 0: moveFile(part, dest)
      else: removeFile(part)
    except OSError as e:
      if result.len == 0: result = e.msg

proc recordStream*(url, dest: string; seconds = 0; headers: openArray[(string, string)] = [];
                   onDone: proc () {.closure.} = nil): Job[string] =
  ## (0.99.16) A live stream recorded from its address into the file `dest`, no player needed --
  ## a timer's recording, one going on after its channel was left or its view closed (Ramsa TV):
  ## an HLS stream's pieces one after another (the variant of the most bits; fragmented MP4 with
  ## its header; an encrypted one is not recorded), an MPEG-TS stream as it comes. It ends when
  ## the stream does, after `seconds` (0: no end of its own), or with `stopDownload(dest)` --
  ## what came kept whole in `dest`, the job's `value`. `downloadedSoFar(dest)` says how much
  ## meanwhile. `cancel` stops it too, its file kept (the job's value let go). A worker held while
  ## it records, one of the four. Not on iOS for a stream without end (its HTTP gives a body
  ## whole): HLS is.
  let hs = @headers
  job(proc (c: JobCtl): string {.gcsafe.} =
    when compileOption("threads"):
      let err = recordInto(url, dest, seconds, hs, c)
      if err.len > 0: raise newException(IOError, err)
      dest
    else:
      raise newException(IOError, "recording needs threads"), onDone)
