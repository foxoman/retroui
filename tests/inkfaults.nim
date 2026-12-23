## (0.99.46) Do the words of a frame read? Shared by `tests/test_inks.nim` (every control on every
## surface) and `tools/shots.nim` (SHOTS_INKS: the guide's examples): each line of words drawn is
## measured on what is under it, taken from the same frame drawn without its words. A line under
## something else (a menu, a hint's box) is told by a third frame, its words all in one loud color.
## Built with `-d:retroInkCheck`.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[tables, strutils]
import retroui
import retroui/[gfx, nerdicons]

type
  RoomFault* = tuple[s: string; left, right: int; r, face: Rect]
    ## (0.99.47) Words too near the edge of the rounded face they lie on: how far from its start and
    ## its end.
  Line* = tuple[r: Rect; s: string; c: Color; size: float32]   ## A line drawn (`gfx.inkSeen`).
  InkFault* = tuple[s: string; ratio: float; ink, face: Color; r: Rect]
    ## A line that does not read: its words, how far they stand off their face (1 to 21), both
    ## colors, where.

proc faceUnder*(bare: seq[uint32]; w, h: int; r: Rect): Color =
  ## The color most of `r` has in `bare`, the frame (`w` by `h`) without its words.
  var seen: CountTable[uint32]
  let r = intersect(r, rect(0, 0, w, h))
  for y in countup(r.y, r.y + r.h - 1, max(1, r.h div 12)):
    for x in countup(r.x, r.x + r.w - 1, max(1, r.w div 40)):
      seen.inc(bare[y * w + x] and 0xF8F8F8'u32)
  if seen.len == 0: return color(0, 0, 0)
  let p = seen.largest.key
  color(uint8(p shr 16), uint8(p shr 8), uint8(p))

proc over(c, face: Color): Color =
  ## (`c` as it comes out over `face`)
  let a = float(c.a) / 255
  template m(x, y: uint8): uint8 = uint8(float(x) * a + float(y) * (1 - a))
  color(m(c.r, face.r), m(c.g, face.g), m(c.b, face.b))

proc shownOf(loud, bare: seq[uint32]; w, h: int; lines: openArray[Line]; at: int): Rect =
  ## (the part of the line `at` that shows, none of it empty: where the frame differs with it, in a
  ## loud color, and without -- and no other words, a hint's over it, are)
  let r = intersect(lines[at].r, rect(0, 0, w, h))
  var (x0, y0, x1, y1) = (w, h, -1, -1)
  var over: seq[Rect]
  for j in 0 ..< lines.len:
    if j == at or lines[j].s == lines[at].s: continue
    let q = intersect(rect(lines[j].r.x - 2, lines[j].r.y - 2, lines[j].r.w + 4, lines[j].r.h + 4), r)
    if q.w > 0 and q.h > 0: over.add q
  for y in r.y ..< r.y + r.h:
    for x in r.x ..< r.x + r.w:
      var under = false
      for q in over:
        if x >= q.x and x < q.x + q.w and y >= q.y and y < q.y + q.h: under = true
      if under: continue
      if loud[y * w + x] != bare[y * w + x]:
        x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y)
  if x1 >= x0: rect(x0, y0, x1 - x0 + 1, y1 - y0 + 1) else: rect(0, 0, 0, 0)

