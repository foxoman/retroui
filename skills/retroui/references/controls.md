# Controls, layout, files

(Retro Nim UI 0.99.63 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

What to draw and where: the rules of immediate mode in full, rows and columns, the controls
by kind (docs/controls.md has every one of them with its picture), a control of your own, a sheet
of your own, files, settings and CSV.

## New in 0.99.54

- **A pen's or a finger's line**: `for p in pointerPath(): line to (p.x, p.y), p.pressure` while `ui.mouseDown`, not `ui.mx` alone:
  a quick stroke has several places between two frames. `ui.penButton` (1, 2): the button on its side; `ui.eraser`: its other end.
- `setBackPreview()` (Android 14 on): Back at the first page shows the home screen and leaves the app in the background. Ask for Back only
  where you would take it: `if page > 0 and backPressed():`.
- In a thread or a job of your own: `loadPicture`, `encodePng`, `decodeJpeg`, `addFile` need no `cast(gcsafe)`.

## New in 0.99.53

- `keepsKeys: if button("Translate"): ...`: controls that leave the keyboard, the focus and what is chosen where they are --
  in a text box, in a web page under the app; a menu opened in it too.
- `pressedBeside(r)`: a press anywhere but on `r`, on a web page under the app too. `popupFoot()`: the lowest a card may reach.
- `button(..., w = -1)`: up to the line's end. `interact(id, r, holdToo = true)`: a press held long still counts.
- Dialogs: a page of the app on a phone, a box on a tablet (`dialogPages`: `dpAuto`, `dpPages`, `dpWindows`).

## New in 0.99.49

- A control of your own whose rows or page run to its edges: `let v = beginView(r, ui.theme.field)`,
  `pushClip(inset(r, 1))`, draw, `popClip()`, `endView(v)`: every look's frame, its corners rounded over
  what you drew. A header or a gutter in it: `viewBand(v, part, color)`. Drop `fill` + `fieldFrame`.
- Its scroll bar within that frame: `scrollBarFor(id + 9, id, viewBar(r), true, y, maxY, page, step,
  paint = not glassLook())`, the face, then `if glassLook(): scrollBarPaint(id + 9, viewBar(r), true, y,
  maxY, page)`; the rows `barRoom()` narrower. `panel` and `scrollPanel` do it by themselves.
- Right to left: a tick, a clock or a logo you draw goes in `unmirrored(r): ...`; no `if ui.rtl` round a
  place (the window mirrors it).
- `slider(v, 0, 100)`: no marks in the newer looks; `ticks = 5` for marks in every look.
- `&` letters are underlined while Alt is held in the newer looks (Classic: always): leave them in the
  labels. `accessLetters = alAlways` only when the user asks.
- A chart's first series is the accent's color in the newer looks; `ChartOpts(palette: ...)` for a brand's.
- A PDF's table of contents: `openPdf(data).outline` (`retroui/pdfread`), `openPdfView(path).outline`:
  `title`, `level`, `page` from 0, `x`, `y`; `goToPage(v, e.page)`.
- `changed(bitmap, rect)` works for a picture drawn turned, in part or over a mesh too: drop a whole
  `changed(bitmap)` that stood in for it.

## New in 0.99.48

- **`height = -1`, `rows = -1`, `lines = -1` leave room for what you write under them** -- a row of
  buttons, a `recordNav`, a line of words --, in columns, tabs, groups and splits. Drop
  `height = remainingH() - dp(40)`. In a control of your own `canvas(0, fillH())` (once, right before it is
  placed); `remainingH()` is all that is left, for a window drawn whole. A long page under it, or two of
  them in one column: all that is left, the page scrolls.
- `gridOf`: numbers at the right, as `formOf` writes them.
- Spelling: `import retroui/spell`, then `edit(s, spell = true)`, `editArea(s, spell = true)`; every
  box of several lines: `setSpellBoxes()`. In text you draw: `squiggle(x, y, w, spellRed(), clip)`.
- `link("Our site", url = "https://...")`: opened by the kit, a real link on the web (its menu, a
  new tab). A `link` with no `url` is a button of words, as before.
- A button narrower than its words cuts them with "...": give it room, `retrokit check` finds it.
- On a touch pad lists and pages follow the fingers by the pixel. A scroller of your own:
  `scrollWheel`, which does it; `ui.wheel` alone still comes in notches.

## New in 0.99.47

- `if tableRow("Account"): ...`, `if swipeRow("Note", ["Delete"]): ...`: a row in an `if` is its
  press, as a button's; its other parts by name (`let h = tableRow(...)`, `h.info`).
- A thread: `let lines = threadLines(depths)` as the replies change; then for each row

```nim
let h = threadRow($r.id, depths[i], lines[i], replies = r.answers, folded = r.folded):
  label(r.by, bold = true)
  if not r.folded: htmlBlock(r.html, selectable = true)
if h.fold: fold = i                       # (the app leaves the folded answers out, after the loop)
if h.held: openPopupMenu("reply", ui.mx, ui.my)
```

- A page over one pane: `paneSheet(webOpen, "web"):` the pane's own page, `do:` what is in the card;
  the other pane stays in use.
  A `webView` in it once `paneSheetAt() >= 1` (it has stopped moving). `if paneSheetClosed("web"): ...` the frame the user
  closed it; `paneSheetWide: drawBitmap(...)` for a picture from side to side of the card.
- `feedRow(id, unread = true): ...`: a dot before it. `toolButton("Bold", checked = bold)`: on.
- `badge` and `statusPill` keep their own width in a `field` or a fixed cell; a `button` fills it --
  put it in a `row:` to keep its own.
- A panel, a list, a grid stops at its own place under any bar of yours: no clip of your own.

## New in 0.99.46

- `dropArrow(cx, cy)`: the arrow of what opens, as the look draws it; `boxChevron(r, hot, down,
  enabled)` with its veil, for the end of a box; `slideBar(r, at, key, hot, down, enabled)` a
  slider's bar and knob for a player or a range of your own; `dropFace(r)` the
  face of what drops from a box.
- An `expander` and an `accordion` have their chevron at the end in the newer looks; a `splitButton`
  is one face with a line in it.
- **The ink of what you draw is the surface's**: `hereInk()`, `hereMuted()` softer, `hereFace()`
  under it -- on the page, an `appBar`, a chosen `tableItem` or `feedRow` alike. A face of your own:

  ```nim
  roundRect(r, float(dp(12)), brand)
  withInk(inkOver(brand), brand):       # (labels, icons and links on it read)
    label "Tonight"
    discard button("Book")              # (the look's dark one on a dark card: `schemeOn(brand)`)
  ```

  A color of your own as words: `readsHere(green)`, kept where it reads, else moved till it does.
- **A feed's row is `feedRow`**, one call that owns its press (tap, swipe, hold, scroll -- the order
  in docs/hig.md, "One press, one owner"):

  ```nim
  for i in feed(stories.len, news):
    let s = stories[i]
    let h = feedRow(s.id, selected = s.id == open, read = s.id in seen, trailing = "Save",
                    leading = "Hide", menu = ["Save", "Copy link", "Share"]):
      label(s.site, color = hereMuted())
      paragraph(s.title)
    if h.clicked: shown = s.id
    if h.done == sdLeft or h.action == 0: save(s)
    elif h.done == sdRight: hide(s)
  ```

  Every option by name; the first argument is the item's own key. A control of your own on it:
  `keepPress()` when its drag has begun, `takeHold(r)` for its hold.
- `split(pos, -1, 240, 400): ... do: ...`: the least each side is left, those and `pos` in design
  pixels (`split(pos, -1)`: pixels); the bar answers the arrows, Shift, Home and End.
- `openPopupMenuBeside(key, r)`: a menu over `r`, or under it, never on it.
- `htmlBlock(..., selectable = true, menu = ["Reply with quote"])`: `e.selected` when the chosen
  text changed, `e.selection` it, `e.picked` your item.

## New in 0.99.45

- Cells of one size that scroll -- a wall of posters, channels, icons, a list of rows of your
  own -- are `visibleCells`, never a grid of `row`s with arrow keys of your own:

  ```nim
  scrollPanel(-1):
    for c in visibleCells(films.len, cellH = dp(240), cellW = dp(150), key = "films"):
      poster(c.r, films[c.i], c.hit.down)        # (drawn at c.r)
      if c.hit.clicked: open(films[c.i])         # (a tap, Enter or Space)
  ```

  Only the cells in view are yielded; the arrows, Home/End and Page Up/Down move between them and
  scroll the one reached into view; a TV remote's D-pad too. `cellW = 0`: one a row (a list).
  `key` keeps two of them on one page apart.
- `memoAgain("key")`: a `memo`'s code run again though its inputs are the same (what it read
  changed in a way they don't show); `memoAgain()` all of them.
- A chat's box: `let e = composer(draft, "Ask anything", busy = answering)` -- one line 44 points
  high growing to `maxLines`, a + (`e.attach`), send (Enter too; `e.sent`, `e.text`, the box
  emptied), stop while busy (`e.stop`); Shift+Enter a new line. `workingDots("Working")` while
  the answer comes.
- A side menu's group that folds: `if sideMenuSection("Recents", showRecents): ...` its items.
- The look's bar with any controls of yours: `appBar: row([0, -1, 0]): ...` (tool buttons, a title
  of two lines; `barInk()` for words you draw); a band of your own to the pane's edges:
  `bleed(place(0, h, fill = true))`.
- A row whose content you lay out: `let h = tableItem(story.id, chosen, read): label(...)...`;
  `tableHeader(title)` over cards; `swipeCommit(r, key, trailing, leading)` for a swipe that
  acts at once.
- In a feed's row a selectable `htmlBlock` chooses with a drag or a long press; the row is
  tapped only when nothing was chosen. A control of your own on a row that does not use a
  click: `passClick()` gives it to the row.

