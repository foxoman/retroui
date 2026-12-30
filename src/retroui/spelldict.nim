## The kit's own spelling checker: reads the dictionaries of Hunspell (an `.aff` of rules and a
## `.dic` of words -- LibreOffice's, Firefox's, free ones for a hundred languages) and answers
## whether a word is right and what was meant. In Nim alone, the same on every system: what
## `retroui/spell` uses where the system has no checker of its own -- a web page, Linux without
## Hunspell, a screen without a desktop (0.99.48).
##
## .. code-block:: nim
##   import retroui/spelldict
##   let d = openSpellDict(readFile("dict/en_US.aff"), readFile("dict/en_US.dic"))
##   echo d.spells("receive")          # true
##   echo d.suggests("recieve")        # @["receive", ...]
##
## The words stay as the file has them, one text and a table of where each is: English is
## 0.8 MB open, Arabic 6 MB. A word is looked for as it is, then without the endings and beginnings
## the rules let it have (two of each, as Arabic and Turkish pile them), then as words joined into
## one (German, Dutch, Norwegian).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, tables, algorithm]
import std/unicode except strip, split, splitWhitespace
import codepages

type
  FlagKind = enum fkChar, fkLong, fkNum

  Cond = seq[tuple[no: bool; any: bool; set: seq[int32]]]   ## what the root must end (or begin) with

  Affix = object
    flag: int32
    cross: bool             ## it goes together with one at the other end
    strip, add: string
    cont: string            ## the flags of the form it makes (raw, as in the file)
    cond: Cond

  SpellDict* = ref object
    ## A dictionary open in memory (`openSpellDict`).
    text: string                          ## the .dic file
    slots: seq[int32]                     ## where each word's line begins + 1, by its hash
    count: int
    kind: FlagKind
    aliases: seq[string]                  ## `AF`: a number stands for these flags
    pfx, sfx: seq[Affix]
    pfxAt, sfxAt: Table[uint32, seq[int32]]   ## the hash of what is added -> the affixes adding it
    pfxMost, sfxMost: int                 ## the longest of those, bytes
    tries: seq[string]                    ## the letters to try, the commonest first
    reps: seq[tuple[a, b: string]]
    maps: seq[seq[string]]                ## letters taken one for another (e, è, é)
    keys: string                          ## the keyboard's rows, "|" between
    iconv: seq[tuple[a, b: string]]
    oconv: seq[tuple[a, b: string]]
    ignored: seq[int32]
    fForbidden, fNeedAffix, fKeepCase, fNoSuggest, fOnlyIn, fCircumfix: int32
    fComp, fBegin, fMiddle, fEnd, fPermit, fCompForbid: int32
    compMin: int
    fullStrip: bool
    sharps: bool                          ## (German: SS for ß in capitals)
    mine: seq[string]                     ## words the program added (`learn`)
    turkic: bool                          ## (Turkish, Azeri: I and ı, İ and i are the pairs)

proc decodeText(s, charset: string): string =
  ## A file in one of the old encodings (`SET ISO8859-15`, `KOI8-R`, `microsoft-cp1251`) as UTF-8.
  var cs = charset.toLowerAscii
  if cs.startsWith("iso8859-"): cs = "iso-8859-" & cs[8 .. ^1]
  elif cs.startsWith("microsoft-cp"): cs = "windows-" & cs[12 .. ^1]
  elif cs.startsWith("cp12"): cs = "windows-" & cs[2 .. ^1]
  let t = table8(cs)
  result = newStringOfCap(s.len + s.len div 8)
  for c in s:
    if ord(c) < 0x80: result.add c
    else: result.add Rune(if t != nil: int(t[ord(c) - 0x80]) else: ord(c)).toUTF8

proc hashOf(s: openArray[char]): uint32 =
  result = 2166136261'u32
  for c in s: result = (result xor uint32(ord(c))) * 16777619'u32

# ---- flags ------------------------------------------------------------------------------------------

