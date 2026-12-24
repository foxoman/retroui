## retrokit run's own options (what goes to the app's environment, what to
## the compiler), the package `--android` follows, and what `--watch` watches: the sources of the app's folder
## and two levels below it, not hidden folders, caches or links to folders.

import std/[os, times]
import ../src/retrokit {.all.}

# ---- run's options ----------------------------------------------------------------------------

for v in ["RETRO_WINDOW", "RETRO_SCALE", "RETRO_SIZE", "RETRO_THEME"]: delEnv(v)
let rest = runOptions(["--window", "app.nim", "--scale:125", "-d:foo", "--theme:Dark",
                       "--size=420x840", "--opt:size"])
doAssert rest == @["app.nim", "-d:foo", "--opt:size"], $rest
doAssert getEnv("RETRO_WINDOW") == "1" and getEnv("RETRO_SCALE") == "125"
doAssert getEnv("RETRO_THEME") == "Dark" and getEnv("RETRO_SIZE") == "420x840"
doAssert not watching
discard runOptions(["--scale:900"])
doAssert getEnv("RETRO_SCALE") == "300", "the scale stays in 50..300"
delEnv("RETRO_WINDOW")
discard runOptions(["app.nim", "--watch"])
doAssert watching and getEnv("RETRO_WINDOW") == ""
watching = false
discard runOptions(["--live", "app.nim"])
doAssert watching and getEnv("RETRO_WINDOW") == "1", "--live is --window and --watch"

# ---- run --android: the package it follows, as retroapk names it ------------------------------

doAssert apkIdOf("examples/My App.nim", @[]) == "org.retro.myapp"
doAssert apkIdOf("2048.nim", @[]) == "org.retro.app2048"
doAssert apkIdOf("app.nim", @["--id:com.foxoman.notes"]) == "com.foxoman.notes"

# ---- what --watch watches -----------------------------------------------------------------------

let dir = getTempDir() / "retrokit-test-" & $getCurrentProcessId()
removeDir(dir)
for d in ["src/views", "src/views/deep", ".git", "nimcache", "assets"]: createDir(dir / d)
let elsewhere = getTempDir() / "retrokit-elsewhere-" & $getCurrentProcessId()
createDir(elsewhere)
writeFile(elsewhere / "far.nim", "")
createSymlink(elsewhere, dir / "linked")
for f in ["app.nim", "config.nims", "nim.cfg", "src/model.nim", "src/views/main.nim",
          "src/views/deep/too.nim", ".git/x.nim", "nimcache/c.nim", "assets/notes.txt"]:
  writeFile(dir / f, "")
var t = 1_700_000_000
proc touch(f: string) =
  inc t, 10
  setLastModificationTime(dir / f, fromUnix(t))
proc changes(f: string): bool =
  let before = sourcesStamp(dir)
  touch(f)
  sourcesStamp(dir) != before

for f in ["app.nim", "config.nims", "nim.cfg", "src/model.nim", "src/views/main.nim"]:
  doAssert changes(f), f & " is watched"
for f in ["src/views/deep/too.nim", ".git/x.nim", "nimcache/c.nim", "assets/notes.txt",
          "linked/far.nim"]:
  doAssert not changes(f), f & " is not watched"
let before = sourcesStamp(dir)
writeFile(dir / "src" / "new.nim", "")
doAssert sourcesStamp(dir) != before, "a new module is seen"

# ---- small --why: whose each object of the linker's map is (0.99.46) ---------------------------

