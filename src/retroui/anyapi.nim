## Anything the system or the hardware can answer, asked by its name (0.99.60): no binding to
## write, no types to look up, one line each. What comes back is a `JsonNode`, null where there is
## no such thing -- `apiError()` says why -- and nothing here raises. (What the kit already asks
## for you -- the battery, the network, notifications, the camera... -- is in docs/system.md: look
## there first; this is for the rest.)
##
## .. code-block:: nim
##   import retroui, retroui/anyapi
##
##   # Linux, the BSDs: any service of the desktop's and of the system's (D-Bus)
##   let percent = busGet("org.freedesktop.UPower", "/org/freedesktop/UPower/devices/DisplayDevice",
##                        "org.freedesktop.UPower.Device.Percentage").getFloat
##   busListen("org.freedesktop.login1", "/org/freedesktop/login1",
##             "org.freedesktop.login1.Manager.PrepareForSleep",
##             proc (a: JsonNode) = (if a[0].getBool: saveAll()))
##
##   # Windows: any program or part of Windows made for scripts (COM), the hardware's list (WMI)
##   comObject("Shell.Application").comCall("MinimizeAll")
##   for d in wmi("SELECT Name, Size FROM Win32_DiskDrive"): echo d["Name"].getStr
##   echo registryGet(r"HKLM\HARDWARE\DESCRIPTION\System\CentralProcessor\0", "ProcessorNameString")
##
##   # a web page: anything of the browser's
##   let cores = jsGet("navigator.hardwareConcurrency").getInt
##   jsAsk("navigator.storage.estimate", proc (r: JsonNode) = used = r{"usage"}.getInt)
##
##   # Android: what the system calls back (what it is asked: `javaStatic`, `javaCall`)
##   javaReceive("android.intent.action.HEADSET_PLUG", proc (extras: JsonNode) =
##     plugged = extras{"state"}.getInt == 1)
##
##   # macOS, iOS: what the system says to every app that listens (what it is asked: `objcSend`)
##   appleListen("NSWorkspaceDidWakeNotification", proc () = refresh(), acWorkspace)
##
## Each compiles on every system and answers null (or does nothing) where it does not belong:
## `when` is only for keeping a call out of the program. A call waits for its answer -- most take
## less than a millisecond, a service that must be started first may take a second: ask those from
## a `job`. Listeners are called on the app's own thread, as a frame begins.
##
## It takes in `retroui/native`: C libraries, Java and Objective-C asked directly.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[json, strutils, tables]
import native
export native, json

const onBus = not defined(windows) and not defined(macosx) and not defined(ios) and
              not defined(android) and not defined(wasm) and not defined(emscripten)

var lastApiError {.threadvar.}: string

proc apiError*(): string = lastApiError
  ## Why the last call of this thread's answered null ("" when it worked).

proc failed(why: string): JsonNode =
  lastApiError = why
  newJNull()

proc notHere(what: string): JsonNode = failed(what & " is not on this system")

# ---- Linux, the BSDs: the services on the bus ------------------------------------------------------

