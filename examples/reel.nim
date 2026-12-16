## Reel -- the photo library as a strip that lies flat in the middle and bends away into a narrow
## neck at both sides, dragged and flung with a finger.  Made with Retro Nim UI (retroui).
##
## One file, on retroui 0.99.31 and later -- what building it found made 0.99.31's `drags = true`,
## `flung`, `drawBitmapMesh`, `photosJob` and `photoPictureJob`. The photos (on a computer, the
## Pictures folder) are listed and read off the frame, the nearest to the middle first, the far
## ones let go. Each is drawn over a mesh whose columns `bend` places -- flat in the middle, then
## narrower, shorter and darker as they turn away --: one draw a photo, its edges lines, not
## steps. A finger or the mouse drags the strip and throws it; let go, it settles on a photo
## (`flung`); the wheel and the arrow keys go a photo at a time.
##
##   nim c -r -d:release -d:useMalloc reel.nim                               # this computer
##   retroapk reel.nim --name:"Reel" --id:net.foxoman.reel
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[math, tables]
import retroui, retroui/[personal, jobs, motion]

const
  Keep = 4            # pictures kept each side of the middle one
  Neck = 0.34         # the strip's height at its ends, of its height in the middle
  Squeeze = 0.30      # how much of its width a part keeps once fully bent
  Columns = 24        # a photo's mesh: columns enough for a smooth bend

var
  items: seq[PhotoItem]
  listJob: Job[seq[PhotoItem]]
  listed = false
  pics: Table[int, Bitmap]
  loading = -1
  loadJob: Job[Bitmap]
  sel = 0             # the photo the strip rests on, or is thrown to (`flung` springs there)
  middle = 0          # the photo nearest the middle now
  gray = newBitmap(2, 2, 0xFFD0D0D0'u32)        # (a photo not read yet, or one that can't be)
  meshPos, meshTex: seq[(float, float)]         # (a photo's mesh: kept, nothing made a frame)
  meshTints: seq[uint32]
  said: tuple[at, n: int; text: string] = (-1, -1, "")

proc feed(side: int) =
  ## One picture read at a time, the nearest to the middle first; far ones let go.
  if loading >= 0:
    if loadJob.done:
      let b = loadJob.take
      pics[loading] = (if b != nil and b.w > 0: b else: gray)
      loading = -1
    elif loadJob.failed:
      pics[loading] = gray
      loading = -1
  if loading < 0:
    for d in 0 .. Keep:
      for i in [middle + d, middle - d]:
        if i >= 0 and i < items.len and i notin pics:
          loading = i
          loadJob = photoPictureJob(items[i], side)
          break
      if loading >= 0: break
  if pics.len > 2 * Keep + 4:
    var far: seq[int]
    for i in pics.keys:
      if abs(i - middle) > Keep + 1: far.add i
    for i in far: pics.del i

proc bend(s, flat, bendL: float): tuple[x, k: float] =
  ## Where a point `s` pixels along the strip from its middle is drawn across, and how high the
  ## strip is there (1: full) -- flat to `flat`, then its parts narrower over `bendL`.
  let a = abs(s)
  if a <= flat: return (s, 1.0)
  let t = (a - flat) / bendL
  var x, k: float
  if t < 1:
    x = flat + bendL * (t - (1 - Squeeze) * t * t / 2)
    k = Neck + (1 - Neck) * (1 - t) * (1 - t)
  else:
    x = flat + bendL * (1 + Squeeze) / 2 + (a - flat - bendL) * Squeeze
    k = Neck
  result = ((if s < 0: -x else: x), k)

