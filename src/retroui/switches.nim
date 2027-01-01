## The kit's RETRO_* switches from the app's code (0.99.7): each one an environment variable a
## person sets to try something (BUILDING.md's table), each also a proc here, for an app that
## chooses it itself -- a settings page's "Draw with Vulkan", a test, a variant of the app.
##
## A switch is read when the part of the kit it is for starts: the driver, the look, the theme, the
## font and the controls as the window opens (set them before `startApp`); the GPU's as it starts
## (`setGpuMode(gmCpu)` then back makes it start again); the others as they say. Those with a proc
## of their own elsewhere (`setGpuMode`, `setGpuApis`, `setUiScale`, `setZoom`, `setTestMode`,
## `setSubpixelText`, `showFrameTimes`, `showPresses`, `showInspector`, `setAccessTree`,
## `startTrace`, `setSpellCheck`, `setSecretsFolder`, `setPhoneCaption`, `chooseClassicFrame`,
## `setUiFont`, `setKnobs`, `setMemoryParts`, `setWebShareProcess`, `setDialogPages`,
## `setVulkanVideo`, `setDmabufVideo`, `setD3dBuiltShaders`, `setFineScroll`) are named in `retroSwitches` beside
## theirs.
##
## .. code-block:: nim
##   import retroui, retroui/switches
##   setDriver("wayland")             # (as RETRO_DRIVER=wayland)
##   setVulkanMailbox()               # (as RETRO_VULKAN_MAILBOX=1)
##   app "Player", 800, 500: ...
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os

type
  SwitchInfo* = tuple[name, procName, readWhen: string]
    ## A switch: its variable, the proc that sets it, when the kit reads it.

