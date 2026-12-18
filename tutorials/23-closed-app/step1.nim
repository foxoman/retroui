#> build-only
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
