## Work that takes a while, on the thread that draws: the hook through
## which long loops keep the window alive. After a moment a box comes up
## with an animation (and a Cancel), the screen is kept drawn and the
## system's events read (a phone does not think the app hangs); Esc or
## Cancel asks the work to stop.
##
## Long loops call `busyTick()` now and then (`parallelFor` does it while
## it waits for the cores); `retroui/core` sets what it does. Work that can
## be stopped is marked with `beginBusy(label, cancel = true)` ...
## `endBusy()`: a tick then raises `BusyCancelled` once Cancel was pressed,
## at a point where nothing is half written (an undo step is there to take
## back what was done).
##
## ```nim
## beginBusy("Counting words", cancel = true)
## try:
##   for i, line in lines:
##     busyFraction = i / lines.len        # the box shows how far it is
##     busyTickCheck()                     # draws, reads events, may raise
##     count(line)
## except BusyCancelled:
##   discard                               # the user stopped it
## finally:
##   endBusy(cancel = true)
## ```

import std/monotimes

type BusyBoxShows* = enum
  ## (0.99.59) When the busy box shows (`busyBoxShows`). The window's events are read in all three: what is typed
  ## meanwhile waits for the next frame, the system never calls the app hung.
  bbAlways        ## in any frame that takes over a quarter of a second -- the default
  bbNamed         ## only in work the app names: `beginBusy`, `busy "Opening": ...`
  bbNever         ## never: the app shows its own

type BusyCancelled* = object of CatchableError
  ## The user pressed Cancel (or Esc) while the work went on.

var
  busyHook*: proc () {.nimcall.}
    ## What a tick does (set by `retroui/core`: the box, the events).
  busyBoxShows* = bbAlways
    ## (0.99.59) When the busy box shows (`setBusyBoxShows`).
  busyCancelAsked*: bool
    ## Cancel was pressed (reset by `beginBusy`).
  busyDepth*: int                 ## how many `beginBusy` are open (0: no work under way)
  busyCancelDepth*: int           ## how many of the open `beginBusy` can be cancelled
  busyLabel*: string              ## what is being done ("Gaussian Blur")
  busyStarted*: int64             ## when the work began (ms, see `busyNow`)
  busyFraction*: float = -1       ## how much is done (0..1; -1 not known)
  lastBusy*: tuple[label: string; ms: float]
    ## the last work done (`beginBusy` to `endBusy`) and how long it took
  busyLabels: seq[string]
  uiThread {.threadvar.}: bool

proc markUiThread*() =
  ## This thread draws (ticks on others do nothing).
  uiThread = true

proc onUiThread*(): bool {.inline.} = uiThread
  ## This thread draws (see `markUiThread`).

proc handOver*() {.inline.} =
  ## (0.99.52, Qaws') The last thing a thread does before what it made goes to another: its list of what may be
  ## in a cycle emptied. ORC keeps one for each thread, and in each such `ref` its place on it: let go of on
  ## another thread, it was taken off that one's list, at a place that is somebody else's.
  when declared(GC_runOrc): GC_runOrc()

# ---- the disk or the network asked during a frame, said while developing (0.97) -------------------

from std/envvars import getEnv

var
  strictOn* = getEnv("RETRO_STRICT") == "1"
    ## RETRO_STRICT=1 (as Android's StrictMode): a frame longer than 8 ms is said on the standard
    ## error -- how long, and how much of it was the app's code and how much the drawing --, and
    ## so is the disk or the network asked on the window's thread while a frame runs: a picture
    ## decoded, a folder listed, a file fetched there (the kit's own calls say it as they start).
  inFrameNow* = false
    ## (a frame runs now: from `beginFrame` to its drawing; `core` sets it under RETRO_STRICT)

proc setStrict*(on: bool) =
  ## (0.99.37) RETRO_STRICT's checks, or not, from now on (`strictOn`: read it).
  strictOn = on

proc strictSay*(what, detail: string; file: string; line: int) =
  ## (`strictIo`'s report)
  stderr.writeLine "RETRO_STRICT: " & what & " on the window's thread during a frame" &
                   (if detail.len > 0: ": " & detail else: "") & " (" & file & ":" & $line & ")"

