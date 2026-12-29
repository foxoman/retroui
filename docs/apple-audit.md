# The Apple audit (0.95)

The kit reviewed against Apple's Human Interface Guidelines -- by the method of
`apple-design-skill` (github.com/dickwu/apple-design-skill, MIT: read for its method and its
numbers, nothing copied): its five lenses in order -- accessibility, the platform's conventions,
craft, interaction, words --, each finding with its numbers, the guideline it rests on, the fix,
and where the fix is tested. Then how the kit looks and behaves on a Mac, an iPhone and an iPad,
and what that brings to every other system. What could not be tried here is said at the end.

## Summary

Before 0.95: **Needs work** -- two findings that fail people (the text's size on iOS, secondary
words too faint in most schemes) and four that make a kit app feel foreign on Apple's systems.
After it: **Good** -- nothing Critical or High left that could be tried here; a few gaps on iOS
and iPadOS listed below, for a device to test them on.

The kit's thesis: one set of controls, drawn by the kit itself on every system, in four looks --
Windows 3.1's, Glass, Gloss (iOS 6's) and Harmony --, with the system's conventions underneath.
What it is remembered by: the 3.1 look, and Gloss's era. That is a point of view, and Apple's own
rule for retro designs is the one the kit follows: the era is the brand; how the controls behave,
and the floor every person needs -- text that scales, 4.5 to 1, targets big enough, less movement,
names for a screen reader --, stay current, in every look. This audit was mostly about that floor.

## How it was checked

- **Measured**: the contrast of every word color on its background in every scheme the newer
  looks ship and the 3.1 look's main ones (WCAG's formula, from the colors' values); the text's
  sizes and the controls' at 100 %, on a desktop and with a finger; read from the kit itself.
- **Read**: the Mac's driver and menu bar (`cocoa_backend.m`, `retroui/macmenu`), iOS's
  (`uikit_backend.m`), what the kit asks the system (`systemPrefs`), the text box's keys.
- **Tried**: `tests/test_apple.nim` (23 checks) -- the Mac's keys pressed on Linux
  (`macTextKeys`), its menu's placement by the items' words (`macRoleOf`), iOS's text sizes
  mapped, every scheme's colors; `tests/test_touchpages.nim` (the flick); the Mac's menu module
  read as a Mac build reads it (`nim check --os:macosx`).

## Critical

### The text's size on an iPhone and an iPad

- **What**: iOS's text size (Settings > Display > Text Size, and Larger Text) was not read: the
  kit's text stayed at its own size whatever the person chose. On every system the size was read
  once, at the start, and only when larger -- and kept with the app's look after the first run, so
  a later change in the system's settings never came.
- **Why**: Lens 1 -- text scales with the system's setting, and a layout survives the largest
  sizes (`accessibility.md`, `typography.md`).
- **Fix**: iOS's size category read (`contentSizeScale`): the kit's text as big as iOS's own body
  text at the person's size -- 17 at the standard size, 14 to 53 across them. Followed while the
  app runs, on every system that has the setting (iOS, Android, Windows, GNOME), smaller sizes
  too; the user's own size in the app (`appearanceSettings`) kept as a step larger or smaller
  than the system's -- and the system's size on every system, docs/android-audit.md.
- **Tested**: `test_apple` (the sizes); a phone's setting changing while the app runs: not tried
  here.

### Secondary words too faint

- **What**: dates, details under a title, counts, hints in empty boxes, a chart's axes, a menu's
  shortcuts were drawn in the scheme's grayed color -- the one for what can't be used now. On its
  window and fields that is 2.4 to 4.5 to 1:

  | Scheme | Grayed on the window | ... on a field |
  |---|---|---|
  | Classic | 3.9 | 3.9 |
  | Glass Light | 3.0 | 3.4 |
  | Gloss Light | 2.4 | 3.8 |
  | Harmony Light | 2.9 | 3.2 |
  | Glass Dark | 4.6 | 3.9 |
  | Gloss Dark | 4.5 | 3.9 |

  Glass Light's links read 4.4 to 1 on its window; green words ("The same: this is that file.")
  4.2 to 4.3 on the light schemes' fields; the accent's words on a dark scheme's fields 2.9 to 4.0.
