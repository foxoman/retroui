## retro_cef: Chromium -- the Chromium Embedded Framework, CEF -- as an engine of Retro Nim UI's
## `webView`, its pages drawn off the screen and painted in the app's frame (under glass, in a
## panel that scrolls, under the app's menus), the presses, the wheel and the typing over them
## given to Chromium as its own input.
##
## .. code-block:: nim
##   import retroui, retroui/htmlview, retro_cef
##   app "Browser", 900, 640:
##     let ev = webView("https://nim-lang.org", engineName = "cef", inFrame = true)
##     statusbar(ev.title)
##
## It is built against a CEF binary distribution (cef-builds.spotifycdn.com, "minimal" is
## enough): `-d:cefRoot=/path/to/cef_binary_..._linux64_minimal`; its `Release` and `Resources`
## files beside the program (`get-cef.sh` fetches one and says what to copy). Without
## `cefRoot` the package builds and registers nothing (`cefAvailable()` false): an app that
## imports it builds everywhere. Linux now; Windows and macOS later (their main arguments and
## helper programs differ).
##
## Chromium starts its helper processes by starting the program again: importing this module
## makes the program one of them when it is started so (`cef_execute_process` at its start).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[tables, strutils, base64, os, math, sequtils, unicode]
import retroui
import retroui/[htmlview, webnative]
import retroui/uirelays/input except sleep

const cefRoot* {.strdefine.} = ""
  ## The CEF distribution built against (`-d:cefRoot=...`); "" builds nothing of CEF's.

when cefRoot.len == 0 or not defined(linux):
  proc cefAvailable*(): bool = false
    ## Whether Chromium is there to show pages (`-d:cefRoot` given, on Linux).

