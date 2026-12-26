## What plays on the device: the other apps' media sessions, the kit's own
## (`retroui/mediasession`: Android's with "Notification access", a Linux
## desktop's MPRIS players, Windows's) -- the one to show chosen, its pictures
## asked off the frame. With `NOWPLAYING_DEMO` set, or on a desktop with nothing
## playing, a made-up player stands in: three tracks that play, pause and seek.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, times, locks, os]
import retroui/[mediasession, offframe]
import retroui/uirelays/target       # androidApp

type
  NowPlaying* = object
    access*: bool          ## the app may see the other apps' media (Notification access)
    has*: bool             ## something is there to show
    pkg*, app*: string     ## the app that plays: its id and name
    title*, artist*, album*: string
    playing*: bool
    posMs*, durMs*: int
    vol*, volMax*: int
    canNext*, canPrev*, canSeek*: bool
    extras*: seq[tuple[id, name: string]]
                           ## the playing app's own buttons (like, shuffle...): at most three
    artKey*: string        ## changes when the artwork may have (the app, the track)
    iconKey*: string       ## ... when the app's icon or its buttons' may have
    at*: float             ## when it was read (epochTime): the position moves on from there
    speed*: float          ## how fast it plays (1 normal)
    sess*: MediaSession    ## the kit's session it was read from (the made-up player: none)

  Pictures* = object
    ## A session's pictures, as files' bytes (PNG, JPEG) or -- the made-up player's -- files.
    key*: string
    art*, appIcon*: string
    extras*: seq[string]   ## its buttons' icons, as `NowPlaying.extras`
    files*: bool           ## they are files' names, not their bytes

proc onAndroid*(): bool =
  ## Running as the Android app.
  androidApp

proc positionNow*(n: NowPlaying): int =
  ## Where the track is now: as read, moved on by the time since while it plays.
  result = n.posMs
  if n.playing: result += int((epochTime() - n.at) * 1000 * (if n.speed > 0: n.speed else: 1.0))
  if n.durMs > 0: result = min(result, n.durMs)
  result = max(result, 0)

proc choose*(all: openArray[MediaSession]; last: string; pinned = ""): int =
  ## Which of the sessions to show: the one the user chose (`pinned`) while it is there; else
  ## the one shown before while it plays, else the first that plays, else the one shown
  ## before, else the first; -1 of none.
  if pinned.len > 0:
    for i, s in all:
      if s.id == pinned: return i
  var kept = -1
  var first = -1
  for i, s in all:
    if s.id == last: kept = i
    if s.playing and first < 0: first = i
  result = if kept >= 0 and all[kept].playing: kept
           elif first >= 0: first
           elif kept >= 0: kept
           elif all.len > 0: 0
           else: -1

proc ownButtons*(actions: openArray[tuple[id, label: string]]): seq[tuple[id, name: string]] =
  ## The playing app's buttons to show beside the player's own: its session's (a like, a
  ## shuffle); with none of those, its notification's ("n:0"...) that are not play, pause, next
  ## or previous again. Three at most.
  for a in actions:
    if not a.id.startsWith("n:"): result.add (a.id, a.label)
  if result.len == 0:
    for a in actions:
      let l = a.label.toLowerAscii
      var again = false
      for w in ["play", "pause", "next", "prev", "skip", "stop", "rewind", "forward"]:
        if w in l: again = true
      if not again: result.add (a.id, a.label)
  if result.len > 3: result.setLen 3

# ---- the made-up player (off Android) --------------------------------------------------------

type DemoTrack = tuple[title, artist: string; durMs: int]

const DemoTracks: array[3, DemoTrack] = [
  ("Harbour Lights", "The Night Ferries", 214_000),
  ("Paper Lanterns", "Salt & Cedar", 187_000),
  ("Slow Orbit", "Mina Quartet", 251_000)]

var
  demoTrack = 0
  demoPlaying = true
  demoPos = 42_000.0
  demoAt = epochTime()
  demoVol = 9
  demoArt* = ""            ## a picture file to show as the artwork (NOWPLAYING_ART)
  demoArts*: seq[string]   ## ... one a track, when there are several (apart by commas)
  demoTitle* = ""          ## ... the second track's title (NOWPLAYING_TITLE: a long one, to see it go by)
  demoAppIcon* = ""        ## ... as the playing app's icon (NOWPLAYING_APPICON)
  demoExtras*: seq[string] ## ... as its own buttons (NOWPLAYING_EXTRAS, apart by commas)

proc demoSeek*(ms: int) =
  ## The made-up player at `ms` of its track (to see a track end).
  demoPos = float(ms)
  demoAt = epochTime()

proc demoTick() =
  let now = epochTime()
  if demoPlaying:
    demoPos += (now - demoAt) * 1000
    if demoPos >= float(DemoTracks[demoTrack].durMs):
      demoTrack = (demoTrack + 1) mod DemoTracks.len
      demoPos = 0
  demoAt = now

proc demoState(): NowPlaying =
  demoTick()
  let t = DemoTracks[demoTrack]
  result = NowPlaying(access: true, has: true, pkg: "demo", app: "Demo", title: t.title,
             artist: t.artist, playing: demoPlaying, posMs: int(demoPos), durMs: t.durMs,
             vol: demoVol, volMax: 15, canNext: true, canPrev: true, canSeek: true,
             at: epochTime())
  if demoTitle.len > 0 and demoTrack == 1: result.title = demoTitle
  for i, p in demoExtras: result.extras.add ("demo" & $i, "Button " & $(i + 1))
  result.artKey = "demo:" & $demoTrack
  result.iconKey = "demo"

