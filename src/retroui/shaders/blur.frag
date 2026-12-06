#version 450
// A picture's Gaussian or box blur, one way (retroui/photo's filters): its colours weighed by alpha.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(set = 0, binding = 8) uniform W { float uW[64]; } w;
layout(push_constant) uniform P { vec2 uSize; vec2 uDir; float uR; float uPass; } p;
layout(location = 0) out vec4 fragColor;
vec4 pre(vec4 c) { return p.uPass < 0.5 ? vec4(c.rgb * c.a, c.a) : c; }
void main() {
  vec2 uv = gl_FragCoord.xy / p.uSize;
  vec4 acc = pre(texture(sampler2D(uTex, uTexS), uv)) * w.uW[0];
  for (int i = 1; i < 64; i++) {
    if (float(i) > p.uR) break;
    vec2 o = p.uDir * float(i) / p.uSize;
    acc += (pre(texture(sampler2D(uTex, uTexS), uv + o)) + pre(texture(sampler2D(uTex, uTexS), uv - o))) * w.uW[i];
  }
  if (p.uPass > 0.5) {
    if (acc.a > 0.002) acc.rgb = acc.rgb / acc.a; else acc = vec4(0.0);
  }
  fragColor = clamp(acc, 0.0, 1.0);
}
