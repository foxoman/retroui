## 0.99.16, what Dial 2.5-2.9's speed logs found on a tablet (a Maleoon GPU, Vulkan 1.3, 120 Hz),
## without a window: what the next frame needs kept through a short rest (`restDeepMs`), a blur
## whose reach changes each frame taking the textures of the frame before, the memory's count with
## what is the program's own beside what it shares.

import std/[os, strutils]
import retroui/uirelays/[eglload, screen]
import retroui
import retroui/[frameprof, memwatch]
import harness

putEnv("RETRO_GPU", "1")

var passed = 0
template check(cond: bool; what: string) =
  if cond:
    inc passed
    echo "  ok   ", what
  else:
    echo "  FAIL ", what
    quit(1)

fakeDriver()
var t = 0
var blurOn = true
view = proc () =
  fill(rect(0, 0, W, H), color(20, 20, 30))
  label "Dial"
  for i in 0 ..< 5:                              # (Dial's digits: five cells, each under a small blur
    fill(rect(60 + i * 90, 100, 60, 100), color(uint8(40 + (t * 37 + i * 50) mod 200), 120, 200))
    if blurOn:                                   # whose reach changes each frame as the digit comes in)
      backdropBlur(rect(54 + i * 90, 86, 72, 128), radius = 1 + (t + i * 2) mod 12)
startApp("v0.99.16", W, H)
setGpuMode(gmCpu)
run(2)

# ---- the memory's count: its own beside what it shares ------------------------------------------------

let facts = memoryFacts()
check facts.len > 0 and facts[0][0] == "resident", "memoryFacts: all of it first"
when defined(linux):
  check "its own" in facts[0][1] and "its share of what is shared" in facts[0][1],
        "resident with what is the program's alone and its fair share (" & facts[0][1] & ")"
  var partOwn = 0
  for (k, v) in facts:
    if k.startsWith("  ") and "its own" in v: inc partOwn
  check partOwn >= 2, "each part with its own and its share (" & $partOwn & " parts)"

# ---- the GPU -----------------------------------------------------------------------------------------

var egl: Egl
let gpuHere = directGpu or egl.openOffscreen(W, H)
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
if not gpuHere:
  echo "  (the GPU's part skipped: no OpenGL here)"
else:
  setGpuMode(gmGpu)
  run(3)
  check drawnWithGpu(), "the GPU draws (" & gpuDescription() & ")"
  var seen = -1                                  # (the last frame counted: a trace keeps the frames before it)
  proc counted(name: string; frames: int): float =
    startTrace()
    for i in 0 ..< frames:
      inc t
      invalidate()
      run(1)
    var last = seen
    for f in lastFrames():
      if f.number <= seen: continue
      last = max(last, f.number)
      for c in f.counters:
        if c.name == name: result += c.value
    seen = last
    stopTrace()
  discard counted("GPU blur textures made", 24)          # (every reach seen once: its sizes made)
  let made = counted("GPU blur textures made", 24)
  check made == 0, "five blurs whose reach changes each frame, 24 frames: the textures of the frames " &
                   "before taken, " & $made & " made (each frame made its own before)"

  # ---- a short rest keeps what the next frame needs; a long one lets go of it
  proc kept(): int =
    for (what, bytes) in drawingMemory():
      if what == "GPU blurs": return int(bytes)      # (the blurs' spare textures: what a next blur takes)
  blurOn = false
  for i in 0 ..< 4:
    inc t
    invalidate()
    run(1)
  let before = kept()
  check restDeepMs > restTrimMs, "restDeepMs past restTrimMs"
  harness.ticks += restTrimMs + 100
  run(1)
  harness.ticks += 200
  run(1)
  check before > 0 and kept() == before, "three seconds at rest: what the next frame takes stays (the blurs' spare textures, " & $before & " bytes)"
  startTrace()
  inc t
  invalidate()
  run(1)
  var whole = 0.0
  for f in lastFrames():
    if f.number <= seen: continue
    for c in f.counters:
      if c.name == "GPU atlas grown": whole += c.value
  stopTrace()
  check kept() == before and whole == 0, "the frame after it: nothing made again"
  harness.ticks += restTrimMs + 100
  run(1)
  harness.ticks += restDeepMs + 100
  run(1)
  check kept() == 0, "a minute at rest: let go of (" & $kept() & ")"
  blurOn = true
  inc t
  invalidate()
  run(2)
  check kept() > 0, "...and made again when drawn"
  setGpuMode(gmCpu)

echo "v0.99.16: ", passed, " checks passed"
