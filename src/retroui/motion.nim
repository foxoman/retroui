## Movement that feels like a thing moving: springs that keep their speed when where they go
## changes half way, boxes that come in and go out before they are gone, boxes the layout
## moved gliding to their new place, a box dragged that springs to where it is let go, rows
## coming in one after another, and a fixed time step for a simulation.
##
## Each call keeps its own state in the kit -- by where it is in the code, and `key` for one
## call in a loop -- so the app holds nothing; frames are asked for only while something moves,
## an app at rest takes no time; with less movement asked (the system's setting, or
## `smoothScrolling` off) everything is at its end at once.
##
## .. code-block:: nim
##   let x = sprung(if open: 0.0 else: -260.0)                # a panel, quick to change its mind
##   let p = presence(toastShown)                              # in, then out before it is gone
##   if p.present: drawToast(y = mix(-40.0, 12.0, p.t), alpha = p.t)
##   let r = glided(place(200, 40), key = item.name)           # a row the list moved
##   let d = dragSnap(r, snaps)                                # dragged, thrown, snapped
##   let a = staggered(i)                                      # row i comes in after row i - 1
##   let s = fixedSteps(1000 / 60, running = playing)          # a game's steps this frame
##   for _ in 0 ..< s.n: world.step()
##   let c = animate(if hot: red else: grey, ease(200))        # a color, a rectangle, a number
##   animateChanges(springBouncy):                             # the controls in it glide when
##     for t in tasks: withId(t.name): taskRow(t)              # the layout moves them
##   let y = keyframes([(0, 0.0), (400, -30.0), (800, 0.0)])   # a hop, again and again
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[tables, math, hashes]
import core
import uirelays/[coords, screen]

type
  Spring* = object
    ## How a spring moves: `response` seconds for one swing (smaller: quicker); `damping` 1
    ## comes to rest without going past, less goes past and settles (0.5: a bounce).
    response*: float
    damping*: float

const
  springSmooth* = Spring(response: 0.35, damping: 1.0)    ## there without going past
  springSnappy* = Spring(response: 0.25, damping: 0.86)   ## quick, a touch past
  springBouncy* = Spring(response: 0.45, damping: 0.55)   ## past and back

proc reducedMotion*(): bool = not smoothScrolling
  ## Less movement is asked (the system's setting when the app started, or `smoothScrolling`
  ## turned off): every movement here is at its end at once.

proc mix*(a, b, t: float): float {.inline.} = a + (b - a) * t
  ## From `a` (t 0) to `b` (t 1).

proc mix*(a, b: Rect; t: float): Rect =
  ## A box between `a` (t 0) and `b` (t 1).
  rect(int(round(mix(a.x.float, b.x.float, t))), int(round(mix(a.y.float, b.y.float, t))),
       int(round(mix(a.w.float, b.w.float, t))), int(round(mix(a.h.float, b.h.float, t))))

# ---- springs ------------------------------------------------------------------------------------

type SpringState = object
  x, v, to: float          # where, how fast (per second), where to
  scale: float             # how far it was sent: when it is close enough to rest
  t, seen: int             # the last step, the last call (ms)

var springs: Table[Id, SpringState]

proc forget[T](tab: var Table[Id, T]) =
  ## (those not asked for 10 seconds: a page gone)
  if tab.len <= 256: return
  var old: seq[Id]
  for k, v in tab:
    if ui.now - v.seen > 10_000: old.add k
  for k in old: tab.del k

proc resting(s: SpringState): bool =
  abs(s.x - s.to) <= 0.001 * s.scale + 1e-4 and abs(s.v) <= 0.01 * s.scale + 1e-3

proc step(s: var SpringState; spec: Spring; now: int) =
  ## (from the last step to `now`, a few milliseconds at a time: the same at any frame rate)
  let el = clamp(now - s.t, 0, 100)    # (a frame late after a pause: not a leap)
  s.t = now
  if el == 0 or s.resting: return
  let w = 2 * PI / max(0.02, spec.response)
  let k = w * w
  let c = 2 * clamp(spec.damping, 0.05, 2.0) * w
  var left = el.float / 1000
  while left > 0:
    let dt = min(left, 0.004)
    s.v += (-k * (s.x - s.to) - c * s.v) * dt
    s.x += s.v * dt
    left -= dt
  if s.resting:
    s.x = s.to
    s.v = 0

proc sprungAt*(id: Id; target: float; spec = springSmooth; start = NaN): float =
  ## `sprung` for a value of your own id (`idOf`).
  let now = ui.now
  if id notin springs:
    let x = if start.isNaN or reducedMotion(): target else: start
    springs[id] = SpringState(x: x, to: target, scale: max(1e-6, abs(target - x)), t: now, seen: now)
    if x != target: wakeIn(16)
    return x
  var s = springs[id]
  s.seen = now
  if target != s.to:
    s.scale = max(1e-6, abs(target - s.x) + abs(s.v) * spec.response)
    s.to = target
  if reducedMotion():
    s.x = target
    s.v = 0
    s.t = now
  else:
    s.step(spec, now)
    if not s.resting: wakeIn(16)
  springs[id] = s
  forget(springs)
  s.x

template sprung*(target: float; spec = springSmooth; key = ""; start = NaN): float =
  ## `target`, reached as a spring would (`Spring`: `springSmooth`, `springSnappy`,
  ## `springBouncy`): sent somewhere else on the way, it turns from where it is with the speed
  ## it has -- no stop and start again as `animated` does. The first time it is `target` at
  ## once, or springs there from `start`. Each call is its own value, by where it is in the code
  ## (and `key`, for one call in a loop).
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  sprungAt(makeId(fnv(key, static(fnv(site)))), target, spec, start)

