## 0.99.47: the final round. A finger's frames begun late and the window's queue, against made-up
## screens (Ramsa TV's MatePad: both on took a finger 42.7 ms to the glass where 24.6 without).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
import std/[monotimes, times, strutils, algorithm]
import retroui/pacing

var failed = 0
proc check(ok: bool; what: string) =
  echo (if ok: "PASS " else: "FAIL "), what
  if not ok: inc failed

# ---- a screen made up ------------------------------------------------------------------------------
#
# A refresh every `beat` ms. The system takes the window's oldest frame that is ready `latch` ms
# before a refresh, one a refresh, and it is on the glass `pipe` ms after that refresh. The app's
# work takes `work` ms, the GPU's `gpu` after it. A finger's moves come every 4 ms.

type Screen = object
  beat, latch, pipe, work, gpu: float
  lastTaken: float                  # (the refresh the last frame was taken for)

proc shown(s: var Screen; ready: float): float =
  var v = s.beat * float(int((ready + s.latch) / s.beat) + 1)     # (the first refresh it can be taken for)
  if v <= s.lastTaken + s.beat * 0.5: v = s.lastTaken + s.beat    # (one a refresh: it waits)
  s.lastTaken = v
  v + s.pipe

proc med(a: seq[float]): float =
  let b = sorted(a)
  if b.len == 0: -1.0 else: b[b.len div 2]

proc at(ms: float): MonoTime = MonoTime() + initDuration(nanoseconds = int64(ms * 1e6) + 1)

proc fingers(s: Screen; late, pace: bool; presses = 120; hiccup = 0): tuple[toGlass, frameToGlass: float; ls: LateStart; gp: GlassPace] =
  ## `presses` fingers of 60 frames each (the last half's medians): begun late and held as asked.
  var s = s
  var ls: LateStart
  var gp: GlassPace
  ls = LateStart()
  gp = GlassPace()
  var t = 100.0 * s.beat
  var ins, outs: seq[float]
  for p in 0 ..< presses:
    t = s.beat * float(int(t / s.beat) + 30)          # (between two fingers the queue empties)
    if late: ls.pressed(true, s.beat)
    var v = t                                          # (the refresh this frame begins at)
    var lastBegin = v - s.beat
    for f in 0 ..< 60:
      if pace and gp.due(s.beat):
        v += s.beat * float(gp.toHold)
        gp.held(at(v))
      let isLate = late and ls.now and float(ls.leadUs) / 1000 < s.beat * 0.75
      let begin = if isLate: v + s.beat - float(ls.leadUs) / 1000 else: v + 0.3
      let slow = hiccup > 0 and f mod hiccup == hiccup - 1        # (a frame that takes long)
      let given = begin + s.work + (if slow: s.beat * 1.5 else: 0)
      ls.cost(int64(s.work * 1000))
      let input = 4.0 * float(int(lastBegin / 4.0) + 1)            # (the first move since the last frame)
      let glass = s.shown(given + s.gpu)
      if isLate: ls.workEnded(int64((given - (v + s.beat)) * 1e6), true)
      if late: ls.onGlass(glass - input, glass - v, s.beat, isLate)
      gp.note(glass - given, at(given))
      if p >= presses div 2:
        ins.add glass - input
        outs.add glass - given
      lastBegin = begin
      v += s.beat
      while v < given: v += s.beat
    t = v
  (med(ins), med(outs), ls, gp)

const beat = 1000 / 120
let kind = Screen(beat: beat, latch: 0.5, pipe: 3, work: 1.0, gpu: 0.8)        # (a quick GPU, taken at the refresh)
let hard = Screen(beat: beat, latch: 3, pipe: 8.3, work: 1.5, gpu: 2)          # (taken well before it, a slower GPU)

block:
  let off = kind.fingers(false, false)
  let on = kind.fingers(true, false)
  check on.ls.verdict == pvKept and on.toGlass < off.toGlass - 0.5,
    "a screen where a frame begun late is in time: kept, " & $on.toGlass.formatFloat(ffDecimal, 1) & " ms to the glass, " &
    off.toGlass.formatFloat(ffDecimal, 1) & " without"
  let off2 = hard.fingers(false, false)
  let on2 = hard.fingers(true, false)
  check on2.ls.verdict == pvGivenUp and on2.toGlass <= off2.toGlass + 0.1,
    "a screen that takes its picture early: given up, " & on2.toGlass.formatFloat(ffDecimal, 1) & " ms, " &
    off2.toGlass.formatFloat(ffDecimal, 1) & " without"
  check on2.ls.missed > 0 and on2.ls.held < 60 * 60, "... the ones too late counted by the glass (" & $on2.ls.missed & " of " & $on2.ls.held & ")"
  let (w, o) = on.ls.times
  check w > 0 and w < o, "... and what it took both ways said (" & w.formatFloat(ffDecimal, 1) & ", " & o.formatFloat(ffDecimal, 1) & ")"

block:
  # (a frame that takes long once in a finger's way: a queue that stays, one hold wins it back)
  let off = kind.fingers(false, false, hiccup = 24)
  let on = kind.fingers(false, true, hiccup = 24)
  check on.toGlass <= off.toGlass + 0.1, "the queue held short: a finger no later (" & on.toGlass.formatFloat(ffDecimal, 1) & ", " &
    off.toGlass.formatFloat(ffDecimal, 1) & " without; " & $on.gp.holds & " held, " & $on.gp.verdict & ")"
  let both = hard.fingers(true, true, hiccup = 24)
  let none = hard.fingers(false, false, hiccup = 24)
  check both.toGlass <= none.toGlass + 0.1, "both asked for on the hard screen: no later than neither (" &
    both.toGlass.formatFloat(ffDecimal, 1) & ", " & none.toGlass.formatFloat(ffDecimal, 1) & ")"

block:
  # (a hold that brings nothing: one, and no more)
  var p = GlassPace()
  discard p.due(beat)
  for i in 0 ..< 16: p.note(9.0, at(float(i)))
  for i in 0 ..< 16: p.note(9.0 + 2 * beat, at(100 + float(i)))
  check p.due(beat) and p.toHold == 2, "sixteen that waited for two: the next held two refreshes"
  p.held(at(120))
  for i in 0 ..< 8: p.note(9.0 + 2 * beat, at(130 + float(i)))
  check not p.due(beat) and p.verdict == pvGivenUp, "the median no lower after the hold than before it: given up at once"
  for i in 0 ..< 200:
    p.note(9.0 + 3 * beat, at(500 + float(i)))
    if p.due(beat): check false, "held again after it was given up"
  check p.holds == 1, "... one hold in all"
  discard p.due(1000 / 60)
  check p.verdict == pvTrying, "another refresh rate: tried there too"
  discard p.due(beat)
  check p.verdict == pvGivenUp, "the first rate again: its verdict kept (0.99.49)"

block:
  # (a queue that grows back at once, every time)
  var p = GlassPace()
  discard p.due(beat)
  var t = 0.0
  for i in 0 ..< 16: p.note(9.0, at(t))
  for round in 0 ..< 20:
    for i in 0 ..< 16:
      t += beat
      p.note(9.0 + beat, at(t))
    if p.due(beat):
      p.held(at(t))
      for i in 0 ..< 16:
        t += beat
        p.note(9.0, at(t))
      check not p.due(beat) or p.verdict == pvGivenUp, "just after a hold: none"
  check p.verdict == pvGivenUp and p.holds == 3, "a queue back within two seconds three times: given up (" & $p.holds & " held)"

if failed > 0:
  echo failed, " failed"
  quit 1
echo "all right"
