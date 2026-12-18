## Frosted glass's cheaper form (0.99.3, R3): `cheapGlass` -- or, by itself, where blurring costs
## much (`blurCostly`: the CPU slow at it, the GPU reading its frame back) -- draws the tint alone,
## solid, in the glass's place; blurred otherwise.

import retroui
import harness

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

fakeDriver()
startApp("Glass", W, H)
let pane = rect(100, 100, 200, 120)
view = proc () =
  for i in 0 ..< 20: fill(rect(i * 32, 0, 16, H), color(250, 20, 20))
  backdropBlur(pane, 12, color(255, 255, 255, 120))

proc uniform(): bool =
  let c = px(pane.x + 10, pane.y + 10)
  for y in pane.y + 4 ..< pane.y + pane.h - 4:
    for x in pane.x + 4 ..< pane.x + pane.w - 4:
      if px(x, y) != c: return false
  true

run(3)
check not uniform(), "blurred: the stripes under it show through"
cheapGlass = true
run(3)
check uniform() and px(pane.x + 10, pane.y + 10) == 0xFFFFFF'u32, "cheaper form: the tint alone, solid"
cheapGlass = false
run(3)
check not uniform(), "blurred again"
# (0.99.34: what the CPU's blur costs is timed: under the sanitizers, on a runner busy with three
# other tests, even a small pane's is costly -- the machine's speed, not the code's)
# (0.99.37: its speed taken over a dozen blurs, not the first ones -- a cold first blur, on a runner
# busy with other tests, made the pane costly on CI's 32-bit run)
var shift = 0
view = proc () =
  for i in 0 ..< 20: fill(rect(i * 32 + shift, 0, 16, H), color(250, 20, 20))
  backdropBlur(pane, 12, color(255, 255, 255, 120))
for i in 0 ..< 12:
  shift = (shift + 1) mod 32                 # (what is under it changed: blurred again)
  run(1)
when defined(retroSanitized): echo "  (not costly: not asked under the sanitizers -- timed)"
elif sizeof(int) == 4: echo "  (not costly: not asked of a 32-bit build -- timed)"
else: check not blurCostly(pane), "a small pane on this machine's CPU: not costly"
echo "test_cheapglass: ", passed, " checks passed"
