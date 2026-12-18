## The GPU renderer's Metal backend (0.99.5) on macOS and iOS: frames drawn by Metal on the
## window's view, written straight against Metal (metalbackend.m) -- the kit's shaders as MSL
## made ahead (`retroui/gpushaders`), its pipelines kept in the app's cache folder. `retroui/gfx`
## brings it on Apple's systems and tries it first; OpenGL (NSOpenGL, EAGL), then the CPU, where
## it cannot start (`gpuDescription` says why).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(macosx) or defined(ios):
  import std/[os, monotimes]
  import gpubackend, gpushaders
  import uirelays/[coords, screen]

  {.compile("metalbackend.m", "-fobjc-arc").}
  when defined(ios):
    {.passL: "-framework Metal -framework QuartzCore -framework UIKit".}
  else:
    {.passL: "-framework Metal -framework QuartzCore -framework Cocoa".}

  proc retro_mtl_start(view: pointer; archive: cstring): cint {.importc, cdecl.}
  proc retro_mtl_stop() {.importc, cdecl.}
  proc retro_mtl_error(): cstring {.importc, cdecl.}
  proc retro_mtl_device(): cstring {.importc, cdecl.}
  proc retro_mtl_version(): cstring {.importc, cdecl.}
  proc retro_mtl_max_texture(): cint {.importc, cdecl.}
  proc retro_mtl_calls(): cint {.importc, cdecl.}
  proc retro_mtl_program(i: cint; vsrc, fsrc: cstring; bytes: cint): cint {.importc, cdecl.}
  proc retro_mtl_warm() {.importc, cdecl.}
  proc retro_mtl_early(n: cint; vsrc, fsrc: cstringArray) {.importc, cdecl.}
  proc retro_mtl_early_finished(): cint {.importc, cdecl.}
  proc retro_mtl_early_wait() {.importc, cdecl.}
  proc retro_mtl_can_pass(prog: cint): cint {.importc, cdecl.}
  proc retro_mtl_archive_save() {.importc, cdecl.}
  proc retro_mtl_warm_step(i: cint): cint {.importc, cdecl.}
  proc retro_mtl_ready(): cint {.importc, cdecl.}
  proc retro_mtl_begin(w, h, clear: cint): cint {.importc, cdecl.}
  proc retro_mtl_new_texture(w, h, kind: cint; data: pointer): cint {.importc, cdecl.}
  proc retro_mtl_update_texture(t, kind, x, y, w, h: cint; data: pointer) {.importc, cdecl.}
  proc retro_mtl_free_texture(t: cint) {.importc, cdecl.}
  proc retro_mtl_target(t, frame: cint) {.importc, cdecl.}
  proc retro_mtl_clip(x, y, w, h: cint) {.importc, cdecl.}
  proc retro_mtl_clear(color: uint32; alpha: uint8) {.importc, cdecl.}
  proc retro_mtl_draw(v: pointer; n: cint; b: pointer; nb: cint; mask, color, blend: cint) {.importc, cdecl.}
  proc retro_mtl_copy_out(x, y, w, h, dst: cint): cint {.importc, cdecl.}
  proc retro_mtl_fx(prog, src, dst, ax, ay, aw, ah: cint; params: ptr float32; np, blend: cint): cint {.importc, cdecl.}
  proc retro_mtl_read_back(x, y, w, h: cint; outp: ptr uint32) {.importc, cdecl.}
  proc retro_mtl_present(): cint {.importc, cdecl.}
  proc retro_mtl_present_id(): int64 {.importc, cdecl.}
  proc retro_mtl_glass(no: int64): cdouble {.importc, cdecl.}
  proc retro_mtl_media_now(): cdouble {.importc, cdecl.}

  static:
    doAssert sizeof(Vtx) == 40 and sizeof(Batch) == 20, "metalbackend.m's RetroVtx and RetroBatch"

  var
    mtlOffscreen = false
    mtlStarted = false
    mtlEffects: seq[int8]   # (0.99.34: an app's effects given to the device -- 1, or -1 refused; again at a start)

  proc mtlProgOf(f: FxPass): cint =
    ## (as metalbackend.m numbers them: 0 the frame's rectangles, then the passes)
    case f
    of fxBlit: 1
    of fxDown: 2
    of fxBox: 3
    of fxGlass: 4
    of fxCopy: 5
    of fxCut: 6
    of fxLens: 7
    of fxMaterial: 8

  const mtlProgs = [(mainVertMsl, mainFragMsl, mainFragInfo.paramBytes),
                    (blitVertMsl, blitFragMsl, blitFragInfo.paramBytes),
                    (fxVertMsl, downFragMsl, downFragInfo.paramBytes),
                    (fxVertMsl, boxFragMsl, boxFragInfo.paramBytes),
                    (fxVertMsl, glassFragMsl, glassFragInfo.paramBytes),
                    (fxVertMsl, copyFragMsl, copyFragInfo.paramBytes),
                    (fxVertMsl, cutFragMsl, cutFragInfo.paramBytes),
                    (fxVertMsl, lensFragMsl, lensFragInfo.paramBytes),
                    (fxVertMsl, materialFragMsl, materialFragInfo.paramBytes)]

  proc mtlEarly() {.nimcall.} =
    ## (0.99.34) Every program's MSL compiled ahead on the system's threads as the app starts
    ## (`gpuEarly`): the frames' start on Metal finds them made.
    var vs, fs: seq[string]
    for (v, f, _) in mtlProgs:
      vs.add v
      fs.add f
    let va = allocCStringArray(vs)
    let fa = allocCStringArray(fs)
    retro_mtl_early(cint(mtlProgs.len), va, fa)   # (their text copied there, at once)
    deallocCStringArray(va)
    deallocCStringArray(fa)

  proc mtlEarlyFinished(): bool {.nimcall.} = retro_mtl_early_finished() != 0
  proc mtlEarlyDone() {.nimcall.} = retro_mtl_early_wait()

  gpuEarly[gaMetal] = (mtlEarly, mtlEarlyDone, mtlEarlyFinished)

  var mtlWarmAt = 0       # (0.99.37: the next of the pipelines made while nothing moves; -1 all made)

  proc mtlStart(why: var string): bool {.nimcall.} =
    mtlWarmAt = 0
    var v: pointer = nil
    if not mtlOffscreen:
      if windowRelays.nativeWindow == nil:
        why = "the driver does not say what its window is"
        return false
      let (kind, a, _) = windowRelays.nativeWindow()
      if kind notin ["cocoa", "uikit"] or a == nil:
        why = "the window is not one Metal draws on"
        return false
      v = a
    let archive = if gpuCacheFolder.len > 0: gpuCacheFolder / ("metal-" & gpuKitVersion & ".archive") else: ""
    if retro_mtl_start(v, cstring(archive)) == 0:
      why = $retro_mtl_error()
      return false
    mtlEffects.setLen(0)
    for i, (vs, fs, bytes) in mtlProgs:
      if retro_mtl_program(cint(i), cstring(vs), cstring(fs), cint(bytes)) == 0:
        why = $retro_mtl_error()
        retro_mtl_stop()
        return false
    retro_mtl_warm()
    mtlStarted = true
    # (0.99.30: when each frame was on the glass -- the drawable's presentedTime --, on Nim's clock:
    # how long ago, now, on Core Animation's)
    gpuPresentId = proc (): int64 {.nimcall.} = retro_mtl_present_id()
    gpuGlassNs = proc (id: int64): int64 {.nimcall.} =
      let t = retro_mtl_glass(id)
      if t == 0: -2'i64
      elif t < 0: -1'i64
      else: getMonoTime().ticks - int64((retro_mtl_media_now() - t) * 1e9)
    true

  proc mtlStop() {.nimcall.} =
    if mtlStarted: retro_mtl_stop()
    mtlStarted = false
    gpuPresentId = nil
    gpuGlassNs = nil

  proc mtlInfo(): GpuInfo {.nimcall.} =
    GpuInfo(api: gaMetal, renderer: $retro_mtl_device(), version: $retro_mtl_version(), software: false,
            maxTexture: int(retro_mtl_max_texture()), shaders: "MSL", targets: true, copies: true,
            blendColor: true)

  proc mtlReady(): bool {.nimcall.} = mtlStarted and retro_mtl_ready() != 0
  proc mtlGeneration(): int {.nimcall.} = 0
  proc mtlBufferAge(): int {.nimcall.} = 1     # (the frame's texture is kept: only what changed is drawn)

  proc mtlBegin(w, h: int; seeThrough: bool): bool {.nimcall.} =
    retro_mtl_begin(cint(w), cint(h), cint(ord(seeThrough))) != 0

  proc mtlNewTexture(w, h: int; kind: TexKind; data: pointer): Tex {.nimcall.} =
    if kind in {tkEtc2, tkEtc2Alpha}: return Tex(0)   # (0.99.22: ETC2 unpacked for it: `etc2` false)
    Tex(uint32(retro_mtl_new_texture(cint(w), cint(h), cint(ord(kind)), data)))

  proc mtlUpdate(t: Tex; kind: TexKind; x, y, w, h: int; data: pointer) {.nimcall.} =
    if kind in {tkEtc2, tkEtc2Alpha}: return
    retro_mtl_update_texture(cint(uint32(t)), cint(ord(kind)), cint(x), cint(y), cint(w), cint(h), data)

  proc mtlFree(t: Tex) {.nimcall.} = retro_mtl_free_texture(cint(uint32(t)))

  proc mtlTarget(t: Tex; frame: bool) {.nimcall.} = retro_mtl_target(cint(uint32(t)), cint(ord(frame)))

  proc mtlClip(r: Rect) {.nimcall.} = retro_mtl_clip(cint(r.x), cint(r.y), cint(r.w), cint(r.h))

  proc mtlClear(color: uint32; alpha: uint8) {.nimcall.} = retro_mtl_clear(color, alpha)

  proc mtlDraw(v: openArray[Vtx]; b: openArray[Batch]; mask, color: Tex; blend: Blend) {.nimcall.} =
    if v.len == 0 or b.len == 0: return
    retro_mtl_draw(unsafeAddr v[0], cint(v.len), unsafeAddr b[0], cint(b.len), cint(uint32(mask)),
                   cint(uint32(color)), cint(ord(blend)))

  proc mtlCopyOut(src: Rect; dst: Tex): bool {.nimcall.} =
    retro_mtl_copy_out(cint(src.x), cint(src.y), cint(src.w), cint(src.h), cint(uint32(dst))) != 0

  proc mtlFx(f: FxPass; src, dst: Tex; area: Rect; params: openArray[float32]; blend: Blend): bool {.nimcall.} =
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    retro_mtl_fx(mtlProgOf(f), cint(uint32(src)), cint(uint32(dst)), cint(area.x), cint(area.y), cint(area.w),
                 cint(area.h), addr ps[0], cint(min(params.len, ps.len)), cint(ord(blend))) != 0

  proc mtlEffect(e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.} =
    ## (0.99.34) An app's effect over all of `dst`: its MSL compiled the first time, a program past the
    ## kit's (metalbackend.m's PrAll: 32 of them)
    if not mtlStarted or e.id >= 32 or e.msl.len == 0: return false
    let slot = cint(mtlProgs.len + e.id)
    if mtlEffects.len <= e.id: mtlEffects.setLen(e.id + 1)
    if mtlEffects[e.id] == 0:
      mtlEffects[e.id] = if retro_mtl_program(slot, cstring(fxVertMsl), cstring(e.msl), cint(e.info.paramBytes)) != 0: 1
                         else: -1
    if mtlEffects[e.id] < 0: return false
    var ps: array[32, float32]
    for i in 0 ..< min(params.len, ps.len): ps[i] = params[i]
    retro_mtl_fx(slot, cint(uint32(src)), cint(uint32(dst)), 0, 0, 0, 0, addr ps[0], cint(min(params.len, ps.len)),
                 cint(ord(blCopy))) != 0

  proc mtlCanPass(f: FxPass): bool {.nimcall.} = mtlStarted and retro_mtl_can_pass(mtlProgOf(f)) != 0

  proc mtlReadBack(r: Rect; into: var seq[uint32]) {.nimcall.} =
    if r.w <= 0 or r.h <= 0: return
    let n = into.len
    into.setLen(n + r.w * r.h)
    retro_mtl_read_back(cint(r.x), cint(r.y), cint(r.w), cint(r.h), addr into[n])

  proc mtlPresent(damage: openArray[Rect]): bool {.nimcall.} = retro_mtl_present() != 0

  proc mtlTrim() {.nimcall.} = retro_mtl_archive_save()

  proc mtlWarm(): bool {.nimcall.} =
    ## (0.99.37) One more pipeline made while nothing moves -- a pass's, made at its first use, stopped
    ## that frame --; then the pipelines made kept in the binary archive. False when nothing is left.
    if mtlWarmAt < 0: return false
    mtlWarmAt = int(retro_mtl_warm_step(cint(mtlWarmAt)))
    if mtlWarmAt < 0: retro_mtl_archive_save()
    true

  proc metalBackend*(): GpuBackend {.nimcall.} =
    ## (0.99.5) The GPU renderer's Metal backend (`gpubackend`).
    GpuBackend(api: gaMetal, start: mtlStart, stop: mtlStop, info: mtlInfo, ready: mtlReady,
               generation: mtlGeneration, bufferAge: mtlBufferAge, begin: mtlBegin, newTexture: mtlNewTexture,
               updateTexture: mtlUpdate, freeTexture: mtlFree, target: mtlTarget, clip: mtlClip, clear: mtlClear,
               draw: mtlDraw, copyOut: mtlCopyOut, fx: mtlFx, effect: mtlEffect, canPass: mtlCanPass, readBack: mtlReadBack,
               present: mtlPresent, trim: mtlTrim, drawCalls: proc (): int {.nimcall.} = int(retro_mtl_calls()),
               warm: mtlWarm)

  proc metalBackendOffscreen*(on = true) =
    ## (0.99.5, for tests) The Metal backend draws into a texture of its own, no window.
    mtlOffscreen = on

  gpuBackendMakers[gaMetal] = metalBackend
