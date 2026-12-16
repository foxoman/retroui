## A canvas of plain shapes drawn by the GPU as the window's own shapes (0.99.1, `canvasOnGpu`):
## filled and stroked, turned, see-through -- no picture made by the CPU (`timesRasterized`), the
## CPU's canvas's pixels within the edges' rounding; text left to the CPU's picture. 0.99.22: a
## gradient's shape, one filled even-odd and a clipped group (text in it too) are islands -- each
## painted by the CPU as big as its box, the rest still the GPU's shapes: the CPU's pixels, and a
## frame the same as the last sends nothing.

import std/[os, math, strutils]
import retroui
import retroui/[canvas2d, lottie, gpubackend, frameprof]
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

const Shapes = """
{"v":"5.7.0","fr":30,"ip":0,"op":60,"w":100,"h":100,"nm":"shapes",
 "layers":[
  {"ty":4,"ind":1,"nm":"mover","ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[40,30]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":30},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"gr","it":[
       {"ty":"rc","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[30,20]},"r":{"a":0,"k":4}},
       {"ty":"fl","c":{"a":0,"k":[1,0,0,1]},"o":{"a":0,"k":100}},
       {"ty":"tr","p":{"a":0,"k":[0,0]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}}]}]},
  {"ty":4,"ind":2,"nm":"ring","ip":0,"op":60,"st":0,"sr":1,
   "ks":{"p":{"a":0,"k":[60,70]},"a":{"a":0,"k":[0,0]},"s":{"a":0,"k":[100,100]},"r":{"a":0,"k":0},"o":{"a":0,"k":100}},
   "shapes":[{"ty":"el","p":{"a":0,"k":[0,0]},"s":{"a":0,"k":[30,30]}},
             {"ty":"st","c":{"a":0,"k":[0,0,1,1]},"o":{"a":0,"k":100},"w":{"a":0,"k":3},"lc":2,"lj":2},
             {"ty":"fl","c":{"a":0,"k":[0,1,0,1]},"o":{"a":0,"k":50}}]}]}
"""
let shapesAnim = loadLottie(Shapes)

var kind = 0
var last: Canvas2D
proc scene() =
  fill(rect(0, 0, W, H), Color(r: 255, g: 255, b: 255, a: 255))
  if kind == 2:
    discard lottie(shapesAnim, 100, 100, playing = false)
    return
  if kind == 3:
    last = beginCanvas2D(300, 200, key = "islands")
    let ctx = last
    let g = ctx.createLinearGradient(10, 0, 150, 0)
    g.addColorStop(0, "#ff0000")
    g.addColorStop(1, "#0000ff")
    ctx.fillStyle = g
    ctx.fillRect(10, 10, 140, 60)
    ctx.fillStyle = "#208020"
    ctx.fillRect(160, 10, 60, 60)
    ctx.save()
    ctx.beginPath()
    ctx.arc(80, 140, 50, 0, 2 * PI)
    ctx.clip()
    ctx.fillStyle = "#c08020"
    ctx.fillRect(0, 100, 300, 100)
    ctx.fillStyle = "black"
    ctx.fillText("clipped", 50, 145)
    ctx.restore()
    ctx.fillStyle = "#4040a0"
    ctx.beginPath()
    ctx.rect(200, 100, 80, 80)
    ctx.rect(220, 120, 40, 40)
    ctx.fill(frEvenOdd)
    endCanvas2D(ctx)
    return
  last = beginCanvas2D(300, 200, key = "shapes")
  let ctx = last
  ctx.fillStyle = "#3060c0"
  ctx.fillRect(10, 10, 120, 80)
  ctx.save()
  ctx.translate(200, 100)
  ctx.rotate(PI / 6)
  ctx.fillStyle = "rgba(200, 40, 40, 0.5)"
  ctx.beginPath()
  ctx.arc(0, 0, 50, 0, 2 * PI)
  ctx.fill()
  ctx.restore()
  ctx.strokeStyle = "#208020"
  ctx.lineWidth = 6
  ctx.beginPath()
  ctx.moveTo(20, 150)
  ctx.lineTo(150, 120)
  ctx.lineTo(280, 180)
  ctx.stroke()
  if kind == 1:
    ctx.fillStyle = "black"
    ctx.fillText("text", 20, 40)
  endCanvas2D(ctx)

fakeDriver()
startApp("Canvas GPU", W, H)
view = scene
run(2)
let cpu = pixels
let cpuTimes = last.timesRasterized

putEnv("RETRO_GPU", "1")
var egl: Egl
if not directGpu and not egl.openOffscreen(W, H):
  echo "  (no OpenGL here: not checked)"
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
setGpuMode(gmGpu)
invalidate()
run(3)
doAssert drawnWithGpu()
let g = gpuSnapshot()
let times = last.timesRasterized
var off, worst = 0
for y in 0 ..< 220:
  for x in 0 ..< 320:
    let a = cpu[y * W + x] and 0xFFFFFF'u32
    let b = g[y * W + x] and 0xFFFFFF'u32
    var d = 0
    for k in 0 .. 2: d = max(d, abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)))
    worst = max(worst, d)
    if d > 24: inc off
