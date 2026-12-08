## The app's small window over the others and back (0.99.11 `pictureInPicture` on a desktop;
## 0.99.12: back exactly where it was, as big -- its frame, not a title bar lower). Needs an X
## server ($DISPLAY, e.g. `xvfb-run`); skipped without one. A window manager or none: both hold.

import std/os
import retroui, retroui/device {.all.}
import retroui/floating {.all.}

if not defined(linux) or getEnv("DISPLAY").len == 0:
  echo "test_pipback: skipped (no X11 DISPLAY)"
  quit 0
putEnv("RETRO_TEST", "1")             # (the window where it is asked to be, not where it was left)

var frames = 0
var before, inPip, after: tuple[x, y, w, h: int]
var went = false
var changes = 0
app "Pip back", 640, 400:
  inc frames
  wakeIn(60)
  if pipChanged(): inc changes
  if frames == 10:
    before = desktopFrame()
    went = pictureInPicture(16, 9)
    if not went:
      echo "test_pipback: skipped (no small window here: ", floatingPlace(), ")"
      quitApp()
  if frames == 20:
    inPip = desktopFrame()
    leavePip()
  if frames == 32:
    after = desktopFrame()
    quitApp()
  label "Pip back"

if not went: quit 0
doAssert before.w > 0 and before.h > 0, "the window's frame read: " & $before
doAssert inPip.w < before.w and inPip != before, "in the small window: smaller (" & $inPip & ")"
doAssert after == before, "back exactly as it was: " & $before & " then " & $after
doAssert changes >= 2, "pipChanged: into it and out of it (" & $changes & ")"
echo "test_pipback: ok (", before, ")"
