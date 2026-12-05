## Vulkan (retroui/vulkan, 0.99): loaded at run time, a device that computes, products of matrices
## the CPU's within rounding -- on lavapipe where there is no GPU; skipped where there is no Vulkan.
## And the shaders' words made from their sources (tools/vulkan/build_spv.sh).

import std/[os, osproc, math, random]
import retroui/[vulkan, vulkanspv]
from retroui/sha2 import sha256Hex

var passed = 0
template check(cond: bool; what: string) =
  doAssert cond, what
  inc passed
  echo "  ok   ", what

for (name, sum) in [("matmul", matmulSource), ("softmax", softmaxSource), ("conv", convSource)]:
  check sha256Hex(readFile(currentSourcePath().parentDir.parentDir / "tools" / "vulkan" / (name & ".comp"))) ==
        sum, name & ": the SPIR-V is made from the shader as it is (else: sh tools/vulkan/build_spv.sh)"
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
  # (0.99.1) a matrix kept on the device: found again by what it holds, the same answer
  block:
    var a = newSeq[float32](40 * 70)
    var b = newSeq[float32](70 * 30)
    for x in a.mitems: x = float32(r.rand(2.0) - 1.0)
    for x in b.mitems: x = float32(r.rand(2.0) - 1.0)
    let plain = vulkanMatmul(a, b, 40, 70, 30)
    let before = vulkanKeptBytes()
    let k1 = vulkanMatmul(a, b, 40, 70, 30, keepB = true)
    let kept = vulkanKeptBytes()
    let k2 = vulkanMatmul(a, b, 40, 70, 30, keepB = true)
    b[5] += 1                                       # (other numbers: another matrix kept)
    let k3 = vulkanMatmul(a, b, 40, 70, 30, keepB = true)
    check k1 == plain and k2 == plain and kept == before + 70 * 30 * 4 and
          vulkanKeptBytes() == kept + 70 * 30 * 4 and k3 != plain,
          "a matrix kept on the device: sent once, found again by what it holds"
  # softmax of long rows
  block:
    let rows = 37
    let n = 1000
    var x = newSeq[float32](rows * n)
    for v in x.mitems: v = float32(r.rand(20.0) - 10.0)
    var cpu = x
    for i in 0 ..< rows:
      var top = -Inf.float32
      for j in 0 ..< n: top = max(top, cpu[i * n + j])
      var sum = 0'f32
      for j in 0 ..< n:
        cpu[i * n + j] = exp(cpu[i * n + j] - top)
        sum += cpu[i * n + j]
      for j in 0 ..< n: cpu[i * n + j] /= sum
    check vulkanSoftmax(x, rows, n), "softmax on the device"
    var worst = 0'f32
    var sums = 0.0
    for i in 0 ..< rows * n: worst = max(worst, abs(x[i] - cpu[i]))
    for j in 0 ..< n: sums += x[j]
    check worst < 1e-5 and abs(sums - 1) < 1e-4, "softmax: the CPU's within rounding (" & $worst & ")"
  # a convolution straight from the picture: padding, stride, dilation
  block:
    for (icg, h, wd, ocg, kh, kw, st, pad, dil) in [(3, 9, 11, 5, 3, 3, 1, 1, 1), (2, 16, 13, 4, 5, 3, 2, 2, 1),
                                                     (4, 12, 12, 3, 3, 3, 1, 2, 2)]:
      var x = newSeq[float32](icg * h * wd)
      var w = newSeq[float32](ocg * icg * kh * kw)
      for v in x.mitems: v = float32(r.rand(2.0) - 1.0)
      for v in w.mitems: v = float32(r.rand(2.0) - 1.0)
      let oh = (h + 2 * pad - dil * (kh - 1) - 1) div st + 1
      let ow = (wd + 2 * pad - dil * (kw - 1) - 1) div st + 1
      let g = vulkanConv(x, w, icg, h, wd, ocg, kh, kw, st, st, pad, pad, dil, dil, oh, ow)
      var worst = 0.0
      for o in 0 ..< ocg:
        for oy in 0 ..< oh:
          for ox in 0 ..< ow:
            var s = 0.0
            for ci in 0 ..< icg:
              for ky in 0 ..< kh:
                for kx in 0 ..< kw:
                  let iy = oy * st - pad + ky * dil
                  let ix = ox * st - pad + kx * dil
                  if iy >= 0 and iy < h and ix >= 0 and ix < wd:
                    s += float(w[((o * icg + ci) * kh + ky) * kw + kx]) * float(x[(ci * h + iy) * wd + ix])
            worst = max(worst, abs(s - float(g[(o * oh + oy) * ow + ox])))
      check g.len == ocg * oh * ow and worst < 1e-4, "a convolution " & $kh & "x" & $kw & " stride " & $st &
            " dilation " & $dil & ": the CPU's within rounding (" & $worst & ")"
  if getEnv("RETRO_VULKAN_STAGED") != "1":
    # (0.99.1: the way a GPU with memory of its own is given the numbers -- through staging
    # buffers and copies --, on this device too)
    putEnv("RETRO_VULKAN_STAGED", "1")
    check execShellCmd(quoteShell(getAppFilename()) & " > /dev/null") == 0,
          "the same through staging buffers (a GPU's own memory)"
echo "vulkan: ", passed, " checks passed"
