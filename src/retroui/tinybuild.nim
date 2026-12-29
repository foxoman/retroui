## What `retrokit tiny` and `retroapk --tiny` build with (0.99.47): the compiler's flags of the
## smallest program, and what of the kit an app's own files name -- its icon font, its pixel icons.
##
## .. code-block:: nim
##   let flags = tinyFlags("app.nim", looks = "classic")            # this computer's
##   let phone = tinyFlags("app.nim", gpu = tgOwn, android = true)  # an APK's, with Vulkan
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]

proc ownFiles*(app: string): seq[string] =
  ## (0.99.47) The app's own files: `app` and what it imports or includes that lies beside it or
  ## below (`import data/store`, `import pages/[home, settings]`), in turn.
  var todo = @[app]
  while todo.len > 0:
    let f = todo.pop()
    if f in result or not fileExists(f): continue
    result.add f
    var group = ""                             # (an import over several lines, its brackets open)
    for raw in lines(f):
      var l = raw.strip
      if group.len == 0:
        if l.startsWith("from "): l = l[5 .. ^1].split(" import ")[0]
        elif l.startsWith("import "): l = l[7 .. ^1]
        elif l.startsWith("include "): l = l[8 .. ^1]
        else: continue
      l = (group & l).split('#')[0].split(" except ")[0]
      if l.count('[') > l.count(']') or l.endsWith(","):
        group = l
        continue
      group = ""
      var lead = ""
      var name = ""
      var inside = false
      template take() =
        let n = name.strip(chars = {' ', '"'}).split(" as ")[0]
        if n.len > 0: todo.add f.parentDir / (lead & n).addFileExt("nim")
        name = ""
      for c in l:
        case c
        of '[': (lead = name.strip; name = ""; inside = true)
        of ']': (take(); inside = false; lead = "")
        of ',': take()
        else: name.add c
      take()

proc tinyUses*(app: string): tuple[icons, pixels, syllables: bool] =
  ## (whether the app's own files name an icon: `nf...` of the icon font, `px...` of the pixel art;
  ## 0.99.48: and have letters of India's scripts, Khmer, Myanmar, Sinhala, Tibetan..., whose shaping is 40 KB)
  for f in ownFiles(app):
    let s = readFile(f)
    for i in 0 ..< s.len - 3:
      if s[i] in {'n', 'p'} and s[i + 2] in {'A' .. 'Z'} and (i == 0 or s[i - 1] notin IdentChars):
        if s[i + 1] == 'f' and s[i] == 'n': result.icons = true
        elif s[i + 1] == 'x' and s[i] == 'p': result.pixels = true
      # (U+0900 .. 0DFF, 0F00 .. 0FFF, 1000 .. 109F, 1700 .. 17FF, 1900 .. 194F, 1A00 .. 1AAF, 1B00 .. 1C4F,
      # A800 .. ABFF, as UTF-8)
      elif (s[i] == '\xE0' and s[i + 1] in {'\xA4' .. '\xB7', '\xBC' .. '\xBF'}) or
           (s[i] == '\xE1' and s[i + 1] in {'\x80', '\x81', '\x82', '\x9C' .. '\x9F', '\xA4', '\xA5', '\xA8' .. '\xAA',
                                           '\xAC' .. '\xB1'}) or
           (s[i] == '\xEA' and s[i + 1] in {'\xA0' .. '\xAF'}): result.syllables = true

type TinyGpu* = enum
  ## (0.99.48) What draws a tiny program: the processor alone (`tiny`), the system's own GPU API with
  ## the processor behind it (`tiny --gpu`: Vulkan on Linux and Android, Direct3D 12 and 11 on
  ## Windows, Metal on macOS and iOS), OpenGL too for older machines (`tiny --gpu:all`).
  tgNone, tgOwn, tgAll

const noUnwindFlags* = ["--passC:-fno-asynchronous-unwind-tables", "--passC:-fno-unwind-tables", "--passC:-fno-ident"]
  ## (0.99.57) A program without the tables that unwind its stack: `retrokit tiny`'s, and `small`'s on Linux.

proc tinyFlags*(app: string; looks = ""; gpu = tgNone; android = false): seq[string] =
  ## The compiler's flags of `retrokit tiny`: what `small --lean` has, and `-d:retroTiny` -- the
  ## processor draws, no renderer of a GPU's in it --, the icons only where the app names one, only
  ## the `looks` asked for, a Defect ending the program (`--panics:on`), and, with Clang and LLD, one
  ## program optimized for size with equal code kept once. `android`: an APK's (`retroapk --tiny`),
  ## whose library the kit's glue starts.
  result = @["--opt:size", "--panics:on", "--warning:UnreachableCode:off",
             # (0.99.48: a sum past a number's end is not looked for; a place outside its seq still is)
             "--overflowChecks:off", "--rangeChecks:off", "-d:nimLegacySprintf",
             "-d:retroTiny", "-d:retroLean", "-d:retroFonts=none", "--passC:-fno-jump-tables"]
  if not android: result.add ["--noMain:on", "-d:retroOwnMain", "--passL:-s"]
  case gpu
  of tgNone: result.add ["-d:useOpenGl", "-d:uirelaysNoGl"]   # (no newer API's backend; OpenGL's is left out too)
  of tgOwn: result.add ["-d:retroTinyGpu", "-d:uirelaysNoGl"]
  of tgAll: result.add ["-d:retroTinyGpu", "-d:retroTinyGl"]
  let uses = tinyUses(app)
  if uses.icons: result.add "-d:retroIcons"
  if uses.pixels: result.add "-d:retroPixelIcons"
  if uses.syllables: result.add "-d:retroIndic"
  if looks.len > 0: result.add "-d:retroLooks=" & looks
  const
    sections = ["--passC:-ffunction-sections", "--passC:-fdata-sections", "--passL:-Wl,--gc-sections"]
    clangSmall = ["--passC:-Oz", "--passC:-flto", "--passC:-fmerge-all-constants", "--passL:-Oz",
                  "--passL:-flto", "--passL:-Wl,--icf=all", "--passL:-Wl,-O2"]
  if android:
    result.add sections
    result.add noUnwindFlags
    result.add clangSmall
    return
  when defined(linux) or defined(bsd):
    # (at a fixed address: no relocations to carry, and none written over its data as it starts)
    result.add ["-d:x11", "--passC:-fno-pie", "--passL:-no-pie", "--passL:-Wl,--build-id=none",
                "--passL:-Wl,-z,norelro"]
    result.add sections
    result.add noUnwindFlags
    if findExe("clang").len > 0 and findExe("ld.lld").len > 0:
      result.add ["--cc:clang", "--passL:-fuse-ld=lld"]
      result.add clangSmall
    else: result.add "-d:lto"
  elif defined(macosx):
    result.add ["--passC:-Oz", "-d:lto", "--passL:-Wl,-dead_strip"]
  else:
    result.add ["--app:gui", "-d:lto", "--passC:-fno-asynchronous-unwind-tables"]
    result.add sections
