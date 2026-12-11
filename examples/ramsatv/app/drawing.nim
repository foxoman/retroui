# Ramsa TV -- drawing: rows and grids that cost only what shows, posters, tiles.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- drawing: rows that cost only what shows, tiles -----------------------------------------------------------------

proc tintOf(s: string): Color = Tints[abs(hash(s)) mod Tints.len]

proc sheen(r: Rect; rad: float; edge = 46) =
  ## Glass over what is drawn in `r`: light on its upper half, a hairline round it, the
  ## pointer's light along its rim. (Cinema: a hairline alone -- its cards are flat.)
  roundFrame(r, rad, 1, withAlpha(color(255, 255, 255), 22))

proc spin(cx, cy, rad: int; c: Color) =
  ## The wheel of twelve spokes that turns while something is on its way.
  let phase = (ui.now div 80) mod 12
  for k in 0 ..< 12:
    let a = float(k) * PI / 6 - PI / 2
    let age = (phase - k + 12) mod 12
    disc(float(cx) + cos(a) * float(rad), float(cy) + sin(a) * float(rad), max(1.5, float(rad) * 0.17),
         withAlpha(c, max(40, 255 - age * 19)))
  wakeInShown(rect(cx - rad - 4, cy - rad - 4, rad * 2 + 8, rad * 2 + 8), 80)

proc waiting(words: string; h = 0) =
  ## Something asked for and not here yet: the wheel turning, a word under it.
  let r = place(0, if h > 0: h else: dp(96), fill = true)
  spin(r.x + r.w div 2, r.y + r.h div 2 - dp(12), dp(13), ui.theme.gray)
  let w = tr(words)
  text(r.x + (r.w - textWidth(w)) div 2, r.y + r.h div 2 + dp(12), w, ui.theme.gray)

var shimSince, shimSeen = 0

proc shimmer(lines: int) =
  ## Lines of words to come, as pale bars a light passes along.
  let lh = FontH + dp(6)
  let r = place(0, lines * lh + dp(4), fill = true)
  # (2.3: a server that never answers left the bars for good -- after 10 seconds, the word)
  if ui.now - shimSeen > 1500: shimSince = ui.now
  shimSeen = ui.now
  if ui.now - shimSince > 10_000:
    text(r.x, r.y + dp(2), tr("The details are taking long to come."), ui.theme.gray)
    wakeIn(1000)
    return
  let t = float((ui.now div 12) mod 160) / 160
  for i in 0 ..< lines:
    let w = if i == lines - 1: r.w * 3 div 5 else: r.w - (i mod 3) * dp(18)
    let br = rect(r.x, r.y + i * lh, w, FontH - dp(2))
    roundRect(br, float(dp(4)), withAlpha(ui.theme.gray, 46))
    pushClip(br)
    let x = br.x + int(float(r.w + dp(120)) * t) - dp(120)
    roundRect(rect(x, br.y, dp(120), br.h), float(dp(4)), withAlpha(ui.theme.light, 110))
    popClip()
  wakeInShown(r, 40)

proc glass(r: Rect; rad: float; tint = Color(); strength = 150; pressed = false) =
  ## A pane of frosted glass in `r`: a soft shadow, its face (a `tint` seen through it, or
  ## the smoke of the room), the light on it.
  softShadow(r, rad, 3)
  if tint.a != 0:
    roundRectShaded(r, rad, withAlpha(mixColor(tint, color(255, 255, 255), 0.12), strength),
                    withAlpha(mixColor(tint, color(0, 0, 0), 0.35), strength))
  else: roundRect(r, rad, withAlpha(color(255, 255, 255), if pressed: 40 else: 22))
  sheen(r, rad)

proc fadeIn(r: Rect; url: string; rad: float; over: Color; small = false) =
  ## A picture that came a moment ago shows through `over` (what was behind it), clearing in a
  ## fifth of a second: it fades in, where it popped in before 2.8.
  if logoCame.len == 0: return
  let key = if small: url & "#s" else: url
  let came = logoCame.getOrDefault(key, -1)
  if came < 0: return
  let age = ui.now - came
  if age >= 220 or reducedMotion():
    logoCame.del(key)
    return
  roundRect(r, rad, withAlpha(over, 255 - age * 255 div 220))
  wakeIn(16)

