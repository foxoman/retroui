## A part of the frame seen through (0.99.9, `faded`): as one layer -- a shape over another in it
## hides it as it does unfaded, the two together mixed with what was under them --, 0 none of it,
## 255 all, only in its place when one is given; drawn by the CPU, then by the GPU (EGL off the
## screen, or the backend RETRO_TEST_GPU_API names) the same.

import std/[os, strutils]
import retroui/uirelays/[coords, eglload, screen]
import retroui
import harness

putEnv("RETRO_GPU", "1")

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc near(p: uint32; r, g, b: int): bool =
  abs(int((p shr 16) and 255) - r) <= 3 and abs(int((p shr 8) and 255) - g) <= 3 and
    abs(int(p and 255) - b) <= 3

proc hex(p: uint32): string = toHex(p and 0xFFFFFF, 6)

var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
if gpuHere and not directGpu:
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
var alpha = 128
var place = Rect()
fakeDriver()
view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  faded(alpha):
    fill(rect(100, 100, 100, 100), color(255, 0, 0))
    fill(rect(100, 100, 100, 100), color(0, 0, 255))
  faded(alpha, place):
    fill(rect(300, 100, 100, 100), color(0, 0, 0))
startApp("fade", W, H)
setGpuMode(gmCpu)

proc checks(px: proc (x, y: int): uint32; who: string) =
  alpha = 128
  place = rect(300, 100, 50, 100)
  invalidate()
  run(2)
  check near(px(150, 150), 127, 127, 255), who & ": half of the two shapes, the blue on top hiding the red (" &
        hex(px(150, 150)) & ")"
  check near(px(320, 150), 127, 127, 127) and near(px(380, 150), 255, 255, 255),
        who & ": with a place, only there (" & hex(px(320, 150)) & ", " & hex(px(380, 150)) & ")"
  alpha = 0
  invalidate()
  run(2)
  check near(px(150, 150), 255, 255, 255), who & ": 0, none of it"
  alpha = 255
  run(2)
  check near(px(150, 150), 0, 0, 255), who & ": 255, all of it"
  alpha = 64
  run(2)
  check near(px(150, 150), 191, 191, 255), who & ": changed from one frame to the next (" &
        hex(px(150, 150)) & ")"

checks(proc (x, y: int): uint32 = px(x, y), "the CPU")

if not gpuHere:
  echo "fade: ", passed, " ok (the GPU's skipped: no OpenGL here)"
  quit 0

setGpuMode(gmGpu)
invalidate()
run(3)
doAssert drawnWithGpu(), "the GPU draws"
var shot: seq[uint32]
checks(proc (x, y: int): uint32 =
  shot = gpuSnapshot()
  shot[y * W + x], "the GPU")
echo "fade: ", passed, " ok"