check times == cpuTimes, "drawn by the GPU: no picture made by the CPU (" & $times & " times, as before)"
check off < 200, "the CPU's canvas's pixels but at the shapes' edges (" & $off & " differ, " & $worst & " most)"
check (g[50 * W + 60] and 0xFFFFFF'u32) == 0x3060C0'u32, "a filled rectangle: its color whole"
kind = 1
invalidate()
run(2)
check last.timesRasterized > times, "text in it: the CPU's picture again"
# (a Lottie animation of shapes: drawn by the GPU, the CPU's pixels)
kind = 2
setGpuMode(gmCpu)
invalidate()
run(2)
let lcpu = pixels
setGpuMode(gmGpu)
let before = canvasGpuFrames
invalidate()
run(2)
let lg = gpuSnapshot()
var loff = 0
for y in 0 ..< 120:
  for x in 0 ..< 120:
    let a = lcpu[y * W + x] and 0xFFFFFF'u32
    let b = lg[y * W + x] and 0xFFFFFF'u32
    var d = 0
    for k in 0 .. 2: d = max(d, abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)))
    if d > 24: inc loff
check canvasGpuFrames > before and loff < 120, "a Lottie animation of shapes: drawn by the GPU, the CPU's pixels (" &
      $loff & " differ at the edges)"
# (0.99.22: islands -- a gradient's shape, an even-odd one, a clipped group with text in it)
kind = 3
setGpuMode(gmCpu)
invalidate()
run(2)
let icpu = pixels
setGpuMode(gmGpu)
let ibefore = canvasGpuFrames
invalidate()
run(2)
let itimes = last.timesRasterized
let ig = gpuSnapshot()
var ioff = 0
for y in 0 ..< 220:
  for x in 0 ..< 320:
    let a = icpu[y * W + x] and 0xFFFFFF'u32
    let b = ig[y * W + x] and 0xFFFFFF'u32
    var d = 0
    for k in 0 .. 2: d = max(d, abs(int((a shr (8 * k)) and 255) - int((b shr (8 * k)) and 255)))
    if d > 24: inc ioff
check canvasGpuFrames > ibefore and ioff < 60,
      "a gradient, an even-odd shape, a clipped group: islands by the GPU, the CPU's pixels (" &
      $ioff & " differ)"
let sentBefore = gpuTally.pixels
invalidate()
run(2)
check last.timesRasterized == itimes and gpuTally.pixels == sentBefore,
      "the same frame again: no picture made, nothing sent (" & $(gpuTally.pixels - sentBefore) & " pixels)"
# (0.99.23: OpenGL ES 3 sends a rectangle as a record, drawn as an instance -- the same pixels as its
# four corners, $RETRO_INSTANCING=0)
setGpuMode(gmGpu)
invalidate()
run(2)
let withRecords = gpuDrawsInstances()
let rec = gpuSnapshot()
setGpuMode(gmCpu)
putEnv("RETRO_INSTANCING", "0")
setGpuMode(gmGpu)
invalidate()
run(2)
let cor = gpuSnapshot()
var recDiffer = 0
for i in 0 ..< min(rec.len, cor.len):
  if rec[i] != cor[i]: inc recDiffer
if withRecords or gpuApi() == gaGl:
  # (0.99.31: OpenGL ES 3's and Vulkan's -- Metal and Direct3D send corners, no records to compare)
  check withRecords and not gpuDrawsInstances() and rec.len == cor.len and recDiffer == 0,
        "rectangles as records: the same pixels as corners (" & $recDiffer & " differ)"
else:
  echo "  (", gpuApi(), " draws no rectangle as a record: nothing to compare)"
delEnv("RETRO_INSTANCING")
setGpuMode(gmCpu)
# (0.99.24: OpenGL's programs kept as the driver's binaries -- written as it stops, read at the next
# start, nothing compiled: the same pixels)
let progDir = getTempDir() / "retroui-glprograms-" & $getCurrentProcessId()
gpuCacheFolder = progDir
setGpuMode(gmGpu)
invalidate()
run(2)
setGpuMode(gmCpu)
var keptFile = false
for kind, f in walkDir(progDir):
  if f.endsWith(".programs"): keptFile = true
setGpuMode(gmGpu)
invalidate()
run(2)
let fromKept = gpuSnapshot()
var said = ""
for (k, v) in frameReportFacts:
  if k == "OpenGL's programs kept": said = v
var keptDiffer = 0
for i in 0 ..< min(rec.len, fromKept.len):
  if rec[i] != fromKept[i]: inc keptDiffer
if gpuApi() == gaGl:    # (0.99.29: under RETRO_TEST_GPU_API=vulkan Vulkan's pipelines, test_gpubackends')
  check keptFile and said.contains(" read from ") and fromKept.len == rec.len and keptDiffer == 0,
        "OpenGL's programs kept on the disk, read at the next start: the same pixels (" & said & ", " &
        $keptDiffer & " differ)"
setGpuMode(gmCpu)
gpuCacheFolder = ""
removeDir(progDir)
echo "canvasgpu: ", passed, " checks passed"
