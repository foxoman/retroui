# Ramsa TV -- watching and recording: the app's player and the kit's, the guide, records.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- watching, recording ------------------------------------------------------------------------------------------

proc progressOf(c: Chan): float =
  ## How far a film or an episode was watched, 0 .. 1 (0: not begun or not known).
  if c.kind == ckLive or not hasCur(): return 0
  let u = playUrl(sources[srcIdxOf(c)], c, optTs)
  let d = durs.getOrDefault(u)
  if u.len == 0 or d <= 0: return 0
  clamp(positions.getOrDefault(u) / d, 0.0, 1.0)

proc nowOn(c: Chan): string =
  ## (what a channel shows now, where the guide knows)
  if c.tvg.len == 0 or c.tvg notin guide: return ""
  let t = getTime().toUnix
  for p in guide[c.tvg]:
    if p.start <= t and t < p.stop: return p.title

const SlotName = ["a", "b"]

proc useExo(): bool =
  ## The app's own player (ExoPlayer, in the APK's Java) plays: Android, asked for, not failed.
  when defined(android): optExo and not exoBroken
  else: fakeExo

const KitPlayer = defined(android)
  ## (2.7: the kit's own stream player, `retro_exoplayer`'s `streamView`, plays on Android -- the
  ## app's own Java player is gone. The rest of the app asks it by the names it asked its own.)

when KitPlayer:
  var kitTracks: array[2, seq[StreamTrack]]

  proc kitHeaders(ua, rf: string): seq[(string, string)] =
    if ua.len > 0: result.add(("User-Agent", ua))
    if rf.len > 0: result.add(("Referer", rf))

  proc exoCall(what: string; slot = 0; args: varargs[string]): string =
    ## What the app asked of its own player, asked of the kit's.
    let key = SlotName[slot]
    result = "1"
    try:
      case what
      of "Play": streamPlay(key, true)
      of "Pause": streamPlay(key, false)
      of "Seek": streamSeek(key, parseInt(args[0]))
      of "Speed": streamSpeed(key, parseFloat(args[0]))
      of "Volume": streamVolume(key, parseFloat(args[0]))
      of "Close": streamClose(key)
      of "SubsOff": streamTextOff(key)
      of "Track": streamChoose(key, StreamTrack(group: parseInt(args[0]), index: parseInt(args[1])))
      of "Shape": streamShape(key, StreamShape(clamp(parseInt(args[0]), 0, 2)))   # (2.7.1: the kit's own proc, 0.99.10)
      of "Open":                           # (only the next episode opened ahead comes here)
        streamPreload(args[0], key, kitHeaders(args[1], args[2]), light = args[3] == "1",
                      audioLanguage = args[4], textLanguage = args[5])
      else: discard                        # (Full: the app draws the keys)
    except ValueError: discard
else:
  proc exoCall(what: string; slot = 0; args: varargs[string]): string = "1"
    ## (a desktop: the kit's `videoView`, or the tests' pretend player)

when defined(android):
  proc cueLook(): CueStyle =
    ## (2.8) The subtitles' look as the user set it, for the kit to draw them (retro_exoplayer 0.4).
    CueStyle(size: [1.05, 1.3, 1.75][clamp(optSubSize, 0, 2)],
             ink: (if optSubYellow: color(255, 224, 74) else: color(255, 255, 255)),
             plate: withAlpha(color(0, 0, 0), if optSubBg: 150 else: 1))

proc exoClose(slot: int) =
  if exo[slot].url.len > 0 or exo[slot].shown:
    closeGlueView(SlotName[slot])
    discard exoCall("Close", slot)
    exo[slot] = ExoSlot()

proc vidClose() =
  closeVideo("tv")
  exoClose(0)

proc vidPlay(on: bool) =
  if useExo(): discard exoCall(if on: "Play" else: "Pause")
  else: playVideo("tv", on)

proc vidSeek(ms: int) =
  if useExo(): discard exoCall("Seek", 0, $ms)
  else: seekVideo("tv", ms)

proc vidFull(on: bool) =
  if useExo(): discard exoCall("Full", 0, if on: "1" else: "0")
  else: videoFullScreen("tv", on)

