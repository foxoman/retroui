## 0.99.42: an app that carries only its own font (`-d:retroFonts=none -d:retroAppFontDastkhat`,
## runall builds it so): its text drawn in a test's run, its Arabic joined by its own font, by the
## system's when the UI's font has none, and again when its own font comes back -- Rate Monitor's.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/sequtils
import retroui
import retroui/[typeset, ttf]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed

when not defined(retroAppFontDastkhat):
  echo "test_appfontonly: built without -d:retroAppFontDastkhat (runall gives it)"
  quit 0

proc joined(base: FaceId; s: string): bool =
  ## (its letters drawn in forms other than their isolated ones, in visual order)
  let r = shape(s, base)
  if r.glyphs.len == 0: return false
  let f = face(r.glyphs[0].face)
  var iso: seq[int]
  for c in [0x062A, 0x064A, 0x0628]: iso.add f.glyphOf(c)      # (visual order: the last first)
  r.glyphs.mapIt(int(it.gid)) != iso

setFontFallback([ffSystem])
setTestMode()          # (a test's run, as RETRO_TEST, RETRO_SCRIPT and RETRO_SNAPSHOT make: nothing kept)
fakeDriver()
startApp("app font only", 520, 150)

# the app's own font from the start, in a test's run too: its text draws
check fontName(faceOf(TextStyle())) == "Dastkhat", "the UI's font is the app's own: " &
  fontName(faceOf(TextStyle()))
view = proc () =
  label "Marina"
run(2)
var inked = 0
for y in 0 ..< 40:
  for x in 0 ..< 200:
    if px(x, y) != px(0, 0): inc inked
check inked > 20, "a label's letters drawn (" & $inked & " pixels)"

# its Arabic joined by its own tables
let base = faceOf(TextStyle())
check shapesOwnArabic(base), "Dastkhat shapes Arabic with its own tables"
check joined(base, "بيت"), "Arabic joined in the app's own font"
let name = "بيت العز السياحي Al-Ezz"
let st = style(size = 1.2)
let cut = elided(name, textWidth(name, st) * 2 div 3, st)
check cut != name and shape(cut, base).rtl, "a name cut short stays right to left: " & cut

# the system's UI font, with no Arabic of its own: the system's face that has it joins it
setUiFont(ufSystem)
let sysBase = faceOf(TextStyle())
let r = shape("بيت", sysBase)
if r.glyphs.len > 0 and r.glyphs[0].face != sysBase and face(r.glyphs[0].face).glyphOf(0x0628) != 0:
  check joined(sysBase, "بيت"), "Arabic from the system's face joined (" & fontName(r.glyphs[0].face) & ")"
else:
  echo "  (the system's UI font has Arabic, or no font here has: the system's joining not looked at)"

# the app's font again: known again as joining (it was "no" while the place held another face)
useAppFont()
check joined(faceOf(TextStyle()), "بيت"), "Arabic joined again in the app's own font"

echo "test_appfontonly: ", passed, " checks passed"
