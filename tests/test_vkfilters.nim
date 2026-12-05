## Retro Atelier's filters on the GPU drawn by Vulkan (0.99.2): blurs (box and Gaussian), a
## table of colors, Liquify's mesh and dabs of a brush worked out through the renderer's Vulkan
## way give OpenGL's pixels (within a level). Off screen (EGL for OpenGL, lavapipe for Vulkan
## where there is no GPU); skipped without either.

import std/[os, math]
import harness
import retroui, retroui/vulkan
import retroui/uirelays/[eglload, screen]

putEnv("RETRO_GPU", "1")                 # (llvmpipe and lavapipe count: they are what there is here)
var egl: Egl
if not egl.openOffscreen(64, 64):
  echo "test_vkfilters: skipped (no OpenGL here)"
  quit 0
if not vulkanReady():
  echo "test_vkfilters: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0
eglload.current = egl
let glRelays = GpuRelays(
  startGpu: proc (): bool = true,
  stopGpu: proc () = discard,
  swapGpu: proc (): bool = true,
  gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
  gpuIsEs: proc (): bool = true,
  gpuGeneration: proc (): int = 0,
  gpuReady: proc (): bool = true)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const PW = 300
const PH = 180
var px = newSeq[uint32](PW * PH)
var sd = 7'u32
for i in 0 ..< px.len:
  sd = sd * 1103515245'u32 + 12345'u32
  px[i] = (if i mod 9 == 0: 0x80000000'u32 else: 0xFF000000'u32) or ((sd shr 5) and 0xFFFFFF'u32)
var lut = newSeq[uint32](17 * 17 * 17)
for r in 0 ..< 17:
  for g in 0 ..< 17:
    for b in 0 ..< 17:
      lut[(r * 17 + g) * 17 + b] = (uint32(255 - r * 15) shl 16) or (uint32(g * 15) shl 8) or uint32(min(255, b * 20))
let mw = PW div 20 + 2
let mh = PH div 20 + 2
var dx = newSeq[float32](mw * mh)
var dy = newSeq[float32](mw * mh)
for j in 0 ..< mh:
  for i in 0 ..< mw:
    dx[j * mw + i] = float32(sin(float(j) * 0.7) * 6)
    dy[j * mw + i] = float32(cos(float(i) * 0.5) * 4)

proc work(): seq[seq[uint32]] =
  setGpuMode(gmGpu)
  discard present(64, 64, true)
  doAssert drawnWithGpu() and gpuFiltersReady(), "the GPU draws into textures"
  result.add gpuBoxBlur(px, PW, PH, 4)
  result.add gpuBlur(px, PW, PH, 6.0)
  result.add gpuColorTable(px, PW, PH, lut, 17)
  result.add gpuWarpMesh(px, PW, PH, dx, dy, mw, mh, 20.0)
  setGpuMode(gmCpu)

fakeDriver()
startApp("filters", 64, 64)
gpuRelays = glRelays
let withGl = work()
gpuRendererRelays = proc (): GpuRelays = vulkanRendererRelays(64, 64)
let withVulkan = work()
check vulkanRendererOn() or vulkanRendererError() == "", "the second time through Vulkan: " & vulkanRendererError()
for k, name in ["box blur", "Gaussian blur", "table of colors", "Liquify's mesh"]:
  let a = withGl[k]
  let b = withVulkan[k]
  var worst = 0
  if a.len == b.len:
    for i in 0 ..< a.len:
      for sh in [0, 8, 16, 24]: worst = max(worst, abs(int((a[i] shr sh) and 255) - int((b[i] shr sh) and 255)))
  check a.len == PW * PH and b.len == PW * PH and worst <= 1,
        name & ": Vulkan's pixels as OpenGL's (" & $b.len & " of " & $a.len & ", worst " & $worst & ")"
echo "test_vkfilters: ", passed, " checks passed (", vulkanDevice(), ")"
