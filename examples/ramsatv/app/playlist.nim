# Ramsa TV -- the open playlist: loading, its groups and shelves; your channels, blocks, what was watched.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- the open playlist -----------------------------------------------------------------------------------

proc hashPin(pin: string): string = $hash("retrotv-pin:" & pin.strip)

proc lockedGroup(g: string): bool =
  pinHash.len > 0 and (curId & "|" & g) in lockedGroups

proc lockedChan(c: Chan): bool =
  ## (a channel of a locked group, while the PIN has not been given this time)
  pinHash.len > 0 and not unlocked and lockedGroups.len > 0 and
    lockedGroup(if c.group.len > 0: c.group else: "Other")

template take[T](j: Job[T]): T =
  ## What an ended job returned, taken out of it and not copied (the job is let go after).
  move(cast[ptr T](unsafeAddr j.value)[])

proc snapFile(id: string): string = dataDir(AppKey) / ("home-" & id & ".tsv")

proc titleKey(c: Chan): string = cleanTitle(c.name).title.toLowerAscii
  ## (a title as a thumb remembers it: its plain name, small letters)

proc unwanted(c: Chan): bool {.inline.} = disliked.len > 0 and titleKey(c) in disliked
  ## (given a thumb down: left out of Home's rows)

proc similarTo(w: Chan; limit = 18): seq[Chan] =
  ## Others of a film's or a series' category, the best rated first (1.5: "More Like This",
  ## "Because You Watched", "Because You Liked").
  if w.g == 0 or chans.len == 0: return
  var best: seq[(int, int)]
  var looked = 0
  for n in byGroup.getOrDefault($ord(w.kind) & ":" & w.group):
    if chans[n].hasLogo and cmpNames(chans[n], w) != 0:
      best.add (-int(chans[n].rating), n)
      inc looked
      if looked >= 400: break
  best.sort()
  var seen: HashSet[string]
  for (r, n) in best:
    if result.len >= limit: break
    if not seen.containsOrIncl(chans[n].name.toLowerAscii) and not unwanted(chans[n]): result.add chans[n]

iterator startingWith(low: string): int =
  ## The films and series whose names begin with `low` (small letters), by name: found in the
  ## names' order (`nameOrder`, made with the list) in a few steps.
  var lo = 0
  var hi = nameOrder.len
  while lo < hi:
    let mid = (lo + hi) div 2
    if cmp(chans[nameOrder[mid]].name.toLowerAscii, low) < 0: lo = mid + 1
    else: hi = mid
  var i = lo
  while i < nameOrder.len:
    let n = int(nameOrder[i])
    if n >= chans.len or not chans[n].name.toLowerAscii.startsWith(low): break
    yield n
    inc i

proc rebuildTen() =
  ## The ten best (1.5): the week's most watched that this list has (The Movie Database's, with
  ## the user's key), then its best rated.
  var list: seq[Chan]
  var seen: HashSet[string]
  var fromWeek = 0
  for name in trending:
    if list.len >= 10: break
    let low = name.toLowerAscii
    if low.len < 2: continue
    block look:
      for n in startingWith(low):
        if chans[n].nameStarts(low) and chans[n].hasLogo and not lockedChan(chans[n]):
          if not seen.containsOrIncl(titleKey(chans[n])) and not unwanted(chans[n]):
            list.add chans[n]
            inc fromWeek
          break look
  for c in shelfTop:
    if list.len >= 10: break
    if not seen.containsOrIncl(titleKey(c)): list.add c
  tenTrend = fromWeek >= 3
  rowTen = if list.len >= 6: list else: @[]
  inc viewGen

