# Ramsa TV -- logos and posters (fetched, kept, faded in), and streams looked at ahead.
# Part of ramsatv.nim (included there; not a module of its own).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
# Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

# ---- logos --------------------------------------------------------------------------------------------------

proc softer(small: Bitmap; times: int): Bitmap =
  ## `small` made `times` larger, each new pixel a blend of the four nearest: a soft picture
  ## for a background, from a very small one.
  let (w, h) = (small.w * times, small.h * times)
  result = Bitmap(w: w, h: h, px: newSeq[uint32](w * h))
  for y in 0 ..< h:
    let fy = (float(y) + 0.5) / float(times) - 0.5
    let y0 = clamp(int(floor(fy)), 0, small.h - 1)
    let y1 = min(small.h - 1, y0 + 1)
    let ty = int(clamp(fy - float(y0), 0.0, 1.0) * 256)
    for x in 0 ..< w:
      let fx = (float(x) + 0.5) / float(times) - 0.5
      let x0 = clamp(int(floor(fx)), 0, small.w - 1)
      let x1 = min(small.w - 1, x0 + 1)
      let tx = int(clamp(fx - float(x0), 0.0, 1.0) * 256)
      let (a, b, c, d) = (small.px[y0 * small.w + x0], small.px[y0 * small.w + x1], small.px[y1 * small.w + x0],
                          small.px[y1 * small.w + x1])
      var px = 0'u32
      for sh in [0, 8, 16, 24]:
        let top = int((a shr sh) and 255) * (256 - tx) + int((b shr sh) and 255) * tx
        let bot = int((c shr sh) and 255) * (256 - tx) + int((d shr sh) and 255) * tx
        px = px or (uint32((top * (256 - ty) + bot * ty) shr 16) shl sh)
      result.px[y * w + x] = px

proc roundFace(b: Bitmap; side: int): Bitmap =
  ## A person's picture as a round one: the square at its top (where the face is), made
  ## `side` across, clear outside the circle -- the kit clips to rectangles only.
  let sq = min(b.w, b.h)
  let x0 = (b.w - sq) div 2
  let y0 = min(b.h - sq, (b.h - sq) div 5)
  result = Bitmap(w: side, h: side, px: newSeq[uint32](side * side))
  let c = float(side) / 2
  for y in 0 ..< side:
    for x in 0 ..< side:
      let d = sqrt((float(x) + 0.5 - c) * (float(x) + 0.5 - c) + (float(y) + 0.5 - c) * (float(y) + 0.5 - c))
      let cover = clamp(c - d, 0.0, 1.0)           # (a pixel's worth of soft edge)
      if cover <= 0: continue
      # (the pixels this one covers, averaged)
      let (sx0, sx1) = (x0 + x * sq div side, max(x0 + x * sq div side + 1, x0 + (x + 1) * sq div side))
      let (sy0, sy1) = (y0 + y * sq div side, max(y0 + y * sq div side + 1, y0 + (y + 1) * sq div side))
      var r, g, bl, n = 0
      for yy in sy0 ..< min(sy1, b.h):
        for xx in sx0 ..< min(sx1, b.w):
          let p = b.px[yy * b.w + xx]
          r += int((p shr 16) and 255)
          g += int((p shr 8) and 255)
          bl += int(p and 255)
          inc n
      if n == 0: continue
      result.px[y * side + x] = (uint32(cover * 255) shl 24) or (uint32(r div n) shl 16) or (uint32(g div n) shl 8) or
                                uint32(bl div n)

var picMade: Table[string, Bitmap]       # a soft background, a round face: made once from the kit's picture

proc kitPicture(url: string; tw, th: int; fit: PictureFit; full = false): Bitmap =
  ## The kit's own pictures (`pictureBitmap`): fetched once into its cache, decoded at this size
  ## and packed on its workers, kept within a share of the device's memory; asked for until it
  ## comes (`keep`), a `memo` it is asked in made again when it does (0.99.16). `tw` x `th`: the
  ## size in the screen's pixels.
  let s = max(1, int(pxScale))
  pictureBitmap(url, max(1, tw div s), max(1, th div s), fit, full, keep = true)

