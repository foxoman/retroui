# The Android audit (0.95)

The kit reviewed against Google's Android skills (github.com/android/skills, Apache-2.0: read for
their rules, nothing copied) -- edge-to-edge, Back as Android says it now (navigation-event),
adaptive apps (large screens, a desktop's mouse and keys, foldables), the three security skills
(intents, permissions, JNI), ANRs, an iOS app brought to Android, Google Play's policies --, and
against what Android 16 changes for an app made for it. Most of the skills are written for
Jetpack Compose; the kit draws its own controls in a NativeActivity, so what I took from each is
its rule, applied to the kit's Java (`tools/android`), its glue (`android_glue.c`, uirelays) and
its APK builder (`retroapk`). With it, the system's text size on every system, as iOS has it.

## Summary

Before 0.95: **Needs work** -- APKs made for Android 15, which Google Play no longer takes;
raising that alone would have broken Back on Android 16 in every kit app (the key is no longer
sent); and any app on the phone could start a kit app with `RETRO_DRIVE` and drive it.
After it: **Good** -- nothing Critical or High left that could be tried here. What wants a phone
to be tried is listed at the end.

## How it was checked

- **Read**: every Java file the APK carries (`tools/android`), uirelays' Android glue and driver,
  the manifest `retroapk` writes, against each skill's rules and Android 16's behavior changes.
- **Tried**: `tests/test_androidaudit.nim` (34 checks, on the sources); `tests/test_systemtext.nim`
  (20 checks: the desktops' fonts, the user's step, Appearance); `tests/test_apk.nim` (the Java
  made into every APK again); an APK built and read back (made for API 36, the new Java in it).
  Not on a phone: see the end.

## Critical

### Android 16, Google Play's floor

- **What**: `retroapk` made APKs for API 35. Google Play asks new apps and updates to target
  Android 16 (API 36) from August 31, 2026 (an extension ran to November 1).
- **Why**: Play's target API level; each Android's changes for the apps made for it.
- **Fix**: `--target-sdk` 36 by default. What Android 16 changes for such an app, one by one:
  edge-to-edge can no longer be turned off (the kit already draws under the bars and is told where
  they are); Back is no longer a key (below); a screen 600 dp wide or more turns and sizes the app
  as the person holds it, whatever the app asked (the kit's layouts follow every size;
  `--orientation` is a phone's now); `elegantTextHeight` is gone (the kit draws its own text);
  `scheduleAtFixedRate`, the health permissions (not used); the safer intents and the local
  network permission (Android 16 asks for neither yet: an app that reaches devices on the network,
  casting say, will ask for `NEARBY_WIFI_DEVICES` when Android does).
- **Tested**: `test_androidaudit`; an APK built (target 36).

### Back on Android 16

- **What**: Android 16 doesn't send the Back key to an app made for it: the system calls the
  app's Back listener (`OnBackInvokedCallback`), and without one Back leaves the app. The kit took
  Back as a key -- menus, dialogs, pages, the app's own `backPressed` --: made for Android 16 as it
  was, every kit app would have closed on Back from wherever it was.
- **Why**: navigation-event -- move to the Back APIs Android has; opting out is temporary.
- **Fix**: the activity listens for Back as Android 13 on says it, and gives it to the app as the
  key always came; so do a web page's window (its page before, or out to the app) and a video's
  full screen, windows of their own. Where the key still comes -- Android 13 to 15, an APK made for
  an older Android -- the listeners are never called: nothing comes twice. uirelays' own activity
  has it too.
- **0.99.54**: the manifest says so from Android 13 on (`enableOnBackInvokedCallback`): the listener there too, not the key.
  The system's preview of going home is the app's to ask for (`setBackPreview`): the kit tells the system after each frame
  whether anything in the app would take Back, and Android leaves the app itself where nothing would. Off until asked for: Back
  then ends the app, as it always did.
- **Not done**: the preview of the page under the one going back (the kit's sheets and drawers follow the finger; a
  `PageStack`'s page slides once it is let go).
- **Tested**: `test_androidaudit` (the sources), `test_v09954` (who has Back); in Android 14's emulator: Back to the page before, then
  to the home screen, the app in the background and opened again as it was (`tests/android/auditcheck.nim`, its last phase).

### Any app could drive a kit app

- **What**: the app's activity is the launcher's, so any app may start it; it took every
  `RETRO_` setting from its start into its environment. Another app could start a kit app with
  `RETRO_DRIVE=7000` and drive it on 127.0.0.1 -- read its screen's words, press its buttons,
  type --, or give it `RETRO_SCRIPT`, `RETRO_HTTP_CURL_COMMAND`, `RETRO_SECRETS_DIR`.
- **Why**: intent security -- check every extra that comes in; an exported component is not safe
  because it checks things inside.
- **Fix**: an APK made without `--debuggable` takes only the settings of its look from its start:
  `RETRO_THEME`, `LOOK`, `SCALE`, `ZOOM`, `TEXT`, `LANG`, `CONTROLS`, `TOUCH`, `FRAME`,
  `CAPTION`, `STATS`, `SYSTEM_DARK`, `SYSTEM_CONTRAST`. To drive an APK, build
  it with `--debuggable`.
- **Tested**: `test_androidaudit` (ten that never come from another app, four that do).

## Improvements

### High -- a notification's buttons pressed by another app

- **What**: a notification's buttons and the home-screen widget's open the app with the action in
  their intent. Any app could start the app with that extra and "press" one -- a mail's Delete.
- **Fix**: the app's own key -- random, made once, kept in its private settings -- in each button's
  intent (they stay immutable and name the app); an action without it is not taken. A notification
  posted before the update loses its buttons once.
- **Tested**: `test_androidaudit`.

### High -- a camera's cutout

- **What**: Android 15 lays every app made for it under the camera's cutout. The kit took the
  bars' margins alone, so a phone held sideways could have its camera over the app's side.
- **Why**: edge-to-edge -- keep what matters inside the safe area: the bars, the cutout, the
  keyboard.
- **Fix**: the cutout's safe margins (Android 9 on) taken over the bars', side by side.
- **Tested**: the sources; a phone sideways: not tried here.

### High -- Android's text size

- **What**: Android's font size was taken as a plain factor on the kit's own 15: at the standard
  size the kit's text was smaller than Android's own apps' (16 sp -- Material's body, its lists'
  rows and its text fields'), and from Android 14 the larger sizes grow less (so the text doesn't
  outgrow the screen) -- the kit's grew straight on.
- **Fix**: the size of Android's 16 sp asked of the system at the person's size, over the kit's
  15: 107 % at the standard size, and the larger sizes as Android's own text has them. The same on
  every system below.
- **Tested**: `test_androidaudit`; the sizes on a phone: not tried here.

### High -- a view laid into the window was not there for TalkBack (0.99.57, from Qaws)

- **What**: a web page, a film or a map an app shows could not be reached with TalkBack: the window's
  answer named the kit's own controls and no other view.
- **Why**: accessibility -- all of the screen can be explored and read.
- **Fix**: each view laid into the window is a child of the kit's node for it, told anew as views come
  and go; a finger exploring over one is handed to it. A sheet of the app's own over the page is a dialog
  to it.
- **Tested**: `tests/android/devicecheck.sh`'s reader phase: a page's button and the kit's in one tree. A small
  screen reader of the test's own on Android 8 (0.99.58: there a view of its own answers for the window, for before
  Android 10 what is in the one that answers was never found), 11 and 16, a finger over each: both said. TalkBack itself: not tried here.

### High -- a keyboard's keys were silent to TalkBack (0.99.58, from Naqra)

- **What**: an app that is a keyboard (`--ime`) told a screen reader nothing of its keys: who does not see the screen
  could not type with it, nor the phone's password after a restart.
- **Why**: accessibility -- every control named, and a keyboard typed on by touch and lift.
- **Fix**: its window answers as an app's does; its buttons are told as keys of a keyboard (`isTextEntryKey`; before Android 10
  by the mark AndroidX leaves for TalkBack), so the one the finger is lifted from is typed; a held key's more by a long press.