proc springSet(id: Id; x, v: float) =
  ## (a spring put where a finger has it, with its speed: let go, it goes on from there)
  var s = springs.getOrDefault(id)
  s.x = x
  s.v = v
  s.to = x
  s.t = ui.now
  s.seen = ui.now
  springs[id] = s

# ---- presence: in, and out before it is gone -------------------------------------------------------

type
  Presence* = object
    ## A box that comes and goes (`presence`).
    present*: bool    ## to be drawn: in, coming in or going out (false: gone, draw nothing)
    t*: float         ## 0 out .. 1 in, eased: what to move and fade by
    leaving*: bool    ## going out (to leave another way than it came in)

  PresenceState = object
    p: float
    t, seen: int

var presences: Table[Id, PresenceState]

proc presenceAt*(id: Id; shown: bool; ms = 180; msOut = -1; enter = false): Presence =
  ## `presence` for a box of your own id (`idOf`).
  let now = ui.now
  if id notin presences:
    let p = if shown and not (enter and not reducedMotion()): 1.0 else: 0.0
    presences[id] = PresenceState(p: p, t: now, seen: now)
  var s = presences[id]
  let el = clamp(now - s.t, 0, 100).float
  s.t = now
  s.seen = now
  if reducedMotion(): s.p = if shown: 1.0 else: 0.0
  elif shown: s.p = min(1.0, s.p + el / max(1, ms).float)
  else: s.p = max(0.0, s.p - el / max(1, (if msOut >= 0: msOut else: ms)).float)
  presences[id] = s
  forget(presences)
  if s.p > 0 and s.p < 1: wakeIn(16)
  # (one curve both ways: turned back half way, it goes on from where it was; out, it starts
  # slowly and goes faster -- as a thing leaving does)
  Presence(present: shown or s.p > 0, t: easeOut(s.p), leaving: not shown and s.p > 0)

template presence*(shown: bool; ms = 180; msOut = -1; key = ""; enter = false): Presence =
  ## A box that comes in when `shown` turns true and goes out when it turns false -- still
  ## drawn, `present`, until it is out: a toast, a menu, a row deleted. `t` goes 0 to 1 in `ms`
  ## milliseconds (out in `msOut`, -1 the same), eased; move and fade the box by it. The first
  ## time it is where `shown` says at once, unless `enter` (a row just added: it comes in).
  ##
  ## .. code-block:: nim
  ##   let p = presence(saved)
  ##   if p.present:
  ##     let r = rect(x, int(mix(-40.0, 12.0, p.t)), 220, 32)
  ##     fill(r, withAlpha(ui.theme.tip, uint8(255 * p.t)))
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  presenceAt(makeId(fnv(key, static(fnv(site)))), shown, ms, msOut, enter)

# ---- boxes the layout moved, gliding there -------------------------------------------------------

proc glidedAt*(id: Id; r: Rect; origin: (int, int) = (0, 0); spec = springSmooth): Rect =
  ## `glided` for a box of your own id (`idOf`), its place taken from `origin` (what moving it
  ## does not glide: a scroll).
  let (ox, oy) = origin
  let x = sprungAt(mixId(id, 1), float(r.x - ox), spec)
  let y = sprungAt(mixId(id, 2), float(r.y - oy), spec)
  let w = sprungAt(mixId(id, 3), float(r.w), spec)
  let h = sprungAt(mixId(id, 4), float(r.h), spec)
  rect(int(round(x)) + ox, int(round(y)) + oy, int(round(w)), int(round(h)))

template glided*(r: Rect; key = ""; spec = springSmooth): Rect =
  ## Where to draw a box the layout put at `r`: when the layout puts it somewhere else (a row
  ## moved up a list, a card to another column, a window made wider), it springs there from
  ## where it was. Its place is taken in the row or column it is in, so a scroll moves it at
  ## once. A box in a loop takes the `key` of what it shows (its name, not its index: the row
  ## keeps its key when it moves).
  ##
  ## .. code-block:: nim
  ##   for t in tasks:
  ##     let r = glided(place(dp(240), dp(28)), key = t.name)
  ##     drawTask(r, t)
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  glidedAt(makeId(fnv(key, static(fnv(site)))), r, layoutOrigin(), spec)

# ---- dragged, and sprung to where it is let go -----------------------------------------------------

type
  Drag* = object
    ## A box that is dragged (`dragSnap`).
    r*: Rect          ## where to draw it now
    dragging*: bool   ## held now
    dropped*: bool    ## let go this frame
    snapped*: int     ## the point it went to, of those given (-1: back to its place)

  DragState = object
    held: bool
    grabX, grabY: int          # where in the box it was taken
    lastX, lastY: float        # the pointer, a moment ago
    vx, vy: float              # its speed (px/s)
    lastT, seen: int
    snapped: int

var drags: Table[Id, DragState]

