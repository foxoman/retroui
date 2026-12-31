## A browser's parts, an editor's too (0.99.32): a sidebar that folds away, takes the width it is
## dragged to and swipes between its pages; a list of rows dragged into another order, in
## sections and folders; a command palette -- one field, what it finds from everything the app
## gives it ranked together --; a window over the page that peeks at something, made whole or
## dismissed. Two panes with a bar dragged between them are `split` and `vsplit`
## (retroui/business). Each drawn in every look, light and dark; each a node a screen reader
## reads, and a name `RETRO_SCRIPT` finds it by; nothing made in a frame at rest.
##
## .. code-block:: nim
##   import retroui
##   var open = true
##   var w = 240
##   var tabs = @[SortRow(title: "Today", section: true), SortRow(title: "Nim", glyph: nfGlobe)]
##   var sel = 1
##   app "Browser", 900, 600:
##     row([0, -1]):
##       sidebar(open, w):
##         discard sortableList(tabs, sel)
##       label "The page"
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, algorithm, sequtils]
import uirelays/input
import gfx, core, widgets, nerdicons, dashboard, motion
from pixelicons import inWay

proc dark(): bool {.inline.} = lumaOfColor(ui.theme.window) < 128

proc paneFace(): Color =
  ## (a side pane's face: 3.1's the window's own; the newer looks' the window a little darker --
  ## lighter on a dark one)
  if not glassLook(): ui.theme.face
  else: mixColor(ui.theme.window, ui.theme.text, if dark(): 0.07 else: 0.04)

proc rowChosenFace(r: Rect) =
  ## (the chosen row: 3.1's highlight; Harmony's a soft capsule of its color; Glass's and
  ## Gloss's the accent faint)
  if not glassLook(): fill(r, ui.theme.select)
  elif lumenLook(): lumenRow(rect(r.x - dp(4), r.y - dp(2), r.w + dp(8), r.h + dp(4)), chosen = true)
  elif flatLook(): roundRect(r, float(dp(10)), withAlpha(flatChosen(), if dark(): 60 else: 36))
  else: roundRect(r, float(dp(8)), withAlpha(accentColor(), if dark(): 70 else: 46))

proc rowInk(chosen: bool): Color =
  if not glassLook() and chosen: ui.theme.selectText
  elif flatLook() and chosen and not lumenLook(): flatChosen()
  else: ui.theme.text

# ---- a sidebar -------------------------------------------------------------------------------------

type SideOpen = object
  id: Id
  r: Rect
  access: bool

var sides: seq[SideOpen]
var sideLast: Rect

proc sidebarRect*(): Rect = sideLast
  ## (0.99.32) Where the `sidebar` drawn last is (as it folds away: narrower, to 0) -- what is
  ## beside it starts at its right.

proc beginSidebar*(open: var bool; width: var int; key = "sidebar"; minW = 160; maxW = 480): bool =
  ## Starts a sidebar (see `sidebar`): false while it is folded away (its content is not drawn).
  ## `width`, design pixels, is what dragging its edge makes it, `minW` .. `maxW`.
  let id = idOfLabel("sidebar:", key)
  width = clamp(width, minW, maxW)
  let shownW = int(animatedAt(id, if open: float(dp(width)) else: 0.0, 220) + 0.5)
  let r = place(shownW, max(dp(60), fillH()))
  sideLast = rect(r.x, r.y, shownW, r.h)
  if shownW <= 0: return false
  fill(r, paneFace())
  # (its edge: 3.1's raised line, the newer looks' hairline -- dragged, the width)
  let edge = rect(r.x + r.w - (if fingers(): dp(10) else: dp(5)), r.y, if fingers(): dp(10) else: dp(5), r.h)
  if not glassLook():
    vline(r.x + r.w - 2, r.y, r.h, ui.theme.shadow)
    vline(r.x + r.w - 1, r.y, r.h, ui.theme.frame)
  else: vline(r.x + r.w - 1, r.y, r.h, withAlpha(ui.theme.text, if dark(): 40 else: 26))
  if canInput() and open:
    if mouseIn(edge): ui.cursor = curSizeWE
    if takePressIn(edge):
      ui.active = id + 1
      ui.dragsActive = true
    if ui.active == id + 1:
      ui.cursor = curSizeWE
      if ui.mouseDown: width = clamp(int(float(ui.mx - r.x) / max(0.1, ui.k)), minW, maxW)
      else: ui.active = 0
  let access = accessOn
  if access: accessBegin(arPane, key, r, id)
  sides.add SideOpen(id: id, r: r, access: access)
  pushClip(r)
  pushFrame(rect(r.x + dp(8), r.y + dp(8), dp(width) - dp(16), r.h - dp(16)))
  true

