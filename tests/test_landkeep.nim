## A map with no network (0.99.44, Rate Monitor's 27, 29-31): `landTiles` -- Natural Earth's
## countries cut into tiles by the kit, a named country's 1:10m outline in place of the world's --
## shown by `tileMap` to the street; `keepArea` keeping a dense screen's tiles (`dense`), telling how
## they come and what failed (`keepProgress`), and a kept tile read by a map of a week's tiles with
## no second asking; an old tile shown when the network does not answer.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, net, nativesockets, times, monotimes, locks]
import retroui/[core, gfx, imaging, codec]
import retroui/[tilemap, mvt]
import retroui/uirelays/[coords, screen]
import harness

var passed = 0
proc check(ok: bool; what: string) =
  doAssert ok, what
  inc passed
  echo "  ok   ", what

let tmp = getTempDir() / "retro-landkeep"
removeDir(tmp)
createDir(tmp)
putEnv("XDG_CACHE_HOME", tmp / "cache")

# ---- a tile server of our own: /t/z/x/y.png, /t/z/x/y@2x.png, /key/... says 401 -------------------

var asked: seq[string]
var down: bool                         # (the service not answering: 503)
var askedLock: Lock
initLock(askedLock)

proc tilePng(c: uint32; size: int): string =
  let b = newBitmap(size, size)
  for p in b.px.mitems: p = 0xFF000000'u32 or c
  encodePng(b)

proc serve(fd: SocketHandle) {.thread.} =
  {.cast(gcsafe).}:
    let server = newSocket(fd, AF_INET, SOCK_STREAM, IPPROTO_TCP)
    let plain = tilePng(0x3070C0, 256)
    let twice = tilePng(0xC07030, 512)
    while true:
      var c: Socket
      try: server.accept(c)
      except OSError: continue
      try:
        let first = c.recvLine(timeout = 5000)
        while true:
          let l = c.recvLine(timeout = 5000)
          if l.len == 0 or l == "\r\n": break
        let path = first.split(' ')[1]
        withLock askedLock: asked.add path
        var isDown = false
        withLock askedLock: isDown = down
        let (status, body) = if path.startsWith("/key/"): ("401 Unauthorized", "no key")
                             elif isDown: ("503 Service Unavailable", "down")
                             elif "@2x" in path: ("200 OK", twice)
                             else: ("200 OK", plain)
        c.send("HTTP/1.1 " & status & "\r\nContent-Type: image/png\r\nContent-Length: " & $body.len &
               "\r\nConnection: close\r\n\r\n" & body)
      except CatchableError: discard
      c.close()

let sock = newSocket()
sock.setSockOpt(OptReuseAddr, true)
sock.bindAddr(Port(0), "127.0.0.1")
sock.listen()
let port = int(sock.getLocalAddr()[1])
var servers: array[4, Thread[SocketHandle]]
for t in servers.mitems: createThread(t, serve, sock.getFd)

proc askedCount(part: string): int =
  withLock askedLock:
    for a in asked:
      if part in a: inc result

fakeDriver()
startApp("land", W, H)

proc waitTiles(maxMs = 15000) =
  let t0 = getMonoTime()
  run(2)
  while loadingTiles() > 0 and (getMonoTime() - t0).inMilliseconds < maxMs:
    os.sleep(10)
    run()
  run(2)

proc waitKept(maxMs = 15000): KeepProgress =
  let t0 = getMonoTime()
  result = keepProgress()
  while result.waiting > 0 and (getMonoTime() - t0).inMilliseconds < maxMs:
    os.sleep(10)
    result = keepProgress()

# ---- the land -----------------------------------------------------------------------------------

