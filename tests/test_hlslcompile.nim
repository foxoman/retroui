## Every HLSL shader compiled by Windows' own compiler, in a time (0.99.33, #15): the glass's
## down shader sent d3dcompiler_47 into a compile that never ended -- a tap in a loop whose level
## comes of its neighbours, the loop unrolled to have them --, and every app with it stood still as
## it started. Each shader is compiled here as the kit compiles it (on its thread, 15 seconds at
## most) for shader model 5 and 4; one taking 10 seconds fails. Then each is read back, kept; and
## (0.99.34) an app's own effect's. Since 0.99.34 each compiled in a program of its own (this one,
## started again) that can be stopped. Windows only.
##
## Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net

import std/[os, monotimes, times, strutils]

when defined(windows):
  import retroui/[gpushaders, gpubackend, d3dshaders]
  import ../examples/effects/stripesfx

  var passed = 0
  template check(cond: bool; what: string) =
    doAssert cond, what
    inc passed
    echo "  ok   ", what

  gpuCacheFolder = getTempDir() / "retro-hlsl-test"
  gpuKitVersion = "test"
  removeDir(gpuCacheFolder)
  const shaders = [("main.vert", mainVertHlsl), ("main.frag", mainFragHlsl), ("blit.vert", blitVertHlsl),
                   ("blit.frag", blitFragHlsl), ("fx.vert", fxVertHlsl), ("down.frag", downFragHlsl),
                   ("box.frag", boxFragHlsl), ("blur.frag", blurFragHlsl), ("glass.frag", glassFragHlsl),
                   ("copy.frag", copyFragHlsl), ("cut.frag", cutFragHlsl), ("lens.frag", lensFragHlsl),
                   ("material.frag", materialFragHlsl), ("lut.frag", lutFragHlsl), ("warp.frag", warpFragHlsl),
                   ("ink.vert", inkVertHlsl), ("ink.frag", inkFragHlsl), ("inst.vert", instVertHlsl)]
  for model in ["5_0", "4_0"]:
    for (name, hlsl) in shaders:
      let target = (if name.endsWith(".vert"): "vs_" else: "ps_") & model
      let t0 = getMonoTime()
      var why = ""
      let b = d3dShader(hlsl, target, why)
      let ms = (getMonoTime() - t0).inMilliseconds
      check b.len > 32 and b.startsWith("DXBC") and ms < 10_000,
            name & " " & target & " compiled in " & $ms & " ms" & (if why.len > 0: " (" & why & ")" else: "")
  for (name, hlsl) in shaders:
    let target = (if name.endsWith(".vert"): "vs_5_0" else: "ps_5_0")
    let t0 = getMonoTime()
    var why = ""
    let b = d3dShader(hlsl, target, why)
    check b.startsWith("DXBC") and (getMonoTime() - t0).inMilliseconds < 500, name & ": kept, read back"
  # (0.99.34: an app's own effect, its pixel shader past the kit's; compiled in a program of its own
  # -- this one started again to compile it -- 15 seconds at most)
  block:
    var why = ""
    let (v, f) = d3dEffectCode(stripesEffect, "5_0", why)
    check v.startsWith("DXBC") and f.startsWith("DXBC"), "an app's effect compiled: " & (if why.len > 0: why else: "DXBC")
  removeDir(gpuCacheFolder)
  echo "test_hlslcompile: ", passed, " checks passed"
else:
  echo "test_hlslcompile: skipped -- Windows' shader compiler is Windows' own"
