## 0.99.48: India's scripts, Khmer and Myanmar shaped (`retroui/otshape`, `otindic`); 0.99.54: Sinhala, Tibetan,
## Javanese, Balinese and their like (`otuse`): words of ten of them give the very glyphs, places and advances HarfBuzz gives (tests/data/indic: Noto fonts cut to
## those letters, its answers beside them); a line of the interface lays them out from the font that
## has them; a caret steps over a syllable whole.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, sequtils, strutils, tables]
from std/unicode import Rune, toRunes, `$`
import retroui
import retroui/[otshape, ttf, typeset, widgets]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

const here = currentSourcePath().parentDir / "data" / "indic"
var fonts: Table[string, Face]
proc font(script: string): Face =
  if script notin fonts: fonts[script] = parseFace(readFile(here / script.toLowerAscii & ".ttf"))
  fonts[script]
proc letters(s: string): seq[int] = s.toRunes.mapIt(int(it))

# ---- the glyphs HarfBuzz gives ----------------------------------------------------------------------

var words: CountTable[string]
for l in lines(here / "expected.txt"):
  if l.startsWith("#") or l.len == 0: continue
  let p = l.split('\t')
  let cps = p[1].splitWhitespace.mapIt(parseHexInt(it))
  let got = font(p[0]).shape(cps, rtl = false).mapIt(
    $it.gid & ":" & $it.cluster & ":" & $it.xAdv & ":" & $it.xOff & ":" & $it.yOff).join(" ")
  if got != p[2]:
    echo p[0], " ", cps.mapIt($Rune(it)).join(""), "\n  HarfBuzz ", p[2], "\n  ours     ", got
    check false, "the same glyphs"
  words.inc p[0]
for k, n in words: check n >= 9, k & ": " & $n & " words as HarfBuzz shapes them"

# ---- what a character is -----------------------------------------------------------------------------------

check scriptOf(0x0915) == "Deva" and scriptOf(0x0BB0) == "Taml" and scriptOf(0x1780) == "Khmr" and
      scriptOf(0x0DC3) == "Sinh" and scriptOf(0x0F40) == "Tibt" and scriptOf(0xA98F) == "Java" and scriptOf(0x4E00) == "" and
      scriptOf(0x0964) == "" and scriptOf(ord('a')) == "Latn", "a character's script, a danda any's"
check "Deva".syllabic and "Mymr".syllabic and "Tibt".syllabic and "Bali".syllabic and not "Arab".syllabic and not "Thai".syllabic,
      "those drawn a syllable at a time"
check syllableSign(0x093F) and syllableSign(0x094D) and syllableSign(0x0902) and not syllableSign(0x0915) and
      not syllableSign(ord('a')) and not syllableSign(0x0967), "a vowel sign, a virama, a bindu belong to the letter before"

# ---- a damaged run ends --------------------------------------------------------------------------------------

for (f, s) in [("Tibt", "ྐྐྐྐྐྐྐྐྐྐྐྐ"), ("Java", "꧀꧀꧀ꦿꦿꦶꦶ"), ("Sinh", "්‍්‍්‍"), ("Bali", "᭄᭄ᬾᬾᬾ"),
               ("Tibt", "ཀ" & "\u0F71\u0F72".repeat(80))]:
  check font(f).shape(s.letters, rtl = false).len > 0, "signs with no letter in " & f & ": an end"
for s in ["िििि", "्््", "क्क्क्क्क्क्क्क्क्क्क्क", "़ँ्ा", "र्र्र्र्", "क\u200D\u200C्"]:
  discard font("Deva").shape(s.letters, rtl = false)
var long: seq[int]
for i in 0 ..< 400: long.add [0x0915, 0x094D, 0x0937, 0x093F][i mod 4]
check font("Deva").shape(long, rtl = false).len > 90, "signs with no letter, four hundred letters bound: an end"

# ---- the interface's own lines ------------------------------------------------------------------------------------

fakeDriver()
startApp("Indic", 400, 200)
setUserFont(readFile(here / "deva.ttf"))
let run = typeset.shape("किताब", fUser)
check run.glyphs.len == 5 and not run.missing, "a word laid out from its font"
let alone = font("Deva").shape("कि".letters, rtl = false)
check int(run.glyphs[0].gid) == alone[0].gid and alone[0].cluster == 1, "its first glyph the vowel sign written second"
check typeset.shape("क ि", fUser).glyphs.len >= 3, "a sign alone on a dotted circle"

# ---- a caret's steps ------------------------------------------------------------------------------------------------

proc steps(s: string): seq[string] =
  var i = 0
  while i < s.len:
    let n = clusterAfter(s, i)
    result.add s[i ..< n]
    doAssert clusterBefore(s, n) == i, s & " back from " & $n & " to " & $clusterBefore(s, n) & ", not " & $i
    i = n
check steps("किताब") == @["कि", "ता", "ब"], "a letter with its vowel sign is one step"
check steps("क्षत्रिय") == @["क्ष", "त्रि", "य"], "consonants bound by a virama too (" & steps("क्षत्रिय").join("|") & ")"
check steps("க்க") == @["க்", "க"], "Tamil's virama shows: two"
check steps("ක්‍රමය") == @["ක්‍ර", "ම", "ය"] and steps("ස්ත") == @["ස්", "ත"], "Sinhala's sign binds with a joiner, shows without"
check steps("བསྒྲུབས") == @["བ", "སྒྲུ", "བ", "ས"], "Tibetan's letters under a letter are its own"
check steps("ꦲꦏ꧀ꦱꦫ") == @["ꦲ", "ꦏ꧀ꦱ", "ꦫ"], "Javanese's too"
check steps("ab") == @["a", "b"] and steps("e\u0301!") == @["e\u0301", "!"], "other letters as before"

echo passed, " checks passed"
