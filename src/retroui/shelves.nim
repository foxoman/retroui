## Shelves of pictures, as a film or music service lays out its home (0.99, drawn for Ramsa TV):
## a row of posters the finger slides sideways under its heading -- tall or wide or square, the
## ten best numbered, a line of how much was watched under each, a gray line under its name --,
## a row of round logos, and the picture across a film's page that drifts as the page scrolls.
## (0.99.4) A banner of titles swiped one at a time (`heroBanner`), a title's card for a bottom
## sheet (`titleCard`), the pale lines of what is coming and the word that it is taking long
## (`waitFor`); a picture by its web address or file (`ShelfItem.src`, `retroui/picture`).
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

import std/[hashes, unicode, tables]
import gfx, core, widgets, pages, modern, picture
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
    src*: string          ## (0.99.4) its picture's web address or file, when `picture` is nil:
                          ## fetched, decoded at its size and kept by the kit (`pictureBitmap`)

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
    let allId = idOfLabel("shelf-all:", title)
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
  let pic = if it.picture == nil and it.src.len > 0: pictureBitmap(it.src, r.w, r.h) else: it.picture
  # (0.99.34: the picture alone in its mask -- the GPU's shader rounds it as it is drawn; the rest
  # rounded by its own shape, or kept clear of the corners. A dim, a progress line, a placeholder
  # in the mask with it made the GPU copy what was under the corners and put it back: a page of
  # them, Ramsa TV's home, broke its drawing 40 times a frame -- 48 ms on an Adreno 610)
  if pic != nil and pic.pixelsReady:
    masked(r, corner): drawBitmapCover(r, pic)
  elif it.src.len > 0 and not pictureFailed(it.src, r.w, r.h): shimmer(r, corner)
  else:
    let c = if it.tint.a != 0: it.tint else: tintOf(it.title)
    gradientFill(r, mixColor(c, color(255, 255, 255), 0.12), mixColor(c, color(0, 0, 0), 0.35), radius = corner)
    let ls = style(bold = true, size = clamp(float(min(r.w, r.h)) / float(lineHeight(style())) * 0.45, 1.0, 4.0))
    let l = firstLetter(it.title)
    text(r.x + (r.w - textWidth(l, ls)) div 2, r.y + (r.h - lineHeight(ls)) div 2, l,
         color(255, 255, 255), ls)
  if it.dim: roundRect(r, corner, withAlpha(color(4, 10, 14), 170))
  if it.progress > 0.01:
    # (its ends clear of the rounded corners)
    let side = max(dp(6), int(corner + 0.99))
    let pr = rect(r.x + side, r.y + r.h - dp(8), r.w - 2 * side, dp(3))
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
                  wantPicture: proc (i: int) = nil; snap = false): ShelfHit =
  ## A shelf of `count` pictures under `title` ("": no heading), slid sideways by a finger, the
  ## wheel or the keys; `item(i)` asked only for those on the screen, `wantPicture(i)` for the
  ## `ahead` past them -- their pictures fetched before they are slid to. `numbered`: each with
  ## its place before it, large (the ten best). `width`: a picture's width (0: the shape's own).
  ## `snap` (0.99.4): let go, it comes to rest with a picture at its start (`scrollSnap`). A
  ## remote's or the keys' focus glides along it, the one focused a little larger (0.99.4).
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
  let id = idOfLabel("shelf:", key)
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
    if snap: scrollSnap(id, cw + gap)
    scrollPan(id, x, hi, r, sideways = true)
    scrollWheel(id, x, hi, r, dp(48), sideways = true)
    scrollTick(id, x, hi)
  let clip = clipRect()
  let corner = float(dp(8))
  pushClip(r)
  let fineX = scrollFine(id, x)
  let fine = beginFine((if ui.rtl: -fineX else: fineX), 0)     # (0.99.59: between two units while it moves)
  if hi > 0: inScroller(true)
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
        scrollTo(id, x, clamp((i + 1) * (cw + gap) - r.w div 2 + cw div 2, 0, hi), hi)   # (0.99.4: gliding)
      elif keyHit(back) and i > 0:
        ui.focus = cid - 1
        scrollTo(id, x, clamp((i - 1) * (cw + gap) - r.w div 2 + cw div 2, 0, hi), hi)
    let px0 = if ui.rtl: cx else: cx + numW
    if numbered: bigNumeral(rect(if ui.rtl: cx + pw - dp(10) else: cx, r.y + dp(6), numW + dp(10), ph - dp(6)), i + 1)
    var pic = pressShape(rect(px0, r.y, pw, ph), hit.down)
    if hit.focused and ui.focusCues:
      # (0.99.4: focused by a remote or the keys, a TV's way: the picture a little larger)
      let g = max(dp(2), pw div 24)
      pic = rect(pic.x - g, pic.y - g * ph div pw, pic.w + 2 * g, pic.h + 2 * g * ph div pw)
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
  if hi > 0: inScroller(false)
  if fine: endFine()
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
  let base = idOfLabel("logos:", key)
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

