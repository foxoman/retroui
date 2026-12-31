# The system's features

[The guide](../controls.md) · Before: [Sound and video](sound-and-video.md) · Next: [Looks](looks.md)

`retroui/system` asks each system for its own notifications, share sheet,
place, voice, haptics and more, with the same calls everywhere -- Linux,
Windows, macOS, Android, iOS and a web page. Nothing waits on the system
(an answer that comes later is asked again next frame), and "not here" is
an answer (false, `psNone`, -1), never an error: the app offers what it
can instead. [docs/system.md](../system.md) has what each call does on each
system and what an app declares for it (Android permissions, Info.plist,
https).

## speedLog: how the app runs, in one text to send

`speedLog()` (`retroui/speedlog`): Record, use the app, Stop, then Copy or Share one text -- the device and how it draws, the memory as it went, each page's frames at rest, with a finger down and gliding, each touch, the kit's calls into the system (how many a second), the allocations, and FINDINGS in plain words (SLOW, STUTTERS, GOOD). `speedLogNote(line)` puts the app's own lines in it -- at its top, or as it records with the second; `startSpeedLog`, `stopSpeedLog` and `speedLogText` make a control of the app's own; `speedLogGesture` opens the log's control over any page (two fingers held still two seconds, or Ctrl+Alt+Shift+L).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![speedLog: how the app runs, in one text to send, normal](../controls/speedlog-normal.png) | ![speedLog: how the app runs, in one text to send, touch screen](../controls/speedlog-touch-screen.png) | ![speedLog: how the app runs, in one text to send, dark scheme](../controls/speedlog-dark-scheme.png) |

```nim
speedLog()
```

## notify, share, haptic

Tell the user outside the window (`notify`: the system's notification; `setBadge`: the count on the app's icon), offer something to other apps (`share`: a share sheet, a share menu, Web Share), a tap felt (`haptic`), a buzz (`vibrate`). False where the system has none: the example falls back to a toast and the clipboard.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![notify, share, haptic, normal](../controls/notify-normal.png) | ![notify, share, haptic, touch screen](../controls/notify-touch-screen.png) | ![notify, share, haptic, dark scheme](../controls/notify-dark-scheme.png) |

```nim
row:
  if button("&Notify"):
    if not notify("Order 1042", "Ready at the counter", tag = "orders"):
      toast("Order 1042 is ready")
  if button("&Share"):
    if not share(text = "Order 1042", url = "https://example.com/o/1042"):
      putClipboardText("https://example.com/o/1042")
  if button("&Tap"):
    haptic(hSuccess)
  if button("&Attention"):
    requestAttention()
```

**API**

```nim
proc share*(text = ""; url = ""; files: openArray[string] = []; title = ""): bool {.discardable.}
```

Offers `text`, a link (`url`) or `files` to the user's other apps:
the share sheet of Android, iOS and Windows 10 and 11, macOS's share
menu, the browser's (Web Share: phones, Safari, Chrome and Edge on
Windows and macOS). Where the system has none (Linux's desktops, Firefox:
0.99.59) the kit's own sheet over the app's window: Copy, by email, in
another app, shown in their folder. False with nothing to share, or a
file that is not there. On Android all the `files` go (0.99.59; the first
alone before), the words beside them.

```nim
proc haptic*(kind = hTap): bool {.discardable.}
```

A tap the user feels (phones; Mac trackpads; a web page on a phone):
after a button, a snap into place, a success or an error. False where
nothing is felt -- nothing to do then.

```nim
proc vibrate*(ms = 50): bool {.discardable.}
```

Buzzes the phone for `ms` milliseconds (Android apps need
`retroapk --permission:VIBRATE`; Termux uses Termux:API; iPhones buzz
their standard short buzz; a web page buzzes the phone it runs on).
False where nothing buzzes.

```nim
proc requestAttention*(): bool {.discardable.}
```

Asks the user to look at the app while it is behind others: the
taskbar's button flashes (Windows), the Dock's icon bounces (macOS),
the window manager marks it (X11), the tab's title blinks (a web page).
Nothing when the app is in front already. False where the system has
no such sign (Wayland, phones).

## systemHas, systemAllowed, askSystem

