## EGL, loaded at run time (libEGL.so.1): an OpenGL ES 2 context on an X11
## window, or off screen (a pbuffer, for tests). Nothing is linked: a
## machine without EGL simply has no GPU drawing. `openAngle` (0.99.2): ANGLE's
## EGL, from the files an app names, on a window of any system (an HWND, a
## Core Animation layer, an X11 window), drawn by Direct3D 11, Metal...

import std/dynlib
import target
from std/os import getEnv

proc swapEvery*(): int32 =
  ## (0.99.28) Frames shown in step with the screen's refresh (1), or at once, tearing where they
  ## meet the refresh -- RETRO_TEARING=1, `setTearing`: a game's lowest lag (0).
  if getEnv("RETRO_TEARING") == "1": 0 else: 1

type
  EGLDisplay* = pointer
  EGLConfig* = pointer
  EGLContext* = pointer
  EGLSurface* = pointer
  EGLint* = int32
  EGLBoolean* = uint32

const
  EGL_NONE = 0x3038'i32
  EGL_SURFACE_TYPE = 0x3033'i32
  EGL_WINDOW_BIT = 0x0004'i32
  EGL_PBUFFER_BIT = 0x0001'i32
  EGL_RENDERABLE_TYPE = 0x3040'i32
  EGL_OPENGL_ES2_BIT = 0x0004'i32
  EGL_OPENGL_ES3_BIT = 0x0040'i32
  EGL_RED_SIZE = 0x3024'i32
  EGL_GREEN_SIZE = 0x3023'i32
  EGL_BLUE_SIZE = 0x3022'i32
  EGL_ALPHA_SIZE = 0x3021'i32
  EGL_CONTEXT_CLIENT_VERSION = 0x3098'i32
  EGL_OPENGL_ES_API = 0x30A0'u32
  EGL_WIDTH = 0x3057'i32
  EGL_HEIGHT = 0x3056'i32
  EGL_NATIVE_VISUAL_ID = 0x302E'i32
  EGL_PLATFORM_X11_KHR = 0x31D5'u32
  EGL_PLATFORM_SURFACELESS_MESA = 0x31DD'u32
  EGL_EXTENSIONS = 0x3055'i32
  EGL_BUFFER_AGE_EXT = 0x313D'i32
  EGL_PLATFORM_ANGLE_ANGLE = 0x3202'u32
  EGL_PLATFORM_ANGLE_TYPE_ANGLE = 0x3203'i32
  EGL_PLATFORM_ANGLE_TYPE_DEFAULT_ANGLE* = 0x3206'i32  ## `openAngle`: ANGLE's choice
  EGL_PLATFORM_ANGLE_TYPE_D3D11_ANGLE* = 0x3208'i32    ## `openAngle`: Direct3D 11 (Windows)
  EGL_PLATFORM_ANGLE_TYPE_METAL_ANGLE* = 0x3489'i32    ## `openAngle`: Metal (macOS)
  EGL_SUCCESS* = 0x3000'i32       ## `eglGetError`: no error
  EGL_CONTEXT_LOST* = 0x300E'i32  ## `eglGetError`: the context is gone (power event); make it again

