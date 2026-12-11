## Ramsa TV's lists: a channel, a playlist (an M3U link or file, an Xtream Codes account, a
## Stalker / Ministra portal), their parsers and the requests that fetch them. Nothing here
## draws: every `load...` proc runs on a worker thread and returns what it found.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
## Ramsa TV is free software under the GNU General Public License, version 3 (LICENSE).

import std/[strutils, json, parsejson, streams, uri, base64, times, tables, sets, os, net, nativesockets, locks, algorithm]
import retroui/[http, jobs, lists]
from retroui/tar import gunzip

type
  ChanKind* = enum ckLive, ckMovie, ckSeries
  Chan* = object
    ## A channel, a film or a series of a list. Its words are kept in ONE text (1.4: seven
    ## strings before -- seven headers and up to five pieces of memory a title, half a list's
    ## memory): `name`, `logo`, `url`, `id`, `ext`, `tvg`, then what few have -- `src`, `cu`,
    ## `cus`, `ua`, `rf` -- a separator between them, the empty ones at its end left out. They
    ## are read and set as fields were (`c.name`, `c.url = x`): reading one makes a copy of it,
    ## so what goes through a whole list uses `nameHas`, `cmpNames`, `hasLogo`, `sameChan`,
    ## which copy nothing.
    text*: string
    rating*: uint8             ## a film's or a series' rating out of ten, times ten (74: 7.4; 0 not known)
    added*: int16              ## the day it was added to an account's list, in days from 2020 (0 not known): what is new
    g*: int32                  ## its group: the name's number (`group`, `groupId`) -- kept once, not in each channel (2.8)
    kind*: ChanKind
  Block* = object
    ## A block of channels the user names and fills.
    name*: string
    items*: seq[Chan]
  SourceKind* = enum skM3u, skXtream, skPortal, skFile
  Source* = object
    id*, name*: string
    kind*: SourceKind
    url*: string               ## the list's link, the file's path, the server's or the portal's address
    user*, pass*, mac*: string
    favs*, recent*: seq[Chan]
    hidden*: seq[string]       ## groups deleted from the list
    removed*: seq[string]      ## channels deleted from the list (`chanKey`)
    blocks*: seq[Block]
    guide*: string             ## the guide's link (XMLTV), "" for none
    updated*: int64            ## when the list last came (Unix seconds)
    count*: int                ## how many channels it had when last open
    etag*, modified*: string   ## what the list's server said of it: asked "changed since?" next time
  Loaded* = object
    channels*: seq[Chan]
    error*: string
    info*: string              ## an account's state, its last day
    token*: string             ## a portal's (kept while the app runs)
    about*: Info               ## a series: what its page shows
    epPlot*, epLen*: seq[string]   ## a series' episodes: what happens in each, how long it is (1.4)
    base*: string              ## a portal's load address that answered
    guide*: string             ## the guide's link an M3U list names
    etag*, modified*: string
    same*: bool                ## the server said the list has not changed: what is kept stands
  Person* = object
    ## Someone of a film's cast or crew.
    name*: string
    role*: string              ## the character played; a crew member's job ("Director")
    photo*: string             ## a picture's address ("" none)
    id*: string                ## The Movie Database's number of the person ("" not known)
    crew*: bool
  Info* = object
    ## What is known of a film or a series, for its page.
    persons*: seq[Person]      ## its cast, then its director and writers (1.2)
    title*, plot*, people*, director*, genre*, rating*, released*, length*: string
    poster*, backdrop*: string
    trailer*: string           ## YouTube's id of its trailer ("" none)
    found*: bool
  OrgInfo* = object
    ## A channel as iptv-org's database knows it.
    country*, categories*, website*, network*: string
  Renderer* = object
    ## A TV or a speaker on the network that plays what it is sent (DLNA / UPnP).
    name*, control*: string
  Probe* = object
    ## A stream looked at ahead of playing it.
    alive*: bool
    answered*: bool            ## a server answered (not: the device is offline)
    variant*: string           ## an HLS list of qualities: the one to start with ("" none to choose)
  Programme* = object
    title*, about*: string
    start*, stop*: int64       ## Unix seconds
    startText*: string         ## Xtream: its start as the server writes it
    archive*: bool             ## Xtream: kept by the server (catch-up)

const
  Org = "https://iptv-org.github.io/iptv/"
  Starters* = [
    ("Free Movies and Shows", "iptv-org: Movies", Org & "categories/movies.m3u"),
    ("Free Movies and Shows", "iptv-org: Series", Org & "categories/series.m3u"),
    ("Free Movies and Shows", "iptv-org: Classic films and shows", Org & "categories/classic.m3u"),
    ("Free Movies and Shows", "iptv-org: Animation", Org & "categories/animation.m3u"),
    ("Free Movies and Shows", "iptv-org: Documentary", Org & "categories/documentary.m3u"),
    ("Free Movies and Shows", "iptv-org: Comedy", Org & "categories/comedy.m3u"),
    ("Free Movies and Shows", "iptv-org: Entertainment", Org & "categories/entertainment.m3u"),
    ("Free TV", "iptv-org: every channel, by category", Org & "index.category.m3u"),
    ("Free TV", "iptv-org: every channel, by country", Org & "index.country.m3u"),
    ("Free TV", "iptv-org: every channel, by language", Org & "index.language.m3u"),
    ("Free TV", "iptv-org: News", Org & "categories/news.m3u"),
    ("Free TV", "iptv-org: Sports", Org & "categories/sports.m3u"),
    ("Free TV", "iptv-org: Kids", Org & "categories/kids.m3u"),
    ("Free TV", "iptv-org: Music", Org & "categories/music.m3u"),
    ("Free TV", "iptv-org: Arabic", Org & "languages/ara.m3u"),
    ("Free TV", "Free-TV: the world's free channels", "https://raw.githubusercontent.com/Free-TV/IPTV/master/playlist.m3u8")]
    ## Free lists to start with (section, name, link): streams their broadcasters publish
    ## themselves, as iptv-org (github.com/iptv-org) and Free-TV list them.
  DefaultStarter* = 7                    ## the one a new user starts with
  StbAgent = "Mozilla/5.0 (QtEmbedded; U; Linux; C) AppleWebKit/533.3 (KHTML, like Gecko) " &
             "MAG200 stbapp ver: 2 rev: 250 Safari/533.3"

# ---- M3U ---------------------------------------------------------------------------------------------


# ---- a channel's group, and what few channels have --------------------------------------------
# A list of 120,000 titles has a few hundred groups: each name is kept once, here, and a channel
# has its number. Parsers run on other threads, so the table is behind a lock; it only grows.

var groupLock: Lock
var groupNames = @[""]
var groupIds: Table[string, int32]
initLock(groupLock)

proc groupId*(name: string): int32 {.gcsafe.} =
  ## The number of the group `name` (0 for "").
  if name.len == 0: return 0
  {.cast(gcsafe).}:
    withLock groupLock:
      result = groupIds.getOrDefault(name, -1)
      if result < 0:
        result = int32(groupNames.len)
        groupNames.add name
        groupIds[name] = result

proc groupName*(g: int32): string {.gcsafe.} =
  {.cast(gcsafe).}:
    withLock groupLock:
      if g > 0 and g < groupNames.len: result = groupNames[g]

proc groupCount*(): int {.gcsafe.} =
  {.cast(gcsafe).}:
    withLock groupLock: result = groupNames.len

proc group*(c: Chan): string {.gcsafe.} = groupName(c.g)
proc `group=`*(c: var Chan; name: string) {.gcsafe.} = c.g = groupId(name)

proc dayOf*(unixSeconds: int64): int16 =
  ## A moment as a channel's `added` counts days.
  if unixSeconds <= 1577836800: 0'i16
  else: int16(clamp((unixSeconds - 1577836800) div 86400, 1, 32000))

const FS* = '\x1e'             ## between a channel's words in its `text`

proc span*(c: Chan; k: int): Slice[int] {.inline.} =
  ## Where a channel's `k`-th word is in its text (empty: a slice of no length).
  var n = 0
  var a = 0
  for i in 0 ..< c.text.len:
    if c.text[i] == FS:
      if n == k: return a ..< i
      inc n
      a = i + 1
  if n == k: a ..< c.text.len else: 0 ..< 0

proc field(c: Chan; k: int): string {.inline.} =
  let s = c.span(k)
  if s.len > 0: c.text[s] else: ""

proc setField(c: var Chan; k: int; v: string) =
  var parts = c.text.split(FS)
  if parts.len < 11: parts.setLen(11)
  parts[k] = v.replace(FS, ' ')
  var last = parts.high
  while last > 0 and parts[last].len == 0: dec last
  parts.setLen(last + 1)
  c.text = parts.join($FS)

