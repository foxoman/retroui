#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uFrame;
uniform float uClear;
varying vec2 vUv;
void main() {
  vec4 c = texture2D(uFrame, vUv);
  gl_FragColor = vec4(c.rgb, uClear > 0.5 ? c.a : 1.0);
}
