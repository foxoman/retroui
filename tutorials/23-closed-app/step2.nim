#> shot("23-closed-app--step2")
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
