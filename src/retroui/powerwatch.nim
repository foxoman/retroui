## Frames by the device's power: while it saves power -- Android's battery saver, iOS's and
## macOS's Low Power Mode, Windows' battery saver, Linux's low-power platform profile -- what
## moves by itself (an animation, a fling, a spinner) runs at 30 frames a second, input as quick
## as ever, as the systems' own apps do (`wakeFloorMs`). Looked at every ten seconds. Every app of
## the kit follows it; `followPowerSaving = false` keeps every frame it asks for (a game that
## needs them, a test).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import core, hardware

var followPowerSaving* = true
  ## Frames at 30 a second while the device saves power (0.98); false: as many as asked.

var savingNow*: bool
  ## (what was found the last time it was looked at)
var lookedAt = 0
var looked = false
var pretend = -1

proc pretendPowerSaving*(on: bool) =
  ## The device taken to save power, or not, from the next frame (the tests; a menu's "Try it as on
  ## battery saver").
  pretend = ord(on)
  looked = false

proc powerTick() {.nimcall.} =
  let now = ui.now                         # (the kit's clock: a test's own too)
  if looked and now - lookedAt < 10_000 and now >= lookedAt: return
  looked = true
  lookedAt = now
  savingNow = followPowerSaving and (if pretend >= 0: pretend == 1 else: powerSavingNow())
  wakeFloorMs = if savingNow: 33 else: 0

beginFrameHooks.add powerTick
