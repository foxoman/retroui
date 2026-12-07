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
## question then. Elsewhere it comes while the app runs (a notification of the system's, as
## `notify`), kept in the app's own folder: one whose time passed while the app was closed comes
## when it starts.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[times, strutils, os]
import core, notify, glue
import uirelays/services

retroGlue(android = "android/alarm")

type Pending = tuple[tag: string; at: int64; days: int; title, body: string]

var
  pendingAt: seq[Pending]
  loaded = false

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

proc save() =
  var s = ""
  for p in pendingAt:
    s.add p.tag.replace("\t", " ") & "\t" & $p.at & "\t" & $p.days & "\t" &
          p.title.replace("\t", " ").replace("\n", " ") & "\t" &
          p.body.replace("\t", " ").replace("\n", "\\n") & "\n"
  try:
    createDir(storePath().parentDir)
    writeFile(storePath(), s)
  except IOError, OSError: discard

proc load() =
  if loaded: return
  loaded = true
  let text = try: readFile(storePath()) except IOError, OSError: ""
  for line in text.splitLines:
    let f = line.split('\t')
    if f.len < 5: continue
    try: pendingAt.add (f[0], parseBiggestInt(f[1]).int64, parseInt(f[2]), f[3], f[4].replace("\\n", "\n"))
    except ValueError: discard

proc due() =
  ## (each frame: the ones whose time came posted, the repeating set for their next day, the app
  ## woken for the next one)
  load()
  let now = getTime().toUnix
  var changed = false
  var i = 0
  var soonest = 0'i64
  while i < pendingAt.len:
    var p = pendingAt[i]
    if p.at <= now:
      notify(p.title, p.body, tag = "notify-at-" & p.tag)
      changed = true
      let n = if p.days != 0: nextDay(p.at, p.days, now) else: 0
      if n > 0:
        p.at = n
        pendingAt[i] = p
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
  ## False when it could not be set (Android: the kit's receiver not in the APK).
  when defined(android):
    result = glueCall("org.retro.RetroAlarm", "set", tag, $(at.toUnix * 1000 + at.nanosecond div 1_000_000),
                      title, body, $daysMask(repeatDays)) == "1"
  else:
    hook()
    for i in countdown(pendingAt.high, 0):
      if pendingAt[i].tag == tag: pendingAt.delete(i)
    pendingAt.add (tag, at.toUnix, daysMask(repeatDays), title, body)
    save()
    wakeIn(1)
    result = true

proc cancelNotifyAt*(tag: string) =
  ## The notification set at `tag` taken away -- not to come, and gone from the screen if it
  ## came.
  when defined(android):
    discard glueCall("org.retro.RetroAlarm", "cancel", tag)
  else:
    hook()
    for i in countdown(pendingAt.high, 0):
      if pendingAt[i].tag == tag: pendingAt.delete(i)
    save()
    clearNotification("notify-at-" & tag)

proc notifyAtTags*(): seq[string] =
  ## The tags of the notifications set and still to come (not on Android: the system keeps them).
  when not defined(android):
    hook()
    for p in pendingAt: result.add p.tag

proc exactAllowed*(): bool =
  ## Android 12 and on: the app may set alarms on time (its user allowed it, or it is an alarm
  ## clock's); elsewhere always.
  when defined(android): glueCall("org.retro.RetroAlarm", "exact") == "1"
  else: true

proc askExactAllowed*() =
  ## Android 12 and on: the system's page where its user allows the app to set alarms on time.
  when defined(android): discard glueCall("org.retro.RetroAlarm", "askExact")

when not defined(android):
  # (looked at each frame -- one set in an earlier run, read with the first: its time may have
  # passed while the app was closed)
  beginFrameHooks.add dueHook
