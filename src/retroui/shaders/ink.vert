#version 450
// A brush's dabs (retroui/ink): picture pixels to the clip space.
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUv;
layout(location = 2) in float aOp;
layout(push_constant) uniform P { vec2 uSize; vec4 uCol; } p;
layout(location = 0) out vec2 vUv;
layout(location = 1) out float vOp;
void main() {
  vUv = aUv;
  vOp = aOp;
  gl_Position = vec4(aPos / p.uSize * 2.0 - 1.0, 0.0, 1.0);
#ifdef RETRO_FLIP_Y
  gl_Position.y = -gl_Position.y;   // (Metal's, Direct3D's, WebGPU's clip space)
#endif
}
