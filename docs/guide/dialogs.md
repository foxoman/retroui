# Dialogs

[The guide](../controls.md) · Before: [Menus and bars](menus-and-bars.md) · Next: [App parts](app-parts.md)

Dialogs are modal, have the 3.1 frame, drag by their titles and scroll
when they are taller than the screen; on a phone they take the screen.
Each is drawn while its `open` is true, and sets it false when it closes,
so `if button("Save as..."): saveOpen = true` is all it takes to show one.

## msgBox

A message with its icon and buttons: the button clicked (from 1) in the frame it closes, else 0.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![msgBox, normal](../controls/msgbox-normal.png) | ![msgBox, touch screen](../controls/msgbox-touch-screen.png) | ![msgBox, dark scheme](../controls/msgbox-dark-scheme.png) |

```nim
var msgOpen = true

discard msgBox(msgOpen, "Retro Files",
               "Delete \"Budget.csv\" for good?\nThis cannot be undone.",
               ["&Delete", "Cancel"], miWarning)
```

**API**

```nim
proc msgBox*(open: var bool; title, message: string;
             buttons: openArray[string] = ["OK"]; icon = miInfo): int
```

A message box while `open`. Returns the number of the button clicked
(1 = first) once, closing it; Esc and the close button count as the
last button. A question with no way out but its answers -- its last
button not Cancel, Close or OK: Yes and No, Abort, Retry and Ignore --
has its close button grayed, as Windows has it (Esc still counts).

```nim
proc msgBox*(open: var bool; title, message: string; buttons: openArray[string]; icon: MsgIcon;
             dontAsk: var bool; dontAskLabel = "Do&n't show this again"): int
```

