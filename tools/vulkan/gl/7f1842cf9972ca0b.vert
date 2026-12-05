#version 300 es
precision highp float;
#define attribute in
#define varying out
attribute vec2 aPos;
attribute vec2 aUv;
attribute float aOp;
uniform vec2 uSize;
varying vec2 vUv;
varying float vOp;
void main() {
  vUv = aUv;
  vOp = aOp;
  gl_Position = vec4(aPos / uSize * 2.0 - 1.0, 0.0, 1.0);
}
