#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform sampler2D uLut;
uniform vec2 uSize;
uniform float uN;
vec3 at(float r, float g, float b) {
  vec2 p = vec2((g * uN + b + 0.5) / (uN * uN), (r + 0.5) / uN);
  return texture2D(uLut, p).bgr;
}
void main() {
  vec4 c = texture2D(uTex, gl_FragCoord.xy / uSize);
  vec3 rgb = c.bgr * (uN - 1.0);
  vec3 i0 = floor(min(rgb, vec3(uN - 2.0)));
  vec3 f = rgb - i0;
  vec3 c00 = mix(at(i0.r, i0.g, i0.b), at(i0.r, i0.g, i0.b + 1.0), f.b);
  vec3 c01 = mix(at(i0.r, i0.g + 1.0, i0.b), at(i0.r, i0.g + 1.0, i0.b + 1.0), f.b);
  vec3 c10 = mix(at(i0.r + 1.0, i0.g, i0.b), at(i0.r + 1.0, i0.g, i0.b + 1.0), f.b);
  vec3 c11 = mix(at(i0.r + 1.0, i0.g + 1.0, i0.b), at(i0.r + 1.0, i0.g + 1.0, i0.b + 1.0), f.b);
  vec3 o = mix(mix(c00, c01, f.g), mix(c10, c11, f.g), f.r);
  gl_FragColor = vec4(o.b, o.g, o.r, c.a);
}
