#version 450
// The glass material's still parts (0.99.11): the body, the band of light, the accent's glow, the
// grain, the rim and the edge, inside rounded or squircle corners -- each pixel as widgets.nim's
// `makeMaterial` works it out (gfx.nim's `materialAt`), from the same numbers; the grain from a
// tile of `grainAt` (uTex, its alpha). uPass as glass.frag's.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P {
  vec4 uRect;     // the pane: x, y, w, h -- device pixels, from the top
  vec4 uBody;     // r, g, b (0 .. 255), how much of it (0 .. 1)
  vec4 uAccent;   // r, g, b (0 .. 255), its glow (0: none)
  vec4 uRim;      // the rim's white at its five points, the first four
  vec4 uShape;    // the corners' reach, a squircle's (1), the frame's height, the rim's fifth
  vec4 uLight;    // the band, the glow's reach, the rim's width, the edge's dark
  vec4 uGrain;    // its levels low, high, the body's luma, the edge's width
  float uPass;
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

vec4 over(vec4 acc, vec3 c, float k) {
  float q = clamp(k, 0.0, 1.0);
  return vec4(c * q + acc.rgb * (1.0 - q), q + acc.a * (1.0 - q));
}

void main() {
  float px = floor(fragXY().x) - p.uRect.x;
  float py = p.uShape.z - 1.0 - floor(fragXY().y) - p.uRect.y;
  float fx = px + 0.5;
  float fy = py + 0.5;
  float w = p.uRect.z;
  float h = p.uRect.w;
  float rad = p.uShape.x;
  float depth = min(min(fx, w - fx), min(fy, h - fy));
  if (rad > 0.5) {
    float cx = fx < rad ? rad : (fx > w - rad ? w - rad : -1.0);
    float cy = fy < rad ? rad : (fy > h - rad ? h - rad : -1.0);
    if (cx >= 0.0 && cy >= 0.0) {
      float dx = fx - cx;
      float dy = fy - cy;
      float d;
      if (p.uShape.y > 0.5) {
        float ax = abs(dx) / max(rad, 0.001);
        float ay = abs(dy) / max(rad, 0.001);
        d = rad * sqrt(sqrt(ax * ax * ax * ax + ay * ay * ay * ay));
      } else d = sqrt(dx * dx + dy * dy);
      depth = rad - d;
    }
  }
  float inside = clamp(depth + 0.5, 0.0, 1.0);
  vec4 acc = vec4(0.0);
  if (p.uBody.a > 0.0) acc = over(acc, p.uBody.rgb, p.uBody.a);
  float t = 1.0 - abs(fx / w + fy / h - 1.0);
  acc = over(acc, vec3(255.0), p.uLight.x * t * t * (3.0 - 2.0 * t));
  if (p.uAccent.a > 0.0) {
    float gdx = fx - w / 2.0;
    float gdy = fy - (h + h * 0.3);
    float gd = 1.0 - sqrt(gdx * gdx + gdy * gdy) / p.uLight.y;
    if (gd > 0.0) acc = over(acc, p.uAccent.rgb, p.uAccent.a * gd * gd);
  }
  if (p.uGrain.y > p.uGrain.x) {
    float gx = px - 128.0 * floor(px / 128.0);
    float gy = py - 128.0 * floor(py / 128.0);
    float g8 = floor(texture(sampler2D(uTex, uTexS), vec2((gx + 0.5) / 128.0, (gy + 0.5) / 128.0)).a * 255.0 + 0.5);
    float lv = p.uGrain.x + floor(g8 * (p.uGrain.y - p.uGrain.x + 1.0) / 256.0);
    if (lv > 0.5) acc = over(acc, vec3(255.0), lv / max(8.0, 255.0 - p.uGrain.z));
    else if (lv < -0.5) acc = over(acc, vec3(0.0), -lv / p.uGrain.z);
  }
  float edgeW = p.uGrain.w;
  float rimW = p.uLight.z;
  float rc = clamp(depth - edgeW + 0.5, 0.0, 1.0) - clamp(depth - edgeW - rimW + 0.5, 0.0, 1.0);
  if (rc > 0.0) {
    float u = clamp((fx / w + fy / h) / 2.0, 0.0, 1.0) * 4.0;
    float wv;
    if (u < 1.0) wv = p.uRim.x + (p.uRim.y - p.uRim.x) * u;
    else if (u < 2.0) wv = p.uRim.y + (p.uRim.z - p.uRim.y) * (u - 1.0);
    else if (u < 3.0) wv = p.uRim.z + (p.uRim.w - p.uRim.z) * (u - 2.0);
    else wv = p.uRim.w + (p.uShape.w - p.uRim.w) * (u - 3.0);
    acc = over(acc, vec3(255.0), wv * rc);
  }
  if (edgeW > 0.0) {
    float ec = clamp(depth + 0.5, 0.0, 1.0) - clamp(depth - edgeW + 0.5, 0.0, 1.0);
    if (ec > 0.0) acc = over(acc, vec3(20.0, 28.0, 44.0), p.uLight.w * ec);
  }
  float a = acc.a * inside;
  vec4 c = vec4(0.0);
  float cov = 0.0;
  if (inside > 0.0 && a > 0.002) {
    c = vec4(clamp(floor(acc.rgb / max(acc.a, 0.000001)), 0.0, 255.0), 255.0);
    cov = clamp(floor(a * 255.0 + 0.5), 0.0, 255.0) / 255.0;
  }
  if (p.uPass > 1.5) fragColor = c / 255.0 * cov;
  else if (p.uPass > 0.5) fragColor = vec4(cov);
  else fragColor = vec4(c.rgb / 255.0, cov);
}
