## Shelves of pictures, as a film or music service lays out its home (0.99, drawn for Ramsa TV):
## a row of posters the finger slides sideways under its heading -- tall or wide or square, the
## ten best numbered, a line of how much was watched under each, a gray line under its name --,
## a row of round logos, and the picture across a film's page that drifts as the page scrolls.
##
## .. code-block:: nim
##   import retroui/shelves
##
##   let h = posterShelf("Continue Watching", films.len, proc (i: int): ShelfItem =
##     ShelfItem(title: films[i].name, subtitle: "38 min left", picture: posterOf(i),
##               progress: films[i].seen, shared: "poster:" & films[i].id),
##     key = "continue", seeAll = true, wantPicture = proc (i: int) = fetchPoster(i))
##   if h.hit >= 0: openFilm(h.hit)          # tapped (or Enter on it)
##   if h.held >= 0: filmMenu(h.held)        # held (or right-clicked)
##   if h.seeAll: nav.push("all")
##
## Only the posters on the screen are asked for (`item`), and `ahead` past them their pictures
## (`wantPicture`): a shelf of thousands costs what shows. A poster with `shared` moves to the
## page it opens (`sharedRect`, retroui/pages). The left and right keys go along a shelf with
## the focus, as a TV's remote does.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[hashes, unicode]
import gfx, core, widgets, pages
import uirelays/input

type
  ShelfShape* = enum
    ## A shelf's pictures.
    ssPoster      ## 2:3, a film's poster
    ssWide        ## 16:9, a still, an episode
    ssSquare      ## 1:1, an album's cover, a channel's logo

  ShelfItem* = object
    ## One picture of a shelf.
    title*: string        ## its name under it (none on a numbered shelf)
    subtitle*: string     ## a gray line under its name ("38 min left")
    picture*: Bitmap      ## nil while it comes: its color and its name's first letter
    tint*: Color          ## that color (Color(): one made from its name)
    progress*: float      ## how much of it was watched, a line along its foot (0: none)
    dim*: bool            ## darkened: not to be had now (a stream that is down)
    badge*: string        ## a small tag on its corner ("NEW", "4K")
    shared*: string       ## its `sharedRect` key: it moves to the page it opens

  ShelfHit* = object
    ## What happened on a shelf this frame.
    hit*: int             ## the one tapped, clicked or Entered (-1 none)
    held*: int            ## the one a finger was held on, or right-clicked (-1 none)
    seeAll*: bool         ## "See All" by its heading pressed
    first*, last*: int    ## the ones on the screen (-1, -1 none)

const Tints = [color(176, 60, 60), color(60, 120, 176), color(70, 150, 100), color(150, 100, 190),
               color(196, 130, 50), color(50, 150, 160), color(170, 70, 130), color(110, 110, 120)]

proc tintOf(s: string): Color = Tints[abs(hash(s)) mod Tints.len]

proc firstLetter(s: string): string =
  for r in s.toRunes:
    if r.isAlpha or r.int in 0x30 .. 0x39: return ($r).toUpper
  "?"

proc shelfHeading*(title: string; seeAll = false): bool =
  ## A shelf's heading: its title, bold, and "See All" at its end -- true when that was pressed.
  let st = style(bold = true, size = 1.15)
  let r = place(0, lineHeight(st) + dp(10), fill = true)
  let t = tr(title)
  text(lineStart(r, textWidth(t, st), ui.rtl or textIsRtl(t)), r.y + dp(4), t, ui.theme.text, st)
  if seeAll:
    let all = tr("See All")
    let ls = style(size = 0.9)
    let w = textWidth(all, ls) + dp(16)
    let br = if ui.rtl: rect(r.x, r.y, w, r.h) else: rect(r.x + r.w - w, r.y, w, r.h)
    let allId = idOf("shelf-all:" & title)
    let h = interact(allId, br, focusable = true)
    text(br.x + dp(8), r.y + (r.h - lineHeight(ls)) div 2 + dp(2), all,
         if h.down: mixColor(ui.theme.select, ui.theme.text, 0.3) else: ui.theme.select, ls)
    if h.focused:
      focusFrame(br)
      ui.takesEnter = true
    if accessOn: accessNode(arButton, all, id = allId, r = br)
    result = h.clicked or (h.focused and canInput() and keyHit(KeyEnter))

