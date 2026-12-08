## (the kit's own, for retroui/notify and retroui/notifyat) Windows 10 and 11's toasts through
## Windows' runtime: shown now with buttons -- what is pressed while the app runs comes back --,
## or put in the system's schedule, shown at their time with the app closed. Nothing linked. The
## app is named to Windows by an AppUserModelID of its own, written once in the user's part of
## the registry (HKCU\Software\Classes\AppUserModelId: the app's name shown on its toasts).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, hashes]

proc xmlText(s: string): string =
  for c in s:
    case c
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '>': result.add "&gt;"
    of '"': result.add "&quot;"
    of '\'': result.add "&apos;"
    of '\0' .. '\x08', '\x0B', '\x0C', '\x0E' .. '\x1F': discard   # (not in XML)
    else: result.add c

proc toastXml*(title, body: string; actions: openArray[string] = []; serial = 0;
               icon = ""): string =
  ## A toast's XML: its title and body, its picture beside them (a file), and its buttons --
  ## each pressed with "`serial`:`index`" as its arguments.
  result = "<toast launch=\"" & $serial & ":-1\"><visual><binding template=\"ToastGeneric\">" &
           "<text>" & xmlText(title) & "</text><text>" & xmlText(body) & "</text>"
  if icon.len > 0:
    result.add "<image placement=\"appLogoOverride\" src=\"file:///" &
               xmlText(icon.replace('\\', '/')) & "\"/>"
  result.add "</binding></visual>"
  if actions.len > 0:
    result.add "<actions>"
    for i, a in actions[0 ..< min(actions.len, 5)]:
      result.add "<action content=\"" & xmlText(a) & "\" arguments=\"" & $serial & ":" & $i &
                 "\" activationType=\"foreground\"/>"
    result.add "</actions>"
  result.add "</toast>"