block:
  let world = landTiles()
  let oman = landTiles("OM")
  check world.url == "land:" and oman.url == "land:OM" and oman.attribution == "Natural Earth" and
        oman.maxZoom >= 18, "the land as a tile source: the world's, and Oman's finer"
  check static(coastFiles("OM,AE")).len == 2, "a named country's 1:10m outline built in (two named)"
  let st = landStyle()
  proc centre(lat, lon: float; zoom: float; src: TileSource): uint32 =
    var m = TileMapState(lat: lat, lon: lon, zoom: zoom)
    view = proc () = discard tileMap(m, src, height = H - 20)
    waitTiles()
    pixels[(H div 2 - 10) * W + W div 2] and 0xFFFFFF'u32
  let sea = uint32(st.background.r) shl 16 or uint32(st.background.g) shl 8 or uint32(st.background.b)
  let landFill = st.rules[0].fill
  let land = uint32(landFill.r) shl 16 or uint32(landFill.g) shl 8 or uint32(landFill.b)
  check centre(24.6, 57.6, 9, oman) == sea, "the Gulf of Oman: the sea"
  check centre(22.5, 57.0, 9, oman) == land, "inside Oman: the land"
  check centre(24.3655, 56.7330, 16, oman) == land and loadingTiles() == 0,
        "Sohar to the street (zoom 16): the land, every tile come, nothing fetched"
  check centre(-20.0, -10.0, 3, world) == sea and centre(50.0, 10.0, 4, world) == land,
        "the world's: the Atlantic's sea, Europe's land"
  # (Oman's coast at Sohar, 1:10m against the world's 1:50m: they differ there)
  var m = TileMapState(lat: 24.35, lon: 56.75, zoom: 12)
  view = proc () = discard tileMap(m, oman, height = H - 20)
  waitTiles()
  let fine = pixels
  view = proc () = discard tileMap(m, world, height = H - 20)
  waitTiles()
  var differ = 0
  for i in 0 ..< min(fine.len, pixels.len):
    if fine[i] != pixels[i]: inc differ
  check differ > 500, "Oman's finer coast drawn in place of the world's (" & $differ & " pixels differ)"

# ---- keeping an area -----------------------------------------------------------------------------

block:
  var src = TileSource(name: "ours", url: "http://127.0.0.1:" & $port & "/t/{z}/{x}/{y}{r}.png",
                       tileSize: 256, maxZoom: 18, hiDpi: true)
  check keepArea(src, 24.30, 56.70, 24.40, 56.80, 10, 11, dense = true) == "", "an area asked for, dense"
  let p = waitKept()
  check p.waiting == 0 and p.kept > 0 and p.failed == 0 and askedCount("@2x") == p.kept and
        askedCount("/t/") == p.kept, "its tiles of twice the pixels kept, the plain ones not asked (" &
        $p.kept & " kept)"
  let before = askedCount("/t/")
  check keepArea(src, 24.30, 56.70, 24.40, 56.80, 10, 11) == "", "...and the plain ones, as a call more"
  let q = waitKept()
  check q.waiting == 0 and askedCount("/t/") > before and askedCount("@2x") == p.kept,
        "...the plain ones asked, the dense ones kept already"
  # (kept as long as kept for: their time the day they are kept until, years ahead)
  var keptFile = ""
  for f in walkDirRec(tmp / "cache"):
    if f.endsWith("@2x.tile"):
      keptFile = f
      break
  check keptFile.len > 0 and getLastModificationTime(keptFile) > getTime() + initDuration(days = 3000),
        "a kept tile on the disk until the day it is kept for (ten years)"
  # (a map of the default week's tiles: the kept ones read, none asked again)
  var keptPaths: seq[string]
  withLock askedLock: keptPaths = asked
  var m = TileMapState(lat: 24.35, lon: 56.75, zoom: 10)
  view = proc () = discard tileMap(m, src, height = H - 20)
  waitTiles()
  var again = 0
  withLock askedLock:
    for a in asked[keptPaths.len .. ^1]:
      if a in keptPaths: inc again
  check again == 0 and (pixels[(H div 2 - 10) * W + W div 2] and 0xFFFFFF'u32) == 0x3070C0'u32,
        "a map reads the kept tiles: shown, none of them asked again (" & $again & ")"
  # (an old tile -- written a month ago, a week's map -- and the service down: the old one shown)
  for f in walkDirRec(tmp / "cache"):
    if f.endsWith(".tile"): setLastModificationTime(f, getTime() - initDuration(days = 30))
  clearTileCache()
  withLock askedLock: down = true
  let n1 = askedCount("/t/")
  m = TileMapState(lat: 24.35, lon: 56.75, zoom: 10)
  view = proc () = discard tileMap(m, src, height = H - 20)
  waitTiles()
  withLock askedLock: down = false
  check askedCount("/t/") > n1 and (pixels[(H div 2 - 10) * W + W div 2] and 0xFFFFFF'u32) == 0x3070C0'u32,
        "the service down: the old tile on the disk shown, not none"
  # (a wrong key: told, not silent)
  var keyed = src
  keyed.url = "http://127.0.0.1:" & $port & "/key/{z}/{x}/{y}.png"
  discard keepArea(keyed, 24.30, 56.70, 24.40, 56.80, 10, 10)
  let r = waitKept()
  check r.failed > 0 and r.error == "HTTP 401", "a service that says no: counted, and why (" & r.error & ")"

echo "landkeep: ", passed, " checks passed"
quit 0
