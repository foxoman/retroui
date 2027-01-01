## Memory: how much the device has and has free, how much this program
## uses -- and budgets for caches that follow them, so a program keeps what
## makes it fast (decoded pictures, pages, thumbnails) while there is room
## and lets it go when the device runs short or the program is sent to the
## background.
##
## - `deviceMemory`, `freeMemory`, `programMemory`: the numbers, in bytes
##   (0 when the system does not say).
## - `cacheBudget`: a share of the device's memory, between two limits --
##   what one cache may keep.
## - `memoryPressure`: `mpNone`, `mpLow` or `mpCritical`, measured at most
##   every two seconds (call it as often as you like).
## - `onMemoryPressure`: procs called when memory runs short (when the
##   level rises, and again every ten seconds while it stays up) and when
##   the program goes to the background (`mpLow` at least: a phone ends the
##   programs in the background that keep the most). The toolkit's picture
##   cache (`retroui/filewidgets`) is one of them.
## - `memoryReport`: the numbers as a line of text (an About box, a status
##   bar).
## - `RETRO_DEVICE_MB=2048`: the device taken to have 2 GB (the budgets and
##   the pressure as on a small phone).
## - `trimHeap`: the memory the program let go of given back to the system
##   (malloc_trim, Android's M_PURGE). It is done by itself after the caches
##   let go, when the program goes to the background, now and then while it
##   waits for input after its memory grew, and every half minute at most
##   while it is worked without a rest after it grew by 128 MB -- what the
##   system shows as the program's memory follows what it really keeps.
## - `programBudget`: how much the program may hold before its caches are
##   told to let go even with the device far from short (a share of the
##   device's memory, 384 MB to 1.5 GB).
##
## Build programs with `-d:useMalloc` (the examples' config.nims and
## `retroapk` do): Nim's own allocator keeps every page it ever took, on
## each thread, and never gives them back -- a program that decodes many
## pictures on worker threads grows and grows. The toolkit warns at compile
## time without it (`-d:retroNimAlloc` keeps Nim's allocator, quietly).
##
## Linux, Android: /proc. Windows: GlobalMemoryStatusEx and the process's
## working set. macOS, iOS: the device's memory and the program's peak.
##
## .. code-block:: nim
##   import retroui, retroui/memwatch
##   onMemoryPressure(proc (level: MemoryPressure) =
##     if level == mpCritical: myCache.clear() else: myCache.trimHalf())

import std/[strutils, monotimes, times, envvars, algorithm]
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import uirelays/services          # (the system's memory warning: `memoryWarning`)
import core
from typeset import userFontBytes, systemFontBytes, fontMemory, fontsHeld, FaceId, systemLettersDrawn, systemFontsUsed
from gfx import drawingMemory
from gpubackend import gpuBackendFacts, gpuMemoryAsked
from frameprof import profilerFacts, memoryReportHook, pretendPressureHook, profiled, profBegin, profEnd, profOn
import uirelays/target   # (androidApp: an APK, not a program in Termux)
when androidApp: from native import javaKept, javaAvailable, javaNew, javaStatic, javaCall, javaRelease, isNil, toJArg
import offframe                   # (0.99.26: memory's parts sampled on the kit's own thread)
import std/locks
when not defined(windows): from std/os import getAppFilename

when not defined(useMalloc) and not defined(retroNimAlloc) and not defined(nimscript):
  {.warning: "retroui: build with -d:useMalloc (the program's memory otherwise only grows: Nim's " &
             "allocator never gives pages back); -d:retroNimAlloc keeps Nim's allocator".}

when defined(useMalloc) and defined(android):
  # (mallopt came with Android 8: looked up as the program runs, so the
  # program still starts on Android 7)
  var RTLD_DEFAULT {.importc, header: "<dlfcn.h>".}: pointer
  proc dlsym(h: pointer; name: cstring): pointer {.importc, header: "<dlfcn.h>".}
  type MalloptFn = proc (param, value: cint): cint {.cdecl, gcsafe.}
  proc c_mallopt(param, value: cint): cint =
    let f = cast[MalloptFn](dlsym(RTLD_DEFAULT, "mallopt"))
    if f != nil: f(param, value) else: 0
elif defined(useMalloc) and defined(linux):
  proc c_mallopt(param, value: cint): cint {.importc: "mallopt", header: "<malloc.h>".}
when defined(useMalloc) and defined(linux) and not defined(android):
  proc c_malloc_trim(pad: csize_t): cint {.importc: "malloc_trim", header: "<malloc.h>".}
  # (big blocks -- pictures -- always mapped on their own, so freeing one
  # gives it back at once; glibc's threshold would otherwise rise to 32 MB
  # and keep them in its heap)
  discard c_mallopt(-3, 4 * 1024 * 1024)      # M_MMAP_THRESHOLD

type
  MemoryPressure* = enum
    ## How short the device is of memory (`memoryPressure`, `onMemoryPressure`).
    mpNone = "plenty"          ## room enough
    mpLow = "low"              ## caches should keep only what is on screen
    mpCritical = "critical"    ## let everything go that can be made again

  MemoryNumbers* = object
    ## Bytes; 0 when the system does not say.
    device*: int64             ## the device's memory
    free*: int64               ## ... free for programs (with what the system can give back)
    program*: int64            ## this program's (resident)

const MB = 1024'i64 * 1024

# ---- the numbers ------------------------------------------------------------------------------

