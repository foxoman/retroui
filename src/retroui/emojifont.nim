## retroui/emojifont -- (0.99.50) the emoji in the interface's text in the system's own colors, each a
## picture laid in the line as a letter is: a face with its tone, a family joined, a flag are one.
##
## Android and a web page paint them, macOS and iOS through the text they draw. On Linux, the BSDs and
## Windows the system's text comes in one color (Xft gives how much of a pixel is covered, GDI draws
## Segoe UI Emoji's outlines): there the kit reads the system's font of emoji itself -- its pictures
## (CBDT, sbix: Noto Color Emoji) or its layers of color (COLR: Segoe UI Emoji, Twemoji).
##
## Nothing to call: `import retroui` brings it in; `setColorEmoji(false)` turns emoji in color off.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
from std/unicode import runes, `==`
import uirelays/target
import ttf, gfx, imaging
from otshape import shape

const kitReads = not (androidApp or defined(wasm) or defined(macosx) or defined(ios))
  ## (the system's text comes in one color: its font of emoji is the kit's to read)
when kitReads: import platform

var
  emojiFace: Face          # (the font the kit reads: the app's, or the system's)
  looked = not kitReads

proc colored(f: Face): bool = f != nil and f.unitsPerEm > 0 and (f.hasColorPictures or f.hasColorLayers)

proc faceAt(path: string; index = 0): Face =
  ## (the font file when it draws emoji in colors the kit reads; nil)
  if path.len == 0 or not fileExists(path): return nil
  result = try: openFace(path, index) except CatchableError: nil
  if not colored(result) or not result.isColorGlyphId(result.glyphOf(0x1F600)): result = nil

when kitReads:
  proc findFace() =
    ## The system's font of emoji: where every system keeps it, else the one it names for a face.
    looked = true
    if systemFontOff: return
    const known =
      when defined(windows): ["seguiemj.ttf"]
      else: ["/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf", "/usr/share/fonts/noto/NotoColorEmoji.ttf",
             "/usr/share/fonts/google-noto-emoji/NotoColorEmoji.ttf", "/usr/share/fonts/NotoColorEmoji.ttf",
             "/usr/local/share/fonts/noto/NotoColorEmoji.ttf", "/system/fonts/NotoColorEmoji.ttf",
             "/run/current-system/sw/share/X11/fonts/NotoColorEmoji.ttf"]
    for p in known:
      emojiFace = faceAt(when defined(windows): getEnv("WINDIR", "C:\\Windows") / "Fonts" / p else: p)
      if emojiFace != nil: return
    let hit = findSystemFontFor(0x1F600)
    emojiFace = faceAt(hit.regular, hit.index)

proc useEmojiFont*(path: string): bool {.discardable.} =
  ## Emoji from the font file `path` -- one the app brings, Twemoji's -- instead of the system's, on
  ## every system; false when it has none in color the kit reads. Call it before the first text is drawn.
  let f = faceAt(path)
  if f == nil: return false
  emojiFace = f
  looked = true
  true

proc glyphOfCluster(f: Face; cluster: string): int =
  ## The one glyph the font has for all of `cluster` (0: none, or several).
  var cps: seq[int]
  for r in cluster.runes:
    # (the sign that asks for a picture is not the font's)
    if int(r) != 0xFE0F or f.glyphOf(0xFE0F) != 0: cps.add int(r)
  if cps.len == 1: return f.glyphOf(cps[0])
  for g in f.shape(cps, false):
    if g.gid == 0: return 0
    if not f.isColorGlyphId(g.gid): continue
    if result != 0: return 0
    result = g.gid