proc showVideoRaw(r: Rect; url: string; c: Chan; slot = 0; under = false): VideoEvent =
  ## The picture in `r`: the app's own player where it is used, else the kit's `videoView`.
  if not useExo():
    pushFrame(rect(r.x, r.y, r.w, 0))
    result = videoView(url, height = r.h, w = r.w, autoplay = true, controls = false, key = "tv", title = c.name,
                       under = under and defined(android))
    discard popFrame()
    return
  when not defined(android):
    if fakeExo:
      # (a desktop's tests: a gray picture, a film an hour long, two sounds and three subtitles)
      fill(r, color(34, 44, 58))
      let still = logo(c.logo, big = true)
      if still != nil: coverDraw(r, still)
      exo[slot].url = url
      exo[slot].shown = true
      if exo[slot].tracks.len == 0:
        exo[slot].tracks = "a|0|0|English|1|AAC Stereo;a|1|0|Tamil|0|AAC Stereo;a|2|0|Hindi|0|Dolby Digital 5.1;" &
                           "s|3|0|English|1|;s|4|0|Arabic|0|;s|5|0|English|0|CC"
      let live = c.kind == ckLive
      result = VideoEvent(playing: not plPaused, positionMs: (if live: 0 else: 23_000 + (if plPaused: 0 else: ui.now mod 100_000)),
                          durationMs: if live: 0 else: 3_706_000)
      return
  template e: untyped = exo[slot]
  when KitPlayer:
    if url != e.url:
      e = ExoSlot(url: url)
      e.buffering = true
    e.shown = true
    let sv = streamView(url, r, key = SlotName[slot], headers = kitHeaders(c.ua, c.rf),
                        audioLanguage = optAudioLang, textLanguage = optSubLang, light = optLight,
                        under = under, shape = StreamShape(clamp(plShape, 0, 2)), cues = not under,
                        cueStyle = cueLook(), timeoutMs = 45_000)
    e.ev = VideoEvent(playing: sv.playing, ended: sv.ended, positionMs: sv.positionMs,
                      durationMs: sv.durationMs, error: sv.error)
    e.pos = sv.positionMs
    e.posAt = ui.now
    e.buffering = sv.buffering
    e.vw = sv.width
    e.vh = sv.height
    # (2.6, kit 0.99.7: what the report says of a play -- the sounds no decoder plays, FFmpeg
    # there or not, what a film that shows nothing waits for)
    e.format = sv.format & (if sv.unplayable.len > 0: "  SOUND NOT PLAYABLE: " & sv.unplayable.join(" ") else: "") &
               "  ffmpeg:" & (if sv.ffmpeg: "yes" else: "NO") &
               (if sv.waiting != swNone: "  waiting " & $sv.waiting & " " & $sv.waitedMs & " ms" else: "")
    e.cue = sv.cue
    kitTracks[slot] = sv.tracks
    var ts: seq[string]
    for t in sv.tracks:
      ts.add (if t.audio: "a" else: "s") & "|" & $t.group & "|" & $t.index & "|" & t.name & "|" &
             (if t.chosen: "1" else: "0") & "|" & t.detail & "|" & t.language
    e.tracks = ts.join(";")
    result = e.ev
    return
proc showVideo(r: Rect; url: string; c: Chan; slot = 0; under = false): VideoEvent =
  ## (2.5: the picture, and what its player does noted for a report -- app/diag)
  result = showVideoRaw(r, url, c, slot, under)
  diagPlay(slot, url, c, result)