iterator flagsIn(kind: FlagKind; s: openArray[char]): int32 =
  var i = 0
  case kind
  of fkLong:
    while i + 1 < s.len:
      yield int32(ord(s[i])) * 256 + int32(ord(s[i + 1]))
      i += 2
  of fkNum:
    while i < s.len:
      var n = 0'i32
      while i < s.len and s[i] in '0' .. '9':
        if n < 100_000_000: n = n * 10 + int32(ord(s[i]) - 48)
        inc i
      yield n
      inc i
  of fkChar:
    while i < s.len:
      # (a flag is a character: UTF-8's or a byte)
      let c = ord(s[i])
      let n = if c < 0x80: 1 elif c >= 0xF0: 4 elif c >= 0xE0: 3 elif c >= 0xC0: 2 else: 1
      var v = 0'i32
      for k in 0 ..< min(n, s.len - i): v = (v shl 8) or int32(ord(s[i + k]))
      yield v
      i += n

proc oneFlag(d: SpellDict; s: string): int32 =
  for f in flagsIn(d.kind, s): return f
  -1

proc has(d: SpellDict; flags: openArray[char]; f: int32): bool =
  if f < 0 or flags.len == 0: return false
  if d.aliases.len > 0 and flags[0] in '0' .. '9':
    var n = 0
    for c in flags:
      if c notin '0' .. '9': break
      if n < 100_000_000: n = n * 10 + ord(c) - 48
    if n < 1 or n > d.aliases.len: return false
    for g in flagsIn(d.kind, d.aliases[n - 1]):
      if g == f: return true
    return false
  for g in flagsIn(d.kind, flags):
    if g == f: return true
  false

# ---- the words --------------------------------------------------------------------------------------

proc lineParts(d: SpellDict; at: int): tuple[wordEnd, flagA, flagB: int] =
  ## (a line of the .dic: the word's end, its flags)
  var i = at
  while i < d.text.len and d.text[i] notin {'\n', '\r', '\t'}:
    if d.text[i] == '/' and i > at and d.text[i - 1] != '\\': break
    if d.text[i] == ' ' and i + 3 < d.text.len and d.text[i + 3] == ':': break   # (" po:noun")
    inc i
  result.wordEnd = i
  if i < d.text.len and d.text[i] == '/':
    result.flagA = i + 1
    inc i
    while i < d.text.len and d.text[i] notin {'\n', '\r', '\t', ' '}: inc i
    result.flagB = i
  else: result = (i, i, i)

iterator entries(d: SpellDict; w: openArray[char]): tuple[a, b: int] =
  ## The flags of each entry of the word `w` (a word may have several).
  if d.slots.len > 0 and w.len > 0:
    let mask = uint32(d.slots.len - 1)
    var h = hashOf(w) and mask
    while d.slots[h] != 0:
      let at = int(d.slots[h]) - 1
      let p = lineParts(d, at)
      if p.wordEnd - at == w.len:
        var same = true
        for k in 0 ..< w.len:
          if d.text[at + k] != w[k]: (same = false; break)
        if same: yield (p.flagA, p.flagB)
      h = (h + 1) and mask

template flagged(d: SpellDict; e: tuple[a, b: int]; f: int32): bool =
  has(d, d.text.toOpenArray(e.a, e.b - 1), f)

# ---- conditions ---------------------------------------------------------------------------------------

proc parseCond(s: string): Cond =
  if s == ".": return
  let rs = toRunes(s)
  var i = 0
  while i < rs.len:
    let c = int32(rs[i])
    if c == ord('.'): result.add (false, true, @[])
    elif c == ord('['):
      inc i
      var no = false
      if i < rs.len and int32(rs[i]) == ord('^'): (no = true; inc i)
      var set: seq[int32]
      while i < rs.len and int32(rs[i]) != ord(']'):
        set.add int32(rs[i])
        inc i
      result.add (no, false, set)
    else: result.add (false, false, @[c])
    inc i