proc buildRows() =
  ## Home's rows (1.4): the ten best, numbered; a few categories of films and series -- other
  ## ones each day --, each with its best rated first.
  rowGenres.setLen(0)
  brands.setLen(0)
  becauseKey = 0
  likedKey = 0
  moreKey = 0
  hubKey = ""
  rebuildTen()
  block:
    # (the list's largest categories of films and series: a row of brands, each to its own page)
    var big: seq[(int, int, int)]
    for k in [ckMovie, ckSeries]:
      for i in 0 ..< groups[k].len:
        if groups[k][i].count >= 12 and not (lockedGroups.len > 0 and lockedGroup(groups[k][i].name)):
          big.add (-groups[k][i].count, ord(k), i)
    big.sort()
    for (cnt, k, i) in big:
      if brands.len >= 8: break
      let key = $k & ":" & groups[ChanKind(k)][i].name
      var art: Chan
      var bestR = -1
      var looked = 0
      for n in byGroup.getOrDefault(key):
        if chans[n].hasLogo:
          if int(chans[n].rating) > bestR:
            bestR = int(chans[n].rating)
            art = chans[n]
          inc looked
          if looked >= 200: break
      brands.add (groups[ChanKind(k)][i].name, key, -cnt, art)
  for k in [ckMovie, ckSeries]:
    # (the largest categories: four of films, two of series)
    var big: seq[(int, int)]
    for i in 0 ..< groups[k].len:
      if groups[k][i].count >= 8 and not (lockedGroups.len > 0 and lockedGroup(groups[k][i].name)):
        big.add (-groups[k][i].count, i)
    big.sort()
    if big.len > 12: big.setLen(12)
    let want = min(big.len, if k == ckMovie: 4 else: 2)
    for j in 0 ..< want:
      let gi = big[(dayNow + j) mod big.len][1]
      let name = groups[k][gi].name
      let key = $ord(k) & ":" & name
      var best: seq[(int, int)]
      var looked = 0
      for n in byGroup.getOrDefault(key):
        if chans[n].hasLogo:
          best.add (-int(chans[n].rating), n)
          inc looked
          if looked >= 400: break         # (a category of thousands: its first few hundred are enough to choose from)
      best.sort()
      var list: seq[Chan]
      var seen: HashSet[string]
      for (r, n) in best:
        if list.len >= 18: break
        if not seen.containsOrIncl(chans[n].name.toLowerAscii) and not unwanted(chans[n]): list.add chans[n]
      var have = false
      for g in rowGenres:
        if g.key == key: have = true
      if list.len >= 5 and not have: rowGenres.add (name, key, list)

proc saveSnap() =
  ## Home's rows kept on the disk (1.4): the next opening shows them at once, while the whole
  ## list -- a hundred thousand titles, a second or two on a tablet -- is still being read.
  if not hasCur(): return
  var t = "\x01n\t" & $byKind[ckLive].len & "\t" & $byKind[ckMovie].len & "\t" & $byKind[ckSeries].len & "\n"
  proc part(t: var string; name: string; list: seq[Chan]) =
    if list.len == 0: return
    t.add "\x01" & name & "\n"
    t.add toLines(list)
    if not t.endsWith("\n"): t.add "\n"
  part(t, "top", shelfTop)
  part(t, "new", shelfNew)
  part(t, "live", shelfLive)
  part(t, "films", shelfFilms)
  part(t, "shows", shelfShows)
  part(t, "ten", rowTen)
  for g in rowGenres: part(t, "g\t" & g.title & "\t" & g.key, g.list)
  for x in brands: part(t, "t\t" & x.name & "\t" & x.key & "\t" & $x.count, @[x.art])
  let path = snapFile(curId)
  try: writeFile(path, t)
  except CatchableError: discard

proc loadSnap() =
  ## Home's rows as they were kept (`saveSnap`), until the list itself is here.
  snapOn = false
  var t = ""
  try: t = readFile(snapFile(curId))
  except CatchableError: return
  if not t.startsWith("\x01n\t"): return
  var at = 0
  while at < t.len:
    var stop = t.find('\n', at)
    if stop < 0: stop = t.len
    let head = t[at + 1 ..< stop].split('\t')
    var endAt = t.find("\n\x01", stop)
    if endAt < 0: endAt = t.len
    let list = if endAt > stop + 1: fromLines(t[stop + 1 ..< endAt]) else: @[]
    case head[0]
    of "n":
      for k in ChanKind:
        snapCount[k] = (try: parseInt(head[1 + ord(k)]) except CatchableError: 0)
    of "top": shelfTop = list
    of "new": shelfNew = list
    of "live": shelfLive = list
    of "films": shelfFilms = list
    of "shows": shelfShows = list
    of "ten": rowTen = list
    of "g":
      if head.len >= 3: rowGenres.add (head[1], head[2], list)
    of "t":
      if head.len >= 4 and list.len > 0:
        brands.add (head[1], head[2], (try: parseInt(head[3]) except ValueError: 0), list[0])
    else: discard
    at = endAt + 1
  snapOn = true
  featKey = 0
  inc viewGen

type
  PrepEnv = object
    ## (2.8.3) What putting a list in order needs of the app, copied for the worker that does it.
    gone, goneGroups: HashSet[string]    # (channels and groups the user deleted from this list)
    kid: bool                            # (a kids' profile)
    locked: HashSet[string]              # (this list's groups behind the PIN)
    lockedNow: bool                      # (the PIN set and not given this time)
    disliked: HashSet[string]
  Prep = object
    ## A list in order: what `setChannels` made on the drawing thread before 2.8.3.
    rawCount, dayNow: int
    chans: seq[Chan]
    groups: array[ChanKind, seq[tuple[name: string; count: int]]]
    byGroup: Table[string, seq[int]]
    byKind: array[ChanKind, seq[int]]
    shelfMovies, shelfSeries: seq[int]
    shelfFilms, shelfShows, shelfLive, shelfNew, shelfTop: seq[Chan]
    nameOrder: seq[int32]                # (2.9.1: films and series by their names in small letters: `startingWith`)

