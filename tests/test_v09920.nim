## 0.99.20: the deprecated names gone; Windows builds with a manifest (issue #11); a scrolled
## view says why it was drawn again instead of moved (A2 in the emulator); every exported routine
## with its doc comment; every call the skill shows the kit's.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, osproc, strutils]
import retroui
import retroui/[feed, gpuframes, webnative]
from retroui/gfx import scrollMoves, scrollMovesAlways, scrollMoveWhy
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let root = currentSourcePath().parentDir.parentDir

# ---- the deprecated names gone (deprecated from 0.87 to 0.99.16) ----------------------------------

check not compiles(lookMatte) and not compiles(MatteDark) and not compiles(ufSuhar) and
      not compiles(ufFixedsys) and not compiles(fSuharBold) and not compiles(drawWithVulkanGl()) and
      not compiles(usesPixelFont()) and not compiles(suharFace(fSans)),
      "the deprecated names are gone"
check compiles(lookGlass) and compiles(ufSans) and compiles(drawWithVulkan()),
      "...the names that took their places are there"

# ---- issue #11: a Windows build's manifest -------------------------------------------------------

let winicon = readFile(root / "tools" / "winicon.nim")
check "\"1 24 \\\"\"" in winicon and "requestedExecutionLevel level=\"asInvoker\"" in winicon and
      "PerMonitorV2" in winicon and "assemblyIdentity" notin winicon.split("writeFile(base & \".manifest\"")[1].split("\"\"\")")[0],
      "a Windows build's resources carry a manifest: run as the user, per-monitor DPI, no identity to get wrong"

# ---- a scrolled view says why it was not moved -------------------------------------------------

fakeDriver()
startApp("Why", W, H)
scrollMovesAlways = true
var news: Feed
var changing = false
var tick = 0
view = proc () =
  for i in feed(400, news):
    paragraph("The sea was calm this morning " & $(i mod 7) & (if changing: " " & $tick else: ""))
run(4)
scrollBy(news, 8)
run(1)
let first = scrollMoveWhy                   # (the first scroll: nothing kept of it yet to move)
let before = scrollMoves
scrollBy(news, 8)
run(1)
check first == "the view not seen in the frame before" and scrollMoves > before and scrollMoveWhy == "",
      "a view that only scrolled: moved, no reason said; its first scroll drawn, why said (" & first & ")"
changing = true
inc tick
scrollBy(news, 8)
run(1)
check scrollMoveWhy == "its drawing changed, or the move was refused",
      "...one whose drawing changed as it scrolled: drawn again, and why said (" & scrollMoveWhy & ")"

# ---- keptText: a text made once for its key at its place ---------------------------------------

var made = 0
proc mk(s: string): string =
  inc made
  s
proc lenOf(s: string): int = s.len
var sum = 0
for frame in 0 ..< 5:
  for c in [1, 2, 3]:
    sum += lenOf(keptText(c, mk("col" & $c)))
    sum += lenOf(keptText(c, mk("Color " & $c)))   # (another place: its own texts)
check made == 6 and sum == 5 * (3 * 4 + 3 * 7),
      "keptText: made once a key and a place (" & $made & " made in 5 frames of 6), the same after"
proc textAt(s: string): pointer = (if s.len > 0: unsafeAddr s[0] else: nil)
var at: seq[pointer]
for frame in 0 ..< 3:
  at.add textAt(keptText(1, keptText(2, "in") & "out"))
check at[0] != nil and at[1] == at[0] and at[2] == at[0],
      "keptText: the kept text given as it is, not a copy (one made in another's too)"
var nested = ""
for frame in 0 ..< 2: nested = keptText(3, keptText(4, "in") & "out")
check nested == "inout", "keptText: one made in another's: both kept (" & nested & ")"

# ---- a page in the frame by its snapshots: what the user did, as the page's own events ---------

let
  down = webInputScript(WebInput(kind: wiDown, x: 40, y: 60, button: 1))
  up = webInputScript(WebInput(kind: wiUp, x: 40, y: 60, button: 1))
  right = webInputScript(WebInput(kind: wiUp, x: 40, y: 60, button: 3))
  wheel = webInputScript(WebInput(kind: wiWheel, dy: 2))
  typed = webInputScript(WebInput(kind: wiText, text: "a\"b"))
  enter = webInputScript(WebInput(kind: wiKey, key: KeyEnter))
check "elementFromPoint(x,y)" in down and "\"mousedown\"" in down and "\"click\"" in up and
      "\"contextmenu\"" in right and "button:2" in right and wheel == "window.scrollBy(0,96)" and
      typed == "document.execCommand('insertText',false,\"a\\\"b\")" and
      webInputScript(WebInput(kind: wiMove)) == "" and not webFramesBySnapshot,
      "webInputScript: a press, the right button, the wheel and typing as the page's events; off by default"
if findExe("node").len > 0:
  # (each a script the page runs: node reads them all, so a quote out of place is found here)
  let js = getTempDir() / "retro_v09920_input.js"
  writeFile(js, [down, up, right, wheel, typed, enter].join(";\n"))
  let (o, code) = execCmdEx("node --check " & quoteShell(js))
  removeFile(js)
  check code == 0, "webInputScript: scripts node reads (" & o.strip & ")"

# ---- the version the kit says is the release's ----------------------------------------------

let nimbleVersion = block:
  var v = ""
  for line in readFile(root / "retroui.nimble").splitLines:
    if line.startsWith("version"): v = line.split('"')[1]
  v
let changelogTop = block:
  var v = ""
  for line in readFile(root / "CHANGELOG.md").splitLines:
    if line.startsWith("## "):
      v = line[3 .. ^1].strip
      break
  v
check RetroVersion == nimbleVersion and RetroVersion == changelogTop,
      "the version said: RetroVersion " & RetroVersion & ", the nimble file " & nimbleVersion &
      ", the changelog's newest " & changelogTop & " -- the same (0.99.19 said 0.99.18)"

# ---- the docs: every exported routine says what it does; every call the skill shows is the kit's --

for tool in ["exportdocs.py", "skillnames.py"]:
  let (o, code) = execCmdEx("python3 " & quoteShell(root / "tools" / tool), workingDir = root)
  check code == 0, "tools/" & tool & ": " & o.strip.splitLines()[^1]

echo "test_v09920: ", passed, " checks passed"