type
  Egl* = object
    ## A context and its surface (`ok`), and the calls.
    ok*: bool              ## the context is made and current
    shared*: bool          ## the display is others' too (another context of this program may
                           ## be on it): `close` and a failed open never end it
    lib: LibHandle
    dpy*: EGLDisplay       ## the EGL display
    cfg*: EGLConfig        ## the configuration chosen
    ctx*: EGLContext       ## the OpenGL ES 2 context
    surf*: EGLSurface      ## the window's (or the pbuffer's) surface
    getProcAddress: proc (name: cstring): pointer {.cdecl, gcsafe.}
    getDisplay: proc (native: pointer): EGLDisplay {.cdecl, gcsafe.}
    getPlatformDisplay: proc (platform: uint32; native: pointer;
                              attrs: ptr EGLint): EGLDisplay {.cdecl, gcsafe.}
    initialize: proc (d: EGLDisplay; major, minor: ptr EGLint): EGLBoolean {.cdecl, gcsafe.}
    terminate: proc (d: EGLDisplay): EGLBoolean {.cdecl, gcsafe.}
    bindAPI: proc (api: uint32): EGLBoolean {.cdecl, gcsafe.}
    chooseConfig: proc (d: EGLDisplay; attrs: ptr EGLint; cfgs: ptr EGLConfig; size: EGLint;
                        n: ptr EGLint): EGLBoolean {.cdecl, gcsafe.}
    getConfigAttrib: proc (d: EGLDisplay; c: EGLConfig; attr: EGLint;
                           v: ptr EGLint): EGLBoolean {.cdecl, gcsafe.}
    createContext: proc (d: EGLDisplay; c: EGLConfig; share: EGLContext;
                         attrs: ptr EGLint): EGLContext {.cdecl, gcsafe.}
    destroyContext: proc (d: EGLDisplay; c: EGLContext): EGLBoolean {.cdecl, gcsafe.}
    createWindowSurface: proc (d: EGLDisplay; c: EGLConfig; win: pointer;
                               attrs: ptr EGLint): EGLSurface {.cdecl, gcsafe.}
    createPbufferSurface: proc (d: EGLDisplay; c: EGLConfig;
                                attrs: ptr EGLint): EGLSurface {.cdecl, gcsafe.}
    destroySurface: proc (d: EGLDisplay; s: EGLSurface): EGLBoolean {.cdecl, gcsafe.}
    makeCurrent: proc (d: EGLDisplay; draw, read: EGLSurface;
                       c: EGLContext): EGLBoolean {.cdecl, gcsafe.}
    swapBuffers: proc (d: EGLDisplay; s: EGLSurface): EGLBoolean {.cdecl, gcsafe.}
    swapInterval: proc (d: EGLDisplay; n: EGLint): EGLBoolean {.cdecl, gcsafe.}
    getError: proc (): EGLint {.cdecl, gcsafe.}
    querySurface: proc (d: EGLDisplay; s: EGLSurface; attr: EGLint;
                        v: ptr EGLint): EGLBoolean {.cdecl, gcsafe.}
    queryString: proc (d: EGLDisplay; name: EGLint): cstring {.cdecl, gcsafe.}
    swapWithDamage: proc (d: EGLDisplay; s: EGLSurface; rects: ptr EGLint;
                          n: EGLint): EGLBoolean {.cdecl, gcsafe.}
      ## eglSwapBuffersWithDamageKHR (or EXT): nil without the extension
    hasAge: bool           ## EGL_EXT_buffer_age: the back buffer's age can be asked
    gles: LibHandle        ## (`openAngle`: its libGLESv2, where the GL functions are)

var glesLib: LibHandle

var current*: Egl
  ## The context the GPU renderer draws with (one window).

proc loadEgl(e: var Egl; files: openArray[string] = []): bool =
  ## (`files`: where the library may be, the first found taken; else the system's)
  if files.len > 0:
    for f in files:
      e.lib = loadLib(f)
      if e.lib != nil: break
  else:
    e.lib = loadLib("libEGL.so.1")
    # (in Termux "libEGL.so" is Android's own, which knows no X11 windows: a
    # Mesa one, "libEGL.so.1", or none)
    if e.lib == nil and not androidShell: e.lib = loadLib("libEGL.so")
  if e.lib == nil: return false
  template sym(field: untyped; name: string) =
    e.field = cast[typeof(e.field)](symAddr(e.lib, name))
    if e.field == nil: return false
  sym(getProcAddress, "eglGetProcAddress")
  sym(getDisplay, "eglGetDisplay")
  sym(initialize, "eglInitialize")
  sym(terminate, "eglTerminate")
  sym(bindAPI, "eglBindAPI")
  sym(chooseConfig, "eglChooseConfig")
  sym(getConfigAttrib, "eglGetConfigAttrib")
  sym(createContext, "eglCreateContext")
  sym(destroyContext, "eglDestroyContext")
  sym(createWindowSurface, "eglCreateWindowSurface")
  sym(createPbufferSurface, "eglCreatePbufferSurface")
  sym(destroySurface, "eglDestroySurface")
  sym(makeCurrent, "eglMakeCurrent")
  sym(swapBuffers, "eglSwapBuffers")
  sym(swapInterval, "eglSwapInterval")
  sym(getError, "eglGetError")
  sym(querySurface, "eglQuerySurface")
  sym(queryString, "eglQueryString")
  e.getPlatformDisplay = cast[typeof(e.getPlatformDisplay)](
    e.getProcAddress("eglGetPlatformDisplayEXT"))
  true