proc endSidebar*() =
  ## Ends a `beginSidebar` that gave true.
  if sides.len == 0: return
  let s = sides.pop()
  discard popFrame()
  popClip()
  if s.access: accessEnd()

template sidebar*(open: var bool; width: var int; body: untyped) =
  ## (0.99.32) A pane at the side of a row -- a browser's tabs, an editor's files --, `width`
  ## design pixels wide (dragging its edge changes it), folding away and back as `open` changes.
  ## Put it first in a `row([0, -1])`, the page after it. `sidebarSwipe` in it: pages swiped
  ## between. A screen reader reads it as a pane.
  if beginSidebar(open, width):
    body
    endSidebar()

proc sidebarSwipe*(page: var int; count: int; key = "sidebar"): bool {.discardable.} =
  ## (0.99.32) In a `sidebar`, its pages -- a browser's spaces --: a finger's or the pointer's
  ## sideways swipe across it goes to the next or the one before, dots at its foot say which;
  ## true when `page` changed. Left and Right with Ctrl too.
  if sides.len == 0 or count <= 1: return
  let r = sides[^1].r
  let id = idOfLabel("sidebarswipe:", key)
  var st = state(id)
  if canInput() and ui.pressed and mouseIn(r) and st.aux == 0:
    st.aux = 1
    st.anchor = ui.mx
  if st.aux == 1 and not ui.mouseDown:
    st.aux = 0
    let dx = ui.mx - st.anchor
    if abs(dx) > dp(60):
      let was = page
      page = clamp(page + (if dx < 0: 1 else: -1), 0, count - 1)      # (the layout's own way, right to left too: 0.99.60)
      result = page != was
  state(id) = st
  if canInput() and CtrlPressed in ui.mods and not ui.keyUsed:
    if keyHit(if ui.rtl: KeyRight else: KeyLeft) and page > 0:
      dec page
      result = true
    elif keyHit(if ui.rtl: KeyLeft else: KeyRight) and page < count - 1:
      inc page
      result = true
  # (the dots)
  let d = dp(6)
  let gap = dp(6)
  let w = count * d + (count - 1) * gap
  var x = r.x + (r.w - w) div 2
  let y = r.y + r.h - dp(14)
  for i in 0 ..< count:
    let c = if i == page: (if glassLook(): accentColor() else: ui.theme.text)
            else: withAlpha(ui.theme.text, 70)
    if glassLook(): disc(float(x + d div 2), float(y + d div 2), float(d) / 2, c)
    else: fill(rect(x, y, d, d), c)
    x += d + gap
  if result: ui.redraw = true

# ---- a list dragged into another order, in sections and folders ----------------------------------

type
  SortRow* = object
    ## A row of a `sortableList`.
    title*: string
    detail*: string      ## small, at its end
    glyph*: string       ## an icon font's, before it
    section*: bool       ## a section's header: its rows under it until the next one
    folder*: bool        ## a folder: the rows after it one `depth` deeper are in it
    open*: bool          ## ... shown open
    depth*: int          ## how deep in folders (0: none)
    key*: string         ## its own id (rows of the same title)
  SortEvent* = object
    ## What happened to a `sortableList` this frame (-1: nothing).
    clicked*: int        ## a row clicked or tapped (it is `sel` now)
    toggled*: int        ## a folder opened or closed
    closed*: int         ## a row's close button (`closable`): the app takes it away
    moved*: int          ## a row dragged elsewhere: where it is now (it and its folder's rows)

var sortVisible: seq[int]     # (the rows shown this frame: indexes, kept)
var sortMoving: seq[SortRow]  # (the rows a drag moves, kept)

proc hiddenRow(rows: openArray[SortRow]; i: int): bool =
  ## (in a folder that is closed)
  var d = rows[i].depth
  for k in countdown(i - 1, 0):
    if rows[k].section: return false
    if rows[k].folder and rows[k].depth < d:
      if not rows[k].open: return true
      d = rows[k].depth
  false

