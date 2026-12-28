# Sinhala, Tibetan, Javanese, Balinese, Sundanese, Buginese, Batak, Tagalog and its sisters, Lepcha, Limbu,
# Tai Tham, Tai Viet, Kayah Li, Rejang, Saurashtra, Syloti Nagri, Cham, Meetei Mayek and Chakma (0.99.54): a part of
# `retroui/otshape`, the way of the Universal Shaping Engine.
#
# One shaper for all of them: each character has a letter for what it does in its syllable
# (`indicdata.useTable`, from Unicode's own properties), a syllable is what a grammar of those letters
# takes, the font's forms are asked for in one order, and two things move: the hook a consonant before the
# base becomes, to the end of the bases; the signs written after the base and drawn before it, before it.
# My own code from Microsoft's specification of the engine; the glyphs are HarfBuzz's glyphs
# (tests/test_indic.nim).
#
# The letters: B a base, G another base (a dotted circle, a dash), N a number that joins, R a repha of its own,
# K a consonant that takes one over it, S a consonant under, H a virama, h Sinhala's (a virama or a vowel's
# sign), I a virama that only stacks, k Tai Tham's; a b a consonant's mark above, below; p m w r a medial before,
# above, below, after; < ^ v > a vowel sign so placed; ( - _ ) a vowel's mark; 1 2 3 a final; 4 5 6 a final's mark;
# 7 8 music's; x Batak's killers, nothing after them; c what is not seen; 0 a ZWNJ; . anything else.
#
# Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

const
  useAfter = {'1', '2', '3', '4', '5', '6', 'm', 'w', 'r', 'p', '^', 'v', '>', '<', '-', '_', ')', '('}   ## (after a base)
  useHalants = {'H', 'h', 'I'}
  syStacked = 7'u8             ## (ends in a virama that stacks: joined to what follows)

proc universalOf(u: int; ignored: bool): char =
  ## (a character's letter)
  if u == 0x200C: return '0'
  if u == 0x25CC or u == 0x00A0 or u == 0x00D7 or u == 0x2015 or u == 0x2022 or u in 0x2012 .. 0x2014 or
     u in 0x25FB .. 0x25FE: return 'G'
  if ignored: return 'c'
  if u in 0x30 .. 0x39 or u == 0xB2 or u == 0xB3: return 'B'
  if u < 0x0D80: return '.'
  var at = 0
  for (a, b, _) in useRanges:
    if u in a .. b: return useTable[at + u - a]
    at += b - a + 1
  '.'

proc universalSyllable(s: SyllableScan): tuple[len: int; kind: uint8] =
  ## The longest syllable at the start of `s`, and what it is.
  template above(r: Reach): Reach = s.many(s.many(r, {'a'}), {'b'})
  proc under(s: SyllableScan; at: Reach): Reach =
    ## (a consonant's marks, the consonants under it with theirs)
    result = above(at)
    while true:
      let one = s.one(s.one(result, {'H', 'h', 'I', 'k'}), {'B'}) or s.one(result, {'S'})
      let more = result or above(one)
      if more == result: break
      result = more
  proc middle(s: SyllableScan; at: Reach): Reach =
    var r = s.under(at)
    r = s.opt(s.opt(s.opt(s.opt(r, {'p'}), {'m'}), {'w'}), {'r'})
    r = s.one(r, {'H'}) or s.many(s.many(s.many(s.many(r, {'<'}), {'^'}), {'v'}), {'>'})
    r = s.many(s.many(s.many(s.many(s.opt(r, {'h'}), {'('}), {'-'}), {'_'}), {')'})
    while true:
      let more = r or s.one(s.one(r, {'k'}), {'B'})
      if more == r: break
      r = more
    r
  proc whole(s: SyllableScan; at: Reach): Reach =
    let r = s.many(s.many(s.many(s.middle(at), {'1'}), {'2'}), {'3'})
    s.many(s.many(r, {'4'}), {'5'}) or s.opt(r, {'6'}) or s.one(s.under(at), {'x'})
  proc music(s: SyllableScan; at: Reach): Reach =
    let a = s.one(at, {'7'})
    s.many(s.many(a, {'7'}), {'8'}) or s.many(s.one(at, {'8'}), {'8'})
  template best(r: Reach; k: uint8) =
    let l = longest(s.opt(r, {'0'}))
    if l > result.len: result = (l, k)
  let start = 1'u64
  let base = s.one(s.opt(start, {'R', 'K'}), {'B', 'G'})
  if base != 0:
    best(s.one(s.under(base), {'I'}), syStacked)
    best(s.one(s.middle(base), {'k'}), syStacked)
    best(s.whole(base), syConsonant)
  block:
    let y = s.one(start, {'.'})
    if y != 0:
      best(s.music(y), sySymbol)
      best(s.whole(y), sySymbol)
  block:
    let r = s.opt(start, {'R'})
    best(s.whole(r) or s.one(s.middle(r), {'k'}) or s.one(s.under(r), {'I'}) or s.music(r) or
         s.one(start, {'0'}), syBroken)
  if result.len == 0: result = (1, syOther)