# ---- a banner of titles (0.99.4) ---------------------------------------------------------------------

type
  HeroItem* = object
    ## A title of a `heroBanner`.
    title*: string        ## its name, large
    subtitle*: string     ## a line under it ("2024 · Drama · 2 h 10 min")
    picture*: Bitmap      ## its picture (nil: `src`'s, else its color)
    src*: string          ## its picture's web address or file (`pictureBitmap`)
    tint*: Color          ## its color while it has no picture (Color(): one made from its name)
    action*: string       ## its key's word ("Play"; "": none)
  HeroHit* = object
    ## What happened on a `heroBanner` this frame.
    hit*: int             ## the title tapped, clicked or Entered (-1 none)
    action*: int          ## the title whose key was pressed (-1 none)
    shown*: int           ## the title in view

var heroTouched: Table[Id, int]         # (when each banner last moved by a hand: it waits a while)

proc heroBanner*(count: int; item: proc (i: int): HeroItem; key: string; height = 0;
                 everyMs = 7000): HeroHit =
  ## A banner across the page, one title at a time -- its picture filling it, darker toward its
  ## foot under its name, a line and its key --, swiped sideways one title a swipe (`scrollSnap`
  ## paging), going on to the next by itself every `everyMs` while nobody touches it (0: never),
  ## dots under it saying which. The left and right keys with the focus on it go along (a TV's
  ## remote), Enter or a tap is `hit`. `height` 0: nine sixteenths of its width, at most two
  ## fifths of the window. `item(i)` asked only for the titles in view.
  result = HeroHit(hit: -1, action: -1)
  if count <= 0: return
  let w0 = available()
  let h = if height > 0: height else: min(w0 * 9 div 16, ui.h * 2 div 5)
  let r = place(0, h, fill = true)
  let id = idOfLabel("hero:", key)
  var ws = state(id)
  let hi = (count - 1) * r.w
  var x = clamp(ws.scrollX, 0, hi)
  let was = x
  if not onScreen(r) and ui.focus != id + 1: return
  scrollSnap(id, r.w, paging = true)
  if scrollPan(id, x, hi, r, sideways = true) or (ui.mouseDown and mouseIn(r)): heroTouched[id] = ui.now
  scrollTick(id, x, hi)
  let cur = clamp((x + r.w div 2) div max(1, r.w), 0, count - 1)
  result.shown = cur
  let hit = interact(id + 1, r, focusable = true)
  if hit.focused and canInput():
    ui.takesEnter = true
    let fwd = if ui.rtl: KeyLeft else: KeyRight
    let back = if ui.rtl: KeyRight else: KeyLeft
    if keyHit(KeyEnter): result.hit = cur
    elif keyHit(fwd) and cur + 1 < count:
      scrollTo(id, x, (cur + 1) * r.w, hi)
      heroTouched[id] = ui.now
    elif keyHit(back) and cur > 0:
      scrollTo(id, x, (cur - 1) * r.w, hi)
      heroTouched[id] = ui.now
  if hit.clicked and not scrollCaught() and abs(x - was) < dp(4): result.hit = cur
  # (by itself: the next title after a while untouched -- the first again after the last)
  if everyMs > 0 and count > 1 and not scrolling(id) and not ui.mouseDown:
    let since = ui.now - heroTouched.getOrDefault(id, ui.now - 1)
    if not heroTouched.hasKey(id): heroTouched[id] = ui.now
    elif since >= everyMs:
      scrollTo(id, x, ((cur + 1) mod count) * r.w, hi)
      heroTouched[id] = ui.now
    else: wakeInShown(r, everyMs - since, "a banner's next title")
  let white = color(255, 255, 255)
  pushClip(r)
  let fineX = scrollFine(id, x)
  let fine = beginFine((if ui.rtl: -fineX else: fineX), 0)     # (0.99.59: between two units while it moves)
  for i in max(0, (x - 1) div max(1, r.w)) .. min(count - 1, (x + r.w) div max(1, r.w)):
    let off = i * r.w - x
    let pr = rect(if ui.rtl: r.x - off else: r.x + off, r.y, r.w, r.h)
    let it = item(i)
    let pic = if it.picture == nil and it.src.len > 0: pictureBitmap(it.src, pr.w, pr.h) else: it.picture
    if pic != nil and pic.pixelsReady: drawBitmapCover(pr, pic)
    else:
      let c = if it.tint.a != 0: it.tint else: tintOf(it.title)
      gradientFill(pr, mixColor(c, white, 0.1), mixColor(c, color(0, 0, 0), 0.45))
    # (its foot darkened, under its words)
    let fh = pr.h * 11 div 20
    gradientFill(rect(pr.x, pr.y + pr.h - fh, pr.w, fh), withAlpha(color(0, 0, 0), 0), withAlpha(color(0, 0, 0), 200))
    let ts = style(bold = true, size = clamp(float(pr.h) / float(FontH) / 9, 1.3, 2.6))
    let ss = style(size = 0.9)
    var y = pr.y + pr.h - dp(20) - (if count > 1: dp(10) else: 0)
    var keyR: Rect
    if it.action.len > 0:
      let bs = style(bold = true)
      let bw = textWidth(tr(it.action), bs) + dp(36)
      y -= CtrlH + dp(10)
      keyR = rect(if ui.rtl: pr.x + pr.w - dp(18) - bw else: pr.x + dp(18), y, bw, CtrlH + dp(6))
      y -= dp(8)
    if it.subtitle.len > 0:
      y -= lineHeight(ss)
      let t = ellipsize(tr(it.subtitle), pr.w - dp(36), ss)
      text(if ui.rtl: pr.x + pr.w - dp(18) - textWidth(t, ss) else: pr.x + dp(18), y, t, withAlpha(white, 210), ss)
      y -= dp(2)
    y -= lineHeight(ts)
    let t = ellipsize(it.title, pr.w - dp(36), ts)
    text(if ui.rtl: pr.x + pr.w - dp(18) - textWidth(t, ts) else: pr.x + dp(18), y, t, white, ts)
    if it.action.len > 0:
      let kh = interact(id + 16 + Id(i), keyR, focusable = false)
      roundRect(keyR, float(keyR.h) / 2, if kh.down: mixColor(white, color(0, 0, 0), 0.2) else: white)
      let bs = style(bold = true)
      text(keyR.x + (keyR.w - textWidth(tr(it.action), bs)) div 2, keyR.y + (keyR.h - lineHeight(bs)) div 2,
           tr(it.action), color(20, 20, 20), bs)
      if kh.clicked and not scrollCaught(): result.action = i
    if accessOn: accessNode(arButton, it.title, id = id + 1, r = pr)
  if fine: endFine()
  # (which one: dots at its foot)
  if count > 1 and count <= 16:
    let d = dp(6)
    let gap = dp(6)
    let dw = count * d + (count - 1) * gap
    var dx = r.x + (r.w - dw) div 2
    for i in 0 ..< count:
      let k = if ui.rtl: count - 1 - i else: i
      roundRect(rect(dx, r.y + r.h - dp(14), d, d), float(d) / 2,
                withAlpha(white, if k == cur: 240 else: 110))
      dx += d + gap
  if hit.focused: focusFrame(inset(r, dp(2)))
  popClip()
  if x != ws.scrollX:
    ws.scrollX = x
    state(id) = ws

