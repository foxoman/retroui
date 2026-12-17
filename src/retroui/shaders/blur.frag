#version 450
// A picture's Gaussian or box blur, one way (retroui/photo's filters): its colours weighed by alpha.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(set = 0, binding = 8) uniform W { float uW[64]; } w;
layout(push_constant) uniform P { vec2 uSize; vec2 uDir; float uR; float uPass; } p;
// (0.99.33: a tap at level 0, not one whose level comes of its neighbours' -- Direct3D's compiler
// unrolled a loop to have them and never ended, #15; OpenGL ES 2 has no level in a fragment shader,
// and the loop is its own there; no loop unrolled -- `[loop]` in HLSL)
#extension GL_EXT_control_flow_attributes : require
#ifdef RETRO_GLES2
#define TAP(uv) texture(sampler2D(uTex, uTexS), uv)
#define LOOP
#else
#define TAP(uv) textureLod(sampler2D(uTex, uTexS), uv, 0.0)
#define LOOP [[dont_unroll]]
#endif
layout(location = 0) out vec4 fragColor;
vec4 pre(vec4 c) { return p.uPass < 0.5 ? vec4(c.rgb * c.a, c.a) : c; }
void main() {
  vec2 uv = gl_FragCoord.xy / p.uSize;
  vec4 acc = pre(TAP(uv)) * w.uW[0];
  LOOP for (int i = 1; i < 64; i++) {
    if (float(i) > p.uR) break;
    vec2 o = p.uDir * float(i) / p.uSize;
    acc += (pre(TAP(uv + o)) + pre(TAP(uv - o))) * w.uW[i];
  }
  if (p.uPass > 0.5) {
    if (acc.a > 0.002) acc.rgb = acc.rgb / acc.a; else acc = vec4(0.0);
  }
  fragColor = clamp(acc, 0.0, 1.0);
}
