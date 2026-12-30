## The user's own data, each part once they allow it: their contacts, their calendar's events,
## their photos. Every part the same way: `canX()` says it can be read here, `xAllowed()` whether
## the user allowed it (`paYes`, `paNo`, `paAsk`), `askX()` asks them (the system's own question,
## once), then the call.
##
## ```nim
## import retroui/personal
## if canContacts():
##   if contactsAllowed() == paAsk: askContacts()
##   for c in contacts(): echo c.name, " ", c.phones
## for e in calendarEvents(now() - 1.days, now() + 7.days): echo e.title
## addCalendarEvent("Lunch with Sami", start, start + 1.hours)   # (the calendar's own page)
## for p in photos(50): image(p.thumb(160))
## ```
##
## | | Android | iOS | macOS | Linux | Windows |
## |---|---|---|---|---|---|
## | `contacts` | ✓ *READ_CONTACTS* | ✓ *asks* | ✓ *asks* | ✓ GNOME's, Thunderbird's | ✓ Windows Contacts, Thunderbird's |
## | `calendarEvents` | ✓ *READ_CALENDAR* | ✓ *asks* | ✓ *asks* | ✓ GNOME's, Thunderbird's | ✓ Thunderbird's |
## | `addCalendarEvent` | ✓ the calendar's page | ✓ *asks* | ✓ *asks* | ✓ the calendar app opens it | ✓ the calendar app opens it |
## | `photos`, `photoPicture` | ✓ *READ_MEDIA_IMAGES* | ✓ *asks* | ✓ *asks* | ✓ the Pictures folder | ✓ the Pictures folder |
##
## On Android `retroapk` adds the permissions by itself when the app calls these; on iOS and macOS
## the bundle says why the app asks (retroios, tools/macapp.sh). On Linux and Windows nothing is
## asked: the contacts and the events are read where the desktop's own apps keep them -- GNOME's
## (Evolution's address book and calendar), Thunderbird's, Windows Contacts' --, and a new event
## is opened in the user's calendar app to be saved (an .ics file).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times]
import uirelays/target
when androidApp: import std/base64, uirelays/services
elif not defined(wasm): import std/algorithm
import core, gfx, jobs
when not defined(wasm): import imaging
when androidApp or defined(ios) or defined(macosx):
  import native

type
  PersonalAllowed* = enum
    ## Whether the user allowed the app to read a part of their data.
    paYes = "yes"        ## allowed
    paNo = "no"          ## asked, and they said no (`openSettings` lets them change it)
    paAsk = "ask"        ## not asked yet: `askX` asks
    paNone = "none"      ## it can't be read here

  Person* = object
    ## A person of the user's contacts.
    name*: string
    phones*, emails*: seq[string]

  CalEvent* = object
    ## An event of the user's calendar.
    title*: string
    start*, finish*: DateTime
    place*: string
    allDay*: bool

  PhotoItem* = object
    ## A photo of the user's library: `photoPicture` reads it.
    id*: string          ## where it is (a content:// address, a photo's identifier, a path)
    taken*: DateTime     ## when it was taken (else the file's time)
    w*, h*: int          ## its size, pixels (0: not known)
    name*: string

const RowSep = '\x01'
const FieldSep = '\x02'

proc fromMs(ms: int64): DateTime = fromUnix(ms div 1000).local

# ---- Apple: the question asked, its answer from the system's thread ----------------------------------

when defined(ios) or defined(macosx):
  type
    BlockDesc = object
      reserved, size: culong
    ReplyBlock = object
      isa: pointer
      flags, reserved: int32
      invoke: pointer
      descriptor: ptr BlockDesc
    CGSize = object
      w, h: float64
  var concreteGlobalBlockP {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]
  var blockDesc = BlockDesc(size: culong(sizeof(ReplyBlock)))
  var answered {.volatile.}: array[3, int]      # (contacts, calendar, photos: 0 none, 1 yes, 2 no)
  proc onContacts(b: ptr ReplyBlock; ok: bool; err: ObjcId) {.cdecl.} = answered[0] = if ok: 1 else: 2
  proc onCalendar(b: ptr ReplyBlock; ok: bool; err: ObjcId) {.cdecl.} = answered[1] = if ok: 1 else: 2
  proc onPhotos(b: ptr ReplyBlock; status: int) {.cdecl.} = answered[2] = if status in [3, 4]: 1 else: 2
  var replyBlocks: array[3, ReplyBlock]
  proc replyBlock(i: int; f: pointer): pointer =
    replyBlocks[i] = ReplyBlock(isa: addr concreteGlobalBlockP, flags: 1'i32 shl 28, invoke: f,
                                descriptor: addr blockDesc)
    addr replyBlocks[i]
  proc nsDate(t: DateTime): ObjcId =
    objcSend(ObjcId, objcClass("NSDate"), "dateWithTimeIntervalSince1970:", float(t.toTime.toUnixFloat))
  proc fromNsDate(d: ObjcId): DateTime =
    if d == nil: return fromUnix(0).local
    fromUnixFloat(objcSend(float, d, "timeIntervalSince1970")).local
  proc nsArray(items: openArray[ObjcId]): ObjcId =
    if items.len == 0: return objcSend(ObjcId, objcClass("NSArray"), "array")
    objcSend(ObjcId, objcClass("NSArray"), "arrayWithObjects:count:", unsafeAddr items[0], culong(items.len))
  proc appleAllowed(status: int; part: int): PersonalAllowed =
    ## (an authorization status: 0 not determined, 1 restricted, 2 denied, 3 authorized,
    ## 4 limited / write only)
    case status
    of 3, 4: paYes
    of 1, 2: paNo
    else: (if answered[part] == 1: paYes elif answered[part] == 2: paNo else: paAsk)

