## A picture drawn as a nine-patch (0.99.15): its corners kept as they are, its edges and its
## middle stretched -- or tiled -- to any size: a chat bubble, a game's panel, a skin, a control
## drawn in the user's own art.
##
## .. code-block:: nim
##   import retroui, retroui/ninepatch
##   let bubble = ninePatchOf(pictureFromBytes(readFile("bubble.9.png")))   # (Android's .9.png)
##   app "Chat", 360, 600:
##     let r = place(240, 80)
##     ninePatch(bubble, r, tint = th.accent)        # (a gray picture, in the theme's color)
##
## The insets are the picture's pixels (of the first, 1x, picture); its corners are drawn their
## size in design pixels (`dp`) whatever the scale -- a picture at 2x or 3x, given beside it, is
## the one drawn at that scale. The edges stretch (`neStretch`) or repeat (`neTile`); the middle
## can be left out (`fill = false`: a frame round what the app draws). Each part is a part of the
## one picture (`drawBitmapPart`): on the GPU all of them one draw, with the app's other parts of
## it; on the CPU nine blits.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/math
import core, gfx

type
  NineEdge* = enum
    ## How a nine-patch's edges and middle fill their room.
    neStretch   ## stretched
    neTile      ## repeated as they are (the last one cut)

  NineInsets* = tuple[left, top, right, bottom: int]
    ## How far in from each side the corners go: the picture's pixels (at 1x).

  NinePatch* = object
    ## A picture with its insets (`ninePatchOf`): at 1x, and at 2x, 3x when there are such.
    pics*: seq[Bitmap]       ## [0] at 1x, [1] at 2x, [2] at 3x (any after the first optional)
    insets*: NineInsets      ## at 1x
    padding*: NineInsets     ## where what goes in it goes (a .9.png's), at 1x

proc ninePatchOf*(pics: openArray[Bitmap]; insets: NineInsets; padding = (0, 0, 0, 0)): NinePatch =
  ## A nine-patch of `pics` (1x first, then 2x, 3x) cut `insets` in (the 1x picture's pixels).
  NinePatch(pics: @pics, insets: insets, padding: padding)

