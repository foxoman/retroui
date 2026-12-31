## Work an app does while it is closed: a check the system runs every so
## often with no window -- new mail fetched and told in a notification
## (`retroui/notify`), a feed read, a reminder raised.
##
## - **Android:** a periodic job of the system's JobScheduler, run when
##   there is a network and kept across reboots; every 15 minutes at the
##   shortest (Android may wait longer: a low battery, an app seldom
##   opened). When the app is closed the system starts its process for the
##   check: the app's start runs up to `onBackgroundCheck`, without a
##   window, and the check runs; the window opened after that carries on
##   from there. With the app open the check runs beside it, on a thread of
##   its own. The APK needs `retroapk --background`.
## - **Desktops** (0.99.11): the system starts the app's program every so
##   often with `--retro-background-check` -- Windows' Task Scheduler, a
##   launchd job of the user's on macOS, a systemd timer of the user's on
##   Linux --; its start runs up to `onBackgroundCheck`, the check runs, and
##   the program ends there (no window). Kept across reboots; the app
##   running the while changes nothing. `retroBackgroundCheck` runs it too,
##   as the tests do.
## - **iOS** (0.99.11): a background refresh of BGTaskScheduler (iOS 13 and
##   on), when the system finds the time -- often less than asked, and never
##   once the user swiped the app away; `retroios` gives the app's
##   Info.plist what it needs when the app calls `scheduleBackgroundCheck`.
##
## The check runs with no window: no drawing, no dialogs, no toasts --
## files, the network, the database, `notify` and `setBadge`. Settings the
## app keeps are read from its files there (the window's variables are not
## set in a process started for a check).
##
## .. code-block:: nim
##   import retroui, retro/[notify, bgcheck]
##
##   proc check() {.nimcall, gcsafe.} =
##     {.cast(gcsafe).}:                 # (the kit's calls touch its own globals: allowed here)
##       let n = fetchNewMail()          # (the app's own)
##       if n > 0: discard notify("New mail", $n & " new messages", tag = "inbox")
##
##   onBackgroundCheck(check)            # at the start, before the window
##   scheduleBackgroundCheck(15)         # every 15 minutes; 0 stops it
##   app "Mail", 800, 600:
##     label "..."

import std/[atomics, os, strutils]
import uirelays/target   # (androidApp: an APK, not a program in Termux)
import native
when not (androidApp or defined(ios) or defined(wasm)):
  import std/osproc
  from core import appArguments, testMode

type BackgroundCheck* = proc () {.nimcall, gcsafe.}
  ## What the check does (on a thread of its own, with no window).

var
  theCheck: BackgroundCheck          # set at the start; read by the check's thread
  running: Atomic[bool]              # a check is under way (one at a time)
  inCheck {.threadvar.}: bool        # this thread runs the check

when androidApp:
  # android_glue.c's; weak: a program without the Android driver (in
  # Termux) has none, and nothing then waits
  proc bgRegistered() {.importc: "uirelays_bg_registered", cdecl,
                        codegenDecl: "$1 $2$3 __attribute__((weak))".}
  proc bgHeadless(): cint {.importc: "uirelays_bg_headless", cdecl,
                            codegenDecl: "$1 $2$3 __attribute__((weak))".}

  # RetroBackground.nativeCheck (tools/android/RetroBackground.java): the
  # job's native method, passed on to the driver (which knows no class name).
  # Pointers for JNI's types: the same calls, no jni.h needed (Termux).
  {.emit: """
extern int uirelays_bg_native_check(void *env, void *cls, void *dataDir) __attribute__((weak));
__attribute__((visibility("default")))
int Java_org_retro_RetroBackground_nativeCheck(void *env, void *cls, void *dataDir) {
  return uirelays_bg_native_check ? uirelays_bg_native_check(env, cls, dataDir) : 0;
}
""".}

when androidApp:
  {.emit: """
extern int uirelays_bg_native_call(void *env, void *cls, void *dataDir, void *what, void *arg) __attribute__((weak));
__attribute__((visibility("default")))
int Java_org_retro_RetroBackground_nativeCall(void *env, void *cls, void *dataDir, void *what, void *arg) {
  return uirelays_bg_native_call ? uirelays_bg_native_call(env, cls, dataDir, what, arg) : 0;
}
""".}

var bgExitHooks*: seq[proc () {.nimcall.}]
  ## (what runs when a program started for a check ends: retroui/notify waits for its
  ## notifications to be handed to the system)

proc retroBackgroundCheck*(): cint {.exportc: "uirelays_background_check", dynlib, cdecl, gcsafe.}