# ---- Linux and Windows: what the desktop's own apps keep -------------------------------------------

const desktopData = not (androidApp or defined(ios) or defined(macosx) or defined(wasm))

when desktopData:
  import std/[tables, sets]
  when defined(windows): import std/sequtils
  import uirelays/services
  import db

  proc cardLines(text: string): seq[string] =
    ## (a vCard's or an iCalendar's lines, a folded one joined: RFC 6350, 5545)
    for raw in text.splitLines:
      if raw.len == 0: continue
      if raw[0] in {' ', '\t'} and result.len > 0: result[^1].add raw[1 .. ^1]
      else: result.add raw

  proc cardProp(line: string): tuple[name, params, value: string] =
    ## (NAME;PARAMS:value -- a quoted parameter may hold a colon; a group's prefix, item1.TEL, left)
    var quoted = false
    for i, c in line:
      if c == '"': quoted = not quoted
      elif c == ':' and not quoted:
        let head = line[0 ..< i]
        let semi = head.find(';')
        var name = (if semi < 0: head else: head[0 ..< semi]).toUpperAscii
        let dot = name.rfind('.')
        if dot >= 0: name = name[dot + 1 .. ^1]
        return (name, (if semi < 0: "" else: head[semi + 1 .. ^1].toUpperAscii), line[i + 1 .. ^1])

  proc unescapeCard(v: string): string =
    var i = 0
    while i < v.len:
      if v[i] == '\\' and i + 1 < v.len:
        result.add(if v[i + 1] in {'n', 'N'}: '\n' else: v[i + 1])
        i += 2
      else:
        result.add v[i]
        inc i

  proc readVCards(text: string; into: var seq[Person]) =
    ## (the people of a vCard text, its FN -- else its N, else its ORG --, TEL and EMAIL)
    var p: Person
    var inCard = false
    var n, org = ""
    for l in cardLines(text):
      let (name, _, value) = cardProp(l)
      case name
      of "BEGIN":
        if value.strip.toUpperAscii == "VCARD":
          inCard = true
          p = Person()
          n = ""
          org = ""
      of "END":
        if inCard and value.strip.toUpperAscii == "VCARD":
          if p.name.len == 0: p.name = n
          if p.name.len == 0: p.name = org
          if p.name.len > 0 or p.phones.len > 0 or p.emails.len > 0: into.add p
          inCard = false
      of "FN": p.name = unescapeCard(value).strip
      of "N":
        let parts = value.split(';')
        n = ((if parts.len > 1: unescapeCard(parts[1]) else: "") & " " & unescapeCard(parts[0])).strip
      of "ORG": org = unescapeCard(value.split(';')[0]).strip
      of "TEL":
        var v = unescapeCard(value).strip
        if v.toLowerAscii.startsWith("tel:"): v = v[4 .. ^1]
        if v.len > 0: p.phones.add v
      of "EMAIL":
        var v = unescapeCard(value).strip
        if v.toLowerAscii.startsWith("mailto:"): v = v[7 .. ^1]
        if v.len > 0: p.emails.add v
      else: discard

  proc copied(path: string): string =
    ## (a database another app may hold open, copied -- its write-ahead log with it -- to be read)
    let dir = getTempDir() / ("retro-personal-" & $getCurrentProcessId())
    createDir(dir)
    result = dir / (path.extractFilename & "." & $(epochTime() * 1000).int64)
    copyFile(path, result)
    if fileExists(path & "-wal"): copyFile(path & "-wal", result & "-wal")

  proc dropCopy(path: string) =
    for f in [path, path & "-wal", path & "-shm", path & "-journal"]:
      try: removeFile(f) except CatchableError: discard

  template withCopy(path: string; db: untyped; body: untyped) =
    ## (`body` with `db` open on a copy of the database at `path`; any failure: nothing)
    if fileExists(path):
      var cp = ""
      try:
        cp = copied(path)
        let db = openDb(cp)
        try: body
        finally: db.close()
      except CatchableError: discard
      finally:
        if cp.len > 0: dropCopy(cp)

  proc dataHome(): string = getEnv("XDG_DATA_HOME", getHomeDir() / ".local" / "share")

  proc thunderbirdProfiles(): seq[string] =
    ## (Thunderbird's profiles: its own, a snap's, a Flatpak's, Windows')
    var roots: seq[string]
    when defined(windows):
      roots.add getEnv("APPDATA") / "Thunderbird" / "Profiles"
    else:
      let h = getHomeDir()
      roots.add [h / ".thunderbird", h / "snap" / "thunderbird" / "common" / ".thunderbird",
                 h / ".var" / "app" / "org.mozilla.Thunderbird" / ".thunderbird"]
    for r in roots:
      if dirExists(r):
        for kind, d in walkDir(r):
          if kind in {pcDir, pcLinkToDir}: result.add d

  proc desktopContacts(): seq[Person] =
    var found: seq[Person]
    # GNOME's address books (Evolution's): their vCards, in the table that has them
    let books = dataHome() / "evolution" / "addressbook"
    if dirExists(books):
      for kind, d in walkDir(books):
        withCopy(d / "contacts.db", db):
          for t in db.all("SELECT name FROM sqlite_master WHERE type = 'table'"):
            let table = t[0].str
            var hasCard = false
            for c in db.all("PRAGMA table_info(\"" & table.replace("\"", "") & "\")"):
              if c[1].str.toLowerAscii == "vcard": hasCard = true
            if hasCard:
              for r in db.rows("SELECT vcard FROM \"" & table.replace("\"", "") & "\""):
                readVCards(r[0].str, found)
    # Thunderbird's address books: a vCard each (102 and later), or its fields
    for prof in thunderbirdProfiles():
      for kind, f in walkDir(prof):
        let name = f.extractFilename
        if not (name.startsWith("abook") and name.endsWith(".sqlite")): continue
        withCopy(f, db):
          var cards = initOrderedTable[string, Table[string, string]]()
          for r in db.rows("SELECT card, name, value FROM properties"):
            cards.mgetOrPut(r[0].str, initTable[string, string]())[r[1].str] = r[2].str
          for card, props in cards:
            if props.hasKey("_vCard"):
              readVCards(props["_vCard"], found)
              continue
            var p = Person(name: props.getOrDefault("DisplayName"))
            if p.name.len == 0:
              p.name = (props.getOrDefault("FirstName") & " " & props.getOrDefault("LastName")).strip
            for k in ["CellularNumber", "HomePhone", "WorkPhone"]:
              if props.getOrDefault(k).len > 0: p.phones.add props[k]
            for k in ["PrimaryEmail", "SecondEmail"]:
              if props.getOrDefault(k).len > 0: p.emails.add props[k]
            if p.name.len > 0 or p.emails.len > 0: found.add p
    when defined(windows):
      # Windows Contacts: a .contact file (XML) or a .vcf each
      let folder = getHomeDir() / "Contacts"
      if dirExists(folder):
        for f in walkDirRec(folder):
          let ext = f.splitFile.ext.toLowerAscii
          try:
            if ext == ".vcf": readVCards(readFile(f), found)
            elif ext == ".contact":
              let x = readFile(f)
              proc each(tag: string): seq[string] =
                var at = 0
                while true:
                  let a = x.find("<c:" & tag & ">", at)
                  if a < 0: break
                  let b = x.find("</c:" & tag & ">", a)
                  if b < 0: break
                  result.add x[a + tag.len + 4 ..< b].strip
                  at = b
              var p = Person()
              let names = each("FormattedName")
              if names.len > 0: p.name = names[0]
              p.emails = each("Address").filterIt("@" in it)
              p.phones = each("Number")
              if p.name.len > 0 or p.emails.len > 0: found.add p
          except CatchableError: discard
    # (one person once, though two apps keep them)
    var seen: HashSet[string]
    for p in found:
      let key = p.name.toLowerAscii & "\x01" & (if p.emails.len > 0: p.emails[0].toLowerAscii
                                                   elif p.phones.len > 0: p.phones[0] else: "")
      if key notin seen:
        seen.incl key
        result.add p

  proc icalTime(value, params: string; allDay: var bool): DateTime =
    ## (20261129T103000Z: UTC; 20261129T103000: the local time -- a TZID's too, taken as here --;
    ## 20261129: a whole day)
    let v = value.strip
    if v.len == 8 or ("VALUE=DATE" in params and "DATE-TIME" notin params):
      allDay = true
      return parse(v[0 ..< min(8, v.len)], "yyyyMMdd", local())
    allDay = false
    if v.endsWith("Z"): return parse(v[0 ..< 15], "yyyyMMdd'T'HHmmss", utc()).local
    parse(v[0 ..< min(15, v.len)], "yyyyMMdd'T'HHmmss", local())

  proc icalDuration(v: string): Duration =
    var num = 0
    var inTime = false
    for c in v:
      case c
      of '0' .. '9':
        if num < 10_000_000: num = num * 10 + (ord(c) - ord('0'))
      of 'T': inTime = true
      of 'W': (result = result + initDuration(weeks = num); num = 0)
      of 'D': (result = result + initDuration(days = num); num = 0)
      of 'H': (result = result + initDuration(hours = num); num = 0)
      of 'M':
        if inTime: result = result + initDuration(minutes = num)
        num = 0
      of 'S': (result = result + initDuration(seconds = num); num = 0)
      else: discard

  proc addOccurrences(e: CalEvent; rule: string; fromTime, toTime: DateTime; into: var seq[CalEvent]) =
    ## (the event, and as its rule repeats it -- FREQ DAILY, WEEKLY (BYDAY), MONTHLY, YEARLY;
    ## INTERVAL, COUNT, UNTIL --, each time it meets fromTime .. toTime)
    let length = e.finish - e.start
    template meets(s: DateTime): bool = s < toTime and s + length > fromTime or s == fromTime
    if rule.len == 0:
      if meets(e.start): into.add e
      return
    var freq = ""
    var interval = 1
    var count = -1
    var until = toTime
    var byDay: seq[WeekDay]
    for part in rule.split(';'):
      let kv = part.split('=', 1)
      if kv.len < 2: continue
      case kv[0].toUpperAscii
      of "FREQ": freq = kv[1].toUpperAscii
      of "INTERVAL": interval = max(1, (try: parseInt(kv[1]) except ValueError: 1))
      of "COUNT": count = (try: parseInt(kv[1]) except ValueError: -1)
      of "UNTIL":
        var ad = false
        try: until = min(toTime, icalTime(kv[1], "", ad) + (if ad: initDuration(days = 1) else: DurationZero))
        except CatchableError: discard
      of "BYDAY":
        for d in kv[1].split(','):
          let code = d.strip.toUpperAscii
          let k = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"].find(code[max(0, code.len - 2) .. ^1])
          if k >= 0: byDay.add WeekDay(k)
      else: discard
    if freq notin ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"]:
      if meets(e.start): into.add e
      return
    proc step(k: int): DateTime =
      case freq
      of "DAILY": e.start + initTimeInterval(days = k * interval)
      of "WEEKLY": e.start + initTimeInterval(weeks = k * interval)
      of "MONTHLY": e.start + initTimeInterval(months = k * interval)
      else: e.start + initTimeInterval(years = k * interval)
    # (without a count, the periods before fromTime skipped, not walked)
    var k = 0
    if count < 0 and fromTime > e.start:
      let days = (fromTime - e.start).inDays
      k = max(0, case freq
                 of "DAILY": int(days) div interval - 1
                 of "WEEKLY": int(days) div (7 * interval) - 1
                 of "MONTHLY": int(days) div (28 * interval) - 2
                 else: int(days) div (366 * interval) - 1)
    var n = 0
    for guard in 0 ..< 5000:
      let t = step(k)
      var starts: seq[DateTime]
      if freq == "WEEKLY" and byDay.len > 0:
        let monday = t - initTimeInterval(days = ord(t.weekday))
        for d in byDay: starts.add monday + initTimeInterval(days = ord(d))
        starts.sort(cmp)
      else: starts = @[t]
      for s in starts:
        if s < e.start: continue
        if s > until or (count >= 0 and n >= count) or s >= toTime: return
        inc n
        if meets(s):
          var o = e
          o.start = s
          o.finish = s + length
          into.add o
      inc k

  proc readICalendar(text: string; fromTime, toTime: DateTime; into: var seq[CalEvent]) =
    var e: CalEvent
    var inEvent = false
    var rule = ""
    var hasEnd = false
    var dur: Duration
    var depth = 0
    for l in cardLines(text):
      let (name, params, value) = cardProp(l)
      case name
      of "BEGIN":
        if value.strip.toUpperAscii == "VEVENT" and not inEvent:
          inEvent = true
          depth = 0
          e = CalEvent()
          rule = ""
          hasEnd = false
          dur = DurationZero
        elif inEvent: inc depth            # (an alarm inside it)
      of "END":
        if inEvent and depth > 0: dec depth
        elif inEvent and value.strip.toUpperAscii == "VEVENT":
          inEvent = false
          if e.title.len > 0 or e.start.year > 1970:
            if not hasEnd:
              e.finish = e.start + (if dur != DurationZero: dur
                                    elif e.allDay: initDuration(days = 1) else: DurationZero)
            addOccurrences(e, rule, fromTime, toTime, into)
      else:
        if not inEvent or depth > 0: continue
        try:
          case name
          of "SUMMARY": e.title = unescapeCard(value).strip
          of "LOCATION": e.place = unescapeCard(value).strip
          of "DTSTART": e.start = icalTime(value, params, e.allDay)
          of "DTEND":
            var ad = false
            e.finish = icalTime(value, params, ad)
            hasEnd = true
          of "DURATION": dur = icalDuration(value)
          of "RRULE": rule = value.strip
          else: discard
        except CatchableError: discard

  proc desktopEvents(fromTime, toTime: DateTime): seq[CalEvent] =
    # GNOME's calendars (Evolution's): a calendar.ics each
    let cals = dataHome() / "evolution" / "calendar"
    if dirExists(cals):
      for kind, d in walkDir(cals):
        let f = d / "calendar.ics"
        if fileExists(f):
          try: readICalendar(readFile(f), fromTime, toTime, result) except CatchableError: discard
    # Thunderbird's own calendars (times in microseconds; "floating": the local time)
    for prof in thunderbirdProfiles():
      withCopy(prof / "calendar-data" / "local.sqlite", db):
        var places = initTable[string, string]()
        for r in db.rows("SELECT item_id, value FROM cal_properties WHERE key = 'LOCATION'"):
          places[r[0].str] = r[1].str
        var rules = initTable[string, string]()
        for r in db.rows("SELECT item_id, icalString FROM cal_recurrence"):
          let s = r[1].str.strip
          if s.toUpperAscii.startsWith("RRULE:"): rules[r[0].str] = s[6 .. ^1]
        for r in db.rows("SELECT id, title, event_start, event_end, event_start_tz FROM cal_events " &
                         "WHERE recurrence_id IS NULL"):
          proc at(us: int64; tz: string): DateTime =
            let u = fromUnix(us div 1_000_000).utc
            if tz == "floating": dateTime(u.year, u.month, u.monthday, u.hour, u.minute, u.second, zone = local())
            else: u.local
          let tz = r[4].str
          var e = CalEvent(title: r[1].str, start: at(r[2].num, tz), finish: at(r[3].num, tz),
                           place: places.getOrDefault(r[0].str))
          e.allDay = tz == "floating" and e.start.hour == 0 and e.start.minute == 0 and
                     (e.finish - e.start).inMinutes mod (24 * 60) == 0
          addOccurrences(e, rules.getOrDefault(r[0].str), fromTime, toTime, result)
    result.sort(proc (a, b: CalEvent): int = cmp(a.start, b.start))

  proc icsEscape(s: string): string =
    s.multiReplace(("\\", "\\\\"), (";", "\\;"), (",", "\\,"), ("\n", "\\n"))

  proc desktopAddEvent(title: string; start, finish: DateTime; place, notes: string): bool =
    ## (the event as an .ics file, opened in the user's calendar app to be saved)
    try:
      let f = getTempDir() / ("event-" & $(epochTime() * 1000).int64 & ".ics")
      let stamp = now().utc.format("yyyyMMdd'T'HHmmss'Z'")
      var s = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//retroui//personal//EN\r\nBEGIN:VEVENT\r\n" &
              "UID:" & stamp & "-" & $getCurrentProcessId() & "@retroui\r\nDTSTAMP:" & stamp & "\r\n" &
              "DTSTART:" & start.utc.format("yyyyMMdd'T'HHmmss'Z'") & "\r\n" &
              "DTEND:" & finish.utc.format("yyyyMMdd'T'HHmmss'Z'") & "\r\n" &
              "SUMMARY:" & icsEscape(title) & "\r\n"
      if place.len > 0: s.add "LOCATION:" & icsEscape(place) & "\r\n"
      if notes.len > 0: s.add "DESCRIPTION:" & icsEscape(notes) & "\r\n"
      s.add "END:VEVENT\r\nEND:VCALENDAR\r\n"
      writeFile(f, s)
      openFile(f)
    except CatchableError: false

