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
## 0.99.49: neither is on until it proved itself. The same tablet had no verdict after 464 seconds:
## its screen goes to 60 Hz at rest and back to 120 under a finger, and each change of the rate began
## the trial anew; a late start had no room in its 8.3 ms, and nothing said so. What is learnt is
## kept for each rate; the first finger is measured as usual, the next with it, and that is the
## verdict; where a frame's work and its margin do not fit in a refresh the frames are begun as
## without it, and `lateWhy` says so.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[monotimes, times]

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

const
  RatesKept = 4                  # (the screen's rates whose verdicts are kept: 60 at rest, 120 under a finger)
  RunGapMs = 100                 # (frames further apart than this are not one run: a finger lifted)
  QueueSeen = 8                  # (frames looked at before a hold, and after it)
  GrewBackMost = 3               # (a queue that grows back this often in one run: not held any more)

type
  PaceAt = object                # (what was learnt at one rate, while the screen has another)
    refreshMs, least: float
    verdict: Proven
    grewBack: int

  GlassPace* = object
    ## (0.99.45) What the frames' times to the glass say of the window's queue (`glassPaceOn`).
    qs: Lags[16]                 # (the last frames' given-to-glass, ms, each given after the last hold)
    least*: float = -1.0         ## the least given-to-glass lately, ms: no frame waited before it (-1 none)
    before*: float = -1.0        ## (0.99.47) the median of the frames before the last hold, ms
    after*: float = -1.0         ## (0.99.47) ... of the 8 after it: -1 not seen yet
    heldAt, last: MonoTime
    refreshMs: float
    since: int                   # (frames since the last hold)
    heldInRun: bool              # (... and it was in this run of frames)
    grewBack: int                # (holds in a row whose queue grew back within two seconds)
    holds*: int                  ## frames held so far
    toHold*: int                 ## (0.99.49) how many refreshes the next is held: the frames waiting
    verdict*: Proven             ## (0.99.47) whether holding brings frames sooner here
    others: array[RatesKept, PaceAt]
    othersN: int

proc framesWaiting*(q, least, refreshMs: float): int =
  ## (0.99.45) How many frames waited at the window before one given to the system: its time to the
  ## glass past the least lately (none waiting), in refreshes -- three quarters of one counts.
  if refreshMs <= 0 or least < 0: 0 else: max(0, int((q - least) / refreshMs + 0.25))

proc note*(p: var GlassPace; q: float; given: MonoTime) =
  ## (0.99.45) A frame given to the system at `given` was on the glass `q` ms later.
  if given < p.heldAt or q < 0: return
  if p.last != MonoTime() and (given - p.last).inMilliseconds > RunGapMs:
    # (0.99.49: another run -- the next finger --: its queue is its own, and says nothing of a hold
    # in the one before)
    p.qs.n = 0
    p.since = 0
    p.heldInRun = false
    if p.after < 0: p.before = -1
  p.last = given
  if p.least < 0 or q < p.least: p.least = q
  p.qs.add q
  inc p.since

proc atRate(p: var GlassPace; refreshMs: float) =
  ## (0.99.49: the screen's rate changed: what was learnt at the one before put by, and what was
  ## learnt at this one taken out again -- it was learnt anew each time, and every finger changes it)
  if p.refreshMs > 0:
    let now = PaceAt(refreshMs: p.refreshMs, least: p.least, verdict: p.verdict, grewBack: p.grewBack)
    var at = -1
    for i in 0 ..< p.othersN:
      if abs(p.others[i].refreshMs - p.refreshMs) <= 0.5: at = i
    if at < 0:
      if p.othersN < RatesKept: inc p.othersN
      at = p.othersN - 1
    p.others[at] = now
  # (a rate not seen yet: the least in proportion until a frame says -- its first frames may all have
  # waited, and the least of those would hide the queue)
  let guess = if p.refreshMs > 0 and p.least >= 0: p.least * refreshMs / p.refreshMs else: -1.0
  p.refreshMs = refreshMs
  p.least = guess
  p.verdict = pvTrying
  p.grewBack = 0
  for i in 0 ..< p.othersN:
    if abs(p.others[i].refreshMs - refreshMs) <= 0.5:
      p.least = p.others[i].least
      p.verdict = p.others[i].verdict
      p.grewBack = p.others[i].grewBack
  p.qs.n = 0
  p.since = 0
  p.before = -1
  p.after = -1
  p.heldInRun = false

