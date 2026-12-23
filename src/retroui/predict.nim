## Where a finger will be (0.99.26): from the last places the system says it was, each with its
## own time (`Event.moveUs`), the place a little ahead -- a frame shown a refresh or two after it is
## drawn shows the finger where it is then, not where it was. A straight line fitted to the last
## 32 ms of the finger's way (least squares), only while it keeps on that way: none once it turns
## back or slows hard, none when its last place is old (it stopped), never more than 16 ms past
## its last place nor 64 pixels. The kit's lead of content a finger drags comes from it where the
## system gives its times (`fingerAheadPx`; since 0.97 from the finger's speed as the frames took
## it); the finger's own place stays `ui.mx`, `ui.my` -- a stroke, a drag, a slider have it as it
## was (RETRO_TOUCH_PREDICT=0 or `setTouchPrediction(false)`: the lead as before).
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

from std/math import sqrt

type
  FingerTrail* = object
    ## The finger's last places, each with its time (microseconds of the monotonic clock).
    t: array[8, int64]
    x, y: array[8, float32]
    n: int

const
  TrailUs = 32_000'i64        # (the way fitted: its last 32 ms)
  LongTrailUs = 56_000'i64    # (... or its last three places, on a screen that says 60 of them a second: 0.99.47)
  StaleUs = 24_000'i64        # (a last place older than this: the finger stopped)
  MostAheadUs = 16_000'i64    # (never further past the last place than this)
  MostPixels = 64.0           # (... nor this far)

proc clear*(f: var FingerTrail) = f.n = 0
  ## Forgets the places (a finger down, a finger up).

proc add*(f: var FingerTrail; us: int64; x, y: float) =
  ## A place the finger was at, at `us`; one no later than the last replaces it (the same moment).
  if f.n > 0 and us <= f.t[(f.n - 1) mod f.t.len]:
    let i = (f.n - 1) mod f.t.len
    f.x[i] = float32(x)
    f.y[i] = float32(y)
    return
  let i = f.n mod f.t.len
  f.t[i] = us
  f.x[i] = float32(x)
  f.y[i] = float32(y)
  inc f.n

proc predict*(f: FingerTrail; nowUs, aheadUs: int64): tuple[ok: bool; x, y: float] =
  ## Where the finger will be `aheadUs` after `nowUs`: ok false where it cannot be said -- fewer
  ## than three places in the last 56 ms, the last one older than 24 ms, the finger turning back or
  ## slowing to a third. (0.99.47: three places in 32 ms were asked for; a touch screen read 60 times
  ## a second gives two, and nothing was ever ahead on one.)
  let m = min(f.n, f.t.len)
  if m < 3: return
  let last = (f.n - 1) mod f.t.len
  let t1 = f.t[last]
  if nowUs - t1 > StaleUs: return
  # (the places of the last 32 ms, newest first)
  var st, sx, sy, stt, stx, sty: float
  var k = 0
  for j in 0 ..< m:
    let i = (f.n - 1 - j) mod f.t.len
    let dt = float(f.t[i] - t1)            # (<= 0: before the last)
    if -dt > float(LongTrailUs) or (k >= 3 and -dt > float(TrailUs)): break
    st += dt
    sx += f.x[i]
    sy += f.y[i]
    stt += dt * dt
    stx += dt * f.x[i]
    sty += dt * f.y[i]
    inc k
  if k < 3: return
  let n = float(k)
  let den = n * stt - st * st
  if den <= 0: return
  let vx = (n * stx - st * sx) / den       # (pixels a microsecond)
  let vy = (n * sty - st * sy) / den
  # (its last step: the same way, not a third as fast)
  let prev = (f.n - 2) mod f.t.len
  let lt = float(t1 - f.t[prev])
  if lt <= 0: return
  let lx = (f.x[last] - f.x[prev]) / lt
  let ly = (f.y[last] - f.y[prev]) / lt
  if lx * vx + ly * vy <= 0: return
  if lx * lx + ly * ly < (vx * vx + vy * vy) / 9: return
  let ahead = float(clamp(nowUs + aheadUs - t1, 0'i64, MostAheadUs))
  var dx = vx * ahead
  var dy = vy * ahead
  let d = dx * dx + dy * dy
  if d > MostPixels * MostPixels:
    let s = MostPixels / sqrt(d)
    dx *= s
    dy *= s
  (true, float(f.x[last]) + dx, float(f.y[last]) + dy)

when isMainModule:
  # (a self-check: a finger at 1 px a ms predicted 8 ms on; one that stopped, or turned, not)
  var f: FingerTrail
  for i in 0 .. 4: f.add(int64(i) * 8000, float(i * 8), 100)
  let p = f.predict(32_000, 8_000)
  doAssert p.ok and abs(p.x - 40) < 0.5 and abs(p.y - 100) < 0.01, $p
  doAssert not f.predict(32_000 + 30_000, 8_000).ok
  f.add(40_000, 20, 100)
  doAssert not f.predict(40_000, 8_000).ok
  var slow: FingerTrail                   # (a screen read 60 times a second)
  for i in 0 .. 4: slow.add(int64(i) * 16_667, float(i * 16), 100)
  doAssert slow.predict(66_668, 8_000).ok
  echo "predict ok"