# ---- desktops: the system starts the program for a check (0.99.11) ---------------------------------

const CheckFlag = "--retro-background-check"

proc checkName(): string =
  ## (the scheduled job's name: the program's, in plain letters)
  result = "retro-check-"
  for c in getAppFilename().splitFile.name:
    result.add(if c in {'a'..'z', 'A'..'Z', '0'..'9', '-'}: c else: '_')

proc systemdUnits(exe: string; minutes: int): tuple[service, timer: string] =
  ## (Linux: a systemd service of the user's that starts the program for a check, and its timer)
  ("[Unit]\nDescription=" & exe.splitFile.name & "'s background check\n\n[Service]\nType=oneshot\n" &
     "ExecStart=\"" & exe.replace("\\", "\\\\").replace("\"", "\\\"") & "\" " & CheckFlag & "\n",
   "[Unit]\nDescription=" & exe.splitFile.name & "'s background check, every " & $minutes & " minutes\n\n" &
     "[Timer]\nOnBootSec=5min\nOnUnitActiveSec=" & $minutes & "min\n\n[Install]\nWantedBy=timers.target\n")

proc launchdCheck(label, exe: string; minutes: int): string =
  ## (macOS: a launchd job of the user's that starts the program for a check)
  proc x(s: string): string = s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"))
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" " &
    "\"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\"><dict>\n" &
    "<key>Label</key><string>" & x(label) & "</string>\n<key>ProgramArguments</key><array><string>" &
    x(exe) & "</string><string>" & CheckFlag & "</string></array>\n<key>StartInterval</key><integer>" &
    $(minutes * 60) & "</integer>\n<key>ProcessType</key><string>Background</string>\n</dict></plist>\n"

when not (androidApp or defined(ios) or defined(wasm)):
  proc run(exe: string; args: openArray[string]): bool =
    try:
      let p = startProcess(exe, args = args, options = {poUsePath, poStdErrToStdOut})
      result = p.waitForExit(10_000) == 0
      p.close()
    except OSError, IOError: result = false

  proc desktopSchedule(minutes: int): bool =
    ## (the system's own schedule asked to start the program every `minutes`; 0: no more. The same
    ## asked again: nothing changed, its time already counted)
    if testMode(): return false                   # (a test's run: the user's schedule left alone)
    let exe = getAppFilename()
    let name = checkName()
    let mark = getHomeDir() / ".cache" / "retroui" / name & ".minutes"
    let before = try: readFile(mark) except IOError, OSError: ""
    if minutes > 0 and before == $minutes: return true
    when defined(windows):
      let task = "Retro\\" & name
      result = if minutes <= 0: run("schtasks", ["/Delete", "/F", "/TN", task]) or before.len == 0
               else: run("schtasks", ["/Create", "/F", "/SC", "MINUTE", "/MO", $minutes, "/TN", task,
                                      "/TR", quoteShell(exe) & " " & CheckFlag])
    elif defined(macosx):
      let path = getHomeDir() / "Library" / "LaunchAgents" / name & ".plist"
      if fileExists(path): discard run("/bin/launchctl", ["unload", path])
      if minutes <= 0:
        try: removeFile(path) except OSError: discard
        result = true
      else:
        try:
          createDir(path.parentDir)
          writeFile(path, launchdCheck(name, exe, minutes))
          result = run("/bin/launchctl", ["load", path])
        except IOError, OSError: result = false
    else:
      if findExe("systemctl").len == 0: return false
      let dir = getConfigDir() / "systemd" / "user"
      if minutes <= 0:
        discard run("systemctl", ["--user", "disable", "--now", name & ".timer"])
        for ext in [".service", ".timer"]:
          try: removeFile(dir / name & ext) except OSError: discard
        discard run("systemctl", ["--user", "daemon-reload"])
        result = true
      else:
        let (service, timer) = systemdUnits(exe, minutes)
        try:
          createDir(dir)
          writeFile(dir / name & ".service", service)
          writeFile(dir / name & ".timer", timer)
        except IOError, OSError: return false
        discard run("systemctl", ["--user", "daemon-reload"])
        result = run("systemctl", ["--user", "enable", "--now", name & ".timer"])
    if result:
      try:
        createDir(mark.parentDir)
        if minutes > 0: writeFile(mark, $minutes) else: removeFile(mark)
      except IOError, OSError: discard

# ---- iOS: BGTaskScheduler's background refresh (0.99.11) --------------------------------------------