proc hasExtension(e: Egl; name: string): bool =
  ## The display has extension `name` (a whole word of its list).
  let list = e.queryString(e.dpy, EGL_EXTENSIONS)
  if list == nil: return false
  let s = $list
  var i = 0
  while i < s.len:
    var j = i
    while j < s.len and s[j] != ' ': inc j
    if j - i == name.len and s[i ..< j] == name: return true
    i = j + 1
  false

proc findDamageCalls(e: var Egl) =
  ## (a window's surface: what the display can tell of its back buffer and
  ## take of the parts that changed)
  e.hasAge = e.hasExtension("EGL_EXT_buffer_age")
  e.swapWithDamage = nil
  for (ext, fn) in [("EGL_KHR_swap_buffers_with_damage", "eglSwapBuffersWithDamageKHR"),
                    ("EGL_EXT_swap_buffers_with_damage", "eglSwapBuffersWithDamageEXT")]:
    if e.swapWithDamage == nil and e.hasExtension(ext):
      e.swapWithDamage = cast[typeof(e.swapWithDamage)](e.getProcAddress(cstring(fn)))

proc close*(e: var Egl) =
  ## The context and its surface let go of.
  if e.dpy != nil:
    if e.makeCurrent != nil: discard e.makeCurrent(e.dpy, nil, nil, nil)
    if e.surf != nil: discard e.destroySurface(e.dpy, e.surf)
    if e.ctx != nil: discard e.destroyContext(e.dpy, e.ctx)
    if not e.shared: discard e.terminate(e.dpy)
  e.surf = nil
  e.ctx = nil
  e.dpy = nil
  e.ok = false

proc pickConfig(e: var Egl; surfaceBit: EGLint; visual: int; version = 2; alpha = false): bool =
  var attrs = [EGL_SURFACE_TYPE, surfaceBit, EGL_RENDERABLE_TYPE,
               (if version >= 3: EGL_OPENGL_ES3_BIT else: EGL_OPENGL_ES2_BIT),
               EGL_RED_SIZE, 8'i32, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8,
               (if alpha: EGL_ALPHA_SIZE else: EGL_NONE), 8, EGL_NONE]
  var cfgs: array[64, EGLConfig]
  var n: EGLint
  if e.chooseConfig(e.dpy, addr attrs[0], addr cfgs[0], 64, addr n) == 0 or n <= 0: return false
  e.cfg = cfgs[0]
  if visual != 0:
    # The one whose pixels are the window's own.
    for i in 0 ..< n:
      var v: EGLint
      if e.getConfigAttrib(e.dpy, cfgs[i], EGL_NATIVE_VISUAL_ID, addr v) != 0 and int(v) == visual:
        e.cfg = cfgs[i]
        return true
  true

proc makeContext(e: var Egl; version = 2): bool =
  discard e.bindAPI(EGL_OPENGL_ES_API)
  var ca = [EGL_CONTEXT_CLIENT_VERSION, EGLint(version), EGL_NONE]
  e.ctx = e.createContext(e.dpy, e.cfg, nil, addr ca[0])
  e.ctx != nil