proc watch(list: openArray[Chan]; at: int) =
  if at < 0 or at >= list.len or not hasCur(): return
  if plOpen and plAt >= 0 and plAt < plList.len and
     (at != plAt or list.len != plList.len or not same(list[0], plList[0])):
    lastList = plList                    # (the channel left: the menu's "Back to" goes there)
    lastAt = plAt
  if not plOpen or list.len != plList.len or (list.len > 0 and not same(list[0], plList[0])): plList = @list
  plAt = at
  plSpeed = 1.0
  plPickB = false
  plOpen = true
  plPaused = false
  plSince = ui.now
  plTs = false
  plErr = ""
  plTitle = ""
  triedBackup = false
  numBuf = ""
  plResumed = false
  epg.setLen(0)
  xtGuide.setLen(0)
  epgAsked = false
  xtGuideAsked = false
  linkAsked = false
  vidClose()
  let c = plList[at]
  let s = sources[srcIdxOf(c)]
  plUrl = playUrl(s, c, optTs)
  plOrig = ""
  if plUrl in variants and not useExo():
    # (the quality found last time: straight to it, no list of qualities asked for first)
    plOrig = plUrl
    plUrl = variants[plOrig]
  else: probe(c, always = true)
  # (the channels before and after: looked at now, so a change to one starts warm)
  if at + 1 < plList.len: probe(plList[at + 1], always = true)
  if at > 0: probe(plList[at - 1], always = true)
  if plUrl.len == 0:
    if s.kind == skPortal and c.id.len > 0:
      let p = bare(s)
      let (base, tok, cmd) = (portalBase, portalToken, c.id)
      if s.id != curId: plErr = "A portal's channel: open its playlist first."
      elif base.len == 0: plErr = "The portal has not answered yet -- refresh the playlist."
      else:
        linkJob = job(proc (): string {.gcsafe.} = portalLink(p, base, tok, cmd))
        linkAsked = true
    else: plErr = "This channel has no address."
  if s.kind == skXtream and c.kind == ckLive and c.id.len > 0:
    let p = bare(s)
    let sid = c.id
    epgJob = job(proc (): seq[Programme] {.gcsafe.} = loadEpg(p, sid))
    epgAsked = true
  var kept = c
  if s.kind == skXtream and c.kind != ckLive: kept.url = plUrl
  # (1.0: an episode of the series whose page is open is kept as the series -- its poster in
  # Watch Again, its page first, the episode to go on with remembered)
  let ofSeries = c.kind == ckSeries and c.ext.len > 0 and infoChan.kind == ckSeries and infoChan.id.len > 0 and
                 epList.len > 0 and epList.len == plList.len and same(epList[0], plList[0])
  if ofSeries:
    lastEps[infoChan.id] = c.id
    seenDay[infoChan.id] = dayNow
    if lastEps.len > 400:
      for k in lastEps.keys:
        lastEps.del(k)
        break
    noteWatched(infoChan)
  elif not c.url.startsWith(recDir()): noteWatched(kept)
  featKey = 0
  # (its picture for the notification: the one kept on the disk, when it is there)
  plArt = ""
  let artOf = if ofSeries and infoChan.logo.len > 8: infoChan.logo else: c.logo
  if artOf.len > 8:
    plArt = cachedPath(artOf)             # (2.8: the kit's own kept file of it, "" when it has none)
  keepScreenOn(true)

proc watchIdx(idx: openArray[int]; at: int) =
  ## A channel of the open playlist, with its neighbors to go along (a part of a long list).
  let a = max(0, at - 250)
  let b = min(idx.len, at + 250)
  var list = newSeqOfCap[Chan](b - a)
  for k in a ..< b: list.add chans[idx[k]]
  watch(list, at - a)

