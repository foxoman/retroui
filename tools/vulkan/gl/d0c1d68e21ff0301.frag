#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform vec2 uSrc;
uniform float uF;
uniform float uSh;
uniform float uAl;
void main() {
  float i = floor(gl_FragCoord.x);
  float j = uSh - 1.0 - floor(gl_FragCoord.y);
  float x0 = i * uF;
  float x1 = min(uSrc.x, x0 + uF);
  float y0 = j * uF;
  float y1 = min(uSrc.y, y0 + uF);
  vec4 acc = vec4(0.0);
  for (int b = 0; b < 16; b++) {
    float y = y0 + float(b);
    if (y >= y1) break;
    float ty = (uSrc.y - y - 0.5) / uSrc.y;
    for (int a = 0; a < 16; a++) {
      float x = x0 + float(a);
      if (x >= x1) break;
      acc += floor(texture2D(uTex, vec2((x + 0.5) / uSrc.x, ty)) * 255.0 + 0.5);
    }
  }
  float n = (x1 - x0) * (y1 - y0);
  float al = uAl > 0.5 ? floor((acc.a + floor(n / 2.0) + 0.5) / n) / 255.0 : 1.0;
  gl_FragColor = vec4(floor((acc.rgb + 0.5) / n) / 255.0, al);
}
