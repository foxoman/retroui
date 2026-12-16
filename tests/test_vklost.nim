## (0.99.29) Vulkan's device lost -- a GPU reset, VK_ERROR_DEVICE_LOST, taken as lost here
## (`vulkanLoseDeviceAt`) -- and made again: the processor draws the frames meanwhile, a new device
## draws them after, the window's pixels right each time (read back from the window with
## ImageMagick's `import`). Needs an X server ($DISPLAY), Vulkan that shows on X11 windows (lavapipe
## does) and `import`; skipped without them.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc]
import retroui, retroui/[vulkan, gpuframes]
import retroui/uirelays/screen

if not defined(linux) or getEnv("DISPLAY").len == 0:
  echo "test_vklost: skipped (no X11 DISPLAY)"
  quit 0
if not vulkanReady():
  echo "test_vklost: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0
if findExe("import").len == 0:
  echo "test_vklost: skipped (no ImageMagick import)"
  quit 0
putEnv("RETRO_GPU", "1")                 # (lavapipe counts: it is what there is here)

let shot = getTempDir() / "retro-vklost.rgb"
var frames = 0
var before, meanwhile, after = false
var afterAt = 0
var top = color(40, 120, 200)
var shots: seq[string]
var lw = 0

proc grab(): string =
  sleep(150)
  let win = cast[uint](windowRelays.nativeWindow().b)
  let (o, code) = execCmdEx("import -silent -window " & $win & " -depth 8 rgb:" & shot)
  doAssert code == 0, o
  readFile(shot)

proc rgbAt(s: string; x, y, w: int): (int, int, int) =
  let i = (y * w + x) * 3
  (ord(s[i]), ord(s[i + 1]), ord(s[i + 2]))

drawWithVulkan()
vulkanLoseDeviceAt(6)
app "Vulkan lost", 160, 100:
  inc frames
  fill(rect(0, 0, 160, 100), color(250, 250, 250))
  fill(rect(0, 0, 160, 30), top)
  fill(rect(0, 60, 160, 40), color(200, 40, 40))
  if frames == 4:
    before = drawnWithVulkan()
    if not before:
      echo "test_vklost: skipped (", vulkanRendererError(), ")"
      quitApp()
    lw = windowRelays.getWindowLayout().width
  elif frames == 8:
    # (the device lost as frame 6 was shown: the processor draws now)
    meanwhile = not drawnWithVulkan()
    top = color(20, 200, 60)
  elif frames == 10:
    shots.add grab()
  elif frames >= 24 and drawnWithVulkan() and not after:
    after = true
    afterAt = frames
    top = color(200, 200, 40)
  elif after and frames == afterAt + 4 and shots.len == 1:
    # (a few frames on, as test_vkwindow: Vulkan's frames reach the window a frame or two after)
    shots.add grab()
    quitApp()
  elif frames > 120:
    quitApp()
  invalidate()
  wakeIn(20)

if not before: quit 0
removeFile(shot)
proc near(a: (int, int, int); r, g, b: int): bool =
  abs(a[0] - r) <= 2 and abs(a[1] - g) <= 2 and abs(a[2] - b) <= 2
doAssert meanwhile, "the processor drew while the device was lost"
doAssert vulkanDeviceLosses() == 1, "the loss counted: " & $vulkanDeviceLosses()
doAssert after, "Vulkan drew again, on a new device: " & vulkanRendererError()
doAssert shots.len == 2
doAssert near(rgbAt(shots[0], 20, 10, lw), 20, 200, 60) and near(rgbAt(shots[0], 20, 80, lw), 200, 40, 40),
         "drawn by the processor meanwhile: " & $rgbAt(shots[0], 20, 10, lw)
doAssert near(rgbAt(shots[1], 20, 10, lw), 200, 200, 40) and near(rgbAt(shots[1], 20, 80, lw), 200, 40, 40) and
         near(rgbAt(shots[1], 20, 45, lw), 250, 250, 250),
         "drawn by the new device: " & $rgbAt(shots[1], 20, 10, lw)
echo "test_vklost: ok (", vulkanDevice(), ")"