proc blockEnd(rows: openArray[SortRow]; i: int): int =
  ## (the row after `i` and what is in it -- a folder's rows, a section's)
  result = i + 1
  if rows[i].section:
    while result < rows.len and not rows[result].section: inc result
  elif rows[i].folder:
    while result < rows.len and not rows[result].section and rows[result].depth > rows[i].depth: inc result

proc moveBlock(rows: var seq[SortRow]; sel: var int; i, at: int): int =
  ## (row `i` and what is in it put before row `at` -- in the folder it goes under, or as deep as
  ## the row before it --, `sel` following; where it is now, -1 when it did not move)
  let e = blockEnd(rows, i)
  var to = at
  if not (to < i or to > e): return -1
  let before = to - 1
  let depth = if before < 0 or rows[before].section: 0
              elif rows[before].folder and rows[before].open: rows[before].depth + 1
              else: rows[before].depth
  let shift = depth - rows[i].depth
  sortMoving.setLen(0)
  for m in i ..< e:
    var row = rows[m]
    row.depth = max(0, row.depth + shift)
    sortMoving.add row
  let wasSel = sel
  rows.delete(i .. e - 1)
  if to > i: to -= e - i
  rows.insert(sortMoving, to)
  if wasSel >= i and wasSel < e: sel = to + wasSel - i
  elif wasSel >= e and wasSel < to + (e - i): sel = wasSel - (e - i)
  elif wasSel >= to and wasSel < i: sel = wasSel + (e - i)
  to