proc strip(r: Rect) =
  ## The strip in `r`.
  let
    h = min(float(r.h) * 0.62, float(r.w) * 0.42)
    cardW = min(float(r.w) * 0.56, h * 1.5)
    gap = float(dp(6))
    pitch = cardW + gap
    flat = cardW / 2 + gap             # this far from the middle nothing is bent
    cx = float(r.x) + float(r.w) / 2
    cy = float(r.y) + float(r.h) / 2
    reach = float(r.w) / 2 - flat      # the bend's room on the screen
    # the bend's length along the strip: its parts go from full width to `Squeeze` of it
    bendL = reach * 0.8 / ((1 + Squeeze) / 2)

  # -- the finger: the strip follows it, let go it runs on and settles on a photo
  let hit = interact(idOf("reel"), r, drags = true)   # (a finger's drag the strip's, not a page's pan)
  let last = max(0, items.len - 1)
  if ui.wheel != 0: sel = clamp(sel - ui.wheel, 0, last)
  if keyHit(KeyLeft): sel = max(0, sel - 1)
  if keyHit(KeyRight): sel = min(last, sel + 1)
  let f = flung(hit, sel, pitch, 0 .. last, spec = springSmooth)   # (springs, never past)
  let at = f.pos / pitch               # which photo is in the middle (2.5: halfway from 2 to 3)
  middle = clamp(int(round(at)), 0, last)
  if said.at != middle or said.n != items.len:
    said = (middle, items.len, $(middle + 1) & " of " & $items.len)
  accessNode(arSlider, "Photos", said.text)

  # -- the pictures: each over a mesh, its columns where `bend` puts them, shaded as they turn
  pushClip(r)
  let first = max(0, int(floor(at - (float(r.w) / pitch) * 2)) - 1)
  for i in first ..< items.len:
    let left = float(i) * pitch - f.pos - cardW / 2     # along the strip, from the middle
    if bend(left, flat, bendL).x > float(r.w) / 2: break
    if bend(left + cardW, flat, bendL).x < -float(r.w) / 2: continue
    let b = pics.getOrDefault(i, gray)
    # the picture's part that fills the card
    var sx, sy, sw, sh = 0.0
    let want = cardW / h
    if float(b.w) / float(b.h) > want:
      sh = float(b.h); sw = sh * want; sx = (float(b.w) - sw) / 2
    else:
      sw = float(b.w); sh = sw / want; sy = (float(b.h) - sh) / 2
    meshPos.setLen(0)
    meshTex.setLen(0)
    meshTints.setLen(0)
    for row in 0 .. 1:
      for c in 0 .. Columns:
        let (x, k) = bend(left + cardW * float(c) / Columns, flat, bendL)
        meshPos.add (cx + x, cy + (float(row) - 0.5) * h * k)
        meshTex.add (sx + sw * float(c) / Columns, sy + sh * float(row))
        let shade = uint32(255 * (0.45 + 0.55 * k))     # (darker as it turns away)
        meshTints.add 0xFF000000'u32 or shade shl 16 or shade shl 8 or shade
    drawBitmapMesh(b, Columns, 1, meshPos, meshTex, meshTints)
  popClip()

app "Reel", 900, 600, theme = GlassLight, gpu = gmGpu:
  setBareWindow()
  let win = canvas(0, remainingH())
  fill(win, color(255, 255, 255))
  if not listed:
    case photosAllowed()
    of paYes:
      listJob = photosJob(300)
      listed = true
    of paAsk, paNo:
      text(win.x + win.w div 2, win.y + win.h div 2 - dp(56), "Reel needs to see your photos.",
           color(40, 40, 40), TextStyle(), alCenter)
      if buttonAt("allow", rect(win.x + win.w div 2 - dp(80), win.y + win.h div 2 - dp(22), dp(160), dp(44)),
                  "Allow photos"):
        askPhotos()
      wakeIn(500)                                   # (the answer comes from the system's question)
    else:
      text(win.x + win.w div 2, win.y + win.h div 2, "Photos can't be read here.",
           color(40, 40, 40), TextStyle(), alCenter)
  else:
    if items.len == 0 and listJob.done: items = listJob.take
    if items.len == 0:
      text(win.x + win.w div 2, win.y + win.h div 2,
           (if listJob.running: "Looking for photos..." else: "No photos found."),
           color(40, 40, 40), TextStyle(), alCenter)
    else:
      feed(min(1280, max(640, int(float(max(win.w, win.h)) * 0.6))))
      strip(win)