proc logoTile(r: Rect; url, name, glyph: string) =
  ## A logo on its tile, or the name's first letter on a color of its own.
  let b = logo(url, small = r.w * pxScale <= 104 and r.h * pxScale <= 104)
  if b != nil:
    roundRect(r, float(dp(10)), color(244, 245, 248))
    let k = min((r.w - dp(8)) / b.w, (r.h - dp(8)) / b.h)
    let (w, h) = (int(b.w.float * k), int(b.h.float * k))
    drawBitmap(rect(r.x + (r.w - w) div 2, r.y + (r.h - h) div 2, w, h), b)
    fadeIn(r, url, float(dp(10)), color(244, 245, 248), small = r.w * pxScale <= 104 and r.h * pxScale <= 104)
  else:
    let t = tintOf(name)
    roundRectShaded(r, float(dp(10)), mixColor(t, color(255, 255, 255), 0.18), mixColor(t, color(0, 0, 0), 0.25))
    var mark = glyph
    var st = style(size = 1.15)
    if url.len > 0 or glyph.len == 0:
      for rn in name.toRunes:
        mark = $rn
        break
      mark = mark.toUpper
      st = style(bold = true, size = 1.25)
    text(r.x + (r.w - textWidth(mark, st)) div 2, r.y + (r.h - lineHeight(st)) div 2, mark,
         color(255, 255, 255), st)

proc bars(x, y, h: int; c: Color) =
  ## (three bars moving: the one that plays)
  let w = dp(4)
  for i in 0 .. 2:
    let ph = float((ui.now div 12 + i * 37) mod 100) / 100
    let k = 0.35 + 0.65 * abs(1 - 2 * ph)
    let bh = max(dp(3), int(float(h) * k))
    roundRect(rect(x + i * (w + dp(3)), y + h - bh, w, bh), float(w) / 2, c)
  wakeInShown(rect(x, y, 3 * (w + dp(3)), h), 60)

