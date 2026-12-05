#version 300 es
precision highp float;
#define attribute in
#define varying out
attribute vec2 aPos;
void main() { gl_Position = vec4(aPos, 0.0, 1.0); }
