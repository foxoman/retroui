# What changed for app writers

The skill's own notes, release by release, newest first: what to call now, what to stop doing.
The whole list of every change is the kit's CHANGELOG.md.

## 0.99.63 (144 Hz, live video, the app woken at a time, two fingers turned)

- **Move by time**: on a computer `wakeIn(16)` is the screen's next refresh now, 7 ms at 144 Hz. What moves so much a frame goes twice as fast there: move by `ui.now`, or by
  `ui.nowFine` (parts of a millisecond, evened out) for what moves a few pixels a frame. `motion`, `sprung`, `animated`, scrolling: nothing to do.
- **`retroui/livevideo`** for H.264 or H.265 from a socket -- a remote desktop, a network camera --: `openLiveVideo(lcH264)`, `feed(packet)` from any thread, `liveView(v)` in the
  window, `onNeedKey`, `waitForKey` after a lost packet. Drop an ffmpeg process or a `MediaCodec` of your own. Ask `liveVideoReady(lcH265)` before H.265.
- **`ui.turn`**: how far two fingers turned, radians, 0 for a plain pinch. Keep the angle the thing had when the pinch began and add it. Touch pads pinch on computers too.
- **`onAppWoken(work)` before `app`, `wakeAppAt(time, tag)`**: work at a time with the app closed (a recording, a sync). It runs on a thread with no window: no `ui`, no controls.
- **`keepRunning` and `holdWork`** hold the processor and the Wi-Fi: drop a wake lock of your own.
- **An Android app without `--storage`** has the phone's own picker in `filePicker` and `fileDialog`: drop `systemFiles(true)`, "Allow..." screens, and a `wakeIn` while a picker is open.
  `canAskStorage()` tells. Ask for all files only in a file manager.
- **retro_exoplayer 0.8**: `ev.pausedBy`.
- **After a GPU loss an Android app is fast again by itself**, and one in the background does not end: drop a restart of the activity or of the app that was there for it.
- **`videoSizeFor(w, h)`** before `beginVideo(path, w, h, fps)`: a size the device takes. Drop a loop that tried smaller ones.
- `droppedFromApps()` wakes the app: no `wakeIn` for it. `manifest.txt`: `android:label="Two words"`.
- **A web page** has two fingers, the clipboard's HTML and `openMicrophone`.
- **The AppImage's name has its version**: `Notes-1.2-x86_64.AppImage`; change a script that looked for it.

## 0.99.62 (looks gone over, sound and camera as they come, fonts of a part, Linux packages that start)

- **Every look**: `toast`, `showSnackbar`, `breadcrumb`, dialogs and icons are the look's own in the newer looks. Drop a toast, a dimmed back behind a
  dialog or an icon set of your own that was there for it. Icons are lines of one color in all looks but Classic: `setIconStyle(isPixel)` for the
  sixteen colors.
- **A pan or a pinch over what floats**: in a control of your own ask `panIn(r)` and `pinchIn(r)` where you read `ui.panX` or `ui.pinch`; drop a flag that stopped
  a map while a card was open.
- **Fingers and keys**: `ui.fingers`, `ui.pinchFrom`; `ui.modKey`, `ui.modKeyUp`, `ui.modKeysHeld` for a modifier alone; `ui.textInput` comes in its key's frame.
- **`editArea(s, h = dp(240), style = style(size = 1.2))`**; `editLetterAt`, `editLetterPlace`, `editSelection`, `selectInEdit`.
- **A font for a part of the text**: `appFont("name", bytes)`, `style(font = n)`; the whole interface's is still `setUiFont`.
- **`getClipboardHtml`, `putClipboardHtml(html, text)`**, **`setWindowSize(w, h)`**, **`videoPicture(key)`**.
- **`retroui/soundstream`**: `openMicrophone`, `openSpeaker`, samples as they come; **`cameraStream(key, onPicture = ...)`**. Close them: an open one keeps the
  microphone's sign lit.
- **Long GIF, WebP, PNG that moves**: `openAnimated(data)` and `animation(a)`, the memory of two pictures. Scanned PDF and TIFF pages read by themselves.
- **Downloads and recordings with the app away**: `dl.keepRunning()`, `rec.keepRunning(title, file)`, `holdWork`/`dropWork` (`retroui/workservice`). Drop a service of your own for it.
- **`httpRequest(onChunk = ...)`**: a 200 with `error` set was cut half way, on every system. `maxBytes` for an address that may never end.
- **retro_exoplayer 0.7** takes the sound's focus, pauses when headphones are pulled out and plays on with the app away: drop `javaReceive` of `AUDIO_BECOMING_NOISY`.
- **Try what Android does, on any system**: `RETRO_SCRIPT="lowmemory:critical;gpulost;background:5;size:892x412"` with `RETRO_SNAPSHOT`, in the app's CI too.
- **Linux releases**: `retrokit linux app.nim --appimage` (`pip install ziglang`), not `nim c` and then the packer: GitHub's ubuntu-latest makes programs for
  processors since 2013 and the newest glibc alone. The packer warns when it is given one.

## 0.99.61 (a page's own name, pictures of a part, guards, a keyboard tried)

- **Write as the app's developer**: comments, changelog, commit messages and log lines in the developer's own voice, never an assistant's. SKILL.md, rule 13.
- **`webDesktopMode(key)`, `webUserAgent(key, name)`** work before the page's first `webView`, on every system's engine, and with no trace of the app's package on
  Android: drop Java or a script of your own that did it. The same call in every frame is fine. `ev.hidden`: the page is not on the screen.
- **`webRun` on a page scrolled away** answers. Drop a scroll back that was there for it.
- **`webDefaultAgent()`**: the system engine's name, no page opened. **`webRead(..., agent = "MyApp/1.0 (+https://...)")`**: say who reads. A site that turns
  automatic readers away is asked for leave, or left alone.
- **`pictureOnGpu(body, area = r, scale = 0.5)`**: a part of the window, smaller: the page behind, one that moves, a cover. `drawBitmapMesh`'s `tex` counts in
  the picture's own pixels, `b.w` x `b.h`. **`gpuKeep(b)`** for one made ahead and not drawn yet; `gpuKeep(b, false)` or `gpuLetGo(b)` after. `gpuHolds(b)` false: make it
  again, a kept one too.
- **A release APK has guards** in its native code (stack protector; on arm64 signed returns and marked landings), 30 KB. Nothing to do. C of your own in it is built with
  them; a library made elsewhere without the marks turns the landings off, no more. `--no-harden` without.
- **A keyboard app or boxes on Android**: build again; TalkBack says what is typed, letter by letter.
- **An app that ends by an error** keeps its `keepState` states and runs its exit procs: drop a `try` round the whole app that was there for it. On a computer
  `keepState` and `openDownloads` have a folder of the app's own (`ownDataDir()`); `dataDir("")` is the folder of all apps there.
- **`startThread(t, work, wait = false)`** in what draws or takes input: false at once where the system has no thread; ask again later.
- **Try it**: `RETRO_KEYBOARD=300`, `simulateKeyboard(300)`; `type:\ x\ ` in a script; `retrokit drive PORT frames | report | memory`.

## 0.99.60 (any call of the system's by name, right to left, themes that reach further)

- **Anything the kit has no call for**: `import retroui/anyapi`. `busGet`, `busCall`, `busSet`, `busListen` (Linux, D-Bus), `comObject` with `comCall`, `comGet`,
  `comSet`, `comItems`, and `wmi`, `registryGet` (Windows), `jsGet`, `jsCall`, `jsSet`, `jsAsk`, `jsListen` (a page), `javaListener`, `javaReceive` (Android, what
  Java calls back), `appleListen` (macOS, iOS). JSON comes back, null where there is none, `apiError()` says why. Drop a `dbus-send`, `powershell` or
  `reg query` run through `osproc`, and Java written only to be a listener.
- **Right to left, turn nothing by hand**: shelves, side menu, pages, `visibleCells`, `nodeRect` and `nodeAt` are right by themselves now; drop an
  `if ui.rtl` round them. In a control of your own: `wayKey()` for the arrow keys (not in a text box), `inWay(glyph)` for an arrow drawn as a letter.
- **A theme reaches all of it**: `badge`, `badgeDot` and the bars' counts take `Theme.bad`; `chartPalette`, `codeColors` for every chart and code box;
  `schemeOr(ui.theme.bad, myRed)`, `badgeColor()`, `badgeInk()` in your own. An error is written in `readsHere(badColor())`, never in a fixed dark red.
- **Card or processor**: leave `gpu` alone. On Linux the kit finds the faster by itself; `RETRO_GPU_WATCH=0` to measure one.
- A picture drawn smaller is smooth by the processor too: drop a copy made smaller only for that.

## 0.99.59 (more systems, a system that says no, faster Arabic)

- **`share` always answers**: the kit's own sheet where the system has none (Linux, Firefox). A fallback of yours (`if not share(...): putClipboardText(...)`)
  may go or stay. On Android all of `files` go, with the text.
- **`askUnlock` on Linux and in pages**: Linux for an app from its package (`retrokit linux`), pages over https and from a click. `canUnlock` says
  where; keep the app's own password for the rest.
- **`motion`, `shaken`, `startSensor`** on Windows, Linux (`startSensor`), and `motion` in pages, where the machine has the sensor. `startMotion()` false: none.
- **A page** has `retroui/timezones`, `notificationActions`, `cameraCaps` and what goes with it, `iconProgress`, `pictureInPicture` (from a click). Drop a table of
  zones or a script of your own that did it.
