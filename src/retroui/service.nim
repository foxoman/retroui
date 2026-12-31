## A service that keeps running, its notification live (0.99.34): work an app goes on doing with its
## window closed -- a monitor's numbers, a download, a timer -- and says in an ongoing notification
## the user sees and can stop.
##
## - **Android:** a foreground service (of the "special use" kind, its permissions put in by
##   `retroapk` when the app calls `startService`) with an ongoing notification: its title, its
##   line, a bar of progress, up to three buttons whose presses come back as the notifications'
##   do (`notificationActions`, tag "service"). While it runs, the app's window closing -- Back,
##   swiped away -- leaves the app running with no window; opened again, it is as it was.
## - **Computers, iOS, the web:** not here: `canRunService` false, `startService` false, no ticks.
##
## `onServiceTick(ms, work)`: `work` runs every `ms` on a thread of its own while the service runs
## -- window open or not --, the one wake it makes; it says what changed with `updateService`.
##
## .. code-block:: nim
##   import retroui, retroui/[service, sysmon]
##
##   proc tick() {.nimcall, gcsafe.} =
##     let s = latestSample()
##     if s != nil: updateService("Memory " & $(s.memUsed * 100 div s.memTotal) & " %", bytesText(s.swapUsed))
##
##   onServiceTick(5000, tick)
##   app "Watcher", 400, 600:
##     if button("Watch in the background"): discard startService("Watching", "Starting...", buttons = ["Stop"])
##     for a in notificationActions():
##       if a.tag == "service" and a.action == "Stop": stopService()
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/atomics
import threadstart
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import native, core, bgcheck
when androidApp: import uirelays/services   # (`minimizeApp`)
const threaded = compileOption("threads") and not defined(wasm)
when threaded:
  import std/[typedthreads, os]   # (`sleep`, on the service's thread)

type ServiceTick* = proc () {.nimcall, gcsafe.}
  ## What runs every so often while the service does (on a thread of its own, no window needed).

var
  tickWork: ServiceTick
  tickMs = 5000
  on: Atomic[bool]                 # the service runs
  ticking: Atomic[bool]            # the ticks' thread runs
  ticks*: int                      ## (how many times the work ran: for the tests)
when threaded:
  var tickThread: Thread[void]

when androidApp:
  proc serviceOnGlue(on: cint) {.importc: "uirelays_service_on", cdecl,
                                 codegenDecl: "$1 $2$3 __attribute__((weak))".}

proc androidStart(title, text, glyph, buttons: string): bool =
  ## (tools/android/RetroService.java, through retroui/native)
  javaStatic("org.retro.RetroService", "start", jactivity(), title, text, glyph, buttons) == "true"

proc androidUpdate(title, text: string; progress: int): bool =
  javaStatic("org.retro.RetroService", "update", jactivity(), title, text, progress) == "true"

proc androidStop(): bool =
  javaStatic("org.retro.RetroService", "stop", jactivity()) == "true"

when threaded:
  proc tickLoop() {.thread.} =
    var slept = 0
    while on.load:
      var every: int
      var w: ServiceTick
      {.cast(gcsafe).}:
        every = tickMs
        w = tickWork
      sleep(50)
      slept += 50
      if slept < every or w == nil: continue
      slept = 0
      try:
        w()
        {.cast(gcsafe).}: inc ticks
      except CatchableError, Defect:
        try: stderr.writeLine "service tick: " & getCurrentExceptionMsg()
        except IOError: discard
    ticking.store(false)

proc startTicks() =
  when threaded:
    if tickWork != nil and not ticking.exchange(true):
      if not startThread(tickThread, tickLoop): ticking.store(false)

proc onServiceTick*(ms: int; work: ServiceTick) =
  ## Registers what runs every `ms` (100 at the least) while the service runs, on a thread of its own
  ## -- the window open or not --: read what changed, `updateService` it, `notify` when it matters.
  ## Call it at every start, before the window (before `app`): a service the system started again
  ## runs the app's start up to there.
  tickWork = work
  tickMs = max(100, ms)
  if on.load: startTicks()

proc canRunService*(): bool =
  ## There is a service with a notification here: an Android app (its APK has the service when the
  ## app calls `startService`). Computers, iOS and the web: not here.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroService", "present", jactivity()) == "true"
  else: false

proc serviceRunning*(): bool = on.load
  ## The service runs (`startService`, until `stopService`).

proc startService*(title, text: string; glyph = ""; buttons: openArray[string] = []): bool {.discardable.} =
  ## Starts the service and its ongoing notification -- `title`, `text`, up to three `buttons`
  ## (their presses come as `notificationActions` of the tag "service") -- and the ticks
  ## (`onServiceTick`). False where there is none (`canRunService`). Started again, it says the new
  ## words.
  when androidApp:
    if not javaAvailable(): return false
    var b = ""
    for i, x in buttons:
      if i >= 3: break
      if i > 0: b.add '\x01'
      b.add x
    result = androidStart(title, text, glyph, b)
    if result:
      on.store(true)
      if cast[pointer](serviceOnGlue) != nil: serviceOnGlue(1)
      startTicks()
  else:
    discard (title, text, glyph, buttons.len)   # (an openArray in a tuple: Nim's C has no copy of it)
    false

proc updateService*(title, text: string; progress = -1) =
  ## The notification's words now, and its bar (`progress` 0..100; -1 none). Any thread.
  when androidApp:
    if on.load: discard androidUpdate(title, text, progress)
  else:
    discard (title, text, progress)

proc stopService*() =
  ## Stops the service: its notification goes, its ticks end; the app's window closing ends the
  ## app again.
  if not on.exchange(false): return
  when androidApp:
    if cast[pointer](serviceOnGlue) != nil: serviceOnGlue(0)
    discard androidStop()

# (the service started again by the system -- the app's process ended and made anew for it --: its
# ticks begin; RetroService.java calls it with no window, after the app's start)
headlessHooks.add proc (what, arg: string): bool {.nimcall, gcsafe.} =
  if what != "service": return false
  {.cast(gcsafe).}:
    on.store(true)
    when androidApp:
      if cast[pointer](serviceOnGlue) != nil: serviceOnGlue(1)
    startTicks()
  true

# (the window's close -- Back, the app's Exit -- while the service runs, on Android: the app goes to
# the background and runs on, as a phone's apps do; the notification stops it)
endFrameHooks.add proc () {.nimcall.} =
  when androidApp:
    if on.load and closeRequested():
      cancelClose()
      minimizeApp()