when defined(ios):
  import std/dynlib
  type
    TaskBlockDesc = object
      reserved, size: culong
    TaskBlock = object
      isa: pointer
      flags, reserved: int32
      invoke: pointer
      descriptor: ptr TaskBlockDesc
  var concreteGlobalBlockT {.importc: "_NSConcreteGlobalBlock".}: array[32, pointer]
  var taskDesc = TaskBlockDesc(size: culong(sizeof(TaskBlock)))
  var taskBlock = TaskBlock(flags: 1'i32 shl 28, descriptor: addr taskDesc)
  var
    taskMinutes {.volatile.}: int
    taskRegistered = false

  proc taskId(): string =
    toNim(objcSend(ObjcId, objcSend(ObjcId, objcClass("NSBundle"), "mainBundle"), "bundleIdentifier")) & ".check"

  proc submitTask(minutes: int): bool =
    let sched = objcSend(ObjcId, objcClass("BGTaskScheduler"), "sharedScheduler")
    if sched == nil: return false
    autoreleasePool:
      if minutes <= 0:
        objcSend(void, sched, "cancelTaskRequestWithIdentifier:", nsString(taskId()))
        return true
      let r = objcSend(ObjcId, objcSend(ObjcId, objcClass("BGAppRefreshTaskRequest"), "alloc"),
                       "initWithIdentifier:", nsString(taskId()))
      objcSend(void, r, "setEarliestBeginDate:",
               objcSend(ObjcId, objcClass("NSDate"), "dateWithTimeIntervalSinceNow:", float(minutes * 60)))
      result = objcSend(bool, sched, "submitTaskRequest:error:", r, pointer(nil))
      objcSend(void, r, "release")

  proc onTask(b: pointer; task: ObjcId) {.cdecl.} =
    ## (the system runs the check, on a queue of its own: then it is told, and the next asked)
    discard retroBackgroundCheck()
    {.cast(gcsafe).}:
      objcSend(void, task, "setTaskCompletedWithSuccess:", true)
      discard submitTask(taskMinutes)

  proc registerTask() =
    ## (before the app has finished starting, as iOS asks; only when its Info.plist names the task:
    ## else iOS stops the app)
    if taskRegistered: return
    discard loadLib("/System/Library/Frameworks/BackgroundTasks.framework/BackgroundTasks")
    if objcClass("BGTaskScheduler") == nil: return
    autoreleasePool:
      let allowed = objcSend(ObjcId, objcSend(ObjcId, objcClass("NSBundle"), "mainBundle"),
                             "objectForInfoDictionaryKey:", nsString("BGTaskSchedulerPermittedIdentifiers"))
      if allowed == nil or not objcSend(bool, allowed, "containsObject:", nsString(taskId())): return
      taskBlock.isa = addr concreteGlobalBlockT
      taskBlock.invoke = cast[pointer](onTask)
      taskRegistered = objcSend(bool, objcSend(ObjcId, objcClass("BGTaskScheduler"), "sharedScheduler"),
                                "registerForTaskWithIdentifier:usingQueue:launchHandler:",
                                nsString(taskId()), pointer(nil), addr taskBlock)

proc onBackgroundCheck*(check: BackgroundCheck) =
  ## Registers what the check does. Call it at the app's start, every
  ## start, before its window opens (before `app`) and before anything
  ## slow: on Android a process started for a check runs the app's start
  ## only this far; on a desktop (0.99.11) the program started for a check
  ## runs it here and ends.
  theCheck = check
  when androidApp:
    discard   # (0.99.34: the start goes on to the window -- `app` --, where a process started for a
              # check, a boot, a tile waits: what is registered after this is there too)
  elif defined(ios): registerTask()
  elif not defined(wasm):
    if CheckFlag in appArguments():
      discard retroBackgroundCheck()
      for i in 0 ..< bgExitHooks.len: bgExitHooks[i]()
      quit(0)

proc androidSchedule(minutes: int): bool =
  ## (tools/android/RetroBackground.java, through retroui/native)
  let m = if minutes <= 0: 0 else: max(15, minutes)
  javaStatic("org.retro.RetroBackground", "schedule", jactivity(), m) == "true"

proc scheduleBackgroundCheck*(minutes: int): bool {.discardable.} =
  ## Has the system run the check every `minutes` (Android: 15 at the
  ## least), when there is a network, also after a reboot; 0 stops it.
  ## Asked again for the same period it keeps the time already counted, so
  ## the app calls it at every start. False where nothing is scheduled:
  ## the web, an APK built without `retroapk --background` (`javaError`
  ## says why), iOS without its Info.plist's task, a desktop whose system
  ## would not (no systemd of the user's). 0.99.11: Windows, macOS, Linux,
  ## iOS (see above).
  when androidApp:
    if not javaAvailable(): return false
    androidSchedule(minutes)
  elif defined(ios):
    taskMinutes = max(0, minutes)
    registerTask()
    taskRegistered and submitTask(minutes)
  elif defined(wasm):
    false
  else:
    desktopSchedule(minutes)

proc inBackgroundCheck*(): bool =
  ## True on the thread that runs the check -- there is no window to draw
  ## in, no dialog to show -- and, on Android, while the app's start runs
  ## for one with no window (the process was started for a check).
  result = inCheck
  when androidApp:
    if not result and cast[pointer](bgHeadless) != nil: result = bgHeadless() != 0

proc retroBackgroundCheck*(): cint {.exportc: "uirelays_background_check", dynlib, cdecl, gcsafe.} =
  ## Runs the registered check once, on the calling thread: the system's
  ## side calls it (android_glue.c, on the job's thread, the app's start
  ## run first). 1 when it ran, 0 when there is none or one is under way.
  ## What it raises is written to stderr (Android's log), not passed on.
  var check: BackgroundCheck
  {.cast(gcsafe).}: check = theCheck
  if check == nil or running.exchange(true): return 0
  inCheck = true
  try:
    check()
  except CatchableError, Defect:
    try: stderr.writeLine "background check: " & getCurrentExceptionMsg()
    except IOError: discard
  inCheck = false
  running.store(false)
  1

# ---- (0.99.34) once at the start of the device, a tile pressed: work with no window -----------------

type
  BootWork* = proc () {.nimcall, gcsafe.}
    ## What runs once as the device starts (Android) or the user logs on (computers), no window.
  TileWork* = proc (action: string) {.nimcall, gcsafe.}
    ## What a Quick Settings tile's press does (`retroapk --tile:"Label=action"`), no window.

var
  theBoot: BootWork
  theTile: TileWork
  headlessHooks*: seq[proc (what, arg: string): bool {.nimcall, gcsafe.}]
    ## (the kit's other work with no window -- `retroui/service`'s: a service started again --, each
    ## asked in turn; true: it was theirs)

const BootFlag = "--retro-boot"

proc runHeadless(what, arg: string): cint {.gcsafe.} =
  ## (the work asked for, on this thread: what it raises written to stderr, not passed on)
  try:
    case what
    of "boot":
      var w: BootWork
      {.cast(gcsafe).}: w = theBoot
      if w == nil: return 0
      w()
      return 1
    of "tile":
      var w: TileWork
      {.cast(gcsafe).}: w = theTile
      if w == nil: return 0
      w(arg)
      return 1
    else:
      {.cast(gcsafe).}:
        for h in headlessHooks:
          if h(what, arg): return 1
      return 0
  except CatchableError, Defect:
    try: stderr.writeLine what & ": " & getCurrentExceptionMsg()
    except IOError: discard

proc retroHeadlessCall*(what, arg: cstring): cint {.exportc: "uirelays_headless_call", dynlib, cdecl, gcsafe.} =
  ## (0.99.34) The system's side's call for work with no window (android_glue.c, on a thread of
  ## Java's, the app's start run first): "boot", "tile" with its action, the kit's others
  ## (`headlessHooks`). 1 when it ran.
  runHeadless($what, $arg)

proc bootName(): string =
  result = "retro-boot-"
  for c in getAppFilename().splitFile.name:
    result.add(if c in {'a'..'z', 'A'..'Z', '0'..'9', '-'}: c else: '_')

proc onBoot*(work: BootWork) =
  ## (0.99.34) Registers what runs once when the device starts (Android: its BOOT_COMPLETED, the
  ## process started with no window -- `retroapk --boot`) or the user logs on (Windows' Task
  ## Scheduler, a LaunchAgent of the user's on macOS, an autostart entry on Linux), with no window:
  ## files, `runAsRootNow`, `notify`, `tileState`. It runs only once `runAtBoot(true)` turned it on.
  ## Call it at every start, before the window (before `app`).
  ##
  ## .. code-block:: nim
  ##   proc atBoot() {.nimcall, gcsafe.} =
  ##     if fileExists(swapFile): discard runAsRootNow("swapon " & swapFile)
  ##   onBoot(atBoot)
  theBoot = work
  when not (androidApp or defined(ios) or defined(wasm)):
    if BootFlag in appArguments():
      discard runHeadless("boot", "")
      for i in 0 ..< bgExitHooks.len: bgExitHooks[i]()
      quit(0)

proc bootFlagFile(): string = getHomeDir() / ".cache" / "retroui" / bootName() & ".on"

proc androidBoot(on: bool): bool =
  ## (tools/android/RetroBoot.java: its receiver's switch, kept in the app's settings)
  javaStatic("org.retro.RetroBoot", "enable", jactivity(), on) == "true"

proc canRunAtBoot*(): bool =
  ## (0.99.34) `onBoot`'s work can be run at the start here: an APK made with `retroapk --boot`
  ## (its receiver is in it), Windows, macOS, a Linux with an autostart folder; false on iOS and
  ## the web.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroBoot", "present", jactivity()) == "true"
  elif defined(ios) or defined(wasm): false
  else: true

proc runsAtBoot*(): bool =
  ## (0.99.34) `runAtBoot` is on.
  when androidApp:
    javaAvailable() and javaStatic("org.retro.RetroBoot", "enabled", jactivity()) == "true"
  elif defined(ios) or defined(wasm): false
  else: fileExists(bootFlagFile())

proc runAtBoot*(on: bool): bool {.discardable.} =
  ## (0.99.34) Has `onBoot`'s work run at each start of the device (Android) or log-on (computers),
  ## or no more. False where it cannot (`canRunAtBoot`).
  when androidApp:
    if not javaAvailable(): return false
    androidBoot(on)
  elif defined(ios) or defined(wasm):
    discard on
    false
  else:
    if testMode(): return false                   # (a test's run: the user's log-on left alone)
    let exe = getAppFilename()
    let name = bootName()
    when defined(windows):
      let task = "Retro\\" & name
      result = if on: run("schtasks", ["/Create", "/F", "/SC", "ONLOGON", "/TN", task, "/TR",
                                       quoteShell(exe) & " " & BootFlag])
               else: run("schtasks", ["/Delete", "/F", "/TN", task]) or not fileExists(bootFlagFile())
    elif defined(macosx):
      let path = getHomeDir() / "Library" / "LaunchAgents" / name & ".plist"
      proc x(s: string): string = s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"))
      try:
        if on:
          createDir(path.parentDir)
          writeFile(path, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD " &
            "PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\"><dict>\n" &
            "<key>Label</key><string>" & x(name) & "</string>\n<key>ProgramArguments</key><array><string>" &
            x(exe) & "</string><string>" & BootFlag & "</string></array>\n<key>RunAtLoad</key><true/>\n" &
            "<key>ProcessType</key><string>Background</string>\n</dict></plist>\n")
        else: removeFile(path)
        result = true
      except IOError, OSError: result = false
    else:
      # (the freedesktop's autostart: every desktop of Linux and the BSDs starts it at log-on)
      let path = getConfigDir() / "autostart" / name & ".desktop"
      try:
        if on:
          createDir(path.parentDir)
          writeFile(path, "[Desktop Entry]\nType=Application\nName=" & exe.splitFile.name & " at log-on\n" &
                          "Exec=\"" & exe.replace("\"", "\\\"") & "\" " & BootFlag & "\nNoDisplay=true\n" &
                          "X-GNOME-Autostart-enabled=true\n")
        else: removeFile(path)
        result = true
      except IOError, OSError: result = false
    if result:
      try:
        if on:
          createDir(bootFlagFile().parentDir)
          writeFile(bootFlagFile(), "1")
        else: removeFile(bootFlagFile())
      except IOError, OSError: discard

proc onTile*(work: TileWork) =
  ## (0.99.34) Registers what a Quick Settings tile's press does -- an APK made with
  ## `retroapk --tile:"Label=action"` (up to three) --: `work` runs with the tile's action, on a
  ## thread of its own, the app's window open or not (the app started with no window when it is
  ## not: as for `onBoot`). It sets the tile with `tileState`. Call it at every start, before the
  ## window. Nothing on other systems.
  theTile = work

proc androidTile(action: string; on: bool; text: string): bool =
  ## (tools/android/RetroTile.java: kept in the app's settings, the tile asked to show it)
  javaStatic("org.retro.RetroTile", "state", jactivity(), action, on, text) == "true"

proc tileState*(action: string; on: bool; text = ""): bool {.discardable.} =
  ## (0.99.34) The Quick Settings tile of `action` on or off, and its second line (`text`: "" its
  ## label alone). Kept: the tile shows it whenever the panel is opened. Android; false elsewhere.
  when androidApp:
    javaAvailable() and androidTile(action, on, text)
  else:
    discard (action, on, text)
    false