when onBus:
  import std/[os, posix, sets]
  import uirelays/dbus
  import uirelays/input
  from core import nil

  const Deep = 48                    # (values inside values: no message goes further)

  type TypeAt = tuple[a, b: int]

  proc typeEnd(s: string; i: int; deep = 0): int =
    ## The end of the one complete type at `s[i]` (-1: none).
    if i >= s.len or deep > Deep: return -1
    case s[i]
    of 'a': typeEnd(s, i + 1, deep + 1)
    of '(', '{':
      let shut = if s[i] == '(': ')' else: '}'
      var j = i + 1
      while j < s.len and s[j] != shut:
        j = typeEnd(s, j, deep + 1)
        if j < 0: return -1
      if j < s.len: j + 1 else: -1
    of 'y', 'b', 'n', 'q', 'i', 'u', 'x', 't', 'd', 's', 'o', 'g', 'v', 'h': i + 1
    else: -1

  iterator types(s: string): string =
    var i = 0
    while i < s.len:
      let e = typeEnd(s, i)
      if e < 0: break
      yield s[i ..< e]
      i = e

  proc alignOf(t: string): int =
    case (if t.len > 0: t[0] else: 'y')
    of 'y', 'g', 'v': 1
    of 'n', 'q': 2
    of 'x', 't', 'd', '(', '{': 8
    else: 4

  proc sixteen(r: var DBusReader): uint16 =
    r.align(2)
    let (a, b) = (uint16(r.u8()), uint16(r.u8()))
    if r.big: a shl 8 or b else: b shl 8 or a

  proc fromBus(r: var DBusReader; t: string; deep = 0): JsonNode =
    ## One value of type `t` as JSON.
    if t.len == 0 or deep > Deep:
      r.bad = true
    if r.bad: return newJNull()
    result = newJNull()
    case t[0]
    of 'y': result = %int(r.u8())
    of 'b': result = %r.boolean()
    of 'n': result = %int(cast[int16](r.sixteen()))
    of 'q': result = %int(r.sixteen())
    of 'i': result = %int(r.i32())
    of 'u', 'h': result = %int64(r.u32())
    of 'x': result = %cast[int64](r.u64())
    of 't':
      let v = r.u64()
      result = if v <= uint64(int64.high): %int64(v) else: %float(v)
    of 'd': result = %r.f64()
    of 's', 'o': result = %r.str()
    of 'g': result = %r.sig()
    of 'v':
      let s = r.sig()
      if typeEnd(s, 0) != s.len: r.bad = true
      result = fromBus(r, s, deep + 1)
    of 'a':
      let n = r.length
      let e = t[1 .. ^1]
      r.align(alignOf(e))
      if e.len == 0 or n < 0 or n > r.data.len - r.pos:
        r.bad = true
        return newJNull()
      let last = r.pos + n
      if e == "y":                          # (bytes: a file's name, a network's: text)
        var s = r.data[r.pos ..< last]
        r.pos = last
        s.removeSuffix('\0')
        return %s
      if e[0] == '{':
        let k = typeEnd(e, 1)
        if k < 0:
          r.bad = true
          return newJNull()
        let (kt, vt) = (e[1 ..< k], e[k .. ^2])
        result = newJObject()
        while r.pos < last and not r.bad:
          r.align(8)
          let key = fromBus(r, kt, deep + 1)
          let v = fromBus(r, vt, deep + 1)
          if not r.bad: result[if key.kind == JString: key.getStr else: $key] = v
      else:
        result = newJArray()
        while r.pos < last and not r.bad:
          let v = fromBus(r, e, deep + 1)
          if not r.bad: result.add v
    of '(':
      r.align(8)
      result = newJArray()
      for f in types(t[1 .. ^2]): result.add fromBus(r, f, deep + 1)
    else:
      r.bad = true

  proc values(m: DBusMsg): JsonNode =
    ## A message's values, in an array.
    result = newJArray()
    var r = m.reader()
    for t in types(m.sig):
      let v = fromBus(r, t)
      if r.bad: break
      result.add v

  proc guessed(v: JsonNode): string =
    ## The type a value goes in where nothing says which.
    case v.kind
    of JString: "s"
    of JBool: "b"
    of JFloat: "d"
    of JInt: (if v.num in int64(int32.low) .. int64(int32.high): "i" else: "x")
    of JObject: (if v.hasKey("$as"): v["$as"].getStr else: "a{sv}")
    of JArray:
      var same = v.len > 0
      for e in v:
        if e.kind != JString: same = false
      if same or v.len == 0: "as" else: "av"
    of JNull: "s"

  proc putBytes(w: var DBusWriter; v: uint16) =
    w.pad(2)
    w.u8(uint8(v and 255))
    w.u8(uint8(v shr 8))

  proc toBus(w: var DBusWriter; t: string; v: JsonNode; deep = 0) =
    ## `v` written as type `t` (raises ValueError where it does not fit: caught in `asked`).
    template want(ok: bool) =
      if not ok: raise newException(ValueError, $v & " is no \"" & t & "\" (D-Bus's type)")
    want(t.len > 0 and deep <= Deep)
    var v = v
    if v.kind == JObject and v.hasKey("$as") and t != "v": v = v{"value"}
    template whole(lo, hi: untyped): int64 =
      want(v.kind == JInt or (v.kind == JFloat and v.fnum == float(int64(v.fnum))))
      let n = if v.kind == JInt: v.num else: int64(v.fnum)
      want(n >= int64(lo) and n <= int64(hi))
      n
    case t[0]
    of 'y': w.u8(uint8(whole(0, 255)))
    of 'b':
      want(v.kind == JBool)
      w.boolean(v.bval)
    of 'n': w.putBytes(cast[uint16](int16(whole(int16.low, int16.high))))
    of 'q': w.putBytes(uint16(whole(0, 65535)))
    of 'i', 'h': w.i32(int32(whole(int32.low, int32.high)))
    of 'u': w.u32(uint32(whole(0, uint32.high)))
    of 'x': w.u64(cast[uint64](whole(int64.low, int64.high)))
    of 't': w.u64(uint64(whole(0, int64.high)))
    of 'd':
      want(v.kind in {JInt, JFloat})
      w.f64(v.getFloat)
    of 's', 'o':
      want(v.kind in {JString, JNull})
      w.str(v.getStr)
    of 'g':
      want(v.kind == JString and v.str.len < 256)
      w.sig(v.str)
    of 'v':
      let s = guessed(v)
      want(typeEnd(s, 0) == s.len)
      w.sig(s)
      w.toBus(s, v, deep + 1)
    of 'a':
      let e = t[1 .. ^1]
      let a = w.beginArray(alignOf(e))
      if e == "y" and v.kind == JString:
        for ch in v.str: w.u8(uint8(ch))
      elif e.len > 0 and e[0] == '{':
        want(v.kind in {JObject, JNull} or (v.kind == JArray and v.len == 0))
        let k = typeEnd(e, 1)
        want(k > 0)
        if v.kind == JObject:
          for key, x in v:
            w.struct()
            w.toBus(e[1 ..< k], if e[1] in {'s', 'o', 'g'}: %key else: parseJson(key), deep + 1)
            w.toBus(e[k .. ^2], x, deep + 1)
      else:
        want(v.kind in {JArray, JNull})
        for x in v: w.toBus(e, x, deep + 1)
      w.endArray(a)
    of '(':
      want(v.kind == JArray)
      w.struct()
      var i = 0
      for f in types(t[1 .. ^2]):
        want(i < v.len)
        w.toBus(f, v[i], deep + 1)
        inc i
      want(i == v.len)
    else: want(false)

  # -- the two buses, a connection of each to a thread's name

  type Bus = enum bSession, bSystem

  type Listener = object
    bus: Bus
    path, iface, member: string
    cb: proc (args: JsonNode) {.closure.}

  var
    conns: array[Bus, DBusConn]           # (the app's own thread's; another's is its call's alone)
    where: Table[string, Bus]             # (which bus a service was found on)
    known: Table[string, string]          # (a method's or a property's types, from the service itself)
    listeners: seq[Listener]
    listening: bool
    mainThread = getThreadId()

  proc opened(b: Bus): DBusConn =
    case b
    of bSession: sessionBus()
    of bSystem:
      let to = getEnv("DBUS_SYSTEM_BUS_ADDRESS")
      if to.len > 0: connectBus(to)
      else:
        let c = connectBus("unix:path=/run/dbus/system_bus_socket")
        if c != nil: c else: connectBus("unix:path=/var/run/dbus/system_bus_socket")

  template withBus(b: Bus; c, body: untyped) =
    ## `c` the bus's connection: kept for the app's thread, a call's own on another's.
    block:
      let own = getThreadId() == mainThread
      {.cast(gcsafe).}:
        if own and (conns[b] == nil or conns[b].fd < 0):
          conns[b] = opened(b)
          if conns[b] != nil:
            for l in listeners:
              if l.bus == b: askSignals(conns[b], l)
        let c {.inject.} = if own: conns[b] else: opened(b)
        if c != nil:
          try: body
          finally:
            if not own: c.close()

  proc askSignals(c: DBusConn; l: Listener) =
    var w: DBusWriter
    w.str("type='signal',path='" & l.path & "',interface='" & l.iface & "',member='" & l.member & "'")
    c.call("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "AddMatch", "s", w.buf,
           noReply = true)

  proc hearing(b: Bus; m: DBusMsg) =
    if m.kind != dkSignal: return
    for l in listeners:                    # (a copy is not needed: one added meanwhile is at the end)
      if l.bus == b and l.path == m.path and l.iface == m.iface and l.member == m.member: l.cb(values(m))

  proc hearAll(): bool =
    for b in Bus:
      if conns[b] != nil and conns[b].fd >= 0:
        for m in conns[b].receive():
          if m.kind == dkSignal:
            hearing(b, m)
            result = true

  proc heardFds(): seq[cint] {.nimcall, gcsafe.} =
    {.cast(gcsafe).}:
      if listeners.len > 0:
        for c in conns:
          if c != nil and c.fd >= 0: result.add c.fd

  proc heardReady(): bool {.nimcall, gcsafe.} =
    {.cast(gcsafe).}: hearAll()

  proc parted(member: string): tuple[iface, name: string] =
    let i = member.rfind('.')
    if i < 0: ("", member) else: (member[0 ..< i], member[i + 1 .. ^1])

  proc attr(tag, name: string): string =
    ## (an XML tag's attribute)
    for q in ['"', '\'']:
      let i = tag.find(name & "=" & q)
      if i >= 0:
        let a = i + name.len + 2
        let b = tag.find(q, a)
        if b > a: return tag[a ..< b]

  proc typesIn(xml, iface, name: string; prop: bool): string =
    ## The types a method takes, or a property has, from what the service says of itself ("?":
    ## it does not say).
    var i = xml.find("<interface name=\"" & iface & "\"")
    if i < 0: i = xml.find("<interface name='" & iface & "'")
    if i < 0: return "?"
    var last = xml.find("</interface>", i)
    if last < 0: last = xml.len
    let what = if prop: "<property " else: "<method "
    while true:
      i = xml.find(what, i)
      if i < 0 or i > last: return "?"
      let e = xml.find('>', i)
      if e < 0: return "?"
      let tag = xml[i .. e]
      i = e
      if attr(tag, "name") != name: continue
      if prop: return attr(tag, "type")
      if tag.endsWith("/>"): return ""
      let stop = xml.find("</method>", e)
      while true:
        let a = xml.find("<arg ", i)
        if a < 0 or a > stop: return
        i = xml.find('>', a)
        if i < 0: return
        let arg = xml[a .. i]
        if attr(arg, "direction") != "out": result.add attr(arg, "type")

  proc typesOf(c: DBusConn; service, path, iface, name: string; prop: bool): string =
    let key = service & " " & path & " " & iface & "." & name
    {.cast(gcsafe).}:
      if getThreadId() == mainThread and key in known: return known[key]
    let m = c.callWait(service, path, "org.freedesktop.DBus.Introspectable", "Introspect")
    result = "?"
    if m.kind == dkMethodReturn and m.sig == "s":
      var r = m.reader()
      result = typesIn(r.str(), iface, name, prop)
    {.cast(gcsafe).}:
      if getThreadId() == mainThread: known[key] = result

  proc asked(service, path, iface, name: string; args: openArray[JsonNode]; sig = "";
             timeoutMs: int): JsonNode =
    ## The call, on the bus the service is on.
    if iface.len == 0:
      return failed("the interface is missing: \"org.example.Thing." & name & "\", not \"" & name & "\"")
    lastApiError = ""
    var order = [bSession, bSystem]
    {.cast(gcsafe).}:
      if getThreadId() == mainThread and where.getOrDefault(service) == bSystem: order = [bSystem, bSession]
    var why = "no bus here"
    for b in order:
      withBus(b, c):
        var t = sig
        if t.len == 0 and args.len > 0:
          t = c.typesOf(service, path, iface, name, false)
          if t == "?":
            t = ""
            for a in args: t.add guessed(a)
        var w: DBusWriter
        try:
          var i = 0
          for e in types(t):
            if i >= args.len: raise newException(ValueError, "")
            w.toBus(e, args[i])
            inc i
          if i != args.len: raise newException(ValueError, "")
        except CatchableError as e:
          return failed(if e.msg.len > 0: e.msg else: name & " takes \"" & t & "\", not " & $args.len & " value(s)")
        let m = c.callWait(service, path, iface, name, t, w.buf, timeoutMs)
        {.cast(gcsafe).}:
          if getThreadId() == mainThread and listeners.len > 0:
            if c.queue.len > 0: core.wakeIn(0)      # (a signal came meanwhile: heard as the next frame begins)
          else: c.queue.setLen 0
        case m.kind
        of dkMethodReturn:
          {.cast(gcsafe).}:
            if getThreadId() == mainThread: where[service] = b
          let v = values(m)
          return if v.len == 0: newJNull() elif v.len == 1: v[0] else: v
        of dkError:
          var r = m.reader()
          why = m.errorName & (if m.sig.startsWith("s"): ": " & r.str() else: "")
          if m.errorName notin ["org.freedesktop.DBus.Error.ServiceUnknown",
                                "org.freedesktop.DBus.Error.NameHasNoOwner"]: return failed(why)
        else: why = service & " did not answer"
    failed(why)

