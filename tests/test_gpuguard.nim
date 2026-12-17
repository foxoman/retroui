## The GPU's start guard counts failed starts (0.99.7): an API that stopped the app as it started
## (the guard file says "starting <API>" at the next start) is tried again once -- a crash that was
## not its doing does not take the GPU away --, passed over for the next after two starts running;
## a frame shown and 3 seconds gone, its count goes back to 0. Off screen (EGL); skipped where there
## is no OpenGL.

import std/[os, strutils]
import retroui/uirelays/[eglload, screen]
import retroui
import harness

var egl: Egl
if not egl.openOffscreen(W, H):
  echo "gpu guard tests skipped: no OpenGL here"
  quit 0
eglload.current = egl
gpuRelays = GpuRelays(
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

let guard = getTempDir() / "retro-gpuguard-test" / "gpu-starting"
removeDir(guard.parentDir)
fakeDriver()
view = proc () = label "The guard"
startApp("gpu guard", W, H)
gpuGuardPath = guard
setGpuApis([gaGl])
setGpuMode(gmGpu)
run(3)
check drawnWithGpu(), "no guard: the GPU draws"
check fileExists(guard) and "starting OpenGL" in readFile(guard), "...the guard there while it starts"
run(40)
sleep(3100)
run(2)
check not fileExists(guard), "frames shown and 3 seconds gone: the guard gone"

proc restart(guardText: string) =
  createDir(guard.parentDir)
  writeFile(guard, guardText)
  setGpuApis([gaGl])                 # (stopped; started again at the next frame, the guard read)
  invalidate()
  run(3)

# (0.99.9: gone to the background after its first frames -- closed at once, an update replacing
# it -- with no 3 seconds yet: its start held)
setGpuApis([gaGl])
invalidate()
run(3)
check fileExists(guard) and "starting OpenGL" in readFile(guard), "started again: the guard there"
dropDrawingCaches()                  # (as the app goes to the background)
check not fileExists(guard), "gone to the background after its first frame: not a start that failed"

restart("starting OpenGL\n")
check drawnWithGpu(), "it stopped the app once as it started: tried again, it draws"
check "failed OpenGL 1" in readFile(guard), "...the stop counted (" & readFile(guard).strip & ")"

restart("starting OpenGL\nfailed OpenGL 1\n")
check not drawnWithGpu(), "twice running: passed over -- the CPU draws"
check "stopped the app" in gpuDescription(), "...and says why (" & gpuDescription() & ")"
check fileExists(guard) and "failed OpenGL 2" in readFile(guard) and "starting" notin readFile(guard),
      "...counted, nothing starting (" & readFile(guard).strip & ")"

restart("starting the GPU\n")
check drawnWithGpu() and "failed OpenGL 1" in readFile(guard),
      "a guard of before 0.99.7 counts as one stop of the first API"

putEnv("RETRO_GPU", "1")
restart("failed OpenGL 5\n")
check drawnWithGpu(), "RETRO_GPU=1: tried whatever the guard says"
delEnv("RETRO_GPU")

# (0.99.33, #15: a name with a space -- Direct3D's -- read whole, its count kept and added to)
restart("starting Direct3D 12\nfailed Direct3D 12 1\nfailed Direct3D 11 1\n")
check "failed Direct3D 12 2" in readFile(guard) and "failed Direct3D 11 1" in readFile(guard),
      "Direct3D's names read: its stops counted (" & readFile(guard).strip & ")"

setGpuMode(gmCpu)
check not fileExists(guard), "the mode changed by hand: the counts forgotten"
removeDir(guard.parentDir)
echo "test_gpuguard: ", passed, " checks passed"