- **Why**: Lens 1 -- text up to 17 points needs 4.5 to 1 (`color.md`, `accessibility.md`).
- **Fix**: `secondaryText()`: the text's color moved toward the window only as far as 4.5 to 1
  allows, on both the window and the fields, in every scheme -- 67 places drawn in it; the grayed
  color left for what can't be used now. Glass Light's link 5.0 to 1; green words in `goodInk()`;
  the accent's words (a navigation bar's Back, a chosen tab's label) moved until they read on
  both window and fields. Every one of the 37 built-in schemes checked.
- **Tested**: `test_apple`.

## Improvements

### High -- the app's menu on a Mac

- **What**: the Mac's app menu had Hide and Quit only. An app's About sat in its Help menu, its
  Options in Tools, its Exit in File -- where Windows has them.
- **Why**: Lens 2, desktop -- the app's menu holds About, Settings (Command-comma) and Quit
  (`the-menu-bar.md`, `settings.md`).
- **Fix**: on a Mac the menu bar is built with About first in the app's menu, the app's Options,
  Settings or Preferences under it as "Settings…" with Command-comma, File's Exit left out (Quit
  is Command-Q), the line that came before it with it. Nothing changes in the app's code or on
  other systems (`macRoleOf`).
- **Tested**: the placement by the items' words, in `test_apple`; the menu bar itself built only
  on a Mac -- **not tried here**.

### High -- the Mac's keys in text