proc due*(p: var GlassPace; refreshMs: float): bool =
  ## (0.99.45) Whether the next frame is held, `toHold` refreshes: the last 8 had each others waiting.
  ## (0.99.49: all that wait at once -- the glass has them to show meanwhile.) (0.99.47) After a hold
  ## 8 frames are looked at first: their median no lower than the median before it by a quarter of
  ## a refresh, or the queue back within two seconds three times in one run, and none is held any more
  ## at this rate (`verdict` pvGivenUp).
  if refreshMs <= 0: return false
  if abs(refreshMs - p.refreshMs) > 0.5:
    p.atRate(refreshMs)
    return false
  if p.verdict == pvGivenUp: return false
  if p.holds > 0 and p.before >= 0 and p.after < 0:
    if p.qs.n < QueueSeen: return false
    p.after = p.qs.median
    if p.after > p.before - refreshMs * 0.25:
      p.verdict = pvGivenUp
      return false
    p.verdict = pvKept
  if p.qs.n < QueueSeen: return false
  var m = float(high(int32))
  for k in 1 .. QueueSeen: m = min(m, float(p.qs.a[(p.qs.n - k) mod p.qs.a.len]))
  p.toHold = min(3, framesWaiting(m, p.least, refreshMs))
  if p.toHold == 0: return false
  if p.heldInRun and p.after >= 0:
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
  p.last = at
  p.heldInRun = true
  inc p.holds

# ---- a finger's frames begun late -------------------------------------------------------------------

const
  Tried = 24                     # (inputs timed to the glass each way: a fifth of a second of a drag)
  LateMost = 6                   # (frames a refresh late while it is tried: given up without waiting for more)

type
  LateWhy* = enum
    ## (0.99.49) Why a finger's frames are begun late, or are not.
    lwNoGlass      ## the system does not say when a frame is on the glass: nothing to prove it by
    lwNoRoom       ## a frame's work and its margin do not fit in a refresh
    lwMeasuring    ## measured as usual first
    lwTrying       ## now with it
    lwSooner       ## proven: on
    lwNoSooner     ## proven to bring nothing: off

  LateAt = object                # (what was learnt at one rate)
    refreshMs: float
    spans: Lags[48]              # (from a frame's own refresh to the glass, ms, begun as usual)
    withIt, without: Lags[48]    # (inputs' times to the glass, ms, both ways)
    late: int                    # (frames a refresh late while it was tried)
    verdict: Proven

  LateStart* = object
    ## (0.99.28) A finger's frames begun just before a refresh: how long before, and whether it helps.
    costs: array[32, int32]      # (the last frames that moved: their work, us)
    costN: int
    marginUs: int = 4000         # (the room left for the GPU and the system: grown as frames miss)
    frames: int                  # (this finger's frames so far)
    presses: int
    late: bool                   # (this finger's frames are begun late)
    resting: bool                # (... not until it lifts: one was not on time)
    glass: bool                  # (the system says when a frame is on the glass)
    ats: array[RatesKept, LateAt]
    atN, cur: int
    asked*: bool                 ## (0.99.49) asked for by its own name (`setLateStart`): used where
                                 ## nothing can prove it, too
    held*: int                   ## frames begun late so far
    missed*: int                 ## ... of them, those a refresh later on the glass than they were for

proc verdict*(s: LateStart): Proven = s.ats[s.cur].verdict
  ## (0.99.47) Whether a finger's frames are on the glass sooner with it, at the screen's rate now.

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

proc roomUs*(s: LateStart): int = int(s.ats[s.cur].refreshMs * 750)
  ## (0.99.49) The longest lead a refresh leaves room for (three quarters of it), us; 0 its length
  ## not known yet.