# ---- contacts ----------------------------------------------------------------------------------------

proc canContacts*(): bool =
  ## The user's contacts can be read here (once allowed).
  not defined(wasm)

proc contactsAllowed*(): PersonalAllowed =
  ## Whether the user allowed the app to read their contacts.
  when androidApp:
    if not javaAvailable(): return paNone
    parseEnum[PersonalAllowed](javaStatic("org.retro.RetroPersonal", "allowed", jactivity(), "contacts"), paAsk)
  elif defined(ios) or defined(macosx):
    try: appleAllowed(objcSend(int, objcClass("CNContactStore"), "authorizationStatusForEntityType:", 0), 0)
    except CatchableError: paNone
  elif desktopData: paYes
  else: paNone

proc askContacts*() =
  ## Asks the user, with the system's own question, to let the app read their contacts (once:
  ## after a "no" only the system's settings change it -- `openSettings`).
  when androidApp:
    if javaAvailable(): discard javaStatic("org.retro.RetroPersonal", "ask", jactivity(), "contacts")
  elif defined(ios) or defined(macosx):
    try:
      let store = objcSend(ObjcId, objcSend(ObjcId, objcClass("CNContactStore"), "alloc"), "init")
      objcSend(void, store, "requestAccessForEntityType:completionHandler:", 0,
               replyBlock(0, cast[pointer](onContacts)))
    except CatchableError: discard

