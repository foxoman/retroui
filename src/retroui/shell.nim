## The desktop's own parts: the kinds of file the app opens (a double click on one in the file
## manager opens it in the app), the files it was opened with, the recent files the system
## shows for it, a menu of its own on its icon in the Dock or the launcher, and the power it runs
## on. Every part the same way: `canX()` says it works here, then the call.
##
## ```nim
## import retroui/shell
## registerFileTypes(["rdoc", "rtpl"], "Retro document")   # (once: at the first start)
## for f in openedFiles(): openDoc(f)
## addRecentFile(path)                                      # (the app's own list and the system's)
## setDockMenu(["New Window", "New Note"])
## let pick = dockMenuPicked()                              # (-1 none: each frame)
## ```
##
## | | Linux | Windows | macOS |
## |---|---|---|---|
## | `registerFileTypes` | ✓ a desktop entry, xdg-mime | ✓ the user's classes | – (`retrokit mac --opens`) |
## | `openedFiles` | ✓ | ✓ | ✓ the Finder's too |
## | `addRecentFile` | ✓ recently-used.xbel | ✓ Recent items | ✓ the app's Open Recent |
## | `setDockMenu` | ✓ the launcher's actions | ✓ the jump list's tasks | ✓ the Dock's menu |
## | `onBattery`, `powerChanged` | ✓ | ✓ | ✓ |
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, osproc, times]
import wholefile
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
import uirelays/[target, services]
when defined(linux) and not androidApp: import std/uri
import core
const noWindow = when defined(windows): {poDaemon} else: {}
  ## (Windows: a helper's console window not shown; elsewhere nothing -- poDaemon detaches)

when defined(macosx) or defined(ios):
  import native

proc appName(): string =
  ## (the program's name, for its entries: "retro-photo")
  "retro-" & getAppFilename().splitFile.name.toLowerAscii.replace(' ', '-')

proc runQuiet(exe: string; args: openArray[string]) =
  ## (a helper program run and waited for a moment, its window never shown)
  if exe.len == 0: return
  try:
    let p = startProcess(exe, args = args, options = {poUsePath} + noWindow)
    discard p.waitForExit(5000)
    p.close()
  except CatchableError, OSError: discard

# ---- the kinds of file the app opens ----------------------------------------------------------------

when defined(windows):
  proc shChangeNotify(ev: int32; flags: uint32; a, b: pointer)
    {.stdcall, winapi: "shell32", importc: "SHChangeNotify".}

proc canFileTypes*(): bool =
  ## The app can make itself the opener of its kinds of file here (`registerFileTypes`).
  when defined(windows): true
  elif defined(linux) and not androidApp: findExe("xdg-mime").len > 0
  else: false

