## A notification at a time (0.99.9): an alarm, a reminder, a timer's end -- once, or at that
## hour on the days of the week asked for, kept across the app's restarts.
##
## .. code-block:: nim
##   import std/times, retroui/notifyat
##   let at = now() + 25.minutes
##   notifyAt(at.toTime, "Tea", "It has steeped.", tag = "tea")
##   notifyAt(dateTime(2026, mDec, 8, 6, 30, 0, zone = local()).toTime, "Wake up", "",
##            tag = "alarm-1", repeatDays = {dMon .. dFri})
##   cancelNotifyAt("alarm-1")
##
## Android: the system's alarm clock posts it -- on time with the phone asleep, the app closed or
## gone from memory --, set again when the phone starts, the app is updated or the clock or zone
## changes (`retroapk` puts the kit's receiver in the APK of an app that imports this module).
## Android 12 and on let an app set alarms on time when its user allows it (`exactAllowed`,
## `askExactAllowed`); until then the system may bring it a few minutes late. An alarm clock app
## may add `uses-permission android:name=android.permission.USE_EXACT_ALARM` (`--manifest`): no
## question then. 0.99.11: Windows 10 and 11 (its toasts' schedule: the next two weeks of a
## repeating one, more set as the app runs), iOS and macOS (the notification center; a bare
## program on macOS: a launchd job of the user's) and Linux (a systemd timer of the user's and
## `notify-send`, until the user logs out) show it themselves, the app closed. Elsewhere it comes
## while the app runs (a notification of the system's, as `notify`), kept in the app's own
## folder: one whose time passed while the app was closed comes when it starts.
##
## 0.99.63: `wakeAppAt` wakes the app itself at a time, with no window and nothing shown: a recording that begins at nine, a
## backup at night. What is to be done then is registered at every start, before the window:
##
## .. code-block:: nim
##   proc woken(tag: string) {.nimcall, gcsafe.} =
##     {.cast(gcsafe).}:
##       let t = timerOf(tag)                                   # (your own list, from its file)
##       let rec = recordStream(t.url, t.file, t.seconds)
##       rec.keepRunning("Recording " & t.name, t.file)         # retroui/workservice: goes on with no window
##   onAppWoken(woken)
##   app "TV", 900, 600:
##     if button("Record it"): wakeAppAt(film.begins, tag = film.id)
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[times, strutils, os, locks]
import wholefile
import core, notify, glue, offframe, bgcheck, threadstart
import uirelays/services
when defined(android): import native   # (`javaStatic`)
when defined(windows): import wintoast
elif defined(ios) or defined(macosx): import applenote
when not (defined(android) or defined(ios) or defined(windows)): import std/osproc

retroGlue(android = "android/alarm")

type Pending = tuple[tag: string; at: int64; days: int; title, body: string; sys: bool]
  ## (`sys`: the system shows it -- its schedule's, the app running or not --, not the app)

const schedOff = not (defined(windows) or defined(macosx) or defined(ios) or defined(android))
  ## (0.99.14, Linux and the BSDs: the system's schedule is processes -- systemd-run, systemctl --,
  ## run off the frame (`offFrame`); Windows' toasts and Apple's notification center are objects
  ## of the drawing thread's, asked there)

var
  pendingAt: seq[Pending]
  loaded = false
  dirty = false                     # (0.99.14: changed this frame: written once, at its end)
  setLock: Lock
  setDone: seq[tuple[tag: string; at: int64; ok: bool]]   # guarded by setLock: what the schedule said
initLock(setLock)

var setsAsked: seq[string]
  ## (0.99.23: the tags whose set is on the kit's thread, not answered yet -- the system's
  ## schedule may hold them)

proc offOrNow(name: string; work: sink OffWork) =
  ## (0.99.14: on the kit's thread for system calls while the app runs; a program without frames
  ## -- one that ends right after -- waits for it here)
  if appRunning(): offFrame(work, name)
  else: work()

proc daysMask(days: set[WeekDay]): int =
  ## (Monday 1 .. Sunday 64, as the Java has them)
  for d in days: result = result or (1 shl ord(d))