proc sortableList*(rows: var seq[SortRow]; sel: var int; closable = false; key = "sortable"): SortEvent =
  ## (0.99.32) Rows in sections and folders, as a browser's tabs and an editor's files: a click
  ## or a tap chooses one (`sel`); a folder's chevron opens and closes it; a row dragged up or
  ## down goes there -- a folder with what is in it, into a folder when let go under an open one
  ## --; `closable`: a close button on the row under the pointer (and the chosen one). Up and
  ## Down move the choice with the focus; 0.99.33: Alt+Up and Alt+Down move the chosen row (and
  ## what is in it) a place, a screen reader told where. What happened: `SortEvent`.
  result = SortEvent(clicked: -1, toggled: -1, closed: -1, moved: -1)
  let id = idOfLabel("sortable:", key)
  let rowH = if fingers(): dp(40) else: max(ItemH, dp(26))
  let secH = lineHeight(style(bold = true, size = smallText(0.8))) + dp(10)
  sortVisible.setLen(0)
  for i in 0 ..< rows.len:
    if not hiddenRow(rows, i): sortVisible.add i
  var total = 0
  for i in sortVisible: total += (if rows[i].section: secH else: rowH)
  let r = place(0, max(rowH, total), fill = true)
  let hit = interact(id, r, drags = true)
  var st = state(id)                 # (aux: the row pressed + 1; scrollY: dragged by; anchor: pressed at)
  if hit.focused and canInput() and sortVisible.len > 0:
    var at = max(0, sortVisible.find(sel))
    if AltPressed in ui.mods and (ui.key == KeyUp or ui.key == KeyDown) and sel in 0 ..< rows.len and
       not rows[sel].section:
      # (0.99.33: the chosen row moved a place by the keys -- before the shown row above it, or
      # after the one below with what is in it)
      let up = keyHit(KeyUp)
      if not up: discard keyHit(KeyDown)
      var to = -1
      if up and at > 0: to = sortVisible[at - 1]
      elif not up:
        let e = blockEnd(rows, sel)
        for k in at + 1 ..< sortVisible.len:
          if sortVisible[k] >= e:
            to = blockEnd(rows, sortVisible[k])
            break
      if to >= 0:
        let now = moveBlock(rows, sel, sel, to)
        if now >= 0:
          result.moved = now
          ui.redraw = true
          if accessOn: accessAnnounce(rows[sel].title & ", " & $(sel + 1) & " / " & $rows.len)
    elif keyHit(KeyUp):
      at = max(0, at - 1)
      while at > 0 and rows[sortVisible[at]].section: dec at
      sel = sortVisible[at]
      result.clicked = sel
    elif keyHit(KeyDown):
      at = min(sortVisible.high, at + 1)
      while at < sortVisible.high and rows[sortVisible[at]].section: inc at
      sel = sortVisible[at]
      result.clicked = sel
  # (where each shown row is)
  var y = r.y
  var pressedRow = -1
  var dropAt = -1                    # (the shown row the dragged one goes before; sortVisible.len: at the end)
  let dragging = st.aux > 0 and ui.active == id and abs(st.scrollY) > dp(6)
  for k, i in sortVisible:
    let h = if rows[i].section: secH else: rowH
    let rr = rect(r.x, y, r.w, h)
    if hit.down and st.aux == 0 and ui.pressed and rr.contains(point(ui.mx, ui.my)): pressedRow = i
    if dragging and dropAt < 0 and ui.my < rr.y + rr.h div 2: dropAt = k
    y += h
  if dragging and dropAt < 0: dropAt = sortVisible.len
  if pressedRow >= 0:
    st.aux = pressedRow + 1
    st.anchor = ui.my
    st.scrollY = 0
  if st.aux > 0 and ui.active == id and ui.mouseDown: st.scrollY = ui.my - st.anchor
  # (let go: a click, or the rows moved)
  if st.aux > 0 and not ui.mouseDown:
    let i = st.aux - 1
    if i < rows.len:
      if abs(st.scrollY) <= dp(6):
        if hit.clicked:
          if rows[i].folder and ui.mx < r.x + dp(28) + rows[i].depth * dp(16):
            rows[i].open = not rows[i].open
            result.toggled = i
          elif closable and not rows[i].section and ui.mx > r.x + r.w - dp(28):
            result.closed = i
          elif not rows[i].section:
            sel = i
            result.clicked = i
      else:
        # (dropped: before the shown row it was let go over)
        var k = 0
        var y2 = r.y
        while k < sortVisible.len:
          let h = if rows[sortVisible[k]].section: secH else: rowH
          if ui.my < y2 + h div 2: break
          y2 += h
          inc k
        let now = moveBlock(rows, sel, i, if k < sortVisible.len: sortVisible[k] else: rows.len)
        if now >= 0:
          result.moved = now
          ui.redraw = true
    st.aux = 0
    st.scrollY = 0
  state(id) = st
  # (drawn: the sections' headers, the rows -- the one dragged following the pointer)
  y = r.y
  let st0 = style(bold = true, size = smallText(0.8))
  # (0.99.46: quieter words that read on 3.1's gray panel; on the chosen row, that row's own ink)
  let quiet = if glassLook(): secondaryText() else: readsOn(secondaryText(), ui.theme.face)
  var dragY = -1
  for k, i in sortVisible:
    let row = rows[i]
    let h = if row.section: secH else: rowH
    let rr = rect(r.x, y, r.w, h)
    if dragging and k == dropAt:
      hline(r.x + dp(4), y - 1, r.w - dp(8), if glassLook(): accentColor() else: ui.theme.select)
    if dragging and st.aux - 1 == i:
      dragY = y
      y += h
      continue
    if row.section:
      drawLabel(r.x + dp(6), y + h - lineHeight(st0) - dp(3), row.title, quiet, st0)
    else:
      let chosen = i == sel
      let face = rect(rr.x, rr.y + 1, rr.w, rr.h - 2)
      if chosen: rowChosenFace(face)
      elif mouseIn(rr) and canInput(): roundRect(face, if glassLook(): float(dp(8)) else: 0.0, hoverColor())
      var x = r.x + dp(6) + row.depth * dp(16)
      let ink = rowInk(chosen)
      let soft = if chosen: ink else: quiet
      let mid = y + (h - FontH) div 2
      if row.folder:
        text(x, mid, if row.open: nfChevronDown else: inWay(nfChevronRight), soft)
        x += dp(18)
      if row.glyph.len > 0 or row.folder:
        text(x, mid, if row.glyph.len > 0: row.glyph elif row.open: nfFolderOpen else: nfFolder, ink)
        x += dp(22)
      var room = r.x + r.w - x - dp(6)
      if closable and (chosen or mouseIn(rr)):
        text(r.x + r.w - dp(22), mid, nfTimes, soft)
        room -= dp(24)
      if row.detail.len > 0:
        let dw = textWidth(row.detail)
        text(r.x + r.w - dp(6) - (if closable and (chosen or mouseIn(rr)): dp(24) else: 0) - dw, mid,
             row.detail, soft)
        room -= dw + dp(8)
      text(x, mid, ellipsizeKept(row.title, max(dp(10), room))[], ink, chosen and not glassLook())
    if accessOn:
      accessNode(if row.section: arHeading else: arListItem, row.title, row.detail,
                 id = accessSubId(id, i), r = rr,
                 states = (if i == sel: {asSelected} else: {}) +
                          (if row.folder: (if row.open: {asExpandable, asExpanded} else: {asExpandable}) else: {}))
    y += h
  if dragging and dragY >= 0 and st.aux - 1 < rows.len:
    # (the dragged row over the others, where the pointer has it)
    let row = rows[st.aux - 1]
    let dr = rect(r.x, dragY + st.scrollY, r.w, rowH)
    cardFace(dr, float(dp(8)), elevation = 2)
    text(r.x + dp(10) + row.depth * dp(16), dr.y + (rowH - FontH) div 2, row.title, ui.theme.text)
    wakeIn(16)
  if hit.focused: focusDots(inset(r, 1))
  ui.lastId = id
  ui.lastRect = r