proc dragSnapAt*(id: Id; r: Rect; snaps: openArray[(int, int)]; origin: (int, int) = (0, 0);
                 spec = springSnappy; throw = 0.12): Drag =
  ## `dragSnap` for a box of your own id (`idOf`); its springs kept from `origin` (what moving
  ## it does not spring: a scroll).
  let now = ui.now
  let (ox, oy) = origin
  var s = drags.getOrDefault(id, DragState(snapped: -1))
  s.seen = now
  let xid = mixId(id, 1)
  let yid = mixId(id, 2)
  let home = if s.snapped >= 0 and s.snapped < snaps.len: snaps[s.snapped] else: (r.x, r.y)
  # where the box is now: where the finger has it, else on its spring home
  var cx, cy: float
  if s.held and ui.active == id and ui.mouseDown and xid in springs:
    cx = springs[xid].x
    cy = springs[yid].x
  else:
    cx = sprungAt(xid, float(home[0] - ox), spec)
    cy = sprungAt(yid, float(home[1] - oy), spec)
  let shown = rect(int(round(cx)) + ox, int(round(cy)) + oy, r.w, r.h)
  discard interact(id, shown, focusable = false, drags = true)   # (0.99.31: a finger's too)
  result.snapped = s.snapped
  if ui.active == id and ui.mouseDown:
    if not s.held:
      s.held = true
      s.grabX = ui.mx - shown.x
      s.grabY = ui.my - shown.y
      s.lastX = ui.mx.float
      s.lastY = ui.my.float
      s.lastT = now
      s.vx = 0
      s.vy = 0
    let dt = float(now - s.lastT) / 1000
    if dt > 0.004:
      # (the pointer's speed, smoothed: the throw when it is let go)
      s.vx = 0.6 * (ui.mx.float - s.lastX) / dt + 0.4 * s.vx
      s.vy = 0.6 * (ui.my.float - s.lastY) / dt + 0.4 * s.vy
      s.lastX = ui.mx.float
      s.lastY = ui.my.float
      s.lastT = now
    let x = ui.mx - s.grabX
    let y = ui.my - s.grabY
    springSet(xid, float(x - ox), s.vx)
    springSet(yid, float(y - oy), s.vy)
    result.r = rect(x, y, r.w, r.h)
    result.dragging = true
  else:
    if s.held:
      # let go: to the point nearest where it was thrown (or back to its place)
      s.held = false
      if now - s.lastT > 80:
        s.vx = 0                 # (held still before it was let go: no throw)
        s.vy = 0
      let px = float(ui.mx - s.grabX) + s.vx * throw
      let py = float(ui.my - s.grabY) + s.vy * throw
      var best = -1
      var bestD = Inf
      for i, p in snaps:
        let d = (p[0].float - px) ^ 2 + (p[1].float - py) ^ 2
        if d < bestD:
          bestD = d
          best = i
      s.snapped = best
      result.snapped = best
      result.dropped = true
      let to = if best >= 0: snaps[best] else: (r.x, r.y)
      discard sprungAt(xid, float(to[0] - ox), spec)
      discard sprungAt(yid, float(to[1] - oy), spec)
    result.r = shown
  drags[id] = s
  forget(drags)

template dragSnap*(r: Rect; snaps: openArray[(int, int)] = []; key = ""; spec = springSnappy): Drag =
  ## A box at `r` that a mouse or a finger drags: it follows the pointer, and let go it springs
  ## -- with the speed it was thrown at -- to the nearest of `snaps` (top left corners), and
  ## stays there; with none, back to `r`. Draw it at `.r`; `.snapped` says which point it is
  ## at (keep it: the box's new place). Its place is taken in the row or column it is in, so
  ## a scroll moves it at once.
  ##
  ## .. code-block:: nim
  ##   let d = dragSnap(place(dp(64), dp(64)), [(20, 300), (200, 300)])
  ##   fill(d.r, if d.dragging: ui.theme.select else: ui.theme.face)
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  dragSnapAt(makeId(fnv(key, static(fnv(site)))), r, snaps, layoutOrigin(), spec)

# ---- a value dragged, thrown and sprung to a step ----------------------------------------------------

type
  Fling* = object
    ## A value a finger or the mouse drags and throws along steps (`flung`).
    pos*: float       ## where it is now, in pixels: 0 at the first step, `pitch` each step on --
                      ## held past an end, a third of the way the finger went
    held*: bool       ## held now
    moving*: bool     ## held, or springing to its step: frames are asked for while it is

  FlingState = object
    held: bool
    grab, grabAt: float        # where it was when taken, where the pointer was
    last, v: float             # the pointer a moment ago, its speed (px/s)
    lastT, seen: int
    step: int                  # the step it is at, or goes to

var flings: Table[Id, FlingState]

proc flungAt*(id: Id; hit: Hit; step: var int; pitch: float; steps: Slice[int]; vertical = false;
              spec = springSnappy; throw = 0.2): Fling =
  ## `flung` for a value of your own id (`idOf`).
  let now = ui.now
  let pid = mixId(id, 7)
  let pitch = max(pitch, 1.0)                           # (no step narrower than a pixel)
  let lo = float(steps.a) * pitch
  let hi = float(max(steps.a, steps.b)) * pitch
  var s = flings.getOrDefault(id, FlingState(step: step))
  s.seen = now
  if not s.held and step != s.step: s.step = step          # (the app moved it: keys, a tap)
  s.step = clamp(s.step, steps.a, max(steps.a, steps.b))
  let p = float(if vertical: hit.y else: hit.x)
  if hit.dragging:
    if not s.held:
      s.held = true
      s.grab = if pid in springs: springs[pid].x else: float(s.step) * pitch
      s.grabAt = p
      s.last = p
      s.lastT = now
      s.v = 0
    let dt = float(now - s.lastT) / 1000
    if dt > 0.004:
      # (the pointer's speed, smoothed: the throw when it is let go)
      s.v = 0.6 * (p - s.last) / dt + 0.4 * s.v
      s.last = p
      s.lastT = now
    var x = s.grab - (p - s.grabAt)                      # (the content goes with the finger)
    if x < lo: x = lo - (lo - x) / 3                      # (past an end: a third of the way)
    elif x > hi: x = hi + (x - hi) / 3
    springSet(pid, x, -s.v)
    s.step = clamp(int(round(x / pitch)), steps.a, max(steps.a, steps.b))
    result.pos = x
    result.held = true
    result.moving = true
  else:
    if s.held:
      # let go: the step nearest where it was thrown
      s.held = false
      if now - s.lastT > 80: s.v = 0                     # (held still before it was let go)
      let at = if pid in springs: springs[pid].x else: float(s.step) * pitch
      s.step = clamp(int(round((at - s.v * throw) / pitch)), steps.a, max(steps.a, steps.b))
    result.pos = sprungAt(pid, float(s.step) * pitch, spec)
    result.moving = pid in springs and not springs[pid].resting
  step = s.step
  flings[id] = s
  forget(flings)