proc prepEnv(): PrepEnv =
  let i = curIdx()
  if i >= 0:
    result.gone = sources[i].removed.toHashSet
    result.goneGroups = sources[i].hidden.toHashSet
  result.kid = kidProfile()
  if pinHash.len > 0:
    for g in lockedGroups:
      if g.startsWith(curId & "|"): result.locked.incl g[curId.len + 1 .. ^1]
  result.lockedNow = pinHash.len > 0 and not unlocked
  result.disliked = disliked

proc prepChannels(list: sink seq[Chan]; env: PrepEnv): Prep {.gcsafe.} =
  ## The list as it came, less what the user deleted from it; its groups and its shelves made
  ## ready. Touches nothing of the app's: run on a worker (86 000 channels: 25 to 55 ms).
  {.cast(gcsafe).}:
    # (the names the work is written with, here this proc's own -- not the app's)
    var
      rawCount, dayNow: int
      chans: seq[Chan]
      groups: array[ChanKind, seq[tuple[name: string; count: int]]]
      byGroup: Table[string, seq[int]]
      byKind: array[ChanKind, seq[int]]
      shelfMovies, shelfSeries: seq[int]
      shelfFilms, shelfShows, shelfLive, shelfNew, shelfTop: seq[Chan]
    template lockedGroups: untyped = env.locked
    proc lockedGroup(g: string): bool = g in env.locked
    proc lockedChan(c: Chan): bool =
      env.lockedNow and env.locked.len > 0 and (if c.group.len > 0: c.group else: "Other") in env.locked
    proc unwanted(c: Chan): bool = env.disliked.len > 0 and titleKey(c) in env.disliked
    rawCount = list.len
    let gone = env.gone
    let goneGroups = env.goneGroups
    # (1.5: a kids' profile sees the list's children's and family categories only -- when it has some)
    var kidG: Table[int32, bool]
    var kids = false
    if env.kid:
      for c in list:
        if c.g notin kidG:
          let gl = c.group.toLowerAscii
          var yes = false
          for w in ["kid", "child", "cartoon", "anim", "family", "junior", "disney", "\xD8\xA3\xD8\xB7\xD9\x81\xD8\xA7\xD9\x84",
                    "\xD8\xA7\xD8\xB7\xD9\x81\xD8\xA7\xD9\x84", "\xD9\x83\xD8\xB1\xD8\xAA\xD9\x88\xD9\x86"]:
            if w in gl: yes = true
          kidG[c.g] = yes
          if yes: kids = true
    if gone.len == 0 and goneGroups.len == 0 and not kids: chans = list
    else:
      chans = newSeqOfCap[Chan](list.len)
      var hiddenG: Table[int32, bool]      # (a group's name looked up once, not for each channel)
      for c in list:
        if goneGroups.len > 0:
          if c.g notin hiddenG: hiddenG[c.g] = (if c.g != 0: c.group else: "Other") in goneGroups
          if hiddenG[c.g]: continue
        if kids and not kidG.getOrDefault(c.g): continue
        if gone.len > 0 and chanKey(c) in gone: continue
        chans.add c
    byGroup.clear()
    shelfMovies.setLen(0)
    shelfSeries.setLen(0)
    for k in ChanKind:
      groups[k].setLen(0)
      byKind[k].setLen(0)
    var classics: seq[int]
    # (what a group is -- its name, its key, its shelf -- worked out once for each kind and group:
    # 2.8, a text built and searched for every channel before)
    type GroupFacts = object
      key: string
      at: int
      shelf: int                           # 0 none, 1 films, 2 classics, 3 series; -1 locked
    var facts: Table[int, GroupFacts]
    for n in 0 ..< chans.len:
      template c: untyped = chans[n]
      byKind[c.kind].add n
      let fk = ord(c.kind) shl 24 or int(c.g)
      if fk notin facts:
        let g = if c.g != 0: c.group else: "Other"
        let gl = g.toLowerAscii
        var f = GroupFacts(key: $ord(c.kind) & ":" & g, at: groups[c.kind].len)
        f.shelf =
          if lockedGroups.len > 0 and lockedGroup(g): -1
          elif c.kind == ckMovie or "movie" in gl or "cinema" in gl or "film" in gl: 1
          elif "classic" in gl: 2
          elif c.kind == ckSeries or "series" in gl or "show" in gl: 3
          else: 0
        if f.key in byGroup:               # (two numbers, one name: "" and "Other")
          for k, x in groups[c.kind]:
            if x[0] == g: f.at = k
        else:
          byGroup[f.key] = @[]
          groups[c.kind].add (g, 0)
        facts[fk] = f
      let f = addr facts[fk]
      case f.shelf
      of 1:
        if shelfMovies.len < 24: shelfMovies.add n
      of 2:
        if classics.len < 24: classics.add n
      of 3:
        if shelfSeries.len < 24: shelfSeries.add n
      else: discard
      byGroup[f.key].add n
      inc groups[c.kind][f.at].count
    for n in classics:                     # (classic films after the film channels, to fill the shelf)
      if shelfMovies.len < 24: shelfMovies.add n
    shelfFilms.setLen(0)
    shelfShows.setLen(0)
    shelfLive.setLen(0)
    var seenGroup: Table[string, int]
    for n in byKind[ckLive]:
      # (a few of each group, so the shelf shows the list's breadth)
      if shelfLive.len >= 24: break
      let c = chans[n]
      if c.logo.len > 8 and seenGroup.getOrDefault(c.group) < 3 and not (lockedGroups.len > 0 and lockedGroup(c.group)):
        seenGroup[c.group] = seenGroup.getOrDefault(c.group) + 1
        shelfLive.add c
    for n in shelfMovies: shelfFilms.add chans[n]
    dayNow = int(dayOf(int64(epochTime())))
    block:
      # (what the account added in the last two weeks, the newest first)
      var fresh: seq[(int, int)]
      for k in [ckMovie, ckSeries]:
        for n in byKind[k]:
          let a = int(chans[n].added)
          if a > 0 and dayNow - a <= 14 and a <= dayNow + 1: fresh.add (-a, n)
      fresh.sort()
      shelfNew.setLen(0)
      var seen: HashSet[string]            # (a film listed under four categories is one film: shown once)
      for (a, n) in fresh:
        if shelfNew.len >= 30: break
        if not lockedChan(chans[n]) and not seen.containsOrIncl(chans[n].name.toLowerAscii) and not unwanted(chans[n]): shelfNew.add chans[n]
    block:
      # (the best rated, the newest first among equals)
      var best: seq[(int, int, int)]
      for k in [ckMovie, ckSeries]:
        for n in byKind[k]:
          if chans[n].rating >= 72 and chans[n].hasLogo: best.add (-int(chans[n].rating), -int(chans[n].added), n)
      best.sort()
      shelfTop.setLen(0)
      var seen: HashSet[string]
      for (r, a, n) in best:
        if shelfTop.len >= 30: break
        if not lockedChan(chans[n]) and not seen.containsOrIncl(chans[n].name.toLowerAscii) and not unwanted(chans[n]): shelfTop.add chans[n]
    for n in shelfSeries: shelfShows.add chans[n]
    # (2.9.1: the films and series in the order of their names: a name looked for at the start of
    # the list's -- the week's most watched, someone's other films -- is found in a few steps;
    # each was a pass over all of them before, 240 ms of a person's page on a tablet)
    var named: seq[(string, int32)]
    for k in [ckMovie, ckSeries]:
      for n in byKind[k]: named.add (chans[n].name.toLowerAscii, int32(n))
    named.sort()
    var nameOrder = newSeq[int32](named.len)
    for i in 0 ..< named.len: nameOrder[i] = named[i][1]
    named.setLen(0)
    result = Prep(rawCount: rawCount, dayNow: dayNow, nameOrder: move nameOrder, chans: move chans, groups: move groups, byGroup: move byGroup,
                  byKind: move byKind, shelfMovies: move shelfMovies, shelfSeries: move shelfSeries,
                  shelfFilms: move shelfFilms, shelfShows: move shelfShows, shelfLive: move shelfLive,
                  shelfNew: move shelfNew, shelfTop: move shelfTop)

