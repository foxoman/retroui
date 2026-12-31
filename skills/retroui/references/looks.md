# Looks, text and the window

(Retro Nim UI 0.99.60 -- a reference of the `retroui` skill: SKILL.md says when to read it.)

How the app looks: the schemes and the looks (Classic, Glass, Gloss, Harmony, Web, Lumen), fonts and
text size, the window's frame, the glass material, pictures drawn as nine-patches.

## New in 0.99.46

- The Lumen look, Windows 11's: `uiLook = lookLumen` (`lumenLook()`; `flatLook()` too; dialogs are
  panels in the middle with their buttons on a strip). Its schemes `LumenLight`, `LumenDark`
  (`lookSchemes(lookLumen)`); `useLumenAccent(color(16, 137, 62))` the accent a person picks, both
  schemes made from it (`RETRO_LOOK=lumen RETRO_ACCENT=108943 ./app` to try). An app's own style
  wins. Controls 32 high, text of 14 on a desktop. For a Windows app, or a desktop app that should
  look of today; Glass for a phone's; Web for a brand's color.
- A control of your own in Lumen: `lumenButton(r, pressed, hot, primary, enabled)`,
  `lumenField(r, focused, hot, enabled)`, `lumenCard(r)`, `lumenRow(r, chosen, hot, down)`,
  `lumenShadow(r, radius)`, inks by name `lumenColor(liText2)`; words take `lumenWords(liText2)`
  (solid).
- Glass has iOS 26 and 27's measures with a finger: text 17, page margins 16, rows 52, a switch 63
  by 28, bar buttons 44, the tab bar 62. Content is plain cards, glass only what floats:
  don't put `glassSurface` behind a list. `setBaseTextSize(15)`: the text as before.
- `systemSemibold`: Glass and Lumen write bold in the system font's semibold.

## New in 0.99.44

- A design from a DESIGN.md -- github.com/VoltAgent/awesome-design-md's (Linear, Stripe, Claude,
  Notion, Apple and a hundred more; getdesign.md browses them) or the person's own --:
  `useDesignMd(staticRead("DESIGN.md"))` (the Web look in its colors and corners; `RETRO_DESIGN=`
  to try); `readDesignMd(text)` gives its `colors`, `radius`, `dark` and the `tokens` to change
  before `useWebTokens`. Its prose is read for the rest: button shapes (`buttonStyle`), shadows
  (`cardStyle.shadow`), type (`setUiFont`) -- see SKILL.md's "A design the person wants".

- The Glass look is Liquid Glass's now (the default on Android and iOS): capsule buttons of
  clear glass, the main one of the accent's glass, round icon buttons; a green switch and a
  slider whose oblong white knob becomes a clear lens while held; a white segment on a gray
  trough; a gray stepper capsule; glass chips and page dots; gray text boxes. A control of your
  own: `if liquidLook(): liquidFace(r, float(r.h) / 2, pressed, hot)` (`tint = accentColor()` for
  the main one), `liquidFill(th.window)` for a quiet track, `liquidChosen(r)` for a chosen part.

- The Web look: `uiLook = lookWeb` (`webLook()`; `flatLook()` too; not `phoneLook()`: dialogs
  are windows). Every kind of control takes a style of the look's own at each frame's start
  (`webStyles`) -- an app's own (`buttonStyle = ...`) still wins, and goes back to the look's
  when the app clears it. Roomier than 3.1 on a desktop (a button 36 high at 14 points).
- From one color: `useWebAccent(color(232, 155, 60))` (both schemes; `webAccent(c, dark)` the
  tokens). The color goes on the main button, a chosen row and chip, switches, sliders, progress
  and the focus ring; the grays lean to its hue as much as it is vivid; the words on it are dark
  for a bright color. `RETRO_ACCENT=e89b3c ./app` to try.
- From shadcn/ui's tokens: `useWebTokens(light, dark, radius = 10)` with `WebTokens` (background,
  foreground, card, popover, primary, secondary, muted, accent, destructive, border, input,
  ring); `webTokens(wbZinc|wbSlate|wbStone|wbNeutral|wbGray, wcBase|wcBlue|wcGreen|wcOrange|wcRed|
  wcRose|wcViolet|wcYellow, dark)` the presets; `webScheme(t)` one `Theme`; `webRadius`.