proc busAs*(sig: string; v: JsonNode): JsonNode =
  ## A value for a D-Bus service in the type `sig` says, where the service takes any (a variant)
  ## and wants this one: `busAs("u", %5)`. (An int goes as "i", a text as "s", an object as
  ## "a{sv}" by themselves.)
  %*{"$as": sig, "value": v}

proc busCall*(service, path, member: string; args: varargs[JsonNode, `%`]): JsonNode {.discardable.} =
  ## (Linux, the BSDs) The method `member` -- its interface and its name, "org.example.Thing.Do"
  ## -- of the object at `path` of a D-Bus `service`, asked with `args`, whose types are taken from
  ## the service's own description: what it answers, one value or an array of several, null for
  ## none. The user's bus is asked first, then the system's.
  ##
  ## .. code-block:: nim
  ##   busCall("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
  ##           "org.freedesktop.portal.OpenURI.OpenURI", "", "https://nim-lang.org", newJObject())
  when onBus:
    let (iface, name) = parted(member)
    asked(service, path, iface, name, args, timeoutMs = 5000)
  else:
    discard (path, member, args.len)
    notHere(service)

proc busGet*(service, path, property: string): JsonNode =
  ## (Linux, the BSDs) A property of an object of a D-Bus service: "org.example.Thing.Name", its
  ## interface and its name; every one of the interface's, as an object, for "org.example.Thing.*".
  when onBus:
    let (iface, name) = parted(property)
    if name == "*":
      asked(service, path, "org.freedesktop.DBus.Properties", "GetAll", [%iface], "s", 3000)
    else:
      asked(service, path, "org.freedesktop.DBus.Properties", "Get", [%iface, %name], "ss", 3000)
  else:
    discard (path, property)
    notHere(service)