proc bigNumeral*(r: Rect; n: int) =
  ## A place among the ten best: its numeral large and hollow -- an outline, the page's color in
  ## it -- at the foot of `r`, as the film services draw them.
  let lab = $n
  let st = style(bold = true, size = float(r.h) / float(lineHeight(style(bold = true))) * 0.82)
  let tw = textWidth(lab, st)
  textOutlined(r.x + r.w - tw, r.y + r.h - lineHeight(st) + dp(4), lab, ui.theme.window,
               mixColor(ui.theme.text, ui.theme.window, 0.4), st, width = max(1, dp(2) div 1))

proc shelfPicture*(r: Rect; it: ShelfItem; corner: float) =
  ## One of a shelf's pictures in `r`: its picture filling it (or its color and first letter),
  ## darkened when `dim`, its progress line, its badge.
  masked(r, corner):
    if it.picture != nil and it.picture.pixelsReady: drawBitmapCover(r, it.picture)
    else:
      let c = if it.tint.a != 0: it.tint else: tintOf(it.title)
      gradientFill(r, mixColor(c, color(255, 255, 255), 0.12), mixColor(c, color(0, 0, 0), 0.35))
      let ls = style(bold = true, size = clamp(float(min(r.w, r.h)) / float(lineHeight(style())) * 0.45, 1.0, 4.0))
      let l = firstLetter(it.title)
      text(r.x + (r.w - textWidth(l, ls)) div 2, r.y + (r.h - lineHeight(ls)) div 2, l,
           color(255, 255, 255), ls)
    if it.dim: fill(r, withAlpha(color(4, 10, 14), 170))
    if it.progress > 0.01:
      let pr = rect(r.x + dp(6), r.y + r.h - dp(8), r.w - dp(12), dp(3))
      fill(pr, withAlpha(color(255, 255, 255), 70))
      fill(rect(pr.x, pr.y, int(float(pr.w) * min(1.0, it.progress)), pr.h), ui.theme.select)
  if it.badge.len > 0:
    let bs = style(bold = true, size = 0.7)
    let bw = textWidth(it.badge, bs) + dp(8)
    let br = rect(r.x + r.w - bw - dp(5), r.y + dp(5), bw, lineHeight(bs) + dp(2))
    roundRect(br, float(dp(4)), withAlpha(color(0, 0, 0), 170))
    text(br.x + dp(4), br.y + dp(1), it.badge, color(255, 255, 255), bs)