proc contacts*(most = 2000): seq[Person] =
  ## The user's contacts, by name, `most` of them (empty until allowed: `askContacts`).
  when androidApp:
    if not javaAvailable(): return
    for row in javaStatic("org.retro.RetroPersonal", "contacts", jactivity(), most).split(RowSep):
      let f = row.split(FieldSep)
      if f.len < 3 or f[0].len == 0: continue
      result.add Person(name: f[0], phones: (if f[1].len > 0: f[1].split(';') else: @[]),
                         emails: (if f[2].len > 0: f[2].split(';') else: @[]))
  elif defined(ios) or defined(macosx):
    if contactsAllowed() != paYes: return
    try:
      autoreleasePool:
        let store = objcSend(ObjcId, objcSend(ObjcId, objcClass("CNContactStore"), "alloc"), "init")
        let keys = nsArray([nsString("givenName"), nsString("familyName"), nsString("organizationName"),
                            nsString("phoneNumbers"), nsString("emailAddresses")])
        let pred = objcSend(ObjcId, objcClass("CNContact"), "predicateForContactsInContainerWithIdentifier:",
                            objcSend(ObjcId, store, "defaultContainerIdentifier"))
        let arr = objcSend(ObjcId, store, "unifiedContactsMatchingPredicate:keysToFetch:error:", pred, keys, nil)
        if arr != nil:
          let n = min(most, objcSend(int, arr, "count"))
          for i in 0 ..< n:
            let c = objcSend(ObjcId, arr, "objectAtIndex:", culong(i))
            var k = Person(name: (toNim(objcSend(ObjcId, c, "givenName")) & " " &
                                   toNim(objcSend(ObjcId, c, "familyName"))).strip)
            if k.name.len == 0: k.name = toNim(objcSend(ObjcId, c, "organizationName"))
            let ph = objcSend(ObjcId, c, "phoneNumbers")
            for j in 0 ..< objcSend(int, ph, "count"):
              let v = objcSend(ObjcId, objcSend(ObjcId, ph, "objectAtIndex:", culong(j)), "value")
              k.phones.add toNim(objcSend(ObjcId, v, "stringValue"))
            let em = objcSend(ObjcId, c, "emailAddresses")
            for j in 0 ..< objcSend(int, em, "count"):
              k.emails.add toNim(objcSend(ObjcId, objcSend(ObjcId, em, "objectAtIndex:", culong(j)), "value"))
            result.add k
      result.sort(proc (a, b: Person): int = cmpIgnoreCase(a.name, b.name))
    except CatchableError: discard
  elif desktopData:
    result = desktopContacts()
    result.sort(proc (a, b: Person): int = cmpIgnoreCase(a.name, b.name))
    if result.len > most: result.setLen(most)

