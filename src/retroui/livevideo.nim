## Live video as it comes (0.99.63): H.264 and H.265 packets from a socket, decoded by the system's own decoder --
## the graphics chip's where there is one -- and drawn a moment later. For a remote desktop, a phone's screen on a
## computer, a camera over the network, a game streamed: where a tenth of a second is late. A film, or a stream with an
## address, is `videoView`'s: a player keeps seconds of it ready, and this keeps nothing.
##
## ============  ==============================================================
## System        Decoded by
## ============  ==============================================================
## Android app   MediaCodec in its low-latency mode, the chip's own switches
##               for it too; into the GPU's texture, no copy
## Windows       Media Foundation, on Direct3D 11 where the chip decodes
## macOS, iOS    VideoToolbox
## Linux, BSD    GStreamer: VA-API, NVIDIA's, V4L2, else the processor
## Web page      the browser's WebCodecs
## ============  ==============================================================
##
## Nothing is linked: each system's library is loaded the first time, and `liveVideoReady` says whether it is there (H.265
## wants an extension on some Windows and a newer chip on others: ask, and have the other side send H.264).
##
## .. code-block:: nim
##   import retroui, retroui/livevideo
##   let screen = openLiveVideo(lcH264)
##   screen.onNeedKey = proc () {.gcsafe.} = askForKeyFrame()      # (your protocol's)
##   # in the thread that reads the socket, one picture a packet:
##   screen.feed(packet)
##   # in the window:
##   app "Far away", 1280, 800:
##     let r = liveView(screen)                  # where the picture is: what a click is on is
##     # (ui.mx - r.x) * screen.width div r.w   # measured from it
##
## **Only the newest picture is shown**, and nothing waits behind it. When more than `behind` packets wait for the decoder,
## the packets after them are let go of until the next key picture, which `onNeedKey` asks the sender for; so does the first
## packet of a stream joined in its middle, and `waitForKey` -- call it when the network lost a packet.
##
## A packet is one picture as the encoder gives it: NAL units after start codes (Annex B). The parameter sets (SPS, PPS,
## VPS) may be in the key picture's packet or come in one of their own before it. An encoder that never holds a picture
## back (x264's `zerolatency`, no B-pictures) is what makes this quick: a decoder cannot show what it was not sent.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[monotimes, math]
from system/ansi_c import c_malloc, c_free       # (the system's own: a decoder's thread is not Nim's, and has no heap of its)
import gfx, core
from widgets import ellipsize
import uirelays/target
when defined(wasm):
  import std/strutils
  import uirelays/services
else:
  import std/locks
  from uirelays/input import interruptWaitEvent
  when compileOption("threads"):
    import std/typedthreads
    import threadstart
when androidApp:
  import videotexture
  from std/strutils import parseInt
  from uirelays/services import systemCall
when androidApp or defined(macosx) or defined(ios): import std/dynlib

type
  LiveCodec* = enum
    ## What a live video's packets are packed with.
    lcH264               ## H.264 (AVC): every system decodes it
    lcH265               ## H.265 (HEVC): smaller for the same picture, where the system has it (`liveVideoReady`)

const
  Numbers = 256          # (the last so many packets: when each was fed, and its tag)
  SetsMost = 8192
  here = defined(wasm) or compileOption("threads")
  windowHere = defined(windows) and not androidApp
  appleHere = (defined(macosx) or defined(ios)) and not androidApp
  gstHere = not (defined(wasm) or androidApp or windowHere or appleHere)
  queued = androidApp or windowHere       # (packets wait here for a thread of the kit's; else the system keeps them)

