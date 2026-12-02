## The system's text size as the kit's on every system (0.95, docs/android-audit.md): a desktop's
## interface font read and turned into the kit's text scale (GNOME's 11 points, KDE's 10, Xfce's,
## MATE's: `fontSizeOf`, `desktopFontScale`, gsettings' answers in `prefsOfGnome`), the text
## starting at the system's size (`systemText`), the user's own size kept as a step larger or
## smaller than the system's (`storeAppearance`'s "look.textstep") -- 0.94's size taken only when
## it was not the old default --, and Appearance's A putting it back to the system's.

import std/tables
import retroui
import retroui/[native, inspect]
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

proc near(a, b: float): bool = abs(a - b) < 0.001

# ---- a desktop's font, as the kit's text scale --------------------------------------------------

block:
  check fontSizeOf("'Adwaita Sans 11'") == 11 and fontSizeOf("'Cantarell 11'") == 11,
        "GNOME's font-name: its size (11)"
  check fontSizeOf("Sans 10") == 10, "Xfce's: 10"
  check fontSizeOf("Noto Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1") == 10 and
        fontSizeOf("Noto Sans,10.5,-1,5,50,0,0,0,0,0") == 10.5, "KDE's kdeglobals font: 10, 10.5"
  check fontSizeOf("") == 0 and fontSizeOf("'Sans'") == 0 and fontSizeOf("'Sans 900'") == 0,
        "no size, or none that is a font's: 0"
  check near(desktopFontScale(9), 1.0), "Windows' 9 points: the kit's own 12 pixels"
  check near(desktopFontScale(11), 11.0 * 96 / 72 / 12), "GNOME's 11 points: 122 %"
  check near(desktopFontScale(10), 10.0 * 96 / 72 / 12), "KDE's 10: 111 %"
  check near(desktopFontScale(0), 1.0), "no size: as it is"
  let p = prefsOfGnome("true\n1.25\nfalse\n'Adwaita Sans 11'\n")
  check near(p.textScale, 1.25 * 11.0 * 96 / 72 / 12) and not p.reduceMotion and not p.highContrast,
        "gsettings: the font's size times the text's scaling"
  let q = prefsOfGnome("false\n1.0\ntrue\n\n")
  check near(q.textScale, 1.0) and q.reduceMotion and q.highContrast,
        "a missing font line: the scaling alone"

# ---- the system's size, and the user's step from it ------------------------------------------------

fakeDriver()
startApp("systemtext", W, H)
accessKeep = true

block:
  check systemText == 100, "a system with no text size (this test's): 100"
  var s: Settings
  systemText = 110
  setTextScale(110)
  storeAppearance(s)
  check not s.hasKey("look.textstep") and not s.hasKey("look.text"),
        "the system's size: nothing kept, it is the system's to change"
  setTextScale(120)
  storeAppearance(s)
  check s.getOrDefault("look.textstep", "") == "10" and not s.hasKey("look.text"),
        "the user's: kept as 10 larger than the system's"
  systemText = 130
  restoreAppearance(s)
  check textScale() == 140, "the system's grown to 130: the user's 10 more with it (" &
        $textScale() & ")"
  setTextScale(115)
  storeAppearance(s)
  check s.getOrDefault("look.textstep", "") == "-15", "smaller than the system's: kept as a step down"
  var old: Settings
  old["look.text"] = "100"
  systemText = 107
  setTextScale(107)
  restoreAppearance(old)
  check textScale() == 107, "0.94's 100 (written for everyone): the system's size stays"
  old["look.text"] = "140"
  restoreAppearance(old)
  check textScale() == 140, "0.94's 140 (the user's own): taken"

block:
  # (Appearance: the size marked the system's, A back to it)
  systemText = 107
  setTextScale(127)
  view = proc () = discard appearanceSettings()
  run(3)
  let a = findNode(accessLast, "A", {arButton})
  check a >= 0, "Appearance: the text's A"
  click(nodeRect(accessLast[a]))
  run(3)
  check textScale() == 107, "A: the system's size again (" & $textScale() & ")"
  let plus = findNode(accessLast, "A+", {arButton})
  click(nodeRect(accessLast[plus]))
  run(3)
  check textScale() == 117, "A+: 10 larger than it"
  systemText = 100
  setTextScale(100)
  view = proc () = discard
  run(2)

echo "systemtext: ", passed, " ok"