doAssert moduleOfObject("/tmp/cache/@pretroui@score.nim.c.o") == "retroui/core"
doAssert moduleOfObject("/tmp/cache/@m..@s..@ssrc@sretroui@suirelays@sscreen.nim.c.o") == "retroui/uirelays/screen"
doAssert moduleOfObject("@pretroui@svendor@ssqlite@ssqlite3.c.o") == "C: sqlite3"
doAssert moduleOfObject("/usr/lib/libc.a(printf.o)") == "C: printf"
doAssert moduleOfObject("@ptables.nim.c.o") == "Nim: tables"
doAssert moduleOfObject("@pstd@sprivate@sdragonbox.nim.c.o") == "Nim: std/private/dragonbox"
doAssert moduleOfObject("@h..@shome@sme@snim@slib@spure@sos.nim.c.o") == "Nim: pure/os"
doAssert moduleOfObject("@mstore.nim.c.o") == "store"
let gnuMap = """
Archive member included to satisfy reference by file (symbol)

Discarded input sections

 .text.gone__x  0x0000000000000000      0x900 cache/@pretroui@smermaid.nim.c.o

Linker script and memory map

 .text.draw__a  0x0000000000001000      0x400 cache/@pretroui@score.nim.c.o
 .text.aVeryLongNameOfAProcedure__core_1234
                0x0000000000001400      0x100 cache/@pretroui@score.nim.c.o
 .rodata.tab    0x0000000000002000      0x800 cache/@mapp.nim.c.o
 *fill*         0x0000000000002800       0x10
"""
doAssert sizesInMap(gnuMap) == @[(module: "app", code: 0, data: 0x800), (module: "retroui/core", code: 0x500, data: 0)]
let lldMap = """
             VMA              LMA     Size Align Out     In      Symbol
            1000             1000      400    16         cache/@pretroui@score.nim.c.o:(.text.draw__a)
            2000             2000       80     8         cache/@pretroui@score.nim.c.o:(.rodata.tab)
"""
doAssert sizesInMap(lldMap) == @[(module: "retroui/core", code: 0x400, data: 0x80)]

doAssert appFirst(@["small", "--lean", "app.nim", "--why"]) == @["small", "app.nim", "--lean", "--why"]
doAssert appFirst(@["run", "app.nim", "--watch"]) == @["run", "app.nim", "--watch"]
doAssert appFirst(@["new", "myapp"]) == @["new", "myapp"]

# retrokit tiny (0.99.47): what an app's own files name goes in, and nothing for a neighbour's
block tiny:
  let d = dir / "tiny"
  createDir(d / "pages")
  writeFile(d / "app.nim", "import std/os, retroui\nimport pages/[home,\n              more], data\nlet nfa = 1\n")
  writeFile(d / "data.nim", "var expx = 2\n")
  writeFile(d / "pages" / "home.nim", "include part\n")
  writeFile(d / "pages" / "more.nim", "import ../data as store\n")
  writeFile(d / "pages" / "part.nim", "label nfHome\n")
  writeFile(d / "other.nim", "button pxCopy\n")            # (beside it, not of it)
  var own: seq[string]
  for f in ownFiles(d / "app.nim"): own.add f.extractFilename
  for f in ["app.nim", "home.nim", "more.nim", "part.nim", "data.nim"]: doAssert f in own, f & " in " & $own
  doAssert "other.nim" notin own, $own
  doAssert tinyUses(d / "app.nim") == (icons: true, pixels: false, syllables: false)
  doAssert tinyUses(d / "data.nim") == (icons: false, pixels: false, syllables: false)
  let flags = tinyFlags(d / "app.nim", "classic,web")
  doAssert "-d:retroTiny" in flags and "-d:retroIcons" in flags and "-d:retroLooks=classic,web" in flags
  doAssert "-d:retroPixelIcons" notin flags
  # (0.99.48: the processor alone, the system's own GPU beside it, OpenGL too; an APK's)
  doAssert "-d:useOpenGl" in flags and "-d:uirelaysNoGl" in flags and "-d:retroTinyGpu" notin flags
  writeFile(d / "hi.nim", "import retroui\nlabel \"नमस्ते\"\nlabel \"مرحبا ไทย\"\n")
  doAssert "-d:retroIndic" in tinyFlags(d / "hi.nim") and "-d:retroIndic" notin flags
  let vk = tinyFlags(d / "app.nim", gpu = tgOwn)
  doAssert "-d:retroTinyGpu" in vk and "-d:uirelaysNoGl" in vk and "-d:useOpenGl" notin vk
  let all = tinyFlags(d / "app.nim", gpu = tgAll)
  doAssert "-d:retroTinyGl" in all and "-d:uirelaysNoGl" notin all
  let apk = tinyFlags(d / "app.nim", android = true)
  doAssert "-d:retroTiny" in apk and "-d:retroOwnMain" notin apk and "-d:x11" notin apk and "--passL:-flto" in apk

removeDir(dir)
removeDir(elsewhere)
echo "test_retrokit: ok"
