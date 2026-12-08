#version 450
// (0.99.12, Vulkan on Android only: retroui/videotexture) A video's picture, read in place from the
// system's buffer of it, drawn over all of one of the kit's textures: one triangle that covers it,
// its top row the picture's top. uOrigin.xy: where the picture's top left lies in the buffer (0..1);
// uAxes.xy, uAxes.zw: its top side and its left side there (a crop, a turn of the video's).
layout(push_constant) uniform P { vec4 uOrigin; vec4 uAxes; } p;
layout(location = 0) out vec2 vUv;
void main() {
  vec2 c = vec2(float((gl_VertexIndex << 1) & 2), float(gl_VertexIndex & 2));   // (0,0) (2,0) (0,2)
  vUv = p.uOrigin.xy + c.x * p.uAxes.xy + c.y * p.uAxes.zw;
  gl_Position = vec4(c * 2.0 - 1.0, 0.0, 1.0);
}
