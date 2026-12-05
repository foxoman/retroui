#version 300 es
precision highp float;
#define attribute in
#define varying out
attribute vec2 aPos;
varying vec2 vUv;
void main() {
  gl_Position = vec4(aPos * 2.0 - 1.0, 0.0, 1.0);
  vUv = aPos;
}
