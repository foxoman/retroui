# Moving an app from 0.99 to 1.0

1.0 is the last 0.99 that stood its tests, with its number changed. **An app that builds on it without a warning
builds on 1.0 as it is.** So move to the newest 0.99 first; this page is the whole way there, whatever 0.99 your
app was made with. An older one still (0.90 to 0.98) goes the same way: every name that went since 0.87 is here.

## The steps

1. In `myapp.nimble`: `requires "nim >= 2.4.4"` and `requires "retroui >= 0.99"`, then `nimble install -y retroui`.
2. `retrokit check myapp.nim --fix` writes the new names into your files (the table below) and says what it cannot
   write by itself.
3. `nim check myapp.nim`: a line with `Deprecated` names a call that goes at the next release, and what to write.
4. Read [what behaves otherwise](#what-behaves-otherwise): a few lines, by the version your app was made with.
5. Run it, on a phone too if it goes there. Settings, documents and databases your app wrote are read as they are.

What each release brought is in the [CHANGELOG](../CHANGELOG.md); what stays the same from 1.0 on, in
[What stays the same](stability.md).

## Names that went

| Was | Write | Since |
|---|---|---|
| `lookMatte`, `matteLook`, `MatteLight`, `MatteDark` | `lookGlass`, `glassLook`, `GlassLight`, `GlassDark` | 0.99.20 |
| `ufSuhar`, `ufW98`, `ufRetro`, `ufSmooth`, `ufOpenSans` | `ufSans` | 0.99.20 |
| `ufKawkab`, `ufFixedsys` | `ufMono` | 0.99.20 |
| `fSuhar`, `fSuharLight`, `fSuharRead` | `fSans` | 0.99.20 |
| `fSuharBold`, `fSuharLightBold`, `fSuharReadBold` | `fSansBold` | 0.99.20 |
| `fSuharItalic`, `fSuharLightItalic`, `fSuharReadItalic` | `fSansItalic` | 0.99.20 |
| `fSuharBoldItalic`, `fSuharLightBoldItalic`, `fSuharReadBoldItalic` | `fSansBoldItalic` | 0.99.20 |
| `setPixelFont` | `setUiFont(ufSans)` | 0.99.20 |
| `suharFace`, `usesPixelFont`, `vulkanRendererRelays` | nothing: they did nothing any more | 0.99.20 |
| `drawWithVulkanGl` | `drawWithVulkan` | 0.99.20 |
| `vkglCopiesInPass` | `vulkanCopiesInPass` | 0.99.6 |
| `takePress()` | `takePressIn(r)` for a control's own, `takeAnyPress()` for a press anywhere | 0.99.31 |
| `setWholeWindowSurface` | nothing: Android's views are under the app's picture always | 0.99.31 |
| `useVulkanVideo`, `useDmabufVideo` | `setVulkanVideo(on)`, `setDmabufVideo(on)` | 0.99.38 |
| `forceAccessTree`, `setGpuPaths` | `setAccessTree(on)`, `setGpuPathCover(on)` | 0.99.38 |
| `vulkanFramesOff`, `d3d11FramesOff` | `setVulkanFrames(false)`, `setD3d11Frames(false)` | 0.99.38 |
| `videoTextOff` | `setVideoText(key, false)` | 0.99.38 |
| `accessOff` | `accessStates(enabled)` | 0.99.38 |
| `scrollPan2` | `scrollPanXY` | 0.99.38 |
| `loadModel3` | `loadScene` | 0.99.38 |

These still build on 0.99, with a warning, and go in 1.0:

| Was | Write | Since |
|---|---|---|
| `toolButton(caption = ...)`, `link(caption = ...)`, `field(caption = ...)` | `label = ...`, as the other controls (a call that names nothing stays as it is) | 0.99.55 |
| `msgBox(open, title, msg = ...)` | `message = ...` | 0.99.55 |
| `uiLanguageCode()` | `uiLanguage()` | 0.99.55 |
| `dismissToast()` | `hideToast()` | 0.99.55 |
| `openApp(app)` of an app that is installed (`retroui/system`) | `launchApp(app)`: `openApp` opens a window | 0.99.55 |
| `videoView(..., under = true)`, `glueView(..., under = true)`, `streamView`'s | nothing: leave it out | 0.99.55 |

## What behaves otherwise

| Made before | What you may see | What to do |
|---|---|---|
| any | something twice too large on a phone: `dp()` in a `row`'s, a `dialog`'s or a `form`'s numbers, which the kit scales itself | `retrokit check --fix` takes it out |
| 0.99.31 | Nim 2.2 is refused | Nim 2.4.4 or newer |
| 0.99.48 | a menu over a web page leaves the page running | drop code that hid it |
| 0.99.52 | a slider under a finger moves when the finger goes across it or is lifted, not as it comes down; a swipe up from it scrolls | a control of your own: `hit.dragsAlong(id)` in place of `drags = true` |
| 0.99.52 | `takeLink()`, `sharedIn()` do not come again when the app is opened from the recent apps | drop a look at the intent's flags |
| 0.99.53 | on a tablet a dialog is a box over the app, not a page | `dialogPages = dpPages` for pages there too |
| 0.99.53 | a press held on a button presses it as it is let go of | drop "clicked or held" of your own |
| 0.99.54 | a keyboard app (`retroapk --ime`) asks for Android 8, not 7 | nothing: Android 7 never showed its keys |
| 0.99.54 | the file picker opens with the keys in its list | nothing |
| 0.99.55 | Android: what the app draws after a video or a package's view shows on it, with no `under` asked for; before, the view was over it | draw before it, or beside it, what is not to be seen on it |
| 0.99.60 | right to left, `nodeRect`, `nodeAt` and the driving port give places as they are on the screen; before, the other side's | drop what turned them over |
| 0.99.60 | right to left, the shelves, the side menu, the pages and what `visibleCells` says stand on their own side; before, some on the other | drop what turned them over |
| 0.99.60 | a picture drawn smaller by the processor is smooth, as the graphics card's was | nothing |
| 0.99.61 | on a computer `keepState` and `openDownloads` keep in a folder of the app's own, `ownDataDir()`; before, in the one all apps have theirs in | nothing: what was kept is found |
| 0.99.61 | after an exception nobody caught the state is kept and every exit proc runs | nothing |
| 0.99.61 | a page with a name of its own (`webUserAgent`, `webDesktopMode`) no longer names the app's package to sites | nothing |
| 0.99.62 | icons are lines of one color in Gloss, Harmony and Web, light, as they were in the dark and in Glass and Lumen; before, 3.1's sixteen colors | `setIconStyle(isPixel)` for those |
| 0.99.62 | `toast`, `showSnackbar`, `breadcrumb` and the page behind a dialog are drawn as the newer looks have them; Classic's are as they were | drop a toast or a dimmed page of your own |
| 0.99.62 | a pan or a pinch that begins on a card, a sheet or a dialog is not its map's too | drop what stopped the map |
| 0.99.62 | what a key types comes in the key's own frame, not in the next | nothing |
| 0.99.62 | `RETRO_SNAPSHOT` with no steps is a picture of the app at rest, not of its first frame | nothing |
| 0.99.62 | `retrokit linux` takes the machine from the program, and its .deb asks for the program's glibc | build with `retrokit linux APP.nim` for older systems |
| 0.99.63 | the AppImage is `NAME-VERSION-ARCH.AppImage`; before, with no version | a script that looks for the old name |
| 0.99.63 | on a computer `wakeIn(16)` is the screen's next refresh, 7 ms at 144 Hz, where there is time for it | move by `ui.now` or `ui.nowFine`, not by so much a frame |
| 0.99.63 | an Android app with no right to all files has the phone's own picker in `filePicker` and `fileDialog` | drop `systemFiles(true)`, or keep it |
| 0.99.63 | on Android no frame is drawn by the processor while a lost GPU is started again; before, one was, and the GPU never came back | drop what started the app again |
| 0.99.63 | a pinch on a computer's touch pad is `ui.pinch`; before, nothing | nothing |

## If something does not build

- **"... is not GC-safe"** in a thread or a job of yours, with 0.99.52 or 0.99.53: 0.99.54 mends it (`addFile`,
  `encodePng`, `decodeJpeg`, `loadPicture` and what is made of them).
- **A name neither here nor in the compiler's hint**: `docs/api-breaks.txt` has every one taken out since 0.95, and
  an [issue](https://github.com/foxoman/retroui/issues) is welcome: nothing goes silently, so that is a mistake of mine.
