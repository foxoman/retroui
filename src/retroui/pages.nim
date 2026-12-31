## Pages one over another, as phones go through an app (Qt's StackView,
## Flutter's Navigator, SwiftUI's NavigationStack): a page opens over the
## one before and Back goes back to it -- the phone's Back button, Esc,
## Alt+Left, or `pageHeader`'s Back -- each new page sliding in. And a list
## beside the details of what is picked in it (`listDetail`): side by side
## where there is room, one at a time on a phone.
##
## .. code-block:: nim
##   var nav = initPages("inbox")
##   var picked = -1
##
##   app "Mail", 400, 500:
##     pageView(nav):                     # the page on top, in the room left
##       case nav.page
##       of "inbox":
##         pageHeader(nav, "Inbox")
##         if button("Open the first"): picked = 0; nav.push("message")
##       of "message":
##         pageHeader(nav, "Message")        # with Back
##         label "Message " & $picked
##
## Pages are names (strings), so `case nav.page` reads as the app's map.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, tables]
import gfx, core, widgets, desktop, pixelicons

type PageStack* = object
  ## The pages open, the first the home page, the last the one shown.
  pages*: seq[string]
  slide: int                  # (1: one opened, from the right; -1: one closed)
  t0: int
  swiping: bool               # (a finger drags the page from the left edge: Back as it lets go)
  swipeX0, swipeDx: int
  springFrom, springT0: int   # (let go short of going back: the page sliding home again)
  speed: float                # (how fast the finger went, pixels a millisecond: a flick, 0.95)
  lastX, lastT: int

const SlideMs = 220

# ---- a picture on both pages: moved from one to the other (0.99) --------------------------------

type SharedSpot = object
  r: Rect                     # (where it was drawn last)
  gen, at, frame: int         # (in which pages, when)
  fromR: Rect                 # (moving: from here)
  t0: int                     # (moving since; 0: still)

var
  sharedSpots: Table[string, SharedSpot]
  pageGen = 0                 # (the pages shown changed: a push, a pop)

proc pagesChanged*() =
  ## The page shown changed (0.99): what `sharedRect` draws on both moves. `push`, `pop` and
  ## `goHome` say it themselves; an app switching its pages its own way says it. 0.99.32: what
  ## rises in as a page opens (`risen`) starts again (`notePageOpened`).
  inc pageGen
  notePageOpened()

proc sharedRect*(key: string; r: Rect; ms = 360): Rect =
  ## Where to draw the picture `key` -- a poster, a face -- this frame (0.99, a shared element):
  ## drawn with the same key on the page before and on this one, it moves from where it was there
  ## to `r` as the page opens, growing or shrinking on its way, and back as it closes. Where
  ## nothing of that key was on the page before (or with less movement asked for): `r`.
  ##
  ## .. code-block:: nim
  ##   # the list: each poster with its key
  ##   drawBitmapCover(sharedRect("poster:" & $film.id, cell), film.poster)
  ##   # the film's page: the same key, its place there
  ##   drawBitmapCover(sharedRect("poster:" & $film.id, rect(x, y, 140, 210)), film.poster)
  var s = sharedSpots.getOrDefault(key)
  result = r
  if s.frame > 0 and s.gen != pageGen and ui.now - s.at < 1000 and s.r != r and smoothScrolling:
    s.fromR = s.r
    s.t0 = max(1, ui.now)
  if s.t0 != 0:
    let d = ui.now - s.t0
    if d >= ms or d < 0: s.t0 = 0
    else:
      let k = 1.0 - pow(1.0 - d / ms, 3)        # (fast, then slowing)
      template mixed(a, b: int): int = a + int(round(float(b - a) * k))
      result = rect(mixed(s.fromR.x, r.x), mixed(s.fromR.y, r.y), mixed(s.fromR.w, r.w),
                    mixed(s.fromR.h, r.h))
      wakeIn(16)
  s.r = result
  s.gen = pageGen
  s.at = ui.now
  s.frame = ui.frameNo
  sharedSpots[key] = s
  if sharedSpots.len > 400:
    # (the spots not drawn for a while let go)
    var old: seq[string]
    for k, v in sharedSpots:
      if ui.now - v.at > 5000: old.add k
    for k in old: sharedSpots.del k

proc sharedMoving*(key: string): bool =
  ## The picture `key` is on its way from the page before (`sharedRect`).
  sharedSpots.getOrDefault(key).t0 != 0

proc initPages*(home: string): PageStack =
  ## A stack with its home page alone.
  PageStack(pages: @[home])

proc page*(p: PageStack): string =
  ## The page shown ("" when none).
  if p.pages.len > 0: p.pages[^1] else: ""

proc atHome*(p: PageStack): bool = p.pages.len <= 1
  ## Only the home page is open: Back has nowhere to go.

proc push*(p: var PageStack; name: string) =
  ## Opens page `name` over the one shown (it slides in from the right).
  p.pages.add name
  p.slide = 1
  p.t0 = ui.now
  ui.redraw = true
  pagesChanged()

proc pop*(p: var PageStack): bool {.discardable.} =
  ## Back to the page before (it slides in from the left); false at home.
  if p.pages.len <= 1: return false
  p.pages.setLen(p.pages.len - 1)
  p.slide = -1
  p.t0 = ui.now
  ui.redraw = true
  pagesChanged()
  true

proc goHome*(p: var PageStack) =
  ## Back to the home page, the others closed.
  if p.pages.len > 1:
    p.pages.setLen(1)
    p.slide = -1
    p.t0 = ui.now
    ui.redraw = true
    pagesChanged()

