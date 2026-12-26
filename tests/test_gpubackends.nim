## The GPU's APIs (0.99.5, `retroui/gpubackend`): tried newest first -- each started, its first
## frame drawn and read back --, one that cannot start or draws its first frame wrong passed over
## for the next, with nothing shown, then the CPU; `gpuDescription` says which draws and why; the
## pipelines a backend makes kept in the cache folder for the next start. (RETRO_TEST_GPU_API=vulkan,
## metal, d3d12 or d3d11: that backend's own; else OpenGL where EGL is.)

import std/[os, strutils]
import retroui
import retroui/[gfx, gpubackend, frameprof]
import retroui/uirelays/[eglload, screen]
when defined(windows): import retroui/d3dshaders   # (0.99.39: whether the kit's shaders came built)
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let cache = getTempDir() / "retro-gpubackends-cache"
removeDir(cache)

when defined(macosx) or defined(ios):
  check gpuApisTried()[0] == gaMetal, "on Apple's systems Metal first: " & $gpuApisTried()
elif defined(windows):
  if getEnv("RETRO_TEST_GPU_API").len == 0:
    check gpuApisTried() == @[gaD3D12, gaD3D11, gaGl], "on Windows Direct3D 12, then 11, then OpenGL: " &
          $gpuApisTried()
else:
  if getEnv("RETRO_TEST_GPU_API").len == 0:
    check gpuApisTried() == @[gaVulkan, gaGl], "on Linux and Android Vulkan first, then OpenGL: " & $gpuApisTried()

# ---- a backend that cannot start, one that draws its first frame wrong: passed over ----------------

var askedWrong = 0
const noneApi = when defined(windows): gaMetal else: gaD3D12    # (an API not drawn by here)
proc noStart(why: var string): bool {.nimcall.} =
  why = "not here (a test's)"
  false
proc fakeNone(): GpuBackend {.nimcall.} = GpuBackend(api: noneApi, start: noStart)

proc wrongStart(why: var string): bool {.nimcall.} =
  inc askedWrong
  true
proc wrongInfo(): GpuInfo {.nimcall.} = GpuInfo(api: gaWebGpu, renderer: "a test's GPU that draws nothing",
                                               maxTexture: 4096, targets: true, copies: true, blendColor: true)
proc yes(): bool {.nimcall.} = true
proc zero(): int {.nimcall.} = 0
proc blackBack(r: Rect; into: var seq[uint32]) {.nimcall.} =
  for i in 0 ..< r.w * r.h: into.add 0'u32          # (a frame drawn black: not what was asked)
proc fakeWrong(): GpuBackend {.nimcall.} =
  GpuBackend(api: gaWebGpu, start: wrongStart, stop: proc () {.nimcall.} = discard, info: wrongInfo,
    ready: yes, generation: zero, bufferAge: zero,
    begin: proc (w, h: int; s: bool): bool {.nimcall.} = true,
    newTexture: proc (w, h: int; k: TexKind; d: pointer): Tex {.nimcall.} = Tex(1),
    updateTexture: proc (t: Tex; k: TexKind; x, y, w, h: int; d: pointer) {.nimcall.} = discard,
    freeTexture: proc (t: Tex) {.nimcall.} = discard,
    target: proc (t: Tex; f: bool) {.nimcall.} = discard,
    clip: proc (r: Rect) {.nimcall.} = discard,
    clear: proc (c: uint32; a: uint8) {.nimcall.} = discard,
    draw: proc (v: openArray[Vtx]; b: openArray[Batch]; m, c: Tex; bl: Blend) {.nimcall.} = discard,
    copyOut: proc (r: Rect; t: Tex): bool {.nimcall.} = false,
    fx: proc (f: FxPass; s, d: Tex; a: Rect; p: openArray[float32]; b: Blend): bool {.nimcall.} = false,
    canPass: proc (f: FxPass): bool {.nimcall.} = false,
    readBack: blackBack,
    present: proc (d: openArray[Rect]): bool {.nimcall.} = true,
    trim: proc () {.nimcall.} = discard, drawCalls: zero)

gpuBackendMakers[noneApi] = fakeNone
gpuBackendMakers[gaWebGpu] = fakeWrong

# the API that really draws here, if any
var real: seq[GpuApi]
case getEnv("RETRO_TEST_GPU_API")
of "vulkan": real = @[gaVulkan]
of "metal": real = @[gaMetal]
of "d3d12": real = @[gaD3D12]
of "d3d11": real = @[gaD3D11]
else:
  var egl: Egl
  if egl.openOffscreen(W, H):
    eglload.current = egl
    gpuRelays = GpuRelays(
      startGpu: proc (): bool = true, stopGpu: proc () = discard, swapGpu: proc (): bool = true,
      gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
      gpuIsEs: proc (): bool = true, gpuGeneration: proc (): int = 0, gpuReady: proc (): bool = true)
    real = @[gaGl]

putEnv("RETRO_GPU", "1")
fakeDriver()
startApp("gpubackends", W, H)
gpuCacheFolder = cache
gpuKitVersion = "test"
view = proc () =
  label("Drawn by the newest API that draws right")
  discard button("OK")
