## A thread (0.99.47): replies set in by how deep they answer, each tied by a line to what it
## answers, its answers folded under it -- a mail's conversation, a chat's, a forum's. Lines, elbows
## and the fold's mark are the look's: 3.1's dotted lines and its [+] box, the newer looks' thin
## round-cornered line and a small round button on it. (Jamra drew all of it by hand.)
##
## .. code-block:: nim
##   let lines = threadLines(depths)                # once, as the replies change
##   for i in feed(replies.len, f):
##     let h = threadRow($replies[i].id, depths[i], lines[i], replies = replies[i].answers,
##                       folded = replies[i].folded):
##       row([0, -1]): avatar(replies[i].by); label(replies[i].by)
##       if not replies[i].folded: htmlBlock(replies[i].html, selectable = true)
##     if h.fold: toggle(replies[i])
##     if h.held: openPopupMenu("reply", ui.mx, ui.my)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/macros
import gfx, core, widgets, dashboard
import uirelays/coords

template th: untyped = ui.theme

proc threadLines*(depths: openArray[int]): seq[uint32] =
  ## (0.99.47) For each row of a thread, in the order it is shown (`depths`: 0 a reply to the thing
  ## itself, 1 an answer to it ...), the levels whose line goes on below it: `threadRow`'s `lines`.
  ## Make it once, as the rows change. (Bit `L` set: another row of level `L` comes further down
  ## under the same parent; bit `depth + 1`: the row's own answers come next.)
  result = newSeq[uint32](depths.len)
  var seen = 0'u32
  for i in countdown(depths.high, 0):
    let d = clamp(depths[i], 0, 30)
    result[i] = seen and ((1'u32 shl (d + 2)) - 1) and not 1'u32
    seen = (seen and ((1'u32 shl (d + 1)) - 1)) or (1'u32 shl d)

type ThreadHit* = object
  ## (0.99.47) What happened to a `threadRow` this frame.
  fold*: bool      ## its mark on the line was pressed: fold its answers, or show them
  held*: bool      ## held, or right-clicked, and nothing in it took that: its menu
  r*: Rect         ## its card

type ThreadOpen = object
  id: Id
  x0, y0, depth, step, w: int
  real: int                      # (the depth asked for, past the deepest drawn)
  lines: uint32
  replies: int
  folded, card: bool

var threads: seq[ThreadOpen]

proc threadInk(): Color = mixColor(th.window, th.text, if lumaOfColor(th.window) < 128: 0.3 else: 0.22)

proc dots(r: Rect) =
  # (3.1's dotted line of one pixel: every other one)
  if r.w <= 0 or r.h <= 0: return
  let one = max(1, dp(1))
  let c = if lumaOfColor(th.window) < 128: th.gray else: th.shadow
  if r.w > r.h:
    var x = r.x
    while x < r.x + r.w:
      fill(rect(x, r.y, one, one), c)
      x += 2 * one
  else:
    var y = r.y
    while y < r.y + r.h:
      fill(rect(r.x, y, one, one), c)
      y += 2 * one

proc beginThreadRow*(key: string; depth: int; lines = 0'u32; replies = 0; folded = false;
                     tint = Color(); plain = false; step = 20) =
  ## (0.99.47) Starts a `threadRow`.
  let id = makeId(fnv(key, static(fnv("threadrow:"))))
  let (x0, _) = layoutOrigin()
  let whole = layoutWidth()
  # (as deep as leaves the words 220 points; past it the rows stay there, their line beside them)
  let most = clamp((whole - dp(220)) div max(1, dp(step)), 2, 12)
  let d = clamp(depth, 0, most)
  threads.add ThreadOpen(id: id, x0: x0, y0: layoutY(), depth: d, step: dp(step), w: whole, real: depth,
                         lines: lines, replies: replies, folded: folded, card: not plain)
  let off = d * dp(step)
  pushFrame(rect(x0 + off, layoutY(), whole - off, 0), filled = true, inPage = true)
  if not plain: beginSurfaceCard(pad = 10, corner = (if glassLook() and not lumenLook(): 14.0 else: -1.0), tint = tint, key = key)

proc endThreadRow*(): ThreadHit {.discardable.} =
  ## (0.99.47) Ends a `beginThreadRow`: what happened to the row.
  if threads.len == 0: return
  if threads[^1].card: endSurfaceCard()
  let used = popFrame()
  let t = threads.pop()
  let bx = t.x0 + t.depth * t.step
  let card = rect(bx, t.y0, t.w - t.depth * t.step, max(1, used))
  result.r = card
  # (room to the next row, with its mark on the line in it)
  let mark = t.replies > 0
  let md = if fingers(): dp(22) else: dp(18)
  let y1 = t.y0 + card.h + (if mark: md div 2 + dp(6) else: dp(10))
  skipDown(y1 - t.y0)
  let classic = not glassLook()
  let ink = threadInk()
  let w = max(1, dp(2))
  template levelX(L: int): int = t.x0 + (L - 1) * t.step + t.step div 2
  let my = t.y0 + dp(10) + max(FontH, dp(22)) div 2                # (level with its first line)
  for L in 1 .. t.depth:
    let x = levelX(L)
    let goesOn = (t.lines and (1'u32 shl L)) != 0
    if L < t.depth or t.real > t.depth:
      if goesOn or L == t.depth:
        if classic: dots(rect(x, t.y0, 1, y1 - t.y0)) else: fill(rect(x, t.y0, w, y1 - t.y0), ink)
    elif classic:
      dots(rect(x, t.y0, 1, (if goesOn: y1 else: my) - t.y0))
      dots(rect(x, my, bx - x, 1))
    else:
      # (into its card round a corner; the line of those after it straight on)
      let rad = min(dp(8), bx - x - 1)
      fill(rect(x, t.y0, w, (if goesOn: y1 else: my - rad) - t.y0), ink)
      if not goesOn:
        pushClip(rect(x, my - rad, rad, rad + w))
        roundFrame(rect(x, my + w - 4 * rad, 4 * rad, 4 * rad), float(rad), float(w), ink)
        popClip()
        fill(rect(x + rad, my, bx - x - rad, w), ink)
      else: fill(rect(x + w, my, bx - x - w, w), ink)
  # its answers' line, from its mark down
  if mark:
    let cx = levelX(t.depth + 1) + (if classic: 0 else: w div 2)
    let cy = card.y + card.h
    if not t.folded and (t.lines and (1'u32 shl (t.depth + 1))) != 0:
      if classic: dots(rect(cx, cy, 1, y1 - cy)) else: fill(rect(cx - w div 2, cy, w, y1 - cy), ink)
    var count = ""
    let st = style(bold = true, size = smallText(0.8))
    if t.folded: count.addInt t.replies
    let mw = if t.folded: md + textWidth(count, st) + dp(8) else: md
    let mr = rect(cx - md div 2, cy - md div 2, mw, md)
    # (0.99.49, Jamra: a finger's press within 44 points round it -- under its card, over the next)
    let grown = if fingers(): max(0, (dp(TouchTarget) - md) div 2) else: 0
    let hit = interact(t.id, inset(mr, -grown))
    var h = hit
    spaceKey(t.id, h)
    if h.focused:
      ui.takesEnter = true
      if keyHit(KeyEnter): h.clicked = true
    result.fold = h.clicked
    let hot = canHover() and h.hover
    let mk = inset(mr, (md - (if classic: dp(11) else: dp(16))) div 2)
    let sq = if classic: rect(mk.x, mk.y, mk.h, mk.h) else: rect(mk.x, mk.y, mr.w - (md - mk.h), mk.h)
    var sign = th.text
    if classic:
      # (3.1's box: white, a line round it, + or -)
      fill(sq, th.field)
      box(sq, th.frame)
      sign = th.fieldText
    else:
      let face = if h.down: mixColor(th.window, accentColor(), 0.3) elif hot: mixColor(th.window, th.text, 0.14)
                 else: mixColor(th.window, th.text, 0.07)
      roundRect(sq, float(sq.h) / 2, face)
      roundFrame(sq, float(sq.h) / 2, float(max(1, dp(1))), ink)
    let arm = max(2, sq.h div 4)
    let lw = max(1, dp(1))
    let mx = sq.x + sq.h div 2
    let my = sq.y + sq.h div 2
    fill(rect(mx - arm, my - lw div 2, 2 * arm + 1, lw), sign)
    if t.folded: fill(rect(mx - lw div 2, my - arm, lw, 2 * arm + 1), sign)
    if t.folded:
      text((if classic: sq.x + sq.w + dp(5) else: sq.x + sq.h - dp(1)), my - lineHeight(st) div 2, count,
           if classic: th.text else: secondaryText(), st)
    if h.focused: focusDots(mr)
    if accessOn:
      accessNode(arButton, (if t.folded: tr("Show the replies") else: tr("Hide the replies")), value = $t.replies,
                 id = t.id, r = mr)
  result.held = takeHold(card)
  ui.lastId = t.id
  ui.lastRect = card

macro threadRow*(args: varargs[untyped]): untyped =
  ## (0.99.47) A reply of a thread, its content the body, in a card set in by `depth` and tied by a
  ## line to what it answers. The first argument is its `key` (the reply's own id), then `depth` (0 a
  ## reply to the thing itself) and `lines`, which lines go on below it (`threadLines`, made once from
  ## the depths of the rows shown). `replies`: how many answers it has -- a mark on the line folds
  ## them away or shows them (`fold` of the result; the app leaves their rows out) --, `folded`: they
  ## are away now, their number on the mark. `tint`: its card's face; `plain`: no card, the words
  ## alone; `step`: how far in a level is, design pixels (20).
  ##
  ## Rows as deep as leaves their words 220 points are set in; deeper ones stay under them. `held`:
  ## a finger held on it or a right click, nothing in it taking it -- its menu.
  if args.len < 3: error("threadRow needs its key, its depth and a body: threadRow($id, depth, lines): ...", args)
  let begin = newCall(bindSym"beginThreadRow")
  for i in 0 ..< args.len - 1: begin.add args[i]
  result = newStmtList(begin, args[^1], newCall(bindSym"endThreadRow"))