var
  rowsDue = false                        # (Home's rows to make again, at the next still moment)
  rowsDueAt = 0
  prepJob: Job[Prep]                     # (a list being put in order on a worker)
  prepThen: proc () {.closure.}          # (what follows once it is the app's list)
  prepFor = ""
  prepHeldAt = 0

proc makeRows() =
  block:
    let pt = profBegin("ramsa: list, Home's rows")
    buildRows()
    profEnd("ramsa: list, Home's rows", pt)
  if chans.len > 0:
    snapOn = false
    let pt = profBegin("ramsa: list, Home kept")
    saveSnap()
    profEnd("ramsa: list, Home kept", pt)

proc applyPrep(p: sink Prep; rowsNow: bool) =
  ## A list put in order becomes the app's: moved in, nothing copied.
  inc viewGen
  var old = move chans
  rawCount = p.rawCount
  dayNow = p.dayNow
  chans = move p.chans
  groups = move p.groups
  byGroup = move p.byGroup
  byKind = move p.byKind
  shelfMovies = move p.shelfMovies
  shelfSeries = move p.shelfSeries
  shelfFilms = move p.shelfFilms
  shelfShows = move p.shelfShows
  shelfLive = move p.shelfLive
  shelfNew = move p.shelfNew
  shelfTop = move p.shelfTop
  nameOrder = move p.nameOrder
  if old.len > 4000:
    # (the list before it let go of on a worker: 80 000 channels freed is milliseconds too)
    discard job(proc (): int {.gcsafe.} =
      old.setLen(0)
      0)
  let i = curIdx()
  if i >= 0 and chans.len > 0: sources[i].count = chans.len
  featKey = 0
  if rowsNow: makeRows()
  else:
    rowsDue = true
    rowsDueAt = ui.now
  foundFor = "\x01"
  viewKey = "\x01"
  plFoundFor = "\x01"
  ui.redraw = true

