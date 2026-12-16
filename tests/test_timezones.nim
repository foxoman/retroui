## Time in the world's zones by their names (0.99.9, retroui/timezones): a zone with no summer
## time, one whose summer time comes and goes -- from its table, and past it by its rule --, one in
## the south, a time on the zone's clocks back to the moment it is, Android's one file of zones
## (made here from the system's), the zones there are. Skipped where the system has no zone files
## (Windows).

import std/[os, times, strutils, sequtils]
import retroui/timezones

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

if not zoneKnown("Asia/Muscat"):
  echo "timezones: skipped (no zone files here)"
  quit 0

proc at(s: string): Time = parse(s, "yyyy-MM-dd HH:mm", utc()).toTime

check utcOffsetAt("Asia/Muscat", at("2026-06-01 12:00")) == 4 * 3600, "Muscat: 4 hours ahead"
check not zoneKnown("Nowhere/Atlantis") and utcOffsetAt("Nowhere/Atlantis") == 0, "a zone that is not: 0"
check not zoneKnown("../../etc/passwd"), "a path is not a zone's name"
check utcOffsetAt("America/New_York", at("2026-01-15 12:00")) == -5 * 3600 and
      utcOffsetAt("America/New_York", at("2026-07-15 12:00")) == -4 * 3600,
      "New York: 5 hours behind in winter, 4 in summer"
check zoneAbbrev("America/New_York", at("2026-07-15 12:00")) == "EDT" and
      summerTimeAt("America/New_York", at("2026-07-15 12:00")), "...called EDT, summer time"
# (2026: summer time from the 8th of March, 07:00 UTC, to the 1st of November, 06:00 UTC)
check utcOffsetAt("America/New_York", at("2026-03-08 06:59")) == -5 * 3600 and
      utcOffsetAt("America/New_York", at("2026-03-08 07:00")) == -4 * 3600, "...from the second Sunday of March"
check utcOffsetAt("America/New_York", at("2026-11-01 05:59")) == -4 * 3600 and
      utcOffsetAt("America/New_York", at("2026-11-01 06:00")) == -5 * 3600, "...to the first of November"
check utcOffsetAt("America/New_York", at("2091-07-01 12:00")) == -4 * 3600 and
      utcOffsetAt("America/New_York", at("2091-12-01 12:00")) == -5 * 3600, "...in 2091 too, past the table: its rule"
check utcOffsetAt("Australia/Sydney", at("2026-01-15 00:00")) == 11 * 3600 and
      utcOffsetAt("Australia/Sydney", at("2026-07-15 00:00")) == 10 * 3600, "Sydney: summer in January"
check zoneTime("Asia/Muscat", at("2026-06-01 22:30")).format("yyyy-MM-dd HH:mm") == "2026-06-02 02:30",
      "Muscat's date and hour as a DateTime"
let ny = dateTime(2026, mJul, 4, 9, 0, 0, zone = zone("America/New_York"))
check ny.toTime == at("2026-07-04 13:00"), "nine in the morning in New York, as a moment"
let names = zoneNames()
check "Asia/Muscat" in names and "Europe/London" in names and not names.anyIt(it.startsWith("posix/")),
      "the zones there are (" & $names.len & ")"

# ---- Android's one file of zones ------------------------------------------------------------------

if not dirExists("/usr/share/zoneinfo"):
  # (0.99.31: Windows has no zone files -- its zones are ICU's, checked above -- to build one of
  # Android's from)
  echo "  (no /usr/share/zoneinfo here: Android's one file of zones not built)"
else:
  # (made as Android makes it: a header, a 52-byte entry a zone, their data one after another)
  let list = ["Test/Bundled", "Asia/Muscat"]
  var datas: seq[string]
  for n in ["America/New_York", "Asia/Muscat"]: datas.add readFile("/usr/share/zoneinfo" / n)
  proc be(n: int): string =
    result = newString(4)
    for k in 0 .. 3: result[k] = char((n shr (24 - 8 * k)) and 255)
  let indexAt = 24
  let dataAt = indexAt + 52 * list.len
  var s = "tzdata2026a\0" & be(indexAt) & be(dataAt) & be(0)
  var off = 0
  for i, n in list:
    s.add n & repeat('\0', 40 - n.len) & be(off) & be(datas[i].len) & be(0)
    off += datas[i].len
  for d in datas: s.add d
  let dir = getTempDir() / "retro-tzdata"
  createDir(dir)
  writeFile(dir / "tzdata", s)
  doAssert s.len > dataAt
  zoneBundles = @[dir / "tzdata"]
  check utcOffsetAt("Test/Bundled", at("2026-07-15 12:00")) == -4 * 3600,
        "a zone read from Android's one file of zones"
  removeDir(dir)

echo "timezones: ", passed, " ok"
