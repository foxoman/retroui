## FreeSans with RetroSans's Arabic, the UI's font where the system's can't be read (0.95: Suhar
## App gone from the kit), and the faults found with Arabic (tests/data/fonts/Sans*-Test.ttf, cut
## from the kit's FreeSans by tools/gensanstestfonts.py; GPL 3 with the font exception,
## src/retroui/fonts/LICENSE-FreeFont.txt):
##
## - FreeSans the default where the system's font isn't read, a paragraph's and a large number's
##   text in it too; FreeSerif and FreeMono still to choose; a look kept with Suhar App: FreeSans;
## - FreeSans's Arabic, RetroSans's, in its four faces: its own, joined, by its tables; a letter
##   it has not drawn from FreeFont;
## - a combining mark is drawn where it goes when its outline crosses the baseline (a damma's
##   foot under it, a kasra's top over it): by the font's GPOS, and by the kit without one;
## - a font with Arabic and GSUB's joining forms but no presentation forms draws its own Arabic,
##   joined (it fell back to the built-in font);
## - tall lines: room for fully vowelled Arabic;
## - `setRightToLeft`: the layout mirrored, not only the text's direction;
## - one variable font file as the UI's font, its bold the font at another weight, its optical
##   size the text's.

import std/[os, unicode, strutils]
import retroui, retroui/[typeset, ttf]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("sansarabic", W, H)
view = proc () = discard
run(2)

let fonts = currentSourcePath().parentDir / "data" / "fonts"

# ---- FreeSans, the default where the system's font isn't read ----------------------------------------

check uiFont() == ufSystem and fontName(faceOf(style())) == "FreeSans",
      "the UI's font: the system's by default, FreeSans where it is not read (the tests)"
check fontName(faceOf(style(bold = true))) == "FreeSans" and isBold(faceOf(style(bold = true))),
      "its bold its own"
check faceOf(style(read = true)) == faceOf(style()) and faceOf(style(light = true)) == faceOf(style()) and
      faceOf(style(light = true, bold = true)) == faceOf(style(bold = true)),
      "a paragraph's text and a large number's: the UI's font (their cuts went with Suhar App)"
check builtinUiFonts == @[ufSans, ufSerif, ufMono], "FreeSans, FreeSerif and FreeMono to choose"
block builtins:
  var names: seq[string]
  for id in fSans .. fMonoBoldItalic:
    check builtinFace(id), $id & ": built in"
    if fontName(id) notin names: names.add fontName(id)
  check names == @["FreeSans", "FreeSerif", "FreeMono"] and not builtinFace(succ(fMonoBoldItalic)),
        "the built-in text faces: FreeSans, FreeSerif, FreeMono -- no other"
block kept:
  var s = loadSettings("sansarabic-test")
  s["look.font"] = "suhar"
  s["look.fontv"] = "5"                 # (Suhar App chosen in 0.92 to 0.94)
  restoreAppearance(s)
  check uiFont() == ufSans, "a look kept with Suhar App chosen: FreeSans, its Arabic RetroSans's"
  s["look.fontv"] = "4"                 # (kept when Suhar App was the default)
  restoreAppearance(s)
  check uiFont() == defaultUiFont, "... kept when Suhar App was the default: the default now"
  setUiFont(ufSans)
  storeAppearance(s)
  check s.getOrDefault("look.font", "") == "sans", "FreeSans kept as \"sans\""
  var g = ufMono
  check uiFontOfKey("suhar", g) and g == ufSans, "\"suhar\" of before: FreeSans"
setUiFont(ufSans)

# ---- FreeSans's Arabic ----------------------------------------------------------------------------------

for (b, i) in [(false, false), (true, false), (false, true), (true, true)]:
  let id = styled(fSans, b, i)
  let ar = shape("مرحبا بكم", id)
  var own = not ar.missing and ar.glyphs.len > 0
  for g in ar.glyphs:
    if g.face != id or g.gid == 0: own = false
  check own and shapesOwnArabic(id), fontName(id) & " " & (if b: "Bold " else: "") &
        (if i: "Oblique" else: "") & ": its Arabic its own, shaped by its tables"