proc askInfo(list: openArray[Chan]; at: int) =
  ## What is known of a film or a series asked for (an Xtream account's own details; else The
  ## Movie Database's, with the user's key), for its card and its page; nothing played yet.
  let profT = profBegin("ramsa: a title asked about")
  defer: profEnd("ramsa: a title asked about", profT)
  let c = list[at]
  infoChan = c
  infoList = @list
  infoAt = at
  info = Info()
  infoAsked = false
  seasonSel = 0
  epList.setLen(0)
  epErr = ""
  epAsked = false
  let s = bare(sources[srcIdxOf(c)])
  if s.kind == skXtream and c.id.len > 0 and c.url.len == 0:
    let id = c.id
    if c.kind == ckSeries:
      epJob = job(proc (): Loaded {.gcsafe.} = loadEpisodes(s, id))
      epAsked = true
    else:
      infoJob = job(proc (): Info {.gcsafe.} = loadVodInfo(s, id))
      infoAsked = true
  elif tmdbKey.strip.len > 0:
    let (key, name, series) = (tmdbKey, c.name, c.kind == ckSeries)
    infoJob = job(proc (): Info {.gcsafe.} = loadTmdb(key, name, series))
    infoAsked = true
  castOn = false
  if s.kind == skXtream and c.id.len > 0 and c.url.len == 0 and tmdbKey.strip.len > 0:
    # (1.2: the account says who plays in it, by name; their pictures and whom they play come
    # from The Movie Database, with the user's key)
    let (key, name, series) = (tmdbKey, c.name, c.kind == ckSeries)
    castJob = job(proc (): Info {.gcsafe.} = loadTmdb(key, name, series))
    castOn = true
  omdbLine = ""
  if omdbKey.strip.len > 0:
    # (1.1: IMDb's and Rotten Tomatoes' ratings, with the user's OMDb key)
    let (key, name, series) = (omdbKey, c.name, c.kind == ckSeries)
    omdbJob = job(proc (): string {.gcsafe.} = loadOmdb(key, name, series))
    omdbOn = true

proc openInfo(list: openArray[Chan]; at: int) =
  ## A film's or a series' page.
  askInfo(list, at)
  pageSince = ui.now
  growX = ui.mx
  growY = ui.my
  go("info")

proc openItem(list: openArray[Chan]; at: int) =
  ## A row tapped: a film or a series opens its page, an episode or a channel plays.
  let c = list[at]
  let record = c.url.len > 0 and c.url.startsWith(recDir())
  if c.kind == ckSeries and c.ext.len > 0:                          # (an episode)
    # (1.0: one not of the open series' page -- kept by an older version -- plays alone: the
    # list beside it is not the channels it was found among)
    if epList.len > 0 and list.len == epList.len and same(list[0], epList[0]): watch(list, at)
    else: watch([c], 0)
  elif c.kind in {ckMovie, ckSeries} and not record: openInfo(list, at)
  else: watch(list, at)

proc closePlayer() =
  if brightSet:
    brightSet = false
    setScreenBrightness(-1)              # (the screen's light as the system has it again)
  plLock = false
  tracksOpen = false
  speedOpen = false
  if plFull:
    plFull = false
    vidFull(false)
  vidClose()
  plOpen = false
  when defined(android):
    if autoPipSet:
      autoPipSet = false
      setAutoPip(false)
  if listDropped:
    # (1.5: the list was let go while the film played, the device short of memory: read again)
    listDropped = false
    loadFor = ""
    startLoad(fresh = false)
  exoClose(1)
  plBUrl = ""
  plPickB = false
  plSoundB = false
  endNowPlaying()
  pausedAway = false
  plPanel = false
  plPanelSet = false
  plWords = ""
  keepScreenOn(false)
  markDirty()

proc startRec(name, url: string; minutes: int) =
  if recOn: return
  var safe = ""
  for ch in name:
    safe.add(if ch in Letters + Digits: ch else: '-')
  let dest = recDir() / (safe[0 ..< min(safe.len, 40)] & "-" & now().format("yyyyMMdd-HHmm") & ".ts")
  try: createDir(recDir())
  except CatchableError: discard
  recJob = recordStream(url, dest, minutes * 60)      # (2.9: the kit's own, 0.99.16 -- HLS, and MPEG-TS as it comes)
  recOn = true
  recName = name
  recSince = ui.now
  recListed = -100_000
  toast("Recording " & name, glyph = nfCircle)

proc recUrlOf(c: Chan): string =
  ## (the address a channel is recorded from: an account's HLS one, whatever plays)
  let s = sources[srcIdxOf(c)]
  if s.kind == skXtream and c.kind == ckLive and c.url.len == 0: playUrl(s, c, false)
  elif c.url.len > 0: c.url
  else: plUrl

proc startRecording(c: Chan) = startRec(c.name, recUrlOf(c), 240)

