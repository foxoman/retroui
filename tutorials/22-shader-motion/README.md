# Lesson 22: An effect of your own, and things that move

**Level:** advanced · **Time:** 30 minutes · **You learn:** a shader of the app's own drawn by every GPU (and by the processor), a thing moving along a line, one shape becoming another, an SVG that moves by itself

The kit draws its controls with its own shaders. Your app can have one too: you write it once in GLSL, a tool makes it into the language of every GPU the kit draws with -- OpenGL, Vulkan, Metal, Direct3D, WebGPU -- and a Nim proc of yours draws the same picture where the processor draws the window. Then two kinds of movement: one the code makes (a dot going round a line, a button's mark turning into another), one a file carries (an SVG with its own animation).

![A soft light breathing in the middle of a dark panel](step1.png)

## Step 1: a shader of your own

The effect is a function: for each pixel, its colour. This one is a light breathing in the middle -- `glow.frag`, beside this lesson:

```glsl
layout(push_constant) uniform P {
  vec2 uSize;     // (the kit's: the effect's size, device pixels)
  float uTime;    // (the kit's: seconds -- the effect moves)
  float uSpeed;   // how fast it breathes
  vec4 uTint;     // its colour, straight alpha
} p;

vec4 effect(vec2 uv, vec2 px) {
  vec2 d = uv - 0.5;
  d.x *= p.uSize.x / p.uSize.y;
  float glow = 0.6 + 0.4 * sin(p.uTime * p.uSpeed);
  float a = p.uTint.a * glow * (1.0 - smoothstep(0.0, 0.5, length(d)));
  return vec4(p.uTint.rgb, a);
}
```

`python3 tools/shaders.py --effect glow.frag` makes it into every backend's language once, in `glowfx.nim` (its `glowEffect`). You keep the `.frag` and make the module again after a change -- never edit the module itself.

```nim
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
```

`drawEffect(r, glowEffect, params)` draws it over `r`. The kit fills `uSize` and `uTime` itself; your numbers fill the rest of the block, in order: `uSpeed`, then the four of `uTint`. An effect that reads `uTime` moves, so it asks for frames -- only while it can be seen.

`glowEffect.cpu` is the same light for the processor: the pixel at `u`, `v` (0 .. 1 from the top left) and the block's numbers (`p[0]` and `p[1]` the size, `p[2]` the time, then yours). Without it, where no GPU draws the window, the effect is left out. Keep the two the same: the picture above is the processor's.

## Step 2: along a line, one shape into another

```nim
import std/math
import retroui, retroui/motion

# a route of points, and two shapes of a button: a triangle (play) and a square (pause)
var route: seq[(float, float)]
for i in 0 .. 40:
  let t = float(i) / 40 * 2 * PI
  route.add (180 + 130 * sin(t), 90 + 50 * sin(2 * t))   # a figure of eight
let play = @[(0.0, 0.0), (26.0, 15.0), (0.0, 30.0)]
let pause = @[(0.0, 0.0), (26.0, 0.0), (26.0, 30.0), (0.0, 30.0)]
var playing = false

app "Moves", 360, 300:
  let area = canvas(0, 180)
  fill(area, color(250, 248, 240))
  var line = route
  for p in line.mitems: p = (p[0] + float(area.x), p[1] + float(area.y))
  for i in 1 ..< line.len:
    thickLine(line[i - 1][0], line[i - 1][1], line[i][0], line[i][1], 2, color(200, 200, 210))
  let at = alongPath(line, ms = 4000, closed = true)     # where it is now, and its way
  disc(at.x, at.y, 9, color(230, 90, 40))
  let btn = canvas(60, 50)
  if control(idOf("toggle"), btn, arButton, if playing: "Pause" else: "Play").clicked:
    playing = not playing
  disc(float(btn.x + 30), float(btn.y + 25), 25, color(225, 228, 236))
  var shape = morphed(play, pause, playing, closed = true)  # one shape becoming the other
  for p in shape.mitems: p = (p[0] + float(btn.x + 17), p[1] + float(btn.y + 10))
  polygon(shape, color(40, 40, 60))
```

![A dot on a figure of eight, the button's mark a square now](step2.png)

`alongPath(line, ms = 4000, closed = true)` is where a thing is on the line now -- its `x`, `y` and the way it goes there, `angle` -- the whole line in four seconds, at an even speed whatever the points' spacing, again and again. It asks for frames only while it moves, and stays at its start when the user asked for less movement.

`morphed(play, pause, playing)` is a shape on its way: the triangle while `playing` is false, the square while it is true, and between them for a moment after it changes, on a spring. The two shapes need not have as many points: both are brought to the same number along them.

`control(id, r, arButton, name)` makes the place a button of your own -- clicked, focused, said to a screen reader by its name.

## Step 3: movement a file carries

```nim
import retroui, retroui/svganim
import retroui/svgimport

# an SVG that moves by itself (its own <animate>): a file a designer made, here in the code
const Spinner = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <circle cx="50" cy="50" r="40" fill="none" stroke="#dde" stroke-width="10"/>
  <circle cx="50" cy="50" r="40" fill="none" stroke="#3a7" stroke-width="10"
          stroke-dasharray="60 200">
    <animateTransform attributeName="transform" type="rotate" from="0 50 50" to="360 50 50"
                      dur="1.2s" repeatCount="indefinite"/>
  </circle>
</svg>"""
let spinner = parseSvgAnimation(Spinner)      # readSvgAnimation("spinner.svg") for a file

app "From a file", 300, 220:
  label "Loading the songs..."
  svgAnimation(spinner, 120, 120)             # frames only while it can be seen
```

![A ring going round, under "Loading the songs..."](step3.png)

`parseSvgAnimation` reads an SVG with its own animation -- `animate`, `animateTransform`, `animateMotion`, `set` -- the way a designer saves one; `readSvgAnimation(path)` reads it from a file. `svgAnimation(a, w, h)` puts it in the layout and plays it, a frame each 16 ms only while it can be seen. A Lottie file plays the same way: `readLottie(path)` and `lottie(a, w, h)` (`retroui/lottie`).

## What you learned

- An effect of your own: GLSL once, `tools/shaders.py --effect` for every GPU, a Nim proc for the processor, `drawEffect`.
- `alongPath` for a thing going along a line, `morphed` for one shape becoming another.
- A file's own movement: `svgAnimation`, `lottie`.

[examples/shaderfx.nim](../../examples/shaderfx.nim) is a ripple running over a picture; [the controls guide](../../docs/controls.md) has `drawEffect` and the motion procs with their pictures.

Next: [Lesson 23, Work while the app is closed](../23-closed-app/) -- a check every so often, the device's start, a tile, a service, the home screen's widget.
