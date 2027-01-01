## What a screen reader is told of controls that change (0.99.61, from Naqra): a button whose value goes from On to Off,
## a slider that moves by itself, a text box typed in from outside. tests/android/accesscheck.sh reads what Android
## hands to a reader (tests/android/reader): a value heard as a value, a letter as a letter, and nothing but the text
## box as text. A control that is greyed pressed, then others: they answer, and a tick is said.
##
##   retroapk tests/android/accesscheck.nim --name:Accesscheck --id:org.retro.accesscheck --debuggable
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import retroui

var
  words = ""
  level = 10
  began = 0
  pressed = 0
  ticked = false

app "Accesscheck", 400, 460:
  if ui.frameNo < 3: ui.focus = 0
  edit words
  if ui.focus == 0: ui.focus = ui.lastId
  if began == 0: began = ui.now
  let on = (ui.now - began) div 4000 mod 2 == 0
  # (a control of an app's own, as a keyboard's key: its name, and what it holds)
  let r = place(200, 40)
  let hit = interact(idOf("sound"), r)          # (and no `id` below: `idOf` again would be another, and no press reach it)
  fill(r, (if on: color(40, 160, 70) else: color(120, 120, 120)))
  accessNode(arButton, "Sound", (if on: "On" else: "Off"), r = r)
  if hit.clicked:
    inc pressed
    ui.focus = 0                # (the last one pressed: what is typed next goes to the text box again)
  # (0.99.62: a greyed button pressed by a reader, and then the others -- none of them answered any more)
  if button("Greyed", enabled = false): inc pressed, 100
  if button("Other"): inc pressed
  checkbox "Ticked", ticked
  label "Pressed " & $pressed
  level = 10 + (ui.now - began) div 4000 * 10 mod 90
  slider level, 0, 100
  wakeIn(500)
