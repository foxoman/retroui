# Ramsa TV -- the player's screen: its bars, its panel, its keys.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- the player ---------------------------------------------------------------------------------------------------

proc clockText(ms: int): string =
  let s = max(0, ms) div 1000
  if s >= 3600: $(s div 3600) & ":" & align($((s div 60) mod 60), 2, '0') & ":" & align($(s mod 60), 2, '0')
  else: $(s div 60) & ":" & align($(s mod 60), 2, '0')

proc pill(id: Id; r0: Rect; label: string; primary = false): bool =
  let h = interact(id, r0)
  let r = pressShape(r0, h.down)
  roundRect(r, float(r.h) / 2, withAlpha(if primary: ui.theme.select else: color(255, 255, 255),
                                         if primary: (if h.down: 200 else: 255) elif h.down: 70 else: 40))
  let st = style(bold = true)
  let shown = tr(label)
  text(r.x + (r.w - textWidth(shown, st)) div 2, r.y + (r.h - lineHeight(st)) div 2, shown,
       color(255, 255, 255), st)
  if accessOn: accessNode(arButton, label, id = id, r = r0)
  h.clicked

proc roundGlyph(id: Id; cx, cy, d: int; glyph, name: string; size = 1.5; on = true; tint = color(255, 255, 255)): bool =
  let r = rect(cx - d div 2, cy - d div 2, d, d)
  let h = interact(id, r)
  # (a soft disc that grows under the finger and fades as it lets go)
  let p = easedTo(if h.down: 1.0 else: 0.0, ms = 160, key = "rg" & $id)
  if p > 0.01: disc(float(cx), float(cy), float(d) / 2 * (0.7 + 0.3 * p), withAlpha(color(255, 255, 255), int(46 * p)))
  let gs = style(size = size)
  text(cx - textWidth(glyph, gs) div 2, cy - lineHeight(gs) div 2, glyph,
       if on: tint else: color(96, 100, 112), gs)
  if accessOn: accessNode(arButton, name, id = id, r = r)
  h.clicked and on

proc setFull(on: bool) =
  if plFull == on: return
  plFull = on
  vidFull(on)

proc nowNext(c: Chan): string =
  let t = getTime().toUnix
  var now, next = ""
  var list = epg
  if list.len == 0 and c.tvg in guide: list = guide[c.tvg]
  for p in list:
    if p.start <= t and t < p.stop: now = p.title
    elif p.start > t and next.len == 0: next = p.title
  if now.len == 0 and list.len > 0 and list[0].stop == 0: now = list[0].title
  if now.len > 0 and next.len > 0: now & "  \xC2\xB7  Next: " & next
  elif now.len > 0: now
  elif next.len > 0: "Next: " & next
  else: ""

proc pickSecond(c: Chan): bool =
  ## (the list tapped while a second channel is being chosen: that one beside the first)
  if not plPickB: return false
  plPickB = false
  let u = playUrl(sources[srcIdxOf(c)], c, optTs)
  if u.len == 0 or c.kind == ckSeries and c.url.len == 0:
    toast("That one cannot play beside another")
    return true
  plB = c
  plBUrl = u
  plSoundB = false
  plVolFor = ""
  true

proc playerPanel(r: Rect) =
  ## The channels beside (or under) the picture with a search of their own: nothing typed, the
  ## list that plays; something typed, the whole playlist looked through. A tap changes channel.
  fill(r, ui.theme.window)
  # (1.0: the list is put away with the cross beside its search -- the player then has the
  # whole screen -- and brought back with the player's magnifier)
  pushFrame(rect(r.x, r.y, r.w - dp(46), 0))
  searchBar(plWords, "Search every channel", cancel = "")
  discard popFrame()
  if roundGlyph(idOf("plpanel:x"), r.x + r.w - dp(26), r.y + dp(26), dp(44), nfTimes, "Put the List Away", 1.2):
    plPanel = false
    plWords = ""
    if r.h >= ui.h * 2 div 3:              # (the list beside the picture: kept away next time too)
      optSide = false
      markDirty()
  let sh = dp(52)
  pushFrame(rect(r.x, r.y + sh, r.w, 0))
  beginPanel(r.h - sh, "tv:panel" & $(plWords.len > 0), plain = true)
  let w = plWords.strip.toLowerAscii
  if w.len == 0:
    # (the list read where it is: a copy of it was made every frame the panel showed)
    let hit = vlist(plList.len, proc (i: int): RowData = chanData(plList[i], playing = i == plAt), "plp")
    if hit.clicked >= 0 and pickSecond(plList[hit.clicked]): discard
    elif hit.clicked >= 0 and hit.clicked != plAt: watch(plList, hit.clicked)
    elif hit.held >= 0: chanMenuFor(plList[hit.held])
  else:
    if w != plFoundFor:
      plFoundFor = w
      plFound.setLen(0)
      let ws = w.splitWhitespace
      for i in 0 ..< chans.len:
        if chans[i].kind != ckSeries and matches(chans[i], ws) and not lockedChan(chans[i]): plFound.add i
    if plFound.len == 0: emptyState(nfSearch, "Nothing matches")
    else:
      let hit = vlist(plFound.len, proc (i: int): RowData = chanData(chans[plFound[i]]), "plf")
      if hit.clicked >= 0 and pickSecond(chans[plFound[hit.clicked]]): plWords = ""
      elif hit.clicked >= 0:
        let idx = plFound
        plWords = ""
        watchIdx(idx, hit.clicked)
      elif hit.held >= 0: chanMenuFor(chans[plFound[hit.held]])
  endPanel()
  discard popFrame()

proc openDlna() =
  dlnaOpen = true
  if not dlnaAsked:
    renderers.setLen(0)
    dlnaJob = job(proc (): seq[Renderer] {.gcsafe.} = dlnaFind())
    dlnaAsked = true

const NfRed = color(229, 9, 20)            # (the bar of the place a film is at, as the players of today draw it)

proc speedText(): string =
  formatFloat(plSpeed, ffDecimal, 2).strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'}) & "x"

proc optionKey(id: Id; r: Rect; glyph, label: string; stacked: bool; on = true): bool =
  ## One of the player's named keys along its foot: a sign and its word (the word under the
  ## sign where there is little room).
  let h = interact(id, r)
  let ink = if not on: color(92, 94, 100) elif h.down: color(170, 170, 174) else: color(255, 255, 255)
  let gs = style(size = if stacked: 1.2 else: 1.15)
  let ls = style(bold = true, size = if stacked: 0.78 else: 0.95)
  let lab = ellipsize(tr(label), if stacked: r.w - dp(4) else: r.w - textWidth(glyph, gs) - dp(16), ls)
  if h.down and on: roundRect(rect(r.x + dp(4), r.y + dp(2), r.w - dp(8), r.h - dp(4)), float(dp(10)), withAlpha(color(255, 255, 255), 26))
  if stacked:
    let th = lineHeight(gs) + lineHeight(ls) + dp(2)
    let y = r.y + (r.h - th) div 2
    text(r.x + (r.w - textWidth(glyph, gs)) div 2, y, glyph, ink, gs)
    text(r.x + (r.w - textWidth(lab, ls)) div 2, y + lineHeight(gs) + dp(2), lab, ink, ls)
  else:
    let total = textWidth(glyph, gs) + dp(9) + textWidth(lab, ls)
    let x = r.x + (r.w - total) div 2
    text(x, r.y + (r.h - lineHeight(gs)) div 2, glyph, ink, gs)
    text(x + textWidth(glyph, gs) + dp(9), r.y + (r.h - lineHeight(ls)) div 2, lab, ink, ls)
  if accessOn: accessNode(arButton, label, id = id, r = r)
  h.clicked and on

