## Work that goes on with the app away (0.99.62, from Ramsa TV): downloads, a stream recorded, files sent. A phone ends an
## app nobody looks at, and its downloads with it, unless it says that it works: on Android a foreground service of the "data
## sync" kind, its notification the work's own progress. `retroapk` puts the service in when the app calls one of these.
##
## .. code-block:: nim
##   import retroui/[jobs, downloads, workservice]
##
##   var dl = openDownloads("films")
##   dl.keepRunning()                                          # its queue, while it has any
##   let rec = recordStream(url, file)
##   rec.keepRunning("Recording BBC Arabic", file)             # until it ends; how much so far is said
##
## The processor and the Wi-Fi are kept awake meanwhile (0.99.63), with the screen off too. Work that begins with no window --
## a recording at nine, `retroui/notifyat`'s `wakeAppAt` and `onAppWoken` -- is held in the same way.
##
## Anything else: `holdWork("sync", "Sending photos", "12 of 40", 0.3)` as it goes, `dropWork("sync")` at its end.
##
## It begins while the app is seen: Android lets none begin with the app away (false then, and the work goes on as long as
## Android leaves the app be). Android 15 and newer give it six hours a day. On a computer a program goes on by itself, its window
## small or behind: `holdWork` is false there and nothing is missing; iOS and a web page have no such thing.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[atomics, rlocks]
import jobs, core, native, threadstart
from files import sizeText
import uirelays/[input, services]
import uirelays/target   # (androidApp: an APK, not a program in Termux)

when androidApp:
  proc serviceOnGlue(on: cint) {.importc: "uirelays_service_on", cdecl,
                                 codegenDecl: "$1 $2$3 __attribute__((weak))".}

var aliveFor: Atomic[int]

proc stayAlive*(who: int; on: bool) =
  ## (the kit's: `service`'s bit is 1, this module's 2) The app's process goes on without its window while any asks.
  let was = if on: aliveFor.fetchOr(who) else: aliveFor.fetchAnd(not who)
  let now = if on: was or who else: was and not who
  when androidApp:
    if (was != 0) != (now != 0) and cast[pointer](serviceOnGlue) != nil: serviceOnGlue(cint(now != 0))
  else: discard (was, now)

type Work = object
  key, title, text: string
  progress: float                     ## 0..1; under 0: not known

var workLock: RLock                   # (what follows is the window's thread's, and the pump's where there is no window)
initRLock(workLock)

var
  works: seq[Work]
  said: tuple[title, text: string; progress: int]
  shown: bool                         # (the service has the works' words)
  looked: int                         # (when the app away was last given a frame)
  followed: seq[tuple[key: string; look: proc (): bool {.closure.}]]
    ## (`keepRunning`'s jobs: looked at once a second; false: over)

proc told(): tuple[title, text: string; progress: int] =
  ## (several works: their titles and their words side by side, the mean of how far they are)
  var sum = 0.0
  var n = 0
  for w in works:
    if result.title.len > 0 and w.title.len > 0: result.title.add ", "
    result.title.add w.title
    if result.text.len > 0 and w.text.len > 0: result.text.add "  \xC2\xB7  "
    result.text.add w.text
    if w.progress >= 0:
      sum += min(1.0, w.progress)
      inc n
  result.progress = if n == 0: -1 else: int(sum / float(n) * 100)

proc say(): bool =
  let t = told()
  if shown and t == said: return true
  result = javaAvailable() and
    javaStatic("org.retro.RetroWork", "show", jactivity(), t.title, t.text, t.progress) == "true"
  shown = result
  said = t

proc lookAll() =
  withRLock workLock:
    for k in countdown(followed.high, 0):
      if k < followed.len and not followed[k].look(): followed.delete(k)

proc workPoll(): bool {.nimcall.} =
  ## (every 50 ms while there is work: with the app away a frame of it once a second, which nobody sees -- its queue goes on, its
  ## words are brought up to date)
  let now = getTicks()
  if now - looked < 1000 and now >= looked: return false
  looked = now
  lookAll()
  ui.paused

when compileOption("threads") and not defined(wasm):
  import std/typedthreads
  import std/os
  # (0.99.63: work begun with no window -- an alarm woke the app, `onAppWoken` --: no frame sees to it, so a thread
  # does, once a second, until it is over or there is a window)
  var pump: Thread[void]
  var pumping: Atomic[bool]

  proc pumpWork() {.thread.} =
    while true:
      os.sleep(1000)
      {.cast(gcsafe).}:
        if appRunning(): break
        lookAll()
        withRLock workLock:
          if works.len == 0: break
    pumping.store(false)

proc polled(on: bool) =
  let i = idlePollers.find(workPoll)
  if on and i < 0: idlePollers.add workPoll
  elif not on and i >= 0: idlePollers.delete(i)

proc seeTo() =
  ## (somebody looks at the work once a second)
  when compileOption("threads") and not defined(wasm):
    if not appRunning():
      if not pumping.exchange(true):
        if not startThread(pump, pumpWork): pumping.store(false)
      return
  polled(true)

proc holdWork*(key, title, text: string; progress = -1.0): bool {.discardable.} =
  ## The work called `key` goes on: `title` what, `text` how far in words, `progress` 0..1 (under 0: not known). Called as it
  ## goes; the same words again cost nothing. True: the system shows it and leaves the app be until `dropWork`. False: not
  ## here, or Android did not let it begin -- show a notification of your own then.
  withRLock workLock:
    var at = -1
    for i, w in works:
      if w.key == key: at = i
    if at < 0:
      at = works.len
      works.add Work(key: key)
    works[at].title = title
    works[at].text = text
    works[at].progress = progress
    result = say()
    if result:
      stayAlive(2, true)
      seeTo()
    else: works.delete(at)

proc dropWork*(key: string) =
  ## The work called `key` is over, or stopped: with the last one the service ends and its notification goes.
  withRLock workLock:
    for i in countdown(works.high, 0):
      if works[i].key == key: works.delete(i)
    if works.len > 0:
      discard say()
      return
    if followed.len == 0 and appRunning(): polled(false)
    if not shown: return
    shown = false
    stayAlive(2, false)
    discard javaStatic("org.retro.RetroWork", "stop", jactivity())

proc workHeld*(key = ""): bool =
  ## The system keeps the app for the work called `key` ("": for any).
  withRLock workLock:
    for w in works:
      if key.len == 0 or w.key == key: return shown
  false

proc keepRunning*[T](j: Job[T]; title: string; dest = ""): bool {.discardable.} =
  ## The job -- `recordStream`, `download`, one of yours -- goes on with the app away, until it ends: `title` says what it is in
  ## the notification, `dest` (the file it writes) how much came so far, else the job's own `progress`. False: not here
  ## (`holdWork`).
  let key = "job " & title & " " & dest
  proc look(): bool =
    if j.ended:
      dropWork(key)
      return false
    let far = j.progress
    discard holdWork(key, title, (if dest.len > 0: sizeText(downloadedSoFar(dest)) elif far > 0: $int(far * 100) & " %" else: ""),
                     if far > 0: far else: -1.0)
    true
  if j.ended or not look(): return false
  result = workHeld(key)
  if result:
    withRLock workLock: followed.add (key, look)

# (the window's close -- Back, the app's Exit -- while there is work, on Android: the app goes to the background and its work on)
endFrameHooks.add proc () {.nimcall.} =
  if shown: polled(true)            # (0.99.63: begun with no window, and now there is one)
  if shown and closeRequested():
    cancelClose()
    minimizeApp()
