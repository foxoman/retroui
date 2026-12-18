## A language server in the code editor (0.99.35): tests/lsp/fakelsp.nim started beside it, as
## nimlangserver would be -- what it finds wrong under a wavy line and its message where the mouse
## rests, Ctrl+Space's list chosen from with the keys, a "." asking too, a word explained.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net

import std/[os, osproc, strutils]
import retroui
import retroui/codeedit
import retroui/uirelays/[input, access]
import harness

let root = currentSourcePath().parentDir.parentDir
let exe = getTempDir() / "retro-fakelsp" & ExeExt
let (o, code) = execCmdEx("nim c --hints:off --warnings:off -o:" & quoteShell(exe) & " " &
                          quoteShell(root / "tests" / "lsp" / "fakelsp.nim"))
doAssert code == 0, o

fakeDriver()
startApp("Code", W, H)
accessKeep = true

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

let missing = startLanguageServer("no-such-language-server-here")
check not missing.running and missing.error.len > 0, "a server that is not there: not running, said why"

let ls = startLanguageServer(exe, file = getTempDir() / "retro-lsp-test.nim")
check ls.running, "the server started"
var src = "proc main() =\n  bad\n  e\n"
view = proc () =
  codeEdit(src, lines = 10, server = ls)

proc waitFor(cond: proc (): bool; what: string) =
  for i in 0 ..< 300:
    if cond(): return
    os.sleep(10)
    run()
  doAssert false, "waited for " & what

waitFor(proc (): bool = ls.ready, "its hello")
check ls.ready, "it said hello back (initialize answered, its own question answered too)"
waitFor(proc (): bool = ls.diags.len > 0, "its diagnostics")
check ls.diags.len == 1 and ls.diags[0].line == 1 and ls.diags[0].col == 2 and ls.diags[0].endCol == 5,
      "the text sent: what is wrong found -- line 2, letters 3 to 5 (" & $ls.diags & ")"

# (the squiggle: red pixels under "bad")
let k = findNode(accessLast, "", {arTextArea})
let r = nodeRect(accessLast[k])
var red = 0
for y in r.y ..< r.y + r.h:
  for x in r.x ..< r.x + r.w:
    let p = px(x, y)
    if p == 0xDC2828'u32: inc red
check red > 4, "a wavy red line under it (" & $red & " pixels)"

# (Ctrl+Space at the end of "  e": the offers starting with "e")
click(r, dx = r.w - 20, dy = 4)
key(KeyDown)
key(KeyDown)
key(KeyEnd)
run(2)
key(KeySpace, {CtrlPressed})
waitFor(proc (): bool = ls.itemsFor >= 0, "its completion")
run(2)
key(KeyDown)
key(KeyEnter)
run(2)
check src == "proc main() =\n  bad\n  else\n", "Ctrl+Space, Down, Enter: the second offer that starts with e typed (" &
      src.escape & ")"

# (a "." typed: asked again; Esc closes)
typeText(".")
run()
waitFor(proc (): bool = ls.itemsFor == src.len - 1, "the offers after a dot")
key(KeyEsc)
run(2)
check src.endsWith("else.\n"), "Esc: the list closed, nothing typed (" & src.escape & ")"

# (the text changed: sent again after a pause, the diagnostics anew)
src = "proc main() =\n  echo 1\n"
run(2)
waitFor(proc (): bool = ls.diags.len == 0, "the diagnostics of the new text")
check ls.diags.len == 0, "the text changed and sent: nothing wrong now"
check ls.version >= 2, "sent as a change (" & $ls.version & ")"

# (the mouse resting on echo: what it is)
let line2 = r.y + 2 + FontH + FontH div 2
move(r.x + 40 + 2 * textWidth("M", TextStyle(mono: true)), line2)
for i in 0 ..< 60:
  atomicInc ticks, 16
  run()
  os.sleep(5)
  if ls.hover.len > 0: break
check ls.hover.contains("echo"), "the mouse resting on echo: explained (" & ls.hover.escape & ")"

stopLanguageServer(ls)
os.sleep(100)
check not ls.running, "stopped"
echo "lspclient: ", passed, " checks passed"