proc registerFileTypes*(exts: openArray[string]; description: string; icon = ""): bool {.discardable.} =
  ## Makes this program the one the system opens files ending in `exts` with ("rdoc", no dot):
  ## the file manager shows them as `description` and a double click opens them in it (they
  ## come as `openedFiles`). Linux: a desktop entry, a type of the user's own, xdg-mime; Windows:
  ## the user's classes in the registry. Once, at the first start, is enough. (An app from a
  ## package has it said there: `retrokit linux`, `msix`, `mac` and `web`, `retroapk`, `retroios`, each with
  ## `--opens:TYPES`.)
  let exe = getAppFilename()
  when defined(windows):
    let prog = "Retro." & exe.splitFile.name & "." & (if exts.len > 0: exts[0] else: "file")
    let reg = findExe("reg")
    if reg.len == 0: return false
    for e in exts:
      let ext = "." & e.strip(chars = {'.'}).toLowerAscii
      runQuiet(reg, ["add", "HKCU\\Software\\Classes\\" & ext, "/ve", "/d", prog, "/f"])
    let base = "HKCU\\Software\\Classes\\" & prog
    runQuiet(reg, ["add", base, "/ve", "/d", description, "/f"])
    runQuiet(reg, ["add", base & "\\DefaultIcon", "/ve", "/d",
                   (if icon.len > 0: icon else: exe & ",0"), "/f"])
    runQuiet(reg, ["add", base & "\\shell\\open\\command", "/ve", "/d", "\"" & exe & "\" \"%1\"", "/f"])
    shChangeNotify(0x08000000'i32, 0, nil, nil)     # SHCNE_ASSOCCHANGED: the shell sees it now
    true
  elif defined(linux) and not androidApp:
    try:
      let name = appName()
      let data = getEnv("XDG_DATA_HOME", getHomeDir() / ".local" / "share")
      # (each kind a type of the app's own: application/x-retro-<app>-<ext>)
      var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" &
                "<mime-info xmlns=\"http://www.freedesktop.org/standards/shared-mime-info\">\n"
      var mimes: seq[string]
      for e in exts:
        let ext = e.strip(chars = {'.'}).toLowerAscii
        let m = "application/x-" & name & "-" & ext
        mimes.add m
        xml.add "  <mime-type type=\"" & m & "\">\n    <comment>" &
                description.multiReplace(("&", "&amp;"), ("<", "&lt;")) & "</comment>\n" &
                "    <glob pattern=\"*." & ext & "\"/>\n  </mime-type>\n"
      xml.add "</mime-info>\n"
      createDir(data / "mime" / "packages")
      writeFile(data / "mime" / "packages" / (name & ".xml"), xml)
      runQuiet("update-mime-database", [data / "mime"])
      let apps = data / "applications"
      createDir(apps)
      let file = apps / (name & "-files.desktop")
      writeFile(file, "[Desktop Entry]\nType=Application\nName=" & exe.splitFile.name &
                "\nExec=\"" & exe & "\" %F\nMimeType=" & mimes.join(";") & ";\nNoDisplay=true\n" &
                (if icon.len > 0: "Icon=" & icon & "\n" else: ""))
      runQuiet("update-desktop-database", [apps])
      for m in mimes: runQuiet("xdg-mime", ["default", file.extractFilename, m])
      true
    except CatchableError: false
  else: false

var openedTaken: bool
var openedMac: seq[string]          # (macOS: the Finder's, from the app's delegate)

proc openedFiles*(): seq[string] =
  ## The files the app was started with to open -- a double click on one, a drop on its icon,
  ## "Open With" --, once (later calls give what came since: on macOS the Finder's).
  if not openedTaken:
    openedTaken = true
    for a in appArguments():
      if not a.startsWith("-") and fileExists(a): result.add absolutePath(a)
  result.add openedMac
  openedMac.setLen(0)

# ---- recent files -------------------------------------------------------------------------------------

when defined(windows):
  proc shAddToRecentDocs(flags: uint32; pv: WideCString)
    {.stdcall, winapi: "shell32", importc: "SHAddToRecentDocs".}

proc recentPath(): string = dataDir(getAppFilename().splitFile.name) / "recent.txt"

proc recentFiles*(): seq[string] =
  ## The app's recent files (`addRecentFile`), the latest first; those gone are left out.
  try:
    for l in lines(recentPath()):
      if l.len > 0 and fileExists(l): result.add l
  except CatchableError: discard

proc clearRecentFiles*() =
  ## Forgets the app's recent files (its own list).
  try: removeFile(recentPath()) except CatchableError: discard

proc addRecentFile*(path: string; most = 10) =
  ## `path` the latest of the app's recent files (its own list, `most` long, for a File >
  ## Open Recent menu) and of the system's: Linux's recently used files, Windows' Recent items
  ## and the jump list, the Mac's Open Recent.
  let p = absolutePath(path)
  var l = @[p]
  for f in recentFiles():
    if f != p and l.len < most: l.add f
  try:
    createDir(recentPath().parentDir)
    writeWhole(recentPath(), l.join("\n") & "\n")
  except CatchableError: discard
  when defined(windows):
    shAddToRecentDocs(3, newWideCString(p))          # SHARD_PATHW
  elif defined(macosx) and not defined(ios):
    try:
      autoreleasePool:
        let url = objcSend(ObjcId, objcClass("NSURL"), "fileURLWithPath:", nsString(p))
        let dc = objcSend(ObjcId, objcClass("NSDocumentController"), "sharedDocumentController")
        objcSend(void, dc, "noteNewRecentDocumentURL:", url)
    except CatchableError: discard
  elif defined(linux) and not androidApp:
    # (GTK's recently-used.xbel: the file managers and pickers show it under Recent)
    try:
      let x = getEnv("XDG_DATA_HOME", getHomeDir() / ".local" / "share") / "recently-used.xbel"
      let uri = "file://" & encodeUrl(p, usePlus = false).replace("%2F", "/")
      let now = now().utc.format("yyyy-MM-dd'T'HH:mm:ss'Z'")
      var s = if fileExists(x): readFile(x)
              else: "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<xbel version=\"1.0\"\n" &
                    "  xmlns:bookmark=\"http://www.freedesktop.org/standards/desktop-bookmarks\"\n" &
                    "  xmlns:mime=\"http://www.freedesktop.org/standards/shared-mime-info\">\n</xbel>\n"
      let at = s.find("href=\"" & uri & "\"")
      if at >= 0:
        # (there already: its "modified" and "visited" now)
        let b = s.rfind("<bookmark ", at)
        let e = s.find('>', at)
        if b >= 0 and e > b:
          var head = s[b .. e]
          for k in ["modified=\"", "visited=\""]:
            let i = head.find(k)
            if i >= 0:
              let j = head.find('"', i + k.len)
              head = head[0 ..< i + k.len] & now & head[j .. ^1]
          s = s[0 ..< b] & head & s[e + 1 .. ^1]
      else:
        let name = getAppFilename().splitFile.name
        let entry = "  <bookmark href=\"" & uri & "\" added=\"" & now & "\" modified=\"" & now &
                    "\" visited=\"" & now & "\">\n    <info>\n      <metadata owner=\"http://freedesktop.org\">\n" &
                    "        <mime:mime-type type=\"application/octet-stream\"/>\n" &
                    "        <bookmark:applications>\n          <bookmark:application name=\"" & name &
                    "\" exec=\"&apos;" & name & " %u&apos;\" modified=\"" & now & "\" count=\"1\"/>\n" &
                    "        </bookmark:applications>\n      </metadata>\n    </info>\n  </bookmark>\n"
        let end0 = s.rfind("</xbel>")
        if end0 < 0: return
        s = s[0 ..< end0] & entry & s[end0 .. ^1]
      writeFile(x, s)
    except CatchableError: discard

# ---- a menu on the app's icon ----------------------------------------------------------------------

var dockItems: seq[string]
var dockPicked = -1
var dockArgTaken: bool

when defined(macosx) and not defined(ios):
  proc objc_allocateClassPair(super: pointer; name: cstring; extra: int): pointer {.importc, cdecl.}
  proc objc_registerClassPair(cls: pointer) {.importc, cdecl.}
  proc class_addMethod(cls, name, imp: pointer; types: cstring): bool {.importc, cdecl.}

  proc dockMenuOf(self: ObjcId; cmd: ObjcSel; app: ObjcId): ObjcId {.cdecl.} =
    if dockItems.len == 0: return nil
    result = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSMenu"), "alloc"), "initWithTitle:", nsString(""))
    for i, t in dockItems:
      let it = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSMenuItem"), "alloc"),
                        "initWithTitle:action:keyEquivalent:", nsString(t), sel("retroDockPick:"), nsString(""))
      objcSend(void, it, "setTarget:", self)
      objcSend(void, it, "setTag:", i)
      objcSend(void, result, "addItem:", it)
    discard objcSend(ObjcId, result, "autorelease")

  proc dockPick(self: ObjcId; cmd: ObjcSel; sender: ObjcId) {.cdecl.} =
    dockPicked = objcSend(int, sender, "tag")
    wakeIn(0)

  proc openFileOf(self: ObjcId; cmd: ObjcSel; app, name: ObjcId): bool {.cdecl.} =
    let f = toNim(name)
    if f.len > 0: openedMac.add f
    wakeIn(0)
    true

  var dockDelegate: ObjcId
  proc macDelegate() =
    ## (the app's delegate: the Dock's menu, the Finder's files -- when the app has none)
    if dockDelegate != nil: return
    try:
      let app = objcSend(ObjcId, objcClass("NSApplication"), "sharedApplication")
      if objcSend(ObjcId, app, "delegate") != nil: return
      var cls = cast[pointer](objcClass("RetroAppDelegate"))
      if cls == nil:
        cls = objc_allocateClassPair(cast[pointer](objcClass("NSObject")), "RetroAppDelegate", 0)
        discard class_addMethod(cls, cast[pointer](sel("applicationDockMenu:")), cast[pointer](dockMenuOf), "@@:@")
        discard class_addMethod(cls, cast[pointer](sel("retroDockPick:")), cast[pointer](dockPick), "v@:@")
        discard class_addMethod(cls, cast[pointer](sel("application:openFile:")), cast[pointer](openFileOf), "c@:@@")
        objc_registerClassPair(cls)
      dockDelegate = objcSend(ObjcId, objcSend(ObjcId, cast[ObjcId](cls), "alloc"), "init")
      objcSend(void, app, "setDelegate:", dockDelegate)
    except CatchableError: discard
  macDelegate()      # (at once: the Finder's files come as the app starts)

