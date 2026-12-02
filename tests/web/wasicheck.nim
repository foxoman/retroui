## A WASI program (`retrokit web --wasi`): the kit's C library under a runtime of WebAssembly's
## own -- Node's `node:wasi` here (tests/web/wasi.mjs; Wasmtime, Wasmer and WAMR's iwasm run it
## the same) --, its arguments, its environment, its files through the folder it was given,
## math in C, the clock, a kit module. Each check a line, PASS or FAIL; it ends with as many
## as failed.
##
##   sh tests/web/node.sh test_wasi

import std/[os, strutils, math, times, json, algorithm]
import retroui/codec

var failed = 0
proc check(ok: bool; what: string) =
  echo (if ok: "PASS " else: "FAIL "), what
  if not ok: inc failed

check commandLineParams() == @["one", "two"], "its arguments: " & commandLineParams().join(" ")
check getEnv("WASITEST") == "yes", "its environment"
check abs(sqrt(2.0) - 1.4142135623730951) < 1e-15 and abs(sin(1.0) - 0.8414709848078965) < 1e-15 and
      abs(pow(10.0, 15.0) - 1e15) < 1 and abs(arctan2(1.0, -1.0) - 2.356194490192345) < 1e-15 and
      abs(cbrt(27.0) - 3.0) < 1e-15 and abs((7.5 mod 2.0) - 1.5) < 1e-15,
      "math in C: " & $sqrt(2.0) & " " & $sin(1.0) & " " & $arctan2(1.0, -1.0)
writeFile("wasi-out.txt", "hello from wasm\n")
check readFile("wasi-out.txt") == "hello from wasm\n", "a file written and read back"
createDir("wasi-dir")
writeFile("wasi-dir" / "a.txt", "a")
var names: seq[string]
for k, p in walkDir("wasi-dir"): names.add p.extractFilename
names.sort()
check names == @["a.txt"] and dirExists("wasi-dir"), "a folder made and listed: " & $names
removeFile("wasi-dir" / "a.txt")
removeDir("wasi-dir")
removeFile("wasi-out.txt")
check not fileExists("wasi-out.txt") and not dirExists("wasi-dir"), "...taken away"
check $(%*{"a": 1, "b": [1, 2]}) == """{"a":1,"b":[1,2]}""", "JSON"
check getTime().toUnix > 1_700_000_000, "the clock"
let text = repeat("retro ", 200)
let packed = deflate(text.toOpenArrayByte(0, text.high))
var back = ""
for b in inflate(packed): back.add char(b)
check packed.len < text.len div 5 and back == text, "a kit module (codec): " & $text.len &
      " bytes in " & $packed.len
echo "DONE ", failed
quit failed