A message box with a check box under its words -- "Don't show this again" -- bound to
`dontAsk` (keep it with the app's settings). While `dontAsk` is true the box isn't shown:
opened, it answers its first button at once. For a warning the user may well know by
heart; never for one about losing work.

```nim
proc msgIcon*(kind: MsgIcon)
```

A 32x32 message box icon (at 100%: it grows with the UI's size).

## msgBox with Don't show this again

A message box with a check box under its words bound to a `bool` the app keeps with its settings: while it is true the box isn't shown -- opened, it answers its first button at once. For a tip or a warning the user knows by heart; never for one about losing work.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![msgBox with Don't show this again, normal](../controls/dontask-normal.png) | ![msgBox with Don't show this again, touch screen](../controls/dontask-touch-screen.png) | ![msgBox with Don't show this again, dark scheme](../controls/dontask-dark-scheme.png) |

```nim
var tipOpen = true
var tipNoMore = false

discard msgBox(tipOpen, "Retro Paint",
               "Hold Shift while you draw for straight lines.", ["OK"], miInfo,
               tipNoMore)
```

**API**

```nim
proc msgBox*(open: var bool; title, message: string;
             buttons: openArray[string] = ["OK"]; icon = miInfo): int
```

A message box while `open`. Returns the number of the button clicked
(1 = first) once, closing it; Esc and the close button count as the
last button. A question with no way out but its answers -- its last
button not Cancel, Close or OK: Yes and No, Abort, Retry and Ignore --
has its close button grayed, as Windows has it (Esc still counts).

```nim
proc msgBox*(open: var bool; title, message: string; buttons: openArray[string]; icon: MsgIcon;
             dontAsk: var bool; dontAskLabel = "Do&n't show this again"): int
```

A message box with a check box under its words -- "Don't show this again" -- bound to
`dontAsk` (keep it with the app's settings). While `dontAsk` is true the box isn't shown:
opened, it answers its first button at once. For a warning the user may well know by
heart; never for one about losing work.

## saveChangesBox, closeGuard

The question before work is lost: Yes, No and Cancel in Classic; Save, Don't Save and Cancel with what is at stake under it in the newer looks. `closeGuard(dirty, name, save)` once a frame does it all: the window closed with changes asks first, Save calls `save` (closing when it saved), Don't Save closes, Cancel stays.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![saveChangesBox, closeGuard, normal](../controls/savechanges-normal.png) | ![saveChangesBox, closeGuard, touch screen](../controls/savechanges-touch-screen.png) | ![saveChangesBox, closeGuard, dark scheme](../controls/savechanges-dark-scheme.png) |

```nim
var saveAskOpen = true

discard saveChangesBox(saveAskOpen, "Report.txt")
```

**API**

```nim
proc saveChangesBox*(open: var bool; name: string): SaveChoice
```

The question before work is lost, while `open`: "Do you want to save the changes to
“Report”?" -- Yes, No and Cancel in Classic; Save, Don't Save and Cancel, with what is at
stake under it, in the newer looks. Esc is Cancel. Ask it when the document closes, the app
quits or another document replaces it -- and only then: work saved by itself (on a phone)
needs no question.

```nim
proc closeGuard*(dirty: bool; name: string; save: proc (): bool {.closure.} = nil): bool {.discardable.}
```

Call once a frame, after the window's content: when the user closes the window (its close
button, Alt+F4, Exit) while `dirty`, the app asks `saveChangesBox` instead of closing. Save
calls `save` -- true when it saved: the app closes; false (no file picked, the disk full):
it stays --, Don't Save closes, Cancel stays. True in the frame the app is to close.

## propertySheet

The properties of something in pages of tabs, OK, Cancel and Apply under them, as the guide has it: title it "Name Properties"; draw the page of `page` with controls bound to copies of the values and set `changed` when one changes. `saOk` and `saApply`: put the copies in the real thing; `saCancel`: make them again from it. Apply is grayed until something changed; switching pages takes nothing; closed with changes not applied, it asks whether to apply them.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![propertySheet, normal](../controls/propertysheet-normal.png) | ![propertySheet, touch screen](../controls/propertysheet-touch-screen.png) | ![propertySheet, dark scheme](../controls/propertysheet-dark-scheme.png) |

```nim
var sheetOpen = true
var sheetPage = 0
var sheetChanged = false
var reportTitle = "Annual Report"
var reportReadOnly = false

discard propertySheet(sheetOpen, "Report Properties", sheetPage,
                      ["General", "Summary"], 380, sheetChanged):
  case sheetPage
  of 0:
    form 0:
      field "&Title:":
        if edit(reportTitle):
          sheetChanged = true
      field "":
        if checkbox("&Read-only", reportReadOnly):
          sheetChanged = true
  else:
    label "Pages: 12"
```

**API**

```nim
template propertySheet*(open: var bool; title: string; page: var int; pages: openArray[string];
                        width: int; changed: var bool; body: untyped): SheetAction
```

A property sheet: the properties of something in pages of tabs (`pages`), OK, Cancel and
Apply under them, as the guide has it. Title it "Name Properties". `body` draws the page of
`page` (a `case page`) with controls bound to copies of the values -- set `changed` when
one is changed --; on `saOk` and `saApply` put the copies into the real thing, on `saCancel`
(and when it opens) make them again from it. Switching pages takes nothing; closing it with
changes not applied asks whether to apply them. Returns what was pressed.

```nim
proc beginPropertySheet*(open: var bool; title: string; page: var int;
                         pages: openArray[string]; width: int; changed = false): bool
```

Starts a property sheet (see `propertySheet`): true while it is `open`. `changed`: there
are changes not applied -- closed by Esc or its close button, it stays to ask about them.

```nim
proc endPropertySheet*(open: var bool; changed: var bool): SheetAction
```

Ends a `beginPropertySheet`: the pages' tabs, then OK, Cancel and Apply under them (Apply
grayed until something `changed`); what was pressed. `changed` goes back to false once
the changes are taken or thrown away.

## inputBox

A question with a text box: true once, when OK is clicked.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![inputBox, normal](../controls/inputbox-normal.png) | ![inputBox, touch screen](../controls/inputbox-touch-screen.png) | ![inputBox, dark scheme](../controls/inputbox-dark-scheme.png) |

```nim
var inputOpen = true
var inputText = "Untitled"

discard inputBox(inputOpen, "Save as", "&File name:", inputText)
```

**API**

```nim
proc inputBox*(open: var bool; title, prompt: string; text: var string;
               password = false; width = 320): int
```

Asks for one line of text while `open`; returns 1 for OK, 2 for
Cancel or Esc (once, closing it).