# ---- the calendar -----------------------------------------------------------------------------------------

proc canCalendar*(): bool =
  ## The user's calendar can be read here (once allowed).
  not defined(wasm)

when defined(ios) or defined(macosx):
  var eventStore: ObjcId
  proc store(): ObjcId =
    if eventStore == nil:
      eventStore = objcSend(ObjcId, objcSend(ObjcId, objcClass("EKEventStore"), "alloc"), "init")
    eventStore

proc calendarAllowed*(): PersonalAllowed =
  ## Whether the user allowed the app to read (and add to) their calendar.
  when androidApp:
    if not javaAvailable(): return paNone
    parseEnum[PersonalAllowed](javaStatic("org.retro.RetroPersonal", "allowed", jactivity(), "calendar"), paAsk)
  elif defined(ios) or defined(macosx):
    try: appleAllowed(objcSend(int, objcClass("EKEventStore"), "authorizationStatusForEntityType:", 0), 1)
    except CatchableError: paNone
  elif desktopData: paYes
  else: paNone

proc askCalendar*() =
  ## Asks the user to let the app read and add to their calendar.
  when androidApp:
    if javaAvailable(): discard javaStatic("org.retro.RetroPersonal", "ask", jactivity(), "calendar")
  elif defined(ios) or defined(macosx):
    try:
      let s = store()
      # (iOS 17 and macOS 14 ask for "full access"; before, for the events)
      if objcSend(bool, s, "respondsToSelector:", sel("requestFullAccessToEventsWithCompletion:")):
        objcSend(void, s, "requestFullAccessToEventsWithCompletion:", replyBlock(1, cast[pointer](onCalendar)))
      else:
        objcSend(void, s, "requestAccessToEntityType:completion:", 0, replyBlock(1, cast[pointer](onCalendar)))
    except CatchableError: discard

