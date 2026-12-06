## The GTK 4 driver drawn by the GPU renderer (0.99.3): the same scene -- fills, rounded and
## gradient shapes, frosted glass with a lens -- shown by GTK on the CPU and with the GPU
## (OpenGL ES with no window, the parts that changed read into the surface GTK paints), the
## screen's picture of each (ImageMagick's `import`) the same to within 2 levels a color. No
## text: GTK's Pango draws it on the CPU, the kit's own engine on the GPU. See `run.sh`. Built
## with `-d:features.uirelays.siwin` (and Siwin's packages on the path) it checks Siwin's window
## the same way: there the X11 driver's EGL draws on it.
##
##   GTKCHECK_SHOT=cpu.png ./gtkcheck              (RETRO_GPU=cpu: the CPU's picture)
##   GTKCHECK_SHOT=gpu.png GTKCHECK_LIKE=cpu.png ./gtkcheck   (with the GPU: drawn by it, the same)

import std/[os, osproc, times]
import retroui
import retroui/imaging

var
  frames = 0
  start = 0.0
  failed = 0

proc check(ok: bool; what: string) =
  echo (if ok: "PASS " else: "FAIL "), what
  if not ok: inc failed

proc compare(a, b: string) =
  let x = decodePng(readFile(a))
  let y = decodePng(readFile(b))
  if x == nil or y == nil or x.w != y.w or x.h != y.h:
    check(false, "two pictures of the same size")
    return
  var off, worst = 0
  for i in 0 ..< x.px.len:
    var m = 0
    for k in 0 .. 2: m = max(m, abs(int((x.px[i] shr (8 * k)) and 255) - int((y.px[i] shr (8 * k)) and 255)))
    worst = max(worst, m)
    if m > 2: inc off
  check(off <= x.px.len div 2000, "the GPU's frame shown as the CPU's (" & $off & " pixels off, worst " &
        $worst & ")")

app "GTK check", 480, 320:
  let r = rect(0, 0, 480, 320)
  fill(r, color(40, 70, 120))
  gradientFill(rect(20, 20, 200, 120), color(250, 200, 60), color(200, 60, 90), radius = 18)
  roundRect(rect(240, 30, 200, 100), 24, color(90, 200, 140))
  fill(rect(60, 170, 360, 40), color(240, 240, 250))
  backdropBlur(rect(140, 90, 220, 160), 12, color(255, 255, 255, 60), corner = 28, lens = 12)
  inc frames
  if start == 0: start = epochTime()
  wakeIn(30)
  if frames > 20 and epochTime() - start > 1.5:
    if getEnv("GTKCHECK_LIKE") != "":
      check(drawnWithGpu(), "drawn by the GPU renderer: " & gpuDescription())
    let shot = getEnv("GTKCHECK_SHOT", getTempDir() / "gtkcheck.png")
    check(execCmd("import -window root " & quoteShell(shot)) == 0, "the screen's picture taken")
    if getEnv("GTKCHECK_LIKE") != "": compare(getEnv("GTKCHECK_LIKE"), shot)
    quitApp()

quit failed
