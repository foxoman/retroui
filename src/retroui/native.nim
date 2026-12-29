## The operating system's own APIs, from Nim, with nothing to install:
##
## - **Any OS, any library:** `nativeLib` and `nativeProc` load a shared
##   library (`.so`, `.dll`, `.dylib`, a framework) and give a typed proc of
##   any function in it.
## - **Android:** `javaStatic`, `javaActivity`, `javaCall`, `javaNew` call
##   any Java API by reflection -- no Java to write, no JNI. Objects stay on
##   the Java side as `JObject` handles (`javaRelease` them). Calls that must
##   run on the UI thread go in `onUiThread`.
## - **macOS and iOS:** `objcClass`, `sel`, `objcSend`, `nsString`,
##   `toNim` and `autoreleasePool` talk to Objective-C through its runtime --
##   no Objective-C file.
## - **Windows:** typed Win32 calls (`windowsUserName`,
##   `windowsDocumentsFolder`...) and COM (`taskbarProgress` on the taskbar
##   button) show the way; any other function is `nativeProc` away.
## - **Linux, BSD, Termux:** `termuxApi` runs the Termux:API commands when
##   they are installed.
## - **The same everywhere:** `vibrate`, `deviceName`, `osVersion`,
##   `batteryLevel`, `systemDarkMode`, `beepSystem`, `userName`,
##   `keepScreenOn`, `openSettings` -- neutral answers (-1, "", false) where a
##   system has no such thing; they never raise.
##
## .. code-block:: nim
##   import retroui, retroui/native
##   echo deviceName(), ", ", osVersion(), ", battery ", batteryLevel(), "%"
##   when defined(android):
##     echo javaStatic("android.os.Build", "MODEL")            # a static field
##     echo javaActivity("getPackageName")                      # the app's activity
##   when defined(macosx):
##     let info = objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo")
##     echo toNim(objcSend(ObjcId, info, "hostName"))
##   when defined(windows):
##     echo windowsDocumentsFolder()

import std/[os, strutils, dynlib, times]
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import uirelays/services
import std/monotimes, frameprof
import envread                     # (0.99.38: `envSet`, `envIs` -- read each frame, nothing allocated)
when defined(macosx) or defined(ios):
  import std/macros
when not defined(windows):
  import std/posix
when not defined(ios) and not androidApp:
  import std/[osproc, streams]
when not defined(windows) and not defined(macosx) and not defined(ios) and not defined(wasm):
  import shellask       # (0.99.48: a program of the system's asked, through popen)
when androidApp:
  import offframe   # (0.99.14: Java calls that wait, off the drawing thread)

# (Android before 9 has no posix_spawn, what std/osproc uses: commands run through popen there,
# which every version has -- `askShell`)

# ---- shared libraries, on every system ---------------------------------------------------------

type NativeLib* = LibHandle
  ## A loaded shared library (nil: none of the names loaded).

proc nativeLib*(names: varargs[string]): NativeLib =
  ## The first of `names` that loads: `nativeLib("libc.so.6", "libc.so")`,
  ## `nativeLib("user32.dll")`,
  ## `nativeLib("/System/Library/Frameworks/AppKit.framework/AppKit")`.
  ## nil when none does. Keep it loaded while its procs are used.
  for n in names:
    let h = loadLib(n)
    if h != nil: return h

proc nativeProc*[T: proc](lib: NativeLib; name: string): T =
  ## The function `name` of `lib` as a proc of type `T` (nil when it is not
  ## there). The type must match the C declaration, with its calling
  ## convention:
  ##
  ## .. code-block:: nim
  ##   let libc = nativeLib("libc.so.6", "libc.so", "libSystem.dylib", "msvcrt.dll")
  ##   let strlen = nativeProc[proc (s: cstring): csize_t {.cdecl.}](libc, "strlen")
  ##   if strlen != nil: echo strlen("hello")       # 5
  if lib == nil: return nil
  cast[T](lib.symAddr(name))

proc nativeFree*(lib: NativeLib) =
  ## Unloads `lib` (its procs must not be called after).
  if lib != nil: unloadLib(lib)

# ---- Android: any Java API by reflection ---------------------------------------------------------

type
  JObject* = distinct int
    ## A Java object kept on the Java side for Nim (0: null). Release it with
    ## `javaRelease` when done.
  JArgKind = enum jaNull, jaString, jaInt, jaLong, jaDouble, jaFloat, jaBool,
                  jaActivity, jaObject
  JArg* = object
    ## An argument of a Java call; strings, ints, floats, bools and
    ## `JObject`s become one by themselves, `jlong`, `jfloat`, `jnull` and
    ## `jactivity` make the others.
    kind: JArgKind
    s: string
    i: int64
    f: float64

const jnull* = JArg(kind: jaNull)
  ## Java's null.

proc `==`*(a, b: JObject): bool {.borrow.}
  ## The same kept object.
proc isNil*(o: JObject): bool = int(o) == 0
  ## The object is null (or the call that should have made it failed).

proc toJArg*(s: string): JArg = JArg(kind: jaString, s: s)
  ## A Java String (or CharSequence).
proc toJArg*(i: int): JArg = JArg(kind: jaInt, i: int64(i))
  ## A Java int (or a long, float, double where the method wants one).
proc toJArg*(i: int32): JArg = JArg(kind: jaInt, i: int64(i))
  ## A Java int.
proc toJArg*(i: int64): JArg = JArg(kind: jaLong, i: i)
  ## A Java long.
proc toJArg*(f: float): JArg = JArg(kind: jaDouble, f: f)
  ## A Java double (or float).
proc toJArg*(f: float32): JArg = JArg(kind: jaFloat, f: float64(f))
  ## A Java float.
proc toJArg*(b: bool): JArg = JArg(kind: jaBool, i: int64(ord(b)))
  ## A Java boolean.
proc toJArg*(o: JObject): JArg =
  ## An object kept on the Java side (null when `o` is).
  if o.isNil: jnull else: JArg(kind: jaObject, i: int64(o))
proc toJArg*(a: JArg): JArg = a
  ## An argument made with `jlong`, `jfloat`, `jnull` or `jactivity`.
proc jlong*(v: int64): JArg = JArg(kind: jaLong, i: v)
  ## `v` as a Java long (`vibrate(jlong(200))`).
proc jfloat*(v: float): JArg = JArg(kind: jaFloat, f: v)
  ## `v` as a Java float.
proc jactivity*(): JArg = JArg(kind: jaActivity)
  ## The app's Activity -- a Context, for the many APIs that want one.

proc escapeField(s: string): string =
  ## Tabs separate the fields of a call: they, newlines, NULs and
  ## backslashes travel as \t \n \0 \\.
  result = newStringOfCap(s.len)
  for c in s:
    case c
    of '\\': result.add "\\\\"
    of '\t': result.add "\\t"
    of '\n': result.add "\\n"
    of '\r': result.add "\\r"
    of '\0': result.add "\\0"
    else: result.add c

proc encodeArg(a: JArg): string =
  case a.kind
  of jaNull: "n"
  of jaString: "s" & a.s
  of jaInt: "i" & $a.i
  of jaLong: "l" & $a.i
  of jaDouble, jaFloat:
    # the shortest text that reads back the same, in Java's words for the
    # values that are not numbers
    let t = if a.f != a.f: "NaN"
            elif a.f == Inf: "Infinity"
            elif a.f == NegInf: "-Infinity"
            elif a.kind == jaFloat: $float32(a.f)
            else: $a.f
    (if a.kind == jaFloat: "f" else: "d") & t
  of jaBool: "b" & $a.i
  of jaActivity: "a"
  of jaObject: "o" & $a.i

var
  lastJavaError {.threadvar.}: string
  uiDepth {.threadvar.}: int
  bridgeState = 0        # 0 not asked yet, 1 there, 2 not there

proc javaRaw(what: string; fields: openArray[string]; args: openArray[JArg]): string =
  ## One call to the Java side; its encoded answer ("e..." when it failed).
  var parts: seq[string]
  for f in fields: parts.add escapeField(f)
  for a in args: parts.add escapeField(encodeArg(a))
  let t0 = profBegin("system")          # (0.99.15: each call a span of the frame report's)
  let r = systemCall("native." & what, parts.join("\t"))
  if t0 != MonoTime(): profEnd("system: " & (if fields.len >= 2: fields[1] else: what), t0)
  if r == "\0" or r.len == 0: "enot available here (an Android app, not Termux)"
  else: r

proc decodeText(r: string): string =
  case r[0]
  of 's':
    lastJavaError = ""
    r[1 .. ^1]
  of 'n':
    lastJavaError = ""
    ""
  of 'h':
    lastJavaError = ""
    r[1 .. ^1]
  else:
    lastJavaError = r[1 .. ^1]
    ""

proc decodeObj(r: string): JObject =
  if r[0] == 'h':
    lastJavaError = ""
    try: JObject(parseInt(r[1 .. ^1])) except ValueError: JObject(0)
  else:
    discard decodeText(r)
    JObject(0)