when defined(windows):
  type
    MemStatusEx {.pure.} = object
      dwLength, dwMemoryLoad: uint32
      totalPhys, availPhys, totalPageFile, availPageFile, totalVirtual, availVirtual,
        availExtendedVirtual: uint64
    ProcessCounters {.pure.} = object
      cb, pageFaultCount: uint32
      peakWorkingSetSize, workingSetSize, quotaPeakPagedPoolUsage, quotaPagedPoolUsage,
        quotaPeakNonPagedPoolUsage, quotaNonPagedPoolUsage, pagefileUsage, peakPagefileUsage: uint
  proc globalMemoryStatusEx(p: ptr MemStatusEx): int32 {.stdcall, winapi: "kernel32",
    importc: "GlobalMemoryStatusEx".}
  proc getCurrentProcess(): int {.stdcall, winapi: "kernel32", importc: "GetCurrentProcess".}
  proc k32GetProcessMemoryInfo(h: int; p: ptr ProcessCounters; cb: uint32): int32 {.stdcall,
    winapi: "kernel32", importc: "K32GetProcessMemoryInfo".}
elif defined(macosx) or defined(ios):
  proc sysctlbyname(name: cstring; oldp: pointer; oldlenp: ptr csize_t; newp: pointer;
                    newlen: csize_t): cint {.importc, header: "<sys/sysctl.h>".}
  type RUsage {.importc: "struct rusage", header: "<sys/resource.h>".} = object
    ru_maxrss: clong
  proc getrusage(who: cint; usage: ptr RUsage): cint {.importc, header: "<sys/resource.h>".}
else:
  proc sysconf(name: cint): clong {.importc, header: "<unistd.h>".}
  proc c_fopen(path, mode: cstring): pointer {.importc: "fopen", header: "<stdio.h>".}
  proc c_fread(p: pointer; size, n: csize_t; f: pointer): csize_t {.importc: "fread", header: "<stdio.h>".}
  proc c_fclose(f: pointer): cint {.importc: "fclose", header: "<stdio.h>".}
  var SC_PAGESIZE {.importc: "_SC_PAGESIZE", header: "<unistd.h>".}: cint

when not (defined(windows) or defined(macosx) or defined(ios)):
  var procText: string    # (a /proc file's text, its room kept)

  proc readProc(path: cstring): bool =
    ## (a small /proc file read into `procText`: nothing allocated once its room is there)
    let f = c_fopen(path, "r")
    if f == nil: return false
    procText.setLen(4096)
    let n = c_fread(addr procText[0], 1, csize_t(procText.len), f)
    discard c_fclose(f)
    procText.setLen(int(n))
    n > 0

  proc procNumber(after: string): int64 =
    ## (the number after `after` in `procText`, 0 when it is not there)
    var i = procText.find(after)
    if i < 0: return 0
    i += after.len
    while i < procText.len and procText[i] == ' ': inc i
    while i < procText.len and procText[i] in {'0' .. '9'}:
      result = result * 10 + int64(ord(procText[i]) - ord('0'))
      inc i

proc measure(): MemoryNumbers =
  when defined(windows):
    var s = MemStatusEx(dwLength: uint32(sizeof(MemStatusEx)))
    if globalMemoryStatusEx(addr s) != 0:
      result.device = int64(s.totalPhys)
      result.free = int64(s.availPhys)
    var c = ProcessCounters(cb: uint32(sizeof(ProcessCounters)))
    try:
      if k32GetProcessMemoryInfo(getCurrentProcess(), addr c, c.cb) != 0:
        result.program = int64(c.workingSetSize)
    except CatchableError: discard
  elif defined(macosx) or defined(ios):
    var mem: uint64
    var n = csize_t(sizeof(mem))
    if sysctlbyname("hw.memsize", addr mem, addr n, nil, 0) == 0: result.device = int64(mem)
    var u: RUsage
    if getrusage(0, addr u) == 0: result.program = int64(u.ru_maxrss)   # (bytes there)
  else:
    # (0.99.5: read into a buffer kept, the numbers found in it -- nothing allocated every two
    # seconds)
    if readProc("/proc/meminfo"):
      result.device = procNumber("MemTotal:") * 1024     # (in kB there)
      result.free = procNumber("MemAvailable:") * 1024
    if readProc("/proc/self/statm"):
      var page = int64(sysconf(SC_PAGESIZE))
      if page <= 0: page = 4096
      result.program = procNumber(" ") * page             # (the second number: what is resident)

var
  last: MemoryNumbers
  lastAt = MonoTime()
  measured = false
  testLevel = -1                  # (`pretendMemoryPressure`)