proc fits(c: Cond; root: string; atEnd: bool): bool =
  if c.len == 0: return true
  if atEnd:
    var i = root.len
    for k in countdown(c.high, 0):
      if i <= 0: return false
      dec i
      while i > 0 and (ord(root[i]) and 0xC0) == 0x80: dec i
      if c[k].any: continue
      if (int32(root.runeAt(i)) in c[k].set) == c[k].no: return false
  else:
    var i = 0
    for k in 0 .. c.high:
      if i >= root.len: return false
      var r: Rune
      fastRuneAt(root, i, r, true)
      if c[k].any: continue
      if (int32(r) in c[k].set) == c[k].no: return false
  true

# ---- reading the files ----------------------------------------------------------------------------------

proc fields(s: string): seq[string] =
  for f in s.splitWhitespace: result.add f

proc dropped(d: SpellDict; w: string): string =
  ## (without the letters `IGNORE` names: Arabic's vowel marks)
  if d.ignored.len == 0: return w
  for r in w.runes:
    if int32(r) notin d.ignored: result.add r.toUTF8

proc openSpellDict*(aff, dic: string): SpellDict =
  ## The dictionary of the two files' text, whatever encoding `aff` says they are in.
  let d = SpellDict(compMin: 3, fForbidden: -1, fNeedAffix: -1, fKeepCase: -1, fNoSuggest: -1, fOnlyIn: -1,
                    fCircumfix: -1, fComp: -1, fBegin: -1, fMiddle: -1, fEnd: -1, fPermit: -1, fCompForbid: -1)
  var aff = aff
  var charset = "ISO8859-1"
  for ln in aff.splitLines:
    if ln.len > 4 and ln.startsWith("SET") and ln[3] in {' ', '\t'}: (charset = ln[4 .. ^1].strip; break)
  let utf8 = charset.toUpperAscii in ["UTF-8", "UTF8"]
  if aff.startsWith("\xEF\xBB\xBF"): aff = aff[3 .. ^1]
  if not utf8: aff = decodeText(aff, charset)
  # (what kind of flags first: every line after is read by it)
  for ln in aff.splitLines:
    if ln.startsWith("FLAG"):
      let v = ln[4 .. ^1].strip.toLowerAscii
      d.kind = if v == "long": fkLong elif v == "num": fkNum else: fkChar
      break
  var cross: Table[string, bool]          # (the table a rule is in: said by its first line)
  var left: Table[string, int]
  for ln in aff.splitLines:
    if ln.len == 0 or ln[0] == '#': continue
    let f = fields(ln)
    if f.len < 2: 
      if f.len == 1 and f[0] == "FULLSTRIP": d.fullStrip = true
      elif f.len == 1 and f[0] == "CHECKSHARPS": d.sharps = true
      continue
    case f[0]
    of "AF":
      if d.aliases.len == 0 and f[1].allCharsInSet(Digits) and "AF" notin left: left["AF"] = 1
      else: d.aliases.add f[1]
    of "TRY":
      for r in f[1].runes: d.tries.add r.toUTF8
    of "KEY": d.keys = f[1]
    of "LANG": d.turkic = f[1].toLowerAscii.split('_')[0] in ["tr", "az", "crh"]
    of "REP":
      if f.len >= 3: d.reps.add (f[1].replace('_', ' '), f[2].replace('_', ' '))
      elif not f[1].allCharsInSet(Digits): d.reps.add (f[1], "")
    of "MAP":
      if not f[1].allCharsInSet(Digits):
        var m: seq[string]
        var i = 0
        let rs = toRunes(f[1])
        while i < rs.len:
          if int32(rs[i]) == ord('('):
            var g = ""
            inc i
            while i < rs.len and int32(rs[i]) != ord(')'): (g.add rs[i].toUTF8; inc i)
            m.add g
          else: m.add rs[i].toUTF8
          inc i
        d.maps.add m
    of "ICONV":
      if f.len >= 3: d.iconv.add (f[1], f[2])
    of "OCONV":
      if f.len >= 3: d.oconv.add (f[1], f[2])
    of "IGNORE":
      for r in f[1].runes: d.ignored.add int32(r)
    of "FORBIDDENWORD": d.fForbidden = d.oneFlag(f[1])
    of "NEEDAFFIX", "PSEUDOROOT": d.fNeedAffix = d.oneFlag(f[1])
    of "KEEPCASE": d.fKeepCase = d.oneFlag(f[1])
    of "NOSUGGEST": d.fNoSuggest = d.oneFlag(f[1])
    of "ONLYINCOMPOUND": d.fOnlyIn = d.oneFlag(f[1])
    of "CIRCUMFIX": d.fCircumfix = d.oneFlag(f[1])
    of "COMPOUNDFLAG": d.fComp = d.oneFlag(f[1])
    of "COMPOUNDBEGIN": d.fBegin = d.oneFlag(f[1])
    of "COMPOUNDMIDDLE": d.fMiddle = d.oneFlag(f[1])
    of "COMPOUNDEND", "COMPOUNDLAST": d.fEnd = d.oneFlag(f[1])
    of "COMPOUNDPERMITFLAG": d.fPermit = d.oneFlag(f[1])
    of "COMPOUNDFORBIDFLAG": d.fCompForbid = d.oneFlag(f[1])
    of "COMPOUNDMIN": d.compMin = (try: max(1, parseInt(f[1])) except ValueError: 3)
    of "PFX", "SFX":
      let key = f[0] & f[1]
      if left.getOrDefault(key) == 0 and f.len >= 4 and f[2] in ["Y", "N"] and f[3].allCharsInSet(Digits):
        cross[key] = f[2] == "Y"
        left[key] = (try: parseInt(f[3]) except ValueError: 0)
        continue
      if f.len < 4: continue
      left[key] = max(0, left.getOrDefault(key) - 1)
      var a = Affix(flag: d.oneFlag(f[1]), cross: cross.getOrDefault(key))
      a.strip = if f[2] == "0": "" else: f[2]
      var add = f[3]
      let slash = add.find('/')
      if slash >= 0:
        a.cont = add[slash + 1 .. ^1]
        add = add[0 ..< slash]
      a.add = dropped(d, if add == "0": "" else: add)
      if f.len >= 5 and not f[4].startsWith("#"): a.cond = parseCond(f[4])
      if f[0] == "PFX":
        d.pfxAt.mgetOrPut(hashOf(a.add), @[]).add int32(d.pfx.len)
        d.pfxMost = max(d.pfxMost, a.add.len)
        d.pfx.add a
      else:
        d.sfxAt.mgetOrPut(hashOf(a.add), @[]).add int32(d.sfx.len)
        d.sfxMost = max(d.sfxMost, a.add.len)
        d.sfx.add a
    else: discard
  # the words: the file as it is, and where each begins
  d.text = if utf8: dic else: decodeText(dic, charset)
  if d.ignored.len > 0:
    var t = newStringOfCap(d.text.len)
    for r in d.text.runes:
      if int32(r) notin d.ignored: t.add r.toUTF8
    d.text = t
  var starts: seq[int32]
  var i = 0
  var first = true
  while i < d.text.len:
    var e = i
    while e < d.text.len and d.text[e] != '\n': inc e
    var p = i
    if first and d.text.toOpenArray(i, min(i + 2, d.text.high)) == ['\xEF', '\xBB', '\xBF']: p = i + 3
    var number = first
    if first:
      for k in p ..< e:
        if d.text[k] notin Digits + {' ', '\r', '\t'}: number = false
    if not number and e > p and d.text[p] notin {'\r', '\n', '\t'}: starts.add int32(p)
    first = false
    i = e + 1
  d.count = starts.len
  var size = 16
  while size < starts.len * 2: size *= 2
  d.slots = newSeq[int32](size)
  let mask = uint32(size - 1)
  for s in starts:
    let p = lineParts(d, int(s))
    if p.wordEnd <= int(s): continue
    var h = hashOf(d.text.toOpenArray(int(s), p.wordEnd - 1)) and mask
    while d.slots[h] != 0: h = (h + 1) and mask
    d.slots[h] = s + 1
  d

