## The kit's pictures against the ones kept in tests/golden (0.99.3): the controls in the Classic,
## Glass and Gloss looks, text (bold, twice the size, Arabic), pictures scaled and in rounded
## masks, gradients, charts, frosted glass over a picture -- drawn on the CPU, and on the GPU where
## there is one (EGL off screen; `RETRO_TEST_GPU_API=vulkan`: the renderer's Vulkan way), each the
## kept picture to within 2 levels a color (at most one pixel in 2000 further off: a GPU rounds
## its blending its own way). A picture drawn smaller than it is (by less than a quarter) is not
## among them: the GPU mixes its pixels where the CPU takes the nearest. A change to how the kit draws makes them again:
## `RETRO_GOLDEN_WRITE=1 nim c -r tests/test_golden.nim` (from the CPU's frames), then look at
## what changed before they are committed.

import std/os
import retroui/uirelays/[eglload, screen]
import retroui
import retroui/imaging
from retroui/gfx import gpuReadBacks
import retroui/gpubackend
import harness

gpuPassesWait = true    # (0.99.37: counts what is read back from the first frame -- a pass waited for)

let goldDir = when defined(wasm): (if dirExists("/app/golden"): "/app/golden" else: currentSourcePath().parentDir / "golden")
              else: currentSourcePath().parentDir / "golden"
  ## (a page's: the pictures carried with it -- `retroweb --files:tests`, 0.99.6)
let writing = getEnv("RETRO_GOLDEN_WRITE") == "1"
putEnv("RETRO_GPU", "1")                 # (llvmpipe counts: it is what there is here)

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var egl: Egl
let gpuHere = not writing and (directGpu or egl.openOffscreen(W, H))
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

fakeDriver()

type Scene = enum
  scControls = "controls", scGlass = "controls-glass", scGlossDark = "controls-gloss-dark",
  scText = "text", scPictures = "pictures", scCharts = "charts", scFrosted = "frosted",
  scLens = "lens"

var
  scene = scControls
  name = "Untitled"
  on1 = true
  on2 = false
  pick = 1
  level = 40
  sel = 2
  items: seq[string]
for i in 0 ..< 30: items.add "Row number " & $i
let pic = newBitmap(40, 40)
for y in 0 ..< 40:
  for x in 0 ..< 40:
    pic.px[y * 40 + x] = 0xFF000000'u32 or uint32(x * 6) shl 16 or uint32(y * 6) shl 8 or
                         uint32(((x xor y) and 8) * 24)
changed(pic)
let photo = newBitmap(W, H)
for y in 0 ..< H:
  for x in 0 ..< W:
    photo.px[y * W + x] = 0xFF000000'u32 or uint32(x * 255 div W) shl 16 or
                          uint32(((x div 40 + y div 40) and 1) * 200) shl 8 or uint32(y * 255 div H)
changed(photo)

proc controls() =
  menubar:
    menu "&File": discard menuItem("E&xit")
    menu "&Edit": discard menuItem("&Copy")
  toolbar:
    for g in ["A", "B", "C"]: discard toolButton(g, "Tool " & g)
  statusbar("Ready")
  row([-1, -1]):
    group "Text":
      edit name
      checkbox "First", on1
      checkbox "Second", on2
      radio "One", pick, 1
      radio "Two", pick, 2
      slider level, 0, 100
      progress 0.6
      discard button("OK")
    group "List":
      listbox items, sel, rows = 9