proc vlist(n: int; row: proc (i: int): RowData; key: string): RowHit =
  ## `n` rows in the panel, only those on the screen asked for and drawn: a list of fifty
  ## thousand costs what a screenful does. A tap: `clicked`; a finger held (a right click): `held`.
  result = (-1, -1)
  if n <= 0: return
  let rh = dp(62)
  let all = place(0, n * rh, fill = true)
  let clip = clipRect()
  let first = max(0, (clip.y - all.y) div rh)
  let last = min(n - 1, (clip.y + clip.h - all.y) div rh)
  let base = idOf("vlist:" & key)
  for i in first .. last:
    var d = row(i)
    if optArabic:
      d.title = tr(d.title)
      d.sub = tr(d.sub)
    let r = rect(all.x, all.y + i * rh, all.w, rh)
    let id = base + Id(i + 1)
    var h = interact(id, r)
    if h.focused and canInput():
      # (a remote's or a keyboard's keys: along the rows, Enter the one chosen)
      focusFrame(rect(r.x + dp(2), r.y + dp(1), r.w - dp(4), r.h - dp(2)))
      if keyHit(KeyEnter): h.clicked = true
      elif keyHit(KeyDown) and i < last: ui.focus = base + Id(i + 2)
      elif keyHit(KeyUp) and i > first: ui.focus = base + Id(i)
    if h.down or d.playing:
      let hl = rect(r.x + dp(4), r.y + dp(2), r.w - dp(8), r.h - dp(4))
      roundRect(hl, float(dp(14)), if h.down: withAlpha(color(255, 255, 255), 34) else: withAlpha(ui.theme.select, 46))
      roundFrame(hl, float(dp(14)), 1, withAlpha(color(255, 255, 255), 30))
    let ts = dp(46)
    if manualRtl:
      # (right to left: the logo at the right, the words ending at it, what was at the end first)
      logoTile(pressShape(rect(r.x + r.w - dp(12) - ts, r.y + (rh - ts) div 2, ts, ts), h.down), d.logo, d.title, d.glyph)
      var left = r.x + dp(14)
      if d.chevron:
        text(left, r.y + (rh - FontH) div 2, nfChevronLeft, ui.theme.gray)
        left += dp(18)
      if d.playing:
        bars(left, r.y + rh div 2 - dp(9), dp(18), ui.theme.select)
        left += dp(28)
      if d.star:
        text(left, r.y + (rh - FontH) div 2, nfStar, color(246, 190, 60))
        left += dp(22)
      if d.detail.len > 0:
        text(left, r.y + (rh - FontH) div 2, d.detail, ui.theme.gray)
        left += textWidth(d.detail) + dp(8)
      let tr1 = r.x + r.w - dp(12) - ts - dp(12)
      let st = style(bold = true)
      let tt = ellipsize(d.title, tr1 - left, st)
      let ty = if d.sub.len > 0: r.y + rh div 2 - lineHeight(st) + dp(1) else: r.y + (rh - lineHeight(st)) div 2
      text(tr1 - textWidth(tt, st), ty, tt, if d.off: ui.theme.gray else: ui.theme.text, st)
      if d.sub.len > 0:
        let sb = ellipsize(d.sub, tr1 - left)
        text(tr1 - textWidth(sb), r.y + rh div 2 + dp(2), sb, if d.off: color(214, 110, 110) else: ui.theme.gray)
      hline(r.x + dp(8), r.y + rh - 1, tr1 - r.x - dp(8), ui.theme.line)
      if d.prog > 0.01:
        let pw = int(float(tr1 - r.x - dp(8)) * d.prog)
        fill(rect(tr1 - pw, r.y + rh - dp(3), pw, dp(3)), if d.prog >= 0.92: ui.theme.gray else: ui.theme.select)
      if accessOn: accessNode(arButton, d.title, id = id, r = r)
      if h.clicked: result.clicked = i
      elif ui.rpressed and canInput() and mouseIn(r) and mouseIn(clip): result.held = i
      continue
    logoTile(pressShape(rect(r.x + dp(12), r.y + (rh - ts) div 2, ts, ts), h.down), d.logo, d.title, d.glyph)
    var right = r.x + r.w - dp(14)
    if d.chevron:
      right -= dp(10)
      text(right, r.y + (rh - FontH) div 2, nfChevronRight, ui.theme.gray)
      right -= dp(8)
    if d.playing:
      right -= dp(20)
      bars(right, r.y + rh div 2 - dp(9), dp(18), ui.theme.select)
      right -= dp(8)
    if d.star:
      right -= dp(14)
      text(right, r.y + (rh - FontH) div 2, nfStar, color(246, 190, 60))
      right -= dp(8)
    if d.detail.len > 0:
      right -= textWidth(d.detail)
      text(right, r.y + (rh - FontH) div 2, d.detail, ui.theme.gray)
      right -= dp(8)
    let tx = r.x + dp(12) + ts + dp(12)
    let st = style(bold = true)
    if d.sub.len > 0:
      text(tx, r.y + rh div 2 - lineHeight(st) + dp(1), ellipsize(d.title, right - tx, st),
           if d.off: ui.theme.gray else: ui.theme.text, st)
      text(tx, r.y + rh div 2 + dp(2), ellipsize(d.sub, right - tx),
           if d.off: color(214, 110, 110) else: ui.theme.gray)
    else:
      text(tx, r.y + (rh - lineHeight(st)) div 2, ellipsize(d.title, right - tx, st), ui.theme.text, st)
    hline(tx, r.y + rh - 1, r.x + r.w - tx - dp(8), ui.theme.line)
    if d.prog > 0.01:
      # (how far it was watched: a line along the row's foot; to its end: a tick)
      fill(rect(tx, r.y + rh - dp(3), int(float(r.x + r.w - tx - dp(8)) * d.prog), dp(3)),
           if d.prog >= 0.92: ui.theme.gray else: ui.theme.select)
    if accessOn: accessNode(arButton, d.title, id = id, r = r)
    if h.clicked: result.clicked = i
    elif ui.rpressed and canInput() and mouseIn(r) and mouseIn(clip): result.held = i

