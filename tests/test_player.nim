## The Retro Player (0.96): a retro app built for it (`retroweb --player`: the page's build, no
## SIMD, no threads) run in the kit's wasm3, its window the Player's -- its picture drawn, the
## clicks and keys handed to it, its files kept in its home, the kit's fonts read from the
## Player's own, an import the Player has no answer for answered 0. Needs clang with the
## WebAssembly target and wasm-ld (as the web build does); without them it says so and passes.

import std/[os, strutils]
import retroui, retroui/player
import harness
import ../src/retroweb

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let tmp = getTempDir() / "retro-player-test"
removeDir(tmp)
createDir(tmp)

if findExe("clang").len == 0 or (findExe("wasm-ld").len == 0 and findExe("wasm-ld-18").len == 0):
  echo "player: skipped (no clang and wasm-ld)"
  quit 0

writeFile(tmp / "guest.nim", """
import std/os
import retroui
var clicks = 0
var name = ""
app "Guest", 300, 160:
  setBareWindow(true)
  if button("Press me", w = 280): inc clicks
  edit name, w = 280
  label "Clicks: " & $clicks
  if clicks >= 2 and name == "Zed":
    writeFile(getHomeDir() / "done.txt", $clicks & " " & name)
    writeFile("../../../../../../../player-escape.txt", "out")
    quitApp()
""")
var app = tmp / "guest.nim"
var o = parseWebOptions(["--player", "--out:" & tmp / "out", "--lto:none",
                         "--path:" & currentSourcePath().parentDir.parentDir / "src"], app)
check buildWeb(app, o) == 0 and fileExists(tmp / "out" / "app.wasm"),
      "a program built for the Player (retroweb --player)"
let wasm = readFile(tmp / "out" / "app.wasm")
check "\0asm" == wasm[0 ..< 4], "...WebAssembly"

fakeDriver()
startApp("player", W, H)
let g = loadGuest(wasm, appDir = tmp / "out", home = tmp / "home")
g.start()
check not g.ended, "started: its window opened (" & g.output.strip & ")"
view = proc () = g.run()
run(4)
check g.frame != nil and g.frame.w == W and g.frame.h == H, "its picture, as big as the window"
var dark = 0
for p in g.frame.px:
  if (p and 0xffffff'u32) < 0x404040'u32: inc dark
check dark > 100, "...its button and words drawn, in the kit's fonts read from the Player's (" & $dark & ")"
var shown = 0
for y in 0 ..< 40:
  for x in 0 ..< 200:
    if px(x, y) < 0x404040'u32: inc shown
check shown > 20, "...drawn in the Player's window"

# (its button: the first thing at its top)
for _ in 0 .. 1:
  down(60, 16)
  run(2)
  up(60, 16)
  run(3)
down(60, 50)
up(60, 50)
run(3)
typeText("Zed")
run(6)
check g.ended, "the clicks and the typing reached it: it ended as it was told (" & g.output.strip & ")"
check readFile(tmp / "home" / "home" / "player" / "done.txt") == "2 Zed",
      "what it wrote is in its own home, in the Player's folder for it"
g.stop()
check not fileExists(getHomeDir() / "done.txt"), "...not in this computer's home: a sandbox"
check fileExists(tmp / "home" / "player-escape.txt") and not fileExists("/player-escape.txt") and
      not fileExists(tmp / "player-escape.txt"),
      "...a path climbing out with \"..\" stops at its root (its home's top)"

echo "player: ", passed, " ok"
