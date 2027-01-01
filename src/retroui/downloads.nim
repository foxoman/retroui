## Downloads the app keeps (0.99.1): films and episodes saved for later, a queue that goes on
## where it was after the app is closed and opened again -- each file from where it stopped,
## the server permitting --, two at a time, on Wi-Fi only when asked (not on a phone's data), and
## its progress in a notification the system shows (Android, Linux, Windows, macOS).
##
## .. code-block:: nim
##   import retroui/downloads
##
##   var dl = openDownloads("films", unmeteredOnly = settings.wifiOnly)
##   ...
##   if button("Download"): dl.add(film.url, dataDir("MyApp") / film.id & ".mp4", film.name)
##   dl.tick()                                  # each frame (or from a timer)
##   for it in dl.items:
##     label(it.title & "  " & $int(it.progressOf * 100) & " %")
##     if it.state == dsRunning and button("Pause"): dl.pause(it.id)
##
## The list is kept in the app's data folder (`dataDir`), so a download cut by the app being
## closed is there to go on with when it is opened again; `remove` takes one off (its file
## too, when asked).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times]
import wholefile
import jobs, notify, workservice
from core import tr
from files import countText, sizeText
import ./system as rsys   # (online, metered: the kit's system module, not Nim's)
import uirelays/services

type
  DownloadState* = enum
    ## Where a download is.
    dsWaiting     ## in the queue (or waiting for a network that is not metered)
    dsRunning
    dsPaused      ## paused by the app (`pause`): what came is kept
    dsDone
    dsFailed      ## `error` says why; `resume` tries again from where it stopped

  DownloadItem* = object
    ## One download of the list.
    id*: string                 ## the app's name for it (its address when none was given)
    url*, dest*, title*: string
    state*: DownloadState
    size*: int64                ## its whole size when known, else -1
    error*: string

  Downloads* = ref object
    ## A list of downloads (`openDownloads`).
    items*: seq[DownloadItem]
    unmeteredOnly*: bool        ## only on a network that is not metered (Wi-Fi, a cable)
    most*: int                  ## how many at once
    showProgress*: bool         ## the queue's progress in a notification
    file: string
    running: seq[(string, Job[string])]
    dirty: bool
    hold: proc (key, title, text: string; progress: float): bool {.nimcall.}   # (`keepRunning`'s: only an app
    drop: proc (key: string) {.nimcall.}                                        # that calls it has the service)
    held: bool                  # (the service has it)
    shown: string               # (what the notification last said, and when)
    shownAt: float

proc save(d: Downloads) =
  var s = ""
  for it in d.items:
    let state = if it.state == dsRunning: dsWaiting else: it.state
    for k, f in [it.id, it.url, it.dest, it.title, $ord(state), $it.size, it.error]:
      if k > 0: s.add '\t'
      s.add f.replace('\t', ' ').replace('\n', ' ')
    s.add '\n'
  try:
    createDir(d.file.parentDir)
    writeWhole(d.file, s, sync = false)
  except CatchableError: discard
  d.dirty = false

proc openDownloads*(name = "downloads"; unmeteredOnly = false; most = 2;
                    showProgress = true): Downloads =
  ## The app's list of downloads called `name`, as it was left (those that were running wait to
  ## go on).
  result = Downloads(unmeteredOnly: unmeteredOnly, most: max(1, most), showProgress: showProgress)
  result.file = ownDataDir() / ".downloads" / name & ".list"
  # (0.99.61: each app's own on a computer too; the list all shared there is read until there is one)
  let before = dataDir("") / ".downloads" / name & ".list"
  try:
    for line in lines(if fileExists(result.file) or not fileExists(before): result.file else: before):
      let f = line.split('\t')
      if f.len < 7: continue
      result.items.add DownloadItem(id: f[0], url: f[1], dest: f[2], title: f[3],
        state: DownloadState(clamp((try: parseInt(f[4]) except ValueError: 0), 0, ord(high(DownloadState)))),
        size: (try: parseBiggestInt(f[5]) except ValueError: -1), error: f[6])
  except IOError, OSError: discard

proc find(d: Downloads; id: string): int =
  for i, it in d.items:
    if it.id == id: return i
  -1