proc layered(f: Face; gid, size: int): EmojiPixels =
  ## Its layers, the lowest first, each in its color.
  var x0, y0 = int.high
  var x1, y1 = int.low
  var masks: seq[tuple[m: Mask; color: uint32]]
  for l in f.colorLayers(gid):
    let m = f.render(l.gid, float32(size))
    if m.w <= 0 or m.h <= 0: continue
    x0 = min(x0, m.left); x1 = max(x1, m.left + m.w)
    y0 = min(y0, m.top); y1 = max(y1, m.top + m.h)
    masks.add (m, if l.color == 0: 0xFF000000'u32 else: l.color)
  if masks.len == 0: return
  result.w = x1 - x0
  result.h = y1 - y0
  result.px = newSeq[uint32](result.w * result.h)
  for (m, col) in masks:
    let ca = col shr 24
    for y in 0 ..< m.h:
      for x in 0 ..< m.w:
        let a = (uint32(m.a[y * m.w + x]) * ca + 127) div 255
        if a == 0: continue
        let d = addr result.px[(m.top - y0 + y) * result.w + m.left - x0 + x]
        var v = 0'u32
        for c in 0 .. 3:
          let own = if c == 3: 255'u32 else: (col shr (8 * c)) and 255
          v = v or ((own * a + ((d[] shr (8 * c)) and 255) * (255 - a) + 127) div 255) shl (8 * c)
        d[] = v

proc fromFont(cluster: string; size: int): EmojiPixels =
  ## (from the font the kit reads)
  let gid = glyphOfCluster(emojiFace, cluster)
  if gid <= 0: return
  if emojiFace.colorLayers(gid).len > 0: return layered(emojiFace, gid, size)
  let p = emojiFace.colorPicture(gid, float(size))
  if p.png.len == 0: return
  let b = try: decodePng(p.png) except CatchableError: nil
  if b == nil or b.w <= 0 or b.px.len < b.w * b.h: return
  result = EmojiPixels(w: b.w, h: b.h, px: b.px)
  for v in result.px.mitems:
    let a = v shr 24
    if a == 255: continue
    var w = a shl 24
    for c in 0 .. 2: w = w or ((((v shr (8 * c)) and 255) * a + 127) div 255) shl (8 * c)
    v = w

when androidApp:
  proc urEmoji(s: cstring; n, size: cint; fg: uint32; px: ptr ptr UncheckedArray[uint32]; h: ptr cint): cint
    {.importc: "uirelays_emoji_render", cdecl.}
  proc cFree(p: pointer) {.importc: "free", header: "<stdlib.h>".}

  proc painted(cluster: string; size: int): EmojiPixels =
    ## (Android's own, with room under its line: `uirelays_emoji_render`)
    var p: ptr UncheckedArray[uint32]
    var h: cint
    let w = urEmoji(cstring(cluster), cint(cluster.len), cint(size), 0xFF00FF'u32, addr p, addr h)
    if w <= 0 or p == nil: return
    result = emojiCut(int(w), int(h), toOpenArray(p, 0, int(w) * int(h) - 1))
    cFree(p)
elif defined(wasm):
  proc rwEmoji(size: cint; ink: uint32; s: cstring; n: cint; px: pointer; cap: cint): cint
    {.importc: "rw_emoji_render", cdecl.}

  proc painted(cluster: string; size: int): EmojiPixels =
    ## (the browser's own: `rw_emoji_render`)
    let h = (size * 3 + 1) div 2
    var px = newSeq[uint32](h * size * 8)            # (room for the parts of one it has not joined)
    let w = int(rwEmoji(cint(size), 0xFF00FF'u32, cstring(cluster), cint(cluster.len), addr px[0], cint(px.len)))
    if w > 0: result = emojiCut(w, h, px)
else:
  proc painted(cluster: string; size: int): EmojiPixels = discard
    ## (macOS and iOS: in the text they draw, which gfx asks for next)

proc drawn(cluster: string; size: int): EmojiPixels {.nimcall.} =
  when kitReads:
    if not looked: findFace()
  if emojiFace != nil:
    let own = fromFont(cluster, size)
    if own.w > 0: return own
  painted(cluster, size)

emojiDrawn = drawn
