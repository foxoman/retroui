## Long lists read as they come (0.99.1, for Ramsa TV): an answer split into its lines a piece
## at a time (`lineChunks`), an IPTV playlist's channels (`m3uEntries`, M3U and M3U8) and a TV
## guide's programmes (`xmltvProgrammes`, XMLTV) -- from `httpRequest(onChunk = ...)` as the
## network gives them, never the whole list in memory, or from a string or a mapped file
## (retroui/mapfile).
##
## .. code-block:: nim
##   import retroui/[http, lists]
##
##   # a playlist of 40 000 channels, each one as it comes
##   let playlist = m3uChunks(proc (e: M3uEntry): bool =
##     channels.add (e.name, e.url, e.group, e.logo)
##     true)                                     # (false: stop there)
##   discard httpRequest("GET", url, onChunk = playlist.chunks)
##   playlist.finish()                           # (its last line, if it had no line end)
##
##   # a guide: only today's programmes kept
##   let guide = xmltvChunks(proc (p: XmltvProgramme): bool =
##     if p.stop > now and p.start < now + 86400: today.add p
##     true)
##   discard httpRequest("GET", guideUrl, onChunk = guide.chunks)
##
##   # or a file, mapped (nothing copied but what is kept)
##   var m = mapFile(path)
##   for e in m3uEntries(m.bytes): channels.add e
##   m.close()
##
## A guide that comes packed (".xml.gz") is downloaded first (`httpDownload`) and unpacked
## (`gunzip`, retroui/tar), then read from its string.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, algorithm, tables, sets]
from std/unicode import runes, toLower, toUTF8, isAlpha
import http, jobs
export jobs   # (`done`, `take` of `indexListAsync`)

# ---- lines -------------------------------------------------------------------------------------

type
  LineReader* = ref object
    ## An answer's lines as its pieces come (`lineChunks`): `chunks` is its `onChunk`.
    rest: string
    onLine: proc (line: string): bool {.gcsafe.}
    stopped: bool
    chunks*: ChunkProc             ## give this to `httpRequest(onChunk = ...)`

proc feed*(r: LineReader; data: openArray[char]): bool {.gcsafe.} =
  ## A piece of the text: each line it ends to `onLine` (without its "\n" or "\r\n"); false
  ## when `onLine` said stop.
  if r.stopped: return false
  var a = 0
  for i in 0 ..< data.len:
    if data[i] != '\n': continue
    var line = move r.rest
    let o = line.len
    line.setLen(o + i - a)
    if i > a: copyMem(addr line[o], unsafeAddr data[a], i - a)
    if line.len > 0 and line[^1] == '\r': line.setLen(line.len - 1)
    a = i + 1
    if not r.onLine(line):
      r.stopped = true
      return false
  let o = r.rest.len
  r.rest.setLen(o + data.len - a)
  if data.len > a: copyMem(addr r.rest[o], unsafeAddr data[a], data.len - a)
  true

proc finish*(r: LineReader) {.gcsafe.} =
  ## The last line, when the text did not end with a line end.
  if r.stopped or r.rest.len == 0: return
  var line = move r.rest
  if line[^1] == '\r': line.setLen(line.len - 1)
  r.stopped = not r.onLine(line)

proc lineChunks*(onLine: proc (line: string): bool {.gcsafe.}): LineReader =
  ## A text's lines as its pieces come: give `result.chunks` to `httpRequest(onChunk = ...)`,
  ## then call `finish` for the last line. `onLine` false stops the request.
  let r = LineReader(onLine: onLine)
  r.chunks = proc (data: string; total: int64): bool {.gcsafe.} = r.feed(data)
  r

# ---- M3U playlists -------------------------------------------------------------------------------

type
  M3uEntry* = object
    ## A playlist's channel or file.
    name*: string                ## what it is called (after the #EXTINF line's comma)
    url*: string
    group*: string               ## group-title (or #EXTGRP)
    logo*: string                ## tvg-logo
    id*: string                  ## tvg-id: its programmes in the guide (`XmltvProgramme.channel`)
    duration*: float             ## seconds; -1 a live stream
    attrs*: seq[(string, string)] ## every key="value" of its #EXTINF line, as written

  M3uParser* = object
    ## (where a playlist read a line at a time is: `m3uLine`)
    cur: M3uEntry
    started: bool

