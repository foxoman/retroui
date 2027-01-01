## An animated picture read one picture at a time (0.99.62): GIF, WebP and APNG, the one that is shown in memory and no other --
## a sticker of 200 pictures of 800 x 600 takes 2 MB, where all of them at once (`gifFrames`, `decodeWebpFrames`,
## `decodeApng`) take 380.
##
## .. code-block:: nim
##   let a = openAnimated(readFile("sticker.webp"))       # nil: not one of these, or a still picture
##   while a.next():                                       # the next picture; after the last the first again, as it says
##     draw(a.picture, a.delayMs)
##
## In a window `animation(a)` (`retroui/media`) plays it, each picture read as it is due.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import gfx, mediagif, gifanim, webp, apng
from jpeg import exifTurned

type
  AnimatedKind* = enum
    ## What kind of file it is.
    akGif, akWebp, akApng
  Animated* = ref object
    ## An animated picture, open (`openAnimated`).
    kind*: AnimatedKind
    w*, h*: int            ## its size, as it is shown
    frames*: int           ## how many pictures it has
    loops*: int            ## how many times it plays (0: for ever)
    picture*: Bitmap       ## the picture now, whole (nil before the first): changed by `next`, so copy what you keep
    index*: int            ## which one it is, 0 .. `frames` - 1 (-1 before the first)
    delayMs*: int          ## how long it shows, ms: 100 where the file says 10 or less, as browsers show it
    fileDelayMs*: int      ## ... as the file says it
    round*: int            ## which time it plays now, from 0
    error*: string         ## a picture was damaged: it ends there ("" else)
    gif: GifReader
    webp: WebpReader
    apng: ApngReader
    dueAt*: int            ## (`animation`'s: when the next one is due, `ui.now`'s milliseconds; 0 not started)
    heldAt*: int           ## (... since when it is held still; 0 not)

proc openAnimated*(data: sink string; stills = false): Animated =
  ## The animated picture in `data` -- a GIF, a WebP, an APNG --, before its first: `next` gives that. nil when it is none
  ## of these, is damaged, or has one picture alone (`stills`: that too).
  result = nil
  try:
    if isGif(data):
      let n = gifPictures(data)
      let loop = gifLoop(data)
      if n < 1 or (n == 1 and not stills): return nil
      let r = openGif(data)        # (before the object: one that raises in the middle of it leaves it behind)
      result = Animated(kind: akGif, frames: n, loops: (if loop < 0: 1 elif loop == 0: 0 else: loop + 1), gif: r)
      result.w = r.w
      result.h = r.h
    elif isWebp(data):
      let r = openWebp(data)
      if r.pictures < 2 and not stills: return nil
      result = Animated(kind: akWebp, frames: r.pictures, loops: r.loops, webp: r)
      let side = r.turn in 5 .. 8
      result.w = if side: r.h else: r.w
      result.h = if side: r.w else: r.h
    elif isApng(data):
      let loop = apngLoop(data)
      let r = openApng(data)
      if r.pictures < 2 and not stills: return nil
      result = Animated(kind: akApng, frames: r.pictures, loops: max(0, loop), apng: r)
      result.w = r.w
      result.h = r.h
    if result != nil: result.index = -1
  except CatchableError:
    result = nil

proc rewind*(a: Animated) =
  ## Back to before its first picture, its first time; `picture` stays as it is until `next`.
  if a == nil: return
  a.index = -1
  a.round = 0
  a.error = ""
  a.dueAt = 0

proc start(a: Animated) =
  # (from its first picture)
  case a.kind
  of akGif: a.gif.rewindGif()
  of akWebp: a.webp.rewindWebp()
  of akApng: a.apng.rewindApng()

proc next*(a: Animated): bool =
  ## Its next picture into `picture`; after the last the first again, as many times as the file says. false: it has played
  ## to its end, or a picture is damaged (`error`) -- `picture` stays the last one.
  if a == nil or a.error.len > 0: return false
  template step(r, body: untyped): bool =
    # (the picture's pixels lent to the reader, which changes them for the next one: none copied)
    block:
      if a.picture != nil and a.picture.w == r.w and a.picture.h == r.h: r.canvas = move a.picture.px
      if a.index < 0: start(a)
      var got = false
      try: got = body
      finally:
        if a.picture == nil or a.picture.w != r.w or a.picture.h != r.h:
          a.picture = newBitmap(0, 0)
          a.picture.w = r.w
          a.picture.h = r.h
        if r.canvas.len == r.w * r.h: a.picture.px = move r.canvas
        else: a.picture.px = newSeq[uint32](r.w * r.h)
      got
  for turn in 0 .. 1:
    try:
      var got = false
      let more = a.index < 0 or a.index + 1 < a.frames     # (past its last none is asked, so it stays as it is)
      if more:
        case a.kind
        of akGif:
          got = step(a.gif, a.gif.nextGif())
          if got: a.fileDelayMs = a.gif.given
        of akWebp:
          if a.webp.turn > 1:
            if a.index < 0: start(a)
            got = a.webp.nextWebp()
            if got:
              let b = newBitmap(a.webp.w, a.webp.h)
              b.px = a.webp.canvas
              a.picture = exifTurned(b, a.webp.turn)
          else: got = step(a.webp, a.webp.nextWebp())
          if got: a.fileDelayMs = a.webp.delayMs
        of akApng:
          got = step(a.apng, a.apng.nextApng())
          if got: a.fileDelayMs = a.apng.delayMs
      if got:
        inc a.index
        a.delayMs = if a.fileDelayMs <= 10: 100 else: a.fileDelayMs
        a.picture.changed()
        return true
    except CatchableError as e:
      a.error = e.msg
      if a.picture != nil: a.picture.changed()
      return false
    # (the last one shown: again from the first, or that was it)
    if a.index < 0 or (a.loops > 0 and a.round + 1 >= a.loops) or a.frames < 2: return false
    inc a.round
    a.index = -1
  false