proc chan*(name = ""; logo = ""; url = ""; id = ""; ext = ""; tvg = ""; g = 0'i32; kind = ckLive;
           added = 0'i16; rating = 0'u8): Chan =
  ## A channel made of its words (what `Chan(name: ...)` was).
  result = Chan(g: g, kind: kind, added: added, rating: rating)
  let parts = [name, logo, url, id, ext, tvg]
  var last: int = parts.high
  while last > 0 and parts[last].len == 0: dec last
  var n: int = last
  for k in 0 .. last: n += parts[k].len
  result.text = newStringOfCap(n)
  for k in 0 .. last:
    if k > 0: result.text.add FS
    if FS in parts[k]: result.text.add parts[k].replace(FS, ' ')
    else: result.text.add parts[k]

proc name*(c: Chan): string {.inline.} = c.field(0)
proc logo*(c: Chan): string {.inline.} = c.field(1)    ## its picture's address
proc url*(c: Chan): string {.inline.} = c.field(2)     ## the stream's address ("" when it is built or asked for: `id`)
proc id*(c: Chan): string {.inline.} = c.field(3)      ## Xtream: the stream's or the series' number; a portal: its `cmd`
proc ext*(c: Chan): string {.inline.} = c.field(4)     ## Xtream: a film's container (mp4, mkv); "arch": a live channel kept to watch later
proc tvg*(c: Chan): string {.inline.} = c.field(5)     ## its name in the guide (tvg-id)
proc src*(c: Chan): string {.inline.} = c.field(6)     ## the playlist it came from (a block's channel: played with that one's account)
proc cu*(c: Chan): string {.inline.} = c.field(7)      ## an M3U channel kept to watch later: how (catchup=)
proc cus*(c: Chan): string {.inline.} = c.field(8)     ## ... and its address' pattern
proc ua*(c: Chan): string {.inline.} = c.field(9)      ## what its server wants sent: a User-Agent
proc rf*(c: Chan): string {.inline.} = c.field(10)     ## ... a Referer
proc `name=`*(c: var Chan; v: string) = c.setField(0, v)
proc `logo=`*(c: var Chan; v: string) = c.setField(1, v)
proc `url=`*(c: var Chan; v: string) = c.setField(2, v)
proc `id=`*(c: var Chan; v: string) = c.setField(3, v)
proc `ext=`*(c: var Chan; v: string) = c.setField(4, v)
proc `tvg=`*(c: var Chan; v: string) = c.setField(5, v)
proc `src=`*(c: var Chan; v: string) = c.setField(6, v)
proc `cu=`*(c: var Chan; v: string) = c.setField(7, v)
proc `cus=`*(c: var Chan; v: string) = c.setField(8, v)
proc `ua=`*(c: var Chan; v: string) = c.setField(9, v)
proc `rf=`*(c: var Chan; v: string) = c.setField(10, v)

proc hasMore*(c: Chan): bool {.inline.} = c.span(6).len + c.span(7).len + c.span(8).len + c.span(9).len + c.span(10).len > 0
proc hasLogo*(c: Chan): bool {.inline.} = c.span(1).len > 8       ## (an address, not a word)
proc hasUrl*(c: Chan): bool {.inline.} = c.span(2).len > 0
proc hasId*(c: Chan): bool {.inline.} = c.span(3).len > 0
proc hasExt*(c: Chan): bool {.inline.} = c.span(4).len > 0

proc sameWord(a: Chan; b: Chan; k: int): bool {.inline.} =
  let (x, y) = (a.span(k), b.span(k))
  if x.len != y.len: return false
  if x.len == 0: return true
  cmpMem(unsafeAddr a.text[x.a], unsafeAddr b.text[y.a], x.len) == 0

proc idIs*(c: Chan; id: string): bool {.inline.} =
  ## The channel's number is `id` (nothing copied).
  let s = c.span(3)
  s.len == id.len and id.len > 0 and cmpMem(unsafeAddr c.text[s.a], unsafeAddr id[0], id.len) == 0

proc sameChan*(a, b: Chan): bool =
  ## The same channel: its kind, name, number and address (nothing copied).
  a.kind == b.kind and sameWord(a, b, 0) and sameWord(a, b, 3) and sameWord(a, b, 2)

proc nameHas*(c: Chan; x: string): bool =
  ## `x` (small letters) is in the channel's name, whatever the size of its letters.
  let s = c.span(0)
  if x.len == 0: return true
  for i in s.a .. s.b - x.len + 1:
    var k = 0
    while k < x.len and toLowerAscii(c.text[i + k]) == x[k]: inc k
    if k == x.len: return true
  false

proc nameStarts*(c: Chan; low: string; extra = 8): bool =
  ## The name begins with `low` (small letters) and is at most `extra` letters longer:
  ## "Dune: Part Two (2024)" for "dune: part two".
  let s = c.span(0)
  if s.len < low.len or s.len > low.len + extra: return false
  for k in 0 ..< low.len:
    if toLowerAscii(c.text[s.a + k]) != low[k]: return false
  true

proc cmpNames*(a, b: Chan): int =
  ## Two channels' names, whatever the size of their letters (for sorting).
  let (x, y) = (a.span(0), b.span(0))
  for k in 0 ..< min(x.len, y.len):
    let d = ord(toLowerAscii(a.text[x.a + k])) - ord(toLowerAscii(b.text[y.a + k]))
    if d != 0: return d
  x.len - y.len


proc attr(line, name: string): string =
  let k = line.find(name & "=\"")
  if k < 0: return ""
  let a = k + name.len + 2
  let b = line.find('"', a)
  if b < 0: "" else: line[a ..< b]

proc kindOfUrl(url: string): ChanKind =
  let low = url.toLowerAscii
  let path = low.split('?')[0]
  if "/series/" in path: ckSeries
  elif "/movie/" in path or path.endsWith(".mp4") or path.endsWith(".mkv") or path.endsWith(".avi") or
       path.endsWith(".mov"): ckMovie
  else: ckLive

type M3uState* = object
  ## Where the reading of an M3U list is: the channel begun by an #EXTINF line, waiting for its address.
  cur: Chan
  have: bool

proc m3uLine*(st: var M3uState; raw: string; list: var seq[Chan]) =
  ## One line of an M3U list (2.0: a list is read a line at a time as it comes from its server,
  ## never whole in memory): an `#EXTINF` line (its `tvg-logo`, `group-title`, the name after the
  ## first comma outside quotes), an `#EXTGRP` line, then the address. Lines it does not know are
  ## passed over; an address alone is named by itself.
  let l = raw.strip
  if l.len == 0: return
  if l.startsWith("#EXTINF"):
    st.cur = chan(logo = attr(l, "tvg-logo"), g = groupId(attr(l, "group-title")), tvg = attr(l, "tvg-id"))
    block:
      let how = attr(l, "catchup").toLowerAscii
      let pattern = attr(l, "catchup-source")
      if how.len > 0: st.cur.cu = how
      if pattern.len > 0: st.cur.cus = pattern
    if st.cur.cu.len == 0: st.cur.cu = attr(l, "catchup-type").toLowerAscii
    if st.cur.cu.len == 0 and (attr(l, "timeshift").len > 0 or attr(l, "tvg-rec").len > 0): st.cur.cu = "shift"
    var quoted = false
    var comma = -1
    for i, c in l:
      if c == '"': quoted = not quoted
      elif c == ',' and not quoted:
        comma = i
        break
    let n = if comma >= 0: l[comma + 1 .. ^1].strip else: ""
    st.cur.name = if n.len > 0: n else: attr(l, "tvg-name")
    if "\xE2\x92" in st.cur.name or "\xE2\x93" in st.cur.name:
      # (Free-TV's circled letters -- geo-blocked, YouTube... -- out of the name)
      var clean = ""
      var i = 0
      while i < st.cur.name.len:
        if i + 2 < st.cur.name.len and st.cur.name[i] == '\xE2' and st.cur.name[i + 1] in {'\x92', '\x93'}: i += 3
        else:
          clean.add st.cur.name[i]
          inc i
      st.cur.name = clean.strip
    st.have = true
  elif l.startsWith("#EXTGRP:"):
    if st.have and st.cur.g == 0: st.cur.group = l[8 .. ^1].strip
  elif l.startsWith("#EXTVLCOPT:"):
    # (what the channel's server wants sent, as VLC's lists write it)
    let o = l[11 .. ^1]
    let low = o.toLowerAscii
    if st.have and low.startsWith("http-user-agent="): st.cur.ua = o[16 .. ^1].strip
    elif st.have and (low.startsWith("http-referrer=") or low.startsWith("http-referer=")):
      st.cur.rf = o[o.find('=') + 1 .. ^1].strip
  elif l[0] == '#': return
  else:
    let low = l.toLowerAscii
    if not (low.startsWith("http://") or low.startsWith("https://") or low.startsWith("rtsp://")):
      st.have = false
      return
    if not st.have: st.cur = Chan()
    let bar = l.find('|')                # (VLC's "|User-Agent=...": the address before it)
    st.cur.url = if bar > 0: l[0 ..< bar] else: l
    if bar > 0:
      for part in l[bar + 1 .. ^1].split('&'):
        let eq = part.find('=')
        if eq < 0: return
        let k = part[0 ..< eq].toLowerAscii
        let v = try: decodeUrl(part[eq + 1 .. ^1]) except CatchableError: part[eq + 1 .. ^1]
        if k == "user-agent": st.cur.ua = v
        elif k == "referer" or k == "referrer": st.cur.rf = v
    if st.cur.name.len == 0: st.cur.name = st.cur.url
    st.cur.kind = kindOfUrl(st.cur.url)
    list.add st.cur
    st.have = false


