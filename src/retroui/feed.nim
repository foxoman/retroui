## A feed (0.97): a long list whose rows are any controls -- posts with faces, text, photos and
## videos, messages, cards -- costing what is on the screen, not its length: only the rows in
## view run, and the screen after them (their pictures start loading before they come into view).
##
## .. code-block:: nim
##   import retroui, retroui/feed
##   var posts: seq[Post]
##   var news: Feed                          # (the feed's own state: one for each feed)
##   app "News", 400, 700:
##     for i in feed(posts.len, news):
##       post(posts[i])                      # (any controls; each row's height measured as drawn)
##     if news.refresh: fetchNewest()        # (pulled down on a touch screen)
##     if news.more: fetchOlder()            # (its end within a screen)
##     if news.tapped >= 0: open(posts[news.tapped])
##
## - Each row's height is measured when it is drawn and kept; rows not drawn yet count as `rowH`
##   until they are. The rows above what is in view are only room.
## - What is in view stays in its place when rows above it grow, shrink or come in -- fresh posts
##   put at the top (`inserted`), a picture above that loaded --, a flick going on as it was.
## - `scrollTo(news, row)` brings a row to the top; `news.first` .. `news.last` are the rows in view.
## - Pulled down on a touch screen past its top: `refresh` (once), a spinner held there while
##   `refreshing` is true. Its end within a screen: `more` (once, until `count` grows), a spinner
##   row at the end while `loading`.
## - No rows yet: placeholders shimmering while `loading`, `empty`'s words when there are none,
##   `error`'s with Try again (`retry`) when the fetch failed -- at the end too, past the rows.
## - A row is pressed and tapped as a whole where its own controls do not take the press: shaded
##   under the finger, `tapped` its index; held (a long press, a right click), `held`.
## - Not boxed in a frame: a feed is the page itself (`height` -1: down to the window's foot).
## - (0.99.34) Held at its end -- a chat, a log -- with `follow`: it starts at its last row and
##   stays there as rows come in at the end (gliding to them), while it was there; scrolled up, it
##   stays where it is and a pill at its foot says how many came (`newBelow`), a tap on it back at
##   the end (`toEnd`). Older rows asked for at its top (`older`) and put in with `inserted(0, n)`:
##   what is in view stays.
##
## .. code-block:: nim
##   var talk: Feed
##   talk.follow = true
##   for i in feed(messages.len, talk): bubble(messages[i])
##   if talk.older: fetchOlder()        # (then `inserted(talk, 0, n)`)
##
## Never `break` out of its loop: the rows after would have no room.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import core, gfx, widgets, extras, modern, nerdicons

template th: untyped = ui.theme

type
  Feed* = object
    ## A feed's state, kept by the app -- what it tells the feed, and what the feed answers each
    ## frame (`feed`).
    refreshing*: bool    ## (in) fresh content is being fetched: a spinner held at its top
    loading*: bool       ## (in) more rows are being fetched: a spinner at its end (none yet:
                         ## placeholders where they will be)
    error*: string       ## (in) why the last fetch failed: said, with Try again
    empty*: string       ## (in) what it says with no rows ("" -- "Nothing here yet")
    refresh*: bool       ## (out) pulled down to refresh, this frame
    more*: bool          ## (out) its end is within a screen: fetch more (once until rows come)
    retry*: bool         ## (out) Try again was pressed, this frame
    tapped*: int         ## (out) the row tapped this frame, -1 none
    held*: int           ## (out, 0.99.43) the row held this frame -- a finger still on it half a
                         ## second, a right click --, -1 none: its menu (Jamra's Copy and Share)
    first*, last*: int   ## (out) the rows in view
    follow*: bool        ## (in, 0.99.34) held at its end while it is there: a chat, a log
    atEnd*: bool         ## (out, 0.99.34) its end in view
    newBelow*: int       ## (out, 0.99.34) `follow`: the rows that came at the end since it was there
    older*: bool         ## (out, 0.99.34) its top within a screen: fetch older rows (once until
                         ## rows come), put in with `inserted(0, n)`
    seenCount: int       # (the count when its end was last in view)
    askedOlder: int      # (the count `older` was last said for, + 1)
    started: bool        # (drawn once: `follow` starts at the end)
    endH: int            # (the content's height when last drawn)
    lastSy: int          # (how far it was scrolled as the last frame started)
    heights: seq[int32]  # (each row's, as last drawn; 0 not yet)
    anchor: int          # (a row in view, and how far down the content its top was)
    anchorY: int
    anchored: bool
    asked: int           # (the count `more` was last said for, + 1)
    goal: int            # (`scrollTo`'s row, + 1)
    settle: int          # (frames left to hold it there as rows round it are measured)
    nudge: int           # (`scrollBy`'s pixels)

proc scrollTo*(f: var Feed; row: int) =
  ## Row `row` brought to the feed's top from the next frame: gliding when it is near, at once when
  ## it is far.
  f.goal = max(0, row) + 1
  f.settle = 0

