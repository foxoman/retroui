## 0.99.16, from Ramsa TV 2.8.3 on a Maleoon tablet and Dial 2.12: a picture whose file the cache
## already holds comes (a second run, or the same address asked again); why a picture failed;
## pictures asked for in a memo's code -- kept asked for, drawn into their places without the
## memo's code running again.

import std/[os, strutils, monotimes, times, net, nativesockets, typedthreads, atomics]
import retroui
import retroui/[picture, imaging, assetfetch, lists, jobs, frameprof, speedlog, mobile]
import retroui/uirelays/services
from retroui/uirelays/input import KeyL, CtrlPressed, AltPressed, ShiftPressed
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let dir = getTempDir() / "retro-v09916-test"
removeDir(dir)
createDir(dir / "cache")
assetCacheDir = dir / "cache"

proc solid(c: uint32; w = 64; h = 64): Bitmap =
  result = newBitmap(w, h)
  for p in result.px.mitems: p = c
  result.changed()

proc near(a, b: uint32): bool =
  ## (the same color but for a picture kept in two bytes a pixel: `compactPictures`)
  for sh in [0, 8, 16]:
    if abs(int((a shr sh) and 255) - int((b shr sh) and 255)) > 8: return false
  true

proc fnv64(s: string): uint64 =
  # (the cache's own name for an address: assetfetch's)
  result = 0xcbf29ce484222325'u64
  for c in s:
    result = (result xor uint64(ord(c))) * 0x100000001b3'u64

fakeDriver()
startApp("v0.99.16", W, H)

proc settle(until: proc (): bool; most = 10_000) =
  ## (frames, real time passing, until `until` or `most` ms)
  let t0 = getMonoTime()
  run(2)
  while not until() and (getMonoTime() - t0).inMilliseconds < most:
    sleep(10)
    run()
  run(2)

# ---- a picture whose file the cache holds: it comes (Ramsa TV: every run after the first, none) -------

