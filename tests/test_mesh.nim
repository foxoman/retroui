## A picture drawn over a mesh (0.99.31, from Reel: `drawBitmapMesh`): a strip bent round its
## middle, its sides shaded by the corners' tints, a page leaning in perspective, a corner past
## the picture's edge -- drawn by the CPU and by the GPU, the same pixels but at the triangles'
## edges; the CPU's alone: a cell's pixels from where the picture's are, a tint mixed across it,
## each pixel on the edge two triangles share drawn once (a see-through picture: no seam).
## Off screen (EGL, a pbuffer) for the GPU; its half skipped where there is no OpenGL.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, math]
import retroui
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let pic = newBitmap(64, 48)
for y in 0 ..< 48:
  for x in 0 ..< 64:
    pic.px[y * 64 + x] = 0xFF000000'u32 or uint32(x * 4) shl 16 or uint32(y * 5) shl 8 or 0x40
changed(pic)
let glassPic = newBitmap(8, 8)                  # (half see-through: a seam would show twice as dark)
for i in 0 ..< glassPic.px.len: glassPic.px[i] = 0x80000000'u32
changed(glassPic)

var scene = 0
proc bent(cx, top, w, h: float; cells: int): seq[(float, float)] =
  for j in 0 .. 1:
    for i in 0 .. cells:
      let a = (i / cells - 0.5) * PI / 2
      result.add (cx + sin(a) * w / 2, top + float(j) * h - cos(a) * 10 * float(1 - 2 * j))

view = proc () =
  fill(rect(0, 0, W, H), color(255, 255, 255))
  case scene
  of 0:
    var tints: seq[uint32]
    for j in 0 .. 1:
      for i in 0 .. 8:
        let k = uint32(255 - int(abs(i / 8 - 0.5) * 300))
        tints.add 0xFF000000'u32 or k shl 16 or k shl 8 or k
    drawBitmapMesh(pic, 8, 1, bent(160, 30, 240, 120, 8), tints = tints)
    # (a page leaning in perspective, a 3 x 3 grid)
    var lean: seq[(float, float)]
    for j in 0 .. 3:
      for i in 0 .. 3:
        let t = j / 3
        lean.add (40 + float(i) * (20 + t * 20) - t * 30, 170 + float(j) * 15)
    drawBitmapMesh(pic, 3, 3, lean)
  of 1:
    # (one cell of an even grid: the picture straight, one to one)
    drawBitmapMesh(pic, 1, 1, [(10.0, 10.0), (74.0, 10.0), (10.0, 58.0), (74.0, 58.0)])
  of 2:
    # (a see-through picture over two triangles: the edge they share drawn once)
    drawBitmapMesh(glassPic, 1, 1, [(100.0, 100.0), (180.0, 100.0), (100.0, 180.0), (180.0, 180.0)])
  of 3:
    # (a corner past the picture's edge: nothing there)
    drawBitmapMesh(pic, 1, 1, [(10.0, 10.0), (74.0, 10.0), (10.0, 58.0), (74.0, 58.0)],
                   tex = [(0.0, 0.0), (128.0, 0.0), (0.0, 48.0), (128.0, 48.0)])
  else: discard

fakeDriver()
startApp("Mesh", W, H)
if directGpu: setGpuMode(gmCpu)

# ---- the CPU's ----------------------------------------------------------------------------------------

scene = 1
run(2)
check px(10, 10) == (pic.px[0] and 0xFFFFFF'u32) and px(73, 57) == (pic.px[47 * 64 + 63] and 0xFFFFFF'u32),
      "an even grid's one cell: the picture one to one, its corners where they are"
check px(42, 30) == (pic.px[20 * 64 + 32] and 0xFFFFFF'u32), "... its middle too"
check px(9, 10) == 0xFFFFFF'u32 and px(74, 57) == 0xFFFFFF'u32, "... and nothing past them"
scene = 2
invalidate()
run(2)
let a1 = px(120, 160)                           # (below the diagonal: one triangle)
let a2 = px(160, 120)                           # (above it: the other)
var seam = 0
for i in 101 ..< 179:
  if px(i, i) != a1: inc seam
check a1 == 0x7F7F7F'u32 or a1 == 0x808080'u32, "half see-through black on white: gray (" & $a1 & ")"
check a1 == a2 and seam == 0, "the edge the two triangles share: drawn once, no seam (" & $seam & " darker)"
scene = 3
invalidate()
run(2)
check px(20, 20) != 0xFFFFFF'u32 and px(60, 20) == 0xFFFFFF'u32,
      "a corner past the picture's edge: its half of the picture drawn, nothing past it"
scene = 0
invalidate()
run(2)
let cpu = pixels
check (cpu[90 * W + 160] and 0xFFFFFF'u32) != 0xFFFFFF'u32, "the bent strip drawn"
let mid = cpu[90 * W + 160] and 0xFF
let side = cpu[90 * W + 82] and 0xFF
check side < mid, "its sides shaded by the corners' tints (" & $side & " against " & $mid & ")"

# ---- the GPU's: the same pixels but at the edges -------------------------------------------------------

putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu and not egl.openOffscreen(W, H):
  echo "  (no OpenGL here: the GPU's not checked)"
  echo "test_mesh: ", passed, " checks passed"
  quit 0
eglload.current = egl
if not directGpu:
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
setGpuMode(gmGpu)
invalidate()
run(3)
doAssert drawnWithGpu()
let g = gpuSnapshot()
var off, worst = 0
for y in 0 ..< H:
  for x in 0 ..< W:
    let a = cpu[y * W + x] and 0xFFFFFF'u32
    let b = g[y * W + x] and 0xFFFFFF'u32
    var d = 0
    for k in 0 .. 2: d = max(d, abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)))
    if d > 12: inc off
    else: worst = max(worst, d)
check off < 400, "the GPU's mesh the CPU's pixels but at its triangles' edges (" & $off &
                 " differ, the rest within " & $worst & ")"
scene = 2
invalidate()
run(2)
let g2 = gpuSnapshot()
var gseam = 0
for i in 101 ..< 179:
  if g2[i * W + i] != g2[160 * W + 120]: inc gseam
check gseam == 0, "the GPU's: the shared edge drawn once too (" & $gseam & ")"

echo "test_mesh: ", passed, " checks passed"
