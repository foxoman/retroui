## (included by livevideo) Android: MediaCodec through the NDK (libmediandk.so), with no Java between a packet and the chip.
## One thread gives it the packets, one takes its pictures: those go by themselves into the Surface of the kit's texture
## (`videotexture.videoSurface`: OpenGL ES, or Vulkan with `setVulkanVideo`), the newest of them alone. Frames drawn by the
## processor have them as pixels. Asked for in its low-latency mode (Android 11 on, and the makers' own switches, which the
## others do not mind); a decoder that will not start so is asked again with less.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

type
  McInfo {.bycopy.} = object
    offset, size: int32
    us: int64
    flags: uint32
  Run = object
    ## (a codec that runs, and the thread that takes its pictures)
    codec: pointer
    sh: ptr Shared
    w, h: int
    window: bool
    stop, dead: bool
    thread: Thread[ptr Run]

var
  mcState = 0
  mcNew: proc (mime: cstring): pointer {.cdecl, gcsafe, raises: [].}
  mcConfigure: proc (c, f, window, crypto: pointer; flags: uint32): int32 {.cdecl, gcsafe, raises: [].}
  mcStart, mcStop, mcDelete: proc (c: pointer): int32 {.cdecl, gcsafe, raises: [].}
  mcIn, mcOut: proc (c: pointer; idx: csize_t; size: ptr csize_t): ptr UncheckedArray[byte] {.cdecl, gcsafe, raises: [].}
  mcTakeIn: proc (c: pointer; us: int64): int {.cdecl, gcsafe, raises: [].}
  mcQueue: proc (c: pointer; idx: csize_t; at: clong; n: csize_t; us: uint64; flags: uint32): int32 {.cdecl, gcsafe, raises: [].}
  mcTakeOut: proc (c: pointer; info: ptr McInfo; us: int64): int {.cdecl, gcsafe, raises: [].}
  mcFormat: proc (c: pointer): pointer {.cdecl, gcsafe, raises: [].}
  mcRelease: proc (c: pointer; idx: csize_t; render: bool): int32 {.cdecl, gcsafe, raises: [].}
  mcSurface: proc (c, window: pointer): int32 {.cdecl, gcsafe, raises: [].}
  mcName: proc (c: pointer; name: ptr cstring): int32 {.cdecl, gcsafe, raises: [].}     # (Android 9 on)
  mcNameFree: proc (c: pointer; name: cstring) {.cdecl, gcsafe, raises: [].}
  mfNew: proc (): pointer {.cdecl, gcsafe, raises: [].}
  mfDelete: proc (f: pointer): int32 {.cdecl, gcsafe, raises: [].}
  mfInt: proc (f: pointer; key: cstring; v: int32) {.cdecl, gcsafe, raises: [].}
  mfText: proc (f: pointer; key, v: cstring) {.cdecl, gcsafe, raises: [].}
  mfGet: proc (f: pointer; key: cstring; v: ptr int32): bool {.cdecl, gcsafe, raises: [].}
  winRelease: proc (w: pointer) {.cdecl, gcsafe, raises: [].}

proc urSurfaceWindow(key: cstring; n: cint): pointer {.importc: "uirelays_surface_window", cdecl.}

const Mimes: array[LiveCodec, cstring] = [cstring"video/avc", "video/hevc"]

proc loadMc(): bool =
  if mcState == 0:
    mcState = -1
    let lib = loadLib("libmediandk.so")
    let os = loadLib("libandroid.so")
    if lib == nil or os == nil: return false
    template get(lib, v, name: untyped) =
      v = cast[typeof(v)](lib.symAddr(name))
      if v == nil: return false
    get(lib, mcNew, "AMediaCodec_createDecoderByType")
    get(lib, mcConfigure, "AMediaCodec_configure")
    get(lib, mcStart, "AMediaCodec_start")
    get(lib, mcStop, "AMediaCodec_stop")
    get(lib, mcDelete, "AMediaCodec_delete")
    get(lib, mcIn, "AMediaCodec_getInputBuffer")
    get(lib, mcOut, "AMediaCodec_getOutputBuffer")
    get(lib, mcTakeIn, "AMediaCodec_dequeueInputBuffer")
    get(lib, mcQueue, "AMediaCodec_queueInputBuffer")
    get(lib, mcTakeOut, "AMediaCodec_dequeueOutputBuffer")
    get(lib, mcFormat, "AMediaCodec_getOutputFormat")
    get(lib, mcRelease, "AMediaCodec_releaseOutputBuffer")
    get(lib, mcSurface, "AMediaCodec_setOutputSurface")
    get(lib, mfNew, "AMediaFormat_new")
    get(lib, mfDelete, "AMediaFormat_delete")
    get(lib, mfInt, "AMediaFormat_setInt32")
    get(lib, mfText, "AMediaFormat_setString")
    get(lib, mfGet, "AMediaFormat_getInt32")
    get(os, winRelease, "ANativeWindow_release")
    mcName = cast[typeof(mcName)](lib.symAddr("AMediaCodec_getName"))
    mcNameFree = cast[typeof(mcNameFree)](lib.symAddr("AMediaCodec_releaseName"))
    mcState = 1
  mcState == 1

