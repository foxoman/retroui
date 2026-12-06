#version 300 es
precision mediump float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uMask;
uniform sampler2D uColor;
uniform sampler2D uBitmap;
varying highp vec2 vUv;
varying highp vec2 vPos;
varying vec4 vCol;
varying vec4 vMode;
void main() {
  float m = vMode.x;
  if (m < 0.5) {
    gl_FragColor = vCol;
  } else if (m < 1.5) {
    gl_FragColor = vec4(vCol.rgb, vCol.a * texture2D(uMask, vUv).a);
  } else if (m < 2.5) {
    vec4 t = texture2D(uColor, vUv).bgra;
    gl_FragColor = vec4(t.rgb, t.a * vCol.a);
  } else if (m < 3.5) {
    vec4 t = texture2D(uBitmap, vUv).bgra;
    gl_FragColor = vec4(t.rgb * (1.0 - vCol.rgb), t.a * vCol.a);
  } else if (m < 4.5) {
    // (the pixel's own place, from the top left, as the CPU counts: not
    // gl_FragCoord, whose rows a driver may count from either end)
    vec2 p = floor(vPos / vMode.y);
    if (mod(p.x + p.y, 2.0) > 0.5) discard;
    gl_FragColor = vCol;
  } else if (m < 5.5) {
    float t = mod(floor(vUv.x) + floor(vUv.y) + vMode.y, 8.0);
    gl_FragColor = t < 4.0 ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(1.0, 1.0, 1.0, 1.0);
  } else {
    if (mod(floor(vUv.x) + floor(vUv.y), 2.0) > 0.5) discard;
    gl_FragColor = vCol;
  }
}