template flung*(hit: Hit; step: var int; pitch: float; steps: Slice[int]; key = "";
                vertical = false; spec = springSnappy): Fling =
  ## (0.99.31) A value dragged along steps `pitch` pixels apart -- a strip of photos, a picker's
  ## wheel, pages: it follows the finger or the mouse (`hit`: the control's `interact`, given
  ## `drags = true`), goes a third of the way past the ends, and let go it springs -- with the
  ## speed it was thrown at -- to the nearest step, `step` (the app's: set it to go there).
  ## `.pos` is where to draw from, in pixels (`step * pitch` at rest); frames are asked for only
  ## while it moves. `vertical`: along y.
  ##
  ## .. code-block:: nim
  ##   let r = place(available(), dp(160))
  ##   let hit = interact(idOf("strip"), r, drags = true)
  ##   let f = flung(hit, sel, float(dp(120)), 0 .. photos.high)
  ##   for i, p in photos:
  ##     drawBitmap(rect(r.x + r.w div 2 - dp(55) + int(float(i * dp(120)) - f.pos), r.y, dp(110), dp(150)), p)
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  flungAt(makeId(fnv(key, static(fnv(site)))), hit, step, pitch, steps, vertical, spec)

# ---- rows one after another ------------------------------------------------------------------------

var staggers: Table[Id, tuple[t0, seen: int]]

proc staggeredAt*(id: Id; i: int; ms = 220; step = 40; maxDelay = 400): float =
  ## `staggered` for a list of your own id (`idOf`).
  let now = ui.now
  var s = staggers.getOrDefault(id, (now, now))
  if now - s.seen > 500: s.t0 = now        # (not shown for a while: it comes in again)
  s.seen = now
  staggers[id] = s
  forget(staggers)
  easedSince(s.t0, ms, delay = min(i * step, maxDelay))

template staggered*(i: int; ms = 220; step = 40; maxDelay = 400; key = ""): float =
  ## How far row `i` of a list that has just come into view is in, 0 .. 1: each row `step`
  ## milliseconds after the one before (no more than `maxDelay`), `ms` to come in. All the rows
  ## of one call share when the list came; not shown for half a second, it comes in again.
  ##
  ## .. code-block:: nim
  ##   for i, m in mails:
  ##     let a = staggered(i)
  ##     let r = place(dp(300), dp(40))
  ##     drawMail(rect(r.x + int(24 * (1 - a)), r.y, r.w, r.h), m, alpha = a)
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  staggeredAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, i, ms, step, maxDelay)

# ---- a fixed time step -----------------------------------------------------------------------------

var fixedClocks: Table[Id, tuple[acc: float; t, seen: int]]

proc fixedStepsAt*(id: Id; stepMs: float; running = true; maxSteps = 8): tuple[n: int; alpha: float] =
  ## `fixedSteps` for a simulation of your own id (`idOf`).
  let now = ui.now
  var s = fixedClocks.getOrDefault(id, (0.0, now, now))
  let el = float(now - s.t)
  s.t = now
  s.seen = now
  let dt = max(0.1, stepMs)
  if not running:
    s.acc = 0
  else:
    s.acc = min(s.acc + el, dt * maxSteps.float)   # (a frame late: steps dropped, not a leap)
    result.n = int(floor(s.acc / dt))
    s.acc -= result.n.float * dt
    result.alpha = s.acc / dt
    wakeIn(max(1, int(ceil(dt - s.acc))))
  fixedClocks[id] = s
  forget(fixedClocks)

template fixedSteps*(stepMs = 1000 / 60; running = true; maxSteps = 8; key = ""): tuple[n: int; alpha: float] =
  ## How many steps of `stepMs` milliseconds a simulation (a game, physics) takes this frame,
  ## whatever the frame rate: the time since the last frame, plus what was left over, in whole
  ## steps -- `alpha` is how far into the next one this frame is (draw between the last two
  ## states by it). No more than `maxSteps` at once (a slow frame drops time, not the app);
  ## while `running`, frames come at the step's pace; not running, nothing is counted. Less
  ## movement does not change it: a simulation is not a decoration.
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  fixedStepsAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, stepMs, running, maxSteps)

# ---- timed steps, one after another: played forward and back -----------------------------------

