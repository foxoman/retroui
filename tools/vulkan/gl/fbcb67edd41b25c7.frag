#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform vec2 uOff;
uniform vec2 uSize;
void main() {
  gl_FragColor = texture2D(uTex, (floor(gl_FragCoord.xy) - uOff + 0.5) / uSize);
}