type
  Packet = object
    ## (one waiting for the decoder's thread, in the system's memory)
    next: ptr Packet
    n: int64
    len: int
    key: bool
  Shared = object
    ## What the threads see of a live video: the one that feeds it, the decoder's, the one that draws.
    when not defined(wasm):
      lock: Lock
      cond: Cond
    codec: LiveCodec
    first, last: ptr Packet
    waiting: int
    stop, failed, wantKey: bool
    # the pictures: one being written, the newest whole one, the one being shown
    px: array[3, ptr UncheckedArray[uint32]]
    cap, w, h: array[3, int]
    back, ready, front: int
    fresh: bool
    fed, got, shown: int64        # (the packets' numbers: the last fed, decoded, shown)
    pictures, dropped: int
    fedAt, tags: array[Numbers, int64]
    delay: float                  # (ms from fed to decoded, smoothed)
    outW, outH: int               # (the newest picture's size)
    error: array[160, char]
    name: array[96, char]
    # the system's
    dev, dev2, dev3: pointer
    window: pointer
    windowTurn, usedTurn: int
    cpu: bool
  Held = object
    ## (what the threads share, freed when the last one who holds the live video lets go of it)
    at: ptr Shared
  LiveVideo* = ref object
    ## A live video, open (`openLiveVideo`).
    held: Held
    frame: Bitmap
    sets: array[SetsMost, byte]   # (the last parameter sets that came)
    setsLen: int
    setsNew, needSets, needKey: bool
    askedAt: int64
    behind*: int                  ## this many packets waiting for the decoder is too late: what comes is let go of until a
                                  ## key picture (8: an eighth of a second at 60 a second)
    onNeedKey*: proc () {.gcsafe.}   ## the sender is wanted to send a key picture: called where `feed` is, at most every
                                  ## 300 ms until one comes
    sizeW, sizeH: int             # (what the parameter sets say)
    key: string
    closed: bool
    when appleHere:
      setsSum: uint64               # (of the parameter sets the session was made from)
      refused: int
    when androidApp:
      sizeTurn, toldW, toldH: int   # (which Surface the decoder has; the size its Java side was told)
    when here and not defined(wasm):
      thread: ptr Thread[ptr Shared]
  LiveStats* = object
    ## How a live video does (`stats`).
    fed*: int                     ## packets given to the decoder
    decoded*: int                 ## pictures it gave
    dropped*: int                 ## packets let go of: waiting for a key picture, or behind
    waiting*: int                 ## packets in the decoder's queue now
    delayMs*: float               ## from `feed` to the picture decoded, the mean of the last ones

proc `=copy`(a: var Held; b: Held) {.error.}
proc `=destroy`(h: Held) =
  if h.at == nil: return
  for p in h.at.px:
    if p != nil: c_free(p)
  when not defined(wasm):
    deinitLock h.at.lock
    deinitCond h.at.cond
  deallocShared(h.at)

template sh(v: LiveVideo): ptr Shared = v.held.at

# ---- the packets: what is in one -------------------------------------------------------------------

type Found = object
  picture, key, sets, first: bool   # (`first`: an SPS or a VPS, not a PPS alone)

iterator nals(p: ptr UncheckedArray[byte]; len: int): tuple[at, n, start: int] =
  ## (each NAL unit: its first byte, its length, where its start code begins)
  var i = 0
  var at, start = -1
  while true:
    # (the next 0 0 1)
    var k = i
    while k + 2 < len and not (p[k + 2] <= 1 and p[k] == 0 and p[k + 1] == 0 and p[k + 2] == 1):
      k += (if p[k + 2] > 1: 3 else: 1)
    let over = k + 2 >= len
    let stop = if over: len else: k
    if at >= 0:
      var e = stop
      if not over:
        while e > at and p[e - 1] == 0: dec e
      if e > at: yield (at, e - at, start)
    if over: break
    start = if k > 0 and p[k - 1] == 0: k - 1 else: k
    at = k + 3
    i = at

proc kindOf(codec: LiveCodec; b: byte): int {.inline.} =
  if codec == lcH264: int(b and 31) else: int(b shr 1 and 63)

proc look(codec: LiveCodec; p: ptr UncheckedArray[byte]; len: int): Found =
  for (at, n, start) in nals(p, len):
    let k = kindOf(codec, p[at])
    if codec == lcH264:
      case k
      of 1 .. 5:
        result.picture = true
        if k == 5: result.key = true
      of 7: (result.sets = true; result.first = true)
      of 8: result.sets = true
      else: discard
    else:
      case k
      of 0 .. 31:
        result.picture = true
        if k in 16 .. 21: result.key = true
      of 32, 33: (result.sets = true; result.first = true)
      of 34: result.sets = true
      else: discard
    # (the slices of a picture are the rest of the packet: nothing more to learn from them)
    if result.picture: break
  # (a stream that refreshes a part of each picture has no whole key picture: where it may be joined its sets are)
  if result.picture and result.first: result.key = true

type Bits = object
  p: ptr UncheckedArray[byte]
  n, at, zeros, left: int
  cur: uint32

