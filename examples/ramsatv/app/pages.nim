# Ramsa TV -- the pages: Home, Channels, lists, info, guide, recordings, playlists, settings.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- the pages ----------------------------------------------------------------------------------------------------

proc searchAll() =
  let w = words.strip.toLowerAscii
  if w != foundFor:
    foundFor = w
    found.setLen(0)
    foundAt = 0
    foundNear = false
  if foundAt >= chans.len and found.len == 0 and not foundNear and w.len >= 4 and chans.len > 0:
    # (1.1: nothing as typed -- the list gone through once more for names a letter away:
    # "avengrs", "game of throns")
    foundNear = true
    foundAt = 0
  if foundAt < chans.len and foundNear:
    let ws = w.splitWhitespace
    let stop = min(chans.len, foundAt + 12_000)
    for i in foundAt ..< stop:
      var all = true
      for x in ws:
        if not (chans[i].nameHas(x) or fuzzyWord(chans[i].name, x)):
          all = false
          break
      if all and not lockedChan(chans[i]) and found.len < 300: found.add i
    foundAt = stop
    if foundAt < chans.len: wakeIn(0)
  elif foundAt < chans.len:
    # (2.8: a long list is looked through 40,000 titles a frame, so typing never waits for it)
    let ws = w.splitWhitespace
    let stop = min(chans.len, foundAt + 40_000)
    for i in foundAt ..< stop:
      if matches(chans[i], ws) and not lockedChan(chans[i]): found.add i
    foundAt = stop
    if foundAt < chans.len: wakeIn(0)
  # (the other playlists' kept channels: read once, looked through with the same words)
  var ids = ""
  var files: seq[tuple[id, path: string]]
  for s in sources:
    if s.id != curId and s.kind != skPortal:
      ids.add s.id & ","
      files.add (s.id, cacheFile(s.id))
  if ids != othersFor and not othersAsked and files.len > 0:
    othersFor = ids
    othersJob = job(proc (): seq[Chan] {.gcsafe.} = loadOthers(files))
    othersAsked = true
  if othersAsked and othersJob.ended:
    othersAsked = false
    if othersJob.done: others = take(othersJob)
    othersJob = nil
    foundFor = "\x01"
    otherFoundFor = "\x01"
    ui.redraw = true
    return
  if w.len >= 2:
    if w != otherFoundFor:
      otherFoundFor = w
      otherFound.setLen(0)
      let ws = w.splitWhitespace
      for n in 0 ..< others.len:
        if matches(others[n], ws):
          otherFound.add n
          if otherFound.len >= 300: break
  else: otherFound.setLen(0)
  if found.len == 0 and otherFound.len == 0:
    if foundAt < chans.len: waiting("Looking for names close to it", h = dp(120))
    else: emptyState(nfSearch, "Nothing matches", detail = "A channel's, a film's or a group's name.")
    return
  if otherFound.len > 0 and found.len == 0: discard
  if foundNear and found.len > 0:
    label("Nothing matches as typed. Close to it:", color = ui.theme.gray)
  let hit = showChans(found.len, proc (i: int): Chan = chans[found[i]], "found")
  if otherFound.len > 0:
    discard section("In Your Other Playlists")
    let oi = otherFound
    let oh = showChans(oi.len, proc (i: int): Chan = others[oi[i]], "others")
    if oh.clicked >= 0:
      var list: seq[Chan]
      for n in oi: list.add others[n]
      openItem(list, oh.clicked)
    elif oh.held >= 0: chanMenuFor(others[oi[oh.held]])
  if hit.clicked >= 0:
    if chans[found[hit.clicked]].kind == ckSeries: openItem([chans[found[hit.clicked]]], 0)
    else: watchIdx(found, hit.clicked)
  elif hit.held >= 0: chanMenuFor(chans[found[hit.held]])

proc agoText(t: int64): string =
  if t <= 0: return "not fetched yet"
  let d = getTime().toUnix - t
  if d < 90: "updated just now"
  elif d < 3600: "updated " & $(d div 60) & " min ago"
  elif d < 48 * 3600: "updated " & $(d div 3600) & " h ago"
  else: "updated " & $(d div 86400) & " days ago"

proc playlistCard(s: Source) =
  ## (the open playlist: a card in the screen's blue -- its name, how many, how fresh; a tap: Playlists)
  let r0 = place(0, dp(92), fill = true)
  let id = idOf("plcard")
  let h = interact(id, r0)
  let r = pressShape(r0, h.down)
  softShadow(r, float(dp(18)), 4)
  roundRectShaded(r, float(dp(18)), color(214, 0, 40), color(96, 0, 22))
  # (a glow that drifts across it while the list is on its way)
  if loading():
    let x = r.x + int(float(r.w) * float((ui.now div 8) mod 200) / 200)
    pushClip(r)
    roundRect(rect(x - dp(40), r.y, dp(80), r.h), float(dp(18)), withAlpha(color(255, 255, 255), 28))
    popClip()
    wakeInShown(r, 30)
  let st = style(bold = true, size = 1.2)
  text(r.x + dp(18), r.y + dp(16), ellipsize(s.name, r.w - dp(60), st), color(255, 255, 255), st)
  let line = if loading(): "Loading..."
             else: $chans.len & " channels  \xC2\xB7  " & agoText(s.updated) &
                   (if loadInfo.len > 0: "  \xC2\xB7  " & loadInfo else: "")
  text(r.x + dp(18), r.y + dp(16) + lineHeight(st) + dp(6), ellipsize(line, r.w - dp(60)),
       color(214, 248, 228))
  text(r.x + r.w - dp(30), r.y + (r.h - FontH) div 2, nfChevronRight, color(214, 248, 228))
  if accessOn: accessNode(arButton, s.name, id = id, r = r0)
  if h.clicked: go("sources")

proc section(title: string; seeAll = false): bool =
  ## A part's heading, "See All" at its end; true when that was tapped.
  let r = place(0, dp(34), fill = true)
  let st = style(bold = true, size = 1.12)
  let shownTitle = tr(title)
  text(if manualRtl: r.x + r.w - dp(2) - textWidth(shownTitle, st) else: r.x + dp(2),
       r.y + (r.h - lineHeight(st)) div 2, shownTitle, ui.theme.text, st)
  if seeAll:
    let lab = if manualRtl: nfChevronLeft & "  " & tr("See All") else: tr("See All") & "  " & nfChevronRight
    let lw = textWidth(lab) + dp(12)
    let lr = rect(if manualRtl: r.x else: r.x + r.w - lw, r.y, lw, r.h)
    let h = interact(idOf("see:" & title), lr)
    text(lr.x + dp(6), r.y + (r.h - FontH) div 2, lab, if h.down: ui.theme.link else: ui.theme.gray)
    if accessOn: accessNode(arButton, "See All " & title, id = idOf("see:" & title), r = lr)
    result = h.clicked

type Slide = tuple[title, line, glyph: string; a, b: Color; pics: seq[string]]

proc ghostKey(id: Id; cx, cy: int; glyph, name: string; tint = color(255, 255, 255)): bool =
  ## A round key of dark glass on a picture (a star, the page of what it is).
  let d = dp(44)
  let r = rect(cx - d div 2, cy - d div 2, d, d)
  let h = interact(id, r)
  disc(float(cx), float(cy), float(d) / 2 * (if h.down: 0.93 else: 1.0), withAlpha(color(40, 40, 44), 220))
  let gs = style(size = 1.15)
  text(cx - textWidth(glyph, gs) div 2, cy - lineHeight(gs) div 2, glyph, tint, gs)
  if accessOn: accessNode(arButton, name, id = id, r = r)
  h.clicked