proc learn*(d: SpellDict; word: string) =
  ## `word` is right from now on, and offered: the user's own.
  if word.len > 0 and word notin d.mine: d.mine.add word

proc words*(d: SpellDict): int = d.count
  ## How many words its file lists (their forms are many more).

# ---- is it a word -----------------------------------------------------------------------------------------

iterator sfxOf(d: SpellDict; w: string): (int, string) =
  ## The endings `w` may have, and what is left with what they took put back.
  for n in 0 .. min(d.sfxMost, w.len - (if d.fullStrip: 0 else: 1)):
    if n > 0 and (ord(w[w.len - n]) and 0xC0) == 0x80: continue
    let l = d.sfxAt.getOrDefault(hashOf(w.toOpenArray(w.len - n, w.high)))
    for k in l:
      let a = addr d.sfx[k]
      if a.add.len != n or not w.endsWith(a.add): continue
      let root = w[0 ..< w.len - n] & a.strip
      if root.len > 0 and a.cond.fits(root, true): yield (int(k), root)

iterator pfxOf(d: SpellDict; w: string): (int, string) =
  for n in 0 .. min(d.pfxMost, w.len - (if d.fullStrip: 0 else: 1)):
    if n < w.len and (ord(w[n]) and 0xC0) == 0x80: continue
    let l = d.pfxAt.getOrDefault(hashOf(w.toOpenArray(0, n - 1)))
    for k in l:
      let a = addr d.pfx[k]
      if a.add.len != n or not w.startsWith(a.add): continue
      let root = a.strip & w[n .. ^1]
      if root.len > 0 and a.cond.fits(root, false): yield (int(k), root)