proc skipKey(id: Id; cx, cy: int; back: bool; on = true): bool =
  ## Ten seconds back, or on: the turning arrow with its 10 in it.
  result = roundGlyph(id, cx, cy, dp(56), if back: nfUndo else: nfRedo, if back: "Back 10 Seconds" else: "On 10 Seconds",
                      1.75, on = on)
  let ts = style(bold = true, size = 0.56)
  text(cx - textWidth("10", ts) div 2, cy - lineHeight(ts) div 2 + dp(1), "10",
       if on: color(255, 255, 255) else: color(96, 100, 112), ts)

proc scrubber(id: Id; r: Rect; pos, dur: int): int =
  ## The film's line: red as far as it was watched, a knob that grows under the finger. The
  ## place let go at, in milliseconds (-1: not let go this frame); while it is held, `plScrub`.
  result = -1
  let h = interact(id, r, focusable = false)
  let x0 = r.x + dp(10)
  let w = max(1, r.w - dp(20))
  var part = clamp(pos / max(1, dur), 0.0, 1.0)
  if h.down:
    part = clamp(float(ui.mx - x0) / float(w), 0.0, 1.0)
    plScrub = int(part * float(dur))
    plScrubbing = true
    plUiAt = ui.now
  elif plScrubbing:
    plScrubbing = false
    result = plScrub
  let cy = r.y + r.h div 2
  let th = if h.down: dp(6) else: dp(4)
  roundRect(rect(x0, cy - th div 2, w, th), float(th) / 2, color(84, 84, 88))
  if part > 0: roundRect(rect(x0, cy - th div 2, max(th, int(float(w) * part)), th), float(th) / 2, NfRed)
  disc(float(x0) + float(w) * part, float(cy), float(if h.down: dp(11) else: dp(7)), NfRed)
  if h.down:
    # (the time under the finger, on a small plate over the knob)
    let ts = style(bold = true)
    let lab = clockText(plScrub)
    let bw = textWidth(lab, ts) + dp(18)
    let bx = clamp(x0 + int(float(w) * part) - bw div 2, r.x, r.x + r.w - bw)
    let plate = rect(bx, r.y - lineHeight(ts) - dp(14), bw, lineHeight(ts) + dp(8))
    roundRect(plate, float(dp(6)), color(38, 38, 40))
    text(plate.x + dp(9), plate.y + dp(4), lab, color(255, 255, 255), ts)
  if accessOn: accessNode(arSlider, "Place in the film", id = id, r = r)

type TrackLine = tuple[label, detail, group, track, lang: string; on: bool]

proc trackColumn(title: string; list: seq[TrackLine]; r: Rect; key: string): int =
  ## A column of the sound's -- or the subtitles' -- choices: its name, then each choice on a
  ## line, the chosen one white with its check. The line tapped (-1 none).
  result = -1
  let hs = style(bold = true, size = 1.3)
  text(r.x + dp(34), r.y, tr(title), color(255, 255, 255), hs)
  let top = lineHeight(hs) + dp(14)
  pushFrame(rect(r.x, r.y + top, r.w, 0))
  beginPanel(r.h - top, "tv:trk" & key, plain = true)
  let base = idOf("trk:" & key)
  let g0 = ui.m.gap
  ui.m.gap = 0
  for i in 0 ..< list.len:
    template t: untyped = list[i]
    let row = place(0, dp(46), fill = true)
    let h = interact(base + Id(i + 1), row)
    if h.down: roundRect(row, float(dp(8)), withAlpha(color(255, 255, 255), 28))
    let ink = if t.on: color(255, 255, 255) else: color(164, 164, 168)
    let st = style(bold = t.on, size = 1.08)
    if t.on: text(row.x + dp(6), row.y + (row.h - lineHeight(st)) div 2, nfCheck, color(255, 255, 255), st)
    let ds = style(size = 0.85)
    let dw = if t.detail.len > 0: textWidth(t.detail, ds) + dp(12) else: 0
    text(row.x + dp(34), row.y + (row.h - lineHeight(st)) div 2, ellipsize(t.label, row.w - dp(40) - dw, st), ink, st)
    if dw > 0:
      text(row.x + row.w - dw + dp(4), row.y + (row.h - lineHeight(ds)) div 2, t.detail, color(120, 120, 126), ds)
    if accessOn: accessNode(arButton, t.label, id = base + Id(i + 1), r = row)
    if h.clicked: result = i
  ui.m.gap = g0
  endPanel()
  discard popFrame()

