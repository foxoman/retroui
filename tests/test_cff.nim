## Fonts with PostScript (CFF) outlines (`retroui/cff`): an .otf made from a TrueType font by
## tools/gencff.py -- the same glyphs, its quadratic curves written as the cubic ones that are
## exactly them -- read by the kit, each of its glyphs drawn as the TrueType font draws it,
## its advances the same, Arabic shaped by it as by the TrueType one (its GSUB and GPOS as
## they were), its faces named without reading it all, a PDF made with it (its outlines made
## TrueType go in as one), and what is not such a font refused. 0.99.51: each letter read from the font's own
## bytes as it is drawn, the same pixels as from the whole font made TrueType; a collection's, damaged ones, the
## system's; the letters used, alone, in a PDF, a variable font's too.

import std/[os, strutils, unicode, times]
import retroui/[ttf, cff, otshape, pdf]

const data = currentSourcePath().parentDir / "data" / "fonts"

var failures = 0
template check(cond: bool; what: string) =
  if cond: echo "  ok   ", what
  else:
    echo "  FAIL ", what
    inc failures

let ttfData = readFile(data / "NotoSansArabic-Subset.ttf")
let otfData = readFile(data / "NotoSansArabic-Subset-CFF.otf")
let a = parseFace(ttfData)
let b = parseFace(otfData)

block converted:
  let t = otfToTtf(otfData)
  check t.len > 12 and t[0 .. 3] == "\x00\x01\x00\x00", "made a font with TrueType outlines"
  check otfToTtf(ttfData) == "" and otfToTtf("OTTO") == "" and otfToTtf("") == "",
        "what is not a CFF font: nothing"
  check b.numGlyphs == a.numGlyphs and b.family == a.family and b.unitsPerEm == a.unitsPerEm,
        "its glyphs, family and em as they were: " & $b.numGlyphs & " " & b.family

block drawnTheSame:
  # (each glyph at 64 pixels: no pixel's coverage off by more than a quarter)
  var worst, worstG = 0
  var advances = true
  for g in 0 ..< a.numGlyphs:
    let ma = a.render(g, 64, hint = false)
    let mb = b.render(g, 64, hint = false)
    proc cov(m: Mask; x, y: int): int =
      let i = x - m.left
      let j = y - m.top
      if i < 0 or j < 0 or i >= m.w or j >= m.h: 0 else: int(m.a[j * m.w + i])
    for y in min(ma.top, mb.top) - 1 .. max(ma.top + ma.h, mb.top + mb.h) + 1:
      for x in min(ma.left, mb.left) - 1 .. max(ma.left + ma.w, mb.left + mb.w) + 1:
        let d = abs(cov(ma, x, y) - cov(mb, x, y))
        if d > worst: (worst, worstG) = (d, g)
    if a.advance(g) != b.advance(g): advances = false
  check worst <= 64, "every glyph drawn as the TrueType font draws it (coverage off by " & $worst &
        " of 255 at most, glyph " & $worstG & ")"
  check advances, "every advance the same"

block shapedTheSame:
  let word = "بسم الله الرحمن الرحيم".toRunes
  var cps: seq[int]
  for r in word: cps.add r.int
  let sa = a.shape(cps, rtl = true)
  let sb = b.shape(cps, rtl = true)
  var same = sa.len == sb.len
  if same:
    for i in 0 ..< sa.len:
      if sa[i].gid != sb[i].gid or sa[i].xAdv != sb[i].xAdv or sa[i].xOff != sb[i].xOff or
         sa[i].yOff != sb[i].yOff:
        same = false
  check same and sa.len > 10, "Arabic shaped as the TrueType font shapes it (" & $sa.len & " glyphs)"

block named:
  let fi = faceInfo(data / "NotoSansArabic-Subset-CFF.otf")
  check fi.len == 1 and fi[0].family == a.family, "its face named without reading it all"
  let tmp = getTempDir() / "retro-cff-test.otf"
  writeFile(tmp, "OTTO" & repeat('\0', 60))
  check faceInfo(tmp).len == 0, "a damaged one: no face"
  removeFile(tmp)

block inAPdf:
  let sub = subsetTtf(fontData(b), [0, b.glyphOf(0x0628), b.glyphOf(0x0627)])
  check sub.len > 100 and parseFace(sub, loose = true).numGlyphs == b.numGlyphs,
        "cut down for a PDF as a TrueType font is (" & $sub.len & " bytes)"

# (0.99.51) each letter read from the font's own bytes as it is drawn, the file mapped

proc sameAs(f, whole: Face; gids: openArray[int]; size = 24.0; hint = true): int =
  ## (how many of the glyphs are not the very pixels, box and advance of the font made TrueType whole)
  for g in gids:
    let (x, y) = (f.render(g, size, hint = hint), whole.render(g, size, hint = hint))
    if x.a != y.a or x.w != y.w or x.left != y.left or x.top != y.top or f.bounds(g) != whole.bounds(g) or
       f.advance(g) != whole.advance(g): inc result

proc allOf(f: Face; most = 100_000): seq[int] =
  let step = max(1, f.numGlyphs div most)
  for g in countup(0, f.numGlyphs - 1, step): result.add g

block letterByLetter:
  let whole = parseFace(otfToTtf(otfData))
  check sameAs(b, whole, b.allOf) == 0 and sameAs(b, whole, b.allOf, 11.5, false) == 0,
        "each letter from the file: the same pixels as the whole font made TrueType"
  let f = openFace(data / "NotoSansArabic-Subset-CFF.otf")
  check f.fontMapped and f.bytesKept == 0 and f.hasPsOutlines and sameAs(f, whole, f.allOf) == 0,
        "... from its file mapped, none of its bytes held"
  check fontData(f) == otfToTtf(otfData) and f.bytesKept > 0, "... made TrueType whole when it is asked for"
  check f.contours(f.glyphOf(0x0628)).len == whole.contours(whole.glyphOf(0x0628)).len, "its contours"

