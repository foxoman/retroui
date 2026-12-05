## The GPU renderer drawn through ANGLE's way (0.99.2, `drawWithAngle`): its EGL and GLES
## libraries looked for in $RETRO_ANGLE_DIR, opened on the window the driver names, the frame
## drawn and read back from the window (ImageMagick's `import`), then a part of it changed. Here,
## on Linux, the system's EGL stands in for ANGLE's (a folder of links to it): what is tried is
## the way there -- the files found, the window taken, the relays, the frames --, not Direct3D 11
## or Metal. Needs an X server ($DISPLAY), EGL and `import`; skipped without them.

import std/[os, osproc]
import retroui, retroui/[angle, gpuframes]
import retroui/uirelays/screen

const egl = "/usr/lib/x86_64-linux-gnu/libEGL.so.1"
const gles = "/usr/lib/x86_64-linux-gnu/libGLESv2.so.2"
if not defined(linux) or getEnv("DISPLAY").len == 0:
  echo "test_angle: skipped (no X11 DISPLAY)"
  quit 0
if not fileExists(egl) or not fileExists(gles) or findExe("import").len == 0:
  echo "test_angle: skipped (no EGL, or no ImageMagick import)"
  quit 0
putEnv("RETRO_GPU", "1")                 # (llvmpipe counts: it is what there is here)
let dir = getTempDir() / "retro-angle-test"
createDir(dir)
for (name, real) in [("libEGL.so", egl), ("libGLESv2.so", gles)]:
  removeFile(dir / name)
  createSymlink(real, dir / name)
putEnv("RETRO_ANGLE_DIR", dir)
doAssert angleFound(), "the libraries found in RETRO_ANGLE_DIR"

let shot = getTempDir() / "retro-angle.rgb"
var shots: seq[string]
var frames = 0
var drawn = false
var top = color(40, 120, 200)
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

drawWithAngle()
app "ANGLE window", 160, 100:
  inc frames
  fill(rect(0, 0, 160, 100), color(250, 250, 250))
  fill(rect(0, 0, 160, 30), top)
  fill(rect(0, 60, 160, 40), color(200, 40, 40))
  if frames == 4:
    drawn = drawnWithAngle()
    if not drawn:
      echo "test_angle: skipped (", angleError(), ")"
      quitApp()
    lw = windowRelays.getWindowLayout().width
    shots.add grab()
    top = color(20, 200, 60)
    invalidate()
  elif frames == 8:
    shots.add grab()
    quitApp()
  wakeIn(20)

removeDir(dir)
if not drawn: quit 0
removeFile(shot)
let w = lw
proc near(a: (int, int, int); r, g, b: int): bool =
  abs(a[0] - r) <= 2 and abs(a[1] - g) <= 2 and abs(a[2] - b) <= 2
doAssert near(rgbAt(shots[0], 20, 10, w), 40, 120, 200), "the top drawn at the top: " & $rgbAt(shots[0], 20, 10, w)
doAssert near(rgbAt(shots[0], 20, 80, w), 200, 40, 40), "the foot at the foot: " & $rgbAt(shots[0], 20, 80, w)
doAssert near(rgbAt(shots[1], 20, 10, w), 20, 200, 60), "the part changed: " & $rgbAt(shots[1], 20, 10, w)
doAssert near(rgbAt(shots[1], 20, 80, w), 200, 40, 40), "the rest kept"
echo "test_angle: ok"
