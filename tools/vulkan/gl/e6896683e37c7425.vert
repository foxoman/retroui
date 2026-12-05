#version 300 es
precision highp float;
#define attribute in
#define varying out
attribute vec2 aPos;
attribute vec2 aUv;
attribute vec4 aCol;
attribute vec4 aMode;
uniform vec2 uScale;
varying vec2 vUv;
varying vec2 vPos;
varying vec4 vCol;
varying vec4 vMode;
void main() {
  gl_Position = vec4(aPos.x * uScale.x - 1.0, 1.0 - aPos.y * uScale.y, 0.0, 1.0);
  vUv = aUv;
  vPos = aPos;
  vCol = aCol;
  vMode = floor(aMode * 255.0 + 0.5);   // (0.99.2: its bytes as 0..1, made whole again: Vulkan's
                                        // devices need not take bytes as 0..255)
}