Two questions before a feature of the system is offered (0.99.47, `retroui/systemall`: all of the system in one import). `systemHas(sfShare)`: is it here? -- a button is shown only where it does something. `systemAllowed(spCamera)`: may I? -- `paYes`, `paAsk` (not asked yet: `askSystem(spCamera)` shows the system's own question, once), `paNo` (only the system's settings change it: `openSettings("app")`), `paNone` (no such thing here). Ask as the person presses what needs it, never at the start.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![systemHas, systemAllowed, askSystem, normal](../controls/systemall-normal.png) | ![systemHas, systemAllowed, askSystem, touch screen](../controls/systemall-touch-screen.png) | ![systemHas, systemAllowed, askSystem, dark scheme](../controls/systemall-dark-scheme.png) |

```nim
if systemHas(sfNotify):
  label "This system shows notifications."
form 0:
  field "The camera:":
    case systemAllowed(spCamera)
    of paYes:
      statusPill "Allowed", stGood
    of paNone:
      statusPill "Not here", stNeutral
    of paNo:
      if link("Refused: open the settings"):
        discard openSettings("app")
    of paAsk:
      if link("Ask"):
        askSystem(spCamera)
row:
  label "On the app's icon:"
  if button("42 %"):
    iconProgress(0.42)
  if button("Done"):
    iconProgress(-1)
```

**API**

```nim
proc systemHas*(f: SystemFeature): bool
```

(0.99.47) The system the app runs on has this, as far as can be told without using it: a button
for it is shown where it is true. (What the user allows is another question: `systemAllowed`.)

```nim
template systemAllowed*(part: static SystemPart): PersonalAllowed
```

Whether the user lets the app use `part`: `paYes`, `paAsk` (not asked yet), `paNo` (asked, and
refused: only the system's settings change it, `openSettings("app")`), `paNone` (not here).
Quick: call it each frame.

```nim
template askSystem*(part: static SystemPart)
```

The system's own question for `part`, shown once; `systemAllowed` tells the answer in a later
frame. Ask as the person presses what needs it.

## takeLink, askUnlock, motion, pictureInPicture, the store

The device past the window (`retroui/device`): `takeLink` the link that opened the app (`retroapk --links:myapp`, `retroios --links`), `singleInstance` one copy at a time on desktops (another hands it what it was opened with), `registerLinks` on Linux and Windows; `askUnlock` and `unlockAnswer` the system's fingerprint, face or PIN sheet; `motion`, `shaken` and `glassTilt` the motion sensors; `pictureInPicture` (`retroapk --pip`); `dragToApps` and `droppedFromApps` drag and drop with the app beside it; `storeStart`, `storeProducts`, `storeBuy`, `storeEvent`, `storeFinish`, `storeOwned` purchases (Google Play's billing library the app brings, StoreKit). examples/androidapis.nim tries each.

*The sheets are the system's own: a fingerprint, a face, the PIN; the rest has no picture.*

```nim
if button("Show the &Secret"):
  discard askUnlock("To show the secret")
if unlockAnswer() == laOk:
  label "The secret: 42"
```

**API**

```nim
proc takeLink*(): string
```

A link the app was opened with -- or that came to it while it ran: a link of its scheme
tapped in a message, a web page, another app (`myapp://song/12`) --, each once, the oldest
first; "" when there is none. Ask each frame (it is cheap).

```nim
proc singleInstance*(id = ""): bool
```

Call it first thing on Linux, Windows or macOS: true when this is the only copy of the app
running (keep going); false when another one runs -- what this one was opened with (a link,
files) has been handed to it, and it is brought forward: quit then. Opening the app again
brings its window back instead of a second one, as the guide asks. True on phones (one copy
always). `id`: the app's own name for it (its data folder's). A first copy that takes
nothing within two seconds -- being killed, hung -- is not waited for: this one runs
(0.99).

```nim
proc registerLinks*(schemes: openArray[string]; app = ""): bool {.discardable.}
```

