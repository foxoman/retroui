## The Retro Player: runs a retro app built for it -- `retrokit web --player app.nim` makes
## build/player/app.wasm -- on a computer or a phone, sandboxed (`retroui/player`). Open one
## from its page, or give it on the command line:
##
##   retrokit play build/player/app.wasm
##
## Beside the program, a folder `app` is its own files (/app); what it writes is kept in the
## Player's data folder, a folder for each program.

import std/[os, strutils]
import retroui, retroui/player

var guest: Guest
var opening = false
var chosen = ""
var problem = ""
var lastRun = ""          # (what the last program wrote, its error's message)

proc play(path: string) =
  problem = ""
  try:
    let wasm = readFile(path)
    let dir = path.parentDir
    let home = getDataDir() / "retro-player" / path.splitFile.name
    guest = loadGuest(wasm, appDir = (if dirExists(dir / "app"): dir / "app" else: dir), home = home)
    setBareWindow(true)
    guest.start()
  except IOError, OSError, ValueError:
    problem = getCurrentExceptionMsg()
    guest = nil

let given = commandLineParams()
if given.len > 0 and given[0].endsWith(".wasm"): play(given[0])

app "Retro Player", 900, 640, id = "retroplayer":
  if guest != nil and not guest.ended:
    guest.run()
  else:
    if guest != nil:
      # (the program ended: back to the Player's page, what it said kept)
      lastRun = guest.output.strip
      guest.stop()
      guest = nil
      setBareWindow(false)
    heading("Retro Player", 1)
    paragraph("Runs a Retro Nim UI app built for it -- `retrokit web --player app.nim` makes " &
              "build/player/app.wasm -- in a sandbox: it reaches its own folder and a home of its " &
              "own, nothing else on this device.")
    if button("Open a Program...", isDefault = true): opening = true
    if fileDialog(opening, chosen, fmOpen, ["Programs (*.wasm)", "All Files (*.*)"]): play(chosen)
    if problem.len > 0: label(problem, color = color(176, 0, 32))
    if lastRun.len > 0:
      label("What the last program said:")
      paragraph(lastRun)
