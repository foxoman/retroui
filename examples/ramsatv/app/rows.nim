# Ramsa TV -- Home's rows as a film service lays them out (1.4): tall posters the finger slides
# sideways, the ten best numbered, a poster's card before its page.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

proc trailerPage(id: string; fade = ""): string =
  ## A page of the app's own address with YouTube's player in it, no keys of its own. 2.0.2: with
  ## its sound, or silent, as the viewer left it (`optTrailerSound`); `soundKey` turns it.
  const origin = "https://net.foxoman.ramsatv"
  "html:<!doctype html><meta name=viewport content='width=device-width,initial-scale=1'>" &
    "<meta name=referrer content=strict-origin-when-cross-origin>" &
    # (2.0.4: YouTube's own name bar and its foot are cut away -- the player is made 140 px taller
    # than the page and set 70 px up, so the film alone shows; a finger on it does nothing)
    "<style>html,body{margin:0;background:#000;height:100%;overflow:hidden}" &
    "#w{position:absolute;left:0;right:0;top:-70px;height:calc(100% + 140px);pointer-events:none}" &
    "#p{width:100%;height:100%}</style>" &
    "<div id=w><div id=p></div></div>" &
    # (2.0.6: Home's banner -- the film goes into the banner's own dark at its left, or its foot;
    # drawn by the page itself, which lies over the app's drawing)
    (if fade == "left": "<div style='position:absolute;left:0;top:0;right:0;bottom:0;pointer-events:none;background:" &
       "linear-gradient(to right,#0c0708 0%,rgba(12,7,8,.82) 14%,rgba(12,7,8,0) 56%)," &
       "linear-gradient(to top,rgba(8,8,9,.8) 0%,rgba(8,8,9,0) 24%)'></div>"
     elif fade == "foot": "<div style='position:absolute;left:0;top:0;right:0;bottom:0;pointer-events:none;background:" &
       "linear-gradient(to top,#080809 0%,rgba(8,8,9,0) 55%)'></div>"
     else: "") &
    "<script>var P=null,S=" & (if optTrailerSound: "1" else: "0") &
    ";function snd(on){S=on;if(P){if(on){P.unMute();P.setVolume(100)}else P.mute()}}" &
    "function onYouTubeIframeAPIReady(){P=new YT.Player('p',{videoId:'" & id &
    "',width:'100%',height:'100%',playerVars:{autoplay:1,mute:" & (if optTrailerSound: "0" else: "1") &
    ",controls:0,playsinline:1,rel:0,origin:'" & origin &
    "',widget_referrer:'" & origin & "'},events:{onReady:function(e){snd(S);e.target.playVideo()}}})}</script>" &
    "<script src='https://www.youtube.com/iframe_api'></script>"

proc soundKeyHit(id: Id; cx, cy: int; webKey: string) =
  ## The press of the key by a trailer (apart from its drawing: over Home's banner it is asked
  ## before the banner's own presses, the first control under a finger taking it).
  let d = dp(40)
  let r = rect(cx - d div 2, cy - d div 2, d, d)
  let h = interact(id, r)
  if accessOn: accessNode(arButton, (if optTrailerSound: "Sound off" else: "Sound on"), id = id, r = r)
  if h.clicked:
    optTrailerSound = not optTrailerSound
    webRun(webKey, "snd(" & (if optTrailerSound: "1" else: "0") & ")")
    haptic()
    markDirty()
    ui.redraw = true

proc soundKeyDraw(cx, cy: int) =
  ## The key by a trailer: its sound off, or on again (kept for the next one).
  let d = dp(38)
  disc(float(cx), float(cy), float(d) / 2, withAlpha(color(0, 0, 0), 150))
  ring(float(cx), float(cy), float(d) / 2 - 1, 1.5, color(170, 170, 176))
  let g = if optTrailerSound: nfVolumeUp else: nfVolumeOff
  let gs = style(size = 1.05)
  text(cx - textWidth(g, gs) div 2, cy - lineHeight(gs) div 2, g, color(255, 255, 255), gs)

proc bannerBox(r: Rect; wide: bool): Rect =
  ## Where Home's banner shows its trailer: a tablet, its right side, as tall as the banner; a
  ## phone, its top.
  if wide:
    var bh = r.h
    var bw = bh * 16 div 9
    if bw > r.w * 58 div 100:
      bw = r.w * 58 div 100
      bh = bw * 9 div 16
    rect(r.x + r.w - bw, r.y + (r.h - bh) div 2, bw, bh)
  else: rect(r.x, r.y, r.w, r.w * 9 div 16)