proc attrsOf(s: string; into: var seq[(string, string)]) =
  # key="value" pairs, the quotes optional
  var i = 0
  while i < s.len:
    while i < s.len and s[i] == ' ': inc i
    let k0 = i
    while i < s.len and s[i] notin {'=', ' '}: inc i
    if i >= s.len or s[i] != '=':
      continue
    let key = s[k0 ..< i]
    inc i
    var v = ""
    if i < s.len and s[i] == '"':
      inc i
      let v0 = i
      while i < s.len and s[i] != '"': inc i
      v = s[v0 ..< min(i, s.len)]
      inc i
    else:
      let v0 = i
      while i < s.len and s[i] != ' ': inc i
      v = s[v0 ..< i]
    into.add (key, v)

proc m3uLine*(p: var M3uParser; line: string; entry: var M3uEntry): bool =
  ## One line of a playlist; true when it ended an entry, then in `entry`.
  let t = line.strip
  if t.len == 0: return false
  if t.startsWith("#EXTINF:"):
    p.cur = M3uEntry(duration: -1)
    p.started = true
    # (the comma that ends the attributes is the first one outside quotes)
    var q = false
    var comma = -1
    for i in 8 ..< t.len:
      if t[i] == '"': q = not q
      elif t[i] == ',' and not q:
        comma = i
        break
    let head = if comma < 0: t[8 .. ^1] else: t[8 ..< comma]
    if comma >= 0: p.cur.name = t[comma + 1 .. ^1].strip
    var sp = head.find(' ')
    if sp < 0: sp = head.len
    p.cur.duration = try: parseFloat(head[0 ..< sp]) except ValueError: -1.0
    attrsOf(head[sp .. ^1], p.cur.attrs)
    for (k, v) in p.cur.attrs:
      case k.toLowerAscii
      of "group-title": p.cur.group = v
      of "tvg-logo": p.cur.logo = v
      of "tvg-id": p.cur.id = v
      of "tvg-name":
        if p.cur.name.len == 0: p.cur.name = v
      else: discard
    return false
  if t.startsWith("#EXTGRP:"):
    if p.cur.group.len == 0: p.cur.group = t[8 .. ^1].strip
    return false
  if t[0] == '#': return false
  # (an address: the entry's end; a bare playlist has none of the lines before it)
  entry = if p.started: move p.cur else: M3uEntry(duration: -1)
  entry.url = t
  if entry.name.len == 0: entry.name = t
  p.started = false
  p.cur = M3uEntry(duration: -1)
  true

iterator m3uEntries*(text: openArray[char]): M3uEntry =
  ## A playlist's entries, from its text (a string or `m.bytes` of a mapped file).
  var p: M3uParser
  var e: M3uEntry
  var a = 0
  var line = ""
  while a < text.len:
    var b = a
    while b < text.len and text[b] != '\n': inc b
    line.setLen 0
    for k in a ..< b: line.add text[k]
    if p.m3uLine(line, e): yield e
    a = b + 1

proc m3uChunks*(onEntry: proc (e: M3uEntry): bool {.gcsafe.}): LineReader =
  ## A playlist's entries as its pieces come: give `result.chunks` to `httpRequest(onChunk =
  ## ...)`, then `finish`. `onEntry` false stops the request.
  var p = new M3uParser
  lineChunks(proc (line: string): bool {.gcsafe.} =
    var e: M3uEntry
    if p[].m3uLine(line, e): onEntry(e) else: true)

# ---- XMLTV guides --------------------------------------------------------------------------------

