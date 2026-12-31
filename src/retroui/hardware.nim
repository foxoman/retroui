## The device's own hardware -- the torch, the screen's brightness, the sound's volume, NFC and
## Bluetooth, the sensors --, and whether the screen is on or locked and the device is saving
## power. Every part the same way: `canX()` says it works here, the call does it, and a value
## it can't tell is -1 (or `hsUnknown`). Nothing here needs a permission the user is asked for.
##
## ```nim
## import retroui/hardware
## if canTorch(): setTorch(true)
## setScreenBrightness(0.8)          # (the app's own window on a phone; the screen on a desktop)
## let v = volume()                  # 0 .. 1, -1 unknown
## if startSensor(skLight): echo sensor(skLight), " lux"
## ```
##
## | | Android | iOS | macOS | Windows | Linux |
## |---|---|---|---|---|---|
## | `setTorch` | ✓ | ✓ | – | – | – |
## | `screenBrightness`, `setScreenBrightness` | ✓ the app's window | ✓ | – | ✓ laptops (WMI) | ✓ backlight (logind) |
## | `volume`, `setVolume` | ✓ music | ✓ read | ✓ | ✓ | ✓ PipeWire, PulseAudio |
## | `nfcState` | ✓ | ✓ can read | – | – | – |
## | `bluetoothState` | ✓ | ✓ once allowed | ✓ | ✓ a radio | ✓ rfkill |
## | `startSensor`, `sensor` | ✓ | ✓ pressure, steps, compass, nearness | – | ✓ light, pressure, compass | ✓ light, nearness, pressure, temperature, compass |
## | `screenOn`, `screenLocked` | ✓ | ✓ | ✓ | ✓ | ✓ logind |
## | `powerSaving` | ✓ | ✓ | ✓ | ✓ battery saver | ✓ power-profiles |
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils, osproc, times, streams]
import uirelays/target
const linuxDesk = not (androidApp or defined(ios) or defined(macosx) or defined(windows) or defined(wasm))
when not (defined(wasm) or defined(windows) or defined(ios)):
  import std/locks
  from uirelays import interruptWaitEvent
when not (defined(wasm) or defined(ios)): import offframe
import uirelays/drivers/winimport   # (Windows' functions in the import table: winapi)
when not (defined(macosx) and not defined(ios)): import std/math
when not (androidApp or defined(ios) or defined(macosx) or defined(windows) or defined(wasm)):
  import std/sequtils
const noWindow = when defined(windows): {poDaemon} else: {}
  ## (Windows: a helper's console window not shown; elsewhere nothing -- poDaemon detaches)

when androidApp or defined(ios) or defined(macosx):
  import native
when defined(windows) or defined(macosx) or defined(ios):
  import std/dynlib

type
  HwState* = enum
    ## What a radio is now (`nfcState`, `bluetoothState`).
    hsUnknown = "unknown"   ## it can't be told here
    hsNone = "none"         ## the device has none
    hsOff = "off"           ## it has one, turned off (`openSettings` lets the user turn it on)
    hsOn = "on"             ## on

  SensorKind* = enum
    ## A sensor `startSensor` turns on, `sensor` reads.
    skLight = "light"             ## the light round the device, lux
    skProximity = "proximity"     ## how near something is to the screen, cm (often 0 or the most)
    skPressure = "pressure"       ## the air's pressure, hPa
    skCompass = "compass"         ## which way the device's top points, degrees from north
    skSteps = "steps"             ## steps counted since the device started
    skTemperature = "temperature" ## the air's temperature, degrees Celsius

proc outOf(exe: string; args: openArray[string]; waitMs = 1500): string =
  ## (what a helper program printed, "" when it isn't there or takes too long)
  if exe.len == 0: return ""
  try:
    let p = startProcess(exe, args = args, options = {poUsePath, poStdErrToStdOut} + noWindow)
    defer: p.close()
    let t0 = epochTime()
    while p.running and epochTime() - t0 < float(waitMs) / 1000: sleep(5)
    if p.running:
      p.kill()
      return ""
    result = p.outputStream.readAll().strip
  except CatchableError, OSError: result = ""

proc spawnQuiet(exe: string; args: openArray[string]) =
  ## (a helper program left to run: its answer not waited for)
  if exe.len == 0: return
  try:
    let p = startProcess(exe, args = args, options = {poUsePath} + noWindow)
    discard p        # (it ends by itself; the OS reaps it with the app)
  except CatchableError, OSError: discard

# ---- the torch ------------------------------------------------------------------------------------

when defined(ios):
  proc torchDevice(): ObjcId =
    try:
      let d = objcSend(ObjcId, objcClass("AVCaptureDevice"), "defaultDeviceWithMediaType:",
                       nsString("vide"))
      if d != nil and objcSend(bool, d, "hasTorch"): result = d
    except CatchableError: result = nil

var torchWas: bool

proc canTorch*(): bool =
  ## The device has a torch (the camera's light) the app can turn on.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroHardware", "torchCan", jactivity()) == "1"
  elif defined(ios): torchDevice() != nil
  else: false

