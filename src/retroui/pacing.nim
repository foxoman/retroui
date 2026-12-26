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
## 0.99.51: a trial ends. Every start began it anew, and on that tablet each finger of it was a refresh late:
## three late frames and none on time end it, and six fingers with what was seen by then. The verdicts are kept
## between starts (`verdictsText`, `verdictsFrom`: core.nim, two weeks).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[monotimes, times, strutils, parseutils]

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
  LateAll = 3                    # (0.99.51: ... these, when none begun late was on time)
  FingersMost = 6                # (0.99.51: fingers each way: then what was seen decides)
  FewSeen = 8                    # (0.99.51: ... these inputs each way at least; fewer: not for these fingers)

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
    fingers, usual: int          # (fingers begun late while it was tried, and as usual before)
    kept: tuple[withIt, without: float32]   # (the medians an earlier start found; 0: none)
    verdict: Proven

  RateLags* = object
    ## (0.99.51) What was found at one of the screen's rates (`rates`).
    hz*: float                   ## the rate
    withIt*, without*: float     ## a finger's input to the glass, ms, begun late and as usual (-1: not known)
    verdict*: Proven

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
  # (a short refresh leaves less: 2.5 ms at 120 Hz, not the 4 of 60. 0.99.51: a margin grown at another rate says
  # nothing of this one: a trial that began with it had no room left, or gave up the sooner)
  s.marginUs = min((if s.missed == 0: s.marginUs else: 4000), int(refreshMs * 300))

proc enoughUsual(a: LateAt): bool =
  ## (measured as usual: long enough, or by as many fingers as it is waited for)
  a.without.held >= Tried or (a.usual >= FingersMost and a.without.held >= FewSeen)

proc judge(s: var LateStart) =
  template at: untyped = s.ats[s.cur]
  at.verdict = if at.withIt.median < at.without.median - 0.5: pvKept else: pvGivenUp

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
  if at.verdict == pvTrying and glassTold and s.fits:
    # (0.99.51: taps and short flicks give a few inputs each: a finger too many, and it goes by those)
    if at.fingers >= FingersMost:
      if min(at.withIt.held, at.without.held) >= FewSeen: s.judge()
      else: at.verdict = pvGivenUp
    elif at.enoughUsual: inc at.fingers
    else: inc at.usual
  s.late = s.fits and (case at.verdict
                       of pvTrying: (if glassTold: at.fingers > 0 else: s.asked)
                       of pvKept: s.presses mod 16 != 0
                       of pvGivenUp: false)

proc lateWhy*(s: LateStart): LateWhy =
  ## (0.99.49) Why this finger's frames are begun late, or as usual.
  template at: untyped = s.ats[s.cur]
  if at.verdict == pvGivenUp: lwNoSooner
  elif not s.fits: lwNoRoom
  elif at.verdict == pvKept: lwSooner
  elif not s.glass: lwNoGlass
  elif at.fingers == 0: lwMeasuring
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
      if at.verdict == pvTrying and (at.late >= LateMost or not s.fits or
                                     (at.late >= LateAll and at.withIt.held == at.late)): at.verdict = pvGivenUp
    else: s.marginUs = max(1000, s.marginUs - 10)
  if at.verdict != pvGivenUp and at.withIt.held >= Tried and at.without.held >= Tried: s.judge()

proc lags(a: LateAt): RateLags =
  result = RateLags(hz: (if a.refreshMs > 0: 1000 / a.refreshMs else: 0.0), withIt: a.withIt.median,
                    without: a.without.median, verdict: a.verdict)
  # (what an earlier start found, until this one has seen some)
  if a.withIt.held < FewSeen and a.kept.withIt > 0: result.withIt = float(a.kept.withIt)
  if a.without.held < FewSeen and a.kept.without > 0: result.without = float(a.kept.without)