proc logo(url: string; big = false; small = false; soft = false; face = false): Bitmap =
  ## A logo, a poster, a backdrop (`big`), a row's small logo (`small`), a soft picture for a
  ## background (`soft`), a person's round picture (`face`): nil until it is here, or when none came.
  if url.len < 8 or not url.startsWith("http"): return nil
  if soft or face:
    let key = url & (if soft: "#soft" else: "#face")
    if key in picMade: return picMade[key]
    # (made once from the kit's picture in full color: a tiny one made large and smooth; the
    # square at a portrait's top made round)
    let b = if soft: kitPicture(url, 28, 28, pfContain, full = true)
            else: kitPicture(url, 288, 288, pfContain, full = true)
    if b == nil or b.px.len < b.w * b.h: return nil
    if picMade.len > 160: picMade.clear()
    picMade[key] = if soft: softer(b, 8) else: roundFace(b, 144)
    inc viewGen
    return picMade[key]
  if big: kitPicture(url, 800, 460, pfContain)
  elif small: kitPicture(url, 104, 104, pfContain)
  else: kitPicture(url, posterW, posterW * 7 div 5, pfContain)

proc sideClip(r: Rect) =
  ## What follows cut to `r`'s sides only, its top and foot the page's own (2.0.9): a clip that
  ## moves with a scrolled page makes the page's commands other ones at every step, and the kit
  ## then draws the whole page again instead of moving its pixels; this one stays where it is.
  let c = clipRect()
  pushClip(rect(r.x, c.y, r.w, c.h))

proc coverDraw(r: Rect; b: Bitmap; loose = false) =
  ## A picture filling `r`, cut to its shape. 2.0.9, for a page that scrolls smoothly (see
  ## `sideClip`): of nearly `r`'s shape -- a poster in a poster's place --, or `loose` (a soft
  ## one behind something), it is drawn into `r` as it is, no clip; wider than `r`, cut at its
  ## sides only; only one much taller than `r` is clipped to it.
  let k = max(r.w / b.w, r.h / b.h)
  let (w, h) = (int(b.w.float * k), int(b.h.float * k))
  if loose or (w * 100 <= r.w * 110 and h * 100 <= r.h * 110):
    drawBitmap(r, b)
  elif h <= r.h + 1:
    sideClip(r)
    drawBitmap(rect(r.x + (r.w - w) div 2, r.y, w, r.h), b)
    popClip()
  else:
    pushClip(r)
    drawBitmap(rect(r.x + (r.w - w) div 2, r.y + (r.h - h) div 2, w, h), b)
    popClip()



proc canProbe(c: Chan): bool =
  ## (an M3U list's HLS channel: an account's or a portal's is never asked ahead -- each ask
  ## would count as a connection of the account)
  hasCur() and sources[srcIdxOf(c)].kind in {skM3u, skFile} and isHls(c.url)

proc probe(c: Chan; always = false) =
  ## A channel asked for ahead, once a session: is it there, which quality to start with.
  if not canProbe(c) or c.url in probed or (not always and (not optProbe or probeJobs.len >= 4)): return
  if probeJobs.len >= 8: return
  probed.incl c.url
  let (url, light) = (c.url, optLight)
  probeJobs[url] = job(proc (): Probe {.gcsafe.} = probeHls(url, light))

proc pollProbes() =
  var ended: seq[string]
  for url, j in probeJobs:
    if j.ended: ended.add url
  for url in ended:
    let j = probeJobs[url]
    probeJobs.del(url)
    if not j.done: continue
    if j.value.alive: anyAlive = true
    if not j.value.alive:
      # (no answer at all while nothing else answered either: the device may be offline -- not marked)
      if j.value.answered or anyAlive: dead.incl url
      else: probed.excl url
    elif j.value.variant.len > 0:
      variants[url] = j.value.variant
      if variants.len > 400:
        for k in variants.keys:
          variants.del(k)
          break
      # (kept, not drawn -- a card shows none of it, 0.99.34's examples: `markDirty` made every card
      # on the page drawn again each time a probe answered, as the list scrolled -- 10 ms frames)
      dirty = true
  if ended.len > 0: ui.redraw = true
