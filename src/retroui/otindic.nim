# The scripts of India -- Devanagari (Hindi, Marathi, Nepali), Bengali, Gurmukhi, Gujarati, Odia,
# Tamil, Telugu, Kannada, Malayalam -- and Khmer and Myanmar (0.99.48): a part of `retroui/otshape`.
#
# Their letters are not drawn in the order they are written: a vowel sign written after its
# consonant stands before it, a Ra before others becomes a hook over the last, consonants with a
# virama between them become one shape. A run is cut in syllables, each put in order before the
# font's basic forms are made and again after them, as the OpenType specifications of these scripts
# say and HarfBuzz does: the glyphs are its glyphs (tests/test_indic.nim).
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

const
  imRphf = 0
  imPref = 1
  imBlwf = 2
  imAbvf = 3
  imHalf = 4
  imPstf = 5
  imInit = 6
  imCfar = 7
  iwRphf = 0
  iwPref = 1
  iwBlwf = 2
  iwPstf = 3
  iwVatu = 4
  consonants = {'C', 'K', 'a', 'c', 'V', 'P', 'D'}
  joiners = {'0', '1'}
  vowelSigns = {'M', 'm'}
  # what a syllable is
  syConsonant = 1'u8
  syVowel = 2'u8
  syStandalone = 3'u8
  sySymbol = 4'u8
  syBroken = 5'u8
  syOther = 6'u8

proc indicOf(u: int): tuple[cat: char; pos: IndicPos] =
  ## (a character's kind and place)
  case u
  of 0x200C: return ('0', ipEnd)
  of 0x200D: return ('1', ipEnd)
  of 0x25CC: return ('D', ipBase)
  of 0x30 .. 0x39, 0x00A0, 0x00D7, 0x00B2, 0x00B3, 0x2012 .. 0x2014, 0x2022, 0x25FB .. 0x25FE: return ('P', ipBase)
  of 0x11301 .. 0x11303: return ('S', ipSmvd)
  of 0x1133B, 0x1133C: return ('N', ipEnd)
  of 0xFE00 .. 0xFE0F: return ('u', ipEnd)
  else: discard
  if u < 0x0900: return ('.', ipEnd)
  var at = 0
  for (a, b) in indicRanges:
    if u in a .. b:
      let i = 2 * (at + u - a)
      return (indicTable[i], IndicPos(ord(indicTable[i + 1]) - ord('a')))
    at += b - a + 1
  ('.', ipEnd)

proc syllableSign*(cp: int): bool =
  ## (0.99.48) A character of India's scripts, Khmer or Myanmar that belongs to the letter before it: a
  ## vowel sign, a virama, a nukta, a bindu: no caret stands before it.
  if cp in 0x0D80 .. 0x1CCF or cp in 0xA800 .. 0xABFF or cp in 0x11100 .. 0x1114F:
    when syllableShapers:
      if scriptOfChar(cp).syllabic and indicOf(cp).cat == '.': return genCat(cp) in {gcMn, gcMc, gcMe}
  if cp notin 0x0900 .. 0x0D7F and cp notin 0x1000 .. 0x109F and cp notin 0x1780 .. 0x17FF and
     cp notin 0xA8E0 .. 0xA8FF and cp notin 0xA9E0 .. 0xA9FF and cp notin 0xAA60 .. 0xAA7F: return false
  when syllableShapers: indicOf(cp).cat notin {'.', 'C', 'V', 'a', 'P', 'K', 'R', 's'}
  else: false

proc joinsNext*(cp: int): bool {.inline.} =
  ## (0.99.48) A virama that binds the consonant after it to the one before: one step of the caret
  ## (not Tamil's, which shows).
  ## (0.99.54) Javanese's pangkon, Balinese's adeg adeg, Tai Tham's sakot and the stackers of Sundanese,
  ## Meetei Mayek and Chakma.
  cp in [0x094D, 0x09CD, 0x0A4D, 0x0ACD, 0x0B4D, 0x0C4D, 0x0CCD, 0x0D4D, 0x1039, 0x17D2, 0xA9C0, 0x1B44, 0x1A60, 0x1BAB,
         0xAAF6, 0x11133]

template cat(x: GInfo): char = char(x.action)
template ipos(x: GInfo): IndicPos = IndicPos(x.place)
template `cat=`(x: var GInfo; c: char) = x.action = uint8(c)
template `ipos=`(x: var GInfo; p: IndicPos) = x.place = uint8(p)

proc isIn(x: GInfo; kinds: set[char]): bool {.inline.} =
  ## (of these kinds, and still the letter it was: one made of several is not)
  (x.gprops and gpLigated) == 0 and x.cat in kinds
proc isHalant(x: GInfo): bool {.inline.} = x.isIn({'H'})
proc isConsonant(x: GInfo): bool {.inline.} = x.isIn(consonants)
proc isJoiner(x: GInfo): bool {.inline.} = x.isIn(joiners)
proc ligatedWhole(x: GInfo): bool {.inline.} =
  (x.gprops and gpLigated) != 0 and (x.gprops and gpMultiplied) == 0