proc posterShelf*(title: string; count: int; item: proc (i: int): ShelfItem; key: string;
                  shape = ssPoster; numbered = false; seeAll = false; width = 0; ahead = 3;
                  wantPicture: proc (i: int) = nil): ShelfHit =
  ## A shelf of `count` pictures under `title` ("": no heading), slid sideways by a finger, the
  ## wheel or the keys; `item(i)` asked only for those on the screen, `wantPicture(i)` for the
  ## `ahead` past them -- their pictures fetched before they are slid to. `numbered`: each with
  ## its place before it, large (the ten best). `width`: a picture's width (0: the shape's own).
  result = ShelfHit(hit: -1, held: -1, first: -1, last: -1)
  if title.len > 0 and shelfHeading(title, seeAll): result.seeAll = true
  if count <= 0: return
  let pw = if width > 0: width
           else: (case shape
             of ssPoster: (if numbered: dp(104) else: dp(112))
             of ssWide: dp(200)
             of ssSquare: dp(120))
  let ph = case shape
    of ssPoster: pw * 3 div 2
    of ssWide: pw * 9 div 16
    of ssSquare: pw
  let numW = if numbered: pw div 2 else: 0
  let cw = pw + numW
  let gap = if numbered: dp(4) else: dp(10)
  let st = style(size = 0.86)
  let lh = lineHeight(st)
  # (the lines under the pictures: as many as the ones on the screen have -- a name, a gray one)
  var lines = 0
  let h0 = ph + dp(8)
  let id = idOf("shelf:" & key)
  var ws = state(id)
  let total = count * cw + max(0, count - 1) * gap
  # (its height: the pictures', and their lines' as last frame had them)
  let r = place(0, h0 + ws.aux * lh + (if ws.aux > 0: dp(5) else: 0), fill = true)
  let hi = max(0, total - r.w)
  var x = clamp(ws.scrollX, 0, hi)
  let focusHere = ui.focus >= id + 7 and ui.focus < id + 7 + Id(count)
  if not onScreen(r) and not focusHere:
    # (0.99.1: scrolled out of sight -- nothing asked for, nothing drawn; within a screen of the
    # page's edge, the pictures that will show first are wanted already)
    let cl = clipRect()
    if wantPicture != nil and r.y < cl.y + cl.h + cl.h and r.y + r.h > cl.y - cl.h:
      let firstI = x div (cw + gap)
      for i in firstI .. min(count - 1, (x + r.w) div (cw + gap) + ahead): wantPicture(i)
    return
  if hi > 0:
    scrollPan(id, x, hi, r, sideways = true)
    if hover(r) and canInput() and (ui.wheelX != 0 or (ui.wheel != 0 and ShiftPressed in ui.mods)):
      x = clamp(x - (if ui.wheelX != 0: ui.wheelX else: ui.wheel) * dp(48), 0, hi)
      ui.wheel = 0
      ui.wheelX = 0
    scrollTick(id, x, hi)
  let clip = clipRect()
  let corner = float(dp(8))
  pushClip(r)
  for i in 0 ..< count:
    let cx0 = i * (cw + gap) - x
    let cx = if ui.rtl: r.x + r.w - cx0 - cw else: r.x + cx0
    if cx0 + cw < 0: continue
    if cx0 > r.w:
      if wantPicture != nil and cx0 <= r.w + ahead * (cw + gap): wantPicture(i)
      continue
    if result.first < 0: result.first = i
    result.last = i
    let it = item(i)
    var nl = 0
    if not numbered and it.title.len > 0: nl = 1
    if not numbered and it.subtitle.len > 0: nl = 2
    lines = max(lines, nl)
    let cell = rect(cx, r.y, cw, r.h - dp(4))
    let cid = id + 7 + Id(i)
    var hit = interact(cid, cell, focusable = true)
    if hit.focused and canInput():
      ui.takesEnter = true
      let fwd = if ui.rtl: KeyLeft else: KeyRight
      let back = if ui.rtl: KeyRight else: KeyLeft
      if keyHit(KeyEnter): hit.clicked = true
      elif keyHit(fwd) and i + 1 < count:
        ui.focus = cid + 1
        x = clamp((i + 1) * (cw + gap) - r.w div 2, 0, hi)
      elif keyHit(back) and i > 0:
        ui.focus = cid - 1
        x = clamp((i - 1) * (cw + gap) - r.w div 2, 0, hi)
    let px0 = if ui.rtl: cx else: cx + numW
    if numbered: bigNumeral(rect(if ui.rtl: cx + pw - dp(10) else: cx, r.y + dp(6), numW + dp(10), ph - dp(6)), i + 1)
    var pic = pressShape(rect(px0, r.y, pw, ph), hit.down)
    if it.shared.len > 0: pic = sharedRect(it.shared, pic)
    shelfPicture(pic, it, corner)
    if hit.focused: focusFrame(rect(pic.x - dp(2), pic.y - dp(2), pic.w + dp(4), pic.h + dp(4)))
    if not numbered:
      let ty = r.y + ph + dp(5)
      if it.title.len > 0:
        let t = ellipsize(it.title, pw, st)
        text(if ui.rtl: px0 + pw - textWidth(t, st) else: px0, ty, t,
             mixColor(ui.theme.text, ui.theme.gray, 0.25), st)
      if it.subtitle.len > 0:
        let t = ellipsize(tr(it.subtitle), pw, st)
        text(if ui.rtl: px0 + pw - textWidth(t, st) else: px0, ty + lh, t, ui.theme.gray, st)
    if accessOn: accessNode(arButton, it.title, id = cid, r = cell)
    if hit.clicked and not scrollCaught(): result.hit = i
    elif ui.rpressed and canInput() and mouseIn(cell) and mouseIn(clip): result.held = i   # (a long press too)
  popClip()
  if x != ws.scrollX or lines != ws.aux:
    if lines != ws.aux: ui.redraw = true       # (the lines under them changed: laid out again)
    ws.scrollX = x
    ws.aux = lines
    state(id) = ws

