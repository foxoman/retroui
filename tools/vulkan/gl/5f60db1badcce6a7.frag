#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform vec2 uSmall;
uniform vec4 uSrc;
uniform vec4 uLens;
uniform vec2 uBand;
vec4 px(float i, float j) {
  i = clamp(i, 0.0, uSmall.x - 1.0);
  j = clamp(j, 0.0, uSmall.y - 1.0);
  return floor(texture2D(uTex, vec2((i + 0.5) / uSmall.x, (uSmall.y - j - 0.5) / uSmall.y)) * 255.0 + 0.5);
}
vec4 mixp(vec4 a, vec4 b, float t) { return floor((a * (256.0 - t) + b * t) / 256.0); }
void main() {
  float i = floor(gl_FragCoord.x);
  float j = uSmall.y - 1.0 - floor(gl_FragCoord.y);
  vec4 c = px(i, j);
  float f = uSrc.z;
  float pxx = uSrc.x + (i + 0.5) * f;
  float pyy = uSrc.y + (j + 0.5) * f;
  float dx = pxx - uLens.x;
  float dy = pyy - uLens.y;
  float qx = abs(dx) - uLens.z;
  float qy = abs(dy) - uLens.w;
  float rr = uBand.x;
  float band = uBand.y;
  float d;
  float nx = 0.0;
  float ny = 0.0;
  if (qx > 0.0 && qy > 0.0) {
    float l = sqrt(qx * qx + qy * qy);
    d = l - rr;
    nx = (dx >= 0.0 ? qx : -qx) / l;
    ny = (dy >= 0.0 ? qy : -qy) / l;
  } else if (qx > qy) {
    d = qx - rr;
    nx = dx >= 0.0 ? 1.0 : -1.0;
  } else {
    d = qy - rr;
    ny = dy >= 0.0 ? 1.0 : -1.0;
  }
  if (d < 0.0 && d > -band) {
    float t = 1.0 + d / band;
    float amt = band * 0.9 * t * t;
    float u = (pxx + nx * amt - uSrc.x) / f - 0.5;
    float v = (pyy + ny * amt - uSrc.y) / f - 0.5;
    float i0 = floor(u);
    float j0 = floor(v);
    float tx = clamp(floor((u - i0) * 256.0), 0.0, 256.0);
    float ty = clamp(floor((v - j0) * 256.0), 0.0, 256.0);
    c = mixp(mixp(px(i0, j0), px(i0 + 1.0, j0), tx), mixp(px(i0, j0 + 1.0), px(i0 + 1.0, j0 + 1.0), tx), ty);
  }
  gl_FragColor = c / 255.0;
}