proc ninePatchOf*(png9: Bitmap): NinePatch =
  ## A nine-patch from an Android .9.png, decoded (`pictureFromBytes`): its one-pixel border's black
  ## lines give where it stretches -- the top and the left -- and where its content goes -- the
  ## bottom and the right; the picture is what is inside the border. A border with more than one
  ## black line on a side stretches from the first to the last of them. Nil pictures when it is
  ## not one (no black on the top or the left).
  if png9 == nil or png9.w < 3 or png9.h < 3 or png9.px.len < png9.w * png9.h: return
  let w = png9.w
  let h = png9.h
  proc black(x, y: int): bool =
    let p = png9.px[y * w + x]
    (p shr 24) >= 128 and (p and 0xFFFFFF'u32) == 0
  proc span(n: int; at: proc (i: int): bool): tuple[a, b: int] =
    result = (-1, -1)
    for i in 1 ..< n - 1:
      if at(i):
        if result.a < 0: result.a = i
        result.b = i
  let top = span(w, proc (i: int): bool = black(i, 0))
  let left = span(h, proc (i: int): bool = black(0, i))
  if top.a < 0 or left.a < 0: return
  let bottom = span(w, proc (i: int): bool = black(i, h - 1))
  let right = span(h, proc (i: int): bool = black(w - 1, i))
  let inner = newBitmap(w - 2, h - 2)
  for y in 0 ..< h - 2:
    for x in 0 ..< w - 2: inner.px[y * (w - 2) + x] = png9.px[(y + 1) * w + x + 1]
  changed(inner)
  result.pics = @[inner]
  result.insets = (top.a - 1, left.a - 1, w - 2 - top.b, h - 2 - left.b)
  result.padding = if bottom.a < 0 or right.a < 0: result.insets
                   else: (bottom.a - 1, right.a - 1, w - 2 - bottom.b, h - 2 - right.b)

proc pickPicture(n: NinePatch): tuple[pic: Bitmap; k: int] =
  ## (the picture for the screen's pixels a design pixel: 1x, 2x, 3x -- the nearest not smaller,
  ## else the largest there is -- and its scale)
  let want = max(1, int(ceil(dpf(1.0) * float(max(1, pxScale)) - 0.01)))
  var k = 1
  for i in 0 ..< n.pics.len:
    if n.pics[i] != nil:
      k = i + 1
      if k >= want: break
  (n.pics[k - 1], k)

proc ninePatch*(n: NinePatch; r: Rect; tint = Color(); edge = neStretch; fill = true) =
  ## `n` drawn filling `r`: its corners their size in design pixels, its edges and middle
  ## stretched or tiled (`edge`), the middle left out without `fill`; its colors times `tint`'s
  ## (none when it has no alpha: as they are -- a gray picture tinted with the theme's color
  ## follows it). A room smaller than its corners takes them smaller, in proportion.
  if n.pics.len == 0 or r.w <= 0 or r.h <= 0: return
  let (pic, k) = pickPicture(n)
  if pic == nil or pic.w <= 0 or pic.h <= 0: return
  let ins = n.insets
  # (the corners in the picture's pixels at its scale, and drawn: design pixels)
  var sl = ins.left * k
  var st = ins.top * k
  var sr = ins.right * k
  var sb = ins.bottom * k
  sl = clamp(sl, 0, pic.w)
  sr = clamp(sr, 0, pic.w - sl)
  st = clamp(st, 0, pic.h)
  sb = clamp(sb, 0, pic.h - st)
  var dl = dpf(float(ins.left))
  var dr = dpf(float(ins.right))
  var dt = dpf(float(ins.top))
  var db = dpf(float(ins.bottom))
  if dl + dr > float(r.w) and dl + dr > 0:
    let f = float(r.w) / (dl + dr)
    dl *= f
    dr *= f
  if dt + db > float(r.h) and dt + db > 0:
    let f = float(r.h) / (dt + db)
    dt *= f
    db *= f
  let tintC = if tint.a == 0: 0xFFFFFFFF'u32
              else: (uint32(tint.a) shl 24) or (uint32(tint.r) shl 16) or (uint32(tint.g) shl 8) or uint32(tint.b)
  let x0 = float(r.x)
  let y0 = float(r.y)
  let xs = [x0, x0 + dl, float(r.x + r.w) - dr, float(r.x + r.w)]
  let ys = [y0, y0 + dt, float(r.y + r.h) - db, float(r.y + r.h)]
  let us = [0, sl, pic.w - sr, pic.w]
  let vs = [0, st, pic.h - sb, pic.h]
  # (a template, not a proc holding `pic` and `tintC`: no closure's room made each draw, 0.99.16)
  template part(cut: Rect; px, py, pw, ph: float) =
    if cut.w > 0 and cut.h > 0 and pw > 0 and ph > 0:
      drawBitmapPart(pic, cut, px + pw / 2, py + ph / 2, pw, ph, tint = tintC)
  for j in 0 .. 2:
    for i in 0 .. 2:
      if i == 1 and j == 1 and not fill: continue
      let src = rect(us[i], vs[j], us[i + 1] - us[i], vs[j + 1] - vs[j])
      let (x, y, w, h) = (xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
      if edge == neStretch or (i != 1 and j != 1):
        part(src, x, y, w, h)
      else:
        # (repeated at its own size in design pixels along what stretches, the last one cut)
        let tileW = if i == 1: max(1.0, float(src.w) / float(k) * dpf(1.0)) else: w
        let tileH = if j == 1: max(1.0, float(src.h) / float(k) * dpf(1.0)) else: h
        var ty = y
        while ty < y + h - 0.01:
          let hh = min(tileH, y + h - ty)
          var tx = x
          while tx < x + w - 0.01:
            let ww = min(tileW, x + w - tx)
            let cut = rect(src.x, src.y, max(1, int(float(src.w) * ww / tileW)),
                           max(1, int(float(src.h) * hh / tileH)))
            part(cut, tx, ty, ww, hh)
            tx += tileW
          ty += tileH

proc ninePatch*(pic: Bitmap; r: Rect; insets: NineInsets; tint = Color(); edge = neStretch;
                fill = true) =
  ## One picture (1x) drawn as a nine-patch cut `insets` in (`ninePatch` of a `NinePatch`).
  ninePatch(ninePatchOf([pic], insets), r, tint, edge, fill)

proc ninePadding*(n: NinePatch; r: Rect): Rect =
  ## Where what goes in `n` drawn at `r` goes: inside its padding (a .9.png's bottom and right
  ## lines; its insets when it had none), design pixels.
  let p = n.padding
  rect(r.x + dp(p.left), r.y + dp(p.top), max(0, r.w - dp(p.left) - dp(p.right)),
       max(0, r.h - dp(p.top) - dp(p.bottom)))
