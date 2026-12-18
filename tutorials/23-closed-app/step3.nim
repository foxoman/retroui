#> build-only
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