- `ControlStyle.selectedBorder`: the line round a chosen face (none: `border`). `selectInk()`:
  the words on a chosen row of any style.
- Harmony: the main button the words' color (black on light, `mainFace()`/`mainInk()`), the
  chosen segment a white pill with a soft shadow, a hairline round cards on light. Gloss: rounder
  (buttons 12, fields 8), a soft shadow, lighter lines and faces.
- `toHsl`/`fromHsl` live in core.

## New in 0.99.37 to 0.99.40

- A tool button switched on (`down = true`) shows the look's own pressed face in Glass, Gloss and
  Harmony, dithered in Classic alone (0.99.39).
- `setSplitLook(slQuiet)` once: splits' bars in the window's colour with a small grip (0.99.38).
- Glass with a lens: `dispersion = 0.6` on `backdropBlur` fringes its rim's colours (0.99.37).
- A ✓, ✗, arrow, star or box in a label costs nothing: FreeSans carries FreeSerif's symbols; the
  icons (`nfCheck`, `nfTimes`) still match the icon font's look (0.99.37).
- A colour's spring or bounce no longer overshoots (a flash); positions still do (0.99.37).

## New in 0.99.35

- A theme the person keeps: `saveScheme(path, colors, "Dusk")` writes JSON (docs/scheme.schema.json,
  `SchemeSchema`), `let why = loadScheme(path, colors)` ("" when it was read); `schemeJson`,
  `parseScheme` for text of your own. `schemeEditor` has Save... and Open....

## New in 0.99.15

**Glass over the user's wallpaper** -- the calls an app such as a floating player makes:

- `wallpaperPicture(blur)` (`retroui/wallpaper`): the home screen's picture, blurred once -- not
  every frame. `wallpaperState()` says why it is nil: `wsReady`, `wsAsking` (the system's dialog
  is up), `wsRefused`, `wsNone` (Android 13 and on to most apps, iOS, the web, a desktop with no
  picture file). The answer to the dialog brings a frame by itself: nothing to poll.
- `floatingPlace()` (`retroui/floating`): where the floating window is -- a read, kept as the kit
  moves the window (0.99.15).
- `beginMask(r, corner, squircle)` with `glassCorner(r)`: a picture in the pane's own corners.
- `glassMaterial(r, show = gsTint, shows = 0.3)`: how much shows through this pane, per call --
  Clear and Clearer as two strengths of one pane, no recipe changed and put back.

**A picture as a frame: `ninePatch`** (`retroui/ninepatch`): its corners kept, its sides and middle
stretched (`neStretch`) or tiled (`neTile`), the middle left out with `fill = false`; insets in the
picture's pixels, corners in dp; `ninePatchOf([at1x, at2x, at3x], insets)` draws the one nearest
the screen's density; a gray picture with `tint` follows the theme; `ninePatchOf(png9)` reads
Android's .9.png (its black border gives the insets and the padding, `ninePadding(n, r)`). On
the GPU its parts are one picture's: one draw. The rule: the looks' own controls stay lines,
fills and shaders -- Classic's bevels are sharp at any scale and do not change. A nine-patch is
for what a shader cannot draw: the user's own art, a game's panel, a chat's bubble, a skin. In
Gloss the parts that could be pictures are listed before any is changed: stitched leather, torn
paper, an embossed bar. `examples/skinned.nim` is a skinned button and a stitched panel.

## In detail

