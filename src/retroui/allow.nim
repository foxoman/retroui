## Whether the user lets the app use a part of the device or of their data, and the system's own
## question for it (0.99.47): notifications, the camera, the microphone, the place, the contacts,
## the calendar, the photos -- one pair of calls for all of them, on every system.
##
## .. code-block:: nim
##   import retroui, retroui/systemall
##   case systemAllowed(spCamera)
##   of paYes: cameraView("scan")
##   of paAsk:
##     if button("&Use the camera"): askSystem(spCamera)          # the system's question, once
##   of paNo:
##     label "The camera is off for this app."
##     if button("&Settings"): openSettings("app")                # only there can it be changed
##   of paNone: label "No camera here."
##
## Ask when the person presses what needs it, never as the app starts: a system asks once, and a
## "no" there is for good. The part is known as the program is compiled (`spCamera`, not a
## variable): `retroapk` declares the permission of those the app names, and of no other.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import uirelays/target
when defined(wasm): import uirelays/services
import std/monotimes
import core, personal, system
when not (defined(wasm) or defined(ios)): import notify
when defined(android) or defined(ios) or defined(macosx): import native
when defined(ios): import applenote

export PersonalAllowed

type SystemPart* = enum
  ## A part of the device, or of the user's data, that a system asks about.
  spNotifications   ## notifications (`notify`)
  spCamera          ## the camera (`cameraView`, `scanner`)
  spMicrophone      ## the microphone (`recordSound`)
  spPlace           ## where the device is (`location`)
  spContacts        ## the user's contacts (`contacts`)
  spCalendar        ## their calendar (`calendarEvents`)
  spPhotos          ## their photos (`photos`)

var askedAt: array[SystemPart, int64]    # (when the system's question was put, ms; 0: not in this run)

proc nowMs(): int64 = getMonoTime().ticks div 1_000_000

proc askedNow(part: SystemPart) =
  ## (`askSystem`'s: the system's question for `part` is up from here)
  askedAt[part] = max(1, nowMs())

proc answered(part: SystemPart; a: PersonalAllowed): PersonalAllowed =
  ## (`systemAllowed`'s: while the question is up -- it takes the window's focus -- a "no" is no
  ## answer yet: `paAsk`)
  if a == paNo and askedAt[part] != 0 and (nowMs() - askedAt[part] < 700 or not ui.active31): paAsk
  else: a

when androidApp:

  proc has(permission: string): bool =
    javaActivity("checkSelfPermission", permission) == "0"

  proc askFor(part: SystemPart; permissions: openArray[string]) =
    ## (the system's dialog; it answers at once where the user said no for good)
    askedNow(part)
    let cls = javaStaticObj("java.lang.Class", "forName", "java.lang.String")
    let arr = javaStaticObj("java.lang.reflect.Array", "newInstance", cls, permissions.len)
    if not arr.isNil:
      for i, p in permissions: discard javaStatic("java.lang.reflect.Array", "set", arr, i, p)
      onUiThread:
        discard javaActivity("requestPermissions", arr, 7302 + ord(part))
    javaRelease(arr, cls)

  proc stateOf(part: SystemPart; permission: string): PersonalAllowed =
    if not javaAvailable(): return paNone
    if has(permission): paYes
    elif askedAt[part] != 0: paNo
    else: paAsk

