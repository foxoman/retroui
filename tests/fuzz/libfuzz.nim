## The readers of what comes from outside under libFuzzer (coverage-guided, clang's
## -fsanitize=fuzzer) with AddressSanitizer and UBSan: what the mutation fuzzers (fuzz.nim) find
## by chance, this finds by following the code's branches. One build for every target, the
## target named by $FUZZ_TARGET (or -d:fuzzTarget); `sh tests/fuzz/libfuzz.sh [-t SECONDS]
## [TARGET...]` builds it and runs them, its seeds made by tests/fuzz/makeseeds.nim:
##
##   nim c --cc:clang --noMain -d:useMalloc -d:release -d:noSignalHandler --debugger:native \
##     --passC:"-fsanitize=fuzzer,address,undefined -fno-sanitize=function" \
##     --passL:"-fsanitize=fuzzer,address,undefined" -o:build/lf tests/fuzz/libfuzz.nim
##   FUZZ_TARGET=png build/lf -max_total_time=300 corpus/ tests/fuzz/seeds
##
## The targets (`fuzzTargets`, tests/fuzz/targets.nim): pictures -- png, bmp, jpg, webp,
## webpanim, tga, tiff, tifflayers (a TIFF with a PSD's layers), apng, jxl, jxlanim, exr, hdr,
## pfm, psd, raw, dng, icc --; inflate, lzma (the packed fonts); md, html, css, svg, pdf;
## fonts -- font (a TrueType or OpenType file: its tables, glyphs, outlines, and text shaped
## with it), cff --; gltf, mvt; feed (RSS and Atom from any server), opml (a list of feeds),
## assets (an asset library's catalog), chapters, transcript (a podcast's), board (a board
## file: what any program wrote), audiotags (a music file's tags:
## MP3, FLAC, M4A, Ogg, WAV); mail -- mime (a message, its addresses and date) --; dns (a
## server's answer); the presets and files of other programs -- abr, gbr (brushes), aco, ase,
## acb (swatches, color books), acv, alv (curves, levels), grd (gradients), pat (patterns),
## patterns and descriptor (a PSD's), enginedata (a PSD's type), develop (a develop preset), xmp
## (a raw developer's), atn (actions), asl (layer styles), csh (custom shapes), lut (.cube and
## .3dl), afs, parm, factory (Filter Factory's), pe (a Windows program's resources), pipl (a
## plug-in's PiPL) --; bib (BibTeX and RIS), uistrings (an app's translation), nif (an app's
## saved state), quran (a text of it in Tanzil's form). A Defect (an index, a range, an overflow: it aborts) or a sanitizer's
## report is a bug: libFuzzer stops and saves the input (crash-...; a Defect's also as
## crash-defect-...). -d:noSignalHandler: Nim's own handlers, set as the harness starts, would
## take libFuzzer's abort. -d:fuzzStandalone builds a program that replays inputs instead, a
## Defect's stack trace shown (see its end).

import std/[hashes, os]
import targets
import ../../src/retroui/uirelays/exits

const fuzzTarget {.strdefine.} = "png"
var target = fuzzTarget
  ## (the target: -d:fuzzTarget, or $FUZZ_TARGET -- one build for them all)

proc NimMain() {.importc, cdecl.}
proc abort() {.importc, header: "<stdlib.h>", noreturn.}

when not defined(fuzzStandalone):
  # (what Nim's own main would define: libFuzzer has the main)
  var cmdLine {.exportc: "cmdLine".}: cstringArray
  var cmdCount {.exportc: "cmdCount".}: cint

proc LLVMFuzzerInitialize(argc: ptr cint; argv: ptr cstringArray): cint {.exportc, cdecl.} =
  when not defined(fuzzStandalone):
    cmdCount = argc[]
    cmdLine = argv[]
  NimMain()
  let t = getEnv("FUZZ_TARGET")
  if t.len > 0: target = t
  if target notin fuzzTargets:
    stderr.writeLine "FUZZ_TARGET: one of " & $fuzzTargets
    quit 2
  0

proc LLVMFuzzerTestOneInput(data: ptr UncheckedArray[byte]; len: csize_t): cint {.exportc, cdecl.} =
  var s = newString(int(len))
  if len > 0: copyMem(addr s[0], data, int(len))
  try:
    fuzzOne(target, s)
  except CatchableError:
    discard                          # (bad input refused: as it should be)
  except Defect as e:
    # (a bug: said, the input kept here as crash-defect-<its hash> -- in the folder the run is
    # in, as libFuzzer keeps its own crashes: built without Nim's signal handlers,
    # -d:noSignalHandler, libFuzzer keeps it too --, and the process stopped: a Defect let out of
    # here into libFuzzer's C would leave Nim's error state set, and the run would crash later
    # on another input, with nothing kept)
    stderr.writeLine "Defect: ", e.name, ": ", e.msg
    try: writeFile("crash-defect-" & $hash(s), s)
    except IOError: discard
    abort()
  letGoOfCaught()                    # (0.99.63: what Nim keeps of each one refused: a chain of a hundred thousand at the end)
  0

when defined(fuzzStandalone):
  # (no libFuzzer: each file named run through $FUZZ_TARGET, a Defect let out with its stack
  # trace -- a crash's input replayed:
  #   nim c -d:fuzzStandalone --stackTrace:on --lineTrace:on -o:lfr tests/fuzz/libfuzz.nim
  #   FUZZ_TARGET=psd ./lfr crash-...)
  import std/cmdline
  if getEnv("FUZZ_TARGET").len > 0: target = getEnv("FUZZ_TARGET")
  for i in 1 .. paramCount():
    stderr.writeLine target, ": ", paramStr(i)
    try: fuzzOne(target, readFile(paramStr(i)))
    except CatchableError as e: stderr.writeLine "  refused: ", e.msg