proc calendarEvents*(fromTime, toTime: DateTime): seq[CalEvent] =
  ## The user's events between two times, the first first (empty until allowed).
  when androidApp:
    if not javaAvailable(): return
    let s = javaStatic("org.retro.RetroPersonal", "events", jactivity(),
                       jlong(fromTime.toTime.toUnix * 1000), jlong(toTime.toTime.toUnix * 1000))
    for row in s.split(RowSep):
      let f = row.split(FieldSep)
      if f.len < 5: continue
      result.add CalEvent(title: f[0], start: fromMs(parseBiggestInt(f[1])), finish: fromMs(parseBiggestInt(f[2])),
                          place: f[3], allDay: f[4] == "1")
  elif defined(ios) or defined(macosx):
    if calendarAllowed() != paYes: return
    try:
      autoreleasePool:
        let s = store()
        let pred = objcSend(ObjcId, s, "predicateForEventsWithStartDate:endDate:calendars:",
                            nsDate(fromTime), nsDate(toTime), nil)
        let arr = objcSend(ObjcId, s, "eventsMatchingPredicate:", pred)
        if arr != nil:
          for i in 0 ..< objcSend(int, arr, "count"):
            let e = objcSend(ObjcId, arr, "objectAtIndex:", culong(i))
            result.add CalEvent(title: toNim(objcSend(ObjcId, e, "title")),
                                start: fromNsDate(objcSend(ObjcId, e, "startDate")),
                                finish: fromNsDate(objcSend(ObjcId, e, "endDate")),
                                place: toNim(objcSend(ObjcId, e, "location")),
                                allDay: objcSend(bool, e, "isAllDay"))
    except CatchableError: discard
  elif desktopData:
    desktopEvents(fromTime, toTime)

