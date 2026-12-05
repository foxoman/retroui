#version 300 es
precision highp float;
#define attribute in
#define varying out
attribute vec2 aPos;
uniform vec2 uView;
varying vec2 vPix;
void main() {
  vPix = (aPos * 0.5 + 0.5) * uView;
  gl_Position = vec4(aPos, 0.0, 1.0);
}
