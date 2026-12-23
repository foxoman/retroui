# The desktop audit (0.94)

A review of the kit as a desktop toolkit: its controls' shapes, its windows, menus, the
keyboard, the mouse, the focus and what a screen reader hears -- in all six looks (Classic,
Glass, Gloss, Harmony, and since 0.99.46 Web and Lumen), light and dark, and high contrast. Every finding says how to see it
again, what it costs a person, the smallest fix, and where that fix is tested. What could not be
tested here is said plainly at the end.

## What the kit is, as a desktop toolkit

- It draws every control itself, the same on Windows, macOS and Linux; the system gives it a
  window, input, fonts, the clipboard and a screen reader's bridge (uirelays). So the kit owns
  what a native toolkit gets from the system: focus order, menus by the keys, tooltips, names
  for a screen reader.
- Immediate mode: a control exists in the frame that draws it. A control that is not drawn
  any more -- a row deleted, a page changed -- is gone at once, with the focus it had.
- Four looks over one set of controls, each kept as it is (nothing here changes a look's
  colors or what it is): the 3.1 look square and framed; Glass rounded, shadowed, lit; Gloss
  iOS 6's; Harmony flat.

## How it was checked

1. **The probes** (`tests/audit_desktop.nim`): each a short, scripted use of the controls as a
   person makes it -- presses, drags, the wheel, Tab, Alt, the arrows, Esc, Shift+F10 --, in a
   window kept in memory. Each prints PASS, or FINDING with what it saw, the look it saw it in
   and how to see it again. Since 0.95 every probe runs in each of the looks (six since 0.99.46) -- the
   program runs itself once a look --, the focus ring in each look's light and dark schemes
   too (Gloss's Dark and Onyx among them):

   ```sh
   nim c -r tests/audit_desktop.nim           # all of them, in each look
   nim c -r tests/audit_desktop.nim focus     # those with "focus" in their name
   AUDIT_LOOK=gloss build/audit_desktop       # in one look
   ```

   On 0.93: 32 probes, 4 findings. On 0.94: 32 probes, none. Since 0.95, in four looks: 73
   probes, none; 0.99.46, in six: 109, none.
2. **By eye**: every control of the gallery in each look and scheme, light and dark; the
   pictures of docs/controls.md made again (`tools/shots.nim`).
3. **The tour** (`tests/drive/run.sh`, `TOUR_STRICT=1`): the gallery's every page driven by
   the names a screen reader reads; 0.94 adds two checks to it -- every button named, and no two
   tap targets closer than 8 design pixels on the phone's pages.

## Findings

P1: a person is stopped or loses their place. P2: it works, but worse than it should.

### P1 -- the focus lost when its control goes

- **Repro**: a button, then four buttons in a loop; Tab to the second of the four; remove it
  from the list (as a Delete key's command does).
- **Saw (0.93)**: the focus stayed with the control that was gone: nothing showed it, and the
  next Tab went to the window's first control.
- **Costs**: a keyboard or screen reader user, deleting rows one by one, loses their place
  after each, and Tab throws them back to the top of the window.
- **Fix (0.94)**: the focus goes to the control that took its place -- the one after the nearest
  control before it that is still there; the first gone, the one after it. Only when it went
  while the person was on the keyboard (the focus ring showing) and is gone, not grayed: a
  grayed button keeps its place, and Tab goes on from it; with the mouse the focus stays
  where it was, so Space and Enter stay the app's -- Retro Atelier's Space for the Hand. A
  control on another page, or nothing near it: as before.
- **Tested**: `tests/test_v094.nim`, "the focus to its neighbour".

### P1 -- a button that is an icon alone has no name

- **Repro**: `toolbar: discard toolButton(nfSave)`, no tip. A screen reader says "button".
- **Costs**: a screen reader user cannot tell one tool button from another.
- **Fix (0.94)**: a button whose only label is one of the kit's glyphs is named by it -- the
  floppy "Save", the folder "Folder open" -- and a debug build writes each button it still
  cannot name, once, with where it is. A tip, `accessName`, or a label still wins.
- **Tested**: `tests/test_v094.nim`, "a button that is an icon alone"; the tour's names check.

### P2 -- Esc doesn't put a tooltip away

- **Repro**: rest the pointer on a button with a tip, 800 ms; Esc.
- **Saw (0.93)**: the tip stayed. WCAG 2.2, 1.4.13: what shows on hover can be dismissed
  without moving the pointer.
- **Costs**: a tip covering what a person (with a screen magnifier, above all) wants to read.
- **Fix (0.94)**: Esc puts it away -- the key is the tip's, so a dialog under it doesn't close
  too --, until the pointer rests on another.
- **Tested**: `tests/test_v094.nim`, "tooltips".

### P2 -- no tooltip with the keys

- **Repro**: Tab to a button with a tip; wait.
- **Saw (0.93)**: no tip. Only the mouse showed it.
- **Costs**: a keyboard user never reads what an icon button does.
- **Fix (0.94)**: the control the keys brought the focus to shows its tip, under it, after the
  same 600 ms. Not with a finger.
- **Tested**: `tests/test_v094.nim`, "tooltips".

### P2 -- shapes: the chosen row's pill rounder than its list

- **Repro**: Glass or Harmony; a list, a grid or a tree in a rounded box; choose a row, hover
  another.
- **Saw (0.93)**: the pill's corners as round as the box's, inside it -- their curves not side
  by side.
- **Fix (0.94)**: the pill's corners are its box's less the room round it (`pillRadius`), in
  lists, grids, trees and menus.

### P2 -- shapes: the tooltip square in the rounded looks

- **Repro**: Glass, Gloss or Harmony; rest the pointer on a button.
- **Saw (0.93)**: the 3.1 look's square tip with its black line, among rounded controls.
- **Fix (0.94)**: in the newer looks a rounded tip, a soft shadow under it, a hairline round it.
  The 3.1 look keeps its own.

### P2 -- focus: two controls with rings of their own

- **Repro**: Glass; Tab to a `quantity` stepper, then to a wheel picker.
- **Saw (0.93)**: each drew its own accent ring, not the look's focus ring every other
  control has.
- **Fix (0.94)**: the look's ring (`focusHalo`); the 3.1 look keeps its dotted one.

## Kept as they are

These were looked at and are the kit's on purpose -- don't change them:

- **Alt alone opens the first menu**, not only the menu bar: one key less to the commands, and
  the arrows then go along the bar (docs/hig.md, "Mouse and keyboard").
- **A grayed menu item is reached by the arrows**, in the menu bar's menus and context menus
  alike, as Windows has it: it is read, and Enter on it does nothing. A person hears what can't
  be done now, and why (its `hint`). A menu opened by the keys has its first item lit; one
  opened by the mouse, none until the arrows move.
- **Space presses a button, Enter the default one**; a press dragged off a button presses
  nothing (in every look).
- **The desktop's control sizes**: a line of text and 9 design pixels -- about 24 high, the
  24 WCAG 2.2 asks of a target --, a mouse's sizes. The bigger ones come with a finger
  (`fingers()`), on a phone, a tablet or a touch screen.
- **Every look's own colors, shapes and fonts**: the fixes above are in the newer looks'
  shapes, or in no look at all (the focus, the names, Esc).

## Not tested

Marked so because the probes run in a window kept in memory, with input made up:

- **The systems' own title bars**: the close, minimize and maximize buttons of a real window on
  Windows, macOS and Linux, snapping, dragging between monitors. (The kit's own windows in the
  app were: double-click, Ctrl+F4, Ctrl+F6.)
- **Screen readers on a real system**: NVDA, JAWS and Narrator on Windows, VoiceOver on macOS
  and iOS, Orca on Linux, TalkBack on Android. Tested: the tree of names, roles and states the
  kit gives them, and what it announces -- not what each reader then says.
- **Typing in other scripts by an input method** (Chinese, Japanese, Korean).
- **A second monitor, two scales at once** (100 % and 150 % side by side), a window moved
  between them.
- **Touch screens and pens on a desktop**, a trackpad's gestures.
- **The GPU's drawing on real hardware** (the probes drew on the CPU).
- **The systems' high contrast and reduced motion settings themselves**: the kit's answers to
  them were (`HighContrast`, `smoothScrolling` off); the setting coming from Windows or macOS
  was not.

## Checks to run again

- `nim c -r tests/audit_desktop.nim`: 109 probes in six looks, no findings (0.99.46).
- `tests/test_v094.nim`: the fixes above, kept fixed; `tests/test_glossfeel.nim`: Gloss's share
  of them (0.95).
- `TOUR_STRICT=1 sh tests/drive/run.sh`: every page by its names; buttons named; targets apart.
- By eye, in each look, light and dark: a list's chosen row and the row under the pointer; a
  tooltip; Tab through a dialog -- the ring outside each control, never cut off.