proc posterShelf*(title: string; items: openArray[ShelfItem]; key: string; shape = ssPoster;
                  numbered = false; seeAll = false; width = 0): ShelfHit =
  ## A shelf of `items` (see the other `posterShelf`).
  let n = items.len
  var copy = newSeq[ShelfItem](n)
  for i in 0 ..< n: copy[i] = items[i]
  posterShelf(title, n, proc (i: int): ShelfItem = copy[i], key, shape, numbered, seeAll, width)

proc posterRow*(title: string; pictures: openArray[(string, Bitmap)]; key: string;
                shape = ssPoster): int =
  ## The simplest shelf (0.99.1): `title` over pictures and their names -- the one tapped (-1
  ## none). `posterShelf` for the rest (only what shows asked for, progress, held, See All).
  let n = pictures.len
  var copy = newSeq[(string, Bitmap)](n)
  for i in 0 ..< n: copy[i] = pictures[i]
  posterShelf(title, n, proc (i: int): ShelfItem = ShelfItem(title: copy[i][0], picture: copy[i][1]),
              key, shape).hit

proc logoShelf*(items: openArray[ShelfItem]; key: string; size = 0): int =
  ## A row of round logos, their names under them -- as many as fit: channels, people. The one
  ## tapped (-1 none). `size`: a logo's width (0: 62 points).
  result = -1
  let d = if size > 0: size else: dp(62)
  let gap = dp(14)
  let w = layoutWidth()
  let n = min(items.len, max(1, (w + gap) div (d + gap)))
  let st = style(size = 0.85)
  let r = place(0, d + lineHeight(st) + dp(14), fill = true)
  let base = idOf("logos:" & key)
  if not onScreen(r) and not (ui.focus > base and ui.focus <= base + Id(n)): return   # (out of sight)
  for i in 0 ..< n:
    let it = items[i]
    let x0 = i * (d + gap)
    let cxl = if ui.rtl: r.x + r.w - x0 - d else: r.x + x0
    let cell = rect(cxl, r.y, d, r.h)
    let h = interact(base + Id(i + 1), cell, focusable = true)
    let k = if h.down: 0.94 else: 1.0
    let dd = int(float(d) * k)
    let pic = rect(cxl + (d - dd) div 2, r.y + (d - dd) div 2, dd, dd)
    shelfPicture(pic, ShelfItem(title: it.title, picture: it.picture, tint: it.tint, dim: it.dim),
                 float(dd) / 2)
    if it.progress > 0.01:
      fill(rect(cell.x + dp(8), r.y + d + dp(2), int(float(d - dp(16)) * min(1.0, it.progress)), dp(3)),
           ui.theme.select)
    if h.focused: focusFrame(pic)
    let nm = ellipsize(it.title, d + gap - dp(2), st)
    text(cxl + (d - textWidth(nm, st)) div 2, r.y + d + dp(7), nm, ui.theme.gray, st)
    if accessOn: accessNode(arButton, it.title, id = base + Id(i + 1), r = cell)
    if h.focused: ui.takesEnter = true
    if h.clicked or (h.focused and canInput() and keyHit(KeyEnter)): result = i

proc backdropHeader*(b: Bitmap; height: int; drift = 3; tint = Color()): Rect =
  ## A picture across the top of a page, `height` high -- a film's page --, inside its `panel`:
  ## as the page scrolls it drifts `drift` times slower than the page (3: a third as fast), and
  ## its foot fades into the page. Without a picture: `tint` (or the page's face) shaded. Its
  ## rectangle: draw the poster, the title on it.
  result = place(0, height, fill = true)
  let top = result
  let d = clamp(panelScrollY() div max(1, drift), 0, height div 3)
  if b != nil and b.pixelsReady:
    pushClip(top)
    drawBitmapCover(rect(top.x, top.y + d - height div 12, top.w, height + height div 6), b)
    popClip()
  else:
    let c = if tint.a != 0: tint else: ui.theme.face
    gradientFill(top, mixColor(c, ui.theme.window, 0.2), mixColor(c, ui.theme.window, 0.6))
  let fadeH = height * 2 div 3
  gradientFill(rect(top.x, top.y + height - fadeH, top.w, fadeH), withAlpha(ui.theme.window, 0),
               ui.theme.window)
