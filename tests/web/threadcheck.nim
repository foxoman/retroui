## Threads in a browser (`retroweb --threads`): the page's checks for
## tests/web/threads.js. Threads in Web Workers on one memory: locks,
## conditions, channels, atomics, each thread its own thread-local
## variables, files and the console from a thread (the page does them),
## memory grown by a thread, a thread that sleeps, `parallelFor` on every
## core, a picture decoded by the browser for a thread (0.99.1). Built without threads (the
## page's fallback) it says so.

import std/[os, strutils, times]
import retroui/parallel

when compileOption("threads"):
  import std/[locks, atomics, typedthreads]
  import retroui/http
  import retroui/[gfx, imaging, jpeg, systemimage]

  var
    lock: Lock
    wake: Cond
    total: int                   # guarded by lock
    counter: Atomic[int]
    chan: Channel[string]
    mine {.threadvar.}: int
    big: array[4, seq[byte]]

  proc adder(n: int) {.thread.} =
    mine = n + 100
    for i in 1 .. 20000:
      acquire(lock)
      inc total
      release(lock)
      counter.atomicInc()
    {.cast(gcsafe).}:
      # (a file from a thread: the page writes it)
      writeFile("/tmp/thread-" & $n & ".txt", "written by thread " & $n)
      # (memory grown by a thread: 24 MB each)
      big[n] = newSeq[byte](24 shl 20)
      big[n][^1] = byte(n + 1)
    echo "a thread says hello: ", n
    doAssert mine == n + 100
    chan.send("done " & $n)

  proc sleeper(ms: int) {.thread.} =
    let t0 = epochTime()
    sleep(ms)
    chan.send("slept " & $int((epochTime() - t0) * 1000))

  proc streamer(x: int) {.thread.} =
    # (0.99.1: an answer as it comes in a thread -- the page fetches it, the thread takes its
    # pieces; the same bytes as the request that waits for all of it)
    {.cast(gcsafe).}:
      var got = ""
      var pieces = 0
      let r = httpRequest("GET", "app-threads.wasm", onChunk = proc (data: string; total: int64): bool =
        {.cast(gcsafe).}:
          got.add data
          inc pieces
        true)
      let whole = httpRequest("GET", "app-threads.wasm")
      var firstOnly = 0
      discard httpRequest("GET", "app-threads.wasm", onChunk = proc (data: string; total: int64): bool =
        {.cast(gcsafe).}: inc firstOnly
        false)
      chan.send("streamed " & $r.status & " " & $got.len & " " & $pieces & " " &
                $(got == whole.body and whole.body.len > 0) & " " & $firstOnly)

  proc decoder(x: int) {.thread.} =
    # (0.99.1: a picture decoded by the browser's own decoders -- createImageBitmap in the page's
    # fetch worker -- while the thread waits)
    {.cast(gcsafe).}:
      var say = "decoded"
      for f in ["/tmp/pic.png", "/tmp/pic.jpg"]:
        let b = decodeWithSystem(f)
        say.add(if b == nil: " nil" else: " " & $b.w & " " & $b.h & " " & toHex(b.px[0]) & " " & toHex(b.px[^1]))
      chan.send(say)

  proc waiter(x: int) {.thread.} =
    acquire(lock)
    while total < 1_000_000: wait(wake, lock)
    release(lock)
    chan.send("woken " & $x)

template allIt2(s: seq[string]; prefix: string): bool =
  var r = true
  for it in s:
    if not it.startsWith(prefix): r = false
  r

proc check(ok: bool; what: string) =
  echo (if ok: "PASS " else: "FAIL "), what

proc main() =
  when compileOption("threads"):
    initLock(lock)
    initCond(wake)
    chan.open()
    mine = 7
    var ts: array[4, Thread[int]]
    for i in 0 .. 3: createThread(ts[i], adder, i)
    var got: seq[string]
    for i in 0 .. 3: got.add chan.recv()        # (the page's thread waits: it spins)
    joinThreads(ts)
    check total == 80000, "a lock: 4 threads x 20000 (" & $total & ")"
    check counter.load == 80000, "atomics: " & $counter.load
    check got.len == 4 and got.allIt2("done"), "a channel: " & got.join(", ")
    check mine == 7, "thread-local variables: each thread its own"
    var files = 0
    for i in 0 .. 3:
      if readFile("/tmp/thread-" & $i & ".txt") == "written by thread " & $i: inc files
    check files == 4, "files written by threads: " & $files
    var grown = 0
    for i in 0 .. 3:
      if big[i].len == 24 shl 20 and big[i][^1] == byte(i + 1): inc grown
    check grown == 4, "memory grown by threads: " & $grown & " x 24 MB"
    var s: Thread[int]
    createThread(s, sleeper, 120)
    joinThread(s)
    let slept = parseInt(chan.recv().split(' ')[1])
    check slept >= 100, "a thread sleeps: " & $slept & " ms"
    var w: Thread[int]
    createThread(w, waiter, 1)
    sleep(30)                                    # (no sleep on the page's thread: back at once)
    acquire(lock)
    total = 1_000_000
    broadcast(wake)
    release(lock)
    joinThread(w)
    check chan.recv() == "woken 1", "a condition: a waiting thread woken"
    var st: Thread[int]
    createThread(st, streamer, 0)
    joinThread(st)
    let sv = chan.recv().split(' ')
    check sv[0] == "streamed" and sv[1] == "200" and sv[4] == "true" and sv[5] == "1",
          "httpRequest(onChunk) in a thread: the body as it comes, " & sv[2] & " bytes in " & sv[3] &
          " pieces; false stops it (" & sv.join(" ") & ")"
    let pic = newBitmap(7, 5)
    for i in 0 ..< pic.px.len: pic.px[i] = 0xFF2060A0'u32
    pic.px[^1] = 0x80C08020'u32
    writeFile("/tmp/pic.png", encodePng(pic))
    let flat = newBitmap(16, 16)
    for i in 0 ..< flat.px.len: flat.px[i] = 0xFF3070B0'u32
    writeFile("/tmp/pic.jpg", encodeJpeg(flat, quality = 95, chroma420 = true))
    var dt: Thread[int]
    createThread(dt, decoder, 0)
    joinThread(dt)
    let dv = chan.recv()
    let dw = dv.split(' ')
    proc near(h: string; want: uint32): bool =
      let v = uint32(parseHexInt(h))
      for k in 0 .. 3:
        if abs(int((v shr (8 * k)) and 255) - int((want shr (8 * k)) and 255)) > 3: return false
      true
    check dw.len == 9 and dw[1 .. 4] == @["7", "5", "FF2060A0", "80C08020"] and dw[5] == "16" and
          near(dw[7], 0xFF3070B0'u32) and near(dw[8], 0xFF3070B0'u32),
          "pictures decoded by the browser for a thread (PNG with its alpha, JPEG from YUV): " & dv
    var sums: array[64, int]
    parallelFor(64, proc (lo, hi: int) =
      for i in lo ..< hi:
        var x = 0
        for k in 0 ..< 200_000: x += (k * i) mod 7
        sums[i] = x)
    var ok = true
    for i in 0 ..< 64:
      var x = 0
      for k in 0 ..< 200_000: x += (k * i) mod 7
      if sums[i] != x: ok = false
    check ok, "parallelFor on " & $threadCount() & " threads"
    echo "THREADS DONE ", threadCount()
  else:
    echo "THREADS NONE"

main()