type
  XmltvProgramme* = object
    ## One programme of a guide.
    channel*: string             ## its channel's id (`M3uEntry.id`)
    start*, stop*: int64         ## seconds since 1970, UTC (0: not said)
    title*, subTitle*, desc*: string
    category*: string            ## the first one
    icon*: string
    episode*: string             ## episode-num, as written

  XmltvChannel* = object
    ## One channel of a guide.
    id*, name*, icon*: string

  XmltvReader* = ref object
    ## A guide read as its pieces come (`xmltvChunks`): `chunks` is its `onChunk`.
    buf: string
    onProgramme: proc (p: XmltvProgramme): bool {.gcsafe.}
    onChannel: proc (c: XmltvChannel): bool {.gcsafe.}
    stopped: bool
    chunks*: ChunkProc             ## give this to `httpRequest(onChunk = ...)`

proc unescapeXml(s: string): string =
  if '&' notin s: return s
  var i = 0
  while i < s.len:
    if s[i] == '&':
      let e = s.find(';', i)
      if e > i and e - i <= 10:
        let ent = s[i + 1 ..< e]
        var r = ""
        case ent
        of "amp": r = "&"
        of "lt": r = "<"
        of "gt": r = ">"
        of "quot": r = "\""
        of "apos": r = "'"
        else:
          if ent.len > 1 and ent[0] == '#':
            let n = try: (if ent[1] in {'x', 'X'}: parseHexInt(ent[2 .. ^1]) else: parseInt(ent[1 .. ^1]))
                    except ValueError: -1
            if n >= 0 and n <= 0x10FFFF:
              # (UTF-8 by hand: std/unicode would be one more import for one call)
              if n < 0x80: r.add char(n)
              elif n < 0x800: r.add char(0xC0 or (n shr 6)); r.add char(0x80 or (n and 0x3F))
              elif n < 0x10000:
                r.add char(0xE0 or (n shr 12)); r.add char(0x80 or ((n shr 6) and 0x3F))
                r.add char(0x80 or (n and 0x3F))
              else:
                r.add char(0xF0 or (n shr 18)); r.add char(0x80 or ((n shr 12) and 0x3F))
                r.add char(0x80 or ((n shr 6) and 0x3F)); r.add char(0x80 or (n and 0x3F))
        if r.len > 0:
          result.add r
          i = e + 1
          continue
    result.add s[i]
    inc i

proc attrOf(tag, name: string): string =
  ## (the value of `name`="..." in an element's opening tag)
  var at = 0
  while true:
    let k = tag.find(name, at)
    if k < 0: return ""
    let before = if k == 0: ' ' else: tag[k - 1]
    var j = k + name.len
    while j < tag.len and tag[j] == ' ': inc j
    if before in {' ', '\t', '\n', '\r'} and j < tag.len and tag[j] == '=':
      inc j
      while j < tag.len and tag[j] == ' ': inc j
      if j < tag.len and tag[j] in {'"', '\''}:
        let q = tag[j]
        let e = tag.find(q, j + 1)
        if e > j: return unescapeXml(tag[j + 1 ..< e])
      return ""
    at = k + name.len

proc textOf(xml, name: string; at = 0): string =
  ## (the text of the first <name ...>...</name> in `xml`, CDATA kept as written)
  var k = xml.find("<" & name, at)
  while k >= 0:
    let e = k + 1 + name.len
    if e < xml.len and xml[e] in {'>', ' ', '\t', '\n', '\r', '/'}: break
    k = xml.find("<" & name, k + 1)
  if k < 0: return ""
  let open = xml.find('>', k)
  if open < 0 or xml[open - 1] == '/': return ""
  let close = xml.find("</" & name, open)
  if close < 0: return ""
  var t = xml[open + 1 ..< close].strip
  if t.startsWith("<![CDATA[") and t.endsWith("]]>"): return t[9 ..< t.len - 3]
  unescapeXml(t)

proc daysFromCivil(y, m, d: int): int64 =
  ## (days since 1970-01-01 of a date of the Gregorian calendar)
  let y = if m <= 2: y - 1 else: y
  let era = (if y >= 0: y else: y - 399) div 400
  let yoe = y - era * 400
  let doy = (153 * (if m > 2: m - 3 else: m + 9) + 2) div 5 + d - 1
  let doe = yoe * 365 + yoe div 4 - yoe div 100 + doy
  int64(era) * 146097 + int64(doe) - 719468