proc bit(b: var Bits): int =
  if b.left == 0:
    if b.at < b.n and b.zeros >= 2 and b.p[b.at] == 3:      # (an emulation byte)
      inc b.at
      b.zeros = 0
    b.cur = if b.at < b.n: uint32(b.p[b.at]) else: 0
    b.zeros = if b.cur == 0: b.zeros + 1 else: 0
    inc b.at
    b.left = 8
  dec b.left
  int(b.cur shr b.left and 1)

proc bits(b: var Bits; n: int): int =
  for _ in 1 .. n: result = (result shl 1 or b.bit()) and 0x7FFF_FFFF

proc ue(b: var Bits): int =
  var z = 0
  while b.bit() == 0 and z < 31 and b.at <= b.n + 4: inc z
  (1 shl z) - 1 + b.bits(z)

proc se(b: var Bits): int =
  let v = b.ue()
  if (v and 1) == 1: (v + 1) div 2 else: -(v div 2)

proc sizeOf264(p: ptr UncheckedArray[byte]; n: int): tuple[w, h: int] =
  ## (an SPS's picture, as shown)
  var b = Bits(p: p, n: n, at: 1)
  let profile = b.bits(8)
  discard b.bits(16)
  discard b.ue()
  var chroma = 1
  if profile in [100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135]:
    chroma = b.ue()
    if chroma == 3: discard b.bit()
    discard b.ue()
    discard b.ue()
    discard b.bit()
    if b.bit() == 1:
      for i in 0 ..< (if chroma != 3: 8 else: 12):
        if b.bit() == 1:
          var last, next = 8
          for j in 0 ..< (if i < 6: 16 else: 64):
            if next != 0: next = (last + b.se() + 256) and 255
            if next != 0: last = next
  discard b.ue()
  let order = b.ue()
  if order == 0: discard b.ue()
  elif order == 1:
    discard b.bit()
    discard b.se()
    discard b.se()
    for _ in 1 .. min(255, b.ue()): discard b.se()
  discard b.ue()
  discard b.bit()
  let mw = b.ue() + 1
  let mh = b.ue() + 1
  let whole = b.bit()
  if whole == 0: discard b.bit()
  discard b.bit()
  var l, r, t, d = 0
  if b.bit() == 1:
    l = b.ue()
    r = b.ue()
    t = b.ue()
    d = b.ue()
  let ux = if chroma in 1 .. 2: 2 else: 1
  let uy = (if chroma == 1: 2 else: 1) * (2 - whole)
  (mw * 16 - (l + r) * ux, mh * 16 * (2 - whole) - (t + d) * uy)

proc sizeOf265(p: ptr UncheckedArray[byte]; n: int): tuple[w, h: int] =
  var b = Bits(p: p, n: n, at: 2)
  discard b.bits(4)
  let layers = b.bits(3)
  discard b.bit()
  discard b.bits(8)
  discard b.bits(32)
  discard b.bits(24)
  discard b.bits(24)
  discard b.bits(8)
  var has: array[8, tuple[p, l: int]]
  for i in 0 ..< layers: has[i] = (b.bit(), b.bit())
  if layers > 0:
    for i in layers ..< 8: discard b.bits(2)
  for i in 0 ..< layers:
    if has[i].p == 1:
      for _ in 1 .. 11: discard b.bits(8)
    if has[i].l == 1: discard b.bits(8)
  discard b.ue()
  let chroma = b.ue()
  if chroma == 3: discard b.bit()
  var w = b.ue()
  var h = b.ue()
  if b.bit() == 1:
    let l = b.ue()
    let r = b.ue()
    let t = b.ue()
    let d = b.ue()
    w -= (l + r) * (if chroma in 1 .. 2: 2 else: 1)
    h -= (t + d) * (if chroma == 1: 2 else: 1)
  (w, h)

proc liveVideoSize*(codec: LiveCodec; packet: openArray[byte]): tuple[w, h: int] =
  ## How big the pictures are, as the parameter sets in `packet` say; (0, 0) when it has none.
  if packet.len == 0: return
  let p = cast[ptr UncheckedArray[byte]](unsafeAddr packet[0])
  var size = (w: 0, h: 0)
  for (at, n, start) in nals(p, packet.len):
    let sps = cast[ptr UncheckedArray[byte]](addr p[at])
    if codec == lcH264 and kindOf(codec, p[at]) == 7 and n > 4: size = sizeOf264(sps, n)
    elif codec == lcH265 and kindOf(codec, p[at]) == 33 and n > 14: size = sizeOf265(sps, n)
  if size.w in 1 .. 16384 and size.h in 1 .. 16384: size else: (0, 0)