block joined:
  let f = face(fSans)
  let r = shape("بب", fSans)
  check r.glyphs.len == 2 and int(r.glyphs[0].gid) != f.glyphOf(0x0628) and
        int(r.glyphs[1].gid) != f.glyphOf(0x0628) and r.glyphs[0].gid != r.glyphs[1].gid,
        "joined: two ب, final and initial, neither the letter alone"
block weights:
  proc inkOf(s: string; st: TextStyle): int =
    view = proc () = styledText(s, st)
    run(2)
    for p in pixels:
      if (p and 0xFF) < 128: inc result
  check inkOf("صحار", style(bold = true, size = 4)) > inkOf("صحار", style(size = 4)),
        "its Arabic bold: heavier"
check lineHeight(style()) == FontH and textWidth("Sohar, صحار") > textWidth("Sohar, "),
      "Latin and Arabic on one line, its own"
let thai = shape("ภาษา", fSans)
check not thai.missing and thai.glyphs.len > 0 and thai.glyphs[0].face != fSans,
      "a letter FreeSans has not drawn (Thai): drawn, from FreeFont"
block symbols:
  const named = "∀∂∃∅∆∇∈∉∋∏∗∝⌀▁☎♀♂♭♮♯⟨⟩⁁"
  var drawn = true
  var what = ""
  for id in [fSans, styled(fSans, true, false), styled(fSans, false, true), styled(fSans, true, true)]:
    for r in named.runes:
      let run = shape($r, id)
      if run.missing or run.glyphs.len != 1 or run.glyphs[0].gid == 0:
        drawn = false
        what = $r & " in " & fontName(id)
  check drawn, "the symbols the kit writes or names drawn in FreeSans's four faces (FreeFont's)" &
               (if what.len > 0: " (" & what & ")" else: "")

# ---- marks that cross the baseline ------------------------------------------------------------------------

proc markOk(base: FaceId; what: string) =
  ## (the damma and the fathatan wholly above the baseline where they are drawn, the kasra
  ## wholly under it: none left at the baseline, inside its letter)
  let f = face(base)
  let em = float32(f.unitsPerEm)
  for (s, mark, above) in [("صُ", 0x064F, true), ("بً", 0x064B, true), ("بِ", 0x0650, false)]:
    let r = shape(s, base)
    let gid = f.glyphOf(mark)
    var found = false
    for g in r.glyphs:
      if int(g.gid) != gid: continue
      found = true
      let b = f.bounds(int(g.gid))
      let lo = float32(b.y0) + g.y * em
      let hi = float32(b.y1) + g.y * em
      if above: check lo > 0, what & ": U+" & toHex(mark, 4) & " above its letter (its foot was under the baseline)"
      else: check hi < 0, what & ": U+" & toHex(mark, 4) & " under its letter (its top was over the baseline)"
    check found, what & ": U+" & toHex(mark, 4) & " drawn"

proc inkOf(s: string): int =
  ## (the dark pixels of `s` drawn large)
  view = proc () = styledText(s, style(size = 4))
  run(2)
  for p in pixels:
    if (p and 0xFF) < 128: inc result

setUiFontFile(readFile(fonts / "SansMarks-Test.ttf"))
markOk(fUserBold, "a font with GPOS")
markOk(fUser, "its regular")
check inkOf("بُ") > inkOf("ب") + 20, "the damma's ink there, not hidden in its letter"
setUiFontFile(readFile(fonts / "SansMarksNoLayout-Test.ttf"))
markOk(fUser, "a font without GSUB and GPOS (placed by the kit)")
check inkOf("بِ") > inkOf("ب") + 20, "... the kasra's ink there"

# ---- Arabic without presentation forms -------------------------------------------------------------------

setUiFontFile(readFile(fonts / "SansNoForms-Test.ttf"))
check face(fUser).glyphOf(0xFE91) == 0 and shapesOwnArabic(fUser),
      "a font with no presentation forms, GSUB's joining: its own Arabic"
let own = shape("بكم", fUser)
var fromIt = true
for g in own.glyphs:
  if g.face != fUser: fromIt = false
