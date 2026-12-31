## A file read where it lies (retroui/mapfile, 0.99).

import std/os
import retroui/mapfile

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let dir = getTempDir() / "retro-mapfile"
createDir(dir)
let path = dir / "list.m3u"
writeFile(path, "#EXTM3U\r\n#EXTINF:-1,News\r\nhttp://a/1\n\n#EXTINF:-1,Films\nhttp://a/2")
var m = mapFile(path)
check m.ok and m.len == getFileSize(path), "mapped, its size"
var lines: seq[string]
for s in m.lineSpans: lines.add m.text(s)
check lines == @["#EXTM3U", "#EXTINF:-1,News", "http://a/1", "", "#EXTINF:-1,Films", "http://a/2"],
      "its lines, without their ends: " & $lines
var names: seq[string]
for s in m.lineSpans:
  if m.startsWith(s.a, "#EXTINF"): names.add m.text(m.find(',', s.a) + 1 .. s.b)
check names == @["News", "Films"], "read in place"
proc countIn(a: openArray[char]; c: char): int =
  for x in a:
    if x == c: inc result
check countIn(m.bytes, '\n') == 5 and m.find("Films") > 0 and m[0] == '#', "as an openArray, nothing copied"
m.close()
check not m.ok and m.len == 0, "let go"
writeFile(dir / "empty", "")
var e = mapFile(dir / "empty")
check e.ok and e.len == 0 and countIn(e.bytes, 'x') == 0, "an empty file: ok, nothing in it"
e.close()
let none = mapFile(dir / "missing")
check not none.ok and none.error.len > 0, "no such file: why"
# a file the app brings with it (0.99.59)
let was = getCurrentDir()
createDir(dir / "assets" / "sets")
writeFile(dir / "assets" / "sets" / "one.pack", "12345")
setCurrentDir(dir)
check assetFile("sets/one.pack") == "assets" / "sets/one.pack", "an asset, in the folder the app is written in"
var a = mapAsset("sets/one.pack")
check a.ok and a.text(1 .. 3) == "234", "mapped"
a.close()
a.close()
check not a.ok, "let go, twice harmless"
setCurrentDir(was)
let nothing = mapAsset("sets/none.pack")
check not nothing.ok and nothing.error == "sets/none.pack: no such asset", "none: said"
writeFile(getAppDir() / "retro-mapfile-beside.txt", "x")
check assetFile("retro-mapfile-beside.txt") == getAppDir() / "retro-mapfile-beside.txt", "beside the program"
removeFile(getAppDir() / "retro-mapfile-beside.txt")
removeDir(dir)
echo "mapfile: ", passed, " checks passed"