proc parseM3u*(text: string): seq[Chan] =
  ## The channels of an M3U list held as a text.
  var st: M3uState
  for raw in text.splitLines: m3uLine(st, raw, result)

proc m3uGuide*(text: string): string =
  ## The guide's link an M3U list names in its first line (url-tvg, x-tvg-url), "" for none.
  let head = text[0 ..< min(text.len, 2000)].splitLines[0]
  for name in ["url-tvg", "x-tvg-url", "tvg-url"]:
    let v = attr(head, name)
    if v.len > 0: return v.split(',')[0].strip

proc chanKey*(c: Chan): string =
  ## What a channel is known by when it is deleted from a list (it stays deleted after a refresh).
  $ord(c.kind) & "|" & c.group & "|" & c.name

# ---- kept on the disk: a line a channel -----------------------------------------------------------------

proc addFlat(res: var string; s: string) =
  if s.find({'\t', '\n', '\r'}) < 0:      # (nearly every one: added whole)
    res.add s
    return
  for ch in s:
    if ch == '\t' or ch == '\n': res.add ' '
    elif ch != '\r': res.add ch

proc toLines*(list: openArray[Chan]): string =
  result = newStringOfCap(list.len * 150)
  for c in list:
    result.addFlat c.name; result.add '\t'
    result.addFlat c.logo; result.add '\t'
    result.addFlat groupName(c.g); result.add '\t'
    result.addFlat c.url; result.add '\t'
    result.addFlat c.id; result.add '\t'
    result.addFlat c.ext; result.add '\t'
    result.add char(ord('0') + ord(c.kind)); result.add '\t'
    result.addFlat c.tvg; result.add '\t'
    if not c.hasMore: result.add "\t\t\t"
    else:
      result.addFlat c.ua; result.add '\t'
      result.addFlat c.rf; result.add '\t'
      result.addFlat c.cu; result.add '\t'
      result.addFlat c.cus
    if c.added > 0 or c.rating > 0:
      result.add '\t'
      result.addInt int(c.added)
    if c.rating > 0:
      result.add '\t'
      result.addInt int(c.rating)
    result.add '\n'

proc fromLines*(text: string): seq[Chan] =
  ## (read in place: no list of the lines and none of each line's parts beside the text)
  result = newSeqOfCap[Chan](text.count('\n') + 1)
  var f: array[14, Slice[int]]
  var lastG = ""
  var lastId = 0'i32
  var at = 0
  while at < text.len:
    var stop = text.find('\n', at)
    if stop < 0: stop = text.len
    var last = stop
    if last > at and text[last - 1] == '\r': dec last
    var n = 0
    var a = at
    for i in at .. last:
      if i == last or text[i] == '\t':
        if n < 14: f[n] = a ..< i
        inc n
        a = i + 1
    if n >= 7:
      template part(k: int): string = (if k < n and f[k].len > 0: text[f[k]] else: "")
      let k = if f[6].len == 1 and text[f[6].a] in {'0' .. '2'}: ord(text[f[6].a]) - ord('0') else: 0
      # (a list's channels come group by group: the last group's number kept, the lock not taken)
      if f[2].len != lastG.len or (f[2].len > 0 and cmpMem(unsafeAddr text[f[2].a], unsafeAddr lastG[0], lastG.len) != 0):
        lastG = part(2)
        lastId = groupId(lastG)
      # (its words written once, in one piece of memory: name, logo, url, id, ext, tvg, -, cu, cus, ua, rf)
      var c = Chan(g: lastId, kind: ChanKind(k))
      const order = [0, 1, 3, 4, 5, 7, -1, 10, 11, 8, 9]
      var lastK = 0
      var size = 0
      for j in 0 .. order.high:
        let q = order[j]
        if q >= 0 and q < n and f[q].len > 0:
          lastK = j
          size += f[q].len
      c.text = newString(size + lastK)
      var w = 0
      for j in 0 .. lastK:
        if j > 0:
          c.text[w] = FS
          inc w
        let q = order[j]
        if q >= 0 and q < n and f[q].len > 0:
          copyMem(addr c.text[w], unsafeAddr text[f[q].a], f[q].len)
          w += f[q].len
      if n > 12:
        if n > 12 and f[12].len in 1 .. 5:
          var d = 0
          for i in f[12]:
            if text[i] in {'0' .. '9'}: d = d * 10 + ord(text[i]) - ord('0')
          c.added = int16(min(d, 32000))
        if n > 13 and f[13].len in 1 .. 3:
          var d = 0
          for i in f[13]:
            if text[i] in {'0' .. '9'}: d = d * 10 + ord(text[i]) - ord('0')
          c.rating = uint8(min(d, 100))
      result.add c
    at = stop + 1

proc toJson*(c: Chan): JsonNode =
  %*{"n": c.name, "l": c.logo, "g": c.group, "u": c.url, "i": c.id, "e": c.ext, "k": ord(c.kind), "t": c.tvg, "a": c.ua, "r": c.rf, "s": c.src, "cu": c.cu, "cus": c.cus}

proc channelOf*(j: JsonNode): Chan =
  result = chan(name = j{"n"}.getStr, logo = j{"l"}.getStr, g = groupId(j{"g"}.getStr), url = j{"u"}.getStr,
          id = j{"i"}.getStr, ext = j{"e"}.getStr, tvg = j{"t"}.getStr, kind = ChanKind(clamp(j{"k"}.getInt, 0, 2)))
  for (k, v) in [(0, j{"s"}.getStr), (1, j{"cu"}.getStr), (2, j{"cus"}.getStr), (3, j{"a"}.getStr), (4, j{"r"}.getStr)]:
    if v.len > 0: result.setField(6 + k, v)

# ---- Xtream Codes ------------------------------------------------------------------------------------------

proc js(n: JsonNode): string =
  ## (a value a server writes as a number one day and as text the next)
  if n == nil: ""
  else:
    case n.kind
    of JString: n.getStr
    of JInt: $n.getInt
    of JFloat: $n.getFloat.int
    else: ""

proc cleanBase*(url: string): string =
  ## A server's address as typed, made whole: its scheme, no page, no slash at its end.
  result = url.strip
  if result.len == 0: return
  if "://" notin result: result = "http://" & result
  for tail in ["/player_api.php", "/get.php", "/c/", "/c", "/portal.php", "/server/load.php"]:
    let k = result.find(tail & "?")
    if k > 0: result = result[0 ..< k]
    if result.endsWith(tail): result.setLen(result.len - tail.len)
  while result.endsWith("/"): result.setLen(result.len - 1)

proc xtApi*(s: Source; action = ""): string =
  result = cleanBase(s.url) & "/player_api.php?username=" & encodeUrl(s.user) & "&password=" &
           encodeUrl(s.pass)
  if action.len > 0: result.add "&action=" & action

proc xtGuideUrl*(s: Source): string =
  ## An Xtream account's whole guide (XMLTV).
  cleanBase(s.url) & "/xmltv.php?username=" & encodeUrl(s.user) & "&password=" & encodeUrl(s.pass)

proc playUrl*(s: Source; c: Chan; ts = false): string =
  ## A channel's address: its own, or an Xtream account's built from its number (`ts`: the
  ## MPEG-TS stream instead of HLS). "" when it must be asked for (a portal's).
  if c.url.len > 0: return c.url
  if s.kind != skXtream or c.id.len == 0: return ""
  let b = cleanBase(s.url) & "/"
  let who = encodeUrl(s.user) & "/" & encodeUrl(s.pass) & "/" & c.id
  case c.kind
  of ckLive: b & "live/" & who & (if ts: ".ts" else: ".m3u8")
  of ckMovie: b & "movie/" & who & "." & (if c.ext.len > 0: c.ext else: "mp4")
  of ckSeries: b & "series/" & who & "." & (if c.ext.len > 0: c.ext else: "mp4")

proc getJson(url: string; headers: openArray[(string, string)] = []; timeout = 60): tuple[j: JsonNode; err: string] =
  let r = httpRequest("GET", url, headers, timeoutSec = timeout)
  if r.status == 0: return (nil, if r.error.len > 0: r.error else: "No answer from the server.")
  if r.status != 200: return (nil, "The server answered " & $r.status & ".")
  try: (parseJson(r.body), "")
  except CatchableError: (nil, "The server's answer is not one this app reads.")