proc playerPage(whole: Rect) =
  ## Over the player, the whole screen: Audio and Subtitles side by side, or the speeds on
  ## their line -- as the players of today ask, not a list of buttons. The film goes on (its
  ## sound heard) behind it; the cross, Back or Esc closes it.
  fill(whole, color(12, 12, 13))
  var close = roundGlyph(idOf("plpg:x"), whole.x + whole.w - dp(36), whole.y + dp(36), dp(48), nfTimes, "Close", 1.5)
  if canInput():
    if backPressed():
      cancelClose()
      close = true
    elif keyHit(KeyEsc): close = true
  let pad = if whole.w < dp(520): dp(12) else: dp(40)
  if speedOpen:
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
    const names = ["0.5x", "0.75x", "1x (Normal)", "1.25x", "1.5x", "2x"]
    let hs = style(bold = true, size = 1.3)
    let cy = whole.y + whole.h div 2
    let title = tr("Playback Speed")
    text(whole.x + (whole.w - textWidth(title, hs)) div 2, cy - dp(92), title, color(255, 255, 255), hs)
    let lw = min(whole.w - 2 * pad - dp(40), dp(560))
    let x0 = whole.x + (whole.w - lw) div 2
    fill(rect(x0, cy - 1, lw, 2), color(110, 110, 114))
    for i, sp in speeds:
      let cx = x0 + lw * i div speeds.high
      let on = abs(plSpeed - sp) < 0.01
      let cell = rect(cx - lw div (2 * speeds.high), cy - dp(34), lw div speeds.high, dp(86))
      let h = interact(idOf("plpg:sp") + Id(i + 1), cell)
      if on:
        disc(float(cx), float(cy), float(dp(15)), color(255, 255, 255))
        disc(float(cx), float(cy), float(dp(11)), color(12, 12, 13))
        disc(float(cx), float(cy), float(dp(7)), color(255, 255, 255))
      else: disc(float(cx), float(cy), float(if h.down: dp(9) else: dp(6)), color(180, 180, 184))
      let ls = style(bold = on, size = if whole.w < dp(520): 0.8 else: 1.0)
      let lab = if whole.w < dp(520) and i == 2: "1x" else: names[i]
      text(cx - textWidth(lab, ls) div 2, cy + dp(26), lab, if on: color(255, 255, 255) else: color(164, 164, 168), ls)
      if accessOn: accessNode(arButton, names[i], id = idOf("plpg:sp") + Id(i + 1), r = cell)
      if h.clicked:
        plSpeed = sp
        discard exoCall("Speed", 0, $plSpeed)
        close = true
  else:
    var sound, subs: seq[TrackLine]
    var anySub = false
    for e in exo[0].tracks.split(';'):
      let f = e.split('|')
      if f.len < 5: continue
      let line: TrackLine = (f[3], (if f.len > 5: f[5] else: ""), f[1], f[2], (if f.len > 6: f[6] else: ""), f[4] == "1")
      if f[0] == "a": sound.add line
      else:
        subs.add line
        if line.on: anySub = true
    subs.insert((tr("Off"), "", "", "", "", not anySub), 0)
    if sound.len == 0: sound.add((tr("The film's own sound"), "", "", "", "", true))
    let top = whole.y + dp(74)
    let colW = min((whole.w - 3 * pad) div 2, dp(380))
    let x0 = whole.x + (whole.w - 2 * colW - pad) div 2
    let styleH = dp(64)
    let colH = whole.y + whole.h - top - dp(16) - styleH
    block:
      # (1.1: how the subtitles look -- their size, a dark plate behind them, white or yellow)
      let y = whole.y + whole.h - styleH
      fill(rect(x0, y - dp(6), 2 * colW + pad, 1), color(46, 46, 50))
      let ls = style(size = 0.9)
      text(x0 + dp(34), y + (dp(40) - lineHeight(ls)) div 2 + dp(6), tr("Subtitles' look"), color(164, 164, 168), ls)
      var kx = x0 + dp(34) + textWidth(tr("Subtitles' look"), ls) + dp(16)
      var changed = false
      proc choice(kid: int; label: string; on: bool): bool =
        let st = style(bold = on, size = 0.92)
        let r = rect(kx, y + dp(8), textWidth(tr(label), st) + dp(24), dp(36))
        let h = interact(idOf("plpg:ss") + Id(kid), r)
        roundRect(r, float(dp(18)), if on: color(255, 255, 255) elif h.down: color(70, 70, 74) else: color(38, 38, 41))
        text(r.x + dp(12), r.y + (r.h - lineHeight(st)) div 2, tr(label), if on: color(12, 12, 13) else: color(220, 220, 224), st)
        if accessOn: accessNode(arButton, label, id = idOf("plpg:ss") + Id(kid), r = r)
        kx += r.w + dp(8)
        h.clicked
      for i, nm in ["Small", "Medium", "Large"]:
        if choice(i + 1, nm, optSubSize == i):
          optSubSize = i
          changed = true
      kx += dp(10)
      if choice(5, "Plate", optSubBg):
        optSubBg = not optSubBg
        changed = true
      if choice(6, "Yellow", optSubYellow):
        optSubYellow = not optSubYellow
        changed = true
      if changed:
        markDirty()                      # (the look is given to the kit each frame: `cueLook`)
    let a = trackColumn("Audio", sound, rect(x0, top, colW, colH), "a")
    let s = trackColumn("Subtitles", subs, rect(x0 + colW + pad, top, colW, colH), "s")
    # (1.0: the language chosen is kept, and asked for again in the next film, episode or channel)
    if a >= 0 and sound[a].group.len > 0:
      discard exoCall("Track", 0, sound[a].group, sound[a].track)
      if sound[a].lang.len > 0:
        optAudioLang = sound[a].lang
        markDirty()
    if s == 0:
      discard exoCall("SubsOff")
      optSubLang = "off"
      markDirty()
    elif s > 0:
      discard exoCall("Track", 0, subs[s].group, subs[s].track)
      if subs[s].lang.len > 0:
        optSubLang = subs[s].lang
        markDirty()
    if a >= 0 or s >= 0:
      # (shown chosen at once: the player's own word follows in a moment)
      var parts = exo[0].tracks.split(';')
      for p in parts.mitems:
        var f = p.split('|')
        if f.len < 5: continue
        if a >= 0 and f[0] == "a": f[4] = if f[1] == sound[a].group and f[2] == sound[a].track: "1" else: "0"
        if s >= 0 and f[0] == "s": f[4] = if s > 0 and f[1] == subs[s].group and f[2] == subs[s].track: "1" else: "0"
        p = f.join("|")
      exo[0].tracks = parts.join(";")
  if close:
    tracksOpen = false
    speedOpen = false
    plUiAt = ui.now

proc introKey(): string =
  ## The series whose episode plays ("" none): its opening's end is kept under its number.
  if plAt >= 0 and plAt < plList.len and plList[plAt].kind == ckSeries and plList[plAt].hasExt and
     infoChan.kind == ckSeries and infoChan.hasId and epList.len > 0 and epList.len == plList.len and
     same(epList[0], plList[0]): infoChan.id
  else: ""

