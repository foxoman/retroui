## When a frame is begun and how many wait for the screen (0.99.47: core's own before, 0.99.28 and
## 0.99.45), as plain values: nothing here reads a clock or a screen, so tests/test_v09947.nim runs
## them against screens it makes up.
##
## Two ways, each on its own (`setLateStart`, `setGlassPace`; `setLowLatency` asks for both):
##
## - `LateStart`: a finger's frames begun just before the refresh they are for, their input the
##   newest;
## - `GlassPace`: the window's queue kept to one frame, by when each was on the glass.
##
## Each proves itself. On Ramsa TV's tablet (120 Hz, Vulkan, no FIFO_LATEST_READY) both on took a
## finger 42.7 ms to the glass where 24.6 without: a frame begun late ended after the system had
## taken the refresh's picture, waited a whole refresh, and every frame after it waited too. So:
## a late frame is on time only when the *glass* says so, the finger's other frames go on as usual
## once one was not, and what brings nothing sooner is given up, the report saying so.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/monotimes

type
  Proven* = enum
    ## What the glass said of a way of showing frames sooner.
    pvTrying       ## not enough seen yet (or the system does not say when a frame is on the glass)
    pvKept         ## sooner with it
    pvGivenUp      ## no sooner with it: not used any more here

  Lags[N: static int] = object
    a: array[N, float32]
    n: int

proc add[N](l: var Lags[N]; v: float) =
  l.a[l.n mod N] = float32(v)
  inc l.n

proc held[N](l: Lags[N]): int = min(l.n, N)

proc median[N](l: Lags[N]): float =
  let n = l.held
  if n == 0: return -1
  var b = l.a
  for i in 1 ..< n:                      # (insertion: 48 at most)
    let v = b[i]
    var j = i - 1
    while j >= 0 and b[j] > v:
      b[j + 1] = b[j]
      dec j
    b[j + 1] = v
  float(b[n div 2])

# ---- the window's queue -----------------------------------------------------------------------------
#
# A window whose images queue keeps a queue once one grew: a frame begun each refresh, one shown each
# refresh. What the system says of each frame's light (its time from given to the glass) shows it:
# past the least lately by a refresh, another frame waited before it. Eight in a row so: the next
# frame held a refresh, and the queue is one shorter.

type GlassPace* = object
  ## (0.99.45) What the frames' times to the glass say of the window's queue (`glassPaceOn`).
  qs: Lags[16]                   # (the last frames' given-to-glass, ms, each given after the last hold)
  least*: float = -1.0           ## the least given-to-glass lately, ms: no frame waited before it (-1 none)
  before*: float = -1.0          ## (0.99.47) the median of the 16 frames before the last hold, ms
  after*: float = -1.0           ## (0.99.47) ... of the 16 after it: -1 not seen yet
  heldAt: MonoTime
  refreshMs: float
  since: int                     # (frames since the last hold)
  grewBack: int                  # (holds in a row whose queue grew back within two seconds)
  holds*: int                    ## frames held a refresh so far
  verdict*: Proven               ## (0.99.47) whether holding brings frames sooner here

const GrewBackMost = 3           # (a queue that grows back this often: not held any more)

proc framesWaiting*(q, least, refreshMs: float): int =
  ## (0.99.45) How many frames waited at the window before one given to the system: its time to the
  ## glass past the least lately (none waiting), in refreshes -- three quarters of one counts.
  if refreshMs <= 0 or least < 0: 0 else: max(0, int((q - least) / refreshMs + 0.25))

proc note*(p: var GlassPace; q: float; given: MonoTime) =
  ## (0.99.45) A frame given to the system at `given` was on the glass `q` ms later.
  if given < p.heldAt or q < 0: return
  if p.least < 0 or q < p.least: p.least = q
  p.qs.add q
  inc p.since

proc due*(p: var GlassPace; refreshMs: float): bool =
  ## (0.99.45) Whether the next frame is held a refresh: the last 8 had each another waiting.
  ## (0.99.47) After a hold 16 frames are looked at first: their median no lower than the median
  ## before it by a quarter of a refresh, or the queue back within two seconds three times in a
  ## row, and none is held any more (`verdict` pvGivenUp) until the screen's rate changes.
  if refreshMs <= 0: return false
  if abs(refreshMs - p.refreshMs) > 0.5:
    p = GlassPace(refreshMs: refreshMs, holds: p.holds)   # (another rate: learnt anew)
    return false
  if p.verdict == pvGivenUp: return false
  if p.holds > 0 and p.before >= 0 and p.after < 0:
    if p.qs.n < 16: return false
    p.after = p.qs.median
    if p.after > p.before - refreshMs * 0.25:
      p.verdict = pvGivenUp
      return false
    p.verdict = pvKept
  if p.qs.n < 8: return false
  var m = float(high(int32))
  for k in 1 .. 8: m = min(m, float(p.qs.a[(p.qs.n - k) mod 16]))
  if framesWaiting(m, p.least, refreshMs) == 0: return false
  if p.after >= 0:
    if float(p.since) * refreshMs < 2000: inc p.grewBack
    else: p.grewBack = 0
    if p.grewBack >= GrewBackMost:
      p.verdict = pvGivenUp
      return false
  true