proc openOnWindow*(e: var Egl; xDisplay: pointer; xWindow: uint; visual: int): bool =
  ## A context drawing on X11 window `xWindow` (of `visual`, its id).
  if not loadEgl(e): return false
  if e.getPlatformDisplay != nil:
    e.dpy = e.getPlatformDisplay(EGL_PLATFORM_X11_KHR, xDisplay, nil)
  if e.dpy == nil: e.dpy = e.getDisplay(xDisplay)
  if e.dpy == nil: return false
  var ma, mi: EGLint
  if e.initialize(e.dpy, addr ma, addr mi) == 0:
    e.dpy = nil
    return false
  if not e.pickConfig(EGL_WINDOW_BIT, visual) or not e.makeContext():
    e.close()
    return false
  e.surf = e.createWindowSurface(e.dpy, e.cfg, cast[pointer](xWindow), nil)
  if e.surf == nil or e.makeCurrent(e.dpy, e.surf, e.surf, e.ctx) == 0:
    e.close()
    return false
  discard e.swapInterval(e.dpy, swapEvery())
  e.findDamageCalls()
  e.ok = true
  true

proc openOffscreen*(e: var Egl; w, h: int; version = 2; alpha = false): bool =
  ## A context drawing into an off-screen surface `w` x `h` (no window, no
  ## display: Mesa's surfaceless platform when there is one), of OpenGL ES
  ## `version` (2, or 3: false where the driver has none). `alpha` (0.99.3):
  ## its pixels keep an alpha (a see-through frame's, for tests).
  if not loadEgl(e): return false
  if e.getPlatformDisplay != nil:
    e.dpy = e.getPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA, nil, nil)
  if e.dpy == nil: e.dpy = e.getDisplay(nil)
  if e.dpy == nil: return false
  var ma, mi: EGLint
  if e.initialize(e.dpy, addr ma, addr mi) == 0:
    e.dpy = nil
    return false
  if not e.pickConfig(EGL_PBUFFER_BIT, 0, version, alpha) or not e.makeContext(version):
    e.close()
    return false
  var sa = [EGL_WIDTH, EGLint(w), EGL_HEIGHT, EGLint(h), EGL_NONE]
  e.surf = e.createPbufferSurface(e.dpy, e.cfg, addr sa[0])
  if e.surf == nil or e.makeCurrent(e.dpy, e.surf, e.surf, e.ctx) == 0:
    e.close()
    return false
  e.ok = true
  true

proc openAngle*(e: var Egl; eglFiles, glesFiles: openArray[string]; backend: EGLint;
                nativeDisplay, window: pointer): bool =
  ## ANGLE's EGL -- its libEGL the first of `eglFiles` there, its libGLESv2 of `glesFiles` --
  ## drawing on `window` (an HWND; a CALayer; an X11 window, `nativeDisplay` its Display) by
  ## `backend` (`EGL_PLATFORM_ANGLE_TYPE_D3D11_ANGLE`...): an OpenGL ES 3 context, else 2.
  if not loadEgl(e, eglFiles): return false
  for f in glesFiles:
    e.gles = loadLib(f)
    if e.gles != nil: break
  if e.getPlatformDisplay != nil:
    var attrs = [EGL_PLATFORM_ANGLE_TYPE_ANGLE, backend, EGL_NONE]
    e.dpy = e.getPlatformDisplay(EGL_PLATFORM_ANGLE_ANGLE, nativeDisplay, addr attrs[0])
  # (an EGL that is not ANGLE's: its own display -- RETRO_ANGLE_DIR pointed at another, to try)
  if e.dpy == nil: e.dpy = e.getDisplay(nativeDisplay)
  if e.dpy == nil: return false
  var ma, mi: EGLint
  if e.initialize(e.dpy, addr ma, addr mi) == 0:
    e.dpy = nil
    return false
  if not ((e.pickConfig(EGL_WINDOW_BIT, 0, 3) and e.makeContext(3)) or
          (e.pickConfig(EGL_WINDOW_BIT, 0, 2) and e.makeContext(2))):
    e.close()
    return false
  e.surf = e.createWindowSurface(e.dpy, e.cfg, window, nil)
  if e.surf == nil or e.makeCurrent(e.dpy, e.surf, e.surf, e.ctx) == 0:
    e.close()
    return false
  discard e.swapInterval(e.dpy, swapEvery())
  e.findDamageCalls()
  e.ok = true
  true