proc tvPlayer(whole0: Rect) =
  ## The channel or the film on the screen, as the players of today lay it out (2.9): the
  ## picture alone, and at a tap its keys round it -- along the top Back, the name, the star,
  ## a TV to send it to, the small window, the rest; along the foot ten seconds back, play, ten
  ## on (a channel: the one before, the next), the film's red line with what is left of it, and
  ## the named keys: Speed, Lock, Episodes, Audio & Subtitles, Next Episode. They go by
  ## themselves after a few seconds of playing. (The picture is the system's own view over the
  ## app's drawing, so the keys stand round it, not on it: it gives them room while they show.)
  if plAt < 0 or plAt >= plList.len:
    closePlayer()
    return
  let c = plList[plAt]
  let id = idOf("tvplayer")
  if inPictureInPicture():
    let all = rect(ui.winX, 0, ui.w, ui.h)
    fill(all, color(0, 0, 0))
    if plUrl.len > 0: discard showVideo(all, plUrl, c)
    return
  let whole = if plFull: rect(ui.winX, 0, ui.w, ui.h) else: whole0
  if tracksOpen or speedOpen:
    playerPage(whole)
    return
  let wide = whole.w >= dp(760)
  if not plPanelSet:
    plPanelSet = true
    plPanel = wide and optSide           # (a tablet: the list beside the picture, as it was left)
  var area = whole
  if wide and plPanel and not plLock:
    let sw = min(dp(330), whole.w * 2 div 5)
    playerPanel(rect(whole.x, whole.y, sw, whole.h))
    area = rect(whole.x + sw, whole.y, whole.w - sw, whole.h)
  fill(area, color(0, 0, 0))
  # whether the keys show
  if plUiFor != plUrl & $plAt:
    plUiFor = plUrl & $plAt
    plUiAt = ui.now
  let counting = nextFor.len > 0 and nextFor == plUrl & $plAt and plAt + 1 < plList.len
  if nextFor.len > 0 and not counting: nextFor = ""
  let stay = plPaused or (plPanel and not wide) or plUrl.len == 0 or plProblem or plScrubbing or plBUrl.len > 0 or
             numBuf.len > 0 or counting
  if ui.pressed and mouseIn(area) and not plLock and (stay or ui.now - plUiAt < 4500): plUiAt = ui.now
  let shown = not plLock and (stay or ui.now - plUiAt < 4500)
  if shown and not stay: wakeIn(max(16, 4500 - (ui.now - plUiAt)))
  let narrow = area.w < dp(560)
  let topH = if shown: dp(56) else: 0
  let optH = if narrow: dp(58) else: dp(52)
  var botH = if shown: dp(60) + dp(36) + optH + dp(8) else: 0
  let unlockShown = plLock and ui.now - plLockAt < 3000
  if unlockShown:
    botH = dp(72)
    wakeIn(max(16, 3000 - (ui.now - plLockAt)))
  # (1.5: "Skip Intro" -- while a series' opening plays, a key under the picture goes past it;
  # where it ends is said once for the series, from the three dots)
  let ik = introKey()
  let introEnd = if ik.len > 0: intros.getOrDefault(ik) else: 0
  let skipOn = introEnd > 0 and plVod and plPos > 0 and plPos < introEnd - 1500 and not plLock and not counting
  # (2.0: the picture fills its place and the keys are drawn on it -- the kit lays the video
  # under the app's drawing --; a phone with its list open keeps the keys round a small picture)
  let split = plBUrl.len > 0 and useExo()
  let overlay = optOnPicture and not (plPanel and not wide) and not split
  let top = rect(area.x, area.y, area.w, topH)
  let foot = rect(area.x, area.y + area.h - botH, area.w, botH)
  # (the keys round the picture: "Skip Intro" has a strip of its own under it)
  let keyStrip = if skipOn and not overlay: dp(56) else: 0
  var mid = if overlay: area else: rect(area.x, area.y + topH, area.w, area.h - topH - botH - keyStrip)
  # (a phone with the list asked for: the picture keeps playing over it)
  if plPanel and not wide and not plLock:
    let vh = clamp(mid.w * 9 div 16, dp(120), mid.h * 45 div 100)
    playerPanel(rect(mid.x, mid.y + vh, mid.w, mid.h - vh))
    mid.h = vh
  var ev: VideoEvent
  var midA = mid
  var midB = mid
  if split:
    if mid.w >= mid.h:
      midA.w = mid.w div 2
      midB = rect(mid.x + midA.w, mid.y, mid.w - midA.w, mid.h)
    else:
      midA.h = mid.h div 2
      midB = rect(mid.x, mid.y + midA.h, mid.w, mid.h - midA.h)
  let vidA = if split: rect(midA.x + dp(3), midA.y + dp(3), midA.w - dp(6), midA.h - dp(6)) else: midA
  # (the picture first: what is drawn and pressed after it is on it)
  if counting:
    # (1.4: an episode to its end -- the next one's card where the picture was, counted down to;
    # the picture's own view is not drawn, so it gives the card its place)
    template nx: untyped = plList[plAt + 1]
    ev = VideoEvent(durationMs: plDur, positionMs: plDur)
    when defined(android):
      # (1.6: while it is counted down to, the next episode is opened and held -- it starts at
      # once when the count ends)
      if useExo() and nextWarm != nextFor and hasCur():
        nextWarm = nextFor
        let nu = playUrl(sources[srcIdxOf(nx)], nx, optTs)
        if nu.len > 0 and nu != exo[0].url:
          closeGlueView(SlotName[0])
          if exoCall("Open", 0, nu, flatText(nx.ua), flatText(nx.rf), if optLight: "1" else: "0", optAudioLang,
                     optSubLang, "", if optOnPicture: "1" else: "0").len > 0:
            exo[0] = ExoSlot(url: nu)
            exo[0].buffering = true
            discard exoCall("Pause")
    let still = logo(nx.logo, big = true)
    if still != nil: coverDraw(mid, still)
    else:
      let soft = logo(infoChan.logo, soft = true)
      if soft != nil: coverDraw(mid, soft)
    fill(mid, withAlpha(color(0, 0, 0), 170))
    let left = nextDue - ui.now
    let cy = mid.y + mid.h div 2
    let cap = style(bold = true, size = 0.85)
    let big = style(bold = true, size = 1.45)
    let capT = tr("NEXT EPISODE")
    text(mid.x + (mid.w - textWidth(capT, cap)) div 2, cy - dp(74), capT, ui.theme.select, cap)
    let nm = ellipsize(nx.name, mid.w - dp(40), big)
    text(mid.x + (mid.w - textWidth(nm, big)) div 2, cy - dp(52), nm, color(255, 255, 255), big)
    let about = epLen.getOrDefault(nx.id)
    if about.len > 0: text(mid.x + (mid.w - textWidth(about)) div 2, cy - dp(18), about, color(190, 190, 196))
    let bw = dp(170)
    let gap = dp(12)
    let by = cy + dp(18)
    var goNext = false
    if nextOff:
      if pill(id + 41, rect(mid.x + (mid.w - bw) div 2, by, bw, dp(44)), nfPlay & "   " & tr("Play Next"), primary = true):
        goNext = true
    else:
      let secs = clamp((left + 999) div 1000, 0, 9)
      let pr = rect(mid.x + (mid.w - 2 * bw - gap) div 2, by, bw, dp(44))
      # (the key fills as the seconds go)
      roundRect(pr, float(pr.h) / 2, withAlpha(color(255, 255, 255), 40))
      let fillW = clamp(int(float(pr.w) * (1.0 - float(max(0, left)) / 6000.0)), pr.h, pr.w)
      roundRect(rect(pr.x, pr.y, fillW, pr.h), float(pr.h) / 2, ui.theme.select)
      let h = interact(id + 41, pr)
      let st = style(bold = true)
      let lab = nfPlay & "   " & tr("Next in") & " " & $secs
      text(pr.x + (pr.w - textWidth(lab, st)) div 2, pr.y + (pr.h - lineHeight(st)) div 2, lab, color(255, 255, 255), st)
      if accessOn: accessNode(arButton, "Play the next episode", id = id + 41, r = pr)
      if h.clicked or left <= 0: goNext = true
      if pill(id + 42, rect(pr.x + bw + gap, by, bw, dp(44)), "Cancel"):
        nextOff = true
        haptic()
      wakeIn(50)
    if goNext:
      nextFor = ""
      let warmed = nextWarm.len > 0
      nextWarm = ""
      watch(plList, plAt + 1)
      if warmed: vidPlay(true)
      return
  elif plUrl.len > 0:
    # (2.0.11: under the app's drawing the picture's place is see-through -- in a window not the
    # whole screen the desktop showed round a film less tall than it. The place is the film's
    # own shape, the rest stays the app's black.)
    var picA = vidA
    if optOnPicture and useExo() and plShape == 0:
      # (its size not told yet: a film's usual shape meanwhile)
      let known = exo[0].vw > 0 and exo[0].vh > 0 and exo[0].url == plUrl
      let (vw, vh) = if known: (exo[0].vw, exo[0].vh) else: (16, 9)
      let k = min(vidA.w / vw, vidA.h / vh)
      let (pw, ph) = (max(2, int(vw.float * k)), max(2, int(vh.float * k)))
      picA = rect(vidA.x + (vidA.w - pw) div 2, vidA.y + (vidA.h - ph) div 2, pw, ph)
    ev = showVideo(vidA, plUrl, c, under = optOnPicture)   # (2.7: the whole place -- the kit's player fits the film in it)
    when not defined(android):
      if getEnv("RETROTV_NEXT").len > 0 and c.kind == ckSeries and nextFor.len == 0 and plAt + 1 < plList.len and
         not nextOff:
        ev.ended = true
        ev.durationMs = 2_580_000
    if ev.playing:
      plPaused = false
      dead.excl(if plOrig.len > 0: plOrig else: plUrl)
    elif ev.error.len > 0 and plOrig.len > 0:
      # (the remembered quality no longer answers: forgotten, the address as listed again)
      variants.del(plOrig)
      plUrl = plOrig
      plOrig = ""
      vidClose()
      reset(ev)
  when defined(android):
    if optOnPicture and not counting and exo[0].cue.len > 0 and useExo():
      # (2.8: the subtitles on the picture drawn by the kit's own `drawCue`, their look the user's
      # -- above the keys while they show)
      drawCue(rect(vidA.x, vidA.y, vidA.w, (if overlay and shown: foot.y - dp(6) else: vidA.y + vidA.h - dp(20)) - vidA.y),
              exo[0].cue, cueLook())
  if overlay and shown and not counting:
    # (the keys' shade on the picture: dark at its top and foot, clear between)
    gradientFill(rect(area.x, area.y, area.w, topH + dp(40)), withAlpha(color(0, 0, 0), 200), withAlpha(color(0, 0, 0), 1))
    gradientFill(rect(area.x, foot.y - dp(70), area.w, botH + dp(70)), withAlpha(color(0, 0, 0), 1), withAlpha(color(0, 0, 0), 225))
  # (2.0.2: before the picture's own tap -- the first control under a finger takes its press)
  if skipOn or (plVod and c.kind == ckSeries and plAt + 1 < plList.len and plDur > 120_000 and
                plDur - plPos < 20_000 and plDur - plPos > 0 and not counting and not plLock and overlay):
    # (on the picture, at its right above the keys: "Skip Intro" while the opening plays; in an
    # episode's last twenty seconds, the next one -- the credits need not be sat through)
    let nextKey = not skipOn
    let pw = if nextKey: dp(190) else: dp(150)
    let ky = if overlay: foot.y - dp(40) - dp(18) - (if botH == 0: dp(10) else: 0) else: mid.y + mid.h + dp(8)
    let key = rect(area.x + area.w - pw - dp(18), ky, pw, dp(40))
    let h = interact(id + 45, key)
    let kr = pressShape(key, h.down)
    roundRect(kr, float(dp(8)), if h.down: color(230, 230, 234) else: color(255, 255, 255))
    let st = style(bold = true)
    let lab = if nextKey: nfPlay & "   " & tr("Next Episode") & "  " & $((plDur - plPos + 999) div 1000)
              else: tr("Skip Intro") & "   " & nfForward
    text(kr.x + (kr.w - textWidth(lab, st)) div 2, kr.y + (kr.h - lineHeight(st)) div 2, lab, color(16, 16, 18), st)
    if accessOn: accessNode(arButton, (if nextKey: "Next Episode" else: "Skip Intro"), id = id + 45, r = key)
    if h.clicked or (canInput() and keyHit(KeyS)):
      haptic()
      if nextKey:
        positions[if plOrig.len > 0: plOrig else: plUrl] = plDur
        watch(plList, plAt + 1)
        return
      else:
        vidSeek(introEnd)
        plPos = introEnd
    if nextKey: wakeIn(500)
  if split:
    # (two channels side by side -- one over the other on a tall screen --, the sound from the
    # one with the colored edge; a tap on the other gives it the sound)
    fill(if plSoundB: rect(midB.x, midB.y, midB.w, dp(3)) else: rect(midA.x, midA.y, midA.w, dp(3)), NfRed)
    let e = dp(3)
    discard showVideo(rect(midB.x + e, midB.y + e, midB.w - 2 * e, midB.h - 2 * e), plBUrl, plB, slot = 1,
                      under = optOnPicture)
    let tapA = interact(id + 20, midA, focusable = false)
    let tapB = interact(id + 21, midB, focusable = false)
    if (tapB.clicked and not plSoundB) or (tapA.clicked and plSoundB):
      plSoundB = not plSoundB
      plVolFor = ""
    if plVolFor != plBUrl & $plSoundB and exo[1].shown and exo[0].shown:
      plVolFor = plBUrl & $plSoundB
      discard exoCall("Volume", 0, if plSoundB: "0" else: "1")
      discard exoCall("Volume", 1, if plSoundB: "1" else: "0")
  let live = ev.durationMs <= 0
  plVod = not live
  plPos = ev.positionMs
  plDur = ev.durationMs
  if live:
    if not plPaused and shown: wakeIn(1000)
  else:
    if optResume and not plResumed:
      plResumed = true
      let was = positions.getOrDefault(plUrl)
      if was > 15_000 and was < ev.durationMs - 30_000:
        vidSeek(was)
        toast("Going on from " & clockText(was))
    if ui.now - plPosAt > 5000 and ev.positionMs > 0:
      plPosAt = ui.now
      positions[if plOrig.len > 0: plOrig else: plUrl] = ev.positionMs
      inc viewGen
      durs[if plOrig.len > 0: plOrig else: plUrl] = ev.durationMs
      markDirty()
      if positions.len > 300:
        for k in positions.keys:
          positions.del(k)
          break
  if ev.error.len > 0 and not triedBackup and c.url.len > 0:
    # (it will not play: the same channel listed again with another address is tried, once)
    triedBackup = true
    for n in 0 ..< chans.len:
      if chans[n].name == c.name and chans[n].url.len > 0 and chans[n].url != c.url and chans[n].url notin dead:
        dead.incl c.url
        vidClose()
        plUrl = chans[n].url
        plOrig = ""
        ev = VideoEvent()
        toast("Trying this channel's other address")
        break
  if ev.ended and not live and c.kind == ckSeries and plAt < plList.len - 1 and not counting:
    # (an episode to its end: the next one, after a count of six the viewer can stop)
    nextFor = plUrl & $plAt
    nextDue = ui.now + 6000
    nextOff = false
    ui.redraw = true
  let problem = if plErr.len > 0: plErr elif ev.error.len > 0: ev.error else: ""
  plProblem = problem.len > 0 or (plUrl.len == 0 and linkAsked)
  if problem.len > 0: note("Player: " & c.name & ": " & problem)
  if plProblem:
    let msg = if problem.len > 0: problem else: "Asking the portal for the channel..."
    let e = ellipsize(msg, mid.w - dp(24))
    if problem.len == 0: spin(mid.x + mid.w div 2, mid.y + mid.h div 2 - FontH - dp(26), dp(14), color(220, 222, 228))
    text(mid.x + (mid.w - textWidth(e)) div 2, mid.y + mid.h div 2 - FontH, e,
         if problem.len > 0: color(255, 150, 150) else: color(200, 204, 216))
    if problem.len > 0 and hasCur() and sources[srcIdxOf(c)].kind == skXtream and c.kind == ckLive and
       c.url.len == 0 and not plTs:
      let r = rect(mid.x + (mid.w - dp(200)) div 2, mid.y + mid.h div 2 + dp(10), dp(200), dp(34))
      if pill(id + 12, r, "Try the Other Stream"):
        plTs = true
        plUrl = playUrl(sources[srcIdxOf(c)], c, not optTs)
        vidClose()
  var done, prev, next = false
  if unlockShown:
    # (locked: nothing answers but this)
    let lab = nfUnlock & "   " & tr("Tap to Unlock")
    let st = style(bold = true)
    let pw = textWidth(lab, st) + dp(40)
    let pr = rect(foot.x + (foot.w - pw) div 2, foot.y + (foot.h - dp(44)) div 2, pw, dp(44))
    let h = interact(id + 30, pr)
    roundRect(pressShape(pr, h.down), float(dp(22)), color(46, 46, 50))
    roundFrame(pr, float(dp(22)), 1, color(110, 110, 116))
    text(pr.x + dp(20), pr.y + (pr.h - lineHeight(st)) div 2, lab, color(255, 255, 255), st)
    if accessOn: accessNode(arButton, "Unlock", id = id + 30, r = pr)
    if h.clicked:
      plLock = false
      plUiAt = ui.now
  if shown:
    # ---- along the top: Back, the name, the keys of what it is ----
    done = roundGlyph(id + 1, top.x + dp(30), top.y + topH div 2, dp(46), nfArrowLeft, "Back", 1.35)
    var bx = top.x + top.w - dp(30)
    let by = top.y + topH div 2
    proc topKey(kid: Id; glyph, name: string; on = true; tint = color(255, 255, 255)): bool =
      result = roundGlyph(kid, bx, by, dp(44), glyph, name, 1.2, on = on, tint = tint)
      bx -= dp(46)
    if topKey(id + 10, nfEllipsisH, "More: Guide, Record, Sleep Timer"): plMore = true
    if topKey(id + 7, nfSearch, "Channels and Search", tint = if plPanel: color(255, 92, 108) else: color(255, 255, 255)):
      plPanel = not plPanel
      plWords = ""
      if wide:
        optSide = plPanel
        markDirty()
    if topKey(id + 2, if plFull: nfCompress else: nfExpand, "Whole Screen", on = plUrl.len > 0): setFull(not plFull)
    if not narrow:
      when defined(android):
        if topKey(id + 13, nfWindowRestore, "Small Window", on = plUrl.len > 0):
          if not pictureInPicture(): toast("This device has no small window for apps")
      if topKey(id + 14, nfDesktop, "Send to a TV", on = plUrl.len > 0): openDlna()
    let fav = isFav(c)
    if topKey(id + 3, if fav: nfStar else: nfStarO, if fav: "Out of Your Channels" else: "Keep in Your Channels",
              tint = if fav: color(246, 190, 60) else: color(255, 255, 255)): toggleFav(c)
    if recOn:
      # (the red light, breathing, while a recording goes on)
      let k = 0.55 + 0.45 * abs(1 - 2 * float((ui.now div 10) mod 100) / 100)
      disc(float(bx), float(by), float(dp(6)), withAlpha(LiveRed, int(255 * k)))
      wakeInShown(rect(bx - dp(8), by - dp(8), dp(16), dp(16)), 60)
      bx -= dp(24)
    block:
      # (the name in the middle of the bar where it fits there, else between the keys)
      let st = style(bold = true, size = 1.08)
      let l1 = if plTitle.len > 0: plTitle else: c.name
      let l2 = if plTitle.len > 0: c.name elif c.g != 0: c.group else: KindNames[c.kind]
      let left = top.x + dp(60)
      let right = bx + dp(14)
      let room = max(dp(40), right - left)
      let a = ellipsize(l1, room, st)
      let ss = style(size = 0.88)
      let b = ellipsize(l2, room, ss)
      proc centred(w: int): int =
        let x = top.x + (top.w - w) div 2
        if x < left or x + w > right: left + (room - w) div 2 else: x
      let y = top.y + (topH - lineHeight(st) - lineHeight(ss)) div 2
      text(centred(textWidth(a, st)), y, a, color(255, 255, 255), st)
      text(centred(textWidth(b, ss)), y + lineHeight(st), b, color(164, 164, 170), ss)
    # ---- along the foot: back, play, on; the line; the named keys ----
    let cx = foot.x + foot.w div 2
    let cy = foot.y + dp(30)
    let gapX = if narrow: dp(84) else: dp(112)
    if live:
      prev = roundGlyph(id + 4, cx - gapX, cy, dp(56), nfStepBackward, "The channel before", 1.5, on = plAt > 0)
      next = roundGlyph(id + 6, cx + gapX, cy, dp(56), nfStepForward, "The next channel", 1.5, on = plAt < plList.len - 1)
    else:
      if skipKey(id + 4, cx - gapX, cy, back = true): vidSeek(max(0, ev.positionMs - 10_000))
      if skipKey(id + 6, cx + gapX, cy, back = false): vidSeek(min(max(0, ev.durationMs - 1000), ev.positionMs + 10_000))
    if exo[0].buffering and useExo() and not plPaused and plUrl.len > 0 and not plProblem:
      spin(cx, cy, dp(15), color(255, 255, 255))
      wakeIn(60)
    elif roundGlyph(id + 5, cx, cy, dp(64), if plPaused: nfPlay else: nfPause, if plPaused: "Play" else: "Pause", 2.3,
                    on = plUrl.len > 0):
      plPaused = not plPaused
      vidPlay(not plPaused)
    let line = rect(foot.x, foot.y + dp(60), foot.w, dp(36))
    let tst = style(bold = true, size = 0.92)
    if live:
      let pillW = textWidth("LIVE", tst) + dp(14)
      let pr = rect(line.x + dp(14), line.y + (line.h - lineHeight(tst) - dp(4)) div 2, pillW, lineHeight(tst) + dp(4))
      roundRect(pr, float(dp(4)), NfRed)
      text(pr.x + dp(7), pr.y + dp(2), "LIVE", color(255, 255, 255), tst)
      let t = if numBuf.len > 0: "CH " & numBuf
              elif recOn: "REC " & clockText(ui.now - recSince)
              else: clockText(ui.now - plSince)
      text(line.x + line.w - dp(14) - textWidth(t, tst), line.y + (line.h - lineHeight(tst)) div 2, t,
           if recOn: LiveRed else: color(200, 204, 216), tst)
      var words = nowNext(c)
      if words.len == 0 and useExo(): words = exo[0].format
      if words.len > 0:
        let lx = pr.x + pr.w + dp(10)
        text(lx, line.y + (line.h - FontH) div 2, ellipsize(words, line.x + line.w - dp(100) - lx), color(255, 255, 255))
    else:
      let shownPos = if plScrubbing: plScrub else: ev.positionMs
      let left = clockText(max(0, ev.durationMs - shownPos))
      let tw = textWidth("0:00:00", tst) + dp(22)
      text(line.x + line.w - dp(14) - textWidth(left, tst), line.y + (line.h - lineHeight(tst)) div 2, left,
           color(255, 255, 255), tst)
      let to = scrubber(id + 8, rect(line.x + dp(6), line.y, line.w - tw - dp(6), line.h), ev.positionMs, ev.durationMs)
      if to >= 0: vidSeek(to)
    var opts: seq[tuple[glyph, label, what: string; on: bool]]
    if useExo() and not live: opts.add (nfClock, "Speed (" & speedText() & ")", "speed", true)
    opts.add (nfLock, "Lock", "lock", plUrl.len > 0)
    opts.add (nfList, (if c.kind == ckSeries: "Episodes" elif c.kind == ckLive: "Channels" elif narrow: "More" else: "More to Watch"), "list", true)
    if useExo(): opts.add (nfComment, (if narrow: "Audio & Subs" else: "Audio & Subtitles"), "tracks", plUrl.len > 0)
    opts.add (nfStepForward, (if c.kind == ckSeries: "Next Episode" elif c.kind == ckLive: "Next Channel" else: "Next"),
              "next", plAt < plList.len - 1)
    let ow = foot.w div opts.len
    for i, o in opts:
      if optionKey(id + 40 + Id(i), rect(foot.x + i * ow, foot.y + dp(96), ow, optH), o.glyph, o.label, narrow, on = o.on):
        case o.what
        of "speed": speedOpen = true
        of "lock":
          plLock = true
          plLockAt = ui.now
          haptic()
          toast("Locked: tap the picture to unlock", glyph = nfLock)
        of "list":
          plPanel = not plPanel
          plWords = ""
          if wide:
            optSide = plPanel
            markDirty()
        of "tracks": tracksOpen = true
        of "next": next = true
        else: discard
  if canInput() and not keyboardUp() and not anySheet() and not plLock:
    # (a remote's or a keyboard's keys: each also brings the player's keys back)
    var used = true
    if keyHit(KeyPageUp): prev = plAt > 0
    elif keyHit(KeyPageDown): next = plAt < plList.len - 1
    elif ui.focus == 0 or not plPanel:
      if keyHit(KeyUp) and not plPanel: prev = plAt > 0
      elif keyHit(KeyDown) and not plPanel: next = plAt < plList.len - 1
      elif keyHit(KeyLeft) and not live: vidSeek(max(0, ev.positionMs - 10_000))
      elif keyHit(KeyRight) and not live: vidSeek(min(ev.durationMs - 1000, ev.positionMs + 10_000))
      elif keyHit(KeySpace) or (keyHit(KeyEnter) and ui.focus == 0):
        plPaused = not plPaused
        vidPlay(not plPaused)
      else: used = false
    else: used = false
    for k in Key0 .. Key9:
      if keyHit(k) and plWords.len == 0 and numBuf.len < 5:
        numBuf.add char(ord('0') + ord(k) - ord(Key0))
        numAt = ui.now
        used = true
    if used: plUiAt = ui.now
  if numBuf.len > 0:
    # (a channel's number typed: gone to a moment after the last digit)
    if ui.now - numAt > 1500:
      let n = try: parseInt(numBuf) except ValueError: 0
      numBuf = ""
      if n >= 1 and n <= plList.len and n - 1 != plAt:
        watch(plList, n - 1)
        return
    else: wakeIn(300)
  # (what plays, for the system: the notification's controls, a headset's keys)
  setNowPlaying(NowPlaying(title: c.name, artist: (if c.g != 0: c.group else: "Ramsa TV"),
                           playing: not plPaused, video: true, canNext: plAt < plList.len - 1,
                           canPrevious: plAt > 0, canSeek: not live, positionMs: ev.positionMs,
                           durationMs: ev.durationMs, artPath: plArt))
  if canInput():
    if backPressed():
      cancelClose()
      if plLock: plLockAt = ui.now       # (locked: Back shows the key that unlocks)
      elif plPanel and not wide: plPanel = false
      elif plFull: setFull(false)
      else: done = true
    elif keyHit(KeyEsc):
      if plLock: plLockAt = ui.now
      elif plFull: setFull(false)
      else: done = true
  when defined(android):
    # (1.5: leaving the app while it plays puts it in the small window by itself)
    if useExo():
      let want = optAutoPip and not plPaused and not plProblem and plBUrl.len == 0
      if want != autoPipSet:
        autoPipSet = want
        setAutoPip(want, 16, 9)            # (2.0: the kit's own)
  if useExo():
    # (the app left, not in its small window: paused -- the kit's own player does this by itself)
    if ui.paused and not inPictureInPicture() and not optBg:
      if not plPaused and not pausedAway:
        pausedAway = true
        vidPlay(false)
    elif pausedAway:
      pausedAway = false
      if not plPaused: vidPlay(true)
  if prev: watch(plList, plAt - 1)
  elif next: watch(plList, plAt + 1)
  elif done: closePlayer()
  if not split:
    # (2.0.3: asked last -- the first control under a finger takes its press, so every key drawn
    # on the picture, the one that unlocks too, is asked before the picture's own tap)
    # (a tap on the picture: its keys shown, or put away; locked: the key that unlocks)
    # (2.0.2: the keys drawn on the picture have their own places -- the top bar, the foot --:
    # the picture's tap and slides are between them, or the tap took the keys' presses)
    let touch = mid
    let tap = interact(id + 9, touch, focusable = false, whole = true)   # (kit 0.99.3: the keys on it are its parts)
    let leftHalf = plDragX0 < mid.x + mid.w div 2
    if ui.pressed and mouseIn(touch) and not plLock:
      plDragY0 = ui.my
      plDragX0 = ui.mx
      plDragOn = false
      plDragVal = if ui.mx < mid.x + mid.w div 2: screenBrightness() else: volume()
      if plDragVal < 0: plDragVal = 0.5
    if tap.down and not plLock and not ui.gesturing and not plScrubbing:
      # (1.0: a finger slid up or down the picture -- the screen's light on its left half, the
      # sound on its right, the system's own bar showing it)
      let dy = plDragY0 - ui.my
      if not plDragOn and abs(dy) > dp(26) and abs(ui.mx - plDragX0) < dp(48): plDragOn = true
      if plDragOn:
        let v = clamp(plDragVal + float(dy) / float(max(1, mid.h * 7 div 10)), 0.0, 1.0)
        if leftHalf:
          if canScreenBrightness():
            setScreenBrightness(max(0.02, v))
            brightSet = true
        else: setVolume(v, show = true)
    if ui.gesturing and mouseIn(touch) and not plLock and useExo():
      # (two fingers apart: the picture fills the screen; together: whole again)
      plPinch += ui.pinch
      if abs(plPinch) > float(dp(36)) and ui.now - plPinchAt > 500:
        plPinchAt = ui.now
        let want = if plPinch > 0: 1 else: 0
        plPinch = 0
        if want != plShape:
          plShape = want
          markDirty()
          discard exoCall("Shape", 0, $plShape)
          haptic()
    elif not ui.gesturing: plPinch = 0
    if tap.clicked:
      if plDragOn: plDragOn = false        # (a slide ended, not a tap)
      elif plLock: plLockAt = ui.now
      else:
        let side = if ui.mx < mid.x + mid.w * 2 div 5: -1 elif ui.mx > mid.x + mid.w * 3 div 5: 1 else: 0
        if plVod and side != 0 and side == plTapSide and ui.now - plTapAt < 360:
          # (twice on a side: ten seconds back, or on -- and its keys as they were)
          vidSeek(clamp(plPos + side * 10_000, 0, max(0, plDur - 1000)))
          plUiAt = plUiWas
          plTapAt = -100_000
          haptic()
        else:
          plTapAt = ui.now
          plTapSide = side
          plUiWas = plUiAt
          if shown and not stay: plUiAt = -100_000
          else: plUiAt = ui.now