proc add*(d: Downloads; url, dest: string; title = ""; id = ""; size = -1'i64): string {.discardable.} =
  ## Puts `url` in the queue, into the file `dest`; its id (`id`, else the address). One already
  ## in the list is left as it is (tried again when it failed).
  result = if id.len > 0: id else: url
  let i = d.find(result)
  if i >= 0:
    if d.items[i].state == dsFailed: d.items[i].state = dsWaiting
    d.dirty = true
    return
  d.items.add DownloadItem(id: result, url: url, dest: dest, title: (if title.len > 0: title else: url.extractFilename),
                           state: dsWaiting, size: size)
  d.dirty = true

proc stopJob(d: Downloads; id: string) =
  for k in countdown(d.running.high, 0):
    if d.running[k][0] == id:
      d.running[k][1].cancel()

proc pause*(d: Downloads; id: string) =
  ## Pauses it: what came is kept for `resume`.
  let i = d.find(id)
  if i < 0 or d.items[i].state notin {dsWaiting, dsRunning}: return
  d.stopJob(id)
  d.items[i].state = dsPaused
  d.dirty = true

proc resume*(d: Downloads; id: string) =
  ## Puts a paused or failed one back in the queue, to go on from where it stopped.
  let i = d.find(id)
  if i < 0 or d.items[i].state notin {dsPaused, dsFailed}: return
  d.items[i].state = dsWaiting
  d.items[i].error = ""
  d.dirty = true

proc remove*(d: Downloads; id: string; deleteFile = false) =
  ## Takes it off the list (stopped when it runs); with `deleteFile`, its file (and what came of
  ## it) too.
  let i = d.find(id)
  if i < 0: return
  d.stopJob(id)
  if deleteFile:
    for f in [d.items[i].dest, d.items[i].dest & ".part"]:
      try: removeFile(f) except OSError: discard
  d.items.delete(i)
  d.dirty = true

proc holdIt(key, title, text: string; progress: float): bool {.nimcall.} = holdWork(key, title, text, progress)

proc keepRunning*(d: Downloads; on = true) =
  ## (0.99.62) The queue goes on with the app away: while anything in it is being fetched, an Android app is kept
  ## by a foreground service of the "data sync" kind (`retroui/workservice`), the queue's progress its notification, and
  ## `tick` is called once a second by the app's own frames, unseen. Elsewhere, and where Android does not let it begin, the
  ## notification is as before. Call it once, after `openDownloads`; `on = false` ends it.
  if on:
    d.hold = holdIt
    d.drop = dropWork
  else:
    if d.drop != nil: d.drop("downloads " & d.file)
    d.hold = nil
  d.shown = ""

proc progressOf*(it: DownloadItem): float =
  ## How far it is, 0 .. 1 (by its size when known; 0 when not).
  if it.state == dsDone: return 1.0
  if it.size <= 0: return 0.0
  clamp(float(downloadedSoFar(it.dest)) / float(it.size), 0.0, 1.0)

proc waitingForWifi*(d: Downloads): bool =
  ## Some are in the queue and the network is metered (`unmeteredOnly`): they wait for another.
  if not d.unmeteredOnly or not metered(): return false
  for it in d.items:
    if it.state == dsWaiting: return true
  false

var onlineAt = -1.0
var onlineSeen = true

proc onlineNow(): bool =
  ## (`online`, asked at most once a second: `tick` runs every frame -- on Android it is a call
  ## into Java, 0.99.3)
  let now = epochTime()
  if onlineAt < 0 or now - onlineAt >= 1.0 or now < onlineAt:
    onlineAt = now
    onlineSeen = online()
  onlineSeen

proc tick*(d: Downloads) =
  ## Each frame (or from a timer): what ended taken from its job, what waits started (as many as
  ## `most`, on the network asked for), the list kept, the notification brought up to date. The
  ## network is asked about at most once a second (0.99.3), so a tick costs nothing that scrolling
  ## would feel -- 0.99.29: and only while one waits or runs.
  for k in countdown(d.running.high, 0):
    let (id, j) = d.running[k]
    if not j.ended: continue
    d.running.delete(k)
    let i = d.find(id)
    if i < 0: continue
    if j.done:
      d.items[i].state = dsDone
      if d.items[i].size < 0:
        d.items[i].size = (try: getFileSize(d.items[i].dest) except OSError: -1'i64)
    elif d.items[i].state == dsRunning:
      # (cancelled by `pause` or `remove` -- else it failed, or the network went: to go on later)
      d.items[i].error = j.error
      d.items[i].state = if onlineNow(): dsFailed else: dsWaiting
    d.dirty = true
  # (0.99.29: nothing waiting and nothing running: the network not asked -- on Android each question a
  # call into the system's service, 2 to 3 ms in a frame once a second on a Maleoon tablet)
  var waiting = d.running.len > 0
  if not waiting:
    for it in d.items:
      if it.state == dsWaiting:
        waiting = true
        break
  # (a metered network: the running ones paused for it, waiting again)
  let canRun = waiting and onlineNow() and not (d.unmeteredOnly and metered())
  if not waiting: discard
  elif not canRun:
    for it in d.items.mitems:
      if it.state == dsRunning:
        d.stopJob(it.id)
        it.state = dsWaiting
        d.dirty = true
  else:
    for it in d.items.mitems:
      if d.running.len >= d.most: break
      if it.state != dsWaiting: continue
      it.state = dsRunning
      d.running.add (it.id, download(it.url, it.dest, resume = true, size = it.size, timeoutSec = 0))
      d.dirty = true
  if d.dirty: d.save()
  if d.showProgress or d.hold != nil:
    var n = 0
    var sum = 0.0
    var came = 0'i64
    var known = true                    # (0.99.62: a size not known: how much came, not "0 %" to the end)
    for it in d.items:
      if it.state == dsRunning:
        inc n
        sum += it.progressOf
        came += downloadedSoFar(it.dest)
        if it.size <= 0: known = false
    let far = if known and n > 0: sum / float(n) else: -1.0
    let words = if known: $int(far * 100) & " %" else: sizeText(came)
    let say = if n == 0: "" else: $n & "\t" & words
    let now = epochTime()
    if say != d.shown and (known or n == 0 or now - d.shownAt >= 1 or now < d.shownAt or d.shown.len == 0):
      d.shown = say
      d.shownAt = now
      # (0.99.62: in the app's own language)
      let title = tr("Downloading") & " " & countText(n, "file")
      if n > 0 and d.hold != nil and
         d.hold("downloads " & d.file, title, words, far):
        d.held = true
      elif n == 0 and d.held:
        d.held = false
        d.drop("downloads " & d.file)
      elif not d.showProgress: discard
      elif n == 0: clearNotification("retro-downloads")
      else:
        notify(title, words, tag = "retro-downloads", progress = far, ongoing = true, silent = true)
