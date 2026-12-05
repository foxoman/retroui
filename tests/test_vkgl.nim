## The GPU renderer on Vulkan (0.99.2, `retroui/gpuframes`' `drawWithVulkan`): tests/test_gpu.nim
## -- the photo editor's frames drawn by the GPU against the CPU's, pixel for pixel -- with the
## renderer's OpenGL ES done by Vulkan (lavapipe where there is no GPU). Skipped without Vulkan
## that draws. RETRO_VKGL_DUMP=tools/vulkan/gl writes the shaders it has no SPIR-V for, for
## tools/vulkan/build_glspv.py.

import std/os
import retroui, retroui/vulkan
import retroui/uirelays/screen
import harness

if not vulkanReady():
  echo "test_vkgl: skipped (no Vulkan: ", vulkanError(), ")"
  quit 0
gpuRendererRelays = proc (): GpuRelays = vulkanRendererRelays(W, H)

include test_gpu

doAssert vulkanRendererOn(), "the frames were drawn by Vulkan: " & vulkanRendererError()
echo "test_vkgl: ok (", vulkanDevice(), ")"
