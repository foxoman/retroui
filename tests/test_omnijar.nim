## 0.99.57, from Qaws: the lines `retroapk` puts into GeckoView's own script (`retroui/omnijar`), so a closed page is let
## go of -- in a small jar in Mozilla's order (its directory first) made here.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import retroui/[codec, omnijar]

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc le(n: int; v: int64): string =
  for i in 0 ..< n: result.add char((v shr (8 * i)) and 255)

proc text(b: Bytes): string =
  for x in b: result.add char(x)

proc jar(files: openArray[(string, string)]): string =
  ## A jar in Mozilla's order: where the directory's end would point, the directory, its end, the files, its end again.
  var dirLen = 0
  for f in files: dirLen += 46 + f[0].len
  var at = 4 + dirLen + 22
  var dir, body = ""
  for i, f in files:
    let packed = i mod 2 == 0                      # (every other one as it is)
    let raw = toBytes(f[1])
    let data = if packed: text(deflate(raw)) else: f[1]
    let kind = if packed: 8 else: 0
    let crc = int64(crc32(raw))
    dir.add le(4, 0x02014B50) & le(2, 20) & le(2, 20) & le(2, 0) & le(2, kind) & le(4, 0x1234) & le(4, crc) &
            le(4, data.len) & le(4, f[1].len) & le(2, f[0].len) & le(2, 0) & le(2, 0) & le(2, 0) & le(2, 0) & le(4, 0) &
            le(4, at + body.len) & f[0]
    body.add le(4, 0x04034B50) & le(2, 20) & le(2, 0) & le(2, kind) & le(4, 0x1234) & le(4, crc) & le(4, data.len) &
             le(4, f[1].len) & le(2, f[0].len) & le(2, 0) & f[0] & data
  let fin = le(4, 0x06054B50) & le(2, 0) & le(2, 0) & le(2, files.len) & le(2, files.len) & le(4, dir.len) & le(4, 4) &
            le(2, 0)
  le(4, dir.len) & dir & fin & body & fin

const
  Script = "window.addEventListener(\"unload\", () => {\n      this.forEach(module => {\n        module.enabled = false;\n      });\n" &
           "      this._modules.clear();\n    });\n  }\n"
  Other = "every other file ".repeat(50)

let j = jar({"a.txt": Other, "b.txt": "as it is", OmniScript: Script, "z.txt": "the last"})
check jarFile(j, "a.txt") == Other and jarFile(j, "b.txt") == "as it is" and jarFile(j, OmniScript) == Script,
  "a jar's files read, packed and not"
check jarFile(j, "none") == "", "one it has not: nothing"

let m = mendedOmni(j)
let s = jarFile(m, OmniScript)
check m != j and "WindowEventDispatcher.unregisterListener(this" in s and "module.impl?.unregisterListener?.()" in s,
  "the window's script takes its listeners back"
check s.find("unregisterListener") < s.find("this._modules.clear()") and s.replace("\n", "").len > Script.len and
      s.startsWith(Script[0 ..< Script.find("      this._modules")]) and s.endsWith("  }\n"),
  "... before its modules are forgotten, the rest of it as it was"
check jarFile(m, "a.txt") == Other and jarFile(m, "b.txt") == "as it is" and jarFile(m, "z.txt") == "the last",
  "the other files whole"
check m[0 ..< 4] == j[0 ..< 4] and m.find("PK\x01\x02") == 4 and m.rfind("PK\x05\x06") == m.len - 22,
  "the directory where the engine looks for it"
check mendedOmni(m) == m, "mended once"

let own = jar({"a.txt": Other, OmniScript: Script.replace("      this._modules",
  "      WindowEventDispatcher.unregisterListener(this, []);\n      this._modules")})
check mendedOmni(own) == own, "an engine that takes them back itself: as it is"
let far = jar({"a.txt": Other, OmniScript: "another script\n"})
check mendedOmni(far) == far, "a script that reads otherwise: as it is"
let none = jar({"a.txt": Other})
check mendedOmni(none) == none, "a jar without it: as it is"
var bad = 0
for cut in countup(0, j.len, 7):
  let part = j[0 ..< cut]
  if mendedOmni(part) != part: inc bad
for i in countup(4, 200, 3):
  var x = j
  x[i] = char(ord(x[i]) xor 0xA5)
  discard mendedOmni(x)
check bad == 0, "cut short or damaged: as it is"
echo passed, " passed"