let url = "https://example.invalid/posters/42.png"
writeFile(dir / "cache" / toHex(fnv64(url), 16).toLowerAscii & ".png", encodePng(solid(0xFF2080C0'u32)))
check cachedPath(url) != "", "the poster's file in the cache, as a run before left it"
var got: Bitmap
view = proc () =
  got = pictureBitmap(url, 64, 64)
  if got != nil: drawBitmap(rect(0, 0, 64, 64), got)
settle(proc (): bool = got != nil)
check got != nil and near(px(32, 32), 0xFF2080C0'u32),
      "pictureBitmap of a web address whose file is kept: it comes, without the network"

# ---- why a picture failed ---------------------------------------------------------------------------

writeFile(dir / "notapicture.png", "hello, not a picture")
let bad = dir / "notapicture.png"
let gone = "http://127.0.0.1:9/nothing-listens-here.png"
let failed0 = picturesFailed()
view = proc () =
  discard pictureBitmap(bad, 40, 40)
  discard pictureBitmap(gone, 40, 40)
settle(proc (): bool = pictureFailed(bad, 40, 40) and pictureFailed(gone, 40, 40), 20_000)
check pictureFailed(bad, 40, 40) and pictureError(bad).len > 0,
      "a file that is not a picture: why -- " & pictureError(bad)
check pictureFailed(gone, 40, 40) and pictureError(gone).len > 0,
      "a download that failed: its own words -- " & pictureError(gone)
check picturesFailed() - failed0 == 2, "...and counted (" & $(picturesFailed() - failed0) & ")"
check pictureError(dir / "never-asked.png") == "", "one never asked for: no error"

# ---- pictures in a memo's code -----------------------------------------------------------------------

for i in 0 ..< 3: writeFile(dir / "m" & $i & ".png", encodePng(solid(0xFF000000'u32 or uint32(60 + i * 60) shl 16)))
var runs = 0
var drawnOwn = false
let frame0 = ui.frameNo
# (a row of the app's own drawing kept in a memo: its code asks once; the picture comes later)
view = proc () =
  memo("own", 1):
    inc runs
    let b = pictureBitmap(dir / "m0.png", 40, 40)
    if b != nil:
      drawBitmap(rect(10, 10, 40, 40), b)
      drawnOwn = true
    else: fill(rect(10, 10, 40, 40), color(200, 200, 200))
settle(proc (): bool = drawnOwn)
check drawnOwn and near(px(30, 30), 0xFF3C0000'u32),
      "pictureBitmap in a memo's code asked once: kept asked for, the memo's code runs again when it comes"
let ranFor = runs
run(20)
check ranFor <= 3 and runs == ranFor,
      "...again once it came, not each frame (" & $runs & " runs in " & $(ui.frameNo - frame0) & " frames)"
# (`keep`: asked for once, not again)
let made0 = picturesDecoded()
var asked = false
view = proc () =
  if not asked:
    discard pictureBitmap(dir / "m2.png", 30, 30, keep = true)
    asked = true
settle(proc (): bool = picturesDecoded() > made0)
check picturesDecoded() == made0 + 1 and pictureBitmap(dir / "m2.png", 30, 30) != nil,
      "keep = true: asked for once, not again in the frames after, it comes"
# (a page of rows with posters kept in a memo: each poster comes into its place, the page's code
# runs once -- Ramsa TV's Home was made again, 30-55 ms, for every poster that came)
runs = 0
view = proc () =
  memo("page", 1):
    inc runs
    for i in 0 ..< 2:
      label "Row " & $i
      discard pictureAt(rect(100 + i * 60, 100, 50, 50), dir / "m" & $(i + 1) & ".png")
settle(proc (): bool = near(px(125, 125), 0xFF780000'u32) and near(px(185, 125), 0xFFB40000'u32))
check near(px(125, 125), 0xFF780000'u32) and near(px(185, 125), 0xFFB40000'u32),
      "pictureAt in a memo's code: each picture in its place as it comes"
check runs == 1, "...the memo's code ran once (" & $runs & " runs)"
invalidate()
run(3)
check runs == 1 and near(px(125, 125), 0xFF780000'u32), "...and the memo drawn again as it was, its pictures in it"

# ---- a late frame's slowest containers and memos named in the report (Ramsa TV: "page" alone) -------

block:
  startFrameReport()
  var slowOnce = 2
  view = proc () =
    group "Posters":
      label "poster row"
      if slowOnce > 0: sleep(40)
    memo("home", slowOnce):
      label "home's rows"
      if slowOnce > 0: sleep(25)
    if slowOnce > 0: dec slowOnce
  run(4)
  let text = frameReportText()
  stopFrameReport()
  let named = "in the page: group Posters" in text and "memo: home" in text
  if not named: echo text
  check named, "a late frame's spans: its slowest container by its own time, a memo's making"

# ---- the speed log (Dial 2.12): one rate, the app's own lines, its report left on, a gesture -----------

block:
  profPage = "Keypad"
  view = proc () =
    fill(rect(0, 0, W, H), color(250, 250, 250))
    label "keypad"
  startFrameReport()                       # (the app's own report, on before the log)
  run(5)
  proc counted(): int =
    for p in frameReport():
      for st in FrameDoing: result += p.counts[st].frames
  let before = counted()
  speedLogNote("Server: eu-2")
  startSpeedLog()
  speedLogNote("opened the keypad")
  down(100, 200)
  run(1)
  up(100, 200)
  run(3)
  stopSpeedLog()
  let log = speedLogText()
  check frameReportOn() and counted() > before and before > 0,
        "the app's own frame report left on and counting through the log, not started again"
  check "Server: eu-2\n" in log and "s: opened the keypad" in log and "NOTES" in log,
        "speedLogNote: the app's lines at its top, and said as it recorded with when"
  # (the same rate in the log as in its report -- 60 with the test's driver, the screen's with a GPU's)
  let rate = block:
    let a = log.find("Refresh: ")
    if a < 0: "" else: log[a + 9 ..< log.find(' ', a + 9)]
  # (0.99.23: a rate guessed from the frames' pace is said to be one: "Refresh: 60 Hz (guessed ...,
  # as the frame report counts by)")
  var line = ""
  for ln in log.splitLines:
    if ln.startsWith("Refresh: "): line = ln
  let oneRate = rate.len > 0 and line.startsWith("Refresh: " & rate & " Hz (") and
                line.endsWith("as the frame report counts by)") and ("(" & rate & " Hz:") in log
  if not oneRate:
    for ln in log.splitLines:
      if "Hz" in ln: echo "    ", ln
  check oneRate, "one rate for the log and its report (" & rate & " Hz)"
  check "tap at " in log and " frames" notin log.split("TOUCHES")[1].split("\n")[1],
        "a tap's frames left out (a finger held still asks for none)"
  check "late frames' time went to" notin log, "one late frame or none: no finding of where its time went"
  stopFrameReport()
  # (the gesture: the control over the app, with no page of the app's own)
  speedLogGesture = true
  key(KeyL, {CtrlPressed, AltPressed, ShiftPressed})
  run(3)
  proc dialogShown(): bool =
    for n in frameTree():
      if n.kind == nkDialog: return true
  check dialogShown(), "speedLogGesture: Ctrl+Alt+Shift+L opens the log's control over the app"
  key(KeyL, {CtrlPressed, AltPressed, ShiftPressed})
  run(3)
  check not dialogShown(), "...and closes it"
  speedLogGesture = false
  profPage = ""

# ---- (0.99.16) the calls into the platform's side: each named in the log; Java asked when it said ----
# (Dial's 6 MB of Java's garbage a minute: polls of Java's every frame -- a notification's buttons,
# a share, a link -- that no span named; now each call is "system: NAME", and the polls ask Java
# only when it said something came, at the start and every 5 seconds)
var javaSaid = 0
proc fakePosted(): int {.gcsafe, nimcall.} =
  {.cast(gcsafe).}: javaSaid
block:
  view = proc () =
    discard systemCall("test.poll", "")
    label "polls"
  startSpeedLog()
  run(6)
  stopSpeedLog()
  let log = speedLogText()
  check "system: test.poll: " in log, "a call into the platform's side, any, named and counted in the speed log"
  systemRelays.javaPosted = fakePosted
  var a: JavaAsked
  let first = askJava(a, everyMs = 300)
  let again = askJava(a, everyMs = 300)
  inc javaSaid
  let told = askJava(a, everyMs = 300)
  let quiet = askJava(a, everyMs = 300)
  sleep(350)
  let later = askJava(a, everyMs = 300)
  systemRelays.javaPosted = nil
  check first and not again and told and not quiet and later,
        "askJava: Java asked at the start, when it said something came, and now and then -- not every frame"
  check askJava(a) and askJava(a), "...and every time where nothing is said (not Android)"

# ---- a sheet of the app's own: the dialog on top until its layer is popped, not to the frame's end ----

block:
  var inSheet, after = Id(1)
  var open = true
  view = proc () =
    let (r, t) = sheetCard(open, 200)
    if t > 0:
      pushLayer(LayerDialog)
      discard sheetScrim(t, r)
      inSheet = ui.curDialog
      popLayer()
    after = ui.curDialog
  run(30)
  check inSheet != 0 and after == 0,
        "sheetScrim: the sheet the dialog on top in its layer, none after it (" & $after & ")"

# ---- a long list in the provider's own order, the app's own pass on the worker (Ramsa TV) -------------

block:
  let names = @["Zee News", "Al Jazeera", "BBC One", "Oman TV 2", "Oman TV 1"]
  let groups = @["News", "News", "UK", "Local", "Local"]
  let ix = indexList(names, groups, byName = false)
  check ix.order == @[0'i32, 1, 2, 3, 4] and ix.groups.len == 3 and ix.groups[2] == ("Local", 3'i32, 2'i32),
        "byName = false: groups as they came, each group's records in the list's own order (" & $ix.order & ")"
  check indexList(names, groups).order == @[1'i32, 0, 2, 4, 3], "...by name as before by default"
  let j = indexListAsync(names, groups, @[], byName = false,
    pass = proc (ix: var ListIndex; names, groups, texts: seq[string]): int {.gcsafe.} =
      # (the app's pinned channel first, its own count made on the worker)
      let pin = ix.order.find(2'i32)
      ix.order.delete(pin)
      ix.order.insert(2'i32, 0)
      for g in groups:
        if g == "Local": inc result)
  settle(proc (): bool = j.done, 5000)
  let (mine, locals) = j.take
  check mine.order == @[2'i32, 0, 1, 3, 4] and locals == 2 and mine.findIn("oman").len == 2,
        "indexListAsync's pass: the app's own pass over it on the worker, its result taken with it"

# ---- a stream recorded with no player (Ramsa TV: a timer's recording, the channel left) ---------------

var loads: Atomic[int]

proc serve(c: Socket) =
  let first = c.recvLine(timeout = 10_000).split(' ')
  if first.len < 3: return
  while true:
    let line = c.recvLine(timeout = 10_000)
    if line.len == 0 or line == "\r\n": break
  let path = first[1]
  proc answer(status: int; body: string) =
    c.send("HTTP/1.1 " & $status & " X\r\nContent-Length: " & $body.len & "\r\nConnection: close\r\n\r\n" & body)
  if path == "/tv/master.m3u8":
    answer(200, "#EXTM3U\n#EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=999999,BANDWIDTH=100000\nlow.m3u8\n" &
                "#EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=1280x720\nlive.m3u8\n")
  elif path == "/tv/live.m3u8":
    # (a live playlist: three pieces, one more each time it is read; the fourth time its end)
    let k = loads.fetchAdd(1)
    var b = "#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXT-X-MEDIA-SEQUENCE:" & $k & "\n"
    for n in k .. k + 2: b.add "#EXTINF:1.0,\npiece" & $n & ".ts\n"
    if k >= 3: b.add "#EXT-X-ENDLIST\n"
    answer(200, b)
  elif path.startsWith("/tv/piece"):
    answer(200, "[" & path[9 .. ^4] & "]")
  elif path == "/tv/endless.ts":
    c.send("HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nConnection: close\r\n\r\n")
    while true:
      c.send('G'.repeat(4096))
      sleep(20)
  else: answer(404, "no")

proc serving(fd: SocketHandle) {.thread.} =
  let server = newSocket(fd, AF_INET, SOCK_STREAM, IPPROTO_TCP)
  while true:
    var c: Socket
    try: server.accept(c)
    except OSError: continue
    try: serve(c)
    except CatchableError: discard
    c.close()

block:
  let s = newSocket()
  s.setSockOpt(OptReuseAddr, true)
  s.bindAddr(Port(0), "127.0.0.1")
  s.listen()
  let port = int(s.getLocalAddr()[1])
  var servers: array[4, Thread[SocketHandle]]
  for t in servers.mitems: createThread(t, serving, s.getFd)
  let base = "http://127.0.0.1:" & $port & "/tv/"
  let hls = recordStream(base & "master.m3u8", dir / "rec" / "news.ts")
  settle(proc (): bool = hls.done, 20_000)
  check hls.error == "" and hls.value == dir / "rec" / "news.ts" and
        readFile(dir / "rec" / "news.ts") == "[0][1][2][3][4][5]",
        "recordStream of HLS: the variant of the most bits, each piece once in its order as the " &
        "live playlist grew, to its end (" & hls.error & ")"
  let t0 = getMonoTime()
  let ts = recordStream(base & "endless.ts", dir / "rec" / "film.ts", seconds = 1)
  settle(proc (): bool = ts.done, 20_000)
  let took = (getMonoTime() - t0).inMilliseconds
  let got = try: readFile(dir / "rec" / "film.ts") except IOError: ""
  check ts.error == "" and got.len > 4096 and got.count('G') == got.len and took < 5000 and
        not fileExists(dir / "rec" / "film.ts.part"),
        "recordStream of a stream without end: what came in its seconds kept whole (" & $got.len &
        " bytes in " & $took & " ms" & (if ts.error.len > 0: ": " & ts.error else: "") & ")"

removeDir(dir)
echo "v0.99.16: ", passed, " checks passed"
