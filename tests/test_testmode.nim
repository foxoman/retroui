## A test's run (0.99.4, `setTestMode`, `RETRO_TEST=1`): the window exactly as $RETRO_SIZE asks,
## in the screen's pixels -- not grown by $RETRO_SCALE --, the controls exactly at $RETRO_SCALE,
## and nothing the user kept brought back: a kept size, colors and look left where they are.

import std/os
import retroui
import retroui/uirelays/screen
import harness

putEnv("RETRO_SIZE", "800x600")
putEnv("RETRO_SCALE", "200")
var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
var asked: tuple[w, h: int]
windowRelays.createWindow = proc (l: var ScreenLayout; icon: pointer; iconLen: int) =
  asked = (l.width, l.height)
  l.width = 800; l.height = 600; l.scaleX = 1; l.scaleY = 1; l.uiScale = 100
windowRelays.getWindowLayout = proc (): ScreenLayout =
  ScreenLayout(width: 800, height: 600, scaleX: 1, scaleY: 1, uiScale: 100)
setTestMode()
check testMode(), "a test's run"
startApp("testmode", 400, 300)
check asked == (800, 600), "the window as $RETRO_SIZE asks, not grown by the scale: " & $asked
check uiScale() == 200 and dp(10) == 20, "the controls at $RETRO_SCALE exactly: " & $uiScale()
let themeBefore = ui.theme
var kept = Settings()
kept["look.size"] = "150"
kept["look.colors"] = "3"
kept["look.look"] = "gloss"
restoreAppearance(kept)
check uiScale() == 200 and ui.theme == themeBefore and uiLook != lookGloss,
      "nothing kept brought back: size " & $uiScale() & ", look " & $uiLook
setTestMode(false)
delEnv("RETRO_SCALE")
restoreAppearance(kept)
check uiScale() == 150, "out of a test's run, the kept size comes back: " & $uiScale()
echo "test_testmode: ", passed, " checks passed"