proc universalSyllables(b: Buf; p: Plan) =
  ## Each glyph's syllable, as `findSyllables`; then who may become a hook, and which form each
  ## syllable has among its neighbours, where the font has such forms.
  var s: SyllableScan
  var back: array[63, int]
  proc seen(b: Buf; i: int): bool =
    ## (what is not seen is not read; a ZWNJ before a sign neither)
    let k = b.info[i].cat
    if k == 'c': return false
    if k == '0':
      for j in i + 1 ..< b.len:
        if b.info[j].cat != 'c': return not b.info[j].isUnicodeMark
    true
  var at = 0
  var serial = 1'u8
  while at < b.len and b.info[at].cat == 'c':
    b.info[at].syllable = (15'u8 shl 4) or syOther       # (nothing seen before it: no part of a syllable)
    inc at
  while at < b.len:
    s.n = 0
    var i = at
    while i < b.len and s.n < s.kinds.len:
      if b.seen(i):
        s.kinds[s.n] = b.info[i].cat
        back[s.n] = i
        inc s.n
      inc i
    let (n, k) = if s.n == 0: (0, syOther) else: s.universalSyllable()
    # (up to where the next one begins)
    let stop = if n == 0 or n >= s.n: i else: back[n]
    for j in at ..< stop: b.info[j].syllable = (serial shl 4) or k
    if k == syBroken: b.hasBroken = true
    at = stop
    serial = if serial == 15: 1'u8 else: serial + 1
  let rephf = p.indicMasks[imRphf]
  var any = 0'u32
  for m in p.joinMasks: any = any or m
  var last = -1              # (the form of the syllable before: 0 alone, 1 first, 2 inside, 3 last)
  var lastAt = 0
  for (start, stop, kind) in b.syllables:
    if rephf != 0:
      let most = if b.info[start].cat == 'R': 1 else: min(3, stop - start)
      for i in start ..< start + most: b.info[i].mask = b.info[i].mask or rephf
    if any == 0: continue
    if kind in [sySymbol, syOther]: last = -1
    else:
      let joins = last in [0, 3]
      if joins:
        last = if last == 3: 2 else: 1
        for i in lastAt ..< start: b.info[i].mask = (b.info[i].mask and not any) or p.joinMasks[last]
      last = if joins: 3 else: 0
      for i in start ..< stop: b.info[i].mask = (b.info[i].mask and not any) or p.joinMasks[last]
    lastAt = start

proc forgetForms(b: Buf) =
  ## (what was changed so far is not asked about: only what the next feature changes)
  for i in 0 ..< b.len: b.info[i].gprops = b.info[i].gprops and not gpSubstituted

proc noteRepha(b: Buf; p: Plan) =
  ## (what 'rphf' made is a repha)
  let m = p.indicMasks[imRphf]
  if m != 0:
    for (start, stop, _) in b.syllables:
      for i in start ..< stop:
        if (b.info[i].mask and m) == 0: break
        if (b.info[i].gprops and gpSubstituted) != 0:
          b.info[i].cat = 'R'
          break
  b.forgetForms()

proc notePref(b: Buf) =
  ## (what 'pref' made stands before its base, as a vowel sign that does)
  for (start, stop, _) in b.syllables:
    for i in start ..< stop:
      if (b.info[i].gprops and gpSubstituted) != 0:
        b.info[i].cat = '<'
        break

proc orderUniversal(c: var Ctx) =
  let b = c.b
  b.dottedCircles(c.face, afterRepha = true)
  for (start, stop, kind) in b.syllables:
    if kind == syOther: continue
    proc halant(x: GInfo): bool = (x.gprops and gpLigated) == 0 and x.cat in useHalants
    if b.info[start].cat == 'R' and stop - start > 1:
      for i in start + 1 ..< stop:
        let after = b.info[i].cat in useAfter or b.info[i].halant
        if after or i == stop - 1:
          b.moveGlyph(start, if after: i - 1 else: i)
          break
    var to = start
    for i in start ..< stop:
      if b.info[i].halant: to = i + 1
      elif b.info[i].cat in {'<', '('} and b.info[i].ligComp == 0 and to < i: b.moveGlyph(i, to)
  for i in 0 ..< b.len: b.info[i].syllable = 0