const retroSwitches*: seq[SwitchInfo] = @[
  ("RETRO_DRIVER", "setDriver", "the window opens"),
  ("RETRO_WINDOW", "setWindowOnBareScreen", "the window opens"),
  ("RETRO_FRAME", "chooseClassicFrame", "at once"),
  ("RETRO_CAPTION", "setPhoneCaption", "at once"),
  ("RETRO_SIZE", "startApp", "the window opens"),
  ("RETRO_SCALE", "setUiScale", "at once"),
  ("RETRO_TEST", "setTestMode", "at once"),
  ("RETRO_ZOOM", "setZoom", "at once"),
  ("RETRO_TOUCH", "setTouchUi", "the window opens"),
  ("RETRO_CONTROLS", "setControlsFor", "the window opens"),
  ("RETRO_SCROLL", "setScrollAs", "at once"),
  ("RETRO_FINE_SCROLL", "setFineScroll", "at once"),
  ("RETRO_THEME", "setThemeAtStart", "the window opens"),
  ("RETRO_LOOK", "setLookAtStart", "the window opens"),
  ("RETRO_ACCENT", "setAccentAtStart", "the window opens"),
  ("RETRO_FOLD", "setFoldAtStart", "the window opens"),
  ("RETRO_KEYBOARD", "setKeyboardAtStart", "the window opens"),
  ("RETRO_FONT_LOOKUP", "setFontLookup", "the program starts"),
  ("RETRO_TEXT", "setSubpixelText", "at once"),
  ("RETRO_FONT", "setFontAtStart", "the window opens"),
  ("RETRO_LANG", "setPseudoText", "the window opens"),
  ("RETRO_GPU", "setGpuMode", "at once"),
  ("RETRO_GPU_API", "setGpuApis", "at once"),
  ("RETRO_GPU_KEEP", "setGpuKeep", "the GPU starts"),
  ("RETRO_GPU_FRAMES", "setGpuFrames", "the window opens"),
  ("RETRO_GPU_ASYNC", "setGpuAsync", "a composite is read back"),
  ("RETRO_GPU_COMPOSITE", "setGpuComposite", "Retro Atelier puts layers together"),
  ("RETRO_GPU_DEBUG", "setGpuDebug", "the GPU starts"),
  ("RETRO_GLES2", "setGles2Shaders", "the GPU starts"),
  ("RETRO_VULKAN", "setVulkanCompute", "numbers are first worked out on the GPU"),
  ("RETRO_VULKAN_STAGED", "setVulkanStaged", "numbers are first worked out on the GPU"),
  ("RETRO_VULKAN_MAILBOX", "setVulkanMailbox", "the GPU starts"),
  ("RETRO_VULKAN_ALL", "setVulkanAllDrivers", "Vulkan is first started"),
  ("RETRO_VULKAN_DIRECT", "setVulkanDirect", "the window's swapchain is made"),
  ("RETRO_VULKAN_VIDEO", "setVulkanVideo", "the GPU starts"),
  ("RETRO_ETC2", "setEtc2Textures", "the GPU starts"),
  ("RETRO_INSTANCING", "setInstancing", "the GPU starts"),
  ("RETRO_GPU_STRIPS", "setGpuStrips", "the GPU starts"),
  ("RETRO_GPU_COVER", "setGpuCoverCut", "the GPU starts"),
  ("RETRO_GPU_JOIN", "setGpuJoinBatches", "the GPU starts"),
  ("RETRO_GPU_PATHS", "setGpuPathCover", "the GPU starts"),
  ("RETRO_GL_PROGRAMS", "setGlPrograms", "the GPU starts"),
  ("RETRO_VULKAN_INCREMENTAL", "setVulkanIncremental", "Vulkan starts"),
  ("RETRO_VULKAN_PREROTATE", "setVulkanPreRotation", "the window's images are made"),
  ("RETRO_VULKAN_BLOCK_MB", "setVulkanBlocks", "Vulkan is first started"),
  ("RETRO_VULKAN_TIMING", "setVulkanTiming", "Vulkan is first started"),
  ("RETRO_VULKAN_EARLY_PIPES", "setVulkanEarlyPipes", "Vulkan is first started"),
  ("RETRO_GL_TIMING", "setGlTiming", "the GPU starts"),
  ("RETRO_GL_AHEAD", "setGlAhead", "the GPU starts"),
  ("RETRO_GPU_EARLY", "setGpuEarly", "the app starts"),
  ("RETRO_CPU_FIRST", "setCpuFirst", "the app starts"),
  ("RETRO_GPU_WATCH", "setGpuWatch", "the app starts"),
  ("RETRO_LOW_LATENCY", "setLowLatency", "the app and the GPU start"),
  ("RETRO_LEARN_LETTERS", "setLearnLetters", "the app starts"),
  ("RETRO_LATE_START", "setLateStart", "the app starts"),
  ("RETRO_GLASS_PACE", "setGlassPace", "the app starts"),
  ("RETRO_UNBUFFERED_TOUCH", "setUnbufferedTouch", "the app starts"),
  ("RETRO_PERF_HINTS", "setPerfHints", "the app starts"),
  ("RETRO_TEARING", "setTearing", "the GPU starts"),
  ("RETRO_FRONT_BUFFER", "setFrontBufferInk", "the GPU starts"),
  ("RETRO_TOUCH_PREDICT", "setTouchPrediction", "the app starts"),
  ("RETRO_FRAME_PACING", "setFramePacing", "the app starts"),
  ("RETRO_FRAME_TIMELINES", "setFrameTimelines", "the app starts"),
  ("RETRO_HANG_WATCH", "setHangWatch", "the app starts"),
  ("RETRO_MEMORY_PARTS", "setMemoryParts", "at once"),
  ("RETRO_DMABUF_VIDEO", "setDmabufVideo", "the first video opens"),
  ("RETRO_D3D_DEBUG", "setD3dDebug", "the GPU starts"),
  ("RETRO_D3D_WARP", "setD3dWarp", "the GPU starts"),
  ("RETRO_ANGLE", "setAngle", "the GPU starts"),
  ("RETRO_ANGLE_DIR", "setAngleDir", "the GPU starts"),
  ("RETRO_3D_GPU", "set3dOnGpu", "a 3D view is drawn"),
  ("RETRO_SURFACE", "setSharedSurface", "the window opens"),
  ("RETRO_SYSTEM_DARK", "setSystemDarkTaken", "at once"),
  ("RETRO_GAMEINPUT", "setGameInput", "a controller is first read"),
  ("RETRO_FPS", "showFrameTimes", "at once"),
  ("RETRO_PRESSES", "showPresses", "at once"),
  ("RETRO_INSPECT", "showInspector", "at once"),
  ("RETRO_ACCESS", "setAccessTree", "at once"),
  ("RETRO_STATS", "setFrameStats", "the window opens"),
  ("RETRO_TRACE", "startTrace", "at once"),
  ("RETRO_STRICT", "setStrictFrames", "the window opens"),
  ("RETRO_THREADS", "setWorkerThreads", "the workers start"),
  ("RETRO_WEB", "setSystemWebEngine", "a web view opens"),
  ("RETRO_WEB_SHARE", "setWebShareProcess", "the program starts"),
  ("RETRO_TERM", "setTerminalWay", "the window opens"),
  ("RETRO_TERM_SCALE", "setTerminalScale", "the window opens"),
  ("RETRO_TERM_EDITS", "setTerminalEdits", "the window opens"),
  ("RETRO_SPELL", "setSpellCheck", "at once"),
  ("RETRO_SECRETS_DIR", "setSecretsFolder", "at once"),
  ("RETRO_WAYLAND_DEBUG", "setWaylandDebug", "the window opens"),
  ("RETRO_DIALOGS", "setDialogPages", "the program starts (`setDialogPages` itself after)"),
  ("RETRO_KNOBS", "setKnobs", "the program starts (`setKnobs` itself after)"),
  ("RETRO_D3D_BUILT", "setD3dBuiltShaders", "the program starts (Windows; `retroui/d3dshaders`)"),
  ("RETRO_IDCHECK", "setIdCheck", "at once (a debug build)")]