type
  Curve* = enum
    ## The shape of a timed movement (`Tween`): from even (`cvLinear`) to slow at the end
    ## (`cvQuad` .. `cvExpo`), going a little past (`cvBack`), a spring's (`cvElastic`), a
    ## ball's (`cvBounce`).
    cvLinear, cvQuad, cvCubic, cvQuart, cvQuint, cvSine, cvExpo, cvCirc, cvBack, cvElastic, cvBounce
  EaseSide* = enum
    ## Where a curve's slowness is: at the end (`easeEnd`, the default), the start, both.
    easeEnd, easeStart, easeBoth
  Tween* = object
    ## One timed step: from `a` to `b` in `ms` milliseconds, after `delay`, along `curve`.
    a*, b*: float
    ms*, delay*: int
    curve*: Curve
    side*: EaseSide

proc tween*(a, b: float; ms = 300; curve = cvCubic; side = easeEnd; delay = 0): Tween =
  ## A step from `a` to `b` (`played` runs them).
  Tween(a: a, b: b, ms: max(1, ms), delay: max(0, delay), curve: curve, side: side)

proc bounceOut(t: float): float =
  const n = 7.5625
  const d = 2.75
  if t < 1 / d: n * t * t
  elif t < 2 / d: (let u = t - 1.5 / d; n * u * u + 0.75)
  elif t < 2.5 / d: (let u = t - 2.25 / d; n * u * u + 0.9375)
  else: (let u = t - 2.625 / d; n * u * u + 0.984375)

proc easeIn(c: Curve; t: float): float =
  ## (the curve slow at the start)
  case c
  of cvLinear: t
  of cvQuad: t * t
  of cvCubic: t * t * t
  of cvQuart: t * t * t * t
  of cvQuint: t * t * t * t * t
  of cvSine: 1 - cos(t * PI / 2)
  of cvExpo: (if t <= 0: 0.0 else: pow(2.0, 10 * t - 10))
  of cvCirc: 1 - sqrt(max(0.0, 1 - t * t))
  of cvBack: 2.70158 * t * t * t - 1.70158 * t * t
  of cvElastic:
    (if t <= 0: 0.0 elif t >= 1: 1.0 else: -pow(2.0, 10 * t - 10) * sin((t * 10 - 10.75) * 2 * PI / 3))
  of cvBounce: 1 - bounceOut(1 - t)

proc eased*(t: float; curve = cvCubic; side = easeEnd): float =
  ## How far a movement `t` (0 .. 1) of the time along is, along `curve`: 0 at 0, 1 at 1 (in
  ## between beyond them for `cvBack` and `cvElastic`).
  let t = clamp(t, 0.0, 1.0)
  case side
  of easeStart: easeIn(curve, t)
  of easeEnd: 1 - easeIn(curve, 1 - t)
  of easeBoth:
    if t < 0.5: easeIn(curve, 2 * t) / 2 else: 1 - easeIn(curve, 2 - 2 * t) / 2

# ---- eased values: by id, along a curve ---------------------------------------------------------

type EaseState = object
  frm, to, cur: float
  t0, seen: int

var easings: Table[Id, EaseState]

proc easedToAt*(id: Id; target: float; ms = 250; curve = cvCubic; side = easeEnd;
                start = NaN): float =
  ## `easedTo` for a value of your own id (`idOf("knob")`): the same id from anywhere in the
  ## code is the same value.
  let now = ui.now
  if id notin easings:
    let x = if start.isNaN or reducedMotion(): target else: start
    easings[id] = EaseState(frm: x, to: target, cur: x, t0: now, seen: now)
    if x != target: wakeIn(16)
    return x
  var e = easings[id]
  e.seen = now
  if target != e.to:
    e.frm = e.cur
    e.to = target
    e.t0 = now
  let d = now - e.t0
  if reducedMotion() or d >= ms:
    e.cur = e.to
  else:
    e.cur = mix(e.frm, e.to, eased(d / max(1, ms), curve, side))
    wakeIn(16)                       # (frames only while it moves)
  easings[id] = e
  forget(easings)
  e.cur

template easedTo*(target: float; ms = 250; curve = cvCubic; side = easeEnd; key = "";
                  start = NaN): float =
  ## `target`, reached in `ms` milliseconds along `curve` (`Curve`: `cvCubic`, `cvBack`,
  ## `cvBounce`...): when it changes, the value goes from where it is to it. Frames are asked
  ## for only while it moves; with less movement asked (`reducedMotion`) it is there at once.
  ## The first time it is `target` at once, or goes there from `start`. Each call is its own
  ## value, by where it is in the code (and `key`); `easedToAt` takes an id of your own.
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  easedToAt(makeId(fnv(key, static(fnv(site)))), target, ms, curve, side, start)

proc movingAt*(id: Id): bool =
  ## A value of id `id` -- `easedToAt`, `sprungAt` or `animatedAt` -- is still on its way: draw
  ## what moves with it again (a canvas's layer), keep what does not.
  if id in easings and easings[id].cur != easings[id].to: return true
  if id in springs and not springs[id].resting: return true
  animatingAt(id)

proc playLength*(steps: openArray[Tween]; together = false): int =
  ## How long `steps` take, in milliseconds: one after another, or `together`.
  for s in steps:
    if together: result = max(result, s.delay + s.ms) else: result += s.delay + s.ms

var plays: Table[Id, tuple[pos: float; forward: bool; t, seen: int]]
  ## (each `played`: how far along, in milliseconds; which way it goes; the last frame)