- **`--opens:TYPES` everywhere** (it was `retroapk`'s alone), `--share-target` for `retrokit web`: an iOS or web app that never asked `sharedIn()` starts to,
  each frame.
- **Save a user's file with `writeWhole(path, data)`**, not `writeFile`: whole or not at all, and `IOError` on a full disk, where `writeFile` leaves an empty
  file and says nothing. `sync = false` for what is saved often. `saveSettings` returns false now when there is no room: say it. `moveFully`, `copyFully` for
  files that go to another disk (`moveFile` deletes the original after a short copy).
- **A thread of your own**: `startThread(t, work, arg)` (`retroui/threadstart`) says false where `createThread` ends the app; `joinStarted(t)` waits
  for one that may never have begun.
- **A slow proc with a proc or a closure inside it** that reads a big parameter: `let data {.cursor.} = data` as its first line (when the closure ends before the
  proc does). `python3 tools/closurecopies.py app.nim` in the kit's repository names them.
- **Files the app brings**: `--files:DIR` with every packager, `mapAsset("words.db")` (`retroui/mapfile`) to read one anywhere; `retroapk
  --store:"*.pack"` for what is read in place. Drop Java of your own that opened assets, and a pack scrambled so it would not shrink.
- **Scrolling** by the screen's pixels: drop a `zoom = 2` with half the scale that did it. A view of your own: `beginFine(0, scrollFine(id, v))`, `endFine()`,
  `staysPut: ...` for its head, `inScroller(true)` / `(false)` round its content.
- **Right to left, a number of `drawTabular`, `statTile`, `progress`, `ringProgress` or `quantity`** reads 86% again, not %68: drop what went round it. Digits
  or letters you draw one at a time: from the other end where `mirrorsNow()`. `otpEdit`, `codeInput`, `timePicker`, `timeWheels` and `clockFace` read
  right there too.
- **`hit.down` of a finger's press in a view that scrolls comes 90 ms later** (`pressShowMs`; 0 as before). `ui.pressed` is at once, as it was.
- **Vulkan on Android**: drop a `setVulkanIncremental(false)` that was there against lists that flicker.
- **A live search**: `searchBox(query)`, then `withWord(query)` for what to look for (the word a phone's keyboard still holds with it). Drop code of your own that
  put `ui.composing` in. After you set a text box's text yourself: `keyboardForget()`.
- **The busy box**: `setBusyBoxShows(bbNamed)` or `bbNever` where it flashed; drop a `busyHook` of your own.
- **Your own emoji**: `setEmojiPainter(p)`, not `gfx.emojiDrawn` with `setColorEmoji(false)`, `(true)` after it. `systemEmoji(cluster, size)`: the system's.
- **Android**: build again with this `retroapk`: a field focused as the app opens brings up the keyboard.

## 0.99.58 (keyboards read by TalkBack, names by language)

- **A keyboard app** (`retroui/ime`): build it again and TalkBack reads its buttons and types by touch and lift. A key you draw and follow with `imeFingers`
  needs `accessNode(arButton, "a", id = id, r = r)` in each frame, `states = {asExpandable}` when holding it does more. Do not blank the names in a password box.
- **The app's name by language**: `retroapk --name:Naqra --name:ar:"نقرة"`. Drop a `strings.xml` or a manifest of your own that did it.
- **Web pages and 32-bit phones**: build again. `memo` and `keptText` with a fraction among what they are told changed too late there. A key of your own
  made of floats: `hashOf(x)`, not `hash(x)`.
- **C code of your own on Android** may link `-lEGL -lGLESv2 -lGLESv3 -lOpenSLES -lz -lvulkan -ljnigraphics -lmediandk` without the NDK, `-laaudio
  -lnativewindow` with `--min-sdk:26`.

## 0.99.57 (the CPU's drawing faster, closed web pages let go of)

- Nothing to change in an app. Build it again.
- **Apps with GeckoView** (`retro_geckoview` 0.5): a closed page stays in memory no more, 0.3 MB each. The engine's own script is mended as
  `retroapk` makes the APK; drop a script of your own that did it, and any code that let go of delegates after `webClose`.
- **Android, screen readers**: a view your glue lays into the window (`RetroGlue.view`, `glueView`, `videoView`) is found by TalkBack. Drop a node of
  your own that stood for it.
- `editArea(log, lines = -1, readOnly = true)`: a finger scrolls it and no keyboard comes up. No page of labels in its place.
- `gpuAtlasSides()` beside `gpuAtlasMost`: how big the GPU's textures of letters are now.
- **`retroapk`** no longer takes the NDK because it is there: Clang with lld and its own files first. An app with C++ or another library of
  Android's is built with the NDK by itself (packaging.md).
- `retrokit fast app.nim` (or `nimble fast` in an app made by `retrokit new`) for the build you ship: a quarter faster frames.

## 0.99.56 (phones that fold, Xcode 27, the GPU's memory)

- **Android 16**: build your app again. One press of the Back button was two there: a dialog and the app closed together.
- **Foldables, Android and iOS 27.1**: nothing to do for split views, `listDetail`, dialogs, sheets, menus, lists, `videoView`. Of your own:
  `foldState()`, `foldHalves()`, `foldHalf(x, y)`; `popupRoom(by)` for a menu or a card (not `ui.h`); `aboveFold(r)` / `belowFold(r)` for a player;
  `foldColumns(w)` for two columns. Drop code that moved a split's `pos` back after the fold.
- `hingeAngle()` for an effect that follows the hand, never for a layout. `isFoldable()`, `cameraHoles()`, `outerScreen()`.
- Try it: `RETRO_FOLD=tabletop:400:20 ./app`, `simulateFold("book:600")` in a test.
- **iOS**: build again with this release before Xcode 27 does: an app of an older one is stopped at its start. An Info.plist of your own needs
  `UIApplicationSceneManifest` (packaging.md).
- `gpuAtlasMost = (2048, 1024)` before `app`: an app with full pages of ink or many big shapes on a big screen, 24 MB less of the GPU's memory.
  Not for a list or a form: they never fill what they start with.
- **Android**: ask `systemDarkMode()`, `systemLanguage()`, `battery()` in each frame if you like: they are kept. Drop a
  `ComponentCallbacks` or a cache of your own round them. `javaCall` and its like find a method once.

## 0.99.55 (one name for one thing, before 1.0)

`retrokit check app.nim --fix` writes all of these; the old ones build with a warning until 1.0.

- `toolButton`, `link`, `field`: `label =`, not `caption =`. `msgBox(open, title, message)`: `message =`, not `msg =`.
  A call that names nothing is as it was.
- `uiLanguage()`, not `uiLanguageCode()`. `hideToast()`, not `dismissToast()`. `launchApp(app)` opens an installed app: `openApp` is a
  window's.
- `videoView`, `glueView`, `retro_exoplayer`'s `streamView`: no `under =`. What is drawn after them is on them, on Android as elsewhere.
  `webView(under = true)` stays.
- A call listed in `docs/api-own.txt` is the kit's own: nothing is promised of it. Look for one the docs name.
- Stable now: `glue` and packages, `dock`, `retrokit run --hot`, `retrokit tiny`.

## 0.99.54 (every place a pen was at, Sinhala to Javanese, pictures in an app's own threads)

- **A stroke**: draw through `pointerPath()` -- every place since the last frame, with `pressure`, `tilt`, `azimuth`, `us` --, not from the last
  `ui.mx` to this one. Drop a smoothing that hid the corners of a quick stroke. `ui.penButton`: the pen's side button held.
- **Threads**: `addFile`, `encodePng`, `encodeJpeg`, `decodeJpeg`, `loadPicture`, `pictureFromBytes`, `parseMime`, `parallelFor` are called from a
  `{.gcsafe.}` proc as they are; drop a `{.cast(gcsafe).}` round them.
- `setBackPreview()`: Android 14's preview of the home screen. The app is not ended by Back then: save as you go (`keepState`), not after
  `app`'s loop.
- A keyboard app is for Android 8 on. `imeField().name`: a person's name is wanted: capitals, no correction.
- `retroapk --backup:off`, `--backup-not:keys/`: what Google's copy leaves out; drop `getNoBackupFilesDir` code of your own.
- `networkDisk(path)`: a share, a folder a program makes up. List and ask it on threads (`folderAsync`, `later`); `FolderModel.search`
  and `TrashList` do so themselves. `later(akTrash, "")` with `trashFromText`: the trash without a wait.
- Sinhala, Tibetan, Javanese, Balinese and their like are shaped in a font that has them.
- An app from an older 0.99: docs/moving-to-1.0.md, `retrokit check app.nim --fix`.

## 0.99.53 (bars that leave the keyboard, dialogs on tablets, pictures of the GPU's everywhere)

- **A tablet's dialogs are boxes over the app**, a phone's pages of it. `dialogPages = dpPages` for pages on a tablet too.
- **A bar over a web page or beside a text box** -- Copy, Bold, Translate, a find bar's arrows --: `keepsKeys: ...` round it.
  Drop code of your own that gives the focus back.
- **A press held on a button** presses it as it is let go of. Drop "clicked or held" of your own; on a control of your own
  `interact(id, r, holdToo = true)` -- not where a long press does something else.
- `if pressedBeside(card): open = false`: a press on a web page or a video under the app counts too. What floats (`beginFloating`)
  takes the presses on all of its place: drop the clear button under it.
- `popupFoot()`: how far down a card of your own may reach, above the keyboard. The kit's menus, lists and dialogs do so.
- `button("Open", w = -1)`: the rest of the line.
- **`pictureOnGpu` works wherever the GPU draws** (Metal, Direct3D, WebGPU, WebGL, OpenGL ES 2 as well). `nil` still means the
  processor draws, or the first frame of a new size: `pictureOf` then.
- **`fullScreenWindow(true)` in a browser**: call it as a press is answered. Read `windowFullScreen()` each frame: the user may leave.
- `fileDialog`, `filePicker` with patterns: the phone's own picker shows those kinds.
- `retroapk --java:DIR`'s `manifest.txt`: Android's words (`android:launchMode=singleTop`, `a|b`), and `application android:allowBackup=false`.
- A long page drawn whole costs a seventh of what it did; `visibleRows` for thousands is still the way.
- `tableRow("Title", subtitle = ..., lines = 2)` is the two-line row (since 0.99.51).

## 0.99.52 (a page's own fingers and keyboard, sliders that go back, GeckoView as a browser needs it)

- **`usual = 50`** in `slider`, `vslider`, `knob`, `settingSlider`: two quick presses bring it back. Give it wherever there
  is a middle or a value of the effect's own. `settingSlider`'s value is typed after a press on it: drop a number field of your own
  beside it.
- **A page that turns, a view that shrinks into its card**: `let b = pictureOnGpu(drawPage)`, drawn with `drawBitmap` or
  `drawBitmapMesh`; `nil` (no OpenGL ES 3 or Vulkan): `pictureOf`. Make it again when `gpuHolds(b)` is false; `gpuLetGo(b)` when done.
- **A slider of your own**: `let hit = interact(id, r)`, `if hit.dragsAlong(id): v = ...` instead of `drags = true` or
  `ui.dragsActive = true`: a swipe up or down from it scrolls the page, across it is dragged, a tap sets it. The kit's
  sliders, switches, stars and strips do so by themselves; their value changes on a phone when the finger goes across or is lifted, not as
  it comes down.
- **Android web pages** (`webView(under = true)`): touches go to the page itself. Drop a clear view of your own over it.
  `ev.windowKeys[i]`: draw the new tab with that key. `webEvents(key)` for tabs behind. `webVideoAlone(key)`.
- **`retro_geckoview` 0.3**: drop your own prompts, keyboard and window glue; `geckoOwnPrompts = true` keeps yours.
  `retroapk --maven:org.mozilla.geckoview:geckoview-arm64-v8a:VERSION` is half the size of `geckoview`'s.
- `geckoFootBar(key, dp(56))`: a phone's bar over the page's foot; draw it that much lower. `GeckoSettings.memory = gmLittle` for
  the least memory; no crash helper, no add-ons' process till there is an add-on, by itself. Drop a ContentProvider of your own that
  starts the engine early.
- **`fullScreenWindow(true)` works on Android and iOS**: drop Java of your own that hides the system's bars. What to keep clear
  of a camera's hole is in `ui.safe`.
- A folding phone's other screen, "Display size" changed: the app's sizes follow by themselves; drop a `getWindowLayout` of your own.
- `systemFontsAsync = false` against a stop at the app's end: not needed any more. A thread of your own that gives a `ref` to another
  ends with `handOver()` (`import retroui/busy`).
- **Two `glueView`s on each other**: the later one is over, by itself; drop `setZOrderMediaOverlay` of your own.
  `keys = true` gives the view the keyboard.
- `takeLink()`, `sharedIn()`, a shortcut's action do not come again from the recent apps: drop a look at the intent's flags. The
  manifest says `stateUnchanged`: drop `setSoftInputMode`.
- A layout of your own kept from frame to frame: `fontsSerial()` in its key. A letter's font may come a moment later, and
  the letter is another width then (`memo` sees to it).
- A model on the device goes after two minutes without a question; `deviceModelRest.store(600)` for longer.
- An assistant's tool: `param(name, "object" | "array", ...)`; an answer `"data:image/png;base64,..."` is a picture for an agent
  outside.
- Colors in Glass and Harmony: a disabled accent button is gray, as the systems' are.

## 0.99.51 (Chinese at a tenth of the memory, letters ready as a page glides, colors that keep the look)

- **A slider or a switch in the app's colors**: `sliderStyle = ControlStyle(keepLook: true, selected: paint(accent), knob:
  paint(c))` -- the look goes on drawing it (Glass's knob swells into glass while held). Without `keepLook` it is drawn flat.
- **A button of your own** (`control` + `disc` + `ring` by hand): `control(id, r, label = "Like", style = glass)` draws its face
  and focus; draw the glyph after.
- `sessionArt(s, 760)`: a cover as large as you show it (1024 without a number; it was 512).
- `if paneSheetClosed("key"): ...` instead of comparing `open` with the frame before. `paneSheetWide: drawBitmap(...)` from side
  to side of the card.
- `tableView`: keep `v.toText(cols)`, give it back with `discard v.fromText(text, cols)` once the columns are there.
- Android web pages and videos: `viewsSoon()` before the very first one (the kit remembers after that); `webLetGo()` when
  the user leaves the part with web pages; `webSleepAfter = 30_000` for pages behind.
- A list that draws only the rows in sight: `warmText(names)` as they arrive; the kit makes the rest ahead by itself.
- Drop what stood in for these: a command of your own that reads the activity's intent (`takeLink()` has the link),
  `restTrimMs = 0` in a `pauseHooks` proc, `idlePollers` cut back after `onGlue`, `RETRO_GPU_API=gl` for the emulator, a
  `<queries>` entry for the voices.
- `retroapk --notify-icon:bell.png` (white or any color on nothing), or `--icon-fg` alone: its shape is the status bar's.
- A keyboard (`retroui/ime`): `itGone` says the keyboard was put away (it was `itCancel` with `at` 0) and nothing is
  said between two fields: drop a guess of your own. `imeField().again`; `imeBefore(80, text)` false for no answer.
  Move settings to `imeFilesDir()`, read learned words once `imeUnlocked()`.
- `tableRow` translates its title, subtitle and detail: drop `tr(...)` round them; `lines = 3` for long ones.
- `avatar(name, 22)` is raw pixels: `avatar(name, dp(22))` (`retrokit check` says so now).

## 0.99.50 (keyboards that see the text, emoji in color, faint text, an app that is a keyboard)

- Drop what stood in for these: `busyHook = nil` in a keyboard or a service, `beginNoMirror()` round
  `drawBitmapPart`, `setGpuApis([gaGl])` for an emulator's black window, a color mixed by hand for faint text
  (`withAlpha(c, 125)` works in `text`), a sheet of emoji pictures made with `renderText`.
- Look at text drawn with `withAlpha`: it was solid, it is as faint as you asked now.
- Emoji in labels, buttons, text boxes are the system's, in color. `setColorEmoji(false)` where they must be
  in the ink's color; an app's own font of them: `useEmojiFont(path)`.
- Android's keyboards see the text of every box: a box of several lines starts its sentences with a capital
  by itself. `textKeyboard(kbText, caps = kcWords)` before a name, `caps = kcNone` before a box that is not
  writing, `kbCode` before a code. A box of your own: `noteTextAround(s, caret, anchor)` each frame it has
  the keys, `drawComposed(...)` for the word being typed.
- A press settles the word a keyboard is still composing: drop a "wait for the last word" of your own before Send.
- Enter after typing in a `comboEdit` is the app's or the default button's, as in `edit`: drop a check of your own
  round its list. With nothing typed it opens the list, as before.
- `import retroui/ime` and `retroapk --ime`: an app that is a keyboard (references/device.md).

## 0.99.49 (looks drawn with more care, faster APKs, PDF outlines)

- Nothing to change for the looks: tables, trees, charts and pages have the rounded frame, `&` letters
  are underlined while Alt is held, sliders have no marks in the newer looks (`ticks = 5` asks for them).
  A group with a title is 5 pixels taller there: a dialog of a fixed height may want them.
- A control of your own that filled its box and called `fieldFrame`: `let v = beginView(r, back)` ...
  `endView(v)`, and it has every look's frame.
- `changed(bitmap, rect)` is enough for a picture drawn turned, in part, or over a mesh: drop the
  `changed(bitmap)` that stood in for it.
- `openPdf(data).outline`: a PDF's table of contents.
- APKs: a release build is faster by itself. `retroapk app.nim --pgo` for more, learned from your app.
- `setLowLatency(true)`: off until proven, a verdict for each rate of the screen; leave it in.
- `backFirst(webCanGoBack()): webGoBack()` in a `paneSheet`'s sheet: Back in the page, then the card. Drop a
  web card of your own kept for that.
- `feedRow(..., unread = true, unreadLine = 1)`: the dot beside the second thing in the row.
- `toolButton("Word", "tip")` is found by its word; `emptyState` has no box in the newer looks.
- **A table the user sorts, groups, filters**: `import retroui/tableview`, `tableView(v, cols, rows, cell,
  sel, total = ...)` -- not a `grid` with a sort and filters of your own above it. `ev.row`, `ev.col` are the
  app's; `refresh(v)` when the rows changed.
- `pieMenu("tools", [...])` with `openPieMenu("tools")` on a right click or a key: commands by direction, for a
  drawing, a map, a reader's selection. Check boxes in a column are painted with one press by themselves.
- `grid(..., cellRange = true)`: `if ev.pasted: for cells in pastedCells(ev.text)` from `ev.row`, `ev.col` on.
- Web: nothing to do for the packed program and the fonts. `--html:intro.html` for a headline before the
  program (`retroready`, `data-retro="ready"`). An own font may be set in code; drop an exported
  `retro_own_font`. Text drawn once into a kept picture in a page: `typeset.pageFontsNow()` first.
- `--tiny` runs threads and jobs: build Waraq-like apps with it if their size matters.

## 0.99.48 (`height = -1` leaves room, `retrokit check`, tiny with a GPU, pages that are pages)

- **Run `retrokit check app.nim`** before you call an app done: it reads the source (widths in screen
  pixels, `dp()` twice, old names; `--fix` mends them), then runs it off the screen as a desktop and as
  a phone and lists words cut, words too pale, controls with no name, controls too small for a
  finger, each with what to write. `--source` reads only.
- `height = -1` (`rows = -1`, `lines = -1`) takes the rest of the page **less what you write under
  it**: put the buttons after the table and drop `remainingH() - 40`. A control of your own:
  `canvas(0, fillH())`, called once, right before it is placed. More under it than half the room, or two
  such controls in one column: all of the rest, and the page scrolls, as before.
- A new app: `retrokit new NAME --kind:business` -- a table (`gridOf`), a form (`formOf`) and
  `recordNav` from one type; start there, not from a grid with a `case` of columns.
- Smallest: `retrokit tiny app.nim --looks:classic` (under 1 MB), `--gpu` with the graphics card
  (0.4 MB more), `retroapk app.nim --tiny` (0.7 MB). No crash screen, no `RETRO_SCRIPT`, no
  inspector in it: test with a full build.
- Spelling: `import retroui/spell`, `edit(s, spell = true)`, `editArea(s, spell = true)`,
  `setSpellBoxes()` for all. `retrokit spell en ar` puts dictionaries in `dict/` for the web and
  for Linux without Hunspell.
- On the web the words are the page's: do not add a Copy button for text a mouse can choose. Give a
  link its address, `link("Site", url = "https://...")`, not `openUrl` after a click. A key you
  handle: set `ui.keyUsed = true`, else it stays the browser's (F5, F12, Ctrl+P).
- An app with its own font: `-d:retroFonts=none` leaves the kit's out of a web page's folder too.
- `location()`, the camera, contacts... on iOS and macOS: `--usage:"camera=To scan a code; place=To
  show what is near"` (`retroios`, `retrokit mac`).
- A menu over a `webView` no longer stops the page: drop code that hides it.
- PDF pages (`pdfPage`) and canvases may be drawn on several threads at once: drop a lock round them
  (`-d:parallelPages` in Waraq). In your own code write `{.threadvar.}` and `{.global.}` for each name:
  `var a {.threadvar.}, b {.threadvar.}: seq[int]`; after a list it is the last name's alone.
- India's scripts, Khmer and Burmese shape right with a font that has them (`setUiFontFile`, or the
  system's).

## 0.99.47 (the everyday calls, the system in one import, smaller programs)

- **Start from `docs/everyday.md`**: one page of the calls most apps are made of; they do not change.
  Its "Which one?" says which of two calls to take. `docs/modules.md` says which import has what.
- The system: `import retroui/systemall`, one import. Offer a feature where it is:
  `if systemHas(sfShare) and button("&Share"): share(...)`. Ask as the person presses what needs it:
  `case systemAllowed(spCamera)` of `paYes`, `paAsk` (then `askSystem(spCamera)`), `paNo` (then
  `openSettings("app")`), `paNone`. Drop permission code of your own; name the part itself
  (`spCamera`), not a variable: `retroapk` adds its permission from it.
- A window as today's apps have it: `app(..., frame = wfUnified)` -- your menu bar, tool bar, `navBar`
  or `appBar` is the title bar, on macOS, Windows and Linux; `unifiedOn = {dsMacos}` for some of
  them only. Off by default; the user can switch it. Drop a hand-made title bar.
- **Run `python3 tools/scalecheck.py --fix app.nim src/`** (from the kit's repository): `row`, `dialog`
  and `form` take plain numbers (`dp()` there scales twice), a control's own `w =` and `h =` take
  `dp(...)` (a plain 60 stays 60 at 200 %). Then `python3 tools/twosizes.py ./app`: the
  app at 100 % and at 200 % side by side, and how much differs.
- `split(pos, -1, 120, 300)`: `pos` and both leasts in design pixels; `split(pos, -1)` keeps the
  screen's, half as wide at 200 %.
- Long work: `iconProgress(done / total)`, `iconProgress(-1)` at the end. `setBadge` works on Windows.
- `if tableRow("Account"): ...` and `if swipeRow(...)`: `.clicked` is no longer needed in an `if`.
- A thread of replies: `threadLines(depths)` once, `threadRow(id, depth, lines[i], replies = n,
  folded = f): body` for each; `h.fold`, `h.held`. Drop lines and elbows drawn by hand.
- A page over one pane of a `split`: `paneSheet(open, "web"): page do: sheet`; lay a `webView` in it
  once `paneSheetAt() >= 1`.
- `feedRow(..., unread = true)`. A tool button that is on: `toolButton("Bold", checked = bold)`, not
  `down` (held in).
- An accent button with an icon is filled in every look: drop a style made by hand for it.
- A list under a bar of yours needs no clip of its own: a panel stops at its place. Drop work-arounds
  that push or cover it.
- An Android or iOS tablet has finger sizes in every look but Classic: look at pages with fixed
  heights. On a desktop `RETRO_TOUCH=1` shows it.
- `setLowLatency(true)` is safe to leave on: each of its parts turns itself off where it does not
  help, and the speed log says so.
- A small tool: `retrokit tiny app.nim --looks:classic` (Linux, the processor draws, the system's
  fonts). Anything with pictures, video or the GPU: `retrokit small`, as before.

## 0.99.46 (Windows 11's look, iOS's measures, each surface its ink)

- Windows 11's look: `uiLook = lookLumen` before `app` (with `theme = lookSchemes(lookLumen).light`
  or `systemColors = true`), `useLumenAccent(color(...))` for its accent. Nothing else changes in
  the app: sizes, dialogs and menus follow. A control of your own: `if lumenLook(): lumenButton(r,
  pressed, hot)`, `lumenField`, `lumenCard`, `lumenRow(r, chosen, hot)`.
- Glass on a phone writes at 17 and keeps 16 at the page's sides (15 and 8 before): look at pages
  with fixed heights or widths; take `FontH`, `CtrlH`, `ItemH`, `Pad`, never numbers. An app that
  must keep the old size: `setBaseTextSize(15)`.
- `button(accent = true)` works in Glass again: drop a work-around (`glassButton(prominent)`).
- Your own drop-down arrow: `dropArrow(cx, cy)` -- a chevron or 3.1's triangle as the look has it.
- Icons are lines of one color in Glass and Lumen by themselves; `setIconStyle(isPixel)` for the
  pixel art.
- **Words you draw in an `appBar` or a `tableItem`: `hereInk()`, `hereMuted()`** -- `ui.theme.text`
  is the page's ink there now (it was the bar's for the body's length). `label` and the kit's other
  controls need nothing. On a face of your own: `withInk(inkOver(face), face): ...`.
- A feed's row: `let h = feedRow(item.id, selected = ..., read = ..., trailing = "Save", leading =
  "Hide", menu = ["Save", "Share"]): ...`, then `h.clicked`, `h.done`, `h.action` -- drop a
  `swipeCommit` with a `liftMenu` and an `interact(..., backdrop = true)` put together by hand.
- A press of your own beside those: `takeHold(r)` for a hold, `keepPress()` once a drag has begun.
- Text chosen in an `htmlBlock`: `e.selected`, `e.selection`; your items in its menu: `menu =
  ["Reply with quote"]`, `e.picked`.
- `split(pos, -1, 240, 400): ... do: ...`: a least size for each side -- drop a clamp of your own.
  In this form `pos` is in design pixels too (`split(pos, -1)` keeps its pixels): start it with
  300, not `dp(300)`.
- `warmFont(style(mono = true))` when a page that may have code in it opens.
- An app too big: `retrokit small app.nim --lean --why` says what each module adds; what one part of
  the kit calls from another goes with `-d:retroWithout=markdown,mermaid`.
- `retrokit web` makes one program, without threads: add `--threads` if the app was published with
  both.

## 0.99.45 (cells that scroll, the window's queue kept to one)

- Cells in rows that scroll -- posters, channels, tiles, a list of your own rows -- are
  `for c in visibleCells(n, cellH, cellW, key = "..."): ...` (draw at `c.r`, `c.hit.clicked`):
  drop a hand-made grid of `row`s and its own arrow keys; only the cells in view are made, and
  the keys, the focus ring and the scrolling into view are the kit's.
- A `memo` whose code reads something its inputs don't show: `memoAgain("key")` when it changed,
  not a counter added to its inputs.
- Lag on Android with Vulkan and three images (the report's "a frame given to the system, to the
  glass" a refresh too long): `setLowLatency(true)` now also keeps the window's queue to one frame
  by the glass's times (`setGlassPace`); "frames paced by the glass" in the report.
- `retrokit small --lean` has no inspector or script driver: a lean build that is driven imports
  `retroui/drive`.
- A chat's box is `composer(draft, "Ask anything", busy = answering)` -- one line that grows,
  Enter sends (`e.sent`, `e.text`, the box emptied), + and send/stop built in: drop an `edit`
  with a Send button beside it. "Working" while an answer comes: `workingDots()`.
- Recents and other folding groups in a side menu: `if sideMenuSection("Recents", open): ...`.
- A selectable `htmlBlock` works in a feed's row now (drag, long press; the row's tap when
  nothing was chosen): drop a "Select text" sheet made for rows. A control of your own on a
  backdrop that has no use for a click: `passClick()`.
- A desktop's touch screen: `finger()` is true for a finger's press there too -- test drags with
  it, not with `ui.touch`.
- `liftMenu(r, story.id, actions, radius = cardRadius)`: the item's own key and its corners; drop
  a dimming of your own where blur is costly -- the kit's stays a dimming now.
- A bar of your own controls on the look's bar: `appBar: row(...): ...` -- drop `titleBar(band)`
  under a row and a guessed band; words in `barInk()`.
- A rich list row (source, headline, counts): `let h = tableItem(id, chosen, read): ...` in a
  `tableGroup`; a section of cards under a group's header: `tableHeader("Top stories")`.
- A swipe that does it at once: `swipeCommit(r, key, trailing = "Hide", leading = "Save")`.
- Split bars follow the look now (`slAuto`): drop `setSplitLook(slQuiet)` unless the quiet bar is
  wanted in every look.
- Android's foot: `mobileStyle.systemNavBar = color(...)` for a band of the app's color under the
  navigation bar, else the page shows under it -- no gray scrim any more.

## 0.99.44 (the Web look, Liquid Glass, the parts of web apps, foldables)

- A design the person names ("like Linear", "Stripe's") comes from awesome-design-md
  (github.com/VoltAgent/awesome-design-md): its DESIGN.md beside the app,
  `useDesignMd(staticRead("DESIGN.md"))` before `app`, the rest from its prose with the kit's
  styles. Offer the collection whenever an app's look is open.

- The Glass look draws Liquid Glass now; a control of the app's own drawn in it matches with
  `liquidLook()` and `liquidFace(r, radius, pressed, hot, tint)` -- drop a hand-drawn white pill
  or blue gradient there.

- A window drawn as a web app: `uiLook = lookWeb` before `app` (`RETRO_LOOK=web` to try). One
  color makes all of it: `useWebAccent(color(232, 155, 60))` -- the grays follow its hue, the
  words on it follow its brightness; `RETRO_ACCENT=e89b3c` tries one. shadcn/ui's tokens instead:
  `var t = webTokens(wbSlate, wcBlue); t.ring = color(...)`, then `useWebTokens(t,
  webTokens(wbSlate, wcBlue, dark = true), radius = 10)`. A style the app sets itself still wins
  over the look's: set `buttonStyle` only for what should differ, never all of them by hand.
- Don't make by hand what is now a part (`retroui/parts`, in `import retroui`): `buttonGroup`,
  `inputGroup(s, lead = "https://", trail = ".com", action = "Go")`, `otpEdit(code, 6)`,
  `phoneEdit(country, number)` and `phoneNumber`, `multiSelect(options, chosen)`, `hoverCard(w,
  h): ...` after a control, `navMenu(items)` + `navPanel(w, h): ...`, `pressable(key, h,
  clicked): ...` for a card pressed as a whole, `themeToggle(mode)`, `maskedPicture(pic, w, h,
  mkSquircle)`, `marker(s)`, `statusDot`, `statusPill(s, stGood, nfCheck)`, `aspectBox(16 / 9)`,
  `carousel(c, count, h): ...`, `stepTrack(steps, states, notes)` for a task's steps (a release's
  pipeline: `ssDone`, `ssWorking`, `ssFailed`, `ssSkipped`, `ssWaiting`).
- Ramsa TV's: keep a scroller inside its `memo` -- it runs on while the scroller moves, no
  frame number in the memo's key. `bottomSheet` and `actionSheet` follow a finger by
  themselves. After a `searchBar`, `hasKeys()` says whether its box has the keyboard (not
  `idOf(words, "search")`: asked again it is another id; `firstIdOf(words, "search")` is the
  box's). Set a search box's text from outside whenever: the box takes it, no waiting for it
  to let go. `webView(..., radius = float(dp(14)))` for a page in a rounded card. A title in
  new sizes of a variable font costs less now; `warmText` still makes them ahead.
- A map of a town with no network: `tileMap(m, landTiles("OM"))`, not `mapView` (750 km at its
  nearest) or a `tileMap` with an empty source and `countryRings` drawn by hand -- the map's
  scale and zoom buttons come back. `keepArea(..., dense = tileDense())` for a dense screen's
  tiles, `keepProgress()` for a bar and a failure's reason; a kept area no longer goes stale
  after a week. `webRead` runs on Linux too: test a background check's reading on the desktop.
- An app that keeps drawing between frames (`memo`, a picture made once) checks it as the kit's
  tests/test_oracle.nim does: after a step, `pixels` kept, `invalidate()`, the frame run again --
  the two the same to the pixel.
- Foldables need nothing: split views put their divider on the fold, dialogs keep beside it. A
  layout of your own: `let f = foldState(); if f.posture == fpTabletop: (let (top, bottom) =
  foldHalves(); ...)`. Try it anywhere: `RETRO_FOLD=book:600 ./app`, or `simulateFold("book:600")`
  in a test.
- Harmony's main button is black on a light window now (`mainFace()`, `mainInk()` for a control
  of your own that matches it).
- A small program: `retrokit small app.nim --lean`.

## 0.99.43 (a style for every control, regions as maps, DartNative's ideas)

- An app's own look for every kind of control from a few colors, at each frame's start after
  `schemePair`: `styleAll(accent = color(102, 53, 174), face = if night: color(27, 23, 37) else:
  color(255, 255, 255), radius = 9)`; change one kind after it (`chipStyle.radius = 4`), or
  `styleNone()`. One kind alone: `checkStyle`, `toolStyle`, `linkStyle`, `chipStyle`,
  `cardStyle`, `tabStyle`, `listStyle`, `menuStyle`, `progressStyle`, `bubbleStyle`,
  `sheetStyle`, `tipStyle`, `scrollStyle` (`ControlStyle`s, as `buttonStyle`).
- A scheme changed at rest needs nothing of the app: drop `if themeFading(): wakeIn(16)` and the
  `invalidate()` calls kept after a fade or a choice in a sheet.
- A message's box on a phone: `textKeyboard(kbText, keSend)` before its `edit`.
- Android's notifications in channels of the app's own: `notifyChannel("messages", "Messages",
  niHigh)` at each start, then `notify(title, body, channel = "messages")`.
- A file to a server with its progress: `let up = upload(url, path, "PUT", {"Authorization":
  tok})` -- a job: `up.progress`, `up.cancel()`, `up.value.status`.
- A control's own actions for a screen reader, after it: `case accessActions(["Archive",
  "Delete"]) of 0: archive() of 1: delete() else: discard`. Swipe rows and edited rows have
  theirs already. A control tests find: `testId("send")` after it.
- Android's Back gesture on its way: `backGesture()` (`on`, `progress`, `fromRight`) for a page of
  your own that follows it; the kit's sheets follow it by themselves.
- Back where the user was after Android ended the app: `keepKitState()` once before `app`, and
  `keepState`/`restoreState` for the app's own values.
- A picture's place your way: `pictureLoadingLook = proc (r: Rect; radius: float) = ...` and
  `pictureFailedLook = proc (r: Rect; src, why: string) = ...`.
- A country's regions as a map: `var m = MapState(shapes: regionShapes("OM"))`, then `mapView(m,
  values = [("Muscat", 120.0)], chosen = picked)` and `if ev.clicked: toggleChosen(picked,
  ev.code)`; a part of the world: `showPart(world, wpGcc, alone = true)`. The arrows go from
  region to region now -- Ctrl and the arrows move the view.
- An icon button beside styled buttons: `toolButton(nfRefresh, "Refresh")` takes `buttonStyle`
  out of a tool bar (or `toolStyle`) -- drop a hand-drawn one (a control and `roundFrame`).
- Text chosen in a page of replies: `htmlBlock(html, selectable = true)` (the mouse, a finger
  held on a word, its handles, Copy / Select all / Share) -- drop an "editArea(readOnly)" view
  kept only to choose text. A feed's row held: `f.held`, as `f.tapped`.
- The system's look changed while the app was away or at rest is followed as it comes back:
  drop a re-ask of `systemDarkMode()` on resume and 5 seconds after it.
- A scripted run with no window (RETRO_SNAPSHOT) reads pages on Linux with no X server (an Xvfb
  of its own) and ends; a `webRun` the page cannot run answers with `r.error` -- read it instead
  of waiting.
- On the web, a text box's keyboard on phones and tablets is the kit's (its kind from
  `textKeyboard`): drop a page script of your own that focuses an input for it; a tablet asking
  for desktop sites scrolls by a finger.
- A page read while the app is closed (Android): `import retroui/webread` and, in the background
  check or a job, `let r = webRead(url, "document.querySelector('.rate').textContent", ready =
  "document.querySelector('.rate') != null")` -- `r.ok`, `r.text`, `r.error`.

## 0.99.42 (an address typed opens its page; widgets bound to a copy)

- Never bind a control to a copy made in the frame (`var n = int(x); intEdit(n)`): bind it to what
  it edits, or to `keptCopy(x, int(x))` -- `let n = addr keptCopy(x, int(x)); if intEdit(n[]):
  x = int8(n[])`. A debug build says where one is, once, on stderr; `localIds()` counts them.
- `settingCombo` and `settingSlider` take a copy as their callers hand them (`var lk =
  ord(uiLook)`): nothing to change.
- A text box on Android: a keyboard that commits a new line for Enter now gives Enter -- a
  one-line box's Enter comes from Huawei's keyboard too.
- `schemePair` each frame with `themeFade` on now ends its fade, and a scheme changed in the middle
  of a frame redraws the whole window: drop a second `schemePair` and `invalidate` kept for it, and
  `themeFade = 0` kept as a way round.
- An app with only its own font (`-d:retroFonts=none -d:retroAppFont...`) has it from the first
  frame -- scripted and test runs too -- and its Arabic joined: nothing to call.
- A picture of a report, a card, a list -- taller than the window if it must be: `let pic =
  offscreen(dp(360), dp(1400)): report()` (laid out from its top left); put where the user finds
  it with `copyToShared(file, sfPictures)` (Android 10 and later: no access to all files asked).
  The window's own next frame: `readFramePicture()`, then `framePictureRead()` once `done`.
- Fields in the app's way: `fieldStyle = ControlStyle(...)` (`edit`, `combo`, `searchBox`,
  `datePicker`); `menuButton` and `splitButton` follow `buttonStyle`. A card's line:
  `beginSurfaceCard(title, border = c, borderWidth = 1.5)`.
- "&" before a space is the word ("Hotels & resorts"): no "&&" needed there.
- `text(x, y, s, c, align = alCenter, st = style(...))` compiles (both named).
- A card over a page that stays in use (a chat beside the work): `floatCard(open, dp(520),
  "chat"): ...` (or `floatCard(open, rect, "chat")`) -- not a sheet drawn on the page's layer after
  the page, not `pushLayer(LayerDialog)` (no input there without a dialog). Drop a `takePan` kept
  so the card's drag is not the page's.
- An assistant in bubbles: `assistantPanel(chat, bubbles = true)`; tools say what they did in
  one line -- give each `aiTool(..., label = "Read the rates")`. Drop a copied panel kept for
  that. Anthropic's answers stream into it by themselves.
- A box after `messageBubble`s is named by its hint: drop an `accessName` kept for it.

## 0.99.41 (0.99.40's CI on Android)

- `homePressed()` is true on Android 15 and 16 too: Home with the app in front is told when the
  app is started, not only when its window has the focus. Nothing to change in an app.
- A page you test in `webView` on a phone: give it `<meta name=viewport
  content='width=device-width'>`, or the WebView lays it out 980 wide and shows it whole -- a tap
  aimed at a field may land under it.

## 0.99.40 (Ramsa TV's fonts, Kaff's launcher calls, 0.99.39's CI: a memo at rest)

- An app that carries only its own font: `-d:retroFonts=none` and `setUiFontVariable(...)` (or
  `-d:retroAppFontVariable=path`, `-d:retroAppFontDastkhat`), then `setFontFallback([ffSystem])`:
  what the font has not comes from the system's fonts, found by the letter. The default
  `[ffBuiltin, ffSystem]` draws Chinese, Japanese, Korean and Indic from the system too.
- A launcher: `retroapk --home`; `installedApps()` (work profile too), `openApp`, `appDetails`,
  `removeApp`, `packagesChanged()`, `appShortcuts`, `openShortcut`, `homePressed()`,
  `newIntent()`, `openNotifications()` (`retroui/system`), `themedIcon` (`retroui/sysmon`),
  `notifiedPackages()` (`retroui/mediasession`). Drop the reflection.
- Write `drawBitmap(r, icon, tint = c)` -- not the mask's `ink` set and `changed` --, `elided(s,
  maxW)` -- not a cut of your own --, `editHeight(s, w)` and `wrappedLines(s, editTextWidth(w))`
  -- not a guess of the box's inner width --, `focusEdit(id)` -- not `state(id).aux` --,
  `scrollToRow(n, key)`, `swiped()`, `interact(..., sideways = true)` and `hit.held`, and
  `sheetCard(open, h, within = column)`.
- A smoke run writes a data folder of its own; letters typed while the focused box is inert wait
  for it.

- Nothing to change in an app. A `memo` under a pointer at rest is drawn as kept (its control
  still lit, its tooltip kept): it runs again when the pointer moves, a button goes down or it
  leaves -- on Windows a memo under the mouse allocated every frame.
- Atelier's API: `layerBytes(L, seen)` counts a Smart Object's shared picture once across layers
  (`var seen: seq[pointer]` for the whole count).
- `textWidthF(s, style)`: a text's width before it is rounded, to add widths up without the
  rounding of each.
- references/looks.md is back: 0.99.37 emptied it by mistake.
- Fixed: `dragNumbers`' fields, `schemeEditor`'s Dark box and the color dialogs' Opacity keep
  their ids in a sanitized build; `stopLanguageServer` frees what its readers used; a Mermaid
  flowchart with an edge across several ranks no longer reads freed memory; a .psb with a length
  past 2^62 is refused.

## 0.99.39 (Jamra 0.8.7's findings, Mermaid's state, class and entity diagrams, Smart Objects shared)

- `label(s, size)` keeps its lines as the plain one does: a list of sized labels allocates
  nothing a frame. Its `&` is shown as it is (a title's "Q&A"), as before.
- `toolButton(..., down = true)`: the look's own pressed face in Glass, Gloss and Harmony,
  dithered in Classic alone -- in a tool bar or out of one.
- `htmlBlock` at a font size: no gap before a styled word after a long run.
- Mermaid: `stateDiagram`, `classDiagram` and `erDiagram` are drawn too (`mkState`, `mkClass`,
  `mkEr`).
- Atelier's API: `SmartData.src` is a `SmartPx` -- shared, never copied. Make one with
  `smartPx(px)` (`SmartData(src: smartPx(pixels), ...)`); read it as a seq (`len`, `[]`,
  `items`, `==`) or take `src.px` where a seq is wanted.
- `tools/heldblocks.py` (with `tools/heldblocks.c`): what big blocks your app still holds and
  where each was made (Linux).

## 0.99.38 (Jamra's findings, 0.99.37's CI and nightly, Mermaid diagrams)

- Windows: build again -- 0.99.37 built nothing there (its Direct3D shaders' source crashed Nim's
  compiler on Windows' stack). A frame allocates nothing on Windows now either.
- The names deprecated in 0.99.37 are gone: `setVulkanVideo`, `setDmabufVideo`,
  `setAccessTree`, `setGpuPathCover`, `setVulkanFrames(false)`, `setD3d11Frames(false)`,
  `setVideoText(key, false)`, `accessStates`, `scrollPanXY`, `loadScene`.
- A list a loop draws is never changed inside that loop (SKILL.md's rule 11): note the row,
  change the list after the loop.
- Mermaid in Markdown: a ```mermaid block is drawn (flowchart, sequence, pie, gantt);
  `mermaid(src)` alone.
