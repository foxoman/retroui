# What stays the same: the API before 1.0

Retro Nim UI is not 1.0 yet. Until it is, a minor version (0.30, 0.31...)
may change an API -- but not silently, and not the parts most apps are
made of. This page says which parts are settled, which are still
moving, and how a change reaches you.

## Settled: kept as they are

What almost every app uses. These keep their names, their parameters and
what they do; a new parameter comes with a default, so code that
compiled still compiles.

| Module | What |
|---|---|
| `core` | `app`, the frame loop, `row` / `col` / `place`, `ui.*` you read, `wakeIn`, `quitApp`, themes, scale |
| `widgets` | `label`, `button`, `edit`, `checkbox`, `radio`, `listbox`, `combo`, the menus, `tabs`, `msgBox`, `toast`, `progress`, `slider` |
| `business` | `grid` and its columns, `tree`, `datePicker`, `numberEdit`, `inputBox`, `progressBox`, `Date` and its procs, `fileDialog` |
| `files`, `filewidgets` | the folder model, `filePicker`, file jobs |
| `imaging` | `Bitmap`, `decodePng` / `decodeJpeg`, `encodePng` / `encodeJpeg`, `loadPicture` |
| `platform`, `uirelays/services` | `openUrl`, `openFile`, `places`, the clipboard, `dataDir` |
| `charts`, `report`, `pdf` | the chart kinds, reports, `printPdf` |
| `http`, `db`, `secrets` | `httpRequest`, `openDb` / `exec` / `rows`, `saveSecret` / `loadSecret` |
| `uirelays` | the relays a driver fills (a new relay is optional: drivers without it keep working) |
| tools | `retrokit new / run / web / apk / small`, `retroapk`'s options |

## Still moving

Newer, or still finding their shape: they may be renamed or change
their parameters in a minor version.