proc playedAt*(id: Id; forward: bool; steps: openArray[Tween]; together = false; loop = false): seq[float] =
  ## `played` for steps of your own id (`idOf`).
  let total = max(1, playLength(steps, together))
  let now = ui.now
  var p = plays.getOrDefault(id, (0.0, forward, now, now))
  if id notin plays and not forward: p.pos = 0
  let el = float(clamp(now - p.t, 0, 100))     # (a frame late after a pause: not a leap)
  p.t = now
  p.seen = now
  p.forward = forward
  if reducedMotion() and not loop: p.pos = if forward: total.float else: 0.0
  elif forward:
    p.pos += el
    if loop and p.pos >= total.float: p.pos = p.pos mod total.float
  else: p.pos -= el
  p.pos = clamp(p.pos, 0.0, total.float)
  if (forward and (loop or p.pos < total.float)) or (not forward and p.pos > 0): wakeIn(16)
  plays[id] = p
  forget(plays)
  # each step's value where the time is
  var at = 0
  for s in steps:
    let start = at + s.delay
    let t = (p.pos - start.float) / s.ms.float
    result.add mix(s.a, s.b, if t <= 0: 0.0 else: eased(t, s.curve, s.side))
    if not together: at = start + s.ms

template played*(forward: bool; steps: openArray[Tween]; together = false; loop = false;
                 key = ""): seq[float] =
  ## Timed steps -- a value each, from its `a` to its `b` along its curve -- one after another
  ## (or `together`), played on while `forward` is true and back the same way when it turns
  ## false, from wherever they were: a door that swings open then a panel that slides out, and
  ## closing, the panel first. `loop`: over again while `forward` (a spinner, a pulse). Frames
  ## are asked for only while they move; with less movement asked, at their end at once (a
  ## loop still turns).
  ##
  ## .. code-block:: nim
  ##   let v = played(open, [tween(0, 90, 400, cvExpo), tween(0, 1, 250, cvBack)])
  ##   drawDoor(angle = v[0])
  ##   drawPanel(scale = v[1])
  ##   let spin = played(busy, [tween(0, 360, 1200, cvLinear)], loop = true)[0]
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  playedAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, forward, steps, together, loop)

# ---- a box that travels between places of the window --------------------------------------------

proc travelledAt*(id: Id; r: Rect; spec = springSmooth): Rect =
  ## `travelled` for a box of your own id (`idOf`).
  glidedAt(id, r, (0, 0), spec)

template travelled*(r: Rect; key: string; spec = springSmooth): Rect =
  ## Where to draw a box that moves from one part of the window to another -- a card from a
  ## grid into the dialog that shows it bigger, a picture from a list to the page that opens,
  ## and back when it closes: drawn in one place at a time with the same `key`, it flies from
  ## where it was to where it is now (in the window's own coordinates, unlike `glided`, whose
  ## place is in its row or column). Leave the place it left empty while it is away.
  ##
  ## .. code-block:: nim
  ##   if shown == i:                                      # (its dialog open: the card is there)
  ##     dialog(open, "Card"): drawCard(travelled(place(dp(200), dp(200)), "card" & $i), i)
  ##   else: drawCard(travelled(place(dp(96), dp(96)), "card" & $i), i)
  travelledAt(idOfLabel("travelled:", key), r, spec)

# ---- one way to say how: a spring or a timed curve -------------------------------------------------

type
  Animation* = object
    ## How a value goes to where it is sent (`animate`, `animateChanges`): a spring's way
    ## (`ms` 0: `springSmooth`, `springSnappy`, `springBouncy`, your own), or in `ms` milliseconds
    ## along `curve` (`ease`).
    spring*: Spring
    ms*: int
    curve*: Curve
    side*: EaseSide

proc ease*(ms = 250; curve = cvCubic; side = easeEnd): Animation =
  ## A timed way: `ms` milliseconds along `curve` (0.97).
  Animation(ms: max(1, ms), curve: curve, side: side)

converter toAnimation*(s: Spring): Animation = Animation(spring: s)
  ## (a spring where an `Animation` is asked: `animate(x, springBouncy)`)

proc animateAt*(id: Id; target: float; how: Animation = springSmooth): float =
  ## `animate` for a value of your own id (`idOf`).
  if how.ms > 0: easedToAt(id, target, how.ms, how.curve, how.side)
  else: sprungAt(id, target, how.spring)

proc colorAnimation*(how: Animation): Animation =
  ## (0.99.37) `how` for a colour, a fade, a blur: a spring that would go past -- `springBouncy`,
  ## `springSnappy` -- comes to rest without going past (its damping 1, its response kept); a
  ## timed curve as it is, but one that goes past (`cvBack`, `cvElastic`) eased instead. A place
  ## may bounce; a colour that bounces flashes, a fade blinks.
  result = how
  if how.ms <= 0: result.spring.damping = max(1.0, how.spring.damping)
  elif how.curve in {cvBack, cvElastic}: result.curve = cvCubic

proc animateAt*(id: Id; target: Color; how: Animation = springSmooth): Color =
  ## `animate` for a color of your own id: each channel on its way -- (0.99.37) never past it, the
  ## way bouncing or not (`colorAnimation`).
  let how = colorAnimation(how)
  template ch(k: uint32; v: uint8): uint8 =
    uint8(clamp(round(animateAt(mixId(id, k), float(v), how)), 0.0, 255.0))
  Color(r: ch(1, target.r), g: ch(2, target.g), b: ch(3, target.b), a: ch(4, target.a))

proc animateAt*(id: Id; target: Rect; how: Animation = springSmooth): Rect =
  ## `animate` for a box of your own id: its place and size on their way.
  rect(int(round(animateAt(mixId(id, 1), float(target.x), how))),
       int(round(animateAt(mixId(id, 2), float(target.y), how))),
       int(round(animateAt(mixId(id, 3), float(target.w), how))),
       int(round(animateAt(mixId(id, 4), float(target.h), how))))

