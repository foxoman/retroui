## retroui/lru (0.97): the cache that drops what was used longest ago -- checked against a plain
## model through 200,000 random lookups, puts and drops; the kit's text caches kept through a
## feed's worth of paragraphs (the ones in view not wrapped or shaped again when more come).

import std/[random, tables, strutils]
import retroui/lru

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

# ---- against a model: a list in order of use ----------------------------------------------------

var r = initRand(97)
for cap in [1, 2, 7, 64]:
  var c = initLru[string, int](cap)
  var model: seq[(string, int)]          # (newest first)
  var bad = ""
  for step in 0 ..< 50_000:
    let k = "k" & $r.rand(cap * 3)
    case r.rand(9)
    of 0 .. 4:
      let got = c.lookup(k)
      var at = -1
      for i, (mk, _) in model:
        if mk == k: at = i
      if (got == nil) != (at < 0) or (got != nil and got[] != model[at][1]):
        bad = "lookup " & k & " at step " & $step
        break
      if at >= 0:
        let e = model[at]
        model.delete(at)
        model.insert(e, 0)
    of 5 .. 8:
      let v = r.rand(1000)
      discard c.put(k, v)
      for i, (mk, _) in model:
        if mk == k:
          model.delete(i)
          break
      model.insert((k, v), 0)
      if model.len > cap: model.setLen(cap)
    else:
      c.del(k)
      for i, (mk, _) in model:
        if mk == k:
          model.delete(i)
          break
    if c.len != model.len:
      bad = "len at step " & $step
      break
  var order: seq[(string, int)]
  for p in c.pairs: order.add p
  if bad.len == 0 and order != model: bad = "the order of use"
  check bad.len == 0, "keeping " & $cap & ": the same as the model through 50,000 steps" &
                      (if bad.len > 0: " -- " & bad else: "")

var c = initLru[int, string](3)
discard c.put(1, "a")
discard c.put(2, "b")
discard c.put(3, "c")
discard c.lookup(1)
discard c.put(4, "d")
check 2 notin c and 1 in c and 3 in c and 4 in c, "full: the one used longest ago goes, not the one just looked up"
c.clear()
check c.len == 0 and c.lookup(1) == nil, "cleared: nothing kept"

# ---- the kit's text caches -------------------------------------------------------------------------

import retroui
import retroui/headless
from retroui/typeset import shapesMade

block:
  # (0.99.5) `slot`: an entry written in place -- a full cache's oldest taken over, its room kept
  var c = initLru[int, seq[int]](2)
  c.slot(1)[] = @[1, 1, 1, 1]
  c.slot(2)[].add 2
  let e = c.slot(3)                     # (full: 1, the oldest, taken over)
  check e[] == @[1, 1, 1, 1] and 1 notin c and 2 in c and 3 in c,
        "a full cache's slot for a new key: the oldest entry, its value as it was, to be written over"
  e[].setLen(0)
  e[].add 3
  check c.lookup(3)[] == @[3] and c.slot(2)[] == @[2], "... kept under the new key; an existing key's own"

useHeadless(400, 300)
startApp("LRU", 400, 300)
discard beginFrame()
var paras: seq[string]
for i in 0 ..< 2000:
  paras.add "Post " & $i & ": " & "the boats went out early and the market was full by noon ".repeat(1 + i mod 3)
for p in paras: discard wrapLines(p, 200)
let made = wrapsMade()
for i in 1000 ..< 2000: discard wrapLines(paras[i], 200)
check wrapsMade() == made, "2,000 paragraphs wrapped (more than are kept), the last 1,000 again: none wrapped anew " &
                           "(the newest kept, not all dropped when the cache filled)"
discard wrapLines(paras[0], 200)
check wrapsMade() == made + 1, "...the oldest gone, one at a time"
let shaped = shapesMade()
var arabic: seq[string]
for i in 0 ..< 1000: arabic.add "منشور رقم " & $i & ": خرجت القوارب باكراً وامتلأ السوق ظهراً"
for a in arabic: discard textWidth(a)
let once = shapesMade() - shaped
for a in arabic: discard textWidth(a)
check once >= 1000 and shapesMade() - shaped == once,
      "1,000 Arabic lines shaped, then measured again: none shaped anew"
endFrame()
stopApp()

echo "lru: ", passed, " checks passed"