proc bannerFilm(r: Rect; wide: bool) =
  ## The banner's trailer, drawn by the banner itself between its ground and its poster, name
  ## and keys. 2.0.6: the web page is over the app's drawing again -- under it (2.0.4) no film
  ## showed on the device --, and goes into the banner by a shade of its own (`trailerPage`'s
  ## `fade`), met by the banner's dark on this side of it. Its sound's key beside it.
  when defined(android):
    let box = bannerBox(r, wide)
    let dark = color(12, 7, 8)
    if wide:
      # (the banner darkens toward the film's edge, and above and under a film less tall)
      let fw = min(dp(220), box.x - r.x)
      const N = 32
      for k in 0 ..< N:
        let x0 = box.x - fw + k * fw div N
        let x1 = box.x - fw + (k + 1) * fw div N
        let t = float(k + 1) / float(N)
        fill(rect(x0, r.y, x1 - x0, r.h), withAlpha(dark, max(1, int(255.0 * t * t))))
      if box.y > r.y:
        fill(rect(box.x, r.y, box.w, box.y - r.y), dark)
        fill(rect(box.x, box.y + box.h, box.w, r.y + r.h - box.y - box.h), dark)
    pushFrame(rect(box.x, box.y, box.w, 0))
    discard webView(trailerPage(bannerOn, if wide: "left" else: "foot"), height = box.h, key = "banner:" & bannerOn)
    discard popFrame()
    let (kx, ky) = if wide: (box.x - dp(30), r.y + r.h - dp(34)) else: (box.x + box.w - dp(30), box.y + box.h + dp(26))
    soundKeyHit(idOf("bannersnd"), kx, ky, "banner:" & bannerOn)
    soundKeyDraw(kx, ky)

type RowHit3 = tuple[hit, held: int; all: bool]

template rounded(r: Rect; rad: int; body: untyped) =
  ## A picture with round corners on the page, without the kit's mask (2.0.9): its place clipped,
  ## then its corners covered in the page's own color. A mask's commands cannot be moved, so a
  ## page with one was drawn whole at every step of a scroll; with these the kit moves the
  ## pixels it has and draws only the strip that came into view.
  body
  block:
    let t = max(2, rad * 45 div 100)
    roundFrame(rect(r.x - t, r.y - t, r.w + 2 * t, r.h + 2 * t), float(rad + t), float(t), ui.theme.window)

proc bigNumber(r: Rect; n: int) =
  ## A place in the ten best: a large numeral drawn as its outline, as the film services do.
  let lab = $n
  let st = style(bold = true, size = float(r.h) / float(lineHeight(style(bold = true))) * 0.82)
  let tw = textWidth(lab, st)
  let x = r.x + r.w - tw
  let y = r.y + r.h - lineHeight(st) + dp(4)
  textOutlined(x, y, lab, ui.theme.window, color(150, 150, 156), st, width = 2)   # (2.0: the kit's, one draw)