check not own.missing and fromIt, "Arabic drawn in it, not in the built-in font"
let f = face(fUser)
check int(own.glyphs[^1].gid) != f.glyphOf(0x0628), "joined: the ب at its start in its initial form"
let ownW = textWidth("بكم")
setUiFont(ufSerif)
check ownW != textWidth("بكم"), "its width, not FreeSerif's"
setUiFont(ufSans)

# ---- tall lines --------------------------------------------------------------------------------------------

let plainH = FontH
setTallLines(true)
check FontH >= int(textSize() * 2.0) and FontH > plainH, "tall lines: room for vowelled Arabic (2 em)"
check lineHeight(style(size = 2)) > 2 * plainH, "... at every size"
setTallLines(false)
check FontH == plainH, "off: the font's own line again"

# ---- text taller by its own ink --------------------------------------------------------------------------

block byInk:
  let vowelled = "إِنَّ اَلْعِلْمَ نُورٌ"
  var tr: Rect   # (its place)
  for (txt, st) in [(vowelled, style(size = 4)), (vowelled, style(size = 4, read = true))]:
    view = proc () =
      styledText(txt, st)
      tr = ui.lastRect
    run(2)
    var inkTop = H
    var inkFoot = -1
    for y in 0 ..< H:
      for x in 0 ..< W:
        if (pixels[y * W + x] and 0xFF) < 160:
          inkTop = min(inkTop, y)
          inkFoot = max(inkFoot, y)
    # (a pixel of the letters' soft edge may be past it)
    check tr.h > lineHeight(st) and inkTop >= tr.y - 1 and inkFoot <= tr.y + tr.h,
          "vowelled Arabic, large" & (if st.read: " (a paragraph's)" else: "") &
          ": its place as tall as its marks reach -- all its ink inside it"
  view = proc () =
    styledText("Sohar", style(size = 4))
    tr = ui.lastRect
  run(2)
  check tr.h == lineHeight(style(size = 4)), "... Latin: the line's own height"
  view = proc () =
    label "صحار مدينة على ساحل الباطنة"
    tr = ui.lastRect
  run(2)
  check tr.h == FontH, "an interface's Arabic at its size: the line's own height, not a pixel more"

# ---- the layout mirrored ------------------------------------------------------------------------------------

var capR, fieldR, okR, cancelR: Rect
var name = ""
view = proc () =
  row:
    label "Name:"
    capR = ui.lastRect
    edit(name, w = 160)
    fieldR = ui.lastRect
  row:
    discard button("OK")
    okR = ui.lastRect
    discard button("Cancel")
    cancelR = ui.lastRect
run(2)
check capR.x < fieldR.x and okR.x < cancelR.x, "left to right: the caption before its field"
setRtlInterface(true)
run(2)
check capR.x < fieldR.x, "setRtlInterface: the lines' direction only, the layout as it was"
proc inkIn(r: Rect): int =
  for y in max(0, r.y) ..< min(H, r.y + r.h):
    for x in max(0, r.x) ..< min(W, r.x + r.w):
      if (pixels[y * W + x] and 0xFF) < 100: inc result
proc mirrored(r: Rect): Rect = rect(W - r.x - r.w, r.y, r.w, r.h)
let capInk = inkIn(capR)
check capInk > 10 and inkIn(mirrored(capR)) < capInk div 4, "the caption's words where it is"
setRightToLeft(true)
run(3)
# (the frame is laid out as before and drawn mirrored: what was at the left is at the right)
check rightToLeft() and inkIn(mirrored(capR)) > capInk div 2 and inkIn(capR) < capInk div 2 and
      mirrored(capR).x > mirrored(fieldR).x and mirrored(okR).x > mirrored(cancelR).x,
      "setRightToLeft: mirrored -- the caption right of its field, the buttons from the right"
setRightToLeft(false)
run(2)
check capR.x < fieldR.x, "and back"

# ---- a right-to-left paragraph set from the right ---------------------------------------------------------