proc xmltvTime*(s: string): int64 =
  ## An XMLTV time ("20261205203000 +0400", its seconds and zone optional) as seconds since
  ## 1970, UTC; 0 when it is not one.
  let t = s.strip
  if t.len < 12: return 0
  for i in 0 ..< 12:
    if t[i] notin Digits: return 0
  let n = proc (a, b: int): int = parseInt(t[a ..< b])
  let sec = if t.len >= 14 and t[12] in Digits and t[13] in Digits: n(12, 14) else: 0
  result = daysFromCivil(n(0, 4), n(4, 6), n(6, 8)) * 86400 + int64(n(8, 10) * 3600 + n(10, 12) * 60 + sec)
  let z = max(t.find('+'), t.find('-'))
  if z > 0 and z + 5 <= t.len and t[z + 1 ..< z + 5].allCharsInSet(Digits):
    let off = int64(n(z + 1, z + 3) * 3600 + n(z + 3, z + 5) * 60)
    result -= (if t[z] == '+': off else: -off)

proc programmeOf(block0: string): XmltvProgramme =
  let tagEnd = block0.find('>')
  let tag = block0[0 .. tagEnd]
  result.channel = attrOf(tag, "channel")
  result.start = xmltvTime(attrOf(tag, "start"))
  result.stop = xmltvTime(attrOf(tag, "stop"))
  result.title = textOf(block0, "title")
  result.subTitle = textOf(block0, "sub-title")
  result.desc = textOf(block0, "desc")
  result.category = textOf(block0, "category")
  result.episode = textOf(block0, "episode-num")
  let ic = block0.find("<icon")
  if ic >= 0: result.icon = attrOf(block0[ic ..< max(ic, block0.find('>', ic))], "src")

proc channelOf(block0: string): XmltvChannel =
  let tagEnd = block0.find('>')
  result.id = attrOf(block0[0 .. tagEnd], "id")
  result.name = textOf(block0, "display-name")
  let ic = block0.find("<icon")
  if ic >= 0: result.icon = attrOf(block0[ic ..< max(ic, block0.find('>', ic))], "src")

proc nextElement(s: string; at: int; a, b: var int; isProgramme: var bool): bool =
  ## (the next whole <programme>...</programme> or <channel>...</channel> from `at`, a ..< b)
  var i = at
  while true:
    let k = s.find('<', i)
    if k < 0 or k + 9 > s.len: return false
    let p = s.continuesWith("<programme", k) and k + 10 < s.len and s[k + 10] in {' ', '>', '\t', '\n', '\r'}
    let c = s.continuesWith("<channel", k) and k + 8 < s.len and s[k + 8] in {' ', '>', '\t', '\n', '\r'}
    if not p and not c:
      i = k + 1
      continue
    let closing = if p: "</programme>" else: "</channel>"
    let tagEnd = s.find('>', k)
    if tagEnd < 0: return false
    if s[tagEnd - 1] == '/':
      a = k; b = tagEnd + 1; isProgramme = p
      return true
    let e = s.find(closing, tagEnd)
    if e < 0: return false
    a = k; b = e + closing.len; isProgramme = p
    return true

proc feed*(r: XmltvReader; data: openArray[char]): bool {.gcsafe.} =
  ## A piece of the guide: each whole programme and channel in it to the reader's procs; false
  ## when one said stop.
  if r.stopped: return false
  let old = r.buf.len
  r.buf.setLen(old + data.len)
  if data.len > 0: copyMem(addr r.buf[old], unsafeAddr data[0], data.len)
  var at = 0
  var a, b: int
  var isP: bool
  while nextElement(r.buf, at, a, b, isP):
    let el = r.buf[a ..< b]
    at = b
    let go = if isP: (r.onProgramme == nil or r.onProgramme(programmeOf(el)))
             else: (r.onChannel == nil or r.onChannel(channelOf(el)))
    if not go:
      r.stopped = true
      return false
  # (what is left: an element not whole yet -- kept from its "<", the rest let go)
  let keep = r.buf.find('<', at)
  if keep < 0: r.buf.setLen 0
  elif keep > 0: r.buf = r.buf[keep .. ^1]
  true

