## Calls into the system that may wait, off the thread that draws (0.99.14): Android's Java (a
## notification, the screen kept on, an alarm set -- 10 to 50 ms each on a phone), a process of
## the system's (systemd-run, systemctl). `offFrame` hands such work to a thread of the kit's for
## them, which runs it in the order given: a notification posted, then taken away, stays so.
## The frame that asked is drawn on time; what the work answers comes later, or not at all.
##
## .. code-block:: nim
##   import retroui/[native, offframe]
##   offFrame(proc () = discard javaStatic("android.os.Process", "myPid"))
##
## The work gets its own copies of what it captures (a closure literal: what it uses is copied
## into it), and must not touch what the drawing thread changes meanwhile. Without threads (a web
## page built without them) it runs at once, as before. `offFrameWait` waits for what was handed
## over -- before a program ends, in tests.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[monotimes, times]
import threadstart
from std/os import sleep
import frameprof
from uirelays/exits import letGoOfCaught

type OffWork* = proc () {.closure, gcsafe.}
  ## A piece of work for `offFrame`.

when compileOption("threads"):
  import std/[typedthreads, locks]

  type Shared = object
    queue: seq[tuple[name: string; work: OffWork]]   # guarded by lock
    ran: seq[OffWork]           # guarded by lock: let go on the thread that made them (ORC
                                # frees a closure where it counted it, as retroui/jobs does)
    left: int                   # guarded by lock: handed over and not ended

  var
    lock: Lock
    cond: Cond
    sh = cast[ptr Shared](allocShared0(sizeof(Shared)))
      # (the program's whole life, never let go: as it ends, the thread may still be in a call)
    worker = cast[ptr Thread[void]](allocShared0(sizeof(Thread[void])))
    started, locksMade = false  # (the drawing thread's)

  proc offLoop() {.thread.} =
    while true:
      var w: OffWork
      var name: string
      {.cast(gcsafe).}:
        acquire(lock)
        while sh.queue.len == 0: wait(cond, lock)
        w = move sh.queue[0].work
        name = move sh.queue[0].name
        sh.queue.delete(0)
        release(lock)
      # (0.99.15: timed as a span of its own, on this thread -- the frame report shows the kit's
      # calls into the system and how long each took, off the frame)
      {.cast(gcsafe).}:
        let t0 = if name.len > 0: profBegin(name) else: MonoTime()
        try: w()
        except CatchableError: discard        # (one that raised: the next ones still run)
        if name.len > 0: profEnd(name, t0)
      letGoOfCaught()
      {.cast(gcsafe).}:
        acquire(lock)
        sh.ran.add move(w)
        dec sh.left
        release(lock)

proc offFrame*(work: sink OffWork; name = "") =
  ## `work` run on the kit's thread for calls into the system, after what was handed over
  ## before it (0.99.14). Pass a closure literal: `offFrame(proc () = ...)`. `name` (0.99.15):
  ## its span in the frame report ("system: notify"), timed on that thread.
  when compileOption("threads"):
    if not started:
      if not locksMade:
        initLock(lock)
        initCond(cond)
        locksMade = true
      started = startThread(worker[], offLoop, wait = false)
      if not started:                 # (0.99.59: no thread to be had: here, now)
        try: work()
        except CatchableError: discard
        return
    var gone: seq[OffWork]
    withLock lock:
      sh.queue.add (name, work)
      inc sh.left
      swap(gone, sh.ran)          # (those that ran let go here, at this proc's end)
    signal(cond)
  else:
    let t0 = if name.len > 0: profBegin(name) else: MonoTime()
    work()
    if name.len > 0: profEnd(name, t0)

proc offFrame*(name: string; work: sink OffWork) =
  ## (0.99.15) `offFrame(work, name)`, the name first: `offFrame("system: share", proc () = ...)`.
  offFrame(work, name)

proc offFramePending*(): int =
  ## How many pieces handed to `offFrame` have not ended yet.
  when compileOption("threads"):
    if not started: return 0
    withLock lock: result = sh.left

proc offFrameWait*(timeoutMs = 3000): bool =
  ## Waits (at most `timeoutMs`) until what was handed to `offFrame` has run: before a program
  ## ends, in tests. True when nothing is left.
  let until = getMonoTime() + initDuration(milliseconds = timeoutMs)
  while offFramePending() > 0:
    if getMonoTime() >= until: return false
    sleep(2)
  true

# ---- an answer of the system's, asked off the frame and kept (0.99.35) -----------------------------------

type KeptAsk* = object
  ## (0.99.35) What `keptAsk` keeps of one thing asked of the system: its last answer, asked on the
  ## kit's thread for calls into the system, never on the frame's. One a thing, where it stays put
  ## (a global: `var pipKept {.global.}: KeptAsk`).
  when compileOption("threads"):
    lock: Lock
  made: bool
  value: string               # (the answers come here; the frames take them -- under `lock`)
  gen, seen: int              # (how many answers came; how many the frames took)
  asking: bool                # (one asked, its answer not come)
  at: MonoTime                # (when it was last asked)
  append*: bool
    ## each answer added to those not yet taken (a line each) -- keys pressed, events --, not put
    ## in place of the last (a state: in a small window or not, online or not)

when compileOption("threads"):
  from uirelays/input import interruptWaitEvent

proc keptAsk*(k: ptr KeptAsk; everyMs: int; ask: proc (): string {.nimcall, gcsafe.};
              into: var string; due = false; name = ""): bool =
  ## (0.99.35) An answer of the system's kept, asked off the frame: true when a new one came since
  ## the last call -- put in `into`, the answers come since with `append` --, false while it is the
  ## one the frames took last (`into` left as it was: nothing made a frame). `ask` -- a call into
  ## Java on Android, 1 to 13 ms there -- runs on the kit's thread for calls into the system
  ## (`offFrame`, its span `name`), the first time, every `everyMs` and when `due` (the system said
  ## something came: `askJava`), never twice at once; its answer wakes the app when it changed.
  ## PiP's state and its events, the network, a phone's media keys: asked each frame, none waits.
  if not k.made:
    k.made = true
    when compileOption("threads"): initLock(k.lock)
  let now = getMonoTime()
  when compileOption("threads"):
    var asking: bool
    withLock k.lock: asking = k.asking
    if not asking and (k.at == MonoTime() or due or (now - k.at).inMilliseconds >= everyMs):
      withLock k.lock: k.asking = true
      k.at = now
      let kp = k
      let w: OffWork = proc () {.gcsafe.} =
        let v = ask()
        var changed = false
        {.cast(gcsafe).}:
          withLock kp.lock:
            if kp.append:
              if v.len > 0:
                if kp.value.len > 0: kp.value.add '\n'
                kp.value.add v
                inc kp.gen
                changed = true
            elif v != kp.value or kp.gen == 0:
              kp.value = v
              inc kp.gen
              changed = true
            kp.asking = false
        if changed: interruptWaitEvent()
      offFrame(w, name)
    withLock k.lock:
      if k.gen != k.seen:
        k.seen = k.gen
        if k.append:
          into = move k.value
          k.value = ""
        else: into = k.value
        result = true
  else:
    if k.at == MonoTime() or due or (now - k.at).inMilliseconds >= everyMs:
      k.at = now
      let v = ask()
      if k.append:
        into = v
        result = v.len > 0
      elif v != k.value or k.gen == 0:
        k.value = v
        inc k.gen
        into = v
        result = true