proc playerSheetsOpen() =
  if not plOpen or plAt < 0 or plAt >= plList.len: return
  let c = plList[plAt]
  var acts = @["Guide", if recOn: "Stop Recording" else: "Record", "Sleep Timer"]
  if lastAt >= 0 and lastAt < lastList.len:
    var nm = lastList[lastAt].name
    if nm.runeLen > 24: nm = nm.runeSubStr(0, 23) & "\xE2\x80\xA6"       # (a long name does not widen the menu)
    acts.insert("Back to " & nm, 0)
  if useExo():
    acts.add "Picture: " & ["Whole", "Filling the Screen", "Stretched"][plShape]
    acts.add(if plBUrl.len > 0: "Close the Second Channel" else: "Second Channel Beside")
  when defined(android): acts.add "Small Window"
  let ik = introKey()
  if ik.len > 0 and plVod:
    acts.add(if ik in intros: "Skip Intro: Forget Where It Ends" else: "Skip Intro: The Intro Ends Here")
  if canKeep(c) and not c.url.startsWith(recDir()): acts.add "Download"
  acts.add ["Send to a TV (DLNA)", "Channel Info", "Open in Another Player"]
  let m = actionSheet(plMore, if plTitle.len > 0: plTitle else: c.name, acts)
  let chosen = if m >= 0: acts[m] else: ""
  if chosen.startsWith("Back to "):
    let (l, a) = (lastList, lastAt)
    watch(l, a)
    return
  elif chosen.startsWith("Picture: "):
    plShape = (plShape + 1) mod 3
    markDirty()
    discard exoCall("Shape", 0, $plShape)
    if plBUrl.len > 0: discard exoCall("Shape", 1, $plShape)
    toast("Picture: " & ["whole", "filling the screen", "stretched"][plShape])
  case chosen
  of "Guide":
    guideOpen = true
    template s: untyped = sources[srcIdxOf(c)]
    if s.kind == skXtream and c.kind == ckLive and c.id.len > 0 and xtGuide.len == 0 and not xtGuideAsked:
      let p = bare(s)
      let sid = c.id
      xtGuideJob = job(proc (): seq[Programme] {.gcsafe.} = loadGuideXt(p, sid))
      xtGuideAsked = true
  of "Record": startRecording(c)
  of "Download": startDownload(c)
  of "Skip Intro: The Intro Ends Here":
    if plPos > 3000:
      intros[ik] = plPos
      markDirty()
      toast("Skip Intro is shown on every episode, up to " & clockText(plPos), glyph = nfCheck)
    else: toast("Play to the end of the opening first, then choose this")
  of "Skip Intro: Forget Where It Ends":
    intros.del(ik)
    markDirty()
  of "Stop Recording": recJob.cancel()
  of "Sleep Timer": sleepOpen = true
  of "Small Window":
    if not pictureInPicture(): toast("This device has no small window for apps")
  of "Second Channel Beside":
    plPickB = true
    plPanel = true
    toast("Choose the second channel from the list")
  of "Close the Second Channel":
    exoClose(1)
    plBUrl = ""
    plSoundB = false
    discard exoCall("Volume", 0, "1")
  of "Send to a TV (DLNA)": openDlna()
  of "Channel Info":
    cardChan = c
    cardOpen = true
  of "Open in Another Player":
    if plUrl.len > 0:
      vidPlay(false)
      plPaused = true
      if not openUrl(if plOrig.len > 0: plOrig else: plUrl): toast("No other app took the address")
  else: discard
  # a TV on the network
  bottomSheet(dlnaOpen, "Send to a TV"):
    if dlnaAsked: waiting("Looking for TVs on this network...", h = dp(150))
    elif renderers.len == 0:
      emptyState(nfDesktop, "No TV answered", h = dp(150),
                 detail = "The TV must be on the same Wi-Fi and take DLNA (most smart TVs do).")
    else:
      tableGroup(""):
        for i, r in renderers:
          if tableRow(r.name, "", taChevron, glyph = nfDesktop, key = "dl" & $i).clicked and not dlnaSending:
            let (rr, url, name) = (r, (if plOrig.len > 0: plOrig else: plUrl), c.name)
            dlnaTo = r.name
            dlnaSend = job(proc (): string {.gcsafe.} = dlnaPlay(rr, url, name))
            dlnaSending = true
            dlnaOpen = false
    if button("Look Again", enabled = not dlnaAsked):
      dlnaJob = job(proc (): seq[Renderer] {.gcsafe.} = dlnaFind())
      dlnaAsked = true
  bottomSheet(guideOpen, "Guide: " & c.name):
    var list = xtGuide
    if list.len == 0 and c.tvg in guide: list = guide[c.tvg]
    if list.len == 0: list = epg
    if xtGuideAsked: waiting("The guide is on its way", h = dp(160))
    elif list.len == 0:
      emptyState(nfCalendar, "No guide for this channel", h = dp(180),
                 detail = "An Xtream account brings its own; an M3U list needs a guide link (Playlists, hold, Change).")
    else:
      let t = getTime().toUnix
      beginPanel(min(dp(420), ui.h * 55 div 100), "tv:guide", plain = true)
      tableGroup(""):
        for i in 0 ..< list.len:
          template p: untyped = list[i]
          let nowOnAir = p.start <= t and t < p.stop
          let canWatch = p.stop != 0 and p.stop <= t and
                         ((p.archive and c.ext == "arch") or (c.cu.len > 0 and catchUrl(c, p.start, p.stop, t).len > 0))
          if p.stop != 0 and p.stop < t and not canWatch and i < list.len - 12: continue
          let whenText = if p.start > 0: fromUnix(p.start).local.format("ddd HH:mm") else: ""
          let later = p.start > t
          let h = tableRow(p.title, if nowOnAir: "NOW" elif canWatch: "Watch" elif later: "Record" else: "",
                           if canWatch: taChevron else: taNone, subtitle = whenText, key = "g" & $i,
                           selected = nowOnAir)
          if h.clicked and later:
            let u = recUrlOf(c)
            if not isHls(u): toast("Only HLS streams (.m3u8) can be recorded")
            else:
              timers.add (c.name & " - " & p.title, u, p.start, if p.stop > p.start: p.stop else: p.start + 3600)
              markDirty()
              toast("It will be recorded at its time, if the app is open", glyph = nfClock)
          if h.clicked and canWatch:
            let u = if c.cu.len > 0: catchUrl(c, p.start, p.stop, t)
                    else: timeshiftUrl(sources[srcIdxOf(c)], c, p)
            if u.len > 0:
              vidClose()
              plUrl = u
              plTitle = p.title
              plErr = ""
              plResumed = true
              guideOpen = false
      endPanel()

proc playerSheets() =
  ## (the player's sheets: called only while it is open -- its closures' room was made each frame)
  if plOpen and plAt >= 0 and plAt < plList.len: playerSheetsOpen()
