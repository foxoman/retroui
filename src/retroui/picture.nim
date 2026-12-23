## Pictures in long lists (0.97): a photo, a face, a poster -- from a file or a web address --
## loaded only when it comes near the screen, decoded on the workers at the size it is drawn
## (a JPEG at a half, a quarter or an eighth of its pixels when that is enough), kept while it
## is used and let go first when it is not, dropped from the queue when it is scrolled away
## before its turn. Until it is there its place shimmers; nothing moves when it comes.
##
## .. code-block:: nim
##   import retroui, retroui/[feed, picture]
##   for i in feed(posts.len, news):
##     label posts[i].author, bold = true
##     picture(posts[i].photo, h = dp(220))                       # (the column's width, 220 tall)
##     picture(posts[i].photo, 64, 64, dark = posts[i].photoNight, round = true)
##
## - The screen after the one in view is loaded ahead (a `feed` runs its rows), the rest not at all.
## - `fit`: `pfCover` (the default) fills the place, its middle kept; `pfContain` shows all of it.
## - `dark`: the picture to show under a dark color scheme (a logo, a diagram drawn for one) --
##   the kit never dims or tints photos itself in dark schemes.
## - What is kept: `pictureBudget` bytes of decoded pixels (a share of the device's memory),
##   the least recently drawn let go first; all of it when the device runs short of memory.
## - A web address is downloaded once into the kit's cache folder (`retroui/assetfetch`); a server
##   that does not answer is given up on after `pictureFetchTimeoutSec` (8 s), its place shows it
##   failed (0.99.7) -- tried once more first, `pictureTryAgainMs` after, when it stalled or was
##   cut off (0.99.43).
## - (0.99.43) The looks of a picture's place while it comes and when it could not be had are the
##   app's with `pictureLoadingLook` and `pictureFailedLook`.
## - (0.99.7) A photo is packed to two bytes a pixel on the worker that decoded it, not on the
##   thread that draws; at most `picturesPerFrame` new ones are taken in a frame (six in one frame
##   cost a tablet 25 ms), the rest in the next.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[tables, strutils, sets, hashes]
import core, gfx, widgets, modern, background, lru, assetfetch, memwatch, nerdicons, frameprof
import systemimage   # (the system's own JPEG decoder where it has one: `systemJpegDecoder`)
import media

template th: untyped = ui.theme

type
  PictureFit* = enum
    pfCover      ## fills its place, cut to it (its middle kept)
    pfContain    ## all of it, as big as fits, in the middle of its place
    pfTop        ## (0.99.9) fills its place, cut round its upper third: a face in a portrait, a
                 ## poster's title, a wide backdrop out of a tall poster

  PicKey = tuple[src: string; w, h: int; cover: bool; upper, full: bool]

  Want = object
    ticket: int          # (the decode asked for, 0: none yet)
    fetching: bool       # (a web address: downloading)
    file: string         # (... where it came)
    seen: int            # (the frame it was last drawn or near)
    failed: bool
    keep: bool           # (0.99.16: asked for once -- in a memo's code, `keep = true` --: kept asked for)
    error: string        # (0.99.16: why it failed)
    againAt: int         # (0.99.43: a stalled download tried again then -- `ui.now`; 0 none)

const
  PictureGroup = 970_101     ## (the workers' group of these decodes)
  FetchGroup = 970_102       ## (... and of these downloads)

var
  pictureBudget* = when defined(android) or defined(ios): cacheBudget(0.02, 24 shl 20, 96 shl 20)
                    else: cacheBudget(0.04, 24 shl 20, 256 shl 20)
    ## How many bytes of decoded pictures `picture` keeps (a share of the device's memory): on a
    ## phone or a tablet 2%, at most 96 MB (0.99.21; 4% and 256 MB before -- a long scroll through
    ## posters grew an app past what the system leaves an app in the background), elsewhere 4%,
    ## at most 256 MB.
  kept = initLru[PicKey, Bitmap](100_000)
  keptBytes = 0'i64
  lastOf: Table[string, PicKey]        # (the last size each picture was kept at: shown while another comes)
  wants: Table[PicKey, Want]
  urls: Table[string, string]          # (a web address -> the file it came into)
  hooked = false
  picturesMade = 0
  handedOut: HashSet[pointer]          # (0.99.11: given to the app -- `pictureBitmap` --: its pixels kept)
  errors: Table[string, string]        # (0.99.16: why a picture failed, by its address or file)
  failedCount = 0
  failedWhy: CountTable[string]        # (0.99.17: ... how many failed for each reason: the report's)
  slots: Table[uint64, tuple[which: string; k: PicKey; fit: PictureFit; round: bool]]
    # (0.99.16: what a memo's code asked for that had not come -- `memoNote`)