Makes this program the one the system opens links of these schemes with (`myapp`:
myapp://anything) -- on Linux a desktop entry and xdg-mime, on Windows the user's classes
in the registry. Once, at the first start, is enough. (Phones and Macs say it in the app's
bundle: `retroapk --links`, `retroios --links`, RETRO_LINKS for tools/macapp.sh.)

```nim
proc askUnlock*(reason: string; title = "Confirm it is you"): bool {.discardable.}
```

Asks the device's owner to prove it is them, with the system's own sheet -- a fingerprint, a
face, or the PIN or pattern of the screen lock -- before something private is shown or done
(`reason` says what: "To show your saved passwords"). `unlockAnswer` tells how it went.
On Android 9 and later it is the system's biometric sheet (the PIN beside the fingerprint
from Android 10), before that -- or with no fingerprint or face set up -- the screen lock's
page; on iOS and macOS the fingerprint or the face, with the passcode; on Windows 10 and 11
(0.99.11) Windows Hello's -- the face, the fingerprint or the PIN -- over the app's window;
on Linux (0.99.59) the desktop's window for the user's password or fingerprint (polkit; its
words are the package's, not `reason`); in a page the browser's, which makes a passkey the
first time and must be asked from a click.
False when it can't be asked here (no lock set, a Linux program run without its package):
offer the app's own password.

```nim
proc unlockAnswer*(): LockAnswer
```

What the screen lock asked by `askUnlock` said: `laAsking` while its sheet is up, then
`laOk` or `laFailed` (each frame until it is asked again).

```nim
proc canUnlock*(): bool
```

The device can ask its owner -- a screen lock is set (a fingerprint, a face, a PIN). On Linux
(0.99.59) the desktop asks for the user's password (polkit), for an app installed by its
package (`retrokit linux`'s .deb, .rpm); in a page (0.99.59) the browser asks for the
device's own unlock, over https.

```nim
proc startMotion*(): bool {.discardable.}
```

Turns the motion sensors on (they use a little power: turn them off with `stopMotion` when
the app no longer needs them); false when the device has none. A phone or tablet; 0.99.59: a
page on one (iOS asks the user, from a tap), and a laptop or tablet with Windows or Linux
that has an accelerometer.

```nim
proc motion*(): Motion
```

How the device is held and pushed now (`startMotion` first). `ok` false where there is no
way to tell (a desktop).

```nim
proc shaken*(): bool
```

The device was shaken since this was asked last -- shake to undo, as phones do (offer it
with a question: "Undo Typing?"). Turns the sensors on the first time.

```nim
proc pictureInPicture*(aspectW = 0; aspectH = 0): bool {.discardable.}
```

The app goes on in a small window over the others -- a video, a call, a timer keep showing
while the user is elsewhere (Android 7 and later, an APK made with `retroapk --pip`). False
where it can't: then `minimizeApp` is the nearest. `aspectW`:`aspectH` (0.99): its shape (a
film's 16:9; Android 8 and later). Windows, macOS and X11 (0.99.11): the app's window made a
quarter of the screen wide, without its frame, kept over the others in the screen's lower
right corner; dragged where the app has no control; a double click on it or Esc brings it
back as it was (`pipChanged`, `inPictureInPicture` as on Android). iOS 15 and later
(0.99.12): the system's small window showing the app's frames as drawn -- the middle of them
of the shape asked for, the window's own buttons (no time line) --, on in the background (on
the CPU there: the GPU's again as the app comes back). A page (0.99.59; Chrome, Edge,
Safari -- from a click): the browser's small window, its frames as drawn, on while its
tab is out of sight; closed by the user.

```nim
proc inPictureInPicture*(): bool
```

The app is in its small window over the others now: show its video alone, no controls.
(0.99.18, Android) The answer kept, asked of Java again when the system says the small window
came or went (its own notice), every 10 seconds besides -- a frame's ask was 0.7 to 2.7 ms of
Ramsa TV's player frames (0.99.34: once 12.7 on a TV box: every 2 seconds, as before, was
too often for a notice that comes anyway).

```nim
proc dragToApps*(paths: openArray[string]; text = ""): bool {.discardable.}
```