proc posterRow(title: string; list: seq[Chan]; key: string; numbered = false; progress = false;
               subs: seq[string] = @[]; seeAll = false): RowHit3 =
  ## A row of tall posters under its heading, slid sideways; `numbered`: each with its place
  ## beside it; `subs`: a gray line under each name ("38 min left"). The one tapped, the one a
  ## finger was held on, "See All" tapped. Kept as drawn (the kit's `memo`) until its list, a
  ## picture or a place in a film changes, or a finger is on it.
  result = (-1, -1, false)
  if list.len == 0: return
  var res: RowHit3 = (-1, -1, false)
  memo("prow:" & key, (title, list.len, list[0].name, list[^1].name, viewGen, dayNow, progress, numbered,
                       subs.len, dead.len)):
    if section(title, seeAll = seeAll): res.all = true
    let pw = if numbered: dp(104) else: dp(112)
    let ph = pw * 3 div 2
    let numW = if numbered: dp(56) else: 0
    let cw = pw + numW
    let gap = if numbered: dp(4) else: dp(10)
    let st = style(size = 0.86)
    let lh = lineHeight(st)
    let h = ph + (if numbered: 0 else: dp(5) + lh) + (if subs.len > 0: lh else: 0) + dp(8)
    let r = place(0, h, fill = true)
    let id = idOf("prow:" & key)
    var ws = state(id)
    let total = list.len * cw + max(0, list.len - 1) * gap
    let hi = max(0, total - r.w)
    var x = clamp(ws.scrollX, 0, hi)
    if hi > 0:
      scrollPan(id, x, hi, r, sideways = true)
      if hover(r) and canInput() and ui.wheelX != 0:
        x = clamp(x - (if ui.wheelX != 0: -ui.wheelX else: ui.wheel) * dp(48), 0, hi)
        ui.wheel = 0
        ui.wheelX = 0
      scrollTick(id, x, hi)
    let clip = clipRect()
    sideClip(r)
    for i in 0 ..< list.len:
      let cx = r.x + i * (cw + gap) - x
      if cx + cw < r.x: continue
      if cx > r.x + r.w:
        # (1.5: the next three's pictures asked for before they are slid to)
        if cx <= r.x + r.w + 3 * (cw + gap): discard logo(list[i].logo)
        continue
      template c: untyped = list[i]
      let cell = rect(cx, r.y, cw, h - dp(8))
      var hit = interact(id + 7 + Id(i), cell, focusable = true)
      if hit.focused and canInput():
        if keyHit(KeyEnter): hit.clicked = true
        elif keyHit(KeyRight) and i + 1 < list.len:
          ui.focus = id + 8 + Id(i)
          x = clamp((i + 1) * (cw + gap) - r.w div 2, 0, hi)
        elif keyHit(KeyLeft) and i > 0:
          ui.focus = id + 6 + Id(i)
          x = clamp((i - 1) * (cw + gap) - r.w div 2, 0, hi)
      if numbered: bigNumber(rect(cx, r.y + dp(6), numW + dp(10), ph - dp(6)), i + 1)
      let pic = pressShape(rect(cx + numW, r.y, pw, ph), hit.down)
      probe(c)
      if hit.down or hit.clicked: discard sharedRect("p:" & c.name, pic)
      rounded(pic, dp(8)):
        posterArt(pic, c)
        if c.hasUrl and c.url in dead: fill(pic, withAlpha(color(4, 10, 14), 170))
      sheen(pic, float(dp(8)), edge = 30)
      if progress:
        let pg = progressOf(c)
        if pg > 0.01:
          fill(rect(pic.x + dp(6), pic.y + pic.h - dp(8), pic.w - dp(12), dp(3)), withAlpha(color(255, 255, 255), 70))
          fill(rect(pic.x + dp(6), pic.y + pic.h - dp(8), int(float(pic.w - dp(12)) * pg), dp(3)), ui.theme.select)
      if hit.focused: focusFrame(rect(pic.x - dp(2), pic.y - dp(2), pic.w + dp(4), pic.h + dp(4)))
      if not numbered:
        text(cx, r.y + ph + dp(5), ellipsize(c.name, pw, st), mixColor(ui.theme.text, ui.theme.gray, 0.25), st)
        if i < subs.len and subs[i].len > 0:
          text(cx, r.y + ph + dp(5) + lh, ellipsize(tr(subs[i]), pw, st), ui.theme.gray, st)
      if accessOn: accessNode(arButton, c.name, id = id + 7 + Id(i), r = cell)
      if hit.clicked and not scrollCaught(): res.hit = i
      elif ui.rpressed and canInput() and mouseIn(cell) and mouseIn(clip): res.held = i
    popClip()
    if x != ws.scrollX:
      ws.scrollX = x
      state(id) = ws
      ui.redraw = true
  result = res

proc leftText(c: Chan): string =
  ## What is left of a film begun ("38 min left"); a series: that it goes on.
  if c.kind == ckSeries: return "Go on with it"
  if not hasCur(): return ""
  let u = playUrl(sources[srcIdxOf(c)], c, optTs)
  let d = durs.getOrDefault(u)
  if d <= 0: return ""
  let left = (d - positions.getOrDefault(u)) div 60_000
  if left >= 60: $(left div 60) & " h " & $(left mod 60) & " min left"
  else: $max(1, left) & " min left"

proc buildBecause(recent: seq[Chan]) =
  ## "Because You Watched ...": the film or series watched last, and others of its category,
  ## the best rated first.
  var of0 = -1
  for i in 0 ..< recent.len:
    if recent[i].kind != ckLive and recent[i].g != 0 and not lockedChan(recent[i]) and
       not (recent[i].kind == ckSeries and recent[i].hasExt):
      of0 = i
      break
  let k = int(hash((curId, chans.len, (if of0 >= 0: recent[of0].name else: "")))) or 1
  if k == becauseKey: return
  becauseKey = k
  becauseList.setLen(0)
  becauseOf = ""
  if of0 < 0 or chans.len == 0: return
  template w: untyped = recent[of0]
  becauseList = similarTo(w)
  if becauseList.len >= 5: becauseOf = cleanTitle(w.name).title
  else: becauseList.setLen(0)