# ---- a command palette ------------------------------------------------------------------------------

type PaletteItem* = object
  ## What a `commandPalette` can find: a tab, a page of the history, a command, a bookmark.
  title*: string
  detail*: string        ## small under it: an address, a shortcut
  glyph*: string         ## an icon font's, before it
  kind*: string          ## what it is, at its end ("Tab", "History", "Command")
  weight*: float         ## how far up it goes before what is typed (recent, often: higher)

var
  palShown: seq[tuple[score: float; i: int]]   # (found: kept, sorted)
  palFor = "\0"                                 # (... for this query)
  palVersion = 0                                # (... and these items)
  palCount = -1                                 # (... of this many items)
  palSel = 0
  palWas = false

proc fuzzyScore(q, s: string): float =
  ## (how well `q` is found in `s`: its letters in order, more for each at a word's start, for
  ## letters following one another, for an exact start; -1 not found)
  if q.len == 0: return 0
  var qi = 0
  var prev = -2
  result = 0
  for si in 0 ..< s.len:
    if qi >= q.len: break
    if toLowerAscii(s[si]) == toLowerAscii(q[qi]):
      var add = 1.0
      if si == 0 or s[si - 1] in {' ', '/', '.', '-', '_', ':'}: add += 2
      if prev == si - 1: add += 1.5
      result += add
      prev = si
      inc qi
  if qi < q.len: return -1
  if toLowerAscii(s[0]) == toLowerAscii(q[0]): result += 2    # (it starts so)
  result -= float(s.len) * 0.01

proc drawBusyLine(r: Rect) =
  ## (0.99.33: a thin light crossing `r`, over and over -- more may come)
  let c = if glassLook(): accentColor() else: ui.theme.select
  let at = if smoothScrolling: float(ui.now mod 1100) / 1100 else: 0.35
  let w = max(r.h, r.w div 4)
  pushClip(r)
  fill(rect(r.x - w + int(float(r.w + w) * at), r.y, w, r.h), c)
  popClip()
  if smoothScrolling: wakeInShown(r, 16, "a palette finding more")