Starts dragging `paths` (files of the app's) or `text` out to another app -- the one beside it
in split screen, a small window --, from where the finger is (Android 7 and later; call it
when a drag starts: `lifted`). On desktops a drag of the kit's (`startDrag` with `files`)
already goes out of the window by itself; there (0.99.11) this is the system's drag of
`paths` too, while the button is down -- true when another app took them (no `text`). iOS
(0.99.12): the system lifts a drag itself, with its long press -- this offers what it lifts,
so call it as the finger comes down on what may be dragged (`pressed`), not at `lifted`.

```nim
proc droppedFromApps*(): AppDrop
```

What another app (beside it in split screen) dropped on this one this frame: files copied
in, or text. (Desktops' file managers: `droppedFiles`.) iOS (0.99.12): its files copied into
the app's temporary folder ("dropped"); taken once the app has asked for them a first time.

```nim
proc storeStart*(): StoreState {.discardable.}
```

Connects to the system's store (Google Play: the app brings the Play Billing library with
`retroapk --java`, the kit reaches it by name; the App Store: StoreKit). Ask again until
`ssReady`.

```nim
proc storeProducts*(ids: openArray[string]; subscriptions = false): bool {.discardable.}
```

Asks the store for the products `ids` (set up in its console): each comes as a `seProduct`
event, its price in the user's money.

```nim
proc storeBuy*(id: string): bool {.discardable.}
```

Opens the store's own sheet to buy the product `id` (asked with `storeProducts`); the
purchase comes as a `sePurchase` event.

```nim
proc storeEvent*(): StoreEvent
```

The next thing that came from the store (`seNone`: nothing): call it each frame while the
store is in use.

```nim
proc storeFinish*(p: Purchase; consumable: bool): bool {.discardable.}
```

Tells the store what was bought was given: `consumable` (coins, credits: bought again
later) or kept for good (a pro version). Unfinished purchases are refunded after a few days.

```nim
proc storeOwned*(subscriptions = false): bool {.discardable.}
```

Asks for what the user owns -- bought before, on another device --: each a `sePurchase`.

## keepState, restoreState, NIF, persistent collections

An app's state kept across its ends (`retroui/appstate`): `restoreState(name, default)` at the start, `keepState(name, v)` in the frame -- written as NIF when the app goes to the background or ends, so a phone that ended it meanwhile brings the user back where they were. `toNif`, `fromNif`, `saveNif`, `loadNif` (`retroui/nif`) write and read any value as NIF, Nim's own format. `PVec`, `PMap`, `PSet`, `Rope`, `PBox` (`retroui/persist`): collections whose versions share what they didn't change -- undo steps, last frame's list -- and `diff` finds what changed in a few steps.

*Saving and reading back have no picture.*

```nim
label "(nothing to see: the state is kept as NIF)"
```

**API**

```nim
template keepState*(name: string; v: untyped)
```

Keeps `v` as the state `name`: written as NIF as the app is paused or ends, when it changed
(`restoreState` reads it back). Call it every frame or once: `v` is read only then.

```nim
proc restoreState*[T](name: string; default: T): T
```

The state `name` as it was kept (`keepState`) when the app was paused or ended last;
`default` the first time, or when it can't be read -- and in a test's run (`setTestMode`,
`RETRO_TEST=1`: 0.99.32), which neither reads nor writes one.

```nim
proc writeStates*()
```

Writes every kept state that changed since it was written last (the kit does it as the app
is paused and as it ends; call it after a change that must not be lost).

```nim
proc forgetState*(name: string)
```

The state `name` no longer kept, its file removed (signed out, a fresh start).

```nim
proc toNif*[T](v: T; header = true): string
```

`v` as NIF text, headed by `(.nif27)` (`header`).

```nim
proc fromNif*[T](s: string; t: typedesc[T]): T
```

The value of type `T` NIF text `s` was made from (`toNif`); `NifError` when it can't be.

```nim
proc saveNif*[T](path: string; v: T)
```

Writes `v` to the file `path` as NIF: whole to a new file beside it, then put in its place --
a crash or a full disk leaves the old one as it was.

```nim
proc loadNif*[T](path: string; t: typedesc[T]; default: T = default(T)): T
```

The value kept in the NIF file `path` (`saveNif`); `default` when there is none, or it can't
be read (an older app's that no longer fits).

```nim
proc parseNif*(s: string): NifNode
```

The tree of NIF text `s` (its `(.nif27)` header and other directives skipped): the first
tree after them, or the one atom.

```nim
proc diff*[K, V](a, b: PMap[K, V]): seq[Change[K]]
```

What changed from `a` to `b`: the keys added, removed and those whose value changed. What the
two share -- all but what was changed since one was made from the other -- is skipped
without a look: a change of a few keys in a map of a million is found in a few steps.

```nim
proc diff*[K](a, b: PSet[K]): seq[Change[K]]
```

The keys added and removed from `a` to `b`.

```nim
proc vecBuilder*[T](cap = 0): VecBuilder[T]
```

A builder for a large vector made at once, without a vector made for each item.

```nim
proc mapBuilder*[K, V](): MapBuilder[K, V]
```

A builder for a map made at once.

## location, speak

Where the device is (`location`: `psWaiting` until the first fix, the user asked the first time; `stopLocation` when done) and words said aloud with the system's voice (`speak`, `stopSpeaking`, `speaking`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![location, speak, normal](../controls/location-normal.png) | ![location, speak, touch screen](../controls/location-touch-screen.png) | ![location, speak, dark scheme](../controls/location-dark-scheme.png) |

```nim
var sysPlace = false

row:
  if button("&Where am I?"):
    sysPlace = true
  if button("S&peak"):
    speak("Your order is ready")
  if button("Sto&p"):
    stopSpeaking()
if sysPlace:
  let p = location()
  label(case p.state
  of psOk:
    "At " & $p.lat & ", " & $p.lon
  of psWaiting:
    "Looking..."
  of psDenied:
    "The place was not allowed."
  of psNone:
    "No place on this device.")
```

**API**

```nim
proc location*(precise = false): Place
```

Where the device is: asked the first time (the user is asked to allow
it), then kept up to date while the app asks; `psWaiting` until the
first fix comes. `precise` asks for the GPS (more battery; a phone
outdoors) instead of the network's few hundred meters. Web pages
(served over https), Android (the APK needs
`retroapk --permission:ACCESS_COARSE_LOCATION`, or FINE for `precise`),
iOS and macOS (the app's Info.plist says why: `retroios` and `retrokit mac` write it,
`--usage:"place=..."` in your words), Termux (Termux:API), Windows (its location
service, which the user allows in Settings: 0.87), Linux with GeoClue's where-am-i
(0.87); `psNone` elsewhere.

```nim
proc stopLocation*()
```

Stops keeping the place up to date (the battery thanks you); the next
`location` starts again.

```nim
proc speak*(text: string; lang = ""; rate = 1.0): bool {.discardable.}
```

Says `text` aloud with the system's voice (`lang` "ar", "en-GB"...:
a voice of that language where there is one; `rate` 1 is normal, 0.5
slower, 2 faster). Speech that was going on carries on first. Web
pages, Android, iOS, macOS, Windows (its voices, through PowerShell),
Linux (speech-dispatcher's `spd-say`, or `espeak-ng`), Termux
(Termux:API). False where there is no voice.

```nim
proc stopSpeaking*()
```

Stops what `speak` is saying (and what it was going to say).

```nim
proc speaking*(): bool
```

`speak` is still saying something.

## deviceInfo, setOpenAtLogin

The device in one call (`deviceInfo`: its name, system, language, battery, dark look, network, cores), the app started with the computer (`setOpenAtLogin`: Windows' Run key, a launch agent, an autostart entry), `online`, `systemLanguage`, `battery`, `revealFile`.

*It shows the device it runs on.*

```nim
let d = deviceInfo()
factList({"Device": d.name, "System": d.system, "Language": d.language, "Network": (
  if d.online:
    "connected"
  else:
    "offline"
  )})
var atLogin = openAtLogin("Shop")
if toggle("Start with the &computer", atLogin):
  setOpenAtLogin(atLogin, "Shop")
```

**API**

```nim
proc deviceInfo*(): DeviceInfo
```

The device in one call (the battery and the dark look asked again
each time: cheap).

```nim
proc online*(): bool
```

The device has a network (as far as it can tell: a network can be
there and the internet not). True when it cannot tell. (0.99.35, Android: asked off the frame
every 5 seconds, the answer kept -- a download list asked it each second, a crossing into Java
each time on the frame)

```nim
proc systemLanguage*(): string
```

The user's language, as a tag: "en-US", "ar-OM", "fr".

```nim
proc battery*(): Battery
```

The battery: its charge in percent (-1 when unknown) and whether it
is charging (as far as the system tells).

```nim
proc revealFile*(path: string): bool {.discardable.}
```

Shows `path` in the system's file manager, selected (Explorer, the
Finder, the desktop's file manager); in a web page and on phones, the
file is handed over as `openFile` does.

```nim
proc setOpenAtLogin*(on: bool; app = ""; command = ""): bool {.discardable.}
```

Starts the app when the user logs in (`on`), or not any more. `app`
is its name ("Retro Mail"; the program's name when ""), `command` what
starts it (this program when ""). Windows (the Run key), macOS (a
launch agent), Linux and the BSDs (an autostart entry, freedesktop's).
False on phones and in web pages, where the system decides.

```nim
proc openAtLogin*(app = ""): bool
```

The app starts when the user logs in (`setOpenAtLogin`). Desktops.

## saveSecret, loadSecret

Small secrets -- a sign-in's tokens, an API's key -- kept where other users and programs cannot read them: DPAPI on Windows, the keychain on macOS, the desktop's keyring on Linux, a sealed file on phones, WebCrypto in a web page.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![saveSecret, loadSecret, normal](../controls/secrets-normal.png) | ![saveSecret, loadSecret, touch screen](../controls/secrets-touch-screen.png) | ![saveSecret, loadSecret, dark scheme](../controls/secrets-dark-scheme.png) |

```nim
var sysSaid = ""

row:
  if button("&Keep the key"):
    sysSaid = $saveSecret("Shop", "api key", "k-1042")
  if button("&Read it"):
    sysSaid = loadSecret("Shop", "api key")
  if button("&Forget it"):
    deleteSecret("Shop", "api key")
label sysSaid
```

## checkForUpdate, downloadUpdate, installUpdate

Updates inside the app: the update file you publish, its signature checked (Ed25519) with the public key built into the app, the file for this system downloaded and its SHA-256 checked, then installed (`restartApp`). `retrokit update-key` makes the key, `retrokit update-sign update.json` signs each release. It waits for the network: on a thread of its own, or at a moment the app may wait.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![checkForUpdate, downloadUpdate, installUpdate, normal](../controls/updates-normal.png) | ![checkForUpdate, downloadUpdate, installUpdate, touch screen](../controls/updates-touch-screen.png) | ![checkForUpdate, downloadUpdate, installUpdate, dark scheme](../controls/updates-dark-scheme.png) |

```nim
var updateSaid = ""

if button("Check for &updates"):
  let u = checkForUpdate("https://example.com/shop/update.json",
                         "01VFThQl2gEEkWYqnvsvw+bbRTD59hQ2SAdg6kBwDjU=", "1.2.0")
  if u.available:
    let file = downloadUpdate(u)
    if installUpdate(file):
      restartApp()
  else:
    updateSaid = if u.error.len > 0:
      u.error
    else:
      "This is the newest."
label updateSaid
```

## job, fetch: work off the screen's thread

Work that takes a while -- a download, a search, a file read, a sum -- on a worker thread, with what it came to handed back between frames (`retroui/jobs`): `value` once `done`, `error` when it `failed`, `progress` while it runs, `cancel` to stop it, `onDone` called on the screen's thread. `fetch` is a web request as a job. In a web page, without threads, a job runs between frames.

*A job is work, not a control: its progress shows in your own controls.*

```nim
var primes: Job[int]

if button("&Count the primes", enabled = primes == nil or primes.ended):
  primes = job(proc (c: JobCtl): int =
    for n in 2 ..< 1000000:
      if n mod 8192 == 0:
        c.progress(n / 1000000)
      var d = 2
      while d * d <= n and n mod d != 0:
        inc d
      if d * d > n:
        inc result)
if primes != nil:
  progress(primes.progress)
  if primes.done:
    label $primes.value & " primes"
```

**API**

```nim
proc progress*(value: float; w = 0; showText = true)
```

A progress bar, `value` from 0.0 to 1.0, with the percentage.

```nim
proc failed*(c: PictureCache; path: string; stamp = 0'i64): bool
```

The picture could not be decoded (show an icon instead).

```nim
proc error*(t: TextFile): string
```

Why the file could be read no further ("": it could).

```nim
proc error*(h: HexFile): string
```

Why the file could be read no further ("": it could).

```nim
proc cancel*(j: FileJob)
```

Stops the job; a half-copied file is removed.

## trayIcon

The app's icon where the system keeps icons of running programs, with a tip and a menu (Qt's QSystemTrayIcon): the notification area on Windows, the status area on Linux (StatusNotifierItem: KDE, XFCE, Cinnamon, GNOME with the AppIndicator extension), the menu bar on macOS. Call it every frame while it should be there; `clicked` is a click on it, `picked` the menu item chosen (`retroui/tray`).

*The system draws it, outside the app.*

```nim
const
  timerIcon = staticRead("../examples/assets/gallery-icon.png")
var trayTimer = "4 minutes left"

let t = trayIcon(timerIcon, "Timer: " & trayTimer,
                 ["&Show", "&Pause", "-", "E&xit"])
if t.clicked or t.picked == 0:
  discard
```

---

[The guide](../controls.md) · Before: [Sound and video](sound-and-video.md) · Next: [Looks](looks.md)