type Want = object
  ## What a form must be to count: a word by itself, or a part of a joined one.
  part: int32               ## the flag it must have (-1: none)
  part2: int32
  keepCase: bool            ## (another case than the dictionary's: not those that keep theirs)
  suggest: bool             ## (for a suggestion: not those never to be offered)
  inside: bool              ## (a part of a joined word)

proc rootOk(d: SpellDict; e: tuple[a, b: int]; w: Want; bare: bool): bool =
  if d.flagged(e, d.fForbidden): return false
  if bare and d.flagged(e, d.fNeedAffix): return false
  if not w.inside and d.flagged(e, d.fOnlyIn): return false
  if w.keepCase and d.flagged(e, d.fKeepCase): return false
  if w.suggest and d.flagged(e, d.fNoSuggest): return false
  true

proc partOk(d: SpellDict; e: tuple[a, b: int]; cont: string; w: Want): bool =
  ## (it may be that part of a joined word: by its own flags, or its ending's)
  if w.part < 0 and w.part2 < 0: return true
  d.flagged(e, w.part) or d.flagged(e, w.part2) or d.has(cont, w.part) or d.has(cont, w.part2)

proc known(d: SpellDict; w: string; want: Want): bool =
  ## `w`, as it is written, is a word of the dictionary or a form of one.
  for e in d.entries(w):
    if d.flagged(e, d.fForbidden): return false
    if d.rootOk(e, want, true) and d.partOk(e, "", want): return true
  # one ending, or two
  for (k, root) in d.sfxOf(w):
    let s = addr d.sfx[k]
    if d.has(s.cont, d.fNeedAffix) or d.has(s.cont, d.fCircumfix): continue
    if not want.inside and d.has(s.cont, d.fOnlyIn): continue
    for e in d.entries(root):
      if d.flagged(e, s.flag) and d.rootOk(e, want, false) and d.partOk(e, s.cont, want): return true
    for (k2, root2) in d.sfxOf(root):
      let s2 = addr d.sfx[k2]
      if s2.cont.len == 0 or not d.has(s2.cont, s.flag): continue
      for e in d.entries(root2):
        if d.flagged(e, s2.flag) and d.rootOk(e, want, false) and d.partOk(e, s.cont, want): return true
  # a beginning, alone or with an ending or two
  for (k, root) in d.pfxOf(w):
    let p = addr d.pfx[k]
    if not want.inside and d.has(p.cont, d.fOnlyIn): continue
    let needs = d.has(p.cont, d.fNeedAffix)
    let circ = d.has(p.cont, d.fCircumfix)
    if not needs and not circ:
      for e in d.entries(root):
        if d.flagged(e, p.flag) and d.rootOk(e, want, false) and d.partOk(e, p.cont, want): return true
    if not p.cross and p.cont.len == 0: continue
    for (k2, root2) in d.sfxOf(root):
      let s = addr d.sfx[k2]
      if not (p.cross and s.cross): continue
      if circ != d.has(s.cont, d.fCircumfix): continue
      if not want.inside and d.has(s.cont, d.fOnlyIn): continue
      for e in d.entries(root2):
        if not d.rootOk(e, want, false) or not d.partOk(e, s.cont, want): continue
        let hasP = d.flagged(e, p.flag)
        let hasS = d.flagged(e, s.flag)
        if (hasP and hasS) or (hasS and d.has(s.cont, p.flag)) or (hasP and d.has(p.cont, s.flag)): return true
      for (k3, root3) in d.sfxOf(root2):
        let s2 = addr d.sfx[k3]
        if s2.cont.len == 0 or not d.has(s2.cont, s.flag): continue
        for e in d.entries(root3):
          if not d.flagged(e, s2.flag) or not d.rootOk(e, want, false) or not d.partOk(e, s.cont, want): continue
          if d.flagged(e, p.flag) or d.has(s2.cont, p.flag) or d.has(s.cont, p.flag): return true
  false

