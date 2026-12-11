## The 3D view drawn on the GPU (`view3dgl`) against the same scene drawn
## by the CPU (`render3d`): a car of materials (paint, tires, glass), its
## parts tinted and hidden, a clip at a moment; bars and a box with no
## materials (outlined, a color a triangle) -- the two pictures alike
## (the GPU's own rounding apart). Run under a display with OpenGL
## (Xvfb and Mesa will do), frames on the GPU:
##
##   RETRO_GPU=gpu xvfb-run -a build/gpu3dcheck
##
## Exit code: the failures (2: no GPU here). Its lines go to results.txt
## too, in $RETRO_LIVE_OUT (else the app's data folder): on Android's
## emulator, `sh tests/live/android.sh build/gpu3dcheck.apk
## org.retro.gpu3dcheck live/gpu3d` fetches them.

import std/[math, strutils, os, exitprocs]
import retroui, retroui/[gfx, view3d]

# (0.99.19) The 3D view draws on the GPU through OpenGL: frames drawn by Vulkan -- Android's first,
# its emulator's on Android 11 -- leave it to the CPU, and every comparison failed there
if getEnv("RETRO_GPU_API").len == 0: setGpuApis([gaGl])

include "../carscene.nim"

var car = carScene()
var cam = camera3(yaw = 35, pitch = 18)
fitView(car, cam)
var step = 0
var frames = 0
var failed = 0
var lines: seq[string]
var outDir = getEnv("RETRO_LIVE_OUT")
if outDir.len == 0: outDir = dataDir("gpu3dcheck")
createDir(outDir)

proc say(line: string) =
  echo line
  lines.add line

proc finish(code: int) =
  try: writeFile(outDir / "results.txt", lines.join("\n") & "\n")
  except IOError: echo "gpu3dcheck: results.txt not written"
  setProgramResult(code)
  quitApp()

proc compare(what: string) =
  if not view3dOnGpu():
    say "FAIL " & what & ": the view was not drawn by the GPU"
    inc failed
    return
  let g = view3dPicture()
  if g == nil:
    say "FAIL " & what & ": no picture from the view"
    inc failed
    return
  let c = render3d(car, cam, g.w, g.h)
  var total = 0
  var far = 0
  for i in 0 ..< g.w * g.h:
    var worst = 0
    for sh in [0, 8, 16]:
      let d = abs(int((g.px[i] shr sh) and 255) - int((c.px[i] shr sh) and 255))
      total += d
      worst = max(worst, d)
    if worst > 40: inc far
  let mean = total.float / float(g.w * g.h * 3)
  let farShare = far.float / float(g.w * g.h)
  let ok = mean < 4 and farShare < 0.02
  say (if ok: "PASS " else: "FAIL ") & what & ": mean difference " & formatFloat(mean, ffDecimal, 2) &
      ", pixels far apart " & formatFloat(farShare * 100, ffDecimal, 2) & " %"
  if not ok: inc failed

app "gpu3d", 820, 560:
  discard view3d(car, cam, controls = false)
  inc frames
  if frames == 5 and not drawnWithGpu():
    say "SKIP no GPU here (frames drawn by the CPU)"
    finish(2)
  if frames mod 6 == 0:
    case step
    of 0: compare("the car")
    of 1:
      car.tint("Car", color(0, 90, 200))
      sceneChanged(car)
    of 2: compare("tinted")
    of 3:
      car.tint("Car", Color())
      car.setVisible("Door", false)
      car.seekAnimation("WheelsTurn", 0.7)
    of 4: compare("a part hidden, a clip at a moment")
    of 5:
      cam.yaw = 200
      cam.pitch = -10
    of 6: compare("from behind and below")
    of 7:
      # a scene without materials: bars with outlines, a box with a color a
      # triangle -- shaded on the GPU as the CPU shades them
      car = bars3d(@[@[3.0, 5, 2, 4], @[4.0, 1, 6, 2]], colLabels = ["Q1", "Q2", "Q3", "Q4"])
      var bx = box(1.2, 1.2, 1.2, color(200, 200, 200), "Painted")
      bx.pos = vec3(-1.5, 0.6, 0.5)
      for i in 0 ..< bx.tris.len:
        bx.colors.add color(uint8(60 + 30 * (i mod 6)), uint8(200 - 25 * (i mod 7)), uint8(90 + 20 * (i mod 5)))
      car.add bx
      cam = camera3(yaw = 35, pitch = 25)
      fitView(car, cam)
      sceneChanged(car)
    of 8: compare("bars and a painted box, no materials, outlined")
    else:
      say "DONE " & $failed
      finish(failed)
    inc step
  wakeIn(16)