proc cinemaHero(list: seq[Chan]; tags: seq[string]): tuple[play, info: int] =
  ## Cinema's front of house: one film large -- its own poster, soft and wide behind, sharp in
  ## front --, its name, what it is, Play in red, a star and its page; the next follows after a
  ## while, a dot each. The background is the poster's small picture drawn large (kept once),
  ## the sharp one a single larger picture: a rich front for about a megabyte.
  result = (-1, -1)
  let w = layoutWidth()
  let wide = w >= dp(640)
  let h = if wide: clamp(w * 36 div 100, dp(250), dp(360)) else: clamp(w * 105 div 100, dp(300), dp(470))
  let r0 = place(0, h + dp(22), fill = true)
  let r = rect(r0.x, r0.y, r0.w, h)
  let at = ((ui.now + heroShift) div 8000) mod list.len
  let c = list[at]
  let id = idOf("cinhero")
  let rad = float(dp(20))
  softShadow(r, rad, 5)
  roundRect(r, rad, color(22, 8, 11))
  let soft = logo(c.logo, soft = true)
  # (a phone: the poster itself fills the card, sharp; a tablet: it stands in front of its own
  # soft picture)
  let front = if wide: nil else: logo(c.logo, big = true)
  if front != nil:
    coverDraw(r, front)
    fill(r, withAlpha(color(0, 0, 0), 40))
  elif soft != nil:
    coverDraw(r, soft, loose = true)
    fill(r, withAlpha(color(0, 0, 0), if wide: 150 else: 70))
  # (the room's red from the top, and the picture going into the dark at its foot -- 2.0.9: one
  # shaded fill each, not fifty strips laid one on another at every step of a scroll)
  gradientFill(rect(r.x, r.y, r.w, h * 6 div 10), withAlpha(color(229, 0, 43), 46), withAlpha(color(229, 0, 43), 1))
  let fh = h * (if wide: 50 else: 62) div 100
  gradientFill(rect(r.x, r.y + h - fh, r.w, fh), withAlpha(color(8, 8, 9), 8), withAlpha(color(8, 8, 9), 244))
  # (2.0.4: its trailer, when one plays: on the ground just drawn, under the poster, name and keys)
  let film = bannerOn.len > 0 and bannerFor == cleanTitle(c.name).title and id == idOf("cinhero") and nav.page == "home"
  if film: bannerFilm(r, wide)
  let body = interact(id, r, whole = true)   # (kit 0.99.3: the sound key asked before it is its part)
  var tx = r.x + dp(22)
  var tw = r.w - dp(44)
  if wide:
    # (the poster itself, sharp, standing at the start)
    let ph = h - dp(40)
    let pw = ph * 2 div 3
    let pr = rect(r.x + dp(24), r.y + dp(20), pw, ph)
    let sharp = logo(c.logo, big = true)
    softShadow(pr, float(dp(14)), 5)
    discard sharedRect("p:" & c.name, pr)
    if sharp != nil: coverDraw(pr, sharp)
    else: posterBody(pr, c)
    roundFrame(pr, float(dp(14)), 1, withAlpha(color(255, 255, 255), 40))
    tx = pr.x + pw + dp(28)
    tw = r.x + r.w - dp(24) - tx
  # (its trailer beside them: the name and the line keep to this side of it)
  if film and wide: tw = max(dp(120), min(tw, bannerBox(r, wide).x - tx - dp(14)))
  let ts = style(bold = true, size = if wide: 1.9 else: 1.55)
  let ss = style(size = 0.95)
  let name = ellipsize(c.name, tw, ts)
  let kindLine = (if c.g != 0: c.group else: KindNames[c.kind]) & (if c.kind == ckSeries: "  \xC2\xB7  Series" elif c.kind == ckMovie: "  \xC2\xB7  Film" else: "")
  let line = ellipsize(kindLine, tw - (if c.rating > 0: dp(44) else: 0), ss)
  let keysH = dp(46)
  let blockH = lineHeight(ts) + dp(6) + lineHeight(ss) + dp(16) + keysH
  var y = if wide: r.y + (h - blockH) div 2 + dp(10) else: r.y + h - blockH - dp(20)
  proc startX(wd: int): int = (if wide: tx else: r.x + (r.w - wd) div 2)
  if at < tags.len and tags[at].len > 0:
    # (why it is here: to go on with, the week's, the best rated, new)
    let ns = style(bold = true, size = 0.78)
    let tag = tr(tags[at])
    text(startX(textWidth(tag, ns)), y - lineHeight(ns) - dp(8), tag, color(255, 92, 108), ns)
  text(startX(textWidth(name, ts)), y, name, color(255, 255, 255), ts)
  y += lineHeight(ts) + dp(6)
  block:
    let rw = if c.rating > 0: dp(44) else: 0
    var x = startX(textWidth(line, ss) + rw)
    if c.rating > 0:
      ratingTag(x, y, c.rating)
      x += rw
    text(x, y, line, color(190, 190, 196), ss)
  y += lineHeight(ss) + dp(16)
  # Play, the star, its page
  let ps = style(bold = true)
  let playLab = nfPlay & "   " & tr(if c.kind == ckSeries: "Episodes" elif progressOf(c) in 0.02 .. 0.92: "Go On" else: "Play")
  let pw = textWidth(playLab, ps) + dp(44)
  let rowW = pw + 2 * (dp(44) + dp(12))
  var x = startX(rowW)
  let pr = rect(x, y, pw, keysH)
  let ph = interact(id + 1, pr)
  let pd = pressShape(pr, ph.down)
  roundRectShaded(pd, float(pd.h) / 2, color(240, 12, 54), color(204, 0, 38))
  text(pd.x + (pd.w - textWidth(playLab, ps)) div 2, pd.y + (pd.h - lineHeight(ps)) div 2, playLab, color(255, 255, 255), ps)
  if accessOn: accessNode(arButton, "Play " & c.name, id = id + 1, r = pr)
  x += pw + dp(12) + dp(22)
  let fav = isFav(c)
  if ghostKey(id + 2, x, y + keysH div 2, if fav: nfStar else: nfStarO, "Keep in Your Channels",
              tint = if fav: color(246, 190, 60) else: color(255, 255, 255)): toggleFav(c)
  x += dp(44) + dp(12)
  let infoHit = ghostKey(id + 3, x, y + keysH div 2, nfInfo, "What it is")
  if ph.clicked: result.play = at
  elif infoHit or (body.clicked and heroSwipedAt != ui.now): result.info = at
  # the dots
  let dw = dp(7)
  var dx = r0.x + (r0.w - list.len * (dw + dp(6))) div 2
  for k in 0 ..< list.len:
    if k == at: roundRect(rect(dx - dp(5), r0.y + h + dp(10), dw + dp(10), dw), float(dw) / 2, color(255, 255, 255))
    else: disc(float(dx + dw div 2), float(r0.y + h + dp(10) + dw div 2), float(dw) / 2, color(70, 70, 76))
    dx += dw + dp(6) + (if k == at: dp(10) else: 0)
  wakeInShown(r0, 1000)

proc buildFeatured(recent: seq[Chan]) =
  ## Home's front, a few of each: a film left half watched, the week's most watched that this
  ## list has (The Movie Database's, with the user's key), the list's best rated -- other ones
  ## each day --, what is new; no title twice. Before 1.0 it was only what is new.
  featList.setLen(0)
  featTags.setLen(0)
  var seen: HashSet[string]
  proc put(c: Chan; tag: string) =
    if featList.len < 8 and c.hasLogo and not lockedChan(c) and not seen.containsOrIncl(c.name.toLowerAscii):
      featList.add c
      featTags.add tag
  for c in recent:
    if c.kind == ckMovie and progressOf(c) in 0.02 .. 0.92:
      put(c, "GO ON WATCHING")
      break
  if trending.len > 0:
    # (the week's names looked for at the start of this list's: "Dune: Part Two (2024)")
    var found = 0
    for name in trending:
      if found >= 3: break
      let low = name.toLowerAscii
      block look:
        for n in startingWith(low):
          if chans[n].nameStarts(low):
            let before = featList.len
            put(chans[n], "WATCHED MOST THIS WEEK")
            if featList.len > before: inc found
            break look
  if shelfTop.len > 0:
    let first = (dayNow * 3) mod shelfTop.len
    for k in 0 ..< min(3, shelfTop.len): put(shelfTop[(first + k) mod shelfTop.len], "TOP RATED")
  for k in 0 ..< min(2, shelfNew.len): put(shelfNew[k], "JUST ADDED")
  if featList.len < 3:
    for k in [ckMovie, ckSeries]:
      for n in byKind[k]:
        if featList.len >= 5: break
        put(chans[n], "")

proc placeCards(slides: openArray[Slide]): int =
  ## Cinema: where Home leads -- Live TV, the films, the guide, your channels -- as a row of
  ## dark cards, a sign and two lines each (the banners of the other look, made small). The
  ## one tapped (-1 none).
  result = -1
  if slides.len == 0: return
  let w = layoutWidth()
  let gap = dp(10)
  let cols = clamp(w div dp(210), 2, min(slides.len, 5))
  let n = min(slides.len, if cols >= slides.len: slides.len else: cols * 2)
  let rowsN = (n + cols - 1) div cols
  let cw = (w - (cols - 1) * gap) div cols
  let ch = dp(66)
  let all = place(0, rowsN * (ch + gap) - gap + dp(6), fill = true)
  let base = idOf("placecards")
  for i in 0 ..< n:
    let sl = slides[i]
    let r0 = rect(all.x + (i mod cols) * (cw + gap), all.y + (i div cols) * (ch + gap), cw, ch)
    let h = interact(base + Id(i + 1), r0)
    let r = pressShape(r0, h.down)
    roundRect(r, float(dp(16)), if h.down: color(40, 40, 44) else: color(26, 26, 28))
    roundFrame(r, float(dp(16)), 1, color(40, 40, 44))
    let d = dp(40)
    disc(float(r.x + dp(12) + d div 2), float(r.y + ch div 2), float(d) / 2, mixColor(sl.a, color(20, 20, 22), 0.25))
    let gs = style(size = 1.1)
    text(r.x + dp(12) + (d - textWidth(sl.glyph, gs)) div 2, r.y + (ch - lineHeight(gs)) div 2, sl.glyph, color(255, 255, 255), gs)
    let st = style(bold = true)
    let ss = style(size = 0.85)
    let tx = r.x + dp(12) + d + dp(10)
    let tw = r.x + r.w - dp(10) - tx
    let y = r.y + (ch - lineHeight(st) - lineHeight(ss)) div 2
    text(tx, y, ellipsize(tr(sl.title), tw, st), ui.theme.text, st)
    text(tx, y + lineHeight(st), ellipsize(sl.line, tw, ss), ui.theme.gray, ss)
    if accessOn: accessNode(arButton, sl.title, id = base + Id(i + 1), r = r0)
    if h.clicked: result = i

proc circles(list: openArray[Chan]; key: string): int =
  ## Channels as round logos in a row, their names under them: as many as fit. The one tapped.
  result = -1
  let w = layoutWidth()
  let d = dp(62)
  let gap = dp(14)
  let n = min(list.len, max(1, (w + gap) div (d + gap)))
  let r = place(0, d + FontH + dp(14), fill = true)
  let base = idOf("circles:" & key)
  let st = style(size = 0.85)
  for i in 0 ..< n:
    let c = list[i]
    let cx = r.x + i * (d + gap) + d div 2
    let cy = r.y + d div 2
    let cell = rect(cx - d div 2, r.y, d, r.h)
    let h = interact(base + Id(i + 1), cell)
    let rad = float(d) / 2 * (if h.down: 0.94 else: 1.0)
    let b = logo(c.logo)
    if b != nil:
      disc(float(cx), float(cy), rad, color(246, 248, 247))
      let side = int(rad * 1.24)
      let k = min(side / b.w, side / b.h)
      let (bw, bh) = (int(b.w.float * k), int(b.h.float * k))
      drawBitmap(rect(cx - bw div 2, cy - bh div 2, bw, bh), b)
    else:
      disc(float(cx), float(cy), rad, tintOf(c.name))
      var mark = ""
      for rn in c.name.toRunes:
        mark = ($rn).toUpper
        break
      let ls = style(bold = true, size = 1.3)
      text(cx - textWidth(mark, ls) div 2, cy - lineHeight(ls) div 2, mark, color(255, 255, 255), ls)
    let pg = progressOf(c)
    if pg > 0.01: fill(rect(cell.x + dp(8), r.y + d + dp(2), int(float(d - dp(16)) * pg), dp(3)), ui.theme.select)
    let nm = ellipsize(c.name, d + gap - dp(2), st)
    text(cx - textWidth(nm, st) div 2, r.y + d + dp(7), nm, ui.theme.gray, st)
    if accessOn: accessNode(arButton, c.name, id = base + Id(i + 1), r = cell)
    if h.clicked: result = i