proc canKeep(c: Chan): bool =
  ## A film or an episode whose file can be kept on the device (1.5): one with an address of
  ## its own that is a file, not a stream of pieces.
  if c.kind == ckLive or not hasCur() or (c.kind == ckSeries and not c.hasExt): return false
  let u = playUrl(sources[srcIdxOf(c)], c, optTs)
  u.startsWith("http") and not isHls(u)

proc dls(): Downloads =
  ## The films being kept (the kit's queue, opened once; what was cut by the app closing goes on).
  if dl == nil:
    dl = openDownloads("films", unmeteredOnly = optWifiOnly)
    dl.showProgress = true
    for it in dl.items:
      if it.state == dsDone: inc dlDone
  dl

proc dlPct(title: string): int =
  ## How far the download of `title` is, in hundredths (-1: it is not being fetched).
  if dl == nil: return -1
  for it in dl.items:
    if it.title == title and it.state != dsDone: return int(it.progressOf * 100)
  -1

proc startDownload(c: Chan) =
  ## The film fetched into the app's own folder, to watch with no network (Library, Downloads).
  if not canKeep(c):
    toast("This one cannot be kept: it is a stream, not a file")
    return
  let title = cleanTitle(c.name).title
  if dlPct(title) >= 0:
    toast(title & " is coming already")
    return
  let url = playUrl(sources[srcIdxOf(c)], c, optTs)
  var safe = ""
  for ch in title:
    safe.add(if ch in Letters + Digits: ch else: '-')
  if safe.len == 0: safe = "film"
  let ext = if c.ext.len in 2 .. 4 and c.ext != "arch": c.ext else: "mp4"
  let dest = recDir() / (safe[0 ..< min(safe.len, 48)] & "-" & now().format("MMdd-HHmm") & "." & ext)
  try: createDir(recDir())
  except CatchableError: discard
  dls().add(url, dest, title)
  if dl.waitingForWifi: toast(title & ": it comes when the device is on Wi-Fi", glyph = nfDownload)
  else: toast("Downloading " & title, glyph = nfDownload)

proc listRecordings() =
  if ui.now - recListed < 3000: return
  recListed = ui.now
  recFiles.setLen(0)
  try:
    for kind, path in walkDir(recDir()):
      if kind == pcFile and not path.endsWith(".part"):
        var coming = false
        if dl != nil:
          for it in dl.items:
            if it.dest == path and it.state != dsDone: coming = true
        if not coming: recFiles.add (path, getFileSize(path))
  except CatchableError: discard
  recFiles.sort(proc (a, b: auto): int = cmp(b.path.extractFilename[^16 .. ^1], a.path.extractFilename[^16 .. ^1]))

