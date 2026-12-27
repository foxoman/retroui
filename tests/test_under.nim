## System views under the app's drawing (0.99, `underView`): the spot see-through in a clear
## frame, what is drawn after it on it, and a press there that no control takes handed to the
## view -- its moves and its end too --, one on a control drawn on it, a menu or a dialog over
## it kept by the app; on the GPU, frosted glass and a mask over it as the CPU draws them, their
## alpha too (0.99.3).

import std/[os, strutils]
import retroui
import retroui/uirelays/[eglload, screen, input]
from retroui/gfx import gpuReadBacks
import retroui/gpubackend
import harness

gpuPassesWait = true    # (0.99.37: counts what is read back from the first frame -- a pass waited for)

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

# (0.99.38, Jamra's) where the app draws nothing: the window's own colour, opaque -- not clear (an
# Android window with a web page shown went white there, the app's text dark-scheme light)
proc ground(): uint32 =
  let w = ui.theme.window
  0xFF000000'u32 or (uint32(w.r) shl 16) or (uint32(w.g) shl 8) or uint32(w.b)
let appView = view
let appTheme = ui.theme
ui.theme = harmonyScheme(color(52, 211, 178), color(9, 14, 15), color(226, 236, 233), true)   # (Jamra's dark)
view = proc () = underView("video:a", spot)
invalidate()
run(2)
check pixels[20 * W + 20] == ground() and (pixels[150 * W + 150] and 0xFF000000'u32) == 0,
      "nothing drawn there: the window's colour, opaque, the spot still see-through (" &
      toHex(pixels[20 * W + 20]) & ", " & toHex(ground()) & ")"
view = appView
ui.theme = appTheme
invalidate()
run(2)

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
if directGpu or egl.openOffscreen(W, H, alpha = true):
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
    view = proc () = underView("video:a", spot)
    invalidate()
    run(2)
    let ga = gpuSnapshot(alpha = true)
    check ga[20 * W + 20] == ground() and ga[150 * W + 150] == 0,
          "the GPU's frame: where nothing is drawn the window's colour, opaque (" & toHex(ga[20 * W + 20]) & ")"
    view = appView
    invalidate()
    run(2)
    # (0.99.3: frosted glass -- tinted, rounded, a lens's rim -- and a mask over the spot: their
    # alpha blurred and mixed as the CPU's, by shaders, nothing read back)
    let viewBefore = view
    view = proc () =
      fill(rect(0, 0, W, H), Color(r: 200, g: 30, b: 30, a: 255))
      underView("video:a", spot)
      fill(rect(140, 140, 60, 30), Color(r: 20, g: 90, b: 220, a: 255))
      backdropBlur(rect(60, 80, 200, 140), 12, color(255, 255, 255, 60), corner = 24)
      backdropBlur(rect(300, 180, 160, 100), 10, corner = 20, lens = 10)
      masked(rect(320, 60, 120, 100), 30):
        fill(rect(320, 60, 120, 100), Color(r: 30, g: 160, b: 60, a: 255))
    let reads = gpuReadBacks
    invalidate()
    run(2)
    let gg = gpuSnapshot(alpha = true)
    check gpuReadBacks == reads, "glass and a mask on a see-through frame: nothing read back"
    setGpuMode(gmCpu)
    invalidate()
    run(2)
    var off, worst = 0
    for i in 0 ..< W * H:
      var m = 0
      for k in 0 .. 3: m = max(m, abs(int((gg[i] shr (8 * k)) and 255) - int((pixels[i] shr (8 * k)) and 255)))
      worst = max(worst, m)
      if m > 3: inc off
    check off == 0, "the GPU's glass and mask there as the CPU's, alpha too (" & $off & " off, worst " &
          $worst & ")"
    check (gg[200 * W + 200] shr 24) < 128, "the glass over the spot see-through (alpha " &
          $(gg[200 * W + 200] shr 24) & ")"
    view = viewBefore
  setGpuMode(gmCpu)
else:
  echo "  (no OpenGL here: the GPU's frame not checked)"
transparentFrame = false

# (0.99.1) two fingers: the second's coming lets the first's press go far away (the driver's
# way) -- kept the view's, both fingers handed to it as they are; and the keyboard to a web
# page laid under, given back by Back or a press on the app
var sent2: seq[string]
underForward2 = proc (key: string; action: int; xy: array[4, int]) {.nimcall.} =
  sent2.add key & " " & $action & " " & $xy
var fingersNow = [210'f32, 150, 260, 170]
windowRelays.fingers = proc (xy: var array[4, float32]): int =
  xy = fingersNow
  2
var away: seq[bool]
windowRelays.keysAway = proc (on: bool) = away.add on
sent.setLen 0
down(200, 150); run()
queue.add Event(kind: MouseMoveEvent, x: -100000, y: -100000)
queue.add Event(kind: MouseUpEvent, x: -100000, y: -100000, button: LeftButton)
queue.add Event(kind: GestureEvent, x: 235, y: 160, scale: 1, phase: gsBegin)
run()
fingersNow = [200'f32, 145, 280, 175]
queue.add Event(kind: GestureEvent, x: 240, y: 160, scale: 1.2, phase: gsChange)
run()
queue.add Event(kind: GestureEvent, x: 240, y: 160, scale: 1, phase: gsEnd)
run()
check sent == @["video:a 0 200,150", "video:a 1 200,145"] and
      sent2 == @["video:a 5 [210, 150, 260, 170]", "video:a 2 [200, 145, 280, 175]",
                 "video:a 6 [200, 145, 280, 175]"],
      "two fingers on it: its gesture, both fingers as they are (" & $sent & " " & $sent2 & ")"
check away.len == 0 and underHasKeys() == "", "a video's view takes no keys"
var typed = ""
view = proc () =
  fill(rect(0, 0, W, H), Color(r: 200, g: 30, b: 30, a: 255))
  underView("web:page", spot)
  if buttonAt("app", rect(20, 400, 80, 30), "App"): typed.add "pressed"
run(2)
click(rect(200, 150, 10, 10), dx = 0, dy = 0)
check underHasKeys() == "web:page" and away == @[true], "a press in a page laid under: the keyboard to it"
key(KeyEsc)
run()
check underHasKeys() == "" and away == @[true, false], "Back (Esc): the keyboard back to the app"
underFocus("web:page")
click(rect(20, 400, 80, 30))
check underHasKeys() == "" and typed == "pressed", "a press on the app's control: back to the app"
# ---- (0.99.52, Qaws') the system's side gives a view its touches itself ----------------------------------
var told: seq[tuple[zones, holes: seq[Rect]]]
var zonePressed = -1
windowRelays.passZones = proc (zones, holes: openArray[Rect]): bool {.nimcall.} =
  told.add (@zones, @holes)
  zones.len <= 8 and holes.len <= 64
windowRelays.passPressed = proc (): int {.nimcall.} =
  result = zonePressed
  zonePressed = -1
var pages = true
var many = false
view = proc () =
  fill(rect(0, 0, W, H), Color(r: 200, g: 30, b: 30, a: 255))
  if pages: underView("web:a", spot)
  if buttonAt("play", play, "Play"): inc pressed
  if many:
    for i in 0 ..< 80: discard buttonAt("many" & $i, rect(110 + (i mod 10) * 25, 105 + (i div 10) * 15, 20, 10), "x")
  dialog(dialogOn, "Over it", 200):
    label("A dialog")
run(3)
check told.len == 1 and told[0].zones == @[spot] and told[0].holes == @[play],
      "the page's place told once, the button on it left out (" & $told & ")"
sent.setLen 0
zonePressed = 0
run()
check underHasKeys() == "web:a" and sent.len == 0, "pressed there: the keyboard to the page, no touch handed on by the kit"
down(200, 150); run(); up(200, 150); run()
check sent.len == 0, "a touch that comes to the app all the same is not handed on twice (" & $sent & ")"
told.setLen 0
dialogOn = true
run(2)
check told.len == 1 and told[0].zones.len == 0, "a dialog over the app: no place (" & $told & ")"
dialogOn = false
run(2)
check told.len == 2 and told[1].zones == @[spot], "... and back as it closes (" & $told & ")"
many = true
run(2)
sent.setLen 0
click(rect(385, 285, 10, 10), dx = 0, dy = 0)
check sent.len >= 2 and sent[0] == "web:a 0 385,285", "more on it than the system's side takes: the kit hands them on as before (" & $sent & ")"
many = false
pages = false
told.setLen 0
run(2)
check told.len == 1 and told[0].zones.len == 0, "no page: no place"
told.setLen 0
run(3)
check told.len == 0, "... and nothing told at rest"
windowRelays.passZones = nil
windowRelays.passPressed = nil

echo "under: ", passed, " checks passed"