proc joined(d: SpellDict; w: string; first: bool; depth: int; suggest: bool): bool =
  ## `w` is words joined into one, each with the flag its place wants.
  if d.fComp < 0 and d.fBegin < 0 or depth > 5: return false
  let n = w.runeLen
  if not first:
    if n >= d.compMin and
       d.known(w, Want(part: d.fEnd, part2: d.fComp, inside: true, suggest: suggest)): return true
  if n < 2 * d.compMin: return false
  var i = 0
  var count = 0
  while i < w.len:
    var r: Rune
    fastRuneAt(w, i, r, true)
    inc count
    if count < d.compMin or n - count < d.compMin: continue
    let a = w[0 ..< i]
    if d.known(a, Want(part: (if first: d.fBegin else: d.fMiddle), part2: d.fComp, inside: true, suggest: suggest)) and
       d.joined(w[i .. ^1], false, depth + 1, suggest): return true
  false

type Case = enum caNone, caFirst, caAll, caMixed

proc low(d: SpellDict; r: Rune): Rune =
  if d.turkic and int32(r) == ord('I'): Rune(0x131)
  elif d.turkic and int32(r) == 0x130: Rune(ord('i'))
  else: r.toLower

proc up(d: SpellDict; r: Rune): Rune =
  if d.turkic and int32(r) == ord('i'): Rune(0x130)
  elif d.turkic and int32(r) == 0x131: Rune(ord('I'))
  else: r.toUpper

proc caseOf(d: SpellDict; w: string): Case =
  var ups, lows, i = 0
  var firstUp = false
  for r in w.runes:
    if d.low(r) != r:
      inc ups
      if i == 0: firstUp = true
    elif d.up(r) != r: inc lows
    inc i
  if ups == 0: caNone
  elif lows == 0 and ups > 1: caAll
  elif firstUp and ups == 1: caFirst
  else: caMixed

proc lowered(d: SpellDict; w: string): string =
  for r in w.runes: result.add d.low(r).toUTF8

proc titled(d: SpellDict; w: string): string =
  var first = true
  for r in w.runes:
    result.add (if first: d.up(r) else: r).toUTF8
    first = false

proc put(w: string; pairs: seq[tuple[a, b: string]]): string =
  if pairs.len == 0: return w
  var i = 0
  while i < w.len:
    var best = -1
    for k, p in pairs:
      if p.a.len > 0 and w.continuesWith(p.a, i) and (best < 0 or p.a.len > pairs[best].a.len): best = k
    if best >= 0:
      result.add pairs[best].b
      i += pairs[best].a.len
    else:
      result.add w[i]
      inc i

