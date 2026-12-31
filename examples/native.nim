## The system the app runs on, from Nim: what this device is, what the user lets the app use, the
## app's icon and notifications (retroui/systemall) -- and on each system a call made straight to
## its own API (retroui/native), or asked for anything by its name (retroui/anyapi): Java on Android,
## Objective-C on macOS and iOS, Win32, COM and the hardware's list on Windows, any C library and any
## service of the desktop's on Linux, a page's browser.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui, retroui/[systemall, anyapi]        # (anyapi brings native along)

var
  page = 0
  screenOn = false
  work = 30
  unread = 0
  answer = ""
  dark = systemDarkMode()
  batteryText: tuple[level: int; text: string]

template part(words: string; which: static SystemPart) =
  ## A part of the device or of the user's data: what the user said, and the way to change it.
  field words:
    case systemAllowed(which)
    of paYes: statusPill "Allowed", stGood
    of paNone: statusPill "Not here", stNeutral
    of paAsk:
      row:
        if button("Ask"): askSystem(which)                   # (the system's own question)
    of paNo:
      row:
        statusPill "Refused", stBad
        if button("Settings"): discard openSettings("app")   # (only there can it be changed)

proc devicePage() =
  heading "This device"
  form 0:
    field "Device:": label deviceName()
    field "System:": label osVersion()
    field "User:":
      if userName().len > 0: label userName() else: label "-"   # (an `if` of the two: a copy each frame)
    field "Battery:":
      let b = batteryLevel()
      # (its text made when the level changes, not each frame)
      if b != batteryText.level or batteryText.text.len == 0:
        batteryText = (b, if b < 0: "unknown" else: $b & "%")
      label batteryText.text
    field "Dark mode:": label(if dark: "on" else: "off")
  row:
    if button("&Beep"): beepSystem()
    if systemHas(sfHaptic) and button("&Tap"): haptic()
    if button("&Settings"): discard openSettings("display")
  if toggle("&Keep the screen on", screenOn):
    answer = if keepScreenOn(screenOn): "Done." else: "Not on this system."

proc allowedPage() =
  heading "What you allow"
  form 0:
    part "Notifications:", spNotifications
    part "Camera:", spCamera
    part "Microphone:", spMicrophone
    part "Place:", spPlace
    part "Contacts:", spContacts
    part "Calendar:", spCalendar
    part "Photos:", spPhotos

proc iconPage() =
  heading "The icon, the window, notifications"
  row:
    if button("&Notify"):
      unread += 1
      if not notify("Order 1042", "Ready at the counter", tag = "orders"): toast("Order 1042 is ready")
      setBadge(unread)
    if button("&Read"):
      unread = 0
      clearNotification("orders")
      setBadge(0)
    if systemHas(sfShare) and button("S&hare"): discard share(text = "Order 1042 is ready")
  if systemHas(sfIconProgress):
    row:
      label "Progress on the icon:"
      if slider(work, 0, 100, w = dp(160)): iconProgress(if work == 100: -1.0 else: work / 100)
  if canUnifiedTitleBar():
    var own = unifiedTitleBar()
    if checkBox("The title bar is the app's", own): setUnifiedTitleBar(own)

proc straightPage() =
  heading "Straight to the system"
  when defined(android):
    if button("Package name (Java)"): answer = javaActivity("getPackageName")
    if button("Android toast"): showAndroidToast("Hello from Nim")
    if button("Build.MODEL"): answer = javaStatic("android.os.Build", "MODEL")
    if button("Tell me each minute"):                  # (what Java calls back)
      answer = "Waiting for the clock"
      javaReceive("android.intent.action.TIME_TICK", proc (extras: JsonNode) = answer = "A minute went by")
  elif defined(macosx) or defined(ios):
    if button("Host name (Objective-C)"):
      let info = objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo")
      answer = toNim(objcSend(ObjcId, info, "hostName"))
  elif defined(wasm):
    if button("Processors (the browser)"): answer = $jsGet("navigator.hardwareConcurrency").getInt & " to work with"
    if button("Room for files"):
      jsAsk("navigator.storage.estimate", proc (r: JsonNode) =
        answer = $(r{"quota"}.getBiggestInt div (1 shl 20)) & " MB for this page")
  elif defined(windows):
    if button("Documents folder (Win32)"): answer = windowsDocumentsFolder()
    if button("The processor (WMI)"):
      answer = ""
      for p in wmi("SELECT Name, NumberOfCores FROM Win32_Processor"):
        answer.add p["Name"].getStr & ", " & $p["NumberOfCores"].getInt & " cores\n"
    if button("Every window down (COM)"): comObject("Shell.Application").comCall("MinimizeAll")
  else:
    if button("getpid (libc)"):
      let libc = nativeLib("libc.so.6", "libc.so", "libc.so.7")
      let getpid = nativeProc[proc (): cint {.cdecl.}](libc, "getpid")
      answer = if getpid != nil: "Process " & $getpid() else: "No libc?"
    if button("The battery (a service on the bus)"):
      let b = busGet("org.freedesktop.UPower", "/org/freedesktop/UPower/devices/DisplayDevice",
                     "org.freedesktop.UPower.Device.Percentage")
      answer = if b.kind == JNull: apiError() else: $b.getFloat & " %"
    if inTermux() and button("Battery (Termux:API)"):
      answer = termuxApi("battery-status")

app "Native APIs", 520, 420:
  tabs page, ["Device", "Allowed", "Icon", "Straight"]:
    case page
    of 0: devicePage()
    of 1: allowedPage()
    of 2: iconPage()
    else: straightPage()
    if answer.len > 0: paragraph answer
