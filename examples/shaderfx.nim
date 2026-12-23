## Shader FX: an app's own effect (0.99.34, `retroui/effects`) -- rings running over a picture,
## written once in GLSL (examples/effects/ripple.frag), drawn by whichever GPU draws the window
## (OpenGL, Vulkan, Metal, Direct3D, WebGPU) and by a Nim proc where the processor draws it.
##
##   python3 tools/shaders.py --effect examples/effects/ripple.frag   (made again after a change)
##   nim c -r examples/shaderfx.nim
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/math
import retroui
import retroui/effects
import effects/ripplefx

var speed = 4
var tint = 2
const Tints = [("Gold", [1'f32, 0.8, 0.2]), ("Sea", [0.2'f32, 0.6, 1.0]), ("White", [1'f32, 1, 1])]

# (the picture under the rings: a gradient made once)
let under = newBitmap(256, 160)
for y in 0 ..< under.h:
  for x in 0 ..< under.w:
    under.px[y * under.w + x] = 0xFF000000'u32 or (uint32(x) shl 16) or (uint32(y + 60) shl 8) or 140'u32
changed(under)

# (the same rings for the processor: what its frames draw)
rippleEffect.cpu = proc (u, v: float32; p: openArray[float32]): uint32 {.nimcall.} =
  var dx = (u - 0.5) * p[0] / p[1]
  let dy = v - 0.5
  let r = sqrt(dx * dx + dy * dy)
  let ring = 0.5 + 0.5 * sin(r * 40 - p[2] * p[3])
  let a = p[7] * ring * (1 - clamp((r - 0.3) / 0.2, 0, 1))
  let c = effectInput(u, v)
  proc mix(under: uint32; tint: float32): uint32 =
    uint32(clamp(float32(under) * (1 - a) + tint * 255 * a, 0, 255))
  0xFF000000'u32 or (mix((c shr 16) and 255, p[4]) shl 16) or (mix((c shr 8) and 255, p[5]) shl 8) or
    mix(c and 255, p[6])

app "Shader FX", 420, 320:
  label "Rings drawn by the GPU's own shader -- or the processor's proc:"
  let r = place(dp(360), dp(200))
  let t = Tints[tint][1]
  drawEffect(r, rippleEffect, [float32(speed), t[0], t[1], t[2], 0.8], input = under)
  row([60, -1]):
    label "&Speed:"
    slider(speed, 0, 10)
  row:
    for i, (name, _) in Tints: radio(name, tint, i)
