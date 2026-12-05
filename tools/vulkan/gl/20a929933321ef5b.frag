#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform sampler2D uMeshX;
uniform sampler2D uMeshY;
uniform vec2 uSize;
uniform vec2 uMeshSize;
uniform float uStep;
uniform vec2 uOrigin;
uniform float uScale;
uniform float uMax;
uniform float uFull;
float part(vec4 t) {
  vec3 b = floor(t.rgb * 255.0 + 0.5);
  return ((b.r * 65536.0 + b.g * 256.0 + b.b) / 16777215.0 * 2.0 - 1.0) * uMax;
}
vec2 moveAt(vec2 g) {
  vec2 uv = (g + 0.5) / uMeshSize;
  return vec2(part(texture2D(uMeshX, uv)), part(texture2D(uMeshY, uv)));
}
vec4 pix(vec2 q) {
  if (uFull < 0.5 && (q.x < 0.0 || q.y < 0.0 || q.x >= uSize.x || q.y >= uSize.y)) return vec4(0.0);
  return texture2D(uTex, (clamp(q, vec2(0.0), uSize - 1.0) + 0.5) / uSize);
}
void main() {
  vec2 f = uOrigin + gl_FragCoord.xy * uScale;
  vec2 g = clamp(f / uStep, vec2(0.0), uMeshSize - 1.0);
  vec2 g0 = max(min(floor(g), uMeshSize - 2.0), vec2(0.0));
  vec2 g1 = min(g0 + 1.0, uMeshSize - 1.0);
  vec2 t = g - g0;
  vec2 o = mix(mix(moveAt(g0), moveAt(vec2(g1.x, g0.y)), t.x),
               mix(moveAt(vec2(g0.x, g1.y)), moveAt(g1), t.x), t.y);
  vec2 s = (f + o - uOrigin) / uScale - 0.5;
  if (uFull < 0.5 && (s.x < -1.0 || s.y < -1.0 || s.x > uSize.x || s.y > uSize.y)) {
    gl_FragColor = vec4(0.0);
    return;
  }
  vec2 q = floor(s);
  vec2 k = s - q;
  vec4 a = pix(q);
  vec4 b = pix(q + vec2(1.0, 0.0));
  vec4 c = pix(q + vec2(0.0, 1.0));
  vec4 d = pix(q + vec2(1.0, 1.0));
  float wa = (1.0 - k.x) * (1.0 - k.y);
  float wb = k.x * (1.0 - k.y);
  float wc = (1.0 - k.x) * k.y;
  float wd = k.x * k.y;
  float al = a.a * wa + b.a * wb + c.a * wc + d.a * wd;
  vec3 rgb = a.rgb * (a.a * wa) + b.rgb * (b.a * wb) + c.rgb * (c.a * wc) + d.rgb * (d.a * wd);
  if (al * 255.0 <= 0.01) gl_FragColor = vec4(0.0);
  else gl_FragColor = vec4(clamp(rgb / al, 0.0, 1.0), clamp(al, 0.0, 1.0));
}