setGpuApis(@[noneApi, gaWebGpu] & real)
setGpuMode(gmGpu)
run(3)
check askedWrong == 1, "a backend that started was asked to draw its first frame"
if real.len > 0:
  check drawnWithGpu() and gpuApi() == real[0], "the first that draws its first frame right draws: " &
        gpuDescription()
  check gpuDescription().startsWith("GPU: ") and $real[0] in gpuDescription(), "... and says which: " &
        gpuDescription()
  check "not here (a test's)" in gpuDescription() and "drew the start-up test wrong" in gpuDescription(),
        "... and why the ones tried first do not draw: " & gpuDescription()
  if real[0] == gaVulkan:
    var kept = false
    for kind, f in walkDir(cache):
      # (0.99.25 on: named by the device and its driver, not the kit's version)
      if extractFilename(f).startsWith("vulkan-") and f.endsWith(".pipelines") and getFileSize(f) > 0:
        kept = true
    check kept, "its pipelines kept in the cache folder for the next start"
    # (0.99.17: the report says where they are kept and that they were written -- Ramsa TV's
    # tablet said "none cached" every start, with no word of where)
    let facts = frameReportText()
    check ("Vulkan's pipeline cache: " & cache) in facts and
          ("Vulkan's pipeline cache written: " & cache) in facts,
          "the frame report: where the pipelines are kept, what was read and written"
  elif real[0] == gaMetal:
    var kept = false
    for kind, f in walkDir(cache):
      if extractFilename(f).startsWith("metal-") and getFileSize(f) > 0: kept = true
    check kept or getEnv("CI").len > 0, "its pipelines kept in the cache folder for the next start"
  elif real[0] in {gaD3D12, gaD3D11}:
    var kept = 0
    for kind, f in walkDir(cache):
      if extractFilename(f).startsWith("d3d-") and f.endsWith(".dxbc") and getFileSize(f) > 0: inc kept
    # (0.99.39: since 0.99.37 the kit's shaders come compiled with it -- none compiled here, none
    # kept: this check, still counting what Windows' compiler kept, failed 0.99.37's and 0.99.38's
    # Windows GPU runs)
    when defined(windows):
      if d3dBuiltShaders:
        check kept == 0, "its shaders as compiled with the kit: none compiled here, none kept (" & $kept & ")"
      else:
        check kept >= 9, "its shaders kept compiled in the cache folder for the next start (" & $kept & ")"
else:
  check not drawnWithGpu() and gpuDescription().startsWith("CPU ("), "no API draws here: the CPU, saying why: " &
        gpuDescription()
  check "not here (a test's)" in gpuDescription() and "drew the start-up test wrong" in gpuDescription(),
        "... each one's reason: " & gpuDescription()
if real.len > 0:
  # (0.99.5: a frame of more glyphs than the cache's two places each hold -- some kept for the
  # frame alone, their room kept for the next --, in another size every frame)
  var tick = 0
  view = proc () =
    inc tick
    for i in 0 ..< 24:
      let k = (tick + i * 5) mod 96
      text(4, i * 12, "Sphinx of black quartz, judge my vow 0123456789", ui.theme.text,
           TextStyle(size: 0.6 + float32(k mod 48) * 0.1, bold: k >= 48))
  run(60)
  check drawnWithGpu() and gpuApi() == real[0], "60 frames of type in 96 sizes and faces drawn: " &
        gpuDescription()
  # (0.99.51: its first drawing looked at once for a driver and a version of the kit, the pass kept)
  let kept = cache / "drawn-right.txt"
  check fileExists(kept) and ($real[0] & "\n") in readFile(kept), "the start-up test's pass kept: " &
        readFile(kept).replace("\n", " | ")
  proc again() =
    let was = gpuMode()
    setGpuMode(gmCpu)
    run(2)
    setGpuMode(was)
    run(3)
  again()
  check drawnWithGpu() and gpuApi() == real[0], "started again without it: draws as before"
  writeFile(kept, "another driver's")
  again()
  check drawnWithGpu() and readFile(kept) != "another driver's", "another driver's pass: looked at again"
  # (0.99.51, Now Playing's: a picture turned or at half pixels, its pixels opaque to its border: its edges as soft
  # as the CPU's -- they were cut, in steps; one in several textures without a seam)
  let small = newBitmap(64, 64)
  for i in 0 ..< 64 * 64: small.px[i] = 0xFF00003C'u32 or uint32(200 - (i mod 64) * 2) shl 16
  small.opaque = true
  changed(small)
  let big = newBitmap(700, 700)
  for p in big.px.mitems: p = 0xFF2060C0'u32
  changed(big)
  view = proc () =
    fill(rect(0, 0, W, H), color(255, 255, 255))
    drawBitmapTurned(small, 80, 80, 90, 90, 0.2)
    drawBitmapTurned(big, 250, 130, 180.6, 180.6, 0.06, 200)
    drawBitmapTurned(small, 80.3, 220.4, 70.5, 70.5)
  run(3)
  let onGpu = gpuSnapshot()
  setGpuMode(gmCpu)
  run(3)
  doAssert not drawnWithGpu()
  var far, faded = 0
  for i in 0 ..< W * H:
    for k in 0 .. 2:
      far = max(far, abs(int((onGpu[i] shr (8 * k)) and 255) - int((pixels[i] shr (8 * k)) and 255)))
    if (onGpu[i] and 255) in 0xD0'u32 .. 0xF8'u32: inc faded
  check far <= 6 and faded > 300, "a turned picture's edges as soft as the CPU's (" & $far & " apart at most, " &
        $faded & " pixels between it and the page)"
setGpuApis([])
removeDir(cache)
echo "gpubackends: ", passed, " checks passed"