proc eachObject*(body: sink string; keys: openArray[string];
                 use: proc (vals: openArray[string]) {.closure, gcsafe.}): bool {.gcsafe.} =
  ## A long list a server sends as JSON, read as it goes by: of each object the values of `keys`
  ## (a number as its digits, a list of texts joined with ", ", "" for what is not there),
  ## handed to `use`. No tree of the whole list is built: a list of 70,000 films took 340 MB as
  ## one, this takes what the text itself takes.
  ##
  ## The list is an array of objects -- or, as some servers send it (2.8.1), an object with the
  ## items as its members (`{"1": {...}, "2": {...}}`) or holding the array (`{"data": [...]}`);
  ## whatever stands before the JSON (a byte-order mark, a server's warning) is passed over.
  ## False when the text is neither.
  var p: JsonParser
  var vals = newSeq[string](keys.len)
  let keys = @keys
  var start = 0
  while start < body.len and body[start] notin {'[', '{'}: inc start
  if start >= body.len: return false
  if start > 0: body = body[start .. ^1]

  proc item(p: var JsonParser): bool =
    ## (an object's members, the parser just past its `{`; false when the text ended in it)
    for v in vals.mitems: v.setLen(0)
    while true:
      next(p)                               # a name, or the object's end
      if p.kind != jsonString: break
      var slot = -1
      for i, k in keys:
        if k == p.a:
          slot = i
          break
      next(p)                               # its value
      case p.kind
      of jsonString, jsonInt:
        if slot >= 0: vals[slot] = p.a
      of jsonFloat:
        if slot >= 0: vals[slot] = p.a
      of jsonArrayStart, jsonObjectStart:
        if p.kind == jsonObjectStart: slot = -1    # (only a list's texts are taken)
        var depth = 1
        while depth > 0:
          next(p)
          case p.kind
          of jsonArrayStart, jsonObjectStart: inc depth
          of jsonArrayEnd, jsonObjectEnd: dec depth
          of jsonEof, jsonError: return false
          of jsonString:
            if slot >= 0 and depth == 1:
              if vals[slot].len > 0: vals[slot].add ", "
              vals[slot].add p.a
          else: discard
      of jsonEof, jsonError: return false
      else: discard
    use(vals)
    true

  proc items(p: var JsonParser): bool =
    ## (an array's items, the parser just past its `[`)
    while true:
      next(p)
      case p.kind
      of jsonArrayEnd: return true
      of jsonEof, jsonError: return false
      of jsonObjectStart:
        if not item(p): return false
      else: discard                         # (a value that is not an object: passed over)

  try:
    open(p, newStringStream(body), "list")
    defer: close(p)
    next(p)
    if p.kind == jsonArrayStart:
      discard items(p)
      result = true
    elif p.kind == jsonObjectStart:
      result = true
      while true:
        next(p)                             # a member's name
        if p.kind != jsonString: break
        next(p)
        case p.kind
        of jsonObjectStart:
          if not item(p): break
        of jsonArrayStart:
          if not items(p): break
        of jsonEof, jsonError: break
        else: discard
  except CatchableError: result = false

proc xtKind(s: Source; kind: ChanKind; res: var Loaded) =
  let (cats, list, idKey, picKey) = case kind
    of ckLive: ("get_live_categories", "get_live_streams", "stream_id", "stream_icon")
    of ckMovie: ("get_vod_categories", "get_vod_streams", "stream_id", "stream_icon")
    of ckSeries: ("get_series_categories", "get_series", "series_id", "cover")
  var names: seq[(string, string)]
  let (cj, _) = getJson(xtApi(s, cats))
  if cj != nil and cj.kind == JArray:
    for c in cj: names.add (js(c{"category_id"}), js(c{"category_name"}))
  elif cj != nil and cj.kind == JObject:      # (some servers: the categories as an object's members)
    for k, c in cj:
      if c.kind == JObject: names.add (js(c{"category_id"}), js(c{"category_name"}))
  var cat: Table[string, int32]
  for (i, n) in names: cat[i] = groupId(n)
  let live = kind == ckLive
  var got: seq[Chan]
  var seen: HashSet[string]
  var inCat = ""                            # (asked category by category: the one being read)
  let keys = ["name", picKey, idKey, "container_extension", "epg_channel_id", "tv_archive", "category_id",
              "added", "last_modified", "rating", "rating_5based"]
  let take = proc (v: openArray[string]) {.gcsafe.} =
    if v[2].len == 0: return
    if inCat.len > 0 and seen.containsOrIncl(v[2]): return
    var c = chan(name = v[0], logo = v[1], id = v[2], kind = kind, ext = v[3])
    if live:
      c.tvg = v[4]
      c.ext = if v[5] == "1": "arch" else: ""
    c.g = cat.getOrDefault(if v[6].len > 0: v[6] else: inCat)
    let whenAdded = if v[7].len > 0: v[7] else: v[8]
    if whenAdded.len in 9 .. 11:
      try: c.added = dayOf(parseBiggestInt(whenAdded))
      except ValueError: discard
    if not live:
      # (out of ten as the server says it -- "7.4", or out of five)
      try:
        if v[9].len > 0 and v[9] != "0": c.rating = uint8(clamp(int(parseFloat(v[9]) * 10 + 0.5), 0, 100))
        elif v[10].len > 0 and v[10] != "0": c.rating = uint8(clamp(int(parseFloat(v[10]) * 20 + 0.5), 0, 100))
      except ValueError: discard
    got.add c
  var why = ""
  let r = httpRequest("GET", xtApi(s, list), timeoutSec = 120)
  if r.status != 200:
    why = if r.status == 0: (if r.error.len > 0: r.error else: "No answer from the server.")
          else: "The server answered " & $r.status & "."
  else:
    got = newSeqOfCap[Chan](r.body.len div 300)
    let size = r.body.len
    let head = r.body[0 ..< min(60, r.body.len)].multiReplace(("\n", " "), ("\r", ""), ("\t", " "))
    if not eachObject(r.body, keys, take): why = "The server's answer is not a list (\"" & head & "\")."
    elif got.len == 0: why = "The server's list is empty (" & $size & " bytes: \"" & head & "\")."
  if got.len == 0 and names.len > 0:
    # (2.8.1: some servers give the whole list of a kind to no one -- too long, or switched off --
    # and each category's when asked for it: asked one after another, as their own apps do)
    var failed = 0
    for n, (id, name) in names:
      if n >= 600 or (failed >= 4 and got.len == 0): break
      inCat = id
      let rc = httpRequest("GET", xtApi(s, list) & "&category_id=" & encodeUrl(id), timeoutSec = 45)
      if rc.status != 200 or not eachObject(rc.body, keys, take): inc failed
    if got.len > 0: res.info.add (if res.info.len > 0: " \xC2\xB7 " else: "") & "read by category"
  if got.len == 0:
    res.error = ["Live TV", "Movies", "Series"][ord(kind)] & ": " & (if why.len > 0: why else: "nothing came.")
  res.channels = move got

proc loadXtreamKind*(s: Source; kind: ChanKind): Loaded {.gcsafe.} =
  ## One part of an Xtream account -- its live channels (with who the account is), its films or
  ## its series --, so the three are asked for side by side and each shows as it comes.
  if kind == ckLive:
    let (me, err) = getJson(xtApi(s), timeout = 30)
    if me == nil:
      result.error = err
      return
    let u = me{"user_info"}
    if u == nil or js(u{"auth"}) == "0":
      result.error = "The server did not accept this user name and password."
      return
    result.info = js(u{"status"})
    let exp = js(u{"exp_date"})
    if exp.len > 0:
      try: result.info.add " \xC2\xB7 until " & fromUnix(parseInt(exp)).format("d MMM yyyy")
      except CatchableError: discard
  xtKind(s, kind, result)

proc loadXtream*(s: Source): Loaded {.gcsafe.} =
  ## The whole account, one part after another (a worker with nothing else to do).
  for kind in ChanKind:
    let part = loadXtreamKind(s, kind)
    if kind == ckLive:
      result.info = part.info
      result.error = part.error
      if part.error.len > 0 and part.channels.len == 0: return
    result.channels.add part.channels
  if result.channels.len > 0: result.error = ""
  elif result.error.len == 0: result.error = "This account has no channels."

proc ytId*(s: string): string =
  ## YouTube's id out of what a server gives: the id itself or a whole address.
  result = s.strip
  for mark in ["v=", "youtu.be/", "embed/"]:
    let k = result.find(mark)
    if k >= 0:
      result = result[k + mark.len .. ^1]
      break
  for i, c in result:
    if c notin Letters + Digits + {'-', '_'}:
      result.setLen(i)
      break
  if result.len notin 6 .. 20: result = ""