proc playlistCards() =
  ## Your playlists as cards: a picture drawn for each, LIVE on it, its name and how many
  ## channels; a tap opens one, its three dots: refresh, change, remove.
  let w = layoutWidth()
  let cols = clamp(w div dp(190), 2, 4)
  let gap = dp(12)
  let cw = (w - (cols - 1) * gap) div cols
  let ch = dp(132)
  let rowsN = (sources.len + cols - 1) div cols
  let all = place(0, rowsN * (ch + gap), fill = true)
  let base = idOf("plcards")
  for i in 0 ..< sources.len:
    template s: untyped = sources[i]
    let home = rect(all.x + (i mod cols) * (cw + gap), all.y + (i div cols) * (ch + gap), cw, ch)
    let dots = rect(home.x + cw - dp(38), home.y + dp(2), dp(36), dp(36))
    let hd = interact(base + Id(1000 + i), dots)
    let h = interact(base + Id(i + 1), home, whole = true)
    let r = pressShape(home, h.down and not hd.down)
    let t = tintOf(s.name)
    let cur = s.id == curId
    softShadow(r, float(dp(18)), 3)
    roundRectShaded(r, float(dp(18)), mixColor(t, color(30, 30, 33), 0.62), mixColor(t, color(12, 12, 13), 0.90))
    sideClip(r)
    # (a wall of small screens behind, a set in front)
    for k in 0 .. 7:
      let tw = cw div 5
      let tr0 = rect(r.x + (k mod 4) * (tw + dp(6)) + dp(8) + (k div 4) * dp(14), r.y + dp(30) + (k div 4) * dp(34), tw, dp(28))
      roundRect(tr0, float(dp(5)), withAlpha(Tints[(k + i) mod Tints.len], 46))
    let gs = style(size = 2.6)
    text(r.x + (r.w - textWidth(nfDesktop, gs)) div 2, r.y + dp(26), nfDesktop, withAlpha(color(255, 255, 255), 215), gs)
    let fh = r.h * 3 div 5
    for k in 0 ..< 20:
      let y0 = r.y + r.h - fh + k * fh div 20
      let y1 = r.y + r.h - fh + (k + 1) * fh div 20
      fill(rect(r.x, y0, r.w, y1 - y0), withAlpha(color(0, 0, 0), 6 + k * 7))
    popClip()
    sheen(r, float(dp(18)))
    if cur: roundFrame(r, float(dp(18)), 2, ui.theme.select)
    # LIVE, the three dots
    let ps = style(bold = true, size = 0.78)
    let pw = textWidth("LIVE", ps) + dp(20)
    let pr = rect(r.x + dp(10), r.y + dp(10), pw, lineHeight(ps) + dp(4))
    roundRect(pr, float(dp(5)), LiveRed)
    disc(float(pr.x + dp(8)), float(pr.y + pr.h div 2), float(dp(3)), color(255, 255, 255))
    text(pr.x + dp(14), pr.y + dp(2), "LIVE", color(255, 255, 255), ps)
    text(dots.x + (dots.w - textWidth(nfEllipsisV)) div 2, dots.y + (dots.h - FontH) div 2, nfEllipsisV,
         color(255, 255, 255))
    let st = style(bold = true)
    text(r.x + dp(12), r.y + r.h - lineHeight(st) - FontH - dp(12), ellipsize(s.name, r.w - dp(24), st),
         color(255, 255, 255), st)
    let cnt = if cur and loading(): tr("Loading...") elif s.count > 0: $s.count else: ""
    if cnt.len > 0:
      text(r.x + dp(12), r.y + r.h - FontH - dp(9), cnt, ui.theme.link)
      if s.count > 0 and not (cur and loading()):
        text(r.x + dp(12) + textWidth(cnt) + dp(5), r.y + r.h - FontH - dp(9), tr("Channels"), color(200, 220, 208))
    else: text(r.x + dp(12), r.y + r.h - FontH - dp(9), agoText(s.updated), color(200, 220, 208))
    if accessOn: accessNode(arButton, s.name, id = base + Id(i + 1), r = home)
    if hd.clicked or (ui.rpressed and canInput() and mouseIn(home)):
      srcMenuId = s.id
      srcMenuOpen = true
    elif h.clicked and not cur: open(s.id)
    elif h.clicked: setTab(1)

proc blockTiles() =
  var bs: seq[Tile]
  for n in 0 ..< blocks.len:
    template b: untyped = blocks[n]
    bs.add (nfCube, b.name, $b.items.len, tintOf(b.name))
  bs.add (nfPlus, "New Block", "", color(40, 84, 60))
  let bh = tiles(bs, "blocks")
  if bh.clicked == blocks.len:
    nameFor = -1
    nameAdds = false
    nameText = ""
    nameOpen = true
    focusFirstText(inDialog = true)
  elif bh.clicked >= 0: go("block:" & $bh.clicked)
  elif bh.held >= 0 and bh.held < blocks.len:
    blkMenuAt = bh.held
    blkMenuOpen = true

proc trendJobFor(key: string): Job[seq[string]] =
  ## (a proc of its own: its closure in `homePage` made homePage's room every frame)
  job(proc (): seq[string] {.gcsafe.} = loadTrending(key))