proc right(d: SpellDict; w: string; suggest = false): bool =
  if d.mine.len > 0 and (w in d.mine): return true
  let a = Want(part: -1, part2: -1, suggest: suggest)
  if d.known(w, a) or d.joined(w, true, 0, suggest): return true
  let c = d.caseOf(w)
  let k = Want(part: -1, part2: -1, keepCase: true, suggest: suggest)
  case c
  of caFirst:
    let l = d.lowered(w)
    return d.known(l, k) or d.joined(l, true, 0, suggest)
  of caAll:
    let l = d.lowered(w)
    if d.known(l, k) or d.known(d.titled(l), k) or d.joined(l, true, 0, suggest) or
       d.joined(d.titled(l), true, 0, suggest): return true
    if d.sharps and "ss" in l:
      let s = l.replace("ss", "ß")
      return d.known(s, k) or d.known(d.titled(s), k)
  else: discard
  false

proc spells*(d: SpellDict; word: string): bool =
  ## `word` is right: in the dictionary as it is, as a form of a word its rules make, or as words
  ## joined where the language joins them. A capital at a sentence's start and a word all in
  ## capitals are the word.
  let w = put(dropped(d, word), d.iconv)
  if w.len == 0 or w.len > 400: return true
  for e in d.entries(w):
    if d.flagged(e, d.fForbidden): return false
  if d.right(w): return true
  # (words with a hyphen or an apostrophe between: each is one)
  if '-' in w:
    var all = true
    for part in w.split('-'):
      if part.len > 0 and not d.right(part): (all = false; break)
    return all
  false

# ---- what was meant ------------------------------------------------------------------------------------------

proc apart(a, b: seq[Rune]; most: int): int =
  ## How many letters to change, add, take out or swap to make `a` into `b` (more than `most`: most + 1).
  if abs(a.len - b.len) > most: return most + 1
  var r0 = newSeq[int](b.len + 1)
  var r1 = newSeq[int](b.len + 1)
  var r2 = newSeq[int](b.len + 1)
  for j in 0 .. b.len: r1[j] = j
  for i in 1 .. a.len:
    r2[0] = i
    var least = i
    for j in 1 .. b.len:
      let same = a[i - 1] == b[j - 1]
      r2[j] = min(min(r1[j] + 1, r2[j - 1] + 1), r1[j - 1] + ord(not same))
      if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]: r2[j] = min(r2[j], r0[j - 2] + 1)
      least = min(least, r2[j])
    if least > most: return most + 1
    swap(r0, r1)
    swap(r1, r2)
  r1[b.len]

