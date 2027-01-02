# The system's features: one API for every system

Notifications, sharing, the place, speech, the camera, the media keys,
secrets, signing in, updates, files... An app made with Retro Nim UI asks
for them with the same calls on Linux, Windows, macOS, Android, iOS and in
a web page; each system answers with its own feature. This page says what
each call does on each system, what the app has to declare for it, and how
to write it so the app works everywhere -- including where a system has no
such feature.

```nim
import retroui, retroui/systemall   # all of it, in one import (0.99.47)
```

`retroui/systemall` is the one to remember: notifications now and at a
time, the count and the progress on the app's icon, sharing, what the user
allows, links and files that open the app, one copy running, starting with
the computer, work in the background, the tray, shortcuts of the whole
desktop, the place, speech, sensors, secrets, the user's contacts,
calendar and photos. What is never called is not in the program, so
importing all of it costs nothing.

Its parts can be imported alone too: `retroui/system` (the small ones:
notifications, sharing, the place, speech, the device), `retroui/allow`,
`retroui/device`, `retroui/personal`, `retroui/tray`... The big ones stay
modules of their own: `retroui/capture` (the camera, the microphone),
`retroui/mediasession`, `retroui/oauth`, `retroui/update`, `retroui/http`.

## Two questions: is it here, and may I

```nim
if systemHas(sfShare) and button("&Share"):        # is it here?
  share(text = "Order 1042 is ready")

case systemAllowed(spCamera)                       # may I?
of paYes: cameraView("scan")
of paAsk:
  if button("&Use the camera"): askSystem(spCamera)   # the system's own question, once
of paNo:
  label "The camera is off for this app."
  if button("&Settings"): openSettings("app")         # only there can it be changed
of paNone: label "No camera here."
```

- **`systemHas(sfTray)`**: the system the app runs on has this. Show a
  button only where it does something. `systemFeatures` is the whole set
  for the system the program is built for.
- **`systemAllowed(spContacts)`**: what the user said -- `paYes`, `paAsk`
  (not asked yet), `paNo`, `paNone` (no such thing here). Quick: call it
  every frame. While the system's question is up it says `paAsk`.
- **`askSystem(spContacts)`**: the system's own question, shown once. The
  answer is in `systemAllowed` a few frames later.

The parts: `spNotifications`, `spCamera`, `spMicrophone`, `spPlace`,
`spContacts`, `spCalendar`, `spPhotos`. `retroapk` adds the permission of
the parts your code names, and of no other.

## Three rules that make it work everywhere

1. **No call waits on the system.** Something that takes the system time
   (the place, a permission, a picked file) answers "waiting" now and is
   asked again in a later frame: call it every frame while you need it.
   The kit draws a frame by itself when the answer comes.
2. **"Not here" is an answer, not an error.** Where a system has no such
   feature the call answers `false` (or `psNone`, -1, ""), and the app
   offers what it can instead: a Copy button where there is no share
   sheet, a label where there is no notification.
3. **Ask from a click.** Phones and browsers ask the user before the
   first notification, the place, the camera, the microphone, a pop-up
   window: ask when the user did something that needs it (a button), not
   at start-up.

```nim
var askPlace = false
app "Shop", 420, 300:
  if button("&Notify"):
    if not notify("Order 1042", "Ready at the counter", tag = "orders"):
      toast("Order 1042 is ready")              # no system notifications here
  if button("&Share"):
    if not share(text = "Order 1042 is ready", url = "https://example.com/o/1042"):
      putClipboardText("https://example.com/o/1042")
      toast("Link copied")
  if button("&Where am I?"): askPlace = true
  if askPlace:
    let p = location()
    case p.state
    of psOk: label "At " & $p.lat & ", " & $p.lon & " (" & $int(p.accuracy) & " m)"
    of psWaiting: label "Looking..."
    of psDenied: label "The place was not allowed."
    of psNone: label "No place on this device."
```

---

## What each system does

✓ works, – nothing there (the call answers false or none); *in italics*:
what it needs (see "What the app declares").