proc chanData(c: Chan; sub = ""; playing = false): RowData =
  let on = if c.kind == ckLive: nowOn(c) else: ""
  probe(c)
  if c.url.len > 0 and c.url in dead:
    return RowData(title: c.name, logo: c.logo, glyph: KindGlyphs[c.kind], star: isFav(c), playing: playing,
                   sub: "Offline when last looked", off: true)
  RowData(title: c.name, logo: c.logo, glyph: KindGlyphs[c.kind], star: isFav(c), playing: playing,
          prog: progressOf(c),
          sub: if sub.len > 0: sub elif on.len > 0: on else: c.group,
          chevron: c.kind == ckSeries and c.url.len == 0 and c.ext.len == 0)

proc tiles(items: openArray[Tile]; key: string): RowHit =
  ## Colored blocks in a grid, coming in one after another; a tap, or a finger held.
  result = (-1, -1)
  if items.len == 0: return
  let w = layoutWidth()
  let cols = clamp(w div dp(170), 2, 5)
  let gap = dp(10)
  let tw = (w - (cols - 1) * gap) div cols
  let th = dp(84)
  let rowsN = (items.len + cols - 1) div cols
  let all = place(0, rowsN * (th + gap), fill = true)
  let base = idOf("tiles:" & key)
  for i, it in items:
    let t = staggered(i, key = key)
    let home = rect(all.x + (i mod cols) * (tw + gap), all.y + (i div cols) * (th + gap), tw, th)
    let id = base + Id(i + 1)
    let h = interact(id, home)
    var r = pressShape(home, h.down)
    r.y += int((1 - t) * float(dp(14)))
    let a = int(255 * t)
    glass(r, float(dp(18)), it.tint, strength = a * 4 div 5, pressed = h.down)
    let gs = style(size = 1.5)
    text(r.x + dp(14), r.y + dp(12), it.glyph, withAlpha(color(255, 255, 255), a), gs)
    if it.detail.len > 0:
      let ds = style(bold = true, size = 0.9)
      let dw = textWidth(it.detail, ds) + dp(14)
      let pr = rect(r.x + r.w - dw - dp(10), r.y + dp(10), dw, lineHeight(ds) + dp(4))
      roundRect(pr, float(pr.h) / 2, withAlpha(color(0, 0, 0), a div 4))
      text(pr.x + dp(7), pr.y + dp(2), it.detail, withAlpha(color(255, 255, 255), a), ds)
    let st = style(bold = true)
    text(r.x + dp(14), r.y + r.h - lineHeight(st) - dp(12), ellipsize(tr(it.title), r.w - dp(24), st),
         withAlpha(color(255, 255, 255), a), st)
    if accessOn: accessNode(arButton, it.title, id = id, r = home)
    if h.clicked: result.clicked = i
    elif ui.rpressed and canInput() and mouseIn(home): result.held = i

proc ratingTag(x, y: int; rating: uint8) =
  ## A film's rating on a small green tag, as a cinema's listing has it.
  let st = style(bold = true, size = 0.72)
  let lab = $(int(rating) div 10) & "." & $(int(rating) mod 10)
  let tag = rect(x, y, textWidth(lab, st) + dp(10), lineHeight(st) + dp(4))
  roundRect(tag, float(dp(4)), if rating >= 70: color(46, 160, 67) elif rating >= 50: color(130, 138, 60) else: color(120, 120, 126))
  text(tag.x + dp(5), tag.y + dp(2), lab, color(255, 255, 255), st)


