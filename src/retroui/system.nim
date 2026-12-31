## The system's own features in one place: notifications and the badge,
## sharing, a tap felt, the place, speech, starting with the computer,
## asking for the user's attention, the network, the language, the
## battery, the device -- on Linux, Windows, macOS, Android, iOS and in a
## web page, with the same calls. `docs/system.md` has what each system
## does, with examples.
##
## Every call is quick and never waits on the system: an answer that comes
## later (the place, a battery, a permission) is asked again in a later
## frame (the call says "waiting" until then, and the kit draws a frame
## when it comes). Where a system has no such feature, the call answers
## false (or `psNone`, -1, "") -- the app then offers what it can instead
## (a Copy button where there is no share sheet).
##
## .. code-block:: nim
##   import retroui, retroui/system
##   app "Shop", 400, 300:
##     if button("&Notify"): notify("Order 1042", "Ready at the counter", tag = "orders")
##     if button("&Share"):
##       if not share(text = "Order 1042 is ready", url = "https://example.com/o/1042"):
##         putClipboardText("https://example.com/o/1042")       # no share sheet here
##     if button("&Where am I?"): askPlace = true
##     if askPlace:
##       let p = location()
##       case p.state
##       of psOk: label "At " & $p.lat & ", " & $p.lon
##       of psWaiting: label "Looking..."
##       of psDenied: label "The place was not allowed."
##       of psNone: label "No place on this device."
##     if button("S&peak"): discard speak("Your order is ready")
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, times]
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)

when not defined(windows):
  import std/monotimes
import uirelays/target   # (androidApp: an APK, not a program in Termux)
when not defined(wasm):
  import std/osproc
  const noWindow = when defined(windows): {poDaemon} else: {}
    ## (Windows: a helper's console window not shown; elsewhere nothing -- poDaemon detaches)
when not (defined(wasm) or androidApp):
  import std/streams
import uirelays/services
import native, notify
when not (androidApp or defined(ios) or defined(macosx)): import sharesheet
from core import ui, smokeOn
when androidApp: import offframe, std/atomics

export notify.notify, notify.notifyAvailable, notify.clearNotification, notify.setBadge,
       notify.notificationActions, notify.iconProgress,
       notify.badgeCount
export native.vibrate, native.deviceName, native.osVersion, native.batteryLevel,
       native.systemDarkMode, native.beepSystem, native.userName, native.keepScreenOn,
       native.openSettings, native.systemPrefs, native.SystemPrefs, native.askSystemLookAgain,
       native.systemLookPending
export services.openUrl, services.openFile, services.shareFile, services.platformName,
       services.places, services.minimizeApp, services.dataDir, services.systemCall

type
  Haptic* = enum
    ## How a tap felt (`haptic`) is meant.
    hTap          ## a light tap: a button, a key
    hHeavy        ## a firm one: a long press, a snap into place
    hSuccess      ## something went well
    hWarning      ## look again
    hError        ## it did not work
    hSelection    ## a step in a picker or a list

  PlaceState* = enum
    psNone        ## no place on this system (or it cannot tell)
    psWaiting     ## asked: the user is being asked, or the device is looking
    psDenied      ## the user (or the system's settings) did not allow it
    psOk          ## `lat`, `lon` and `accuracy` are there

  Place* = object
    ## Where the device is (`location`).
    state*: PlaceState
    lat*, lon*: float        ## degrees (WGS 84: what maps use)
    accuracy*: float         ## meters (how far the truth may be)
    at*: float               ## when it was known (epochTime)

  Battery* = object
    level*: int              ## percent, -1 when unknown (no battery, a system that does not tell)
    charging*: bool

  DeviceInfo* = object
    ## The device in one call (`deviceInfo`).
    name*: string            ## "Pixel 9", "Foxoman's MacBook", "Chrome 131 on Windows"
    system*: string          ## "Android 15", "macOS 14.1", "Ubuntu 24.04.1 LTS", "Web (Windows)"
    platform*: string        ## `platformName()`: "linux", "windows", "macos", "android", "ios", "web"...
    language*: string        ## "en-US", "ar-OM"
    mobile*: bool            ## a phone or a tablet
    dark*: bool              ## the user chose a dark look
    online*: bool
    battery*: Battery
    cpus*: int

when defined(macosx) or defined(ios):
  proc frameworkLoaded(path: string): bool =
    nativeLib(path) != nil

# ---- small helpers ---------------------------------------------------------------------------------

proc jsonText(s: string): string =
  result = "\""
  for c in s:
    case c
    of '"': result.add "\\\""
    of '\\': result.add "\\\\"
    of '\n': result.add "\\n"
    of '\r': result.add "\\r"
    of '\t': result.add "\\t"
    of '\0' .. '\x08', '\x0b', '\x0c', '\x0e' .. '\x1f': discard
    else: result.add c
  result.add '"'

proc answered(s: string): bool = s.len > 0 and s != "\0"

proc parsePlace(s: string): Place =
  ## "ok LAT LON ACCURACY" / "waiting" / "denied" / "none"
  if s.startsWith("ok "):
    let f = s.split(' ')
    if f.len >= 4:
      try:
        return Place(state: psOk, lat: parseFloat(f[1]), lon: parseFloat(f[2]),
                     accuracy: parseFloat(f[3]), at: epochTime())
      except ValueError: discard
  case s
  of "waiting", "asked": Place(state: psWaiting)
  of "denied": Place(state: psDenied)
  else: Place(state: psNone)

when not defined(wasm) and not androidApp:
  var running: seq[Process]          # (speech: the programs speaking)

  proc reap() =
    var keep: seq[Process]
    for p in running:
      if p.running: keep.add p
      else: p.close()
    running = keep

  proc spawn(exe: string; args: openArray[string]; input = ""): bool =
    ## A program started and not waited for (its input written, closed).
    if exe.len == 0: return false
    try:
      # (Windows: no console window -- PowerShell's would flash up)
      let p = startProcess(exe, args = args, options = {poUsePath} +
                           (when defined(windows): {poDaemon} else: {}))
      if input.len > 0:
        p.inputStream.write(input)
      p.inputStream.close()
      running.add p
      true
    except OSError, IOError:
      false

# ---- sharing ---------------------------------------------------------------------------------------

