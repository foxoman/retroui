## retroui/anyapi: any service on the bus (a bus of the test's own, a service that sends back what
## it is given, in every type D-Bus has), Windows' objects, its hardware's list and registry (on
## Windows), Apple's notifications (on macOS), and null -- with the reason, no exception -- for
## what this system has not got. (A page's: tests/web/anyapi.js; Java's: android_input's
## CheckNative.java.)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
when not defined(windows): import std/exitprocs
import retroui, retroui/anyapi {.all.}
when not defined(windows): import harness

var checks = 0
template check(cond: untyped) =
  inc checks
  if not cond:
    echo "test_anyapi: ", astToStr(cond), " (line ", instantiationInfo().line, "), ", apiError()
    quit 1

# ---- what is not on this system answers null, and says so ------------------------------------------

when not defined(windows):
  check comObject("Shell.Application").isNil
  check apiError().len > 0
  check comObject("x").comCall("Do", 1, "two").kind == JNull
  check comObject("x").comGetObj("Items").isNil
  var n = 0
  for it in comObject("x").comItems: inc n
  check n == 0
  check wmi("SELECT Name FROM Win32_Processor").len == 0
  check registryGet(r"HKLM\SOFTWARE", "x").kind == JNull
  check "not on this system" in apiError()
when not defined(wasm):
  check jsGet("navigator.language").kind == JNull
  check jsCall("navigator.vibrate", 50).kind == JNull
  check not jsSet("document.title", %"x")
  jsAsk("navigator.storage.estimate", proc (r: JsonNode) = doAssert false)
  jsListen("window", "online", proc (e: JsonNode) = doAssert false)
when not defined(android):
  check javaListener("android.view.View$OnClickListener", proc (name: string; args: seq[JavaArg]) = discard).isNil
  check not javaReceive("android.intent.action.HEADSET_PLUG", proc (extras: JsonNode) = discard)
when not defined(macosx) and not defined(ios):
  check not appleListen("NSWorkspaceDidWakeNotification", proc () = discard, acWorkspace)
when defined(windows) or defined(macosx):
  check busGet("org.freedesktop.UPower", "/", "org.x.Y").kind == JNull
  check busCall("org.freedesktop.UPower", "/", "org.x.Y", 1).kind == JNull
  check not busSet("org.freedesktop.UPower", "/", "org.x.Y", %1)
  check not busListen("org.freedesktop.UPower", "/", "org.x.Y", proc (a: JsonNode) = discard)

# ---- Windows ------------------------------------------------------------------------------------------