proc setSwitch*(name, value: string) =
  ## A switch of `retroSwitches` set (as its variable: what the kit reads then); "" takes it away.
  ## A name that is not one raises ValueError.
  var known = false
  for s in retroSwitches:
    if s.name == name: known = true
  if not known: raise newException(ValueError, name & " is not one of the kit's switches (retroSwitches)")
  if value.len == 0: delEnv(name) else: putEnv(name, value)

proc switchValue*(name: string): string = getEnv(name)
  ## The switch's value now ("" not set).

template onOff(name: string; on: bool; offValue = "0"; onValue = "1") =
  setSwitch(name, if on: onValue else: offValue)

proc setDriver*(name: string) = setSwitch("RETRO_DRIVER", name)
  ## Linux and BSD: the driver -- "x11", "wayland", "kms", "fb", (0.99.34) "term" ("" the one there is).
proc setWindowOnBareScreen*(on = true) = onOff("RETRO_WINDOW", on, "")
  ## A screen with no window manager (Termux:X11): the app a window of its own size.
proc setTouchUi*(on = true) = onOff("RETRO_TOUCH", on, "")
  ## As on a touch screen (a desktop trying a phone's layout).
proc setControlsFor*(kind: string) = setSwitch("RETRO_CONTROLS", kind)
  ## The controls' sizes alone: "touch", "desktop", "auto".
proc setIdCheck*(how: string) = setSwitch("RETRO_IDCHECK", how)
  ## (0.99.42) A debug build's word on a widget bound to a copy made in the frame (`localIds`):
  ## "all" says each place, "0" none, "" the first five whole and then one line.
proc setScrollAs*(system: string) = setSwitch("RETRO_SCROLL", system)
  ## Scrolling as "ios", "android" or "desktop" do, from the start (now: `scrollFeel =
  ## platformScrollFeel(system)`).
proc setThemeAtStart*(theme: string) = setSwitch("RETRO_THEME", theme)
  ## The theme the app starts in ("Dark"; "light", "dark": the look's own).
proc setLookAtStart*(look: string) = setSwitch("RETRO_LOOK", look)
  ## The look the app starts in: "classic", "glass", "gloss", "harmony", "web".
proc setAccentAtStart*(hex: string) = setSwitch("RETRO_ACCENT", hex)
  ## (0.99.44) The Web look made from one color as the app starts ("e89b3c": `useWebAccent`).
