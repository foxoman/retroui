## The kit's shaders for Direct3D (0.99.6, `retroui/d3d11`, `retroui/d3d12`): the HLSL made ahead
## (`retroui/gpushaders`) compiled to DXBC by Windows' own compiler (d3dcompiler_47, in every
## Windows 10 and 11) the first time a device asks, then kept in the app's cache folder: the next
## start reads them, nothing compiled.
##
## (0.99.33, #15) Compiled on a thread of its own, from the app's start -- while the window is made --
## and waited for a time at most: a compile that does not end (one Windows' compiler stuck on a loop
## it unrolled) passes Direct3D over for the next API, and the next starts of this version skip it.
## (0.99.34) Each compile in a process of its own -- the app's own program, started with
## `--retro-d3d-compile` --, ended when it runs past its time: a stuck compiler costs nothing after.
## (0.99.37) The kit's own shaders come compiled already, for shader model 5 (`d3dbuilt`, made by
## `python3 tools/shaders.py --dxbc`): the first start compiles nothing and Windows' compiler is not
## loaded; a level 10 device's model 4, an app's effects, and a shader the device does not take are
## compiled as before (`d3dBuiltShaders = false`, `RETRO_D3D_BUILT=0`: all of them).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(windows):
  import std/[os, strutils, locks, monotimes, times, osproc]
  from std/cmdline import commandLineParams
  import gpubackend, gpushaders, d3dbuilt
  import uirelays/screen
  import uirelays/drivers/winimport
  import threadstart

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

  var d3dBuiltShaders* = getEnv("RETRO_D3D_BUILT") != "0"
    ## (0.99.37) The kit's shaders taken as they were compiled when the kit was made (`d3dbuilt`), not
    ## compiled on the device; false (`RETRO_D3D_BUILT=0`): compiled by Windows' own compiler, as
    ## before 0.99.37. Read as each shader is asked for.

  proc setD3dBuiltShaders*(on: bool) =
    ## (0.99.37) The kit's shaders taken as compiled with the kit, or compiled on the device
    ## (`d3dBuiltShaders`: read it).
    d3dBuiltShaders = on

  proc builtShader(hlsl, target: string): string =
    ## (the DXBC made with the kit of this very HLSL for `target`; "" none)
    if not d3dBuiltShaders: return ""
    let key = fnv64(target & "\0" & hlsl)
    for b in builtDxbc:
      if b.key == key and b.target == target: return b.code
    ""

  proc keptPath(hlsl, target: string; prefix = "d3d-"): string =
    if gpuCacheFolder.len == 0: ""
    else: gpuCacheFolder / (prefix & toHex(fnv64(gpuKitVersion & "\0" & target & "\0" & hlsl)) & "-" & target & ".dxbc")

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

  const CompileLimitMs = 15_000         # (a compile's time at most -- the slowest seen is under 2 s)
  const HelperArg = "--retro-d3d-compile"
  const ownProcesses = not (compileOption("app", "lib") or compileOption("app", "staticlib"))
    ## (a DLL's "own program" is its host's: there, compiled on the thread as in 0.99.33)

  when ownProcesses:
    # (0.99.34: the app's program started to compile one shader -- `HelperArg TARGET IN OUT` --
    # answers here, as the kit's modules start, before the app's own code runs)
    block helper:
      let args = commandLineParams()
      if args.len == 4 and args[0] == HelperArg:
        var why = ""
        let r = try: compileNow(readFile(args[2]), args[1], why) except CatchableError: ""
        if r.len == 0:
          try: stderr.write why except IOError: discard
          quit(1)
        try: writeFile(args[3], r) except CatchableError: quit(1)
        quit(0)

  proc compileApart(hlsl, target: string; why: var string; killed: var bool): string =
    ## (0.99.34) `hlsl` compiled by the app's program started for it, ended past `CompileLimitMs`
    ## (`killed`); where no process can be started, here, on this thread
    when ownProcesses:
      let dir = getTempDir() / ("retro-d3d-" & $getCurrentProcessId())
      let stem = dir / toHex(fnv64(target & "\0" & hlsl))
      try:
        createDir(dir)
        writeFile(stem & ".hlsl", hlsl)
      except CatchableError:
        return compileNow(hlsl, target, why)
      var p: Process
      try:
        p = startProcess(getAppFilename(), args = [HelperArg, target, stem & ".hlsl", stem & ".dxbc"],
                         options = {poParentStreams})
      except CatchableError, OSError:
        return compileNow(hlsl, target, why)
      let code = try: p.waitForExit(CompileLimitMs) except CatchableError: -1   # (ended past it)
      try: p.close() except CatchableError: discard
      if code == -1:
        killed = true
        why = "Windows' shader compiler did not end " & target & " in " & $(CompileLimitMs div 1000) &
              " seconds: Direct3D passed over"
      elif code == 0:
        result = try: readFile(stem & ".dxbc") except CatchableError: ""
      if result.len == 0 and not killed and why.len == 0: why = "HLSL " & target & ": not compiled"
      for ext in [".hlsl", ".dxbc"]:
        try: removeFile(stem & ext) except CatchableError: discard
    else:
      compileNow(hlsl, target, why)

  # (0.99.33: the compiles asked, done on a thread of their own -- the app's thread waits for its
  # one a time at most, #15; 0.99.34: the thread starts a process for each, ended past its time)
  type D3dJob = object
    hlsl, target, dxbc, why: string
    taken, done, killed: bool
  var jobLock: Lock
  type Shared = object
    jobs: seq[D3dJob]                   # (guarded by jobLock; let go of once the start is done)
  # (0.99.61: never freed by Nim: the thread may be in one as the program ends, its globals destroyed)
  let sh = cast[ptr Shared](allocShared0(sizeof(Shared)))
  template jobs: untyped = sh.jobs
  var worker: Thread[void]
  var workerRuns, workerMade, stuck = false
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
        var killed = false
        let r = compileApart(h, t, why, killed)
        withLock jobLock:
          jobs[at].dxbc = r
          jobs[at].why = why
          jobs[at].killed = killed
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
      workerMade = startThread(worker, work, wait = false)
      if not workerMade: work()          # (0.99.59: no thread: here, now)

  proc stuckPath(): string =
    if gpuCacheFolder.len == 0: "" else: gpuCacheFolder / "d3d-stuck.txt"

  proc stuckBefore(): bool =
    ## (a start of this version found Windows' compiler stuck: Direct3D passed over at once)
    let p = stuckPath()
    if p.len == 0: return false
    try: fileExists(p) and readFile(p).strip == gpuKitVersion except CatchableError: false

  proc d3dShader*(hlsl, target: string; why: var string; fresh = false; prefix = "d3d-"): string =
    ## (`hlsl` as DXBC for `target` -- "vs_5_0", "ps_5_0", "ps_4_0"...: the one kept, else compiled
    ## and kept; `fresh`: compiled again, the kept one thrown away. 0.99.33: compiled on the
    ## compiling thread, waited for 15 seconds at most: longer, Direct3D passed over -- for this
    ## start and this version's next, #15)
    if not fresh and prefix == "d3d-":
      let b = builtShader(hlsl, target)
      if b.len > 0: return b
    let path = keptPath(hlsl, target, prefix)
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
    # (its own time, and the time of the compiles asked before it -- each ended past its own)
    var ahead = 0
    withLock jobLock:
      for k in 0 ..< i:
        if not jobs[k].done: inc ahead
    let until = getMonoTime() + initDuration(milliseconds = CompileLimitMs * (ahead + 1) + 5_000)
    while true:
      var done, killed = false
      withLock jobLock:
        if jobs[i].done:
          done = true
          killed = jobs[i].killed
          result = jobs[i].dxbc
          if result.len == 0: why = jobs[i].why
      if killed:
        stuck = true
        let p = stuckPath()
        if p.len > 0:
          try:
            createDir(parentDir(p))
            writeFile(p, gpuKitVersion & "\n")
          except CatchableError: discard
        return ""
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

  const d3dEffectSlot* = d3dPrograms.len
    ## (0.99.34: an app's effect `e` is program d3dEffectSlot + e.id -- PrAll in the C backends: 32 of them)

  proc d3dEffectCode*(e: GpuEffect; model: string; why: var string): (string, string) =
    ## (0.99.34) An app's effect's two shaders as DXBC of `model`: the passes' vertex shader, its own
    ## pixel shader -- kept as "d3dfx-...", which a start does not throw away as another version's)
    # shortcut: an effect's kept DXBC of an older version stays in the cache folder; swept if many apps' pile up
    if e.id >= 32 or e.hlsl.len == 0: return ("", "")
    let v = d3dShader(fxVertHlsl, "vs_" & model, why)
    if v.len == 0: return ("", "")
    (v, d3dShader(e.hlsl, "ps_" & model, why, prefix = "d3dfx-"))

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
        if builtShader(hlsl, target).len > 0: continue     # (0.99.37: made with the kit)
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