proc buildLiked() =
  ## "Because You Liked ...": others of the category of the title given a thumb up last.
  let k = int(hash((curId, chans.len, likedLast.text))) or 1
  if k == likedKey: return
  likedKey = k
  likedList.setLen(0)
  if likedLast.text.len == 0 or chans.len == 0: return
  likedList = similarTo(likedLast)
  if likedList.len < 5: likedList.setLen(0)

proc thumb(c: Chan; up: bool) =
  ## A thumb up or down for a film or a series (a second tap takes it back). Down: it leaves
  ## Home's rows; up: more of its kind are shown ("Because You Liked").
  let k = titleKey(c)
  if up:
    disliked.excl k
    if k in liked:
      liked.excl k
      if likedLast.text.len > 0 and titleKey(likedLast) == k: likedLast = Chan()
    else:
      liked.incl k
      likedLast = c
      toast("More like this on Home", glyph = nfCheck)
  else:
    liked.excl k
    if k in disliked: disliked.excl k
    else:
      disliked.incl k
      template drop(list: untyped) =
        var i = 0
        while i < list.len:
          if titleKey(list[i]) == k: list.delete(i) else: inc i
      drop(shelfTop)
      drop(shelfNew)
      drop(rowTen)
      drop(becauseList)
      drop(likedList)
      drop(homeRest)
      for gi in 0 ..< rowGenres.len: drop(rowGenres[gi].list)
      toast("Not shown on Home again")
  featKey = 0
  homeKey = 0
  inc viewGen
  haptic()
  markDirty()

proc roundGlyph(id: Id; cx, cy, d: int; glyph, name: string; size = 1.5; on = true; tint = color(255, 255, 255)): bool

proc openCard(list: openArray[Chan]; at: int) =
  ## A poster tapped on Home: a film's or a series' card comes up -- its picture, what it is
  ## about, Play, My List, its page --; a channel or an episode plays.
  let c = list[at]
  if c.kind in {ckMovie, ckSeries} and not (c.kind == ckSeries and c.hasExt) and
     not (c.hasUrl and c.url.startsWith(recDir())):
    askInfo(list, at)
    quickOpen = true
    quickSince = ui.now
    haptic()
  else: openItem(list, at)