- Control styles: `buttonStyle = ControlStyle(face: paint(top, foot), ink: white, selected:
  paint(red), radius: 999, shadow: 4)` (also `segmentStyle`, `switchStyle`, `sliderStyle`,
  and `fieldStyle` for `edit`, `combo`, `searchBox`, `datePicker`: `selected` its ring with the
  keys; `menuButton` and `splitButton` take `buttonStyle`, 0.99.42)
  draws every button your way; `styled(buttonStyle, pill): button("Play")` only a block's. A
  style whose `face` has no color is off (the look draws). `keepLook: true` (0.99.51: `sliderStyle`, `switchStyle`): the
  look draws the control, in the style's `face`, `selected` and `knob` -- Glass's knob of glass stays. Prefer this to drawing a button by
  hand: keys, focus and screen readers stay the kit's. (0.99.43) Every kind at once from a few
  colors: `styleAll(accent, face, line, ink, muted, radius, bold)` at each frame's start after
  `schemePair` (light and dark follow the scheme; `styleNone()` undoes it); one kind alone:
  `checkStyle`, `toolStyle`, `linkStyle`, `chipStyle`, `cardStyle` (cards, stat tiles, table
  groups), `tabStyle`, `listStyle`, `menuStyle`, `progressStyle` (bars and meters),
  `bubbleStyle`, `sheetStyle`, `tipStyle`, `scrollStyle`. A `toolButton` out of a tool bar takes
  `buttonStyle` when no `toolStyle` is set: don't draw an icon button of your own for it.
- (0.99.43) The system's light or dark is asked anew as the app comes back to the front and, on
  Android, as the night mode changes: `schemePair` and `systemColors` follow it with the app at
  rest. Don't ask `systemDarkMode()` again on resume or on a timer.
  Frames only while something moves; at the end at once with less movement.

- `retroui/fontfolders`: `useFontFolders(app)` at the start,
  `fontFoldersPanel(app)` in settings -- the user's own font folders on
  every system; any font file Windows has is read (.ttf, .otf, .ttc, CFF2,
  .fon/.fnt bitmap fonts, .pfb/.pfa Type 1, .woff: `retroui/fontconv`),
  and `unreadFontFiles(app)` says which could not be and why.

- `retroui/dastkhat`: `carryDastkhat()` -- Arabic, Persian and Latin in one
  font, nine weights (`fontStyles("Dastkhat")`: Thin .. Black); a variable
  font's weights are styles (`fontFace(family, "SemiBold")`).

- `retroui/arabicfonts`: `carryArabicFonts()` -- Scheherazade New, Lateef and
  Markazi Text (`ArabicFamilies`), Regular and Bold: Arabic for books, Persian,
  Urdu, Pashto, Sindhi.

- Shaping and bidi are the kit's own Nim (`retroui/otshape`, `retroui/typeset`):
  never link HarfBuzz or FriBidi into an app for them -- Arabic shapes as
  HarfBuzz 15 does, the Windows 3.1 Arabic fonts too, and the bidi algorithm
  passes Unicode's conformance tests. `fontCombo` lists the fonts used last
  first, then A to Z (`recentFonts`: keep it in the app's settings;
  `fontListOrder`, `noteFontUsed`); `glyphPicker` shows every glyph of a font.

