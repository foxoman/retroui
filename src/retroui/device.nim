## The device's features an app reaches past its window: the links it is opened with, one copy of
## it running at a time, the screen lock asked before something private (fingerprint, face or
## PIN), how the device is held and shaken, picture in picture, a foldable's outer screen, drag and
## drop with the app beside it, and purchases in the app.
##
## ```nim
## let link = takeLink()                 # "myapp://song/12": opened by a link (each once)
## if button("Show the Secrets"): discard askUnlock("To show your saved passwords")
## if unlockAnswer() == laOk: showSecrets = true
## if shaken() and undo.canUndo: discard undo.undo()
## ```
##
## Where a system has no such thing the calls say so (false, `laUnavailable`, an empty
## `Motion`): the app offers another way. Building for a phone: `retroapk --links:myapp --pip`,
## `retroios --links:myapp`; a Mac's app: `RETRO_LINKS=myapp sh tools/macapp.sh ...`; Linux and
## Windows: `registerLinks(["myapp"])` once.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, math, atomics]
import threadstart
from std/times import Time, `==`
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
when not compileOption("threads") or defined(ios):
  import std/times     # (epochTime: the inbox looked at without a watcher, a shake)
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import uirelays/services
when not defined(wasm) or compileOption("threads"): from uirelays/input import interruptWaitEvent
import gfx, core, widgets
when not (androidApp or defined(ios) or defined(wasm)): import wholefile
when androidApp or defined(ios) or defined(macosx):
  import native
const linuxDesk = not (androidApp or defined(ios) or defined(macosx) or defined(windows) or defined(wasm))
when androidApp: import offframe   # (0.99.35: the small window's state asked off the frame)
when defined(windows) or linuxDesk:
  import std/[locks, monotimes]
  from std/times import inMicroseconds, `-`
when linuxDesk:
  import iio
  import uirelays/dbus

when defined(windows):
  import std/winlean
when defined(ios):
  {.passL: "-framework LocalAuthentication -framework CoreMotion -framework StoreKit".}
elif defined(macosx):
  {.passL: "-framework LocalAuthentication".}

# ---- links ----------------------------------------------------------------------------------------

when defined(ios):
  proc uirelays_take_link(): cstring {.importc, cdecl.}

