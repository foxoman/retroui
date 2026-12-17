## Retro Designer's keyframe timeline (0.99.34): the `keyframes([(ms, value), ...])` lines of a page
## -- an argument of a control's, a `let` of yours -- read as tracks of keys, changed as keys are
## dragged, added, typed or taken away, and written back into the file as Nim; a number of a
## control's made a line of keyframes ("Animate"). The pane is in `retrodesigner.nim`; what is
## worked out is here.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[strutils, math, algorithm]
import compiler/ast
import retroui/motion
import source

export Curve, keyframeValue

type
  TimeKey* = tuple[ms: int; value: float]
  Track* = object
    call*: PNode          ## the `keyframes(...)` call
    frames*: PNode        ## its line of keys (the bracket)
    keys*: seq[TimeKey]
    curve*: Curve         ## (cvCubic: not given)
    loop*: bool           ## (true: not given)
    line*: int
    what*: string         ## what it moves: "y", "fill's r"

const
  CurveArg* = 1           ## (`keyframes`' parameters: frames, curve, side, loop, playing, key)
  LoopArg* = 3

proc numberOf(n: PNode): (bool, float) =
  if n == nil: return (false, 0.0)
  case n.kind
  of nkIntLit .. nkUInt64Lit: (true, float(n.intVal))
  of nkFloatLit .. nkFloat128Lit: (true, n.floatVal)
  of nkPrefix:
    if n.len == 2 and n[0].kind == nkIdent and n[0].ident.s == "-":
      let (ok, v) = numberOf(n[1])
      (ok, -v)
    else: (false, 0.0)
  else: (false, 0.0)

proc keysOf*(n: PNode): (bool, seq[TimeKey]) =
  ## The keys of a bracket of `(ms, value)` written out; false where one is code.
  if n == nil or n.kind != nkBracket: return (false, @[])
  var keys: seq[TimeKey]
  for c in n:
    if c.kind notin {nkPar, nkTupleConstr} or c.len != 2: return (false, @[])
    let a = if c[0].kind == nkExprColonExpr: c[0][1] else: c[0]
    let b = if c[1].kind == nkExprColonExpr: c[1][1] else: c[1]
    let (okA, ms) = numberOf(a)
    let (okB, v) = numberOf(b)
    if not okA or not okB: return (false, @[])
    keys.add (int(ms), v)
  (true, keys)

proc readTrack*(s: Src; call: PNode; what: string): (bool, Track) =
  ## A `keyframes` call as a track (false: its keys are not written out).
  if call.callee != "keyframes": return (false, Track())
  let pos = call.positional
  let frames = if pos.len > 0: pos[0] else: call.namedArg("frames")
  let fr = if frames != nil and frames.kind == nkExprEqExpr: frames[1] else: frames
  let (ok, keys) = keysOf(fr)
  if not ok or keys.len == 0: return (false, Track())
  var t = Track(call: call, frames: fr, keys: keys, curve: cvCubic, loop: true, line: s.lineOfNode(call), what: what)
  let cn = (if pos.len > CurveArg: pos[CurveArg] else: call.namedArg("curve"))
  if cn != nil:
    let c = if cn.kind == nkExprEqExpr: cn[1] else: cn
    if c.kind == nkIdent:
      for v in Curve:
        if cmpIgnoreStyle($v, c.ident.s) == 0: t.curve = v
  let ln = (if pos.len > LoopArg: pos[LoopArg] else: call.namedArg("loop"))
  if ln != nil:
    let l = if ln.kind == nkExprEqExpr: ln[1] else: ln
    if l.kind == nkIdent: t.loop = l.ident.s != "false"
  (true, t)

proc tracksIn*(s: Src; n: PNode; what: string; into: var seq[Track]) =
  ## Every `keyframes` call in `n` (and in what it holds) as a track, `what` saying what it moves.
  if n == nil: return
  if n.isCallNode and n.callee == "keyframes":
    let (ok, t) = s.readTrack(n, what)
    if ok: into.add t
    return
  for c in n:
    var w = what
    if n.kind == nkExprEqExpr and c == n[1] and n[0].kind == nkIdent: w = what & "'s " & n[0].ident.s
    s.tracksIn(c, w, into)

proc valueText*(v: float): string =
  ## A value as the file has it: always with a point (a float), no more figures than it needs.
  result = formatFloat(v, ffDecimal, 3)
  result.trimZeros()
  if '.' notin result and 'e' notin result: result.add ".0"

proc keysText*(keys: openArray[TimeKey]): string =
  ## The bracket of keys as Nim: `[(0, 0.0), (300, -24.0)]`.
  var parts: seq[string]
  for k in keys: parts.add "(" & $k.ms & ", " & valueText(k.value) & ")"
  "[" & parts.join(", ") & "]"

proc length*(t: Track): int = (if t.keys.len > 0: t.keys[^1].ms else: 0)

proc valueAt*(t: Track; ms: float): float =
  ## Its value at `ms`, as the app plays it (looped while `loop`).
  let last = float(t.length)
  var at = ms
  if t.loop and last > 0: at = at mod last
  keyframeValue(t.keys, at, t.curve)

proc sorted(keys: var seq[TimeKey]) = keys.sort(proc (a, b: TimeKey): int = cmp(a.ms, b.ms))

proc withKey*(keys: seq[TimeKey]; k: TimeKey): (seq[TimeKey], int) =
  ## A key added in its place by time (one at the same time: replaced); where it is now.
  result[0] = keys
  for i, x in keys:
    if x.ms == k.ms:
      result[0][i] = k
      return (result[0], i)
  result[0].add k
  sorted(result[0])
  for i, x in result[0]:
    if x.ms == k.ms: return (result[0], i)

proc movedKey*(keys: seq[TimeKey]; i, ms: int): (seq[TimeKey], int) =
  ## TimeKey `i` moved to `ms` (at 0 or later; onto another: next to it), in order again; where it is now.
  result[0] = keys
  if i < 0 or i >= keys.len: return (keys, i)
  var t = max(0, ms)
  var taken = true
  while taken:
    taken = false
    for j, x in keys:
      if j != i and x.ms == t:
        inc t
        taken = true
  result[0][i].ms = t
  let v = result[0][i]
  sorted(result[0])
  result[1] = result[0].find(v)

proc withoutKey*(keys: seq[TimeKey]; i: int): seq[TimeKey] =
  ## TimeKey `i` taken away -- two are always left (a line needs them).
  result = keys
  if keys.len > 2 and i >= 0 and i < keys.len: result.delete(i)

proc keysEdit*(s: Src; t: Track; keys: openArray[TimeKey]): Edit =
  ## The edit writing `keys` in place of the track's.
  (s.startOff(t.frames), s.endOff(t.frames), keysText(keys))

proc animatedCode*(value: string; isInt: bool; ms = 600): string =
  ## A number's text made a line of keyframes from it back to it -- `int(...)` round it for a
  ## whole number -- for the timeline to change.
  var v = 0.0
  try: v = parseFloat(value.strip)
  except ValueError: discard
  let k = keysText([(0, v), (ms div 2, v), (ms, v)])
  if isInt: "int(keyframes(" & k & "))" else: "keyframes(" & k & ")"