proc quickCard() =
  ## The card of the poster tapped (`openCard`).
  if not quickOpen: return
  bottomSheet(quickOpen, ""):
    let c = infoChan
    let w = layoutWidth()
    let bh = clamp(w * 9 div 16, dp(150), dp(250))
    let top = place(0, bh, fill = true)
    let back = if info.backdrop.len > 0: logo(info.backdrop, big = true) else: nil
    # (1.6: the trailer plays in the card's picture, silent, a second and a half after it opens --
    # YouTube's own player, as the Trailer key has it; with the user's key of The Movie Database)
    var trailerOn = false
    when defined(android):
      trailerOn = optCardTrailer and info.trailer.len > 0 and ui.now - quickSince > 1500 and not keyboardWanted()
      if optCardTrailer and info.trailer.len > 0 and not trailerOn: wakeIn(200)
      if trailerOn:
        pushFrame(rect(top.x, top.y, top.w, 0))
        # (2.0.1: over the drawing again, as the Trailer key's own -- under it the card showed black)
        discard webView(trailerPage(info.trailer), height = bh, key = "cardtrailer:" & info.trailer)
        discard popFrame()
    if not trailerOn:
     masked(top, float(dp(14))):
       if back != nil: coverDraw(top, back)
       else:
         let soft = logo(if info.poster.len > 8: info.poster else: c.logo, soft = true)
         if soft != nil:
           coverDraw(top, soft)
           fill(top, withAlpha(color(0, 0, 0), 110))
         else: roundRectShaded(top, 0, mixColor(tintOf(c.name), ui.theme.window, 0.45), ui.theme.window)
         # (no wide picture came: the poster itself stands on its soft copy)
         let ph = bh - dp(24)
         let pr = rect(top.x + dp(14), top.y + dp(12), ph * 2 div 3, ph)
         var shown = c
         if info.poster.len > 0: shown.logo = info.poster
         discard sharedRect("p:" & c.name, pr)
         posterBody(pr, shown)
       gradientFill(rect(top.x, top.y + bh - dp(64), top.w, dp(64)), withAlpha(color(0, 0, 0), 1), withAlpha(color(0, 0, 0), 190))
    let ts = style(bold = true, size = 1.3)
    let title = if info.title.len > 0: info.title else: cleanTitle(c.name).title
    if trailerOn:
      let tr0 = place(0, max(lineHeight(ts) + dp(4), dp(42)), fill = true)
      text(tr0.x, tr0.y + (tr0.h - lineHeight(ts)) div 2, ellipsize(title, tr0.w - dp(50), ts), ui.theme.text, ts)
      soundKeyHit(idOf("quick") + 30, tr0.x + tr0.w - dp(20), tr0.y + tr0.h div 2, "cardtrailer:" & info.trailer)
      soundKeyDraw(tr0.x + tr0.w - dp(20), tr0.y + tr0.h div 2)
    elif back != nil:
      text(top.x + dp(14), top.y + bh - lineHeight(ts) - dp(10), ellipsize(title, top.w - dp(28), ts),
           color(255, 255, 255), ts)
    else:
      # (beside the poster, on two lines when it is long)
      let tx = top.x + dp(14) + (bh - dp(24)) * 2 div 3 + dp(14)
      let tw = top.x + top.w - tx - dp(12)
      var lines = wrapLines(title, int(float(tw) / 1.3), bold = true)
      if lines.len > 2: lines.setLen(2)
      for k, l in lines:
        text(tx, top.y + bh div 2 - lineHeight(ts) * lines.len div 2 + k * lineHeight(ts), ellipsize(l, tw, ts),
             color(255, 255, 255), ts)
    var facts: seq[string]
    let year = cleanTitle(c.name).year
    if info.released.len >= 4: facts.add info.released[0 .. 3]
    elif year.len > 0: facts.add year
    if info.length.len > 0: facts.add info.length
    if info.rating.len > 0 and info.rating != "0": facts.add "\xE2\x98\x85 " & info.rating
    elif c.rating > 0: facts.add "\xE2\x98\x85 " & $(int(c.rating) div 10) & "." & $(int(c.rating) mod 10)
    if info.genre.len > 0: facts.add info.genre
    elif c.g != 0: facts.add c.group
    if facts.len > 0: label(ellipsize(facts.join("   \xC2\xB7   "), w), color = ui.theme.gray)
    if info.plot.len > 0:
      var lines = wrapLines(info.plot, w)
      if lines.len > 3:
        lines[2] = ellipsize(lines[2] & " " & lines[3], w)
        lines.setLen(3)
      for l in lines: label(l)
    elif infoAsked or epAsked: shimmer(3)
    space(dp(6))
    let series = c.kind == ckSeries and not c.hasUrl
    let br = place(0, dp(46), fill = true)
    let id = idOf("quick")
    let side = dp(46)
    let playW = br.w - 2 * (side + dp(10))
    let can = not series or epList.len > 0
    let pg = progressOf(c)
    let goOn = (pg > 0.02 and pg < 0.92) or (series and lastEps.getOrDefault(c.id).len > 0)
    block:
      # (Play: white, as the film services have it)
      let pr0 = rect(br.x, br.y, playW, br.h)
      let h = interact(id + 1, pr0)
      let pr = pressShape(pr0, h.down)
      roundRect(pr, float(dp(8)), if not can: color(90, 90, 94) elif h.down: color(210, 210, 214) else: color(255, 255, 255))
      let st = style(bold = true, size = 1.05)
      let lab = nfPlay & "   " & tr(if series and not can: "Episodes..." elif goOn: "Go On" else: "Play")
      text(pr.x + (pr.w - textWidth(lab, st)) div 2, pr.y + (pr.h - lineHeight(st)) div 2, lab, color(16, 16, 18), st)
      if accessOn: accessNode(arButton, "Play", id = id + 1, r = pr0)
      if h.clicked and can:
        quickOpen = false
        if series:
          var goAt = 0
          let lastEp = lastEps.getOrDefault(c.id)
          for i in 0 ..< epList.len:
            if lastEp.len > 0 and epList[i].id == lastEp: goAt = i
          watch(epList, goAt)
        else: watch(infoList, infoAt)
    block:
      let cx = br.x + playW + dp(10) + side div 2
      ring(float(cx), float(br.y + br.h div 2), float(side) / 2 - 1, 1.5, color(150, 150, 156))
      if roundGlyph(id + 2, cx, br.y + br.h div 2, side, (if isFav(c): nfCheck else: nfPlus), "My List", 1.2):
        toggleFav(c)
        haptic()
    block:
      let cx = br.x + br.w - side div 2
      ring(float(cx), float(br.y + br.h div 2), float(side) / 2 - 1, 1.5, color(150, 150, 156))
      if roundGlyph(id + 3, cx, br.y + br.h div 2, side, nfChevronRight, "Details", 1.2):
        quickOpen = false
        pageSince = ui.now
        growX = 0
        growY = 0
        discard sharedRect("p:" & c.name, rect(top.x + dp(14), top.y + dp(12), (bh - dp(24)) * 2 div 3, bh - dp(24)))
        go("info")
    block:
      # (1.5: a thumb up or down, and the film kept on the device)
      let rr = place(0, dp(44), fill = true)
      let tk = titleKey(c)
      var acts: seq[(string, string, bool)]
      acts.add (nfThumbsUp, "I Like This", tk in liked)
      acts.add (nfThumbsDown, "Not for Me", tk in disliked)
      if canKeep(c): acts.add (nfDownload, "Download", dlPct(cleanTitle(c.name).title) >= 0)
      let cw = rr.w div acts.len
      for i, a in acts:
        let cell = rect(rr.x + i * cw, rr.y, cw, rr.h)
        let h = interact(id + 10 + Id(i), cell)
        let ink = if a[2]: ui.theme.select elif h.down: color(255, 255, 255) else: color(200, 200, 206)
        let gs = style(size = 1.1)
        let st = style(size = 0.86)
        let lab = tr(a[1])
        let wAll = textWidth(a[0], gs) + dp(8) + textWidth(lab, st)
        text(cell.x + (cell.w - wAll) div 2, cell.y + (cell.h - lineHeight(gs)) div 2, a[0], ink, gs)
        text(cell.x + (cell.w - wAll) div 2 + textWidth(a[0], gs) + dp(8), cell.y + (cell.h - lineHeight(st)) div 2, lab, ink, st)
        if accessOn: accessNode(arButton, a[1], id = id + 10 + Id(i), r = cell)
        if h.clicked:
          if a[1] == "Download": startDownload(c)
          else: thumb(c, a[1] == "I Like This")
    if series and epList.len > 0:
      var seasons = 0
      var lastG = int32(-1)
      for i in 0 ..< epList.len:
        if epList[i].g != lastG:
          lastG = epList[i].g
          inc seasons
      label($seasons & (if seasons == 1: " season" else: " seasons") & "   \xC2\xB7   " & $epList.len & " episodes",
            color = ui.theme.gray)
    space(dp(8))

