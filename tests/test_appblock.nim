## (0.99.14) The `app` block's names are each frame's own: a closure made in it keeps the `let`s
## and `var`s it uses. At a module's top level they were the module's globals, destroyed as each
## frame ended -- a closure given to `runWhenStill` that read one read nil (SIGSEGV on a phone,
## Dial 2.4). The block must stay at this file's top level: that is the case it tests.

import retroui
import harness

type Box = ref object
  n: int

fakeDriver()
var frames: int
var got: seq[int]
var words: seq[string]
app "Block", W, H:
  inc frames
  let box = Box(n: frames)           # (a ref: nil once its frame ended, before 0.99.14)
  var said = @["frame", $frames]
  if frames <= 3:
    runWhenStill(proc () =
      got.add box.n
      words.add said[1])
  if got.len == 3 or frames >= 40: quitApp()
doAssert got == @[1, 2, 3], "each frame's own, kept by its closure: " & $got
doAssert words == @["1", "2", "3"], $words
echo "appblock: ok"
