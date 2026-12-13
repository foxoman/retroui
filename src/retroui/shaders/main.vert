#version 450
// The frame's rectangles (gfxgpu): device pixels to the clip space, their colour and mode on.
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUv;
layout(location = 2) in vec4 aCol;
layout(location = 3) in vec4 aMode;
layout(location = 4) in vec4 aShape;
layout(push_constant) uniform P { vec2 uScale; } p;
#ifdef RETRO_VULKAN
// (0.99.25, Vulkan only: a window's image turned -- Android's pre-rotation -- a quarter at a time,
// 1 to 3; a constant of the pipeline, so one drawn upright is made as before, no branch in it)
layout(constant_id = 0) const int TURN = 0;
#endif
layout(location = 0) out vec2 vUv;
layout(location = 1) out vec2 vPos;
layout(location = 2) out vec4 vCol;
layout(location = 3) out vec4 vMode;
layout(location = 4) out vec4 vShape;
void main() {
  gl_Position = vec4(aPos.x * p.uScale.x - 1.0, 1.0 - aPos.y * p.uScale.y, 0.0, 1.0);
  vUv = aUv;
  vPos = aPos;
  vCol = aCol;
  vShape = aShape;
  // (its bytes as 0..1, made whole again: some devices need not take bytes as 0..255)
  vMode = floor(aMode * 255.0 + 0.5);
#ifdef RETRO_VULKAN
  // (0.99.25: a window's image turned -- Android's pre-rotation --: drawn turned as it lies, a
  // quarter at a time; the viewport turns its rows over as for one upright)
  if (TURN == 1) gl_Position.xy = vec2(gl_Position.y, -gl_Position.x);
  if (TURN == 2) gl_Position.xy = -gl_Position.xy;
  if (TURN == 3) gl_Position.xy = vec2(-gl_Position.y, gl_Position.x);
#endif
#ifdef RETRO_FLIP_Y
  gl_Position.y = -gl_Position.y;   // (Metal's, Direct3D's, WebGPU's clip space)
#endif
}
