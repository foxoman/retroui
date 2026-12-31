## Who draws faster here (0.99.60): in the automatic mode the kit draws with the graphics card where there is a real one.
## A real one can be slow all the same -- an old laptop's, a virtual machine's, a driver that waits --, and frames that
## move then come at 15 a second where the processor would show 60. This watches the frames that move: when the screen
## gets them late for long, and the time goes into showing them and not into the app's own work, the processor draws
## the next ones, and whichever was faster stays. Nothing is drawn to measure: the frames are the app's own.
##
## The arithmetic alone (`retroui/gfx` and `retroui/core` act on it), so it can be tested without a screen.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/algorithm

type
  PacePhase* = enum
    ppWatching = "watching"          ## the card draws, its frames are watched
    ppTrying = "trying the processor"
    ppSettled = "settled"            ## tried once: no more this run
  PaceAct* = enum
    paNothing, paTryCpu, paKeepCpu, paBackToGpu
  PaceWatch* = object
    phase*: PacePhase
    gpuMs*, cpuMs*: float            ## the middle one of each one's frames, once known (ms)
    n, skip: int
    slow: int                        # (of the last `n`: late, and by the showing)
    gaps: array[90, float32]

const
  WatchFrames = 90                   ## (moving frames looked at together: a second and a half at 60 Hz)
  TryFrames = 45
  LateBy = 2.4                       ## (late: more than so many of the screen's refreshes after the one before)

proc middle(w: PaceWatch; n: int): float =
  var g: seq[float32]
  for i in 0 ..< n: g.add w.gaps[i]
  g.sort()
  if g.len == 0: 0.0 else: float(g[g.len div 2])

proc note*(w: var PaceWatch; gapMs, showMs, turnMs: float): PaceAct =
  ## One moving frame: `gapMs` since the one before it, `showMs` of them in showing it (drawing and waiting for the
  ## card), `turnMs` the screen's refresh. What to do now: nothing, nearly always.
  if w.phase == ppSettled or gapMs <= 0 or turnMs <= 0: return
  if gapMs > 400:                    # (nobody waits so long for a card: the window was covered, the machine asleep)
    w.n = 0
    w.slow = 0
    return
  if w.skip > 0:                     # (the first ones after a change: everything is made anew)
    dec w.skip
    return
  let most = if w.phase == ppWatching: WatchFrames else: TryFrames
  w.gaps[w.n] = float32(gapMs)
  if gapMs > turnMs * LateBy and showMs >= gapMs * 0.6: inc w.slow
  inc w.n
  if w.n < most: return
  let mid = w.middle(most)
  let slow = w.slow
  w.n = 0
  w.slow = 0
  if w.phase == ppWatching:
    if slow * 5 < most * 4: return   # (not four in five of them: a busy moment, not a slow card)
    w.gpuMs = mid
    w.phase = ppTrying
    w.skip = 6
    return paTryCpu
  w.cpuMs = mid
  w.phase = ppSettled
  if w.cpuMs < w.gpuMs * 0.7: paKeepCpu else: paBackToGpu
