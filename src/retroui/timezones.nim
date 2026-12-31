## Time in the world's time zones, by their names ("Asia/Muscat", "America/New_York") -- a clock
## of another city, a meeting's hour where the others are (0.99.9). The system's own zone data is
## read: its folder of zone files on Linux, the BSDs and macOS (/usr/share/zoneinfo), Android's
## one file of them all; Windows 10 (1903) and on its ICU (icu.dll, 0.99.11: the changes from
## 1900 to 2100); a web page asks the browser (0.99.59: from 1970 to thirty years from now); a folder
## of your own besides (`zoneDirs`: tzdata's files shipped with the app, first). Each zone is read
## once and kept.
##
## .. code-block:: nim
##   import std/times, retroui/timezones
##   let muscat = zoneTime("Asia/Muscat")            # a DateTime there now
##   echo muscat.format("HH:mm")
##   echo utcOffsetAt("America/New_York", now().toTime) div 3600   # -5, or -4 in its summer
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, times, strutils, tables, algorithm]

type
  ZoneRule = object
    ## (a POSIX TZ string's: the standard time and its summer time, when each starts)
    std, dst: string
    stdOff, dstOff: int             # seconds east of UTC
    hasDst: bool
    start, stop: tuple[kind: char; m, w, d, at: int]   # ('M' month week day, 'J' or 'n' day)

  Zone = ref object
    trans: seq[int64]               # when each change happens (seconds since 1970, UTC)
    idx: seq[uint8]                 # ... to which of `types`
    types: seq[tuple[off: int; dst: bool; abbr: string]]
    rule: ZoneRule                  # past the last change
    hasRule: bool

var
  zoneDirs*: seq[string] = @[]
    ## Folders of tzdata's zone files to read besides the system's (first): files the app ships
    ## for Windows, or newer than the system's.
  zoneBundles*: seq[string] = @["/apex/com.android.tzdata/etc/tz/tzdata",
                                 "/system/usr/share/zoneinfo/tzdata"]
    ## Files of all the zones in one, as Android keeps them (its own, first): read when no
    ## folder has the zone.
  zones: Table[string, Zone]

proc be32(s: string; at: int): int64 =
  int64(cast[int32]((uint32(s[at].uint8) shl 24) or (uint32(s[at + 1].uint8) shl 16) or
                    (uint32(s[at + 2].uint8) shl 8) or uint32(s[at + 3].uint8)))

proc be64(s: string; at: int): int64 =
  cast[int64]((uint64(cast[uint32](be32(s, at))) shl 32) or uint64(cast[uint32](be32(s, at + 4))))

proc parseHms(s: string; i: var int): int =
  ## ("5", "-3:30", "+02:00:00": seconds)
  var sign = 1
  if i < s.len and s[i] in {'+', '-'}:
    if s[i] == '-': sign = -1
    inc i
  var parts = [0, 0, 0]
  var k = 0
  while k < 3:
    var n = 0
    var any = false
    while i < s.len and s[i] in Digits:
      n = n * 10 + ord(s[i]) - ord('0')
      any = true
      inc i
    if not any: break
    parts[k] = n
    inc k
    if i < s.len and s[i] == ':': inc i else: break
  sign * (parts[0] * 3600 + parts[1] * 60 + parts[2])

proc parseName(s: string; i: var int): string =
  if i < s.len and s[i] == '<':
    inc i
    while i < s.len and s[i] != '>':
      result.add s[i]
      inc i
    inc i
  else:
    while i < s.len and s[i] in Letters:
      result.add s[i]
      inc i

proc parseDate(s: string; i: var int): tuple[kind: char; m, w, d, at: int] =
  result.at = 7200                               # (02:00 when none is said)
  if i < s.len and s[i] == 'M':
    inc i
    result.kind = 'M'
    let p = s[i ..< s.len].split({',', '/'})[0].split('.')
    if p.len == 3:
      try: (result.m, result.w, result.d) = (parseInt(p[0]), parseInt(p[1]), parseInt(p[2]))
      except ValueError: discard
    while i < s.len and s[i] notin {',', '/'}: inc i
  else:
    result.kind = 'n'
    if i < s.len and s[i] == 'J':
      result.kind = 'J'
      inc i
    var n = 0
    while i < s.len and s[i] in Digits:
      n = n * 10 + ord(s[i]) - ord('0')
      inc i
    result.d = n
  if i < s.len and s[i] == '/':
    inc i
    result.at = parseHms(s, i)