iterator livePackets*(codec: LiveCodec; stream: string): Slice[int] =
  ## A whole stream of start codes and NAL units -- a `.h264` file, a pipe's -- a picture at a time: where each packet for
  ## `feed` is in it. (A protocol that says how long each packet is needs none of this.)
  if stream.len > 0:
    let p = cast[ptr UncheckedArray[byte]](unsafeAddr stream[0])
    var first = -1
    var drawn = false
    for (at, n, start) in nals(p, stream.len):
      let k = kindOf(codec, p[at])
      let picture = if codec == lcH264: k in 1 .. 5 else: k <= 31
      # (a picture's first slice says it is of its first block: a one in the first bit after its head)
      let head = if codec == lcH264: 1 else: 2
      let begins = if picture: n > head and (p[at + head] and 0x80) != 0
                   else: (if codec == lcH264: k in 6 .. 9 else: k in 32 .. 35 or k == 39)
      if first < 0: first = start
      elif drawn and begins:
        yield first ..< start
        first = start
        drawn = false
      if picture: drawn = true
    if first >= 0: yield first ..< stream.len

# ---- what the threads share ---------------------------------------------------------------------------

template locked(sh: ptr Shared; body: untyped) =
  when defined(wasm): body
  else:
    acquire(sh.lock)
    try: body
    finally: release(sh.lock)

proc put(a: var openArray[char]; s: cstring) =
  var i = 0
  while s != nil and s[i] != '\0' and i < a.high:
    a[i] = s[i]
    inc i
  a[i] = '\0'

proc nowNs(): int64 {.inline.} = getMonoTime().ticks

when not defined(wasm):
  proc fail(sh: ptr Shared; why: cstring) {.used.} =
    locked sh:
      if not sh.failed:
        sh.failed = true
        put(sh.error, why)
    interruptWaitEvent()

proc told(sh: ptr Shared; n: int64) {.used.} =
  ## (packet `n` is a picture: counted, its time; under the lock)
  sh.got = n
  inc sh.pictures
  let ms = float(nowNs() - sh.fedAt[int(n mod Numbers)]) / 1e6
  sh.delay = if sh.pictures <= 1: ms else: sh.delay * 0.9 + ms * 0.1

proc backFor(sh: ptr Shared; w, h: int): ptr UncheckedArray[uint32] {.used.} =
  ## (where the next picture is written, by the one thread that writes them)
  let b = sh.back
  if sh.cap[b] < w * h:
    if sh.px[b] != nil: c_free(sh.px[b])
    sh.px[b] = cast[ptr UncheckedArray[uint32]](c_malloc(csize_t(w * h * 4)))
    sh.cap[b] = w * h
  sh.w[b] = w
  sh.h[b] = h
  sh.px[b]

proc deliver(sh: ptr Shared; n: int64) {.used.} =
  ## (the picture written is whole: the newest now)
  locked sh:
    swap(sh.back, sh.ready)
    sh.fresh = true
    sh.outW = sh.w[sh.ready]
    sh.outH = sh.h[sh.ready]
    told(sh, n)
  when not defined(wasm): interruptWaitEvent()

