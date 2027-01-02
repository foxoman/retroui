## (included by livevideo) Windows: Media Foundation's decoder (a transform given one packet at a time, its low-latency mode
## on), on a Direct3D 11 device of its own where the chip decodes, else on the processor. One thread has all of it. H.264's
## is part of Windows; H.265's comes with the HEVC Video Extensions.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/dynlib
import wincom

type
  TypeInfo {.bycopy.} = object
    major, sub: Guid
  OutInfo {.bycopy.} = object
    flags, size, align: uint32
  OutData {.bycopy.} = object
    stream: uint32
    sample: Com
    status: uint32
    events: Com
  Mft = object
    ## (the decoder, as its thread has it)
    t, d3d, manager: Com
    w, h, row: int               # (the coded size; the pictures')
    bt709, full, ownSamples: bool
    outSize: int
    line: array[64, int64]       # (the packets in it, the oldest first)
    inLine: int
    newest: int64

const
  VideoDecoders = guid"d6c02d4b-6833-45b4-971a-05a4b04bab91"
  MajorVideo = guid"73646976-0000-0010-8000-00aa00389b71"
  SubH264 = guid"34363248-0000-0010-8000-00aa00389b71"
  SubHevc = guid"43564548-0000-0010-8000-00aa00389b71"
  SubNv12 = guid"3231564e-0000-0010-8000-00aa00389b71"
  IidTransform = guid"bf94c121-5b05-4e6f-8000-ba598961414d"
  Iid2dBuffer = guid"7dc9d5f9-9ed9-44ec-9bbf-0600bb589fbb"
  IidThreads = guid"9b7e4e00-342c-4106-a19f-4f2704f689f0"
  KeyMajor = guid"48eba18e-f8c9-4687-bf11-0a74c9f96a8f"
  KeySub = guid"f7e34c9a-42e8-4714-b74b-cb29d72c35e5"
  KeySize = guid"1652c33d-d6b2-4012-b834-72030849a37d"
  KeyStride = guid"644b4e48-1e02-4516-b0eb-c01ca9d49ac6"
  KeyMatrix = guid"3e23d450-2c75-4d25-a00e-b91670d12327"
  KeyRange = guid"c21b8ee5-b956-4071-8daf-325edf5cab11"
  KeyLowLatency = guid"9c27891a-ed7a-40e1-88e8-b22727a024ee"
  KeyD3d = guid"206b4fc8-fcf9-4c51-afe3-9764369e33a0"
  KeyName = guid"314ffbae-5b41-4c95-9c19-4e7d586face3"
  NeedMore = cast[HRESULT](0xC00D6D72'u32)
  NotAccepting = cast[HRESULT](0xC00D36B5'u32)
  StreamChange = cast[HRESULT](0xC00D6D61'u32)

var
  mfHere = 0
  mfUp: proc (version, flags: uint32): HRESULT {.stdcall, gcsafe, raises: [].}
  mfEnum: proc (category: Guid; flags: uint32; input, output: ptr TypeInfo; list: ptr ptr UncheckedArray[Com];
                n: ptr uint32): HRESULT {.stdcall, gcsafe, raises: [].}
  mfType, mfSample: proc (o: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].}
  mfBuffer: proc (n: uint32; o: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].}
  mfManager: proc (token: ptr uint32; o: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].}      # (Windows 8 on)
  d3dMake: proc (adapter: Com; kind: uint32; software: pointer; flags: uint32; levels: pointer; n, sdk: uint32; dev: ptr Com;
                 level: ptr uint32; ctx: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].}
  taskFree: proc (p: pointer) {.stdcall, gcsafe, raises: [].}
  coStart: proc (r: pointer; how: uint32): HRESULT {.stdcall, gcsafe, raises: [].}