proc xmltvChunks*(onProgramme: proc (p: XmltvProgramme): bool {.gcsafe.};
                  onChannel: proc (c: XmltvChannel): bool {.gcsafe.} = nil): XmltvReader =
  ## A guide's programmes (and channels) as its pieces come: give `result.chunks` to
  ## `httpRequest(onChunk = ...)`. A proc's false stops the request.
  let r = XmltvReader(onProgramme: onProgramme, onChannel: onChannel)
  r.chunks = proc (data: string; total: int64): bool {.gcsafe.} = r.feed(data)
  r

template scanGuide(text: openArray[char]; wantProgrammes: bool; make: untyped) =
  # (64 KB at a time into a buffer that keeps only the element not whole yet: a mapped file's
  # guide never copied whole)
  var buf = ""
  var i = 0
  while i < text.len:
    let n = min(65536, text.len - i)
    let old = buf.len
    buf.setLen(old + n)
    copyMem(addr buf[old], unsafeAddr text[i], n)
    i += n
    var at = 0
    var a, b: int
    var isP: bool
    while nextElement(buf, at, a, b, isP):
      if isP == wantProgrammes: yield make(buf[a ..< b])
      at = b
    let keep = buf.find('<', at)
    if keep < 0: buf.setLen 0
    elif keep > 0: buf = buf[keep .. ^1]

iterator xmltvProgrammes*(text: openArray[char]): XmltvProgramme =
  ## A guide's programmes, from its text (a string or `m.bytes` of a mapped file).
  scanGuide(text, true, programmeOf)

iterator xmltvChannels*(text: openArray[char]): XmltvChannel =
  ## A guide's channels, from its text.
  scanGuide(text, false, channelOf)

# ---- (0.99.9) a long list's order, groups and words made off the drawing thread ---------------------

type
  ListIndex* = object
    ## A list's records in their order -- by group, then by name --, each group's run in it, and
    ## its words to find a record by (`indexList`, `indexListAsync`, `findIn`). Records are their
    ## numbers in the app's own list: nothing of it copied but the names it was given.
    order*: seq[int32]                                  ## the records, in their order
    groups*: seq[tuple[name: string; first, count: int32]]   ## each group's run in `order`
    words: seq[tuple[word: string; rec: int32]]         # (each record's words, sorted)

proc lowered(s: string): string =
  ## (a word as it is looked for: letters in small, any language's)
  for r in s.runes: result.add r.toLower.toUTF8

iterator wordsOf(s: string): string =
  ## (the words of a name: letters and digits, any language's, between the rest)
  var w = ""
  for r in s.runes:
    if r.isAlpha or (r.int < 128 and char(r.int) in Digits): w.add r.toLower.toUTF8
    elif w.len > 0:
      yield w
      w = ""
  if w.len > 0: yield w