proc posterBody(r: Rect; c: Chan) =
  ## A channel's or a film's card: its poster filling it (a film's, a series'), its logo on a
  ## lit plate (a channel's), or -- none came -- a card drawn for it: a color of its own, a
  ## strip of film down each side, its kind's sign, its first letter.
  let b = logo(c.logo)
  let t = tintOf(c.name)
  if b != nil and c.kind != ckLive and b.h * 10 >= b.w * 11:
    # (a poster: cut to the card's shape, not squeezed)
    coverDraw(r, b)
    fadeIn(r, c.logo, 0, mixColor(t, color(20, 24, 30), 0.6))
    return
  if b != nil:
    # (a channel's logo whole on a pale card: whatever its colors, it reads)
    roundRectShaded(r, float(dp(12)), color(250, 252, 251), color(226, 232, 229))
    let pad = if b.w * 10 >= b.h * 8 and b.h * 10 >= b.w * 8 and b.w >= 160: 0 else: dp(8)
    let k = min((r.w - 2 * pad) / b.w, (r.h - 2 * pad) / b.h)
    let (w, h) = (int(b.w.float * k), int(b.h.float * k))
    drawBitmap(rect(r.x + (r.w - w) div 2, r.y + (r.h - h) div 2, w, h), b)
    fadeIn(r, c.logo, float(dp(12)), color(238, 242, 240))
    return
  roundRectShaded(r, float(dp(12)), mixColor(t, color(28, 28, 31), 0.55), mixColor(t, color(10, 10, 11), 0.86))
  # (the film's holes down both sides)
  let hole = max(dp(5), r.w div 16)
  var y = r.y + hole
  while y + hole < r.y + r.h:
    fill(rect(r.x + hole div 2, y, hole, hole), withAlpha(color(0, 0, 0), 70))
    fill(rect(r.x + r.w - hole - hole div 2, y, hole, hole), withAlpha(color(0, 0, 0), 70))
    y += hole * 2
  if b != nil:
    let pw = r.w - hole * 5
    let plate = rect(r.x + (r.w - pw) div 2, r.y + (r.h - pw * 3 div 4) div 2, pw, pw * 3 div 4)
    roundRect(plate, float(dp(10)), withAlpha(color(255, 255, 255), 236))
    let k = min((plate.w - dp(10)) / b.w, (plate.h - dp(10)) / b.h)
    let (w, h) = (int(b.w.float * k), int(b.h.float * k))
    drawBitmap(rect(plate.x + (plate.w - w) div 2, plate.y + (plate.h - h) div 2, w, h), b)
  else:
    let gs = style(size = 1.1)
    text(r.x + r.w - hole * 2 - textWidth(KindGlyphs[c.kind], gs) - dp(4), r.y + r.h - lineHeight(gs) - dp(8),
         KindGlyphs[c.kind], withAlpha(color(255, 255, 255), 90), gs)
    var mark = ""
    for rn in c.name.toRunes:
      mark = ($rn).toUpper
      break
    let ls = style(bold = true, size = float(r.w) / float(dp(56)))
    text(r.x + (r.w - textWidth(mark, ls)) div 2, r.y + (r.h - lineHeight(ls)) div 2, mark,
         color(255, 255, 255), ls)

proc posterArt(r: Rect; c: Chan) =
  ## A channel's, a film's or a series' card (`posterBody`), and across its corner "NEW" on what
  ## the account added in the last two weeks.
  posterBody(r, c)
  var tagY = r.y + dp(5)
  if c.rating > 0 and r.w >= dp(70):
    ratingTag(r.x + dp(5), tagY, c.rating)
    tagY += lineHeight(style(bold = true, size = 0.72)) + dp(7)
  if c.added > 0 and (dayNow - int(c.added)) in 0 .. 14 and r.w >= dp(70):
    let ns = style(bold = true, size = 0.72)
    let lab = tr("NEW")
    let tag = rect(r.x + dp(5), tagY, textWidth(lab, ns) + dp(10), lineHeight(ns) + dp(4))
    roundRectShaded(tag, float(dp(4)), color(238, 76, 68), color(196, 34, 40))
    roundFrame(tag, float(dp(4)), 1, withAlpha(color(255, 255, 255), 70))
    text(tag.x + dp(5), tag.y + dp(2), lab, color(255, 255, 255), ns)

