#version 450
// Frosted glass drawn (0.99.2): each pixel between the four small ones round it, the tint over it,
// the corners' edges smooth -- as the CPU's `cpuBarrier`. uPass: 0 by its alpha; on a see-through
// frame (0.99.3) 1 then 2 -- what is there kept 1 - cov of, then the glass added cov of.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P {
  vec4 uSrc; vec4 uTint; vec4 uRect; vec2 uSmall; vec2 uRad; float uKit; float uPass;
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
vec4 px(float i, float j) {
  if (p.uKit > 0.5)
    return floor(texture(sampler2D(uTex, uTexS), vec2((i + 0.5) / p.uSmall.x, (j + 0.5) / p.uSmall.y)).bgra * 255.0 + 0.5);
  return floor(texture(sampler2D(uTex, uTexS), vec2((i + 0.5) / p.uSmall.x, (p.uSmall.y - j - 0.5) / p.uSmall.y)) * 255.0 + 0.5);
}
vec2 at(float k, float n) {
  float u = floor(((2.0 * k + 1.0) * 128.0 + 0.5) / p.uSrc.z) - 128.0;
  if (u <= 0.0) return vec2(0.0);
  float i0 = floor(u / 256.0);
  return vec2(min(i0, n - 1.0), u - i0 * 256.0);
}
vec4 mixp(vec4 a, vec4 b, float t) { return floor((a * (256.0 - t) + b * t) / 256.0); }
float cover(vec2 q) {
  float r = p.uRad.x;
  if (r < 0.5) return 256.0;
  float l = p.uRect.x + r;
  float rr = p.uRect.x + p.uRect.z - r;
  float t = p.uRect.y + r;
  float b = p.uRect.y + p.uRect.w - r;
  if (q.x >= l && q.x <= rr) return 256.0;
  if (q.y >= t && q.y <= b) return 256.0;
  vec2 d = q - vec2(q.x < l ? l : rr, q.y < t ? t : b);
  float e;
  if (p.uRad.y > 0.5) {
    vec2 a = abs(d) / max(r, 0.001);
    e = r * sqrt(sqrt(a.x * a.x * a.x * a.x + a.y * a.y * a.y * a.y));
  } else e = length(d);
  return clamp(floor((r - e + 0.5) * 256.0), 0.0, 256.0);
}
void main() {
  float x = floor(fragXY().x);
  float y = p.uSrc.w - 1.0 - floor(fragXY().y);
  vec2 ax = at(x - p.uSrc.x, p.uSmall.x);
  vec2 ay = at(y - p.uSrc.y, p.uSmall.y);
  float i1 = min(ax.x + 1.0, p.uSmall.x - 1.0);
  float j1 = min(ay.x + 1.0, p.uSmall.y - 1.0);
  vec4 c = mixp(mixp(px(ax.x, ay.x), px(i1, ay.x), ax.y), mixp(px(ax.x, j1), px(i1, j1), ax.y), ay.y);
  if (p.uTint.a > 0.0) {
    vec4 v = vec4(p.uTint.rgb, 255.0) * p.uTint.a + c * (255.0 - p.uTint.a) + 128.0;
    c = floor((v + floor(v / 256.0)) / 256.0);
  }
  float cov = cover(vec2(x + 0.5, y + 0.5)) / 256.0;
  if (p.uPass > 1.5) fragColor = c / 255.0 * cov;
  else if (p.uPass > 0.5) fragColor = vec4(cov);
  else fragColor = vec4(c.rgb / 255.0, cov);
}