var mcThere: array[LiveCodec, int]      # (0 not asked, 1, -1)

proc sysReady(codec: LiveCodec): bool =
  if not loadMc(): return false
  if mcThere[codec] == 0:
    let c = mcNew(Mimes[codec])
    mcThere[codec] = if c != nil: 1 else: -1
    if c != nil: discard mcDelete(c)
  mcThere[codec] == 1

proc planar(d: ptr UncheckedArray[uint32]; w, h: int; y: ptr UncheckedArray[byte]; yRow: int; u, v: ptr UncheckedArray[byte];
            cRow: int; bt709, full: bool) =
  ## (a picture of three planes: its colors put two and two, a row at a time)
  var pair: array[4096, byte]
  for row in countup(0, h - 1, 2):
    for x in 0 ..< min(pair.len div 2, (w + 1) div 2):
      pair[x * 2] = u[row div 2 * cRow + x]
      pair[x * 2 + 1] = v[row div 2 * cRow + x]
    nv12(cast[ptr UncheckedArray[uint32]](addr d[row * w]), w, min(2, h - row), cast[ptr UncheckedArray[byte]](addr y[row * yRow]),
         yRow, cast[ptr UncheckedArray[byte]](addr pair[0]), 0, bt709, full)

proc takeOut(r: ptr Run) {.thread.} =
  ## (the thread that takes a codec's pictures as they are made, and shows the newest)
  var info: McInfo
  var stride, slice, format, standard, span = 0'i32
  while not atomicLoadN(addr r.stop, ATOMIC_ACQUIRE):
    var i = mcTakeOut(r.codec, addr info, 20_000)
    if i == -2:
      # (the pictures' layout, said before the first and when it changes)
      let f = mcFormat(r.codec)
      if f != nil:
        discard mfGet(f, "stride", addr stride)
        discard mfGet(f, "slice-height", addr slice)
        discard mfGet(f, "color-format", addr format)
        discard mfGet(f, "color-standard", addr standard)
        discard mfGet(f, "color-range", addr span)
        discard mfDelete(f)
      continue
    if i == -1 or i == -3: continue
    if i < 0:
      atomicStoreN(addr r.dead, true, ATOMIC_RELEASE)
      locked r.sh:
        r.sh.wantKey = true
      interruptWaitEvent()
      return
    # (later ones there already: those alone matter)
    while true:
      var later: McInfo
      let k = mcTakeOut(r.codec, addr later, 0)
      if k < 0: break
      discard mcRelease(r.codec, csize_t(i), false)
      locked r.sh: inc r.sh.pictures
      i = k
      info = later
    let n = info.us div 1000
    if r.window:
      discard mcRelease(r.codec, csize_t(i), true)
      locked r.sh:
        r.sh.outW = r.w
        r.sh.outH = r.h
        told(r.sh, n)
      interruptWaitEvent()
      continue
    var size: csize_t
    let b = mcOut(r.codec, csize_t(i), addr size)
    let row = if stride > 0: int(stride) else: r.w
    let rows = if slice > 0: int(slice) else: r.h
    let at = cast[ptr UncheckedArray[byte]](cast[uint](b) + uint(max(0'i32, info.offset)))
    let whole = b != nil and int(size) - int(info.offset) >= row * rows + row * (r.h div 2 - 1) div (if format == 19: 2 else: 1)
    if whole and row >= r.w and rows >= r.h:
      let d = backFor(r.sh, r.w, r.h)
      let hd = if standard > 0: standard == 1 else: r.h >= 720
      if format == 19:
        let cRow = row div 2
        let u = cast[ptr UncheckedArray[byte]](addr at[row * rows])
        planar(d, r.w, r.h, at, row, u, cast[ptr UncheckedArray[byte]](addr u[cRow * (rows div 2)]), cRow, hd, span == 1)
      else: nv12(d, r.w, r.h, at, row, cast[ptr UncheckedArray[byte]](addr at[row * rows]), row, hd, span == 1)
      deliver(r.sh, n)
    discard mcRelease(r.codec, csize_t(i), false)

proc stopRun(r: ptr Run) =
  if r == nil: return
  atomicStoreN(addr r.stop, true, ATOMIC_RELEASE)
  joinThread(r.thread)
  discard mcStop(r.codec)
  discard mcDelete(r.codec)
  c_free(r)

var hintsWork: array[LiveCodec, int] = [3, 3]     # (how much of it this device's decoder took the last time)

proc startRun(sh: ptr Shared; w, h: int; window: pointer): ptr Run =
  ## (a codec for pictures of `w` x `h`, into `window` or -- nil -- as pixels)
  for hints in countdown(hintsWork[sh.codec], 0):
    let c = mcNew(Mimes[sh.codec])
    if c == nil: return nil
    let f = mfNew()
    mfText(f, "mime", Mimes[sh.codec])
    mfInt(f, "width", int32(w))
    mfInt(f, "height", int32(h))
    mfInt(f, "max-input-size", int32(max(1_000_000, w * h)))
    if window == nil: mfInt(f, "color-format", 21)
    if hints >= 1:
      mfInt(f, "low-latency", 1)
      mfInt(f, "priority", 0)
    if hints >= 2: mfInt(f, "operating-rate", 32767)
    if hints >= 3:
      # (the makers' own, from before Android had one: each knows its own and passes by the others')
      mfInt(f, "vendor.qti-ext-dec-low-latency.enable", 1)
      mfInt(f, "vendor.qti-ext-dec-picture-order.enable", 1)
      mfInt(f, "vendor.hisi-ext-low-latency-video-dec.video-scene-for-low-latency-req", 1)
      mfInt(f, "vendor.hisi-ext-low-latency-video-dec.video-scene-for-low-latency-rdy", -1)
      mfInt(f, "vendor.rtc-ext-dec-low-latency.enable", 1)
      mfInt(f, "vendor.low-latency.enable", 1)
      mfInt(f, "vdec-lowlatency", 1)
    let ok = mcConfigure(c, f, window, nil, 0) == 0 and mcStart(c) == 0
    discard mfDelete(f)
    if not ok:
      discard mcDelete(c)
      continue
    result = cast[ptr Run](c_malloc(csize_t(sizeof(Run))))
    zeroMem(result, sizeof(Run))
    result.codec = c
    result.sh = sh
    result.w = w
    result.h = h
    result.window = window != nil
    hintsWork[sh.codec] = hints
    if not startThread(result.thread, takeOut, result):
      discard mcStop(c)
      discard mcDelete(c)
      c_free(result)
      return nil
    var name: cstring
    if mcName != nil and mcName(c, addr name) == 0 and name != nil:
      locked sh: put(sh.name, name)
      if mcNameFree != nil: mcNameFree(c, name)
    else:
      locked sh: put(sh.name, "MediaCodec")
    return

proc giveIn(sh: ptr Shared) {.thread.} =
  ## (the thread that gives the packets, and has the codec)
  var r: ptr Run
  var window: pointer
  var turn, failures = 0
  while true:
    var p: ptr Packet
    acquire(sh.lock)
    while not sh.stop and (sh.first == nil or not (sh.cpu or sh.window != nil)): wait(sh.cond, sh.lock)
    let stop = sh.stop
    if not stop:
      p = sh.first
      sh.first = p.next
      if sh.first == nil: sh.last = nil
      dec sh.waiting
    let (newTurn, newWindow, cpu) = (sh.windowTurn, sh.window, sh.cpu)
    sh.usedTurn = newTurn
    release(sh.lock)
    if stop: break
    if newTurn != turn:
      # (another Surface, or none any more: the codec goes on in it, or begins again)
      if r != nil and r.window and newWindow != nil and not cpu and mcSurface(r.codec, newWindow) == 0: discard
      elif r != nil:
        stopRun(r)
        r = nil
      if window != nil: winRelease(window)
      window = newWindow
      turn = newTurn
    if r != nil and atomicLoadN(addr r.dead, ATOMIC_ACQUIRE):
      stopRun(r)
      r = nil
      inc failures
    if p.key:
      let (w, h) = liveVideoSize(sh.codec, p.bytes.toOpenArray(0, p.len - 1))
      if w > 0 and (r == nil or r.w != w or r.h != h):
        if r != nil: stopRun(r)
        r = startRun(sh, w, h, (if cpu: nil else: window))
        if r == nil: inc failures
    var given = false
    if r != nil:
      while not atomicLoadN(addr sh.stop, ATOMIC_ACQUIRE) and not atomicLoadN(addr r.dead, ATOMIC_ACQUIRE):
        let i = mcTakeIn(r.codec, 10_000)
        if i == -1: continue
        if i < 0: break
        var size: csize_t
        let b = mcIn(r.codec, csize_t(i), addr size)
        if b != nil and int(size) >= p.len:
          copyMem(b, p.bytes, p.len)
          given = mcQueue(r.codec, csize_t(i), 0, csize_t(p.len), uint64(p.n) * 1000, 0) == 0
        else: discard mcQueue(r.codec, csize_t(i), 0, 0, uint64(p.n) * 1000, 0)
        break
      if given and failures > 0 and p.key: dec failures
    c_free(p)
    if not given:
      locked sh: sh.wantKey = true
      if failures >= 4:
        fail(sh, (if sh.codec == lcH264: cstring"The system's H.264 decoder does not take this video."
                  else: cstring"The system's H.265 decoder does not take this video."))
        break
  stopRun(r)
  if window != nil: winRelease(window)

proc sysOpen(v: LiveVideo) =
  if not sysReady(v.sh.codec):
    put(v.sh.error, if v.sh.codec == lcH264: cstring"This device has no H.264 decoder."
                    else: cstring"This device has no H.265 decoder.")
    return
  v.thread = cast[ptr Thread[ptr Shared]](allocShared0(sizeof(Thread[ptr Shared])))
  if not startThread(v.thread[], giveIn, v.sh):
    deallocShared(v.thread)
    v.thread = nil
    put(v.sh.error, "The system gave no thread for the video.")

proc sysPush(v: LiveVideo; head: int; p: ptr UncheckedArray[byte]; len: int; key: bool; n: int64): bool =
  # (what waits for a window that is not there yet is not wanted once a key picture comes)
  givePacket(v, head, p, len, key, n, alone = v.sh.window == nil and not v.sh.cpu)

proc sysLevel(v: LiveVideo): int = startingLevel(v)

proc toPixels(v: LiveVideo) =
  ## (the pictures wanted as pixels from here on)
  locked v.sh:
    if not v.sh.cpu:
      v.sh.cpu = true
      if v.sh.window != nil and v.sh.usedTurn != v.sh.windowTurn: winRelease(v.sh.window)
      if v.sh.window != nil: v.sh.wantKey = true
      v.sh.window = nil
      inc v.sh.windowTurn
    signal(v.sh.cond)

proc sysDraw(v: LiveVideo; r: Rect): bool =
  ## (the picture from the GPU's texture, its Surface given to the decoder; false: frames are drawn by the processor)
  let sh = v.sh
  if not drawnWithGpu():
    toPixels(v)
    return false
  if sh.cpu:
    # (drawn with the GPU again: its texture from the next key picture on)
    locked sh:
      sh.cpu = false
      sh.wantKey = sh.fed > 0
  result = true
  if not videoSurface(v.key, r): return
  let turn = try: parseInt(systemCall("media.texTurn", v.key)) except ValueError: 0
  if turn != v.sizeTurn and turn > 0:
    let w = urSurfaceWindow(cstring(v.key), cint(v.key.len))
    if w != nil:
      locked sh:
        if sh.window != nil and sh.usedTurn != sh.windowTurn: winRelease(sh.window)     # (one no thread took)
        if v.sizeTurn > 0 and sh.pictures > 0: sh.wantKey = true
        sh.window = w
        inc sh.windowTurn
        signal(sh.cond)
      v.sizeTurn = turn
  locked sh: sh.shown = sh.got
  if sh.outW > 0 and (sh.outW != v.toldW or sh.outH != v.toldH):
    v.toldW = sh.outW
    v.toldH = sh.outH
    discard systemCall("media.texSize", v.key & "\t" & $v.toldW & "\t" & $v.toldH)

proc sysTend(v: LiveVideo) =
  ## (an app that takes the pictures itself: as pixels)
  if v.sizeTurn == 0: toPixels(v)

proc sysShut(v: LiveVideo) =
  if v.thread != nil:
    acquire(v.sh.lock)
    broadcast(v.sh.cond)
    release(v.sh.lock)
    joinThread(v.thread[])
    deallocShared(v.thread)
    v.thread = nil
  if v.sh.window != nil and v.sh.usedTurn != v.sh.windowTurn: winRelease(v.sh.window)
  v.sh.window = nil
  if v.sizeTurn > 0: closeVideoTexture(v.key)
