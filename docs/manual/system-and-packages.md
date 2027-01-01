# The system, the device, packages

The computer's processes and hardware, the system's own APIs called from Nim, Retro packages, updates. What the system does for an app (notifications, sharing, permissions) has a page of its own: [The system's features](../system.md).

[The manual](README.md) · before: [Sound, video and the camera](sound-video-camera.md) · next: [Platforms and stores](platforms-and-stores.md)

On this page: [What the computer is doing](#what-the-computer-is-doing) · [The hardware, the desktop, the user's own data](#the-hardware-the-desktop-the-users-own-data) · [The system's features](#the-systems-features) · [The device](#the-device) · [The system's own APIs](#the-systems-own-apis) · [Retro packages](#retro-packages) · [Updates inside the app](#updates-inside-the-app) · [Platform services](#platform-services)

## What the computer is doing

`retroui/sysmon` reads the processor (all of it and each core), the
memory (its kernel's own lines, each swap area, the swappiness, zram, the pressure, and
Android's own view of it), the disks, the network, the battery and every process with its
share of them -- each sample waking the window's frame as it comes -- on a thread of its own, so the window never waits for the
system. What Argus taught about doing that lightly is in it: a read that
fails leaves the last good numbers (`stale`), a process is known by its id
*and* its start (an id is used again: `endProcess` leaves another program
alone), rates come from the real time between two reads, what does not
change (a program's file, its command line, its user) is read once per
process, and the system is read less often while nobody looks
(`setMonitorInterval`). On Android the other apps' processes are read with root, or
with Shizuku (`packages/retro_shizuku`) on a phone that is not rooted -- each with its swap, its
package and its label (`appLabelOf`, `appIconOf`) --, only while asked (`setProcessInterval`;
`canListProcesses`).

```nim
import retroui, retroui/sysmon
startMonitor()                        # read every second, on its thread
app "Monitor", 500, 400:
  let s = latestSample()              # never waits; nil before the first
  if s != nil:
    label "CPU " & $int(s.cpu) & " %, memory " & bytesText(s.memUsed)
    for p in s.processes[0 ..< min(10, s.processes.len)]:
      label p.name & "  " & $p.pid & "  " & formatFloat(p.cpu, ffDecimal, 1) & " %"
```

| Where | What it reads |
|---|---|
| Linux, Termux | /proc and /sys (Termux: Android shows a shell its own processes; the cores' speeds instead of their times); a BSD: what its Linux /proc (linprocfs) shows |
| Windows | one `NtQuerySystemInformation` for every process and the cores; the memory, the disks, the network, the battery |
| macOS | `host_statistics64`, `host_processor_info`, `proc_pidinfo`, the disks' statistics (IOKit), the connections (`proc_pidfdinfo`) |
| Android app | its own process, the memory, the storage, the network, the battery (Android shows an app no other) |

Also: `endProcessTree` (a process and every one it started), `setPriority`,
`startupItems` / `setStartupEnabled` (the programs that start with the
system: freedesktop's autostart entries, Windows' Run keys turned off and
on as Task Manager does, a Mac's launch agents to look at),
`connections` (TCP and UDP, with their programs: Linux, Termux, Windows
and macOS), `appendHistory` / `loadHistory` (a point every few seconds on disk, the
last week).

`liveGraph` (charts) is the graph of a task manager: black, a green grid
that moves with the line. It keeps its picture and moves it left a step
for each new value, drawing only the new part -- a frame costs a copy of
the picture whatever the number of values.

![Retro Task Manager: the processes](../taskman.png)

`examples/taskman.nim` is **Retro Task Manager 1.0.5**: the processes with
their share of the processor, the memory and the disk (search, sort by any
column, End task, End process tree, a priority, Open file location,
Properties; Delete ends the one selected, after asking), the processor (and
each core), the memory, the disks and the network as graphs that move, the
programs that start with the system (turned off and on), the network's
connections with their programs, and the last week's history; the update
speed (twice a second, every second, every 4 seconds, paused); on a phone,
a bottom bar. `nimble taskman` builds and runs it, `nimble taskmanapk`
makes its APK (about 1.8 MB).

| | |
|---|---|
| ![Retro Task Manager: the processor](../taskman-performance.png) | ![Retro Task Manager: the programs that start with the system](../taskman-startup.png) |

## The hardware, the desktop, the user's own data

Three modules with one shape -- `canX()`, `askX()` where the user allows
it, then the call (docs/system.md has what works where):

```nim
import retroui/[hardware, shell, personal]
if canTorch(): setTorch(true)
setVolume(0.5)
addRecentFile(path)
setDockMenu(["New Window"])
if contactsAllowed() == paAsk: askContacts()
for p in photos(20): show(photoPicture(p, 160))
```

`retroui/hardware`: the torch, the screen's brightness, the volume, NFC,
Bluetooth, the sensors, the screen on and locked, saving power.
`retroui/shell`: the kinds of file the app opens, the files it was opened
with, recent files, a menu on its icon in the Dock or the launcher, the
power it runs on. `retroui/personal`: the user's contacts, calendar and
photos.

## The system's features

Notifications, sharing, the place, speech, a tap felt, starting with the
computer, the battery, the device: `retroui/system` asks each system for
its own, with the same calls on Linux, Windows, macOS, Android, iOS and
in a web page. Nothing waits on the system (an answer that comes later is
asked again next frame), and "not here" is an answer, never an error:
the app offers what it can instead. **[docs/system.md](../system.md)**
says what every call does on every system, what the app declares for it
(Android permissions, Info.plist, https) and how to write it so it works
everywhere.

```nim
import retroui, retroui/system
var askPlace = false
app "Shop", 420, 300:
  if button("&Notify"):
    if not notify("Order 1042", "Ready at the counter", tag = "orders"):
      toast("Order 1042 is ready")                       # no system notifications here
  if button("&Share"):
    if not share(text = "Order 1042 is ready", url = "https://example.com/o/1042"):
      putClipboardText("https://example.com/o/1042")     # no share sheet: copied
  if button("&Where am I?"): askPlace = true
  if askPlace:
    let p = location()                                   # psWaiting until the first fix
    if p.state == psOk: label "At " & $p.lat & ", " & $p.lon
  if button("S&peak"): speak("Your order is ready")
  if button("&Tap"): haptic(hSuccess)
  let d = deviceInfo()                                   # name, system, language, battery, dark, online
  label d.name & ", " & d.system
```

| | Linux | Windows | macOS | Android | iOS | Web |
|---|---|---|---|---|---|---|
| `notify`, its buttons, `setBadge` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `share` | ✓ the kit's sheet | ✓ | ✓ | ✓ | ✓ | ✓ |
| `location` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `speak` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `haptic`, `vibrate` | – | – | ✓ | ✓ | ✓ | ✓ |
| `setOpenAtLogin` | ✓ | ✓ | ✓ | – | – | – |
| `requestAttention` | ✓ | ✓ | ✓ | – | – | ✓ |
| `iconProgress` | ✓ | ✓ | ✓ | – | – | ✓ |
| time zones | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| camera, microphone, media keys, secrets, signing in | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

The Gallery's System page tries each one. A notification's buttons may act
with the app left where it is (Android): `notify(..., actions =
["Pause", "Cancel"], inPlace = true)` -- what was pressed comes to
`notificationActions` while it runs.

## The device

What an app reaches past its window, in `retroui/device`: the links it is
opened with, one copy of it running, the screen lock asked before something
private, how the device is held and shaken, picture in picture, drag and drop
with the app beside it, and purchases in the app. Where a system has no such
thing the calls say so (false, `laUnavailable`, an empty `Motion`) and the app
offers another way. `examples/androidapis.nim` has a page for each.

```nim
import retroui, retroui/device

if not singleInstance("shop"): quit 0       # a second copy hands its link to the first, which comes forward
var showSecrets = false
app "Shop", 420, 300:
  let link = takeLink()                     # "shop://order/1042": opened by a link (each once)
  if link.len > 0: openOrder(link)
  if button("Show the &Secrets"): askUnlock("To show your saved cards")
  if unlockAnswer() == laOk: showSecrets = true
  if shaken() and history.canUndo: undoAsked = true
  if button("&Buy Pro"): storeBuy("pro")    # Play Billing or StoreKit
```

| | Linux | Windows | macOS | Android | iOS | Web |
|---|---|---|---|---|---|---|
| `takeLink` (`registerLinks`; `retroapk --links`, `retroios --links`, `RETRO_LINKS`) | ✓ | ✓ | ✓ | ✓ | ✓ | – |
| `singleInstance`, `bringForward` | ✓ | ✓ | ✓ | – | – | – |
| `askUnlock` | ✓ from its package | ✓ | ✓ | ✓ | ✓ | ✓ https |
| `motion`, `shaken`, `glassTilt` | ✓ with the sensor | ✓ with the sensor | – | ✓ | ✓ | ✓ a phone |
| `startSensor`, `sensor` (`retroui/hardware`) | ✓ | ✓ | – | ✓ | ✓ | – |
| `pictureInPicture` (`retroapk --pip`) | ✓ (X11) | ✓ | ✓ | ✓ | ✓ | ✓ but Firefox |
| Drag and drop with other apps | ✓ | ✓ | ✓ | ✓ (`dragToApps`, `droppedFromApps`) | ✓ | files in |
| `storeStart`, `storeBuy`... | – | – | – | ✓ (Play Billing, brought with `--java`) | ✓ (StoreKit) | – |

On a desktop a drag of the kit's with files (`startDrag(..., files = ...)`,
`fileDragSource`) goes on out of the window by itself, and what other apps
drop comes as `droppedFiles` and `fileDropTarget` -- or a `dropZone`, a
place of dashes for them (solid, "Release to drop", while a drag is
over it; clicked, `browse`). A list or a page scrolls by itself as a drag
nears its top or foot; `dropLine` shows where a row or a card will go.

Codes are read by the kit itself: `qrRead(bitmap)` finds and reads QR codes
in a photo, `barcodeRead(bitmap)` EAN-13, UPC-A, EAN-8, Code 128 and Code 39
(`retroui/barcode`), and `scannerView()` (`retroui/scanner`) is a camera view
that reads them as they come in front of it, with a tap felt.

## The system's own APIs

Retro never stands between an app and its system: `retroui/native` reaches
**any** OS API from Nim, with nothing to install and no second language to
write.

```nim
import retroui
echo deviceName(), ", ", osVersion(), ", battery ", batteryLevel(), "%"
if systemDarkMode(): ui.theme = Dark
vibrate(40); keepScreenOn(true)

# Any C library, on any system
let lib = nativeLib("libm.so.6")                    # .so, .dll, .dylib, a framework
let cbrt = nativeProc[proc (x: cdouble): cdouble {.cdecl.}](lib, "cbrt")
echo cbrt(27.0)

when defined(android):                              # any Java API, by reflection
  echo javaStatic("android.os.Build", "MODEL")
  echo javaActivity("getPackageName")
when defined(macosx) or defined(ios):               # any Objective-C API
  let info = objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo")
  echo toNim(objcSend(ObjcId, info, "hostName"))
when defined(windows):                              # Win32 and COM
  echo windowsDocumentsFolder(); taskbarProgress(0.4)
```

| | How |
|---|---|
| any system | `nativeLib`, `nativeProc`: a typed proc of any function in any shared library |
| Android | `javaStatic`, `javaActivity`, `javaCall`, `javaNew`, `javaRelease`, `onUiThread`: any Java API, no JNI or Java to write |
| macOS, iOS | `objcClass`, `sel`, `objcSend`, `nsString`, `toNim`, `autoreleasePool` |
| Windows | typed Win32 helpers and COM (`taskbarProgress`); anything else through `nativeProc` |
| Linux, Termux | `termuxApi` (Termux:API commands), any library through `nativeLib` |
| everywhere | `vibrate`, `deviceName`, `osVersion`, `batteryLevel`, `systemDarkMode`, `systemPrefs`, `beepSystem`, `userName`, `keepScreenOn`, `openSettings` — neutral answers where a system has no such thing; they never raise |

And what has a name needs no binding at all: `import retroui/anyapi` asks any service of a
Linux desktop, any program of Windows made for scripts, the hardware's list, the registry,
anything of a page's browser, and hears what Java and Apple's systems say by themselves. The
answer is JSON, null where there is no such thing.

```nim
import retroui/anyapi
echo busGet("org.freedesktop.UPower", "/org/freedesktop/UPower/devices/DisplayDevice",
            "org.freedesktop.UPower.Device.Percentage")            # Linux
echo wmi("SELECT Name, NumberOfCores FROM Win32_Processor")        # Windows
echo jsGet("navigator.hardwareConcurrency")                        # a web page
javaReceive("android.intent.action.HEADSET_PLUG",                  # Android
            proc (extras: JsonNode) = plugged = extras{"state"}.getInt == 1)
```

[system.md](../system.md) has all of them, by system.

Nim also compiles to C, so `{.importc.}` and C headers work as in any Nim
program; `examples/native.nim` shows each platform.

## Retro packages

A wrapper written once -- ExoPlayer, a maps SDK, a payment library, a control of Nim only --
lives in its own Nimble package, and any app has it with one `import`: `retroapk` puts the
package's Java in the APK, `retroweb` its scripts in the page, `retrokit designer` its controls
in the Widget Box. Nothing to copy, no build file to edit ([docs/packages.md](../packages.md)).

```nim
import retroui, retro_gauges, retro_exoplayer

app "Car", 640, 480:
  dial(72, hi = 180, label = "Speed", unit = "km/h", w = dp(160), h = dp(130))
  discard exoView("https://example.com/film.m3u8", height = dp(240))   # ExoPlayer on Android
```

```nim
# a package's module: its Java, its page's script, beside it
import retroui, retroui/glue
retroGlue(android = "android", web = "web")

let answer = glueCall("org.retro.maps.Glue", "open", "23.58,58.38")  # Java's call(), the script's
onGlue("maps", proc (event, data: string) = echo event, " ", data)   # what they post, any thread
glueView("map-1", rect(x, y, w, h))                                  # their view, there
```

`retrokit package new retro_maps` makes one to start from. `packages/` has three:
**retro_gauges** (`dial`, a dial gauge, Nim only), **retro_exoplayer** (`exoView`: Media3's
ExoPlayer on Android, the kit's player elsewhere; 0.2, `streamView`: a TV's or a film's stream
player, [its README](../../packages/retro_exoplayer/README.md)) and **retro_cef** (Chromium
as a `webView` engine, its pages painted in the app's frame; [its README](../../packages/retro_cef/README.md)).
Beside them **retro_geckoview** (GeckoView as an Android app's web engine) and
**retro_shizuku** (shell commands with the shell's rights through Shizuku, on an Android phone
that is not rooted: `canRunAsShell`, `runAsShell`, `shellNow`; [its README](../../packages/retro_shizuku/README.md)).

## Updates inside the app

`retroui/update`: the app reads the update file you publish, checks its
signature (Ed25519) with the public key built into it, downloads its file
for the system, checks its SHA-256, and installs it -- an AppImage
replaced, a Windows program or installer, a package handed to the
system's installer, a web page's newest build. Nothing comes from anyone
without your key.

```nim
import retroui/update
const updateKey = "01VFThQl2gEEkWYqnvsvw+bbRTD59hQ2SAdg6kBwDjU="   # retrokit update-key printed it
let u = checkForUpdate("https://example.com/notes/update.json", updateKey, "1.2.0")
if u.available:
  let file = downloadUpdate(u)        # raises UpdateError when it is not the signed file
  if installUpdate(file): restartApp()
```

```sh
retrokit update-key                   # once: update-key.secret (yours alone) and the public key
retrokit update-sign update.json      # each release: sizes, SHA-256s and pieces filled in, update.json.sig
```

The update file lists each file's pieces (cut where its bytes say, 64 KB
on average): the app downloads only the pieces its own file does not hold
(HTTP ranges), so a small change is a small download, and checks the whole
file as before. An app shipped outside packages can install itself for the
user alone -- no administrator, so its updates replace it with no question:
`retroui/install` (`installFlags`, `installForUser`; Windows' Start menu and
Settings > Apps, Linux's menu, a Mac's ~/Applications). `retrokit linux`
makes the Linux packages: .deb, .rpm, Arch's PKGBUILD, a .tar.gz with
`install.sh`.

## Platform services

```nim
let dir = dataDir("myapp")         # a folder the app may write to (any platform)
let own = ownDataDir()             # the program's own with no name given (0.99.61; on a computer dataDir("") is all apps')
var s = loadSettings("myapp")       # key = value, saved safely
s.put("theme", 2)
storeAppearance(s)                  # the look the user chose (restoreAppearance)
saveSettings("myapp", s)
openUrl("https://nim-lang.org")     # browser, mail, maps...
openLink(ev.link)                   # a link from a page or a message: only if it is safe
let tmp = privateTempDir("myapp")   # a temporary folder of this user's alone (0700)
openFile(path); shareFile(path)     # the system's app for it; Android's share sheet
for (name, path) in places(): ...   # Home, Documents, Downloads, SD cards, drives
if not storageAccess(): requestStorageAccess()   # Android "All files access"
if isMobile(): ...                  # platformName(): "android", "ios", "windows"...
```

A link that came from somewhere else -- a page, a message, a document -- is
opened with `openLink`, not `openUrl`: only `http`, `https`, `mailto`,
`tel`, `sms`, `geo` and `maps` (`linkIsSafe`), and the schemes the app
registered for itself (`registerLinks` puts them in `trustedSchemes`); a
`javascript:`, a `file:`, a share (`\\server`) or a scheme of another
program's (`ms-msdt:`...) is refused, so a message cannot start one by a
click. The kit's own views (`htmlView`, `markdownView`) open their links so.
A zip's entry whose path leads out of the folder it is unpacked into --
by `..`, or through a link already there (`staysInside`) -- is left out;
`privateTempDir` makes the kit's own temporary folders (thumbnails, prints,
updates, a page's picture) a folder of the user's alone, never one another
user made first.

The clipboard works everywhere (`getClipboardText`, `putClipboardText`,
`Ctrl+C`/`Ctrl+V`, `Cmd` on iPad keyboards). `closeRequested()` /
`cancelClose()` catch the window's close button, Alt+F4 and, on Android,
the Back button.

`getClipboardHtml()` and `putClipboardHtml(html, text)` (0.99.62) are the same words with their
looks, for a word processor or a page to take: X11, Wayland, Windows, macOS, iOS and Android
(elsewhere the text alone). `setWindowSize(w, h)` sizes the window of a computer's app, in logical
pixels; false where the size is the system's to give.