var
  picturesPerFrame* = 2
    ## (0.99.7) How many decoded pictures are taken in a frame at most: the rest the next frames.
  pictureFetchTimeoutSec* = 8
    ## (0.99.7) How long a picture's download may take before it is given up on (a poster server
    ## that does not answer held every place for a minute).
  arrived: seq[tuple[key: PicKey; b: Bitmap]]   # (decoded, waiting to be taken in: `picturesPerFrame`)

var
  pictureTryAgainMs* = 2000
    ## (0.99.43) A picture whose download stalled or was cut off -- timed out, refused, the
    ## server's 5xx -- is tried once more this long after (0: not again); one that is not there
    ## (404) or not a picture is not.
  pictureLoadingLook*: proc (r: Rect; radius: float) {.nimcall.}
    ## (0.99.43) The place of a picture not come yet, drawn by the app -- its own colour, a
    ## blurred thumbnail, a logo -- in place of the shimmer (nil); `radius` its corners (-1: none,
    ## a round picture's half its side).
  pictureFailedLook*: proc (r: Rect; src, why: string) {.nimcall.}
    ## (0.99.43) The place of a picture that could not be had, drawn by the app -- a poster's title
    ## on its colour, an initial for a face -- in place of the kit's picture sign (nil); `why` as
    ## `pictureError` says it.
  retried: HashSet[string]   # (0.99.43: the addresses tried again once)

var compactPictures* = true
  ## Opaque photos kept in two bytes a pixel (`bfRgb565`, 0.99.1): half the memory, colors
  ## rounded to 5 and 6 bits (a smooth sky may show steps); false: four bytes, as before.

proc picturesDecoded*(): int = picturesMade
  ## How many pictures `picture` had decoded since the program started: one scrolled back to that
  ## was kept costs none (0.97).

proc picturesFailed*(): int = failedCount
  ## (0.99.16) How many pictures could not be had since the program started (a download that
  ## failed, a file that is not a picture): `pictureError` says why.

proc picturesFailedText*(): string =
  ## (0.99.17) The pictures that failed since the program started, by why, the most first:
  ## `34 -- "HTTP 404, img.example.org": 30, "timed out, ktv.im": 4` -- "" when none did (0.99.18:
  ## by kind and server, `failKind`). The frame report has it as its
  ## line "pictures that failed" (`frameReportText`).
  if failedCount == 0: return ""
  var why = failedWhy
  why.sort()
  result = $failedCount & " --"
  var n = 0
  for w, c in why:
    if n == 6:
      result.add ", ..."
      break
    result.add (if n == 0: " \"" else: ", \"") & w & "\": " & $c
    inc n

proc pictureError*(src: string): string = errors.getOrDefault(src)
  ## (0.99.16) Why the picture `src` (a file or a web address) could not be had, at any size --
  ## the download's own words ("HTTP 404", "timed out", "could not write the cache") or "not a
  ## picture it can read"; "" when it did not fail.

