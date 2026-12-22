## An app at rest runs no frames (0.97): every example of the guide (tools/shots.nim) drawn,
## then left alone half a minute -- what still asks for frames is only what moves by design (a
## spinner, a placeholder shimmering, a marquee, a demonstration of movement), a progress box
## open, or pictures still being made on the workers. Anything else -- a caret blinking forever,
## a control asking for frames it does not need -- fails it, named with what asked.

import std/[os, osproc, strutils]

let root = currentSourcePath().parentDir.parentDir
let exe = getTempDir() / "retro-shots-idle"
let list = getTempDir() / "retro-idle.txt"
let (o, code) = execCmdEx("nim c --hints:off --warnings:off -d:release --path:" & quoteShell(root / "src") &
                          " -o:" & quoteShell(exe) & " " & quoteShell(root / "tools" / "shots.nim"))
doAssert code == 0, o
putEnv("SHOTS_IDLE", list)
let (o2, code2) = execCmdEx(quoteShell(exe), workingDir = root)
doAssert code2 == 0, o2
const moving = ["status", "emptystate", "largetitle", "motion", "graphview", "marquee", "videoview",
                "progressbox", "phoneshapes",     # (phoneshapes: its example gives a box the focus every frame)
                "memo", "picture",                # (a spinner beside the kept part; a shimmer shown)
                "herobanner",                     # (on to its next title by itself, every `everyMs`)
                "messagebubble", "floatcard",     # (0.99.42: a `typingBubble`'s dots rise while it shows)
                "workingdots"]                    # (0.99.45: its dots brighten in turn while it shows)
var bad: seq[string]
for l in readFile(list).splitLines:
  if l.len == 0: continue
  let name = l.split('\t')[0]
  if name in moving or "background.nim" in l: continue
  bad.add l
doAssert bad.len == 0, "asking for frames at rest:\n" & bad.join("\n")
echo "idle: ", o2.strip.splitLines[^1], "; none but what moves by design"
removeFile(exe)
removeFile(list)
