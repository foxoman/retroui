## An app's own shader effects (0.99.34, `retroui/effects`): written once in GLSL, made by
## `tools/shaders.py --effect` into every backend's language, drawn by the GPU's backend that draws
## here -- OpenGL where EGL is, or RETRO_TEST_GPU_API's (Vulkan, Metal, Direct3D) -- and by the app's
## Nim proc on the processor: the same pixels; drawn once while nothing it reads changes, every frame
## while it moves (`uTime`).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, strutils]
import retroui
import retroui/[effects, gpubackend]
import retroui/uirelays/[eglload, screen]
import harness
import ../examples/effects/[stripesfx, ripplefx]

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const box = rect(40, 40, 160, 80)
let Top = [1'f32, 0, 0, 1]          # (red)
let Foot = [0'f32, 0, 1, 1]         # (blue)
let under = newBitmap(160, 80, 0xFF00FF00'u32)    # (green)
var width = 10'f32
var moving = false

# ---- the block laid out as the shader has it: uTop at 16, past uWidth's padding ----------------
block layout:
  let b = effectBlock(stripesEffect, 160, 80, 0, [10'f32, 1, 0, 0, 1, 0, 0, 1, 1])
  check b.len == 12 and b[0] == 160 and b[1] == 80 and b[2] == 10 and b[4] == 1 and b[8] == 0 and b[10] == 1,
        "the block as the shader lays it out: uSize the kit's, the app's numbers past the padding (" & $b & ")"
  check not stripesEffect.moves and rippleEffect.moves, "an effect with uTime moves; one without stands still"
  check "picture(" in readFile(currentSourcePath().parentDir / ".." / "examples" / "effects" / "stripes.frag") and
        stripesEffect.spirv.len > 0 and stripesEffect.es100.len > 0 and stripesEffect.msl.len > 0 and
        stripesEffect.hlsl.len > 0 and stripesEffect.wgsl.len > 0,
        "made into every backend's language: SPIR-V, GLSL ES, MSL, HLSL, WGSL"

# ---- the processor's own proc: the same pixels -------------------------------------------------
stripesEffect.cpu = proc (u, v: float32; p: openArray[float32]): uint32 {.nimcall.} =
  let px = u * p[0]
  if int(px / p[2]) mod 2 == 0:
    let c = if v < 0.5: [p[4], p[5], p[6], p[7]] else: [p[8], p[9], p[10], p[11]]
    (uint32(c[3] * 255) shl 24) or (uint32(c[0] * 255) shl 16) or (uint32(c[1] * 255) shl 8) or uint32(c[2] * 255)
  else: effectInput(u, v)

view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  drawEffect(box, stripesEffect, [width, Top[0], Top[1], Top[2], Top[3], Foot[0], Foot[1], Foot[2], Foot[3]],
             input = under)
  if moving: drawEffect(rect(300, 40, 120, 120), rippleEffect, [4'f32, 1, 1, 1, 0.8])

proc at(g: seq[uint32]; x, y: int): uint32 = g[y * W + x] and 0xFFFFFF'u32

proc stripesRight(g: seq[uint32]; what: string) =
  check at(g, box.x + 2, box.y + 10) == 0xFF0000'u32 and at(g, box.x + 2, box.y + 70) == 0x0000FF'u32,
        what & ": the first stripe red on top, blue below (" & at(g, box.x + 2, box.y + 10).toHex(6) & ", " &
        at(g, box.x + 2, box.y + 70).toHex(6) & ")"
  check at(g, box.x + 12, box.y + 10) == 0x00FF00'u32 and at(g, box.x + 12, box.y + 70) == 0x00FF00'u32,
        what & ": the second the picture given (" & at(g, box.x + 12, box.y + 10).toHex(6) & ")"
  check at(g, box.x + 22, box.y + 40) == 0x0000FF'u32 and at(g, box.x - 2, box.y + 10) == 0xFFFFFF'u32,
        what & ": the third red and blue again; nothing outside it"

fakeDriver()
startApp("effects", W, H)
setGpuMode(gmCpu)
run(2)
stripesRight(pixels, "on the processor")

putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu and not egl.openOffscreen(W, H):
  echo "  (no OpenGL here: the GPU not checked)"
  echo "effects: ", passed, " checks passed"
  quit 0
if not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true, stopGpu: proc () = discard, swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true, gpuGeneration: proc (): int = 0, gpuReady: proc (): bool = true)
setGpuMode(gmGpu)
invalidate()
run(3)
doAssert drawnWithGpu(), gpuDescription()
check gpuBackend().effect != nil, "the backend that draws (" & $gpuApi() & ") draws an app's effects"

# (each time the backend draws an effect, counted)
var drawn = 0
var real {.global.}: proc (e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.}
real = gpuBackend().effect
gpuBackend().effect = proc (e: GpuEffect; src, dst: Tex; params: openArray[float32]): bool {.nimcall.} =
  inc drawn
  real(e, src, dst, params)
stripesEffect.cpu = nil         # (the GPU's own pixels, not the processor's)
width = 10.5                    # (a new number: drawn again)
run(2)
stripesRight(gpuSnapshot(), "on " & $gpuApi())
check drawn == 1, "drawn once by the GPU (" & $drawn & ")"
let before = drawn
run(5)
check drawn == before, "nothing it reads changed: not drawn again in 5 frames (" & $(drawn - before) & ")"
width = 20
run(2)
let g = gpuSnapshot()
check drawn == before + 1 and at(g, box.x + 12, box.y + 10) == 0xFF0000'u32,
      "its number changed: drawn again, the stripes 20 pixels wide"
under.px[0] = 0xFFFFFF00'u32
changed(under)
run(2)
check drawn == before + 2, "the picture it reads changed: drawn again"
moving = true
let d0 = drawn
run(6)
check drawn - d0 >= 5, "an effect that moves (uTime) drawn every frame it is seen (" & $(drawn - d0) & " in 6)"
let r0 = gpuSnapshot()
run(3)
var differs = 0
let r1 = gpuSnapshot()
for y in 40 ..< 160:
  for x in 300 ..< 420:
    if at(r0, x, y) != at(r1, x, y): inc differs
check differs > 100, "... and what it draws changes with the time (" & $differs & " pixels)"
moving = false
setGpuMode(gmCpu)
echo "effects: ", passed, " checks passed"
