## What the audit against Apple's guidelines changed (0.95, docs/apple-audit.md): iOS's text size
## as the kit's text scale (`contentSizeScale`), small words never under the least that reads
## (`smallText`), secondary words at 4.5 to 1 on the window and the fields in every scheme -- 7
## with `moreContrast` -- (`secondaryText`), green words that read (`goodInk`), Glass Light's
## link, More contrast firming the newer looks' edges, a list's row 20 pixels high on a desktop,
## a Mac's menu items placed by their words (`macRoleOf`), and the Mac's keys in a text box
## (`macTextKeys`): Command with the arrows the line's and the text's ends, Option a word,
## Control+A and Control+E, Command+Backspace the line before the caret.

import retroui
import retroui/[native, macmenu]
import retroui/uirelays/input
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("apple", W, H)

proc near(a, b: float): bool = abs(a - b) < 0.001

# ---- the text's size --------------------------------------------------------------------------------

block:
  check near(contentSizeScale("UICTContentSizeCategoryL"), 17.0 / 15.0),
        "iOS's standard text size: the kit's text at 17, as its own apps' body"
  check near(contentSizeScale("UICTContentSizeCategoryXS"), 14.0 / 15.0), "...its smallest, 14"
  check near(contentSizeScale("UICTContentSizeCategoryAccessibilityXXXL"), 53.0 / 15.0),
        "...its largest, 53"
  check near(contentSizeScale("something else"), 1.0), "a name it doesn't know: as it is"
  setControlSizes(csDesktop)
  view = proc () = discard
  run(2)
  check near(smallText(0.72), 10.0 / 12.0) and near(smallText(0.9), 0.9),
        "a desktop's small words: never under 10 points"
  check ui.m.itemH >= 20, "a list's row on a desktop: 20 pixels at the least (" & $ui.m.itemH & ")"
  setControlSizes(csTouch)
  run(2)
  check near(smallText(0.72), 11.0 / 15.0), "...with a finger, never under 11"
  setControlSizes(csDesktop)
  run(2)

# ---- contrast ---------------------------------------------------------------------------------------

block:
  var worst = 99.0
  var worstName = ""
  var greenWorst = 99.0
  for t in builtinThemes:
    ui.theme = t.theme
    let s = secondaryText()
    let c = min(contrastOf(s, ui.theme.window), contrastOf(s, ui.theme.field))
    if c < worst: (worst, worstName) = (c, t.name)
    greenWorst = min(greenWorst, contrastOf(goodInk(), ui.theme.field))
  check worst >= 4.5, "secondary words: 4.5 to 1 on the window and the fields of every scheme (" &
        $worst & ", " & worstName & ")"
  check greenWorst >= 4.5, "green words read on every scheme's fields (" & $greenWorst & ")"
  moreContrast = true
  worst = 99.0
  for t in builtinThemes:
    ui.theme = t.theme
    let s = secondaryText()
    worst = min(worst, min(contrastOf(s, ui.theme.window), contrastOf(s, ui.theme.field)))
  check worst >= 7.0, "...7 to 1 with More contrast (" & $worst & ")"
  moreContrast = false
  check contrastOf(GlassLight.link, GlassLight.window) >= 4.5, "Glass Light's link on its window"
  ui.theme = Classic

block:
  # (More contrast: a field's edge in Glass darker)
  uiLook = lookGlass
  ui.theme = GlassLight
  var s = "x"
  var fr: Rect
  view = proc () =
    edit(s)
    fr = ui.lastRect
  run(3)
  let y = fr.y + fr.h div 2
  let soft = px(fr.x, y)
  moreContrast = true
  run(3)
  let firm = px(fr.x, y)
  moreContrast = false
  proc luma(c: uint32): int = (int((c shr 16) and 255) * 77 + int((c shr 8) and 255) * 151 + int(c and 255) * 28) shr 8
  check luma(firm) < luma(soft), "More contrast: a text box's edge darker (" & $luma(soft) & " to " &
        $luma(firm) & ")"
  uiLook = lookClassic
  ui.theme = Classic
  view = proc () = discard
  run(2)

# ---- a Mac's menu --------------------------------------------------------------------------------------

block:
  check macRoleOf("&About Retro Report") == mrAbout and macRoleOf("About") == mrAbout,
        "About...: first in the app's menu"
  check macRoleOf("&Options...") == mrSettings and macRoleOf("Settings…") == mrSettings and
        macRoleOf("&Preferences") == mrSettings, "Options, Settings, Preferences: Settings…, Command-comma"
  check macRoleOf("E&xit") == mrQuit and macRoleOf("Quit") == mrQuit and macRoleOf("Quit Retro Report") == mrQuit,
        "Exit, Quit: left out, the app's menu has Quit"
  check macRoleOf("&Save") == mrNone and macRoleOf("Exit Full Screen") == mrNone and
        macRoleOf("About this file") == mrAbout, "the rest where the app put it"

# ---- the Mac's keys in a text box -----------------------------------------------------------------------

block:
  macTextKeys = true
  var s = ""
  var fr: Rect
  view = proc () =
    edit(s)
    fr = ui.lastRect
  run(2)
  click(fr)
  typeText("hello world")
  run(2)
  key(KeyLeft, {CtrlPressed})          # (Command: reported as Ctrl)
  typeText("<")
  run(2)
  check s == "<hello world", "Command+Left: the line's start (" & s & ")"
  key(KeyRight, {AltPressed})          # (Option: a word on)
  typeText("|")
  run(2)
  check s == "<hello| world", "Option+Right: past a word (" & s & ")"
  key(KeyRight, {CtrlPressed})
  typeText(">")
  run(2)
  check s == "<hello| world>", "Command+Right: the line's end (" & s & ")"
  key(KeyA, {GuiPressed})              # (Control: reported as the Gui key)
  typeText("[")
  run(2)
  check s == "[<hello| world>", "Control+A: the line's start (" & s & ")"
  key(KeyE, {GuiPressed})
  key(KeyBackspace, {AltPressed})
  run(2)
  check s == "[<hello| ", "Option+Backspace: the word before the caret (" & s & ")"
  key(KeyBackspace, {CtrlPressed})
  run(2)
  check s == "", "Command+Backspace: the line before the caret (" & s & ")"
  macTextKeys = false
  typeText("one two")
  run(2)
  key(KeyLeft, {CtrlPressed})
  typeText("^")
  run(2)
  check s == "one ^two", "elsewhere Ctrl+Left is a word, as before (" & s & ")"
  view = proc () = discard
  run(2)

echo "apple: ", passed, " ok"