# ---- a title's card (0.99.4) ---------------------------------------------------------------------

type TitleCard* = object
  ## A film's, a series', a channel's card (`titleCard`), as a bottom sheet shows it.
  title*: string          ## its name
  meta*: string           ## a line of what it is ("2024 · 2 h 10 min · 13+")
  plot*: string           ## what it is about
  picture*: Bitmap        ## its picture, wide (nil: `src`'s)
  src*: string            ## its picture's web address or file
  actions*: seq[string]   ## its keys ("Play", "My List", "Trailer"): the first the main one

proc titleCard*(c: TitleCard; plotLines = 4): int =
  ## A title's card where it is laid out -- inside a `bottomSheet` (retroui/mobile) as the film
  ## services show one when a poster is tapped: its picture across the top, its name, a line of
  ## what it is, `plotLines` of what it is about, and its keys in a row (the first the main one,
  ## Enter's). The key pressed (its place in `actions`; -1 none).
  result = -1
  let w = available()
  let pr = place(0, w * 9 div 16, fill = true)
  let pic = if c.picture == nil and c.src.len > 0: pictureBitmap(c.src, pr.w, pr.h) else: c.picture
  # (0.99.34: the picture alone in its mask -- the shader rounds it --, the others round themselves)
  if pic != nil and pic.pixelsReady:
    masked(pr, float(dp(10))): drawBitmapCover(pr, pic)
  elif c.src.len > 0 and not pictureFailed(c.src, pr.w, pr.h): shimmer(pr, float(dp(10)))
  else:
    let k = tintOf(c.title)
    gradientFill(pr, mixColor(k, color(255, 255, 255), 0.1), mixColor(k, color(0, 0, 0), 0.4), radius = float(dp(10)))
  label c.title, 1.4, bold = true
  if c.meta.len > 0: label c.meta, color = ui.theme.gray
  if c.plot.len > 0:
    var lines = wrapLines(tr(c.plot), w)
    if lines.len > plotLines:
      lines.setLen(plotLines)
      lines[^1] = ellipsize(lines[^1] & "...", w)
    for l in lines: label l, literal = true
  if c.actions.len > 0:
    row:
      for i, a in c.actions:
        if button(a, isDefault = i == 0, accent = i == 0): result = i