proc failKind*(why, src: string): string =
  ## (0.99.18) A failure as the report counts it: its kind and the server's name -- "timed out,
  ## ktv.im" -- not the download's own words, which name the ports and addresses of each try
  ## (Ramsa TV's five timeouts were five lines). Kinds: timed out, refused, no such host, TLS,
  ## HTTP N, not a picture; else the words up to their first parenthesis.
  let w = why.toLowerAscii
  var kind =
    if "timed out" in w or "timeout" in w or (" after " in w and w.endsWith("ms")): "timed out"
    elif "refused" in w: "refused"
    elif "unable to resolve" in w or "unknownhost" in w or "no address associated" in w or
         "name or service not known" in w or "could not resolve" in w or "no such host" in w or
         "nodename nor servname" in w: "no such host"
    elif "ssl" in w or "tls" in w or "certificate" in w or "handshake" in w: "TLS"
    elif "not a picture" in w: "not a picture"
    else: ""
  if kind.len == 0:
    let at = w.find("http ")
    if at >= 0:
      var e = at + 5
      while e < w.len and w[e] in Digits: inc e
      if e > at + 5: kind = "HTTP " & w[at + 5 ..< e]
  if kind.len == 0:
    kind = why.strip
    let p = kind.find('(')
    if p > 0: kind = kind[0 ..< p].strip
    if kind.len > 48: kind = kind[0 ..< 48] & "..."
  # (the server: a web address's host, no port)
  var host = ""
  let s = src.find("://")
  if s > 0:
    var e = s + 3
    while e < src.len and src[e] notin {'/', ':', '?', '#'}: inc e
    host = src[s + 3 ..< e]
    let at = host.rfind('@')
    if at >= 0: host = host[at + 1 .. ^1]
  if host.len > 0: kind & ", " & host else: kind

proc failWith(k: PicKey; why: string) =
  wants.withValue(k, w):
    w.failed = true
    w.error = why
  if errors.len > 512: errors.clear()           # (a bounded note)
  errors[k.src] = why
  inc failedCount
  # (0.99.17: the report says why they failed, the reasons counted -- Ramsa TV's 34 had to be
  # found one by one. 0.99.18: by kind and server, `failKind`)
  let kind = failKind(why, k.src)
  if failedWhy.len < 64 or kind in failedWhy: failedWhy.inc kind
  else: failedWhy.inc "other reasons"
  setReportFact("pictures that failed", picturesFailedText())

proc keptPictureBytes*(): int64 = keptBytes
  ## The bytes of decoded pictures `picture` keeps now.

memoryFactsMore.add proc (): seq[(string, string)] {.nimcall.} =
  # (0.99.15: in `memoryFacts`)
  result.add ("the pictures kept (retroui/picture)",
              formatFloat(float(keptPictureBytes()) / 1048576, ffDecimal, 1) & " MB")

proc trimTo(budget: int64) =
  while keptBytes > budget and kept.len > 0:
    let (k, b) = kept.popOldest()
    if b.pixelsReady: keptBytes -= int64(bitmapBytes(b))   # (one the GPU held alone: counted off then)
    handedOut.excl cast[pointer](b)
    if lastOf.getOrDefault(k.src) == k: lastOf.del k.src

proc dropPictures*() =
  ## Every decoded picture let go (they are decoded again as they are drawn).
  trimTo(0)

proc takeIn(key: PicKey; b: Bitmap) =
  if kept.len > 0 and kept.lookup(key) != nil: return
  discard kept.put(key, b)
  keptBytes += int64(bitmapBytes(b))
  lastOf[key.src] = key
  trimTo(pictureBudget)

proc takeArrived() =
  ## (0.99.7: the pictures decoded since, `picturesPerFrame` of them taken in this frame -- each one
  ## new is a texture sent and its place drawn; the rest in the next frames)
  if arrived.len == 0: return
  let n = min(arrived.len, max(1, picturesPerFrame))
  for i in 0 ..< n: takeIn(arrived[i].key, arrived[i].b)
  arrived = arrived[n .. ^1]
  ui.redraw = true
  if arrived.len > 0: wakeIn(1)

proc endOfFrame() =
  ## (asked for, not started, and neither seen nor near for two frames: dropped from the queue)
  var gone: seq[PicKey]
  var tickets: seq[int]
  for k, w in wants:
    if w.seen < ui.frameNo - 1 and not w.failed and not w.keep:
      if w.ticket != 0: tickets.add w.ticket
      elif not w.fetching: gone.add k
  for k in gone: wants.del k
  for t in tickets: discard cancelTask(t)     # (its callback takes it out of `wants`)
  if wants.len > 0: fetchPump()

proc slotHook(token: uint64; r: Rect; wait: bool): bool {.nimcall.}