proc nextDay*(at: int64; mask: int; after = 0'i64): int64 =
  ## (the next time after `at` -- and after `after` -- on a day of `mask` (Monday 1 .. Sunday 64),
  ## at its hour on the clock: a summer time change keeps it at its hour)
  let base = fromUnix(at).local
  for i in 1 .. 400:
    let day = base + i.days
    let t = dateTime(day.year, day.month, day.monthday, base.hour, base.minute, base.second,
                     zone = local()).toTime.toUnix
    if (mask and (1 shl ord(day.weekday))) != 0 and t > after: return t
  0

proc storePath(): string = dataDir(getAppFilename().splitFile.name) / "notify-at.txt"
  ## (the program's own folder: two apps keep their own)

proc writeNow() =
  ## (what is set, written: on the kit's thread for system calls -- a disk may wait --, the frame's
  ## changes all at once)
  dirty = false
  var s = ""
  for p in pendingAt:
    s.add p.tag.replace("\t", " ") & "\t" & $p.at & "\t" & $p.days & "\t" &
          p.title.replace("\t", " ").replace("\n", " ") & "\t" &
          p.body.replace("\t", " ").replace("\n", "\\n") & "\t" & (if p.sys: "1" else: "0") & "\n"
  let path = storePath()
  offOrNow("system: notifyAt's file", proc () {.gcsafe.} =
    try:
      createDir(path.parentDir)
      writeWhole(path, s)
    except IOError, OSError: discard)

proc save() =
  ## (0.99.14: written once at the frame's end, however many were set or taken in it -- each
  ## wrote the file before; a program without frames writes now)
  if appRunning(): dirty = true
  else: writeNow()

proc flushHook() {.nimcall.} =
  if dirty: writeNow()

# (0.99.17, Android: the tags this app set and has not taken away, kept on the Nim side too -- a
# tag never set is taken away with no call into Java: Dial cancelled 48 a minute, each a call.
# One that came is still among them: its notification on the screen goes with its cancel. Kept in
# a file beside the store; with none yet -- an app updated from before -- Java's own are asked
# once, and meanwhile every cancel goes to Java as before)
var
  droidTags: seq[string]
  droidRead = false
  droidKnown = false               # (the file was there, or Java's tags came)
  droidDirty = false
  droidSeed: seq[string]           # guarded by setLock: Java's tags, as they came
  droidSeeded = false              # guarded by setLock

proc droidPath(): string = dataDir(getAppFilename().splitFile.name) / "notify-at-tags.txt"

proc droidLoad() =
  if not droidRead:
    droidRead = true
    try:
      for t in readFile(droidPath()).splitLines:
        if t.len > 0: droidTags.add t
      droidKnown = true
    except IOError, OSError:
      when defined(android):
        offOrNow("system: notifyAt's tags", proc () {.gcsafe.} =
          {.cast(gcsafe).}:
            let had = glueCall("org.retro.RetroAlarm", "tags")
            withLock setLock:
              for t in had.split('\n'):
                if t.len > 0: droidSeed.add t
              droidSeeded = true)
      else: droidKnown = true
  if not droidKnown:
    withLock setLock:
      if droidSeeded:
        for t in droidSeed:
          if t notin droidTags: droidTags.add t
        droidKnown = true
        droidDirty = true

proc droidFlush() {.nimcall.} =
  if not droidDirty: return
  droidDirty = false
  let s = droidTags.join("\n") & "\n"
  let path = droidPath()
  offOrNow("system: notifyAt's file", proc () {.gcsafe.} =
    try:
      createDir(path.parentDir)
      writeWhole(path, s)
    except IOError, OSError: discard)

proc droidSet(tag: string) =
  droidLoad()
  if tag notin droidTags:
    droidTags.add tag
    droidDirty = true
    if not appRunning(): droidFlush()

proc droidCancel(tag: string): bool =
  ## (false: never set -- nothing to take away, Java not asked)
  droidLoad()
  let i = droidTags.find(tag)
  if i < 0: return not droidKnown
  droidTags.delete(i)
  droidDirty = true
  if not appRunning(): droidFlush()
  true

proc notifyAtTagsKept*(): tuple[known: bool; tags: seq[string]] =
  ## (0.99.17) Android's tags as the Nim side keeps them -- those set and not taken away, ones
  ## that came among them --, and whether that is all of them (false until Java's own came, in an
  ## app updated from 0.99.16). Elsewhere nothing is kept so (the system's own schedule is asked):
  ## empty.
  droidLoad()
  (droidKnown, droidTags)

proc endHook() {.nimcall.} =
  ## (the app ends: what is left written, the schedule's calls done)
  if dirty: writeNow()
  droidFlush()
  discard offFrameWait(5000)

proc load() =
  if loaded: return
  loaded = true
  let text = try: readFile(storePath()) except IOError, OSError: ""
  for line in text.splitLines:
    let f = line.split('\t')
    if f.len < 5: continue
    try: pendingAt.add (f[0], parseBiggestInt(f[1]).int64, parseInt(f[2]), f[3], f[4].replace("\\n", "\n"),
                        f.len > 5 and f[5] == "1")
    except ValueError: discard

# ---- the system's own schedule: shown with the app closed (0.99.11) ---------------------------------

proc jobName(tag: string): string =
  ## (a systemd unit's or a launchd job's name for the tag: the program's, then the tag's, in
  ## plain letters)
  result = "retro-notify-"
  for c in getAppFilename().splitFile.name & "-" & tag:
    if c in {'a'..'z', 'A'..'Z', '0'..'9', '-'}: result.add c
    else: result.add "_" & toHex(ord(c), 2)

proc calendarSpec(at: int64; days: int): string =
  ## (systemd's OnCalendar= of a time on the clock, or of its hour on the days of `days`)
  let t = fromUnix(at).local
  if days == 0: return t.format("yyyy-MM-dd HH:mm:ss")
  var names: seq[string]
  for d in WeekDay:
    if (days and (1 shl ord(d))) != 0: names.add ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][ord(d)]
  names.join(",") & " *-*-* " & t.format("HH:mm:ss")