proc parseRule(s: string): ZoneRule =
  ## (a POSIX TZ string: "EST5EDT,M3.2.0,M11.1.0", "<+04>-4" -- its offsets west of UTC)
  var i = 0
  result.std = parseName(s, i)
  result.stdOff = -parseHms(s, i)
  if i < s.len and s[i] != ',':
    result.hasDst = true
    result.dst = parseName(s, i)
    result.dstOff = if i < s.len and s[i] notin {','}: -parseHms(s, i) else: result.stdOff + 3600
  if result.hasDst and i < s.len and s[i] == ',':
    inc i
    result.start = parseDate(s, i)
    if i < s.len and s[i] == ',':
      inc i
      result.stop = parseDate(s, i)

proc ruleDay(year: int; r: tuple[kind: char; m, w, d, at: int]): int64 =
  ## (the day a rule says in `year`, as seconds since 1970 at its midnight, local)
  case r.kind
  of 'M':
    let first = dateTime(year, Month(clamp(r.m, 1, 12)), 1, zone = utc())
    var day = 1 + (r.d - ord(first.weekday.int + 1) mod 7 + 7) mod 7   # (Sunday 0)
    day += (r.w - 1) * 7
    let last = getDaysInMonth(Month(clamp(r.m, 1, 12)), year)
    while day > last: day -= 7
    dateTime(year, Month(clamp(r.m, 1, 12)), day, zone = utc()).toTime.toUnix
  of 'J':
    # (1 .. 365, the 29th of February never counted)
    var d = r.d
    if isLeapYear(year) and d >= 60: inc d
    dateTime(year, mJan, 1, zone = utc()).toTime.toUnix + int64(d - 1) * 86400
  else:
    dateTime(year, mJan, 1, zone = utc()).toTime.toUnix + int64(r.d) * 86400

proc ruleAt(r: ZoneRule; t: int64): tuple[off: int; dst: bool; abbr: string] =
  if not r.hasDst: return (r.stdOff, false, r.std)
  let year = t.fromUnix.utc.year
  let a = ruleDay(year, r.start) + r.start.at - r.stdOff      # (in standard time)
  let b = ruleDay(year, r.stop) + r.stop.at - r.dstOff        # (in summer time)
  let inDst = if a < b: t >= a and t < b else: t >= a or t < b   # (the south's summer spans the new year)
  if inDst: (r.dstOff, true, r.dst) else: (r.stdOff, false, r.std)

proc parseTzif(data: string): Zone =
  ## (a TZif file: version 1's table, or version 2's and its rule after it)
  if data.len < 44 or not data.startsWith("TZif"): return nil
  let z = Zone()
  var at = 0
  var wide = false
  if data[4] >= '2':
    # (version 2 and on: the 32-bit table skipped, the 64-bit one read)
    let cnt = [be32(data, 20), be32(data, 24), be32(data, 28), be32(data, 32), be32(data, 36), be32(data, 40)]
    for n in cnt:
      if n < 0 or n > 1 shl 20: return nil             # (0.99.59: a damaged file's: no zone, not a crash)
    at = 44 + int(cnt[3] * 4 + cnt[3] + cnt[4] * 6 + cnt[5] + cnt[2] * 8 + cnt[1] + cnt[0])
    if at + 44 > data.len or not data.continuesWith("TZif", at): return nil
    wide = true
  let isut = int(be32(data, at + 20))
  let isstd = int(be32(data, at + 24))
  let leap = int(be32(data, at + 28))
  let timecnt = int(be32(data, at + 32))
  let typecnt = int(be32(data, at + 36))
  let charcnt = int(be32(data, at + 40))
  for n in [isut, isstd, leap, timecnt, typecnt, charcnt]:
    if n < 0 or n > 1 shl 20: return nil
  var p = at + 44
  let tw = if wide: 8 else: 4
  if p + timecnt * (tw + 1) + typecnt * 6 + charcnt > data.len: return nil
  for k in 0 ..< timecnt:
    z.trans.add(if wide: be64(data, p + k * 8) else: be32(data, p + k * 4))
  p += timecnt * tw
  for k in 0 ..< timecnt: z.idx.add uint8(data[p + k])
  p += timecnt
  let abbrAt = p + typecnt * 6
  for k in 0 ..< typecnt:
    let off = int(be32(data, p + k * 6))
    let dst = data[p + k * 6 + 4] != '\0'
    var ai = abbrAt + int(uint8(data[p + k * 6 + 5]))
    var abbr = ""
    while ai < abbrAt + charcnt and data[ai] != '\0':
      abbr.add data[ai]
      inc ai
    z.types.add (off, dst, abbr)
  p = abbrAt + charcnt + leap * (tw + 4) + isstd + isut
  if wide and p < data.len and data[p] == '\n':
    let e = data.find('\n', p + 1)
    if e > p + 1:
      z.rule = parseRule(data[p + 1 ..< e])
      z.hasRule = true
  z