when defined(windows):
  # (the taskbar's jump list: its tasks, through ICustomDestinationList)
  type
    JGuid = object
      d1: uint32
      d2, d3: uint16
      d4: array[8, uint8]
    JObj = ptr object
      vt: ptr UncheckedArray[pointer]
    PropKey = object
      fmtid: JGuid
      pid: uint32
    PropVar = object
      vt: uint16
      r1, r2, r3: uint16
      p, p2: pointer
  proc jg(d1: uint32; d2, d3: uint16; d4: array[8, uint8]): JGuid = JGuid(d1: d1, d2: d2, d3: d3, d4: d4)
  let
    ClsidDestList = jg(0x77F10CF0'u32, 0x3DB5, 0x4966, [0xB5'u8, 0x20, 0xB7, 0xC5, 0x4F, 0xD3, 0x5E, 0xD6])
    IidDestList = jg(0x6332DEBF'u32, 0x87B5, 0x4670, [0x90'u8, 0xC0, 0x5E, 0x57, 0xB4, 0x08, 0xA4, 0x9E])
    ClsidCollection = jg(0x2D3468C1'u32, 0x36A7, 0x43B6, [0xAC'u8, 0x24, 0xD3, 0xF0, 0x2F, 0xD9, 0x60, 0x7A])
    IidCollection = jg(0x5632B1A4'u32, 0xE38A, 0x400A, [0x92'u8, 0x8A, 0xD4, 0xCD, 0x63, 0x23, 0x02, 0x95])
    IidObjectArray = jg(0x92CA9DCD'u32, 0x5622, 0x4BBA, [0xA8'u8, 0x05, 0x5E, 0x9F, 0x54, 0x1B, 0xD8, 0xC9])
    ClsidShellLink = jg(0x00021401'u32, 0, 0, [0xC0'u8, 0, 0, 0, 0, 0, 0, 0x46])
    IidShellLink = jg(0x000214F9'u32, 0, 0, [0xC0'u8, 0, 0, 0, 0, 0, 0, 0x46])
    IidPropStore = jg(0x886D8EEB'u32, 0x8CF2, 0x4446, [0x8D'u8, 0x02, 0xCD, 0xBA, 0x1D, 0xBD, 0xCF, 0x99])
    KeyTitle = PropKey(fmtid: jg(0xF29F85E0'u32, 0x4FF9, 0x1068, [0xAB'u8, 0x91, 0x08, 0x00, 0x2B, 0x27, 0xB3, 0xD9]),
                       pid: 2)
  proc jCoInit(r: pointer; f: uint32): int32 {.stdcall, winapi: "ole32", importc: "CoInitializeEx".}
  proc jCreate(c: ptr JGuid; o: pointer; ctx: uint32; i: ptr JGuid; r: ptr pointer): int32
    {.stdcall, winapi: "ole32", importc: "CoCreateInstance".}
  template jcall(o: JObj; i: int; T: typedesc): untyped = cast[T](o.vt[i])
  proc jrelease(o: JObj) =
    if o != nil: discard jcall(o, 2, proc (s: JObj): uint32 {.stdcall.})(o)
  proc jnew(c, i: JGuid): JObj =
    var p: pointer
    if jCreate(unsafeAddr c, nil, 1, unsafeAddr i, addr p) == 0: result = cast[JObj](p)

  proc windowsJumpList(items: openArray[string]): bool =
    ## (the items as the jump list's tasks: the app started with `--dock-menu=N`)
    discard jCoInit(nil, 2)
    let list = jnew(ClsidDestList, IidDestList)
    if list == nil: return false
    defer: jrelease(list)
    var slots: uint32
    var removed: pointer
    if jcall(list, 4, proc (s: JObj; n: ptr uint32; i: ptr JGuid; r: ptr pointer): int32 {.stdcall.})(
         list, addr slots, unsafeAddr IidObjectArray, addr removed) != 0: return false
    jrelease(cast[JObj](removed))
    let coll = jnew(ClsidCollection, IidCollection)
    if coll == nil:
      discard jcall(list, 11, proc (s: JObj): int32 {.stdcall.})(list)      # AbortList
      return false
    defer: jrelease(coll)
    let exe = newWideCString(getAppFilename())
    for i, t in items:
      let link = jnew(ClsidShellLink, IidShellLink)
      if link == nil: continue
      let args = newWideCString("--dock-menu=" & $i)
      discard jcall(link, 20, proc (s: JObj; p: WideCString): int32 {.stdcall.})(link, exe)       # SetPath
      discard jcall(link, 11, proc (s: JObj; p: WideCString): int32 {.stdcall.})(link, args)      # SetArguments
      discard jcall(link, 17, proc (s: JObj; p: WideCString; i: int32): int32 {.stdcall.})(link, exe, 0)
      var ps: pointer
      if jcall(link, 0, proc (s: JObj; i: ptr JGuid; r: ptr pointer): int32 {.stdcall.})(
           link, unsafeAddr IidPropStore, addr ps) == 0 and ps != nil:
        let store = cast[JObj](ps)
        let title = newWideCString(t)
        let wt: WideCString = title
        var v = PropVar(vt: 31, p: cast[pointer](wt))                       # VT_LPWSTR
        discard jcall(store, 6, proc (s: JObj; k: ptr PropKey; v: ptr PropVar): int32 {.stdcall.})(
          store, unsafeAddr KeyTitle, addr v)
        discard jcall(store, 7, proc (s: JObj): int32 {.stdcall.})(store)  # Commit
        jrelease(store)
      discard jcall(coll, 5, proc (s: JObj; o: JObj): int32 {.stdcall.})(coll, link)            # AddObject
      jrelease(link)
    var arr: pointer
    if jcall(coll, 0, proc (s: JObj; i: ptr JGuid; r: ptr pointer): int32 {.stdcall.})(
         coll, unsafeAddr IidObjectArray, addr arr) != 0 or arr == nil:
      discard jcall(list, 11, proc (s: JObj): int32 {.stdcall.})(list)
      return false
    let ok = items.len == 0 or
             jcall(list, 7, proc (s: JObj; a: pointer): int32 {.stdcall.})(list, arr) == 0     # AddUserTasks
    jrelease(cast[JObj](arr))
    ok and jcall(list, 8, proc (s: JObj): int32 {.stdcall.})(list) == 0                        # CommitList