proc flags(handle: bool): string =
  (if handle: "h" else: "") & (if uiDepth > 0: "u" else: "")

proc javaError*(): string = lastJavaError
  ## Why the last Java call failed ("" when it worked): the exception's name
  ## and message, e.g. "SecurityException: requires VIBRATE".

proc javaAvailable*(): bool =
  ## The Java side answers: the app runs as an Android app (an APK). False on
  ## other systems and in Termux.
  if bridgeState == 0:
    bridgeState = if javaRaw("ping", [], []) == "s1": 1 else: 2
  bridgeState == 1

template onUiThread*(body: untyped) =
  ## The Java calls in `body` run on Android's UI thread (views, windows,
  ## toasts, dialogs need it), each waiting for its answer:
  ##
  ## .. code-block:: nim
  ##   onUiThread:
  ##     let w = javaActivityObj("getWindow")
  ##     discard javaCall(w, "addFlags", 128)       # keep the screen on
  ##     javaRelease(w)
  inc uiDepth
  try:
    body
  finally:
    dec uiDepth

proc javaStatic*(className, member: string; args: varargs[JArg, toJArg]): string =
  ## Calls the static method `member` of the class `className` with `args`
  ## (the overload whose parameters they fit), or reads the static field of
  ## that name when there is no such method and no argument; its result as
  ## text ("" for null, void or an error: see `javaError`). Nested classes
  ## take a `$`:
  ##
  ## .. code-block:: nim
  ##   echo javaStatic("android.os.Build", "MODEL")                 # "Pixel 9"
  ##   echo javaStatic("android.os.Build$VERSION", "SDK_INT")       # "35"
  ##   echo javaStatic("java.lang.Math", "max", 3, 7)                # "7"
  decodeText(javaRaw("static", [className, member, flags(false)], args))

proc javaStaticObj*(className, member: string; args: varargs[JArg, toJArg]): JObject =
  ## Like `javaStatic`, the result kept as an object to call further:
  ## `let uri = javaStaticObj("android.net.Uri", "parse", "https://nim-lang.org")`.
  decodeObj(javaRaw("static", [className, member, flags(true)], args))

proc javaActivity*(member: string; args: varargs[JArg, toJArg]): string =
  ## Calls the method `member` of the app's Activity (a Context too):
  ## `javaActivity("getPackageName")`; the result as text.
  decodeText(javaRaw("method", ["a", member, flags(false)], args))

proc javaActivityObj*(member: string; args: varargs[JArg, toJArg]): JObject =
  ## Like `javaActivity`, the result kept as an object:
  ## `let vib = javaActivityObj("getSystemService", "vibrator")`.
  decodeObj(javaRaw("method", ["a", member, flags(true)], args))

proc javaCall*(obj: JObject; member: string; args: varargs[JArg, toJArg]): string =
  ## Calls the method `member` of `obj` (or reads, with no argument, or
  ## writes, with one, its public field of that name); the result as text.
  if obj.isNil:
    lastJavaError = "the object is null"
    return ""
  decodeText(javaRaw("method", ["o" & $int(obj), member, flags(false)], args))

proc javaCallObj*(obj: JObject; member: string; args: varargs[JArg, toJArg]): JObject =
  ## Like `javaCall`, the result kept as an object.
  if obj.isNil:
    lastJavaError = "the object is null"
    return JObject(0)
  decodeObj(javaRaw("method", ["o" & $int(obj), member, flags(true)], args))

proc javaNew*(className: string; args: varargs[JArg, toJArg]): JObject =
  ## A new object of `className` (the constructor its arguments fit):
  ## `let intent = javaNew("android.content.Intent", "android.settings.SETTINGS")`.
  decodeObj(javaRaw("new", [className, flags(true)], args))

proc javaRelease*(objs: varargs[JObject]) =
  ## Lets the Java side forget these objects.
  var ids: seq[string]
  for o in objs:
    if not o.isNil: ids.add $int(o)
  if ids.len > 0: discard systemCall("native.release", ids.join("\t"))

proc javaKept*(): int =
  ## How many objects the Java side keeps for Nim now (to find leaks).
  try: parseInt(decodeText(javaRaw("count", [], []))) except ValueError: 0

# ---- Android: ready-made ---------------------------------------------------------------------

proc showAndroidToast*(text: string; long = false): bool {.discardable.} =
  ## Android's own toast (a short message at the bottom of the screen).
  ## The kit's `toast` looks the same everywhere; this is the system's.
  if not javaAvailable(): return false
  onUiThread:
    let t = javaStaticObj("android.widget.Toast", "makeText", jactivity(), text,
                          if long: 1 else: 0)
    if t.isNil: return false
    discard javaCall(t, "show")
    javaRelease(t)
  javaError().len == 0

proc deviceModel*(): string =
  ## The maker and model ("Google Pixel 9" on Android; `deviceName`
  ## elsewhere).
  if javaAvailable():
    let maker = javaStatic("android.os.Build", "MANUFACTURER")
    let model = javaStatic("android.os.Build", "MODEL")
    if model.toLowerAscii.startsWith(maker.toLowerAscii): model
    else: (maker.capitalizeAscii & " " & model).strip
  else: ""

proc androidVersion*(): tuple[release: string; sdk: int] =
  ## Android's version ("15", 35); ("", 0) elsewhere.
  if not javaAvailable(): return ("", 0)
  result.release = javaStatic("android.os.Build$VERSION", "RELEASE")
  result.sdk = try: parseInt(javaStatic("android.os.Build$VERSION", "SDK_INT"))
               except ValueError: 0

# ---- macOS and iOS: Objective-C through its runtime ------------------------------------------------

when defined(macosx) or defined(ios):
  {.passL: "-lobjc".}
  type
    ObjcId* = pointer
      ## An Objective-C object (nil: none).
    ObjcSel* = pointer
      ## A selector (a method's name).

  proc objc_getClass(name: cstring): pointer {.importc, cdecl.}
  proc sel_registerName(name: cstring): pointer {.importc, cdecl.}
  proc objc_msgSend() {.importc, cdecl.}
  when defined(amd64):
    proc objc_msgSend_stret() {.importc, cdecl.}
  proc objc_autoreleasePoolPush(): pointer {.importc, cdecl.}
  proc objc_autoreleasePoolPop(p: pointer) {.importc, cdecl.}

  proc objcClass*(name: string): ObjcId = objc_getClass(name)
    ## The class `name` (nil when there is none): `objcClass("NSString")`.
  proc sel*(name: string): ObjcSel = sel_registerName(name)
    ## The selector `name` ("stringWithUTF8String:", with its colons).

  proc msgSendFor*[T](): pointer =
    ## Which objc_msgSend a method returning `T` needs (x86-64 returns big
    ## structures through objc_msgSend_stret; arm64 never does).
    when T is void: cast[pointer](objc_msgSend)
    elif defined(amd64) and sizeof(T) > 16: cast[pointer](objc_msgSend_stret)
    else: cast[pointer](objc_msgSend)

  macro objcSend*(R: typedesc; obj: typed; selector: static[string];
                  args: varargs[typed]): untyped =
    ## Sends `selector` to `obj` (an object or a class) with `args`; the
    ## result is of type `R` (`void`, `ObjcId`, `int` for NSInteger, `uint`,
    ## `bool` for BOOL, `float` for double and CGFloat, `cstring`, a struct).
    ## The arguments are passed as their Nim types: `ObjcId`, `int`, `float`,
    ## `bool`, `cstring`, `ObjcSel`...
    ##
    ## .. code-block:: nim
    ##   let defaults = objcSend(ObjcId, objcClass("NSUserDefaults"), "standardUserDefaults")
    ##   let style = objcSend(ObjcId, defaults, "stringForKey:", nsString("AppleInterfaceStyle"))
    ##   echo toNim(style)                                   # "Dark" in dark mode
    var fp = nnkFormalParams.newTree(R)
    fp.add newIdentDefs(ident"self", ident"pointer")
    fp.add newIdentDefs(ident"op", ident"pointer")
    for i, a in args:
      fp.add newIdentDefs(ident("a" & $i), getTypeInst(a))
    let pt = nnkProcTy.newTree(fp, nnkPragma.newTree(ident"cdecl", ident"gcsafe"))
    let fn = newCall(nnkBracketExpr.newTree(bindSym"msgSendFor", R))
    result = newCall(nnkPar.newTree(nnkCast.newTree(pt, fn)),
                     newCall(ident"pointer", obj), newCall(bindSym"sel", newLit(selector)))
    for a in args: result.add a

  proc nsString*(s: string): ObjcId =
    ## An NSString of `s` (autoreleased: inside an `autoreleasePool`, or the
    ## app's).
    objcSend(ObjcId, objcClass("NSString"), "stringWithUTF8String:", cstring(s))

  proc toNim*(s: ObjcId): string =
    ## The text of an NSString ("" for nil).
    if s == nil: return ""
    let c = objcSend(cstring, s, "UTF8String")
    if c == nil: "" else: $c

  template autoreleasePool*(body: untyped) =
    ## Objects made autoreleased in `body` are freed at its end (needed on
    ## threads of your own; the app's main loop has one already).
    let pool = objc_autoreleasePoolPush()
    try:
      body
    finally:
      objc_autoreleasePoolPop(pool)

  proc respondsTo*(obj: ObjcId; selector: string): bool =
    ## `obj` has the method `selector` (check before calling one that is
    ## newer than the oldest system the app runs on).
    obj != nil and objcSend(bool, obj, "respondsToSelector:", sel(selector))

  when defined(ios):
    proc uirelaysWindow(): ObjcId {.importc: "uirelays_window", cdecl.}   # (uikit_backend.m)

    proc iosWindow*(): ObjcId = uirelaysWindow()
      ## (0.99.56) The app's UIWindow, for a page of the system's own over it (a picker, a share):
      ## `objcSend(ObjcId, iosWindow(), "rootViewController")` shows it. nil before the window is there.
      ## UIApplication's `keyWindow`, which iOS no longer keeps for an app of scenes, is not asked.

    proc iosScreen*(): ObjcId =
      ## (0.99.56) The UIScreen the app's window is on now -- an iPhone that folds has two --; the
      ## main one before there is a window.
      let w = iosWindow()
      if w != nil: result = objcSend(ObjcId, w, "screen")
      if result == nil: result = objcSend(ObjcId, objcClass("UIScreen"), "mainScreen")

    proc iosScale*(): float =
      ## (0.99.56) The pixels of a point in the app's window: 2.0, 3.0.
      let w = iosWindow()
      if w != nil: result = float(objcSend(float64, objcSend(ObjcId, w, "traitCollection"), "displayScale"))
      if result <= 0: result = float(objcSend(float64, iosScreen(), "scale"))
      if result <= 0: result = 1.0

  proc processInfo(): ObjcId = objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo")