proc androidZone(name: string): string =
  ## (Android's one file of zones: a header, an index of 52-byte entries -- a name of 40 bytes,
  ## where its data starts and how long --, then the zones' TZif data)
  for path in zoneBundles:
    if not fileExists(path): continue
    var f: File
    if not open(f, path): continue
    defer: f.close()
    var head = newString(24)
    if f.readBuffer(addr head[0], 24) != 24 or not head.startsWith("tzdata"): continue
    let indexAt = be32(head, 12)
    let dataAt = be32(head, 16)
    let n = int((dataAt - indexAt) div 52)
    if n <= 0 or n > 10000: continue
    var index = newString(n * 52)
    f.setFilePos(indexAt)
    if f.readBuffer(addr index[0], index.len) != index.len: continue
    for k in 0 ..< n:
      let e = k * 52
      let nm = index[e ..< e + 40]
      let z = nm.find('\0')
      if (if z < 0: nm else: nm[0 ..< z]) != name: continue
      let len = int(be32(index, e + 44))
      if len <= 0 or len > 1 shl 20: return ""
      var data = newString(len)
      f.setFilePos(dataAt + be32(index, e + 40))
      if f.readBuffer(addr data[0], len) != len: data = ""
      return data

proc androidNames(): seq[string] =
  for path in zoneBundles:
    if not fileExists(path): continue
    try:
      let s = readFile(path)
      if s.len < 24 or not s.startsWith("tzdata"): continue
      let indexAt = int(be32(s, 12))
      let dataAt = int(be32(s, 16))
      var e = indexAt
      while e + 52 <= dataAt and e + 52 <= s.len:
        let nm = s[e ..< e + 40]
        let z = nm.find('\0')
        result.add(if z < 0: nm else: nm[0 ..< z])
        e += 52
      return
    except IOError: discard

proc zoneDirsAll(): seq[string] =
  result = @["/usr/share/zoneinfo", "/usr/lib/zoneinfo", "/usr/share/lib/zoneinfo"]
  if existsEnv("TZDIR"): result.insert getEnv("TZDIR")
  result.add zoneDirs

# ---- Windows 10 (1903) and on: the system's ICU, icu.dll (0.99.11) ----------------------------------

