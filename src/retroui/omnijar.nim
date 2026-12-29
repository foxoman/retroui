## An APK with GeckoView in it (0.99.57, from Qaws): the engine's own `omni.ja` as it goes in, one script of it with a few
## lines more. In Firefox 162 a page's window never takes its listeners back as it closes: script and engine then hold
## each other for good, and every page closed leaves some 0.4 MB behind. `retroapk` does it to an --aar's omni.ja; one the
## lines are not found in -- another release, one that mended it -- goes in as it is.
##
## The jar's directory is at its front (Mozilla's order: 4 bytes, the directory, the files, the directory's end again),
## read from a place the engine takes for granted: it stays where it is. The script's new bytes go in after the files, its
## entry in the directory told where. `omni.ja` and the script are Mozilla's, under the MPL 2.0; the lines are below.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/strutils
import codec

const
  OmniScript* = "chrome/geckoview/content/geckoview.js"      ## the window's own script in `omni.ja`
  ScriptEnd = "      this._modules.clear();\n    });\n"
  ScriptMend = """      // Added by Retro Nim UI (src/retroui/omnijar.nim): the window's listeners taken back as it closes.
      try {
        this.forEach(module => module.impl?.unregisterListener?.());
        WindowEventDispatcher.unregisterListener(this,
          ["GeckoView:UpdateModuleState", "GeckoView:UpdateInitData", "GeckoView:UpdateSettings"]);
      } catch (e) {}
"""

proc le(s: string; at, n: int): int =
  if at < 0 or at + n > s.len: raise newException(ValueError, "omni.ja: cut short")
  for i in countdown(n - 1, 0): result = result shl 8 or ord(s[at + i])
  if result < 0: raise newException(ValueError, "omni.ja: a size past 2 GB")     # (32 bits: a damaged one)

proc put(s: var string; at, n: int; v: int64) =
  for i in 0 ..< n: s[at + i] = char((v shr (8 * i)) and 255)

proc jarEntry(jar, name: string): tuple[dir, local, kind, packed, size: int] =
  ## (where `name` is in the directory and in the jar; `dir` < 0: it is not there)
  result.dir = -1
  let e = jar.rfind("PK\x05\x06")
  if e < 0 or e + 22 + jar.le(e + 20, 2) != jar.len: return      # (cut short)
  let count = jar.le(e + 10, 2)
  var p = jar.le(e + 16, 4)
  for _ in 0 ..< count:
    if jar.le(p, 4) != 0x02014B50: return
    let n = jar.le(p + 28, 2)
    if n == name.len and p + 46 + n <= jar.len and jar[p + 46 ..< p + 46 + n] == name:
      return (p, jar.le(p + 42, 4), jar.le(p + 10, 2), jar.le(p + 20, 4), jar.le(p + 24, 4))
    p += 46 + n + jar.le(p + 30, 2) + jar.le(p + 32, 2)

proc jarFile*(jar, name: string): string =
  ## The file `name` of a jar in Mozilla's order; "" when it is not there.
  let x = jarEntry(jar, name)
  if x.dir < 0: return ""
  let at = x.local + 30 + jar.le(x.local + 26, 2) + jar.le(x.local + 28, 2)
  if at + x.packed > jar.len: raise newException(ValueError, "omni.ja: cut short")
  let raw = jar[at ..< at + x.packed]
  if x.kind == 0: return raw
  let b = inflate(raw.toOpenArrayByte(0, raw.high))
  result = newString(b.len)
  if b.len > 0: copyMem(addr result[0], unsafeAddr b[0], b.len)

proc withJarFile*(jar, name, data: string): string =
  ## The jar with `data` as its file `name`, which it has: the new bytes after the others (as they are, not packed), the
  ## directory where it was.
  let x = jarEntry(jar, name)
  if x.dir < 0: return jar
  let e = jar.rfind("PK\x05\x06")
  let crc = int64(crc32(data.toOpenArrayByte(0, data.high)))
  var head = newString(30)
  head.put(0, 4, 0x04034B50)
  head.put(4, 2, 20)
  copyMem(addr head[10], unsafeAddr jar[x.dir + 12], 4)       # (its time and date)
  head.put(14, 4, crc)
  head.put(18, 4, data.len)
  head.put(22, 4, data.len)
  head.put(26, 2, name.len)
  result = jar[0 ..< e] & head & name & data & jar[e .. ^1]
  result.put(x.dir + 10, 2, 0)
  result.put(x.dir + 16, 4, crc)
  result.put(x.dir + 20, 4, data.len)
  result.put(x.dir + 24, 4, data.len)
  result.put(x.dir + 42, 4, e)

proc mendedOmni*(jar: string): string =
  ## The engine's `omni.ja` with the lines its window's script lacks; as it was when they are not to be put in.
  result = jar
  try:
    let s = jarFile(jar, OmniScript)
    if s.count(ScriptEnd) != 1 or "WindowEventDispatcher.unregisterListener(this" in s: return
    result = jar.withJarFile(OmniScript, s.replace(ScriptEnd, ScriptMend & ScriptEnd))
  except CatchableError: discard