| Call | Linux, BSD | Windows | macOS | Android app | iOS | Web page |
|---|---|---|---|---|---|---|
| `notify`, `clearNotification` | ✓ D-Bus (GNOME, KDE, dunst...) | ✓ a toast | ✓ Notification Center | ✓ *permission* | ✓ *asks* | ✓ *asks* |
| `homeWidget` | – | – | – | ✓ *`--widget`* | – | – |
| `installApk` | – | – | – | ✓ *permission* | – | – |
| `setBadge` | ✓ the dock (KDE, Dash to Dock, Plank) | ✓ *0.99.47: a red count on the taskbar button* | ✓ the Dock | ✓ launchers | ✓ the icon | ✓ installed app |
| `iconProgress` *(0.99.47)* | ✓ the dock (KDE, Dash to Dock, Plank) | ✓ the taskbar button | ✓ the Dock ("42%") | – *`notify`'s `progress`* | – | ✓ *0.99.59: a ring on the tab's icon* |
| `systemHas`, `systemAllowed`, `askSystem` *(0.99.47)* | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `share` (text, link, files) | ✓ *0.99.59: the kit's own sheet* | ✓ share sheet *(10, 11)*, else the kit's own | ✓ share menu | ✓ share sheet *(0.99.59: several files, the words beside them)* | ✓ share sheet | ✓ Web Share; *0.99.59: the kit's own sheet in Firefox* |
| `haptic` | – | – | ✓ trackpads | ✓ | ✓ | ✓ phones |
| `vibrate` | – | – | – | ✓ *permission* | ✓ | ✓ phones |
| `location` | ✓ GeoClue *(Termux: ✓)* | ✓ the location service | ✓ *Info.plist* | ✓ *permission* | ✓ *Info.plist* | ✓ *https, asks* |
| `speak`, `stopSpeaking`, `speaking` | ✓ spd-say / espeak-ng | ✓ the system's voices | ✓ | ✓ | ✓ | ✓ |
| `setOpenAtLogin`, `openAtLogin` | ✓ autostart entry | ✓ Run key | ✓ launch agent | – | – | – |
| `requestAttention` | ✓ X11 urgency | ✓ the taskbar flashes | ✓ the Dock bounces | – | – | ✓ the tab's title |
| `online` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `metered` | ✓ NetworkManager | ✓ *Windows 10 2004* | ✓ *0.99.11: a hotspot, Low Data Mode* | ✓ | ✓ *0.99.11* | ✓ *Data Saver, a phone's data* |
| `systemWoke` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `systemPrefs` (less movement, contrast, text size) | ✓ GNOME, KDE, Xfce, MATE *(text size)* | ✓ | ✓ | ✓ | ✓ | ✓ *(no text size)* |
| `systemLanguage` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `battery`, `batteryLevel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ *(Chrome)* |
| `systemDarkMode` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `keepScreenOn` | ✓ systemd-inhibit | ✓ | ✓ caffeinate | ✓ | ✓ | ✓ Wake Lock |
| `revealFile`, `openFile` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ *a download* |
| `deviceInfo`, `deviceName`, `osVersion` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ the browser |
| `beepSystem` | ✓ X11 bell | ✓ | ✓ | ✓ | ✓ | ✓ a tone |
| `openSettings` | ✓ | ✓ | ✓ | ✓ | ✓ | – |
| camera, microphone (`retroui/capture`) | ✓ V4L2, PulseAudio | ✓ Media Foundation | ✓ AVFoundation | ✓ *permission* | ✓ *Info.plist* | ✓ *https, asks* |
| the camera's zoom, flash, focus, exposure; full-size photos (`cameraCaps`) | ✓ *0.99.59: a webcam's zoom, exposure, lamp* | ✓ *0.99.59: a webcam's zoom, exposure* | ✓ *0.99.11: the torch, focus* | ✓ Camera2 | ✓ *0.99.11: no photo's size* | ✓ *0.99.59: Chrome, Edge* |
| media keys (`retroui/mediasession`) | ✓ MPRIS | ✓ SMTC | ✓ Now Playing | ✓ MediaSession | ✓ | ✓ Media Session |
| a sound playing on in the background (`audioView`) | ✓ | ✓ | ✓ | ✓ *a foreground service* | ✓ *UIBackgroundModes* | ✓ while the tab is open |
| an icon in the tray (`retroui/tray`) | ✓ StatusNotifierItem *(KDE, XFCE, Cinnamon; GNOME with AppIndicator)* | ✓ the notification area | ✓ the menu bar | – | – | – |
| secrets (`retroui/secrets`) | ✓ keyring / sealed file | ✓ DPAPI | ✓ keychain | ✓ sealed file | ✓ | ✓ WebCrypto |
| signing in (`retroui/oauth`) | ✓ the browser | ✓ | ✓ | ✓ | ✓ | ✓ *a pop-up* |
| updates (`retroui/update`) | ✓ AppImage, packages | ✓ | ✓ *.dmg, .pkg* | ✓ *the installer* | – | ✓ the service worker |
| background checks (`retroui/bgcheck`) | ✓ *0.99.11: a systemd timer* | ✓ *0.99.11: Task Scheduler* | ✓ *0.99.11: launchd* | ✓ *`--background`* | ✓ *0.99.11: BGTaskScheduler* | – |
| open / save files | ✓ the kit's dialog | ✓ | ✓ | ✓ | ✓ | ✓ the browser's chooser, downloads |
| printing (`printPdf`) | ✓ CUPS | ✓ the PDF reader | ✓ CUPS | ✓ the print dialog | ✓ *0.99.11: the print sheet* | ✓ the browser's print |
| chat (`retroui/xmpp`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ *threads build*, WebSocket |
| a command as the administrator (`retroui/admin`) | ✓ polkit's pkexec | ✓ UAC | ✓ the password dialog | – | – | – |
| pictures on the clipboard (`copyPicture`, `pastePicture`) | ✓ X11, Wayland, GTK 4 | ✓ DIB and PNG | ✓ PNG, TIFF | ✓ *0.99.11: PNG* | ✓ *0.99.11: PNG* | ✓ copy; *0.99.11:* paste *(a picture pasted into the page)* |
| shortcuts of the whole desktop (`globalHotkey`) | ✓ X11; Wayland *0.99.11: the shortcuts portal* | ✓ | ✓ | – | – | – |
| notifications at a time with the app closed (`notifyAt`) | ✓ *0.99.11: a systemd timer, notify-send* | ✓ *0.99.11: toasts' schedule* | ✓ *0.99.11: the notification center, or launchd* | ✓ the alarm clock | ✓ *0.99.11* | – *while the page is open* |
| the app woken at a time with its window closed (`wakeAppAt`, 0.99.63) | – *while it runs; a missed one at its next start* | – *the same* | – *the same* | ✓ the alarm clock | – *the same* | – *while the page is open* |
| live video from a socket, H.264 and H.265 (`openLiveVideo`, 0.99.63) | ✓ GStreamer | ✓ Media Foundation | ✓ VideoToolbox | ✓ MediaCodec | ✓ VideoToolbox | ✓ WebCodecs |
| notifications' buttons (`notify(actions)`) | ✓ | ✓ *0.99.11: toasts; 0.99.12: with the app closed too, started for them* | ✓ *0.99.11: an app in a bundle; 0.99.12: a bare program through a helper bundle* | ✓ | ✓ *0.99.11* | ✓ *0.99.59: through the page's service worker, the page opened for one when it was closed; Chrome, Edge* |
| other apps' media sessions (`mediaSessions`) | ✓ MPRIS | ✓ *0.99.11* | – | ✓ *Notification access* | – | – |
| time zones (`retroui/timezones`) | ✓ zoneinfo | ✓ *0.99.11: ICU* | ✓ zoneinfo | ✓ | ✓ zoneinfo | ✓ *0.99.59: the browser's own* |
| a video drawn as the kit's picture (`drawVideoTexture`) | ✓ *0.99.11: GStreamer; 0.99.22: VA-API's dma-bufs through EGL, `setDmabufVideo`* | ✓ *0.99.11: Media Foundation* | ✓ *0.99.11: AVFoundation* | ✓ *the GPU's texture; 0.99.12: Vulkan's, `setVulkanVideo`* | ✓ *0.99.11* | ✓ *0.99.11* |
| a folder watched (`watchFolder`) | ✓ | ✓ | ✓ | ✓ the app's files | ✓ the app's files | – |
| installed for the user alone (`retroui/install`) | ✓ ~/.local | ✓ %LOCALAPPDATA%, Start menu, Settings | ✓ ~/Applications | – | – | – |
| a Retro package's own code (`retroui/glue`: `glueCall`, `onGlue`, `glueView`; docs/packages.md) | its C (`retro_glue_post`) | its C | its C, Objective-C | ✓ its Java, its views over the window | its C, Objective-C | ✓ its scripts, its elements over the canvas |

### What the app declares

**Android** (`retroapk` / `retrokit apk`; `retrokit run --android app.nim`
builds it, installs it on the phone adb sees, starts it and follows its log,
`--watch` again on every save): the permissions of what the
app's code uses are added by `retroapk` itself -- it reads the compiled
code and says which it added; the hardware they imply is listed as not
required, so the app installs on a device without a camera or GPS.
`--no-auto-permissions` leaves them out (then add them yourself):

| For | Added by itself | Else |
|---|---|---|
| notifications (Android 13+) | ✓ (`notify`) | `--permission:POST_NOTIFICATIONS` |
| `vibrate`, `haptic` | ✓ | `--permission:VIBRATE` |
| `location` | ✓ | `--permission:ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION` |
| camera, microphone | ✓ (`cameraView`, `recordSound`...) | `--permission:CAMERA`, `--permission:RECORD_AUDIO` |
| the network | ✓ (`httpRequest`, downloads, chat, `webView`) | `--permission:INTERNET` |
| background checks | | `--background` |
| plain `http://` addresses (Android 9+ refuses them; the kit asks for https instead) | | `--cleartext` (a browser, a podcast player) |
| in the other apps' share sheets (`sharedIn`) | | `--share-target:text/plain,image/*` |
| in a file manager's "Open with" (`sharedIn`, `adoptSystemFile`) | | `--opens:image/*,application/pdf` |
| a widget on the home screen (`homeWidget`) | | `--widget` |
| the app is a keyboard (`retroui/ime`) | | `--ime:en_US,ar` |
| downloads, a recording, any work that goes on with the app away (`keepRunning`, `holdWork`) | ✓ (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`, `WAKE_LOCK`, the work's service) | -- |
| a notification or the app itself at a time (`notifyAt`, `wakeAppAt`) | ✓ (`SCHEDULE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`, `POST_NOTIFICATIONS`, `WAKE_LOCK`, the alarm's receiver) | -- |
| a sound playing on in the background (`audioView`, `audioPlayer`) | ✓ (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, the playback service) | `--permission:FOREGROUND_SERVICE --permission:FOREGROUND_SERVICE_MEDIA_PLAYBACK` |
| the equalizer (`setPlayerEqualizer`) | ✓ (`MODIFY_AUDIO_SETTINGS`) | `--permission:MODIFY_AUDIO_SETTINGS` |
| the music on the phone (`askMusicAccess`) | ✓ (`READ_MEDIA_AUDIO`; `READ_EXTERNAL_STORAGE` up to Android 12) | `--permission:READ_MEDIA_AUDIO` |
| the user's contacts (`contacts`, `askContacts`) | ✓ (`READ_CONTACTS`) | `--permission:READ_CONTACTS` |
| the user's calendar (`calendarEvents`, `askCalendar`) | ✓ (`READ_CALENDAR`, `WRITE_CALENDAR`) | `--permission:READ_CALENDAR` |
| the user's photos (`photos`, `askPhotos`) | ✓ (`READ_MEDIA_IMAGES`; `READ_EXTERNAL_STORAGE` up to Android 12) | `--permission:READ_MEDIA_IMAGES` |
| whether Bluetooth is on (`bluetoothState`) | ✓ (`BLUETOOTH`, up to Android 11) | `--permission:BLUETOOTH` |
| Java of the app's own (a service, a receiver) | | `--java:DIR` (its classes.dex, its manifest.txt) |
| installing an update's APK, or another app's (`installApk`) | | `--permission:REQUEST_INSTALL_PACKAGES` |
| links that open the app (`takeLink`) | | `--links:myapp,https://example.com/app` |
| picture in picture (`pictureInPicture`) | | `--pip` |
| purchases (`storeStart`...) | | `--java:DIR` with Google's Play Billing library and `uses-permission android:name=com.android.vending.BILLING` |

The window asks the user the first time a feature is used (never a
background check); a "no" makes the call answer false or `psDenied`, and
the app goes on.

**iOS and macOS**: the app's Info.plist says why it asks (`retroios`, `retrokit mac` and
`tools/macapp.sh` write them in the kit's words; in yours, which the App Store's reviewers want:
`--usage:"camera=Reads the code on your ticket; place=Shows the gate nearest you"`): `NSLocationWhenInUseUsageDescription`,
`NSCameraUsageDescription`, `NSMicrophoneUsageDescription`,
`NSFaceIDUsageDescription` (`askUnlock`), `NSMotionUsageDescription` (`motion`, the steps),
`NSContactsUsageDescription`, `NSCalendarsUsageDescription` (and its full-access twin),
`NSPhotoLibraryUsageDescription` (`retroui/personal`), `NSBluetoothAlwaysUsageDescription`
(`bluetoothState`, read once the user allowed the app Bluetooth), the
schemes of the links that open the app (`retroios --links:myapp`, `RETRO_LINKS=myapp` for
`tools/macapp.sh`); and
`UIBackgroundModes` audio when the app plays sounds with `audioView` (or `audioPlayer`)
(`retroios` sees it in the compiled code), so they play on in the
background. `retroios --cleartext` lets the app use plain `http://`
addresses (App Transport Security's `NSAllowsArbitraryLoads`).

**Web** (`retrokit web`): the page served over https (or from
localhost); the browser asks the user the first time. Chat, and an
app's own threads: `retrokit web --threads` (see [Web pages](#web-pages)).

---

## Notifications and the badge

```nim
import retroui, retroui/notify      # (also through retroui/system)

discard notifyAvailable()           # at start: the system asked once, ahead
if not notify("New mail", "Khalid: the drill plan", tag = "inbox"):
  toast("Khalid: the drill plan", title = "New mail")
clearNotification("inbox")          # taken away (read)
setBadge(unread)                    # the count on the app's icon
```

`tag` replaces the notification shown before with the same tag. With
`retroui/bgcheck` an Android app notifies while it is closed.

Buttons on it (at most three; Android, and Linux and the BSDs while the app
runs -- 0.99.8, the app's own D-Bus connection, its wait woken for a press;
elsewhere the notification without them):

```nim
discard notify("New mail", "3 new messages", tag = "inbox", actions = ["Mark as read"])
for (tag, action) in notificationActions():   # each frame, the first ones too
  if tag == "inbox" and action == "Mark as read": unread = 0
```

A press opens the app (or brings it up) and takes the notification away.
With `inPlace = true` (0.99.4, Android) a press leaves the app where it is
-- a download's Pause and Cancel, in the background --: it comes to
`notificationActions` while the app runs (woken for it), and the
notification stays, for the app to change or take away:

```nim
notify("Downloading", film.name, tag = "dl", progress = done, ongoing = true, silent = true,
       actions = ["Pause", "Cancel"], inPlace = true)
for (tag, action) in notificationActions():
  if tag == "dl" and action == "Cancel": dl.remove(id)
```

## A notification at a time (0.99.9)

```nim
import std/times, retroui, retroui/notifyat

notifyAt((now() + 25.minutes).toTime, "Tea", "It has steeped.", tag = "tea")
notifyAt(dateTime(2026, mDec, 8, 6, 30, 0, zone = local()).toTime, "Wake up", "",
         tag = "alarm-1", repeatDays = {dMon .. dFri})        # (at 06:30 on the clock each weekday)
cancelNotifyAt("alarm-1")
if not exactAllowed(): askExactAllowed()                     # (Android 12 and on: on time)
```

Android: the system's alarm clock posts it -- the phone asleep, the app closed or gone from
memory --, set again when the phone starts, the app is updated or the clock or the zone changes;
`retroapk` puts the kit's receiver (`src/retroui/android/alarm`) in the APK of an app that
imports `retroui/notifyat`, with the permissions it asks for. Until its user allows alarms on time
(`exactAllowed`), Android may bring it a few minutes late; an alarm clock app adds
`uses-permission android:name=android.permission.USE_EXACT_ALARM` with `--manifest`. Elsewhere it
comes while the app runs, kept in the app's folder: one whose time passed while the app was closed
comes as it starts.

The app itself woken at a time (0.99.63), to do something and show nothing -- a recording of tonight's
programme, a sync:

```nim
import std/times, retroui, retroui/[notifyat, workservice]

onAppWoken(proc (tag: string) {.nimcall, gcsafe.} =         # at every start, before `app`
  record(tag))                                              # a thread of its own, no window; `keepRunning` may begin here
wakeAppAt(programme.start, "rec-" & programme.id)           # another at the same tag takes its place
cancelWakeApp("rec-12")
```

On Android the alarm clock starts the app, closed or with the phone asleep, and its start runs up
to the window: what the work needs is set up before `app`. An alarm missed while the phone was off
comes as it starts, so look at the clock first. Elsewhere it comes while the program runs, a missed
one at its next start. `tests/android/wakecheck.sh` plays it on a device.

None of it waits in a frame (0.99.14): Android's alarm, and Linux's systemd timers, are set on a
thread of the kit's for calls into the system (`retroui/offframe`: `offFrame`), in the order
asked -- `notify`, `clearNotification`, `setBadge` and `keepScreenOn` go there on Android too --;
the app's folder is written once at the frame's end, however many were set or taken in it. An
app's own slow call into the system goes the same way:

```nim
import retroui/[native, offframe]
offFrame("system: my pid", proc () = discard javaStatic("android.os.Process", "myPid"))
discard offFrameWait()                                         # (before the program ends)
```

Each of these calls is timed (0.99.15): every Java call and every glue call is a span of the
frame report and the speed log, named "system: " and the method -- `keepScreenOn`, `share`,
`haptic`, the wallpaper's, the files' --, in the frame that made it or, when it ran on the kit's
thread between frames, the next one's, before it. A name given to `offFrame` is its span's.
`cancelNotifyAt` of a tag that is not set does nothing: no file written, nothing asked of the
system -- on Android too (0.99.17): the tags set are kept on the Nim side (`notifyAtTagsKept`),
and only a tag set is taken away from Java's alarms.

## The time in another zone (0.99.9)

```nim
import std/times, retroui/timezones

label zoneTime("Asia/Muscat").format("HH:mm")               # (a DateTime there now)
let behind = utcOffsetAt("America/New_York") div 3600        # (-5, or -4 in its summer)
let tokyo = dateTime(2026, mDec, 8, 9, 0, 0, zone = zone("Asia/Tokyo"))
for name in zoneNames(): discard                             # ("Africa/Abidjan" ... a picker's)
```

The system's own zone data: its folder of zone files (Linux, the BSDs, macOS), Android's one file
of all of them; `zoneDirs` adds a folder of tzdata's files of the app's own (Windows has none the
kit reads).

## A widget on the home screen

An Android app made with `retroapk --widget` has a widget the user puts
on the home screen: its icon, a title, a line or two, two buttons. The
app says what it shows, and it stays so while the app is closed:

```nim
homeWidget("Retro Podcast", "Now playing: Episode 12", ["Pause", "Ahead"])
for (tag, action) in notificationActions():
  if tag == "widget" and action == "Pause": playVideo("player", false)
```

A tap on the widget opens the app; a button opens it too and comes as an
action with the tag "widget". False (nothing) elsewhere. Retro DNS's
widget turns it on and off; Retro Podcast's plays and pauses.

## Installing an app

```nim
case installApk("/sdcard/Download/notes.apk")   # Android's installer asks the user
of aiInstaller: discard
of aiAllowFirst: toast("Allow Retro Files to install apps, then press Install again")
of aiNotDeclared: toast("Built without --permission:REQUEST_INSTALL_PACKAGES")
of aiFailed, aiNotHere: toast("It cannot be installed here")
```

`retroui/apkinfo` reads a package without installing it: `readApk(path)`
gives its name, version, package, the Android versions, its permissions,
its activities and services, and its icon (Retro Files shows them).

## An app that is a keyboard

`retroapk app.nim --ime:en_US,ar` and `import retroui/ime` (Android): the same program draws in the keyboard's
window (`isIme()`) and opens from its icon as its settings page. What a keyboard has to get right:

- **Two processes.** The keyboard and the settings page are two runs of the program. What both need -- the colors
  of the keys, the languages -- goes in `imeFilesDir()`; `tellIme("changed")` after saving, `imeTold()` in the
  keyboard to read it again.
- **Before the phone is unlocked.** After a restart the keyboard types the phone's password, and Android has not
  opened the app's own folder yet. `imeUnlocked()` is false then, `dataDir` an empty folder of its own; show the
  keys as `imeFilesDir()` has them and learn nothing. `imeUnlockedNow()` is true in the frame it is unlocked:
  read the learned words from `dataDir` then. Never keep what the user wrote in `imeFilesDir()`.
- **From one box to the next.** `imeChanged()` in the frame another box is written in, `imeField().again` when it is
  the same one told again. A finger held meanwhile goes on; `imeFingers` says `itGone` when the keyboard was put
  away, `itCancel` when the system took the gesture.
- **No answer is not an empty box.** `imeBefore(80, text)` and `imeAfter(1, text)` are false when the app did not
  answer; `imeBefore(80)` alone gives "" for both.
- **What the box wants.** `imeField()` says its kind, its button, whether it corrects; `.name` (0.99.54) that a person's
  name is wanted: a capital at each word, nothing corrected, nothing learned.
- **Android 8 and later.** `--ime` sets it by itself: Android 7 never shows a keyboard drawn this way.
- **A press, a value, a tick** (0.99.62, from Naqra): a greyed control does not take the press for the others; where a
  control's value changed, the value is said and not its name; a tick, a switch and a round button say "checked" and "not
  checked". In a test, `tests/android/reader`'s `press_named` presses a control by its name, as a double tap does.
- **What a box says to a screen reader** (0.99.61): in any app of the kit's, each letter typed or deleted, a word at its
  end, the caret moved, words chosen; nothing of a password. Nothing to call.
- **A screen reader reads the keys** (0.99.58). TalkBack says the key under the finger and types the one the finger is
  lifted from (or a double tap does, as its user chose). `button` is told by itself; a key you draw needs one line,
  each frame it is there:

  ```nim
  accessNode(arButton, "ا", id = keyId, r = keyRect)                              # said, and typed by the lift
  accessNode(arButton, "e", id = keyId, r = keyRect, states = {asExpandable})     # held three seconds: its other letters
  ```

  The press comes as a finger's: `imeFingers` tells it and a `button` is pressed by it, held 0.7 second for a long
  one. Name what the key does, not its picture: "Delete", "Next keyboard", "Symbols". In a password box the names stay as they
  are: since Android 8 the reader, not the keyboard, decides what is said aloud there.
- **Its learned words stay on the phone.** `--backup-not:words/` keeps that folder of `dataDir` out of Google's copy,
  `--backup:off` all of it.
- **The screen changes.** Turned, another density, dark colors: the keyboard's view stays (Android 12 on; on
  Android 16 since 0.99.52) and the program draws the next frame at the new size, as any window does.