- `swipeActions(r, key, trailing, leading)` behind a row of your own; `toolButton(...,
  checked, checkedGlyph)`; `settingButtons(..., chosen)`; `setSplitLook(slQuiet)`; `typing()`,
  `entered()`; a `heading` wraps; `app(..., caption = false)` / `setTitleBar(false)` on a phone;
  `webAvailable()`.
- A label of a clock: `joinText(padded(m), ":", padded(s))` (zeros before, no string made).
- Android: a dark app no longer turns white behind a page the system shows; `htmlBlock` keeps
  its sides in a right-to-left app; a fault report's hang no longer counts the time in the
  background; a `--debuggable` APK's report names its functions.
- A debug build says when a control comes after a `col` in a `row:` (it would be out of sight).

## 0.99.37 (Rune's, Dolphin's, Cruise's, FerroUI's and CPUI's ideas, the Dial at rest, the 0.99.36 CI, macOS starting again)

- Names for 1.0 -- write the new ones (the old still build, deprecated, for a release):
  `setVulkanVideo`, `setDmabufVideo`, `setAccessTree`, `setGpuPathCover`, `setVulkanFrames(false)`,
  `setD3d11Frames(false)`, `setVideoText(key, false)`, `accessStates`, `scrollPanXY`, `loadScene`.
  A switch's var is read; set it with its `setX` (`setSpellCheck(false)`, not `spellCheckOff =
  true`; `setSecretsFolder`, `setDialogPages`, `setWebShareProcess`, `setMemoryParts`).

- Glass with a lens: `dispersion = 0.6` on `backdropBlur` fringes its rim's colours. A slow CPU
  `view3d` turns at half size by itself (`view3dLightMoves`).
- Nothing to change for the GPU's pipelines: Direct3D's shaders come compiled with the kit, a pass
  is not waited for while its pipeline is made (drawn the other way that frame), the rest made
  while nothing moves. A test counting the GPU's work from frame one: `setGpuPassesWait(true)`.
- macOS: an app made with 0.99.35 or 0.99.36 crashed at its start (reading the system's
  appearance); 0.99.37 starts. Build again.
- A label of a value that changes every frame: `joinText("Frame ", n, " ", decimal(ms, 1))`
  passed straight to the control -- no string made (`keptText` for what is shown again).
- A hidden window gives back its frame's memory by itself; macOS can show the frame from
  IOSurfaces with `RETRO_MAC_IOSURFACE=1` (opt in).
- A ✓, ✗, arrow, star or box in a label costs nothing now: FreeSans carries FreeSerif's symbols.
  The icons (`nfCheck`, `nfTimes`) still match the icon font's look.
- Text that grows as it comes -- a model's answer, a log --: `streamingText(t, key)` fades in
  what came since the frame before; `back` the colour under it when it is not the window's
  (a bubble's).
- Sizes and speeds you are tuning: `knob("corner", 14.0, 0, 40)` (`import retroui/knobs`) is a
  slider in a panel F11 shows, kept between runs; the panel's Copy gives the values as code. A
  release build has none: each knob is its value.
- An app that opens on a page with data: `showLastFrameAtStart()` (`import retroui/lastframe`)
  before `startApp` -- the last picture shown at the next start, before the first frame.
- A colour's spring or bounce no longer overshoots (a flash); positions still do.
- A tab in a label moves to the next stop (4 spaces): line up columns with it or with a grid.
- An at-rest check that counts allocations: text made in the frame -- `$n`, `&` -- is one each
  frame. `keptText(key, body)` passed straight into the control (not `let s = keptText(...)`,
  a copy) makes it once per key; the Dial's pages now have none.
- The frame report says a slow frame's time its thread did not run (the system, storage, a lock)
  and the judder of a page that moves: read those before cutting the app's own code.

## 0.99.36 (GPUI's November, the kit's way; CI and the nightly green)

- Your own spinner or pulse: draw it in `timedPart(r, everyMs, draw, ui.now, c, arg)` with a
  `{.nimcall.}` proc of `(r, c, arg, now)`, not in the frame with `wakeIn` -- the kit draws only
  it between the app's frames. `spinner` and `skeleton` already do.
- Nothing to change for the GPU's new ways (what later fills cover not drawn, batches joined,
  shapes covered by the shader from their edges); `RETRO_GPU_COVER=0`, `RETRO_GPU_JOIN=0`,
  `RETRO_GPU_PATHS=0` put each back as before while you look for a fault.
- Text cut short keeps emoji, flags and a letter's marks whole: do not cut strings by bytes or
  runes for a label yourself -- `ellipsize(s, w)`, or step with `clusterAfter`.
- A soak's "held" count (`heldAccounted`): count a document once however many windows show it.
- Android 16 with a `webView`: Back reaches the app again; nothing to do.
- A check mark, a cross or an arrow in a label unpacks FreeSerif the first time (8-17 ms): use
  the icons (`nfCheck`, `nfTimes`) or `warmText` them. The report names it now.
- A hook of your own in `beginFrameHooks`: `nameFrameHook(hook, "what")`, and the report names it
  when it takes a millisecond or more ("frame: set up: what").

## 0.99.35 (another kit's nine ideas, faster first frames, the terminal's edits)

- A grid whose first columns stay: `grid(cols, rows, cell, sel, frozen = 1)`; a range of cells
  copied as a spreadsheet pastes it: `cellRange = true` (Shift and the arrows, a drag, Ctrl+A,
  Ctrl+C), `ev.cells` the range.
- Calendars: `calendar(d, months = 2, minDate = today(), noWeekends = true)` -- days that cannot
  be picked are struck through; the title picks a month and a year.
- New small controls: `toggleGroup(["B", "I", "U"], styles)`, `badge(unread)`, `badgeDot(r)`,
  `copyButton(token)`, `avatarGroup(people)`, `keyCaps("Ctrl+S")`,
  `descriptionList([("Name", name), ("Plan", plan)])`.
- A drawer from any edge: `drawer(open, deLeft, 300): body` -- not a sheet of your own.
- Charts: `ChartOpts(stepped: true)` for values held until the next; `sliceGap` for a pie.
- A theme the person keeps: `saveScheme(path, colors, "Dusk")`, `loadScheme(path, colors)` ("" or
  why not); `schemeEditor` saves and opens them itself.
- A code editor that knows the language: `let ls = startLanguageServer("nimlangserver",
  file = "main.nim")`, then `codeEdit(src, lines = -1, server = ls)`; `stopLanguageServer(ls)` at
  the end. Desktops only.
- Something asked of the system (a state, an event) from a frame: keep it with `keptAsk` on the
  kit's thread (`retroui/offframe`), never call the system in the frame.
- A rounded card picture made once: `roundedOnce(r, 12, "card" & $id, version): body`.
- A browser's first page sooner: `warmWebEngine()` before `app`.
- The frame report now counts a page's first frame apart ("shown: N times"): a slow first frame
  is "SLOW TO SHOW" in the speed log, not slow frames -- make that page's first work lighter.

## 0.99.34 (shaders of the app's own, motion from files, the terminal, Dhakira's background work)

- A shader of your own: write `vec4 effect(vec2 uv, vec2 px)` in a .frag (a `uniform P {...} p`
  block with `vec2 uSize`, 128 bytes at most; `picture(uv)` is what is under it), run
  `python3 tools/shaders.py --effect my.frag`, import `myfx` and call
  `drawEffect(r, myEffect, [params...])`. Give `newEffect(..., cpu = proc ...)` a CPU's way where
  there may be no GPU.
- Lottie files with repeaters, text, pictures, the common effects and `loopOut`/`wiggle`
  expressions play now; an animated SVG: `svgAnimation(readSvgAnimation("x.svg"), 64, 64)`.
- Along a path: `let p = alongPath(points, ms = 2000)` (`p.x`, `p.y`, `p.angle`); one shape into
  another: `morphed(a, b, toB)`; a canvas's paths: `pointAlong`, `morphPath`.
- A page that scrolls in a column of a reading width: `scrollPage("key"): body` -- not a panel
  and frames of your own.
- A scheme of your own: `harmonyScheme(accent, paper, ink, dark)`, both with
  `schemePair(light, dark)`; let the person choose: `schemeEditor(colors, "key")`.
- Numbers an editor drags: `dragNumber(v, speed = 0.1)`, `dragNumbers(position)` (X, Y, Z tabs).
- A chat or a log: `feed(n, f)` with `f.follow = true` -- it stays at its end, `f.older` asks for
  history above (`inserted(f, 0, n)`).
- Android's background (`retroapk --boot`, `--tile:"Name=action"`): `onBoot`, `runAtBoot`,
  `onTile`, `startService` / `onServiceTick` / `stopService`, `homeWidgetPicture`. They run with
  no window: call nothing in them that needs one.
- Root's work ends with the frame woken (`runAsRoot`): drop the `wakeIn` you waited with.
- Tests: `frameText()` and `matchesFrameText("tests/frames/form.txt")` (with `accessKeep = true`)
  -- a frame read as text, a diff when it changes.
- Debug builds: F12's inspector names the line that made a control; Ctrl+F12 opens it
  (`RETRO_EDITOR="code -g {file}:{line}"`).
- `RETRO_DRIVER=term` runs the app in a terminal (over SSH too).
- A rounded mask (`masked`, `beginMask`) is cheapest with one picture or one fill in each corner:
  the GPU rounds it as it draws. Put a dim, a progress line, a placeholder outside it -- rounded
  themselves (`roundRect`, `gradientFill(radius = ...)`, `shimmer(r, radius)`) or clear of the
  corners -- or the GPU copies what is under each corner and puts it back, a break in its
  drawing for each (Ramsa TV's home: 40 a frame).
- Something worked out from the clock that changes once a minute (a city's time, a day's word):
  keep it and work it out again when the minute changes, not in every frame.
- A `memo`'s inputs: what that part shows, not a counter every change of the app bumps -- a
  card drawn again whenever anything is saved costs a frame at a time on a slow box.

## 0.99.33 (Windows starting again, the nightly green, web pages told and asleep)

- A browser's shortcuts over its page: `webAppKeys(["Ctrl+L", "Ctrl+K", "F9"])` once -- WebKitGTK,
  Android's WebView and GeckoView keep them from the page, `hotkeyPressed` sees them.
- Results that come later in a palette: append them to `items` and pass `busy = true` while more
  may come (`version` when they change but not their number); the choice stays where it was.
- `sortableList` moves its chosen row with Alt+Up and Alt+Down; nothing to add.
- `webSuspend(key)` frees a WebKitGTK page's memory now (about 100 MB); short of memory the kit
  puts pages hidden a minute to sleep itself. Do not suspend a tab behind yourself each frame.
- An engine of your own (`registerWebEngine`): give it `told` (a count it raises when a page
  changes, waking the app with `webNativeChanged`) and `sleep`; without `told` it is asked each
  second.
- Two `keptText` or `countUp` in one call are safe now; nothing to change.
- GeckoView (`retro_geckoview` 0.2): `geckoTracking(gtStrict)`, `geckoExtensions()`,
  `geckoInstallExtension(url)` (ask the person first), `geckoRemoveExtension`,
  `geckoEnableExtension`; a page's file input uses the system's picker by itself.
- A `videoView` on a tab behind, paused, lets its player go by itself when memory runs short and
  comes back where it was; nothing to do. `videoPlayersOpen()` for a memory log.
- A dialog kept in a global tuple and closed with `open = false` still holds what it points at --
  a document, its window. Clear those fields where the document closes (Retro Atelier's
  `forgetDoc`, `forgetWin`), or a closed image stays in memory as long as the app runs.

## 0.99.32 (a dashboard's parts, a tablet's browser)

- Draw a dashboard with the kit's parts, not by hand: `surfaceCard(title): body` (a card as tall as
  what is in it; `cardTrailing:` at its title's end), `ringProgress(v, lo, hi, inner = ...,
  caption = ...)`, `statTile(label, value, frac, color)`, `legendDot(color, title, detail)`,
  `meterBar(frac)` and `tableRow(..., meter = frac)`, `trendChart(values, lo, hi, version = n)`,
  `busyBar(shown)`, `noticeCard(glyph, title, text, bkWarning)` -- every look, light and dark.
- A page's parts come in as it opens with `risen(i): body` -- no time of your own to keep. Pages
  of a `bottomNav` slide or fade: `bottomNav(..., transition = ptSlide)` then `navPages(page):
  case navPage ...`. A number counting up: `countUp(v, suffix = "%")`; a beat: `beat(key)` and
  `pulse(key)`. Left alone two seconds, these stop gliding (`liveMs`, `restingMs`): remove your
  own "is the person here" timer.
- Remove what you wrote for these: `segmentStyle` set each frame for Harmony's dark segmented
  (fixed), `w = layoutWidth()` on a `segmented` in a `tableGroup` (it fills now), a `.nims` with
  `-d:useFork` for `std/osproc` on Android (`retroapk` passes it), your own `su -c` (use
  `runAsRoot(key, cmd)`, off the frame), `wakeIn` for each `sysmon` sample (`sampleWakes`).
- `space(0)` in a row of widths is an empty cell now: `row([-1, 0]): space(0); button("OK")`
  puts OK at the end. A test's run (`RETRO_TEST=1`) keeps no state.
- A browser: `webSuspend(key)` (asleep, woken where it was), `webFind`, `webRules`, `webInject`,
  `webDesktopMode`, `webProfile`, `WebEvent.windows` / `.menu` / `.favicon` / `.security`;
  `webCapabilities()` says what the engine here has -- show only that. GeckoView on Android:
  `import retro_geckoview` and `useWebEngine("gecko")` (packages/retro_geckoview's README).
- A browser's parts: `sidebar(open, width): body`, `sortableList(rows, sel)`, `commandPalette(open,
  query, items)`, `peekWindow(open, expanded, title): body`.

## 0.99.31 (Nim 2.4.4 only, nothing deprecated, CI's failures fixed)

- Nim 2.4.4 or newer: `nimble install` refuses an older Nim (2.2 no more).
- `takePress()` no longer builds: a control of your own takes its presses with
  `takePressIn(r)`; a press anywhere, under nothing in particular, with `takeAnyPress()`.
- Android: `RETRO_WINDOW_SURFACE` and `setWholeWindowSurface` are gone -- the system's views are
  in the picture always. `RETRO_LOOK=matte` is no look: write `glass`.
- A test that ends while pictures or folders are still being read on the workers calls
  `backgroundQuiet()` last (the kit does as the app ends).
- At rest: `RETRO_SCRIPT="wait:2; frames:120; quit"` counts the allocations of the frames that
  changed nothing; a clock or a moving progress bar no longer counts against the app.
- A control of your own that is dragged: `interact(id, r, drags = true)` -- without it a finger
  loses the drag a few pixels on (the mouse does not). A script's drag with RETRO_TOUCH=1 is a
  finger's now, so a test sees it.
- New: `drawBitmapMesh(b, cols, rows, pos, tex, tints)` (a picture bent, curled or leaning, one
  draw), `flung(hit, step, pitch, 0 .. last)` (a strip, a wheel, pages thrown to a step),
  `photosJob`/`photoPictureJob` (photos off the frame), `color(r, g, b)` of ints, `retroapk
  --path:DIR`. examples/reel.nim and lesson 21 use them.

## 0.99.30 (glass times everywhere, the web's lag, measured)

- Nothing to change. "Input to the glass" (`inputToGlassStats()`, `toGlassStats()`) now comes on
  Windows with Direct3D 11 and 12 and on macOS and iOS with Metal, beside Android and Wayland.
- A web page: the inputs carry the browser's time (`inputToScreenStats().fromSystem`) and the
  finger prediction works there; `setLowLatency(true)` gives the page a `desynchronized` canvas.
- To make an app faster: measure first -- docs/guide/speed-memory-and-latency.md, lesson 20
  (tutorials/20-fast-and-light). A frame at rest should allocate nothing: build with
  `-d:nimAllocStats`, run with `RETRO_SCRIPT="wait:2; frames:120; quit"`, read the count.

## 0.99.29 (lower latency, less memory, steadier)

- Nothing to change. Android 13 and later: the late start and a finger's lead go by the system's
  own frame timelines (`setFrameTimelines(false)` for 0.99.28's guess). iOS: an iPhone's app goes
  past 60 Hz on a ProMotion screen and its frames are paced to the screen while something moves
  (`retroios` writes the Info.plist key; rebuild the app). Wayland: "input to the glass" in the
  frame report too.
- `setTearing(true)` now reaches Direct3D 11 and 12; `setLowLatency(true)` gives Direct3D 11 the
  waitable swapchain.
- A drawing app on Android: `frontBufferInk` works with Vulkan too (its shared presentable image),
  after `setFrontBufferInk(true)` before the start.
- A GPU reset on Vulkan no longer leaves the app drawn by the processor for good: the device is
  made again (`vulkanDeviceLosses()` says how many times).
- Android: a frame that keeps the app's thread three seconds is written into the fault log with
  where the thread was -- send that with a "not responding" report (`setHangWatch(false)` to turn
  it off).
- A download list no longer asks the network while nothing waits or runs: an app that ticked its
  `Downloads` only when busy to save that can tick it every frame again. `online()` and `metered()`
  on Android answer from the system's network callback.
- A media player of other apps' sessions: ask `sessionArt` only when `MediaSession.artStamp` moves.
  A floating player: `floatingTap(r)` for a tap on its body (not a drag). Lyrics in a large type:
  `wrapLines(text, width, style)`. A cover fading: `drawBitmapFaded(r, b, alpha, radius)`. A
  title gliding: `marqueeText(..., fade = 16)`. A name from outside on a button:
  `literalLabel(name)`. A veil: `gradientFill(r, withAlpha(c, 0), c)` -- one shape.
- The frame report: "Vulkan's pipelines at the start: N found in the cache, M made anew" -- M > 0 on
  the first start after a kit update, 0 after; a late frame's container is divided at every control
  in it (a row of buttons too).

## 0.99.28 (ultra low latency)

- Nothing to change: on Android touches come as they happen, the screen runs at its highest rate
  during a gesture, and the system is told what frames take -- on by default
  (`setUnbufferedTouch(false)`, `setPerfHints(false)` to turn off).
- For the lowest lag without tearing: `setLowLatency(true)` before the app starts (a finger's
  frames begun just before the refresh on Android, one frame queued for the screen at most). A
  game that accepts tearing: `setTearing(true)`.
- A drawing app on Android (a pen, a signature): `setFrontBufferInk(true)` before the start, then
  `frontBufferInk(true)` while the drawing page shows and `frontBufferInk(false)` as it goes; OpenGL
  ES only (with Vulkan it said false; 0.99.29 Vulkan too).
- Lag measured: `newestInputStats()` beside `inputToScreenStats()`.

## 0.99.27 (issue 12, the first frame, the controls at rest)

- Nothing to change. A live stream (`videoView` of an HLS address) on Linux is played by
  GStreamer's new demuxers even where the system ranked them under the old ones; with a GStreamer
  before 1.22 it still grows some 8 MB a minute: tell the person to update GStreamer.
- A view of lines of your own: `lineView(count, proc (i: int; s: var string) = ..., sel)` writes
  each line into `s` (nothing made a frame); the old form, a text returned, still works.
- A table's chart (`chart(title, kind, table, ...)`) is read again only when its cells change:
  give it the same table each frame, not one parsed again (`parseCsv` once, outside the frame).
- `python3 tools/controlcost.py` (in the kit's repository) says what each control costs a frame at
  rest; the frame profiler's "allocations" what your own pages do.
- The first frame of an X11 app is shown by the processor while the GPU starts:
  `setCpuFirst(false)` turns it off.

## 0.99.26 (speed, memory and lag, better and steady)

- Nothing to change. Lag as a person sees it: the frame report's "input to the glass" (or
  `inputToGlassStats()`), where the system says when frames were shown; `toGlassStats()` how long
  a frame waits at the screen.
- What a finger scrolls leads it by the system's own times of the finger (`fingerAheadPx`);
  `ui.mx`, `ui.my` stay the finger's own place -- a stroke or a drag needs nothing.
- A leak: `memoryFacts()`' "grows" line names the part after two minutes; `memoryPartsSample()`
  and `partsGrowth()` for a test.
- Switches for a device that misbehaves: `setGpuEarly(false)`, `setFramePacing(false)`,
  `setVulkanTiming(false)`, `setGlTiming(false)`; `setVulkanBlocks(4)` for a driver that limits
  how many allocations there are (off by default).

## 0.99.25 (the fastest for 2027, measured)

- Nothing to change. Lag: read the frame report's "input to the screen" line, or
  `inputToScreenStats()` (from the system's time of each input on X11, Wayland, Android). That
  line is the report's first after 16 inputs: a test that wanted `frameReportNotes` first looks for
  its line instead.
- A device that draws a turned window wrong with Vulkan: `setVulkanPreRotation(false)`
  (`RETRO_VULKAN_PREROTATE=0`); `vulkanTurn()` says how it is turned.

## 0.99.24 (memory, the GPU, the processor)

- Nothing to change. A shape built from data every frame is cheap on the GPU now (only its edges
  sent); the shaders' shapes (`roundRect`, `softRoundRect`, `arc`, `thickLine`, `disc`) still cost
  nothing as they change -- prefer them for what moves.
- Switches, for a device that misbehaves: `setGpuStrips(false)`, `setGlPrograms(false)`,
  `setVulkanIncremental(false)` (`RETRO_GPU_STRIPS=0`, `RETRO_GL_PROGRAMS=0`,
  `RETRO_VULKAN_INCREMENTAL=0`).

## 0.99.23 (hardening; the apps' reports)

- A sheet whose actions are made only while it is open: compare its answer with the last action
  only when it is >= 0 (`actionSheet` gives -1 at rest; an empty list's `high` is -1 too -- Ramsa
  TV's New Block dialog opened at every start). Check a start with
  `RETRO_SCRIPT="wait:3;nodialog;quit"`.
- The frame report names the letters not warmed: warm those in their size (performance.md).
- Nothing else to change: rectangles go to the GPU as records where it can.

## 0.99.22 (fewer copies, less memory)

- An app's icons and sprites can be ETC2: `etc2Of(b)`, or KTX files from `tools/etc2pack.nim` read
  by `loadPicture` -- an eighth of the memory, kept so on the GPU (performance.md).
- `for x in aSeq` / `for k, v in aTable` over elements with texts or lists: `mitems`, `mpairs`;
  sort in place; a cache's miss in a proc of its own (performance.md).
- A canvas or Lottie animation drawn every frame: gradients and clips stay on the GPU now; keep
  text and `drawImage` out of it (performance.md).
- Linux video from VA-API without copies: `setDmabufVideo(true)` (`useDmabufVideo` until 0.99.37), opt in (controls.md).
- Nothing else to change: strokes and Lottie frames allocate nothing, Retro Files answers a local
  disk at once, a user font's styles are read when first drawn.

## 0.99.21 (speed and memory)

- A dialog with a closure is two procs, the check and the body -- the closure's room is made at
  each call, closed too; lists given each frame are `const` or kept (performance.md).
- `let ev {.cursor.} = webView(...)`: the event is the kit's, kept, not copied (controls.md).
- `setUserFont(fontFileBytes(path))` maps a font file; a font's bytes are shared (`FontBytes`)
  (performance.md).
- Nothing else to change: small pictures share GPU pages, a canvas sends the rows that changed,
  Android's page in the frame is read in place, Vulkan on Linux loads only the drivers of the
  machine's cards (`RETRO_VULKAN_ALL=1` for all).

## 0.99.20 (the 1.0 candidate)

- The deprecated names are gone: `lookGlass`, `GlassLight`, `GlassDark` (for Matte), `ufSans`
  and `ufMono` (for the old fonts' names), `fSans...` (for `fSuhar...`), `setUiFont`,
  `NewsFeed` (feeds' `Feed`), `ModelError` (nnet's `NetError`), `drawWithVulkan`,
  `vulkanCopiesInPass` -- write these. Each name is spelled one way: `checkbox`, `toCMYK`,
  `zigzag` (looks.md, performance.md).
- At rest, nothing made: `keptText(key, body)` for a text made from what changes seldom; several
  keys `hash(a) !& hash(b)`; read lists by index, draw each branch of a text `if`, keep a menu's
  items while it is closed, a `job(proc ...)` in a proc of its own (performance.md).
- `placeList()` and `undoLabel()` are given as kept; `laterValue` is `later` without the copy;
  `addWaitSource(fd, ready)` for one socket (performance.md).
- A web page in the frame on macOS and Windows too: `webFramesBySnapshot = true` (controls.md).
- Chromium as an engine of its own: `packages/retro_cef`, `webView(engineName = "cef", inFrame =
  true)` (controls.md).

## 0.99.19

- A web page in your app's frame: `webView(url, inFrame = true)` -- under your glass, in a panel
  that scrolls, moved by your animations, menus over it with nothing hidden; the page takes the
  presses, the wheel and the typing (Linux with WebKitGTK, Android 8+; elsewhere as before)
  (controls.md). On Android a page whose engine crashed no longer stops the app: made afresh.
- Android: an app no longer stops when accessibility goes off as the kit tells the screen readers
  of a change (uiautomator's dump, TalkBack switched off) -- nothing to change in your app.
- At rest, nothing made each frame: no closure written in the app's block, no text made to
  compare, no store asked again; the kit's kept values (`pixelIcon`, `deviceName`, `osVersion`,
  `userName`) are given as kept -- not inside an `if` expression with another text
  (performance.md, nim-rules.md).

## 0.99.18

- The speed log counts a call into the system once even when the call round it ends a frame
  later; sound and buzz are "system: media.play", "system: vibrate"; a change of the screen's rate
  is said once (`refreshChangesText()`); a page's first frame gives glyph sizes as `style(size =
  ...)` takes them ("size 0.75, 12 px") -- pass those to `warmText`; warm words you only know later
  once `framesShown() >= 3` (performance.md).
- Failed pictures are counted by kind and server (`failKind`); a late frame drawn from memos names
  the memos its stretch lies between; on Android `inPictureInPicture()` is cheap every frame now
  (performance.md, device.md).
- A web page shown by an engine of your own: `registerWebEngine("name", WebEngineProcs(...))` and
  `webView(url, engineName = "name")` (controls.md).
- Key a cache by a float with `hashF(x)`, not `hash(x)` (32-bit systems, WebAssembly); room a
  worker thread keeps is let go with `onThreadDestruction(aProcOfItsOwn)` -- never a closure
  written in a proc that runs often (nim-rules.md).
- Real apps to read: `examples/dial.nim` (a phone app in one file, the speed log),
  `examples/ramsatv/` (a whole app of many pages: an IPTV player -- GPL-3, the rest of the kit is
  MIT) and `examples/nowplaying/` (media sessions, the floating window, glass).
- `RETRO_SCRIPT="wait:3;memory:FILE;quit"` writes your app's memory, part by part.

## 0.99.17

- The report finds the slow part for you: a late frame's container says its longest stretch of
  your code and between which of its parts; `picturesFailedText()` (the report's "pictures that
  failed", by why); a page's first frame lists the glyphs not made ahead -- give those texts to
  `warmText`; Vulkan's pipeline cache's path and size (performance.md).
- Android: cancel a `notifyAt` tag you never set freely (no call into Java now); `haptic` and
  `powerSavingNow` stay off the frame; Vulkan's pipelines are kept between starts (device.md).
- `pictureFromBytes(data, maxW, maxH)` for a picture in memory, `sessionArt`'s too;
  `retroapk --media-sessions` adds INTERNET and the launchers in `<queries>` itself.
- At rest: `addNumber`, `addDate` and `grid`'s `into` write numbers and dates in place;
  `accessName` makes its text only for a screen reader; make a document or a filtered list again
  only when its data changed (invoice, ledger, charts allocate nothing at rest now, in CI).

## 0.99.16

- Pictures: `pictureBitmap(src, w, h, keep = true)` asked once and kept asked for until it comes;
  `pictureError(src)` says why one failed, `picturesFailed()` how many. A picture asked in a
  `memo`'s code needs nothing more: the memo knows it -- a `pictureAt` one is drawn into its place
  when it comes, a `pictureBitmap` one runs the memo's code again once (controls.md). A web
  picture whose file the cache kept comes on the next run (it never did before).
- Lists: `indexList(..., byName = false)` keeps each group's records in the provider's order;
  `indexListAsync(..., pass = proc (ix: var ListIndex; names, groups, texts: seq[string]): T)` runs
  your own pass on the worker, `let (ix, own) = j.take` (async.md).
- `recordStream(url, path, seconds, headers)` (`retroui/jobs`): a live stream recorded with no
  player -- a timer's recording, one going on after the channel was left; `stopDownload(path)`
  ends it (async.md).
- The speed log: `speedLogNote(line)` (your lines at its top, or as it records),
  `speedLogGesture = true` (two fingers held still two seconds, Ctrl+Alt+Shift+L), each system
  call a second, one refresh rate with the report; your own frame report is left on
  (performance.md). A late frame names its slowest containers and memos in the report.
- `sheetScrim` makes its sheet the dialog on top only until its layer is popped.
- Frames at rest: keep a string drawn from your state until the state changes (`(n, text)` beside
  it) -- five of the kit's examples allocate nothing at rest now, checked in CI; `translating()`
  says whether `tr` gives other words. `RETRO_SCRIPT`'s `frames:N` prints its allocations in a
  `-d:nimAllocStats` build. A whole app's pages too: examples/tasks keeps its page as a string
  read where it is (`proc page(): lent string`), writes its rows' keys into one kept string, fills
  its lists into kept seqs and makes a task's day text once (performance.md).
- Android: `notificationActions`, `sharedIn`, `takeLink`, `storeEvent`, `onGlue`'s events and a
  media session's keys ask Java only when it said something came (`askJava`) -- still cheap to
  ask every frame; each system call is in the speed log by name.
- retroui/nnet's error is `ModelError` (`NetError` is netconn's; the old name works for a release).

## 0.99.15

- The skill is split: SKILL.md has the rules, a first app and three recipes; `references/` has
  the rest by topic, each file ending with its common mistakes and itself in five lines.
- `speedLog()` (`retroui/speedlog`): the kit's own speed log -- Record, Stop, Copy, Share; the
  findings in plain words (performance.md).
- `sheetScrim(t, r)`: a sheet of your own dims the page, closes on a tap beside it, Esc, Back
  (controls.md). `sheetCard(..., aboveKeyboard = true)`.
- `ninePatch` (`retroui/ninepatch`): the user's art, a game's panel, a skin -- never a look's own
  parts (looks.md; `examples/skinned.nim`).
- `glassMaterial(r, show = gsTint, shows = 0.3)`; `wallpaperState()`; `floatingPlace()` is a
  read; `floatingClose = fcHide` (looks.md, device.md).
- `job(..., key = "search", debounce = 250)`, `query(..., group = "find", debounce = 250)`
  (async.md). The kit's calls into the system run off the frame and are timed in the report.
- The frame report: "waited for the screen", "animating", frames an input; `profiledCall`.
- `memoryFacts()` counts the GPU's textures and buffers, Java objects kept, pictures kept, the
  profiler's frames. `warmText(lines, style)` makes a page's glyphs before it shows.
- Built with `-d:nimAllocStats`: "allocations" a frame in the profiler, and `RETRO_STRICT=1` says
  each frame that changed nothing and made some; `RETRO_SCRIPT` takes `frames:N`.
- `idOfLabel(kind, label)` and `pushIdOf(kind, key)`: the same ids as `idOf(kind & label)`, no
  string made.

## 0.99.14

- Closures made in the `app` block keep its `let`s and `var`s; a loop at a module's top level
  still shares its variable (a proc each).
- `offFrame` (the kit's thread for system calls); `memoryFacts()`; the frame report by own work.

## 0.99.13

- Android apps build without the NDK again (the carried sysroot has Vulkan's headers).

## 0.99.12 and before

- 0.99.10: `wallpaperPicture`, `floatingPlace`, `beginMask` + `glassCorner`,
  `glassMaterial(show = gsTint)`.
- 0.99.9: `sheetCard`, `sheetFace`, `arc`, `discs`, `faded`, `Hit.dragging`, `scrollArea`,
  `keyboardRect`, `notifyAt`, `frameVerdict`, text alignment.
