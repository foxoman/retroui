#version 450
// Frosted glass (0.99.2): the frame under it made f times smaller, each small pixel the average of
// its square -- whole levels summed and divided as the CPU's integers are, so both draw the same.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P {
  vec2 uSrc; float uF; float uSh; float uAl;
#ifdef RETRO_VULKAN
  layout(offset = 120) float uTurnW;   // (0.99.25, Vulkan only: a turned window's image's width)
  layout(offset = 124) float uFlipH;   // (0.99.12, Vulkan only: the upright target's height, else 0)
#endif
} p;
#ifdef RETRO_VULKAN
// (0.99.25, Vulkan only: a window's image turned -- Android's pre-rotation -- a quarter at a time,
// 1 to 3; a constant of the pipeline, so one drawn upright is made as before, no branch in it)
layout(constant_id = 0) const int TURN = 0;
#endif
// (0.99.33: a tap at level 0, not one whose level comes of its neighbours' -- Direct3D's compiler
// unrolled a loop to have them and never ended, #15; OpenGL ES 2 has no level in a fragment shader,
// and the loop is its own there; no loop unrolled -- `[loop]` in HLSL)
#extension GL_EXT_control_flow_attributes : require
#ifdef RETRO_GLES2
#define TAP(uv) texture(sampler2D(uTex, uTexS), uv)
#define LOOP
#else
#define TAP(uv) textureLod(sampler2D(uTex, uTexS), uv, 0.0)
#define LOOP [[dont_unroll]]
#endif
layout(location = 0) out vec4 fragColor;
// (where this pixel is in the target, its rows counted from the bottom as OpenGL counts them --
// 0.99.12: Vulkan drawing upright into a window's image counts them from its top, uFlipH its height)
vec2 fragXY() {
#ifdef RETRO_VULKAN
  // (0.99.25: turned, its image as it lies: the renderer's place, its rows from the bottom)
  if (TURN == 1) return gl_FragCoord.yx;
  if (TURN == 2) return vec2(p.uTurnW - gl_FragCoord.x, gl_FragCoord.y);
  if (TURN == 3) return vec2(p.uFlipH - gl_FragCoord.y, p.uTurnW - gl_FragCoord.x);
  if (p.uFlipH > 0.0) return vec2(gl_FragCoord.x, p.uFlipH - gl_FragCoord.y);
#endif
  return gl_FragCoord.xy;
}
void main() {
  float i = floor(fragXY().x);
  float j = p.uSh - 1.0 - floor(fragXY().y);
  float x0 = i * p.uF;
  float x1 = min(p.uSrc.x, x0 + p.uF);
  float y0 = j * p.uF;
  float y1 = min(p.uSrc.y, y0 + p.uF);
  vec4 acc = vec4(0.0);
  LOOP for (int b = 0; b < 16; b++) {
    float y = y0 + float(b);
    if (y >= y1) break;
    float ty = (p.uSrc.y - y - 0.5) / p.uSrc.y;
    LOOP for (int a = 0; a < 16; a++) {
      float x = x0 + float(a);
      if (x >= x1) break;
      acc += floor(TAP(vec2((x + 0.5) / p.uSrc.x, ty)) * 255.0 + 0.5);
    }
  }
  float n = (x1 - x0) * (y1 - y0);
  float al = p.uAl > 0.5 ? floor((acc.a + floor(n / 2.0) + 0.5) / n) / 255.0 : 1.0;
  fragColor = vec4(floor((acc.rgb + 0.5) / n) / 255.0, al);
}