when defined(windows):
  # Windows 10 and 11's share sheet, through WinRT's DataTransferManager for a desktop window
  # (IDataTransferManagerInterop): the app's handler fills in what is shared when the sheet asks.
  type
    WGuid = object
      d1: uint32
      d2, d3: uint16
      d4: array[8, uint8]
    WVt = ptr UncheckedArray[pointer]
    WObj = ptr object
      vt: WVt
    HString = pointer
    ShareObj = object
      ## (our own COM objects: the handler the sheet calls, and the files as an iterable)
      vt: WVt
      refs: int32
      kind: int32                      # 0 the handler, 1 the files, 2 their iterator
      at: int32
  proc g(d1: uint32; d2, d3: uint16; d4: array[8, uint8]): WGuid = WGuid(d1: d1, d2: d2, d3: d3, d4: d4)
  let
    IidInterop = g(0x3A3DCD6C'u32, 0x3EAB, 0x43DC, [0xBC'u8, 0xDE, 0x45, 0x67, 0x1C, 0xE8, 0x00, 0xC8])
    IidManager = g(0xA5CAEE9B'u32, 0x8708, 0x49D1, [0x8D'u8, 0x36, 0x67, 0xD2, 0x5A, 0x8D, 0xA0, 0x0C])
    IidHandler = g(0xEC6F9CC8'u32, 0x46D0, 0x5E0E, [0xB4'u8, 0xD2, 0x7D, 0x77, 0x73, 0xAE, 0x37, 0xA0])
    IidUnknown = g(0, 0, 0, [0xC0'u8, 0, 0, 0, 0, 0, 0, 0x46])
    IidAgile = g(0x94EA2B94'u32, 0xE9CC, 0x49E0, [0xC0'u8, 0xFF, 0xEE, 0x64, 0xCA, 0x8F, 0x5B, 0x90])
    IidInspectable = g(0xAF86E2E0'u32, 0xB12D, 0x4C6A, [0x9C'u8, 0x5A, 0xD7, 0xAA, 0x65, 0x10, 0x1E, 0x90])
    IidPackage2 = g(0x041C1FE9'u32, 0x2409, 0x45E1, [0xA5'u8, 0x38, 0x4C, 0x53, 0xEE, 0xEE, 0x04, 0xA7])
    IidUriFactory = g(0x44A9796F'u32, 0x723E, 0x4FDF, [0xA2'u8, 0x18, 0x03, 0x3E, 0x75, 0xB0, 0xC0, 0x84])
    IidFileStatics = g(0x5984C710'u32, 0xDAF2, 0x43C8, [0x8B'u8, 0xB4, 0xA4, 0xD3, 0xEA, 0xCF, 0xD0, 0x3F])
    IidAsyncInfo = g(0x00000036'u32, 0, 0, [0xC0'u8, 0, 0, 0, 0, 0, 0, 0x46])
    IidStorageItem = g(0x4207A996'u32, 0xCA2F, 0x42F7, [0xBD'u8, 0xE8, 0x8B, 0x10, 0x45, 0x7A, 0x7F, 0x30])
    # (IIterable<IStorageItem> and IIterator<IStorageItem>: WinRT's parameterized interfaces)
    IidItems = g(0xBB8B8418'u32, 0x65D1, 0x544B, [0xB0'u8, 0x83, 0x6D, 0x17, 0x2F, 0x56, 0x8C, 0x73])
    IidItemsAt = g(0x05B487C2'u32, 0x3830, 0x5D3C, [0x98'u8, 0xDA, 0x25, 0xFA, 0x11, 0x54, 0x2D, 0xBD])
  proc roInitialize(kind: int32): int32 {.stdcall, dynlib: "combase", importc: "RoInitialize".}
  proc roGetActivationFactory(cls: HString; iid: ptr WGuid; f: ptr pointer): int32
    {.stdcall, dynlib: "combase", importc: "RoGetActivationFactory".}
  proc windowsCreateString(s: WideCString; n: uint32; h: ptr HString): int32
    {.stdcall, dynlib: "combase", importc: "WindowsCreateString".}
  proc windowsDeleteString(h: HString): int32 {.stdcall, dynlib: "combase", importc: "WindowsDeleteString".}
  proc getActiveWindowS(): pointer {.stdcall, winapi: "user32", importc: "GetActiveWindow".}
  proc sleepMs(ms: uint32) {.stdcall, winapi: "kernel32", importc: "Sleep".}
  proc hstr(s: string): HString =
    let w = newWideCString(s)
    discard windowsCreateString(w, uint32(w.len), addr result)
  template vcall(o: WObj; i: int; T: typedesc): untyped = cast[T](o.vt[i])
  proc wrelease(o: WObj) =
    if o != nil: discard vcall(o, 2, proc (s: WObj): uint32 {.stdcall.})(o)
  proc wquery(o: WObj; iid: WGuid): WObj =
    var p: pointer
    if o != nil and vcall(o, 0, proc (s: WObj; i: ptr WGuid; r: ptr pointer): int32 {.stdcall.})(
         o, unsafeAddr iid, addr p) == 0: result = cast[WObj](p)
  proc factory(cls: string; iid: WGuid): WObj =
    let h = hstr(cls)
    var f: pointer
    if roGetActivationFactory(h, unsafeAddr iid, addr f) == 0: result = cast[WObj](f)
    discard windowsDeleteString(h)
  proc `==`(a, b: WGuid): bool = a.d1 == b.d1 and a.d2 == b.d2 and a.d3 == b.d3 and a.d4 == b.d4

  var
    shareWhat: tuple[title, text, url: string; files: seq[WObj]]
    shareVt, itemsVt, atVt: array[10, pointer]
    shareHandler = ShareObj(refs: 1, kind: 0)
    shareItems = ShareObj(refs: 1, kind: 1)
    shareAt = ShareObj(refs: 1, kind: 2)
    shareToken: int64
    shareManager: WObj

  proc soQuery(o: ptr ShareObj; iid: ptr WGuid; r: ptr pointer): int32 {.stdcall.} =
    let ok = iid[] == IidUnknown or iid[] == IidAgile or
             (o.kind == 0 and iid[] == IidHandler) or
             (o.kind == 1 and (iid[] == IidItems or iid[] == IidInspectable)) or
             (o.kind == 2 and (iid[] == IidItemsAt or iid[] == IidInspectable))
    if not ok:
      r[] = nil
      return cast[int32](0x80004002'u32)   # E_NOINTERFACE
    r[] = o
    inc o.refs
    0
  proc soAdd(o: ptr ShareObj): uint32 {.stdcall.} =
    inc o.refs
    uint32(o.refs)
  proc soRelease(o: ptr ShareObj): uint32 {.stdcall.} =
    dec o.refs                            # (static objects: never freed)
    uint32(max(1, o.refs))
  proc soIids(o: ptr ShareObj; n: ptr uint32; ids: ptr pointer): int32 {.stdcall.} =
    n[] = 0
    ids[] = nil
    0
  proc soClassName(o: ptr ShareObj; h: ptr HString): int32 {.stdcall.} =
    h[] = nil
    0
  proc soTrust(o: ptr ShareObj; t: ptr int32): int32 {.stdcall.} =
    t[] = 0
    0
  proc itemsFirst(o: ptr ShareObj; r: ptr pointer): int32 {.stdcall.} =
    shareAt.at = 0
    inc shareAt.refs
    r[] = addr shareAt
    0
  proc atCurrent(o: ptr ShareObj; r: ptr pointer): int32 {.stdcall.} =
    if o.at >= shareWhat.files.len:
      r[] = nil
      return cast[int32](0x8000000B'u32)   # E_BOUNDS
    let f = shareWhat.files[o.at]
    discard vcall(f, 1, proc (s: WObj): uint32 {.stdcall.})(f)
    r[] = f
    0
  proc atHas(o: ptr ShareObj; r: ptr bool): int32 {.stdcall.} =
    r[] = o.at < shareWhat.files.len
    0
  proc atNext(o: ptr ShareObj; r: ptr bool): int32 {.stdcall.} =
    if o.at < shareWhat.files.len: inc o.at
    r[] = o.at < shareWhat.files.len
    0
  proc atMany(o: ptr ShareObj; n: uint32; items: ptr UncheckedArray[pointer]; got: ptr uint32): int32 {.stdcall.} =
    var k = 0'u32
    while k < n and o.at < shareWhat.files.len:
      let f = shareWhat.files[o.at]
      discard vcall(f, 1, proc (s: WObj): uint32 {.stdcall.})(f)
      items[k] = f
      inc k
      inc o.at
    got[] = k
    0

  proc onDataRequested(o: ptr ShareObj; sender, args: WObj): int32 {.stdcall.} =
    ## (the sheet asks what is shared: DataRequestedEventArgs -> its request's data package)
    let a = args
    var req, data, props: pointer
    if vcall(a, 6, proc (s: WObj; r: ptr pointer): int32 {.stdcall.})(a, addr req) != 0 or req == nil:
      return 0
    let rq = cast[WObj](req)
    if vcall(rq, 6, proc (s: WObj; r: ptr pointer): int32 {.stdcall.})(rq, addr data) == 0 and data != nil:
      let d = cast[WObj](data)
      # (its title: the sheet will not show without one)
      if vcall(d, 7, proc (s: WObj; r: ptr pointer): int32 {.stdcall.})(d, addr props) == 0 and props != nil:
        let pr = cast[WObj](props)
        let t = hstr(if shareWhat.title.len > 0: shareWhat.title
                     elif shareWhat.files.len > 0: "Files" else: "Share")
        discard vcall(pr, 7, proc (s: WObj; h: HString): int32 {.stdcall.})(pr, t)
        discard windowsDeleteString(t)
        wrelease(pr)
      var text = shareWhat.text
      if shareWhat.url.len > 0:
        # (a link as a link where the sheet takes one: IDataPackage2::SetWebLink)
        var linked = false
        let d2 = wquery(d, IidPackage2)
        let uf = factory("Windows.Foundation.Uri", IidUriFactory)
        if d2 != nil and uf != nil:
          let h = hstr(shareWhat.url)
          var u: pointer
          if vcall(uf, 6, proc (s: WObj; h: HString; r: ptr pointer): int32 {.stdcall.})(uf, h, addr u) == 0 and
             u != nil:
            linked = vcall(d2, 7, proc (s: WObj; u: pointer): int32 {.stdcall.})(d2, u) == 0
            wrelease(cast[WObj](u))
          discard windowsDeleteString(h)
        wrelease(d2)
        wrelease(uf)
        if not linked: text = (if text.len > 0: text & "\n" else: "") & shareWhat.url
      if text.len > 0:
        let h = hstr(text)
        discard vcall(d, 16, proc (s: WObj; h: HString): int32 {.stdcall.})(d, h)   # SetText
        discard windowsDeleteString(h)
      if shareWhat.files.len > 0:
        shareItems.refs = 1
        discard vcall(d, 23, proc (s: WObj; items: pointer; readOnly: bool): int32 {.stdcall.})(
          d, addr shareItems, true)                                                   # SetStorageItems
      wrelease(d)
    wrelease(rq)
    0

  proc windowsShare(title, text, url: string; files: openArray[string]): bool =
    discard roInitialize(0)                        # (single threaded: the window's thread)
    let hwnd = getActiveWindowS()
    if hwnd == nil: return false
    if shareVt[0] == nil:
      for vt in [addr shareVt, addr itemsVt, addr atVt]:
        vt[][0] = cast[pointer](soQuery)
        vt[][1] = cast[pointer](soAdd)
        vt[][2] = cast[pointer](soRelease)
      shareVt[3] = cast[pointer](onDataRequested)
      for vt in [addr itemsVt, addr atVt]:
        vt[][3] = cast[pointer](soIids)
        vt[][4] = cast[pointer](soClassName)
        vt[][5] = cast[pointer](soTrust)
      itemsVt[6] = cast[pointer](itemsFirst)
      atVt[6] = cast[pointer](atCurrent)
      atVt[7] = cast[pointer](atHas)
      atVt[8] = cast[pointer](atNext)
      atVt[9] = cast[pointer](atMany)
      shareHandler.vt = cast[WVt](addr shareVt)
      shareItems.vt = cast[WVt](addr itemsVt)
      shareAt.vt = cast[WVt](addr atVt)
    # the files as the system's own (StorageFile.GetFileFromPathAsync, waited for)
    for f in shareWhat.files: wrelease(f)
    shareWhat = (title, text, url, newSeq[WObj]())
    if files.len > 0:
      let fs = factory("Windows.Storage.StorageFile", IidFileStatics)
      if fs == nil: return false
      for f in files:
        let h = hstr(absolutePath(f))
        var op: pointer
        if vcall(fs, 6, proc (s: WObj; h: HString; r: ptr pointer): int32 {.stdcall.})(fs, h, addr op) == 0 and
           op != nil:
          let o = cast[WObj](op)
          let info = wquery(o, IidAsyncInfo)
          var st = 0'i32
          var waited = 0
          while info != nil and waited < 5000:
            discard vcall(info, 7, proc (s: WObj; r: ptr int32): int32 {.stdcall.})(info, addr st)
            if st != 0: break                   # (0 started; 1 done, 2 cancelled, 3 failed)
            sleepMs(5)
            waited += 5
          wrelease(info)
          if st == 1:
            var file: pointer
            if vcall(o, 8, proc (s: WObj; r: ptr pointer): int32 {.stdcall.})(o, addr file) == 0 and file != nil:
              let item = wquery(cast[WObj](file), IidStorageItem)
              if item != nil: shareWhat.files.add item
              wrelease(cast[WObj](file))
          wrelease(o)
        discard windowsDeleteString(h)
      wrelease(fs)
      if shareWhat.files.len == 0 and text.len == 0 and url.len == 0: return false
    let interop = factory("Windows.ApplicationModel.DataTransfer.DataTransferManager", IidInterop)
    if interop == nil: return false
    defer: wrelease(interop)
    if shareManager == nil:
      var m: pointer
      if vcall(interop, 3, proc (s: WObj; w: pointer; i: ptr WGuid; r: ptr pointer): int32 {.stdcall.})(
           interop, hwnd, unsafeAddr IidManager, addr m) != 0 or m == nil: return false
      shareManager = cast[WObj](m)
      # (the handler added once: it shares what the last call asked)
      if vcall(shareManager, 6, proc (s: WObj; h: pointer; t: ptr int64): int32 {.stdcall.})(
           shareManager, addr shareHandler, addr shareToken) != 0:
        wrelease(shareManager)
        shareManager = nil
        return false
    vcall(interop, 4, proc (s: WObj; w: pointer): int32 {.stdcall.})(interop, hwnd) == 0

proc revealFile*(path: string): bool {.discardable.}

proc share*(text = ""; url = ""; files: openArray[string] = []; title = ""): bool {.discardable.} =
  ## Offers `text`, a link (`url`) or `files` to the user's other apps:
  ## the share sheet of Android, iOS and Windows 10 and 11, macOS's share
  ## menu, the browser's (Web Share: phones, Safari, Chrome and Edge on
  ## Windows and macOS). Where the system has none (Linux's desktops, Firefox:
  ## 0.99.59) the kit's own sheet over the app's window: Copy, by email, in
  ## another app, shown in their folder. False with nothing to share, or a
  ## file that is not there. On Android all the `files` go (0.99.59; the first
  ## alone before), the words beside them.
  if text.len == 0 and url.len == 0 and files.len == 0: return false
  when not (androidApp or defined(ios) or defined(macosx)):
    template ours(): bool = openShareSheet(title, text, url, files, proc (path: string): bool {.nimcall.} = revealFile(path))
  when defined(wasm):
    var fs = ""
    for f in files: fs.add (if fs.len > 0: "," else: "") & jsonText(f)
    systemCall("share", "{\"title\":" & jsonText(title) & ",\"text\":" & jsonText(text) &
               ",\"url\":" & jsonText(url) & ",\"files\":[" & fs & "]}") == "1" or ours()
  elif androidApp:
    if not javaAvailable(): return files.len > 0 and shareFile(files[0])
    let body = if url.len > 0 and text.len > 0: text & "\n" & url elif url.len > 0: url else: text
    if files.len > 0:
      var paths = ""
      for f in files: paths.add (if paths.len > 0: "\n" else: "") & absolutePath(f)
      return javaStatic("org.retro.RetroSystem", "shareFiles", jactivity(), title, body, paths) == "1"
    javaStatic("org.retro.RetroSystem", "shareText", jactivity(), title, body) == "1"
  elif defined(ios) or defined(macosx):
    try:
      autoreleasePool:
        let items = objcSend(ObjcId, objcClass("NSMutableArray"), "array")
        if text.len > 0: objcSend(void, items, "addObject:", nsString(text))
        if url.len > 0:
          let u = objcSend(ObjcId, objcClass("NSURL"), "URLWithString:", nsString(url))
          if u != nil: objcSend(void, items, "addObject:", u)
        for f in files:
          let u = objcSend(ObjcId, objcClass("NSURL"), "fileURLWithPath:", nsString(absolutePath(f)))
          if u != nil: objcSend(void, items, "addObject:", u)
        if objcSend(int, items, "count") == 0: return false
        when defined(ios):
          let win = iosWindow()
          let root = if win != nil: objcSend(ObjcId, win, "rootViewController") else: ObjcId(nil)
          if root == nil: return false
          let vc = objcSend(ObjcId, objcSend(ObjcId, objcClass("UIActivityViewController"), "alloc"),
                            "initWithActivityItems:applicationActivities:", items, ObjcId(nil))
          # (an iPad shows it as a popover: from the middle of the window)
          let pop = objcSend(ObjcId, vc, "popoverPresentationController")
          if pop != nil:
            let view = objcSend(ObjcId, root, "view")
            objcSend(void, pop, "setSourceView:", view)
          objcSend(void, root, "presentViewController:animated:completion:", vc, true, ObjcId(nil))
          result = true
        else:
          let app = objcSend(ObjcId, objcClass("NSApplication"), "sharedApplication")
          let win = objcSend(ObjcId, app, "keyWindow")
          if win == nil: return false
          let view = objcSend(ObjcId, win, "contentView")
          let picker = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSSharingServicePicker"), "alloc"),
                                "initWithItems:", items)
          type NSRect = object
            x, y, w, h: float
          let bounds = objcSend(NSRect, view, "bounds")
          let at = NSRect(x: bounds.w / 2, y: bounds.h / 2, w: 1, h: 1)
          objcSend(void, picker, "showRelativeToRect:ofView:preferredEdge:", at, view, 1)  # NSMinYEdge
          result = true
    except CatchableError: result = false
  elif defined(windows):
    windowsShare(title, text, url, files) or ours()
  else: ours()

when defined(ios):
  proc uirelays_take_file(): cstring {.importc, cdecl.}

type SharedIn* = object
  ## What another app shared with this one (`sharedIn`).
  text*: string          ## a text, a link
  files*: seq[string]    ## files, copied into the app's cache
  origins*: seq[string]  ## ... for each, the document it came from when the other app let it be
                         ## written ("Open with" a file manager: `systemfiles.adoptSystemFile`
                         ## writes the copy back to it as it changes); "" not

proc sharedIn*(): SharedIn =
  ## What the user shared with this app from another one since it was last
  ## asked, taken: in an Android app made with `retroapk --share-target`
  ## (it is then in the other apps' share sheet), a text or a link, and
  ## files copied into the app's cache; with `retroapk --opens`, the file
  ## a file manager's "Open with" gave too. (0.99.59) An iPhone's app made with
  ## `retroios --opens`: the files another app opened in it. An installed web app
  ## (`retrokit web --share-target`, `--opens`): the same as on Android, in Chrome and Edge.
  ## A desktop app is given files as it is opened: `openedFiles` (`retroui/shell`). Cheap:
  ## ask it each frame.
  when defined(ios):
    while true:
      let f = $uirelays_take_file()
      if f.len == 0: break
      result.files.add f
      result.origins.add ""
  elif androidApp or defined(wasm):
    when androidApp:
      # (0.99.16: Java asked only when it said something was shared -- not every frame)
      var asked {.global.}: JavaAsked
      if not askJava(asked): return
    let r = systemCall("sharedIn", "")
    if r.len == 0: return
    for e in r.split('\x01'):
      if e.len < 2: continue
      if e[0] == 't': result.text.add (if result.text.len > 0: "\n" else: "") & e[1 .. ^1]
      elif e[0] == 'f':
        # ("f" path, and the document it came from when it may be written back to)
        let p = e[1 .. ^1].split('\t')
        result.files.add p[0]
        result.origins.add (if p.len > 1: p[1] else: "")

type ApkInstall* = enum
  ## What `installApk` did.
  aiInstaller     ## Android's installer opened, the app in it
  aiAllowFirst    ## the "Install unknown apps" setting opened instead: once
                  ## the user allows this app there, ask again
  aiNotDeclared   ## this app may not install apps: built without
                  ## `--permission:REQUEST_INSTALL_PACKAGES`
  aiFailed        ## the system would not take it
  aiNotHere       ## not an Android app: nothing installs an APK here

proc installApk*(path: string): ApkInstall =
  ## Hands the app's package `path` (.apk) to Android's installer, which
  ## asks the user. The first time, Android wants the user to allow this
  ## app to install others (`aiAllowFirst`: its setting is opened). The
  ## app needs `retroapk --permission:REQUEST_INSTALL_PACKAGES` (Retro
  ## Files has it; Google Play asks why an app does).
  when androidApp:
    case systemCall("installApk", path)
    of "0": aiInstaller
    of "1": aiAllowFirst
    of "2": aiNotDeclared
    else: aiFailed
  else:
    aiNotHere

when androidApp:
  var widgetNone: Atomic[bool]   # (0.99.25: the last homeWidget said there is no widget)

proc homeWidget*(title, text: string; buttons: openArray[string] = []): bool {.discardable.} =
  ## What the app's widget on the home screen shows (Android, an APK made
  ## with `retroapk --widget`): its icon, `title`, `text` (a line or two)
  ## and at most two buttons. Kept while the app is closed. A tap on the
  ## widget opens the app; a button opens it too, and its press comes as
  ## `notificationActions()` with the tag "widget". False where there is
  ## no widget.
  ## (0.99.25: on Android off the drawing thread -- 7.4 ms in the frame Ramsa TV's player opened
  ## with --, in the order asked; the answer the last call's: true until one says there is none)
  when androidApp:
    proc clean(s: string): string = s.multiReplace(("\t", " "), ("\u0001", " "))
    var bs: seq[string]
    for b in buttons: bs.add clean(b).replace("\n", " ")
    let line = clean(title).replace("\n", " ") & "\t" & clean(text) & "\t" & bs.join("\u0001")
    offFrame("system: homeWidget", proc () {.gcsafe.} =
      {.cast(gcsafe).}:
        widgetNone.store(systemCall("homeWidget", line) != "1"))
    not widgetNone.load
  else:
    false

# ---- a launcher's (0.99.40: Kaff's list) -----------------------------------------------------------

type
  InstalledApp* = object
    ## An app with an icon in a launcher (`installedApps`).
    label*: string       ## its name as the launcher shows it
    package*: string     ## its package ("com.android.chrome")
    activity*: string    ## the activity its icon opens
    profile*: int        ## the profile it is in: its user's serial number
    work*: bool          ## in another profile than this app's -- a work profile's

  AppShortcut* = object
    ## One of an app's shortcuts (`appShortcuts`): what a long press on its icon offers.
    id*: string          ## what `openShortcut` takes
    label*: string       ## its short label

proc appsOf(r: string): seq[InstalledApp] =
  ## (Java's answer read: label, package, activity, profile, work -- a tab apart, \x01 between)
  if r.len == 0 or r == "\0": return
  for e in r.split('\x01'):
    let f = e.split('\t')
    if f.len < 5: continue
    result.add InstalledApp(label: f[0], package: f[1], activity: f[2],
                            profile: (try: parseInt(f[3]) except ValueError: 0), work: f[4] == "1")

proc shortcutsOf(r: string): seq[AppShortcut] =
  if r.len == 0 or r == "\0": return
  for e in r.split('\x01'):
    let f = e.split('\t')
    if f.len >= 2: result.add AppShortcut(id: f[0], label: f[1])

proc installedApps*(): seq[InstalledApp] =
  ## (0.99.40) Every app with an icon in a launcher, every profile's -- a work profile's too --,
  ## in one call to Android (its LauncherApps). Not cheap: ask when `packagesChanged` says so, not
  ## each frame. Android only (retroapk sees it used and adds the query for launchers); elsewhere
  ## none.
  when androidApp: appsOf(systemCall("launcher.apps", ""))

proc launcherCall(what: string; app: InstalledApp; extra = ""): bool =
  # (0.99.40: a smoke run opens nothing, removes nothing -- Kaff's run opened the apps it reached)
  if smokeOn(): return false
  when androidApp:
    systemCall("launcher." & what, app.package & "\t" & app.activity & "\t" & $app.profile &
               (if extra.len > 0: "\t" & extra else: "")) == "1"
  else:
    discard what
    discard app
    discard extra
    false

proc launchApp*(app: InstalledApp): bool {.discardable.} =
  ## (0.99.55; `openApp` before, which opens a window) Opens `app` as its icon does -- in its own profile.
  ## False where it cannot.
  launcherCall("open", app)
proc openApp*(app: InstalledApp): bool {.discardable, deprecated: "write `launchApp` (gone in 1.0)".} = launchApp(app)
  ## `launchApp`'s name before 0.99.55.

proc appDetails*(app: InstalledApp): bool {.discardable.} =
  ## (0.99.40) Android's page of `app`'s details (its storage, permissions, Force stop).
  launcherCall("details", app)

proc removeApp*(app: InstalledApp): bool {.discardable.} =
  ## (0.99.40) Asks the user, in Android's own question, to remove `app` (retroapk adds
  ## REQUEST_DELETE_PACKAGES when it sees this used). True when the question was shown.
  launcherCall("remove", app)

proc packagesChanged*(): bool =
  ## (0.99.40) True once after an app was installed, updated or removed -- in any profile --
  ## since the last time it said so: read `installedApps` again then. Cheap: ask it each frame
  ## (Android tells the app; it is not asked each frame). Android only.
  when androidApp:
    var asked {.global.}: JavaAsked
    if not askJava(asked, 60_000): return false
    systemCall("launcher.changed", "") == "1"
  else: false

proc appShortcuts*(app: InstalledApp): seq[AppShortcut] =
  ## (0.99.40) `app`'s shortcuts -- its own, those it publishes, those pinned. Android gives them
  ## only to the launcher the user chose as theirs: none otherwise.
  when androidApp:
    shortcutsOf(systemCall("launcher.shortcuts", app.package & "\t" & app.activity & "\t" & $app.profile))
  else: discard app

proc openShortcut*(app: InstalledApp; id: string): bool {.discardable.} =
  ## (0.99.40) Opens `app`'s shortcut `id` (`appShortcuts`).
  launcherCall("openShortcut", app, id)

var intentsSeen = [-1, -1]
var intentFrame = [-1, -1]

proc intentsNow(): array[2, int] =
  ## (the intents counted so far, and Home presses among them -- asked only when Java said one came)
  when androidApp:
    var asked {.global.}: JavaAsked
    var last {.global.} = [0, 0]
    if askJava(asked, 60_000):
      let f = systemCall("launcher.intents", "").split(' ')
      if f.len == 2:
        try: last = [parseInt(f[0]), parseInt(f[1])] except ValueError: discard
    last
  else: [0, 0]

proc intentCame(k: int): bool =
  let n = intentsNow()[k]
  if intentsSeen[k] < 0: intentsSeen[k] = n
  if n != intentsSeen[k]:
    intentsSeen[k] = n
    intentFrame[k] = ui.frameNo
  intentFrame[k] == ui.frameNo

proc newIntent*(): bool =
  ## (0.99.40) A new intent came to the app while it was running -- opened again from its icon, a
  ## link, a share, Home for a launcher: true for the frame that sees it. Android only.
  intentCame(0)

proc homePressed*(): bool =
  ## (0.99.40) Home pressed while the app -- a launcher, `retroapk --home` -- was already in
  ## front (Android tells the activity, nothing else): true for the frame that sees it -- go back
  ## to the first page, close what is open. Android only.
  intentCame(1)

proc openNotifications*(): bool {.discardable.} =
  ## (0.99.40) Pulls down the notification panel (Android: StatusBarManager's, not a public call
  ## -- retroapk adds EXPAND_STATUS_BAR when it sees this used). False where it cannot.
  when androidApp: not smokeOn() and systemCall("launcher.notifications", "") == "1"
  else: false

# ---- a tap felt ------------------------------------------------------------------------------------

proc haptic*(kind = hTap): bool {.discardable.} =
  ## A tap the user feels (phones; Mac trackpads; a web page on a phone):
  ## after a button, a snap into place, a success or an error. False where
  ## nothing is felt -- nothing to do then.
  when defined(wasm):
    let pattern = case kind
      of hTap, hSelection: "8"
      of hHeavy: "20"
      of hSuccess: "10,40,10"
      of hWarning: "20,60,20"
      of hError: "30,40,30,40,30"
    systemCall("vibrate", pattern) == "1"
  elif androidApp:
    if not javaAvailable(): return false
    let k = case kind
      of hTap: 0
      of hHeavy: 1
      of hSuccess: 2
      of hWarning: 3
      of hError: 4
      of hSelection: 5
    # (0.99.17: on the kit's thread for system calls, as `vibrate` -- a call into Java in the frame
    # of the tap, 13 in Dial's log; true: asked)
    offFrame(proc () {.gcsafe.} =
      {.cast(gcsafe).}: discard javaStatic("org.retro.RetroSystem", "haptic", jactivity(), k),
      "system: haptic")
    true
  elif defined(ios):
    try:
      autoreleasePool:
        case kind
        of hSuccess, hWarning, hError:
          let g = objcSend(ObjcId, objcSend(ObjcId, objcClass("UINotificationFeedbackGenerator"), "alloc"), "init")
          let n = if kind == hSuccess: 0 elif kind == hWarning: 1 else: 2
          objcSend(void, g, "notificationOccurred:", n)
          objcSend(void, g, "release")
        of hSelection:
          let g = objcSend(ObjcId, objcSend(ObjcId, objcClass("UISelectionFeedbackGenerator"), "alloc"), "init")
          objcSend(void, g, "selectionChanged")
          objcSend(void, g, "release")
        else:
          let g = objcSend(ObjcId, objcSend(ObjcId, objcClass("UIImpactFeedbackGenerator"), "alloc"),
                           "initWithStyle:", (if kind == hHeavy: 2 else: 0))
          objcSend(void, g, "impactOccurred")
          objcSend(void, g, "release")
      true
    except CatchableError: false
  elif defined(macosx):
    try:
      let p = objcSend(ObjcId, objcClass("NSHapticFeedbackManager"), "defaultPerformer")
      if p == nil: return false
      let pattern = case kind
        of hSelection, hTap: 1      # alignment
        of hHeavy: 2                # level change
        else: 0                     # generic
      objcSend(void, p, "performFeedbackPattern:performanceTime:", pattern, 1)
      true
    except CatchableError: false
  else:
    false

# ---- the place -------------------------------------------------------------------------------------

when not defined(wasm) and not androidApp and (defined(ios) or defined(macosx)):
  var placeManager: ObjcId

when not defined(wasm) and not androidApp and not defined(ios) and not defined(macosx):
  var termuxPlace: tuple[p: Process; started: float; answer: string]
    ## (the helper asked for the place -- Termux's, GeoClue's, Windows' --, its last answer)

  proc placeHelper(exe: string; args: openArray[string]): string =
    ## (the place's helper run in the background, again every 30 seconds; its last answer)
    if termuxPlace.p != nil and not termuxPlace.p.running:
      termuxPlace.answer = try: termuxPlace.p.outputStream.readAll() except IOError, OSError: ""
      termuxPlace.p.close()
      termuxPlace.p = nil
    if termuxPlace.p == nil and epochTime() - termuxPlace.started > 30:
      termuxPlace.started = epochTime()
      try:
        termuxPlace.p = startProcess(exe, args = args, options = {poUsePath, poStdErrToStdOut} + noWindow)
      except OSError: discard
    termuxPlace.answer


from core import touchFeel, shareTextHook
touchFeel = proc (kind: int) {.nimcall, gcsafe.} =
  ## (the kit's own taps felt -- a pull to refresh let go, a fast-scroll thumb taken, a long
  ## press)
  {.cast(gcsafe).}:
    discard haptic(case kind
                   of 5: hSelection
                   of 1: hHeavy
                   else: hTap)

shareTextHook = proc (text: string): bool {.nimcall.} =
  ## (0.99.43: the kit's own menus' Share -- a page's selection's)
  share(text = text)

proc location*(precise = false): Place =
  ## Where the device is: asked the first time (the user is asked to allow
  ## it), then kept up to date while the app asks; `psWaiting` until the
  ## first fix comes. `precise` asks for the GPS (more battery; a phone
  ## outdoors) instead of the network's few hundred meters. Web pages
  ## (served over https), Android (the APK needs
  ## `retroapk --permission:ACCESS_COARSE_LOCATION`, or FINE for `precise`),
  ## iOS and macOS (the app's Info.plist says why: `retroios` and `retrokit mac` write it,
  ## `--usage:"place=..."` in your words), Termux (Termux:API), Windows (its location
  ## service, which the user allows in Settings: 0.87), Linux with GeoClue's where-am-i
  ## (0.87); `psNone` elsewhere.
  when defined(wasm):
    parsePlace(systemCall("location", if precise: "fine" else: ""))
  elif androidApp:
    if not javaAvailable(): return Place(state: psNone)
    parsePlace(javaStatic("org.retro.RetroSystem", "location", jactivity(), precise))
  elif defined(ios) or defined(macosx):
    try:
      if placeManager == nil:
        if not frameworkLoaded("/System/Library/Frameworks/CoreLocation.framework/CoreLocation"):
          return Place(state: psNone)
        placeManager = objcSend(ObjcId, objcSend(ObjcId, objcClass("CLLocationManager"), "alloc"), "init")
        if placeManager == nil: return Place(state: psNone)
        objcSend(void, placeManager, "setDesiredAccuracy:", (if precise: -1.0 else: 100.0))
        if respondsTo(placeManager, "requestWhenInUseAuthorization"):
          objcSend(void, placeManager, "requestWhenInUseAuthorization")
        objcSend(void, placeManager, "startUpdatingLocation")
      let status = if respondsTo(placeManager, "authorizationStatus"):
                     objcSend(int, placeManager, "authorizationStatus")
                   else: objcSend(int, objcClass("CLLocationManager"), "authorizationStatus")
      if status in [1, 2]: return Place(state: psDenied)      # restricted, denied
      let loc = objcSend(ObjcId, placeManager, "location")
      if loc == nil: return Place(state: psWaiting)
      type Coordinate = object
        lat, lon: float
      let c = objcSend(Coordinate, loc, "coordinate")
      Place(state: psOk, lat: c.lat, lon: c.lon, accuracy: objcSend(float, loc, "horizontalAccuracy"),
            at: epochTime())
    except CatchableError: Place(state: psNone)
  elif defined(windows):
    # (Windows' location service through PowerShell's watcher, in the background: "LAT LON
    # ACCURACY", or "denied")
    let ps = findExe("powershell")
    if ps.len == 0: return Place(state: psNone)
    let a = placeHelper(ps, ["-NoProfile", "-NonInteractive", "-Command",
      "Add-Type -AssemblyName System.Device; $w = New-Object System.Device.Location.GeoCoordinateWatcher(" &
      (if precise: "'High'" else: "'Default'") & "); $w.Start(); $t = 0; " &
      "while (($w.Status -ne 'Ready') -and ($w.Permission -ne 'Denied') -and ($t -lt 150)) " &
      "{ Start-Sleep -Milliseconds 100; $t++ }; if ($w.Permission -eq 'Denied') { 'denied' } " &
      "else { $c = $w.Position.Location; '{0} {1} {2}' -f $c.Latitude, $c.Longitude, $c.HorizontalAccuracy }"]).strip
    if a == "denied": return Place(state: psDenied)
    let f = a.splitWhitespace
    if f.len >= 3:
      try:
        let lat = parseFloat(f[0].replace(',', '.'))
        let lon = parseFloat(f[1].replace(',', '.'))
        if lat == lat and lon == lon:
          return Place(state: psOk, lat: lat, lon: lon, accuracy: parseFloat(f[2].replace(',', '.')),
                       at: termuxPlace.started)
      except ValueError: discard
    if termuxPlace.started > 0 and termuxPlace.p == nil and a.len > 0: Place(state: psNone)
    else: Place(state: psWaiting)
  else:
    if not inTermux():
      # (a Linux desktop: GeoClue's where-am-i, if it is there -- "Latitude: 23.58°")
      var w = ""
      for d in ["/usr/libexec/geoclue-2.0/demos/where-am-i", "/usr/lib/geoclue-2.0/demos/where-am-i"]:
        if fileExists(d): w = d
      if w.len == 0: return Place(state: psNone)
      let a = placeHelper(w, ["-t", "20"])
      proc field(key: string): float =
        let i = a.find(key)
        if i < 0: return NaN
        var k = i + key.len
        while k < a.len and a[k] == ' ': inc k
        var e = k
        while e < a.len and a[e] in {'0'..'9', '-', '.'}: inc e
        try: parseFloat(a[k ..< e]) except ValueError: NaN
      let lat = field("Latitude:")
      let lon = field("Longitude:")
      if lat == lat and lon == lon:
        let acc = field("Accuracy:")
        return Place(state: psOk, lat: lat, lon: lon, accuracy: (if acc == acc: acc else: 0.0),
                     at: termuxPlace.started)
      return Place(state: psWaiting)
    # Termux: termux-location, run in the background; its answer kept
    if findExe("termux-location").len == 0: return Place(state: psNone)
    if termuxPlace.p != nil and not termuxPlace.p.running:
      termuxPlace.answer = try: termuxPlace.p.outputStream.readAll() except IOError, OSError: ""
      termuxPlace.p.close()
      termuxPlace.p = nil
    if termuxPlace.p == nil and epochTime() - termuxPlace.started > 30:
      termuxPlace.started = epochTime()
      try:
        termuxPlace.p = startProcess("termux-location", args = ["-p", if precise: "gps" else: "network",
                                     "-r", "once"], options = {poUsePath})
      except OSError: return Place(state: psNone)
    let j = termuxPlace.answer
    proc num(key: string): float =
      let i = j.find("\"" & key & "\"")
      if i < 0: return NaN
      var k = j.find(':', i) + 1
      while k < j.len and j[k] == ' ': inc k
      var e = k
      while e < j.len and j[e] in {'0'..'9', '-', '.', 'e', 'E', '+'}: inc e
      try: parseFloat(j[k ..< e]) except ValueError: NaN
    let lat = num("latitude")
    let lon = num("longitude")
    if lat == lat and lon == lon:
      Place(state: psOk, lat: lat, lon: lon, accuracy: (let a = num("accuracy"); if a == a: a else: 0.0),
            at: termuxPlace.started)
    elif "denied" in j.toLowerAscii or "permission" in j.toLowerAscii: Place(state: psDenied)
    else: Place(state: psWaiting)

proc stopLocation*() =
  ## Stops keeping the place up to date (the battery thanks you); the next
  ## `location` starts again.
  when defined(wasm):
    discard systemCall("location.stop", "")
  elif androidApp:
    if javaAvailable(): discard javaStatic("org.retro.RetroSystem", "stopLocation", jactivity())
  elif defined(ios) or defined(macosx):
    if placeManager != nil:
      try: objcSend(void, placeManager, "stopUpdatingLocation")
      except CatchableError: discard
      placeManager = nil

# ---- speech ----------------------------------------------------------------------------------------

when defined(ios) or defined(macosx):
  var synth: ObjcId

proc speak*(text: string; lang = ""; rate = 1.0): bool {.discardable.} =
  ## Says `text` aloud with the system's voice (`lang` "ar", "en-GB"...:
  ## a voice of that language where there is one; `rate` 1 is normal, 0.5
  ## slower, 2 faster). Speech that was going on carries on first. Web
  ## pages, Android, iOS, macOS, Windows (its voices, through PowerShell),
  ## Linux (speech-dispatcher's `spd-say`, or `espeak-ng`), Termux
  ## (Termux:API). False where there is no voice.
  if text.strip.len == 0: return false
  when defined(wasm):
    systemCall("speak", "{\"text\":" & jsonText(text) & ",\"lang\":" & jsonText(lang) &
               ",\"rate\":" & $rate & "}") == "1"
  elif androidApp:
    if not javaAvailable(): return false
    javaStatic("org.retro.RetroSystem", "speak", jactivity(), text, lang, rate) == "1"
  elif defined(ios) or defined(macosx):
    try:
      if not frameworkLoaded("/System/Library/Frameworks/AVFoundation.framework/AVFoundation"):
        return false
      if synth == nil:
        synth = objcSend(ObjcId, objcSend(ObjcId, objcClass("AVSpeechSynthesizer"), "alloc"), "init")
      if synth == nil: return false
      autoreleasePool:
        let u = objcSend(ObjcId, objcClass("AVSpeechUtterance"), "speechUtteranceWithString:", nsString(text))
        if lang.len > 0:
          let v = objcSend(ObjcId, objcClass("AVSpeechSynthesisVoice"), "voiceWithLanguage:", nsString(lang))
          if v != nil: objcSend(void, u, "setVoice:", v)
        # (AVSpeechUtteranceDefaultSpeechRate is 0.5 of 0..1)
        objcSend(void, u, "setRate:", float32(clamp(0.5 * rate, 0.1, 1.0)))
        objcSend(void, synth, "speakUtterance:", u)
      true
    except CatchableError: false
  elif defined(windows):
    reap()
    let ps = findExe("powershell")
    let script = "Add-Type -AssemblyName System.Speech; $s = New-Object System.Speech.Synthesis.SpeechSynthesizer; " &
                 "$s.Rate = " & $clamp(int((rate - 1.0) * 6), -10, 10) & "; " &
                 (if lang.len > 0: "try { $v = $s.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like '" &
                                   lang.replace("'", "") & "*' } | Select-Object -First 1; if ($v) { $s.SelectVoice($v.VoiceInfo.Name) } } catch {}; "
                  else: "") &
                 "$s.Speak([Console]::In.ReadToEnd())"
    spawn(ps, ["-NoProfile", "-NonInteractive", "-Command", script], text)
  else:
    reap()
    if inTermux() and findExe("termux-tts-speak").len > 0:
      return spawn("termux-tts-speak", (if lang.len > 0: @["-l", lang] else: @[]) & @["-r", $rate], text)
    let spd = findExe("spd-say")
    if spd.len > 0:
      var args = @["-r", $clamp(int((rate - 1.0) * 50), -100, 100)]
      if lang.len > 0: args.add ["-l", lang.split('-')[0]]
      args.add text
      return spawn(spd, args)
    for exe in ["espeak-ng", "espeak"]:
      let e = findExe(exe)
      if e.len > 0:
        var args = @["-s", $int(175 * rate)]
        if lang.len > 0: args.add ["-v", lang.toLowerAscii]
        args.add "--stdin"
        return spawn(e, args, text)
    false

proc stopSpeaking*() =
  ## Stops what `speak` is saying (and what it was going to say).
  when defined(wasm):
    discard systemCall("speak.stop", "")
  elif androidApp:
    if javaAvailable(): discard javaStatic("org.retro.RetroSystem", "stopSpeaking")
  elif defined(ios) or defined(macosx):
    if synth != nil:
      try: discard objcSend(bool, synth, "stopSpeakingAtBoundary:", 0)
      except CatchableError: discard
  else:
    when not defined(windows):
      let spd = findExe("spd-say")
      if spd.len > 0:
        try: discard execCmdEx(quoteShell(spd) & " -C")
        except OSError: discard
    for p in running:
      try:
        if p.running: p.terminate()
      except OSError: discard
    reap()

proc speaking*(): bool =
  ## `speak` is still saying something.
  when defined(wasm):
    systemCall("speaking", "") == "1"
  elif androidApp:
    javaAvailable() and javaStatic("org.retro.RetroSystem", "speaking") == "1"
  elif defined(ios) or defined(macosx):
    synth != nil and objcSend(bool, synth, "isSpeaking")
  else:
    reap()
    running.len > 0

# ---- starting with the computer --------------------------------------------------------------------

proc appId(app: string): string =
  ## A file name of the app: "Retro Mail" -> "retro-mail".
  result = ""         # (a value at once: see tools/writecheck.py)
  let name = if app.len > 0: app else: getAppFilename().splitFile.name
  for c in name.toLowerAscii:
    if c in {'a'..'z', '0'..'9'}: result.add c
    elif result.len > 0 and result[^1] != '-': result.add '-'
  result = result.strip(chars = {'-'})
  if result.len == 0: result = "app"

when defined(windows):
  proc RegSetKeyValueW(key: int; sub, name: WideCString; kind: uint32; data: pointer;
                       size: uint32): int32 {.stdcall, winapi: "advapi32", importc.}
  proc RegDeleteKeyValueW(key: int; sub, name: WideCString): int32 {.stdcall, winapi: "advapi32", importc.}
  proc RegGetValueW(key: int; sub, name: WideCString; flags: uint32; kind: ptr uint32;
                    data: pointer; size: ptr uint32): int32 {.stdcall, winapi: "advapi32", importc.}
  const
    HkeyCurrentUser = int(0x80000001'u32)
    RunKey = "Software\\Microsoft\\Windows\\CurrentVersion\\Run"

proc openAtLogin*(app = ""): bool =
  ## The app starts when the user logs in (`setOpenAtLogin`). Desktops.
  let id = appId(app)
  when defined(wasm) or androidApp or defined(ios):
    false
  elif defined(windows):
    var size = 0'u32
    RegGetValueW(HkeyCurrentUser, newWideCString(RunKey), newWideCString(id), 0x2,  # RRF_RT_REG_SZ
                 nil, nil, addr size) == 0
  elif defined(macosx):
    fileExists(getHomeDir() / "Library/LaunchAgents" / ("app." & id & ".plist"))
  else:
    let f = getConfigDir() / "autostart" / (id & ".desktop")
    fileExists(f) and "Hidden=true" notin (try: readFile(f) except IOError: "")

proc setOpenAtLogin*(on: bool; app = ""; command = ""): bool {.discardable.} =
  ## Starts the app when the user logs in (`on`), or not any more. `app`
  ## is its name ("Retro Mail"; the program's name when ""), `command` what
  ## starts it (this program when ""). Windows (the Run key), macOS (a
  ## launch agent), Linux and the BSDs (an autostart entry, freedesktop's).
  ## False on phones and in web pages, where the system decides.
  let id = appId(app)
  let cmd = if command.len > 0: command else: getAppFilename()
  try:
    when defined(wasm) or androidApp or defined(ios):
      false
    elif defined(windows):
      if on:
        let v = newWideCString("\"" & cmd & "\"")
        var w = newSeq[uint16](len(v) + 1)                   # (with its 0)
        for i in 0 ..< len(v): w[i] = uint16(v[i])
        RegSetKeyValueW(HkeyCurrentUser, newWideCString(RunKey), newWideCString(id), 1,  # REG_SZ
                        addr w[0], uint32(w.len * 2)) == 0
      else:
        let r = RegDeleteKeyValueW(HkeyCurrentUser, newWideCString(RunKey), newWideCString(id))
        r == 0 or r == 2                                     # (2: not there)
    elif defined(macosx):
      let dir = getHomeDir() / "Library/LaunchAgents"
      let f = dir / ("app." & id & ".plist")
      if on:
        createDir(dir)
        writeFile(f, """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>app.$1</string>
  <key>ProgramArguments</key><array><string>$2</string></array>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
""" % [id, cmd.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"))])
      elif fileExists(f): removeFile(f)
      true
    else:
      let dir = getConfigDir() / "autostart"
      let f = dir / (id & ".desktop")
      if on:
        createDir(dir)
        let name = if app.len > 0: app else: getAppFilename().splitFile.name
        writeFile(f, "[Desktop Entry]\nType=Application\nName=" & name & "\nExec=" &
                     (if ' ' in cmd: "\"" & cmd & "\"" else: cmd) &
                     "\nX-GNOME-Autostart-enabled=true\n")
      elif fileExists(f): removeFile(f)
      true
  except CatchableError:
    false

# ---- attention, the network, the language, the battery, the device ----------------------------------

proc requestAttention*(): bool {.discardable.} =
  ## Asks the user to look at the app while it is behind others: the
  ## taskbar's button flashes (Windows), the Dock's icon bounces (macOS),
  ## the window manager marks it (X11), the tab's title blinks (a web page).
  ## Nothing when the app is in front already. False where the system has
  ## no such sign (Wayland, phones).
  when defined(macosx) and not defined(ios):
    try:
      let app = objcSend(ObjcId, objcClass("NSApplication"), "sharedApplication")
      discard objcSend(int, app, "requestUserAttention:", 10)      # NSInformationalRequest
      true
    except CatchableError: false
  else:
    systemCall("attention", "") == "1"

when defined(windows):
  # (outside the proc: the import library is linked at the module's level)
  proc InternetGetConnectedState(flags: ptr uint32; reserved: uint32): int32 {.stdcall, winapi: "wininet", importc.}

when androidApp:
  var
    onlineAsk, meteredAsk: KeptAsk         # (0.99.35: asked off the frame, kept)
    onlineAnswer, meteredAnswer: string
    onlineKept = true
    meteredKept = false
  proc askOnline(): string {.nimcall, gcsafe.} =
    {.cast(gcsafe).}: javaStatic("org.retro.RetroSystem", "online", jactivity())
  proc askMetered(): string {.nimcall, gcsafe.} =
    {.cast(gcsafe).}: javaStatic("org.retro.RetroSystem", "metered", jactivity())

proc online*(): bool =
  ## The device has a network (as far as it can tell: a network can be
  ## there and the internet not). True when it cannot tell. (0.99.35, Android: asked off the frame
  ## every 5 seconds, the answer kept -- a download list asked it each second, a crossing into Java
  ## each time on the frame)
  when defined(wasm):
    systemCall("online", "") != "0"
  elif androidApp:
    if not javaAvailable(): return true
    if keptAsk(addr onlineAsk, 5000, askOnline, onlineAnswer, name = "system: online"):
      onlineKept = onlineAnswer != "0"
    onlineKept
  elif defined(windows):
    var f: uint32
    InternetGetConnectedState(addr f, 0) != 0
  elif defined(linux):
    # a default route (Linux): no network has none. (0.99.21: read into a buffer of its own and
    # looked through where it lies -- asked once a second while a download list ticks, its lines
    # and their fields were strings made each time)
    var buf {.global.}: array[16384, char]
    var f: File
    if not open(f, "/proc/net/route"): return true
    let n = (try: readBuffer(f, addr buf[0], buf.len) except IOError, OSError: -1)
    close(f)
    if n < 0: return true
    var i = 0
    var first = true                  # (the first line names the columns)
    while i < n:
      var e = i
      while e < n and buf[e] != '\n': inc e
      if not first:
        # (the line's first two fields: its interface, its destination)
        var a = i
        while a < e and buf[a] in {' ', '\t'}: inc a
        var b = a
        while b < e and buf[b] notin {' ', '\t'}: inc b
        var c = b
        while c < e and buf[c] in {' ', '\t'}: inc c
        var d = c
        while d < e and buf[d] notin {' ', '\t'}: inc d
        let lo = b - a == 2 and buf[a] == 'l' and buf[a + 1] == 'o'
        var zeros = d - c == 8
        if zeros:
          for k in c ..< d:
            if buf[k] != '0': zeros = false
        if zeros and not lo and d < e: return true
      first = false
      i = e + 1
    false
  else:
    true

var meteredCache: tuple[at: float; v: bool] = (-100.0, false)

when defined(macosx) or defined(ios):
  # (0.99.11: Network.framework's path monitor -- an expensive path, a phone's data or a hotspot, or
  # a constrained one, Low Data Mode -- told on a queue of the system's as it changes)
  type
    PathBlockDesc = object
      reserved, size: culong
    PathBlock = object
      isa: pointer
      flags, reserved: int32
      invoke: pointer
      descriptor: ptr PathBlockDesc
  var concreteGlobalBlockP {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]
  var pathDesc = PathBlockDesc(size: culong(sizeof(PathBlock)))
  var pathBlock = PathBlock(flags: 1'i32 shl 28, descriptor: addr pathDesc)
  var
    pathCost {.volatile.}: int     # (0 not told yet, 1 free, 2 it costs)
    pathExpensive, pathConstrained: proc (p: pointer): bool {.cdecl, gcsafe.}
    pathMonitor: pointer
  proc dispatch_get_global_queue(id: clong; flags: culong): pointer {.importc, cdecl.}

  proc onPath(b: pointer; path: pointer) {.cdecl.} =
    {.cast(gcsafe).}:
      let costs = (pathExpensive != nil and pathExpensive(path)) or
                  (pathConstrained != nil and pathConstrained(path))
      pathCost = if costs: 2 else: 1

  proc watchPath() =
    if pathMonitor != nil: return
    let lib = nativeLib("/System/Library/Frameworks/Network.framework/Network")
    let create = nativeProc[proc (): pointer {.cdecl.}](lib, "nw_path_monitor_create")
    let handler = nativeProc[proc (m, b: pointer) {.cdecl.}](lib, "nw_path_monitor_set_update_handler")
    let queue = nativeProc[proc (m, q: pointer) {.cdecl.}](lib, "nw_path_monitor_set_queue")
    let start = nativeProc[proc (m: pointer) {.cdecl.}](lib, "nw_path_monitor_start")
    pathExpensive = nativeProc[proc (p: pointer): bool {.cdecl, gcsafe.}](lib, "nw_path_is_expensive")
    pathConstrained = nativeProc[proc (p: pointer): bool {.cdecl, gcsafe.}](lib, "nw_path_is_constrained")
    if create == nil or handler == nil or queue == nil or start == nil: return
    pathMonitor = create()
    if pathMonitor == nil: return
    pathBlock.isa = addr concreteGlobalBlockP
    pathBlock.invoke = cast[pointer](onPath)
    handler(pathMonitor, addr pathBlock)
    queue(pathMonitor, dispatch_get_global_queue(0, 0))
    start(pathMonitor)

proc metered*(): bool =
  ## The network costs by what is used -- a phone's data, a hotspot, one the
  ## user marked metered: a time to fetch less (no pictures ahead, no
  ## updates). Windows 10 and later, Linux with NetworkManager, Android, a
  ## browser that tells (Data Saver, a phone's data), macOS and iOS (0.99.11:
  ## a phone's data, a hotspot, Low Data Mode -- false until the system has
  ## told, the first moment); false elsewhere, and when the system cannot
  ## tell. Asked at most every 30 seconds.
  when defined(wasm):
    systemCall("metered", "") == "1"
  elif defined(macosx) or defined(ios):
    watchPath()
    pathCost == 2
  elif androidApp:
    # (0.99.35: asked off the frame every 30 seconds, the answer kept -- false until it came)
    if javaAvailable() and keptAsk(addr meteredAsk, 30_000, askMetered, meteredAnswer, name = "system: metered"):
      meteredKept = meteredAnswer == "1"
    meteredKept
  else:
    let now = epochTime()
    if now - meteredCache.at < 30: return meteredCache.v
    var m = false
    try:
      when defined(windows):
        # (GetNetworkConnectivityHint: Windows 10 2004 and later; its cost
        # fixed or variable is metered)
        type Hint = object
          level, cost: int32
          approaching, over, roaming: uint8
        let lib = nativeLib("iphlpapi.dll")
        let f = nativeProc[proc (h: ptr Hint): uint32 {.stdcall.}](lib, "GetNetworkConnectivityHint")
        if f != nil:
          var h: Hint
          if f(addr h) == 0: m = h.cost in [2'i32, 3]
      elif defined(linux):
        let exe = findExe("busctl")
        if exe.len > 0:
          let (o, code) = execCmdEx(exe & " get-property org.freedesktop.NetworkManager " &
            "/org/freedesktop/NetworkManager org.freedesktop.NetworkManager Metered")
          # (NM_METERED_YES 1, NM_METERED_GUESS_YES 3)
          m = code == 0 and o.strip in ["u 1", "u 3"]
    except CatchableError: discard
    meteredCache = (now, m)
    m

var wokeAt: tuple[wall, mono: float] = (-1.0, -1.0)

when defined(windows):
  # (outside the proc: the import library is linked at the module's level)
  proc QueryUnbiasedInterruptTime(t: ptr uint64): int32 {.stdcall, winapi: "kernel32", importc.}

proc awakeClock(): float =
  ## (seconds of a clock that stops while the computer sleeps)
  when defined(windows):
    var t: uint64
    discard QueryUnbiasedInterruptTime(addr t)
    t.float / 10_000_000
  else:
    getMonoTime().ticks.float / 1e9

proc systemWoke*(): bool =
  ## The computer slept and woke (or its clock was set ahead) since the
  ## last time this was asked: what the app shows may be old -- mail to
  ## fetch, a connection to make again. Asked every frame, it is true in
  ## the frame after waking.
  let wall = epochTime()
  let mono = awakeClock()
  if wokeAt.wall >= 0 and (wall - wokeAt.wall) - (mono - wokeAt.mono) > 4.0: result = true
  wokeAt = (wall, mono)

when defined(windows):
  # (outside the proc: the import library is linked at the module's level)
  proc GetUserDefaultLocaleName(buf: ptr uint16; n: int32): int32 {.stdcall, winapi: "kernel32", importc.}

proc systemLanguage*(): string =
  ## The user's language, as a tag: "en-US", "ar-OM", "fr".
  result = ""         # (a value at once: see tools/writecheck.py)
  try:
    when defined(wasm):
      result = systemCall("language", "")
    elif androidApp:
      # (0.99.56, from Qaws: kept until the system says its configuration changed; it was a call into Java each time.
      # Kept by each thread for itself)
      var kept {.threadvar.}: tuple[count: int; text: string]
      let count = if systemRelays.configured != nil: systemRelays.configured().count else: -1
      if kept.text.len > 0 and count >= 0 and kept.count == count: return kept.text
      if javaAvailable(): result = javaStatic("org.retro.RetroSystem", "language")
      if result.len > 0 and result != "\0": kept = (count, result)
    elif defined(ios) or defined(macosx):
      autoreleasePool:
        let langs = objcSend(ObjcId, objcClass("NSLocale"), "preferredLanguages")
        if langs != nil and objcSend(int, langs, "count") > 0:
          result = toNim(objcSend(ObjcId, langs, "objectAtIndex:", 0))
    elif defined(windows):
      var buf: array[85, uint16]
      let n = GetUserDefaultLocaleName(addr buf[0], int32(buf.len))
      for i in 0 ..< max(0, n - 1): result.add char(buf[i] and 0x7F)
    if result.len == 0:
      for v in ["LC_ALL", "LC_MESSAGES", "LANG"]:
        # (C, POSIX and C.UTF-8 name no language: the next one, else English)
        let s = getEnv(v).split('.')[0].split('@')[0]
        if s.len > 0 and s notin ["C", "POSIX"]:
          result = s.replace('_', '-')
          break
  except CatchableError: discard
  if result.len == 0 or result == "\0": result = "en"

proc battery*(): Battery =
  ## The battery: its charge in percent (-1 when unknown) and whether it
  ## is charging (as far as the system tells).
  result.level = batteryLevel()
  try:
    when androidApp: result.charging = batteryCharging()          # (0.99.56)
    elif defined(wasm):
      result.charging = "charging" in systemCall("battery", "")
    elif defined(linux) and not androidApp:
      for kind, dir in walkDir("/sys/class/power_supply"):
        if (try: readFile(dir / "type").strip except IOError: "") == "Battery":
          result.charging = (try: readFile(dir / "status").strip except IOError: "") in ["Charging", "Full"]
          break
  except CatchableError: discard

proc revealFile*(path: string): bool {.discardable.} =
  ## Shows `path` in the system's file manager, selected (Explorer, the
  ## Finder, the desktop's file manager); in a web page and on phones, the
  ## file is handed over as `openFile` does.
  let full = absolutePath(path)
  if not fileExists(full) and not dirExists(full): return false
  try:
    when defined(wasm) or androidApp or defined(ios):
      openFile(full)
    elif defined(windows):
      discard startProcess("explorer.exe", args = ["/select," & full], options = {poUsePath} + noWindow)
      true
    elif defined(macosx):
      discard startProcess("open", args = ["-R", full], options = {poUsePath} + noWindow)
      true
    else:
      # freedesktop's FileManager1 (Nautilus, Dolphin, Nemo, Thunar...), else the folder
      let gdbus = findExe("gdbus")
      if gdbus.len > 0:
        let (_, code) = execCmdEx(quoteShell(gdbus) & " call --session --dest org.freedesktop.FileManager1" &
          " --object-path /org/freedesktop/FileManager1 --method org.freedesktop.FileManager1.ShowItems " &
          quoteShell("['file://" & full.replace("'", "%27") & "']") & " ''")
        if code == 0: return true
      openFile(full.parentDir)
  except CatchableError:
    false

proc deviceInfo*(): DeviceInfo =
  ## The device in one call (the battery and the dark look asked again
  ## each time: cheap).
  DeviceInfo(name: deviceName(), system: osVersion(), platform: platformName(),
             language: systemLanguage(),
             mobile: platformName() in ["android", "ios"] or androidApp,
             dark: systemDarkMode(), online: online(), battery: battery(),
             cpus: (when defined(wasm): (try: parseInt(systemCall("cpus", "")) except ValueError: 1)
                    else: max(1, countProcessors())))