proc launchdPlist(label, path: string; p: Pending): string =
  ## (macOS: a launchd job of the user's that shows it at its time -- once, then gone; or each
  ## week on its days)
  proc x(s: string): string = s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"))
  let t = fromUnix(p.at).local
  var script = "/usr/bin/osascript -e 'on run argv' -e 'display notification (item 2 of argv) " &
               "with title (item 1 of argv)' -e 'end run' \"$1\" \"$2\""
  if p.days == 0: script.add "; /bin/rm -f \"$4\"; /bin/launchctl remove \"$3\""
  result = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" " &
           "\"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\"><dict>\n" &
           "<key>Label</key><string>" & x(label) & "</string>\n<key>ProgramArguments</key><array>"
  for a in ["/bin/sh", "-c", script, "sh", p.title, p.body, label, path]:
    result.add "<string>" & x(a) & "</string>"
  result.add "</array>\n<key>StartCalendarInterval</key>"
  proc entry(head: string): string =
    "<dict>" & head & "<key>Hour</key><integer>" & $t.hour & "</integer><key>Minute</key><integer>" &
      $t.minute & "</integer></dict>"
  if p.days == 0:
    result.add entry("<key>Month</key><integer>" & $ord(t.month) & "</integer><key>Day</key><integer>" &
                     $t.monthday & "</integer>")
  else:
    result.add "<array>"
    for d in WeekDay:
      if (p.days and (1 shl ord(d))) != 0:
        result.add entry("<key>Weekday</key><integer>" & $((ord(d) + 1) mod 7) & "</integer>")
    result.add "</array>"
  result.add "\n</dict></plist>\n"

when not (defined(android) or defined(ios) or defined(windows)):
  proc run(exe: string; args: openArray[string]): bool =
    try:
      let p = startProcess(exe, args = args, options = {poUsePath, poStdErrToStdOut})
      result = p.waitForExit(5000) == 0
      p.close()
    except OSError, IOError: result = false

  proc agentPath(tag: string): string = getHomeDir() / "Library" / "LaunchAgents" / jobName(tag) & ".plist"

proc systemUnset(tag: string) =
  ## (what the system's schedule had of `tag` taken out)
  when defined(windows): unscheduleToasts(scheduleId(tag)[0 .. 9])
  elif defined(ios): unUnschedule(tag)
  elif defined(android): discard
  elif defined(macosx):
    unUnschedule(tag)
    let path = agentPath(tag)
    if fileExists(path):
      discard run("/bin/launchctl", ["unload", path])
      try: removeFile(path) except OSError: discard
  else:
    if findExe("systemctl").len > 0: discard run("systemctl", ["--user", "stop", jobName(tag) & ".timer"])

