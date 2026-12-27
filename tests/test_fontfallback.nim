## 0.99.40: Ramsa TV 2.10.0's fonts -- an app that carries only its own font (`-d:retroFonts=none`,
## `nimble test` builds this so too: test_fontfallback-none) starts, draws in the font it gives, and
## a letter its font has not comes from the system's fonts as the app orders it
## (`setFontFallback`): found once a letter, its file mapped, its bold the system's own, eight
## families open at most; Android's fallback list read; the memory facts say the letters and files.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, unicode]
import retroui
import retroui/[typeset, platform, memwatch, ttf, unpacking, dastkhatdata]
from retroui/fontconv import emptyTtf
from retroui/uirelays/input import Event, WindowResizeEvent
import harness

const retroFonts {.strdefine.} = "all"
const none = retroFonts == "none"

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAIL ", what
    quit 1
  echo "  ok   ", what
  inc passed

# 1. it started: gfx's first text size read no face (FreeSans's lines known without it)
check FontH > 0, "the program started, its lines " & $FontH & " pixels"
check carried(fSans) == not none, "FreeSans carried: " & $carried(fSans)
when none:
  let before = shape("abc", fSans)
  check before.missing, "no font given yet: nothing drawn, nothing raised"

# 2. the app's own font: Dastkhat, its one copy (`retroui/dastkhatdata`)
setUiFontVariable(unpackBytes(dastkhatPacked), 400.0, 700.0)
check fontName(fUser) == "Dastkhat", "the UI's font is the app's: " & fontName(fUser)
when none:
  check fontName(fMono) == "Dastkhat", "monospaced text, FreeMono not carried: in the app's font"
  check fontName(fSansBold) == "Dastkhat", "FreeSans Bold not carried: the app's bold"

# 2b. a window drawn so: the app's font's lines, its text drawn
fakeDriver()
startApp("fallback", W, H)
var at: Rect
view = proc () =
  label "Ramsa TV رمسا"
  at = ui.lastRect
run(3)
var inked = 0
for y in at.y ..< at.y + at.h:
  for x in at.x ..< at.x + at.w:
    if px(x, y) != px(at.x + at.w - 1, at.y): inc inked
check FontH > 0 and inked > 40, "a window drawn in it: " & $inked & " pixels of text, lines " & $FontH

# 3. the system's fonts, as a hook gives them: FreeSerif's files (Cyrillic and Thai, its own bold)
let dir = getTempDir() / "fontfallback-" & $getCurrentProcessId()
createDir(dir)
let serif = dir / "Serif.ttf"
let serifBold = dir / "SerifBold.ttf"
writeFile(serif, unpackBytes(readFile("src/retroui/fonts/FreeSerif.ttf.z")))
writeFile(serifBold, unpackBytes(readFile("src/retroui/fonts/FreeSerifBold.ttf.z")))
var asked = 0
var answer = (regular: serif, index: 0, bold: serifBold, boldIndex: 0, variable: false)
systemFontFor = proc (cp: int): SystemFontHit {.nimcall.} =
  inc asked
  if cp == 0xA66E or cp in 0x2C80 .. 0x2CFF: return       # (none has them)
  answer
var forgot = 0
let forgetWas = facesChanged
facesChanged = proc () {.nimcall.} =
  inc forgot
  if forgetWas != nil: forgetWas()

setFontFallback([ffSystem])
check fontFallback() == @[ffSystem], "the fallback the app set"
# (0.99.44, Ramsa TV's 3: the system's font looked for on a thread -- the letter missing in that
# frame, there the frame after -- then, for the checks after, found at once)
when compileOption("threads"):
  let early = shape("Ж", fUser)
  check early.missing and systemLookBusy(), "the system's font looked for off the frame: missing meanwhile"
  var waited = 0
  while not systemLookTake() and waited < 5000:
    sleep(5)
    waited += 5
  let later = shape("Ж", fUser)
  check later.glyphs.len == 1 and isSystemFallback(later.glyphs[0].face) and not later.missing and
        not systemLookBusy(), "...the frame after, drawn from it"
  systemFontsAsync = false
let ru = shape("Ж", fUser)
check ru.glyphs.len == 1 and isSystemFallback(ru.glyphs[0].face) and ru.glyphs[0].gid != 0 and not ru.missing,
      "a letter Dastkhat has not (Ж): from the system's font"
check asked == 1, "the system asked once"
discard shape("Жук", fUser)
check asked == 1, "its other letters: from the family open, not asked again"
let bold = shape("Ж", fUserBold)
check isSystemFallback(bold.glyphs[0].face) and isBold(bold.glyphs[0].face) and
      not fauxStyle(bold.glyphs[0].face).bold, "its bold: the system's bold file, not made bold"
check systemLettersDrawn() >= 3 and systemFontsUsed() == @[serif & "#0"],
      "drawn from it: " & $systemLettersDrawn() & " letters, from " & $systemFontsUsed()
let a1 = asked
let miss1 = shape("ꙮa", fUser)
let miss2 = shape("ꙮb", fUser)
check miss1.missing and miss2.missing and asked == a1 + 1, "a letter none has: asked once, not drawn"
let a2 = asked
discard shape("ⲀⲂⲄⲆⲈ", fUser)
check asked == a2 + 2, "a script none has: two of its letters asked, not each (" & $(asked - a2) & ")"
var facts = ""
for (k, v) in memoryFacts():
  if k == "letters drawn from the system's fonts": facts = v
check "Serif.ttf" in facts, "the memory facts say it: " & facts

