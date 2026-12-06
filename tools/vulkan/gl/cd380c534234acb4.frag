#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform vec2 uSmall;
uniform vec4 uSrc;
uniform vec4 uTint;
uniform vec4 uRect;
uniform vec2 uRad;
uniform float uKit;
uniform float uPass;
vec4 px(float i, float j) {
  if (uKit > 0.5) return floor(texture2D(uTex, vec2((i + 0.5) / uSmall.x, (j + 0.5) / uSmall.y)).bgra * 255.0 + 0.5);
  return floor(texture2D(uTex, vec2((i + 0.5) / uSmall.x, (uSmall.y - j - 0.5) / uSmall.y)) * 255.0 + 0.5);
}
vec2 at(float k, float n) {
  float u = floor(((2.0 * k + 1.0) * 128.0 + 0.5) / uSrc.z) - 128.0;
  if (u <= 0.0) return vec2(0.0);
  float i0 = floor(u / 256.0);
  return vec2(min(i0, n - 1.0), u - i0 * 256.0);
}
vec4 mixp(vec4 a, vec4 b, float t) { return floor((a * (256.0 - t) + b * t) / 256.0); }
float cover(vec2 p) {
  float r = uRad.x;
  if (r < 0.5) return 256.0;
  float l = uRect.x + r;
  float rr = uRect.x + uRect.z - r;
  float t = uRect.y + r;
  float b = uRect.y + uRect.w - r;
  if (p.x >= l && p.x <= rr) return 256.0;
  if (p.y >= t && p.y <= b) return 256.0;
  vec2 d = p - vec2(p.x < l ? l : rr, p.y < t ? t : b);
  float e;
  if (uRad.y > 0.5) {
    vec2 a = abs(d) / max(r, 0.001);
    e = r * sqrt(sqrt(a.x * a.x * a.x * a.x + a.y * a.y * a.y * a.y));
  } else e = length(d);
  return clamp(floor((r - e + 0.5) * 256.0), 0.0, 256.0);
}
void main() {
  float x = floor(gl_FragCoord.x);
  float y = uSrc.w - 1.0 - floor(gl_FragCoord.y);
  vec2 ax = at(x - uSrc.x, uSmall.x);
  vec2 ay = at(y - uSrc.y, uSmall.y);
  float i1 = min(ax.x + 1.0, uSmall.x - 1.0);
  float j1 = min(ay.x + 1.0, uSmall.y - 1.0);
  vec4 c = mixp(mixp(px(ax.x, ay.x), px(i1, ay.x), ax.y), mixp(px(ax.x, j1), px(i1, j1), ax.y), ay.y);
  if (uTint.a > 0.0) {
    vec4 v = vec4(uTint.rgb, 255.0) * uTint.a + c * (255.0 - uTint.a) + 128.0;
    c = floor((v + floor(v / 256.0)) / 256.0);
  }
  float cov = cover(vec2(x + 0.5, y + 0.5)) / 256.0;
  // (a see-through frame, 0.99.3: what is there kept 1 - cov of, its alpha too, then the glass
  // added cov of -- two passes, as the CPU mixes all four)
  if (uPass > 1.5) gl_FragColor = c / 255.0 * cov;
  else if (uPass > 0.5) gl_FragColor = vec4(cov);
  else gl_FragColor = vec4(c.rgb / 255.0, cov);
}