when queued:
  proc takePacket(sh: ptr Shared): ptr Packet {.used.} =
    ## (the next one, waited for; nil: the end)
    acquire(sh.lock)
    while sh.first == nil and not sh.stop: wait(sh.cond, sh.lock)
    if not sh.stop:
      result = sh.first
      sh.first = result.next
      if sh.first == nil: sh.last = nil
      dec sh.waiting
    release(sh.lock)

  proc bytes(p: ptr Packet): ptr UncheckedArray[byte] {.inline.} =
    cast[ptr UncheckedArray[byte]](cast[uint](p) + uint(sizeof(Packet)))

  proc clearWaiting(sh: ptr Shared) =
    # (under the lock)
    while sh.first != nil:
      let p = sh.first
      sh.first = p.next
      c_free(p)
    sh.last = nil
    sh.waiting = 0

  proc givePacket(v: LiveVideo; head: int; p: ptr UncheckedArray[byte]; len: int; key: bool; n: int64; alone = false): bool =
    ## (copied for the decoder's thread. A key picture stands for itself: what waits before it, late already, is let go of)
    let sh = v.held.at
    let q = cast[ptr Packet](c_malloc(csize_t(sizeof(Packet) + head + len)))
    if q == nil: return false
    q[] = Packet(n: n, len: head + len, key: key)
    if head > 0: copyMem(q.bytes, addr v.sets[0], head)
    copyMem(addr q.bytes[head], p, len)
    acquire(sh.lock)
    if key and (alone or sh.waiting >= max(1, v.behind)): clearWaiting(sh)
    if sh.last == nil: sh.first = q else: sh.last.next = q
    sh.last = q
    inc sh.waiting
    signal(sh.cond)
    release(sh.lock)
    true

  proc startingLevel(v: LiveVideo): int =
    ## (how many wait. A decoder that is being started -- a phone's takes a tenth of a second, and longer where its window is
    ## still to come -- catches up with what waits as it begins: the packets of two seconds are not too late for it)
    locked v.held.at:
      result = v.held.at.waiting
      if v.held.at.pictures == 0: result = result div 16

  proc nv12(d: ptr UncheckedArray[uint32]; w, h: int; y: ptr UncheckedArray[byte]; yRow: int; uv: ptr UncheckedArray[byte];
            uvRow: int; bt709, full: bool) =
    ## (a decoder's picture -- a plane of light, one of color at half its size -- as the kit's pixels)
    type Row = ptr UncheckedArray[byte]
    let (ky, kr, kgu, kgv, kb, low) =
      if full:
        if bt709: (16384'i32, 25802'i32, 3069'i32, 7670'i32, 30402'i32, 0'i32) else: (16384'i32, 22970'i32, 5638'i32, 11700'i32, 29032'i32, 0'i32)
      else:
        if bt709: (19077'i32, 29372'i32, 3494'i32, 8731'i32, 34610'i32, 16'i32) else: (19077'i32, 26149'i32, 6419'i32, 13320'i32, 33050'i32, 16'i32)
    {.push checks: off.}
    for row in 0 ..< h:
      let ys = cast[Row](addr y[row * yRow])
      let cs = cast[Row](addr uv[(row shr 1) * uvRow])
      let o = cast[ptr UncheckedArray[uint32]](addr d[row * w])
      for x in 0 ..< w:
        let c = x and not 1
        let u = int32(cs[c]) - 128
        let v = int32(cs[c + 1]) - 128
        let l = (int32(ys[x]) - low) * ky + 8192
        let r = clamp((l + v * kr) shr 14, 0, 255)
        let g = clamp((l - u * kgu - v * kgv) shr 14, 0, 255)
        let b = clamp((l + u * kb) shr 14, 0, 255)
        o[x] = 0xFF000000'u32 or uint32(r) shl 16 or uint32(g) shl 8 or uint32(b)
    {.pop.}

# ---- each system's decoder: ready(codec), open(v), push(v, packet, key), level(v), shut(v), look at its own (tend) ----

when defined(wasm): include livevideo_web
elif not compileOption("threads"):
  proc sysReady(codec: LiveCodec): bool = false
  proc sysOpen(v: LiveVideo) = put(v.sh.error, "Live video needs threads.")
  proc sysPush(v: LiveVideo; head: int; p: ptr UncheckedArray[byte]; len: int; key: bool; n: int64): bool = false
  proc sysLevel(v: LiveVideo): int = 0
  proc sysShut(v: LiveVideo) = discard
  proc sysTend(v: LiveVideo) = discard
elif androidApp: include livevideo_android
elif windowHere: include livevideo_win
elif appleHere: include livevideo_apple
else: include livevideo_gst

# ---- the app's side ---------------------------------------------------------------------------------------

proc liveVideoReady*(codec = lcH264): bool =
  ## This system decodes live `codec` here. In a page the browser answers a moment later: false until it has (ask again in
  ## the next frame), and when it cannot.
  sysReady(codec)

proc close*(v: LiveVideo) =
  ## The decoder stopped and let go of; the last picture with it. What is fed after it is let go of.
  if v == nil or v.closed: return
  v.closed = true
  locked v.sh: v.sh.stop = true
  sysShut(v)
  when queued:
    locked v.sh: clearWaiting(v.sh)
  v.frame = nil