proc suggests*(d: SpellDict; word: string; max = 8): seq[string] =
  ## What `word` may have been meant to be, the likeliest first.
  let given = put(dropped(d, word), d.iconv)
  let c = d.caseOf(given)
  let w = if c == caAll or c == caFirst: d.lowered(given) else: given
  if w.len == 0 or w.runeLen > 40: return
  var found: seq[tuple[w: string; score: int]]
  proc offer(s: string; score: int) =
    # (each as it is; a name keeps its capital)
    for f in found.mitems:
      if f.w == s:
        f.score = min(f.score, score)
        return
    if s != w and d.right(s, true): found.add (s, score)
    elif c == caFirst or s == w:
      let t = d.titled(s)
      if t != s and (t in d.mine or d.known(t, Want(part: -1, part2: -1, suggest: true))): found.add (t, score)
  # the language's own common mistakes
  for (a, b) in d.reps:
    if a.len == 0: continue
    if a[0] == '^' and a.len > 1:
      let whole = a[^1] == '$'
      let q = if whole: a[1 .. ^2] else: a[1 .. ^1]
      if w.startsWith(q) and (not whole or w.len == q.len): offer(b & w[q.len .. ^1], 0)
    elif a[^1] == '$' and a.len > 1:
      if w.endsWith(a[0 .. ^2]): offer(w[0 ..< w.len - a.len + 1] & b, 0)
    else:
      var i = w.find(a)
      while i >= 0:
        let s = w[0 ..< i] & b & w[i + a.len .. ^1]
        if ' ' in s:
          var all = true
          for part in s.split(' '):
            if part.len == 0 or not d.right(part, true): (all = false; break)
          if all: found.add (s, 1)
        else: offer(s, 0)
        i = w.find(a, i + 1)
  let rs = toRunes(w)
  proc joinedRunes(rs: seq[Rune]): string =
    for r in rs: result.add r.toUTF8
  # letters taken one for another: é for e, ى for ي
  for m in d.maps:
    for x in m:
      var i = w.find(x)
      while i >= 0:
        for y in m:
          if y != x: offer(w[0 ..< i] & y & w[i + x.len .. ^1], 1)
        i = w.find(x, i + 1)
  # two letters the wrong way round
  for i in 0 ..< rs.len - 1:
    if rs[i] == rs[i + 1]: continue
    var t = rs
    swap(t[i], t[i + 1])
    offer(joinedRunes(t), if i == 0: 3 else: 1)
  # one left out
  for i in 0 .. rs.len:
    for k, l in d.tries:
      let q = l.runeAt(0)
      var t = rs
      t.insert(q, i)
      # (a letter that should be double is left out most)
      let double = (i > 0 and rs[i - 1] == q) or (i < rs.len and rs[i] == q)
      offer(joinedRunes(t), if double: 1 elif i == 0: 4 else: 2)
  # one too many
  for i in 0 ..< rs.len:
    var t = rs
    t.delete(i)
    let double = i > 0 and rs[i - 1] == rs[i]
    if t.len > 0: offer(joinedRunes(t), if double: 1 elif i == 0: 4 else: 2)
  # one wrong: its neighbour on the keyboard first
  let keys = toRunes(d.keys)
  for i in 0 ..< rs.len:
    for l in d.tries:
      let q = l.runeAt(0)
      if q == rs[i]: continue
      var t = rs
      t[i] = q
      var near = false
      for k in 0 ..< keys.len - 1:
        if (keys[k] == rs[i] and keys[k + 1] == q) or (keys[k] == q and keys[k + 1] == rs[i]): near = true
      offer(joinedRunes(t), if near: 2 elif i == 0: 5 else: 3)
  # two words written as one
  if found.len < max:
    var i = 0
    while i < w.len:
      var r: Rune
      fastRuneAt(w, i, r, true)
      if i >= w.len: break
      let (a, b) = (w[0 ..< i], w[i .. ^1])
      if (a.runeLen > 1 or a in ["a", "I", "و"]) and b.runeLen > 1 and d.right(a, true) and d.right(b, true):
        found.add (a & " " & b, 6)
  # nothing near: the words of the dictionary that look like it
  if found.len == 0:
    var near: seq[tuple[w: string; score: int]]
    let most = if rs.len <= 5: 2 else: 3
    for s in d.slots:
      if s == 0: continue
      let at = int(s) - 1
      let p = lineParts(d, at)
      let n = p.wordEnd - at
      if abs(n - w.len) > 2 * most: continue
      # (the first letter is seldom wrong)
      if d.text[at] != w[0] and d.text[at].toLowerAscii != w[0]: continue
      let cand = d.text[at ..< p.wordEnd]
      let far = apart(rs, toRunes(d.lowered(cand)), most)
      if far <= most and d.right(cand, true): near.add (cand, 10 + far)
    near.sort(proc (a, b: (string, int)): int = (if a[1] != b[1]: a[1] - b[1] else: cmp(a[0], b[0])))
    if near.len > max: near.setLen(max)
    found.add near
  # (as they came where they are as likely: the letters tried are the commonest first)
  found.sort(proc (a, b: tuple[w: string; score: int]): int = a.score - b.score)
  for f in found:
    var s = put(f.w, d.oconv)
    if c == caFirst: s = d.titled(s)
    elif c == caAll:
      var u = ""
      for r in s.runes: u.add d.up(r).toUTF8
      s = u
    if s notin result: result.add s
    if result.len >= max: break
