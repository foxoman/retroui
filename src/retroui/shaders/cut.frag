#version 450
// A mask's end (0.99.3): what was under its corners put back where the corners are cut, by how
// much of each pixel is outside them -- as the CPU's `cornerCover`. uPass as glass.frag's. uKeep
// (0.99.9, a fade): how much of what was drawn inside is kept, 1 all. uRadH.x below 0 (0.99.10): the
// corners a squircle's, as the CPU's `squircleReach`.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P {
  vec4 uPart; vec4 uRect; vec2 uRadH; float uKeep; float uPass;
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
void main() {
  vec2 f = floor(fragXY());
  vec4 t = texture(sampler2D(uTex, uTexS), (f - p.uPart.xy + 0.5) / p.uPart.zw);
  float fx = f.x + 0.5;
  float fy = p.uRadH.y - 1.0 - f.y + 0.5;
  float r = abs(p.uRadH.x);
  float l = p.uRect.x + r;
  float rr = p.uRect.x + p.uRect.z - r;
  float tt = p.uRect.y + r;
  float b = p.uRect.y + p.uRect.w - r;
  float cov = 256.0;
  if ((fx < l || fx > rr) && (fy < tt || fy > b)) {
    float cx = fx < l ? l : rr;
    float cy = fy < tt ? tt : b;
    float d = sqrt((fx - cx) * (fx - cx) + (fy - cy) * (fy - cy));
    if (p.uRadH.x < 0.0) {
      float ax = abs(fx - cx) / max(r, 0.001);
      float ay = abs(fy - cy) / max(r, 0.001);
      d = r * sqrt(sqrt(ax * ax * ax * ax + ay * ay * ay * ay));
    }
    cov = clamp(floor((r - d + 0.5) * 256.0), 0.0, 256.0);
  }
  float w = 1.0 - (1.0 - (255.0 - min(255.0, floor(cov * 255.0 / 256.0))) / 255.0) * p.uKeep;
  if (p.uPass > 1.5) fragColor = t * w;
  else if (p.uPass > 0.5) fragColor = vec4(w);
  else fragColor = vec4(t.rgb, w);
}