proc busSet*(service, path, property: string; value: JsonNode): bool {.discardable.} =
  ## (Linux, the BSDs) Sets a property of an object of a D-Bus service (`busGet`); false when it
  ## did not take it (`apiError`).
  when onBus:
    let (iface, name) = parted(property)
    var v = value
    var t = "?"                            # (its type from the service: "i" where it wants "u" is refused)
    if not (v.kind == JObject and v.hasKey("$as")):
      for b in Bus:
        if t == "?":
          withBus(b, c): t = c.typesOf(service, path, iface, name, true)
      if t.len > 0 and t != "?": v = busAs(t, value)
    discard asked(service, path, "org.freedesktop.DBus.Properties", "Set", [%iface, %name, v], "ssv", 3000)
    lastApiError.len == 0
  else:
    discard (path, property, value)
    discard notHere(service)
    false

proc busListen*(service, path, member: string; heard: proc (args: JsonNode) {.closure.}): bool {.discardable.} =
  ## (Linux, the BSDs) `heard` called with each signal `member` ("org.example.Thing.Changed") of
  ## the object at `path` of a D-Bus service, its values in an array, on the app's thread. Once,
  ## as the app starts; false where there is no such service. ("...DBus.Properties.PropertiesChanged"
  ## tells each change of an object's properties.)
  when onBus:
    let (iface, name) = parted(member)
    # (which bus: the one that knows the service -- running, or started by the first call)
    var found = false
    for b in Bus:
      withBus(b, c):
        var w: DBusWriter
        w.str(service)
        let m = c.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                           "NameHasOwner", "s", w.buf)
        var r = m.reader()
        var here = m.kind == dkMethodReturn and r.boolean()
        if not here:
          let l = c.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                             "ListActivatableNames")
          if l.kind == dkMethodReturn:
            for n in values(l)[0]:
              if n.getStr == service: here = true
        if here:
          let l = Listener(bus: b, path: path, iface: iface, member: name, cb: heard)
          askSignals(c, l)
          listeners.add l
          found = true
      if found: break
    if found and not listening:
      listening = true
      addWaitSource(heardFds, heardReady)
      core.beginFrameHooks.add proc () {.nimcall.} = discard hearAll()
    lastApiError = if found: "" else: "no service " & service
    found
  else:
    discard (path, member, heard)
    discard notHere(service)
    false

# ---- Windows: objects made for scripts, the hardware's list, the registry ---------------------------

when defined(windows):
  import std/widestrs
  import wincom
  import uirelays/drivers/winimport

  type
    Variant {.bycopy.} = object
      vt, r1, r2, r3: uint16
      a, b: pointer                        # (a number, a text or an object in `a`)
    DispParams {.bycopy.} = object
      args: ptr Variant
      named: ptr int32
      n, nNamed: uint32
    ExcepInfo {.bycopy.} = object
      code, reserved: uint16
      source, text, help: pointer
      helpAt: uint32
      more, fill: pointer
      scode: HRESULT

  const
    IidDispatch = guid"00020400-0000-0000-c000-000000000046"
    IidEnum = guid"00020404-0000-0000-c000-000000000046"
    IidNull = Guid()
    AskMethod = 1'u16
    AskGet = 2'u16
    AskPut = 4'u16

  proc CLSIDFromProgID(name: WideCString; c: ptr Guid): HRESULT {.stdcall, winapi: "ole32", importc.}
  proc CoGetObject(name: WideCString; opts: pointer; iid: ptr Guid; o: ptr Com): HRESULT
    {.stdcall, winapi: "ole32", importc.}
  proc CoCreateAny(c: ptr Guid; outer: pointer; ctx: uint32; iid: ptr Guid; o: ptr Com): HRESULT
    {.stdcall, winapi: "ole32", importc: "CoCreateInstance".}
  proc VariantClear(v: ptr Variant): HRESULT {.stdcall, winapi: "oleaut32", importc.}
  proc VariantChangeType(to, v: ptr Variant; flags, vt: uint16): HRESULT {.stdcall, winapi: "oleaut32", importc.}
  proc SafeArrayGetDim(a: pointer): uint32 {.stdcall, winapi: "oleaut32", importc.}
  proc SafeArrayGetLBound(a: pointer; dim: uint32; n: ptr int32): HRESULT {.stdcall, winapi: "oleaut32", importc.}
  proc SafeArrayGetUBound(a: pointer; dim: uint32; n: ptr int32): HRESULT {.stdcall, winapi: "oleaut32", importc.}
  proc SafeArrayGetElement(a: pointer; at: ptr int32; v: pointer): HRESULT {.stdcall, winapi: "oleaut32", importc.}
  proc SysStringLen(b: pointer): uint32 {.stdcall, winapi: "oleaut32", importc.}
  proc RegGetValueW(key: int; sub, name: WideCString; flags: uint32; kind: ptr uint32; data: pointer;
                    size: ptr uint32): int32 {.stdcall, winapi: "advapi32", importc.}