proc canDockMenu*(): bool =
  ## The app's icon can have a menu of the app's own here (`setDockMenu`).
  when defined(macosx) and not defined(ios): true
  elif defined(linux) and not androidApp: true
  elif defined(windows): true
  else: false

proc setDockMenu*(items: openArray[string]): bool {.discardable.} =
  ## The menu on the app's icon -- a right click on it in the Dock (macOS), the launcher's
  ## dock (Linux: GNOME, KDE, the desktop entry's actions) or the taskbar (Windows: its jump
  ## list's tasks) --: `items`, chosen ones coming as `dockMenuPicked`. On Linux and Windows the
  ## system starts the app with the item (`--dock-menu=N`): with `singleInstance` the running one
  ## gets it.
  dockItems = @items
  when defined(macosx) and not defined(ios):
    true
  elif defined(linux) and not androidApp:
    try:
      let exe = getAppFilename()
      let apps = getEnv("XDG_DATA_HOME", getHomeDir() / ".local" / "share") / "applications"
      createDir(apps)
      var s = "[Desktop Entry]\nType=Application\nName=" & exe.splitFile.name & "\nExec=\"" & exe &
              "\" %F\nActions="
      for i in 0 ..< items.len: s.add "item" & $i & ";"
      s.add "\n"
      for i, t in items:
        s.add "\n[Desktop Action item" & $i & "]\nName=" & t & "\nExec=\"" & exe & "\" --dock-menu=" & $i & "\n"
      writeFile(apps / (appName() & ".desktop"), s)
      true
    except CatchableError: false
  elif defined(windows):
    windowsJumpList(items)
  else: false