when defined(windows) or defined(retroIcuTest):
  import std/[dynlib, widestrs]
  var
    icuLibs: seq[LibHandle]
    icuTried = false
    icuVer = ""                  # (a Linux's ICU -- the tests' -- names its functions with it)

  proc icuSym(name: string): pointer =
    if not icuTried:
      icuTried = true
      when defined(windows):
        for f in ["icu.dll", "icuin.dll", "icuuc.dll"]:      # (icuin, icuuc: Windows 10 before 1903)
          let l = loadLib(f)
          if l != nil: icuLibs.add l
      else:
        for v in countdown(99, 50):
          let l = loadLib("libicui18n.so." & $v)
          if l != nil:
            icuLibs.add l
            let u = loadLib("libicuuc.so." & $v)
            if u != nil: icuLibs.add u
            icuVer = "_" & $v
            break
    let full = name & icuVer
    for l in icuLibs:
      let p = l.symAddr(cstring(full))
      if p != nil: return p

  template icu(name: static string; T: typedesc): untyped = cast[T](icuSym(name))

  proc icuZone(name: string): Zone =
    ## (the zone's changes from 1900 to 2100 as ICU knows them, as if read from its file; nil when
    ## ICU is not there or knows no such zone)
    let open = icu("ucal_open", proc (id: WideCString; n: int32; loc: cstring; kind: int32;
                                     st: ptr int32): pointer {.cdecl.})
    let close = icu("ucal_close", proc (c: pointer) {.cdecl.})
    let setMs = icu("ucal_setMillis", proc (c: pointer; ms: float64; st: ptr int32) {.cdecl.})
    let get = icu("ucal_get", proc (c: pointer; field: int32; st: ptr int32): int32 {.cdecl.})
    let next = icu("ucal_getTimeZoneTransitionDate", proc (c: pointer; kind: int32; at: ptr float64;
                                                          st: ptr int32): int8 {.cdecl.})
    let named = icu("ucal_getTimeZoneDisplayName", proc (c: pointer; kind: int32; loc: cstring;
                     buf: ptr uint16; n: int32; st: ptr int32): int32 {.cdecl.})
    let canon = icu("ucal_getCanonicalTimeZoneID", proc (id: WideCString; n: int32; buf: ptr uint16;
                     cap: int32; system: ptr int8; st: ptr int32): int32 {.cdecl.})
    if open == nil or close == nil or setMs == nil or get == nil or next == nil or named == nil or
       canon == nil: return nil
    let id = newWideCString(name)
    var st = 0'i32
    var buf: array[128, uint16]
    var system = 0'i8
    discard canon(id, int32(id.len), addr buf[0], 128, addr system, addr st)
    if st > 0 or system == 0: return nil                     # (no such zone)
    let c = open(id, int32(id.len), "en_US", 0, addr st)
    if c == nil or st > 0: return nil
    result = Zone()
    proc kind(c: pointer): tuple[off: int; dst: bool; abbr: string] =
      # (ZONE_OFFSET, DST_OFFSET: milliseconds; its short name, standard or summer)
      var s = 0'i32
      let std = get(c, 15, addr s)
      let dst = get(c, 16, addr s)
      var b: array[64, uint16]
      let n = named(c, if dst != 0: 3 else: 1, "en_US", addr b[0], 63, addr s)
      b[clamp(n, 0, 63)] = 0
      (int(std + dst) div 1000, dst != 0, $cast[WideCString](addr b[0]))
    proc typeAt(z: Zone; k: tuple[off: int; dst: bool; abbr: string]): uint8 =
      let i = z.types.find(k)
      if i >= 0: return uint8(i)
      z.types.add k
      uint8(z.types.high)
    var at = -2208988800'f64 * 1000                         # (1900)
    setMs(c, at, addr st)
    result.trans.add int64(at / 1000)
    result.idx.add result.typeAt(kind(c))
    while result.trans.len < 1200 and result.types.len < 250:
      var t: float64
      if next(c, 0, addr t, addr st) == 0 or st > 0 or t >= 4102444800'f64 * 1000: break   # (2100)
      setMs(c, t, addr st)
      result.trans.add int64(t / 1000)
      result.idx.add result.typeAt(kind(c))
    close(c)

  proc icuNames(): seq[string] =
    ## (the zones ICU knows)
    let zonesOf = icu("ucal_openTimeZones", proc (st: ptr int32): pointer {.cdecl.})
    let next = icu("uenum_unext", proc (e: pointer; n: ptr int32; st: ptr int32): WideCString {.cdecl.})
    let close = icu("uenum_close", proc (e: pointer) {.cdecl.})
    if zonesOf == nil or next == nil or close == nil: return
    var st = 0'i32
    let e = zonesOf(addr st)
    if e == nil: return
    while true:
      var n = 0'i32
      let s = next(e, addr n, addr st)
      if s == nil or st > 0: break
      result.add $s
    close(e)

when defined(wasm):
  import uirelays/services

  proc webZone(name: string): Zone =
    ## (0.99.59: the zone's changes as the browser knows them, from 1970 to thirty years on; nil for none.
    ## "GMT+4", its short name where English has none, as the zone files write it: "+04")
    let said = systemCall("zone", name)
    if said.len == 0 or said == "\0": return nil
    result = Zone()
    for line in said.splitLines:
      let f = line.split(' ')
      if f.len < 4: continue
      try:
        var abbr = f[3].replace("_", " ")
        if abbr.len > 3 and abbr.startsWith("GMT"):
          let p = abbr[4 .. ^1].split(':')
          abbr = $abbr[3] & align(p[0], 2, '0') & (if p.len > 1: p[1] else: "")
        let k = (parseInt(f[1]), f[2] == "1", abbr)
        var i = result.types.find(k)
        if i < 0:
          if result.types.len > 250: break
          i = result.types.len
          result.types.add k
        if f[0] == "-": continue                 # (before the first change: the first type)
        result.trans.add parseBiggestInt(f[0])
        result.idx.add uint8(i)
      except ValueError: discard
    if result.types.len == 0: return nil

proc loadZone(name: string): Zone =
  if name in zones: return zones[name]
  if name.len == 0 or ".." in name or name.startsWith("/"): return nil   # (a name, not a path)
  var data = ""
  for d in zoneDirsAll():
    let p = d / name
    if fileExists(p):
      try:
        data = readFile(p)
        break
      except IOError: discard
  if data.len == 0: data = androidZone(name)
  result = parseTzif(data)
  when defined(windows):
    if result == nil: result = icuZone(name)
  elif defined(wasm):
    if result == nil: result = webZone(name)
  if result != nil: zones[name] = result