let pretendDevice = (try: parseBiggestInt(getEnv("RETRO_DEVICE_MB")) except ValueError: 0'i64) * MB
  ## (RETRO_DEVICE_MB=2048: a device of 2 GB, the program alone on it -- the
  ## caches' budgets and the pressure as on a small phone; `tools/soak.sh`)

proc memoryNumbers*(): MemoryNumbers =
  ## The device's memory, what is free, what this program uses (measured
  ## at most every two seconds). `RETRO_DEVICE_MB=N`: a device of N MB.
  let now = getMonoTime()
  if not measured or (now - lastAt).inMilliseconds >= 2000:
    last = measure()
    if pretendDevice > 0:
      last.device = pretendDevice
      last.free = max(0'i64, pretendDevice - last.program)
    lastAt = now
    measured = true
  last

proc deviceMemory*(): int64 = memoryNumbers().device
  ## The device's memory in bytes (0: not known).

proc freeMemory*(): int64 = memoryNumbers().free
  ## The memory free for programs in bytes, with what the system can give
  ## back at once (0: not known).

proc programMemory*(): int64 = memoryNumbers().program
  ## The memory this program uses in bytes (resident; on macOS its peak; 0:
  ## not known).

when defined(useMalloc) and defined(linux) and not defined(android):
  # (glibc's mallinfo2 -- 2.33 on -- looked up as the program runs: all its threads' heaps)
  type MallInfo2 = object
    arena, ordblks, smblks, hblks, hblkhd, usmblks, fsmblks, uordblks, fordblks, keepcost: csize_t
  type MallInfo2Fn = proc (): MallInfo2 {.cdecl, gcsafe.}
  var RTLD_DEFAULT_G {.importc: "RTLD_DEFAULT", header: "<dlfcn.h>".}: pointer
  proc dlsymG(h: pointer; name: cstring): pointer {.importc: "dlsym", header: "<dlfcn.h>".}
  let mallinfo2Fn = cast[MallInfo2Fn](dlsymG(RTLD_DEFAULT_G, "mallinfo2"))

proc heapHeld*(): int64 =
  ## The bytes the program's memory allocator has handed out and that are not let go of yet --
  ## what it holds, without what it let go of and the system did not take back (Linux with
  ## glibc 2.33 or later and `-d:useMalloc`; 0 elsewhere). What `tools/soak.sh` judges a
  ## leak by.
  when defined(useMalloc) and defined(linux) and not defined(android):
    if mallinfo2Fn != nil:
      let m = mallinfo2Fn()
      return int64(m.uordblks) + int64(m.hblkhd)
  0

proc cacheBudget*(share = 0.03; lo = 16 * MB; hi = 192 * MB): int64 =
  ## What a cache may keep: `share` of the device's memory, no less than
  ## `lo` and no more than `hi` (bytes). Not known: 64 MB.
  let d = deviceMemory()
  if d <= 0: return clamp(64 * MB, lo, hi)
  clamp(int64(float(d) * share), lo, hi)

proc programBudget*(): int64 =
  ## How much the program may hold before its caches let go (`mpLow`)
  ## while the device still has room: a tenth of the device's memory, 384
  ## MB to 1.5 GB (1 GB when not known).
  let d = memoryNumbers().device
  if d <= 0: 1024 * MB else: clamp(d div 10, 384 * MB, 1536 * MB)

proc purgeHeap() =
  when defined(useMalloc) and defined(android):
    discard c_mallopt(-101, 0)                   # M_PURGE (Android 9+; ignored before)
  elif defined(useMalloc) and defined(linux):
    discard c_malloc_trim(0)

proc trimHeap*() =
  ## Gives the memory the program let go of back to the system (glibc's
  ## malloc_trim, Android's M_PURGE); a few milliseconds.
  purgeHeap()
  measured = false

proc pressureOf(n: MemoryNumbers): MemoryPressure =
  if n.device <= 0: return mpNone
  if n.free > 0:
    let f = n.free.float / n.device.float
    if f < 0.04 or n.free < 64 * MB: return mpCritical
    if f < 0.08 or n.free < 160 * MB: result = mpLow
  if n.program > 0:
    let p = n.program.float / n.device.float
    if p > 0.6: result = mpCritical; return
    if p > 0.4: result = mpLow

var warnedAt = MonoTime()        # (the system's own warning: Android's onLowMemory, iOS's)

proc memoryPressure*(): MemoryPressure =
  ## How short the device is of memory now -- what the system says too (a phone's memory
  ## warning: very short for ten seconds after it).
  if testLevel >= 0: return MemoryPressure(testLevel)
  if systemRelays.memoryWarning != nil and systemRelays.memoryWarning() > 0: warnedAt = getMonoTime()
  if warnedAt != MonoTime() and (getMonoTime() - warnedAt).inSeconds < 10: return mpCritical
  pressureOf(memoryNumbers())

proc pretendMemoryPressure*(level: MemoryPressure; on = true) =
  ## For tests: `memoryPressure` says `level` until called with `on = false`.
  testLevel = if on: ord(level) else: -1
  measured = false

proc mb(b: int64): string =
  if b >= 1024 * MB: formatFloat(b.float / float(1024 * MB), ffDecimal, 1) & " GB"
  else: $(b div MB) & " MB"

proc sizeText(b: int64): string =
  if b >= MB: formatFloat(b.float / float(MB), ffDecimal, 1) & " MB"
  else: $((b + 1023) div 1024) & " KB"

when not defined(windows):
  let appFile = getAppFilename()   # (the program's own path, once)

proc hasAny(n: string; words: openArray[string]): bool =
  for w in words:
    if w in n: return true

proc mapPartLow(n, name: string): string =
  ## (`mapPart` of a name already in lower case `n`: nothing made)
  template has(words: openArray[string]): bool = hasAny(n, words)
  # (0.99.51: the program first: one in a folder named "vulkan" was the GPU's driver)
  if n.endsWith("libmain.so") or (when defined(windows): false else: name == appFile):
    "the program's own code"
  elif has(["kgsl", "/dev/mali", "libmali", "[anon:mali", "/dev/dri", "dmabuf", "dma_buf", "gralloc",
          "vulkan", "libgles", "libegl", "libglx", "libgl.so", "libgl_", "adreno", "libgsl", "glnext",
          "maleoon", "libpvr", "libdrm", "gallium", "_dri.so", "/dri/", "nvidia", "libgbm"]):
    "the GPU's driver"
  elif has(["jit-cache", "jit-zygote", "dalvik-jit"]): "Java: code made as it runs (JIT)"
  elif has(["[anon:dalvik", "dalvik-main", "dalvik-large", "dalvik-zygote", "dalvik-non", "dalvik-alloc",
            "dalvik-free"]):
    "Java: its heap"
  elif has(["/data/app/", "/data/data/", "/data/user/"]) and
       has([".dex", ".vdex", ".odex", ".oat", ".art", ".jar", ".apk"]):
    "Java: the app's own code (dex)"
  elif has([".dex", ".vdex", ".odex", ".oat", ".art", ".jar", ".apk", "dalvik", "/system/framework/"]):
    "Java: the system's code (shared with every app)"
  elif has(["[heap]", "[anon:libc_malloc", "[anon:scudo", "[anon:jemalloc", "[anon:gwp-asan"]):
    "the native heap"
  elif has(["[stack", "stack_and_tls", "signal stack"]): "stacks"
  elif has([".ttf", ".otf", ".ttc", "/fonts/"]): "fonts mapped"
  elif ".so" in n: "libraries"
  else: "the rest"

proc mapPart(name: string): string =
  ## (a mapping of the program's memory, by its name in /proc/self/smaps: whose it is)
  mapPartLow(name.toLowerAscii, name)

when not (defined(windows) or defined(macosx) or defined(ios) or defined(wasm)):
  var smapsText {.threadvar.}, smapsName {.threadvar.}, smapsLow {.threadvar.}: string
    # (each thread's -- the kit's, or a test's --: their room kept from sample to sample)

proc residentParts(): seq[(string, int64)] =
  ## (0.99.26) What is resident, by whose it is as the system's map names it (`mapPart`) -- the
  ## anonymous memory with no name apart --, in bytes. Reads /proc/self/smaps a piece at a time
  ## (64 KB, its room kept: a GPU driver's process maps megabytes of it), off the frame; a sample
  ## once a minute makes a few strings, not thousands.
  when not (defined(windows) or defined(macosx) or defined(ios) or defined(wasm)):
    let f = c_fopen("/proc/self/smaps", "r")
    if f == nil: return
    if smapsText.len < 65536: smapsText.setLen(65536)
    var have = 0                        # (bytes in the buffer: a line cut by the last read first)
    var k = -1
    var ended = false
    while not ended:
      let n = int(c_fread(addr smapsText[have], 1, csize_t(smapsText.len - have), f))
      if n <= 0: ended = true
      let stop = have + max(n, 0)
      var i = 0
      while i < stop:
        var e = i
        while e < stop and smapsText[e] != '\n': inc e
        if e == stop and not ended:
          break                         # (a line the next read ends)
        if e > i:
          if smapsText[i] in HexDigits:
            # (a mapping: address, rights, offset, device, inode, then its name -- the sixth field)
            var j = i
            var field = 0
            while j < e and field < 5:
              while j < e and smapsText[j] != ' ': inc j
              while j < e and smapsText[j] == ' ': inc j
              inc field
            smapsName.setLen(0)
            smapsLow.setLen(0)
            var t = e
            while t > j and smapsText[t - 1] == ' ': dec t
            for x in j ..< t:
              smapsName.add smapsText[x]
              smapsLow.add toLowerAscii(smapsText[x])
            var part = mapPartLow(smapsLow, smapsName)
            if part == "the rest" and smapsName.len == 0: part = "the rest, no name"
            k = -1
            for q in 0 ..< result.len:
              if result[q][0] == part: k = q
            if k < 0:
              result.add (part, 0'i64)
              k = result.high
          elif e - i > 4 and smapsText[i] == 'R' and smapsText[i + 1] == 's' and
               smapsText[i + 2] == 's' and smapsText[i + 3] == ':' and k >= 0:
            var x = i + 4
            while x < e and smapsText[x] == ' ': inc x
            var kb = 0'i64
            while x < e and smapsText[x] in {'0' .. '9'}:
              kb = kb * 10 + int64(ord(smapsText[x]) - ord('0'))
              inc x
            if kb >= 32768 and result[k][0] == "the rest":
              # (0.99.50: a big one of no known kind by its own name -- a soak's log said "the rest 456 MB")
              result.add ("the rest, " & smapsName, kb * 1024)
            else: result[k][1] += kb * 1024
        i = e + 1
      # (the cut line to the front, the next read after it)
      have = 0
      if i < stop:
        if stop - i >= smapsText.len: break        # (a line longer than the buffer: none is)
        moveMem(addr smapsText[0], addr smapsText[i], stop - i)
        have = stop - i
    discard c_fclose(f)

when androidApp:
  proc androidMemory(): seq[(string, int64)] =
    ## (0.99.26) Android's own count of the app's memory, as `dumpsys meminfo` gives it
    ## (Debug.getMemoryInfo): its Java heap, native heap, code, stacks, graphics -- the GPU's, by
    ## the system's memory tracker, mapped or not --, the rest of its own, the system's; in bytes,
    ## PSS. Tens of ms: off the frame, or for a log.
    if not javaAvailable(): return
    let mi = javaNew("android.os.Debug$MemoryInfo")
    if mi.isNil: return
    discard javaStatic("android.os.Debug", "getMemoryInfo", mi)
    for (key, name) in [("summary.java-heap", "Java heap"), ("summary.native-heap", "native heap"),
                        ("summary.code", "code"), ("summary.stack", "stacks"),
                        ("summary.graphics", "graphics"), ("summary.private-other", "other, its own"),
                        ("summary.system", "the system's"), ("summary.total-pss", "all of it")]:
      let v = javaCall(mi, "getMemoryStat", key)
      try: result.add (name, parseBiggestInt(v) * 1024)
      except ValueError: discard
    javaRelease(mi)

# ---- (0.99.26) which part grows: memory's parts sampled now and then off the frame, the first
# sample after half a minute against the latest -- Dial's tablet grew 7.8 MB a minute, 37.7 MB of
# it named no one's

type PartsSample = object
  at: MonoTime
  parts: seq[(string, int64)]

var
  partsLock: Lock
  partsFirst, partsLast: PartsSample      # (guarded by partsLock)
  partsAsked = MonoTime()                 # (the app's thread's: when a sample was last asked for)
  partsStarted = MonoTime()
var memoryPartsOn* = true
  ## (0.99.26) Memory's parts sampled once a minute on the kit's own thread, for `memoryFacts`'
  ## "grows" line (RETRO_MEMORY_PARTS=0: not).

proc setMemoryParts*(on: bool) =
  ## (0.99.37) Memory's parts sampled, or not, from now on (`memoryPartsOn`: read it).
  memoryPartsOn = on
initLock(partsLock)

proc samplePartsNow(kitParts: seq[(string, int64)]) =
  ## (on the kit's thread: the map's parts, Android's own count, the kit's own beside them)
  var s = PartsSample(at: getMonoTime())
  for p in residentParts(): s.parts.add p
  when androidApp:
    for (n, b) in androidMemory(): s.parts.add ("Android: " & n, b)
  for p in kitParts: s.parts.add p
  withLock partsLock:
    if partsFirst.parts.len == 0: partsFirst = s
    partsLast = s

proc kitParts(): seq[(string, int64)] =
  ## (what the kit holds itself, by part: the app's thread's numbers)
  result.add ("the kit's fonts", fontMemory())
  for (what, bytes) in drawingMemory(): result.add ("the kit's " & what, bytes)
  if gpuMemoryAsked != nil: result.add ("the kit's GPU memory (asked of the API)", gpuMemoryAsked())

proc askPartsSample(kit: seq[(string, int64)]) =
  ## (the sample handed to the kit's thread -- a proc of its own: a closure's captured values are
  ## made as the proc that holds it starts, each frame if `partsTick` held it)
  offFrame("memory: its parts sampled", proc () {.gcsafe.} =
    {.cast(gcsafe).}: samplePartsNow(kit))

proc partsTick(now: MonoTime; resting: bool) =
  ## (the app's thread, each frame: a sample asked for 30 s after the start, then every minute --
  ## every ten minutes while the app is left alone: a sample makes a few strings, and an app at
  ## rest allocates nothing. 0.99.34: a test of frames at rest that ran past a minute under the
  ## sanitizers on a busy machine counted the sample's)
  if not memoryPartsOn: return
  if partsStarted == MonoTime():
    partsStarted = now
    if getEnv("RETRO_MEMORY_PARTS") == "0": memoryPartsOn = false
    return
  let since = (now - partsStarted).inSeconds
  let every = if resting: 600 else: 60
  if since < (if resting: 600 else: 30) or
     (partsAsked != MonoTime() and (now - partsAsked).inSeconds < every): return
  partsAsked = now
  askPartsSample(kitParts())

proc memoryPartsSample*() =
  ## (0.99.26) Memory's parts sampled now, on this thread -- for a test, a log --, as the watch does
  ## once a minute off the frame (`partsGrowth`).
  samplePartsNow(kitParts())

proc memoryPartsLast*(): seq[(string, int64)] =
  ## (0.99.26) The last sample's parts (`memoryPartsSample`, the watch's): the map's, Android's own
  ## count ("Android: ..."), the kit's own ("the kit's ..."), in bytes.
  withLock partsLock: result = partsLast.parts

proc partsGrowth*(atLeastMinutes = 2.0): seq[tuple[part: string; mbPerMinute: float; minutes: float]] =
  ## (0.99.26) Each part of the memory that grew between the first sample (half a minute after the
  ## start) and the latest, `atLeastMinutes` or more apart: by how much a minute -- the leak's owner.
  var a, b: PartsSample
  withLock partsLock:
    a = partsFirst
    b = partsLast
  let mins = float((b.at - a.at).inMilliseconds) / 60000
  if a.parts.len == 0 or mins < atLeastMinutes or mins <= 0: return
  for (name, bytes) in b.parts:
    var before = 0'i64
    for (n0, b0) in a.parts:
      if n0 == name: before = b0
    let rate = float(bytes - before) / float(MB) / mins
    if rate >= 0.1: result.add (name, rate, mins)
  result.sort(proc (x, y: tuple[part: string; mbPerMinute: float; minutes: float]): int =
    cmp(y.mbPerMinute, x.mbPerMinute))

var memoryFactsMore*: seq[proc (): seq[(string, string)] {.nimcall.}]
  ## (0.99.15) The kit's modules' own lines in `memoryFacts` -- the pictures kept
  ## (`retroui/picture`) --: added by each as it is imported.

proc memoryFacts*(): seq[(string, string)] =
  ## (0.99.14) Where the program's memory is, for a log: all it uses (resident), what each part
  ## holds as the system maps it -- the GPU's driver, Java and its code (Android's dex), the native
  ## heap, stacks, fonts mapped, the program's code, the libraries (Linux and Android:
  ## /proc/self/smaps; elsewhere the total alone) --, then what the kit holds itself: its fonts,
  ## the glyphs drawn, the GPU's atlases, pictures, blurs, frame kept and vertices (`drawingMemory`),
  ## the frame's pixels. Reads the system's map each call: tens of milliseconds on a phone -- for
  ## a log, not each frame.
  ##
  ## 0.99.16: beside each part's resident size, what of it is the program's alone (private) and
  ## its fair share of what it shares (PSS) -- resident counts pages every app has mapped (Android's
  ## framework, the system's libraries): 160 MB resident of a small app is mostly those --, and
  ## Java's part apart: its heap, the code it makes as it runs, the app's own dex, the system's.
  var parts: seq[(string, int64)]
  var own, fair: seq[int64]                  # (each part's private bytes and PSS, as `parts`)
  var restNames: seq[(string, int64)]        # (the rest's own bytes, by its mappings' names)
  var total, totalOwn, totalFair = 0'i64
  when not (defined(windows) or defined(macosx) or defined(ios) or defined(wasm)):
    let text = try: readFile("/proc/self/smaps") except IOError, OSError: ""
    var part = ""
    var raw = ""
    for line in text.splitLines:
      if line.len == 0: continue
      let head = line.split(' ', maxsplit = 1)[0]
      if '-' in head and head.allCharsInSet(HexDigits + {'-'}):
        # (a mapping: its address, rights, offset, device, inode, then its name)
        let f = line.splitWhitespace(maxsplit = 5)
        raw = if f.len > 5: f[5].strip else: ""
        part = mapPart(raw)
      elif line.startsWith("Rss:") or line.startsWith("Pss:") or line.startsWith("Private_Clean:") or
           line.startsWith("Private_Dirty:"):
        let at = line.find(':')
        let kb = try: parseBiggestInt(line[at + 1 .. ^1].strip.split(' ')[0]) except ValueError: 0
        var k = -1
        for i, p in parts:
          if p[0] == part: k = i
        if k < 0:
          parts.add (part, 0'i64)
          own.add 0
          fair.add 0
          k = parts.high
        if line[0] == 'R':
          parts[k][1] += kb * 1024
          total += kb * 1024
        elif line[1] == 's':
          fair[k] += kb * 1024
          totalFair += kb * 1024
        else:
          own[k] += kb * 1024
          totalOwn += kb * 1024
          if part == "the rest":
            # (0.99.17: what "the rest" is, by the mappings' own names -- Dial's 24 MB of it unnamed)
            let nm = if raw.len == 0: "(no name: anonymous memory)" else: raw
            var j = -1
            for x in 0 ..< restNames.len:
              if restNames[x][0] == nm: j = x
            if j < 0: restNames.add (nm, kb * 1024) else: restNames[j][1] += kb * 1024
    var order: seq[int]
    for i in 0 ..< parts.len: order.add i
    order.sort(proc (a, b: int): int = cmp(parts[b][1], parts[a][1]))
    var (p2, o2, f2) = (parts, own, fair)
    for n, i in order: (p2[n], o2[n], f2[n]) = (parts[i], own[i], fair[i])
    (parts, own, fair) = (p2, o2, f2)
  # (all of it: the map's own sum where there is one -- the parts add up to it --, else the system's)
  if total <= 0: total = memoryNumbers().program
  proc beside(i: int): string =
    ## (" (its own 12 MB, its share 20 MB)" where the map says)
    if i < own.len and (own[i] > 0 or fair[i] > 0):
      " (its own " & sizeText(own[i]) & ", with its share of what is shared " & sizeText(fair[i]) & ")"
    else: ""
  if total > 0:
    result.add ("resident", sizeText(total) & (if totalFair > 0: " (its own " & sizeText(totalOwn) &
                ", with its share of what is shared " & sizeText(totalFair) & ")" else: ""))
  for i, p in parts:
    if p[1] > 0: result.add ("  " & p[0], sizeText(p[1]) & beside(i))
  if restNames.len > 0:
    restNames.sort(proc (a, b: (string, int64)): int = cmp(b[1], a[1]))
    var said = ""
    for i in 0 ..< min(6, restNames.len):
      if restNames[i][1] <= 0: break
      said.add (if said.len > 0: ", " else: "") & restNames[i][0] & " " & sizeText(restNames[i][1])
    # (0.99.23: beside the memory no one is named for, what of it the kit asked the GPU's API for --
    # the rest of it the driver's, or another's: Dial's tablet, 37.7 MB unnamed and no one's)
    let asked = if gpuMemoryAsked != nil: gpuMemoryAsked() else: 0
    if asked > 0:
      for (nm, b) in restNames:
        if nm == "(no name: anonymous memory)" and b > 0:
          said.add " -- of the unnamed, the kit's own GPU memory (vkAllocateMemory) " & sizeText(asked) &
                   ": the rest the driver's or another's"
    if said.len > 0: result.add ("  the rest, its own by name", said)
  let held = heapHeld()
  if held > 0: result.add ("the allocator holds", sizeText(held))
  let fonts = fontMemory()
  if fonts > 0:
    # (0.99.18: which faces -- a program of one face that holds four says where to look)
    var which = ""
    for (f, b) in fontsHeld():
      which.add (if which.len > 0: ", " else: " -- ") & ($f)[1 .. ^1] & " " & sizeText(b)
    # (... and the fonts handed over as they came, the system's or a file's: the rest of it --
    # an Android app's 7.9 MB said only "Sans 506 KB, User 299 KB")
    let handed = userFontBytes()
    if handed > 0: which.add (if which.len > 0: ", " else: " -- ") & "handed over " & sizeText(handed)
    result.add ("the kit's fonts", sizeText(fonts) & which)
  if systemLettersDrawn() > 0:
    # (0.99.40: the letters no font of the kit's or the app's had, drawn from the system's -- their
    # files mapped, the system's pages)
    var files = ""
    for f in systemFontsUsed():
      let name = f.split('#')[0]
      files.add (if files.len > 0: ", " else: "") & name[max(name.rfind('/'), name.rfind('\\')) + 1 .. ^1] &
                (if f.endsWith("#0"): "" else: " (" & f[f.rfind('#') + 1 .. ^1] & ")")
    result.add ("letters drawn from the system's fonts", $systemLettersDrawn() & ", from " & files)
  for (what, bytes) in drawingMemory():
    if bytes > 0: result.add ("the kit's " & what, sizeText(bytes))
  # (0.99.17: its textures counted by part, beside the GPU API's own count -- which are whose; the
  # GPU's are not in "the rest": on a phone the driver's part holds what it maps)
  var texs = ""
  for (what, n) in drawingTextures():
    if n > 0: texs.add (if texs.len > 0: ", " else: "") & what & " " & $n
  if texs.len > 0: result.add ("the kit's GPU textures", texs)
  # (0.99.61: what the pictures take there, `gpuTextureBudget`'s count, and how much of it the app keeps)
  let (picBytes, picKept) = gpuPictureBytes()
  if picBytes > 0:
    result.add ("pictures on the GPU", sizeText(picBytes) & " of " & sizeText(gpuTextureBudget) & " at most" &
                (if picKept > 0: ", " & sizeText(picKept) & " kept by the app (gpuKeep)" else: ""))
  # (0.99.15: counts beside the sizes -- one that rises frame after frame is the leak)
  if gpuBackendFacts != nil:
    for f in gpuBackendFacts(): result.add f
  when androidApp:
    result.add ("Java objects kept for Nim", $javaKept())
    # (0.99.26: Android's own count beside the map's -- its graphics the GPU's, mapped or not)
    var said = ""
    for (n, b) in androidMemory():
      said.add (if said.len > 0: ", " else: "") & n & " " & sizeText(b)
    if said.len > 0: result.add ("Android's count (PSS)", said)
  # (0.99.26: which parts grew since half a minute after the start, a minute apart or more)
  var grew = ""
  var span = 0.0
  for g in partsGrowth():
    span = g.minutes
    grew.add (if grew.len > 0: ", " else: "") & g.part & " +" & formatFloat(g.mbPerMinute, ffDecimal, 1) &
             " MB a minute"
  if grew.len > 0:
    result.add ("grows (over " & formatFloat(span, ffDecimal, 1) & " minutes)", grew)
  for f in profilerFacts(): result.add f
  for p in memoryFactsMore:
    for f in p(): result.add f

proc memoryReport*(prefix = true): string =
  ## "Memory: 212 MB used by the program, 6.5 GB of 7.8 GB free" (what is
  ## known of it; without "Memory: " unless `prefix`).
  let n = memoryNumbers()
  var parts: seq[string]
  if n.program > 0: parts.add mb(n.program) & tr(" used by the program")
  if n.device > 0:
    parts.add(if n.free > 0: mb(n.free) & tr(" of ") & mb(n.device) & tr(" free")
              else: mb(n.device) & tr(" in the device"))
  if parts.len == 0: "" elif prefix: tr("Memory: ") & parts.join(tr(", ")) else: parts.join(tr(", "))

# ---- telling the caches -----------------------------------------------------------------------

var
  watchers: seq[proc (level: MemoryPressure) {.closure.}]
  told = mpNone
  toldAt = MonoTime()
  wasPaused = false

var
  trimmedAt = MonoTime()
  trimmedSize = 0'i64
  lastInput = MonoTime()
  overToldAt = 0'i64                # (the program's size when told it was over its budget)

proc trimSoon(now: MonoTime) =
  ## (0.99.49: given back on the kit's thread, not in the frame that found it due: M_PURGE is a few
  ## milliseconds on a phone -- 11.4 of a frame of Ramsa TV's player)
  trimmedAt = now
  trimmedSize = memoryNumbers().program
  offFrame(proc () {.gcsafe.} =
    {.cast(gcsafe).}: purgeHeap()
  , "memory: what was let go of given back to the system")

proc trimHeapSoon*() =
  ## (0.99.51) `trimHeap` beside the app's frames, on the kit's own thread: after something large was let go of.
  trimSoon(getMonoTime())

proc tell(level: MemoryPressure) =
  # (0.99.61: still short of it ten seconds after all else was let go of: the pictures the app keeps on the GPU too)
  let still = level == mpCritical and told == mpCritical and (getMonoTime() - toldAt).inSeconds < 60
  told = level
  toldAt = getMonoTime()
  # (0.99.49: named in the report, by the level: "memory watched 11.4 ms" said nothing of which part)
  profiled(if level == mpCritical: "frame: set up: memory watched: the device short of it, caches let go"
           else: "frame: set up: memory watched: the device low on it, caches told to keep less"):
    for w in watchers: w(level)
    # (short of memory, or in the background: the drawing's own caches too --
    # glyphs, icons, buffers -- made again when they are needed)
    if level == mpCritical or ui.paused or ui.hidden: dropDrawingCaches(keptToo = still)
  if ui.paused or ui.hidden:
    trimHeap()                              # (what they let go of: back to the system, before it sleeps)
    trimmedAt = getMonoTime()
    trimmedSize = memoryNumbers().program
  else: trimSoon(getMonoTime())

var heldAccounted*: proc (): int64 {.closure.}
  ## What the program holds on purpose and knows the size of -- its open documents, their
  ## undo steps --: `tools/soak.sh` takes it off what it holds (`RETRO_HELD_LOG`), so a run of
  ## random clicks that opens a big picture is not taken for a leak. nil: nothing. The UI's font
  ## from a file is taken off by the kit itself (`userFontBytes`, 0.95).

let heldLog = getEnv("RETRO_HELD_LOG")
  ## (RETRO_HELD_LOG=FILE: every 20 seconds the caches let go of what can be made again, then a
  ## line "seconds held resident accounted" -- kB -- added to it: tools/soak.sh)
var heldAt = MonoTime()
let heldFrom = getMonoTime()

proc logHeld(now: MonoTime) =
  if heldLog.len == 0 or (now - heldAt).inSeconds < 20: return
  heldAt = now
  # (what is kept to be fast -- pictures, glyphs, pages -- let go: what is left is what is held)
  tell(mpCritical)
  told = mpNone
  let held = heapHeld()
  if held <= 0: return
  measured = false
  # (what the app holds on purpose, the UI's font from a file -- read and laid out, about twice its
  # bytes --, and the system's fonts of letters no other has: a click on a file with Chinese in its
  # name was 58 MB of the nightly's soak)
  let acc = (if heldAccounted != nil: heldAccounted() else: 0'i64) + 2 * userFontBytes() + systemFontBytes()
  try:
    var f: File
    if open(f, heldLog, fmAppend):
      f.writeLine $(now - heldFrom).inSeconds & " " & $(held div 1024) & " " &
                  $(memoryNumbers().program div 1024) & " " & $(acc div 1024)
      f.close()
  except IOError, OSError: discard

proc watchTick() {.nimcall.} =
  # (every frame: cheap -- the numbers are measured every two seconds)
  let now = getMonoTime()
  logHeld(now)
  partsTick(now, resting = (now - lastInput).inMilliseconds >= 2000)
  if ui.pressed or ui.key != KeyNone or ui.wheel != 0 or ui.mouseMoved: lastInput = now
  # (0.99.29: a window put away -- minimized, hidden -- as an app in the background)
  if (ui.paused or ui.hidden) and not wasPaused:
    wasPaused = true
    tell(max(mpLow, memoryPressure()))     # (in the background: keep little)
    return
  if not (ui.paused or ui.hidden): wasPaused = false
  let level = memoryPressure()
  if level == mpNone:
    told = mpNone
    # (the program over its budget, the device not short: the caches told
    # once, and again only when it grew by a quarter more)
    let prog = memoryNumbers().program
    if testLevel < 0 and prog > programBudget() and prog > overToldAt + overToldAt div 4:
      overToldAt = prog
      profiled("frame: set up: memory watched: the caches told to keep less"):
        for w in watchers: w(mpLow)
      trimSoon(now)
      return
    if prog < programBudget() * 3 div 4: overToldAt = 0
    # (resting: what was let go of given back, when the program grew since; worked without
    # a rest -- a long session, a soak's clicks -- when it grew much, every half minute at most)
    trimmedSize = min(trimmedSize, memoryNumbers().program)     # (what the last one gave back)
    let grown = memoryNumbers().program - trimmedSize
    if grown > 128 * MB and (now - trimmedAt).inSeconds >= 30:
      trimSoon(now)
      return
    if grown > 32 * MB:
      if (now - lastInput).inMilliseconds >= 1500 and (now - trimmedAt).inSeconds >= 15:
        trimSoon(now)
      else:
        wakeIn(1600)                        # (a frame when it rests, to give it back then)
    return
  if level > told or (now - toldAt).inSeconds >= 10: tell(level)

proc pretendFor(level: int) {.nimcall.} =
  ## (the script's and the driver's `lowmemory`: taken as so, and told at once)
  pretendMemoryPressure(MemoryPressure(clamp(level, 0, 2)), on = level >= 0)
  if level > 0: tell(MemoryPressure(clamp(level, 0, 2)))
when not defined(retroLean) and not defined(retroTiny): pretendPressureHook = pretendFor      # (the maker's)

proc onMemoryPressure*(p: proc (level: MemoryPressure) {.closure.}) =
  ## `p` is called when the device runs short of memory or the program
  ## holds more than `programBudget` (when the level rises, then every ten
  ## seconds while it stays up) and when the program goes to the background
  ## -- let go of what can be made again.
  watchers.add p

# (every program of the kit watches its memory: the frames' hook. 0.99.47: not a tiny one)
when not defined(retroTiny):
  beginFrameHooks.add watchTick
  nameFrameHook(watchTick, "memory watched")   # (0.99.36: the frame report names it)

# (0.99.11: the drawing's caches by the device's memory -- a 4 GB tablet keeps 61 MB of pictures'
# textures, 20 MB of their smaller copies, 6 MB of glyphs; a desktop as before. The app may set
# them after.)
gpuTextureBudget = int(cacheBudget(0.015, 32 * MB, 160 * MB))
smallCopyBudget = cacheBudget(0.005, 8 * MB, 32 * MB)
glyphCacheBudget = int(cacheBudget(0.0015, 4 * MB, 8 * MB))

proc restTrim() {.nimcall.} = trimHeap()
onRest(restTrim, last = true)     # (the app at rest: what its caches let go of given back)

when not defined(retroLean) and not defined(retroTiny):      # (a script's step: the maker's)
 memoryReportHook = proc (): string {.nimcall.} =
  # (0.99.18: a script's `memory:FILE` step -- RETRO_SCRIPT="wait:3;memory:at-rest.txt;quit":
  # the line `memoryReport` gives, then every fact of `memoryFacts`)
  result = memoryReport() & "\n"
  for (k, v) in memoryFacts(): result.add k & ": " & v & "\n"

proc releaseMemory*(level = mpLow) =
  ## Tells the caches now (a menu command: "Free memory"; the tests).
  tell(level)