proc episodeRows(idx: seq[int]; key: string): RowHit =
  ## A season's episodes as a film service lists them (1.4): each with its picture, its number
  ## and name, how long it is, what happens in it, and a line for how far it was watched. Only
  ## the rows on the screen are drawn. The one tapped; the one a finger was held on.
  result = (-1, -1)
  if idx.len == 0: return
  let w = layoutWidth()
  let pw = clamp(w * 3 div 10, dp(112), dp(176))
  let ph = pw * 9 div 16
  let rh = ph + dp(18)
  let all = place(0, idx.len * rh, fill = true)
  let clip = clipRect()
  let first = max(0, (clip.y - all.y) div rh)
  let last = min(idx.len - 1, (clip.y + clip.h - all.y) div rh)
  let base = idOf("eprows:" & key)
  let lastEp = lastEps.getOrDefault(infoChan.id)
  let st = style(bold = true)
  let small = style(size = 0.88)
  for i in first .. last:
    template e: untyped = epList[idx[i]]
    let r = rect(all.x, all.y + i * rh, all.w, rh)
    let id = base + Id(i + 1)
    var h = interact(id, r)
    if h.focused and canInput():
      focusFrame(inset(r, 2))
      if keyHit(KeyEnter): h.clicked = true
      elif keyHit(KeyDown) and i + 1 < idx.len: ui.focus = base + Id(i + 2)
      elif keyHit(KeyUp) and i > 0: ui.focus = base + Id(i)
    memo(key & ":" & $i, (e.id, e.logo, h.down, viewGen, w, lastEp == e.id)):
      if h.down: roundRect(inset(r, 1), float(dp(10)), withAlpha(color(255, 255, 255), 16))
      elif lastEp == e.id: roundRect(inset(r, 1), float(dp(10)), withAlpha(color(255, 255, 255), 9))
      let pic = rect(r.x + dp(6), r.y + dp(9), pw, ph)
      rounded(pic, dp(8)):
        let b = logo(e.logo)
        if b != nil: coverDraw(pic, b)
        else:
          # (no picture of its own: the series' poster, soft, with the episode's number on it)
          let soft = logo(infoChan.logo, soft = true)
          if soft != nil:
            coverDraw(pic, soft, loose = true)
            fill(pic, withAlpha(color(0, 0, 0), 90))
          else: roundRectShaded(pic, 0, mixColor(tintOf(infoChan.name), color(28, 28, 31), 0.55), color(16, 16, 18))
          let ns = style(bold = true, size = 1.6)
          text(pic.x + (pic.w - textWidth($(i + 1), ns)) div 2, pic.y + (pic.h - lineHeight(ns)) div 2, $(i + 1),
               withAlpha(color(255, 255, 255), 200), ns)
        let pg = progressOf(e)
        if pg > 0.01:
          fill(rect(pic.x, pic.y + pic.h - dp(4), pic.w, dp(4)), withAlpha(color(255, 255, 255), 70))
          fill(rect(pic.x, pic.y + pic.h - dp(4), int(float(pic.w) * pg), dp(4)), ui.theme.select)
      # (the sign that it plays, on the picture)
      disc(float(pic.x + pic.w div 2), float(pic.y + pic.h div 2), float(dp(15)), withAlpha(color(0, 0, 0), 130))
      ring(float(pic.x + pic.w div 2), float(pic.y + pic.h div 2), float(dp(15)), 1.5, withAlpha(color(255, 255, 255), 220))
      let gs = style(size = 0.9)
      text(pic.x + pic.w div 2 - textWidth(nfPlay, gs) div 2 + dp(1), pic.y + pic.h div 2 - lineHeight(gs) div 2, nfPlay,
           color(255, 255, 255), gs)
      let tx = pic.x + pw + dp(12)
      let tw = r.x + r.w - tx - dp(8)
      let length = epLen.getOrDefault(e.id)
      let lw = if length.len > 0: textWidth(length, small) + dp(10) else: 0
      var nm = e.name
      if not nm.startsWith($(i + 1) & "."): nm = $(i + 1) & ".  " & nm
      text(tx, pic.y + dp(1), ellipsize(nm, tw - lw, st), ui.theme.text, st)
      if lw > 0: text(r.x + r.w - dp(8) - lw + dp(10), pic.y + dp(2), length, ui.theme.gray, small)
      let plot = epPlot.getOrDefault(e.id)
      if plot.len > 0:
        var lines = wrapLines(plot, tw)
        let room = max(1, (ph - lineHeight(st) - dp(4)) div lineHeight(small))
        if lines.len > room:
          lines.setLen(room)
          lines[^1] = ellipsize(lines[^1] & " \xE2\x80\xA6\xE2\x80\xA6", tw, small)
        for k, l in lines:
          text(tx, pic.y + lineHeight(st) + dp(5) + k * lineHeight(small), ellipsize(l, tw, small), ui.theme.gray, small)
      elif progressOf(e) >= 0.92:
        text(tx, pic.y + lineHeight(st) + dp(5), nfCheck & "  " & tr("Watched"), ui.theme.gray, small)
    if accessOn: accessNode(arButton, e.name, id = id, r = r)
    if h.clicked: result.clicked = i
    elif ui.rpressed and canInput() and mouseIn(r) and mouseIn(clip): result.held = i