proc homePage() =
  ## Home: the banner, what was watched lately, your playlists, the film and series channels.
  if not hasCur():
    emptyState(nfDesktop, "No playlist yet", detail = "Add yours with +, or start with a free one.")
    if bigButton("Playlists"): go("sources")
    return
  template s: untyped = sources[curIdx()]
  if words.strip.len > 0:
    searchAll()
    return
  if others.len > 0 and not othersAsked:   # (the search is over: the other playlists' lists let go)
    others = @[]
    otherFound.setLen(0)
    othersFor = "\x01"
    otherFoundFor = "\x01"
    trimHeap()
  # (Cinema: a film in front -- to go on with, the week's, the best rated, the new --, then the
  # places as a row of cards)
  let fk = int(hash((curId, chans.len, s.recent.len, trending.len))) or 1
  if featKey != fk:
    featKey = fk
    let pt = profBegin("ramsa: home, the front chosen")
    buildFeatured(s.recent)
    profEnd("ramsa: home, the front chosen", pt)
  if featList.len > 0:
    # (kit 0.97: the front is kept as drawn until its film changes -- eight seconds -- or a
    # picture comes; a frame is asked for when the next film is due)
    let (hx, _) = layoutOrigin()
    let (hy, hw) = (layoutY(), layoutWidth())
    block:
      # (2.0.4: a finger slid across the banner: the next title, or the one before)
      let wideH = hw >= dp(640)
      let hh = if wideH: clamp(hw * 36 div 100, dp(250), dp(360)) else: clamp(hw * 105 div 100, dp(300), dp(470))
      let heroR = rect(hx, hy, hw, hh)
      if ui.pressed and canInput() and mouseIn(heroR) and mouseIn(clipRect()):
        heroSwipeX = ui.mx
        heroSwipeY = ui.my
        heroSwiping = true
      if heroSwiping and ui.released:
        heroSwiping = false
        let dx = ui.mx - heroSwipeX
        if abs(dx) > dp(44) and abs(dx) > 2 * abs(ui.my - heroSwipeY) and featList.len > 1:
          let into = (ui.now + heroShift) mod 8000
          if dx < 0: heroShift += 8000 - into
          else: heroShift += featList.len * 8000 - into - 8000
          heroSwipedAt = ui.now
          bannerHeld = 0
          haptic()
          ui.redraw = true
    let at = ((ui.now + heroShift) div 8000) mod featList.len
    wakeIn(8000 - (ui.now + heroShift) mod 8000 + 4)
    template front() =
      let fh = cinemaHero(featList, featTags)
      if fh.play >= 0: openItem(featList, fh.play)
      elif fh.info >= 0:
        if featList[fh.info].kind == ckLive: openItem(featList, fh.info) else: openInfo(featList, fh.info)
    memo("home:front", (at, featList.len, featList[at].name, viewGen, layoutWidth(), heroSwipedAt == ui.now, bannerOn)):
      front()
    block:
      # (2.0: the banner's own place -- as `cinemaHero` lays it out -- for its trailer)
      let wideH = hw >= dp(640)
      let hh = if wideH: clamp(hw * 36 div 100, dp(250), dp(360)) else: clamp(hw * 105 div 100, dp(300), dp(470))
      if at < featList.len: bannerPlays(rect(hx, hy, hw, hh), featList[at], wideH)
  # (1.4: while the list is read, the counts are the ones kept with Home's rows)
  let nLive = if snapOn and chans.len == 0: snapCount[ckLive] else: byKind[ckLive].len
  let nFilm = if snapOn and chans.len == 0: snapCount[ckMovie] else: byKind[ckMovie].len
  let nSeries = if snapOn and chans.len == 0: snapCount[ckSeries] else: byKind[ckSeries].len
  memo("home:places", (curId, chans.len, nLive, nFilm, nSeries, s.favs.len, s.guide.len, loading(), viewGen)):
    var slides: seq[Slide]
    var acts: seq[string]
    if nLive > 0:
      slides.add ("Live TV", $nLive & " channels  \xC2\xB7  " & s.name, nfDesktop,
                  color(36, 112, 200), color(8, 30, 70), newSeq[string]())
      acts.add "tab:1"
    if shelfFilms.len > 0:
      slides.add ("Free Movie Channels", "Films around the clock, from this playlist", nfFilm,
                  color(170, 70, 110), color(50, 16, 40), newSeq[string]())
      acts.add "films"
    if s.guide.len > 0 or s.kind == skXtream:
      slides.add ("TV Guide", "What is on now and next, hour by hour", nfCalendar, color(34, 150, 110),
                  color(8, 50, 36), newSeq[string]())
      acts.add "guidegrid"
    if nFilm + nSeries > 20:
      slides.add ("Movies and Series", $nFilm & " films  \xC2\xB7  " & $nSeries & " series",
                  nfVideo, color(190, 130, 40), color(60, 34, 8), newSeq[string]())
      acts.add "tab:1"
    if shelfShows.len > 0:
      slides.add ("Series and Shows", "Channels of series, from this playlist", nfVideo, color(120, 90, 200),
                  color(30, 20, 70), newSeq[string]())
      acts.add "shows"
    if s.favs.len > 0:
      slides.add ("Your Channels", $s.favs.len & " starred", nfStar, color(210, 150, 40), color(70, 40, 6), newSeq[string]())
      acts.add "favs"
    if slides.len == 0:
      let first = if loading(): "Loading..." else: "Welcome"
      slides.add (first, s.name, nfDesktop, color(36, 112, 200), color(8, 30, 70), newSeq[string]())
      acts.add ""
    let hp = placeCards(slides)
    if hp >= 0:
      let a = acts[hp]
      if a.startsWith("tab:"): setTab(parseInt(a[4 .. ^1]))
      elif a == "films":
        var went = false
        for g in groups[ckLive]:
          if "movie" in g.name.toLowerAscii:
            go("list:0:" & g.name)
            went = true
            break
        if not went: setTab(1)
      elif a == "shows":
        var went = false
        for g in groups[ckLive]:
          if "series" in g.name.toLowerAscii:
            go("list:0:" & g.name)
            went = true
            break
        if not went: setTab(1)
      elif a.len > 0: go(a)
  if loadErr.len > 0:
    paragraph(loadErr)
    if button("Try Again"): startLoad(fresh = true)
  if loading() and chans.len == 0 and not snapOn: waiting("The channels are on their way", h = dp(140))
  # (1.4: the rows of a film service -- what was begun with what is left of it, the ten best
  # numbered, more like the last one watched, the new, a few categories; then the channels)
  let hk = int(hash((curId, s.recent.len, (if s.recent.len > 0: s.recent[0].name else: ""), viewGen, lockedGroups.len,
                     unlocked, shelfTop.len, chans.len))) or 1
  let hkT = profBegin("ramsa: home, watched lately")
  if hk != homeKey:
    homeKey = hk
    homeLately.setLen(0)
    homeBegun.setLen(0)
    homeAgain.setLen(0)
    homeLeft.setLen(0)
    # (2.9.3: the series watched are found in one pass over the list's series -- every series
    # was looked through once for each of them)
    var want: seq[string]
    var addedOf: Table[string, int]
    for c in s.recent:
      if c.kind == ckSeries and c.id.len > 0 and c.id in seenDay and c.id notin want: want.add c.id
    if want.len > 0:
      for n in byKind[ckSeries]:
        for w in want:
          if chans[n].idIs(w): addedOf[w] = int(chans[n].added)
        if addedOf.len >= want.len: break
    for c in s.recent:
      if lockedChan(c): continue
      if c.kind == ckLive: homeLately.add c
      elif c.kind == ckMovie or not c.hasExt or c.hasLogo:
        let pg = progressOf(c)
        if (c.kind == ckMovie and pg > 0.02 and pg < 0.92) or
           (c.kind == ckSeries and not c.hasExt and lastEps.getOrDefault(c.id).len > 0):
          homeBegun.add c
          var sub = leftText(c)
          if c.kind == ckSeries and c.id in seenDay:
            # (1.5: the account changed the series after it was watched last)
            if addedOf.getOrDefault(c.id) > seenDay[c.id]: sub = "New episodes"
          homeLeft.add sub
        else: homeAgain.add c
    homeRest = if shelfTop.len > 12: shelfTop[10 .. ^1] else: @[]
  profEnd("ramsa: home, watched lately", hkT)
  template lately: untyped = homeLately
  template begun: untyped = homeBegun
  template again: untyped = homeAgain
  template left: untyped = homeLeft
  if begun.len > 0:
    let cw = posterRow("Continue Watching", begun, "begun" & curId, progress = true, subs = left)
    if cw.hit >= 0: openCard(begun, cw.hit)
    elif cw.held >= 0: chanMenuFor(begun[cw.held])
  # (the week's most watched: asked once, with the user's key)
  if tmdbKey.strip.len > 0 and not trendAsked and chans.len > 0:
    trendAsked = true
    trendOn = true
    trendJob = trendJobFor(tmdbKey)
  if trendOn and trendJob.ended:
    trendOn = false
    if trendJob.done:
      trending = trendJob.value
      if chans.len > 0:
        let pt = profBegin("ramsa: home, the ten")
        rebuildTen()
        profEnd("ramsa: home, the ten", pt)
    trendJob = nil
  block:
    let br = brandRow()
    if br >= 0: go("hub:" & brands[br].key)
  if rowTen.len > 0:
    let tn = posterRow((if tenTrend: "Top 10 This Week" else: "Top 10 on This Playlist"), rowTen, "ten" & curId,
                       numbered = true)
    if tn.hit >= 0: openCard(rowTen, tn.hit)
    elif tn.held >= 0: chanMenuFor(rowTen[tn.held])
  block:
    let pt = profBegin("ramsa: home, because")
    buildBecause(s.recent)
    buildLiked()
    profEnd("ramsa: home, because", pt)
  if becauseList.len > 0:
    let bc = posterRow(tr("Because You Watched") & " " & becauseOf, becauseList, "because" & curId)
    if bc.hit >= 0: openCard(becauseList, bc.hit)
    elif bc.held >= 0: chanMenuFor(becauseList[bc.held])
  if likedList.len > 0 and cleanTitle(likedLast.name).title != becauseOf:
    let lk = posterRow(tr("Because You Liked") & " " & cleanTitle(likedLast.name).title, likedList, "liked" & curId)
    if lk.hit >= 0: openCard(likedList, lk.hit)
    elif lk.held >= 0: chanMenuFor(likedList[lk.held])
  if shelfNew.len > 2:
    let nw = posterRow("Just Added", shelfNew, "new" & curId)
    if nw.hit >= 0: openCard(shelfNew, nw.hit)
    elif nw.held >= 0: chanMenuFor(shelfNew[nw.held])
  if again.len > 0:
    let wa = posterRow("Watch Again", again, "again" & curId, progress = true)
    if wa.hit >= 0: openCard(again, wa.hit)
    elif wa.held >= 0: chanMenuFor(again[wa.held])
  if homeRest.len > 0:
    let tp = posterRow("Top Rated", homeRest, "top" & curId)
    if tp.hit >= 0: openCard(homeRest, tp.hit)
    elif tp.held >= 0: chanMenuFor(homeRest[tp.held])
  for gi in 0 ..< rowGenres.len:
    let gr = posterRow(rowGenres[gi].title, rowGenres[gi].list, "g" & $gi & curId, seeAll = chans.len > 0)
    if gr.hit >= 0: openCard(rowGenres[gi].list, gr.hit)
    elif gr.held >= 0: chanMenuFor(rowGenres[gi].list[gr.held])
    elif gr.all: go("list:" & rowGenres[gi].key)
    if gi == 1 and lately.len > 0:
      if section("Recently Watched", seeAll = true): go("recent")
      let rc = circles(lately, "recent" & curId)
      if rc >= 0: openItem(lately, rc)
  if rowGenres.len < 2 and lately.len > 0:
    if section("Recently Watched", seeAll = true): go("recent")
    let rc = circles(lately, "recent" & curId)
    if rc >= 0: openItem(lately, rc)
  if shelfLive.len > 3:
    let lv = shelf("Live Now", shelfLive, "live" & curId)
    if lv >= 0: openItem(shelfLive, lv)
  memo("home:lists", (curId, sources.len, chans.len, loading(), viewGen)):
    if section("My Playlists", seeAll = true): go("sources")
    playlistCards()
  if shelfFilms.len > 0:
    let fm = shelf("Free Movie Channels", shelfFilms, "films" & curId)
    if fm >= 0: openItem(shelfFilms, fm)
  if shelfShows.len > 0:
    let sh = shelf("Series and Shows", shelfShows, "shows" & curId)
    if sh >= 0: openItem(shelfShows, sh)

proc libraryPage() =
  ## Your own: your channels, what was watched, the recordings, the guide, your blocks.
  if not hasCur():
    emptyState(nfStar, "Nothing here yet", detail = "Open a playlist first.")
    return
  template s: untyped = sources[curIdx()]
  var ts: seq[Tile]
  var where: seq[string]
  ts.add (nfStar, "Your Channels", $s.favs.len, Tints[3])
  where.add "favs"
  ts.add (nfHistory, "Watched Lately", $s.recent.len, Tints[2])
  where.add "recent"
  listRecordings()
  ts.add (nfDownload, "Downloads", (if recOn: "REC" else: $recFiles.len), Tints[1])
  where.add "recordings"
  if s.guide.len > 0 or s.kind == skXtream:
    ts.add (nfCalendar, "TV Guide", (if guide.len > 0: $guide.len else: ""), Tints[4])
    where.add "guidegrid"
  let hit = tiles(ts, "lib" & curId)
  if hit.clicked >= 0: go(where[hit.clicked])
  discard section("My Blocks")
  blockTiles()
  label("Hold a channel anywhere to star it, put it in a block or delete it. Hold a block to rename it.",
        color = ui.theme.gray)

proc groupsPage(kind: ChanKind)

proc browsePage() =
  ## Channels: Live TV, Movies or Series, then that kind's groups.
  var kinds: seq[ChanKind]
  var names: seq[string]
  for k in ChanKind:
    if byKind[k].len > 0:
      kinds.add k
      names.add KindNames[k]
  if kinds.len == 0:
    if loading(): waiting("The channels are on their way", h = dp(220))
    else: emptyState(nfDesktop, "No channels yet", detail = "Add a playlist with +.")
    return
  if browseKind >= kinds.len: browseKind = 0
  if kinds.len > 1:
    segmented(names, browseKind)
  # (2.8.1: a part of the account that did not come is said here, where it would be -- it was
  # only left out before, Live TV simply not there)
  for k in ChanKind:
    if byKind[k].len == 0 and xtErr[k].len > 0:
      iconLabel(nfWarning, KindNames[k] & " did not load")
      paragraph(xtErr[k])
      if button("Try Again", enabled = not loading()): startLoad(fresh = true)
      separator()
    elif byKind[k].len == 0 and k in xtPending and loading():
      waiting(KindNames[k] & " is on its way", h = dp(60))
  groupsPage(kinds[browseKind])

proc groupsPage(kind: ChanKind) =
  let ws = filter.strip.toLowerAscii.splitWhitespace
  var shown: seq[int]                    # (-1: all of them)
  if ws.len == 0: shown.add -1
  for n, g in groups[kind]:
    if ws.len == 0 or matches(g.name.toLowerAscii, ws): shown.add n
  let hit = vlist(shown.len, proc (i: int): RowData =
    if shown[i] < 0: RowData(title: "All " & KindNames[kind], detail: $byKind[kind].len, chevron: true,
                             glyph: nfTh)
    else:
      let g = groups[kind][shown[i]]
      let locked = lockedGroup(g.name)
      RowData(title: g.name, detail: $g.count, chevron: true, glyph: if locked: nfLock else: nfFolder,
              sub: if locked: "Locked" else: ""), "groups" & $ord(kind))
  if hit.clicked >= 0:
    go("list:" & $ord(kind) & ":" & (if shown[hit.clicked] < 0: "" else: groups[kind][shown[hit.clicked]].name))
  elif hit.held >= 0 and shown[hit.held] >= 0:
    grpMenuName = groups[kind][shown[hit.held]].name
    grpMenuOpen = true
    haptic()