type
  ComObject* = object
    ## (Windows) An object of a program's or of Windows' own that scripts can use (`comObject`);
    ## let go of by itself.
    when defined(windows):
      p: Com

when defined(windows):
  when defined(nimAllowNonVarDestructor):
    proc `=destroy`(o: ComObject) =
      if o.p != nil: o.p.release()
  else:
    proc `=destroy`(o: var ComObject) =
      if o.p != nil: o.p.release()
  proc `=copy`(to: var ComObject; o: ComObject) =
    if to.p == o.p: return
    if o.p != nil: o.p.addRef()
    `=destroy`(to)
    wasMoved(to)
    to.p = o.p

  proc textOf(b: pointer): string =
    if b == nil or SysStringLen(b) == 0: "" else: wideOf(b)

  proc fromVariant(v: var Variant; deep = 0): JsonNode =
    ## (an object in it: null -- `comCallObj`, `comGetObj` hand those over)
    let raw = cast[uint64](v.a)
    if (v.vt and 0x2000) != 0 and deep < 4:      # (an array: of one dimension)
      let arr = if (v.vt and 0x4000) != 0: cast[ptr pointer](v.a)[] else: v.a
      if arr == nil or SafeArrayGetDim(arr) != 1: return newJNull()
      result = newJArray()
      var lo, hi: int32
      discard SafeArrayGetLBound(arr, 1, addr lo)
      discard SafeArrayGetUBound(arr, 1, addr hi)
      for i in lo .. hi:
        var at = i
        var e: Variant
        let kind = v.vt and 0x0fff
        if not succeeded(SafeArrayGetElement(arr, addr at, if kind == 12: cast[pointer](addr e) else: cast[pointer](addr e.a))): break
        if kind != 12: e.vt = kind
        result.add fromVariant(e, deep + 1)
        discard VariantClear(addr e)
      return
    case v.vt
    of 0, 1: newJNull()
    of 2: %int(cast[int16](raw and 0xffff))
    of 3, 22, 10: %int(cast[int32](raw and 0xffffffff'u64))
    of 4: %float(cast[float32](uint32(raw and 0xffffffff'u64)))
    of 5: %cast[float](cast[ptr uint64](addr v.a)[])
    of 8: %textOf(v.a)
    of 11: %((raw and 0xffff) != 0)
    of 16: %int(cast[int8](raw and 0xff))
    of 17: %int(raw and 0xff)
    of 18: %int(raw and 0xffff)
    of 19, 23: %int64(raw and 0xffffffff'u64)
    of 20: %cast[int64](cast[ptr uint64](addr v.a)[])
    of 21:
      let n = cast[ptr uint64](addr v.a)[]
      if n <= uint64(int64.high): %int64(n) else: %float(n)
    else:
      # (a date, money, a decimal...: as Windows writes it)
      var t: Variant
      let ok = succeeded(VariantChangeType(addr t, addr v, 0, 8))
      let s = if ok: textOf(t.a) else: ""
      if ok: discard VariantClear(addr t)
      if ok: %s else: newJNull()

  proc toVariant(v: JsonNode): Variant =
    case v.kind
    of JString:
      result.vt = 8
      result.a = bstr(v.str)
    of JBool:
      result.vt = 11
      result.a = cast[pointer](if v.bval: 0xffff else: 0)
    of JInt:
      if v.num in int64(int32.low) .. int64(int32.high):
        result.vt = 3
        result.a = cast[pointer](int(v.num))
      else:
        result.vt = 5
        cast[ptr float](addr result.a)[] = float(v.num)
    of JFloat:
      result.vt = 5
      cast[ptr float](addr result.a)[] = v.fnum
    of JNull: result.vt = 1
    of JArray, JObject:
      result.vt = 8
      result.a = bstr($v)

  proc invoked(o: Com; member: string; how: uint16; args: openArray[JsonNode]; r: var Variant): bool =
    if o == nil:
      lastApiError = "no object"
      return false
    var id = 0'i32
    var g = IidNull
    if member.len > 0:                     # ("": the object's own list, `comItems`)
      let w = newWideCString(member)
      var p = cast[pointer](w[0].unsafeAddr)
      if not succeeded(o.call(5, proc (this: Com; iid: ptr Guid; names: ptr pointer; n, lcid: uint32;
                                       ids: ptr int32): HRESULT {.stdcall, gcsafe.})(o, addr g, addr p, 1, 0x400, addr id)):
        lastApiError = "it has no " & member
        return false
    else: id = -4
    var vs = newSeq[Variant](args.len)
    for i, a in args: vs[args.len - 1 - i] = toVariant(a)      # (the last one first)
    var put = -3'i32
    var d = DispParams(args: if vs.len > 0: addr vs[0] else: nil, n: uint32(vs.len))
    if how == AskPut:
      d.named = addr put
      d.nNamed = 1
    var ex: ExcepInfo
    let hr = o.call(6, proc (this: Com; id: int32; iid: ptr Guid; lcid: uint32; flags: uint16; d: ptr DispParams;
                             r: ptr Variant; ex: ptr ExcepInfo; bad: ptr uint32): HRESULT {.stdcall, gcsafe.})(
      o, id, addr g, 0x400, how, addr d, (if how == AskPut: nil else: addr r), addr ex, nil)
    for v in vs.mitems: discard VariantClear(addr v)
    lastApiError = if succeeded(hr): "" else: member & ": " &
      (if ex.text != nil: textOf(ex.text) else: "0x" & toHex(int64(cast[uint32](hr)), 8))
    for b in [ex.source, ex.text, ex.help]: freeBstr(b)
    succeeded(hr)

proc isNil*(o: ComObject): bool =
  ## There is no object (it could not be made, or this is not Windows).
  when defined(windows): o.p == nil else: true

proc comObject*(name: string): ComObject =
  ## (Windows) An object of a program's or of Windows' own by its name -- "Shell.Application",
  ## "WScript.Shell", "Excel.Application" -- or by where it is: "winmgmts:". `isNil` where there is
  ## no such (`apiError`).
  when defined(windows):
    coInit()
    lastApiError = ""
    var iid = IidDispatch
    var hr: HRESULT
    if ':' in name: hr = CoGetObject(newWideCString(name), nil, addr iid, addr result.p)
    else:
      var c: Guid
      hr = CLSIDFromProgID(newWideCString(name), addr c)
      if succeeded(hr): hr = CoCreateAny(addr c, nil, 1 or 4, addr iid, addr result.p)
    if not succeeded(hr):
      result.p = nil
      lastApiError = "no " & name & ": 0x" & toHex(int64(cast[uint32](hr)), 8)
  else: discard notHere(name)

when defined(windows):
  proc askedCom(o: ComObject; member: string; how: uint16; args: openArray[JsonNode]): JsonNode =
    var r: Variant
    if invoked(o.p, member, how, args, r):
      result = fromVariant(r)
      discard VariantClear(addr r)
    else: result = newJNull()

  proc askedComObj(o: ComObject; member: string; how: uint16; args: openArray[JsonNode]): ComObject =
    var r: Variant
    if invoked(o.p, member, how, args, r):
      if r.vt in {9'u16, 13} and r.a != nil: result.p = cast[Com](r.a)      # (its holder handed over)
      else:
        lastApiError = member & " is no object"
        discard VariantClear(addr r)

proc comCall*(o: ComObject; member: string; args: varargs[JsonNode, `%`]): JsonNode {.discardable.} =
  ## (Windows) `member` of the object called with `args`: `shell.comCall("Popup", "Done", 3)`.
  when defined(windows): askedCom(o, member, AskMethod or AskGet, args)
  else:
    discard (o, args.len)
    notHere(member)

proc comCallObj*(o: ComObject; member: string; args: varargs[JsonNode, `%`]): ComObject =
  ## (Windows) As `comCall`, for one that answers with an object.
  when defined(windows): askedComObj(o, member, AskMethod or AskGet, args)
  else:
    discard (o, args.len)
    discard notHere(member)

proc comGet*(o: ComObject; member: string; args: varargs[JsonNode, `%`]): JsonNode =
  ## (Windows) What `member` of the object is.
  when defined(windows): askedCom(o, member, AskGet, args)
  else:
    discard (o, args.len)
    notHere(member)

proc comGetObj*(o: ComObject; member: string; args: varargs[JsonNode, `%`]): ComObject =
  ## (Windows) As `comGet`, for one that is an object: `excel.comGetObj("Workbooks")`.
  when defined(windows): askedComObj(o, member, AskGet, args)
  else:
    discard (o, args.len)
    discard notHere(member)

proc comSet*(o: ComObject; member: string; value: JsonNode): bool {.discardable.} =
  ## (Windows) `member` of the object set: `excel.comSet("Visible", %true)`.
  when defined(windows):
    var r: Variant
    invoked(o.p, member, AskPut, [value], r)
  else:
    discard (o, value)
    discard notHere(member)
    false

iterator comItems*(o: ComObject): ComObject =
  ## (Windows) The objects in a list of them: `for w in shell.comCallObj("Windows").comItems: ...`.
  when defined(windows):
    var r: Variant
    if invoked(o.p, "", AskMethod or AskGet, [], r):
      var e: Com
      if r.vt in {9'u16, 13} and r.a != nil and cast[Com](r.a).queryInterface(IidEnum, e):
        while true:
          var v: Variant
          var n: uint32
          if e.call(3, proc (this: Com; n: uint32; v: ptr Variant; got: ptr uint32): HRESULT {.stdcall, gcsafe.})(
              e, 1, addr v, addr n) != 0 or n == 0: break
          if v.vt in {9'u16, 13} and v.a != nil: yield ComObject(p: cast[Com](v.a))
          else: discard VariantClear(addr v)
        e.release()
      discard VariantClear(addr r)

proc wmi*(query: string; space = "root\\cimv2"): JsonNode =
  ## (Windows) The hardware and the system asked in WMI's words: `wmi("SELECT Name, NumberOfCores
  ## FROM Win32_Processor")` -- an array of objects, one a row (empty: none). Tens of milliseconds:
  ## once, or from a `job`.
  result = newJArray()
  when defined(windows):
    let w = comObject("winmgmts:\\\\.\\" & space)
    if w.isNil: return
    for row in w.comCallObj("ExecQuery", query).comItems:
      var o = newJObject()
      for p in row.comGetObj("Properties_").comItems: o[p.comGet("Name").getStr] = p.comGet("Value")
      let words = query.toUpperAscii.find(" FROM ")
      if o.len == 0 and words > 6:           # (Wine lists no properties: the ones asked for)
        for n in query[6 ..< words].split(','): o[n.strip] = row.comGet(n.strip)
      result.add o
  else:
    discard space
    discard notHere("WMI (" & query & ")")

proc registryGet*(key, name: string): JsonNode =
  ## (Windows) A value of the registry: `registryGet(r"HKCU\Control Panel\Desktop", "WallPaper")`
  ## -- a text, a number, or an array of texts; `name` "" is the key's own.
  when defined(windows):
    let cut = key.find('\\')
    let root = if cut < 0: key else: key[0 ..< cut]
    let hive = case root.toUpperAscii
               of "HKCR", "HKEY_CLASSES_ROOT": 0x80000000'u32
               of "HKCU", "HKEY_CURRENT_USER": 0x80000001'u32
               of "HKLM", "HKEY_LOCAL_MACHINE": 0x80000002'u32
               of "HKU", "HKEY_USERS": 0x80000003'u32
               else: return failed("no such part of the registry: " & root)
    let sub = newWideCString(if cut < 0: "" else: key[cut + 1 .. ^1])
    let nm = newWideCString(name)
    let hk = int(cast[int32](hive))
    var kind, size: uint32
    if RegGetValueW(hk, sub, nm, 0xffff, addr kind, nil, addr size) != 0: return failed("no " & key & " " & name)
    var data = newSeq[uint16](int(size) div 2 + 8)
    size = uint32(data.len * 2)
    if RegGetValueW(hk, sub, nm, 0xffff, addr kind, addr data[0], addr size) != 0: return failed("no " & key & " " & name)
    lastApiError = ""
    case kind
    of 1, 2: %wideOf(addr data[0])
    of 4: %int64(cast[ptr uint32](addr data[0])[])
    of 11:
      let n = cast[ptr uint64](addr data[0])[]
      if n <= uint64(int64.high): %int64(n) else: %float(n)
    of 7:
      let all = newJArray()
      var i = 0
      while i < data.len and data[i] != 0 and i * 2 < int(size):
        all.add %wideOf(addr data[i])
        while i < data.len and data[i] != 0: inc i
        inc i
      all
    else:
      var s = newString(int(size))
      if size > 0: copyMem(addr s[0], addr data[0], int(size))
      %s
  else:
    discard name
    notHere(key)

# ---- a web page: anything of the browser's -----------------------------------------------------------

when defined(wasm) or defined(emscripten):
  import glue
  var
    jsWaiting: Table[string, proc (r: JsonNode) {.closure.}]
    jsHeard: Table[string, proc (e: JsonNode) {.closure.}]
    jsSerial = 0

  proc readJs(s: string): JsonNode =
    if s.len == 0: return failed("the page did not answer")
    if s[0] == 'e': return failed(s[1 .. ^1])
    lastApiError = ""
    try: parseJson(s[1 .. ^1]) except CatchableError as e: failed(e.msg)

  proc jsHook() =
    once:
      onGlue("retro.js", proc (event, data: string) =
        let kind = event[0]
        let id = event[1 .. ^1]
        if kind == 'a':
          var cb: proc (r: JsonNode) {.closure.}
          if jsWaiting.pop(id, cb): cb(readJs(data))
        elif id in jsHeard: jsHeard[id](readJs(data)))

proc jsGet*(path: string): JsonNode =
  ## (A web page) What the browser has at `path`: `jsGet("navigator.language")`,
  ## `jsGet("screen.width")`. An object comes as its plain values: `jsGet("screen")`.
  when defined(wasm) or defined(emscripten): readJs(glueCall("retro.js", "get", path))
  else: notHere(path)

proc jsSet*(path: string; value: JsonNode): bool {.discardable.} =
  ## (A web page) Sets it: `jsSet("document.title", %"Ready")`.
  when defined(wasm) or defined(emscripten):
    discard readJs(glueCall("retro.js", "set", path, $value))
    lastApiError.len == 0
  else:
    discard value
    discard notHere(path)
    false

proc jsCall*(path: string; args: varargs[JsonNode, `%`]): JsonNode {.discardable.} =
  ## (A web page) Calls the browser's function at `path`: `jsCall("navigator.vibrate", 50)`. One
  ## that answers later (a promise): `jsAsk`.
  when defined(wasm) or defined(emscripten): readJs(glueCall("retro.js", "call", path, $(%args)))
  else:
    discard args.len
    notHere(path)

proc jsAsk*(path: string; args: JsonNode; answer: proc (r: JsonNode) {.closure.}) =
  ## (A web page) Calls the browser's function at `path` with `args` -- an array of them, or the
  ## only one --, and `answer` with what it gives when it does (null, and `apiError` in it, where it
  ## fails).
  ##
  ## .. code-block:: nim
  ##   jsAsk("navigator.clipboard.writeText", %"Hello", proc (r: JsonNode) = copied = apiError() == "")
  when defined(wasm) or defined(emscripten):
    jsHook()
    inc jsSerial
    jsWaiting[$jsSerial] = answer
    discard glueCall("retro.js", "ask", path, $(if args.kind == JArray: args else: %*[args]), $jsSerial)
  else:
    discard (args, answer)
    discard notHere(path)

proc jsAsk*(path: string; answer: proc (r: JsonNode) {.closure.}) =
  ## (A web page) ... with nothing to give it: `jsAsk("navigator.clipboard.readText", proc (r: JsonNode) =
  ## pasted = r.getStr)`.
  jsAsk(path, newJArray(), answer)

proc jsListen*(path, event: string; heard: proc (e: JsonNode) {.closure.}) =
  ## (A web page) `heard` called with each `event` of the object at `path`, its plain values in
  ## `e`: `jsListen("window", "online", proc (e: JsonNode) = sync())`. Once, as the app starts.
  when defined(wasm) or defined(emscripten):
    jsHook()
    inc jsSerial
    jsHeard[$jsSerial] = heard
    discard readJs(glueCall("retro.js", "listen", path, event, $jsSerial))
  else:
    discard (event, heard)
    discard notHere(path)

# ---- Android: what the system calls back -----------------------------------------------------------------

type
  JavaArg* = object
    ## What the system gave a listener: `text` of a text, a number, a yes or no; any other object
    ## in `obj`, its text (`toString`) in `text` too.
    text*: string
    obj*: JObject

when defined(android):
  import std/hashes
  when not (defined(android) and defined(wasm)):
    import glue
  var javaHeard: Table[string, tuple[call: proc (name: string; args: seq[JavaArg]) {.closure.}; keep: bool]]
  var javaGot: Table[string, proc (extras: JsonNode) {.closure.}]

  proc plain(s: string): string =
    ## (`RetroNative.escape`'s other side)
    if '\\' notin s: return s
    var i = 0
    while i < s.len:
      if s[i] == '\\' and i + 1 < s.len:
        inc i
        result.add(case s[i]
                   of 't': '\t'
                   of 'n': '\n'
                   of 'r': '\r'
                   of '0': '\0'
                   of '1': '\1'
                   of '2': '\2'
                   else: s[i])
      else: result.add s[i]
      inc i

  proc javaHook() =
    once:
      onGlue("retro.java", proc (event, data: string) =
        if event.len == 0: return
        if event[0] == 'r':
          if event in javaGot:
            var e: JsonNode
            try: e = parseJson(data) except CatchableError: e = newJObject()
            javaGot[event](e)
        elif event in javaHeard:
          let parts = data.split('\t')
          var args: seq[JavaArg]
          for i in 1 ..< parts.len:
            let p = parts[i]
            if p.len == 0 or p[0] == 'n': args.add JavaArg()
            elif p[0] == 'h':
              let c = p.find(':')
              args.add JavaArg(text: plain(p[c + 1 .. ^1]), obj: (try: native.JObject(parseInt(p[1 ..< c])) except ValueError: native.JObject(0)))
            else: args.add JavaArg(text: plain(p[1 .. ^1]))
          let h = javaHeard[event]
          h.call(parts[0], args)
          if not h.keep:
            for a in args:
              if not a.obj.isNil: javaRelease(a.obj))

proc javaListener*(interfaces: string; heard: proc (name: string; args: seq[JavaArg]) {.closure.};
                   answer = false; keep = false): JObject =
  ## (Android) An object of the app's for Java to call: it has the listener `interfaces`
  ## ("android.hardware.SensorEventListener"; several with commas between), and each call of one of
  ## their methods calls `heard` with its name and what it was given. Hand it to what wants a
  ## listener (`javaCall(manager, "registerListener", listener, ...)`), and `javaRelease` it when
  ## it is taken away again. Java is answered at once, before `heard` runs: `answer` where it
  ## wants a yes or no, else 0 or nothing. The objects in `args` last as long as `heard` runs --
  ## with `keep`, until you `javaRelease` them.
  ##
  ## .. code-block:: nim
  ##   let click = javaListener("android.view.View$OnClickListener", proc (name: string; args: seq[JavaArg]) =
  ##     inc clicks)
  ##   onUiThread: discard javaCall(button, "setOnClickListener", click)
  when defined(android):
    if not javaAvailable(): return native.JObject(0)
    javaHook()
    result = javaStaticObj("org.retro.RetroNative", "listener", interfaces, answer)
    lastApiError = javaError()
    if not result.isNil: javaHeard["l" & javaStatic("org.retro.RetroNative", "idOf", result)] = (heard, keep)
  else:
    discard (heard, answer, keep)
    discard notHere(interfaces)
    native.JObject(0)

proc javaReceive*(action: string; heard: proc (extras: JsonNode) {.closure.}): bool {.discardable.} =
  ## (Android) `heard` called with each broadcast of `action` the system or an app sends while the
  ## app runs, what came with it in `extras`: "android.intent.action.BATTERY_CHANGED",
  ## "android.media.AUDIO_BECOMING_NOISY"... Once, as the app starts.
  when defined(android):
    if not javaAvailable(): return false
    javaHook()
    javaGot["r" & action] = heard
    discard javaStatic("org.retro.RetroNative", "receive", jactivity(), action)
    lastApiError = javaError()
    lastApiError.len == 0
  else:
    discard heard.isNil
    discard notHere(action)
    false

# ---- macOS, iOS: what the system says to every app that listens ----------------------------------------------

type
  AppleCenter* = enum
    ## Where a notification of Apple's is said: the app's own center, the Workspace's (macOS:
    ## sleep, wake, apps started and ended) or every app's (macOS: "AppleInterfaceThemeChanged...").
    acApp, acWorkspace, acEveryApp

when defined(macosx) or defined(ios):
  from core import nil
  proc objc_allocateClassPair(super: ObjcId; name: cstring; extra: csize_t): ObjcId {.importc, cdecl.}
  proc objc_registerClassPair(c: ObjcId) {.importc, cdecl.}
  proc class_addMethod(c: ObjcId; name: ObjcSel; imp: pointer; types: cstring): bool {.importc, cdecl.}

  var
    earObject: ObjcId
    heardNames: Table[string, seq[proc () {.closure.}]]

  proc onNote(self: ObjcId; cmd: ObjcSel; note: ObjcId) {.cdecl.} =
    let name = toNim(objcSend(ObjcId, note, "name"))
    for h in heardNames.getOrDefault(name): h()
    core.wakeIn(0)

proc appleListen*(name: string; heard: proc () {.closure.}; center = acApp): bool {.discardable.} =
  ## (macOS, iOS) `heard` called at each notification `name` of Apple's: "NSSystemClockDidChangeNotification",
  ## "UIApplicationDidReceiveMemoryWarningNotification", with `acWorkspace` "NSWorkspaceDidWakeNotification".
  ## Once, as the app starts.
  when defined(macosx) or defined(ios):
    if earObject == nil:
      let cls = objc_allocateClassPair(objcClass("NSObject"), "RetroEar", 0)
      if cls == nil: return false
      discard class_addMethod(cls, sel("heard:"), cast[pointer](onNote), "v@:@")
      objc_registerClassPair(cls)
      earObject = objcSend(ObjcId, objcSend(ObjcId, cls, "alloc"), "init")
    var c: ObjcId
    case center
    of acApp: c = objcSend(ObjcId, objcClass("NSNotificationCenter"), "defaultCenter")
    of acWorkspace:
      let w = objcClass("NSWorkspace")
      if w != nil: c = objcSend(ObjcId, objcSend(ObjcId, w, "sharedWorkspace"), "notificationCenter")
    of acEveryApp:
      let d = objcClass("NSDistributedNotificationCenter")
      if d != nil: c = objcSend(ObjcId, d, "defaultCenter")
    if c == nil:
      discard failed("no such center on this system")
      return false
    let first = name notin heardNames
    heardNames.mgetOrPut(name, @[]).add heard
    if first:
      objcSend(void, c, "addObserver:selector:name:object:", earObject, sel("heard:"), nsString(name), ObjcId(nil))
    lastApiError = ""
    true
  else:
    discard (heard, center)
    discard notHere(name)
    false