## A pen

```nim
if ui.pressed: line = @[]
if ui.mouseDown:
  for p in pointerPath():                  # every place it was at since the last frame
    line.add (p.x, p.y, p.pressure)
if ui.penButton == 1: erase(ui.mx, ui.my)  # the button on its side
```

A pen is told of 120 to 480 times a second, the screen drawn 60 to 120 times: `pointerPath()` (0.99.54) has each place in between,
with its pressure (0 to 1), how far it leans (0 upright, 1 lying flat) and which way (radians), and when it was there. A mouse and a finger have
theirs, with a pressure of 1. `ui.pen` says it is a pen, `ui.eraser` its other end. A hand resting on the screen beside a
pen draws nothing. Android, iPadOS, X11, Wayland, macOS, Windows and the web.

## A foldable

```nim
let f = foldState()
if f.posture == fpTabletop:                # half open on the table, as a laptop
  drawPicture aboveFold(page)              # above the fold
  drawButtons belowFold(page)              # under it
elif f.posture == fpBook:
  drawPages foldHalves()                   # half open, as a book
```

The kit's own controls need nothing: split views and `listDetail` put a side on each page, dialogs, sheets, menus and lists
stay in one half, a video plays above the fold with its controls under it. `foldHalves()` are the two halves, `popupRoom(r)`
where a card that hangs from `r` may be.

