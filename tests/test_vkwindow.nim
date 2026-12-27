## The GPU renderer drawing a window with Vulkan (0.99.2, `drawWithVulkan`): the frame drawn into
## the window's swapchain -- turned the right way up; 0.99.12: drawn straight into its images,
## upright, RETRO_VULKAN_DIRECT=0 through the frame's own image -- read back from the window
## (ImageMagick's `import`), then a part of it changed. Needs an X server ($DISPLAY, e.g. `Xvfb :95 &`), Vulkan
## that draws and shows on X11 windows (lavapipe does) and `import`; skipped without them.

import std/[os, osproc]
import retroui, retroui/[vulkan, gpuframes]
import retroui/uirelays/screen

if not defined(linux) or getEnv("DISPLAY").len == 0:
  echo "test_vkwindow: skipped (no X11 DISPLAY)"
  quit 0
if not vulkanReady():
  echo "test_vkwindow: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0
if findExe("import").len == 0:
  echo "test_vkwindow: skipped (no ImageMagick import)"
  quit 0
putEnv("RETRO_GPU", "1")                 # (lavapipe counts: it is what there is here)
putEnv("RETRO_WINDOW_STATE", "/dev/null")   # (as large as it is made here, not as the last run left it)

let shot = getTempDir() / "retro-vkwindow.rgb"
var shots: seq[string]
var frames = 0
var drawn = false
var top = color(40, 120, 200)
var lw = 0
var held: array[3, bool]

proc grab(): string =
  sleep(150)
  let win = cast[uint](windowRelays.nativeWindow().b)
  let (o, code) = execCmdEx("import -silent -window " & $win & " -depth 8 rgb:" & shot)
  doAssert code == 0, o
  readFile(shot)

proc rgbAt(s: string; x, y, w: int): (int, int, int) =
  let i = (y * w + x) * 3
  (ord(s[i]), ord(s[i + 1]), ord(s[i + 2]))

# (the window made larger, as by its edge: from another connection to the X server, as a window manager does it)
proc XOpenDisplay(name: cstring): pointer {.importc, dynlib: "libX11.so.6", cdecl.}
proc XResizeWindow(d: pointer; w: culong; x, y: cuint): cint {.importc, dynlib: "libX11.so.6", cdecl.}
proc XCloseDisplay(d: pointer): cint {.importc, dynlib: "libX11.so.6", cdecl.}
proc sizeTo(w, h: int) =
  let d = XOpenDisplay(nil)
  if d == nil: return
  discard XResizeWindow(d, cast[culong](windowRelays.nativeWindow().b), cuint(w), cuint(h))
  discard XCloseDisplay(d)
var large = (0, 0)
var largeAt = 0

drawWithVulkan()
app "Vulkan window", 160, 100:
  inc frames
  fill(rect(0, 0, 160, 100), color(250, 250, 250))
  fill(rect(0, 0, 160, 30), top)
  fill(rect(0, 60, 160, 40), color(200, 40, 40))
  if largeAt > 0:
    fill(rect(0, 0, ui.w, ui.h), color(250, 250, 250))
    fill(rect(ui.w - 20, ui.h - 20, 20, 20), color(40, 60, 200))
  if frames == 4:
    drawn = drawnWithVulkan()
    if not drawn:
      echo "test_vkwindow: skipped (", vulkanRendererError(), ")"
      quitApp()
    lw = windowRelays.getWindowLayout().width
    shots.add grab()
    top = color(20, 200, 60)
    invalidate()
  elif frames == 8:
    shots.add grab()
    # (0.99.11: at rest the frame's own image let go of -- the swapchain holds what is shown --:
    # the next frame makes it again and draws it whole, not only what changed)
    trimDrawingAtRest()
    top = color(200, 200, 40)
    invalidate()
  elif frames == 12:
    shots.add grab()
    # (0.99.50, Naqra's 3: the processor draws from here -- as where Vulkan is only software --: the window
    # must not be Vulkan's any more, or Android refuses it to anyone else)
    held[0] = vulkanHoldsWindow()
    setGpuMode(gmCpu)
    top = color(120, 40, 200)
    invalidate()
  elif frames == 16:
    held[1] = vulkanHoldsWindow()
    shots.add grab()
    setGpuMode(gmGpu)
    top = color(10, 90, 90)
    invalidate()
  elif frames == 20:
    held[2] = vulkanHoldsWindow() and drawnWithVulkan()
    shots.add grab()
    # (0.99.52, Daftar's: made larger, the images were of the size before: black where it had grown)
    largeAt = frames
    sizeTo(420, 300)
  elif largeAt > 0 and frames >= largeAt + 6:
    let l = windowRelays.getWindowLayout()
    large = (l.width, l.height)
    shots.add grab()
    quitApp()
  wakeIn(20)

if not drawn: quit 0
removeFile(shot)
let w = lw
proc near(a: (int, int, int); r, g, b: int): bool =
  abs(a[0] - r) <= 2 and abs(a[1] - g) <= 2 and abs(a[2] - b) <= 2
doAssert near(rgbAt(shots[0], 20, 10, w), 40, 120, 200), "the top drawn at the top: " & $rgbAt(shots[0], 20, 10, w)
doAssert near(rgbAt(shots[0], 20, 80, w), 200, 40, 40), "the foot at the foot: " & $rgbAt(shots[0], 20, 80, w)
doAssert near(rgbAt(shots[0], 20, 45, w), 250, 250, 250), "the middle"
doAssert near(rgbAt(shots[1], 20, 10, w), 20, 200, 60), "the part changed: " & $rgbAt(shots[1], 20, 10, w)
doAssert near(rgbAt(shots[1], 20, 80, w), 200, 40, 40), "the rest kept"
doAssert near(rgbAt(shots[2], 20, 10, w), 200, 200, 40) and near(rgbAt(shots[2], 20, 80, w), 200, 40, 40) and
         near(rgbAt(shots[2], 20, 45, w), 250, 250, 250),
         "after a rest's trim (the frame's image let go of): drawn whole again -- " & $rgbAt(shots[2], 20, 80, w)
doAssert held == [true, false, true], "the window let go of for the processor, taken again: " & $held
doAssert near(rgbAt(shots[3], 20, 10, w), 120, 40, 200) and near(rgbAt(shots[3], 20, 80, w), 200, 40, 40),
         "the processor's frame in the window Vulkan let go of -- " & $rgbAt(shots[3], 20, 10, w)
doAssert near(rgbAt(shots[4], 20, 10, w), 10, 90, 90) and near(rgbAt(shots[4], 20, 80, w), 200, 40, 40),
         "Vulkan's again -- " & $rgbAt(shots[4], 20, 10, w)
doAssert large[0] > w and shots[5].len >= large[0] * large[1] * 3, "the window larger: " & $large
doAssert near(rgbAt(shots[5], large[0] - 4, large[1] - 4, large[0]), 40, 60, 200) and
         near(rgbAt(shots[5], large[0] - 40, large[1] div 2, large[0]), 250, 250, 250),
         "made larger: drawn to its new corner -- " & $rgbAt(shots[5], large[0] - 4, large[1] - 4, large[0])
echo "test_vkwindow: ok (", vulkanDevice(), ")"