proc toEnd*(f: var Feed) =
  ## (0.99.34) Its last row brought into view from the next frame, and held there while rows come
  ## (`follow`).
  f.atEnd = true
  f.started = false
  f.goal = 0

proc scrollBy*(f: var Feed; px: int) =
  ## The feed scrolled `px` pixels on (less than 0: back), at once, as it is drawn next.
  f.nudge += px

proc inserted*(f: var Feed; at, n: int) =
  ## `n` rows were put in before row `at` (fresh posts at the top: 0): what is in view stays where
  ## it is on the screen.
  if n <= 0: return
  let a = clamp(at, 0, f.heights.len)
  for i in 0 ..< n: f.heights.insert(0'i32, a)
  if f.anchored and at <= f.anchor: f.anchor += n

proc removed*(f: var Feed; at, n: int) =
  ## `n` rows from row `at` were taken out: what is in view stays where it is.
  if n <= 0 or at >= f.heights.len: return
  let b = min(f.heights.len, at + n)
  var gone = 0
  for i in at ..< b: gone += int(f.heights[i])
  for _ in at ..< b: f.heights.delete(at)
  if f.anchored:
    if f.anchor >= b: f.anchor -= b - at
    elif f.anchor >= at:
      f.anchor = at
      f.anchorY -= gone

proc heightOf(f: Feed; i, est: int): int {.inline.} =
  if i < f.heights.len and f.heights[i] > 0: int(f.heights[i]) else: est

proc above(f: Feed; row, est: int): int =
  ## (how far down the content row `row`'s top is)
  for i in 0 ..< row: result += f.heightOf(i, est)

proc feedState(f: var Feed; whole: bool) =
  ## (no rows, or past the last: the placeholders, the words for empty, the error)
  if f.error.len > 0:
    if whole: space(dp(48))
    let lines = wrapLines(tr(f.error), max(dp(80), available() - dp(16)))
    for l in lines:
      let r = place(0, FontH, fill = true)
      text(r.x + (r.w - textWidth(l)) div 2, r.y, l, secondaryText())
    space()
    let w = buttonWidth(tr("Try again")) + dp(24)
    row:
      space((available() - w) div 2)
      if button("Try again"): f.retry = true
    if whole and f.retry: f.refresh = true
    space(dp(16))
  elif f.loading:
    if whole:
      skeletonRows(max(3, remainingH() div max(1, dp(72))), 2, true)
    else:
      let d = FontH + dp(6)
      let r = place(0, d + dp(24), fill = true)
      drawSpinner(r.x + r.w div 2, r.y + r.h div 2, d)
  elif whole:
    emptyState(nfInbox, if f.empty.len > 0: f.empty else: "Nothing here yet", h = max(dp(120), remainingH() - dp(8)))

proc newPill(f: var Feed; view: Rect; key: string) =
  ## (0.99.34: `follow` scrolled up and rows came at the end: "N new" at its foot, over it; a tap
  ## back at the end)
  let s = nfArrowDown & "  " & $f.newBelow & " " & tr("new")
  let h = FontH + dp(12)
  let w = textWidth(s) + dp(28)
  let r = rect(view.x + (view.w - w) div 2, view.y + view.h - h - dp(12), w, h)
  let id = makeId(fnv("feed-new:" & key))
  ui.overlayOwner = true
  let hit = interact(id, r)
  ui.overlayOwner = false
  if canInput() and ui.overlayNow.w == 0:
    ui.overlayNow = r
    ui.overlayLayerNow = layer()
  pushLayer(LayerDialog)
  roundRect(rect(r.x + 1, r.y + 2, r.w, r.h), float(h) / 2, withAlpha(th.shadow, 90))
  roundRect(r, float(h) / 2, if hit.down: mixColor(th.select, th.text, 0.3)
                             elif hit.showsHover: mixColor(th.select, th.window, 0.15) else: th.select)
  text(r.x + (w - textWidth(s)) div 2, r.y + (h - FontH) div 2, s, th.selectText)
  popLayer()
  if accessOn: accessNode(arButton, $f.newBelow & " " & tr("new"), id = id, r = r)
  if hit.clicked: toEnd(f)

iterator feed*(count: int; f: var Feed; key = ""; height = -1; rowH = 96): int =
  ## The rows `0 ..< count` to draw in the loop's body -- those in view and the screen after them
  ## --, in a page that scrolls (`height` -1: down to the window's foot; `key` tells several apart).
  ## `rowH`: a row's height until it is drawn (design pixels). `f`: the feed's state.
  f.tapped = -1
  f.held = -1
  f.refresh = false
  f.more = false
  f.retry = false
  f.older = false
  let nudged = f.nudge != 0
  beginPanel(height, (if key.len == 0: "feed:" else: "feed:" & key), plain = true, scrollBy = f.nudge)
  f.nudge = 0
  # (0.99.34: held at its end while it was there and nobody scrolled it back -- a wheel, a finger,
  # `scrollBy`, `scrollTo` let it go)
  let sy0 = panelScrollY()
  let holdEnd = f.follow and f.goal == 0 and not nudged and
                (not f.started or (f.atEnd and sy0 >= f.lastSy))
  f.lastSy = sy0
  if pullRefresh(f.refreshing): f.refresh = true
  if count <= 0:
    f.first = 0
    f.last = -1
    f.heights.setLen(0)
    f.anchored = false
    f.atEnd = true
    f.newBelow = 0
    f.seenCount = 0
    feedState(f, whole = true)
  else:
    if f.heights.len != count: f.heights.setLen(count)
    let est = dp(rowH)
    let clip = clipRect()
    let top0 = layoutY()
    var jumped = false
    if f.goal > 0:
      # (near: a glide to it; far: there at once -- rows not drawn yet are guesses, and a glide over
      # thousands of them would only blur)
      let row = min(f.goal - 1, count - 1)
      let target = f.above(row, est)
      if f.settle > 0:
        # (there already: held there while the rows round it are measured -- the one above it,
        # partly in view, was a guess)
        dec f.settle
        if target != panelScrollY():
          panelScrollTo(target)
          jumped = true
        if f.settle == 0: f.goal = 0
      elif abs(target - panelScrollY()) <= 2 * clip.h:
        revealInPanel(rect(clip.x, top0 + target, 1, 1))
        f.goal = 0
      else:
        panelScrollTo(target)
        jumped = true
        f.settle = 3
    # (the rows above the view: room only)
    var y = top0
    var i = 0
    while i < count:
      let h = f.heightOf(i, est)
      if y + h > clip.y: break
      y += h
      inc i
    skipDown(y - top0)
    let viewTop = top0 + panelScrollY()   # (where its content starts: the clip runs a little above)
    f.first = -1
    f.last = i - 1
    let seen = clip.y + clip.h
    let ahead = seen + clip.h       # (and the screen after it: run, not seen)
    while i < count and layoutY() < ahead:
      let y0 = layoutY()
      let mark = cmdMark()
      withId(i): yield i
      var got = layoutY() - y0
      if fingers() and got > 0 and got < dp(TouchTarget):
        skipDown(dp(TouchTarget) - got)       # (a row a finger taps: never less than 44 points)
        got = dp(TouchTarget)
      if got > 0: f.heights[i] = int32(got)
      if y0 < seen:
        f.last = i
        if f.first < 0 and y0 + got > viewTop: f.first = i
        # (the row as a whole: pressed and tapped where its own controls did not take the press)
        let rr = rect(clip.x, y0, clip.w, got)
        let hit = interact(makeId(fnv("feed-row") xor uint32(i)), rr, focusable = false, backdrop = true)
        if hit.down:
          let a = cmdMark()
          fill(rr, withAlpha(th.text, if lumaOfColor(th.window) < 128: 28 else: 18))
          reorderSpans([(mark, a), (a, cmdMark())], [1, 0])
        if hit.clicked: f.tapped = i
        if hit.held: f.held = i
      inc i
    if f.first < 0: f.first = max(0, f.last)
    var rest = 0
    let reachedEnd = i >= count
    while i < count:
      rest += f.heightOf(i, est)
      inc i
    skipDown(rest)
    if reachedEnd:
      feedState(f, whole = false)
      if not f.loading and f.error.len == 0 and f.asked != count + 1:
        f.more = true
        f.asked = count + 1
    # (0.99.34: held at its end -- the content's height now known for the rows round it --: a glide
    # to a row that came, at once when far or at the start)
    let contentH = layoutY() - top0
    let endY = max(0, contentH - clip.h)
    if holdEnd:
      # (past its end: the panel stops at its last pixel, its padding and what floats over it
      # counted)
      if panelScrollY() < endY or contentH != f.endH:
        revealInPanel(rect(clip.x, top0 + contentH + clip.h, 1, 1),
                      glide = f.started and abs(endY - panelScrollY()) <= clip.h)
      f.atEnd = true
      f.anchored = false
    else:
      f.atEnd = panelScrollY() >= endY - 2
    f.started = true
    f.endH = contentH
    if f.atEnd: f.seenCount = count
    f.newBelow = if f.follow: max(0, count - f.seenCount) else: 0
    # (what was in view stays in its place: the rows above it measured anew, or put in)
    var moved = jumped or holdEnd
    if moved:
      f.anchored = false            # (what this frame showed is not where it will be)
    else:
      if f.anchored and f.anchor < count:
        let now = f.above(f.anchor, est)
        if now != f.anchorY:
          panelScrollBy(now - f.anchorY)
          moved = true
      f.anchor = f.first
      f.anchorY = f.above(f.first, est)
      f.anchored = true
    # (0.99.34: its top within a screen -- not a frame moved under it --: older rows asked for)
    if f.follow and not moved and panelScrollY() < clip.h and f.first <= 0 and not f.loading and
       f.askedOlder != count + 1:
      f.older = true
      f.askedOlder = count + 1
  let view = clipRect()
  endPanel()
  if f.follow and f.newBelow > 0 and not f.atEnd: newPill(f, view, key)
