#version 450
// The kept frame put on the screen: a clear window's keeps its alpha on the way. uFlip (0.99.5): the
// frame's rows turned the right way up -- for the APIs whose screen is drawn by this pass (Metal).
layout(set = 0, binding = 0) uniform texture2D uFrame;
layout(set = 0, binding = 4) uniform sampler uFrameS;
layout(push_constant) uniform P { float uClear; float uFlip; } p;
layout(location = 0) in vec2 vUv;
layout(location = 0) out vec4 fragColor;
void main() {
  vec4 c = texture(sampler2D(uFrame, uFrameS), p.uFlip > 0.5 ? vec2(vUv.x, 1.0 - vUv.y) : vUv);
  fragColor = vec4(c.rgb, p.uClear > 0.5 ? c.a : 1.0);
}