proc bannerPlays(r: Rect; c: Chan; wide: bool) =
  ## Home's banner plays the trailer of the title in it (2.0): silent, in the banner's own
  ## picture, two and a half seconds after the title came to the front, for half a minute at
  ## most -- the banner held on it meanwhile. With the user's key of The Movie Database; the
  ## page at its top, nothing over it. The web page lies under the app's drawing, so the
  ## banner's name and keys stay on it.
  let wasOn = bannerOn
  bannerOn = ""
  if wasOn.len > 0: ui.redraw = true
  if not optCardTrailer or tmdbKey.strip.len == 0 or c.kind == ckLive: return
  let title = cleanTitle(c.name).title
  if bannerJob != nil and bannerJob.ended:
    bannerTrailer[bannerAsked] = if bannerJob.done: bannerJob.value else: ""
    bannerJob = nil
  if title != bannerFor:
    bannerFor = title
    bannerSince = ui.now
    bannerHeld = 0
  if title notin bannerTrailer:
    if bannerJob == nil:
      bannerAsked = title
      let (key, series) = (tmdbKey, c.kind == ckSeries)
      bannerJob = job(proc (): string {.gcsafe.} = loadTmdb(key, title, series).trailer)
    return
  let yt = bannerTrailer[title]
  if yt.len == 0 or pageScroll > 4 or quickOpen or anySheet() or keyboardWanted(): return
  let since = ui.now - bannerSince
  if since < 2500:
    wakeIn(2500 - since + 8)
    return
  if since > 32_000: return
  # (the banner stays on this title while its trailer plays)
  if bannerHeld > 0: heroShift -= ui.now - bannerHeld
  bannerHeld = ui.now
  wakeIn(250)
  bannerOn = yt                           # (the banner draws it: `bannerFilm`)