proc infoAt(z: Zone; t: int64): tuple[off: int; dst: bool; abbr: string] =
  if z.trans.len == 0 or t < z.trans[0]:
    if z.trans.len == 0 and z.hasRule: return ruleAt(z.rule, t)
    # (before the first change: the first type, as RFC 8536 has it)
    return if z.types.len > 0: z.types[0] else: (0, false, "UTC")
  if t >= z.trans[^1] and z.hasRule: return ruleAt(z.rule, t)
  let k = upperBound(z.trans, t) - 1
  let ti = int(z.idx[k])
  if ti < z.types.len: z.types[ti] else: (0, false, "UTC")

proc zoneKnown*(name: string): bool = loadZone(name) != nil
  ## The zone `name` is there to read ("Europe/Paris"; "Paris" is not one).

proc utcOffsetAt*(name: string; t: Time = getTime()): int =
  ## How far ahead of UTC the clocks in zone `name` are at `t`, in seconds (behind: less than 0) --
  ## its summer time counted; 0 when the zone is not known (`zoneKnown`).
  let z = loadZone(name)
  if z == nil: 0 else: infoAt(z, t.toUnix).off

proc zoneAbbrev*(name: string; t: Time = getTime()): string =
  ## What the zone's time is called at `t`: "GST", "EDT", "+04"; "" when the zone is not known.
  let z = loadZone(name)
  if z == nil: "" else: infoAt(z, t.toUnix).abbr

proc summerTimeAt*(name: string; t: Time = getTime()): bool =
  ## The zone `name` keeps summer time (daylight saving) at `t`.
  let z = loadZone(name)
  z != nil and infoAt(z, t.toUnix).dst

proc zone*(name: string): Timezone =
  ## Zone `name` as std/times' `Timezone` -- `t.inZone(zone("Asia/Tokyo"))`, `dateTime(...,
  ## zone = zone("Europe/Oslo"))`; UTC when it is not known.
  let z = loadZone(name)
  if z == nil: return utc()
  proc fromTime(t: Time): ZonedTime {.closure.} =
    let i = infoAt(z, t.toUnix)
    ZonedTime(time: t, utcOffset: -i.off, isDst: i.dst)
  proc fromAdj(adj: Time): ZonedTime {.closure.} =
    # (a time on the zone's clocks: the offset it had, tried from the one an hour either side --
    # in the hour the clocks skip, the one before; in the hour they repeat, the first)
    let a = adj.toUnix
    var off = infoAt(z, a).off
    let o2 = infoAt(z, a - off).off
    if o2 != off:
      let o3 = infoAt(z, a - o2).off
      off = if o3 == o2: o2 else: max(off, o2)
    ZonedTime(time: fromUnix(a - off), utcOffset: -off, isDst: infoAt(z, a - off).dst)
  newTimezone(name, fromTime, fromAdj)

proc zoneTime*(name: string; t: Time = getTime()): DateTime =
  ## The date and time in zone `name` at `t` (now): `zoneTime("Asia/Muscat").format("HH:mm")`.
  t.inZone(zone(name))

proc zoneNames*(): seq[string] =
  ## The zones there are to read, sorted ("Africa/Abidjan" ... "Pacific/Wallis"): the system's
  ## folder's or Android's -- the old names ("US/Eastern") and the bare ones ("EST5EDT") left out.
  for d in zoneDirsAll():
    if not dirExists(d): continue
    for f in walkDirRec(d, relative = true):
      let p = f.replace('\\', '/')
      if '/' notin p or p.startsWith("posix/") or p.startsWith("right/") or p.startsWith("Etc/") or
         p.startsWith("US/") or p.startsWith("SystemV/") or '.' in p: continue
      result.add p
    if result.len > 0: break
  if result.len == 0:
    for n in androidNames():
      if '/' in n and not n.startsWith("Etc/") and not n.startsWith("US/"): result.add n
  when defined(windows):
    if result.len == 0:
      for n in icuNames():
        if '/' in n and not n.startsWith("Etc/") and not n.startsWith("US/") and
           not n.startsWith("SystemV/"): result.add n
  elif defined(wasm):
    if result.len == 0:
      for n in systemCall("zones", "").splitLines:
        if '/' in n and not n.startsWith("Etc/"): result.add n
  result.sort()