proc dockMenuPicked*(): int =
  ## The item of the icon's menu (`setDockMenu`) chosen since the last call; -1 none.
  if not dockArgTaken:
    dockArgTaken = true
    for a in appArguments():
      if a.startsWith("--dock-menu="):
        dockPicked = (try: parseInt(a[12 .. ^1]) except ValueError: -1)
  result = dockPicked
  dockPicked = -1

proc pickDockMenu*(arg: string): bool =
  ## Takes `--dock-menu=N` from a running copy's forwarded start (`singleInstance` hands the
  ## running copy what the new one was started with): true when it was one.
  if arg.startsWith("--dock-menu="):
    dockPicked = (try: parseInt(arg[12 .. ^1]) except ValueError: -1)
    return true

# ---- the power it runs on ---------------------------------------------------------------------------

when defined(windows):
  type PowerStatus3 = object
    acLine, batteryFlag, percent, saver: uint8
    lifeTime, fullLifeTime: uint32
  proc getSystemPowerStatus3(s: ptr PowerStatus3): int32
    {.stdcall, winapi: "kernel32", importc: "GetSystemPowerStatus".}

var batCache: tuple[at: float; v: bool] = (-100.0, false)

proc onBattery*(): bool =
  ## The computer runs on its battery now, not plugged in (false on a desktop without one).
  if epochTime() - batCache.at < 2: return batCache.v
  var v = false
  when defined(windows):
    var s: PowerStatus3
    v = getSystemPowerStatus3(addr s) != 0 and s.acLine == 0
  elif defined(macosx) and not defined(ios):
    try:
      let (o, _) = execCmdEx("pmset -g batt")
      v = "'Battery Power'" in o
    except CatchableError, OSError: discard
  elif defined(ios):
    try:
      let dev = objcSend(ObjcId, objcClass("UIDevice"), "currentDevice")
      objcSend(void, dev, "setBatteryMonitoringEnabled:", true)
      v = objcSend(int, dev, "batteryState") == 1     # UIDeviceBatteryStateUnplugged
    except CatchableError: discard
  elif defined(linux) and not androidApp:
    var ac = false
    var any = false
    for kind, d in walkDir("/sys/class/power_supply"):
      let t = (try: readFile(d / "type").strip except CatchableError: "")
      if t == "Mains":
        any = true
        if (try: readFile(d / "online").strip except CatchableError: "0") == "1": ac = true
      elif t == "Battery" and (try: readFile(d / "status").strip except CatchableError: "") == "Discharging":
        v = true
    if any and ac: v = false
  batCache = (epochTime(), v)
  v

var powerSeen: tuple[on: int; battery: bool]

proc powerChanged*(): bool =
  ## The computer was unplugged or plugged in since the last call (look each frame or with a
  ## timer: `wakeIn`).
  let b = onBattery()
  if powerSeen.on == 0:
    powerSeen = (1, b)
    return false
  result = b != powerSeen.battery
  powerSeen.battery = b