- **What**: in a text box on a Mac, Command+Left and Right moved by a word -- Windows' Ctrl.
- **Why**: Lens 2 -- standard shortcuts respected (`keyboards.md`).
- **Fix**: `macTextKeys` (on by itself on a Mac, and on an iPad's keyboard): Command with Left and
  Right the line's start and end, with Up and Down the text's; Option a word, to its end going
  right; Control+A and Control+E the line's ends; Command+Backspace the line before the caret --
  Option+Backspace and Delete a word, as they already were.
- **Tested**: `test_apple`, the Mac's keys pressed on Linux.

### High -- the Mac's Dark appearance

- **What**: a kit app on a Mac stayed light when the Mac was dark, unless the app turned
  `systemColors` on.
- **Why**: both -- light and dark appearances, following the system's, with no switch of the
  app's own needed (`dark-mode.md`).
- **Fix**: `systemColors` on by default on a Mac, as on phones: the look's light and dark schemes
  as the Mac goes; a scheme the user picks still wins, and an app's own theme stays.
- **Tested**: the setting; the Mac changing over -- **not tried here**.

### High -- Increase Contrast

- **What**: a Mac's Increase Contrast, and iOS's Darker Colors, put a kit app in Windows' High
  Contrast colors -- black and yellow, or black on white --, whatever its look.
- **Why**: Increase Contrast asks for stronger fills and borders in the app's own design
  (`accessibility.md`; the glass checklist's accessibility states).
- **Fix**: `moreContrast`: the look's own colors, with secondary words at 7 to 1, the hairlines
  round fields, cards and groups two and a half times as strong, every surface's edge a line that
  shows, a picture's edge firmer. Followed from the setting on Apple's systems; on the others a
  choice in `appearanceSettings` ("More contrast"), the system's high contrast still giving its
  own colors -- as Windows' users expect.
- **Tested**: `test_apple` (7 to 1 in every scheme; a text box's edge darker in Glass).

### Medium -- the smallest words

- **What**: a tab bar's labels, badges, a chart's small figures were drawn at 0.72 to 0.82 of the
  text: 8.6 to 9.8 points on a desktop, 10.8 with a finger.
- **Why**: Lens 1 -- at least 10 points on a desktop, 11 on a phone (`typography.md`).
- **Fix**: `smallText(k)`: `k` of the text, but never under 10 points on a desktop and 11 with a
  finger; the kit's 14 small styles drawn with it.
- **Tested**: `test_apple`.

### Medium -- a list's rows on a desktop

- **What**: a list's, a tree's, a grid's rows were 18 pixels high at 100 %.
- **Why**: Lens 1 -- a pointer's target at least 20 by 20 points on a desktop
  (`accessibility.md`).
- **Fix**: 20 (`Metrics.itemH`: the text's line and 4). Every list in every look is two pixels
  taller a row.
- **Tested**: `test_apple`; the guide's pictures made again at the release.

### Medium -- a flick back

- **What**: a page's Back by a finger from its left edge went back only past a third of the
  width; a quick flick a little way in sprang home -- though its own words said a flick would do.
- **Why**: Lens 2, mobile -- swipe to go back as the system's own (`designing-for-ios.md`,
  `gestures.md`).
- **Fix**: going back at a pixel a millisecond or faster, past 24 design pixels, goes back.
- **Tested**: `test_touchpages` (80 pixels in two quick moves: back; 76 in six slower ones:
  stays). The speed is counted over the frames the finger moved in; held still before letting
  go, no flick.

### Medium -- not fixed: an iPad's pointer

- **What**: the iOS driver doesn't ask for the pointer's hover (no `UIHoverGestureRecognizer`,
  `UIPointerInteraction`): with an iPad's trackpad or mouse, nothing under the pointer lights
  before it is pressed, and tooltips don't come.
- **Why**: Lens 2 -- everything interactive has pointer feedback, a hover state
  (`pointing-devices.md`, `designing-for-ipados.md`).
- **Fix**: in the iOS driver, hover events as the mouse's moves -- to be done with an iPad to try
  it on.

### Low -- not fixed

- **A page under the one swiped back**: while a finger drags a page off, the one before isn't
  drawn under it -- the window shows. The kit draws one page a frame; drawing the one before needs
  it drawn without taking input.
- **A Dock menu** (`dock-menus.md`): none; a Mac app may offer a few commands there.

## Craft notes

- **Point of view**: strong, and spent in one place per look -- the 3.1 look's bevels, Gloss's
  gloss; Glass and Harmony deliberately quiet. Not a template.
- **Glass where it belongs**: Glass's frosted glass is on what floats over the content -- the bars,
  the floating tab bar, menus, sheets, the tool bar's capsules --; cards, lists and fields are
  opaque surfaces with shadows. Reduce Transparency makes the glass solid (`glassSolid`), from the
  system's setting on every system. That is Apple's rule for its glass (Lens 2, both).
- **One accessory questioned**: Glass's rim light on cards (`rimLight`, 0.94) was an outline in
  the accent, lit in three square steps round the pointer -- on a light card it read as a focus
  ring. Kept, and drawn as today's glass catches light (0.95): a faint glow on the card under the
  pointer, kept to its rounded shape, and its edge lit there, fading smoothly along the rim --
  white on a dark card, the edge a little firmer on a light one. Not with a finger, not with less
  movement asked; 0.15 ms a frame while the pointer is over a card.
- **Gloss on an iPhone by default** -- changed: the kit started in Gloss on iOS and Android.
  Apple's guidance lists the realistic textures and gradients of Aqua to iOS 6 as superseded -- an
  app may choose them as its brand, but by default they read as dated on a current phone. Glass
  is the default there now (0.95), Gloss one choice away in Appearance; an app that sets
  `uiLook = lookGloss` -- Retro Music, Mail, Retro DNS, Tasks -- keeps it.

## What works -- keep it

- **The screen reader's bridge** on a Mac and on iOS (`cocoa_backend.m`, `uikit_backend.m`): the
  kit's tree of names, roles and states; every button named (0.94).
- **The system's settings asked**: less movement, less transparency, the appearance -- on a Mac
  and on iOS as everywhere (`systemPrefs`).
- **A Mac's menu bar** at the top of the screen, from the app's own `menubar`, key equivalents
  shown as Command's; the Window menu; Command-W, -M, -Q, -H; the window's place and size kept;
  full screen; Control-click as a right click; the input methods of other scripts.
- **iOS**: safe areas, a page's Back by a swipe from its edge, sheets with a handle closed by a
  drag down, a finger's 44-point reach round small controls (`TouchTarget`), haptics, the
  keyboard's own text input.
- **Layout by the room, not the device** (`ui.roomy`): an iPad's, a folding phone's, a resized
  window's size decide the layout, not the model -- what Apple asks of apps for its folding
  iPhone.
- **Words**: buttons and menu items in title case and saying what they do; what is wrong said
  under a field, with how to put it right (0.94); the command search -- the Mac's Help menu
  search, on every system (`openCommandHud`).

## Platform notes: the kit on a Mac, an iPhone and an iPad

- **On a Mac** the kit is a Mac app in its behavior: the system's title bar and window buttons,
  the menu bar at the top with the app's menu holding About, Settings and Quit, Command for Ctrl,
  the Mac's text keys, Dark and light as the Mac is, Increase Contrast answered in the look.
  Glass is the look nearest a current Mac; the 3.1 look and Gloss are brands an app chooses.
- **On an iPhone**: the text as big as the system's, the safe areas, Back by a swipe, sheets with
  a handle, 44-point targets. Glass by default (see Craft notes).
- **On an iPad**: the same, with the room of a desktop -- the layout from the window's size, a
  hardware keyboard's Mac keys --; the pointer's hover still to come (see Improvements).

## What Apple's platforms bring to every system

What this audit changed is the kit's, not the Mac's or iOS's -- every system gets it:

- **The system's text size followed as it changes**, on every system that has one (a Mac's 13
  points, Android's 16 sp, the Linux desktops' fonts: docs/android-audit.md), and the user's own
  step larger or smaller kept with it.
- **More contrast** as a choice on every system: the look kept, its edges and words firmer --
  beside the system's own high contrast colors where the system has them.
- **Secondary words that read** in every scheme, and **small words never under the least size**.
- **A list's rows 20 pixels high**, a pointer's least target, on every desktop.
- **A flick back** on Android as on iOS.
- **Menus that know their items' places** (`macRoleOf`): the same idea could put Exit, About and
  Settings where each system expects them -- a phone's app has no Exit at all.

## Not tested

The audit ran on Linux, in a window kept in memory:

- **On a Mac**: the app menu's About, Settings and Quit (the module read as a Mac build reads it,
  not run); the Dark appearance followed; Increase Contrast followed; the text keys on a Mac's
  own keyboard (the same code, its keys pressed on Linux).
- **On an iPhone and an iPad**: the text size category read from the system, and changed while
  the app runs; Darker Colors; VoiceOver and Voice Control; an iPad's pointer.
- **Apple's folding iPhone** (0.99.56: its fold, hinge and cameras are read, and the controls keep to its halves): the
  live check runs on the Simulator's iPhone Duo in CI, no device was held.
- **Apple Pay, Sign in with Apple, widgets, Live Activities**: the kit draws none of them; an app
  that adds them follows Apple's own buttons and rules, not the kit's.

**Tried in CI** (0.99.34): `tests/test_macreal.nim` on the macOS runner -- a real Cocoa window's
menu bar (About first in the app's menu, Settings… with Command-comma, no Exit in File) and the
system's Dark appearance followed within seconds, then light again (`defaults write -g
AppleInterfaceStyle Dark`). An iPad's pointer (0.99.34: hover, the wheel, the trackpad's scroll,
the right button, the I-beam over text) is built by CI's iOS Simulator job, not tried by a hand.

## Checks to run again

- `tests/test_apple.nim`, `tests/test_touchpages.nim`: the fixes above, kept fixed.
- `EXAMPLES_FOR=macosx sh tools/examplescheck.sh` and `EXAMPLES_FOR=ios`: the Mac's and iOS's
  code read as they build it.
- On a Mac: an app's About in the app's menu, Settings… with Command-comma, no Exit in File; the
  Mac dark, the app dark (`tests/test_macreal.nim` on a Mac: both); Increase Contrast on, edges firmer. On an iPhone: the text size changed
  in Settings, the app's text following.