proc times*(s: LateStart): tuple[withIt, without: float] =
  ## (0.99.47) The medians of the last 48 inputs' times to the glass, both ways, at the screen's rate
  ## now, ms (-1 none yet).
  let l = s.ats[s.cur].lags
  (l.withIt, l.without)

iterator rates*(s: LateStart): RateLags =
  ## (0.99.51) What was found at each of the screen's rates seen: medians that mix 60 Hz and 120 say nothing of
  ## either.
  for i in 0 ..< max(s.atN, ord(s.ats[0].refreshMs > 0)):
    if s.ats[i].refreshMs > 0: yield s.ats[i].lags

# ---- kept between starts (0.99.51) ------------------------------------------------------------------
#
# Each verdict a line: "late 8.33 kept 21.4 29.8", "glass 8.33 given 17.2".

proc word(p: Proven): string = (if p == pvKept: "kept" else: "given")

proc verdictsText*(late: LateStart; glass: GlassPace): string =
  ## (0.99.51) The verdicts reached so far, both ways, a line for each of the screen's rates; none reached: "".
  for i in 0 ..< late.ats.len:
    let a = late.ats[i]
    if a.refreshMs > 0 and a.verdict != pvTrying:
      let l = a.lags
      result.add "late " & formatFloat(a.refreshMs, ffDecimal, 3) & " " & word(a.verdict) & " " &
                 formatFloat(l.withIt, ffDecimal, 1) & " " & formatFloat(l.without, ffDecimal, 1) & "\n"
  if glass.refreshMs > 0 and glass.verdict != pvTrying:
    result.add "glass " & formatFloat(glass.refreshMs, ffDecimal, 3) & " " & word(glass.verdict) & " " &
               formatFloat(glass.least, ffDecimal, 1) & "\n"
  for i in 0 ..< glass.othersN:
    let o = glass.others[i]
    if o.verdict != pvTrying and abs(o.refreshMs - glass.refreshMs) > 0.5:
      result.add "glass " & formatFloat(o.refreshMs, ffDecimal, 3) & " " & word(o.verdict) & " " &
                 formatFloat(o.least, ffDecimal, 1) & "\n"

proc verdictsFrom*(late: var LateStart; glass: var GlassPace; text: string): int {.discardable.} =
  ## (0.99.51) Takes in what `verdictsText` gave in an earlier start, for the rates not judged in this one;
  ## how many it took. A line it cannot read is passed over.
  proc num(s: string; v: var float): bool = parseFloat(s, v) == s.len and s.len > 0 and v == v and abs(v) < 10_000
  for line in text.splitLines:
    let p = line.splitWhitespace
    var ms, a, b = 0.0
    if p.len < 4 or not num(p[1], ms) or ms < 2 or ms > 100 or p[2] notin ["kept", "given"]: continue
    let verdict = if p[2] == "kept": pvKept else: pvGivenUp
    if p[0] == "late" and p.len == 5 and num(p[3], a) and num(p[4], b):
      var at = -1
      for i in 0 ..< late.atN:
        if abs(late.ats[i].refreshMs - ms) <= 0.5: at = i
      if at < 0:
        if late.atN >= RatesKept: continue
        at = late.atN
        inc late.atN
        late.ats[at] = LateAt(refreshMs: ms)
      if late.ats[at].verdict != pvTrying: continue
      late.ats[at].verdict = verdict
      late.ats[at].kept = (float32(a), float32(b))
      inc result
    elif p[0] == "glass" and p.len == 4 and num(p[3], a):
      if abs(glass.refreshMs - ms) <= 0.5:
        if glass.verdict == pvTrying:
          glass.verdict = verdict
          inc result
        continue
      var at = -1
      for i in 0 ..< glass.othersN:
        if abs(glass.others[i].refreshMs - ms) <= 0.5: at = i
      if at < 0:
        if glass.othersN >= RatesKept: continue
        at = glass.othersN
        inc glass.othersN
        glass.others[at] = PaceAt(refreshMs: ms, least: a, verdict: verdict)
        inc result