proc infoOf(i: JsonNode): Info =
  ## (an Xtream server's "info" of a film or a series: the names differ from server to server)
  if i == nil or i.kind != JObject: return
  proc any(keys: varargs[string]): string =
    for k in keys:
      let v = js(i{k}).strip
      if v.len > 0: return v
  result.title = any("name", "title", "o_name")
  result.plot = any("plot", "description", "overview")
  result.people = any("cast", "actors")
  result.director = any("director")
  result.genre = any("genre")
  result.rating = any("rating", "rating_5based")
  result.released = any("releasedate", "release_date", "releaseDate")
  result.length = any("duration", "episode_run_time")
  result.poster = any("movie_image", "cover_big", "cover")
  let bd = i{"backdrop_path"}
  if bd != nil and bd.kind == JArray and bd.len > 0: result.backdrop = js(bd[0])
  elif bd != nil: result.backdrop = js(bd)
  if result.length in ["0", "00:00:00", "0 min"]: result.length = ""
  if result.rating in ["0", "0.0"]: result.rating = ""
  result.trailer = ytId(any("youtube_trailer", "trailer"))
  result.found = result.plot.len > 0 or result.people.len > 0 or result.genre.len > 0
  for n in result.people.split({',', '/'}):
    if n.strip.len > 1 and result.persons.len < 16: result.persons.add Person(name: n.strip)
  for n in result.director.split({',', '/'}):
    if n.strip.len > 1: result.persons.add Person(name: n.strip, role: "Director", crew: true)

proc loadVodInfo*(s: Source; id: string): Info {.gcsafe.} =
  ## A film of an Xtream account: its plot, its people, its trailer.
  let (j, _) = getJson(xtApi(s, "get_vod_info") & "&vod_id=" & encodeUrl(id), timeout = 25)
  if j != nil: result = infoOf(j{"info"})

proc cleanTitle*(name: string): tuple[title, year: string] =
  ## A film's name as a list writes it, made fit to look up: tags in brackets, the quality and
  ## an episode's mark cut off, the year taken out.
  var t = name
  for (a, b) in [('[', ']'), ('(', ')')]:
    while true:
      let i = t.find(a)
      let j = if i >= 0: t.find(b, i) else: -1
      if i < 0 or j < 0: break
      let inside = t[i + 1 ..< j].strip
      if inside.len == 4 and inside.allCharsInSet(Digits): result.year = inside
      t = t[0 ..< i] & " " & t[j + 1 .. ^1]
  let bar = t.find('|')
  if bar > 0: t = t[0 ..< bar]
  var words: seq[string]
  for w in t.splitWhitespace:
    let u = w.toUpperAscii
    if u in ["HD", "FHD", "UHD", "4K", "SD", "HEVC", "1080P", "720P", "2160P", "MULTI", "VOSTFR"]: continue
    if u.len >= 4 and u[0] == 'S' and u[1] in Digits and 'E' in u: break    # (S01E02: a series' name before it)
    if w.len == 4 and w.allCharsInSet(Digits) and words.len > 0 and (w.startsWith("19") or w.startsWith("20")):
      result.year = w
      continue
    words.add w
  result.title = words.join(" ").strip(chars = {' ', '-', ':', '.'})

proc personsOf(credits, creators: JsonNode): seq[Person] =
  ## The Movie Database's credits as persons: the first sixteen of the cast with whom they
  ## play, then the director, the writers and a series' creators.
  proc photoOf(n: JsonNode): string =
    let p = n{"profile_path"}.getStr
    if p.len > 0: "https://image.tmdb.org/t/p/w185" & p else: ""
  for c in credits{"cast"}.getElems:
    if result.len >= 16: break
    result.add Person(name: c{"name"}.getStr, role: c{"character"}.getStr, photo: photoOf(c), id: js(c{"id"}))
  var seen: seq[string]
  for c in creators.getElems:
    if c{"name"}.getStr notin seen:
      seen.add c{"name"}.getStr
      result.add Person(name: c{"name"}.getStr, role: "Creator", photo: photoOf(c), id: js(c{"id"}), crew: true)
  for want in ["Director", "Screenplay", "Writer"]:
    for c in credits{"crew"}.getElems:
      if c{"job"}.getStr == want and c{"name"}.getStr notin seen and seen.len < 6:
        seen.add c{"name"}.getStr
        result.add Person(name: c{"name"}.getStr, role: (if want == "Screenplay": "Writer" else: want), photo: photoOf(c),
                          id: js(c{"id"}), crew: true)

proc loadPersonTitles*(key, id: string): tuple[about: string; titles: seq[string]] {.gcsafe.} =
  ## What else someone played in or made, as The Movie Database lists it (the user's key): a
  ## line about them, and the films' and series' names, the best known first.
  let (j, _) = getJson("https://api.themoviedb.org/3/person/" & encodeUrl(id) & "?api_key=" & encodeUrl(key.strip) &
                       "&append_to_response=combined_credits", timeout = 20)
  if j == nil: return
  var facts: seq[string]
  if j{"known_for_department"}.getStr.len > 0: facts.add j{"known_for_department"}.getStr
  if j{"birthday"}.getStr.len >= 4: facts.add "born " & j{"birthday"}.getStr[0 .. 3]
  if j{"place_of_birth"}.getStr.len > 0: facts.add j{"place_of_birth"}.getStr
  result.about = facts.join("  \xC2\xB7  ")
  var all: seq[(float, string)]
  for part in ["cast", "crew"]:
    for c in j{"combined_credits"}{part}.getElems:
      var name = c{"title"}.getStr
      if name.len == 0: name = c{"name"}.getStr
      if name.len >= 2: all.add (-c{"popularity"}.getFloat, name)
  all.sort()
  for (p, name) in all:
    if name notin result.titles and result.titles.len < 120: result.titles.add name

proc loadTmdb*(key, name: string; series: bool): Info {.gcsafe.} =
  ## A film or a series looked up by its name at The Movie Database (themoviedb.org), with the
  ## user's own key: the first match's plot, people, rating, pictures and trailer.
  let (title, year) = cleanTitle(name)
  if key.strip.len == 0 or title.len == 0: return
  let kind = if series: "tv" else: "movie"
  let base = "https://api.themoviedb.org/3/"
  var q = base & "search/" & kind & "?api_key=" & encodeUrl(key.strip) & "&query=" & encodeUrl(title)
  if year.len > 0 and not series: q.add "&year=" & year
  let (found, _) = getJson(q, timeout = 20)
  if found == nil or found{"results"}.len == 0: return
  let id = js(found{"results"}[0]{"id"})
  let (d, _) = getJson(base & kind & "/" & id & "?api_key=" & encodeUrl(key.strip) &
                       "&append_to_response=videos,credits", timeout = 20)
  if d == nil: return
  result.found = true
  result.title = if series: d{"name"}.getStr else: d{"title"}.getStr
  result.plot = d{"overview"}.getStr
  result.released = if series: d{"first_air_date"}.getStr else: d{"release_date"}.getStr
  let mins = if series: (if d{"episode_run_time"}.len > 0: d{"episode_run_time"}[0].getInt else: 0)
             else: d{"runtime"}.getInt
  if mins > 0: result.length = $mins & " min"
  if d{"vote_average"}.getFloat > 0: result.rating = formatFloat(d{"vote_average"}.getFloat, ffDecimal, 1)
  var gs, cs: seq[string]
  for g in d{"genres"}.getElems: gs.add g{"name"}.getStr
  result.genre = gs.join(", ")
  for c in d{"credits"}{"cast"}.getElems:
    if cs.len < 8: cs.add c{"name"}.getStr
  result.people = cs.join(", ")
  for c in d{"credits"}{"crew"}.getElems:
    if c{"job"}.getStr == "Director" and result.director.len == 0: result.director = c{"name"}.getStr
  result.persons = personsOf(d{"credits"}, d{"created_by"})
  if d{"poster_path"}.getStr.len > 0: result.poster = "https://image.tmdb.org/t/p/w342" & d{"poster_path"}.getStr
  if d{"backdrop_path"}.getStr.len > 0: result.backdrop = "https://image.tmdb.org/t/p/w780" & d{"backdrop_path"}.getStr
  for v in d{"videos"}{"results"}.getElems:
    if v{"site"}.getStr == "YouTube" and v{"type"}.getStr == "Trailer":
      result.trailer = ytId(v{"key"}.getStr)
      break

proc loadEpisodes*(s: Source; seriesId: string): Loaded {.gcsafe.} =
  ## A series' episodes, season by season (their `group`).
  let (j, err) = getJson(xtApi(s, "get_series_info") & "&series_id=" & encodeUrl(seriesId))
  if j == nil:
    result.error = err
    return
  result.about = infoOf(j{"info"})
  let eps = j{"episodes"}
  proc take(res: var Loaded; season: string; list: JsonNode) =
    if list == nil or list.kind != JArray: return
    for e in list:
      let num = js(e{"episode_num"})
      var c = chan(id = js(e{"id"}), ext = js(e{"container_extension"}), kind = ckSeries,
                      g = groupId("Season " & season), name = js(e{"title"}),
                      logo = js(e{"info"}{"movie_image"}))
      if c.name.len == 0: c.name = "Episode " & num
      if c.id.len > 0:
        res.channels.add c
        res.epPlot.add js(e{"info"}{"plot"})
        var d = js(e{"info"}{"duration"})
        let secs = try: parseInt(js(e{"info"}{"duration_secs"})) except ValueError: 0
        if secs >= 60: d = $(secs div 60) & " min"
        res.epLen.add d
  if eps != nil and eps.kind == JObject:
    for season, list in eps: take(result, season, list)
  elif eps != nil and eps.kind == JArray:
    for i, list in eps.getElems: take(result, $(i + 1), list)
  if result.channels.len == 0: result.error = "No episodes came."