proc systemSet(p: Pending; had = true): bool =
  ## (put in the system's schedule -- Windows' toasts, the notification center, launchd, a systemd
  ## timer of the user's --: shown at its time with the app closed; false where it can't be, and
  ## in a test's run: `testMode`. `had`: one of its tag was set before, taken out first -- on
  ## Linux a process of its own, 0.99.16: not for a tag never set)
  if had: systemUnset(p.tag)
  if testMode(): return false
  when defined(windows):
    # (Windows' schedule has no weeks: the next two weeks' times, more set as the app runs)
    var at = p.at
    for k in 0 ..< (if p.days == 0: 1 else: 14):
      if at <= 0: break
      if scheduleToast(fromUnix(at), p.title, p.body, scheduleId(p.tag, k)): result = true
      at = if p.days == 0: 0 else: nextDay(at, p.days)
  elif defined(ios):
    var days: set[WeekDay]
    for d in WeekDay:
      if (p.days and (1 shl ord(d))) != 0: days.incl d
    unSchedule(fromUnix(p.at), p.title, p.body, p.tag, days)
  elif defined(android): false
  elif defined(macosx):
    if unUsable():
      var days: set[WeekDay]
      for d in WeekDay:
        if (p.days and (1 shl ord(d))) != 0: days.incl d
      return unSchedule(fromUnix(p.at), p.title, p.body, p.tag, days)
    let path = agentPath(p.tag)
    try:
      createDir(path.parentDir)
      writeFile(path, launchdPlist(jobName(p.tag), path, p))
    except IOError, OSError: return false
    run("/bin/launchctl", ["load", path])
  else:
    let sr = findExe("systemd-run")
    let ns = findExe("notify-send")
    if sr.len == 0 or ns.len == 0 or getEnv("TERMUX_VERSION").len > 0: return false
    # (a transient timer: gone when the user logs out)
    run(sr, ["--user", "--quiet", "--collect", "--unit=" & jobName(p.tag),
             "--on-calendar=" & calendarSpec(p.at, p.days), "--timer-property=AccuracySec=1s",
             ns, "-a", getAppFilename().splitFile.name, p.title, p.body])

type AppWake* = proc (tag: string) {.nimcall, gcsafe.}
  ## (0.99.63) What is done when the app is woken (`onAppWoken`): `tag` the one `wakeAppAt` was given.

const WakeMark = "\x01wake"           # (an alarm that wakes the app: in the title's place, as RetroAlarm.java has it)
var theWake: AppWake

when compileOption("threads"):
  from std/typedthreads import Thread
  proc wokenThread(tag: string) {.thread.} =
    try: theWake(tag)
    except CatchableError, Defect:
      try: stderr.writeLine "onAppWoken: " & getCurrentExceptionMsg()
      except IOError: discard

proc wokenHere(tag: string) =
  ## (its time came while the program runs: the work on a thread of its own, as where the system wakes it)
  if theWake == nil: return
  when compileOption("threads"):
    let t = cast[ptr Thread[string]](allocShared0(sizeof(Thread[string])))   # (the program's life: it may still run)
    if startThread(t[], wokenThread, tag): return
  theWake(tag)

proc onAppWoken*(work: AppWake) =
  ## (0.99.63, from Ramsa TV) Registers what is done when a time set with `wakeAppAt` comes: on a thread of its own, the
  ## window open or not. Call it at every start, before the window (before `app`): a closed app is started for it with no
  ## window, and its start runs up to there. Files, the network, `notify`, `recordStream`; anything longer than a few
  ## seconds is told to the system with `retroui/workservice` -- `keepRunning`, `holdWork` --, which an alarm on time may
  ## begin with the app away.
  theWake = work

proc due() =
  ## (each frame: the ones whose time came posted, the repeating set for their next day, the app
  ## woken for the next one)
  load()
  let now = getTime().toUnix
  var changed = false
  when schedOff:
    # (0.99.14: what the system's schedule said, off the frame: the app shows those it took not)
    var said: seq[tuple[tag: string; at: int64; ok: bool]]
    withLock setLock: swap(said, setDone)
    for s in said:
      let k = setsAsked.find(s.tag)              # (0.99.23: its set answered: not in flight)
      if k >= 0: setsAsked.delete(k)
      for p in pendingAt.mitems:
        if p.tag == s.tag and p.at == s.at and p.sys != s.ok:
          p.sys = s.ok
          changed = true
  var i = 0
  var soonest = 0'i64
  while i < pendingAt.len:
    # (0.99.60: looked at in its place: a copy of each, its words with it, was made every frame)
    template p: untyped = pendingAt[i]
    if p.at <= now:
      # (one in the system's schedule: the system showed it)
      if p.title == WakeMark: wokenHere(p.tag)
      elif not p.sys: notify(p.title, p.body, tag = "notify-at-" & p.tag)
      changed = true
      let n = if p.days != 0: nextDay(p.at, p.days, now) else: 0
      if n > 0:
        p.at = n
        when defined(windows):
          if p.sys: p.sys = systemSet(p)            # (its next times set)
      else:
        pendingAt.delete(i)
        continue
    if soonest == 0 or p.at < soonest: soonest = p.at
    inc i
  if changed: save()
  if soonest > 0: wakeIn(int(clamp((soonest - now) * 1000, 1000, 60_000)))