template animate*[T: float | Color | Rect](target: T; how: Animation = springSmooth; key = ""): T =
  ## `target` -- a number, a color, a box -- reached the way `how` says (0.97): a spring
  ## (`springSmooth`, the default; `springBouncy`...) or a timed curve (`ease(300, cvBack)`).
  ## Sent somewhere else on the way, it goes on from where it is. The first time it is there at
  ## once; frames are asked only while it moves; with less movement asked, there at once. Each
  ## call is its own value by where it is in the code (and `key`, in a loop).
  ##
  ## .. code-block:: nim
  ##   fill(r, animate(if hovered: th.accent else: th.face, ease(150)))
  ##   let x = animate(if open: 0.0 else: -260.0, springSnappy)
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  animateAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, target, how)

# ---- the layout's changes, animated ----------------------------------------------------------------

var changeWays: seq[Animation]
const ChangeKey = 0x6C61_7952'u32     # (each box placed: its own spring, the n-th of its scope)

proc glideTo(r: Rect): Rect {.nimcall.} =
  let id = makeId(ChangeKey)
  let (ox, oy) = layoutOrigin()
  let g = animateAt(id, rect(r.x - ox, r.y - oy, r.w, r.h), changeWays[^1])
  rect(g.x + ox, g.y + oy, g.w, g.h)

template animateChanges*(how: Animation = springSmooth; body: untyped) =
  ## Every control `body` places glides to where the layout puts it when that changes -- a row
  ## added above pushes the others down smoothly, a panel that opens moves what is under it, a
  ## list sorted again goes to its new order -- the way `how` says (0.97), as SwiftUI's
  ## withAnimation and Compose's animateContentSize do. Each control is known by its place among
  ## the boxes of its scope: wrap a list's rows in `withId(key)` (their names, not their
  ## indexes) and a row keeps its own as it moves. The layout itself goes on from where they
  ## are, at once: a click lands where the control is drawn; a scroll moves them at once. With
  ## less movement asked, all at their places at once.
  ##
  ## .. code-block:: nim
  ##   animateChanges(springBouncy):
  ##     for t in tasks:                     # (sorted, filtered, added to: each row glides)
  ##       withId(t.name):
  ##         checkbox t.name, t.done
  block:
    let before = placeGlide
    changeWays.add how
    placeGlide = glideTo
    try:
      body
    finally:
      changeWays.setLen(changeWays.len - 1)
      placeGlide = before

# ---- keyframes -----------------------------------------------------------------------------------------

proc keyframeValue*(frames: openArray[tuple[ms: int; value: float]]; at: float;
                    curve = cvCubic; side = easeBoth): float =
  ## The value at `at` milliseconds of a line of keyframes -- each a time and a value, in order
  ## --, eased between each two along `curve`; before the first its value, after the last its.
  if frames.len == 0: return 0
  if at <= float(frames[0].ms): return frames[0].value
  for i in 0 ..< frames.len - 1:
    let a = frames[i]
    let b = frames[i + 1]
    if at < float(b.ms):
      let span = float(b.ms - a.ms)
      if span <= 0: return b.value
      return mix(a.value, b.value, eased((at - float(a.ms)) / span, curve, side))
  frames[^1].value

var timelines: Table[Id, tuple[t0, seen: int]]

proc keyframesAt*(id: Id; frames: openArray[tuple[ms: int; value: float]]; curve = cvCubic;
                  side = easeBoth; loop = true; playing = true): float =
  ## `keyframes` for a line of your own id (`idOf`).
  if frames.len == 0: return 0
  let now = ui.now
  let last = frames[^1].ms
  if not playing or reducedMotion() or last <= 0:
    timelines.del id
    return frames[0].value
  let s = timelines.mgetOrPut(id, (now, now))
  timelines[id].seen = now
  forget(timelines)
  var at = float(now - s.t0)
  if loop: at = at mod float(last)
  elif at >= float(last): return frames[^1].value
  wakeIn(16)
  keyframeValue(frames, at, curve, side)

template keyframes*(frames: openArray[tuple[ms: int; value: float]]; curve = cvCubic;
                    side = easeBoth; loop = true; playing = true; key = ""): float =
  ## A value along a line of keyframes -- `(ms, value)` each, in order -- played from the frame it
  ## is first asked (0.97): eased between each two along `curve`, again and again while `loop`
  ## (else it stays at the last); not `playing`, or with less movement asked, its first value
  ## and no frames asked. A bounce, a pulse, a shake: what one curve is not enough for.
  ##
  ## .. code-block:: nim
  ##   let y = keyframes([(0, 0.0), (300, -24.0), (600, 0.0), (1400, 0.0)])   # a hop, a rest
  ##   let s = keyframes([(0, 1.0), (500, 1.15), (1000, 1.0)], cvSine)        # a pulse
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  keyframesAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, frames, curve, side, loop, playing)

# ---- along a path, one shape into another (0.99.34) ---------------------------------------------------

type
  PathPosition* = tuple[x, y, angle: float]
    ## A place on a path and the way it goes there (radians, 0 to the right, growing clockwise on
    ## the screen): what a thing moving along it is drawn at, turned by `angle`.

proc pathLengths(pts: openArray[(float, float)]; closed: bool): seq[float] =
  ## (how far along the line each point is, the first at 0; closed: the way back to the first last)
  result = newSeq[float](pts.len + ord(closed and pts.len > 1))
  for i in 1 ..< pts.len:
    result[i] = result[i - 1] + hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])
  if closed and pts.len > 1:
    result[^1] = result[^2] + hypot(pts[0][0] - pts[^1][0], pts[0][1] - pts[^1][1])

