#version 450
// (0.99.23) The frame's rectangles, one record each (gfxgpu's `Inst`: OpenGL ES 3 and Vulkan): a
// corner of the square per vertex, the rectangle's own numbers per instance -- what main.vert
// gives main.frag, the same numbers: each corner's taken whole, never mixed from two.
layout(location = 0) in vec2 aCorner;      // (0, 0) (1, 0) (1, 1) (0, 1): its triangles 0 1 2, 0 2 3
layout(location = 1) in vec4 aRect;        // x0, y0, x1, y1 (device pixels)
layout(location = 2) in vec4 aUvs;         // u0, v0, u1, v1
layout(location = 3) in vec4 aTop;         // its colour at its top ...
layout(location = 4) in vec4 aFoot;        // ... and its foot
layout(location = 5) in vec4 aMode;
layout(location = 6) in vec4 aShape;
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
  bool right = aCorner.x > 0.5;
  bool foot = aCorner.y > 0.5;
  vec2 pos = vec2(right ? aRect.z : aRect.x, foot ? aRect.w : aRect.y);
  gl_Position = vec4(pos.x * p.uScale.x - 1.0, 1.0 - pos.y * p.uScale.y, 0.0, 1.0);
  vUv = vec2(right ? aUvs.z : aUvs.x, foot ? aUvs.w : aUvs.y);
  vPos = pos;
  vCol = foot ? aFoot : aTop;
  vShape = aShape;
  vMode = floor(aMode * 255.0 + 0.5);
#ifdef RETRO_VULKAN
  // (0.99.25: a window's image turned -- Android's pre-rotation --: drawn turned as it lies, a
  // quarter at a time; the viewport turns its rows over as for one upright)
  if (TURN == 1) gl_Position.xy = vec2(gl_Position.y, -gl_Position.x);
  if (TURN == 2) gl_Position.xy = -gl_Position.xy;
  if (TURN == 3) gl_Position.xy = vec2(-gl_Position.y, gl_Position.x);
#endif
#ifdef RETRO_FLIP_Y
  gl_Position.y = -gl_Position.y;
#endif
}