view = proc () =
  case scene
  of scControls, scGlass, scGlossDark: controls()
  of scText:
    let p = place(available(), 400)
    drawLabel(p.x + 10, p.y + 10, "The quick brown fox jumps over the lazy dog 0123456789", ui.theme.text)
    drawLabel(p.x + 10, p.y + 34, "Bold: the quick brown fox", ui.theme.text, bold = true)
    text(p.x + 10, p.y + 60, "Twice the size", ui.theme.text, mag = 2)
    drawLabel(p.x + 10, p.y + 110, "مرحبا بالعالم -- Arabic, joined", ui.theme.text)
    drawLabel(p.x + 10, p.y + 140, "Colored", color(200, 40, 40))
  of scPictures:
    let p = place(available(), 400)
    drawBitmap(rect(p.x + 10, p.y + 10, 40, 40), pic)
    drawBitmap(rect(p.x + 60, p.y + 10, 120, 120), pic)
    # (not one drawn smaller than it is, by less than a quarter: the CPU takes each pixel's
    # nearest, the GPU mixes the four around it -- smoother, by choice; test_gpu's slack)
    masked(rect(p.x + 230, p.y + 10, 120, 120), 60):
      drawBitmap(rect(p.x + 230, p.y + 10, 120, 120), pic)
    masked(rect(p.x + 370, p.y + 10, 120, 80), 16):
      drawBitmap(rect(p.x + 370, p.y + 10, 120, 80), pic)
    roundRect(rect(p.x + 10, p.y + 150, 200, 90), 18, color(90, 140, 220))
    gradientFill(rect(p.x + 230, p.y + 150, 200, 90), color(250, 200, 60), color(200, 40, 90), radius = 12)
    gradientFill(rect(p.x + 10, p.y + 260, 420, 40), color(30, 60, 120), color(200, 220, 250))
  of scCharts:
    row([-1, -1]):
      barChart([3.0, 5, 2, 8, 6], ["a", "b", "c", "d", "e"], h = 180)
      pieChart([30.0, 20, 50], ["one", "two", "three"], h = 180)
    lineChart(@[@[1.0, 3, 2, 5, 4, 6], @[2.0, 2, 3, 3, 5, 4]], names = ["up", "also"], h = 180)
  of scFrosted:
    let p = place(available(), 400)
    drawBitmap(rect(0, 0, W, H), photo)
    backdropBlur(rect(p.x + 60, p.y + 60, 300, 200), 16, color(255, 255, 255, 90), corner = 18)
    drawLabel(p.x + 80, p.y + 80, "Frosted glass", color(20, 20, 20), bold = true)
  of scLens:
    # (glass with a lens's rim: what is round it bent in at its edge)
    let p = place(available(), 400)
    drawBitmap(rect(0, 0, W, H), photo)
    backdropBlur(rect(p.x + 80, p.y + 80, 320, 160), 12, color(255, 255, 255, 60), corner = 40, lens = 14)

let themeBefore = ui.theme
proc setScene(s: Scene) =
  scene = s
  case s
  of scGlass:
    uiLook = lookGlass
    ui.theme = lookSchemes(lookGlass).light
  of scGlossDark:
    uiLook = lookGloss
    ui.theme = lookSchemes(lookGloss).dark
  else:
    uiLook = lookClassic
    ui.theme = themeBefore

proc frame(): seq[uint32] =
  ## (the scene at rest, at the same moment each time: a caret's blink where it was)
  run(6)
  let t0 = ticks
  ticks = 100_000
  invalidate()
  run(1)
  result = if drawnWithGpu(): gpuSnapshot() else: pixels
  ticks = t0

proc same(a: seq[uint32]; s: Scene; how: string) =
  let path = goldDir / ($s & ".png")
  let gold = decodePng(readFile(path))
  doAssert gold.w == W and gold.h == H, path & ": not " & $W & "x" & $H
  var off, worst = 0
  for i in 0 ..< W * H:
    var m = 0
    for k in 0 .. 2:
      m = max(m, abs(int((a[i] shr (8 * k)) and 255) - int((gold.px[i] shr (8 * k)) and 255)))
    worst = max(worst, m)
    if m > 2: inc off
  if off > W * H div 2000:
    let b = newBitmap(W, H)
    for i in 0 ..< W * H: b.px[i] = a[i] or 0xFF000000'u32
    let got = getTempDir() / ("golden-" & how & "-" & $s & ".png")
    discard b.savePng(got)
    echo "  ", $s, " (", how, "): ", off, " pixels off (worst ", worst, "), drawn now: ", got
  check off <= W * H div 2000, $s & " on the " & how & " as kept (" & $off & " off, worst " & $worst & ")"

startApp("golden", W, H)
setGpuMode(gmCpu)
if writing: createDir(goldDir)
for s in Scene:
  setScene(s)
  let a = frame()
  doAssert not drawnWithGpu()
  if writing:
    let b = newBitmap(W, H)
    for i in 0 ..< W * H: b.px[i] = a[i] or 0xFF000000'u32
    doAssert b.savePng(goldDir / ($s & ".png"))
    echo "  wrote ", $s
  else: same(a, s, "CPU")
if gpuHere:
  setGpuMode(gmGpu)
  setScene(scControls)
  discard frame()
  if drawnWithGpu():
    echo "  (", gpuDescription(), ")"
    let reads = gpuReadBacks
    for s in Scene:
      setScene(s)
      same(frame(), s, "GPU")
    check gpuReadBacks == reads, "masks, frosted glass and a lens drawn with nothing read back (" &
          $(gpuReadBacks - reads) & " times)"
  else:
    doAssert not directGpu, "asked for (RETRO_TEST_GPU_API), the GPU did not start: " & gpuDescription()
    echo "  (the GPU did not start here: its pictures not checked)"
else: echo "  (no OpenGL here: the GPU's pictures not checked)"
echo "test_golden: ", passed, " checks passed"
