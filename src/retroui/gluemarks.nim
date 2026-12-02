## The marks a Retro package leaves in an app's C (`retroGlue` in `retroui/glue`), read back by
## the builders: `retroapk` puts a package's Android folder in the APK (its classes.dex, its
## manifest.txt, as `--java` does), `retroweb` its web folder's scripts in the page. Only the
## packages an app imports leave one (Nim writes C for what the program has).

import std/[os, strutils, algorithm]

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
    var files: seq[string]
    for k, f in walkDir(c):
      if k == pcFile and f.endsWith(".c"): files.add f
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
