## (included by livevideo) macOS and iOS: VideoToolbox, the chip's decoder, told that the pictures are wanted as they come.
## A packet is given to it where it is fed; the pictures come back on a thread of its own, where they are copied. The
## parameter sets make its session: a stream that changes its size gets a new one.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

type
  VtTime {.bycopy.} = object
    value: int64
    scale: int32
    flags: uint32
    epoch: int64
  VtTiming {.bycopy.} = object
    duration, pts, dts: VtTime
  VtCallback {.bycopy.} = object
    call: pointer
    user: pointer

var
  vtState = 0
  cfRelease: proc (o: pointer) {.cdecl, gcsafe, raises: [].}
  cfNumber: proc (alloc: pointer; kind: int; v: pointer): pointer {.cdecl, gcsafe, raises: [].}
  cfDict: proc (alloc: pointer; keys, values: ptr pointer; n: int; kc, vc: pointer): pointer {.cdecl, gcsafe, raises: [].}
  cfKeyCalls, cfValueCalls: pointer
  cfTrue: pointer
  vtFormatKey, vtRealTime: pointer
  cmH264: proc (alloc: pointer; n: csize_t; sets: ptr pointer; sizes: ptr csize_t; head: cint; o: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
  cmH265: proc (alloc: pointer; n: csize_t; sets: ptr pointer; sizes: ptr csize_t; head: cint; ext: pointer; o: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
  cmBlock: proc (alloc, mem: pointer; len: csize_t; memAlloc, source: pointer; at, n: csize_t; flags: uint32; o: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
  cmFill: proc (src, blk: pointer; at, n: csize_t): int32 {.cdecl, gcsafe, raises: [].}
  cmSample: proc (alloc, blk, format: pointer; samples, timings: int; timing: ptr VtTiming; sizesN: int; sizes: ptr csize_t;
                  o: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
  vtCreate: proc (alloc, format, spec, attrs: pointer; cb: ptr VtCallback; o: ptr pointer): int32 {.cdecl, gcsafe, raises: [].}
  vtSet: proc (session, key, value: pointer): int32 {.cdecl, gcsafe, raises: [].}
  vtDecode: proc (session, sample: pointer; flags: uint32; frame: pointer; info: ptr uint32): int32 {.cdecl, gcsafe, raises: [].}
  vtWait: proc (session: pointer): int32 {.cdecl, gcsafe, raises: [].}
  vtEnd: proc (session: pointer) {.cdecl, gcsafe, raises: [].}
  vtHas: proc (codec: uint32): uint8 {.cdecl, gcsafe, raises: [].}        # (macOS 10.13, iOS 11 on)
  cvLockIt, cvUnlockIt: proc (b: pointer; flags: uint64): int32 {.cdecl, gcsafe, raises: [].}
  cvBaseOf: proc (b: pointer): pointer {.cdecl, gcsafe, raises: [].}
  cvRowOf, cvWidthOf, cvHeightOf: proc (b: pointer): csize_t {.cdecl, gcsafe, raises: [].}

proc loadVt(): bool =
  if vtState == 0:
    vtState = -1
    const F = "/System/Library/Frameworks/"
    let cf = loadLib(F & "CoreFoundation.framework/CoreFoundation")
    let cm = loadLib(F & "CoreMedia.framework/CoreMedia")
    let cv = loadLib(F & "CoreVideo.framework/CoreVideo")
    let vt = loadLib(F & "VideoToolbox.framework/VideoToolbox")
    if cf == nil or cm == nil or cv == nil or vt == nil: return false
    template get(lib, v, name: untyped) =
      v = cast[typeof(v)](lib.symAddr(name))
      if v == nil: return false
    get(cf, cfRelease, "CFRelease")
    get(cf, cfNumber, "CFNumberCreate")
    get(cf, cfDict, "CFDictionaryCreate")
    get(cf, cfKeyCalls, "kCFTypeDictionaryKeyCallBacks")
    get(cf, cfValueCalls, "kCFTypeDictionaryValueCallBacks")
    get(cm, cmH264, "CMVideoFormatDescriptionCreateFromH264ParameterSets")
    cmH265 = cast[typeof(cmH265)](cm.symAddr("CMVideoFormatDescriptionCreateFromHEVCParameterSets"))
    get(cm, cmBlock, "CMBlockBufferCreateWithMemoryBlock")
    get(cm, cmFill, "CMBlockBufferReplaceDataBytes")
    get(cm, cmSample, "CMSampleBufferCreateReady")
    get(vt, vtCreate, "VTDecompressionSessionCreate")
    get(vt, vtSet, "VTSessionSetProperty")
    get(vt, vtDecode, "VTDecompressionSessionDecodeFrame")
    get(vt, vtWait, "VTDecompressionSessionWaitForAsynchronousFrames")
    get(vt, vtEnd, "VTDecompressionSessionInvalidate")
    vtHas = cast[typeof(vtHas)](vt.symAddr("VTIsHardwareDecodeSupported"))
    get(cv, cvLockIt, "CVPixelBufferLockBaseAddress")
    get(cv, cvUnlockIt, "CVPixelBufferUnlockBaseAddress")
    get(cv, cvBaseOf, "CVPixelBufferGetBaseAddress")
    get(cv, cvRowOf, "CVPixelBufferGetBytesPerRow")
    get(cv, cvWidthOf, "CVPixelBufferGetWidth")
    get(cv, cvHeightOf, "CVPixelBufferGetHeight")
    # (constants: variables that hold a CFString, or kCFBooleanTrue)
    template at(lib, v, name: untyped) =
      let p = cast[ptr pointer](lib.symAddr(name))
      if p == nil: return false
      v = p[]
    at(cf, cfTrue, "kCFBooleanTrue")
    at(cv, vtFormatKey, "kCVPixelBufferPixelFormatTypeKey")
    at(vt, vtRealTime, "kVTDecompressionPropertyKey_RealTime")
    vtState = 1
  vtState == 1

proc sysReady(codec: LiveCodec): bool =
  # (H.265 on the chip alone counts: VideoToolbox's own on the processor is for films, not for what must be quick)
  loadVt() and (codec == lcH264 or cmH265 != nil and (vtHas == nil or vtHas(0x68766331'u32) != 0))     # 'hvc1'

{.push stackTrace: off, checks: off.}
proc onPicture(user, frame: pointer; status: int32; flags: uint32; image: pointer; pts, duration: VtTime) {.cdecl, gcsafe, raises: [].} =
  ## (a picture is there, on VideoToolbox's thread)
  let sh = cast[ptr Shared](user)
  if atomicLoadN(addr sh.stop, ATOMIC_ACQUIRE): return
  let n = cast[int](frame).int64
  if status != 0 or image == nil:
    # (a packet it could not use: what follows is made from it)
    if status != 0:
      try:
        locked sh: sh.wantKey = true
      except Exception: discard
    return
  if cvLockIt(image, 1) != 0: return
  let w = int(cvWidthOf(image))
  let h = int(cvHeightOf(image))
  let row = int(cvRowOf(image))
  let base = cast[ptr UncheckedArray[uint8]](cvBaseOf(image))
  if base != nil and w in 1 .. 16384 and h in 1 .. 16384 and row >= w * 4:
    let d = backFor(sh, w, h)
    for y in 0 ..< h:
      let src = cast[ptr UncheckedArray[uint32]](addr base[y * row])
      let o = cast[ptr UncheckedArray[uint32]](addr d[y * w])
      for x in 0 ..< w: o[x] = src[x] or 0xFF000000'u32
    try: deliver(sh, n)
    except Exception: discard
  discard cvUnlockIt(image, 1)
{.pop.}

proc endSession(sh: ptr Shared) =
  if sh.dev != nil:
    discard vtWait(sh.dev)
    vtEnd(sh.dev)
    cfRelease(sh.dev)
  sh.dev = nil
  if sh.dev2 != nil: cfRelease(sh.dev2)
  sh.dev2 = nil

proc startSession(v: LiveVideo; p: ptr UncheckedArray[byte]; len: int): bool =
  ## (a session for the parameter sets in `p`)
  let sh = v.held.at
  var sets: array[16, pointer]
  var sizes: array[16, csize_t]
  var n = 0
  for (at, size, start) in nals(p, len):
    let k = kindOf(sh.codec, p[at])
    if (if sh.codec == lcH264: k in 7 .. 8 else: k in 32 .. 34) and n < sets.len:
      sets[n] = addr p[at]
      sizes[n] = csize_t(size)
      inc n
  var format: pointer
  let made = if sh.codec == lcH264: cmH264(nil, csize_t(n), addr sets[0], addr sizes[0], 4, addr format)
             else: cmH265(nil, csize_t(n), addr sets[0], addr sizes[0], 4, nil, addr format)
  if made != 0 or format == nil: return false
  var bgra = 0x42475241'i32                                     # kCVPixelFormatType_32BGRA
  let number = cfNumber(nil, 3, addr bgra)                      # kCFNumberSInt32Type
  var key = vtFormatKey
  var value = number
  let attrs = cfDict(nil, addr key, addr value, 1, cfKeyCalls, cfValueCalls)
  var cb = VtCallback(call: cast[pointer](onPicture), user: sh)
  var session: pointer
  let ok = vtCreate(nil, format, nil, attrs, addr cb, addr session) == 0 and session != nil
  if attrs != nil: cfRelease(attrs)
  if number != nil: cfRelease(number)
  if not ok:
    cfRelease(format)
    return false
  discard vtSet(session, vtRealTime, cfTrue)
  sh.dev = session
  sh.dev2 = format
  locked sh: put(sh.name, "VideoToolbox")
  true

proc sysOpen(v: LiveVideo) =
  if not sysReady(v.sh.codec):
    put(v.sh.error, if v.sh.codec == lcH264: cstring"VideoToolbox is not here."
                    else: cstring"This device has no H.265 decoder of its own.")

proc sysPush(v: LiveVideo; head: int; p: ptr UncheckedArray[byte]; len: int; key: bool; n: int64): bool =
  let sh = v.held.at
  # (the lock of the one that closes it: `dev3` stands for "somebody feeds")
  acquire(sh.lock)
  if sh.stop:
    release(sh.lock)
    return false
  sh.dev3 = cast[pointer](1)
  release(sh.lock)
  defer:
    acquire(sh.lock)
    sh.dev3 = nil
    signal(sh.cond)
    release(sh.lock)
  if key:
    # (the sets this key picture goes by: those it has, else those kept. Others than the session's: a new one)
    let sets = cast[ptr UncheckedArray[byte]](addr v.sets[0])
    var sum = 14695981039346656037'u64
    for (at, size, start) in nals(sets, v.setsLen):
      let k = kindOf(sh.codec, sets[at])
      if (if sh.codec == lcH264: k in 7 .. 8 else: k in 32 .. 34):
        for i in at ..< at + size: sum = (sum xor uint64(sets[i])) * 1099511628211'u64
    if sh.dev == nil or v.setsSum != sum:
      endSession(sh)
      if not startSession(v, sets, v.setsLen):
        inc v.refused
        if v.refused >= 4:
          fail(sh, (if sh.codec == lcH264: cstring"VideoToolbox does not take this H.264 video."
                    else: cstring"VideoToolbox does not take this H.265 video."))
        return false
      v.setsSum = sum
      v.refused = 0
  if sh.dev == nil: return false
  # (its packets have each unit's length before it, not a start code; the sets are the session's)
  var total = 0
  for (at, size, start) in nals(p, len):
    let k = kindOf(sh.codec, p[at])
    if (if sh.codec == lcH264: k in 1 .. 6 else: k <= 31 or k in 39 .. 40): total += size + 4
  if total == 0: return false
  var blk, sample: pointer
  if cmBlock(nil, nil, csize_t(total), nil, nil, 0, csize_t(total), 1, addr blk) != 0 or blk == nil: return false
  var o = 0
  for (at, size, start) in nals(p, len):
    let k = kindOf(sh.codec, p[at])
    if not (if sh.codec == lcH264: k in 1 .. 6 else: k <= 31 or k in 39 .. 40): continue
    var be = [uint8(size shr 24 and 255), uint8(size shr 16 and 255), uint8(size shr 8 and 255), uint8(size and 255)]
    discard cmFill(addr be[0], blk, csize_t(o), 4)
    discard cmFill(addr p[at], blk, csize_t(o + 4), csize_t(size))
    o += size + 4
  let none = VtTime(flags: 0)
  var timing = VtTiming(duration: none, pts: VtTime(value: n, scale: 1000, flags: 1), dts: none)
  var size = csize_t(total)
  if cmSample(nil, blk, sh.dev2, 1, 1, addr timing, 1, addr size, addr sample) == 0 and sample != nil:
    # (1: given back by another thread as it is done)
    let hr = vtDecode(sh.dev, sample, 1, cast[pointer](int(n)), nil)
    result = hr == 0
    if hr == -12903: endSession(sh)                   # (its session gone with the app's time in the background)
    cfRelease(sample)
  cfRelease(blk)

proc sysLevel(v: LiveVideo): int =
  ## (the packets with no picture yet: one or two are in the chip)
  locked v.sh: result = max(0, int(v.sh.fed - v.sh.got) - 2)

proc sysShut(v: LiveVideo) =
  let sh = v.held.at
  acquire(sh.lock)
  while sh.dev3 != nil: wait(sh.cond, sh.lock)
  release(sh.lock)
  endSession(sh)

proc sysTend(v: LiveVideo) = discard
