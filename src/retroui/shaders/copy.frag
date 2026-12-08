#version 450
// A scrolled view's pixels moved where the last frame is (0.99.3): what is there copied as it is --
// its alpha too --, the rows uOff away.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P {
  vec2 uOff; vec2 uSize;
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
  fragColor = texture(sampler2D(uTex, uTexS), (floor(fragXY()) - p.uOff + 0.5) / p.uSize);
}
