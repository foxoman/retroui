## Photo plug-ins of the .8bf kind -- the filters photographers have bought and collected for
## thirty years -- found and named on every system (`scanPsPlugins` reads their PiPL resource),
## and run on Windows, as photo programs there run them: the plug-in shows its own dialog and
## preview, then filters the picture (`runPsPlugin`, `psPluginFn`). Its settings are kept for the
## next time (a filter run again with the same settings: `PsPlugin.params`).
##
## On the other systems a .8bf cannot run (it is Windows code); those made with Filter Factory
## run everywhere through `retroui/filterfactory` (`readFactoryFile`).
##
## .. code-block:: nim
##   var plugs = scanPsPlugins(pluginsDir())
##   if plugs.len > 0 and canRunPsPlugins():
##     d.beginStep(plugs[0].name)
##     d.applyFilter(1 shl 20, psPluginFn(plugs[0]))
##     d.endStep()
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import gfx, photofx, peres

type
  PsPlugin* = ref object
    ## A .8bf filter plug-in.
    path*: string          ## its file
    name*, category*: string   ## as the Filter menu lists it
    entry*: string         ## the function it is run by
    machine*: int          ## the processor it is made for (0x8664 x64, 0x14C x86, 0xAA64 ARM64)
    params*: string        ## its settings from the last run (kept by the plug-in, read by it again)
    data: int              ## (the plug-in's own data between its calls)

  PsPluginError* = object of CatchableError
    ## The plug-in could not run, or said why it stopped (its message).

const
  kind8BIM = 0x3842494D
  kindFilter = 0x3842464D       # '8BFM'
  keyKind = 0x6B696E64          # 'kind'
  keyName = 0x6E616D65          # 'name'
  keyCatg = 0x63617467          # 'catg'
  keyX86 = 0x77783836           # 'wx86'
  keyX64 = 0x38363634           # '8664'
  keyArm = 0x77613634           # 'wa64'

proc le32(s: string; at: int): int =
  if at < 0 or at + 4 > s.len: return 0
  ord(s[at]) or (ord(s[at + 1]) shl 8) or (ord(s[at + 2]) shl 16) or (ord(s[at + 3]) shl 24)

proc pascalAt(s: string; at, len: int): string =
  if at >= s.len or len <= 0: return
  let n = min(ord(s[at]), len - 1)
  result = s[at + 1 ..< min(s.len, at + 1 + n)]

proc cstrAt(s: string; at, len: int): string =
  var i = at
  while i < min(s.len, at + len) and s[i] != '\0':
    result.add s[i]
    inc i

proc readPipl*(pipl: string; machine: int): tuple[filter: bool; name, category, entry: string] =
  ## What a PiPL resource says of its plug-in: whether it is a filter, its name and category, and
  ## the function to run it by on `machine` (`peMachine`).
  if pipl.len < 10: return
  let count = le32(pipl, 6)
  var at = 10
  for _ in 0 ..< min(count, 1000):
    if at + 16 > pipl.len: break
    let vendor = le32(pipl, at)
    let key = le32(pipl, at + 4)
    let len = le32(pipl, at + 12)
    let data = at + 16
    if len < 0 or data + len > pipl.len: break
    if vendor == kind8BIM:
      case key
      of keyKind: result.filter = le32(pipl, data) == kindFilter
      of keyName: result.name = pascalAt(pipl, data, len)
      of keyCatg: result.category = pascalAt(pipl, data, len)
      of keyX64:
        if machine == 0x8664: result.entry = cstrAt(pipl, data, len)
      of keyX86:
        if machine == 0x14C: result.entry = cstrAt(pipl, data, len)
      of keyArm:
        if machine == 0xAA64: result.entry = cstrAt(pipl, data, len)
      else: discard
    at = data + ((len + 3) and not 3)

proc readPsPlugins*(path: string): seq[PsPlugin] =
  ## The filters in one .8bf file (one file may hold several).
  var data = ""
  try: data = readFile(path)
  except IOError: return
  let m = peMachine(data)
  if m == 0: return
  try:
    for r in peResources(data):
      if r.kind != "PIPL" and r.kind != "PiPL": continue
      let p = readPipl(r.data, m)
      if not p.filter or p.name.len == 0: continue
      if p.category.startsWith("**Hidden**"): continue
      result.add PsPlugin(path: path, name: p.name.strip, category: (if p.category.len > 0: p.category.strip else: "Plug-ins"),
                          entry: p.entry, machine: m)
  except PeError: discard

