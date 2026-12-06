#version 450
// A picture moved by a mesh of moves (Liquify's preview), its colours weighed by alpha.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 1) uniform texture2D uMeshX;
layout(set = 0, binding = 2) uniform texture2D uMeshY;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(set = 0, binding = 5) uniform sampler uMeshXS;
layout(set = 0, binding = 6) uniform sampler uMeshYS;
layout(push_constant) uniform P {
  vec2 uSize; vec2 uMeshSize; vec2 uOrigin; float uStep; float uScale; float uMax; float uFull;
} p;
layout(location = 0) out vec4 fragColor;
float part(vec4 t) {
  vec3 b = floor(t.rgb * 255.0 + 0.5);
  return ((b.r * 65536.0 + b.g * 256.0 + b.b) / 16777215.0 * 2.0 - 1.0) * p.uMax;
}
vec2 moveAt(vec2 g) {
  vec2 uv = (g + 0.5) / p.uMeshSize;
  return vec2(part(texture(sampler2D(uMeshX, uMeshXS), uv)), part(texture(sampler2D(uMeshY, uMeshYS), uv)));
}
vec4 pix(vec2 q) {
  if (p.uFull < 0.5 && (q.x < 0.0 || q.y < 0.0 || q.x >= p.uSize.x || q.y >= p.uSize.y)) return vec4(0.0);
  return texture(sampler2D(uTex, uTexS), (clamp(q, vec2(0.0), p.uSize - 1.0) + 0.5) / p.uSize);
}
void main() {
  vec2 f = p.uOrigin + gl_FragCoord.xy * p.uScale;
  vec2 g = clamp(f / p.uStep, vec2(0.0), p.uMeshSize - 1.0);
  vec2 g0 = max(min(floor(g), p.uMeshSize - 2.0), vec2(0.0));
  vec2 g1 = min(g0 + 1.0, p.uMeshSize - 1.0);
  vec2 t = g - g0;
  vec2 o = mix(mix(moveAt(g0), moveAt(vec2(g1.x, g0.y)), t.x),
               mix(moveAt(vec2(g0.x, g1.y)), moveAt(g1), t.x), t.y);
  vec2 s = (f + o - p.uOrigin) / p.uScale - 0.5;
  if (p.uFull < 0.5 && (s.x < -1.0 || s.y < -1.0 || s.x > p.uSize.x || s.y > p.uSize.y)) {
    fragColor = vec4(0.0);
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
  if (al * 255.0 <= 0.01) fragColor = vec4(0.0);
  else fragColor = vec4(clamp(rgb / al, 0.0, 1.0), clamp(al, 0.0, 1.0));
}