proc listPage(kind: ChanKind; group: string) =
  segmented(["As Listed", "A to Z", "Z to A"], sortMode)
  let w = filter.strip.toLowerAscii
  let key = $ord(kind) & ":" & group & "\x02" & w & "\x02" & $sortMode & $optHideOff &
            (if optHideOff: $dead.len else: "") & $unlocked
  if key != viewKey:
    viewKey = key
    let ws = w.splitWhitespace
    if group.len > 0:
      if ws.len == 0: viewIdx = byGroup.getOrDefault($ord(kind) & ":" & group)
      else:
        viewIdx.setLen(0)
        for n in byGroup.getOrDefault($ord(kind) & ":" & group):
          var all = true
          for x in ws:
            if not chans[n].nameHas(x):
              all = false
              break
          if all: viewIdx.add n   # (in a group: its channels' names)
    elif ws.len == 0: viewIdx = byKind[kind]
    else:
      viewIdx.setLen(0)
      for n in byKind[kind]:
        if matches(chans[n], ws): viewIdx.add n
    if group.len == 0 and lockedGroups.len > 0 and not unlocked:
      var open: seq[int]
      for n in viewIdx:
        if not lockedChan(chans[n]): open.add n
      viewIdx = open
    if optHideOff and dead.len > 0:
      var alive: seq[int]
      for n in viewIdx:
        if not chans[n].hasUrl or chans[n].url notin dead: alive.add n
      viewIdx = alive
    if sortMode > 0:
      let desc = sortMode == 2
      viewIdx.sort(proc (a, b: int): int =
        let c = cmpNames(chans[a], chans[b])
        if desc: -c else: c)
  if viewIdx.len == 0:
    emptyState(nfSearch, "Nothing matches")
    return
  let hit = showChans(viewIdx.len, proc (i: int): Chan = chans[viewIdx[i]], "list", numbered = kind == ckLive)
  if hit.clicked >= 0:
    if chans[viewIdx[hit.clicked]].kind == ckSeries: openItem([chans[viewIdx[hit.clicked]]], 0)
    else: watchIdx(viewIdx, hit.clicked)
  elif hit.held >= 0: chanMenuFor(chans[viewIdx[hit.held]])

proc hubPage(kind: ChanKind; group: string) =
  ## A category's own page (1.5): its best titles in front, its best rated and its newest in
  ## rows, then all of it.
  let key = $ord(kind) & ":" & group
  if hubKey != key & ":" & $chans.len:
    hubKey = key & ":" & $chans.len
    hubFront.setLen(0)
    hubTags.setLen(0)
    hubTop.setLen(0)
    hubNew.setLen(0)
    var best, fresh: seq[(int, int)]
    var looked = 0
    for n in byGroup.getOrDefault(key):
      if not chans[n].hasLogo: continue
      best.add (-int(chans[n].rating), n)
      let a = int(chans[n].added)
      if a > 0 and dayNow - a <= 45: fresh.add (-a, n)
      inc looked
      if looked >= 3000: break
    best.sort()
    fresh.sort()
    var seen: HashSet[string]
    for (r, n) in best:
      if hubTop.len >= 20: break
      if r < 0 and not seen.containsOrIncl(chans[n].name.toLowerAscii): hubTop.add chans[n]
    seen.clear()
    for (a, n) in fresh:
      if hubNew.len >= 20: break
      if not seen.containsOrIncl(chans[n].name.toLowerAscii): hubNew.add chans[n]
    for i in 0 ..< min(5, hubTop.len):
      hubFront.add hubTop[i]
      hubTags.add group.toUpperAscii
  if filter.strip.len == 0:
    if hubFront.len > 0:
      let fh = cinemaHero(hubFront, hubTags)
      if fh.play >= 0: openItem(hubFront, fh.play)
      elif fh.info >= 0: openInfo(hubFront, fh.info)
    if hubTop.len > 5:
      let tp = posterRow("Top Rated", hubTop, "hubtop" & key)
      if tp.hit >= 0: openCard(hubTop, tp.hit)
      elif tp.held >= 0: chanMenuFor(hubTop[tp.held])
    if hubNew.len > 3:
      let nw = posterRow("Just Added", hubNew, "hubnew" & key)
      if nw.hit >= 0: openCard(hubNew, nw.hit)
      elif nw.held >= 0: chanMenuFor(hubNew[nw.held])
    discard section("All of It")
  listPage(kind, group)

proc seriesPage() =
  if epAsked: waiting("The episodes are on their way")
  elif epErr.len > 0 and epList.len == 0: emptyState(nfVideo, epErr)
  else:
    let ws = filter.strip.toLowerAscii.splitWhitespace
    var shown: seq[int]
    for i in 0 ..< epList.len:
      template c: untyped = epList[i]
      if ws.len == 0 or matches((c.name & " " & c.group).toLowerAscii, ws): shown.add i
    let eps = epList
    let hit = showChans(shown.len, proc (i: int): Chan = eps[shown[i]], "eps")
    if hit.clicked >= 0: watch(epList, shown[hit.clicked])

proc recordingsPage() =
  listRecordings()
  block:
    # (2.0: the films coming -- each with how far it is; paused, gone on with, or taken off)
    var coming: seq[DownloadItem]
    for it in dls().items:
      if it.state != dsDone: coming.add it
    if coming.len > 0:
      tableGroup(if dl.waitingForWifi: "Waiting for Wi-Fi" else: "Downloading"):
        for i, it in coming:
          let what = case it.state
            of dsRunning: $int(it.progressOf * 100) & " %"
            of dsWaiting: "Waiting"
            of dsPaused: "Paused  " & $int(it.progressOf * 100) & " %"
            of dsFailed: (if it.error.len > 0: it.error else: "It stopped")
            of dsDone: ""
          if tableRow(it.title, what, key = "dl" & it.id, glyph = nfDownload).clicked:
            if it.state == dsRunning or it.state == dsWaiting: dl.pause(it.id)
            else: dl.resume(it.id)
          let pr = place(0, dp(5), fill = true)
          roundRect(pr, float(dp(2)), withAlpha(color(255, 255, 255), 40))
          roundRect(rect(pr.x, pr.y, max(dp(5), int(float(pr.w) * it.progressOf)), pr.h), float(dp(2)),
                    if it.state == dsRunning: ui.theme.select else: ui.theme.gray)
          withId(i):
            if tableButton("Remove", destructive = true): dl.remove(it.id, deleteFile = true)
      label("Tap one to pause it or go on with it.", color = ui.theme.gray)
  if recOn:
    tableGroup("Recording Now"):
      discard tableRow(recName, "REC", key = "recnow", glyph = nfCircle)
      if tableButton("Stop Recording", destructive = true): recJob.cancel()
  if timers.len > 0:
    tableGroup("To Record", "Begun at their time while the app is open. Hold one to take it off."):
      for i, t in timers:
        let h = tableRow(t.name, fromUnix(t.start).local.format("ddd HH:mm"), glyph = nfClock, key = "tm" & $i)
        if h.menu or h.clicked:
          timers.delete(i)
          markDirty()
          toast("Taken off the list")
          break
  if recFiles.len == 0:
    if not recOn and timers.len == 0:
      if dlPct("") < 0 and dls().items.len == dlDone:
        emptyState(nfDownload, "Nothing kept yet",
                   detail = "A film or an episode: its card or page, then Download. A channel while it plays: the three dots, then Record.")
    return
  let files = recFiles
  let hit = vlist(files.len, proc (i: int): RowData =
    RowData(title: files[i].path.extractFilename.changeFileExt(""), glyph: nfFilm,
            sub: formatFloat(files[i].size.float / 1_048_576, ffDecimal, 1) & " MB"), "recs")
  if hit.clicked >= 0:
    var list: seq[Chan]
    for f in files: list.add chan(name = f.path.extractFilename.changeFileExt(""), url = f.path, kind = ckMovie,
                                  g = groupId("Recordings"))
    watch(list, hit.clicked)
  elif hit.held >= 0:
    recMenuPath = files[hit.held].path
    recMenuOpen = true

proc openPerson(p: Person) =
  ## Someone of a cast tapped: their page -- what else of theirs this playlist has.
  person = p
  personAbout = ""
  personList.setLen(0)
  personAsked = false
  personOn = false
  if p.id.len > 0 and tmdbKey.strip.len > 0:
    let (key, id) = (tmdbKey, p.id)
    personJob = job(proc (): tuple[about: string; titles: seq[string]] {.gcsafe.} = loadPersonTitles(key, id))
    personOn = true
    personAsked = true
  go("person")

proc faceArt(r: Rect; p: Person; back = true) =
  ## A person's round picture, or -- none, or not here yet -- their initials on a color of
  ## their own.
  let d = min(r.w, r.h) - dp(8)
  let (cx, cy) = (r.x + r.w div 2, r.y + r.h div 2)
  if back: fill(r, ui.theme.window)      # (over the shelf's own card)
  let b = if p.photo.len > 8: logo(p.photo, face = true) else: nil
  if b != nil:
    drawBitmap(rect(cx - d div 2, cy - d div 2, d, d), b)
    if back: fadeIn(rect(cx - d div 2, cy - d div 2, d, d), p.photo & "#face", float(d) / 2, ui.theme.window)
  else:
    disc(float(cx), float(cy), float(d) / 2, mixColor(tintOf(p.name), color(24, 24, 27), 0.45))
    var marks = ""
    for w in p.name.splitWhitespace:
      if marks.runeLen < 2:
        for rn in w.toRunes:
          marks.add ($rn).toUpper
          break
    let st = style(bold = true, size = float(d) / float(dp(38)))
    text(cx - textWidth(marks, st) div 2, cy - lineHeight(st) div 2, marks, color(255, 255, 255), st)

proc peopleRow() =
  ## 1.2: who is in it -- the cast as a row of round pictures, each with the name and whom
  ## they play, then the director and the writers; a tap opens a person's page.
  if info.persons.len == 0: return
  var castOf, crewOf: seq[Person]
  for p in info.persons:
    if p.crew: crewOf.add p else: castOf.add p
  for (title, list, key) in [("Cast", castOf, "cast"), ("Director and Writers", crewOf, "crew")]:
    if list.len == 0: continue
    discard section(title)
    var cards: seq[ShelfCard]
    for p in list: cards.add (p.name, p.role, Bitmap(nil), nfUser)
    let people = list
    let hit = cardShelf(cards, "ppl:" & key & infoChan.id & infoChan.name, side = dp(92),
                        art = proc (i: int; r: Rect) = faceArt(r, people[i]))
    if hit >= 0: openPerson(list[hit])