template strictIo*(what: string; detail = "") =
  ## The disk or the network asked here (in the kit's file, picture and fetch calls): said under
  ## RETRO_STRICT=1 when it is on the window's thread while a frame runs -- where it holds the
  ## window up.
  if strictOn and inFrameNow and onUiThread():
    const at = instantiationInfo(-1)
    strictSay(what, detail, at.filename, at.line)

proc busyNow*(): int64 =
  ## A clock for timing work, in milliseconds.
  getMonoTime().ticks div 1_000_000

var busyBegan: int64             # (ns: the outermost work's start)

proc busyCheck*() =
  ## Raises `BusyCancelled` when Cancel was pressed in work that can be
  ## cancelled (at a point where that is safe).
  if uiThread and busyCancelAsked and busyCancelDepth > 0:
    busyCancelAsked = false
    when defined(busyDebug): writeStackTrace()
    raise newException(BusyCancelled, "cancelled")

var busyHeld {.threadvar.}: int       # (`busyQuiet`: how many deep)

template busyQuiet*(body: untyped) =
  ## (0.99.50) `body` with no word of the busy box, however long it takes: work done while a lock is
  ## held that drawing the box may want -- a font unpacked, whose lock the box's words ask for (Naqra's
  ## keyboard stood still at its first emoji on a slow phone).
  inc busyHeld
  try: body
  finally: dec busyHeld

template busyStill*() =
  ## (0.99.59, Daftar's) From here to the end of the block no word of the busy box, and no event read: the middle of
  ## a drawing pass. The box is a frame of its own -- begun in another, it took the letters and the target of that
  ## one, and a picture being made for `pictureOnGpu` came out empty --, and an event may take the pixels a pass
  ## draws in away (Windows makes a sized window's anew).
  inc busyHeld
  defer: dec busyHeld

proc setBusyBoxShows*(how: BusyBoxShows) =
  ## (0.99.59, Daftar's) When the busy box shows from now on: in any long frame, only in work the app names, or
  ## never (`busyBoxShows`: read it).
  busyBoxShows = how

proc busyIsStill*(): bool {.inline.} = busyHeld > 0
  ## (0.99.59) Inside a `busyQuiet` or after a `busyStill`: nothing may be shown now.

proc busyTick*() {.gcsafe.} =
  ## Keeps the window alive during long work (cheap when called often). Safe on any thread:
  ## only the one that draws runs the hook.
  if uiThread and busyHook != nil and busyHeld == 0:
    {.cast(gcsafe).}: busyHook()

proc busyTickCheck*() =
  ## `busyTick` and `busyCheck`: for loops that can stop where they are.
  busyTick()
  busyCheck()

proc beginBusy*(label: string; cancel = false) =
  ## Work named `label` begins (shown in the box); `cancel`: it can be
  ## stopped. Nested calls keep the outer label.
  busyLabels.add busyLabel
  if busyDepth == 0:
    busyLabel = label
    busyCancelAsked = false
    busyFraction = -1
    if uiThread:
      busyBegan = getMonoTime().ticks
      busyStarted = busyBegan div 1_000_000
  elif busyLabel.len == 0 and label.len > 0:
    busyLabel = label
    busyFraction = -1
  inc busyDepth
  if cancel: inc busyCancelDepth

proc endBusy*(cancel = false) =
  ## The work begun with `beginBusy` is over (its label goes).
  if busyDepth > 0: dec busyDepth
  if cancel and busyCancelDepth > 0: dec busyCancelDepth
  if busyLabels.len > 0:
    let before = busyLabels.pop()
    if before != busyLabel: busyFraction = -1
    busyLabel = before
  if busyDepth == 0:
    if uiThread and busyLabel.len > 0:
      lastBusy = (busyLabel, float(getMonoTime().ticks - busyBegan) / 1e6)
    busyLabel = ""
    busyCancelAsked = false
    busyFraction = -1

template busy*(label: string; body: untyped) =
  ## `body` as work named `label` (not cancelled).
  beginBusy(label)
  try: body
  finally: endBusy()
