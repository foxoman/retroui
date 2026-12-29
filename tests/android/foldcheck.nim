## A phone that folds, in the emulator (0.99.56): what the kit is told of the fold as the phone is opened, held half open and
## shut -- written into files/fold.txt each time it changes, tests/android/foldcheck.sh folds the phone and reads it --, with a
## split, a list and a dialog on the page for its screenshots.
##
##   build/retroapk tests/android/foldcheck.nim --debuggable --id:org.retro.foldcheck --name:Foldcheck --nim:--path:src
##   sh tests/android/foldcheck.sh build/foldcheck.apk live/fold
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/os
import retroui, retroui/device

var
  said = ""
  pos = 300
  pick = 0
  asked = false
  at = 0

app "Foldcheck", 800, 600:
  let f = foldState()
  let now = $f.posture & "\t" & $f.hinge.x & "\t" & $f.hinge.y & "\t" & $f.hinge.w & "\t" & $f.hinge.h & "\t" &
            $f.separating & "\t" & $int(hingeAngle()) & "\t" & $isFoldable() & "\t" & $ui.w & "\t" & $ui.h & "\t" &
            $outerScreen() & "\t" & $cameraHoles().len
  if now != said:
    said = now
    inc at
    try: writeFile(dataDir("foldcheck") / "fold.txt", $at & "\t" & now & "\n") except IOError: discard
    echo "foldcheck: ", now
  label "Held " & $f.posture & ", the fold at " & $f.hinge
  split(pos, -1):
    if button("&Ask"): asked = true
    discard combo(["Sohar", "Muscat", "Nizwa", "Sur", "Salalah"], pick)
  do:
    label "The other page"
  dialog(asked, "On one side", 260): label "Not across the fold."
