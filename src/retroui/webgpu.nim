## The GPU renderer's WebGPU backend (0.99.6) in a web page: frames drawn by WebGPU on the page's
## canvas, written straight against it (retro.js's `RetroWg`, on the page's thread) -- the kit's
## shaders as WGSL made ahead (`retroui/gpushaders`). The page asks for the device before the app
## starts (only when the GPU renderer is wanted: a real GPU, `?gpu=1`); `retroui/gfx` tries it
## first and WebGL 2 where it cannot start or draws its first frame wrong (`gpuDescription` says
## why). `Retro.boot({ webgpu: false })` or `?webgpu=0`: WebGL 2 always.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(wasm):
  import gpubackend, gpushaders
  import uirelays/coords

  proc rw_wg_start(offscreen: cint): cint {.importc, cdecl.}
  proc rw_wg_stop() {.importc, cdecl.}
  proc rw_wg_info(p: pointer; cap: cint): cint {.importc, cdecl.}
  proc rw_wg_max_texture(): cint {.importc, cdecl.}
  proc rw_wg_software(): cint {.importc, cdecl.}
  proc rw_wg_ready(): cint {.importc, cdecl.}
  proc rw_wg_generation(): cint {.importc, cdecl.}
  proc rw_wg_calls(): cint {.importc, cdecl.}
  proc rw_wg_program(i: cint; vs: pointer; vlen: cint; fs: pointer; flen, bytes: cint): cint {.importc, cdecl.}
  proc rw_wg_begin(w, h, clear: cint): cint {.importc, cdecl.}
  proc rw_wg_new_texture(w, h, kind: cint; data: pointer): cint {.importc, cdecl.}
  proc rw_wg_update_texture(t, kind, x, y, w, h: cint; data: pointer) {.importc, cdecl.}
  proc rw_wg_free_texture(t: cint) {.importc, cdecl.}
  proc rw_wg_target(t, frame: cint) {.importc, cdecl.}
  proc rw_wg_clip(x, y, w, h: cint) {.importc, cdecl.}
  proc rw_wg_clear(color: uint32; alpha: cint) {.importc, cdecl.}
  proc rw_wg_draw(v: pointer; n: cint; b: pointer; nb, mask, color, blend: cint) {.importc, cdecl.}
  proc rw_wg_copy_out(x, y, w, h, dst: cint): cint {.importc, cdecl.}
  proc rw_wg_fx(prog, src, dst, ax, ay, aw, ah: cint; params: pointer; np, blend: cint): cint {.importc, cdecl.}
  proc rw_wg_read_back(x, y, w, h: cint; outp: pointer): cint {.importc, cdecl.}
  proc rw_wg_present(): cint {.importc, cdecl.}

  static:
    doAssert sizeof(Vtx) == 40 and sizeof(Batch) == 20, "retro.js's RetroWg reads Vtx and Batch so"

  const wgPrograms = [(mainVertWgsl, mainFragWgsl, mainFragInfo.paramBytes),
                      (blitVertWgsl, blitFragWgsl, blitFragInfo.paramBytes),
                      (fxVertWgsl, downFragWgsl, downFragInfo.paramBytes),
                      (fxVertWgsl, boxFragWgsl, boxFragInfo.paramBytes),
                      (fxVertWgsl, glassFragWgsl, glassFragInfo.paramBytes),
                      (fxVertWgsl, copyFragWgsl, copyFragInfo.paramBytes),
                      (fxVertWgsl, cutFragWgsl, cutFragInfo.paramBytes),
                      (fxVertWgsl, lensFragWgsl, lensFragInfo.paramBytes),
                      (fxVertWgsl, materialFragWgsl, materialFragInfo.paramBytes)]
    ## (as retro.js numbers them: the frame's rectangles, then the passes)

  var
    wgOffscreen = false
    wgStarted = false
    wgEffects: seq[int8]   # (0.99.34: an app's effects given to the device -- 1, or -1 refused)
    wgEffectsGen = -1      # (... for the device of this generation)

  proc wgProgOf(f: FxPass): cint =
    case f
    of fxBlit: 1
    of fxDown: 2
    of fxBox: 3
    of fxGlass: 4
    of fxCopy: 5
    of fxCut: 6
    of fxLens: 7
    of fxMaterial: 8

  proc wgStart(why: var string): bool {.nimcall.} =
    if rw_wg_start(cint(ord(wgOffscreen))) == 0:
      why = "the browser gave no WebGPU device"
      return false
    for i, (vs, fs, bytes) in wgPrograms:
      if rw_wg_program(cint(i), unsafeAddr vs[0], cint(vs.len), unsafeAddr fs[0], cint(fs.len), cint(bytes)) == 0:
        why = "a WGSL program not made"
        rw_wg_stop()
        return false
    wgStarted = true
    true

  proc wgStop() {.nimcall.} =
    if wgStarted: rw_wg_stop()
    wgStarted = false

  proc wgInfo(): GpuInfo {.nimcall.} =
    var name = newString(160)
    name.setLen(int(rw_wg_info(addr name[0], 160)))
    GpuInfo(api: gaWebGpu, renderer: name, version: "1", software: rw_wg_software() != 0,
            maxTexture: int(rw_wg_max_texture()), shaders: "WGSL", targets: true, copies: true, blendColor: true)

  proc wgReady(): bool {.nimcall.} = wgStarted and rw_wg_ready() != 0
  proc wgGeneration(): int {.nimcall.} = int(rw_wg_generation())
  proc wgBufferAge(): int {.nimcall.} = 1     # (the frame's texture is kept: only what changed is drawn)

  proc wgBegin(w, h: int; seeThrough: bool): bool {.nimcall.} =
    rw_wg_begin(cint(w), cint(h), cint(ord(seeThrough))) != 0

  proc wgNewTexture(w, h: int; kind: TexKind; data: pointer): Tex {.nimcall.} =
    Tex(uint32(rw_wg_new_texture(cint(w), cint(h), cint(ord(kind)), data)))

  proc wgUpdate(t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.nimcall.} =
    rw_wg_update_texture(cint(uint32(t)), cint(ord(kind)), cint(x), cint(y), cint(w), cint(h), data)

  proc wgFree(t: Tex) {.nimcall.} = rw_wg_free_texture(cint(uint32(t)))
  proc wgTarget(t: Tex; frame: bool) {.nimcall.} = rw_wg_target(cint(uint32(t)), cint(ord(frame)))
  proc wgClip(r: Rect) {.nimcall.} = rw_wg_clip(cint(r.x), cint(r.y), cint(r.w), cint(r.h))
  proc wgClear(color: uint32; alpha: uint8) {.nimcall.} = rw_wg_clear(color, cint(alpha))

  proc wgDraw(v: openArray[Vtx]; b: openArray[Batch]; mask, color: Tex; blend: Blend) {.nimcall.} =
    if v.len == 0 or b.len == 0: return
    rw_wg_draw(unsafeAddr v[0], cint(v.len), unsafeAddr b[0], cint(b.len), cint(uint32(mask)),
               cint(uint32(color)), cint(ord(blend)))

  proc wgCopyOut(src: Rect; dst: Tex): bool {.nimcall.} =
    rw_wg_copy_out(cint(src.x), cint(src.y), cint(src.w), cint(src.h), cint(uint32(dst))) != 0

  proc wgFx(f: FxPass; src, dst: Tex; area: Rect; params: openArray[float32]; blend: Blend): bool {.nimcall.} =
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    rw_wg_fx(wgProgOf(f), cint(uint32(src)), cint(uint32(dst)), cint(area.x), cint(area.y), cint(area.w),
             cint(area.h), addr ps[0], cint(min(params.len, ps.len)), cint(ord(blend))) != 0

  proc wgEffect(e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.} =
    ## (0.99.34) An app's effect over all of `dst`: its WGSL made a module the first time, a program past
    ## the kit's
    if not wgStarted or e.wgsl.len == 0: return false
    if wgEffectsGen != int(rw_wg_generation()):
      wgEffects.setLen(0)
      wgEffectsGen = int(rw_wg_generation())
    let slot = cint(wgPrograms.len + e.id)
    if wgEffects.len <= e.id: wgEffects.setLen(e.id + 1)
    if wgEffects[e.id] == 0:
      let vs = fxVertWgsl
      wgEffects[e.id] = if rw_wg_program(slot, unsafeAddr vs[0], cint(vs.len), unsafeAddr e.wgsl[0], cint(e.wgsl.len),
                                         cint(e.info.paramBytes)) != 0: 1 else: -1
    if wgEffects[e.id] < 0: return false
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    rw_wg_fx(slot, cint(uint32(src)), cint(uint32(dst)), 0, 0, 0, 0, addr ps[0], cint(min(params.len, ps.len)),
             cint(ord(blCopy))) != 0

  proc wgCanPass(f: FxPass): bool {.nimcall.} = wgStarted

  proc wgReadBack(r: Rect; into: var seq[uint32]) {.nimcall.} =
    if r.w <= 0 or r.h <= 0: return
    let n = into.len
    into.setLen(n + r.w * r.h)
    if rw_wg_read_back(cint(r.x), cint(r.y), cint(r.w), cint(r.h), addr into[n]) == 0:
      into.setLen(n)                     # (the browser could not read it back now)

  proc wgPresent(damage: openArray[Rect]): bool {.nimcall.} = rw_wg_present() != 0
  proc wgTrim() {.nimcall.} = discard

  proc webGpuBackend*(): GpuBackend {.nimcall.} =
    ## (0.99.6) The GPU renderer's WebGPU backend (`gpubackend`).
    GpuBackend(api: gaWebGpu, start: wgStart, stop: wgStop, info: wgInfo, ready: wgReady,
               generation: wgGeneration, bufferAge: wgBufferAge, begin: wgBegin, newTexture: wgNewTexture,
               updateTexture: wgUpdate, freeTexture: wgFree, target: wgTarget, clip: wgClip, clear: wgClear,
               draw: wgDraw, copyOut: wgCopyOut, fx: wgFx, effect: wgEffect, canPass: wgCanPass, readBack: wgReadBack,
               present: wgPresent, trim: wgTrim, drawCalls: proc (): int {.nimcall.} = int(rw_wg_calls()))

  proc webGpuBackendOffscreen*(on = true) =
    ## (0.99.6, for tests) The WebGPU backend draws into a texture of its own, the canvas untouched.
    wgOffscreen = on

  gpuBackendMakers[gaWebGpu] = webGpuBackend
