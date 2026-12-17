## The kit's shaders for Direct3D (0.99.6, `retroui/d3d11`, `retroui/d3d12`): the HLSL made ahead
## (`retroui/gpushaders`) compiled to DXBC by Windows' own compiler (d3dcompiler_47, in every
## Windows 10 and 11) the first time a device asks, then kept in the app's cache folder: the next
## start reads them, nothing compiled.
##
## (0.99.33, #15) Compiled on a thread of its own, from the app's start -- while the window is made --
## and waited for a time at most: a compile that does not end (one Windows' compiler stuck on a loop
## it unrolled) passes Direct3D over for the next API, and the next starts of this version skip it.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(windows):
  import std/[os, strutils, locks, monotimes, times]
  import gpubackend, gpushaders
  import uirelays/screen
  import uirelays/drivers/winimport

  proc D3DCompile(src: pointer; len: csize_t; name: cstring; defines, incl: pointer; entry, target: cstring;
                  flags1, flags2: uint32; code, errors: ptr pointer): int32
    {.stdcall, winapi: "d3dcompiler_47", importc.}

  type BlobVt = object
    queryInterface, addRef: pointer
    release: proc (b: pointer): uint32 {.stdcall.}
    getBufferPointer: proc (b: pointer): pointer {.stdcall.}
    getBufferSize: proc (b: pointer): csize_t {.stdcall.}

  proc blobBytes(b: pointer): string =
    ## (a blob's bytes, the blob let go of)
    if b == nil: return ""
    let vt = cast[ptr ptr BlobVt](b)[]
    let n = int(vt.getBufferSize(b))
    result = newString(n)
    if n > 0: copyMem(addr result[0], vt.getBufferPointer(b), n)
    discard vt.release(b)

  proc fnv64(s: string): uint64 =
    result = 0xcbf29ce484222325'u64
    for c in s:
      result = (result xor uint64(ord(c))) * 0x100000001b3'u64

  proc keptPath(hlsl, target: string): string =
    if gpuCacheFolder.len == 0: ""
    else: gpuCacheFolder / ("d3d-" & toHex(fnv64(gpuKitVersion & "\0" & target & "\0" & hlsl)) & "-" & target & ".dxbc")

  proc compileNow(hlsl, target: string; why: var string): string =
    ## (`hlsl` compiled to DXBC for `target`, here and now)
    var code, errs: pointer = nil
    # (D3DCOMPILE_OPTIMIZATION_LEVEL3)
    let hr = D3DCompile(unsafeAddr hlsl[0], csize_t(hlsl.len), "retro", nil, nil, "main", cstring(target),
                        1'u32 shl 15, 0, addr code, addr errs)
    let msg = blobBytes(errs)
    if hr < 0 or code == nil:
      why = "HLSL " & target & ": " & (if msg.len > 0: msg.strip else: "0x" & toHex(uint32(hr)))
      discard blobBytes(code)
      return ""
    blobBytes(code)

  # (0.99.33: the compiles asked, done on a thread of their own -- the app's thread waits for its
  # one a time at most, #15)
  type D3dJob = object
    hlsl, target, dxbc, why: string
    taken, done: bool
  var jobLock: Lock
  var jobs: seq[D3dJob]                 # (guarded by jobLock; let go of once the start is done)
  var worker: Thread[void]
  var workerRuns, workerMade, stuck = false
  const CompileLimitMs = 15_000         # (a compile's time at most -- the slowest seen is under 2 s)
  initLock(jobLock)

  proc work() {.thread.} =
    ## (each compile asked, in turn; none left: the thread ends)
    {.cast(gcsafe).}:
      while true:
        var at = -1
        var h, t: string
        withLock jobLock:
          for i in 0 ..< jobs.len:
            if not jobs[i].taken:
              at = i
              break
          if at < 0:
            workerRuns = false
          else:
            jobs[at].taken = true
            h = jobs[at].hlsl
            t = jobs[at].target
        if at < 0: return
        var why = ""
        let r = compileNow(h, t, why)
        withLock jobLock:
          jobs[at].dxbc = r
          jobs[at].why = why
          jobs[at].done = true

  proc ask(hlsl, target: string; fresh: bool): int =
    ## (the compile of `hlsl` for `target` asked -- one asked before taken, unless `fresh` --, the
    ## thread started if it is not running)
    var start = false
    withLock jobLock:
      result = -1
      if not fresh:
        for i in 0 ..< jobs.len:
          if jobs[i].hlsl == hlsl and jobs[i].target == target: result = i
      if result < 0:
        jobs.add D3dJob(hlsl: hlsl, target: target)
        result = jobs.high
      if not workerRuns:
        workerRuns = true
        start = true
    if start:
      if workerMade: joinThread(worker)  # (the last one ended: nothing left to it)
      workerMade = true
      createThread(worker, work)

  proc stuckPath(): string =
    if gpuCacheFolder.len == 0: "" else: gpuCacheFolder / "d3d-stuck.txt"

  proc stuckBefore(): bool =
    ## (a start of this version found Windows' compiler stuck: Direct3D passed over at once)
    let p = stuckPath()
    if p.len == 0: return false
    try: fileExists(p) and readFile(p).strip == gpuKitVersion except CatchableError: false

  proc d3dShader*(hlsl, target: string; why: var string; fresh = false): string =
    ## (`hlsl` as DXBC for `target` -- "vs_5_0", "ps_5_0", "ps_4_0"...: the one kept, else compiled
    ## and kept; `fresh`: compiled again, the kept one thrown away. 0.99.33: compiled on the
    ## compiling thread, waited for 15 seconds at most: longer, Direct3D passed over -- for this
    ## start and this version's next, #15)
    let path = keptPath(hlsl, target)
    if path.len > 0 and not fresh:
      try:
        if fileExists(path):
          let b = readFile(path)
          if b.len > 32 and b.startsWith("DXBC"): return b
      except CatchableError: discard
    if stuck or stuckBefore():
      stuck = true
      why = "Windows' shader compiler did not end on this computer (a start of " & gpuKitVersion &
            "): Direct3D passed over"
      return ""
    let i = ask(hlsl, target, fresh)
    let until = getMonoTime() + initDuration(milliseconds = CompileLimitMs)
    while true:
      var done = false
      withLock jobLock:
        if jobs[i].done:
          done = true
          result = jobs[i].dxbc
          if result.len == 0: why = jobs[i].why
      if done: break
      if getMonoTime() > until:
        # (its thread left to it -- it cannot be stopped safely --, this version's next starts told)
        stuck = true
        why = "Windows' shader compiler did not end " & target & " in " & $(CompileLimitMs div 1000) &
              " seconds: Direct3D passed over"
        let p = stuckPath()
        if p.len > 0:
          try:
            createDir(parentDir(p))
            writeFile(p, gpuKitVersion & "\n")
          except CatchableError: discard
        return ""
      sleep(1)
    if result.len > 0 and path.len > 0:
      try:
        createDir(parentDir(path))
        writeFile(path, result)
      except CatchableError: discard

  proc d3dLetGo() =
    ## (the compiles done with: their texts let go of, when none is still running)
    withLock jobLock:
      var busy = false
      for j in jobs:
        if not j.done: busy = true
      if not busy: jobs = @[]

  proc d3dKeepOnly*(targets: openArray[(string, string)]) =
    ## (the kept shaders but those of these HLSL and targets thrown away: another version's, another
    ## device's)
    if gpuCacheFolder.len == 0: return
    var keep: seq[string]
    for (hlsl, target) in targets: keep.add extractFilename(keptPath(hlsl, target))
    try:
      for kind, f in walkDir(gpuCacheFolder):
        let n = extractFilename(f)
        if n.startsWith("d3d-") and n.endsWith(".dxbc") and n notin keep:
          try: removeFile(f) except CatchableError: discard
    except CatchableError: discard

  const d3dPrograms = [(mainVertHlsl, mainFragHlsl, mainFragInfo.paramBytes),
                       (blitVertHlsl, blitFragHlsl, blitFragInfo.paramBytes),
                       (fxVertHlsl, downFragHlsl, downFragInfo.paramBytes),
                       (fxVertHlsl, boxFragHlsl, boxFragInfo.paramBytes),
                       (fxVertHlsl, glassFragHlsl, glassFragInfo.paramBytes),
                       (fxVertHlsl, copyFragHlsl, copyFragInfo.paramBytes),
                       (fxVertHlsl, cutFragHlsl, cutFragInfo.paramBytes),
                       (fxVertHlsl, lensFragHlsl, lensFragInfo.paramBytes),
                       (fxVertHlsl, materialFragHlsl, materialFragInfo.paramBytes)]
    ## (as d3d11backend.c and d3d12backend.c number them: the frame's rectangles, then the passes)

  proc d3dProgOf*(f: FxPass): cint =
    case f
    of fxBlit: 1
    of fxDown: 2
    of fxBox: 3
    of fxGlass: 4
    of fxCopy: 5
    of fxCut: 6
    of fxLens: 7
    of fxMaterial: 8

  proc d3dWindow*(why: var string; offscreen: bool): (bool, pointer) =
    ## (the window Direct3D draws on: the driver's -- nil off the screen)
    if offscreen: return (true, nil)
    if windowRelays.nativeWindow == nil:
      why = "the driver does not say what its window is"
      return (false, nil)
    let (kind, _, hwnd) = windowRelays.nativeWindow()
    if kind != "win32" or hwnd == nil:
      why = "the window is not one Direct3D draws on"
      return (false, nil)
    (true, hwnd)

  proc d3dCompileAll*(model: string; why: var string;
                      make: proc (i: int; v, f: string; bytes: int): string): bool =
    ## (every program's two shaders as DXBC of `model` -- "5_0" --, given to the device: one it does
    ## not take compiled again, the kept one thrown away)
    var kept: seq[(string, string)]
    for i, (vs, fs, bytes) in d3dPrograms:
      var fresh = false
      while true:
        let v = d3dShader(vs, "vs_" & model, why, fresh)
        if v.len == 0: return false
        let f = d3dShader(fs, "ps_" & model, why, fresh)
        if f.len == 0: return false
        let no = make(i, v, f, bytes)
        if no.len == 0: break
        if fresh:
          why = no
          return false
        fresh = true
      kept.add (vs, "vs_" & model)
      kept.add (fs, "ps_" & model)
    d3dKeepOnly(kept)
    d3dLetGo()
    true

  proc d3dWarm() {.nimcall.} =
    ## (0.99.33: as the app starts, Direct3D first: every shader not kept asked of the compiling
    ## thread -- compiled while the window is made, the device takes them ready)
    if stuckBefore(): return
    for (vs, fs, bytes) in d3dPrograms:
      for (hlsl, target) in [(vs, "vs_5_0"), (fs, "ps_5_0")]:
        let path = keptPath(hlsl, target)
        if path.len == 0 or not fileExists(path): discard ask(hlsl, target, false)

  proc d3dWarmDone() {.nimcall.} = discard

  proc d3dWarmFinished(): bool {.nimcall.} =
    withLock jobLock:
      result = true
      for j in jobs:
        if not j.done: result = false

  gpuEarly[gaD3D12] = (d3dWarm, d3dWarmDone, d3dWarmFinished)
  gpuEarly[gaD3D11] = (d3dWarm, d3dWarmDone, d3dWarmFinished)