## New in 0.99.44

The parts of web apps (`retroui/parts`, in `import retroui`) -- use them, don't draw them:

```nim
case buttonGroup(["&Copy", "&Paste", "Cu&t"])        # joined buttons: the one clicked, -1 none
of 0: copy()
else: discard
let ev = inputGroup(site, lead = "https://", trail = ".com", action = "Go")
if ev.acted: open(site)                               # the button, or Enter in the box
if otpEdit(code, 6): verify(code)                     # true when every box is filled
phoneEdit(country, number)                            # phoneNumber(country, number): "+968..."
multiSelect(["Breakfast", "Parking", "Pool"], wanted) # wanted: seq[int], in the order chosen
link("@foxoman")
hoverCard(260, 90):                                   # about the control just drawn
  label "Sultan Al Isaiee", bold = true
case navMenu(["Docs", "Components"])                  # the place whose panel is open
of 0: navPanel(380, 120): label "Introduction"
else: discard
var tapped = false
pressable("hotel:" & id, dp(56), tapped):            # a card pressed as a whole
  label name, bold = true
themeToggle(mode)                                     # 0 system, 1 light, 2 dark
maskedPicture(avatar, dp(48), dp(48), mkSquircle)     # mkCircle, mkStar, mkHeart...
marker("sold out")
statusDot("Online", stGood); statusPill("Failed", stBad, nfTimes)
let box = aspectBox(16 / 9)                           # a place that keeps its shape
carousel(slides, pics.len, dp(180)):                  # slides: CarouselState
  drawBitmapCover(place(0, dp(180), fill = true), pics[slides.slide])
stepTrack(["Build", "Test", "Deploy"], [ssDone, ssWorking, ssWaiting], ["42.3s", "", ""])
```

## New in 0.99.40

- Text cut to a width, drawn every frame: `elided(s, maxW)` (kept: nothing copied). A note's box
  as tall as its text: `editHeight(s, w)`; its lines as the box wraps them:
  `wrappedLines(s, editTextWidth(w))`.
- The focus to a box, typing going on after its text: `focusEdit(id)` (its `ui.lastId`).
- A `visibleRows` list scrolled to a row: `scrollToRow(n, key)` inside its panel.
- Gestures without keeping the press yourself: `swiped()` (which way a press let go far and
  straight went), `interact(id, r, sideways = true)` -- `hit.sideways`, `hit.dx`, `hit.swiped`
  for a row swiped away --, `hit.held` for a long press.
- An icon in a colour: `drawBitmap(r, b, tint = c, alpha = 255)`; a mask faded:
  `drawBitmapFaded(r, mask, a)`.
- A sheet in a tablet's column: `sheetCard(open, h, within = col)`, `sheetScrim(t, r, within = col)`.

## New in 0.99.39

- Mermaid: state diagrams (`stateDiagram-v2`: `[*]`, `A --> B : words`, `state A { ... }`,
  `<<choice>>`), class diagrams (`classDiagram`: members, `<<interface>>`, `<|--`, `*--`, `o--`,
  `..>` with `"1"` `"*"` at the ends) and entity diagrams (`erDiagram`: `A ||--o{ B : has`) are
  drawn as flowcharts are, in Markdown or by `mermaid(src)`.
- `label(s, size)` is the plain label in that size: its lines kept (no allocation a frame).
- A tool button switched on (`down = true`) shows the look's pressed face in the newer looks.

## New in 0.99.38

- A Mermaid diagram in Markdown: a fenced block in `mermaid` is drawn (`markdown`,
  `markdownView`) -- flowcharts, sequence diagrams, pies, Gantt charts; `mermaid(src)` draws one
  in the layout (`retroui/mermaid`; `layoutMermaid`, `drawMermaid`). A text it cannot read shows
  as code.