# ---- what is coming, and when it is taking long (0.99.4) -------------------------------------------------

type WaitState* = enum
  ## What `waitFor` shows.
  wsReady      ## it is here: nothing drawn
  wsWaiting    ## pale lines of what is coming
  wsLong       ## it has taken longer than it should: the word, and Try Again
  wsRetry      ## Try Again pressed (this frame): ask for it again

var waits: Table[string, int]          # (when each wait began)

proc waitFor*(key: string; ready: bool; timeoutMs = 15_000; lines = 3; what = ""): WaitState =
  ## (0.99.4) Something asked for and not here yet -- a page's list, a guide, a search --: while
  ## it is not `ready`, `lines` pale lines a light passes along where it will be; past
  ## `timeoutMs` the words that it is taking long ("`what` is taking long", "It is taking long")
  ## and Try Again, whose press is `wsRetry` (the wait begun again). `key` names the wait.
  if ready:
    waits.del key
    return wsReady
  if key notin waits: waits[key] = ui.now
  let since = ui.now - waits[key]
  if since < timeoutMs:
    let lh = FontH + dp(6)
    let r = place(0, lines * lh + dp(4), fill = true)
    for i in 0 ..< lines:
      let lw = if i == lines - 1: r.w * 3 div 5 else: r.w - (i mod 3) * dp(18)
      shimmer(rect(r.x, r.y + i * lh, lw, FontH - dp(2)), float(dp(4)))
    wakeInShown(r, min(timeoutMs - since, 1000), "what is coming")
    return wsWaiting
  label(if what.len > 0: tr(what) & " " & tr("is taking long.") else: tr("It is taking long."),
        color = ui.theme.gray)
  result = wsLong
  if button("Try Again"):
    waits[key] = ui.now
    result = wsRetry
