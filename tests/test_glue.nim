## Retro packages (0.96, docs/packages.md): the marks a package's `retroGlue` leaves in the
## app's C, found by the builders (`retroapk`, `retroweb`) -- only for the packages the app
## imports, each once --; what a package's C posts from another thread heard by `onGlue`
## between frames; `glueCall` answering "" where there is no code of the system's to call;
## `retrokit package new`'s package; the repository's packages (retro_exoplayer, retro_gauges)
## and their designer modules. The page's side (a script called, its posts heard, its element
## over the canvas) is checked in a browser by tests/web/run.sh; Android's on a phone.

import std/[os, osproc, strutils]
import retroui, retroui/[glue, gluemarks, androiddex]
import harness
import ../src/retrokit {.all.}
import ../packages/retro_gauges/src/retro_gauges

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let root = currentSourcePath().parentDir.parentDir
let tmp = getTempDir() / "retro-glue-test"
removeDir(tmp)
createDir(tmp)

# ---- the marks ----------------------------------------------------------------------------------

createDir(tmp / "cache")
createDir(tmp / "pkg" / "android")
createDir(tmp / "pkg" / "web")
writeFile(tmp / "cache" / "@mapp.nim.c", "int x;\n" & glueMarkOf("android", tmp / "pkg" / "android") &
          "\n" & glueMarkOf("web", tmp / "pkg" / "web") & glueMarkOf("android", tmp / "pkg" / "android") &
          glueMarkOf("android", tmp / "gone"))
check glueDirs([tmp / "cache"], "android") == @[tmp / "pkg" / "android"],
      "a package's Android folder found in the app's C, once; one that is not there left out"
check glueDirs([tmp / "cache", tmp / "none"], "web") == @[tmp / "pkg" / "web"], "...its web folder"

# ---- posted from any thread, heard between frames ----------------------------------------------

fakeDriver()
startApp("glue", W, H)
var got: seq[string]
onGlue("test", proc (event, data: string) = got.add event & "=" & data)
let post = cast[proc (channel, event, data: cstring) {.cdecl, gcsafe.}](gluePostAddress())
proc poster(n: int) {.thread.} =
  {.cast(gcsafe).}: post("test", "ping", cstring($n))
var th: Thread[int]
createThread(th, poster, 7)
joinThread(th)
post("other", "x", nil)
view = proc () =
  label "glue"
  glueView("v", rect(0, 0, 10, 10))
run(3)
check got == @["ping=7"], "what a package's C posted from another thread, heard between frames: " & $got
check glueCall("org.retro.x.Glue", "hello", "a") == "",
      "glueCall: no Java or page here -- \"\" (the package's Nim answers itself)"

# ---- retro_gauges: a control of Nim only ---------------------------------------------------------

var gr: Rect
view = proc () =
  dial(150, hi = 180, label = "Speed", unit = "km/h", w = 200, h = 160,
        zones = [(120.0, dialGood), (180.0, dialBad)])
  gr = ui.lastRect
run(2)
var needle, good = 0
for y in gr.y ..< gr.y + gr.h:
  for x in gr.x ..< gr.x + gr.w:
    let c = px(x, y)
    if c == (dialBad.r.uint32 shl 16 or dialBad.g.uint32 shl 8 or dialBad.b.uint32): inc needle
    if c == (dialGood.r.uint32 shl 16 or dialGood.g.uint32 shl 8 or dialGood.b.uint32): inc good
check gr.w == 200 and gr.h == 160 and needle > 100 and good > 100,
      "retro_gauges' dial: its scale's zones and its needle drawn (" & $good & ", " & $needle & ")"

# ---- retrokit package new ------------------------------------------------------------------------

check packageNew(@["retro_hello", "--dir:" & tmp]) == 0, "retrokit package new retro_hello"
let pkg = tmp / "retro_hello"
for f in ["retro_hello.nimble", "src/retro_hello.nim", "src/android/Glue.java",
          "src/android/build-dex.sh", "src/web/retro_hello.js", "src/retro_hello/designer.nim",
          "tests/test_retro_hello.nim", "README.md"]:
  doAssert fileExists(pkg / f), f