## dialog

A dialog of your own: any controls in its body. Esc closes it. Something a control in it opens over it -- a page of choices, a dialog of its own -- is drawn as the dialog ends with `afterDialog(proc () = ...)`, so it lies over the dialog and not under the rest of its content (a settings row's page of choices does it by itself). Before it (0.99.46): `noCloseButton()` -- it waits for one of its buttons, Esc nothing --, `dialogAsAlert()` -- a small box even where dialogs are whole pages. In the Lumen look its last row of buttons stands on a strip at its foot.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![dialog, normal](../controls/dialog-normal.png) | ![dialog, touch screen](../controls/dialog-touch-screen.png) | ![dialog, dark scheme](../controls/dialog-dark-scheme.png) |

```nim
var dlgOpen = true
var dlgCopies = 2
var collate = true

dialog(dlgOpen, "Page setup", 300):
  form 0:
    field "&Copies:":
      spin(dlgCopies, 1, 99)
    field "":
      checkbox("&Collate", collate)
  row:
    spring()
    if button("OK", isDefault = true):
      dlgOpen = false
    if button("Cancel"):
      dlgOpen = false
```

**API**

```nim
template dialog*(open: var bool; title: string; width: int; body: untyped)
```

A modal dialog, `width` design pixels wide (520, not `dp(520)`; no wider
than its window), shown while `open` is true. Esc,
the close button (`captionButtons`) and the control-menu box close it;
drag it by its title. Work that
takes a while in it (its OK) is named by its title in the box that
comes up.

```nim
proc afterDialog*(draw: proc () {.closure.})
```

Draws `draw` -- a dialog or a page of its own, opened from a control in a dialog (a settings
row's page of choices) -- as the dialog it is called in ends, so it lies over that dialog
and not under the rest of its content; outside a dialog, now.

```nim
proc noCloseButton*()
```

(0.99.46) The next `dialog` waits for one of its buttons: its close button grayed, Esc nothing.

```nim
proc dialogAsAlert*()
```

(0.99.46) The next `dialog` a small box even where dialogs are whole pages (`dialogPages`).

## progressBox

A modal box with a progress bar while work goes on: true once when the user cancels.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![progressBox, normal](../controls/progressbox-normal.png) | ![progressBox, touch screen](../controls/progressbox-touch-screen.png) | ![progressBox, dark scheme](../controls/progressbox-dark-scheme.png) |

```nim
var copying = true

if progressBox(copying, "Copying", "Copying 12 files to Backup...", 0.45,
               detail = "Budget 2026.csv"):
  discard
```

**API**

```nim
proc progressBox*(open: var bool; title, message: string; value: float;
                  detail = ""; canCancel = true): bool
```

A modal box with a progress bar while `open`; true (once) when the
user cancels (Cancel or Esc).

## wizard, stepDone

A dialog of steps with Back, Next and Finish. `stepDone(false)` keeps Next disabled until the step is filled in.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![wizard, stepDone, normal](../controls/wizard-normal.png) | ![wizard, stepDone, touch screen](../controls/wizard-touch-screen.png) | ![wizard, stepDone, dark scheme](../controls/wizard-dark-scheme.png) |

```nim
var wizOpen = true
var wizStep = 1
var street = "Al Khuwair Street"

discard wizard(wizOpen, "New company", wizStep,
               ["Name", "Address", "Bank", "Done"], 480):
  label "&Street:"
  edit street
```

**API**

```nim
template wizard*(open: var bool; title: string; step: var int;
                 steps: openArray[string]; width: int; body: untyped): WizardAction
```

A dialog of `steps` (their names at the left, Back, Next >, Finish and
Cancel at the bottom); `body` draws the page of `step` (a `case
step`). Call `stepDone(false)` in a page whose fields are not filled in
yet. Returns what was pressed: `waFinish` (then `open` is false),
`waCancel` (also Esc), `waNext`, `waBack` (`step` already moved).

```nim
proc stepDone*(ok: bool)
```

In a `wizard`'s page: Next (or Finish) is enabled only when `ok`
(what this page asks is filled in).

## aboutBox

The About dialog: a banner in the blue of a 1994 Setup screen with the icon, name and version; pages About, What's New and Credits; Copy Info for a report of a fault. With touch sizes in Glass and Gloss it is a phone's page (on Android and iOS the whole screen, Close on its bar): the icon large over the name and the version, then groups -- the version, who made it, the website and the e-mail to tap, what it is, What's New, Credits, This Device -- and Copy Info.

| Normal | Dark scheme |
|---|---|
| ![aboutBox, normal](../controls/aboutbox-normal.png) | ![aboutBox, dark scheme](../controls/aboutbox-dark-scheme.png) |

In the newer looks:

| Gloss | Glass |
|---|---|
| ![aboutBox: Gloss](../controls/aboutbox-gloss.png) | ![aboutBox: Glass](../controls/aboutbox-glass.png) |

| Gloss, dark | Harmony |
|---|---|
| ![aboutBox: Gloss, dark](../controls/aboutbox-gloss-dark.png) | ![aboutBox: Harmony](../controls/aboutbox-harmony.png) |

```nim
var aboutOpen = true

aboutBox(aboutOpen, "Ledger", "2.0",
         ["(c) 2026 Foxoman. Small business accounts."], glyph = pxSheet,
         tagline = "Small business accounts",
         whatsNew = ["Invoices in PDF", "Bank files read"],
         credits = [RetroFontCredit])
```

**API**

```nim
proc aboutBox*(open: var bool; app: string; version = ""; lines: openArray[string] = [];
               glyph = ""; width = 460; tagline = ""; whatsNew: openArray[string] = [];
               credits: openArray[string] = []; icon: Bitmap = nil; iconPng = "";
               url = "")
```

The About dialog: a banner in the blue of a 1994 Setup screen with the
program's icon (`icon`, or a PNG's bytes in `iconPng`, else `glyph`),
its name, version and `tagline`; then pages (tabs as the docked
panels'): About -- `lines` (what it is, copyright, licence; each wraps)
and what it runs on; What's New -- `whatsNew`, a line each; Credits --
`credits`. Copy Info puts the facts on the clipboard; OK closes it.
`version` is also kept as `reportedVersion` (what a fault's report says).
With touch sizes in Glass or Gloss it is a phone's page: the icon large over the
name and version, then groups of rows -- the version, who made it, the website and the
e-mail (a tap opens them), what it is, What's New, Credits, This Device -- and Copy Info.

## splashBox

The box a program shows while it starts, as the About box looks, with a progress bar of blocks.

| Normal | Dark scheme |
|---|---|
| ![splashBox, normal](../controls/splashbox-normal.png) | ![splashBox, dark scheme](../controls/splashbox-dark-scheme.png) |

```nim
splashBox("Ledger", "2.0", "Small business accounts", glyph = pxSheet,
          progress = 0.4, note = "Reading the accounts...")
```

**API**

```nim
proc splashBox*(app: string; version = ""; tagline = ""; lines: openArray[string] = [];
                art: Bitmap = nil; icon: Bitmap = nil; iconPng = ""; glyph = ""; progress = -1.0;
                note = "Starting..."; width = 460)
```

The box a program shows while it starts, as the About box looks: a
picture (`art`, else the blue of a 1994 Setup screen) with the icon,
the name large and the version over it, a rainbow under it; then
`tagline`, `lines`, a 3.1 progress bar of blocks (`progress` 0 .. 1;
none when less than 0) and `note`. Drawn over everything, in the
middle of the window.

## problemBox, reportProblem

Report a Problem: the fault log (or your text) for the user to add what they were doing, then Copy or Send by Email. `problemBox` every frame also opens it by itself after a run that ended in a fault.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![problemBox, reportProblem, normal](../controls/problembox-normal.png) | ![problemBox, reportProblem, touch screen](../controls/problembox-touch-screen.png) | ![problemBox, reportProblem, dark scheme](../controls/problembox-dark-scheme.png) |

```nim
if button("&Report a Problem..."):
  reportProblem("The total was wrong after the bank file was read.")
problemBox("Ledger", "2.0")
```

**API**

```nim
proc problemBox*(app: string; version = reportedVersion)
```

Call it every frame: the "Report a Problem" box when it is open -- and,
the first time, opened by itself when the last run left faults (the
program stopped, or `guarded` caught one). Copy puts the report on the
clipboard; Send by Email writes it to the developer.

```nim
proc reportProblem*(text = "")
```

Opens the "Report a Problem" box (Help > Report a Problem; draw it with
`problemBox`): `text`, else what the fault log holds (`takeFaults`),
for the user to add what they were doing, then copy or send.

## stoppedScreen, stoppedFrame, stoppedPending, startFresh, showStoppedScreen

What a run that ended in a crash wrote down -- an error nothing caught, a fault of the native code, Java's on Android -- shown when the app starts again, before any of its own code runs (`app` does it; an app with its own frame loop calls `stoppedFrame` first in each frame, and asks `stoppedPending` before bringing back what was open): Copy, Send by Email, Start. `startFresh` is true when the user chose to start without what was open the last time.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![stoppedScreen, stoppedFrame, stoppedPending, startFresh, showStoppedScreen, normal](../controls/stoppedscreen-normal.png) | ![stoppedScreen, stoppedFrame, stoppedPending, startFresh, showStoppedScreen, touch screen](../controls/stoppedscreen-touch-screen.png) | ![stoppedScreen, stoppedFrame, stoppedPending, startFresh, showStoppedScreen, dark scheme](../controls/stoppedscreen-dark-scheme.png) |

```nim
const
  report = "--- the app stopped\nSIGSEGV: memory that is not the program's (signal 11) at address 0x0\n" &
      "  #00 0x7a1c2e4b10 libmain.so+0x14fb10\n  #01 0x7a1c2e3f2c libmain.so+0x14ef2c\n"
showStoppedScreen(report)

discard stoppedScreen()
```

**API**

```nim
proc stoppedScreen*(): bool
```

Called before the app's own code in every frame (`app` does it): when
the last run ended in a crash, its report -- before anything of the app
runs, so a crash at the start shows too -- with Copy, Send by Email and
Start; true while it is shown (the app's frame waits).

```nim
proc stoppedFrame*(): bool
```

For an app with its own frame loop, first in each frame: the caption
bar and the "stopped" screen when it is to be shown -- true: the frame
is done (`endFrame`, then the next one).

```nim
while beginFrame():
  if stoppedFrame(): (endFrame(); continue)
  myFrame()
  endFrame()
```

```nim
proc stoppedPending*(): bool
```

The "stopped" screen is to be shown (the last run ended in a crash and
Start was not pressed yet): an app with its own frame loop asks it
before bringing back what was open, and at the start of each frame
(`stoppedFrame`).

```nim
proc startFresh*(): bool
```

The user chose, on the "stopped" screen, to start without what was
open the last time: an app that brings back its documents, windows or
folders leaves them this once.

```nim
proc showStoppedScreen*(report: string)
```

Opens the "stopped" screen with `report` (an app that keeps its own
crash reports; a test): shown by `stoppedScreen` until Start.

## fileDialog (3.1)

The Windows 3.1 Open and Save As dialog: the file name with its list, the folders, the drives and the file types. True once, with `path` set.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![fileDialog (3.1), normal](../controls/filedialog-normal.png) | ![fileDialog (3.1), touch screen](../controls/filedialog-touch-screen.png) | ![fileDialog (3.1), dark scheme](../controls/filedialog-dark-scheme.png) |

```nim
var openOld = true
var oldPath = getHomeDir() / "Documents"

if fileDialog(openOld, oldPath, fmOpen,
              ["Text files (*.txt)", "All Files (*.*)"]):
  discard
```

**API**

```nim
proc fileDialog*(open: var bool; path: var string; mode = fmOpen;
                 filters: openArray[string] = ["All Files (*.*)"];
                 title = ""): bool
```

The 3.1 Open / Save As dialog while `open`. Returns true once, with
`path` set, when the user confirms a file. (In a web page: the
browser's file chooser, and Save As through `/downloads`. On Android
and iOS after `systemFiles(true)`: the system's own file picker --
`retroui/systemfiles`.)

---

[The guide](../controls.md) · Before: [Menus and bars](menus-and-bars.md) · Next: [App parts](app-parts.md)
