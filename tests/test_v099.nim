## 0.99's smaller things: `withAlpha(c, 0)` draws nothing, `gradientFill` fades its alpha too
## (the CPU and the GPU), `textOutlined`, `label(s, size)`.

import std/[os]
import retroui
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc near(a, b: uint32; d = 3): bool =
  for k in 0 .. 2:
    if abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)) > d: return false
  true

fakeDriver()
startApp("0.99", W, H)
var scene = 0
let white = Color(r: 255, g: 255, b: 255, a: 255)
let red = Color(r: 220, g: 20, b: 20, a: 255)
view = proc () =
  fill(rect(0, 0, W, H), white)
  case scene
  of 0:
    fill(rect(10, 10, 50, 50), withAlpha(red, 0))
    roundRect(rect(70, 10, 50, 50), 8, withAlpha(red, 0))
    disc(150, 35, 20, withAlpha(red, 0))
    text(200, 20, "Faded", withAlpha(red, 0), style(size = 2))
    fill(rect(10, 70, 50, 50), withAlpha(red, 128))
  of 1:
    # (a picture's foot fading into the page: clear at the top, the page's color at the foot)
    fill(rect(0, 0, W, 200), red)
    gradientFill(rect(0, 0, 200, 200), withAlpha(white, 0), white)
    gradientFill(rect(220, 0, 100, 100), withAlpha(white, 0), white, radius = 16)
  of 2:
    textOutlined(20, 20, "10", white, Color(r: 0, g: 0, b: 0, a: 255), style(bold = true, size = 3), 2)
  else:
    label("Big", 2.0)
    label("Small and long enough to wrap in the room it has here", 0.85)
run(2)
check px(30, 30) == 0xFFFFFF and px(90, 30) == 0xFFFFFF and px(150, 35) == 0xFFFFFF,
      "withAlpha(c, 0): nothing -- a fill, a rounded rectangle, a disc"
var any = false
for y in 20 ..< 60:
  for x in 200 ..< 300:
    if px(x, y) != 0xFFFFFF: any = true
check not any, "withAlpha(c, 0): no text"
check near(px(30, 90), 0xED8989'u32, 3), "withAlpha(c, 128): half of it, as before"

proc gradientChecks(where: string; at: proc (x, y: int): uint32) =
  check at(100, 1) == 0xDC1414 or near(at(100, 1), 0xDC1414'u32, 4), where & ": clear at its top"
  check near(at(100, 198), 0xFFFFFF'u32, 4), where & ": the page's color at its foot"
  let mid = at(100, 100)
  check near(mid, 0xEE8A8A'u32, 6), where & ": half way down, half of each (" & $mid & ")"
  check at(220, 1) != 0xFFFFFF and near(at(270, 98), 0xFFFFFF'u32, 6) and at(220, 99) == 0xDC1414,
        where & ": its corners rounded"

scene = 1
invalidate()
run(2)
gradientChecks("CPU", proc (x, y: int): uint32 = px(x, y))
scene = 2
invalidate()
run(2)
var blacks, whites = 0
for y in 10 ..< 90:
  for x in 10 ..< 120:
    let p = px(x, y)
    if p == 0: inc blacks
    elif p == 0xFFFFFF: inc whites
check blacks > 100, "textOutlined: its outline"
# (0.99.1: the outline drawn once, from each glyph grown round -- all round the letters: a ring of
# black about the white, at the outline's width)
var firstBlack = 999
var firstWhiteLetter = 999
for x in 10 ..< 120:
  let p = px(x, 45)
  if p == 0 and firstBlack == 999: firstBlack = x
  if p == 0xFFFFFF and firstBlack < 999 and x > firstBlack and firstWhiteLetter == 999: firstWhiteLetter = x
check firstBlack < firstWhiteLetter and firstWhiteLetter - firstBlack in 2 .. 6,
      "textOutlined: the outline round the letter, about its width (" & $(firstWhiteLetter - firstBlack) & ")"
let cpuOutline = blacks
scene = 3
invalidate()
run(2)
var rows: seq[int]
for y in 0 ..< 200:
  for x in 0 ..< W:
    if px(x, y) != 0xFFFFFF:
      if rows.len == 0 or rows[^1] != y: rows.add y
      break
check rows.len > 0 and rows[^1] - rows[0] > 30, "label(s, size): a large line and a small one"

putEnv("RETRO_GPU", "1")
var egl: Egl
if egl.openOffscreen(W, H):
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
  scene = 1
  setGpuMode(gmGpu)
  invalidate()
  run(2)
  if drawnWithGpu():
    let g = gpuSnapshot()
    gradientChecks("GPU", proc (x, y: int): uint32 = g[y * W + x])
  scene = 2
  invalidate()
  run(2)
  if drawnWithGpu():
    let g = gpuSnapshot()
    var gb = 0
    for y in 10 ..< 90:
      for x in 10 ..< 120:
        if (g[y * W + x] and 0xFFFFFF) == 0: inc gb
    check abs(gb - cpuOutline) <= cpuOutline div 10, "textOutlined on the GPU: the CPU's outline (" &
          $gb & " / " & $cpuOutline & ")"
  setGpuMode(gmCpu)
else:
  echo "  (no OpenGL here: the GPU's frame not checked)"
echo "v099: ", passed, " checks passed"