proc setFoldAtStart*(spec: string) = setSwitch("RETRO_FOLD", spec)
  ## (0.99.44) A foldable's fold tried on any screen: "book:600", "book:600:20", "tabletop:400"
  ## (`simulateFold`).
proc setKeyboardAtStart*(height: int) = setSwitch("RETRO_KEYBOARD", $height)
  ## (0.99.61) An on-screen keyboard tried on any screen, that many logical pixels high, up while a text box has the
  ## focus (`simulateKeyboard`).
proc setFontLookup*(on = true) = onOff("RETRO_FONT_LOOKUP", on, "", "1")
  ## (0.99.44, Linux) The desktop's font looked up as the app starts, not taken from the kit's
  ## font cache as the last start found it.
proc setFontAtStart*(face: string) = setSwitch("RETRO_FONT", face)
  ## The font the app starts in: "system", "sans", "serif", "mono".
proc setPseudoText*(on = true) = onOff("RETRO_LANG", on, "", "pseudo")
  ## Every text stretched a third and marked: layouts too tight for longer languages show.
proc setGpuKeep*(on: bool) = onOff("RETRO_GPU_KEEP", on, "0", "")
  ## The GPU keeps the frame between frames (on: the default; off to compare).
proc setGpuFrames*(api: string) = setSwitch("RETRO_GPU_FRAMES", api)
  ## The CPU's frame shown through a GPU's API: "1", "vulkan", "d3d11", "metal" ("" not).
proc setGpuAsync*(on: bool) = onOff("RETRO_GPU_ASYNC", on, "0", "")
  ## The GPU's composite read back through pixel buffers and fences (on: the default).
proc setGpuComposite*(on: bool) = onOff("RETRO_GPU_COMPOSITE", on, "0", "")
  ## Retro Atelier's layers put together on the GPU (on: the default).
proc setGpuDebug*(on = true) = onOff("RETRO_GPU_DEBUG", on, "")
  ## What the GPU renderer does, written on the standard error.
proc setGles2Shaders*(on = true) = onOff("RETRO_GLES2", on, "")
  ## An OpenGL ES 3 context's shaders compiled as GLSL ES 1.00, as before 0.99.1.
proc setVulkanCompute*(on: bool) = onOff("RETRO_VULKAN", on, "0", "")
  ## Numbers on the GPU (`retroui/gpucompute`) with Vulkan (on: the default).
proc setVulkanStaged*(on = true) = onOff("RETRO_VULKAN_STAGED", on, "")
  ## Vulkan's numbers sent through a staging buffer on any device.
proc setVulkanMailbox*(on = true) = onOff("RETRO_VULKAN_MAILBOX", on, "")
  ## Vulkan's swapchains show the newest frame at the next refresh, none waited for.
proc setVulkanAllDrivers*(on = true) = onOff("RETRO_VULKAN_ALL", on, "")
  ## (0.99.21, Linux) Vulkan's loader loads every driver installed, not only those of the
  ## machine's graphics cards.
proc setInstancing*(on: bool) = onOff("RETRO_INSTANCING", on, "0", "")
  ## (0.99.23) The rectangles sent to the GPU as records of 64 bytes, drawn as instances, where it
  ## can (OpenGL ES 3, OpenGL 3.3, Vulkan; on: the default) -- off, four corners of 40 bytes each.
proc setGpuStrips*(on: bool) = onOff("RETRO_GPU_STRIPS", on, "0", "")
  ## (0.99.24) A shape that changes every frame -- one the GPU has not drawn before: a Lottie's
  ## path, a chart's area -- drawn by rows of four, only its edges' coverage sent, the rest plain
  ## rectangles (on: the default); off, its whole mask, as before. The same pixels either way.
proc setGpuCoverCut*(on: bool) = onOff("RETRO_GPU_COVER", on, "0", "")
  ## (0.99.36) What a later opaque fill covers not drawn by the GPU, a fill partly under one drawn
  ## only where it shows, a big rounded shape's middle a plain fill (on: the default); off, all of
  ## it drawn, as before. The same pixels either way.