- **Tested**: `tests/android/keyscheck.sh` on Android 8 and 16, a small screen reader's finger over the keys, on the lock screen
  too; `tests/android_input`, `tests/android_mock`. TalkBack itself, on a phone: not tried here.

### High -- one Back of Android's was the app's too (0.99.57)

- **What**: on Android 16, Back at an app's first page went to Android, and the app heard of it as well.
- **Fix**: the key that follows a Back left to Android is not the app's.
- **Tested**: `tests/android_mock`; the audit in GitHub's emulators.

### Medium -- the mouse's pointer

- **What**: with a mouse or a touchpad -- a tablet's keyboard cover, DeX, Android's desktop
  windows -- the pointer stayed an arrow over text, links and sizing edges.
- **Why**: adaptive -- a desktop's experience: pointers, keys, tips.
- **Fix**: the kit's pointer given to the activity (Android 7 on) -- on a touch screen too, while
  a mouse is over the window --; a mouse's moves go through the window's views too, as Android
  shows the pointer of the view under it. A finger's (a screen reader exploring) stayed the app's
  alone until 0.99.57 (above).
- **Tested**: the sources; with a mouse: not tried here.

### Low -- left as they are

- The media buttons' receiver before Android 13 can be sent to by any app (play, pause, next): a
  signature permission would cost more than that.
- The kit's file provider grants a file, not a folder: only the files the app hands out, read
  only, to the app it hands them to.
- Android's keyboard shortcuts list (Meta+/) doesn't list the app's: holding Ctrl shows the kit's
  own sheet of every menu's keys.