proc loadEpg*(s: Source; streamId: string): seq[Programme] {.gcsafe.} =
  ## What a live channel shows now and next (an Xtream account's short guide).
  let (j, _) = getJson(xtApi(s, "get_short_epg") & "&stream_id=" & encodeUrl(streamId) & "&limit=4",
                       timeout = 20)
  if j == nil: return
  for e in j{"epg_listings"}.getElems:
    var p: Programme
    p.title = try: decode(js(e{"title"})) except CatchableError: js(e{"title"})
    p.about = try: decode(js(e{"description"})) except CatchableError: ""
    try:
      p.start = parseInt(js(e{"start_timestamp"}))
      p.stop = parseInt(js(e{"stop_timestamp"}))
    except ValueError: discard
    if p.title.len > 0: result.add p

# ---- a Stalker / Ministra portal (a MAC address) ---------------------------------------------------------

proc stbHeaders(root, mac, token: string): seq[(string, string)] =
  result = @[("User-Agent", StbAgent), ("X-User-Agent", "Model: MAG250; Link: WiFi"),
             ("Referer", root & "/c/"),
             ("Cookie", "mac=" & encodeUrl(mac) & "; stb_lang=en; timezone=GMT")]
  if token.len > 0: result.add ("Authorization", "Bearer " & token)

proc portalRoot(url: string): string = cleanBase(url)

proc loadPortal*(s: Source): Loaded {.gcsafe.} =
  ## A portal's live channels: the handshake for a token, the profile, the genres, the channels.
  let root = portalRoot(s.url)
  let mac = s.mac.strip.toUpperAscii
  var last = "The portal did not answer."
  for page in ["/portal.php", "/server/load.php", "/stalker_portal/server/load.php"]:
    let base = root & page
    let (h, err) = getJson(base & "?type=stb&action=handshake&token=&JsHttpRequest=1-xml",
                           stbHeaders(root, mac, ""), 25)
    if h == nil:
      last = err
      continue
    let token = js(h{"js"}{"token"})
    if token.len == 0:
      last = "The portal did not accept this MAC address."
      continue
    let hs = stbHeaders(root, mac, token)
    discard getJson(base & "?type=stb&action=get_profile&hd=1&num_banks=2&stb_type=MAG250&" &
                    "JsHttpRequest=1-xml", hs, 25)
    var genres: seq[(string, string)]
    let (g, _) = getJson(base & "?type=itv&action=get_genres&JsHttpRequest=1-xml", hs, 40)
    if g != nil:
      for it in g{"js"}.getElems: genres.add (js(it{"id"}), js(it{"title"}))
    let (c, e2) = getJson(base & "?type=itv&action=get_all_channels&JsHttpRequest=1-xml", hs, 120)
    if c == nil:
      last = e2
      continue
    var data = c{"js"}{"data"}
    if data == nil: data = c{"js"}
    for it in data.getElems:
      var ch = chan(name = js(it{"name"}), id = js(it{"cmd"}), kind = ckLive)
      let logo = js(it{"logo"})
      if logo.startsWith("http"): ch.logo = logo
      let gid = js(it{"tv_genre_id"})
      for (i, n) in genres:
        if i == gid:
          ch.group = n
          break
      if ch.name.len > 0 and ch.id.len > 0: result.channels.add ch
    if result.channels.len == 0:
      last = "The portal listed no channels for this MAC address."
      continue
    result.token = token
    result.base = base
    return
  result.error = last

proc portalLink*(s: Source; base, token, cmd: string): string {.gcsafe.} =
  ## The address a portal gives for a channel's `cmd` now ("" when it gave none). The token
  ## is asked for again when the kept one is refused.
  let root = portalRoot(s.url)
  let mac = s.mac.strip.toUpperAscii
  var tok = token
  for attempt in 0 .. 1:
    if tok.len > 0:
      let (j, _) = getJson(base & "?type=itv&action=create_link&cmd=" & encodeUrl(cmd) &
                           "&series=&forced_storage=undefined&disable_ad=0&download=0&JsHttpRequest=1-xml",
                           stbHeaders(root, mac, tok), 25)
      let got = js(j{"js"}{"cmd"}).strip
      if got.len > 0:
        let sp = got.rfind(' ')
        return if sp >= 0: got[sp + 1 .. ^1] else: got
    let (h, _) = getJson(base & "?type=stb&action=handshake&token=&JsHttpRequest=1-xml",
                         stbHeaders(root, mac, ""), 25)
    tok = js(h{"js"}{"token"})
    if tok.len == 0: return ""
  # (a `cmd` that is an address already)
  let sp = cmd.rfind(' ')
  let plain = if sp >= 0: cmd[sp + 1 .. ^1] else: cmd
  if plain.startsWith("http") and "localhost" notin plain: plain else: ""

# ---- any playlist ---------------------------------------------------------------------------------------------

proc loadM3u*(url: string; etag = ""; modified = ""): Loaded {.gcsafe.} =
  ## A list fetched -- or, with what its server said of it last time, only asked "changed
  ## since?": an unchanged list costs a few hundred bytes (`same`).
  var hs: seq[(string, string)]
  if etag.len > 0: hs.add ("If-None-Match", etag)
  if modified.len > 0: hs.add ("If-Modified-Since", modified)
  # (2.0, kit 0.99: the list read as it comes -- a line at a time, each channel made at once --,
  # so a list of 50 MB is never held whole; one sent packed is unpacked whole, as before)
  var st: M3uState
  var list: seq[Chan]
  var packed = ""
  var isPacked = false
  var first = true
  var head = ""
  let rd = lineChunks(proc (line: string): bool {.gcsafe.} =
    {.cast(gcsafe).}:
      if head.len == 0: head = line
      m3uLine(st, line, list)
    true)
  let r = httpRequest("GET", url, hs, timeoutSec = 120, onChunk = proc (data: string; total: int64): bool {.gcsafe.} =
    {.cast(gcsafe).}:
      if first:
        first = false
        isPacked = data.len > 2 and data[0] == '\x1f' and data[1] == '\x8b'
      if isPacked:
        packed.add data
        true
      else: rd.chunks(data, total))
  if r.status == 304:
    result.same = true
    result.etag = etag
    result.modified = modified
  elif r.status == 0:
    result.error = if r.error.len > 0: r.error else: "No answer -- is the device online?"
  elif r.status != 200: result.error = "The list's server answered " & $r.status & "."
  else:
    if isPacked:
      var body = packed
      try: body = gunzip(body, 200_000_000)
      except CatchableError: discard
      result.channels = parseM3u(body)
      result.guide = m3uGuide(body)
    else:
      rd.finish()
      result.channels = list
      result.guide = m3uGuide(head)
    result.etag = r.header("etag")
    result.modified = r.header("last-modified")
    if result.channels.len == 0: result.error = "No channels in this list -- is it an M3U link?"

proc loadSource*(s: Source): Loaded {.gcsafe.} =
  case s.kind
  of skM3u: result = loadM3u(s.url.strip, s.etag, s.modified)
  of skXtream: result = loadXtream(s)
  of skPortal: result = loadPortal(s)
  of skFile:
    try:
      let text = readFile(s.url)
      result.channels = parseM3u(text)
      result.guide = m3uGuide(text)
      if result.channels.len == 0: result.error = "No channels in this file."
    except CatchableError: result.error = "The file could not be read."

proc xtreamOfLink*(link: string; s: var Source): bool =
  ## An Xtream account read out of its M3U link (.../get.php?username=..&password=..): its
  ## films and series, its guide and its groups come with the account, not with the link.
  let k = link.find("/get.php?")
  if k < 0: return false
  var u, p = ""
  for part in link[k + 9 .. ^1].split('&'):
    if part.startsWith("username="): u = decodeUrl(part[9 .. ^1])
    elif part.startsWith("password="): p = decodeUrl(part[9 .. ^1])
  if u.len == 0 or p.len == 0: return false
  s.kind = skXtream
  s.url = link[0 ..< k]
  s.user = u
  s.pass = p
  true


# ---- the guide (XMLTV) ---------------------------------------------------------------------------------------

proc xmlTime(s: string): int64 =
  ## "20261202180000 +0300" as Unix seconds (0 when it is not a time).
  if s.len < 12: return 0
  try:
    let dt = dateTime(parseInt(s[0 .. 3]), Month(parseInt(s[4 .. 5])), parseInt(s[6 .. 7]),
                      parseInt(s[8 .. 9]), parseInt(s[10 .. 11]),
                      (if s.len >= 14 and s[12] in Digits: parseInt(s[12 .. 13]) else: 0), zone = utc())
    result = dt.toTime.toUnix
    let z = s.find({'+', '-'}, 12)
    if z > 0 and s.len >= z + 5:
      let off = parseInt(s[z + 1 .. z + 2]) * 3600 + parseInt(s[z + 3 .. z + 4]) * 60
      result += (if s[z] == '+': -off else: off)
  except CatchableError: result = 0

