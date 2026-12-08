## A view only scrolled, its pixels moved on the GPU (0.99.3) as on the CPU: copied where the last
## frame is -- the screen's buffer when it holds it (age 1), the kept frame when it holds an older
## one (2) or when that is not known (0) -- and only the strip that came in drawn. Each such frame
## the very pixels a whole redraw makes. Off screen (EGL, a pbuffer); skipped where there is no
## OpenGL.

import std/os
import retroui/uirelays/[coords, eglload, screen]
import retroui
import retroui/feed
from retroui/gfx import scrollMoves
import harness

putEnv("RETRO_GPU", "1")                 # (llvmpipe counts: it is what there is here)

var egl: Egl
if not directGpu and not egl.openOffscreen(W, H):
  echo "gpu scroll tests skipped: no OpenGL here"
  quit 0
eglload.current = egl

var age = 1
gpuRelays = GpuRelays(
  startGpu: proc (): bool = true,
  stopGpu: proc () = discard,
  swapGpu: proc (): bool = true,
  gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
  gpuIsEs: proc (): bool = true,
  gpuGeneration: proc (): int = 0,
  gpuReady: proc (): bool = true,
  gpuBufferAge: proc (): int = age,
  swapGpuDamage: proc (rects: openArray[Rect]): bool = true)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
var news: Feed
let pic = newBitmap(40, 40)
for i in 0 ..< pic.px.len: pic.px[i] = 0xFF000000'u32 or ((uint32(i) * 2654435761'u32) shr 8)
changed(pic)

view = proc () =
  for i in feed(300, news):
    let r = place(available(), 56)
    roundRect(r, 12, color(240, 240, 250))
    masked(rect(r.x + 8, r.y + 8, 40, 40), 20):
      drawBitmap(rect(r.x + 8, r.y + 8, 40, 40), pic)
    pushClip(rect(r.x + 56, r.y + 6, 160, 20))
    drawLabel(r.x + 56, r.y + 8, "A line far longer than its card, cut at its edge " & $i, color(20, 20, 20))
    popClip()

startApp("gpu scroll", W, H)
setGpuMode(gmGpu)
run(3)
doAssert drawnWithGpu(), "the GPU draws"

proc whole(): seq[uint32] =
  let t0 = ticks
  invalidate()
  run(1)
  ticks = t0
  gpuSnapshot()

for a in [1, 2, 0]:
  age = a
  invalidate()
  run(3)
  let before = scrollMoves
  var bad = 0
  for d in [8, 8, 16, -8, 24, -16, 8]:
    scrollBy(news, d)
    let t0 = ticks
    run(1)
    ticks = t0
    let moved = gpuSnapshot()
    # (0.99.11: rounded shapes are drawn by their shaders -- an edge's cover computed at another
    # place can come out a level apart, 1 of 255: the same picture; a stale or missing strip is not)
    let w = whole()
    for i in 0 ..< min(moved.len, w.len):
      if moved[i] != w[i]:
        var off = 0
        for s in [0, 8, 16, 24]:
          off = max(off, abs(int((moved[i] shr s) and 0xFF) - int((w[i] shr s) and 0xFF)))
        if off > 1:
          inc bad
          break
  check bad == 0, "age " & $a & ": the same pixels as drawing it all again (" & $bad & " differ)"
  check scrollMoves - before >= 4, "age " & $a & ": its pixels moved on the GPU (" & $(scrollMoves - before) & " times)"
echo "test_gpuscroll: ", passed, " checks passed"