proc vgrid(n: int; item: proc (i: int): Chan; key: string; playing = -1): RowHit =
  ## `n` cards in a grid, only the rows on the screen asked for and drawn; each a poster with
  ## its name under it. A tap: `clicked`; a finger held: `held`.
  result = (-1, -1)
  if n <= 0: return
  let w = layoutWidth()
  let cols = max(3, w div dp(128))
  let gap = dp(10)
  let cw = (w - (cols - 1) * gap) div cols
  # (Store: channels' pictures are square, as a store's covers; films' and series' stay posters)
  let ph = if item(0).kind == ckLive: cw else: cw * 7 div 5     # (channels' cards square, films' and series' posters)
  let st = style(size = 0.9)
  let rh = ph + lineHeight(st) * 2 + dp(16)     # (2.8: a name takes two lines before it is cut)
  let rowsN = (n + cols - 1) div cols
  let all = place(0, rowsN * rh, fill = true)
  let clip = clipRect()
  let first = max(0, (clip.y - all.y) div rh)
  let last = min(rowsN - 1, (clip.y + clip.h - all.y) div rh)
  let base = idOf("vgrid:" & key)
  for row in first .. last:
    for col in 0 ..< cols:
      let i = row * cols + col
      if i >= n: break
      let c = item(i)
      let cell = rect(all.x + col * (cw + gap), all.y + row * rh, cw, ph)
      let id = base + Id(i + 1)
      var h = interact(id, rect(cell.x, cell.y, cw, rh - dp(6)))
      if h.focused and canInput():
        focusFrame(rect(cell.x - dp(2), cell.y - dp(2), cw + dp(4), ph + dp(4)))
        if keyHit(KeyEnter): h.clicked = true
        elif keyHit(KeyRight) and i + 1 < n: ui.focus = base + Id(i + 2)
        elif keyHit(KeyLeft) and i > 0: ui.focus = base + Id(i)
        elif keyHit(KeyDown) and i + cols < n and row < last: ui.focus = base + Id(i + cols + 1)
        elif keyHit(KeyUp) and i - cols >= 0 and row > first: ui.focus = base + Id(i - cols + 1)
      probe(c)
      # (kit 0.97: a card's drawing is kept and drawn again as it was -- its code not run, nothing
      # allocated -- until what it shows changes: 210 allocations a card a frame before)
      memo(key & $i, (c.name, c.logo, c.id, i == playing, h.down, viewGen, dead.len, dayNow, cw)):
        let r = pressShape(cell, h.down)
        discard sharedRect("p:" & c.name, r)   # (2.0: its page's poster grows from here)
        posterArt(r, c)
        if c.url.len > 0 and c.url in dead:
          roundRect(r, float(dp(12)), withAlpha(color(4, 10, 14), 170))
          let os = style(bold = true, size = 0.8)
          let ow = textWidth("OFFLINE", os) + dp(12)
          let o = rect(r.x + (r.w - ow) div 2, r.y + r.h - lineHeight(os) - dp(14), ow, lineHeight(os) + dp(4))
          roundRect(o, float(o.h) / 2, color(120, 44, 52))
          text(o.x + dp(6), o.y + dp(2), "OFFLINE", color(255, 255, 255), os)
        sheen(r, float(dp(12)), edge = 34)
        if i == playing: roundFrame(r, float(dp(12)), 2, ui.theme.select)
        if isFav(c): text(r.x + r.w - dp(22), r.y + dp(6), nfStar, color(246, 190, 60))
        let pg = progressOf(c)
        if pg > 0.01:
          fill(rect(r.x + dp(6), r.y + r.h - dp(8), r.w - dp(12), dp(4)), withAlpha(color(0, 0, 0), 150))
          fill(rect(r.x + dp(6), r.y + r.h - dp(8), int(float(r.w - dp(12)) * pg), dp(4)), ui.theme.select)
          if pg >= 0.92: text(r.x + dp(8), r.y + dp(6), nfCheck, color(120, 220, 150))
        block:
          # (the name on two lines, broken between words; the second cut where it must be)
          var one = c.name
          var two = ""
          if textWidth(one, st) > cw:
            var cut = -1
            for k in 0 ..< c.name.len:
              if c.name[k] == ' ':
                if textWidth(c.name[0 ..< k], st) <= cw: cut = k
                else: break
            if cut > 0:
              one = c.name[0 ..< cut]
              two = ellipsize(c.name[cut + 1 .. ^1], cw, st)
            else: one = ellipsize(c.name, cw, st)
          let ink = if i == playing: ui.theme.link else: ui.theme.text
          text(cell.x + (cw - textWidth(one, st)) div 2, cell.y + ph + dp(5), one, ink, st)
          if two.len > 0:
            text(cell.x + (cw - textWidth(two, st)) div 2, cell.y + ph + dp(5) + lineHeight(st), two,
                 mixColor(ink, ui.theme.gray, 0.5), st)
      if accessOn: accessNode(arButton, c.name, id = id, r = cell)
      if h.clicked: result.clicked = i
      elif ui.rpressed and canInput() and mouseIn(cell) and mouseIn(clip): result.held = i