proc surfaceHeight*(e: Egl): int =
  ## The surface's height in pixels (0 when it cannot be asked).
  if not e.ok: return 0
  var v: EGLint
  if e.querySurface(e.dpy, e.surf, EGL_HEIGHT, addr v) == 0: return 0
  int(v)

var currentLib: LibHandle

proc contextCurrentHere*(): bool =
  ## This thread has an EGL context current already (a window drawn with it): making another
  ## current here would take it away.
  if currentLib == nil:
    currentLib = loadLib("libEGL.so.1")
    if currentLib == nil and not androidShell: currentLib = loadLib("libEGL.so")
    if currentLib == nil: return false
  let f = cast[proc (): EGLContext {.cdecl, gcsafe.}](symAddr(currentLib, "eglGetCurrentContext"))
  f != nil and f() != nil

proc makeCurrentHere*(e: Egl): bool =
  ## (0.99.3) Its context made this thread's current again -- after a toolkit drawing its window
  ## with a context of its own (GTK 4) made that one current.
  e.ok and e.makeCurrent(e.dpy, e.surf, e.surf, e.ctx) != 0

proc glProc*(e: Egl; name: cstring): pointer =
  ## A GL function: from EGL, else from the GL ES library itself.
  result = e.getProcAddress(name)
  if result == nil and e.gles != nil: result = symAddr(e.gles, name)
  if result == nil:
    if glesLib == nil:
      glesLib = loadLib("libGLESv2.so.2")
      if glesLib == nil and not androidShell: glesLib = loadLib("libGLESv2.so")
    if glesLib != nil: result = symAddr(glesLib, name)

proc swap*(e: Egl): bool =
  ## The frame drawn shown.
  e.ok and e.swapBuffers(e.dpy, e.surf) != 0

proc bufferAge*(e: Egl): int =
  ## How many frames old the back buffer's pixels are (EGL_EXT_buffer_age):
  ## 1 the frame shown last, 2 the one before; 0 when not known (or new).
  if not e.ok or not e.hasAge: return 0
  var v: EGLint
  if e.querySurface(e.dpy, e.surf, EGL_BUFFER_AGE_EXT, addr v) == 0: return 0
  int(v)

proc swapDamaged*(e: Egl; rects: openArray[tuple[x, y, w, h: int]]; height: int): bool =
  ## The frame drawn shown, where only `rects` (top-left origin, pixels of a
  ## surface `height` high) changed since the last: the system copies only
  ## them, where it can (else all of it, as `swap`).
  if not e.ok: return false
  if e.swapWithDamage == nil or rects.len == 0 or rects.len > 64:
    return e.swapBuffers(e.dpy, e.surf) != 0
  var r: array[256, EGLint]
  for i, d in rects:
    r[4 * i] = EGLint(d.x)
    r[4 * i + 1] = EGLint(height - d.y - d.h)       # (EGL's rows count from the bottom)
    r[4 * i + 2] = EGLint(d.w)
    r[4 * i + 3] = EGLint(d.h)
  e.swapWithDamage(e.dpy, e.surf, addr r[0], EGLint(rects.len)) != 0

proc lastError*(e: Egl): int =
  ## EGL's last error code (0 when it cannot be asked).
  if e.getError == nil: 0 else: int(e.getError())