when defined(ios) or defined(macosx):
  type
    ABlockDesc = object
      reserved, size: culong
    ABlock = object
      isa: pointer
      flags, reserved: int32
      invoke: pointer
      descriptor: ptr ABlockDesc
  var concreteGlobalBlockA {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]
  var aDesc = ABlockDesc(size: culong(sizeof(ABlock)))
  proc onMedia(b: ptr ABlock; ok: bool) {.cdecl.} = discard        # (the status is asked again)
  var mediaBlock = ABlock(flags: 1'i32 shl 28, descriptor: addr aDesc)

  proc mediaType(sound: bool): ObjcId = nsString(if sound: "soun" else: "vide")

  proc mediaAllowed(sound: bool): PersonalAllowed =
    discard nativeLib("/System/Library/Frameworks/AVFoundation.framework/AVFoundation")
    try:
      let cls = objcClass("AVCaptureDevice")
      if cls == nil: return paNone
      case objcSend(int, cls, "authorizationStatusForMediaType:", mediaType(sound))
      of 3: paYes
      of 1, 2: paNo
      else: paAsk
    except CatchableError: paNone

  proc askMedia(sound: bool) =
    discard nativeLib("/System/Library/Frameworks/AVFoundation.framework/AVFoundation")
    mediaBlock.isa = addr concreteGlobalBlockA
    mediaBlock.invoke = cast[pointer](onMedia)
    try:
      objcSend(void, objcClass("AVCaptureDevice"), "requestAccessForMediaType:completionHandler:",
               mediaType(sound), addr mediaBlock)
    except CatchableError: discard

proc notificationsAllowed*(): PersonalAllowed =
  ## Whether the app may show notifications (`systemAllowed(spNotifications)`).
  when androidApp:
    if not javaAvailable(): return paNone
    if androidVersion().sdk < 33: (if notifyAvailable(): paYes else: paNo)
    elif has("android.permission.POST_NOTIFICATIONS"): (if notifyAvailable(): paYes else: paNo)
    elif askedAt[spNotifications] != 0: paNo
    else: paAsk
  elif defined(ios):
    case unAllowed
    of 2: paYes
    of 3: paNo
    else: paAsk
  elif defined(wasm):
    case systemCall("notify.allowed", "")
    of "granted", "yes": paYes
    of "denied", "no": paNo
    of "\0": paNone
    else: paAsk
  else: (if notifyAvailable(): paYes else: paNone)

proc askNotifications*() =
  ## The system's question for them (Android 13 on, iOS; a page's browser asks at the first `notify`).
  when androidApp:
    if javaAvailable() and androidVersion().sdk >= 33:
      askFor(spNotifications, ["android.permission.POST_NOTIFICATIONS"])
  elif defined(ios): unAsk()
  else: discard

proc cameraAllowed*(): PersonalAllowed =
  ## Whether the app may use the camera (`systemAllowed(spCamera)`). A page's browser asks as the
  ## camera is opened: `paAsk` there.
  when androidApp: stateOf(spCamera, "android.permission.CAMERA")
  elif defined(ios) or defined(macosx): mediaAllowed(sound = false)
  elif defined(wasm): paAsk
  else: paYes

proc askCamera*() =
  ## The system's question for the camera.
  when androidApp:
    if javaAvailable(): askFor(spCamera, ["android.permission.CAMERA"])
  elif defined(ios) or defined(macosx): askMedia(sound = false)
  else: discard

proc microphoneAllowed*(): PersonalAllowed =
  ## Whether the app may listen to the microphone (`systemAllowed(spMicrophone)`).
  when androidApp: stateOf(spMicrophone, "android.permission.RECORD_AUDIO")
  elif defined(ios) or defined(macosx): mediaAllowed(sound = true)
  elif defined(wasm): paAsk
  else: paYes

proc askMicrophone*() =
  ## The system's question for the microphone.
  when androidApp:
    if javaAvailable(): askFor(spMicrophone, ["android.permission.RECORD_AUDIO"])
  elif defined(ios) or defined(macosx): askMedia(sound = true)
  else: discard

proc placeAllowed*(): PersonalAllowed =
  ## Whether the app may know where the device is (`systemAllowed(spPlace)`); a system that tells
  ## only once the place is asked for says `paAsk` until then.
  when androidApp: stateOf(spPlace, "android.permission.ACCESS_COARSE_LOCATION")
  elif defined(ios) or defined(macosx):
    try:
      let cls = objcClass("CLLocationManager")
      if cls == nil: return paAsk
      case objcSend(int, cls, "authorizationStatus")
      of 3, 4: paYes
      of 1, 2: paNo
      else: paAsk
    except CatchableError: paNone
  else: paAsk

proc askPlace*() =
  ## The system's question for the place (as the first `location()` asks it).
  when androidApp:
    if javaAvailable(): askFor(spPlace, ["android.permission.ACCESS_COARSE_LOCATION"])
  else: discard location()

template systemAllowed*(part: static SystemPart): PersonalAllowed =
  ## Whether the user lets the app use `part`: `paYes`, `paAsk` (not asked yet), `paNo` (asked, and
  ## refused: only the system's settings change it, `openSettings("app")`), `paNone` (not here).
  ## Quick: call it each frame.
  when part == spNotifications: answered(part, notificationsAllowed())
  elif part == spCamera: answered(part, cameraAllowed())
  elif part == spMicrophone: answered(part, microphoneAllowed())
  elif part == spPlace: answered(part, placeAllowed())
  elif part == spContacts: answered(part, contactsAllowed())
  elif part == spCalendar: answered(part, calendarAllowed())
  else: answered(part, photosAllowed())

template askSystem*(part: static SystemPart) =
  ## The system's own question for `part`, shown once; `systemAllowed` tells the answer in a later
  ## frame. Ask as the person presses what needs it.
  askedNow(part)
  when part == spNotifications: askNotifications()
  elif part == spCamera: askCamera()
  elif part == spMicrophone: askMicrophone()
  elif part == spPlace: askPlace()
  elif part == spContacts: askContacts()
  elif part == spCalendar: askCalendar()
  else: askPhotos()