proc addCalendarEvent*(title: string; start, finish: DateTime; place = ""; notes = ""): bool {.discardable.} =
  ## An event added to the user's calendar. On Android the calendar's own page opens with it
  ## filled in, the user saves it (no permission); on iOS and macOS it is saved (once allowed);
  ## on Linux and Windows the user's calendar app opens it (an .ics file) to be saved.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroPersonal", "addEvent", jactivity(), title,
                                   jlong(start.toTime.toUnix * 1000), jlong(finish.toTime.toUnix * 1000),
                                   place, notes) == "1"
  elif defined(ios) or defined(macosx):
    if calendarAllowed() != paYes: return false
    try:
      autoreleasePool:
        let s = store()
        let e = objcSend(ObjcId, objcClass("EKEvent"), "eventWithEventStore:", s)
        objcSend(void, e, "setTitle:", nsString(title))
        objcSend(void, e, "setStartDate:", nsDate(start))
        objcSend(void, e, "setEndDate:", nsDate(finish))
        if place.len > 0: objcSend(void, e, "setLocation:", nsString(place))
        if notes.len > 0: objcSend(void, e, "setNotes:", nsString(notes))
        objcSend(void, e, "setCalendar:", objcSend(ObjcId, s, "defaultCalendarForNewEvents"))
        result = objcSend(bool, s, "saveEvent:span:error:", e, 0, nil)
    except CatchableError: result = false
  elif desktopData: desktopAddEvent(title, start, finish, place, notes)
  else: false

# ---- photos ---------------------------------------------------------------------------------------------

proc canPhotos*(): bool =
  ## The user's photos can be listed here (a phone's library, a Mac's Photos; elsewhere the
  ## Pictures folder).
  not defined(wasm)

proc photosAllowed*(): PersonalAllowed =
  ## Whether the user allowed the app to see their photos (a desktop's folder: `paYes`).
  when androidApp:
    if not javaAvailable(): return paNone
    parseEnum[PersonalAllowed](javaStatic("org.retro.RetroPersonal", "allowed", jactivity(), "photos"), paAsk)
  elif defined(ios) or defined(macosx):
    try: appleAllowed(objcSend(int, objcClass("PHPhotoLibrary"), "authorizationStatus"), 2)
    except CatchableError: paNone
  elif defined(wasm): paNone
  else: paYes

proc askPhotos*() =
  ## Asks the user to let the app see their photos.
  when androidApp:
    if javaAvailable(): discard javaStatic("org.retro.RetroPersonal", "ask", jactivity(), "photos")
  elif defined(ios) or defined(macosx):
    try: objcSend(void, objcClass("PHPhotoLibrary"), "requestAuthorization:", replyBlock(2, cast[pointer](onPhotos)))
    except CatchableError: discard

proc picturesFolder(): string =
  when defined(windows): getHomeDir() / "Pictures"
  else:
    var d = getEnv("XDG_PICTURES_DIR")
    if d.len == 0:
      try:
        for l in lines(getConfigDir() / "user-dirs.dirs"):
          if l.startsWith("XDG_PICTURES_DIR="):
            d = l[17 .. ^1].strip(chars = {'"'}).replace("$HOME", getHomeDir().strip(leading = false, chars = {'/'}))
      except CatchableError: discard
    if d.len == 0: d = getHomeDir() / "Pictures"
    d

proc photos*(most = 200): seq[PhotoItem] =
  ## The user's photos, the newest first, `most` of them (empty until allowed).
  when androidApp:
    if not javaAvailable(): return
    for row in javaStatic("org.retro.RetroPersonal", "photos", jactivity(), most).split(RowSep):
      let f = row.split(FieldSep)
      if f.len < 5: continue
      result.add PhotoItem(id: f[0], taken: fromMs(parseBiggestInt(f[1])), w: parseInt(f[2]),
                           h: parseInt(f[3]), name: f[4])
  elif defined(ios) or defined(macosx):
    if photosAllowed() != paYes: return
    try:
      autoreleasePool:
        let opts = objcSend(ObjcId, objcSend(ObjcId, objcClass("PHFetchOptions"), "alloc"), "init")
        let sd = objcSend(ObjcId, objcClass("NSSortDescriptor"), "sortDescriptorWithKey:ascending:",
                          nsString("creationDate"), false)
        objcSend(void, opts, "setSortDescriptors:", nsArray([sd]))
        objcSend(void, opts, "setFetchLimit:", culong(most))
        let res = objcSend(ObjcId, objcClass("PHAsset"), "fetchAssetsWithMediaType:options:", 1, opts)
        for i in 0 ..< objcSend(int, res, "count"):
          let a = objcSend(ObjcId, res, "objectAtIndex:", culong(i))
          result.add PhotoItem(id: toNim(objcSend(ObjcId, a, "localIdentifier")),
                               taken: fromNsDate(objcSend(ObjcId, a, "creationDate")),
                               w: objcSend(int, a, "pixelWidth"), h: objcSend(int, a, "pixelHeight"))
        objcSend(void, opts, "release")
    except CatchableError: discard
  elif defined(wasm): discard
  else:
    var found: seq[(Time, string)]
    for f in walkDirRec(picturesFolder()):
      if f.splitFile.ext.toLowerAscii in [".jpg", ".jpeg", ".png", ".webp", ".heic", ".gif", ".bmp"]:
        found.add ((try: getLastModificationTime(f) except CatchableError: fromUnix(0)), f)
    found.sort(proc (a, b: (Time, string)): int = cmp(b[0], a[0]))
    for (t, f) in found[0 ..< min(most, found.len)]:
      result.add PhotoItem(id: f, taken: t.local, name: f.extractFilename)

