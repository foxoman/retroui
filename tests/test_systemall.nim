## retroui/systemall (0.99.47): all of the system in one import, what a system has, what the user
## allows, the count and the progress on the app's icon.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
when not defined(windows): putEnv("RETRO_NOTIFY", "off")
import retroui, retroui/systemall

block names:
  # every part of it by one import, no name said twice
  doAssert compiles(notify("a", "b")) and compiles(share(text = "x")) and compiles(setBadge(1))
  doAssert compiles(haptic()) and compiles(location()) and compiles(singleInstance("x"))
  doAssert compiles(globalHotkey("Ctrl+Alt+K")) and declared(trayIcon)
  doAssert compiles(contacts()) and compiles(startService("a", "b")) and compiles(batteryLevel())
echo "systemall: one import ok"

block has:
  for f in SystemFeature:
    if f notin systemFeatures: doAssert not systemHas(f), $f
  when defined(linux) and not defined(android):
    doAssert sfTray in systemFeatures and sfShare notin systemFeatures
    doAssert systemHas(sfOneCopy) and systemHas(sfOpenAtLogin) and not systemHas(sfHaptic)
echo "systemall: what the system has ok"

block allowed:
  when defined(linux) and not defined(android):
    # (a desktop program asks nobody for the camera)
    doAssert systemAllowed(spCamera) == paYes and systemAllowed(spMicrophone) == paYes
    askSystem(spCamera)
    doAssert systemAllowed(spCamera) == paYes
    doAssert systemAllowed(spNotifications) in {paYes, paNone}
echo "systemall: what the user allows ok"

block icon:
  # (no dock here to look at: the calls answer, and only a change of a hundredth is said)
  let a = iconProgress(0.421)
  doAssert iconProgress(0.4214) == a
  discard iconProgress(-1)
  setBadge(3)
  setBadge(0)
echo "systemall: the icon's count and progress ok"