proc setTorch*(on: bool): bool {.discardable.} =
  ## The torch on or off; false when there is none.
  when androidApp:
    result = javaAvailable() and javaStatic("org.retro.RetroHardware", "torch", jactivity(), on) == "1"
  elif defined(ios):
    let d = torchDevice()
    if d == nil: return false
    try:
      if objcSend(bool, d, "lockForConfiguration:", nil):
        objcSend(void, d, "setTorchMode:", if on: 1 else: 0)
        objcSend(void, d, "unlockForConfiguration")
        result = true
    except CatchableError: result = false
  else: result = false
  if result: torchWas = on

proc torch*(): bool =
  ## The torch is on (as the app turned it).
  torchWas

# ---- the screen's brightness -------------------------------------------------------------------------

when not (androidApp or defined(ios) or defined(macosx) or defined(windows) or defined(wasm)):
  proc backlight(): string =
    ## (the screen's backlight in /sys, "" none)
    for kind, d in walkDir("/sys/class/backlight"):
      if fileExists(d / "max_brightness"): return d

var brightCache: tuple[at: float; v: float] = (-100.0, -1.0)

proc screenBrightness*(): float =
  ## The screen's brightness, 0 .. 1; -1 when it can't be told. On a phone: the app's window's
  ## (the system's while the app has set none).
  when androidApp:
    if not javaAvailable(): return -1
    try: parseFloat(javaStatic("org.retro.RetroHardware", "brightness", jactivity()))
    except ValueError: -1.0
  elif defined(ios):
    try: float(objcSend(float, iosScreen(), "brightness"))
    except CatchableError: -1.0
  elif defined(windows):
    if epochTime() - brightCache.at < 5: return brightCache.v
    let o = outOf(findExe("powershell"), ["-NoProfile", "-NonInteractive", "-Command",
      "(Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightness | Select-Object -First 1).CurrentBrightness"], 4000)
    brightCache = (epochTime(), (try: parseFloat(o) / 100 except ValueError: -1.0))
    brightCache.v
  elif defined(macosx) or defined(wasm): -1.0
  else:
    let d = backlight()
    if d.len == 0: return -1
    try: parseFloat(readFile(d / "brightness").strip) / max(1.0, parseFloat(readFile(d / "max_brightness").strip))
    except CatchableError: -1.0

proc canScreenBrightness*(): bool =
  ## The app can set the screen's brightness here (`setScreenBrightness`).
  when androidApp or defined(ios): true
  elif defined(windows) or defined(macosx) or defined(wasm): screenBrightness() >= 0 and not defined(macosx)
  else: backlight().len > 0 and findExe("busctl").len > 0

proc setScreenBrightness*(v: float): bool {.discardable.} =
  ## The screen's brightness `v` (0 .. 1). On a phone the app's own window's, while it shows
  ## (below 0: the system's again); on a laptop the screen's. False when it can't.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroHardware", "setBrightness", jactivity(), v) == "1"
  elif defined(ios):
    try:
      objcSend(void, iosScreen(), "setBrightness:",
               float(clamp(v, 0.0, 1.0)))
      true
    except CatchableError: false
  elif defined(windows):
    brightCache = (epochTime(), clamp(v, 0.0, 1.0))
    spawnQuiet(findExe("powershell"), ["-NoProfile", "-NonInteractive", "-Command",
      "(Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods | Select-Object -First 1) | " &
      "Invoke-CimMethod -MethodName WmiSetBrightness -Arguments @{Timeout=1; Brightness=" &
      $int(clamp(v, 0.0, 1.0) * 100 + 0.5) & "}"])
    true
  elif defined(macosx) or defined(wasm): false
  else:
    # (logind sets the backlight of the user's own session without root)
    let d = backlight()
    if d.len == 0: return false
    let mx = try: parseInt(readFile(d / "max_brightness").strip) except CatchableError: 0
    if mx <= 0: return false
    let busctl = findExe("busctl")
    if busctl.len == 0: return false
    spawnQuiet(busctl, ["call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                        "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight",
                        d.extractFilename, $max(1, int(clamp(v, 0.0, 1.0) * float(mx) + 0.5))])
    true

# ---- the volume ---------------------------------------------------------------------------------------