proc setChannels(list: sink seq[Chan]) =
  ## The app's list, now (a short one, or what the user just changed and must see at once).
  let pt = profBegin("ramsa: list, groups and shelves")
  var p = prepChannels(list, prepEnv())
  profEnd("ramsa: list, groups and shelves", pt)
  prepJob = nil
  prepThen = nil
  applyPrep(move p, rowsNow = true)

proc setChannelsLater(list: sink seq[Chan]; then: proc () {.closure.} = nil) =
  ## (2.8.3) The app's list, put in order on a worker and taken in when it is ready and no page
  ## is moving; `then` after. A short one at once.
  if list.len < 4000:
    setChannels(list)
    if then != nil: then()
    return
  let env = prepEnv()
  prepFor = curId
  prepThen = then
  prepHeldAt = 0
  prepJob = job(proc (): Prep {.gcsafe.} = prepChannels(list, env))

proc pollPrep(): bool =
  ## True while a list is being put in order or waits to be taken in: nothing else of the
  ## loading goes on meanwhile.
  if rowsDue and (not pageMoving() or ui.now - rowsDueAt > 6000):
    rowsDue = false
    makeRows()
    inc viewGen
  if prepJob == nil: return false
  if not prepJob.ended:
    wakeIn(30)
    return true
  if pageMoving():                       # (taking it in draws the page again: at a still moment)
    if prepHeldAt == 0: prepHeldAt = ui.now
    if ui.now - prepHeldAt < 6000:
      wakeIn(120)
      return true
  let then = prepThen
  let ok = prepJob.done and prepFor == curId
  if ok:
    let pt = profBegin("ramsa: list taken in")
    applyPrep(take(prepJob), rowsNow = false)
    profEnd("ramsa: list taken in", pt)
  prepJob = nil
  prepThen = nil
  if ok and then != nil: then()
  false

proc askGuide() =
  ## The guide of the open playlist (an M3U's: its XMLTV link), once a session and after a refresh.
  let i = curIdx()
  if i < 0 or sources[i].guide.strip.len == 0 or guideAsked: return
  var want: seq[string]
  for c in chans:
    if c.kind == ckLive and c.tvg.len > 0: want.add c.tvg
  if want.len == 0: return
  let url = sources[i].guide.strip
  guideJob = job(proc (): Table[string, seq[Programme]] {.gcsafe.} = loadGuide(url, want))
  guideAsked = true
  guideFor = curId

proc xtJob(s: Source; kind: ChanKind): Job[Loaded] =
  ## One part of an account asked for on a worker. A proc of its own, so each job has its own
  ## `kind`: started in a loop (before 2.8.1) the three shared the loop's -- and, started a
  ## moment late, could all ask for the last one: Series three times, Live TV and Movies never.
  job(proc (): Loaded {.gcsafe.} = loadXtreamKind(s, kind))

proc fetchNow() =
  let i = curIdx()
  if i < 0 or loadStage >= 2: return
  var s = bare(sources[i])
  if chans.len == 0:                         # (nothing kept: the whole list, not "changed since?")
    s.etag = ""
    s.modified = ""
  loadErr = ""
  if s.kind == skXtream:
    # (live channels, films and series asked for side by side: each shows as it comes)
    for k in ChanKind: xtJobs[k] = xtJob(s, k)
    xtPending = {ckLive, ckMovie, ckSeries}
    xtGot = {}
    xtTried = {}
    xtAgain = {}
    for k in ChanKind: xtErr[k] = ""
    loadStage = 3
    return
  let dest = cacheFile(s.id)
  let dir = dataDir(AppKey)
  loadJob = job(proc (): Loaded {.gcsafe.} =
    result = loadSource(s)
    if result.error.len == 0 and not result.same:   # (kept at once, on the worker)
      try:
        createDir(dir)
        writeFile(dest, toLines(result.channels))
      except CatchableError: discard)
  loadStage = 2

var xtHeldAt = 0