proc personPage() =
  ## Someone's page: their picture and a line about them, then their other films and series
  ## that are in this playlist (looked up by name; with the user's TMDB key).
  let top = place(0, dp(120), fill = true)
  faceArt(rect(top.x, top.y, dp(120), dp(120)), person, back = false)
  let st = style(bold = true, size = 1.5)
  let tx = top.x + dp(136)
  text(tx, top.y + dp(26), ellipsize(person.name, top.w - dp(140), st), ui.theme.text, st)
  if person.role.len > 0:
    text(tx, top.y + dp(26) + lineHeight(st) + dp(2), ellipsize(person.role, top.w - dp(140)), ui.theme.link)
  if personAbout.len > 0:
    text(tx, top.y + dp(26) + lineHeight(st) + FontH + dp(6), ellipsize(personAbout, top.w - dp(140)), ui.theme.gray)
  if personOn and personJob.ended:
    personOn = false
    personAsked = false
    if personJob.done:
      personAbout = personJob.value.about
      # (their titles looked for at the start of this list's names, the best known first)
      var seen: HashSet[string]
      for name in personJob.value.titles:
        if personList.len >= 60: break
        let low = name.toLowerAscii
        if low.len < 2: continue
        block look:
          for n in startingWith(low):
            if chans[n].nameStarts(low) and not lockedChan(chans[n]) and
               not seen.containsOrIncl(chans[n].name.toLowerAscii):
              personList.add chans[n]
              break look
    personJob = nil
  discard section("In This Playlist")
  if personAsked: waiting("Looking through the playlist", h = dp(120))
  elif person.id.len == 0 or tmdbKey.strip.len == 0:
    label("To see someone's other films here, put your TMDB key in Settings.", color = ui.theme.gray)
  elif personList.len == 0:
    label("None of their other films or series are in this playlist.", color = ui.theme.gray)
  else:
    let hit = vgrid(personList.len, proc (i: int): Chan = personList[i], "person" & person.id)
    if hit.clicked >= 0: openItem(personList, hit.clicked)

proc infoPage() =
  ## A film's or a series' page: its backdrop, its poster, what it is, Play and Trailer, its
  ## people and its plot; a series' seasons and episodes under them. Nothing plays until Play.
  let c = infoChan
  let w = layoutWidth()
  let (fx, _) = layoutOrigin()
  let bh = clamp(w * 9 div 20, dp(150), dp(300))
  let top = place(0, bh, fill = true)
  let back = if info.backdrop.len > 0: logo(info.backdrop, big = true) else: nil
  # (1.4: the picture drifts as the page is slid -- a third as fast --, and its poster comes
  # forward as the page opens)
  if back != nil:
    # (2.0.9: drawn whole from the band's top, what passes the band covered in the page's color
    # -- a clip here, and the drift it had, made every step of a scroll a whole new drawing)
    let ph0 = max(bh, top.w * back.h div max(1, back.w))
    drawBitmap(rect(top.x, top.y, top.w, ph0), back)
    if ph0 > bh: fill(rect(top.x, top.y + bh, top.w, ph0 - bh), ui.theme.window)
  else:
    # (2.9: no backdrop came -- the poster itself fills the band, large and soft under a shade,
    # the same small picture kept once: a rich page for no more memory)
    let soft = logo(if info.poster.len > 8: info.poster else: c.logo, soft = true)
    if soft != nil:
      coverDraw(top, soft)
      fill(top, withAlpha(color(0, 0, 0), 140))
    else: roundRectShaded(top, 0, mixColor(tintOf(c.name), ui.theme.window, 0.45), ui.theme.window)
  # (the picture fading into the page: one shaded fill -- 32 strips before 2.0.9)
  let fadeH = bh * 2 div 3
  gradientFill(rect(top.x, top.y + bh - fadeH, top.w, fadeH), withAlpha(ui.theme.window, 1), ui.theme.window)
  let pw = clamp(w div 4, dp(96), dp(140))
  var pr = rect(top.x + dp(12), top.y + bh - pw * 7 div 5 + dp(34), pw, pw * 7 div 5)
  # (2.0: the kit moves the poster from its place on the page before -- a row, a grid, the
  # card --; where it was not there, it comes from the finger as before)
  pr = sharedRect("p:" & c.name, pr)
  let since = ui.now - pageSince
  if since >= 0 and since < 360 and not sharedMoving("p:" & c.name):
    # (1.6: the poster comes from where the finger was, growing, to its place on the page)
    let k = easeOut(float(since) / 360.0)
    if growX > 0 or growY > 0:
      let (sw, sh) = (pr.w * 2 div 5, pr.h * 2 div 5)
      let (nw, nh) = (sw + int(float(pr.w - sw) * k), sh + int(float(pr.h - sh) * k))
      let fx = growX - sw div 2
      let fy = growY - sh div 2
      pr = rect(fx + int(float(pr.x - fx) * k), fy + int(float(pr.y - fy) * k), nw, nh)
    else:
      let z = 0.86 + 0.14 * k
      let (nw, nh) = (int(float(pr.w) * z), int(float(pr.h) * z))
      pr = rect(pr.x + (pr.w - nw) div 2, pr.y + (pr.h - nh), nw, nh)
    wakeIn(16)
  var shown = c
  if info.poster.len > 0: shown.logo = info.poster
  softShadow(pr, float(dp(12)), 4)
  posterArt(pr, shown)
  roundFrame(pr, float(dp(12)), 1, withAlpha(color(255, 255, 255), 40))
  let tx = pr.x + pw + dp(14)
  let tw = top.x + top.w - tx - dp(8)
  let ts = style(bold = true, size = 1.3)
  let title = if info.title.len > 0: info.title else: cleanTitle(c.name).title
  var ty = top.y + bh - dp(64)
  text(tx, ty, ellipsize(title, tw, ts), ui.theme.text, ts)
  ty += lineHeight(ts) + dp(2)
  if info.genre.len > 0:
    text(tx, ty, ellipsize(info.genre, tw), ui.theme.link)
    ty += FontH + dp(2)
  var facts: seq[string]
  if info.length.len > 0: facts.add info.length
  if info.released.len > 0: facts.add info.released
  if info.rating.len > 0 and info.rating != "0": facts.add "\xE2\x98\x85 " & info.rating
  if omdbOn and omdbJob.ended:
    omdbOn = false
    if omdbJob.done: omdbLine = omdbJob.value
    omdbJob = nil
  if omdbLine.len > 0: facts.add omdbLine
  if facts.len > 0: text(tx, ty, ellipsize(facts.join("   "), tw), ui.theme.gray)
  space(dp(40))
  let series = c.kind == ckSeries and c.url.len == 0
  var seasons: seq[string]
  for e in epList:
    if e.group notin seasons: seasons.add e.group
  if seasonSel >= seasons.len: seasonSel = 0
  row:
    let can = if series: epList.len > 0 else: true
    var goAt = 0
    var goOn = progressOf(c) > 0.02 and progressOf(c) < 0.92
    if series:
      let lastEp = lastEps.getOrDefault(c.id)
      if lastEp.len > 0:
        for i in 0 ..< epList.len:
          template e: untyped = epList[i]
          if e.id == lastEp:
            goAt = i
            goOn = true
    var lab = if goOn: "Go On" else: "Play"
    if series and goOn and goAt < epList.len:
      var nm = epList[goAt].name
      if nm.runeLen > 26: nm = nm.runeSubStr(0, 25) & "\xE2\x80\xA6"
      lab = tr("Go On") & ":  " & nm
    if button(lab, isDefault = true, enabled = can):
      if series: watch(epList, goAt) else: watch(infoList, infoAt)
    if button("Trailer", enabled = info.trailer.len > 0): trailerOpen = true
    if button(if isFav(c): "Starred" else: "Star"): toggleFav(c)
    let tk = titleKey(c)
    # (the kit's 0.99.37: the icons' check, not U+2713 -- FreeSerif alone has that, unpacked for it: 17 ms)
    if button(if tk in liked: keptText(1, nfThumbsUp & "  " & nfCheck) else: nfThumbsUp): thumb(c, true)
    if button(if tk in disliked: keptText(2, nfThumbsDown & "  " & nfCheck) else: nfThumbsDown): thumb(c, false)
    if not series and canKeep(c):
      let pct = dlPct(cleanTitle(c.name).title)
      if button(if pct >= 0: $pct & " %" else: "Download"):
        startDownload(c)
    if button("Put in a Block..."):
      chMenu = c
      pickOpen = true
  if infoAsked or (epAsked and not info.found):
    # (its details on their way: lines of light where the words will be)
    shimmer(4)
  elif not info.found and not series:
    label(if sources[srcIdxOf(c)].kind == skXtream: "The server has no details for this one."
          elif tmdbKey.strip.len == 0: "For the plot, the cast and a trailer: put your TMDB key in Settings."
          else: "No details were found for this name.", color = ui.theme.gray)
  if info.plot.len > 0: paragraph(info.plot)
  peopleRow()
  if series:
    if epAsked: waiting("The episodes are on their way", h = dp(120))
    elif epList.len == 0: emptyState(nfVideo, if epErr.len > 0: epErr else: "No episodes came.", h = dp(120))
    else:
      if seasons.len > 1 and seasons.len <= 6:
        segmented(seasons, seasonSel)
      elif seasons.len > 6:
        if button(seasons[seasonSel] & "  (" & $seasons.len & " seasons)"): seasonOpen = true
      var idx: seq[int]
      for i in 0 ..< epList.len:
        template e: untyped = epList[i]
        if seasons.len == 0 or e.group == seasons[seasonSel]: idx.add i
      let hit = episodeRows(idx, "eps" & infoChan.id & ":" & $seasonSel)
      if hit.clicked >= 0: watch(epList, idx[hit.clicked])
      elif hit.held >= 0: chanMenuFor(epList[idx[hit.held]])
  # (1.5: others of its category, the best rated first)
  let mk = int(hash((c.text, chans.len))) or 1
  if mk != moreKey:
    moreKey = mk
    moreList = similarTo(c)
  if moreList.len >= 4:
    let ml = posterRow("More Like This", moreList, "more" & c.id & $c.name.len)
    if ml.hit >= 0:
      let (l, a) = (moreList, ml.hit)
      askInfo(l, a)                      # (this page shows the other title)
      pageSince = ui.now
      panelScrollTo(0)
    elif ml.held >= 0: chanMenuFor(moreList[ml.held])
  discard fx