proc collectionOf(fonts: openArray[string]): string =
  ## (font files as a .ttc)
  proc w32(s: var string; v: int) =
    for k in countdown(3, 0): s.add char((v shr (8 * k)) and 255)
  result = "ttcf"
  result.w32(0x00010000)
  result.w32(fonts.len)
  var at = 12 + 4 * fonts.len
  for f in fonts:
    result.w32(at)
    at += f.len
  at = 12 + 4 * fonts.len
  for f in fonts:
    var one = f
    for i in 0 ..< (ord(f[4]) shl 8 or ord(f[5])):
      let r = 12 + 16 * i + 8
      var off = 0
      for k in 0 .. 3: off = (off shl 8) or ord(f[r + k])
      off += at
      for k in 0 .. 3: one[r + k] = char((off shr (24 - 8 * k)) and 255)
    result.add one
    at += f.len

block collection:
  let tmp = getTempDir() / "retro-cff-test.ttc"
  writeFile(tmp, collectionOf([ttfData, otfData]))
  let f = openFace(tmp, 1)
  check f.hasPsOutlines and f.fontMapped and f.bytesKept == 0 and sameAs(f, parseFace(otfToTtf(otfData)), f.allOf) == 0,
        "a collection's PostScript face, from its file mapped: the same glyphs"
  check fontData(f) == otfToTtf(otfData), "... and made TrueType whole"
  removeFile(tmp)

block damaged:
  # (bytes changed here and there: refused or drawn, never a crash)
  var refused = 0
  var seed = 12345'u32
  for n in 0 ..< 300:
    var d = otfData
    for _ in 0 .. 3:
      seed = seed * 1664525 + 1013904223
      d[int(seed shr 8) mod d.len] = char(seed shr 24)
    if n mod 10 == 0: d.setLen(int(seed shr 1) mod d.len)
    try:
      let f = parseFace(d)
      for g in 0 ..< min(f.numGlyphs, 60): discard f.render(g, 16)
    except CatchableError: inc refused
  check refused < 300, "damaged ones: refused or drawn (" & $refused & " of 300 refused)"

block systems:
  # (the system's own, where it has some: names, CID-keyed ones, a Chinese one of 65,535 glyphs)
  for (path, index) in [("/usr/share/texmf/fonts/opentype/public/lm/lmroman10-bold.otf", 0),
                        ("/usr/share/fonts/opentype/inter/Inter-Thin.otf", 0),
                        ("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", 2)]:
    if not fileExists(path): continue
    let t0 = cpuTime()
    let f = openFace(path, index)
    let one = f.render(f.glyphOf(if f.hasGlyph(0x4E2D): 0x4E2D else: ord('Q')), 32)
    let took = (cpuTime() - t0) * 1000
    check one.w > 5 and f.bytesKept == 0 and f.hasPsOutlines,
          path.extractFilename & ": one letter of " & $f.numGlyphs & ", " & $int(took) & " ms, none of its bytes held"
    var some = f.allOf(400)
    let d = readFile(path)
    # (the whole of the large one made TrueType takes seconds: a part of its glyphs held to the other reader)
    let whole = if d.len > 4_000_000: nil else: parseFace(otfToTtf(sfntOf(d, index)))
    if whole != nil: check sameAs(f, whole, some) == 0, "... " & $some.len & " glyphs as the whole font made TrueType draws them"
    else:
      let (at, len) = f.tableRange("CFF ")
      let table = d[at ..< at + len]
      let old = parseCff(table)
      let view = cffView(unsafeAddr table[0], table.len)
      var off = 0
      for g in some:
        if old.cffGlyph(g) != view.cffGlyph(g): inc off
      check off == 0, "... " & $some.len & " glyphs, their outlines as the reader of the whole table gives them"

block embedded:
  # (0.99.51: a PDF takes such a font's letters in, and a variable font's as it draws them)
  let v = parseFace(readFile(data / "VarTest.ttf"))
  let heavy = v.variation([(v.axes[0].tag, v.axes[0].maxV)])
  for (f, what) in [(b, "a PostScript font"), (heavy, "a variable font at " & $heavy.weight)]:
    var gids: seq[int]
    for g in 1 ..< f.numGlyphs:
      if f.contours(g).len > 0 and gids.len < 3: gids.add g
    check canEmbed(f), what & ": goes into a PDF"
    let sub = fontSubset(f, gids)
    let back = parseFace(sub, loose = true)
    var same = true
    for g in gids:
      let (x, y) = (back.render(g, 200, hint = false), f.render(g, 200, hint = false))
      var most = 0
      if x.w == y.w and x.h == y.h:
        for i in 0 ..< x.a.len: most = max(most, abs(int(x.a[i]) - int(y.a[i])))
      if x.w == 0 or abs(x.w - y.w) > 1 or most > 60 or back.advance(g) != f.advance(g): same = false
    check same and sub.len < 4000, "... " & $gids.len & " of its glyphs, as it draws them, in " & $sub.len & " bytes"
    let d = newPdf("x")
    let p = d.addPage(A4)
    var line: seq[tuple[gid: int; x, y: float; text: string]]
    for i, g in gids: line.add (g, 50.0 + 30 * i.float, 100.0, $char(ord('a') + i))
    p.glyphText(f, 24, line)
    let bytes = d.render()
    check "/FontFile2" in bytes and "/Identity-H" in bytes, "... in a PDF, as text"

if failures > 0:
  echo "test_cff: ", failures, " failed"
  quit(1)
echo "test_cff: all passed"
