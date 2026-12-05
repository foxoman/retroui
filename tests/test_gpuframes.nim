## Frames shown by the GPU through Vulkan (0.99.1, `retroui/gpuframes`): the CPU's frame copied into the
## window's swapchain by the GPU and shown -- what the window shows read back (ImageMagick's
## `import`), its changed rows put while the rest stays. Needs an X server ($DISPLAY, e.g.
## `Xvfb :95 &`), Vulkan that shows on X11 windows (lavapipe does) and `import`; skipped without them.

import std/[os, osproc]
import retroui, retroui/[vulkan, gpuframes]
import retroui/uirelays/screen

if not defined(linux) or getEnv("DISPLAY").len == 0:
  echo "test_gpuframes: skipped (no X11 DISPLAY)"
  quit 0
if not vulkanReady():
  echo "test_gpuframes: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0
if findExe("import").len == 0:
  echo "test_gpuframes: skipped (no ImageMagick import)"
  quit 0

let shot = getTempDir() / "retro-vkframes.rgb"
var shots: seq[string]
var frames = 0
var shown = false
var top = color(40, 120, 200)

proc grab(): string =
  ## (the window's pixels as the X server has them: R, G, B a pixel)
  sleep(150)                     # (FIFO: the frame shown at the next refresh)
  let win = cast[uint](windowRelays.nativeWindow().b)      # (X11: the window's id)
  let (o, code) = execCmdEx("import -silent -window " & $win & " -depth 8 rgb:" & shot)
  doAssert code == 0, o
  readFile(shot)

proc rgbAt(s: string; x, y, w: int): (int, int, int) =
  let i = (y * w + x) * 3
  (ord(s[i]), ord(s[i + 1]), ord(s[i + 2]))

showFramesWithGpu(faVulkan)
var lw = 0
app "Vulkan frames", 160, 100:
  inc frames
  fill(rect(0, 0, 160, 100), color(250, 250, 250))
  fill(rect(0, 0, 160, 30), top)
  fill(rect(0, 60, 160, 40), color(200, 40, 40))
  if frames == 4:
    shown = framesShownWith() == faVulkan
    if not shown:
      echo "test_gpuframes: skipped (", gpuFramesError(), ")"
      quitApp()
    lw = windowRelays.getWindowLayout().width
    shots.add grab()
    top = color(20, 200, 60)     # (the next frame: its top rows changed only)
    invalidate()
  elif frames == 8:
    shots.add grab()
    quitApp()
  wakeIn(20)

if not shown: quit 0
removeFile(shot)
let w = lw
doAssert w > 0 and shots[0].len >= w * 100 * 3, "the window read back: " & $shots[0].len
proc near(a: (int, int, int); r, g, b: int): bool =
  abs(a[0] - r) <= 2 and abs(a[1] - g) <= 2 and abs(a[2] - b) <= 2
doAssert near(rgbAt(shots[0], 20, 10, w), 40, 120, 200), "the frame shown: " & $rgbAt(shots[0], 20, 10, w)
doAssert near(rgbAt(shots[0], 20, 45, w), 250, 250, 250) and near(rgbAt(shots[0], 20, 80, w), 200, 40, 40),
         "its middle and bottom too"
doAssert near(rgbAt(shots[1], 20, 10, w), 20, 200, 60), "the changed rows shown: " & $rgbAt(shots[1], 20, 10, w)
doAssert near(rgbAt(shots[1], 20, 80, w), 200, 40, 40), "the rows that did not change still there"
doAssert gpuFramesError() == "", gpuFramesError()
doAssert gpuFramesShown() >= 2, "the frames shown by Vulkan, not the driver: " & $gpuFramesShown()
showFramesTheDriversWay()
doAssert framesShownWith() == faAuto
echo "test_gpuframes: ok (", vulkanDevice(), ")"
