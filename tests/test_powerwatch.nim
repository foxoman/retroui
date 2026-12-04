## Frames by the device's power (retroui/powerwatch, 0.98): while it saves power, what moves by
## itself asks a frame no sooner than 33 ms on (30 a second); input is not held; back to as many
## as asked when it stops saving, or when the app keeps them (`followPowerSaving = false`).

import retroui
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Power", W, H)
var gap = 0
view = proc () =
  ui.wakeAt = 0                            # (only this frame's own ask, measured)
  wakeIn(16)                               # (an animation's next frame)
  gap = ui.wakeAt - ui.now
proc asked(): int = gap

run(2)
check asked() <= 16, "not saving power: the frame asked 16 ms on"
pretendPowerSaving(true)
run(2)
check savingNow and asked() == 33, "saving power: 33 ms on, 30 frames a second (" & $asked() & ")"
followPowerSaving = false
pretendPowerSaving(true)
run(2)
check not savingNow and asked() <= 16, "an app that keeps its frames: 16 ms again"
followPowerSaving = true
pretendPowerSaving(false)
run(2)
check asked() <= 16, "no longer saving: as asked"
echo "powerwatch: ", passed, " checks passed"