- Actions behind any row of your own drawing: `let a = swipeActions(r, key, ["Delete"],
  leading = ["Save"])` -- draw the row at `a.face`; `a.action` (the end's) or `a.lead` (the
  start's) say which was picked. `swipeRow` is built on it.
- `toolButton(glyph, "Saved", checked = saved, checkedGlyph = filledStar)`: a set state shown in
  the accent's colour (`tint` another), pressed to a screen reader.
- `settingButtons(title, buttons, chosen = mode + 1)` shows the chosen one.
- `setSplitLook(slQuiet)` once: splits' bars in the window's colour with a small grip.
- `typing()`: a text box has the keys -- check it before one-letter shortcuts (not
  `ui.takesText`). `entered()` right after `searchBox(q)` or `edit(s)`: Enter pressed in it.
- `heading` wraps when it is wider than its room.
- A phone app with its own top bar: `app(..., caption = false)` or `setTitleBar(false)` --
  the status bar's band stays in the glass looks (`titleBarShown()`).
- `webAvailable()` before offering a web page (an engine here, or Android's system view).
- Gone (deprecated in 0.99.37): `useVulkanVideo`, `useDmabufVideo`, `forceAccessTree`,
  `setGpuPaths`, `vulkanFramesOff`, `d3d11FramesOff`, `videoTextOff`, `accessOff`, `scrollPan2`,
  `loadModel3` -- their `set...` and new names.

## New in 0.99.37

- Frosted glass with a lens can fringe its rim's colours as glass does:
  `backdropBlur(r, 16, tint, corner = 20, lens = 24, dispersion = 0.6)` (0 none, 1 the most).
- `view3d` the CPU draws slowly (12 ms or more) is drawn at half size while it turns and whole when
  it stops: nothing to do; `setView3dLightMoves(false)` keeps it whole.
- `streamingText(t, key, back = bubbleColour)`: word-wrapped text that grows as it comes, what
  came since the frame before fading in (a model's answer, a log). Laid out as `paragraph`.
- A tab in text moves to the next stop, every 4 spaces (`TabStops`), not a fixed width.
- ✓, ✗, arrows, stars and boxes are in FreeSans: in a label they cost nothing more than a letter.
- `label joinText("Count ", n, " -- ", decimal(ratio, 2))`: a label's text joined from texts,
  numbers and `decimal(v, places)` into one the kit keeps -- no string made, a value that changes
  every frame. Pass it straight to the control (`let s = joinText(...)` copies it).

## New in 0.99.36

- Text cut short (`ellipsize`, `ellipsizeMiddle`, a label too narrow) never splits an emoji of
  several -- a family, a flag, a skin tone -- nor a letter from its marks; the caret steps over
  each as one (`clusterAfter`, `clusterBefore`).
- `spinner` and `skeleton`'s shimmer move by the time alone: the app's code runs four times a
  second while they turn, not sixty.

## New in 0.99.35

- A grid's first columns kept while the rest scroll: `grid(cols, rows, cell, sel, frozen = 1)`;
  cells chosen as a range and copied (tab-separated): `cellRange = true`, `ev.cells`,
  `ev.copied`.
- `calendar(d, months = 2, minDate = first, maxDate = last, noWeekends = true,
  disabled = proc (x: Date): bool = x in holidays)`; `calendarSize(2)` its size.
- `toggleGroup(["B", "I", "U"], on)` (`on: array[3, bool]`), `badge(count)`, `badgeDot(r)`,
  `copyButton(text)`, `avatarGroup(names, limit = 4)` (the one clicked), `keyCaps("Ctrl+K")`,
  `descriptionList([("Plan", "Pro"), ("Seats", "12")], columns = 2, bordered = true)`.
- `drawer(open, deLeft, 300): body` -- a panel from any edge (`deRight`, `deTop`, `deBottom`).
- A code editor asking a language server: `codeEdit(src, server = startLanguageServer("clangd",
  file = "main.c", languageId = "c"))` -- desktops only.

## New in 0.99.34

- A page that scrolls, its parts in a column of a reading width: `scrollPage("settings"): body`
  (`scrollPage(key, maxW, margin, bottomPad): body` -- all three, in order).
- Numbers dragged: `dragNumber(size, speed = 0.5, lo = 0, label = "W")`; `dragNumbers(pos)` two to
  four side by side, X Y Z W tabs (`labels = "WH"`, `""` none). A click types in it.
- A scheme the person makes: `var c = SchemeStarts[0].light; if schemeEditor(c, "colors"):
  ui.theme = schemeOf(c)`; `schemeCode(c)` the Nim line.
- A chat, a log: `var talk: Feed; talk.follow = true; for i in feed(msgs.len, talk): label msgs[i]`; it
  stays at its end, "N new" when scrolled up (`newBelow`, `toEnd`), `talk.older` for history.
- A frame as text for a test: `accessKeep = true; run(2); doAssert matchesFrameText("tests/frames/form.txt")`.

## New in 0.99.33

- A browser keeps its own keys over its page: `webAppKeys(["Ctrl+L", "Ctrl+K", "F9", "Ctrl+T"])`
  once, before the app (WebKitGTK, Android's WebView, GeckoView); `hotkeyPressed` then sees them.
- `commandPalette(open, query, items, busy = searching)` -- append results as they come; the
  choice stays. `sortableList`: Alt+Up / Alt+Down move the chosen row.
- `webSuspend(key)` lets a WebKitGTK page's process go (history kept); `webCapabilities()` has
  `wcZoom`, `wcFileChooser`. GeckoView: `geckoTracking`, `geckoExtensions`,
  `geckoInstallExtension`, `geckoRemoveExtension`, `geckoEnableExtension`.

## New in 0.99.32

- A dashboard's parts (`retroui/dashboard`, in `import retroui`), every look, light and dark --
  use them, never a ring or a tile drawn by hand:

  ```nim
  risen(0):                                           # (comes in as its page opens)
    surfaceCard("Memory"):                            # (as tall as what is in it; a line of its own:
                                                      # beginSurfaceCard(t, border = c, borderWidth = 1.5);
                                                      # over the page, the page in use: floatCard(open, h, key))
      cardTrailing: pill("Busy", warnColor())
      if ringProgress(used, 0, 100, inner = swap, caption = "in use").clicked: showGb = not showGb
  row([-1, -1, -1]):
    statTile("Available", tAvail, availFrac, goodColor())
  trendChart(trend, 0, 100, version = sampleNo)       # (glides left as each value comes)
  meterBar(0.7); busyBar(working); noticeCard(nfShield, "Root", "Needs root.", bkWarning)
  ```

  `legendDot(color, title, detail)`; `tableRow(..., meter = frac, meterColor = c)`; `countUp(v,
  suffix = "%")` for `drawTabular`; `beat(key)` / `pulse(key)`; `arc(..., to = c2, glow = 4)`;
  `beginSurfaceCard(onTap = true, elevation = 1)` / `endSurfaceCard()` for a card to tap. Left
  alone two seconds they jump, not glide (`liveMs(ms)` for a glide of your own): no timer of yours.
- Pages that slide: `bottomNav(places, page, transition = ptSlide)` (or `navRail`), then
  `navPages(page): case navPage ...` -- both pages drawn while it moves.
- A browser's parts (`retroui/shellparts`): `sidebar(open, width): body` (in a `row([0, -1])`),
  `sortableList(rows, sel, closable = true)` (sections, folders, dragged into order),
  `commandPalette(open, query, items)` (-2: what is typed), `peekWindow(open, expanded, title):
  body`. Two panes: `split(pos, -1, 160, 240): a do: b` (the least of each).
- `segmented` in a `tableGroup` fills the row; `row([-1, 0]): space(0); button("OK")` puts OK at
  the end; a bottom sheet's content is inset as a table row's words.

## New in 0.99.22

- `loadPicture` reads KTX files of ETC2 (`retroui/etc2`, `tools/etc2pack.nim`): `drawBitmap` draws
  them as any picture, the GPU keeping their blocks.
- `setDmabufVideo()` (Linux, `retroui/videotexture`, before the video opens): `videoView` and
  `drawVideoTexture` draw a VA-API decoder's pictures from the GPU's memory; opt in.
  `dmabufPictures` (0.99.23) counts those read in place: 0 means the decoder gave its own.
- A 2D canvas's gradients, even-odd fills and clipped groups (a Lottie's masks) are drawn by the
  GPU with the rest of its shapes; text and pictures in it still make it a picture.

## New in 0.99.21

- `webView` gives its event `lent`: `let ev {.cursor.} = webView(url)` (a plain `let` may copy
  it each frame). The kit keeps the event, its `url` and `title` set only when they change: a
  frame at rest makes nothing. On Android 10 and later, drawn with Vulkan, a
  page `inFrame` comes as the system's own drawing buffer, read by the GPU in place, where it was
  a copy of its pixels.
- `dock.coverRectsInto(list, area)`: `coverRects` into a list of yours, its room kept.

## New in 0.99.20

- `webFramesBySnapshot = true` (in `retroui/htmlview`): `webView(url, inFrame = true)` on macOS
  (WKWebView) and Windows (WebView2) too -- the system's view kept off the window, about ten of
  its snapshots a second drawn by the kit, a press, the wheel and typing given to the page as its
  own events (`webInputScript`). Off by default: a page that moves a lot is smoother as the
  system's view.
- `keptText(key, body)`: a text made once for its key at its place in the code -- a label joined
  from parts in every frame made only when its key changes (see `performance.md`).

## New in 0.99.19

- `webView(url, inFrame = true)`: the page drawn in the app's frame -- frosted glass over it blurs
  it, a panel that scrolls clips it, an animation moves it, the app's menus open over it with
  nothing hidden; presses, the wheel, a finger's drags and the typing over it go to the page. Linux
  (WebKitGTK off the screen) and Android 8+ (the page copied from under the app's picture); on
  macOS, iOS and Windows it is the system's view as without it. An engine of your own draws in
  the frame by giving `WebEngineProcs` its `frames`, `frame`, `picture` and `input`.
- On Android a page whose engine crashed (or was let go for memory) no longer stops the app: the
  page is made afresh by itself, three times a minute at most (`WebNativeState.gone`, for an engine of your own to say the same).

## New in 0.99.18

- `registerWebEngine("name", WebEngineProcs(show: ..., hide: ..., close: ..., nav: ..., run: ...,
  allow: ..., take: ..., snap: ..., permit: ...))` and `webView(url, engineName = "name")`: a web
  page shown by an engine of your own (a package's CEF, WPE WebKit) -- the system's is "system",
  registered by the kit; `webEngineNames()` lists those that can show a page here.

## New in 0.99.17

- `pictureFromBytes(data, maxW, maxH)` (`retroui/imaging`): a picture from a file's bytes in
  memory -- PNG, JPEG, GIF, BMP, WebP --; nil when they are none.
- `addNumber(s, v, decimals, thousands)` and `addDate(s, d)` (`retroui/business`): `formatNumber`'s
  and a date's text added in place -- a grid's cells with `cell(row, col, into)`, a status line.
- `accessName` is a template: its argument is made only while a screen reader is on.
- (0.99.43) After a control: `accessActions(["Archive", "Delete"])` -- what else it does, offered by
  the screen reader; the one asked is returned (-1 none). `testId("send")` -- what UI tests find it
  by, whatever its label's language.
- (0.99.43) Maps: `MapState(shapes: regionShapes("OM"))` -- a country's regions in place of the
  world, the same values, markers, zoom; `mapView(m, chosen = codes)` with `toggleChosen` after a
  click; the arrows go from region to region (Ctrl and the arrows move the view); `showPart(m,
  wpGcc, alone = true)` for a part of the world.
- (0.99.43) Text a user copies from a page of replies: `htmlBlock(html, selectable = true)` --
  dragged over with the mouse, a word by a double click, Ctrl+C; a finger held on a word, then
  its handles; Copy, Select all and Share in its menu. One block's selection at a time. Don't
  open the text in a read-only `editArea` to let it be chosen. (A log or a report as plain lines is what that
  is for: `editArea(log, lines = -1, readOnly = true)` -- a finger scrolls it, no keyboard comes, 0.99.57.) `htmlView` does the same by a finger
  now.
- (0.99.43) A feed's row held -- a long press, a right click --: `f.held` (as `f.tapped`): its
  menu. Don't read `ui.rpressed` and the row's rect yourself.
- A picture that comes outside a `memo` runs the page's code to be drawn; in one it is drawn into
  its place.

## New in 0.99.16

- Pictures in a `memo`'s code: nothing to do -- a `pictureAt(r, src)` not there yet is drawn into
  its place when it comes, the memo's code not run again; a `pictureBitmap` one runs it again
  once. `pictureBitmap(src, w, h, keep = true)` is asked once and stays asked for until it comes.
  `pictureError(src)` says why one never came ("HTTP 404", "this picture cannot be read").
- `sheetScrim`'s sheet is the dialog on top until the layer it was called on is popped -- what
  you draw after `popLayer()` is the page's again.
- A label of several lines or a wrapped one keeps its lines while its text, room and style stay;
  a string you draw from your state is yours to keep (`(n, text)`, made again when `n` changes).

## New in 0.99.15

- A sheet of your own has what the kit's sheets have round them in one call:
  `if sheetScrim(t, r): open = false` after `let (r, t) = sheetCard(open, h)` -- the page behind
  dimmed by `t`, a tap beside the sheet, Esc and the phone's Back close it, and while it shows it
  is the dialog on top (what is in it takes the input, the page under it none). `sheetCard(open,
  h, aboveKeyboard = true)` lifts it over the on-screen keyboard.
- A control drawn from pictures -- a game's panel, a chat's bubble, a skin, the user's own art:
  `ninePatch` (looks.md has the rule; `examples/skinned.nim` a skinned button). A control of your
  own names itself with `accessNode(arButton, label)` after `interact`, so a screen reader says it
  and `RETRO_SCRIPT="click:Play"` finds it.
- Ids of a kind and a label (`idOfLabel("tab:", name)`) make no string; `idOf("tab:" & name)`
  makes one every frame. The same id either way.

## In detail

- Controls are proc calls made **every frame**; there are no widget
  objects or callbacks. A control returns true when it was clicked or
  changed something: `if button("OK"): save()`.

- **State lives in your variables** (globals or an object you keep), never
  in locals of the frame block: a local is new every frame.

- **Ids:** a control is known by its variable or label. Controls drawn in
  a loop need their own ids: `for i, r in rows: withId(i): ...` (or
  `pushId(i)` / `popId()`, or a control's `key` parameter).

- **Tab is the keyboard's**: every control Tab stops at, in order
  (`tabStops()`; `tabIndex 1`, `tabIndex 2`... before controls put them
  first). A run of tool buttons is one stop (the arrows go along it). F6
  goes from part to part (tool bars, split panes, docked panels, MDI
  windows, the menu bar; `area "key": ...` for a part of your own). An app
  that gives Tab a meaning of its own (hide the
  panels, as image editors do) does it only when `not focusInControls()`
  -- else Tab must go on to the next control -- and sets `autoFocus =
  false` when its keys are its canvas's until a control is clicked.
  While the keyboard moves about, the focused control wears a ring in the
  highlight colour (as today's Windows; a click shows none): the kit
  draws it, round any control. A control drawn by hand that keeps the
  focus itself calls `focusAt(rect)`; `focusRing = false` turns it off.
  Give each `&` letter once in a window and in a dialog: the tour
  (`tests/drive/run.sh`) finds one used twice (in a menu a shared letter
  lights the next item that has it, as in Windows).

- `&` in a label underlines the next letter (Alt+letter). `isDefault = true`
  makes Enter press the button -- unless the focused control acts on Enter
  itself (a drop-down, a date, a button, a grid cell, a multi-line text
  box). A control of your own that acts on Enter sets `ui.takesEnter =
  true` while it has the focus, so the default button leaves Enter to it.

- Dialogs and popups are drawn by the same frame code, opened by a
  variable (`var showAbout = false` ... `aboutBox(showAbout, "My App", ...)`).

- `aboutBox` shows the toolkit's credit (`RetroCredit`, with its web site
  and mail) on its first page by itself: do not pass it again. Its
  `credits` page is for others: `credits = [RetroFontCredit, "Icons: ..."]`.

- **Keyboard shortcuts:** the shortcut text of `menuItem("&Open...", "Ctrl+O")`
  is only shown in the menu. Handle the key every frame, outside the
  `menubar` block: `if hotkeyPressed("Ctrl+O"): openDlg = true` (on a Mac
  "Ctrl+O" is Cmd+O). The controls share their keys (docs/syntax.md has
  the table): a control of your own that drops something open opens on
  `dropKey()` (F4, Alt+Down) and Enter, and closes on them, Alt+Up or Esc.
  On a Mac, Option + a letter types (no underlined letters); an app or a
  test that wants Alt's letters there sets `optionLetters = true`.

- **Focus:** call `focusFirstText()` when a screen or dialog opens so the
  user can type at once (`focusFirstText(inDialog = true)` for a dialog
  opened this frame); `focusNext()` moves to the next control. Clicking a
  `numberEdit` / `intEdit` selects its text, so typing replaces it. Number
  boxes (`spin`, `popupSlider`, `numberEdit`, `intEdit`) take a little sum
  too ("1200/2": `evalNumber`).

`row:` / `row([w1, w2, -1]):` (left to right; a plain `row:` wraps when
full, and a label ending in ':' wraps with its field -- `keepWithNext()`
for another pair), plain statements stack top to bottom, `group "Title":`, `card`, `form(labelWidth): field("&Name:"): edit x`,
`spring()` (pushes the rest to the far side: a row's right end, a column's bottom), `space(n)`, `adaptive(minW): ...`
(columns that fold into one on a phone), `scrollPanel`/`panel(h)`/`pane`
(a list or a carousel inside one passes a swipe on to it at its ends, as
on Android: nothing to do),
`tabs`, `split`/`vsplit`, `sidePane`, `menubar: menu "&File": if menuItem("&Open", "Ctrl+O"): ...` (Ctrl+Shift+P searches its commands),
`toolbar:`, `statusbar(...)`, MDI windows (`mdiArea`, `mdiWindow`; `noPin` for no pin in the title bar), docking (`retroui/dock`).
Sizes are design pixels; the kit scales them to the screen (`dp(n)` for your own).

Forms: `form(90): field("&Name:"): edit name` -- `90` is the caption
column in design pixels (`form(0)`: as wide as the widest caption). The
control fills the rest of the row; give it `w = ...` to make it narrower,
or put several in a `row:` inside the `field`. `field("")` lines a control
up under the others. When the row is narrower than the captions plus about
200 pixels (a phone), each caption goes above its control.

Text: `label`, `paragraph`, `heading`, `styledText`, `link`, `badge`, `icon`, `iconLabel`, `image`, `tooltip`.
Buttons: `button`, `segmented`, `menuButton`, `splitButton`, `buttonRow`.
Choices: `checkbox` (on, off or mixed: `checkbox(label, var CheckState)`, `mixedOf(bools)` -- for things chosen together that differ), `radio`, `toggle`, `chips`, `tagInput`, `rating`, `unfoldButton("&Options", open)` (Options >>).
Text input: `edit` (`maxLen`; `autoExit`: full, the next box takes the keys -- a code in parts), `editArea`, `searchBox`, `autocomplete`, `maskedEdit`, `comboEdit`, `hotkeyEdit`, code (`codeEdit(s, lang = clNim)`: colored, line numbers, indent, Ctrl+/, find), rich text (`richEdit`, `richToolbar`).
Numbers, dates, colors: `spin` (`wrap = true` for minutes, degrees), `numberSpin(v, lo, hi, step, decimals, sizes = [8.0, 9, 10, 12])` (a type size with the usual ones in a list), `intEdit`, `numberEdit`, `slider`, `progress`, `datePicker`, `calendar`, `timePicker`, `colorPicker`, `colorWell` (`alpha = true` for a color that may be see-through: Opacity, Transparent).
Lists and data: `listbox`, `combo`, `grid` (the data grid with editing, sorting, totals), `gridOf(rows, sel)` (a grid of a seq of your object: a column a field, sorted for you), `tree`.
Files: `fileDialog`, `fileList`, `folderTree`, `filePicker` (`pickerFolder`: the folder it shows), `filePreview`, `placesView`; `quickLook(model, open)` with `quickLookKey()` (Space: the file large, Left/Right through the folder); colour tags `fileTags`/`setFileTags`/`taggedFiles` (kept with the file on Linux and macOS, else in the kit's list; dots in the list, `tagPicker`, `tagItems`); checksums `retroui/digest` (`newFileHashJob(path, {hkMd5, hkSha256})`, `update()` each frame, `results`; `sameHash` for a pasted one); `FileJob.verify` reads each copy back (from the disk on Linux and Android); `FileJob.parallel` (on: many small files at once on threads), `FileJob.journal` (a copy or move cut short goes on: `interruptedJobs()` at the start, `resumeJob`, `forgetJob`), `copyFileTags` (a copy keeps tags by itself); groups in the Details view `setGroups(m, grKind)` (`grDate`, `grSize`, `grTag`; a header click folds, `foldAllGroups`), a column of the app's own `m.extraTitle`/`m.extra`; `quickLook(m, open, viewer = proc (f: FileItem; h: int): bool)` for the app's own player; `changeAll(compilePattern(find), name, change)` (`$1`) and `batchNames(change = ...)` for a rename by pattern; `foldedText`/`foldedHas` (`retroui/textfold`) find names as typed, accents and Arabic's marks or not -- the file list's filter and search use it. On a phone, `systemFiles(true)` at the start makes `fileDialog` and `filePicker` the system's own picker (Android, iOS; what the app saves goes back into the document by itself); without it, `filePicker` on Android starts in the user's Pictures (it asks for Android's access to the user's files when it has none). A color from anywhere in the window (an eyedropper): `readScreenPixel(x, y)`, then `screenPixelRead()` once the next frame is drawn.
Charts and more: `chart` (21 kinds, from your numbers or a CSV table), `barChart`, `lineChart`, `pieChart`, `liveGraph` (a task manager's graph that moves: a frame costs a copy), the world map (`retroui/mapview`), street maps (`tileMap`, `retroui/tilemap`; places and routes `retroui/geo`), 3D (`retroui/view3d`; Blender's models `retroui/gltf`),
HTML and Markdown (`htmlView`: its CSS, flexible boxes and grids too), web pages (`webView`), canvas (`canvas`, `retroui/canvas2d`: the browser's API, plus `drawBoxShadow`, `createBoxGradient`, `circle`, `ellipseRect`, `newPath2D(svgPathData)`), reports and PDF (`retroui/report`),
sound and video (`retroui/media`; the system's media controls `retroui/mediasession`; camera and microphone `retroui/capture`), spreadsheets (`retroui/xlsx`), more windows (`window`),
an image editor's engine (`retroui/photo`: layers, masks, styles, type, shapes; books of pages `retroui/photobook`; a picture as vector shapes `retroui/imagetrace`; type as shapes and blends `retroui/photovector`; presets and templates for new drawings and books `retroui/layouttemplates`; charts and maps as SVG `retroui/infographics`; diagrams typed as a few lines in two languages and placed as shape and type layers in a group -- a family tree, a dendrogram, a timeline, a numbered list, a note, a title (`placeDiagram`, `diagramOf`, `diagramParts`, `defaultDiagram`, `diagramThemes`) -- and bilingual slides as artboards with a header, a footer and `<#> / <##>` page numbers (`newCarousel`, `placeSlideFrame`, `slideContent`) `retroui/diagrams` (a group made in code is open: set `collapsed = true` before adding layers beside it); type measured in points at a document's resolution as the photo program does (`ViewPrefs.typeUnit`, `typeUnitPixels(u, dpi)` in `retroui/photowidgets`: show a type length as `px / typeUnitPixels(...)`); type, a shape or a Smart Object moved whole by `beginMove` while a selection is made (`movesWhole`: never ask to rasterize for a move); shapes from a few numbers `retroui/liveshapes`; IDML `retroui/idml`; Check Document `retroui/preflight`; tables, a font for each script, footnotes and Auto-Size in `retroui/textengine`; Text Wrap's free spans of a line `freeSpans`, an object's outline and offsets `wrapOutline`, `wrapOpts`, its real shape `wrapContour` (its pixels, its edges, a document path), its boundary and handles `wrapBoundary`/`wrapHandles`, the text round it while it is dragged (`rewrap` during the step) in `retroui/photo`; layers put inside a frame `putInside`; 3D on shapes `retroui/threed` (`ShapeData.threeD`, `defaultThreeD`; faces as vectors); dimensions that follow what they measure `retroui/dimensions` (`addDimension`, `anchorAt`, `updateDimensions` after a step); Export for Screens `retroui/screenexport` (`exportForScreens`: scales with suffixes, PNG/JPEG/WebP/SVG/PDF; artboards as a PDF of pages or spreads `saveArtboardsPdf`, `artboardSheets`); DXF drawings `retroui/dxf` (`importDxf`); EPS drawings as shapes `retroui/psvector` (`psShapes`); animated PNG `retroui/apng` (`decodeApng`, `encodeApng`; `exportAnimation(format = "apng")`); Select > Same `selectSame` (`SameBy`); Align To a key object or the artboard `alignBox`; artboards as the drawing program's -- pages of the canvas the document keeps, not layers (`Doc.boards`, `Artboard`; `addArtboard`, `moveArtboard` with its artwork or alone, `duplicateArtboard`, `resizeArtboard`, `rearrangeArtboards`, `fitArtboardTo`, `convertToArtboards`, `artboardPicture`; as pages: `<#>` in type on one its number `boardOfText`/`syncBoardNumbers`, `Doc.boardFirst`, facing in spreads `Doc.boardFacing`/`boardSpreads`/`boardSide`, `placeArtboard`, `snapArtboardMove`, `moveToArtboard`, `artboardFolios` in `retroui/photocc`; the canvas grows for them, `Doc.grown` and `keepInView` keep the view in place); Distribute Spacing by a value `distributeSpacing`; Isolation Mode `isolate`/`inIsolation`; Draw Behind and Draw Inside `Doc.drawMode`; Align to Pixel Grid `alignToPixels`, `Doc.pixelAlign`; a gradient along or across a stroke `ShapePaint.onStroke`; the space between objects `gapAt`, dragged `applyGap` (`GapKind`), a frame sized `sizeLayerBox`; a layer copied for another document `layerFor`, put in `placeLayers`; tab stops `ParaStyle.tabs` (`TabStop`: Left, Right, Center, Align On, a leader; `setTab`, `removeTab`; "\b" a Right Indent Tab); tables with real cells (`TableCell`: merged `rowSpan`/`colSpan`, fill, `CellStroke` sides, inset, `vAlign`, rotation; `TableRowFmt` heights; `footerRows`; `mergeCells`, `insertRow`, `insertColumn`, `cellOfChar`; Table and Cell Styles `setTableStyle`, `applyCellStyle` in `retroui/photo`); submenus in submenus (`submenu` in a `submenu`, four deep); .otf fonts' PostScript outlines `retroui/cff` (read by `parseFace` itself); colour fonts and emoji (COLR/CPAL layers `colorLayers`, sbix and CBDT pictures `colorPicture`, `isColorGlyph`; `TextOutline.picture` -- draw it, do not fill it; an emoji font in the font folders for what no other font has); font folders looked through a little each frame `fontScan`; threaded text frames `threadText`/`threadPages`; a table of contents and an index `retroui/booklists`; hyphenation `retroui/hyphenate`; Find/Change with GREP `retroui/textsearch`; Data Merge `retroui/datamerge`; a perspective grid `retroui/perspectivegrid`; brushes along a path `retroui/pathbrush`; more blurs `retroui/photoblurs`; the drawing program's path tools `retroui/pathtools` and live effects `retroui/liveeffects`; each paragraph its own format, the Paragraph Composer, keeps, spans, nested and GREP styles in `retroui/textengine` -- change paragraphs with `setParaFmt`/`changeParas`; Object Styles, Graphic Styles, Find/Change's Object search (`findObjects`, `changeObjects`), text variables (the Hijri date: `retroui/hijri`), hyperlinks and bookmarks in `retroui/photo`; hyphenation in seven languages by each word's `CharStyle.lang`; hanging punctuation and Optical Margin Alignment (`ParaStyle.hanging`, `TextData.opticalMargin`); nested line styles (`ParaStyle.lineStyles`); masters based on masters (`setBasedOn`); Data Merge into files (`exportRows`); layers renamed by content (`autoRename`, `retroui/photocc`); idle layers kept small (`parkLayer`, `parkAll`); spot inks and separations `retroui/inks`, `retroui/photoseps`; a tagged PDF with alt text, form fields, buttons and page transitions (`LayerAttrs`, `PdfOptions.tagged`, `interactive`); conditional text, track changes and notes (`withConditions`, `trackedInsert`, `acceptChanges`, `addMemo`); equations `retroui/mathtype`; a row or a column of frames `retroui/flexlayout` (`setFlex`, `arrangeFlex` in `retroui/vectormake`); EPUB and web pages `retroui/publish`, `retroui/photopublish`; Global Edit, Live Paint, Intertwine, Pattern Options and Tidy Up `retroui/vectormake`; Envelope Distort (`leEnvelope`); Relight, Upscale and an object's shadow `retroui/photorelight`; mockups `retroui/mockups`; styles and font pairs `retroui/designstyles`; an AI service of the user's own `retroui/aiconnect` -- nothing sent before one is set, its commands shown before they run, kept with `saveAiSettings`/`loadAiSettings` (the key in the keyring); work that follows each change in its own step: `stepEndHook`; the phone's folder picker behind `fileDialog(..., fmFolder)` with `systemFiles(true)`; a brush's dabs along a stroke, pressure to size and opacity, stamped on the GPU where there is one and on the CPU to the same pixels: `retroui/ink` (`dabsAlong`, `stampInk`); a big brush painted behind its stroke, the stroke drawn over the picture until it ends: `deferDabs`, `paintDabs` and `strokeInk` in `retroui/photopaint`, `PhotoView.ink`; products of matrices on the GPU from any thread but the one drawing the window: `retroui/gpucompute` (`gpuMatmul`; WebGPU in a page's threads), which the image models' runner uses by itself where it is quicker, `setNetGpu`; Arabic searched as written either way `arabicFolded`/`findFolded`, `findIn(..., arabic = true)` in `retroui/textsearch`; white spaces of a set width `fixedSpaceEm`, Copyfit `copyfit`, the tashkeel moved `CharStyle.markShift`, `<#->`/`<#+>` the pages a story comes from and goes on in (`Doc.jumps`); the Quran's text from a Tanzil file `retroui/quran` (`loadQuran`, `passage`, `search`, `checkTyped` -- never bundle the text); Islamic patterns as a shape's path `retroui/geopatterns` (`geoPattern`, `geoBorder`)). A program with no window (a command line, a server, a test that takes a picture of it): `retroui/headless` (`useHeadless` before `startApp`, `headlessInput`, `headlessShot`).

**Parts most apps need** (all in `import retroui` but jobs, tray, feeds):

```nim
import retroui, retroui/jobs

type Person = object
  name {.caption: "Full name", required, maxLen: 40.}: string
  age {.limits: (16, 70).}: int
  notes {.multiline: 3, help: "Anything to know".}: string
  id {.noForm.}: int

var p = Person()
var people: seq[Person]
var sel = 0
var history: UndoStack
var nav = initPages("list")
var load: Job[HttpResponse]

app "Staff", 520, 420:
  menubar:
    menu "&Edit": undoMenuItems(history)            # "Undo Add", grayed when nothing
  # (a picture on both pages moves from one to the other: draw it at
  # sharedRect("poster:" & $id, r) on each -- 0.99)
  pageView(nav):                                    # pages over pages; Back: Esc, Alt+Left, the phone's
    case nav.page
    of "list":
      pageHeader(nav, "Staff")
      gridOf(people, sel, height = 8)               # a column a field; a header's click sorts
      if button("&New..."): nav.push("edit")
      if button("&Load"): load = fetch("https://example.com/staff.json")   # on a worker
      if load != nil and load.done: discard          # load.value.body, read between frames
    of "edit":
      pageHeader(nav, "New person")
      formOf(p)                                     # a field each; what is wrong said under it
      if button("&Add", enabled = formValid(p)):
        let before = people
        people.add p
        history.record("Add", people, before)
        nav.pop()
  undoKeys(history)                                 # Ctrl+Z, Ctrl+Y: after the text boxes
```

- `history.record(label, v, before)` keeps two whole copies of `v` a step
  (up to 200 steps): for a small value. For a big one (a list of shows
  with their episodes, a table of every item's state) use
  `history.did(label, undo, redo)` with closures that hold only what
  changed (the one row, and where it was).

- `listDetail(open, listW): list do: detail` -- a list beside its details,
  one over the other on a phone.

- Controls of your own: `let hit = control(idOf("dial"), r, arSlider, "Volume", $vol)` --
  the pointer, a click or a tap, the focus (Tab reaches it), Space and Enter (Enter its own
  while focused: a default button leaves it), a screen reader's node; `style = aControlStyle` has its face and
  focus drawn as a button's (0.99.51); draw it, or what is on it, after by what `hit` says, `focusDots` round it with the focus, its own keys
  with `keyHit` while `hit.focused`. Never write `interact` + `accessNode` by hand for this.

- `appeared(r, key = item.id)`: true the frame a box comes into sight (load a
  list's pictures only then); `resized(r)`: laid out at another size.

- The command search: every app with a menu bar has it on Ctrl+Shift+P
  (`retroui/commandhud`, nothing to write); `commandHudKeys = ""` for an
  app with its own search, `openCommandHud()` from a menu item.

- Placeholder text for a form, a list or a page being laid out:
  `lorem(3)` (Lorem Ipsum), `lorem(2, loremArabic)`, `lorem(4, loremBoth)`
  (the two in turn), `loremWords(4)` for a title -- `retroui/lorem`, in
  `import retroui`.

- An app's image filters of today's editors: `retroui/photomore`
  (`shakeReduction`, `bilateralBlur`, `colorGrading`, `astroStack`...) --
  each a `FilterFn` of `retroui/photofx`. The photographers' plug-ins:
  `retroui/photolooks` (control points, the looks and their recipes, black
  and white, film, luminosity masks) and `retroui/photorender` (light and
  lens, projections, pictures from nothing, pixel effects, effects on a
  shape). A filter that places something takes an `area` (the selection's
  rectangle) and finds it with `areaIn`, so a dialog's preview of a piece
  shows what the whole will; one that reads all of its area takes
  `renderMargin`. No closure made inside `parallelRows`' body: a closure's
  environment freed on a worker thread breaks the cycle collector.

- The drawing tools of 0.90: `retroui/vectorplus` (extend, trim, a point
  taken out keeping the curve, tangent arcs, circles through three points,
  sliding until touching, packed circles, shapes' colors, vector halftones,
  live textures, a steadied hand). A calendar `retroui/calendarmaker`,
  citations `retroui/citations`, a flipbook `retroui/flipbook`. Other
  programs' plug-ins and presets: `retroui/pshost` (.8bf; runs on Windows),
  `readFactoryFile` (Filter Factory, everywhere), `retroui/gmicbridge`,
  `retroui/otherpresets` (.xmp, .atn, .asl, .csh; `parse3dl`).

- Arrows (0.92): `retroui/arrowtool` -- `arrowShape(spec, a, b, color, free)` an arrow from `a`
  to `b` as an ordinary shape (`ArrowSpec`: `route` straight, arc, loop, step, smooth step, S,
  bent, elbow, zigzag, any line; `head` any `LineEnd` -- Hollow Arrow, Ring, Half Arrow, Half
  Open Arrow among them --, `atStart`/`atEnd`, `headScale`/`headLength`/`headWidth`/
  `headAngle`, `gap`, `tipBeyond`, `profile` a taper, `width`, `cap`, `join`, `dashes`);
  `arrowMeta` in the layer's `meta` and `arrowFromMeta(meta, layer.shape.path)` to change it
  later -- found where the layer went; a path changed by hand comes back as Any Line.

- `retroui/forcegraph`: `var g = newForceGraph(); g.link(g.addNode("a", "A"),
  g.addNode("b", "B"))`, then `graphView(g, dp(300), sel)` (`look = nlBox` for
  a mind map; `.clicked`, `.doubleClicked`, `.dropped`). The layout alone,
  no window: `retroui/forcelayout` (`settle`, then `g.x[i]`, `g.y[i]`).

**What the interface guidelines ask, and the calls** (docs/hig.md):
on the desktop, `menuItem(..., hint = "What it does")` with `statusbar(menuHint())`,
`isDefault` for the item a double click does; `helpText "..."` after a control
whose use isn't plain (Shift+F1, `startHelpMode()`, F1); properties in
`let a = propertySheet(open, "Name Properties", page, ["General", "Summary"], 420, changed): ...`
bound to copies, `saOk`/`saApply` put them back; `closeGuard(dirty, name, save)` once a frame
after the content ("Save changes?" when the window closes; `saveChangesBox` for another
document replacing it); `msgBox(open, title, msg, ["OK"], miInfo, dontAsk)` for a tip;
`singleInstance("id")` first thing (false: quit). The window's place and size are kept by the
kit (`windowPlaceKept`); the system's high contrast by the kit too (`followSystemContrast`). On a phone, `navBar(title, action = if
editing: "Done" else: "Edit", done = editing)` and `editTableGroup(header, editing): rows`
(`.deleted`, `tableMoved()`; `tableRow`, `checkRow` and `swipeRow` take edit mode); `if beginModalSheet(open, "New Item", done = "Add",
doneEnabled = ok): ...; if endModalSheet(open) == shDone: add()` (call `endModalSheet` only
when `beginModalSheet` was true); `actionSheet(open, "", actions, anchor = ui.lastRect)`;
`bottomNav(items, sel, badges, search = i)`; `largeTitle(title, subtitle)` first in the page's
panel; `skeletonRows(n)` while loading; `liftMenu(ui.lastRect, key, actions)` after a row;
work saved by itself: `var items = restoreState("items", defaults)` and `keepState("items",
items)` in the frame -- no Save on a phone. `retroui/modern` has `largeTitle`, `skeletonRows`,
`liftMenu`, `growing`.

**Sheets and search (0.99.44):** a `bottomSheet` or `actionSheet` drags down with a finger,
springs back or closes by itself -- draw no handle of your own; `sheetPlace()` is where it is now
(something kept above it). `searchBar(words)` then `if hasKeys(): ...` (its box has the
keyboard); a word picked from a list goes straight into `words`, even while the box has the keys.
`webView(url, height = h, radius = float(dp(14)))` puts a page in a rounded card.

**A map with no network** (0.99.44, `import retroui/tilemap`): `tileMap(m, landTiles("OM"), markers =
hotels)` -- the world's countries drawn by the kit to the street, Oman's coast at 1:10m. Use it,
not `mapView`, when places are a town apart (`mapView` stops at 750 km across), and not a
`tileMap` with an empty source and the country's rings drawn by hand. A service's area kept for
offline: `keepArea(src, s, w, n, e, 10, 16, dense = tileDense())`, then `keepProgress()` each
frame for a progress bar and a failure's reason.

**A street map with a route** (`import retroui/[tilemap, geo]`):

```nim
var city = TileMapState(lat: 23.588, lon: 58.3829, zoom: 12)   # (beside your other state)
let src = osmTiles()          # light use only; a business app: googleTiles(key), mapTilerVector(key),
                              # azureTiles(key)... or pmtilesSource("city.pmtiles") offline
var trip: Route
# in the frame:
if button("&Route"):
  let r = route([(23.588, 58.383), (23.614, 58.593)], service(gpOsrm))   # waits; routeAsync does not
  if r.ok: trip = r.route
let ev = tileMap(city, src, markers = [MapMarker(lat: 23.614, lon: 58.593, label: "Airport")],
                 shapes = [routeShape(trip)])
if ev.clicked: echo ev.lat, ", ", ev.lon
```

**A model from Blender** (`import retroui/[view3d, gltf]`): export glTF
(`.glb`, "Animation" on), name the parts the app moves; then

```nim
var car = loadGltf("car.glb")     # (beside your other state); a .blend: loadScene
var cam = camera3()
fitView(car, cam)
# in the frame:
if button("&Door"): car.play("DoorOpen", loop = false)   # its clips by name: car.animationNames
if button("&Red"): car.recolor("CarPaint", color(170, 0, 20))
car.animate(1 / 60)                                     # every frame, while clips play
let ev = view3d(car, cam)
if ev.clicked: echo ev.nodeName                         # the part picked: "Door_L"
```

`turnNode`, `moveNode`, `setVisible`, `tint` take a part's name
(`car.nodeNames`); `retrokit model car.blend` lists them. `car.addShadow()`
lays its soft shadow on the ground (again after its pose changes).

**A scene made in code**: `var s = Scene3()`, `s.materials.add
material3("Gold", color(255, 196, 60), metallic = 0.7, glow = 0.4)`,
`var b = box(0.7, 1, 0.7, name = "Year 1")`, `b.material = 0`,
`b.pos = vec3(...)`, `b.scale = ...`, `s.add b`; `addLine`, `addLabel`;
`fitView(s, cam)`. Meshes move each frame (`s.meshes[i].scale.y = h`);
`view3d(s, cam).picked` is the mesh tapped. Drawn on the GPU where frames
are drawn by OpenGL, materials or not (examples/grow.nim); Vulkan's frames
(Android's first), Metal's and Direct3D's leave it to the CPU --
`setGpuApis([gaGl])` before `app` for it on the GPU.

**More windows**: `window(toolsOpen, "Tools", 240, 360): body` -- a
window of the system's own, drawn where the frame reaches it; its close
button sets the `bool` to false; not drawn, it closes (a dialog on phones
and in the browser).

**An app that is a web site** (the kit's own: `examples/site.nim`): in a browser `pageLink()`
is the place after the address's "#" (where a shared link opened it; Back and Forward change it:
read it each frame), `setPageLink(place)` puts the place now there (a step for Back),
`pageUrl("other/")` the address of a file or an app beside the page; `markdownView` returns
the links it doesn't follow itself (a heading of its own page it glides to), and
`markdownJump(key, anchor)` shows a heading of the page next drawn.

**A web page with scripts** (help pages, a map or chart made in JavaScript,
a sign-in page): `webView(url, key = "k", engine = weSystem)` shows it in
the system's browser (WebView2, WKWebView, WebKitGTK, Android's WebView),
placed over the widget; without that engine on the system, or with `weKit`,
the kit draws local pages itself and offers web pages to the browser. The
page and the app talk without callbacks:

```nim
var ask = 0
var title = ""

# in the frame:
webAllow("help", ["nim-lang.org"])           # others kept out: page.blocked
let page = webView("help/index.html", key = "help", engine = weSystem)
for m in page.messages: handle(m)            # retro.post(text) in the page
if button("&Dark"): webPost("help", "dark")  # window "retro" event: e.detail
if button("&Title"): ask = webRun("help", "document.title")
for r in page.results:                       # a later frame: r.id, r.value (JSON), r.error
  if r.id == ask: title = r.value
```

Keep the `key` the same every frame; draw the view every frame it should
show (a view not drawn is hidden). `webRun` and `webPost` are actions:
call them on an event (a button, a message), not on every frame. `webGoBack`, `webGoForward`,
`webReload`, `webStop`, `webZoom`, `webClose` take the key. Pages on the
web need `retroapk --permission:INTERNET` in an APK, and `--cleartext` for
pages on plain http. The app's own pages:
`webAppFolder(dir)` then `webView(webAppUrl("index.html"), ...)` (they
fetch each other as a site's files do); `webPermit(key, {wpCamera})` lets
a page use the camera; `webPrint(key)` prints it. `webStartScript(key, js)`
puts a script in every page of the view before the page's own (set it
before the view's first draw; to change it, set it and `webClose(key)`);
`webClearData()` clears the engine's cookies, storage and cache.
(0.99.43) A page the kit draws itself (no system engine: `weKit`, or none here) answers a
`webRun` at once with `r.error` saying why -- check `r.error`, don't wait for a value. A
scripted run with no window (RETRO_SNAPSHOT) on Linux reads pages too, with an Xvfb of its own
where there is no X server.
`webBlockList(hosts, patterns, spared)` keeps the engine from fetching an ad
blocker's list (`WebEvent.kept` counts it on WebView2 and Android);
`webScrollBars(key)` (before the first draw) makes the page's scroll bars the
kit's own, beside the view; `WebEvent.fullscreen` is true while a video of the page is full screen (then
`fullScreenWindow(true)` and hide the app's bars; in a browser as a press is answered, 0.99.53); `webSnapshot(key)` is the
page's last picture (`webSnapshotNow` asks for one). The app's own pages call
its procs typed: `import retroui/webbind`, `webBind addNote` (the page:
`await retro.call("addNote", n)`; `webClientTs()` its TypeScript), events with
`webEmit(key, name, json)` (`retro.on`), other sites allowed with `webTrust`.

**A browser** (0.99.32; Retro Navigator is one): `webSuspend(key)` lets a tab go and keeps its
history and place (drawn again, it wakes; `webSuspended`); `webFind(key, text, forward)` --
`ev.findCurrent` of `ev.findTotal`; `ev.windows` the new windows a page asked for (open them as
tabs, or not); `ev.menu` a long press or a right click (`menu.link`, `menu.image`); `ev.favicon`,
`ev.security`; a download's `name`, `mime`, `size`; `webRules([WebRule(pattern: "ads.example",
action: wrBlock)])` for each request, `webInject([WebInjection(site, js, css, atStart)])`,
`webDesktopMode`, `webUserAgent`, `webForceDark`, `webProfile(key, "work", private)`.
`webCapabilities()` says what the engine here has: show only that (Android's WebView keeps no
profiles apart). `useWebEngine("gecko")` with `import retro_geckoview` (packages/: Android, arm64)
makes GeckoView the engine of every page: lists, dates, sign-ins a page asks come in the kit's dialogs by
themselves (its README: add-ons, passwords, translation, `geckoPage(key).error`). (0.99.52) `ev.windowKeys[i]`
beside `ev.windows[i]`: draw the new tab with that key and it is the page the engine made, its opener known
("" : a key of your own). (0.99.61) A page's name (`webUserAgent`, `webDesktopMode`) is set before its first
`webView` too, on every system's engine; `webDefaultAgent()` is the engine's own; `ev.hidden` says the page is not on the
screen, and `webRun` answers there too. `webEvents(key)` each frame for a tab not drawn. `webVideoAlone(key)`: its video fills
the page (`ev.alone` its size) -- draw that `webView` small and the video is small.

**Grid sorting:** the grid does not reorder your data. Keep the order in
your own variables, pass it in for the header's arrow, and sort a list of
row numbers when a header is clicked:

```nim
import std/[algorithm, sequtils]       # sort, toSeq

var people: seq[Person]
var order: seq[int]                    # people[order[i]] is row i
var sortCol = -1
var sortDesc = false
var cols = @[Column(title: "Name", width: 160), Column(title: "Salary", width: 90)]

proc cellOf(row, col: int): string =
  let p = people[order[row]]
  if col == 0: p.name else: formatNumber(p.salary, 2)

# in the frame:
if order.len != people.len: order = toSeq(0 ..< people.len)
let ev = grid(cols, order.len, cellOf, sel, height = -1,
              sortColumn = sortCol, sortDescending = sortDesc)
if ev.sorted:
  sortCol = ev.sortColumn
  sortDesc = ev.sortDescending
  order.sort(proc (a, b: int): int =
    let c = if sortCol == 0: cmp(people[a].name, people[b].name)
            else: cmp(people[a].salary, people[b].salary)
    if sortDesc: -c else: c)
if ev.activated: editPerson(order[sel])        # double click or Enter
if ev.edited: discard                          # ev.row, ev.col, ev.text: the new cell text
```

**Commands round the pointer** (0.99.49): `if ui.rpressed and mouseIn(r): openPieMenu("tools")`, then every
frame `let k = pieMenu("tools", ["Brush", "Eraser", "Move", "Fill"], [nfPaintBrush, ...], off = {2})`: the one
taken, else -1. Two to eight; keep each in its place from release to release, people learn the way.

A table the **user** arranges needs none of that (0.99.49): `tableView` sorts (several columns, with Ctrl),
groups, filters, searches, moves and hides columns over rows you leave as they are, and says everything in
your rows and columns:

```nim
import retroui/tableview

var v: TableView                                          # keep it (v.sorts, v.groups, v.hidden, v.order)
let ev = tableView(v, cols, people.len, proc (r, c: int): string = cellText(people[r], c), sel, height = -1,
                   total = proc (c: int; rows: seq[int]): string = (if c == 1: money(sum(rows)) else: ""),
                   value = proc (r, c: int): float = (if c == 2: float(dayNumber(people[r].born)) else: NaN))
if ev.edited: change(people[ev.row], ev.col, ev.text)      # (a proc of yours)
if ev.activated: editPerson(people[ev.row])
if changedElsewhere: v.refresh()                          # sorted, filtered again (a new row is seen by itself)
```

`let kept = v.toText(cols)` and `discard v.fromText(kept, cols)`: the arrangement with its widths, as text (0.99.51).
`searchBox(v.find)` above it; `v.sortBy(1, descending = true)`, `v.leaveOut(col, "Cancelled")`, `v.closeGroups()`;
`tableText(v, cols, cell)`: what is shown as CSV. `cellRange = true`: `v.pasted` after Ctrl+V.

The `GridEvent` fields: `selChanged`, `activated`, `sorted` (`sortColumn`,
`sortDescending`), `edited` (`row`, `col`, `text`), `toggled`, `clicked`,
`rightClicked`, `hot`, drag and drop (`dragStarted`, `dropOver`, `dropped`).
Rows on screen are the only ones `cell` is asked for, so a large table
costs what its visible rows cost.

- **Where to keep files:** `dataDir("myapp") / "people.csv"` -- a folder
  only this app writes to (on Android and iOS the app's own folder; `ownDataDir()`, 0.99.61, with no name to give); `/`
  for paths comes from `std/os`, which `import retroui` does not bring. A
  temporary folder: `privateTempDir("myapp")` (`import retroui/uirelays/
  services`: the user's alone), never `getTempDir() / "myapp"`.

- **Links from content** (a page, a message, a note): `openLink(url)`, which
  opens only web, mail, phone and map links and the app's own schemes;
  `openUrl` is for addresses the app wrote itself.

- **Settings:** `var s = loadSettings("myapp")` (an ordered table of
  strings, empty the first time); `s["lastFile"] = path;
  saveSettings("myapp", s)` (written safely; false when it could not be).

- **CSV:** `readCsv(path)` / `parseCsv(text)` give a `DataTable`
  (`headers`, `rows`, `error`; `cell(row, col)`, `column("Sales")` as
  numbers, `colIndex("Name")`). Write one with `writeCsv(path, table)` or
  `toCsv(table)`; `csvLine(cells)` and `csvField(s)` quote as needed.
  All of them are in `retroui/charts` (part of `import retroui`).

- **PDF of your own text:** `import retroui/report` -- `newReport`,
  `paragraph`, `table`, `savePdf` (or `reportFromHtml(html)`); Notepad's
  File > Print to PDF is a short example.

- A form's field: `inputField("Email", s, caption = "...", icon = nfEnvelope, error = why)`
  (its label and caption over and under it, an error in red, `password = true` an eye);
  `check = proc (s: string): string` says what is wrong once the box is left, `required = true`
  marks it, `checkFields()` on Save shows them all (0.94);
  `codeInput(code, 6)` a one-time code; `dropZone(hint = "PNG or JPG")` a place to drop files
  (`.files`, `.browse` -> show `openFileDialog`).

- Dragging: an area scrolls as a drag nears its edge by itself (`beginScroll`, `beginPanel`;
  `edgeScroll` for one of your own, `noteEdgeDrag()` while a drag of your own is on); between two
  rows or cards show where it goes with `dropLine(x, y, w)`. An `editRow` moves with Space and the
  arrows too.

- Settings rows (`settingToggle`, `settingCombo`, `settingLink`...) in a `tableGroup` are its
  rows, as a phone's settings: `settingCombo` shows the chosen one at its end and opens a page
  of choices (over the dialog it is in: `afterDialog(proc () = ...)` does that for a dialog of
  your own opened from a control in a dialog). `appearanceSettings()` groups its rows by itself
  with touch sizes in Glass or Gloss. `settingToggle` and `settingCombo` know their row
  by its title, so `var b = prefs.getBool(...); if settingToggle("X", b): save(b)` works; other
  controls bound to a variable (`checkbox`, `slider`, `edit`) are known by its address: bind
  those to a global or an object's field, never a local made in the frame.

- Controls from phones, on desktops too (`retroui/mobile`): `navBar(title, back, action)`
  (returns `npBack`, `npAction`), `wheelPicker(items, sel)` (and `wheelPicker(count, item,
  sel)`), `dateWheels(d)`, `timeWheels(h, m, minuteStep, hours12)`, `quantity(v, lo, hi)`,
  `pageDots(page, pages)`, `swipeRow(title, actions, detail, glyph)` (a `SwipeHit`:
  `clicked`, `action`), `actionSheet(open, title, actions, destructive)` (the index picked;
  `tableRow(...).menu` -- a finger held on a row, a right click -- is when to open one for it),
  `cardShelf(cards, key)` (a sideways shelf of `ShelfCard`s: the one tapped),
  `textKeyboard(kbEmail, keNext)` before a text box (the phone's keyboard it asks for; number
  boxes ask for digits by themselves; Next comes as Tab; `caps = kcWords` for a name, `kbCode` for
  a code or a command: letters as typed), `pullRefresh(loading)` right after
  `beginPanel` (true once when pulled down: fetch again),
  `bottomSheet(open, title): ...`, `popover(open, anchor, width): ...` (`anchor`:
  `ui.lastRect` after the button), `alertBox(open, title, message, buttons, cancel)`
  (the button pressed), `searchBar(s)`, `actionBar(actions, back, signature)` (before
  the content; -2 Back), `wheelGroup: ...`, `roundButton(rkAdd, label)` (a round button
  with a sign: `rkAdd`, `rkRemove`, `rkDetail`, `rkInfo`), `indexBar(letters, h)` (A to Z
  down a list's side: the letter under the finger while it is down, else -1),
  `messageBubble(text, bkMine, time)` (`bkTheirs`, `bkMine`, `bkMineText`), `clockFace(h,
  m, s, night = true, label = "Tokyo")`, `appIcon(glyph, label, tint, badge)` (a home
  screen's icon: true when tapped), `texture(r, txLinen)` (`txPaper`, `txFelt`, `txLeather`,
  `txPinstripe`: drawn in code), `checkRow(title, done, detail, flagged = true)` (a to-do's
  row: its round check `toggled`, the rest `clicked`), `editRow(title, i)` in a list being
  edited (a `RowEdit`: `reDelete`, `reMove` from `index` to `to` -- change the list after
  the loop), `vslider(v, lo, hi, h, label)` (an equalizer's band), `ratingStars(v)`,
  `coverFlow(covers, sel, titles, subtitles)` (the one opened, else -1),
  `slideToConfirm(label)`, `bigButton(label, btGreen)`, `edit(s, hint = "New task")`, a
  side menu (`sideMenu(menuOpen, 280): sideMenuHeader("Music"); if sideMenuItem("Radio",
  nfWifi, selected = place == 5): ...` -- opened by `navBar(title, menu = true) == npBack`
  at a place's first page; on a tablet the same items down the left, `sideMenuBack(r)`
  under them; or a navigation rail, `navRail(["Home", "Search"], place, [nfHome,
  nfSearch], badges = ["", "3"])` in a `row([84, -1])` beside the page), and rows in
  groups as a phone's settings:
  a row's words are in the interface's language where the app's tables have them, `lines = 3` lets long ones go on;
  `tableGroup(header, footer): tableRow(title, detail, taChevron, glyph, subtitle,
  picture = cover, tint = color, selected = shownBeside)` (a `TableHit`: `clicked`, `info`), `tableSwitch`,
  `tableButton`. A phone app with its own bars: `appNavBars = true` (no 3.1 caption in
  the newer looks); `RETRO_LOOK=gloss RETRO_SIZE=390x800 RETRO_TOUCH=1` to try it on a
  desktop.

- A terminal: `import retroui/terminal`; `var term = newTerminal(); discard term.spawn()`
  (the user's shell; `spawn(@["htop"], cwd = dir)` another program) and
  `terminalView(term, lines = -1)` each frame -- xterm's colors and keys, scrolling back,
  copy (Ctrl+Shift+C) and paste, the mouse to a program that asks; `running`,
  `exitCode`, `title`. With no program, `feed(text)` shows an app's output in its colors
  and `onInput` gets what is typed. Linux, macOS, the BSDs, Android, Windows 10 (1809+).
  kitty's keyboard and graphics protocols for the programs that ask (`kbFlags`;
  `showPicture(png, cols, rows)` shows one of the app's own). Menus: `terminalView(term,
  menu = proc () = ...)` adds the app's items to its right-click menu; in the menu bar,
  `terminalEditItems(term)`, `terminalViewItems(term)` (text bigger, smaller: `zoomText`),
  `terminalItems(term)` (Clear Scrollback, Reset); `findText(text, back)` and
  `selectNone` for a find bar; `terminalKeysFirst(term)` before the menu bar gives the
  program Alt and a letter and F10 (bash, mc). Arabic and Hebrew show as they are read
  (`term.bidi`, true; `shownText(row)`); `term.boldBright` (bold in the bright colors, a
  PC's), `term.boldText` (every letter bold); Shift+PgUp/PgDn scroll back.

- A film or music service's home (0.99, `retroui/shelves`): `posterShelf(title, count, item =
  proc (i): ShelfItem, key, shape = ssPoster|ssWide|ssSquare, numbered, seeAll, wantPicture =
  proc (i))` -- only what shows is asked for, the next pictures ahead; `ShelfItem(title, subtitle,
  picture, progress, dim, badge, shared)`; its `ShelfHit` (hit, held, seeAll, first, last);
  `logoShelf`, `backdropHeader(picture, height)` (drifts as the page scrolls, fades into it).
  `barOver(r): body` lays the app's own bar over the page (a plain panel runs up under it),
  `panelScrollOf(key)` reads a panel's scroll before it is drawn. `gradientFill(r, top, bottom)`
  fades alpha too; `textOutlined(x, y, s, fill, outline, st, width)`; `label(s, size)`;
  `withAlpha(c, 0)` draws nothing.

- Screen readers (Orca, NVDA, Narrator, VoiceOver, TalkBack) read every
  control by itself: its role, its label (a `label` before a box names the
  box: write `row([60, -1]): label "&Name:"; edit name`), its value and
  state; they press, type into and move the focus as the user would. What
  you draw yourself (`canvas`, `fill`, `text`) is not read: give it a node,
  `accessNode(arImage, "Sales by month", id = 0, r = r)` (or `arLabel`,
  `arButton`...), and an icon-only control a name, `accessName("Delete")`
  before it. `accessible()` is true while a screen reader listens (nothing
  is built otherwise); `RETRO_ACCESS=1` builds the tree to try it.

- Input methods (Chinese, Japanese, Korean, a phone keyboard's word) need
  nothing: what they compose is drawn in the text box at the caret
  (`ui.composing`) and comes as typed text when settled (iOS too). On a
  phone the box with the focus is scrolled above the on-screen keyboard.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Keeping state in a local of the frame's code | it starts again every frame | a `var` at the top, or a field of an object you keep |
| The same control drawn twice in a loop without `withId` | they share their state: one's text in the other | `withId(i): ...` round each |
| A `col` in a plain `row` | it takes all the room, what follows is squeezed to nothing (a debug build says so, 0.99.38) | give the row its widths: `row([40, -1, 0])`, or the `col` a width |
| Deleting or adding items of a seq inside the `for` that draws it | Nim stops the loop; rows after it swap their ids | note the index, change the seq after the loop |
| `if ui.takesText` before a one-letter shortcut | false the frame the box gets the keys | `if not typing():` (0.99.38) |
| A control of your own taking presses with `hover(r) and takePress()` | gone (0.99.31): it fails to build | `interact(id, r)`, or `takePressIn(r)`; a press anywhere: `takeAnyPress()` |
| A control of your own that is dragged, `interact(id, r)` alone | with a finger it stops a few pixels on: the page under it pans, `dragging` goes false (the mouse drags fine) | `interact(id, r, drags = true)` (0.99.31); one dragged one way only, as a slider: `if hit.dragsAlong(id): ...` (0.99.52), so a swipe the other way scrolls the page |
| Drawing a button by hand to change its color | no keys, no focus ring, no screen reader | a `ControlStyle`, the control's own options, or `control(id, r, role, label)` |
| A helper of your own giving a `ptr` or a `lent` into a table or seq it grows | two calls in one statement: the first reads freed memory | keep each value in a `ref` of its own, as `keptText` does (0.99.33) |
| A browser's Ctrl+L or Ctrl+K dead while the page has the keyboard | the page takes them | `webAppKeys(["Ctrl+L", "Ctrl+K"])` once (0.99.33) |
| A sheet of your own without `sheetScrim` | the page under it still takes taps; Back closes the app | `if sheetScrim(t, r): open = false` before its face |
| A text box with no label before it | a screen reader reads nothing | a label first, or `accessName("...")` |
| Expecting `grid` to sort the data | the rows stay as they are | sort on `ev.sorted` yourself |
| A ring, a tile or a meter drawn by hand on a dashboard | one look only, no screen reader, text made each frame | `ringProgress`, `statTile`, `meterBar` (0.99.32) |
| A bar of the app's controls drawn with `titleBar` under a `row` | the band guessed, the words' color wrong on Gloss's bar | `appBar: row(...): ...` (0.99.45) |
| A rich list row drawn by hand (source, headline, counts) | no pressed or chosen state, no separators, the look not followed | `tableItem(key, chosen, read): body` in a `tableGroup` (0.99.45) |
| `ui.theme.text` for words drawn in an `appBar` or on a chosen row | the page's ink on the bar's face: black on blue | `hereInk()`, `hereMuted()` (0.99.46) |
| A feed's row of `swipeCommit`, `liftMenu` and a backdrop `interact` put together by hand | two of them answer one press; the hold blurs once a row | `feedRow(key, ...): body` (0.99.46) |
| A chat's box made of an `edit` and a Send button | a tall box or a cramped one, Enter a new line, no stop | `composer(draft, "Message", busy = answering)` (0.99.45) |
| A grid of cells drawn with `row`s and arrow keys of the app's own | every cell made each frame; the focus lost as it scrolls; no ring, no screen reader | `for c in visibleCells(n, cellH, cellW, key = ...)` (0.99.45) |
| A page's parts timed from a `pageAt` of your own | one more variable to set at every page change | `risen(i): body` (0.99.32): timed from the page's opening by itself |

## In five lines

1. Controls are calls made every frame; your variables hold the state.
2. Rows take widths: pixels, `0` the control's own, `-1` a share of the rest.
3. A control of your own: `place`, `interact`, draw, `accessNode`.
4. A sheet of your own: `sheetCard`, `sheetScrim`, `sheetFace`.
5. Files, settings and CSV: `dataDir`, `loadSettings`, `readCsv`.