proc fits(s: LateStart): bool = s.roomUs == 0 or s.leadUs < s.roomUs

proc atRate(s: var LateStart; refreshMs: float) =
  ## (0.99.49: the screen's rate now: what was learnt at each is kept)
  if refreshMs <= 0 or abs(s.ats[s.cur].refreshMs - refreshMs) <= 0.5: return
  for i in 0 ..< s.atN:
    if abs(s.ats[i].refreshMs - refreshMs) <= 0.5:
      s.cur = i
      return
  if s.atN < RatesKept: inc s.atN
  s.cur = s.atN - 1
  s.ats[s.cur] = LateAt(refreshMs: refreshMs)
  # (a short refresh leaves less: 2.5 ms at 120 Hz, not the 4 of 60)
  if s.missed == 0: s.marginUs = min(s.marginUs, int(refreshMs * 300))

proc pressed*(s: var LateStart; glassTold: bool; refreshMs = 0.0) =
  ## A finger came down: whether its frames are begun late. (0.99.49) None until it proved itself:
  ## the first fingers' as usual, `Tried` inputs timed to the glass, the next one's late until as many
  ## are, then the verdict: all but one finger in sixteen while it is kept -- what it is without stays
  ## known --, none once given up. Where the system does not say when a frame is on the glass
  ## (`glassTold` false) only when it was asked for by its own name.
  s.atRate(refreshMs)
  s.glass = glassTold
  inc s.presses
  s.frames = 0
  s.resting = false
  template at: untyped = s.ats[s.cur]
  s.late = s.fits and (case at.verdict
                       of pvTrying: (if glassTold: at.without.held >= Tried else: s.asked)
                       of pvKept: s.presses mod 16 != 0
                       of pvGivenUp: false)

proc lateWhy*(s: LateStart): LateWhy =
  ## (0.99.49) Why this finger's frames are begun late, or as usual.
  template at: untyped = s.ats[s.cur]
  if at.verdict == pvGivenUp: lwNoSooner
  elif not s.fits: lwNoRoom
  elif at.verdict == pvKept: lwSooner
  elif not s.glass: lwNoGlass
  elif at.without.held < Tried: lwMeasuring
  else: lwTrying

proc now*(s: LateStart): bool = s.late and not s.resting and s.fits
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
  ## (0.99.47) Tried anew, at every rate.
  let ms = s.ats[s.cur].refreshMs
  s.atN = 0
  s.cur = 0
  s.ats[0] = LateAt()
  s.atRate(ms)

proc onGlass*(s: var LateStart; inputMs, spanMs, refreshMs: float; late: bool) =
  ## A finger's frame was on the glass: `inputMs` after its input, `spanMs` after the refresh it was
  ## begun at (or after). One begun late that came a refresh later than others do: the margin grown,
  ## and this finger's next frames begun as usual (the queue it left goes as the finger lifts).
  s.atRate(refreshMs)
  template at: untyped = s.ats[s.cur]
  inc s.frames
  if s.frames <= 3: return             # (a press's own frames: begun at once either way)
  if not late:
    if s.late: return                  # (after one that missed: neither way's)
    at.spans.add spanMs
    at.without.add inputMs
  else:
    at.withIt.add inputMs
    if at.spans.held >= 8 and spanMs > at.spans.median + refreshMs * 0.5:
      s.missedOne()
      s.resting = true
      inc at.late
      # (late once and again, or the margin those take leaves no room: it is not for this screen)
      if at.verdict == pvTrying and (at.late >= LateMost or not s.fits): at.verdict = pvGivenUp
    else: s.marginUs = max(1000, s.marginUs - 10)
  if at.verdict != pvGivenUp and at.withIt.held >= Tried and at.without.held >= Tried:
    at.verdict = if at.withIt.median < at.without.median - 0.5: pvKept else: pvGivenUp

proc times*(s: LateStart): tuple[withIt, without: float] =
  ## (0.99.47) The medians of the last 48 inputs' times to the glass, both ways, at the screen's rate
  ## now, ms (-1 none yet).
  (s.ats[s.cur].withIt.median, s.ats[s.cur].without.median)