proc held*(p: var GlassPace; at: MonoTime) =
  ## (0.99.45) The frame was held a refresh at `at`: the frames given after it counted alone.
  p.before = p.qs.median
  p.after = -1
  p.qs.n = 0
  p.since = 0
  p.heldAt = at
  inc p.holds

# ---- a finger's frames begun late -------------------------------------------------------------------

type LateStart* = object
  ## (0.99.28) A finger's frames begun just before a refresh: how long before, and whether it helps.
  costs: array[32, int32]        # (the last frames that moved: their work, us)
  costN: int
  marginUs: int = 4000           # (the room left for the GPU and the system: grown as frames miss)
  frames: int                    # (this finger's frames so far)
  presses: int
  late: bool                     # (this finger's frames are begun late)
  resting: bool                  # (... not until it lifts: one was not on time)
  heldThen: int                  # (`held` as it came down)
  barren: int                    # (fingers in a row with no room for a late frame: its lead too long)
  refreshMs: float
  spans: Lags[48]                # (from a frame's own refresh to the glass, ms, begun as usual)
  withIt, without: Lags[48]      # (inputs' times to the glass, ms, both ways)
  held*: int                     ## frames begun late so far
  missed*: int                   ## ... of them, those a refresh later on the glass than they were for
  verdict*: Proven               ## (0.99.47) whether a finger's frames are on the glass sooner with it

proc costUs*(s: LateStart; pct: int): int =
  ## What the app's frames that moved took lately, us: their `pct` percentile (of the last 32; 0
  ## none yet).
  let n = min(s.costN, s.costs.len)
  if n == 0: return 0
  var a = s.costs
  for i in 1 ..< n:                      # (insertion: 32 at most)
    let v = a[i]
    var j = i - 1
    while j >= 0 and a[j] > v:
      a[j + 1] = a[j]
      dec j
    a[j + 1] = v
  int(a[clamp(n * pct div 100, 0, n - 1)])

proc cost*(s: var LateStart; us: int64) =
  ## A frame that moved took `us` of the app's own work.
  s.costs[s.costN mod s.costs.len] = int32(min(us, int64(high(int32))))
  inc s.costN

proc leadUs*(s: LateStart): int = s.costUs(90) + s.marginUs
  ## How long before a refresh a frame begun late begins: its work lately and the margin.

proc pressed*(s: var LateStart; glassTold: bool) =
  ## A finger came down: whether its frames are begun late. (0.99.47: every other finger's, while
  ## it is tried -- where the system says when a frame is on the glass, `glassTold` --, none once
  ## given up, all but one in sixteen while it is kept: what it is without stays known.)
  if s.late and s.frames >= 8:
    if s.held == s.heldThen: inc s.barren else: s.barren = 0
    if s.barren >= 8: s.verdict = pvGivenUp      # (its lead longer than the refresh leaves)
  inc s.presses
  s.heldThen = s.held
  s.frames = 0
  s.resting = false
  s.late = case s.verdict
           of pvTrying: not glassTold or s.presses mod 2 == 0
           of pvKept: s.presses mod 16 != 0
           of pvGivenUp: false

proc now*(s: LateStart): bool = s.late and not s.resting
  ## Whether the finger's next frame is begun late.

proc missedOne(s: var LateStart) =
  inc s.missed
  s.marginUs = min(12_000, s.marginUs + 1000)

proc workEnded*(s: var LateStart; afterDueNs: int64; glassTold: bool) =
  ## A frame begun late: its work ended this long after the refresh it was for (below 0: before it).
  ## Only the glass can say it was on time; where it cannot, this is what the margin goes by.
  inc s.held
  if afterDueNs > 0:
    s.missedOne()
    s.resting = true
  elif not glassTold: s.marginUs = max(1000, s.marginUs - 50)

proc again*(s: var LateStart) =
  ## (0.99.47) Tried anew: the screen's rate changed.
  s.verdict = pvTrying
  s.withIt.n = 0
  s.without.n = 0
  s.spans.n = 0
  s.barren = 0

proc onGlass*(s: var LateStart; inputMs, spanMs, refreshMs: float; late: bool) =
  ## A finger's frame was on the glass: `inputMs` after its input, `spanMs` after the refresh it was
  ## begun at (or after). One begun late that came a refresh later than others do: the margin grown,
  ## and this finger's next frames begun as usual (the queue it left goes as the finger lifts).
  if abs(refreshMs - s.refreshMs) > 0.5:       # (another rate: tried anew)
    s.again()
    s.refreshMs = refreshMs
  inc s.frames
  if s.frames <= 3: return             # (a press's own frames: begun at once either way)
  if not late:
    if s.late: return                  # (after one that missed: neither way's)
    s.spans.add spanMs
    s.without.add inputMs
  else:
    s.withIt.add inputMs
    if s.spans.held >= 8 and spanMs > s.spans.median + refreshMs * 0.5:
      s.missedOne()
      s.resting = true
    else: s.marginUs = max(1000, s.marginUs - 10)
  if s.withIt.held >= 48 and s.without.held >= 48:
    s.verdict = if s.withIt.median < s.without.median - 0.5: pvKept else: pvGivenUp

proc times*(s: LateStart): tuple[withIt, without: float] =
  ## (0.99.47) The medians of the last 48 inputs' times to the glass, both ways, ms (-1 none yet).
  (s.withIt.median, s.without.median)