proc inkFaults*(pixels: var seq[uint32]; w, h: int; frame: proc (); onGlossBar = false;
                ): tuple[read: int; faults: seq[InkFault]] =
  ## The frame `frame` draws into `pixels` (`w` by `h`), drawn three times: the lines that stand off
  ## what is under them by less than 3 to 1 -- a star by less than 1.9 (a picture, told by its
  ## shape), white words on Gloss's bar 2 and on its glossy buttons 1.6 (iOS 6's own, lighter toward
  ## the top, their edge dark) --, and how many were read. A line covered by what was drawn over it is not one.
  inkSeen.setLen(0)
  frame()
  var lines = inkSeen[0 .. ^1]             # (copies: Nim would only point at what is drawn over next)
  if rightToLeft():
    # (0.99.47: noted as laid out, drawn mirrored)
    for l in lines.mitems: l.r.x = w - l.r.x - l.r.w
  inkPaint = color(255, 0, 255)
  frame()
  let loud = pixels[0 .. ^1]
  inkPaint = Color()
  inkHidden = true
  frame()
  inkHidden = false
  let bare = pixels[0 .. ^1]
  if loud.len != w * h or bare.len != w * h: return
  for i, l in lines:
    if l.r.w < 3 or l.r.h < 4 or l.s.strip.len == 0: continue
    if float(l.r.h) < 0.6 * float(FontH) * float(l.size): continue     # (cut by the edge of its list)
    # (the copy pressed in under it, Gloss's and 3.1's, a title's shadow: the line drawn after it is
    # the word)
    var copied = false
    # (a halo -- its words drawn round it first in a color it stands off, as a map's names have --: it
    # reads wherever it lies)
    var halo = 0
    var edged = false                       # (white words with a dark line over them: iOS 6's, on its gloss)
    for j in max(0, i - 8) ..< i:
      if lines[j].s == l.s and abs(lines[j].r.x - l.r.x) <= 1 and abs(lines[j].r.y - l.r.y) <= 1 and
         contrastOf(lines[j].c, l.c) >= 3:
        inc halo
        if l.c == color(255, 255, 255): edged = true
    if halo >= 4: continue
    for j in i + 1 ..< lines.len:
      if lines[j].s == l.s and abs(lines[j].r.x - l.r.x) <= 3 and abs(lines[j].r.y - l.r.y) <= 3: copied = true
    if copied: continue
    let seen = shownOf(loud, bare, w, h, lines, i)
    if seen.w < 2: continue                  # (covered)
    inc result.read
    let face = faceUnder(bare, w, h, seen)
    let ratio = contrastOf(over(l.c, face), face)
    let least = if l.s in [nfStar, nfStarO]: 1.9
                elif edged: 1.6
                elif onGlossBar and l.c == color(255, 255, 255): 2.0
                else: 3.0
    if ratio < least: result.faults.add (l.s, ratio, l.c, face, l.r)

proc roomFaults*(frame: proc ()): tuple[read: int; faults: seq[RoomFault]] =
  ## (0.99.47, Jamra) The frame's words measured against the rounded face each lies on -- the
  ## smallest drawn before it that holds its middle --: 8 pixels from its start and from its end at
  ## least; on a small one (a badge, a chip, a key's cap: under 24 high) a third of its height. A line
  ## cut by its list's edge, a glyph alone and one letter are not words.
  inkSeen.setLen(0)
  faceSeen.setLen(0)
  frame()
  for i, l in inkSeen:
    var letters = 0
    for c in l.s:
      if c in Letters or (c >= '\xC2' and c < '\xE0'): inc letters       # (Latin's, Arabic's)
    if letters < 2 or l.r.h < 6: continue
    if float(l.r.h) < 0.8 * float(FontH) * float(l.size): continue
    var best = -1
    let (mx, my) = (l.r.x + l.r.w div 2, l.r.y + l.r.h div 2)
    for j, f in faceSeen:
      if f.lines > i: break
      if f.radius < 3 or f.r.h < l.r.h or not f.r.contains(point(mx, my)): continue
      # (the last drawn of the smallest: a frame's inside is a pixel in from its line)
      if best < 0 or f.r.w * f.r.h <= faceSeen[best].r.w * faceSeen[best].r.h: best = j
    if best < 0: continue
    inc result.read
    let f = faceSeen[best].r
    let need = if f.h < dp(24): max(3, f.h div 3 - 1) else: dp(8) - 1       # (its line: a pixel)
    let left = l.r.x - f.x
    let right = f.x + f.w - l.r.x - l.r.w
    if left < need or right < need: result.faults.add (l.s, left, right, l.r, f)