proc unXml(s: string): string =
  s.multiReplace(("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"))

proc parseGuide*(xml: string; want: HashSet[string]; now: int64): Table[string, seq[Programme]] =
  ## The programmes of the channels in `want`, from three hours ago to a day and a half ahead.
  var at = 0
  while true:
    let a = xml.find("<programme", at)
    if a < 0: break
    let headEnd = xml.find('>', a)
    if headEnd < 0: break
    var b = xml.find("</programme>", headEnd)
    if b < 0: b = xml.len
    at = b + 1
    let head = xml[a .. headEnd]
    let ch = attr(head, "channel")
    if ch notin want: continue
    var p = Programme(start: xmlTime(attr(head, "start")), stop: xmlTime(attr(head, "stop")))
    if p.stop < now - 3 * 3600 or p.start > now + 36 * 3600: continue
    let t = xml.find("<title", headEnd)
    if t > 0 and t < b:
      let t1 = xml.find('>', t)
      let t2 = xml.find('<', t1)
      if t1 > 0 and t2 > t1: p.title = unXml(xml[t1 + 1 ..< t2]).strip
    let d = xml.find("<desc", headEnd)
    if d > 0 and d < b:
      let d1 = xml.find('>', d)
      let d2 = xml.find('<', d1)
      if d1 > 0 and d2 > d1 and d2 - d1 < 1200: p.about = unXml(xml[d1 + 1 ..< d2]).strip
    if p.title.len > 0: result.mgetOrPut(ch, @[]).add p

proc loadGuide*(url: string; want: seq[string]): Table[string, seq[Programme]] {.gcsafe.} =
  ## A guide fetched and read. 2.0 (kit 0.99): a plain one is read as it comes -- a programme at
  ## a time, only the wanted channels' kept --, so a guide of tens of megabytes is never held
  ## whole; one sent packed is unpacked whole, as before.
  let wanted = want.toHashSet
  let now = getTime().toUnix
  var got: Table[string, seq[Programme]]
  var packed = ""
  var isPacked = false
  var first = true
  let rd = xmltvChunks(proc (x: XmltvProgramme): bool {.gcsafe.} =
    {.cast(gcsafe).}:
      if x.channel in wanted and x.title.len > 0 and not (x.stop < now - 3 * 3600 or x.start > now + 36 * 3600):
        got.mgetOrPut(x.channel, @[]).add Programme(title: x.title, start: x.start, stop: x.stop,
                                                    about: (if x.desc.len < 1200: x.desc else: ""))
    true)
  let r = httpRequest("GET", url, timeoutSec = 180, onChunk = proc (data: string; total: int64): bool {.gcsafe.} =
    {.cast(gcsafe).}:
      if first:
        first = false
        isPacked = data.len > 2 and data[0] == '\x1f' and data[1] == '\x8b'
      if isPacked:
        packed.add data
        true
      else: rd.chunks(data, total))
  if r.status != 200: return
  if isPacked:
    var body = packed
    try: body = gunzip(body, 300_000_000)
    except CatchableError: return
    return parseGuide(body, wanted, now)
  got

proc loadGuideXt*(s: Source; streamId: string): seq[Programme] {.gcsafe.} =
  ## A live channel's whole guide from an Xtream account, with what the server kept (catch-up).
  let (j, _) = getJson(xtApi(s, "get_simple_data_table") & "&stream_id=" & encodeUrl(streamId), timeout = 30)
  if j == nil: return
  for e in j{"epg_listings"}.getElems:
    var p: Programme
    p.title = try: decode(js(e{"title"})) except CatchableError: js(e{"title"})
    p.startText = js(e{"start"})
    p.archive = js(e{"has_archive"}) == "1"
    try:
      p.start = parseInt(js(e{"start_timestamp"}))
      p.stop = parseInt(js(e{"stop_timestamp"}))
    except ValueError: discard
    if p.title.len > 0: result.add p

proc timeshiftUrl*(s: Source; c: Chan; p: Programme): string =
  ## A programme the server kept, to watch now (an Xtream account's catch-up).
  if p.startText.len < 16: return ""
  let minutes = max(1, int((p.stop - p.start) div 60))
  cleanBase(s.url) & "/timeshift/" & encodeUrl(s.user) & "/" & encodeUrl(s.pass) & "/" & $minutes & "/" &
    p.startText[0 .. 9] & ":" & p.startText[11 .. 12] & "-" & p.startText[14 .. 15] & "/" & c.id & ".ts"

# ---- recording an HLS stream -----------------------------------------------------------------------------------

proc joined(base, rel: string): string =
  if rel.startsWith("http://") or rel.startsWith("https://"): rel
  else: $combine(parseUri(base), parseUri(rel))

proc isHls*(url: string): bool =
  ## An address that is an HLS list (the only kind safe to fetch ahead: a short text, not an
  ## endless stream).
  let low = url.toLowerAscii
  (low.startsWith("http://") or low.startsWith("https://")) and ".m3u8" in low.split('?')[0]

proc pickVariant*(body, url: string; light: bool): string =
  ## Of an HLS list of qualities with the sound in each (no separate sound tracks): the one to
  ## go to straight away -- the best, or with `light` the lightest of at least 360 lines. ""
  ## when there is none to choose.
  if "#EXT-X-STREAM-INF" notin body or "TYPE=AUDIO" in body or "TYPE=SUBTITLES" in body: return ""
  let lines = body.splitLines
  var best = ""
  var bestScore = -1
  for i, l in lines:
    if not l.startsWith("#EXT-X-STREAM-INF"): continue
    proc num(key: string): int =
      let k = l.find(key)
      if k < 0: return 0
      var d = ""
      for ch in l[k + key.len .. ^1]:
        if ch in Digits: d.add ch else: break
      try: parseInt(d) except ValueError: 0
    let rate = num("BANDWIDTH=")
    var lines2 = 0
    let rk = l.find("RESOLUTION=")
    if rk >= 0:
      let x = l.find('x', rk)
      if x > 0:
        var d = ""
        for ch in l[x + 1 .. ^1]:
          if ch in Digits: d.add ch else: break
        lines2 = try: parseInt(d) except ValueError: 0
    # (the best: the highest rate; light: the lowest rate that is still 360 lines or more)
    let score = if not light: rate
                elif lines2 >= 360 or lines2 == 0: 2_000_000_000 - rate
                else: 1_000_000 - (360 - lines2)
    for j in i + 1 ..< lines.len:
      let u = lines[j].strip
      if u.len > 0 and u[0] != '#':
        if score > bestScore:
          bestScore = score
          best = u
        break
  if best.len > 0: result = joined(url, best)

proc probeHls*(url: string; light: bool): Probe {.gcsafe.} =
  ## An HLS address asked for once: `alive` when a list came; and when it is a list of
  ## qualities with the sound in each (no separate sound tracks), the one to go to straight
  ## away next time -- the best, or with `light` the lightest of at least 360 lines.
  let r = httpRequest("GET", url, timeoutSec = 7)
  result.answered = r.status != 0
  if r.status == 0 or r.status >= 400: return
  result.alive = true
  result.variant = pickVariant(r.body, url, light)


# ---- iptv-org's channel database: a channel's country, kinds and site -------------------------------------------

proc loadOrg*(cachePath, id: string): Table[string, OrgInfo] {.gcsafe.} =
  ## What iptv-org's channels (github.com/iptv-org/api) say of the one with this id: the file
  ## is kept a week on the disk and read as it goes by, 39,000 channels not held for one.
  var text = ""
  try:
    if fileExists(cachePath) and getTime() - getLastModificationTime(cachePath) < initDuration(days = 7):
      text = readFile(cachePath)
  except CatchableError: discard
  if text.len == 0:
    let r = httpRequest("GET", "https://iptv-org.github.io/api/channels.json", timeoutSec = 90)
    if r.status == 200:
      text = r.body
      try: writeFile(cachePath, text)
      except CatchableError: discard
    else:
      try: text = readFile(cachePath)        # (an old one is better than none)
      except CatchableError: discard
  if text.len == 0: return
  var res: Table[string, OrgInfo]
  discard eachObject(text, ["id", "country", "categories", "website", "network"],
    proc (v: openArray[string]) {.gcsafe.} =
      if v[0] == id:
        res[id] = OrgInfo(country: v[1], categories: v[2], website: v[3], network: v[4]))
  result = res

# ---- a TV on the network (DLNA / UPnP) ------------------------------------------------------------------------

proc between(s, a, b: string; start = 0): string =
  let i = s.find(a, start)
  if i < 0: return ""
  let j = s.find(b, i + a.len)
  if j < 0: "" else: s[i + a.len ..< j]