when defined(windows):
  let sh = comObject("WScript.Shell")
  check not sh.isNil
  putEnv("RETRO_ANY", "yes, and more")
  check sh.comCall("ExpandEnvironmentStrings", "[%RETRO_ANY%]").getStr == "[yes, and more]"
  check sh.comGet("CurrentDirectory").getStr.len > 0
  let was = sh.comGet("CurrentDirectory").getStr
  check sh.comSet("CurrentDirectory", %getTempDir())
  check sh.comGet("CurrentDirectory").getStr.toLowerAscii != was.toLowerAscii or was.startsWith(getTempDir())
  discard sh.comSet("CurrentDirectory", %was)
  check sh.comCall("NoSuchThing").kind == JNull
  check "NoSuchThing" in apiError()
  let again = sh                                   # (two holders of one object, let go of by themselves)
  check not again.isNil
  let fso = comObject("Scripting.FileSystemObject")
  check fso.comCall("FileExists", getAppFilename()).getBool
  check fso.comCallObj("GetFile", getAppFilename()).comGet("Size").getBiggestInt == getFileSize(getAppFilename())
  var drives = 0
  for d in fso.comGetObj("Drives").comItems:
    if d.comGet("DriveLetter").getStr.len == 1: inc drives
  check drives > 0
  check comObject("No.Such.Program").isNil
  check registryGet(r"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "SystemRoot").getStr.len > 3
  check registryGet(r"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "NoSuchValue").kind == JNull
  check registryGet(r"HKXX\SOFTWARE", "x").kind == JNull
  let cpus = wmi("SELECT Name, NumberOfLogicalProcessors FROM Win32_Processor")
  check cpus.len > 0
  check cpus[0]["Name"].getStr.len > 0 and cpus[0]["NumberOfLogicalProcessors"].getInt > 0
  check wmi("SELECT nothing at all").len == 0

# ---- macOS --------------------------------------------------------------------------------------------

when defined(macosx):
  var heard = 0
  check appleListen("RetroAnyApiTest", proc () = inc heard)
  check appleListen("RetroAnyApiTest", proc () = heard += 10)
  autoreleasePool:
    let c = objcSend(ObjcId, objcClass("NSNotificationCenter"), "defaultCenter")
    objcSend(void, c, "postNotificationName:object:", nsString("RetroAnyApiTest"), ObjcId(nil))
  check heard == 11
  check appleListen("NSWorkspaceDidWakeNotification", proc () = discard, acWorkspace)

# ---- the bus --------------------------------------------------------------------------------------------

when not defined(windows) and not defined(macosx) and not defined(android) and not defined(wasm):
  import std/posix
  import retroui/uirelays/dbus
  if findExe("dbus-daemon").len == 0:
    echo "test_anyapi: ", checks, " checks (no dbus-daemon here: the bus not tried)"
    quit 0
  let notes = getTempDir() / ("retro-anyapi-" & $getCurrentProcessId())
  check execShellCmd("dbus-daemon --session --fork --print-address=3 --print-pid=4 3>" & quoteShell(notes & ".at") &
                     " 4>" & quoteShell(notes & ".pid") & " >/dev/null 2>&1") == 0
  let address = readFile(notes & ".at").strip
  let daemon = (try: Pid(parseInt(readFile(notes & ".pid").strip)) except ValueError: Pid(0))
  for e in [".at", ".pid"]: removeFile(notes & e)
  putEnv("DBUS_SESSION_BUS_ADDRESS", address)
  putEnv("DBUS_SYSTEM_BUS_ADDRESS", "unix:path=/nowhere")
  # (dbus-daemon ended however the test ends)
  addExitProc(proc () {.noconv.} = (if daemon > 1: discard posix.kill(daemon, SIGTERM)))

  const
    Svc = "org.retroui.Echo"
    Path = "/org/retroui/Echo"
    Xml = """<node><interface name="org.retroui.Other"><method name="Echo"/></interface>
      <interface name="org.retroui.Echo">
        <method name="Echo"><arg type="ybnqiuxtdsoga{sv}a(iu)aay(sad)vah" name="x" direction="in"/><arg type="s" direction="out"/></method>
        <method name="Add"><arg name="a" type="u" direction="in"/><arg name="b" type="t"/><arg direction="out" type="t"/></method>
        <method name='Nothing'/>
        <method name="Wrong"></method>
        <property name="Level" type="u" access="readwrite"/>
        <signal name="Changed"><arg type="s"/></signal>
      </interface></node>"""
  var
    ready, stop: bool
    level = 7'u32
    levelType = ""

  proc serve() {.thread.} =
    {.cast(gcsafe).}:
      let c = connectBus(getEnv("DBUS_SESSION_BUS_ADDRESS"))
      doAssert c != nil
      var w: DBusWriter
      w.str(Svc)
      w.u32(4)
      discard c.callWait("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName", "su", w.buf)
      ready = true
      while not stop:
        sleep 1
        for m in c.receive():
          if m.kind != dkMethodCall: continue
          var r = m.reader()
          var o: DBusWriter
          case m.iface & "." & m.member
          of "org.freedesktop.DBus.Introspectable.Introspect":
            o.str(Xml)
            c.reply(m, "s", o.buf)
          of "org.retroui.Echo.Echo": c.reply(m, m.sig, m.body)      # (as it came, every type)
          of "org.retroui.Echo.Add":
            let a = uint64(r.u32())
            r.align(8)
            o.u64(a + r.u64())
            c.reply(m, "t", o.buf)
          of "org.retroui.Echo.Nothing":
            c.reply(m)
            o.str("it was")
            c.signal(Path, "org.retroui.Echo", "Changed", "s", o.buf)
          of "org.freedesktop.DBus.Properties.Get":
            o.sig("u")
            o.u32(level)
            c.reply(m, "v", o.buf)
          of "org.freedesktop.DBus.Properties.GetAll":
            let a = o.beginArray(8)
            o.struct()
            o.str("Level")
            o.sig("u")
            o.u32(level)
            o.endArray(a)
            c.reply(m, "a{sv}", o.buf)
          of "org.freedesktop.DBus.Properties.Set":
            discard r.str()
            discard r.str()
            levelType = r.sig()
            level = r.u32()
            c.reply(m)
          else: c.replyError(m, "org.retroui.Echo.No", "there is no " & m.member)
      c.close()

  var t: Thread[void]
  createThread(t, serve)
  while not ready: sleep 1

  # each type there and back, its types from what the service says of itself
  let sent = [%200, %true, %(-300), %60000, %(-70000), %4000000000, %(-5_000_000_000), %9_000_000_000_000,
              %1.25, %"text \xD8\xB9", %"/a/b", %"a{sv}", %*{"n": 1, "s": "x", "f": 0.5, "l": ["a", "b"], "o": {"in": true},
              "big": 8_000_000_000, "mixed": [1, "two"]}, %*[[1, 2], [-3, 4]], %*["ab", "c"], %*["pi", [3.0, 0.14]], %"any",
              %*[]]
  let back = busCall(Svc, Path, "org.retroui.Echo.Echo", sent)
  check back.kind == JArray and back.len == sent.len
  for i in 0 ..< sent.len:
    if back[i] != sent[i]:
      echo "test_anyapi: value ", i, " went as ", sent[i], " and came as ", back[i]
      quit 1
    inc checks

  check busCall(Svc, Path, "org.retroui.Echo.Add", 2, 40).getInt == 42
  check busCall(Svc, Path, "org.retroui.Echo.Nothing").kind == JNull and apiError() == ""
  check busGet(Svc, Path, "org.retroui.Echo.Level").getInt == 7
  check busGet(Svc, Path, "org.retroui.Echo.*") == %*{"Level": 7}
  check busSet(Svc, Path, "org.retroui.Echo.Level", %12)
  check levelType == "u" and level == 12
  check busSet(Svc, Path, "org.retroui.Echo.Level", busAs("u", %13)) and level == 13

  # what does not fit is said, nothing sent
  check busCall(Svc, Path, "org.retroui.Echo.Add", "two", 1).kind == JNull and "\"two\" is no \"u\"" in apiError()
  check busCall(Svc, Path, "org.retroui.Echo.Add", -1, 1).kind == JNull and apiError().len > 0
  check busCall(Svc, Path, "org.retroui.Echo.Add", 1).kind == JNull and "takes" in apiError()
  check busCall(Svc, Path, "org.retroui.Echo.Add", 1, 2, 3).kind == JNull and "takes" in apiError()
  check busCall(Svc, Path, "org.retroui.Echo.Missing", 1).kind == JNull and "there is no Missing" in apiError()
  check busCall("org.retroui.Nobody", Path, "org.retroui.Echo.Add", 1, 2).kind == JNull and "ServiceUnknown" in apiError()
  check busCall(Svc, Path, "Add", 1, 2).kind == JNull and "interface" in apiError()

  # a message that says more than it holds, or in types there are none of: read as far as it goes, never past its end
  # (the bus itself throws out who sends one: here to the reader alone)
  var seed = 60'u32
  proc next(n: int): int =
    seed = seed * 1664525'u32 + 1013904223'u32
    int((seed shr 8) mod uint32(n))
  for i in 0 ..< 60_000:
    var sig, body = ""
    for k in 0 ..< next(9): sig.add "ybnqiuxtdsogavh(){}az"[next(21)]
    if i mod 3 == 0: sig = ["a{sv}", "a(iu)", "v", "aav", "(sa{sv})", "ay"][next(6)]
    for k in 0 ..< next(40): body.add char(if next(3) == 0: next(256) else: next(4))
    if values(DBusMsg(kind: dkMethodReturn, sig: sig, body: body, big: next(2) == 1)).kind != JArray: quit 1
  var deep = ""
  for i in 0 ..< 5000: deep.add "\x01v\0"
  check values(DBusMsg(kind: dkMethodReturn, sig: "v", body: deep)).len == 0

  # signals, on the app's thread as a frame begins; from another thread a call of its own connection
  var said: seq[string]
  check busListen(Svc, Path, "org.retroui.Echo.Changed", proc (a: JsonNode) = said.add a[0].getStr)
  check not busListen("org.retroui.Nobody", Path, "org.retroui.Echo.Changed", proc (a: JsonNode) = discard)
  fakeDriver()
  startApp("anyapi", 200, 100)
  view = proc () = label "Listening"
  busCall(Svc, Path, "org.retroui.Echo.Nothing")
  for i in 0 ..< 200:
    run(1)
    if said.len > 0: break
    sleep 5
  check said == @["it was"]
  var other = 0
  proc elsewhere() {.thread.} =
    {.cast(gcsafe).}: other = busCall(Svc, Path, "org.retroui.Echo.Add", 5, 6).getInt
  var e: Thread[void]
  createThread(e, elsewhere)
  joinThread(e)
  check other == 11

  # the bus gone: null, and there again when it is back
  stop = true
  joinThread(t)
  check busCall(Svc, Path, "org.retroui.Echo.Add", 1, 2).kind == JNull

echo "test_anyapi: ", checks, " checks"
