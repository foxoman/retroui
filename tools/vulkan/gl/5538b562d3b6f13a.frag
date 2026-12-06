#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform vec2 uSize;
uniform vec2 uDir;
uniform float uHs;
uniform float uAl;
void main() {
  vec2 p = floor(gl_FragCoord.xy);
  vec4 acc = vec4(0.0);
  for (int k = 0; k < 129; k++) {
    float o = float(k) - uHs;
    if (o > uHs) break;
    vec2 q = clamp(p + uDir * o, vec2(0.0), uSize - 1.0);
    acc += floor(texture2D(uTex, (q + 0.5) / uSize) * 255.0 + 0.5);
  }
  float w = 2.0 * uHs + 1.0;
  float al = uAl > 0.5 ? floor((acc.a + uHs + 0.5) / w) / 255.0 : 1.0;
  gl_FragColor = vec4(floor((acc.rgb + 0.5) / w) / 255.0, al);
}
