## `gpuAtlasMost` and `gpuAtlasSides` (from Daftar): how big the GPU's atlases of letters, shapes and icons may grow
## -- kept to while a page fills them, a screen that does not fit drawn right and then let grow, a picture bigger than
## one drawn from a texture of its own, taken while the app runs, and back at it after a long rest.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui
import retroui/frameprof
import retroui/uirelays/[screen, eglload]
from retroui/gfx {.all.} import gpuStrips, gpuPathCover, maskAtlas, atlasPut
import harness

putEnv("RETRO_GPU", "1")
var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("the atlases' most", W, H)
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
if not gpuHere: echo "  (skipped: no OpenGL here)"
else:
  # (masks of their own, 150 x 150 each and apart by their shape: thirty-six fill 1024 x 1024)
  gpuStrips = false
  gpuPathCover = false
  var at, many = 0
  proc shapes() =
    fill(rect(0, 0, W, H), color(20, 20, 30))
    for i in 0 ..< many:
      let k = float((at + i) mod 700)
      polygon([(10.0 + float(i mod 40), 10.0), (160.0, 10.0 + k * 0.2), (150.0 - k * 0.1, 160.0), (12.0, 150.0)],
              color(200, 160 - i mod 90, 40))
  view = shapes
  proc wiped(frames: int; step = 0): float =
    let before = lastFrames()
    let after = if before.len > 0: before[^1].number else: -1
    startTrace()
    for i in 0 ..< frames:
      at += step
      invalidate()
      run(1)
    for f in lastFrames():
      if f.number > after:
        for c in f.counters:
          if c.name == "GPU atlas wiped": result += c.value
    stopTrace()
  proc right(what: string) =
    setGpuMode(gmGpu)
    invalidate()
    run(2)
    let g = gpuSnapshot()
    setGpuMode(gmCpu)
    invalidate()
    run(2)
    var off = 0
    for i in 0 ..< min(g.len, pixels.len):
      for sh in [0'u32, 8, 16]:
        if abs(int((g[i] shr sh) and 255) - int((pixels[i] shr sh) and 255)) > 3:
          inc off
          break
    setGpuMode(gmGpu)
    check g.len == pixels.len and off <= 40, what & ": the CPU's pixels (" & $off & " off)"

  check gpuAtlasMost == (4096, 2048), "as before where the app says nothing: 4096 and 2048"
  setGpuMode(gmGpu)
  many = 30
  run(3)
  check drawnWithGpu(), "the GPU draws"
  for i in 0 ..< 24:
    at += 30
    invalidate()
    run(1)
  check gpuAtlasSides().mask == 4096, "...seven hundred shapes: the texture grown to " & $gpuAtlasSides().mask

  # -- set while the app runs
  gpuAtlasMost = (2048, 1024)
  invalidate()
  run(1)
  check gpuAtlasSides().mask <= 2048, "set to 2048 while the app runs: taken in the next frame (" & $gpuAtlasSides().mask & ")"
  right("...what is on the screen sent again")
  let n = wiped(40, 30)
  check gpuAtlasSides().mask == 2048 and n >= 2, "...never past it as new shapes come, thirty a frame: emptied " & $int(n) & " times in 40 frames"
  right("...and after it was")

  # -- a screen that does not fit: drawn right from its first frame, then let grow once
  many = 260
  invalidate()
  run(1)
  right("a screen with more than it holds")
  discard wiped(6)
  check gpuAtlasSides().mask == 4096, "...emptied in each frame, it grows a step past it"
  check wiped(4) == 0, "...and is emptied no more"
  right("...and drawn right")

  # -- a wish that is no size
  many = 30
  gpuAtlasMost = (3000, 100)
  invalidate()
  run(2)
  for i in 0 ..< 24:
    at += 30
    invalidate()
    run(1)
  check gpuAtlasSides() == (2048, 512), "3000 is taken as 2048, 100 as the 512 it begins with"

  # -- a picture bigger than it: a system's text as wide as the window
  gpuAtlasMost = (1024, 512)
  invalidate()
  run(2)
  check gpuAtlasSides().mask == 1024, "1024: as it begins"
  var wide = newSeq[uint8](1500 * 20)
  var got, none: int
  view = proc () =
    fill(rect(0, 0, W, H), color(20, 20, 30))
    got = int(maskAtlas.atlasPut(77'u64, 1500, 20, addr wide[0]).w)
    none = int(maskAtlas.atlasPut(78'u64, 5000, 1, addr wide[0]).w)
  invalidate()
  run(1)
  # (the frame's drawing comes after the view: asked for between two of them)
  check got < 0 and gpuAtlasSides().mask == 1024, "...a picture 1500 wide is not put in it, nor makes it grow: a texture of its own"
  check none < 0, "...as one wider than any is"

  # -- let past it, then a long rest
  many = 260
  view = shapes
  discard wiped(8, 30)
  check gpuAtlasSides().mask > 1024, "...a screen that does not fit: let past it (" & $gpuAtlasSides().mask & ")"
  many = 5
  trimDrawingAtRest(true)
  invalidate()
  run(1)
  check gpuAtlasSides().mask == 1024, "...and back at it after a long rest"
  view = shapes
  gpuAtlasMost = (4096, 2048)
  invalidate()
  run(2)
  many = 30
  for i in 0 ..< 24:
    at += 30
    invalidate()
    run(1)
  check gpuAtlasSides().mask == 4096, "set back: it grows as before"
echo passed, " passed"