check "org.retro.retrohello.Glue" in readFile(pkg / "src/retro_hello.nim") and
      "package org.retro.retrohello;" in readFile(pkg / "src/android/Glue.java") and
      "\"org.retro.retrohello.Glue\"" in readFile(pkg / "src/web/retro_hello.js"),
      "...its module, its Java and its page's script under one name"
check packageNew(@["retro_hello", "--dir:" & tmp]) == 1 and packageNew(@["9lives"]) == 1,
      "...not over a folder that is there, not with a name Nim cannot import"
check designerPackages(@[], @[pkg, root / "packages" / "retro_gauges"]) ==
        @[pkg / "src" / "retro_hello" / "designer.nim",
          root / "packages" / "retro_gauges" / "src" / "retro_gauges" / "designer.nim"],
      "retrokit designer --package: the packages' designer modules"

# ---- an app importing packages: only theirs in its C, each once ----------------------------------

writeFile(tmp / "app.nim", """
import retroui, retro_exoplayer, retro_gauges, retro_hello
app "Packages", 400, 300:
  discard exoView("film.mp4", height = 100)
  dial(50, label = "Half")
  greetingLabel()
""")
let nimc = "nim c --compileOnly --hints:off --warnings:off --nimcache:" & quoteShell(tmp / "c") &
           " --path:" & quoteShell(root / "src") &
           " --path:" & quoteShell(root / "packages" / "retro_exoplayer" / "src") &
           " --path:" & quoteShell(root / "packages" / "retro_gauges" / "src") &
           " --path:" & quoteShell(pkg / "src") & " " & quoteShell(tmp / "app.nim")
let (o, code) = execCmdEx(nimc)
check code == 0, "an app importing three packages compiles (" & o.strip.splitLines[^1] & ")"
check glueDirs([tmp / "c"], "android") == @[root / "packages" / "retro_exoplayer" / "src" / "android",
                                            pkg / "src" / "android"],
      "...retroapk finds retro_exoplayer's Java and retro_hello's: " & $glueDirs([tmp / "c"], "android")
check glueDirs([tmp / "c"], "web") == @[pkg / "src" / "web"], "...retroweb retro_hello's script"
check fileExists(root / "packages" / "retro_exoplayer" / "src" / "android" / "classes.dex") and
      readFile(root / "packages" / "retro_exoplayer" / "src" / "android" / "classes.dex").startsWith("dex\n"),
      "retro_exoplayer's classes.dex: ExoPlayer in it, built (its build-dex.sh)"
block:
  # (0.2: the stream's player -- HLS and DASH found by their names, the FFmpeg extension kept by
  # its, the kit's texture's Surface asked for)
  let dex = readFile(root / "packages" / "retro_exoplayer" / "src" / "android" / "classes.dex")
  check "exoplayer/hls/HlsMediaSource$Factory;" in dex and "exoplayer/dash/DashMediaSource$Factory;" in dex and
        "Landroidx/media3/decoder/ffmpeg/FfmpegAudioRenderer;" in dex and "Lorg/retro/RetroMedia;" in dex,
        "...with HLS, DASH, the FFmpeg extension's Java and the kit's Surface (0.2)"
  # (0.99.7: libffmpegJNI.so registers its native methods by signatures naming these classes --
  # renamed by R8, the library did not load and a film in AC-3, E-AC-3 or DTS was silent)
  let classes = dexClasses(dex)
  for c in ["Landroidx/media3/decoder/SimpleDecoderOutputBuffer;", "Landroidx/media3/decoder/DecoderOutputBuffer;",
            "Landroidx/media3/decoder/DecoderInputBuffer;", "Landroidx/media3/decoder/ffmpeg/FfmpegAudioDecoder;",
            "Lorg/retro/exoplayer/ExoGlue;"]:
    check c in classes, "...the dex keeps " & c & " by its name (0.99.7: FFmpeg's sound decoders load)"
  check dexClash([("the kit", classesDex), ("retro_exoplayer", dex)]).class.len == 0,
        "...no class of it in the kit's own dex"
  let c = dexClash([("the kit", classesDex), ("retro_exoplayer", dex), ("an app's --java", dex)])
  check c.class.len > 0 and c.first == "retro_exoplayer" and c.second == "an app's --java",
        "two copies of one library: the class and both places named (retroapk stops) -- " & c.class
  # (0.4, retroui 0.99.9: the subtitles' look, a recording -- made again with build-dex.sh)
  check "cuestyle" in dex and "stoprecord" in dex, "...its 0.4 in it (the subtitles' look, a recording)"
  # (retroui 0.99.9: notifyAt's receiver, the kit's own glue -- in the APKs of the apps that import
  # retroui/notifyat, beside the kit's dex, no class of it twice)
  let alarm = readFile(root / "src" / "retroui" / "android" / "alarm" / "classes.dex")
  check "Lorg/retro/RetroAlarm;" in dexClasses(alarm) and
        dexClash([("the kit", classesDex), ("retroui/notifyat", alarm), ("retro_exoplayer", dex)]).class.len == 0,
        "notifyAt's receiver: its dex, no class clashing with the kit's or a package's"
  # (0.99.10: the wallpaper's reader, retroui/wallpaper's, the same way)
  let wall = readFile(root / "src" / "retroui" / "android" / "wallpaper" / "classes.dex")
  check "Lorg/retro/RetroWallpaper;" in dexClasses(wall) and
        dexClash([("the kit", classesDex), ("retroui/notifyat", alarm), ("retroui/wallpaper", wall),
                  ("retro_exoplayer", dex)]).class.len == 0,
        "the wallpaper's reader: its dex, no class clashing with the kit's or another's"

