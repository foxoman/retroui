#> frames(20)
#> shot("22-shader-motion--step1")
import std/math
import retroui, retroui/effects
import glowfx                                 # made from glow.frag by tools/shaders.py --effect

# the same light for the processor, where no GPU draws the window
glowEffect.cpu = proc (u, v: float32; p: openArray[float32]): uint32 {.nimcall.} =
  let dx = (u - 0.5) * p[0] / p[1]
  let dy = v - 0.5
  let glow = 0.6 + 0.4 * sin(p[2] * p[3])
  let t = clamp(sqrt(dx * dx + dy * dy) / 0.5, 0, 1)
  let a = p[7] * glow * (1 - t * t * (3 - 2 * t))   # (the shader's smoothstep)
  (uint32(a * 255) shl 24) or (uint32(p[4] * 255) shl 16) or (uint32(p[5] * 255) shl 8) or
    uint32(p[6] * 255)

app "Glow", 360, 260:
  label "A light of your own, breathing:"
  let r = canvas(0, 180)
  fill(r, color(20, 22, 34))
  # the block's numbers after uSize and uTime: uSpeed, then uTint's red, green, blue and alpha
  drawEffect(r, glowEffect, [2.5'f32, 1.0, 0.75, 0.3, 0.9])
