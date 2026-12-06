#version 450
// A pass's square, in the clip space.
layout(location = 0) in vec2 aPos;
void main() {
  gl_Position = vec4(aPos, 0.0, 1.0);
#ifdef RETRO_FLIP_Y
  gl_Position.y = -gl_Position.y;   // (Metal's, Direct3D's, WebGPU's clip space)
#endif
}