when defined(ios) or defined(macosx):
  var gotImage {.threadvar.}: ObjcId   # (0.99.31: each thread's -- `photoPictureJob`s at once)
  proc onImage(b: ptr ReplyBlock; img, info: ObjcId) {.cdecl.} =
    if img != nil: gotImage = objcSend(ObjcId, img, "retain")
  when defined(ios):
    proc uiImagePng(img: ObjcId): ObjcId {.importc: "UIImagePNGRepresentation", cdecl.}

proc photoPicture*(p: PhotoItem; side = 512): Bitmap =
  ## The photo `p` as a picture, at most `side` pixels on its long side (a thumbnail: 160; to
  ## show it: the screen's size); nil when it can't be read.
  when androidApp:
    if not javaAvailable(): return nil
    # (0.99.31, from Reel: the system's decoder straight to pixels -- BitmapFactory through the
    # glue, as a document's picture is read -- not a PNG made in Java, sent as base64 and decoded
    # again: a 1280-pixel photo made strings of megabytes)
    var d = systemRelays.decodeImage(p.id, side, side)
    if d.w > 0 and d.h > 0 and d.px.len >= d.w * d.h:
      result = newBitmap(d.w, d.h)
      result.px = move d.px
      result.changed()
      return
    let b64 = javaStatic("org.retro.RetroPersonal", "photo", jactivity(), p.id, side)
    if b64.len == 0: return nil
    try: decodePng(decode(b64)) except CatchableError: nil
  elif defined(ios) or defined(macosx):
    try:
      autoreleasePool:
        let res = objcSend(ObjcId, objcClass("PHAsset"), "fetchAssetsWithLocalIdentifiers:options:",
                           nsArray([nsString(p.id)]), nil)
        if res == nil or objcSend(int, res, "count") == 0: return nil
        let asset = objcSend(ObjcId, res, "firstObject")
        let o = objcSend(ObjcId, objcSend(ObjcId, objcClass("PHImageRequestOptions"), "alloc"), "init")
        objcSend(void, o, "setSynchronous:", true)            # (the answer before the call returns)
        objcSend(void, o, "setNetworkAccessAllowed:", true)
        objcSend(void, o, "setDeliveryMode:", 1)              # (high quality: once)
        gotImage = nil
        var blk = ReplyBlock(isa: addr concreteGlobalBlockP, flags: 1'i32 shl 28,
                             invoke: cast[pointer](onImage), descriptor: addr blockDesc)
        objcSend(void, objcSend(ObjcId, objcClass("PHImageManager"), "defaultManager"),
                 "requestImageForAsset:targetSize:contentMode:options:resultHandler:", asset,
                 CGSize(w: float64(side), h: float64(side)), 1, o, addr blk)
        objcSend(void, o, "release")
        if gotImage == nil: return nil
        var png: ObjcId
        when defined(ios):
          png = uiImagePng(gotImage)
        else:
          let rep = objcSend(ObjcId, objcClass("NSBitmapImageRep"), "imageRepWithData:",
                             objcSend(ObjcId, gotImage, "TIFFRepresentation"))
          if rep != nil:
            png = objcSend(ObjcId, rep, "representationUsingType:properties:", culong(4),
                           objcSend(ObjcId, objcClass("NSDictionary"), "dictionary"))
        objcSend(void, gotImage, "release")
        gotImage = nil
        if png == nil: return nil
        let n = objcSend(int, png, "length")
        var s = newString(n)
        if n > 0: copyMem(addr s[0], objcSend(pointer, png, "bytes"), n)
        result = decodePng(s)
    except CatchableError: result = nil
  elif defined(wasm): nil
  else:
    loadPicture(p.id, side, side)

proc photosJob*(most = 200): Job[seq[PhotoItem]] =
  ## (0.99.31) `photos` on a worker thread, the frame going on meanwhile: its `value` once
  ## `done` -- the system's list takes a while on a phone with thousands.
  ##
  ## .. code-block:: nim
  ##   var list: Job[seq[PhotoItem]]
  ##   if list == nil: list = photosJob(50)
  ##   if list.done:
  ##     for p in list.value: label p.name
  job(proc (): seq[PhotoItem] =
    {.cast(gcsafe).}: photos(most))        # (the system's calls are made from any thread)

proc photoPictureJob*(p: PhotoItem; side = 512): Job[Bitmap] =
  ## (0.99.31) `photoPicture` on a worker thread: its `value` the picture once `done` (nil when it
  ## could not be read). Ask one for each photo shown; the four workers read them in turn.
  job(proc (): Bitmap =
    {.cast(gcsafe).}: photoPicture(p, side))