proc scheduleId*(tag: string; k = 0): string =
  ## (a scheduled toast's id: Windows keeps them short -- the tag's hash, then which of its times)
  toHex(cast[uint64](hash(tag)) and 0xFFFFFFFFFF'u64, 10) & "-" & $k

when defined(windows):
  import std/[os, locks, widestrs, times]
  import wincom
  import uirelays/drivers/winimport
  from uirelays/input import interruptWaitEvent

  const
    IidToastStatics = guid"50ac103f-d235-4598-bbef-98fe4d1a3ad4"
    IidToastFactory = guid"04124b20-82c6-4229-b109-fd9ed4662b53"
    IidToast2 = guid"9dfb9fd1-143a-490e-90bf-b9fba7132de7"
    IidScheduledFactory = guid"e7bed191-0bb9-4189-8394-31761b476fd7"
    IidScheduled = guid"79f577f8-0de7-48cd-9740-9b370490c838"
    IidActivatedArgs = guid"e3bf92f3-c197-436f-8265-0625824f8dac"
    IidActivatedHandler = guid"ab54de2d-97d9-5528-b6ad-105afe156530"  # (TypedEventHandler<ToastNotification, Object>)
    IidXmlDocument = guid"f7f3a506-1e87-42d6-bcfb-b8c809fa5494"
    IidXmlIO = guid"6cd0e74e-ee65-4489-9ebf-ca43e87ba637"
    IidActivation = guid"00000035-0000-0000-c000-000000000046"       # IActivationFactory

  proc RegCreateKeyExW(key: pointer; sub: WideCString; reserved: uint32; cls: pointer;
                       opts, sam: uint32; sec: pointer; res: ptr pointer; disp: ptr uint32): int32
    {.stdcall, winapi: "advapi32", importc.}
  proc RegSetValueExW(key: pointer; name: WideCString; reserved, kind: uint32; data: pointer;
                      n: uint32): int32 {.stdcall, winapi: "advapi32", importc.}
  proc RegCloseKey(key: pointer): int32 {.stdcall, winapi: "advapi32", importc.}

  var
    tried = false
    notifier, xmlMaker, toastMaker, scheduledMaker: Com
    shown: seq[tuple[serial: int; tag: string; actions: seq[string]]]
    serials = 0
    pressLock: Lock
    pressed: seq[string]          ## ("serial:index" -- written by Windows' threads, under the lock)

  initLock(pressLock)

  proc appId(): string =
    ## (the app's AppUserModelID: its program's name)
    var n = getAppFilename().splitFile.name
    for c in n.mitems:
      if c notin {'a'..'z', 'A'..'Z', '0'..'9', '.', '-', '_'}: c = '-'
    "Retro.Toasts." & n

  proc register(name: string) =
    ## (the app's AppUserModelID written in the user's registry, its name the one shown)
    let hkcu = cast[pointer](int(cast[int32](0x80000001'u32)))      # (HKEY_CURRENT_USER)
    var key: pointer
    if RegCreateKeyExW(hkcu, newWideCString("Software\\Classes\\AppUserModelId\\" & appId()), 0,
                       nil, 0, 0x20006, nil, addr key, nil) != 0: return   # (KEY_WRITE)
    let v = newWideCString(name)
    let p: WideCString = v
    discard RegSetValueExW(key, newWideCString("DisplayName"), 0, 1, cast[pointer](p),
                           uint32((v.len + 1) * 2))                  # (REG_SZ)
    discard RegCloseKey(key)

  proc ready(name: string): bool =
    ## (the notifier and the makers of what it shows, made once)
    if not tried:
      tried = true
      register(if name.len > 0: name else: getAppFilename().splitFile.name)
      var statics: Com
      if winrtFactory("Windows.UI.Notifications.ToastNotificationManager", IidToastStatics, statics):
        let id = hstring(appId())
        discard statics.call(7, proc (this: Com; id: pointer; r: ptr Com): HRESULT {.stdcall, gcsafe.})(
          statics, id, addr notifier)                                 # (CreateToastNotifierWithId)
        freeHstring(id)
        statics.release()
      discard winrtFactory("Windows.Data.Xml.Dom.XmlDocument", IidActivation, xmlMaker)
      discard winrtFactory("Windows.UI.Notifications.ToastNotification", IidToastFactory, toastMaker)
      discard winrtFactory("Windows.UI.Notifications.ScheduledToastNotification", IidScheduledFactory,
                           scheduledMaker)
    notifier != nil and xmlMaker != nil

  proc document(xml: string): Com =
    ## (an XmlDocument of `xml`, to be let go; nil when it is not one)
    var inst, io: Com
    if not succeeded(xmlMaker.call(6, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(
         xmlMaker, addr inst)) or inst == nil: return nil
    if inst.queryInterface(IidXmlIO, io):
      let h = hstring(xml)
      let ok = succeeded(io.call(6, proc (this: Com; s: pointer): HRESULT {.stdcall, gcsafe.})(io, h))
      freeHstring(h)
      io.release()
      if ok: discard inst.queryInterface(IidXmlDocument, result)
    inst.release()

  proc onActivated(c: ptr Callback; sender, args: pointer): HRESULT {.nimcall, gcsafe.} =
    ## (a toast's button or its body pressed, on a thread of Windows')
    var a: Com
    if args == nil or not cast[Com](args).queryInterface(IidActivatedArgs, a): return 0
    var h: pointer
    if succeeded(a.call(6, proc (this: Com; r: ptr pointer): HRESULT {.stdcall, gcsafe.})(a, addr h)):
      {.cast(gcsafe).}:
        let s = hstringText(h)
        freeHstring(h)
        withLock pressLock: pressed.add s
      interruptWaitEvent()                                            # (the app's frame: it asks)
    a.release()
    0

  proc showToast*(title, body, tag: string; actions: openArray[string]; icon = "";
                  app = ""): bool =
    ## A toast shown now (`tag`: it takes the place of the last one of that tag), with buttons;
    ## false when the system has no toasts here.
    if not ready(app) or toastMaker == nil: return false
    inc serials
    let doc = document(toastXml(title, body, actions, serials, icon))
    if doc == nil: return false
    var toast: Com
    if succeeded(toastMaker.call(6, proc (this: Com; d: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(
         toastMaker, doc, addr toast)) and toast != nil:
      var t2: Com
      if tag.len > 0 and toast.queryInterface(IidToast2, t2):
        let h = hstring(tag[0 ..< min(tag.len, 64)])
        discard t2.call(6, proc (this: Com; s: pointer): HRESULT {.stdcall, gcsafe.})(t2, h)
        freeHstring(h)
        t2.release()
      if actions.len > 0:
        shown.add (serials, tag, @actions)
        if shown.len > 64: shown.delete(0)
        let cb = newCallback(0, nil, onActivated, [IidActivatedHandler])
        var token: int64
        discard toast.call(11, proc (this: Com; h: ptr Callback; t: ptr int64): HRESULT {.stdcall, gcsafe.})(
          toast, cb, addr token)                                      # (add_Activated)
        cast[Com](cb).release()                                       # (the toast holds it now)
      result = succeeded(notifier.call(6, proc (this: Com; t: Com): HRESULT {.stdcall, gcsafe.})(
        notifier, toast))                                             # (Show)
      toast.release()
    doc.release()

  proc pressedToasts*(): seq[tuple[tag, action: string]] =
    ## The buttons pressed on the app's toasts since it was last asked (while it runs).
    var got: seq[string]
    withLock pressLock: swap(got, pressed)
    for s in got:
      let p = s.split(':')
      if p.len != 2: continue
      let serial = try: parseInt(p[0]) except ValueError: -1
      let i = try: parseInt(p[1]) except ValueError: -1
      for e in shown:
        if e.serial == serial and i >= 0 and i < e.actions.len: result.add (e.tag, e.actions[i])

  proc scheduleToast*(at: Time; title, body, id: string; app = ""): bool =
    ## A toast put in the system's schedule: shown at `at`, the app running or not. `id`: to take
    ## it out again (`unscheduleToasts`).
    if at <= getTime() or not ready(app) or scheduledMaker == nil: return false
    let doc = document(toastXml(title, body))
    if doc == nil: return false
    # (Windows' DateTime: 100 ns since 1601)
    let when1601 = at.toUnix * 10_000_000 + at.nanosecond div 100 + 116444736000000000'i64
    var st: Com
    if succeeded(scheduledMaker.call(6, proc (this: Com; d: Com; t: int64; r: ptr Com): HRESULT
                   {.stdcall, gcsafe.})(scheduledMaker, doc, when1601, addr st)) and st != nil:
      let h = hstring(id)
      discard st.call(10, proc (this: Com; s: pointer): HRESULT {.stdcall, gcsafe.})(st, h)   # (put_Id)
      freeHstring(h)
      result = succeeded(notifier.call(9, proc (this: Com; t: Com): HRESULT {.stdcall, gcsafe.})(
        notifier, st))                                                # (AddToSchedule)
      st.release()
    doc.release()

  proc unscheduleToasts*(prefix: string) =
    ## The app's scheduled toasts whose id starts with `prefix` taken out of the schedule.
    if not ready(""): return
    var list: Com
    if not succeeded(notifier.call(11, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(
         notifier, addr list)) or list == nil: return
    var n: uint32
    discard list.call(7, proc (this: Com; n: ptr uint32): HRESULT {.stdcall, gcsafe.})(list, addr n)
    for i in 0'u32 ..< n:
      var item, st: Com
      if not succeeded(list.call(6, proc (this: Com; i: uint32; r: ptr Com): HRESULT {.stdcall, gcsafe.})(
           list, i, addr item)) or item == nil: continue
      if item.queryInterface(IidScheduled, st):
        var h: pointer
        if succeeded(st.call(11, proc (this: Com; r: ptr pointer): HRESULT {.stdcall, gcsafe.})(st, addr h)):
          if hstringText(h).startsWith(prefix):
            discard notifier.call(10, proc (this: Com; t: Com): HRESULT {.stdcall, gcsafe.})(notifier, st)
          freeHstring(h)
        st.release()
      item.release()
    list.release()