block rtlParagraphs:
  var pr: Rect
  proc inkSpan(r: Rect): tuple[lo, hi: int] =
    ## (the leftmost and rightmost columns with ink in `r`)
    result = (W, -1)
    for y in max(0, r.y) ..< min(H, r.y + r.h):
      for x in max(0, r.x) ..< min(W, r.x + r.w):
        if (pixels[y * W + x] and 0xFF) < 128:
          result.lo = min(result.lo, x)
          result.hi = max(result.hi, x)
  for (txt, rtl) in [("صحار مدينة على ساحل الباطنة في عمان، ومنها أبحر السندباد إلى البحار البعيدة.", true),
                     ("Sohar is a city on the Batinah coast of Oman, the harbour Sindbad sailed from.", false)]:
    view = proc () =
      paragraph(txt, w = 300)
      pr = ui.lastRect
    run(2)
    let lastLine = rect(pr.x, pr.y + pr.h - FontH, pr.w, FontH)
    let (lo, hi) = inkSpan(lastLine)
    doAssert pr.h > FontH, "wrapped: more than one line"
    if rtl:
      check hi >= pr.x + pr.w - 6 and lo > pr.x + 20,
            "an Arabic paragraph in an English interface: its lines from the right"
    else:
      check lo <= pr.x + 3 and hi < pr.x + pr.w - 20, "... an English one from the left"
  setRightToLeft(true)
  view = proc () =
    paragraph("Sohar is a city on the Batinah coast of Oman, the harbour Sindbad sailed from.", w = 300)
    pr = ui.lastRect
  run(3)
  let m = rect(W - pr.x - pr.w, pr.y + pr.h - FontH, pr.w, FontH)
  check inkSpan(m).hi >= m.x + m.w - 6, "a mirrored interface: every line from the right"
  setRightToLeft(false)
  run(2)

# ---- one variable font file -----------------------------------------------------------------------------------

setUiFontVariable(readFile(fonts / "VarTest.ttf"))
check uiFont() == ufFile and "wght" in userFontAxes(), "a variable font as the UI's font"
check face(fUserBold).varCoords.len > 0 and face(fUserBold) != face(fUser) and not fauxStyle(fUserBold).bold,
      "its bold: the font at wght 700, not made bolder"
proc inkStyled(s: string; st: TextStyle): int =
  view = proc () = styledText(s, st)
  run(2)
  for p in pixels:
    if (p and 0xFF) < 128: inc result
check inkStyled("AAAA", style(bold = true, size = 4)) > inkStyled("AAAA", style(size = 4)),
      "... drawn as the font draws it there: heavier"
setTextSize(24)
check face(fUserBold).varCoords.len > 0, "a size changed: its styles made again"
setTextSize(12)

# ---- a variable font's weights and optical sizes (SansVar-Test.ttf: FreeSans's Latin, wght
# 400..700, opsz 8..72 points) ------------------------------------------------------------------

setUiFontVariable(readFile(fonts / "SansVar-Test.ttf"))
let vf = face(fUser)
check "wght" in userFontAxes() and "opsz" in userFontAxes(), "a variable font's weights and optical sizes"
proc advOf(id: FaceId; c: char): int = face(id).advance(face(id).glyphOf(ord(c)))
let small = advOf(fUser, 'a')
let smallBold = advOf(fUserBold, 'a')
let smallCoords = face(fUser).varCoords
check smallCoords.len == 2 and smallBold != small, "at 12 pixels: regular and bold at their weights"
setTextSize(64)
let large = advOf(fUser, 'a')
check face(fUser).varCoords != smallCoords and large < small,
      "at 64 pixels: its optical size the text's -- the letters narrower, as drawn for large text"
check advOf(fUserBold, 'a') != large, "... its bold too"
check inkStyled("an", style(size = 1)) > 0, "drawn at the large size"
setTextSize(12)
check advOf(fUser, 'a') == small, "back at 12: the small size's letters again"
setUiFontVariable(readFile(fonts / "SansVar-Test.ttf"), opticalSize = false)
setTextSize(64)
let fixedLarge = advOf(fUser, 'a')
setTextSize(12)
check advOf(fUser, 'a') == fixedLarge, "opticalSize = false: the font's own optical size at every text size"
discard vf
setUiFont(ufSans)

echo "sansarabic: ", passed, " ok"