else:
  {.passC: "-I" & cefRoot & " -Wno-incompatible-pointer-types".}
  {.passL: "-L" & cefRoot & "/Release -lcef -Wl,-rpath," & cefRoot & "/Release".}

  const
    Capp = "include/capi/cef_app_capi.h"
    Cbrowser = "include/capi/cef_browser_capi.h"
    Cclient = "include/capi/cef_client_capi.h"
    Crender = "include/capi/cef_render_handler_capi.h"
    Cdisplay = "include/capi/cef_display_handler_capi.h"
    Cload = "include/capi/cef_load_handler_capi.h"
    Clife = "include/capi/cef_life_span_handler_capi.h"
    Cframe = "include/capi/cef_frame_capi.h"
    Cstr = "include/internal/cef_string.h"
    Ctypes = "include/internal/cef_types.h"
    cefTypes = staticExec("cat " & quoteShell(cefRoot) & "/include/internal/cef_types*.h")

  proc sizedIn(name: string): bool {.compileTime.} =
    ## Whether this CEF's struct `name` starts with a `size` (newer CEF's do; it must be set).
    let a = cefTypes.find("typedef struct _" & name & " {")
    let s = cefTypes.find("size_t size;", max(a, 0))
    a >= 0 and s >= 0 and s < cefTypes.find("} " & name & ";", a)

  const
    infoSized = sizedIn("cef_window_info_t")
    mouseSized = sizedIn("cef_mouse_event_t")
    keySized = sizedIn("cef_key_event_t")

  type
    CefString {.importc: "cef_string_t", header: Cstr, bycopy.} = object
      str: pointer
      length: csize_t
    CefStringUtf8 {.importc: "cef_string_utf8_t", header: Cstr, bycopy.} = object
      str: cstring
      length: csize_t
    CefRect {.importc: "cef_rect_t", header: Ctypes, bycopy.} = object
      x, y, width, height: cint
    CefMainArgs {.importc: "cef_main_args_t", header: Ctypes, bycopy.} = object
      argc: cint
      argv: cstringArray
    CefSettings {.importc: "cef_settings_t", header: Ctypes, bycopy.} = object
      size: csize_t
      no_sandbox: cint
      windowless_rendering_enabled: cint
      multi_threaded_message_loop: cint
      external_message_pump: cint
      log_severity: cint
      root_cache_path: CefString
    CefWindowInfo {.importc: "cef_window_info_t", header: Ctypes, bycopy.} = object
      size: csize_t                  # (only set when this CEF has it: infoSized)
      windowless_rendering_enabled: cint
    CefBrowserSettings {.importc: "cef_browser_settings_t", header: Ctypes, bycopy.} = object
      size: csize_t
      windowless_frame_rate: cint
    CefMouseEvent {.importc: "cef_mouse_event_t", header: Ctypes, bycopy.} = object
      size: csize_t                  # (mouseSized)
      x, y: cint
      modifiers: uint32
    CefKeyEvent {.importc: "cef_key_event_t", header: Ctypes, bycopy.} = object
      size: csize_t                  # (keySized)
      `type` {.importc: "type".}: cint
      modifiers: uint32
      windows_key_code: cint
      native_key_code: cint
      character: uint16
      unmodified_character: uint16

    CefBase {.importc: "cef_base_ref_counted_t", header: Capp, bycopy.} = object
      size: csize_t
      add_ref: proc (self: ptr CefBase) {.cdecl.}
      release: proc (self: ptr CefBase): cint {.cdecl.}
      has_one_ref: proc (self: ptr CefBase): cint {.cdecl.}
      has_at_least_one_ref: proc (self: ptr CefBase): cint {.cdecl.}

    CefFrame {.importc: "cef_frame_t", header: Cframe, bycopy.} = object
      base: CefBase
      execute_java_script: proc (self: ptr CefFrame; code, url: ptr CefString; line: cint) {.cdecl.}
      load_url: proc (self: ptr CefFrame; url: ptr CefString) {.cdecl.}
      is_main: proc (self: ptr CefFrame): cint {.cdecl.}
    CefBrowserHost {.importc: "cef_browser_host_t", header: Cbrowser, bycopy.} = object
      base: CefBase
      close_browser: proc (self: ptr CefBrowserHost; force: cint) {.cdecl.}
      set_focus: proc (self: ptr CefBrowserHost; focus: cint) {.cdecl.}
      set_zoom_level: proc (self: ptr CefBrowserHost; level: cdouble) {.cdecl.}
      was_resized: proc (self: ptr CefBrowserHost) {.cdecl.}
      was_hidden: proc (self: ptr CefBrowserHost; hidden: cint) {.cdecl.}
      send_key_event: proc (self: ptr CefBrowserHost; e: ptr CefKeyEvent) {.cdecl.}
      send_mouse_click_event: proc (self: ptr CefBrowserHost; e: ptr CefMouseEvent; button: cint;
                                    up: cint; clicks: cint) {.cdecl.}
      send_mouse_move_event: proc (self: ptr CefBrowserHost; e: ptr CefMouseEvent; leave: cint) {.cdecl.}
      send_mouse_wheel_event: proc (self: ptr CefBrowserHost; e: ptr CefMouseEvent; dx, dy: cint) {.cdecl.}
    CefBrowser {.importc: "cef_browser_t", header: Cbrowser, bycopy.} = object
      base: CefBase
      get_host: proc (self: ptr CefBrowser): ptr CefBrowserHost {.cdecl.}
      can_go_back: proc (self: ptr CefBrowser): cint {.cdecl.}
      can_go_forward: proc (self: ptr CefBrowser): cint {.cdecl.}
      go_back: proc (self: ptr CefBrowser) {.cdecl.}
      go_forward: proc (self: ptr CefBrowser) {.cdecl.}
      reload: proc (self: ptr CefBrowser) {.cdecl.}
      stop_load: proc (self: ptr CefBrowser) {.cdecl.}
      get_identifier: proc (self: ptr CefBrowser): cint {.cdecl.}
      get_main_frame: proc (self: ptr CefBrowser): ptr CefFrame {.cdecl.}

    CefRenderHandler {.importc: "cef_render_handler_t", header: Crender, bycopy.} = object
      base: CefBase
      get_view_rect: proc (self: ptr CefRenderHandler; b: ptr CefBrowser; r: ptr CefRect) {.cdecl.}
      on_paint: proc (self: ptr CefRenderHandler; b: ptr CefBrowser; kind: cint; dirtyN: csize_t;
                      dirty: ptr CefRect; buffer: pointer; w, h: cint) {.cdecl.}
    CefDisplayHandler {.importc: "cef_display_handler_t", header: Cdisplay, bycopy.} = object
      base: CefBase
      on_address_change: proc (self: ptr CefDisplayHandler; b: ptr CefBrowser; f: ptr CefFrame;
                               url: ptr CefString) {.cdecl.}
      on_title_change: proc (self: ptr CefDisplayHandler; b: ptr CefBrowser; title: ptr CefString) {.cdecl.}
      on_console_message: proc (self: ptr CefDisplayHandler; b: ptr CefBrowser; level: cint;
                                message, source: ptr CefString; line: cint): cint {.cdecl.}
    CefLoadHandler {.importc: "cef_load_handler_t", header: Cload, bycopy.} = object
      base: CefBase
      on_loading_state_change: proc (self: ptr CefLoadHandler; b: ptr CefBrowser;
                                     loading, back, forward: cint) {.cdecl.}
      on_load_start: proc (self: ptr CefLoadHandler; b: ptr CefBrowser; f: ptr CefFrame;
                           transition: cint) {.cdecl.}
    CefLifeSpanHandler {.importc: "cef_life_span_handler_t", header: Clife, bycopy.} = object
      base: CefBase
    CefClient {.importc: "cef_client_t", header: Cclient, bycopy.} = object
      base: CefBase
      get_render_handler: proc (self: ptr CefClient): ptr CefRenderHandler {.cdecl.}
      get_display_handler: proc (self: ptr CefClient): ptr CefDisplayHandler {.cdecl.}
      get_load_handler: proc (self: ptr CefClient): ptr CefLoadHandler {.cdecl.}
    CefApp {.importc: "cef_app_t", header: Capp, bycopy.} = object
      base: CefBase

  {.emit: """/*INCLUDESECTION*/
  #include "include/capi/cef_app_capi.h"
  #include "include/capi/cef_browser_capi.h"
  #include "include/cef_version.h"
  #if defined(__has_include)
  #if __has_include("include/cef_api_hash.h")
  #include "include/cef_api_hash.h"
  #endif
  #endif
  static void retro_cef_api(void) {
  #ifdef CEF_API_VERSION
    cef_api_hash(CEF_API_VERSION, 0);   /* (versioned headers: the version said before anything) */
  #endif
  }
  static void retro_cef_alloy(cef_window_info_t* i) {
  #if CEF_VERSION_MAJOR >= 125
    i->runtime_style = CEF_RUNTIME_STYLE_ALLOY;   /* (off the screen: Alloy's way only) */
  #endif
  }
  """.}
  proc retro_cef_api() {.importc, nodecl.}
  proc retro_cef_alloy(i: ptr CefWindowInfo) {.importc, nodecl.}

  proc cef_execute_process(args: ptr CefMainArgs; app: ptr CefApp; sandbox: pointer): cint
    {.importc, header: Capp, cdecl.}
  proc cef_initialize(args: ptr CefMainArgs; settings: ptr CefSettings; app: ptr CefApp;
                      sandbox: pointer): cint {.importc, header: Capp, cdecl.}
  proc cef_do_message_loop_work() {.importc, header: Capp, cdecl.}
  proc cef_shutdown() {.importc, header: Capp, cdecl.}
  proc cef_browser_host_create_browser_sync(info: ptr CefWindowInfo; client: ptr CefClient;
                                            url: ptr CefString; settings: ptr CefBrowserSettings;
                                            extra, context: pointer): ptr CefBrowser
    {.importc, header: Cbrowser, cdecl.}
  proc cef_string_utf8_to_utf16(src: cstring; n: csize_t; output: ptr CefString): cint
    {.importc, header: Cstr, cdecl.}
  proc cef_string_utf16_to_utf8(src: pointer; n: csize_t; output: ptr CefStringUtf8): cint
    {.importc, header: Cstr, cdecl.}
  proc cef_string_utf16_clear(s: ptr CefString) {.importc, header: Cstr, cdecl.}
  proc cef_string_utf8_clear(s: ptr CefStringUtf8) {.importc, header: Cstr, cdecl.}


  proc cefStr(s: string): CefString =
    discard cef_string_utf8_to_utf16(cstring(s), csize_t(s.len), addr result)

  proc nimStr(s: ptr CefString): string =
    if s == nil or s.length == 0: return ""
    var u: CefStringUtf8
    discard cef_string_utf16_to_utf8(s.str, s.length, addr u)
    result = newString(int(u.length))
    if u.length > 0: copyMem(addr result[0], u.str, int(u.length))
    cef_string_utf8_clear(addr u)

  # ---- the objects Chromium calls back: made once, for the program's life ---------------------
  # (their counts kept by nobody: they are never let go of)

  proc refNone(self: ptr CefBase) {.cdecl.} = discard
  proc refKeep(self: ptr CefBase): cint {.cdecl.} = 1

  proc counted(b: var CefBase; size: int) =
    b.size = csize_t(size)
    b.add_ref = refNone
    b.release = refKeep
    b.has_one_ref = refKeep
    b.has_at_least_one_ref = refKeep

  type View = ref object
    key: string
    browser: ptr CefBrowser
    host: ptr CefBrowserHost
    w, h: int
    pic: Bitmap
    fresh: bool                   # (a picture came since the kit took the last)
    url, title: string
    progress: int
    canBack, canForward: bool
    notes: seq[string]
    zoom: float

  var
    started = false
    views: Table[string, View]
    byId: Table[int, View]
    app: ptr CefApp
    client: ptr CefClient
    render: ptr CefRenderHandler
    display: ptr CefDisplayHandler
    loadH: ptr CefLoadHandler

  const Marker = "\x01retro\x01"   # (what the page's `retro.post` writes to its console: ours)
  const Shim = "(function(){if(window.retro&&window.retro.post)return;" &
               "window.retro={post:function(m){console.log('\\u0001retro\\u0001'+String(m))}};})();"

  proc viewOf(b: ptr CefBrowser): View =
    if b == nil: return nil
    byId.getOrDefault(int(b.get_identifier(b)), nil)

  proc onViewRect(self: ptr CefRenderHandler; b: ptr CefBrowser; r: ptr CefRect) {.cdecl.} =
    let v = viewOf(b)
    r.x = 0
    r.y = 0
    r.width = cint(if v != nil: max(1, v.w) else: 640)
    r.height = cint(if v != nil: max(1, v.h) else: 480)

  proc onPaint(self: ptr CefRenderHandler; b: ptr CefBrowser; kind: cint; dirtyN: csize_t;
               dirty: ptr CefRect; buffer: pointer; w, h: cint) {.cdecl.} =
    # (the view's pixels, B G R A from the top: the kit's ARGB as it lies in memory)
    if kind != 0: return            # (a drop-down's own picture: not drawn here)
    let v = viewOf(b)
    if v == nil or w <= 0 or h <= 0: return
    if v.pic == nil or v.pic.w != int(w) or v.pic.h != int(h): v.pic = newBitmap(int(w), int(h))
    copyMem(addr v.pic.px[0], buffer, int(w) * int(h) * 4)
    v.fresh = true

  proc onAddress(self: ptr CefDisplayHandler; b: ptr CefBrowser; f: ptr CefFrame;
                 url: ptr CefString) {.cdecl.} =
    let v = viewOf(b)
    if v != nil and f != nil and f.is_main(f) != 0: v.url = nimStr(url)

  proc onTitle(self: ptr CefDisplayHandler; b: ptr CefBrowser; title: ptr CefString) {.cdecl.} =
    let v = viewOf(b)
    if v != nil: v.title = nimStr(title)

  proc onConsole(self: ptr CefDisplayHandler; b: ptr CefBrowser; level: cint;
                 message, source: ptr CefString; line: cint): cint {.cdecl.} =
    let m = nimStr(message)
    if m.startsWith(Marker):
      let v = viewOf(b)
      if v != nil: v.notes.add m[Marker.len .. ^1]
      return 1                       # (ours: not printed)
    0

  proc onLoading(self: ptr CefLoadHandler; b: ptr CefBrowser; loading, back, forward: cint) {.cdecl.} =
    let v = viewOf(b)
    if v == nil: return
    v.progress = if loading != 0: 10 else: 100
    v.canBack = back != 0
    v.canForward = forward != 0

  proc onLoadStart(self: ptr CefLoadHandler; b: ptr CefBrowser; f: ptr CefFrame; transition: cint) {.cdecl.} =
    # (`retro.post` in each page, as early as Chromium lets one in -- an "html:" page has it in
    # its own text already)
    if f == nil or f.is_main(f) == 0: return
    var code = cefStr(Shim)
    var src = cefStr("")
    f.execute_java_script(f, addr code, addr src, 0)
    cef_string_utf16_clear(addr code)
    cef_string_utf16_clear(addr src)

  proc getRender(self: ptr CefClient): ptr CefRenderHandler {.cdecl.} = render
  proc getDisplay(self: ptr CefClient): ptr CefDisplayHandler {.cdecl.} = display
  proc getLoad(self: ptr CefClient): ptr CefLoadHandler {.cdecl.} = loadH

  proc made[T](): ptr T =
    result = cast[ptr T](allocShared0(sizeof(T)))
    counted(result.base, sizeof(T))

  # ---- started with the program: a helper process ends here; the browser's starts ------------

  var cefArgs: CefMainArgs
  # (the program's arguments as Chromium reads them: a helper's "--type=..." among them)
  # (the browser's own process draws in software unless RETRO_CEF_GPU=1: off the screen its
  # pictures come back to the processor anyway, and a machine with no GPU -- a CI runner's Xvfb --
  # has its GPU process fail)
  var cefArgv = @[getAppFilename()] & commandLineParams()
  if not cefArgv.anyIt(it.startsWith("--type=")) and getEnv("RETRO_CEF_GPU") != "1":
    cefArgv.add ["--disable-gpu", "--disable-gpu-compositing"]
  cefArgs.argc = cint(cefArgv.len)
  cefArgs.argv = allocCStringArray(cefArgv)
  app = made[CefApp]()
  block:
    retro_cef_api()
    let code = cef_execute_process(addr cefArgs, app, nil)
    if code >= 0: quit(int(code))   # (a helper of Chromium's: done)

  proc start(): bool =
    if started: return true
    started = true
    render = made[CefRenderHandler]()
    render.get_view_rect = onViewRect
    render.on_paint = onPaint
    display = made[CefDisplayHandler]()
    display.on_address_change = onAddress
    display.on_title_change = onTitle
    display.on_console_message = onConsole
    loadH = made[CefLoadHandler]()
    loadH.on_loading_state_change = onLoading
    loadH.on_load_start = onLoadStart
    client = made[CefClient]()
    client.get_render_handler = getRender
    client.get_display_handler = getDisplay
    client.get_load_handler = getLoad
    var s: CefSettings
    s.size = csize_t(sizeof(CefSettings))
    s.no_sandbox = 1
    s.windowless_rendering_enabled = 1
    s.external_message_pump = 1      # (its work done when the kit asks: `cef_do_message_loop_work`)
    s.multi_threaded_message_loop = 0
    s.log_severity = 4               # (errors only)
    s.root_cache_path = cefStr(getTempDir() / ("retro_cef_" & $getCurrentProcessId()))
    cef_initialize(addr cefArgs, addr s, app, nil) != 0

  proc pageUrl(url: string): string =
    ## (what Chromium is given: an "html:" page as a data: address, `retro.post` first in it)
    if url.startsWith("html:"):
      "data:text/html;charset=utf-8;base64," & encode("<script>" & Shim & "</script>" & url[5 .. ^1])
    elif url.startsWith("app://local/"):
      "file://" & (webNativeAppFolderNow() / url["app://local/".len .. ^1])
    elif url.len > 0 and not url.contains("://") and not url.startsWith("about:") and
         not url.startsWith("data:"):
      "file://" & absolutePath(url)
    else: url

  proc cefAvailable*(): bool =
    ## Whether Chromium is there to show pages (`-d:cefRoot` given, on Linux; it started).
    start()

  proc pump() =
    if started: cef_do_message_loop_work()

  proc viewFor(key: string; w, h: int; url: string; zoom: float): View =
    result = views.getOrDefault(key, nil)
    if result == nil:
      if not start(): return nil
      result = View(key: key, w: max(1, w), h: max(1, h), zoom: zoom)
      var info: CefWindowInfo
      when infoSized: info.size = csize_t(sizeof(CefWindowInfo))
      info.windowless_rendering_enabled = 1
      retro_cef_alloy(addr info)
      var bs: CefBrowserSettings
      bs.size = csize_t(sizeof(CefBrowserSettings))
      bs.windowless_frame_rate = 60
      var u = cefStr(pageUrl(url))
      let b = cef_browser_host_create_browser_sync(addr info, client, addr u, addr bs, nil, nil)
      cef_string_utf16_clear(addr u)
      if b == nil: return nil
      result.browser = b
      result.host = b.get_host(b)
      result.url = url
      views[key] = result
      byId[int(b.get_identifier(b))] = result
    elif result.w != w or result.h != h:
      result.w = max(1, w)
      result.h = max(1, h)
      result.host.was_resized(result.host)

  proc loadUrl(v: View; url: string) =
    let f = v.browser.get_main_frame(v.browser)
    if f == nil: return
    var u = cefStr(pageUrl(url))
    f.load_url(f, addr u)
    cef_string_utf16_clear(addr u)
    v.url = url

  # ---- the engine, as the kit asks of it -------------------------------------------------------

  proc cefFrame(key: string; w, h: int; url: string; zoom: float) {.nimcall.} =
    let had = views.hasKey(key)
    let v = viewFor(key, w, h, url, zoom)
    if v == nil: return
    if had and url != v.url and url.len > 0: v.loadUrl(url)
    if zoom != v.zoom:
      v.zoom = zoom
      v.host.set_zoom_level(v.host, if zoom > 0: ln(zoom) / ln(1.2) else: 0.0)
    pump()

  proc cefShow(key: string; r: Rect; url: string; zoom: float) {.nimcall.} =
    cefFrame(key, r.w, r.h, url, zoom)     # (always in the frame: no window of its own)

  proc cefPicture(key: string; into: var Bitmap): bool {.nimcall.} =
    pump()
    let v = views.getOrDefault(key, nil)
    if v == nil or v.pic == nil or not v.fresh: return false
    v.fresh = false
    into = v.pic
    true

  proc utf16(s: string): seq[uint16] =
    ## (`s`'s letters as UTF-16's units: a letter past U+FFFF as two)
    for r in s.runes:
      let c = int(r)
      if c >= 0x10000:
        result.add uint16(0xD800 + ((c - 0x10000) shr 10))
        result.add uint16(0xDC00 + ((c - 0x10000) and 0x3FF))
      else: result.add uint16(c)

  proc mods(m: set[Modifier]): uint32 =
    if ShiftPressed in m: result = result or 2      # (EVENTFLAG_SHIFT_DOWN)
    if CtrlPressed in m: result = result or 4       # (EVENTFLAG_CONTROL_DOWN)
    if AltPressed in m: result = result or 8        # (EVENTFLAG_ALT_DOWN)

  proc sendKey(h: ptr CefBrowserHost; k: var CefKeyEvent) =
    when keySized: k.size = csize_t(sizeof(CefKeyEvent))
    h.send_key_event(h, addr k)

  proc cefInput(key: string; e: WebInput) {.nimcall.} =
    let v = views.getOrDefault(key, nil)
    if v == nil: return
    let h = v.host
    var me = CefMouseEvent(x: cint(e.x), y: cint(e.y), modifiers: mods(e.mods))
    when mouseSized: me.size = csize_t(sizeof(CefMouseEvent))
    case e.kind
    of wiMove: h.send_mouse_move_event(h, addr me, 0)
    of wiLeave: h.send_mouse_move_event(h, addr me, 1)
    of wiDown, wiUp:
      h.set_focus(h, 1)
      let button = cint(case e.button
                        of 2: 1          # (MBT_MIDDLE)
                        of 3: 2          # (MBT_RIGHT)
                        else: 0)         # (MBT_LEFT)
      h.send_mouse_click_event(h, addr me, button, cint(ord(e.kind == wiUp)), 1)
    of wiWheel:
      h.send_mouse_wheel_event(h, addr me, cint(-e.dx * 120), cint(-e.dy * 120))
    of wiText:
      for r in utf16(e.text):
        var k = CefKeyEvent(`type`: 3, character: r, unmodified_character: r,     # (KEYEVENT_CHAR)
                            modifiers: mods(e.mods))
        sendKey(h, k)
    of wiKey:
      let code = case e.key
                 of KeyBackspace: 8
                 of KeyTab: 9
                 of KeyEnter: 13
                 of KeyEsc: 27
                 of KeyLeft: 37
                 of KeyUp: 38
                 of KeyRight: 39
                 of KeyDown: 40
                 of KeyDelete: 46
                 of KeyHome: 36
                 of KeyEnd: 35
                 of KeyPageUp: 33
                 of KeyPageDown: 34
                 else: 0
      if code == 0: return
      for kind in [0, 2]:                  # (KEYEVENT_RAWKEYDOWN, KEYEVENT_KEYUP)
        var k = CefKeyEvent(`type`: cint(kind), windows_key_code: cint(code), modifiers: mods(e.mods))
        sendKey(h, k)
      if code in [8, 9, 13]:               # (as Chromium wants them: a char too)
        var k = CefKeyEvent(`type`: 3, character: uint16(code), unmodified_character: uint16(code))
        sendKey(h, k)
    of wiFocus: h.set_focus(h, 1)
    of wiBlur: h.set_focus(h, 0)
    pump()

  proc cefRun(key, js: string) {.nimcall.} =
    let v = views.getOrDefault(key, nil)
    if v == nil: return
    let f = v.browser.get_main_frame(v.browser)
    if f == nil: return
    var code = cefStr(js)
    var src = cefStr("")
    f.execute_java_script(f, addr code, addr src, 0)
    cef_string_utf16_clear(addr code)
    cef_string_utf16_clear(addr src)

  proc cefTake(key: string): WebNativeState {.nimcall.} =
    pump()
    let v = views.getOrDefault(key, nil)
    if v == nil: return WebNativeState(progress: 100)
    result.url = v.url
    result.title = v.title
    result.progress = v.progress
    result.canBack = v.canBack
    result.canForward = v.canForward
    swap(result.notes, v.notes)

  proc cefNav(key: string; what: WebNav) {.nimcall.} =
    let v = views.getOrDefault(key, nil)
    if v == nil: return
    let b = v.browser
    case what
    of wnBack: b.go_back(b)
    of wnForward: b.go_forward(b)
    of wnReload: b.reload(b)
    of wnStop: b.stop_load(b)
    of wnPrint: discard

  proc cefHide(key: string) {.nimcall.} =
    let v = views.getOrDefault(key, nil)
    if v != nil: v.host.was_hidden(v.host, 1)

  proc cefClose(key: string) {.nimcall.} =
    let v = views.getOrDefault(key, nil)
    if v == nil: return
    v.host.close_browser(v.host, 1)
    byId.del int(v.browser.get_identifier(v.browser))
    views.del key
    pump()

  proc engineStop() {.nimcall.} =
    for k in toSeq(views.keys): cefClose(k)
    if started:
      for _ in 0 ..< 20: cef_do_message_loop_work()   # (the browsers closed before it ends)
      cef_shutdown()
      started = false

  proc nothing(key: string) {.nimcall.} = discard
  proc nothingAllow(key: string; hosts: seq[string]) {.nimcall.} = discard
  proc nothingPermit(key: string; allowed: set[WebPermission]) {.nimcall.} = discard
  proc always(): bool {.nimcall.} = cefAvailable()

  registerWebEngine("cef", WebEngineProcs(
    available: always, show: cefShow, hide: cefHide, close: cefClose, nav: cefNav, run: cefRun,
    allow: nothingAllow, take: cefTake, snap: nothing, permit: nothingPermit, shutdown: engineStop,
    frames: always, frame: cefFrame, picture: cefPicture, input: cefInput))