proc pollPlayer() =
  # (0.99.35: its parts named in the frame report -- Ramsa TV 2.9.3's log had "ramsa: poll" whole)
  block:
    # (the queue of films being kept: looked at each frame; one done is said, and listed)
    let pt = profBegin("ramsa: poll, downloads")
    defer: profEnd("ramsa: poll, downloads", pt)
    let d = dls()
    d.tick()                             # (2.7: each frame again -- the kit asks the system once a second itself, 0.99.3)
    var done = 0
    var going = false
    for it in d.items:
      if it.state == dsDone: inc done
      elif it.state in {dsRunning, dsWaiting}: going = true
    if done > dlDone:
      toast("Kept in Downloads", glyph = nfCheck)
      recListed = -100_000
      ui.redraw = true
    dlDone = done
    if going: wakeIn(1000)
  let jobsT = profBegin("ramsa: poll, the jobs' answers")
  if linkAsked and linkJob.ended:
    linkAsked = false
    let u = if linkJob.done: linkJob.value else: ""
    if u.len > 0: plUrl = u
    else: plErr = "The portal gave no address for this channel."
    ui.redraw = true
  if epgAsked and epgJob.ended:
    epgAsked = false
    if epgJob.done: epg = epgJob.value
    ui.redraw = true
  if xtGuideAsked and xtGuideJob.ended:
    xtGuideAsked = false
    if xtGuideJob.done: xtGuide = xtGuideJob.value
    ui.redraw = true
  if epAsked and epJob.ended:
    epAsked = false
    if epJob.done:
      epList = epJob.value.channels
      epPlot.clear()
      epLen.clear()
      for i in 0 ..< epList.len:
        if i < epJob.value.epPlot.len and epJob.value.epPlot[i].len > 0: epPlot[epList[i].id] = epJob.value.epPlot[i]
        if i < epJob.value.epLen.len and epJob.value.epLen[i].len > 0: epLen[epList[i].id] = epJob.value.epLen[i]
      epErr = epJob.value.error
      # (the season of the episode watched last, shown first)
      let lastEp = lastEps.getOrDefault(infoChan.id)
      if lastEp.len > 0:
        var seasons: seq[string]
        for e in epList:
          if e.group notin seasons: seasons.add e.group
          if e.id == lastEp: seasonSel = seasons.high
      if epJob.value.about.found or epJob.value.about.poster.len > 0: info = epJob.value.about
    else: epErr = "The episodes did not come."
    epJob = nil
    ui.redraw = true
  if infoAsked and infoJob.ended:
    infoAsked = false
    if infoJob.done:
      let had = info.persons
      info = infoJob.value
      if had.len > 0 and had[0].photo.len > 0: info.persons = had
    ui.redraw = true
  if castOn and castJob.ended and not infoAsked and not epAsked:
    castOn = false
    if castJob.done and castJob.value.persons.len > 0:
      info.persons = castJob.value.persons
      if info.backdrop.len == 0: info.backdrop = castJob.value.backdrop
      if info.trailer.len == 0: info.trailer = castJob.value.trailer
    castJob = nil
    ui.redraw = true
  if orgAsked and orgJob.ended:
    orgAsked = false
    if orgJob.done: org = orgJob.value
    orgJob = nil
    ui.redraw = true
  if dlnaAsked and dlnaJob.ended:
    dlnaAsked = false
    if dlnaJob.done: renderers = dlnaJob.value
    ui.redraw = true
  if dlnaSending and dlnaSend.ended:
    dlnaSending = false
    let e = if dlnaSend.done: dlnaSend.value else: "The TV did not answer."
    if e.len == 0:
      toast("Playing on " & dlnaTo, glyph = nfDesktop)
      if plOpen and not plPaused:
        plPaused = true
        vidPlay(false)
    else: toast(e)
  profEnd("ramsa: poll, the jobs' answers", jobsT)
  # (recordings to come: begun at their time while the app is open)
  if ui.now - timersAt > 5000 and timers.len > 0:
    timersAt = ui.now
    let t = getTime().toUnix
    for i in countdown(timers.high, 0):
      if timers[i].stop <= t:
        timers.delete(i)
        markDirty()
      elif timers[i].start <= t and not recOn:
        startRec(timers[i].name, timers[i].url, int((timers[i].stop - t) div 60) + 1)
        timers.delete(i)
        markDirty()
    wakeIn(5000)
  # (the system's media controls: the notification, a headset, a remote)
  if plOpen:
    let keysT = profBegin("ramsa: poll, media keys")
    defer: profEnd("ramsa: poll, media keys", keysT)
    for k in mediaKeys():
      case k.key
      of mkPlay, mkPause, mkPlayPause:
        plPaused = if k.key == mkPlay: false elif k.key == mkPause: true else: not plPaused
        vidPlay(not plPaused)
      of mkNext:
        if plAt < plList.len - 1: watch(plList, plAt + 1)
      of mkPrevious:
        if plAt > 0: watch(plList, plAt - 1)
      of mkStop: closePlayer()
      else: discard
  if recOn and recJob.ended:
    recOn = false
    recListed = -100_000
    let e = if recJob.done or recJob.error.len == 0: "" else: recJob.error
    if e.len > 0: note("Recording: " & e)
    toast(if e.len == 0: "Recorded: " & recName else: e, glyph = nfFilm)
  if sleepAt > 0:
    if ui.now >= sleepAt:
      sleepAt = 0
      if plOpen: closePlayer()
      toast("Sleep timer: the channel was stopped", glyph = nfMoon)
    else: wakeIn(30_000)