# ---- Windows: Win32 and COM ---------------------------------------------------------------------

when defined(windows):
  type
    WinGuid = object
      d1: uint32
      d2, d3: uint16
      d4: array[8, uint8]
    PowerStatus = object
      acLine, batteryFlag, percent, saver: uint8
      lifeTime, fullLifeTime: uint32
    OsVersionInfo = object
      size, major, minor, build, platform: uint32
      csd: array[128, uint16]

  proc MessageBeep(kind: uint32): int32 {.stdcall, winapi: "user32", importc.}
  proc GetUserNameW(buf: pointer; n: ptr uint32): int32 {.stdcall, winapi: "advapi32", importc.}
  proc GetComputerNameW(buf: pointer; n: ptr uint32): int32 {.stdcall, winapi: "kernel32", importc.}
  proc GetSystemPowerStatus(s: ptr PowerStatus): int32 {.stdcall, winapi: "kernel32", importc.}
  proc SetThreadExecutionState(flags: uint32): uint32 {.stdcall, winapi: "kernel32", importc.}
  proc SHGetKnownFolderPath(id: ptr WinGuid; flags: uint32; token: pointer;
                            path: ptr pointer): int32 {.stdcall, winapi: "shell32", importc.}
  proc CoTaskMemFree(p: pointer) {.stdcall, winapi: "ole32", importc.}
  proc CoInitializeEx(r: pointer; model: uint32): int32 {.stdcall, winapi: "ole32", importc.}
  proc CoCreateInstance(clsid: ptr WinGuid; outer: pointer; ctx: uint32; iid: ptr WinGuid;
                        obj: ptr pointer): int32 {.stdcall, winapi: "ole32", importc.}
  proc RegGetValueW(key: uint; subKey, value: WideCString; flags: uint32; kind: pointer;
                    data: pointer; size: ptr uint32): int32 {.stdcall, winapi: "advapi32", importc.}
  proc GetActiveWindow(): pointer {.stdcall, winapi: "user32", importc.}

  proc wideText(buf: openArray[uint16]): string =
    ## A NUL-terminated UTF-16 buffer as UTF-8.
    var n = 0
    while n < buf.len and buf[n] != 0: inc n
    if n == 0: return ""
    var w = newWideCString(n)
    copyMem(addr w[0], unsafeAddr buf[0], n * 2)
    $w

  proc windowsUserName*(): string =
    ## The user's logon name (GetUserNameW).
    var buf: array[257, uint16]
    var n = uint32(buf.len)
    if GetUserNameW(addr buf[0], addr n) != 0: wideText(buf) else: ""

  proc windowsDocumentsFolder*(): string =
    ## The user's Documents folder, wherever it was moved to
    ## (SHGetKnownFolderPath, FOLDERID_Documents).
    var id = WinGuid(d1: 0xFDD39AD0'u32, d2: 0x238F, d3: 0x46AF,
                     d4: [0xAD'u8, 0xB4, 0x6C, 0x85, 0x48, 0x03, 0x69, 0xC7])
    var p: pointer
    if SHGetKnownFolderPath(addr id, 0, nil, addr p) == 0 and p != nil:
      result = $cast[WideCString](p)
    if p != nil: CoTaskMemFree(p)

  proc windowsAppsUseDarkMode*(): bool =
    ## The user chose the dark app mode in Settings > Personalization >
    ## Colors (the registry's AppsUseLightTheme is 0).
    var data, size: uint32
    size = 4
    let r = RegGetValueW(0x80000001'u,  # HKEY_CURRENT_USER
                         newWideCString("Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"),
                         newWideCString("AppsUseLightTheme"), 0x10, nil, addr data, addr size)
    r == 0 and data == 0

  var taskbar: pointer
  type TaskbarVtbl = object
    queryInterface, addRef, release, hrInit, addTab, deleteTab, activateTab,
      setActiveAlt, markFullscreenWindow: pointer
    setProgressValue: proc (this, hwnd: pointer; done, total: uint64): int32 {.stdcall.}
    setProgressState: proc (this, hwnd: pointer; flags: int32): int32 {.stdcall.}

  proc taskbarReady(): bool =
    ## (the task bar's own object, made with its first use)
    if taskbar == nil:
      discard CoInitializeEx(nil, 2)          # COINIT_APARTMENTTHREADED
      var clsid = WinGuid(d1: 0x56FDF344'u32, d2: 0xFD6D, d3: 0x11D0,
                          d4: [0x95'u8, 0x8A, 0x00, 0x60, 0x97, 0xC9, 0xA0, 0x90])
      var iid = WinGuid(d1: 0xEA1AFB91'u32, d2: 0x9E28, d3: 0x4B86,
                        d4: [0x90'u8, 0xE9, 0x9E, 0x9F, 0x8A, 0x5E, 0xEF, 0xAF])
      if CoCreateInstance(addr clsid, nil, 1, addr iid, addr taskbar) != 0 or taskbar == nil:
        taskbar = nil
        return false
      let vt = cast[ptr ptr TaskbarVtbl](taskbar)[]
      discard cast[proc (this: pointer): int32 {.stdcall.}](vt.hrInit)(taskbar)
    true

  type
    TaskbarVtbl2 = object
      first: TaskbarVtbl
      registerTab, unregisterTab, setTabOrder, setTabActive, thumbButtons, updateThumbButtons,
        thumbImages: pointer
      setOverlayIcon: proc (this, hwnd, icon: pointer; words: WideCString): int32 {.stdcall.}
  proc CreateIcon(inst: pointer; w, h: cint; planes, bits: uint8; mask, px: pointer): pointer
    {.stdcall, winapi: "user32", importc.}
  proc DestroyIcon(icon: pointer): int32 {.stdcall, winapi: "user32", importc, discardable.}

  proc badgeIcon(count: int): pointer =
    ## (a red disc of 16 pixels, the count on it in white: "9+" past nine)
    const digits = [0b111_101_101_101_111, 0b010_110_010_010_111, 0b111_001_111_100_111, 0b111_001_111_001_111,
                    0b101_101_111_001_001, 0b111_100_111_001_111, 0b111_100_111_101_111, 0b111_001_010_010_010,
                    0b111_101_111_101_111, 0b111_101_111_001_111]
    var px: array[256, uint32]
    var mask: array[32, uint8]
    for y in 0 ..< 16:
      for x in 0 ..< 16:
        let (dx, dy) = (2 * x - 15, 2 * y - 15)          # (from the middle, half pixels)
        let d = dx * dx + dy * dy
        if d < 256: px[y * 16 + x] = uint32(min(255, (256 - d) * 8)) shl 24 or 0xD83B3B'u32
    let (n, x0) = (min(count, 9), if count > 9: 2 else: 5)
    for i in 0 ..< 15:                                   # (3 by 5, each two pixels)
      if (digits[n] shr (14 - i) and 1) != 0:
        let (x, y) = (x0 + i mod 3 * 2, 3 + i div 3 * 2)
        for k in 0 .. 3: px[(y + k div 2) * 16 + x + k mod 2] = high(uint32)
    if count > 9:                                        # (and a plus)
      for k in 0 .. 4:
        px[8 * 16 + 9 + k] = high(uint32)
        px[(6 + k) * 16 + 11] = high(uint32)
    CreateIcon(nil, 16, 16, 1, 32, addr mask[0], addr px[0])

  proc taskbarProgress*(value: float; hwnd: pointer = nil): bool {.discardable.} =
    ## Shows `value` (0.0 .. 1.0) as progress on the app's taskbar button
    ## (COM, ITaskbarList3); a negative value takes it away. `hwnd`: the
    ## window (nil: the active one).
    let win = if hwnd != nil: hwnd else: GetActiveWindow()
    if win == nil: return false
    if not taskbarReady(): return false
    let vt = cast[ptr ptr TaskbarVtbl](taskbar)[]
    if value < 0:
      return vt.setProgressState(taskbar, win, 0) == 0       # TBPF_NOPROGRESS
    discard vt.setProgressState(taskbar, win, 2)              # TBPF_NORMAL
    vt.setProgressValue(taskbar, win, uint64(clamp(value, 0.0, 1.0) * 1000), 1000) == 0

  proc taskbarBadge*(count: int; hwnd: pointer = nil): bool {.discardable.} =
    ## (0.99.47) The `count` in a small red disc on the app's taskbar button (ITaskbarList3's overlay
    ## icon), 0 takes it away; `setBadge` calls it.
    let win = if hwnd != nil: hwnd else: GetActiveWindow()
    if win == nil or not taskbarReady(): return false
    let vt = cast[ptr ptr TaskbarVtbl2](taskbar)[]
    let icon = if count > 0: badgeIcon(count) else: nil
    result = vt.setOverlayIcon(taskbar, win, icon, newWideCString(if count > 0: $count else: "")) == 0
    if icon != nil: DestroyIcon(icon)

# ---- Termux ---------------------------------------------------------------------------------------

proc inTermux*(): bool = existsEnv("TERMUX_VERSION")
  ## The app runs inside Termux (as a Linux program).

proc termuxApi*(command: string; args: openArray[string] = []; input = "";
                timeoutMs = 5000): string =
  ## Runs the Termux:API command `termux-<command>` (installed with
  ## `pkg install termux-api` and the Termux:API app) and returns what it
  ## printed ("" when it is not there or took longer than `timeoutMs`):
  ## `termuxApi("vibrate", ["-d", "200"])`, `termuxApi("battery-status")`,
  ## `termuxApi("toast", ["Saved"])`, `termuxApi("clipboard-get")`.
  when defined(ios): ""
  elif androidApp:
    if command.len == 0 or not command.allCharsInSet(Letters + Digits + {'-'}): return ""
    let exe = findExe("termux-" & command)
    if exe.len == 0: return ""
    var cmd = quoted(exe)
    for a in args: cmd.add " " & quoted(a)
    let limit = findExe("timeout")
    if limit.len > 0: cmd = quoted(limit) & " " & $max(1, (timeoutMs + 999) div 1000) & " " & cmd
    if input.len > 0: cmd = "printf '%s' " & quoted(input) & " | " & cmd
    try: askShell(cmd & " 2>&1").output
    except CatchableError, Defect: ""
  else:
    if command.len == 0 or not command.allCharsInSet(Letters + Digits + {'-'}): return ""
    let exe = findExe("termux-" & command)
    if exe.len == 0: return ""
    try:
      var p = startProcess(exe, args = args, options = {poStdErrToStdOut})
      if input.len > 0:
        p.inputStream.write(input)
      p.inputStream.close()
      let t0 = epochTime()
      while p.peekExitCode() == -1:
        if (epochTime() - t0) * 1000 > float(timeoutMs):
          p.terminate()
          p.close()
          return ""
        sleep(10)
      result = p.outputStream.readAll()
      p.close()
    except CatchableError, Defect:
      result = ""

proc jsonNumber(json, key: string): int =
  ## The whole number after `"key":` in a small JSON text (-1: not there).
  let i = json.find("\"" & key & "\"")
  if i < 0: return -1
  var j = json.find(':', i) + 1
  while j < json.len and json[j] in Whitespace: inc j
  var k = j
  while k < json.len and json[k] in {'0'..'9', '-'}: inc k
  try: parseInt(json[j ..< k]) except ValueError: -1

# ---- the same on every system ----------------------------------------------------------------------

proc readSmall(path: string): string =
  try: readFile(path).strip except IOError, OSError: ""

proc getprop(key: string): string =
  ## An Android system property, from Termux (getprop); "" elsewhere.
  when androidApp and not defined(ios):
    try:
      let (o, code) = askShell("getprop " & quoted(key))
      if code == 0: o.strip else: ""
    except CatchableError: ""
  else: ""

var toneGen: JObject     # Android: the tone generator of `beepSystem`, kept

proc vibrate*(ms = 50): bool {.discardable.} =
  ## Buzzes the phone for `ms` milliseconds (Android apps need
  ## `retroapk --permission:VIBRATE`; Termux uses Termux:API; iPhones buzz
  ## their standard short buzz; a web page buzzes the phone it runs on).
  ## False where nothing buzzes.
  when defined(wasm): return systemCall("vibrate", $ms) == "1"
  else:
    try:
      when defined(ios):
        let tb = nativeLib("/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox")
        let play = nativeProc[proc (id: uint32) {.cdecl.}](tb, "AudioServicesPlaySystemSound")
        if play != nil:
          play(4095)                              # kSystemSoundID_Vibrate
          result = true
      else:
        when androidApp:
          if javaAvailable():
            # (0.99.16: on the kit's thread for such calls, as `keepScreenOn` -- a Java call in the
            # frame that asked; true: asked)
            offFrame("system: vibrate", proc () {.gcsafe.} =
              let v = javaActivityObj("getSystemService", "vibrator")
              if not v.isNil:
                discard javaCall(v, "vibrate", jlong(ms))
                javaRelease(v))
            return true
        if inTermux() and findExe("termux-vibrate").len > 0:
          discard termuxApi("vibrate", ["-d", $ms, "-f"])
          result = true
    except CatchableError:
      result = false

proc deviceNameRead(): string =
  when defined(wasm): return systemCall("device", "")
  else:
    try:
      when defined(ios):
        let dev = objcSend(ObjcId, objcClass("UIDevice"), "currentDevice")
        toNim(objcSend(ObjcId, dev, "name"))
      elif defined(macosx):
        toNim(objcSend(ObjcId, processInfo(), "hostName"))
      elif defined(windows):
        var buf: array[257, uint16]
        var n = uint32(buf.len)
        if GetComputerNameW(addr buf[0], addr n) != 0: wideText(buf) else: ""
      else:
        when androidApp:
          if javaAvailable(): return deviceModel()
          if inTermux():
            let model = getprop("ro.product.model")
            if model.len > 0:
              let maker = getprop("ro.product.manufacturer")
              return if model.toLowerAscii.startsWith(maker.toLowerAscii): model
                     else: (maker.capitalizeAscii & " " & model).strip
        var buf: array[256, char]
        if gethostname(cast[cstring](addr buf[0]), buf.len) == 0: $cast[cstring](addr buf[0])
        else: ""
    except CatchableError:
      ""

proc osVersionRead(): string =
  when defined(wasm):
    let d = systemCall("device", "")
    let i = d.find(" on ")
    return "Web" & (if i >= 0: " (" & d[i + 4 .. ^1] & ")" else: "")
  else:
    try:
      when defined(ios):
        let dev = objcSend(ObjcId, objcClass("UIDevice"), "currentDevice")
        "iOS " & toNim(objcSend(ObjcId, dev, "systemVersion"))
      elif defined(macosx):
        "macOS " & toNim(objcSend(ObjcId, processInfo(), "operatingSystemVersionString"))
      elif defined(windows):
        let nt = nativeLib("ntdll.dll")
        let rtl = nativeProc[proc (v: ptr OsVersionInfo): int32 {.stdcall.}](nt, "RtlGetVersion")
        if rtl == nil: return "Windows"
        var v = OsVersionInfo(size: uint32(sizeof(OsVersionInfo)))
        if rtl(addr v) != 0: return "Windows"
        "Windows " & $v.major & "." & $v.minor & "." & $v.build
      else:
        when androidApp:
          if javaAvailable(): return "Android " & androidVersion().release
          let rel = getprop("ro.build.version.release")
          if rel.len > 0: return "Android " & rel
        for line in readSmall("/etc/os-release").splitLines:
          if line.startsWith("PRETTY_NAME="): return line[12 .. ^1].strip(chars = {'"'})
        var u: Utsname
        if uname(u) == 0: $cast[cstring](addr u.sysname[0]) & " " & $cast[cstring](addr u.release[0])
        else: hostOS
    except CatchableError:
      hostOS

var
  deviceKept, osKept: tuple[made: bool; text: string]
  batteryKept: tuple[at: MonoTime; level: int; made: bool]

proc deviceName*(): lent string =
  ## What the device or computer is called: the model on phones ("Google
  ## Pixel 9", "Foxoman's iPad"), the computer's name on desktops, the
  ## browser in a web page ("Chrome 131 on Windows"). (0.99.19) Asked once, kept: shown each
  ## frame, it read a file each frame.
  {.cast(gcsafe).}:
    if not deviceKept.made: deviceKept = (true, deviceNameRead())
  result = deviceKept.text

proc osVersion*(): lent string =
  ## The system and its version: "Android 15", "iOS 18.1", "macOS Version
  ## 14.1 (Build 23B74)", "Windows 10.0.22631", "Ubuntu 24.04.1 LTS"; "Web"
  ## and the system under the browser in a page. (0.99.19) Asked once, kept.
  {.cast(gcsafe).}:
    if not osKept.made: osKept = (true, osVersionRead())
  result = osKept.text

proc batteryLevelRead(): int

proc batteryLevel*(): int =
  ## The battery's charge in percent, -1 when unknown (no battery, a desktop
  ## without the information, macOS; a browser that does not tell). (0.99.19) Asked of the
  ## system at most every 5 seconds: shown each frame, it read a file each frame. (0.99.56) In an
  ## Android app only the first is waited for; the next are asked off the frame, the last answer given.
  {.cast(gcsafe).}:
    let now = getMonoTime()
    if not batteryKept.made or (now - batteryKept.at).inMilliseconds >= 5000:
      when androidApp:
        if batteryKept.made:
          batteryKept.at = now
          offFrame(proc () {.gcsafe.} =
            {.cast(gcsafe).}: atomicStoreN(addr batteryKept.level, batteryLevelRead(), ATOMIC_RELAXED), "system: battery")
        else: batteryKept = (now, batteryLevelRead(), true)
      else: batteryKept = (now, batteryLevelRead(), true)
    atomicLoadN(addr batteryKept.level, ATOMIC_RELAXED)

when androidApp:
  var batteryCharges: bool

  proc batteryCharging*(): bool = atomicLoadN(addr batteryCharges, ATOMIC_RELAXED)
    ## (0.99.56, `retroui/system`'s `battery`) Whether it charged when `batteryLevel` was asked last.

proc batteryLevelRead(): int =
  when defined(wasm):
    return (try: parseInt(systemCall("battery", "").split(' ')[0]) except ValueError: -1)
  else:
    try:
      when defined(ios):
        let dev = objcSend(ObjcId, objcClass("UIDevice"), "currentDevice")
        objcSend(void, dev, "setBatteryMonitoringEnabled:", true)
        let f = objcSend(float32, dev, "batteryLevel")
        if f < 0: -1 else: int(f * 100 + 0.5)
      elif defined(macosx):
        # (pmset says it: "... -InternalBattery-0 (id=...)	83%; discharging; ..." -- 0.87)
        let (o, code) = execCmdEx("pmset -g batt")
        let k = o.find('%')
        if code != 0 or k < 1: return -1
        var st = k - 1
        while st > 0 and o[st - 1] in {'0'..'9'}: dec st
        (try: clamp(parseInt(o[st ..< k]), 0, 100) except ValueError: -1)
      elif defined(windows):
        var s: PowerStatus
        if GetSystemPowerStatus(addr s) == 0 or s.percent == 255 or s.batteryFlag == 128: -1
        else: int(s.percent)
      else:
        when androidApp:
          if javaAvailable():
            # (0.99.56: one call, whether it charges with it)
            let v = javaStatic("org.retro.RetroHardware", "battery", jactivity()).split(' ')
            atomicStoreN(addr batteryCharges, v.len > 1 and v[1] == "1", ATOMIC_RELAXED)
            return (try: parseInt(v[0]) except ValueError: -1)
        if inTermux():
          let j = termuxApi("battery-status")
          if j.len > 0: return jsonNumber(j, "percentage")
        for kind, dir in walkDir("/sys/class/power_supply"):
          if readSmall(dir / "type") == "Battery":
            let c = readSmall(dir / "capacity")
            if c.len > 0: return (try: clamp(parseInt(c), 0, 100) except ValueError: -1)
        -1
    except CatchableError:
      -1

var darkCache: tuple[at: float; v: bool] = (-100.0, false)
var systemKept* = ""
  ## (0.99.44) Where the system's settings for every app (`systemPrefs`) are kept between starts,
  ## with the stamps of the desktop's files they were read from: `app` sets it, in the kit's cache.
  ## A start where those files have not changed takes them from it (GNOME's: no gsettings run).
  ## "": asked each start.
when not defined(windows) and not defined(macosx) and not defined(ios) and not defined(wasm) and
     not androidApp:
  var darkAsk: ShellAsk
    # (GNOME's color scheme asked again, the frames not waiting for it: the
    # last answer kept until it comes)

var darkSaid = ""   # (`pretendSystemDark`)
when defined(macosx) and not defined(ios):
  {.passL: "-framework CoreFoundation".}   # (0.99.35: the appearance read from the preferences)
  # (0.99.37: here, not in the proc -- an importc'd variable in a proc is made a local of that
  # name, nil: every app crashed at its start on macOS since 0.99.35, CI's smoke run)
  var anyApp {.importc: "kCFPreferencesAnyApplication", header: "<CoreFoundation/CoreFoundation.h>".}: pointer

proc pretendSystemDark*(dark: bool; on = true) =
  ## (0.99.4) The system said to be dark (or light) on any system -- `systemDarkMode`,
  ## `systemColors` --, for a test or a screenshot; `on` false: the system's own again. The code's
  ## way to $RETRO_SYSTEM_DARK.
  darkSaid = if not on: "" elif dark: "1" else: "0"

when androidApp:
  var darkConfigured = -1   # (how many times the configuration had changed when the night mode was last asked)

proc askSystemLookAgain*() =
  ## (0.99.43) The system's light or dark asked anew at the next `systemDarkMode`, not kept its 5
  ## seconds: the kit calls it as the app comes back to the front (`backHooks`) -- an app at rest
  ## draws no frame to ask it in, and one back from the background stayed in the old look until
  ## touched (Jamra).
  if darkCache.at >= 0: darkCache.at = min(darkCache.at, epochTime() - 10)
  when androidApp: darkConfigured = -1

proc systemLookPending*(): bool =
  ## (0.99.43) The system's light or dark is being asked in the background (GNOME's, a program
  ## started): its answer is taken in a frame to come -- the kit asks for one while it is.
  when declared(darkAsk): darkAsk.asking else: false

proc systemDarkMode*(): bool =
  ## The user chose a dark look for the system (Android's dark theme, iOS
  ## and macOS Dark appearance, Windows' dark app mode, a dark GTK theme or
  ## GNOME's color scheme on Linux). Asked at most every 5 seconds.
  ## `RETRO_SYSTEM_DARK=1` (or `0`) says it on any system, for a test or a
  ## screenshot.
  when defined(wasm): return systemCall("dark", "") == "1"
  else:
    # (asked each frame: the setting read where it is -- a copy of it, or of the environment's
    # word, was made at every call, 0.99.20)
    if darkSaid.len > 0: return darkSaid notin ["0", "false", "no", "off"]
    when defined(posix):
      proc cGetenv(name: cstring): cstring {.importc: "getenv", header: "<stdlib.h>".}
      let e = cGetenv("RETRO_SYSTEM_DARK")
      if e != nil and e[0] != '\0':
        return not (e == cstring"0" or e == cstring"false" or e == cstring"no" or e == cstring"off")
    else:
      let forced = getEnv("RETRO_SYSTEM_DARK")
      if forced.len > 0: return forced notin ["0", "false", "no", "off"]
    let now = epochTime()
    var kept = now - darkCache.at < 5
    when androidApp:
      # (0.99.43: the activity told of a configuration changed -- the night mode among them,
      # `onConfigurationChanged` -- and woke the frames. 0.99.56, from Qaws: it says the mode itself, no call; it was
      # asked at every word from Java, 5 to 28 ms, in an app whose glue talks at nearly every frame)
      if systemRelays.configured != nil:
        let c = systemRelays.configured()
        if c.night >= 0:
          darkCache = (now, c.night == 1)
          return c.night == 1
        kept = c.count == darkConfigured and darkCache.at >= 0 and now - darkCache.at < 600
        darkConfigured = c.count
    if kept: return darkCache.v
    var dark = false
    try:
      when defined(ios):
        let win = iosWindow()
        let traits = objcSend(ObjcId, (if win != nil: win else: iosScreen()), "traitCollection")
        dark = traits != nil and objcSend(int, traits, "userInterfaceStyle") == 2
      elif defined(macosx):
        # (0.99.35: read anew from the system's preferences -- NSUserDefaults kept the app's first
        # answer: the Mac made dark while it ran stayed light to it, test_macreal on CI)
        proc cfSync(app: pointer): bool {.importc: "CFPreferencesAppSynchronize",
                                          header: "<CoreFoundation/CoreFoundation.h>".}
        proc cfValue(key, app: pointer): pointer {.importc: "CFPreferencesCopyAppValue",
                                                   header: "<CoreFoundation/CoreFoundation.h>".}
        proc cfRelease(v: pointer) {.importc: "CFRelease", header: "<CoreFoundation/CoreFoundation.h>".}
        discard cfSync(anyApp)
        let v = cfValue(cast[pointer](nsString("AppleInterfaceStyle")), anyApp)
        if v != nil:
          dark = toNim(cast[ObjcId](v)) == "Dark"
          cfRelease(v)
      elif defined(windows):
        dark = windowsAppsUseDarkMode()
      else:
        when androidApp:
          if javaAvailable():
            let res = javaActivityObj("getResources")
            let conf = javaCallObj(res, "getConfiguration")
            let mode = try: parseInt(javaCall(conf, "uiMode")) except ValueError: 0
            javaRelease(conf, res)
            dark = (mode and 0x30) == 0x20
          else: darkConfigured = -1                     # (too early to ask: again the next time)
        if not dark:
          let gtk = getEnv("GTK_THEME").toLowerAscii
          if "dark" in gtk: dark = true
          else:
            let ini = readSmall(getConfigDir() / "gtk-3.0" / "settings.ini").toLowerAscii
            if "gtk-application-prefer-dark-theme=1" in ini or "gtk-application-prefer-dark-theme=true" in ini:
              dark = true
            else:
              when not androidApp:
                if darkAsk.asking:
                  # (an answer asked for before: taken when it has come)
                  var o = ""
                  var code = 0
                  if not darkAsk.answered(o, code): return darkCache.v
                  dark = code == 0 and "dark" in o
                else:
                  let gs = findExe("gsettings")
                  if gs.len > 0:
                    if darkCache.at < 0:
                      # the first time: waited for (the app's first look follows it)
                      let (o, code) = askShell(quoted(gs) & " get org.gnome.desktop.interface color-scheme")
                      dark = code == 0 and "dark" in o
                    else:
                      # then asked in the background (starting gsettings takes from a few
                      # milliseconds to half a second): the frames go on
                      darkAsk = startAsk(quoted(gs) & " get org.gnome.desktop.interface color-scheme 2>&1")
                      return darkCache.v
    except CatchableError, Defect:
      dark = false
    darkCache = (now, dark)
    dark

proc beepSystem*() =
  ## The system's alert sound (Windows' default beep, NSBeep on macOS, a
  ## tick on iOS, a short tone on Android, the X11 bell on Linux).
  when defined(wasm):
    discard systemCall("beep", "")
    return
  else:
    try:
      when defined(ios):
        let tb = nativeLib("/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox")
        let play = nativeProc[proc (id: uint32) {.cdecl.}](tb, "AudioServicesPlaySystemSound")
        if play != nil: play(1104)
      elif defined(macosx):
        let kit = nativeLib("/System/Library/Frameworks/AppKit.framework/AppKit")
        let beep = nativeProc[proc () {.cdecl.}](kit, "NSBeep")
        if beep != nil: beep()
      elif defined(windows):
        discard MessageBeep(0)
      else:
        when androidApp:
          if javaAvailable():
            if toneGen.isNil:                          # the notification stream, 80%
              toneGen = javaNew("android.media.ToneGenerator", 5, 80)
            if not toneGen.isNil: discard javaCall(toneGen, "startTone", 24, 150)  # TONE_PROP_BEEP
            return
        let x = nativeLib("libX11.so.6", "libX11.so")
        if x == nil: return
        let open = nativeProc[proc (name: cstring): pointer {.cdecl.}](x, "XOpenDisplay")
        let bell = nativeProc[proc (d: pointer; percent: cint): cint {.cdecl.}](x, "XBell")
        let flush = nativeProc[proc (d: pointer): cint {.cdecl.}](x, "XFlush")
        let close = nativeProc[proc (d: pointer): cint {.cdecl.}](x, "XCloseDisplay")
        if open == nil or bell == nil or flush == nil or close == nil: return
        let d = open(nil)
        if d == nil: return
        discard bell(d, 0)
        discard flush(d)
        discard close(d)
    except CatchableError:
      discard

proc userNameRead(): string

var userKept: tuple[made: bool; text: string]

proc userName*(): lent string =
  ## The user's name on this system ("" when there is none, as on Android). (0.99.19) Asked once,
  ## kept.
  {.cast(gcsafe).}:
    if not userKept.made: userKept = (true, userNameRead())
  result = userKept.text

proc userNameRead(): string =
  try:
    when defined(macosx) or defined(ios):
      let fw = nativeLib("/System/Library/Frameworks/Foundation.framework/Foundation")
      let f = nativeProc[proc (): ObjcId {.cdecl.}](fw, "NSUserName")
      if f == nil: "" else: toNim(f())
    elif defined(windows):
      windowsUserName()
    elif androidApp:
      ""
    else:
      let pw = getpwuid(getuid())
      if pw != nil and pw.pw_name != nil: $pw.pw_name
      else: getEnv("USER", getEnv("LOGNAME"))
  except CatchableError:
    ""

when (defined(linux) or defined(macosx) or defined(bsd)) and not (androidApp or defined(ios) or
                                                               defined(wasm)):
  var awake: Process   # (the system's own keeper: systemd-inhibit, caffeinate)

proc keepScreenOn*(on: bool): bool {.discardable.} =
  ## Keeps the screen from dimming and the device from sleeping while `on`
  ## (a presentation, a long job, a download). Android, iOS, Windows, macOS
  ## (caffeinate), Linux (systemd's inhibitor) and web pages (the Wake
  ## Lock); false where the system has none of them. Android (0.99.14): asked on the kit's
  ## thread for such calls (`retroui/offframe`), not in the frame -- true: asked.
  when defined(wasm): return systemCall("wakelock", if on: "1" else: "0") == "1"
  else:
    try:
      when (defined(linux) or defined(macosx) or defined(bsd)) and not (androidApp or defined(ios)):
        if not on:
          if awake != nil:
            awake.terminate()
            discard awake.waitForExit(500)
            awake.close()
            awake = nil
          return true
        if awake != nil and awake.running: return true
        when defined(macosx):
          awake = startProcess("/usr/bin/caffeinate", args = ["-di", "-w", $getCurrentProcessId()])
          return true
        else:
          let exe = findExe("systemd-inhibit")
          if exe.len == 0: return false
          awake = startProcess(exe, args = ["--what=idle:sleep", "--who=" & getAppFilename().extractFilename,
                                            "--why=Kept awake by the app", "--mode=block",
                                            "sleep", "infinity"], options = {poStdErrToStdOut})
          return true
      elif defined(ios):
        let app = objcSend(ObjcId, objcClass("UIApplication"), "sharedApplication")
        objcSend(void, app, "setIdleTimerDisabled:", on)
        result = true
      elif defined(windows):
        const continuous = 0x80000000'u32
        result = SetThreadExecutionState(if on: continuous or 0x2 or 0x1 else: continuous) != 0
      elif androidApp:
        if javaAvailable():
          # (0.99.14: on the kit's thread for such calls -- the UI thread's turn waited for there,
          # 10-40 ms on a phone, not in the frame that asked; true: asked)
          offFrame("system: keepScreenOn", proc () {.gcsafe.} =
            onUiThread:
              let w = javaActivityObj("getWindow")
              discard javaCall(w, if on: "addFlags" else: "clearFlags", 128)  # FLAG_KEEP_SCREEN_ON
              javaRelease(w))
          result = true
    except CatchableError:
      result = false

# ---- what the user asked of the system: less movement, more contrast, larger text --------------

type
  SystemPrefs* = object
    ## What the user set in the system for every app (`systemPrefs`).
    reduceMotion*: bool   ## less movement: no glides or animations
    highContrast*: bool   ## strong contrast
    reduceTransparency*: bool  ## nothing seen through bars and menus (`glassSolid`)
    textScale*: float
      ## the system's text size as the kit's text scale (1: the kit's own, 12 pixels a desktop,
      ## 15 a phone): the size of the system's own apps' text over the kit's, as the person set
      ## it -- iOS's body (17 at the standard size), Android's (16 sp at its font size), a Mac's
      ## (13 points), GNOME's, KDE's, Xfce's or MATE's interface font times its scaling, Windows'
      ## 9 points times its Text size (0.95)
    titleButtons*: TitleButtons
      ## (0.99.47) where a window's minimize, maximize and close buttons are, and which: GNOME's,
      ## Cinnamon's and MATE's setting; none given elsewhere (a unified title bar's, `titleButtons`)

var prefsCache: tuple[at: float; v: SystemPrefs] = (-100.0, SystemPrefs(textScale: 1.0))

proc fontSizeOf*(setting: string): float =
  ## The size in points of a desktop's font setting -- GNOME's and MATE's "'Adwaita Sans 11'",
  ## Xfce's "Sans 10", KDE's "Noto Sans,10,-1,5,400,..." --; 0 when there is none (0.95).
  var s = setting.strip
  if s.len >= 2 and s[0] in {'\'', '"'} and s[^1] == s[0]: s = s[1 .. ^2]
  let comma = s.find(',')
  let num = if comma >= 0: s[comma + 1 .. ^1].split(',')[0].strip
            else: (let sp = s.rfind(' '); if sp >= 0: s[sp + 1 .. ^1] else: "")
  result = try: parseFloat(num) except ValueError: 0.0
  if result < 4 or result > 72: result = 0

proc desktopFontScale*(points: float): float =
  ## A Linux desktop's font of `points` (at 96 pixels an inch, as they are) as the kit's text
  ## scale: over the kit's 12 pixels, a Windows desktop's 9 points -- GNOME's 11 points 1.22,
  ## KDE's 10 1.11; 1 for no size (0.95).
  if points <= 0: 1.0 else: points * 96 / 72 / 12


proc contentSizeScale*(category: string): float =
  ## iOS's text size -- a `UIContentSizeCategory`, "UICTContentSizeCategoryL" -- as the kit's text
  ## scale: the size of iOS's body text at it (14 to 53 points) over the kit's phone text (15),
  ## so an iPhone's text is as big as its own apps' at the size the person chose -- 17 at the
  ## standard size (0.95). 1 for a name it doesn't know.
  const body = [("XS", 14.0), ("S", 15.0), ("M", 16.0), ("L", 17.0), ("XL", 19.0),
                ("XXL", 21.0), ("XXXL", 23.0), ("AccessibilityM", 28.0), ("AccessibilityL", 33.0),
                ("AccessibilityXL", 40.0), ("AccessibilityXXL", 47.0), ("AccessibilityXXXL", 53.0)]
  const prefix = "UICTContentSizeCategory"
  let k = if category.startsWith(prefix): category[prefix.len .. ^1] else: category
  for (n, pt) in body:
    if n == k: return pt / 15.0
  1.0
when not (defined(windows) or defined(macosx) or defined(ios) or defined(wasm) or androidApp):
  var prefsAsk: ShellAsk

  proc linuxDesktop(): string =
    ## (the desktop the app runs on, as its session says: "gnome", "kde", "xfce", "mate"... or "")
    let d = getEnv("XDG_CURRENT_DESKTOP").toLowerAscii
    for (key, name) in [("kde", "kde"), ("xfce", "xfce"), ("mate", "mate"), ("cinnamon", "cinnamon"),
                        ("gnome", "gnome"), ("unity", "gnome"), ("budgie", "gnome"),
                        ("pantheon", "gnome")]:
      if key in d: return name
    ""

  var prefsFiles: seq[string]
  var prefsStamp = -1.0

  proc prefsChanged(): bool =
    ## (0.99.5: the desktop's settings files -- dconf's, KDE's, Xfce's -- changed since it was
    ## last asked, or never asked: asked again only then, no process started every ten seconds
    ## while nothing changes, nothing allocated)
    if prefsFiles.len == 0:
      let base = getEnv("XDG_CONFIG_HOME")
      let c = if base.len > 0: base else: getHomeDir() / ".config"
      prefsFiles = @[c / "dconf" / "user", c / "kdeglobals",
                     c / "xfce4" / "xfconf" / "xfce-perchannel-xml" / "xsettings.xml"]
    var stamp = 0.0
    for f in prefsFiles:
      try:
        if fileExists(f):
          let t = getLastModificationTime(f)
          stamp += float(t.toUnix) + float(t.nanosecond) / 1e9
      except OSError: discard
    result = stamp != prefsStamp
    prefsStamp = stamp

  proc kdeFontScale(): float =
    ## (KDE's interface font -- kdeglobals' [General] font, 10 points when not set -- as a scale)
    let base = getEnv("XDG_CONFIG_HOME")
    let file = (if base.len > 0: base else: getHomeDir() / ".config") / "kdeglobals"
    var general = false
    var points = 10.0
    try:
      for line in lines(file):
        let l = line.strip
        if l.startsWith("["): general = l == "[General]"
        elif general and l.startsWith("font="):
          let p = fontSizeOf(l[5 .. ^1])
          if p > 0: points = p
    except CatchableError: discard
    desktopFontScale(points)

proc prefsOfGnome*(o: string): SystemPrefs =
  ## (gsettings' answers: animations, the text's scale, high contrast, then the desktop's
  ## interface font -- its size times the scale, the text's size, 0.95)
  result.textScale = 1.0
  let l = o.splitLines
  if l.len >= 1: result.reduceMotion = l[0].strip == "false"
  if l.len >= 2: result.textScale = (try: clamp(parseFloat(l[1].strip), 0.5, 3.0) except ValueError: 1.0)
  if l.len >= 3: result.highContrast = l[2].strip == "true"
  if l.len >= 4: result.textScale = clamp(result.textScale * desktopFontScale(fontSizeOf(l[3])), 0.5, 3.0)
  # (0.99.47: the window's buttons)
  if l.len >= 5 and ':' in l[4]: result.titleButtons = titleButtonsOf(l[4])

when defined(windows):
  # (outside the proc: the import library is linked at the module's level)
  proc SystemParametersInfoW(action, uParam: uint32; pv: pointer; winIni: uint32): int32
    {.stdcall, winapi: "user32", importc.}

proc askedPrefs(): SystemPrefs =
  when defined(wasm):
    let a = systemCall("prefs", "").split(' ')
    var p = SystemPrefs(textScale: 1.0)
    if a.len >= 2:
      p.reduceMotion = a[0] == "1"
      p.highContrast = a[1] == "1"
    return p
  else:
    let now = epochTime()
    if now - prefsCache.at < 10: return prefsCache.v
    var p = SystemPrefs(textScale: 1.0)
    try:
      when defined(windows):
        type HighContrast = object
          size, flags: uint32
          scheme: pointer
        var anim: int32 = 1
        if SystemParametersInfoW(0x1042, 0, addr anim, 0) != 0: p.reduceMotion = anim == 0
        var tr: uint32
        var trSize = 4'u32
        if RegGetValueW(0x80000001'u, newWideCString("Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"),
                        newWideCString("EnableTransparency"), 0x10, nil, addr tr, addr trSize) == 0:
          p.reduceTransparency = tr == 0
        var hc = HighContrast(size: uint32(sizeof(HighContrast)))
        if SystemParametersInfoW(0x0042, uint32(sizeof(HighContrast)), addr hc, 0) != 0:
          p.highContrast = (hc.flags and 1) != 0
        var data, size: uint32
        size = 4
        if RegGetValueW(0x80000001'u, newWideCString("Software\\Microsoft\\Accessibility"),
                        newWideCString("TextScaleFactor"), 0x10, nil, addr data, addr size) == 0:
          p.textScale = clamp(data.float / 100, 1.0, 2.25)
      elif defined(ios):
        proc UIAccessibilityIsReduceMotionEnabled(): bool {.importc, cdecl.}
        proc UIAccessibilityDarkerSystemColorsEnabled(): bool {.importc, cdecl.}
        proc UIAccessibilityIsReduceTransparencyEnabled(): bool {.importc, cdecl.}
        p.reduceMotion = UIAccessibilityIsReduceMotionEnabled()
        p.highContrast = UIAccessibilityDarkerSystemColorsEnabled()
        p.reduceTransparency = UIAccessibilityIsReduceTransparencyEnabled()
        # (the text size the person chose in Settings -- Dynamic Type --, 0.95)
        let uiApp = objcSend(ObjcId, objcClass("UIApplication"), "sharedApplication")
        if uiApp != nil:
          p.textScale = contentSizeScale(toNim(objcSend(ObjcId, uiApp, "preferredContentSizeCategory")))
      elif defined(macosx):
        autoreleasePool:
          let ws = objcSend(ObjcId, objcClass("NSWorkspace"), "sharedWorkspace")
          if ws != nil:
            p.reduceMotion = objcSend(bool, ws, "accessibilityDisplayShouldReduceMotion")
            p.highContrast = objcSend(bool, ws, "accessibilityDisplayShouldIncreaseContrast")
            p.reduceTransparency = objcSend(bool, ws, "accessibilityDisplayShouldReduceTransparency")
          # (a Mac's text: its system font's size, 13 points -- the kit's 12 a Windows desktop's,
          # 0.95)
          let size = objcSend(float64, objcClass("NSFont"), "systemFontSize")
          if size >= 8 and size <= 40: p.textScale = size / 12
      elif androidApp:
        if javaAvailable():
          let a = javaStatic("org.retro.RetroSystem", "prefs", jactivity()).split(' ')
          if a.len >= 3:
            p.reduceMotion = a[0] == "1"
            p.highContrast = a[1] == "1"
            p.textScale = (try: clamp(parseFloat(a[2]), 0.5, 3.0) except ValueError: 1.0)
      else:
        # (GNOME's settings, then the desktop's interface font -- GNOME's, MATE's, Xfce's; KDE's
        # is read from its file --, each line there even when one is missing, 0.95)
        if not prefsChanged() and not prefsAsk.asking and prefsCache.at >= 0:
          prefsCache.at = now
          return prefsCache.v
        let desk = linuxDesktop()
        let fontKey = case desk
          of "gnome": "gsettings get org.gnome.desktop.interface font-name"
          of "cinnamon": "gsettings get org.cinnamon.desktop.interface font-name"
          of "mate": "gsettings get org.mate.interface font-name"
          of "xfce": "xfconf-query -c xsettings -p /Gtk/FontName"
          else: "echo"
        let scaleKey = if desk == "cinnamon": "org.cinnamon.desktop.interface" else: "org.gnome.desktop.interface"
        let keys = "exec 2>/dev/null; " &
                   "gsettings get org.gnome.desktop.interface enable-animations || echo; " &
                   "gsettings get " & scaleKey & " text-scaling-factor || echo; " &
                   "gsettings get org.gnome.desktop.a11y.interface high-contrast || echo; " &
                   fontKey & " || echo; " &
                   (case desk
                    of "gnome": "gsettings get org.gnome.desktop.wm.preferences button-layout"
                    of "cinnamon": "gsettings get org.cinnamon.desktop.wm.preferences button-layout"
                    of "mate": "gsettings get org.mate.Marco.general button-layout"
                    else: "echo") & " || echo"
        # (0.99.44: the answers kept with the stamps of the files they come from -- `systemKept`:
        # a start with nothing changed runs no gsettings, 15 ms of it)
        let key = desk & " 2 " & $prefsStamp & "\n"       # (2: the answers' number of lines grew, 0.99.47)
        template keep(o: string) =
          # (0.99.45: a template, not a proc that takes `key` -- its closure's room was made at
          # every call of `askedPrefs`, once a frame, before the ten seconds' answer: 1 allocation a
          # frame in every scene of the bench)
          if systemKept.len > 0:
            try:
              createDir(systemKept.parentDir)
              writeFile(systemKept, key & o)
            except CatchableError, OSError: discard
        if findExe("gsettings").len == 0 and findExe("xfconf-query").len == 0: discard
        elif prefsAsk.asking:
          # (asked before: taken when it has come)
          var o = ""
          var code = 0
          if not prefsAsk.answered(o, code): return prefsCache.v
          p = prefsOfGnome(o)
          keep(o)
        elif prefsCache.at < 0:
          # (the first time: waited for, the app starts with them -- or the kept ones)
          let k = if systemKept.len > 0: (try: readFile(systemKept) except IOError: "") else: ""
          if k.startsWith(key):
            p = prefsOfGnome(k[key.len .. ^1])
          else:
            let o = askShell(keys).output
            p = prefsOfGnome(o)
            keep(o)
        else:
          prefsAsk = startAsk(keys)
          return prefsCache.v
        if desk == "kde": p.textScale = clamp(p.textScale * kdeFontScale(), 0.5, 3.0)
    except CatchableError, Defect:
      discard
    prefsCache = (now, p)
    p

proc systemPrefs*(): SystemPrefs =
  ## The user's settings for every app: less movement, high contrast, less
  ## transparency, larger text -- Windows' and macOS's accessibility
  ## settings, GNOME's, Android's, iOS's, a browser's
  ## (`prefers-reduced-motion`, `prefers-contrast`). Asked at most every 10
  ## seconds; `app` follows them from the start (`smoothScrolling`,
  ## `glassSolid`, `setTextScale`, `followSystemContrast`).
  ## `RETRO_SYSTEM_CONTRAST=1` (or `0`) says high contrast on any system, for
  ## a test or a screenshot.
  result = askedPrefs()
  # (0.99.38: read with nothing allocated -- each frame, `app` asks: Windows' getEnv made a copy)
  if envSet("RETRO_SYSTEM_CONTRAST") and not envIs("RETRO_SYSTEM_CONTRAST", [""]):
    result.highContrast = not envIs("RETRO_SYSTEM_CONTRAST", ["0", "false", "no", "off"])

proc pageLink*(): string =
  ## In a browser (an app made with `retroweb`): what the page's address says after its "#" --
  ## the place in the app it was opened at (a link someone shared, "docs/hig.md"), and where
  ## Back and Forward took it since (read it each frame: it changes with them). "" elsewhere.
  when defined(wasm): systemCall("page.hash", "")
  else: ""

proc pageUrl*(path: string): string =
  ## In a browser: the whole address of `path` beside the page -- another app of the same site
  ## ("atelier/"), a file of the page's own. "" elsewhere.
  when defined(wasm): systemCall("page.url", path)
  else: discard path

proc setPageLink*(link: string; step = true) =
  ## In a browser: `link` after the page's "#", the place the app is at now -- a link to it can
  ## be copied and shared, and the browser's Back comes back to it (`step`; false: the address
  ## changed in place, no step for Back). Nothing elsewhere.
  when defined(wasm): discard systemCall("page.sethash", (if step: "1 " else: "0 ") & link)
  else: discard link

proc openSettings*(kind = ""): bool {.discardable.} =
  ## Opens the system's settings: `kind` "" (the main page), "wifi",
  ## "bluetooth", "display", "sound", "battery", "location", "app" (this
  ## app's page; Android) -- where the system has such a page; 0.99.32: "storage", "memory",
  ## "developer" too (`openSystemSettings`). False when it could not.
  try:
    when androidApp:
      if not javaAvailable(): return false
      if kind == "memory":
        # (Android's memory page, where the system has it -- else its developer options, where
        # "Memory" is)
        let it = javaNew("android.content.Intent")
        if not it.isNil:
          discard javaCall(it, "setClassName", "com.android.settings",
                           "com.android.settings.Settings$MemorySettingsActivity")
          discard javaActivity("startActivity", it)
          let ok = javaError().len == 0
          javaRelease(it)
          if ok: return true
        return openSettings("developer")
      let action = case kind
        of "storage": "android.settings.INTERNAL_STORAGE_SETTINGS"
        of "developer": "android.settings.APPLICATION_DEVELOPMENT_SETTINGS"
        of "wifi": "android.settings.WIFI_SETTINGS"
        of "bluetooth": "android.settings.BLUETOOTH_SETTINGS"
        of "display": "android.settings.DISPLAY_SETTINGS"
        of "sound": "android.settings.SOUND_SETTINGS"
        of "battery": "android.intent.action.POWER_USAGE_SUMMARY"
        of "location": "android.settings.LOCATION_SOURCE_SETTINGS"
        of "app": "android.settings.APPLICATION_DETAILS_SETTINGS"
        else: "android.settings.SETTINGS"
      let intent = javaNew("android.content.Intent", action)
      if intent.isNil: return false
      result = true
      if kind == "app":
        let uri = javaStaticObj("android.net.Uri", "parse", "package:" & javaActivity("getPackageName"))
        discard javaCall(intent, "setData", uri)
        javaRelease(uri)
      discard javaActivity("startActivity", intent)
      result = javaError().len == 0
      javaRelease(intent)
    elif defined(ios):
      result = systemRelays.openUrl("app-settings:")
    elif defined(macosx):
      let pane = case kind
        of "wifi": "com.apple.preference.network"
        of "bluetooth": "com.apple.preferences.Bluetooth"
        of "display": "com.apple.preference.displays"
        of "sound": "com.apple.preference.sound"
        of "battery": "com.apple.preference.battery"
        of "location": "com.apple.preference.security?Privacy_LocationServices"
        of "storage", "memory": "com.apple.settings.Storage"
        else: ""
      result = systemRelays.openUrl("x-apple.systempreferences:" & pane)
    elif defined(windows):
      let page = case kind
        of "wifi": "network-wifi"
        of "bluetooth": "bluetooth"
        of "display": "display"
        of "sound": "sound"
        of "battery": "batterysaver"
        of "location": "privacy-location"
        of "storage": "storagesense"
        of "memory": "about"
        of "developer": "developers"
        of "app": "appsfeatures"
        else: ""
      result = systemRelays.openUrl("ms-settings:" & page)
  except CatchableError:
    result = false

type SystemSettingsPage* = enum
  ## (0.99.32) A page of the system's settings (`openSystemSettings`).
  sspMain = "", sspWifi = "wifi", sspBluetooth = "bluetooth", sspDisplay = "display",
  sspSound = "sound", sspBattery = "battery", sspLocation = "location",
  sspStorage = "storage", sspMemory = "memory", sspDeveloper = "developer",
  sspAppDetails = "app"   ## this app's own page

proc openSystemSettings*(page: SystemSettingsPage): bool {.discardable.} =
  ## (0.99.32) Opens `page` of the system's settings, where it has it (`openSettings`): Android
  ## its pages' intents -- memory: its Memory page where the system has one, else the developer
  ## options --; iOS this app's page always; macOS, Windows their settings' pages. False when it
  ## could not.
  openSettings($page)
