## Vulkan (retroui/vulkan, 0.99): loaded at run time, a device that computes, products of matrices
## the CPU's within rounding -- on lavapipe where there is no GPU; skipped where there is no Vulkan.
## And the shaders' words made from their sources (tools/vulkan/build_spv.sh).

import std/[os, math, random]
import retroui/[vulkan, vulkanspv]
from retroui/sha2 import sha256Hex

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

check sha256Hex(readFile(currentSourcePath().parentDir.parentDir / "tools" / "vulkan" / "matmul.comp")) ==
      matmulSource, "the SPIR-V is made from the shader as it is (else: sh tools/vulkan/build_spv.sh)"
check matmulSpv[0] == 0x07230203'u32, "SPIR-V's magic number"

if not vulkanReady():
  echo "  (no Vulkan here: ", vulkanError(), ")"
else:
  echo "  device: ", vulkanDevice(), (if vulkanSoftware(): " (the processor)" else: "")
  var r = initRand(7)
  for (m, k, n) in [(1, 1, 1), (3, 5, 2), (16, 16, 16), (37, 129, 23), (64, 300, 65)]:
    var a = newSeq[float32](m * k)
    var b = newSeq[float32](k * n)
    for x in a.mitems: x = float32(r.rand(2.0) - 1.0)
    for x in b.mitems: x = float32(r.rand(2.0) - 1.0)
    let c = vulkanMatmul(a, b, m, k, n)
    var worst = 0.0
    for i in 0 ..< m:
      for j in 0 ..< n:
        var s = 0.0
        for t in 0 ..< k: s += float(a[i * k + t]) * float(b[t * n + j])
        worst = max(worst, abs(s - float(c[i * n + j])))
    check c.len == m * n and worst < 1e-3, $m & " x " & $k & " times " & $k & " x " & $n &
          ": the CPU's within rounding (" & $worst & ")"
  check vulkanMatmul([1'f32], [], 1, 1, 1).len == 0, "too few numbers: empty"
echo "vulkan: ", passed, " checks passed"