proc pollXtream() =
  ## The account's parts as they come: each put in the place of what was kept of its kind.
  # (2.5.5: a part that came while a page moves under a finger waits for the finger, fifteen
  # seconds at most -- each one is the whole list put together again, 50 to 190 ms)
  block:
    var any = false
    for k in ChanKind:
      if k in xtPending and xtJobs[k].ended: any = true
    if any and pageMoving():
      if xtHeldAt == 0: xtHeldAt = ui.now
      if ui.now - xtHeldAt < 15_000:
        wakeIn(150)
        return
    if any and xtHeldAt != 0:
      diagEvent("a part of the account waited " & $(ui.now - xtHeldAt) & " ms for the finger")
      xtHeldAt = 0
  var came = false
  var started = false
  for k in ChanKind:
    if k in xtPending and xtJobs[k].ended:
      xtPending.excl k
      let ok = xtJobs[k].done and (xtJobs[k].value.error.len == 0 or xtJobs[k].value.channels.len > 0)
      if k == ckLive and xtJobs[k].done and xtJobs[k].value.info.len > 0: loadInfo = xtJobs[k].value.info
      if ok: xtErr[k] = ""
      else:
        # (2.8.1: a part that did not come is said -- in the log, on Home, in Channels where it
        # would be -- and asked for once more, alone: some servers answer one ask at a time)
        let why = if xtJobs[k].done: xtJobs[k].value.error else: KindNames[k] & ": the account could not be loaded."
        note("Account: " & why)
        if k notin xtTried:
          xtTried.incl k
          xtAgain.incl k
        else: xtErr[k] = why
      if ok and loadFor == curId:
        # (the part that came and the two others, moved into the new list: nothing copied)
        var part = move(cast[ptr Loaded](unsafeAddr xtJobs[k].value)[].channels)
        var merged = newSeqOfCap[Chan](chans.len + part.len)
        for kk in ChanKind:
          if kk == k:
            for c in part.mitems: merged.add move(c)
          else:
            # (2.8.3: copied, not moved -- the list shown stays whole while the new one is put
            # in order on a worker)
            for n in byKind[kk]: merged.add chans[n]
        setChannelsLater(move merged)
        xtGot.incl k
        came = true
        started = true
      xtJobs[k] = nil                    # (its list is in `chans` now: not kept a second time)
      if started: break                  # (the next part once this one is the app's list)
  if started:
    ui.redraw = true
    return
  if xtPending.card == 0 and xtAgain.card > 0 and hasCur() and loadFor == curId:
    for k in ChanKind:
      if k in xtAgain:
        xtAgain.excl k
        xtJobs[k] = xtJob(bare(sources[curIdx()]), k)
        xtPending.incl k
        break
    return
  if xtPending.card == 0:
    loadStage = 0
    var whys: seq[string]
    for k in ChanKind:
      if xtErr[k].len > 0: whys.add xtErr[k]
    if whys.len > 0: loadErr = whys.join("\n")
    if xtGot.card > 0 and hasCur() and loadFor == curId:
      sources[curIdx()].updated = getTime().toUnix
      markDirty()
      # (2.8.2: the list's text made on the worker too, from a copy of the list -- made here it
      # was 130 ms of the drawing thread for 86 000 channels, the longest frame of a report)
      let pt = profBegin("ramsa: list, copied to keep")
      var copy = chans
      profEnd("ramsa: list, copied to keep", pt)
      let dest = cacheFile(curId)
      let dir = dataDir(AppKey)
      discard job(proc (): int {.gcsafe.} =
        try:
          let text = toLines(copy)
          createDir(dir)
          writeFile(dest, text)
        except CatchableError: discard)
    discard job(proc (): int {.gcsafe.} =       # (2.9.1: 10 to 13 ms of the drawing thread before)
      {.cast(gcsafe).}: trimHeap()
      0)
  if came: ui.redraw = true

proc startLoad(fresh: bool) =
  ## The open playlist: what was kept of it first (read on a worker), then -- asked for, or
  ## nothing kept -- fetched again.
  let i = curIdx()
  if i < 0: return
  if loadFor != curId:
    loadFor = curId
    loadErr = ""
    loadInfo = ""
    portalToken = ""
    guide.clear()
    guideAsked = false
    setChannels(@[])
    loadSnap()
    wantFresh = fresh
    let path = cacheFile(curId)
    cacheJob = job(proc (): seq[Chan] {.gcsafe.} =
      try: result = fromLines(readFile(path))
      except CatchableError: discard)
    loadStage = 1
  elif fresh: fetchNow()

proc loading(): bool = loadStage != 0 or prepJob != nil

proc due(s: Source): bool =
  ## (the list is old enough to be asked for again by itself)
  optRefresh >= 2 and getTime().toUnix - s.updated > RefreshSecs[optRefresh]