proc indexList*(names: openArray[string]; groups: openArray[string] = []; texts: openArray[string] = [];
                sortGroups = false; byName = true): ListIndex =
  ## The order of a list of records -- `names[i]` the record's name, `groups[i]` its group ("News",
  ## "Sports"; none: one group), `texts[i]` more words to find it by (a channel's country, a film's
  ## year) --: by group (as they first come, or by name with `sortGroups`), then by name, letters'
  ## case aside; and its words for `findIn`. Slow for a long list -- 86 000 channels -- : made on a
  ## worker with `indexListAsync`.
  ##
  ## (0.99.16) `byName = false`: each group's records stay in the list's own order -- a provider's
  ## channel numbers --, not put by name.
  let n = names.len
  var keys = newSeq[string](if byName: n else: 0)
  for i in 0 ..< keys.len: keys[i] = lowered(names[i])
  var groupOf = newSeq[int32](n)
  var groupNames: seq[string]
  var seen = initTable[string, int32]()
  for i in 0 ..< n:
    let g = if i < groups.len: groups[i] else: ""
    var k = seen.getOrDefault(g, -1)
    if k < 0:
      k = int32(groupNames.len)
      seen[g] = k
      groupNames.add g
    groupOf[i] = k
  var rank = newSeq[int32](groupNames.len)        # (each group's place)
  var places = newSeq[int32](groupNames.len)
  for i in 0 ..< groupNames.len: places[i] = int32(i)
  if sortGroups:
    places.sort(proc (a, b: int32): int = cmp(lowered(groupNames[a]), lowered(groupNames[b])))
  for place, g in places: rank[g] = int32(place)
  result.order = newSeq[int32](n)
  for i in 0 ..< n: result.order[i] = int32(i)
  result.order.sort(proc (a, b: int32): int =
    result = cmp(rank[groupOf[a]], rank[groupOf[b]])
    if result == 0 and byName: result = cmp(keys[a], keys[b])
    if result == 0: result = cmp(a, b))
  var i = 0
  while i < n:
    let g = groupOf[result.order[i]]
    var j = i
    while j < n and groupOf[result.order[j]] == g: inc j
    result.groups.add (groupNames[g], int32(i), int32(j - i))
    i = j
  for r in 0 ..< n:
    for w in wordsOf(names[r]): result.words.add (w, int32(r))
    if r < texts.len:
      for w in wordsOf(texts[r]): result.words.add (w, int32(r))
  result.words.sort(proc (a, b: tuple[word: string; rec: int32]): int =
    result = cmp(a.word, b.word)
    if result == 0: result = cmp(a.rec, b.rec))

proc findIn*(ix: ListIndex; query: string; most = high(int)): seq[int32] =
  ## The records with a word beginning with each word of `query` ("bbc ar": "BBC Arabic"), in the
  ## list's order (`order`), `most` of them at most; all of them for an empty query.
  var want: seq[string]
  for w in wordsOf(query): want.add w
  if want.len == 0: return ix.order[0 ..< min(most, ix.order.len)]
  var hits: seq[HashSet[int32]]
  for w in want:
    var s = initHashSet[int32]()
    var lo = ix.words.lowerBound(w, proc (a: tuple[word: string; rec: int32]; b: string): int = cmp(a.word, b))
    while lo < ix.words.len and ix.words[lo].word.startsWith(w):
      s.incl ix.words[lo].rec
      inc lo
    hits.add s
  for r in ix.order:
    var all = true
    for s in hits:
      if r notin s:
        all = false
        break
    if all:
      result.add r
      if result.len >= most: break

proc indexListAsync*(names, groups, texts: sink seq[string]; sortGroups = false;
                     byName = true): Job[ListIndex] =
  ## `indexList` on a worker: the window keeps drawing while 86 000 channels are put in order and
  ## their words made; take it whole when it is `done` -- `ix = j.take` -- in one move.
  ## The lists are the job's own (passed, not shared): the app's are not touched meanwhile.
  job(proc (): ListIndex {.gcsafe.} = indexList(names, groups, texts, sortGroups, byName))

proc indexListAsync*[T](names, groups, texts: sink seq[string];
                        pass: proc (ix: var ListIndex; names, groups, texts: seq[string]): T {.closure, gcsafe.};
                        sortGroups = false; byName = true): Job[tuple[ix: ListIndex; own: T]] =
  ## (0.99.16) `indexListAsync` with the app's own pass over it on the same worker, after the order
  ## is made: its pinned channels put first in `ix.order`, its countries counted, its logos'
  ## addresses gathered -- what it gives back is `own`, taken with the index in one move
  ## (`let (ix, mine) = j.take`). What `pass` captures is its own, as a `job`'s work.
  job(proc (): tuple[ix: ListIndex; own: T] {.gcsafe.} =
    result.ix = indexList(names, groups, texts, sortGroups, byName)
    result.own = pass(result.ix, names, groups, texts))
