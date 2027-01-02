# The device: phones, tablets, the system

(Retro Nim UI 0.99.63 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

What a phone or a tablet has that a desktop does not, and the system's own parts: links,
notifications, the media controls, the floating window, the camera, the files, the hardware.

## Anything else, by its name (0.99.60)

`import retroui/anyapi` asks what the kit has no call for; JSON back, null where there is none, `apiError()` why; it compiles everywhere.

```nim
busGet("org.freedesktop.UPower", "/org/freedesktop/UPower/devices/DisplayDevice",
       "org.freedesktop.UPower.Device.Percentage").getFloat        # Linux: any service (busCall, busSet)
busListen("org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager.PrepareForSleep",
          proc (a: JsonNode) = (if a[0].getBool: saveSettings()))       # ... and what it says by itself
comObject("Shell.Application").comCall("MinimizeAll")              # Windows: any COM object made for scripts
wmi("SELECT Name, NumberOfCores FROM Win32_Processor")[0]["Name"]  # ... the hardware
registryGet(r"HKCU\Control Panel\Desktop", "WallPaper").getStr
jsGet("navigator.hardwareConcurrency").getInt                      # a page: jsCall, jsSet, jsListen
jsAsk("navigator.storage.estimate", proc (r: JsonNode) = used = r{"usage"}.getInt)      # ... a promise
javaReceive("android.intent.action.HEADSET_PLUG", proc (e: JsonNode) = plugged = e{"state"}.getInt == 1)
let l = javaListener("android.hardware.SensorEventListener",       # Android: a listener for Java to call
                     proc (name: string; args: seq[JavaArg]) = echo name, " ", args[0].text)
appleListen("NSWorkspaceDidWakeNotification", proc () = refresh(), acWorkspace)         # macOS, iOS
```

Listeners: once, as the app starts, not each frame. WMI and a service that must start first: from a `job`. Look in docs/system.md first:
the battery, the network, notifications, the camera have calls of the kit's.

## Live video, two fingers, files (0.99.63)

- `retroui/livevideo`: `let v = openLiveVideo(lcH264)`; `v.feed(packet, tag)` from the socket's thread, one picture a packet, Annex B; `let r = liveView(v)` in the
  window (returns where the picture is: a click is `(ui.mx - r.x) * v.width div max(1, r.w)`); `v.onNeedKey`, `v.waitForKey()` after a lost packet; `v.stats`, `v.error`,
  `v.close()`. `liveVideoReady(lcH265)` before H.265. Every system and a page (Chromium, Safari 16.4).
- `ui.turn` beside `ui.pinch`, where `pinchIn(r)`: radians, clockwise, 0 for a plain pinch. `if not ui.gesturing: kept = angle` each frame, else `angle = kept + ui.turn`.
- Android: with no `retroapk --storage`, `filePicker` and `fileDialog` are the phone's own picker; `canAskStorage()` is false.
- `let (w, h) = videoSizeFor(900, 1800)` then `beginVideo(path, w, h, fps = 30)` (`retroui/media`): a phone's encoder refuses tall sizes; (0, 0): no videos here.
- `openMicrophone` (`retroui/soundstream`) in a page too: https, and from a click.

## New in 0.99.47

- One import for the system: `import retroui, retroui/systemall`. Is it here: `systemHas(sfShare)`
  (`sfNotify`, `sfBadge`, `sfIconProgress`, `sfTray`, `sfHaptic`, `sfUnlock`, `sfService`...). May I:

```nim
case systemAllowed(spCamera)             # spNotifications, spMicrophone, spPlace, spContacts,
of paYes: cameraView("scan")             #   spCalendar, spPhotos; quick, every frame
of paAsk:
  if button("&Use the camera"): askSystem(spCamera)       # the system's question, once
of paNo:
  label "The camera is off for this app."
  if button("&Settings"): discard openSettings("app")      # only there can it be changed
of paNone: label "No camera here."
```

- Name the part itself, never a variable: `retroapk` adds the permission of the parts it finds.
- `iconProgress(0.42)`, `iconProgress(-1)`: long work on the taskbar's button, the dock's icon.

## Foldables (0.99.44, 0.99.56)

Android's (a Galaxy Z Fold, a Pixel Fold) and an iPhone Duo (iOS 27.1, built with Xcode 27.1 or an older one).

- By themselves: split views, `listDetail`, dialogs, sheets, alerts, popovers, menus and lists keep to one
  side of a fold that parts the window; `videoView` and `streamView` play above it on a phone held as a laptop.
- `foldState()`: `posture` (`fpNone`, `fpFlat`, `fpTabletop` held as a laptop, `fpBook` held as a book), `hinge` in
  logical pixels, `separating`. `foldHalves()`, `foldHalf(x, y)`, `foldCrosses(r)`, `clearOfFold(r)`.
- A menu or a card of your own: inside `popupRoom(control)`, not `ui.h`. Two columns:
  `let c = foldColumns(dp(280))`, then `beginRowPx([c.first, c.hinge, -1])` (or without the middle one where it is 0).
- A player or a camera of your own: `aboveFold(r)` for the picture, `belowFold(r)` for its buttons.
- `hingeAngle()` (degrees, -1 not told) only for what moves with the hand; `isFoldable()`; `cameraHoles()`.
- `outerScreen() == ouReady` and `showOnOuterScreen()` (`retroui/device`, Android): the app on the screen outside,
  the phone open: a selfie with the main cameras. `ouShown` while there; `showOnOuterScreen(false)` back.
- Try it anywhere: `RETRO_FOLD=book:600 ./app` (`tabletop:400`, `flat:600`; `:20` a hinge's width, `:110` its degrees;
  `,hole:900:0:40:40` a camera), `simulateFold("book:600")` in a test.
- The window's size changes as it opens and shuts, while the app runs: lay out by `sizeClass()`, keep nothing by it.

## New in 0.99.40

- A launcher (`retroapk --home`): `installedApps()` -- every app with an icon, a work profile's
  too, in one call -- with `openApp`, `appDetails`, `removeApp`, `appShortcuts`, `openShortcut`;
  read the list again when `packagesChanged()` says so; `homePressed()` when Home comes with it in
  front (back to the first page); `openNotifications()`; `themedIcon(pkg)` (a mask, Android 13 on)
  drawn with `drawBitmap(r, b, tint = c)`; `notifiedPackages()` for the dots (Notification
  access, as `mediaSessions`).
- A letter the app's font has not -- Chinese in an Arabic app's font -- comes from the system's
  fonts, found by the letter (Android's fallback list): `setFontFallback([ffSystem])` when the
  app carries no FreeFont (`-d:retroFonts=none`). Its own font is the UI's from the first frame,
  Arabic joined (0.99.42; examples/appfont builds so).
- A file the user should find without the app -- a picture, a report: `copyToShared(file,
  sfPictures)` (or `sfDownloads`, `sfDocuments`, `sfMusic`, `sfVideos`): Android 10 and later
  through its media store, no access to all files; Android 9 needs the storage permission; ""
  on iOS (Save As there).
- A smoke run (RETRO_SMOKE) on a phone writes a data folder of its own, not the user's.

## New in 0.99.37

- `showLastFrameAtStart()` (`retroui/lastframe`) before `startApp`: the page left last time
  shown at once at the next start, before the app's first frame -- on a phone, no empty window
  while the fonts unpack. `forgetLastFrame()` after a sign-out.
- The device check (tests/android/devicecheck.nim) prints what the GPU's new ways saved: shapes
  covered and kept, batches joined, fills cut, timed redraws, Vulkan's suboptimal swapchains kept.

## New in 0.99.36

- Android 16, a `webView` on screen: Back is the app's (a press in the page gives it the keys, Back
  takes them back, then reaches the app); a page no longer drawn gives the keyboard back by
  itself. Nothing to do in the app.
- macOS 14 and later wait for the display's refresh through the view's own display link: a
  window moved to another display, or a display woken, keeps its frames coming.

## New in 0.99.35

- Lesson 23 (tutorials/23-closed-app) walks through work while the app is closed:
  `onBackgroundCheck` and `scheduleBackgroundCheck`, `onBoot`, `onTile`, `startService`,
  `homeWidgetPicture`.

## New in 0.99.34

- Work after the phone starts: `onBoot(proc () = ...)` and `runAtBoot(true)` (`retroapk --boot`);
  desktops too (a logon task, a launch agent, autostart).
- A foreground service (Android): `onServiceTick(5000, proc () = ...)` (each tick, on a thread of
  its own), `startService("Watching", "Memory 61%")`, `updateService(title, text)`,
  `stopService()`; the app stays while it runs.
- Quick Settings tiles: `retroapk --tile:"Swap=swap"`, `onTile(proc (action: string) = ...)`,
  `tileState`.
- The home screen's widget as a picture the kit draws: `homeWidgetPicture("memory", 160, 160,
  proc () = discard ringProgress(used, 0, 100))` -- from a service too.
- Every app's processes with root or Shizuku (`packages/retro_shizuku`): `setProcessInterval`,
  `canListProcesses`, `appLabelOf`.
- An iPad's mouse and trackpad: hover, the wheel, the right button -- nothing to add.

## New in 0.99.18

Android: `inPictureInPicture()` and `pipChanged()` keep Android's answer until it says the small
window came or went -- ask them every frame (each was a call into Java, 0.7 to 2.7 ms). Vulkan's
first pipelines are made on the cores at once (a first start with nothing cached). `retroapk
--media-sessions` adds the media browser services' apps to `<queries>`: a player with no icon in
the launcher comes with its name and icons. Now Playing (github.com/foxoman/nowplaying) is the example of
media sessions, the floating window and glass over the wallpaper; Dial (`examples/dial.nim`) of
`notifyAt`'s alarms, `haptic` and the speed log; Ramsa TV (github.com/foxoman/ramsa, GPL-3) of a TV
player with picture in picture and a TV's remote.

## New in 0.99.17

Android: `cancelNotifyAt(tag)` costs nothing for a tag you never set (the kit keeps the tags set,
`notifyAtTagsKept()`), so cancel freely; `haptic` and `powerSavingNow()` do not call Java in the frame
(`powerSavingNow` answers Java's last answer and asks again off the frame). Vulkan's pipelines are kept
in the app's cache folder on Android too (the report's "Vulkan's pipeline cache" line says where
and how much was read: a second start reads them). `retroapk --media-sessions` (added by itself
when you call `mediaSessions`) adds INTERNET and the launchers' apps in `<queries>`;
`pictureFromBytes(sessionArt(s, 256), 256, 256)` (`retroui/imaging`) makes the session's picture (`most`: 1024 a side
without a number). The
system font's text reuses one Java bitmap.

## New in 0.99.16

Android: `sharedIn()`, `notificationActions()`, `takeLink()`, `storeEvent()`, `onGlue`'s events
and a media session's keys ask Java only when it said something came (and at the start, and every
5 s): still ask them every frame -- each ask was a call into Java, its garbage by the megabyte a
minute at 120 Hz. Java code of your own (`--java`) posts with `RetroGlue.post` as before: that
says so itself, and `onGlue` hears it at once. The app's cache folder is its own
(`privateTempDir`: it was /data/local/tmp, which an app cannot write).

## New in 0.99.15

- The floating window: `floatingPlace()` is a read (the kit keeps the place as it moves the
  window: no call into Android a frame). `floatingClose = fcHide` makes its close box hide it
  (`hideFloating`) and the app runs on -- its sound, its service -- until `showFloating`;
  `fcQuit` (as before) ends the app. The phone's Back stays the app's (`backPressed`).
- `wallpaperState()` beside `wallpaperPicture` (looks.md).
- The system's media controls (`retroui/mediasession`) list every button the session shows: its
  own actions and those of the app's notification (ids "n:0", "n:1"...), the volume, the app's
  icon, the art (a file, a content:// picture, a web one), and open the app.
- Calls into the system are the kit's thread's (async.md); each is timed in the frame report and
  the speed log (performance.md).

**A phone, an upright tablet, a tablet on its side**: `sizeClass()` (compact under 600 dp, medium,
expanded), `upright()`, `keyboardRect()` -- SKILL.md's third recipe.

## In detail

- The device's own model (`retroui/modelstore`, `retroui/devicemodel`): the AI
  Connector's form is `aiServiceForm(settings, modelsOpen)` (it offers "This
  device", `akDevice`), and `modelStoreDialog(modelsOpen)` downloads models when
  asked; then `newAiChat(settings, ...)` works offline. One answer, no
  conversation: `askOnce(settings, system, text, onDone)` and
  `onceAnswer(settings, job)`. Search by meaning: `retroui/meaning`
  (`openMeaningIndex(file, modelPath(m))`, `update(items)`, `find(task,
  question)`). Never put a model in the app. A model goes from memory after two minutes with no question
  (`deviceModelRest.store(600)`: ten; 0: never); the next question loads it again.

- Pictures through trained models (`retroui/nnet`, `retroui/vision`), each in a
  `job`: `depthOf(loadNet(modelPath(storeModel("depth-anything-v2-small"))), px,
  w, h)` (0 .. 1, 1 nearest), `subjectOf(net, px, w, h)` (0 .. 255),
  `readText(det, rec, px, w, h)` (`TextLine`: `text`, `corners`, `score`; the
  files of `storeModel("ppocr-v3")` by `filesOf`/`modelFilePath`; Arabic:
  `chars = arabicChars, arabic = true`). `modelStoreDialog(open, {muDepth,
  muSubject, muText})` offers them.

- `trayIcon(png, tip, ["&Show", "-", "E&xit"])` (`retroui/tray`) every
  frame while wanted: `.clicked`, `.picked` (the item's index).

- Video: `videoView(url, height, w, autoplay = true, controls = false, key = "tv")`:
  draw your own play button, captions, a card after it and they are on the picture, on every
  system (Android's since 0.99.55 with nothing asked for: leave `under = true` out; `webView` still
  takes it); a press no control takes there goes to the view (`underView`, `hole`).
  `videoFullScreen("tv", true)` while it is drawn as big as the window (the phone on its side, the
  bars away).

- Sound: `audioView(url, speed = 1.5, title = "...", key = "player")`,
  `seekVideo("player", ms)`, `playVideo("player")`; it plays on in the
  background on Android (retroapk adds the service) and iOS. A player the app
  draws itself (a music app): `audioPlayer(path, "music", autoplay = true)` every
  frame (its `VideoEvent`: playing, `ended` in the frame it ended, position,
  length), `setPlayerVolume("music", 0.7)`, `setPlayerEqualizer("music", gains)`
  (10 bands, `EqualizerBands`; `playerEqualizer()` says if there is one); with
  `setNowPlaying` and `mediaKeys()` for the lock screen. What the OTHER apps play:
  `mediaSessions()` (Android, Linux, Windows; each one's `title`, `artist`, `positionMs` -- `sessionPositionNow(s)` between
  reads --, `volume`/`setSessionVolume`, `sessionAppIcon`, `sessionActionIcon`, `openSessionApp`,
  `playing`, `canNext`...,
  `actions`; ask once a second), `pressSession(s, mkPlayPause)`, `pressSessionAction(s, id)`,
  `sessionArt(s)` -- Android (`canSeeSessions()`, else `askToSeeSessions()`: the user gives
  "Notification access"; retroapk adds the listener) and Linux (MPRIS). The phone's music:
  `musicAccess()` / `askMusicAccess()` (Android asks the user), `musicFolders()`;
  each file's tags and cover with `retroui/audiotags` (`readAudioTags(path)`), on
  a `job` for a library. Its event's
  `error` says why the system could not play it (show it). Plain
  `http://` addresses need `retroapk --cleartext` / `retroios --cleartext`
  (else the kit asks for https).