proc setGpuJoinBatches*(on: bool) = onOff("RETRO_GPU_JOIN", on, "0", "")
  ## (0.99.36) A batch of the GPU's drawn with an earlier one of its kind when nothing between them
  ## touches its pixels (on: the default); off, each where it came. The same pixels either way.
proc setGpuPathCover*(on: bool) = onOff("RETRO_GPU_PATHS", on, "0", "")
  ## (0.99.36) A shape the GPU has not drawn before covered by its shader from its edges, no mask
  ## made on the CPU (on: the default); off, its mask made on the CPU, as before. The same pixels,
  ## to a level. (0.99.37: `setGpuPaths` before, `gpuPathCover`'s name now.)
proc setGlPrograms*(on: bool) = onOff("RETRO_GL_PROGRAMS", on, "0", "")
  ## (0.99.24) OpenGL's programs kept on the disk as the driver's binaries (the app's cache
  ## folder), given back at the next start, nothing compiled (on: the default; the driver checks
  ## them, one refused is linked again).
proc setVulkanIncremental*(on: bool) = onOff("RETRO_VULKAN_INCREMENTAL", on, "0", "")
  ## (0.99.24) What changed told to the system with each frame Vulkan shows
  ## (VK_KHR_incremental_present, where the device has it: on, the default) -- it composes only that. (0.99.59: never on
  ## Android, whose Vulkan passes the places on upside down.)
proc setVulkanPreRotation*(on: bool) = onOff("RETRO_VULKAN_PREROTATE", on, "0", "")
  ## (0.99.25) Vulkan's frames drawn turned on the window's images where the screen is held other
  ## than its own way -- Android's pre-rotation (on: the default) --, so the system turns no frame;
  ## off, the images upright and the system turns each (`vulkanTurn` says which).
proc setVulkanBlocks*(mb: int) = setSwitch("RETRO_VULKAN_BLOCK_MB", (if mb <= 0: "" else: $mb))
  ## (0.99.26) Vulkan's images and buffers made in blocks of `mb` MB of the device's memory, a
  ## piece of one each -- for a driver that limits how many allocations there are; 0 (the
  ## default), each an allocation of its own. Read as Vulkan starts.
proc setVulkanTiming*(on: bool) = onOff("RETRO_VULKAN_TIMING", on, "0", "")
  ## (0.99.26) Each frame Vulkan shows numbered, so the system says when it was on the glass
  ## (VK_GOOGLE_display_timing, where the device has it: on, the default) -- the frame report's
  ## "input to the glass".
proc setVulkanEarlyPipes*(on: bool) = onOff("RETRO_VULKAN_EARLY_PIPES", on, "0", "")
  ## (0.99.35) Vulkan's render pass and first pipelines made with the device, while the window is
  ## made (on, the default; `vulkanEarlyPipesMs()` how long); off, with the first frame.
proc setGlTiming*(on: bool) = onOff("RETRO_GL_TIMING", on, "0", "")
  ## (0.99.26, Android) The same for OpenGL's frames (EGL_ANDROID_get_frame_timestamps: on).
proc setGpuEarly*(on: bool) = onOff("RETRO_GPU_EARLY", on, "0", "")
  ## (0.99.26) The GPU's device (Vulkan's) made on a thread of its own while the app starts (on,
  ## the default); off, when the first frame is shown, as before.
proc setCpuFirst*(on: bool) = onOff("RETRO_CPU_FIRST", on, "0", "")
  ## (0.99.27, Linux's X11) The app's first frame drawn by the processor and shown at once, the GPU
  ## started for the second (on, the default): on Xvfb 77 -> 49 ms to the first frame with OpenGL,
  ## 97 -> 66 with Vulkan. Off, the GPU started before the first frame is shown, as before.
proc setGpuWatch*(on: bool) = onOff("RETRO_GPU_WATCH", on, "0", "")
  ## (0.99.60, Linux and the BSDs) In the automatic mode a graphics card whose moving frames come late for a second and
  ## a half is tried against the processor, and the faster one stays (`gpuPaceWatch`: on, the default). Off, the card
  ## stays whatever it takes.