proc showChans(n: int; item: proc (i: int): Chan; key: string; numbered = false): RowHit =
  ## Channels as the user likes them: posters in a grid, or rows (`numbered`: each row's place
  ## in the list at its end, the number a remote types).
  if optGrid: vgrid(n, item, key)
  else: vlist(n, proc (i: int): RowData =
    result = chanData(item(i))
    if numbered and result.detail.len == 0: result.detail = $(i + 1), key)

proc section(title: string; seeAll = false): bool

proc shelf(title: string; list: seq[Chan]; key: string; progress = false): int =
  ## A row of posters the finger slides sideways under its heading; the one tapped (-1 none).
  ## (kit 0.97: kept as drawn -- its cards not made again, nothing allocated -- until its list,
  ## a picture or a place in a film changes, or a finger is on it.)
  if list.len == 0: return -1
  var hit = -1
  memo("shelf:" & key, (title, list.len, list[0].name, list[^1].name, viewGen, dayNow, progress)):
    discard section(title)
    var cards: seq[ShelfCard]
    for i in 0 ..< list.len:
      cards.add (list[i].name, (if list[i].g != 0: list[i].group else: KindNames[list[i].kind]), Bitmap(nil),
                 KindGlyphs[list[i].kind])
    hit = cardShelf(cards, key, side = dp(118), art = proc (i: int; r: Rect) =
      posterArt(r, list[i])
      if progress:
        # (how far a film was watched, along its foot)
        let pg = progressOf(list[i])
        if pg > 0.01:
          fill(rect(r.x + dp(6), r.y + r.h - dp(8), r.w - dp(12), dp(4)), withAlpha(color(0, 0, 0), 150))
          fill(rect(r.x + dp(6), r.y + r.h - dp(8), int(float(r.w - dp(12)) * pg), dp(4)), ui.theme.select))
  hit

proc matches(h: string; ws: openArray[string]): bool =
  for x in ws:
    if x notin h: return false
  true

proc has(h, x: string): bool =
  ## `x` (in small letters) is in `h`, whatever the size of h's letters; nothing is copied.
  if x.len == 0: return true
  for i in 0 .. h.len - x.len:
    var k = 0
    while k < x.len and toLowerAscii(h[i + k]) == x[k]: inc k
    if k == x.len: return true
  false

var hitWords: seq[string]
var hitGroups: seq[seq[bool]]              # (for each word: the groups whose name has it)

proc matches(c: Chan; ws: openArray[string]): bool =
  ## Each word is in the channel's name or its group. (2.7: looked for in the names as they
  ## are; 2.8: the groups' names looked through once for the words, not for each channel.)
  if ws.len == 0: return true
  var same = hitWords.len == ws.len and hitGroups.len == ws.len and hitGroups[0].len == groupCount()
  if same:
    for i, x in ws:
      if hitWords[i] != x:
        same = false
        break
  if not same:
    hitWords = @ws
    hitGroups.setLen(ws.len)
    let n = groupCount()
    for i, x in ws:
      hitGroups[i] = newSeq[bool](n)
      for g in 1 ..< n: hitGroups[i][g] = has(groupName(int32(g)), x)
  for i, x in ws:
    if not (hitGroups[i][c.g] or c.nameHas(x)): return false
  true

proc chanMenuFor(c: Chan; blk = -1; at = -1) =
  chMenu = c
  chMenuBlock = blk
  chMenuAt = at
  chMenuOpen = true
  haptic()