- Shared in: `retroapk --share-target:text/plain,image/*` puts an Android
  app in the other apps' share sheets, `--opens:image/*,application/pdf` in
  a file manager's "Open with" (0.99.59: `retroios --opens`, `retrokit web --opens --share-target` too); `sharedIn()` (`retroui/system`, each frame)
  gives what came: `text`, `files` (copied into the cache), `origins` (the
  document each came from when it may be written back to:
  `adoptSystemFile(file, origin)` writes the copy's changes back).

- (0.99.43) Android: channels of the app's own -- `notifyChannel("messages", "Messages", niHigh)`
  at each start, `notify(..., channel = "messages")`; `notificationsShown()` the tags on screen.
  `backGesture()` -- the Back gesture on its way (Android 14+). `keepKitState()` once at the start
  -- scrolls, typing and the focus back after Android ended the app. `sharedFolder(group)` -- the
  folder shared with widgets and extensions (iOS's app group: `retroios --app-group:ID`).
  `textKeyboard(kbText, keSend)` -- the keyboard's Enter says Send.

- (0.99.50) An app that is a keyboard (Android): `import retroui/ime`, `retroapk app.nim --ime:en_US,ar`.
  One program, two runs: `if isIme(): keys() else: settings()` in the `app` block. Keys are ordinary
  buttons (`buttonAt(key, r, "q")`), each `imeCommit("q")`; `imeBackspace()`, `imeEnter()` (Next, Search or
  a new line, as the field means), `imeReplace(old, by)` for a correction, `imeCompose` for a word not
  settled, `imeKey(KeyLeft)`. `imeField()`: `kind` (`kbNumber`: show digits), `enter`, `secret` and
  `private` (learn nothing), `dark`; `imeChanged()` when it is another; `imeCapital()` when a capital comes
  next. `imeFingers()` for keys that follow each finger (`itGone`: the keyboard put away; `itCancel`: a system
  gesture; between two fields nothing). `imeBefore(80, text)`: false when the app gave no answer. `imeNext()` for a globe key, `imeHide()`,
  `imeTap()` the buzz, `setImeHeight(dp)`, `setImeGround(color)`. The settings page: `imeState()`,
  `openImeSettings()`, `chooseIme()`; save settings in `imeFilesDir()` (0.99.51), then `tellIme("changed")` -- the
  keyboard is another process, it reads them again when `imeTold()` has something. It types the phone's password after a
  restart too: until `imeUnlocked()` `dataDir` is empty; private things (learned words) stay in `dataDir`, read at
  `imeUnlockedNow()`. Try it on the computer:
  `RETRO_IME=1 ./app` writes in `imeTried`. examples/keys.nim is one whole.
  (0.99.58) TalkBack reads it and types by touch and lift: buttons need nothing; a key drawn by hand (`imeFingers`) needs
  `accessNode(arButton, "a", id = id, r = r)` each frame, `states = {asExpandable}` when holding it does more. The press comes
  in `imeFingers` as a finger's. Say what a key does ("Delete", "Symbols"); leave the names as they are in a password box.
  Its name in the phone's language: `retroapk --name:Naqra --name:ar:"نقرة"`.

- Android extras (`retroui/system`): `notify(..., actions = ["Mark as
  read"])` puts buttons on a notification and `notificationActions()`
  (each frame) gives the presses as (tag, action) -- on Linux and the BSDs
  too (0.99.8, the app's own D-Bus connection; the notification needs a
  `tag`); `retroapk --widget`
  gives the app a home-screen widget that `homeWidget(title, text,
  ["Pause"])` fills (its presses: the tag "widget"); `--shortcut:"Label=action"`
  a shortcut on the app's icon (its press: the tag "shortcut"); `--icon-fg`,
  `--icon-bg` the adaptive icon; `--tv` (and `--banner`) a TV box's home row;
  `--aar:lib.aar` (or a folder of them, with their dependencies) an Android
  library -- its classes, manifest, resources and R, native libraries --
  (needs the SDK's aapt2, d8 and android.jar, and javac); `installApk(path)`
  hands a package to the installer (`--permission:REQUEST_INSTALL_PACKAGES`),
  `retroui/apkinfo`'s `readApk` reads one. The camera: `cameraCaps`,
  `cameraZoom`, `cameraFlash`, `cameraFocus`, `cameraExposure`; on
  Android `cameraPhoto` is full size and the view zooms with two fingers.

**The device** (`import retroui/device`): `takeLink()` each frame (`retroapk
--links:myapp`, `retroios --links:myapp`, `registerLinks(["myapp"])` on Linux and Windows),
`askUnlock(reason)` then `unlockAnswer() == laOk` (Windows Hello; 0.99.59: Linux's polkit for an app
from its `retrokit linux` package, a page's passkey over https; `canUnlock()` first), `motion()`/`shaken()`
(0.99.59: a page on a phone, Windows, Linux with the sensor; `startMotion()` false: none),
`pictureInPicture()` (`retroapk --pip`; desktops: the window small in a corner, a double click or
Esc back -- exactly where it was, 0.99.12; iOS 15+ and pages (0.99.59, from a click): the system's small window
showing the app's frames, `setAutoPip` too on iOS), `dragToApps(paths)`/`droppedFromApps()` (Android; desktops drag files
out; iOS 0.99.12: call `dragToApps` as the finger comes down -- the system's long press lifts it),
purchases
`storeStart()` until `ssReady`, `storeProducts(ids)`, `storeBuy(id)`, `storeEvent()` each frame,
`storeFinish(purchase, consumable)` (Android: the app brings Play Billing with `--java`). Codes:
`qrRead(bitmap)`, `barcodeRead(bitmap)` (`retroui/barcode`), `scannerView()` (`retroui/scanner`).
Values with every version kept cheaply (undo of a big document, last frame's state):
`PVec`, `PMap`, `PSet`, `Rope`, `PBox`, `diff` (`retroui/persist`, in `import retroui`:
`let b = a.add(x)` leaves `a` as it was; `@v` its items as a seq; `vecBuilder`/`mapBuilder` for a large one); any value as text: `retroui/nif`
(`saveNif(path, v)`, `loadNif(path, T, default)`). Names since 0.85 (no name in two modules:
`tools/namescheck.py`): Board's `ArrowEnd`, `boardUndoBudget`; `FileJobState`; `FreehandPoint`;
`GeoPlace`, `FeatureKind`; `CssProp`, `CssTextAlign`, `CssDir`, `CssFlexJustify`,
`CssFlexAlign`; `LayoutDoc`, `LayoutPage`; `PBox`; the photo engine's `LayerEffect`,
`StrokeCap`, `StrokeJoin`.

**The system's features** (`import retroui/systemall`; docs/system.md has
every system's answer and what the app declares): `notify`, `setBadge`,
`share`, `haptic`, `vibrate`, `location` (every frame while needed:
`psWaiting` until the first fix), `speak`, `setOpenAtLogin`,
`requestAttention`, `online`, `systemLanguage`, `battery`, `deviceInfo`,
`revealFile`. "Not here" answers false (never raises): fall back
(`notify` false -> `toast`; `share` has the kit's own sheet where the system has none). Ask from a
click (phones and browsers ask the user). Secrets: `retroui/secrets` (on
macOS and Linux a keyring may wait for its password: ask for a secret
needed at start on a thread, not in the first frame);
signing in: `retroui/oauth`; updates inside the app, signed:
`retroui/update` (`checkForUpdate(url, publicKey, version)`,
`downloadUpdate`, `installUpdate`, `restartApp`; `retrokit update-key`,
`retrokit update-sign update.json`). What the computer is doing:
`import retroui/sysmon` -- `startMonitor()` once, then `latestSample()` in
the frame (never waits; nil before the first: the processor, its cores,
the memory, the disks, the network, the battery, every process),
`monitorHistory()` for graphs, `setMonitorInterval` (slower while hidden),
`endProcess(p)` (refuses an id that is another program's by now),
`setPriority`, `startupItems`, `connections`, `appendHistory` /
`loadHistory`; examples/taskman.nim uses all of it. A command as the
computer's administrator (a setting of the whole computer): `import
retroui/admin` -- `runAsAdmin(key, exe, args, why)` each frame until it is
not `adWaiting` (the system asks: UAC, polkit's pkexec, macOS's password
dialog; `adNone` on phones and pages; `canRunAsAdmin()`). A rooted Android's root (0.99.32):
`runAsRoot(key, "swapon /data/x.swap")` the same way -- its `su -c` off the frame; a computer's
administrator elsewhere; `canRunAsRoot()`. `std/osproc` builds for Android as it is (`retroapk`
passes `-d:useFork`). `sysmon` (0.99.32) wakes a frame for each sample (`sampleWakes`) and reads the
memory's own: `memInfo`, `swaps`, `swappiness`, `zramSize` / `zramStored` / `zramCompressed`,
`pressure`, Android's `lowMemory`. `openSystemSettings(sspMemory)` (`sspStorage`, `sspDeveloper`,
`sspAppDetails`...) opens the system's settings there. An Android app's
own Java (a service, a receiver, a VPN): `retroapk --java:DIR` puts
DIR/classes.dex in as classes2.dex and DIR/manifest.txt's entries in the
manifest (Android's words, `a|b`, a line `application android:allowBackup=false`: 0.99.53); call it by reflection (`retroui/native`). examples/retrodns.nim
does both.

**The hardware, the desktop's shell, the user's own data** (0.87, docs/system.md): each part
`canX()`, then the call; the user's data `xAllowed()` (`paYes`, `paNo`, `paAsk`) and `askX()`.
`import retroui/hardware`: `setTorch`, `screenBrightness`/`setScreenBrightness`,
`volume`/`setVolume` (0 .. 1, -1 unknown), `nfcState`, `bluetoothState` (`hsNone`, `hsOff`,
`hsOn`), `startSensor(skLight)`/`sensor`/`stopSensor` (iOS: pressure, steps, compass,
nearness; 0.99.59 Windows: light, pressure, compass; Linux: those, nearness, temperature), `screenOn`, `screenLocked`, `powerSaving`. `import retroui/shell`:
`registerFileTypes(["rdoc"], "Retro document")`, `openedFiles()`, `addRecentFile`/`recentFiles`,
`setDockMenu(items)`/`dockMenuPicked()` (Windows: the jump list), `onBattery`, `powerChanged`.
`import retroui/personal`: `contacts()`, `calendarEvents(from, to)`, `addCalendarEvent`,
`photos(n)`/`photoPicture(p, side)` (Linux and Windows: GNOME's, Thunderbird's, Windows
Contacts' -- nothing asked). `share(text, url, files)` reaches Windows' share sheet too. Never
ask for a permission at start: ask when the user wants the feature.

**A time, a zone** (0.99.9): `notifyAt(time, title, body, tag = "alarm", repeatDays = {dMon ..
dFri})`, `cancelNotifyAt("alarm")` (`retroui/notifyat`: Android's alarm clock posts it with the app
closed; 0.99.11 Windows, macOS, iOS and Linux's systemd too; elsewhere while it runs);
`zoneTime("Asia/Muscat")`, `utcOffsetAt(zone, t)`, `zoneNames()` (`retroui/timezones`; Windows from
its ICU, a page from the browser). `notify(..., tag, actions = ["Reply"])` buttons, heard by `notificationActions()` each
frame: Android, Linux, Windows, iOS, macOS (0.99.12: Windows with the app closed too -- started
for it --, and a bare macOS program through a helper bundle the kit makes; 0.99.59 pages, a `tag` needed).

**The system's other parts** (`retroui/system`, docs/system.md): `metered()`,
`systemWoke()` (true the frame after the computer slept), `systemPrefs()`
(less movement, high contrast, the text's size: the kit follows them),
`keepScreenOn(true)` on every system; `copyPicture(bitmap)` and
`pastePicture()` (the clipboard's pictures; Android, iOS and a pasted one on
the web too, 0.99.11); `globalHotkey("Ctrl+Alt+N")` (a shortcut of the whole
desktop: Windows, X11, macOS; Wayland through its portal, 0.99.11);
`scheduleBackgroundCheck(15)` after `onBackgroundCheck(check)` (Android,
desktops, iOS -- the program started with `--retro-background-check` ends
after the check; `retroui/bgcheck`); `watchFolder(dir)` and
`changes(w)` each frame (`retroui/files`); `retroui/install` (the app
installs itself for the user: `installFlags`, `installForUser`).
`retrokit linux PROGRAM` makes .deb, .rpm, PKGBUILD and a .tar.gz with
install.sh; `RETRO_LANG=pseudo` shows every text stretched and marked, to try
a layout for other languages.

- On Android an app is a window like other apps' in split screen, a tablet's small floating
  window and desktop windowing (the system's frame round it, sized down to 320 by 320 dp): lay
  it out for every size (`isCompact()`), don't fix the orientation unless it must be.

- A phone app is made for tablets too: `isCompact()` (a phone in portrait) gives pages one
  over another with Back; otherwise (a tablet, a phone on its side, a computer) put the list
  down the left -- about a third, at most 340 dp -- and the page chosen beside it, each
  under its own `navBar` (Back only past the first page beside it), the row shown drawn
  chosen with `tableRow(selected = true)`; the phone's Back then closes the app. Draw both
  in its tests. `listDetail(open, listW)` does it for a simple list and its details.

- TV apps (0.99.1, docs/tv.md): `retroapk app.nim --tv --banner:banner.png`; `isTv()`; on a TV
  `arrowFocus` (the arrows move the focus to the nearest control that way) and `tvSafe` (48 points
  off the sides, 27 off top and foot) are on by themselves -- give a control you draw yourself
  `focusFrame(r)`; `posterRow(title, pictures: openArray[(string, Bitmap)], key)` the simplest
  shelf; `webFocus(key)` gives a page the remote's keys (Back takes them back).

- A widget-like app: `setBareWindow(true)` (no title bar of the kit's, `Pad` 0, `remainingH`
  what is truly left); `import retroui/floating`: `setTransparentWindow(true)` (clear where
  nothing is drawn: paint what is solid yourself, use `gsSolid` glass there),
  `setFloatingWindow(true, w, h, roomW, roomH)` (Android: over the other apps -- check
  `canFloat()`, else `askToFloat()`; desktops: kept above, no frame; a press beside the
  controls drags it), `setFloatingSize(w, h)` (no stretched frame: the picture is `roomW` x
  `roomH` from the start), `setFloatOnly(true)`, `hideFloating()`/`showFloating()` (a close box:
  the app runs on, nothing brought forward; no timed frames while hidden or the screen is dark),
  `setFloatingBlur(radius, corner)` before it floats (Android 12+: the system blurs the other
  apps behind it; Windows, macOS, KDE on X11 the system's own blur, 0.99.11; Wayland 0.99.12:
  ext-background-effect-v1 or KWin's, no `corner`; `floatingBlurred()`). The GPU draws it where there is one, only the shown part
  (`frameShown`). APK: `retroapk --overlay` (added by itself),
  `--float-only` (no activity seen). X11: call `setTransparentWindow` before `openApp`. Where the
  system blurs nothing (0.99.10): `frost = wallpaperPicture(blur = 30)` once (`retroui/wallpaper`;
  nil on Android 13+ for most apps; the desktop's picture on Windows, macOS, GNOME, KDE),
  `floatingPlace()` (the window's place, the screen's size),
  then in `beginMask(r, c, sq)` with `(c, sq) = glassCorner(r)` the picture drawn as big as the
  screen from `-p.x`, `-p.y`, and `glassMaterial(r, show = gsTint)` over it. A picture in rounded
  corners: `drawBitmap(r, b, radius, squircle = true)`.

- `paramCount`, `paramStr` or `commandLineParams` in an app: an Android or
  iOS app and a web page have no command line, Nim raises, and the app
  closes at its start. `appArguments()` gives none there.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `floatingPlace()` read from a timer of your own | nothing more: it is a read now | read it where you draw |
| The floating window's close box ending a widget's app | its sound and its service stop | `floatingClose = fcHide` |
| `paramCount`/`paramStr` in an app | an Android or iOS app has no command line: it raises at its start | `appArguments()` |
| A phone layout by the window's pixels | a tablet gets a stretched phone | `sizeClass()`, `upright()`, `column(maxW = 560)` |
| A bar of your own at the window's foot while typing | under the keyboard | above `keyboardRect().y` |
| A control of your own that is dragged, `interact(id, r)` alone | with a finger it stops a few pixels on: the page under it pans, `dragging` goes false (the mouse drags fine) | `interact(id, r, drags = true)` (0.99.31); one dragged one way only, as a slider: `if hit.dragsAlong(id): ...` (0.99.52), so a swipe the other way scrolls the page |
| Driving an APK with `RETRO_DRIVE` built without `--debuggable` | only the look's settings are read | `retroapk app.nim --debuggable` |

## In five lines

1. One layout chosen by `sizeClass()` and `upright()`, never by pixels.
2. The system's calls run off the frame; their answers come in later frames.
3. The floating window: `floatingPlace()` a read, `floatingClose = fcHide` for a widget.
4. Notifications, media controls, links: `retroui/system`, `retroui/mediasession`.
5. Never the command line on a phone: `appArguments()`.
