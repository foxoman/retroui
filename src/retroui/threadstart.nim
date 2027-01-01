## A thread started, or not: `startThread` says whether the system gave one (0.99.59). Nim's own
## `createThread` raises where it refuses -- a phone short of memory, a user's limit of processes
## reached --, and an app ended for a picture it would have read in the background. Every thread
## of the kit's is started here, and each place knows what to do without: fewer workers, the work
## done at once, or asked again a second later. A caller that draws or takes input says
## `wait = false` (0.99.61): asked once, and answered at once.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

{.used.}        # (a module that has no thread on this system, or in a page, imports it all the same)

when compileOption("threads"):
  import std/[typedthreads, atomics, monotimes]
  from std/os import sleep

  var refusedAt: Atomic[int64]      # (when the system last refused one, ns; 0: never)
  var onceAt, oncePause: Atomic[int64]   # (... one asked for once, and how long none is asked for after it, ns)
  var noThreads*: Atomic[bool]
    ## The system is taken to give no thread (the kit's tests: what each place does without).

  template tried(waits: bool; make: untyped): bool =
    # (refused now, it may give one a moment later -- another thread just ended --: asked four
    # times in 50 ms; and not asked again for a second when it refused them all.
    # 0.99.61, from Naqra: those 50 ms were three frames of a caller that draws, or a key's sound late. With `waits`
    # false it is asked once; the next ask 16 ms on at the soonest, then twice as long each time, a second at most)
    block:
      var ok = false
      let last = refusedAt.load(moRelaxed)
      if noThreads.load(moRelaxed): discard
      elif last != 0 and getMonoTime().ticks - last <= 1_000_000_000: discard
      elif not waits:
        let once = onceAt.load(moRelaxed)
        if once == 0 or getMonoTime().ticks - once > oncePause.load(moRelaxed):
          try:
            make
            ok = true
          except ResourceExhaustedError: discard
          oncePause.store((if ok: 0'i64 else: clamp(oncePause.load(moRelaxed) * 2, 16_000_000, 1_000_000_000)), moRelaxed)
          onceAt.store((if ok: 0'i64 else: getMonoTime().ticks), moRelaxed)
      else:
        for wait in [2, 10, 38, 0]:
          try:
            make
            ok = true
            break
          except ResourceExhaustedError: (if wait > 0: sleep(wait))
        refusedAt.store((if ok: 0'i64 else: getMonoTime().ticks), moRelaxed)
      ok

  proc startThread*(t: var Thread[void]; work: proc () {.thread, nimcall.}; wait = true): bool =
    ## `work` on a thread of its own, `t` (which stays where it is while it runs); false when the
    ## system gives none: nothing runs then, and `t` is not to be joined. A system that refuses is
    ## asked four times in 50 ms, and those are waited here; `wait = false` (0.99.61) asks once and
    ## answers at once: for a frame, a key press, a sound -- and ask again later.
    result = tried(wait, createThread(t, work))
    if not result: reset(t)

  proc startThread*[A](t: var Thread[A]; work: proc (arg: A) {.thread, nimcall.}; arg: A; wait = true): bool =
    ## The same for a `work` that is given `arg`.
    result = tried(wait, createThread(t, work, arg))
    if not result: reset(t)

  proc joinStarted*[A](t: var Thread[A]) =
    ## Waits for `t` to end, where `startThread` gave it one (and at once where it did not).
    if cast[uint](t.handle) != 0: joinThread(t)

  proc startThreads*(ts: var seq[Thread[void]]; most: int; work: proc () {.thread, nimcall.}; wait = false): int =
    ## `most` threads that all do `work` -- a pool's --, or as many as the system gives, into `ts`
    ## (one that has threads already is left as it is); how many there are. A pool starts in the middle of
    ## a frame: the system is asked once (`wait`: as `startThread`'s).
    if ts.len == 0:
      ts.setLen(max(0, most))
      var n = 0
      while n < ts.len and startThread(ts[n], work, wait): inc n
      if n < ts.len: ts.setLen(n)
    ts.len