proc hook() =
  if hooked: return
  hooked = true
  memoSlotHook = slotHook
  endFrameHooks.add endOfFrame
  beginFrameHooks.add takeArrived
  nameFrameHook(takeArrived, "pictures decoded, taken in")   # (0.99.36: the frame report names it)
  idlePollers.add proc (): bool =
    fetchPump()
    false
  onMemoryPressure(proc (level: MemoryPressure) =
    trimTo(if level == mpCritical: 0'i64 else: pictureBudget div 2))
  fetchHook(FetchGroup, proc (r: FetchResult) =
    if r.path.len > 0: urls[r.url] = r.path
    var failedKeys: seq[PicKey]
    # (0.99.43: one that stalled or was cut off tried once more, a moment later)
    let why = if r.error.len > 0: r.error else: "the download failed"
    let kind = failKind(why, r.url)
    let again = r.path.len == 0 and pictureTryAgainMs > 0 and r.url notin retried and
                (kind.startsWith("timed out") or kind.startsWith("refused") or kind.startsWith("HTTP 5") or
                 "cut off" in why or "reset" in why or kind.startsWith("the download failed"))
    if again: retried.incl r.url
    for k, w in wants.mpairs:
      if k.src == r.url and w.fetching:
        w.fetching = false
        if r.path.len > 0: w.file = r.path
        elif again: w.againAt = ui.now + pictureTryAgainMs
        else: failedKeys.add k
    for k in failedKeys: failWith(k, why)
    if again: wakeIn(pictureTryAgainMs)
    ui.redraw = true)

proc ask(k: PicKey; file: string; priority: int) =
  let key = k
  # (0.99.1: a photo with nothing see-through kept in two bytes a pixel -- half the memory, twice
  # the pictures in the same budget; 0.99.7: packed on the worker; 0.99.9: one asked for in full
  # color kept in four)
  wants[k].ticket = pictureAsync(file, k.w, k.h, priority = priority, group = PictureGroup,
                                 cover = k.cover, compact = compactPictures and not k.full,
                                 upper = k.upper,
                                 onDone = proc (r: var TaskResult) =
    if r.cancelled:
      wants.del key
      return
    let why = r.error
    var b = toBitmap(move r)
    if b == nil:
      failWith(key, if why.len > 0: why else: "not a picture it can read")
      return
    wants.del key
    inc picturesMade
    if b.format == bfArgb32:
      b.opaque = true
      for p in b.px:
        if (p shr 24) != 255:
          b.opaque = false
          break
    arrived.add (key, b)
    ui.redraw = true)

proc darkScheme(): bool {.inline.} = lumaOfColor(th.window) < 128

proc want(which: string; k: PicKey; near, seen: bool; keep = false) =
  ## (the picture `k` asked of the workers -- a web address downloaded first --, unless it is
  ## on its way, failed, or neither near nor seen)
  if not near: return
  for a in arrived:
    if a.key == k: return            # (decoded, to be taken in at the next frame)
  var w = wants.getOrDefault(k)
  w.seen = ui.frameNo
  if keep: w.keep = true
  wants[k] = w
  if w.failed or w.ticket != 0 or w.fetching: return
  if w.againAt > 0:
    # (0.99.43: its download stalled: asked again once its moment comes)
    if ui.now < w.againAt:
      wakeIn(w.againAt - ui.now)
      return
    wants[k].againAt = 0
  let web = which.startsWith("http://") or which.startsWith("https://")
  var file = if web: urls.getOrDefault(which) else: which
  if web and file.len == 0:
    wants[k].fetching = true
    discard fetchAsync(which, group = FetchGroup, priority = (if seen: 10 else: 0),
                       timeoutSec = pictureFetchTimeoutSec)
    return
  ask(k, file, if seen: 10 else: 0)

proc keyOf(src: string; w, h: int; fit: PictureFit; full: bool): PicKey =
  let s = max(1, pxScale)
  (src, w * s, h * s, fit != pfContain, fit == pfTop, full)

proc tokenOf(k: PicKey; round: bool): uint64 = cast[uint64](hash(k) !& hash(round))

proc noteSlot(t: uint64; which: string; k: PicKey; fit: PictureFit; round: bool) =
  if slots.len > 16384: slots.clear()          # (memos forgotten long ago: their code runs again)
  slots[t] = (which, k, fit, round)

proc pictureBitmap*(src: string; w, h: int; fit = pfCover; fullColor = false;
                    keep = false): Bitmap =
  ## (0.99.4) The picture in the file or at the web address `src` as `picture` has it for a place
  ## of `w` x `h` logical pixels -- decoded at that size on the workers, a web one downloaded once
  ## into the kit's cache folder, kept within `pictureBudget` --, for drawing of the app's own;
  ## nil while it comes (asked for now: call it each frame it is wanted). `fullColor` (0.99.9):
  ## kept in four bytes a pixel whatever `compactPictures` says -- a backdrop's smooth sky, a
  ## gradient that would show steps in two. (0.99.16) `keep`: asked for until it comes, though
  ## not asked again (one not asked for in two frames is let go of). In a `memo`'s code it is
  ## kept asked for by itself, and the memo's code runs again once it comes.
  if src.len == 0 or w <= 0 or h <= 0: return nil
  hook()
  let k = keyOf(src, w, h, fit, fullColor)
  let got = kept.lookup(k)
  if got != nil and got[].pixelsReady:
    handedOut.incl cast[pointer](got[])     # (its pixels the app's to read: kept)
    return got[]
  if got != nil: kept.del k                 # (held by the GPU alone: decoded again, for the app)
  if not wants.getOrDefault(k).failed:
    let t = tokenOf(k, false)
    if memoNote(t, Rect(), true): noteSlot(t, src, k, fit, false)
  want(src, k, true, true, keep)

proc pictureBitmap*(src: string; place: Rect; fit = pfCover; fullColor = false;
                    keep = false): Bitmap =
  ## (0.99.9) `pictureBitmap` for a place: its size `place`'s.
  pictureBitmap(src, place.w, place.h, fit, fullColor, keep)

proc pictureFailed*(src: string; w, h: int; fit = pfCover; fullColor = false): bool =
  ## (0.99.4) The picture `src` of `pictureBitmap` could not be had (no such file, not a picture,
  ## the download failed): why, `pictureError`.
  wants.getOrDefault(keyOf(src, w, h, fit, fullColor)).failed

proc showPic(b: Bitmap; r: Rect; fit: PictureFit; round: bool) =
  # (a module's proc, not a closure made each time a picture is drawn: 0.99.16)
  var at = r
  if fit == pfContain and b.w > 0 and b.h > 0:
    let q = min(r.w / b.w, r.h / b.h)
    let dw = max(1, int(float(b.w) * q))
    let dh = max(1, int(float(b.h) * q))
    at = rect(r.x + (r.w - dw) div 2, r.y + (r.h - dh) div 2, dw, dh)
  if round:
    drawBitmapRound(b, float(at.x) + float(at.w) / 2, float(at.y) + float(at.h) / 2,
                    float(min(at.w, at.h)) / 2)
  else: drawBitmap(at, b)

proc drawAt(r: Rect; which: string; k: PicKey; fit: PictureFit; round: bool): bool =
  ## (`pictureAt`'s drawing: the picture, another size of it, its shimmer or its failed sign)
  let clip = clipRect()
  let seen = intersect(r, clip)
  let radius = if round: float(min(r.w, r.h)) / 2 else: -1.0
  let got = kept.lookup(k)
  if got != nil and not got[].pixelsReady and not gpuHolds(got[]):
    kept.del k                  # (0.99.11: its pixels let go of, the GPU's copy gone too: decoded again)
  elif got != nil:
    let b = got[]
    if seen.w > 0: showPic(b, r, fit, round)
    if not round and b.pixelsReady and drawnWithGpu() and gpuHolds(b) and cast[pointer](b) notin handedOut:
      # (0.99.11: drawn from the GPU's texture: the CPU's copy let go of -- one copy of a poster,
      # not two; decoded again if the GPU lets its texture go)
      keptBytes -= int64(bitmapBytes(b))
      releasePixels(b)
    return true
  # (near enough to load: in view, or within a screen of it -- the rows a feed runs ahead)
  let near = r.y < clip.y + 2 * clip.h and r.y + r.h > clip.y - clip.h and
             r.x < clip.x + 2 * clip.w and r.x + r.w > clip.x - clip.w
  if seen.w > 0:
    # (another size of it kept -- the window grew --: shown until this one comes)
    let other = lastOf.getOrDefault(which)
    let o = if other.src.len > 0: kept.lookup(other) else: nil
    if o != nil: showPic(o[], r, fit, round)
    else:
      let failed = wants.getOrDefault(k).failed
      if failed and pictureFailedLook != nil: pictureFailedLook(r, which, errors.getOrDefault(which))
      elif failed:
        fill(r, mixColor(th.window, th.text, if darkScheme(): 0.12 else: 0.07))
        let g = nfImage
        text(r.x + (r.w - textWidth(g)) div 2, r.y + (r.h - FontH) div 2, g, secondaryText())
      elif pictureLoadingLook != nil: pictureLoadingLook(r, radius)
      else: shimmer(r, radius)
  want(which, k, near, seen.w > 0)

proc slotHook(token: uint64; r: Rect; wait: bool): bool {.nimcall.} =
  ## (a memo drawn again: what its code asked for that had not come -- `memoNote`)
  let s = slots.getOrDefault(token)
  if s.which.len == 0: return wait              # (forgotten: its code runs again)
  if wait:
    if kept.lookup(s.k) != nil or wants.getOrDefault(s.k).failed: return true
    want(s.which, s.k, true, true)               # (kept asked for while the memo is drawn)
    false
  else:
    discard drawAt(r, s.which, s.k, s.fit, s.round)
    false

var pkNow: PicKey   # (pictureAt's key: written in place, its text's room kept -- none made each frame, 0.99.20)

proc pictureOfAt(r: Rect; which: string; fit: PictureFit; round, fullColor: bool): bool =
  ## (`pictureAt` of the one it shows: not a copy of it chosen between `src` and `dark`)
  if which.len == 0 or r.w <= 0 or r.h <= 0: return false
  hook()
  let s = max(1, pxScale)           # (as `keyOf`)
  pkNow.src = which
  pkNow.w = r.w * s
  pkNow.h = r.h * s
  pkNow.cover = fit != pfContain
  pkNow.upper = fit == pfTop
  pkNow.full = fullColor
  let got = kept.lookup(pkNow)
  if got == nil or (not got[].pixelsReady and not gpuHolds(got[])):
    let t = tokenOf(pkNow, round)
    if memoNote(t, r, false):
      noteSlot(t, which, pkNow, fit, round)
      return false
  drawAt(r, which, pkNow, fit, round)

proc pictureAt*(r: Rect; src: string; fit = pfCover; round = false; dark = "";
                fullColor = false): bool {.discardable.} =
  ## (0.99.4) `picture` in `r`, not laid out -- a poster on a shelf, a backdrop, a face in a card
  ## of the app's own: loaded when it comes near the screen, its place shimmering until it is
  ## there (a picture's sign where it cannot be had); true when it is shown. `fullColor`: as
  ## `pictureBitmap`'s. (0.99.16) In a `memo`'s code, one not come yet is drawn into its place
  ## each time the memo is drawn: the memo's code does not run again when it comes.
  if dark.len > 0 and darkScheme(): pictureOfAt(r, dark, fit, round, fullColor)
  else: pictureOfAt(r, src, fit, round, fullColor)

proc picture*(src: string; w = 0; h = 0; dark = ""; fit = pfCover; round = false;
              ratio = 0.0; fullColor = false): Rect {.discardable.} =
  ## The picture in the file or at the web address `src`, `w` x `h` logical pixels (`w` 0: the
  ## column's width; `h` 0: `w` divided by `ratio`, else three quarters of `w`); where it was
  ## put. `dark`: the one to show under a dark color scheme. `round`: in a circle (a face).
  ## Not laid out -- a place of the app's own --: `pictureAt`; for drawing of its own:
  ## `pictureBitmap`.
  let ww = if w > 0: w else: available()
  let hh = if h > 0: h elif ratio > 0: max(1, int(float(ww) / ratio)) else: ww * 3 div 4
  let r = place(ww, hh, fill = w <= 0)
  result = r
  ui.lastId = 0
  ui.lastRect = r
  discard pictureAt(r, src, fit, round, dark, fullColor)

# ---- videos in a list: only the most seen plays -----------------------------------------------------

type ListVideo = object
  seen: float          # (how much of it is in view, this frame: 0..1)
  frame: int           # (the frame it was last drawn in)
  pos: int             # (where it was when it stopped, ms)
  open: bool           # (its player made: the one that plays)
  order: int           # (drawn as the how manyth this frame: of two as much in view, the first plays)

var
  listVideos: Table[string, ListVideo]
  listChosen: string             # (the one that plays: the most seen last frame, half of it at least)
  listDrawn: tuple[frame, n: int]
  listHooked = false

proc listVideoEnd() =
  ## (after a frame: the most seen of the videos drawn plays; another that played stops where it
  ## is, its player let go -- only one decoder at a time)
  var best = ""
  var most = 0.5
  var first = high(int)
  for k, v in listVideos:
    if v.frame == ui.frameNo and (v.seen > most + 0.001 or (v.seen >= most - 0.001 and v.order < first)):
      best = k
      most = max(most, v.seen)
      first = v.order
  if best != listChosen:
    if listChosen.len > 0:
      listVideos.withValue(listChosen, v):
        if v.open:
          closeVideo(listChosen)
          v.open = false
    listChosen = best
    ui.redraw = true
  var gone: seq[string]
  for k, v in listVideos:
    if v.frame < ui.frameNo - 600 and not v.open: gone.add k     # (long out of sight: forgotten)
  for k in gone: listVideos.del k

proc listVideoPlaying*(): string = listChosen
  ## The `listVideo` playing now (its key), "" none.

proc listVideo*(path: string; h = 0; key = ""; muted = true; ratio = 16 / 9): VideoEvent {.discardable.} =
  ## A video in a feed or a list (0.97): only the one most in view plays -- at least half of it --,
  ## `muted` unless the app says; the others show a still picture of it and have no player; one
  ## scrolled away stops where it is, its player let go, and goes on from there when it is the
  ## one most in view again. `h` 0: the column's width over `ratio`. `key` tells the same video
  ## in two places apart.
  let k = if key.len > 0: key else: path
  if not listHooked:
    listHooked = true
    endFrameHooks.add listVideoEnd
  let ww = available()
  let hh = if h > 0: h else: max(1, int(float(ww) / ratio))
  let r = place(0, hh, fill = true)
  let s = intersect(r, clipRect())
  var v = listVideos.getOrDefault(k)
  v.seen = if r.w > 0 and r.h > 0: float(s.w * s.h) / float(r.w * r.h) else: 0
  v.frame = ui.frameNo
  if listDrawn.frame != ui.frameNo: listDrawn = (ui.frameNo, 0)
  inc listDrawn.n
  v.order = listDrawn.n
  if k == listChosen and s.w > 0:
    pushFrame(r)
    let fresh = not v.open
    if fresh and v.pos > 0: seekVideo(k, v.pos)
    result = videoView(path, height = hh, autoplay = true, controls = false, key = k)
    discard popFrame()
    if fresh:
      setPlayerVolume(k, if muted: 0.0 else: 1.0)
      playVideo(k, true)
    v.open = true
    if result.positionMs > 0: v.pos = result.positionMs
    if result.ended: v.pos = 0
  else:
    if v.open:
      closeVideo(k)
      v.open = false
    # (a still of it -- decoded on the workers where a video's picture can be --, the play mark)
    pushFrame(r)
    discard picture(path, h = hh)
    discard popFrame()
    if s.w > 0:
      let d = min(r.h div 4, dp(44))
      disc(float(r.x + r.w div 2), float(r.y + r.h div 2), float(d) / 2, color(0, 0, 0, 140))
      text(r.x + (r.w - textWidth("▶")) div 2, r.y + (r.h - FontH) div 2, "▶", color(255, 255, 255))
  listVideos[k] = v