| Module | Why |
|---|---|
| `system` | new in 0.30: the calls may still be gathered differently |
| `update` | new in 0.30 (the update file's fields are settled; the procs may grow options) |
| `capture`, `mediasession` | the camera's and the media keys' events may gain fields |
| `view3d`, `gltf`, `tilemap`, `geo`, `mvt` | the 3D view and the maps grow with each release |
| `photo*`, `dock`, `toolcustom` | Retro Atelier's parts, shared with apps as they settle |
| `xmpp`, `omemo`, `mime`, `mailimport`, `richedit`, `spell` | Retro Mail and the communicator's parts |
| `designer` and the designer's file format | Retro Designer is young |
| the web build (`retroweb` options, `Retro.boot` options) | the page's side grows with the browsers |
| `inspect`, `drive`, `driveclient` and the driver's commands | new in 0.36: the panel's lines and the commands may grow (an answer only gains fields) |
| the Apple audit's parts: `secondaryText`, `goodInk`, `smallText`, `moreContrast`, `macTextKeys`, `macRoleOf`, `contentSizeScale`, `systemText` | new in 0.95: what they reach for (the schemes, the systems' settings, a Mac's menu) may grow |
| the newer looks' parts for a control of your own: `liftedFace`, `focusHalo`, `softRoundRect`, `elevation`, `pressShape`, `pressLight`, `rimLight`, `motionFor`, `pillRadius`, `pictureEdge`, `MobileStyle`'s tokens | new in 0.93 and 0.94: they take more options as the looks grow; what they draw follows the looks |
| `glue`, `gluemarks` and a Retro package's folders (`retroGlue`, `glueCall`, `onGlue`, `glueView`; Java's `RetroGlue.post`, `view`, `forget`; the page's `Retro.glue`) | new in 0.96: Retro packages may need more ways in (iOS's views); what is there keeps its shape, as packages are built against it |
| `uirelays/drivers/winimport` (`winapi: "user32"`, in place of `dynlib` for Windows' functions) | new in 0.96.1: it keeps its shape; Windows' DLLs without an import library in MinGW stay `dynlib` |
| `player`, the WASI and Player builds (`retrokit web --wasi`, `--player`, `retrokit play`) | new in 0.96: the imports a Player app may use grow with the page's |
| `feed`, `picture` (`feed`, `Feed`, `picture`, `listVideo`, `pictureBudget`), `memo`, `lru` | new in 0.97: their names and parameters stay; what they keep and when they decode is tuned from release to release |
| `game` (`gameScreen`, `gameSteps`, `Sprite`, `drawSprites`, `pad`, `TileLayer`, `moveBy`, `Particles`) | new in 0.97: a game's parts will grow (more controllers' buttons, rumble, sounds of its own); what is there keeps its shape |
| `motion`'s `animate`, `animateChanges`, `keyframes`, `ease`; `lottie` | new in 0.97: `lottie` draws more of the format as it grows (masks, mattes, trim paths); a file it drew stays drawn the same |
| `drawBitmapPart`, `ui.keysHeld`, `placeGlide`, `smallTargets`, `inputToScreenMs`, `RETRO_STRICT` | new in 0.97: for a control or a tool of your own; they keep their shape |
| `flowkit` (`unlocked`, `bought`, `allowed`, `signedIn`, `updateFound`, `fetchedUpdate`, `downloaded`, `keepChanges`) | new in 0.98: more of the kit's waits will come as steps; what is there keeps its shape |
| `powerwatch` (`followPowerSaving`, `savingNow`, `pretendPowerSaving`, core's `wakeFloorMs`) | new in 0.98: how few frames a saving device gets may be tuned |
| `openFace`, `fontMapped` | new in 0.98: more kinds of font may be mapped instead of read |
| surfaces and their inks (`InkSurface`, `beginInk`, `endInk`, `withInk`, `hereInk`, `hereMuted`, `hereFace`, `inkOver`, `readsHere`), `feedRow`, `takeHold`, `keepPress`, `warmFont`, `leftOut` | new in 0.99.46: their names and parameters stay; which color a surface has follows the looks |
| the words that read and the system's sizes: `secondaryText`, `goodInk`, `smallText`, `moreContrast`, `macTextKeys`, `macRoleOf`, `contentSizeScale`, `systemText`, `fontSizeOf`, `desktopFontScale` | new in 0.95: their colors follow the schemes and the guidelines; a system's size is read where more systems say it |

## How a change reaches you

- **CHANGELOG.md** names every change to a public proc, type or option,
  under the version that makes it, with what to write instead.
- **Deprecated before removed**: a settled proc that goes is first marked
  `{.deprecated: "use X".}` for at least one minor version (the compiler
  says so where you call it), then removed.
- **A changed meaning** (same name, different behaviour) is never done to
  a settled proc: it gets a new name.
- **Files the kit writes** (settings, thumbnail caches, the database's
  tables of Retro Mail, saved documents) are read by later versions; a
  format that changes carries its version and is converted on reading.

## Checked at every release

`docs/api.txt` lists what the kit exports, a line a name: every module the
docs tell an app to import, each proc, template, macro and iterator with its
parameters and what it gives, each type with its exported fields or an
enum's values, each constant and variable. It is the last release's list.
Before a release, `python3 tools/apicheck.py check` compares what the kit
exports now with it and names what an app that used it would no longer
build with:

- a proc gone, or one that no longer takes what it took -- one of the same
  name must take the same parameters, in their order and of their types,
  and give the same; parameters added after them with a default are fine;
- a type, a constant or a variable gone; a field of an object, or a value
  of an enum, gone.

A name moved to another module an app reaches through `import retroui` is
still there. A name spelled again another way is the same name to Nim (all
but its first letter, without `_`, in any case): kept; and since 0.99.20 the
check fails when the kit spells one name two ways (`checkBox` beside
`checkbox`). A result now given as kept (`lent T` for `T`) builds as before. What is taken out on purpose (deprecated for a release first,
as above) is named in `docs/api-breaks.txt` with why, and the CHANGELOG
says what to write instead. Then `python3 tools/apicheck.py write` makes
the list again for the next release.

## Before 1.0: the deprecated names gone (0.99.20)

0.99.20, the 1.0 candidate, took out the 33 names deprecated from 0.87 to
0.99.16 -- the Matte look's, the old fonts', `Feed`, nnet's `NetError`, the
Vulkan relays' -- each in `docs/api-breaks.txt` and in the CHANGELOG with what
to write instead. 1.0 starts with none deprecated.

0.99.31 took out what was left: `takePress()` (the old form since 0.99.4 --
a call to it now says, as it builds, to write `takePressIn(r)` or
`takeAnyPress()`), `RETRO_WINDOW_SURFACE` and `setWholeWindowSurface`
(Android's views are in the picture always), a photo layer's `hiVer` and
`hdrVer` (kept for old code, never read), the look named `matte` in
`RETRO_LOOK` and in a saved look (Glass since 0.87), `vkgl` in
`RETRO_GPU_API` (since 0.99.6). And Nim 2.2: the kit needs Nim 2.4.4 or newer.

## After 1.0

Semantic versioning: 1.x keeps every settled and every moving part that
1.0 has (a moving part that is not ready stays out of 1.0, or is marked
experimental in its documentation); anything that breaks waits for 2.0.
