## A launcher's calls checked in Android's emulator (0.99.40, Kaff's list; `retroapk --home`), each
## phase answered by the script (tests/android/launchercheck.sh) as a person and Android would:
##
##   apps        the apps with an icon, in one call (`installedApps`); themed icons, shortcuts said
##   install     an app installed meanwhile: `packagesChanged` true once
##   home        made the home app, Home pressed while it is in front: `homePressed`, `newIntent`
##   shade       the notification panel pulled down (`openNotifications`): the script looks
##   notified    a notification posted by the shell: its package in `notifiedPackages`
##   work        a work profile made, an app in it: listed, `work` set (SKIP where none can be made)
##
## Its lines -- PASS, FAIL, INFO, SKIP -- go to results.txt in its data folder; phase.txt says what
## it waits for, the script answers with ack-PHASE there.
##
##   retroapk tests/android/launchercheck.nim --home --debuggable --abi:x86_64 -o:build/launchercheck.apk
##   sh tests/android/launchercheck.sh build/launchercheck.apk live/launcher
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui
import retroui/[system, sysmon, mediasession]

type Phase = enum
  phApps = "apps", phInstall = "install", phHome = "home", phHomeIntent = "homeintent",
  phShade = "shade",
  phNotified = "notified", phWork = "work", phDone = "done"

var
  outDir = dataDir("launchercheck")
  lines: seq[string]
  phase = phApps
  phaseAt = 0
  gotChanged, gotHome, gotIntent = false
  keyHome = false
createDir(outDir)

proc say(line: string) =
  echo line
  lines.add line
  try: writeFile(outDir / "results.txt", lines.join("\n") & "\n")
  except IOError: discard

proc enter(p: Phase) =
  phase = p
  phaseAt = ui.now
  try: writeFile(outDir / "phase.txt", $p)
  except IOError: discard
  ui.redraw = true

proc acked(p: Phase): bool = fileExists(outDir / ("ack-" & $p))

enter phApps
app "Launchercheck", 400, 600:
  let since = ui.now - phaseAt
  # (asked every frame, as a launcher asks them: true for the frame that sees it)
  if packagesChanged(): gotChanged = true
  if homePressed(): gotHome = true
  if newIntent(): gotIntent = true
  label "Phase: " & $phase
  case phase
  of phApps:
    if since > 1500:
      let apps = installedApps()
      var settings = false
      var work = 0
      for a in apps:
        if a.package == "com.android.settings": settings = true
        if a.work: inc work
      say (if apps.len >= 3 and settings: "PASS" else: "FAIL") & " installedApps: " & $apps.len &
          " apps with an icon in one call, Settings among them: " & $settings
      var themed: seq[string]
      for a in apps:
        if themed.len >= 3: break
        let b = themedIcon(a.package, 48)
        if b != nil and b.w == 48: themed.add a.package
      say "INFO themedIcon: " & (if themed.len > 0: "monochrome layers of " & themed.join(", ")
                                 else: "none (before Android 13, or no app here has one)")
      var shortcuts = 0
      for a in apps: shortcuts += appShortcuts(a).len
      say "INFO appShortcuts: " & $shortcuts & " in all (only the home app the user chose reads them)"
      gotChanged = false
      enter phInstall
  of phInstall:
    if acked(phInstall):
      if gotChanged or since > 30_000:
        say (if gotChanged: "PASS" else: "FAIL") & " packagesChanged: an app installed while it ran"
        gotHome = false
        gotIntent = false
        enter phHome
    else: phaseAt = ui.now
  of phHome:
    # (0.99.42: the Home key first -- the emulator's own way home, said --, then Home's intent
    # itself, what the kit's code answers: Android 15's emulator's key brought nothing, the app in
    # front and no intent came)
    if acked(phHome):
      if gotHome or since > 8_000:
        keyHome = gotHome
        gotHome = false
        gotIntent = false
        enter phHomeIntent
    else:
      # (0.99.41: the intent that started it again before the ack not counted -- only Home's)
      phaseAt = ui.now
      gotHome = false
      gotIntent = false
  of phHomeIntent:
    if acked(phHomeIntent):
      if gotHome or since > 15_000:
        say (if gotHome: "PASS" else: "FAIL") & " homePressed: Home's intent with the launcher in front"
        say (if gotIntent: "PASS" else: "FAIL") & " newIntent: the intent Home brought"
        say "INFO the Home key (input keyevent) told it: " & (if keyHome: "yes" else: "no")
        say (if openNotifications(): "INFO" else: "FAIL") & " openNotifications asked (the script looks)"
        enter phShade
    else:
      phaseAt = ui.now
      gotHome = false
      gotIntent = false
  of phShade:
    if acked(phShade): enter phNotified
  of phNotified:
    if acked(phNotified):
      let n = notifiedPackages()
      if "com.android.shell" in n or since > 20_000:
        say (if "com.android.shell" in n: "PASS" else: "FAIL") &
            " notifiedPackages: the shell's notification (" & n.join(", ") & ")"
        enter phWork
    else: phaseAt = ui.now
  of phWork:
    if acked(phWork):
      let skip = fileExists(outDir / "nowork")
      var work = 0
      if not skip and (since mod 2000) < 40:
        for a in installedApps():
          if a.work: inc work
      if skip:
        say "SKIP the work profile: none could be made on this emulator"
        enter phDone
      elif work > 0 or since > 40_000:
        say (if work > 0: "PASS" else: "FAIL") & " installedApps: the work profile's apps too (" & $work & ")"
        enter phDone
    else: phaseAt = ui.now
  of phDone:
    discard
  wakeIn(200)