proc brandRow(): int =
  ## The list's largest categories as a row of wide tiles (1.5), each over the picture of its
  ## best title, soft; the one tapped (-1 none).
  result = -1
  if brands.len < 3: return
  var res = -1
  memo("brands", (curId, brands.len, brands[0].name, brands[^1].name, viewGen)):
    let tw = dp(156)
    let th = dp(88)
    let gap = dp(10)
    let r = place(0, th + dp(8), fill = true)
    let id = idOf("brands")
    var ws = state(id)
    let hi = max(0, brands.len * tw + (brands.len - 1) * gap - r.w)
    var x = clamp(ws.scrollX, 0, hi)
    if hi > 0:
      scrollPan(id, x, hi, r, sideways = true)
      if hover(r) and canInput() and ui.wheelX != 0:
        x = clamp(x + ui.wheelX * dp(48), 0, hi)
        ui.wheelX = 0
      scrollTick(id, x, hi)
    sideClip(r)
    for i in 0 ..< brands.len:
      let cx = r.x + i * (tw + gap) - x
      if cx + tw < r.x or cx > r.x + r.w: continue
      let cell = rect(cx, r.y, tw, th)
      var hit = interact(id + 7 + Id(i), cell, focusable = true)
      if hit.focused and canInput():
        if keyHit(KeyEnter): hit.clicked = true
        elif keyHit(KeyRight) and i + 1 < brands.len: ui.focus = id + 8 + Id(i)
        elif keyHit(KeyLeft) and i > 0: ui.focus = id + 6 + Id(i)
      let t = pressShape(cell, hit.down)
      let tint = tintOf(brands[i].name)
      rounded(t, dp(12)):
        roundRectShaded(t, 0, mixColor(tint, color(30, 30, 34), 0.35), mixColor(tint, color(8, 8, 10), 0.8))
        let soft = logo(brands[i].art.logo, soft = true)
        if soft != nil:
          coverDraw(t, soft, loose = true)
          fill(t, withAlpha(mixColor(tint, color(0, 0, 0), 0.7), 150))
      roundFrame(t, float(dp(12)), 1, withAlpha(color(255, 255, 255), if hit.focused: 200 else: 44))
      let st = style(bold = true, size = 1.12)
      var lines = wrapLines(brands[i].name, int(float(tw - dp(20)) / 1.12), bold = true)
      if lines.len > 2: lines.setLen(2)
      let small = style(size = 0.8)
      let blockH = lines.len * lineHeight(st) + lineHeight(small)
      for k, l in lines:
        let e = ellipsize(l, tw - dp(16), st)
        text(t.x + (t.w - textWidth(e, st)) div 2, t.y + (t.h - blockH) div 2 + k * lineHeight(st), e, color(255, 255, 255), st)
      let cnt = $brands[i].count
      text(t.x + (t.w - textWidth(cnt, small)) div 2, t.y + (t.h - blockH) div 2 + lines.len * lineHeight(st), cnt,
           withAlpha(color(255, 255, 255), 170), small)
      if accessOn: accessNode(arButton, brands[i].name, id = id + 7 + Id(i), r = cell)
      if hit.clicked and not scrollCaught(): res = i
    popClip()
    if x != ws.scrollX:
      ws.scrollX = x
      state(id) = ws
      ui.redraw = true
  result = res
