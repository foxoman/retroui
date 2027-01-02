## A fake uirelays driver for headless tests: scripted input in, pixels
## kept in memory.

import retroui/uirelays/[coords, screen, input]
import retroui
from retroui/typeset import pageFontsNow
when not defined(wasm): import std/os

const W* = 640
const H* = 480

when defined(wasm): import std/envvars
let directGpu* = getEnv("RETRO_TEST_GPU_API") in ["vulkan", "metal", "d3d11", "d3d12", "webgpu"]
  ## (0.99.5) The test's GPU frames are drawn by a backend that needs no OpenGL (Vulkan's, Metal's,
  ## Direct3D's, WebGPU's): a test checks the GPU's frames then, not only where EGL is

when defined(wasm):
  # (0.99.6: a page's ?testgpu=webgpu -- WebGPU's frames off the screen, in a browser)
  import retroui/webgpu
  if getEnv("RETRO_TEST_GPU_API") == "webgpu":
    webGpuBackendOffscreen()
    setGpuApis([gaWebGpu])
    setGpuMode(gmCpu)

when not defined(wasm):
  import std/os
  import retroui/vulkan
  when defined(macosx) or defined(ios): import retroui/metal
  when defined(windows): import retroui/[d3d11, d3d12]
  # (RETRO_TEST_GPU_API=vulkan -- a test's GPU frames drawn by the Vulkan backend, off the screen
  # (0.99.5))
  case getEnv("RETRO_TEST_GPU_API")
  of "vulkan":
    vulkanBackendOffscreen(W, H)
    setGpuApis([gaVulkan])
  of "metal":
    when defined(macosx) or defined(ios):
      metalBackendOffscreen()
      setGpuApis([gaMetal])
  of "d3d11":
    when defined(windows):
      d3d11BackendOffscreen()
      setGpuApis([gaD3D11])
  of "d3d12":
    when defined(windows):
      d3d12BackendOffscreen()
      setGpuApis([gaD3D12])
  else: discard
  # (0.99.6: the CPU draws until a test asks for the GPU -- on Windows and macOS there is always a
  # graphics device, and a backend off the screen needs no window to start on)
  if directGpu: setGpuMode(gmCpu)

proc settle*() =
  ## (0.99.38) The kit's own thread that started with the app -- Vulkan's device made early -- done
  ## with: a test that counts allocations counts its own (Nim's counters are the process's: under
  ## the nightly's load that thread was still making the device as test_v09921 counted).
  when not defined(wasm): vulkanEarlyEnd()

var
  queue*: seq[Event]
  pixels* = newSeq[uint32](W * H)
  ticks* = 1000
  clip = ""
  view*: proc ()     ## the UI under test, run once per frame
  keepRunning* = false  ## (a fuzzer: the app ended by its own Exit goes on, `appQuits` counted)
  appQuits* = 0

