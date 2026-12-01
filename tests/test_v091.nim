## What 0.91 fixes: every reader of what comes from outside the program refuses a damaged file
## with an error the program catches -- never a crash, never memory kept -- as libFuzzer found
## them (tests/fuzz/libfuzz.sh). What it found is kept in tests/data/fuzz and read here again,
## each through its reader; and fonts and documents cut short at every eighth of their length.

import std/[os, strutils, algorithm, monotimes, times]
import retroui/[ttf, photo, psd, photofiles]
import fuzz/targets

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc through(target, s: string): string =
  ## "" when the reader read it or refused it as it should; the Defect's name when it crashed
  try:
    fuzzOne(target, s)
  except CatchableError:
    discard
  except Defect as e:
    result = $e.name & ": " & e.msg

block:
  var files: seq[string]
  for f in walkFiles(currentSourcePath.parentDir / "data/fuzz/*.bin"): files.add f
  files.sort
  check files.len >= 18, "what the fuzzer found is kept (" & $files.len & " files)"
  # (two of them took seconds: a brush of 557 MB from 180 bytes, an ICC profile of 268 million
  # bytes in a 90-byte JPEG XL file -- each now refused at once)
  let limit = when defined(retroSanitized): 15.0 else: 2.0
  for f in files:
    let name = f.extractFilename
    let target = name[0 ..< name.rfind('-')]
    check target in fuzzTargets, name & ": its reader is a fuzz target"
    let t0 = getMonoTime()
    let crash = through(target, readFile(f))
    let took = (getMonoTime() - t0).inMilliseconds.float / 1000
    check crash == "", name & " read or refused, not a crash " & crash
    check took < limit, name & " in " & $took & " s"

block:
  # (a font cut short: one its drawing needs refused, one only its extras missing read without them)
  for name in ["NotoSansArabic-Subset.ttf", "EBGaramond-Subset.ttf", "ColorTest.ttf"]:
    let whole = readFile(currentSourcePath.parentDir / "data/fonts" / name)
    var refused, read = 0
    for i in 1 .. 7:
      let part = whole[0 ..< whole.len * i div 8]
      check through("font", part) == "", name & " cut to " & $i & "/8 not a crash"
      try:
        discard parseFace(part, loose = true)
        inc read
      except FontError:
        inc refused
    check refused + read == 7, name & ": cut short, " & $refused & " refused and " & $read & " read"

block:
  # (a font whose places point past its tables: each glyph's place in loca set past glyf's end in
  # turn, then its metrics' count past hmtx's -- the glyph drawn empty, never a crash)
  let whole = readFile(currentSourcePath.parentDir / "data/fonts/NotoSansArabic-Subset.ttf")
  let good = parseFace(whole)
  let (loca, locaLen) = good.tableRange("loca")
  let (hhea, _) = good.tableRange("hhea")
  check loca > 0 and locaLen >= 4 and hhea > 0, "a font's loca and hhea found"
  let step = locaLen div (good.numGlyphs + 1)
  var crashes = 0
  for g in 0 ..< min(good.numGlyphs, 12):
    var bad = whole
    for k in 0 ..< step: bad[loca + step * (g + 1) + k] = '\xF0'
    if through("font", bad) != "": inc crashes
  check crashes == 0, "a glyph's place past the end of its table: drawn empty, not a crash"
  var many = whole
  many[hhea + 34] = '\xFF'
  many[hhea + 35] = '\xF0'
  check through("font", many) == "", "more metrics than its table holds: not a crash"
  let f = parseFace(many)
  check f.advance(f.glyphOf(0x627)) > 0, "...and its glyphs still have their advances"

block:
  # (a layered file cut short: refused, whatever part of it is there)
  var d = newDoc(16, 12, 0xFFFFFFFF'u32)
  discard d.addLayer("Over")
  let whole = writePsd(psdOf(d))
  check readPsd(whole).layers.len == 2, "a layered file read whole"
  for i in 1 .. 7:
    check through("psd", whole[0 ..< whole.len * i div 8]) == "",
        "a layered file cut to " & $i & "/8 not a crash"
  for cut in countup(1, whole.len - 1, 7):
    if through("psd", whole[0 ..< cut]) != "":
      check false, "a layered file cut at byte " & $cut & " not a crash"
  check true, "a layered file cut at every seventh byte not a crash"

block:
  # (numbers with their top bit set -- a negative float, a negative long -- read as they are, in a
  # 32-bit program too, now that a place or a size is read apart from them: tests/run32.sh)
  proc be32(v: uint32): string =
    for k in [24, 16, 8, 0]: result.add char((v shr k) and 255)
  let neg = cast[uint64](-1.5)
  var d = be32(1) & "\0\0" & be32(0) & "null" & be32(3)
  d.add be32(0) & "Angl" & "doub" & be32(uint32(neg shr 32)) & be32(uint32(neg and 0xFFFF_FFFF'u64))
  d.add be32(0) & "Lng " & "long" & be32(0xFFFF_FFFE'u32)
  d.add be32(0) & "Big " & "long" & be32(0x8000_0000'u32)
  var at = 0
  let v = readDescriptorAt(d, at)
  check v["Angl"].num == -1.5, "a negative float read (" & $v["Angl"].num & ")"
  check v["Lng "].num == -2.0 and v["Big "].num == -2147483648.0, "negative longs read"

block:
  # (a document's tally: a document copied over another counts once, and none when both are gone)
  let before = docsAlive()
  block:
    let a = newDoc(8, 8)
    let b = newDoc(8, 8, name = "Other")
    check docsAlive() == before + 2, "two documents counted"
    a[] = b[]
    check docsAlive() == before + 2, "one copied over the other: still two"
    a[] = a[]
    check docsAlive() == before + 2, "one copied over itself: still two"
  check docsAlive() == before, "both gone: none counted"

block:
  check through("nosuch", "x") == "", "an unknown target refused"
  var raised = false
  try: fuzzOne("nosuch", "x")
  except ValueError: raised = true
  check raised, "an unknown target is an error the caller sees"

echo "v091 ok (", passed, " checks)"
