#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTip;
uniform float uCol[4];
varying vec2 vUv;
varying float vOp;
void main() {
  float a = texture2D(uTip, vUv).r * vOp;
  gl_FragColor = vec4(uCol[0] * a, uCol[1] * a, uCol[2] * a, a);
}