proc dlnaFind*(): seq[Renderer] {.gcsafe.} =
  ## The players on the network that take a stream: asked for over SSDP, three seconds given
  ## to answer, each one's description read for its name and where to send commands.
  var locations: seq[string]
  try:
    let sock = newSocket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
    defer: sock.close()
    let ask = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 2\r\n" &
              "ST: urn:schemas-upnp-org:service:AVTransport:1\r\n\r\n"
    for n in 0 .. 1: sock.sendTo("239.255.255.250", Port(1900), ask)
    let t0 = epochTime()
    while epochTime() - t0 < 3.0:
      var fds = @[sock.getFd]
      if selectRead(fds, 400) <= 0: continue
      var data = ""
      var host = ""
      var port: Port
      if sock.recvFrom(data, 2048, host, port) <= 0: continue
      for l in data.splitLines:
        if l.toLowerAscii.startsWith("location:"):
          let loc = l[9 .. ^1].strip
          if loc notin locations: locations.add loc
  except CatchableError: discard
  for loc in locations:
    let r = httpRequest("GET", loc, timeoutSec = 6)
    if r.status != 200: continue
    let k = r.body.find("AVTransport")
    if k < 0: continue
    var ctl = between(r.body, "<controlURL>", "</controlURL>", k)
    if ctl.len == 0: continue
    var base = between(r.body, "<URLBase>", "</URLBase>").strip
    if base.len == 0: base = loc
    if not ctl.startsWith("http"): ctl = $combine(parseUri(base), parseUri(ctl))
    var name = between(r.body, "<friendlyName>", "</friendlyName>")
    if name.len == 0: name = parseUri(loc).hostname
    result.add Renderer(name: unXml(name), control: ctl)

proc dlnaPlay*(r: Renderer; url, title: string): string {.gcsafe.} =
  ## A stream sent to a player on the network and started. "" when it took it, else why not.
  proc soap(action, inner: string): HttpResponse =
    let body = "<?xml version=\"1.0\" encoding=\"utf-8\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" " &
               "s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body><u:" & action &
               " xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\"><InstanceID>0</InstanceID>" & inner &
               "</u:" & action & "></s:Body></s:Envelope>"
    httpRequest("POST", r.control, [("Content-Type", "text/xml; charset=\"utf-8\""),
                ("SOAPAction", "\"urn:schemas-upnp-org:service:AVTransport:1#" & action & "\"")], body, 10)
  proc esc(s: string): string = s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"))
  let meta = "<DIDL-Lite xmlns=\"urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" " &
             "xmlns:upnp=\"urn:schemas-upnp-org:metadata-1-0/upnp/\"><item id=\"0\" parentID=\"-1\" restricted=\"1\"><dc:title>" &
             esc(title) & "</dc:title><upnp:class>object.item.videoItem</upnp:class><res protocolInfo=\"http-get:*:video/*:*\">" &
             esc(url) & "</res></item></DIDL-Lite>"
  let a = soap("SetAVTransportURI", "<CurrentURI>" & esc(url) & "</CurrentURI><CurrentURIMetaData>" & esc(meta) &
               "</CurrentURIMetaData>")
  if a.status != 200: return "The TV did not take the stream (" & (if a.status == 0: "no answer" else: $a.status) & ")."
  let b = soap("Play", "<Speed>1</Speed>")
  if b.status != 200: "The TV took the stream but did not start it (" & $b.status & ")." else: ""


# ---- an M3U list's catch-up ------------------------------------------------------------------------------------

proc catchUrl*(c: Chan; start, stop, now: int64): string =
  ## A programme a channel's server kept, to watch now: the address made as the list says its
  ## catch-up works (catchup="shift", "append", "default", "flussonic"). "" when it says nothing
  ## this app reads.
  if c.cu.len == 0 or c.url.len == 0: return ""
  let dur = max(60'i64, stop - start)
  proc filled(pattern: string): string =
    pattern.multiReplace(("${start}", $start), ("{utc}", $start), ("${timestamp}", $start), ("{start}", $start),
                         ("${end}", $stop), ("{utcend}", $stop), ("{end}", $stop),
                         ("{lutc}", $now), ("${now}", $now), ("{now}", $now),
                         ("${duration}", $dur), ("{duration}", $dur), ("${offset}", $(now - start)),
                         ("{offset}", $(now - start)))
  case c.cu
  of "shift", "timeshift":
    c.url & (if '?' in c.url: "&" else: "?") & "utc=" & $start & "&lutc=" & $now
  of "append":
    if c.cus.len > 0: c.url & filled(c.cus) else: ""
  of "default":
    if c.cus.len > 0: filled(c.cus) else: ""
  of "flussonic", "fs", "flussonic-hls", "flussonic-ts":
    if c.cus.len > 0: return filled(c.cus)
    let q = c.url.find('?')
    let path = if q >= 0: c.url[0 ..< q] else: c.url
    let query = if q >= 0: c.url[q .. ^1] else: ""
    let k = path.rfind('/')
    if k < 0: return ""
    let file = path[k + 1 .. ^1]
    let dot = file.rfind('.')
    let (stem, ext) = if dot > 0: (file[0 ..< dot], file[dot .. ^1]) else: (file, ".m3u8")
    if stem in ["index", "mono", "playlist"]: path[0 .. k] & "archive-" & $start & "-" & $dur & ext & query
    else: path[0 .. k] & stem & "-" & $start & "-" & $dur & ext & query
  else: ""

proc loadOmdb*(key, title: string; series: bool): string {.gcsafe.} =
  ## A film's or a series' ratings as OMDb has them (the user's own key): IMDb's out of ten,
  ## Rotten Tomatoes' percent -- "IMDb 7.4  ·  Rotten Tomatoes 91%". "" when it has none.
  var name = title.strip
  var year = ""
  if name.len > 7 and name[^1] == ')' and name[^6] == '(' and name[^5 .. ^2].allCharsInSet(Digits):
    year = name[^5 .. ^2]
    name = name[0 ..< name.len - 6].strip
  let (j, _) = getJson("https://www.omdbapi.com/?apikey=" & encodeUrl(key.strip) & "&t=" & encodeUrl(name) &
                       "&type=" & (if series: "series" else: "movie") & (if year.len > 0: "&y=" & year else: ""),
                       timeout = 15)
  if j == nil or j{"Response"}.getStr != "True": return ""
  var parts: seq[string]
  let imdb = j{"imdbRating"}.getStr
  if imdb.len > 0 and imdb != "N/A": parts.add "IMDb " & imdb
  for r in j{"Ratings"}.getElems:
    if r{"Source"}.getStr == "Rotten Tomatoes": parts.add "Rotten Tomatoes " & r{"Value"}.getStr
  parts.join("  \xC2\xB7  ")

proc fuzzyWord*(name, word: string): bool =
  ## A word of `name` is `word` (small letters) but for one letter -- two in a long word --
  ## changed, missing or added: what a slip of the finger types. Nothing is copied.
  let allow = if word.len >= 8: 2 elif word.len >= 4: 1 else: 0
  if allow == 0: return false
  var a = 0
  while a < name.len:
    while a < name.len and not (name[a].isAlphaNumeric or ord(name[a]) >= 128): inc a
    var b = a
    while b < name.len and (name[b].isAlphaNumeric or ord(name[b]) >= 128): inc b
    let n = b - a
    if n > 0 and abs(n - word.len) <= allow and n <= 40 and word.len <= 40:
      # (the distance between the two words, a row at a time, given up once it is past `allow`)
      var prev, cur: array[42, int]
      for j in 0 .. word.len: prev[j] = j
      var ok = true
      for i in 1 .. n:
        cur[0] = i
        var least = cur[0]
        let ch = toLowerAscii(name[a + i - 1])
        for j in 1 .. word.len:
          cur[j] = min(min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + (if ch == word[j - 1]: 0 else: 1))
          least = min(least, cur[j])
        if least > allow:
          ok = false
          break
        prev = cur
      if ok and prev[word.len] <= allow: return true
    a = max(b, a + 1)
  false

proc loadTrending*(key: string): seq[string] {.gcsafe.} =
  ## What is watched most this week, as The Movie Database lists it (the user's own key): the
  ## films' and series' names, the first the most watched. Empty when it did not answer.
  let (j, _) = getJson("https://api.themoviedb.org/3/trending/all/week?api_key=" & encodeUrl(key.strip), timeout = 20)
  if j == nil: return
  for it in j{"results"}.getElems:
    var name = it{"title"}.getStr
    if name.len == 0: name = it{"name"}.getStr
    if name.len >= 2: result.add name

proc loadOthers*(files: seq[tuple[id, path: string]]): seq[Chan] {.gcsafe.} =
  ## The channels kept of other playlists, each with its playlist (the search over all of them).
  for (id, path) in files:
    try:
      for c in fromLines(readFile(path)):
        var mine = c
        mine.src = id
        result.add mine
    except CatchableError: discard
