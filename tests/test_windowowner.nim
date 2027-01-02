## 0.99.63, from Qaws: a window that goes to one drawer alone, as Android's does. After a loss of the GPU no frame is drawn by the
## processor while the GPU is started again -- one was enough, and the window was the processor's from then on --; a start that fails
## at first is tried again; nothing is started with no window there; a window the processor has is made anew for the GPU.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/os
import retroui/uirelays/[coords, eglload, screen]
import retroui
from retroui/gfx import cpuTakesWindow, gpuComing, loseGpuNow
import harness

putEnv("RETRO_GPU", "1")                 # (llvmpipe counts: it is what there is here)
putEnv("RETRO_GPU_API", "gl")

var egl: Egl
if directGpu or not egl.openOffscreen(W, H):
  echo "gpu window tests skipped: no OpenGL here"
  quit 0
eglload.current = egl

var
  starts = 0                     # (asked to start)
  refuse = 0                     # (so many starts fail)
  held = false                   # (the window is the processor's)
  window = cast[pointer](1)
  freshAsked = 0
  blits = 0                      # (frames' parts put by the processor)
  generation = 0
gpuRelays = GpuRelays(
  startGpu: proc (): bool =
    inc starts
    doAssert window != nil, "started with no window"
    if refuse > 0:
      dec refuse
      return false
    inc generation
    not held,
  stopGpu: proc () = discard,
  swapGpu: proc (): bool = true,
  gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
  gpuIsEs: proc (): bool = true,
  gpuGeneration: proc (): int = generation,
  gpuReady: proc (): bool = window != nil,
  gpuBufferAge: proc (): int = 1,
  swapGpuDamage: proc (rects: openArray[Rect]): bool = true)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
let blitAsBefore = drawRelays.blitRGBA
drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int; dst: Rect; f: RGBAFormat): bool =
  inc blits
  if cpuTakesWindow: held = true
  blitAsBefore(p, w, h, dst, f)
cpuTakesWindow = true
startApp("gpu window", W, H)
windowRelays.nativeWindow = proc (): tuple[kind: string; a, b: pointer] = ((if window == nil: "" else: "android"), window, nil)
windowRelays.freshWindow = proc (): bool =
  if held: inc freshAsked
  held

var n = 0
template frames(k: int) =
  for _ in 1 .. k:
    doAssert beginFrame()
    inc n
    label "Frame " & $n
    endFrame()
    ticks += 16

setGpuMode(gmGpu)
frames 3
check drawnWithGpu() and blits == 0 and starts == 1, "the GPU draws from the first frame"

# ---- lost, and back ------------------------------------------------------------------------------------------------
discard loseGpuNow()
frames 1
check not drawnWithGpu() and blits == 0 and gpuComing(), "lost: nothing drawn by the processor"
check ui.wakeAt > 0, "... and the next frame asked for"
frames 1
check drawnWithGpu() and blits == 0 and starts == 2, "... which the GPU draws"

# ---- ... its window on the way to another surface: the start refused at first ----------------------------------------
frames 2
refuse = 5
discard loseGpuNow()
frames 1
for i in 1 .. 5:
  frames 1
  doAssert not drawnWithGpu() and ui.wakeAt > 0, $i
check blits == 0, "five starts refused: still nothing by the processor"
frames 1
check drawnWithGpu() and blits == 0, "the sixth is taken"

# ---- ... in the background -------------------------------------------------------------------------------------------
frames 2
let before = starts
discard loseGpuNow()
window = nil
frames 6
check starts == before and blits == 0, "no window: nothing started, nothing drawn"
window = cast[pointer](2)
frames 2
check drawnWithGpu() and starts == before + 1 and blits == 0, "the window back: the GPU draws in it"

# ---- a GPU that is gone ----------------------------------------------------------------------------------------------
refuse = 1000
discard loseGpuNow()
frames 30
check not drawnWithGpu() and blits > 0, "gone for good: the processor draws (after " & $(starts - before - 1) & " starts)"
check not gpuComing(), "... and nothing is tried any more"

# ---- a window the processor has --------------------------------------------------------------------------------------
refuse = 0
blits = 0
check held, "the window is the processor's"
setGpuMode(gmCpu)
frames 2
setGpuMode(gmGpu)
blits = 0
freshAsked = 0
frames 3
check freshAsked > 0 and blits == 0 and not drawnWithGpu(), "the GPU wanted: a new window asked for, and waited for"
held = false
window = cast[pointer](3)
frames 2
check drawnWithGpu() and blits == 0, "... and the GPU has it"

# ---- a computer's window: anyone's -----------------------------------------------------------------------------------
cpuTakesWindow = false
frames 2
blits = 0
discard loseGpuNow()
frames 2
check blits > 0 and not drawnWithGpu(), "elsewhere the processor draws a frame of its own"
frames 10
check drawnWithGpu(), "... and the GPU comes back"

echo "test_windowowner: ", passed, " ok"