proc pollLoad() =
  if pollPrep(): return                  # (2.8.3: a list being put in order on a worker, or waiting to be taken in)
  if loadStage == 1 and cacheJob.ended:
    loadStage = 0
    if loadFor == curId and hasCur():
      let after = proc () =
        trimHeap()
        if not hasCur(): return
        let s = sources[curIdx()]
        if wantFresh or chans.len == 0 or s.kind == skPortal or due(s): fetchNow()
        else: askGuide()
      if cacheJob.done:
        var kept = take(cacheJob)
        cacheJob = nil                   # (2.7: a job keeps what it returned -- the whole list twice)
        setChannelsLater(move kept, after)   # (2.8.3: put in order on a worker; what follows, after)
      else:
        cacheJob = nil
        after()
  elif loadStage == 3: pollXtream()
  elif loadStage == 2 and loadJob.ended:
    loadStage = 0
    if loadFor != curId or not hasCur():
      loadJob = nil
      return
    if loadJob.done:
      template v: untyped = loadJob.value
      if v.same:
        sources[curIdx()].updated = getTime().toUnix   # (not changed: what is kept stands)
        markDirty()
        askGuide()
      elif v.error.len == 0:
        let i = curIdx()
        sources[i].updated = getTime().toUnix
        if sources[i].guide.len == 0 and v.guide.len > 0: sources[i].guide = v.guide
        sources[i].etag = v.etag
        sources[i].modified = v.modified
        loadInfo = v.info
        portalToken = v.token
        portalBase = v.base
        markDirty()
        setChannelsLater(move(cast[ptr Loaded](unsafeAddr loadJob.value)[].channels), proc () =
          guideAsked = false
          askGuide())
      else:
        loadErr = v.error
        note("Playlist: " & v.error)
    else:
      loadErr = "The playlist could not be loaded."
      note("Playlist: " & loadJob.error)
    loadJob = nil
    trimHeap()
    ui.redraw = true
  if guideAsked and guideJob.ended and guideFor == curId and guide.len == 0:
    if guideJob.done:
      let pt = profBegin("ramsa: guide taken")
      guide = take(guideJob)
      profEnd("ramsa: guide taken", pt)
    guideJob = nil
    guideFor = ""
    trimHeap()
    ui.redraw = true
  # (a list old enough: asked for again while the app is open)
  if ui.now - checkedAt > 60_000:
    checkedAt = ui.now
    if hasCur() and not loading() and not plOpen and due(sources[curIdx()]): fetchNow()

proc resetAll() =
  ## Everything read from the kept file let go, and the file read again (another profile, a
  ## backup brought back).
  sources.setLen(0)
  blocks.setLen(0)
  timers.setLen(0)
  lockedGroups.setLen(0)
  positions.clear()
  durs.clear()
  variants.clear()
  liked.clear()
  disliked.clear()
  likedLast = Chan()
  intros.clear()
  seenDay.clear()
  lastEps.clear()
  curId = ""
  pinHash = ""
  load()
  loadFor = ""
  unlocked = false
  tab = 0
  nav = initPages("home")
  if sources.len > 0:
    if not hasCur(): curId = sources[0].id
    startLoad(fresh = false)
  else: setChannels(@[])

proc switchProfile(id: string) =
  ## Another person's stars, blocks and history (a kids' profile is left only with the PIN).
  if id == profile: return
  if kidProfile() and pinHash.len > 0 and not unlocked:
    pinThen = "profile:" & id
    pinNew = false
    pinText = ""
    pinOpen = true
    focusFirstText(inDialog = true)
    return
  save()
  profile = id
  saveProfiles()
  resetAll()
  whoOpen = false
  applyColors()
  applyLanguage()
  toast("Profile: " & (if id.len == 0: "Main" else: (block:
    var n = ""
    for p in profiles:
      if p.id == id: n = p.name
    n)))

proc newProfile(name: string) =
  ## A profile begun from this one: its playlists, its settings and its PIN, none of its
  ## stars, blocks or history.
  save()
  let id = $getTime().toUnix
  try:
    var j = parseJson(readFile(keepFile()))
    for s in j{"sources"}.getElems:
      s["favs"] = newJArray()
      s["recent"] = newJArray()
    j["blocks"] = newJArray()
    j["positions"] = newJObject()
    j["durs"] = newJObject()
    j["timers"] = newJArray()
    writeFile(dataDir(AppKey) / ("ramsatv-" & id & ".json"), $j)
  except CatchableError:
    toast("The profile could not be made")
    return
  profiles.add (id, name, false)
  switchProfile(id)

proc setTab(i: int) =
  ## One of the app's places, at its first page (Settings: after the PIN, where there is one).
  if i == 3 and pinHash.len > 0 and not unlocked:
    pinThen = "tab:3"
    pinNew = false
    pinText = ""
    pinOpen = true
    focusFirstText(inDialog = true)
    return
  tab = i
  nav = initPages(Roots[i])
  filter = ""