proc fakeDriver*() =
  # (the same keys on every system: a Mac's Option + a letter picks the
  # underlined one here, as Alt does elsewhere)
  optionLetters = true
  cheapGlassAuto = false     # (frosted glass blurred however fast this machine is: 0.99.3)
  themeFade = 0              # (a scheme faded to is the one drawn at once)
  pageFontsNow()             # (in a page: each font there when its first letter is drawn, 0.99.49)
  when declared(globalMenuBar):
    globalMenuBar = false    # (the menu bar in the window, whatever the machine's desktop runs)
  windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer;
                                    iconLen: int) =
    l.width = W; l.height = H; l.scaleX = 1; l.scaleY = 1; l.uiScale = 100
  windowRelays.getWindowLayout = proc (): ScreenLayout =
    ScreenLayout(width: W, height: H, scaleX: 1, scaleY: 1, uiScale: 100)
  windowRelays.refresh = proc () = discard
  windowRelays.setWindowTitle = proc (t: string) = discard
  windowRelays.setCursor = proc (c: CursorKind) = discard
  drawRelays.blitRGBA = proc (p: ptr UncheckedArray[uint32]; w, h: int;
                              dst: Rect; f: RGBAFormat): bool =
    for y in 0 ..< h:
      for x in 0 ..< w: pixels[(dst.y + y) * W + dst.x + x] = p[y * w + x]
    true
  inputRelays.pollEvent = proc (e: var Event; fl: set[InputFlag]): bool =
    if queue.len == 0: return false
    e = queue[0]
    queue.delete(0)
    true
  inputRelays.waitEvent = proc (e: var Event; t: int;
                                fl: set[InputFlag]): bool =
    inputRelays.pollEvent(e, fl)
  # (0.99.31: read on the pool's threads too -- `background`'s asks -- so atomically)
  inputRelays.getTicks = proc (): int = atomicLoadN(addr ticks, ATOMIC_RELAXED)
  inputRelays.shutdown = proc () = discard
  clipboardRelays.getText = proc (): string = clip
  clipboardRelays.putText = proc (t: string) = clip = t
  # no system fonts: what the built-in fonts lack is measured as nothing
  fontRelays.openFont = proc (path: string; size: int; style: FontStyles;
                              metrics: var FontMetrics): Font = Font(0)
  fontRelays.closeFont = proc (f: Font) = discard
  fontRelays.getFontMetrics = proc (f: Font): FontMetrics = FontMetrics()
  fontRelays.measureText = proc (f: Font; text: string): TextExtent = TextExtent()
  fontRelays.drawText = proc (f: Font; x, y: int; text: string;
                              fg, bg: Color): TextExtent = TextExtent()
  fontRelays.drawMeasuredText = nil

proc down*(x, y: int; clicks = 1) =
  queue.add Event(kind: MouseMoveEvent, x: x, y: y)
  queue.add Event(kind: MouseDownEvent, x: x, y: y, button: LeftButton,
                  clicks: clicks)
proc up*(x, y: int) =
  queue.add Event(kind: MouseUpEvent, x: x, y: y, button: LeftButton)
proc move*(x, y: int) =
  queue.add Event(kind: MouseMoveEvent, x: x, y: y)
proc key*(k: KeyCode; mods: set[Modifier] = {}) =
  queue.add Event(kind: KeyDownEvent, key: k, mods: mods)
  queue.add Event(kind: KeyUpEvent, key: k, mods: mods)
proc typeText*(s: string) =
  ## Like a keyboard: a key press (without Ctrl) comes before each character.
  for c in s:
    queue.add Event(kind: KeyDownEvent, key: KeyNone)
    var e = Event(kind: TextInputEvent)
    e.text[0] = c
    queue.add e
proc closeWindow*() =
  ## The window's close box (or the phone's Back).
  queue.add Event(kind: WindowCloseEvent)
proc px*(x, y: int): uint32 = pixels[y * W + x] and 0xFFFFFF'u32

proc run*(n = 1) =
  ## Run frames until the scripted input is used up (at least `n`) -- what the kit took from the
  ## queue while a frame's work went on (`eventsWaiting`) too: keys typed while it was busy.
  var i = 0
  var tail = 1
  while i < n or queue.len > 0 or eventsWaiting() > 0 or tail > 0:
    if i >= n and queue.len == 0 and eventsWaiting() == 0: dec tail
    if not beginFrame():
      if keepRunning:
        # (a fuzzer's random clicks chose Exit and Quit: the app goes on, as a long smoke run
        # does -- what it is checked for is what it holds, not that it never quits)
        ui.running = true
        inc appQuits
        doAssert beginFrame()
      else:
        # (the app ended -- quitApp, its window closed, the phone's Back -- and takes no more
        # input: a test that still has some fails here, instead of running frames forever)
        doAssert queue.len == 0 and eventsWaiting() == 0, "the app ended with input still to come"
        # (no frame begun: nothing drawn -- as an app's own loop, `while beginFrame()`)
        inc i
        continue
    view()
    endFrame()
    inc i
    atomicStoreN(addr ticks, ticks + 16, ATOMIC_RELAXED)

proc click*(r: Rect; dx = 10; dy = -1; clicks = 1) =
  ## Press and release inside `r` (`dy` -1: the middle).
  let x = r.x + dx
  let y = r.y + (if dy < 0: r.h div 2 else: dy)
  down(x, y, clicks)
  run()
  up(x, y)
  run()