# ---- what plays ------------------------------------------------------------------------------

var
  shownId = ""                 # the session shown last
  pinnedId = ""                # the one the user chose to see
  seenIds: seq[string]         # the sessions there, the last time read
  seenApps: seq[string]

  demoOn* = getEnv("NOWPLAYING_DEMO").len > 0    ## the made-up player shown

proc sources*(): int =
  ## How many apps have media to show.
  seenIds.len

proc nextSource*() =
  ## The next app's media shown, and kept to while it is there.
  if seenIds.len < 2: return
  var i = seenIds.find(shownId)
  i = (i + 1) mod seenIds.len
  pinnedId = seenIds[i]
  shownId = pinnedId

proc readNowPlaying*(): NowPlaying =
  if demoOn: return demoState()
  result.at = epochTime()
  result.access = canSeeSessions()
  if not result.access: return
  let all = mediaSessions()
  seenIds.setLen 0
  seenApps.setLen 0
  for s in all:
    seenIds.add s.id
    seenApps.add s.app
  let i = choose(all, shownId, pinnedId)
  if i < 0:
    if not onAndroid() and getEnv("NOWPLAYING_REAL").len == 0:
      # (a desktop with nothing playing: the made-up player, to see and test the app)
      demoOn = true
      result = demoState()
    return
  let s = all[i]
  shownId = s.id
  result = NowPlaying(access: true, has: true, pkg: s.id, app: s.app, title: s.title,
             artist: s.artist, album: s.album, playing: s.playing, posMs: s.positionMs,
             durMs: s.durationMs, vol: s.volume, volMax: (if s.canSetVolume: s.volumeMax else: 0),
             canNext: s.canNext, canPrev: s.canPrevious, canSeek: s.canSeek,
             extras: ownButtons(s.actions), at: s.readAt, speed: s.speed, sess: s)
  # (the kit's stamp of its picture in the key: asked again the moment the picture changes)
  result.artKey = s.id & "\x1f" & s.title & "\x1f" & s.album & "\x1f" & s.artUrl & "\x1f" & $s.artStamp
  result.iconKey = s.id
  for e in result.extras: result.iconKey.add "\x1f" & e.id

# ---- its pictures: asked off the frame (a picture may be on the web), taken when they come ----

var
  picLock: Lock
  picDone: seq[Pictures]       # guarded by picLock: what came
initLock(picLock)

proc askPictures*(n: NowPlaying; art, icons: bool) =
  ## The session's artwork (`art`) and its app's and buttons' icons (`icons`), asked for:
  ## `takePictures` gives them once they came, by `n.artKey` and `n.iconKey`.
  if n.pkg == "demo":
    if art:
      withLock picLock:
        picDone.add Pictures(key: n.artKey, files: true,
          art: (if demoArts.len > 0: demoArts[demoTrack mod demoArts.len] else: demoArt))
    if icons:
      withLock picLock:
        picDone.add Pictures(key: n.iconKey, files: true, appIcon: demoAppIcon, extras: demoExtras)
    return
  let s = n.sess
  let artKey = n.artKey
  let iconKey = n.iconKey
  let ids = block:
    var r: seq[string]
    for e in n.extras: r.add e.id
    r
  offFrame("system: session pictures", proc () =
    {.cast(gcsafe).}:
      if art:
        var p = Pictures(key: artKey, art: sessionArt(s))
        withLock picLock: picDone.add move(p)
      if icons:
        var p = Pictures(key: iconKey, appIcon: sessionAppIcon(s))
        for id in ids: p.extras.add sessionActionIcon(s, id)
        withLock picLock: picDone.add move(p))

proc takePictures*(): seq[Pictures] =
  ## The pictures that came since it was last asked.
  withLock picLock: swap(result, picDone)

# ---- its buttons -----------------------------------------------------------------------------

proc mediaCommand*(n: NowPlaying; what: string; arg = 0) =
  ## toggle, play, pause, next, prev, seek (ms), vol (level), open (the app that plays).
  if n.pkg != "demo":
    if not n.has: return
    case what
    of "toggle": pressSession(n.sess, mkPlayPause)
    of "play": pressSession(n.sess, mkPlay)
    of "pause": pressSession(n.sess, mkPause)
    of "next": pressSession(n.sess, mkNext)
    of "prev": pressSession(n.sess, mkPrevious)
    of "seek": pressSession(n.sess, mkSeekTo, arg)
    of "vol": setSessionVolume(n.sess, arg)
    of "open": openSessionApp(n.sess)
    else: discard
    return
  demoTick()
  case what
  of "toggle": demoPlaying = not demoPlaying
  of "play": demoPlaying = true
  of "pause": demoPlaying = false
  of "next":
    demoTrack = (demoTrack + 1) mod DemoTracks.len
    demoPos = 0
  of "prev":
    if demoPos > 3000: demoPos = 0
    else:
      demoTrack = (demoTrack + DemoTracks.len - 1) mod DemoTracks.len
      demoPos = 0
  of "seek": demoPos = float(clamp(arg, 0, DemoTracks[demoTrack].durMs))
  of "vol": demoVol = clamp(arg, 0, 15)
  else: discard

proc mediaExtra*(n: NowPlaying; id: string) =
  ## Presses one of the playing app's own buttons (`NowPlaying.extras[i].id`).
  if n.pkg != "demo" and n.has: pressSessionAction(n.sess, id)

proc openMediaAccess*() =
  ## Settings, at "Notification access".
  askToSeeSessions()