| Call | Android | iOS |
|---|---|---|
| `foldState`, `isFoldable` | ✓ the window extensions of every foldable | ✓ 27.1 on (an iPhone Duo) |
| `hingeAngle` (0 shut, 180 flat) | ✓ 11 on, where the hinge has a sensor | ✓ 27.1 on |
| `cameraHoles`: the places a camera covers | ✓ 9 on | ✓ 27.1 on |
| `outerScreen`, `showOnOuterScreen`: the app on the screen outside, for a selfie with the good cameras | ✓ where the phone lets an app | – |
| a keyboard app's `foldState`: the fold across its keys | ✓ | – |

`RETRO_FOLD=tabletop:400 ./app` tries it on a computer (0.99.44, 0.99.56).

## Sharing

```nim
if not share(text = "The report", files = ["/home/me/report.pdf"], title = "Report"):
  revealFile("/home/me/report.pdf")   # no share sheet: show it in the file manager
```

The other way, the app in the other apps' share sheets:

```nim
let came = sharedIn()                 # each frame: what came since, taken
if came.text.len > 0: follow(came.text)
for k, f in came.files:
  openPicture(f)                      # copied into the app's cache
  adoptSystemFile(f, came.origins[k]) # "Open with" that allows it: changes written back
```

The app says what it takes as it is packaged: `--share-target:TYPES` for words, links and files, `--opens:TYPES` for a file
manager's "Open with". TYPES are MIME types (`application/pdf`), families of them (`image/*`), `application/octet-stream` for
files the system has no kind for (as IDML often is), and, but for `retroapk`, endings of the app's own (`.rnote`, 0.99.59).

| | in the share sheet | "Open with" | what came |
|---|---|---|---|
| Android | ✓ `retroapk --share-target` | ✓ `retroapk --opens` | `sharedIn` |
| iOS | files ("Open in ..."), `retroios --opens` *0.99.59* | ✓ the same | `sharedIn` |
| Web page | ✓ `retrokit web --share-target` *0.99.59: installed, Chrome on Android, Edge* | ✓ `--opens` *0.99.59: installed, Chrome, Edge* | `sharedIn` |
| Linux | – | ✓ `retrokit linux --opens` *0.99.59*, `registerFileTypes` | `openedFiles` |
| Windows | – | ✓ `retrokit msix --opens` *0.99.59*, `registerFileTypes` | `openedFiles` |
| macOS | – | ✓ `retrokit mac --opens` *0.99.59* | `openedFiles` |

(`openedFiles` is `retroui/shell`'s: the files a desktop app was started with, and the Finder's while it runs.)

## A tap felt, a buzz

```nim
haptic(hSuccess)        # hTap, hHeavy, hSuccess, hWarning, hError, hSelection
vibrate(80)             # ms
```

## The place

```nim
let p = location(precise = false)   # every frame while it is needed
if p.state == psOk: showOnMap(p.lat, p.lon)
stopLocation()                      # done: the battery thanks you
```

`psWaiting` until the first fix; then it is kept up to date while the app
asks.

## Speech

```nim
speak("Your order is ready")
speak("طلبك جاهز", lang = "ar", rate = 0.9)
if speaking(): label "Speaking..."
stopSpeaking()
```

Linux needs speech-dispatcher (`spd-say`) or `espeak-ng` installed.

## Starting with the computer, the user's attention

```nim
checkbox "Start with the computer", startAtLogin
if startAtLogin != openAtLogin("Retro Mail"):
  setOpenAtLogin(startAtLogin, "Retro Mail")
requestAttention()      # the taskbar flashes, the Dock bounces, the tab blinks
```

## The device

(0.99.9) The app's own lines in This Device and Copy Info -- its player's decoders, a stream's
format: `moreDeviceFacts = proc (): seq[(string, string)] = @[("Player", "ExoPlayer 1.11.1")]`;
`deviceFacts(extra = [...])` for a report of the app's own.

```nim
let d = deviceInfo()
label d.name & " -- " & d.system & ", " & $d.cpus & " cores, " & d.language
if d.battery.level >= 0: label "Battery " & $d.battery.level & "%" & (if d.battery.charging: " (charging)" else: "")
if not online(): label "Offline: the changes are kept until the network is back"
keepScreenOn(true)      # a presentation
```

What an app reaches past its window -- links, one copy running, the screen lock, the motion
sensors, picture in picture, drag and drop with the app beside it, purchases -- is in
`retroui/device`:

```nim
import retroui, retroui/device
if not singleInstance("shop"): quit 0    # Linux, Windows, macOS: the first copy comes forward
app "Shop", 420, 300:
  let link = takeLink()                  # "shop://order/1042" (each once, the oldest first)
  if button("Show the &Cards"): askUnlock("To show your saved cards")
  case unlockAnswer()
  of laOk: showCards = true              # (each frame until it is asked again)
  of laUnavailable: askPin = true        # no screen lock here: the app's own PIN
  else: discard
  let m = motion()                       # startMotion() once; m.ok false where there is no such sensor
  if shaken(): undoAsked = true
  if button("Picture in &Picture") and not pictureInPicture(): toast("Not on this device")
```