block:
  # (0.99.7: -d:exoplayerShared -- ExoGlue alone, the app's own Media3 used: one copy in the APK)
  let (o, code) = execCmdEx(nimc.replace("nim c ", "nim c -d:exoplayerShared ").replace(quoteShell(tmp / "c"),
                                                                                   quoteShell(tmp / "cs")))
  check code == 0, "...with -d:exoplayerShared it compiles (" & o.strip.splitLines[^1] & ")"
  let shared = root / "packages" / "retro_exoplayer" / "src" / "android-shared"
  check shared in glueDirs([tmp / "cs"], "android"), "...its thin dex's folder found instead: " &
        $glueDirs([tmp / "cs"], "android")
  let thin = dexClasses(readFile(shared / "classes.dex"))
  check "Lorg/retro/exoplayer/ExoGlue;" in thin and "Landroidx/media3/exoplayer/ExoPlayerImpl;" notin thin and
        thin.len < 40, "...ExoGlue in it, no Media3 (" & $thin.len & " classes): the app brings that"

# ---- (0.99.7) a package imported under a flag: its Java only in the builds that import it ----------

block:
  writeFile(tmp / "flagged.nim", """
import retroui
when defined(withHello): import retro_hello
app "Flagged", 400, 300:
  label "Hi"
  when defined(withHello): greetingLabel()
""")
  proc build(flag: string): seq[string] =
    let (o, code) = execCmdEx("nim c --compileOnly --hints:off --warnings:off --nimcache:" & quoteShell(tmp / "c2") &
                              " --path:" & quoteShell(root / "src") & " --path:" & quoteShell(pkg / "src") & " " &
                              flag & " " & quoteShell(tmp / "flagged.nim"))
    doAssert code == 0, o
    glueDirs([tmp / "c2"], "android")
  let first = build("-d:withHello")
  let second = build("")
  let third = build("-d:withHello")
  check first == @[pkg / "src" / "android"] and second.len == 0 and third == first,
        "a package under `when defined(x)`: its Java in the builds with -d:x, not in the one between " &
        "-- the C an earlier build left in the cache counts no more (" & $first & " " & $second & " " & $third & ")"

# ---- the packages' designer modules compile against the designer's registry ----------------------

writeFile(tmp / "designers.nim", "import retro_gauges/designer, retro_hello/designer\n" &
          "import retrodesigner/values\ndoAssert packageControls.len == 2\n")
let (o2, code2) = execCmdEx("nim check --hints:off --warnings:off --path:" & quoteShell(root / "src") &
                            " --path:" & quoteShell(root / "packages" / "retro_gauges" / "src") &
                            " --path:" & quoteShell(pkg / "src") & " " & quoteShell(tmp / "designers.nim"))
check code2 == 0, "retro_gauges' and retro_hello's designer modules (" & o2.strip.splitLines[^1] & ")"

removeDir(tmp)
echo "glue: ", passed, " checks passed"
