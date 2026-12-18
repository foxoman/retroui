## The GPU renderer's Direct3D 12 backend (0.99.6) on Windows: frames drawn by Direct3D 12 on the
## window's own swapchain, written straight against it (d3d12backend.c) -- the kit's shaders as HLSL
## made ahead (`retroui/gpushaders`), compiled once and kept in the app's cache folder
## (`retroui/d3dshaders`). `retroui/gfx` brings it on Windows and tries it first; Direct3D 11,
## OpenGL, then the CPU, where it cannot start (`gpuDescription` says why). $RETRO_D3D_DEBUG=1: the
## device made with Direct3D's debug layer (Windows' Graphics Tools), what it says written on
## stderr; $RETRO_D3D_WARP=1: WARP, Windows' own on the processor.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(windows):
  import std/[os, strutils]
  import gpubackend, d3dshaders
  import uirelays/coords

  {.compile: "d3d12backend.c".}
  when defined(vcc):
    {.passL: "d3d12.lib dxgi.lib".}
  else:
    {.passL: "-ld3d12 -ldxgi".}

  proc retro_d3d12_start(window: pointer): cint {.importc, cdecl.}
  proc retro_d3d12_stop() {.importc, cdecl.}
  proc retro_d3d12_error(): cstring {.importc, cdecl.}
  proc retro_d3d12_device(): cstring {.importc, cdecl.}
  proc retro_d3d12_version(): cstring {.importc, cdecl.}
  proc retro_d3d12_max_texture(): cint {.importc, cdecl.}
  proc retro_d3d12_calls(): cint {.importc, cdecl.}
  proc retro_d3d12_software(): cint {.importc, cdecl.}
  proc retro_d3d12_lost(): cint {.importc, cdecl.}
  proc retro_d3d12_program(i: cint; vcode: pointer; vlen: cint; fcode: pointer; flen, bytes: cint): cint {.importc, cdecl.}
  proc retro_d3d12_can_pass(prog: cint): cint {.importc, cdecl.}
  proc retro_d3d12_ready(): cint {.importc, cdecl.}
  proc retro_d3d12_begin(w, h, clear: cint): cint {.importc, cdecl.}
  proc retro_d3d12_new_texture(w, h, kind: cint; data: pointer): cint {.importc, cdecl.}
  proc retro_d3d12_update_texture(t, kind, x, y, w, h: cint; data: pointer) {.importc, cdecl.}
  proc retro_d3d12_free_texture(t: cint) {.importc, cdecl.}
  proc retro_d3d12_target(t, frame: cint) {.importc, cdecl.}
  proc retro_d3d12_clip(x, y, w, h: cint) {.importc, cdecl.}
  proc retro_d3d12_clear(color: uint32; alpha: uint8) {.importc, cdecl.}
  proc retro_d3d12_draw(v: pointer; n: cint; b: pointer; nb: cint; mask, color, blend: cint) {.importc, cdecl.}
  proc retro_d3d12_copy_out(x, y, w, h, dst: cint): cint {.importc, cdecl.}
  proc retro_d3d12_fx(prog, src, dst, ax, ay, aw, ah: cint; params: ptr float32; np, blend: cint): cint {.importc, cdecl.}
  proc retro_d3d12_read_back(x, y, w, h: cint; outp: ptr uint32) {.importc, cdecl.}
  proc retro_d3d12_present(): cint {.importc, cdecl.}
  proc retro_d3d12_present_id(): int64 {.importc, cdecl.}
  proc retro_d3d12_glass_ns(id: int64): int64 {.importc, cdecl.}
  proc retro_d3d12_trim() {.importc, cdecl.}
  proc retro_d3d12_cache(data: pointer; len: cint): cint {.importc, cdecl.}
  proc retro_d3d12_warm(i: cint): cint {.importc, cdecl.}
  proc retro_d3d12_cache_size(): cint {.importc, cdecl.}
  proc retro_d3d12_cache_get(buf: pointer; len: cint): cint {.importc, cdecl.}

  proc d12CachePath(): string =
    ## (0.99.11: the pipelines kept -- by this kit's version: a new kit makes them again)
    if gpuCacheFolder.len > 0: gpuCacheFolder / ("d3d12-" & gpuKitVersion & ".pipelines") else: ""

  proc d12CacheLoad() =
    let path = d12CachePath()
    var data = ""
    if path.len > 0:
      try:
        if fileExists(path): data = readFile(path)
      except CatchableError: data = ""
    discard retro_d3d12_cache(if data.len > 0: addr data[0] else: nil, cint(data.len))

  var d12WarmAt = 0       # (0.99.37: the next of the pipelines made while nothing moves; -1 all made)

  proc d12CacheSave() =
    ## (the pipelines made since kept for the next start -- at rest, in the background, as it stops)
    let path = d12CachePath()
    let n = retro_d3d12_cache_size()
    if path.len == 0 or n <= 0: return
    var data = newString(int(n))
    if retro_d3d12_cache_get(addr data[0], n) == 0: return
    try:
      createDir(parentDir(path))
      for kind, f in walkDir(parentDir(path)):
        if f != path and extractFilename(f).startsWith("d3d12-") and f.endsWith(".pipelines"):
          try: removeFile(f) except CatchableError: discard
      writeFile(path, data)
    except CatchableError: discard

  static:
    doAssert sizeof(Vtx) == 40 and sizeof(Batch) == 20, "d3d12backend.c's RetroVtx and RetroBatch"

  var
    d12Offscreen = false
    d12Started = false
    d12Window: pointer = nil
    d12Gen = 0
    d12Effects: seq[int8]    # (0.99.34: an app's effects given to the device -- 1, or -1 refused; again at a start)

  proc d12Programs(why: var string): bool =
    d3dCompileAll("5_0", why, proc (i: int; v, f: string; bytes: int): string =
      if retro_d3d12_program(cint(i), unsafeAddr v[0], cint(v.len), unsafeAddr f[0], cint(f.len),
                             cint(bytes)) == 0: $retro_d3d12_error() else: "")

  proc d12Start(why: var string): bool {.nimcall.} =
    d12WarmAt = 0
    let (ok, w) = d3dWindow(why, d12Offscreen)
    if not ok: return false
    if retro_d3d12_start(w) == 0:
      why = $retro_d3d12_error()
      return false
    d12CacheLoad()
    d12Effects.setLen(0)
    if not d12Programs(why):
      retro_d3d12_stop()
      return false
    d12Window = w
    d12Started = true
    # (0.99.30: when each frame was on the glass, as DXGI's frame statistics say -- dxgiglass.h)
    gpuPresentId = proc (): int64 {.nimcall.} = retro_d3d12_present_id()
    gpuGlassNs = proc (id: int64): int64 {.nimcall.} = retro_d3d12_glass_ns(id)
    true

  proc d12Stop() {.nimcall.} =
    if d12Started:
      d12CacheSave()
      retro_d3d12_stop()
    d12Started = false
    gpuPresentId = nil
    gpuGlassNs = nil

  proc d12Info(): GpuInfo {.nimcall.} =
    GpuInfo(api: gaD3D12, renderer: $retro_d3d12_device(), version: $retro_d3d12_version(),
            software: retro_d3d12_software() != 0, maxTexture: int(retro_d3d12_max_texture()),
            shaders: "HLSL (DXBC 5.0)",
            targets: true, copies: true, blendColor: true)

  proc d12Ready(): bool {.nimcall.} =
    if not d12Started: return false
    if retro_d3d12_lost() != 0:
      # (the device gone -- a driver updated, the GPU reset --: made again, all of it)
      retro_d3d12_stop()
      var why = ""
      if retro_d3d12_start(d12Window) == 0 or not d12Programs(why):
        d12Started = false
        return false
      inc d12Gen
      d12Effects.setLen(0)
    retro_d3d12_ready() != 0

  proc d12Generation(): int {.nimcall.} = d12Gen
  proc d12BufferAge(): int {.nimcall.} = 1     # (the frame's texture is kept: only what changed is drawn)

  proc d12Begin(w, h: int; seeThrough: bool): bool {.nimcall.} =
    retro_d3d12_begin(cint(w), cint(h), cint(ord(seeThrough))) != 0

  proc d12NewTexture(w, h: int; kind: TexKind; data: pointer): Tex {.nimcall.} =
    if kind in {tkEtc2, tkEtc2Alpha}: return Tex(0)   # (0.99.22: ETC2 unpacked for it: `etc2` false)
    Tex(uint32(retro_d3d12_new_texture(cint(w), cint(h), cint(ord(kind)), data)))

  proc d12Update(t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.nimcall.} =
    if kind in {tkEtc2, tkEtc2Alpha}: return
    retro_d3d12_update_texture(cint(uint32(t)), cint(ord(kind)), cint(x), cint(y), cint(w), cint(h), data)

  proc d12Free(t: Tex) {.nimcall.} = retro_d3d12_free_texture(cint(uint32(t)))
  proc d12Target(t: Tex; frame: bool) {.nimcall.} = retro_d3d12_target(cint(uint32(t)), cint(ord(frame)))
  proc d12Clip(r: Rect) {.nimcall.} = retro_d3d12_clip(cint(r.x), cint(r.y), cint(r.w), cint(r.h))
  proc d12Clear(color: uint32; alpha: uint8) {.nimcall.} = retro_d3d12_clear(color, alpha)

  proc d12Draw(v: openArray[Vtx]; b: openArray[Batch]; mask, color: Tex; blend: Blend) {.nimcall.} =
    if v.len == 0 or b.len == 0: return
    retro_d3d12_draw(unsafeAddr v[0], cint(v.len), unsafeAddr b[0], cint(b.len), cint(uint32(mask)),
                     cint(uint32(color)), cint(ord(blend)))

  proc d12CopyOut(src: Rect; dst: Tex): bool {.nimcall.} =
    retro_d3d12_copy_out(cint(src.x), cint(src.y), cint(src.w), cint(src.h), cint(uint32(dst))) != 0

  proc d12Fx(f: FxPass; src, dst: Tex; area: Rect; params: openArray[float32]; blend: Blend): bool {.nimcall.} =
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    retro_d3d12_fx(d3dProgOf(f), cint(uint32(src)), cint(uint32(dst)), cint(area.x), cint(area.y), cint(area.w),
                   cint(area.h), addr ps[0], cint(min(params.len, ps.len)), cint(ord(blend))) != 0

  proc d12Effect(e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.} =
    ## (0.99.34) An app's effect over all of `dst`: its pixel shader compiled the first time, a program
    ## past the kit's
    if not d12Started or e.id >= 32: return false
    if d12Effects.len <= e.id: d12Effects.setLen(e.id + 1)
    if d12Effects[e.id] == 0:
      var why = ""
      let (v, f) = d3dEffectCode(e, "5_0", why)
      d12Effects[e.id] = if v.len > 0 and f.len > 0 and
                         retro_d3d12_program(cint(d3dEffectSlot + e.id), unsafeAddr v[0], cint(v.len), unsafeAddr f[0],
                                         cint(f.len), cint(e.info.paramBytes)) != 0: 1 else: -1
    if d12Effects[e.id] < 0: return false
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    retro_d3d12_fx(cint(d3dEffectSlot + e.id), cint(uint32(src)), cint(uint32(dst)), 0, 0, 0, 0, addr ps[0],
               cint(min(params.len, ps.len)), cint(ord(blCopy))) != 0

  proc d12CanPass(f: FxPass): bool {.nimcall.} = d12Started and retro_d3d12_can_pass(d3dProgOf(f)) != 0

  proc d12ReadBack(r: Rect; into: var seq[uint32]) {.nimcall.} =
    if r.w <= 0 or r.h <= 0: return
    let n = into.len
    into.setLen(n + r.w * r.h)
    retro_d3d12_read_back(cint(r.x), cint(r.y), cint(r.w), cint(r.h), addr into[n])

  proc d12Present(damage: openArray[Rect]): bool {.nimcall.} = retro_d3d12_present() != 0
  proc d12Trim() {.nimcall.} =
    d12CacheSave()
    retro_d3d12_trim()

  proc d12Warm(): bool {.nimcall.} =
    ## (0.99.37) One more pipeline made while nothing moves -- a pass's, made at its first use, stopped
    ## that frame --; then the pipelines made kept on the disk. False when nothing is left.
    if d12WarmAt >= 0:
      d12WarmAt = int(retro_d3d12_warm(cint(d12WarmAt)))
      if d12WarmAt >= 0: return true
      d12CacheSave()
      return true
    false

  proc d3d12Backend*(): GpuBackend {.nimcall.} =
    ## (0.99.6) The GPU renderer's Direct3D 12 backend (`gpubackend`).
    GpuBackend(api: gaD3D12, start: d12Start, stop: d12Stop, info: d12Info, ready: d12Ready,
               generation: d12Generation, bufferAge: d12BufferAge, begin: d12Begin, newTexture: d12NewTexture,
               updateTexture: d12Update, freeTexture: d12Free, target: d12Target, clip: d12Clip, clear: d12Clear,
               draw: d12Draw, copyOut: d12CopyOut, fx: d12Fx, effect: d12Effect, canPass: d12CanPass, readBack: d12ReadBack,
               present: d12Present, trim: d12Trim, drawCalls: proc (): int {.nimcall.} = int(retro_d3d12_calls()),
               warm: d12Warm)

  proc d3d12BackendOffscreen*(on = true) =
    ## (0.99.6, for tests) The Direct3D 12 backend draws into a texture of its own, no window.
    d12Offscreen = on

  gpuBackendMakers[gaD3D12] = d3d12Backend