proc pointAlong*(pts: openArray[(float, float)]; t: float; closed = false): PathPosition =
  ## The place `t` of the way along the line through `pts` (0 its start, 1 its end -- for a
  ## `closed` one the first point again), by its length: an even speed whatever the points'
  ## spacing. Its `angle` is the way the line goes there.
  if pts.len == 0: return (0.0, 0.0, 0.0)
  if pts.len == 1: return (pts[0][0], pts[0][1], 0.0)
  let lens = pathLengths(pts, closed)
  let total = lens[^1]
  let want = clamp(t, 0.0, 1.0) * total
  var i = 0
  while i < lens.len - 2 and lens[i + 1] < want: inc i
  let a = pts[i]
  let b = pts[(i + 1) mod pts.len]
  let span = lens[i + 1] - lens[i]
  let k = if span > 0: (want - lens[i]) / span else: 0.0
  (mix(a[0], b[0], k), mix(a[1], b[1], k), arctan2(b[1] - a[1], b[0] - a[0]))

proc resampled*(pts: openArray[(float, float)]; n: int; closed = false): seq[(float, float)] =
  ## `n` points spaced evenly along the line through `pts` (for a `closed` one round it, the first
  ## not again at the end): what two shapes of different points are brought to to be mixed.
  if pts.len == 0 or n <= 0: return
  let steps = if closed: n else: max(1, n - 1)
  for k in 0 ..< n:
    let p = pointAlong(pts, float(k) / float(steps), closed)
    result.add (p.x, p.y)

proc morphPoints*(a, b: openArray[(float, float)]; t: float; n = 0; closed = true): seq[(float, float)] =
  ## The shape `t` of the way from `a` to `b` (0 `a`, 1 `b`): both brought to `n` points along
  ## them (0: the more of their two, at least 16) and each point moved between its two. A
  ## `closed` shape is turned round to start where it is nearest the other's start, so it does not
  ## twist on its way.
  let m = if n > 0: n else: max(16, max(a.len, b.len))
  let pa = resampled(a, m, closed)
  var pb = resampled(b, m, closed)
  if pa.len == 0 or pb.len == 0: return (if t < 0.5: pa else: pb)
  if closed:
    # (the start of b turned to the point that, with all the rest in order, is nearest a's)
    var best = 0
    var bestD = Inf
    for s in 0 ..< m:
      var d = 0.0
      for k in countup(0, m - 1, max(1, m div 16)):
        let q = pb[(k + s) mod m]
        d += (q[0] - pa[k][0]) ^ 2 + (q[1] - pa[k][1]) ^ 2
      if d < bestD:
        bestD = d
        best = s
    if best != 0:
      var turned = newSeq[(float, float)](m)
      for k in 0 ..< m: turned[k] = pb[(k + best) mod m]
      pb = turned
  let k = clamp(t, 0.0, 1.0)
  result = newSeq[(float, float)](m)
  for i in 0 ..< m: result[i] = (mix(pa[i][0], pb[i][0], k), mix(pa[i][1], pb[i][1], k))

var alongs: Table[Id, tuple[t0, seen: int]]

proc alongPathAt*(id: Id; pts: openArray[(float, float)]; ms = 2000; closed = false; loop = true;
                  playing = true; curve = cvLinear; side = easeBoth): PathPosition =
  ## `alongPath` for a line of your own id (`idOf`).
  let now = ui.now
  if not playing or reducedMotion() or ms <= 0:
    alongs.del id
    return pointAlong(pts, 0.0, closed)
  let s = alongs.mgetOrPut(id, (now, now))
  alongs[id].seen = now
  forget(alongs)
  var at = float(now - s.t0) / float(ms)
  if loop: at = at - floor(at)
  elif at >= 1:
    return pointAlong(pts, 1.0, closed)
  wakeIn(16)
  pointAlong(pts, eased(at, curve, side), closed)

template alongPath*(pts: openArray[(float, float)]; ms = 2000; closed = false; loop = true;
                    playing = true; curve = cvLinear; side = easeBoth; key = ""): PathPosition =
  ## A thing moving along the line through `pts` (0.99.34): where it is now, and the way it goes
  ## there (`angle`) -- the whole line in `ms`, from the frame it is first asked, at an even speed
  ## (`curve` to slow it at its ends), again and again while `loop` (else it stays at the end).
  ## Not `playing`, or with less movement asked: its start, and no frames asked. `retroui/canvas2d`
  ## has it for a `Path2D` too.
  ##
  ## .. code-block:: nim
  ##   let p = alongPath(route, ms = 3000)
  ##   drawPlane(p.x, p.y, p.angle)
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  alongPathAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1, pts, ms, closed, loop, playing,
              curve, side)

template morphed*(a, b: openArray[(float, float)]; toB: bool; how: Animation = springSmooth;
                  n = 0; closed = true; key = ""): seq[(float, float)] =
  ## A shape on its way to `b` while `toB`, else back to `a` (0.99.34): `morphPoints` at the place
  ## an animation (`how`: a spring, `ease`) has come to -- a play button turning to pause, a
  ## heart filling, one mark becoming another.
  const at = instantiationInfo(-1, true)
  const site = at.filename & ":" & $at.line & ":" & $at.column & ":"
  morphPoints(a, b, animateAt(Id(fnv(key, static(fnv(site))) and 0x7FFFFFFF) + 1,
                              if toB: 1.0 else: 0.0, how), n, closed)