proc pageOffset*(p: var PageStack; width: int): int =
  ## (how far the page shown is from its place now, sliding in: 0 once it
  ## is there, or at once when the user asked for less movement)
  if p.slide == 0 or not smoothScrolling: return 0
  let d = ui.now - p.t0
  if d >= SlideMs:
    p.slide = 0
    return 0
  wakeIn(16)
  let t = 1.0 - d / SlideMs
  let left = t * t * t                      # (fast, then slowing)
  if p.slide > 0: int(width.float * left) else: -int(width.float * 0.3 * left)

proc pageSwipe*(p: var PageStack; area: Rect): int =
  ## (on a touch screen: a finger from the page's left edge drags it to the right; let go past a
  ## third of the way -- or flicked, a pixel a millisecond or faster, 0.95 -- it goes back a page,
  ## else it slides home. How far it is dragged now.)
  if p.atHome or not ui.touch:
    p.swiping = false
    return 0
  # (0.99.60: the pointer is the layout's, a right-to-left window's turned over already: from its right edge there. Turned
  # here too, a finger at the left edge dragged the page away to the right)
  let edge = ui.mx - area.x
  if not p.swiping and canInput() and ui.pressed and ui.popup == 0 and ui.dialogTop == 0 and
     mouseIn(area) and edge >= 0 and edge < dp(22):
    p.swiping = true
    p.swipeX0 = ui.mx
    p.swipeDx = 0
    p.springFrom = 0
    p.speed = 0
    p.lastX = ui.mx
    p.lastT = ui.now
    discard takeAnyPress()
  if p.swiping:
    if ui.mouseDown:
      p.swipeDx = max(0, ui.mx - p.swipeX0)
      if ui.mx != p.lastX and ui.now > p.lastT:
        # (the finger's speed toward going back, over the frames it moved in -- a screen draws
        # more often than a finger reports --, smoothed)
        let v = float(ui.mx - p.lastX) / float(ui.now - p.lastT)
        p.speed = p.speed * 0.3 + v * 0.7
        p.lastX = ui.mx
        p.lastT = ui.now
      elif ui.now - p.lastT > 80:
        p.speed = 0                   # (held still before letting go: no flick)
      wakeIn(16)
      return p.swipeDx
    p.swiping = false
    # (past a third of the way -- or flicked: going back fast, a pixel a millisecond, a little way
    # in, as a phone's own Back swipe takes it; 0.95)
    if p.swipeDx > area.w div 3 or (p.speed > 1.0 and p.swipeDx > dp(24)):
      p.pop()
      p.slide = 0                     # (it slid off with the finger already)
      return 0
    p.springFrom = p.swipeDx          # (short of it: home again)
    p.springT0 = ui.now
  if p.springFrom > 0:
    let d = ui.now - p.springT0
    if d >= 200 or not smoothScrolling:
      p.springFrom = 0
      return 0
    wakeIn(16)
    return int(float(p.springFrom) * pow(1 - d / 200, 3))
  0

proc pageBackKeys*(p: var PageStack) =
  ## (Back: the phone's button, Esc, Alt+Left -- one page back)
  if p.atHome: return
  if backPressed():
    cancelClose()
    p.pop()
  elif canInput() and not ui.keyUsed and ui.popup == 0 and ui.dialogTop == 0 and
       (keyHit(KeyEsc) or hotkeyPressed("Alt+Left")):
    ui.keyUsed = true
    p.pop()

template pageView*(p: var PageStack; height: int; body: untyped) =
  ## The page on top, drawn by `body` (`case p.page`) in `height` pixels
  ## (-1: the room left), sliding in when it changed; Back goes back a
  ## page. A page longer than that scrolls in a `scrollPanel` of its own.
  block:
    let pr = place(0, (if height < 0: fillH() else: height), fill = true)
    let swipe = pageSwipe(p, pr)
    let dx = pageOffset(p, pr.w) + swipe
    if swipe > 0:
      # (dragged back: a shadow at its edge over the page before, as it slides off)
      for k in 1 .. dp(8):
        vline(pr.x + swipe - k, pr.y, pr.h,
              withAlpha(color(0, 0, 0), max(2, 34 - 4 * k)))
    let up = glassBandAbove(pr)             # (right under the glass effect's bars: on up under them)
    pushClip(rect(pr.x, pr.y - up, pr.w, pr.h + up))
    beginClipped()                          # (sliding in, it never makes the window scroll)
    pushFrame(rect(pr.x + dx, pr.y, pr.w, pr.h))
    body
    discard popFrame()
    endClipped()
    popClip()
    pageBackKeys(p)

template pageView*(p: var PageStack; body: untyped) =
  ## The page on top in the room left (see the other `pageView`).
  pageView(p, -1, body)

proc pageHeader*(p: var PageStack; title: string) =
  ## The page's title, bold, with a Back button before it when there is a
  ## page to go back to.
  row:
    if not p.atHome:
      if button(tr("&Back"), inWay(pxBack)): p.pop()
    label title, bold = true

template listDetail*(showDetail: var bool; listW: int; list, detail: untyped) =
  ## A list beside the details of what is picked in it: side by side,
  ## the list `listW` wide, where the window has room (`sizeClass` medium
  ## or wide); on a phone the list alone, then the details over it while
  ## `showDetail` is true, with a Back (and the phone's Back) that brings
  ## the list back. (0.99.56) A foldable held as a book: the list on one page, the details on the other.
  if sizeClass() == scCompact:
    if showDetail:
      row:
        if button(tr("&Back"), inWay(pxBack)): showDetail = false
      detail
      if backPressed():
        cancelClose()
        showDetail = false
    else:
      list
  else:
    let cols = foldColumns(dp(listW))
    if cols.hinge > 0: beginRowPx([cols.first, cols.hinge, -1]) else: beginRowPx([cols.first, -1])
    col:
      list
    if cols.hinge > 0:
      col: discard
    col:
      detail
    endRow()