proc setLowLatency*(on: bool) = onOff("RETRO_LOW_LATENCY", on, "", "1")
  ## (0.99.28) The lowest lag the system allows without tearing (off, the default): on Android a
  ## finger's frames begun just before the refresh (`setLateStart`); one frame queued for the screen
  ## at most -- Vulkan's FIFO_LATEST_READY where the device has it, Direct3D 12's and (0.99.29) 11's
  ## waitable swapchain of one, two Metal drawables; (0.99.45) elsewhere paced by the glass's times,
  ## `setGlassPace` --; X11's compositor asked to step aside. Set before the app starts. (0.99.47)
  ## The late start and the glass's pace each prove themselves: tried and measured by when frames
  ## are on the glass, kept where a finger's are sooner, given up where not -- the report's "frames
  ## begun late" and "frames paced by the glass" say which, and the times both ways. (0.99.49) Off
  ## until then: safe to ask for in every app.
proc setLateStart*(on: bool) = onOff("RETRO_LATE_START", on, "0", "1")
  ## (0.99.28, Android) While a finger is on the screen, frames begun just before the next refresh,
  ## their lead what the app's frames take lately and a margin that grows as they miss: their input
  ## the newest. On with `setLowLatency` too; off here even then (each part alone:
  ## `setLateStart(true)` without the other; from a menu, `lateStartNow`). (0.99.49) The
  ## first finger's as usual, the next one's late, 24 inputs each way timed to the glass, then on or
  ## off -- a verdict for each rate the screen has. Asked for by this name it is used where the system
  ## does not tell the glass's times, too.
proc setGlassPace*(on: bool) = onOff("RETRO_GLASS_PACE", on, "0", "1")
  ## (0.99.45) Where the system says when each frame was on the glass and the window's images queue
  ## (no FIFO_LATEST_READY): a frame held a refresh when more than one waits, so one waits at most --
  ## a finger's frames a refresh nearer. On with `setLowLatency` too; off here even then (from a
  ## menu: `glassPaceNow`). (0.99.47) No more once the frames after a hold come no sooner than those
  ## before it, or the queue is back within two seconds three times in a row.
proc setUnbufferedTouch*(on: bool) = onOff("RETRO_UNBUFFERED_TOUCH", on, "0", "")
  ## (0.99.28, Android 11 on) Each touch handed over as it comes (on, the default), not held to the
  ## next refresh and resampled.
proc setPerfHints*(on: bool) = onOff("RETRO_PERF_HINTS", on, "0", "")
  ## (0.99.28, Android) The app's thread at the display's priority and each frame's time told to the
  ## system (performance hints, Android 13 on: the clock raised before a frame is late; on, the
  ## default).
proc setTearing*(on: bool) = onOff("RETRO_TEARING", on, "", "1")
  ## (0.99.28) A game's: frames shown at once, tearing where they meet the refresh (off, the
  ## default) -- Vulkan's IMMEDIATE, OpenGL's swap interval 0, Wayland's tearing control, 0.99.29
  ## Direct3D 11's and 12's (DXGI's ALLOW_TEARING, where the system lets a window).
proc setFrontBufferInk*(on: bool) = onOff("RETRO_FRONT_BUFFER", on, "", "1")
  ## (0.99.28, Android) The window's surface made so it may be drawn straight on the screen's buffer
  ## (`frontBufferInk`, a drawing page's) -- OpenGL ES's mutable surface, 0.99.29 Vulkan's shared
  ## presentable image: set before the app starts.
proc setFramePacing*(on: bool) = onOff("RETRO_FRAME_PACING", on, "0", "")
  ## (0.99.26, Android) While something moves, frames paced to the display's beat: a move between
  ## two beats waits for the next, a finger's moves of the beat a moment waited for (on, the
  ## default); off, a frame for each move as it comes, as before.
proc setFrameTimelines*(on: bool) = onOff("RETRO_FRAME_TIMELINES", on, "0", "")
  ## (0.99.29, Android 13 on) The system's frame timelines read with each vsync -- each frame's
  ## deadline and when it will be on the glass --: the late start begins a frame its lead before
  ## that deadline, a finger's lead reaches to that time (on, the default); off, the next refresh
  ## and the frames' own times, as 0.99.28.
