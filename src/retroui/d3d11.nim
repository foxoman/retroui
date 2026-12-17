## The GPU renderer's Direct3D 11 backend (0.99.6) on Windows: frames drawn by Direct3D 11 on the
## window's own swapchain, written straight against it (d3d11backend.c) -- the kit's shaders as HLSL
## made ahead (`retroui/gpushaders`), compiled once and kept in the app's cache folder
## (`retroui/d3dshaders`). `retroui/gfx` brings it on Windows and tries it after Direct3D 12;
## OpenGL, then the CPU, where it cannot start (`gpuDescription` says why). $RETRO_D3D_DEBUG=1: the
## device made with Direct3D's debug layer (Windows' Graphics Tools), what it says written on
## stderr; $RETRO_D3D_WARP=1: WARP, Windows' own on the processor.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(windows):
  import gpubackend, d3dshaders
  import uirelays/coords

  {.compile: "d3d11backend.c".}
  when defined(vcc):
    {.passL: "d3d11.lib dxgi.lib".}
  else:
    {.passL: "-ld3d11 -ldxgi".}

  proc retro_d3d11_start(window: pointer): cint {.importc, cdecl.}
  proc retro_d3d11_stop() {.importc, cdecl.}
  proc retro_d3d11_error(): cstring {.importc, cdecl.}
  proc retro_d3d11_device(): cstring {.importc, cdecl.}
  proc retro_d3d11_version(): cstring {.importc, cdecl.}
  proc retro_d3d11_max_texture(): cint {.importc, cdecl.}
  proc retro_d3d11_calls(): cint {.importc, cdecl.}
  proc retro_d3d11_software(): cint {.importc, cdecl.}
  proc retro_d3d11_level(): cint {.importc, cdecl.}
  proc retro_d3d11_lost(): cint {.importc, cdecl.}
  proc retro_d3d11_program(i: cint; vcode: pointer; vlen: cint; fcode: pointer; flen, bytes: cint): cint {.importc, cdecl.}
  proc retro_d3d11_can_pass(prog: cint): cint {.importc, cdecl.}
  proc retro_d3d11_ready(): cint {.importc, cdecl.}
  proc retro_d3d11_begin(w, h, clear: cint): cint {.importc, cdecl.}
  proc retro_d3d11_new_texture(w, h, kind: cint; data: pointer): cint {.importc, cdecl.}
  proc retro_d3d11_update_texture(t, kind, x, y, w, h: cint; data: pointer) {.importc, cdecl.}
  proc retro_d3d11_free_texture(t: cint) {.importc, cdecl.}
  proc retro_d3d11_target(t, frame: cint) {.importc, cdecl.}
  proc retro_d3d11_clip(x, y, w, h: cint) {.importc, cdecl.}
  proc retro_d3d11_clear(color: uint32; alpha: uint8) {.importc, cdecl.}
  proc retro_d3d11_draw(v: pointer; n: cint; b: pointer; nb: cint; mask, color, blend: cint) {.importc, cdecl.}
  proc retro_d3d11_copy_out(x, y, w, h, dst: cint): cint {.importc, cdecl.}
  proc retro_d3d11_fx(prog, src, dst, ax, ay, aw, ah: cint; params: ptr float32; np, blend: cint): cint {.importc, cdecl.}
  proc retro_d3d11_read_back(x, y, w, h: cint; outp: ptr uint32) {.importc, cdecl.}
  proc retro_d3d11_present(): cint {.importc, cdecl.}
  proc retro_d3d11_present_id(): int64 {.importc, cdecl.}
  proc retro_d3d11_glass_ns(id: int64): int64 {.importc, cdecl.}
  proc retro_d3d11_trim() {.importc, cdecl.}

  static:
    doAssert sizeof(Vtx) == 40 and sizeof(Batch) == 20, "d3d11backend.c's RetroVtx and RetroBatch"

  var
    d11Offscreen = false
    d11Started = false
    d11Window: pointer = nil
    d11Gen = 0
    d11Effects: seq[int8]    # (0.99.34: an app's effects given to the device -- 1, or -1 refused; again at a start)

  proc d11Programs(why: var string): bool =
    let model = if retro_d3d11_level() >= 0xb000: "5_0" else: "4_0"
    d3dCompileAll(model, why, proc (i: int; v, f: string; bytes: int): string =
      if retro_d3d11_program(cint(i), unsafeAddr v[0], cint(v.len), unsafeAddr f[0], cint(f.len),
                             cint(bytes)) == 0: $retro_d3d11_error() else: "")

  proc d11Start(why: var string): bool {.nimcall.} =
    let (ok, w) = d3dWindow(why, d11Offscreen)
    if not ok: return false
    if retro_d3d11_start(w) == 0:
      why = $retro_d3d11_error()
      return false
    d11Effects.setLen(0)
    if not d11Programs(why):
      retro_d3d11_stop()
      return false
    d11Window = w
    d11Started = true
    # (0.99.30: when each frame was on the glass, as DXGI's frame statistics say -- dxgiglass.h)
    gpuPresentId = proc (): int64 {.nimcall.} = retro_d3d11_present_id()
    gpuGlassNs = proc (id: int64): int64 {.nimcall.} = retro_d3d11_glass_ns(id)
    true

  proc d11Stop() {.nimcall.} =
    if d11Started: retro_d3d11_stop()
    d11Started = false
    gpuPresentId = nil
    gpuGlassNs = nil

  proc d11Info(): GpuInfo {.nimcall.} =
    GpuInfo(api: gaD3D11, renderer: $retro_d3d11_device(), version: $retro_d3d11_version(),
            software: retro_d3d11_software() != 0, maxTexture: int(retro_d3d11_max_texture()),
            shaders: "HLSL (DXBC " & (if retro_d3d11_level() >= 0xb000: "5.0" else: "4.0") & ")",
            targets: true, copies: true, blendColor: true)

  proc d11Ready(): bool {.nimcall.} =
    if not d11Started: return false
    if retro_d3d11_lost() != 0:
      # (the device gone -- a driver updated, the GPU reset --: made again, all of it)
      retro_d3d11_stop()
      var why = ""
      if retro_d3d11_start(d11Window) == 0 or not d11Programs(why):
        d11Started = false
        return false
      inc d11Gen
      d11Effects.setLen(0)
    retro_d3d11_ready() != 0

  proc d11Generation(): int {.nimcall.} = d11Gen
  proc d11BufferAge(): int {.nimcall.} = 1     # (the frame's texture is kept: only what changed is drawn)

  proc d11Begin(w, h: int; seeThrough: bool): bool {.nimcall.} =
    retro_d3d11_begin(cint(w), cint(h), cint(ord(seeThrough))) != 0

  proc d11NewTexture(w, h: int; kind: TexKind; data: pointer): Tex {.nimcall.} =
    if kind in {tkEtc2, tkEtc2Alpha}: return Tex(0)   # (0.99.22: ETC2 unpacked for it: `etc2` false)
    Tex(uint32(retro_d3d11_new_texture(cint(w), cint(h), cint(ord(kind)), data)))

  proc d11Update(t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.nimcall.} =
    if kind in {tkEtc2, tkEtc2Alpha}: return
    retro_d3d11_update_texture(cint(uint32(t)), cint(ord(kind)), cint(x), cint(y), cint(w), cint(h), data)

  proc d11Free(t: Tex) {.nimcall.} = retro_d3d11_free_texture(cint(uint32(t)))
  proc d11Target(t: Tex; frame: bool) {.nimcall.} = retro_d3d11_target(cint(uint32(t)), cint(ord(frame)))
  proc d11Clip(r: Rect) {.nimcall.} = retro_d3d11_clip(cint(r.x), cint(r.y), cint(r.w), cint(r.h))
  proc d11Clear(color: uint32; alpha: uint8) {.nimcall.} = retro_d3d11_clear(color, alpha)

  proc d11Draw(v: openArray[Vtx]; b: openArray[Batch]; mask, color: Tex; blend: Blend) {.nimcall.} =
    if v.len == 0 or b.len == 0: return
    retro_d3d11_draw(unsafeAddr v[0], cint(v.len), unsafeAddr b[0], cint(b.len), cint(uint32(mask)),
                     cint(uint32(color)), cint(ord(blend)))

  proc d11CopyOut(src: Rect; dst: Tex): bool {.nimcall.} =
    retro_d3d11_copy_out(cint(src.x), cint(src.y), cint(src.w), cint(src.h), cint(uint32(dst))) != 0

  proc d11Fx(f: FxPass; src, dst: Tex; area: Rect; params: openArray[float32]; blend: Blend): bool {.nimcall.} =
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    retro_d3d11_fx(d3dProgOf(f), cint(uint32(src)), cint(uint32(dst)), cint(area.x), cint(area.y), cint(area.w),
                   cint(area.h), addr ps[0], cint(min(params.len, ps.len)), cint(ord(blend))) != 0

  proc d11Effect(e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.} =
    ## (0.99.34) An app's effect over all of `dst`: its pixel shader compiled the first time, a program
    ## past the kit's
    if not d11Started or e.id >= 32: return false
    if d11Effects.len <= e.id: d11Effects.setLen(e.id + 1)
    if d11Effects[e.id] == 0:
      var why = ""
      let (v, f) = d3dEffectCode(e, (if retro_d3d11_level() >= 0xb000: "5_0" else: "4_0"), why)
      d11Effects[e.id] = if v.len > 0 and f.len > 0 and
                         retro_d3d11_program(cint(d3dEffectSlot + e.id), unsafeAddr v[0], cint(v.len), unsafeAddr f[0],
                                         cint(f.len), cint(e.info.paramBytes)) != 0: 1 else: -1
    if d11Effects[e.id] < 0: return false
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    retro_d3d11_fx(cint(d3dEffectSlot + e.id), cint(uint32(src)), cint(uint32(dst)), 0, 0, 0, 0, addr ps[0],
               cint(min(params.len, ps.len)), cint(ord(blCopy))) != 0

  proc d11CanPass(f: FxPass): bool {.nimcall.} = d11Started and retro_d3d11_can_pass(d3dProgOf(f)) != 0

  proc d11ReadBack(r: Rect; into: var seq[uint32]) {.nimcall.} =
    if r.w <= 0 or r.h <= 0: return
    let n = into.len
    into.setLen(n + r.w * r.h)
    retro_d3d11_read_back(cint(r.x), cint(r.y), cint(r.w), cint(r.h), addr into[n])

  proc d11Present(damage: openArray[Rect]): bool {.nimcall.} = retro_d3d11_present() != 0
  proc d11Trim() {.nimcall.} = retro_d3d11_trim()

  proc d3d11Backend*(): GpuBackend {.nimcall.} =
    ## (0.99.6) The GPU renderer's Direct3D 11 backend (`gpubackend`).
    GpuBackend(api: gaD3D11, start: d11Start, stop: d11Stop, info: d11Info, ready: d11Ready,
               generation: d11Generation, bufferAge: d11BufferAge, begin: d11Begin, newTexture: d11NewTexture,
               updateTexture: d11Update, freeTexture: d11Free, target: d11Target, clip: d11Clip, clear: d11Clear,
               draw: d11Draw, copyOut: d11CopyOut, fx: d11Fx, effect: d11Effect, canPass: d11CanPass, readBack: d11ReadBack,
               present: d11Present, trim: d11Trim, drawCalls: proc (): int {.nimcall.} = int(retro_d3d11_calls()))

  proc d3d11BackendOffscreen*(on = true) =
    ## (0.99.6, for tests) The Direct3D 11 backend draws into a texture of its own, no window.
    d11Offscreen = on

  gpuBackendMakers[gaD3D11] = d3d11Backend