proc dueHook() {.nimcall.} = due()

proc hook() =
  load()

proc notifyAt*(at: Time; title, body: string; tag: string; repeatDays: set[WeekDay] = {}): bool {.discardable.} =
  ## A notification of `title` and `body` at `at` -- again each week at that hour on
  ## `repeatDays` (`{dMon .. dFri}`, at its hour on the clock as summer time comes and goes).
  ## `tag` names it: another at the same tag takes its place, `cancelNotifyAt` takes it away.
  ## False when it could not be set.
  ##
  ## 0.99.14: it never waits for the system. Android's alarm and Linux's schedule (systemd-run,
  ## systemctl) are set on the kit's thread for such calls (`retroui/offframe`), in the order
  ## asked; what is kept is written once at the frame's end, however many were set or taken in it.
  ## (0.99.16) On Linux its "system: notifyAt" span -- 36 to 101 ms on Dial's computer -- is two
  ## programs and the user's systemd answering each over D-Bus: `systemctl --user stop` of the
  ## tag's timer before (now only for a tag set before), then `systemd-run --user` making the new
  ## one; off the frame, no frame waits for them.
  ## (On Android true then means asked: the kit's receiver missing from the APK shows in the log.)
  when defined(android):
    droidSet(tag)
    let ms = $(at.toUnix * 1000 + at.nanosecond div 1_000_000)
    let days = $daysMask(repeatDays)
    offOrNow("system: notifyAt", proc () {.gcsafe.} =
      {.cast(gcsafe).}: discard glueCall("org.retro.RetroAlarm", "set", tag, ms, title, body, days))
    result = true
  else:
    hook()
    # (`had`: one of the tag the system's schedule may hold -- 0.99.23: not one it refused, as
    # where systemd-run or notify-send is missing: `systemctl --user stop` of no timer was 5 ms)
    var had = false
    for i in countdown(pendingAt.high, 0):
      if pendingAt[i].tag == tag:
        if pendingAt[i].sys: had = true
        pendingAt.delete(i)
    if tag in setsAsked: had = true
    var p: Pending = (tag, at.toUnix, daysMask(repeatDays), title, body, false)
    if p.at > getTime().toUnix:
      when schedOff:
        if appRunning():
          let q = p
          let h = had
          setsAsked.add tag
          offFrame("system: notifyAt", proc () {.gcsafe.} =
            {.cast(gcsafe).}:
              let ok = systemSet(q, h)
              withLock setLock: setDone.add (q.tag, q.at, ok))
        else: p.sys = systemSet(p, had)
      else: p.sys = systemSet(p, had)
    elif had:
      when schedOff: offOrNow("system: notifyAt", proc () {.gcsafe.} = {.cast(gcsafe).}: systemUnset(tag))
      else: systemUnset(tag)
    pendingAt.add p
    save()
    wakeIn(1)
    result = true