proc loadMf(): bool =
  if mfHere == 0:
    mfHere = -1
    let plat = loadLib("mfplat.dll")
    let ole = loadLib("ole32.dll")
    if plat == nil or ole == nil: return false
    template get(lib, v, name: untyped) =
      v = cast[typeof(v)](lib.symAddr(name))
      if v == nil: return false
    get(plat, mfUp, "MFStartup")
    get(plat, mfEnum, "MFTEnumEx")
    get(plat, mfType, "MFCreateMediaType")
    get(plat, mfSample, "MFCreateSample")
    get(plat, mfBuffer, "MFCreateMemoryBuffer")
    get(ole, taskFree, "CoTaskMemFree")
    get(ole, coStart, "CoInitializeEx")
    mfManager = cast[typeof(mfManager)](plat.symAddr("MFCreateDXGIDeviceManager"))
    let d3d = loadLib("d3d11.dll")
    if d3d != nil: d3dMake = cast[typeof(d3dMake)](d3d.symAddr("D3D11CreateDevice"))
    if succeeded(mfUp(0x00020070'u32, 0)): mfHere = 1
  mfHere == 1

proc findMft(codec: LiveCodec): Com =
  ## (the decoder Windows puts first, not started: an IMFActivate)
  var want = TypeInfo(major: MajorVideo, sub: (if codec == lcH264: SubH264 else: SubHevc))
  var list: ptr UncheckedArray[Com]
  var n: uint32
  if not succeeded(mfEnum(VideoDecoders, 0x01 or 0x10 or 0x40, addr want, nil, addr list, addr n)): return nil
  for i in 0 ..< int(n):
    if i == 0: result = list[0] else: list[i].release()
  if list != nil: taskFree(list)

var mfThere: array[LiveCodec, int]

proc sysReady(codec: LiveCodec): bool =
  if not loadMf(): return false
  if mfThere[codec] == 0:
    let a = findMft(codec)
    mfThere[codec] = if a != nil: 1 else: -1
    a.release()
  mfThere[codec] == 1

proc getU32(o: Com; key: Guid; v: var uint32): bool =
  var g = key
  succeeded(o.call(7, proc (this: Com; k: ptr Guid; v: ptr uint32): HRESULT {.stdcall, gcsafe, raises: [].})(o, addr g, addr v))
proc getU64(o: Com; key: Guid; v: var uint64): bool =
  var g = key
  succeeded(o.call(8, proc (this: Com; k: ptr Guid; v: ptr uint64): HRESULT {.stdcall, gcsafe, raises: [].})(o, addr g, addr v))
proc getGuid(o: Com; key: Guid; v: var Guid): bool =
  var g = key
  succeeded(o.call(10, proc (this: Com; k, v: ptr Guid): HRESULT {.stdcall, gcsafe, raises: [].})(o, addr g, addr v))
proc setU32(o: Com; key: Guid; v: uint32) =
  var g = key
  discard o.call(21, proc (this: Com; k: ptr Guid; v: uint32): HRESULT {.stdcall, gcsafe, raises: [].})(o, addr g, v)
proc setU64(o: Com; key: Guid; v: uint64) =
  var g = key
  discard o.call(22, proc (this: Com; k: ptr Guid; v: uint64): HRESULT {.stdcall, gcsafe, raises: [].})(o, addr g, v)
proc setGuid(o: Com; key, v: Guid) =
  var g = key
  var x = v
  discard o.call(24, proc (this: Com; k, v: ptr Guid): HRESULT {.stdcall, gcsafe, raises: [].})(o, addr g, addr x)

proc message(m: Mft; what: uint32; arg: uint): HRESULT {.discardable.} =
  m.t.call(23, proc (this: Com; what: uint32; arg: uint): HRESULT {.stdcall, gcsafe, raises: [].})(m.t, what, arg)

proc letGo(m: var Mft) =
  if m.t != nil:
    m.message(0x10000001'u32, 0)           # (the end of the streaming)
    m.message(2, 0)                        # (the device taken back)
  m.t.release()
  m.manager.release()
  m.d3d.release()
  m = Mft()

proc readLayout(m: var Mft; t: Com) =
  ## (how the pictures lie, from the type the decoder gives them in)
  var size: uint64
  if t.getU64(KeySize, size):
    m.w = int(size shr 32)
    m.h = int(size and 0xFFFF_FFFF'u64)
  var v: uint32
  m.row = if t.getU32(KeyStride, v) and cast[int32](v) > 0: int(v) else: m.w
  m.bt709 = if t.getU32(KeyMatrix, v) and v in 1'u32 .. 2'u32: v == 1 else: m.h >= 720
  m.full = t.getU32(KeyRange, v) and v == 1          # (MFNominalRange_0_255)

proc pickOutput(m: var Mft): bool =
  ## (its pictures as NV12)
  for i in 0'u32 .. 30'u32:
    var t: Com
    if not succeeded(m.t.call(14, proc (this: Com; stream, i: uint32; t: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].})(
         m.t, 0, i, addr t)) or t == nil: return false
    var sub: Guid
    if t.getGuid(KeySub, sub) and sub == SubNv12:
      result = succeeded(m.t.call(16, proc (this: Com; stream: uint32; t: Com; flags: uint32): HRESULT {.stdcall, gcsafe, raises: [].})(
        m.t, 0, t, 0))
      if result: m.readLayout(t)
      t.release()
      if result:
        var info: OutInfo
        discard m.t.call(7, proc (this: Com; stream: uint32; o: ptr OutInfo): HRESULT {.stdcall, gcsafe, raises: [].})(
          m.t, 0, addr info)
        m.ownSamples = (info.flags and 0x300) != 0
        m.outSize = max(int(info.size), m.w * m.h * 3 div 2)
      return
    t.release()

proc startMft(sh: ptr Shared; m: var Mft; w, h: int; onChip: bool): bool =
  let a = findMft(sh.codec)
  if a == nil: return false
  defer: a.release()
  var iid = IidTransform
  if not succeeded(a.call(33, proc (this: Com; iid: ptr Guid; o: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].})(
       a, addr iid, addr m.t)) or m.t == nil: return false
  var attrs: Com
  discard m.t.call(8, proc (this: Com; o: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].})(m.t, addr attrs)
  var aware: uint32
  if attrs != nil:
    attrs.setU32(KeyLowLatency, 1)
    discard attrs.getU32(KeyD3d, aware)
    attrs.release()
  var chip = false
  if onChip and aware != 0 and d3dMake != nil and mfManager != nil:
    # (a device of its own, its video part asked for; the decoder turned to it)
    if succeeded(d3dMake(nil, 1, nil, 0x800, nil, 0, 7, addr m.d3d, nil, nil)) and m.d3d != nil:
      var guard: Com
      if m.d3d.queryInterface(IidThreads, guard):
        discard guard.call(5, proc (this: Com; on: int32): int32 {.stdcall, gcsafe, raises: [].})(guard, 1)
        guard.release()
      var token: uint32
      if succeeded(mfManager(addr token, addr m.manager)) and m.manager != nil and
         succeeded(m.manager.call(7, proc (this, dev: Com; token: uint32): HRESULT {.stdcall, gcsafe, raises: [].})(
           m.manager, m.d3d, token)):
        chip = succeeded(m.message(2, cast[uint](m.manager)))
    if not chip: return false
  var t: Com
  if not succeeded(mfType(addr t)) or t == nil: return false
  t.setGuid(KeyMajor, MajorVideo)
  t.setGuid(KeySub, if sh.codec == lcH264: SubH264 else: SubHevc)
  t.setU64(KeySize, uint64(w) shl 32 or uint64(h))
  let ok = succeeded(m.t.call(15, proc (this: Com; stream: uint32; t: Com; flags: uint32): HRESULT {.stdcall, gcsafe, raises: [].})(
    m.t, 0, t, 0))
  t.release()
  if not ok or not m.pickOutput(): return false
  m.message(0x10000000'u32, 0)
  m.message(0x10000003'u32, 0)
  # (its name, as Windows says it)
  var g = KeyName
  var name: ptr UncheckedArray[uint16]
  var n: uint32
  var text: array[96, char]
  var at = 0
  if succeeded(a.call(13, proc (this: Com; k: ptr Guid; s: ptr ptr UncheckedArray[uint16]; n: ptr uint32): HRESULT {.stdcall, gcsafe, raises: [].})(
       a, addr g, addr name, addr n)) and name != nil:
    for i in 0 ..< min(int(n), 70):
      text[at] = if name[i] < 127: char(name[i]) else: '?'
      inc at
    taskFree(name)
  if at == 0:
    for c in "Media Foundation":
      text[at] = c
      inc at
  for c in (if chip: " (Direct3D 11)" else: " (the processor)"):
    text[at] = c
    inc at
  locked sh: put(sh.name, cast[cstring](addr text[0]))
  true

proc show(sh: ptr Shared; m: Mft; sample: Com; w, h: int; n: int64) =
  ## (a decoded picture made the kit's)
  var b: Com
  if not succeeded(sample.call(41, proc (this: Com; o: ptr Com): HRESULT {.stdcall, gcsafe, raises: [].})(sample, addr b)) or b == nil: return
  var two: Com
  var at: ptr UncheckedArray[byte]
  var row: int32
  let planes = b.queryInterface(Iid2dBuffer, two) and
    succeeded(two.call(3, proc (this: Com; p: ptr ptr UncheckedArray[byte]; row: ptr int32): HRESULT {.stdcall, gcsafe, raises: [].})(
      two, addr at, addr row)) and at != nil and row > 0
  var most, size: uint32
  let flat = not planes and succeeded(b.call(3, proc (this: Com; p: ptr ptr UncheckedArray[byte]; most, size: ptr uint32): HRESULT {.stdcall, gcsafe, raises: [].})(
    b, addr at, addr most, addr size)) and at != nil
  if flat: row = int32(m.row)
  if (planes or flat and int(size) >= int(row) * (m.h + h div 2)) and int(row) >= w and m.h >= h:
    let d = backFor(sh, w, h)
    nv12(d, w, h, at, int(row), cast[ptr UncheckedArray[byte]](addr at[int(row) * m.h]), int(row), m.bt709, m.full)
    deliver(sh, n)
  if planes: discard two.call(4, proc (this: Com): HRESULT {.stdcall, gcsafe, raises: [].})(two)
  elif flat: discard b.call(4, proc (this: Com): HRESULT {.stdcall, gcsafe, raises: [].})(b)
  two.release()
  b.release()

proc numberOf(m: var Mft; t: int64): int64 =
  ## (which packet a picture is of: by the time it was given, which a decoder hands on; else -- one that makes times of its
  ## own -- the oldest in it)
  if m.inLine == 0: return m.newest
  var at = 0
  for i in 0 ..< m.inLine:
    if m.line[i] * 10_000 == t: at = i
  result = m.line[at]
  for i in at + 1 ..< m.inLine: m.line[i - at - 1] = m.line[i]
  m.inLine -= at + 1

proc takeAll(sh: ptr Shared; m: var Mft; w, h: int): bool =
  ## (what the decoder has ready, the newest shown; false: it stopped)
  var last: Com
  var n = 0'i64
  result = true
  while true:
    var o: OutData
    if not m.ownSamples:
      var b: Com
      if not succeeded(mfSample(addr o.sample)) or not succeeded(mfBuffer(uint32(m.outSize), addr b)):
        o.sample.release()
        result = false
        break
      discard o.sample.call(42, proc (this, b: Com): HRESULT {.stdcall, gcsafe, raises: [].})(o.sample, b)
      b.release()
    var status: uint32
    let hr = m.t.call(25, proc (this: Com; flags, n: uint32; o: ptr OutData; status: ptr uint32): HRESULT {.stdcall, gcsafe, raises: [].})(
      m.t, 0, 1, addr o, addr status)
    o.events.release()
    if hr == StreamChange:
      o.sample.release()
      if not m.pickOutput():
        result = false
        break
      continue
    if hr < 0:
      o.sample.release()
      result = hr == NeedMore
      break
    if o.sample == nil: break
    if last != nil:
      last.release()
      locked sh: inc sh.pictures
    last = o.sample
    var t = -1'i64
    discard last.call(35, proc (this: Com; t: ptr int64): HRESULT {.stdcall, gcsafe, raises: [].})(last, addr t)
    n = m.numberOf(t)
  if last != nil:
    show(sh, m, last, w, h, n)
    last.release()

proc give(m: var Mft; p: ptr Packet): HRESULT =
  var s, b: Com
  if not succeeded(mfSample(addr s)) or not succeeded(mfBuffer(uint32(p.len), addr b)):
    s.release()
    return -1
  var at: pointer
  if succeeded(b.call(3, proc (this: Com; p: ptr pointer; most, size: ptr uint32): HRESULT {.stdcall, gcsafe, raises: [].})(b, addr at, nil, nil)):
    copyMem(at, p.bytes, p.len)
    discard b.call(4, proc (this: Com): HRESULT {.stdcall, gcsafe, raises: [].})(b)
    discard b.call(6, proc (this: Com; n: uint32): HRESULT {.stdcall, gcsafe, raises: [].})(b, uint32(p.len))
  discard s.call(42, proc (this, b: Com): HRESULT {.stdcall, gcsafe, raises: [].})(s, b)
  discard s.call(36, proc (this: Com; t: int64): HRESULT {.stdcall, gcsafe, raises: [].})(s, p.n * 10_000)
  discard s.call(38, proc (this: Com; t: int64): HRESULT {.stdcall, gcsafe, raises: [].})(s, 10_000)
  result = m.t.call(24, proc (this: Com; stream: uint32; s: Com; flags: uint32): HRESULT {.stdcall, gcsafe, raises: [].})(m.t, 0, s, 0)
  b.release()
  s.release()
  if result >= 0:
    m.newest = p.n
    # (a key picture begins again: packets before it that gave none -- damaged on the way -- are waited for no more)
    if p.key: m.inLine = 0
    if m.inLine == m.line.len:
      for i in 1 ..< m.inLine: m.line[i - 1] = m.line[i]
      dec m.inLine
    m.line[m.inLine] = p.n
    inc m.inLine

proc decodeAll(sh: ptr Shared) {.thread.} =
  discard coStart(nil, 0)                      # (any thread's objects)
  var m: Mft
  var w, h, failures = 0
  while true:
    let p = takePacket(sh)
    if p == nil: break
    if p.key:
      let (pw, ph) = liveVideoSize(sh.codec, p.bytes.toOpenArray(0, p.len - 1))
      if pw > 0 and (m.t == nil or pw != w or ph != h):
        m.letGo()
        w = pw
        h = ph
        # (on the chip; then, where that will not start or stopped before, on the processor)
        if failures > 1 or not startMft(sh, m, w, h, true):
          m.letGo()
          if not startMft(sh, m, w, h, false):
            m.letGo()
            inc failures
    var ok = m.t != nil
    if ok:
      var hr = m.give(p)
      if hr == NotAccepting:
        ok = takeAll(sh, m, w, h)
        hr = m.give(p)
      ok = ok and hr >= 0 and takeAll(sh, m, w, h)
      if not ok:
        m.letGo()
        inc failures
      elif p.key and failures > 0 and sh.got >= p.n: dec failures
    c_free(p)
    if not ok:
      locked sh: sh.wantKey = true
      if failures >= 5:
        fail(sh, (if sh.codec == lcH264: cstring"Windows' H.264 decoder does not take this video."
                  else: cstring"Windows' H.265 decoder does not take this video."))
        break
  m.letGo()

proc sysOpen(v: LiveVideo) =
  if not sysReady(v.sh.codec):
    put(v.sh.error, if v.sh.codec == lcH264: cstring"Windows has no H.264 decoder here (an N edition wants the Media Feature Pack)."
                    else: cstring"Windows has no H.265 decoder here (the HEVC Video Extensions have one).")
    return
  v.thread = cast[ptr Thread[ptr Shared]](allocShared0(sizeof(Thread[ptr Shared])))
  if not startThread(v.thread[], decodeAll, v.sh):
    deallocShared(v.thread)
    v.thread = nil
    put(v.sh.error, "The system gave no thread for the video.")

proc sysPush(v: LiveVideo; head: int; p: ptr UncheckedArray[byte]; len: int; key: bool; n: int64): bool =
  givePacket(v, head, p, len, key, n)

proc sysLevel(v: LiveVideo): int = startingLevel(v)

proc sysShut(v: LiveVideo) =
  if v.thread == nil: return
  acquire(v.sh.lock)
  broadcast(v.sh.cond)
  release(v.sh.lock)
  joinThread(v.thread[])
  deallocShared(v.thread)
  v.thread = nil

proc sysTend(v: LiveVideo) = discard