when defined(macosx) and not defined(ios):
  var macLinks: seq[string]
  var macHooked = false
  proc onGetUrl(self: ObjcId; cmd: ObjcSel; event, reply: ObjcId) {.cdecl.} =
    ## (the system's "open this link" for the app: its address kept)
    let d = objcSend(ObjcId, event, "paramDescriptorForKeyword:", 0x2d2d2d2d'u32)   # keyDirectObject '----'
    if d != nil:
      let s = objcSend(ObjcId, d, "stringValue")
      if s != nil: macLinks.add $objcSend(cstring, s, "UTF8String")
  proc hookMacLinks() =
    if macHooked: return
    macHooked = true
    proc objc_allocateClassPair(super: pointer; name: cstring; extra: int): pointer {.importc, cdecl.}
    proc objc_registerClassPair(cls: pointer) {.importc, cdecl.}
    proc class_addMethod(cls, name, imp: pointer; types: cstring): bool {.importc, cdecl.}
    try:
      autoreleasePool:
        var cls = cast[pointer](objcClass("RetroLinkTarget"))
        if cls == nil:
          cls = objc_allocateClassPair(cast[pointer](objcClass("NSObject")), "RetroLinkTarget", 0)
          discard class_addMethod(cls, cast[pointer](sel("getUrl:withReply:")), cast[pointer](onGetUrl), "v@:@@")
          objc_registerClassPair(cls)
        let target = objcSend(ObjcId, objcSend(ObjcId, cast[ObjcId](cls), "alloc"), "init")
        let mgr = objcSend(ObjcId, objcClass("NSAppleEventManager"), "sharedAppleEventManager")
        objcSend(void, mgr, "setEventHandler:andSelector:forEventClass:andEventID:", target,
                 sel("getUrl:withReply:"), 0x4755524c'u32, 0x4755524c'u32)          # 'GURL', 'GURL'
    except CatchableError: discard

var
  argsTaken = false
  linkSchemesKnown: seq[string]      # (registerLinks: the schemes whose links the arguments carry)
  inboxPath: string                  # (singleInstance: the folder other copies write to)
  inboxLinks: seq[string]            # (links another copy handed over, not taken yet)
  inboxSeen: Atomic[bool]            # (the watcher found something in the inbox: a frame to read it)
  inboxWatched = false               # (there is a watcher: the system gave it a thread)
  inboxChecked: float                # (without threads: when the inbox was looked at)
  wlToken: string                    # (Wayland: the token a copy started again handed over)

const TokenMark = "\x01xdg-activation:"  # (what a hand-over that is a token starts with)

# ---- the window brought forward -------------------------------------------------------------------

when defined(windows):
  proc EnumWindows(cb: proc (h: pointer; lp: int): int32 {.stdcall.}; lp: int): int32 {.stdcall, winapi: "user32", importc.}
  proc GetWindowThreadProcessId(h: pointer; pid: ptr uint32): uint32 {.stdcall, winapi: "user32", importc.}
  proc IsWindowVisible(h: pointer): int32 {.stdcall, winapi: "user32", importc.}
  proc IsIconic(h: pointer): int32 {.stdcall, winapi: "user32", importc.}
  proc ShowWindow(h: pointer; cmd: int32): int32 {.stdcall, winapi: "user32", importc.}
  proc SetForegroundWindow(h: pointer): int32 {.stdcall, winapi: "user32", importc.}
  proc AllowSetForegroundWindow(pid: uint32): int32 {.stdcall, winapi: "user32", importc.}
  var ownWindows: seq[pointer]
  proc collect(h: pointer; lp: int): int32 {.stdcall.} =
    var pid: uint32
    discard GetWindowThreadProcessId(h, addr pid)
    if int(pid) == lp and IsWindowVisible(h) != 0: ownWindows.add h
    1

elif defined(linux) and not androidApp:
  import std/dynlib
  type XClientMessage = object
    kind: cint
    serial: culong
    sendEvent: cint
    display: pointer
    window: culong
    messageType: culong
    format: cint
    data: array[5, clong]

  proc raiseOnX11(): bool =
    ## (the window whose _NET_WM_PID is this process's: mapped, raised and made active by the
    ## window manager -- _NET_ACTIVE_WINDOW, as a task bar asks it)
    if getEnv("DISPLAY").len == 0: return false
    let lib = loadLib("libX11.so.6")
    if lib == nil: return false
    defer: unloadLib(lib)
    type
      OpenF = proc (name: cstring): pointer {.cdecl.}
      RootF = proc (d: pointer): culong {.cdecl.}
      AtomF = proc (d: pointer; name: cstring; onlyIfExists: cint): culong {.cdecl.}
      PropF = proc (d: pointer; w, prop: culong; offset, length: clong; delete: cint; reqType: culong;
                    actualType: ptr culong; actualFormat: ptr cint; n, after: ptr culong;
                    data: ptr pointer): cint {.cdecl.}
      FreeF = proc (p: pointer): cint {.cdecl.}
      SendF = proc (d: pointer; w: culong; propagate: cint; mask: clong; e: pointer): cint {.cdecl.}
      WinF = proc (d: pointer; w: culong): cint {.cdecl.}
      DispF = proc (d: pointer): cint {.cdecl.}
    let
      xOpen = cast[OpenF](lib.symAddr("XOpenDisplay"))
      xRoot = cast[RootF](lib.symAddr("XDefaultRootWindow"))
      xAtom = cast[AtomF](lib.symAddr("XInternAtom"))
      xProp = cast[PropF](lib.symAddr("XGetWindowProperty"))
      xFree = cast[FreeF](lib.symAddr("XFree"))
      xSend = cast[SendF](lib.symAddr("XSendEvent"))
      xMapRaised = cast[WinF](lib.symAddr("XMapRaised"))
      xFlush = cast[DispF](lib.symAddr("XFlush"))
      xClose = cast[DispF](lib.symAddr("XCloseDisplay"))
    if xOpen == nil or xRoot == nil or xAtom == nil or xProp == nil or xFree == nil or
       xSend == nil or xMapRaised == nil or xFlush == nil or xClose == nil: return false
    let d = xOpen(nil)
    if d == nil: return false
    defer: discard xClose(d)
    let root = xRoot(d)
    proc longs(w, prop, kind: culong): seq[culong] =
      var actual: culong
      var format: cint
      var n, after: culong
      var data: pointer
      if xProp(d, w, prop, 0, 4096, 0, kind, addr actual, addr format, addr n, addr after,
               addr data) == 0 and data != nil:
        if format == 32:
          let a = cast[ptr UncheckedArray[culong]](data)
          for i in 0 ..< int(n): result.add a[i]
        discard xFree(data)
    let me = culong(getCurrentProcessId())
    let pidAtom = xAtom(d, "_NET_WM_PID", 0)
    for w in longs(root, xAtom(d, "_NET_CLIENT_LIST", 0), 33):     # XA_WINDOW
      let pid = longs(w, pidAtom, 6)                                  # XA_CARDINAL
      if pid.len == 0 or pid[0] != me: continue
      discard xMapRaised(d, w)
      var e: array[24, clong]                                        # (an XEvent's room)
      let m = cast[ptr XClientMessage](addr e[0])
      m.kind = 33                                                    # ClientMessage
      m.sendEvent = 1
      m.display = d
      m.window = w
      m.messageType = xAtom(d, "_NET_ACTIVE_WINDOW", 0)
      m.format = 32
      m.data[0] = 2                                                  # (asked as a task bar asks)
      discard xSend(d, root, 0, clong((1 shl 20) or (1 shl 19)), addr e[0])
      result = true
    discard xFlush(d)

proc sharedFolder*(group = ""): string =
  ## (0.99.43) A folder the app shares with its widgets and its extensions -- a home widget's
  ## picture, a share extension's inbox, settings both read. iOS and macOS: the app group
  ## `group`'s container ("group.org.me.app" -- the app and its extensions signed with it:
  ## `retroios --app-group`), "" when the app is not in that group. Android: the app's own data
  ## folder's "shared" (its widgets and share targets run in the app). Elsewhere the same under
  ## the app's data folder. Made when it is not there.
  when defined(ios) or defined(macosx):
    if group.len == 0: return ""
    let fm = objcSend(ObjcId, objcClass("NSFileManager"), "defaultManager")
    if fm == nil: return ""
    let url = objcSend(ObjcId, fm, "containerURLForSecurityApplicationGroupIdentifier:", nsString(group))
    if url == nil: return ""
    result = toNim(objcSend(ObjcId, url, "path"))
  else:
    discard group
    result = dataDir("") / "shared"
  if result.len > 0:
    try: createDir(result) except OSError: discard

proc bringForward*() =
  ## The app's window in front of the others, made whole if it was minimized, and given the
  ## keyboard: what a second copy started does to the first (`singleInstance`), what a link
  ## or a notification that opens the app does. Windows, macOS and X11; on Wayland the window
  ## asks for attention only as its compositor lets it, and phones bring an app forward
  ## themselves.
  when defined(windows):
    ownWindows.setLen(0)
    discard EnumWindows(collect, getCurrentProcessId())
    for h in ownWindows:
      if IsIconic(h) != 0: discard ShowWindow(h, 9)               # SW_RESTORE
      discard SetForegroundWindow(h)
  elif defined(macosx) and not defined(ios):
    try:
      autoreleasePool:
        let app = objcSend(ObjcId, objcClass("NSApplication"), "sharedApplication")
        objcSend(void, app, "unhide:", nil)
        let wins = objcSend(ObjcId, app, "windows")
        for i in 0 ..< objcSend(int, wins, "count"):
          let w = objcSend(ObjcId, wins, "objectAtIndex:", i)
          if objcSend(bool, w, "isMiniaturized"): objcSend(void, w, "deminiaturize:", nil)
        objcSend(void, app, "activateIgnoringOtherApps:", true)
    except CatchableError: discard
  elif defined(linux) and not androidApp:
    # (X11 -- XWayland's windows too; else Wayland's own: with the token a copy started again
    # handed over, or one the window asks for)
    if not raiseOnX11(): discard activateApp(wlToken)
    wlToken = ""
  ui.redraw = true

iterator inboxFiles(dir: string): string =
  ## (the links other copies handed over: listed, not globbed -- Android before 9 has no glob)
  for kind, f in walkDir(dir):
    if kind == pcFile and f.endsWith(".link"): yield f

proc readInbox() {.nimcall.} =
  ## (each frame: what another copy handed over -- links for `takeLink`; an empty one, "come
  ## forward" -- read once the watcher saw it)
  if inboxPath.len == 0: return
  when compileOption("threads"):
    if inboxWatched and not inboxSeen.load: return
    inboxSeen.store(false)
  else:
    if epochTime() - inboxChecked < 0.3: return       # (no watcher: a look now and then)
    inboxChecked = epochTime()
  var any = false
  try:
    for f in inboxFiles(inboxPath):
      let t = readFile(f)
      removeFile(f)
      any = true
      if t.startsWith(TokenMark): wlToken = t[TokenMark.len .. ^1]
      elif t.len > 0: inboxLinks.add t
  except CatchableError: discard
  if any: bringForward()

when compileOption("threads"):
  proc watchInbox(dir: string) {.thread.} =
    ## (a look at the inbox every 0.3 s: the screen's loop woken when something came. 0.99.20: the
    ## folder read only when its time changed -- something came or went --, not three times a
    ## second: reading it made its files' names each time)
    var seenAt: Time
    while true:
      sleep(300)
      let at = try: getLastModificationTime(dir) except CatchableError: Time()
      if at == seenAt: continue
      seenAt = at
      var found = false
      try:
        for f in inboxFiles(dir):
          found = true
          break
      except CatchableError: discard
      if found and not inboxSeen.exchange(true):
        {.cast(gcsafe).}: interruptWaitEvent()

  var inboxWatcher: Thread[string]

proc looksLikeLink(s: string): bool =
  let k = s.find("://")
  if k <= 0: return s.len > 3 and s.find(':') > 1 and s.split(':')[0] in linkSchemesKnown
  for c in s[0 ..< k]:
    if c notin {'a'..'z', 'A'..'Z', '0'..'9', '+', '-', '.'}: return false
  true

proc instanceDir(id: string): string =
  dataDir(if id.len > 0: id else: "") / "instance"

proc takeLink*(): string =
  ## A link the app was opened with -- or that came to it while it ran: a link of its scheme
  ## tapped in a message, a web page, another app (`myapp://song/12`) --, each once, the oldest
  ## first; "" when there is none. Ask each frame (it is cheap).
  when androidApp:
    # (0.99.16: Java asked only when it said a link came -- by reflection there, every frame)
    var asked {.global.}: JavaAsked
    if javaAvailable() and askJava(asked):
      let l = javaStatic("org.retro.RetroDevice", "takeLink")
      if l.len > 0: asked = JavaAsked()         # (one a call: the next asked at once)
      return l
  elif defined(ios):
    $uirelays_take_link()
  else:
    when defined(macosx):
      hookMacLinks()
      if macLinks.len > 0:
        let l = macLinks[0]
        macLinks.delete(0)
        return l
    if not argsTaken:
      # (on Linux and Windows a link comes as the program's argument)
      argsTaken = true
      for a in appArguments():
        if looksLikeLink(a): return a
    # (a second copy started with a link sent it here: `singleInstance`)
    readInbox()
    if inboxLinks.len > 0:
      let l = inboxLinks[0]
      inboxLinks.delete(0)
      return l
    ""

proc singleInstance*(id = ""): bool =
  ## Call it first thing on Linux, Windows or macOS: true when this is the only copy of the app
  ## running (keep going); false when another one runs -- what this one was opened with (a link,
  ## files) has been handed to it, and it is brought forward: quit then. Opening the app again
  ## brings its window back instead of a second one, as the guide asks. True on phones (one copy
  ## always). `id`: the app's own name for it (its data folder's). A first copy that takes
  ## nothing within two seconds -- being killed, hung -- is not waited for: this one runs
  ## (0.99).
  when androidApp or defined(ios) or defined(wasm): return true
  else:
    let dir = instanceDir(id)
    try: createDir(dir)
    except CatchableError: return true
    let pidFile = dir / "pid"
    var other = 0
    try:
      if fileExists(pidFile): other = parseInt(readFile(pidFile).strip)
    except CatchableError: other = 0
    proc alive(pid: int): bool =
      if pid <= 0 or pid == getCurrentProcessId(): return false
      when defined(windows):
        let h = openProcess(0x1000, 0, int32(pid))       # PROCESS_QUERY_LIMITED_INFORMATION
        if h == 0: return false
        var code: int32
        result = getExitCodeProcess(h, code) != 0 and code == 259   # STILL_ACTIVE
        discard closeHandle(h)
      elif defined(linux):
        # (a process of this program, not one ended and not yet reaped -- a zombie -- nor
        # another program given the same number since)
        try:
          let stat = readFile("/proc/" & $pid & "/stat")
          let k = stat.rfind(')')
          if k < 0 or k + 2 >= stat.len or stat[k + 2] in {'Z', 'X'}: return false
          let exe = expandSymlink("/proc/" & $pid & "/exe")
          exe.endsWith(" (deleted)") or exe == getAppFilename() or
            exe.extractFilename == getAppFilename().extractFilename
        except CatchableError: false
      else:
        proc kill(pid, sig: cint): cint {.importc, header: "<signal.h>".}
        kill(cint(pid), 0) == 0
    if alive(other):
      # (another runs: what this one was opened with, to it -- it looks three times a second --,
      # and leave to come forward given to it: the system lets the app in front give it)
      when defined(windows): discard AllowSetForegroundWindow(uint32(other))
      var handed: seq[string]
      proc handOver(n: int; text: string): bool =
        # (written beside, then renamed: the first copy never reads one half written)
        let name = dir / ($getCurrentProcessId() & "-" & $n)
        try:
          writeWhole(name & ".link", text, sync = false)
          handed.add name & ".link"
          true
        except CatchableError: false
      var sent = false
      # (started from a launcher on Wayland: the token it gave this copy to come to the front,
      # for the first copy to come forward with)
      when defined(linux):
        let tok = getEnv("XDG_ACTIVATION_TOKEN")
        if tok.len > 0 and handOver(-2, TokenMark & tok): sent = true
      for i, a in appArguments():
        if handOver(i, if looksLikeLink(a) or not fileExists(a): a else: absolutePath(a)): sent = true
      if not sent: discard handOver(-1, "")       # (nothing to hand over: just come forward)
      # (0.99: the first copy takes what was handed within a moment -- it looks three times a
      # second. One being killed, or hung, takes nothing: after two seconds, or once it is gone,
      # what was handed is taken back and this copy is the one that runs)
      var waited = 0
      while waited < 2000:
        var left = false
        for f in handed:
          if fileExists(f): left = true
        if not left: return false
        if not alive(other): break
        sleep(50)
        waited += 50
      for f in handed:
        try: removeFile(f) except CatchableError: discard
    try: writeFile(pidFile, $getCurrentProcessId())
    except CatchableError: discard
    inboxPath = dir
    try:
      for f in inboxFiles(dir): removeFile(f)    # (a copy's that ended before it was read)
    except CatchableError: discard
    beginFrameHooks.add readInbox
    nameFrameHook(readInbox, "what was shared or opened with the app")   # (0.99.36: the frame report names it)
    when compileOption("threads"): inboxWatched = startThread(inboxWatcher, watchInbox, dir)
    true

proc registerLinks*(schemes: openArray[string]; app = ""): bool {.discardable.} =
  ## Makes this program the one the system opens links of these schemes with (`myapp`:
  ## myapp://anything) -- on Linux a desktop entry and xdg-mime, on Windows the user's classes
  ## in the registry. Once, at the first start, is enough. (Phones and Macs say it in the app's
  ## bundle: `retroapk --links`, `retroios --links`, RETRO_LINKS for tools/macapp.sh.)
  for s in schemes:
    if s notin linkSchemesKnown: linkSchemesKnown.add s
    if s.toLowerAscii notin trustedSchemes: trustedSchemes.add s.toLowerAscii   # (openLink opens them)
  let exe = getAppFilename()
  when defined(windows):
    try:
      for s in schemes:
        # (a scheme is letters, digits, + - . alone: nothing that reads as more of the command)
        if s.len == 0 or not allCharsInSet(s, {'a' .. 'z', 'A' .. 'Z', '0' .. '9', '+', '-', '.'}): continue
        let base = "HKCU\\Software\\Classes\\" & s
        discard execShellCmd("reg add \"" & base & "\" /ve /d \"URL:" & s & "\" /f >nul 2>&1")
        discard execShellCmd("reg add \"" & base & "\" /v \"URL Protocol\" /d \"\" /f >nul 2>&1")
        discard execShellCmd("reg add \"" & base & "\\shell\\open\\command\" /ve /d \"\\\"" & exe &
                             "\\\" \\\"%1\\\"\" /f >nul 2>&1")
      true
    except CatchableError: false
  elif defined(linux) and not androidApp:
    try:
      let name = if app.len > 0: app else: extractFilename(exe)
      let apps = getHomeDir() / ".local" / "share" / "applications"
      createDir(apps)
      var mimes = ""
      for s in schemes: mimes.add "x-scheme-handler/" & s & ";"
      let file = apps / ("retro-" & name.toLowerAscii.replace(' ', '-') & ".desktop")
      writeFile(file, "[Desktop Entry]\nType=Application\nName=" & name & "\nExec=\"" & exe &
                "\" %u\nMimeType=" & mimes & "\nNoDisplay=true\n")
      for s in schemes:
        discard execShellCmd("xdg-mime default " & quoteShell(extractFilename(file)) & " x-scheme-handler/" &
                             s & " >/dev/null 2>&1")
      true
    except CatchableError: false
  else: false

# ---- the screen lock: fingerprint, face or PIN -----------------------------------------------------

type LockAnswer* = enum
  ## What the screen lock said (`unlockAnswer`).
  laNone,         ## not asked
  laAsking,       ## its sheet is up
  laOk,           ## it was the device's owner
  laFailed,       ## it wasn't, or the user let it be (Cancel)
  laUnavailable   ## this device has no lock set, or the system no way to ask

var lockState = laNone

when defined(ios) or (defined(macosx) and not defined(ios)):
  type
    LockBlockDesc = object
      reserved, size: culong
    LockBlock = object
      isa: pointer
      flags, reserved: int32
      invoke: pointer
      descriptor: ptr LockBlockDesc
  var concreteGlobalBlockL {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]
  var lockDesc = LockBlockDesc(size: culong(sizeof(LockBlock)))
  var lockReply {.volatile.}: int     # (0 waiting, 1 ok, 2 failed: from the system's thread)
  proc onLockReply(b: ptr LockBlock; ok: bool; err: ObjcId) {.cdecl.} =
    lockReply = if ok: 1 else: 2
  var lockBlock = LockBlock(flags: 1'i32 shl 28, descriptor: addr lockDesc)

when defined(windows):
  # (0.99.11: Windows Hello -- the face, the fingerprint or the PIN --, Windows' runtime's
  # UserConsentVerifier for the app's window)
  import wincom
  import uirelays/screen
  const
    IidVerifierStatics = guid"af4f3f91-564c-4ddc-b8b5-973447627c65"
    IidVerifierInterop = guid"39e050c3-4e74-441a-8dc0-b81104df949c"
    IidVerifyOp = guid"fd596ffd-2318-558f-9dbe-d21df43764a5"   # (IAsyncOperation<UserConsentVerificationResult>)
    IidAsyncInfo = guid"00000036-0000-0000-c000-000000000046"
  var helloOp: Com

  proc opState(op: Com): int32 =
    ## (an IAsyncOperation's: 0 going, 1 done, 2 cancelled, 3 failed)
    var info: Com
    if op == nil or not op.queryInterface(IidAsyncInfo, info): return 3
    discard info.call(7, proc (this: Com; s: ptr int32): HRESULT {.stdcall, gcsafe.})(info, addr result)
    info.release()

  proc opAnswer(op: Com): int32 =
    ## (a done IAsyncOperation's enum answer)
    result = -1
    discard op.call(8, proc (this: Com; r: ptr int32): HRESULT {.stdcall, gcsafe.})(op, addr result)

  proc helloReady(): bool =
    ## (Windows Hello is set up for this user: asked, two seconds at most)
    var statics, op: Com
    if not winrtFactory("Windows.Security.Credentials.UI.UserConsentVerifier", IidVerifierStatics, statics):
      return false
    discard statics.call(6, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(statics, addr op)
    statics.release()
    if op == nil: return false
    var waited = 0
    while opState(op) == 0 and waited < 2000:
      sleep(5)
      waited += 5
    result = opState(op) == 1 and opAnswer(op) == 0             # (Available)
    op.release()

when linuxDesk:
  # (0.99.59: polkit, the part of a Linux desktop that asks who you are -- its own window, for the
  # password or the fingerprint; the app sees the answer only. It asks for an action the system
  # knows: the packages `retrokit linux` makes install the app's own, `org.retroui.<program>.unlock`)
  var
    lockBus: DBusConn
    lockSerial = 0'u32

  proc unlockAction(): string =
    ## (the app's action; "" where no package of the app's put one)
    var id = ""
    for c in getAppFilename().extractFilename.toLowerAscii:
      if c in {'a'..'z', '0'..'9', '-'}: id.add c
    if id.len == 0: return ""
    for dir in [getEnv("RETRO_POLKIT_ACTIONS"), "/usr/share/polkit-1/actions", "/usr/local/share/polkit-1/actions"]:
      if dir.len > 0 and fileExists(dir / "org.retroui." & id & ".policy"): return "org.retroui." & id & ".unlock"

  proc systemBus(): DBusConn =
    if lockBus == nil or lockBus.fd < 0:
      lockBus = connectBus(getEnv("DBUS_SYSTEM_BUS_ADDRESS", "unix:path=/run/dbus/system_bus_socket"))
    lockBus

  proc askPolkit(action: string): bool =
    let bus = systemBus()
    if bus == nil: return false
    # (((sa{sv}) subject, s action, a{ss} details, u flags: 1 the user may be asked, s to cancel by)
    var w: DBusWriter
    w.struct()
    w.str("system-bus-name")
    let props = w.beginArray(8)
    w.struct()
    w.str("name")
    w.variantStr(bus.uniqueName)
    w.endArray(props)
    w.str(action)
    w.endArray(w.beginArray(8))
    w.u32(1)
    w.str("")
    lockSerial = bus.call("org.freedesktop.PolicyKit1", "/org/freedesktop/PolicyKit1/Authority",
      "org.freedesktop.PolicyKit1.Authority", "CheckAuthorization", "(sa{sv})sa{ss}us", w.buf)
    lockSerial != 0

  proc polkitAnswer(): LockAnswer =
    ## (what came, without waiting)
    if lockBus == nil or lockBus.fd < 0: return laUnavailable
    result = laAsking
    for m in lockBus.receive():
      if m.replySerial != lockSerial or m.kind notin {dkMethodReturn, dkError}: continue
      if m.kind == dkError: return laUnavailable      # (no polkit, no such action, no window to ask in)
      var r = m.reader
      r.align(8)
      let (yes, challenge) = (r.boolean(), r.boolean())
      # (a challenge left: nothing there could ask -- no desktop's agent)
      return if r.bad: laUnavailable elif yes: laOk elif challenge: laUnavailable else: laFailed
    if lockBus.fd < 0: result = laUnavailable

proc canUnlock*(): bool =
  ## The device can ask its owner -- a screen lock is set (a fingerprint, a face, a PIN). On Linux
  ## (0.99.59) the desktop asks for the user's password (polkit), for an app installed by its
  ## package (`retrokit linux`'s .deb, .rpm); in a page (0.99.59) the browser asks for the
  ## device's own unlock, over https.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroDevice", "lockAvailable", jactivity()) == "1"
  elif defined(ios) or defined(macosx):
    try:
      autoreleasePool:
        let ctx = objcSend(ObjcId, objcSend(ObjcId, objcClass("LAContext"), "alloc"), "init")
        if ctx == nil: return false
        result = objcSend(bool, ctx, "canEvaluatePolicy:error:", 2, nil)   # deviceOwnerAuthentication
        objcSend(void, ctx, "release")
    except CatchableError: result = false
  elif defined(windows): helloReady()
  elif defined(wasm): systemCall("unlock.can", "") == "1"
  else: unlockAction().len > 0 and systemBus() != nil

proc askUnlock*(reason: string; title = "Confirm it is you"): bool {.discardable.} =
  ## Asks the device's owner to prove it is them, with the system's own sheet -- a fingerprint, a
  ## face, or the PIN or pattern of the screen lock -- before something private is shown or done
  ## (`reason` says what: "To show your saved passwords"). `unlockAnswer` tells how it went.
  ## On Android 9 and later it is the system's biometric sheet (the PIN beside the fingerprint
  ## from Android 10), before that -- or with no fingerprint or face set up -- the screen lock's
  ## page; on iOS and macOS the fingerprint or the face, with the passcode; on Windows 10 and 11
  ## (0.99.11) Windows Hello's -- the face, the fingerprint or the PIN -- over the app's window;
  ## on Linux (0.99.59) the desktop's window for the user's password or fingerprint (polkit; its
  ## words are the package's, not `reason`); in a page the browser's, which makes a passkey the
  ## first time and must be asked from a click.
  ## False when it can't be asked here (no lock set, a Linux program run without its package):
  ## offer the app's own password.
  lockState = laAsking
  when androidApp:
    if javaAvailable() and javaStatic("org.retro.RetroDevice", "askLock", jactivity(), title, reason) == "1":
      return true
  elif defined(ios) or defined(macosx):
    try:
      lockReply = 0
      lockBlock.isa = addr concreteGlobalBlockL
      lockBlock.invoke = cast[pointer](onLockReply)
      autoreleasePool:
        let ctx = objcSend(ObjcId, objcSend(ObjcId, objcClass("LAContext"), "alloc"), "init")
        if ctx != nil:
          objcSend(void, ctx, "evaluatePolicy:localizedReason:reply:", 2, nsString(reason),
                   cast[pointer](addr lockBlock))
          return true
    except CatchableError: discard
  elif defined(windows):
    var interop: Com
    let (kind, _, hwnd) = if windowRelays.nativeWindow != nil: windowRelays.nativeWindow()
                          else: ("", nil, nil)
    if kind == "win32" and
       winrtFactory("Windows.Security.Credentials.UI.UserConsentVerifier", IidVerifierInterop, interop):
      helloOp.release()
      helloOp = nil
      let msg = hstring(reason)
      var iid = IidVerifyOp
      discard interop.call(6, proc (this: Com; w: pointer; m: pointer; iid: ptr wincom.Guid; r: ptr Com): HRESULT
                             {.stdcall, gcsafe.})(interop, hwnd, msg, addr iid, addr helloOp)
      freeHstring(msg)
      interop.release()
      if helloOp != nil: return true
  elif defined(wasm):
    if systemCall("unlock.ask", title & "\t" & reason) == "1": return true
  else:
    let action = unlockAction()
    if action.len > 0 and askPolkit(action): return true
  lockState = laUnavailable
  false

proc unlockAnswer*(): LockAnswer =
  ## What the screen lock asked by `askUnlock` said: `laAsking` while its sheet is up, then
  ## `laOk` or `laFailed` (each frame until it is asked again).
  if lockState == laAsking:
    when androidApp:
      case javaStatic("org.retro.RetroDevice", "lockResult")
      of "2": lockState = laOk
      of "3": lockState = laFailed
      of "4": lockState = laUnavailable
      else: discard
    elif defined(ios) or defined(macosx):
      if lockReply == 1: lockState = laOk
      elif lockReply == 2: lockState = laFailed
    elif defined(windows):
      let st = opState(helloOp)
      if st != 0:
        # (Verified 0; no device, not set up, not allowed: none here; busy, too many tries, Cancel)
        let a = if st == 1: opAnswer(helloOp) else: 6
        lockState = if a == 0: laOk elif a in 1 .. 3: laUnavailable else: laFailed
        helloOp.release()
        helloOp = nil
    elif defined(wasm):
      case systemCall("unlock.state", "")
      of "ok": lockState = laOk
      of "failed": lockState = laFailed
      of "none": lockState = laUnavailable
      else: discard
    else: lockState = polkitAnswer()
    if lockState == laAsking: wakeIn(100)
  lockState

# ---- motion ----------------------------------------------------------------------------------------

type Motion* = object
  ## How the device is held and moved (`motion`).
  ok*: bool                   ## the device has the sensors and they are on
  tiltX*, tiltY*: float       ## leaning left (-1) or right (1); back (-1) or forward (1), flat 0
  gravity*: array[3, float]   ## the pull of gravity on it (m/s²), x right, y up, z out of the screen
  jolt*: array[3, float]      ## how it is pushed now, gravity taken away (m/s²)

var
  motionOn = false
  shakeSeen = 0.0
  lastShakeAt = 0.0

when defined(ios):
  var motionManager: ObjcId

when defined(windows) or linuxDesk:
  # (0.99.59: a desktop's accelerometer -- a tablet's, a folding laptop's --, read by a thread of its
  # own while `startMotion` has it on: the sensor may take some milliseconds to answer, and a shake
  # is seen while the app draws nothing, as a phone's is)
  when defined(windows):
    const IidAccelerometerStatics = guid"a5e28b74-5a87-4a2d-becc-0f906ea061dd"
    var accel: Com

    proc findAccel(): bool =
      if accel != nil: return true
      var statics: Com
      if not winrtFactory("Windows.Devices.Sensors.Accelerometer", IidAccelerometerStatics, statics): return false
      discard statics.call(6, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(statics, addr accel)
      statics.release()
      accel != nil

    proc readAccel(v: var array[3, float]): bool =
      ## (as Android's: m/s², the pull as the sensor feels it -- Windows' is in g, the other way round)
      coInit()
      var r: Com
      if not succeeded(accel.call(6, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(accel, addr r)) or
         r == nil: return false
      for i in 0 .. 2:
        discard r.call(7 + i, proc (this: Com; v: ptr float): HRESULT {.stdcall, gcsafe.})(r, addr v[i])
        v[i] *= -9.81
      r.release()
      true
  else:
    var accel: IioAxes

    proc findAccel(): bool =
      if not accel.there: accel = findAxes("accel")
      accel.there

    proc readAccel(v: var array[3, float]): bool = accel.read(v)

  type Moved = object
    pull, push: array[3, float]
    any: bool
    shakes: int
  var
    moved: Moved                      # (under movedLock)
    movedLock: Lock
    movedThread: Thread[void]
    movedMade, movedRuns: bool
    movedStop: Atomic[bool]
    shakesSeen = 0

  proc watchMotion() {.thread.} =
    {.cast(gcsafe).}:
      var m: Moved
      var last = getMonoTime()
      var joltAt = last
      var jolts = 0
      while not movedStop.load:
        var v: array[3, float]
        if readAccel(v):
          let now = getMonoTime()
          # (the pull is what stays, the push what comes and goes: a quarter of a second apart)
          let k = if m.any: 1.0 - exp(-float((now - last).inMicroseconds) / 250_000) else: 1.0
          last = now
          var f = 0.0
          for i in 0 .. 2:
            m.pull[i] += (v[i] - m.pull[i]) * k
            m.push[i] = v[i] - m.pull[i]
            f += m.push[i] * m.push[i]
          m.any = true
          # (a shake: three hard jolts within a second, as on a phone)
          var shook = false
          if f > 12.0 * 12.0:
            if (now - joltAt).inMicroseconds > 1_000_000: jolts = 0
            joltAt = now
            inc jolts
            shook = jolts >= 3
          if shook:
            jolts = 0
            inc m.shakes
          withLock movedLock: moved = m
          if shook: interruptWaitEvent()
        sleep(33)

when androidApp or defined(wasm):
  proc takeMoved(m: var Motion; text: string) =
    ## ("gx gy gz jx jy jz lastShakeMs": Java's and the page's words)
    # (axes: x right, y up, z out of the screen -- gravity's pull as the sensor feels it)
    let v = text.splitWhitespace
    if v.len < 7: return
    try:
      for k in 0 .. 2:
        m.gravity[k] = parseFloat(v[k])
        m.jolt[k] = parseFloat(v[3 + k])
      let at = parseFloat(v[6]) / 1000
      if at > lastShakeAt:
        lastShakeAt = at
        shakeSeen = at
      m.ok = true
    except ValueError: discard

proc startMotion*(): bool {.discardable.} =
  ## Turns the motion sensors on (they use a little power: turn them off with `stopMotion` when
  ## the app no longer needs them); false when the device has none. A phone or tablet; 0.99.59: a
  ## page on one (iOS asks the user, from a tap), and a laptop or tablet with Windows or Linux
  ## that has an accelerometer.
  if motionOn: return true
  when androidApp:
    motionOn = javaAvailable() and javaStatic("org.retro.RetroDevice", "startMotion", jactivity()) == "1"
  elif defined(ios):
    try:
      if motionManager == nil:
        motionManager = objcSend(ObjcId, objcSend(ObjcId, objcClass("CMMotionManager"), "alloc"), "init")
      if motionManager != nil and objcSend(bool, motionManager, "isDeviceMotionAvailable"):
        objcSend(void, motionManager, "setDeviceMotionUpdateInterval:", 1.0 / 30.0)
        objcSend(void, motionManager, "startDeviceMotionUpdates")
        motionOn = true
    except CatchableError: discard
  elif defined(wasm): motionOn = systemCall("motion.start", "") == "1"
  elif defined(windows) or linuxDesk:
    motionOn = findAccel()
    if motionOn:
      if not movedMade: initLock(movedLock)
      movedMade = true
      if movedRuns: joinThread(movedThread)          # (the last one, told to stop: some milliseconds)
      moved = Moved()
      shakesSeen = 0
      movedStop.store(false)
      movedRuns = startThread(movedThread, watchMotion)
      motionOn = movedRuns
  motionOn

proc stopMotion*() =
  ## Turns the motion sensors off.
  if not motionOn: return
  motionOn = false
  when androidApp:
    discard javaStatic("org.retro.RetroDevice", "stopMotion")
  elif defined(ios):
    if motionManager != nil: objcSend(void, motionManager, "stopDeviceMotionUpdates")
  elif defined(wasm): discard systemCall("motion.stop", "")
  elif defined(windows) or linuxDesk: movedStop.store(true)

proc motion*(): Motion =
  ## How the device is held and pushed now (`startMotion` first). `ok` false where there is no
  ## way to tell (a desktop).
  if not motionOn: return
  when androidApp:
    result.takeMoved(javaStatic("org.retro.RetroDevice", "motion"))
  elif defined(ios):
    try:
      let m = objcSend(ObjcId, motionManager, "deviceMotion")
      if m != nil:
        type V3 {.bycopy.} = object
          x, y, z: float
        let g = objcSend(V3, m, "gravity")
        let a = objcSend(V3, m, "userAcceleration")
        # (iOS's in g, the other way round: as Android's)
        result.gravity = [-g.x * 9.81, -g.y * 9.81, -g.z * 9.81]
        result.jolt = [a.x * 9.81, a.y * 9.81, a.z * 9.81]
        result.ok = true
        let f = sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
        if f > 1.4 and epochTime() - lastShakeAt > 1.0:
          lastShakeAt = epochTime()
          shakeSeen = lastShakeAt
    except CatchableError: discard
  elif defined(wasm): result.takeMoved(systemCall("motion", ""))
  elif defined(windows) or linuxDesk:
    var m: Moved
    withLock movedLock: m = moved
    result.ok = m.any
    result.gravity = m.pull
    result.jolt = m.push
    if m.shakes != shakesSeen:
      shakesSeen = m.shakes
      shakeSeen = 1
  if result.ok:
    result.tiltX = clamp(-result.gravity[0] / 9.81, -1.0, 1.0)
    result.tiltY = clamp(result.gravity[1] / 9.81, -1.0, 1.0)

proc shaken*(): bool =
  ## The device was shaken since this was asked last -- shake to undo, as phones do (offer it
  ## with a question: "Undo Typing?"). Turns the sensors on the first time.
  if not motionOn: discard startMotion()
  discard motion()
  if shakeSeen > 0:
    shakeSeen = 0
    return true
  false

# ---- picture in picture ----------------------------------------------------------------------------

when not (androidApp or defined(ios) or defined(wasm)):
  # (0.99.11: a desktop's small window -- the app's own, made small, floating over the others in
  # the screen's corner: retroui/floating)
  import floating {.all.}   # (desktopFrame, desktopMove: the window's frame, as the kit's own)
  var
    pipOn = false
    pipTurns = 0
    pipBefore: tuple[x, y, w, h: int]   # (its frame as it was: back exactly there, 0.99.12)

  proc leavePip() =
    pipOn = false
    inc pipTurns
    discard setFloatingWindow(false)
    discard desktopMove(pipBefore.x, pipBefore.y, pipBefore.w, pipBefore.h)
    invalidate()

  proc pipFrame() {.nimcall.} =
    ## (the small window: a double click on it, or Esc, brings the app's window back)
    if pipOn and ((ui.pressed and ui.clicks >= 2) or keyHit(KeyEsc)): leavePip()
  endFrameHooks.add pipFrame

when defined(ios):
  import apple_ios   # (0.99.12: picture in picture, drag and drop with other apps)

proc pictureInPicture*(aspectW = 0; aspectH = 0): bool {.discardable.} =
  ## The app goes on in a small window over the others -- a video, a call, a timer keep showing
  ## while the user is elsewhere (Android 7 and later, an APK made with `retroapk --pip`). False
  ## where it can't: then `minimizeApp` is the nearest. `aspectW`:`aspectH` (0.99): its shape (a
  ## film's 16:9; Android 8 and later). Windows, macOS and X11 (0.99.11): the app's window made a
  ## quarter of the screen wide, without its frame, kept over the others in the screen's lower
  ## right corner; dragged where the app has no control; a double click on it or Esc brings it
  ## back as it was (`pipChanged`, `inPictureInPicture` as on Android). iOS 15 and later
  ## (0.99.12): the system's small window showing the app's frames as drawn -- the middle of them
  ## of the shape asked for, the window's own buttons (no time line) --, on in the background (on
  ## the CPU there: the GPU's again as the app comes back). A page (0.99.59; Chrome, Edge,
  ## Safari -- from a click): the browser's small window, its frames as drawn, on while its
  ## tab is out of sight; closed by the user.
  when androidApp:
    if not javaAvailable(): return false
    if aspectW > 0 and aspectH > 0:
      discard javaStatic("org.retro.RetroDevice", "setAutoPip", jactivity(), "", $aspectW, $aspectH)
    javaStatic("org.retro.RetroDevice", "enterPip", jactivity()) == "1"
  elif defined(ios): iosPipStart(aspectW, aspectH)
  elif defined(wasm): systemCall("pip.start", $aspectW & " " & $aspectH) == "1"
  else:
    if pipOn: return true
    let p = floatingPlace()
    if p.screenW <= 0: return false               # (Wayland: where the window is is not told)
    let k = max(1, pxScale)
    pipBefore = desktopFrame()
    let w = max(160 * k, p.screenW div 4) div k
    let h = if aspectW > 0 and aspectH > 0: w * aspectH div aspectW else: w * max(1, ui.h) div max(1, ui.w)
    if not setFloatingWindow(true, clear = false): return false
    setFloatingSize(w, h)
    moveFloatingWindow(p.screenW - (w + 24) * k, p.screenH - (h + 72) * k)
    pipOn = true
    inc pipTurns
    invalidate()
    true

proc isTv*(): bool =
  ## The app runs on a TV -- Android TV, a box with its launcher (0.99.1): a remote's arrows, a
  ## room's distance. The kit moves the focus with the arrows there by itself (`arrowFocus`).
  when androidApp: systemCall("tv.is", "") == "1"
  else: false

proc setAutoPip*(on: bool; aspectW = 16; aspectH = 9) =
  ## While `on`, the app goes into its small window by itself as the user leaves it -- Home, the
  ## recent apps -- as a video app does while it plays (0.99; Android 8 and later, an APK made
  ## with `retroapk --pip`; iOS 15 and later, 0.99.12): its shape `aspectW`:`aspectH`. Off again
  ## when nothing plays.
  when androidApp:
    if javaAvailable():
      discard javaStatic("org.retro.RetroDevice", "setAutoPip", jactivity(), (if on: "1" else: "0"),
                         $aspectW, $aspectH)
  elif defined(ios): iosPipAuto(on, aspectW, aspectH)
  else: discard (on, aspectW, aspectH)

var pipSeen = 0
when androidApp:
  var
    pipAsk, pipEvAsk: JavaAsked    # (0.99.18: Java asked again only when it said something came)
    pipNowKept = false
    pipEvKept = 0
    pipNowAsk, pipEvKeptAsk: KeptAsk     # (0.99.35: asked off the frame, kept)
    pipAnswer, pipEvAnswer: string
  proc askPip(): string {.nimcall, gcsafe.} =
    {.cast(gcsafe).}: javaStatic("org.retro.RetroDevice", "inPip", jactivity())
  proc askPipEvents(): string {.nimcall, gcsafe.} =
    {.cast(gcsafe).}: javaStatic("org.retro.RetroDevice", "pipEvents")

proc pipChanged*(): bool =
  ## The app went into its small window, or came out of it, since this was last asked (0.99):
  ## `inPictureInPicture` says which -- its video alone in it, the controls back out of it.
  when androidApp:
    if not javaAvailable(): return false
    # (0.99.35: asked off the frame -- its answer kept, taken when it came)
    if keptAsk(addr pipEvKeptAsk, 10_000, askPipEvents, pipEvAnswer, due = askJava(pipEvAsk, 10_000),
               name = "system: the small window's events"):
      let e = pipEvAnswer.split('\t')
      pipEvKept = try: parseInt(e[0]) except ValueError: 0
    result = pipEvKept != pipSeen
    pipSeen = pipEvKept
  elif defined(wasm):
    let turns = try: parseInt(systemCall("pip.turns", "")) except ValueError: 0
    result = turns != pipSeen
    pipSeen = turns
  else:
    result = pipTurns != pipSeen
    pipSeen = pipTurns

proc inPictureInPicture*(): bool =
  ## The app is in its small window over the others now: show its video alone, no controls.
  ## (0.99.18, Android) The answer kept, asked of Java again when the system says the small window
  ## came or went (its own notice), every 10 seconds besides -- a frame's ask was 0.7 to 2.7 ms of
  ## Ramsa TV's player frames (0.99.34: once 12.7 on a TV box: every 2 seconds, as before, was
  ## too often for a notice that comes anyway).
  when androidApp:
    if not javaAvailable(): return false
    if keptAsk(addr pipNowAsk, 10_000, askPip, pipAnswer, due = askJava(pipAsk, 10_000),
               name = "system: in the small window"):
      pipNowKept = pipAnswer == "1"
    pipNowKept
  elif defined(ios): iosPipOn()
  elif defined(wasm): systemCall("pip.on", "") == "1"
  else: pipOn

# ---- a foldable's outer screen (0.99.56) --------------------------------------------------------------

type OuterScreen* = enum
  ## (0.99.56) A foldable's outer screen for the app, the phone open (`outerScreen`).
  ouNone,       ## none, or none an app may have: every phone that does not fold, an iPhone Duo
  ouNotNow,     ## not now: the phone shut, another app on it
  ouReady,      ## `showOnOuterScreen` puts the app on it
  ouShown       ## the app is on it

when androidApp:
  var
    outerNow = ouNone
    outerAsked: JavaAsked

proc outerScreen*(): OuterScreen =
  ## Whether the app can be on the screen outside of a foldable that is open -- a selfie with the good
  ## cameras, the picture seen by who is in it --, or is there now. Android's window extensions say it
  ## (a Pixel Fold's, a Galaxy Z Fold's); `ouNone` elsewhere.
  when androidApp:
    if askJava(outerAsked, 10_000):
      outerNow = (try: OuterScreen(clamp(parseInt(systemCall("fold.outer", "")), 0, 3)) except ValueError: ouNone)
    outerNow
  else: ouNone

proc showOnOuterScreen*(on = true): bool {.discardable.} =
  ## The app moved to the outer screen (`outerScreen` is `ouReady`), or back (`on` false): Android asks
  ## the person to turn the phone over, the window takes that screen's size, and `outerScreen` is
  ## `ouShown` while it is there. False when it can't.
  ##
  ## ```nim
  ## if outerScreen() == ouReady and button("&Selfie with the Good Cameras"): showOnOuterScreen()
  ## if outerScreen() == ouShown and button("&Back Inside"): showOnOuterScreen(false)
  ## ```
  when androidApp: systemCall("fold.outerOn", if on: "1" else: "0") == "1"
  else: false

# ---- drag and drop with other apps (Android) ---------------------------------------------------------

proc dragToApps*(paths: openArray[string]; text = ""): bool {.discardable.} =
  ## Starts dragging `paths` (files of the app's) or `text` out to another app -- the one beside it
  ## in split screen, a small window --, from where the finger is (Android 7 and later; call it
  ## when a drag starts: `lifted`). On desktops a drag of the kit's (`startDrag` with `files`)
  ## already goes out of the window by itself; there (0.99.11) this is the system's drag of
  ## `paths` too, while the button is down -- true when another app took them (no `text`). iOS
  ## (0.99.12): the system lifts a drag itself, with its long press -- this offers what it lifts,
  ## so call it as the finger comes down on what may be dragged (`pressed`), not at `lifted`.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroDevice", "dragOut", jactivity(), paths.join("\n"), text) == "1"
  elif defined(ios): iosDragOffer(paths, text)
  else:
    discard text
    startFileDragOut(paths) in {drCopied, drMoved}

when androidApp:
  # (a drag of the kit's files -- `fileDragSource`, `dragFilesOut` -- goes out to the app beside it)
  fileDragRelays.dragOut = proc (paths: seq[string]; move, backInside: bool): DragOutResult {.nimcall.} =
    if dragToApps(paths): drCopied else: drNone
  fingerDragOut = true

type AppDrop* = object
  ## What another app dropped on this one (`droppedFromApps`).
  files*: seq[string]     ## copies of its files, in the app's cache
  texts*: seq[string]
  at*: Point              ## where (logical pixels)

proc droppedFromApps*(): AppDrop =
  ## What another app (beside it in split screen) dropped on this one this frame: files copied
  ## in, or text. (Desktops' file managers: `droppedFiles`.) iOS (0.99.12): its files copied into
  ## the app's temporary folder ("dropped"); taken once the app has asked for them a first time.
  when defined(ios):
    let d = iosDropTake()
    if d.files.len + d.texts.len == 0: return
    result.files = d.files
    result.texts = d.texts
    result.at = Point(x: int(d.x) * 100 div max(1, uiScale()), y: int(d.y) * 100 div max(1, uiScale()))
    ui.redraw = true
  when androidApp:
    var asked {.global.}: JavaAsked
    if not javaAvailable() or not askJava(asked): return        # (0.99.63: asked when something came, not in every frame)
    let t = javaStatic("org.retro.RetroDevice", "takeDrop")
    if t.len == 0: return
    let lines = t.split('\n')
    let xy = lines[0].splitWhitespace
    if xy.len == 2:
      try: result.at = Point(x: parseInt(xy[0]) * 100 div max(1, uiScale()), y: parseInt(xy[1]) * 100 div max(1, uiScale()))
      except ValueError: discard
    for l in lines[1 .. ^1]:
      if l.len < 2: continue
      if l[0] == 'f': result.files.add l[1 .. ^1]
      elif l[0] == 't': result.texts.add l[1 .. ^1].replace('\x01', '\n')
    ui.redraw = true

# ---- purchases in the app ---------------------------------------------------------------------------

type
  StoreState* = enum
    ## How the store is (`storeStart`).
    ssNone,         ## not started
    ssConnecting,
    ssReady,
    ssUnavailable   ## no store here: no billing library in the APK, a desktop

  StoreEventKind* = enum
    ## What came from the store (`storeEvent`).
    seNone,
    seProduct,      ## a product asked for (`storeProducts`): `product`
    sePurchase,     ## a purchase -- made now, or owned from before (`storeOwned`): `purchase`
    seError         ## the store said no (`code`)

  Product* = object
    ## A product of the store (as the developer set it up there).
    id*, title*, price*, description*: string

  Purchase* = object
    ## A purchase: give what was bought once `state` is 1 (paid), then `storeFinish` it.
    token*: string
    products*: seq[string]
    state*: int             ## 1 paid, 2 pending (paid later: cash, a card being checked)
    orderId*: string

  StoreEvent* = object
    case kind*: StoreEventKind
    of seProduct: product*: Product
    of sePurchase: purchase*: Purchase
    of seError: code*: int
    of seNone: discard

when defined(ios):
  # (StoreKit: an object of the kit's own the store calls back -- products found, purchases
  # changed --, what it says kept as events; the products and the purchases by their ids)
  var
    storeEvents: seq[StoreEvent]
    storeObserver: ObjcId
    skProducts: seq[(string, ObjcId)]
    skTransactions: seq[(string, ObjcId)]
    skRequests: seq[ObjcId]
  proc objc_allocateClassPair(super: pointer; name: cstring; extra: int): pointer {.importc, cdecl.}
  proc objc_registerClassPair(cls: pointer) {.importc, cdecl.}
  proc class_addMethod(cls, name, imp: pointer; types: cstring): bool {.importc, cdecl.}
  proc objc_retain(o: ObjcId): ObjcId {.importc, cdecl.}

  proc strOf(o: ObjcId): string =
    if o == nil: "" else: $objcSend(cstring, o, "UTF8String")

  proc onProducts(self: ObjcId; cmd: ObjcSel; req, resp: ObjcId) {.cdecl.} =
    let list = objcSend(ObjcId, resp, "products")
    let n = objcSend(int, list, "count")
    for i in 0 ..< n:
      let p = objcSend(ObjcId, list, "objectAtIndex:", i)
      discard objc_retain(p)
      let id = strOf(objcSend(ObjcId, p, "productIdentifier"))
      let f = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSNumberFormatter"), "alloc"), "init")
      objcSend(void, f, "setNumberStyle:", 2)                     # (currency)
      objcSend(void, f, "setLocale:", objcSend(ObjcId, p, "priceLocale"))
      let price = strOf(objcSend(ObjcId, f, "stringFromNumber:", objcSend(ObjcId, p, "price")))
      skProducts.add (id, p)
      storeEvents.add StoreEvent(kind: seProduct, product: Product(id: id,
        title: strOf(objcSend(ObjcId, p, "localizedTitle")), price: price,
        description: strOf(objcSend(ObjcId, p, "localizedDescription"))))
    ui.redraw = true

  proc onTransactions(self: ObjcId; cmd: ObjcSel; queue, list: ObjcId) {.cdecl.} =
    let n = objcSend(int, list, "count")
    for i in 0 ..< n:
      let t = objcSend(ObjcId, list, "objectAtIndex:", i)
      let state = objcSend(int, t, "transactionState")   # 0 buying, 1 bought, 2 failed, 3 restored, 4 deferred
      let pid = strOf(objcSend(ObjcId, objcSend(ObjcId, t, "payment"), "productIdentifier"))
      let tid = strOf(objcSend(ObjcId, t, "transactionIdentifier"))
      case state
      of 1, 3, 4:
        discard objc_retain(t)
        skTransactions.add (tid, t)
        storeEvents.add StoreEvent(kind: sePurchase, purchase: Purchase(token: tid, products: @[pid],
                                   state: (if state == 4: 2 else: 1), orderId: tid))
      of 2:
        storeEvents.add StoreEvent(kind: seError, code: 1)
        objcSend(void, queue, "finishTransaction:", t)
      else: discard
    ui.redraw = true

  proc onFail(self: ObjcId; cmd: ObjcSel; req, err: ObjcId) {.cdecl.} =
    storeEvents.add StoreEvent(kind: seError, code: 2)

proc storeStart*(): StoreState {.discardable.} =
  ## Connects to the system's store (Google Play: the app brings the Play Billing library with
  ## `retroapk --java`, the kit reaches it by name; the App Store: StoreKit). Ask again until
  ## `ssReady`.
  when defined(ios):
    try:
      if storeObserver == nil:
        var cls = cast[pointer](objcClass("RetroStoreObserver"))
        if cls == nil:
          cls = objc_allocateClassPair(cast[pointer](objcClass("NSObject")), "RetroStoreObserver", 0)
          discard class_addMethod(cls, cast[pointer](sel("productsRequest:didReceiveResponse:")),
                                  cast[pointer](onProducts), "v@:@@")
          discard class_addMethod(cls, cast[pointer](sel("paymentQueue:updatedTransactions:")),
                                  cast[pointer](onTransactions), "v@:@@")
          discard class_addMethod(cls, cast[pointer](sel("request:didFailWithError:")),
                                  cast[pointer](onFail), "v@:@@")
          objc_registerClassPair(cls)
        storeObserver = objcSend(ObjcId, objcSend(ObjcId, cast[ObjcId](cls), "alloc"), "init")
        objcSend(void, objcSend(ObjcId, objcClass("SKPaymentQueue"), "defaultQueue"),
                 "addTransactionObserver:", storeObserver)
      return if objcSend(bool, objcClass("SKPaymentQueue"), "canMakePayments"): ssReady else: ssUnavailable
    except CatchableError: return ssUnavailable
  else:
    when androidApp:
      if javaAvailable():
        return case javaStatic("org.retro.RetroDevice", "billingStart", jactivity())
               of "1": ssConnecting
               of "2": ssReady
               of "3": ssUnavailable
               else: ssNone
    ssUnavailable

proc storeProducts*(ids: openArray[string]; subscriptions = false): bool {.discardable.} =
  ## Asks the store for the products `ids` (set up in its console): each comes as a `seProduct`
  ## event, its price in the user's money.
  when androidApp:
    javaStatic("org.retro.RetroDevice", "billingProducts", ids.join(","),
               if subscriptions: "subs" else: "inapp") == "1"
  elif defined(ios):
    if storeObserver == nil: return false
    autoreleasePool:
      let arr = objcSend(ObjcId, objcClass("NSMutableArray"), "array")
      for id in ids: objcSend(void, arr, "addObject:", nsString(id))
      let set = objcSend(ObjcId, objcClass("NSSet"), "setWithArray:", arr)
      let req = objcSend(ObjcId, objcSend(ObjcId, objcClass("SKProductsRequest"), "alloc"),
                         "initWithProductIdentifiers:", set)
      objcSend(void, req, "setDelegate:", storeObserver)
      objcSend(void, req, "start")
      skRequests.add req
    true
  else: false

proc storeBuy*(id: string): bool {.discardable.} =
  ## Opens the store's own sheet to buy the product `id` (asked with `storeProducts`); the
  ## purchase comes as a `sePurchase` event.
  when androidApp:
    javaStatic("org.retro.RetroDevice", "billingBuy", jactivity(), id) == "1"
  elif defined(ios):
    for (pid, p) in skProducts:
      if pid == id:
        let pay = objcSend(ObjcId, objcClass("SKPayment"), "paymentWithProduct:", p)
        objcSend(void, objcSend(ObjcId, objcClass("SKPaymentQueue"), "defaultQueue"), "addPayment:", pay)
        return true
    false
  else: false

proc storeFinish*(p: Purchase; consumable: bool): bool {.discardable.} =
  ## Tells the store what was bought was given: `consumable` (coins, credits: bought again
  ## later) or kept for good (a pro version). Unfinished purchases are refunded after a few days.
  when androidApp:
    javaStatic("org.retro.RetroDevice", "billingFinish", p.token, consumable) == "1"
  elif defined(ios):
    for i, (tid, t) in skTransactions:
      if tid == p.token:
        objcSend(void, objcSend(ObjcId, objcClass("SKPaymentQueue"), "defaultQueue"), "finishTransaction:", t)
        skTransactions.delete(i)
        return true
    false
  else: false

proc storeOwned*(subscriptions = false): bool {.discardable.} =
  ## Asks for what the user owns -- bought before, on another device --: each a `sePurchase`.
  when androidApp:
    javaStatic("org.retro.RetroDevice", "billingOwned", if subscriptions: "subs" else: "inapp") == "1"
  elif defined(ios):
    if storeObserver == nil: return false
    objcSend(void, objcSend(ObjcId, objcClass("SKPaymentQueue"), "defaultQueue"), "restoreCompletedTransactions")
    true
  else: false

proc storeEvent*(): StoreEvent =
  ## The next thing that came from the store (`seNone`: nothing): call it each frame while the
  ## store is in use.
  when defined(ios):
    if storeEvents.len > 0:
      let ev = storeEvents[0]
      storeEvents.delete(0)
      return ev
  when androidApp:
    # (0.99.16: Java asked only when it said the store answered -- not every frame)
    var asked {.global.}: JavaAsked
    if not askJava(asked): return
    let e = javaStatic("org.retro.RetroDevice", "billingEvent")
    if e.len < 1: return
    asked = JavaAsked()                         # (one a call: the next asked at once)
    let f = e[1 .. ^1].split('\t')
    case e[0]
    of 'i':
      if f.len >= 4: return StoreEvent(kind: seProduct, product: Product(id: f[0], title: f[1], price: f[2], description: f[3]))
    of 'p':
      if f.len >= 4:
        return StoreEvent(kind: sePurchase, purchase: Purchase(token: f[0], state: (try: parseInt(f[1]) except ValueError: 0),
                                                               products: f[2].split(','), orderId: f[3]))
    of 'e': return StoreEvent(kind: seError, code: (try: parseInt(e[1 .. ^1]) except ValueError: -1))
    else: discard
  StoreEvent()

# ---- the glass effect's light, by how the phone is held ---------------------------------------------

var glassTilt* = false
  ## With the glass effect, the light on its glass follows how the device is held -- tilted left
  ## the glint runs left -- as the glass effect's does on phones (the motion sensors on while the
  ## app shows; off on desktops, which have none).

var tiltHooked = false

proc followTilt() {.nimcall.} =
  if not glassTilt or ui.paused or not glassFx(): return
  if not motionOn and not startMotion(): return
  let m = motion()
  if not m.ok: return
  let l = round(clamp(0.5 + m.tiltX * 0.45, 0.05, 0.95) * 20) / 20
  if l != glassLight:
    glassLight = l
    ui.redraw = true
  wakeIn(100)

proc stopOnPause() {.nimcall.} =
  if glassTilt: stopMotion()

if not tiltHooked:
  tiltHooked = true
  beginFrameHooks.add followTilt
  pauseHooks.add stopOnPause