`inPictureInPicture()` says whether the app is in its small window now -- show its video alone --
and `pipChanged()` whether it went in or came out since it was last asked. Ask them every frame:
on Android (0.99.18) the answer is kept until Android says the small window came or went, so
neither is a call into Java in the frame (each was 0.7 to 2.7 ms of a player's frames).

| | Linux | Windows | macOS | Android | iOS | Web page |
|---|---|---|---|---|---|---|
| `takeLink` | ✓ (`registerLinks`) | ✓ (`registerLinks`) | ✓ (`RETRO_LINKS`) | ✓ (`--links`) | ✓ (`--links`) | – (its address: `pageLink`) |
| `singleInstance`, `bringForward` | ✓ (X11; Wayland with the launcher's token: `activateApp`) | ✓ | ✓ | – (one copy always) | – | – |
| `askUnlock` | ✓ (0.99.59: the desktop's own window, polkit; an app from its package) | ✓ (0.99.11: Windows Hello) | ✓ (Touch ID, the password) | ✓ (the biometric sheet from Android 9, the screen lock before) | ✓ (Face ID, Touch ID, the code) | ✓ (0.99.59: the device's own, by a passkey; https) |
| `motion`, `shaken` | ✓ (0.99.59: a tablet's or laptop's accelerometer) | ✓ (0.99.59: the same) | – (Macs have none an app may read) | ✓ | ✓ | ✓ (0.99.59: a phone's; iOS asks) |
| `pictureInPicture` | ✓ (0.99.11: X11, the window small in a corner; back exactly where it was, 0.99.12) | ✓ (0.99.11) | ✓ (0.99.11) | ✓ (Android 7+) | ✓ (0.99.12: iOS 15+, the app's frames in the system's small window) | ✓ (0.99.59: Chrome, Edge, Safari: its frames in the browser's small window) |
| `dragToApps`, `droppedFromApps` | ✓ (0.99.11: `dragToApps`, files) | ✓ (0.99.11: `dragToApps`, files) | ✓ (0.99.11: `dragToApps`, files) | ✓ (Android 7+) | ✓ (0.99.12: the system's long press lifts what `dragToApps` offers) | files dropped on the page |
| `storeStart`, `storeBuy` | – | – | – | ✓ (Play Billing) | ✓ (StoreKit) | – |

**Who is there, on Linux** (0.99.59): `askUnlock` asks polkit, the part of a desktop that
asks for the user's password or fingerprint, in its own window: the app never sees either, only
the answer. polkit asks for an action it knows, so it works for an app installed by its package:
`retrokit linux` puts the action (`org.retroui.<program>.unlock`, asked every time) in the .deb,
the .rpm and the PKGBUILD of a program that calls `askUnlock`, by itself. A program run without
its package, or a session with no such window, says so (`canUnlock` false, `laUnavailable`):
offer the app's own password there. In a page the browser asks for the device's unlock over a
passkey of the page's, made the first time: over https, and from a click. It guards what is on
the screen; what must be secret from the browser's owner is not in a page.

**Frames, heat and memory** (0.97): the kit asks for each of its own frames when the display
has one while something moves -- Android's Choreographer, with 120 Hz asked for then and the
screen's own rate at rest (`ANativeWindow_setFrameRate`); Windows' DWM (`DwmFlush`); Wayland's
frame callback --, and on a hot phone (Android 11's thermal status, 3 and above) draws with one
thread. The system's own word that memory is short -- Android's `onLowMemory`, iOS's memory
warning -- tells the caches at once (`memoryPressure` is `mpCritical` for ten seconds after it;
`onMemoryPressure`'s procs are called). 0.99.33: the web views too -- the pictures of pages not
drawn this second let go, pages hidden a minute (every one hidden, when it is critical) put to
sleep (`webSuspend`: their history and place kept; with WebKitGTK about 100 MB each).

**Game controllers** (`retroui/game`'s `pad(i)`): the same buttons and sticks everywhere, in the
web's standard layout:

| Linux | Windows | macOS | Android | iOS | A page |
|---|---|---|---|---|---|
| ✓ (evdev: /dev/input, a pad the user may read -- logind gives the one at the seat) | ✓ (XInput: Xbox's and those like it) | ✓ (Game Controller) | ✓ (the activity's input) | ✓ (Game Controller) | ✓ (the Gamepad API, after a button is pressed) |

## The network, sleep, the user's settings

```nim
if metered(): label "On a metered network: pictures load when you open them"
if systemWoke(): fetchAgain = true      # (the computer slept: what is shown may be old)
let p = systemPrefs()                   # less movement, high contrast, less transparency, larger text
if p.reduceMotion: animate = false
```

`metered` is true on a phone's data, a hotspot or a network the user marked
metered (Windows, NetworkManager, Android, a browser's Data Saver). The kit
follows `systemPrefs` as an app starts: no glides when the user wants less
movement, solid glass when less transparency, and the text at the system's
size -- as big as the system's own apps' text at the size the person chose:
iOS's body (17 points at the standard size), Android's (16 sp), a Mac's 13
points, GNOME's, KDE's, Xfce's or MATE's interface font, Windows' 9 points
times its Text size (`systemText`, 0.95; docs/android-audit.md has the table).
In Appearance the user makes it larger or smaller from there, and that step is
what is kept: the system's changes are followed with it. And high
contrast -- the High Contrast colors, white on black or black on white, from
the start and as the setting changes (`followSystemContrast`, false to keep
the app's own; `contrastFollowed` says they are on). They are not kept as the
user's colors: those come back when the system's setting is off.
`RETRO_SYSTEM_CONTRAST=1` says high contrast on any system, for a test.
On Linux the desktop is asked again only when its settings' files changed (dconf's, KDE's,
Xfce's: 0.99.5), not by a new process every ten seconds.

## The GPU's own API (0.99.5)

```nim
import retroui/gpubackend
label gpuDescription()                  # "GPU: Mali-G78 (Vulkan 1.3)"
if needMyShaders: setGpuApis([gaGl])     # gpuCompileProgram's are OpenGL's
```

The GPU renderer draws with each system's own API: Vulkan on Android, on X11 and (0.99.7) on
Wayland and the screen driver -- drawn off the screen there and read into their buffers, as OpenGL
is --, Metal on macOS and iOS, Direct3D 12 then 11 on Windows, WebGPU in a page (0.99.6), OpenGL
(ES) where they cannot start, WebGL 2 in a page without WebGPU -- the newest first,
each started and its first frame read back, passed over for the next without a word when it is
wrong; the CPU after them all. `gpuDescription` says which draws and why the ones before it did
not; `setGpuApis`, `RETRO_GPU_API=vulkan|metal|d3d12|d3d11|gl` and the build's `-d:useVulkan`,
`-d:useMetal`, `-d:useD3D12`, `-d:useD3D11`, `-d:useOpenGl` choose (BUILDING.md); a page's
`?webgpu=0` keeps WebGL 2. The 3D view's and the photo
filters' GPU paths, and an app's own shaders, are OpenGL's: they take the CPU where another API
draws, unless the app asks for OpenGL.

## The system's font

An app's text is in the font its system's apps use (0.92), with its bold and
italic, and FreeSans, built in -- its Arabic RetroSans's, my own --, for the
letters it does not have: Arabic on most systems. Nothing to write: `startApp`
reads it.

| System | The font | Read from |
|---|---|---|
| Windows | Segoe UI (Tahoma before Vista) | the Fonts folder |
| macOS | San Francisco (Helvetica Neue before 10.11) | the system's font files |
| Linux, BSD | the desktop's: KDE's setting, GNOME's or MATE's, else fontconfig's sans-serif | `kdeglobals`, `gsettings`, `fc-match` |
| Android | the system's: Roboto, or its maker's (HarmonyOS Sans on a Huawei) -- not a font the user picked in a Samsung's or a Xiaomi's settings, which those apps keep to themselves | `/system/etc/fonts.xml` |
| iOS | San Francisco, when its files can be read (not checked on a device yet) | the system's font folder |
| Web page | -- FreeSans (a page cannot read the visitor's fonts) | |
| anywhere none is found | FreeSans | |

```nim
setUiFont(ufSans)                       # always the kit's own font (before startApp)
if systemFontRead(): label "Your system's font: " & systemFontName()
for f in installedFonts(): echo f.family, " ", f.path
```

The Appearance settings list "System (its name)" first, then the built-in
fonts, then any installed font or one from a file; what the user picks is
kept. `RETRO_FONT=system`, `sans`, `serif` or `mono` starts an
app in that one, for a try. Tests and pictures built with
`-d:retroNoSystemFont` (the repository's `config.nims` do) never use the
machine's font, so they look the same everywhere.

## The window's place

An app's window opens where the user left it the last time, as big, and
maximized if it was -- on Windows, macOS, X11 and with SDL; Wayland's
compositors and GTK place windows themselves --, kept in the app's data
folder (`place`, `window.ini`). A size the app asks for that is not the one it
asked for then -- a change to its code -- wins over the size the user gave
it. `windowPlaceKept = false` before `app` opens it where the system puts it.
(`retrokit run --watch` keeps the place of the program it runs again and
again the same way, in its work folder: `RETRO_WINDOW_STATE`. The kit sets
it for the app's own file, with `RETRO_WINDOW_STATE_FOR` the app it is for:
a program the app starts keeps a place of its own.)

## Pictures on the clipboard, shortcuts of the whole desktop

```nim
if button("&Copy Picture"): discard copyPicture(chart)   # any program pastes it
let pic = pastePicture()                                  # nil: none
if globalHotkey("Ctrl+Alt+N"): showNote = true            # the app need not be in front
```

`copyPicture` puts a `Bitmap` on the clipboard as PNG (and as a DIB on
Windows, TIFF on a Mac). `globalHotkey` asks the system for the shortcut
the first time it is called -- `globalHotkeyTaken` says whether it got it:
another program may have it -- and is true in the frame it was pressed,
whichever program was in front. Wayland leaves such shortcuts to the
desktop's own settings.

## A folder watched

```nim
import retroui/files
let w = watchFolder(getHomeDir() / "Notes", recursive = true)
app "Notes", 600, 400:
  for c in w.changes():                   # every frame: it looks once a second
    echo c.kind, " ", c.path               # fcCreated, fcChanged, fcRemoved
```

It compares the files' sizes and times, the same on every system and over a
network share, at most 8192 files. It looks on the thread that calls it:
for a folder on a network drive, or one of thousands of files, look less
often (`everyMs`) or call `changes` from a job (`retroui/jobs`) -- the
window should not wait for a disk.

## Colour tags and checksums

```nim
import retroui/[files, digest]
setFileTags(path, {ftRed, ftBlue})        # with the file where the system keeps tags
echo fileTags(path), taggedFiles(ftRed)
var j = newFileHashJob(path, {hkMd5, hkSha256})
# every frame:
j.update()
if j.finished: echo j.results[hkSha256]
```

A file's colour tags are the Finder's seven. Linux keeps them with the file
in the extended attribute `user.xdg.tags` (Dolphin's, and Nautilus' with an
extension), macOS in the Finder's own `com.apple.metadata:_kMDItemUserTags`
(a binary property list: `bplistOf`, `bplistStrings`), so tags set in the
Finder or Dolphin show in the app and the other way round -- a tag of the
user's own beside them stays. Windows and the phones keep none with a file:
there the kit's own list has them (also where `taggedFiles` looks, once a
file was tagged or listed). A disk that cannot (FAT, a phone's shared
storage) is the same as Windows. The checksums -- CRC-32, MD5, SHA-1,
SHA-256, SHA-512 -- are worked out together in one reading of the file, on
a thread of its own (a piece a frame on the web).

## A window that stops answering

On Windows every app has a watch on its own window (`retroui/hangwatch`,
nothing to call): when the window has not taken its messages for five
seconds -- Windows would write "Not responding" on it -- the fault log
says so, and the next start's Report a Problem box (`problemBox`) shows
it. Built with `-d:retroHangStacks` (`RETRO_HANG_STACKS=1 nimble exe`), the
procs its thread is in are in it too, the innermost first:

```
--- the window did not answer for 5 seconds: its thread was in
  ntdll.dll+054084
  kernelbase.dll+074202
  hasSubFolders@files  (RetroFiles.exe+21c6a4)
  folderNode@filewidgets  (RetroFiles.exe+24e41b)
```

The names come from the table of the program's procs that
`RETRO_HANG_STACKS=1 nimble exe` puts at the program's end (tools/winsym.py).
It is off by default (0.96.1): reading another thread's stack means holding
it still and reading its memory (SuspendThread, GetThreadContext,
ReadProcessMemory), and a table packed after a program's end is how a
dropper carries what it drops -- virus scanners judge a program by both
(BUILDING.md, "Windows: an antivirus says the program is a virus"). What such a report names is
what to move off the window's thread: a disk asked (`later`, `askNow` of
`retroui/background`), a long piece of work (`retroui/jobs`, `busy`).

## Installed for the user alone

```nim
import retroui, retroui/install
const me = InstallInfo(id: "notes", name: "Notes", version: "1.2", publisher: "Me",
                       iconPng: staticRead("notes.png"))
if installFlags(me): quit 0               # Notes.exe --install, --uninstall
app "Notes", 600, 400:
  if not runningInstalled(me) and button("&Install for Me"): discard installForUser(me)
```

The program puts itself in the user's own folders, with no administrator and
no installer to make: Windows' %LOCALAPPDATA%\Programs, a Start menu entry
and an entry in Settings > Apps that uninstalls it (`--uninstall`); Linux's
~/.local/bin with its menu entry and icon; a Mac's ~/Applications. There it
is the user's own file, so `retroui/update` replaces it with no question.
`retrokit linux` makes the packages of the systems' own package managers
(.deb, .rpm, Arch's PKGBUILD) and a .tar.gz with an `install.sh` that does
the same as `installForUser`.

## The camera and the microphone

```nim
import retroui, retroui/capture
app "Camera", 640, 520:
  let cam = cameraView(height = dp(420))          # on while it is drawn
  if cam.error.len > 0: label cam.error
  if button("&Photo"): cameraPhoto("", "photo.jpg")
  if button(if recordingSound(): "&Stop" else: "&Voice"):
    if recordingSound(): discard stopRecordingSound() else: discard recordSound("note.wav")
  progress(soundLevel())
```

In a web page the picture comes through getUserMedia; a recording is a
16-bit WAV written where the app said.

On an Android phone the picture stands up as the phone is held, a photo
is a JPEG at the sensor's whole size, two fingers on the view zoom and a
tap focuses there; the app sets the rest:

```nim
let caps = cameraCaps()                       # what this camera has (zoomMax 1, false: none)
if caps.zoomMax > 1: cameraZoom("", 2.0)      # under 1: the wide lens, where there is one
if caps.flash: cameraFlash("", cflAuto)       # cflOff, cflAuto, cflOn, cflTorch
cameraExposure("", -0.7)                      # EV, in caps.exposureMin .. exposureMax
cameraFocus("", 0.5, 0.3)                     # a point of the picture (0..1); -1: by itself
```

`cameras()` names each lens with its focal length (a wide one, a tele
one); `CameraEvent.zoom` is the zoom now.

The pictures and the sound themselves, as they come (0.99.62): `cameraStream(key, onPicture = ...)`, drawn or not, until
`cameraClose(key)`; `openMicrophone`, `openSpeaker` (`retroui/soundstream`), samples of 16 bits read and written a few
hundredths of a second after they were spoken, in a page too (0.99.63). The other way, pictures that come packed from
a socket -- a screen far away, a camera over the network -- are `retroui/livevideo`'s (0.99.63; manual/sound-video-camera.md).

## The media keys and the lock screen

```nim
import retroui/mediasession
setNowPlaying(NowPlaying(title: song.title, artist: song.artist, playing: playing,
                         positionMs: pos, durationMs: dur, canNext: true, canPrevious: true))
for k in mediaKeys():
  case k.key
  of mkPlayPause: playing = not playing
  of mkNext: nextSong()
  of mkSeekTo: seekTo(k.ms)
  else: discard
```

## What the other apps play

```nim
import retroui/mediasession
if not canSeeSessions(): askToSeeSessions()        # Android: "Notification access", once
for s in mediaSessions():                            # once a second is often enough
  label s.app & ": " & s.title & " -- " & s.artist
  if button(if s.playing: "Pause" else: "Play"): pressSession(s, mkPlayPause)
  for a in s.actions:
    if button(a.label): pressSessionAction(s, a.id)
```

Each session has its `title`, `artist`, `album`, `durationMs`,
`positionMs`, `playing`, the buttons it takes (`canPlay`, `canPause`,
`canNext`, `canPrevious`, `canSeek`) and its own (`actions`: a like, a
shuffle -- and, 0.99.15 on Android, its notification's buttons, ids "n:0", "n:1"...);
`sessionArt(s, most = 1024)` gives its picture's bytes, on Android no larger than `most` a side (a
bitmap an app hands to Android is kept at 320 dp there; one it names by its address comes as large as it is). What a player of another app takes from here, with no
Java of the app's own: its volume (`setSessionVolume`, `volume`, `volumeMax`), its app's icon
(`sessionAppIcon`), its buttons and its notification's (`pressSessionAction`,
`sessionActionIcon`), its picture -- a bitmap, a content:// or web address of one --, its app
opened (`openSessionApp`). Android gives them to
an app whose listener the user allowed "Notification access" (retroapk adds
the listener when the code uses `mediaSessions`, or with `--media-sessions`;
it reads no notification; 0.99.18: the launchers' apps and the media browser
services' are in its `<queries>`, so a player with no icon in the launcher
comes with its name and icons too -- [Now Playing](https://github.com/foxoman/nowplaying) is
the app that does it); Linux and BSD read the MPRIS players on the
session bus; Windows 10 (1809) and later (0.99.11) its media sessions -- the
flyout's --, with no buttons of the app's own and no volume (`sessionArt`
read from the system each time: keep it while the title is the same).
macOS, iOS and the web give none.

## A window over the other apps

```nim
import retroui/floating
if not floatingWindow():
  if canFloat(): discard setFloatingWindow(true, 360, 120, roomW = 360, roomH = 420)
  else: askToFloat()                                 # Android: "Display over other apps"
setFloatingSize(360, if drawerOpen: 420 else: 120)   # the window, not its picture
```

On Android the app's window becomes a window over the other apps -- its
activity goes behind them, and comes back when the app is opened from its
icon (unless `setFloatOnly(true)`); a press beside the app's controls drags
it, and where it is is kept. Its picture is `roomW` x `roomH` from the
start, so a window that grows (`setFloatingSize`) is never shown stretched.
retroapk asks for the permission when the code floats (`--overlay`);
`--float-only` makes an app whose activity is never seen. On a desktop the
window is kept above the others, without a frame (`setWindowAbove`).
`setTransparentWindow(true)` makes it clear where the app draws nothing:
Android, Wayland, Windows, macOS; X11 with a compositor, asked before
`openApp`.

A widget's close box: `hideFloating()` takes the floating window away for now and leaves the
app running behind the others -- its sound, its service --, none of its windows brought forward
(`setFloatingWindow(false, toFront = false)` is the same); `showFloating()` brings it back as it
was. `floatingClose = fcHide` (0.99.15) makes the window's own close box do that; `fcQuit`, as
before, ends the app. The phone's Back stays the app's (`backPressed`). While it is hidden, or the phone's screen is dark (`screenOn`), the kit runs no frames by
the clock (`framesHeld`): a player that turns its record every frame costs nothing then.

The glass material in a clear floating window: with nothing of the app's own under a pane,
`gsClear` and `gsFrosted` are its body, see-through as the recipe says, over the other apps --
they show through it tinted, not blurred (an app can't read their pixels); `gsSolid` is the
body whole. On Android 12 and later the system can blur them: `setFloatingBlur(radius, corner)`
before `setFloatingWindow` makes the window one it blurs behind, within its rectangle rounded
`corner` (`floatingBlurred()` says whether it does now: the user or a battery saver may have
turned window blurs off). On Windows 10 and 11, macOS and KDE on X11 (0.99.11) the call blurs
behind the app's clear window at once, as much as the system blurs its own glass (Windows cuts
the window to the rounded rectangle; KDE takes no corner); on Wayland (0.99.12) the compositor's
blur through ext-background-effect-v1, else KWin's own protocol, all of the window (no corner);
GNOME on X11, and a compositor with neither, blur nothing.

Where the system blurs nothing (0.99.10): the home screen's wallpaper, blurred, drawn under the
pane where the window is -- `retroui/wallpaper`'s `wallpaperPicture(blur = 30)` once (Android;
the storage permission asked to Android 12; Android 13 and on give it to few apps: nil),
`floatingPlace()` (the window's top left on the screen, the screen's size, its pixels -- a read
from 0.99.15: the kit keeps it as it moves the window, asking Android off the frame), the
picture drawn as big as the screen from `-x`, `-y` inside `beginMask(r, c, sq)` with
`(c, sq) = glassCorner(r)`, and `glassMaterial(r, show = gsTint)` over it -- the module's
example draws it whole. On Windows, macOS, GNOME and KDE (0.99.11) `wallpaperPicture` is the
desktop's picture in the shape of the window's screen, and `floatingPlace` the app's window on
it (floating or not; nothing on Wayland); `setFloatingSize` and `moveFloatingWindow` size and
move it there too. Why it is nil (0.99.15): `wallpaperState()` -- `wsReady`, `wsAsking` (the
system's dialog is up), `wsRefused`, `wsNone` (Android 13 and on to most apps, iOS, the web, a
desktop with no picture file); the answer to the dialog brings a frame by itself, nothing to poll.
How much of it shows through each pane: `glassMaterial(r, show = gsTint, shows = 0.3)`.

A clear floating window is drawn by the GPU where there is one -- started again on the
floating window's own surface when its picture moves there --, by the CPU otherwise, in one pass
with its real alpha; either way only what changed, and only the part the window shows
(`frameShown`), not all of its room.

## Secrets

```nim
import retroui/secrets
discard saveSecret("Retro Mail", "account 1", $(%tokens))
let saved = loadSecret("Retro Mail", "account 1")     # "" when none
deleteSecret("Retro Mail", "account 1")
```

A web page keeps them in its storage, sealed with a key the browser keeps
for the site and never hands out.

## Signing in (Microsoft 365, Google)

```nim
import retroui/oauth
let ms = microsoftProvider(clientId, scopes = ["https://graph.microsoft.com/Mail.ReadWrite"])
var flow = beginSignIn(ms, loginHint = "sultan@example.com")    # from a click
case flow.state
of osWaiting: label "Finish signing in in your browser"
of osDone: tokens = flow.tokens
of osFailed: label flow.error
of osCancelled: discard
```

Desktops and phones open the system's browser and take the answer on
localhost. A web page opens a pop-up that comes back to `oauth.html`
beside the page: register `https://YOUR.SITE/APP/oauth.html` as the
redirect address (Microsoft: a "Single-page application").

## Updates inside the app

```nim
import retroui/update
const updateKey = "01VFThQl2g..."              # printed by `retrokit update-key`
let u = checkForUpdate("https://example.com/notes/update.json", updateKey, AppVersion)
if u.available:                               # (say so: u.version, u.notes; on a yes:)
  let file = downloadUpdate(u)                  # its SHA-256 checked
  if installUpdate(file): restartApp()
```

You publish `update.json` (the newest version, its file for each system)
and `update.json.sig`: `retrokit update-key` once, then `retrokit
update-sign update.json` for each release. The app takes nothing that
your key did not sign. `update-sign` lists each file's pieces too: an app
downloads only the pieces its own file (and the updates it downloaded
before) does not hold -- HTTP ranges, which GitHub's releases and most
servers give; a server without them sends the whole file -- then checks the
whole file's SHA-256 as before (`updateFetched` says how much came). `checkForUpdate` and `downloadUpdate` wait for the
network: call them on a thread of your own (`retroui/background`) or at a
moment the app may wait.

## Files: open, save, print

```nim
if button("&Open..."): picking = true
if filePicker(picking, path, fmOpen, ["*.txt"]): text = readFile(path)
if button("Save &As..."): saving = true
if filePicker(saving, savePath, fmSave, ["*.pdf"]): writeFile(savePath, pdf)
discard printPdf("report.pdf")                  # CUPS, the PDF reader, Android's or the browser's dialog
```

On a phone the system's own pickers show the kinds asked for alone (a pattern whose kind the
system has no name for: every file). In a web page Open is the browser's file chooser, and Save As writes in
`/downloads`, which the page hands to the user (the browser's Save As, or
a download).

On Android and iOS an app may have the system's own picker instead of the
kit's dialog -- the phone's storage, an SD card, Drive, Files, any app
that offers its documents -- with one line at its start:

```nim
systemFiles(true)          # nothing happens on a desktop or in a web page
```

The same `fileDialog` and `filePicker` calls then show it (opening a
file, naming one to save; on Android picking a folder too -- `fmFolder`
shows its folder picker). The systems give documents, not paths, so the
app is given a copy in its cache: the document picked to open, the file
to save, and for a folder an empty folder of its own -- what the app
writes into it goes into the folder picked, its folders as folders, a
moment after it is written (`flushSystemFolders()` sends it at once). What the app writes there
is handed back by itself, a moment after it was written: on Android into
the document it came from or the one "save to" made (a later Save goes
there without asking); on iOS Files asks where it goes. The app needs no
access to the storage for it. `systemFilesNote()` says what could not be
written back; an app that does not call its dialogs every frame calls
`pumpSystemFiles()` (`retroui/systemfiles`).

(0.99.63) An Android app that does not ask for all the user's files -- no
`retroapk --storage`, the usual case: Google Play wants a reason for it --
has the system's picker with no line at all, as the user's folders are
closed to it. `canAskStorage()` says which it is. The app is woken as the
file comes.

A file the user should find without the app -- a picture the app made, a
report -- goes where they look with no dialog (0.99.42):

```nim
let pic = offscreen(dp(360), dp(1400)):          # (taller than the window: as tall as it is)
  report()
let file = dataDir("myapp") / "report.png"
if savePng(pic, file):
  let where = copyToShared(file, sfPictures)     # "" when it could not be
```

On Android 10 and later it goes through the phone's media store into its
Pictures (the gallery shows it), Download, Documents, Music or Movies --
no access to all files asked; what is not a picture, a sound or a film goes
to Download. Android 9 and earlier need the app's storage permission. On a
desktop it is copied into the user's folder of that name (a number added
when one is there); iOS and a web page have no such folder: Save As
(`fileDialog`) hands the file to the system there.

## The hardware (`retroui/hardware`)

Each part the same way: `canX()` says it works here, then the call; what can't be told is -1 (or
`hsUnknown`). Nothing here asks the user -- but iOS asks once for the steps (Motion & Fitness),
and reads Bluetooth's state only for an app the user allowed Bluetooth (else `hsUnknown`). On
iOS the nearness sensor, turned on, also darkens the screen while something is near it, as in a
call.

```nim
import retroui/hardware
if canTorch(): setTorch(true)
setScreenBrightness(0.8)          # a phone: the app's own window; a laptop: the screen
setVolume(0.5)                    # 0 .. 1
if startSensor(skLight): echo sensor(skLight), " lux"
if screenLocked() or not screenOn(): return   # nobody sees it now
```

| | Android | iOS | macOS | Windows | Linux |
|---|---|---|---|---|---|
| `setTorch`, `torch` | ✓ | ✓ | – | – | – |
| `screenBrightness`, `setScreenBrightness` | ✓ the app's window | ✓ | – | ✓ laptops (WMI) | ✓ backlight (logind) |
| `volume`, `setVolume` | ✓ music | ✓ read only | ✓ | ✓ the speakers | ✓ PipeWire, PulseAudio |
| `nfcState` | ✓ | ✓ can read | – | – | – |
| `bluetoothState` | ✓ | ✓ once allowed | ✓ | ✓ a radio | ✓ rfkill |
| `startSensor`, `sensor` | ✓ | ✓ pressure, steps, compass, nearness | – | ✓ light, pressure, compass (0.99.59) | ✓ light, nearness, pressure, temperature, compass (0.99.59) |
| `screenOn`, `screenLocked` | ✓ | ✓ | ✓ | ✓ | ✓ logind |
| `powerSaving` | ✓ | ✓ | ✓ | ✓ battery saver | ✓ power-profiles |

While the device saves power, every app of the kit runs what moves by itself -- an animation, a
fling, a spinner -- at 30 frames a second (`retroui/powerwatch`, 0.98: `powerSavingNow` looked at
every ten seconds; on Linux the firmware's platform profile, "low-power"); input is as quick as
ever. `followPowerSaving = false` keeps every frame asked (a game).

## The desktop's shell (`retroui/shell`)

```nim
import retroui/shell
registerFileTypes(["rdoc"], "Retro document")   # once: a double click on one opens the app
for f in openedFiles(): openDoc(f)               # what it was started with (the Finder's too)
addRecentFile(path)                              # the app's own list and the system's
setDockMenu(["New Window", "New Note"])          # a right click on its icon
let pick = dockMenuPicked()                      # -1 none
if powerChanged() and onBattery(): toast("On its battery now")
```

| | Linux | Windows | macOS |
|---|---|---|---|
| `registerFileTypes` | ✓ a desktop entry, xdg-mime | ✓ the user's classes | – (`retrokit mac --opens`, 0.99.59) |
| `openedFiles` | ✓ | ✓ | ✓ the Finder's too |
| `addRecentFile`, `recentFiles` | ✓ recently-used.xbel | ✓ Recent items | ✓ Open Recent |
| `setDockMenu`, `dockMenuPicked` | ✓ the launcher's actions | ✓ the jump list's tasks | ✓ the Dock's menu |
| `onBattery`, `powerChanged` | ✓ | ✓ | ✓ |

On Linux the launcher starts the app with `--dock-menu=N`; with `singleInstance` the running copy
gets it -- hand it to `pickDockMenu(arg)`.

## The user's own data (`retroui/personal`)

Each part once the user allows it: `xAllowed()` says `paYes`, `paNo` or `paAsk`; `askX()` asks
with the system's own question, once.

```nim
import retroui/personal
if canContacts():
  case contactsAllowed()
  of paAsk: askContacts()
  of paYes:
    for c in contacts(): echo c.name, " ", c.phones
  else: discard
for e in calendarEvents(now(), now() + 7.days): echo e.title
addCalendarEvent("Lunch with Sami", start, start + 1.hours)
```

The photos take a while -- the system's list, each picture read --: in a frame, off the frame
(0.99.31), each answer in a later frame:

```nim
import retroui, retroui/[personal, jobs]
var list: Job[seq[PhotoItem]]
var thumbs: seq[Job[Bitmap]]
app "Photos", 400, 700:
  if list == nil: list = photosJob(50)
  if list.done and thumbs.len == 0:
    for p in list.value: thumbs.add photoPictureJob(p, 160)
  for t in thumbs:
    if t.done and t.value != nil: drawBitmapCover(place(dp(160), dp(160)), t.value)
```

| | Android | iOS | macOS | Linux | Windows |
|---|---|---|---|---|---|
| `contacts` | ✓ *READ_CONTACTS* | ✓ *asks* | ✓ *asks* | ✓ GNOME's, Thunderbird's | ✓ Windows Contacts, Thunderbird's |
| `calendarEvents` | ✓ *READ_CALENDAR* | ✓ *asks* | ✓ *asks* | ✓ GNOME's, Thunderbird's | ✓ Thunderbird's |
| `addCalendarEvent` | ✓ the calendar's own page | ✓ *asks* | ✓ *asks* | ✓ the calendar app opens it | ✓ the calendar app opens it |
| `photos`, `photoPicture` | ✓ *READ_MEDIA_IMAGES* | ✓ *asks* | ✓ *asks* | ✓ the Pictures folder | ✓ the Pictures folder |

`retroapk` adds the Android permissions by itself when the app calls these; retroios and
tools/macapp.sh write the reasons iOS and macOS show (`NSContactsUsageDescription`,
`NSCalendarsUsageDescription`, `NSPhotoLibraryUsageDescription`). On Linux and Windows nothing
is asked: the contacts and events are read where the desktop's own apps keep them -- GNOME's
(Evolution's address books and calendars), Thunderbird's, Windows Contacts' --, repeating
events as they repeat (a time zone named in an event is taken as the computer's), and a new
event is an .ics file the user's calendar app opens to save.

## Anything else: the system's own API

What no call above gives is asked of the system by its name, with nothing to declare (`import
retroui/anyapi`, 0.99.60). The answer is a `JsonNode`, null where there is none, and `apiError()`
says why; nothing raises, and each call compiles on every system.

| System | What is asked | How |
|---|---|---|
| Linux, the BSDs | any service on the user's bus and the system's (D-Bus): the network, the power, the session, the desktop's portals | `busGet(service, path, "org.freedesktop.UPower.Device.Percentage")`, `busCall(service, path, "...Manager.Inhibit", ...)`, `busSet`; what it says by itself: `busListen` |
| Windows | any program or part of Windows made for scripts (COM) | `comObject("Shell.Application")`, then `comCall`, `comGet`, `comSet`; an object it answers with: `comCallObj`, `comGetObj`; a list: `comItems` |
| Windows | the hardware and the system in WMI's words; the registry | `wmi("SELECT Name, Size FROM Win32_DiskDrive")`, `registryGet(r"HKCU\Control Panel\Desktop", "WallPaper")` |
| a web page | anything of the browser's | `jsGet("navigator.hardwareConcurrency")`, `jsCall("navigator.vibrate", 50)`, `jsSet`; what answers later: `jsAsk`; an event: `jsListen("window", "online", ...)` |
| Android | any Java | `javaStatic`, `javaActivity`, `javaCall`, `javaNew`; what Java calls back: `javaListener("android.hardware.SensorEventListener", heard)`; a broadcast: `javaReceive(action, heard)` |
| macOS, iOS | any Objective-C | `objcSend(ObjcId, objcClass("NSProcessInfo"), "processInfo")`; what is said to every app that listens: `appleListen("NSWorkspaceDidWakeNotification", heard, acWorkspace)` |
| any | any C library | `nativeProc[proc (...) {.cdecl.}](nativeLib("libfoo.so"), "foo")` |

```nim
import retroui, retroui/anyapi

# the laptop is closed, and opened again (systemd, Linux)
busListen("org.freedesktop.login1", "/org/freedesktop/login1",
          "org.freedesktop.login1.Manager.PrepareForSleep",
          proc (a: JsonNode) = (if a[0].getBool: saveAll() else: refresh()))

# the disks of a Windows computer
for d in wmi("SELECT Model, Size FROM Win32_DiskDrive"):
  echo d["Model"].getStr, " ", d["Size"].getStr

# headphones pulled out of a phone
javaReceive("android.media.AUDIO_BECOMING_NOISY", proc (extras: JsonNode) = pause())
```

The types a service on the bus wants are read from its own description, so `busCall(..., 5, "text")`
is enough; where it takes a value of any type and wants one in particular, `busAs("u", %5)`. A call
waits for its answer: most take less than a millisecond, one that starts a service or asks WMI
longer -- those from a `job`. Listeners are called on the app's thread, as a frame begins. An
abstract Java class (not an interface) cannot be made here: it is written in Java, in a package
([packages.md](packages.md)). In a web page a path is walked, never run as code: a page that
forbids `eval` has these too; `systemCall(name, arg)` still reaches calls a page of your own adds
(`Retro.boot({ imports })`).

## A program in a terminal

`retroui/terminal` runs a shell or any program in a box of the window
(`terminalView`, `spawn`): through a pseudo-terminal on Linux, the BSDs,
macOS and Android (`posix_openpt`; nothing to link), and Windows 10's
pseudo-console from 1809 on (`CreatePseudoConsole`, looked up when the
program starts one: the app still starts on an older Windows, and `spawn`
says why it cannot there). A web page has no programs to run: its
terminal shows what the app writes to it.

---

## Web pages

What a page can do depends on the browser:

| Feature | How |
|---|---|
| the window's frames | drawn on the CPU -- only the tiles that changed, on every core with threads -- and shown through WebGL 2, only the changed rows sent; with `retrokit web --gpu` (or `Retro.boot({ gpu: true })`) drawn by the GPU renderer with WebGPU (0.99.6), else on the canvas's WebGL 2 as OpenGL ES 2, where the browser has a real GPU; `?gpu=1` tries it on any, `?webgpu=0` keeps WebGL 2 |
| threads (`createThread`, the kit's drawing on every core) | `retrokit web --threads`: a second build with them, taken where the page can share memory with its workers (crossOriginIsolated). The page's service worker sets that up on any server (the page loads once more the first time). `?threads=0` tries the page without. An app that needs them (Retro Mail): `--threads-only`. |
| files the app writes | in the page's storage (IndexedDB), kept across visits under `/data` and the home folder; `/downloads` goes to the user |
| big files (8 MB or more) | dropped, picked or kept: left in the browser's own storage (a Blob) and read 4 MB at a time, no copy in the page until the app writes to them |
| working offline | after the first visit (the service worker keeps the page; big files stay in the browser's storage) |
| numbers on the GPU (`retroui/gpucompute`, the image models' runner) | WebGPU beside WebGL 2, for the app's threads (a build with threads): a thread waits while the page works them out |
| HTTP | `httpRequest` as everywhere; another site must allow the page (CORS); `onChunk` in a thread (0.99.1): the answer streamed by the thread's fetch worker, a piece at a time |
| the frame from a worker (0.99.1; by default 0.99.2) | a build with threads: the canvas an OffscreenCanvas in a worker of its own, which uploads the changed rows straight from the shared memory -- the page's thread only says which; `Retro.boot({ offscreen: false })` or `?offscreen=0` keeps it on the page |
| the frame through WebGPU (0.99.2) | `Retro.boot({ webgpu: true })` or `?webgpu=1`: the changed rows written into a texture straight from the program's memory (its bytes are WebGPU's bgra8unorm as they are), copied into the canvas's; WebGL 2 where there is no adapter |
| pictures the kit does not read (AVIF, ...) | `decodeWithSystem` in a thread (0.99.1): decoded by the browser -- WebCodecs' ImageDecoder, else createImageBitmap -- while the thread waits |
| chat (XMPP) | over a WebSocket (RFC 7395): the server must offer one (Prosody's `mod_websocket`, ejabberd's `ejabberd_http_ws`) |
| the 3D view | WebGL 2 (a context of its own) |
| screen readers | the window's controls as ARIA elements over the canvas, the focus said as it moves (`Retro.boot({ accessible: false })` turns it off) |
| printing | the browser's print dialog with the PDF |
| a page's own place in its address | `pageLink` (what is after "#": the place it was opened at, Back and Forward), `setPageLink` (the place now: a link to it shared, a step for Back); `pageUrl` the address of a file beside the page, of another app of the site |

Not in a page: processes (`osproc`, a terminal's program), raw sockets,
the file system of the computer (only what the user picks), background
checks.

## A command as the administrator

`retroui/admin` runs a short command as the computer's administrator --
a setting of the whole computer, as Retro DNS's DNS servers -- the system
asking the user first: Windows with its UAC dialog, macOS with its
password dialog, Linux and the BSDs with polkit's (`pkexec`). It runs on a
thread of its own, so the window keeps drawing; ask again each frame
until it is no longer waiting. Phones and pages have no administrator:
`canRunAsAdmin()` is false there, and the answer `adNone`.

```nim
import retroui, retroui/admin
var asked = false
app "Settings", 400, 200:
  if button("&Flush the DNS cache", enabled = canRunAsAdmin()): asked = true
  if asked:
    let r = runAsAdmin("flush", "resolvectl", ["flush-caches"], why = "Settings flushes the DNS cache.")
    case r.state
    of adWaiting: wakeIn(200)
    of adDone: asked = false; toast(if r.code == 0: "Done" else: r.output)
    of adRefused: asked = false; toast("Not allowed")
    of adNone, adFailed: asked = false; toast(r.output)
```

On Windows the command gives nothing back but its exit code: a script
that must say why it failed writes it to a file (Retro DNS's does).

**Root on a rooted Android** (0.99.32): `runAsRoot(key, command, why)` runs a shell command as
root the same way -- the device's `su -c` off the frame (its root app asks its owner the first
time), answering `adWaiting`, then `adDone` (`code`, `output`), `adRefused`, or `adNone` where
there is no su. On a computer it is `sh -c` as the administrator (Windows: `cmd /c`).
`canRunAsRoot()` says whether su is there. Dhakira (`examples/dhakira.nim`) makes a swap file so:

```nim
let r = runAsRoot("swap", "mkswap /data/local/x.swap && swapon /data/local/x.swap")
if r.state == adWaiting: wakeIn(200)     # (asked again each frame until it ran)
```

`std/osproc` builds for Android as it is: `retroapk` passes `-d:useFork`.

**The memory's own numbers** (0.99.32, `retroui/sysmon`): a sample also carries the kernel's
lines of its memory (`memInfo`), each swap area (`swaps`), the swappiness, zram's size, what it
holds and how small it makes it (`zramSize`, `zramStored`, `zramCompressed`, `zramAlgorithm`) and
the memory's pressure (`pressure`, PSI's share of the last ten seconds some work waited) -- where
the system lets an app read them --, and on Android what the system itself thinks (`lowMemory`,
`lowThreshold`). `latestSample()` asks for the frame the next sample comes in (`sampleWakes`).

**The system's settings at a page** (0.99.32): `openSystemSettings(sspMemory)` -- `sspStorage`,
`sspBattery`, `sspDeveloper`, `sspAppDetails`, `sspWifi`... -- Android's intent for it (a memory
page where the device has one, else the developer options), macOS's and Windows' settings pages,
iOS this app's page.