proc commandPalette*(open: var bool; query: var string; items: openArray[PaletteItem];
                     placeholder = "Search, or type an address"; rows = 8; busy = false;
                     version = 0): int =
  ## (0.99.32) A palette over the window while `open`: one field, and under it what it finds of
  ## `items` -- tabs, history, commands, all together --, ranked by how well each matches what
  ## is typed (its letters in order, at its words' starts first) and by its `weight`. Up and
  ## Down move the choice, Enter or a click takes it: its index in `items` (and it closes);
  ## Enter with nothing found: -2, what is typed is the app's (an address to open). Esc, a
  ## click beside it: closed, -1. What it finds is worked out as the text changes, not each frame.
  ## (0.99.33) Results that come later -- a search, a history read off the frame -- are added to
  ## `items` as they come: ranked again as their number (or `version`) changes, the chosen one
  ## kept chosen; `busy`: a bar under the field while more may come.
  result = -1
  if not open:
    palWas = false
    return
  if not palWas:
    palWas = true
    palSel = 0
    palFor = "\0"
  if query != palFor or items.len != palCount or version != palVersion:
    # (0.99.33: more found while the text stays -- the chosen one kept, not the first again)
    let keep = if query == palFor and palSel < palShown.len: palShown[palSel].i else: -1
    palFor = query
    palCount = items.len
    palVersion = version
    palShown.setLen(0)
    for i, it in items:
      let s = fuzzyScore(query, it.title)
      let d = if s < 0 and it.detail.len > 0: fuzzyScore(query, it.detail) * 0.6 else: -1.0
      let best = max(s, d)
      if best >= 0 or query.len == 0: palShown.add (max(0.0, best) + it.weight, i)
    palShown.sort(proc (a, b: tuple[score: float; i: int]): int = cmp(b.score, a.score))
    palSel = 0
    for k, (_, i) in palShown:
      if i == keep:
        palSel = k
        break
  let id = idOfLabel("commandpalette:", "")
  let was = ui.curDialog
  ui.curDialog = id
  ui.dialogTopNow = id
  pushLayer(LayerDialog)
  let rowH = if fingers(): dp(48) else: dp(38)
  let n = min(rows, palShown.len)
  let w = min(dp(620), ui.w - 2 * dp(16))
  let fieldH = (if fingers(): dp(44) else: EditH) + dp(16)
  let h = fieldH + n * rowH + (if n > 0: dp(8) else: 0)
  let r = rect((ui.w - w) div 2, max(dp(48), ui.h div 7), w, h)
  fill(rect(0, 0, ui.w, ui.h), withAlpha(color(0, 0, 0), if glassLook(): 60 else: 40))
  notePlaced(r)
  cardFace(r, if glassLook(): float(dp(14)) else: 0.0, elevation = 2)
  if accessOn: accessBegin(arDialog, placeholder, r, id, {asModal})
  pushFrame(rect(r.x + dp(8), r.y + dp(8), r.w - dp(16), 0))
  discard edit(query, hint = placeholder)
  if ui.focus != ui.lastId and ui.lastId != 0: ui.focus = ui.lastId   # (the field keeps the keys)
  discard popFrame()
  if busy: drawBusyLine(rect(r.x + dp(12), r.y + fieldH - dp(5), r.w - dp(24), dp(3)))
  if canInput():
    ui.takesEnter = true   # (Enter takes the chosen row, not a dialog's default button: #9)
    if keyHit(KeyEsc) or backPressed(): open = false
    elif keyHit(KeyDown): palSel = min(max(0, n - 1), palSel + 1)
    elif keyHit(KeyUp): palSel = max(0, palSel - 1)
    elif keyHit(KeyEnter):
      result = if n > 0: palShown[palSel].i else: -2
      open = false
    elif ui.pressed and not mouseIn(r) and takeAnyPress(): open = false
  var y = r.y + fieldH
  for k in 0 ..< n:
    let it = items[palShown[k].i]
    let rr = rect(r.x + dp(6), y, r.w - dp(12), rowH)
    let hit = interact(accessSubId(id, k), rr, focusable = false)
    if hit.hover and canInput() and ui.mouseMoved: palSel = k
    if hit.clicked:
      result = palShown[k].i
      open = false
    if k == palSel: rowChosenFace(rr)
    let ink = rowInk(k == palSel)
    var x = rr.x + dp(8)
    if it.glyph.len > 0:
      text(x, rr.y + (rowH - FontH) div 2, it.glyph, ink)
      x += dp(26)
    let kw = if it.kind.len > 0: labelWidth(it.kind, style(size = smallText(0.8))) + dp(10) else: 0
    let room = rr.x + rr.w - x - kw - dp(6)
    if it.detail.len > 0:
      text(x, rr.y + dp(3), ellipsizeKept(it.title, room)[], ink)
      text(x, rr.y + dp(3) + FontH, ellipsizeKept(it.detail, room, style(size = smallText(0.8)))[],
           secondaryText(), style(size = smallText(0.8)))
    else: text(x, rr.y + (rowH - FontH) div 2, ellipsizeKept(it.title, room)[], ink)
    if kw > 0:
      drawLabel(rr.x + rr.w - kw, rr.y + (rowH - lineHeight(style(size = smallText(0.8)))) div 2, it.kind,
                secondaryText(), style(size = smallText(0.8)))
    if accessOn: accessNode(arListItem, it.title, it.detail, id = accessSubId(id, k), r = rr,
                            states = (if k == palSel: {asSelected} else: {}))
    y += rowH
  if accessOn: accessEnd()
  popLayer()
  ui.curDialog = was
  if not open: ui.redraw = true

# ---- a window peeking at something ------------------------------------------------------------------

type PeekOpen = object
  id: Id
  was: Id
  access: bool

var peeks: seq[PeekOpen]

proc endPeekImpl()

