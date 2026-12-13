#version 450
// The kept frame put on the screen: a square over all of it.
layout(location = 0) in vec2 aPos;
layout(location = 0) out vec2 vUv;
#ifdef RETRO_VULKAN
// (0.99.25, Vulkan only: a window's image turned -- Android's pre-rotation -- a quarter at a time,
// 1 to 3; a constant of the pipeline, so one drawn upright is made as before, no branch in it)
layout(constant_id = 0) const int TURN = 0;
#endif
void main() {
  gl_Position = vec4(aPos * 2.0 - 1.0, 0.0, 1.0);
  vUv = aPos;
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