proc go(page: string) =
  ## A page opened -- after the PIN, where the parental lock guards it.
  let guarded = page == "settings" or page == "sources" or
                (page.startsWith("list:") and page.len > 7 and lockedGroup(page[7 .. ^1]))
  if guarded and pinHash.len > 0 and not unlocked:
    pinThen = page
    pinNew = false
    pinText = ""
    pinOpen = true
    focusFirstText(inDialog = true)
  else: nav.push(page)

proc open(id: string; fresh = false) =
  curId = id
  tab = 0
  nav = initPages("home")
  words = ""
  markDirty()
  startLoad(fresh)

proc addSource(s: Source) =
  var src = s
  src.id = $getTime().toUnix & $(sources.len + 1)
  if src.name.strip.len == 0:
    src.name = case src.kind
               of skXtream: src.user & " @ " & cleanBase(src.url).replace("http://", "").replace("https://", "")
               of skFile: src.url.extractFilename
               else: cleanBase(src.url).replace("http://", "").replace("https://", "")
  sources.add src
  open(src.id, fresh = true)

proc removeSource(id: string) =
  for i in 0 ..< sources.len:
    template s: untyped = sources[i]
    if s.id == id:
      sources.delete(i)
      try: removeFile(cacheFile(id))
      except CatchableError: discard
      break
  if curId == id:
    loadFor = ""
    curId = ""
    setChannels(@[])
    if sources.len > 0: open(sources[0].id)
  markDirty()

# ---- your channels, your blocks, what was watched, what was deleted ---------------------------------------

proc same(a, b: Chan): bool {.inline.} = sameChan(a, b)

proc isFav(c: Chan): bool =
  let i = curIdx()
  if i < 0: return false
  for f in sources[i].favs:
    if same(f, c): return true

proc toggleFav(c: Chan) =
  inc viewGen
  let i = curIdx()
  if i < 0: return
  markDirty()
  for k in 0 ..< sources[i].favs.len:
    template f: untyped = sources[i].favs[k]
    if same(f, c):
      sources[i].favs.delete(k)
      toast("Out of Your Channels")
      return
  sources[i].favs.add c
  toast("Kept in Your Channels", glyph = nfStar)

proc srcIdxOf(c: Chan): int =
  ## The playlist a channel plays with: its own (a block's channel), else the open one.
  if c.src.len > 0:
    for i in 0 ..< sources.len:
      template s: untyped = sources[i]
      if s.id == c.src: return i
  curIdx()

proc addToBlock(b: int; c: Chan) =
  let i = curIdx()
  if i < 0 or b < 0 or b >= blocks.len: return
  for x in blocks[b].items:
    if same(x, c):
      toast("Already in " & blocks[b].name)
      return
  var mine = c
  if mine.src.len == 0: mine.src = curId
  blocks[b].items.add mine
  markDirty()
  toast("Put in " & blocks[b].name, glyph = nfCube)

proc noteWatched(c: Chan) =
  let i = curIdx()
  if i < 0: return
  for k in 0 ..< sources[i].recent.len:
    template f: untyped = sources[i].recent[k]
    if same(f, c):
      sources[i].recent.delete(k)
      break
  sources[i].recent.insert(c, 0)
  if sources[i].recent.len > 30: sources[i].recent.setLen(30)
  markDirty()

proc forgetPlace(c: Chan) =
  inc viewGen
  ## (where a film was left, forgotten with it)
  if not hasCur(): return
  let u = playUrl(sources[srcIdxOf(c)], c, optTs)
  if u.len > 0:
    positions.del(u)
    durs.del(u)

proc forgetWatched(c: Chan) =
  ## One channel out of Recently Watched.
  let i = curIdx()
  if i < 0: return
  for k in 0 ..< sources[i].recent.len:
    template f: untyped = sources[i].recent[k]
    if same(f, c):
      sources[i].recent.delete(k)
      break
  forgetPlace(c)
  markDirty()

proc clearWatched() =
  ## Recently Watched emptied, and where its films were left (2.8).
  let i = curIdx()
  if i < 0: return
  for c in sources[i].recent: forgetPlace(c)
  sources[i].recent.setLen(0)
  markDirty()
  toast("Recently Watched is clear", glyph = nfCheck)

proc deleteChannel(c: Chan) =
  ## Out of the list, and it stays out when the list comes again (Settings brings all back).
  let i = curIdx()
  if i < 0: return
  sources[i].removed.add chanKey(c)
  for n in countdown(chans.high, 0):
    if same(chans[n], c):
      chans.delete(n)
      break
  var rest = move chans
  let raw = rawCount
  setChannels(move rest)
  rawCount = raw
  markDirty()
  toast("Deleted from this playlist")

proc deleteGroup(g: string) =
  let i = curIdx()
  if i < 0: return
  sources[i].hidden.add g
  var rest = move chans
  let raw = rawCount
  setChannels(move rest)
  rawCount = raw
  markDirty()
  toast("The group was deleted from this playlist")