- Foldables (0.99.44, 0.99.56): the fold's place, how the phone is held, the hinge's angle and the outer screen are read
  (`foldState`, `hingeAngle`, `outerScreen`), and what crosses the fold keeps to one side of it. Tried on a made-up Android
  (tests/android_input) and on Android 16's emulator as a phone that folds (`tests/android/foldcheck.sh`), not on a real one.

## The system's text size, everywhere

As iOS does it: the text starts at the size the person chose for every app, and the app lets them
make it larger or smaller from there.

| System | What is read | Its text at the standard size | The kit's scale |
|---|---|---|---|
| iOS, iPadOS | the text size (Dynamic Type) | body 17 pt | 113 % |
| Android | the font size: 16 sp, asked of the system | 16 sp | 107 % |
| macOS | the system font's size | 13 pt | 108 % |
| Windows | Text size (Accessibility), on 9 pt | 9 pt (12 px) | 100 % |
| GNOME, Budgie, Unity, Pantheon | the interface font times Text scaling | 11 pt (14.7 px) | 122 % |
| Cinnamon | its interface font times its scaling | 9 to 11 pt | 100 to 122 % |
| KDE | the General font (kdeglobals) | 10 pt | 111 % |
| Xfce, MATE | the interface font (xsettings, MATE's) | 10 pt | 111 % |
| a web page, another desktop | nothing to read | -- | 100 % |

- The controls grow with the text (`fitMetrics`): rows, buttons, fields.
- In Appearance, Size of the text: "System" at the system's size, A- and A+ ten percent
  smaller or larger, A back to the system's. The user's step is what's kept (`look.textstep`), so
  when the system's size changes -- read every ten seconds while the app runs -- the text follows
  it, still that much larger or smaller. A size chosen in 0.94 stays, unless it was the old 100.
- Tests and the guide's pictures (`-d:retroNoSystemFont`), and a program drawn without a window,
  stay at 100 %: the same pictures on every computer.

## What works -- keep it

- Edge-to-edge since before Android asked: the app draws under the status and navigation bars and
  is told where they and the keyboard are; the bars' icons dark or light to stay seen.
- The keyboard resizes the window (`adjustResize`), and the field typed in stays in view. It is there or
  away as it was when one comes back to the app (`stateUnchanged`, 0.99.52): a large screen opened it by itself.
- One activity that keeps itself through every change -- turning, sizing, folding, a language, a
  font size, dark mode --: nothing to save and bring back, no state lost.
- A window the user sizes (split screen, a free window, DeX), with a phone's layout in a small
  one; lists and grids by the room there is (`sizeClass`, `listDetail`).
- Every pending intent immutable and naming the app; the file provider not exported; the
  background job and the media sessions' listener bound by the system alone.
- The glue makes Java's strings from UTF-8 itself (never `NewStringUTF` with what came from
  outside); no secrets in the native library.
- The app's frames on their own thread: the UI thread waits for it only while the window comes and
  goes, as Android's own glue does.
- Permissions asked when first used, and only the ones the app's code needs (`retroapk`).

## Not tested

- Back on a phone (the gesture and the button; a web page; a video full screen), Android 13 to 16: tried in
  the emulators alone.
- A phone held sideways with a camera at its side.
- The text at Android's largest sizes.
- A mouse's pointer on a tablet and in DeX.

**Tried in CI** (0.99.34): `tests/android/auditcheck.nim`, run by `tests/android/emulator.sh` on
the emulators of APIs 30, 35 and 36 (`auditcheck.sh`): a web page's keys and its text reaching
the app; Back closing a dialog and leaving the app (API 36: through `OnBackInvokedCallback`);
`font_scale` 1.3 making the text larger, no more than 1.31 times; a display cutout emulated and
the screen turned, the safe area at the side (skipped where the emulator has no overlay or does
not turn); a mouse's tap on a text box asking for the I-beam. What an emulator is not: a real
phone's gesture bar, a camera at the side, DeX.

(0.99.63) Four more there: a closed app woken by its alarm, its work held with the screen's window away and the
processor kept awake for as long (`wakecheck.sh`); a file picked in the phone's own picker by an app that may not
ask for the user's files (`pickcheck.sh`); the GPU lost in front and in the background, and a window the processor has
made anew for it (`gpucheck.sh`); live video decoded by the system, H.264 and H.265 (`livecheck.sh`).

## Checks to run again

```sh
nim c -r tests/test_androidaudit.nim
nim c -r tests/test_systemtext.nim
nim c -r tests/test_apk.nim
sh tests/android/auditcheck.sh          # on a running emulator or phone (adb)
sh tests/android/wakecheck.sh           # the app closed and woken at a time
sh tests/android/pickcheck.sh           # a file picked in the phone's own picker (an emulator)
sh tests/android/gpucheck.sh            # the GPU lost and back
sh tests/android/livecheck.sh           # live video from packets
sh tests/android/foldcheck.sh           # on an emulator that folds (a Pixel Fold's)
sh tests/android/keyscheck.sh           # a keyboard app: typed on, turned, read, on the lock screen (an emulator)
```