# ---- syllables: every way their grammar can be read at once, a bit a character ------------------------------

type Reach = uint64           ## Where a reading may stand now: bit i, before the i-th character.

type SyllableScan = object
  kinds: array[63, char]
  n: int

proc one(s: SyllableScan; at: Reach; of0: set[char]): Reach =
  ## (one character of these kinds taken)
  var a = at
  while a != 0:
    let i = countTrailingZeroBits(a)
    if i < s.n and s.kinds[i] in of0: result = result or (1'u64 shl (i + 1))
    a = a and (a - 1)

template opt(s: SyllableScan; at: Reach; of0: set[char]): Reach = at or s.one(at, of0)

proc many(s: SyllableScan; at: Reach; of0: set[char]): Reach =
  ## (any number of them)
  result = at
  while true:
    let more = result or s.one(result, of0)
    if more == result: return
    result = more

proc longest(r: Reach): int = (if r == 0: 0 else: 63 - countLeadingZeroBits(r))

proc indicTail(s: SyllableScan; at: Reach): Reach =
  ## (what may follow a base: halants with their consonants, a medial, a halant alone or vowel
  ## signs, the signs that end it)
  template nukta(r: Reach): Reach = (block:
    # ((ZWNJ? RS)? (N N?)?)
    let r0 = r
    let a = r0 or s.one(r0 or s.one(r0, {'0'}), {'r'})
    a or s.opt(s.one(a, {'N'}), {'N'}))
  template halantGroup(r: Reach): Reach = (block:
    let h = s.one(s.opt(r, joiners), {'H'})
    h or s.opt(s.one(h, {'1'}), {'N'}))
  result = at
  while true:
    let g = halantGroup(result)
    if g == 0: break
    let c = s.one(g, {'C', 'a'})
    let more = nukta(s.opt(c, {'1'}))
    if c == 0 or (result or more) == result: break
    result = result or more
  result = s.opt(result, {'c'})
  block:
    let start = result
    let fin = halantGroup(start) or s.one(s.one(start, {'H'}), {'0'})
    var m = start
    while true:
      let z = s.many(m, joiners)
      let sign = s.one(z, {'M'}) or s.one(s.opt(z, {'S'}), {'m'})
      let more = m or s.opt(s.opt(sign, {'N'}), {'H'})
      if more == m: break
      m = more
    result = start or fin or m
  block:
    let z = s.opt(result, joiners)
    let sm = s.one(z, {'S', 'q'})
    result = result or s.opt(s.opt(sm, {'S', 'q'}), {'0'})
    result = s.many(result, {'A'})

proc indicSyllable(s: SyllableScan): tuple[len: int; kind: uint8] =
  ## The longest syllable at the start of `s`, and what it is.
  template nukta(r: Reach): Reach = (block:
    let r0 = r
    let a = r0 or s.one(r0 or s.one(r0, {'0'}), {'r'})
    a or s.opt(s.one(a, {'N'}), {'N'}))
  template tail(r: Reach): Reach = (block:
    let r1 = r
    if r1 == 0: 0'u64 else: s.indicTail(r1))
  let start = 1'u64
  let ra = s.one(s.one(start, {'a'}), {'H'}) or s.one(start, {'R'})      # (Ra + virama, or the dot)
  let lead = s.opt(start, {'R', 'K'})
  template best(r: Reach; k: uint8) =
    let l = longest(r)
    if l > result.len: result = (l, k)
  best(tail(nukta(s.opt(s.one(lead, {'C', 'a'}), {'1'}))), syConsonant)
  block:
    let v = nukta(s.one(start or ra, {'V'}))
    best(s.one(v, {'1'}) or tail(v), syVowel)
  best(tail(nukta(s.one(lead, {'P'}) or s.one(start or ra, {'D'}))), syStandalone)
  block:
    let y = s.opt(s.one(start, {'s'}), {'N'})
    if y != 0:
      let sm = s.one(s.opt(y, joiners), {'S', 'q'})
      best(s.many(y or s.opt(s.opt(sm, {'S', 'q'}), {'0'}), {'A'}), sySymbol)
  best(tail(nukta(start or ra)), syBroken)
  if result.len == 0: result = (1, syOther)

proc khmerSyllable(s: SyllableScan): tuple[len: int; kind: uint8] =
  proc tail(s: SyllableScan; at: Reach): Reach =
    ## (Robatic? (H cn)* (H | the signs))
    proc cn(s: SyllableScan; r: Reach): Reach =
      let c = s.one(r, {'C', 'a', 'V'})
      c or s.one(s.opt(c, joiners), {'b'})
    template xs(r: Reach): Reach = (block:
      var a = r
      while true:
        let more = a or s.one(s.many(a, joiners), {'x'})
        if more == a: break
        a = more
      a)
    var r = s.opt(at, {'b'})
    while true:
      let more = r or s.cn(s.one(r, {'H'}))
      if more == r: break
      r = more
    let halant = s.one(r, {'H'})
    var m = xs(r)
    m = xs(s.opt(m, {'<'}))
    m = xs(s.opt(m, {'v'}))
    m = xs(m or s.one(s.opt(m, joiners), {'^'}))
    m = xs(s.opt(m, {'>'}))
    m = m or s.one(s.one(m, {'H'}), {'C', 'a', 'V'})
    r or halant or s.many(m, {'y'})
  let c = s.one(1'u64, {'C', 'a', 'V'})
  let base = c or s.one(s.opt(c, joiners), {'b'}) or s.one(1'u64, {'P', 'D'})
  let l = longest(if base == 0: 0'u64 else: s.tail(base))
  let broken = longest(s.tail(1'u64))
  if l >= broken and l > 0: (l, syConsonant)
  elif broken > 0: (broken, syBroken)
  else: (1, syOther)

proc myanmarSyllable(s: SyllableScan): tuple[len: int; kind: uint8] =
  proc tail(s: SyllableScan; at: Reach): Reach =
    var r = at
    while true:
      let more = r or s.opt(s.one(s.one(r, {'H'}), {'C', 'a', 'V'}), {'u'})
      if more == r: break
      r = more
    let halant = s.one(r, {'H'})
    r = s.many(r, {'z'})
    # (the medials)
    r = s.opt(s.opt(s.opt(r, {'j'}), {'z'}), {'e'})
    block:
      let w = s.opt(s.opt(s.one(r, {'w'}), {'h'}), {'l'})
      let h = s.opt(s.one(r, {'h'}), {'l'})
      r = r or s.opt(w or h or s.one(r, {'l'}), {'z'})
    # (the vowels)
    while true:
      let more = r or s.opt(s.one(r, {'<'}), {'u'})
      if more == r: break
      r = more
    r = s.many(s.many(s.many(r, {'^'}), {'v'}), {'A'})
    r = r or s.opt(s.one(r, {'d'}), {'z'})
    while true:
      var v = s.opt(s.opt(s.one(r, {'>'}), {'h'}), {'l'})
      v = s.many(s.many(s.many(v, {'z'}), {'^'}), {'A'})
      v = v or s.opt(s.one(v, {'d'}), {'z'})
      if (r or v) == r: break
      r = r or v
    # (the tones)
    while true:
      let t = s.one(r, {'S'}) or s.opt(s.opt(s.many(s.one(r, {'t'}), {'A'}), {'d'}), {'z'})
      if (r or t) == r: break
      r = r or t
    halant or s.opt(r, joiners)
  let kinzi = s.one(s.one(s.one(1'u64, {'a'}), {'z'}), {'H'})
  let base = s.one(s.opt(1'u64, {'K'}) or kinzi, {'C', 'a', 'V', 'P', 'D'})
  let l = longest(if base == 0: 0'u64 else: s.tail(s.opt(base, {'u'})))
  if l > 0: return (l, syConsonant)
  if s.kinds[0] in joiners: return (1, syOther)
  let broken = longest(s.tail(s.opt(1'u64 or kinzi, {'u'})))
  if broken > 0: (broken, syBroken) else: (1, syOther)

proc findSyllables(b: Buf; kind: SyllableKind) =
  ## Each glyph's syllable: a number (from 1 to 15, told apart from its neighbours') and what it is.
  var at = 0
  var serial = 1'u8
  var s: SyllableScan
  while at < b.len:
    s.n = min(b.len - at, s.kinds.len)
    for i in 0 ..< s.n: s.kinds[i] = b.info[at + i].cat
    let (n, k) = case kind
                 of skIndic: s.indicSyllable()
                 of skKhmer: s.khmerSyllable()
                 else: s.myanmarSyllable()
    for i in at ..< at + n: b.info[i].syllable = (serial shl 4) or k
    if k == syBroken: b.hasBroken = true
    at += n
    serial = if serial == 15: 1'u8 else: serial + 1

iterator syllables(b: Buf): tuple[start, stop: int; kind: uint8] =
  var at = 0
  while at < b.len:
    var stop = at + 1
    while stop < b.len and b.info[stop].syllable == b.info[at].syllable: inc stop
    yield (at, stop, b.info[at].syllable and 15)
    at = stop

proc dottedCircles(b: Buf; f: Face; afterRepha: bool; pos = -1) =
  ## A dotted circle for a sign with no letter to stand on.
  if not b.hasBroken: return
  let circle = f.glyphOf(0x25CC)
  if circle == 0: return
  b.clearOutput()
  b.idx = 0
  var last = 0'u8
  while b.idx < b.len:
    let sy = b.cur.syllable
    if sy != last and (sy and 15) == syBroken:
      last = sy
      var x = GInfo(cp: int32(circle), cluster: b.cur.cluster, mask: b.cur.mask, syllable: sy)
      x.cat = 'D'
      if pos >= 0: x.ipos = IndicPos(pos)
      if afterRepha:
        while b.idx < b.len and b.cur.syllable == last and b.cur.cat == 'R': b.nextGlyph()
      b.makeRoom(0, 1)
      b.putOut(x)
    else: b.nextGlyph()
  b.sync()

# ---- does a feature make something of these glyphs? -----------------------------------------------------------

proc wouldAt(L: Layout; kind, at: int; g: openArray[int]; zeroContext: bool): bool =
  template sameInput(n, arr, fmt, classDef, base: int): bool =
    (block:
      var ok = n == g.len
      if ok:
        for i in 1 ..< n:
          let v = L.u16(arr + 2 * (i - 1))
          if not (case fmt
                  of 1: v == g[i]
                  of 2: L.classOf(classDef, g[i]) == v
                  else: L.coverage(base + v, g[i]) >= 0):
            ok = false
            break
      ok)
  case kind
  of 1, 2, 3, 8: g.len == 1 and L.coverage(at + L.u16(at + 2), g[0]) >= 0
  of 4:
    let i = L.coverage(at + L.u16(at + 2), g[0])
    if i < 0 or i >= L.u16(at + 4): return false
    let ls = at + L.u16(at + 6 + 2 * i)
    for k in 0 ..< L.u16(ls):
      let lig = ls + L.u16(ls + 2 + 2 * k)
      if sameInput(L.u16(lig + 2), lig + 4, 1, 0, 0): return true
    false
  of 5:
    let fmt = L.u16(at)
    if fmt == 3:
      let n = L.u16(at + 2)
      return n == g.len and n > 0 and L.coverage(at + L.u16(at + 6), g[0]) >= 0 and sameInput(n, at + 8, 3, 0, at)
    let i = L.coverage(at + L.u16(at + 2), g[0])
    if i < 0: return false
    let cd = if fmt == 2: at + L.u16(at + 4) else: 0
    let sets = if fmt == 2: at + 6 else: at + 4
    let k = if fmt == 2: L.classOf(cd, g[0]) else: i
    if k >= L.u16(sets) or L.u16(sets + 2 + 2 * k) == 0: return false
    let rs = at + L.u16(sets + 2 + 2 * k)
    for r in 0 ..< L.u16(rs):
      let rule = rs + L.u16(rs + 2 + 2 * r)
      if sameInput(L.u16(rule), rule + 4, fmt, cd, 0): return true
    false
  of 6:
    let fmt = L.u16(at)
    if fmt == 3:
      let bc = L.u16(at + 2)
      let ic = L.u16(at + 4 + 2 * bc)
      let inArr = at + 6 + 2 * bc
      let ac = L.u16(inArr + 2 * ic)
      if zeroContext and (bc > 0 or ac > 0): return false
      return ic == g.len and ic > 0 and L.coverage(at + L.u16(inArr), g[0]) >= 0 and sameInput(ic, inArr + 2, 3, 0, at)
    let i = L.coverage(at + L.u16(at + 2), g[0])
    if i < 0: return false
    let cd = if fmt == 2: at + L.u16(at + 6) else: 0
    let sets = if fmt == 2: at + 10 else: at + 4
    let k = if fmt == 2: L.classOf(cd, g[0]) else: i
    if k >= L.u16(sets) or L.u16(sets + 2 + 2 * k) == 0: return false
    let rs = at + L.u16(sets + 2 + 2 * k)
    for r in 0 ..< L.u16(rs):
      let rule = rs + L.u16(rs + 2 + 2 * r)
      let bc = L.u16(rule)
      let ic = L.u16(rule + 2 + 2 * bc)
      let inArr = rule + 4 + 2 * bc
      let ac = L.u16(inArr + 2 * max(ic - 1, 0))
      if zeroContext and (bc > 0 or ac > 0): continue
      if sameInput(ic, inArr, fmt, cd, 0): return true
    false
  else: false

proc would(L: Layout; p: Plan; feature: int; g: openArray[int]): bool =
  ## Whether the plan's `feature` (`iwRphf`...) has a lookup that would take the glyphs `g` whole.
  for li in p.indicWould[feature]:
    if li >= L.t[0].looks.len: continue
    let info = addr L.t[0].looks[li]
    for s in info.subs:
      if L.wouldAt(info.kind, s, g, p.zeroContext): return true
  false

# ---- the first order: the base found, the signs put round it -------------------------------------------------------

proc sortByPlace(b: Buf; start, stop: int) =
  ## (stable; a syllable is a few letters)
  for i in start + 1 ..< stop:
    let x = b.info[i]
    var j = i
    while j > start and b.info[j - 1].place > x.place:
      b.info[j] = b.info[j - 1]
      dec j
    b.info[j] = x

proc reverseRange(b: Buf; a, z: int) =
  var i = a
  var j = z - 1
  while i < j:
    swap(b.info[i], b.info[j])
    inc i
    dec j

proc moveGlyph(b: Buf; at, to: int) =
  ## (the glyph at `at` taken out and put back at `to`)
  let x = b.info[at]
  if at < to:
    for i in at ..< to: b.info[i] = b.info[i + 1]
  else:
    for i in countdown(at, to + 1): b.info[i] = b.info[i - 1]
  b.info[to] = x

proc flipLeftSigns(b: Buf; start, stop: int; signs: set[char]) =
  ## (several signs before the base: the last written the nearest to it, each with what is on it)
  var first = stop
  var last = stop
  for i in start ..< stop:
    if b.info[i].ipos == ipBase: break
    if b.info[i].ipos == ipPreM:
      if first == stop: first = i
      last = i
  if first < last:
    b.reverseRange(first, last + 1)
    var i = first
    for j in first .. last:
      if b.info[j].cat in signs:
        b.reverseRange(i, j + 1)
        i = j + 1

proc orderIndicSyllable(L: Layout; p: Plan; b: Buf; start, stop: int) =
  template info(i: int): var GInfo = b.info[i]
  let cfg = p.indic
  # (Kannada: Ra, virama, ZWJ asks for the Ra whole: the ZWJ before the virama)
  if p.indicScript == "Knda" and start + 3 <= stop and info(start).isIn({'a'}) and info(start + 1).isIn({'H'}) and
     info(start + 2).isIn({'1'}):
    swap(b.info[start + 1], b.info[start + 2])
  # 1. the base: the last consonant with no form below or after another
  var base = stop
  var reph = false
  block:
    var limit = start
    if p.indicMasks[imRphf] != 0 and start + 3 <= stop and not cfg.logicalReph and
       ((not cfg.explicitReph and not info(start + 2).isJoiner) or (cfg.explicitReph and info(start + 2).cat == '1')):
      let g = [int(info(start).cp), int(info(start + 1).cp), int(info(start + 2).cp)]
      if L.would(p, iwRphf, g.toOpenArray(0, 1)) or (cfg.explicitReph and L.would(p, iwRphf, g)):
        limit += 2
        while limit < stop and info(limit).isJoiner: inc limit
        base = start
        reph = true
    elif cfg.logicalReph and info(start).cat == 'R':
      inc limit
      while limit < stop and info(limit).isJoiner: inc limit
      base = start
      reph = true
    var i = stop
    var below = false
    while true:
      dec i
      if info(i).isConsonant:
        base = i
        if info(i).ipos != ipBelow and (info(i).ipos != ipPost or below): break
        if info(i).ipos == ipBelow: below = true
      elif start < i and info(i).cat == '1' and info(i - 1).cat == 'H': break
      if i <= limit: break
    if reph and base == start and limit - base <= 2: reph = false       # (nothing for it to stand over)
  # 2. each its place
  for i in start ..< base: info(i).ipos = min(ipPreC, info(i).ipos)
  if base < stop: info(base).ipos = ipBase
  if reph: info(start).ipos = ipReph
  if p.oldSpec:
    # (a font of the older kind has the virama after its consonant)
    let once = p.indicScript == "Knda"
    for i in base + 1 ..< stop:
      if info(i).cat != 'H': continue
      var j = stop - 1
      while j > i and not (info(j).isConsonant or (once and info(j).cat == 'H')): dec j
      if info(j).cat != 'H' and j > i: b.moveGlyph(i, j)
      break
  block:
    # (a nukta, a joiner, a virama go with what they stand on)
    var last = ipStart
    for i in start ..< stop:
      if info(i).cat in {'0', '1', 'N', 'r', 'c', 'H'}:
        info(i).ipos = last
        if info(i).cat == 'H' and last == ipPreM:
          for j in countdown(i, start + 1):
            if info(j - 1).ipos != ipPreM:
              info(i).ipos = info(j - 1).ipos
              break
      elif info(i).ipos != ipSmvd:
        if info(i).cat == 'm' and i > start and info(i - 1).cat == 'S': info(i - 1).ipos = info(i).ipos
        last = info(i).ipos
  block:
    # (a consonant after the base owns what is before it since the last)
    var last = base
    for i in base + 1 ..< stop:
      if info(i).isConsonant:
        for j in last + 1 ..< i:
          if info(j).ipos < ipSmvd: info(j).ipos = info(i).ipos
        last = i
      elif info(i).cat in vowelSigns: last = i
  b.sortByPlace(start, stop)
  base = stop
  for i in start ..< stop:
    if info(i).ipos == ipBase:
      base = i
      break
  b.flipLeftSigns(start, stop, vowelSigns)
  # 3. which forms each may take
  for i in start ..< stop:
    if info(i).ipos != ipReph: break
    info(i).mask = info(i).mask or p.indicMasks[imRphf]
  block:
    var m = p.indicMasks[imHalf]
    if not p.oldSpec and not cfg.blwfPost: m = m or p.indicMasks[imBlwf]
    for i in start ..< base: info(i).mask = info(i).mask or m
    m = p.indicMasks[imBlwf] or p.indicMasks[imAbvf] or p.indicMasks[imPstf]
    for i in base + 1 ..< stop: info(i).mask = info(i).mask or m
  if p.oldSpec and p.indicScript == "Deva":
    # (a Ra under a half letter too)
    for i in start ..< base - 1:
      if info(i).cat == 'a' and info(i + 1).cat == 'H' and (i + 2 == base or info(i + 2).cat != '1'):
        info(i).mask = info(i).mask or p.indicMasks[imBlwf]
        info(i + 1).mask = info(i + 1).mask or p.indicMasks[imBlwf]
  if p.indicMasks[imPref] != 0 and base + 2 < stop:
    # (a virama and Ra that stand before the base)
    for i in base + 1 ..< stop - 1:
      if L.would(p, iwPref, [int(info(i).cp), int(info(i + 1).cp)]):
        for j in i .. i + 1: info(j).mask = info(j).mask or p.indicMasks[imPref]
        break
  for i in start + 1 ..< stop:
    # (a ZWNJ: no half letter before it)
    if info(i).isJoiner and info(i).cat == '0':
      var j = i
      while true:
        dec j
        info(j).mask = info(j).mask and not p.indicMasks[imHalf]
        if j <= start or info(j).isConsonant: break

proc initialIndic(c: var Ctx; p: Plan) =
  let b = c.b
  let virama = c.face.glyphOf(int(p.indic.virama))
  if virama != 0:
    # (a consonant the font has a form for below or after another is not a base)
    for i in 0 ..< b.len:
      if b.info[i].ipos != ipBase: continue
      let g = [virama, int(b.info[i].cp), virama]
      template any2(w: int): bool = c.L.would(p, w, g.toOpenArray(0, 1)) or c.L.would(p, w, g.toOpenArray(1, 2))
      if any2(iwBlwf) or any2(iwVatu): b.info[i].ipos = ipBelow
      elif any2(iwPstf) or any2(iwPref): b.info[i].ipos = ipPost
  b.dottedCircles(c.face, afterRepha = true, pos = ord(ipEnd))
  for (start, stop, kind) in b.syllables:
    if kind in [syConsonant, syVowel, syBroken, syStandalone]: c.L.orderIndicSyllable(p, b, start, stop)

# ---- the last order: a sign before the base nearer to it, the hook over its place -------------------------------------

proc finalIndicSyllable(c: var Ctx; p: Plan; virama, start, stop: int) =
  let b = c.b
  template info(i: int): var GInfo = b.info[i]
  let cfg = p.indic
  let noHalves = p.indicScript in ["Mlym", "Taml"]
  if virama != 0:
    for i in start ..< stop:
      # (a virama made one with others and taken apart again is one still)
      if int(info(i).cp) == virama and (info(i).gprops and gpLigated) != 0 and (info(i).gprops and gpMultiplied) != 0:
        info(i).cat = 'H'
        info(i).gprops = info(i).gprops and not (gpLigated or gpMultiplied)
  var tryPref = p.indicMasks[imPref] != 0
  var base = start
  while base < stop:
    if info(base).ipos >= ipBase:
      if tryPref and base + 1 < stop:
        for i in base + 1 ..< stop:
          if (info(i).mask and p.indicMasks[imPref]) != 0:
            if not ((info(i).gprops and gpSubstituted) != 0 and info(i).ligatedWhole):
              # (it made nothing: the base is here)
              base = i
              while base < stop and info(base).isHalant: inc base
              if base < stop: info(base).ipos = ipBase
              tryPref = false
            break
        if base == stop: break
      if p.indicScript == "Mlym":
        # (over forms below the base that were not made)
        var i = base + 1
        while i < stop:
          while i < stop and info(i).isJoiner: inc i
          if i == stop or not info(i).isHalant: break
          inc i
          while i < stop and info(i).isJoiner: inc i
          if i < stop and info(i).isConsonant and info(i).ipos == ipBelow:
            base = i
            info(base).ipos = ipBase
          inc i
      if start < base and info(base).ipos > ipBase: dec base
      break
    inc base
  if base == stop and start < base and info(base - 1).isIn({'1'}): dec base
  if base < stop:
    while start < base and info(base).isIn({'N', 'H'}): dec base
  # the signs before the base: after the last virama left standing
  if start + 1 < stop and start < base:
    var to = if base == stop: base - 2 else: base - 1
    if not noHalves:
      while true:
        while to > start and not info(to).isIn({'M', 'm', 'H'}): dec to
        if info(to).isHalant and info(to).ipos != ipPreM:
          if to + 1 < stop and info(to + 1).cat == '1' and to > start:
            dec to                         # (a ZWJ after it: the sign stays before)
            continue
        else: to = start
        break
    if start < to and info(to).ipos != ipPreM:
      for i in countdown(to, start + 1):
        if info(i - 1).ipos == ipPreM:
          if i - 1 < base and base <= to: dec base
          b.moveGlyph(i - 1, to)
          dec to
  # the hook of a Ra
  if start + 1 < stop and info(start).ipos == ipReph and (info(start).cat == 'R') != info(start).ligatedWhole:
    var to = -1
    template afterHalant() =
      to = start + 1
      while to < base and not info(to).isHalant: inc to
      if to < base and info(to).isHalant:
        if to + 1 < base and info(to + 1).isJoiner: inc to
      else: to = -1
    afterHalant()
    if to < 0 and cfg.rephAt == ipAfterMain:
      to = base
      while to + 1 < stop and info(to + 1).ipos <= ipAfterMain: inc to
      if to >= stop: to = -1
    if to < 0 and cfg.rephAt == ipAfterSub:
      to = base
      while to + 1 < stop and info(to + 1).ipos notin {ipPost, ipAfterPost, ipSmvd}: inc to
      if to >= stop: to = -1
    if to < 0:
      to = stop - 1
      while to > start and info(to).ipos == ipSmvd: dec to
      if info(to).isHalant:
        # (after a vowel sign and a virama: before that virama)
        var i = base + 1
        while i < to:
          if info(i).cat in vowelSigns: dec to
          inc i
    b.moveGlyph(start, to)
    if start < base and base <= to: dec base
  # a Ra that stands before the base
  if tryPref and base + 1 < stop:
    for i in base + 1 ..< stop:
      if (info(i).mask and p.indicMasks[imPref]) == 0: continue
      if info(i).ligatedWhole:
        var to = base
        if not noHalves:
          while to > start and not info(to - 1).isIn({'M', 'm', 'H'}): dec to
        if to > start and info(to - 1).isHalant and to < stop and info(to).isJoiner: inc to
        b.moveGlyph(i, to)
        if to <= base and base < i: inc base
      break
  if info(start).ipos == ipPreM:
    # (its first form at the start of a word)
    if start == 0 or info(start - 1).gc notin {gcLetter, gcMn, gcMc, gcMe, gcCf}:
      info(start).mask = info(start).mask or p.indicMasks[imInit]

proc finalIndic(c: var Ctx; p: Plan) =
  let virama = c.face.glyphOf(int(p.indic.virama))
  for (start, stop, _) in c.b.syllables: c.finalIndicSyllable(p, virama, start, stop)

# ---- Khmer, Myanmar --------------------------------------------------------------------------------------------------

proc orderKhmer(c: var Ctx; p: Plan) =
  ## A Ro under its base, and the vowel signs that stand before it, put before it.
  let b = c.b
  template info(i: int): var GInfo = b.info[i]
  b.dottedCircles(c.face, afterRepha = false)
  for (start, stop, kind) in b.syllables:
    if kind notin [syConsonant, syBroken]: continue
    let m = p.indicMasks[imBlwf] or p.indicMasks[imAbvf] or p.indicMasks[imPstf]
    for i in start + 1 ..< stop: info(i).mask = info(i).mask or m
    var under = 0
    for i in start + 1 ..< stop:
      if info(i).cat == 'H' and under <= 2 and i + 1 < stop:
        inc under
        if info(i + 1).cat == 'a':
          for j in i .. i + 1: info(j).mask = info(j).mask or p.indicMasks[imPref]
          b.moveGlyph(i, start)
          b.moveGlyph(i + 1, start + 1)
          for j in i + 2 ..< stop: info(j).mask = info(j).mask or p.indicMasks[imCfar]
          under = 2
      elif info(i).cat == '<': b.moveGlyph(i, start)

proc orderMyanmar(c: var Ctx) =
  let b = c.b
  template info(i: int): var GInfo = b.info[i]
  b.dottedCircles(c.face, afterRepha = false)
  for (start, stop, kind) in b.syllables:
    if kind notin [syConsonant, syBroken]: continue
    var limit = start
    if start + 3 <= stop and info(start).cat == 'a' and info(start + 1).cat == 'z' and info(start + 2).cat == 'H':
      limit = start + 3                    # (kinzi)
    var base = if limit > start: start else: limit
    for i in limit ..< stop:
      if info(i).isIn({'C', 'K', 'a', 'V', 'P', 'D'}):
        base = i
        break
    var i = start
    while i < limit: 
      info(i).ipos = ipAfterMain
      inc i
    while i < base: 
      info(i).ipos = ipPreC
      inc i
    if i < stop:
      info(i).ipos = ipBase
      inc i
    var pos = ipAfterMain
    while i < stop:
      let k = info(i).cat
      info(i).ipos =
        if k == 'e': ipPreC
        elif k == '<': ipPreM
        elif k == 'u': info(i - 1).ipos
        elif pos == ipAfterMain and k == 'v':
          pos = ipBelow
          pos
        elif pos == ipBelow and k == 'A': ipBeforeSub
        elif pos == ipBelow and k == 'v': pos
        elif pos == ipBelow:
          pos = ipAfterSub
          pos
        else: pos
      inc i
    b.sortByPlace(start, stop)
    b.flipLeftSigns(start, stop, {'<'})

# ---- before the font is asked: signs taken apart, letters put together --------------------------------------------------

const notWritten = {
  # (a vowel written as another and a sign: two letters, the second on a dotted circle -- Unicode's
  # "do not use", as the shaping of Windows and HarfBuzz have it)
  0x0905: @[0x093A, 0x093B, 0x093E, 0x0945, 0x0946, 0x0949, 0x094A, 0x094B, 0x094C, 0x094F, 0x0956, 0x0957],
  0x0906: @[0x093A, 0x0945, 0x0946, 0x0947, 0x0948], 0x0909: @[0x0941], 0x090F: @[0x0945, 0x0946, 0x0947],
  0x0985: @[0x09BE], 0x098B: @[0x09C3], 0x098C: @[0x09E2], 0x0A05: @[0x0A3E, 0x0A48, 0x0A4C],
  0x0A72: @[0x0A3F, 0x0A40, 0x0A47], 0x0A73: @[0x0A41, 0x0A42, 0x0A4B],
  0x0A85: @[0x0ABE, 0x0AC5, 0x0AC7, 0x0AC8, 0x0AC9, 0x0ACB, 0x0ACC], 0x0AC5: @[0x0ABE], 0x0B05: @[0x0B3E],
  0x0B0F: @[0x0B57], 0x0B13: @[0x0B57], 0x0B85: @[0x0BC2], 0x0C12: @[0x0C4C, 0x0C55], 0x0C3F: @[0x0C55],
  0x0C46: @[0x0C55], 0x0C4A: @[0x0C55], 0x0C89: @[0x0CBE], 0x0C8B: @[0x0CBE], 0x0C92: @[0x0CCC],
  0x0D07: @[0x0D57], 0x0D09: @[0x0D57], 0x0D0E: @[0x0D46], 0x0D12: @[0x0D3E, 0x0D57],
  # (0.99.54: Sinhala's)
  0x0D85: @[0x0DCF, 0x0DD0, 0x0DD1], 0x0D8B: @[0x0DDF], 0x0D8D: @[0x0DD8], 0x0D8F: @[0x0DDF],
  0x0D91: @[0x0DCA, 0x0DD9, 0x0DDA, 0x0DDC, 0x0DDD, 0x0DDE], 0x0D94: @[0x0DDF]}

proc circlesInVowels(b: Buf) =
  proc bad(a, x: int): bool =
    for (first, then) in notWritten:
      if first == a: return x in then
  var any = false
  for i in 1 ..< b.len:
    let (a, x) = (int(b.info[i - 1].cp), int(b.info[i].cp))
    if a.bad(x) or (i >= 2 and x == 0x0907 and a == 0x094D and b.info[i - 2].cp == 0x0930): any = true
  if not any: return
  b.clearOutput()
  b.idx = 0
  var told = -1                 # (a letter that stands on a circle now begins no pair of its own)
  while b.idx < b.len:
    let i = b.idx
    if i > 0 and told != i - 1:
      let (a, x) = (int(b.info[i - 1].cp), int(b.info[i].cp))
      if a.bad(x) or (i >= 2 and x == 0x0907 and a == 0x094D and b.info[i - 2].cp == 0x0930):
        var o = GInfo(cp: 0x25CC, cluster: b.cur.cluster, mask: b.cur.mask, action: b.cur.action)
        b.setUnicodeProps(o)
        b.makeRoom(0, 1)
        b.putOut(o)
        told = i
    b.nextGlyph()
  b.sync()

proc decomposeBy(kind: SyllableKind; ab: int; a, b: var int): bool =
  ## (as Unicode takes `ab` apart, but for a few letters; Khmer's signs on both sides)
  when not syllableShapers: return decompose(ab, a, b)
  case kind
  of skIndic:
    if ab in [0x0931, 0x09DC, 0x09DD, 0x0B94]: return false
  of skKhmer:
    if ab in [0x17BE, 0x17BF, 0x17C0, 0x17C4, 0x17C5]:
      a = 0x17C1
      b = ab
      return true
  else: discard
  decompose(ab, a, b)

proc composeBy(kind: SyllableKind; a, b: int; ab: var int): bool =
  when not syllableShapers: return composePair(a, b, ab)
  if kind in {skIndic, skKhmer, skUniversal} and genCat(a) in {gcMn, gcMc, gcMe}: return false      # (a sign taken apart stays so)
  if kind == skIndic and a == 0x09AF and b == 0x09BC:
    ab = 0x09DF
    return true
  composePair(a, b, ab)
