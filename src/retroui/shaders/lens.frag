#version 450
// A lens's rim (0.99.3): the blur under frosted glass bent as the CPU's `lensWarp` bends it --
// each small pixel near the edge what lies further out, between the four round it. (0.99.37)
// uSrc.w, its dispersion: red bent less than green, green less than blue, as glass bends them.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P {
  vec4 uSrc; vec4 uLens; vec2 uSmall; vec2 uBand;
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
  i = clamp(i, 0.0, p.uSmall.x - 1.0);
  j = clamp(j, 0.0, p.uSmall.y - 1.0);
  return floor(texture(sampler2D(uTex, uTexS), vec2((i + 0.5) / p.uSmall.x, (p.uSmall.y - j - 0.5) / p.uSmall.y)) * 255.0 + 0.5);
}
vec4 mixp(vec4 a, vec4 b, float t) { return floor((a * (256.0 - t) + b * t) / 256.0); }
// (what lies `amt` further out along the normal: between the four small pixels round it)
vec4 bent(float pxx, float pyy, float nx, float ny, float amt) {
  float f = p.uSrc.z;
  float u = (pxx + nx * amt - p.uSrc.x) / f - 0.5;
  float v = (pyy + ny * amt - p.uSrc.y) / f - 0.5;
  float i0 = floor(u);
  float j0 = floor(v);
  float tx = clamp(floor((u - i0) * 256.0), 0.0, 256.0);
  float ty = clamp(floor((v - j0) * 256.0), 0.0, 256.0);
  return mixp(mixp(px(i0, j0), px(i0 + 1.0, j0), tx), mixp(px(i0, j0 + 1.0), px(i0 + 1.0, j0 + 1.0), tx), ty);
}
void main() {
  float i = floor(fragXY().x);
  float j = p.uSmall.y - 1.0 - floor(fragXY().y);
  vec4 c = px(i, j);
  float f = p.uSrc.z;
  float pxx = p.uSrc.x + (i + 0.5) * f;
  float pyy = p.uSrc.y + (j + 0.5) * f;
  float dx = pxx - p.uLens.x;
  float dy = pyy - p.uLens.y;
  float qx = abs(dx) - p.uLens.z;
  float qy = abs(dy) - p.uLens.w;
  float rr = p.uBand.x;
  float band = p.uBand.y;
  float d;
  float nx = 0.0;
  float ny = 0.0;
  if (qx > 0.0 && qy > 0.0) {
    float l = sqrt(qx * qx + qy * qy);
    d = l - rr;
    nx = (dx >= 0.0 ? qx : -qx) / l;
    ny = (dy >= 0.0 ? qy : -qy) / l;
  } else if (qx > qy) {
    d = qx - rr;
    nx = dx >= 0.0 ? 1.0 : -1.0;
  } else {
    d = qy - rr;
    ny = dy >= 0.0 ? 1.0 : -1.0;
  }
  if (d < 0.0 && d > -band) {
    float t = 1.0 + d / band;
    float amt = band * 0.9 * t * t;
    c = bent(pxx, pyy, nx, ny, amt);
    if (p.uSrc.w > 0.0) {
      // (0.99.37: blue bent the most, green less, red least -- none from further out than before)
      vec4 r = bent(pxx, pyy, nx, ny, amt * (1.0 - 0.5 * p.uSrc.w));
      vec4 g = bent(pxx, pyy, nx, ny, amt * (1.0 - 0.25 * p.uSrc.w));
      c = vec4(r.r, g.g, c.b, g.a);
    }
  }
  fragColor = c / 255.0;
}