var opened = 0

proc openLiveVideo*(codec = lcH264): LiveVideo =
  ## A decoder for live `codec` packets, ready for `feed`. Its size is the stream's own, and may change while it runs. Where
  ## the system has none `error` says so. `close` it when the stream is over.
  inc opened
  result = LiveVideo(behind: 8, needSets: true, needKey: true, key: "livevideo:" & $opened)
  result.held.at = cast[ptr Shared](allocShared0(sizeof(Shared)))
  result.sh.ready = 1
  result.sh.front = 2
  result.sh.codec = codec
  when not defined(wasm):
    initLock result.sh.lock
    initCond result.sh.cond
  sysOpen(result)
  if result.sh.error[0] != '\0': result.sh.failed = true

proc askKey(v: LiveVideo) =
  let now = nowNs()
  if v.askedAt != 0 and now - v.askedAt < 300_000_000: return
  v.askedAt = now
  if v.onNeedKey != nil: v.onNeedKey()

proc waitForKey*(v: LiveVideo) =
  ## A packet was lost on the way: the pictures made from it would be smeared. What comes is let go of until the next key
  ## picture, which `onNeedKey` asks for. From the thread that feeds.
  if v != nil and not v.closed:
    v.needKey = true
    v.askKey()

proc needsKey*(v: LiveVideo): bool = v != nil and not v.closed and v.needKey
  ## It waits for a key picture: nothing else is decoded before one comes.