proc cancelNotifyAt*(tag: string) =
  ## The notification set at `tag` taken away -- not to come, and gone from the screen if it
  ## came. 0.99.14: off the frame, as `notifyAt`. 0.99.17: a tag never set (or taken away
  ## already) costs nothing, on Android too -- no call into the system.
  when defined(android):
    if not droidCancel(tag): return
    offOrNow("system: cancelNotifyAt", proc () {.gcsafe.} =
      {.cast(gcsafe).}: discard glueCall("org.retro.RetroAlarm", "cancel", tag))
  else:
    hook()
    # (0.99.15: a tag not set costs nothing -- no write, no call into the system: Dial cancels
    # eight tags before it sets three)
    var found = false
    var held = tag in setsAsked                   # (0.99.23: a set still in flight)
    for i in countdown(pendingAt.high, 0):
      if pendingAt[i].tag == tag:
        if pendingAt[i].sys: held = true
        pendingAt.delete(i)
        found = true
    if not found:
      clearNotification("notify-at-" & tag)   # (one that came: gone from the screen -- handed over)
      return
    save()
    # (0.99.23: the system's schedule asked only when it holds the tag -- one it refused, where
    # systemd-run or notify-send is missing, has no timer to stop: `systemctl --user stop` of
    # none took 5.4 ms on average, Dial 2.15 on Linux)
    if held:
      when schedOff: offOrNow("system: cancelNotifyAt", proc () {.gcsafe.} = {.cast(gcsafe).}: systemUnset(tag))
      else: systemUnset(tag)
    clearNotification("notify-at-" & tag)

proc wakeAppAt*(at: Time; tag: string; repeatDays: set[WeekDay] = {}): bool {.discardable.} =
  ## (0.99.63, from Ramsa TV) The app woken at `at` -- again each week at that hour on `repeatDays` --, closed or with the
  ## phone asleep: `onAppWoken`'s work is done then, with no window and nothing shown. `tag` names it: another at the same
  ## tag takes its place, `cancelWakeApp` takes it away.
  ##
  ## Android: the system's alarm clock, set again when the phone starts -- one whose time passed while it was off comes
  ## then: look at the clock. To the minute, and allowed to begin work that goes on (`keepRunning`), where the user lets
  ## the app set alarms on time (`exactAllowed`, `askExactAllowed`: Android 12 on); else a few minutes late, and such work
  ## ends with Android's patience. Elsewhere it comes while the program runs; one missed comes as it starts.
  when defined(android):
    droidSet(tag)
    let ms = $(at.toUnix * 1000 + at.nanosecond div 1_000_000)
    let days = $daysMask(repeatDays)
    offOrNow("system: wakeAppAt", proc () {.gcsafe.} =
      {.cast(gcsafe).}: discard javaStatic("org.retro.RetroAlarm", "wake", jactivity(), tag, ms, days))
    true
  else:
    hook()
    for i in countdown(pendingAt.high, 0):
      if pendingAt[i].tag == tag: pendingAt.delete(i)
    pendingAt.add (tag, at.toUnix, daysMask(repeatDays), WakeMark, "", false)
    save()
    wakeIn(1)
    true

proc cancelWakeApp*(tag: string) =
  ## (0.99.63) The app not woken for `tag` any more.
  when defined(android):
    if not droidCancel(tag): return
    offOrNow("system: cancelWakeApp", proc () {.gcsafe.} =
      {.cast(gcsafe).}: discard javaStatic("org.retro.RetroAlarm", "unwake", jactivity(), tag))
  else:
    hook()
    for i in countdown(pendingAt.high, 0):
      if pendingAt[i].tag == tag:
        pendingAt.delete(i)
        save()

headlessHooks.add proc (what, arg: string): bool {.nimcall, gcsafe.} =
  if what != "wake": return false
  {.cast(gcsafe).}:
    if theWake != nil: theWake(arg)
  true

proc notifyAtTags*(): seq[string] =
  ## The tags of the notifications set and still to come (not on Android: the system keeps them).
  when not defined(android):
    hook()
    for p in pendingAt: result.add p.tag

proc exactAllowed*(): bool =
  ## Android 12 and on: the app may set alarms on time (its user allowed it, or it is an alarm
  ## clock's); elsewhere always.
  when defined(android): javaStatic("org.retro.RetroAlarm", "exact", jactivity()) == "true"
  else: true

proc askExactAllowed*() =
  ## Android 12 and on: the system's page where its user allows the app to set alarms on time.
  when defined(android): discard glueCall("org.retro.RetroAlarm", "askExact")

when not defined(android):
  # (looked at each frame -- one set in an earlier run, read with the first: its time may have
  # passed while the app was closed)
  beginFrameHooks.add dueHook
  nameFrameHook(dueHook, "notifications due")   # (0.99.36: the frame report names it)
  endFrameHooks.add flushHook          # (0.99.14: the frame's changes written once)
when defined(android):
  endFrameHooks.add droidFlush         # (0.99.17: the tags kept, written once at the frame's end)
stopAppHooks.add endHook               # (... and what is left as the app ends)
