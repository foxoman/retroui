## (the kit's own, for retroui/notify and retroui/notifyat) The system's notification center on
## iOS, and on macOS for an app in a bundle (0.99.11): notifications with buttons -- what is
## pressed comes back, the app opened for it --, and notifications at a time of the calendar,
## shown by the system with the app closed (UNCalendarNotificationTrigger).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

when defined(ios) or defined(macosx):
  import std/[locks, strutils, times]
  when not defined(ios): import std/dynlib
  import native
  from uirelays/input import interruptWaitEvent

  type
    NBlockDesc = object
      reserved, size: culong
    NBlock = object
      isa: pointer
      flags, reserved: int32
      invoke: pointer
      descriptor: ptr NBlockDesc

  proc objc_allocateClassPair(super: pointer; name: cstring; extra: int): pointer {.importc, cdecl.}
  proc objc_registerClassPair(cls: pointer) {.importc, cdecl.}
  proc class_addMethod(cls, name, imp: pointer; types: cstring): bool {.importc, cdecl.}

  var concreteGlobalBlockN {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]
  var nDesc = NBlockDesc(size: culong(sizeof(NBlock)))
  var unAllowed* {.volatile.}: int
    ## (0 not asked, 1 asking, 2 yes, 3 no)
  proc onAllowed(b: ptr NBlock; ok: bool; err: ObjcId) {.cdecl.} = unAllowed = if ok: 2 else: 3
  var allowBlock = NBlock(flags: 1'i32 shl 28, descriptor: addr nDesc)

  var
    pressLock: Lock
    pressed: seq[tuple[tag, action: string]]
    delegate: ObjcId
    categoryKeys: seq[string]       # (each set of buttons a category: "retro.<its place>")
    categories: seq[ObjcId]
  initLock(pressLock)

  var usable = 0                  # (macOS: 0 not asked, 1 yes, -1 no)

  proc unUsable*(): bool =
    ## The system's notification center can be had: iOS; macOS for an app in a bundle (a bare
    ## program has none: it would stop the app).
    when defined(ios): true
    else:
      if usable == 0:
        usable = -1
        # (the framework loaded: a program does not link it)
        discard dynlib.loadLib("/System/Library/Frameworks/UserNotifications.framework/UserNotifications")
        autoreleasePool:
          if objcClass("UNUserNotificationCenter") != nil and
             objcSend(ObjcId, objcSend(ObjcId, objcClass("NSBundle"), "mainBundle"), "bundleIdentifier") != nil:
            usable = 1
      usable == 1

  proc unCenter*(): ObjcId =
    ## The notification center.
    objcSend(ObjcId, objcClass("UNUserNotificationCenter"), "currentNotificationCenter")

  proc unAsk*() =
    ## Asks the user once to allow the app's notifications (`unAllowed` tells).
    if unAllowed != 0: return
    unAllowed = 1
    allowBlock.isa = addr concreteGlobalBlockN
    allowBlock.invoke = cast[pointer](onAllowed)
    try:
      # (alert, sound and badge: 4 | 2 | 1)
      objcSend(void, unCenter(), "requestAuthorizationWithOptions:completionHandler:", culong(7),
               addr allowBlock)
    except CatchableError: unAllowed = 3

  proc onResponse(self, cmd, center, response: ObjcId; handler: pointer) {.cdecl.} =
    ## (a button pressed -- or the notification itself: the system's own action, left out)
    let action = toNim(objcSend(ObjcId, response, "actionIdentifier"))
    let request = objcSend(ObjcId, objcSend(ObjcId, response, "notification"), "request")
    let tag = toNim(objcSend(ObjcId, request, "identifier")).split('#')[0]
    if not action.startsWith("com.apple."):
      withLock pressLock: pressed.add (tag, action)
      interruptWaitEvent()
    if handler != nil: cast[proc (b: pointer) {.cdecl.}](cast[ptr NBlock](handler).invoke)(handler)

  proc onPresent(self, cmd, center, note: ObjcId; handler: pointer) {.cdecl.} =
    ## (one comes while the app is in front: shown all the same -- list, banner, sound)
    if handler != nil:
      cast[proc (b: pointer; o: culong) {.cdecl.}](cast[ptr NBlock](handler).invoke)(
        handler, culong(16 or 8 or 4 or 2))

  proc unSetUp*() =
    ## The kit hears the presses (the center's delegate): at the start, for a press that opened
    ## the app.
    if delegate != nil or not unUsable(): return
    var cls = objcClass("RetroNoteDelegate")
    if cls == nil:
      cls = objc_allocateClassPair(objcClass("NSObject"), "RetroNoteDelegate", 0)
      if cls == nil: return
      discard class_addMethod(cls, sel("userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:"),
                              cast[pointer](onResponse), "v@:@@@?")
      discard class_addMethod(cls, sel("userNotificationCenter:willPresentNotification:withCompletionHandler:"),
                              cast[pointer](onPresent), "v@:@@@?")
      objc_registerClassPair(cls)
    delegate = objcSend(ObjcId, objcSend(ObjcId, cls, "alloc"), "init")
    autoreleasePool: objcSend(void, unCenter(), "setDelegate:", delegate)

  proc array(items: openArray[ObjcId]): ObjcId =
    if items.len == 0: objcSend(ObjcId, objcClass("NSArray"), "array")
    else: objcSend(ObjcId, objcClass("NSArray"), "arrayWithObjects:count:", unsafeAddr items[0],
                   culong(items.len))

  proc category(actions: openArray[string]): string =
    ## (the category of these buttons, made once: its name)
    let key = actions.join("\x1F")
    var i = categoryKeys.find(key)
    if i < 0:
      var acts: seq[ObjcId]
      for a in actions[0 ..< min(actions.len, 4)]:
        # (Foreground, 4: the press opens the app)
        acts.add objcSend(ObjcId, objcClass("UNNotificationAction"), "actionWithIdentifier:title:options:",
                          nsString(a), nsString(a), culong(4))
      let cat = objcSend(ObjcId, objcClass("UNNotificationCategory"),
                         "categoryWithIdentifier:actions:intentIdentifiers:options:",
                         nsString("retro." & $categoryKeys.len), array(acts), array([]), culong(0))
      objcSend(void, cat, "retain")
      categoryKeys.add key
      categories.add cat
      objcSend(void, unCenter(), "setNotificationCategories:",
               objcSend(ObjcId, objcClass("NSSet"), "setWithArray:", array(categories)))
      i = categoryKeys.high
    "retro." & $i

  proc content(title, body: string; actions: openArray[string]; badge: int): ObjcId =
    ## (what one shows, autoreleased)
    result = objcSend(ObjcId, objcSend(ObjcId, objcSend(ObjcId, objcClass("UNMutableNotificationContent"),
                      "alloc"), "init"), "autorelease")
    objcSend(void, result, "setTitle:", nsString(title))
    objcSend(void, result, "setBody:", nsString(body))
    if badge > 0:
      objcSend(void, result, "setBadge:", objcSend(ObjcId, objcClass("NSNumber"), "numberWithInteger:", badge))
    if actions.len > 0: objcSend(void, result, "setCategoryIdentifier:", nsString(category(actions)))

  proc unNotify*(title, body, tag: string; badge = 0; actions: openArray[string] = []): bool =
    ## A notification now (`tag`: in the place of the last of that tag), with buttons.
    if not unUsable(): return false
    unSetUp()
    unAsk()
    if unAllowed == 3: return false
    try:
      autoreleasePool:
        let id = if tag.len > 0: tag else: $epochTime()
        let r = objcSend(ObjcId, objcClass("UNNotificationRequest"), "requestWithIdentifier:content:trigger:",
                         nsString(id), content(title, body, actions, badge), nil)
        objcSend(void, unCenter(), "addNotificationRequest:withCompletionHandler:", r, nil)
      true
    except CatchableError: false

  proc unSchedule*(at: Time; title, body, tag: string; days: set[WeekDay]): bool =
    ## A notification the system shows at `at` -- or each week at its hour on `days` --, the app
    ## running or not.
    if not unUsable(): return false
    unSetUp()
    unAsk()
    if unAllowed == 3: return false
    let t = at.local
    try:
      autoreleasePool:
        let c = content(title, body, [], 0)
        for d in (if days.card == 0: {dMon} else: days):
          let parts = objcSend(ObjcId, objcSend(ObjcId, objcSend(ObjcId, objcClass("NSDateComponents"),
                               "alloc"), "init"), "autorelease")
          if days.card == 0:
            objcSend(void, parts, "setYear:", t.year)
            objcSend(void, parts, "setMonth:", ord(t.month))
            objcSend(void, parts, "setDay:", t.monthday)
          else:
            objcSend(void, parts, "setWeekday:", (ord(d) + 1) mod 7 + 1)   # (1 Sunday .. 7 Saturday)
          objcSend(void, parts, "setHour:", t.hour)
          objcSend(void, parts, "setMinute:", t.minute)
          objcSend(void, parts, "setSecond:", t.second)
          let trigger = objcSend(ObjcId, objcClass("UNCalendarNotificationTrigger"),
                                 "triggerWithDateComponents:repeats:", parts, days.card > 0)
          let id = if days.card == 0: tag else: tag & "#" & $ord(d)
          let r = objcSend(ObjcId, objcClass("UNNotificationRequest"), "requestWithIdentifier:content:trigger:",
                           nsString(id), c, trigger)
          objcSend(void, unCenter(), "addNotificationRequest:withCompletionHandler:", r, nil)
      true
    except CatchableError: false

  proc unUnschedule*(tag: string) =
    ## The notifications `unSchedule` set at `tag` taken away, to come and come.
    if not unUsable(): return
    try:
      autoreleasePool:
        var ids = @[nsString(tag)]
        for d in 0 .. 6: ids.add nsString(tag & "#" & $d)
        objcSend(void, unCenter(), "removePendingNotificationRequestsWithIdentifiers:", array(ids))
        objcSend(void, unCenter(), "removeDeliveredNotificationsWithIdentifiers:", array(ids))
    except CatchableError: discard

  when defined(macosx) and not defined(ios):
    # ---- a bare program's buttons: a helper bundle of its own (0.99.12) ---------------------------
    # (macOS's notification center takes only an app in a bundle: for a bare program the kit makes
    # one -- "<its name>.app" in its folder under Application Support: a copy of the program, its
    # Info.plist naming it retro.notify.<its name>, no Dock icon --, started with `open` as each
    # notification with buttons goes to it (a file in its "requests" folder). The copy, seeing that
    # bundle as its own as it starts, is the helper: it shows them, writes what is pressed in a file
    # the program reads ("pressed"), brings the program up -- starts it when it is closed --, and
    # ends when nothing came for 20 seconds; a press after that starts it again, as the system
    # starts an app for one.)
    import std/[os, osproc]
    proc kill(pid, sig: cint): cint {.importc, header: "<signal.h>".}
    proc CFRunLoopRunInMode(mode: pointer; secs: float; returnAfterSource: bool): int32 {.importc, cdecl.}
    var kCFRunLoopDefaultMode {.importc.}: pointer

    const HelperIdPrefix = "retro.notify."

    proc helperName(): string = getAppFilename().splitFile.name
    proc helperDir(): string =
      getHomeDir() / "Library" / "Application Support" / ("retro-" & helperName()) / "Notify"
    proc helperApp(): string = helperDir() / (helperName() & ".app")

    proc helperPlist(name: string): string =
      ## (the helper's Info.plist: its own id, the app's name shown, no Dock icon)
      var id = name
      for c in id.mitems:
        if c notin {'a'..'z', 'A'..'Z', '0'..'9', '.', '-'}: c = '-'
      let n = name.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"))
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" " &
        "\"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\"><dict>\n" &
        "<key>CFBundleIdentifier</key><string>" & HelperIdPrefix & id & "</string>\n" &
        "<key>CFBundleName</key><string>" & n & "</string>\n" &
        "<key>CFBundleExecutable</key><string>" & n & "</string>\n" &
        "<key>CFBundlePackageType</key><string>APPL</string>\n" &
        "<key>CFBundleShortVersionString</key><string>1.0</string>\n" &
        "<key>LSUIElement</key><true/>\n</dict></plist>\n"

    proc helperReady(): bool =
      ## (the helper bundle made -- again when the program changed: its copy the program as it is)
      let app = helperApp()
      let exe = app / "Contents" / "MacOS" / helperName()
      let me = getAppFilename()
      try:
        if fileExists(exe) and getFileSize(exe) == getFileSize(me) and
           getLastModificationTime(exe) >= getLastModificationTime(me):
          return true
        createDir(app / "Contents" / "MacOS")
        removeFile(exe)
        copyFileWithPermissions(me, exe)          # (a copy, not a link: signing it changes the file)
        writeFile(app / "Contents" / "Info.plist", helperPlist(helperName()))
        if fileExists("/usr/bin/codesign"):
          discard execCmdEx("/usr/bin/codesign --force --sign - " & quoteShell(app))   # (ad hoc: as the linker signs)
        true
      except OSError, IOError: false

    proc helperNotify*(title, body, tag: string; actions: openArray[string]): bool =
      ## A bare program's notification with buttons, through its helper; false when there is none.
      if not helperReady(): return false
      let dir = helperDir() / "requests"
      try:
        createDir(dir)
        writeFile(helperDir() / "app", $getCurrentProcessId() & "\n" & getAppFilename())
        let f = dir / $(epochTime() * 1e6).int64 & ".req"
        writeFile(f & ".part", tag & "\x1E" & title & "\x1E" & body & "\x1E" & actions.join("\x1F"))
        moveFile(f & ".part", f)
        execCmdEx("/usr/bin/open -g " & quoteShell(helperApp())).exitCode == 0
      except OSError, IOError: false

    var helperLooked = 0.0

    proc helperPressed(): seq[tuple[tag, action: string]] =
      ## (what the helper wrote as pressed, taken -- looked at four times a second)
      let now = epochTime()
      if now - helperLooked < 0.25 and now >= helperLooked: return
      helperLooked = now
      let f = helperDir() / "pressed"
      if not fileExists(f): return
      try:
        let s = readFile(f)
        removeFile(f)
        for line in s.splitLines:
          let p = line.split('\x1F')
          if p.len == 2: result.add (p[0], p[1])
      except OSError, IOError: discard

    proc runHelper() =
      ## (the program as its own helper: notifications shown, presses written, the program brought up)
      let dir = helperDir()
      autoreleasePool:
        let app = objcSend(ObjcId, objcClass("NSApplication"), "sharedApplication")
        discard objcSend(bool, app, "setActivationPolicy:", 1)     # (accessory: no Dock icon)
        objcSend(void, app, "finishLaunching")
      unSetUp()
      unAsk()
      var idle = 0.0
      while idle < 20:
        autoreleasePool:
          discard CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.25, false)
          for kind, f in walkDir(dir / "requests"):
            if kind != pcFile or not f.endsWith(".req"): continue
            let p = (try: readFile(f) except IOError: "").split('\x1E')
            try: removeFile(f) except OSError: discard
            if p.len == 4:
              discard unNotify(p[1], p[2], p[0], 0, (if p[3].len > 0: p[3].split('\x1F') else: @[]))
              idle = 0
          var got: seq[tuple[tag, action: string]]
          withLock pressLock: swap(got, pressed)
          if got.len > 0:
            idle = 0
            try:
              var f = open(dir / "pressed", fmAppend)
              for (tag, action) in got: f.writeLine(tag & "\x1F" & action)
              f.close()
            except IOError: discard
            # (the program brought up -- started when it is closed)
            let a = (try: readFile(dir / "app") except IOError: "").splitLines
            if a.len >= 2:
              let pid = try: parseInt(a[0]) except ValueError: 0
              if pid > 0 and kill(cint(pid), 0) == 0:
                let r = objcSend(ObjcId, objcClass("NSRunningApplication"), "runningApplicationWithProcessIdentifier:",
                                 cint(pid))
                if r != nil: discard objcSend(bool, r, "activateWithOptions:", culong(2))
              elif fileExists(a[1]):
                try: discard startProcess(a[1], workingDir = a[1].parentDir, options = {})
                except OSError: discard
        idle += 0.25

  proc unPressed*(): seq[tuple[tag, action: string]] =
    ## The buttons pressed since it was last asked (0.99.12, a bare program on macOS: through its
    ## helper too).
    withLock pressLock: swap(result, pressed)
    when defined(macosx) and not defined(ios): result.add helperPressed()

  unSetUp()     # (at the start: a press that opened the app is heard)
  when defined(macosx) and not defined(ios):
    # (0.99.12: started as a bare program's helper -- its bundle the helper's --: that, not the app)
    if unUsable():
      var me = ""
      autoreleasePool:
        me = toNim(objcSend(ObjcId, objcSend(ObjcId, objcClass("NSBundle"), "mainBundle"), "bundleIdentifier"))
      if me.startsWith(HelperIdPrefix):
        runHelper()
        quit(0)