proc chanRows(list: openArray[Chan]; key: string; blk = -1) =
  ## A short list of the user's own (your channels, a block, what was watched), the page's
  ## search over it.
  let ws = filter.strip.toLowerAscii.splitWhitespace
  var shown: seq[int]
  for i in 0 ..< list.len:
    template c: untyped = list[i]
    if ws.len == 0 or matches((c.name & " " & c.group).toLowerAscii, ws): shown.add i
  if shown.len == 0:
    emptyState(nfSearch, if list.len == 0: "Nothing here yet" else: "Nothing matches",
               detail = if list.len == 0: "Hold a channel to put it here." else: "")
    return
  let items = @list
  let hit = showChans(shown.len, proc (i: int): Chan = items[shown[i]], key)
  if hit.clicked >= 0:
    if ws.len == 0: openItem(list, hit.clicked)
    else:
      var part: seq[Chan]
      for i in shown: part.add list[i]
      openItem(part, hit.clicked)
  elif hit.held >= 0: chanMenuFor(list[shown[hit.held]], blk, shown[hit.held])


proc diagTestTick() =
  ## (2.5) The self test, a step at a time: the first live channel for 12 seconds, then the first
  ## film for 12 seconds -- what each did is in the report.
  if diagTesting == 0: return
  wakeIn(250)
  proc first(kind: ChanKind): int =
    for i in 0 ..< chans.len:
      if chans[i].kind == kind: return i
    -1
  case diagTesting
  of 1:
    let i = first(ckLive)
    if i < 0:
      diagEvent("self test: no live channel in the playlist")
      diagTesting = 3
    else:
      diagEvent("self test: a live channel")
      watch([chans[i]], 0)
      diagTesting = 2
    diagStepAt = ui.now
  of 2:
    if ui.now - diagStepAt > 12_000:
      closePlayer()
      diagTesting = 3
      diagStepAt = ui.now
  of 3:
    if ui.now - diagStepAt > 1500:
      let i = first(ckMovie)
      if i < 0:
        diagEvent("self test: no film in the playlist")
        diagTesting = 5
      else:
        diagEvent("self test: a film")
        watch([chans[i]], 0)
        diagTesting = 4
      diagStepAt = ui.now
  of 4:
    if ui.now - diagStepAt > 12_000:
      closePlayer()
      diagTesting = 5
  else:
    diagTesting = 0
    diagEvent("self test: done")
    toast("The self test is done: Copy Details for a Report")

proc appNotes(): string =
  ## (2.8) The app's own lines for the kit's frame report (`frameReportNotes`): its pictures, its
  ## memory, what was played and what happened.
  result = "Running for: " & $(int(epochTime() - diagStart)) & " s"
  result.add "\nPictures (the kit's): " & $picturesDecoded() & " decoded since the start, " & $(keptPictureBytes() div (1024 * 1024)) & " MB kept of " &
             $(pictureBudget div (1024 * 1024)) & " MB allowed, " & $picturesFailed() & " could not be had, " &
             $(assetCacheBytes() div 1024) & " KB of files kept"
  result.add "\nMemory of the app every 10 s (MB): " & diagMem.join(" ")
  result.add "\nOptions: controls on the picture " & $optOnPicture & ", lighter picture " & $optLight &
             ", trailers " & $optCardTrailer & ", small window " & $optAutoPip & ", fast player " & $optExo
  result.add "\nPLAYS (" & $diagPlays.len & ")"
  if diagPlays.len == 0: result.add "\n(nothing was played: play a channel and a film, or run the self test)"
  for r in diagPlays: result.add "\n- " & diagPlayLine(r)
  result.add "\nEVENTS"
  for e in diagEvents[max(0, diagEvents.len - 40) .. ^1]: result.add "\n" & e
  result.add "\nWHAT WENT WRONG (" & $logLines.len & ")"
  for e in logLines[max(0, logLines.len - 15) .. ^1]: result.add "\n" & e

proc debugReport(): string =
  ## (2.8) The report to copy: the kit's facts of the device and the drawing (the app's own lines
  ## among them: `moreDeviceFacts`), then its frame report with the app's notes at its top.
  result = "Ramsa TV " & TvVersion
  for (k, v) in deviceFacts(): result.add "\n" & k & ": " & v
  result.add "\n\n" & frameReportText(8)
