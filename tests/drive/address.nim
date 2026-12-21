## An address typed into Retro Navigator on the emulator, as a person does it (0.99.42): the
## Location box tapped with a finger, the address typed by the system's keys (`adb shell input
## text`), Enter -- then the page's title must come in the window's. The welcome page stayed on a
## tablet: the address typed went after "about:welcome", a page the engine has not.
##
##   address --port 7012 [--url example.com] [--title "Example Domain"]
##
## PASS, FAIL or INFO lines; exit 1 on a FAIL. tests/android/apps.sh runs it for Retro Navigator.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[json, os, osproc, strutils, monotimes, times]
import retroui/driveclient

var port = 7000
var url = "example.com"
var title = "Example Domain"
var i = 1
while i < paramCount():                      # (--name value, as the tour's)
  case paramStr(i)
  of "--port": port = parseInt(paramStr(i + 1))
  of "--url": url = paramStr(i + 1)
  of "--title": title = paramStr(i + 1)
  else: (inc i; continue)
  i += 2

proc adb(args: string) = discard execCmd("adb shell " & args & " < /dev/null > /dev/null 2>&1")

let app = driveConnect(port)
var failed = false
proc say(line: string) =
  echo line
  if line.startsWith("FAIL"): failed = true

let loc = app.ask(%*{"cmd": "find", "name": "Location", "role": "textField"})
if not loc{"ok"}.getBool:
  say "FAIL the Location box: not found (" & loc{"error"}.getStr & ")"
else:
  say "INFO the Location box before: " & loc{"node"}{"value"}.getStr
  discard app.ask(%*{"cmd": "click", "name": "Location", "role": "textField", "finger": true})
  sleep 1500                                  # (the keyboard up)
  adb "input text " & quoteShell(url)
  sleep 1000
  let typed = app.ask(%*{"cmd": "find", "name": "Location", "role": "textField"})
  say "INFO the Location box typed in: " & typed{"node"}{"value"}.getStr
  adb "input keyevent KEYCODE_ENTER"
  let t0 = getMonoTime()
  var now = ""
  while (getMonoTime() - t0).inSeconds < 40:
    now = app.ask(%*{"cmd": "info"}){"title"}.getStr
    if title in now: break
    sleep 1000
  let after = app.ask(%*{"cmd": "find", "name": "Location", "role": "textField"})
  say (if title in now: "PASS" else: "FAIL") & " the address typed and Enter: the page came (\"" &
      now & "\"; the Location box: " & after{"node"}{"value"}.getStr & ")"
app.close()
quit(if failed: 1 else: 0)
