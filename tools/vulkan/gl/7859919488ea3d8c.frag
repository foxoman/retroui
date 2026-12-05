#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform vec2 uSize;
uniform vec2 uDir;
uniform float uW[64];
uniform float uR;
uniform float uPass;
vec4 pre(vec4 c) { return uPass < 0.5 ? vec4(c.rgb * c.a, c.a) : c; }
void main() {
  vec2 uv = gl_FragCoord.xy / uSize;
  vec4 acc = pre(texture2D(uTex, uv)) * uW[0];
  for (int i = 1; i < 64; i++) {
    if (float(i) > uR) break;
    vec2 o = uDir * float(i) / uSize;
    acc += (pre(texture2D(uTex, uv + o)) + pre(texture2D(uTex, uv - o))) * uW[i];
  }
  if (uPass > 0.5) {
    if (acc.a > 0.002) acc.rgb = acc.rgb / acc.a; else acc = vec4(0.0);
  }
  gl_FragColor = clamp(acc, 0.0, 1.0);
}
