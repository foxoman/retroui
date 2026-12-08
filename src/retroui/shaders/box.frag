#version 450
// Frosted glass: a box pass one way, whole levels as the CPU's.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P {
  vec2 uSize; vec2 uDir; float uHs; float uAl;
#ifdef RETRO_VULKAN
  layout(offset = 124) float uFlipH;   // (0.99.12, Vulkan only: the upright target's height, else 0)
#endif
} p;
layout(location = 0) out vec4 fragColor;
// (where this pixel is in the target, its rows counted from the bottom as OpenGL counts them --
// 0.99.12: Vulkan drawing upright into a window's image counts them from its top, uFlipH its height)
vec2 fragXY() {
#ifdef RETRO_VULKAN
  if (p.uFlipH > 0.0) return vec2(gl_FragCoord.x, p.uFlipH - gl_FragCoord.y);
#endif
  return gl_FragCoord.xy;
}
void main() {
  vec2 q0 = floor(fragXY());
  vec4 acc = vec4(0.0);
  for (int k = 0; k < 129; k++) {
    float o = float(k) - p.uHs;
    if (o > p.uHs) break;
    vec2 q = clamp(q0 + p.uDir * o, vec2(0.0), p.uSize - 1.0);
    acc += floor(texture(sampler2D(uTex, uTexS), (q + 0.5) / p.uSize) * 255.0 + 0.5);
  }
  float w = 2.0 * p.uHs + 1.0;
  float al = p.uAl > 0.5 ? floor((acc.a + p.uHs + 0.5) / w) / 255.0 : 1.0;
  fragColor = vec4(floor((acc.rgb + 0.5) / w) / 255.0, al);
}