proc scanPsPlugins*(dir: string): seq[PsPlugin] =
  ## The .8bf filters in `dir` and its folders, by category and name.
  if not dirExists(dir): return
  for path in walkDirRec(dir):
    if path.toLowerAscii.endsWith(".8bf"): result.add readPsPlugins(path)

proc canRunPsPlugins*(): bool =
  ## Whether .8bf plug-ins run here: on Windows, those made for its processor.
  defined(windows)

proc runsHere*(p: PsPlugin): bool =
  ## Whether `p` runs on this system (Windows, made for this processor, a function to run it by).
  when defined(windows):
    let want = when defined(amd64): 0x8664 elif defined(arm64): 0xAA64 else: 0x14C
    p.machine == want and p.entry.len > 0
  else: false

# ---- running one (Windows) -------------------------------------------------------------------------------

when defined(windows):
  import std/tables

  type
    HandleRec = object
      data: pointer          # (first: a plug-in that reads a handle as a pointer to its data finds it)
      size: int32
    PHandle = ptr HandleRec

  proc GetProcAddress(m: pointer; name: cstring): pointer {.stdcall, winapi: "kernel32", importc.}
  proc LoadLibraryW(name: WideCString): pointer {.stdcall, winapi: "kernel32", importc.}
  proc FreeLibrary(m: pointer): int32 {.stdcall, winapi: "kernel32", importc.}
  proc GlobalSize(h: pointer): uint {.stdcall, winapi: "kernel32", importc.}
  proc GlobalLock(h: pointer): pointer {.stdcall, winapi: "kernel32", importc.}
  proc GlobalUnlock(h: pointer): int32 {.stdcall, winapi: "kernel32", importc.}
  proc GlobalFree(h: pointer): pointer {.stdcall, winapi: "kernel32", importc.}
  proc GetActiveWindow(): pointer {.stdcall, winapi: "user32", importc.}
  proc SetDIBitsToDevice(hdc: pointer; x, y: int32; w, h: uint32; sx, sy: int32; start, lines: uint32;
                         bits: pointer; bmi: pointer; usage: uint32): int32 {.stdcall, winapi: "gdi32", importc.}

  type PluginMain = proc (selector: int16; rec: pointer; data: ptr int; result: ptr int16) {.cdecl.}

  # (the FilterRecord: its fields' places worked out as the SDK packs them -- 4 bytes at most)
  const fieldList = [
    ("serial", 4), ("abortProc", -1), ("progressProc", -1), ("parameters", -1), ("imageSize", -4),
    ("planes", 2), ("filterRect", -8), ("background", -6), ("foreground", -6), ("maxSpace", 4),
    ("bufferSpace", 4), ("inRect", -8), ("inLoPlane", 2), ("inHiPlane", 2), ("outRect", -8),
    ("outLoPlane", 2), ("outHiPlane", 2), ("inData", -1), ("inRowBytes", 4), ("outData", -1),
    ("outRowBytes", 4), ("isFloating", 1), ("haveMask", 1), ("autoMask", 1), ("maskRect", -8),
    ("maskData", -1), ("maskRowBytes", 4), ("backColor", 1004), ("foreColor", 1004), ("hostSig", 4),
    ("hostProc", -1), ("imageMode", 2), ("imageHRes", 4), ("imageVRes", 4), ("floatCoord", -4),
    ("wholeSize", -4), ("monitor", 1040), ("platformData", -1), ("bufferProcs", -1), ("resourceProcs", -1),
    ("processEvent", -1), ("displayPixels", -1), ("handleProcs", -1), ("supportsDummyChannels", 1),
    ("supportsAlternateLayouts", 1), ("wantLayout", 2), ("filterCase", 2), ("dummyPlaneValue", 2),
    ("premiereHook", -1), ("advanceState", -1), ("supportsAbsolute", 1), ("wantsAbsolute", 1),
    ("getPropertyObsolete", -1), ("cannotUndo", 1), ("supportsPadding", 1), ("inputPadding", 2),
    ("outputPadding", 2), ("maskPadding", 2), ("samplingSupport", 1), ("reservedByte", 1), ("inputRate", 4),
    ("maskRate", 4), ("colorServices", -1), ("inLayerPlanes", 2), ("inTransparencyMask", 2), ("inLayerMasks", 2),
    ("inInvertedLayerMasks", 2), ("inNonLayerPlanes", 2), ("outLayerPlanes", 2), ("outTransparencyMask", 2),
    ("outLayerMasks", 2), ("outInvertedLayerMasks", 2), ("outNonLayerPlanes", 2), ("absLayerPlanes", 2),
    ("absTransparencyMask", 2), ("absLayerMasks", 2), ("absInvertedLayerMasks", 2), ("absNonLayerPlanes", 2),
    ("inPreDummyPlanes", 2), ("inPostDummyPlanes", 2), ("outPreDummyPlanes", 2), ("outPostDummyPlanes", 2),
    ("inColumnBytes", 4), ("inPlaneBytes", 4), ("outColumnBytes", 4), ("outPlaneBytes", 4),
    ("imageServicesProcs", -1), ("propertyProcs", -1), ("inTileHeight", 2), ("inTileWidth", 2),
    ("inTileOrigin", -4), ("absTileHeight", 2), ("absTileWidth", 2), ("absTileOrigin", -4), ("outTileHeight", 2),
    ("outTileWidth", 2), ("outTileOrigin", -4), ("maskTileHeight", 2), ("maskTileWidth", 2), ("maskTileOrigin", -4),
    ("descriptorParameters", -1), ("errorString", -1), ("channelPortProcs", -1), ("documentInfo", -1),
    ("sSPBasic", -1), ("plugInRef", -1), ("depth", 4), ("iccProfileData", -1), ("iccProfileSize", 4),
    ("canUseICCProfiles", 4), ("reserved", 1054)]
    ## (size: 1, 2, 4 a number; -1 a pointer; -4, -6, -8 a point, a color, a rectangle of 2-byte
    ## numbers; 1000 + n: n bytes)

  proc layout(): (Table[string, int], int) =
    var at = 0
    for (name, kind) in fieldList:
      let (size, align) =
        if kind == -1: (sizeof(pointer), min(4, sizeof(pointer)))
        elif kind < 0: (-kind, 2)
        elif kind > 1000: (kind - 1000, 1)
        else: (kind, kind)
      at = (at + align - 1) div align * align
      result[0][name] = at
      at += size
    result[1] = (at + 3) div 4 * 4

  let (fieldAt, recordSize) = layout()

  type Rec = object
    mem: seq[byte]

  proc p16(r: var Rec; f: string; i: int): ptr int16 = cast[ptr int16](addr r.mem[fieldAt[f] + i * 2])
  proc p32(r: var Rec; f: string): ptr int32 = cast[ptr int32](addr r.mem[fieldAt[f]])
  proc pp(r: var Rec; f: string): ptr pointer = cast[ptr pointer](addr r.mem[fieldAt[f]])
  proc p8(r: var Rec; f: string; i = 0): ptr uint8 = cast[ptr uint8](addr r.mem[fieldAt[f] + i])
  proc rectOf(r: var Rec; f: string): Rect =
    ## (top, left, bottom, right)
    let t = r.p16(f, 0)[].int
    let l = r.p16(f, 1)[].int
    let b = r.p16(f, 2)[].int
    let rr = r.p16(f, 3)[].int
    rect(l, t, max(0, rr - l), max(0, b - t))
  proc setRect(r: var Rec; f: string; v: Rect) =
    r.p16(f, 0)[] = int16(v.y); r.p16(f, 1)[] = int16(v.x)
    r.p16(f, 2)[] = int16(v.y + v.h); r.p16(f, 3)[] = int16(v.x + v.w)

  # (what the plug-in's calls back to the program work with: one plug-in runs at a time)
  var
    handles: Table[pointer, ref seq[byte]]
    buffers: Table[pointer, ref seq[byte]]
    current: tuple[src: ptr Img; dst: ptr Img; area: Rect; inBuf, outBuf: seq[byte]; inR, outR: Rect;
                   outLo, outNp: int; rec: ptr Rec]

  proc newHandle(size: int32): pointer {.cdecl.} =
    let h = cast[PHandle](allocShared0(sizeof(HandleRec)))
    var b = new(seq[byte])
    b[] = newSeq[byte](max(1, size.int))
    h.data = addr b[][0]
    h.size = size
    handles[h] = b
    h
  proc disposeHandle(h: pointer) {.cdecl.} =
    if h == nil: return
    if h in handles:
      handles.del h
      deallocShared(h)
    else: discard GlobalFree(h)
  proc handleSize(h: pointer): int32 {.cdecl.} =
    if h == nil: return 0
    if h in handles: cast[PHandle](h).size else: int32(GlobalSize(h))
  proc setHandleSize(h: pointer; size: int32): int16 {.cdecl.} =
    if h notin handles: return -108
    let b = handles[h]
    b[].setLen(max(1, size.int))
    cast[PHandle](h).data = addr b[][0]
    cast[PHandle](h).size = size
    0
  proc lockHandle(h: pointer; moveHigh: uint8): pointer {.cdecl.} =
    if h == nil: return nil
    if h in handles: cast[PHandle](h).data else: GlobalLock(h)
  proc unlockHandle(h: pointer) {.cdecl.} =
    if h != nil and h notin handles: discard GlobalUnlock(h)
  proc recoverSpace(size: int32) {.cdecl.} = discard

  proc allocBuffer(size: int32; id: ptr pointer): int16 {.cdecl.} =
    var b = new(seq[byte])
    b[] = newSeq[byte](max(1, size.int))
    let p = addr b[][0]
    buffers[p] = b
    id[] = p
    0
  proc lockBuffer(id: pointer; moveHigh: uint8): pointer {.cdecl.} = id
  proc unlockBuffer(id: pointer) {.cdecl.} = discard
  proc freeBuffer(id: pointer) {.cdecl.} = buffers.del id
  proc bufferSpace(): int32 {.cdecl.} = 1_000_000_000

  proc testAbort(): uint8 {.cdecl.} = 0
  proc progress(done, total: int32) {.cdecl.} = discard
  proc hostProc(selector: int16; data: pointer) {.cdecl.} = discard
  proc processEvent(event: pointer) {.cdecl.} = discard
  proc countResources(t: uint32): int16 {.cdecl.} = 0
  proc getResource(t: uint32; i: int16): pointer {.cdecl.} = nil
  proc deleteResource(t: uint32; i: int16) {.cdecl.} = discard
  proc addResource(t: uint32; h: pointer): int16 {.cdecl.} = 0
  proc getProperty(sig, key: uint32; index: int32; simple: ptr int; complex: ptr pointer): int16 {.cdecl.} =
    -30901                    # (errPlugInPropertyUndefined)
  proc setProperty(sig, key: uint32; index: int32; simple: int; complex: pointer): int16 {.cdecl.} = -30901
  proc colorServices(info: pointer): int16 {.cdecl.} = -30900      # (errPlugInHostInsufficient)
  proc acquireSuite(name: cstring; version: int32; suite: ptr pointer): int32 {.cdecl.} = 0x53214664
  proc releaseSuite(name: cstring; version: int32): int32 {.cdecl.} = 0
  proc isEqual(a, b: cstring): int32 {.cdecl.} = int32(a == b)
  proc allocBlock(size: int32; blk: ptr pointer): int32 {.cdecl.} =
    blk[] = allocShared0(max(1, size.int))
    0
  proc freeBlock(blk: pointer): int32 {.cdecl.} =
    if blk != nil: deallocShared(blk)
    0
  proc reallocBlock(blk: pointer; size: int32; nb: ptr pointer): int32 {.cdecl.} =
    nb[] = reallocShared(blk, max(1, size.int))
    0
  proc undefinedSP(): int32 {.cdecl.} = 0x21494D50

  proc displayPixels(source: pointer; srcRect: pointer; dstRow, dstCol: int32; ctx: pointer): int16 {.cdecl.} =
    ## (the plug-in's preview drawn in its dialog: PSPixelMap's pixels into the window's DC)
    if source == nil or srcRect == nil or ctx == nil: return -50
    let pm = cast[ptr UncheckedArray[int32]](source)
    let (bt, bl) = (pm[1].int, pm[2].int)
    let rowBytes = pm[6].int
    let colBytes = pm[7].int
    let planeBytes = pm[8].int
    let baseOff = when sizeof(pointer) == 8: 40 else: 36
    let base = cast[ptr UncheckedArray[uint8]](cast[ptr pointer](cast[int](source) + baseOff)[])
    let sr = cast[ptr UncheckedArray[int32]](srcRect)
    let (t, l, b, r) = (sr[0].int, sr[1].int, sr[2].int, sr[3].int)
    let w = r - l
    let h = b - t
    if w <= 0 or h <= 0 or base == nil: return 0
    var bits = newSeq[uint32](w * h)
    for y in 0 ..< h:
      for x in 0 ..< w:
        let o = (y + t - bt) * rowBytes + (x + l - bl) * colBytes
        let rr = base[o].uint32
        let gg = base[o + planeBytes].uint32
        let bb = base[o + 2 * planeBytes].uint32
        bits[y * w + x] = (rr shl 16) or (gg shl 8) or bb
    var bmi: array[10, int32]          # (BITMAPINFOHEADER: 40 bytes)
    bmi[0] = 40
    bmi[1] = int32(w)
    bmi[2] = int32(-h)                 # (top down)
    cast[ptr array[20, int16]](addr bmi)[6] = 1     # planes
    cast[ptr array[20, int16]](addr bmi)[7] = 32    # bits
    discard SetDIBitsToDevice(ctx, dstCol, dstRow, uint32(w), uint32(h), 0, 0, 0, uint32(h), addr bits[0],
                              addr bmi, 0)
    0

  proc fillIn(rec: var Rec) =
    ## (the part the plug-in asked for, its channels side by side: into inData; outData made ready)
    let src = current.src[]
    let a = current.area
    let ir = rec.rectOf("inRect")
    let lo = rec.p16("inLoPlane", 0)[].int
    let hi = rec.p16("inHiPlane", 0)[].int
    let np = max(0, hi - lo + 1)
    current.inR = ir
    if ir.w > 0 and ir.h > 0 and np > 0:
      current.inBuf = newSeq[byte](ir.w * ir.h * np)
      for y in 0 ..< ir.h:
        for x in 0 ..< ir.w:
          let p = src.at(a.x + ir.x + x, a.y + ir.y + y)
          for c in 0 ..< np:
            let ch = lo + c
            let v = case ch
                    of 0: (p shr 16) and 255
                    of 1: (p shr 8) and 255
                    of 2: p and 255
                    else: p shr 24
            current.inBuf[(y * ir.w + x) * np + c] = byte(v)
      rec.pp("inData")[] = addr current.inBuf[0]
      rec.p32("inRowBytes")[] = int32(ir.w * np)
      rec.p32("inColumnBytes")[] = int32(np)
      rec.p32("inPlaneBytes")[] = 1
    else:
      rec.pp("inData")[] = nil
    let orr = rec.rectOf("outRect")
    let olo = rec.p16("outLoPlane", 0)[].int
    let ohi = rec.p16("outHiPlane", 0)[].int
    let onp = max(0, ohi - olo + 1)
    current.outR = orr
    current.outLo = olo
    current.outNp = onp
    if orr.w > 0 and orr.h > 0 and onp > 0:
      current.outBuf = newSeq[byte](orr.w * orr.h * onp)
      let dst = current.dst[]
      for y in 0 ..< orr.h:
        for x in 0 ..< orr.w:
          let p = dst.at(a.x + orr.x + x, a.y + orr.y + y)
          for c in 0 ..< onp:
            let ch = olo + c
            let v = case ch
                    of 0: (p shr 16) and 255
                    of 1: (p shr 8) and 255
                    of 2: p and 255
                    else: p shr 24
            current.outBuf[(y * orr.w + x) * onp + c] = byte(v)
      rec.pp("outData")[] = addr current.outBuf[0]
      rec.p32("outRowBytes")[] = int32(orr.w * onp)
      rec.p32("outColumnBytes")[] = int32(onp)
      rec.p32("outPlaneBytes")[] = 1
    else:
      rec.pp("outData")[] = nil

  proc takeOut(rec: var Rec) =
    ## (what the plug-in wrote into outData: into the picture)
    let orr = current.outR
    if orr.w <= 0 or orr.h <= 0 or current.outBuf.len == 0: return
    let olo = current.outLo
    let onp = current.outNp
    let a = current.area
    for y in 0 ..< orr.h:
      let yy = a.y + orr.y + y
      if yy < 0 or yy >= current.dst[].h: continue
      for x in 0 ..< orr.w:
        let xx = a.x + orr.x + x
        if xx < 0 or xx >= current.dst[].w: continue
        var p = current.dst[].px[yy * current.dst[].w + xx]
        for c in 0 ..< onp:
          let v = current.outBuf[(y * orr.w + x) * onp + c].uint32
          case olo + c
          of 0: p = (p and 0xFF00FFFF'u32) or (v shl 16)
          of 1: p = (p and 0xFFFF00FF'u32) or (v shl 8)
          of 2: p = (p and 0xFFFFFF00'u32) or v
          else: p = (p and 0x00FFFFFF'u32) or (v shl 24)
        current.dst[].px[yy * current.dst[].w + xx] = p
    current.outBuf.setLen(0)

  proc advanceState(): int16 {.cdecl.} =
    if current.rec == nil: return -50
    takeOut(current.rec[])
    fillIn(current.rec[])
    0

  var
    handleProcs: array[2 + 8 * 2, pointer]        # (version and count, then the procs)
    bufferProcs: array[2 + 5 * 2, pointer]
    resourceProcs: array[2 + 4 * 2, pointer]
    propertyProcs: array[2 + 2 * 2, pointer]
    spBasic: array[7, pointer]
    platform: array[1, pointer]
    errText: array[256, char]

  proc procTable(t: var openArray[pointer]; version, n: int; procs: openArray[pointer]) =
    ## (a table of procs: two 2-byte numbers -- its version, how many --, then the procs)
    let head = cast[ptr array[2, int16]](addr t[0])
    head[0] = int16(version)
    head[1] = int16(n)
    # (the procs where a pointer goes after two 2-byte numbers: these tables are not packed)
    let first = cast[ptr UncheckedArray[pointer]](cast[int](addr t[0]) + sizeof(pointer))
    for i, p in procs: first[i] = p

  proc runPsPlugin*(p: PsPlugin; src: Img; inner: Rect; showDialog = true; parent: pointer = nil): Img =
    ## `p` run on `inner` of `src`: its dialog first (`showDialog`, or when it has no settings
    ## yet), then its filtering. Raises `PsPluginError` when it cannot run, or stops (its
    ## message; "Cancelled" when its dialog was cancelled).
    if not p.runsHere: raise newException(PsPluginError, "\"" & p.name & "\" is not made for this system")
    let lib = LoadLibraryW(newWideCString(p.path))
    if lib == nil: raise newException(PsPluginError, "\"" & p.path.extractFilename & "\" could not be loaded")
    defer: discard FreeLibrary(lib)
    let main = cast[PluginMain](GetProcAddress(lib, cstring(p.entry)))
    if main == nil: raise newException(PsPluginError, "\"" & p.name & "\": no " & p.entry)
    var rec = Rec(mem: newSeq[byte](recordSize + 64))
    var o = src
    current = (unsafeAddr src, addr o, inner, @[], @[], Rect(), Rect(), 0, 0, addr rec)
    defer: current.rec = nil
    procTable(handleProcs, 1, 8, [cast[pointer](newHandle), cast[pointer](disposeHandle), cast[pointer](handleSize),
                                   cast[pointer](setHandleSize), cast[pointer](lockHandle), cast[pointer](unlockHandle),
                                   cast[pointer](recoverSpace), cast[pointer](disposeHandle)])
    procTable(bufferProcs, 2, 5, [cast[pointer](allocBuffer), cast[pointer](lockBuffer), cast[pointer](unlockBuffer),
                                   cast[pointer](freeBuffer), cast[pointer](bufferSpace)])
    procTable(resourceProcs, 3, 4, [cast[pointer](countResources), cast[pointer](getResource),
                                     cast[pointer](deleteResource), cast[pointer](addResource)])
    procTable(propertyProcs, 1, 2, [cast[pointer](getProperty), cast[pointer](setProperty)])
    spBasic = [cast[pointer](acquireSuite), cast[pointer](releaseSuite), cast[pointer](isEqual),
               cast[pointer](allocBlock), cast[pointer](freeBlock), cast[pointer](reallocBlock),
               cast[pointer](undefinedSP)]
    platform[0] = if parent != nil: parent else: GetActiveWindow()
    rec.p32("serial")[] = 0
    rec.pp("abortProc")[] = cast[pointer](testAbort)
    rec.pp("progressProc")[] = cast[pointer](progress)
    rec.p16("imageSize", 0)[] = int16(inner.h)
    rec.p16("imageSize", 1)[] = int16(inner.w)
    rec.p16("planes", 0)[] = 3
    rec.setRect("filterRect", rect(0, 0, inner.w, inner.h))
    for k in 0 .. 2:
      rec.p16("background", k)[] = 0xFFFF'i16
      rec.p16("foreground", k)[] = 0
    rec.p32("maxSpace")[] = 1_000_000_000
    rec.p32("hostSig")[] = int32(kind8BIM)
    rec.pp("hostProc")[] = cast[pointer](hostProc)
    rec.p16("imageMode", 0)[] = 3                     # (RGB)
    rec.p32("imageHRes")[] = 72 shl 16
    rec.p32("imageVRes")[] = 72 shl 16
    rec.p16("wholeSize", 0)[] = int16(inner.h)
    rec.p16("wholeSize", 1)[] = int16(inner.w)
    rec.pp("platformData")[] = addr platform
    rec.pp("bufferProcs")[] = addr bufferProcs
    rec.pp("resourceProcs")[] = addr resourceProcs
    rec.pp("processEvent")[] = cast[pointer](processEvent)
    rec.pp("displayPixels")[] = cast[pointer](displayPixels)
    rec.pp("handleProcs")[] = addr handleProcs
    rec.p16("filterCase", 0)[] = 1                    # (a flat picture, no selection)
    rec.pp("advanceState")[] = cast[pointer](advanceState)
    rec.p8("supportsAbsolute")[] = 1
    rec.p32("inputRate")[] = 1 shl 16
    rec.p32("maskRate")[] = 1 shl 16
    rec.pp("colorServices")[] = cast[pointer](colorServices)
    rec.p16("inLayerPlanes", 0)[] = 3
    rec.p16("outLayerPlanes", 0)[] = 3
    rec.p16("absLayerPlanes", 0)[] = 3
    rec.pp("propertyProcs")[] = addr propertyProcs
    rec.pp("errorString")[] = addr errText
    rec.pp("sSPBasic")[] = addr spBasic
    rec.p32("depth")[] = 8
    var result16: int16
    proc why(code: int16): string =
      if code == -128: return "Cancelled"
      if code == -30904 and errText[0] != '\0':
        # (its own message: a Pascal string)
        for i in 1 .. ord(errText[0]): result.add errText[i]
        return
      "\"" & p.name & "\" stopped (" & $code & ")"
    template call(sel: int) =
      result16 = 0
      main(int16(sel), addr rec.mem[0], addr p.data, addr result16)
      if result16 != 0: raise newException(PsPluginError, why(result16))
    # (its settings from the last run, given back to it)
    if p.params.len > 0:
      let h = newHandle(int32(p.params.len))
      copyMem(cast[PHandle](h).data, unsafeAddr p.params[0], p.params.len)
      rec.pp("parameters")[] = h
    if showDialog or p.params.len == 0: call(1)        # (Parameters: its dialog)
    call(2)                                            # (Prepare)
    call(3)                                            # (Start)
    var n = 0
    while true:
      takeOut(rec)            # (what it wrote: a plug-in that did its work in Start, by advanceState, too)
      fillIn(rec)
      if current.inR.w <= 0 and current.outR.w <= 0 and rec.rectOf("maskRect").w <= 0: break
      call(4)                                          # (Continue)
      inc n
      if n > 10_000_000: break
    call(5)                                            # (Finish)
    let ph = rec.pp("parameters")[]
    if ph != nil:
      let size = handleSize(ph)
      let d = lockHandle(ph, 0)
      if size > 0 and d != nil:
        p.params = newString(size)
        copyMem(addr p.params[0], d, size)
    o

else:
  proc runPsPlugin*(p: PsPlugin; src: Img; inner: Rect; showDialog = true; parent: pointer = nil): Img =
    ## `p` run on `inner` of `src` -- on Windows only: elsewhere it raises `PsPluginError`.
    raise newException(PsPluginError, "\"" & p.name & "\" is a Windows plug-in: it runs on Windows")

proc psPluginFn*(p: PsPlugin; showDialog = true; parent: pointer = nil): FilterFn =
  ## `p` as a filter (its margin: the whole layer, as a plug-in reads all of the picture it is
  ## given). Raises `PsPluginError` as `runPsPlugin`.
  result = proc (src: Img; inner: Rect): Img = runPsPlugin(p, src, inner, showDialog, parent)
