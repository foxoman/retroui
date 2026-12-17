## Animated SVG in the layout (0.99.34): an SVG file's SMIL animation -- `<animate>`, `<set>`,
## `<animateTransform>`, `<animateMotion>` -- played as the browsers play it, each frame drawn by
## the kit's own SVG reader at the screen's resolution.
##
## .. code-block:: nim
##   import retroui, retroui/svganim
##   let spinner = readSvgAnimation("loading.svg")       # nil: no animation in it
##   app "Hello", 200, 200:
##     svgAnimation(spinner, 64, 64)                       # plays, again and again
##
## Frames are asked only while it is on the screen and playing; with less movement asked, its
## first frame stays. What it does not play: CSS animations (@keyframes), and animations begun by a
## click or by another's end.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, tables, monotimes, times, math, hashes]
import core, gfx, motion, svgimport
import uirelays/coords
export svgimport.SvgAnimation, svgimport.parseSvgAnimation, svgimport.svgFrame

proc readSvgAnimation*(path: string): SvgAnimation =
  ## The animation of the SVG file at `path`; nil when it cannot be read or has none (show it as
  ## a still: `picture`). Its pictures named by a file are read beside it.
  try: parseSvgAnimation(readFile(path), path.parentDir)
  except IOError, OSError: nil

var played: Table[Id, MonoTime]
var drawn: Table[Id, tuple[t: float; w, h: int; b: Bitmap]]

proc svgAnimationTime*(id: Id; a: SvgAnimation; playing = true; loop = true): float =
  ## The time, seconds, `svgAnimation` of id `id` shows now.
  if a == nil: return 0
  if reducedMotion() or not playing:
    played.del id
    return 0
  let now = getMonoTime()
  let t0 = played.mgetOrPut(id, now)
  let t = (now - t0).inMicroseconds.float / 1e6
  if loop and a.duration > 0 and a.duration < Inf: t mod a.duration else: t

proc svgAnimationAt*(id: Id; a: SvgAnimation; w, h: int; playing = true; loop = true): Rect {.discardable.} =
  ## `svgAnimation` of your own id (`idOf`).
  let r = place(w, h)
  result = r
  if a == nil: return
  let t = svgAnimationTime(id, a, playing, loop)
  let pw = max(1, r.w * pxScale)
  let ph = max(1, r.h * pxScale)
  let kept = drawn.getOrDefault(id)
  var b = kept.b
  if b == nil or kept.t != t or kept.w != pw or kept.h != ph:
    b = rasterizeSvg(svgFrame(a, t), pw, ph)
    drawn[id] = (t, pw, ph, b)
  if b != nil: drawBitmap(r, b)
  let still = reducedMotion() or not playing or (not loop and t >= a.duration)
  if not still: wakeInShown(r, 16, "an SVG animation")

template svgAnimation*(a: SvgAnimation; w, h: int; playing = true; loop = true; key = ""): Rect =
  ## Animation `a` in the layout, `w` x `h` logical pixels, its picture fitted in them: playing from
  ## the first frame it is shown -- again and again while `loop` (from its start once its longest
  ## part has ended), else once --; not `playing`, or with less movement asked, its first frame.
  ## Returns where it is.
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  svgAnimationAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, a, w, h, playing, loop)
