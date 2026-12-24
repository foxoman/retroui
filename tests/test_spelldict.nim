## The kit's own spelling checker (0.99.48, `retroui/spelldict`): Hunspell's dictionaries read -- endings,
## beginnings, two of each, their conditions, words joined into one, capitals, flags of three kinds and
## numbers for them, another encoding --, what was meant; the languages an app brings
## (`spellFolder`); and the text boxes that check (`edit(spell = true)`): the red lines, not under the
## word being written, the menu's corrections, Ignore All.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
putEnv("RETRO_SPELL", "kit")          # (this one, whatever the system has)
import retroui, retroui/[spell, spelldict]
import retroui/uirelays/input
import harness

var passed = 0
proc check(ok: bool; what: string) =
  if not ok:
    echo "FAILED: ", what
    quit 1
  inc passed
  echo "  ok   ", what

const aff = """
SET UTF-8
TRY esianrtolcdugmphbyfvkwz
KEY qwertyuiop|asdfghjkl|zxcvbnm
REP 3
REP ie ei
REP ei ie
REP alot a_lot
MAP 1
MAP eéè
NOSUGGEST !
FORBIDDENWORD X
NEEDAFFIX N
KEEPCASE K
COMPOUNDBEGIN B
COMPOUNDMIDDLE M
COMPOUNDEND E
COMPOUNDMIN 3
ONLYINCOMPOUND O

SFX D Y 4
SFX D 0 d e
SFX D y ied [^aeiou]y
SFX D 0 ed [^ey]
SFX D 0 ed [aeiou]y

SFX S Y 3
SFX S y ies [^aeiou]y
SFX S 0 s [aeiou]y
SFX S 0 s [^y]

SFX L Y 1
SFX L 0 ful/Y .

SFX Y Y 1
SFX Y 0 ly .

PFX U Y 1
PFX U 0 un .
"""
const dic = """12
receive/DS
try/DS
play/DSU
care/LDS
paper/BEM
house/BME
the
NATO/K
cafèx
Muscat
damn/!
wrongish/X
bare/NS
a
lot
"""

let d = openSpellDict(aff, dic)
check d.words == 15, "its words are counted (" & $d.words & ")"
for w in ["receive", "received", "receives", "try", "tried", "tries", "play", "played", "unplayed",
          "careful", "carefully", "The", "THE", "Tried", "Muscat", "MUSCAT", "paperhouse", "housepaperhouse",
          "NATO", "bares", "damn"]:
  check d.spells(w), w & " is right"
for w in ["recieve", "tryed", "plaied", "unreceived", "carefullyly", "muscat", "Nato", "bare", "wrongish",
          "papertry", "hte"]:
  check not d.spells(w), w & " is not"
check d.suggests("recieve")[0] == "receive", "recieve: receive"
check d.suggests("hte")[0] == "the" and d.suggests("Hte")[0] == "The", "hte: the, and its capital kept"
check "a lot" in d.suggests("alot"), "alot: a lot"
check "damn" notin d.suggests("damm"), "a word never to be offered is not"
d.learn("Kaff")
check d.spells("Kaff") and "Kaff" in d.suggests("Kafff"), "a word learned is right, and offered"

# flags of two letters behind numbers, two endings on a beginning (as Arabic's), no title for the marks
const affAr = "SET UTF-8\nFLAG long\nAF 2\nAF WaAl\nAF Ha\nIGNORE \xD9\x8B\xD9\x8E\n" &
  "PFX Wa Y 1\nPFX Wa 0 و .\nPFX Al N 1\nPFX Al 0 ال .\nSFX Ha Y 1\nSFX Ha 0 ها .\nSFX At Y 1\nSFX At ة ات/2 ة\n"
let ar = openSpellDict(affAr, "2\nكتاب/WaAlHa\nمدرسة/WaAlAt\n")
for w in ["كتاب", "وكتاب", "الكتاب", "كتابها", "وكتابها", "مدرسات", "ومدرسات", "مدرساتها", "ومدرساتها", "كَتاب"]:
  check ar.spells(w), w & " is right"
for w in ["الكتابها", "كتابات", "مدرسةها"]: check not ar.spells(w), w & " is not"

# an old encoding, flags as numbers
let latin = openSpellDict("SET ISO8859-1\nFLAG num\nSFX 101 Y 1\nSFX 101 0 s .\n", "1\n\xE9t\xE9/101,7\n")
check latin.spells("été") and latin.spells("étés") and latin.spells("Étés") and not latin.spells("ete"),
      "a dictionary in ISO 8859-1"

# the checker of `retroui/spell`: the app's folder, each word in its script's language
let dir = getTempDir() / "retro-dict-" & $getCurrentProcessId()
createDir(dir)
writeFile(dir / "en_US.aff", aff)
writeFile(dir / "en_US.dic", dic)
spellFolder(dir)
check spellBackend() == "kit" and "en-US" in spellLanguages(), "the app's folder is its checker (" & spellBackend() & ")"
check isMisspelled("recieve") and not isMisspelled("receive"), "`isMisspelled` asks it"
spellIgnore("tryed")
check not isMisspelled("tryed"), "`spellIgnore`"

# ---- the text boxes
fakeDriver()
startApp("spelling", W, H)
smoothScrolling = false
setLook(lookClassic)

proc reds(r: Rect): int =
  for y in r.y ..< r.y + r.h:
    for x in r.x ..< r.x + r.w:
      let p = pixels[y * W + x]
      if ((p shr 16) and 255) > 200 and ((p shr 8) and 255) < 60 and (p and 255) < 60: inc result

var one = "receive teh"
var many = "the recieve\nplay tried"
var asks = true
var r1, r2, r3: Rect
view = proc () =
  discard button("first")
  r1 = ui.lastRect
  edit one, spell = asks
  r2 = ui.lastRect
  editArea many, lines = 4, spell = asks
  r3 = ui.lastRect
run(4)
check reds(r2) > 5, "a misspelled word in a box is underlined in red (" & $reds(r2) & ")"
check reds(r3) > 5, "... in a box of several lines too (" & $reds(r3) & ")"
asks = false
run(3)
check reds(r2) == 0 and reds(r3) == 0, "none where it was not asked for"
setSpellBoxes()
run(3)
check reds(r2) == 0 and reds(r3) > 5, "`setSpellBoxes`: every box of several lines"
setSpellBoxes(false)
asks = true
one = ""
run(2)
click(r2)
run(2)
typeText("hte")
run(2)
check reds(r2) == 0, "not under the word being written"
typeText(" the")
run(2)
check reds(r2) > 3, "but once the next has begun"
# a right click on it: the corrections, the first chosen
queue.add Event(kind: MouseDownEvent, x: r2.x + 10, y: r2.y + r2.h div 2, button: RightButton, clicks: 1)
queue.add Event(kind: MouseUpEvent, x: r2.x + 10, y: r2.y + r2.h div 2, button: RightButton)
run(3)
key(KeyDown)
key(KeyEnter)
run(3)
check one == "the the", "its menu's first correction is put in (" & one & ")"
check reds(r2) == 0, "and the line under it is gone"
# Ignore All
many = "zzyzx play"
run(3)
check reds(r3) > 5, "a word of nobody's is marked"
spellIgnore("zzyzx")
run(3)
check reds(r3) == 0, "ignored, it is not, at once"
removeDir(dir)
echo passed, " checks passed"