proc guideGridPage() =
  ## The guide as TV boxes show it: the channels down the side, the hours across, each
  ## programme a block; a tap on a row plays its channel.
  if not hasCur(): return
  template s: untyped = sources[curIdx()]
  if guide.len == 0:
    if s.kind == skXtream and not guideAsked:
      # (an account's whole guide: its XMLTV, asked for once)
      var want: seq[string]
      for c in chans:
        if c.kind == ckLive and c.tvg.len > 0: want.add c.tvg
      let url = xtGuideUrl(s)
      guideJob = job(proc (): Table[string, seq[Programme]] {.gcsafe.} = loadGuide(url, want))
      guideAsked = true
      guideFor = curId
    if guideAsked and guideFor == curId: waiting("The guide is on its way", h = dp(200))
    else:
      emptyState(nfCalendar, "No guide for this playlist",
                 detail = "An M3U list needs a guide link (Playlists, hold, Change). A big guide takes a while.")
    return
  let t = getTime().toUnix
  if gridStart == 0: gridStart = t - t mod 1800
  let w = layoutWidth()
  let span = (if w < dp(560): 2 else: 3) * 3600
  row:
    if button("Earlier"): gridStart -= 3600
    if button("Now"): gridStart = t - t mod 1800
    if button("Later"): gridStart += 3600
    label(fromUnix(gridStart).local.format("ddd HH:mm") & " - " & fromUnix(gridStart + span).local.format("HH:mm"))
  let key = $chans.len & ":" & $guide.len & ":" & filter & $unlocked
  if key != gridKey:
    gridKey = key
    gridIdx.setLen(0)
    let ws = filter.strip.toLowerAscii.splitWhitespace
    for n in byKind[ckLive]:
      if chans[n].tvg in guide and matches(chans[n], ws) and not lockedChan(chans[n]): gridIdx.add n
  if gridIdx.len == 0:
    emptyState(nfCalendar, "No channel of this list is in the guide")
    return
  let rh = dp(54)
  let all = place(0, gridIdx.len * rh, fill = true)
  let clip = clipRect()
  let first = max(0, (clip.y - all.y) div rh)
  let last = min(gridIdx.len - 1, (clip.y + clip.h - all.y) div rh)
  let lw = min(dp(150), w div 3)
  let tlx = all.x + lw + dp(6)
  let tlw = all.w - lw - dp(6)
  let base = idOf("ggrid")
  let st = style(bold = true, size = 0.9)
  for i in first .. last:
    let c = chans[gridIdx[i]]
    let r = rect(all.x, all.y + i * rh, all.w, rh)
    let h = interact(base + Id(i + 1), r)
    if h.down: roundRect(r, float(dp(8)), withAlpha(ui.theme.select, 50))
    text(r.x + dp(4), r.y + (rh - lineHeight(st)) div 2, ellipsize(c.name, lw - dp(8), st), ui.theme.text, st)
    pushClip(rect(tlx, r.y, tlw, rh))
    for p in guide[c.tvg]:
      if p.stop <= gridStart or p.start >= gridStart + span: continue
      let x1 = tlx + int((max(p.start, gridStart) - gridStart) * tlw div span)
      let x2 = tlx + int((min(p.stop, gridStart + span) - gridStart) * tlw div span)
      let b = rect(x1 + 1, r.y + dp(4), max(dp(4), x2 - x1 - 2), rh - dp(8))
      let on = p.start <= t and t < p.stop
      roundRect(b, float(dp(8)), if on: withAlpha(ui.theme.select, 150) else: ui.theme.face)
      if b.w > dp(30):
        text(b.x + dp(6), b.y + dp(3), ellipsize(p.title, b.w - dp(10)), ui.theme.text)
        text(b.x + dp(6), b.y + dp(3) + FontH, ellipsize(fromUnix(p.start).local.format("HH:mm"), b.w - dp(10)),
             ui.theme.gray)
    popClip()
    hline(r.x, r.y + rh - 1, r.w, ui.theme.line)
    if accessOn: accessNode(arButton, c.name, id = base + Id(i + 1), r = r)
    if h.clicked: watchIdx(gridIdx, i)
  if t >= gridStart and t < gridStart + span:
    let nx = tlx + int((t - gridStart) * tlw div span)
    fill(rect(nx, max(all.y, clip.y), dp(2), min(all.h, clip.h)), LiveRed)

proc logPage() =
  ## What went wrong lately: the playlists', the player's, the recordings' -- to read, to send.
  row:
    if button("Share", enabled = logLines.len > 0):
      if not shareFile(logFile()): toast("Kept in " & logFile())
    if button("Clear", enabled = logLines.len > 0):
      logLines.setLen(0)
      try: removeFile(logFile())
      except CatchableError: discard
  if logLines.len == 0:
    emptyState(nfCheck, "Nothing went wrong", detail = "Errors of playlists, the player and recordings show here.")
    return
  for i in countdown(logLines.high, max(0, logLines.len - 80)): paragraph(logLines[i], color = ui.theme.gray)

const TestStream = "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
  ## (a public test stream -- Big Buck Bunny, HLS in several qualities -- for the player's test)

proc selfTestPage() =
  ## The player tried on this device with a stream known to be good: does it start, does a
  ## picture come, what does the device offer.
  if not testOn:
    testOn = true
    testSince = ui.now
    vidClose()
  let w = layoutWidth()
  let vr = place(0, clamp(w * 9 div 16, dp(140), dp(300)), fill = true)
  fill(vr, color(0, 0, 0))
  let ev = showVideo(vr, TestStream, chan(name = "Player test", kind = ckLive))
  let secs = (ui.now - testSince) div 1000
  proc line(name: string; ok: bool; waiting = false; extra = "") =
    label((if ok: nfCheck & "  " elif waiting: "...  " else: nfTimes & "  ") & name &
          (if extra.len > 0: "  (" & extra & ")" else: ""),
          color = if ok: color(120, 220, 150) elif waiting: ui.theme.gray else: color(230, 120, 120))
  when defined(android):
    line("The fast player (ExoPlayer) answers", useExo(), extra = if exoBroken: "it failed: the system's player is used" else: "")
  else: label("On a computer the kit's own player plays; the fast player is in the Android app.", color = ui.theme.gray)
  line("The test stream plays", ev.playing or ev.positionMs > 500, waiting = secs < 15 and ev.error.len == 0,
       extra = if ev.error.len > 0: ev.error else: "")
  if useExo():
    line("A picture came", exo[0].format.len > 0, waiting = secs < 15, extra = exo[0].format)
    var a, t = 0
    for e in exo[0].tracks.split(';'):
      if e.startsWith("a|"): inc a
      elif e.startsWith("s|"): inc t
    line("Sound tracks read", a > 0, waiting = secs < 15, extra = $a)
    label("Subtitle tracks in this stream: " & $t, color = ui.theme.gray)
  label("Android " & (when defined(android): javaStatic("android.os.Build$VERSION", "RELEASE") & ", " &
        javaStatic("android.os.Build", "MODEL") else: "(not this computer)"), color = ui.theme.gray)
  if secs >= 15 and not (ev.playing or ev.positionMs > 500):
    paragraph("The test stream did not play in 15 seconds. If your own channels play, the test " &
              "stream's server may be out of reach from here; if nothing plays, turn Fast player off in Settings.")
  row:
    if button("Run It Again"):
      vidClose()
      testSince = ui.now
    if button("Small Window"):
      if not pictureInPicture(): toast("This device has no small window for apps")
  if secs mod 5 == 0: wakeIn(1000)

proc sourcesPage() =
  tableGroup("Your Playlists", "Tap one to open it; hold it to refresh, change or remove it. Each is " &
             "kept on the device, so it opens at once and works offline."):
    for s in sources:
      let what = case s.kind
                 of skM3u: "M3U link"
                 of skXtream: "Xtream Codes account"
                 of skPortal: "Portal (MAC address)"
                 of skFile: "M3U file"
      let h = tableRow(s.name, "", if s.id == curId: taCheck else: taNone, glyph = nfServer,
                       subtitle = what & "  \xC2\xB7  " & agoText(s.updated), key = "src:" & s.id)
      if h.clicked: open(s.id)
      if h.menu:
        srcMenuId = s.id
        srcMenuOpen = true
    if tableButton("Add a Playlist..."):
      editId = ""
      addName = ""
      addUrl = ""
      addUser = ""
      addPass = ""
      addMac = ""
      addGuide = ""
      addOpen = true
      focusFirstText(inDialog = true)
  const freeSections = when defined(store): newSeq[string]() else: @["Free Movies and Shows", "Free TV"]
  for section in freeSections:
    tableGroup(section, if section == "Free TV": "Channels their broadcasters stream freely, as " &
               "iptv-org and Free-TV list them on GitHub. Some play only in their own country; a " &
               "list changes as channels come and go." else: ""):
      for (sec, name, url) in Starters:
        if sec != section: continue
        var have = false
        for s in sources:
          if s.url == url: have = true
        if tableRow(name, if have: "Added" else: "", taNone, glyph = if sec == "Free TV": nfGlobe else: nfFilm,
                    key = "st:" & url, enabled = not have).clicked:
          addSource(Source(name: name, kind: skM3u, url: url))
          toast("Added: " & name)

