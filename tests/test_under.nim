## System views under the app's drawing (0.99, `underView`): the spot see-through in a clear
## frame, what is drawn after it on it, and a press there that no control takes handed to the
## view -- its moves and its end too --, one on a control drawn on it, a menu or a dialog over
## it kept by the app.

import std/os
import retroui
import retroui/uirelays/[eglload, screen]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

var sent: seq[string]
underForward = proc (key: string; action, x, y: int) {.nimcall.} =
  sent.add key & " " & $action & " " & $x & "," & $y

fakeDriver()
startApp("Under", W, H)
transparentFrame = true          # (Android's: the app's picture see-through over its views)
let spot = rect(100, 100, 300, 200)
let play = rect(130, 250, 80, 30)
var pressed = 0
var dialogOn = false
view = proc () =
  fill(rect(0, 0, W, H), Color(r: 200, g: 30, b: 30, a: 255))
  underView("video:a", spot)
  fill(rect(300, 120, 40, 40), Color(r: 255, g: 255, b: 255, a: 255))           # (a caption, a card: on it)
  if buttonAt("play", play, "Play"): inc pressed
  dialog(dialogOn, "Over it", 200):
    label("A dialog")

run(2)
check (pixels[150 * W + 150] and 0xFF000000'u32) == 0, "the spot is see-through"
check pixels[150 * W + 150] == 0, "nothing of the app's color under it"
check px(310, 130) == 0xFFFFFF, "what is drawn after it is drawn on it"
check px(50, 50) == 0xC81E1E, "the rest is the app's"

click(rect(200, 150, 10, 10), dx = 0, dy = 0)
check sent.len >= 2 and sent[0] == "video:a 0 200,150" and sent[^1] == "video:a 1 200,150",
      "a press on the spot goes to the view, its end too (" & $sent & ")"
sent.setLen 0
down(200, 150); run()
move(220, 160); run()
up(220, 160); run()
check sent == @["video:a 0 200,150", "video:a 2 220,160", "video:a 1 220,160"],
      "the press's moves and its end follow it (" & $sent & ")"
sent.setLen 0
click(play)
check pressed == 1 and sent.len == 0, "a control drawn on it takes its own press"
click(rect(20, 20, 10, 10))
check sent.len == 0, "a press beside it is the app's"
dialogOn = true
run(2)
sent.setLen 0
click(rect(110, 110, 10, 10), dx = 0, dy = 0)
check sent.len == 0, "a dialog over the app keeps the press"
dialogOn = false
run(2)

# (the GPU's frame: the same spot see-through -- none of the app's color there)
putEnv("RETRO_GPU", "1")
var egl: Egl
if egl.openOffscreen(W, H):
  eglload.current = egl
  gpuRelays = GpuRelays(
    startGpu: proc (): bool = true,
    stopGpu: proc () = discard,
    swapGpu: proc (): bool = true,
    gpuProc: proc (name: cstring): pointer = eglload.current.glProc(name),
    gpuIsEs: proc (): bool = true,
    gpuGeneration: proc (): int = 0,
    gpuReady: proc (): bool = true)
  setGpuMode(gmGpu)
  invalidate()
  run(1)
  if drawnWithGpu():
    let g = gpuSnapshot()
    check g[150 * W + 150] == 0 and g[50 * W + 50] == 0xC81E1E'u32 and g[130 * W + 310] == 0xFFFFFF'u32,
          "the GPU's frame: see-through there too, what is after it on it"
  setGpuMode(gmCpu)
else:
  echo "  (no OpenGL here: the GPU's frame not checked)"
transparentFrame = false
echo "under: ", passed, " checks passed"