**The glass effect** (the Glass look): the kit's bars, menus, sheets and alerts are glass by
themselves; an app's own important control: `glassButton(label, prominent = true)`,
`glassSurface(r, radius, tint, clear = true)`; tool bar groups between `toolSeparator()`s;
`glassTint` (0 clear .. 1 tinted), `glassSolid` (reduced transparency, the system's followed),
`scrollEdge(r, top)` beside an app's own bar over scrolling content. Never glass on content.

- Themes: `ui.theme = Dark` (`builtinThemes`: 37, ten of them made for
  phones -- Notes, Snow, Mint, Sky, Blossom, Lavender, Sunset, Graphite,
  Dusk, Night Notes --, the Glass, Gloss and Harmony looks' own, and Cheddar,
  Twilight, Tangerine and Sage), or the `theme` option; a `Theme` of your own is an
  object of colours. Never write a fixed colour for "good" or "bad":
  `goodColor()`, `warnColor()`, `badColor()`, `infoColor()` (and
  `goodBack()`... behind text) follow the scheme, dark ones too.

- A look of your own is the kit's controls with options, not controls
  drawn again (docs/customizing.md; `examples/bmi.nim`):
  `button("Save", accent = true, style = style(bold = true, size = 1.3), h = dp(42))`,
  `spin(n, 0, 99, w = dp(110), h = dp(44), style = style(size = 1.5))` (`edit`,
  `intEdit`, `numberEdit` too), `group "Title", glCaption: ...`,
  `radio("Metric", unit, 0, boxed = true)`, `withTheme(t): ...`,
  `withTextStyle(style(size = 1.2)): ...`, `gauge(title, v, lo, hi, bands)`
  and `rangeBar(bands, v, lo)` with `Band(upTo: 25, label: "Healthy")`,
  `pill("Paid", goodColor(), nfCheck)`, `toolSeparator(line = true)`,
  `toolSpace()` (what follows: at the bar's right end), and for the 3.1
  frame `app(..., captionIcon = true, captionAlign = caLeft, captionStyle
  = style(...))`. Only what no option gives is drawn on a `canvas` (its
  sizes are real pixels: `canvas(dp(120), dp(40))`). BMI Studio does it in the
  Glass look with nothing drawn: `beginMaterialCard(classColor(), h, pad)`,
  `materialLabel`, `segmented`, `spin(style = style(light = true, size = 2.0))`,
  `styled(buttonStyle, ControlStyle(face: paint(top, foot), radius: 999, shadow: 4))`,
  `largeTitle`; `gauge`, `rangeBar` and `pill` are drawn for the Glass look by the kit
  (0.88: round-ended arcs and a knob, rounded tinted cells, a capsule).

- Text size: 12 pixels per em at 100 % on desktops and tablets, 15 on
  phones; controls grow with the text. An app starts at the system's text size, as iOS's apps
  do (0.95, `systemText`): the size of the system's own apps' text at the size the person chose
  -- iOS's body (17 points: 113 %), Android's (16 sp: 107 %, its larger sizes growing less, as
  Android's own), a Mac's 13 points (108 %), GNOME's interface font (11 points: 122 %), KDE's,
  Xfce's and MATE's (10: 111 %), Windows' 9 points (100 %) times its Text size --, followed as
  it changes. The user makes it larger or smaller from there in `appearanceSettings` (A-, A+,
  A back to the system's); that step is what `look = "..."` keeps. `setTextScale(120)` sets it
  (don't set 100 at the start: it throws away the size the person chose), `setUiScale(125)`
  everything, `setBaseTextSize(14)` your app's 100 %. Tests and pictures stay at 100 %
  (`-d:retroNoSystemFont`). `systemPrefs().textScale` says the system's; `fontSizeOf` and
  `desktopFontScale` read a desktop's font setting.

- Fonts: the system's by default (0.92, `ufSystem`: Segoe UI, San Francisco, the Linux
  desktop's, Android's; FreeSans for the letters it lacks, and on the web or where none is
  found; `systemFontRead()`, `systemFontName()`, `installedFonts()`; `setUiFont(ufSans)`
  before `startApp` for the kit's own always; `RETRO_FONT=sans` to try; tests and pictures
  build with `-d:retroNoSystemFont`). FreeSans (its Arabic RetroSans's, drawn for it: Latin
  and Arabic on one line), FreeSerif, FreeMono (`setUiFont(ufSerif)`...), built in with
  Arabic, Thai and Vietnamese -- a letter a face has not drawn (Thai) from FreeFont; Suhar
  App is gone (0.95; `ufSuhar` gone too, 0.99.20: `ufSans`; `style(read = true)` and `style(light = true)`
  in the UI's font); `loadUiFontFile(path)` for a font of your own,
  `setUiFontVariable(data)` one variable font file for every style (its weights, italic and
  optical size); a font's own GSUB and GPOS shape its Arabic (with presentation forms or
  without); `label`, `paragraph`, `styledText`, `heading` grow by what their marks reach
  (`inkReach`), `setTallLines(true)` makes every line tall for fully vowelled text; an Arabic
  paragraph in an English interface is set from the right (`lineStart`); `appearanceSettings` lets
  the user choose (theme, font, text size, Sharp text, window frame,
  title bar buttons) and
  `look = "myapp"` keeps it.
- The window's frame: `frame = wfUnified` puts the app's own first bar (`menubar`, `toolbar`,
  `navBar`, `appBar`) in the title bar's place with the window's buttons on it, on macOS, Windows
  and Linux (`unifiedOn = {dsMacos, dsWindows}`: only there); `setUnifiedTitleBar(on)` while it
  runs. An empty part of the bar moves the window. A bar drawn by hand: `let room =
  titleBarRoom(bar)`, its controls between `room.left` and `room.right`. `wfClassic` is 3.1's frame,
  `wfSystem` the system's; the default is the system's, and the user may switch.

- Arabic and right-to-left text work everywhere (joined, bidi);
  `setRightToLeft(true)` (or `setUiLanguage("ar")`) mirrors the interface -- captions on
  the right, rows from the right; `setRtlInterface(true)` alone only makes mixed lines read
  right to left. Markdown in Arabic reads
  right to left by itself: its lists' bullets, its quotes' bars and its
  tables' first column at the right.
  In a control of your own turn no place by hand (the whole frame and the pointer are mirrored):
  only `wayKey()` for its arrow keys, `inWay(glyph)` for an arrow that is a letter, and
  `unmirrored(r): ...` for what is read from its left everywhere (0.99.60).
- A theme's reach (0.99.60): `chartPalette = @[...]` every chart's colors, `codeColors[cwComment] = c`
  every code box's; a red or a green of your own: `schemeOr(ui.theme.bad, color(200, 30, 40))`, a count's:
  `badgeColor()` with `badgeInk()` on it.

- The window frame: the system's or the Windows 3.1 frame (`frame` option;
  users switch from the control or system menu; kept per app). The 3.1
  frame takes the theme's colors and has a size grip in its bottom right
  corner (the status bar's end; `sizeGrip()` says where). `resizable = false`
  (`setResizable`) keeps the window's size: no sizing border, maximize
  button or grip, and the system's frame fixed too.

- Gloss: `uiLook = lookGloss` (glossy -- iOS 6's parts measured and drawn in code --, lit bars, menus as
  popover lists, a switch with ON and OFF, a black tab bar, the window plain or with
  pinstripes (`glossPinstripes = true`), its blue parts in the scheme's hue -- `glossTone(s, v)`,
  `glossTint(iOS6color)`, `glossDetail()` -- gray buttons and
  the default one blue -- `button(label, isDefault = true)`; `GlossLight`, `GlossDark`), at the same sizes; `glassLook()` is true in it too,
  `glossLook()` tells it apart (the Matte look is gone since 0.87, `lookMatte` since 0.99.20:
  `lookGlass`); `lookSchemes(look)`, `titleBar`, `barFace`, `tintedFace`.

- Harmony: `uiLook = lookHarmony` (or `setLook(lookHarmony)`): flat -- every face one plain
  color, no outline, light, shadow or blur: buttons gray pills, their labels in the highlight
  (the default one the highlight), fields a veil of the text's color, white cards on a light
  gray window, a page's bar the window's color with Back an arrow and the title after it;
  `HarmonyLight`, `HarmonyDark`, any other scheme as it is. The same sizes as Glass and Gloss
  (`glassLook()` and `phoneLook()` true in it too); `flatLook()` tells it apart, `flatVeil()`,
  `flatCard()` and `flatInk()` draw a control of your own in it; its tab bar's and side rail's
  chosen place a soft pill, its ink `flatChosen()` (the highlight dark enough: `contrastOf`
  >= 4.5). The quickest rounded look: pick it when speed matters most (a big window redrawn
  often, a slow device).

- In Glass, Gloss and Harmony a page or list that scrolls fades at its top and foot
  (`fadeScrolling`, the user's "Fading edges"; `fadingEdges()` and `scrollFade` for a control
  of your own). Glass's cards take the scheme's colors (`glassFromScheme`; Glass Light and
  Glass Dark as made).

- The phone looks (0.93) draw a surface with shadows, not a line round it: a control of your
  own uses `liftedFace(r, face, radius, sunk = field)`, `focusHalo(r, radius)` while it has the
  keys (the ring outside it, apart), `softRoundRect` for a soft shadow (`hollow = true` under
  something opaque). A control is a capsule (`glassRadius`), its text `textInset(r)` in, an icon
  `capPad(r)` in; `checkSize()` for a box. Shapes, edges, focus and motion are the app's to set in
  `MobileStyle` (`corner`, `cardCorner`, `smoothing`, `gap`, `shadow`, `edge`, `focusRing`,
  `focusGap`, `focusWidth`, `motion`). `fadeToTheme(t)` sets a scheme with a cross-fade
  (`themeFade` ms); `ui.theme = t` is at once.

- The newer looks' feel (0.94; Gloss's too, 0.95), for a control of your own: `motionFor(mkPress | mkState |
  mkPopover | mkPage, leaving)` how long its movement takes; `elevation(r, radius, elControl |
  elCard | elFloat)` its shadows in layers, drawn before it; `pressShape(r, pressed)` the rect it
  is drawn in (96% while pressed), `pressLight(r, radius, onLight)` after its face; `pillRadius()`
  a chosen row's corners inside a rounded box; `drawTabular(x, y, s, c)` a number that changes as
  it is looked at (`align = alRight`; `text(x, y, s, c, align = alCenter)` too, 0.99.9); `arc(cx,
  cy, r, a0, a1, width, c)`, `discs(points, r, c)`, `faded(alpha): ...` (a part seen through as one
  layer) -- `disc` and `ring` are the GPU shader's, free to resize each frame; `pictureEdge(r)` over a picture you draw; `rimLight(r, radius)` a card's edge
  lit where the pointer is near (a soft glow kept inside its rounded shape, the rim lit there,
  fading; nothing with less movement). A button that is an icon alone gets its tip
  (`toolButton(nfSave, "Save")`) -- the kit names its own glyphs, and a debug build writes the
  buttons it can't name.

- Words that read, in every scheme and look (0.95, the Apple audit): `secondaryText()` for
  dates, details, counts, hints -- 4.5 to 1 on the window and the fields (7 with `moreContrast`),
  never `th.gray`, which is for what can't be used now --; `goodInk()` for green words (done,
  paid, online); `style(size = smallText(0.8))` for small words (never under 10 points on a
  desktop, 11 with a finger); `moreContrast` (More contrast in Appearance, and Apple's Increase
  Contrast) firms the newer looks' edges and words, the look kept. On a Mac (`macTextKeys`, on by
  default there) a text box takes the Mac's keys -- Command with the arrows the line's and the
  text's ends, Option a word, Control+A and E --, and the menu bar's About, Options/Settings/
  Preferences and Exit go where a Mac has them by their words (`macRoleOf`): write the menus
  once, as on Windows. iOS's text size: `contentSizeScale(category)`.

- The phone controls' own colors and sizes, as `Theme` is for colors: `mobileStyle =
  MobileStyle(bar: c, barText: c, statusBar: c, tabBar: c, tabText: c, tabChosen: c,
  sideMenu: c, sideMenuText: c, group: c, groupLine: c, rowText: c, rowDetail: c,
  groupCorner: 14.0, rowHeight: 50)` -- each left out stays the look's --, or
  `withMobileStyle(s): ...` for a part of the window.

- The Glass look: `uiLook = lookGlass` before `startApp` (users pick "Look" in
  `appearanceSettings`, kept with `look`) draws every control as frosted glass --
  capsule buttons, rounded check boxes and switches in the highlight, slim scroll
  bars, rounded menus and groups -- at 3.1's sizes, in any scheme (`GlassLight`,
  `GlassDark` are made for it; the high-contrast ones stay Classic). `glassLook()`
  tells a control of the app's own which to draw; `glassFace`, `glassWell`,
  `glassAccent`, `fieldFace` (a field, rounded, the ring while it has the keys),
  `beginView` / `endView` (0.99.49: the frame of a table, a list, a page, in every look),
  `glassTrack` (a segmented choice's), `glassCard` (a card's color), `softShadow`,
  `selectFill`, `roundFrame` and `roundRectShaded` draw its parts (`smooth = true`, or
  `smoothCorners = true` for all: a squircle's corners, not a circle's). Its menus, dialogs
  and dropped lists are real frosted glass (`frostedGlass`; `frostedFace(r, back)`
  for a popup of the app's own). A page's tabs are a segmented control over a card,
  groups and cards rounded cards.

- The glass material (a dark frosted card that is mostly itself -- body, a band of light, the
  accent's glow from its foot, a fixed grain, a hairline rim, squircle corners):
  `glassMaterial(r, radius, accent = green, show = gsFrosted)` (`gsClear`, `gsSolid`; `gsTint`
  over a picture you blurred yourself -- nothing blurred again, 0.99.10);
  `materialCard(accent): ...` a card of it in the layout (`beginMaterialCard(accent, show, w,
  h, radius, pad)`); `onMaterial(accent): ...` the controls on a pane of your own (see-through
  tracks, the chosen part in the accent); `materialValue("21.8", "km/h")` and
  `materialLabel("Avg. speed:", "30 km/h", apart = false)` for its words; numbers in
  `glassRecipeDark` / `glassRecipeLight` (change them before drawing). `style(light = true)`
  marks large numbers (in the UI's font). With the glass effect the Glass look's cards, groups,
  sheets, menus and bars are made of it.

- `setLook(lookGlass)` switches look and colors together; `setLook(lookGlass, dark = true)`
  fixes them dark (systemColors off). Don't assign `ui.theme` from `lookSchemes` by hand.

- Surfaces: `surface frostedSurface(): ...` -- a panel that blurs what is under it
  (a photo, a map), rounded and shadowed, what is in it kept in its corners;
  `Surface(blur, face, corner, shadow, border, pad)` for another (a card that
  floats: `Surface(face: ui.theme.face, corner: 8, shadow: 10)`); `drawSurface(r,
  s)` at a rectangle of the app's. `backdropBlur(r, radius, tint, corner)` blurs
  what is drawn so far under `r` (kept while that does not change: cheap to leave
  on screen); `masked(r, corner): ...` keeps what is drawn inside rounded corners
  (a picture in a circle: `corner` half its side).

- Title bars the kit draws (the 3.1 frame, dialogs, `mdiWindow`s) have
  Windows 95's minimize, maximize and close buttons; X does what Alt+F4,
  Esc (a dialog) or Ctrl+F4 (an inner window) does, so `closeRequested`
  still lets the app ask to save. `captionButtons = cbWin31` before
  `startApp` gives 3.1's two triangles and no close button; users pick
  either in `appearanceSettings` ("Title bar buttons", kept with `look`)
  or the 3.1 frame's window menu. A `msgBox` whose last button is not
  Cancel, Close or OK (Yes/No) grays its X. Windows 11 shows its snap
  layouts over the 3.1 frame's maximize button.

- Scaling: sizes and text follow the screen's scale exactly (125 %, 150 %,
  175 %...), lines stay on whole pixels; nothing to do in an app.

## Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Asking `wallpaperPicture` every frame or every few seconds | a read and a blur each time; on Android a call into the system | once, then `wallpaperState()` to know why it is nil |
| Changing `glassRecipeDark.clearShows` round one pane | every pane between drawn with it | `glassMaterial(r, show = gsTint, shows = 0.3)` |
| A nine-patch for a look's own control | blurred at another scale, a theme's colors lost | lines, fills and shaders; `ninePatch` for the user's art |
| Insets given in dp | corners cut or doubled at 2x and 3x | insets in the picture's pixels; the corners are dp by themselves |
| `setTextScale(100)` as the app starts | the size the person chose thrown away | `setBaseTextSize` for your 100 % |
| Secondary words in `th.gray` | too faint to read: that is the grayed color | `secondaryText()` |
| Glass on content | words hard to read over what moves | glass on bars and controls; `scrollEdge` beside a bar of your own |

## In five lines

1. A look is the kit's controls with options: `setLook`, `uiLook`, the schemes.
2. Text follows the size the person chose; yours is `setBaseTextSize`.
3. The glass over a wallpaper: `wallpaperPicture` once, `wallpaperState`, `glassMaterial(shows)`.
4. `ninePatch` draws the user's art and skins, never the looks' own parts.
5. Words read: `secondaryText()`, 4.5 to 1.