proc beginPeek*(open: var bool; expanded: var bool; title: string; key = "peek"): bool =
  ## Starts a peek window (see `peekWindow`): true while it is `open`.
  if not open: return false
  let id = idOfLabel("peek:", title, key)
  let p = presenceAt(id, true, 180, enter = true)
  let was = ui.curDialog
  ui.curDialog = id
  ui.dialogTopNow = id
  pushLayer(LayerDialog)
  let m = if expanded: dp(12) else: max(dp(24), min(ui.w, ui.h) div 8)
  let full = rect(m, m + ui.captionH, ui.w - 2 * m, ui.h - 2 * m - ui.captionH)
  # (it opens from its middle a little: grown to its size as it comes)
  let k = 0.94 + 0.06 * p.t
  let r = rect(full.x + int(float(full.w) * (1 - k) / 2), full.y + int(float(full.h) * (1 - k) / 2),
               int(float(full.w) * k), int(float(full.h) * k))
  fill(rect(0, 0, ui.w, ui.h), withAlpha(color(0, 0, 0), int(float(if glassLook(): 90 else: 60) * p.t)))
  notePlaced(r)
  let rad = if glassLook(): float(dp(14)) else: 0.0
  cardFace(r, rad, elevation = 2)
  # (its bar: the title, Expand -- or back --, Close)
  let barH = if fingers(): dp(44) else: CtrlH + dp(8)
  let bar = rect(r.x, r.y, r.w, barH)
  if not glassLook():
    fill(rect(bar.x + 1, bar.y + 1, bar.w - 2, bar.h - 1), ui.theme.select)
    text(bar.x + dp(8), bar.y + (barH - FontH) div 2, title, ui.theme.selectText, true)
  else:
    drawLabel(bar.x + dp(14), bar.y + (barH - FontH) div 2, title, ui.theme.text, style(bold = true))
    hline(bar.x, bar.y + barH - 1, bar.w, withAlpha(ui.theme.text, 30))
  let bw = barH
  let closeR = rect(bar.x + bar.w - bw, bar.y, bw, barH)
  let expandR = rect(closeR.x - bw, bar.y, bw, barH)
  let ink = if glassLook(): ui.theme.text else: ui.theme.selectText
  let ch = control(id + 1, closeR, arButton, "Close")
  let eh = control(id + 2, expandR, arButton, if expanded: "Restore" else: "Expand")
  if ch.hover: roundRect(inset(closeR, dp(6)), float(dp(6)), withAlpha(ink, 30))
  if eh.hover: roundRect(inset(expandR, dp(6)), float(dp(6)), withAlpha(ink, 30))
  text(closeR.x + (bw - textWidth(nfTimes)) div 2, closeR.y + (barH - FontH) div 2, nfTimes, ink)
  let eg = if expanded: nfCompress else: nfExpand
  text(expandR.x + (bw - textWidth(eg)) div 2, expandR.y + (barH - FontH) div 2, eg, ink)
  if eh.clicked:
    expanded = not expanded
    ui.redraw = true
  if ch.clicked or (canInput() and (keyHit(KeyEsc) or backPressed())) or
     (canInput() and ui.pressed and not mouseIn(r) and takeAnyPress()):
    open = false
  if p.t < 1: wakeIn(16)
  let access = accessOn
  if access: accessBegin(arDialog, title, r, id, {asModal})
  peeks.add PeekOpen(id: id, was: was, access: access)
  pushClip(rect(r.x + 1, r.y + barH, r.w - 2, r.h - barH - 1))
  pushFrame(rect(r.x + 1, r.y + barH, r.w - 2, r.h - barH - 1))
  if not open:
    endPeekImpl()
    return false
  true

proc endPeekImpl() =
  let p = peeks.pop()
  discard popFrame()
  popClip()
  if p.access: accessEnd()
  popLayer()
  ui.curDialog = p.was

proc endPeek*() =
  ## Ends a `beginPeek` that gave true.
  if peeks.len > 0: endPeekImpl()

template peekWindow*(open: var bool; expanded: var bool; title: string; body: untyped) =
  ## (0.99.32) A window over the page while `open` -- a link looked at before it is opened, a
  ## picture, a note --: `title` on its bar, `body` in it (a `webView` the whole of it: `height
  ## = -1`), what is behind it dimmed. Its bar's Expand makes it as big as the window
  ## (`expanded`; again: back), Close, Esc, the phone's Back or a press beside it dismiss it.
  if beginPeek(open, expanded, title):
    body
    endPeek()
