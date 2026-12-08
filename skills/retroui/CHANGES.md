# What changed for app writers

The skill's own notes, release by release, newest first: what to call now, what to stop doing.
The whole list of every change is the kit's CHANGELOG.md.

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
