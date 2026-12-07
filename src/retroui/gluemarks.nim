## The marks a Retro package leaves in an app's C (`retroGlue` in `retroui/glue`), read back by
## the builders: `retroapk` puts a package's Android folder in the APK (its classes.dex, its
## manifest.txt, as `--java` does), `retroweb` its web folder's scripts in the page. Only the
## packages an app imports leave one (Nim writes C for what the program has).

import std/[os, strutils, algorithm, json, sets, tables]

const glueMark* = "RETRO_GLUE "
  ## (in the C: /* RETRO_GLUE <kind> <folder> */)

proc glueMarkOf*(kind, dir: string): string =
  ## (the comment `retroGlue` puts in the C for the folder `dir` of `kind`)
  "/* " & glueMark & kind & " " & dir & " */"

proc glueDirs*(caches: openArray[string]; kind: string): seq[string] =
  ## The folders of `kind` ("android", "web") that the packages an app imports gave, from its
  ## C files in the Nim caches `caches`: each once, in the order found.
  for c in caches:
    if not dirExists(c): continue
    # (the C files of this program alone: Nim's own list of its objects in the cache's .json. A cache keeps
    # the C of a module an earlier build imported -- under another -d: flag, say --, and its mark
    # put that package's Java in an APK that does not use it)
    var used: HashSet[string]
    for k, f in walkDir(c):
      if k == pcFile and f.endsWith(".json"):
        try:
          # ("link": every object of the program -- "compile" lists only what this run compiled)
          for e in parseFile(f){"link"}.getElems:
            var name = e.getStr.extractFilename
            if name.endsWith(".o"): name.setLen(name.len - 2)
            elif name.endsWith(".obj"): name.setLen(name.len - 4)
            if not name.endsWith(".c"): name.add ".c"
            used.incl name
        except CatchableError: discard
    var files: seq[string]
    for k, f in walkDir(c):
      if k == pcFile and f.endsWith(".c") and (used.len == 0 or f.extractFilename in used): files.add f
    files.sort()                      # (the same order on every system)
    for f in files:
      let text = try: readFile(f) except IOError: ""
      var at = text.find("/* " & glueMark)
      while at >= 0:
        let close = text.find(" */", at)
        if close < 0: break
        let parts = text[at + 3 + glueMark.len ..< close].split(' ', 1)
        if parts.len == 2 and parts[0] == kind and parts[1] notin result and dirExists(parts[1]):
          result.add parts[1]
        at = text.find("/* " & glueMark, close)

# ---- (0.99.7) the classes in a dex: two copies of one class in an APK ------------------------------

proc dexClasses*(dex: string): seq[string] =
  ## The classes a dex file defines, by their descriptors ("Lorg/retro/RetroGlue;"); none when it
  ## is not a dex file.
  proc u32(o: int): int =
    if o < 0 or o + 4 > dex.len: return -1
    int(dex[o].uint32 or dex[o + 1].uint32 shl 8 or dex[o + 2].uint32 shl 16 or dex[o + 3].uint32 shl 24)
  if not dex.startsWith("dex\n") or dex.len < 0x70: return
  let (strings, typeIds, defs, defsAt) = (u32(0x3C), u32(0x44), u32(0x60), u32(0x64))
  let nStrings = u32(0x38)
  if strings < 0 or typeIds < 0 or defs < 0 or defsAt < 0: return
  for i in 0 ..< defs:
    let t = u32(defsAt + 32 * i)                       # (class_idx: a type)
    let si = u32(typeIds + 4 * t)                      # (its descriptor: a string)
    if t < 0 or si < 0 or si >= nStrings: continue
    var o = u32(strings + 4 * si)
    if o < 0: continue
    while o < dex.len and (dex[o].uint8 and 0x80) != 0: inc o   # (its length, uleb128)
    inc o
    let e = dex.find('\0', o)
    if e > o: result.add dex[o ..< e]

proc dexClash*(dexes: openArray[tuple[what, dex: string]]): tuple[class, first, second: string] =
  ## A class two of `dexes` both define (the first found), with where each came from: an APK
  ## holding two copies of one library -- two ExoPlayers -- plays one and breaks the other.
  ## ("" when there is none.)
  var seen: Table[string, string]
  for (what, dex) in dexes:
    for c in dexClasses(dex):
      let had = seen.getOrDefault(c)
      if had.len > 0 and had != what: return (c, had, what)
      seen[c] = what