proc settingsPage() =
  tableGroup("Playlists", "A playlist is kept on the device and opens from there; this says when it " &
             "is fetched again. Pull Home down, or Refresh, any time."):
    if tableRow("Fetch the playlist again", RefreshNames[optRefresh], taChevron, key = "rf").clicked:
      refreshOpen = true
    if hasCur():
      template s: untyped = sources[curIdx()]
      let n = s.removed.len + s.hidden.len
      if tableButton("Bring Back What Was Deleted (" & $n & ")", enabled = n > 0):
        sources[curIdx()].removed.setLen(0)
        sources[curIdx()].hidden.setLen(0)
        markDirty()
        loadFor = ""
        startLoad(fresh = s.kind == skXtream)
        toast("Everything deleted from this playlist is back")
  inputField("TMDB key (what is watched most this week; film details for M3U lists)", tmdbKey,
             hint = "Your own free key from themoviedb.org",
             caption = "An Xtream account brings its own details; the key adds the week's most watched to Home.")
  inputField("OMDb key (IMDb and Rotten Tomatoes ratings)", omdbKey,
             hint = "Your own free key from omdbapi.com",
             caption = "Shown on a film's or a series' page. Kept only on this device.")
  tableGroup("Playing"):
    if settingToggle("Xtream live channels as MPEG-TS", optTs,
                     "Off: HLS (.m3u8), which most devices play best and which can be recorded."): markDirty()
    when defined(android):
      if settingToggle("Fast player", optExo,
                       "ExoPlayer inside the app: a channel starts after a short buffer, more kinds of " &
                       "stream play, a channel's own headers are sent. Off: the system's player."):
        markDirty()
        exoBroken = false
    if settingToggle("Go on where a film was left", optResume): markDirty()
    if settingToggle("Start with the last channel", optAuto, "The app opens playing what was watched last."):
      markDirty()
    if settingToggle("Sound goes on when the app is left", optBg,
                     "With the fast player: a channel's sound keeps playing in the background, its " &
                     "controls in the notifications."): markDirty()
    if settingToggle("Hide channels that are offline", optHideOff): markDirty()
    # (2.0.9: what draws the app's frames -- the graphics chip moves a scrolled page for nothing)
    label(tr("Drawing") & ": " & (if drawnWithGpu(): "GPU" else: "CPU") & "  --  " & gpuDescription(), color = ui.theme.gray)
    var gm = clamp(optGpu, 0, 2)
    segmented(["GPU first", "OpenGL", "Processor"], gm)
    if gm != optGpu:
      optGpu = gm
      markDirty()
      toast("Close the app and open it again")
    if tableRow("Run the Self Test", (if diagTesting > 0: "running..." else: "25 seconds"), taChevron, glyph = nfPlay, key = "dbgtest").clicked and
       diagTesting == 0:
      # (2.5: a live channel, then a film, each for 12 seconds; what they did goes in the report)
      diagTesting = 1
    if tableRow("Start the Counts Again", "", taChevron, glyph = nfList, key = "dbgreset").clicked:
      # (the frames' and the pictures' counts from zero: to measure one page alone)
      startFrameReport()
      toast("Counting from zero")
    if tableRow("Copy Details for a Report", "", taChevron, glyph = nfInfo, key = "dbgcopy").clicked:
      putClipboardText(debugReport())
      toast("Copied: paste it where you report")
    if settingToggle("Small window when leaving the player", optAutoPip,
                     "Leaving the app while a film plays keeps it in a small window. Its size is the system's: pinch it, or tap it twice."):
      markDirty()
    if settingToggle("Controls on the picture", optOnPicture,
                     "The player's keys are drawn on the film, which fills the screen. Off: round it, as before."):
      closePlayer()
      markDirty()
    if settingToggle("Download on Wi-Fi only", optWifiOnly, "Films kept on the device wait for Wi-Fi; off: a phone's data too."):
      dls().unmeteredOnly = optWifiOnly
      markDirty()
    if settingToggle("Trailers on Home and on a title's card", optCardTrailer,
                     "Home's banner and a film's or a series' card play its trailer, silent. With your key of The Movie Database."):
      markDirty()
    if settingToggle("Lighter picture, faster start", optLight,
                     "Starts a channel at its lightest quality of 360 lines or more, and stays there. Off: the best."):
      markDirty()
      variants.clear()
      probed.clear()
    if settingToggle("Look at channels ahead", optProbe,
                     "Marks an M3U list's channels that are offline as they show, and readies the ones " &
                     "next to the one playing. Accounts and portals are never asked ahead."): markDirty()
  tableGroup("Profiles", "Each has its own stars, blocks and history; the playlists come along when " &
             "one is made. Hold one to make it a kids' profile (left only with the PIN) or to remove it."):
    if tableRow("Main", "", if profile.len == 0: taCheck else: taNone, glyph = nfHome, key = "prof:main").clicked:
      switchProfile("")
    for i, p in profiles:
      let h = tableRow(p.name, if p.kid: "Kids" else: "", if profile == p.id: taCheck else: taNone,
                       glyph = nfStar, key = "prof:" & p.id)
      if h.clicked: switchProfile(p.id)
      if h.menu:
        profMenuAt = i
        profMenuOpen = true
    if tableButton("New Profile..."):
      nameFor = -3
      nameText = ""
      nameOpen = true
      focusFirstText(inDialog = true)
  tableGroup("Parental Lock", "A PIN for Settings, Playlists and the groups you lock (hold a group)."):
    if pinHash.len == 0:
      if tableButton("Set a PIN..."):
        pinNew = true
        pinText = ""
        pinThen = ""
        pinOpen = true
        focusFirstText(inDialog = true)
    else:
      if tableButton("Lock Again Now", enabled = unlocked):
        unlocked = false
        setTab(0)
      if tableButton("Remove the PIN", destructive = true):
        pinHash = ""
        lockedGroups.setLen(0)
        markDirty()
        toast("The PIN and its locks are gone")
  tableGroup("Backup", "Your playlists (with their passwords), blocks, stars and settings in one file."):
    if tableButton("Save a Backup"):
      save()
      var dest = dataDir(AppKey) / ("ramsatv-backup-" & now().format("yyyyMMdd") & ".json")
      try:
        copyFile(keepFile(), dest)
        try:
          let pub = downloadsDir() / dest.extractFilename
          copyFile(keepFile(), pub)
          dest = pub
        except CatchableError: discard
        if not shareFile(dest): toast("Saved: " & dest)
      except CatchableError: toast("The backup could not be written")
    if tableButton("Restore a Backup..."): restoreOpen = true
    if tableButton("Share Your Channels as an M3U List", enabled = hasCur()):
      # (the starred channels and the blocks' as a list any player reads)
      var text = "#EXTM3U\n"
      var n = 0
      proc put(c: Chan; group: string) =
        let u = playUrl(sources[srcIdxOf(c)], c, optTs)
        if u.len == 0 or (c.kind == ckSeries and c.url.len == 0): return
        text.add "#EXTINF:-1 tvg-id=\"" & c.tvg & "\" tvg-logo=\"" & c.logo & "\" group-title=\"" & group & "\"," &
                 c.name & "\n"
        if c.ua.len > 0: text.add "#EXTVLCOPT:http-user-agent=" & c.ua & "\n"
        if c.rf.len > 0: text.add "#EXTVLCOPT:http-referrer=" & c.rf & "\n"
        text.add u & "\n"
        inc n
      for c in sources[curIdx()].favs: put(c, "Your Channels")
      for b in blocks:
        for c in b.items: put(c, b.name)
      if n == 0: toast("Star a channel or fill a block first")
      else:
        var dest = dataDir(AppKey) / "ramsatv-my-channels.m3u"
        try:
          writeFile(dest, text)
          try:
            let pub = downloadsDir() / dest.extractFilename
            writeFile(pub, text)
            dest = pub
          except CatchableError: discard
          if not shareFile(dest): toast($n & " channels saved: " & dest)
        except CatchableError: toast("The list could not be written")
    block:
      # (2.8: the kit's own cache of what it fetched; 2.9.3: counted on a worker -- a folder of
      # hundreds of files read on the drawing thread was a 13 ms frame of Settings)
      if cacheSize < 0 and sizeJob == nil:
        sizeJob = job(proc (): int {.gcsafe.} =
          {.cast(gcsafe).}: result = int(assetCacheBytes()))
      if sizeJob != nil and sizeJob.ended:
        if sizeJob.done: cacheSize = sizeJob.value
        else: cacheSize = 0
        sizeJob = nil
      if tableButton("Clear the Pictures Kept (" & formatFloat(max(0, cacheSize) / 1_048_576, ffDecimal, 1) & " MB)",
                     enabled = cacheSize > 0):
        trimAssetCache(0)
        dropPictures()
        picMade.clear()
        try: removeDir(logoDir())        # (what the app's own pipeline kept before 2.8)
        except CatchableError: discard
        cacheSize = 0
        toast("The pictures will be fetched again as they show")
  tableGroup("Look"):
    if settingToggle("Arabic interface", optArabic, "The main words in Arabic, the kit's controls right to left."):
      markDirty()
      applyLanguage()
    if settingToggle("Channels as posters", optGrid, "A grid of cards. Off: rows, more on a screen."): markDirty()
  tableGroup("Help"):
    if tableRow("Test the Player", "", taChevron, glyph = nfPlay, key = "selftest").clicked: go("selftest")
    if tableRow("What Went Wrong", (if logLines.len > 0: $logLines.len else: ""), taChevron, glyph = nfList,
                key = "log").clicked: go("log")
    if tableRow("About Ramsa TV", TvVersion, taChevron, glyph = nfInfo, key = "about").clicked: aboutOpen = true
  label("Ramsa TV is a player: it comes with no channels of its own. The playlists you add are " &
        "yours to answer for.", color = ui.theme.gray)

proc pageTitle(): string =
  let p = nav.page
  if p == "home": "Home"
  elif p == "browse": "Channels"
  elif p == "library": "Library"
  elif p == "sources": "Playlists"
  elif p == "settings": "Settings"
  elif p == "favs": "Your Channels"
  elif p == "recent": "Watched Lately"
  elif p == "recordings": "Downloads"
  elif p == "guidegrid": "TV Guide"
  elif p == "log": "What Went Wrong"
  elif p == "selftest": "Test the Player"
  elif p == "info": (if info.title.len > 0: info.title else: cleanTitle(infoChan.name).title)
  elif p == "person": person.name
  elif p.startsWith("block:"):
    let b = parseInt(p[6 .. ^1])
    if hasCur() and b < blocks.len: blocks[b].name else: "Block"
  elif p.startsWith("groups:"): KindNames[ChanKind(parseInt(p[7 .. ^1]))]
  elif p.startsWith("list:"):
    let g = p[7 .. ^1]
    if g.len > 0: g else: "All " & KindNames[ChanKind(parseInt(p[5 .. 5]))]
  elif p.startsWith("series:"): p[7 .. ^1]
  elif p.startsWith("hub:"): p[6 .. ^1]
  else: "Ramsa TV"

proc searchable(p: string): bool =
  p notin ["sources", "settings", "recordings", "info", "person", "library", "log", "selftest"]

proc pageBody() =
  let p = nav.page
  let profT = profBegin("ramsa: page")
  defer: profEnd("ramsa: page", profT)
  if p == "home": homePage()
  elif p == "browse": browsePage()
  elif p == "library": libraryPage()
  elif p == "sources": sourcesPage()
  elif p == "settings": settingsPage()
  elif p == "recordings": recordingsPage()
  elif p == "log": logPage()
  elif p == "selftest": selfTestPage()
  elif not hasCur(): discard
  elif p == "info": infoPage()
  elif p == "person": personPage()
  elif p == "guidegrid": guideGridPage()
  elif p == "favs": chanRows(sources[curIdx()].favs, "favs", blk = -2)
  elif p == "recent": chanRows(sources[curIdx()].recent, "recs")
  elif p.startsWith("block:"):
    let b = parseInt(p[6 .. ^1])
    if b < blocks.len: chanRows(blocks[b].items, "blk" & $b, blk = b)
  elif p.startsWith("groups:"): groupsPage(ChanKind(parseInt(p[7 .. ^1])))
  elif p.startsWith("list:"): listPage(ChanKind(parseInt(p[5 .. 5])), p[7 .. ^1])
  elif p.startsWith("hub:"): hubPage(ChanKind(parseInt(p[4 .. 4])), p[6 .. ^1])
  elif p.startsWith("series:"): seriesPage()