proc feed*(v: LiveVideo; packet: openArray[byte]; tag = 0'i64): bool {.discardable.} =
  ## One picture's packet (NAL units after start codes), or the parameter sets alone. From any one thread; it is copied, and
  ## nothing is waited for. `tag`: a number of yours -- the sender's clock, say -- that `shownTag` gives back while this
  ## picture is shown. False when it was let go of: the decoder waits for a key picture, or is not there.
  if v == nil or v.closed or packet.len == 0: return false
  let p = cast[ptr UncheckedArray[byte]](unsafeAddr packet[0])
  let sh = v.held.at
  let f = look(sh.codec, p, packet.len)
  if f.sets:
    # (kept: a decoder made again wants them, and a sender may send them once)
    var most = packet.len
    if f.picture:
      for (at, n, start) in nals(p, packet.len):
        let k = kindOf(sh.codec, p[at])
        if (if sh.codec == lcH264: k in 1 .. 5 else: k <= 31):
          most = start
          break
    let at = if f.first: 0 else: v.setsLen
    if at + most <= SetsMost:
      copyMem(addr v.sets[at], p, most)
      v.setsLen = at + most
    if f.first:
      let (w, h) = liveVideoSize(sh.codec, packet.toOpenArray(0, most - 1))
      if w > 0: (v.sizeW = w; v.sizeH = h)
    v.setsNew = not f.picture
  if not f.picture: return true
  var failed = false
  locked sh:
    failed = sh.failed
    if sh.wantKey:
      sh.wantKey = false
      v.needKey = true
      v.needSets = true
  if failed: return false
  template letGo() =
    locked sh: inc sh.dropped
    v.askKey()
    return false
  if v.needKey and not f.key: letGo()
  if not f.key and sysLevel(v) >= max(1, v.behind):
    v.needKey = true
    letGo()
  let head = if f.key and not f.sets and (v.setsNew or v.needSets): v.setsLen else: 0
  if f.key and v.needSets and not f.sets and head == 0: letGo()
  let n = sh.fed + 1
  sh.fedAt[int(n mod Numbers)] = nowNs()
  sh.tags[int(n mod Numbers)] = tag
  if not sysPush(v, head, p, packet.len, f.key, n):
    v.needKey = true
    letGo()
  locked sh: sh.fed = n
  if f.key:
    v.needKey = false
    v.needSets = false
    v.setsNew = false
    v.askedAt = 0
  true

proc feed*(v: LiveVideo; packet: string; tag = 0'i64): bool {.discardable.} =
  ## The same, its bytes in a string.
  packet.len > 0 and v.feed(packet.toOpenArrayByte(0, packet.high), tag)

proc poll*(v: LiveVideo): bool =
  ## The newest picture taken, for an app that draws it itself (`picture`); false when none is newer than the last. `draw`
  ## and `liveView` do this themselves.
  if v == nil or v.closed: return false
  sysTend(v)
  let sh = v.held.at
  locked sh:
    if sh.fresh:
      swap(sh.front, sh.ready)
      sh.fresh = false
      sh.shown = sh.got
      result = true
  if result:
    let (w, h) = (sh.w[sh.front], sh.h[sh.front])
    if v.frame == nil or v.frame.w != w or v.frame.h != h: v.frame = newBitmap(w, h)
    copyMem(addr v.frame.px[0], sh.px[sh.front], w * h * 4)
    v.frame.opaque = true
    v.frame.changed()

proc draw*(v: LiveVideo; r: Rect): bool {.discardable.} =
  ## The newest picture drawn in `r`, filled by it: under what the app draws after it. False while there is none yet.
  if v == nil or v.closed or r.w <= 0 or r.h <= 0: return false
  when androidApp:
    if sysDraw(v, r): return v.sh.pictures > 0
  discard v.poll()
  if v.frame == nil: return false
  drawBitmap(r, v.frame)
  true

proc width*(v: LiveVideo): int =
  ## The pictures' width, in their own pixels (0 until the stream said it).
  if v == nil: 0 elif v.sh.outW > 0: v.sh.outW else: v.sizeW

proc height*(v: LiveVideo): int =
  ## The pictures' height, in their own pixels (0 until the stream said it).
  if v == nil: 0 elif v.sh.outH > 0: v.sh.outH else: v.sizeH

proc picture*(v: LiveVideo): Bitmap =
  ## The picture shown now, as pixels: to save, to send on (nil: none yet). On an Android phone that draws with the GPU it is
  ## read back from it, some milliseconds: when it is wanted, not in every frame.
  if v == nil or v.closed: return nil
  when androidApp:
    if not v.sh.cpu: return videoPicture(v.key)
  v.frame

proc error*(v: LiveVideo): string =
  ## Why there is no picture and will be none ("" while all is well).
  if v == nil: "" else: $cast[cstring](addr v.sh.error[0])

proc decoder*(v: LiveVideo): string =
  ## What decodes it: "c2.qti.avc.decoder.low_latency", "vah264dec", "VideoToolbox"... ("" until the first key picture).
  if v == nil: "" else: $cast[cstring](addr v.sh.name[0])

proc shownTag*(v: LiveVideo): int64 =
  ## The `tag` the picture shown now was fed with (0: none yet): your clock less this is how late the picture is.
  if v == nil: return 0
  locked v.sh:
    if v.sh.shown > 0: result = v.sh.tags[int(v.sh.shown mod Numbers)]

proc stats*(v: LiveVideo): LiveStats =
  ## How it does: packets fed and let go of, pictures, how long a picture takes.
  if v == nil: return
  locked v.sh:
    result = LiveStats(fed: int(v.sh.fed), decoded: v.sh.pictures, dropped: v.sh.dropped, delayMs: v.sh.delay)
  if not v.closed: result.waiting = sysLevel(v)

proc liveView*(v: LiveVideo; height = -1; w = 0; stretch = false): Rect {.discardable.} =
  ## The live video as large as fits, its shape kept, black beside it; `height` pixels high (-1: the room left). `stretch`:
  ## the whole place filled, the picture's shape given up. Answers where the picture is: a click at `mouseX` is on the far
  ## screen's `(ui.mx - r.x) * v.width div r.w`. Words in its place while nothing came, or when it cannot be.
  let r = place(if w > 0: w else: 0, if height < 0: fillH() else: height, fill = w <= 0)
  result = r
  fill(r, color(0, 0, 0))
  let (vw, vh) = (v.width, v.height)
  if not stretch and vw > 0 and vh > 0:
    let s = min(r.w / vw, r.h / vh)
    let pw = max(1, int(round(float(vw) * s)))
    let ph = max(1, int(round(float(vh) * s)))
    result = rect(r.x + (r.w - pw) div 2, r.y + (r.h - ph) div 2, pw, ph)
  if not v.draw(result):
    let why = v.error
    let line = ellipsize((if why.len > 0: why else: tr("Waiting for the picture...")), r.w - dp(16))
    text(r.x + (r.w - textWidth(line)) div 2, r.y + (r.h - FontH) div 2, line, color(200, 200, 200))
