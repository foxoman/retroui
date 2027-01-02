# Check your work, find what is wrong

(Retro Nim UI 0.99.63 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

Looking at what you made, testing without a screen, driving the app by its controls' names,
and the mistakes that come up most.

## New in 0.99.37

- A macOS app built with 0.99.35 or 0.99.36 crashing at its start ("SIGSEGV" in
  `systemDarkMode`, `CFPreferencesAppSynchronize`): fixed in 0.99.37; with those releases,
  `RETRO_SYSTEM_DARK=0` (or 1) or a theme of the app's own skips the read.
- Something wrong on the screen of a Mac with `RETRO_MAC_IOSURFACE=1` (upside down, colours
  off, not updating): leave it unset (`drawRect:`, the default) and say which Mac in the issue.
- Something drawn wrong on Direct3D only: try `RETRO_D3D_BUILT=0` (the shaders compiled on the
  device by Windows' own compiler, as before) and say which in the issue.
- A frame late but the app's code short: the report says how much of it the thread did not run
  (the system ran something else, storage, a lock) -- not the app's to cut.
- A list that stutters while it scrolls: "judder while a page moved" in the report, in device
  pixels (`judderStats()`).
- `tools/restallocs.sh app@Page` counts allocations at rest on one page; text made each frame
  (`$n`, `&`) is the usual find -- `keptText(key, body)` passed straight to the control.

## New in 0.99.36

- A shape on the GPU a level off the CPU's at its edge, or a GPU that draws a shape wrong: try
  `RETRO_GPU_PATHS=0` (masks made on the CPU, as before) and say which GPU in the issue.
  `RETRO_GPU_COVER=0` and `RETRO_GPU_JOIN=0` likewise for something hidden or drawn in the wrong
  order on the GPU only.
- A soak's "held" count of an app with an image in two windows: count each document once in
  `heldAccounted`.

## New in 0.99.35

- "SLOW TO SHOW" in the speed log: a page's first frame each time it is shown -- counted apart
  now (`PageReport.shows`, `showMaxMs`, `slowestShow`): make what that page works out on its
  first frame lighter, or keep it.
- A view that never moves its pixels when scrolled: `scrollMoveWhy` says why, `flatMiss` what was
  under it that was not one colour (draw it clipped to its own place).
- The terminal driver under kitty sends only what changed (`RETRO_TERM_EDITS=0` the whole frame,
  for a terminal that draws an edit wrong).

## New in 0.99.34

- A frame as text: `frameText()` (indented, each control's kind, name, value and states);
  `matchesFrameText("tests/frames/form.txt")` writes it the first time and gives a diff when it
  changes (`RETRO_TEXT_WRITE=1` takes the new one). Needs `accessKeep = true`.
- F12 (a debug build) names the line that made the control under the mouse; Ctrl+F12 opens it
  in your editor (`RETRO_EDITOR`, `VISUAL`, `EDITOR`).
- Over SSH with no display: `RETRO_DRIVER=term ./app` (kitty's pictures, else coloured cells).

## New in 0.99.15

- A release build that crashes: build it again with `--lineTrace:on --stackTrace:on` (still
  `-d:release`): the trace names the line.
- Under Valgrind: `nim c -d:useMalloc --debugger:native`, then `valgrind --error-exitcode=9 ./app`
  -- `RETRO_SMOKE_FLAGS` and `RETRO_SMOKE_WRAP` run the kit's smoke test so
  (`tests/smoke/run.sh`). Under ASan: `--cc:clang -d:useMalloc --passC:-fsanitize=address
  --passL:-fsanitize=address`.
- `RETRO_SCRIPT` takes `frames:N`: N frames with nothing changed; `nodialog` (0.99.23) fails when a
  dialog or sheet is open -- an app's start shows none.

## In detail

- **Use it from outside, by its controls' names:** `RETRO_DRIVE=7000 ./app
  &`, then `retrokit drive 7000 tree`, `click "Save"`, `click 120,40`,
  `type "Ada"`, `key ctrl+s`, `set "Name:" Ada`, `wait "Saved" --timeout
  3000`, `frames 60`, `report`, `memory` (0.99.61),
  `lowmemory`, `gpulost`, `background 5`, `size 892x412` (0.99.62), `quit` -- each answered once the app has done it (exit 1 when it
  could not). From Nim: `retroui/driveclient` (`driveConnect`, `ask`,
  `request`). In a headless test of your own, `accessKeep = true` and
  `findNode(accessLast, "OK", {arButton})` / `nodeRect` find a control by
  name. Give a control without a label before it a name
  (`accessName "Celsius"`) so readers and drivers can find it; one you draw
  yourself (`interact` and your own drawing) gets `accessNode(arButton,
  "Play", id = id, r = r)`, or at least a `tooltip` -- its first line names
  it. `drag 300,300 700,500` presses, moves and lets go (a stroke on a
  canvas). A task of an app, checked through its window: a file in
  `tests/drive/tasks/` (the driver's words, `expect`, `file`, `restart`),
  run by `sh tests/drive/tasks.sh APP`. A node's
  id (`"node": 1234` in JSON) finds it exactly; a name alone prefers a
  control to a label of the same text. Retro Designer's View > Names and
  Tab Order shows the stops of Tab and the unnamed controls.

- From the command line, any app: `RETRO_SCRIPT="click:Add;type:Milk;key:enter"
  RETRO_SNAPSHOT=out.png ./app` (steps, then its picture, the app ended; 1 when
  a step fails); `RETRO_PLAY=...` plays them in the window (a demo film). Steps
  also `click:@X,Y`, `drag:NAME>@X,Y`, `wait:SECONDS` (as they pass),
  `scroll:SECONDS[:NAME]` (a finger's swipes), `report:FILE` (the frame report):
  a self test on a phone in one line (0.99.9). A space at a step's end or start is `\ ` (0.99.61: `type:two\ `).
  What Android does to an app, on any system (0.99.62): `lowmemory:critical` (or `low`), `gpulost`, `background:5`,
  `size:892x412` -- each ends once the app has drawn again, and fails with why after five seconds.
- A phone's keyboard on a computer (0.99.61): `RETRO_KEYBOARD=300 ./app` (with `RETRO_TOUCH=1`), `simulateKeyboard(300)` in a test: up while a
  text box has the focus, plain keys drawn; `keyboardUp`, `keyboardRect`, pages and sheets go by it.

- An app an agent works (`retroui/drive`, `retrokit mcp`, an assistant): mark what it must not do
  alone with `agentConfirm("Deletes the message")` before the control (or `agentAsks(what):` round
  a part), a value it may fill but not read with `agentSecret()`, a part it must not see with
  `agentHidden:`; set `agentAllow` to ask your user, else such a command is refused. `byAgent()`
  tells the change came from an agent.
  `GlossOnyx` is Gloss's third scheme (black, crimson; a floating tab bar and pill buttons:
  `glossOnyx()`). Glass draws cards with `glassPlate(r, radius)` and the lit, glowing blue with
  `glassBlue(r, radius)` (`modernGlass()`: Glass itself). Its modern glass effect
  (`glassEffect`, on by default; "Glass effect" in Appearance): the tab bar a glass capsule
  floating over the content, which runs under it and scrolls its end out from under it
  (`ui.floatInset` -- the page and panels do it themselves), the navigation bar, a search bar
  under it and the status bar one band of glass over the content -- put the page in a plain
  `beginPanel(-1, key, plain = true)` (or a `pageView`) right under them and it scrolls up under
  the glass, seen through it blurred --, the bars' buttons glass, menus, dialogs, sheets, alerts
  and the side menu glass with lit edges; `glassSurface(r, radius)` draws a pane of it for an
  app's own floating part (`glassRim`, `glassFx()`; `glassBandFace(r)` a bar's glass). On a touch
  screen in the newer looks every scroll bar is a thin line over the content (`overlayBars`);
  `scrollBarFor(..., overlay = false)` keeps the bar where a finger doesn't move the view. On Android and iOS Glass and Gloss
  are the phone's (`phoneLook()`): touch sizes on a tablet, dialogs as pages; and the look's own
  colors follow the system's dark theme (`systemColors`, on there and on a Mac by default;
  `followSystemColors()` runs in `appFrameDone`) -- don't fix a phone app to a light scheme.
  The default look is Classic on computers and the web, Glass on Android and iOS (0.95; set
  `uiLook` before the app starts for a look of the app's own). In Gloss a scheme not of its
  own (`glossOwnScheme()`) colors the bars, the tab bar and the side menu; the status bar
  over the app's bars is the top bar's color, darker (`statusBarColor()`).

- 0.99.4: a debug build says on stderr, once and with your line, a control asked over controls
  asked before it that it takes the presses of (`pressWarnings`): ask it with `whole = true`
  when they are its parts, or in `covering(interact(...))` when it is meant to cover them (a tap
  over a video); a smaller control asked before a bigger one it lies in keeps its presses
  anyway. `showPresses()` (`RETRO_PRESSES=1`) draws what took the last press (`lastPress`).
  Tests: `setTestMode()` or `RETRO_TEST=1` (the window exactly `RETRO_SIZE`, nothing kept).
  Scrolling: `scrollFeel` (`platformScrollFeel("ios"|"android"|"desktop")`, `RETRO_SCROLL`);
  `scrollSnap(id, every, paging)` or `scrollSnap(id, stops)` before `scrollPan`. Pictures by
  address for drawing of your own: `pictureBitmap(src, w, h)` (nil while it comes; `keep = true`:
  asked once), `pictureAt(r, src)` -- in a `memo`'s code too (0.99.16: the memo knows them);
  `pictureError(src)` says why one never came; `ShelfItem.src`. `heroBanner(count, item = proc (i): HeroItem, key)`
  (`HeroHit`: hit, action, shown), `titleCard(TitleCard(title, meta, plot, src, actions))` in a
  `bottomSheet` (the key pressed), `waitFor(key, ready, timeoutMs, what = "The list")`
  (`wsWaiting`, `wsLong`, `wsRetry`: ask again). `posterShelf(..., snap = true)`.
  Video: `videoView(url, ..., headers = [("Referer", r)])`, `preloadVideo(url, key)`,
  `videoTracks(key)`, `chooseVideoTrack`, `setVideoText`, `videoCue` (macOS, iOS);
  `videoSurface(key, r)` (Android: a Surface any player draws into,
  `org.retro.RetroMedia.surface(key)`), `drawPlayerVideo(key, avPlayer, r)` (macOS, iOS).
  `notify(..., actions = ["Pause", "Cancel"], inPlace = true)` (Android: the app left where it
  is). `retroapk --maven-mirror:DIR --maven:...` once, then `--maven-repo:DIR --offline`;
  `--game-loop` (Firebase Test Lab); `--no-crash-names`; `--small` (for size), `--size-report`
  (what takes the room, 0.99.9). The code's way to `RETRO_` settings:
  `setTouchScreen`, `showStats`, `setPhoneCaption`, `setAccessTree`, `pretendSystemDark`,
  `setSpellCheck`, `setSecretsFolder`.

- Compile and run it; look at it. On a headless Linux, under `Xvfb` (with
  no window manager the window sits at the top left, so crop the screen to
  the app's size):

  ```sh
  Xvfb :99 -screen 0 1280x900x24 & sleep 1
  DISPLAY=:99 ./app & sleep 2
  DISPLAY=:99 import -window root -crop 640x480+0+0 +repage shot.png   # the app's width x height
  ```

- Headless tests: the kit's fake driver (`tests/harness.nim` in the repo:
  `fakeDriver()`, `startApp`, `run()`, `click`, `key`, `px(x, y)`) drives an
  app without a screen.

- Try the text at the sizes people choose: `setTextScale(200)` (or the system's own setting:
  the app follows it) -- rows grow, nothing that matters is cut, nothing overlaps.

- `RETRO_SIZE=420x840 RETRO_TOUCH=1 ./app` tries a phone's size on a desktop;
  `RETRO_TOUCH=1` alone is a tablet (finger-sized controls: Android's and iOS's have
  them in every look but Classic), `RETRO_TOUCH=1 RETRO_CONTROLS=auto` a laptop with a
  touch screen, or a tablet in Classic (a finger, a desktop's sizes). Try both. Put
  `appearanceSettings()` in the app's settings so users choose their sizes.

- A finger's press just beside a small control is its, as if 44 points across
  (`TouchTarget`); a tap moved 8 points (`TouchSlop`) is a drag; a long press is
  the right click (on a word in a text box: the word chosen; on a list's row:
  that row). A control of the app's own: every clickable part through
  `interact`, its hover only for `hit.showsHover`.

- Look at what you made in every look it runs in, light and dark, then put it to the design
  check (docs/hig.md, "Before you keep a choice"): the kit's own controls and shapes, one main
  action a screen, every state there, each effect doing a job (remove it in your head: nothing
  lost, remove it), movement that explains and is short (`motionFor`), shapes that fit inside
  each other (`pillRadius`), text that reads (4.5 to 1), real content. A form: labels on every
  box, `inputField(check = ...)` and `checkFields()` on Save.

- Which chart for which data (`chart` and its `ChartKind`): a trend over time, `chLine`; a few
  categories compared, `chBar` (long names: `chBarH`; more than 15: a `grid`); parts of a whole,
  `chStacked` (`chPie` or `chDonut` for two to five parts only); how values spread,
  `chHistogram`; two measures against each other, `chScatter`; one number and its target,
  `chGauge` or `chBullet`, or a `kpiTile`; fewer than four values: the numbers, not a chart.
  Where the numbers matter, a `grid` of them beside it; color never the only key (the legend's
  names, `dataLabels`).

- A `col` in a plain `row` takes all the room left, so what comes after it
  (a combo, tool buttons) is squeezed to nothing: give the row its widths,
  `row([40, -1, 0])` (a picture, the text, then the control at its own
  width). Two panels in a plain `row` are the same: `row([-1, 130])`.

- Keeping state in a local inside the frame block (it resets every frame).

- The same control drawn twice in a loop without `withId` (they share state).

- Calling controls outside the `app` block (or outside `beginFrame` ... `endFrame`).

- Guessing a parameter name: check the signature in the source or docs.

- `takePress()` is gone (0.99.31): a control of your own takes its press with `takePressIn(r)`
  -- only where nothing drawn after it over the press takes them --, a press anywhere (a sheet
  closed by a press beside it) with `takeAnyPress()`. The old form fails to build, saying so;
  a control drawn as parts on its whole place asks `interact(id, r, whole = true)` for the whole.
  The press goes to the control drawn last: a tap meant to take a picture's or a row's presses
  is asked after it, in `covering(...)`.

- A warning "the control asked at app.nim(42) covers N asked before it": that control takes
  their presses. Give it `whole = true` if they are its parts, `covering(...)` if it is meant to
  cover them, or draw it on a layer above.

- Drawing a button, a panel or a number box by hand to change its colour,
  its text or its height: it loses the keyboard, the focus ring and the
  screen reader. Use the control's options (looks.md, docs/customizing.md),
  a `ControlStyle` (`styled(buttonStyle, s): ...`), or `control(id, r, role,
  label)` for one that is truly your own.

- Setting `ui.m.pad = 0` every frame to fill the window, and sizing content
  from the window to set the window's size from it: use `setBareWindow(true)`
  once, and size the window from what the content needs, not from `ui.w`.

- A shortcut written only in `menuItem(..., "Ctrl+S")`: it is a label; handle it
  with `hotkeyPressed("Ctrl+S")`.

- Passing `RetroCredit` to `aboutBox`: it is there already (it would show twice).

- `setTextScale(100)` (or any fixed size) as the app starts: it throws away the text size the
  person chose for every app. Use `setBaseTextSize` for your app's own 100 %, and let
  `appearanceSettings` change the rest.

- Secondary words (a date, a count, a hint) in `th.gray`: that is the grayed color, for what
  can't be used now, and it is too faint to read in most schemes. Use `secondaryText()`.

- A menu written twice, once for the Mac (About in the app's menu, Settings…) and once for the
  rest: write it once, as on Windows -- the kit places About, Options and Exit on a Mac.

- Driving an APK with `--es RETRO_DRIVE 7000` built without `--debuggable`: it takes only the
  look's settings from its start. Build it with `--debuggable`.

- Expecting `grid` to sort the data: it reports the header click (`ev.sorted`);
  you sort.

- Using the old name `retro` (`import retro`, `nimble install retro`): the package
  and its modules are `retroui` (`import retroui`, `import retroui/http`).

- A text box without a label before it (or an icon-only tool button without a
  tip): a screen reader reads it as nothing. Put the label first, or
  `accessName("...")`.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Guessing a parameter's name | a compile error, or a wrong default | the signature in `src/retroui/*.nim` or docs/controls.md |
| Calling controls outside the `app` block | nothing drawn, or a crash | in the block, or between `beginFrame` and `endFrame` |
| A warning "the control asked at app.nim(42) covers N asked before it" | it takes their presses | `whole = true` for its parts, `covering(...)`, or a layer above |
| A shortcut only written in `menuItem(..., "Ctrl+S")` | it is a label: nothing happens | `hotkeyPressed("Ctrl+S")` |
| Catching only `IOError` round a file the user opened | a damaged file's own error ends the app | `except CatchableError as e`, and show `e.msg` |
| A crash in a release build read without line numbers | only proc names | `--lineTrace:on --stackTrace:on` |

## In five lines

1. Run it, look at it, in every look, light and dark.
2. `tests/harness.nim` drives an app with no screen.
3. `RETRO_DRIVE`, `RETRO_SCRIPT` find controls by name.
4. Text at 200 %, a phone's size, fingers: `setTextScale`, `RETRO_SIZE`, `RETRO_TOUCH`.
5. Crashes: `--lineTrace:on`; memory: Valgrind and ASan.