proc setHangWatch*(on: bool) = onOff("RETRO_HANG_WATCH", on, "0", "")
  ## (0.99.29, Android) A frame's work that goes on three seconds without the app's loop taking its
  ## events -- Android says "not responding" at five --: where the app's thread was, written into the
  ## fault log the next start shows (on, the default).
proc setEtc2Textures*(on: bool) = onOff("RETRO_ETC2", on, "0", "")
  ## (0.99.22) ETC2 pictures (`retroui/etc2`) kept on the GPU as their blocks where it reads them
  ## (on: the default); off, sent as their pixels decoded.
proc setVulkanDirect*(on: bool) = onOff("RETRO_VULKAN_DIRECT", on, "0", "")
  ## (0.99.12) Vulkan draws a window's frame straight into its images (on: the default); off,
  ## into an image of its own put on the window.
proc setD3dDebug*(on = true) = onOff("RETRO_D3D_DEBUG", on, "")
  ## Direct3D 12 and 11 with their debug layer (Windows' Graphics Tools), its words on stderr.
proc setD3dWarp*(on = true) = onOff("RETRO_D3D_WARP", on, "")
  ## Direct3D drawn by WARP, Windows' own on the processor.
proc setAngle*(on: bool) = onOff("RETRO_ANGLE", on, "0", "")
  ## Windows, macOS: ANGLE beside the app used (on: the default).
proc setAngleDir*(dir: string) = setSwitch("RETRO_ANGLE_DIR", dir)
  ## Where ANGLE's libEGL and libGLESv2 are, before the app's own folder.
proc set3dOnGpu*(on: bool) = onOff("RETRO_3D_GPU", on, "0", "")
  ## The 3D view drawn with the GPU (on: the default).
proc setSharedSurface*(on: bool) = onOff("RETRO_SURFACE", on, "0", "")
  ## Memory shared with the screen (MIT-SHM, the DIB section; on: the default).
proc setSystemDarkTaken*(dark: bool) = onOff("RETRO_SYSTEM_DARK", dark, "0", "1")
  ## The system taken to be dark (or light) on any system (`systemDarkMode`).
proc setGameInput*(on = true) = onOff("RETRO_GAMEINPUT", on, "")
  ## Windows: a controller XInput does not see read through GameInput.
proc setFrameStats*(on = true) = onOff("RETRO_STATS", on, "")
  ## The frames' times and counts on stderr every 2 seconds.
proc setStrictFrames*(on = true) = onOff("RETRO_STRICT", on, "")
  ## Each frame over 8 ms, each file read or download started in a frame, said on stderr.
proc setWorkerThreads*(n: int) = setSwitch("RETRO_THREADS", if n > 0: $n else: "")
  ## The worker threads (0: one a processor, at most 16).
proc setSystemWebEngine*(on = true) = onOff("RETRO_WEB", on, "", "system")
  ## Every `webView` in the system's browser engine.
proc setGlAhead*(on: bool) = onOff("RETRO_GL_AHEAD", on, "0", "")
  ## (0.99.34) OpenGL's effect programs begun as the GPU starts, where the driver compiles in
  ## parallel (on, the default); off, each as it is first drawn.
proc setTerminalWay*(way: string) = setSwitch("RETRO_TERM", way)
  ## (0.99.34) The terminal driver's (`setDriver("term")`): "kitty" -- pictures --, "cells" --
  ## half-block cells --, "" the terminal says which.
proc setTerminalScale*(px: int) = setSwitch("RETRO_TERM_SCALE", if px > 0: $px else: "")
  ## (0.99.34) The terminal driver's cells: the app's pixels a cell's width (1-16; 0: 4).
proc setTerminalEdits*(on: bool) = onOff("RETRO_TERM_EDITS", on, "0", "")
  ## (0.99.35) Under kitty, only the part of a frame that changed sent, an edit of the frame shown
  ## (on, the default); off, each frame whole.
proc setWaylandDebug*(level: int) = setSwitch("RETRO_WAYLAND_DEBUG", if level > 0: $level else: "")
  ## What the Wayland driver finds (1), and every event (2).
