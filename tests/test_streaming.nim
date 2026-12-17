## An answer as it comes (`httpRequest`'s `onChunk`, 0.99) and a download telling its progress and
## stopped by a cancel (`httpDownload`, the `download` job), against tests/dlmock.py.

import std/[os, osproc, streams, strutils, exitprocs]
import retroui/[http, jobs, fetch]

let python = if findExe("python3").len > 0: "python3" else: "python"
let server = startProcess(python, args = [currentSourcePath().parentDir / "dlmock.py"], options = {poUsePath})
proc stopAtExit(p: Process) =
  # (0.99.18: the closure's own reference -- the global `server` is freed before the exit procs
  # run: ASan's use after free)
  addExitProc(proc () = p.terminate())
stopAtExit(server)
let base = "http://127.0.0.1:" & server.outputStream.readLine.strip

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var want = newString(3 * 1024 * 1024)
for i in 0 ..< want.len: want[i] = char((i * 7 + (i shr 8)) and 255)

# the body a piece at a time, with its size
var got = ""
var pieces = 0
var told = 0'i64
let r = httpRequest("GET", base & "/file.bin", onChunk = proc (data: string; total: int64): bool =
  {.cast(gcsafe).}:
    got.add data
    inc pieces
    told = total
  true)
check r.status == 200 and r.body.len == 0 and got == want, "the body as it came, whole, none kept in `body`"
check told == want.len, "its size, as the server said it"
when not defined(android) and not defined(ios):
  check pieces > 1, "in pieces (" & $pieces & ")"
  # (0.99.33: the curl command too -- a 32-bit program has no libcurl: the body as curl writes it)
  putEnv("RETRO_HTTP_CURL_COMMAND", "1")
  got = ""
  pieces = 0
  let rc = httpRequest("GET", base & "/file.bin", onChunk = proc (data: string; total: int64): bool =
    {.cast(gcsafe).}:
      got.add data
      inc pieces
      told = total
    true)
  delEnv("RETRO_HTTP_CURL_COMMAND")
  if rc.error.startsWith("neither libcurl nor the curl command"):
    echo "  (no curl command here: its pieces not tried)"
  else:
    check rc.status == 200 and got == want and pieces > 1 and told == want.len,
          "the curl command's body in pieces too (" & $pieces & ", " & rc.error & ")"
# stopped by the answer to a piece
var n = 0
let s = httpRequest("GET", base & "/slow", onChunk = proc (data: string; total: int64): bool =
  {.cast(gcsafe).}:
    inc n
  false)
check s.error == "stopped" and n == 1, "false from it: the request stops there"

# a download job: its progress, then a cancel that keeps the part
let dir = getTempDir() / "retro-streaming"
removeDir(dir)
createDir(dir)
let j = download(base & "/slow", dir / "s.bin", resume = true, timeoutSec = 0)
var seen = 0.0
for _ in 0 ..< 60:
  sleep(100)
  seen = max(seen, j.progress)
  if seen > 0.005: break
check seen > 0.0 and seen < 0.5, "its progress, by the size the server said (" & $seen & ")"
j.cancel()
for _ in 0 ..< 80:
  if j.ended: break
  sleep(100)
check j.ended and not j.done and fileExists(dir / "s.bin.part") and downloadedSoFar(dir / "s.bin") > 0,
      "cancelled: it stops, what came kept for the next time"
# the whole file, its progress at its end
let k = download(base & "/file.bin", dir / "f.bin")
for _ in 0 ..< 100:
  if k.ended: break
  sleep(100)
check k.done and readFile(dir / "f.bin") == want and k.progress == 1.0, "a whole download: all of it, 1.0"
removeDir(dir)
echo "streaming: ", passed, " checks passed"
