## 0.99.30's checks: Windows' glass times read from DXGI's frame statistics (dxgiglass.h, with a
## swapchain of the test's own -- tests/dxgiglass_check.c), on Nim's clock as Windows has it.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

{.compile: "dxgiglass_check.c".}

proc dgReset() {.importc: "dg_reset", cdecl.}
proc dgFreq(f: int64) {.importc: "dg_freq", cdecl.}
proc dgPresent() {.importc: "dg_present", cdecl.}
proc dgShown(n: cuint; qpc: int64) {.importc: "dg_shown", cdecl.}
proc dgGlass(id: int64): int64 {.importc: "dg_glass", cdecl.}
proc dgGiven(): int64 {.importc: "dg_given", cdecl.}

var failed = 0
proc check(ok: bool; what: string) =
  echo (if ok: "  ok   " else: "  FAIL "), what
  if not ok: inc failed

block glass:
  dgReset()
  dgPresent()
  check(dgGiven() == 1, "a frame given: its present count, 1")
  check(dgGlass(1) == -2, "not shown yet, nothing told: not yet (-2)")
  dgShown(1, 5000)
  check(dgGlass(1) == 500_000, "shown at the counter's 5000, 10 MHz: 500000 ns -- " & $dgGlass(1))
  for i in 2 .. 4: dgPresent()
  dgShown(4, 9000)
  check(dgGlass(4) == 900_000, "the fourth on the glass at 900000 ns")
  check(dgGlass(2) == -1 and dgGlass(3) == -1,
        "the two between, shown between two reads (or not shown): never known (-1)")
  check(dgGlass(1) == 500_000, "the first still known")
  for i in 5 .. 64: dgPresent()
  check(dgGlass(64) == -2, "the newest given, not shown yet: not yet")
  check(dgGlass(5) == -1, "given 59 frames ago and never told: never known")
  check(dgGlass(0) == -1 and dgGlass(-3) == -1, "no frame: never")

block clock:
  # (Nim's MonoTime on Windows: the counter times 10^9 div its frequency, whole numbers -- the
  # glass times on the same clock as the inputs')
  dgReset()
  dgFreq(3_579_545)
  dgPresent()
  dgShown(1, 1000)
  check(dgGlass(1) == 279_000, "a 3.58 MHz counter: 279 ns a tick, as Nim counts -- " & $dgGlass(1))
  dgFreq(10_000_000)

block noStatistics:
  dgReset()
  for i in 1 .. 3: dgPresent()
  check(dgGlass(2) == -2, "no statistics (an older swapchain): not yet, while it may still come")
  for i in 4 .. 60: dgPresent()
  check(dgGlass(2) == -1, "... then never, 48 frames on: nothing waits for it")

if failed > 0:
  echo "test_v09930: ", failed, " failed"
  quit 1
echo "test_v09930: ok"