# 4. the order: FreeSans first where it is carried, else the system's
setFontFallback([ffBuiltin, ffSystem])
let ru2 = shape("Ю", fUser)
when none:
  check isSystemFallback(ru2.glyphs[0].face), "[ffBuiltin, ffSystem], FreeFont not carried: the system's"
else:
  check ru2.glyphs[0].face == fSans, "[ffBuiltin, ffSystem]: FreeSans's Cyrillic first"

# 5. eight families open at most: the ninth takes the place of the one drawn from least lately
setFontFallback([ffSystem])
let forgot0 = forgot
for i in 0 .. 8:
  # (each a font of its one letter -- of the Yi syllables, which none of the others has)
  let f = dir / "Yi" & $i & ".ttf"
  writeFile(f, emptyTtf([0xA000 + i]))
  answer = (regular: f, index: 0, bold: "", boldIndex: 0, variable: false)
  let t = shape($Rune(0xA000 + i), fUser)
  check isSystemFallback(t.glyphs[0].face) and t.glyphs[0].gid != 0, "Yi letter " & $(i + 1) & " from its own file"
check systemFontsUsed().len == 8, "eight families open"
check serif & "#0" notin systemFontsUsed() and dir / "Yi8.ttf#0" in systemFontsUsed(),
      "the one drawn from least lately gave its place to the ninth"
check forgot > forgot0, "its glyphs let go of (" & $(forgot - forgot0) & ")"

# 5b. (0.99.52, Qaws') a part of the window kept, `memo`: what stands beside a letter was put where the box of a
# letter that is missing ended, and lay on the letter once its font had come
when compileOption("threads"):
  let sans = dir / "Sans.ttf"
  writeFile(sans, unpackBytes(readFile("src/retroui/fonts/FreeSans.ttf.z")))
  answer = (regular: sans, index: 0, bold: "", boldIndex: 0, variable: false)
  systemFontsAsync = true
  const dashes = "┄┄┄"
  let serial = fontsSerial()
  var first, second: Rect
  var ran, atFirst = 0
  view = proc () =
    if atFirst == 0: atFirst = textWidth(dashes)
    sleep(20)
    memo("beside", 1):
      inc ran
      row:
        label dashes
        first = ui.lastRect
        label "x"
        second = ui.lastRect
  run(10)
  check atFirst != textWidth(dashes) and fontsSerial() != serial, "its font came later, and it is another width then (" & $atFirst & ", " &
        $textWidth(dashes) & ")"
  check ran == 2 and first.w == textWidth(dashes) and second.x >= first.x + first.w, "what stands beside it in a part kept is put after it"
  systemFontsAsync = false

# 5c. (0.99.53, Qaws') a letter asked for while the window's size changed and not found: looked for once more when it
# stands, not missing for as long as the app runs
block:
  let f = dir / "YiLate.ttf"
  writeFile(f, emptyTtf([0xA0F0, 0xA0F1]))
  answer = (regular: dir / "gone.ttf", index: 0, bold: "", boldIndex: 0, variable: false)     # (cannot be read now)
  view = proc () = label $Rune(0xA0F0) & $Rune(0xA0F1)
  let misses = systemLetterMisses()
  queue.add Event(kind: WindowResizeEvent, x: W - 40, y: H)
  run(3)
  check shape($Rune(0xA0F0), fUser).missing and systemLetterMisses() > misses, "a letter whose font cannot be read now: missing"
  answer = (regular: f, index: 0, bold: "", boldIndex: 0, variable: false)
  run(3)
  check shape($Rune(0xA0F0), fUser).missing, "... known to be, not asked at each frame"
  let until = ticks + 1500
  while ticks < until: run()
  check not shape($Rune(0xA0F0), fUser).missing, "once the window stands it is looked for again"
  queue.add Event(kind: WindowResizeEvent, x: W, y: H)
  run(2)
  view = proc () = discard

# 6. Android's fallback list: the family of the letter's script, its bold
let xml = """<familyset>
<family name="sans-serif"><font weight="400" style="normal">Roboto.ttf</font></family>
<family lang="und-Arab" variant="elegant"><font weight="400" style="normal">Naskh.ttf</font></family>
<family lang="und-Thai"><font weight="400" style="normal">Serif.ttf</font>
  <font weight="700" style="normal">SerifBold.ttf</font></family>
<family lang="zh-Hans"><font weight="400" style="normal" index="2">CJK.ttc</font></family>
</familyset>"""
let fams = androidFamiliesIn(xml)
check fams.len == 3 and fams[1].lang == "und-Thai" and fams[2].fonts[0].index == 2,
      "the list's fallback families read: " & $fams.len
let ah = androidFallbackFor(fams, 0x0E01, [dir])
check ah.regular == serif and ah.bold == serifBold, "a Thai letter: its family's file and bold"
check androidFallbackFor(fams, 0x4E2D, [dir]).regular.len == 0, "a letter no file there has: none"

# 7. the system's own lookup here (fontconfig when there is one: what it finds has the letter)
systemFontFor = findSystemFontFor
setSystemFont(true)
let h = findSystemFontFor(0x4E2D)
if h.regular.len > 0:
  check parseFace(fontFileBytes(h.regular), h.index).glyphOf(0x4E2D) != 0,
        "the system's font for 中: " & h.regular.extractFilename & " has it"
else: echo "  (no font here has 中)"
setSystemFont(false)
check findSystemFontFor(0x4E2D).regular.len == 0, "no system font read: none asked"

removeDir(dir)
echo "font fallback tests passed (", passed, ")"
