## A keyboard app in an emulator (0.99.58, from Naqra): the kit's keyboard (`retroui/ime`) over a page with a field, typed on
## by a finger. tests/android/keyscheck.sh installs it, turns it on, finds each key by its color on the screen's own
## picture -- a keyboard that types and is not seen fails, as Android 7's did -- and presses it.
##
##   retroapk tests/android/keyscheck.nim --name:Keyscheck --id:org.retro.keyscheck --ime:en_US,ar --debuggable
##
## Two runs of one program: the page keeps what its field holds in page.txt, the keyboard what it knows of the field --
## read back from the app -- in keys.txt, in the folder both can read before the phone is unlocked too.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, strutils]
import retroui, retroui/ime

let folder = imeFilesDir()
var
  field = ""
  said = ""                      # (what was written last)
  pressed = 0

proc note(name, text: string) =
  ## (written when it changed: the script reads it)
  if text == said: return
  said = text
  try:
    writeFile(folder / (name & ".new"), text & "\n")
    moveFile(folder / (name & ".new"), folder / name)
  except OSError, IOError: discard

# (each key its color, no other thing on the screen has: the script looks for it)
const keys = [("a", color(230, 40, 60)), ("b", color(40, 160, 70)), ("Delete", color(240, 150, 20)),
              ("Enter", color(60, 80, 220))]

proc press(k: string) =
  inc pressed
  case k
  of "Delete": imeBackspace()
  of "Enter": imeEnter()
  else: imeCommit(k)

app "Keyscheck", 400, 300:
  if isIme():
    let area = place(0, remainingH(), fill = true)
    let w = area.w div keys.len
    for i, (name, c) in keys:
      let r = rect(area.x + i * w + dp(4), area.y + dp(4), w - dp(8), area.h - dp(8))
      let hit = interact(idOf(name), r)
      fill(r, c)
      accessNode(arButton, name, id = idOf(name), r = r)
      if hit.clicked: press(name)
    let f = imeField()
    note("keys.txt", "before=" & imeBefore(40).multiReplace(("\n", "/")) & " kind=" & $f.kind & " secret=" & $f.secret &
         " unlocked=" & $imeUnlocked() & " pressed=" & $pressed & " size=" & $area.w & "x" & $area.h)
  else:
    label "Written with its own keyboard:"
    let first = ui.frameNo < 3
    if first: ui.focus = 0
    edit field
    if first or ui.focus == 0: ui.focus = ui.lastId
    note("page.txt", "field=" & field & " state=" & $imeState())
  wakeIn(200)