when defined(windows):
  type
    Guid = object
      d1: uint32
      d2, d3: uint16
      d4: array[8, uint8]
    VTable = ptr UncheckedArray[pointer]
    ComObj = ptr object
      vt: VTable
  const
    ClsidEnumerator = Guid(d1: 0xBCDE0395'u32, d2: 0xE52F, d3: 0x467C,
                           d4: [0x8E'u8, 0x3D, 0xC4, 0x57, 0x92, 0x91, 0x69, 0x2E])
    IidEnumerator = Guid(d1: 0xA95664D2'u32, d2: 0x9614, d3: 0x4F35,
                         d4: [0xA7'u8, 0x46, 0xDE, 0x8D, 0xB6, 0x36, 0x17, 0xE6])
    IidEndpointVolume = Guid(d1: 0x5CDF2C82'u32, d2: 0x841E, d3: 0x4546,
                             d4: [0x97'u8, 0x22, 0x0C, 0xF7, 0x40, 0x78, 0x22, 0x9A])
  proc coInitializeEx(r: pointer; c: uint32): int32 {.stdcall, winapi: "ole32", importc: "CoInitializeEx".}
  proc coCreateInstance(c: ptr Guid; o: pointer; ctx: uint32; i: ptr Guid; p: ptr pointer): int32
    {.stdcall, winapi: "ole32", importc: "CoCreateInstance".}
  var endpoint: ComObj
  proc release(o: ComObj) =
    if o != nil: discard cast[proc (s: ComObj): uint32 {.stdcall.}](o.vt[2])(o)
  proc endpointVolume(): ComObj =
    ## (the default speakers' IAudioEndpointVolume, made once)
    if endpoint != nil: return endpoint
    discard coInitializeEx(nil, 2)             # (apartment threaded, as the window's thread is)
    var en: pointer
    if coCreateInstance(unsafeAddr ClsidEnumerator, nil, 23, unsafeAddr IidEnumerator, addr en) != 0 or
       en == nil: return nil
    let e = cast[ComObj](en)
    var dev: pointer
    # IMMDeviceEnumerator::GetDefaultAudioEndpoint(eRender, eConsole, &dev)
    let r1 = cast[proc (s: ComObj; flow, role: int32; d: ptr pointer): int32 {.stdcall.}](e.vt[4])(e, 0, 0, addr dev)
    release(e)
    if r1 != 0 or dev == nil: return nil
    let d = cast[ComObj](dev)
    var vol: pointer
    # IMMDevice::Activate(IID_IAudioEndpointVolume, CLSCTX_ALL, nil, &vol)
    let r2 = cast[proc (s: ComObj; i: ptr Guid; ctx: uint32; p: pointer; o: ptr pointer): int32 {.stdcall.}](d.vt[3])(
      d, unsafeAddr IidEndpointVolume, 23, nil, addr vol)
    release(d)
    if r2 != 0 or vol == nil: return nil
    endpoint = cast[ComObj](vol)
    endpoint

when not (androidApp or defined(ios) or defined(macosx) or defined(windows) or defined(wasm)):
  proc linuxVolume(): float =
    let wp = findExe("wpctl")
    if wp.len > 0:
      let o = outOf(wp, ["get-volume", "@DEFAULT_AUDIO_SINK@"])   # "Volume: 0.40 [MUTED]"
      let p = o.splitWhitespace
      if p.len >= 2 and p[0] == "Volume:":
        return (try: clamp(parseFloat(p[1]), 0.0, 1.0) except ValueError: -1.0)
    let pa = findExe("pactl")
    if pa.len > 0:
      let o = outOf(pa, ["get-sink-volume", "@DEFAULT_SINK@"])    # "Volume: front-left: 26214 /  40% / ..."
      let k = o.find('%')
      if k > 0:
        var s = k - 1
        while s > 0 and o[s - 1] in Digits: dec s
        return (try: clamp(parseFloat(o[s ..< k]) / 100, 0.0, 1.0) except ValueError: -1.0)
    -1.0

# (0.99.49, Ramsa TV's 4: "system: volume 6.4 ms" of a frame a finger had just begun -- Android's
# volume is a call to another process, a computer's a program started. It is asked the first time it is
# wanted, then on the kit's thread, the last answer given meanwhile: the volume as it was a third of a
# second ago at most, and a frame when it changed)
const volumeKept = androidApp or not (defined(ios) or defined(windows) or defined(wasm))
when volumeKept:
  var
    volLock: Lock
    volNow = -2.0                  # guarded by volLock (-2 never asked)
    volSteps = 0                   # ... (Android's: how many there are)
    volAsking = false              # ...
    volSet = 0                     # ... (how many times the app set it: an answer from before is dropped)
    volAt = -100.0                 # (the UI thread's: when it was asked last)
  initLock(volLock)

  proc askVolume(): tuple[v: float; steps: int] {.gcsafe.} =
    {.cast(gcsafe).}:
      result = (-1.0, 0)
      when androidApp:
        if not javaAvailable(): return
        let p = javaStatic("org.retro.RetroHardware", "volume", jactivity()).splitWhitespace
        if p.len < 2: return
        try:
          result.steps = parseInt(p[1])
          result.v = parseFloat(p[0]) / max(1.0, float(result.steps))
        except ValueError: discard
      elif defined(macosx):
        let o = outOf("osascript", ["-e", "output volume of (get volume settings)"])
        result.v = try: parseFloat(o) / 100 except ValueError: -1.0
      else: result.v = linuxVolume()

  proc volumeSoon() =
    ## (asked on the kit's thread, one question at a time)
    var set = 0
    withLock volLock:
      if volAsking: return
      volAsking = true
      set = volSet
    offFrame(proc () {.gcsafe.} =
      let a = askVolume()
      var changed = false
      {.cast(gcsafe).}:
        withLock volLock:
          volAsking = false
          if volSet == set:
            changed = abs(a.v - volNow) > 0.001
            volNow = a.v
            volSteps = a.steps
        if changed: interruptWaitEvent()          # (a frame, to show it)
    , "system: volume")

proc volume*(): float =
  ## The sound's volume, 0 .. 1 (a phone's music volume; a computer's speakers'); -1 when it
  ## can't be told. (0.99.49) Asked off the frame after the first time: ask it as the page with the
  ## slider opens, not as the finger comes down on it.
  when volumeKept:
    var v = 0.0
    withLock volLock: v = volNow
    if v < -1.5:
      let a = askVolume()
      withLock volLock: (volNow, volSteps) = (a.v, a.steps)
      volAt = epochTime()
      return a.v
    if epochTime() - volAt > 0.3:
      volAt = epochTime()
      volumeSoon()
    v
  elif defined(ios):
    try: float(objcSend(float32, objcSend(ObjcId, objcClass("AVAudioSession"), "sharedInstance"), "outputVolume"))
    except CatchableError: -1.0
  elif defined(windows):
    let ev = endpointVolume()
    if ev == nil: return -1
    var f: float32
    # IAudioEndpointVolume::GetMasterVolumeLevelScalar
    if cast[proc (s: ComObj; v: ptr float32): int32 {.stdcall.}](ev.vt[9])(ev, addr f) != 0: return -1
    float(f)
  else: -1.0

proc canVolume*(): bool =
  ## The app can set the volume here (`setVolume`; iOS only tells it).
  when androidApp or defined(windows) or defined(macosx): volume() >= 0
  elif defined(ios) or defined(wasm): false
  else: findExe("wpctl").len > 0 or findExe("pactl").len > 0

proc setVolume*(v: float; show = false): bool {.discardable.} =
  ## The volume `v` (0 .. 1); `show`: the system's own volume bar shows it (Android). False
  ## when it can't (iOS: only the user sets it).
  let v = clamp(v, 0.0, 1.0)
  when androidApp:
    # (0.99.49: off the frame as well: a finger along a slider sets it each frame -- a step is told
    # once, the system's own number of them known from the first question)
    if not javaAvailable() or volume() < 0: return false
    var steps = 0
    var step, was: int
    withLock volLock:
      steps = max(1, volSteps)
      step = int(v * float(steps) + 0.5)
      was = int(volNow * float(steps) + 0.5)
      volNow = float(step) / float(steps)
      inc volSet
    volAt = epochTime()
    if step != was or show:
      offFrame(proc () {.gcsafe.} =
        {.cast(gcsafe).}: discard javaStatic("org.retro.RetroHardware", "setVolume", jactivity(), step, show)
      , "system: the volume set")
    true
  elif defined(windows):
    let ev = endpointVolume()
    if ev == nil: return false
    cast[proc (s: ComObj; v: float32; ctx: pointer): int32 {.stdcall.}](ev.vt[7])(ev, float32(v), nil) == 0
  elif defined(ios) or defined(wasm): false          # (before macosx: it is said of iOS as well)
  elif defined(macosx):
    withLock volLock: (volNow, volSet) = (v, volSet + 1)
    spawnQuiet("osascript", ["-e", "set volume output volume " & $int(v * 100 + 0.5)])
    true
  else:
    withLock volLock: (volNow, volSet) = (v, volSet + 1)
    let wp = findExe("wpctl")
    if wp.len > 0:
      spawnQuiet(wp, ["set-volume", "@DEFAULT_AUDIO_SINK@", formatFloat(v, ffDecimal, 2)])
      return true
    let pa = findExe("pactl")
    if pa.len > 0:
      spawnQuiet(pa, ["set-sink-volume", "@DEFAULT_SINK@", $int(v * 100 + 0.5) & "%"])
      return true
    false

# ---- NFC and Bluetooth ----------------------------------------------------------------------------------

proc nfcState*(): HwState =
  ## NFC: none, off or on (`openSettings("nfc")` takes the user to turn it on: Android).
  when androidApp:
    if not javaAvailable(): return hsUnknown
    parseEnum[HwState](javaStatic("org.retro.RetroHardware", "nfc", jactivity()), hsUnknown)
  elif defined(ios):
    try:
      if objcClass("NFCNDEFReaderSession") != nil and
         objcSend(bool, objcClass("NFCNDEFReaderSession"), "readingAvailable"): hsOn
      else: hsNone
    except CatchableError: hsUnknown
  else: hsNone

when defined(macosx) and not defined(ios):
  var btPower: proc (): cint {.cdecl.}
  var btLoaded: bool

when defined(ios):
  var btCentral: ObjcId
  var btLoaded: bool

proc bluetoothState*(): HwState =
  ## Bluetooth: none, off or on. (iOS: once the user allowed the app Bluetooth -- unknown before:
  ## nothing here asks them.)
  when androidApp:
    if not javaAvailable(): return hsUnknown
    parseEnum[HwState](javaStatic("org.retro.RetroHardware", "bluetooth", jactivity()), hsUnknown)
  elif defined(ios):
    try:
      if not btLoaded:
        btLoaded = true
        discard loadLib("/System/Library/Frameworks/CoreBluetooth.framework/CoreBluetooth")
      let cls = objcClass("CBManager")
      if cls == nil: return hsUnknown
      # (CBManager.authorization, iOS 13.1: 3 allowed -- a manager made before asks the user)
      if objcSend(bool, cls, "respondsToSelector:", sel("authorization")) and
         objcSend(int, cls, "authorization") != 3: return hsUnknown
      if btCentral == nil:
        let no = objcSend(ObjcId, objcClass("NSNumber"), "numberWithBool:", false)
        let opts = objcSend(ObjcId, objcClass("NSDictionary"), "dictionaryWithObject:forKey:", no,
                            nsString("kCBInitOptionShowPowerAlert"))
        btCentral = objcSend(ObjcId, objcSend(ObjcId, objcClass("CBCentralManager"), "alloc"),
                             "initWithDelegate:queue:options:", ObjcId(nil), ObjcId(nil), opts)
        if btCentral == nil: return hsUnknown
      case objcSend(int, btCentral, "state")   # (CBManagerState)
      of 2: hsNone
      of 4: hsOff
      of 5: hsOn
      else: hsUnknown
    except CatchableError: hsUnknown
  elif defined(wasm): hsUnknown
  elif defined(macosx):
    if not btLoaded:
      btLoaded = true
      let lib = loadLib("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth")
      if lib != nil: btPower = cast[proc (): cint {.cdecl.}](lib.symAddr("IOBluetoothPreferenceGetControllerPowerState"))
    if btPower == nil: hsUnknown
    elif btPower() != 0: hsOn else: hsOff
  elif defined(windows):
    let lib = loadLib("bthprops.cpl")
    if lib == nil: return hsNone
    defer: unloadLib(lib)
    type FindParams = object
      size: uint32
    let first = cast[proc (p: ptr FindParams; radio: ptr pointer): pointer {.stdcall.}](lib.symAddr("BluetoothFindFirstRadio"))
    let close = cast[proc (h: pointer): int32 {.stdcall.}](lib.symAddr("BluetoothFindRadioClose"))
    if first == nil: return hsNone
    var p = FindParams(size: uint32(sizeof(FindParams)))
    var radio: pointer
    let h = first(addr p, addr radio)
    if h == nil: return hsNone      # (no radio -- or one turned off, which Windows hides)
    if close != nil: discard close(h)
    hsOn
  else:
    var seen = false
    for kind, d in walkDir("/sys/class/rfkill"):
      if (try: readFile(d / "type").strip except CatchableError: "") == "bluetooth":
        seen = true
        let soft = (try: readFile(d / "soft").strip except CatchableError: "0")
        let hard = (try: readFile(d / "hard").strip except CatchableError: "0")
        if soft == "0" and hard == "0": return hsOn
    if seen: hsOff
    elif dirExists("/sys/class/bluetooth") and toSeq(walkDir("/sys/class/bluetooth")).len > 0: hsOn
    else: hsNone

# ---- sensors -------------------------------------------------------------------------------------------

var sensorsOn: set[SensorKind]

when defined(windows):
  # (0.99.59: a tablet's or laptop's own, Windows' runtime's: the light, the air's pressure, the compass)
  import wincom
  const winSensors = [
    skLight: ("Windows.Devices.Sensors.LightSensor", guid"45db8c84-c3a8-471e-9a53-6457fad87c0e"),
    skProximity: ("", guid"00000000-0000-0000-0000-000000000000"),
    skPressure: ("Windows.Devices.Sensors.Barometer", guid"286b270a-02e3-4f86-84fc-fdd892b5940f"),
    skCompass: ("Windows.Devices.Sensors.Compass", guid"9abc97df-56ec-4c25-b54d-40a68bb5b269"),
    skSteps: ("", guid"00000000-0000-0000-0000-000000000000"),
    skTemperature: ("", guid"00000000-0000-0000-0000-000000000000")]
  var winSensor: array[SensorKind, Com]

  proc findSensor(kind: SensorKind): bool =
    if winSensor[kind] != nil: return true
    let (name, iid) = winSensors[kind]
    var statics: Com
    if name.len == 0 or not winrtFactory(name, iid, statics): return false
    discard statics.call(6, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(statics, addr winSensor[kind])
    statics.release()
    winSensor[kind] != nil

  proc readSensor(kind: SensorKind): float =
    result = NaN
    var r: Com
    let s = winSensor[kind]
    if s == nil or not succeeded(s.call(6, proc (this: Com; r: ptr Com): HRESULT {.stdcall, gcsafe.})(s, addr r)) or
       r == nil: return
    if kind == skLight:
      var v: float32
      if succeeded(r.call(7, proc (this: Com; v: ptr float32): HRESULT {.stdcall, gcsafe.})(r, addr v)): result = float(v)
    else:
      var v: float
      if succeeded(r.call(7, proc (this: Com; v: ptr float): HRESULT {.stdcall, gcsafe.})(r, addr v)): result = v
    r.release()

when linuxDesk:
  # (0.99.59: the kernel's own, `retroui/iio`)
  import iio
  var
    oneOf: array[SensorKind, IioOne]
    north: IioAxes

  proc findSensor(kind: SensorKind): bool =
    if kind == skCompass:
      if not north.there: north = findAxes("magn")
      return north.there
    if not oneOf[kind].there:
      oneOf[kind] = case kind
        of skLight: findOne(["illuminance", "illuminance0", "intensity_both"])
        of skProximity: findOne(["proximity", "proximity0", "distance"])
        of skPressure: findOne(["pressure"])
        of skTemperature: findOne(["ambienttemp", "temp_ambient", "temp"])
        else: IioOne()
    oneOf[kind].there

  proc readSensor(kind: SensorKind): float =
    if kind == skCompass:
      # (held flat: the angle of the earth's field round the screen)
      var v: array[3, float]
      if not north.read(v) or (v[0] == 0 and v[1] == 0): return NaN
      return floorMod(arctan2(-v[0], v[1]) * 180 / PI, 360.0)
    result = oneOf[kind].read
    case kind
    of skPressure: result *= 10                      # (kilopascals)
    of skTemperature: result /= 1000                 # (thousandths of a degree)
    else: discard

when defined(windows) or linuxDesk:
  # (read on the kit's thread for calls into the system: some take milliseconds to answer)
  var
    sensorKept: array[SensorKind, KeptAsk]
    sensorSaid: array[SensorKind, string]
  proc sensorAsk[kind: static SensorKind](): string {.nimcall, gcsafe.} =
    {.cast(gcsafe).}:
      let v = readSensor(kind)
      if v.isNaN: "" else: formatFloat(v, ffDecimal, 2)
  const sensorAsks: array[SensorKind, proc (): string {.nimcall, gcsafe.}] = [
    skLight: sensorAsk[skLight], skProximity: sensorAsk[skProximity], skPressure: sensorAsk[skPressure],
    skCompass: sensorAsk[skCompass], skSteps: sensorAsk[skSteps], skTemperature: sensorAsk[skTemperature]]

when defined(ios):
  # (CoreMotion: the air's pressure and the steps come to a handler on its own queue -- a block
  # with nothing captured --, the compass is read from the device's motion; the nearness is
  # UIKit's)
  type
    HwBlockDesc = object
      reserved, size: culong
    HwBlock = object
      isa: pointer
      flags, reserved: int32
      invoke: pointer
      descriptor: ptr HwBlockDesc
  var hwGlobalBlock {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]
  var hwBlockDesc = HwBlockDesc(size: culong(sizeof(HwBlock)))
  var iosValue: array[SensorKind, float]
  var altimeter, pedometer, motion, motionQueue: ObjcId
  proc onAltitude(b: pointer; data, err: ObjcId) {.cdecl.} =
    if data != nil:
      iosValue[skPressure] = float(objcSend(float32, objcSend(ObjcId, data, "pressure"), "floatValue")) * 10
  proc onSteps(b: pointer; data, err: ObjcId) {.cdecl.} =
    if data != nil:
      iosValue[skSteps] = float(objcSend(int, objcSend(ObjcId, data, "numberOfSteps"), "integerValue"))
  var altBlock, stepBlock: HwBlock
  proc hwBlock(b: var HwBlock; f: pointer): pointer =
    b = HwBlock(isa: addr hwGlobalBlock, flags: 1'i32 shl 28, invoke: f, descriptor: addr hwBlockDesc)
    addr b
  proc device(): ObjcId = objcSend(ObjcId, objcClass("UIDevice"), "currentDevice")
  proc queue(): ObjcId =
    if motionQueue == nil:
      motionQueue = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSOperationQueue"), "alloc"), "init")
    motionQueue

proc canSensor*(kind: SensorKind): bool =
  ## The device has that sensor.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroHardware", "sensorCan", jactivity(), ord(kind)) == "1"
  elif defined(ios):
    try:
      case kind
      of skPressure: result = objcSend(bool, objcClass("CMAltimeter"), "isRelativeAltitudeAvailable")
      of skSteps: result = objcSend(bool, objcClass("CMPedometer"), "isStepCountingAvailable")
      of skCompass:
        result = (objcSend(uint, objcClass("CMMotionManager"), "availableAttitudeReferenceFrames") and 4) != 0
      of skProximity:
        # (turned on to see that it can be: it stays off where there is none)
        if kind in sensorsOn: return true
        let d = device()
        objcSend(void, d, "setProximityMonitoringEnabled:", true)
        result = objcSend(bool, d, "isProximityMonitoringEnabled")
        objcSend(void, d, "setProximityMonitoringEnabled:", false)
      of skLight, skTemperature: result = false        # (none an app may read)
    except CatchableError: result = false
  elif defined(windows) or linuxDesk: findSensor(kind)
  else: false

proc startSensor*(kind: SensorKind): bool {.discardable.} =
  ## Turns the sensor on (it uses a little power: `stopSensor` when done); false when there is
  ## none. Its first value comes a moment after.
  when androidApp:
    result = javaAvailable() and javaStatic("org.retro.RetroHardware", "sensorStart", jactivity(), ord(kind)) == "1"
    if result: sensorsOn.incl kind
  elif defined(ios):
    if kind in sensorsOn: return true
    if not canSensor(kind): return false
    iosValue[kind] = NaN
    try:
      case kind
      of skPressure:
        if altimeter == nil:
          altimeter = objcSend(ObjcId, objcSend(ObjcId, objcClass("CMAltimeter"), "alloc"), "init")
        objcSend(void, altimeter, "startRelativeAltitudeUpdatesToQueue:withHandler:", queue(),
                 hwBlock(altBlock, cast[pointer](onAltitude)))
      of skSteps:
        # (since the device started -- CoreMotion keeps the last seven days)
        if pedometer == nil:
          pedometer = objcSend(ObjcId, objcSend(ObjcId, objcClass("CMPedometer"), "alloc"), "init")
        let up = objcSend(float, objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo"), "systemUptime")
        let since = objcSend(ObjcId, objcClass("NSDate"), "dateWithTimeIntervalSinceNow:", -up)
        objcSend(void, pedometer, "startPedometerUpdatesFromDate:withHandler:", since,
                 hwBlock(stepBlock, cast[pointer](onSteps)))
      of skCompass:
        if motion == nil:
          motion = objcSend(ObjcId, objcSend(ObjcId, objcClass("CMMotionManager"), "alloc"), "init")
        objcSend(void, motion, "setDeviceMotionUpdateInterval:", 0.1)
        objcSend(void, motion, "startDeviceMotionUpdatesUsingReferenceFrame:", uint(4))   # (x to magnetic north)
      of skProximity:
        objcSend(void, device(), "setProximityMonitoringEnabled:", true)
      of skLight, skTemperature: return false
      sensorsOn.incl kind
      result = true
    except CatchableError: result = false
  elif defined(windows) or linuxDesk:
    result = findSensor(kind)
    if result: sensorsOn.incl kind
  else: false

proc stopSensor*(kind: SensorKind) =
  ## Turns the sensor off.
  if kind notin sensorsOn: return
  sensorsOn.excl kind
  when androidApp:
    discard javaStatic("org.retro.RetroHardware", "sensorStop", ord(kind))
  elif defined(ios):
    try:
      case kind
      of skPressure: objcSend(void, altimeter, "stopRelativeAltitudeUpdates")
      of skSteps: objcSend(void, pedometer, "stopPedometerUpdates")
      of skCompass: objcSend(void, motion, "stopDeviceMotionUpdates")
      of skProximity: objcSend(void, device(), "setProximityMonitoringEnabled:", false)
      of skLight, skTemperature: discard
    except CatchableError: discard

proc sensor*(kind: SensorKind): float =
  ## The sensor's latest value (see `SensorKind` for its unit); NaN while none came yet or it
  ## is off. Ask for frames meanwhile (`wakeIn`) to show it as it changes.
  result = NaN
  if kind notin sensorsOn: return
  when androidApp:
    let s = javaStatic("org.retro.RetroHardware", "sensor", ord(kind))
    if s.len > 0: result = (try: parseFloat(s) except ValueError: NaN)
  elif defined(ios):
    try:
      case kind
      of skPressure, skSteps: result = iosValue[kind]
      of skCompass:
        let dm = objcSend(ObjcId, motion, "deviceMotion")
        if dm != nil:
          # (yaw 0: the device's right side to magnetic north -- its top then west)
          let yaw = objcSend(float, objcSend(ObjcId, dm, "attitude"), "yaw") * 180 / PI
          result = floorMod(270.0 - yaw, 360.0)
      of skProximity:
        result = if objcSend(bool, device(), "proximityState"): 0.0 else: 5.0
      of skLight, skTemperature: discard
    except CatchableError: result = NaN
  elif defined(windows) or linuxDesk:
    discard keptAsk(addr sensorKept[kind], 200, sensorAsks[kind], sensorSaid[kind], name = "system: sensor")
    if sensorSaid[kind].len > 0: result = (try: parseFloat(sensorSaid[kind]) except ValueError: NaN)

# ---- the screen on, locked; saving power -------------------------------------------------------------------

when defined(windows):
  proc openInputDesktop(flags: uint32; inherit: int32; access: uint32): pointer
    {.stdcall, winapi: "user32", importc: "OpenInputDesktop".}
  proc closeDesktop(h: pointer): int32 {.stdcall, winapi: "user32", importc: "CloseDesktop".}
  type PowerStatus2 = object
    acLine, batteryFlag, percent, saver: uint8
    lifeTime, fullLifeTime: uint32
  proc getSystemPowerStatus2(s: ptr PowerStatus2): int32
    {.stdcall, winapi: "kernel32", importc: "GetSystemPowerStatus".}
when defined(macosx) and not defined(ios):
  type CFRef = pointer
  var cgSession: proc (): CFRef {.cdecl.}
  var cfDictGet: proc (d, k: CFRef): CFRef {.cdecl.}
  var cfStr: proc (a: pointer; s: cstring; enc: uint32): CFRef {.cdecl.}
  var cfBool: proc (b: CFRef): uint8 {.cdecl.}
  var cfRelease: proc (r: CFRef) {.cdecl.}
  var cgLoaded: bool

var lockCache: tuple[at: float; v: bool] = (-100.0, false)

proc screenLocked*(): bool =
  ## The screen is locked now: the system's lock screen is up (the user away). Looked at no more
  ## than twice a second.
  if epochTime() - lockCache.at < 0.5: return lockCache.v
  var v = false
  when androidApp:
    v = javaAvailable() and javaStatic("org.retro.RetroHardware", "screenLocked", jactivity()) == "1"
  elif defined(ios):
    try: v = not objcSend(bool, objcSend(ObjcId, objcClass("UIApplication"), "sharedApplication"),
                          "isProtectedDataAvailable")
    except CatchableError: v = false
  elif defined(macosx):
    if not cgLoaded:
      cgLoaded = true
      let cg = loadLib("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
      let cf = loadLib("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
      if cg != nil and cf != nil:
        cgSession = cast[typeof(cgSession)](cg.symAddr("CGSessionCopyCurrentDictionary"))
        cfDictGet = cast[typeof(cfDictGet)](cf.symAddr("CFDictionaryGetValue"))
        cfStr = cast[typeof(cfStr)](cf.symAddr("CFStringCreateWithCString"))
        cfBool = cast[typeof(cfBool)](cf.symAddr("CFBooleanGetValue"))
        cfRelease = cast[typeof(cfRelease)](cf.symAddr("CFRelease"))
    if cgSession != nil and cfDictGet != nil and cfStr != nil and cfBool != nil:
      let d = cgSession()
      if d != nil:
        let k = cfStr(nil, "CGSSessionScreenIsLocked", 0x08000100'u32)
        let b = cfDictGet(d, k)
        v = b != nil and cfBool(b) != 0
        cfRelease(k)
        cfRelease(d)
  elif defined(windows):
    # (the lock screen's desktop is not the user's: the input desktop can't be opened then)
    let h = openInputDesktop(0, 0, 0x0100)      # DESKTOP_SWITCHDESKTOP
    v = h == nil
    if h != nil: discard closeDesktop(h)
  elif defined(wasm): v = false
  else:
    let lc = findExe("loginctl")
    if lc.len > 0:
      let sid = getEnv("XDG_SESSION_ID")
      if sid.len > 0:
        v = outOf(lc, ["show-session", sid, "-p", "LockedHint", "--value"], 800) == "yes"
  lockCache = (epochTime(), v)
  v

var onCache: tuple[at: float; v: bool] = (-100.0, true)

proc screenOn*(): bool =
  ## The screen is on and shows the app's system -- not dark, not the lock screen (a desktop:
  ## not locked). Looked at no more than once a second; the kit runs no timed frames while it is
  ## off on a phone (`framesHeld`).
  if epochTime() - onCache.at < 1: return onCache.v
  var v = true
  when androidApp:
    v = not javaAvailable() or javaStatic("org.retro.RetroHardware", "screenOn", jactivity()) != "0"
  elif defined(ios):
    v = not screenLocked()
  else:
    v = not screenLocked()
  onCache = (epochTime(), v)
  v

proc powerSaving*(): bool =
  ## The device saves power now (Android's battery saver, iOS's and macOS's Low Power Mode,
  ## Windows' battery saver, Linux's power-saver profile): do less by the clock.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroHardware", "powerSaving", jactivity()) == "1"
  elif defined(ios) or defined(macosx):
    try: objcSend(bool, objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo"), "isLowPowerModeEnabled")
    except CatchableError: false
  elif defined(windows):
    var s: PowerStatus2
    getSystemPowerStatus2(addr s) != 0 and s.saver == 1
  elif defined(wasm): false
  else:
    let pp = findExe("powerprofilesctl")
    pp.len > 0 and outOf(pp, ["get"], 800) == "power-saver"

when androidApp:
  import std/atomics
  import offframe
  var savingSaid: Atomic[int]     # (0.99.17: Java's last answer, 1 saving; asked off the frame)

proc powerSavingNow*(): bool =
  ## `powerSaving`, quick enough to ask every few seconds from the frames: on Linux the firmware's
  ## platform profile only ("low-power" -- what the power profiles' power-saver sets where the
  ## machine has one), the power profiles' program not run (0.98). 0.99.17, Android: Java's last
  ## answer, the next asked on the kit's thread for system calls -- it was a call into Java in the
  ## frame (Dial's speed log: five a minute).
  when androidApp:
    if javaAvailable():
      offFrame(proc () {.gcsafe.} =
        {.cast(gcsafe).}: savingSaid.store(if powerSaving(): 1 else: 0), "system: powerSaving")
    savingSaid.load == 1
  elif defined(ios) or defined(macosx) or defined(windows) or defined(wasm):
    powerSaving()
  else:
    # (read into a buffer of its own: nothing allocated, it is asked from the frames)
    var f: File
    if not open(f, "/sys/firmware/acpi/platform_profile"): return false
    var buf: array[16, char]
    let n = readBuffer(f, addr buf[0], buf.len)
    close(f)
    const want = "low-power"
    if n < want.len: return false
    for i, c in want:
      if buf[i] != c: return false
    n == want.len or buf[want.len] in {'\n', ' ', '\0'}
