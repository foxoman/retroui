# Lesson 23: Work while the app is closed

**Level:** advanced · **Time:** 30 minutes · **You learn:** a check the system runs every so often, work at the device's start, a Quick Settings tile, a service with its notification, the home screen's widget

Some work cannot wait for the user to open the app: new mail told, a reminder raised, a timer counting down with the screen off. The kit gives the app's start a way to run without a window -- the system starts the program for it -- and the window, when it opens, carries on from there. Each step here is one way: every so often, at the start, from a tile, all the while.

On a phone most of it needs the APK made for it -- `retroapk --background`, `--boot`, `--tile:"Quiet=quiet"`, `--widget` --; on a computer the kit asks the system itself (a timer of systemd's, Task Scheduler, a LaunchAgent).

## Step 1: every so often

```nim
import retroui, retroui/[notify, bgcheck]

proc check() {.nimcall, gcsafe.} =
  ## run by the system every so often, the app closed: no window -- files, the network, notify
  {.cast(gcsafe).}:                           # (the kit's calls touch its own globals: allowed here)
    let due = 3                               # (the app's own: what came since, from its server)
    if due > 0: discard notify("Reminders", $due & " things are due today", tag = "due")

onBackgroundCheck(check)                      # every start, before the window
scheduleBackgroundCheck(30)                   # every 30 minutes (0 stops it); kept across reboots

app "Reminders", 360, 240:
  label "Checked every half hour, even while closed."
```

`onBackgroundCheck(check)` says what the check does; `scheduleBackgroundCheck(30)` has the system run it every half hour -- also after a reboot, and when there is a network on a phone (Android runs it every 15 minutes at the shortest, and may wait longer). Call both at every start, **before `app`**: a process the system starts for a check runs the app's start only that far.

The check has no window: no drawing, no dialogs. Files, the network, `notify`, `setBadge`. It runs on a thread of its own, so it is `gcsafe`; the kit's calls inside it touch the kit's own globals, which `{.cast(gcsafe).}` allows.

## Step 2: at the device's start, and a tile

```nim
import std/os
import retroui, retroui/[notify, bgcheck]

proc atBoot() {.nimcall, gcsafe.} =
  ## once as the device starts (the user logs on, on a computer): no window
  {.cast(gcsafe).}: discard notify("Reminders", "Ready for the day", tag = "boot")

proc pressed(action: string) {.nimcall, gcsafe.} =
  ## a Quick Settings tile's press (Android), the app open or not
  {.cast(gcsafe).}:
    let quiet = fileExists(getTempDir() / "quiet")
    if quiet: removeFile(getTempDir() / "quiet") else: writeFile(getTempDir() / "quiet", "")
    discard tileState(action, not quiet, if quiet: "" else: "No reminders")

onBoot(atBoot)                                # every start, before the window, as onBackgroundCheck
onTile(pressed)
var boot = runsAtBoot()

app "Reminders", 360, 200:
  if canRunAtBoot():
    if checkbox("&Start with the device", boot): runAtBoot(boot)
  else: label "This system starts no apps of its own."
  label "Quiet: the tile in Quick Settings (Android)."
```

![A check box: Start with the device](step2.png)

`onBoot(atBoot)` is what runs once as the device starts -- or the user logs on, on a computer --, with no window. It runs only once the user turned it on: `runAtBoot(true)`, here behind a check box. `canRunAtBoot` says whether this system can (an APK without `--boot` cannot; iOS and the web never).

`onTile(pressed)` is a Quick Settings tile's press -- the app open or not --, and `tileState` what the tile shows: on or off, and its second line.

## Step 3: all the while

```nim
import std/strutils
import retroui, retroui/[notify, service, system]

var running = false
var left = 25 * 60                            # a timer's seconds
var said = -1                                 # the minutes the home screen's widget shows

proc tick() {.nimcall, gcsafe.} =
  ## each second while the service runs: on a thread of its own, the window open or not
  {.cast(gcsafe).}:
    if left > 0: dec left
    updateService("Focus", $(left div 60) & " minutes left")

onServiceTick(1000, tick)

app "Focus", 360, 220:
  label $(left div 60) & ":" & align($(left mod 60), 2, '0'), size = 3.0
  if not running and button("&Start", isDefault = true):
    running = startService("Focus", "25 minutes left", buttons = ["Stop"])
    if not running: label "No service here: the app counts while it is open."
  for a in notificationActions():             # the notification's button, the widget's
    if a.tag == "service" and a.action == "Stop":
      stopService()
      running = false
  if left div 60 != said:                     # the home screen's widget (Android), when it changed
    said = left div 60
    homeWidget("Focus", $said & " minutes left", ["Stop"])
```

A service is work that goes on with the app in the background, its notification saying so (Android). `startService` starts it with its buttons; `onServiceTick(1000, tick)` runs `tick` each second while it runs, the window open or not, and `updateService` changes its words. Its buttons' presses come as `notificationActions()` with the tag "service" -- the widget's with "widget".

`homeWidget` is what the app's widget on the home screen shows. Each call crosses into Java, so call it when what it shows changed, not each frame.

## What you learned

- `onBackgroundCheck` and `scheduleBackgroundCheck`: work every so often, no window.
- `onBoot`, `runAtBoot`: once at the start; `onTile`, `tileState`: a tile in Quick Settings.
- `startService`, `onServiceTick`, `updateService`: work that goes on; `homeWidget` for the home screen.

[examples/tasks](../../examples/tasks) raises its reminders in a background check; [docs/packages.md](../../docs/packages.md) and `retroapk --help` have the APK's switches.

That is the last lesson. [The guide](../../docs/controls.md) has every control; [the examples](../../examples/README.md) are whole apps to read.
